# APK toolchain reliability audit

Sources: [Apktool CLI 3.x](https://apktool.org/docs/cli-parameters/), [FAQ](https://apktool.org/docs/faq/), [frameworks](https://apktool.org/wiki/in-depth/frameworks/), [resource modes](https://apktool.org/wiki/in-depth/resource-modes/), [case collision issue #4103](https://github.com/iBotPeaches/Apktool/issues/4103), [long Smali filenames #2567](https://github.com/iBotPeaches/Apktool/issues/2567), [Android zipalign](https://developer.android.com/tools/zipalign), [16 KB compatibility](https://developer.android.com/guide/practices/page-sizes).

| Failure | Treatment |
|---|---|
| Invalid resource names / synthetic dollar names | Patched AAPT2 from Apktool; raw mode when manifest not selected |
| Case-insensitive collisions or duplicate ZIP entries | Explicitly refuse before extraction, never silently overwrite |
| Path traversal, symlinks, encryption, unsupported compression | Reject before decoding |
| Truncated or malformed central directory | Reject; final CRC verification |
| Disk exhaustion | Estimate required free space, check workspace and destination |
| OOM / thread exhaustion | Adaptive JVM heap and bounded parallel jobs; precise error hint |
| Missing OEM framework / unresolved resources | Isolated cache, diagnostic; require correct trusted framework, not fabricated resources |
| Smali malformed or DEX limits | Strict exact rule checks and real assembly; refuse failure |
| Dropped files / DEX / native library compression | Compare original and rebuilt archive inventory, CRC/size, dex set, identity; raw mode verifies all unchanged resources |
| Signature mismatch / bad key / broken alignment | Persistent signing key, sign after alignment, verify, do not delete user key |
| APK installation vs original signature | Explain incompatible signer; no automatic uninstall |
| APK with 16 KB-incompatible ELF segments | ZIP alignment verified; native ELF compatibility not repaired |
| Split, packers, unsupported package, ZIP64 | Explicit rejection where identifiable; no generic bypass |
| Java/AAPT/permissions | Bundled validated toolchain, headless JVM, private writable compiler copy |
| Long Smali filenames or vendor resource formats | Fail with original diagnostics; not universally recoverable |

CRC and file inventory are integrity checks, not cryptographic authenticity or proof of runtime behavior. Full resource rebuilding may change resource IDs/content; no claim of byte-for-byte equality in that mode. APKs with unusual layouts can be rejected conservatively. Full Android installation and runtime tests remain necessary.
