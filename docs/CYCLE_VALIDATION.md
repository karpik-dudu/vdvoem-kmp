# Проверка календаря цикла — 2026-12-12

Публикационная ветка отделена от незавершённых изменений CI и сценариев обмена Android↔iOS.
Новые факты и параметры прогноза локальны; обычный JSON-бэкап и системные виджеты их не получают.

## Подтверждённые проверки исходного рабочего дерева

| Уровень | Результат |
|---|---|
| JVM: domain / cycle VM / data / sync | PASS: 97 + 32 + 22 + 51 = 202; без ошибок и пропусков |
| SQL host | PASS: 5 + 7 |
| Сборка QA APK / instrumentation APK / lint календаря | PASS; предупреждения lint о зависимостях и типографике |
| Samsung SM-A226B: хранение и миграции | PASS: 3 теста, включая v1→v14 и независимую v13→v14 fixture |
| Samsung: UI CRUD и доступность | PASS: 2 теста; полный итоговый прогон `OK (2 tests)` |
| Android Emulator | NOT RUN |
| iOS Simulator / физический iPhone | NOT RUN: проверка выполнена на Windows |

UI проверяет два периода 1–5 и 29 января–2 февраля: интервал 28 дней, длительность
5 дней включительно, источник и дата прогноза. Проверены исправление с сохранением UUID,
неизвестное окончание, последующее завершение, удаление с подтверждением, дубликаты,
пересечения, будущие и некорректные даты, пересоздание Activity. Проверены LIGHT/DARK,
шрифт 2×, landscape, клавиатура, сохранение и отмена.

Отдельный ручной сценарий: запись с неизвестным окончанием пережила force-stop,
обновление APK и холодный запуск с тем же UUID и `null` end. Затем она удалена через UI.

После UI-очистки PRIVATE локальная копия БД сравнивалась с исходной v13: все строки
12 прежних таблиц идентичны, `integrity_check=ok`, активных тестовых периодов 0,
локальных параметров 0. Три прежних файла DataStore совпали побайтно. Тема,
системный шрифт и режим ночной темы восстановлены. Копии БД и содержимое записей
не включаются в Git и артефакты публикации.

## Проверка отдельной публикационной ветки

Код коммита `ede5d80` в `feat/cycle-facts-forecast` перепроверен отдельно от рабочего дерева:

- Обе QA-сборки и lint календаря — PASS.
- JVM: domain97 + cycle32 + data22 + sync51 = **202 PASS**, ошибок и пропусков нет.
- SQL host: **5 + 7 PASS**.
- Samsung с явным `qaDeviceSerial`: **OK (5 tests)** одним прогоном, 288.343 с.
  Повторно пройдены оба теста хранения, цепочка миграций, CRUD и экран/доступность.
- PRIVATE снимок после проверки: v14, `integrity_check=ok`, все строки12 прежних
  таблиц идентичны исходной v13, активных тестовых периодов0 и локальных параметров0.
  Три прежних файла DataStore совпадают побайтно. Данные приложения не очищались.

На устройстве установлены APK этой публикационной ветки. Изменение описаний и отчётов
после проверки не меняет проверенный код. Результаты iOS и Android Emulator выше
относятся к локальной проверке; автоматический CI выполняется отдельно.

## Воспроизведение

Нужны JDK 21, Android SDK и настроенный `local.properties`. Версии зависимостей не менялись.
Windows-путь JDK задаётся окружением; рабочие исходники и ресурсы остаются UTF-8.

```powershell
./gradlew.bat -PkmpQa=true :core:domain:testDebugUnitTest :feature:cycle:testDebugUnitTest `
  :core:data:testDebugUnitTest :core:sync:testDebugUnitTest `
  :app:assembleKmpQaDebug :app:assembleKmpQaDebugAndroidTest :feature:cycle:lintDebug
python core/data/src/test/python/cycle_period_sql_test.py
python core/data/src/test/python/local_pair_sql_test.py
```

UI-сценарии разрешены только для `app.vdvoem.kmpqa`. Задайте `$qaSerial` серийным
номером явно выбранного тестового устройства. Не очищайте данные приложения;
CRUD откажется запускаться при существующей активной истории месячных.

```powershell
adb -s $qaSerial install -r app/build/outputs/apk/kmpQa/debug/app-kmpQa-debug.apk
adb -s $qaSerial install -r app/build/outputs/apk/androidTest/kmpQa/debug/app-kmpQa-debug-androidTest.apk
adb -s $qaSerial shell am instrument -w -r -e qaDeviceSerial $qaSerial `
  -e class app.vdvoem.ci.CyclePersistenceTest,app.vdvoem.ci.MigrationChainTest,app.vdvoem.ci.CycleCrudDeviceTest,app.vdvoem.ci.CycleScreenDeviceTest `
  app.vdvoem.kmpqa.test/androidx.test.runner.AndroidJUnitRunner
```

На Windows с кириллицей в пути локальная проверка JVM использует
`-Dorg.gradle.jvmargs="-Xmx3072m -Dfile.encoding=COMPAT"`; Linux/macOS этот обход не нужен.
Успех Android не подтверждает iOS, фоновые задачи или push на физическом iPhone.
