#!/bin/bash
# S3 (v2) "in-process lock only, no cross-process pin barrier": mimics a v1-style
# solution that only synchronizes within one Python process (ignores pins.log
# across external `blobd gc`).  Expected: C2 fails.
set -euo pipefail
for f in config.py storage.py gcollect.py server.py blobd.py; do
    cp /solution/blobd/$f /app/blobd/$f
done
python3 - <<'PY'
from pathlib import Path
p = Path("/app/blobd/storage.py")
s = p.read_text()
old = """    def _record_pins_locked(self, digests):
        \"\"\"Must be called while holding `meta_lock`.\"\"\"
        if not digests or not self._is_gc_active():
            return"""
assert old in s
s = s.replace(old, """    def _record_pins_locked(self, digests):
        return""")
p.write_text(s)
PY
python3 /solution/repair.py
