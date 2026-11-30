# MAX 6936 — локальная пересборка и проверка

Исходник: MAX 26.42.0 (6936), SHA-256 `14a42734c4c29478dca777014f6f13507b6fe42c5b6288edd45a9ef880e76f3e`. WhiteMAX 6856 не используется как исходник или эталон.

## Инструменты

Swift, Java/keytool, Apktool, Android SDK Build Tools (zipalign и apksigner). Tools.discover использует PATH, ANDROID_SDK_ROOT/ANDROID_HOME и стандартный путь SDK на macOS. Никаких APK или журналов не нужно загружать в GitHub. Команды выполнять в корне локальной копии репозитория.

```sh
swift build -c release --product VKPatchAudit
audit="$(swift build -c release --show-bin-path)/VKPatchAudit"
"$audit" max-methods original.apk > source-audit.json
"$audit" max-rebuild original.apk candidate-events.apk videoMyTracker > rebuild-events.json
"$audit" max-verify original.apk candidate-events.apk videoMyTracker > verify-events.json
```

CLI не перезаписывает существующий выходной файл. Код возврата 2 при неподтверждённой совместимости или неполной пересборке; 1 при исключении. Проверка не выполняет установку и не изменяет устройства. Отличие текущих сертификатов оригинала и кандидата ожидаемо; это не подтверждает совместимость обновления или входа.

## Порядок проверки

Начать с videoMyTracker, затем по одной категории: maxTrackerConfig, maxTrackerLocation, maxOneLog, maxDailyAnalytics, maxTracer, maxTracerStorage, maxOneLogScheduling, maxProfilerUpload, maxTrackerStartup, manifestPrivacy. Всего 11 доступных категорий. Каждый вариант создавать из неизменённого оригинала под отдельным именем. Указывать одинаковый список категорий при max-rebuild и max-verify. Не включать неподтверждённые категории в объединённый вариант. После статических проверок использовать отдельное тестовое устройство и сценарии max-android-smoke-test.md; соблюдать штатную авторизацию и правила установки Android.

## Ограничения

Наличие метода в DEX и совпадение его размера не гарантируют совпадения Smali-предиката. max-verify проверяет выбранные точные void-заглушки, шесть сеттеров, четыре частичных тела с защищёнными диапазонами и обработчиками исключений, объявления, архив, манифест и подписи. Семантика программы, остальные тела, JNI и Android остаются непроверенными. Не считать отчёт об успешной пересборке результатом тестирования входа, доставки сообщений или звонков.
