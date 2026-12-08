# Приёмка миграции KMP

Этот документ разделяет проверяемые уровни. Наличие файлов или успешный unit-тест
не считается доказательством работы на другой платформе. В отчёте у каждого уровня
должен быть `PASS`, `FAIL` или `BLOCKED` с датой, commit и командой.

## Матрица уровней

| Уровень | Что проверяется | Команда/условие | Какой результат разрешено объявить |
|---|---|---|---|
| Статический common-аудит | Запрет `android.*`, `java.*`, `javax.*`, `platform.*` в `commonMain`; границы `core`/`feature`; RU/EN keys; версия 13, имя `vdvoem.db`, таблицы и реальные SQL миграций | `python scripts/kmp/verify_common.py --report scripts/kmp/report.json` | `PASS` только если JSON имеет `status: pass`; `FAIL` не скрывать и не заменять ручным исключением |
| JVM/common unit | Домен, DTO, LWW, мапперы, обработка неизвестных JSON-полей | Gradle task конкретного модуля, без изменения тестового набора | Не доказывает компиляцию iOS и работу Room driver |
| Backend protocol | PostgreSQL revision/cursor, LWW+tombstone, pair isolation, token revocation, unknown fields, retries, surprise owner | См. ниже; `VDVOEM_TEST_DATABASE=1` и явный `JDBC_URL` | `PASS` только для disposable PostgreSQL; без БД — `BLOCKED`, не PASS |
| Android emulator | APK, миграция существующей базы, перезапуск процесса, темы, large text, offline→online | Разрешённый Android CI/emulator; install поверх базы, не чистая установка | Подтверждает только Android-сценарий |
| iOS Simulator | Сборка общего кода и host, миграция/открытие базы, локальное создание и чтение данных, темы и large text | macOS/Xcode CI; Windows результат не заменяет этот уровень | Не подтверждает push, фоновые ограничения или физический iPhone |
| Физические устройства | Android и iPhone на поддерживаемых версиях, secure token storage, сеть, фоновые ограничения, accessibility | Отдельная ручная запись с моделями/OS | Simulator/emulator не засчитывается как physical-device PASS |
| Полный cross-platform сценарий | Реальный Android↔iOS обмен через временный backend и сохранение после перезапуска | Сценарий ниже, с двумя чистыми профилями и одной старой Android-базой | Только полный протокол от создания пары до взаимной проверки данных |

## Фактический локальный прогон 2026-12-08

Рабочее дерево не имеет commit для фиксации версии; результаты относятся к текущим
локальным изменениям. Команды запускались на Windows с JDK 21 и параметром
`-Dfile.encoding=COMPAT`, необходимым Gradle worker из-за кириллического пути.

| Уровень | Результат | Свидетельство |
|---|---|---|
| Статический common-аудит | PASS | `python scripts/kmp/verify_common.py --report build/kmp/common-report-final.json` |
| JVM/common unit | PASS | `testDebugUnitTest`: 245 тестов, 0 пропусков и падений; `build/kmp/final-after-device-fix.log` |
| Android APK и lint | PASS | `:app:assembleDebug :app:lintDebug`; 0 Error/Fatal, 258 Warning |
| Android instrumentation | PASS | `:app:assembleDebugAndroidTest`; изолированный QA APK также собран |
| Физический Android | PASS | Samsung SM-A226B, Android 13/API 33; smoke `OK (1 test)`, темы, large text, Samsung IME, поворот, relaunch и сохранение synthetic pair |
| Android Emulator | BLOCKED | локальный SDK не содержит emulator; CI workflow подготовлен |
| Backend JVM | PASS частично | 16 passed, 3 PostgreSQL сценария skipped без disposable БД; `build/kmp/server-tests-final.log` |
| PostgreSQL integration | BLOCKED | локальная disposable БД отсутствует; production не использовался |
| iOS compile / Simulator | BLOCKED | Windows; запуск требует macOS CI |
| Physical iPhone / cross-platform sync | Не проверено | не запускалось, production backend не использовался |

Device smoke запускался только с пакетом `app.vdvoem.kmpqa`; системные настройки
устройства восстановлены, пользовательский пакет `app.vdvoem` не устанавливался и
его данные не изменялись. Артефакты: `build/kmp/device-smoke2.log` и
`build/kmp/device/`.

## Локальные проверки без сборки

```powershell
python scripts/kmp/verify_common.py --report scripts/kmp/report.json
```

