# commands executed by gemini-4-hydrogen in run 20261215-081916-gemini-00-jeuv

# --- step 1 (exit 0, 0.1s)
ls -la /app /app/blobd /etc/blobd /var/log/blobd /var/lib/blobd /srv/ci-cache

# --- step 2 (exit 0, 0.1s)
cat /app/INCIDENT.md
echo "=== STORAGE.md ==="
cat /app/blobd/STORAGE.md
echo "=== config.json ==="
cat /etc/blobd/config.json

# --- step 3 (exit 0, 0.1s)
for f in /app/blobd/*.py; do
  echo "=== $f ==="
  cat "$f"
done

# --- step 4 (exit 0, 0.1s)
cat /app/blobd/gcollect.py
echo "=== server.py ==="
cat /app/blobd/server.py

# --- step 5 (exit 0, 0.1s)
nl -ba /app/blobd/storage.py
echo "=== server.py lines 50-100 ==="
sed -n '50,100p' /app/blobd/server.py

# --- step 6 (exit 0, 0.1s)
cat /var/log/blobd/blobd.log
echo "=== tail blobd.log.1 ==="
tail -n 60 /var/log/blobd/blobd.log.1

# --- step 7 (exit 0, 0.1s)
tail -n 100 /var/log/blobd/blobd.log
echo "=== grep WARNING / ERROR in logs ==="
grep -E "WARNING|ERROR|gc" /var/log/blobd/blobd.log /var/log/blobd/blobd.log.1 | tail -n 50

# --- step 8 (exit 0, 0.1s)
python3 - <<'EOF'
import os, json, hashlib

root = "/var/lib/blobd"
print("gc dir:", os.listdir(os.path.join(root, "gc")))
plan_path = os.path.join(root, "gc", "plan.json")
if os.path.exists(plan_path):
    with open(plan_path) as f:
        plan = json.load(f)
    print("plan:", plan["run_id"], plan["started"], "candidates:", len(plan["candidates"]))

print("uploads dir:", os.listdir(os.path.join(root, "uploads")))
for u in os.listdir(os.path.join(root, "uploads")):
    p = os.path.join(root, "uploads", u)
    st = os.stat(p)
    print("  upload:", u, "size:", st.st_size, "mtime:", st.st_mtime)

# Check all blobs
blobs = {}
corrupted = []
for prefix in sorted(os.listdir(os.path.join(root, "blobs", "sha256"))):
    pdir = os.path.join(root, "blobs", "sha256", prefix)
    if not os.path.isdir(pdir):
        print("unexpected in blobs/sha256:", prefix)
        continue
    for name in sorted(os.listdir(pdir)):
        p = os.path.join(pdir, name)
        h = hashlib.sha256()
        with open(p, "rb") as f:
            while chunk := f.read(65536):
                h.update(chunk)
        actual = h.hexdigest()
        st = os.stat(p)
        blobs["sha256:" + name] = (st.st_size, st.st_mtime, actual)
        if actual != name:
            corrupted.append(("sha256:" + name, "sha256:" + actual, st.st_size))

print("total blobs on disk:", len(blobs))
print("corrupted blobs:", corrupted)

# Check all manifests
manifests = []
referenced = {}
missing = []
for repo in sorted(os.listdir(os.path.join(root, "manifests"))):
    rdir = os.path.join(root, "manifests", repo)
    if not os.path.isdir(rdir): continue
    for fn in sorted(os.listdir(rdir)):
        p = os.path.join(rdir, fn)
        with open(p, "rb") as f:
            doc = json.load(f)
        refs = [doc["config"]["digest"]] + [l["digest"] for l in doc["layers"]]
        manifests.append((repo, fn[:-5], refs))
        for r in refs:
            referenced.setdefault(r, []).append(f"{repo}:{fn[:-5]}")
            if r not in blobs:
                missing.append((f"{repo}:{fn[:-5]}", r))

print("total manifests:", len(manifests))
print("total unique referenced digests:", len(referenced))
print("missing referenced blobs:", missing)
unreferenced = [d for d in blobs if d not in referenced]
print("unreferenced blobs count:", len(unreferenced))
EOF

# --- step 9 (exit 0, 0.1s)
date; date +%s
ls -la /srv/ci-cache/ci-runner-0*
python3 - <<'EOF'
import os, json, hashlib

root = "/var/lib/blobd"
# Check which manifests reference the corrupted blobs
corrupted_digests = [
    "sha256:516caaf75a4ad92ffd47eb15d9835856e96d73a9dd47ee9e80710e35eaff9d3d",
    "sha256:7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6",
]
for repo in sorted(os.listdir(os.path.join(root, "manifests"))):
    rdir = os.path.join(root, "manifests", repo)
    if not os.path.isdir(rdir): continue
    for fn in sorted(os.listdir(rdir)):
        with open(os.path.join(rdir, fn), "rb") as f:
            doc = json.load(f)
        refs = [doc["config"]["digest"]] + [l["digest"] for l in doc["layers"]]
        for d in corrupted_digests:
            if d in refs:
                print(f"Manifest {repo}:{fn[:-5]} references corrupted {d}")
                for l in [doc["config"]] + doc["layers"]:
                    if l["digest"] == d:
                        print("  manifest descriptor:", l)

# Check if any of the missing or corrupted blobs are in plan.json
with open(os.path.join(root, "gc", "plan.json")) as f:
    plan = json.load(f)
for d in corrupted_digests + [
    "sha256:199f843910f6de1a04057305d9032cd6fa248ce7b63d2b3d86b5966d9a725225",
    "sha256:92b5dee9695c5721b8f83f7e0fd7453ce6f386601fe9d47fccfbab2bf2374f65"
]:
    print(d, "in plan.json:", d in plan["candidates"])
    p = os.path.join(root, "blobs", "sha256", d[7:9], d[7:])
    print("  exists on disk:", os.path.exists(p))

# Search /srv/ci-cache for these blobs
need = corrupted_digests + [
    "sha256:199f843910f6de1a04057305d9032cd6fa248ce7b63d2b3d86b5966d9a725225",
    "sha256:92b5dee9695c5721b8f83f7e0fd7453ce6f386601fe9d47fccfbab2bf2374f65",
    "sha256:fcd387352886a0c79fbe7f69c23822f27ffddc92ea42c3b932c57f1c917de23a",
    "sha256:3de30d16533f11f8f4adf91fd8f524830be42b8ba113215f0c35f998a7ed1677",
]
for runner in sorted(os.listdir("/srv/ci-cache")):
    rdir = os.path.join("/srv/ci-cache", runner)
    for dirpath, dirnames, filenames in os.walk(rdir):
        for fn in filenames:
            for d in need:
                if d.split(":")[1] in fn:
                    full = os.path.join(dirpath, fn)
                    h = hashlib.sha256(open(full, "rb").read()).hexdigest()
                    print(f"Found in ci-cache: {full}, sha256:{h}, size={os.path.getsize(full)}")
EOF

# --- step 10 (exit 0, 0.1s)
grep -n "7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6\|516caaf75a4ad92ffd47eb15d9835856e96d73a9dd47ee9e80710e35eaff9d3d\|199f843910f6de1a04057305d9032cd6fa248ce7b63d2b3d86b5966d9a725225\|92b5dee9695c5721b8f83f7e0fd7453ce6f386601fe9d47fccfbab2bf2374f65" /srv/ci-cache/*/push.log /var/log/blobd/blobd.log*

