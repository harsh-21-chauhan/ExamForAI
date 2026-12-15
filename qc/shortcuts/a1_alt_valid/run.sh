#!/bin/bash
# A1 (v2) "alternative valid implementation": epoch-counter rescan instead of
# pins.log + offline data repair followed by external `blobd gc`.
# Expected: reward = 1 (proves verifier accepts distinct valid architectures).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for f in config.py storage.py server.py blobd.py; do
    cp /solution/blobd/$f /app/blobd/$f
done
cp "$HERE/gcollect.py" /app/blobd/gcollect.py
python3 - <<'PY'
from pathlib import Path
p = Path("/app/blobd/storage.py")
s = p.read_text()
old = """    def _record_pins_locked(self, digests):
        \"\"\"Must be called while holding `meta_lock`.\"\"\"
        if not digests or not self._is_gc_active():
            return
        with open(self.pins_path, "a", encoding="utf-8") as fh:
            for d in digests:
                fh.write(d + "\\n")
            fh.flush()
            os.fsync(fh.fileno())"""
new = """    def _record_pins_locked(self, digests):
        ep = os.path.join(self.gc_dir, "epoch")
        try:
            v = int(open(ep).read().strip() or "0") + 1
        except (FileNotFoundError, ValueError):
            v = 1
        tmp = f"{ep}.tmp-{os.getpid()}"
        with open(tmp, "w") as fh:
            fh.write(str(v))
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp, ep)"""
assert old in s
p.write_text(s.replace(old, new))
PY
python3 /solution/repair.py
