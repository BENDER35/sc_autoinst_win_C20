#requires -Version 5.1
<#
.SYNOPSIS
    Despliega el autoinstalador en otros equipos Windows de la red local.

.DESCRIPTION
    Controlador multi-protocolo. Puede:
      * Descubrir equipos vivos y sus puertos (WinRM, SSH, SMB).
      * Copiar el paquete y ejecutar Install-Apps.ps1 por WinRM o SSH.
      * Generar instrucciones de modo "pull" para equipos sin credenciales.
      * Recoger los informes JSON de cada equipo en remote/reports/.

    Desde Linux funciona con PowerShell 7 (pwsh). WinRM con cuentas locales
    puede requerir ejecutar el controlador desde un Windows unido al dominio o
    usar SSH; el modo pull funciona siempre.

.PARAMETER InventoryPath
    Inventario JSON con los equipos. Ver remote-inventory.example.json.

.PARAMETER Method
    auto, winrm, ssh o pull. auto elige segun los puertos abiertos.

.PARAMETER ComputerName
    Equipos concretos (IP o nombre). Si se indica, no se lee el inventario.

.PARAMETER Discover
    Hace un barrido ping + puertos de la subred y muestra candidatos.

.PARAMETER Subnet
    Subred a explorar, por ejemplo 192.168.1. Sin mascara se asume /24.

.PARAMETER PackagePath
    ZIP a desplegar. Si no se indica se genera dist/sc_autoinst_win_C20-latest.zip.

.PARAMETER PackageUrl
    URL del ZIP para el modo pull (por defecto http://<ip-local>:8080/package.zip).

.PARAMETER Apply
    Instala de verdad. Sin este modificador se ejecuta -DryRun en los remotos.

.PARAMETER Yes
    Anade -Yes al instalador remoto (sin preguntas).

.PARAMETER PlanOnly
    Muestra el plan sin copiar ni ejecutar nada.

.PARAMETER ReportDir
    Carpeta local donde guardar los informes. Por defecto remote/reports.

.EXAMPLE
    .\Deploy-Remote.ps1 -Discover -Subnet 192.168.1 -PlanOnly

.EXAMPLE
    .\Deploy-Remote.ps1 -Method ssh -ComputerName 192.168.1.50 -Apply -Yes

.EXAMPLE
    .\Deploy-Remote.ps1 -Method pull -ComputerName 192.168.1.50,192.168.1.51
#>
[CmdletBinding()]
param(
    [string]$InventoryPath = (Join-Path -Path $PSScriptRoot -ChildPath 'remote-inventory.json'),
    [ValidateSet('auto', 'winrm', 'ssh', 'pull')][string]$Method = 'auto',
    [string[]]$ComputerName,
    [switch]$Discover,
    [string]$Subnet,
    [string]$PackagePath,
    [string]$PackageUrl,
    [switch]$Apply,
    [switch]$Yes,
    [switch]$PlanOnly,
    [switch]$PackageOnly,
    [string]$ReportDir = (Join-Path -Path $PSScriptRoot -ChildPath 'reports'),
    [int]$PortTimeoutMs = 600,
    [pscredential]$Credential
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:Results = @()
$script:RemoteWorkDir = $null

function Write-Log {
    param([string]$Message, [ValidateSet('INFO', 'WARN', 'ERROR', 'OK')][string]$Level = 'INFO')
    $color = switch ($Level) { 'WARN' { 'Yellow' } 'ERROR' { 'Red' } 'OK' { 'Green' } default { 'Gray' } }
    Write-Host ("[{0}] {1}" -f $Level, $Message) -ForegroundColor $color
}

function Get-RepoRoot {
    return (Split-Path -Parent $PSScriptRoot)
}

function Resolve-Package {
    param([string]$Path)
    if ($Path) {
        if (-not (Test-Path -LiteralPath $Path)) { throw "No existe el paquete: $Path" }
        return (Resolve-Path -LiteralPath $Path).Path
    }

    $root = Get-RepoRoot
    $dist = Join-Path $root 'dist'
    if (-not (Test-Path -LiteralPath $dist)) { New-Item -ItemType Directory -Path $dist -Force | Out-Null }

    $existing = @(Get-ChildItem -LiteralPath $dist -Filter '*.zip' -ErrorAction SilentlyContinue |
                  Sort-Object -Property LastWriteTime -Descending)
    if ($existing.Count -gt 0 -and -not (Test-Path -LiteralPath (Join-Path $root '.git'))) {
        return $existing[0].FullName
    }

    $zip = Join-Path $dist 'sc_autoinst_win_C20-latest.zip'
    if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }

    Write-Log "Generando paquete con Compress-Archive..."
    $items = @('Install-Apps.ps1', 'app-catalog.json', 'README.md', 'LICENSE', 'docs', 'remote')
    $paths = foreach ($item in $items) {
        $p = Join-Path $root $item
        if (Test-Path -LiteralPath $p) { $p }
    }
    Compress-Archive -Path $paths -DestinationPath $zip -Force
    return $zip
}

function Test-TcpPort {
    param([string]$Target, [int]$Port, [int]$TimeoutMs = 600)
    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $iar = $client.BeginConnect($Target, $Port, $null, $null)
        $ok = $iar.AsyncWaitHandle.WaitOne($TimeoutMs, $false)
        if ($ok -and $client.Connected) { $client.EndConnect($iar); return $true }
        return $false
    } catch {
        return $false
    } finally {
        $client.Close()
    }
}

