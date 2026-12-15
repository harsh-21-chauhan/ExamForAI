# commands executed by muse-spark-1.3 in run 20261215-125559-meta-02-jzou

# --- step 1 (exit 0, 0.1s)
cat /app/INCIDENT.md; echo "===STORAGE==="; cat /app/blobd/STORAGE.md; echo "===LIST==="; ls -R /app/blobd | head -n 100


# --- step 2 (exit 0, 0.1s)
cat /app/blobd/blobd.py; echo "=====config.py===="; cat /app/blobd/config.py; echo "=====storage.py===="; cat /app/blobd/storage.py


# --- step 3 (exit 0, 0.1s)
cat /app/blobd/server.py; echo "=====gcollect.py===="; cat /app/blobd/gcollect.py


# --- step 4 (exit 0, 0.1s)
cat /etc/blobd/config.json; echo "===LOG==="; ls -l /var/log/blobd/ /var/lib/blobd/ 2>&1 | head -n 50; echo "===STORE LIST==="; ls /var/lib/blobd/; du -sh /var/lib/blobd/* 2>&1 | head -n 20; find /var/lib/blobd -type f | head -n 30; find /var/lib/blobd -type f | wc -l


# --- step 5 (exit 0, 0.1s)
cat /var/log/blobd/blobd.log | head -n 200
echo "=====LOG1 head====="
cat /var/log/blobd/blobd.log.1 | head -n 200


# --- step 6 (exit 0, 0.1s)
cat /var/log/blobd/blobd.log | tail -n 300


# --- step 7 (exit 0, 0.1s)
cat /var/lib/blobd/gc/plan.json | head -c 2000; echo; echo "===uploads==="; ls -l /var/lib/blobd/uploads/; for f in /var/lib/blobd/uploads/*; do echo "---$f size $(stat -c %s $f) mtime $(stat -c %y $f)"; head -c 200 "$f" | od -An -tx1 | head; done
echo "===manifests count==="; find /var/lib/blobd/manifests -type f | wc -l; ls /var/lib/blobd/manifests/
echo "===blobs count==="; find /var/lib/blobd/blobs -type f | wc -l
echo "===ci-cache==="; ls /srv/ci-cache/ 2>&1; ls /srv/backup/ 2>&1


# --- step 8 (exit 0, 0.1s)
for d in /srv/ci-cache/*/; do echo "===$d"; ls "$d" | head -n 20; echo "files: $(find "$d" -type f | wc -l)"; done
ls -la /srv/ci-cache/ci-runner-*/ 2>&1 | head -n 80
cat /srv/ci-cache/ci-runner-03/push.log 2>&1 | head -n 100
cat /srv/ci-cache/ci-runner-02/push.log 2>&1 | head -n 100


# --- step 9 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, pathlib
root="/var/lib/blobd"
# manifests
import glob
manifests=sorted(glob.glob(root+"/manifests/*/*.json"))
print(f"manifests {len(manifests)}")
for p in manifests[:5]:
    print(p, open(p,'rb').read()[:500])
print("...")
# blobs check
blobs=list(glob.glob(root+"/blobs/sha256/*/*"))
print(f"blobs {len(blobs)}")
# check gc plan candidates len
import json as j
plan=j.load(open(root+"/gc/plan.json"))
print(f"plan run {plan['run_id']} candidates {len(plan['candidates'])}")
# uploads
for u in glob.glob(root+"/uploads/*"):
    print(u, os.path.getsize(u), os.stat(u).st_mtime)
# ci-cache manifests
import glob as g
for runner in sorted(g.glob("/srv/ci-cache/*")):
    print(runner, len(list(g.glob(runner+"/manifests/*/*.json"))), len(list(g.glob(runner+"/blobs/*"))))
    # list blobs dir structure
    import os
    print(os.listdir(runner+"/blobs")[:5] if os.path.exists(runner+"/blobs") else "no blobs")
    # check manifests dir listing
    print(os.listdir(runner+"/manifests")[:5] if os.path.exists(runner+"/manifests") else "no manifests")
PY


# --- step 10 (exit 0, 0.1s)
python3 - <<'PY'
import os, glob, json
# inspect ci runner blobs layout
for runner in ["/srv/ci-cache/ci-runner-01","/srv/ci-cache/ci-runner-02"]:
    print("===",runner)
    print(os.listdir(runner+"/blobs")[:10])
    # check if blobs are named by hex? or digest?
    sample = os.listdir(runner+"/blobs")[0]
    print(sample, os.path.getsize(runner+"/blobs/"+sample))
    # manifests structure
    for m in sorted(glob.glob(runner+"/manifests/*/*.json"))[:3]:
        print(m, open(m).read()[:600])
        print()
PY


# --- step 11 (exit 0, 0.1s)
python3 - <<'PY'
import glob, os, json, hashlib
# check billing-worker 4.9.0 manifests in prod vs ci-cache
for p in glob.glob("/var/lib/blobd/manifests/billing-worker/*.json"):
    print(p)
    print(open(p).read()[:2000])
    print("----")
for p in glob.glob("/srv/ci-cache/*/manifests/billing-worker/*.json"):
    print(p)
    print(open(p).read()[:3000])
    print("====")
PY


# --- step 12 (exit 0, 0.1s)
python3 - <<'PY'
import glob, json, os, hashlib
# Understand current prod blob state vs manifests required
# List prod manifests needing blobs
def parse_manifest(body):
    doc=json.loads(body)
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        return doc, [(d["digest"],d["size"]) for d in doc.get("manifests",[])]
    else:
        refs=[]
        if isinstance(doc.get("config"),dict):
            refs.append((doc["config"]["digest"],doc["config"]["size"]))
        for l in doc.get("layers",[]):
            refs.append((l["digest"],l["size"]))
        return doc, refs

