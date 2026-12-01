# Guía didáctica: Autoinstalador de aplicaciones (Linux → Windows)

[Español](README.md) · [English](README_EN.md) · [Bable/Asturianu](README_AST.md) · [Guía ES](GUIA_DIDACTICA.md) · [Guía EN](GUIA_DIDACTICA_EN.md) · [Guía AST](GUIA_DIDACTICA_AST.md)

## Oxetivu

Aprender a usar `Install-Apps.ps1` pasu a pasu, entender cada opción y comprobar el resultáu.

## Antes d’empezar

Instalador automáticu pa Windows 10/11 que reproduce, con equivalentes nativos, l’ software instalado en un equipo Ubuntu 26.04.1. Antes de instalar, inspecciona les particiones, calcula cuántos GB caben y descarta lo que non cabe.

## Pasu 1. Preparar l’entornu

```bash
git clone https://github.com/BENDER35/sc_autoinst_win_C20.git
cd sc_autoinst_win_C20
chmod +x Install-Apps.ps1
```

## Pasu 2. Probar de forma segura

Executa primero l’ayuda o’l modo simulación (si esiste) y llee la salida:

```bash
./Install-Apps.ps1 --help
```

## Pasu 3. Executar un casu real

```bash
.\Install-Apps.ps1 -ListOnly
.\Install-Apps.ps1 -DryRun
.\Install-Apps.ps1 -Yes -ReportPath .\informe.json
.\Install-Apps.ps1 -Drive D: -Category Navegacion,Multimedia -Yes
.\Install-Apps.ps1 -Force -ExcludeId winrar,edge -Manager scoop
.\Install-Apps.ps1 -DryRun -SkipSpaceCheck
```

## Pasu 4. Comprobar

- Mira los ficheros xeneraos y la salida de terminal.
- Usa `git status` pa confirmar que nun hai cambeos inesperaos.
- Si da fallu, vuelve executar con `--help` y revisa los requisitos.

## Exercicios

1. Executa el script con cada opción principal y anota les diferencies.
2. Cambia un parámetru y esplica cómo cambia’l resultáu.
3. Restaura l’estáu inicial con `git checkout -- .`.

## Problemes habituales

| Síntoma | Aición |
|---|---|
| `Permission denied` | `chmod +x Install-Apps.ps1` |
| Falta un módulu de Python | `python3 -m pip install <módulu>` |
| L’espeyu nun sincroniza | Comprueba los secretos `GITLAB_TOKEN` / `GH_TOKEN` |

## Glosariu

- **script**: ficheru con instrucciones pa automatizar una xera.
- **espeyu**: copia idéntica del repositoriu n’otra plataforma.
- **dry-run**: simulación que nun cambia nada.

Pa más contestu: Instalador automático para Windows 10/11 que reproduce, con equivalentes nativos, el software instalado en un equipo Ubuntu 26.04.1. Antes de instalar, inspecciona las particiones, calcula cuántos GB caben y descarta lo que no cabe..

## Apéndiz: Windows

1. Instala WSL2 con `wsl --install` y trabaya dende la distro Ubuntu.
2. Pa sincronizar espeyos dende PowerShell, define `GITLAB_TOKEN` o `GH_TOKEN` y executa’l `.ps1` correspondiente en `scripts/`.
3. Comprueba’l resultáu con `git status` y `git ls-remote` en dambes plataformes.


## Apéndiz: Android

1. Instala Termux dende F-Droid (non de Google Play) y executa `pkg update && pkg install git openssh`.
2. Clona’l repositoriu: `git clone <url> && cd <repo>`.
3. Pa sincronizar espeyos dende’l móvil, define `GITLAB_TOKEN` o `GH_TOKEN` y executa `scripts/mirror-to-gitlab.termux.sh` o `scripts/mirror-to-github.termux.sh`.
4. Comprueba con `git status`, `git ls-remote` y viendo los cambios na otra plataforma.

## Apéndiz: otros equipos de la rede llocal

1. Descubre candidatos: `pwsh ./remote/Deploy-Remote.ps1 -Discover -Subnet 192.168.1`.
2. Sin credenciales, arranca’l servidor: `python3 remote/Start-PackageServer.py` y executa’l comandu qu’amuesa en cada Windows.
3. Con credenciales, copia `remote/remote-inventory.example.json` a `remote/remote-inventory.json`, rellena los equipos y prueba `pwsh ./remote/Deploy-Remote.ps1 -PlanOnly` enantes de `-Apply`.
4. Los informes queden en `remote/reports/`. Guía completa: [REMOTE-DEPLOYMENT.md](docs/REMOTE-DEPLOYMENT.md).


## Apéndiz: versión de Windows (.NET)

1. Instala’l SDK de .NET 10 y abre PowerShell en `dotnet/MirrorNet`.
2. Compila con `dotnet publish -c Release -r win-x64 --self-contained false`.
3. Define `GITLAB_TOKEN` o `GH_TOKEN` y executa `MirrorNet.exe --to=gitlab` o `--to=github`.
4. El programa comprueba cada códigu de salida de `git` y avisa si da fallu daqué.
