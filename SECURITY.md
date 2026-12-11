# Security · Безопасность

**Do not post credentials, config files, IP addresses, logs or screenshots of proxy settings in issues.** Report vulnerabilities through [private reporting](https://github.com/przzhk/claude-via-proxy/security/advisories/new) if available. Otherwise open a request for private contact without technical details.

**Не публикуйте пароли, адреса, конфигурацию, журналы или скриншоты настроек.** Об уязвимости сообщите [приватно](https://github.com/przzhk/claude-via-proxy/security/advisories/new), если функция доступна. Иначе запросите закрытый канал через Issue без технических подробностей.

## Trust boundaries

- From a normal shell, only creation of firewall rules requests administrator privileges. The release loader verifies the SHA-256 of install.ps1. The downloaded installer contains all runtime components. The HTTPS test connects to api.anthropic.com through the configured proxy. A checksum does not authenticate the loader itself.
- The relay accepts local connections without authentication. Other processes on the same PC can use it. Avoid shared machines. DPAPI protects the stored password under the current Windows account. It cannot protect against processes running as that user.
- Plain HTTP sends Basic credentials over an unencrypted hop. An explicit https:// prefix requires TLS to the proxy with certificate validation. Only use a trusted, protected path to your proxy. HTTPS protects the tunneled content but the proxy sees the destination and connection metadata.
- The package rule excludes 127.0.0.1. It does not restrict localhost access to one port. Shared Windows DNS, other local forwarders, external helpers and VM traffic may fall outside the rules. No claim of complete DNS isolation or anonymity.
- A failed install can leave blocking rules active. See the removal instructions in the README.

## Границы защиты

При запуске из обычной консоли права администратора запрашиваются только для создания правил брандмауэра. Проверка SHA-256 фиксирует версию исходников. Встроенный релей проверяет подключение к api.anthropic.com через прокси. Релей доступен другим процессам компьютера без пароля. DPAPI защищает пароль на диске в рамках учётной записи. Для обычного HTTP авторизация Basic до прокси не шифруется. Префикс https:// включает TLS до прокси с проверкой сертификата. Используйте доверённый защищённый канал. Прокси видит адрес назначения. Правила оставляют доступ ко всем портам 127.0.0.1 и не гарантируют изоляцию системной службы DNS, сторонних программ и виртуальных машин.

## SOCKS5

The relay uses [SOCKS5 CONNECT](https://www.rfc-editor.org/rfc/rfc1928.html) with remote destination lookup. [Username/password authentication](https://www.rfc-editor.org/rfc/rfc1929.html) is unencrypted on the proxy hop. Use a protected path. With credentials configured, the relay refuses anonymous fallback. No UDP forwarding.

Релей передаёт домен назначения SOCKS5-серверу. Логин и пароль SOCKS5 передаются до прокси без шифрования. Используйте защищённый канал. При заданном пароле переход на анонимный доступ запрещён. UDP не поддерживается.

## Updates and IP lookup · Обновления и внешний IP

The permanent command runs code from the main branch. Its loader pins the installer hash. The launcher checks GitHub Releases over the configured relay, compares semantic versions, rejects drafts and prereleases and verifies the exact installer bytes against the release asset digest before extracting the launcher. A digest supplied by GitHub is not an independent publisher signature. The repository and GitHub are trusted. Option 7 disables automatic checks. If a check fails the installed launcher remains in use.

Option 3 and -Check contact IPinfo through the relay. The service sees the exit IP. The result appears in the console and may be captured by terminal transcripts. Normal Claude launches do not request geolocation.

Постоянная команда запускает загрузчик из ветки main. Автообновление доверяет GitHub и владельцам репозитория. Контрольная сумма GitHub подтверждает совпадение файлов, но не заменяет цифровую подпись издателя. Автообновления отключаются в пункте 7. Пункт 3 и параметр -Check обращаются к IPinfo через прокси. Результат может попасть в запись терминала. При обычном запуске Claude геолокация не запрашивается.