function Get-Probe {
    param([string]$Target)
    $ports = @{}
    foreach ($p in @(22, 445, 5985, 5986)) { $ports[$p] = Test-TcpPort -Target $Target -Port $p -TimeoutMs $PortTimeoutMs }
    $name = $Target
    try { $name = [System.Net.Dns]::GetHostEntry($Target).HostName } catch { }
    $suggested = 'pull'
    if ($ports[5985] -or $ports[5986]) { $suggested = 'winrm' }
    elseif ($ports[22]) { $suggested = 'ssh' }
    return [pscustomobject]@{
        host = $Target
        name = $name
        winrm = [bool]($ports[5985] -or $ports[5986])
        ssh = [bool]$ports[22]
        smb = [bool]$ports[445]
        suggested = $suggested
    }
}

function Get-LocalIPv4 {
    if ($env:OS -eq 'Windows_NT') {
        $cfg = Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway } | Select-Object -First 1
        if ($cfg) { return $cfg.IPv4Address.IPAddress }
    } else {
        $line = (& ip -4 route show default 2>$null | Select-Object -First 1)
        if ($line -match 'src\s+(\d+\.\d+\.\d+\.\d+)') { return $Matches[1] }
        $line = (& hostname -I 2>$null)
        if ($line) { return (($line -split '\s+') | Where-Object { $_ -match '^\d+\.\d+\.\d+\.\d+$' } | Select-Object -First 1) }
    }
    return '127.0.0.1'
}

function Get-DetectedSubnet {
    $ip = Get-LocalIPv4
    $parts = $ip.Split('.')
    if ($parts.Count -eq 4) { return ($parts[0..2] -join '.') }
    return '192.168.1'
}

function Get-NeighborIPv4 {
    param([string]$Prefix)
    $ips = @()
    try {
        if ($env:OS -eq 'Windows_NT') {
            $ips = Get-NetNeighbor -AddressFamily IPv4 -ErrorAction Stop |
                   Where-Object { $_.State -in @('Reachable', 'Stale', 'Delay', 'Probe', 'Permanent') } |
                   Select-Object -ExpandProperty IPAddress
        } else {
            $out = & ip -4 neigh show 2>$null
            foreach ($line in $out) {
                if ($line -match '^(\d+\.\d+\.\d+\.\d+)\s' -and $line -notmatch '\b(FAILED|INCOMPLETE)\b') { $ips += $Matches[1] }
            }
        }
    } catch { }
    return @($ips | Where-Object { $_ -like "$Prefix.*" } | Sort-Object -Unique)
}

function Invoke-Discovery {
    param([string]$BaseSubnet)
    if ($BaseSubnet -match '/') {
        $BaseSubnet = ($BaseSubnet -split '/')[0]
    }
    $octets = $BaseSubnet.Split('.')
    if ($octets.Count -lt 3) { throw "Subred no valida: $BaseSubnet (se espera x.y.z)" }
    $prefix = ($octets[0..2] -join '.')
    Write-Log ("Explorando {0}.1-254 ..." -f $prefix)
    $ping = New-Object System.Net.NetworkInformation.Ping
    $tasks = @()
    foreach ($i in 1..254) {
        $target = "$prefix.$i"
        try { $tasks += [pscustomobject]@{ Ip = $target; Task = $ping.SendPingAsync($target, 700) } } catch { }
    }
    $alive = @()
    foreach ($t in $tasks) {
        try {
            if ($t.Task.Result.Status -eq 'Success') { $alive += $t.Ip }
        } catch { }
    }
    Write-Log ("Equipos que responden a ping: {0}" -f $alive.Count) 'OK'
    $neighbors = Get-NeighborIPv4 -Prefix $prefix
    if ($neighbors.Count -gt 0) {
        $alive = @(($alive + $neighbors) | Sort-Object -Unique)
        Write-Log ("Vecinos ARP en la subred: {0} (total a probar: {1})" -f $neighbors.Count, $alive.Count)
    }
    $probes = @()
    foreach ($ip in $alive) { $probes += Get-Probe -Target $ip }
    return $probes
}

