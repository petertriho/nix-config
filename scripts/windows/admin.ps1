# Steps that need administrator rights, grouped so there is one UAC prompt.
# Safe to run again. With -Check, changes nothing and returns the pending steps.
param([switch]$Check)

$ErrorActionPreference = "Stop"

$fonts = @(
    "JetBrainsMono-NF"
    "JetBrainsMono-NF-Mono"
    "JetBrainsMono-NF-Propo"
    "IosevkaTerm-NF-Mono"
    "Iosevka-NF"
    "Iosevka-NF-Propo"
)
$timeZoneKey = "HKLM:\SYSTEM\CurrentControlSet\Control\TimeZoneInformation"

function Get-MissingFonts {
    $fonts | Where-Object { -not (Test-Path (Join-Path $env:ProgramData "scoop\apps\$_\current")) }
}

function Test-WslReady {
    $feature = Get-CimInstance Win32_OptionalFeature -Filter "Name='VirtualMachinePlatform'"
    if ($feature.InstallState -ne 1) { return $false }
    wsl.exe --version | Out-Null
    return $LASTEXITCODE -eq 0
}

$pending = @()
if ((Get-ItemProperty $timeZoneKey).RealTimeIsUniversal -ne 1) { $pending += "utc" }
if (Get-MissingFonts) { $pending += "fonts" }
if (-not (Test-WslReady)) { $pending += "wsl" }

if ($Check) { return $pending }

# UTC (dual boot with linux)
if ($pending -contains "utc") {
    Set-ItemProperty $timeZoneKey -Name RealTimeIsUniversal -Value 1 -Type DWord
}

if ($pending -contains "fonts") {
    $scoop = Join-Path $env:USERPROFILE "scoop\shims\scoop.ps1"
    & $scoop install --global @(Get-MissingFonts)
}

if ($pending -contains "wsl") {
    wsl.exe --install --no-distribution
}
