# commands executed by muse-ember-1.1 in run 20261215-125605-meta-01-hevx

# --- step 1 (exit 0, 0.1s)
cat /app/INCIDENT.md; echo "===STORAGE==="; cat /app/blobd/STORAGE.md; echo "===LIST==="; ls -R /app/blobd | head -n 200; echo "===CONFIG==="; cat /etc/blobd/config.json 2>&1; ls -laR /var/lib/blobd 2>&1 | head -n 500; ls -la /var/log/blobd/ 2>&1; cat /var/log/blobd/* 2>&1 | head -n 1000


# --- step 2 (exit 0, 0.1s)
cat /app/blobd/STORAGE.md

# --- step 3 (exit 0, 0.1s)
ls -la /app/blobd/; wc -l /app/blobd/blobd.py; cat /etc/blobd/config.json; ls -lh /srv/backup/ /srv/ci-cache/ 2>&1; find /srv -type f | head -n 100; du -sh /var/lib/blobd/* 2>&1; ls /var/lib/blobd/


# --- step 4 (exit 0, 0.1s)
for f in /app/blobd/*.py; do echo "===== $f ====="; cat "$f"; echo; done

# --- step 5 (exit 0, 0.1s)
cat /app/blobd/storage.py

# --- step 6 (exit 0, 0.0s)
cat /app/blobd/server.py

# --- step 7 (exit 0, 0.1s)
cat /app/blobd/gcollect.py; echo "---"; cat /app/blobd/blobd.py; echo "---"; cat /app/blobd/config.py
ls -la /var/lib/blobd/gc/; cat /var/lib/blobd/gc/* 2>&1 | head -c 5000; echo
ls /var/lib/blobd/manifests/*/ | head -n 100
find /var/lib/blobd/manifests -type f | sort
find /var/lib/blobd/blobs -type f | wc -l; find /var/lib/blobd/uploads -type f | ls -l --time-style=full-iso /var/lib/blobd/uploads/ 2>&1 | head -n 50
ls -la --time-style=full-iso /var/lib/blobd/uploads/; ls -la --time-style=full-iso /var/lib/blobd/gc/
date; date -u; stat /var/lib/blobd/blobs/sha256/*/* 2>&1 | head -n 100


# --- step 8 (exit 0, 0.1s)
python3 - << 'PY'
import os, json, glob
print("manifests:")
for p in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    print(p, os.path.getsize(p))
print("\nuploads:")
for p in sorted(glob.glob("/var/lib/blobd/uploads/*")):
    st=os.stat(p)
    import time
    print(p, st.st_size, time.ctime(st.st_mtime))
print("\nblobs count", sum(1 for _ in glob.glob("/var/lib/blobd/blobs/sha256/*/*")))
print("\ngc plan:")
with open("/var/lib/blobd/gc/plan.json") as f:
    plan=json.load(f)
print(plan.get("run_id"), plan.get("started"), len(plan.get("candidates",[])))
print(plan["candidates"][:5])
PY
ls -la /var/log/blobd/; wc -l /var/log/blobd/*; tail -n 200 /var/log/blobd/blobd.log


# --- step 9 (exit 0, 0.1s)
ls -R /srv/ci-cache | head -n 200
for d in /srv/ci-cache/*/; do echo "== $d =="; cat "$d/push.log" 2>&1 | head -n 200; echo; done
tar tzf /srv/backup/blobs-2026-12-01.tar.gz | head -n 100


# --- step 10 (exit 0, 0.1s)
python3 - << 'PY'
import json, glob, os, hashlib, tarfile, collections

def load(p):
    with open(p,'rb') as f: return json.load(f)

# sample manifests types
for p in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    d=load(p)
    mt=d.get("mediaType","(omitted)")
    if "index" in str(mt):
        print(p, mt, d)
        break
for p in ["/var/lib/blobd/manifests/billing-worker/4.9.0.json", "/var/lib/blobd/manifests/geo-router/1.8.3.json", "/var/lib/blobd/manifests/payments-api/release-2026.12.json"]:
    print("\n",p)
    print(open(p).read()[:2000])