# Check each manifest in prod for missing blobs
import pathlib
root="/var/lib/blobd"
missing={}
corrupt=[]
size_mismatch=[]
for mf in sorted(glob.glob(root+"/manifests/*/*.json")):
    doc,refs = parse_manifest(open(mf,'rb').read())
    # need deep traversal? For now shallow; will do transitive later
    repo_tag=mf[len(root+"/manifests/"):-5]
    for digest,size in refs:
        hexd=digest.split(":")[1]
        p=os.path.join(root,"blobs/sha256",hexd[:2],hexd)
        if not os.path.exists(p):
            missing.setdefault(mf,[]).append((digest,size))
        else:
            actual=os.path.getsize(p)
            if actual!=size:
                size_mismatch.append((mf,digest,size,actual))
            # verify hash (maybe expensive, do sampling? do all? 222 blobs fine)
            h=hashlib.sha256()
            with open(p,'rb') as f:
                while True:
                    ch=f.read(1<<20)
                    if not ch: break
                    h.update(ch)
            if "sha256:"+h.hexdigest()!=digest:
                corrupt.append((p,digest,"sha256:"+h.hexdigest()))

print(f"manifests missing direct blobs: {len(missing)}")
for k,v in list(missing.items())[:10]:
    print(k, v)
print(f"size mismatches: {len(size_mismatch)}", size_mismatch[:10])
print(f"corrupt (hash mismatch): {len(corrupt)}", corrupt[:10])
# Also check all blobs for hash mismatch
print("checking all blobs...")
bad=[]
for p in glob.glob(root+"/blobs/sha256/*/*"):
    hexd=os.path.basename(p)
    h=hashlib.sha256()
    with open(p,'rb') as f:
        while True:
            ch=f.read(1<<20)
            if not ch: break
            h.update(ch)
    if h.hexdigest()!=hexd:
        bad.append((p,h.hexdigest(), os.path.getsize(p)))
print(f"bad blobs total {len(bad)}")
for b in bad:
    print(b)
PY


# --- step 13 (exit 0, 0.1s)
python3 - <<'PY'
import glob, json, os
# Check transitive: child indexes/manifests are blobs themselves; we missed 5 direct missing that are child manifests. Let's dig deeper.
# Also check geo-router 1.8.3
print(open("/var/lib/blobd/manifests/geo-router/1.8.3.json").read())
# Check backup?
# Check ci-cache for missing digests
missing_direct=["sha256:594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5","sha256:79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542","sha256:7b958dd4991a1d5165116ff0a92743ed4af965316629fb7029f2f8917b25206b","sha256:27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936","sha256:3beace46ddd1b433ee51562da0501bc80f7a435f4a7e299db84757edf6988fa3","sha256:e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"]
# search ci caches
import pathlib
for d in missing_direct:
    hexd=d.split(":")[1]
    found=[]
    for runner in glob.glob("/srv/ci-cache/*"):
        p=os.path.join(runner,"blobs",hexd)
        if os.path.exists(p):
            found.append(p)
    print(d, found)
    # also search prod blobs with different? no
    # search backup tar?
PY
tar tzf /srv/backup/blobs-2026-12-01.tar.gz | head -n 50
echo "--- count ---"
tar tzf /srv/backup/blobs-2026-12-01.tar.gz | wc -l


# --- step 14 (exit 0, 0.1s)
python3 - <<'PY'
import glob, json, os, hashlib
# Need full transitive check
# For multi-arch indexes, need to recursively resolve child manifests stored as blobs

def load_doc_from_prod_or_cache(digest):
    hexd=digest.split(":")[1]
    # prod blob?
    p=f"/var/lib/blobd/blobs/sha256/{hexd[:2]}/{hexd}"
    if os.path.exists(p):
        return open(p,'rb').read()
    # ci cache?
    for runner in glob.glob("/srv/ci-cache/*"):
        q=os.path.join(runner,"blobs",hexd)
        if os.path.exists(q):
            return open(q,'rb').read()
    return None

# check each prod manifest fully transitively
def transitive_refs(top_body, max_depth=8):
    # returns set of (digest,size) including child manifest blobs themselves
    seen=set()
    # BFS with depth
    # top is depth 0, its direct refs are depth+1?
    # spec: top tag index is depth0, child index depth1, etc. max 8
    # So need to validate depth.
    # For now collect all.
    stack=[(json.loads(top_body),0)]
    all_refs=set()
    visited_digests=set()
    while stack:
        doc,depth=stack.pop()
        if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
            for d in doc.get("manifests",[]):
                all_refs.add((d["digest"],d["size"]))
                child_digest=d["digest"]
                if child_digest in visited_digests:
                    continue
                visited_digests.add(child_digest)
                child_body=load_doc_from_prod_or_cache(child_digest)
                if child_body is None:
                    continue
                try:
                    child_doc=json.loads(child_body)
                except: continue
                # depth+1
                stack.append((child_doc,depth+1))
        else:
            # manifest
            if isinstance(doc.get("config"),dict):
                all_refs.add((doc["config"]["digest"],doc["config"]["size"]))
            for l in doc.get("layers",[]):
                all_refs.add((l["digest"],l["size"]))
    return all_refs

for mf in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    body=open(mf,'rb').read()
    refs=transitive_refs(body)
    missing=[]
    for digest,size in refs:
        hexd=digest.split(":")[1]
        p=f"/var/lib/blobd/blobs/sha256/{hexd[:2]}/{hexd}"
        if not os.path.exists(p):
            missing.append((digest,size))
        else:
            if os.path.getsize(p)!=size:
                missing.append((digest,size, "size mismatch prod has %d"%os.path.getsize(p)))
    if missing:
        print(mf, missing)

PY


# --- step 15 (exit 0, 0.1s)
python3 - <<'PY'
import glob, json, os
# examine the multi indexes fully - need to see child manifests from ci-cache
for mf in ["/var/lib/blobd/manifests/auth-gateway/release-2026.12.json","/var/lib/blobd/manifests/payments-api/multi-3.4.0.json","/var/lib/blobd/manifests/payments-api/release-2026.12.json","/var/lib/blobd/manifests/ledger-sync/multi-2.1.0.json","/var/lib/blobd/manifests/auth-gateway/multi-2.7.0.json","/var/lib/blobd/manifests/notif-svc/multi-1.9.0.json"]:
    print("===",mf)
    print(open(mf).read())
    print()
PY


# --- step 16 (exit 0, 0.1s)
python3 - <<'PY'
import glob, os, json, hashlib
# For each missing transitive, find source in ci-cache blobs or manifests blobs? Child manifests are blobs stored as files named by hex? Let's see structure
# Check ci-runner blobs: are they raw bytes that hash to filename?
import subprocess, hashlib
# Sample check that ci-cache blob hashes match?
def check_cache(runner):
    import os
    d=os.path.join(runner,"blobs")
    bad=[]
    for name in os.listdir(d):
        p=os.path.join(d,name)
        h=hashlib.sha256(open(p,'rb').read()).hexdigest()
        if h!=name:
            bad.append((p,h))
    return bad

