"""Configuration loading for blobd (reference solution v2)."""
import json

DEFAULTS = {
    "gc_grace_seconds": 3600,
    "gc_max_deletes_per_sec": 0.0,
    "max_manifest_bytes": 1024 * 1024,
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
