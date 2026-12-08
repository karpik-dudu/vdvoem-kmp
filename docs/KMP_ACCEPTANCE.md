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

Локальные результаты получены до публикации снимка исходников `942ff8c` в открытом
репозитории `karpik-dudu/vdvoem-kmp`. Команды запускались на Windows с JDK 21 и параметром
`-Dfile.encoding=COMPAT`, необходимым Gradle worker из-за кириллического пути.

| Уровень | Результат | Свидетельство |
|---|---|---|
| Статический common-аудит | PASS | `build/kmp/final-audit.json` и publication audit: импорты, границы модулей, 26 resource-файлов, SQL-миграции; `publication_files_checked=26` |
| JVM/common unit | PASS | Ранее полный `testDebugUnitTest`: 245 тестов; после Native/resource-фиксов targeted `core:sync`, `core:domain`, `feature:cycle`: 106/106, 0 пропусков и падений |
| Android APK и lint | PASS | `:app:assembleDebug` и ранее `:app:lintDebug`; 0 Error/Fatal, warnings не блокируют сборку |
| Сборка Android instrumentation APK | PASS | QA-варианты `:app:assembleKmpQaDebug :app:assembleKmpQaDebugAndroidTest -PkmpQa=true` |
| Физический Android | PASS | Samsung SM-A226B, Android 13/API 33, только `app.vdvoem.kmpqa`: 3/3 теста — UI smoke, legacy Room v13 с identity и без него; темы, large text, Samsung IME, поворот, relaunch и сохранение synthetic pair |
| Android Emulator | BLOCKED | локальный SDK не содержит emulator; CI workflow подготовлен |
| Открытие старой Android БД v13 в Room KMP | PASS | QA instrumentation на Samsung: 2/2 сценария, независимый Room 2.6.1 v13 fixture, проверены исходный identity hash, вариант без `room_master_table`, DAO-значения и reopen |
| Полная цепочка Room 1→13 | PASS | Дополнительный `MigrationChainTest` на Samsung: 1/1, независимые DDL/seed v1 → штатная фабрика Room KMP, schema validation, данные/UUID/tombstone/defaults и нормализация дат, close/reopen. `build/kmp/migration-chain-device.txt`. Это отдельная isolated fixture, не установка старого APK поверх основной базы |
| Backend JVM | PASS частично | 16 passed, 3 PostgreSQL сценария skipped без disposable БД; `build/kmp/server-tests-final.log` |
| PostgreSQL integration | BLOCKED | локальная disposable БД отсутствует; production не использовался |
| iOS compile / Simulator | BLOCKED | Windows; запуск требует macOS CI |
| Physical iPhone / cross-platform sync | Не проверено | не запускалось, production backend не использовался |

Device smoke запускался только с пакетом `app.vdvoem.kmpqa`; системные настройки
устройства восстановлены, пользовательский пакет `app.vdvoem` не устанавливался и
его данные не изменялись. Последний прогон: `build/kmp/qa-physical-smoke.log`,
`build/kmp/qa-physical-relaunch.xml`, `build/kmp/qa-physical-logcat.txt`; XML после
force-stop содержит `CI Anna` и `CI Victor`, FATAL/ANR не обнаружены.

## GitHub Actions 2026-12-08

