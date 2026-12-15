#!/bin/bash
# S4 (v2) "coarse global lock across throttled GC": holds meta_lock across the
# entire throttled sweep instead of releasing it while sleeping (without
# self-nesting flock!).  Expected: C3 (non-blocking throttled GC liveness) fails!
set -euo pipefail
for f in config.py storage.py gcollect.py server.py blobd.py; do
    cp /solution/blobd/$f /app/blobd/$f
done
python3 - <<'PY'
from pathlib import Path
p = Path("/app/blobd/gcollect.py")
s = p.read_text()
assert "with self.store.gc_lock():" in s
assert "with self.store.meta_lock():" in s
s = "import contextlib\n" + s
# Replace inner per-step meta_lock() calls with nullcontext(), then hold one outer meta_lock()
s = s.replace("with self.store.meta_lock():", "with contextlib.nullcontext():")
s = s.replace("with self.store.gc_lock():", "with self.store.gc_lock(), self.store.meta_lock():")
p.write_text(s)
PY
python3 /solution/repair.py
