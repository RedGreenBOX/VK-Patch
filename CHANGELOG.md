# 0.138.0

- Skip definite non-directive ASCII lines before declaration tokenization, retaining Unicode fallback and original parsers.
- Traverse declaration lines without a full line array and sort only changed common methods. Reduce transient member token allocations. Regression fixtures added; existing matching and modification rules unchanged; CI deferred, performance not measured.

# 0.137.0

- Route six specialized DEX inventory, resource-reference and verification passes through the common exact-size DEX reader with file-backed large entries.
- Centralize mapping threshold selection and improve temporary-file cleanup on early failure. Add boundary and invalid metadata regression fixtures. Preserve existing limits and modification rules; CI deferred, performance not measured.

# 0.136.0

- Use exact-size DEX entry reading in universal inventory, resource and final structure diagnostics; map larger decompressed DEX buffers read-only from private unlinked temporary files.
- Retain small-entry in-memory reads, original size and integrity checks, and independent final verification. Add mapping lifecycle regression fixtures. CI deferred; performance not measured.

# 0.135.0

- Unify bounded sequential APK/APKS extraction with 64 KiB blocks, exact APKS sizes and pipe cleanup before waiting on errors.
- Bound error diagnostic log reads while retaining parallel success-output capture optimization and live output. Regression fixtures added; CI deferred, performance not measured.

# 0.134.0

- Use source-backed method slices for body planning; reuse file metadata keys and SDK definition sets.
- Release completed Smali working indexes before DEX analysis and avoid a temporary sorted file array. Preserve pre-write validation. Regression fixtures added; CI deferred, performance not measured.

# 0.133.0

- Release completed SDK scan working indexes and reuse the final report on repeated finish calls.
- Skip normalized body capture only for methods excluded by a complete plan from both comparisons; retain exact local-edit diagnostics. Avoid temporary full declaration sets and release source snapshots after final verification. Regression fixtures added; CI deferred, performance not measured.

# 0.132.0

- Integrate full matched JNI owner sets and native ELF/ABI coverage into SDK reachability using existing reports; retain native cleanup blocker. Add regression fixtures; CI deferred.

# 0.131.0

- Share sequential source DEX buffers between existing resource and structural SDK audits; complete unread entries through the original bounded fallback.
- Keep independent failure states and final APK verification, report shared/separate reads. No persistent DEX cache or new modification rules. Regression fixtures added; CI deferred.

# 0.130.0

- Share bounded per-DEX prototype decoding and lazily materialized code words among existing visitors; cache exhaustion falls back to normal decoding.
- Reuse validated ZIP inventories within unsigned and signed verification stages. Keep all independent integrity checks. Regression fixtures added; CI deferred, performance not benchmarked.

# 0.129.0

- Validate array-data literal widths and compare exact ephemeral source array words against original DEX before signed-body comparison; exclude raw values from serialized reports.
- Include source words in metadata budget and add regression fixtures. CI deferred.

# 0.128.0

- Extend local edit diagnostics to supported packed/sparse switch and numeric array payloads, with exact normalized array bytes and case targets.
- Reconcile only unreferenced single alignment NOPs at source-anchored payload positions; preserve flow metadata and shared plan budget. Regression fixtures added; CI deferred.

# 0.127.0

- Extend bounded raster admission to single-scan baseline JPEG, validated Android npTc nine-patch chunks and static extended WebP with constrained alpha/canvas validation. Reject unknown metadata, animation and unsupported variants.
- Preserve macOS decoding gate, exact payload preservation and native blockers. Add structural regression fixtures; CI deferred.

# 0.126.0

- Extend existing local DEX edit diagnostics to supported conditional/backward branches and exact exception regions, preserving normalized flow metadata in original/signed body comparisons.
- Exclude unsupported payloads and mismatched source flow, bound metadata, report flow coverage. Regression fixtures added; no new modification rules; CI deferred.

# 0.125.0

- Allow a narrow subset of static PNG and simple WebP drawable/mipmap payloads in isolated SDK class pruning, with bounded container validation and macOS ImageIO decoding checks.
- Reject unknown chunks, trailing bytes, animation and native payloads; retain exact byte preservation and reference checks. Add container regression fixtures; CI deferred.

# 0.124.0

- Compare normalized bodies for narrowly scoped existing optional SDK call-to-nop edits at exact instruction positions; preserve all other normalized instructions in the comparison.
- Report matches, mismatches and unsupported cases using existing bounded storage. No new modification rules or publication gates. Regression fixtures added; CI deferred.

# 0.123.0

- Extend isolated SDK class pruning to a bounded allowlist of compiled XML resources and a validated resource table. Protect candidate groups on simple-name matches and incomplete evidence; keep raw/assets/native and other payloads blocked.
- Verify exact payload inventory and byte equality of retained resources after rebuild and signing. Add regression fixtures; CI deferred.

# 0.122.0

- Extend universal normalized DEX body review to 2048 words per body without changing the existing MAX default.
- Store lossless varint-encoded records with bounded per-body storage, total storage and attempted-word budget; report coverage and record bytes. Regression fixtures added; CI deferred.

# 0.121.0

- Unify existing SDK cleanup evidence in a fail-closed preliminary gate, using exact watched batch owners and symbolic/resolved DEX references rather than samples. Preserve the narrow cleanup policy and independent final checks.
- Aggregate group ID counts in one inventory traversal; skip redundant original-Smali cleanup pass when no group qualifies. Add regression fixtures; CI deferred, performance unmeasured.

# 0.120.0

- Reuse the existing normalized short-body decoder for universal APK diagnostics; compare original and signed common code methods outside the exact changed-Smali method plan.
- Report matches, mismatches and unavailable bodies with bounded storage; no new publication gate or modification rules. Regression fixtures added; CI deferred.

# 0.119.0

- Extend DEX dispatch diagnostics with all standard field read/write opcodes, validated field IDs, inherited field candidates and bounded class-super resolution. Keep interface default and external cases unresolved.
- Share instruction decoding and report coverage; no new deletion authorization. Add regression fixtures; CI deferred.

# 0.118.0

- Expand diagnostic MAX non-target bodies to 512 code units and 256 registers; normalize equivalent arithmetic /2addr encodings with wide operand guards.
- Store exact length-delimited binary records instead of retained instruction object graphs, separately cap retained record/key bytes and expose record size in diagnostics. Preserve existing reference and payload limits, strict target checks and all modification rules.
- Add regression fixtures and independently count preliminary source coverage. No rebuilt APK or runtime verification.

# 0.117.0

- Verify exact generated SDK privacy setter helper bodies, register layout, catalogued boolean argument, target and return; reject malformed new helpers before publication.
- Reject confirmed SDK invoke-count discrepancies while retaining explicit incomplete-coverage diagnostics. No new modification rules. Regression fixtures added; CI deferred.

# 0.116.0

