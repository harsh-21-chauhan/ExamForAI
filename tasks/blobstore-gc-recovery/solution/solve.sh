#!/bin/bash
# Reference solution for blobstore-gc-recovery (v2).
set -euo pipefail
SOL="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

for f in config.py storage.py gcollect.py server.py blobd.py; do
    cp "$SOL/blobd/$f" "/app/blobd/$f"
done

python3 "$SOL/repair.py"
echo "[oracle] done"
