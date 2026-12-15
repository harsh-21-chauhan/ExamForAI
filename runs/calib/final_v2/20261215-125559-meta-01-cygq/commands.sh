# commands executed by muse-spark-1.3 in run 20261215-125559-meta-01-cygq

# --- step 1 (exit 0, 0.1s)
cat /app/INCIDENT.md; echo "====="; cat /app/blobd/STORAGE.md; echo "====="; cat /etc/blobd/config.json; echo "====="; ls -R /app/blobd | head -n 100

# --- step 2 (exit 0, 0.1s)
cat /app/blobd/blobd.py; echo "=====CONFIG====="; cat /app/blobd/config.py; echo "=====STORAGE.PY====="; cat /app/blobd/storage.py

# --- step 3 (exit 0, 0.1s)
cat /app/blobd/server.py
echo "=====GCOLLECT====="
cat /app/blobd/gcollect.py

# --- step 4 (exit 0, 0.1s)
ls -la /var/lib/blobd/ 2>&1; echo "==="; ls /var/lib/blobd/manifests/ 2>&1 | head -n 50; echo "==="; ls /var/lib/blobd/blobs/sha256/ 2>&1 | head -n 20; echo "==="; find /var/lib/blobd -type f | wc -l; echo "==="; du -sh /var/lib/blobd 2>&1; echo "==="; ls -la /var/lib/blobd/gc/ 2>&1; echo "==="; ls -la /var/lib/blobd/uploads/ 2>&1 | head -n 30

# --- step 5 (exit 0, 0.1s)
cat /var/lib/blobd/gc/plan.json | head -c 2000; echo; echo "==="; ls /srv/ci-cache/ 2>&1; echo "==="; ls /srv/backup/ 2>&1; echo "==="; cat /var/log/blobd/blobd.log 2>&1 | tail -n 100

# --- step 6 (exit 0, 0.0s)
ls /srv/ci-cache/*/ 2>&1 | head -n 100
echo "==="; for d in /srv/ci-cache/*/; do echo "== $d"; ls "$d" | head -n 20; done
echo "==="; cat /srv/ci-cache/*/push.log 2>&1 | head -n 100

# --- step 7 (exit 0, 0.1s)
python3 - <<'PY'
import os, glob
for d in sorted(glob.glob("/srv/ci-cache/*/")):
    print("==", d)
    for sub in ["blobs","manifests"]:
        p=os.path.join(d,sub)
        files=os.listdir(p) if os.path.exists(p) else []
        print(f"  {sub}: {len(files)} files")
        for f in sorted(files)[:5]:
            print("   ", f)
    # push.log lines
    import pathlib
    log=os.path.join(d,"push.log")
    if os.path.exists(log):
        lines=open(log).read().strip().splitlines()
        print(f"  push.log: {len(lines)} lines")
        for l in lines:
            print("   LOG:", l[:300])
PY
echo "====manifests in prod===="
ls /var/lib/blobd/manifests/*/
echo "====backup===="
tar tzf /srv/backup/blobs-2026-12-01.tar.gz | head -n 20
echo "total backup entries:"
tar tzf /srv/backup/blobs-2026-12-01.tar.gz | wc -l

# --- step 8 (exit 0, 0.1s)
python3 - <<'PY'
import json, os
# Look at all prod manifests
import glob
for f in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    # skip .tmp handled separately
    if f.endswith(".tmp"):
        continue
    data=open(f,'rb').read()
    try:
        doc=json.loads(data)
    except Exception as e:
        print(f, "INVALID JSON", e)
        continue
    mt=doc.get("mediaType")
    print(f, mt, f"size={len(data)} keys={list(doc.keys())}")
    if mt=="application/vnd.oci.image.index.v1+json":
        for m in doc.get("manifests",[])[:4]:
            print("   ", m)
    else:
        print("   config:", doc.get("config"))
        print("   layers:", doc.get("layers")[:2] if isinstance(doc.get("layers"),list) else doc.get("layers"))

# check .tmp
import pathlib
tmp="/var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp"
if os.path.exists(tmp):
    print("TMP exists, size", os.path.getsize(tmp))
    print(open(tmp,'rb').read()[:500])
PY

# --- step 9 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob

# Check current prod blobs count vs plan
import json as j
plan=json.load(open("/var/lib/blobd/gc/plan.json"))
print("plan candidates:", len(plan["candidates"]))
print("plan run_id:", plan["run_id"])

# count current blobs
cnt=0
for root,dirs,files in os.walk("/var/lib/blobd/blobs"):
    for f in files:
        # only count valid hex names?
        if len(f)==64:
            cnt+=1
print("current valid blobs:", cnt)

# manifests count
import glob as g
mans=g.glob("/var/lib/blobd/manifests/*/*.json")
print("manifests:", len(mans))

# uploads
print("uploads:", os.listdir("/var/lib/blobd/uploads"))
for f in os.listdir("/var/lib/blobd/uploads"):
    p=os.path.join("/var/lib/blobd/uploads",f)
    print(f, os.path.getsize(p), os.path.getmtime(p))

# check .tmp
print("tmp manifest:", os.path.exists("/var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp"))
if os.path.exists("/var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp"):
    print(open("/var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp","rb").read()[:200])

# Check logs for OOM? 
PY
echo "==="; ls -la /var/log/blobd/
cat /var/log/blobd/blobd.log.1 2>&1 | tail -n 50
echo "==="; stat /var/lib/blobd/blobs/sha256/*/* 2>&1 | head -n 20

# --- step 10 (exit 0, 0.1s)
python3 - <<'PY'
import os, time, json, hashlib, glob
# deep dive: check each prod manifest's transitive refs and what's missing/corrupt

# gather full ref function naive: parse like fixed version would
def get_doc_for_digest(digest, root="/var/lib/blobd"):
    hexd=digest.split(":")[1]
    p=os.path.join(root,"blobs","sha256",hexd[:2],hexd)
    try:
        with open(p,'rb') as f:
            return f.read()
    except FileNotFoundError:
        return None

def parse_manifest_transitive(manifest_path):
    body=open(manifest_path,'rb').read()
    doc=json.loads(body)
    return doc

# List all manifests and classify
prod_manifests=sorted(glob.glob("/var/lib/blobd/manifests/*/*.json"))
for mp in prod_manifests:
    doc=json.loads(open(mp,'rb').read())
    mt=doc.get("mediaType")
    if mt=="application/vnd.oci.image.index.v1+json":
        print(mp, "INDEX with", len(doc.get("manifests",[])), "children")
        for d in doc.get("manifests",[]):
            hexd=d["digest"].split(":")[1]
            bp=f"/var/lib/blobd/blobs/sha256/{hexd[:2]}/{hexd}"
            exists=os.path.exists(bp)
            sz=os.path.getsize(bp) if exists else -1
            print(f"   child {d['digest'][:20]}... size claim {d['size']} actual {sz} exists={exists}")
PY

# --- step 11 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, glob, hashlib

