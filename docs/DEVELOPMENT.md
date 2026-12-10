# Разработка VK Patch Studio

[Главная](../README.md) · [Совместимость](COMPATIBILITY.md) · [Изменения](../CHANGELOG.md)

## Архитектура

| Компонент | Назначение |
| --- | --- |
| [PatchCore](../Sources/PatchCore/) | Каталог, ZIP/AXML/DEX, структурный анализ, модификация, проверка и отчёты |
| [VKPatchCoreABI](../Sources/VKPatchCoreABI/) | JSON/C ABI v1, прогресс, Android-host |
| [VKPatchStudio](../Sources/VKPatchStudio/) | macOS SwiftUI, системные диалоги, настройки, журнал, обновления, ADB |
| [Android](../android/) | Kotlin/Compose, JNI, SAF и встроенные инструменты |
| [VKPatchAudit](../Sources/VKPatchAudit/) | CLI анализа и независимых проверок |
| [Tests](../Tests/) / [мобильные тесты](../android/app/src/test/) | Swift XCTest и Kotlin/JVM регрессии |
| [scripts](../scripts/) / [tools](../tools/) | Сборка, упаковка, проверки CI и диагностика |

Единственный источник правил — Swift. Не дублируйте каталог в Kotlin. ApplicationProfile, RuleCatalog, Compatibility и CoreAPI задают идентификацию, выбор, структурные допуски и результат. PatchRuntime инъецирует runner, инструменты, рабочий каталог и ключ подписи. StudioSession и AndroidDiagnosticsSession отделяют десктопную логику от SwiftUI; Android использует StudioModel и JNI. Windows x64 — сборка ядра и ABI smoke-test, не готовое GUI.

### Путь обработки

1. Идентификация, проверка архива, размеров, путей и доступного пространства.
2. CRC, декомпиляция, структурный поиск Smali/DEX/AXML.
3. План совместимости и изменение разрешённых целей.
4. Пересборка, проверка инвентаря архива и сохранности неизменённых DEX, где применяется выборочная пересборка.
5. Выравнивание, локальная подпись, проверка сертификата, манифеста и содержимого.
6. Публикация нового файла только после проверки; очистка рабочего пространства.

Анализ не должен создавать изменённый APK. Не обходите запрет публикации при неоднозначности, ошибках формата, превышении бюджета или неподтверждённых зависимостях. ZIP/CRC — проверка целостности, не происхождения. 16-КиБ выравнивание ZIP не исправляет выравнивание ELF.

## Сборка из исходников

Рабочая ветка — main.

```bash
git clone https://github.com/RedGreenBOX/VK-Patch.git
cd VK-Patch
swift test
swift run VKPatchAudit catalog > catalog.json
```

SwiftPM требует Swift 5.9 или новее по манифесту; для воспроизводимости используйте закреплённые версии CI. На Linux нужны Swift и zlib development headers (например, zlib1g-dev в Ubuntu).

### macOS ARM64

CI использует Xcode 26.3, Oracle JDK 27.0.1.1 ARM64, Apktool 3.0.3, Android Build Tools 37.0.0, android-36. Для локального DMG настройте JAVA_HOME и ANDROID_HOME (или ANDROID_SDK_ROOT). См. [установку инструментов](../scripts/install-android-tools.sh) и [workflow](../.github/workflows/dev-dmg.yml).

```bash
swift run VKPatchStudio
swift test
bash build-dmg.sh
```

Встроенный комплект имеет приоритет; пользовательские пути задаются в настройках. Сборка DMG проверяет инструменты, архитектуру, подпись и пробную обработку APK.

### Android ARM64

На Linux: Swift 6.4.3 и совпадающий Android Swift SDK, NDK r30, JDK 17, Gradle 8.13, Android SDK 36/Build Tools 36.0.0. Настройте пути SDK/NDK по [android-dev.yml](../.github/workflows/android-dev.yml).

```bash
# JVM-тесты без Android SDK и JNI:
gradle --no-daemon -p android/tools-check test

# Полная сборка:
bash scripts/build-android-native.sh
gradle --no-daemon -p android :app:testDebugUnitTest :app:assembleDebug
```

APK: android/app/build/outputs/apk/debug/app-debug.apk. Нативный скрипт собирает Swift ABI и JNI-библиотеки в ARM64 jniLibs. CI проверяет состав, launcher-ресурсы, манифест, подпись, выравнивание и CRC.

### Мобильная среда исполнения

| Компонент | Реализация |
| --- | --- |
| Swift/JNI | Локальная библиотека ядра и C-мост |
| Java API | Android ART/JCA |
| DEX | Smali, Baksmali, dexlib2 3.0.9 |
| ZIP/CRC/APKS | Встроенная потоковая проверка и упаковка |
| Zipalign | Встроенная реализация 4 байт / 16 КиБ |
| Подпись | Google apksig 8.13.2 |
| Ключ | RSA-2048, PKCS12, JCA и Bouncy Castle 1.81 |

