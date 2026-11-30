# Native telemetry and central event entry points — VK 62209

Input SHA-256: 07e0add0d0428569534c744c378d805069c13bc33d10025359e6ffbd058e2207.

The supplied APK contains 93 .so entries: 47 arm64-v8a and 46 armeabi-v7a. Libraries extracted locally, inspected with strings and readelf; selected DEX class definitions, method IDs and code items examined directly. No native code was executed.

## Native findings

- libjingle_peerconnection_so.so exports Java_org_webrtc_Metrics_nativeEnable and Java_org_webrtc_BreakpadBridge_nativeInitBreakpad in both architectures. classes13.dex contains public static wrappers Metrics.enable()V (4 code units) and BreakpadBridge.initBreakpad(String)V (4 code units), each a single invoke-static followed by return-void. The new opt-in category replaces these wrappers, not the native exports. Existing direct JNI consumers, if any, are not covered.
- libcrashlytics.so, libcrashlytics-common.so, libcrashlytics-handler.so, libcrashlytics-trampoline.so are present. The VK-specific CrashlyticsNdkRegistrar nested component in classes12.dex already contains a no-op a(String,long,at6), false-return c()/d(String), and returns a stub q7g0 implementation (classes5.dex returns null file handles). This is not evidence that every Crashlytics route is disabled; the Google registrar also exists in classes17.dex. No library or registrar deletion.
- libnative-net.so exports getPacketStats, getNetStats, getOverheadStats. These may support network adaptation and playback; not modified.
- WebRTC nativeGetStats and Metrics.nativeGetAndReset are unchanged. libvkchronicle.so includes com/vk/photoeditor/engine/ChronicleException; its name alone does not imply analytics. libvkcore.so contains library-name strings, not proof of event transmission.
- Cronet, verification, hooks, codecs, and general transport remain untouched.

## Managed event entry points

| DEX | Class | Method | Required invoke |
| --- | --- | --- | --- |
| classes13.dex | org.webrtc.Metrics | enable()V | nativeEnable()V |
| classes13.dex | org.webrtc.BreakpadBridge | initBreakpad(String)V | nativeInitBreakpad(String)V |
| classes17.dex | com.google.android.gms.measurement.AppMeasurement | beginAdUnitExposure(String)V | xsna.uzg1.b(String)V |
| classes17.dex | same | endAdUnitExposure(String)V | xsna.uzg1.c(String)V |
| classes17.dex | same | logEventInternal(String,String,Bundle)V | xsna.uzg1.a(String,String,Bundle)V |
| classes12.dex | com.vk.metrics.eventtracking.VkMainTracker | k(Event)V | xsna.bdb1 constructor and VkMainTracker.m(egz)V |

The three Measurement wrappers have 6 code units each. VkMainTracker.k has 10. Shared tracker m(egz)V invokes or queues generic callbacks; u() drains them. Both intentionally remain untouched. StatSendPeriodicWorker.doWork invokes abstract b(); StatSendPeriodicWorkWithStatInit.b schedules an obfuscated callback and may initialize statistics. The sequence sender under com.vk.stat.sba.internal.sender uses OkHttp request construction, response handling and scheduled retries. These paths need additional lifecycle analysis before modification.

Static results only. No network capture, runtime Android test or proof of complete telemetry removal. Existing categories remain opt-in; strict preflight rejects incomplete coverage.
