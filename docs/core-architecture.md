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
- Runtime injection now covers preview and tool diagnostics, the workspace root,
  executable availability and signing-key location. StudioSession accepts isolated
  preferences or a caller-provided UserDefaults store.
- CoreAPI v1 and the dynamic VKPatchCoreABI product provide JSON identify,
  profiles and run calls, with synchronous progress callbacks and explicit ownership.
  See docs/core-api-v1.md.
- PatchWorkspaceProvider separates secure workspace leases from core processing.
  Existing POSIX ownership and lock checks remain unchanged; unsupported hosts
  fail closed unless a secure provider is supplied.
- Cooperative cancellation is available through PatchCancellation and the
  optional cancellable C ABI entry point. The current GUI is unchanged.
- APKEntryStream reads ZIP32 stored/deflated entries directly via zlib with
  bounded blocks, literal name lookup, local-header validation and CRC32.
  The full pipeline still uses external ZIP tools for archive-wide checks and packing.
- APKEntryMapping retains the POSIX unlinked mmap path, adds a Win32 exclusive
  delete-on-close file and read-only mapping backend, and recognizes Bionic.
  The mapping writer enforces the declared length before each write. Android and
  Windows execution of this code still needs target-platform tests.
- PatchToolchain centralizes discovery, Java preflight, AAPT2 lookup and rebuild
  command selection. ConfiguredToolchain supports app-defined identifiers and a
  matching injected runner. Windows discovery accepts real executable launchers;
  JavaToolRunner supplies explicit JAR routing for desktop Java without invoking
  a shell. Android has no default subprocess runner. The C ABI still uses the
  default desktop runtime; host-injected toolchains are currently a Swift API.
- Still required: native Android/Windows runners and secure workspace implementations,
  tool discovery, update/install adapters, JNI and C# wrappers.
- The separate core-portability workflow attempts Android ARM64 cross-compilation
  with Swift 6.4.3 / NDK r30 and Windows x64 DLL compilation and C ABI smoke test.
  These checks are independent of macOS DMG publication. They do not prove
  Android on-device execution or APK patching on either new platform.

The macOS DMG pipeline and visual layout are intentionally unchanged.