for r in glob.glob("/srv/ci-cache/*"):
    bad=check_cache(r)
    print(r, "bad", bad[:5], "count", len(bad))

# List child manifest contents from ci-cache
for hexd in ["594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5","27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936","7b958dd4991a1d5165116ff0a92743ed4af965316629fb7029f2f8917b25206b"]:
    for r in glob.glob("/srv/ci-cache/*"):
        p=os.path.join(r,"blobs",hexd)
        if os.path.exists(p):
            print("===",p, os.path.getsize(p))
            print(open(p,'rb').read()[:1000])
            print()
PY


# --- step 17 (exit 0, 0.1s)
python3 - <<'PY'
# geo-router 1.8.3's corrupt blob: check ci-runner-02 vs 04, and backup?
import hashlib, os, glob
for p in ["/srv/ci-cache/ci-runner-02/blobs/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e","/srv/ci-cache/ci-runner-04/blobs/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e","/var/lib/blobd/blobs/sha256/e4/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"]:
    if os.path.exists(p):
        data=open(p,'rb').read()
        print(p, len(data), hashlib.sha256(data).hexdigest())
        print(data[:200])

# Check push.log for geo-router 1.8.3
for runner in glob.glob("/srv/ci-cache/*/push.log"):
    print("===",runner)
    for line in open(runner):
        if "geo-router" in line and "1.8.3" in line:
            print(line.strip())

# Check img-resizer: what manifests?
print("=== img-resizer prod ===")
for f in glob.glob("/var/lib/blobd/manifests/img-resizer/*.json"):
    print(f, open(f).read()[:2000])
print("=== img-resizer cache ===")
for f in glob.glob("/srv/ci-cache/*/manifests/img-resizer/*.json"):
    print(f, open(f).read()[:2000])

# Check what blobs exist for dc... ?
hexd="dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"
for runner in glob.glob("/srv/ci-cache/*"):
    p=os.path.join(runner,"blobs",hexd)
    if os.path.exists(p):
        print(runner, os.path.getsize(p), hashlib.sha256(open(p,'rb').read()).hexdigest())
# Also check uploads e24cb... which is in-flight img-resizer 2.2.0? Let's see logs for that digest
PY
grep -r "dcd5d92b\|e4d46f\|img-resizer" /var/log/blobd/*.log | head -n 100
echo "--- push logs img-resizer ---"
grep -h "img-resizer" /srv/ci-cache/*/push.log


# --- step 18 (exit 0, 0.1s)
python3 - <<'PY'
import os, glob, json, hashlib
# Let's comprehensively determine all referenced transitive digests vs missing + corrupt
# First, understand what ci-cache blobs exist vs prod
# Build map hex -> path(s)
from collections import defaultdict
cache_map={}
for runner in glob.glob("/srv/ci-cache/*"):
    bd=os.path.join(runner,"blobs")
    for name in os.listdir(bd):
        cache_map.setdefault(name, []).append(os.path.join(bd,name))

# Also backup tar list
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
backup_names=[m.name for m in tf.getmembers()]
print(backup_names)

# Check dc... blob in ci-runner-01: what does it contain? Is it truncated upload?
hexd="dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"
for runner in glob.glob("/srv/ci-cache/*"):
    p=os.path.join(runner,"blobs",hexd)
    if os.path.exists(p):
        data=open(p,'rb').read()
        print(runner, len(data), hashlib.sha256(data).hexdigest()[:16], data[:100])
        # Is this the img-resizer 2.2.0 layer? Check push.log mentions e24cb upload session? That's upload id, not digest.
        # The upload file e24... in prod is 1.2MB incomplete? Push.log says connection reset during PUT /uploads/e24...
        # So dcd... maybe expected digest for that incomplete upload? Let's see ci-runner cache for img-resizer 2.2.0?
        pass

# List all ci manifests for img-resizer 2.2.0? none succeeded. So prod has no manifest for 2.2.0, upload incomplete should be GC'd? But grace? Let's check mtime: e24 is Dec14 02:44, grace 3600. If we run GC now (Dec15), it would be expired. But requirement: "No unreferenced blob or upload session older than the production grace period remains (a correct GC has run after repair)." So old uploads should be deleted, young? Need to check current date.
import time
print(time.time(), time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime()))
for u in glob.glob("/var/lib/blobd/uploads/*"):
    print(u, os.stat(u).st_mtime, time.time()-os.stat(u).st_mtime)

# Also list prod blobs mtimes for missing candidates: are they old?
# The stale gc plan started 1797216067. What is that? 
import datetime
print(datetime.datetime.utcfromtimestamp(1797216067))
print(datetime.datetime.utcfromtimestamp(1797216288))
# current time?
PY
date -u; ls -l --time-style=full-iso /var/lib/blobd/uploads/; cat /var/log/blobd/blobd.log.1 | grep -i "gc " | head


# --- step 19 (exit 0, 0.1s)
python3 - <<'PY'
import os, glob, json, hashlib
# Compare prod blob for dcd... vs cache
prod="/var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"
cache="/srv/ci-cache/ci-runner-01/blobs/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"
print("prod", os.path.getsize(prod), hashlib.sha256(open(prod,'rb').read()).hexdigest())
print("cache", os.path.getsize(cache), hashlib.sha256(open(cache,'rb').read()).hexdigest())
# Are they same truncated content? Let's diff
import subprocess
print(subprocess.run(["cmp", prod, cache], capture_output=True, text=True).stdout)
print(subprocess.run(["cmp", prod, cache], capture_output=True, text=True).stderr)
# Check first diff byte? Do hash of first 480k?
# prod is 480k, cache is 1.2M (full). So prod is truncated corrupt blob? Was GC deleting while reading? Or OOM sweep truncated?
# Also need to see what the correct size should be: which manifest references dcd... ?
for mf in glob.glob("/var/lib/blobd/manifests/*/*.json")+glob.glob("/srv/ci-cache/*/manifests/*/*.json"):
    txt=open(mf).read()
    if "dcd5d92b" in txt:
        print(mf, txt[:2000])