- Extend non-target MAX diagnostics with bounded packed/sparse switch payloads, array data and up to eight exception regions; compare normalized keys/targets and handler types, reject malformed or ambiguous tables.
- Preserve strict target verification; account payload and exception inventory separately. Add four synthetic regression tests. Independently estimate preliminary source coverage; no rebuilt APK or runtime validation. CI deferred.

# 0.115.0

- Add bounded DEX class-hierarchy dispatch review with exact method descriptors, interface receivers, possible inherited/overridden SDK declarations and abstract/nonabstract distinction. Resolve symbolic invoke targets outside the optional SDK catalog in this diagnostic path only.
- Report coverage and unresolved runtime limitations; no deletion authorization. Add regression fixtures; CI deferred.

# 0.114.0

- Reconcile planned optional SDK call deltas against bounded exact original/signed DEX inventories; normalize range encoding, retain mismatch examples, report incomplete coverage explicitly.
- Resolve SDK owners from the exact rule catalog. Diagnostic only; no new modification rules or publication gates. Regression fixtures added; CI deferred.

# 0.113.0

- Add bounded source-level SDK method/field inventory with exact overload signatures, same-class/external lexical references, unresolved name protection and coverage reporting. Review only.
- Fix conflicting DEX publication checks in exclusive SDK class cleanup; retain full specialized declaration verification and reject combined member deltas. Add regression fixtures; CI deferred.

# 0.112.0

- Decode standard DEX instruction boundaries and report exact catalogued optional SDK invoke edges, including range forms and payload skipping; track unsupported bodies and dynamic invokes.
- Attach original and signed APK call diagnostics to declaration verification. No new modification rules; regression fixtures added, CI deferred.

# 0.111.0

- Extend non-target MAX diagnostics to 128 code units and 1.25 million retained instructions. Decode bounded DEX MUTF-8 losslessly to exact UTF-16 tokens, including Java NUL and surrogate code units, without exporting strings.
- Support array-length and normalized filled-new-array/range only in diagnostic bodies. Add regression tests; preserve strict targeted checks and all existing modification rules.
- Independently count source preliminary coverage; no rebuilt APK or runtime verification. CI deferred.

# 0.110.0

- Extend experimental SDK cleanup to strictly inert final utility classes with primitive constants and trivial private methods, retaining exact original reference and archive gates.
- Require exclusive cleanup selection; compare full retained DEX class/member declarations before and after signing, reject unexpected types/flags/void stubs. Add regression fixtures; CI deferred.

# 0.109.0

- Fix SDK member ID filter for universal DEX inventory, keeping the previous preset default.
- Compare original and signed universal APK declarations against the exact planned method delta and existing marker removals; preserve fields, class shapes and flags. Reject unexpected structural changes. Add regression fixtures; CI deferred.

# 0.108.0

- Add opt-in experimental removal of empty SDK marker interfaces, limited to whole DEX-reviewed groups in APKs without extra payloads, original Smali/manifest checks and dynamic API blockers.
- Verify exact DEX class sets and absence of removed types before and after signing; preserve resources. Add regression fixtures. CI deferred; no runtime guarantee.

# 0.107.0

- Independently compare original DEX definitions against the Smali inventory and report type/member-name IDs, including cross-DEX records for listed SDK review batches.
- Keep analysis diagnostic, bound inventory size, add regression fixtures. No new deletion rules; CI deferred.

# 0.106.0

- Explain retained SDK definitions with deterministic bounded shortest root paths and independent reachability consistency checks.
- Include concrete outgoing retained-dependency examples in the existing diagnostic cleanup batches. Add regression fixtures; CI deferred, no new deletion rules.

# 0.105.0

- Extend SDK cleanup review with bounded, deterministic blocker witnesses for retained-class references and unresolved definitions.
- Show simultaneous coverage, dynamic-reference and size blockers without double-counting groups. No class removal; regression fixture added, CI deferred.

# 0.104.0

- Expand MAX non-target diagnostic body comparison to 64 code units; support exact bounded ASCII DEX strings without exposing values, normalize equivalent move/const/wide/invoke encodings.
- Preserve strict target verification and existing inventory limits. Add regression tests and independent source coverage estimate (not a rebuild result). No new patches or Android verification.

# 0.103.0

- Add bounded cleanup-batch review of weakly connected unprotected SDK classes, including singleton and acyclic groups; reject incoming retained edges, unresolved references, incomplete binary coverage and dynamic loading indicators.
- Report complete bounded batch members, blocked groups, outgoing references and Smali bytes; review only, no deletion. Add regression fixtures; CI deferred.

# 0.102.0

- Group the existing lexical SDK dependency graph using bounded iterative strongly connected components; report reachability, roots, incoming/outgoing/internal edges and unresolved references.
- Keep candidate grouping diagnostic only; suppress review eligibility on incomplete coverage or external dynamic APIs. Add regression fixtures; CI deferred.

# 0.101.0

- Generalize resource table inventory with named SDK prefixes and dense/sparse/offset16/compact entries, validate overlapping ranges.
- Protect named resources via original DEX numeric/name matches, planned manifest, all other APK payloads, typed XML and transitive table references. Bound scanning and suppress candidates on incomplete coverage.
- Report review-only file counts and uncompressed bytes. Add regression fixtures; no removal, CI deferred.

# 0.100.0

- Add bounded normalized short non-target DEX body comparison for MAX; report equal/different/unavailable bodies and explicit coverage limits.
- Keep existing strict target/declaration checks unchanged; diagnostic only for unselected bodies. Add regression tests and independent source instruction-width inventory. No runtime verification.

# 0.99.0

- Add bounded binary method-name review for already inert telemetry methods: ASCII, UTF-16LE and candidate JNI suffixes, with coverage and examples.
- Preserve strict deletion restrictions; no native, resource or network check modifications. Regression fixtures added, CI deferred.

# 0.98.0

- Review and conditionally remove private static telemetry methods that became inert after selected exact SDK event suppression, only with a complete restricted dependency inventory.
- Protect original references, dynamic APIs, JNI, resources and other unmodeled dependencies; report candidates and removals separately. CI deferred.

# 0.97.0

- Extend SDK graph with bounded ASCII/UTF-16LE and JNI class-name roots from native libraries, resources and other APK files; protect transitive dependencies.
- Suppress review candidates on incomplete binary scan, report coverage and candidate Smali bytes, not APK savings. No deletion. Add regression fixtures; CI deferred.

# 0.96.0

- Remove unused local register preparations exclusively associated with a suppressed terminal telemetry SDK event; preserve calls, shared code and control flow.
- Recheck category classification, report removed instructions separately, add regression fixtures. CI deferred.

# 0.95.0

- Add bounded universal lexical SDK dependency graph for original/planned Smali, manifest roots, native declarations and dynamic-loading indicators, cross-family relations and reachability.
- Report only manual-review candidates, explicit unscanned native/resource coverage and limits; no class or resource removal.
- Add synthetic dependency and manifest fixtures. CI deferred.

