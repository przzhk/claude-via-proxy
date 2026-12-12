# Security · Безопасность

**Do not post credentials, config files, IP addresses, logs or screenshots of proxy settings in issues.** Report vulnerabilities through [private reporting](https://github.com/przzhk/claude-via-proxy/security/advisories/new) if available. Otherwise open a request for private contact without technical details.

**Не публикуйте пароли, адреса, конфигурацию, журналы или скриншоты настроек.** Об уязвимости сообщите [приватно](https://github.com/przzhk/claude-via-proxy/security/advisories/new), если функция доступна. Иначе запросите закрытый канал через Issue без технических подробностей.

## Windows · Trust boundaries

- From a normal shell, only creation of firewall rules requests administrator privileges. The release loader verifies the SHA-256 of install.ps1. The downloaded installer contains all runtime components. The HTTPS test connects to api.anthropic.com through the configured proxy. A checksum does not authenticate the loader itself.
- The relay accepts local connections without authentication. Other processes on the same PC can use it. Avoid shared machines. DPAPI protects the stored password under the current Windows account. It cannot protect against processes running as that user.
- Plain HTTP sends Basic credentials over an unencrypted hop. An explicit https:// prefix requires TLS to the proxy with certificate validation. Only use a trusted, protected path to your proxy. HTTPS protects the tunneled content but the proxy sees the destination and connection metadata.
- The package rule excludes 127.0.0.1. It does not restrict localhost access to one port. Shared Windows DNS, other local forwarders, external helpers and VM traffic may fall outside the rules. No claim of complete DNS isolation or anonymity.
- A failed install can leave blocking rules active. Use Settings → Uninstall to remove the rules.

## Windows · Границы защиты

При запуске из обычной консоли права администратора запрашиваются только для создания правил брандмауэра. Проверка SHA-256 фиксирует версию исходников. Встроенный релей проверяет подключение к api.anthropic.com через прокси. Релей доступен другим процессам компьютера без пароля. DPAPI защищает пароль на диске в рамках учётной записи. Для обычного HTTP авторизация Basic до прокси не шифруется. Префикс https:// включает TLS до прокси с проверкой сертификата. Используйте доверённый защищённый канал. Прокси видит адрес назначения. Правила оставляют доступ ко всем портам 127.0.0.1 и не гарантируют изоляцию системной службы DNS, сторонних программ и виртуальных машин.

## SOCKS5

The relay uses [SOCKS5 CONNECT](https://www.rfc-editor.org/rfc/rfc1928.html) with remote destination lookup. [Username/password authentication](https://www.rfc-editor.org/rfc/rfc1929.html) is unencrypted on the proxy hop. Use a protected path. With credentials configured, the relay refuses anonymous fallback. No UDP forwarding.

Релей передаёт домен назначения SOCKS5-серверу. Логин и пароль SOCKS5 передаются до прокси без шифрования. Используйте защищённый канал. При заданном пароле переход на анонимный доступ запрещён. UDP не поддерживается.

## Windows · Updates and IP lookup · Обновления и внешний IP

The permanent command runs code from the main branch. Its loader pins the installer hash. The launcher checks GitHub Releases over the configured relay, compares semantic versions, rejects drafts and prereleases and verifies the exact installer bytes against the release asset digest before extracting the launcher. A digest supplied by GitHub is not an independent publisher signature. The repository and GitHub are trusted. Option 7 disables automatic checks. If a check fails the installed launcher remains in use.

Setup, diagnostics and the running watcher use Cloudflare Trace via the relay. The service sees the exit IP. The result appears in the console and may be captured by terminal transcripts. The country is checked before launch and periodically. This is a network lock on the relay, not process suspension. It cannot verify the country of each individual connection.

Постоянная команда запускает загрузчик из ветки main. Автообновление доверяет GitHub и владельцам репозитория. Контрольная сумма GitHub подтверждает совпадение файлов, но не заменяет цифровую подпись издателя. Автообновления отключаются в пункте 7. Установка, диагностика и наблюдатель обращаются к Cloudflare через прокси. Результат может попасть в запись терминала. Страна проверяется перед запуском и периодически. Блокировка касается сети релея, процесс Claude не приостанавливается. Проверка не гарантирует страну каждого соединения.

## macOS Beta

The [bootstrap](mac-desktop.sh) checks the OS and CPU and pins SHA-256 for the matching release binary and icon. The bundle is ad-hoc signed locally. Neither an Apple Developer ID nor notarization is claimed. Unlike Windows, macOS does not have an application-level firewall kill switch here. The launcher requests proxy routing using Chromium arguments. Updates, helpers or unsupported flags can result in direct connections. Use only if that risk is acceptable. The relay listens on an ephemeral loopback port. Other local processes may use it.

The CLI stores a profile using the macOS security tool and the login Keychain. Input is visible and the Keychain protects data at rest, not against all programs running as the user. The launcher passes only the local proxy URL to Claude. Cloudflare and Anthropic connectivity checks use the relay. The installer, downloads and OS signature checks may use the normal internet connection.

В macOS нет системной блокировки прямых соединений Claude. Используйте бета-версию только если это допустимо. Подпись лаунчера локальная, без нотарификации Apple. Профиль хранится в Связке ключей. Другие приложения пользователя могут получить доступ к профилю или локальному релею. Проверки страны и API идут через прокси. Загрузка пакетов, самого меню и системная проверка подписей могут использовать обычное подключение.

## Claude Desktop downloads · Загрузка Claude Desktop

Option 5 contacts Anthropic directly and does not run or replace Claude. The Windows downloader validates the Authenticode signer, MSIX identity and architecture. The Mac downloader validates the HTTPS release origin, universal executable, app signing requirement and Gatekeeper assessment before saving the ZIP. If you need another installation method, use [Claude Desktop](https://claude.com/download).

Пункт 5 напрямую обращается к Anthropic и сохраняет файл в «Загрузки». Код проверяет издателя и архитектуру MSIX на Windows. На Mac предусмотрены проверка подписи приложения, архитектур и оценка Gatekeeper. Бета-версия ещё не проверена на устройстве Apple.
