import Foundation

/// SDK-owned privacy switches verified in the supplied browser DEX.
/// The original SDK logic, callbacks, network state and other fields remain intact.
enum YandexSDKPrivacyProfile {
    static let appsOwner = "Lcom/appsflyer/internal/AFa1tSDK;"
    static let appsConfig = "Lcom/appsflyer/internal/AFc1gSDK;"
    static let adsOwner = "Lcom/yandex/mobile/ads/common/YandexAds;"
    static let adsConfig = "Lscd0;"

    private struct Setter {
        let owner: String
        let name: String
        let locals: Int
        let value: Bool
        let isStatic: Bool
        let markers: [String]
    }

    private static let configGetter = "Lcom/appsflyer/internal/AFd1xSDK;->setAndroidIdData()" + appsConfig

    private static let setters: [Setter] = [
        .init(owner: appsOwner, name: "anonymizeUser", locals: 3, value: true, isStatic: false,
              markers: ["\"anonymizeUser\"", configGetter, appsConfig + "->values:Z"]),
        .init(owner: appsOwner, name: "setCollectAndroidID", locals: 3, value: false, isStatic: false,
              markers: ["\"setCollectAndroidID\"", configGetter, appsConfig + "->afInfoLog:Z"]),
        .init(owner: appsOwner, name: "setDisableAdvertisingIdentifiers", locals: 4, value: true, isStatic: false,
              markers: ["\"setDisableAdvertisingIdentifiers: \"", configGetter, appsConfig + "->setUserEmail:Z",
                        "Lcom/appsflyer/internal/AFb1jSDK;->AFKeystoreWrapper:Ljava/lang/Boolean;",
                        "Lcom/appsflyer/internal/AFe1uSDK;->registerClient(Lcom/appsflyer/internal/AFe1sSDK;)V"]),
        .init(owner: appsOwner, name: "setDisableNetworkData", locals: 4, value: true, isStatic: false,
              markers: ["\"setDisableNetworkData: \"", configGetter, appsConfig + "->afWarnLog:Z"]),
        .init(owner: adsOwner, name: "setLocationTracking", locals: 2, value: false, isStatic: true,
              markers: [adsConfig + "->j:" + adsConfig, adsConfig + "->i:Ljava/lang/Object;",
                        adsConfig + "-><init>()V", adsConfig + "->c:Z"]),
        .init(owner: adsOwner, name: "setUserConsent", locals: 2, value: false, isStatic: true,
              markers: ["Lf0x;->d()" + adsConfig, adsConfig + "->i:Ljava/lang/Object;",
                        "Ljava/lang/Boolean;->valueOf(Z)Ljava/lang/Boolean;", adsConfig + "->a:Ljava/lang/Boolean;"])
    ]

    static let rules: [PrivacyProfile.Rule] = setters.map {
        .init(patch: $0.owner == appsOwner ? .yandexAppsFlyerPrivacy : ($0.name == "setLocationTracking" ? .yandexAdsLocation : .yandexAdsConsent),
              owner: $0.owner, signature: $0.name + "(Z)V", action: .yandexSDKPrivacy)
    } + [
        .init(patch: .yandexAppsFlyerPrivacy, owner: appsConfig, signature: "<init>()V", action: .yandexSDKPrivacy),
        .init(patch: .yandexAdsConsent, owner: adsConfig, signature: "<init>()V", action: .yandexSDKPrivacy)
    ]

