# VK 10.1 (62555) — initial compatibility adaptation

Input supplied by user; SHA-256 `5dd83d4ade1aeeaf203e6be6ff53372344da5050bad3ff1b620427c4af9730e6`. 21 DEX entries, package com.vkontakte.android, min SDK 28, target SDK 36. ZIP integrity passed. APK signature/provenance not verified. APK not committed.

A read-only DEX inventory found 95/105 old canonical or previously supported alternate method identities. Seven new identities are mapped to existing rule IDs in this change: two Crashlytics overloads, AppStartReporter, three contact-stat producers, and SBA queue. The original ambiguity checks and body guards remain in place. Five additional methods with stable identities but changed invoke targets (three AppMeasurement wrappers and two VkMainTracker boundaries) have exact reference alternatives. The contact-stat wrappers also have updated event-construction and tracker references. This is static evidence, not execution on Android.

Pending: full engine scan, SAK writer/reader verification including result constructor, audio setting branch, both design modes, chronological feed, remaining feature/manifest/privacy rules, toolchain rebuild, APK signing and runtime smoke test. Synthetic regression tests added; full Swift suite and CI success not established. Do not mark 62555 fully supported.