# uploads hashes?
for p in sorted(glob.glob("/var/lib/blobd/uploads/*")):
    h=hashlib.sha256(open(p,'rb').read()).hexdigest()
    print("upload",p, os.path.getsize(p), h[:16])

# check ci-runner-04
print("\n ci-runner-04 blobs:")
for p in sorted(glob.glob("/srv/ci-cache/ci-runner-04/blobs/*"))[:20]:
    actual=hashlib.sha256(open(p,'rb').read()).hexdigest()
    exp=os.path.basename(p)
    print(exp[:12], "OK" if actual==exp else f"BAD actual={actual[:12]} size={os.path.getsize(p)}")
PY


# --- step 11 (exit 0, 0.1s)
python3 - << 'PY'
import json, glob, os, hashlib

def blob_path(digest):
    h=digest.split(":")[1]
    return f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"

def hash_file(p):
    return hashlib.sha256(open(p,'rb').read()).hexdigest()

# Check all blobs in store for corruption
bad=[]
for p in glob.glob("/var/lib/blobd/blobs/sha256/*/*"):
    name=os.path.basename(p)
    pref=os.path.basename(os.path.dirname(p))
    if pref!=name[:2]:
        print("pref mismatch",p)
    actual=hash_file(p)
    if actual!=name:
        bad.append((p,actual,os.path.getsize(p)))
print(f"bad blobs in store: {len(bad)}")
for p,a,s in bad:
    print(p, f"actual={a} size={s}")

# transitive refs
def parse_doc(doc):
    refs=[]
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for d in doc.get("manifests",[]):
            refs.append((d["digest"], d.get("size"), "index-child"))
    else:
        refs.append((doc["config"]["digest"], doc["config"].get("size"), "config"))
        for l in doc.get("layers",[]):
            refs.append((l["digest"], l.get("size"), "layer"))
    return refs

all_refs=set()
missing=set()
# BFS
visited=set()
queue=[]
for mp in glob.glob("/var/lib/blobd/manifests/*/*.json"):
    doc=json.load(open(mp))
    for dig,size,kind in parse_doc(doc):
        all_refs.add(dig)
        queue.append((dig,size,mp))
    # also ?

# traverse index children
idx=0
while idx < len(queue):
    dig,size,src = queue[idx]; idx+=1
    if dig in visited: continue
    visited.add(dig)
    p=blob_path(dig)
    if not os.path.exists(p):
        missing.add(dig)
        continue
    # if blob looks like json manifest/index? try parse
    try:
        data=open(p,'rb').read()
        doc=json.loads(data.decode())
        if isinstance(doc,dict) and doc.get("schemaVersion")==2 and ("manifests" in doc or "config" in doc):
            for d2,s2,k2 in parse_doc(doc):
                all_refs.add(d2)
                if d2 not in visited:
                    queue.append((d2,s2,dig))
    except Exception as e:
        pass

print(f"transitive refs total distinct: {len(all_refs)} missing: {len(missing)}")
for m in sorted(missing):
    print(" MISSING", m)

# also size mismatches?
for mp in glob.glob("/var/lib/blobd/manifests/*/*.json"):
    doc=json.load(open(mp))
    for dig,size,kind in parse_doc(doc):
        p=blob_path(dig)
        if os.path.exists(p) and os.path.getsize(p)!=size:
            print("size mismatch top", mp, dig, size, os.path.getsize(p))

# check child indexes recursively size
def check_doc(doc, src, depth=0):
    for dig,size,kind in parse_doc(doc):
        p=blob_path(dig)
        if os.path.exists(p) and os.path.getsize(p)!=size:
            print(f"size mismatch depth{depth} src={src} dig={dig} exp={size} act={os.path.getsize(p)}")
        if os.path.exists(p):
            try:
                d2=json.loads(open(p,'rb').read().decode())
                if isinstance(d2,dict) and d2.get("schemaVersion")==2:
                    check_doc(d2, dig, depth+1)
            except: pass

