# VK Видео 2.0 (57043) — static analysis

Source: supplied VK+Видео_2.0_57043-RuStore.apk.
SHA-256: 374384e97f6521b83a137da733c63c85d196964ef1e838b3aa698751c4796fea.
Binary AndroidManifest.xml parsed directly: package com.vk.vkvideo, versionCode 57043, versionName 2.0, compileSdkVersion 36. 13 DEX files. Input APK not uploaded to repository.

## Advertising
- classes.dex: six shared trivial list getters (VideoAdsDto.midrollPercents/sections, VideoVideoAdsInstreamSectionsDto.preroll/midroll/postroll, VideoVideoAdsBannersDto.overlay), plus VideoVideoAdsSportSectionsDto.overlay. Each body is iget-object + return-object.
- classes9.dex: NewsfeedGenericResponseDto.items and ShortVideoRecomFeedDto.items; all nine existing excluded DTO classes public and present. Ordinary items retained.
- classes6.dex uf3/d (VideoAdBannerRepositoryImpl.kt): b(String,String)V builds np/b request with request_id, video_id, device_id, user_id, registers callbacks, invokes h() at code unit 137. Original a() cancels/clears an active banner and emits existing no-banner state. Replace b with call to a and return, guarded by exact invocation identities and literal keys. No generic HTTP interception or fake server response.
- Existing VideoAdvertisementsRepositoryImpl (uf3/h) has reactive ad delivery and request scheduling; video.getAds/getAdsData/trackAdEvent API strings present. Do not blanket-patch reactive callbacks or shared transport. TV-channel ads and baked-in stream ads not verified.

## Privacy
- classes.dex MyTracker facade: 18 concrete static event/flush methods with exact invocation targets, see VKVideo57043Profile.swift. initTracker, attribution and general registration are retained.
- c3: five trivial iget-boolean/return getters s/h, u/g, v/e, w/i, x/j, traced from public config accessors for purchase autotracking, environment, launch, preinstall and third-party preinstall. Location tracking mode j()I is deliberately unchanged because mode values need further evidence.
- classes6.dex VkMainTracker.g(Event), r(Event) and MailMyTracker (ow3/d).g(Event): guarded by concrete event dispatch references. MailMyTracker.b(Bundle) includes user_id, age, gender, Android ID and collection configuration; left unchanged to preserve user opt-outs and SDK setup. Other automatic SDK paths may remain.
- classes8.dex AppMeasurement: three public wrappers call zh/w5 delegate rather than xsna/uzg1; exact alternatives added. classes4.dex WebRTC Metrics and Breakpad wrappers identical to VK profile. AD_ID permission present; shared manifest policies apply.
- No AppMetrica / Firebase Crashlytics facade was observed by the targeted class scan. No assumptions about the full absence of such telemetry.

## Coverage
45 rules (11 categories), 28 new and 17 shared, statically grounded in this APK. No Android execution, Smali assembly of full sample or network trace performed here. All categories are user-selectable; native diagnostics opt-in. Server-side ads, other native telemetry, shared stats channels and SDK automatic tracking require follow-up. Package mismatch fails closed.