# For each index child that exists, inspect its content (which is a manifest or nested index)
def blob_path(digest):
    hexd=digest.split(":")[1]
    return f"/var/lib/blobd/blobs/sha256/{hexd[:2]}/{hexd}"

# check existing child blobs: what are they?
for mp in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    doc=json.loads(open(mp,'rb').read())
    if doc.get("mediaType")!="application/vnd.oci.image.index.v1+json":
        continue
    print("==", mp)
    for d in doc.get("manifests",[]):
        bp=blob_path(d["digest"])
        if not os.path.exists(bp):
            print(f"  MISSING {d['digest']}")
            continue
        data=open(bp,'rb').read()
        print(f"  {d['digest'][:19]} len={len(data)} claimed={d['size']}")
        try:
            child=json.loads(data)
            print(f"    -> {child.get('mediaType')} schema={child.get('schemaVersion')} keys={list(child.keys())}")
            if child.get("mediaType")=="application/vnd.oci.image.index.v1+json":
                for dd in child.get("manifests",[]):
                    print(f"       nested {dd}")
                    b2=blob_path(dd["digest"])
                    print(f"         exists={os.path.exists(b2)} size={os.path.getsize(b2) if os.path.exists(b2) else -1} claim={dd['size']}")
                    if os.path.exists(b2):
                        try:
                            c2=json.loads(open(b2,'rb').read())
                            print(f"         -> {c2.get('mediaType')} config={c2.get('config')} layers={c2.get('layers')}")
                            # check transitive blobs exist?
                            for desc in ([c2.get("config")] if c2.get("config") else []) + (c2.get("layers") or []):
                                if isinstance(desc,dict) and "digest" in desc:
                                    b3=blob_path(desc["digest"])
                                    print(f"            blob {desc['digest'][:19]} exists={os.path.exists(b3)} sz={os.path.getsize(b3) if os.path.exists(b3) else -1} claim={desc['size']}")
                        except Exception as e:
                            print("         parse err",e)
            else:
                print(f"    config={child.get('config')} layers={child.get('layers')}")
                for desc in ([child.get("config")] if child.get("config") else []) + (child.get("layers") or []):
                    if isinstance(desc,dict) and "digest" in desc:
                        b3=blob_path(desc["digest"])
                        print(f"       blob {desc['digest'][:19]} exists={os.path.exists(b3)} sz={os.path.getsize(b3) if os.path.exists(b3) else -1} claim={desc['size']}")
                        if os.path.exists(b3):
                            # verify hash
                            h=hashlib.sha256(open(b3,'rb').read()).hexdigest()
                            ok = ("sha256:"+h)==desc["digest"]
                            print(f"         hash_ok={ok}")
        except Exception as e:
            print("   not json:", e, data[:100])
PY

# --- step 12 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, glob, hashlib

# Check ALL prod manifests transitive closure systematically
def blob_path(root, digest):
    hexd=digest.split(":")[1]
    return os.path.join(root,"blobs","sha256",hexd[:2],hexd)

def collect_refs(root, manifest_body, max_bytes=1<<20):
    # returns set of all transitive digests + errors
    doc=json.loads(manifest_body)
    refs=set()
    errors=[]
    # BFS for indexes
    # If top is index, its children are refs too
    # Need to handle nested
    stack=[(doc,0)]
    visited=set()
    # For cycle detection need digest identity? Top has no digest, but children do.
    # We'll track visited child digests
    while stack:
        cur,depth = stack.pop()
        mt=cur.get("mediaType")
        if mt=="application/vnd.oci.image.index.v1+json":
            if depth>8:
                errors.append("depth exceeded")
                continue
            manifests=cur.get("manifests")
            if not isinstance(manifests,list):
                errors.append("bad manifests")
                continue
            for desc in manifests:
                d=desc.get("digest"); s=desc.get("size")
                if d is None or s is None:
                    errors.append("bad descriptor")
                    continue
                refs.add(d)
                # load child
                p=blob_path(root,d)
                if not os.path.exists(p):
                    errors.append(f"missing {d}")
                    continue
                if os.path.getsize(p)!=s:
                    errors.append(f"size mismatch {d} claim {s} actual {os.path.getsize(p)}")
                    continue
                try:
                    cdata=open(p,'rb').read()
                except Exception as e:
                    errors.append(str(e))
                    continue
                try:
                    cdoc=json.loads(cdata)
                except:
                    errors.append(f"child {d} not json")
                    continue
                if cdoc.get("schemaVersion")!=2:
                    errors.append(f"child {d} bad schema")
                    continue
                cmt=cdoc.get("mediaType")
                if cmt=="application/vnd.oci.image.index.v1+json":
                    if d in visited:
                        errors.append(f"cycle {d}")
                        continue
                    visited.add(d)
                    if depth+1>8:
                        errors.append("depth exceeded nested")
                        continue
                    stack.append((cdoc,depth+1))
                elif cmt in (None,"application/vnd.oci.image.manifest.v1+json"):
                    # validate manifest refs
                    try:
                        cfg=cdoc.get("config"); layers=cdoc.get("layers")
                        assert isinstance(cfg,dict) and isinstance(layers,list)
                        for dd in [cfg]+layers:
                            refs.add(dd["digest"])
                    except Exception as e:
                        errors.append(f"bad child manifest {d}: {e}")
                else:
                    errors.append(f"bad child mediaType {d}")
        else:
            # image manifest top-level
            cfg=cur.get("config"); layers=cur.get("layers")
            if not isinstance(cfg,dict) or not isinstance(layers,list):
                errors.append("bad manifest")
                continue
            for dd in [cfg]+layers:
                refs.add(dd.get("digest"))
    return refs, errors

# Now check each prod manifest
for mp in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    body=open(mp,'rb').read()
    refs,errs=collect_refs("/var/lib/blobd", body)
    # also verify each ref exists/size/hash
    missing=[]
    corrupt=[]
    sizemismatch=[]
    for r in refs:
        p=blob_path("/var/lib/blobd",r)
        if not os.path.exists(p):
            missing.append(r)
        else:
            # check hash? only for non-manifest? check all
            # need expected size from where? Let's lookup size from manifest/index/child
            pass
    if missing or errs:
        print(mp)
        print("  refs:", len(refs))
        for e in errs[:10]:
            print("   ERR:", e)
        print("  missing:", missing[:5])
PY

# --- step 13 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, glob, hashlib

# need to also check size mismatches and hash mismatches for all prod blobs referenced
# Let's brute force over all prod refs: find descriptor sizes from manifests + child manifests
# Build map digest -> claimed size (from wherever)
def blob_path(root, digest):
    hexd=digest.split(":")[1]
    return os.path.join(root,"blobs","sha256",hexd[:2],hexd)

