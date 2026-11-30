# RKNHardering — покрытие сетевых проверок VK-Patch

Источник: [README и исходники RKNHardering](https://github.com/xtclovver/RKNHardering/tree/601411712086fcbf84d8c2bc13daa6c9b1c55a76). Изучены README, DirectSignsChecker, IndirectSignsChecker, NativeSignalCatalog, NativeSignalId, BetaCheckRegistry, HiddenAndroidApiBridge, UnderlyingNetworkProber, LocalSocketInspector, VpnNativeDetectorChecker и пять C++ модулей native/beta. Это обзор поверхностей наблюдения, не перенос исходников или запуск проверок.

| Модуль источника | Покрытие VK-Patch |
|---|---|
| GeoIP, IpComparison | Строковые маркеры известных сервисов; серверные вердикты и произвольные адреса не разрешаются |
| DirectSigns: transport, proxy/PAC, TUN, installed VPN apps | API, локальные константы, системные ключи, PackageManager; активный TUN-тест не моделируется |
| IndirectSigns: NOT_VPN, интерфейсы, MTU, маршруты, DNS, proxy, dumpsys | API и маркеры; динамические строки, логика сравнений и shell-потоки не разрешаются |
| LocationSignals | Существующие категории геолокации и nearbyDevices, дополнены сетевые/операторские API; корреляция с IP не моделируется |
| Bypass: Proxy/Xray/Clash, underlying network | Общие признаки сокетов и выбора сети; протоколы и активные сканеры не распознаются однозначно |
| CDN Pulling, Call Transport, RTT, ICMP, DomainReachability | Только общие признаки сетевых вызовов; активные измерения и сетевые вердикты не моделируются |
| Native Signs: интерфейсы, маршруты, VPN properties, proc/sys, сокеты | Ограниченный каталог маркеров и существующий ELF-анализ, без декодирования всех syscall/Netlink параметров |
| Native Signs: root, hook, emulator, isolation | Не смешиваются с VPN; отдельные защитные проверки не изменяются |
| Beta: Binder, socket identity, netd, policy, BPF, XFRM, WireGuard/OpenVPN, fd, DNS, TLS | Частично общие признаки API/нативных строк; нет полного статического распознавания транзакций и активных измерений |
| Beta: integrity, sandbox, hook timing | Не являются самостоятельным доказательством VPN; не отключаются |

Маркеры и общие API являются диагностическими кандидатами. Нельзя удалять всю функцию по наличию NetworkInterface, DNS, socket или строкового маркера: такие функции используются и штатной связью. При установленной цепочке передачи сетевых данных в уже поддерживаемый аналитический SDK существующие опциональные правила отключения событий/сбора применяются отдельно. Само сетевое наблюдение, проверка целостности, функции авторизации, TLS и маршрутизация не переписываются этим изменением. Полное покрытие всех проверок RKNHardering не заявляется. CI и Android-тесты отложены.
