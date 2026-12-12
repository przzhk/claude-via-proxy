<p align="center">
  <img src="assets/claude-3d-v2.png" width="142" alt="Claude via Proxy">
</p>
<h1 align="center">Claude via Proxy</h1>
<p align="center">Claude Desktop over HTTP, HTTPS or SOCKS5.<br>Windows and macOS (beta).</p>
<p align="center">
  <a href="README.md"><img src="https://github.githubassets.com/images/icons/emoji/unicode/1f1f7-1f1fa.png?v8" width="20" height="20" align="absmiddle" alt="🇷🇺"> Русский</a> &nbsp;·&nbsp; <a href="README.en.md"><img src="https://github.githubassets.com/images/icons/emoji/unicode/1f1ec-1f1e7.png?v8" width="20" height="20" align="absmiddle" alt="🇬🇧"> English</a>
</p>
<p align="center">
  <a href="https://github.com/przzhk/claude-via-proxy/releases"><img alt="Version 3.0.0" src="https://img.shields.io/badge/version-3.0.0-e86736?style=flat-square"></a>
  <img alt="Windows MSIX" src="https://img.shields.io/badge/Windows-MSIX-1769aa?style=flat-square">
  <img alt="macOS beta" src="https://img.shields.io/badge/macOS-beta-303842?style=flat-square">
</p>

## Installation

**Windows · PowerShell 5.1** — quit Claude from the system tray first.

```powershell
irm https://raw.githubusercontent.com/przzhk/claude-via-proxy/main/run.ps1 | iex
```

**macOS 13+ · Terminal** — Apple Silicon or Intel, no sudo.

```bash
curl -fsSL https://raw.githubusercontent.com/przzhk/claude-via-proxy/main/mac-desktop.sh | bash
```

**[5] Download Claude Desktop** fetches the latest version for your platform from Anthropic into Downloads. Installation is manual.

> **macOS beta.** Not tested on macOS hardware. No OS-level direct traffic block. The launcher is not notarized by Apple. [Mac setup and limits](macos/README.md#english)

## Windows connection path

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
