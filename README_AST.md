# Autoinstalador de aplicaciones (Linux → Windows)

[Español](README.md) · [English](README_EN.md) · [Bable/Asturianu](README_AST.md) · [Guía ES](GUIA_DIDACTICA.md) · [Guía EN](GUIA_DIDACTICA_EN.md) · [Guía AST](GUIA_DIDACTICA_AST.md)

> Documentación en castellán, inglés y bable/asturianu.

## Descripción

Instalador automáticu pa Windows 10/11 que reproduce, con equivalentes nativos, l’ software instalado en un equipo Ubuntu 26.04.1. Antes de instalar, inspecciona les particiones, calcula cuántos GB caben y descarta lo que non cabe.

## Ficheros principales

- `Install-Apps.ps1`


## Requisitos

- Git y un terminal con Bash (Linux, macOS o WSL).
- Python 3 o PowerShell, según el script.
- Permisos d’execución: `chmod +x *.sh`.

## Instalación

```bash
git clone https://github.com/BENDER35/sc_autoinst_win_C20.git
cd sc_autoinst_win_C20
chmod +x *.sh scripts/*.sh 2>/dev/null || true
```

## Usu

```bash
.\Install-Apps.ps1 -ListOnly
.\Install-Apps.ps1 -DryRun
.\Install-Apps.ps1 -Yes -ReportPath .\informe.json
.\Install-Apps.ps1 -Drive D: -Category Navegacion,Multimedia -Yes
.\Install-Apps.ps1 -Force -ExcludeId winrar,edge -Manager scoop
.\Install-Apps.ps1 -DryRun -SkipSpaceCheck
```

Usa siempres `--help` pa ver les opciones reales.

## Espeyu automáticu

Sincronización bidireccional GitHub ↔ GitLab con GitHub Actions y GitLab CI. Los tokens guárden(se) como secretos (`GITLAB_TOKEN` en GitHub, `GH_TOKEN` en GitLab).

- GitHub: `BENDER35/sc_autoinst_win_C20`
- GitLab: `BENDER_5000/sc_autoinst_win_C20`

Pa forzar una sincronización manual, executa `scripts/mirror-to-gitlab.sh` o `scripts/mirror-to-github.sh`.

## Llicencia

Mira el ficheru `LICENSE` del repositoriu.

## Usu en Windows

- **WSL2 (recomendáu):** executar `wsl --install`, abrir Ubuntu y executar los scripts `.sh` como en Linux.
- **PowerShell nativu:** los scripts d’espeyu tienen versión `.ps1` en `scripts/`:

```powershell
$env:GITLAB_TOKEN = "el-to-token-de-gitlab"
.\scripts\mirror-to-gitlab.ps1
$env:GH_TOKEN = "el-to-token-de-github"
.\scripts\mirror-to-github.ps1
```

- Si’l script principal ye solo Bash, executalu dende WSL o Git Bash.


## Usu n'Android

- **Termux (recomendáu):** instala Termux dende F-Droid y executa `pkg update && pkg install git openssh`; dempués clona’l repositoriu con `git clone <url>`.
- **Scripts d’espeyu pa Termux:** tan en `scripts/` col sufixu `.termux.sh`:

```bash
export GITLAB_TOKEN="el-to-token-de-gitlab"
./scripts/mirror-to-gitlab.termux.sh
export GH_TOKEN="el-to-token-de-github"
./scripts/mirror-to-github.termux.sh
```

- Los scripts `.sh` orixinales tamién funcionen en Termux. Si una ferramienta rique escritoriu, usa `proot-distro install ubuntu`.

## Otros equipos de la rede llocal

Sí. La carpeta `remote/` amiesta un controlador pa desplegar l'instalador n'otros
Windows de la rede llocal y recoyer los informes:

- **Descubrir equipos:** `pwsh ./remote/Deploy-Remote.ps1 -Discover -Subnet 192.168.1`
- **Mou pull (sin credenciales):** `python3 remote/Start-PackageServer.py` y executar
  el comandu qu'amuesa en cada Windows.
- **Mou SSH:** `pwsh ./remote/Deploy-Remote.ps1 -Method ssh -Apply`
- **Mou WinRM:** `pwsh ./remote/Deploy-Remote.ps1 -Method winrm -Apply`

Guía completa (ES/EN/AST), inventariu d'exemplu y solución de problemes:
[docs/REMOTE-DEPLOYMENT.md](docs/REMOTE-DEPLOYMENT.md).


## Versión de Windows (.NET)

L’espeyu tamién ta implementáu en C#/.NET 10 en `dotnet/MirrorNet`:

```powershell
cd dotnet\MirrorNet
dotnet publish -c Release -r win-x64 --self-contained false
$env:GITLAB_TOKEN = "el-to-token-de-gitlab"
.\bin\Release\net10.0\win-x64\publish\MirrorNet.exe --to=gitlab
$env:GH_TOKEN = "el-to-token-de-github"
.\bin\Release\net10.0\win-x64\publish\MirrorNet.exe --to=github
```

Los repositorios de destino vienen configuraos en `mirror.json`; tamién puedes indicar `--repo=owner/name.git`.
