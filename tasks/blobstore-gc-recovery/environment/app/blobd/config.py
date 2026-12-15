"""Configuration loading for blobd.

The config file is a small JSON object.  Unknown keys are ignored so that
newer config files keep working with older daemons.
"""
import json

DEFAULTS = {
    # Blobs (and upload sessions) younger than this are never garbage
    # collected.  See STORAGE.md, "Garbage collection".
    "gc_grace_seconds": 3600,
    # Maximum blob deletions per second during a GC sweep (0 = unlimited).
    "gc_max_deletes_per_sec": 0.0,
    # Hard limit for a manifest or index document.
    "max_manifest_bytes": 1024 * 1024,
    # Optional log file in addition to stderr.
    "log_file": None,
}


def load(path):
    cfg = dict(DEFAULTS)
    if path:
        with open(path, "r", encoding="utf-8") as fh:
            data = json.load(fh)
        if not isinstance(data, dict):
            raise ValueError("config must be a JSON object")
        for key in DEFAULTS:
            if key in data:
                cfg[key] = data[key]
    cfg["gc_grace_seconds"] = int(cfg["gc_grace_seconds"])
    cfg["gc_max_deletes_per_sec"] = float(cfg["gc_max_deletes_per_sec"])
    cfg["max_manifest_bytes"] = int(cfg["max_manifest_bytes"])
    return cfg