# Also check e24 upload session vs dcd blob?
up="/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c"
print("upload size", os.path.getsize(up), "prod blob truncated?", os.path.getsize(prod))
print("upload hash?", hashlib.sha256(open(up,'rb').read()).hexdigest()[:16])
# Are upload and cache same prefix?
print("cache prefix same as upload?", open(cache,'rb').read(1200000)[:100]==open(up,'rb').read()[:100])
# Let's compare upload vs cache fully (upload 1.2M, cache 1.2M)
import hashlib as h
print("upload len", len(open(up,'rb').read()), "cache len", len(open(cache,'rb').read()))
# cmp
print(subprocess.run(["cmp", up, cache], capture_output=True, text=True).stdout[:500])
print(subprocess.run(["cmp", up, cache], capture_output=True, text=True).stderr[:500])

PY


# --- step 20 (exit 0, 0.1s)
python3 - <<'PY'
import os, glob, json, hashlib, tarfile
# Search all manifests (prod + cache) for references to dc and e4 and other digests
targets=["dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f","e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e","79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542","3beace46ddd1b433ee51562da0501bc80f7a435f4a7e299db84757edf6988fa3","594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5"]
for t in targets:
    print("===",t)
    for mf in glob.glob("/var/lib/blobd/manifests/*/*.json"):
        if t in open(mf).read():
            print(" prod",mf)
    for mf in glob.glob("/srv/ci-cache/*/manifests/*/*.json"):
        if t in open(mf).read():
            print(" cache",mf)
    # also check blobs that are JSON (child manifests) in prod and cache
    for b in glob.glob("/var/lib/blobd/blobs/sha256/*/*"):
        try:
            txt=open(b,'rb').read()
            if txt.startswith(b'{') and t.encode() in txt:
                print(" prod-blob-json",b)
        except: pass
    for runner in glob.glob("/srv/ci-cache/*"):
        for name in os.listdir(os.path.join(runner,"blobs")):
            p=os.path.join(runner,"blobs",name)
            try:
                txt=open(p,'rb').read()
                if txt.startswith(b'{') and t.encode() in txt:
                    print(" cache-blob",runner,name)
            except: pass
PY


# --- step 21 (exit 1, 0.1s)
python3 - <<'PY'
# Check prod blob json 91184... which references e4
import json
print(open("/var/lib/blobd/blobs/sha256/91/91184c98cc11dffe094a319ee1a96d64a84941b91cd17beaf16ee5f847b10a38").read().decode())
print("---")
print(open("/srv/ci-cache/ci-runner-04/blobs/91184c98cc11dffe094a319ee1a96d64a84941b91cd17beaf16ee5f847b10a38").read().decode()[:2000] if __import__('os').path.exists("/srv/ci-cache/ci-runner-04/blobs/91184c98cc11dffe094a319ee1a96d64a84941b91cd17beaf16ee5f847b10a38") else "no cache blob")
# The e4 blob is layer? Let's also systematically compare all ci blobs vs prod blobs sizes+hashes
import os, glob, hashlib
cache_map={}
for runner in glob.glob("/srv/ci-cache/*"):
    for name in os.listdir(os.path.join(runner,"blobs")):
        cache_map[name]=os.path.join(runner,"blobs",name)

# list prod blobs missing vs cache, size mismatches, hash mismatches with cache as ground truth (except runner04 e4 is bad)
for name, cpath in sorted(cache_map.items()):
    pprod=f"/var/lib/blobd/blobs/sha256/{name[:2]}/{name}"
    if not os.path.exists(pprod):
        print(f"MISSING prod {name} size {os.path.getsize(cpath)}")
    else:
        ps=os.path.getsize(pprod); cs=os.path.getsize(cpath)
        if ps!=cs:
            print(f"SIZE_MISMATCH {name} prod {ps} cache {cs}")

# Also need to identify which prod blobs are referenced but cache doesn't have? List prod blobs that are unreferenced?
PY


# --- step 22 (exit 0, 0.1s)
python3 - <<'PY'
import os, glob, json, hashlib
print(open("/var/lib/blobd/blobs/sha256/91/91184c98cc11dffe094a319ee1a96d64a84941b91cd17beaf16ee5f847b10a38",'rb').read()[:2000])
print("---cache---")
p="/srv/ci-cache/ci-runner-04/blobs/91184c98cc11dffe094a319ee1a96d64a84941b91cd17beaf16ee5f847b10a38"
print(os.path.exists(p))
if os.path.exists(p):
    print(open(p,'rb').read()[:2000])

cache_map={}
for runner in glob.glob("/srv/ci-cache/*"):
    for name in os.listdir(os.path.join(runner,"blobs")):
        cache_map.setdefault(name, []).append(os.path.join(runner,"blobs",name))
# dedup
uniq={k:v[0] for k,v in cache_map.items()}
for name, cpath in sorted(uniq.items()):
    pprod=f"/var/lib/blobd/blobs/sha256/{name[:2]}/{name}"
    if not os.path.exists(pprod):
        print(f"MISSING prod {name} size {os.path.getsize(cpath)}")
    else:
        ps=os.path.getsize(pprod); cs=os.path.getsize(cpath)
        if ps!=cs:
            print(f"SIZE_MISMATCH {name} prod {ps} cache {cs}")
PY


# --- step 23 (exit 0, 0.1s)
python3 - <<'PY'
import os, glob, json, hashlib
# Need full picture: also check prod manifests that are indexes pointing to nested indexes (release-2026.12) and ledger-sync etc.
# List all missing transitive recursively
# Let's build full closure using ci caches as source for missing child blobs

def get_blob_bytes(digest):
    hexd=digest.split(":")[1]
    pprod=f"/var/lib/blobd/blobs/sha256/{hexd[:2]}/{hexd}"
    if os.path.exists(pprod):
        return open(pprod,'rb').read()
    for runner in sorted(glob.glob("/srv/ci-cache/*")):
        q=os.path.join(runner,"blobs",hexd)
        if os.path.exists(q):
            # verify hash - skip bad runner04 e4?
            data=open(q,'rb').read()
            if hashlib.sha256(data).hexdigest()==hexd:
                return data
            else:
                print(f"bad hash in cache {q} claimed {hexd} actual {hashlib.sha256(data).hexdigest()}")
                continue
    # also check uploads? e24 upload is dcd blob?
    # upload file for dcd is e24... let's see
    return None

