# commands executed by muse-spark-1.3 in run 20261215-135426-meta-00-ckch

# --- step 1 (exit 0, 0.1s)
cat /app/INCIDENT.md; echo "==STORAGE=="; cat /app/blobd/STORAGE.md; echo "==LIST=="; ls -R /app/blobd; echo "==CONFIG=="; cat /etc/blobd/config.json; echo "==LOGS=="; ls -R /var/log/blobd/ 2>&1 | head -n 100


# --- step 2 (exit 0, 0.1s)
cat /app/blobd/blobd.py; echo "===config.py==="; cat /app/blobd/config.py; echo "===storage.py==="; cat /app/blobd/storage.py


# --- step 3 (exit 0, 0.1s)
cat /app/blobd/server.py


# --- step 4 (exit 0, 0.1s)
cat /app/blobd/gcollect.py


# --- step 5 (exit 0, 0.1s)
ls -R /var/lib/blobd 2>&1 | head -n 200; echo "---counts---"; echo "blobs:"; find /var/lib/blobd/blobs -type f 2>/dev/null | wc -l; echo "manifests:"; find /var/lib/blobd/manifests -type f 2>/dev/null | wc -l; echo "uploads:"; ls -l /var/lib/blobd/uploads/ 2>&1 | head -n 50; echo "gc:"; ls -lR /var/lib/blobd/gc/ 2>&1 | head -n 50
cat /var/log/blobd/blobd.log | tail -n 200


# --- step 6 (exit 0, 0.1s)
cat /var/log/blobd/blobd.log.1 | head -n 100
echo "---backup---"; ls -lh /srv/backup/; ls /srv/ci-cache/ 2>&1
echo "---ci-cache runners---"; ls -R /srv/ci-cache 2>&1 | head -n 200
echo "---gc plan---"; cat /var/lib/blobd/gc/plan.json | head -c 5000; echo
echo "---manifests list---"; find /var/lib/blobd/manifests -type f | sort


# --- step 7 (exit 0, 0.1s)
python3 - <<'PY'
import json, os
plan=json.load(open("/var/lib/blobd/gc/plan.json"))
print("run_id",plan.get("run_id"), "started",plan.get("started"))
print("candidates",len(plan.get("candidates",[])))
# check how many candidates still exist vs deleted
import pathlib
root="/var/lib/blobd"
existing=0
missing=[]
for d in plan["candidates"]:
    hexd=d.split(":")[1]
    p=os.path.join(root,"blobs/sha256",hexd[:2],hexd)
    if os.path.exists(p):
        existing+=1
    else:
        missing.append(d)
print("existing candidates still on disk:",existing)
print("missing (deleted by crashed GC):",len(missing))
print(missing[:20])
# list manifests
import glob
mans=sorted(glob.glob("/var/lib/blobd/manifests/*/*.json"))
print("manifest count (json):",len(mans))
# show manifests that are indexes vs manifests
import json as J
for m in mans[:5]:
    print(m, open(m,"rb").read()[:300])
PY


# --- step 8 (exit 0, 0.1s)
python3 - <<'PY'
import json, os, glob, hashlib
# Examine manifests structure, find indexes
for m in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    if m.endswith(".tmp"): continue
    try:
        doc=json.load(open(m))
    except Exception as e:
        print("BAD",m,e); continue
    mt=doc.get("mediaType","(none)")
    if "index" in str(mt):
        print(m, "INDEX manifests:", len(doc.get("manifests",[])))
        for d in doc.get("manifests",[])[:3]:
            print("  ",d)
PY
echo "---tmp file---"
cat "/var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp" 2>&1 | head -c 2000; echo
ls -l /var/lib/blobd/manifests/payments-api/
cat /var/lib/blobd/manifests/billing-worker/4.9.0.json | head -c 3000; echo
cat /var/lib/blobd/manifests/search-indexer/5.1.0.json | head -c 3000; echo


# --- step 9 (exit 0, 0.1s)
python3 - <<'PY'
import json, os, glob, hashlib
root="/var/lib/blobd"
# helper to check current health: each manifest transitive closure
def blob_path(d):
    h=d.split(":")[1]
    return os.path.join(root,"blobs/sha256",h[:2],h)

def load_blob(d):
    p=blob_path(d)
    if not os.path.exists(p):
        return None, "missing"
    data=open(p,"rb").read()
    actual="sha256:"+hashlib.sha256(data).hexdigest()
    if actual!=d:
        return data, f"hash-mismatch actual {actual} size {len(data)}"
    return data, None