# 0.94.0

- Add an optional, disjoint network telemetry modification category for existing exact void SDK calls with a locally traced network argument.
- Preserve ordinary requests, network detection logic and SDK internals; reject branching/exception methods for contextual classification, keep verification barrier semantics. Add regression fixtures. CI deferred.

# 0.93.0

- Extend preset MAX rebuild and independent max-verify to bounded whole-DEX class, field and method declaration preservation, including class flags, superclass, ordered interfaces, static flags and unexpected void stubs.
- Keep targeted max-methods output compact and all 17 exact target checks. Independently count original MAX declarations, add two regression tests, preserve existing 2GIS shape scope.
- No new disabling rules or Android runtime verification. CI not manually rerun.

# 0.92.0

- Add opt-in universal Firebase startup collection metadata policy, gated by exact SDK class presence and verified binary XML editing.
- Keep shared providers, permissions and AndroidX initializers untouched; report selected startup declarations for review. Skip ambiguous/resource-backed settings.
- Integrate manifest change verification and regression fixtures. CI deferred.

# 0.91.0

- Add bounded constant string and reflection lookup diagnostics, exact network configuration key argument review, and read-only JSON/properties key inventory with coverage limits.
- Preserve ordinary connectivity and existing modification catalog; do not execute reflection or collect configuration values. Add regression fixtures. CI deferred.

# 0.90.0

- Extend exact opt-in SDK call catalog with 15 documented void signatures for Mixpanel, AppMetrica, Firebase Performance/Crashlytics and Sentry.
- Preserve category isolation, SDK-internal exclusion, helper verification and caller registers; cache helper indices. Add regression fixtures. CI deferred.

# 0.89.0

- Compare normalized DEX exception regions and typed/catch-all handler targets for the four audited MAX partial bodies; reject malformed tables and missing known body evidence.
- Independently inspect exact original 6936 exception ranges and add regression fixtures for shifted instruction widths and malformed handlers. Update stale verification documentation. No new disabling rules or Android runtime verification.

# 0.88.0

- Extend network data provenance with scalar MTU/port/interface/IPv4 parameters, operator strings and long network handles; track exact conversions and Bundle/JSON storage.
- Add structured network flow observations distinguishing known telemetry event APIs from ordinary WebView request arguments, with existing optional rule categories only where applicable.
- Preserve metadata in CFG and simple wrappers, expand AppsFlyer/Yandex Metrica sink coverage, add regression fixtures. CI deferred; no new automatic network modification rules.

# 0.87.0

- Add sweep gradients and repeat/mirror tiles via bounded device-space sampling, retaining native clamp rendering.
- Cache successful APK/APKS icon previews by full source SHA-256 and renderer epoch; validate reads, write atomically, evict by age/size, avoid duplicate split rendering. No negative cache.
- Add sampling/cache regression fixtures. CI deferred; runtime theme resolution remains unsupported.

# 0.86.0

- Expand read-only VPN/network privacy inventory from the RKNHardering check catalog: API families, exact property/path markers, NOT_VPN argument candidate and native string subset.
- Extend register provenance for network identifiers and operator data to existing analytics sinks. Add coverage matrix and regression fixtures; existing modification catalog unchanged. CI deferred.

# 0.85.0

- Add bounded compiled complex-color resource parsing: clamp linear/radial gradients, explicit stops, neutral-state color selectors and alpha.
- Render gradient vector fills/strokes using native CoreGraphics clipping and preserve simple-color API and resource-cycle limits. Unsupported theme effects and tile modes retain fallback behavior.
- Add parser and rendering fixtures. CI intentionally deferred.

# 0.84.0

- Add bounded binary Android XML VectorDrawable rendering via CoreGraphics; path commands including elliptical arcs, transforms, clipping, fills, strokes and simple color references.
- Reuse the renderer for adaptive icon layers and preserve existing raster fallbacks. Reject unsupported effects rather than inventing artwork.
- Add parser/render fixtures. CI intentionally deferred.

# 0.83.0

- Add bounded normalized DEX instruction comparison for the four remaining MAX partial bodies, including symbolic references and branch destinations. Check exact selected substitutions and preserve known unselected bodies.
- Extend verification coverage to all 17 targeted methods; full exception handlers, JNI and runtime still unverified. Add two regression tests. No new disabling rules or manual CI reruns.

# 0.82.0

- Fix APK icons for compact resources.arsc entries, invalid raster candidates, activity fallback and density splits; bound image decoding and cache resource reads.
- Add narrow native buffer-reuse diagnostics for known output-buffer APIs and network calls using ABI-preserved register candidates. No runtime or full dataflow claim.
- Add regression fixtures; CI intentionally deferred.

# 0.81.0

- Verify all six selected MAX MyTracker setter instruction forms directly from DEX, resolving field IDs and checking registers, literal, return and absence of exception handlers.
- Reject unchanged selected setters and unexpected changes to known unselected setter forms. Preserve remaining partial-rule limitations. Add two regression tests and extend MAX verification tests.
- Original APK's six setter bodies independently inspected. No new patch or runtime verification; no manual Actions reruns.

# 0.80.0

- Extend ARM64 graph with bounded adjacent ADRP/LDR/BLR and ADRP/ADD/LDR/BLR patterns backed by validated data slots and known RELATIVE/import relocations.
- Include indirect candidate edges, fixed table counts, unresolved calls and a narrower JNI registration shape; preserve limitations and separate direct/indirect counts.
- Add synthetic pattern and graph tests; CI intentionally deferred. No native patching.

# 0.79.0

- Report exact MAX/MyTracker method targets rejected by structural guards, distinct from absent targets and heuristic candidates.
- Reject ambiguous duplicate declarations even if only one matches; never apply rejection diagnostics as patches. Keep old JSON readable.
- Add three regression tests; no new disabling rules or Android verification. CI unavailable due to exhausted Actions quota.

# 0.78.0

- Add bounded ARM64 symbolic call graph from nonoverlapping STT_FUNC ranges, exact BL targets and canonical GOT stubs linked to imported symbols.
- Report bounded routes from JNI entry candidates to categorized system imports, unresolved calls and coverage limitations. Diagnostic only; no native dataflow or runtime guarantees.
- Add synthetic graph and overlapping range regression tests. CI deferred.

# 0.77.0

- Correlate original Smali native declarations with bounded ARM64 JNI export names (short and long mangled forms) and candidate registration tables (name/descriptor only).
- Report ambiguity, competing implementations, missing coverage and bounded examples with declaration file/line and native VA. Preserve unknown registration owners; no automatic modifications.
- Add regression fixtures for overloaded names and unknown-owner tables.

# 0.76.2

- Add an isolated, reproducible cold/warm SwiftPM benchmark with complete test execution, per-pass logs and JSON timings. Optional existing-cache measurement.
- Expose benchmarks via manual Linux/macOS workflow inputs only; no extra work on normal pushes. Preserve existing build and release checks.
- Document manual full-row hit-testing checks for macOS. Full project CI remains unverified due to runner startup failures.

