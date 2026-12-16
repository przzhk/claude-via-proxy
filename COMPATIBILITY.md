# Совместимость · Compatibility

| Среда / Environment | Проверка / Evidence |
| --- | --- |
| Claude Desktop 19.28495.1.0 + Claude Code 2.1.347 | После исправления 403 один запрос прошёл с первой попытки. Обнаружение новой версии проверяется отдельно на макете. / One live request after the fix, simulated helper update. |
| Windows 11 Pro x64, Windows PowerShell 5.1, Claude MSIX 19.28495.1.0 | Живой запуск, HTTPS, блокировка стороннего клиента и вызов обработчика обновлений / Live launch, HTTPS, client rejection, update event handler |
| MSIX 19.9903.1.0, 19.28495.1.0, 77.1234.99.0 | Подставные манифесты с двумя путями к Claude.exe для каждой версии. Последний номер вымышлен. / Six simulated layouts, last version synthetic |
| Windows ARM64 | Выбор пакета проверен в тесте. Нативного запуска нет / Package selection only |
| Windows Squirrel, распакованный EXE | Не поддерживаются правилами семейства MSIX / Unsupported |
| macOS 13+ Apple Silicon и Intel | Бета. Кросс-компиляция и тесты общего кода. Требуется запуск на Mac / Beta, native verification required |

## Windows

При обновлении с публичной v3.0.0 используйте меню **3.1.0**, затем **[4] → [1]**. Старые установщики могут перезаписать новые файлы. Установка и восстановление правил требуют UAC. Задача Планировщика работает от пользователя без повышенных прав. Если приложение остаётся в трее после обновления, выберите Quit.

Проверяется фактическая структура установленного пакета. Версия не закреплена. При смене семейства `Claude_pzs8sxrjxfjjc`, имени основного процесса, параметров Electron или модели установки нужна повторная проверка совместимости. При несовпадении известных требований запуск останавливается.

Use **[4] → [1]** in the 3.1.0 menu to migrate from v3.0.0. Avoid older installers. No fixed Claude version is required. The package family, executable identity and supported Electron proxy arguments must still match. Windows may request UAC to restore rules. Choose Quit if Claude stays in the tray.

## Release gate

Before publication verify the real update cycle, native macOS Keychain and Launch Services, both Mac architectures and the CI artifact attestations. A simulated update is not evidence that an unknown future Claude release works.