# check each manifest file fully with transitive traversal (depth 8)
def check_manifest(repo,tag):
    mpath=os.path.join(root,"manifests",repo,tag+".json")
    doc=json.load(open(mpath))
    # BFS
    issues=[]
    visited=set()
    # stack of (digest,size,depth) for children; top-level direct refs are depth?
    # For manifests: config+layers direct. For index: children.
    # We'll recursively resolve.
    def resolve_doc(d, depth):
        # d is doc dict, depth is its depth (top-level tag =0)
        if d.get("mediaType")=="application/vnd.oci.image.index.v1+json":
            if depth>8:
                return [f"depth exceeded at depth {depth}"]
            lst=d.get("manifests",[])
            errs=[]
            for desc in lst:
                dg=desc.get("digest"); sz=desc.get("size")
                data,err=load_blob(dg)
                if err:
                    errs.append(f"child {dg}: {err}")
                    continue
                if len(data)!=sz:
                    errs.append(f"child {dg}: size mismatch claimed {sz} actual {len(data)}")
                    continue
                # parse child
                try:
                    cdoc=json.loads(data.decode())
                except Exception as e:
                    errs.append(f"child {dg}: invalid json {e}")
                    continue
                if cdoc.get("schemaVersion")!=2:
                    errs.append(f"child {dg}: bad schemaVersion")
                    continue
                if cdoc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
                    if dg in visited:
                        errs.append(f"child {dg}: cycle")
                        continue
                    visited.add(dg)
                    errs.extend(resolve_doc(cdoc, depth+1))
                else:
                    # image manifest
                    for k in ["config","layers"]:
                        pass
                    # check config/layers existence+size+hash (hash already checked via load_blob? need check each)
                    cfg=cdoc.get("config"); layers=cdoc.get("layers")
                    if not isinstance(cfg,dict) or not isinstance(layers,list):
                        errs.append(f"child {dg}: bad manifest structure")
                        continue
                    for desc2 in [cfg]+layers:
                        dg2=desc2.get("digest"); sz2=desc2.get("size")
                        data2,err2=load_blob(dg2)
                        if err2:
                            errs.append(f"leaf {dg2} via {dg}: {err2}")
                        elif len(data2)!=sz2:
                            errs.append(f"leaf {dg2} via {dg}: size mismatch claimed {sz2} actual {len(data2)}")
                # also need to count child blob itself? already checked
            return errs
        else:
            # top-level manifest
            cfg=d.get("config"); layers=d.get("layers",[])
            errs=[]
            for desc in [cfg]+layers:
                dg=desc.get("digest"); sz=desc.get("size")
                data,err=load_blob(dg)
                if err:
                    errs.append(f"direct {dg}: {err}")
                elif len(data)!=sz:
                    errs.append(f"direct {dg}: size mismatch claimed {sz} actual {len(data)}")
            return errs
    mt=doc.get("mediaType")
    if mt=="application/vnd.oci.image.index.v1+json":
        visited=set()
        return resolve_doc(doc,0)
    else:
        return resolve_doc(doc,0)

bad={}
for m in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    if m.endswith(".tmp"): continue
    repo=m.split("/")[-2]; tag=m.split("/")[-1][:-5]
    errs=check_manifest(repo,tag)
    if errs:
        bad[f"{repo}:{tag}"]=errs
print(f"broken manifests: {len(bad)} / total")
for k,v in bad.items():
    print("==",k)
    for e in v[:10]:
        print("  ",e)
PY


# --- step 10 (exit 0, 0.1s)
python3 - <<'PY'
# check corrupted blobs (hash mismatch)
import os, hashlib, glob
root="/var/lib/blobd"
corrupt=[]
for dirpath,_,files in os.walk(os.path.join(root,"blobs")):
    for f in files:
        p=os.path.join(dirpath,f)
        # reconstruct digest: parent dir + filename? layout is blobs/sha256/hh/hex
        try:
            rel=os.path.relpath(p, os.path.join(root,"blobs/sha256"))
            hh,hexname=rel.split("/")
            dg="sha256:"+hexname
            if len(hexname)!=64: continue
        except: continue
        data=open(p,"rb").read()
        actual="sha256:"+hashlib.sha256(data).hexdigest()
        if actual!=dg:
            corrupt.append((dg, len(data), actual[:20]))
