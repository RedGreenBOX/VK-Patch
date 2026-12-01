# VK newsfeed recommendations — experimental structural support

Two opt-in patches: `vkRecommendations` and `vkSmartFeed`. The first filters explicitly named recommendation DTO variants from the generic newsfeed items getter, when the relevant public classes are present. It can coexist with the ad filter in one list traversal. Ordinary posts and pagination fields are preserved. The second disables a structurally trivial, explicitly named local smart-feed feature getter in newsfeed packages; ambiguous matches are rejected by strict compatibility. Neither changes the backend ranking algorithm.

The candidate class/field names are not verified against build 62209: the original modern VK APK was not available during this change. A successful structural match is not proof of correct behavior. Ordinary post DTOs carrying recommendation metadata, server-only ranking, and feed tabs require further APK inspection. Do not claim a chronological subscriptions feed until the actual request mode and Android behavior have been verified.

Validation: synthetic XCTest coverage for separate and combined filters, absence of classes, ordinary posts, idempotence, local flags and app scope. Run Swift tests and a device smoke test (scroll, refresh, pagination, subscriptions and recommendations) with the original VK APK.

## Follow-up: chronological mode inventory

VK's public schema (https://github.com/VKCOM/api-schema-typescript/blob/master/src/methods/newsfeed.ts) distinguishes newsfeed.get, newsfeed.getRecommended and newsfeed.getSuggestedSources. It does not document a chronological sort value for the internal Android request. Do not invent a value for section or rewrite an endpoint with a different response schema.

The audit records exact public endpoint literals and scoped possible internal sort/recommendation literals in the existing candidate list; it does not modify any method, and cannot authorize a patch. An explicit trivial positive chronological boolean getter is supported alongside the negative smart-feed getter. Multiple matching selectors remain ambiguous under strict compatibility. Real APK evidence and end-to-end pagination testing are still required.

## Follow-up: recommendations inside ordinary post DTOs

When the actual APK contains a unique public final post wrapper and a unique public trivial getter for an explicitly declared recommendation boolean, the newsfeed list filter now checks that getter. It skips only true-marked posts and preserves false-marked posts, non-post elements, null and original ordering. This also works without dedicated recommendation block classes. No guess about an obfuscated boolean field is made. The structural fixture is synthetic; it does not prove that the current VK APK contains this wrapper or that all recommendations carry this marker. Added Android manual cases for refresh, pagination, subscriptions, recommendations and chronological order. Fixed the missing Yandex Browser case in Android diagnostics to unblock compilation.
