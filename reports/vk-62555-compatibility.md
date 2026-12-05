# VK 10.1 (62555) — initial compatibility adaptation

Input supplied by user; SHA-256 `5dd83d4ade1aeeaf203e6be6ff53372344da5050bad3ff1b620427c4af9730e6`. 21 DEX entries, package com.vkontakte.android, min SDK 28, target SDK 36. ZIP integrity passed. APK signature/provenance not verified. APK not committed.

A read-only DEX inventory found 95/105 old canonical or previously supported alternate method identities. Seven new identities are mapped to existing rule IDs in this change: two Crashlytics overloads, AppStartReporter, three contact-stat producers, and SBA queue. The original ambiguity checks and body guards remain in place. Five additional methods with stable identities but changed invoke targets (three AppMeasurement wrappers and two VkMainTracker boundaries) have exact reference alternatives. The contact-stat wrappers also have updated event-construction and tracker references. This is static evidence, not execution on Android.

Pending: full engine scan, SAK writer/reader verification including result constructor, audio setting branch, both design modes, chronological feed, remaining feature/manifest/privacy rules, toolchain rebuild, APK signing and runtime smoke test. Synthetic regression tests added; full Swift suite and CI success not established. Do not mark 62555 fully supported.

## Second adaptation

The SAK writer and reader in classes12.dex have the original 9 and 20 registers, unchanged SQL strings and required SQLite calls. The new reader returns pqz0; its original no-row path at code units 353–365 constructs it with mask 15 and two null arguments. Both SAK targets now preserve the existing table-specific fall-through policy and canonical rule IDs.

The local audio configuration parser retains the 24-register method, exact comparison, conditional branch to the existing -1 default, join and store sequence; only class, setting and store references changed. The new alternative is guarded by the same full sequence. Runtime music behavior and server rights remain unverified.

The five chronological request sites were verified in the supplied DEX. Both legacy constructors retain the 14-register layout and paired recent/top constants, with both writes through n9u0.V. Both generated requests retain 22 registers, the two non-null parameter paths and the 6-register call range, now through gy40.m. The preference reads feed_newsfeed/newsfeed_is_top through the same shared-preference and atomic-reference calls. All five are required for strict 62555 analysis even if none match.

The Lego config field order and named toString fields are retained, and the theme state constructor is unchanged. The global selector has the same 3-register guard; the local selector now has 3 parameter registers and new availability gates (BuildInfo.s, osf1.v/u, lt70.b). The new guard checks all of these references and the two config booleans. Four canonical design sites remain required for strict application, and actual UI behavior still requires Android comparison.

The initial 15 reported incompatibilities are addressed in source, plus the 5 chronology and 4 design sites. This is a DEX-backed source adaptation, not a successful full engine run. Full regression suite, end-to-end transformation, signing and Android runtime tests remain pending.
