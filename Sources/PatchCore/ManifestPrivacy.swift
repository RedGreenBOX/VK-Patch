import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

enum ManifestPrivacy {
    static let uri = "http://schemas.android.com/apk/res/android"
    static let removedPermissions: Set<String> = [
        "com.google.android.gms.permission.AD_ID",
        "android.permission.ACCESS_ADSERVICES_AD_ID",
        "android.permission.QUERY_ALL_PACKAGES"
    ]
    static let values = [
        "firebase_analytics_collection_deactivated": "true",
        "firebase_crashlytics_collection_enabled": "false",
        "google_analytics_adid_collection_enabled": "false"
    ]
    static var ruleIDs: Set<String> {
        Set(values.keys.map { "manifest:metadata:" + $0 }).union(removedPermissions.map { "manifest:permission:" + $0 })
    }
    /// These are policy checks: an already-compliant manifest also passes.
    /// Preserve unrelated permissions, FCM registration, activities and providers.
    static func plan(_ original: XMLDocument) -> (updated: String?, hits: [Hit]) {
        guard let doc = try? XMLDocument(xmlString: original.xmlString, options: [.nodePreserveAll]),
              let root = doc.rootElement(), root.name == "manifest",
              let prefix = root.resolvePrefix(forNamespaceURI: uri), !prefix.isEmpty,
              root.elements(forName: "application").count == 1,
              let app = root.elements(forName: "application").first else { return (nil, []) }
        func attr(_ node: XMLElement, _ name: String) -> String? { node.attribute(forLocalName: name, uri: uri)?.stringValue }
        func set(_ node: XMLElement, _ name: String, _ value: String) -> Bool {
            if let existing = node.attribute(forLocalName: name, uri: uri) {
                existing.stringValue = value
            } else if let a = XMLNode.attribute(withName: prefix + ":" + name, uri: uri, stringValue: value) as? XMLNode {
                node.addAttribute(a)
            } else { return false }
            return true
        }
        let nodes = app.elements(forName: "meta-data")
        guard values.keys.allSatisfy({ key in nodes.filter { attr($0, "name") == key }.count <= 1 }) else { return (nil, []) }
        var hits: [Hit] = [], changed = false
        func hit(_ id: String, _ target: String) {
            hits.append(Hit(patch: .manifestPrivacy, file: "AndroidManifest.xml", target: target, ruleID: id))
        }
        let permissions = (root.children ?? []).compactMap { $0 as? XMLElement }.filter {
            ["uses-permission", "uses-permission-sdk-23", "uses-permission-sdk-m"].contains($0.name ?? "") && (attr($0, "name").map(removedPermissions.contains) ?? false)
        }
        for node in permissions { node.detach(); changed = true }
        for permission in removedPermissions.sorted() {
            hit("manifest:permission:" + permission, permission + " — absent")
        }
        for (key, value) in values.sorted(by: { $0.key < $1.key }) {
            let existing = nodes.first { attr($0, "name") == key }
            let node = existing ?? XMLElement(name: "meta-data")
            if existing == nil {
                guard set(node, "name", key) else { return (nil, []) }
                app.addChild(node); changed = true
            }
            if let resource = node.attribute(forLocalName: "resource", uri: uri) { resource.detach(); changed = true }
            if attr(node, "value") != value {
                guard set(node, "value", value) else { return (nil, []) }
                changed = true
            }
            hit("manifest:metadata:" + key, key + "=" + value)
        }
        return (changed ? doc.xmlString : nil, hits)
    }
}
