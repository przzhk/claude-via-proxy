<p align="center">
  <img src="assets/claude-3d-v2.png" width="142" alt="Claude via Proxy">
</p>
<h1 align="center">Claude via Proxy</h1>
<p align="center">Запуск Claude Desktop через HTTP, HTTPS или SOCKS5 в Windows.<br>Сетевые правила остаются активными, даже когда лаунчер закрыт.</p>
<p align="center">
  <a href="README.md">Русский</a> &nbsp;·&nbsp; <a href="README.en.md">English</a>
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

**Первый запуск или пункт 2** · Вставьте прокси одной строкой и нажмите Enter. Проверьте адрес и логин, затем подтвердите Enter. При вводе видна вся строка, включая пароль. В сводке пароль скрыт. Пустая строка возвращает в меню.

## Маршрут соединения

Перед каждым запуском через лаунчер, включая повторный запуск и восстановление после обновления, проверяется новый HTTPS-туннель. При ошибке появляется окно с причиной. После устранения проблемы снова откройте ярлык. Проверка не подтверждает доступ к аккаунту.

```mermaid
flowchart LR
    A[Claude Desktop] --> B["127.0.0.1 · relay"]
    B -->|CONNECT| C[HTTP / HTTPS / SOCKS5]
    C --> D[Claude API]
    A -.->|Напрямую| E["Блокировка Windows Firewall"]
    style E fill:#913826,color:#fff,stroke:#f48762
```

- **Перезапуск.** После выхода наблюдатель ждёт три минуты. При запуске без нужных параметров он пытается корректно закрыть Claude и открыть его через прокси. Если мешает трей, потребуется выбрать Quit. Лимит — две попытки за пять минут.
- **Пароль.** Windows DPAPI шифрует пароль для текущего пользователя. Не переносите конфигурацию между компьютерами.
- **DNS.** Релей передаёт домен прокси. Полная изоляция системного DNS не гарантируется. Авторизация Basic до HTTP-прокси требует защищённого канала.

## Один файл

[Скачать install.ps1](https://github.com/przzhk/claude-via-proxy/releases/latest/download/install.ps1) · Внутри лаунчер, релей, правила и значок. После скачивания GitHub для запуска файла не нужен. Проверка соединения требует доступа к API через прокси.

## Настройки и удаление

- **2** проверяет новые данные до замены. Перед изменениями сохраняется копия в `%LOCALAPPDATA%\ClaudeViaProxy\Backup-*`.
- **5** восстанавливает параметры прокси в той же учётной записи Windows. Текущая версия лаунчера сохраняется.
- **6** требует ввести `УДАЛИТЬ`. Удаляются ярлыки, рабочие файлы и правила пакета для всех пользователей. Снова станут возможны прямые подключения. Claude Desktop и копии остаются.
- Перед изменениями выберите Quit в трее. Пункт **2** сразу останавливает ожидающий наблюдатель версии 2.3.0. При первом переходе с 2.0.3 старому процессу может понадобиться до трёх минут.

Независимый проект. Не связан с Anthropic.

[Безопасность](SECURITY.md) · [Сообщить об ошибке](https://github.com/przzhk/claude-via-proxy/issues/new/choose) · [Скачать значок](assets/claude-via-proxy.ico)


