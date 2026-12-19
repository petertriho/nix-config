# Installs Winget and Scoop packages for the current user. Safe to run again.
# Returns the names of packages that failed to install.
param(
    [string[]]$WingetPackages = @(
        "AltSnap.AltSnap"
        "Discord.Discord"
        "Giorgiotani.Peazip"
        "Google.Chrome"
        "ImputNet.Helium"
        "Devolutions.UniGetUI"
        "Microsoft.PowerToys"
        "Mozilla.Firefox"
        "Mozilla.Thunderbird"
        "Neovide.Neovide"
        "Nextcloud.NextcloudDesktop"
        "Obsidian.Obsidian"
        "RandyRants.SharpKeys"
        "SumatraPDF.SumatraPDF"
        "Valve.Steam"
        "VideoLAN.VLC"
        "voidtools.Everything"
        "WinSCP.WinSCP"
        "WireGuard.WireGuard"
        "wez.wezterm"
    ),
    [string[]]$ScoopPackages = @("7zip", "aria2", "curl", "dark", "git", "neovim", "sudo", "win32yank"),
    [string[]]$ScoopBuckets = @("nerd-fonts", "extras")
)

$ErrorActionPreference = "Stop"
$failed = @()

# Winget
$alreadyInstalled = -1978335135
foreach ($id in $WingetPackages) {
    Write-Host "winget: $id"
    winget install --source winget --exact --id $id --no-upgrade | Out-Host
    if ($LASTEXITCODE -ne 0 -and $LASTEXITCODE -ne $alreadyInstalled) {
        $failed += "winget: $id (exit $LASTEXITCODE)"
    }
}

# Scoop
$scoopRoot = Join-Path $env:USERPROFILE "scoop"
$scoop = Join-Path $scoopRoot "shims\scoop.ps1"
if (-not (Test-Path $scoop)) {
    Invoke-RestMethod get.scoop.sh | Invoke-Expression | Out-Host
}

# Git comes first because buckets need it
foreach ($name in @("git") + $ScoopPackages | Select-Object -Unique) {
    if (-not (Test-Path (Join-Path $scoopRoot "apps\$name\current"))) {
        & $scoop install $name | Out-Host
        if (-not (Test-Path (Join-Path $scoopRoot "apps\$name\current"))) {
            $failed += "scoop: $name"
        }
    }
}
foreach ($bucket in $ScoopBuckets) {
    if (-not (Test-Path (Join-Path $scoopRoot "buckets\$bucket"))) {
        & $scoop bucket add $bucket | Out-Host
    }
}

$failed
