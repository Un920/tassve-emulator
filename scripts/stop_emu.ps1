[CmdletBinding()]
param(
    [int]$Port = 5554,
    [int]$TimeoutSeconds = 20
)

$ErrorActionPreference = 'Stop'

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
$AdbExe = Join-Path $SdkRoot 'platform-tools\adb.exe'
if (-not (Test-Path $AdbExe)) {
    $AdbExe = 'adb'
}
$Serial = "emulator-$Port"
$AdbPort = $Port + 1
$TcpSerial = "127.0.0.1:$AdbPort"

function Get-IsolatedEmulatorProcesses {
    Get-CimInstance Win32_Process | Where-Object {
        $_.ExecutablePath -and $_.ExecutablePath.StartsWith($EmuDir, [System.StringComparison]::OrdinalIgnoreCase)
    }
}

function Send-ConsoleKill {
    param([int]$ConsolePort)
    $tokenPath = Join-Path $env:USERPROFILE '.emulator_console_auth_token'
    $client = $null
    try {
        $client = New-Object System.Net.Sockets.TcpClient
        $ar = $client.BeginConnect('127.0.0.1', $ConsolePort, $null, $null)
        if (-not $ar.AsyncWaitHandle.WaitOne(1500, $false)) { return $false }
        $client.EndConnect($ar)
        $stream = $client.GetStream()
        $stream.ReadTimeout = 2000
        $stream.WriteTimeout = 2000
        $reader = New-Object System.IO.StreamReader($stream, [System.Text.Encoding]::ASCII)
        $writer = New-Object System.IO.StreamWriter($stream, [System.Text.Encoding]::ASCII)
        $writer.AutoFlush = $true

        $banner = ''
        while ($true) {
            try {
                $line = $reader.ReadLine()
                if ($null -eq $line) { break }
                $banner += "$line`n"
                if ($line -eq 'OK' -or $line -like '*Authentication required*') { break }
            } catch { break }
        }
        if ($banner -like '*Authentication required*' -and (Test-Path $tokenPath)) {
            $token = (Get-Content -Path $tokenPath -Raw).Trim()
            if ($token) {
                $writer.WriteLine("auth $token")
                $null = $reader.ReadLine()
            }
        }
        $writer.WriteLine('kill')
        try { $null = $reader.ReadLine() } catch {}
        return $true
    } catch {
        return $false
    } finally {
        if ($client) { $client.Close() }
    }
}

$ErrorActionPreference = 'Continue'
$adbList = (& $AdbExe devices 2>$null | Out-String)
if ($adbList -match "(?m)^$([regex]::Escape($Serial))\s+device\b") {
    Write-Output "Sending emu kill to $Serial..."
    & $AdbExe -s $Serial emu kill 2>&1 | ForEach-Object { Write-Output $_ }
} elseif (Send-ConsoleKill -ConsolePort $Port) {
    Write-Output "Sent authenticated console kill to 127.0.0.1:$Port..."
} elseif ($adbList -match "(?m)^$([regex]::Escape($TcpSerial))\s+device\b") {
    Write-Output "Sending emu kill to $TcpSerial..."
    & $AdbExe -s $TcpSerial emu kill 2>&1 | ForEach-Object { Write-Output $_ }
} else {
    Write-Output "$Serial not listed online in adb devices; checking isolated emulator processes..."
}

$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
while ((Get-Date) -lt $deadline) {
    $adbNow = (& $AdbExe devices 2>$null | Out-String)
    $inAdb = ($adbNow -match [regex]::Escape($Serial)) -or ($adbNow -match [regex]::Escape($TcpSerial))
    $procs = @(Get-IsolatedEmulatorProcesses)
    if ($procs.Count -eq 0 -and ($adbNow -match [regex]::Escape($TcpSerial))) {
        & $AdbExe disconnect $TcpSerial 2>$null | Out-Null
        $adbNow = (& $AdbExe devices 2>$null | Out-String)
        $inAdb = ($adbNow -match [regex]::Escape($Serial)) -or ($adbNow -match [regex]::Escape($TcpSerial))
    }
    if (-not $inAdb -and $procs.Count -eq 0) {
        Write-Output "Emulator $Serial stopped cleanly."
        exit 0
    }
    Start-Sleep -Seconds 1
}

$remaining = @(Get-IsolatedEmulatorProcesses)
if ($remaining.Count -gt 0) {
    Write-Warning "Graceful shutdown timed out after ${TimeoutSeconds}s; terminating isolated emulator process(es)..."
    foreach ($p in $remaining) {
        Write-Output "Stopping PID $($p.ProcessId): $($p.ExecutablePath)"
        Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
    }
    Start-Sleep -Seconds 2
}

$stillRunning = @(Get-IsolatedEmulatorProcesses)
if ($stillRunning.Count -gt 0) {
    throw "Failed to stop isolated emulator process(es): $($stillRunning.ProcessId -join ', ')"
}

& $AdbExe disconnect $TcpSerial 2>$null | Out-Null
Write-Output "Emulator $Serial stopped."
