# Didactic guide: Autoinstalador de aplicaciones (Linux → Windows)

[Español](README.md) · [English](README_EN.md) · [Bable/Asturianu](README_AST.md) · [Guía ES](GUIA_DIDACTICA.md) · [Guía EN](GUIA_DIDACTICA_EN.md) · [Guía AST](GUIA_DIDACTICA_AST.md)

## Goal

Learn how to use `Install-Apps.ps1` step by step, understand each option and verify the result.

## Before you start

Instalador automático para Windows 10/11 que reproduce, con equivalentes nativos, el software instalado en un equipo Ubuntu 26.04.1. Antes de instalar, inspecciona las particiones, calcula cuántos GB caben y descarta lo que no cabe.

## Step 1. Prepare the environment

```bash
git clone https://github.com/BENDER35/sc_autoinst_win_C20.git
cd sc_autoinst_win_C20
chmod +x Install-Apps.ps1
```

## Step 2. Test safely

Run the help or dry-run mode first (if available) and read the output:

```bash
./Install-Apps.ps1 --help
```

## Step 3. Run a real case

```bash
.\Install-Apps.ps1 -ListOnly
.\Install-Apps.ps1 -DryRun
.\Install-Apps.ps1 -Yes -ReportPath .\informe.json
.\Install-Apps.ps1 -Drive D: -Category Navegacion,Multimedia -Yes
.\Install-Apps.ps1 -Force -ExcludeId winrar,edge -Manager scoop
.\Install-Apps.ps1 -DryRun -SkipSpaceCheck
```

## Step 4. Verify

- Check the generated files and terminal output.
- Run `git status` to confirm no unexpected changes.
- If something fails, rerun with `--help` and review the requirements.

## Exercises

1. Run the script with each main option and note the differences.
2. Change one parameter and explain how the result changes.
3. Restore the initial state with `git checkout -- .`.

## Troubleshooting

| Symptom | Action |
|---|---|
| `Permission denied` | `chmod +x Install-Apps.ps1` |
| Missing Python module | `python3 -m pip install <module>` |
| Mirror not syncing | Check `GITLAB_TOKEN` / `GH_TOKEN` secrets |

## Glossary

- **script**: file with instructions to automate a task.
- **mirror**: identical copy of the repository on another platform.
- **dry-run**: simulation that changes nothing.

For more context: Instalador automático para Windows 10/11 que reproduce, con equivalentes nativos, el software instalado en un equipo Ubuntu 26.04.1. Antes de instalar, inspecciona las particiones, calcula cuántos GB caben y descarta lo que no cabe..

## Appendix: Windows

1. Install WSL2 with `wsl --install` and work from the Ubuntu distribution.
2. To sync mirrors from PowerShell, set `GITLAB_TOKEN` or `GH_TOKEN` and run the corresponding `.ps1` in `scripts/`.
3. Verify with `git status` and `git ls-remote` on both platforms.


## Appendix: Android

1. Install Termux from F-Droid (not Google Play) and run `pkg update && pkg install git openssh`.
2. Clone the repository: `git clone <url> && cd <repo>`.
3. To sync mirrors from your phone, set `GITLAB_TOKEN` or `GH_TOKEN` and run `scripts/mirror-to-gitlab.termux.sh` or `scripts/mirror-to-github.termux.sh`.
4. Verify with `git status`, `git ls-remote` and by checking the changes on the other platform.

## Appendix: other computers on the local network

1. Discover candidates: `pwsh ./remote/Deploy-Remote.ps1 -Discover -Subnet 192.168.1`.
2. Without credentials, start the server: `python3 remote/Start-PackageServer.py`, then run the printed command on each Windows host.
3. With credentials, copy `remote/remote-inventory.example.json` to `remote/remote-inventory.json`, fill in the hosts, and test `pwsh ./remote/Deploy-Remote.ps1 -PlanOnly` before `-Apply`.
4. Reports are stored in `remote/reports/`. Full guide: [REMOTE-DEPLOYMENT.md](docs/REMOTE-DEPLOYMENT.md).


## Appendix: Windows (.NET) version

1. Install the .NET 10 SDK and open PowerShell in `dotnet/MirrorNet`.
2. Publish with `dotnet publish -c Release -r win-x64 --self-contained false`.
3. Set `GITLAB_TOKEN` or `GH_TOKEN` and run `MirrorNet.exe --to=gitlab` or `--to=github`.
4. The program checks every `git` exit code and reports failures.
