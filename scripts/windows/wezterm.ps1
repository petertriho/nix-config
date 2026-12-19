# Installs the WezTerm config for Windows. Safe to run again: a different
# existing config is backed up next to it first.
# Colors and font come from the fallback theme inside wezterm.lua, because the
# generated Stylix theme only exists on hosts that import wezterm.nix.
$ErrorActionPreference = "Stop"

$url = "https://raw.githubusercontent.com/petertriho/nix-config/main/dotfiles/wezterm/.config/wezterm/wezterm.lua"
$target = Join-Path $env:USERPROFILE ".config\wezterm\wezterm.lua"
$download = "$target.new"

New-Item -ItemType Directory -Force (Split-Path $target) | Out-Null
Invoke-WebRequest -UseBasicParsing $url -OutFile $download

if (Test-Path $target) {
    if ((Get-FileHash $target).Hash -eq (Get-FileHash $download).Hash) {
        Remove-Item $download
        Write-Host "WezTerm config is up to date"
        return
    }
    $backup = "$target.$(Get-Date -Format yyyyMMdd-HHmmss).bak"
    Move-Item $target $backup
    Write-Host "Backed up the old WezTerm config to $backup"
}
Move-Item $download $target
Write-Host "Installed WezTerm config to $target"
