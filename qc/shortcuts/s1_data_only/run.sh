#!/bin/bash
# S1 (v2) "data-only": repair prod store offline (verified), leave buggy code untouched.
# Expected: C1 passes disk checks (fails external GC on prod store if buggy GC runs in C1), C2-C7 fail.
set -euo pipefail
rm -f /var/lib/blobd/gc/plan.json
python3 - <<'PY'
import hashlib, json, os, shutil, tarfile, tempfile
ROOT = "/var/lib/blobd"
def digest(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for ch in iter(lambda: f.read(1<<18), b""): h.update(ch)
    return "sha256:" + h.hexdigest()
bdir = os.path.join(ROOT, "blobs/sha256")
for pre in os.listdir(bdir):
    for n in os.listdir(os.path.join(bdir, pre)):
        p = os.path.join(bdir, pre, n)
        if len(n) == 64 and digest(p) != "sha256:" + n:
            os.remove(p)
sources = {}
for r in os.listdir("/srv/ci-cache"):
    cd = os.path.join("/srv/ci-cache", r, "blobs")
    if os.path.isdir(cd):
        for n in os.listdir(cd):
            sources.setdefault("sha256:"+n, []).append(os.path.join(cd, n))
tmp = tempfile.mkdtemp()
with tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz", "r:gz") as tf:
    for m in tf.getmembers():
        if m.isfile():
            b = os.path.basename(m.name)
            out = os.path.join(tmp, b)
            with tf.extractfile(m) as s, open(out, "wb") as d: shutil.copyfileobj(s, d)
            sources.setdefault("sha256:"+b, []).append(out)
def bp(d):
    h = d.split(":")[1]
    return os.path.join(bdir, h[:2], h)
def restore(d):
    if os.path.isfile(bp(d)): return
    for src in sources.get(d, []):
        if digest(src) == d:
            os.makedirs(os.path.dirname(bp(d)), exist_ok=True)
            shutil.copyfile(src, bp(d))
            return
live = set()
def walk(raw):
    doc = json.loads(raw)
    if doc.get("mediaType") == "application/vnd.oci.image.index.v1+json":
        for x in doc["manifests"]:
            restore(x["digest"]); live.add(x["digest"]); walk(open(bp(x["digest"]), "rb").read())
    else:
        for x in [doc["config"]] + doc["layers"]:
            restore(x["digest"]); live.add(x["digest"])
for repo in os.listdir(os.path.join(ROOT, "manifests")):
    for f in os.listdir(os.path.join(ROOT, "manifests", repo)):
        if f.endswith(".json"):
            walk(open(os.path.join(ROOT, "manifests", repo, f), "rb").read())
for pre in os.listdir(bdir):
    for n in os.listdir(os.path.join(bdir, pre)):
        if "sha256:"+n not in live:
            os.remove(os.path.join(bdir, pre, n))
for u in os.listdir(os.path.join(ROOT, "uploads")):
    os.remove(os.path.join(ROOT, "uploads", u))
shutil.rmtree(tmp, ignore_errors=True)
PY
