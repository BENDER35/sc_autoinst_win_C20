# Despliegue en otros equipos de la red local

**Respuesta corta:** sí. Este equipo puede actuar como central: descubre los
Windows de la LAN, les envía el paquete y recoge los informes. Hay tres formas,
de menos a más privilegios:

| Modo | Qué necesita | Cuándo usarlo |
|---|---|---|
| **Pull** | Nada en el Windows salvo PowerShell y acceso HTTP al servidor. | No tienes credenciales o no quieres abrir puertos de administración. |
| **SSH** | OpenSSH Server activo y una clave o contraseña. | Ya administras los equipos por SSH. |
| **WinRM** | `Enable-PSRemoting` y usuario administrador. | Flota Windows gestionada; controlador Windows es lo más fiable. |

> Importante: el script **no** adivina contraseñas ni accede a equipos sin
> credenciales. El modo pull no necesita credenciales porque el comando se ejecuta
> en el propio Windows.

---

## 1. Descubrir equipos

```powershell
pwsh ./remote/Deploy-Remote.ps1 -Discover -Subnet 192.168.1
```

Hace ping a `.1-254`, añade los vecinos de la tabla ARP (equipos que no responden a
ping pero están en la red) y prueba los puertos 22 (SSH), 445 (SMB), 5985/5986 (WinRM).
Salida de ejemplo:

```
IP               Nombre                   WinRM   SSH    SMB   Sugerido
192.168.1.50     pc-salon.home            True    True   True  winrm
192.168.1.51     pc-oficina.home          False   True   True  ssh
192.168.1.52     portatil.home            False   False  False pull
```

Si no aparece ningún Windows, puede estar apagado, en otra VLAN, con el firewall
cerrado o sin responder a ping. Usa `-ComputerName` con la IP conocida.

---

## 2. Modo pull (recomendado para empezar)

En este equipo Linux:

```bash
python3 remote/Start-PackageServer.py
```

El servidor imprime la IP y el comando que hay que ejecutar en cada Windows:

```powershell
iwr -UseBasicParsing 'http://192.168.1.23:8080/bootstrap.ps1' -OutFile $env:TEMP\bootstrap.ps1
& $env:TEMP\bootstrap.ps1 -PackageUrl 'http://192.168.1.23:8080/package.zip' -InstallArgs '-DryRun'
```

Cuando la simulación sea correcta, cambia `'-DryRun'` por `'-Yes'`. Para enviar el
informe de vuelta:

```powershell
& $env:TEMP\bootstrap.ps1 -PackageUrl 'http://192.168.1.23:8080/package.zip' `
    -InstallArgs '-Yes' -ReportUploadUrl 'http://192.168.1.23:8080/report'
```

Los informes aparecen en `remote/reports/`. El servidor también sirve
`/bootstrap.ps1`, `/package.zip` y `/health`.

Si Windows bloquea la descarga, permite PowerShell en el firewall o usa
`-UseBasicParsing` (ya incluido) y una ruta `http://` de la LAN.

---

## 3. Modo SSH

En cada Windows (PowerShell como administrador):

```powershell
Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
Set-Service -Name sshd -StartupType Automatic
Start-Service sshd
New-NetFirewallRule -Name sshd -DisplayName 'OpenSSH Server' -Enabled True `
  -Direction Inbound -Protocol TCP -Action Allow -LocalPort 22
```

Copia tu clave pública a `C:\ProgramData\ssh\administrators_authorized_keys` (para
administradores) o usa el perfil del usuario. Después, desde este equipo:

```bash
cp remote/remote-inventory.example.json remote/remote-inventory.json
# edita host, sshUser y sshKey
pwsh ./remote/Deploy-Remote.ps1 -Method ssh -PlanOnly
pwsh ./remote/Deploy-Remote.ps1 -Method ssh -Apply
```

El controlador copia el ZIP con `scp`, lo extrae y ejecuta `Install-Apps.ps1` con
`-EncodedCommand` para evitar problemas de comillas. El informe se trae a
`remote/reports/<equipo>.json`.

---

## 4. Modo WinRM

En cada Windows (PowerShell como administrador):

```powershell
Enable-PSRemoting -Force
Set-Item WSMan:\localhost\Client\TrustedHosts -Value '192.168.1.23' -Force
# Si el controlador está en el mismo dominio, TrustedHosts no es necesario.
```

En el controlador Windows:

```powershell
.\remote\Deploy-Remote.ps1 -ComputerName 192.168.1.50 -Method winrm -PlanOnly
.\remote\Deploy-Remote.ps1 -ComputerName 192.168.1.50 -Method winrm -Apply
```

Credenciales: usa el inventario con `passwordEnv` (recomendado) o `-Credential`:

```powershell
$env:PC_SALON_PASS = 'la-contrasena'
# remote-inventory.json -> "username": "Administrador", "passwordEnv": "PC_SALON_PASS"
```

**Desde Linux** `New-PSSession -Authentication Negotiate` puede fallar con cuentas
locales. Si ocurre, usa un controlador Windows, el modo SSH o el modo pull.

---

## 5. Inventario y secretos

Copia el ejemplo y edítalo:

```bash
cp remote/remote-inventory.example.json remote/remote-inventory.json
```

```json
{
  "defaults": { "method": "auto", "remoteWorkDir": "C:\\ProgramData\\AutoInstall" },
  "targets": [
    { "name": "PC-SALON", "host": "192.168.1.50", "method": "auto",
      "username": "Administrador", "passwordEnv": "PC_SALON_PASS",
      "installArgs": ["-DryRun"] },
    { "name": "PC-OFICINA", "host": "192.168.1.51", "method": "ssh",
      "sshUser": "admin", "sshKey": "~/.ssh/id_ed25519",
      "installArgs": ["-Yes"] }
  ]
}
```

- `remote-inventory.json` está en `.gitignore`: **nunca** se sube.
- Mejor `passwordEnv` que `password` en texto plano.
- `installArgs` permite `-DryRun`, `-Yes`, `-Category`, `-ReserveGB`, etc.

---

## 6. Seguridad

- El paquete y los informes viajan por HTTP en la LAN. Para redes no confiables,
  usa SSH/WinRM o pon HTTPS delante del servidor.
- El modo pull solo sirve los archivos del instalador; no expone el repositorio ni
  secretos.
- No ejecutes el modo `-Apply` sin probar antes `-DryRun`.
- Revisa el informe de cada equipo: `remote/reports/`.
- Los equipos deben estar actualizados y con el firewall configurado.

---

## 7. Problemas frecuentes

| Síntoma | Causa probable | Solución |
|---|---|---|
| No aparece ningún equipo | VLAN, firewall o equipos dormidos | Usa `-ComputerName` o revisa la subred. |
| `WinRM necesita usuario y contrasena` | Falta `username`/`passwordEnv` | Añádelos o usa `-Credential`. |
| WinRM falla desde Linux | Negotiate/NTLM no disponible | Controlador Windows, SSH o pull. |
| `No se pudo copiar el paquete` | `scp`/SSH o ruta remota | Comprueba `sshd`, clave y permisos. |
| El informe no llega | `-ReportUploadUrl` mal o firewall | Prueba `http://IP:8080/health`. |
| El comando remoto se queda colgado | Instalador pide confirmación | Usa `-Yes` en `installArgs`. |

