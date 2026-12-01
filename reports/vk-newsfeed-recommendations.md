# VK newsfeed recommendations — experimental structural support

Two opt-in patches: `vkRecommendations` and `vkSmartFeed`. The first filters explicitly named recommendation DTO variants from the generic newsfeed items getter, when the relevant public classes are present. It can coexist with the ad filter in one list traversal. Ordinary posts and pagination fields are preserved. The second disables a structurally trivial, explicitly named local smart-feed feature getter in newsfeed packages; ambiguous matches are rejected by strict compatibility. Neither changes the backend ranking algorithm.

The candidate class/field names are not verified against build 62209: the original modern VK APK was not available during this change. A successful structural match is not proof of correct behavior. Ordinary post DTOs carrying recommendation metadata, server-only ranking, and feed tabs require further APK inspection. Do not claim a chronological subscriptions feed until the actual request mode and Android behavior have been verified.

Validation: synthetic XCTest coverage for separate and combined filters, absence of classes, ordinary posts, idempotence, local flags and app scope. Run Swift tests and a device smoke test (scroll, refresh, pagination, subscriptions and recommendations) with the original VK APK.
