# VK-Patch Core API v1

Build on an already supported desktop host: `swift build --product VKPatchCoreABI`.
The C declarations are in `include/vkpatch_core.h`. The library is not a server.
The current C ABI uses the desktop runtime; Android and Windows builds are not
yet supported. The Swift API accepts a custom PatchRuntime.

Requests are UTF-8 JSON objects, e.g.:

```json
{"version":1,"operation":"profiles"}
{"version":1,"operation":"identify","input":"/path/input.apk"}
{"version":1,"operation":"run","run":{"input":"/path/input.apk","selected":["manifestPrivacy"],"tools":{"apktool":"/path/apktool","zipalign":"/path/zipalign","apksigner":"/path/apksigner","keytool":"/path/keytool"}}}
```

Omit output for analysis; set a new output path for modification. Optional
run fields use the same defaults and validation as Pipeline. Response has
version, ok, and either profiles, identity, report, or error. A successful
run response may still report that an APK could not be published: inspect
the report. Progress events contain kind, step, total, message and optional
scanned/matches. Calls block until finished; frontends must dispatch them
off the UI thread. Cancellation is not implemented. Callback strings are
borrowed and the returned response is owned by the caller until freed using
vkpatch_core_free. Do not concurrently write the same output or signing key.
