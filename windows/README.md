# Windows — 1. Ver el catálogo completo

Versión Windows de este repo.

- Lanzador/es en raíz: `Install-Apps.ps1`

Uso:

```powershell
 powershell -ExecutionPolicy Bypass -File windows\sc-autoinst-win-c20.ps1 --list
 windows\sc-autoinst-win-c20.cmd
```

El lanzador detecta .exe publicado, proyecto .NET, lanzador PowerShell/CMD de la raíz, Python, Java o shell vía WSL (ver PLATAFORMAS.md).