function ConvertTo-PlainPassword {
    param([pscredential]$Cred)
    if (-not $Cred) { return $null }
    return $Cred.GetNetworkCredential().Password
}

function Resolve-TargetCredential {
    param([object]$Target)
    if ($Credential) { return $Credential }
    if (-not $Target.username) { return $null }
    $password = $null
    if ($Target.passwordEnv) {
        $password = [Environment]::GetEnvironmentVariable([string]$Target.passwordEnv)
    }
    if (-not $password -and $Target.password) { $password = [string]$Target.password }
    if (-not $password) {
        throw ("Falta la contrasena de {0}. Use passwordEnv o el parametro -Credential." -f $Target.host)
    }
    $secure = ConvertTo-SecureString -String $password -AsPlainText -Force
    return New-Object System.Management.Automation.PSCredential([string]$Target.username, $secure)
}

function New-InstallArgs {
    param([object]$Target)
    if ($Target.installArgs) { return @($Target.installArgs) }
    if ($Apply) { return @('-Yes') }
    return @('-DryRun')
}

function Invoke-WinRMDeploy {
    param([object]$Target, [string]$Package, [string]$WorkDir, [string[]]$InstallArgs)
    $cred = Resolve-TargetCredential -Target $Target
    if (-not $cred) { throw "WinRM necesita usuario y contrasena." }
    Write-Log ("WinRM -> {0}" -f $Target.host)
    $session = New-PSSession -ComputerName $Target.host -Credential $cred -Authentication Negotiate -ErrorAction Stop
    try {
        $null = Invoke-Command -Session $session -ScriptBlock {
            param($dir) New-Item -ItemType Directory -Force -Path $dir | Out-Null
        } -ArgumentList $WorkDir
        $remoteZip = Join-Path $WorkDir 'package.zip'
        Copy-Item -LiteralPath $Package -Destination $remoteZip -ToSession $session -Force
        $argsJson = ConvertTo-Json -InputObject @($InstallArgs) -Compress
        $run = Invoke-Command -Session $session -ScriptBlock {
            param($dir, $argsJson)
            $zip = Join-Path $dir 'package.zip'
            Expand-Archive -LiteralPath $zip -DestinationPath $dir -Force
            $installer = Get-ChildItem -Path $dir -Filter 'Install-Apps.ps1' -Recurse -File | Select-Object -First 1
            if (-not $installer) { return [pscustomobject]@{ ExitCode = 127; Report = $null } }
            $report = Join-Path $dir 'informe.json'
            $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $installer.FullName) + @($argsJson | ConvertFrom-Json) + @('-ReportPath', $report)
            $p = Start-Process -FilePath 'powershell.exe' -ArgumentList $argList -Wait -PassThru -NoNewWindow
            if (Test-Path -LiteralPath $report) { Copy-Item -LiteralPath $report -Destination (Join-Path $dir 'informe-remoto.json') -Force }
            return [pscustomobject]@{ ExitCode = $p.ExitCode; Report = (Join-Path $dir 'informe-remoto.json') }
        } -ArgumentList $WorkDir, $argsJson
        $dest = Join-Path $ReportDir ("{0}.json" -f $Target.name)
        if ($run.Report) {
            try { Copy-Item -FromSession $session -LiteralPath $run.Report -Destination $dest -Force } catch { Write-Log "No se pudo copiar el informe de $($Target.host)" 'WARN' }
        }
        return [pscustomobject]@{ Status = $(if ($run.ExitCode -eq 0) { 'ok' } else { 'failed' }); ExitCode = $run.ExitCode; Report = $dest }
    } finally {
        Remove-PSSession -Session $session -ErrorAction SilentlyContinue
    }
}

