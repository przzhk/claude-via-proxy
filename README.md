<p align="center">
  <img src="assets/claude-3d-v2.png" width="142" alt="Claude via Proxy">
</p>
<h1 align="center">Claude via Proxy</h1>
<p align="center">Claude Desktop через HTTP, HTTPS или SOCKS5.<br>Windows и macOS (бета).</p>
<p align="center">
  <a href="README.md"><img src="https://github.githubassets.com/images/icons/emoji/unicode/1f1f7-1f1fa.png?v8" width="20" height="20" align="absmiddle" alt="🇷🇺"> Русский</a> &nbsp;·&nbsp; <a href="README.en.md"><img src="https://github.githubassets.com/images/icons/emoji/unicode/1f1ec-1f1e7.png?v8" width="20" height="20" align="absmiddle" alt="🇬🇧"> English</a>
</p>
<p align="center">
  <a href="https://github.com/przzhk/claude-via-proxy/releases"><img alt="Version 3.0.0" src="https://img.shields.io/badge/version-3.0.0-e86736?style=flat-square"></a>
  <img alt="Windows MSIX" src="https://img.shields.io/badge/Windows-MSIX-1769aa?style=flat-square">
  <img alt="macOS beta" src="https://img.shields.io/badge/macOS-beta-303842?style=flat-square">
</p>

## Установка

**Windows · PowerShell 5.1** — закройте Claude через меню в трее.

```powershell
irm https://raw.githubusercontent.com/przzhk/claude-via-proxy/main/run.ps1 | iex
```

**macOS 13+ · Терминал** — Apple Silicon или Intel, без sudo.

```bash
curl -fsSL https://raw.githubusercontent.com/przzhk/claude-via-proxy/main/mac-desktop.sh | bash
```

**[5] Скачать Claude Desktop** — последняя версия с сервера Anthropic для вашей системы. Установщик сохраняется в «Загрузки» и не запускается автоматически.

> **macOS · Бета.** На реальном Mac не проверено. Нет системной блокировки прямого трафика. Лаунчер не нотариально заверен Apple. [Особенности Mac и установка](macos/README.md)

## Маршрут соединения в Windows

![Claude Desktop → локальный релей → ваш прокси → сервисы Claude. Брандмауэр блокирует прямой выход. Лаунчер проверяет страну через Cloudflare и обновления через GitHub.](assets/network-ru.png)

<details>
<summary>Как проверить схему по коду</summary>

- [Локальный релей](src/Bridge.cs) передаёт адрес назначения вашему прокси. По умолчанию он слушает `127.0.0.1:8899`.
- [Правила Windows Firewall](src/firewall.ps1) ограничивают исходящие соединения пакета Claude. [Границы защиты](SECURITY.md) включают ограничения системного DNS.
- [Контроль страны](src/country.ps1) закрывает туннели при несовпадении страны или сбое проверки. Проверка периодическая и не определяет маршрут каждого запроса.
- [Запросы лаунчера](src/update.ps1) идут через прокси. [Загрузчик меню](run.ps1) обращается к GitHub через обычное подключение PowerShell.

</details>

<p align="center">
  <a href="SECURITY.md"><img src="assets/security-ru.svg" alt="Безопасность"></a>
  &nbsp;
  <a href="https://github.com/przzhk/claude-via-proxy/issues/new/choose"><img src="assets/report-ru.svg" alt="Сообщить об ошибке"></a>
</p>

---

<p align="center">ⓘ &nbsp; <strong>Независимый проект.</strong> Не связан с Anthropic.</p>