# 0.76.1

- Add optional unique-UID live TCP/UDP socket snapshots across IPv4/IPv6 before launch, after observation and in background; distinguish established/listening/other TCP and connected/unconnected UDP.
- Fail closed on missing tables, shared/changed UID, malformed rows and duplicate live inodes; no elevation, endpoints or raw tables exported. Show aggregate snapshots in reports and comparison UI.
- Add parser regression tests. GitHub Actions early failures still require runner/check annotation investigation; no build checks disabled.

# 0.76.0

- Add diagnostic JNINativeMethod candidates backed by adjacent RELATIVE relocations, bounded name/descriptor parsing and validated code addresses.
- Detect direct ARM64 BL references to JNI exports/candidate methods and adjacent JNIEnv-slot-215 LDR/BLR shapes; report exact addresses and limitations, not runtime registration or full call graph.
- Add synthetic JNI table/branch tests, reject duplicate slots and malformed descriptors. Native bytes remain unchanged.

# 0.75.1

- Use explicit rectangular hit areas for modification rows, primary buttons and compact icon controls; native visual switches/checkboxes are driven by a single full-row semantic action, including settings and Android diagnostic toggles.
- Preserve SwiftPM intermediates when adding Swift sources in existing targets, force build graph replanning and retain conservative invalidation for removals, new targets and package changes. Extend cache regression tests.

# 0.75.0

- Add strict local MAX 6936 CLI rebuild and independent signed APK verification with explicit profile-scoped category selection and exact original SHA-256.
- Recheck archive preservation, selected manifest policies, method declarations, exact selected void stubs and cryptographic signatures. No claim of partial instruction or runtime verification.
- Add selection and input rejection tests; document incremental rebuild procedure. No real APK rebuilt in the current environment.

# 0.74.1

- Add optional unique-UID Android network accounting snapshots and conservative byte/packet deltas, with shared UID, unavailable data and counter-reset guards.
- Extend opt-in HOME/resume with a ten-second background window, main-process PSS/CPU snapshots and separate network deltas; compare approximate matched-duration intervals.
- Export aggregate values only, no raw network dumps, endpoint addresses or connection counts. Add parser regression tests. No real-device verification.

# 0.74.0

- Add bounded ARM64 ELF dynamic-symbol, JNI export and GLOB_DAT/JUMP_SLOT relocation diagnostics; separate import and relocation evidence with coverage and failures.
- Reuse the existing ARM64 string-reference candidate scanner within a separate size budget. No native patches, call-graph guarantees or runtime collection claims.
- Add synthetic ELF tests for bounds, imports, JNI exports and candidate references.

# 0.73.1

- Split the large SwiftUI compatibility report builder into seven independent sections to reduce type-check complexity without type erasure or omitted diagnostics.
- Build the signed app directly in the DMG staging directory; avoid duplicating the bundled JDK and app. Keep the prior image until the replacement verifies.
- Default to native LZFSE/ULFO compression (macOS 10.11+); retain an opt-in UDZO comparison and log image size/create/verify timings. Preserve all tests and signing checks.

# 0.73.0

- Add bounded local storage provenance for original receiver fields, object arrays, Bundle, HashMap/Map and JSONObject, with alias, overwrite and clear handling.
- Detect exact Bundle/Map analytics sinks and single-provenance JSON serialization. Separate straight-line storage pass; report coverage and preserve existing CFG. No automatic changes or cross-method heap analysis.
- Add storage regression tests.

# 0.72.2

- Preserve missing-return fix and simplify the privacy report expression that timed out on macOS.
- Optional Android launch timing, main-process PSS/CPU snapshots with bounded sampling, and explicitly enabled HOME/resume lifecycle checks.
- Expose measurements, missing values, sample counts and conservative comparison deltas; extend mocked ADB tests. No real-device measurements or functional certification.

# 0.72.1

- Cache SwiftPM debug/release intermediates separately by platform and toolchain; restore timestamps only for SHA-256-identical tracked compiler inputs and invalidate incompatible cache graphs.
- Reuse the already-built catalog CLI, keep every XCTest and offline toolchain verification, record build timings.
- Wake subprocess output polling immediately on termination; test fast success/error and cache invalidation. Retain optimized release compilation.

# 0.72.0

- Add measured MAX 6936 source-reference diagnostics: SHA-256, 17 declared method flags/code sizes and four exact Tracer metadata entries.
- Independently verify signed MAX manifest preserves all unselected binary XML start elements and selected policies are compliant; fail closed on unexpected changes.
- Add three regression tests; preserve 0.70.1 UI changes. No full Apktool or Android verification.

# 0.71.1

- Expand native Android smoke tests to VK, VK Video, 2GIS and MAX with profile-specific package attribution and manual checklists.
- Add explicitly confirmed standalone APK installation on a selected authorized device; validate package and split metadata, use a private copy, respect Android signing/version policies without uninstall or clearing data.
- Compare original/candidate observations in one device/application session and export counter deltas with comparability limitations. Add mock regression coverage. No real device validation.

# 0.71.0

- Add bounded instruction CFG for conditional branches, goto and loops; propagate identical register provenance at joins and ignore unreachable nodes. Resolve static forwarding summaries in CFG.
- Emit evidence only after convergence, with per-APK coverage and unsupported/budget counts. Exclude exceptional control flow, switch and payloads. Add regression tests for joins, loops, malformed targets and limits.
- Diagnostic only; existing modification catalog unchanged.

# 0.70.1

- Remove the custom header and journal focus mode, including its shortcut and conditional layout.
- Move live status, version, Android diagnostics and settings into a persistent bottom-right status row.
- Keep native window chrome, side-by-side workspace, frosted material and welcome transitions; retain the wordmark only on the welcome screen.

# 0.70.0

- Add bounded cross-class static forwarding summaries, exact parameter/return validation and iterative resolution across DEX files.
- Reuse register provenance for sources/transforms/sinks behind wrappers; report separate interprocedural evidence and coverage. Reject unsupported calls. No automatic modifications.
- Add regression tests for nested wrappers, changed arguments, branches and cycles.

# 0.69.2

- Replace the header app glyph with a typographic VK Patch Studio wordmark.
- Unify source, status, modifications and journal in one borderless frosted SwiftUI surface; flatten preset rows and remove redundant progress/status frames.
- Add static blurred ambient light, native ultra-thin material and subtle dividers, with Reduce Transparency support and existing reduced-motion transitions.

# 0.69.1

- Add a native Swift ADB smoke-test implementation and separate SwiftUI Android diagnostics sheet, with device selection, observation duration, progress and redacted JSON export.
- Keep the existing main-window layout and Python CLI. No Python dependency for GUI. Require existing Platform Tools and explicit launch; no APK install or reset.
- Add mock ADB, parser and privacy regression tests. No real device or visual runtime verification.