Версии задаёт [libs.versions.toml](../android/gradle/libs.versions.toml). DEX-адаптер реализует ограниченный raw-resource контракт, а не полный Apktool. AAPT2 на смартфоне отсутствует. При обычном профильном анализе, кроме 2ГИС и универсального аудита, лишние ресурсы не записываются; полная CRC-проверка сохраняется, пересборка такого проекта запрещена. Лимит потоков DEX учитывает heap и размер DEX. Число CPU не гарантирует такое же число потоков.

Android импортирует и экспортирует через SAF, работает в приватных каталогах. Ключ подписи сторонних APK: приватный files/signing/local-test.p12; это не аппаратный Android KeyStore. На macOS — ~/Library/Application Support/VKPatchStudio/local-test.p12. Не сбрасывайте ключ при обычном обновлении. Удаление приложения или данных Android может уничтожить ключ.

## Core API v1

Определения: [CoreAPI.swift](../Sources/PatchCore/CoreAPI.swift), [CoreABI.swift](../Sources/VKPatchCoreABI/CoreABI.swift), [vkpatch_core.h](../include/vkpatch_core.h).

```bash
swift build --product VKPatchCoreABI
```

Синхронные UTF-8 JSON-запросы:

```json
{"version":1,"operation":"profiles"}
{"version":1,"operation":"preview","input":"/path/input.apk"}
{"version":1,"operation":"selection","selection":{"package":"com.vkontakte.android","action":"recommended","selected":[]}}
{"version":1,"operation":"run","run":{"input":"/path/input.apk","selected":["manifestPrivacy"],"tools":{"apktool":"/path/apktool","zipalign":"/path/zipalign","apksigner":"/path/apksigner","keytool":"/path/keytool"}}}
```

Отсутствие output означает анализ, новый путь output — модификацию. Успешный ok не равен summary.canPublish; проверяйте оба признака и наличие файла. Ответ содержит version, ok, результат или error. Android-host может добавить code и stage. Прогресс: kind, step, total, message, опциональные scanned/matches.

| Операции | Назначение |
| --- | --- |
| profiles, identify, preview, selection | Профиль, идентичность, изображение, выбор категорий |
| archiveCheck, run, tools, diagnose | CRC, обработка, инструменты, диагностика |
| cleanup, androidRelease | Очистка старых рабочих каталогов, метаданные обновления |
| validateRun | Только Android-host: проверка запроса и приватных путей |

Android использует vkpatch_core_android_read для разрешённых read-only операций и vkpatch_core_android_execute для hosted-операций. Конфигурация: cacheDirectory, filesDirectory, available. Вход и выход проверяются на нахождение в приватном кеше. Допустимые tool ID: apktool, zipalign, apksigner, keytool, zip, unzip. Tool callback получает JSON, пишет журнал и возвращает код; произвольный shell/PATH запрещён. validateRun не гарантирует применимость патча.

Вызовы выполняются вне UI-потока. Контекст callback принадлежит вызывающей стороне и живёт до завершения синхронного вызова; строки событий заимствованы. Результат освобождайте ровно один раз через vkpatch_core_free. Desktop ABI поддерживает кооперативную отмену vkpatch_core_cancel_token_* и vkpatch_core_execute_cancellable, но не убивает subprocess. Не записывайте один выходной файл или ключ параллельно.

Дополнительные контракты:
- selection: recommended, all, clear, set; последний требует patch и enabled.
- preview: до 2 МиБ растровой иконки, данные APK и доступность нативных опций.
- summary: ограниченные представления диагностики (500 строк) и категорий (100 строк на карточку); полный отчёт экспортируется отдельно.
- universal: доступные категории и approvedSHA выдаёт применимый анализ. Модификация передаёт явный выбор и approvedAdSHA; исходник проверяется повторно.
- 2ГИС: nativeOptionIDs (adStories, saluteFlag, brandedBanners, zvukFlags, commercialMarkers, navigationAds); неизвестные ID и смешивание с nativeOptions запрещены. Динамический SHA разрешается только подтверждённым анализом.

## Тестирование и CI

| Workflow | Назначение |
| --- | --- |
| [core-check](../.github/workflows/core-check.yml) | Linux XCTest, каталог, тесты диагностических скриптов |
| [core-portability](../.github/workflows/core-portability.yml) | Android ARM64 cross-build, Windows x64 DLL/ABI smoke |
| [android-dev](../.github/workflows/android-dev.yml) | JVM-тесты, Swift/JNI, APK, проверка и публикация |
| [dev-dmg](../.github/workflows/dev-dmg.yml) | macOS тесты, DMG, публикация |
| [self-hosted-linux](../.github/workflows/self-hosted-linux.yml) | Опциональная локальная проверка |

