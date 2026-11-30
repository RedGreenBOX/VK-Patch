import Foundation

/// Read-only inventory of network and privacy observation surfaces. The
/// reference is the RKNHardering documentation and check catalogs at
/// 601411712086fcbf84d8c2bc13daa6c9b1c55a76. No probe code is copied or run.
/// Network APIs are shared by ordinary connectivity and VPN diagnosis.
enum UniversalVPNReview {
    struct Group {
        let title: String
        let APIs: [String:[String]]
    }
    static let groups: [Group] = [
        .init(title:"Состояние и свойства сети", APIs:[
            "Landroid/net/ConnectivityManager;":["getDefaultProxy","getLinkProperties","getActiveNetworkInfo","getNetworkInfo","getAllNetworkInfo","getNetworkCapabilities","getAllNetworks","getActiveNetwork","registerDefaultNetworkCallback","registerNetworkCallback"],
            "Landroid/net/NetworkCapabilities;":["getTransportInfo","hasTransport","hasCapability","getTransportTypes","getCapabilities","toString"],
            "Landroid/net/NetworkInfo;":["getType","getTypeName","isConnected"],
            "Landroid/net/LinkProperties;":["getInterfaceName","getRoutes","getDnsServers","getLinkAddresses","getMtu","getHttpProxy","isPrivateDnsActive","getPrivateDnsServerName"],
            "Landroid/net/RouteInfo;":["getDestination","getGateway","getInterface","isDefaultRoute"],
            "Landroid/net/IpPrefix;":["getAddress","getPrefixLength"],
            "Landroid/net/LinkAddress;":["getAddress","getPrefixLength"]
        ]),
        .init(title:"Proxy/PAC и конфигурация", APIs:[
            "Landroid/net/Proxy;":["getDefaultHost","getDefaultPort","getHost","getPort"],
            "Landroid/net/ProxyInfo;":["getHost","getPort","getPacFileUrl","getExclusionList","isValid"],
            "Ljava/net/ProxySelector;":["getDefault","select"],
            "Ljava/net/Proxy;":["address","type"],
            "Ljava/lang/System;":["getProperty","getProperties"],
            "Landroid/os/SystemProperties;":["get","getInt","getBoolean","getLong"]
        ]),
        .init(title:"Интерфейсы и локальная адресация", APIs:[
            "Ljava/net/NetworkInterface;":["getNetworkInterfaces","getByName","getByInetAddress","getByIndex","getName","getDisplayName","getIndex","getInetAddresses","getInterfaceAddresses","getMTU","isUp","isVirtual","getHardwareAddress","isLoopback","isPointToPoint"],
            "Ljava/net/InetAddress;":["getHostAddress","getByName","getAllByName","isReachable","isLoopbackAddress","isSiteLocalAddress","isLinkLocalAddress"],
            "Ljava/net/InterfaceAddress;":["getAddress","getNetworkPrefixLength","getBroadcast"],
            "Landroid/net/wifi/WifiManager;":["getConnectionInfo","getDhcpInfo","getScanResults"],
            "Landroid/net/wifi/WifiInfo;":["getIpAddress","getSSID","getBSSID"]
        ]),
        .init(title:"Выбор сети, DNS и транспорт", APIs:[
            "Landroid/net/Network;":["bindSocket","getSocketFactory","openConnection","getAllByName","getByName","getNetworkHandle"],
            "Landroid/net/ConnectivityManager;":["bindProcessToNetwork","getBoundNetworkForProcess","getConnectionOwnerUid","requestNetwork"],
            "Landroid/net/DnsResolver;":["query","rawQuery"],
            "Landroid/system/Os;":["getifaddrs","if_nametoindex","if_indextoname","getsockname","getpeername","getsockoptInt","setsockoptInt","socket","bind","connect","ioctlInt","poll"],
            "Ljava/net/Socket;":["bind","connect","getLocalAddress","getLocalPort","getRemoteSocketAddress"],
            "Ljava/net/DatagramSocket;":["bind","connect","getLocalAddress","getLocalPort","send","receive"]
        ]),
        .init(title:"Установленные приложения и профиль", APIs:[
            "Landroid/content/pm/PackageManager;":["getInstalledPackages","getInstalledApplications","queryIntentServices","getPackageInfo","getApplicationInfo","getPackagesForUid"],
            "Landroid/os/UserManager;":["getUserProfiles","isManagedProfile","getUserRestrictions"],
            "Landroid/telephony/TelephonyManager;":["getNetworkCountryIso","getSimCountryIso","getNetworkOperator","getSimOperator","getAllCellInfo","getCellLocation"],
            "Landroid/location/Geocoder;":["getFromLocation","getFromLocationName"]
        ])
    ]
    private static let apiIndex: [String:[String]] = {
        var index: [String:[String]] = [:]
        for group in groups {
            for (owner,methods) in group.APIs {
                for method in methods { index[owner+"->"+method,default:[]].append(group.title) }
            }
        }
        return index
    }()
    static func call(_ owner: String,_ method: String) -> UniversalPrivacy.Signal? {
        guard let titles = apiIndex[owner+"->"+method] else { return nil }
        return .init(category:.vpn,kind:.api,explanation:titles.joined(separator:" / ") +
            ": API наблюдения или управления сетью; может быть штатной функцией. Не доказательство обнаружения VPN.")
    }