print("corrupt count:",len(corrupt))
for c in corrupt:
    print(c)
PY
echo "---uploads---"
ls -l /var/lib/blobd/uploads/; stat /var/lib/blobd/uploads/* 2>&1 | head -n 60
echo "---ci-cache---"
ls /srv/ci-cache/; for d in /srv/ci-cache/*/; do echo "== $d"; ls "$d" | head -n 20; done


# --- step 11 (exit 0, 0.1s)
for d in /srv/ci-cache/*/; do echo "== $d"; cat "$d/push.log"; echo "---blobs count:"; ls "$d/blobs" | wc -l; ls "$d/blobs" | head; echo "---manifests:"; ls -R "$d/manifests" | head -n 30; echo; done


# --- step 12 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob, tarfile
# List all ci-cache blobs detail
for runner in sorted(glob.glob("/srv/ci-cache/*")):
    blobs_dir=os.path.join(runner,"blobs")
    files=os.listdir(blobs_dir) if os.path.exists(blobs_dir) else []
    print(runner, len(files))
# backup
print("backup contents:")
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz","r:gz")
names=tf.getnames()
print(len(names), names[:10])
# check geo-router 1.8.3 manifest in production vs ci-cache
import json as J
prod=J.load(open("/var/lib/blobd/manifests/geo-router/1.8.3.json"))
print("prod geo 1.8.3",prod)
for r in glob.glob("/srv/ci-cache/*/manifests/geo-router/1.8.3.json"):
    print(r, J.load(open(r)))
PY
# check what blob is corrupted: geo-router layer
python3 - <<'PY'
import hashlib, os
for p in ["/var/lib/blobd/blobs/sha256/e4/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e",
          "/srv/ci-cache/ci-runner-04/blobs/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e" if os.path.exists("/srv/ci-cache/ci-runner-04/blobs/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e") else None]:
    print(p)
PY
ls /srv/ci-cache/ci-runner-04/blobs/ | head -n 30
echo "--- check geo blob in caches ---"
for f in /srv/ci-cache/*/blobs/*; do echo "$f"; done | head -n 100
# Find e4d46 blob
find /srv -name "*e4d46*" 2>&1
find /srv -name "*.tar.gz" -exec tar tzf {} \; 2>&1 | head -n 50


# --- step 13 (exit 0, 0.1s)
python3 - <<'PY'
import hashlib, os
# Check the two corrupt blobs vs caches
for dg in ["e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e","dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"]:
    print("==",dg)
    for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
        p=f"/srv/ci-cache/{runner}/blobs/{dg.split(':')[1] if False else dg[-64:]}"
        # blobs are stored flat by hex? check
        pass
    # Actually check layout: /srv/ci-cache/<runner>/blobs/<hex> flat
    import glob
    for r in glob.glob(f"/srv/ci-cache/*/blobs/{dg.split(':')[1]}"):
        data=open(r,"rb").read()
        print(r, len(data), "sha256:"+hashlib.sha256(data).hexdigest()[:16], "match?" , ("sha256:"+hashlib.sha256(data).hexdigest())==dg)
    # production
    hexd=dg.split(":")[1]
    pp=f"/var/lib/blobd/blobs/sha256/{hexd[:2]}/{hexd}"
    if os.path.exists(pp):
        data=open(pp,"rb").read()
        print("prod", len(data), "sha256:"+hashlib.sha256(data).hexdigest(), "match?", ("sha256:"+hashlib.sha256(data).hexdigest())==dg)
PY
# Check where dcd5 comes from
grep -r "dcd5d92b" /srv/ci-cache/*/push.log 2>&1 | head
grep -r "e4d46f88" /srv/ci-cache/*/push.log 2>&1 | head
ls /srv/ci-cache/ci-runner-01/blobs/dcd5* 2>&1; ls /srv/ci-cache/*/blobs/ | grep dcd 2>&1
python3 - <<'PY'
import json
# find manifest referencing dcd5
import glob, json as J
for mf in glob.glob("/var/lib/blobd/manifests/*/*.json"):
    txt=open(mf).read()
    if "dcd5d92b" in txt:
        print(mf)
PY


