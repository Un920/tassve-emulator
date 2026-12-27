[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('save', 'restore', 'list')]
    [string]$Action,

    [string]$Name = 'm1_clean',

    [string]$AvdName = 'tassve_ics_base',

    [switch]$Force
)

$ErrorActionPreference = 'Stop'

if ($AvdName -notmatch '^[A-Za-z0-9._-]+$') {
    throw "Invalid AVD name '$AvdName'. Use only letters, digits, '.', '_', or '-'."
}

$RepoRoot = Split-Path -Parent $PSScriptRoot
$ArtifactsDir = & {
    $dir = $RepoRoot
    while ($dir) {
        if ((Split-Path -Leaf $dir) -eq 'artifacts') { return $dir }
        $candidate = Join-Path $dir 'artifacts'
        if (Test-Path -LiteralPath $candidate -PathType Container) { return $candidate }
        $dir = Split-Path -Parent $dir
    }
    return (Join-Path (Split-Path -Parent $RepoRoot) 'artifacts')
}
$SdkRoot = Join-Path $ArtifactsDir 'legacy-sdk'
$EmuDir = Join-Path $SdkRoot 'emulator'
$AvdHome = Join-Path $ArtifactsDir 'avd'
$SlotsFile = Join-Path $AvdHome 'slots.json'
$AvdDir = Join-Path $AvdHome "$AvdName.avd"
$CheckpointsRoot = Join-Path $ArtifactsDir "checkpoints\$AvdName"
$TrackedFiles = @('userdata-qemu.img', 'cache.img')

if ((Test-Path $AvdHome) -and -not (Test-Path $SlotsFile)) {
    $seedJson = @'
{
  "activeSlotId": "tassve_ics_base",
  "slots": [
    {
      "id": "tassve_ics_base",
      "name": "ICS 4.0.3 (Baseline)",
      "avdName": "tassve_ics_base",
      "apiLevel": 15,
      "androidVersion": "4.0.3",
      "targetRom": "CM9 Beta 5.1 MTD",
      "description": "Unmodified Android 4.0.3 (API 15) goldfish baseline constrained to GT-S5570I hardware.",
      "isBaseline": true
    },
    {
      "id": "tassve_kk_base",
      "name": "KitKat 4.4.2 (Baseline)",
      "avdName": "tassve_kk_base",
      "apiLevel": 19,
      "androidVersion": "4.4.2",
      "targetRom": "CM11 Final MTD",
      "description": "Unmodified Android 4.4.2 (API 19) goldfish baseline constrained to GT-S5570I hardware.",
      "isBaseline": true
    }
  ]
}
'@
    [System.IO.File]::WriteAllText($SlotsFile, $seedJson + "`n", (New-Object System.Text.UTF8Encoding $false))
}

function Assert-EmulatorStopped {
    $running = @(Get-CimInstance Win32_Process | Where-Object {
        $_.ExecutablePath -and $_.ExecutablePath.StartsWith($EmuDir, [System.StringComparison]::OrdinalIgnoreCase)
    })
    if ($running.Count -gt 0) {
        throw "Refusing to $Action checkpoint while isolated emulator is running (PID: $($running.ProcessId -join ', ')). Run scripts\stop_emu.ps1 first."
    }
}

if ($Name -notmatch '^[A-Za-z0-9._-]+$') {
    throw "Invalid checkpoint name '$Name'. Use only letters, digits, '.', '_', or '-'."
}