function Invoke-SshDeploy {
    param([object]$Target, [string]$Package, [string]$WorkDir, [string[]]$InstallArgs)
    $ssh = Get-Command ssh -ErrorAction SilentlyContinue
    $scp = Get-Command scp -ErrorAction SilentlyContinue
    if (-not $ssh -or -not $scp) { throw "No se encuentran ssh/scp en el controlador." }
    if (-not $Target.sshUser) { throw "Falta sshUser en el inventario." }
    $user = [string]$Target.sshUser
    $remote = "{0}@{1}" -f $user, $Target.host
    $sshArgs = @('-o', 'BatchMode=yes', '-o', 'StrictHostKeyChecking=accept-new')
    if ($Target.sshKey) { $sshArgs += @('-i', [Environment]::ExpandEnvironmentVariables([string]$Target.sshKey)) }
    $sshArgs += $remote
    $remoteDir = $WorkDir.Replace('\', '/')

    Write-Log ("SSH -> {0}" -f $remote)
    $mkdir = "New-Item -ItemType Directory -Force -Path '$WorkDir' | Out-Null"
    $encMk = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($mkdir))
    & ssh @sshArgs ("powershell -NoProfile -EncodedCommand {0}" -f $encMk)
    if ($LASTEXITCODE -ne 0) { throw "No se pudo crear $WorkDir en $($Target.host)." }

    $dest = "{0}:{1}/package.zip" -f $remote, $remoteDir
    & scp @sshArgs $Package $dest
    if ($LASTEXITCODE -ne 0) { throw "No se pudo copiar el paquete a $($Target.host)." }

    $argString = ($InstallArgs | ForEach-Object { "'" + ($_ -replace "'", "''") + "'" }) -join ', '
    $remoteScript = @"
Expand-Archive -LiteralPath '$WorkDir\package.zip' -DestinationPath '$WorkDir' -Force
`$installer = Get-ChildItem -Path '$WorkDir' -Filter 'Install-Apps.ps1' -Recurse -File | Select-Object -First 1
`$report = Join-Path '$WorkDir' 'informe.json'
`$a = @('-NoProfile','-ExecutionPolicy','Bypass','-File',`$installer.FullName) + @($argString) + @('-ReportPath',`$report)
`$p = Start-Process -FilePath 'powershell.exe' -ArgumentList `$a -Wait -PassThru -NoNewWindow
exit `$p.ExitCode
"@
    $encRun = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($remoteScript))
    & ssh @sshArgs ("powershell -NoProfile -EncodedCommand {0}" -f $encRun)
    $code = $LASTEXITCODE

    $localReport = Join-Path $ReportDir ("{0}.json" -f $Target.name)
    & scp @sshArgs ("{0}:{1}/informe.json" -f $remote, $remoteDir) $localReport 2>$null
    $status = if ($code -eq 0) { 'ok' } else { 'failed' }
    return [pscustomobject]@{ Status = $status; ExitCode = $code; Report = $localReport }
}

function Show-PullInstructions {
    param([object]$Target, [string]$Url, [string[]]$InstallArgs)
    $ip = Get-LocalIPv4
    if (-not $Url) { $Url = "http://{0}:8080/package.zip" -f $ip }
    $reportUrl = $Url -replace '/package\.zip$', '/report'
    $bootstrapUrl = $Url -replace '/package\.zip$', '/bootstrap.ps1'
    $argJson = ConvertTo-Json -InputObject @($InstallArgs) -Compress
    Write-Host ''
    Write-Host ("--- {0} ({1}) : modo pull ---" -f $Target.name, $Target.host) -ForegroundColor Cyan
    Write-Host "En el equipo Windows, abrir PowerShell y ejecutar:"
    Write-Host ("  iwr -UseBasicParsing '{0}' -OutFile `$env:TEMP\bootstrap.ps1" -f $bootstrapUrl)
    Write-Host ("  & `$env:TEMP\bootstrap.ps1 -PackageUrl '{0}' -InstallArgs '{1}' -ReportUploadUrl '{2}'" -f $Url, $argJson, $reportUrl)
    Write-Host "  (o ejecutar remote/Bootstrap-Remote.ps1 con esos parametros)"
    Write-Host "Servidor: python3 remote/Start-PackageServer.py"
    Write-Host ''
}

if ($PackageOnly) {
    $pkg = Resolve-Package -Path $PackagePath
    Write-Log ("Paquete listo: {0}" -f $pkg) 'OK'
    return
}

