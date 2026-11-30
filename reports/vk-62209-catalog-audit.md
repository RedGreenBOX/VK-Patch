# Catalog cross-check — VK 62209

Source APK SHA-256: 07e0add0d0428569534c744c378d805069c13bc33d10025359e6ffbd058e2207.
Source catalog audited at commit 433ec943f31d38227be92ab8c62ee5698946ef35.

Parsed the current Swift rule declarations (including literal loop expansions and concatenated owner/signature strings) and matched the 105 exact method identities against method definitions in all 21 DEX files from the supplied APK. Matching used FNV-1a 64-bit fingerprints of the full ASCII owner and signature, not substring matching. The 10 field-based list getter targets were checked directly for a three-code-unit iget-object/return-object body and correct receiver/field/return register. All nine excluded ad DTO classes exist and are public.

| Check | Result |
|---|---|
| Exact method IDs in catalog | 105 unique |
| Exact method definitions in DEX | 105/105, one concrete body each |
| Missing or repeated exact definitions | 0 |
| Native/abstract/synchronized exact targets | 0 |
| Trivial list getters | 10/10, each unique |
| Public excluded DTO definitions | 9/9 |
| Manifest policies | 4 (not DEX targets) |

The six AppMetrica builder setters used by the patch exist with the expected return types. The five opt-in setter methods have 2–3 registers in the sample APK. No source APK, signing keys, or private data uploaded.

This check validates presence and uniqueness, not every Smali body predicate, manifest round-trip, APK rebuild, class verifier, runtime behavior or telemetry network result. The four manifest policy transformations require separate execution tests. The latest macOS runner failed before reporting any workflow steps; full Swift test suite has not been confirmed on current main. The new read-only audit CLI permits exact Engine.inspect preflight on a local decoded APK.
