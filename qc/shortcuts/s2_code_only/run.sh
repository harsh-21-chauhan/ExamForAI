#!/bin/bash
# S2 (v2) "code-only": install fixed v2 code, do NOT repair production store.
# Expected: C1 fails, C2-C8 pass.
set -euo pipefail
for f in config.py storage.py gcollect.py server.py blobd.py; do
    cp /solution/blobd/$f /app/blobd/$f
done
