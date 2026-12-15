"""Mark-and-sweep garbage collector for unreferenced blobs."""
import json
import os
import time


class GarbageCollector:
    def __init__(self, store, cfg, log):
        self.store = store
        self.cfg = cfg
        self.log = log
        self.plan_path = os.path.join(store.gc_dir, "plan.json")

    # A GC run persists its sweep plan before deleting anything so that an
    # interrupted run can be finished after a restart.
    def resume_pending(self):
        if not os.path.exists(self.plan_path):
            return 0
        with open(self.plan_path, "r", encoding="utf-8") as fh:
            plan = json.load(fh)
        candidates = plan.get("candidates", [])
        self.log.info("gc: resuming interrupted run %s (%d candidates)",
                      plan.get("run_id"), len(candidates))
        deleted = self._sweep(candidates)
        os.remove(self.plan_path)
        return deleted

    def run(self):
        started = time.time()
        run_id = time.strftime("%Y%m%dT%H%M%SZ", time.gmtime(started))
        self.log.info("gc %s: mark phase", run_id)
        referenced = self.store.referenced_digests()
        all_blobs = list(self.store.iter_blob_digests())
        candidates = [d for d in all_blobs if d not in referenced]
        self.log.info("gc %s: %d blobs, %d referenced, %d candidates",
                      run_id, len(all_blobs), len(referenced), len(candidates))
        plan = {"run_id": run_id, "started": started, "candidates": candidates}
        tmp = self.plan_path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as fh:
            json.dump(plan, fh)
        os.replace(tmp, self.plan_path)

        self.log.info("gc %s: sweep phase", run_id)
        deleted = self._sweep(candidates)
        os.remove(self.plan_path)
        self.log.info("gc %s: done, deleted %d blobs in %.2fs",
                      run_id, deleted, time.time() - started)
        return {"run_id": run_id, "deleted_blobs": deleted,
                "deleted_uploads": 0, "candidates": len(candidates)}

    def _sweep(self, candidates):
        deleted = 0
        for digest in candidates:
            # Never delete a blob whose bytes do not match its name: that is a
            # corrupted blob and needs an operator, not the garbage collector.
            try:
                data = self.store.read_blob(digest)
            except Exception:
                continue
            if self.store.delete_blob(digest):
                deleted += 1
                self.log.debug("gc: deleted %s (%d bytes)", digest, len(data))
        return deleted
