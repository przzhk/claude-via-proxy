# Claude via Proxy · macOS 13+ · Beta

[English](#english)

Сборки для Apple Silicon и Intel подготовлены на Windows. Запуск на macOS, работа Связки ключей, проверка подписи и запуск Claude через Launch Services требуют проверки на Mac. Для строгой изоляции трафика эта версия не подходит.

1. В Терминале выполните команду из [README](../README.md). Подтвердите установку клавишей Y. Программа создаёт `~/Applications/Claude via Proxy.app`. Повторная команда открывает меню.
2. Если нет Claude Desktop, нажмите **5**. Архив загружается по [индексу Anthropic](https://downloads.claude.ai/releases/darwin/universal/RELEASES.json). Откройте ZIP в папке загрузок. Перенесите Claude.app в /Applications или ~/Applications.
3. Клавиша **2** открывает список профилей. Для добавления нажмите **2** ещё раз и задайте имя. Вставьте, например, `socks5://user:password@203.0.113.10:1080`. Поддерживаются IP-адреса, HTTP, HTTPS, SOCKS5 и SOCKS5h. Без префикса используется HTTP. Ввод виден. После проверки подтвердите страну двухбуквенным кодом.
4. **3** — проверка, **1** — запуск. Сначала закройте обычный Claude через Quit. **8** — смена языка. Если Claude обновился и перезапустился сам, закройте его и откройте через Claude via Proxy.
5. Удаление: закройте Claude, удалите профили через **2 → 4**, удалите лаунчер из ~/Applications и папку `~/Library/Application Support/Claude via Proxy`. При обновлении предыдущая копия может сохраняться под именем `.cvp-previous-…` в ~/Applications.

**Ограничения.** Лаунчер проверяет HTTPS и страну через прокси. Если страна изменится или проверка не пройдёт, релей закроется. Это не блокирует попытки приложения выйти в сеть самостоятельно. Системные настройки DNS и брандмауэра не меняются. Лаунчер имеет локальную ad-hoc подпись, без Developer ID и нотариального заверения. Если macOS запрещает запуск, не отключайте Gatekeeper. Обновление лаунчера выполняется повторной командой, без фоновой установки.

## English

Apple Silicon and Intel binaries are cross-compiled on Windows. Native macOS execution, Keychain, signature validation and Launch Services remain unverified. This beta is unsuitable when you require enforced network isolation.

1. Run the [Terminal command](../README.en.md) and confirm with Y. The launcher is installed into `~/Applications/Claude via Proxy.app`. Rerun the command to manage or upgrade it.
2. Press **8** for English. **5** downloads the latest universal Claude ZIP from Anthropic. Extract it and move Claude.app into /Applications or ~/Applications.
3. Use **2 → 2** to name a profile and paste a visible proxy line such as `socks5://user:password@203.0.113.10:1080`. Use a numeric IP. HTTP is the default. HTTPS, SOCKS5 and SOCKS5h are supported. Type the displayed country code to save the profile in Keychain.
4. **3** checks the connection. Quit any running Claude instance, then choose **1**. Relaunch through the wrapper after a Claude update.
5. To uninstall, quit Claude, use **2 → 4** to delete saved profiles, then remove the launcher and `~/Library/Application Support/Claude via Proxy`. Previous copies may remain in ~/Applications as `.cvp-previous-…`.

The relay closes on country mismatch or failed lookup. It does not block independent connections by Claude or its helpers. The app is locally ad-hoc signed without Developer ID or Apple notarization. Do not disable Gatekeeper. No background self-update, system DNS or firewall changes.

**6** · Обезличенный отчёт в папке загрузок. / Redacted report in Downloads.