Репозиторий открыт: [karpik-dudu/vdvoem-kmp](https://github.com/karpik-dudu/vdvoem-kmp).
Каждая строка содержит свой run/commit; локальные ограничения из таблицы выше
описывают Windows-прогон и не подменяют результаты CI.

| Уровень | Результат | Свидетельство |
|---|---|---|
| Backend / PostgreSQL | PASS | [run 48117432854](https://github.com/karpik-dudu/vdvoem-kmp/actions/runs/48117432854), `b0e028c`: ephemeral backend integration PASS |
| Android build | PASS | [run 48117432655](https://github.com/karpik-dudu/vdvoem-kmp/actions/runs/48117432655), `b0e028c`: common audit, 248 unit tests без ошибок/пропусков, lint, debug/release APK; XML скачаны в `build/kmp/android-evidence-b0e028c` |
| Android emulator | PASS | Тот же run `48117432655`: XML подтверждает 3/3 instrumentation, 0 failures/errors/skipped; темы, клавиатура, крупный текст, landscape и relaunch |
| Android после согласования Koin | PASS | `b0e028c`, publication snapshot: `:app:assembleDebug testDebugUnitTest` — BUILD SUCCESSFUL, 248 tests, 0 failures/errors/skipped. Samsung SM-A226B/API33: Room 2/2 и UI smoke 1/1 PASS после снятия keyguard, cold relaunch сохранил CI Anna / CI Victor, process logcat без FATAL/ANR. Логи `build/kmp/koin411-*`; новый emulator-прогон учитывается отдельно |
| iOS Intel Kotlin/Native | PASS | [run 48102496634](https://github.com/karpik-dudu/vdvoem-kmp/actions/runs/48102496634), `e895735`: `linkDebugFrameworkIosX64`, общий `iosX64Test` — BUILD SUCCESSFUL; XML artifact `ios-simulator-x86_64`: 105 tests, 0 failures/errors/skipped. Модули без Native-тестов имеют task SKIPPED и не добавляются в число passed |
| iOS Intel Xcode host / Simulator UI | FAIL | Тот же run `48102496634`: Swift host и WidgetKit extension скомпилированы, Xcode linker не нашёл `LocalViewModelStoreOwner$stableprop_getter` из Lifecycle Compose. Приложение не слинковано; XCTest, проверка `.app/compose-resources`, сохранение после перезапуска и темы ещё не выполнены |
| iOS arm64 compile / Simulator | BLOCKED | Runs `48042615192`, `48054376064`, `48060005123`, `48063579338`: hosted `macos-15` runner не выделен до checkout из-за capacity constraints; это не результат компиляции. Ручной `intel_only=true` проверяет доступный Intel runner отдельно |

Для Xcode linker Koin согласован на 4.1.1 (`b0e028c`), как рекомендовано upstream
CMP-9241. В [run 48117433199](https://github.com/karpik-dudu/vdvoem-kmp/actions/runs/48117433199)
Native Gradle завершился `BUILD SUCCESSFUL in 10m52s`, но `simctl bootstatus -b`
завис на `Waiting on System App` до Xcode. Прогон отменён после диагностики;
это не повторный linker FAIL и не доказательство его исправления. Следующий
скрипт собирает host и сохраняет app до boot, ожидание загрузки ограничено600s.

Android smoke выдаёт разрешение уведомлений до launch, использует фактический
RU/EN-селектор, сохраняет APK до cold relaunch и выгружает штатный additional output.
Для iOS настройка окна формы вынесена в expect/actual: Android сохраняет
`decorFitsSystemWindows=false`, iOS использует общий конструктор. Android-компиляция
исправления Android — PASS. Граф iOS выбирал datetime 0.7.1 через CMP Material 3; зависимости
согласованы с ним, а общее время переведено на `kotlin.time`. В sync вынесена
платформенная короткая блокировка для синхронных lifecycle-вызовов. Эти изменения
прошли Native compile/tests в run `48102496634`, но Xcode host пока не слинкован. Локально QA также подтвердил legacy Room v13 на физическом
Android в изолированном applicationId.

Серверный HTTP contract не доказывает обмен между установленными Android и iOS
клиентами. Физический iPhone и Android↔iOS sync остаются непроверенными независимо
от результата CI.

В `b0e028c` скачанный backend XML дополнительно подтверждает 19/19 JVM-тестов
без ошибок и пропусков. `contract.json` перечисляет 15 проверок настоящего
Ktor/PostgreSQL и явно указывает `android_ios_app_e2e=false`;
артефакты сохранены в `build/kmp/backend-evidence-b0e028c`.

### Подготовка проверки двух приложений (ещё не результат)

Android `SyncE2ETest.exchangeWithIos` вызывается только явно, с `e2ePhase`,
`e2eMarker` и адресом disposable Quick Tunnel; production-адрес отклоняется.
Тест работает через штатный DI, репозитории, `SyncController`, Room и vault
установленного `app.vdvoem.kmpqa`. Контейнер production-пакета не используется.
Пока это проверка компиляции сценария, не PASS сетевого обмена.

`scripts/ci/android-sync-e2e.ps1` запускает отдельные процессы для фаз `publish`,
`receive`, `persisted`. Последняя фаза требует предварительно остановленный
временный backend: Application сама планирует sync при старте, и доступный сервер
мог бы скрыть потерю локальной базы повторным скачиванием. JSON evidence содержит
только синтетические IDs и invite, без токена и дампа vault.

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
