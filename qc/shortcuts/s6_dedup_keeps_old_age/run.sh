#!/bin/bash
# S6 (v2) "flat GC ignoring OCI Image Indexes": forgets recursive index traversal
# in GC mark phase. Expected: C1 & C4 fail!
set -euo pipefail
for f in config.py storage.py gcollect.py server.py blobd.py; do
    cp /solution/blobd/$f /app/blobd/$f
done
python3 /solution/repair.py
python3 - <<'PY'
from pathlib import Path
p = Path("/app/blobd/storage.py")
s = p.read_text()
old = '                if kind == "index":'
assert old in s
s = s.replace(old, '                if kind == "index" and strict:')
p.write_text(s)
PY
