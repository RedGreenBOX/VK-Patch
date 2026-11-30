import Foundation

/// A viewport is moved only for an explicit jump or new live output while
/// following. Completion, ordinary redraws and selection never trigger a jump.
public enum JournalViewportPolicy {
    public static func shouldRevealTail(explicitJump: Bool, active: Bool, following: Bool,
                                        hasSelection: Bool, appended: Bool, resumed: Bool) -> Bool {
        explicitJump || (active && following && !hasSelection && (appended || resumed))
    }

    /// The journal is append-only within an operation; filters preserve order.
    /// A changed first/last prefix record identifies a reset or new operation.
    public static func canAppend(previousCount: Int, first: JournalLine?, last: JournalLine?,
                                 to lines: [JournalLine], sameStyle: Bool) -> Bool {
        guard sameStyle, previousCount >= 0, lines.count >= previousCount else { return false }
        if previousCount == 0 { return true }
        return lines.first == first && lines[previousCount - 1] == last
    }
}
