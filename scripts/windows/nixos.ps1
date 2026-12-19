# Installs NixOS-WSL (https://github.com/nix-community/NixOS-WSL) and sets the
# username and hostname. Needs a working WSL. Safe to run again.
param(
    [string]$Distro = "NixOS",
    [string]$UserName = "peter",
    [string]$HostName = "WSL"
)

# Commands go through `sh -l` because NixOS only sets PATH in a login shell
$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue" # progress bar makes large downloads very slow in PowerShell 5.1
$env:WSL_UTF8 = "1"

function Invoke-Wsl {
    wsl.exe @args | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "wsl $args failed (exit $LASTEXITCODE)" }
}

function Get-NixosImage {
    $release = Invoke-RestMethod "https://api.github.com/repos/nix-community/NixOS-WSL/releases/latest"
    $asset = $release.assets | Where-Object { $_.name -eq "nixos.wsl" }
    $hashAsset = $release.assets | Where-Object { $_.name -eq "nixos.wsl.sha256" }
    $path = Join-Path $env:USERPROFILE "Downloads\nixos.wsl"
    $hashPath = "$path.sha256"

    Invoke-WebRequest -UseBasicParsing $hashAsset.browser_download_url -OutFile $hashPath
    $expected = [regex]::Match((Get-Content -Raw $hashPath), "[0-9a-fA-F]{64}").Value
    Remove-Item $hashPath
    if (-not $expected) { throw "Could not read the NixOS-WSL checksum" }

    # Reuse an earlier download if it is complete and current
    if ((Test-Path $path) -and (Get-FileHash $path).Hash -eq $expected) { return $path }

    Write-Host "Downloading NixOS-WSL $($release.tag_name)..."
    Invoke-WebRequest -UseBasicParsing $asset.browser_download_url -OutFile $path
    if ((Get-FileHash $path).Hash -ne $expected) { throw "NixOS-WSL checksum does not match" }
    return $path
}

if (@(wsl.exe --list --quiet) -notcontains $Distro) {
    $image = Get-NixosImage
    Write-Host "Installing $Distro..."
    Invoke-Wsl --install --from-file $image --name $Distro --no-launch
}

$current = wsl.exe -d $Distro -e sh -lc "whoami" | Select-Object -Last 1
if ($current -eq $UserName) {
    Write-Host "$Distro already uses $UserName"
    return
}
if ($current -ne "nixos") {
    throw "$Distro logs in as '$current', expected 'nixos' or '$UserName'. Not changing it."
}

# https://nix-community.github.io/NixOS-WSL/how-to/change-username.html
# The order matters, and it must be `boot`, not `switch`.
Write-Host "Setting username to $UserName and hostname to $HostName..."
$config = "/etc/nixos/configuration.nix"
# \x22 is a double quote, which PowerShell 5.1 does not pass on correctly
$dropHostName = "/^ *networking\.hostName = /d"
$setNames = "s/^( *)wsl\.defaultUser = .*/\1wsl.defaultUser = \x22$UserName\x22;\n\1networking.hostName = \x22$HostName\x22;/"
Invoke-Wsl -d $Distro -u root -e sh -lc "sed -i -E -e '$dropHostName' -e '$setNames' $config"
Invoke-Wsl -d $Distro -u root -e sh -lc "grep -q 'wsl.defaultUser = .$UserName.;' $config"
Invoke-Wsl -d $Distro -u root -e sh -lc "nix-channel --update"
Invoke-Wsl -d $Distro -u root -e sh -lc "nixos-rebuild boot"
Invoke-Wsl -t $Distro
Invoke-Wsl -d $Distro --user root exit
Invoke-Wsl -t $Distro

$current = wsl.exe -d $Distro -e sh -lc "whoami" | Select-Object -Last 1
if ($current -ne $UserName) { throw "$Distro still logs in as '$current'" }