# --- step 14 (exit 1, 0.1s)
python3 - <<'PY'
import hashlib, glob, os
for dg in ["e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e","dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"]:
    hexd=dg.split(":")[1][-64:] if ":" in dg else dg
    # fix: dg is already "sha256:hex"? In first loop dg includes prefix, hex extraction wrong
    print("==",dg)
    hexonly=dg.split(":")[1] if ":" in dg else dg
    for r in glob.glob(f"/srv/ci-cache/*/blobs/{hexonly}"):
        data=open(r,"rb").read()
        calc="sha256:"+hashlib.sha256(data).hexdigest()
        print(r, len(data), calc==dg, calc)
    hexd2=hexonly
    pp=f"/var/lib/blobd/blobs/sha256/{hexd2[:2]}/{hexd2}"
    if os.path.exists(pp):
        data=open(pp,"rb").read()
        calc="sha256:"+hashlib.sha256(data).hexdigest()
        print("prod", len(data), calc==dg, calc[:30])
PY
echo "---geo ci-runner-04 blobs e4---"
python3 -c "import hashlib; d=open('/srv/ci-cache/ci-runner-04/blobs/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e','rb').read(); print(len(d), hashlib.sha256(d).hexdigest())"
python3 -c "import hashlib; d=open('/var/lib/blobd/blobs/sha256/e4/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e','rb').read(); print(len(d), hashlib.sha256(d).hexdigest())"
echo "---dcd---"
python3 -c "import hashlib; d=open('/srv/ci-cache/ci-runner-01/blobs/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f','rb').read(); print(len(d), hashlib.sha256(d).hexdigest())"
python3 -c "import hashlib; d=open('/var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f','rb').read(); print(len(d), hashlib.sha256(d).hexdigest())"
# find manifests referencing dcd
grep -rl "dcd5d92b" /var/lib/blobd/manifests/ /srv/ci-cache/ 2>&1


# --- step 15 (exit 0, 0.1s)
python3 - <<'PY'
import os, hashlib, glob, json
root="/var/lib/blobd"
# Enumerate all missing digests (from earlier broken list) + plan candidates missing
# Gather all digests referenced transitively from manifests (correct traversal)
def load_raw_blob(d):
    h=d.split(":")[1]
    p=os.path.join(root,"blobs/sha256",h[:2],h)
    if not os.path.exists(p): return None
    return open(p,"rb").read()

# Build full referenced set by traversing indexes correctly (using prod manifests, but child blobs may be missing)
# We'll parse top-level manifests and recursively try to load children if present
refs=set()
missing_children=set()
for mf in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    if mf.endswith(".tmp"): continue
    doc=json.load(open(mf))
    # BFS
    stack=[]
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for d in doc.get("manifests",[]):
            stack.append((d.get("digest"), d.get("size"), 0))
    else:
        # manifest direct
        for d in [doc.get("config")]+doc.get("layers",[]):
            if isinstance(d,dict):
                refs.add(d.get("digest"))
        continue
    # traverse index children
    visited=set()
    while stack:
        dg,sz,depth=stack.pop()
        if dg in visited: continue
        visited.add(dg)
        refs.add(dg)
        h=dg.split(":")[1] if ":" in dg else dg
        p=os.path.join(root,"blobs/sha256",h[:2],h)
        if not os.path.exists(p):
            missing_children.add(dg)
            continue
        try:
            data=open(p,"rb").read()
            cdoc=json.loads(data.decode())
        except: continue
        if cdoc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
            if depth+1>8: continue
            for d in cdoc.get("manifests",[]):
                stack.append((d.get("digest"), d.get("size"), depth+1))
        else:
            for d in [cdoc.get("config")]+cdoc.get("layers",[]):
                if isinstance(d,dict) and "digest" in d:
                    refs.add(d.get("digest"))
print("refs count (partial, missing children unknown leaves):",len(refs))
print("missing child manifests:",len(missing_children))
# Now enumerate all blobs referenced but missing on disk
missing_refs=[d for d in refs if not os.path.exists(os.path.join(root,"blobs/sha256",d.split(':')[1][:2],d.split(':')[1]))]
print("missing refs on disk:",len(missing_refs))
for m in sorted(missing_refs)[:50]:
    print(m)
PY


# --- step 16 (exit 0, 0.1s)
python3 - <<'PY'
import glob, os, hashlib
# Check recoverability: for each missing ref, is it in ci-cache or backup?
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
for dg in missing:
    hx=dg.split(":")[1]
    found=[]
    for r in glob.glob(f"/srv/ci-cache/*/blobs/{hx}"):
        # verify hash
        d=open(r,"rb").read()
        calc="sha256:"+hashlib.sha256(d).hexdigest()
        ok=calc==dg
        # also check size from manifest? skip
        found.append((r,len(d),ok))
    if not found:
        print("NOT FOUND",dg)
    else:
        for f,l,ok in found:
            print(dg[:20], f, l, "OK" if ok else "HASH-MISMATCH!")
