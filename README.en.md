<p align="center">
  <img src="assets/claude-3d-v2.png" width="142" alt="Claude via Proxy">
</p>
<h1 align="center">Claude via Proxy</h1>
<p align="center">Launch Claude Desktop through HTTP, HTTPS or SOCKS5 on Windows.<br>Firewall rules stay active when the launcher exits.</p>
<p align="center">
  <a href="README.md"><img src="https://github.githubassets.com/images/icons/emoji/unicode/1f1f7-1f1fa.png?v8" width="20" height="20" align="absmiddle" alt="🇷🇺"> Русский</a> &nbsp;·&nbsp; <a href="README.en.md"><img src="https://github.githubassets.com/images/icons/emoji/unicode/1f1ec-1f1e7.png?v8" width="20" height="20" align="absmiddle" alt="🇬🇧"> English</a>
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

![Claude Desktop → local relay → your proxy → Claude services. Windows Firewall blocks direct access. The launcher checks the country via Cloudflare and updates via GitHub.](assets/network-en.png)

<details>
<summary>Verify the diagram in the source code</summary>

- The [local relay](src/Bridge.cs) forwards the destination to your proxy. Its default address is `127.0.0.1:8899`.
- [Windows Firewall rules](src/firewall.ps1) restrict outbound connections from the Claude package. See [security boundaries](SECURITY.md) for system DNS limitations.
- The [country check](src/country.ps1) closes tunnels on a mismatch or failed lookup. These periodic checks cannot verify every request.
- [Launcher checks](src/update.ps1) use your proxy. The [menu loader](run.ps1) downloads from GitHub over the regular PowerShell connection.

</details>

<p align="center">
  <a href="SECURITY.md"><img src="assets/security-en.svg" alt="Security"></a>
  &nbsp;
  <a href="https://github.com/przzhk/claude-via-proxy/issues/new/choose"><img src="assets/report-en.svg" alt="Report a bug"></a>
</p>

---

<p align="center">ⓘ &nbsp; <strong>Independent project.</strong> Unaffiliated with Anthropic.</p>
