import Foundation

/// Replaces exact framework API calls in Smali. Targeted package lookups and
/// calls outside known analytics SDKs are reported for manual inspection.
enum PrivacyCallSites {
    static let policyIDs: [Patch: String] = [
        .installedApps: "privacy:installed-apps",
        .deviceData: "privacy:device-data"
    ]

    private static let packageManager = "Landroid/content/pm/PackageManager;->"
    private static let myTrackerProvider = "Lcom/my/tracker/MyTrackerConfig$InstalledPackagesProvider;->getInstalledPackages()Ljava/util/List;"
    private static let installedMethods: Set<String> = ["getInstalledPackages", "getInstalledApplications", "getPackagesHoldingPermissions", "getPreferredPackages"]
    private static let packageProbes: Set<String> = [
        "getPackageInfo", "getApplicationInfo", "getPackagesForUid",
        "queryIntentActivities", "queryIntentServices", "queryBroadcastReceivers",
        "queryIntentContentProviders", "queryContentProviders"
    ]

    private static let secureID = "Landroid/provider/Settings$Secure;->getString(Landroid/content/ContentResolver;Ljava/lang/String;)Ljava/lang/String;"
    private static let profileFields: Set<String> = [
        "BOARD", "BRAND", "DEVICE", "DISPLAY", "FINGERPRINT", "HARDWARE",
        "ID", "MANUFACTURER", "MODEL", "PRODUCT", "SERIAL"
    ]
    private static let telephonyMethods: Set<String> = [
        "getDeviceId", "getImei", "getMeid", "getSubscriberId", "getSimSerialNumber", "getLine1Number"
    ]
    private static let advertisingIdentifiers: Set<String> = [
        "Lcom/google/android/gms/ads/identifier/AdvertisingIdClient$Info;->getId()Ljava/lang/String;",
        "Lcom/huawei/hms/ads/identifier/AdvertisingIdClient$Info;->getId()Ljava/lang/String;",
        "Lcom/google/android/gms/appset/AppSetIdInfo;->getId()Ljava/lang/String;",
        "Landroid/adservices/adid/AdId;->getAdId()Ljava/lang/String;"
    ]
    private static let analyticsOwners = [
        "Lio/appmetrica/analytics/", "Lcom/yandex/metrica/", "Lcom/my/tracker/",
        "Lcom/appsflyer/", "Lcom/huawei/hms/analytics/", "Lcom/google/firebase/crashlytics/",
        "Lcom/google/android/gms/measurement/", "Lcom/ironsource/adqualitysdk/",
        "Lcom/mbridge/msdk/config/component/info/provider/", "Lcom/my/target/"
    ]

