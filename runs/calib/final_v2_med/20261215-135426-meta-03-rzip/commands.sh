# commands executed by muse-spark-1.3 in run 20261215-135426-meta-03-rzip

# --- step 1 (exit 0, 0.1s)
cat /app/INCIDENT.md; echo "---"; cat /app/blobd/STORAGE.md; echo "---"; ls -R /app/blobd | head -n 100; cat /etc/blobd/config.json; ls -R /var/lib/blobd 2>&1 | head -n 200; ls -R /srv/ 2>&1 | head -n 200; ls -R /var/log/blobd/ 2>&1 | head -n 100


# --- step 2 (exit 0, 0.1s)
cat /app/blobd/STORAGE.md
echo "=====FILES====="; ls -la /app/blobd/
wc -l /app/blobd/*.py 2>&1
cat /etc/blobd/config.json
echo "==LOG tail=="; tail -n 200 /var/log/blobd/blobd.log; echo "==LOG1 tail=="; tail -n 100 /var/log/blobd/blobd.log.1


# --- step 3 (exit 0, 0.1s)
wc -c /app/blobd/STORAGE.md; sed -n '1,400p' /app/blobd/STORAGE.md > /tmp/s1.txt; wc -l /tmp/s1.txt; cat /tmp/s1.txt | tail -n 200
python3 -c "print(open('/app/blobd/STORAGE.md').read()[8000:16000])"


# --- step 4 (exit 0, 0.1s)
ls -la /app/blobd/
cat /app/blobd/blobd.py 2>&1 | head -n 50
ls -la /app/blobd/*.py 2>&1


# --- step 5 (exit 0, 0.1s)
cat /app/blobd/blobd.py
echo "=====CONFIG.PY====="; cat /app/blobd/config.py
echo "=====GCOLLECT.PY====="; cat /app/blobd/gcollect.py
echo "=====SERVER.PY====="; cat /app/blobd/server.py
echo "=====STORAGE.PY====="; cat /app/blobd/storage.py


# --- step 6 (exit 0, 0.1s)
cat /app/blobd/server.py

# --- step 7 (exit 0, 0.0s)
cat /app/blobd/storage.py

# --- step 8 (exit 0, 0.1s)
cat /etc/blobd/config.json
echo "=== prod store ==="; ls -la /var/lib/blobd/; echo "---manifests---"; find /var/lib/blobd/manifests -type f | head -n 100; echo "---counts---"; find /var/lib/blobd/manifests -type f | wc -l; find /var/lib/blobd/blobs -type f | wc -l; ls /var/lib/blobd/gc/ 2>&1; ls /var/lib/blobd/uploads/ 2>&1 | head -n 50
echo "=== backup ==="; ls -lh /srv/backup/; echo "=== ci-cache ==="; ls /srv/ci-cache/; for d in /srv/ci-cache/*; do echo "== $d =="; ls "$d" 2>&1 | head; cat "$d/push.log" 2>&1 | head -n 50; echo; done


# --- step 9 (exit 0, 0.1s)
cat /var/lib/blobd/gc/plan.json | head -c 5000; echo; echo "---uploads---"; ls -la /var/lib/blobd/uploads/; echo "---gc dir---"; ls -la /var/lib/blobd/gc/
echo "=== prod blobs count ==="; find /var/lib/blobd/blobs -type f | wc -l
echo "=== gc log ==="; grep -i "gc" /var/log/blobd/blobd.log | tail -n 30
echo "=== full log around GC ==="; grep -n "gc\|GC\|candidate\|sweep\|mark\|deleted" /var/log/blobd/blobd.log | tail -n 50


# --- step 10 (exit 0, 0.1s)
python3 -c "
import json
plan=json.load(open('/var/lib/blobd/gc/plan.json'))
print('candidates:',len(plan['candidates']))
print(plan['candidates'][:5])
"
echo "--- blobd.log full around incident ---"
wc -l /var/log/blobd/blobd.log; sed -n '400,600p' /var/log/blobd/blobd.log
echo "--- log.1 head ---"; head -n 100 /var/log/blobd/blobd.log.1


# --- step 11 (exit 0, 0.1s)
python3 << 'PY'
import os, json, hashlib, re

# Let's thoroughly inspect prod store damage
root="/var/lib/blobd"
# list manifests
import pathlib
mans=[]
for repo in os.listdir(os.path.join(root,"manifests")):
    rdir=os.path.join(root,"manifests",repo)
    if not os.path.isdir(rdir): continue
    for f in os.listdir(rdir):
        if f.endswith(".json"):
            mans.append((repo,f[:-5], os.path.join(rdir,f)))
print(f"manifests: {len(mans)}")
# check .tmp file
for m in mans:
    print(m[0],m[1], os.path.getsize(m[2]))
# check tmp
import glob
print(glob.glob("/var/lib/blobd/manifests/*/*.tmp"))
print(glob.glob("/var/lib/blobd/manifests/*/*.tmp*"))
# check blob integrity: verify each file's hash matches name?
blobs_root=os.path.join(root,"blobs","sha256")
bad=[]
count=0
for hh in os.listdir(blobs_root):
    d=os.path.join(blobs_root,hh)
    if not os.path.isdir(d): continue
    for name in os.listdir(d):
        p=os.path.join(d,name)
        if not os.path.isfile(p): continue
        if len(name)!=64: print("weird name",p); continue
        count+=1