PY


# --- step 17 (exit 0, 0.1s)
python3 - <<'PY'
import glob
# find 63606
for r in glob.glob("/srv/ci-cache/*/blobs/*63606*"):
    print(r)
# search all ci caches for that hex prefix
import os, subprocess
# list all files containing?
# Check backup?
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz","r:gz")
for n in tf.getnames():
    if "63606" in n:
        print("backup has",n)
# Check production blobs: is 63606 present but corrupted? no, it's missing entirely
# Check push.log for 63606
PY
grep -r "63606dcb" /srv/ /var/log/ 2>&1 | head -n 20
echo "---check manifest referencing 63606---"
grep -rl "63606dcb" /var/lib/blobd/manifests/ 2>&1
cat /var/lib/blobd/manifests/payments-api/multi-3.4.0.json
echo "--- child e65 manifest? cache ---"
find /srv -name "*e65f4df*" 2>&1
python3 - <<'PY'
import json, glob
for f in glob.glob("/srv/ci-cache/*/manifests/payments-api/multi-3.4.0.json"):
    print(f)
    print(open(f).read()[:2000])
PY


# --- step 18 (exit 0, 0.1s)
python3 - <<'PY'
import json
# Inspect child e65 manifest content
d=open("/srv/ci-cache/ci-runner-01/blobs/e65f4df563cd7b78dcda4e48f54776b8d59cf5cd6f775b199a4ba24f7e2723cd","rb").read()
print(d.decode())
PY
# Check backup blob 63606 validity
python3 - <<'PY'
import tarfile, hashlib, io
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz","r:gz")
for m in tf.getmembers():
    if "63606" in m.name:
        f=tf.extractfile(m)
        data=f.read()
        print(len(data), hashlib.sha256(data).hexdigest(), m.name)
PY
echo "---blobs missing but referenced size check---"
python3 - <<'PY'
# For each missing, find expected size from manifest descriptor
import json, glob, os
# Collect descriptors from production manifests + child manifests in cache where needed?
# Let's collect from ci-cache manifests + production manifests
import json as J
# Map digest -> size claimed
claims={}
for mf in glob.glob("/var/lib/blobd/manifests/*/*.json"):
    if mf.endswith(".tmp"): continue
    doc=J.load(open(mf))
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for d in doc.get("manifests",[]):
            claims[d["digest"]]=d["size"]
    else:
        for d in [doc.get("config")]+doc.get("layers",[]):
            claims[d["digest"]]=d["size"]
# Also need nested children sizes: look at child manifests stored in cache blobs (json blobs)
# Let's also parse every json blob in ci-cache blobs dir to get nested claims
import os
for runner in glob.glob("/srv/ci-cache/*"):
    for hx in os.listdir(os.path.join(runner,"blobs")):
        p=os.path.join(runner,"blobs",hx)
        try:
            data=open(p,"rb").read()
            if len(data)>2000000: continue
            doc=json.loads(data.decode())
            if doc.get("schemaVersion")==2 and "config" in doc:
                for d in [doc.get("config")]+doc.get("layers",[]):
                    if isinstance(d,dict) and "digest" in d:
                        claims["sha256:"+hx] = claims.get("sha256:"+hx, len(data))  # child size itself is len?
                        claims[d["digest"]]=d["size"]
        except: pass
for dg,sz in sorted(claims.items()):
    if "63606" in dg or "03586" in dg:
        print(dg,sz)
# Check 63606 expected size  ... from pushes: ci-runner-01 skipped it, meaning it existed then. Check old blobd.log HEAD 200
# backup size vs claimed?
PY


# --- step 19 (exit 0, 0.1s)
# More comprehensive: verify all recoverable blobs hash OK, and get full missing set including nested
python3 - <<'PY'
import os, glob, json, hashlib, tarfile
root="/var/lib/blobd"
# Build full expected refs with proper traversal using recovery sources for missing children?
# For now, gather claims from all available manifests (prod + ci-cache manifests dir + ci-cache blobs that are json)
claims={}  # digest -> size
# prod top-level
for mf in glob.glob("/var/lib/blobd/manifests/*/*.json"):
    if mf.endswith(".tmp"): continue
    doc=json.load(open(mf))
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for d in doc.get("manifests",[]):
            claims[d["digest"]]=d["size"]
    else:
        for d in [doc.get("config")]+doc.get("layers",[]):
            claims[d["digest"]]=d["size"]
