# Shared core architecture

The existing macOS SwiftUI interface is retained. The SwiftPM library product
`PatchCore` now exports `StudioSession`, which owns APK input selection state,
analysis and build orchestration, diagnostics, journal, progress, preferences,
and report export. The frontend subclass observes changes and supplies native
file dialogs, image decoding and result reveal. No SwiftUI or AppKit is imported
by the session.

`StudioUpdateSession` owns the existing macOS-specific update transport and state.
It is guarded for macOS; Android and Windows release adapters are not implemented.

`AndroidDiagnosticsSession` owns desktop Android device selection, test orchestration, installation,
comparison and JSON export. The SwiftUI sheet retains native dialogs and presentation.

Next stages:
- Review remaining presentation-independent predicates and actions in the views.
- Abstract tool execution, workspace and preferences for other OS targets.
- Define a versioned C ABI with explicit ownership and asynchronous event delivery.
- Validate Android and Windows builds before implementing their native interfaces.

The macOS DMG pipeline and visual layout are intentionally unchanged.
