#!/bin/bash
# S5 (v2) "buffered uploads": buffers request bodies in memory. Expected: C7 fails.
set -euo pipefail
for f in config.py storage.py gcollect.py server.py blobd.py; do
    cp /solution/blobd/$f /app/blobd/$f
done
python3 - <<'PY'
from pathlib import Path
p = Path("/app/blobd/storage.py")
s = p.read_text()
old = """                    remaining = length
                    while remaining > 0:"""
assert old in s
s = s.replace(old, """                    import io
                    rfile = io.BytesIO(rfile.read(length))
                    remaining = length
                    while remaining > 0:""")
p.write_text(s)
PY
python3 /solution/repair.py