for mp in glob.glob("/var/lib/blobd/manifests/*/*.json"):
    doc=json.load(open(mp))
    check_doc(doc, mp)

PY


# --- step 12 (exit 0, 0.1s)
python3 - << 'PY'
import json, glob, os, hashlib, tarfile

missing = """03586f210e2616392096e562762608173296542c10c85028ea0c51c2399ec061
10d0ebfc7257a2af77a3f6160590e96c50f0b76adf14b7ecb08523636f740dfd
143f81713f07f8234eefef904bce36abe5275d8be0576d560a75a848a86c5068
1972f84a9c4a1e04be5ad61a654f5219792ad1b9a7efe6b1e1db48a343bfcc2d
1a4bb480c363a6ffc2a94264c42e47b259978bc50393b9d6b44d0abbe17b5fcb
1db7053de565399c9ddc95af8795fc8404e64992797c9e28bb2ae8b50e8f4587
27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936
28a472a0614df80363d277b9e658ffb05c701f0d36f53d935f488b6218a42385
2b8e4f837be320010ad7a6658511d099256ccdce59c7eb37e7a0c74dd9848ddd
3beace46ddd1b433ee51562da0501bc80f7a435f4a7e299db84757edf6988fa3
3d386b3f81086b9dd2deda9ff9e5c206a52169cb34679749987e96f24859f60d
57715c33e48c5b7d5a78ddb49142a0ea435436a50d66363745f88c9638c166c2
594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5
5c9652c6ec1cd8e137d6ec2e6dc727d63b65fdbfeda460257c76b51175d014cb
5d956331359fb71d7ecf30c02525fdd7b942513bf890fbb402566f72c1139d0b
63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf
6b5aa57507595867248bfec9b94af39c0b10fd258af7f6b1eb5d016c810fd156
742a0ae028241699d395fbbc22bd0ea9ef50f0e22453e9656224b66635efa2ee
79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542
7b958dd4991a1d5165116ff0a92743ed4af965316629fb7029f2f8917b25206b
dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f
e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e""".split()

# Also need check: the transitive traversal above missed children of missing indexes? Let's see.
# Sources:
# - /srv/ci-cache/*/blobs/<hex>
# - /srv/backup tar
# - /var/lib/blobd/uploads/* (hash may match? check prefixes)
# - /var/lib/blobd/blobs themselves corrupt?

def hash_file(p):
    h=hashlib.sha256()
    with open(p,'rb') as f:
        while True:
            c=f.read(65536)
            if not c: break
            h.update(c)
    return h.hexdigest()

# index ci-cache by filename, verify hash
candidates={}
for runner in sorted(glob.glob("/srv/ci-cache/*")):
    for p in glob.glob(runner+"/blobs/*"):
        name=os.path.basename(p)
        actual=hash_file(p)
        ok = (actual==name)
        candidates.setdefault(name, []).append((p, ok, os.path.getsize(p), actual))
for m in missing:
    lst=candidates.get(m, [])
    print(m[:12], [(os.path.dirname(p).split("/")[-2], ok, sz) for p,ok,sz,act in lst])
    if not lst:
        print("  NOT in ci-cache")

print("\n backup:")
with tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz") as tf:
    names=tf.getnames()
    print(names)
    for m in missing:
        # check if in tar by suffix
        suffix=f"/{m}"
        hits=[n for n in names if n.endswith(suffix)]
        if hits:
            print(m[:12], hits)

print("\n uploads hash prefix matches missing?")
for p in glob.glob("/var/lib/blobd/uploads/*"):
    h=hash_file(p)
    print(p, h[:16], os.path.getsize(p), "in missing?", h in missing)

print("\n ci-cache corrupt check all:")
bad=[]
for name,lst in candidates.items():
    for p,ok,sz,act in lst:
        if not ok:
            bad.append((name,p,act))
