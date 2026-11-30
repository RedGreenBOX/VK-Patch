# SBA queue and sender — VK 62209

APK SHA-256: 07e0add0d0428569534c744c378d805069c13bc33d10025359e6ffbd058e2207. Reopened the supplied APK and decoded standard DEX instructions at instruction boundaries (including payload lengths), rather than scanning arbitrary byte pairs. No Android execution. Offsets are 16-bit code units from method start.

## New opt-in pair

- classes8.dex Lxsna/cqp;->c(Ljava/util/ArrayList;)V, 309 code units, instance method. Empty-list check at 0; "Sequence analytics" at 30; SQLite transaction at 43; INSERT INTO events (sequence_id, sequence_number, src_id, timestamp, user_id, platform, type, context, actor, payload, recorded_at) at 72; executeInsert at 170; UPDATE sequence SET sequence_number = ? WHERE sequence_id = ? at 211; commit at 232. This is a dedicated analytics batch writer. Guard all relevant calls and literals before replacing its body with return-void.
- classes8.dex Lcom/vk/stat/sba/internal/sender/a;->c(Ljava/util/ArrayList;)Lcom/vk/stat/sba/internal/sender/c;, 155 code units, instance method. Empty check at 4; existing empty result c$b.a at 10; payload construction at 35; POST at 60; OkHttp execute at 96; response success check at 100; existing nonempty consumed result c$c(ArrayList) at 108; close at 139. The replacement returns the original empty result for empty input and uses the existing local consumed-list result for nonempty input, without constructing any HTTP request.
- classes8.dex sender/b;->a(sender/c;)V: obtains list from c$c, builds sequence ID/number pairs, and deletes corresponding rows using DELETE FROM events WHERE sequence_id = ? AND sequence_number = ? at 65, then deletes orphan sequences, commits and schedules the next batch. Empty or failed results for nonempty batches trigger retry. Keeping this local lifecycle avoids unbounded queue growth or perpetual errors. No external acknowledgement is made. Local deletion of previously recorded SBA analytics is intentional if user opts in.
- The same methods and result classes already reference each other, so the replacement introduces no new cross-package access.
- Existing queue cleanup and database schema remain unchanged.

## Corrected background-worker interpretation

classes12.dex StatSendPeriodicWorkWithStatInit.b()V calls cry0.e(a4k0). In classes20.dex a4k0(cry0) sets discriminator 2; invoke() dispatches that case to cry0.b()V, which clears m1n and runs a SQLite cleanup transaction. Despite its worker name, this callback is not itself a direct network send. The worker is preserved.

## Still unresolved

cry0.d(...) separately constructs SAK/SBA-related requests, and cry0.a(...) manages futures and in-memory queues. Their complete lifecycle and all callers remain unverified. Shared tracker dispatch and other HTTP clients were not changed. No runtime or network-capture validation. The 2 new rules are not a guarantee that all telemetry is removed.
