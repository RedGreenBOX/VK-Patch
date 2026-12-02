# VK-Patch Core API v1

Build on an already supported desktop host: `swift build --product VKPatchCoreABI`.
The C declarations are in `include/vkpatch_core.h`. The library is not a server.
The normal C ABI uses the desktop runtime. Android has a separate restricted
entry point with an app-private cache path; it cannot run APK modification.
The Swift API accepts a custom PatchRuntime.

Requests are UTF-8 JSON objects, e.g.:

```json
{"version":1,"operation":"profiles"}
{"version":1,"operation":"tools"}
{"version":1,"operation":"preview","input":"/path/input.apk"}
{"version":1,"operation":"selection","selection":{"package":"com.vkontakte.android","action":"recommended","selected":[]}}
{"version":1,"operation":"identify","input":"/path/input.apk"}
{"version":1,"operation":"run","run":{"input":"/path/input.apk","selected":["manifestPrivacy"],"tools":{"apktool":"/path/apktool","zipalign":"/path/zipalign","apksigner":"/path/apksigner","keytool":"/path/keytool"}}}
```

Omit output for analysis; set a new output path for modification. Optional
run fields use the same defaults and validation as Pipeline. Response has
version, ok, and either profiles, tools, identity, report, or error. A successful
run response may still report that an APK could not be published: inspect
the report. Progress events contain kind, step, total, message and optional
scanned/matches. Calls block until finished; frontends must dispatch them
off the UI thread. Optional cancellation uses a one-shot token created with
vkpatch_core_cancel_token_create and passed to vkpatch_core_execute_cancellable.
Cancel from another thread; keep the token alive until all calls have returned,
then free it once. Cancellation is cooperative at command and publication
boundaries, not immediate termination of a running subprocess or scanner.
A cancellation racing with final publication may arrive too late. Callback strings are
borrowed and the returned response is owned by the caller until freed using
vkpatch_core_free. Do not concurrently write the same output or signing key.

Selection actions are recommended, all, clear, and set (requires patch and enabled).
The core validates profile membership and applies the same mutually exclusive
choices as StudioSession. Preview includes at most one raster icon (base64, up to
2 MiB), identity and native-library availability. Cleanup sweeps only stale,
unlocked workspaces under the configured root.

Hosted clients may request `diagnose` to obtain the existing six ToolCheck
records (id, title, state, detail). A `notChecked` result is not a successful
execution. Run responses also include a `summary` object with the shared
compatibility decisions, signing lines and up to 500 diagnostic lines; the
original full structured report remains unchanged for export.

The report summary includes `universal` when using the existing universal audit.
Category labels and descriptions come from the core's catalog, not the frontend.
`approvedSHA` is present only for a complete applicable analysis. A subsequent
modification must explicitly choose available categories and pass this digest
as `approvedAdSHA`; the pipeline revalidates the input and selected rules.

Android can request native categories by `nativeOptionIDs` (adStories,
saluteFlag, brandedBanners, zvukFlags, commercialMarkers, navigationAds).
Unknown IDs and mixed raw/ID representations are rejected. Identity responses
include `knownBuild`; an analysis summary exposes `gisDynamicSHA` only when
the existing native audit is dynamically eligible. All prerequisites and exact
source validation remain enforced by the pipeline.

The report summary additionally contains compatibility cards: localized title,
structural status, counts, core-confirmed subset eligibility and applied state.
Each card contains at most 100 detail lines with a total count; the diagnostic
preview contains at most 500 lines with its total count. Export the original
report JSON for the complete data. Candidates are never marked as applied rules.
