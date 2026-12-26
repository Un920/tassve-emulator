[CmdletBinding()]
param(
    [switch]$Gui,
    [switch]$WipeData,
    [int]$Port = 5554
)

$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path -Parent $PSScriptRoot
$ArtifactsDir = Join-Path (Split-Path -Parent $RepoRoot) 'artifacts'
$SdkRoot = Join-Path $ArtifactsDir 'legacy-sdk'
$AvdHome = Join-Path $ArtifactsDir 'avd'
$EmulatorExe = Join-Path $SdkRoot 'emulator\emulator.exe'
$AdbExe = Join-Path $SdkRoot 'platform-tools\adb.exe'
$LogFile = Join-Path $ArtifactsDir 'emu_boot.log'
$AvdName = 'tassve_ics_base'
$Serial = "emulator-$Port"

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
    $existing = & $AdbExe devices 2>$null | Select-String -SimpleMatch $Serial
    $ErrorActionPreference = 'Stop'
    if ($existing) {
        Write-Warning "$Serial is already listed in adb devices. Run scripts\stop_emu.ps1 -Port $Port first."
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

[System.IO.File]::WriteAllText($LaunchTimeFile, (Get-Date).ToUniversalTime().ToString('o'), (New-Object System.Text.UTF8Encoding $false))
$cmdLine = "`"`"$EmulatorExe`" $quotedArgs > `"$LogFile`" 2>&1`""
$proc = Start-Process -FilePath 'cmd.exe' -ArgumentList @('/c', $cmdLine) -WindowStyle Hidden -PassThru

Write-Output "Launched $AvdName on $Serial (launcher PID: $($proc.Id))"
Write-Output "Command: `"$EmulatorExe`" $quotedArgs"
Write-Output "Log: $LogFile"
