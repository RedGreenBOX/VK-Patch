# Локальная сборка VK-Patch и собственный runner

GitHub-hosted CI был заблокирован сообщением о неудачной оплате или лимите расходов. Self-hosted runners не тарифицируются за минуты выполнения согласно [GitHub Docs](https://docs.github.com/en/actions/concepts/billing-and-usage). Это не отменяет задолженность, ограничения аккаунта или тарификацию облачного хранения. Если GitHub не назначает задачи даже собственному runner, используйте прямой запуск ниже.

## 1. Подготовка машины

Для Arch Linux рекомендуется отдельная VM Ubuntu 24.04 x86_64 (4–6 vCPU, 8–10 ГБ RAM для ядра, 10–12 ГБ для Android, от 80 ГБ диска). Не запускайте runner от root, на сервере с VPN-ключами или с доступом к Docker socket/секретам основного хоста. Используйте отдельного пользователя без sudo для сборки. Разрешайте исполнение только проверенного кода; перед подключением runner проверьте доступы к репозиторию и отключите запуск непроверенных веток/форков. Runner не является границей безопасности между задачами.

Под администратором VM установите системные зависимости:

```bash
sudo apt update
sudo apt install -y git curl ca-certificates python3 build-essential clang pkg-config zlib1g-dev libcurl4-openssl-dev libxml2-dev libsqlite3-dev libicu-dev libssl-dev libncurses-dev unzip openjdk-17-jdk
sudo adduser vkbuild
```

Перейдите в учётную запись vkbuild. Установите Swift по [официальной инструкции Ubuntu 24.04](https://www.swift.org/install/linux/ubuntu/24_04/), рекомендуемая версия для совместимости с текущей Android CI — 6.4.3. Убедитесь, что swift доступен и в неинтерактивной оболочке runner. Для прямого клонирования используйте отдельную авторизацию GitHub CLI/SSH с минимальными правами чтения; не помещайте токены в URL, файлы workflow или журнал.

## 2. Прямой запуск (не требует GitHub Actions)

В уже авторизованной оболочке пользователя vkbuild:

```bash
git clone --branch vk-62555-compatibility https://github.com/RedGreenBOX/VK-Patch.git
cd VK-Patch
git rev-parse HEAD
bash scripts/self-hosted-build.sh core
```

Скрипт запускает существующие проверки Python, полный swift test и экспорт каталога. Журнал, SHA коммита и JSON сохраняются в уникальном каталоге ~/vkpatch-results. Скрипт не публикует релизы и не загружает APK. Успех требует кода возврата 0 и сообщения SUCCESS.

Для проверки оригинального APK после успешной сборки (отдельно, с установленными инструментами APK, см. scripts/install-android-tools.sh и Tools.discover):

```bash
swift run --skip-build VKPatchAudit apk "/путь/к/оригинальному.apk" > vk62555-audit.json
```

Код 2 означает неполную совместимость. Не размещайте пользовательский APK в Git.

## 3. Регистрация runner (опционально)

1. Откройте https://github.com/RedGreenBOX/VK-Patch/settings/actions/runners/new и выберите Linux x64.
2. Выполните команды скачивания, проверки SHA-256 и регистрации, показанные GitHub, от пользователя vkbuild. В команде config.sh добавьте `--labels vkpatch-linux --name vkpatch-linux-01`. Одноразовый токен не отправляйте в чат и не сохраняйте в Git.
3. Проверьте запуск `./run.sh`; для постоянной службы администратор может использовать созданный runner скрипт `sudo ./svc.sh install vkbuild`, затем `sudo ./svc.sh start`. Проверьте PATH службы, Swift и Android SDK.
4. Создайте repository variable VKPATCH_SELF_HOSTED со значением true в Settings → Secrets and variables → Actions → Variables.
5. Для текущей тестовой ветки нужен новый push проверенного коммита после включения переменной. Ручной workflow_dispatch станет доступен после появления workflow в default branch. Не сливайте непроверенные изменения только ради ручного запуска: используйте прямой запуск на текущей ветке.

Workflow запускается только при push в main или vk-62555-compatibility либо при ручном запуске на этих ветках и только при включённой переменной. PR-события не используются. Это не защищает от участников, имеющих право изменять workflow на разрешённой ветке. Учитывайте права записи и изоляцию VM. Облачные workflow оставлены без изменений, локальная задача не использует облачный кеш или upload-artifact.

## 4. Android ARM64 (дополнительный режим)

Установите JDK 17, Gradle 8.13, Android command-line tools, примите необходимые SDK лицензии. Установите NDK r30, Swift 6.4.3 и совпадающий Android SDK, используя версии и проверяемую контрольную сумму из .github/workflows/android-dev.yml. Экспортируйте ANDROID_HOME и ANDROID_NDK_HOME, добавьте sdkmanager/gradle/swift/java в PATH.

```bash
bash scripts/self-hosted-build.sh android
```

Скрипт использует существующий scripts/build-android-native.sh, проверяет наличие ARM64 библиотек и целостность ZIP. Полученный APK — debug-сборка самого VK-Patch, не модифицированный APK ВКонтакте. APK и SHA256SUMS останутся в каталоге результата. Постоянная подпись и автоматическая публикация релиза в этом режиме сознательно выключены. Для macOS DMG нужен собственный macOS ARM64 runner с Xcode.

## Состояние

Workflow и скрипт подготовлены; подключение реального runner, полный Swift test и Android сборка требуют доступа к вашей машине. Облачный CI не разблокирован. Не считать VK 62555 полностью совместимым до полного аудита, пересборки и проверки на устройстве.
