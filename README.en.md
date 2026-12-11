<p align="center">
  <img src="assets/claude-3d-v2.png" width="142" alt="Claude via Proxy">
</p>
<h1 align="center">Claude via Proxy</h1>
<p align="center">Launch Claude Desktop through an HTTP proxy on Windows.<br>Firewall rules stay active when the launcher exits.</p>
<p align="center">
  <a href="README.md">Русский</a> &nbsp;·&nbsp; <a href="README.en.md">English</a>
</p>
<p align="center">
  <a href="https://github.com/przzhk/claude-via-proxy/releases"><img alt="Version 2.0.1" src="https://img.shields.io/badge/version-2.0.1-e86736?style=flat-square"></a>
  <img alt="Windows MSIX" src="https://img.shields.io/badge/Windows-MSIX-1769aa?style=flat-square">
  <img alt="Windows PowerShell 5.1" src="https://img.shields.io/badge/PowerShell-5.1-303842?style=flat-square">
</p>

A Claude update can restart the app without proxy flags. The launcher watches for that restart. Windows Firewall independently blocks external connections from the package. Ethernet, VPN and system DNS settings stay unchanged.

> [!IMPORTANT]
> Requires Claude Desktop **MSIX**, Windows PowerShell **5.1**, administrator access under your own account and an HTTP proxy with a numeric IP and CONNECT support. Package rules affect every user on the PC. Read the [security notes](SECURITY.md) first.

## Installation

Quit Claude from the system tray. Open **Windows PowerShell as administrator**. Download and review the [script](install.ps1) before running the last line.

```powershell
$url = 'https://raw.githubusercontent.com/przzhk/claude-via-proxy/v2.0.1/install.ps1'
Invoke-WebRequest -UseBasicParsing $url -OutFile .\install.ps1
notepad .\install.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

<details>
<summary>One-line install if you have already reviewed the code</summary>

This immediately runs the downloaded code with your current privileges.

```powershell
irm https://raw.githubusercontent.com/przzhk/claude-via-proxy/v2.0.1/run.ps1 | iex
```
</details>

Enter the IP, port and username. Password input is hidden. Leave the username empty for an unauthenticated proxy. Upgrades reuse v1 settings. Open **Claude via Proxy** from the desktop or Start menu. Setup prompts are in Russian.

## Connection path

```mermaid
flowchart LR
    A[Claude Desktop] --> B["127.0.0.1 · relay"]
    B -->|CONNECT| C[HTTP proxy]
    C --> D[Claude API]
    A -.->|Direct| E["Blocked by Windows Firewall"]
    style E fill:#913826,color:#fff,stroke:#f48762
```

- **Restart handling.** After exit, the watcher waits three minutes. If a new process lacks proxy flags, it requests a graceful exit and relaunch. You may need to select Quit in the tray. Recovery is limited to two attempts in five minutes.
- **Credentials.** Windows DPAPI encrypts the saved password for the current user. Do not copy settings between machines.
- **DNS.** The relay passes hostnames to the proxy. System DNS is not fully isolated. Basic authentication to an HTTP proxy requires a protected network path.

## Verification and settings

Run these commands from the folder containing the downloaded installer.

| Task | Windows PowerShell |
| --- | --- |
| Check v2 rules and HTTPS without reinstalling | `powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -Check` |
| Change proxy | `powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -Configure` |
| Inspect active rules | `Get-NetFirewallRule -PolicyStore ActiveStore -Name 'CVP2-Guard-*'` |

On a SHA-256 mismatch, wait for a reviewed update. Keep verification enabled. If the proxy is unreachable, check its IP and port. If the previous relay is still active, quit Claude and wait three minutes.

## Removal and rollback

Quit Claude and wait three minutes. Keep any needed `Backup-*` folders under `%LOCALAPPDATA%\ClaudeViaProxy`. To return to standard launch, delete the Claude via Proxy shortcuts and installation folder. Then remove the project rules in elevated PowerShell. This restores direct network access.

```powershell
Get-NetFirewallRule -Name 'CVP2-Guard-*' |
  Where-Object DisplayName -like 'Claude via Proxy - *' |
  Remove-NetFirewallRule
```

---

Independent project, unaffiliated with Anthropic. Setup fetches the [NickVels installer](https://nickvels.ru/proxy/win-desktop.ps1), verifies SHA-256 and combines selected source sections with v2 changes locally. Installation requires access to NickVels and GitHub.

[Security](SECURITY.md) · [Report a bug](https://github.com/przzhk/claude-via-proxy/issues/new/choose) · [Download icon](assets/claude-via-proxy.ico)


