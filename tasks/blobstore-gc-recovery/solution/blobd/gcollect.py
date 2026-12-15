"""Non-blocking, multi-process, crash-safe mark-and-sweep GC (reference v2).

Protocol (works identically for `POST /admin/gc` and external `blobd gc`):
1. Acquire exclusive cross-process `gc.lock` (auto-released by kernel on SIGKILL).
2. Acquire brief `meta.lock`: discard stale `plan.json`/tmp files, truncate
   `pins.log`, capture `started` and `cutoff = started - gc_grace_seconds`,
   release `meta.lock`.
3. Mark phase (OUTSIDE `meta.lock`): walk every tag manifest/index transitively
   into `referenced`. Any manifest committed *after* step 2 sees `gc.lock` held
   and appends all its transitive digests to `pins.log` under `meta.lock`.
4. Sweep phase: stream `blobs/` via `os.scandir`. For each unreferenced blob
   older than `cutoff`:
   - Acquire brief `meta.lock`, ingest any new lines from `pins.log` since last
     offset into `pinned`, re-check `digest not in pinned` AND current
     `os.stat(path).st_mtime < cutoff`, then `os.remove(path)` and release `meta.lock`.
   - Enforce `gc_max_deletes_per_sec` throttle OUTSIDE `meta.lock` so concurrent
     HTTP traffic on `blobd serve` is never blocked by sweep pacing!
5. Clean up expired upload sessions (`mtime < cutoff`).
"""
import os
import time


class GarbageCollector:
    def __init__(self, store, cfg, log):
        self.store = store
        self.cfg = cfg
        self.log = log

    def discard_stale_state(self):
        """Discard legacy/stale GC files at startup without deleting any blobs."""
        for name in os.listdir(self.store.gc_dir):
            if name in ("meta.lock", "gc.lock", "pins.log"):
                continue
            path = os.path.join(self.store.gc_dir, name)
            if os.path.isfile(path):
                self.log.warning("gc: discarding stale state %s", name)
                try:
                    os.remove(path)
                except FileNotFoundError:
                    pass

    def _read_new_pins(self, pinned, offset):
        try:
            with open(self.store.pins_path, "r", encoding="utf-8") as fh:
                fh.seek(offset)
                for line in fh:
                    d = line.strip()
                    if d:
                        pinned.add(d)
                return fh.tell()
        except FileNotFoundError:
            return offset

    def run(self):
        with self.store.gc_lock():
            with self.store.meta_lock():
                self.discard_stale_state()
                with open(self.store.pins_path, "w", encoding="utf-8") as fh:
                    fh.flush()
                    os.fsync(fh.fileno())
                started = time.time()
                cutoff = started - self.cfg["gc_grace_seconds"]

            run_id = time.strftime("%Y%m%dT%H%M%SZ", time.gmtime(started))
            referenced = self.store.referenced_digests(self.cfg["max_manifest_bytes"])
            pinned = set()
            pins_offset = 0
            rate = float(self.cfg.get("gc_max_deletes_per_sec", 0.0) or 0.0)
            sweep_t0 = time.monotonic()
            deleted = kept_young = kept_ref = 0

            for digest, path, mtime in self.store.iter_blob_entries():
                if digest in referenced or digest in pinned:
                    kept_ref += 1
                    continue
                if mtime >= cutoff:
                    kept_young += 1
                    continue
                removed = False
                with self.store.meta_lock():
                    pins_offset = self._read_new_pins(pinned, pins_offset)
                    if digest in pinned:
                        kept_ref += 1
                    else:
                        try:
                            cur_mtime = os.stat(path).st_mtime
                            if cur_mtime >= cutoff:
                                kept_young += 1
                            else:
                                os.remove(path)
                                deleted += 1
                                removed = True
                        except FileNotFoundError:
                            pass
                if removed and rate > 0.0:
                    target = sweep_t0 + (deleted / rate)
                    delay = target - time.monotonic()
                    if delay > 0.0:
                        time.sleep(delay)

            uploads = 0
            for _uid, path, mtime in self.store.iter_upload_entries():
                if mtime < cutoff:
                    try:
                        if os.stat(path).st_mtime < cutoff:
                            os.remove(path)
                            uploads += 1
                    except FileNotFoundError:
                        pass

            self.log.info("gc %s: deleted %d blobs, %d uploads; kept %d referenced, "
                          "%d within grace (%.2fs)", run_id, deleted, uploads, kept_ref,
                          kept_young, time.time() - started)
            return {"run_id": run_id, "deleted_blobs": deleted, "deleted_uploads": uploads,
                    "kept_referenced": kept_ref, "kept_grace": kept_young}
