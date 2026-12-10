# VK Patch Studio — Android ARM64

Native Kotlin + Jetpack Compose smartphone frontend. The source of truth for
APK identity and the patch catalog is the existing Swift PatchCore library.
The blue/violet/cyan palette, wordmark, workspace surface, source selector,
preset names, journal and primary action layout follow the existing macOS UI;
the workspace scrolls vertically and the action row remains at the bottom.

## Current development slice

- Read-only APK/APKS identification and catalog from the native core through JNI.
- Android system document picker, bounded private input copy, no broad storage permission.
- Shared core selection policy, application icons from Swift, full session journal,
  native log export and persisted appearance/journal preferences.
- Five matching settings sections; real appearance, journal, core diagnostics and
  stale workspace cleanup actions. Unsupported processing options are clearly labeled.
- Experimental modification and signing are wired to the common pipeline.
  The UI offers export only after the core publishes a verified private output.
  Full settings, update indicator, advanced options and device verification remain.
- No server or duplicated APK parsing or rule catalog. Optional update checks use the Internet.

## Build

On Linux with Swift 6.4.3, the matching Android Swift SDK, NDK r30, JDK 17,
Android SDK 36 and Gradle 8.13:

```sh
bash scripts/build-android-native.sh
cd android
gradle :app:assembleDebug
```