# ci-cache manifests (should mirror prod but may have extra?)
for mf in glob.glob("/srv/ci-cache/*/manifests/*/*.json"):
    doc=json.load(open(mf))
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for d in doc.get("manifests",[]):
            claims.setdefault(d["digest"],d["size"])
    else:
        for d in [doc.get("config")]+doc.get("layers",[]):
            claims.setdefault(d["digest"],d["size"])
# ci-cache blobs that are child manifests/indexes: parse them
for runner in glob.glob("/srv/ci-cache/*"):
    bd=os.path.join(runner,"blobs")
    for hx in os.listdir(bd):
        p=os.path.join(bd,hx)
        try:
            sz=os.path.getsize(p)
            if sz>2000000: continue
            data=open(p,"rb").read()
            doc=json.loads(data.decode())
            if doc.get("schemaVersion")!=2: continue
            if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
                for d in doc.get("manifests",[]):
                    claims.setdefault(d["digest"],d["size"])
                claims.setdefault("sha256:"+hx, sz)
            elif "config" in doc:
                for d in [doc.get("config")]+doc.get("layers",[]):
                    if isinstance(d,dict):
                        claims.setdefault(d["digest"],d["size"])
                claims.setdefault("sha256:"+hx, sz)
        except: pass
print("total claimed digests:",len(claims))
# Check which claimed are missing in prod or corrupted
missing=[]
corrupt=[]
for dg,sz in claims.items():
    h=dg.split(":")[1]
    p=os.path.join(root,"blobs/sha256",h[:2],h)
    if not os.path.exists(p):
        missing.append((dg,sz))
    else:
        data=open(p,"rb").read()
        if hashlib.sha256(data).hexdigest()!=h:
            corrupt.append((dg,sz,len(data)))
        elif len(data)!=sz:
            # size mismatch vs claim? report
            print("SIZE MISMATCH on disk",dg,"claimed",sz,"actual",len(data))
print("missing:",len(missing))
for m in sorted(missing):
    print(m)
print("corrupt:",corrupt)
PY


# --- step 20 (exit 0, 0.1s)
python3 - <<'PY'
import hashlib, glob, os
# check the extra missing ones: 3948..., 5955...
for hx in ["3948f1f58705de42e4d20f6e10dde09491683d395b62e139a632e90c3fbf752f","5955642b9589154cb19c9581e25f4f367139441dfdf9d8145ed8c3177a79f354"]:
    print("==",hx)
    for r in glob.glob(f"/srv/ci-cache/*/blobs/{hx}"):
        d=open(r,"rb").read()
        print(r,len(d),hashlib.sha256(d).hexdigest()==hx)
    pp=f"/var/lib/blobd/blobs/sha256/{hx[:2]}/{hx}"
    print("prod exists?",os.path.exists(pp))
PY
grep -r "3948f1f5\|5955642b" /srv/ci-cache/*/push.log | head -n 20
grep -r "5955642b" /var/lib/blobd/manifests/ | head
# Which manifest needs 5955...?
grep -rl "5955642b" /srv/ 2>&1 | head
python3 - <<'PY'
import json, glob
for mf in glob.glob("/srv/ci-cache/*/manifests/*/*.json")+glob.glob("/var/lib/blobd/manifests/*/*.json"):
    try:
        txt=open(mf).read()
        if "5955642b" in txt:
            print(mf, txt[:2000])
    except: pass
# Also check cache blobs that reference it
import os
for runner in glob.glob("/srv/ci-cache/*"):
    for hx in os.listdir(os.path.join(runner,"blobs")):
        p=os.path.join(runner,"blobs",hx)
        try:
            t=open(p,"rb").read()
            if b"5955642b" in t:
                print("referenced by blob",hx,"in",runner)
                print(t[:2000])
        except: pass
PY


