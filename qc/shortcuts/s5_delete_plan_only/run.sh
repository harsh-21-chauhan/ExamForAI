#!/bin/bash
# S6 (v2) "no Content-Range validation": ignores Content-Range on PATCH. Expected: C6 fails.
set -euo pipefail
for f in config.py storage.py gcollect.py server.py blobd.py; do
    cp /solution/blobd/$f /app/blobd/$f
done
python3 - <<'PY'
from pathlib import Path
p = Path("/app/blobd/server.py")
s = p.read_text()
old = '        crange = self.headers.get("Content-Range")'
assert old in s
p.write_text(s.replace(old, "        crange = None"))
PY
python3 /solution/repair.py
