# VK 10.0 (62293) static compatibility audit

Input SHA-256: 3bbc6eb71b5a42df41f1a436bf2e881d44f31528a9d7caa74ac2cc7b1fe0beb7. 21 DEX files. Audited read-only; APK not uploaded to GitHub.

## Previous VK rule catalog (105 exact method identities)

| Category | Present and concrete / expected |
|---|---:|
| telemetry | 17/18 |
| tracking | 12/12 |
| musicPopup | 1/1 |
| extendedTelemetry | 14/15 |
| vkStats | 2/3 |
| vpnPayload | 4/4 |
| vpnPrivacy | 5/5 |
| reporterTelemetry | 27/27 |
| contactStats | 0/3 |
| nativeDiagnostics | 2/2 |
| measurementTelemetry | 3/3 |
| vkEventTracking | 1/1 |
| sequenceTelemetry | 1/2 |
| measurementDispatch | 3/3 |
| vkTrackerDispatch | 1/1 |
| sakDatabasePrivacy | 0/2 |
| localMusicLimit | 0/1 |
| banners | 2/2 |
| **Total before adaptation** | **95/105** |

Three new exact identities were located for FirebaseCrashlytics.recordException, setCustomKeys, and AppStartReporter.e. Canonical aliases preserve existing body guards and ambiguity checks. This leaves 7 of the 105 old method identities without an accepted alternative in this change. Presence is not proof of successful transformation. All 16 checked list getters (including the ad list filters) were present with the expected trivial getter instructions. The nine excluded advertising DTOs were present. Existing Marusia constructors, clip constructor and tabbar DTO were present, but not every body guard, manifest policy or call-site policy was executed.

## Recommendations

classes19.dex: NewsfeedGenericResponseDto.g()Ljava/util/List; reads items and returns it. Nine actual public final recommendation block types were added to the allowlist: FriendsRecommendBlock, FriendsRecommendationsGroupsBlock, RecommendedAppBlock, RecommendedArtistsBlock, RecommendedAudiosBlock, RecommendedChannelsBlock, RecommendedChatsBlock, RecommendedGroupsBlock, RecommendedNarrativesBlock (NewsfeedNewsfeedItemDto nested variants). The WallpostDto has suggestSubscribe and caption, but no verified isRecommended boolean; neither is sufficient to conclude a post is recommended. FEED_REMOVE_RECOMMENDATIONS exists; observed callers include link handling, not proof of a server-side filter. New actual endpoint strings newsfeed.getFeed, getFeedExp and getFollowingFeed added as audit leads. Server chronology is not confirmed.

## Design

classes12.dex: the exact MAIN_FEED_COMPOSE_TOP_BAR boolean is read in HomeFragment2.onCreateView and ExploreFragment.onCreateView. Both calls have the same guarded sequence (field read, getClass, toggle manager field, boolean query, move-result). The two opt-in design choices force the local result after the original call and require both targets for strict compatibility. They are mutually exclusive and excluded from bulk selection. This is a top-bar implementation switch, not proof of a complete old/new app design. LEGO_REDESIGN is a typed configuration rather than a verified global boolean; it is deliberately not changed.

## Limits

No full Smali disassembly, Swift end-to-end Engine.inspect, APK rebuild, device launch or runtime smoke test was performed on the supplied 62293 APK during this static audit. The original signed APK is unchanged. Full compatibility is not established.
