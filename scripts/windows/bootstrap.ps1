# Sets up a fresh Windows install, then NixOS on WSL with this nix-config.
#
#   irm https://raw.githubusercontent.com/petertriho/nix-config/main/scripts/windows/bootstrap.ps1 | iex
#
# Run it in a normal PowerShell window, not as administrator. If Windows has to
# restart, it continues by itself at the next sign-in. Safe to run again.
#
# Steps:
# - apps.ps1: Winget and Scoop packages
# - admin.ps1: UTC clock, fonts, Firefox toolbar sync and WSL (one UAC prompt)
# - restart, only if WSL was just installed
# - nixos.ps1: NixOS-WSL with username and hostname
# - wezterm.ps1: WezTerm config, which opens NixOS by default
# - scripts/bootstrap, inside NixOS
#
# Do these yourself:
# - https://github.com/ntdevlabs/tiny11builder
# - Drivers
# - Sophia app https://github.com/Sophia-Community/SophiApp
param([switch]$Resumed)

function Invoke-WindowsBootstrap {
    param([switch]$Resumed, [string]$SourceDir)

    $ErrorActionPreference = "Stop"
    $repoUrl = "https://raw.githubusercontent.com/petertriho/nix-config/main/scripts"
    $stateDir = Join-Path $env:USERPROFILE ".nix-config-bootstrap"
    $distro = "NixOS"
    $hostName = "WSL"

    $identity = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if ($identity.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw "Run this in a normal PowerShell window, not as administrator. Scoop needs that."
    }

    # Keep the scripts in one place, so they are still there after a restart
    if ($SourceDir -ne $stateDir) {
        New-Item -ItemType Directory -Force $stateDir | Out-Null
        foreach ($name in "bootstrap.ps1", "apps.ps1", "admin.ps1", "nixos.ps1", "wezterm.ps1") {
            $target = Join-Path $stateDir $name
            if ($SourceDir -and (Test-Path (Join-Path $SourceDir $name))) {
                Copy-Item (Join-Path $SourceDir $name) $target -Force
                Unblock-File $target
            } else {
                Invoke-WebRequest -UseBasicParsing "$repoUrl/windows/$name" -OutFile $target
            }
        }
    }

    # Windows blocks script files by default
    if ((Get-ExecutionPolicy) -in "Restricted", "AllSigned", "Undefined") {
        Set-ExecutionPolicy RemoteSigned -Scope CurrentUser -Force
    }

    Write-Host "`n== Apps" -ForegroundColor Blue
    $failed = @(& (Join-Path $stateDir "apps.ps1"))

    Write-Host "`n== Administrator steps" -ForegroundColor Blue
    $admin = Join-Path $stateDir "admin.ps1"
    $pending = @(& $admin -Check)
    if ($pending) {
        Write-Host "Pending: $($pending -join ', '). Approve the administrator prompt."
        $process = Start-Process powershell.exe -Verb RunAs -Wait -PassThru `
            -ArgumentList "-NoProfile -ExecutionPolicy RemoteSigned -File `"$admin`""
        if ($process.ExitCode -ne 0) { $failed += "administrator steps (exit $($process.ExitCode))" }
    }

    if ($pending -contains "wsl") {
        if ($Resumed) {
            throw "WSL still does not work after a restart. Check that virtualization is on in the BIOS, then run this again."
        }
        $resume = "powershell.exe -NoExit -File `"$(Join-Path $stateDir 'bootstrap.ps1')`" -Resumed"
        $runOnce = "HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce"
        if (-not (Test-Path $runOnce)) { New-Item $runOnce -Force | Out-Null }
        Set-ItemProperty $runOnce -Name "NixConfigBootstrap" -Value $resume

        if ($failed) { Write-Warning "Failed so far, will be tried again:`n  $($failed -join "`n  ")" }
        Write-Host "`nWindows must restart to finish installing WSL. Setup continues when you sign in again."
        $answer = Read-Host "Save your work. Restart now? [y/N]"
        if ($answer -match "^y") { Restart-Computer } else { Write-Host "Restart when you are ready." }
        return
    }

    Write-Host "`n== NixOS" -ForegroundColor Blue
    & (Join-Path $stateDir "nixos.ps1") -Distro $distro -HostName $hostName

    Write-Host "`n== WezTerm config" -ForegroundColor Blue
    & (Join-Path $stateDir "wezterm.ps1")

    Write-Host "`n== nix-config" -ForegroundColor Blue
    wsl.exe -d $distro --cd "~" -e sh -lc "curl -fsSL -o /tmp/nix-bootstrap $repoUrl/bootstrap"
    if ($LASTEXITCODE -ne 0) { throw "Could not download the nix-config bootstrap" }
    wsl.exe -d $distro --cd "~" -e sh -lc "bash /tmp/nix-bootstrap --host $hostName"
    if ($LASTEXITCODE -ne 0) { throw "The nix-config bootstrap failed (exit $LASTEXITCODE). Run this again to retry." }

    if ($failed) { Write-Warning "Finished, but these failed:`n  $($failed -join "`n  ")" }
    Write-Host "`nDone. Open NixOS with: wsl -d $distro --cd ~" -ForegroundColor Green
}

Invoke-WindowsBootstrap -Resumed:$Resumed -SourceDir $PSScriptRoot