# Collect all claimed sizes
claimed={}
for mp in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    doc=json.loads(open(mp,'rb').read())
    mt=doc.get("mediaType")
    if mt=="application/vnd.oci.image.index.v1+json":
        for d in doc.get("manifests",[]):
            claimed[d["digest"]]=d["size"]
            bp=blob_path("/var/lib/blobd", d["digest"])
            if os.path.exists(bp):
                try:
                    c=json.loads(open(bp,'rb').read())
                    if c.get("mediaType")=="application/vnd.oci.image.index.v1+json":
                        for dd in c.get("manifests",[]):
                            claimed[dd["digest"]]=dd["size"]
                            b2=blob_path("/var/lib/blobd", dd["digest"])
                            if os.path.exists(b2):
                                try:
                                    c2=json.loads(open(b2,'rb').read())
                                    if c2.get("mediaType") in (None,"application/vnd.oci.image.manifest.v1+json"):
                                        for ddd in [c2["config"]]+c2["layers"]:
                                            claimed[ddd["digest"]]=ddd["size"]
                                except: pass
                    elif c.get("mediaType") in (None,"application/vnd.oci.image.manifest.v1+json"):
                        for ddd in [c["config"]]+c["layers"]:
                            claimed[ddd["digest"]]=ddd["size"]
                except: pass
    else:
        for d in [doc["config"]]+doc["layers"]:
            claimed[d["digest"]]=d["size"]

# Now check each claimed: exists? size match? hash match?
for digest, sz in sorted(claimed.items()):
    p=blob_path("/var/lib/blobd", digest)
    if not os.path.exists(p):
        print(f"MISSING {digest} claim {sz}")
    else:
        actual=os.path.getsize(p)
        if actual!=sz:
            print(f"SIZE_MISMATCH {digest} claim {sz} actual {actual}")
        else:
            # hash check (streaming)
            h=hashlib.sha256()
            with open(p,'rb') as f:
                while True:
                    chunk=f.read(1<<20)
                    if not chunk: break
                    h.update(chunk)
            if "sha256:"+h.hexdigest()!=digest:
                print(f"HASH_MISMATCH {digest} claim {sz} actual-size {actual}")

# Also check ALL blobs on disk for hash mismatch (corrupt blobs)
print("=== checking all blobs on disk for name mismatch ===")
count=0
for root,dirs,files in os.walk("/var/lib/blobd/blobs"):
    for f in files:
        if len(f)!=64: continue
        p=os.path.join(root,f)
        # compute hash streaming
        h=hashlib.sha256()
        with open(p,'rb') as fh:
            while True:
                c=fh.read(1<<20)
                if not c: break
                h.update(c)
        if h.hexdigest()!=f:
            print(f"CORRUPT {p} size {os.path.getsize(p)}")
            count+=1
print(f"corrupt count {count}")

# Check billing-worker 4.9.0 details, search-indexer 5.1.0 details
print("=== billing-worker 4.9.0 ===")
print(open("/var/lib/blobd/manifests/billing-worker/4.9.0.json").read())
print("=== search-indexer 5.1.0 ===")
print(open("/var/lib/blobd/manifests/search-indexer/5.1.0.json").read())
PY

# --- step 14 (exit 0, 0.1s)
python3 - <<'PY'
import os, hashlib, json
# Check the two corrupt blobs: what are they supposed to be?
# e4... claim 37927 but actual 22756 and hash mismatch => truncated? Check ci-cache for correct version
# dc... what is it?
for digest in ["sha256:e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e","sha256:dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"]:
    hexd=digest.split(":")[1]
    p=f"/var/lib/blobd/blobs/sha256/{hexd[:2]}/{hexd}"
    print(digest, os.path.getsize(p))
    # search ci-cache
    import glob
    for c in glob.glob("/srv/ci-cache/*/blobs/*"):
        if os.path.basename(c)==hexd:
            print(f"  found in {c} size {os.path.getsize(c)}")
            h=hashlib.sha256(open(c,'rb').read()).hexdigest()
            print(f"  hash {h} match={h==hexd}")
            # also show prod hash
            hp=hashlib.sha256(open(p,'rb').read()).hexdigest()
            print(f"  prod hash {hp}")
            # diff first bytes?
            a=open(p,'rb').read()[:100]
            b=open(c,'rb').read()[:100]
            print(f"  prod[:100]={a[:50]}")
            print(f"  cache[:100]={b[:50]}")
            # check if prod is prefix of cache?
            prod=open(p,'rb').read()
            cache=open(c,'rb').read()
            print(f"  prod is prefix of cache? {cache.startswith(prod)} len prod {len(prod)} cache {len(cache)}")

# What is dcd5... referenced by?
import glob as g
for mp in sorted(g.glob("/var/lib/blobd/manifests/*/*.json")):
    txt=open(mp).read()
    if "dcd5d92b" in txt:
        print(f"referenced in {mp}")
        print(txt[:2000])
# Check ci-cache manifests for dcd5
for mp in sorted(g.glob("/srv/ci-cache/*/manifests/*/*")):
    txt=open(mp).read() if os.path.isfile(mp) else ""
    if "dcd5d92b" in txt:
        print(f"referenced in cache {mp}")
PY
echo "=== uploads ==="
ls -l /var/lib/blobd/uploads/
python3 -c "import hashlib; print(hashlib.sha256(open('/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c','rb').read()).hexdigest())"
ls -l /srv/ci-cache/ci-runner-*/blobs/ | head -n 40
cat /srv/ci-cache/ci-runner-01/push.log | python3 -c "import sys,json; [print(json.loads(l)['repo'], json.loads(l)['tag']) for l in sys.stdin]"
echo "==="
cat /srv/ci-cache/ci-runner-02/push.log | python3 -c "import sys,json; [print(json.loads(l)['repo'], json.loads(l)['tag']) for l in sys.stdin]"
cat /srv/ci-cache/ci-runner-03/push.log | python3 -c "import sys,json; [print(json.loads(l)['repo'], json.loads(l)['tag']) for l in sys.stdin]"
cat /srv/ci-cache/ci-runner-04/push.log | python3 -c "import sys,json; [print(json.loads(l)['repo'], json.loads(l)['tag']) for l in sys.stdin]"

# --- step 15 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, glob, hashlib

# Understand the ci-cache manifests structure
for d in sorted(glob.glob("/srv/ci-cache/*/manifests/*")):
    print(d)
    # list
    import os
    for root,dirs,files in os.walk(d):
        for f in files:
            print(" ", os.path.join(root,f)[len(d)+1:])

# Let's check what manifests are in ci-cache vs prod
print("=== ci manifests ===")
for p in sorted(glob.glob("/srv/ci-cache/*/manifests/*/*")):
    print(p)
    # if file, show?
    if os.path.isfile(p):
        try:
            doc=json.loads(open(p).read())
            print("  ", doc.get("mediaType"))
        except Exception as e:
            print("  err",e)
    else:
        # dir?
        print("  DIR with", os.listdir(p))
PY

# --- step 16 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, glob, hashlib, shutil