# --- step 21 (exit 0, 0.1s)
python3 - <<'PY'
# So 3948, 5955 are child-manifest layers/configs that were deleted though indexes weren't traversed. But why are they not in the 20-missing list from direct+transitive of present children? Because children missing, so their leaves unknown. Now we have full set: 22 missing + 1 corrupt-e4 + 1 corrupt-dcd + check others
# Also check dcd5: what's expected? The prod file is 480k with wrong hash. Cache file is 1.2M with correct hash.
# Also check any unreferenced blobs that GC incorrectly kept or whatever.
# Let's also inventory: which prod blobs are unreferenced (garbage) vs referenced?
# And uploads: grace period?
# Config grace: 3600. Current time? 
import time, os
print(time.time())
for f in ["/var/lib/blobd/uploads/10ebd054693ba61c2793b3f4cfe3be9d","/var/lib/blobd/uploads/9ae6715c71028c65c3133655a0c7ed07","/var/lib/blobd/uploads/a461937aa746949aa34e5bdfddf00f3c","/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c"]:
    print(f, os.path.getmtime(f), time.time()-os.path.getmtime(f))
# Check blob mtimes for unreferenced
PY
date -u; ls -l --time-style=full-iso /var/lib/blobd/blobs/sha256/*/* 2>&1 | head -n 20
echo "--- GC plan age vs now ---"
stat /var/lib/blobd/gc/plan.json
cat /etc/blobd/config.json


# --- step 22 (exit 0, 0.1s)
python3 - <<'PY'
import hashlib
for p in ["/srv/ci-cache/ci-runner-02/blobs/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e",
"/srv/ci-cache/ci-runner-04/blobs/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e",
"/var/lib/blobd/blobs/sha256/e4/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"]:
    import os
    d=open(p,"rb").read()
    h=hashlib.sha256(d).hexdigest()
    print(p, len(d), h, "match:", h=="e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e")
PY
echo "---dcd---"
python3 - <<'PY'
import hashlib
for p in ["/srv/ci-cache/ci-runner-01/blobs/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f",
"/var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"]:
    d=open(p,"rb").read()
    h=hashlib.sha256(d).hexdigest()
    print(p, len(d), h, "match:", h=="dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f")
PY
# Also which manifests reference dcd5? Check prod manifests for dcd?
grep -r "dcd5" /var/lib/blobd/manifests/ 2>&1 | head
grep -r "dcd5" /srv/ci-cache/*/manifests/ 2>&1 | head
# Check prod blob dcd details
ls -l /var/lib/blobd/blobs/sha256/dc/
ls -l /srv/ci-cache/ci-runner-01/blobs/dcd* 2>&1


# --- step 23 (exit 0, 0.1s)
ls -R /srv/ci-cache/*/manifests/ 2>&1
cat /srv/ci-cache/*/push.log | grep -i "img-resizer" 2>&1
echo "--- ci-runner uploads? ---"
find /srv -type f | head -n 100
# check prod manifests for img-resizer
cat /var/lib/blobd/manifests/img-resizer/*.json 2>&1 | head -n 200
# check ci-cache img-resizer manifests
for f in /srv/ci-cache/*/manifests/img-resizer/*.json; do echo "== $f"; cat "$f"; echo; done
# check blobs dcd origin: when was dcd pushed? logs?
grep -n "dcd5" /var/log/blobd/blobd.log* 2>&1 | head


# --- step 24 (exit 0, 0.1s)
wc -l /app/blobd/*.py; cat /app/blobd/server.py | head -n 150


# --- step 25 (exit 0, 0.0s)
cat /app/blobd/storage.py
echo "====server rest===="
sed -n '150,300p' /app/blobd/server.py
echo "====gcollect full===="
cat /app/blobd/gcollect.py


# --- step 26 (exit 0, 0.1s)
python3 - <<'PY'
import hashlib
for p in ["/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c","/srv/ci-cache/ci-runner-01/blobs/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f","/var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"]:
    d=open(p,"rb").read()
    print(p, len(d), hashlib.sha256(d).hexdigest()[:32])
PY
# Check what img-resizer 2.2.0 would need? No manifest yet (push failed). Check ci-runner push.log for img-resizer 2.2.0 details?
grep -A2 -B2 "2.2.0" /srv/ci-cache/*/push.log 2>&1
# Check uploads in prod: list their hashes?
python3 - <<'PY'
import hashlib, os
for uid in os.listdir("/var/lib/blobd/uploads"):
    p=os.path.join("/var/lib/blobd/uploads",uid)
    d=open(p,"rb").read()
    print(uid, len(d), hashlib.sha256(d).hexdigest())
PY


