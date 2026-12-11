<p align="center">
  <img src="assets/claude-3d-v2.png" width="142" alt="Claude via Proxy">
</p>
<h1 align="center">Claude via Proxy</h1>
<p align="center">Launch Claude Desktop through HTTP, HTTPS or SOCKS5 on Windows.<br>Firewall rules stay active when the launcher exits.</p>
<p align="center">
  <a href="README.md">Русский</a> &nbsp;·&nbsp; <a href="README.en.md">English</a>
</p>
<p align="center">
  <a href="https://github.com/przzhk/claude-via-proxy/releases"><img alt="Version 2.2.0" src="https://img.shields.io/badge/version-2.2.0-e86736?style=flat-square"></a>
  <img alt="Windows MSIX" src="https://img.shields.io/badge/Windows-MSIX-1769aa?style=flat-square">
  <img alt="Windows PowerShell 5.1" src="https://img.shields.io/badge/PowerShell-5.1-303842?style=flat-square">
</p>

## Installation

Quit Claude from the system tray. Open **Windows PowerShell 5.1** and run this command. Approve the firewall setup prompt if Windows asks.

```powershell
irm https://raw.githubusercontent.com/przzhk/claude-via-proxy/main/run.ps1 | iex
```

**First run or option 2** · Paste one proxy line, press Enter, review the address and username, then press Enter to confirm. The entire line is visible while typing, including the password. The review masks the password. Leave blank to return.

**SOCKS5** · Paste `socks5://login:password@203.0.113.10:1080` or `socks5://203.0.113.10:1080`. Both `socks5://` and `socks5h://` send destination names to the proxy. No prefix means HTTP. TCP CONNECT only.

<details>
<summary>More input formats</summary>

```text
203.0.113.10:8000:login:password
login:password@203.0.113.10:8000
http://login:password@203.0.113.10:8000
203.0.113.10:8000@login:password
login:password:203.0.113.10:8000
```

Without authentication use `203.0.113.10:8000`. Use a numeric IP. The `https://` prefix requires a TLS proxy with a valid certificate for that IP. Use a protected connection to your SOCKS5 proxy when authenticating.
</details>

**Already installed?** Run the same command to open the menu. Press **1** to upgrade. Opening the menu makes no changes.

## Menu

The console uses Russian. Choose a number and press Enter.

| Key | Action |
| --- | --- |
| 1 | Install or upgrade |
| 2 | Change proxy |
| 3 | Check HTTPS, elapsed time, exit IP and country |
| 4 | Launch Claude |
| 5 | Restore proxy settings from a backup |
| 6 | Remove the launcher and its firewall rules |
| 7 | Turn automatic launcher updates on or off |
| 0 | Exit |

## Diagnostics and updates

**3 · Connection check.** The HTTPS timer measures a full request. IPinfo reports the exit IP and estimated country through the proxy. Rotating proxies may use another IP for Claude. A failed lookup does not invalidate HTTPS. The launcher does not log the IP.

**7 · Automatic updates.** Enabled by default. After Claude starts, the launcher checks the latest stable GitHub release in the background at most once per day. It verifies the installer SHA-256, replaces the launcher and embedded relay for the next launch, and keeps `launch.previous.ps1`. Elevated launches skip automatic updates.

Both checks use your proxy. The permanent menu command uses PowerShell's regular GitHub connection. Option **1** refreshes all installation files and shortcuts.

## Connection path

Every launcher start, including a repeat launch or update recovery, requires a fresh HTTPS tunnel. On failure a dialog explains why. Reopen the shortcut after fixing the issue. This check does not verify account access.

```mermaid
flowchart LR
    A[Claude Desktop] --> B["127.0.0.1 · relay"]
    B -->|CONNECT| C[HTTP / HTTPS / SOCKS5]
    C --> D[Claude API]
    A -.->|Direct| E["Blocked by Windows Firewall"]
    style E fill:#913826,color:#fff,stroke:#f48762
```

- **Restart handling.** After exit, the watcher waits three minutes. If a new process lacks proxy flags, it requests a graceful exit and relaunch. You may need to select Quit in the tray. Recovery is limited to two attempts in five minutes.
- **Credentials.** Windows DPAPI encrypts the saved password for the current user. Do not copy settings between machines.
- **DNS.** The relay passes hostnames to the proxy. System DNS is not fully isolated. Basic authentication to an HTTP proxy requires a protected network path.

## Single-file setup

[Download install.ps1](https://github.com/przzhk/claude-via-proxy/releases/latest/download/install.ps1). The launcher, relay, firewall code and icon are embedded. The downloaded script needs no GitHub access. Its connection test contacts the API through the proxy.

## Settings and removal

- **2** tests the new proxy before replacing settings. Backups are stored in `%LOCALAPPDATA%\ClaudeViaProxy\Backup-*`.
- **5** restores proxy settings for the same Windows account and retains the current launcher version.
- **6** requires typing `УДАЛИТЬ`. It removes launcher files, shortcuts and the package firewall rules for all users, allowing direct traffic again. Claude Desktop and backups remain.
- Quit Claude from the tray first. Option **2** stops the idle 2.2.0 watcher immediately. A running 2.0.3 watcher may take up to three minutes to exit once during upgrade.

Independent project. Unaffiliated with Anthropic.

[Security](SECURITY.md) · [Report a bug](https://github.com/przzhk/claude-via-proxy/issues/new/choose) · [Download icon](assets/claude-via-proxy.ico)