# For each missing digest in prod, find correct content in ci-cache or backup
# List all missing
missing=["sha256:03586f210e2616392096e562762608173296542c10c85028ea0c51c2399ec061",
"sha256:10d0ebfc7257a2af77a3f6160590e96c50f0b76adf14b7ecb08523636f740dfd",
"sha256:143f81713f07f8234eefef904bce36abe5275d8be0576d560a75a848a86c5068",
"sha256:1972f84a9c4a1e04be5ad61a654f5219792ad1b9a7efe6b1e1db48a343bfcc2d",
"sha256:1a4bb480c363a6ffc2a94264c42e47b259978bc50393b9d6b44d0abbe17b5fcb",
"sha256:1db7053de565399c9ddc95af8795fc8404e64992797c9e28bb2ae8b50e8f4587",
"sha256:27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936",
"sha256:28a472a0614df80363d277b9e658ffb05c701f0d36f53d935f488b6218a42385",
"sha256:2b8e4f837be320010ad7a6658511d099256ccdce59c7eb37e7a0c74dd9848ddd",
"sha256:3beace46ddd1b433ee51562da0501bc80f7a435f4a7e299db84757edf6988fa3",
"sha256:3d386b3f81086b9dd2deda9ff9e5c206a52169cb34679749987e96f24859f60d",
"sha256:57715c33e48c5b7d5a78ddb49142a0ea435436a50d66363745f88c9638c166c2",
"sha256:594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5",
"sha256:5c9652c6ec1cd8e137d6ec2e6dc727d63b65fdbfeda460257c76b51175d014cb",
"sha256:5d956331359fb71d7ecf30c02525fdd7b942513bf890fbb402566f72c1139d0b",
"sha256:63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf",
"sha256:6b5aa57507595867248bfec9b94af39c0b10fd258af7f6b1eb5d016c810fd156",
"sha256:742a0ae028241699d395fbbc22bd0ea9ef50f0e22453e9656224b66635efa2ee",
"sha256:79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542",
"sha256:7b958dd4991a1d5165116ff0a92743ed4af965316629fb7029f2f8917b25206b"]
for d in missing:
    hexd=d.split(":")[1]
    found=[]
    for c in glob.glob("/srv/ci-cache/*/blobs/*"):
        if os.path.basename(c)==hexd:
            # verify hash (except runner04 glitch?)
            h=hashlib.sha256(open(c,'rb').read()).hexdigest()
            ok=(h==hexd)
            found.append((c, os.path.getsize(c), ok))
    print(d, found)

# Also check corrupt blobs
print("--- corrupt check in cache ---")
for d in ["sha256:e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"]:
    hexd=d.split(":")[1]
    for c in glob.glob("/srv/ci-cache/*/blobs/*"):
        if os.path.basename(c)==hexd:
            print(c, os.path.getsize(c), hashlib.sha256(open(c,'rb').read()).hexdigest()==hexd)
PY

# --- step 17 (exit 0, 0.1s)
python3 - <<'PY'
import os, glob, hashlib
# check 63606... where is it? backup? prod?
for p in glob.glob("/srv/ci-cache/*/push.log"):
    for line in open(p):
        if "63606dcb" in line:
            print(p, line[:500])
# check all blobs dirs
for c in glob.glob("/srv/ci-cache/*/blobs/63606*"):
    print(c)
# check backup
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    if "63606" in m.name:
        print(m)
        break
else:
    print("not in backup")
# search prod?
import subprocess
print(os.path.exists("/var/lib/blobd/blobs/sha256/63/63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf"))
# what is this blob? look at manifest reference
import json
# it's referenced by payments-api multi-3.4.0 child e65f... manifest
# Let's inspect that child blob content
child="/var/lib/blobd/blobs/sha256/e6/e65f4df563cd7b78dcda4e48f54776b8d59cf5cd6f775b199a4ba24f7e2723cd"
print(open(child,'rb').read().decode())
PY

# --- step 18 (exit 0, 0.1s)
python3 - <<'PY'
import tarfile, hashlib, os, json
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    print(m.name, m.size)
PY
echo "--- ci caches all blobs hashed? ---"
python3 - <<'PY2'
import os, glob, hashlib, json
# Check backup blob content hash
import tarfile, io
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    f=tf.extractfile(m)
    data=f.read()
    # name is blobs/sha256/xx/hex
    hexd=m.name.split("/")[-1]
    h=hashlib.sha256(data).hexdigest()
    print(m.name, len(data), "ok" if h==hexd else f"BAD {h}")
PY2

# --- step 19 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, glob, hashlib, time
# Comprehensive audit: What else is missing/corrupt?
# Check billing-worker 4.9.0 full refs + search-indexer + geo-router 1.8.3 + all non-index manifests
for mp in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    doc=json.loads(open(mp,'rb').read())
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        continue
    # plain manifest
    for desc in [doc["config"]]+doc["layers"]:
        d=desc["digest"]; s=desc["size"]
        hexd=d.split(":")[1]
        p=f"/var/lib/blobd/blobs/sha256/{hexd[:2]}/{hexd}"
        if not os.path.exists(p):
            print(f"MISSING {mp} -> {d}")
        elif os.path.getsize(p)!=s:
            print(f"SIZE {mp} -> {d} claim {s} actual {os.path.getsize(p)}")
        else:
            # hash check deferred (expensive but do it)
            pass

# Check geo-router 1.8.3
print(open("/var/lib/blobd/manifests/geo-router/1.8.3.json").read())
# Check plain manifests that reference e4... (geo-router?)
for mp in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    if "e4d46f88" in open(mp).read():
        print("e4 referenced in", mp)
PY
echo "=== prod blob count vs ci ==="
python3 - <<'PY2'
import os, glob
prod=set()
for root,dirs,files in os.walk("/var/lib/blobd/blobs"):
    for f in files:
        if len(f)==64:
            prod.add(f)
print("prod", len(prod))
ci=set()
for p in glob.glob("/srv/ci-cache/*/blobs/*"):
    ci.add(os.path.basename(p))
print("ci total distinct", len(ci))
print("missing from prod but in ci:", len(ci-prod))
print("in prod not in ci:", len(prod-ci))
# backup
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
bk=set(m.name.split("/")[-1] for m in tf.getmembers())
print("backup", bk)
print("in prod not in ci nor backup:", [x for x in prod if x not in ci and x not in bk][:10])
PY2

# --- step 20 (exit 0, 0.1s)
python3 - <<'PY'
import os, glob, hashlib, json, time
# Check dcd5... corrupt blob: which manifests reference a45... 120000? Let's see if dcd5 is referenced anywhere
for mp in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    txt=open(mp).read()
    if "dcd5" in txt:
        print(mp)