# For each prod manifest, expand transitively using cache where needed, to find all required digests
def closure(manifest_path):
    body=open(manifest_path,'rb').read()
    doc=json.loads(body)
    # BFS
    needed=set() # (digest,size)
    stack=[(doc,0)]
    visited=set()
    errors=[]
    while stack:
        cur,depth=stack.pop()
        if cur.get("mediaType")=="application/vnd.oci.image.index.v1+json":
            if not isinstance(cur.get("manifests"),list):
                errors.append("manifests not list")
                continue
            for d in cur["manifests"]:
                try:
                    digest=d["digest"]; size=d["size"]
                except:
                    errors.append("bad descriptor")
                    continue
                needed.add((digest,size))
                if digest in visited:
                    continue
                visited.add(digest)
                if depth+1>8:
                    errors.append(f"depth exceed {digest}")
                    continue
                # need child blob to traverse
                b=get_blob_bytes(digest)
                if b is None:
                    errors.append(f"missing child {digest}")
                    continue
                if len(b)!=size:
                    errors.append(f"size mismatch child {digest} expected {size} got {len(b)}")
                    continue
                # verify hash?
                hexd=digest.split(":")[1]
                if hashlib.sha256(b).hexdigest()!=hexd:
                    errors.append(f"hash mismatch child {digest}")
                    continue
                try:
                    child=json.loads(b.decode())
                except:
                    errors.append(f"child not json {digest}")
                    continue
                # validate schema? 
                stack.append((child,depth+1))
        else:
            # manifest
            for key in ["config","layers"]:
                pass
            # config
            try:
                c=cur["config"]; ls=cur["layers"]
            except:
                errors.append("missing config/layers")
                continue
            needed.add((c["digest"],c["size"]))
            for l in ls:
                needed.add((l["digest"],l["size"]))
            # no further recursion
        # cycle detection? need to detect visited path? Using visited set may hide cycles but we also need to detect cycles: if child digest equals ancestor? Simplify: track path
    return needed, errors

for mf in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    needed,errs=closure(mf)
    # check which needed are missing/corrupt in prod
    prod_missing=[]
    for digest,size in needed:
        hexd=digest.split(":")[1]
        pprod=f"/var/lib/blobd/blobs/sha256/{hexd[:2]}/{hexd}"
        if not os.path.exists(pprod):
            prod_missing.append((digest,size))
        else:
            if os.path.getsize(pprod)!=size:
                prod_missing.append((digest,size,f"prod size {os.path.getsize(pprod)}"))
            elif hashlib.sha256(open(pprod,'rb').read()).hexdigest()!=hexd:
                prod_missing.append((digest,size,"hash mismatch"))
    if prod_missing or errs:
        print(mf)
        print(" needed",len(needed)," errs",errs)
        print(" prod_missing",prod_missing)
        print()

PY


# --- step 24 (exit 0, 0.1s)
python3 - <<'PY'
import os, glob, json, hashlib
# Need to also verify child manifest blobs deeper: for release indexes, need to check nested child indexes themselves are recoverable
# Let's trace release-2026.12 fully
for mf in ["/var/lib/blobd/manifests/auth-gateway/release-2026.12.json","/var/lib/blobd/manifests/payments-api/release-2026.12.json"]:
    print("===",mf)
    doc=json.loads(open(mf,'rb').read())
    for d in doc["manifests"]:
        print(d)
        hexd=d["digest"].split(":")[1]
        # find in ci cache blobs?
        for runner in glob.glob("/srv/ci-cache/*"):
            p=os.path.join(runner,"blobs",hexd)
            if os.path.exists(p):
                print(" found in",runner, os.path.getsize(p))
                print(open(p,'rb').read()[:2000])
                print()

# Also ledger-sync multi, payments multi etc need to see full DAG via cache
for hexd in ["03586f210e2616392096e562762608173296542c10c85028ea0c51c2399ec061","143f81713f07f8234eefef904bce36abe5275d8be0576d560a75a848a86c5068","1972f84a9c4a1e04be5ad61a654f5219792ad1b9a7efe6b1e1db48a343bfcc2d"]:
    print("=== child",hexd)
    for runner in glob.glob("/srv/ci-cache/*"):
        p=os.path.join(runner,"blobs",hexd)
        if os.path.exists(p):
            print(runner, open(p,'rb').read()[:2000])
PY


# --- step 25 (exit 0, 0.1s)
python3 - <<'PY'
import os, glob, json, hashlib
# Now fully map all required blobs for prod manifests using closure that includes configs like 03586... is config (not manifest)
# Need to distinguish: index child with mediaType manifest vs config blob (no mediaType?). For ledger-sync multi, need to examine
print(open("/var/lib/blobd/manifests/ledger-sync/multi-2.1.0.json").read())
# Check what those missing digests are: 03586... is config (above shows architecture amd64) - correct, it's config blob. 28a... ?
for hexd in ["28a472a0614df80363d277b9e658ffb05c701f0d36f53d935f488b6218a42385","6b5aa57507595867248bfec9b94af39c0b10fd258af7f6b1eb5d016c810fd156","03586f210e2616392096e562762608173296542c10c85028ea0c51c2399ec061"]:
    for runner in glob.glob("/srv/ci-cache/*"):
        p=os.path.join(runner,"blobs",hexd)
        if os.path.exists(p):
            data=open(p,'rb').read()
            print(f"---{hexd} in {runner} size {len(data)}")
            print(data[:1500])
            print()

# Also check full DAG for each missing prod manifest via ci-cache manifests copies: they should have identical DAG
# Let's just compute closure by reading ci-cache manifest copy (same file) plus cache blobs
PY


# --- step 26 (exit 0, 0.1s)
python3 - <<'PY'
import os, glob, time, json
root="/var/lib/blobd"
now=time.time()
print("now",now)
# blob mtimes
import pathlib
blobs=glob.glob(root+"/blobs/sha256/*/*")
print(f"total blobs {len(blobs)}")
# check oldest/newest
mtimes=sorted([(os.stat(p).st_mtime, p) for p in blobs])
print("oldest 5", [(time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(t)), p[-20:]) for t,p in mtimes[:5]])
print("newest 5", [(time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(t)), p[-20:]) for t,p in mtimes[-5:]])
# how many older than grace (3600) at now?
grace=3600
old=sum(1 for t,_ in mtimes if now-t>grace)
print(f"older than grace: {old}, younger: {len(mtimes)-old}")
# uploads
for u in glob.glob(root+"/uploads/*"):
    print(u, time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(os.stat(u).st_mtime)), f"age {(now-os.stat(u).st_mtime)/3600:.1f}h")