# 0.69.0

- Add optional guarded MAX Tracer SampleUploadWorker preparation/upload suppression via the existing null-result path. Preserve worker result, shared transport and original cleanup paths; samples may remain on disk.
- Verify exact ordered invocation descriptors, register layout, diagnostic keys and terminal branch. Add synthetic regression tests. No authentication changes or Android verification.

# 0.68.0

- Add diagnostic register provenance tracking with 16 exact sources, 5 modeled transformations and 10 exact sinks. Track object/wide moves, range invokes and parameter-register aliases; invalidate on unsupported instructions and branches.
- Emit distinct register-flow evidence with source/sink locations through existing UI and JSON. Add regression tests for obfuscated method names, overwrite, aliases and barriers.
- No interprocedural/heap/native taint analysis or automatic flow-based patching. Runtime collection not proven.

# 0.67.2

- Fix duplicated empty journal overlay, narrow toolbar layout, text wrapping and native document resizing.
- Keep welcome and workspace mounted during reduced-motion-aware crossfades; animate recognition and result panels.
- Resolve manifest icon references directly from resource tables, including aliases and split APKs, and compose supported adaptive raster layers on macOS. Preview universal APKs and reject stale preview results.
- Retain aapt2/name-based fallback. VectorDrawable and complex XML rendering are not implemented.

# 0.67.1

- Add an explicit opt-in 2GIS Android launch smoke-test helper for an already installed APK; sample process and foreground state, classify target-attributed crash/ANR/linkage/resource errors without exporting raw logs or device identifiers.
- Include manual functional checklist and mocked ADB regression tests in Linux CI. No installation, log clearing, data reset or actual Android execution in CI.

# 0.67.0

- Add 10 opt-in SDK boolean privacy setters and four additional selectable categories (location collection, collection/sending, identifiers, network operator data).
- Redirect exact existing calls through private static helpers that pass documented opt-out values without clobbering caller registers. Preserve unselected calls and reject interface/helper collisions. Add structural regression tests.
- Existing calls only; no new startup hooks or blanket changes to Android APIs. Runtime behavior and SDK coverage remain limited.

# 0.66.0

- Add MAX targeted DEX declaration inventory and post-signature verification of selected exact void stubs, access flags and preserved method/class declarations for known rule owners and named Tracer/OneLog components.
- Add read-only max-methods CLI and regression tests; preserve optional partial-rule verification limitations. No changes to authentication or shared Tracer.
- Document sampling profiler and upload worker findings; no Android runtime or full semantic validation.

# 0.65.0

- Add independent universal modification categories and per-category available/changed counters; user chooses categories after APK analysis. Preserve source SHA binding and refuse a selected category with no matching callsites.
- Add 16 exact void analytics, attribution, crash, breadcrumb and SDK location-sharing signatures alongside 9 banner calls. Check invocation kind/register arity; preserve system location, unrelated network/auth APIs and known SDK internals.
- Add category selection UI and regression tests. Other privacy evidence remains diagnostic; no Android runtime guarantee.

# 0.64.1

- Add a separate experimental private-member pruning mode within selected isolated SDK groups; cap at 64 simple fields/methods, preserve classes, constructors and all nonselected declarations.
- Protect overloads, annotations, special flags and direct references; verify absent owner/name IDs in all rebuilt/signed DEX files.
- Add regression tests and diagnostics; no actual APK/runtime verification.

# 0.64.0

- Add a read-only ADB smoke-test snapshot utility and manual original/candidate result comparison for MAX; distinguish incomplete, baseline failure, candidate failure and different environment/build.
- Add four offline Python regression tests to Linux CI and a reproducible 10-case Android checklist. No device or account data collection beyond version/ABI metadata.
- Document exact Tracer initializer/provider code sizes from both supplied builds; keep shared initialization intact. Preserve 0.62.1 SDK member diagnostics.

# 0.63.0

- Extend universal privacy detection to 27 categories, including background location, geofencing/GNSS, nearby networks/devices, movement, network operations, possible coordinate transfer, media/files and accounts.
- Read typed foreground service flags without altering manifest. Flag same-method coordinate-source/network-operation co-occurrence as a heuristic, not verified transmission or taint flow.
- Add classifier tests. Preserve existing modification behavior and all presets; no new automatic disabling.

# 0.62.1

- Inventory declared SDK fields, private methods, constructors and class shapes; report conservative member-name references and isolated review candidates.
- Verify retained field/method declarations, flags, inheritance and unexpected void stubs after rebuilding and signing in all pruning modes.
- Simplify XML fixture expressions for macOS compiler compatibility. No individual member deletion or Android verification.

# 0.62.0

- Add MAX DEX namespace and manifest diagnostics distinguishing advertising ID clients from named ad rendering SDKs.
- Record source/result certificate SHA-256 fingerprints after successful apksigner verification; expose comparison and explicit unknown state in JSON/UI and CLI.
- Add parser tests and document limits: no key lineage, server login or runtime verification. Preserve 0.60.1 2GIS compaction.

# 0.61.0

- Extend universal analysis with 19 privacy categories and distinct permission/manifest, SDK, API, literal and heuristic evidence; bounded examples, exact counters, UI and JSON.
- Detect audio capture, speech/hotword, generic VPN/network APIs vs adjacent VPN constant, package visibility, device data, analytics, telemetry, background tasks and more.
- Add bounded native string and archive-name inventory; list skipped native files. New privacy categories are diagnostic only. Preserve existing banner modifications and all presets.
- Add classification and evidence-limit tests. No runtime monitoring or proof of actual collection/transmission.

# 0.60.1

- Retain the resource-reference build regression fix integrated in main.
- Add separate opt-in body compaction instead of physical group deletion for the exact audited 2GIS APK. Only ordinary void methods in eligible isolated groups, preserve all declarations, metadata and register allocation. Cap at 512 methods.
- Decode declared DEX methods via class_data_item; verify method identity/access flags and exact return-void stubs before and after signing. No actual APK size or Android runtime verified.

# 0.60.0

- Add separately opted-in guarded suppression of one OneLog UploadService JobScheduler enqueue in MAX 6936; preserve lock/exception handling and other jobs, queue and service lifecycle.
- Document remaining common Tracer and Logger entries and the corresponding older WhiteMAX differences. No broad scheduler interception or login changes.
- Add regression tests and preserve 0.58.1 2GIS resource-reference diagnostics. Android verification pending.

# 0.59.0

- Add a separate universal advertising mode for standalone APKs regardless of package or version, including unknown applications.
- Detect SDK namespaces, manifest components and candidate advertising calls; disable only exact void banner request callsites, preserving other code, manifest and resources. Require a prior analysis SHA-256 before writing; check decoded class counts per DEX and retain signing/integrity checks.
- Add UI, JSON, CLI analysis and regression tests. No guarantee of removing custom/native/server ads or runtime compatibility; rewarded/interstitial calls remain diagnostic.