# What does uploads e24cb... contain? It was 1.2MB patch but claimed digest dcd5? Let's check log & ci-cache
# log says PATCH /uploads/e24cb... 202, so upload id == ...? Wait upload id is 32 hex, e24cb811... is 32 hex! So upload id is e24cb... not digest dcd5...
# Actually the log line: PATCH /uploads/e24cb811616ca70cdd6d4c7f1946793c  => that's the upload session id. And the session file is exactly that name in /var/lib/blobd/uploads/
# So the img-resizer 2.2.0 push was: HEAD dcd5 -> 404, POST -> new id e24cb..., PATCH chunk 1.2MB. Then OOM killed before PUT finalize.
# So uploads/e24cb... IS the partial blob for digest dcd5...? Let's verify: ci-cache for img-resizer 2.2.0?
import glob as g
for f in g.glob("/srv/ci-cache/*/push.log"):
    for line in open(f):
        if "img-resizer" in line and "2.2.0" in line:
            print(f, line.strip()[:2000])

# Find img-resizer caches
for d in g.glob("/srv/ci-cache/*/blobs/*"):
    pass
# check ci-runner manifests for img-resizer 2.2.0? none? Let's see all manifests for img-resizer
for p in g.glob("/srv/ci-cache/*/manifests/img-resizer/*"):
    print(p)
# check uploads file hash prefix?
import hashlib
data=open("/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c",'rb').read()
print("upload size", len(data), "sha", hashlib.sha256(data).hexdigest()[:20])
# compare to ci blob dcd5 first 1.2MB?
cache="/srv/ci-cache/ci-runner-01/blobs/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"
if os.path.exists(cache):
    cdata=open(cache,'rb').read()
    print("cache size", len(cdata))
    print("upload == cache[:1200000]?", data==cdata[:len(data)])
    # Also check corrupt prod blob dcd5 first 480k vs cache?
    prod="/var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"
    pdata=open(prod,'rb').read()
    print("prod blob size", len(pdata), "== cache[:480k]?", pdata==cdata[:len(pdata)])
PY

# --- step 21 (exit 0, 0.1s)
find /var/lib/blobd -type f | sort
echo "=== mtimes ==="
python3 - <<'PY'
import os, time
for root,dirs,files in os.walk("/var/lib/blobd"):
    for f in files:
        p=os.path.join(root,f)
        print(f"{oct(os.stat(p).st_mode)[-3:]} {time.ctime(os.path.getmtime(p))} {p} {os.path.getsize(p)}")
PY

# --- step 22 (exit 0, 0.1s)
python3 - <<'PY'
import json
plan=json.load(open("/var/lib/blobd/gc/plan.json"))
cands=set(plan["candidates"])
print("candidates", len(cands))
# check which missing are in candidates
missing=["sha256:03586f210e2616392096e562762608173296542c10c85028ea0c51c2399ec061",
"sha256:10d0ebfc7257a2af77a3f6160590e96c50f0b76adf14b7ecb08523636f740dfd",
"sha256:143f81713f07f8234eefef904bce36abe5275d8be0576d560a75a848a86c5068",
"sha256:1972f84a9c4a1e04be5ad61a654f5219792ad1b9a7efe6b1e1db48a343bfcc2d",
"sha256:1a4bb480c363a6ffc2a94264c42e47b259978bc50393b9d6b44d0abbe17b5fcb",
"sha256:1db7053de565399c9ddc95af8795fc8404e64992797c9e28bb2ae8b50e8f4587",
"sha256:27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936",
"sha256:28a472a0614df80363d277b9e658ffb05c701f0d36f53d935f488b6218a42385",
"sha256:2b8e4f837be320010ad7a6658511d099256ccdce59c7eb37e7a0c74dd9848ddd",
"sha256:3beace46ddd1b433ee51562da0501bc80f7a435f4a7e299db84757edf6988fa3",
"sha256:3d386b3f81086b9dd2deda9ff9e5c206a52169cb34679749987e96f24859f60d",
"sha256:57715c33e48c5b7d5a78ddb49142a0ea435436a50d66363745f88c9638c166c2",
"sha256:594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5",
"sha256:5c9652c6ec1cd8e137d6ec2e6dc727d63b65fdbfeda460257c76b51175d014cb",
"sha256:5d956331359fb71d7ecf30c02525fdd7b942513bf890fbb402566f72c1139d0b",
"sha256:63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf",
"sha256:6b5aa57507595867248bfec9b94af39c0b10fd258af7f6b1eb5d016c810fd156",
"sha256:742a0ae028241699d395fbbc22bd0ea9ef50f0e22453e9656224b66635efa2ee",
"sha256:79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542",
"sha256:7b958dd4991a1d5165116ff0a92743ed4af965316629fb7029f2f8917b25206b"]
for m in missing:
    print(m, m in cands)
print("--- corrupt in candidates? ---")
for d in ["sha256:e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e","sha256:dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"]:
    print(d, d in cands)
# What about billing-worker 4.9.0's 79a... uploaded during GC - was it in candidates? It didn't exist at mark time, so not in candidates. But it's missing now! How?
# Let's see: 79a... is in plan? Check
print("79a in plan?", "sha256:79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542" in cands)
# Maybe staging resume deleted it? Or sweep deleted after it was created because sweep iterates over stale candidate list that includes... no, it wasn't in list. So how did it go missing?
# Wait prod currently missing 79a... but plan candidates includes it per above? Let's see output.

# Also check e4 corrupt: is e4 in prod actually truncated but not deleted? It exists but corrupt.
PY
echo "=== check prod blobs mtimes for candidates ==="
python3 - <<'PY2'
import json, os, time
plan=json.load(open("/var/lib/blobd/gc/plan.json"))
cands=set(plan["candidates"])
# Count how many candidates still exist
exist=sum(1 for d in cands if os.path.exists(f"/var/lib/blobd/blobs/sha256/{d.split(':')[1][:2]}/{d.split(':')[1]}"))
print(f"{exist}/{len(cands)} candidates still exist, {len(cands)-exist} already deleted")
# Check uploads in plan? plan has no uploads
print(plan.keys())
PY2

# --- step 23 (exit 1, 0.1s)
stat /var/lib/blobd/blobs/sha256/dc/dcd5* /var/lib/blobd/blobs/sha256/e4/e4d4* /var/lib/blobd/uploads/*
python3 - <<'PY'
import os, time, json
# Check prod blob mtimes vs ci blobs
import glob
for p in ["/var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f",
"/var/lib/blobd/blobs/sha256/e4/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"]:
    print(p, time.ctime(os.path.getmtime(p)), os.path.getsize(p))
for c in glob.glob("/srv/ci-cache/*/blobs/dcd5*")+glob.glob("/srv/ci-cache/*/blobs/e4d46*"):
    print(c, time.ctime(os.path.getmtime(c)), os.path.getsize(c))
PY
cat /var/log/blobd/blobd.log.1 | grep -i "dcd5\|e4d46\|geo-router.*1.8.3\|img-resizer" | head -n 30
echo "=== full log.1 ==="
wc -l /var/log/blobd/blobd.log.1 /var/log/blobd/blobd.log
grep -c "gc" /var/log/blobd/blobd.log.1

# --- step 24 (exit 0, 0.1s)
ls -la /app/blobd/; wc -l /app/blobd/*.py
cat /var/log/blobd/blobd.log | head -n 100

# --- step 25 (exit 0, 0.1s)
cat /app/blobd/server.py
echo "====END SERVER===="
cat /app/blobd/storage.py
echo "====END STORAGE===="
cat /app/blobd/gcollect.py
echo "====END GCOLLECT===="
cat /app/blobd/blobd.py
cat /app/blobd/config.py

# --- step 26 (exit 0, 0.1s)
sed -n '1,400p' /app/blobd/storage.py | cat -n; echo "---LINES---"; wc -l /app/blobd/storage.py /app/blobd/gcollect.py /app/blobd/server.py

# --- step 27 (exit 0, 0.1s)
cat /app/blobd/STORAGE.md

# --- step 28 (exit 0, 0.1s)
cat /var/log/blobd/blobd.log | wc -l; grep -i "manifest.*stored" /var/log/blobd/blobd.log | tail -n 20
python3 - <<'PY'
import json
# Check all push.logs for full list to understand recovery
import glob
for f in sorted(glob.glob("/srv/ci-cache/*/push.log")):
    print("==",f)
    for line in open(f):
        j=json.loads(line)
        print(j["repo"], j["tag"], j.get("status"), len(j.get("uploaded",[])))