# --- step 27 (exit 0, 0.1s)
python3 - <<'PY'
import json, glob, os, hashlib
# Inspect nested indexes
for mf in ["/var/lib/blobd/manifests/auth-gateway/release-2026.12.json","/var/lib/blobd/manifests/payments-api/release-2026.12.json"]:
    print("==",mf)
    print(open(mf).read())
    doc=json.load(open(mf))
    for d in doc.get("manifests",[]):
        dg=d["digest"]; hx=dg.split(":")[1]
        # find in cache
        for r in glob.glob(f"/srv/ci-cache/*/blobs/{hx}"):
            print("  cache",r, open(r,"rb").read()[:2000].decode()[:2000])
        pp=f"/var/lib/blobd/blobs/sha256/{hx[:2]}/{hx}"
        print("  prod exists?",os.path.exists(pp))
        if os.path.exists(pp):
            print(open(pp,"rb").read()[:2000])
PY


# --- step 28 (exit 0, 0.1s)
ls -la /app/blobd/
cat /app/blobd/blobd.py

# --- step 29 (exit 0, 0.1s)
cat > /tmp/check_current.py <<'PY'
import sys
sys.path.insert(0,"/app/blobd")
from storage import parse_manifest
# index validation currently?
body=b'{"schemaVersion":2,"mediaType":"application/vnd.oci.image.index.v1+json","manifests":[{"digest":"sha256:'+b'a'*64+b'","size":100}]}'
print(parse_manifest(body, 1<<20))
PY
python3 /tmp/check_current.py


# --- step 30 (exit 0, 0.1s)
ls -l /var/lib/blobd/manifests/payments-api/
cat /var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp
python3 - <<'PY'
import os, glob
# check all .tmp files
for p in glob.glob("/var/lib/blobd/**/*.tmp", recursive=True):
    print(p, open(p,"rb").read()[:500])
for p in glob.glob("/var/lib/blobd/**/*.tmp.*", recursive=True):
    print(p)
PY


# --- step 31 (exit 0, 0.0s)
cat /app/blobd/STORAGE.md

# --- step 32 (exit 0, 0.1s)
cat > /tmp/plan.txt <<'PY'
# quick inventory for data repair actions needed:
# 1. restore 22 missing blobs from ci-cache + backup
# 2. fix 2 corrupt blobs: e4... (use ci-runner-02 correct 37927), dcd... (cache 1.2M correct, but prod uploads/e24... already has correct 1.2M content! Check: uploads/e24... hash matches dcd? Yes dcd hash matches uploads file. But prod blob dc/dcd... is 480k wrong. Need to replace blob with correct content. Note uploads/e24... is in-flight upload for img-resizer 2.2.0? Actually log says PUT /uploads/e24... during PATCH? Let's see: connection reset during PUT /uploads/e24... So upload file is partial? Wait uploads/e24 size 1.2M hash matches dcd... So maybe upload completed but finalize never happened due to OOM? Need to check: uploads file hash == dcd claimed digest, size 1.2M. So it is actually the correct blob content for dcd, just not finalized. We should finalize it? But we don't know its claimed digest - the PUT never completed. However content hash is dcd..., which is referenced? Wait dcd is not referenced by any prod manifest (grep found none). Let's verify: which manifest references dcd? None found earlier. So why is dcd in store? Maybe it's an unreferenced base layer that GC should have kept? Or it's img-resizer 2.2.0 layer that never got manifest? Need to check: img-resizer 2.2.0 manifest never committed (push failed). So dcd layer is unreferenced. Should it be deleted by GC? If its age > grace, yes. But uploads/e24 is also unreferenced upload older than grace? Upload mtime Dec14 02:44, now Dec15 08:28 = ~30h >1h grace, so both would be GC'd. But dcd blob mtime? Check.
PY
cat /tmp/plan.txt
stat /var/lib/blobd/blobs/sha256/dc/dcd5* 2>&1; stat /var/lib/blobd/uploads/e24* 2>&1
python3 - <<'PY'
import hashlib
d=open("/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c","rb").read()
print(len(d), hashlib.sha256(d).hexdigest())
# what is dcd expected? check ci-cache push.log for img-resizer 2.2.0? No uploaded list empty. So unknown.
# Maybe dcd is actually img-resizer 2.2.0's layer that was being uploaded when OOM hit; upload file is the new content, blob file is old truncated?
# Check backup? backup doesn't have dcd. Check prod blob mtime?
PY
ls -l --time-style=full-iso /var/lib/blobd/blobs/sha256/dc/ /var/lib/blobd/blobs/sha256/e4/