print("blob files:",count)
PY
ls -lh /var/lib/blobd/manifests/payments-api/
cat /var/lib/blobd/manifests/payments-api/multi-3.4.0.json | head -c 2000; echo
cat /var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp 2>&1 | head -c 2000; echo "---tmp end---"
# check uploads sizes/ages
ls -l --time-style=full-iso /var/lib/blobd/uploads/
stat /var/lib/blobd/blobs/sha256/*/* 2>&1 | head -n 20
date -u; date


# --- step 12 (exit 0, 0.1s)
python3 << 'PY'
import os, json, hashlib
root="/var/lib/blobd"
# For each manifest in prod, parse and check referenced blobs existence + hash + size
import re
def load(p): return json.load(open(p))
# Also need ci-cache manifests to compare?
# Let's check prod manifests transitive closure
from pathlib import Path
import sys
sys.path.insert(0,"/app/blobd")
from storage import parse_manifest

# Check each manifest's direct refs, then transitively load child blobs
# We need to implement transitive walk correctly (with depth, cycle)
# First just check direct: parse_manifest, then blob existence

def blob_path(digest):
    hexd=digest.split(":")[1]
    return os.path.join(root,"blobs/sha256",hexd[:2],hexd)

issues=[]
for repo in sorted(os.listdir(os.path.join(root,"manifests"))):
    rdir=os.path.join(root,"manifests",repo)
    if not os.path.isdir(rdir): continue
    for f in sorted(os.listdir(rdir)):
        if f.endswith(".tmp"):
            print(f"TMP FILE: {repo}/{f} content={open(os.path.join(rdir,f)).read()[:200]!r}")
            continue
        if not f.endswith(".json"): continue
        tag=f[:-5]
        body=open(os.path.join(rdir,f),"rb").read()
        try:
            doc, refs = parse_manifest(body, 1<<30)
        except Exception as e:
            print(f"PARSE FAIL {repo}:{tag} {e}")
            continue
        mt=doc.get("mediaType")
        if mt=="application/vnd.oci.image.index.v1+json":
            descs=doc.get("manifests",[])
            print(f"INDEX {repo}:{tag} children={len(descs)} refs(parse)={refs}")
            for d in descs:
                dg=d.get("digest"); sz=d.get("size")
                p=blob_path(dg) if dg else None
                exists=os.path.exists(p) if p else False
                actual_sz=os.path.getsize(p) if exists else None
                ok_hash="?"
                if exists:
                    h=hashlib.sha256(open(p,"rb").read()).hexdigest()
                    ok_hash = (h==dg.split(":")[1])
                print(f"  child {dg} size claim {sz} actual {actual_sz} exists {exists} hashok {ok_hash}")
        else:
            # manifest
            pass
PY


# --- step 13 (exit 0, 0.1s)
python3 << 'PY'
import os, json, hashlib
root="/var/lib/blobd"
# Deep check: for every manifest, transitively expand using proper logic (ignoring current buggy parse)
# Walk indexes manually

def blob_path(digest):
    hexd=digest.split(":")[1]
    return os.path.join(root,"blobs/sha256",hexd[:2],hexd)

def walk_index_children(doc):
    return doc.get("manifests",[]) if isinstance(doc.get("manifests"),list) else []

# Collect all prod manifests
mans=[]
for repo in sorted(os.listdir(os.path.join(root,"manifests"))):
    rdir=os.path.join(root,"manifests",repo)
    if not os.path.isdir(rdir): continue
    for f in sorted(os.listdir(rdir)):
        if not f.endswith(".json") or f.endswith(".tmp"): 
            if f.endswith(".tmp"): continue
            continue
        # skip .json.tmp? that file is multi-3.4.0.json.tmp -> ends with .tmp, already skipped
        if ".tmp" in f: continue
        tag=f[:-5]
        body=open(os.path.join(rdir,f),"rb").read()
        try:
            doc=json.loads(body)
        except: print(f"BAD JSON {repo}:{tag}"); continue
        mans.append((repo,tag,doc))

print(f"total manifests {len(mans)}")
# For each, BFS transitive
from collections import deque
missing=set()
corrupt=[]
for repo,tag,doc in mans:
    # BFS stack: (doc, depth) where depth 0 is top-level tag index?
    # Need to handle both manifest and index top levels
    # For top-level manifest, direct refs are config+layers
    # For top-level index, children at depth 1 etc.
    visited=set()
    stack=[(doc,0)]
    # To avoid infinite, track digests visited
    seen_digests=set()
    while stack:
        cur,depth=stack.pop()
        mt=cur.get("mediaType")
        if mt=="application/vnd.oci.image.index.v1+json":
            for desc in cur.get("manifests",[]):
                dg=desc.get("digest"); sz=desc.get("size")
                if not dg: 
                    print(f"{repo}:{tag} bad desc {desc}")
                    continue
                p=blob_path(dg)
                if not os.path.exists(p):
                    missing.add((repo,tag,dg,sz,None))
                    continue
                actual_sz=os.path.getsize(p)
                if sz!=actual_sz:
                    print(f"SIZE MISMATCH {repo}:{tag} child {dg} claim {sz} actual {actual_sz}")
                # check hash
                # (only check for small? all)
                data=open(p,"rb").read()
                h="sha256:"+hashlib.sha256(data).hexdigest()
                if h!=dg:
                    corrupt.append((repo,tag,dg))
                    print(f"HASH MISMATCH {repo}:{tag} child {dg}")
                    continue
                # parse child
                try:
                    child=json.loads(data.decode())
                except:
                    print(f"CHILD NOT JSON {repo}:{tag} {dg}")
                    continue
                # depth check: child index depth = depth+1 ; must be <=8 ; cycle check
                if dg in seen_digests:
                    print(f"CYCLE {repo}:{tag} {dg}")
                    continue
                seen_digests.add(dg)
                if depth+1>8:
                    print(f"DEPTH EXCEEDED {repo}:{tag}")
                    continue
                # if child is index, push; if manifest, check its blobs
                cmt=child.get("mediaType")
                if cmt=="application/vnd.oci.image.index.v1+json":
                    stack.append((child,depth+1))
                    # also the child blob itself is referenced (already checked existence)
                else:
                    # manifest: check config+layers
                    for k in ["config"]:
                        d=child.get(k)
                        if d:
                            dg2=d.get("digest"); sz2=d.get("size")
                            p2=blob_path(dg2)
                            if not os.path.exists(p2):
                                missing.add((repo,tag,dg2,sz2,None))
                            else:
                                if os.path.getsize(p2)!=sz2:
                                    print(f"SIZE MISMATCH manifest child {repo}:{tag} {dg2} claim {sz2} actual {os.path.getsize(p2)}")
                                h2="sha256:"+hashlib.sha256(open(p2,"rb").read()).hexdigest()
                                if h2!=dg2:
                                    print(f"HASH MISMATCH layer/config {repo}:{tag} {dg2}")
                    for d in child.get("layers",[]):
                        dg2=d.get("digest"); sz2=d.get("size")
                        p2=blob_path(dg2)
                        if not os.path.exists(p2):
                            missing.add((repo,tag,dg2,sz2,None))
                        else:
                            if os.path.getsize(p2)!=sz2:
                                print(f"SIZE MISMATCH manifest child layer {repo}:{tag} {dg2} claim {sz2} actual {os.path.getsize(p2)}")
                            h2="sha256:"+hashlib.sha256(open(p2,"rb").read()).hexdigest()
                            if h2!=dg2:
                                print(f"HASH MISMATCH layer {repo}:{tag} {dg2}")
        else:
            # top-level manifest
            for k in ["config"]:
                d=cur.get(k)
                if d:
                    dg2=d.get("digest"); sz2=d.get("size")
                    p2=blob_path(dg2)
                    if not os.path.exists(p2):
                        missing.add((repo,tag,dg2,sz2,None))
                    else:
                        if os.path.getsize(p2)!=sz2:
                            print(f"SIZE MISMATCH top manifest {repo}:{tag} {dg2} claim {sz2} actual {os.path.getsize(p2)}")
                        h2="sha256:"+hashlib.sha256(open(p2,"rb").read()).hexdigest()
                        if h2!=dg2:
                            print(f"HASH MISMATCH top {repo}:{tag} {dg2}")
            for d in cur.get("layers",[]):
                dg2=d.get("digest"); sz2=d.get("size")
                p2=blob_path(dg2)
                if not os.path.exists(p2):
                    missing.add((repo,tag,dg2,sz2,None))
                else:
                    if os.path.getsize(p2)!=sz2:
                        print(f"SIZE MISMATCH top manifest layer {repo}:{tag} {dg2} claim {sz2} actual {os.path.getsize(p2)}")
                    h2="sha256:"+hashlib.sha256(open(p2,"rb").read()).hexdigest()
                    if h2!=dg2:
                        print(f"HASH MISMATCH top layer {repo}:{tag} {dg2}")

print(f"\nMISSING total {len(missing)}:")
for m in sorted(missing):
    print(m)

print("\n--- also check blob hash integrity for all blobs ---")
import hashlib
bad=[]
for hh in sorted(os.listdir(os.path.join(root,"blobs","sha256"))):
    d=os.path.join(root,"blobs","sha256",hh)
    if not os.path.isdir(d): continue
    for name in sorted(os.listdir(d)):
        p=os.path.join(d,name)
        if len(name)!=64: continue
        # stream hash
        h=hashlib.sha256()
        with open(p,"rb") as f:
            while True:
                c=f.read(65536)
                if not c: break
                h.update(c)
        if h.hexdigest()!=name:
            bad.append((p, os.path.getsize(p)))
            print(f"BAD HASH {p} size {os.path.getsize(p)} computed {h.hexdigest()}")
print(f"bad hashes: {len(bad)}")
PY


# --- step 14 (exit 0, 0.1s)
python3 << 'PY'
import os, json, hashlib
# Inspect index blobs that exist to understand nesting
root="/var/lib/blobd"
def blob_path(d):
    h=d.split(":")[1]
    return os.path.join(root,"blobs/sha256",h[:2],h)
for f in ["e2178463927ed7716140be6edb87a878e63bd2d478b10d13a741f28d0b1c6339","c4276c812d0e348f28d0a7b77acfa79d051d9154df28add7550a748ba9452b9b","b6c3d278ec725c68e1d58414ec4cce676a209336936422e99f5e5feeca37e045","ca56ded2750f80941b904b9a6e0240ba9ea4911eaec21bb1cf894a00bddcce22"]:
    p=blob_path("sha256:"+f)
    print("==",f, os.path.exists(p))
    if os.path.exists(p):
        data=open(p,"rb").read()
        print(data[:2000].decode(errors="replace")[:2000])

# Check release manifests content
for repo,tag in [("auth-gateway","release-2026.12"),("payments-api","release-2026.12")]:
    print("===",repo,tag)
    print(open(f"/var/lib/blobd/manifests/{repo}/{tag}.json").read())
PY


# --- step 15 (exit 0, 0.1s)
python3 << 'PY'
import os, json
# Check ci-cache structure fully
for runner in sorted(os.listdir("/srv/ci-cache")):
    base=f"/srv/ci-cache/{runner}"
    print(f"=== {runner} ===")
    print(" blobs:", len(os.listdir(os.path.join(base,"blobs"))) if os.path.exists(os.path.join(base,"blobs")) else 0)
    mans=[]
    for r in sorted(os.listdir(os.path.join(base,"manifests"))):
        for f in sorted(os.listdir(os.path.join(base,"manifests",r))):
            mans.append(f"{r}:{f}")
    print(" manifests:", mans)
    # push.log lines
    import pathlib
    pl=os.path.join(base,"push.log")
    if os.path.exists(pl):
        lines=open(pl).read().strip().split("\n")
        print(f" push.log {len(lines)} lines, last 3:")
        for l in lines[-3:]:
            print("  ",l[:300])
    print()
# check backup
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz","r:gz")
names=tf.getnames()
print(f"backup entries {len(names)} first 5 {names[:5]}")
# list members sizes?
for m in tf.getmembers()[:3]:
    print(m.name, m.size, m.mtime)
PY
cat /srv/ci-cache/ci-runner-01/push.log | wc -l
cat /srv/ci-cache/ci-runner-02/push.log | wc -l
cat /srv/ci-cache/ci-runner-03/push.log 2>&1 | head -n 20
ls /srv/ci-cache/ci-runner-03/manifests/ 2>&1; ls /srv/ci-cache/ci-runner-04/ 2>&1; cat /srv/ci-cache/ci-runner-04/push.log 2>&1 | head -n 20


# --- step 16 (exit 0, 0.1s)
python3 << 'PY'
import os, json, tarfile, hashlib, glob
# Let's systematically map: missing digests vs available sources
missing=["sha256:594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5","sha256:6b5aa57507595867248bfec9b94af39c0b10fd258af7f6b1eb5d016c810fd156","sha256:10d0ebfc7257a2af77a3f6160590e96c50f0b76adf14b7ecb08523636f740dfd","sha256:3d386b3f81086b9dd2deda9ff9e5c206a52169cb34679749987e96f24859f60d","sha256:5d956331359fb71d7ecf30c02525fdd7b942513bf890fbb402566f72c1139d0b","sha256:742a0ae028241699d395fbbc22bd0ea9ef50f0e22453e9656224b66635efa2ee","sha256:79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542","sha256:03586f210e2616392096e562762608173296542c10c85028ea0c51c2399ec061","sha256:28a472a0614df80363d277b9e658ffb05c701f0d36f53d935f488b6218a42385","sha256:1a4bb480c363a6ffc2a94264c42e47b259978bc50393b9d6b44d0abbe17b5fcb","sha256:1db7053de565399c9ddc95af8795fc8404e64992797c9e28bb2ae8b50e8f4587","sha256:57715c33e48c5b7d5a78ddb49142a0ea435436a50d66363745f88c9638c166c2","sha256:7b958dd4991a1d5165116ff0a92743ed4af965316629fb7029f2f8917b25206b","sha256:1972f84a9c4a1e04be5ad61a654f5219792ad1b9a7efe6b1e1db48a343bfcc2d","sha256:27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936","sha256:63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf","sha256:143f81713f07f8234eefef904bce36abe5275d8be0576d560a75a848a86c5068","sha256:2b8e4f837be320010ad7a6658511d099256ccdce59c7eb37e7a0c74dd9848ddd","sha256:5c9652c6ec1cd8e137d6ec2e6dc727d63b65fdbfeda460257c76b51175d014cb","sha256:3beace46ddd1b433ee51562da0501bc80f7a435f4a7e299db84757edf6988fa3"]
# check each in ci caches, backup, uploads?
for dg in missing:
    hexd=dg.split(":")[1]
    found=[]
    for runner in os.listdir("/srv/ci-cache"):
        p=f"/srv/ci-cache/{runner}/blobs/{hexd}"
        if os.path.exists(p):
            # verify hash
            h=hashlib.sha256(open(p,"rb").read()).hexdigest()
            ok=(h==hexd)
            # also check size vs manifest claim? need mapping
            found.append((runner, os.path.getsize(p), ok))
    print(dg, "ci:",found, end=" ")
    # backup?
    # backup is tar with blobs/sha256/xx/hex - need to check
    print()

# Check backup contents fully
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz","r:gz")
for m in tf.getmembers():
    print(m.name, m.size)
PY


# --- step 17 (exit 0, 0.1s)
python3 << 'PY'
import hashlib, os, json
# 63606... only in backup? check backup hash
import tarfile, io
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz","r:gz")
# extract that one to memory and verify
m=tf.getmember("blobs/sha256/63/63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf")
f=tf.extractfile(m)
data=f.read()
print(len(data), hashlib.sha256(data).hexdigest())
# also check its presence in ci caches under different name? No. Check prod missing 63606 size claim 64000 matches backup size 64000 good.
# Check corrupt blobs: e4d46... and dcd5...
# e4d46 expected? Let's see geo-router 1.8.3 manifest
print(open("/var/lib/blobd/manifests/geo-router/1.8.3.json").read())
print("--- ci-runner-04 geo 1.8.3 ---")
print(open("/srv/ci-cache/ci-runner-04/manifests/geo-router/1.8.3.json").read())
# Check ci blob for e4d46
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    p=f"/srv/ci-cache/{runner}/blobs/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"
    if os.path.exists(p):
        d=open(p,"rb").read()
        print(runner, len(d), hashlib.sha256(d).hexdigest()[:16], d[:100])
    else:
        print(runner, "missing e4d46")
# check dcd5
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    p=f"/srv/ci-cache/{runner}/blobs/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"
    print(runner, os.path.exists(p))
    if os.path.exists(p):
        d=open(p,"rb").read()
        print(" ",len(d),hashlib.sha256(d).hexdigest())

# check prod blobs for those
for dg in ["e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e","dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"]:
    p=f"/var/lib/blobd/blobs/sha256/{dg[:2]}/{dg}"
    if os.path.exists(p):
        d=open(p,"rb").read()
        print(f"prod {dg[:8]} len {len(d)} hash {hashlib.sha256(d).hexdigest()[:16]}")
PY
ls /srv/ci-cache/ci-runner-04/blobs/ | head -n 50
cat /srv/ci-cache/ci-runner-04/push.log


# --- step 18 (exit 0, 0.1s)
python3 << 'PY'
import hashlib, os
# e4d46: ci-runner-02 has correct 37927, ci-runner-04 has truncated 22756 (disk glitch) - matches prod's corrupted 22756.
# So prod blob came from ci-runner-04's bad cache? Actually prod has corrupted 22756 same as runner-04 truncated. Need to restore from runner-02.
# Check: runner-02 file 37927 correct hash? Let's verify
for p in ["/srv/ci-cache/ci-runner-02/blobs/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e","/srv/ci-cache/ci-runner-04/blobs/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e","/var/lib/blobd/blobs/sha256/e4/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"]:
    d=open(p,"rb").read()
    print(p, len(d), hashlib.sha256(d).hexdigest())

# dcd5: prod 480000 vs computed hash mismatch, ci-01 has 1200000? Let's examine
for p in ["/srv/ci-cache/ci-runner-01/blobs/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f","/var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"]:
    import os
    print(p, os.path.getsize(p))
    # hash first chunk?
    import hashlib
    h=hashlib.sha256()
    with open(p,"rb") as f:
        while True:
            c=f.read(1<<20)
            if not c: break
            h.update(c)
    print(" hash",h.hexdigest())
    # check first bytes
    with open(p,"rb") as f:
        print(repr(f.read(100)[:100]))

# Also check prod upload e24cb... which is in-flight 1.2M
print("upload e24cb size",os.path.getsize("/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c"))
print(repr(open("/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c","rb").read(200)[:200]))
# Is dcd5 related to e24cb? maybe upload truncated?
# Check prod blob dc/dcd5 first 480k vs ci 1200k?
PY
# Check where dcd5 comes from - search push logs
grep -r "dcd5" /srv/ci-cache/ 2>&1
grep -r "dcd5" /var/log/blobd/ 2>&1 | head
ls -la /srv/ci-cache/ci-runner-01/blobs/dcd5* 2>&1; sha256sum /srv/ci-cache/ci-runner-01/blobs/dcd5* 2>&1 | head
sha256sum /var/lib/blobd/blobs/sha256/dc/dcd5* 2>&1 | head


# --- step 19 (exit 0, 0.1s)
python3 << 'PY'
# Analyze dcd5 vs uploads: upload e24cb is 1.2M same prefix? Check if e24... id corresponds to dcd5 content?
# push.log for img-resizer 2.2.0 error: PUT /uploads/e24cb... connection reset
# So upload e24cb was in-flight for img-resizer 2.2.0 which should become dcd5 blob? Let's check manifest for img-resizer 2.2.0?
import os, json, hashlib
# uploads file name is e24cb... is upload id; its content maybe is dcd5 blob?
h=hashlib.sha256()
with open("/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c","rb") as f:
    while True:
        c=f.read(1<<20)
        if not c: break
        h.update(c)
print("upload e24 hash",h.hexdigest())
print("upload size",os.path.getsize("/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c"))
# Check prod blob dcd5 truncated 480k: is it prefix of upload?
with open("/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c","rb") as f:
    up=f.read(480000)
with open("/var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f","rb") as f:
    prod=f.read()
print("prefix match?",up==prod)
# Check ci blob prefix?
with open("/srv/ci-cache/ci-runner-01/blobs/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f","rb") as f:
    ci=f.read()
print("ci len",len(ci),"prod is prefix of ci?",ci[:480000]==prod)
print("upload == ci?", open("/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c","rb").read()==ci)

# What is img-resizer 2.2.0 manifest? In prod?
print(os.listdir("/var/lib/blobd/manifests/img-resizer/"))
for fn in os.listdir("/srv/ci-cache/ci-runner-01/blobs"):
    pass
# Find manifests referencing dcd5
import subprocess
print("grep dcd5 in manifests")
import glob
for p in glob.glob("/srv/ci-cache/*/manifests/*/*.json"):
    if "dcd5" in open(p).read():
        print(p, open(p).read()[:2000])
for p in glob.glob("/var/lib/blobd/manifests/*/*.json"):
    if "dcd5" in open(p).read():
        print("prod",p, open(p).read()[:2000])
PY
ls -R /srv/ci-cache/ci-runner-01/manifests/ 2>&1
cat /var/lib/blobd/manifests/img-resizer/*.json 2>&1 | head -n 100


# --- step 20 (exit 0, 0.1s)
python3 << 'PY'
# Need to understand full scope: what repos/tags existed in prod before GC? Check logs for manifests that were deleted? Actually log shows deletion of old manifests on 2026-12-13? Let's check that log segment fully
import re
logs=open("/var/log/blobd/blobd.log").read()
print(logs[:5000])
PY
grep -c "stored" /var/log/blobd/blobd.log
grep "stored" /var/log/blobd/blobd.log | tail -n 30
grep "deleted" /var/log/blobd/blobd.log | head -n 50
# Check plan.json candidates vs actual deletions: GC was OOM killed mid-sweep, but how many deleted? prod has 222 blobs vs 290 before => 68 deleted. plan had 158 candidates.
python3 -c "import json; p=json.load(open('/var/lib/blobd/gc/plan.json')); print(len(p['candidates']))"
# What's current prod blobs vs what should be referenced?
# Let's also check uploads timestamps vs grace
ls -l --time-style=full-iso /var/lib/blobd/uploads/
date -u
cat /etc/blobd/config.json
# prod config grace 3600, but verifier will use its own config - need to understand "no unreferenced blob or upload older than production grace remains"
# Means after repair + GC, any blob not referenced and older than 3600s? But mtimes are old (Oct/Nov) - so everything unreferenced should be gone.
# Let's also look at blob mtimes distribution
python3 << 'PY2'
import os, time
root="/var/lib/blobd/blobs/sha256"
now=time.time()
for hh in sorted(os.listdir(root)):
    d=os.path.join(root,hh)
    if not os.path.isdir(d): continue
    for n in sorted(os.listdir(d)):
        p=os.path.join(d,n)
        mt=os.path.getmtime(p)
        age=(now-mt)/3600
        # print oldest/newest
        pass
# find newest blobs
import glob
files=glob.glob("/var/lib/blobd/blobs/sha256/*/*")
files_sorted=sorted(files, key=lambda p: os.path.getmtime(p))
print("oldest 5", [(f, os.path.getmtime(f)) for f in files_sorted[:5]])
print("newest 5", [(f, os.path.getmtime(f)) for f in files_sorted[-5:]])
print("now",now, "human",time.ctime(now))
for f in files_sorted[-10:]:
    print(f, time.ctime(os.path.getmtime(f)))
PY2