switch ($Action) {
    'list' {
        if (-not (Test-Path $CheckpointsRoot)) {
            Write-Output "No checkpoints saved yet ($CheckpointsRoot does not exist)."
            exit 0
        }
        $dirs = @(Get-ChildItem -Path $CheckpointsRoot -Directory | Sort-Object Name)
        if ($dirs.Count -eq 0) {
            Write-Output "No checkpoints found in $CheckpointsRoot."
            exit 0
        }
        foreach ($d in $dirs) {
            $totalBytes = (Get-ChildItem -Path $d.FullName -File | Measure-Object -Property Length -Sum).Sum
            $metaPath = Join-Path $d.FullName 'metadata.json'
            $created = ''
            if (Test-Path $metaPath) {
                try {
                    $meta = Get-Content -Path $metaPath -Raw | ConvertFrom-Json
                    $created = " created=$($meta.created_utc)"
                } catch {}
            }
            Write-Output "$($d.Name) ($([math]::Round($totalBytes / 1MB, 2)) MB)$created"
        }
    }

    'save' {
        Assert-EmulatorStopped
        if (-not (Test-Path $AvdDir)) {
            throw "AVD directory not found: $AvdDir"
        }
        $destDir = Join-Path $CheckpointsRoot $Name
        if ((Test-Path $destDir) -and -not $Force) {
            throw "Checkpoint '$Name' already exists at $destDir. Pass -Force to overwrite."
        }
        New-Item -ItemType Directory -Force -Path $destDir | Out-Null

        $entries = @()
        foreach ($f in $TrackedFiles) {
            $src = Join-Path $AvdDir $f
            if (-not (Test-Path $src)) {
                throw "Required AVD file missing: $src"
            }
            $dst = Join-Path $destDir $f
            Copy-Item -Path $src -Destination $dst -Force
            $info = Get-Item $dst
            $hash = (Get-FileHash -Path $dst -Algorithm SHA256).Hash
            $entries += [pscustomobject]@{
                file   = $f
                bytes  = $info.Length
                sha256 = $hash
            }
        }

        $meta = [pscustomobject]@{
            name        = $Name
            avd         = $AvdName
            created_utc = (Get-Date).ToUniversalTime().ToString('o')
            files       = $entries
        }
        $metaPath = Join-Path $destDir 'metadata.json'
        [System.IO.File]::WriteAllText($metaPath, ($meta | ConvertTo-Json -Depth 4) + "`n", (New-Object System.Text.UTF8Encoding $false))

        $totalMB = [math]::Round((($entries | Measure-Object -Property bytes -Sum).Sum) / 1MB, 2)
        Write-Output "Saved checkpoint '$Name' to $destDir ($totalMB MB)"
        foreach ($e in $entries) {
            Write-Output "  $($e.file): $($e.bytes) bytes sha256=$($e.sha256)"
        }
    }

    'restore' {
        Assert-EmulatorStopped
        $srcDir = Join-Path $CheckpointsRoot $Name
        if (-not (Test-Path $srcDir)) {
            throw "Checkpoint '$Name' not found at $srcDir."
        }
        $metaPath = Join-Path $srcDir 'metadata.json'
        $meta = $null
        if (Test-Path $metaPath) {
            $meta = Get-Content -Path $metaPath -Raw | ConvertFrom-Json
        }

        # Verify source checksums before overwriting AVD files.
        foreach ($f in $TrackedFiles) {
            $src = Join-Path $srcDir $f
            if (-not (Test-Path $src)) {
                throw "Checkpoint file missing: $src"
            }
            if ($meta) {
                $expected = ($meta.files | Where-Object { $_.file -eq $f } | Select-Object -First 1).sha256
                if ($expected) {
                    $actual = (Get-FileHash -Path $src -Algorithm SHA256).Hash
                    if ($actual -ne $expected) {
                        throw "SHA256 mismatch for $src (expected $expected, got $actual)."
                    }
                }
            }
        }

        # Remove stale lock files when emulator is confirmed stopped.
        Get-ChildItem -Path $AvdDir -Filter '*.lock' -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue

        foreach ($f in $TrackedFiles) {
            Copy-Item -Path (Join-Path $srcDir $f) -Destination (Join-Path $AvdDir $f) -Force
        }
        Write-Output "Restored checkpoint '$Name' into $AvdDir"
    }
}