    static func transform(_ source: String, selected: Set<Patch>, file: String, structuralOnly: Bool) -> (String, [Hit]) {
        let scanPackages = selected.contains(.installedApps) && (source.contains(packageManager) || source.contains(myTrackerProvider))
        let scanDevice = selected.contains(.deviceData) && (
            source.contains("Landroid/os/Build;->") || source.contains(secureID) ||
            source.contains("Landroid/telephony/TelephonyManager;->") ||
            source.contains("Landroid/net/wifi/WifiInfo;->") || source.contains("Landroid/bluetooth/BluetoothAdapter;->") ||
            source.contains("AdvertisingIdClient$Info;->getId(") || source.contains("AppSetIdInfo;->getId(") ||
            source.contains("Landroid/adservices/adid/AdId;->getAdId(")
        )
        guard scanPackages || scanDevice else { return (source, []) }

        let original = source.components(separatedBy: "\n")
        guard let classLine = original.first(where: { $0.hasPrefix(".class ") }),
              let owner = classLine.split(whereSeparator: \.isWhitespace).last else { return (source, []) }
        let telemetry = scanDevice && analyticsOwners.contains { owner.hasPrefix($0) }
        let lines = original.map { $0.trimmingCharacters(in: .whitespaces) }
        var updated = original
        var hits: [Hit] = []
        var method: Substring?
        var sites: [Patch: Int] = [:]

        func adjacentInstruction(_ index: Int, stride: Int) -> Int? {
            var next = index + stride
            while lines.indices.contains(next) {
                let instruction = lines[next]
                let debug = instruction.hasPrefix(".line ") || instruction.hasPrefix(".local ") ||
                    instruction.hasPrefix(".end local ") || instruction.hasPrefix(".restart local ") ||
                    instruction == ".prologue" || instruction == ".epilogue"
                if !instruction.isEmpty && !debug && !instruction.hasPrefix("#") { return next }
                next += stride
            }
            return nil
        }

        func record(_ patch: Patch, api: String, at index: Int, replacement: [String]? = nil, resultIndex: Int? = nil) {
            guard let method, let policy = policyIDs[patch] else { return }
            sites[patch, default: 0] += 1
            let target = "\(owner)->\(method) [\(sites[patch, default: 0])] · \(api)"
            let id = replacement.map { _ in policy + ":" + file + ":" + target }
            if id != nil || !structuralOnly { hits.append(Hit(patch: patch, file: file, target: target, ruleID: id)) }
            if let replacement {
                let indentation = original[index].prefix(while: \.isWhitespace)
                updated[index] = replacement.map { indentation + $0 }.joined(separator: "\n")
                if let resultIndex { updated[resultIndex] = "" }
            }
        }

        for (index, line) in lines.enumerated() {
            if line.hasPrefix(".method ") {
                method = line.split(whereSeparator: \.isWhitespace).last
                sites.removeAll(keepingCapacity: true)
            } else if line == ".end method" {
                method = nil
            }
            guard method != nil else { continue }

            if scanDevice, line.hasPrefix("sget-object "), let field = line.range(of: ", Landroid/os/Build;->"),
               let suffix = line[field.upperBound...].split(separator: ":").first, profileFields.contains(String(suffix)),
               line.hasSuffix(":Ljava/lang/String;") {
                let register = line.dropFirst("sget-object ".count)[..<field.lowerBound]
                record(.deviceData, api: String(line[field.upperBound...]), at: index,
                       replacement: telemetry ? ["const-string/jumbo \(register), \"\""] : nil)
                continue
            }
            guard line.hasPrefix("invoke-"), let separator = line.range(of: "}, ") else { continue }
            let api = line[separator.upperBound...]
            guard let arrow = api.range(of: "->"), let open = api.firstIndex(of: "("),
                  arrow.upperBound <= open else { continue }
            let name = String(api[arrow.upperBound..<open])
            let packageAPI = scanPackages && api.hasPrefix(packageManager)
            let bulk = (packageAPI && installedMethods.contains(name)) || (scanPackages && api == myTrackerProvider)
            let probe = packageAPI && packageProbes.contains(name)
            let device = scanDevice && isDeviceIdentifier(api, name: name)
            guard bulk || probe || device else { continue }
            let next = adjacentInstruction(index, stride: 1)
            let register = next.flatMap { lines[$0].hasPrefix("move-result-object ") ? String(lines[$0].dropFirst("move-result-object ".count)) : nil }

            if bulk && api.hasSuffix(")Ljava/util/List;") {
                let replacement = register.map {
                    ["new-instance \($0), Ljava/util/ArrayList;",
                     "invoke-direct/range {\($0) .. \($0)}, Ljava/util/ArrayList;-><init>()V"]
                }
                record(.installedApps, api: String(api), at: index, replacement: replacement, resultIndex: next)
            } else if probe {
                record(.installedApps, api: String(api), at: index)
            } else if device {
                let keyConfirmed = api != secureID || readsAndroidID(lines, before: adjacentInstruction(index, stride: -1), invocation: line)
                if keyConfirmed {
                    let replacement = telemetry ? register.map { ["const-string/jumbo \($0), \"\""] } : nil
                    record(.deviceData, api: api == secureID ? api + " [android_id]" : String(api), at: index,
                           replacement: replacement, resultIndex: next)
                }
            }
        }
        let changed = hits.contains { $0.ruleID != nil }
        return (changed ? updated.joined(separator: "\n") : source, hits)
    }

    private static func isDeviceIdentifier(_ api: Substring, name: String) -> Bool {
        guard api.hasSuffix(")Ljava/lang/String;") else { return false }
        return api == secureID || advertisingIdentifiers.contains(String(api)) ||
            (api.hasPrefix("Landroid/telephony/TelephonyManager;->") && telephonyMethods.contains(name)) ||
            (api.hasPrefix("Landroid/net/wifi/WifiInfo;->") && ["getMacAddress", "getSSID", "getBSSID"].contains(name)) ||
            api == "Landroid/os/Build;->getSerial()Ljava/lang/String;" ||
            api == "Landroid/bluetooth/BluetoothAdapter;->getAddress()Ljava/lang/String;"
    }

    private static func readsAndroidID(_ lines: [String], before: Int?, invocation: String) -> Bool {
        guard let before, let start = invocation.firstIndex(of: "{"), let end = invocation.firstIndex(of: "}"),
              let key = invocation[invocation.index(after: start)..<end].split(whereSeparator: { $0.isWhitespace || $0 == "," }).last else {
            return false
        }
        return lines[before] == "const-string " + key + ", \"android_id\"" ||
            lines[before] == "const-string/jumbo " + key + ", \"android_id\""
    }
}