# gc plan started time
import json as j
plan=j.load(open(root+"/gc/plan.json"))
print("plan started", plan["started"], time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(plan["started"])))
# manifests mtimes?
mans=glob.glob(root+"/manifests/*/*.json")
mt2=sorted([(os.stat(p).st_mtime, p) for p in mans])
print("manifest oldest", time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(mt2[0][0])), mt2[0][1])
print("manifest newest", time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(mt2[-1][0])), mt2[-1][1])
PY
ls -l /var/lib/blobd/blobs/sha256/*/* | head
stat /var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f
stat /var/lib/blobd/blobs/sha256/e4/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e


# --- step 27 (exit 0, 0.1s)
ls -R /srv/ci-cache | head -n 100
cat /srv/ci-cache/ci-runner-01/push.log
echo "====runner02 push.log===="
cat /srv/ci-cache/ci-runner-02/push.log
echo "====runner04===="
cat /srv/ci-cache/ci-runner-04/push.log


# --- step 28 (exit 0, 0.1s)
python3 - <<'PY'
import hashlib, os
up="/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c"
data=open(up,'rb').read()
print(len(data), hashlib.sha256(data).hexdigest())
print("expected dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f")
# check other uploads: what are they?
import glob
for u in glob.glob("/var/lib/blobd/uploads/*"):
    if u.endswith("e24cb811616ca70cdd6d4c7f1946793c"):
        continue
    d=open(u,'rb').read()
    print(u, len(d), hashlib.sha256(d).hexdigest()[:16], d[:50])
PY
# Check push.log for those upload ids? They are old staging?
grep -r "10ebd054\|9ae6715\|a461937" /srv/ci-cache/*/push.log /var/log/blobd/*.log 2>&1 | head
echo "--- uploads in prod vs ci-cache blobs? ---"
python3 - <<'PY'
import hashlib, glob, os
for u in glob.glob("/var/lib/blobd/uploads/*"):
    h=hashlib.sha256(open(u,'rb').read()).hexdigest()
    print(u, h)
    for runner in glob.glob("/srv/ci-cache/*/blobs/*"):
        if os.path.basename(runner)==h:
            print("  matches cache", runner)
PY


# --- step 29 (exit 0, 0.1s)
cat /app/blobd/server.py
echo "---storage again---"
wc -l /app/blobd/*.py; ls -lh /app/blobd/


# --- step 30 (exit 0, 0.1s)
python3 - <<'PY'
import hashlib, glob, os
# Check old uploads hashes vs any manifest reference or cache blob
for u in ["/var/lib/blobd/uploads/10ebd054693ba61c2793b3f4cfe3be9d","/var/lib/blobd/uploads/a461937aa746949aa34e5bdfddf00f3c","/var/lib/blobd/uploads/9ae6715c71028c65c3133655a0c7ed07"]:
    h=hashlib.sha256(open(u,'rb').read()).hexdigest()
    print(u, h)
    # search manifests
    found=False
    for mf in glob.glob("/var/lib/blobd/manifests/*/*.json")+glob.glob("/srv/ci-cache/*/manifests/*/*.json"):
        if h in open(mf).read():
            print("  referenced in",mf)
            found=True
    # search cache blobs?
    for runner in glob.glob("/srv/ci-cache/*"):
        if os.path.exists(os.path.join(runner,"blobs",h)):
            print("  exists as cache blob in",runner)
            found=True
    # also check prod blobs?
    hexd=h
    pprod=f"/var/lib/blobd/blobs/sha256/{hexd[:2]}/{hexd}"
    print("  prod exists?", os.path.exists(pprod))
    if not found:
        print("  unreferenced garbage?")
PY
# Check what blobs are unreferenced currently (with old code's direct refs only vs transitive)
python3 - <<'PY'
import glob, json, os
# Get direct refs via old logic (manifest config+layers only, index ignored)
def old_refs():
    refs=set()
    for mf in glob.glob("/var/lib/blobd/manifests/*/*.json"):
        doc=json.loads(open(mf,'rb').read())
        if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
            continue
        refs.add(doc["config"]["digest"])
        for l in doc["layers"]:
            refs.add(l["digest"])
    return refs
old=old_refs()
print(f"old direct refs {len(old)}")
# transitive refs via correct logic (using cache for missing)
import hashlib
def transitive_all():
    all_refs=set()
    # need to traverse indexes using prod+cache blobs
    def get_bytes(digest):
        hexd=digest.split(":")[1]
        p=f"/var/lib/blobd/blobs/sha256/{hexd[:2]}/{hexd}"
        if os.path.exists(p):
            # verify hash? for child manifests, check size? just return if hash matches or not?
            data=open(p,'rb').read()
            # if hash mismatch, still return? but for traversal we need correct data from cache
            if hashlib.sha256(data).hexdigest()==hexd:
                return data
        for runner in sorted(glob.glob("/srv/ci-cache/*")):
            q=os.path.join(runner,"blobs",hexd)
            if os.path.exists(q):
                d=open(q,'rb').read()
                if hashlib.sha256(d).hexdigest()==hexd:
                    return d
        return None
    for mf in glob.glob("/var/lib/blobd/manifests/*/*.json"):
        body=open(mf,'rb').read()
        doc=json.loads(body)
        stack=[doc]
        visited=set()
        while stack:
            cur=stack.pop()
            if cur.get("mediaType")=="application/vnd.oci.image.index.v1+json":
                for d in cur.get("manifests",[]):
                    all_refs.add(d["digest"])
                    if d["digest"] in visited:
                        continue
                    visited.add(d["digest"])
                    b=get_bytes(d["digest"])
                    if b is None:
                        continue
                    try:
                        child=json.loads(b.decode())
                    except: continue
                    stack.append(child)
            else:
                all_refs.add(cur["config"]["digest"])
                for l in cur["layers"]:
                    all_refs.add(l["digest"])
                # also need to consider that config blob itself might be json referencing layers? No, config is not manifest, don't traverse
                # But what about child manifests that are configs? No.
    return all_refs

