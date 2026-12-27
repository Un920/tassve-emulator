[CmdletBinding()]
param(
    [switch]$Gui,
    [switch]$WipeData,
    [int]$Port = 5554,
    [string]$AvdName = 'tassve_ics_base'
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
$AvdHome = Join-Path $ArtifactsDir 'avd'
$SlotsFile = Join-Path $AvdHome 'slots.json'
$EmulatorExe = Join-Path $SdkRoot 'emulator\emulator.exe'
$AdbExe = Join-Path $SdkRoot 'platform-tools\adb.exe'
$LogFile = Join-Path $ArtifactsDir 'emu_boot.log'
$Serial = "emulator-$Port"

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

if (-not (Test-Path $EmulatorExe)) {
    throw "Emulator binary not found: $EmulatorExe"
}
if (-not (Test-Path (Join-Path $AvdHome "$AvdName.ini"))) {
    throw "AVD definition not found: $(Join-Path $AvdHome "$AvdName.ini")"
}

# Process-local environment only (never modifies global Windows environment).
$env:ANDROID_SDK_ROOT = $SdkRoot
$env:ANDROID_AVD_HOME = $AvdHome
$PlatformToolsDir = Join-Path $SdkRoot 'platform-tools'
if (Test-Path $PlatformToolsDir) {
    $env:PATH = "$PlatformToolsDir;$env:PATH"
}

$AvdDir = Join-Path $AvdHome "$AvdName.avd"
$EmuDir = Join-Path $SdkRoot 'emulator'
$LaunchTimeFile = Join-Path $ArtifactsDir 'emu_launch_time.txt'

$existingEmu = Get-CimInstance Win32_Process | Where-Object {
    $_.ExecutablePath -and $_.ExecutablePath.StartsWith($EmuDir, [System.StringComparison]::OrdinalIgnoreCase)
}
if ($existingEmu) {
    Write-Warning "Isolated emulator process already running (PID: $($existingEmu.ProcessId -join ', ')). Run scripts\stop_emu.ps1 -Port $Port first."
    exit 1
}

# Remove stale lock files left behind only when no isolated emulator process is running.
Get-ChildItem -Path $AvdDir -Filter '*.lock' -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue

if (Test-Path $AdbExe) {
    $ErrorActionPreference = 'Continue'
    & $AdbExe start-server 2>$null | Out-Null
    $tcpSerial = "127.0.0.1:$($Port + 1)"
    & $AdbExe disconnect $tcpSerial 2>$null | Out-Null
    $existing = & $AdbExe devices 2>$null | Select-String -Pattern "^$([regex]::Escape($Serial))\s+device\b"
    $ErrorActionPreference = 'Stop'
    if ($existing) {
        Write-Warning "$Serial is already active in adb devices. Run scripts\stop_emu.ps1 -Port $Port first."
        exit 1
    }
}

$emuArgs = @(
    '-avd', $AvdName,
    '-engine', 'classic',
    '-port', $Port,
    '-memory', '270',
    '-gpu', 'off',
    '-no-audio',
    '-no-boot-anim'
)

$SdCardPath = Join-Path $AvdHome "$AvdName.avd\sdcard.img"
if (Test-Path $SdCardPath) {
    $emuArgs += @('-sdcard', $SdCardPath)
}

$WritableSystemImg = Join-Path $AvdDir 'system-qemu.img'
$hasWritableSystem = Test-Path $WritableSystemImg
if ($hasWritableSystem) {
    $emuArgs += '-writable-system'
}

if (-not $Gui) {
    $emuArgs += '-no-window'
}
if ($WipeData) {
    $emuArgs += '-wipe-data'
}
if (-not $Gui) {
    $vncDisplay = [math]::Max(0, [int][math]::Floor(($Port - 5554) / 2))
    $emuArgs += @('-qemu', '-vnc', "127.0.0.1:$vncDisplay")
}

$quotedArgs = ($emuArgs | ForEach-Object {
    $s = [string]$_
    if ($s -match '\s') { "`"$s`"" } else { $s }
}) -join ' '

$LaunchCmdFile = Join-Path $ArtifactsDir 'emu_launch_cmd.cmd'
$cmdLines = @(
    '@echo off',
    "set `"ANDROID_SDK_ROOT=$SdkRoot`"",
    "set `"ANDROID_AVD_HOME=$AvdHome`"",
    "set `"PATH=$PlatformToolsDir;%PATH%`"",
    "`"$EmulatorExe`" $quotedArgs > `"$LogFile`" 2>&1"
)
[System.IO.File]::WriteAllText($LaunchCmdFile, ($cmdLines -join "`r`n") + "`r`n", [System.Text.Encoding]::ASCII)
[System.IO.File]::WriteAllText($LaunchTimeFile, (Get-Date).ToUniversalTime().ToString('o'), (New-Object System.Text.UTF8Encoding $false))

$launcherPid = $null
$launchMode = 'cim-detached'
try {
    $startup = New-CimInstance -ClassName Win32_ProcessStartup -Property @{ ShowWindow = [uint16]0 } -ClientOnly
    $createRes = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{
        CommandLine = "cmd.exe /d /c `"`"$LaunchCmdFile`"`""
        CurrentDirectory = $RepoRoot
        ProcessStartupInformation = $startup
    }
    if ($createRes.ReturnValue -eq 0 -and $createRes.ProcessId) {
        $launcherPid = $createRes.ProcessId
    } else {
        Write-Warning "Win32_Process.Create returned $($createRes.ReturnValue); falling back to Start-Process."
    }
} catch {
    Write-Warning "Win32_Process.Create failed ($($_.Exception.Message)); falling back to Start-Process."
}

if (-not $launcherPid) {
    $launchMode = 'start-process-fallback'
    $proc = Start-Process -FilePath 'cmd.exe' -ArgumentList @('/d', '/c', "`"`"$LaunchCmdFile`"`"") -WindowStyle Hidden -PassThru
    $launcherPid = $proc.Id
}

$alive = $false
$pollDeadline = (Get-Date).AddSeconds(3)
while ((Get-Date) -lt $pollDeadline) {
    $emuNow = @(Get-CimInstance Win32_Process | Where-Object {
        $_.ExecutablePath -and $_.ExecutablePath.StartsWith($EmuDir, [System.StringComparison]::OrdinalIgnoreCase)
    })
    if ($emuNow.Count -gt 0) {
        $alive = $true
        break
    }
    Start-Sleep -Milliseconds 250
}

if (-not $alive) {
    $logPreview = if (Test-Path $LogFile) { (Get-Content -Path $LogFile -Raw -ErrorAction SilentlyContinue) } else { '(no log)' }
    throw "Emulator failed to stay alive within 3s after launch ($launchMode). Log:`n$logPreview"
}

# Raise QEMU1 ARM TCG process priority slightly so Windows background tasks
# do not starve guest frame pacing or VNC timer callbacks.
Get-Process -Name 'emulator-arm' -ErrorAction SilentlyContinue | ForEach-Object {
    try { $_.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::AboveNormal } catch {}
}

Write-Output "Launched $AvdName on $Serial (launcher PID: $launcherPid, mode: $launchMode)"
if ($hasWritableSystem) {
    Write-Output "Writable system image enabled: $WritableSystemImg"
}
Write-Output "Command: `"$EmulatorExe`" $quotedArgs"
Write-Output "Log: $LogFile"