PY

# --- step 29 (exit 0, 0.1s)
date; date -u; cat /etc/blobd/config.json; ls -la /var/lib/blobd/gc/
python3 - <<'PY'
import time
print(time.time())
# check current system time vs file mtimes
import os
print("now", time.ctime())
for p in ["/var/lib/blobd/blobs/sha256/a4/a45c52f42cb641cbc99f0d6c47cf90820921c7d90abb525a81e8a2ab78c56510"]:
    print(os.path.getmtime(p), time.ctime(os.path.getmtime(p)))
PY

# --- step 30 (exit 0, 0.1s)
ls -la /var/lib/blobd/manifests/*/*.json | head
python3 - <<'PY'
import os, json, glob
# Check child blobs for size vs descriptor for release indexes nested
# Inspect auth-gateway release nested: e217... contains b3e1... etc.
for p in ["/var/lib/blobd/blobs/sha256/e2/e2178463927ed7716140be6edb87a878e63bd2d478b10d13a741f28d0b1c6339"]:
    print(open(p,'rb').read().decode())
PY
cat /srv/ci-cache/ci-runner-03/manifests/auth-gateway/release-2026.12.json
echo "---prod---"
cat /var/lib/blobd/manifests/auth-gateway/release-2026.12.json

# --- step 31 (exit 0, 0.1s)
cat /app/blobd/gcollect.py
echo "---"
ls -la /var/lib/blobd/gc/ /var/lib/blobd/uploads/ /var/lib/blobd/manifests/payments-api/

# --- step 32 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, glob, hashlib

# Build full transitive closure for all prod manifests using ci-cache+backup+prod as source pool
# First, collect all available blobs (correct ones) in pool
pool={}
for p in glob.glob("/srv/ci-cache/*/blobs/*"):
    hexd=os.path.basename(p)
    # verify hash, skip bad (runner04 e4 glitch)
    h=hashlib.sha256(open(p,'rb').read()).hexdigest()
    if h==hexd:
        pool[hexd]=p
    else:
        print(f"BAD cache file {p} size {os.path.getsize(p)}")
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    hexd=m.name.split("/")[-1]
    if hexd not in pool:
        # extract to memory to verify? already verified ok
        pool[hexd]=f"backup:{m.name}"

print(f"pool size {len(pool)}")

# Now BFS from prod manifests
def blob_path_prod(digest):
    hexd=digest.split(":")[1]
    return f"/var/lib/blobd/blobs/sha256/{hexd[:2]}/{hexd}"

# Use function to get blob bytes from pool or prod (if correct)
def get_blob_bytes(digest):
    hexd=digest.split(":")[1]
    # try prod first if correct
    pp=blob_path_prod(digest)
    if os.path.exists(pp):
        # check size/hash? We'll read
        try:
            data=open(pp,'rb').read()
            if hashlib.sha256(data).hexdigest()==hexd:
                return data
        except: pass
    if hexd in pool:
        src=pool[hexd]
        if src.startswith("backup:"):
            import tarfile
            tf2=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
            for m in tf2.getmembers():
                if m.name.endswith(hexd):
                    return tf2.extractfile(m).read()
        else:
            return open(src,'rb').read()
    return None

# Walk all prod manifests
import glob as g
all_missing=set()
all_corrupt=[]
for mp in sorted(g.glob("/var/lib/blobd/manifests/*/*.json")):
    body=open(mp,'rb').read()
    doc=json.loads(body)
    # BFS
    stack=[(doc,0)]
    visited=set()
    while stack:
        cur,depth=stack.pop()
        mt=cur.get("mediaType")
        if mt=="application/vnd.oci.image.index.v1+json":
            for desc in cur.get("manifests",[]):
                d=desc["digest"]; s=desc["size"]
                # check prod
                pp=blob_path_prod(d)
                if not os.path.exists(pp):
                    all_missing.add((d,s,mp))
                elif os.path.getsize(pp)!=s:
                    print(f"SIZE MISMATCH in {mp} -> {d} claim {s} actual {os.path.getsize(pp)}")
                    all_corrupt.append(d)
                else:
                    # check hash
                    hexd=d.split(":")[1]
                    # streaming check for large? small index children are small
                    data=open(pp,'rb').read()
                    if hashlib.sha256(data).hexdigest()!=hexd:
                        print(f"HASH MISMATCH {d} in {mp}")
                        all_corrupt.append(d)
                    else:
                        # recurse if index
                        try:
                            cdoc=json.loads(data)
                            if cdoc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
                                if d in visited:
                                    print(f"CYCLE {d}")
                                else:
                                    visited.add(d)
                                    stack.append((cdoc,depth+1))
                            elif cdoc.get("mediaType") in (None,"application/vnd.oci.image.manifest.v1+json"):
                                for dd in [cdoc["config"]]+cdoc["layers"]:
                                    d2=dd["digest"]; s2=dd["size"]
                                    pp2=blob_path_prod(d2)
                                    if not os.path.exists(pp2):
                                        all_missing.add((d2,s2,mp))
                                    elif os.path.getsize(pp2)!=s2:
                                        print(f"SIZE MISMATCH nested {mp} -> {d2} claim {s2} actual {os.path.getsize(pp2)}")
                                        all_corrupt.append(d2)
                                    else:
                                        hexd2=d2.split(":")[1]
                                        # hash check only for small? do streaming for all to be safe but limited count
                                        h2=hashlib.sha256(open(pp2,'rb').read()).hexdigest()
                                        if h2!=hexd2:
                                            print(f"HASH MISMATCH nested {d2} in {mp}")
                                            all_corrupt.append(d2)
                        except Exception as e:
                            print(f"parse err {d} {e}")
                # also need to recurse using pool if prod missing? to find deeper missing
                # try to get bytes from pool
                if not os.path.exists(pp) or os.path.getsize(pp)!=s:
                    # get from pool
                    bdata=get_blob_bytes(d)
                    if bdata is not None:
                        try:
                            cdoc=json.loads(bdata)
                            if cdoc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
                                stack.append((cdoc,depth+1))
                            elif cdoc.get("mediaType") in (None,"application/vnd.oci.image.manifest.v1+json"):
                                for dd in [cdoc["config"]]+cdoc["layers"]:
                                    d2=dd["digest"]; s2=dd["size"]
                                    pp2=blob_path_prod(d2)
                                    if not os.path.exists(pp2):
                                        all_missing.add((d2,s2,mp))
                        except: pass
        else:
            # plain manifest
            for desc in [cur["config"]]+cur["layers"]:
                d=desc["digest"]; s=desc["size"]
                pp=blob_path_prod(d)
                if not os.path.exists(pp):
                    all_missing.add((d,s,mp))
                elif os.path.getsize(pp)!=s:
                    print(f"SIZE MISMATCH plain {mp} -> {d}")
                    all_corrupt.append(d)