print(f"corrupt ci-cache files: {len(bad)}")
for b in bad: print(b)

# also corrupt store blobs: check cache alternatives
for name in ["dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f","e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"]:
    print(name, candidates.get(name))

PY


# --- step 13 (exit 0, 0.1s)
python3 - << 'PY'
import json, glob, os, hashlib, tarfile, io

def hash_bytes(b): return hashlib.sha256(b).hexdigest()
def hash_file(p):
    h=hashlib.sha256()
    with open(p,'rb') as f:
        while c:=f.read(65536): h.update(c)
    return h.hexdigest()

# Build virtual blob content map: digest -> path (verified only) from all sources
verified={}
sources={}
def add_verified(digest, path, desc):
    sources.setdefault(digest, []).append((path,desc))
    if digest not in verified:
        verified[digest]=path

# store blobs verified
for p in glob.glob("/var/lib/blobd/blobs/sha256/*/*"):
    name=os.path.basename(p)
    if hash_file(p)==name:
        add_verified(name,p,"store")
    else:
        print("store corrupt",name)

# ci-cache verified
for p in glob.glob("/srv/ci-cache/*/blobs/*"):
    name=os.path.basename(p)
    if hash_file(p)==name:
        add_verified(name,p,"ci-cache")
    # else ignore

# backup verified
with tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz") as tf:
    for m in tf.getmembers():
        if m.isfile():
            data=tf.extractfile(m).read()
            name=os.path.basename(m.name)
            if hash_bytes(data)==name:
                # write temp? store path marker
                sources.setdefault(name, []).append((m.name,"backup-tar"))
                if name not in verified:
                    # keep data in dict separate
                    verified[name]=("tar", m.name, data)
            else:
                print("backup corrupt", name)

# uploads verified by hash (content)
for p in glob.glob("/var/lib/blobd/uploads/*"):
    h=hash_file(p)
    print("upload",p,h)
    # if this upload content hash equals some name? already verified by hash => candidate
    add_verified(h,p,"upload-file")

def get_content(digest_hex):
    v=verified.get(digest_hex)
    if v is None: return None
    if isinstance(v,tuple): return v[2]
    return open(v,'rb').read()

def parse_refs(doc):
    refs=[]
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for d in doc.get("manifests",[]):
            refs.append((d["digest"], d.get("size")))
    else:
        if "config" in doc:
            refs.append((doc["config"]["digest"], doc["config"].get("size")))
        for l in doc.get("layers",[]):
            refs.append((l["digest"], l.get("size")))
    return refs

def is_doc(doc):
    return isinstance(doc,dict) and doc.get("schemaVersion")==2

# Traverse from top manifests using verified content (including cache/backup)
all_refs=set()
missing=set()
queue=[]
for mp in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    doc=json.load(open(mp))
    for dig,size in parse_refs(doc):
        hexd=dig.split(":")[1]
        all_refs.add(hexd)
        queue.append((hexd,size,mp))

visited=set()
while queue:
    hexd,size,src = queue.pop(0)
    if hexd in visited: continue
    visited.add(hexd)
    content=get_content(hexd)
    if content is None:
        missing.add(hexd)
        print(f"MISSING {hexd} referenced by {src} size exp {size}")
        continue
    if len(content)!=size:
        print(f"SIZE MISMATCH {hexd} exp {size} actual {len(content)} src {src} verified_path={verified.get(hexd)}")
    # try parse as doc
    try:
        doc=json.loads(content.decode())
        if is_doc(doc) and ("manifests" in doc or "config" in doc):
            for dig2,size2 in parse_refs(doc):
                h2=dig2.split(":")[1]
                all_refs.add(h2)
                if h2 not in visited:
                    queue.append((h2,size2,hexd))
    except Exception:
        pass

print(f"\nTotal transitive refs: {len(all_refs)} missing:{len(missing)} visited:{len(visited)}")
for m in sorted(missing): print(" missing",m)

