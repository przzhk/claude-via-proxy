<p align="center">
  <img src="assets/claude-3d-v2.png" width="142" alt="Claude via Proxy">
</p>
<h1 align="center">Claude via Proxy</h1>
<p align="center">Запуск Claude Desktop через HTTP, HTTPS или SOCKS5 в Windows.<br>Сетевые правила остаются активными, даже когда лаунчер закрыт.</p>
<p align="center">
  <a href="README.md"><img src="https://github.githubassets.com/images/icons/emoji/unicode/1f1f7-1f1fa.png?v8" width="20" height="20" align="absmiddle" alt="🇷🇺"> Русский</a> &nbsp;·&nbsp; <a href="README.en.md"><img src="https://github.githubassets.com/images/icons/emoji/unicode/1f1ec-1f1e7.png?v8" width="20" height="20" align="absmiddle" alt="🇬🇧"> English</a>
</p>
<p align="center">
  <a href="https://github.com/przzhk/claude-via-proxy/releases"><img alt="Version 2.3.0" src="https://img.shields.io/badge/version-2.3.0-e86736?style=flat-square"></a>
  <img alt="Windows MSIX" src="https://img.shields.io/badge/Windows-MSIX-1769aa?style=flat-square">
  <img alt="Windows PowerShell 5.1" src="https://img.shields.io/badge/PowerShell-5.1-303842?style=flat-square">
</p>

## Установка

Закройте Claude через меню в трее. Откройте **Windows PowerShell 5.1** и выполните команду. Если Windows запросит разрешение на настройку брандмауэра, подтвердите его.

```powershell
irm https://raw.githubusercontent.com/przzhk/claude-via-proxy/main/run.ps1 | iex
```

## Маршрут соединения

![Claude Desktop → Прокси → Claude API](assets/route-ru.png)

<p align="center">
  <a href="SECURITY.md"><img src="assets/security-ru.svg" alt="Безопасность"></a>
  &nbsp;
  <a href="https://github.com/przzhk/claude-via-proxy/issues/new/choose"><img src="assets/report-ru.svg" alt="Сообщить об ошибке"></a>
</p>

---

<p align="center">ⓘ &nbsp; <strong>Независимый проект.</strong> Не связан с Anthropic.</p>