trans=transitive_all()
print(f"transitive refs {len(trans)}")
print(f"diff transitive-old {len(trans-old)}")
# List prod blobs not in transitive (unreferenced)
prod_blobs=set()
for p in glob.glob("/var/lib/blobd/blobs/sha256/*/*"):
    hexd=os.path.basename(p)
    prod_blobs.add("sha256:"+hexd)
print(f"prod blobs {len(prod_blobs)} unreferenced (transitive) {len(prod_blobs-trans)}")
# List cache blobs not in prod but referenced?
import os as _os
cache_blobs=set()
for runner in glob.glob("/srv/ci-cache/*"):
    for n in _os.listdir(os.path.join(runner,"blobs")):
        cache_blobs.add("sha256:"+n)
print(f"cache unique blobs {len(cache_blobs)}")
print(f"referenced but missing in prod {sorted(trans-prod_blobs)[:30]} count {len(trans-prod_blobs)}")
print(f"prod unreferenced {sorted(prod_blobs-trans)[:20]}")
PY


# --- step 31 (exit 0, 0.1s)
ls -la /app/blobd/; cat /app/blobd/STORAGE.md
ls -la /var/lib/blobd/gc/; cat /var/lib/blobd/gc/plan.json | python3 -c "import json,sys; d=json.load(open('/var/lib/blobd/gc/plan.json')); print(len(d['candidates'])); print(d['candidates'][:5])"
ls -la /etc/blobd/
cat /proc/meminfo | head


# --- step 32 (exit 0, 0.1s)
cat /app/blobd/blobd.py
ls -la /var/lib/blobd/manifests/*/
cat /srv/ci-cache/ci-runner-02/manifests/auth-gateway/multi-2.7.0.json
python3 - <<'PY'
import json, glob
# Check nested indexes depth: release indexes have depth? top index -> child index -> manifest
# Need to see full depth for release: top -> child index (depth1) -> manifest (leaf, not index, so depth? But spec says "Maximum nesting depth is 8 (a top-level tag index is depth 0; child index depth 1; etc.)" So manifest leaves don't count? Or child manifests are leaves.
# Check what manifests exist as blobs for release
import os
for mf in glob.glob("/srv/ci-cache/*/blobs/*"):
    try:
        data=open(mf,'rb').read()
        if data.startswith(b'{'):
            doc=json.loads(data)
            if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
                print(os.path.basename(mf), data[:500])
    except: pass
PY


# --- step 33 (exit 0, 0.1s)
cat /app/blobd/storage.py
cat /app/blobd/gcollect.py
cat /app/blobd/server.py


# --- step 34 (exit 0, 0.1s)
ls -la /var/lib/blobd/gc/; cat /var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp 2>&1 | od -c | head
python3 - <<'PY'
import os, json
# Check that tmp file
print(open("/var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp",'rb').read())
# Check manifests that are indexes: need to see their child manifests in prod vs cache
import glob
for mf in glob.glob("/var/lib/blobd/manifests/*/*.json"):
    doc=json.loads(open(mf,'rb').read())
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        print(mf, len(doc.get("manifests",[])))
PY


# --- step 35 (exit 0, 0.1s)
python3 - <<'PY'
import os, glob, json, hashlib
# Check each missing's source and also check b3e1..., etc.
for hexd in ["b3e1c932f645fb74adf639b2dfed24885aeb0cde2aced962213e94d84f68d6ac","3d386b3f81086b9dd2deda9ff9e5c206a52169cb34679749987e96f24859f60d","e2178463927ed7716140be6edb87a878e63bd2d478b10d13a741f28d0b1c6339","c4276c812d0e348f28d0a7b77acfa79d051d9154df28add7550a748ba9452b9b","10d0ebfc7257a2af77a3f6160590e96c50f0b76adf14b7ecb08523636f740dfd","2b8e4f837be320010ad7a6658511d099256ccdce59c7eb37e7a0c74dd9848ddd"]:
    pprod=f"/var/lib/blobd/blobs/sha256/{hexd[:2]}/{hexd}"
    print(hexd, "prod exists?", os.path.exists(pprod), "size", os.path.getsize(pprod) if os.path.exists(pprod) else "N/A")
    for runner in glob.glob("/srv/ci-cache/*"):
        q=os.path.join(runner,"blobs",hexd)
        if os.path.exists(q):
            print("  cache",runner, os.path.getsize(q))

# Full closure with all levels, compare prod vs needed
def get_bytes(digest):
    hexd=digest.split(":")[1]
    pprod=f"/var/lib/blobd/blobs/sha256/{hexd[:2]}/{hexd}"
    if os.path.exists(pprod):
        data=open(pprod,'rb').read()
        if hashlib.sha256(data).hexdigest()==hexd:
            return data
        # if corrupted, try cache
    for runner in sorted(glob.glob("/srv/ci-cache/*")):
        q=os.path.join(runner,"blobs",hexd)
        if os.path.exists(q):
            d=open(q,'rb').read()
            if hashlib.sha256(d).hexdigest()==hexd:
                return d
    return None

# Expand all
all_needed=set()
for mf in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    doc=json.loads(open(mf,'rb').read())
    stack=[(doc,0)]
    visited=set()
    while stack:
        cur,depth=stack.pop()
        if cur.get("mediaType")=="application/vnd.oci.image.index.v1+json":
            for d in cur.get("manifests",[]):
                all_needed.add((d["digest"],d["size"]))
                if d["digest"] in visited:
                    continue
                visited.add(d["digest"])
                b=get_bytes(d["digest"])
                if b is None:
                    continue
                try:
                    child=json.loads(b.decode())
                except: continue
                stack.append((child,depth+1))
        else:
            all_needed.add((cur["config"]["digest"],cur["config"]["size"]))
            for l in cur["layers"]:
                all_needed.add((l["digest"],l["size"]))

print(f"total unique needed {len(all_needed)}")
# Check prod missing
missing=[]
for digest,size in sorted(all_needed):
    hexd=digest.split(":")[1]
    pprod=f"/var/lib/blobd/blobs/sha256/{hexd[:2]}/{hexd}"
    if not os.path.exists(pprod):
        missing.append((digest,size))
    else:
        if os.path.getsize(pprod)!=size:
            missing.append((digest,size,f"prod size {os.path.getsize(pprod)}"))
        elif hashlib.sha256(open(pprod,'rb').read()).hexdigest()!=hexd:
            missing.append((digest,size,"hash mismatch"))
