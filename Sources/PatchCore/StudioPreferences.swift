import Foundation

public struct StudioPreferences: Codable, Equatable, Sendable {
    public enum Appearance: String, Codable, CaseIterable, Sendable { case system, light, dark }
    public enum Destination: String, Codable, CaseIterable, Sendable { case besideSource, ask }
    public var appearance: Appearance = .system
    public var destination: Destination = .besideSource
    public var revealResult = false
    public var followJournal = true
    public var animateJournal = true
    public var journalTimestamps = true
    /// Zero means automatic. This is a limit, not a promise of CPU utilization.
    public var workers = 0
    /// Nil resolves the current bundle at runtime, avoiding stale translocation
    /// paths after an update or a move to Applications.
    public var customTools: Tools? = nil

    public init() {}
    static let storageKey = "VKPatchStudio.preferences.v1"
    public var effectiveWorkers: Int {
        ScanConcurrency.workers(requested: workers == 0 ? nil : workers)
    }
    public var tools: Tools { customTools ?? Tools.discover() }

    public static func load(defaults: UserDefaults = .standard) -> StudioPreferences {
        guard let data = defaults.data(forKey: storageKey),
              var settings = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        if ![0, 1, 2, 4, 8, 12].contains(settings.workers) { settings.workers = 0 }
        return settings
    }
    public func save(defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.storageKey) }
    }
}
