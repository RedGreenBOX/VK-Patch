# VK Video 57043 — network advertising and usage analytics

Reopened source APK, SHA-256 374384e97f6521b83a137da733c63c85d196964ef1e838b3aa698751c4796fea. Parsed DEX class definitions, method code and instruction boundaries. Offsets in 16-bit code units.

- classes12.dex Ll83/w;->call()Ljava/lang/Object; (840 units): OkHttp execute at 37, JSON trackingLink at 64, statistics at 82, playheadViewabilityValue at 116, constructs ad-specific Ll83/x$a; at 804. Existing fallback at 77/823/834 invokes static Lv52/x0$a;->a()Lv52/x0;. Verified factory in classes6.dex constructs Optional with null value. Guard five invocations and three literals, return same empty representation without HTTP. Caller uf3/h.h builds reactive operators around this Callable; operators and callbacks retained. No claim that every video.getAds request is blocked.
- classes6.dex Ll83/r;->b(String,String,String)Lio/reactivex/rxjava3/core/a; (77 units): video.trackAdEvent at 29, banner_id at 35, section_key at 49, device_id at 57, original fallback at 74 loads CompletableEmpty singleton. Verified its p(observer) calls onSubscribe and onComplete. Replace with existing singleton, guarded by request markers. No fake HTTP acknowledgement or changes to playback.
- classes6.dex uf3/d.d(...): constructs dedicated TypeAdsBottomBanner at 38, wj5/n at 55, tj5/a.g at 58. Suppress this specific report.
- classes10.dex ly0/b.g(...): constructs CommonOnboardingRecomThemesStat and wj5/i, then tj5/a.g. Six interface-only wrappers call this method. Does not change saved user interests.
- classes.dex MyTracker: incrementEventTimeSpent(I), startAnytimeTimeSpent(I), startForegroundTimeSpent(I), stopAnytimeTimeSpent(I), stopForegroundTimeSpent(I) delegate to g1.a(I), MyTracker.a(IZ), g1.b(IZ) respectively. Five exact guarded void rules. Purchase callbacks and attribution unchanged.

9 new rules. Static analysis only; reactive downstream behavior and all ad routes require device verification.