Unit-тесты, сборка, диагностика синтетического APK и проверка стороннего APK на смартфоне — разные уровни. При ошибке до старта runner проверьте ограничения Actions и billing.

На смартфоне диагностика проверяет Swift/JNI (включая изолированный сквозной тест), ART, DEX, ZIP, выравнивание, ключ и подпись. Сквозной тест использует временный ключ и не устанавливает результат. Прохождение необходимо подтвердить на устройстве.

### Локальная проверка без Actions

В изолированной Ubuntu 24.04 x64 с Git, Python 3, Swift, zlib development headers и build dependencies:

```bash
bash scripts/self-hosted-build.sh core
# При настроенных Android SDK/NDK, Gradle и JDK:
bash scripts/self-hosted-build.sh android
```

Логи и проверенные результаты: ~/vkpatch-results (VKPATCH_RESULTS_DIR переопределяет путь). Скрипт не публикует релизы. Для публичного репозитория предпочтительны GitHub-hosted runners или прямой локальный запуск. При необходимости собственного runner используйте изолированную VM, непривилегированного пользователя и метку vkpatch-linux. Не давайте доступ к секретам, Docker socket или основному серверу. Включение — repository variable VKPATCH_SELF_HOSTED=true. Не выполняйте непроверенный код или PR форков на постоянном runner. Workflow также допускает старую ветку vk-62555-compatibility; дальнейшая разработка — main.

## Публикация и ключи

Три независимых rolling pre-release: dev (DMG), android-dev-debug (debug APK), android-dev (APK с закреплённым сертификатом). До завершения проверок может оставаться предыдущая успешная сборка. Не меняйте существующий сертификат и не откатывайте номер сборки.

На доверенной машине с JDK, OpenSSL и авторизованным GitHub CLI:

```bash
bash scripts/setup-android-release-key.sh
```

Скрипт создаёт приватную резервную копию и не заменяет существующий ключ. Секреты: VKPATCH_ANDROID_KEYSTORE_B64, VKPATCH_ANDROID_STORE_PASSWORD, VKPATCH_ANDROID_KEY_PASSWORD. Переменные: VKPATCH_ANDROID_KEY_ALIAS, VKPATCH_ANDROID_CERT_SHA256 (64 lowercase hex), VKPATCH_ANDROID_AUTO_PUBLISH=true. При прерывании сохраните созданный ключ и завершите настройку с ним. Никогда не загружайте ключ или пароль в Git.

```bash
gh workflow run android-dev.yml --repo RedGreenBOX/VK-Patch --ref main -f publish=true
```

Без постоянной конфигурации публикуется отдельный debug-канал. Ключ самого патчера и ключ обрабатываемых APK независимы. Обновление Android проверяет пакет, номер сборки, SHA-256, сертификат и требует системного подтверждения; токен для публичных загрузок не нужен.

## Ведение проекта

Небольшие проверяемые коммиты в main. Не добавляйте отдельный README на каждую версию. Новые правила сопровождайте структурными регрессиями, фиксируйте версию входного APK и уровень доказательства в [совместимости](COMPATIBILITY.md). Не храните сторонние APK, ключи и чувствительные журналы в Git.