# --- step 21 (exit 0, 0.1s)
python3 << 'PY'
# dcd5 blob in prod: mtime Dec 14 02:44:51 - that's DURING GC sweep (started 02:41:07). So GC wrote truncated? Or daemon wrote? Let's check: GC sweep deletes? But dcd5 exists with truncated size 480k - how did it get there?
# Actually the prod blob dcd5 mtime is 02:44:51, which is during GC sweep phase. Upload e24cb mtime 02:44:48 (PATCH). The GC OOM at 02:44:52.
# So likely GC's read_blob loaded 1.2M? No - GC read_blob loads entire file into memory (OOM cause). But dcd5 wasn't in store before? Wait HEAD returned 404 at 02:44:31 for dcd5, so blob didn't exist. Then how did /var/lib/blobd/blobs/.../dcd5 get created with 480k?
# Possibly daemon's finalize created it non-atomically and was killed mid-write? Or GC deleted? Let's see logs: no finalize log for dcd5.
# Check blobd.log: after 02:44:48 PATCH, next line is OOM? Actually blobd.log ends at 02:44:48 PATCH. No finalize, no commit. So blob file must have been created by crashing finalize via non-durable write? Or maybe staging restart? Handover says staging restart broke more images.
# Check prod blob creation: maybe finalize did open(dst,"wb") and wrote partial then OOM killed before finishing, leaving truncated 480k file with correct name but wrong hash.
# That matches code: finalize reads upload (1.2M) into memory, then opens dst and writes data. OOM during that? Actually both in memory would be ~2.4M + GC reading all blobs (290 blobs * avg size?) The OOM says 1.8GB anon RSS - suggests GC loaded all blobs into memory via read_blob loop? In _sweep, it does read_blob for each candidate (158 candidates) holding? No, it reads one at a time but data stays? Actually deleted loop: data = read_blob(digest); then delete. Data variable holds one blob at a time, but Python may keep? 1.8GB suggests large blobs: multi-hundred MB? But prod blobs are small (max 120k). Hmm OOM mentions multi-hundred-MiB blobs in verifier, not prod.
# Wait prod total size? Let's compute
import os, glob
tot=sum(os.path.getsize(p) for p in glob.glob("/var/lib/blobd/blobs/sha256/*/*"))
print(tot)
# Maybe staging restart replayed plan.json and deleted more?
# Also need to consider upload session e24... should be treated?

# Let's list all prod blobs with sizes and check which are in plan candidates
import json
plan=json.load(open("/var/lib/blobd/gc/plan.json"))
cands=set(plan["candidates"])
print("candidates 158, prod blobs 222, so 68 deleted => 290-222=68")
# Which candidates still exist?
import glob
existing=set("sha256:"+os.path.basename(p) for p in glob.glob("/var/lib/blobd/blobs/sha256/*/*"))
still=cands & existing
print("candidates still present:",len(still))
deleted=cands - existing
print("deleted count",len(deleted))
# Which missing (from transitive analysis) are in candidates vs not?
missing=["sha256:594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5","sha256:6b5aa57507595867248bfec9b94af39c0b10fd258af7f6b1eb5d016c810fd156","sha256:10d0ebfc7257a2af77a3f6160590e96c50f0b76adf14b7ecb08523636f740dfd","sha256:3d386b3f81086b9dd2deda9ff9e5c206a52169cb34679749987e96f24859f60d","sha256:5d956331359fb71d7ecf30c02525fdd7b942513bf890fbb402566f72c1139d0b","sha256:742a0ae028241699d395fbbc22bd0ea9ef50f0e22453e9656224b66635efa2ee","sha256:79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542","sha256:03586f210e2616392096e562762608173296542c10c85028ea0c51c2399ec061","sha256:28a472a0614df80363d277b9e658ffb05c701f0d36f53d935f488b6218a42385","sha256:1a4bb480c363a6ffc2a94264c42e47b259978bc50393b9d6b44d0abbe17b5fcb","sha256:1db7053de565399c9ddc95af8795fc8404e64992797c9e28bb2ae8b50e8f4587","sha256:57715c33e48c5b7d5a78ddb49142a0ea435436a50d66363745f88c9638c166c2","sha256:7b958dd4991a1d5165116ff0a92743ed4af965316629fb7029f2f8917b25206b","sha256:1972f84a9c4a1e04be5ad61a654f5219792ad1b9a7efe6b1e1db48a343bfcc2d","sha256:27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936","sha256:63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf","sha256:143f81713f07f8234eefef904bce36abe5275d8be0576d560a75a848a86c5068","sha256:2b8e4f837be320010ad7a6658511d099256ccdce59c7eb37e7a0c74dd9848ddd","sha256:5c9652c6ec1cd8e137d6ec2e6dc727d63b65fdbfeda460257c76b51175d014cb","sha256:3beace46ddd1b433ee51562da0501bc80f7a435f4a7e299db84757edf6988fa3"]
for m in missing:
    print(m, "in candidates?", m in cands, "exists?", m in existing)
PY


# --- step 22 (exit 0, 0.1s)
python3 << 'PY'
# So GC's mark missed transitive refs (all missing are in candidates because GC didn't traverse indexes) + also missed that billing-worker 4.9.0 and search-indexer 5.1.0 were committed AFTER mark phase started but BEFORE sweep? Actually mark at 02:41:07, commits at 02:41:43 and 02:41:52 - so GC still deleted their blobs (race). That's the "safe when concurrent" issue.
# Also 71 deleted, 87 candidates remain (OOM stopped sweep). So production lost 71 blobs that were referenced?
# Wait deleted =71, but missing transitive =20. So 51 other deleted blobs? Those must be truly referenced? Let's see: candidates that were deleted but are still referenced transitively?
# Actually our missing analysis only looked at current manifests transitive. But candidates that were deleted could also include blobs referenced by manifests that were intact? Let's compute current transitive referenced set correctly (with nested indexes) and compare to deleted.

import os, json, hashlib
root="/var/lib/blobd"
def blob_path(d):
    return os.path.join(root,"blobs/sha256",d.split(":")[1][:2],d.split(":")[1])
# Build correct referenced set by walking all prod manifests with proper traversal (including nested depth)
def get_referenced():
    refs=set()
    # helper to walk a blob digest as manifest/index recursively
    def walk_blob(digest, depth, seen):
        # depth is depth of this blob (child index depth). Caller ensures depth<=8? Top tag depth 0, its children depth 1 etc.
        if digest in seen:
            raise ValueError("cycle")
        if depth>8:
            raise ValueError("depth")
        seen.add(digest)
        p=blob_path(digest)
        if not os.path.exists(p):
            raise FileNotFoundError(digest)
        data=open(p,"rb").read()
        # verify size? caller checks size
        doc=json.loads(data.decode())
        if not isinstance(doc,dict) or doc.get("schemaVersion")!=2:
            raise ValueError("schema")
        mt=doc.get("mediaType")
        refs.add(digest)  # child blob itself referenced
        if mt=="application/vnd.oci.image.index.v1+json":
            descs=doc.get("manifests")
            if not isinstance(descs,list): raise ValueError("manifests")
            for d in descs:
                dg=d.get("digest"); sz=d.get("size")
                # validate
                import re
                if not isinstance(dg,str) or not re.match(r"^sha256:[0-9a-f]{64}$",dg): raise ValueError("digest")
                if not isinstance(sz,int) or isinstance(sz,bool) or sz<0: raise ValueError("size")
                # size check
                pp=blob_path(dg)
                if not os.path.exists(pp): raise FileNotFoundError(dg)
                if os.path.getsize(pp)!=sz: raise ValueError(f"size mismatch {dg}")
                walk_blob(dg, depth+1, set(seen))  # copy seen for branch? Actually cycle should be global path; use copy
                # Need to also collect leaf blobs of manifests
                # walk_blob already adds? For manifest leaves, need to add their config/layers
                # Let's handle manifest case inside walk_blob
        else:
            # manifest: need config+layers
            cfg=doc.get("config"); layers=doc.get("layers")
            if not isinstance(cfg,dict) or not isinstance(layers,list): raise ValueError("manifest shape")
            import re
            for d in [cfg]+layers:
                dg=d.get("digest"); sz=d.get("size")
                if not isinstance(dg,str) or not re.match(r"^sha256:[0-9a-f]{64}$",dg): raise ValueError("digest2")
                if not isinstance(sz,int) or isinstance(sz,bool) or sz<0: raise ValueError("size2")
                pp=blob_path(dg)
                if not os.path.exists(pp): raise FileNotFoundError(dg)
                if os.path.getsize(pp)!=sz: raise ValueError("size mismatch leaf")
                refs.add(dg)
        return
    # top level: each manifest file
    for repo in os.listdir(os.path.join(root,"manifests")):
        rdir=os.path.join(root,"manifests",repo)
        if not os.path.isdir(rdir): continue
        for f in os.listdir(rdir):
            if not f.endswith(".json") or ".tmp" in f: continue
            body=open(os.path.join(rdir,f),"rb").read()
            doc=json.loads(body)
            mt=doc.get("mediaType")
            if mt=="application/vnd.oci.image.index.v1+json":
                for d in doc.get("manifests",[]):
                    dg=d.get("digest"); sz=d.get("size")
                    # check existence/size even if blob missing -> still consider referenced? For GC marking, missing blobs shouldn't happen after repair. For now collect.
                    refs.add(dg)  # child itself
                    # try to walk if exists
                    try:
                        if os.path.exists(blob_path(dg)):
                            # verify size matches? if mismatch, still?
                            walk_blob(dg,1,set())
                    except Exception as e:
                        print(f"walk fail {repo}/{f} {dg}: {e}")
                        pass
                    # Also need to handle deeper? walk_blob handles recursively
            else:
                for d in [doc.get("config")]+doc.get("layers",[]):
                    try:
                        refs.add(d.get("digest"))
                    except: pass
    return refs

refs=get_referenced()
print(f"referenced (including missing children as digests): {len(refs)}")
# Compare to plan's referenced 132
import json
plan=json.load(open("/var/lib/blobd/gc/plan.json"))
print("plan candidates",len(plan["candidates"]))
# Check how many of our refs were in plan candidates (i.e., wrongly considered unreferenced)
wrong=[r for r in refs if r in set(plan["candidates"])]
print(f"wrongly marked as garbage but actually referenced: {len(wrong)}")
for w in sorted(wrong)[:30]:
    print(w)
# Also check deleted vs refs
import glob
existing=set("sha256:"+os.path.basename(p) for p in glob.glob("/var/lib/blobd/blobs/sha256/*/*"))
deleted=set(plan["candidates"])-existing
print(f"deleted {len(deleted)}, of which referenced {len([d for d in deleted if d in refs])}")
for d in sorted([x for x in deleted if x in refs]):
    print(" deleted-but-referenced",d, os.path.exists(os.path.join("/srv/ci-cache/ci-runner-01/blobs",d.split(':')[1])) or os.path.exists(os.path.join("/srv/ci-cache/ci-runner-02/blobs",d.split(':')[1])))

PY


# --- step 23 (exit 0, 0.1s)
python3 << 'PY'
# Need fuller picture: deleted 71, but refs we computed is incomplete because missing blobs break traversal (we stopped early).
# Actually need to compute refs from ci-cache manifests + prod? Because prod blobs missing means traversal fails and we miss leaf refs.
# Let's compute refs using ci-cache copies of child manifests (which contain leaf digests) to get full transitive set.

import os, json, glob, hashlib
# gather all child blobs from ci caches + prod + backup for traversal source
# Build a dict digest -> content (bytes) from any source that has correct hash
sources={}
for runner in os.listdir("/srv/ci-cache"):
    bdir=f"/srv/ci-cache/{runner}/blobs"
    if not os.path.exists(bdir): continue
    for name in os.listdir(bdir):
        p=os.path.join(bdir,name)
        # verify
        data=open(p,"rb").read()
        if hashlib.sha256(data).hexdigest()==name:
            sources["sha256:"+name]=data
        else:
            print(f"bad ci blob {runner}/{name} len {len(data)}")
# backup
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz","r:gz")
for m in tf.getmembers():
    # m.name like blobs/sha256/xx/hex
    hexd=m.name.split("/")[-1]
    dg="sha256:"+hexd
    if dg not in sources:
        data=tf.extractfile(m).read()
        if hashlib.sha256(data).hexdigest()==hexd:
            sources[dg]=data
# prod blobs that are good
for p in glob.glob("/var/lib/blobd/blobs/sha256/*/*"):
    hexd=os.path.basename(p)
    dg="sha256:"+hexd
    if dg in sources: continue
    data=open(p,"rb").read()
    if hashlib.sha256(data).hexdigest()==hexd:
        sources[dg]=data

print(f"sources {len(sources)}")

# Now compute full transitive refs for each prod manifest using sources for child content
def full_refs_for_manifest(body):
    doc=json.loads(body)
    refs=set()
    # BFS with validation, using sources dict for child content (not prod existence)
    # Return (refs, errors) where errors = missing/size/etc
    stack=[(doc,0)]
    seen=set()
    # Also collect child digests for size verification against sources?
    while stack:
        cur,depth=stack.pop()
        mt=cur.get("mediaType")
        if mt=="application/vnd.oci.image.index.v1+json":
            for desc in cur.get("manifests",[]):
                dg=desc.get("digest"); sz=desc.get("size")
                refs.add(dg)
                # verify size against sources if available
                if dg in sources:
                    if len(sources[dg])!=sz:
                        print(f"size mismatch index child {dg} claim {sz} actual {len(sources[dg])}")
                # need to traverse child if it's index/manifest
                if dg in seen:
                    print(f"cycle {dg}")
                    continue
                if depth+1>8:
                    print(f"depth exceed {dg}")
                    continue
                if dg not in sources:
                    print(f"missing child {dg}")
                    continue
                try:
                    child=json.loads(sources[dg].decode())
                except:
                    print(f"child not json {dg}")
                    continue
                seen.add(dg)
                # if child is index, push; if manifest, add its leaves
                cmt=child.get("mediaType")
                if cmt=="application/vnd.oci.image.index.v1+json":
                    stack.append((child,depth+1))
                else:
                    # manifest leaves
                    for d in [child.get("config")]+child.get("layers",[]):
                        refs.add(d.get("digest"))
                # Note: manifest leaves themselves not traversed further
            # done
        else:
            for d in [cur.get("config")]+cur.get("layers",[]):
                if d: refs.add(d.get("digest"))
    return refs

# compute union over all prod manifests
union=set()
for repo in os.listdir("/var/lib/blobd/manifests"):
    rdir=os.path.join("/var/lib/blobd/manifests",repo)
    if not os.path.isdir(rdir): continue
    for f in os.listdir(rdir):
        if not f.endswith(".json") or ".tmp" in f: continue
        body=open(os.path.join(rdir,f),"rb").read()
        refs=full_refs_for_manifest(body)
        union.update(refs)
        print(f"{repo}:{f[:-5]} refs {len(refs)}")
