#!/usr/bin/env python3
"""Servidor de paquetes e informes para el autoinstalador remoto.

Sirve el ZIP del instalador y el bootstrap, y recibe los informes JSON de cada
Windows en /report. No requiere dependencias externas.

Uso:
    python3 remote/Start-PackageServer.py
    python3 remote/Start-PackageServer.py --port 8080 --bind 0.0.0.0
"""

from __future__ import annotations

import argparse
import json
import re
import socket
import time
import zipfile
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
DEFAULT_REPORTS = REPO / "remote" / "reports"
PACKAGE_NAMES = ("Install-Apps.ps1", "app-catalog.json", "README.md", "LICENSE", "docs", "remote")


def lan_ip() -> str:
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.connect(("8.8.8.8", 80))
            return s.getsockname()[0]
    except OSError:
        try:
            return socket.gethostbyname(socket.gethostname())
        except OSError:
            return "127.0.0.1"


def build_package() -> Path:
    dist = REPO / "dist"
    dist.mkdir(exist_ok=True)
    target = dist / "sc_autoinst_win_C20-latest.zip"
    if target.exists() and target.stat().st_mtime >= max(
        (p.stat().st_mtime for p in REPO.rglob("*") if p.is_file() and ".git" not in p.parts),
        default=0,
    ):
        return target

    print(f"[INFO] Generando paquete {target}")
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as zf:
        for name in PACKAGE_NAMES:
            item = REPO / name
            if item.is_file():
                zf.write(item, item.relative_to(REPO))
            elif item.is_dir():
                for file in item.rglob("*"):
                    if not file.is_file():
                        continue
                    if "reports" in file.parts or "__pycache__" in file.parts:
                        continue
                    if file.name in ("remote-inventory.json", "Start-PackageServer.py"):
                        continue
                    zf.write(file, file.relative_to(REPO))
    return target


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Servidor de paquetes del autoinstalador")
    parser.add_argument("--port", type=int, default=8080)
    parser.add_argument("--bind", default="0.0.0.0")
    parser.add_argument("--reports", type=Path, default=DEFAULT_REPORTS)
    parser.add_argument("--package", type=Path, default=None)
    return parser.parse_args()


class Handler(BaseHTTPRequestHandler):
    package: Path
    bootstrap: Path
    reports: Path

    server_version = "AutoInstallLAN/1.0"

    def log_message(self, fmt: str, *args) -> None:  # noqa: A003
        print(f"[{self.address_string()}] {fmt % args}")

    def _send(self, status: int, body: bytes, ctype: str, extra: dict[str, str] | None = None) -> None:
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        for key, value in (extra or {}).items():
            self.send_header(key, value)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def _serve_file(self, path: Path, ctype: str, download_name: str | None = None) -> None:
        if not path.is_file():
            self._send(HTTPStatus.NOT_FOUND, b"404 not found\n", "text/plain; charset=utf-8")
            return
        extra = {}
        if download_name:
            extra["Content-Disposition"] = f'attachment; filename="{download_name}"'
        self._send(HTTPStatus.OK, path.read_bytes(), ctype, extra)

    def do_GET(self) -> None:  # noqa: N802
        if self.path in ("/", "/index.html"):
            ip = lan_ip()
            port = self.server.server_address[1]
            html = f"""<!doctype html><html lang="es"><meta charset="utf-8">
<title>Autoinstalador LAN</title>
<style>body{{font-family:system-ui;max-width:780px;margin:3rem auto;line-height:1.5}}
code{{background:#eee;padding:.2rem .4rem;border-radius:4px;display:block;white-space:pre-wrap}}</style>
<h1>Autoinstalador LAN</h1>
<p>Servidor en <b>{ip}:{port}</b>. En cada Windows, abre PowerShell y ejecuta:</p>
<code>iwr -UseBasicParsing 'http://{ip}:{port}/bootstrap.ps1' -OutFile $env:TEMP\\bootstrap.ps1
&amp; $env:TEMP\\bootstrap.ps1 -PackageUrl 'http://{ip}:{port}/package.zip' -InstallArgs '-DryRun'</code>
<p>Para instalar de verdad cambia <code>'-DryRun'</code> por <code>'-Yes'</code>.</p>
<p>Los informes se guardan en <code>{self.reports}</code>.</p>
</html>"""
            self._send(HTTPStatus.OK, html.encode(), "text/html; charset=utf-8")
            return
        if self.path == "/package.zip":
            self._serve_file(self.package, "application/zip", self.package.name)
            return
        if self.path == "/bootstrap.ps1":
            self._serve_file(self.bootstrap, "text/plain; charset=utf-8", "Bootstrap-Remote.ps1")
            return
        if self.path == "/health":
            self._send(HTTPStatus.OK, b'{"ok":true}', "application/json")
            return
        self._send(HTTPStatus.NOT_FOUND, b"404 not found\n", "text/plain; charset=utf-8")

    def do_HEAD(self) -> None:  # noqa: N802
        self.do_GET()

    def do_POST(self) -> None:  # noqa: N802
        if self.path != "/report":
            self._send(HTTPStatus.NOT_FOUND, b"404 not found\n", "text/plain; charset=utf-8")
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            length = 0
        if length <= 0 or length > 4 * 1024 * 1024:
            self._send(HTTPStatus.BAD_REQUEST, b"invalid length\n", "text/plain; charset=utf-8")
            return
        body = self.rfile.read(length)
        try:
            data = json.loads(body)
            if not isinstance(data, dict):
                raise ValueError("JSON no es un objeto")
        except (ValueError, json.JSONDecodeError) as exc:
            self._send(HTTPStatus.BAD_REQUEST, f"invalid json: {exc}\n".encode(), "text/plain; charset=utf-8")
            return

        machine = self.headers.get("X-Computer-Name") or "equipo"
        machine = re.sub(r"[^A-Za-z0-9_.-]", "_", machine)[:64] or "equipo"
        self.reports.mkdir(parents=True, exist_ok=True)
        stamp = time.strftime("%Y%m%d-%H%M%S")
        out = self.reports / f"{machine}-{stamp}.json"
        out.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
        print(f"[INFO] Informe recibido de {machine}: {out}")
        self._send(HTTPStatus.CREATED, json.dumps({"saved": out.name}).encode(), "application/json")


def main() -> None:
    args = parse_args()
    package = args.package.resolve() if args.package else build_package()
    if not package.is_file():
        raise SystemExit(f"No existe el paquete: {package}")
    bootstrap = REPO / "remote" / "Bootstrap-Remote.ps1"
    args.reports.mkdir(parents=True, exist_ok=True)

    Handler.package = package
    Handler.bootstrap = bootstrap
    Handler.reports = args.reports.resolve()

    ip = lan_ip()
    port = args.port
    server = ThreadingHTTPServer((args.bind, port), Handler)
    print(f"[OK] Paquete : {package}")
    print(f"[OK] Informes: {Handler.reports}")
    print(f"[OK] Servidor: http://{ip}:{port}/  (Ctrl+C para parar)")
    print("\nComando para cada Windows (modo simulacion):")
    print(f"  iwr -UseBasicParsing 'http://{ip}:{port}/bootstrap.ps1' -OutFile $env:TEMP\\bootstrap.ps1")
    print(f"  & $env:TEMP\\bootstrap.ps1 -PackageUrl 'http://{ip}:{port}/package.zip' -InstallArgs '-DryRun'")
    print("\nPara instalar de verdad: -InstallArgs '-Yes'")
    print("")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\n[INFO] Servidor detenido.")
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
