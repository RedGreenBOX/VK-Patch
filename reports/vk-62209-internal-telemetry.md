# Internal telemetry — VK 10.0 (62209)

Input SHA-256: 07e0add0d0428569534c744c378d805069c13bc33d10025359e6ffbd058e2207. Static DEX analysis of the supplied APK, not a network trace.

| DEX | Owner | Method count | Evidence |
| --- | --- | ---: | --- |
| classes11.dex | Lio/appmetrica/analytics/impl/U2; | 18 | Concrete report methods dispatch via Gi (event or Fh packet), or delegate to the exact overload / ANR reporter. |
| classes11.dex | Lio/appmetrica/analytics/impl/kd; | 6 | Module event construction and delegation to ak. |
| classes11.dex | Lio/appmetrica/analytics/impl/mb; | 2 | Delegation to ModulesFacade for ad revenue and internal module events. |
| classes11.dex | Lio/appmetrica/analytics/internal/js/AppMetricaJsInterface; | 1 | u1.d(String,String) event delegation. |
| classes.dex | Lxsna/ojn; | 3 | Dedicated constructors for contact sync modal statistics, click and action events. |

The exact 30 signatures and required invocation references are in Sources/PatchCore/InternalTelemetryProfile.swift. Each new rule requires a concrete non-native, non-synchronized void method, expected static modifier, parsable metadata, and all listed invocation targets. Already verified ad, music and VPN profiles are not changed. If any selected rule is absent or ambiguous, strict preflight refuses the entire patch operation.

## Remaining uncertainty

The above covers specific producer methods, not every SDK transport or all VK statistical events. No application behavior, native-library reporting, background work, stored telemetry, DNS or server-side collection was tested. AuthStatSender-related methods were identified but not modified: telemetry and account-flow responsibilities require separate analysis. Android device verification and network capture are still required.
