import Foundation

/// Isolate VK Video's companion IPC when it is signed with a local key.
enum VKVideoIndependentInstall {
    static let ruleID = "manifest:vkvideo:independent-install"
    private static let accessData = "com.vkontakte.android.permission.ACCESS_DATA"
    private static let redirect = "com.vkontakte.android.permission.APP_REDIRECT"
    private static let permissions: Set<String> = [accessData, redirect]
    private static let endpoints = [
        "com.vk.companion.receiver.AccountInfoBroadcastReceiver": (tag: "receiver", permission: accessData),
        "com.vk.companion.provider.AccountInfoContentProvider": (tag: "provider", permission: accessData),
        "com.vk.appredirects.provider.AppRedirectContentProvider": (tag: "provider", permission: redirect),
        "com.vk.core.deviceid.contentprovider.DeviceIdContentProvider": (tag: "provider", permission: accessData)
    ]

    static func plan(_ input: Data) throws -> (updated: Data?, hits: [Hit]) {
        let identity = try APKInspector.parse(input)
        guard identity.profile == .video, identity.versionCode == VKVideo58126Profile.versionCode else { return (nil, []) }

        var declarations: [String: Range<Int>] = [:]
        var exports: [String: (value: Bool, attributeOffset: Int)] = [:]
        var supported = true
        let accessAttributes = ["permission", "readPermission", "writePermission"]
        _ = try APKInspector.parse(input) { node in
            let name = node.androidStrings["name"]
            if node.depth == 1, node.name == "permission", let name, permissions.contains(name) {
                let end = node.offset + node.size
                // A declaration is a leaf start element followed by its 24-byte end element.
                guard node.attributeCount == 2, node.androidIntegers["protectionLevel"] == 2,
                      declarations[name] == nil, end <= input.count - 24,
                      input[end] == 0x03, input[end + 1] == 0x01,
                      input[end + 4] == 24, input[end + 5] == 0, input[end + 6] == 0, input[end + 7] == 0 else {
                    supported = false
                    return
                }
                declarations[name] = node.offset..<(end + 24)
            }
            let guarded = accessAttributes.compactMap { node.androidStrings[$0] }.filter(permissions.contains)
            if let name, let endpoint = endpoints[name], node.depth == 2, node.parentName == "application" {
                guard node.name == endpoint.tag, node.androidStrings["permission"] == endpoint.permission,
                      guarded == [endpoint.permission], let exported = node.exported, exports[name] == nil else {
                    supported = false
                    return
                }
                exports[name] = exported
            } else if !guarded.isEmpty || accessAttributes.contains(where: { node.androidReferences[$0] != nil }) {
                supported = false
            }
        }
        guard supported, exports.count == endpoints.count else { return (nil, []) }
        let hit = Hit(patch: .videoIndependentInstall, file: "AndroidManifest.xml",
                      target: "Два объявления разрешений и четыре компонента обмена с ВКонтакте", ruleID: ruleID)
        if declarations.isEmpty && exports.values.allSatisfy({ !$0.value }) { return (nil, [hit]) }
        guard Set(declarations.keys) == permissions, exports.values.allSatisfy(\.value) else { return (nil, []) }

        var result = input
        for exported in exports.values {
            let attr = exported.attributeOffset
            // Write a typed false and clear any redundant raw value string.
            result.replaceSubrange((attr + 8)..<(attr + 12), with: [255, 255, 255, 255])
            result.replaceSubrange((attr + 16)..<(attr + 20), with: [0, 0, 0, 0])
        }
        for range in declarations.values.sorted(by: { $0.lowerBound > $1.lowerBound }) {
            result.removeSubrange(range)
        }
        var size = UInt32(result.count).littleEndian
        withUnsafeBytes(of: &size) { result.replaceSubrange(4..<8, with: $0) }
        let verification = try plan(result)
        guard verification.updated == nil, verification.hits == [hit] else {
            throw PatchError("Не удалось подтвердить изоляцию компонентов VK Видео.")
        }
        return (result, [hit])
    }
}