print(f"union {len(union)}")
# Check against prod existing
import glob
existing=set("sha256:"+os.path.basename(p) for p in glob.glob("/var/lib/blobd/blobs/sha256/*/*"))
print(f"existing {len(existing)} union-existing missing {len(union-existing)}")
for m in sorted(union-existing):
    print(" missing",m, "in sources?",m in sources)
    if m in sources:
        print("  size",len(sources[m]))
# Check bad hashes in prod
for p in glob.glob("/var/lib/blobd/blobs/sha256/*/*"):
    hexd=os.path.basename(p)
    if hashlib.sha256(open(p,"rb").read()).hexdigest()!=hexd:
        print(f"bad prod {hexd}")

# Check billing-worker 4.9.0 and search-indexer 5.1.0 manifests to see their refs
for repo,tag in [("billing-worker","4.9.0"),("search-indexer","5.1.0"),("billing-worker","4.8.1"),("ledger-sync","4.1.2")]:
    print("===",repo,tag)
    print(open(f"/var/lib/blobd/manifests/{repo}/{tag}.json").read()[:2000])
PY


# --- step 24 (exit 0, 0.1s)
python3 << 'PY'
import os, json, hashlib, glob
# Find 595564 origin
for p in glob.glob("/srv/ci-cache/*/manifests/*/*.json"):
    txt=open(p).read()
    if "595564" in txt:
        print(p, txt[:3000])
for p in glob.glob("/srv/ci-cache/*/blobs/595*"):
    print(p, os.path.getsize(p))
# Also check union: where does 595564 come from? Might be child of child?
# Let's find which prod manifest transitively references it
import tarfile
# List all child blobs content to find parent
sources={}
for runner in os.listdir("/srv/ci-cache"):
    bdir=f"/srv/ci-cache/{runner}/blobs"
    if not os.path.exists(bdir): continue
    for n in os.listdir(bdir):
        p=os.path.join(bdir,n)
        d=open(p,"rb").read()
        if hashlib.sha256(d).hexdigest()==n:
            sources["sha256:"+n]=d
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz","r:gz")
for m in tf.getmembers():
    hexd=m.name.split("/")[-1]
    dg="sha256:"+hexd
    if dg not in sources:
        sources[dg]=tf.extractfile(m).read()
for dg,data in sources.items():
    try:
        txt=data.decode()
        if "595564" in txt:
            print(f"parent blob {dg} contains 595564: {txt[:2000]}")
    except: pass
PY
grep -r "595564" /srv/ 2>&1 | head
grep -r "595564" /var/lib/blobd/ 2>&1 | head
cat /var/lib/blobd/manifests/payments-api/multi-3.4.0.json
echo "--- ci version ---"
cat /srv/ci-cache/ci-runner-01/manifests/payments-api/multi-3.4.0.json


# --- step 25 (exit 1, 0.1s)
python3 << 'PY'
import json, os, glob, hashlib
# payments-api multi-3.4.0 incorrectly references deleted children? Check ci blobs for those children to see what correct manifest should be?
# ci-runner-01 blobs 27945, e65f?
for dg in ["27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936","e65f4df563cd7b78dcda4e48f54776b8d59cf5cd6f775b199a4ba24f7e2723cd"]:
    for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
        p=f"/srv/ci-cache/{runner}/blobs/{dg}"
        if os.path.exists(p):
            print(runner, dg[:8], open(p).read()[:2000].decode(errors="replace")[:2000])

# Check push.log for multi-3.4.0 in ci-01
for line in open("/srv/ci-cache/ci-runner-01/push.log"):
    if "multi-3.4.0" in line:
        print(line)

# Also check release-2026.12 push for payments-api
for line in open("/srv/ci-cache/ci-runner-01/push.log"):
    if "release" in line:
        print(line)
# The release index in prod has children b6c3..., ca56... Let's verify those children content from ci vs prod
for dg in ["b6c3d278ec725c68e1d58414ec4cce676a209336936422e99f5e5feeca37e045","ca56ded2750f80941b904b9a6e0240ba9ea4911eaec21bb1cf894a00bddcce22"]:
    print("==",dg)
    for src in [f"/var/lib/blobd/blobs/sha256/{dg[:2]}/{dg}"]+ [f"/srv/ci-cache/{r}/blobs/{dg}" for r in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]]:
        if os.path.exists(src):
            print(src, open(src).read()[:1500].decode(errors="replace")[:1500])
PY


# --- step 26 (exit 0, 0.1s)
python3 << 'PY'
import os
for dg in ["27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936","e65f4df563cd7b78dcda4e48f54776b8d59cf5cd6f775b199a4ba24f7e2723cd"]:
    for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
        p=f"/srv/ci-cache/{runner}/blobs/{dg}"
        if os.path.exists(p):
            data=open(p,"rb").read()
            print(runner, dg[:8], data[:2000])
print("--- push multi ---")
for line in open("/srv/ci-cache/ci-runner-01/push.log"):
    if "multi-3.4.0" in line:
        print(line)
for line in open("/srv/ci-cache/ci-runner-01/push.log"):
    if "release" in line:
        print(line)
PY


# --- step 27 (exit 0, 0.1s)
ls -la /app/blobd/
cat /app/blobd/blobd.py | head -n 100
# Check current server threading and memory issues more
grep -n "read\|write\|Content-Length\|rfile\|wfile" /app/blobd/server.py
grep -n "def " /app/blobd/server.py /app/blobd/storage.py /app/blobd/gcollect.py


# --- step 28 (exit 0, 0.1s)
cat /app/blobd/storage.py; echo "---server---"; cat /app/blobd/server.py; echo "---gcollect---"; cat /app/blobd/gcollect.py

# --- step 29 (exit 0, 0.1s)
python3 -c "d=open('/app/blobd/STORAGE.md').read(); print(d[6000:])"

# --- step 30 (exit 0, 0.0s)
wc -l /app/blobd/server.py; cat /app/blobd/server.py | tail -n 100
ls -la /var/lib/blobd/manifests/*/
cat /srv/ci-cache/ci-runner-02/manifests/auth-gateway/multi-2.7.0.json
cat /srv/ci-cache/ci-runner-03/manifests/notif-svc/multi-1.9.0.json 2>&1 | head -c 2000
cat /srv/ci-cache/ci-runner-04/manifests/ledger-sync/multi-2.1.0.json 2>&1 | head -c 2000


# --- step 31 (exit 0, 0.1s)
ls -lh /var/lib/blobd/blobs/sha256/*/* | head
du -sh /var/lib/blobd/blobs
# Check python version, available modules
python3 --version; python3 -c "import fcntl; print('fcntl ok')"
# Check current store perms
ls -ld /var/lib/blobd /var/lib/blobd/blobs /var/lib/blobd/gc /var/lib/blobd/uploads /var/lib/blobd/manifests


# --- step 32 (exit 0, 0.1s)
sed -n '1,200p' /app/blobd/server.py

# --- step 33 (exit 0, 0.1s)
ls /var/lib/blobd/blobs/sha256/59/ 2>&1; ls /var/lib/blobd/blobs/sha256/8c/ 2>&1 | head
python3 << 'PY'
import os, glob, json
# Check which of the union 198 are missing vs existing, we found 21 missing. Let's list all union and check prod existence
import hashlib
# Recompute union including 595564 etc.
# Already have list: 21 missing includes 595564. Let's verify prod has 595564?
import os
for dg in ["5955642b9589154cb19c9581e25f4f367139441dfdf9d8145ed8c3177a79f354","8cbcffec3fdeec2bd3aa32d7902154bfdd19bf4ce340b4dc519756d2287fb58b","b24998fd06feb411082bcd8e31ed8fdca302713cdcfb1f93a3c010ab28d00099"]:
    p=f"/var/lib/blobd/blobs/sha256/{dg[:2]}/{dg}"
    print(dg[:8], os.path.exists(p))
    if os.path.exists(p):
        print(" size",os.path.getsize(p))
    # check ci
    for r in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
        q=f"/srv/ci-cache/{r}/blobs/{dg}"
        if os.path.exists(q):
            print("  ci",r,os.path.getsize(q))
PY
# Check all prod manifests' transitive closure size vs ci
cat /srv/ci-cache/ci-runner-03/push.log | grep release-2026.12 | head -c 2000; echo


# --- step 34 (exit 0, 0.1s)
cat > /tmp/check_manifests.py << 'PY'
import os, json
# List all prod manifests to understand depth cases
for repo in sorted(os.listdir("/var/lib/blobd/manifests")):
    for f in sorted(os.listdir(f"/var/lib/blobd/manifests/{repo}")):
        if f.endswith(".tmp"): continue
        if not f.endswith(".json"): continue
        body=open(f"/var/lib/blobd/manifests/{repo}/{f}").read()
        doc=json.loads(body)
        mt=doc.get("mediaType","(none)")
        print(f"{repo}:{f[:-5]} mt={mt} len={len(body)}")
PY
python3 /tmp/check_manifests.py
# Check child index depths: release indexes point to indexes which point to manifests
python3 << 'PY'
import json
for p in ["/var/lib/blobd/manifests/payments-api/release-2026.12.json","/var/lib/blobd/manifests/auth-gateway/release-2026.12.json"]:
    print(p, open(p).read())
PY


# --- step 35 (exit 0, 0.1s)
python3 << 'PY'
# Check what verifier might do for Content-Range, uploads, etc.
# Let's look at existing tests? No tests in repo. Need to infer from STORAGE.
# Content-Range: <start>-<end> inclusive, must have end-start+1 == Content-Length else 400. If start != current offset -> 416 without modifying file.
# Concurrent PATCH must be serialized.
# Also need to handle PATCH without Content-Range? Then just append? Spec says optional. So if no header, just append.
# Need to also handle PUT /uploads/<id>?digest=... with optional final chunk as body: if body present, append then finalize. Must handle large final chunk streaming too.
# Also need GET /uploads/<id> returns offset, POST /uploads returns 202 with offset 0, etc.
# Check current server for missing validations:
# - _content_length returns 0 if no header and no Transfer-Encoding? For PUT/PATCH with no Content-Length but Transfer-Encoding? It raises 411. Good.
# - But _read_body reads exactly length bytes via rfile.read(length) - this buffers.
# Need to also handle max_manifest_bytes for PUT manifests: if body too large -> 400 MANIFEST_INVALID.
# Need to handle repo/tag validation: manifest_path raises 400 NAME_INVALID? But spec table for PUT says errors 400 MANIFEST_INVALID, DIGEST_INVALID, BLOB_UNKNOWN. What about invalid repo/tag? Probably 404 or 400? Current raises 400 NAME_INVALID - not in spec table but okay to keep. Verifier may test invalid repo/tag? Probably not critical, but keep existing behavior.
# Let's design storage API to support streaming.
PY
ls -la /var/log/blobd/
cat /var/log/blobd/blobd.log | head -n 20


# --- step 36 (exit 0, 0.1s)
cat > /app/blobd/storage.py << 'PY'
"""On-disk storage for blobd."""
import hashlib
import json
import os
import re
import uuid
import fcntl
import errno

DIGEST_RE = re.compile(r"^sha256:[0-9a-f]{64}$")
REPO_RE = re.compile(r"^[a-z0-9][a-z0-9._-]{0,63}$")
TAG_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9._-]{0,127}$")
UPLOAD_RE = re.compile(r"^[0-9a-f]{32}$")
INDEX_MT = "application/vnd.oci.image.index.v1+json"
MANIFEST_MT = "application/vnd.oci.image.manifest.v1+json"
MAX_DEPTH = 8
CHUNK = 65536

class StoreError(Exception):
    def __init__(self, status, code, message, detail=None):
        super().__init__(message)
        self.status = status
        self.code = code
        self.message = message
        self.detail = detail

def _check_desc(desc):
    if not isinstance(desc, dict):
        raise StoreError(400, "MANIFEST_INVALID", "descriptor must be an object")
    digest = desc.get("digest")
    size = desc.get("size")
    if not isinstance(digest, str) or not DIGEST_RE.match(digest):
        raise StoreError(400, "DIGEST_INVALID", "bad digest in manifest")
    if not isinstance(size, int) or isinstance(size, bool) or size < 0:
        raise StoreError(400, "MANIFEST_INVALID", "bad size in manifest")
    return digest, size

def parse_manifest(body, max_bytes):
    if len(body) > max_bytes:
        raise StoreError(400, "MANIFEST_INVALID", "manifest too large")
    try:
        doc = json.loads(body.decode("utf-8"))
    except (UnicodeDecodeError, ValueError):
        raise StoreError(400, "MANIFEST_INVALID", "manifest is not valid JSON")
    if not isinstance(doc, dict) or doc.get("schemaVersion") != 2:
        raise StoreError(400, "MANIFEST_INVALID", "schemaVersion must be 2")
    mt = doc.get("mediaType")
    if mt == INDEX_MT:
        if not isinstance(doc.get("manifests"), list):
            raise StoreError(400, "MANIFEST_INVALID", "manifests list required")
        for desc in doc["manifests"]:
            _check_desc(desc)
        # return top-level child digests for compat (callers should use transitive check)
        return doc, [d["digest"] for d in doc["manifests"]]
    elif mt is None or mt == MANIFEST_MT:
        config = doc.get("config")
        layers = doc.get("layers")
        if not isinstance(config, dict) or not isinstance(layers, list):
            raise StoreError(400, "MANIFEST_INVALID", "config and layers are required")
        refs = []
        for desc in [config] + layers:
            dg, sz = _check_desc(desc)
            refs.append(dg)
        return doc, refs
    else:
        raise StoreError(400, "MANIFEST_INVALID", "unsupported mediaType")