CI builds and tests the Android APK on main and uploads an Actions artifact.
With release signing configured and automatic publication enabled, it also
updates the separate [android-dev prerelease](https://github.com/RedGreenBOX/VK-Patch/releases/tag/android-dev).
An assembled APK is not proof of on-device execution.

## Mobile tool runtime

The new Android host ABI invokes only explicitly advertised tools. ZIP verification
checks every entry's decompressed size and CRC, and split packaging uses stored
entries. No desktop process, shell, or third-party ZIP binary is needed. The
CRC action is not an APK signature or safety check. All six tool IDs have mobile implementations. Full modification remains experimental until integration tests and device verification pass.

## Experimental mobile DEX adapter

The mobile host implements Apktool's restricted raw-resource decode/build contract
using Google's Smali/Baksmali 3.0.9, compiled into the Android app (Apache-2.0;
https://github.com/google/smali/tree/3.0.9). This is not a full port of Apktool.
DEX files are processed sequentially with adaptive class-worker limits and a
per-DEX heap-based limit; raw ZIP entries retain their compression method and
content unless the Swift engine changes them. Unexpected DEX format changes
and unsafe paths fail closed. AAPT2 is deliberately not invoked. Desktop
Apktool 3.0.3 remains unchanged. Rebuilding does not produce a signed or aligned
APK; the existing core verification and signing stages remain required.

The experimental Analyze APK action calls the shared Swift pipeline with no
output path, receives actual stage/progress events, and exports its JSON report.
No APK is modified. Runtime/CI and device compatibility have not yet been verified.

## Mobile ZIP alignment

The host implements `zipalign -P 16 -f 4 input output` and read-only
`zipalign -c -P 16 4 input`. Stored .so entries align to 16384 bytes; other
stored entries to 4 bytes. Compressed payloads and descriptors are copied
verbatim, local padding is added as an Android alignment extra field, and
central-directory offsets are rewritten. ZIP64, ambiguous headers and
unsupported gaps fail closed. An existing recognized APK signing block is
removed only when producing a new unsigned output for the later signing stage;
verification never modifies a file. CRC and alignment are checked on output.
This does not change ELF segment alignment inside shared libraries.

## Mobile APK signing

Google apksig 8.13.2 is linked directly; no desktop JAR launcher or shell.
The host reads only the application's private PKCS12 key (alias vkpatch),
signs a new output with schemes v1/v2/v3 and verifies the output against the
signing certificate, CRC and ZIP alignment. Verification derives minimum SDK
from the real manifest and requires a cryptographically verified result.
Certificate SHA-256 lines match the common core's existing audit contract.
The local certificate is not the original developer certificate.

## Local signing key

The host generates an RSA-2048 key using JCA and a self-signed X.509 certificate
using Bouncy Castle certificate builders, without registering a replacement
security provider. PKCS12 files are created exclusively with owner-only
permissions; the shared pipeline publishes the temporary key to its fixed
private location. Existing keys are reused, never silently replaced. The
fixed compatibility password is not a security boundary: isolation relies on
Android app-private storage (backup disabled), not hardware-backed KeyStore.
Clearing app data or uninstalling can permanently remove the local key.

## Experimental end-to-end processing

The existing Analyze/Modify buttons call the same Swift pipeline. Modify uses
an exclusive randomly named private cache destination with the original APK/APKS
extension. Export is offered only after a successful core response and a
published output file. The document picker creates a separate destination;
export cannot target the selected source URI. The original developer signature
is not preserved. No installation is performed automatically. The new path
is implemented in source but has not passed CI or on-device verification.

## Fast tool validation without Android SDK

On a host with JDK 17 and Gradle 8.13, run:

```sh
gradle -p android/tools-check test
```

This standalone build uses the same production Kotlin source files and shared
library versions as the app. It exercises ZIP/CRC, alignment, Smali round-trip,
APK signing and private-key generation without building JNI or downloading a
Swift Android SDK. It is the first validation step in Android CI. It does not
replace Android compilation or on-device validation. If all hosted workflows
fail before their first step with no runner, inspect the Actions run summary
and organization billing/budgets or Actions restrictions before retrying.

Settings now include a persisted automatic or manual worker limit, device CPU/RAM
metrics, core-provided component diagnostics and expandable report details.
The compatible-only action uses the core's own eligibility decision and requests
a fresh verified run. Desktop-only Finder and custom executable paths are not
emulated. The UI remains experimental until built and tested on a device.

The universal privacy audit screen is available for standalone APKs, including
unknown packages. Category choices and SHA-256 approval originate from the core
analysis; modification requires an applicable report and a nonempty selection.
The marker-cleanup category is selected separately. Split packages remain
excluded from this experimental mode, matching the desktop pipeline.

The 2GIS advanced panel mirrors the desktop ARM64, native category and nested
music SDK controls. Availability is based on the shared preview and native
audit, dynamic mode needs a confirmed digest, and the final request uses the
core's existing strict validation. Options are transient per input. Android
compatibility of these experimental modifications is still unverified.

The smartphone report view presents expandable compatibility cards, problem
filtering and search within bounded previews. Full JSON export remains available.
The fixed footer shows the completed/remaining stages and percentage; the journal
shows file/match counts, elapsed monotonic time and provides copy/export actions.
Large journals are exported rather than truncated to fit clipboard IPC limits.

## Android diagnostics on the phone

The native diagnostics dialog reads installed version and signing-certificate
metadata for the five supported packages using scoped package visibility.
It can open the installed app and record explicit manual test outcomes, compare
original/candidate snapshots and export JSON. It never uninstalls or replaces
apps. Results are in-memory for the dialog session. This is not the desktop ADB
report format: other processes' logcat, CPU, PSS, ANR and traffic are unavailable
without additional privileges and are not fabricated.

## Android update preparation

The version dialog opens the public repository's release page in the user's
browser. An explicitly selected APK is copied into private cache and checked
for package identity, increasing versionCode, a verified APK signature and
exact equality of the installed signing certificates. Installation is handed
to the system installer only after explicit user action; no silent updates
or embedded token. The optional GitHub download is described below. Debug build numbers follow CI
run numbers. A persistent release signing key and publication of Android
release assets are still required for a usable automatic update channel.

## Persistent Android release signing

A push to main publishes a persistently signed Android release when
repository variable `VKPATCH_ANDROID_AUTO_PUBLISH=true` is set. Manual
`workflow_dispatch` with `publish=true` also signs and publishes. Without
either condition, CI uploads a debug artifact only. The separate
`android-dev` prerelease does not modify macOS `dev`.
Create a persistent PKCS12 key on a trusted machine, back it up offline and set
repository Actions secrets `VKPATCH_ANDROID_KEYSTORE_B64`,
`VKPATCH_ANDROID_STORE_PASSWORD`, `VKPATCH_ANDROID_KEY_PASSWORD`; variables
`VKPATCH_ANDROID_KEY_ALIAS` and `VKPATCH_ANDROID_CERT_SHA256` (64 lowercase hex
characters, no colons). The signing script fails if any input is missing, checks
the actual certificate against the pinned fingerprint and verifies alignment.
The private key must never be committed. A fresh key is not generated in CI.
For first-time configuration only, run `bash scripts/setup-android-release-key.sh`
on a trusted computer with JDK, OpenSSL and an authenticated GitHub CLI.
It creates a private local backup, uploads the signing secrets and certificate
pin, and enables auto-publication only after those steps succeed. It refuses to
overwrite an existing key configuration. If interrupted, retain the backup and
finish configuring the same key manually; never generate a replacement.
After setup, run the workflow manually with publish=true, or push a relevant
change to main. The certificate pin is recorded in release notes; later
publication rejects a changed pin.
Use the same signing identity for all updates; debug APKs cannot migrate in
place to a different signing certificate. This is separate from the local key
used for patching third-party APKs.

The update dialog supports a user-initiated check and download of `android-dev`
through GitHub REST. The current public repository needs no token. Private repositories require a fine-grained token scoped
to this repository with Contents read permission (entered locally in the app,
not chat). No token is committed, persisted or forwarded to redirected hosts.
The shared Swift parser verifies the tag, unique uploaded asset, build, size and
matching SHA-256 metadata; the download checks actual byte count and hash. The
system installer still requires explicit confirmation after package, version and
certificate checks. Manual file selection remains available. Network access is
only needed for this optional update feature, not patch processing.

Review hardening: native read operations now restrict APK paths to the private
cache just like hosted processing; Smali assembly uses the explicit worker limit.
Disabling a 2GIS parent option clears its dependent choices; changing a patch
selection invalidates a prior dynamic analysis. The pipeline's own strict source
checks remain mandatory.

The main settings include persisted save-prompt and compatible-only preferences.
Strict processing remains the default; the footer offers an explicit strict
run even when compatible-only is selected. Android SAF cannot safely emulate
macOS saving beside an arbitrary source URI; verified results use a separate
system document picker. Dismissing that picker retains the verified cache file.

## Android UI and app icon

The installed app includes the same shield/check visual identity as macOS, with an
adaptive launcher icon and Android 13 monochrome layer. The UI follows the chosen
system/light/dark appearance including system bar icon contrast. APK previews use
the shared core icon first, then Android archive resources for standalone APKs;
a missing icon does not prevent import. The source can be closed without deleting
the original document. CI checks compiled launcher resources, manifest activity,
APK signature, ZIP alignment and CRC before publishing. Device UI and full APK
processing still require an ARM64 Android phone test.

## Android CPU and component diagnostics

The CPU count is the runtime's available logical processor count, not the selected worker limit. Swift caps scan workers by physical RAM (4/8/12), and the embedded Smali adapter further bounds workers by Java heap headroom and DEX size. The journal reports the actual DEX worker count. ART and Zipalign run isolated functional probes. AAPT2 is explicitly not required: resources remain binary and no AAPT2 binary is bundled. Other embedded tool version checks do not prove full processing.

## Mobile diagnostics and development distribution

Android diagnostics run seven functional checks: Swift/JNI catalog, ART/JCA,
Smali/Baksmali/dexlib2 and resource preservation, ZIP/CRC/APKS, alignment,
RSA/PKCS12/Bouncy Castle, and Google apksig. No desktop-only components appear
in the check list; temporary signing keys and fixtures are deleted. This is not
full processing of a third-party APK. Without configured persistent signing,
CI publishes the verified debug APK to the separate rolling `android-dev-debug`
prerelease. CI debug certificates can change; in-place installation is not
guaranteed. The in-app updater continues to use only the persistently signed
`android-dev` channel. Do not uninstall the existing app merely to bypass a
certificate mismatch: private signing keys and settings can be lost.

## Read-only Android analysis

For standard profile analysis except 2GIS, the full ZIP CRC check still runs,
then only DEX partitions and the binary manifest are extracted. Opaque resources
are not written; the analysis-only project cannot be rebuilt. 2GIS and universal
privacy audits retain the full extraction because they inspect native/resource
files. DEX decode and rebuild report progress during the mobile host call.
Standalone modification reports source and result certificate fingerprints;
ADB installation reports known package-manager conflict codes without deleting data.

## Android journal

The main screen contains a compact latest-message preview and a persistent journal button. The full-screen journal uses a single lazy viewport, stable line IDs, timestamp and severity formatting, filtering, search, selectable text, font size and full-log export. Manual touch pauses following; an explicit jump to the end resumes it during processing. New messages are highlighted instead of starting scroll animations. Completion does not request another scroll. UI behavior still requires device verification.

## Welcome and workspace

Before importing an APK the app shows a centered welcome card, without unavailable patch presets, an empty journal or disabled processing actions. Successful recognition transitions into the workspace with a 320 ms fade/slide; closing the source returns to welcome. The workspace journal has its own bounded scroll area outside the modifications scroll, collapses with a size/fade transition and preserves scroll state. Full-screen journal remains available. Press feedback and new-line highlight use short animations; Compose respects the platform animator duration scale. No animation moves the log while manually reviewing it.

## Shared journal and native host errors

The embedded and expanded log share one viewport, filter, search and pause state. Tabs are visible in both views; the footer is a separate measured column. Small windows use the compact journal entry rather than a minimum-height panel that can crowd the footer. Host request validation now returns explicit error codes instead of null, resolves the private output parent, and checks the hosted JNI path with a synthetic request and a real tool-version callback in diagnostics. A fatal native process crash cannot be converted into a normal response; real-device modification remains a separate validation step.

The on-device JNI diagnostic additionally runs an artificial two-entry APK through the standard analysis and modification pipeline, with an isolated throwaway signing directory. It verifies all processing stages, the resulting signature and the expected DEX change. The fixture is never installed. This diagnostic is run by the app on ARM64; JVM unit tests verify fixture creation, not the native pipeline itself. The installed build number is shown in the header to distinguish old APKs from a new release.
