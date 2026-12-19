# Steps that need administrator rights, grouped so there is one UAC prompt.
# Safe to run again. With -Check, changes nothing and returns the pending steps.
param(
    [switch]$Check,
    [string]$FirefoxDir = (Join-Path $env:ProgramFiles "Mozilla Firefox")
)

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

# Sync the Firefox toolbar layout, like home/profiles/desktop.nix. Sync ignores
# the incoming setting unless it already exists here. The Preferences policy
# rejects services.sync.*, so this uses autoconfig. Firefox skips the first line
# of the .cfg file.
$firefoxFiles = @{
    "defaults\pref\nix-config.js" = @(
        'pref("general.config.filename", "nix-config.cfg");'
        'pref("general.config.obscure_value", 0);'
    )
    "nix-config.cfg"              = @(
        "// Managed by nix-config scripts/windows/admin.ps1"
        'pref("services.sync.prefs.sync.browser.uiCustomization.state", true);'
    )
}

function Test-FirefoxReady {
    if (-not (Test-Path (Join-Path $FirefoxDir "firefox.exe"))) { return $true }
    foreach ($name in $firefoxFiles.Keys) {
        $path = Join-Path $FirefoxDir $name
        if (-not (Test-Path $path)) { return $false }
        if ((@(Get-Content $path) -join "`n") -cne ($firefoxFiles[$name] -join "`n")) { return $false }
    }
    return $true
}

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
if (-not (Test-FirefoxReady)) { $pending += "firefox" }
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

if ($pending -contains "firefox") {
    foreach ($name in $firefoxFiles.Keys) {
        Set-Content (Join-Path $FirefoxDir $name) $firefoxFiles[$name] -Encoding Ascii
    }
}

if ($pending -contains "wsl") {
    wsl.exe --install --no-distribution
}