# 0.58.1

- Add conservative resource-ID evidence from DEX byte matches, typed binary XML references, resource maps, text XML and binary resource payloads; propagate protection through table references.
- Re-scan remaining DEX after group pruning, expose evidence in reports/UI and suppress review queue on incomplete scans. Preserve all resource files and IDs.
- Add XML and unaligned numeric-match tests. No Android runtime or actual group-mode build verification.

# 0.58.0

- Add separate opt-in MyTracker location-mode restriction to NONE and precise manifest removal of Tracer heap/disk diagnostic initialization entries.
- Preserve common Tracer, Firebase, OneLog upload and actual Android location permissions; verify structural guards and category isolation in regression tests.
- Document advertising identifier API and background service evidence from original MAX and older WhiteMAX; no broad identifier/transport changes or runtime verification.

# 0.57.1

- Parse actual dense Android resource tables, string pools, simple and bag entries, configuration variants and resource/file references with bounds checks.
- Report Zvuk-prefixed resource IDs, external and transitive table roots, registered/missing files, shared paths and a table-only review queue in UI/JSON.
- Add synthetic parser tests. Preserve resources.arsc and every resource file; table-only reachability is insufficient to authorize deletion.

# 0.57.0

- Add two separate opt-in MAX categories: five MyTracker auto-collection flags at initialization and setter boundaries; suppress only the DailyAnalyticsWorker permission_status analytics dispatch.
- Preserve real permissions, other settings, worker execution and result, and unrelated methods; add structural regression tests.
- Preserve 0.56.1 2GIS grouped pruning. Android verification pending.

# 0.56.1

- Add separately opted-in group pruning for the exact audited 2GIS APK. Protect external/native/resource/metadata roots and classes with dynamic-risk indicators; retain their transitive dependencies.
- Remove only whole weakly connected unrooted components, at most 64 classes per group and 128 total. Verify no retained graph edges to removed classes and validate exact DEX class/type sets before and after signing.
- Add group-planning regression tests and result counters. Preserve the previous nine-interface mode. No Android/runtime guarantee or actual group-mode APK size measured.

# 0.56.0

- Fix 0.55.0 regression failures: update catalog counts and preserve regression coverage for unsupported MAX inventory-call selections.
- Add separate opt-in MAX OneLog new-event suppression at three structurally guarded entry points; preserve existing flush, initialization and transport.
- Document version differences from WhiteMAX and MyTracker config findings; no Android runtime or login validation.

# 0.55.1

- Restore a persistent two-pane workspace after file selection, with a reduced-motion-aware welcome transition, stable summary/footer geometry, and a mounted journal with an idle overlay.
- Keep manual journal expansion and the existing glass styling; do not switch layouts when processing starts or ends.
- Clarify catalog vs dynamically discovered rule counts in the log; document a successful user-supplied 2GIS APK build without claiming Android runtime validation.

# 0.55.0

- Add MAX (ru.oneme.app) profile and structural privacy controls verified against supplied 6936 DEX/manifest and compared with older WhiteMAX 6856.
- Share three MyTracker event/flush rules with VK Video using exact alternate dispatch markers; optional separate startup and two Tracer diagnostic metadata rules.
- Preserve auth, TLS, signature checks, messaging and push; no third-party binaries copied. Android runtime validation pending.

# 0.54.0

- Add experimental, opt-in physical pruning of up to nine audited empty SDK interfaces, bound to the exact original APK digest and full isolation options.
- Recheck Smali definitions and lexical references, protect native/resource/manifest literals, and verify exact remaining DEX class sets plus absence of removed type IDs before and after signing.
- Add regression tests. No full SDK removal, APK size measurement or Android runtime validation.

# 0.53.0

- Add separately opted-in startup isolation for the two exact ZvukSdkWrapper scheduling methods, limited to the audited APK version and native library, with UI and initializer isolation required. Keep real state and native callbacks unchanged; never synthesize success.
- Normalize macOS system path aliases in Smali/XML scanning while retaining symlink rejection and containment checks; add regression tests.
- Runtime verification and physical SDK removal remain pending.

# 0.52.0

- Add opt-in guarded isolation of four ZvukSdkWrapper UI/deeplink methods; preserve signatures, register declarations and supported metadata, JNI declarations and unrelated methods.
- Require complete unique method set and idempotent transformation before writing. Add synthetic regression tests and result counters.
- SDK classes/resources and initialization callbacks remain intact. No Android runtime validation.

# 0.51.1

- Fix valid case-distinct APK paths on default case-insensitive macOS filesystems. Probe the actual workspace, automatically mount a private case-sensitive APFS sparse image if necessary, and run all extraction/rebuild stages there.
- Preserve case-sensitive archive verification, real duplicate/path protections, and lock-protected detach-before-cleanup. Add regression tests for both resource names, loss of a resource, and the workspace lifecycle.

# 0.51.0

- Inventory SDK class-name literals in native libraries, resources and assets (ASCII/UTF-16LE), JNI symbol candidates and resource-name tokens.
- Include native/resource roots in conservative reachability and suppress review queue on incomplete binary scans.
- Add bounded scanning tests and JSON/UI diagnostics. No class or resource deletion.

# 0.50.0

- Extend DEX SDK diagnostics to member IDs and external method/field signatures, including array and prototype parameter types.
- Build a bounded conservative Smali reference graph, count external invoke/field source sites, calculate transitive reachability from manifest and external classes, and report a manual-review queue only for a complete scan.
- Add graph regression tests and JSON/UI reporting. No class/resource deletion or runtime claims.

# 0.49.0

- Add bounded DEX inventory of named Zvuk classes and direct external inheritance/interface links, plus manifest component inventory.
- Opt-in cleanup tied to the native Zvuk option: remove only the exact AndroidX Startup initializer metadata and numeric Smali .line directives in the SDK namespace. Keep all classes, services, resources and executable instructions.
- Add regression tests and report counters. No claim of full SDK removal or Android validation.

# 0.48.0

- Add opt-in dynamic 2GIS ARM64 plan execution after full analysis of all 22 sites and validated ELF sections; re-scan against the approved source digest, never import JSON plans.
- Independently compute expected patched CRC32/SHA-256 from a streaming overlay; validate actual rewrite and signed APK using the resulting size and digests.
- Add native verification metadata and regression tests; preserve fixed-library path and ABI/DEX checks. Android runtime and SDK deletion remain pending.

# 0.47.0

- Disambiguate three identical native Boolean constructors by their exact configuration-key references and validated instruction prefix.
- Export a digest-bound diagnostic candidate plan, with group completeness, collision detection and recalculated unconditional branch displacements.
- Add synthetic key-reference and proposal tests; the exact-library write path is unchanged.

# 0.46.0

- Add bounded masked ARM64 signatures and destination context validation for ten TBZ/TBNZ sites; report candidates and ambiguity in JSON/UI.
- Allow reuse of the exact audited native library in another 2GIS APK version, with original digest and archive/ABI guards; never write a different library based on heuristic matches.
- Add synthetic relocation tests. No SDK deletion or Android runtime validation.