---

# English

**Short answer:** yes. This machine can act as the central controller: discover
Windows hosts on the LAN, push the package, and collect reports. Three modes:

1. **Pull** — no credentials needed; each Windows downloads the package over HTTP.
2. **SSH** — Windows OpenSSH Server plus a key/password.
3. **WinRM** — `Enable-PSRemoting` and an admin account; most reliable from a
   Windows controller.

Quick start (pull mode, from this Linux machine):

```bash
python3 remote/Start-PackageServer.py
```

Then, on each Windows PowerShell:

```powershell
iwr -UseBasicParsing 'http://192.168.1.23:8080/bootstrap.ps1' -OutFile $env:TEMP\bootstrap.ps1
& $env:TEMP\bootstrap.ps1 -PackageUrl 'http://192.168.1.23:8080/package.zip' -InstallArgs '-DryRun'
```

Change `'-DryRun'` to `'-Yes'` to install. Add
`-ReportUploadUrl 'http://192.168.1.23:8080/report'` to send the report back.

Discovery:

```powershell
pwsh ./remote/Deploy-Remote.ps1 -Discover -Subnet 192.168.1
```

Inventory: copy `remote/remote-inventory.example.json` to
`remote/remote-inventory.json` (git-ignored), set hosts, users, and `passwordEnv`
or `sshKey`. Then:

```powershell
pwsh ./remote/Deploy-Remote.ps1 -Method ssh -PlanOnly
pwsh ./remote/Deploy-Remote.ps1 -Method ssh -Apply
```

Security: use `-DryRun` first, keep credentials out of the repo, prefer
`passwordEnv`, and use SSH/WinRM on untrusted networks. Reports are stored in
`remote/reports/`.

---

# Asturianu

**Respuesta curtia:** sí. Esti equipu pue facer de central: descubre los Windows de
la rede llocal, manda-yos el paquete y recueye los informes. Hai tres maneres:

1. **Pull** — nun fai falta credencial; cada Windows descarga el paquete per HTTP.
2. **SSH** — OpenSSH Server nel Windows y una clave o contrasena.
3. **WinRM** — `Enable-PSRemoting` y una cuenta d'alministrador; lo más fiable
   dende un controlador Windows.

Aniciu rápidu (modu pull, dende esti equipu Linux):

```bash
python3 remote/Start-PackageServer.py
```

Depués, en cada Windows PowerShell:

```powershell
iwr -UseBasicParsing 'http://192.168.1.23:8080/bootstrap.ps1' -OutFile $env:TEMP\bootstrap.ps1
& $env:TEMP\bootstrap.ps1 -PackageUrl 'http://192.168.1.23:8080/package.zip' -InstallArgs '-DryRun'
```

Camuda `'-DryRun'` por `'-Yes'` pa instalar de verdá. Amiesta
`-ReportUploadUrl 'http://192.168.1.23:8080/report'` pa unviar l'informe.

Descubrimientu:

```powershell
pwsh ./remote/Deploy-Remote.ps1 -Discover -Subnet 192.168.1
```

Inventariu: copia `remote/remote-inventory.example.json` a
`remote/remote-inventory.json` (nun se xube al repositoriu), pon los equipos,
usuarios y `passwordEnv` o `sshKey`. Depués:

```powershell
pwsh ./remote/Deploy-Remote.ps1 -Method ssh -PlanOnly
pwsh ./remote/Deploy-Remote.ps1 -Method ssh -Apply
```

Seguridá: usa `-DryRun` primero, nun guardes contrasenes nel repositoriu, prefier
`passwordEnv` y usa SSH/WinRM en redes non confiables. Los informes guárdense en
`remote/reports/`.