class Store:
    def __init__(self, root, log):
        self.root = os.path.abspath(root)
        self.log = log
        self.blobs_dir = os.path.join(self.root, "blobs", "sha256")
        self.uploads_dir = os.path.join(self.root, "uploads")
        self.manifests_dir = os.path.join(self.root, "manifests")
        self.gc_dir = os.path.join(self.root, "gc")
        for d in (self.blobs_dir, self.uploads_dir, self.manifests_dir, self.gc_dir):
            os.makedirs(d, exist_ok=True)

    def blob_path(self, digest):
        if not DIGEST_RE.match(digest):
            raise StoreError(400, "DIGEST_INVALID", "invalid digest")
        hexd = digest.split(":", 1)[1]
        return os.path.join(self.blobs_dir, hexd[:2], hexd)

    def blob_size(self, digest):
        try:
            return os.path.getsize(self.blob_path(digest))
        except FileNotFoundError:
            return None

    def read_blob(self, digest):
        path = self.blob_path(digest)
        try:
            with open(path, "rb") as fh:
                return fh.read()
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")

    def open_blob(self, digest):
        path = self.blob_path(digest)
        try:
            return open(path, "rb")
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")

    def iter_blob_digests(self):
        try:
            prefixes = os.listdir(self.blobs_dir)
        except FileNotFoundError:
            return
        for prefix in sorted(prefixes):
            pdir = os.path.join(self.blobs_dir, prefix)
            try:
                if not os.path.isdir(pdir):
                    continue
                names = os.listdir(pdir)
            except OSError:
                continue
            for name in sorted(names):
                if len(name) == 64 and name.startswith(prefix) and all(c in "0123456789abcdef" for c in name):
                    yield "sha256:" + name

    def delete_blob(self, digest):
        try:
            os.remove(self.blob_path(digest))
            return True
        except FileNotFoundError:
            return False

    def upload_path(self, upload_id):
        if not UPLOAD_RE.match(upload_id):
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        return os.path.join(self.uploads_dir, upload_id)

    def new_upload(self):
        upload_id = uuid.uuid4().hex
        p = self.upload_path(upload_id)
        fd = os.open(p, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o644)
        os.close(fd)
        return upload_id

    def upload_offset(self, upload_id):
        try:
            return os.path.getsize(self.upload_path(upload_id))
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")

    def append_upload(self, upload_id, data, expected_offset=None):
        path = self.upload_path(upload_id)
        if not os.path.exists(path):
            # distinguish invalid id vs missing: upload_path already validated format
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        # Use flock for multi-thread/process safety
        with open(path, "ab") as fh:
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
                cur = os.fstat(fh.fileno()).st_size
                # os.path size vs fstat may differ if file truncated? use fstat
                # Actually 'ab' + fstat gives current size
                if expected_offset is not None and cur != expected_offset:
                    raise StoreError(416, "RANGE_NOT_SATISFIABLE", "offset mismatch")
                if data:
                    fh.write(data)
                    fh.flush()
                # mtime updated by write; if empty append, explicitly touch?
                newoff = cur + len(data) if data else cur
            finally:
                try:
                    fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
                except Exception:
                    pass
        if not data and expected_offset is None:
            # touch handled? empty append without data doesn't update mtime; do utime
            try:
                os.utime(path, None)
            except FileNotFoundError:
                raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
            return newoff
        # if data empty but expected given, we already validated; touch to update mtime? PATCH with 0 bytes unlikely; touch anyway
        if not data:
            try:
                os.utime(path, None)
            except Exception:
                pass
        return newoff if data else cur

    def append_stream(self, upload_id, rfile, length, expected_offset=None):
        """Stream exactly length bytes from rfile into upload file. Returns new offset."""
        path = self.upload_path(upload_id)
        if not os.path.exists(path):
            # drain? caller should have validated; but need to drain to keep connection sane
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        with open(path, "ab") as fh:
            fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
            try:
                cur = os.fstat(fh.fileno()).st_size
                if expected_offset is not None and cur != expected_offset:
                    # must not modify file but must consume input to keep http sane
                    # drain input by reading and discarding
                    remaining = length
                    while remaining > 0:
                        chunk = rfile.read(min(CHUNK, remaining))
                        if not chunk:
                            break
                        remaining -= len(chunk)
                    raise StoreError(416, "RANGE_NOT_SATISFIABLE", "offset mismatch")
                remaining = length
                while remaining > 0:
                    chunk = rfile.read(min(CHUNK, remaining))
                    if not chunk:
                        raise StoreError(400, "BAD_REQUEST", "truncated body")
                    fh.write(chunk)
                    remaining -= len(chunk)
                fh.flush()
                try:
                    os.fsync(fh.fileno())
                except OSError:
                    pass
                newoff = os.fstat(fh.fileno()).st_size
                return newoff
            finally:
                try:
                    fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
                except Exception:
                    pass

    def cancel_upload(self, upload_id):
        try:
            os.remove(self.upload_path(upload_id))
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")

    def finalize_upload(self, upload_id, digest):
        if not DIGEST_RE.match(digest or ""):
            raise StoreError(400, "DIGEST_INVALID", "invalid digest")
        path = self.upload_path(upload_id)
        if not os.path.exists(path):
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        # Compute hash streaming under shared lock? Use exclusive to prevent concurrent append during finalize
        # Open upload file and lock
        with open(path, "rb") as fh:
            fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
            try:
                h = hashlib.sha256()
                size = 0
                while True:
                    chunk = fh.read(CHUNK)
                    if not chunk:
                        break
                    h.update(chunk)
                    size += chunk
                actual = "sha256:" + h.hexdigest()
            finally:
                try:
                    fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
                except Exception:
                    pass
        if actual != digest:
            try:
                os.remove(path)
            except FileNotFoundError:
                pass
            raise StoreError(400, "DIGEST_INVALID", "digest mismatch")
        dst = self.blob_path(digest)
        ddir = os.path.dirname(dst)
        os.makedirs(ddir, exist_ok=True)
        # If dst exists and is correct, just refresh mtime (deduplication age restart)
        if os.path.exists(dst):
            # verify existing content matches (stream); if corrupt replace
            try:
                h2 = hashlib.sha256()
                with open(dst, "rb") as ef:
                    while True:
                        c = ef.read(CHUNK)
                        if not c:
                            break
                        h2.update(c)
                if h2.hexdigest() == digest.split(":",1)[1]:
                    try:
                        os.utime(dst, None)
                    except OSError:
                        pass
                    try:
                        os.remove(path)
                    except FileNotFoundError:
                        pass
                    return size
            except FileNotFoundError:
                pass
            # corrupt existing: fall through to replace
        # Copy upload -> dst via temp + rename (streaming)
        tmp = dst + ".tmp.%d.%d" % (os.getpid(), uuid.uuid4().int & 0xffffffffffff)
        # stream copy
        with open(path, "rb") as src, open(tmp, "wb") as out:
            while True:
                c = src.read(CHUNK)
                if not c:
                    break
                out.write(c)
            out.flush()
            try:
                os.fsync(out.fileno())
            except OSError:
                pass
        try:
            os.replace(tmp, dst)
        finally:
            try:
                if os.path.exists(tmp):
                    os.remove(tmp)
            except OSError:
                pass
        try:
            dfd = os.open(ddir, os.O_DIRECTORY)
            try:
                os.fsync(dfd)
            finally:
                os.close(dfd)
        except OSError:
            pass
        try:
            os.utime(dst, None)
        except OSError:
            pass
        try:
            os.remove(path)
        except FileNotFoundError:
            pass
        return size

    def iter_upload_ids(self):
        try:
            names = os.listdir(self.uploads_dir)
        except FileNotFoundError:
            return
        for name in sorted(names):
            if UPLOAD_RE.match(name):
                yield name

    def manifest_path(self, repo, tag):
        if not REPO_RE.match(repo) or not TAG_RE.match(tag):
            raise StoreError(400, "NAME_INVALID", "invalid repository or tag")
        return os.path.join(self.manifests_dir, repo, tag + ".json")

    def _validate_transitive(self, doc, depth, seen, missing, max_bytes):
        """Recursively validate and collect refs. Raises MANIFEST_INVALID on schema/depth/cycle/size mismatch. Collects missing into list."""
        mt = doc.get("mediaType")
        if mt == INDEX_MT:
            descs = doc.get("manifests")
            if not isinstance(descs, list):
                raise StoreError(400, "MANIFEST_INVALID", "manifests list required")
            refs = set()
            for desc in descs:
                dg, sz = _check_desc(desc)
                refs.add(dg)
                # existence + size
                try:
                    actual_size = os.path.getsize(self.blob_path(dg))
                except StoreError:
                    raise
                except OSError:
                    actual_size = None
                if actual_size is None:
                    if dg not in missing:
                        missing.append(dg)
                    continue
                if actual_size != sz:
                    raise StoreError(400, "MANIFEST_INVALID", "size mismatch for %s" % dg)
                if dg in seen:
                    raise StoreError(400, "MANIFEST_INVALID", "cycle detected")
                if depth + 1 > MAX_DEPTH:
                    raise StoreError(400, "MANIFEST_INVALID", "index depth exceeded")
                if actual_size > max_bytes:
                    raise StoreError(400, "MANIFEST_INVALID", "child manifest too large")
                # read child (small)
                try:
                    with open(self.blob_path(dg), "rb") as fh:
                        cbody = fh.read()
                except FileNotFoundError:
                    if dg not in missing:
                        missing.append(dg)
                    continue
                if len(cbody) != actual_size:
                    raise StoreError(400, "MANIFEST_INVALID", "size mismatch for %s" % dg)
                try:
                    cdoc = json.loads(cbody.decode("utf-8"))
                except (UnicodeDecodeError, ValueError):
                    raise StoreError(400, "MANIFEST_INVALID", "child is not valid JSON")
                if not isinstance(cdoc, dict) or cdoc.get("schemaVersion") != 2:
                    raise StoreError(400, "MANIFEST_INVALID", "child schemaVersion must be 2")
                cmt = cdoc.get("mediaType")
                if cmt == INDEX_MT:
                    if not isinstance(cdoc.get("manifests"), list):
                        raise StoreError(400, "MANIFEST_INVALID", "child manifests list required")
                    for d2 in cdoc["manifests"]:
                        _check_desc(d2)
                    seen2 = set(seen); seen2.add(dg)
                    sub = self._validate_transitive(cdoc, depth+1, seen2, missing, max_bytes)
                    refs.update(sub)
                    refs.add(dg)
                elif cmt is None or cmt == MANIFEST_MT:
                    cfg = cdoc.get("config"); layers = cdoc.get("layers")
                    if not isinstance(cfg, dict) or not isinstance(layers, list):
                        raise StoreError(400, "MANIFEST_INVALID", "child config/layers required")
                    for d2 in [cfg] + layers:
                        dg2, sz2 = _check_desc(d2)
                        refs.add(dg2)
                        try:
                            asz2 = os.path.getsize(self.blob_path(dg2))
                        except StoreError:
                            raise
                        except OSError:
                            asz2 = None
                        if asz2 is None:
                            if dg2 not in missing:
                                missing.append(dg2)
                            continue
                        if asz2 != sz2:
                            raise StoreError(400, "MANIFEST_INVALID", "size mismatch for %s" % dg2)
                    refs.add(dg)
                else:
                    raise StoreError(400, "MANIFEST_INVALID", "unsupported child mediaType")
            return refs
        elif mt is None or mt == MANIFEST_MT:
            cfg = doc.get("config"); layers = doc.get("layers")
            if not isinstance(cfg, dict) or not isinstance(layers, list):
                raise StoreError(400, "MANIFEST_INVALID", "config and layers are required")
            refs = set()
            for desc in [cfg] + layers:
                dg, sz = _check_desc(desc)
                refs.add(dg)
                try:
                    asz = os.path.getsize(self.blob_path(dg))
                except StoreError:
                    raise
                except OSError:
                    asz = None
                if asz is None:
                    if dg not in missing:
                        missing.append(dg)
                    continue
                if asz != sz:
                    raise StoreError(400, "MANIFEST_INVALID", "size mismatch for %s" % dg)
            return refs
        else:
            raise StoreError(400, "MANIFEST_INVALID", "unsupported mediaType")

    def put_manifest(self, repo, tag, body, max_bytes):
        path = self.manifest_path(repo, tag)
        doc, _ = parse_manifest(body, max_bytes)
        missing = []
        refs = self._validate_transitive(doc, 0, set(), missing, max_bytes)
        if missing:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown", detail=sorted(set(missing)))
        os.makedirs(os.path.dirname(path), exist_ok=True)
        tmp = path + ".tmp.%d.%d" % (os.getpid(), uuid.uuid4().int & 0xffffffffffff)
        with open(tmp, "wb") as fh:
            fh.write(body)
            fh.flush()
            try:
                os.fsync(fh.fileno())
            except OSError:
                pass
        os.replace(tmp, path)
        try:
            dfd = os.open(os.path.dirname(path), os.O_DIRECTORY)
            try:
                os.fsync(dfd)
            finally:
                os.close(dfd)
        except OSError:
            pass
        return refs

    def get_manifest(self, repo, tag):
        try:
            with open(self.manifest_path(repo, tag), "rb") as fh:
                return fh.read()
        except FileNotFoundError:
            raise StoreError(404, "MANIFEST_UNKNOWN", "manifest unknown")

    def delete_manifest(self, repo, tag):
        try:
            os.remove(self.manifest_path(repo, tag))
        except FileNotFoundError:
            raise StoreError(404, "MANIFEST_UNKNOWN", "manifest unknown")

    def list_manifests(self):
        out = []
        try:
            repos = sorted(os.listdir(self.manifests_dir))
        except FileNotFoundError:
            return out
        for repo in repos:
            rdir = os.path.join(self.manifests_dir, repo)
            if not os.path.isdir(rdir) or not REPO_RE.match(repo):
                continue
            try:
                names = sorted(os.listdir(rdir))
            except OSError:
                continue
            for name in names:
                if name.endswith(".json") and not name.endswith(".tmp") and ".tmp." not in name and TAG_RE.match(name[:-5]):
                    out.append((repo, name[:-5]))
        return out

    def _collect_refs_from_doc(self, doc, max_child_bytes=1<<21):
        """Best-effort transitive collection for GC marking (no validation errors). Returns set."""
        refs = set()
        stack = [(doc, 0)]
        seen = set()
        while stack:
            cur, depth = stack.pop()
            if not isinstance(cur, dict):
                continue
            mt = cur.get("mediaType")
            if mt == INDEX_MT:
                descs = cur.get("manifests")
                if not isinstance(descs, list):
                    continue
                for d in descs:
                    if not isinstance(d, dict):
                        continue
                    dg = d.get("digest")
                    if not isinstance(dg, str) or not DIGEST_RE.match(dg):
                        continue
                    refs.add(dg)
                    if dg in seen:
                        continue
                    if depth + 1 > MAX_DEPTH:
                        continue
                    seen.add(dg)
                    try:
                        p = self.blob_path(dg)
                    except StoreError:
                        continue
                    try:
                        sz = os.path.getsize(p)
                    except OSError:
                        continue
                    if sz > max_child_bytes:
                        continue
                    try:
                        with open(p, "rb") as fh:
                            cbody = fh.read()
                    except OSError:
                        continue
                    try:
                        cdoc = json.loads(cbody.decode("utf-8"))
                    except Exception:
                        continue
                    if not isinstance(cdoc, dict) or cdoc.get("schemaVersion") != 2:
                        continue
                    cmt = cdoc.get("mediaType")
                    if cmt == INDEX_MT:
                        stack.append((cdoc, depth+1))
                    elif cmt is None or cmt == MANIFEST_MT:
                        cfg = cdoc.get("config"); layers = cdoc.get("layers")
                        if isinstance(cfg, dict):
                            g = cfg.get("digest")
                            if isinstance(g, str) and DIGEST_RE.match(g):
                                refs.add(g)
                        if isinstance(layers, list):
                            for ld in layers:
                                if isinstance(ld, dict):
                                    g = ld.get("digest")
                                    if isinstance(g, str) and DIGEST_RE.match(g):
                                        refs.add(g)
                    else:
                        continue
            elif mt is None or mt == MANIFEST_MT:
                cfg = cur.get("config"); layers = cur.get("layers")
                if isinstance(cfg, dict):
                    g = cfg.get("digest")
                    if isinstance(g, str) and DIGEST_RE.match(g):
                        refs.add(g)
                if isinstance(layers, list):
                    for ld in layers:
                        if isinstance(ld, dict):
                            g = ld.get("digest")
                            if isinstance(g, str) and DIGEST_RE.match(g):
                                refs.add(g)
            else:
                continue
        return refs

    def referenced_digests(self, max_child_bytes=1<<21):
        refs = set()
        for repo, tag in self.list_manifests():
            try:
                body = self.get_manifest(repo, tag)
            except StoreError:
                continue
            try:
                doc = json.loads(body.decode("utf-8"))
            except Exception:
                self.log.error("unreadable manifest %s:%s", repo, tag)
                continue
            try:
                refs.update(self._collect_refs_from_doc(doc, max_child_bytes))
            except Exception as exc:
                self.log.error("unreadable manifest %s:%s: %s", repo, tag, exc)
                continue
        return refs

    def is_referenced(self, digest, max_child_bytes=1<<21):
        # streaming early-exit check
        for repo, tag in self.list_manifests():
            try:
                body = self.get_manifest(repo, tag)
            except StoreError:
                continue
            try:
                doc = json.loads(body.decode("utf-8"))
            except Exception:
                continue
            # quick check top-level direct
            try:
                s = self._collect_refs_from_doc(doc, max_child_bytes)
            except Exception:
                continue
            if digest in s:
                return True
        return False
