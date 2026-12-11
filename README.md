<p align="center">
  <img src="assets/claude-3d-v2.png" width="142" alt="Claude via Proxy">
</p>
<h1 align="center">Claude via Proxy</h1>
<p align="center">Запуск Claude Desktop через HTTP-прокси в Windows.<br>Сетевые правила остаются активными, даже когда лаунчер закрыт.</p>
<p align="center">
  <a href="README.md">Русский</a> &nbsp;·&nbsp; <a href="README.en.md">English</a>
</p>
<p align="center">
  <a href="https://github.com/przzhk/claude-via-proxy/releases"><img alt="Version 2.0.1" src="https://img.shields.io/badge/version-2.0.1-e86736?style=flat-square"></a>
  <img alt="Windows MSIX" src="https://img.shields.io/badge/Windows-MSIX-1769aa?style=flat-square">
  <img alt="Windows PowerShell 5.1" src="https://img.shields.io/badge/PowerShell-5.1-303842?style=flat-square">
</p>

После обновления Claude может запуститься без параметров прокси. Лаунчер отслеживает перезапуск, а брандмауэр блокирует прямые внешние соединения пакета независимо от лаунчера. Настройки Ethernet, VPN и системного DNS не меняются.

> [!IMPORTANT]
> Нужны Claude Desktop **MSIX**, Windows PowerShell **5.1**, права администратора в своей учётной записи и HTTP-прокси с IP-адресом и поддержкой CONNECT. Правила пакета действуют для всех пользователей ПК. Перед установкой прочитайте [границы защиты](SECURITY.md).

## Установка

Закройте Claude через меню в трее. Откройте **Windows PowerShell от имени администратора**. Скачайте и просмотрите [скрипт](install.ps1), затем выполните последнюю строку.

```powershell
$url = 'https://raw.githubusercontent.com/przzhk/claude-via-proxy/v2.0.1/install.ps1'
Invoke-WebRequest -UseBasicParsing $url -OutFile .\install.ps1
notepad .\install.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

<details>
<summary>Установка одной командой для тех, кто уже проверил код</summary>

Команда сразу выполняет загруженный код с текущими правами.

```powershell
irm https://raw.githubusercontent.com/przzhk/claude-via-proxy/v2.0.1/run.ps1 | iex
```
</details>

При первой установке укажите IP, порт и логин. Пароль вводится скрыто. Если авторизация не нужна, оставьте логин пустым. При обновлении с v1 установщик читает существующие параметры. Откройте **Claude via Proxy** на рабочем столе или в меню «Пуск».

## Маршрут соединения

```mermaid
flowchart LR
    A[Claude Desktop] --> B["127.0.0.1 · relay"]
    B -->|CONNECT| C[HTTP proxy]
    C --> D[Claude API]
    A -.->|Напрямую| E["Блокировка Windows Firewall"]
    style E fill:#913826,color:#fff,stroke:#f48762
```

- **Перезапуск.** После выхода наблюдатель ждёт три минуты. При запуске без нужных параметров он пытается корректно закрыть Claude и открыть его через прокси. Если мешает трей, потребуется выбрать Quit. Лимит — две попытки за пять минут.
- **Пароль.** Windows DPAPI шифрует пароль для текущего пользователя. Не переносите конфигурацию между компьютерами.
- **DNS.** Релей передаёт домен прокси. Полная изоляция системного DNS не гарантируется. Авторизация Basic до HTTP-прокси требует защищённого канала.

## Проверка и настройка

Для скачанного файла используйте команды ниже.

| Задача | Windows PowerShell |
| --- | --- |
| Проверить правила v2 и HTTPS без переустановки | `powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -Check` |
| Сменить прокси | `powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -Configure` |
| Посмотреть активные правила | `Get-NetFirewallRule -PolicyStore ActiveStore -Name 'CVP2-Guard-*'` |

При ошибке SHA-256 дождитесь проверенного обновления. Не отключайте проверку. При недоступном прокси проверьте IP и порт. Если старый релей ещё работает, закройте Claude и подождите три минуты.

## Удаление и откат

Полностью закройте Claude и подождите три минуты. В папке `%LOCALAPPDATA%\ClaudeViaProxy` находятся рабочие файлы и копии `Backup-*`. Сохраните нужные копии. Для возврата к обычному запуску удалите ярлыки Claude via Proxy и папку установки. Затем в PowerShell администратора удалите правила проекта. Это снова разрешит прямые подключения.

```powershell
Get-NetFirewallRule -Name 'CVP2-Guard-*' |
  Where-Object DisplayName -like 'Claude via Proxy - *' |
  Remove-NetFirewallRule
```

---

Независимый проект. Не связан с Anthropic. Установщик получает [исходный скрипт NickVels](https://nickvels.ru/proxy/win-desktop.ps1), сверяет SHA-256 и собирает локальную версию из выбранных частей и изменений v2. Для установки нужен доступ к NickVels и GitHub.

[Безопасность](SECURITY.md) · [Сообщить об ошибке](https://github.com/przzhk/claude-via-proxy/issues/new/choose) · [Скачать значок](assets/claude-via-proxy.ico)


