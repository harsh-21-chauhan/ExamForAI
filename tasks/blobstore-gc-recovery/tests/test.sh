#!/bin/bash
# Verifier entry point for blobstore-gc-recovery (runs in the separate verifier
# container; the agent's /app/blobd and /var/lib/blobd arrive as artifacts).
# Exit 0 with a reward file on a graded run; exit 2 (no reward) on verifier errors.
set -uo pipefail
unset PYTHONPATH PYTHONHOME

if [ "$(id -u)" -ne 0 ] || [ -L /logs/verifier ]; then
    echo "verifier requires root and a non-symlink /logs/verifier" >&2
    exit 2
fi
mkdir -p /logs/verifier && chmod 700 /logs/verifier || exit 2
rm -f /logs/verifier/reward.txt /logs/verifier/reward.json /logs/verifier/criteria.json

if [ ! -f /app/blobd/blobd.py ] || [ ! -d /var/lib/blobd ]; then
    echo "artifacts missing: /app/blobd/blobd.py and /var/lib/blobd are required" >&2
    printf '0\n' > /logs/verifier/reward.txt
    printf '{"reward": 0, "error": "artifacts missing"}\n' > /logs/verifier/reward.json
    exit 0
fi

cd /tests
python3 -m pytest /tests/test_blobd.py -p no:cacheprovider -rA -v \
    --junitxml=/logs/verifier/junit.xml 2>&1 | tee /logs/verifier/pytest.log
status=${PIPESTATUS[0]}
if [ "$status" -gt 1 ]; then
    echo "pytest did not complete (exit $status): verifier error, no reward written" >&2
    exit 2
fi
python3 /tests/lib/score.py /logs/verifier/junit.xml /logs/verifier || exit 2