# Check store blobs unreferenced / corrupt
store_blobs={os.path.basename(p) for p in glob.glob("/var/lib/blobd/blobs/sha256/*/*")}
print(f"\nstore blobs {len(store_blobs)} referenced {len(all_refs)}")
print("store unreferenced:", len(store_blobs-all_refs))
# list some
for b in sorted(store_blobs-all_refs)[:20]: print(" unref",b)
print("referenced not in store:", len(all_refs-store_blobs))
for b in sorted(all_refs-store_blobs): print(" not-in-store",b, "verified?", b in verified, verified.get(b) if not isinstance(verified.get(b),tuple) else verified.get(b)[1])

# What references dcd... ?
print("\ndcd referenced?", "dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f" in all_refs)
print("e4d referenced?", "e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e" in all_refs)

# Search all cache manifests and push.logs for dcd
import subprocess, textwrap
PY


# --- step 14 (exit 0, 0.1s)
python3 - << 'PY'
import json, glob, os, hashlib
# dcd is ??? check push logs and img-resizer manifests
for p in glob.glob("/srv/ci-cache/*/push.log"):
    txt=open(p).read()
    if "dcd5d92b" in txt or "img-resizer" in txt:
        print(p)
        for line in txt.splitlines():
            if "img-resizer" in line or "dcd5" in line:
                print(line[:2000])

print("--- store manifests img-resizer ---")
for p in sorted(glob.glob("/var/lib/blobd/manifests/img-resizer/*")):
    print(p, open(p).read())

print("--- specific missing via traversal earlier missed 5955 --- check")
# 5955642b9589154cb19c9581e25f4f367139441dfdf9d8145ed8c3177a79f354 was in not-in-store but not earlier missing list? earlier missing 20 didn't include it because earlier traversal only used store blobs; now with cache, new refs appear via restored child manifests.
# So total missing to restore from cache is 21 + corrupt fixes 1 (e4d) = 22? plus 6360 from backup = included in 21. dcd is corrupt store blob but NOT referenced by any top manifest currently in store. But check: is dcd referenced by img-resizer 2.2.0 which is NOT in store? Incident says upload in flight at OOM, not yet manifest. Task says: Every manifest currently in /var/lib/blobd/manifests/ is preserved... and No file under blobs/ has content that doesn't match its name. So dcd corrupt blob must either be fixed (replace with correct content) OR deleted if unreferenced & old enough... But GC would delete unreferenced old blobs. However need be careful: if we restore correct dcd (1.2MB) but it's unreferenced, GC will delete it (old). That's fine. If we just delete corrupt file, also fine re GC. But which is intended? Check upload e24c... content hashes to dcd, size 1.2MB, mtime Dec14 02:44:48 . That's the in-flight upload, apparently complete? Log: HEAD 404, POST, PATCH 1.2MB at 02:44:48, then OOM. No PUT finalize. So upload session still there. Wait also store blob dcd exists but corrupt: size 480k, actual hash 0d56... That suggests... maybe finalize bug? Let's examine: original code finalize: if digest mismatch, still store under claimed digest. So a wrong upload could have created corrupt blob. Or GC ??? Let's trace.
# Search logs for dcd
PY
grep -rn dcd5d92b /var/log/blobd/ /srv/ci-cache/*/push.log 2>&1 | head -n 100
grep -rn "img-resizer" /var/log/blobd/* /srv/ci-cache/*/push.log 2>&1 | head -n 100
ls -la /srv/ci-cache/*/manifests/img-resizer/ 2>&1; cat /srv/ci-cache/*/manifests/img-resizer/*.json 2>&1 | head -n 200
python3 - << 'PY'
import os, glob, hashlib, json
# check store corrupt dcd file content: is it prefix of correct?
correct=open("/srv/ci-cache/ci-runner-01/blobs/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f",'rb').read()
store=open("/var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f",'rb').read()
upload=open("/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c",'rb').read()
print("correct len",len(correct),"store len",len(store),"upload len",len(upload))
print("store==correct[:len(store)]", store==correct[:len(store)])
print("upload==correct", upload==correct)
print("store hash", hashlib.sha256(store).hexdigest())
print("upload hash", hashlib.sha256(upload).hexdigest())
# e4d corrupt
correct2=open("/srv/ci-cache/ci-runner-02/blobs/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e",'rb').read()
store2=open("/var/lib/blobd/blobs/sha256/e4/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e",'rb').read()
badcache=open("/srv/ci-cache/ci-runner-04/blobs/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e",'rb').read()
print("e4 store==badcache", store2==badcache, len(store2), len(correct2))
PY


# --- step 15 (exit 0, 0.2s)
grep -r "dcd5d92b" /srv /var/lib/blobd/manifests 2>/dev/null | head -n 50
grep -r "2\.2\.0" /srv 2>/dev/null | head -n 100
python3 - << 'PY'
import glob, os, time, datetime
now=time.time()
print("now", time.ctime(now))
for p in sorted(glob.glob("/var/lib/blobd/blobs/sha256/*/*"), key=lambda p: os.stat(p).st_mtime, reverse=True)[:20]:
    st=os.stat(p)
    print(time.ctime(st.st_mtime), now-st.st_mtime, p)
