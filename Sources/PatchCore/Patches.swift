import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

public enum Patch: String, CaseIterable, Codable, Sendable, Identifiable {
    case music, video, feed, vkRecommendations, vkSmartFeed, vkOldDesign, vkNewDesign, clips, banners, telemetry, tracking, vpnPrivacy, musicPopup, extendedTelemetry, vkStats, vpnPayload, manifestPrivacy, localMusicLimit, reporterTelemetry, contactStats, nativeDiagnostics, measurementTelemetry, vkEventTracking, sequenceTelemetry, measurementDispatch, vkTrackerDispatch, sakDatabasePrivacy, videoSportAds, videoBannerRequests, videoMyTracker, videoMyTrackerConfig, videoVKTracker, videoNetworkAds, videoAdStats, videoUsageStats, gisAppsFlyer, gisMyTracker, gisClickstream, gisAdvertisingID, gisTracer, gisAIAnalytics, gisHuaweiAnalytics, gisAnalyticsMaster, gisAssistant, gisCrashlytics, gisNativeCrashlytics, gisClickstreamInit, gisDeviceStats, vkMarusia, vkStories, vkPopups, vkClips, installedApps, deviceData, maxTrackerStartup, maxTracer, maxOneLog, maxTrackerConfig, maxDailyAnalytics, maxTrackerLocation, maxTracerStorage, maxOneLogScheduling, maxProfilerUpload, yandexMetrica, yandexMetricaOptOut, yandexPushAnalytics, yandexAliceWakeup, yandexAliceSilentPush, yandexAppsFlyerEvents, yandexMetricaContext, yandexMetricaWebView, yandexAppsFlyerPrivacy, yandexAdsConsent, yandexTabletBanner, yandexAdsLocation, yandexTabletAdStats, yandexAliceAds, yandexFeedBulkAds, yandexTouchPrivacy, yandexExplicitIdentifiers, yandexAliceSystemAssistant, yandexCrashlyticsAutoEnable, yandexEnterpriseStats, yandexCrashLogcat, yandexNativeVoiceTelemetry, yandexNetworkDiagnostics
    case videoIndependentInstall, videoDownload
    public var id: String { rawValue }
    public var title: String { switch self {
    case .music: return "Реклама в музыке"
    case .video: return "Реклама в видео"
    case .feed: return "Рекламные посты в ленте"
    case .vkRecommendations: return "Рекомендации и рекомендуемые посты"
    case .vkSmartFeed: return "Умная лента"
    case .vkOldDesign: return "Старый дизайн (Milkshake)"
    case .vkNewDesign: return "Новый дизайн (Lego)"
    case .clips: return "Реклама в клипах"
    case .banners: return "Баннеры и рекламные SDK"
    case .telemetry: return "Телеметрия и диагностика SDK"
    case .tracking: return "Рекламное отслеживание SDK"
    case .vpnPrivacy: return "Признак VPN в статистике"
    case .musicPopup: return "Окно подписки при фоновом прослушивании"
    case .extendedTelemetry: return "Дополнительная диагностика SDK"
    case .vkStats: return "Внутренняя статистика запуска и звонков"
    case .vpnPayload: return "VPN в полях статистических событий"
    case .manifestPrivacy: return "Приватность AndroidManifest"
    case .localMusicLimit: return "Локальное ограничение фоновой музыки"
    case .reporterTelemetry: return "Внутренние отчётчики AppMetrica"
    case .contactStats: return "Статистика интерфейса синхронизации контактов"
    case .nativeDiagnostics: return "Нативная диагностика WebRTC"
    case .measurementTelemetry: return "События Google Measurement"
    case .vkEventTracking: return "Внутренние события VkMainTracker"
    case .sequenceTelemetry: return "Очередь и отправка аналитики SBA"
    case .measurementDispatch: return "Внутренняя отправка событий Google Measurement"
    case .vkTrackerDispatch: return "Финальная рассылка событий VkMainTracker"
    case .sakDatabasePrivacy: return "Очередь статистики SAK и statEvents"
    case .videoSportAds: return "VK Видео: реклама спортивных трансляций"
    case .videoBannerRequests: return "VK Видео: рекламные баннеры"
    case .videoMyTracker: return "MyTracker: события и отправка"
    case .videoMyTrackerConfig: return "VK Видео: автоматический сбор MyTracker"
    case .videoVKTracker: return "VK Видео: внутренние трекеры событий"
    case .videoNetworkAds: return "VK Видео: сетевой запрос рекламы"
    case .videoAdStats: return "VK Видео: статистика рекламы"
    case .videoUsageStats: return "VK Видео: время использования и статистика клипов"
    case .videoIndependentInstall: return "VK Видео: установка рядом с ВКонтакте"
    case .videoDownload: return "VK Видео: кнопка «Скачать MP4»"
    case .maxTrackerStartup: return "MAX: запуск MyTracker"
    case .maxTracer: return "MAX: диагностика Tracer"
    case .maxOneLog: return "MAX: новые события OneLog"
    case .maxTrackerConfig: return "MAX: автоматический сбор MyTracker"
    case .maxDailyAnalytics: return "MAX: ежедневный отчёт о разрешениях"
    case .maxTrackerLocation: return "MAX: геолокация MyTracker"
    case .maxTracerStorage: return "MAX: диагностика памяти и диска Tracer"
    case .maxOneLogScheduling: return "MAX: фоновая отправка OneLog"
    case .maxProfilerUpload: return "MAX: отправка профилей Tracer"
    case .yandexNetworkDiagnostics: return "Яндекс: приватность сетевой диагностики"
    case .yandexNativeVoiceTelemetry: return "Яндекс: события нативного голосового движка"
    case .yandexCrashLogcat: return "Яндекс: журналы logcat в аварийных отчётах"
    case .yandexEnterpriseStats: return "Яндекс: статистика проверки корпоративного профиля"
    case .yandexMetrica: return "Яндекс: события AppMetrica"
    case .yandexMetricaOptOut: return "Яндекс: передача данных, рекламные ID и геолокация AppMetrica"
    case .yandexPushAnalytics: return "Яндекс: аналитика push-уведомлений"
    case .yandexAliceWakeup: return "Яндекс: голосовая активация Алисы"
    case .yandexAliceSilentPush: return "Яндекс: тихие push напоминаний Алисы"
    case .yandexAppsFlyerEvents: return "Яндекс: события и сеансы AppsFlyer"
    case .yandexMetricaContext: return "Яндекс: дополнительные данные AppMetrica"
    case .yandexMetricaWebView: return "Яндекс: аналитические JavaScript-интерфейсы"
    case .yandexAppsFlyerPrivacy: return "Яндекс: приватные настройки AppsFlyer"
    case .yandexAdsConsent: return "Яндекс: отказ от согласия в рекламном SDK"
    case .yandexTabletBanner: return "Яндекс: баннер на новой вкладке планшета"
    case .yandexAdsLocation: return "Яндекс: геолокация рекламного SDK"
    case .yandexTabletAdStats: return "Яндекс: статистика видимости баннера"
    case .yandexFeedBulkAds: return "Яндекс: пакетная реклама главной страницы"
    case .yandexAliceAds: return "Яндекс: реклама в интерфейсе Алисы"
    case .yandexTouchPrivacy: return "Яндекс: параметры касаний AppsFlyer"
    case .yandexExplicitIdentifiers: return "Яндекс: идентификаторы и email AppsFlyer"
    case .yandexAliceSystemAssistant: return "Яндекс: интеграция Алисы с системным помощником Android"
    case .yandexCrashlyticsAutoEnable: return "Яндекс: автоматическое включение Crashlytics"
    case .gisAppsFlyer: return "2ГИС: AppsFlyer"
    case .gisMyTracker: return "2ГИС: MyTracker"
    case .gisClickstream: return "2ГИС: Clickstream"
    case .gisAdvertisingID: return "2ГИС: рекламный идентификатор"
    case .gisTracer: return "2ГИС: диагностика Tracer"
    case .gisAIAnalytics: return "2ГИС: аналитика ИИ-ассистента"
    case .gisHuaweiAnalytics: return "2ГИС: Huawei Analytics"
    case .gisAnalyticsMaster: return "2ГИС: общий переключатель аналитики"
    case .gisAssistant: return "2ГИС: отключение ИИ-ассистента"
    case .gisCrashlytics: return "2ГИС: сбор Crashlytics"
    case .gisNativeCrashlytics: return "2ГИС: нативная диагностика Crashlytics"
    case .gisClickstreamInit: return "2ГИС: запуск Clickstream и идентификаторы"
    case .gisDeviceStats: return "2ГИС: характеристики устройства в аналитике"
    case .vkMarusia: return "Маруся"
    case .vkStories: return "Истории"
    case .vkPopups: return "Рекламные всплывающие окна"
    case .vkClips: return "Раздел «Клипы»"
    case .installedApps: return "Список установленных приложений"
    case .deviceData: return "Идентификаторы и модель устройства в аналитике"
    } }
    public var detail: String { switch self {
    case .music: return "Флаги и списки конфигурации аудиорекламы"
    case .video: return "Флаги и списки рекламных пауз видео"
    case .feed: return "Фильтрация рекламных DTO в списке публикаций"
    case .vkRecommendations: return "Фильтрует явно выделенные типы рекомендаций в ответе новостной ленты, не удаляя обычные записи. Требует совпадения структуры APK."
    case .vkSmartFeed: return "Для подтверждённых версий принудительно выбирает порядок recent в локальной настройке и параметрах запросов ленты. Серверное поведение требует проверки."
    case .vkOldDesign: return "Принудительно выбирает глобальное старое оформление Milkshake и отключает конфигурацию Lego. Не удаляет общие ресурсы."
    case .vkNewDesign: return "Принудительно включает глобальный редизайн Lego для всех поддерживаемых экранов. Не удаляет общие ресурсы."
    case .clips: return "Фильтрация рекламных DTO в рекомендованных клипах"
    case .banners: return "Известные загрузчики SDK, включая myTarget, и рекламные View"
    case .telemetry: return "Известные точки отчётности AppMetrica и Crashlytics"
    case .tracking: return "Отключение передачи данных, рекламных идентификаторов и геолокации AppMetrica"
    case .vpnPrivacy: return "Убирает признак VPN из известных геттеров статистики, не меняет маршрутизацию"
    case .musicPopup: return "Убирает локальный флаг окна подписки, не меняет лимит воспроизведения"
    case .extendedTelemetry: return "Дополнительные события AppMetrica, Crashlytics и Firebase Analytics"
    case .vkStats: return "Отключает известный диагностический отчёт запуска и отчёты звонков"
    case .vpnPayload: return "Убирает признак VPN из четырёх известных статистических DTO"
    case .manifestPrivacy: return "Отключает сбор Firebase при старте и убирает разрешения для рекламных ID и полной видимости пакетов"
    case .localMusicLimit: return "Использует существующую ветку выключенного audio_background_limit; экспериментально"
    case .reporterTelemetry: return "События, ошибки, отчёты модулей и WebView через внутренние реализации SDK"
    case .contactStats: return "Три точки создания статистических событий синхронизации контактов, без изменения самой синхронизации"
    case .nativeDiagnostics: return "Блокирует Java-входы запуска Metrics и Breakpad; не изменяет библиотеки звонков"
    case .measurementTelemetry: return "Блокирует три известных входа событий и рекламных показов AppMeasurement"
    case .vkEventTracking: return "Блокирует вход явного объекта Event в VkMainTracker; не меняет регистрацию трекеров"
    case .sequenceTelemetry: return "Не сохраняет новые пакеты SBA; накопленные события исключаются локально без HTTP. Экспериментально."
    case .measurementDispatch: return "Блокирует передачу событий и рекламных показов в интерфейс Measurement; сохраняет очистку и инициализацию"
    case .vkTrackerDispatch: return "Блокирует рассылку объектов Event зарегистрированным трекерам; не отключает общую очередь"
    case .sakDatabasePrivacy: return "Не записывает события в шесть известных таблиц аналитики и возвращает пустой набор при чтении; регистрация и транспорт не изменяются"
    case .videoSportAds: return "Очищает список рекламных наложений спортивных трансляций"
    case .videoBannerRequests: return "Вместо рекламного запроса вызывает штатную очистку состояния нижнего баннера"
    case .videoMyTracker: return "Отключает подтверждённые входы событий и принудительной отправки MyTracker: 18 в VK Видео, 3 в MAX."
    case .videoMyTrackerConfig: return "Отключает пять внутренних флагов автосбора; инициализация SDK сохраняется"
    case .videoVKTracker: return "Блокирует два входа VkMainTracker и отправку событий MailMyTracker"
    case .videoNetworkAds: return "Возвращает штатный пустой рекламный ответ без HTTP-запроса"
    case .videoAdStats: return "Отключает video.trackAdEvent и отдельную статистику нижнего баннера"
    case .videoUsageStats: return "Отключает пять счётчиков времени MyTracker и статистику интерфейса выбора интересов клипов"
    case .maxTrackerStartup: return "Экспериментально: не запускает MyTracker. Идентификаторы, ссылки и авторизация не подменяются. Может повлиять на интеграции."
    case .maxTracer: return "Убирает две точные записи запуска crash/performance диагностики Tracer; не удаляет общий Tracer, Firebase или push."
    case .maxOneLog: return "Экспериментально: отключает три проверенные точки записи новых событий OneLog. Сохраняет выгрузку старой очереди, инициализацию и общий транспорт."
    case .maxTrackerConfig: return "Выключает пять флагов автосбора в конструкторе и сеттерах SDK. Не подменяет идентификаторы и не отключает инициализацию."
    case .maxDailyAnalytics: return "Исключает одну подтверждённую отправку permission_status из DailyAnalyticsWorker. Системные разрешения, планировщик и результат Worker сохраняются."
    case .maxTrackerLocation: return "Сохраняет режим NONE в публичном сеттере MyTracker; не изменяет геолокацию мессенджера, разрешения Android или идентификаторы."
    case .maxTracerStorage: return "Убирает две точные записи запуска диагностики heap dump и использования диска Tracer; сохраняет общий Tracer, журнал, Firebase и OneLog."
    case .maxOneLogScheduling: return "Экспериментально: исключает одну постановку задания UploadService OneLog. Не отменяет уже запущенные задачи и не очищает очередь. Рекомендуется вместе с отключением новых событий OneLog."
    case .maxProfilerUpload: return "Экспериментально: пропускает подготовку и отправку профиля в одном SampleUploadWorker. Используется существующая ветка без результата; сбор профилей и локальные файлы могут сохраняться."
    case .yandexNetworkDiagnostics: return "Экспериментально: скрывает подробности возможностей сети (validated, internet, wifi, vpn, cellular) в двух диагностических сообщениях. Вместо них выводится явная отметка capabilities omitted. Не подменяет VPN, не изменяет маршрутизацию, системные сетевые API и проверки Passport. Остальные параметры диагностики остаются. Только явный выбор."
    case .yandexNativeVoiceTelemetry: return "Экспериментально: исключает два проверенных Java-входа телеметрии IOSDK — JNI-мост sendEvent и отдельный отправитель alice telemetry. Сохраняет регистрацию JNI, запуск движка, обработку звука и голосовые команды. Не отключает независимые нативные отправители и не гарантирует прекращения всех отчётов."
    case .yandexCrashLogcat: return "Экспериментально: вместо чтения logcat передаёт пустой список в штатный обработчик вложения аварийного отчёта. Не отключает Crashpad, нативные дампы, обработку сбоев или ранее сохранённые отчёты."
    case .yandexEnterpriseStats: return "Экспериментально: исключает запись двух гистограмм Chromium EnterpriseCheck — длительности проверки управляемого профиля и количества системных вызовов. Проверка корпоративных политик, чтение состояния устройства и результаты проверки сохраняются. Не блокирует все проверки приложений и не подменяет VPN."
    case .yandexMetrica: return "Блокирует 12 проверенных внутренних диспетчеров событий, ошибок и профилей AppMetrica два прямых отправителя состояния голосового помощника и пять отдельных диспетчеров рекламного дохода. Не отключает весь SDK или его идентификаторы."
    case .yandexMetricaOptOut: return "Выключает три внутренних настройки AppMetrica при вызове и задаёт приватные начальные значения в четырёх конструкторах AppMetricaConfig и ReporterConfig. Другие пути сбора требуют проверки."
    case .yandexPushAnalytics: return "Отключает 11 входов аналитики AppMetrica Push и VK Push, а также отдельный запуск отправки нефатальных ошибок VK Push; регистрация, доставка, Passport и обработка уведомлений сохраняются. Возможны изменения подтверждений доставки."
    case .yandexCrashlyticsAutoEnable: return "Блокирует два вызова, которыми браузер принудительно включает сбор Crashlytics. Сохраняет инициализацию Firebase. Рекомендуется вместе с приватностью манифеста; ранее сохранённое согласие, отчёты и нативный Crashpad не удаляются."
    case .yandexAliceSystemAssistant: return "Экспериментально: удаляет из манифеста три точные службы системного помощника и Realme hotword. Отключает выбор браузера как системного ассистента и может нарушить внешние способы запуска Алисы. Не отзывает разрешение микрофона и не гарантирует прекращения фоновой записи. Только явный выбор."
    case .yandexAliceWakeup: return "Экспериментально: блокирует четыре входа запуска голосовой активации (обычный JNI и Quark), сохраняя освобождение нативных указателей. Не гарантирует отключение всех нативных путей и не удаляет весь ассистент."
    case .yandexAliceSilentPush: return "Экспериментально: отключает обработчик silent push синхронизации напоминаний Алисы. Обновление конфигурации браузера, Passport и доставка обычных push сохраняются."
    case .yandexAppsFlyerEvents: return "Экспериментально: отключает отчёты сеансов и вход событий без callback. Не изменяет сетевые возможности, атрибуцию с callback или проверки авторизации."
    case .yandexMetricaContext: return "Блокирует девять внутренних диспетчеров: параметры окружения, ID профиля, геолокацию, явные отчёты открытия ссылок, внешнюю атрибуцию и принудительную отправку буфера. Не изменяет запуск приложения, получение идентификаторов или сетевые API."
    case .yandexMetricaWebView: return "Экспериментально: отключает регистрацию двух JavaScript-интерфейсов AppMetrica в Android WebView; не меняет JavaScript, Chromium, Passport или загрузку страниц. Возможны изменения в аналитических интеграциях сайтов."
    case .yandexAppsFlyerPrivacy: return "Экспериментально: задаёт отказ от сбора Android ID, сетевой аналитики и рекламных ID, включает штатную анонимизацию в настройках SDK. Дополнительно отключает три проверенных сборщика рекламных ID (OAID, Amazon, GAID) и отдельный сбор сетевых параметров для аналитики. Использует штатный отказ от сбора IMEI/Android ID/OAID в карте события и исключает MCC/MNC, время последней загрузки, сведения о диске, заряд аккумулятора и пять характеристик Build. Версия Android SDK сохраняется. Не подменяет VPN, адреса, идентификаторы или сетевое состояние. Не гарантирует прекращение всех отчётов."
    case .yandexAdsConsent: return "Экспериментально: задаёт отказ от согласия в конструкторе и сеттере Yandex Mobile Ads. Рекламный транспорт и callback загрузки сохраняются; это не блокировщик всей рекламы."
    case .yandexTabletBanner: return "Экспериментально: вместо запуска и обновления рекламного баннера NtpTabletAdBanner вызывает штатное скрытие его представлений. Не блокирует загрузчик рекламы глобально, не меняет страницы сайтов."
    case .yandexAdsLocation: return "Принудительно выключает сбор местоположения через YandexAds.setLocationTracking, сохраняя блокировки и исходную логику. Не меняет разрешения геолокации сайтов."
    case .yandexTabletAdStats: return "Исключает две отправки статистики баннера новой вкладки: показ и длительность видимости. Сохраняет расчёт состояния, очистку таймеров и остальные вызовы."
    case .yandexAliceAds: return "Экспериментально: направляет два выделенных рекламных контроллера Алисы в их штатную ветку без рекламного ID. Не меняет общие загрузчики, callback, авторизацию или страницы сайтов. В диалоге может сохраниться место рекламной карточки."
    case .yandexExplicitIdentifiers: return "Экспериментально: очищает явно передаваемые Android ID, IMEI, OAID, customer ID и email только в конфигурации AppsFlyer. Не изменяет системные идентификаторы и Passport. Автоматический сбор и атрибуция требуют отдельной проверки."
    case .yandexTouchPrivacy: return "Удаляет af_touch_obj и tch_data из локальной копии параметров события AppsFlyer до разбора MotionEvent. Сохраняет callback и остальные параметры; не отключает всю телеметрию устройства."
    case .yandexFeedBulkAds: return "Экспериментально: не запускает coroutine загрузки группы объявлений ленты главной страницы, возвращает локальный пустой список в штатную обработку отсутствия объявлений. Общий рекламный SDK не меняется. Возможны повторные попытки загрузки и пустые рекламные места."
    case .gisAppsFlyer: return "Использует штатную ветку отключения атрибуции, блокирует получение UID и явную отправку событий."
    case .gisMyTracker: return "Не запускает провайдер статистики, блокирует отправку событий и установку пользовательских свойств."
    case .gisClickstream: return "Отключает постановку обычных и технических событий в очередь Clickstream. Не меняет транспорт карт."
    case .gisAdvertisingID: return "Возвращает штатное отсутствие GAID/OAID из обёрток GMS/HMS."
    case .gisTracer: return "Включает штатный флаг отключения Tracer; нативные библиотеки не удаляются."
    case .gisAIAnalytics: return "Отключает передачу аналитических событий ИИ-ассистента в нативный обработчик; не удаляет сам ассистент."
    case .gisHuaweiAnalytics: return "Блокирует десять входов событий и отправки статистики Huawei HMS; не отключает HMS Core и карты."
    case .gisAnalyticsMaster: return "Использует существующий отказ AnalyticsTracker при выключенной аналитике. Не меняет глобальные параметры V4options."
    case .gisAssistant: return "Блокирует инициализацию и запуск ИИ-ассистента через AgentBridge, отключает фоновый голосовой сервис. Старый Салют дополнительно управляется нативным патчем."
    case .gisCrashlytics: return "Запрещает повторное включение автосбора Crashlytics через API и передачу пользовательских ключей. Для отключения автосбора при старте также выберите приватность манифеста."
    case .gisNativeCrashlytics: return "Экспериментально: блокирует создание нативной сессии диагностики NDK, не удаляя библиотеки и не меняя обработчики карт."
    case .gisClickstreamInit: return "Экспериментально: использует штатный отказ запуска Clickstream и блокирует обновление идентификаторов в этом провайдере."
    case .gisDeviceStats: return "Не собирает характеристики дисков, ОЗУ и экрана для MyTracker и Tracer через AnalyticsTracker."
    case .vkMarusia: return "Убирает ответы виджетов и подсказок Маруси и отключает её выделенные Android-компоненты."
    case .vkStories: return "Возвращает пустой список историй из основного ответа ленты историй."
    case .vkPopups: return "Блокирует два промо-окна, предлагающих открыть отдельное приложение VK Видео."
    case .vkClips: return "Очищает ленты и рекомендации клипов, отключает выделенные экраны редактирования и убирает серверную вкладку во ВКонтакте."
    case .videoIndependentInstall: return "При совпадении структуры манифеста устраняет конфликты объявлений разрешений и закрывает связанные компоненты для внешних приложений. Общий вход и обмен данными через эти компоненты будут недоступны."
    case .videoDownload: return "На совместимом экране добавляет кнопку над карточкой видео и выбор доступного качества. Использует штатные разрешения ролика на скачивание файла и системный менеджер загрузок."
    case .installedApps: return "Возвращает пустой список при массовом запросе пакетов. Адресные проверки видны в отчёте. Может повлиять на обмен данными между приложениями."
    case .deviceData: return "Убирает Android ID, идентификаторы SIM и телефона, MAC и свойства модели из известных SDK сбора данных. Другие обращения видны в отчёте."
    } }
}
public struct Hit: Codable, Sendable, Equatable {
    public let patch: Patch
    public let file: String
    public let target: String
    public let ruleID: String?
    /// A named target rejected by its structural predicate, never an applied hit.
    public let rejectedRuleID: String?
    public init(patch: Patch, file: String, target: String, ruleID: String? = nil, rejectedRuleID: String? = nil) {
        self.patch = patch; self.file = file; self.target = target; self.ruleID = ruleID; self.rejectedRuleID = rejectedRuleID
    }
}
public struct Report: Codable, Sendable {
    public let package: String
    public let analysisOnly: Bool
    public let selected: [Patch]
    public let hits: [Hit]
    public let scannedFiles: Int
    public let skippedFiles: Int
    public let versionName: String?
    public let versionCode: String?
    public let candidates: [Hit]
    public let compatibility: [Compatibility]
    public let strict: Bool
    /// Independent, structurally matched VK/VK Video rules may be applied without full catalog coverage.
    public internal(set) var partialRuleMode: Bool? = nil
    /// Categories actually written into the decoded workspace. Nil in an
    /// analysis-only or rejected operation; not proof of an Android install.
    public internal(set) var appliedPatches: [Patch]? = nil
    public internal(set) var gisNativeOptions: GISNativeOptions? = nil
    public internal(set) var gisNativeAudit: GISNativeAudit? = nil
    public internal(set) var gisNativeVerification: GISNativeVerification? = nil
    public internal(set) var gisMusicInventory: GISMusicInventory? = nil
    public internal(set) var gisMusicGraph: GISMusicGraph? = nil
    public internal(set) var gisMusicBinaryAudit: GISMusicBinaryAudit? = nil
    public internal(set) var gisResourceAudit: GISResourceAudit? = nil
    public internal(set) var gisResourceReferences: GISResourceReferenceAudit? = nil
    public internal(set) var gisMusicCleanup: GISMusicCleanupResult? = nil
    public internal(set) var gisMusicIsolation: GISMusicIsolationResult? = nil
    public internal(set) var gisMusicPruning: GISMusicPruningResult? = nil
    public internal(set) var arm64Only: Bool? = nil
    public internal(set) var universalAds: UniversalAdReport? = nil
    public internal(set) var gpuDEXAudit: GPUDEXAudit? = nil
    public internal(set) var binaryDEXAudit: BinaryDEXAudit? = nil
    public internal(set) var binaryRuleAudit: BinaryRuleAudit? = nil
    public internal(set) var maxPrivacyAudit: MAXPrivacyAudit? = nil
    public internal(set) var maxMethodAudit: MAXMethodAudit? = nil
    public internal(set) var maxDEXVerification: MAXDEXVerificationResult? = nil
    public internal(set) var maxManifestVerification: MAXManifestVerificationResult? = nil
    public internal(set) var sourceSigning: APKSigningAudit? = nil
    public internal(set) var resultSigning: APKSigningAudit? = nil
    public var canApply: Bool {
        if let universalAds { return universalAds.canApply }
        guard !selected.isEmpty, !hits.isEmpty, !VKDesignProfile.conflicts(Set(selected)) else { return false }
        if !strict { return !CompatibilityCatalog.requiresStrictModification(Set(selected)) }
        return skippedFiles == 0 &&
            compatibility.count == selected.count &&
            Set(compatibility.map(\.patch)) == Set(selected) &&
            compatibility.allSatisfy { $0.ready } &&
            hits.count == compatibility.reduce(0) { $0 + $1.expected } &&
            Set(hits.map { $0.file + "\u{0}" + $0.target }).count == hits.count
    }
    public var missing: [Patch] { selected.filter { p in !hits.contains { $0.patch == p } } }
    private func validatesSubset(_ subset: Set<Patch>) -> Bool {
        guard strict, !subset.isEmpty, subset.isSubset(of: Set(selected)), skippedFiles == 0 else { return false }
        let items = compatibility.filter { subset.contains($0.patch) }
        let matches = hits.filter { subset.contains($0.patch) }
        let projected = Report(package: package, analysisOnly: analysisOnly,
            selected: selected.filter { subset.contains($0) }, hits: matches,
            scannedFiles: scannedFiles, skippedFiles: skippedFiles,
            versionName: versionName, versionCode: versionCode,
            candidates: candidates.filter { subset.contains($0.patch) },
            compatibility: items, strict: true)
        return projected.canApply
    }
    public var compatiblePatches: [Patch] {
        let ready = Set(compatibility.filter(\.ready).map(\.patch))
        return validatesSubset(ready) ? selected.filter { ready.contains($0) } : []
    }
    // Coordinated UI and startup changes retain all-or-nothing coverage.
    // Unknown or ambiguous matches never become writes.
    private static let independentPartialPatches: Set<Patch> = [
        .music, .video, .feed, .clips, .banners, .telemetry, .tracking,
        .extendedTelemetry, .reporterTelemetry, .nativeDiagnostics, .measurementTelemetry,
        .videoSportAds, .videoBannerRequests, .videoMyTracker, .videoMyTrackerConfig,
        .videoVKTracker, .videoNetworkAds, .videoAdStats, .videoUsageStats,
        .installedApps, .deviceData
    ]
    public var applicablePatches: [Patch] {
        guard partialRuleMode == true else { return compatiblePatches }
        guard strict, skippedFiles == 0,
              [ApplicationProfile.vk.rawValue, ApplicationProfile.video.rawValue].contains(package),
              !VKDesignProfile.conflicts(Set(selected)) else { return [] }
        let grouped = Dictionary(grouping:hits, by:\.patch)
        let approved = Set(compatibility.compactMap { item -> Patch? in
            let matches = grouped[item.patch] ?? []
            guard !matches.isEmpty, item.ambiguousRules.isEmpty, item.unexpectedRules.isEmpty,
                  item.matched == matches.count,
                  matches.allSatisfy({ $0.ruleID != nil && $0.rejectedRuleID == nil }),
                  Set(matches.compactMap(\.ruleID)).count == matches.count else { return nil }
            return item.ready || Self.independentPartialPatches.contains(item.patch) ? item.patch : nil
        })
        let relevant = hits.filter { approved.contains($0.patch) }
        guard Set(relevant.map { $0.file + "\u{0}" + $0.target }).count == relevant.count else { return [] }
        return selected.filter { approved.contains($0) }
    }
    public var excludedPatches: [Patch] {
        guard let appliedPatches else { return [] }
        return selected.filter { !appliedPatches.contains($0) }
    }
    public var canPublish: Bool {
        if let universalAds {
            let selected = (universalAds.modifications ?? []).filter(\.selected)
            return !analysisOnly && universalAds.canApply &&
                universalAds.changedCalls == universalAds.patchableCalls &&
                selected.allSatisfy { $0.available > 0 && $0.changed == $0.available } &&
                (!selected.contains { $0.category == .sdkStartupCollection } ||
                    (universalAds.startup?.changed ?? 0) > 0) &&
                (!selected.contains { $0.category == .sdkEmptyMarkers } ||
                    (universalAds.markerPruning?.removed.count ?? 0) == (universalAds.markerPruning?.available ?? -1))
        }
        guard !analysisOnly, let appliedPatches, !appliedPatches.isEmpty,
              Set(appliedPatches).count == appliedPatches.count else { return false }
        if partialRuleMode == true { return Set(appliedPatches) == Set(applicablePatches) }
        return validatesSubset(Set(appliedPatches))
    }
    public var matchedRules: Int { compatibility.reduce(0) { $0 + $1.matched } }
    public var expectedRules: Int { compatibility.reduce(0) { $0 + $1.expected } }
    public var analysisSummary: String {
        if let binaryDEXAudit { return "DEX: \(binaryDEXAudit.partitions.reduce(0) { $0 + $1.decodedBodies }) тел · " + (binaryDEXAudit.complete ? "декодировано" : "частичное покрытие") }
        if let universalAds {
            return "Точные вызовы: \(universalAds.patchableCalls) · отключено \(universalAds.changedCalls) · параметры автосбора: \(universalAds.startup?.changed ?? 0)/\(universalAds.startup?.available ?? 0) · признаки приватности: \(universalAds.privacy?.total ?? 0)"
        }
        return "Правил: \(matchedRules)/\(expectedRules) · Категорий к применению: \(applicablePatches.count)/\(selected.count)"
    }
    public var signingLines: [String] {
        var lines: [String] = []
        if let sourceSigning { lines += ["Исходный APK:"] + sourceSigning.lines }
        if let resultSigning {
            lines += ["Итоговый APK:"] + resultSigning.lines
            if let same = sourceSigning?.sameCurrentSigners(as: resultSigning) {
                lines.append(same ? "Текущие сертификаты совпадают." : "Текущие сертификаты различаются. Обновление установленного оригинала с другой подписью невозможно без совместимой истории ключей.")
            } else { lines.append("Сравнение сертификатов не подтверждено.") }
        }
        if !lines.isEmpty { lines.append("Не проверяет вход, ротацию ключей и политику обновления Android.") }
        return lines
    }
    public var diagnosticLines: [String] {
        if let binaryDEXAudit { return binaryDEXAudit.lines }
        if let universalAds { return [analysisSummary] + universalAds.lines + signingLines + (maxPrivacyAudit?.lines ?? []) + (gpuDEXAudit?.lines ?? []) }
        var lines = [analysisSummary,
                     "Проверено файлов: \(scannedFiles) · Пропущено: \(skippedFiles) · Кандидатов: \(candidates.count)"]
        for item in compatibility {
            lines.append("\(item.patch.title): \(item.matched)/\(item.expected) · \(item.status)")
            lines += item.missingRules.map { "  Не найдено или не прошло проверку: " + $0 }
            lines += item.ambiguousRules.map { "  Неоднозначное правило: " + $0 }
            lines += item.unexpectedRules.map { "  Неожиданное правило: " + $0 }
            let rejected = candidates.filter { $0.patch == item.patch && $0.rejectedRuleID != nil }
            let heuristic = item.candidateCount - rejected.count
            if heuristic > 0 { lines.append("  Эвристических кандидатов (не применяются): \(heuristic)") }
            for candidate in rejected.prefix(50) {
                lines.append("  Точная цель отклонена: " + candidate.target + " · " + candidate.file)
            }
            if rejected.count > 50 { lines.append("  Остальные отклонения: \(rejected.count - 50) (полный список в отчёте)") }
        }
        if skippedFiles > 0 { lines.append("Запись запрещена: часть файлов не удалось безопасно проверить.") }
        if let appliedPatches {
            lines.append("Применено категорий: \(appliedPatches.count)/\(selected.count)")
            lines += excludedPatches.map { "  Исключено: " + $0.title }
            if partialRuleMode == true {
                lines += compatibility.filter { appliedPatches.contains($0.patch) && !$0.ready }.map {
                    "  Частично применено: \($0.patch.title) · \($0.matched)/\($0.expected)"
                }
            }
        } else if !analysisOnly {
            lines.append("Патчи не записаны.")
        }
        lines += signingLines
        if let binaryRuleAudit { lines += binaryRuleAudit.lines }
        if let gpuDEXAudit { lines += gpuDEXAudit.lines }
        if let maxPrivacyAudit { lines += maxPrivacyAudit.lines }
        if let maxMethodAudit { lines += maxMethodAudit.lines }
        if let maxDEXVerification { lines += maxDEXVerification.lines }
        if let maxManifestVerification { lines += maxManifestVerification.lines }
        if let gisNativeAudit { lines += gisNativeAudit.lines }
        if let gisMusicInventory { lines += gisMusicInventory.lines }
        if let gisMusicBinaryAudit { lines += gisMusicBinaryAudit.lines }
        if let gisResourceAudit { lines += gisResourceAudit.lines }
        if let gisResourceReferences { lines += gisResourceReferences.lines }
        if let members = gisMusicPruning?.memberAudit { lines += members.lines }
        if let removal = gisMusicPruning?.memberRemoval { lines += removal.lines }
        if let gisMusicGraph { lines += gisMusicGraph.lines }
        return lines
    }
}
public struct PatchError: LocalizedError, Sendable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}
public enum Engine {
    // Exact names, not substring matching. VK-specific flags are unverified candidates.
    static let flags: [Patch: Set<String>] = [
        .music: ["isAudioAdsEnabled", "isAudioAdEnabled", "isMusicAdsEnabled", "isMusicAdEnabled", "shouldShowAudioAds", "shouldShowMusicAds"],
        .video: ["isVideoAdsEnabled", "isVideoAdEnabled", "shouldShowVideoAds", "isPrerollEnabled", "isPrerollAdEnabled", "isMidrollAdEnabled"],
        .feed: ["isFeedAdsEnabled", "isFeedAdEnabled", "shouldShowFeedAds", "isNewsfeedAdsEnabled"],
        .banners: ["isBannerAdsEnabled", "shouldShowBannerAds"],
        .vkMarusia: ["isMarusiaEnabled", "isMarusyaEnabled", "isMarusiaVoiceAssistantEnabled"],
        .vkStories: ["isStoriesEnabled", "shouldShowStories", "isStoriesFeedEnabled", "shouldShowStoriesFeed"],
        .vkPopups: ["isAdPopupEnabled", "isAdsPopupEnabled", "isPromoPopupEnabled", "shouldShowPromoPopup"],
        .vkClips: ["isClipsEnabled", "shouldShowClips", "isClipsTabEnabled", "shouldShowClipsTab", "isShortVideoTabEnabled"]
    ]
    static let sdk: Set<String> = [
        "Lcom/google/android/gms/ads/BaseAdView;->loadAd(Lcom/google/android/gms/ads/AdRequest;)V",
        "Lcom/google/android/gms/ads/AdView;->loadAd(Lcom/google/android/gms/ads/AdRequest;)V",
        "Lcom/yandex/mobile/ads/banner/BannerAdView;->loadAd(Lcom/yandex/mobile/ads/common/AdRequest;)V",
        "Lcom/my/target/ads/MyTargetView;->load()V",
        "Lcom/my/target/ads/MyTargetView;->loadFromBid(Ljava/lang/String;)V"
    ]
    static let viewIDs: [Patch: Set<String>] = [
        .music: ["audio_ad_banner", "music_ad_banner"], .video: ["video_ad_banner", "video_ad_overlay"],
        .feed: ["feed_ad_banner", "newsfeed_ad_banner"], .banners: ["ad_banner", "banner_ad", "ad_view", "ad_container", "banner_ad_view"]
    ]
    static func vkClass(_ s: String) -> Bool {
        ["Lcom/vkontakte/", "Lcom/vk/", "Lru/vk/"].contains { s.hasPrefix($0) }
    }
    static func splitAnnotations(_ body: [String]) -> ([String]?, [String]) {
        var code: [String] = [], annotations: [String] = [], inside = false
        for line in body {
            let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if inside {
                if t.hasPrefix(".annotation") || t.hasPrefix(".subannotation") { return (nil, []) }
                annotations.append(line)
                if t == ".end annotation" { inside = false }
            } else if t == ".annotation system Ldalvik/annotation/Signature;" {
                inside = true; annotations.append(line)
            } else if t.hasPrefix(".annotation") || t.hasPrefix(".param") || t.hasPrefix(".parameter") {
                return (nil, [])
            } else { code.append(line) }
        }
        return inside ? (nil, []) : (code, annotations)
    }
    struct ScanPlan: Sendable {
        let exact: Set<String>
        let exactOwners: Set<String>
        let listOwners: Set<String>
        let candidateFlags: Set<String>
        let scanPopups: Bool
        let scanSmartFeed: Bool
        let videoDownloadResources: VKVideoDownload.Resources?
        let tabbarAccessor: String?
        let newsPostAccessor: String?
        let referenceNeutralListDirectories: Set<String>
        init(selected: Set<Patch>, structuralOnly: Bool, tabbarAccessor: String? = nil, newsPostAccessor: String? = nil,
             referenceNeutralListDirectories: Set<String> = [], videoDownloadResources: VKVideoDownload.Resources? = nil) {
            self.referenceNeutralListDirectories = referenceNeutralListDirectories
            self.videoDownloadResources = selected.contains(.videoDownload) ? videoDownloadResources : nil
            self.newsPostAccessor = selected.contains(.vkRecommendations) ? newsPostAccessor : nil
            self.tabbarAccessor = selected.contains(.vkClips) ? tabbarAccessor : nil
            var identities = Set(PrivacyProfile.rules.filter { selected.contains($0.patch) }.map(\.id))
            identities.formUnion(PrivacyProfile.aliases.compactMap { identity, target in
                PrivacyProfile.byID[target].map { selected.contains($0.patch) } == true ? identity : nil
            })
            if VKDesignProfile.mode(selected) != nil { identities.formUnion(VKDesignProfile.scanSites) }
            if self.videoDownloadResources != nil { identities.insert(VKVideoDownload.ruleID) }
            if selected.contains(.localMusicLimit) {
                identities.formUnion(MusicLimitProfile.owners.map { $0 + "->" + MusicLimitProfile.signature })
            }
            if selected.contains(.banners) {
                identities.formUnion(structuralOnly ? CompatibilityCatalog.sdkRules : Engine.sdk)
            }
            scanPopups = selected.contains(.vkPopups)
            scanSmartFeed = selected.contains(.vkSmartFeed)
            if scanSmartFeed { identities.formUnion(VKChronology62293.scanSites) }
            if selected.contains(.vkClips) {
                let rule = VKFeatureRules.clipsRecommendation
                identities.insert(rule.owner + "->" + rule.constructor)
            }
            if selected.contains(.vkMarusia) {
                identities.formUnion(VKFeatureRules.marusiaLists.map { $0.owner + "->" + $0.constructor })
            }
            exact = identities
            exactOwners = Set(identities.compactMap { $0.components(separatedBy: "->").first })
            var owners = Set(VK62209Profile.fields.filter { selected.contains($0.value.0) }.map(\.key))
            owners.formUnion(ListFilterProfile.rules.filter { selected.contains($0.patch) }.map(\.owner))
            if selected.contains(.vkRecommendations) { owners.insert(VKNewsfeedProfile.owner) }
            if self.tabbarAccessor != nil { owners.insert(VKFeatureRules.tabbarResponse) }
            listOwners = owners
            candidateFlags = structuralOnly ? [] : Set(Engine.flags.filter { selected.contains($0.key) }.flatMap(\.value))
        }
        func includesClass(_ cls: String) -> Bool {
            exactOwners.contains(cls) || listOwners.contains(cls) ||
                (scanSmartFeed && VKNewsfeedProfile.smartOwner(cls)) ||
                (!candidateFlags.isEmpty && Engine.vkClass(cls))
        }
        func includesMethod(cls: String, signature: String) -> Bool {
            exact.contains(cls + "->" + signature) ||
                (videoDownloadResources != nil && cls == VKVideoDownload.owner && signature.hasSuffix(VKVideoDownload.prototype)) ||
                (scanSmartFeed && VKNewsfeedProfile.smartOwner(cls) && VKNewsfeedProfile.isSmartSelector(signature)) ||
                (listOwners.contains(cls) && signature.hasSuffix("()Ljava/util/List;")) ||
                (signature.hasSuffix("()Z") && Engine.vkClass(cls) &&
                    candidateFlags.contains(String(signature.dropLast(3))))
        }
    }

