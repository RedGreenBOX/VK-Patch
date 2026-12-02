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
- The main selection actions, mutual exclusion of design patches, settings reset,
  custom tool paths and cleanup now live in StudioSession rather than SwiftUI.
- PatchRuntime injects the command runner, ZIP paths and signing-key location
  into APK/APKS processing. DesktopCommandRunner preserves existing subprocess semantics.
- Extend runtime injection to previews, diagnostics and workspace/locking.
- Abstract tool execution, workspace and preferences for other OS targets.
- Define a versioned C ABI with explicit ownership and asynchronous event delivery.
- Validate Android and Windows builds before implementing their native interfaces.

The macOS DMG pipeline and visual layout are intentionally unchanged.
