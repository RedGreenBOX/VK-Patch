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

## Confirmed chronological request selectors

Further instruction inspection found NewsfeedSettingsFragment.onCreate maps Lxsna/m2h0;->j()Z to the values top and recent. The static getter reads feed_newsfeed/newsfeed_is_top through SharedPreferences and AtomicReference. Two legacy constructors (cah0 and dah0) set feed_type or forced_feed_type using the literal values recent and top. Two code-generated request methods (ysh0.f/m) forward existing optional feed_type and forced_feed_type arguments into the parameter builder. The strict 62293 smart-feed profile now expects all five sites. It returns false for the local top preference, replaces top with recent in the legacy requests, and replaces the value forwarded by the code-generated requests with recent when that parameter is already present. No endpoint, section, source_ids, pagination, or absent optional parameter is changed. Device/network verification remains necessary; server can ignore the selected order. The exact matches are guarded and other builds without a complete match are rejected by strict preflight.

## Remaining seven exact identities resolved

Further read-only bytecode analysis found all seven remaining replacements: contact-stat methods lpn.a/b/c (same event constructors, updated event-wrapper and tracker references), SBA queue qtp.c (same SQL and insert/transaction calls), SAK database stp.o/c (same SQL, registers, calls, and verified empty result constructor szz0 with mask 15), and background audio-config parser r971.j (same guarded branch and register count, updated setting/store references). Exact aliases or profile variants preserve the original semantic rule IDs and old-version checks. Thus all 105 previously audited method identities have a direct or mapped definition in 62293 (95 unchanged, 10 mapped). This is a DEX presence and targeted structural evidence result, not a 105/105 full Engine.inspect or runtime result. In particular, stable method identities may still have changed bodies, and manifest/call-site policies require separate preflight and rebuild. No APK or personal data committed.

## Global design: Lego vs Milkshake (supersedes the top-bar-only rule)

Further inspection of the same original 62293 APK establishes the complete names of the data fields from the actual toString methods and exact constructor instructions. classes15.dex: Lxsna/zt70; is LegoRedesignConfig, with redesignedScreens, isEnabledEverywhere, isSimpleFont, isMilkshakeAccentOverride, isDisabled, usesScreenMask, screenPreset, isScreenSelectionValid, minBuildVer, isForced, isActivationEnabled and onboardingMaxInterruptions. The existing LegoScreenPreset enum includes ALL, and its j() method returns the screen list. Lxsna/au70;.i() and j(...) are central design-selection predicates; a read-only DEX reference inventory found 144 methods referring to the selector class or config fields outside these two classes, including navigation, video, catalog, appearance preferences and theme selection. classes12.dex: com.vk.core.ui.themes.a is LegoUiState; its constructor sets availability, global theme and enabled-everywhere booleans. Its a() method applies the state to Compose theme and shared screen selectors (qz70), then reports UI_DESIGN as lego or milkshake. qz70 has explicit global and per-screen checks and theme-attribute resolution. This establishes that the patch now targets the global theme, not just a panel.

The existing two patch IDs are retained but their old top-bar-only rule sites are replaced with four coordinated global sites (both constructors, both central selection predicates). New mode sets existing ALL preset, enabled-everywhere, global theme and forced flags, disables screen-mask and activation onboarding, and removes min-build restriction in that config; old mode disables the Lego config and state, clears redesigned screens and Lego font/accent overrides. New mode preserves original font/accent preferences and the calculated design tier. No resource or independent navigation flag is deleted. Strict mode is required to apply all four sites; bulk selection keeps the original design. The two modes are mutually exclusive. The APK contains Lego assets as well as old UI code, but device-specific feature flags, server-driven menus and independent tabbar configuration may still differ; actual icons, navigation, menu and screen behavior require Android comparison. No assertion that every visual difference is controlled by one flag.

### Concrete UI consumers of global design selection

A second DEX reference inventory found the actual LegoScreen and LegoCustomRedesignedScreen enums, both including BOTTOM_BAR, MAIN_TABS_TOP_BAR, FEED, VK_SUPER_APP and chat screens; LegoScreen also includes COM_NEW_AVATARS and PROFILE_WALL. The qz70 global state methods a/b/c and screen methods f/g are used throughout the APK. In classes12.dex the navigation component hhg0 constructor and A1/S/r methods explicitly query BOTTOM_BAR; s5s constructor queries COM_NEW_AVATARS and the theme-aware context. VkAvatar.getOverlayIconSize/getPlaceholderIconSize query the context theme. In classes15.dex SuperAppFragment.onCreateView/D2/Oq/fr query VK_SUPER_APP, and Gc/lr/mr/nr/onViewCreated use the theme-aware context check. SettingsListFragment and SettingsAccountFragment likewise query VK_SUPER_APP. Thus the global configuration feeds both bottom navigation and the main menu's layout/theme, not just the top bar. Square icons and individual visual resources still require screenshots on Android; independent server-provided menu contents are not replaced. Added manual Android smoke cases for bottom bar, main menu, avatars/icons, feed/profile, light/dark theme and restart persistence. Added central selector fixture tests and fixed two observed unrelated Swift compile blockers (inout budget capture and a SwiftUI expression).