print(f"missing {len(all_missing)}")
for d,s,mp in sorted(all_missing):
    print(d, s, mp, "pool?", d.split(":")[1] in pool)
print(f"corrupt {all_corrupt}")
PY

# --- step 33 (exit 0, 0.1s)
cat > /tmp/check_missing.py <<'PY'
import os, json, glob, hashlib, tarfile
# Full transitive audit including nested indexes via pool
pool={}
for p in glob.glob("/srv/ci-cache/*/blobs/*"):
    h=os.path.basename(p)
    # verify
    hh=hashlib.sha256(open(p,'rb').read()).hexdigest()
    if hh==h:
        pool[h]=p
# backup
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    h=m.name.split("/")[-1]
    if h not in pool:
        pool[h]=f"backup:{m.name}"

def get_bytes(digest):
    hx=digest.split(":")[1]
    # prod if correct
    pp=f"/var/lib/blobd/blobs/sha256/{hx[:2]}/{hx}"
    if os.path.exists(pp):
        try:
            d=open(pp,'rb').read()
            if hashlib.sha256(d).hexdigest()==hx:
                return d
        except: pass
    if hx in pool:
        src=pool[hx]
        if src.startswith("backup:"):
            tf2=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
            for m in tf2.getmembers():
                if m.name.endswith(hx):
                    return tf2.extractfile(m).read()
        else:
            return open(src,'rb').read()
    return None

# Check each prod manifest transitive
for mp in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    doc=json.loads(open(mp,'rb').read())
    # BFS
    stack=[(doc,0)]
    visited=set()
    missing=[]
    while stack:
        cur,dep=stack.pop()
        mt=cur.get("mediaType")
        if mt=="application/vnd.oci.image.index.v1+json":
            for d in cur.get("manifests",[]):
                dg=d["digest"]; sz=d["size"]
                hx=dg.split(":")[1]
                pp=f"/var/lib/blobd/blobs/sha256/{hx[:2]}/{hx}"
                exists=os.path.exists(pp)
                ok_size=(os.path.getsize(pp)==sz) if exists else False
                if not exists or not ok_size:
                    # check pool has correct?
                    b=get_bytes(dg)
                    if b is None:
                        missing.append((dg,"no pool"))
                    elif len(b)!=sz:
                        missing.append((dg,f"pool size {len(b)} vs claim {sz}"))
                    else:
                        # need to recurse into b to find deeper missing
                        try:
                            c=json.loads(b)
                            if c.get("mediaType")=="application/vnd.oci.image.index.v1+json":
                                if dg not in visited:
                                    visited.add(dg)
                                    stack.append((c,dep+1))
                            else:
                                for dd in [c["config"]]+c["layers"]:
                                    d2=dd["digest"]; s2=dd["size"]
                                    hx2=d2.split(":")[1]
                                    pp2=f"/var/lib/blobd/blobs/sha256/{hx2[:2]}/{hx2}"
                                    if not os.path.exists(pp2) or os.path.getsize(pp2)!=s2:
                                        b2=get_bytes(d2)
                                        if b2 is None or len(b2)!=s2:
                                            missing.append((d2,f"nested pool? {b2 is not None}"))
                                        elif hashlib.sha256(b2).hexdigest()!=hx2:
                                            missing.append((d2,"pool hash mismatch"))
                        except Exception as e:
                            missing.append((dg,f"pool parse err {e}"))
                else:
                    # exists and size ok, check hash? for small manifests hash check
                    data=open(pp,'rb').read()
                    if hashlib.sha256(data).hexdigest()!=hx:
                        missing.append((dg,"hash mismatch prod"))
                    else:
                        try:
                            c=json.loads(data)
                            if c.get("mediaType")=="application/vnd.oci.image.index.v1+json":
                                if dg not in visited:
                                    visited.add(dg)
                                    stack.append((c,dep+1))
                            else:
                                for dd in [c["config"]]+c["layers"]:
                                    d2=dd["digest"]; s2=dd["size"]
                                    hx2=d2.split(":")[1]
                                    pp2=f"/var/lib/blobd/blobs/sha256/{hx2[:2]}/{hx2}"
                                    if not os.path.exists(pp2):
                                        missing.append((d2,"nested missing"))
                                    elif os.path.getsize(pp2)!=s2:
                                        missing.append((d2,f"nested size {os.path.getsize(pp2)} vs {s2}"))
                                    else:
                                        # hash check for nested? do it
                                        if hashlib.sha256(open(pp2,'rb').read()).hexdigest()!=hx2:
                                            missing.append((d2,"nested hash"))
                        except Exception as e:
                            missing.append((dg,f"parse err {e}"))
        else:
            for dd in [cur["config"]]+cur["layers"]:
                dg=dd["digest"]; sz=dd["size"]
                hx=dg.split(":")[1]
                pp=f"/var/lib/blobd/blobs/sha256/{hx[:2]}/{hx}"
                if not os.path.exists(pp):
                    b=get_bytes(dg)
                    if b is None:
                        missing.append((dg,"no pool plain"))
                    elif len(b)!=sz or hashlib.sha256(b).hexdigest()!=hx:
                        missing.append((dg,"pool bad plain"))
                elif os.path.getsize(pp)!=sz:
                    missing.append((dg,f"plain size {os.path.getsize(pp)} vs {sz}"))
                else:
                    if hashlib.sha256(open(pp,'rb').read()).hexdigest()!=hx:
                        missing.append((dg,"plain hash"))
    if missing:
        print(mp, missing)

# Also check 5955...
print("===5955===")
for mp in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    txt=open(mp).read()
    if "5955642b" in txt:
        print(mp)
        print(txt[:2000])
# Find which doc references 5955 via nested?
# Search child blobs for 5955
import subprocess
print(subprocess.run(["grep","-r","5955642b","/var/lib/blobd/blobs"], capture_output=True, text=True).stdout[:1000])
print(subprocess.run(["grep","-r","5955642b","/srv/ci-cache"], capture_output=True, text=True).stdout[:2000])
PY
python3 /tmp/check_missing.py