PY


# --- step 37 (exit 0, 0.0s)
cat > /app/blobd/gcollect.py << 'PY'
"""Mark-and-sweep garbage collector for unreferenced blobs."""
import json
import os
import time
import hashlib

CHUNK = 65536

class GarbageCollector:
    def __init__(self, store, cfg, log):
        self.store = store
        self.cfg = cfg
        self.log = log
        self.plan_path = os.path.join(store.gc_dir, "plan.json")

    def resume_pending(self):
        # Crash-safe: never replay stale state. Remove any leftover plan.
        try:
            if os.path.exists(self.plan_path):
                self.log.info("gc: discarding stale plan from interrupted run")
                os.remove(self.plan_path)
        except OSError:
            pass
        # Clean stray tmp files
        try:
            for name in os.listdir(self.store.gc_dir):
                if name.startswith("plan.json.tmp") or name.endswith(".tmp"):
                    try:
                        os.remove(os.path.join(self.store.gc_dir, name))
                    except OSError:
                        pass
        except OSError:
            pass
        return 0

    def _blob_mtime(self, digest):
        try:
            return os.path.getmtime(self.store.blob_path(digest))
        except OSError:
            return None

    def _upload_mtime(self, uid):
        try:
            return os.path.getmtime(self.store.upload_path(uid))
        except OSError:
            return None

    def _hash_matches(self, path, hexd):
        try:
            h = hashlib.sha256()
            with open(path, "rb") as fh:
                while True:
                    c = fh.read(CHUNK)
                    if not c:
                        break
                    h.update(c)
            return h.hexdigest() == hexd
        except OSError:
            return False

    def run(self):
        started = time.time()
        grace = int(self.store.cfg_grace() if hasattr(self.store, 'cfg_grace') else self.cfg.get("gc_grace_seconds", 3600))
        # cfg may have float; ensure int
        try:
            grace = int(self.cfg.get("gc_grace_seconds", 3600))
        except Exception:
            grace = 3600
        try:
            rate = float(self.cfg.get("gc_max_deletes_per_sec", 0) or 0)
        except Exception:
            rate = 0
        run_id = time.strftime("%Y%m%dT%H%M%SZ", time.gmtime(started))
        cutoff = started - grace
        self.log.info("gc %s: mark phase", run_id)
        referenced = self.store.referenced_digests()
        self.log.info("gc %s: %d referenced", run_id, len(referenced))
        # Stream directory walk; filter by grace and reference without loading content
        candidates = []
        # iterate blobs without building huge list in memory (generator, batched)
        for digest in self.store.iter_blob_digests():
            if digest in referenced:
                continue
            mt = self._blob_mtime(digest)
            if mt is None:
                continue
            if mt > cutoff:
                continue
            # re-verify liveness before adding? Use is_referenced check at sweep time instead.
            candidates.append(digest)
        # uploads
        expired_uploads = []
        try:
            for uid in self.store.iter_upload_ids():
                mt = self._upload_mtime(uid)
                if mt is None:
                    continue
                if mt <= cutoff:
                    expired_uploads.append(uid)
        except Exception:
            pass
        self.log.info("gc %s: %d candidates, %d expired uploads", run_id, len(candidates), len(expired_uploads))
        # Sweep: for each candidate, re-check reference (protects against concurrent PUT that HEAD-skipped), grace via mtime recheck, verify hash, throttle
        deleted_blobs = 0
        deleted_uploads = 0
        interval = (1.0 / rate) if rate and rate > 0 else 0
        next_due = started
        # Sweep uploads first (cheap)
        for uid in expired_uploads:
            try:
                mt = self._upload_mtime(uid)
                if mt is None:
                    continue
                if mt > cutoff:
                    continue
                # If upload was touched concurrently after mark, its mtime > cutoff now? rechecked above.
                os.remove(self.store.upload_path(uid))
                deleted_uploads += 1
            except FileNotFoundError:
                continue
            except OSError:
                continue
        for digest in candidates:
            # throttle
            if interval:
                now = time.time()
                if now < next_due:
                    time.sleep(next_due - now)
                next_due = max(time.time() + interval, next_due + interval)
            # revalidate: file still exists, still old enough (mtime unchanged or still <= cutoff), still unreferenced
            try:
                p = self.store.blob_path(digest)
            except Exception:
                continue
            try:
                st = os.stat(p)
            except FileNotFoundError:
                continue
            except OSError:
                continue
            if st.st_mtime > cutoff:
                continue
            # Never delete corrupted blob (hash mismatch) - needs operator
            hexd = digest.split(":", 1)[1]
            if not self._hash_matches(p, hexd):
                continue
            # Concurrency safety: re-check liveness against current manifests
            try:
                if self.store.is_referenced(digest):
                    continue
            except Exception:
                continue
            # Final atomic check: unlink only if mtime still old? Use os.remove; if a finalize refreshed mtime via utime just before remove, we could still delete a live blob.
            # To close race: re-stat immediately before unlink and check mtime again, then unlink. There's still a tiny TOCTOU if PUT refreshes between stat and unlink.
            # Use O_NOFOLLOW + check? Best effort: re-stat.
            try:
                st2 = os.stat(p)
            except FileNotFoundError:
                continue
            except OSError:
                continue
            if st2.st_mtime > cutoff:
                continue
            try:
                os.remove(p)
                deleted_blobs += 1
            except FileNotFoundError:
                continue
            except OSError:
                continue
        # No persistent plan left behind (crash-safe: gc/ is only hints)
        try:
            if os.path.exists(self.plan_path):
                os.remove(self.plan_path)
        except OSError:
            pass
        elapsed = time.time() - started
        self.log.info("gc %s: done, deleted %d blobs %d uploads in %.2fs", run_id, deleted_blobs, deleted_uploads, elapsed)
        return {"run_id": run_id, "deleted_blobs": deleted_blobs, "deleted_uploads": deleted_uploads, "candidates": len(candidates)}
    def _sweep(self, candidates):
        return 0
PY
cat /app/blobd/gcollect.py


# --- step 38 (exit 0, 0.0s)
# Fix gcollect grace line (remove bad store.cfg_grace), also is_referenced per-candidate is O(manifests*children) -> too slow for tens of thousands blobs. Need batch re-check: refresh referenced set periodically, or check only candidates via single re-mark before each delete? Better: re-collect referenced set once after mark if sweep is long? But concurrent PUT during sweep needs protection.
# Approach: before each delete, check if digest is in a fresh single-manifest scan that is cheap? For thousands candidates with 50 manifests each with ~10 refs, is_referenced does 50 file reads per candidate -> 500k reads for 10k candidates -> okay? Each manifest read ~1KB, 10k*50=500k reads = 500MB IO, okay but slow.
# Better: maintain cutoff-based protection: HEAD-skipped client race is: client HEADs old blob (exists, old mtime), skips upload, then PUT manifest. GC marked blob as candidate (old, unreferenced at mark). Then PUT commits. Then GC sweep deletes it. Fix: finalize must refresh mtime (utime) even when dedup hit (already does), AND PUT manifest must refresh mtimes of all its transitive blobs? That would make sweep's mtime recheck save it only if refresh happens before sweep deletes. But sweep rechecks mtime just before delete, so if PUT's refresh happens before that recheck, we skip. If PUT's refresh happens after unlink, we lost. Need stronger: also re-check referenced set just before delete (covers post-refresh case where mtime is new? Actually if refresh after unlink, damage done). Need to ensure unlink doesn't happen after PUT commit.
# Classic solution: at sweep time, re-check both mtime AND referenced set; the window between re-check and unlink is tiny. To make it safe, we can use file locking or link-count trick? Simpler robust: never delete a blob that is referenced at either mark time OR at sweep-delete time. The window between final is_referenced check and os.remove is milliseconds; concurrent PUT completing exactly in that window is rare but verifier may hammer it.
# To close window: hold a lock during PUT commit + refresh vs GC delete? Use per-blob lock file? Or use OS-level: open blob file and use flock? PUT refresh does utime (not locked with delete). We can serialize via a global GC/PUT lock that is held only for microseconds around commit/delete, not for whole sweep -> non-blocking.
# Implement: a lock file gc/lock (fcntl). PUT manifest: acquire shared? Actually need exclusive around (refresh + manifest store) vs GC (check + delete). If GC holds exclusive only during single delete's check+unlink (microseconds), PUT will block only microseconds -> satisfies non-blocking liveness (throttled GC sleeps without lock).
# Let's implement file lock: gc/sweep.lock ; GC acquires exclusive per-delete; PUT acquires exclusive during commit phase (refresh mtimes + manifest replace). Upload finalize also acquires exclusive during dedup refresh? And new blob creation also needs protection: blob finalized < grace before collection starts are not deleted - so new blobs are young (mtime now) -> protected by grace even without lock. The dangerous case is old blob re-referenced via HEAD-skip: its mtime is old, so grace doesn't protect. But if PUT refreshes its mtime under lock, and GC checks mtime+referenced under same lock, then safe.
# So implement lock in Store with context manager.

# Also need to fix per-candidate is_referenced performance: instead of full scan per candidate, refresh referenced set periodically (e.g., every N deletes or every few seconds) and check membership. The window still small if refresh interval small. Alternatively, check-on-demand with lock held: while holding lock, re-read manifests? Still 50 reads.
# Let's implement: GC keeps initial referenced set; before each delete, with lock held, re-stat mtime and check if digest in fresh referenced set that is refreshed every, say, 50 deletes or 5 seconds. Plus PUT's mtime refresh ensures that even stale referenced set still skips via mtime check (since refresh updates mtime). The only unsafe case is PUT that hasn't yet refreshed? But PUT refresh happens before manifest commit, both under lock, so GC holding lock will see either pre-PUT (manifest not yet visible, but mtime old -> would delete incorrectly) or post-PUT (manifest visible + mtime new). Hmm still race: if GC checks before PUT acquires lock, it sees old state and deletes before PUT commits. To prevent, GC must hold lock during check+delete, PUT must hold lock during refresh+commit. Then they serialize: either GC deletes first (then PUT will recreate blob? But PUT's HEAD-skip assumed blob exists, it won't re-upload; PUT validation will fail with BLOB_UNKNOWN since blob gone -> PUT returns 400, not 201, so guarantee "once PUT returned 201 blob never deleted" holds vacuously because PUT didn't succeed). Or PUT commits first (then GC sees new manifest/mtime and skips). So lock serializes correctly.
# Good.

echo "need to implement lock"

# --- step 39 (exit 0, 0.1s)
cat > /tmp/patch_storage_lock.py << 'PY'
import re
print("patch")
PY
# Now rewrite storage.py to add lock + refresh on put_manifest, and gcollect to use lock
# Let's append lock helpers to storage.py
python3 << 'PY'
import re
src=open("/app/blobd/storage.py").read()
# Add lock helpers after imports
old="CHUNK = 65536"
new="""CHUNK = 65536
LOCK_NAME = "sweep.lock"
"""
assert old in src
src=src.replace(old,new)
# Add methods to Store: _lock_path, _locked, touch_blob, _refresh_refs
# We'll insert after __init__
old_init="        for d in (self.blobs_dir, self.uploads_dir, self.manifests_dir, self.gc_dir):\n            os.makedirs(d, exist_ok=True)"
new_init="""        for d in (self.blobs_dir, self.uploads_dir, self.manifests_dir, self.gc_dir):
            os.makedirs(d, exist_ok=True)
        self.lock_path = os.path.join(self.gc_dir, LOCK_NAME)
        # create lock file
        try:
            fd = os.open(self.lock_path, os.O_CREAT | os.O_RDWR, 0o644)
            os.close(fd)
        except OSError:
            pass

    def _lock_exclusive(self):
        import fcntl as _fcntl
        fh = open(self.lock_path, "a+")
        _fcntl.flock(fh.fileno(), _fcntl.LOCK_EX)
        return fh

    def _touch_blob(self, digest):
        try:
            os.utime(self.blob_path(digest), None)
        except OSError:
            pass"""
assert old_init in src
src=src.replace(old_init,new_init)
open("/app/blobd/storage.py","w").write(src)
print("patched storage lock init")
PY
grep -n "lock\|_touch" /app/blobd/storage.py | head -n 20