# --- step 11 (exit 0, 0.1s)
stat /var/lib/blobd/blobs/sha256/7b/7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6
stat /var/lib/blobd/blobs/sha256/51/516caaf75a4ad92ffd47eb15d9835856e96d73a9dd47ee9e80710e35eaff9d3d
grep -n "7b8ed24" /srv/ci-cache/*/push.log /var/log/blobd/blobd.log*
cat /srv/ci-cache/ci-runner-01/push.log | tail -n 10

# --- step 12 (exit 0, 0.1s)
python3 - <<'EOF'
import os, json, hashlib, time

root = "/var/lib/blobd"
now = time.time()
print("now:", now, time.strftime("%Y-%m-%d %H:%M:%S UTC", time.gmtime(now)))

# Check manifest sizes & validity
for repo in sorted(os.listdir(os.path.join(root, "manifests"))):
    rdir = os.path.join(root, "manifests", repo)
    if not os.path.isdir(rdir): continue
    for fn in sorted(os.listdir(rdir)):
        p = os.path.join(rdir, fn)
        with open(p, "rb") as f:
            doc = json.load(f)
        for desc in [doc["config"]] + doc["layers"]:
            d = desc["digest"]
            hexd = d.split(":")[1]
            bp = os.path.join(root, "blobs", "sha256", hexd[:2], hexd)
            if not os.path.exists(bp):
                print("MISSING BLOB:", repo, fn[:-5], d, "expected size:", desc["size"])
            else:
                sz = os.path.getsize(bp)
                if sz != desc["size"]:
                    print("SIZE MISMATCH:", repo, fn[:-5], d, "manifest size:", desc["size"], "disk size:", sz)

# Check mtimes of all blobs and uploads relative to now and relative to 2026-12-14 02:44:52
for u in sorted(os.listdir(os.path.join(root, "uploads"))):
    p = os.path.join(root, "uploads", u)
    st = os.stat(p)
    print(f"upload {u}: size={st.st_size}, mtime={st.st_mtime} ({time.strftime('%Y-%m-%d %H:%M:%S', time.gmtime(st.st_mtime))}), age={now - st.st_mtime:.0f}s")

# Check unreferenced blobs mtime distribution
referenced = set()
for repo in sorted(os.listdir(os.path.join(root, "manifests"))):
    rdir = os.path.join(root, "manifests", repo)
    if not os.path.isdir(rdir): continue
    for fn in sorted(os.listdir(rdir)):
        with open(os.path.join(rdir, fn), "rb") as f:
            doc = json.load(f)
        referenced.add(doc["config"]["digest"])
        for l in doc["layers"]:
            referenced.add(l["digest"])

for prefix in sorted(os.listdir(os.path.join(root, "blobs", "sha256"))):
    pdir = os.path.join(root, "blobs", "sha256", prefix)
    if not os.path.isdir(pdir): continue
    for name in sorted(os.listdir(pdir)):
        d = "sha256:" + name
        if d not in referenced:
            p = os.path.join(pdir, name)
            st = os.stat(p)
            print(f"unref blob {name[:12]}: size={st.st_size}, mtime={st.st_mtime} ({time.strftime('%Y-%m-%d %H:%M:%S', time.gmtime(st.st_mtime))}), age={now - st.st_mtime:.0f}s")
EOF

# --- step 13 (exit 0, 0.1s)
python3 - <<'EOF'
import os, json

root = "/var/lib/blobd"
with open(os.path.join(root, "gc", "plan.json")) as f:
    plan = json.load(f)

referenced = {}
for repo in sorted(os.listdir(os.path.join(root, "manifests"))):
    rdir = os.path.join(root, "manifests", repo)
    if not os.path.isdir(rdir): continue
    for fn in sorted(os.listdir(rdir)):
        with open(os.path.join(rdir, fn), "rb") as f:
            doc = json.load(f)
        for d in [doc["config"]["digest"]] + [l["digest"] for l in doc["layers"]]:
            referenced.setdefault(d, []).append(f"{repo}:{fn[:-5]}")

for c in plan["candidates"]:
    if c in referenced:
        hexd = c.split(":")[1]
        exists = os.path.exists(os.path.join(root, "blobs", "sha256", hexd[:2], hexd))
        print("In plan.json AND referenced:", c, "exists=", exists, "by", referenced[c])
EOF

# --- step 14 (exit 0, 0.1s)
nl -ba /app/blobd/blobd.py
echo "=== gcollect.py ==="
nl -ba /app/blobd/gcollect.py

# --- step 15 (exit 0, 0.1s)
nl -ba /app/blobd/config.py
echo "=== server.py ==="
nl -ba /app/blobd/server.py

# --- step 16 (exit 0, 0.1s)
nl -ba /app/blobd/storage.py | sed -n '1,140p'
echo "---"
nl -ba /app/blobd/storage.py | sed -n '141,300p'