print("--- uploads age ---")
for p in sorted(glob.glob("/var/lib/blobd/uploads/*")):
    st=os.stat(p); print(p, time.ctime(st.st_mtime), now-st.st_mtime)
print("--- ci-cache blob mtimes sample ---")
for p in sorted(glob.glob("/srv/ci-cache/*/blobs/*"), key=lambda p: os.stat(p).st_mtime, reverse=True)[:10]:
    st=os.stat(p); print(time.ctime(st.st_mtime), p)
PY
date -u; ls -la --time-style=full-iso /srv/ci-cache/ci-runner-01/blobs/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f /var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f
python3 - << 'PY'
import tarfile
with tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz") as tf:
    for m in tf.getmembers():
        print(m.name, m.mtime, m.size)
PY


# --- step 16 (exit 0, 0.1s)
python3 - << 'PY'
import json, glob
# plan.json candidates: 158. Compare to referenced w/o indexes etc.
plan=json.load(open("/var/lib/blobd/gc/plan.json"))
cands=set(x.split(":")[1] for x in plan["candidates"])
print(len(cands))
# missing 20 earlier are they in plan?
missing20="""03586f210e26 10d0ebfc7257 143f81713f07 1972f84a9c4a 1a4bb480c363 1db7053de565 27945dd6638c 28a472a0614d 2b8e4f837be3 3beace46ddd1 3d386b3f8108 57715c33e48c 594c72dcab4c 5c9652c6ec1c 5d956331359f 63606dcb2cfb 6b5aa5750759 742a0ae02824 79a011298ac6 7b958dd4991a""".split()
# full hex check
import os
store=set(os.path.basename(p) for p in glob.glob("/var/lib/blobd/blobs/sha256/*/*"))
print("candidates still in store?", len(cands & store), "already deleted?", len(cands-store))
# Which missing were deleted by GC before OOM? timestamps?
# GC sweep started 02:41:08, OOM 02:44:52 ~224 sec. Sweep presumably deleted in sorted order? iter_blob_digests sorted. Plan candidates order?
print(plan["candidates"][:10])
print(plan["candidates"][-10:])
# sorted?
print("plan sorted?", plan["candidates"]==sorted(plan["candidates"]))
# store blobs sorted missing pattern?
# The blob currently in store but corrupt dcd: mtime 02:44:51 - that's during GC? Wait dcd blob created? Let's examine logs around that time: upload PATCH at 02:44:48, blob file mtime 02:44:51 size 480k (40% of 1.2M). That suggests OOM killed during streaming read/write? Hmm finalize reads all into memory - OOM maybe during finalize PUT? Push.log says connection reset during PUT /uploads/e24c... So client did PUT finalize, server was reading upload file (1.2M only?) No... Wait store blob is partial write: finalize writes file directly to dst (open wb, write data) - if killed mid-write, partial corrupt blob remains under correct name, with no fsync, no temp+rename. That explains: SIGKILL/OOM mid-finalize leaves corrupt blob.
# Similarly e4d corrupt is different: ci-runner-04 cache corrupt, uploaded?? Look at geo-router push from runner-04: uploaded e4d... but cache file corrupt (disk glitch). Server's finalize accepted mismatched digest (bug TODO) and stored corrupt bytes under claimed digest. So store e4d == corrupt cache.
# GC deletes: those blobs that were in plan and deleted before OOM are missing now. Estimate sorted deletion progress?
# Check which candidates remain
remaining=sorted(cands & store)
deleted=sorted(cands-store)
print("remaining candidates in store:", len(remaining))
print(remaining[:20])
print("deleted candidates:", len(deleted), deleted[:20])
# Are remaining mostly > chunk? GC code reads each blob fully (read_blob) - memory blow up? But blobs small except... OOM total-vm 2.2GB anon 1.87GB - maybe because candidates list + referenced etc not that big. Hmm simulated incident, not literal.
# Check referenced by indexes: blobs only referenced via index children would be candidates (since parse returns [] for index). Those are legit referenced but GC flagged.
# Also blobs referenced by billing 4.9.0 and search 5.1.0 pushed DURING gc (after mark) - their blobs uploaded after mark, some may have been ??? Wait a04a etc uploaded during gc sweep, not in candidates necessarily because they didn't exist at mark time (all_blobs snapshot). But e6c69... HEAD 200 existed before, uploaded... check if e6c is candidate? etc.
for h in ["a04a6a9222b2d7d355449ee44471d18bc7155084477fabac65b093f06e1a0750","4b92c08d6fea9921783e9fea585acf0f36d2a2098a76418f70e44d8b8fe67f5e","79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542","e6c69f2840c3466c75fe2f81037362e256d61f79b1418","dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"]:
    print(h[:12], h in cands)
