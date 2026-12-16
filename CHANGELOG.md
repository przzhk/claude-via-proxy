# Changelog

## 3.1.0 · release candidate

- Исправлен отказ 403 при подключении встроенного Claude Code без идентификатора MSIX. Новая версия агента вызывает внеочередную проверку правил и подписи. При смене пути Windows может запросить UAC.

- **[2] Мои прокси.** Именованные профили, отдельная проверка перед добавлением, ручной выбор, тест всех профилей и подтверждение смены страны.
- **[3] Диагностика.** На Windows проверяет пакет, файлы, ярлыки, правила, задачу обновления, доступ к WFP, TCP, UDP, кэш DNS и HTTPS. Отчёт содержит только версию меню, флаги и пустые значения. На Mac бета-версия экспортирует отчёт через [6].
- **Обновление.** Обычная смена профиля больше не переустанавливает рабочий лаунчер. Windows проверяет хэш и признак неизменяемого релиза, заменяет компоненты, выполняет самопроверку и при ошибке возвращает предыдущие файлы. Если старый лаунчер заменил только один файл, запустите [3] для восстановления комплекта.
- **Совместимость.** Определение установленного MSIX, повторные попытки чтения манифеста, привязка правил к семейству пакета и обработка одноимённых файлов в разных каталогах.
- **Безопасность.** Проверка владельца локального соединения, служебный ключ сеанса, отсутствие паролей в журнале, блокировка прямого выхода Windows. Прототип WFP работает только на чтение.

### English

Named profiles, country confirmation, local relay access control, diagnostics and redacted reports. Windows adds verified multi-file updates, rollback on validation failure, package discovery and event-driven firewall checks. Native Mac testing and release attestations are pending.

## 3.0.2 · local Windows build

MSIX update event handling, process exit and firewall change notifications, 500 ms TCP monitor. Not published.

## 3.0.1 · local Windows build

Firewall recovery and targeted suspension for direct connections. Not published.

## 3.0.0

First Mac beta, verified downloads of Claude Desktop, buffered HTTP CONNECT.

## 2.x

Windows proxy launcher, firewall rules, restart monitoring, SOCKS5, country checks, update checks and bilingual menus.
