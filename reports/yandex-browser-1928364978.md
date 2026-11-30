# Яндекс Браузер 26.11.2.59 — статический аудит

- Package: com.yandex.browser; versionCode 1928364978; minSdk 28; targetSdk 37.
- SHA-256: 47bffca901ebd71e913e2a7d16ea261bf06e0a23a5a9e4c8c165a66b55d00537.
- 9 413 ZIP-записей, семь DEX, 70 338 class_def, 14 ARM64 .so, 81 запись разрешений.
- Манифест разобран как AXML; DEX: таблицы строк, типов, методов, class_data и выбранные тела инструкций. Это не полная декомпиляция, не трассировка исполнения и не тест модифицированного APK.

## Правила
22 точные DEX-цели: 12 диспетчеров AppMetrica W0; три внутренних настройки данных/рекламных ID/геолокации; пять входов аналитики AppMetrica Push и VK Push; два входа JNI spotter (опционально). Плюс существующая политика приватности манифеста. Не изменяются транспорт, TLS, Passport, проверки безопасности APK и Chromium. Не гарантируется отключение всех репортёров, автосбора или нативной аналитики.

## Остальные находки / дальнейшая проверка
- Push: AppMetricaPush, AppMetricaPushTracker, FcmDispatchingService, HmsDispatchingService, RuStorePushClientInitProvider, VK Push. SilentPushBroadcastReceiver (classes4.dex, onReceive, 135 code units). PassportPushRegistrationService и NotificationCodeCopyReceiver оставить для входа. Отдельно выяснить назначения silent push, регистрации и системных метрик; не удалять общие службы без проверки доставки и авторизации.
- Алиса: AliceRealmeWakeupService, StandaloneCloudInteractionService, StandaloneCloudInteractionSessionService, JniSpotterCapability.enable/start/disable/stop. Native daemon: libquarkenstein_daemons.so содержит voice_activation и appmetrica; libquarkenstein_spotter.so. Наличие кода не доказывает постоянную запись микрофона; проверить фон, включение и выключение, ручной голосовой поиск.
- Видимость приложений: 150 записей package и 33 intent в queries; QUERY_ALL_PACKAGES не обнаружено. Пять вызовов getInstalledPackages/getInstalledApplications: Lt2s;->q(), Limh;->b(), Ly5;->invoke(), DeviceIdRemoteDataSource.getDeviceId-IoAF18A, PackageExtenstionsKt.getPackagesWithDeviceId. Последние два в VK Push, могут участвовать в совместном идентификаторе и доставке. Не возвращать пустой список глобально: видимость приложений нужна в том числе выбору обработчика ссылок, проверке APK, интеграциям. Проследить назначения обфусцированных методов отдельно.
- VPN: 31 вызов hasTransport среди Java DEX, включая com.yandex.passport.internal.sloth.e, AppsFlyer AFi1kSDK/AFi1lSDK/AFi1nSDK, Chromium; hasTransport не обязательно VPN. Например AFi1kSDK.AFKeystoreWrapper() проверяет transport 4, AFi1lSDK.AFKeystoreWrapper() — transport 4. Passport содержит VpnChallengeActivity и VpnJsBridge (авторизация). Не подменять сетевое состояние или challenge. Изучить, куда передаются данные аналитики AppsFlyer.
- Геолокация: ACCESS_BACKGROUND_LOCATION, ACCESS_FINE_LOCATION, ACCESS_COARSE_LOCATION; разрешения браузера для сайтов не отключаются общим патчем. Проверить местоположение отдельно для SDK и сайтов.
- Реклама: AD_ID, ACCESS_ADSERVICES_AD_ID, ATTRIBUTION, CUSTOM_AUDIENCE; рекламные SDK и собственный нативный механизм рекламы требуют отдельного анализа.
- Прочие разрешения: RECORD_AUDIO, READ/WRITE_CONTACTS, READ/WRITE_CALENDAR, ACCESS_LOCAL_NETWORK, READ_PHONE_STATE, DETECT_SCREEN_CAPTURE, REQUEST_INSTALL_PACKAGES. Не считать разрешения доказательством сбора.
- Нативное ядро libyandexbrowser.so: 167 381 520 байт; строки hotword, vpn, installedapps, crashpad; libquarkenstein_daemons.so — appmetrica. По строкам нельзя доказать вызов или передачу. Требуется JNI/ELF call graph и динамическая проверка.

## Проверки перед релизом
Swift test; анализ исходного APK с каталогом; сборка и подпись; холодный запуск, навигация, скачивания, открытие внешних ссылок, авторизация, push, ручная и фоновая Алиса, разрешения сайта на микрофон/геолокацию; сравнение сетевого трафика. Не выпускать как полностью очищенный APK без этих проверок.
