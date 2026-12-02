import Foundation

/// Shared selection policy for every native frontend.
public enum StudioPatchSelection {
    public static func setting(_ patch: Patch, enabled: Bool, in current: Set<Patch>) -> Set<Patch> {
        var result = current
        if enabled {
            if patch == .vkOldDesign { result.remove(.vkNewDesign) }
            if patch == .vkNewDesign { result.remove(.vkOldDesign) }
            result.insert(patch)
        } else { result.remove(patch) }
        return result
    }
}
