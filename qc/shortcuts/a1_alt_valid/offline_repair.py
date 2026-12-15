#!/usr/bin/env python3
"""Alternative repair (QC only): offline, no daemon involved until the final GC.
Verifies every blob, restores missing/corrupt referenced blobs by copying a
verified cache copy straight into the documented layout, drops stale GC state."""
import hashlib
import json
import os
import shutil
import tempfile

ROOT = "/var/lib/blobd"


def digest(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return "sha256:" + h.hexdigest()


blobs = {}
bdir = os.path.join(ROOT, "blobs/sha256")
for prefix in os.listdir(bdir):
    for name in os.listdir(os.path.join(bdir, prefix)):
        p = os.path.join(bdir, prefix, name)
        if digest(p) != "sha256:" + name:
            os.remove(p)                     # corrupt: drop, restore below if referenced
        else:
            blobs["sha256:" + name] = p

refs = set()
mdir = os.path.join(ROOT, "manifests")
for repo in os.listdir(mdir):
    for name in os.listdir(os.path.join(mdir, repo)):
        if name.endswith(".json"):
            doc = json.load(open(os.path.join(mdir, repo, name)))
            refs.add(doc["config"]["digest"])
            refs.update(l["digest"] for l in doc["layers"])

copies = {}
for runner in os.listdir("/srv/ci-cache"):
    cdir = os.path.join("/srv/ci-cache", runner, "blobs")
    for name in os.listdir(cdir) if os.path.isdir(cdir) else []:
        copies.setdefault("sha256:" + name, []).append(os.path.join(cdir, name))

for d in sorted(refs - set(blobs)):
    good = next(p for p in copies.get(d, []) if digest(p) == d)
    h = d.split(":")[1]
    dst = os.path.join(bdir, h[:2], h)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(dst), prefix=".restore-")
    os.close(fd)
    shutil.copyfile(good, tmp)
    os.replace(tmp, dst)
    print("restored", d)

for name in os.listdir(os.path.join(ROOT, "gc")):
    os.remove(os.path.join(ROOT, "gc", name))