PY
cat /var/lib/blobd/manifests/search-indexer/5.1.0.json


# --- step 17 (exit 0, 0.2s)
python3 - << 'PY'
# Understanding GC race for billing-worker:
# e6c69... HEAD 200 at 02:41:37 (existed before GC mark? blob mtime? check)
import os, glob, time
for h in ["e6c69f2840c3466c75fe2f81037362e256d61f79b1418","79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542"]:
    p=f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"
    print(h, os.path.exists(p), os.stat(p).st_mtime if os.path.exists(p) else None, time.ctime(os.stat(p).st_mtime) if os.path.exists(p) else "")
    # cache?
    for q in glob.glob(f"/srv/ci-cache/*/blobs/{h}"):
        print(" cache",q, time.ctime(os.stat(q).st_mtime))
# e6c not in candidates (False above due to truncated hash? I used wrong full? Let's recompute)
import json
plan=json.load(open("/var/lib/blobd/gc/plan.json"))
cands=set(plan["candidates"])
print("sha256:e6c69f2840c3466c75fe2f81037362e256d61f79b1418" in cands)
# actual digest from manifest
doc=json.load(open("/var/lib/blobd/manifests/billing-worker/4.9.0.json"))
for l in doc["layers"]:
    print(l["digest"], l["digest"] in cands, os.path.exists(f"/var/lib/blobd/blobs/sha256/{l['digest'][7:9]}/{l['digest'][7:]}"))
PY


# --- step 18 (exit 0, 0.1s)
python3 - << 'PY'
import os, time, glob
h="e6c69f2840c3466c75fe2f81037362e256d61f79b181104b72b7cab4934a5c76"
p=f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"
print(os.path.exists(p), time.ctime(os.stat(p).st_mtime))
for q in glob.glob(f"/srv/ci-cache/*/blobs/{h}"):
    print(q, time.ctime(os.stat(q).st_mtime))