    public static func transformSmali(_ source: String, selected: Set<Patch>, file: String, availableClasses: Set<String>? = nil, structuralOnly: Bool = false) -> (String, [Hit]) {
        let plan = ScanPlan(selected: selected, structuralOnly: structuralOnly)
        return transformSmali(source, selected: selected, file: file, availableClasses: availableClasses, structuralOnly: structuralOnly, plan: plan)
    }

    static func transformSmali(_ source: String, selected: Set<Patch>, file: String, availableClasses: Set<String>?, structuralOnly: Bool, plan: ScanPlan) -> (String, [Hit]) {
        let (updated, existingHits) = transformCatalogSmali(source, selected: selected, file: file,
            availableClasses: availableClasses, structuralOnly: structuralOnly, plan: plan)
        let (result, privacyHits) = PrivacyCallSites.transform(updated, selected: selected, file: file, structuralOnly: structuralOnly)
        return (result, existingHits + privacyHits)
    }

    private static func transformCatalogSmali(_ source: String, selected: Set<Patch>, file: String, availableClasses: Set<String>?, structuralOnly: Bool, plan: ScanPlan) -> (String, [Hit]) {
        // Apktool puts the .class declaration on the first line. Retain the
        // original fallback for other valid input layouts.
        let first = source.prefix(while: { $0 != "\n" }).trimmingCharacters(in: .whitespacesAndNewlines)
        let declaration: String?
        if first.hasPrefix(".class ") {
            declaration = first
        } else {
            declaration = source.components(separatedBy: "\n").first { $0.trimmingCharacters(in: .whitespaces).hasPrefix(".class ") }
        }
        let scanChannelClips = selected.contains(.vkClips) && source.contains(VKFeatureRules.channelClipsField)
        guard let declaration, let cls = declaration.split(whereSeparator: \.isWhitespace).last.map(String.init) else { return (source, []) }
        let discoverChronology = plan.scanSmartFeed && VKChronology62293.canDiscover(in: source, owner: cls)
        let popupRules = plan.scanPopups ? VKFeatureRules.rules.filter { source.contains($0.preference) } : []
        guard !popupRules.isEmpty || plan.includesClass(cls) || scanChannelClips || discoverChronology else { return (source, []) }
        let lines = source.components(separatedBy: "\n")
        let downloadResources = cls == VKVideoDownload.owner && plan.videoDownloadResources != nil &&
            VKVideoDownload.hasCurrentVideo(source) ? plan.videoDownloadResources : nil
        var out: [String] = [], hits: [Hit] = [], i = 0
        out.reserveCapacity(lines.count)
        while i < lines.count {
            let header = lines[i].trimmingCharacters(in: .whitespacesAndNewlines)
            guard header.hasPrefix(".method "), let end = lines[(i+1)...].firstIndex(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines) == ".end method" }) else { out.append(lines[i]); i += 1; continue }
            let words = header.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            let sig = words.last ?? ""
            let includesMethod = plan.includesMethod(cls: cls, signature: sig) || discoverChronology
            guard includesMethod || !popupRules.isEmpty || scanChannelClips else {
                out += lines[i...end]
                i = end + 1
                continue
            }
            let name = String(sig.prefix(while: { $0 != "(" }))
            let body = lines[(i+1)..<end]
            if !popupRules.isEmpty, let (replacement, rules) = VKFeatureRules.transformPopups(Array(body), rules: popupRules) {
                out += [lines[i]] + replacement + [lines[end]]
                hits += rules.map { Hit(patch: .vkPopups, file: file, target: cls + "->" + sig + " · " + $0.flag, ruleID: $0.id) }
                i = end + 1
                continue
            }
            if scanChannelClips, let replacement = VKFeatureRules.transformChannelClips(Array(body)) {
                out += [lines[i]] + replacement + [lines[end]]
                hits.append(Hit(patch: .vkClips, file: file, target: cls + "->" + sig, ruleID: VKFeatureRules.channelClipsID))
                i = end + 1
                continue
            }
            guard includesMethod else {
                out += lines[i...end]
                i = end + 1
                continue
            }
            if selected.contains(.vkSmartFeed),
               let match = VKChronology62293.match(cls: cls, signature: sig, modifiers: words, body: Array(body)) {
                out += [lines[i]] + match.replacement + [lines[end]]
                hits.append(Hit(patch: .vkSmartFeed, file: file, target: cls + "->" + sig, ruleID: match.ruleID))
                i = end + 1
                continue
            }
            if let design = VKDesignProfile.mode(selected),
               let replacement = VKDesignProfile.transform(cls: cls, signature: sig, modifiers: words, body: Array(body), patch: design) {
                out += [lines[i]] + replacement + [lines[end]]
                hits.append(Hit(patch: design, file: file, target: cls + "->" + sig, ruleID: VKDesignProfile.id(design, cls + "->" + sig)))
                i = end + 1
                continue
            }
            if let downloadResources, let replacement = VKVideoDownload.replacement(Array(body), modifiers: words, resources: downloadResources) {
                out += [lines[i]] + replacement + [lines[end]]
                hits.append(Hit(patch: .videoDownload, file: file, target: cls + "->" + sig, ruleID: VKVideoDownload.ruleID))
                i = end + 1
                continue
            }
            if let accessor = plan.tabbarAccessor, !words.contains("static"), !words.contains("synchronized"),
               !words.contains("declared-synchronized"),
               let replacement = VKFeatureRules.clipsTabFilter(owner: cls, signature: sig, body: Array(body), accessor: accessor) {
                out += [lines[i]] + replacement + [lines[end]]
                hits.append(Hit(patch: .vkClips, file: file, target: cls + "->" + sig, ruleID: VKFeatureRules.clipsTabID))
                i = end + 1
                continue
            }
            if selected.contains(.vkClips),
               let replacement = VKFeatureRules.transformClipsRecommendation(cls: cls, signature: sig, body: Array(body)) {
                out += [lines[i]] + replacement + [lines[end]]
                hits.append(Hit(patch: .vkClips, file: file, target: cls + "->" + sig, ruleID: VKFeatureRules.clipsRecommendationID))
                i = end + 1
                continue
            }
            if selected.contains(.vkMarusia),
               let (replacement, rule) = VKFeatureRules.transformMarusia(cls: cls, signature: sig, body: Array(body)) {
                out += [lines[i]] + replacement + [lines[end]]
                hits.append(Hit(patch: .vkMarusia, file: file, target: cls + "->" + sig, ruleID: rule.id))
                i = end + 1
                continue
            }
            if selected.contains(.localMusicLimit), let replacement = MusicLimitProfile.transform(cls: cls, signature: sig, modifiers: words, body: Array(body)) {
                out += [lines[i]] + replacement + [lines[end]]
                hits.append(Hit(patch: .localMusicLimit, file: file, target: cls + "->" + sig, ruleID: MusicLimitProfile.ruleID))
                i = end + 1
                continue
            }
            if let candidate = PrivacyProfile.resolve(cls + "->" + sig), selected.contains(candidate.patch),
               let (rule, replacement) = PrivacyProfile.transform(cls: cls, signature: sig, modifiers: words, body: Array(body)) {
                out += [lines[i]] + replacement + [lines[end]]
                hits.append(Hit(patch: rule.patch, file: file, target: cls + "->" + sig, ruleID: rule.id))
                i = end + 1
                continue
            }
            // Exact MAX/ shared MyTracker targets that fail their guard must
            // not fall through to a heuristic or look like absent methods.
            if let rule = PrivacyProfile.byID[cls + "->" + sig],
               selected.contains(rule.patch), (MAX6936Profile.diagnosticIDs.contains(rule.id) || YandexBrowser1928364978Profile.ruleIDs.contains(rule.id)) {
                if !structuralOnly {
                    let reason = MAX6936Profile.diagnosticIDs.contains(rule.id) ? MAX6936Profile.rejectionReason(rule: rule, modifiers: words, body: Array(body)) : "структурная проверка Яндекс Браузера не пройдена"
                    hits.append(Hit(patch: rule.patch, file: file, target: rule.id + " · " + reason, rejectedRuleID: rule.id))
                }
                out += lines[i...end]
                i = end + 1
                continue
            }
            var match: Patch? = nil
            var listGetter = false
            var ruleID: String?
            var listFilter: ListFilterProfile.Rule?
            let (codeBody, annotations) = splitAnnotations(Array(body))
            let hasRegisters = body.contains { let t = $0.trimmingCharacters(in: .whitespaces); return t.hasPrefix(".locals ") || t.hasPrefix(".registers ") }
            let safeInstance = hasRegisters && !words.contains("static") && !words.contains("abstract") &&
                !words.contains("native") && !words.contains("synchronized") && !words.contains("declared-synchronized")
            if safeInstance, selected.contains(.vkRecommendations), let codeBody,
               let recommendation = VKNewsfeedProfile.recommendationRule(cls: cls, signature: sig, body: codeBody, available: availableClasses, postAccessor: plan.newsPostAccessor) {
                var exclusions = recommendation.excluded
                if selected.contains(.feed),
                   let adRule = ListFilterProfile.match(cls: cls, signature: sig, body: codeBody, available: availableClasses) {
                    exclusions += adRule.excluded
                    hits.append(Hit(patch: .feed, file: file, target: cls + "->" + sig, ruleID: adRule.owner + "->items"))
                }
                var condition = exclusions.flatMap {
                    ["    instance-of v3, v4, " + $0, "    if-nez v3, :vkpatch_loop"]
                }
                if let accessor = plan.newsPostAccessor {
                    condition += VKNewsfeedProfile.postCondition(accessor: accessor)
                }
                var replacement = ListFilterProfile.replacement(owner: cls, skipItem: condition)
                replacement.insert(contentsOf: annotations, at: 1)
                out += [lines[i]] + replacement + [lines[end]]
                hits.append(Hit(patch: .vkRecommendations, file: file, target: cls + "->" + sig + " · recommendations", ruleID: VKNewsfeedProfile.recommendationID))
                i = end + 1
                continue
            }
            if safeInstance, selected.contains(.vkSmartFeed), let codeBody,
               let replacement = VKNewsfeedProfile.smartReplacement(cls: cls, signature: sig, body: codeBody) {
                var edited = replacement
                edited.insert(contentsOf: annotations, at: 1)
                out += [lines[i]] + edited + [lines[end]]
                hits.append(Hit(patch: .vkSmartFeed, file: file, target: cls + "->" + sig, ruleID: VKNewsfeedProfile.smartID))
                i = end + 1
                continue
            }
            if hasRegisters, !words.contains("static"), !words.contains("abstract"), !words.contains("native"), !words.contains("synchronized"), !words.contains("declared-synchronized"), let codeBody, let filter = ListFilterProfile.match(cls: cls, signature: sig, body: codeBody, available: availableClasses), selected.contains(filter.patch) {
                match = filter.patch; listFilter = filter; ruleID = filter.owner + "->items"
            } else if hasRegisters, !words.contains("static"), !words.contains("abstract"), !words.contains("native"), !words.contains("synchronized"), !words.contains("declared-synchronized"), let codeBody, let profile = VK62209Profile.matchGetter(cls: cls, signature: sig, body: codeBody), selected.contains(profile) {
                match = profile; listGetter = true
                let field = VK62209Profile.instructions(codeBody)[0].split(separator: ",").last.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
                ruleID = String(field.dropLast(":Ljava/util/List;".count))
            } else if !words.contains("abstract"), !words.contains("native"), !words.contains("synchronized"), !words.contains("declared-synchronized"), !body.contains(where: { let t = $0.trimmingCharacters(in: .whitespaces); return t.hasPrefix(".annotation") || t.hasPrefix(".param") || t.hasPrefix(".parameter") }), body.contains(where: { let t = $0.trimmingCharacters(in: .whitespaces); return t.hasPrefix(".locals ") || t.hasPrefix(".registers ") }) {
                let identity = cls + "->" + sig
                if selected.contains(.banners), CompatibilityCatalog.sdkRules.contains(identity) {
                    match = .banners; ruleID = identity
                } else if !structuralOnly {
                    if vkClass(cls), sig == name + "()Z" {
                        match = Patch.allCases.first { selected.contains($0) && (flags[$0]?.contains(name) ?? false) }
                    } else if selected.contains(.banners), sdk.contains(identity) { match = .banners }
                }
            }
            if let patch = match {
                var replacement: [String]
                if let listFilter {
                    replacement = ListFilterProfile.replacement(listFilter)
                } else if listGetter {
                    let reuseExistingArrayList = (patch == .music || patch == .video) &&
                        file.split(separator: "/").first.map { plan.referenceNeutralListDirectories.contains(String($0)) } == true
                    if patch == .vkStories || patch == .vkClips || reuseExistingArrayList {
                        replacement = ["    .locals 1",
                                       "    new-instance v0, Ljava/util/ArrayList;",
                                       "    invoke-direct {v0}, Ljava/util/ArrayList;-><init>()V",
                                       "    return-object v0"]
                    } else {
                        replacement = ["    .locals 1",
                                       "    invoke-static {}, Ljava/util/Collections;->emptyList()Ljava/util/List;",
                                       "    move-result-object v0",
                                       "    return-object v0"]
                    }
                } else if sig.hasSuffix("()Z") {
                    replacement = ["    .locals 1", "    const/4 v0, 0x0", "    return v0"]
                } else {
                    replacement = ["    .locals 0", "    return-void"]
                }
                if listFilter != nil || listGetter { replacement.insert(contentsOf: annotations, at: 1) }
                let meaningful = body.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                if meaningful != replacement.map({ $0.trimmingCharacters(in: .whitespaces) }) {
                    out += [lines[i]] + replacement + [lines[end]]
                    hits.append(Hit(patch: patch, file: file, target: cls + "->" + sig, ruleID: ruleID))
                } else { out += lines[i...end] }
            } else { out += lines[i...end] }
            i = end + 1
        }
        return (hits.isEmpty ? source : out.joined(separator: "\n"), hits)
    }
    public static func transformLayout(_ source: String, selected: Set<Patch>, file: String) -> (String, [Hit]) {
        guard let doc = try? XMLDocument(xmlString: source, options: [.nodePreserveAll]), let root = doc.rootElement() else { return (source, []) }
        let android = "http://schemas.android.com/apk/res/android"
        var hits: [Hit] = []
        func walk(_ node: XMLElement) {
            let id = node.attribute(forLocalName: "id", uri: android)?.stringValue ?? ""
            let name = id.split(separator: "/").last.map(String.init) ?? ""
            if (id.hasPrefix("@id/") || id.hasPrefix("@+id/")), let patch = Patch.allCases.first(where: { selected.contains($0) && (viewIDs[$0]?.contains(name) ?? false) }), node.name != "merge", node.name != "include", node.name != "layout", node.name != "data" {
                let existing = node.attribute(forLocalName: "visibility", uri: android)
                if existing?.stringValue != "gone" {
                    if let existing { existing.stringValue = "gone" }
                    else if let prefix = node.resolvePrefix(forNamespaceURI: android), !prefix.isEmpty {
                        if let attr = XMLNode.attribute(withName: prefix + ":visibility", uri: android, stringValue: "gone") as? XMLNode { node.addAttribute(attr) }
                    } else { return }
                    hits.append(Hit(patch: patch, file: file, target: id))
                }
            }
            for child in node.children ?? [] { if let element = child as? XMLElement { walk(element) } }
        }
        walk(root)
        return (hits.isEmpty ? source : doc.xmlString, hits)
    }
    /// Darwin Foundation may return /var while directory enumeration returns
    /// /private/var (likewise /tmp and /etc). Normalize only these OS aliases,
    /// not arbitrary symlinks inside the decoded tree.
    static func scanPath(_ path: String) -> String {
        #if os(macOS)
        for directory in ["/var", "/tmp", "/etc"] {
            if path == directory || path.hasPrefix(directory + "/") {
                return "/private" + path
            }
        }
        #endif
        return path
    }

    public static func inspect(root: URL, selected requested: Set<Patch>, analysisOnly: Bool, strict: Bool = true, autoSelect: Bool = false, identity: APKIdentity? = nil, compatibleOnly: Bool = false, partialRules: Bool = false, scanWorkers: Int? = nil, preserveResources: Bool = false, allowSplitBase: Bool = false, referenceNeutralListDirectories: Set<String> = [], originalAPK: URL? = nil, progress: ((Int, Int, String) -> Void)? = nil) throws -> Report {
        progress?(0, 0, "Проверка каталога правил и манифеста…")
        try RuleCatalog.validate()
        let root = root.resolvingSymlinksInPath().standardizedFileURL
        let manifestURL = root.appendingPathComponent("AndroidManifest.xml")
        let manifestValues = try manifestURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard manifestValues.isRegularFile == true, manifestValues.isSymbolicLink != true else {
            throw PatchError("AndroidManifest.xml должен быть обычным файлом.")
        }
        let manifest: XMLDocument?
        let package: String
        let actualIdentity: APKIdentity?
        let rawManifest: Data?
        let android = "http://schemas.android.com/apk/res/android"
        if preserveResources {
            let attributes = try FileManager.default.attributesOfItem(atPath: manifestURL.path)
            guard let size = attributes[.size] as? NSNumber, size.intValue <= APKInspector.maxManifestBytes else { throw PatchError("Бинарный манифест слишком большой.") }
            let bytes = try Data(contentsOf: manifestURL)
            rawManifest = bytes
            let raw = try APKInspector.parse(bytes)
            guard (!raw.isSplit || allowSplitBase), let identity, raw == identity else { throw PatchError("Бинарный манифест не совпадает с исходным APK.") }
            actualIdentity = raw; package = raw.package; manifest = nil
        } else {
            let doc = try XMLDocument(contentsOf: manifestURL, options: [])
            guard let element = doc.rootElement(), let name = element.attribute(forName: "package")?.stringValue else { throw PatchError("Некорректный манифест APK.") }
            if element.attribute(forName: "split") != nil || (try? doc.nodes(forXPath: "//uses-split").isEmpty) == false || (try? doc.nodes(forXPath: "//application").compactMap { ($0 as? XMLElement)?.attribute(forLocalName: "isSplitRequired", uri: android)?.stringValue }.contains("true")) == true { throw PatchError("Нужен самостоятельный universal APK, а не split APK.") }
            package = name; manifest = doc; actualIdentity = identity; rawManifest = nil
        }
        guard let profile = ApplicationProfile(rawValue: package) else { throw PatchError("Поддерживаются ВКонтакте, VK Видео, 2ГИС, MAX и Яндекс Браузер.") }
        if let identity, identity.package != package || (identity.isSplit && !allowSplitBase) { throw PatchError("Пакет APK изменился между распознаванием и декомпиляцией.") }
        if profile == .yandexBrowser && !analysisOnly {
            let decodedBuild = manifest?.rootElement()?.attribute(forLocalName: "versionCode", uri: android)?.stringValue
            let build = actualIdentity == nil ? decodedBuild : actualIdentity?.versionCode
            try YandexBrowser1928364978Profile.validateModificationBuild(versionCode: build, decodedVersionCode: decodedBuild, strict: strict)
        }
        // Automatic presets use the build-specific options only when the
        // compiled manifest can be edited in a standalone decoded APK.
        let selected = profile.selectionForOperation(requested: requested, autoSelect: autoSelect,
                                                     analysisOnly: analysisOnly, standaloneAPK: preserveResources && !allowSplitBase)
        guard !VKDesignProfile.conflicts(selected) else { throw PatchError("Выберите только один вариант дизайна приложения.") }
        if !analysisOnly, !strict, CompatibilityCatalog.requiresStrictModification(selected) {
            throw PatchError("Выбранные модификации требуют проверки всех связанных точек патча.")
        }
        guard selected.isSubset(of: Set(profile.patches)) else { throw PatchError("Выбранные модификации не относятся к \(profile.title).") }
        let scanManifest = FeatureManifest.canChangeManifest(Array(selected))
        let manifestData = scanManifest ? rawManifest : nil
        let binaryPlan = try manifestData.map { try BinaryManifestPrivacy.plan($0, selected: selected) }

        let element = manifest?.rootElement()
        let fm = FileManager.default
        var enumerationErrors = 0
        guard let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey], options: [.skipsHiddenFiles], errorHandler: { _, _ in enumerationErrors += 1; return true }) else { throw PatchError("Не удалось прочитать декодированный APK.") }
        var availableClasses = Set<String>()
        var required = Set(ListFilterProfile.rules.filter { selected.contains($0.patch) }.flatMap(\.excluded))
        if selected.contains(.vkRecommendations) { required.formUnion(VKNewsfeedProfile.recommendationTypes) }
        let directories = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey]).filter { $0.lastPathComponent == "smali" || $0.lastPathComponent.hasPrefix("smali_classes") }
        for cls in required {
            let relative = String(cls.dropFirst().dropLast()) + ".smali"
            for directory in directories {
                let path = directory.appendingPathComponent(relative)
                if let content = try? String(contentsOf: path, encoding: .utf8), content.components(separatedBy: "\n").contains(where: { line in
                    let words = line.split(whereSeparator: \.isWhitespace)
                    return words.first == ".class" && words.last.map(String.init) == cls && !words.contains("private") && words.contains("public")
                }) { availableClasses.insert(cls); break }
            }
        }
        func classSource(_ owner: String) -> String? {
            let path = String(owner.dropFirst().dropLast()) + ".smali"
            var source: String?
            for directory in directories {
                guard let candidate = try? String(contentsOf: directory.appendingPathComponent(path), encoding: .utf8) else { continue }
                guard source == nil else { return nil }
                source = candidate
            }
            return source
        }
        let tabbarAccessor: String?
        if profile == .vk, selected.contains(.vkClips),
           let item = classSource(VKFeatureRules.tabbarItem), let name = classSource(VKFeatureRules.tabbarName) {
            tabbarAccessor = VKFeatureRules.tabbarAccessor(itemSource: item, nameSource: name)
        } else {
            tabbarAccessor = nil
        }
        let newsPostAccessor = profile == .vk && selected.contains(.vkRecommendations) ?
            classSource(VKNewsfeedProfile.postOwner).flatMap(VKNewsfeedProfile.postAccessor) : nil
        let versionCode = actualIdentity?.versionCode ?? element?.attribute(forLocalName: "versionCode", uri: android)?.stringValue
        let downloadResources = selected.contains(.videoDownload) && !allowSplitBase &&
            VKVideoDownload.canApply(in: directories, classSource: classSource)
            ? originalAPK.flatMap(VKVideoDownload.resources) : nil
        var hits: [Hit] = binaryPlan?.hits ?? [], candidates: [Hit] = [], scanned = 0, skipped = 0
        var pending: [(url: URL, replacement: String, hits: [Hit])] = []
        if scanManifest, let manifest {
            hits += ManifestPrivacy.plan(manifest, selected: selected).hits
        }
        let workers = ScanConcurrency.workers(requested: scanWorkers)
        var availableMemory = ScanConcurrency.availableMemory()
        var lastMemorySample = ProcessInfo.processInfo.systemUptime
        let content = preserveResources ? "Smali" : "Smali и XML"
        progress?(0, hits.count, "Сканирование \(content) · \(workers) потоков…")
        let scanStart = ProcessInfo.processInfo.systemUptime
        var lastUpdate = scanStart
        let scanPlan = ScanPlan(selected: selected, structuralOnly: false, tabbarAccessor: tabbarAccessor, newsPostAccessor: newsPostAccessor,
                                referenceNeutralListDirectories: referenceNeutralListDirectories, videoDownloadResources: downloadResources)
        let strictPlan = ScanPlan(selected: selected, structuralOnly: true, tabbarAccessor: tabbarAccessor, newsPostAccessor: newsPostAccessor,
                                  referenceNeutralListDirectories: referenceNeutralListDirectories, videoDownloadResources: downloadResources)
        let normalizedRoot = scanPath(root.path)
        let prefix = normalizedRoot.hasSuffix("/") ? normalizedRoot : normalizedRoot + "/"
        let publicClasses = availableClasses
        struct ScanResult: Sendable {
            var scanned = 0
            var skipped = 0
            var hits: [Hit] = []
            var candidates: [Hit] = []
            var pending: [(url: URL, replacement: String, hits: [Hit])] = []
            var lastPath = ""
        }
        func flush(_ batch: [URL]) {
            let sampleTime = ProcessInfo.processInfo.systemUptime
            if sampleTime - lastMemorySample >= 1 {
                availableMemory = ScanConcurrency.availableMemory()
                lastMemorySample = sampleTime
            }
            let sizes = batch.map { url -> UInt64 in
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                return UInt64(max(0, size))
            }
            let activeWorkers = ScanConcurrency.adaptiveWorkers(limit: workers, largestBytes: sizes.max() ?? 0, available: availableMemory)
            let weights = sizes.map { min($0, 256 * 1_048_576) + 4096 }
            let results = ScanConcurrency.batches(batch, workers: activeWorkers, weights: weights) { files -> ScanResult in
                var result = ScanResult()
                for url in files {
                    let ext = url.pathExtension
                    guard ext == "smali" || (!preserveResources && ext == "xml") else { continue }
                    let lexicalPath = scanPath(url.path)
                    guard lexicalPath.hasPrefix(prefix) else { result.skipped += 1; continue }
                    let path = String(lexicalPath.dropFirst(prefix.count)), parts = path.split(separator: "/")
                    let smali = ext == "smali" && (parts.first?.hasPrefix("smali") ?? false)
                    let layout = ext == "xml" && parts.count >= 3 && parts[0] == "res" && parts[1].hasPrefix("layout")
                    guard smali || layout else { continue }
                    let canonical = url.standardizedFileURL.resolvingSymlinksInPath()
                    guard scanPath(canonical.path) == lexicalPath else { result.skipped += 1; continue }
                    guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                          values.isRegularFile == true, values.isSymbolicLink != true,
                          let source = try? String(contentsOf: url, encoding: .utf8) else { result.skipped += 1; continue }
                    result.scanned += 1; result.lastPath = path
                    let (changed, found) = smali ? transformSmali(source, selected: selected, file: path, availableClasses: publicClasses, structuralOnly: false, plan: scanPlan) : transformLayout(source, selected: selected, file: path)
                    result.candidates += found.filter { $0.ruleID == nil }
                    if smali { result.candidates += VKNewsfeedProfile.audit(source, selected: selected, file: path) }
                    if strict {
                        let structural = found.filter { $0.ruleID != nil }
                        result.hits += structural
                        if !analysisOnly, !structural.isEmpty {
                            let replacement = found.allSatisfy { $0.ruleID != nil } ? changed :
                                transformSmali(source, selected: selected, file: path, availableClasses: publicClasses, structuralOnly: true, plan: strictPlan).0
                            result.pending.append((url, replacement, structural))
                        }
                    } else {
                        let applicable = found.filter { $0.rejectedRuleID == nil }
                        result.hits += applicable
                        if !analysisOnly, !applicable.isEmpty { result.pending.append((url, changed, applicable)) }
                    }
                }
                return result
            }
            var lastPath = ""
            for result in results {
                scanned += result.scanned; skipped += result.skipped
                hits += result.hits; candidates += result.candidates
                pending += result.pending
                if !result.lastPath.isEmpty { lastPath = result.lastPath }
            }
            let now = ProcessInfo.processInfo.systemUptime
            if now - lastUpdate >= 0.25 {
                lastUpdate = now
                let speed = Int(Double(scanned) / max(0.001, now - scanStart))
                progress?(scanned, hits.count, "Проверено \(scanned) · \(speed) файлов/с · \(min(activeWorkers, batch.count))/\(workers) потоков · \(lastPath)")
            }
        }
        // Keep enumeration and writes serial; bounded independent read-only
        // batches merge in order before the original strict validation.
        var batch: [URL] = []
        batch.reserveCapacity(512)
        for case let url as URL in enumerator {
            let ext = url.pathExtension
            guard ext == "smali" || (!preserveResources && ext == "xml") else { continue }
            batch.append(url)
            if batch.count == 512 { flush(batch); batch.removeAll(keepingCapacity: true) }
        }
        if !batch.isEmpty { flush(batch) }
        let scanDuration = ProcessInfo.processInfo.systemUptime - scanStart
        progress?(scanned, hits.count, "Сканирование завершено: \(scanned) файлов за \(String(format: "%.2f", scanDuration)) с · лимит \(workers) потоков.")
        if hits.contains(where: { $0.patch == .videoDownload }) { hits.append(VKVideoDownload.payloadHit) }
        progress?(scanned, hits.count, "Проверка полноты и конфликтов правил…")
        let selection = Patch.allCases.filter { selected.contains($0) }
        var report = Report(package: package, analysisOnly: analysisOnly, selected: selection, hits: hits.sorted { ($0.file, $0.target) < ($1.file, $1.target) }, scannedFiles: scanned, skippedFiles: skipped + enumerationErrors, versionName: actualIdentity?.versionName ?? element?.attribute(forLocalName: "versionName", uri: android)?.stringValue, versionCode: versionCode, candidates: candidates.sorted { ($0.file, $0.target) < ($1.file, $1.target) }, compatibility: CompatibilityCatalog.assess(selected: selection, hits: hits, candidates: candidates, profile: profile, versionCode: versionCode), strict: strict)
        if partialRules && strict && [.vk,.video].contains(profile) && !allowSplitBase { report.partialRuleMode = true }
        if !analysisOnly {
            let approved = report.partialRuleMode == true ? Set(report.applicablePatches) :
                (report.canApply ? selected : (compatibleOnly || autoSelect) && strict ? Set(report.compatiblePatches) : [])
            if !approved.isEmpty {
                // A mixed file must be transformed again from the unmodified
                // source with the approved selection. Never reuse edits for an
                // excluded category, and verify the resulting exact hit list
                // before writing any file. No second directory-wide scan.
                let partialPlan = ScanPlan(selected: approved, structuralOnly: true, tabbarAccessor: tabbarAccessor, newsPostAccessor: newsPostAccessor,
                                           referenceNeutralListDirectories: referenceNeutralListDirectories, videoDownloadResources: downloadResources)
                var writes: [(URL, String)] = []
                for item in pending {
                    let allowedHits = item.hits.filter { approved.contains($0.patch) }
                    guard !allowedHits.isEmpty else { continue }
                    if allowedHits.count == item.hits.count {
                        writes.append((item.url, item.replacement))
                    } else {
                        guard item.url.pathExtension == "smali" else {
                            throw PatchError("Не удалось безопасно разделить изменения файла.")
                        }
                        let source = try String(contentsOf: item.url, encoding: .utf8)
                        let resolved = scanPath(item.url.standardizedFileURL.resolvingSymlinksInPath().path)
                        guard resolved.hasPrefix(prefix), resolved == scanPath(item.url.path) else {
                            throw PatchError("Изменился путь файла при повторной проверке.")
                        }
                        let path = String(resolved.dropFirst(prefix.count))
                        let (replacement, found) = transformSmali(source, selected: approved, file: path,
                            availableClasses: availableClasses, structuralOnly: true, plan: partialPlan)
                        guard found == allowedHits else {
                            throw PatchError("Повторная проверка выбранных правил не совпала: \(path)")
                        }
                        writes.append((item.url, replacement))
                    }
                }
                if approved.contains(.videoDownload) {
                    guard let downloadResources,
                          let directory = directories.first(where: { $0.lastPathComponent == VKVideoDownload.payloadDirectory }) else {
                        throw PatchError("Не найден раздел DEX для кнопки скачивания.")
                    }
                    let target = directory.appendingPathComponent(VKVideoDownload.payloadPath)
                    let parent = target.deletingLastPathComponent()
                    guard scanPath(target.resolvingSymlinksInPath().path) == scanPath(target.path),
                          !FileManager.default.fileExists(atPath: target.path) else {
                        throw PatchError("Конфликт пути класса кнопки скачивания.")
                    }
                    try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
                    writes.append((target, downloadResources.payload))
                }
                if FeatureManifest.canChangeManifest(Array(approved)) {
                    if let manifestData, let updated = try BinaryManifestPrivacy.plan(manifestData, selected: approved).updated {
                        try updated.write(to: manifestURL, options: .atomic)
                    } else if let manifest, let updated = ManifestPrivacy.plan(manifest, selected: approved).updated {
                        try updated.write(to: manifestURL, atomically: true, encoding: .utf8)
                    }
                }
                progress?(scanned, hits.count, "Запись \(writes.count) изменённых файлов · категорий: \(approved.count)/\(selected.count)…")
                for (index, item) in writes.enumerated() {
                    try item.1.write(to: item.0, atomically: true, encoding: .utf8)
                    if (index + 1) % 16 == 0 || index + 1 == writes.count {
                        progress?(scanned, hits.count, "Записано: \(index + 1)/\(writes.count)")
                    }
                }
                report.appliedPatches = selection.filter { approved.contains($0) }
            }
        }
        return report
    }
}
