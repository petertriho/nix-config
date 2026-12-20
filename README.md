```
███╗   ██╗██╗██╗  ██╗      ██████╗ ██████╗ ███╗   ██╗███████╗██╗ ██████╗
████╗  ██║██║╚██╗██╔╝     ██╔════╝██╔═══██╗████╗  ██║██╔════╝██║██╔════╝
██╔██╗ ██║██║ ╚███╔╝█████╗██║     ██║   ██║██╔██╗ ██║█████╗  ██║██║  ███╗
██║╚██╗██║██║ ██╔██╗╚════╝██║     ██║   ██║██║╚██╗██║██╔══╝  ██║██║   ██║
██║ ╚████║██║██╔╝ ██╗     ╚██████╗╚██████╔╝██║ ╚████║██║     ██║╚██████╔╝
╚═╝  ╚═══╝╚═╝╚═╝  ╚═╝      ╚═════╝ ╚═════╝ ╚═╝  ╚═══╝╚═╝     ╚═╝ ╚═════╝
```

Personal Nix configuration for macOS and NixOS systems.

## Quick Start

Bootstrap the configuration on a fresh system:

```bash
curl -fsSL https://raw.githubusercontent.com/petertriho/nix-config/main/scripts/bootstrap | bash
```

Bootstrap selects an activation target from the host registry. It uses the
current hostname first, prompts when multiple compatible targets are possible,
and also accepts an explicit host when needed:

```bash
curl -fsSL https://raw.githubusercontent.com/petertriho/nix-config/main/scripts/bootstrap | bash -s -- --host T480
```

### Windows (WSL)

Run this in a normal PowerShell window, not as administrator:

```powershell
irm https://raw.githubusercontent.com/petertriho/nix-config/main/scripts/windows/bootstrap.ps1 | iex
```

It installs Windows apps and WSL, then NixOS with this configuration. If Windows
has to restart, setup continues at the next sign-in. It is safe to run again.

## Layout

| Folder                          | Contents                                                                                   |
| ------------------------------- | ------------------------------------------------------------------------------------------ |
| `hosts.nix`                     | The list of machines                                                                       |
| `home/hosts/`, `home/profiles/` | What each machine and each kind of machine installs for the user                           |
| `home/programs/ai/`             | AI coding agents, their sandbox, and their skills                                          |
| `home/programs/cli/`            | Shell, terminal tools, and scripts                                                         |
| `home/programs/dev/`            | Editor, Git, and development tools                                                         |
| `home/programs/desktop/`        | Graphical programs and the window manager                                                  |
| `systems/`                      | Operating system settings. `systems/nixos/desktop/` is for Linux desktops                  |
| `modules/`                      | Options for programs that Home Manager, NixOS, or nix-darwin does not cover                |
| `pkgs/`                         | Packages that nixpkgs does not have, or that need changes                                  |
| `dotfiles/`                     | Configuration files that are linked into the home folder, so edits apply without a rebuild |

To add a program, put it in the `home/programs/` folder that fits its purpose.
Add a module or a package only if the program needs one.
