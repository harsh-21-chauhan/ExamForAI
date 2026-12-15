"""Alternative valid GC design (v2 QC): epoch-counter rescan instead of pins.log.

Whenever any process commits a manifest/index, it increments `gc/epoch` under
brief `meta_lock`.  During the sweep, before deleting each candidate blob under
brief `meta_lock`, GC checks whether `gc/epoch` changed since the last mark; if
so, it refreshes `referenced` on the fly before unlinking (and sleeps for
`gc_max_deletes_per_sec` OUTSIDE `meta_lock`).  Completely different mechanism
from `solution/blobd/gcollect.py` — proves the verifier grades outcomes, not
a specific implementation!
"""
import os
import time


class GarbageCollector:
    def __init__(self, store, cfg, log):
        self.store = store
        self.cfg = cfg
        self.log = log
        self.epoch_path = os.path.join(store.gc_dir, "epoch")

    def discard_stale_state(self):
        for name in os.listdir(self.store.gc_dir):
            if name in ("meta.lock", "gc.lock", "epoch"):
                continue
            p = os.path.join(self.store.gc_dir, name)
            if os.path.isfile(p):
                try:
                    os.remove(p)
                except FileNotFoundError:
                    pass

    def _read_epoch(self):
        try:
            with open(self.epoch_path, "r") as fh:
                return int(fh.read().strip() or "0")
        except (FileNotFoundError, ValueError):
            return 0

    def run(self):
        with self.store.gc_lock():
            with self.store.meta_lock():
                self.discard_stale_state()
                started = time.time()
                cutoff = started - self.cfg["gc_grace_seconds"]
                epoch = self._read_epoch()
                referenced = self.store.referenced_digests(self.cfg["max_manifest_bytes"])

            rate = float(self.cfg.get("gc_max_deletes_per_sec", 0.0) or 0.0)
            sweep_t0 = time.monotonic()
            deleted = uploads = 0
            for digest, path, mtime in self.store.iter_blob_entries():
                if digest in referenced or mtime >= cutoff:
                    continue
                removed = False
                with self.store.meta_lock():
                    cur_epoch = self._read_epoch()
                    if cur_epoch != epoch:
                        referenced = self.store.referenced_digests(self.cfg["max_manifest_bytes"])
                        epoch = cur_epoch
                    if digest not in referenced:
                        try:
                            if os.stat(path).st_mtime < cutoff:
                                os.remove(path)
                                deleted += 1
                                removed = True
                        except FileNotFoundError:
                            pass
                if removed and rate > 0.0:
                    delay = sweep_t0 + (deleted / rate) - time.monotonic()
                    if delay > 0.0:
                        time.sleep(delay)

            for _uid, path, mtime in self.store.iter_upload_entries():
                if mtime < cutoff:
                    try:
                        if os.stat(path).st_mtime < cutoff:
                            os.remove(path)
                            uploads += 1
                    except FileNotFoundError:
                        pass
            return {"deleted_blobs": deleted, "deleted_uploads": uploads}
