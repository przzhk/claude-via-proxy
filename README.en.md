<p align="center">
  <img src="assets/claude-3d-v2.png" width="142" alt="Claude via Proxy">
</p>
<h1 align="center">Claude via Proxy</h1>
<p align="center">Launch Claude Desktop through HTTP, HTTPS or SOCKS5 on Windows.<br>Firewall rules stay active when the launcher exits.</p>
<p align="center">
  <a href="README.md">Русский</a> &nbsp;·&nbsp; <a href="README.en.md">English</a>
</p>
<p align="center">
  <a href="https://github.com/przzhk/claude-via-proxy/releases"><img alt="Version 2.3.0" src="https://img.shields.io/badge/version-2.3.0-e86736?style=flat-square"></a>
  <img alt="Windows MSIX" src="https://img.shields.io/badge/Windows-MSIX-1769aa?style=flat-square">
  <img alt="Windows PowerShell 5.1" src="https://img.shields.io/badge/PowerShell-5.1-303842?style=flat-square">
</p>

## Installation

Quit Claude from the system tray. Open **Windows PowerShell 5.1** and run this command. Approve the firewall setup prompt if Windows asks.

```powershell
irm https://raw.githubusercontent.com/przzhk/claude-via-proxy/main/run.ps1 | iex
```

## Connection path

![Claude Desktop → Proxy → Claude API](assets/route-en.png)

## Single-file setup

[Download install.ps1](https://github.com/przzhk/claude-via-proxy/releases/latest/download/install.ps1). The launcher, relay, firewall code and icon are embedded. The downloaded script needs no GitHub access. Its connection test contacts the API through the proxy.

## Settings and removal

- **2** tests the new proxy before replacing settings. Backups are stored in `%LOCALAPPDATA%\ClaudeViaProxy\Backup-*`.
- **5** restores proxy settings for the same Windows account and retains the current launcher version.
- **6** requires typing `REMOVE` in English or `УДАЛИТЬ` in Russian. It removes launcher files, shortcuts and the package firewall rules for all users, allowing direct traffic again. Claude Desktop and backups remain.
- Quit Claude from the tray first. Option **2** stops the idle 2.3.0 watcher immediately. A running 2.0.3 watcher may take up to three minutes to exit once during upgrade.

Independent project. Unaffiliated with Anthropic.

[Security](SECURITY.md) · [Report a bug](https://github.com/przzhk/claude-via-proxy/issues/new/choose) · [Download icon](assets/claude-via-proxy.ico)


