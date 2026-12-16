"""Build a single Windows PowerShell 5.1 script. Run with Python 3.9+."""
import base64
import hashlib
import pathlib

root = pathlib.Path(__file__).resolve().parent
version = (root / "VERSION").read_text().strip()

def source(name):
    return (root / "src" / name).read_text(encoding="utf-8-sig").replace("__VERSION__", version)

NATIVE = ("Bridge.cs", "DesktopGuard.cs", "TcpMonitor.cs", "WindowsSignals.cs")
INSTALLER = ("desktop.ps1", "setup.ps1", "update-event.ps1", "transaction.ps1",
             "profiles.ps1", "diagnostics.ps1", "installation.ps1")


def encode(text):
    return base64.b64encode(text.encode()).decode("ascii")


def render_launcher(guard):
    inserts = {
        "# PROTOCOL_HELPER": source("protocol.ps1"),
        "# LOCALIZATION": source("ui.ps1") + "\n$uiLanguage=Read-Language $AppDir",
        "# COUNTRY_GUARD": source("country.ps1"),
        "# PACKAGE_HELPER": source("package.ps1"),
        "# FIREWALL_GUARD": guard,
        "# ACTIVATION_HELPER": source("activation.ps1"),
        "# CONTAINMENT_HELPER": source("containment.ps1"),
        "# WATCH_LOOP": source("watch.ps1"),
        "# UPDATE_HELPER": source("update.ps1"),
        "# TRANSACTION_HELPER": source("transaction.ps1"),
        "# UPDATE_TASK": source("update-event.ps1"),
        "BRIDGE_BASE64": encode("\n".join(map(source, NATIVE))),
    }
    text = source("launch.ps1")
    for marker, payload in inserts.items():
        if text.count(marker) != 1:
            raise ValueError(f"Expected a single {marker} in launch.ps1")
        text = text.replace(marker, payload)
    return text


def embed(name, text):
    if "\n'@" in text:
        raise ValueError(f"Unsafe here-string marker in {name}")
    return "$files['" + name + "']=@'\n" + text + "\n'@"


def build():
    pieces = ["""# Claude via Proxy __VERSION__ | Windows PowerShell 5.1
[CmdletBinding()]
param([switch]$Check,[switch]$Configure,[switch]$DownloadDesktop,[switch]$Diagnose,[switch]$Repair)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -ne 'Desktop'){throw 'Откройте Windows PowerShell 5.1 (powershell.exe).'}
$files=@{}""".replace("__VERSION__", version)]
    firewall = source("targets.ps1") + "\n" + source("firewall.ps1")
    guard = source("targets.ps1") + "\n" + source("guard.ps1").replace("REPAIR_BASE64", encode(firewall))
    icon = (root / "assets/claude-via-proxy.ico").read_bytes()
    pieces.extend([
        source("protocol.ps1"), source("ui.ps1"),
        guard.split("function Assert-Guard")[0],
        embed("launch.ps1", render_launcher(guard)),
        embed("firewall.ps1", firewall),
        *map(source, INSTALLER),
        "$icon64=@'\n" + base64.encodebytes(icon).decode() + "'@",
        source("menu.ps1"),
    ])
    data = ("\n".join(pieces) + "\n").encode("utf-8-sig")
    (root / "install.ps1").write_bytes(data)
    loader = source("loader.txt").replace("SHA256_HERE", hashlib.sha256(data).hexdigest().upper())
    (root / "run.ps1").write_bytes(loader.encode("ascii"))

if __name__ == "__main__":
    build()