    static func transform(owner: String, signature: String, isStatic: Bool, registers: String, code: [String]) -> [String]? {
        let reg = registers.trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = code.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let indices = lines.indices.filter { !lines[$0].isEmpty && !lines[$0].hasPrefix("#") &&
            !lines[$0].hasPrefix(".") && !lines[$0].hasPrefix(":") }
        var result = code
        if let setter = setters.first(where: { $0.owner == owner && signature == $0.name + "(Z)V" }) {
            let ins = isStatic ? 1 : 2
            guard setter.isStatic == isStatic,
                  [".locals \(setter.locals)", ".registers \(setter.locals + ins)"].contains(reg),
                  let first = indices.first,
                  setter.markers.allSatisfy({ marker in indices.contains { lines[$0].hasSuffix(marker) } }) else { return nil }
            if owner == adsOwner {
                let method: YandexCollectionStructure.Method = setter.name == "setUserConsent" ? .adsConsent : .adsLocation
                guard YandexCollectionStructure.matches(code, method: method) else { return nil }
            }
            let parameter = isStatic ? "p0" : "p1"
            let alias = "v\(setter.locals + ins - 1)"
            // Do not insert inside a try region or after a possible entry label.
            guard !lines[..<first].contains(where: { $0.hasPrefix(":") || $0.hasPrefix(".catch") }),
                  !indices.contains(where: {
                      lines[$0] == "const/4 " + parameter + ", 0x0" ||
                      lines[$0] == "const/4 " + parameter + ", 0x1" ||
                      lines[$0] == "const/4 " + alias + ", 0x0" ||
                      lines[$0] == "const/4 " + alias + ", 0x1"
                  }) else { return nil }
            result.insert("    const/4 " + parameter + (setter.value ? ", 0x1" : ", 0x0"), at: first)
            return result
        }
        guard !isStatic, signature == "<init>()V",
              !lines.contains(where: { $0.hasPrefix(":") || $0.hasPrefix(".catch") }),
              let last = indices.last else { return nil }
        if owner == appsConfig {
            guard [".locals 2", ".registers 3"].contains(reg) else { return nil }
            let normalized = indices.map { lines[$0].replacingOccurrences(of: #"\bv2\b"#, with: "p0", options: .regularExpression) }
            guard normalized == [
                "invoke-direct {p0}, Ljava/lang/Object;-><init>()V",
                "sget-object v0, Lcom/appsflyer/AFLogger$LogLevel;->NONE:Lcom/appsflyer/AFLogger$LogLevel;",
                "iput-object v0, p0, " + appsConfig + "->getInstance:Lcom/appsflyer/AFLogger$LogLevel;",
                "const-wide/16 v0, -0x1",
                "iput-wide v0, p0, " + appsConfig + "->getSdkVersion:J",
                "iput-wide v0, p0, " + appsConfig + "->setAndroidIdData:J",
                "const-wide/16 v0, 0x1388",
                "iput-wide v0, p0, " + appsConfig + "->setOaidData:J",
                "return-void"
            ] else { return nil }
            result.insert(contentsOf: [
                "    const/4 v0, 0x1",
                "    iput-boolean v0, p0, " + appsConfig + "->values:Z",
                "    iput-boolean v0, p0, " + appsConfig + "->setUserEmail:Z",
                "    iput-boolean v0, p0, " + appsConfig + "->afWarnLog:Z",
                "    const/4 v0, 0x0",
                "    iput-boolean v0, p0, " + appsConfig + "->afInfoLog:Z"
            ], at: last)
            return result
        }
        if owner == adsConfig {
            guard [".locals 1", ".registers 2"].contains(reg) else { return nil }
            let normalized = indices.map { lines[$0].replacingOccurrences(of: #"\bv1\b"#, with: "p0", options: .regularExpression) }
            guard normalized == [
                "invoke-direct {p0}, Ljava/lang/Object;-><init>()V",
                "const/4 v0, 0x1",
                "iput-boolean v0, p0, " + adsConfig + "->f:Z",
                "iput-boolean v0, p0, " + adsConfig + "->g:Z",
                "return-void"
            ] else { return nil }
            result.insert(contentsOf: [
                "    sget-object v0, Ljava/lang/Boolean;->FALSE:Ljava/lang/Boolean;",
                "    iput-object v0, p0, " + adsConfig + "->a:Ljava/lang/Boolean;"
            ], at: last)
            return result
        }
        return nil
    }
}
