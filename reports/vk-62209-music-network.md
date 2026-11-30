# VK 10.0 (62209): music and VPN-stat analysis

Source: supplied universal APK, static DEX inspection only. Offsets below are 16-bit instruction offsets, relative to the respective method body.

## Music
- classes12.dex, source MusicSubscriptionProviderImpl.kt: class Lxsna/lff0;, methods b()J, c()Z, k(JZ)V, m(JZZ)V. c()Z compares a subscription boolean and time/expiry values (longValue, b()J, field n:J); it is deliberately untouched.
- classes12.dex, Lxsna/dq61;->j(Lorg/json/JSONObject;)V: 24 registers, 2 incoming. At 1334 the string audio_background_limit is checked. At 1344 JSONObject.optBoolean is called; at 1348 if-eqz v9 branches to 1355 (const/4 v8,-1). Otherwise JSONObject.optInt at 1350. Both paths converge at 1356 (sget-object v9, Lxsna/dq61;->S:Lxsna/nax;), then Integer.valueOf and settings storage. The new rule uses that existing disabled branch.
- classes19.dex AccountMusicBackgroundDto contains audioBackgroundLimit:Integer and showSubscriptionWindow:Boolean. The former was observed in construction, equality/hash/string/parcel methods. No assumption about the DTO's numeric sentinel is made.
- Actual playback, background timeout and server-side constraints not tested.

## VPN-related data
- classes12.dex CommonAudioStat$TypeAudioInputLagItem constructor: 25 registers, 25 incoming, 84 code units. At offset 17: iput-boolean p9,p0,isVpn:Z. Later use of the register or its alias is rejected by the patch.
- classes8.dex ReefProtocol$NetworkState contains isVpn_:Z. Static method o(NetworkState,Z)V writes it; protocol semantics are unknown, so it remains unchanged.
- classes13.dex live/vkplay/remoteconfig/data/Features_VpnJsonAdapter contains isVPNDetectorEnabled. This belongs to a VK Play configuration adapter, not evidence of a general VK network detector; unchanged.
- Other statistical isVpn fields were found in classes12 and classes15. Existing profile covers some, not all. No global network capability or route spoofing.