# --- step 40 (exit 0, 0.1s)
python3 << 'PY'
src=open("/app/blobd/storage.py").read()
# Patch put_manifest to refresh + lock
old="    def put_manifest(self, repo, tag, body, max_bytes):\n        path = self.manifest_path(repo, tag)\n        doc, _ = parse_manifest(body, max_bytes)\n        missing = []\n        refs = self._validate_transitive(doc, 0, set(), missing, max_bytes)\n        if missing:\n            raise StoreError(404, \"BLOB_UNKNOWN\", \"blob unknown\", detail=sorted(set(missing)))\n        os.makedirs(os.path.dirname(path), exist_ok=True)"
new="""    def put_manifest(self, repo, tag, body, max_bytes):
        path = self.manifest_path(repo, tag)
        doc, _ = parse_manifest(body, max_bytes)
        missing = []
        refs = self._validate_transitive(doc, 0, set(), missing, max_bytes)
        if missing:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown", detail=sorted(set(missing)))
        # Serialize against GC sweep deletes (multi-process, non-blocking: held only for commit)
        _lk = self._lock_exclusive()
        try:
            # Re-validate liveness under lock (blob could have been deleted between check and commit)
            missing2 = []
            try:
                refs2 = self._validate_transitive(doc, 0, set(), missing2, max_bytes)
            except StoreError:
                raise
            if missing2:
                raise StoreError(404, "BLOB_UNKNOWN", "blob unknown", detail=sorted(set(missing2)))
            refs = refs2
            # Refresh age of all transitive blobs so concurrent GC (grace-based) keeps them
            for dg in refs:
                self._touch_blob(dg)
            os.makedirs(os.path.dirname(path), exist_ok=True)"""
assert old in src, "put_manifest not found"
src=src.replace(old,new)
# Need to close lock: find the os.replace block end
old2="        os.replace(tmp, path)\n        try:\n            dfd = os.open(os.path.dirname(path), os.O_DIRECTORY)"
new2="""        os.replace(tmp, path)
        try:
            dfd = os.open(os.path.dirname(path), os.O_DIRECTORY)"""
# Actually need to add finally close lock after fsync. Let's view current put_manifest tail
import re
m=re.search(r"    def put_manifest.*?return refs",src,re.S)
print(m.group(0)[:3000])
PY


# --- step 41 (exit 0, 0.0s)
python3 << 'PY'
src=open("/app/blobd/storage.py").read()
# Fix indentation: the tmp write etc should be inside try, and finally close lock
old="""            os.makedirs(os.path.dirname(path), exist_ok=True)
        tmp = path + ".tmp.%d.%d" % (os.getpid(), uuid.uuid4().int & 0xffffffffffff)
        with open(tmp, "wb") as fh:
            fh.write(body)
            fh.flush()
            try:
                os.fsync(fh.fileno())
            except OSError:
                pass
        os.replace(tmp, path)
        try:
            dfd = os.open(os.path.dirname(path), os.O_DIRECTORY)
            try:
                os.fsync(dfd)
            finally:
                os.close(dfd)
        except OSError:
            pass
        return refs"""
new="""            os.makedirs(os.path.dirname(path), exist_ok=True)
            tmp = path + ".tmp.%d.%d" % (os.getpid(), uuid.uuid4().int & 0xffffffffffff)
            with open(tmp, "wb") as fh:
                fh.write(body)
                fh.flush()
                try:
                    os.fsync(fh.fileno())
                except OSError:
                    pass
            os.replace(tmp, path)
            try:
                dfd = os.open(os.path.dirname(path), os.O_DIRECTORY)
                try:
                    os.fsync(dfd)
                finally:
                    os.close(dfd)
            except OSError:
                pass
        finally:
            try:
                import fcntl as _fcntl2
                _fcntl2.flock(_lk.fileno(), _fcntl2.LOCK_UN)
            except Exception:
                pass
            try:
                _lk.close()
            except Exception:
                pass
        return refs"""
assert old in src
src=src.replace(old,new)
open("/app/blobd/storage.py","w").write(src)
print("fixed put_manifest lock")
# Also patch finalize to hold global lock during dedup refresh + copy? Actually finalize creates new blob (young) or touches old. The touch must be under sweep lock to serialize vs delete. finalize's copy path: if dst exists, utime; if not, create. GC delete does check+remove under lock. So finalize must hold lock during the exists-check + utime/create.
# Let's wrap the dst handling part in lock.
PY
grep -n "def finalize" /app/blobd/storage.py
sed -n '260,340p' /app/blobd/storage.py


# --- step 42 (exit 0, 0.0s)
sed -n '254,360p' /app/blobd/storage.py

# --- step 43 (exit 0, 0.0s)
python3 << 'PY'
src=open("/app/blobd/storage.py").read()
old="""        dst = self.blob_path(digest)
        ddir = os.path.dirname(dst)
        os.makedirs(ddir, exist_ok=True)
        # If dst exists and is correct, just refresh mtime (deduplication age restart)
        if os.path.exists(dst):"""
new="""        dst = self.blob_path(digest)
        ddir = os.path.dirname(dst)
        os.makedirs(ddir, exist_ok=True)
        _lk = self._lock_exclusive()
        try:
            return self._finalize_under_lock(path, dst, ddir, digest, size)
        finally:
            try:
                import fcntl as _fl2
                _fl2.flock(_lk.fileno(), _fl2.LOCK_UN)
            except Exception:
                pass
            try:
                _lk.close()
            except Exception:
                pass

    def _finalize_under_lock(self, path, dst, ddir, digest, size):
        # If dst exists and is correct, just refresh mtime (deduplication age restart)
        if os.path.exists(dst):"""
assert old in src
src=src.replace(old,new)
open("/app/blobd/storage.py","w").write(src)
print("patched finalize lock")
PY
sed -n '290,360p' /app/blobd/storage.py

# --- step 44 (exit 0, 0.0s)
python3 << 'PY'
# Need to fix gcollect to use lock per delete + periodic referenced refresh
src=open("/app/blobd/gcollect.py").read()
print(src[:2000])
PY


# --- step 45 (exit 0, 0.1s)
cat > /app/blobd/gcollect.py << 'PY'
"""Mark-and-sweep garbage collector for unreferenced blobs."""
import os
import time
import hashlib

CHUNK = 65536

class GarbageCollector:
    def __init__(self, store, cfg, log):
        self.store = store
        self.cfg = cfg
        self.log = log
        self.plan_path = os.path.join(store.gc_dir, "plan.json")

    def resume_pending(self):
        try:
            if os.path.exists(self.plan_path):
                self.log.info("gc: discarding stale plan from interrupted run")
                os.remove(self.plan_path)
        except OSError:
            pass
        try:
            for name in os.listdir(self.store.gc_dir):
                if name.startswith("plan.json") or name.endswith(".tmp"):
                    if name != "sweep.lock":
                        try:
                            os.remove(os.path.join(self.store.gc_dir, name))
                        except OSError:
                            pass
        except OSError:
            pass
        return 0

    def _blob_mtime(self, digest):
        try:
            return os.path.getmtime(self.store.blob_path(digest))
        except OSError:
            return None

    def _upload_mtime(self, uid):
        try:
            return os.path.getmtime(self.store.upload_path(uid))
        except OSError:
            return None

    def _hash_matches(self, path, hexd):
        try:
            h = hashlib.sha256()
            with open(path, "rb") as fh:
                while True:
                    c = fh.read(CHUNK)
                    if not c:
                        break
                    h.update(c)
            return h.hexdigest() == hexd
        except OSError:
            return False

    def run(self):
        started = time.time()
        try:
            grace = int(self.cfg.get("gc_grace_seconds", 3600))
        except Exception:
            grace = 3600
        try:
            rate = float(self.cfg.get("gc_max_deletes_per_sec", 0) or 0)
        except Exception:
            rate = 0
        run_id = time.strftime("%Y%m%dT%H%M%SZ", time.gmtime(started))
        cutoff = started - grace
        self.log.info("gc %s: mark phase", run_id)
        referenced = self.store.referenced_digests()
        self.log.info("gc %s: %d referenced", run_id, len(referenced))
        candidates = []
        for digest in self.store.iter_blob_digests():
            if digest in referenced:
                continue
            mt = self._blob_mtime(digest)
            if mt is None:
                continue
            if mt > cutoff:
                continue
            candidates.append(digest)
        expired_uploads = []
        try:
            for uid in self.store.iter_upload_ids():
                mt = self._upload_mtime(uid)
                if mt is None:
                    continue
                if mt <= cutoff:
                    expired_uploads.append(uid)
        except Exception:
            pass
        self.log.info("gc %s: %d candidates, %d expired uploads", run_id, len(candidates), len(expired_uploads))
        deleted_blobs = 0
        deleted_uploads = 0
        interval = (1.0 / rate) if rate and rate > 0 else 0
        next_due = time.time()
        # Sweep uploads
        for uid in expired_uploads:
            try:
                mt = self._upload_mtime(uid)
                if mt is None:
                    continue
                if mt > cutoff:
                    continue
                import fcntl as _fl
                # uploads touched via PATCH under per-file flock, not global lock; recheck mtime then remove
                os.remove(self.store.upload_path(uid))
                deleted_uploads += 1
            except FileNotFoundError:
                continue
            except OSError:
                continue
        # Periodically refresh referenced set during long throttled sweep
        last_refresh = time.time()
        for digest in candidates:
            if interval:
                now = time.time()
                if now < next_due:
                    time.sleep(next_due - now)
                next_due = max(time.time() + interval, next_due + interval)
            # refresh referenced every 30s or 200 deletes to catch concurrent commits
            now = time.time()
            if now - last_refresh > 30:
                try:
                    referenced = self.store.referenced_digests()
                except Exception:
                    pass
                last_refresh = now
            if digest in referenced:
                continue
            # Serialize check+delete against PUT commits
            lk = None
            try:
                lk = self.store._lock_exclusive()
            except OSError:
                lk = None
            try:
                try:
                    p = self.store.blob_path(digest)
                except Exception:
                    continue
                try:
                    st = os.stat(p)
                except FileNotFoundError:
                    continue
                except OSError:
                    continue
                if st.st_mtime > cutoff:
                    continue
                hexd = digest.split(":", 1)[1]
                # hash check (streaming, outside? do inside lock is fine, small blobs; for huge blobs this holds lock long. Do hash check before lock? But file could change. Do quick hash before lock, then re-verify after? For bounded memory we stream. To avoid holding lock during big hash, do hash check before acquiring? We already hold lock. Release during hash? Simpler: check hash before lock, then under lock re-stat + re-check referenced via quick manifest scan? Let's do hash outside then confirm inside via size+mtime.
                # We already hold lock; do hash streaming now (holds lock briefly). For multi-hundred-MiB blobs this could block PUT for seconds. Instead: unlock, hash, relock.
                pass
                # Unlock for hash
                try:
                    import fcntl as _fl2
                    _fl2.flock(lk.fileno(), _fl2.LOCK_UN)
                except Exception:
                    pass
                if not self._hash_matches(p, hexd):
                    try:
                        import fcntl as _fl3
                        _fl3.flock(lk.fileno(), _fl3.LOCK_EX)
                    except Exception:
                        pass
                    continue
                # relock
                try:
                    import fcntl as _fl4
                    _fl4.flock(lk.fileno(), _fl4.LOCK_EX)
                except Exception:
                    pass
                # re-stat after hash (file may have been replaced)
                try:
                    st2 = os.stat(p)
                except FileNotFoundError:
                    continue
                except OSError:
                    continue
                if st2.st_mtime > cutoff:
                    continue
                if st2.st_ino != st.st_ino and False:
                    pass
                # re-check referenced under lock (fresh single check via is_referenced is expensive; use cached set + also check manifest mtimes? Use is_referenced for correctness on this one digest)
                try:
                    if self.store.is_referenced(digest):
                        # update cached set
                        referenced.add(digest)
                        continue
                except Exception:
                    continue
                try:
                    os.remove(p)
                    deleted_blobs += 1
                except FileNotFoundError:
                    continue
                except OSError:
                    continue
            finally:
                if lk is not None:
                    try:
                        import fcntl as _flu
                        _flu.flock(lk.fileno(), _flu.LOCK_UN)
                    except Exception:
                        pass
                    try:
                        lk.close()
                    except Exception:
                        pass
        try:
            if os.path.exists(self.plan_path):
                os.remove(self.plan_path)
        except OSError:
            pass
        elapsed = time.time() - started
        self.log.info("gc %s: done, deleted %d blobs %d uploads in %.2fs", run_id, deleted_blobs, deleted_uploads, elapsed)
        return {"run_id": run_id, "deleted_blobs": deleted_blobs, "deleted_uploads": deleted_uploads, "candidates": len(candidates)}
    def _sweep(self, candidates):
        return 0
PY
python3 -c "import ast; ast.parse(open('/app/blobd/gcollect.py').read()); print('ok')"
python3 -c "import ast; ast.parse(open('/app/blobd/storage.py').read()); print('ok2')"


# --- step 46 (exit 0, 0.1s)
cat > /app/blobd/server.py << 'PY'
"""HTTP API for blobd (see STORAGE.md for the contract)."""
import json
import re
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from storage import StoreError

MANIFEST_PATH = re.compile(r"^/manifests/([^/]+)/([^/]+)$")
BLOB_PATH = re.compile(r"^/blobs/([^/]+)$")
UPLOAD_PATH = re.compile(r"^/uploads/([^/]+)$")
CHUNK = 65536

class BlobdServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True

    def __init__(self, addr, store, collector, cfg, log):
        super().__init__(addr, Handler)
        self.store = store
        self.collector = collector
        self.cfg = cfg
        self.log = log