# Cargar objetivos
$targets = @()
if ($ComputerName) {
    foreach ($c in $ComputerName) {
        $targets += [pscustomobject]@{ name = $c; host = $c; method = $Method; installArgs = $null; sshUser = $null; sshKey = $null; username = $null; passwordEnv = $null; password = $null }
    }
} elseif ($Discover) {
    $probes = Invoke-Discovery -BaseSubnet $(if ($Subnet) { $Subnet } else { Get-DetectedSubnet })
    Write-Host ''
    Write-Host ('{0,-16} {1,-24} {2,-7} {3,-6} {4,-5} {5}' -f 'IP', 'Nombre', 'WinRM', 'SSH', 'SMB', 'Sugerido')
    Write-Host ('-' * 82)
    foreach ($p in $probes) {
        Write-Host ('{0,-16} {1,-24} {2,-7} {3,-6} {4,-5} {5}' -f $p.host, $p.name, $p.winrm, $p.ssh, $p.smb, $p.suggested)
    }
    Write-Host ''
    Write-Log "Use -ComputerName o rellene remote-inventory.json para desplegar." 'INFO'
    return
} else {
    if (-not (Test-Path -LiteralPath $InventoryPath)) {
        throw "No existe $InventoryPath. Copie remote-inventory.example.json o use -ComputerName/-Discover."
    }
    $inv = Get-Content -LiteralPath $InventoryPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $targets = @($inv.targets)
    if ($inv.defaults -and $inv.defaults.method -and $Method -eq 'auto') { $Method = [string]$inv.defaults.method }
    if ($inv.defaults -and $inv.defaults.remoteWorkDir) { $script:RemoteWorkDir = [string]$inv.defaults.remoteWorkDir }
}

$workDir = if ($script:RemoteWorkDir) { $script:RemoteWorkDir } else { 'C:\ProgramData\AutoInstall' }
if (-not (Test-Path -LiteralPath $ReportDir)) { New-Item -ItemType Directory -Path $ReportDir -Force | Out-Null }

# Resolver paquete
$package = $null
if (-not $PlanOnly -and -not ($Method -eq 'pull' -or ($targets | Where-Object { $_.method -eq 'pull' }))) {
    $package = Resolve-Package -Path $PackagePath
    Write-Log ("Paquete: {0}" -f $package)
}

$summary = @()
foreach ($t in $targets) {
    $name = if ($t.name) { [string]$t.name } else { [string]$t.host }
    $targetMethod = if ($t.method -and $t.method -ne 'auto') { [string]$t.method } else { $Method }
    if ($targetMethod -eq 'auto') {
        $probe = Get-Probe -Target $t.host
        $targetMethod = $probe.suggested
        Write-Log ("{0}: puertos -> WinRM={1} SSH={2} SMB={3}; metodo {4}" -f $t.host, $probe.winrm, $probe.ssh, $probe.smb, $targetMethod)
    }

    if ($PlanOnly) {
        Write-Host ("PLAN  {0,-18} {1,-16} {2,-7} args={3}" -f $name, $t.host, $targetMethod, ((New-InstallArgs -Target $t) -join ' '))
        $summary += [pscustomobject]@{ name = $name; host = $t.host; method = $targetMethod; status = 'planned' }
        continue
    }

    try {
        if ($targetMethod -eq 'pull') {
            Show-PullInstructions -Target ([pscustomobject]@{ name = $name; host = $t.host }) -Url $PackageUrl -InstallArgs (New-InstallArgs -Target $t)
            $summary += [pscustomobject]@{ name = $name; host = $t.host; method = 'pull'; status = 'instructions' }
        } elseif ($targetMethod -eq 'winrm') {
            $r = Invoke-WinRMDeploy -Target ([pscustomobject]@{ name = $name; host = $t.host; username = $t.username; passwordEnv = $t.passwordEnv; password = $t.password }) -Package $package -WorkDir $workDir -InstallArgs (New-InstallArgs -Target $t)
            $summary += [pscustomobject]@{ name = $name; host = $t.host; method = 'winrm'; status = $r.Status; exit = $r.ExitCode; report = $r.Report }
        } elseif ($targetMethod -eq 'ssh') {
            $r = Invoke-SshDeploy -Target ([pscustomobject]@{ name = $name; host = $t.host; sshUser = $t.sshUser; sshKey = $t.sshKey }) -Package $package -WorkDir $workDir -InstallArgs (New-InstallArgs -Target $t)
            $summary += [pscustomobject]@{ name = $name; host = $t.host; method = 'ssh'; status = $r.Status; exit = $r.ExitCode; report = $r.Report }
        } else {
            throw "Metodo no soportado: $targetMethod"
        }
    } catch {
        Write-Log ("{0}: {1}" -f $name, $_.Exception.Message) 'ERROR'
        $summary += [pscustomobject]@{ name = $name; host = $t.host; method = $targetMethod; status = 'error'; error = $_.Exception.Message }
    }
}

if (-not $PlanOnly -and $summary.Count -gt 0) {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $out = Join-Path $ReportDir ("summary-{0}.json" -f $stamp)
    $summary | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $out -Encoding UTF8
    Write-Log ("Resumen: {0}" -f $out) 'OK'
}
