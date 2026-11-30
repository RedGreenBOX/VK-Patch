# VK 62209 — SAK and ordinary statistics database boundaries

APK SHA-256: 07e0add0d0428569534c744c378d805069c13bc33d10025359e6ffbd058e2207. Reopened exact APK and inspected DEX methods/invocations. Offsets in 16-bit code units.

## Evidence
- classes15.dex fqp.b(SQLiteDatabase)V builds six tables at offsets 5,11,17,23,29,35 and executes a CREATE TABLE statement at 76. Schema: id, data, version_tag, platform, user_id.
- fqp.g(ZZ)String returns stat_product, stat_product_important, stat_benchmark, stat_benchmark_important. fqp.h(Z)String returns stat_product_state and stat_benchmark_state.
- fqp.n(String,fwv,UserId)Z: 9 registers, four incoming. Builds INSERT INTO ... (data, version_tag, platform, user_id) VALUES (?, ?, ?, ?), executes insert at 70, closes statement at 74, returns boolean based on row id. Five direct invocation sites were found across all 21 DEX files: ic8.run at 74 and 118 (classes11); zqy0.run at 84,105,137 (classes12). None has move-result following the call.
- fqp.c(String,yim0)fkz0: 20 registers, three incoming. SELECT * FROM + table + platform predicate, rawQuery at 42, cursor moveToFirst at 48. Empty/error path at 353 constructs fkz0(mask=15,null,null), with null map/list values and false flag. Verified the constructor and its target constructor in classes15.
- cry0.d(...) (classes12) calls fqp.c at 18 and checks batch.a (Map) at 34–42; null or empty returns without building a statEvents request. RegistrationStatParamsFactory.a() only occurs in the nonempty request path at 191.

## Changes
Two optional rules with exact signatures, register counts, required calls and SQL literals. Added entry guard compares the actual table argument against the six verified names. Writer returns false (no record inserted); reader returns the original empty batch representation. Other table names fall through to the original body. No new request or server acknowledgement. No direct changes to registration, ordinary requests, existing cleanup or music. Existing analytics rows may remain on disk until original cleanup, and are not uploaded through this guarded read while the patch is active.

## Limitations
Other consumers, native code and direct API calls may bypass these methods. No Android installation, runtime verification or traffic capture. The user-visible category is off by default. Full telemetry absence is not claimed.