Скрипт исполняет SQL, извлечённый из текущего `VdvoemDatabase.kt`, поверх v1
SQLite-схемы и seeded rows. Он проверяет цепочку 1→13, существование всех
исходных таблиц, имя файла и сохранность данных/tombstone. Он не является заменой
Room schema validation и не должен получить PASS, если common-аудит нашёл
platform import.

## Backend protocol tests

Тесты находятся в `server/src/test/kotlin/app/vdvoem/server/ProtocolContractTest.kt`.
Они намеренно не используют значения по умолчанию `localhost` и не подключаются к
production. Перед запуском требуется самостоятельно поднятый disposable PostgreSQL
(например, отдельная временная Compose-схема). Переменные должны быть заданы явно:

```powershell
$env:VDVOEM_TEST_DATABASE = "1"
$env:JDBC_URL = "jdbc:postgresql://127.0.0.1:5433/vdvoem_test"
$env:DB_USER = "vdvoem_test"
$env:DB_PASSWORD = "<temporary-password>"
& ".\gradlew.bat" -p server test --tests '*ProtocolContractTest'
```

Покрытые контракты:

- монотонный непрозрачный cursor (`serverTime`), retry без дубликата и LWW;
- tombstone не оживает от более старой offline-копии;
- pull/push изолированы `pair_id`, отзыв токена прекращает auth;
- неизвестные JSON-поля совместимы вперёд;
- `pair.id` из тела клиента не заменяет authenticated pair;
- owner surprise берётся из authenticated device identity, а не из `ownerDeviceId` клиента;
- partner не получает surprise, владелец получает его.

Без `VDVOEM_TEST_DATABASE=1`, без `JDBC_URL` или при недоступной БД тесты должны
быть `SKIPPED/BLOCKED`; это не доказательство backend PASS. PostgreSQL не следует
поднимать автоматически из теста и нельзя направлять тесты на production URL.

## Полный Android ↔ iOS сценарий

1. Создать временную БД/сервер и зафиксировать URL, commit и время; не использовать
   production. Установить Android build поверх существующей Android-базы v13 с
   именем `vdvoem.db`; до запуска сохранить скриншот/дамп количества строк и
   наличие одной записи с `deletedAt`.
2. На Android A создать пару `А`/`Б`, дождаться первого cursor и записать только
   выданный токен в штатное защищённое хранилище. На iOS B присоединиться по invite
   code; убедиться, что у B другой device token и device identity.
3. Офлайн на A создать событие, желание-сюрприз, подарок-сюрприз, задачу, запись
   дневника и общее напоминание. Создать личное напоминание. Удалить задачу,
   оставив tombstone. Перезапустить A до сети: локальные значения и tombstone
   должны остаться; личное напоминание не должно попасть в JSON push.
4. Подключить A и B к временному серверу. Выполнить pull/push с сохранением
   `serverTime` как `since`, затем повторить последний POST после искусственного
   timeout/повторного нажатия. Проверить на сервере одну строку сущности и отсутствие
   resurrection.
5. На B проверить: обычные данные пришли, задача остаётся удалённой, личного
   напоминания нет, surprise A отсутствует. На A проверить, что собственный
   surprise виден. Создать на B независимое обычное событие и проверить его на A.
6. Остановить сеть, изменить одну и ту же сущность на A и B с разными
   `updatedAt`, вернуть сеть и выполнить оба sync. Старое значение не должно
   перезаписать новое; курсор должен только расти.
7. Перезапустить процесс обоих приложений и повторить pull. Сравнить данные,
   tombstone, cursor и локальные настройки. Проверить RU/EN, светлую/тёмную тему,
   крупный текст и поворот/изменение размера окна там, где платформа это позволяет.
8. Отозвать B (`/v1/pairs/leave`) и доказать новым запросом, что старый token
   получает 401. Старые данные A и её токен должны продолжить работать.
9. Приложить к результату: Android model/OS, iOS model/OS or simulator, backend
   commit, migration evidence, request/response excerpts без токенов, screenshots,
   logcat/Xcode diagnostics и список непроверенных условий.

### Что запрещает ложный PASS

- чистая установка вместо обновления существующей базы не закрывает migration QA;
- Android emulator не закрывает iOS, а iOS simulator не закрывает push/background
  и физическое устройство;
- `serverTime` нельзя подменять `System.currentTimeMillis()` или объявлять по одному
  успешному POST;
- успешный ответ сервера без проверки тела партнёра не закрывает privacy;
- пропущенные/assumption-skipped backend tests нельзя считать passed;
- локальный common audit с `FAIL` не становится PASS из-за того, что Android
  компилируется.
