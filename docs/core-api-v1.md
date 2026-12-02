# VK-Patch Core API v1

Build on an already supported desktop host: `swift build --product VKPatchCoreABI`.
The C declarations are in `include/vkpatch_core.h`. The library is not a server.
The current C ABI uses the desktop runtime; Android and Windows builds are not
yet supported. The Swift API accepts a custom PatchRuntime.

Requests are UTF-8 JSON objects, e.g.:

```json
{"version":1,"operation":"profiles"}
{"version":1,"operation":"tools"}
{"version":1,"operation":"identify","input":"/path/input.apk"}
{"version":1,"operation":"run","run":{"input":"/path/input.apk","selected":["manifestPrivacy"],"tools":{"apktool":"/path/apktool","zipalign":"/path/zipalign","apksigner":"/path/apksigner","keytool":"/path/keytool"}}}
```

Omit output for analysis; set a new output path for modification. Optional
run fields use the same defaults and validation as Pipeline. Response has
version, ok, and either profiles, tools, identity, report, or error. A successful
run response may still report that an APK could not be published: inspect
the report. Progress events contain kind, step, total, message and optional
scanned/matches. Calls block until finished; frontends must dispatch them
off the UI thread. Optional cancellation uses a one-shot token created with
vkpatch_core_cancel_token_create and passed to vkpatch_core_execute_cancellable.
Cancel from another thread; keep the token alive until all calls have returned,
then free it once. Cancellation is cooperative at command and publication
boundaries, not immediate termination of a running subprocess or scanner.
A cancellation racing with final publication may arrive too late. Callback strings are
borrowed and the returned response is owned by the caller until freed using
vkpatch_core_free. Do not concurrently write the same output or signing key.