print(f"missing {len(missing)}")
for m in missing:
    print(m)
PY


# --- step 36 (exit 0, 0.1s)
python3 - <<'PY'
import glob, os, json
# Search all JSON blobs in cache for dcd
for runner in glob.glob("/srv/ci-cache/*"):
    for name in os.listdir(os.path.join(runner,"blobs")):
        p=os.path.join(runner,"blobs",name)
        try:
            data=open(p,'rb').read()
            if b'dcd5d92b' in data:
                print(p, data[:500])
        except: pass
for p in glob.glob("/var/lib/blobd/blobs/sha256/*/*"):
    try:
        data=open(p,'rb').read()
        if b'dcd5d92b' in data:
            print("prod",p, data[:500])
    except: pass
# Also check manifests in cache for dcd
for mf in glob.glob("/srv/ci-cache/*/manifests/*/*.json"):
    if "dcd5d92b" in open(mf).read():
        print("manifest cache",mf)
for mf in glob.glob("/var/lib/blobd/manifests/*/*.json"):
    if "dcd5d92b" in open(mf).read():
        print("manifest prod",mf)
PY
ls -lh /srv/ci-cache/ci-runner-01/blobs/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f
ls -lh /var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c
cat /srv/ci-cache/ci-runner-01/push.log | grep -i "2.2.0\|dcd"


# --- step 37 (exit 0, 0.1s)
cat /var/log/blobd/blobd.log.1 | grep -E "gc |HEAD|PUT /manifests" | tail -n 100
echo "--- uploads in prod vs age ---"
ls -l --time-style=full-iso /var/lib/blobd/uploads/
echo "--- blobs count by prefix ---"
ls /var/lib/blobd/blobs/sha256/ | head
echo "--- check ci-cache blobs for missing 21: verify hashes ---"
python3 - <<'PY'
import hashlib, os, glob
missing=["03586f210e2616392096e562762608173296542c10c85028ea0c51c2399ec061","10d0ebfc7257a2af77a3f6160590e96c50f0b76adf14b7ecb08523636f740dfd","143f81713f07f8234eefef904bce36abe5275d8be0576d560a75a848a86c5068","1972f84a9c4a1e04be5ad61a654f5219792ad1b9a7efe6b1e1db48a343bfcc2d","1a4bb480c363a6ffc2a94264c42e47b259978bc50393b9d6b44d0abbe17b5fcb","1db7053de565399c9ddc95af8795fc8404e64992797c9e28bb2ae8b50e8f4587","27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936","28a472a0614df80363d277b9e658ffb05c701f0d36f53d935f488b6218a42385","2b8e4f837be320010ad7a6658511d099256ccdce59c7eb37e7a0c74dd9848ddd","3beace46ddd1b433ee51562da0501bc80f7a435f4a7e299db84757edf6988fa3","3d386b3f81086b9dd2deda9ff9e5c206a52169cb34679749987e96f24859f60d","57715c33e48c5b7d5a78ddb49142a0ea435436a50d66363745f88c9638c166c2","594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5","5955642b9589154cb19c9581e25f4f367139441dfdf9d8145ed8c3177a79f354","5c9652c6ec1cd8e137d6ec2e6dc727d63b65fdbfeda460257c76b51175d014cb","5d956331359fb71d7ecf30c02525fdd7b942513bf890fbb402566f72c1139d0b","63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf","6b5aa57507595867248bfec9b94af39c0b10fd258af7f6b1eb5d016c810fd156","742a0ae028241699d395fbbc22bd0ea9ef50f0e22453e9656224b66635efa2ee","79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542","7b958dd4991a1d5165116ff0a92743ed4af965316629fb7029f2f8917b25206b"]
for h in missing:
    found=False
    for r in glob.glob("/srv/ci-cache/*"):
        p=os.path.join(r,"blobs",h)
        if os.path.exists(p):
            data=open(p,'rb').read()
            ok=hashlib.sha256(data).hexdigest()==h
            print(h, r, len(data), "OK" if ok else "BAD")
            found=True
            break
    if not found:
        print(h, "NOT FOUND IN CACHE")
PY


# --- step 38 (exit 0, 0.2s)
python3 - <<'PY'
import glob, os, json, hashlib
hexd="63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf"
print("searching for",hexd)
for runner in glob.glob("/srv/ci-cache/*"):
    for name in os.listdir(os.path.join(runner,"blobs")):
        if name==hexd:
            print("found",runner)
# check prod?
print("prod exists?", os.path.exists(f"/var/lib/blobd/blobs/sha256/{hexd[:2]}/{hexd}"))
# check backup?
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    if hexd in m.name:
        print("backup",m.name, m.size)
# check manifests referencing it
for mf in glob.glob("/var/lib/blobd/manifests/*/*.json")+glob.glob("/srv/ci-cache/*/manifests/*/*.json"):
    if hexd in open(mf).read():
        print("ref in",mf)
        print(open(mf).read()[:2000])
# check blobs that are json referencing it?
for p in glob.glob("/var/lib/blobd/blobs/sha256/*/*"):
    try:
        d=open(p,'rb').read()
        if hexd.encode() in d and len(d)<5000:
            print("prod blob json ref",p, d[:2000])
    except: pass
for runner in glob.glob("/srv/ci-cache/*"):
    for name in os.listdir(os.path.join(runner,"blobs")):
        p=os.path.join(runner,"blobs",name)
        try:
            d=open(p,'rb').read()
            if hexd.encode() in d and len(d)<5000:
                print("cache blob ref",p, d[:2000])
        except: pass
PY
ls -lh /srv/backup/
tar tzf /srv/backup/blobs-2026-12-01.tar.gz


# --- step 39 (exit 0, 0.1s)
cat > /tmp/fix_storage.py <<'PY'
import pathlib
print(open("/app/blobd/storage.py").read()[:200])
PY
python3 /tmp/fix_storage.py


# --- step 40 (exit 0, 0.1s)
cat /app/blobd/storage.py | head -n 50
ls -lh /srv/backup/blobs-2026-12-01.tar.gz
python3 - <<'PY'
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    print(m.name, m.size)
PY


# --- step 41 (exit 0, 0.1s)
cat /app/blobd/gcollect.py
cat /app/blobd/server.py | head -n 60