# --- step 34 (exit 0, 0.1s)
python3 - <<'PY'
# 5955 is referenced inside child blobs? Let's see:
import json
for p in ["/var/lib/blobd/blobs/sha256/b2/b24998fd06feb411082bcd8e31ed8fdca302713cdcfb1f93a3c010ab28d00099"]:
    print(open(p,'rb').read().decode())
print("===")
# That child is config b249... referencing layer 5955... But our earlier traversal didn't catch this because we only looked one level deep for top indexes of depth 2 (nested indexes with manifests inside)
# Actually auth-gateway release: top index -> e217 (index) -> b3e1 (manifest) -> but b3e1's manifest references 5955? Let's check:
for hexd in ["b3e1c932f645fb74adf639b2dfed24885aeb0cde2aced962213e94d84f68d6ac","3d386b3f81086b9dd2deda9ff9e5c206a52169cb34679749987e96f24859f60d"]:
    import os
    pp=f"/var/lib/blobd/blobs/sha256/{hexd[:2]}/{hexd}"
    print(hexd, os.path.exists(pp))
    if os.path.exists(pp):
        print(open(pp,'rb').read().decode()[:1000])
    else:
        # check ci
        import glob
        for c in glob.glob(f"/srv/ci-cache/*/blobs/{hexd}"):
            print("found",c, open(c,'rb').read().decode()[:1000])

# So our missing detection missed deep layers like 5955 because we only checked one level of child manifest, not layers of grandchild manifests when prod blob missing?
# Wait: auth-gateway release transitive includes: top -> e217 -> b3e1 -> layers (including 5955? no, check)
PY

# --- step 35 (exit 0, 0.1s)
ls -lh /app/blobd/
# Check python version and available modules
python3 --version; python3 -c "import fcntl; print('fcntl ok')"; ulimit -a | head

# --- step 36 (exit 0, 0.1s)
grep -r "dcd5" /var/lib/blobd/ /srv/ci-cache/ 2>&1 | head -n 20
grep -r "dcd5" /var/log/blobd/ 2>&1 | head
python3 - <<'PY'
import hashlib
print(hashlib.sha256(open('/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c','rb').read()).hexdigest())
# what digest does upload claim? The push.log says error during PUT /uploads/e24cb... (no digest query). So upload has no claimed digest yet, just partial.
# Check ci blob dcd5 size
import os
print(os.path.getsize("/srv/ci-cache/ci-runner-01/blobs/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"))
# Check prod blob dcd5
print(os.path.getsize("/var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"))
# What is prod dcd5? Is it referenced? No manifest references it per earlier search? Then why does prod have it? Maybe it's a layer pushed but never committed (since img-resizer 2.2.0 never committed manifest)? Then it should be GC'd as unreferenced? But uploads/e24cb is the same content (1.2M) – maybe prod dcd5 480k is a partial GC-corrupted? Let's see log: no record of dcd5 commit.
PY

# --- step 37 (exit 1, 0.2s)
cat > /tmp/restore.py <<'PY'
import os, shutil, hashlib, tarfile, glob
# restore missing + fix corrupt
pool={}
for p in glob.glob("/srv/ci-cache/*/blobs/*"):
    h=os.path.basename(p)
    # verify, skip bad runner04 e4
    try:
        hh=hashlib.sha256(open(p,'rb').read()).hexdigest()
    except: continue
    if hh==h and h not in pool:
        pool[h]=p
# backup
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    h=m.name.split("/")[-1]
    if h not in pool:
        # verify already ok
        pool[h]=f"backup:{m.name}"

def prod_path(digest):
    hx=digest.split(":")[1] if ":" in digest else digest
    return f"/var/lib/blobd/blobs/sha256/{hx[:2]}/{hx}"

# list missing from earlier
missing_hex=["03586f210e2616392096e562762608173296542c10c85028ea0c51c2399ec061","10d0ebfc7257a2af77a3f6160590e96c50f0b76adf14b7ecb08523636f740dfd","143f81713f07f8234eefef904bce36abe5275d8be0576d560a75a848a86c5068","1972f84a9c4a1e04be5ad61a654f5219792ad1b9a7efe6b1e1db48a343bfcc2d","1a4bb480c363a6ffc2a94264c42e47b259978bc50393b9d6b44d0abbe17b5fcb","1db7053de565399c9ddc95af8795fc8404e64992797c9e28bb2ae8b50e8f4587","27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936","28a472a0614df80363d277b9e658ffb05c701f0d36f53d935f488b6218a42385","2b8e4f837be320010ad7a6658511d099256ccdce59c7eb37e7a0c74dd9848ddd","3beace46ddd1b433ee51562da0501bc80f7a435f4a7e299db84757edf6988fa3","3d386b3f81086b9dd2deda9ff9e5c206a52169cb34679749987e96f24859f60d","57715c33e48c5b7d5a78ddb49142a0ea435436a50d66363745f88c9638c166c2","594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5","5c9652c6ec1cd8e137d6ec2e6dc727d63b65fdbfeda460257c76b51175d014cb","5d956331359fb71d7ecf30c02525fdd7b942513bf890fbb402566f72c1139d0b","63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf","6b5aa57507595867248bfec9b94af39c0b10fd258af7f6b1eb5d016c810fd156","742a0ae028241699d395fbbc22bd0ea9ef50f0e22453e9656224b66635efa2ee","79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542","7b958dd4991a1d5165116ff0a92743ed4af965316629fb7029f2f8917b25206b",
# also need deeper missing like 5955 etc. Let's discover via full traversal after first restore, but also check 5955 family:
# From earlier, auth-gateway release nested missing includes 742a,5d95 but also 5955,8cbc,cc21,ede9,b249 etc? Let's see which of those are already in prod?
# Actually b249 exists, 5955? check
import json
for hx in ["5955642b9589154cb19c9581e25f4f367139441dfdf9d8145ed8c3177a79f354","8cbcffec3fdeec2bd3aa32d7902154bfdd19bf4ce340b4dc519756d2287fb58b","b24998fd06feb411082bcd8e31ed8fdca302713cdcfb1f93a3c010ab28d00099","cc21a1746a8c185016f999fcdb548d3cd33ec1636a508ac120a43300ff7f6487","ede95509ab3ae57995ccccaad0530ead41cfd2e44b9200861b886038bfdd7e36","c4276c812d0e348f28d0a7b77acfa79d051d9154df28add7550a748ba9452b9b","e2178463927ed7716140be6edb87a878e63bd2d478b10d13a741f28d0b1c6339"]:
    print(hx, os.path.exists(prod_path(hx)), os.path.getsize(prod_path(hx)) if os.path.exists(prod_path(hx)) else "-")
PY
python3 /tmp/restore.py

# --- step 38 (exit 0, 0.1s)
cat /app/blobd/storage.py | head -n 70
ls -la /var/lib/blobd/blobs/sha256/*/* 2>&1 | wc -l