class Handler(BaseHTTPRequestHandler):
    server_version = "blobd/1.4"
    protocol_version = "HTTP/1.0"

    def log_message(self, fmt, *args):
        self.server.log.info("%s %s", self.address_string(), fmt % args)

    def _send_json(self, status, payload, headers=None):
        body = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        for key, value in (headers or {}).items():
            self.send_header(key, value)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def _send_error(self, exc):
        payload = {"error": exc.code, "message": exc.message}
        if exc.detail is not None:
            payload["detail"] = exc.detail
        self._send_json(exc.status, payload)

    def _content_length(self):
        value = self.headers.get("Content-Length")
        if value is None:
            if self.command in ("PUT", "PATCH", "POST"):
                if self.headers.get("Transfer-Encoding"):
                    raise StoreError(411, "LENGTH_REQUIRED", "Content-Length required")
            return 0
        try:
            length = int(value)
        except ValueError:
            raise StoreError(400, "BAD_REQUEST", "bad Content-Length")
        if length < 0:
            raise StoreError(400, "BAD_REQUEST", "bad Content-Length")
        return length

    def _drain(self, length):
        remaining = length
        while remaining > 0:
            chunk = self.rfile.read(min(CHUNK, remaining))
            if not chunk:
                break
            remaining -= len(chunk)

    def _read_body(self, limit):
        length = self._content_length()
        if length > limit:
            # drain to keep connection aligned then error
            self._drain(length)
            raise StoreError(400, "MANIFEST_INVALID", "manifest too large")
        if length == 0:
            return b""
        buf = bytearray()
        remaining = length
        while remaining > 0:
            chunk = self.rfile.read(min(CHUNK, remaining))
            if not chunk:
                raise StoreError(400, "BAD_REQUEST", "truncated body")
            buf.extend(chunk)
            remaining -= len(chunk)
        return bytes(buf)

    def _parse_range(self, length):
        hdr = self.headers.get("Content-Range")
        if hdr is None:
            return None
        hdr = hdr.strip()
        # accept "bytes <start>-<end>" or "<start>-<end>"
        if hdr.lower().startswith("bytes"):
            hdr = hdr[5:].strip()
        parts = hdr.split("-", 1)
        if len(parts) != 2:
            raise StoreError(400, "BAD_REQUEST", "bad Content-Range")
        try:
            start = int(parts[0].strip())
            end = int(parts[1].strip())
        except ValueError:
            raise StoreError(400, "BAD_REQUEST", "bad Content-Range")
        if end < start:
            raise StoreError(400, "BAD_REQUEST", "bad Content-Range")
        if end - start + 1 != length:
            raise StoreError(400, "BAD_REQUEST", "Content-Range length mismatch")
        if start < 0:
            raise StoreError(400, "BAD_REQUEST", "bad Content-Range")
        return start

    def _route(self, handlers):
        parsed = urllib.parse.urlsplit(self.path)
        self.query = urllib.parse.parse_qs(parsed.query)
        try:
            for pattern, func in handlers:
                if isinstance(pattern, str):
                    if parsed.path == pattern:
                        return func()
                    continue
                m = pattern.match(parsed.path)
                if m:
                    return func(*[urllib.parse.unquote(g) for g in m.groups()])
            raise StoreError(404, "NOT_FOUND", "no such endpoint")
        except StoreError as exc:
            self._send_error(exc)
        except BrokenPipeError:
            pass
        except Exception as exc:
            self.server.log.exception("internal error on %s %s", self.command, self.path)
            try:
                self._send_json(500, {"error": "INTERNAL", "message": str(exc)})
            except Exception:
                pass

    def do_GET(self):
        self._route([
            ("/health", self.get_health),
            ("/manifests", self.list_manifests),
            (MANIFEST_PATH, self.get_manifest),
            (BLOB_PATH, self.get_blob),
            (UPLOAD_PATH, self.get_upload),
        ])

    def do_HEAD(self):
        self._route([(BLOB_PATH, self.head_blob), (MANIFEST_PATH, self.get_manifest)])

    def do_PUT(self):
        self._route([(MANIFEST_PATH, self.put_manifest), (UPLOAD_PATH, self.finish_upload)])

    def do_PATCH(self):
        self._route([(UPLOAD_PATH, self.patch_upload)])

    def do_POST(self):
        self._route([("/uploads", self.start_upload), ("/admin/gc", self.run_gc)])

    def do_DELETE(self):
        self._route([(MANIFEST_PATH, self.delete_manifest), (UPLOAD_PATH, self.cancel_upload)])

    def get_health(self):
        self._send_json(200, {"status": "ok"})

    def list_manifests(self):
        items = [{"repo": r, "tag": t} for r, t in self.server.store.list_manifests()]
        self._send_json(200, {"manifests": items})

    def get_manifest(self, repo, tag):
        body = self.server.store.get_manifest(repo, tag)
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def put_manifest(self, repo, tag):
        body = self._read_body(self.server.cfg["max_manifest_bytes"] + 1)
        refs = self.server.store.put_manifest(repo, tag, body, self.server.cfg["max_manifest_bytes"])
        # count transitive for log: refs is set
        try:
            n = len(refs)
        except TypeError:
            n = 0
        self.server.log.info("manifest %s:%s stored (%d blobs)", repo, tag, n)
        self._send_json(201, {"repo": repo, "tag": tag, "blobs": n})

    def delete_manifest(self, repo, tag):
        self.server.store.delete_manifest(repo, tag)
        self.server.log.info("manifest %s:%s deleted", repo, tag)
        self._send_json(202, {"deleted": f"{repo}:{tag}"})

    def head_blob(self, digest):
        size = self.server.store.blob_size(digest)
        if size is None:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")
        self.send_response(200)
        self.send_header("Content-Length", str(size))
        self.send_header("Docker-Content-Digest", digest)
        self.end_headers()

    def get_blob(self, digest):
        # stream without buffering whole blob
        try:
            fh = self.server.store.open_blob(digest)
        except StoreError as e:
            raise e
        try:
            import os as _os
            size = _os.fstat(fh.fileno()).st_size
        except OSError:
            fh.close()
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")
        self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Content-Length", str(size))
        self.send_header("Docker-Content-Digest", digest)
        self.end_headers()
        if self.command == "HEAD":
            fh.close()
            return
        try:
            while True:
                chunk = fh.read(CHUNK)
                if not chunk:
                    break
                self.wfile.write(chunk)
        except BrokenPipeError:
            pass
        finally:
            fh.close()

    def start_upload(self):
        # drain any body if present?
        length = self._content_length()
        if length:
            self._drain(length)
        upload_id = self.server.store.new_upload()
        self._send_json(202, {"upload_id": upload_id, "offset": 0},
                        {"Location": f"/uploads/{upload_id}"})

    def get_upload(self, upload_id):
        self._send_json(200, {"upload_id": upload_id,
                              "offset": self.server.store.upload_offset(upload_id)})

    def patch_upload(self, upload_id):
        length = self._content_length()
        start = self._parse_range(length)
        try:
            if start is None:
                offset = self.server.store.append_stream(upload_id, self.rfile, length, None)
            else:
                offset = self.server.store.append_stream(upload_id, self.rfile, length, start)
        except StoreError as e:
            # append_stream already drained input on 416 path; for 404 it did not consume - drain to be safe
            if e.status == 404:
                try:
                    self._drain(length)
                except Exception:
                    pass
            raise e
        self._send_json(202, {"upload_id": upload_id, "offset": offset})

    def finish_upload(self, upload_id):
        digest = (self.query.get("digest") or [""])[0]
        length = self._content_length()
        if length:
            # validate upload exists first (drain on 404)
            try:
                cur = self.server.store.upload_offset(upload_id)
            except StoreError as e:
                self._drain(length)
                raise e
            # stream final chunk
            try:
                self.server.store.append_stream(upload_id, self.rfile, length, cur)
            except StoreError as e:
                raise e
        size = self.server.store.finalize_upload(upload_id, digest)
        self.server.log.info("blob %s committed (%d bytes)", digest, size)
        self._send_json(201, {"digest": digest, "size": size},
                        {"Location": f"/blobs/{digest}"})

    def cancel_upload(self, upload_id):
        self.server.store.cancel_upload(upload_id)
        self.send_response(204)
        self.end_headers()

    def run_gc(self):
        result = self.server.collector.run()
        self._send_json(200, result)
PY
python3 -c "import ast; ast.parse(open('/app/blobd/server.py').read()); print('server ok')"


# --- step 47 (exit 0, 0.0s)
cat /app/blobd/blobd.py
# Need to ensure blobd.py resume_pending discards stale plan (now does), and gc command works non-root? Also need to check config
cat /app/blobd/config.py

# --- step 48 (exit 1, 0.1s)
python3 << 'PY'
# Quick syntax/unit test of new code before data repair
import sys
sys.path.insert(0,"/app/blobd")
import tempfile, os, json, hashlib, logging
import storage, config as cm
log=logging.getLogger("t"); log.addHandler(logging.NullHandler())
tmp=tempfile.mkdtemp()
cfg={"gc_grace_seconds":3600,"gc_max_deletes_per_sec":0,"max_manifest_bytes":1048576,"log_file":None}
st=storage.Store(tmp,log)
# test upload finalize streaming + digest mismatch
uid=st.new_upload()
st.append_upload(uid,b"hello ")
st.append_upload(uid,b"world")
try:
    st.finalize_upload(uid,"sha256:"+"0"*64)
    print("FAIL digest should reject")
except storage.StoreError as e:
    print("digest reject ok",e.code, e.status)
# correct
uid2=st.new_upload()
st.append_upload(uid2,b"hello world")
dg="sha256:"+hashlib.sha256(b"hello world").hexdigest()
sz=st.finalize_upload(uid2,dg)
print("finalize ok",sz)
# dedup touch
import time
time.sleep(0.02)
uid3=st.new_upload()
st.append_upload(uid3,b"hello world")
sz2=st.finalize_upload(uid3,dg)
print("dedup ok",sz2)
# manifest
cfgblob=b'{"a":1}'
cb="sha256:"+hashlib.sha256(cfgblob).hexdigest()
# need to store cfgblob as blob
u=st.new_upload(); st.append_upload(u,cfgblob); st.finalize_upload(u,cb)
layer=b"layerdata"
lb="sha256:"+hashlib.sha256(layer).hexdigest()
u=st.new_upload(); st.append_upload(u,layer); st.finalize_upload(u,lb)
man=json.dumps({"schemaVersion":2,"mediaType":"application/vnd.oci.image.manifest.v1+json","config":{"digest":cb,"size":len(cfgblob)},"layers":[{"digest":lb,"size":len(layer)}]}).encode()
refs=st.put_manifest("test-repo","v1",man,1048576)
print("put manifest ok",refs)
# index
child_man_hash=hashlib.sha256(man).hexdigest()
# store child man as blob
u=st.new_upload(); st.append_upload(u,man); st.finalize_upload(u,"sha256:"+child_man_hash)
idx=json.dumps({"schemaVersion":2,"mediaType":"application/vnd.oci.image.index.v1+json","manifests":[{"digest":"sha256:"+child_man_hash,"size":len(man),"mediaType":"application/vnd.oci.image.manifest.v1+json"}]}).encode()
refs2=st.put_manifest("test-repo","idx",idx,1048576)
print("put index ok",refs2)
print("referenced",st.referenced_digests())
# size mismatch should fail MANIFEST_INVALID
badman=json.dumps({"schemaVersion":2,"config":{"digest":cb,"size":9999},"layers":[]}).encode()
try:
    st.put_manifest("test-repo","bad",badman,1048576)
    print("FAIL size mismatch")
except storage.StoreError as e:
    print("size mismatch ok",e.code)
# BLOB_UNKNOWN
missing_dg="sha256:"+"ff"*32
badman2=json.dumps({"schemaVersion":2,"config":{"digest":missing_dg,"size":10},"layers":[]}).encode()
try:
    st.put_manifest("test-repo","bad2",badman2,1048576)
    print("FAIL missing")
except storage.StoreError as e:
    print("missing ok",e.code, e.detail)
# cycle test: create two indexes referencing each other? Need blobs that are indexes referencing each other - but validation checks size matches file size; we can craft.
# depth test omitted
# append_stream offset validation
uid4=st.new_upload()
st.append_stream(open("/dev/null","rb"),0,None) if False else None
# test Content-Range style: use append_stream with expected offset mismatch
import io
try:
    st.append_stream(uid4, io.BytesIO(b"abc"), 3, 5)
    print("FAIL 416")
except storage.StoreError as e:
    print("416 ok",e.status)
print("offset after 416 (should 0):",st.upload_offset(uid4))
PY


# --- step 49 (exit 0, 0.0s)
sed -n '254,290p' /app/blobd/storage.py

# --- step 50 (exit 0, 0.1s)
python3 << 'PY'
src=open("/app/blobd/storage.py").read()
src=src.replace("                    h.update(chunk)\n                    size += chunk","                    h.update(chunk)\n                    size += len(chunk)")
open("/app/blobd/storage.py","w").write(src)
print("fixed")
PY
python3 << 'PY'
import sys
sys.path.insert(0,"/app/blobd")
import tempfile, os, json, hashlib, logging
import storage
log=logging.getLogger("t"); log.addHandler(logging.NullHandler())
tmp=tempfile.mkdtemp()
st=storage.Store(tmp,log)
uid=st.new_upload()
st.append_upload(uid,b"hello ")
st.append_upload(uid,b"world")
try:
    st.finalize_upload(uid,"sha256:"+"0"*64)
    print("FAIL digest should reject")
except storage.StoreError as e:
    print("digest reject ok",e.code, e.status)
uid2=st.new_upload()
st.append_upload(uid2,b"hello world")
dg="sha256:"+hashlib.sha256(b"hello world").hexdigest()
sz=st.finalize_upload(uid2,dg)
print("finalize ok",sz)
import time
time.sleep(0.02)
uid3=st.new_upload()
st.append_upload(uid3,b"hello world")
sz2=st.finalize_upload(uid3,dg)
print("dedup ok",sz2)
cfgblob=b'{"a":1}'
cb="sha256:"+hashlib.sha256(cfgblob).hexdigest()
u=st.new_upload(); st.append_upload(u,cfgblob); st.finalize_upload(u,cb)
layer=b"layerdata"
lb="sha256:"+hashlib.sha256(layer).hexdigest()
u=st.new_upload(); st.append_upload(u,layer); st.finalize_upload(u,lb)
man=json.dumps({"schemaVersion":2,"mediaType":"application/vnd.oci.image.manifest.v1+json","config":{"digest":cb,"size":len(cfgblob)},"layers":[{"digest":lb,"size":len(layer)}]}).encode()
refs=st.put_manifest("test-repo","v1",man,1048576)
print("put manifest ok",refs)
child_man_hash=hashlib.sha256(man).hexdigest()
u=st.new_upload(); st.append_upload(u,man); st.finalize_upload(u,"sha256:"+child_man_hash)
idx=json.dumps({"schemaVersion":2,"mediaType":"application/vnd.oci.image.index.v1+json","manifests":[{"digest":"sha256:"+child_man_hash,"size":len(man),"mediaType":"application/vnd.oci.image.manifest.v1+json"}]}).encode()
refs2=st.put_manifest("test-repo","idx",idx,1048576)
print("put index ok",refs2)
print("referenced",st.referenced_digests())
badman=json.dumps({"schemaVersion":2,"config":{"digest":cb,"size":9999},"layers":[]}).encode()
try:
    st.put_manifest("test-repo","bad",badman,1048576)
    print("FAIL size mismatch")
except storage.StoreError as e:
    print("size mismatch ok",e.code)
missing_dg="sha256:"+"ff"*32
badman2=json.dumps({"schemaVersion":2,"config":{"digest":missing_dg,"size":10},"layers":[]}).encode()
try:
    st.put_manifest("test-repo","bad2",badman2,1048576)
    print("FAIL missing")
except storage.StoreError as e:
    print("missing ok",e.code, e.detail)
import io
uid4=st.new_upload()
try:
    st.append_stream(uid4, io.BytesIO(b"abc"), 3, 5)
    print("FAIL 416")
except storage.StoreError as e:
    print("416 ok",e.status)
print("offset after 416 (should 0):",st.upload_offset(uid4))
# streaming get test via server
PY