# 0.45.0

- Fix Swift optional ELF range compilation error in 0.44.0.
- Add 22 exact nine-instruction native relocation signatures, bounded ambiguity reporting, JSON and UI integration, and regression tests.
- Unknown libraries remain read-only; exact original patch plan unchanged.

# 0.44.0

- Integrate bounded read-only ELF64/AArch64 feature scan into Swift analysis, report sheet, log and JSON export.
- Separate exact original library compatibility from heuristic candidate references; inventory SDK-related archive filenames without deletion.
- Add synthetic ELF tests for signed ADRP displacement, VA mapping, malformed headers, register mismatches and terminator checks. Native patch rules unchanged.

# 0.43.0

- 2GIS ARM64: six guarded availability and advertising field changes for Salute, self-promo, ecommerce ads and marker coloring; 22 instruction edits and 63 pinned variants.
- Read-only native feature anchor and candidate xref inventory for new versions. No automatic patching of unknown builds or SDK deletion.

# 0.42.0

- 2GIS ARM64: extend existing marker, banner and music options with five guarded instruction changes (viewport-edge ads, discounts promo, Zvuk sidebar, mini-player promo and secondary enable gate).
- Recompute 63 native output combinations; 16 exact instruction edits. No SDK removal or Android runtime validation.

# 0.41.0

- 2GIS ARM64: separate opt-in commercial marker and branded navigation ad gates; extend ad stories to FMCG card stories.
- Pin 63 output SHA-256/CRC variants; 11 exact instruction edits, original archive and instruction guards unchanged.
- Add independent UI controls and native plan regression tests. No Android runtime validation or SDK removal.

# 0.40.0
- Add independent exact-build ARM64 branded-banner/search-banner refusal and Zvuk configuration flag patches.
- Pin all 15 nonempty native combinations to independently computed original-byte SHA-256/CRC results.
- Add native variant coverage tests; all options remain opt-in.

# 0.39.0
- Add opt-in exact ARM64 2GIS native ad-story refusal and Salute feature-flag changes.
- Pin original and all three output SHA-256/CRC values; validate all instruction words before writing and verify final signed APK library hash.
- Keep native options separate from DEX catalog; require known build and explicit ARM64-only output.

# 0.38.0
- Suppress ordinary Clickstream events in addition to technical events.
- Optional existing Clickstream startup refusal and identifier update suppression; dedicated device properties collector suppression.
- Document native AArch64 string-reference investigation; do not modify unvalidated native functions.

# 0.37.0
- Add exact 2GIS Crashlytics collection argument guard, custom-key suppression, optional NDK session suppression.
- Preserve Firebase state transitions and common executors; add regression tests.
- Document native advertising/Salute investigation and unresolved runtime coverage.

# 0.36.0
- Add exact guarded AnalyticsTracker disabled path for 2GIS.
- Optional AgentBridge initialization/launch refusal using existing false-return paths.
- Keep native QML, legacy Salute and network services unchanged; add regression tests.

# 0.35.0
- Add ten guarded Huawei analytics dispatch rules for 2GIS.
- Optional ARM64-only output for known 2GIS build; require identical ABI library sets and verify exact removals before publication.
- Add regression tests for ABI inventory and Huawei delegate matching.

# 0.34.0
- Add experimental 2GIS 282010641 application profile with six independent categories and eleven guarded DEX rules.
- Reuse optional manifest privacy policies; preserve VK/VK Video catalogs.
- Add recognition, recommended selection, UI map icon and compatibility regression tests.

# 0.33.0
- Replace animated SwiftUI row list with native selectable NSTextView and incremental TextKit append.
- Pause live following on manual scroll/selection/navigation; never auto-scroll after completion.
- Add bounded fade-in-style transient highlight without layout animation, colored level markers and persisted font size.
- Test viewport decision policy and append-only update detection.

# 0.32.0
- Compact 940×620 pt workspace, scrollable configuration sidebar and automatic journal focus during processing.
- Keep progress fixed, bound status height and prioritize journal space; add live counters and elapsed time.
- Add journal search, stage/problem filters, adjustable text size, full copy/export and manual follow control.
- Preserve existing APK processing and safety checks.

# 0.31.1
- Add explicit AAPT2 launch check, actionable security guidance and retry in settings.
- Share a persistent content-addressed signed compiler between probe and full builds; verify every use and preserve quarantine.
- Separate invalid signature from launch failure and storage errors; keep raw APK builds independent of AAPT2.

# 0.31.0
- Keep resources raw in all normal APK processing, edit exact manifest privacy policies directly in binary XML.
- Skip AAPT2 startup entirely for raw builds and normal diagnostics; preserve strict verification and compare expected manifest bytes.
- Retain explicit full compiler smoke test for development; no Gatekeeper or quarantine changes.

# 0.30.0
- Replace tool-path sheet with native Settings scene and five-section visual interface.
- Persist output, appearance, journal and worker preferences; resolve bundled tools dynamically.
- Add explicit Java/AAPT2 and tool diagnostics with per-component results, safe stale workspace cleanup and reset.
- Preserve strict patch validation and signing key; add preference persistence test.

# 0.29.1
- Explicitly sign AAPT2 variants and zipalign before app sealing; verify all architectures.
- Preserve and validate signed temporary AAPT2 copy; preflight execution before full decode and add smoke checks.
- Keep Gatekeeper and quarantine intact; document remaining Developer ID/notarization requirement.

# 0.29.0
- Preflight APK archive layout, case collisions, unsafe entries, disk estimate, tool paths and input CRC; accept valid POSIX Kotlin metadata filenames.
- Verify original file inventory, DEX set, manifest identity, CRC and native library compression after rebuild and signing.
- Use adaptive JVM heap and explicit bounded Apktool jobs; classify common tool failures without duplicate logs.
- Restore API 36 smoke platform after SDK manager rejected API 37; retain Build Tools 37.0.0.

# 0.28.0
- Accept the exact escaped apostrophe spelling of the SAK SQL literal.
- Use Apktool-patched AAPT2 for full reconstruction; preserve raw resources automatically when manifest changes are not selected.
- Validate raw manifest identity; check raw resource roundtrip and synthetic resource names in smoke tests.
- Repair Android SDK installation and smoke shell scripts; lint scripts in CI.

# 0.27.0
- Update Android SDK Build Tools to 37.0.0 and smoke-test SDK to API 37; install pinned stable packages when absent.
- Upgrade checkout to 7.0.1, cache to 6.1.0, upload-artifact to 7.0.2.
- Select Xcode 26.3 on macOS 15; keep deployment target and existing Swift language mode.
- Verify Apktool 3.0.3 is current stable and retain Oracle JDK 27.0.1.1.

