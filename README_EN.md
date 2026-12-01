# Autoinstalador de aplicaciones (Linux → Windows)

[Español](README.md) · [English](README_EN.md) · [Bable/Asturianu](README_AST.md) · [Guía ES](GUIA_DIDACTICA.md) · [Guía EN](GUIA_DIDACTICA_EN.md) · [Guía AST](GUIA_DIDACTICA_AST.md)

> Documentation available in Spanish, English and Asturian (bable).

## Description

Instalador automático para Windows 10/11 que reproduce, con equivalentes nativos, el software instalado en un equipo Ubuntu 26.04.1. Antes de instalar, inspecciona las particiones, calcula cuántos GB caben y descarta lo que no cabe.

## Main files

- `Install-Apps.ps1`


## Requirements

- Git and a Bash terminal (Linux, macOS or WSL).
- Python 3 or PowerShell depending on the script.
- Execute permission: `chmod +x *.sh`.

## Installation

```bash
git clone https://github.com/BENDER35/sc_autoinst_win_C20.git
cd sc_autoinst_win_C20
chmod +x *.sh scripts/*.sh 2>/dev/null || true
```

## Usage

```bash
.\Install-Apps.ps1 -ListOnly
.\Install-Apps.ps1 -DryRun
.\Install-Apps.ps1 -Yes -ReportPath .\informe.json
.\Install-Apps.ps1 -Drive D: -Category Navegacion,Multimedia -Yes
.\Install-Apps.ps1 -Force -ExcludeId winrar,edge -Manager scoop
.\Install-Apps.ps1 -DryRun -SkipSpaceCheck
```

Run `--help` to see the actual options.

## Automatic mirror

Bidirectional synchronization GitHub ↔ GitLab using GitHub Actions and GitLab CI. Tokens are stored as secrets (`GITLAB_TOKEN` on GitHub, `GH_TOKEN` on GitLab).

- GitHub: `BENDER35/sc_autoinst_win_C20`
- GitLab: `BENDER_5000/sc_autoinst_win_C20`

To force a manual sync, run `scripts/mirror-to-gitlab.sh` or `scripts/mirror-to-github.sh`.

## License

See the `LICENSE` file in the repository.

## Windows usage

- **WSL2 (recommended):** run `wsl --install`, open Ubuntu and use the `.sh` scripts as on Linux.
- **Native PowerShell:** the mirror scripts have `.ps1` versions in `scripts/`:

```powershell
$env:GITLAB_TOKEN = "your-gitlab-token"
.\scripts\mirror-to-gitlab.ps1
$env:GH_TOKEN = "your-github-token"
.\scripts\mirror-to-github.ps1
```

- If the main script is Bash-only, run it from WSL or Git Bash.


## Android usage

- **Termux (recommended):** install Termux from F-Droid, run `pkg update && pkg install git openssh`, then clone the repository with `git clone <url>`.
- **Termux mirror scripts:** available in `scripts/` with the `.termux.sh` suffix:

```bash
export GITLAB_TOKEN="your-gitlab-token"
./scripts/mirror-to-gitlab.termux.sh
export GH_TOKEN="your-github-token"
./scripts/mirror-to-github.termux.sh
```

- The original `.sh` scripts also work in Termux. If a tool needs a desktop environment, use `proot-distro install ubuntu`.

## Other computers on the local network

Yes. The `remote/` folder adds a controller to deploy the installer to other
Windows hosts on the LAN and collect their reports:

- **Discover hosts:** `pwsh ./remote/Deploy-Remote.ps1 -Discover -Subnet 192.168.1`
- **Pull mode (no credentials):** `python3 remote/Start-PackageServer.py`, then run
  the printed command on each Windows host.
- **SSH mode:** `pwsh ./remote/Deploy-Remote.ps1 -Method ssh -Apply`
- **WinRM mode:** `pwsh ./remote/Deploy-Remote.ps1 -Method winrm -Apply`

Full guide (ES/EN/AST), example inventory and troubleshooting:
[docs/REMOTE-DEPLOYMENT.md](docs/REMOTE-DEPLOYMENT.md).


## Windows (.NET) version

The mirror is also implemented in C#/.NET 10 under `dotnet/MirrorNet`:

```powershell
cd dotnet\MirrorNet
dotnet publish -c Release -r win-x64 --self-contained false
$env:GITLAB_TOKEN = "your-gitlab-token"
.\bin\Release\net10.0\win-x64\publish\MirrorNet.exe --to=gitlab
$env:GH_TOKEN = "your-github-token"
.\bin\Release\net10.0\win-x64\publish\MirrorNet.exe --to=github
```

Target repositories are preconfigured in `mirror.json`; you can also pass `--repo=owner/name.git`.
