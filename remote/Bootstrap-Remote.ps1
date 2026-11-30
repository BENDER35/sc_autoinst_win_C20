#requires -Version 5.1
<#
.SYNOPSIS
    Descarga y ejecuta el autoinstalador en un equipo Windows (modo pull).

.DESCRIPTION
    Pensado para ejecutarse en cada Windows de la red local. Descarga el ZIP desde
    el servidor de paquetes, lo extrae, ejecuta Install-Apps.ps1 y, si se indica,
    sube el informe al servidor central.

.EXAMPLE
    .\Bootstrap-Remote.ps1 -PackageUrl http://192.168.1.23:8080/package.zip -InstallArgs '-DryRun'

.EXAMPLE
    .\Bootstrap-Remote.ps1 -PackageUrl http://192.168.1.23:8080/package.zip `
        -InstallArgs '-Yes' -ReportUploadUrl http://192.168.1.23:8080/report
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$PackageUrl,
    [string]$WorkDir = (Join-Path -Path $env:ProgramData -ChildPath 'AutoInstall'),
    [string[]]$InstallArgs = @('-DryRun'),
    [string]$ReportUploadUrl,
    [switch]$DownloadOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls11
} catch { }

# Acepta tanto una lista normal como un JSON: '["-Yes","-ReserveGB","10"]'
if ($InstallArgs.Count -eq 1 -and $InstallArgs[0].TrimStart().StartsWith('[')) {
    $InstallArgs = @($InstallArgs[0] | ConvertFrom-Json)
}

if (-not (Test-Path -LiteralPath $WorkDir)) {
    New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null
}

$zip = Join-Path $WorkDir 'package.zip'
Write-Host "[INFO] Descargando $PackageUrl"
Invoke-WebRequest -Uri $PackageUrl -OutFile $zip -UseBasicParsing
Write-Host "[INFO] Extrayendo en $WorkDir"
Expand-Archive -LiteralPath $zip -DestinationPath $WorkDir -Force

$installer = Get-ChildItem -Path $WorkDir -Filter 'Install-Apps.ps1' -Recurse -File | Select-Object -First 1
if (-not $installer) { throw "El paquete no contiene Install-Apps.ps1" }
if ($DownloadOnly) {
    Write-Host "[OK] Paquete descargado y extraido en $WorkDir"
    Write-Host "[OK] Instalador: $($installer.FullName)"
    exit 0
}

$report = Join-Path $WorkDir 'informe.json'
$argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $installer.FullName) +
           @($InstallArgs) +
           @('-ReportPath', $report)
if ($ReportUploadUrl) { $argList += @('-ReportUploadUrl', $ReportUploadUrl) }

Write-Host "[INFO] Ejecutando: powershell.exe $($argList -join ' ')"
$p = Start-Process -FilePath 'powershell.exe' -ArgumentList $argList -Wait -PassThru -NoNewWindow
Write-Host "[INFO] Codigo de salida: $($p.ExitCode)"
if (Test-Path -LiteralPath $report) { Write-Host "[INFO] Informe local: $report" }
exit $p.ExitCode
