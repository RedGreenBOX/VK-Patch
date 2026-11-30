# VK 62209 — SAK and remaining event dispatch

APK SHA-256: 07e0add0d0428569534c744c378d805069c13bc33d10025359e6ffbd058e2207.
Static DEX instruction inspection; offsets are 16-bit code units, not file offsets.

## SAK / ordinary statistical events
classes16.dex Lxsna/aea; contains four request factories:
- x(Lxsna/o7o;Ljava/util/List;)Lxsna/un3; — statEvents.add (string at 14).
- y(Ljava/util/List;)Lxsna/mx40; — statEvents.addAnonymously (14).
- z(Lxsna/o7o;Ljava/util/List;)Lxsna/un3; — statEvents.addSAKMobile (15).
- A(Ljava/util/List;)Lxsna/mx40; — statEvents.addSAKMobileAnonymously (15).
Each serializes the supplied list with Gson.toJson and stores it in events.

classes12.dex Lxsna/cry0;->d(Lxsna/fqy0$a;ZZLxsna/yim0;Z)V reads batches through fqp.c. It compares the platform to SAK at 103–108, selects z/A for SAK and x/y for other events, adds RegistrationStatParamsFactory.a() parameters at 191, executes the request at 231 and invokes local cleanup at 237 or on later branches. The registration parameter dependency and failure/retry behavior require further analysis; this method is intentionally not patched. classes15.dex fqp.g selects stat_product, stat_product_important, stat_benchmark or stat_benchmark_important tables. fqp.c queries by platform, parses and groups records; no shared database changes.

## Independent dispatch boundaries
- classes.dex zzds.zza()V: actual zzcc.logEvent at offset 32.
- classes17.dex zzcy.zza()V: zzcc.beginAdUnitExposure at 13.
- classes17.dex zzcz.zza()V: zzcc.endAdUnitExposure at 13.
All three use zzef.zze to retrieve the Measurement service. These exact void methods are replaced only if both invocation targets match.
- classes12.dex VkMainTracker.v(Event)V: validates registered tracker IDs, obtains the tracker list and dispatches to on41.k(Event) at 145. This dedicated event fan-out is opt-in. General m(callback), u() queue draining and registration are unchanged.

zzco.zza()V clears a conditional user property; leave it intact. Shared zzef.zzV task execution is unchanged. No server traffic or Android runtime behavior was tested. SAK remains unresolved, not claimed disabled.