    // Only network-specific paths and keys, not generic socket symbols,
    // port numbers, words such as "proxy", or arbitrary URLs.
    static let exactMarkers: Set<String> = [
        "IS_VPN","VpnTransportInfo","NOT_VPN","TRANSPORT_VPN",
        "http.proxyHost","http.proxyPort","https.proxyHost","https.proxyPort","socksProxyHost","socksProxyPort",
        "net.vpn.default_iface","vpn.enable","net.vpn.dns1","net.vpn.dns2","net.vpn.dns3","net.vpn.dns4",
        "net.dns1","net.dns2","net.dns3","net.dns4","dhcp.tun0.dns1","dhcp.tun0.dns2",
        "net.tun0.dns1","net.tun0.dns2","net.ppp0.dns1","net.ppp0.dns2",
        "android.net.VpnService","android.net.IVpnManager","vpn_management",
        "/proc/net/route","/proc/net/ipv6_route","/proc/net/if_inet6","/proc/net/dev","/proc/net/fib_trie",
        "/proc/net/tcp","/proc/net/tcp6","/proc/net/udp","/proc/net/udp6","/proc/net/arp",
        "/sys/class/net","/sys/devices/virtual/net",
        "/proc/sys/net/ipv4/ip_forward","/proc/sys/net/ipv4/conf/all/rp_filter",
        "/sys/fs/bpf/map_netd_iface_index_name_map",
        "/sys/fs/bpf/netd_shared/map_netd_iface_index_name_map",
        "/sys/fs/bpf/netd_shared/map_netd_uid_owner_map",
        "/sys/fs/bpf/netd_shared/map_netd_cookie_tag_map",
        "dumpsys vpn_management","dumpsys activity services android.net.VpnService",
        "ifconfig.me","ipapi.is","iplocate.io","checkip.amazonaws.com","api.ipify.org","ip.sb","2ip.ru"
    ]
    static func literal(_ value: String) -> UniversalPrivacy.Signal? {
        let normalized = value.hasPrefix("/proc/self/net/") ? "/proc/net/" + String(value.dropFirst("/proc/self/net/".count)) : value
        let path = ["/sys/class/net/","/sys/devices/virtual/net/","/proc/sys/net/ipv4/conf/","/proc/sys/net/ipv6/conf/"].contains { value.hasPrefix($0) }
        guard exactMarkers.contains(normalized) || path else { return nil }
        return .init(category:.vpn,kind:.literal,explanation:"Сетевой маркер (конфигурация, интерфейсы, системный путь или внешний IP-сервис). Использование значения и назначение не установлены.")
    }
    // A compact native subset keeps the repeated binary scan bounded.
    static let nativeMarkers = [
        "/proc/net/route","/proc/net/ipv6_route","/proc/net/if_inet6","/proc/net/dev",
        "/proc/net/tcp","/proc/net/udp","/proc/net/fib_trie","/proc/net/arp",
        "/proc/self/net/route","/proc/self/net/dev","/sys/class/net","/sys/devices/virtual/net",
        "net.vpn.default_iface","net.vpn.dns1","vpn.enable","http.proxyHost","socksProxyHost",
        "NOT_VPN","VpnTransportInfo","vpn_management","getifaddrs","if_nameindex",
        "if_nametoindex","if_indextoname","/proc/sys/net/ipv4/ip_forward",
        "/sys/fs/bpf/netd_shared/map_netd_iface_index_name_map"
    ]

    // Only the directly preceding instruction writing the actual argument.
    // These are candidates, not a control-flow or constant-propagation proof.
    static func nearbyNotVPN(previous: String,registers: String,opcode: String) -> Bool {
        guard opcode == "invoke-virtual" else { return false }
        let args = registers.split(separator:",").map { $0.trimmingCharacters(in:.whitespaces) }
        guard args.count == 2,args[0] != args[1] else { return false }
        let words = previous.replacingOccurrences(of:",",with:" ").split(whereSeparator:\.isWhitespace).map(String.init)
        return words.count == 3 && ["const/16","const"].contains(words[0]) &&
            words[1] == args[1] && ["0xf","15","0x000f"].contains(words[2])
    }
}
