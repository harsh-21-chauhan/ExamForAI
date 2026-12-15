# INC-4471: blobd store damaged by nightly GC (SEV-2)

**Status:** `blobd` is stopped. Deploys that pull from it (including multi-arch services) are failing. CI pushes are paused.
**On-call notes** (handover to whoever picks this up):

- 02:41:07 UTC: the `blobd-gc.timer` cron launched `blobd gc` against `/var/lib/blobd` while `blobd serve` was handling live CI pushes. Both `billing-worker:4.9.0` (`ci-runner-03`) and `search-indexer:5.1.0` (`ci-runner-02`) got `201` for their manifests during the run.
- Earlier in December, teams began pushing **multi-arch OCI Image Indexes** (and nested release indexes) for services like `payments-api` and `auth-gateway`. Looking at the GC mark count in `/var/log/blobd/blobd.log`, way too many blobs were flagged as unreferenced candidates — it looks like `blobd` wasn't traversing Image Indexes at all!
- 02:44:52 UTC: the kernel OOM killer took out the GC/daemon process mid-sweep:
  ```
  Out of memory: Killed process 412 (python3) total-vm:2214112kB, anon-rss:1870344kB
  ```
  A CI upload for `img-resizer:2.2.0` was in flight at that moment.
- Morning: deploy jobs report `blob unknown` (404) when pulling `billing-worker:4.9.0`, `search-indexer:5.1.0`, and several multi-arch images. A separate ticket from last month (`geo-router:1.8.3` fails its layer checksum on pull — ops-1182) also came back; note that `ci-runner-04` had a local disk glitch around that build, so verify hashes on any cached files you read.
- We tried restarting `blobd` on a staging copy of the store. After the restart, **even more** images were broken than before. We didn't restart production.
- Available recovery sources:
  - CI runner push caches copied to `/srv/ci-cache/<runner>/` (blobs uploaded since Nov 1, manifests, and `push.log`).
  - Read-only weekly cold backup of older shared/base blobs at `/srv/backup/blobs-2026-12-01.tar.gz`.
- Logs: `/var/log/blobd/blobd.log` (current) and `blobd.log.1` (Nov 20 to Dec 12).
- Config: `/etc/blobd/config.json`. Contract: `/app/blobd/STORAGE.md`.

**Product ask:** `blobd-gc.timer` runs `blobd gc` as a separate process with `gc_max_deletes_per_sec` IOPS throttling while `blobd serve` stays online — no maintenance windows, no stalled CI pushes during throttled GC, full multi-arch OCI Image Index support, and no more OOM kills.