Источники инструментов: [Swift](https://www.swift.org/) · [Apktool](https://apktool.org/docs/cli-parameters/) · [Smali](https://github.com/google/smali) · [apksigner](https://developer.android.com/tools/apksigner) · [zipalign](https://developer.android.com/tools/zipalign).

Универсальный аудит вычисляет SHA-256 встроенным потоковым FileSHA256, без /usr/bin/shasum; проверка нативной библиотеки 2ГИС читает ZIP-запись непосредственно. Это сохраняет проверки хеша и убирает зависимость от настольных утилит на Android.

Мобильная оптимизация: DEX читается непосредственно из ZIP в один ограниченный массив с проверкой CRC; неизменённые staged DEX используются без второй копии, DEFLATED-записи упаковываются за один проход, STORED по-прежнему предварительно измеряются. Буфер ZIP-выравнивания переиспользуется. Финальные проверки сохранности, CRC, подписи и выравнивания остаются обязательными. События журнала группируются в ограниченные пакеты без потери строк.

Android совмещает CRC исходного архива с декомпиляцией: проверяются все записи, включая пропущенные ресурсы, каталоги и старые подписи. Неполная проверка запрещает дальнейший анализ; при отказе декодированный каталог удаляется. Отдельная команда «Проверить CRC», проверки APKS, итогового APK и настольные проверки сохранены.

## GPU compute (экспериментально)

Metal (macOS) и OpenGL ES 3.1 Compute (Android) выполняют пакетный поиск 4-байтовых префиксов в крупных ресурсах и нативных библиотеках read-only аудита 2ГИС. Границы блоков перекрываются на 3 байта; CPU проверяет полные токены. Первый большой файл сравнивается с CPU по результату и времени; если GPU недоступен, расходится или медленнее, используется CPU. Модификация, защита от удаления SDK, CRC, SHA-256, подпись и структурный DEX/Smali-разбор остаются на CPU. Android GPU-библиотеки загружаются динамически; аппаратная проверка нужна на каждом классе устройств. Производительность всего процесса пока не измерена.

В диагностике компонентов появился отдельный GPU compute-тест на обеих платформах (Core API gpuCheck). Он проверяет невыравненные и пересекающие границу буфера префиксы, сравнивает с CPU, выводит времена; отсутствие GPU не блокирует обработку. Программные GLES-рендереры SwiftShader, llvmpipe и softpipe отклоняются.

Общая дополнительная GPU-инвентаризация литералов DEX доступна при анализе любого поддерживаемого профиля и неизвестного APK в универсальном режиме. Для универсального режима используются уже прочитанные DEX; для остальных — ограниченный дополнительный проход без временной копии. Размер раздела 8–32 МиБ, общий бюджет 96 МиБ. Неподдерживаемые устройства не выполняют дополнительное чтение; после невыгодной калибровки дальнейший GPU-поиск прекращается. Отчёт отдельно показывает фактические GPU/CPU-разделы и ограничения покрытия. Это не замена декомпиляции и не доказательство ускорения общего времени анализа; результаты не участвуют в выборе патчей или проверке совместимости.

## Аппаратные инструкции и память

Общее ядро использует 16-байтовый SIMD-поиск NEON (ARM64) или SSE2 (x86-64) для точных четырёхбайтовых сигнатур. На Apple Silicon и Android ARM64 аппаратные SHA-256 и IEEE CRC32 выбираются по доступным CPU-флагам (sysctl/getauxval) и контрольному вычислению; если проверка не проходит, остаются переносимый SHA-256 и zlib CRC32. CRC-ускорение относится к потоковому извлечению ядра, а не ко всем ZIP-инструментам. GPU сравнивается с новым CPU-путём. Архитектурные расширения не включаются глобально, поэтому запуск на неподдерживаемом процессоре не требует этих инструкций. Журнал показывает реально выбранные CPU-бэкенды. NPU/DSP, медиакодеки и выделенные блоки кодирования видео для DEX, Smali, ZIP и подписи неприменимы; доступ к ним не даёт доказанного выигрыша.

Android запрашивает android:largeHeap; это разрешение на больший managed heap, а не создание физической RAM. Фактический Runtime.maxMemory, обычный и расширенный классы памяти отображаются в настройках. Перед обработкой число потоков ограничивается текущей доступной RAM/lowMemory; перед чтением DEX — безопасный предел по текущему ART heap и 128 МиБ на раздел. Память выделяется по потребности. Swap, zRAM, root, системные настройки и принудительный GC не изменяются. На macOS сохранены системная виртуальная память и адаптивные потоки. Встроенный запуск Apktool теперь вычисляет -Xmx по физической и приблизительно доступной (free + inactive) памяти. На машинах с 64/128 ГиБ допускаются 12/16 ГиБ JVM heap при достаточном запасе; при нехватке памяти лимит снижается. Это верхняя граница, не предварительное выделение и не гарантия отсутствия swap. Внешний пользовательский Apktool не затрагивается. Политика scripts/jvm-heap.sh проверяется перед упаковкой DMG. Не гарантируется прирост общей скорости: необходимы замеры на устройствах. Аппаратные инструкции используются только после доступной проверки; CI без соответствующего CPU проверяет переносимые реализации.

Универсальная сверка количества классов теперь сохраняет только 112 байт заголовка DEX при полном потоковом чтении и проверке CRC. Только разделы, прошедшие лимиты дополнительной GPU-инвентаризации, удерживаются целиком (до 32 МиБ); остальные не создают файлов mmap и не выделяют полный буфер. Сверка количества Smali и структурные проверки не изменены. Это сокращает запись на диск, но пока не отменяет декомпиляцию.

Для самостоятельного APK ВКонтакте, VK Видео и Яндекс Браузера, когда при анализе выбрана только «Приватность AndroidManifest», используется точный быстрый путь: полная CRC-проверка архива и прямой разбор бинарного манифеста тем же Engine. Java, Apktool и Smali не запускаются; остальные категории, модификация, split/APKS, универсальный режим и профили 2ГИС/MAX с дополнительным аудитом сохраняют полный путь. Наличие или отсутствие GPU-совпадений не используется для допуска этого сокращения.