# e6c exists in store but is in plan candidates and remaining (not yet deleted before OOM at ~72nd candidate sorted?) Remaining starts at 897a... So e6c < 897a ? lexicographically e < 8? Wait hex sorting: 'e' > '8', so sweep sorted ascending would delete ... 7... then 8... then 9,a...f . Remaining list started at 897a - meaning sweep deleted up to ~80? That slice confusion due to sorted remaining. Actually deleted list includes up to? Let's see max deleted
import json
plan=json.load(open("/var/lib/blobd/gc/plan.json"))
cands=plan["candidates"]
store=set(os.path.basename(p) for p in glob.glob("/var/lib/blobd/blobs/sha256/*/*"))
for i,c in enumerate(cands):
    h=c.split(":")[1]
    exists=h in store
    if i<80 or 65<i<90:
        print(i,c,exists)
PY


# --- step 19 (exit 0, 0.1s)
python3 - << 'PY'
import json, glob, os, hashlib
# inspect all index top + child contents from cache/store/backup where available
def get_blob(h):
    # store
    p=f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"
    if os.path.exists(p):
        try: return open(p,'rb').read()
        except: pass
    for q in glob.glob(f"/srv/ci-cache/*/blobs/{h}"):
        data=open(q,'rb').read()
        if hashlib.sha256(data).hexdigest()==h: return data
    return None

for mp in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    doc=json.load(open(mp))
    if doc.get("mediaType","").endswith("index.v1+json"):
        print("\nTOP INDEX",mp)
        for d in doc["manifests"]:
            h=d["digest"].split(":")[1]
            data=get_blob(h)
            print(" child",d, "present", data is not None, "len", len(data) if data else None)
            if data:
                try:
                    cd=json.loads(data)
                    print("  child doc media", cd.get("mediaType"), "keys", list(cd.keys()))
                    if cd.get("mediaType","").endswith("index.v1+json"):
                        for d2 in cd["manifests"]:
                            print("   grandchild",d2)
                            data2=get_blob(d2["digest"].split(":")[1])
                            if data2:
                                gd=json.loads(data2); print("    gd media", gd.get("mediaType"), list(gd.keys()))
                except Exception as e: print("  parse err",e)
PY


# --- step 20 (exit 0, 0.2s)
python3 -c "import resource,os; print(resource.getrusage(resource.RUSAGE_SELF).ru_maxrss)"
python3 - << 'PY'
import resource, sys
print("rss kb", resource.getrusage(resource.RUSAGE_SELF).ru_maxrss)
# simulate set of 30000 digests
s=set()
for i in range(30000):
    s.add(f"sha256:{i:064x}"[:71])
print("after set 30k rss kb", resource.getrusage(resource.RUSAGE_SELF).ru_maxrss)
lst=list(s)
print("after list rss kb", resource.getrusage(resource.RUSAGE_SELF).ru_maxrss)
for i in range(100000):
    s.add(f"sha256:{i:064x}"[:71])
print("after 130k rss", resource.getrusage(resource.RUSAGE_SELF).ru_maxrss)
PY
ls -la /usr/bin/python*; python3 --version; time python3 -c "import http.server, sqlite3, hashlib, json; print('ok')"


# --- step 21 (exit 0, 0.1s)
id; ls -la /app/ /app/blobd/; getent passwd | tail -20; ls -ld /var/lib/blobd /var/lib/blobd/* /var/lib/blobd/blobs/sha256/* | head -n 50
python3 - << 'PY'
import os, fcntl, tempfile
# can flock EX on RDONLY fd?
fd=os.open("/tmp/testlock", os.O_CREAT|os.O_RDWR); os.close(fd); os.chmod("/tmp/testlock",0o444)
fd=os.open("/tmp/testlock", os.O_RDONLY)
try:
    fcntl.flock(fd, fcntl.LOCK_EX|fcntl.LOCK_NB); print("rdonly LOCK_EX ok")
except Exception as e: print("rdonly LOCK_EX fail",e)
PY