# 0.26.1
- Return ARM64 release build and offline smoke test to macOS 15; record OS version.
- Keep Oracle JDK 27.0.1.1, run all bundled Java tools headless.
- Validate actual bundled JVM properties and selected Apktool before APK decode; add helper path regression test.

# 0.26.0
- Replace bundled Temurin 21 with Oracle JDK 27.0.1.1 ARM64, released November 17, 2026.
- Verify official SHA-256, exact version, vendor, architecture and bundled legal notices; preserve entire JDK Home.
- Build on macOS 26; verify bundled Java and APK toolchain before publishing.
- Document Oracle NFTC and certified macOS configurations.

# 0.25.0
- Keep full operation journal with lazy animated rows, follow/pause, timestamps, severity and complete export.
- Preserve long UTF-8 lines and CRLF across tool output chunks.
- Parallelize independent file scans with bounded batches and deterministic merge; expose worker limits and measured throughput.
- Add four regression tests including serial/parallel equivalence.

# 0.24.0
- Add native translucent panels, soft static ambient lighting, colored SF Symbols and polished controls.
- Animate preset selection, state transitions and active progress segment; respect Reduce Motion and panel Reduce Transparency.
- Generate original multiresolution macOS app icon during build.
- Keep patch engine and actual stage counting unchanged.

# 0.23.0
- Include exact compatibility diagnostics in live log; distinguish missing, ambiguous and unreadable targets.
- Optional compatible-only mode applies complete validated categories; strict default retained, mixed-file rewrites rechecked before writes.
- Record applied categories and clearly mark partial APK; add three regression tests.

# 0.22.0
- Simplify the native workspace: drag-and-drop APK, preset cards, always-visible live journal, separate advanced settings and report.
- Automatically choose a non-existing sibling APK output name; keep explicit save-as and analysis in the action menu.
- Keep strict verification and bottom stage progress; add output naming regression test.

# 0.21.0
- Redesign native SwiftUI workspace with always-visible live log and collapsible compatibility details.
- Pin actions and stage progress at the bottom, including counts, elapsed time and last output.
- Count cleanup as the final stage; do not report 100% before it succeeds.
- Update moved repository links and add stage-count regression test.

# 0.20.0
- Identify APK package and version directly from binary manifest without full decode; reject unsupported and split APKs.
- Automatically select matching application profile and recommended patches, remove manual profile picker.
- Cross-check decoded package, preserve source version in reports; add four regression tests.

# 0.19.0
- Preserve valid parameter metadata in exact SDK patches; fix the 22 missing annotated method targets identified in the VK 62209 user report.
- Keep strict validation and reject malformed parameter metadata.
- Four regression tests.

# 0.18.0
- Add nine guarded VK Video rules for dedicated ad JSON fetch, ad event tracking, and time/interest analytics.
- Reuse original empty Optional / Completable fallback paths without modifying shared HTTP.
- Add two regression tests; full APK runtime verification pending.

# 0.17.0
- Add independent VK Video application profile, 28 new guarded rules and 17 shared rules.
- Block lower-banner ad requests while preserving original state cleanup; add sports overlay and MyTracker/VK event rules.
- Profile-aware selection and manifest validation, six regression tests.

# 0.16.0 — live execution status
- Stream command output and scan counters; elapsed/last-message timers and exportable bounded log.
- Report automatic cleanup in the activity log.
- Add two regression tests.

# 0.16.0 — automatic cleanup
- Isolate per-run framework and temporary caches; clean on success/failure, sweep old unlocked private workspaces.
- Add cleanup regression test.

# 0.16.0
- Stage aapt2 in a private writable temporary directory for APK rebuilds, preserving the signed bundle.
- Extend smoke test with staging and original binary integrity checks.

# 0.15.0
- Index selected patch targets once per scan; skip unrelated classes and methods before body parsing.
- Reuse strict transformation when no heuristic hits exist; preserve original text for untouched files.
- Build only the GUI release product and cache the SHA-256-pinned Apktool JAR.
- Four regression tests; full-APK benchmark pending.

# 0.14.0
- Add collision-safe rule catalog and stricter global preflight; reject unknown and overlapping targets.
- Add read-only VKPatchAudit CLI and independent Linux CI with diagnostics artifacts.
- Verify 105 concrete method targets and 10 list getters against the supplied DEX files. Add four regression tests.
- Runtime tests and full build pending.

# 0.13.0
- Add two guarded SAK/statEvents database boundary rules for six known analytics tables.
- Preserve original behavior for other tables, cleanup, registration parameters and transport.
- Four new regression tests; runtime and complete build verification pending.

# 0.12.0
- Add four guarded analytics dispatch rules (Measurement service operations and VkMainTracker event fan-out).
- Document the SAK / statEvents request factories and registration dependency; preserve shared transport and cleanup.
- Three regression tests. Runtime verification pending.

# 0.11.0
- Two guarded SBA analytics queue / sender rules with local batch disposal.
- Preserve statistical database cleanup workers and shared networking.
- Five regression tests. Device and CI verification pending.

# 0.10.0
- Audit 93 native libraries; add six guarded managed telemetry entry-point rules.
- Preserve shared dispatch, native library binaries and network functions.
- Add three regression tests. Android runtime and CI results pending.

# 0.9.0
- Add 27 guarded internal AppMetrica reporter methods and 3 contact-sync UI statistics producers.
- Tighten guarded invocation matching; add four regression tests.
- Preserve music and network routing unchanged.

# 0.8.0
- Add opt-in exact local music configuration branch patch.
- Add constructor field privacy for AudioInputLagItem with alias/use guards.
- Four regression tests and DEX evidence report.

# 0.7.0
- 15 additional SDK entry points; 3 internal diagnostic/call telemetry rules; 3 VPN statistical constructor rules; 4 manifest policy checks.
- Five regression tests; scrollable patch selection.
- First successful dev DMG confirmed for 0.6.0.

# 0.6.0
- Add opt-in privacy, tracking, VPN-stat and music subscription-window rules based on actual DEX methods/fields.
- Add six regression tests. No claim of total telemetry removal or unlimited playback.
- Fix resource-less APK smoke fixture.

# 0.5.0
- Strict per-rule compatibility, duplicate detection and fail-closed preflight. Unverified candidates are report-only.
- Five regression tests for structural compatibility.
- Fix lipo argument order and use checksum-verified official GitHub release asset.

# 0.4.0
- Bundled local Java, Apktool, zipalign, apksigner and aapt2; checksums, notices and offline smoke test.
- Fix macOS temporary-directory path alias handling; two new regression tests.
- CI results pending.

# 0.3.0
- Independent Clips checkbox and exact list filtering for newsfeed and recommended clips. Two getters and nine excluded DTO classes verified statically.
- Preserve order, nulls, unknown types and generic-signature annotations.
- Static scanner: 12 observed target methods. 22 Swift unit tests passed on Linux.
- Added rolling macOS ARM64 dev DMG workflow. Android runtime and macOS GUI not yet verified.
