"""Build a single Windows PowerShell 5.1 script. Run with Python 3.9+."""
import base64
import hashlib
import pathlib

root = pathlib.Path(__file__).resolve().parent
version = (root / "VERSION").read_text().strip()

def source(name):
    return (root / "src" / name).read_text(encoding="utf-8-sig").replace("__VERSION__", version)

def build():
    pieces = ["""# Claude via Proxy __VERSION__ | Windows PowerShell 5.1
[CmdletBinding()]
param([switch]$Check,[switch]$Configure,[switch]$DownloadDesktop)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -ne 'Desktop'){throw 'Откройте Windows PowerShell 5.1 (powershell.exe).'}
$files=@{}""".replace("__VERSION__", version)]
    pieces.append(source("protocol.ps1"))
    pieces.append(source("ui.ps1"))
    for name in ["launch.ps1", "firewall.ps1"]:
        text = source(name).replace("# PROTOCOL_HELPER", source("protocol.ps1"))
        text = text.replace("# LOCALIZATION", source("ui.ps1") + "\n$uiLanguage=Read-Language $AppDir")
        text = text.replace("# COUNTRY_GUARD", source("country.ps1"))
        if name == "launch.ps1":
            bridge = base64.b64encode(source("Bridge.cs").encode()).decode()
            text = text.replace("# UPDATE_HELPER", source("update.ps1")).replace("BRIDGE_BASE64", bridge)
        assert "\n'@" not in text
        pieces.append("$files['" + name + "']=@'\n" + text + "\n'@")
    icon = (root / "assets/claude-via-proxy.ico").read_bytes()
    pieces.extend([source("desktop.ps1"), source("setup.ps1"), source("installation.ps1"), "$icon64=@'\n"+base64.encodebytes(icon).decode()+"'@",source("menu.ps1")])
    data = ("\n".join(pieces)+"\n").encode("utf-8-sig")
    (root / "install.ps1").write_bytes(data)
    loader = source("loader.txt").replace("SHA256_HERE", hashlib.sha256(data).hexdigest().upper())
    (root / "run.ps1").write_bytes(loader.encode("ascii"))

if __name__ == "__main__":
    build()
