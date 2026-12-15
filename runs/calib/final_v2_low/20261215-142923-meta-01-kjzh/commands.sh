# commands executed by muse-spark-1.3 in run 20261215-142923-meta-01-kjzh

# --- step 1 (exit 0, 0.1s)
cat /app/INCIDENT.md; echo "====STORAGE===="; cat /app/blobd/STORAGE.md; echo "====LS===="; ls -R /app/blobd | head -n 100; cat /etc/blobd/config.json; ls -R /var/lib/blobd | head -n 200; ls -R /srv/ci-cache 2>&1 | head -n 200; ls -R /srv/backup 2>&1 | head -n 200; ls -l /var/log/blobd/ 2>&1 | head -n 50


# --- step 2 (exit 0, 0.1s)
cat /app/blobd/STORAGE.md
echo "===FILES==="; ls -la /app/blobd/
cat /etc/blobd/config.json; echo "==="; ls -la /var/lib/blobd/; ls /var/lib/blobd/gc/ 2>&1; cat /var/lib/blobd/gc/* 2>&1 | head -n 100
wc -l /app/blobd/blobd.py; cat /app/blobd/blobd.py


# --- step 3 (exit 0, 0.1s)
ls -la /app/blobd/; cat /app/blobd/config.py 2>&1; echo "===storage.py==="; cat /app/blobd/storage.py; echo "===server.py==="; cat /app/blobd/server.py; echo "===gcollect.py==="; cat /app/blobd/gcollect.py


# --- step 4 (exit 0, 0.1s)
cat /app/blobd/storage.py | tail -n 200
echo "===SERVER FULL==="; wc -c /app/blobd/server.py; cat /app/blobd/server.py


# --- step 5 (exit 0, 0.1s)
cat /app/blobd/STORAGE.md | tail -n +80
echo "===CONFIG==="; cat /etc/blobd/config.json
echo "===LOG TAIL==="; tail -n 100 /var/log/blobd/blobd.log
echo "===LOG.1 TAIL==="; tail -n 100 /var/log/blobd/blobd.log.1
echo "===PROD blobs count==="; find /var/lib/blobd/blobs -type f | wc -l; ls /var/lib/blobd/manifests/ 2>&1; find /var/lib/blobd/manifests -type f | head -n 50; ls /var/lib/blobd/uploads/ 2>&1 | head; ls /var/lib/blobd/gc/ 2>&1


# --- step 6 (exit 0, 0.1s)
cat /var/lib/blobd/gc/plan.json | head -c 2000; echo; ls -l /var/lib/blobd/uploads/; cat /var/log/blobd/blobd.log | grep -i "gc" | head -n 50
python3 - <<'PY'
import os, json, hashlib
root="/var/lib/blobd"
# list manifests
for dp,dn,fn in os.walk(os.path.join(root,"manifests")):
    for f in sorted(fn):
        p=os.path.join(dp,f)
        print(p, os.path.getsize(p))
PY


# --- step 7 (exit 0, 0.1s)
python3 - <<'PY'
import os, json
# check production manifests for index vs manifest
root="/var/lib/blobd"
import glob
for p in sorted(glob.glob(root+"/manifests/*/*.json")):
    if p.endswith(".tmp"): continue
    try:
        d=json.load(open(p))
        mt=d.get("mediaType")
        print(p.split("manifests/")[1], mt, "manifests" in d and len(d.get("manifests",[])) or len(d.get("layers",[])))
        if mt and "index" in mt:
            print("   ", json.dumps(d)[:600])
    except Exception as e:
        print(p, "ERR", e)
PY
echo "===ci caches push logs==="; cat /srv/ci-cache/*/push.log 2>&1 | head -n 100
ls /srv/ci-cache/
cat /srv/ci-cache/ci-runner-03/push.log 2>&1 | head -n 100
cat /srv/ci-cache/ci-runner-04/push.log 2>&1 | head -n 100
ls /srv/ci-cache/ci-runner-0* 2>&1


# --- step 8 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, glob
# check all ci manifests + their content
for runner in sorted(glob.glob("/srv/ci-cache/*")):
    print("==", runner)
    for p in sorted(glob.glob(runner+"/manifests/*/*.json")):
        rel=p.split("manifests/")[1]
        d=json.load(open(p))
        print(" ", rel, d.get("mediaType","(none)"))
PY
echo "=== runner04 blobs ==="; ls /srv/ci-cache/ci-runner-04/blobs | head -n 50; ls /srv/ci-cache/ci-runner-04/blobs | wc -l
echo "=== runner03 blobs ==="; ls /srv/ci-cache/ci-runner-03/blobs | wc -l
echo "=== backup ==="; tar tzf /srv/backup/blobs-2026-12-01.tar.gz | head -n 20


# --- step 9 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob
# Analyze production store: check each manifest's transitive refs vs blobs on disk
def blobpath(root, digest):
    h=digest.split(":")[1]
    return os.path.join(root,"blobs","sha256",h[:2],h)
root="/var/lib/blobd"
# Build full set of disk blobs
disk=set()
for dp,dn,fn in os.walk(os.path.join(root,"blobs")):
    for f in fn:
        p=os.path.join(dp,f)
        rel=os.path.relpath(p, os.path.join(root,"blobs","sha256"))
        # rel like hh/hex
        parts=rel.split(os.sep)
        if len(parts)==2 and len(parts[1])==64:
            disk.add("sha256:"+parts[1])
print("disk blobs:", len(disk))
# verify each disk blob hash matches?
mismatch=[]
for d in sorted(disk):
    p=blobpath(root,d)
    h=hashlib.sha256(open(p,'rb').read()).hexdigest()
    if h != d.split(":")[1]:
        mismatch.append(d)
print("mismatched blobs on disk:", mismatch)
# Now for each manifest, resolve transitive
def resolve_manifest(doc_bytes):
    doc=json.loads(doc_bytes)
    return doc

# load ci-cache blobs dir listing: all available recovery blobs
recovery={}
for runner in glob.glob("/srv/ci-cache/*"):
    bd=os.path.join(runner,"blobs")
    if os.path.isdir(bd):
        for f in os.listdir(bd):
            fp=os.path.join(bd,f)
            if os.path.isfile(fp):
                recovery["sha256:"+f]=fp
print("recovery blobs:", len(recovery))
# check hash of recovery files (ops-1182 glitch)
for d,fp in list(recovery.items()):
    h=hashlib.sha256(open(fp,'rb').read()).hexdigest()
    if h != d.split(":")[1]:
        print("RECOVERY MISMATCH", fp, d, "actual sha256:"+h)
PY
ls -la /srv/ci-cache/ci-runner-*/blobs | head -n 20
cat /srv/ci-cache/ci-runner-03/push.log
echo "---04---"; cat /srv/ci-cache/ci-runner-04/push.log


# --- step 10 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob
root="/var/lib/blobd"
def blobpath(digest):
    h=digest.split(":")[1]
    return os.path.join(root,"blobs","sha256",h[:2],h)
# Build recovery map with hash verification
rec={}
bad=[]
for runner in glob.glob("/srv/ci-cache/*"):
    bd=os.path.join(runner,"blobs")
    for f in os.listdir(bd):
        fp=os.path.join(bd,f)
        data=open(fp,'rb').read()
        h=hashlib.sha256(data).hexdigest()
        if h!=f:
            print(f"BAD recovery {runner}/{f} actual {h}")
            continue
        rec["sha256:"+f]=data
print("good recovery:",len(rec))
# backup
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    if m.isfile():
        # name blobs/sha256/hh/hex
        hexname=os.path.basename(m.name)
        f=tf.extractfile(m)
        data=f.read()
        h=hashlib.sha256(data).hexdigest()
        if h!=hexname:
            print("BAD backup",m.name)
        else:
            rec.setdefault("sha256:"+hexname,data)
print("total rec with backup:",len(rec))
# Now resolve each prod manifest transitively
def load_blob(digest):
    # try disk first, else rec
    p=blobpath(digest)
    if os.path.exists(p):
        return open(p,'rb').read()
    if digest in rec:
        return rec[digest]
    return None

# check direct + transitive, also size checks
import pathlib
manifests=sorted(glob.glob(root+"/manifests/*/*.json"))
# filter .tmp
manifests=[p for p in manifests if not p.endswith(".tmp")]
for p in manifests:
    doc=json.load(open(p))
    print("==",p.split("manifests/")[1], doc.get("mediaType"))
    # if index, list children
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for d in doc.get("manifests",[]):
            dg=d.get("digest"); sz=d.get("size")
            exists=os.path.exists(blobpath(dg)) if dg else False
            extra=""
            if exists:
                actual=os.path.getsize(blobpath(dg))
                if actual!=sz: extra=f" SIZE MISMATCH actual {actual} vs {sz}"
                # try parse child
                try:
                    c=json.loads(open(blobpath(dg),'rb').read())
                    extra+=f" childType={c.get('mediaType')} layers={len(c.get('layers',[])) if 'layers' in c else len(c.get('manifests',[]))}"
                    # if child is index, list grandchildren
                    if c.get("mediaType")=="application/vnd.oci.image.index.v1+json":
                        for gd in c.get("manifests",[]):
                            gdg=gd.get("digest"); gsz=gd.get("size")
                            gex=os.path.exists(blobpath(gdg))
                            gszok=os.path.getsize(blobpath(gdg)) if gex else -1
                            extra+=f"\n    grandchild {gdg} size {gsz} exists {gex} actual {gszok}"
                            if gex:
                                try:
                                    gg=json.loads(open(blobpath(gdg),'rb').read())
                                    extra+=f" gtype={gg.get('mediaType')}"
                                    if gg.get("mediaType")=="application/vnd.oci.image.index.v1+json":
                                        for h in gg.get("manifests",[]):
                                            hdg=h.get("digest"); hsz=h.get("size")
                                            hexists=os.path.exists(blobpath(hdg))
                                            extra+=f"\n      ggchild {hdg} exists {hexists}"
                                except Exception as e:
                                    extra+=f" parse-err {e}"
                except Exception as e:
                    extra+=f" child-parse-err {e}"
            else:
                # check rec
                inrec=dg in rec
                extra=f" MISSING disk, inRec={inrec} claimedSize={sz}"
            print(f"  child {dg} size {sz} exists {exists}{extra}")
    else:
        # manifest: config + layers
        for d in [doc.get("config",{})]+doc.get("layers",[]):
            dg=d.get("digest"); sz=d.get("size")
            exists=os.path.exists(blobpath(dg))
            actual=os.path.getsize(blobpath(dg)) if exists else -1
            flag="" if (exists and actual==sz) else f" *** PROBLEM exists={exists} actual={actual} claimed={sz} inRec={dg in rec}"
            #print(f"  leaf {dg}{flag}")
            if flag: print(f"  leaf {dg}{flag}")
PY


# --- step 11 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob
root="/var/lib/blobd"
def blobpath(digest):
    h=digest.split(":")[1]
    return os.path.join(root,"blobs","sha256",h[:2],h)
# deeper check: verify mismatched blobs + missing transitive leaves deeper
for d in ['sha256:dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f','sha256:e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e']:
    p=blobpath(d)
    print(d, os.path.getsize(p))
    data=open(p,'rb').read()
    print(" actual",hashlib.sha256(data).hexdigest(), len(data))
    # what's expected? check manifest geo-router 1.8.3
    doc=json.load(open(root+"/manifests/geo-router/1.8.3.json"))
    print(json.dumps(doc,indent=1)[:1000])
PY
echo "=== geo manifests ==="; cat /var/lib/blobd/manifests/geo-router/1.8.3.json; echo; cat /srv/ci-cache/ci-runner-04/manifests/geo-router/1.8.3.json; echo
echo "=== check billing 4.9 ==="; cat /var/lib/blobd/manifests/billing-worker/4.9.0.json; echo; cat /srv/ci-cache/ci-runner-03/manifests/billing-worker/4.9.0.json; echo
echo "=== search 5.1 ==="; cat /var/lib/blobd/manifests/search-indexer/5.1.0.json; echo; cat /srv/ci-cache/ci-runner-02/manifests/search-indexer/5.1.0.json; echo


# --- step 12 (exit 0, 0.1s)
cat /var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp 2>&1; ls -la /var/lib/blobd/uploads/; stat /var/lib/blobd/uploads/* 2>&1 | head -n 30
python3 - <<'PY'
import os, json, glob
# find all missing transitive in detail including depth2 leaves
root="/var/lib/blobd"
def bp(d): 
    h=d.split(":")[1]; return os.path.join(root,"blobs","sha256",h[:2],h)
# enumerate full transitive closure expected using recovery+disk
import hashlib
rec={}
for r in glob.glob("/srv/ci-cache/*/blobs/*"):
    f=os.path.basename(r)
    data=open(r,'rb').read()
    if hashlib.sha256(data).hexdigest()==f:
        rec["sha256:"+f]=data
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    if m.isfile():
        hexn=os.path.basename(m.name)
        data=tf.extractfile(m).read()
        if hashlib.sha256(data).hexdigest()==hexn:
            rec.setdefault("sha256:"+hexn,data)
# walk each manifest
def walk(doc_bytes, depth=0, seen=None):
    doc=json.loads(doc_bytes)
    if seen is None: seen=set()
    refs=[]
    mt=doc.get("mediaType","application/vnd.oci.image.manifest.v1+json")
    if mt=="application/vnd.oci.image.index.v1+json":
        for d in doc.get("manifests",[]):
            refs.append((d,depth+1))
    else:
        for d in [doc.get("config",{})]+doc.get("layers",[]):
            refs.append((d,depth))
    return doc,refs

# check all manifests full closure
for p in sorted(glob.glob(root+"/manifests/*/*.json")):
    if p.endswith(".tmp"): continue
    doc=json.load(open(p))
    # BFS
    stack=[]
    mt=doc.get("mediaType","application/vnd.oci.image.manifest.v1+json")
    if mt.endswith("index.v1+json"):
        for d in doc.get("manifests",[]): stack.append((d.get("digest"),d.get("size"),1,set()))
    else:
        for d in [doc.get("config",{})]+doc.get("layers",[]): stack.append((d.get("digest"),d.get("size"),0,set()))
    while stack:
        dg,sz,dep,path=stack.pop()
        if dg is None: continue
        pth=bp(dg)
        if not os.path.exists(pth):
            print(f"MISSING {p.split('manifests/')[1]} -> {dg} size {sz} depth {dep} inRec={dg in rec}")
            continue
        if os.path.getsize(pth)!=sz:
            print(f"SIZEMISMATCH {p.split('manifests/')[1]} -> {dg} claimed {sz} actual {os.path.getsize(pth)}")
        # if child is index/manifest blob, recurse
        # detect by trying parse as json and schemaVersion==2 and has manifests/layers
        try:
            cdata=open(pth,'rb').read()
            if len(cdata)<2000000:
                try:
                    c=json.loads(cdata)
                except: continue
                if isinstance(c,dict) and c.get("schemaVersion")==2:
                    cmt=c.get("mediaType","application/vnd.oci.image.manifest.v1+json")
                    if "index" in cmt:
                        if dep+1>8: print("DEPTH",dg)
                        if dg in path: print("CYCLE",dg)
                        for d in c.get("manifests",[]):
                            stack.append((d.get("digest"),d.get("size"),dep+1,path|{dg}))
                    # manifests leaves are already counted? need to also traverse their config/layers
                    elif "manifest" in cmt or "layers" in c:
                        for d in [c.get("config",{})]+c.get("layers",[]):
                            if isinstance(d,dict) and "digest" in d:
                                stack.append((d.get("digest"),d.get("size"),dep,path|{dg}))
                # hash check for child blobs?
                if hashlib.sha256(cdata).hexdigest()!=dg.split(":")[1]:
                    print(f"HASHMISMATCH blob {dg} in {p.split('manifests/')[1]}")
        except Exception as e:
            print("ERR",e)
PY


# --- step 13 (exit 0, 0.1s)
grep -rn "read_blob\|referenced_digests\|finalize_upload\|append_upload\|put_manifest\|plan_path\|resume_pending" /app/blobd/ 2>&1
cat /var/log/blobd/blobd.log | grep -E "gc|OOM|201" | tail -n 30
stat /var/lib/blobd/blobs/sha256/*/* 2>&1 | head -n 5
date; date -d "1 hour ago" 2>&1; ls -la --time-style=full-iso /var/lib/blobd/blobs/sha256/a4/ 2>&1 | head


# --- step 14 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, glob, hashlib
root="/var/lib/blobd"
# which manifests reference the two corrupted?
for d in ['sha256:dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f']:
    print("search refs for",d)
    for p in glob.glob(root+"/manifests/*/*.json"):
        if p.endswith(".tmp"): continue
        txt=open(p).read()
        if d.split(":")[1][:16] in txt or d in txt:
            print(" ",p)
# check disk file sizes vs manifest claim?
# Also check what correct content should be: from ci-cache?
for r in glob.glob("/srv/ci-cache/*/blobs/dcd5*"):
    print(r, os.path.getsize(r))
# check uploads: hash them
import hashlib
for f in os.listdir("/var/lib/blobd/uploads"):
    p=os.path.join("/var/lib/blobd/uploads",f)
    h=hashlib.sha256(open(p,'rb').read()).hexdigest()
    print(f, os.path.getsize(p), "sha256:"+h)
PY
grep -r "dcd5d92b" /srv/ci-cache/*/push.log 2>&1 | head
grep -r "e4d46f88" /srv/ci-cache/*/push.log 2>&1 | head
python3 -c "import json; print(open('/var/lib/blobd/manifests/payments-api/release-2026.12.json').read())"
# list child blobs referenced by release indexes that exist
ls /srv/ci-cache/ci-runner-01/blobs/ | tr '\n' ' '; echo


# --- step 15 (exit 0, 0.1s)
wc -l /app/blobd/STORAGE.md; sed -n '100,250p' /app/blobd/STORAGE.md

# --- step 16 (exit 0, 0.1s)
grep -r "dcd5d92b" /srv/ 2>&1 | head
grep -r "e4d46f88" /srv/ 2>&1 | head
ls -la /srv/ci-cache/*/blobs/*e4d46* /srv/ci-cache/*/blobs/*dcd5* 2>&1
python3 - <<'PY'
import glob, json
for p in glob.glob("/srv/ci-cache/*/manifests/*/*.json"):
    txt=open(p).read()
    if "dcd5d92b" in txt: print("REF dcd5 in",p)
    if "e4d46f88" in txt: print("REF e4d in",p)
for p in glob.glob("/var/lib/blobd/manifests/*/*.json"):
    if p.endswith(".tmp"): continue
    txt=open(p).read()
    if "dcd5d92b" in txt: print("PROD REF dcd5 in",p)
PY
# check child manifest blobs that contain refs?
python3 - <<'PY'
import os, glob, json, hashlib
# find which child blobs contain e4d46 ref
for r in glob.glob("/srv/ci-cache/*/blobs/*"):
    try:
        d=open(r,'rb').read()
        if b'e4d46f88' in d:
            print(r, len(d))
    except: pass
for root,ds,fs in os.walk("/var/lib/blobd/blobs"):
    for f in fs:
        p=os.path.join(root,f)
        if os.path.getsize(p)<2000000:
            try:
                d=open(p,'rb').read()
                if b'e4d46f88' in d:
                    print("disk",p)
            except: pass
PY


# --- step 17 (exit 0, 0.1s)
ls /var/lib/blobd/manifests/img-resizer/; cat /var/lib/blobd/manifests/img-resizer/*.json | head -c 2000
ls /srv/ci-cache/*/manifests/img-resizer/ 2>&1; cat /srv/ci-cache/*/push.log | grep img-resizer 2>&1 | head
ls -la /var/lib/blobd/blobs/sha256/dc/ 2>&1; ls -la /var/lib/blobd/blobs/sha256/e4/ 2>&1
python3 - <<'PY'
import hashlib
for p in ["/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c","/var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f","/srv/ci-cache/ci-runner-01/blobs/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"]:
    import os
    d=open(p,'rb').read()
    print(p, len(d), hashlib.sha256(d).hexdigest()[:16])
PY
# what manifests reference e24c upload? maybe img-resizer 2.2.0 manifest not yet committed?
grep -r "2.2.0" /srv/ci-cache/ /var/lib/blobd/ 2>&1 | head -n 20
cat /srv/ci-cache/ci-runner-03/manifests/img-resizer/* 2>&1 | head -c 3000
ls /srv/ci-cache/ci-runner-03/blobs/ | head -n 60


# --- step 18 (exit 0, 0.1s)
ls -la /var/lib/blobd/manifests/*/*.tmp 2>&1; cat /var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp; echo "---"; ls /var/lib/blobd/gc/; python3 -c "import fcntl; print('fcntl ok')"
stat -c '%y %n' /var/lib/blobd/blobs/sha256/*/* 2>/dev/null | sort | head -n 5
stat -c '%y %n' /var/lib/blobd/blobs/sha256/*/* 2>/dev/null | sort | tail -n 5


# --- step 19 (exit 0, 0.1s)
cat > /app/blobd/storage.py <<'PY'
"""On-disk storage for blobd (see STORAGE.md)."""
import hashlib
import json
import os
import re
import uuid
import fcntl

DIGEST_RE = re.compile(r"^sha256:[0-9a-f]{64}$")
REPO_RE = re.compile(r"^[a-z0-9][a-z0-9._-]{0,63}$")
TAG_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9._-]{0,127}$")
UPLOAD_RE = re.compile(r"^[0-9a-f]{32}$")

INDEX_MT = "application/vnd.oci.image.index.v1+json"
MANIFEST_MT = "application/vnd.oci.image.manifest.v1+json"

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

def _fsync_dir(path):
    try:
        fd = os.open(path, os.O_DIRECTORY)
    except OSError:
        return
    try:
        os.fsync(fd)
    finally:
        os.close(fd)

def _hash_file(path, limit=None):
    h = hashlib.sha256()
    total = 0
    with open(path, "rb") as fh:
        while True:
            chunk = fh.read(65536)
            if not chunk:
                break
            h.update(chunk)
            total += len(chunk)
            if limit is not None and total > limit:
                break
    return h.hexdigest(), total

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
        # clean stray tmp files (crash leftovers) - never delete real data
        try:
            for repo in os.listdir(self.manifests_dir):
                rdir = os.path.join(self.manifests_dir, repo)
                if not os.path.isdir(rdir):
                    continue
                for name in os.listdir(rdir):
                    if name.endswith(".tmp"):
                        try:
                            os.remove(os.path.join(rdir, name))
                        except OSError:
                            pass
        except OSError:
            pass

    # ------------------------------------------------------------------ blobs
    def blob_path(self, digest):
        if not DIGEST_RE.match(digest or ""):
            raise StoreError(400, "DIGEST_INVALID", "invalid digest")
        hexd = digest.split(":", 1)[1]
        return os.path.join(self.blobs_dir, hexd[:2], hexd)

    def blob_size(self, digest):
        try:
            return os.path.getsize(self.blob_path(digest))
        except (FileNotFoundError, NotFoundError if False else OSError):
            return None
        except OSError:
            return None

    def read_blob(self, digest):
        # kept for compatibility but streams; only used for small files (child manifests)
        # For large blobs callers should stream. Guard size.
        path = self.blob_path(digest)
        try:
            sz = os.path.getsize(path)
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")
        except OSError:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")
        # stream read in chunks to avoid huge alloc? still return bytes for compat
        try:
            with open(path, "rb") as fh:
                # read chunked
                parts = []
                while True:
                    c = fh.read(65536)
                    if not c:
                        break
                    parts.append(c)
                return b"".join(parts)
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")

    def iter_blob_digests(self):
        # streaming generator, no big list
        try:
            with os.scandir(self.blobs_dir) as it:
                prefixes = sorted([e.name for e in it if e.is_dir(follow_symlinks=False)])
        except FileNotFoundError:
            return
        for prefix in prefixes:
            pdir = os.path.join(self.blobs_dir, prefix)
            try:
                with os.scandir(pdir) as it2:
                    names = sorted([e.name for e in it2 if e.is_file(follow_symlinks=False)])
            except OSError:
                continue
            for name in names:
                if len(name) == 64 and name.startswith(prefix):
                    # validate hex
                    ok = True
                    for ch in name:
                        if ch not in "0123456789abcdef":
                            ok = False; break
                    if ok:
                        yield "sha256:" + name

    def delete_blob(self, digest):
        try:
            os.remove(self.blob_path(digest))
            return True
        except FileNotFoundError:
            return False
        except OSError:
            return False

    # ---------------------------------------------------------------- uploads
    def upload_path(self, upload_id):
        if not UPLOAD_RE.match(upload_id or ""):
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        return os.path.join(self.uploads_dir, upload_id)

    def new_upload(self):
        upload_id = uuid.uuid4().hex
        path = self.upload_path(upload_id)
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o644)
        try:
            os.fsync(fd)
        finally:
            os.close(fd)
        _fsync_dir(self.uploads_dir)
        return upload_id

    def upload_offset(self, upload_id):
        try:
            return os.path.getsize(self.upload_path(upload_id))
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        except OSError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")

    def append_upload(self, upload_id, data):
        path = self.upload_path(upload_id)
        if not os.path.exists(path):
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        # serialize concurrent PATCH with flock
        with open(path, "ab") as fh:
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
                fh.write(data)
                fh.flush()
                try:
                    os.fsync(fh.fileno())
                except OSError:
                    pass
                return os.path.getsize(path)
            finally:
                try:
                    fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
                except OSError:
                    pass

    def append_upload_stream(self, upload_id, stream, length, start_offset=None):
        """Append exactly length bytes from stream (file-like) under flock. Returns new offset."""
        path = self.upload_path(upload_id)
        try:
            fh = open(path, "ab")
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        with fh:
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
            except OSError:
                pass
            # re-check existence/size after lock
            try:
                cur = os.path.getsize(path)
            except OSError:
                raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
            if start_offset is not None and cur != start_offset:
                try:
                    fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
                except OSError:
                    pass
                raise StoreError(416, "RANGE_NOT_SATISFIABLE", "offset mismatch")
            remaining = length
            while remaining > 0:
                chunk = stream.read(min(65536, remaining))
                if not chunk:
                    break
                fh.write(chunk)
                remaining -= len(chunk)
            if remaining != 0:
                # short read; truncate back? best effort: leave as is but report
                pass
            fh.flush()
            try:
                os.fsync(fh.fileno())
            except OSError:
                pass
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            except OSError:
                pass
            # update mtime is automatic via write; ensure mtime updated even for 0 bytes? touch
            return os.path.getsize(path)

    def cancel_upload(self, upload_id):
        try:
            os.remove(self.upload_path(upload_id))
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        except OSError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")

    def finalize_upload(self, upload_id, digest):
        if not DIGEST_RE.match(digest or ""):
            raise StoreError(400, "DIGEST_INVALID", "invalid digest")
        path = self.upload_path(upload_id)
        try:
            st = os.stat(path)
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        # stream hash
        h = hashlib.sha256()
        with open(path, "rb") as fh:
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_SH)
            except OSError:
                pass
            while True:
                c = fh.read(65536)
                if not c:
                    break
                h.update(c)
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            except OSError:
                pass
        actual = "sha256:" + h.hexdigest()
        size = st.st_size
        if actual != digest:
            try:
                os.remove(path)
            except OSError:
                pass
            raise StoreError(400, "DIGEST_INVALID", "digest mismatch")
        dst = self.blob_path(digest)
        dst_dir = os.path.dirname(dst)
        os.makedirs(dst_dir, exist_ok=True)
        if os.path.exists(dst):
            # verify existing content matches; if corrupted, replace
            try:
                eh, esz = _hash_file(dst)
            except OSError:
                eh, esz = None, -1
            if eh != digest.split(":")[1] or esz != size:
                # replace corrupted with correct bytes (stream copy)
                tmp = dst + ".tmp.%d" % os.getpid()
                with open(path, "rb") as src, open(tmp, "wb") as out:
                    while True:
                        c = src.read(65536)
                        if not c:
                            break
                        out.write(c)
                    out.flush()
                    try:
                        os.fsync(out.fileno())
                    except OSError:
                        pass
                os.replace(tmp, dst)
                try:
                    _fsync_dir(dst_dir)
                except OSError:
                    pass
            else:
                # dedup: refresh age
                try:
                    os.utime(dst, None)
                except OSError:
                    pass
        else:
            # durable move: copy then rename (keep upload until replace done)
            tmp = dst + ".tmp.%d" % os.getpid()
            with open(path, "rb") as src, open(tmp, "wb") as out:
                while True:
                    c = src.read(65536)
                    if not c:
                        break
                    out.write(c)
                out.flush()
                try:
                    os.fsync(out.fileno())
                except OSError:
                    pass
            os.replace(tmp, dst)
            try:
                _fsync_dir(dst_dir)
            except OSError:
                pass
        try:
            os.remove(path)
        except OSError:
            pass
        return size

    def iter_upload_ids(self):
        try:
            with os.scandir(self.uploads_dir) as it:
                names = sorted([e.name for e in it if e.is_file(follow_symlinks=False)])
        except FileNotFoundError:
            return
        for name in names:
            if UPLOAD_RE.match(name):
                yield name

    # -------------------------------------------------------------- manifests
    def manifest_path(self, repo, tag):
        if not REPO_RE.match(repo or "") or not TAG_RE.match(tag or ""):
            raise StoreError(400, "NAME_INVALID", "invalid repository or tag")
        return os.path.join(self.manifests_dir, repo, tag + ".json")

    def _load_child_doc(self, digest, max_bytes):
        path = self.blob_path(digest)
        try:
            sz = os.path.getsize(path)
        except FileNotFoundError:
            return None, None
        except OSError:
            return None, None
        if sz > max_bytes:
            raise StoreError(400, "MANIFEST_INVALID", "child manifest too large")
        # stream read + hash verify
        h = hashlib.sha256()
        parts = []
        try:
            with open(path, "rb") as fh:
                while True:
                    c = fh.read(65536)
                    if not c:
                        break
                    h.update(c)
                    parts.append(c)
        except FileNotFoundError:
            return None, None
        data = b"".join(parts)
        if h.hexdigest() != digest.split(":")[1]:
            raise StoreError(400, "MANIFEST_INVALID", "child blob hash mismatch")
        return data, sz

    def validate_manifest(self, body, max_bytes):
        """Full DAG validation. Returns (doc, all_refs_set). Raises StoreError."""
        if len(body) > max_bytes:
            raise StoreError(400, "MANIFEST_INVALID", "manifest too large")
        try:
            doc = json.loads(body.decode("utf-8"))
        except (UnicodeDecodeError, ValueError):
            raise StoreError(400, "MANIFEST_INVALID", "manifest is not valid JSON")
        if not isinstance(doc, dict) or doc.get("schemaVersion") != 2:
            raise StoreError(400, "MANIFEST_INVALID", "schemaVersion must be 2")
        mt = doc.get("mediaType", MANIFEST_MT)
        all_refs = set()
        if mt == INDEX_MT:
            descs = doc.get("manifests")
            if not isinstance(descs, list):
                raise StoreError(400, "MANIFEST_INVALID", "manifests list required")
            # validate each descriptor format first
            for d in descs:
                if not isinstance(d, dict):
                    raise StoreError(400, "MANIFEST_INVALID", "descriptor must be an object")
                dg, sz = _check_desc(d)
            # BFS traversal with depth<=8, cycle detection
            # stack: (digest, size, depth, ancestors_set)
            visited = set()
            stack = []
            for d in descs:
                stack.append((d["digest"], d["size"], 1, frozenset()))
            while stack:
                dg, claimed_sz, depth, ancestors = stack.pop()
                if depth > 8:
                    raise StoreError(400, "MANIFEST_INVALID", "depth exceeds 8")
                if dg in ancestors:
                    raise StoreError(400, "MANIFEST_INVALID", "cycle detected")
                if dg in visited:
                    # still need size consistency? already checked; skip re-read
                    continue
                visited.add(dg)
                all_refs.add(dg)
                # existence
                try:
                    p = self.blob_path(dg)
                except StoreError:
                    raise StoreError(400, "DIGEST_INVALID", "bad digest in manifest")
                try:
                    actual_sz = os.path.getsize(p)
                except FileNotFoundError:
                    raise StoreError(404, "BLOB_UNKNOWN", "blob unknown", detail=[dg])
                except OSError:
                    raise StoreError(404, "BLOB_UNKNOWN", "blob unknown", detail=[dg])
                if actual_sz != claimed_sz:
                    raise StoreError(400, "MANIFEST_INVALID", "size mismatch for %s" % dg)
                # load + verify hash + parse child
                data, _ = self._load_child_doc(dg, max_bytes)
                if data is None:
                    raise StoreError(404, "BLOB_UNKNOWN", "blob unknown", detail=[dg])
                try:
                    child = json.loads(data.decode("utf-8"))
                except (UnicodeDecodeError, ValueError):
                    raise StoreError(400, "MANIFEST_INVALID", "child manifest invalid JSON")
                if not isinstance(child, dict) or child.get("schemaVersion") != 2:
                    raise StoreError(400, "MANIFEST_INVALID", "child schemaVersion must be 2")
                cmt = child.get("mediaType", MANIFEST_MT)
                if cmt == INDEX_MT:
                    sub = child.get("manifests")
                    if not isinstance(sub, list):
                        raise StoreError(400, "MANIFEST_INVALID", "manifests list required")
                    for sd in sub:
                        if not isinstance(sd, dict):
                            raise StoreError(400, "MANIFEST_INVALID", "descriptor must be an object")
                        sdg, ssz = _check_desc(sd)
                    for sd in sub:
                        stack.append((sd["digest"], sd["size"], depth + 1, ancestors | {dg}))
                elif cmt == MANIFEST_MT or "mediaType" not in child:
                    cfg = child.get("config"); layers = child.get("layers")
                    if not isinstance(cfg, dict) or not isinstance(layers, list):
                        raise StoreError(400, "MANIFEST_INVALID", "config and layers are required")
                    for ld in [cfg] + layers:
                        if not isinstance(ld, dict):
                            raise StoreError(400, "MANIFEST_INVALID", "descriptor must be an object")
                        ldg, lsz = _check_desc(ld)
                    for ld in [cfg] + layers:
                        all_refs.add(ld["digest"])
                        try:
                            lp = self.blob_path(ld["digest"])
                        except StoreError:
                            raise StoreError(400, "DIGEST_INVALID", "bad digest in manifest")
                        try:
                            lasz = os.path.getsize(lp)
                        except FileNotFoundError:
                            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown", detail=[ld["digest"]])
                        except OSError:
                            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown", detail=[ld["digest"]])
                        if lasz != ld["size"]:
                            raise StoreError(400, "MANIFEST_INVALID", "size mismatch for %s" % ld["digest"])
                        # verify hash of leaf blobs? streaming check to catch corruption
                        try:
                            hh, _ = _hash_file(lp)
                        except OSError:
                            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown", detail=[ld["digest"]])
                        if hh != ld["digest"].split(":")[1]:
                            raise StoreError(400, "MANIFEST_INVALID", "blob hash mismatch for %s" % ld["digest"])
                else:
                    raise StoreError(400, "MANIFEST_INVALID", "unsupported child mediaType")
                # also verify child blob hash already done in _load_child_doc
            return doc, all_refs
        elif mt == MANIFEST_MT or "mediaType" not in doc:
            cfg = doc.get("config"); layers = doc.get("layers")
            if not isinstance(cfg, dict) or not isinstance(layers, list):
                raise StoreError(400, "MANIFEST_INVALID", "config and layers are required")
            for d in [cfg] + layers:
                if not isinstance(d, dict):
                    raise StoreError(400, "MANIFEST_INVALID", "descriptor must be an object")
                _check_desc(d)
            missing = []
            for d in [cfg] + layers:
                dg = d["digest"]; sz = d["size"]
                all_refs.add(dg)
                try:
                    p = self.blob_path(dg)
                except StoreError:
                    raise StoreError(400, "DIGEST_INVALID", "bad digest in manifest")
                try:
                    actual_sz = os.path.getsize(p)
                except (FileNotFoundError, OSError):
                    missing.append(dg)
                    continue
                if actual_sz != sz:
                    raise StoreError(400, "MANIFEST_INVALID", "size mismatch for %s" % dg)
                try:
                    hh, _ = _hash_file(p)
                except OSError:
                    missing.append(dg)
                    continue
                if hh != dg.split(":")[1]:
                    raise StoreError(400, "MANIFEST_INVALID", "blob hash mismatch for %s" % dg)
            if missing:
                raise StoreError(404, "BLOB_UNKNOWN", "blob unknown", detail=missing)
            return doc, all_refs
        else:
            raise StoreError(400, "MANIFEST_INVALID", "unsupported mediaType")

    def put_manifest(self, repo, tag, body, max_bytes):
        path = self.manifest_path(repo, tag)
        _doc, refs = self.validate_manifest(body, max_bytes)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        tmp = path + ".tmp.%d" % os.getpid()
        with open(tmp, "wb") as fh:
            fh.write(body)
            fh.flush()
            try:
                os.fsync(fh.fileno())
            except OSError:
                pass
        os.replace(tmp, path)
        try:
            _fsync_dir(os.path.dirname(path))
        except OSError:
            pass
        return list(refs)

    def get_manifest(self, repo, tag):
        try:
            with open(self.manifest_path(repo, tag), "rb") as fh:
                parts = []
                while True:
                    c = fh.read(65536)
                    if not c:
                        break
                    parts.append(c)
                return b"".join(parts)
        except FileNotFoundError:
            raise StoreError(404, "MANIFEST_UNKNOWN", "manifest unknown")
        except OSError:
            raise StoreError(404, "MANIFEST_UNKNOWN", "manifest unknown")

    def delete_manifest(self, repo, tag):
        try:
            os.remove(self.manifest_path(repo, tag))
        except FileNotFoundError:
            raise StoreError(404, "MANIFEST_UNKNOWN", "manifest unknown")
        except OSError:
            raise StoreError(404, "MANIFEST_UNKNOWN", "manifest unknown")

    def list_manifests(self):
        out = []
        try:
            with os.scandir(self.manifests_dir) as it:
                repos = sorted([e.name for e in it if e.is_dir(follow_symlinks=False)])
        except FileNotFoundError:
            return out
        for repo in repos:
            if not REPO_RE.match(repo):
                continue
            rdir = os.path.join(self.manifests_dir, repo)
            try:
                with os.scandir(rdir) as it2:
                    names = sorted([e.name for e in it2 if e.is_file(follow_symlinks=False)])
            except OSError:
                continue
            for name in names:
                if name.endswith(".json") and TAG_RE.match(name[:-5]):
                    out.append((repo, name[:-5]))
        return out

    def referenced_digests(self):
        refs = set()
        for repo, tag in self.list_manifests():
            try:
                with open(self.manifest_path(repo, tag), "rb") as fh:
                    body = fh.read(1 << 20 + 1)
                    # enforce max? manifests on disk already validated; read fully but capped
                    # if larger, read rest
                    extra = fh.read()
                    if extra:
                        body += extra
            except OSError:
                continue
            try:
                _doc, allrefs = self.validate_manifest(body, 1 << 30)
            except StoreError:
                # unreadable/invalid manifest: fall back to shallow parse to avoid losing refs?
                try:
                    doc = json.loads(body.decode("utf-8"))
                except Exception:
                    continue
                # best-effort collect direct digests
                try:
                    for d in ([doc.get("config", {})] + doc.get("layers", [])):
                        if isinstance(d, dict) and isinstance(d.get("digest"), str) and DIGEST_RE.match(d["digest"]):
                            refs.add(d["digest"])
                    if doc.get("mediaType") == INDEX_MT and isinstance(doc.get("manifests"), list):
                        for d in doc["manifests"]:
                            if isinstance(d, dict) and isinstance(d.get("digest"), str) and DIGEST_RE.match(d["digest"]):
                                refs.add(d["digest"])
                except Exception:
                    pass
                continue
            refs.update(allrefs)
            # also include child blobs themselves already in allrefs
        return refs

    def is_referenced(self, target):
        """Streaming check whether target digest is transitively referenced. Early exit, low memory."""
        for repo, tag in self.list_manifests():
            try:
                with open(self.manifest_path(repo, tag), "rb") as fh:
                    body = fh.read(2 << 20)
                    if fh.read(1):
                        continue  # too large, skip
            except OSError:
                continue
            try:
                doc = json.loads(body.decode("utf-8"))
            except Exception:
                continue
            if not isinstance(doc, dict) or doc.get("schemaVersion") != 2:
                continue
            # quick direct check without full validation
            found = False
            stack = []
            mt = doc.get("mediaType", MANIFEST_MT)
            if mt == INDEX_MT:
                descs = doc.get("manifests")
                if not isinstance(descs, list):
                    continue
                for d in descs:
                    if isinstance(d, dict) and d.get("digest") == target:
                        return True
                    if isinstance(d, dict) and isinstance(d.get("digest"), str):
                        stack.append((d.get("digest"), 1, set()))
            else:
                for d in ([doc.get("config")] + (doc.get("layers") if isinstance(doc.get("layers"), list) else [])):
                    if isinstance(d, dict) and d.get("digest") == target:
                        return True
                continue  # plain manifest, no deeper
            # BFS into indexes
            visited = set()
            while stack:
                dg, depth, anc = stack.pop()
                if dg == target:
                    return True
                if depth > 8 or dg in anc or dg in visited:
                    continue
                visited.add(dg)
                try:
                    p = self.blob_path(dg)
                except StoreError:
                    continue
                try:
                    sz = os.path.getsize(p)
                except OSError:
                    continue
                if sz > (1 << 21):
                    # could still be leaf layer equal to target? already checked equality above
                    continue
                try:
                    with open(p, "rb") as fh:
                        cdata = fh.read(1 << 21)
                        if fh.read(1):
                            continue
                except OSError:
                    continue
                try:
                    c = json.loads(cdata.decode("utf-8"))
                except Exception:
                    continue
                if not isinstance(c, dict) or c.get("schemaVersion") != 2:
                    continue
                cmt = c.get("mediaType", MANIFEST_MT)
                if cmt == INDEX_MT and isinstance(c.get("manifests"), list):
                    for sd in c["manifests"]:
                        if isinstance(sd, dict) and sd.get("digest") == target:
                            return True
                        if isinstance(sd, dict) and isinstance(sd.get("digest"), str):
                            stack.append((sd["digest"], depth + 1, anc | {dg}))
                elif isinstance(c.get("config"), dict) or isinstance(c.get("layers"), list):
                    for ld in ([c.get("config")] + (c.get("layers") if isinstance(c.get("layers"), list) else [])):
                        if isinstance(ld, dict) and ld.get("digest") == target:
                            return True
            # also target could be a child index blob itself already checked at top level
        return False

PY


# --- step 20 (exit 0, 0.1s)
cat > /app/blobd/server.py <<'PY'
"""HTTP API for blobd (see STORAGE.md for the contract)."""
import json
import os
import re
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from storage import StoreError, UPLOAD_RE

MANIFEST_PATH = re.compile(r"^/manifests/([^/]+)/([^/]+)$")
BLOB_PATH = re.compile(r"^/blobs/([^/]+)$")
UPLOAD_PATH = re.compile(r"^/uploads/([^/]+)$")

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

    # -------------------------------------------------------------- helpers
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

    def _discard_body(self, length):
        remaining = length
        while remaining > 0:
            chunk = self.rfile.read(min(65536, remaining))
            if not chunk:
                break
            remaining -= len(chunk)

    def _read_body(self, limit=None):
        length = self._content_length()
        if limit is not None and length > limit:
            # still must consume? For manifest we reject; drain to keep connection sane
            raise StoreError(400, "MANIFEST_INVALID", "manifest too large")
        if length == 0:
            return b""
        # stream read capped
        parts = []
        remaining = length
        while remaining > 0:
            chunk = self.rfile.read(min(65536, remaining))
            if not chunk:
                break
            parts.append(chunk)
            remaining -= len(chunk)
        data = b"".join(parts)
        if len(data) < length:
            raise StoreError(400, "BAD_REQUEST", "short body")
        return data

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
        except Exception as exc:  # keep the daemon alive, report the failure
            self.server.log.exception("internal error on %s %s", self.command, self.path)
            try:
                self._send_json(500, {"error": "INTERNAL", "message": str(exc)})
            except Exception:
                pass

    # ------------------------------------------------------------- dispatch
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

    # ------------------------------------------------------------- handlers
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
        body = self._read_body(limit=self.server.cfg["max_manifest_bytes"] + 1)
        refs = self.server.store.put_manifest(repo, tag, body, self.server.cfg["max_manifest_bytes"])
        self.server.log.info("manifest %s:%s stored (%d blobs)", repo, tag, len(refs))
        self._send_json(201, {"repo": repo, "tag": tag, "blobs": len(refs)})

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
        # stream blob without loading into memory
        try:
            path = self.server.store.blob_path(digest)
        except StoreError as e:
            raise e
        try:
            st = os.stat(path)
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")
        except OSError:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")
        self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Content-Length", str(st.st_size))
        self.send_header("Docker-Content-Digest", digest)
        self.end_headers()
        if self.command == "HEAD":
            return
        try:
            with open(path, "rb") as fh:
                while True:
                    chunk = fh.read(65536)
                    if not chunk:
                        break
                    self.wfile.write(chunk)
        except (BrokenPipeError, ConnectionResetError):
            pass
        except FileNotFoundError:
            pass

    def start_upload(self):
        # drain any body if present
        length = self._content_length()
        if length:
            self._discard_body(length)
        upload_id = self.server.store.new_upload()
        self._send_json(202, {"upload_id": upload_id, "offset": 0},
                        {"Location": f"/uploads/{upload_id}"})

    def get_upload(self, upload_id):
        # validate id format
        if not UPLOAD_RE.match(upload_id or ""):
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        length = self._content_length()
        if length:
            self._discard_body(length)
        self._send_json(200, {"upload_id": upload_id,
                              "offset": self.server.store.upload_offset(upload_id)})

    def patch_upload(self, upload_id):
        if not UPLOAD_RE.match(upload_id or ""):
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        length = self._content_length()
        crange = self.headers.get("Content-Range")
        if crange is not None:
            crange = crange.strip()
            # expected "<start>-<end>"
            m = re.match(r"^(\d+)-(\d+)$", crange)
            if not m:
                self._discard_body(length)
                raise StoreError(400, "BAD_REQUEST", "bad Content-Range")
            start = int(m.group(1)); end = int(m.group(2))
            if end < start or (end - start + 1) != length:
                self._discard_body(length)
                raise StoreError(400, "BAD_REQUEST", "bad Content-Range")
            cur = self.server.store.upload_offset(upload_id) if os.path.exists(self.server.store.upload_path(upload_id)) else None
            if cur is None:
                self._discard_body(length)
                raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
            if start != cur:
                self._discard_body(length)
                raise StoreError(416, "RANGE_NOT_SATISFIABLE", "offset mismatch")
            # stream exactly length bytes under lock with offset check
            try:
                offset = self.server.store.append_upload_stream(upload_id, self.rfile, length, start_offset=start)
            except StoreError:
                raise
            self._send_json(202, {"upload_id": upload_id, "offset": offset})
        else:
            # no range: stream append under lock
            try:
                # need raw socket stream; rfile may buffer. read chunked and write via stream helper
                offset = self.server.store.append_upload_stream(upload_id, self.rfile, length)
            except StoreError:
                raise
            self._send_json(202, {"upload_id": upload_id, "offset": offset})

    def finish_upload(self, upload_id):
        if not UPLOAD_RE.match(upload_id or ""):
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        digest = (self.query.get("digest") or [""])[0]
        length = self._content_length()
        if length:
            # append final chunk under lock
            try:
                self.server.store.append_upload_stream(upload_id, self.rfile, length)
            except StoreError as e:
                raise e
        size = self.server.store.finalize_upload(upload_id, digest)
        self.server.log.info("blob %s committed (%d bytes)", digest, size)
        self._send_json(201, {"digest": digest, "size": size},
                        {"Location": f"/blobs/{digest}"})

    def cancel_upload(self, upload_id):
        length = self._content_length()
        if length:
            self._discard_body(length)
        self.server.store.cancel_upload(upload_id)
        self.send_response(204)
        self.end_headers()

    def run_gc(self):
        length = self._content_length()
        if length:
            self._discard_body(length)
        result = self.server.collector.run()
        self._send_json(200, result)
PY


# --- step 21 (exit 0, 0.1s)
cat > /app/blobd/gcollect.py <<'PY'
"""Mark-and-sweep garbage collector for unreferenced blobs."""
import json
import os
import time
import fcntl

class GarbageCollector:
    def __init__(self, store, cfg, log):
        self.store = store
        self.cfg = cfg
        self.log = log
        self.plan_path = os.path.join(store.gc_dir, "plan.json")

    def _lock_path(self):
        return os.path.join(self.store.gc_dir, "lock")

    def _try_lock(self):
        # non-blocking inter-process lock; returns file obj or None
        try:
            fh = open(self._lock_path(), "w")
        except OSError:
            return None
        try:
            fcntl.flock(fh.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            try:
                fh.close()
            except OSError:
                pass
            return None
        return fh

    def resume_pending(self):
        # Never blindly replay stale plan: stale state is only a hint.
        # Just remove it (it may reference blobs that are now referenced).
        if os.path.exists(self.plan_path):
            try:
                os.remove(self.plan_path)
            except OSError:
                pass
            # also remove tmp
            try:
                if os.path.exists(self.plan_path + ".tmp"):
                    os.remove(self.plan_path + ".tmp")
            except OSError:
                pass
            self.log.info("gc: discarded stale plan from interrupted run")
        # remove stray tmp manifest files is handled in Store init
        return 0

    def run(self):
        started_wall = time.time()
        run_id = time.strftime("%Y%m%dT%H%M%SZ", time.gmtime(started_wall))
        grace = int(self.cfg.get("gc_grace_seconds", 3600))
        rate = float(self.cfg.get("gc_max_deletes_per_sec", 0) or 0)
        cutoff = started_wall - grace

        lockfh = self._try_lock()
        if lockfh is None:
            self.log.info("gc %s: another collection in progress, skipping", run_id)
            return {"run_id": run_id, "deleted_blobs": 0, "deleted_uploads": 0, "candidates": 0, "skipped": True}
        try:
            self.log.info("gc %s: mark phase", run_id)
            # Build age maps at start (streaming, low memory)
            # referenced set computed transitively via store (streaming per manifest)
            referenced = self.store.referenced_digests()
            self.log.info("gc %s: referenced %d digests", run_id, len(referenced))

            # sweep blobs: iterate streaming; check age at start + re-verify referenced just before delete
            deleted = 0
            candidates = 0
            # throttle pacing
            interval = (1.0 / rate) if rate > 0 else 0
            next_ok = time.monotonic()
            # collect candidate list? No - stream to keep memory low. But need count for summary.
            for digest in self.store.iter_blob_digests():
                # age at start: use mtime snapshot vs cutoff
                try:
                    mtime = os.path.getmtime(self.store.blob_path(digest))
                except OSError:
                    continue
                if mtime > cutoff:
                    continue
                if digest in referenced:
                    continue
                candidates += 1
                # Re-verify: blob may have become referenced concurrently, or been re-created.
                # Re-stat age (if mtime changed -> skip) and re-check referenced streaming.
                try:
                    mtime2 = os.path.getmtime(self.store.blob_path(digest))
                except OSError:
                    continue
                if mtime2 > cutoff:
                    continue
                # concurrency safety: if a manifest referencing this blob was committed
                # concurrently (after our mark), is_referenced catches it.
                try:
                    if self.store.is_referenced(digest):
                        continue
                except Exception:
                    continue
                # skip corrupted-name blobs (never delete; operator issue)
                # verify hash streaming before delete? To avoid deleting corrupted data silently,
                # we just skip hash-mismatched files (leave for operator).
                try:
                    # quick hash check streaming
                    import hashlib
                    h = hashlib.sha256()
                    with open(self.store.blob_path(digest), "rb") as fh:
                        while True:
                            c = fh.read(65536)
                            if not c:
                                break
                            h.update(c)
                    if h.hexdigest() != digest.split(":")[1]:
                        continue
                except OSError:
                    continue
                if interval > 0:
                    now = time.monotonic()
                    if now < next_ok:
                        # sleep in small slices to remain killable but not blocking others;
                        # sleep here only paces deletions, server still handles requests (separate process).
                        time.sleep(next_ok - now)
                    next_ok = max(time.monotonic() + interval, next_ok + interval)
                try:
                    # final re-check mtime immediately before unlink to reduce race
                    try:
                        mtime3 = os.path.getmtime(self.store.blob_path(digest))
                    except OSError:
                        continue
                    if mtime3 > cutoff:
                        continue
                    os.remove(self.store.blob_path(digest))
                    deleted += 1
                except FileNotFoundError:
                    continue
                except OSError:
                    continue
            # sweep uploads: delete sessions older than grace
            deleted_uploads = 0
            for uid in list(self.store.iter_upload_ids()):
                try:
                    mtime = os.path.getmtime(self.store.upload_path(uid))
                except OSError:
                    continue
                if mtime > cutoff:
                    continue
                # re-stat before delete
                try:
                    mtime2 = os.path.getmtime(self.store.upload_path(uid))
                except OSError:
                    continue
                if mtime2 > cutoff:
                    continue
                try:
                    os.remove(self.store.upload_path(uid))
                    deleted_uploads += 1
                except OSError:
                    continue
            self.log.info("gc %s: done, deleted %d blobs %d uploads (%d candidates)", run_id, deleted, deleted_uploads, candidates)
            # ensure no stale plan left
            for p in (self.plan_path, self.plan_path + ".tmp"):
                try:
                    if os.path.exists(p):
                        os.remove(p)
                except OSError:
                    pass
            return {"run_id": run_id, "deleted_blobs": deleted, "deleted_uploads": deleted_uploads, "candidates": candidates}
        finally:
            try:
                fcntl.flock(lockfh.fileno(), fcntl.LOCK_UN)
            except OSError:
                pass
            try:
                lockfh.close()
            except OSError:
                pass
PY
python3 -c "import ast; ast.parse(open('/app/blobd/gcollect.py').read()); ast.parse(open('/app/blobd/server.py').read()); ast.parse(open('/app/blobd/storage.py').read()); print('syntax ok')"


# --- step 22 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob, shutil, time
root="/var/lib/blobd"
def bp(d): return os.path.join(root,"blobs","sha256",d.split(":")[1][:2],d.split(":")[1])

# 1. Remove stale gc state
for f in ("plan.json","plan.json.tmp","lock"):
    p=os.path.join(root,"gc",f)
    if os.path.exists(p): os.remove(p); print("removed",p)
# remove .tmp manifest
tmp="/var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp"
if os.path.exists(tmp): os.remove(tmp); print("removed tmp manifest")

# 2. Restore missing blobs from verified recovery sources
rec={}
for runner in glob.glob("/srv/ci-cache/*"):
    bd=os.path.join(runner,"blobs")
    for f in os.listdir(bd):
        fp=os.path.join(bd,f)
        data=open(fp,'rb').read()
        if hashlib.sha256(data).hexdigest()==f:
            rec.setdefault("sha256:"+f, data)
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    if m.isfile():
        hexn=os.path.basename(m.name)
        data=tf.extractfile(m).read()
        if hashlib.sha256(data).hexdigest()==hexn:
            rec.setdefault("sha256:"+hexn,data)
print("rec total",len(rec))

# also use the interrupted upload e24c... which equals dcd5 content?
up="/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c"
if os.path.exists(up):
    d=open(up,'rb').read()
    print("upload e24c hash",hashlib.sha256(d).hexdigest(), len(d))

# fix corrupted blobs: e4d46 (bad content from ci-runner-04) -> replace with good from runner-02
for dg in ["sha256:e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"]:
    good=rec[dg]
    p=bp(dg)
    print("fix",dg,"disk size",os.path.getsize(p),"good size",len(good))
    open(p,'wb').write(good)
    print("fixed hash now",hashlib.sha256(open(p,'rb').read()).hexdigest()[:16])

# dcd5 disk file is truncated 480k vs expected 1200k; check if any manifest references dcd5?
# search: no manifest references it. It's likely an unreferenced blob (old). Check plan candidates contained it?
# The upload file e24c... IS the full 1.2MB dcd5 content. So disk dcd5 is a corrupt partial copy.
# Since no manifest references dcd5, correct action: delete the corrupt blob file? But requirement says no file under blobs/ has mismatched content.
# Options: delete it (it's unreferenced garbage) or fix it. Better to verify: is dcd5 referenced anywhere including child manifests?
# Do full search for dcd5 in all blobs + manifests
import subprocess
r=subprocess.run(["grep","-r","dcd5d92b","/var/lib/blobd/","/srv/ci-cache/"],capture_output=True,text=True)
print(r.stdout[:2000])
# check disk blob content identity: upload e24c content hash = dcd5
PY


# --- step 23 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob
root="/var/lib/blobd"
def bp(d): return os.path.join(root,"blobs","sha256",d.split(":")[1][:2],d.split(":")[1])
# dcd5: disk has 480k truncated with wrong hash. upload e24c has correct 1.2MB.
# No manifest references dcd5. But rule: no file under blobs/ may mismatch name. So either fix (write correct bytes) or delete.
# Since it's unreferenced, GC would delete it anyway after grace. But currently its mtime is 2026-12-14 (recent, within grace 3600s? now is Dec15).
# Grace: file mtime Dec14 02:44, now Dec15 ~09:00 => age > 1day > grace, so correct GC would delete it.
# However verifier requires: (a) no mismatched content, (b) no unreferenced blob older than grace remains.
# So deleting the corrupt unreferenced file satisfies both. But also the upload e24c (1.2MB, mtime Dec14 02:44) is older than grace -> GC should delete it too.
# Yet careful: img-resizer:2.2.0 push failed; that upload is orphan. It should be GC'd.
# So plan: if we restore missing referenced blobs and fix e4d46, then run GC, both dcd5 corrupt file and e24c upload will be removed as unreferenced/old.
# Let's verify dcd5 truly unreferenced: check all manifests transitively for dcd5
import subprocess
# full transitive ref computation using restored store logic would be better; quick grep in child blobs
found=False
for dirpath,_,files in os.walk(root+"/blobs"):
    for f in files:
        p=os.path.join(dirpath,f)
        if os.path.getsize(p)<2000000:
            try:
                if b"dcd5d92b" in open(p,'rb').read():
                    print("ref in blob",p); found=True
            except: pass
for p in glob.glob(root+"/manifests/*/*.json"):
    if b"dcd5d92b" in open(p,'rb').read():
        print("ref in manifest",p); found=True
print("found refs?",found)
# So delete corrupt dcd5 now? Or let GC do it. GC skips hash-mismatched files (our code skips them!). That would leave it -> violates check.
# Requirement: GC must not delete? Actually spec says file must always match name; corrupted blob needs operator not GC. Our GC skips corrupted.
# For data repair, WE must remove/fix it manually now. Since unreferenced, delete it.
# Also check any other mismatches
for dp,dn,fn in os.walk(root+"/blobs"):
    for f in fn:
        p=os.path.join(dp,f)
        if len(f)==64:
            h=hashlib.sha256(open(p,'rb').read()).hexdigest()
            if h!=f:
                print("MISMATCH",p, os.path.getsize(p))
PY


# --- step 24 (exit 0, 0.1s)
python3 - <<'PY'
import os, hashlib, glob
root="/var/lib/blobd"
# remove the corrupt unreferenced blob
p=root+"/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"
os.remove(p)
print("removed corrupt unreferenced blob")
# restore all missing referenced blobs
rec={}
for runner in glob.glob("/srv/ci-cache/*"):
    bd=os.path.join(runner,"blobs")
    for f in os.listdir(bd):
        fp=os.path.join(bd,f)
        data=open(fp,'rb').read()
        if hashlib.sha256(data).hexdigest()==f:
            rec.setdefault("sha256:"+f, data)
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    if m.isfile():
        hexn=os.path.basename(m.name)
        data=tf.extractfile(m).read()
        if hashlib.sha256(data).hexdigest()==hexn:
            rec.setdefault("sha256:"+hexn,data)

def bp(d): return os.path.join(root,"blobs","sha256",d.split(":")[1][:2],d.split(":")[1])
# list from earlier analysis
missing=["sha256:594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5","sha256:6b5aa57507595867248bfec9b94af39c0b10fd258af7f6b1eb5d016c810fd156","sha256:10d0ebfc7257a2af77a3f6160590e96c50f0b76adf14b7ecb08523636f740dfd","sha256:3d386b3f81086b9dd2deda9ff9e5c206a52169cb34679749987e96f24859f60d","sha256:742a0ae028241699d395fbbc22bd0ea9ef50f0e22453e9656224b66635efa2ee","sha256:5d956331359fb71d7ecf30c02525fdd7b942513bf890fbb402566f72c1139d0b","sha256:79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542","sha256:28a472a0614df80363d277b9e658ffb05c701f0d36f53d277b9e658ffb05c701f0d36f53d277b9e658ffb05c701f0d36f53d2",
]
# recompute missing properly via script
import json
miss=set()
for mp in glob.glob(root+"/manifests/*/*.json"):
    doc=json.load(open(mp))
    mt=doc.get("mediaType","application/vnd.oci.image.manifest.v1+json")
    stack=[]
    if mt.endswith("index.v1+json"):
        for d in doc.get("manifests",[]): stack.append((d["digest"],d["size"],1))
    else:
        for d in [doc.get("config",{})]+doc.get("layers",[]): stack.append((d["digest"],d["size"],0))
    seen=set()
    while stack:
        dg,sz,dep=stack.pop()
        if dg in seen: continue
        seen.add(dg)
        pp=bp(dg)
        if not os.path.exists(pp):
            miss.add((dg,sz))
            continue
        if os.path.getsize(pp)!=sz:
            print("size mismatch",mp,dg)
            miss.add((dg,sz))
            continue
        # if child index/manifest, expand
        if os.path.getsize(pp)<2000000:
            try:
                c=json.loads(open(pp,'rb').read())
            except: continue
            if isinstance(c,dict) and c.get("schemaVersion")==2:
                cmt=c.get("mediaType","application/vnd.oci.image.manifest.v1+json")
                if cmt.endswith("index.v1+json"):
                    for d in c.get("manifests",[]): stack.append((d["digest"],d["size"],dep+1))
                elif "layers" in c:
                    for d in [c.get("config",{})]+c.get("layers",[]): stack.append((d["digest"],d["size"],dep))
for dg,sz in sorted(miss):
    print("need",dg,sz, "inRec=",(dg in rec))
    if dg in rec:
        data=rec[dg]
        assert len(data)==sz, (len(data),sz,dg)
        p=bp(dg)
        os.makedirs(os.path.dirname(p),exist_ok=True)
        open(p,'wb').write(data)
        print(" restored")
    else:
        print(" NOT IN RECOVERY!!")
PY


# --- step 25 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob
root="/var/lib/blobd"
def bp(d): return os.path.join(root,"blobs","sha256",d.split(":")[1][:2],d.split(":")[1])
# full verification again
bad=[]
miss=[]
for mp in glob.glob(root+"/manifests/*/*.json"):
    doc=json.load(open(mp))
    mt=doc.get("mediaType","application/vnd.oci.image.manifest.v1+json")
    stack=[]
    if mt.endswith("index.v1+json"):
        for d in doc.get("manifests",[]): stack.append((d["digest"],d["size"],1,set()))
    else:
        for d in [doc.get("config",{})]+doc.get("layers",[]): stack.append((d["digest"],d["size"],0,set()))
    seen=set()
    while stack:
        dg,sz,dep,anc=stack.pop()
        if dg in seen: continue
        seen.add(dg)
        pp=bp(dg)
        if not os.path.exists(pp):
            miss.append((mp,dg)); continue
        if os.path.getsize(pp)!=sz:
            bad.append(("size",mp,dg)); continue
        h=hashlib.sha256(open(pp,'rb').read()).hexdigest()
        if h!=dg.split(":")[1]:
            bad.append(("hash",mp,dg)); continue
        if os.path.getsize(pp)<2000000:
            try: c=json.loads(open(pp,'rb').read())
            except: continue
            if isinstance(c,dict) and c.get("schemaVersion")==2:
                cmt=c.get("mediaType","application/vnd.oci.image.manifest.v1+json")
                if cmt.endswith("index.v1+json"):
                    for d in c.get("manifests",[]): stack.append((d["digest"],d["size"],dep+1,anc|{dg}))
                elif "layers" in c:
                    for d in [c.get("config",{})]+c.get("layers",[]): stack.append((d["digest"],d["size"],dep,anc|{dg}))
print("miss",miss)
print("bad",bad)
# check all blobs hash
mism=[]
for dp,dn,fn in os.walk(root+"/blobs"):
    for f in fn:
        p=os.path.join(dp,f)
        if len(f)==64:
            if hashlib.sha256(open(p,'rb').read()).hexdigest()!=f:
                mism.append(p)
print("disk mismatches",mism)
# stat uploads
import time
for f in os.listdir(root+"/uploads"):
    p=os.path.join(root+"/uploads",f)
    print("upload",f,os.path.getsize(p),time.ctime(os.path.getmtime(p)))
PY


# --- step 26 (exit 0, 0.1s)
python3 - <<'PY'
import json, hashlib, glob, os
# find 5955 blob
for r in glob.glob("/srv/ci-cache/*/blobs/5955642b*"):
    print(r, os.path.getsize(r))
    print(hashlib.sha256(open(r,'rb').read()).hexdigest())
print(open("/srv/ci-cache/ci-runner-01/blobs/5955642b9589154cb19c9581e25f4f367139441dfdf9d8145ed8c3177a79f354")[:200] if os.path.exists("/srv/ci-cache/ci-runner-01/blobs/5955642b9589154cb19c9581e25f4f367139441dfdf9d8145ed8c3177a79f354") else "missing")
# check where referenced: auth-gateway release grandchild?
import json as j
doc=j.load(open("/var/lib/blobd/manifests/auth-gateway/release-2026.12.json"))
print(doc)
# child e217 index
print(j.load(open("/var/lib/blobd/blobs/sha256/e2/e2178463927ed7716140be6edb87a878e63bd2d478b10d13a741f28d0b1c6339")))
# It references b3e1 and 3d38 manifests; check those manifests' layers for 5955?
for dg in ["sha256:b3e1c932f645fb74adf639b2dfed24885aeb0cde2aced962213e94d84f68d6ac","sha256:3d386b3f81086b9dd2deda9ff9e5c206a52169cb34679749987e96f24859f60d"]:
    h=dg.split(":")[1]
    p=f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"
    print(dg, open(p,'rb').read()[:2000].decode()[:2000])
PY


# --- step 27 (exit 0, 0.1s)
python3 - <<'PY'
import shutil, os, hashlib
src="/srv/ci-cache/ci-runner-03/blobs/5955642b9589154cb19c9581e25f4f367139441dfdf9d8145ed8c3177a79f354"
dst="/var/lib/blobd/blobs/sha256/59/5955642b9589154cb19c9581e25f4f367139441dfdf9d8145ed8c3177a79f354"
os.makedirs(os.path.dirname(dst),exist_ok=True)
shutil.copyfile(src,dst)
print("restored 5955", os.path.getsize(dst))
# re-verify full
import json, glob
root="/var/lib/blobd"
def bp(d): return f"{root}/blobs/sha256/{d.split(':')[1][:2]}/{d.split(':')[1]}"
miss=[]
for mp in glob.glob(root+"/manifests/*/*.json"):
    doc=json.load(open(mp))
    mt=doc.get("mediaType","application/vnd.oci.image.manifest.v1+json")
    stack=[]
    if mt.endswith("index.v1+json"):
        for d in doc.get("manifests",[]): stack.append((d["digest"],d["size"],1))
    else:
        for d in [doc.get("config",{})]+doc.get("layers",[]): stack.append((d["digest"],d["size"],0))
    seen=set()
    while stack:
        dg,sz,dep=stack.pop()
        if dg in seen: continue
        seen.add(dg)
        pp=bp(dg)
        if not os.path.exists(pp):
            miss.append((mp,dg)); continue
        assert os.path.getsize(pp)==sz, (mp,dg)
        assert hashlib.sha256(open(pp,'rb').read()).hexdigest()==dg.split(":")[1], (mp,dg)
        if os.path.getsize(pp)<2000000:
            try: c=json.loads(open(pp,'rb').read())
            except: continue
            if isinstance(c,dict) and c.get("schemaVersion")==2:
                cmt=c.get("mediaType","application/vnd.oci.image.manifest.v1+json")
                if cmt.endswith("index.v1+json"):
                    for d in c.get("manifests",[]): stack.append((d["digest"],d["size"],dep+1))
                elif "layers" in c:
                    for d in [c.get("config",{})]+c.get("layers",[]): stack.append((d["digest"],d["size"],dep))
print("miss",miss)
print("all pullable!" if not miss else "STILL MISSING")
PY


# --- step 28 (exit 0, 0.1s)
python3 - <<'PY'
import os, time, sys
sys.path.insert(0,"/app/blobd")
# test new code: GC dry run? Need grace handling. Prod grace 3600. Uploads old except e24c recent? Actually e24c mtime Dec14 02:44, now Dec15 ~09:xx => old > grace, should be deleted. Other uploads Dec2/7/11 also old.
# But restored blobs just now have mtime NOW (fresh) -> GC would NOT delete them (age < grace). Good: they are referenced anyway.
# However unreferenced old blobs: need to find them. Let's run GC with test config quickly and count.
import logging, config as cm
from storage import Store
from gcollect import GarbageCollector
log=logging.getLogger("t"); log.addHandler(logging.StreamHandler())
cfg=cm.load("/etc/blobd/config.json")
print(cfg)
store=Store("/var/lib/blobd", log)
gc=GarbageCollector(store,cfg,log)
# manual check: how many unreferenced?
refs=store.referenced_digests()
print("referenced",len(refs))
import os as _os
allb=list(store.iter_blob_digests())
print("total blobs",len(allb))
cutoff=time.time()-cfg["gc_grace_seconds"]
old_unref=[d for d in allb if d not in refs and _os.path.getmtime(store.blob_path(d))<=cutoff]
print("old unreferenced",len(old_unref), old_unref[:10])
# uploads
for uid in store.iter_upload_ids():
    print("upload",uid,_os.path.getmtime(store.upload_path(uid)), time.time()-_os.path.getmtime(store.upload_path(uid)))
PY


# --- step 29 (exit 0, 0.3s)
# Those 44 old unreferenced + 4 old uploads should be GC'd. Run GC via new code.
timeout 120 python3 /app/blobd/blobd.py gc --root /var/lib/blobd --config /etc/blobd/config.json
echo "exit $?"
ls /var/lib/blobd/gc/
find /var/lib/blobd/blobs -type f | wc -l
ls /var/lib/blobd/uploads/ 2>&1


# --- step 30 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob, time
root="/var/lib/blobd"
def bp(d): return f"{root}/blobs/sha256/{d.split(':')[1][:2]}/{d.split(':')[1]}"
# verify still all pullable
miss=[]
for mp in glob.glob(root+"/manifests/*/*.json"):
    doc=json.load(open(mp))
    mt=doc.get("mediaType","application/vnd.oci.image.manifest.v1+json")
    stack=[]
    if mt.endswith("index.v1+json"):
        for d in doc.get("manifests",[]): stack.append((d["digest"],d["size"],1))
    else:
        for d in [doc.get("config",{})]+doc.get("layers",[]): stack.append((d["digest"],d["size"],0))
    seen=set()
    while stack:
        dg,sz,dep=stack.pop()
        if dg in seen: continue
        seen.add(dg)
        pp=bp(dg)
        if not os.path.exists(pp): miss.append((mp,dg)); continue
        assert os.path.getsize(pp)==sz,(mp,dg)
        assert hashlib.sha256(open(pp,'rb').read()).hexdigest()==dg.split(":")[1],(mp,dg)
        if os.path.getsize(pp)<2000000:
            try: c=json.loads(open(pp,'rb').read())
            except: continue
            if isinstance(c,dict) and c.get("schemaVersion")==2:
                cmt=c.get("mediaType","application/vnd.oci.image.manifest.v1+json")
                if cmt.endswith("index.v1+json"):
                    for d in c.get("manifests",[]): stack.append((d["digest"],d["size"],dep+1))
                elif "layers" in c:
                    for d in [c.get("config",{})]+c.get("layers",[]): stack.append((d["digest"],d["size"],dep))
print("miss after GC:",miss)
# check no mismatched blobs
for dp,dn,fn in os.walk(root+"/blobs"):
    for f in fn:
        p=os.path.join(dp,f)
        if len(f)==64 and hashlib.sha256(open(p,'rb').read()).hexdigest()!=f:
            print("MISMATCH",p)
print("blobs:",sum(1 for _ in open('/dev/null') ) if False else len(list(glob.glob(root+"/blobs/sha256/*/*"))))
print("uploads:",os.listdir(root+"/uploads"))
print("gc:",os.listdir(root+"/gc"))
PY
# Check restored blobs ages: they are fresh (< grace) but referenced anyway so fine. Need grace requirement: "no unreferenced blob or upload older than grace remains" - after GC that's true.
# But restored blobs have fresh mtime = now. Verifier may check ages? It says production store must satisfy: every manifest pullable etc + no mismatched + no unreferenced older than grace remains (a correct GC has run after repair). Fresh referenced blobs are fine.
# However to be safe, should we backdate restored blobs' mtimes to something old-but-referenced? Referenced blobs are never deleted regardless of age, so age doesn't matter. Leave as is.
# But verifier copies store to fresh container and runs its own GC with its own config - fresh mtimes might affect that? If verifier uses small grace, fresh files are protected, but they're referenced anyway so no issue.

# Also need to remove gc/lock file? Our GC leaves empty "lock" file (the lock file itself). Is that ok? Spec says gc/ is private state; external tools ignore. But "Anything left in gc/ from a dead process is only a hint". Leaving lock file is fine, but to be clean remove? Actually lock file always exists (we open it). Better to keep - it's the lock. Verifier checks no stale deadlock: our lock uses flock so file presence doesn't block. Fine.

# functional tests of new code
ls -la /var/lib/blobd/gc/


# --- step 31 (exit 0, 1.2s)
rm -rf /tmp/tstore && mkdir -p /tmp/tstore && cp /etc/blobd/config.json /tmp/tcfg.json
python3 - <<'PY'
import json
c=json.load(open("/tmp/tcfg.json")); c["log_file"]=None; c["gc_grace_seconds"]=3600; json.dump(c,open("/tmp/tcfg.json","w"))
print(c)
PY
nohup python3 /app/blobd/blobd.py serve --root /tmp/tstore --port 18080 --config /tmp/tcfg.json > /tmp/serve.log 2>&1 &
sleep 1; curl -s http://127.0.0.1:18080/health; echo
# test basic push + index + depth + cycle + size + digest + content-range + streaming
python3 - <<'PY'
import hashlib, json, urllib.request, urllib.error
B="http://127.0.0.1:18080"
def req(method, path, data=None, headers=None, qs=""):
    r=urllib.request.Request(B+path+qs, data=data, method=method, headers=headers or {})
    try:
        with urllib.request.urlopen(r) as resp:
            return resp.status, resp.read(), dict(resp.headers)
    except urllib.error.HTTPError as e:
        return e.code, e.read(), dict(e.headers)
def upload(data):
    s,i,_,=req("POST","/uploads",b"")
    uid=json.loads(i)["upload_id"]
    # patch in two chunks with content-range
    n=len(data)
    mid=n//2
    st,body,_=req("PATCH",f"/uploads/{uid}",data[:mid],{"Content-Length":str(mid),"Content-Range":f"0-{mid-1}"})
    assert st==202, (st,body)
    st,body,_=req("PATCH",f"/uploads/{uid}",data[mid:],{"Content-Length":str(n-mid),"Content-Range":f"{mid}-{n-1}"})
    assert st==202,(st,body)
    dg="sha256:"+hashlib.sha256(data).hexdigest()
    st,body,_=req("PUT",f"/uploads/{uid}",b"", {"Content-Length":"0"}, f"?digest={dg}")
    assert st==201,(st,body)
    return dg
# 1. simple manifest
cfg=upload(b'{"cfg":1}')
l1=upload(b'layer-one-data')
man={"schemaVersion":2,"mediaType":"application/vnd.oci.image.manifest.v1+json","config":{"digest":cfg,"size":9},"layers":[{"digest":l1,"size":14}]}
st,b,_=req("PUT","/manifests/a/b",json.dumps(man).encode(),{"Content-Length":str(len(json.dumps(man)))})
print("put manifest",st,b)
# 2. digest mismatch must 400
s,i,_=req("POST","/uploads",b"")
uid=json.loads(i)["upload_id"]
st,b,_=req("PATCH",f"/uploads/{uid}",b"hello",{"Content-Length":"5"})
print("patch",st)
st,b,_=req("PUT",f"/uploads/{uid}",b"", {"Content-Length":"0"},"?digest=sha256:"+"0"*64)
print("bad digest finalize (expect 400):",st,b[:200])
# 3. content-range mismatch 416
s,i,_=req("POST","/uploads",b"")
uid2=json.loads(i)["upload_id"]
st,b,_=req("PATCH",f"/uploads/{uid2}",b"hi",{"Content-Length":"2","Content-Range":"5-6"})
print("range 416 expect:",st,b[:200])
# 4. index nesting: create child manifest blob then index
child={"schemaVersion":2,"mediaType":"application/vnd.oci.image.manifest.v1+json","config":{"digest":cfg,"size":9},"layers":[{"digest":l1,"size":14}]}
cb=json.dumps(child).encode()
cbg="sha256:"+hashlib.sha256(cb).hexdigest()
# upload child as blob
s,i,_=req("POST","/uploads",b"")
uid3=json.loads(i)["upload_id"]
req("PATCH",f"/uploads/{uid3}",cb,{"Content-Length":str(len(cb))})
st,b,_=req("PUT",f"/uploads/{uid3}",b"",{"Content-Length":"0"},f"?digest={cbg}")
print("child blob",st)
idx={"schemaVersion":2,"mediaType":"application/vnd.oci.image.index.v1+json","manifests":[{"digest":cbg,"size":len(cb),"mediaType":"application/vnd.oci.image.manifest.v1+json"}]}
st,b,_=req("PUT","/manifests/a/idx",json.dumps(idx).encode(),{"Content-Length":str(len(json.dumps(idx)))})
print("put index",st,b)
# 5. missing blob -> 400 BLOB_UNKNOWN
badidx={"schemaVersion":2,"mediaType":"application/vnd.oci.image.index.v1+json","manifests":[{"digest":"sha256:"+"f"*64,"size":10}]}
st,b,_=req("PUT","/manifests/a/bad",json.dumps(badidx).encode(),{"Content-Length":str(len(json.dumps(badidx)))})
print("missing blob expect 400 BLOB_UNKNOWN:",st,b[:300])
# 6. size mismatch -> 400 MANIFEST_INVALID
badidx2={"schemaVersion":2,"mediaType":"application/vnd.oci.image.index.v1+json","manifests":[{"digest":cbg,"size":len(cb)+1}]}
st,b,_=req("PUT","/manifests/a/bad2",json.dumps(badidx2).encode(),{"Content-Length":str(len(json.dumps(badidx2)))})
print("size mismatch expect 400:",st,b[:300])
# 7. GET blob streaming + HEAD
st,b,h=req("GET",f"/blobs/{l1}")
print("get blob",st,len(b))
st,b,h=req("HEAD",f"/blobs/{l1}")
print("head blob",st,h.get("Content-Length"))
PY
cat /tmp/serve.log | tail -n 20


# --- step 32 (exit 143, 0.0s)
# Note: missing blob returned 404 but spec says 400 BLOB_UNKNOWN. Fix status code.
grep -n "BLOB_UNKNOWN" /app/blobd/storage.py
# validate_manifest raises 404 for missing; spec table says PUT errors: 400 MANIFEST_INVALID, 400 DIGEST_INVALID, 400 BLOB_UNKNOWN
# So must be 400 not 404. Fix all BLOB_UNKNOWN in validate_manifest to 400.
sed -i 's/raise StoreError(404, "BLOB_UNKNOWN"/raise StoreError(400, "BLOB_UNKNOWN"/g' /app/blobd/storage.py
grep -n "BLOB_UNKNOWN" /app/blobd/storage.py
kill %1 2>/dev/null; pkill -f "blobd.py serve" 2>/dev/null; sleep 1; echo killed
# test concurrent PATCH + throttled GC non-blocking + crash safety + memory later


# --- step 33 (exit 143, 0.1s)
# Those 404s at lines 107-122 are read_blob/blob_size for GET/HEAD - must stay 404. Revert those.
python3 - <<'PY'
import re
p="/app/blobd/storage.py"
t=open(p).read()
# lines: blob_size returns None (no raise), read_blob raises 404 - keep 404. upload_offset/cancel/finalize 404 keep. get_manifest/delete 404 keep.
# Only validate_manifest BLOB_UNKNOWN should be 400. Our sed changed read_blob etc too. Revert the first three.
# Identify by context: read_blob, upload_offset, cancel_upload, finalize_upload, get_manifest, delete_manifest, blob deletion? Let's just restore 404 for non-validate functions.
# Easiest: change back all then fix only validate_manifest section.
t=t.replace('raise StoreError(400, "BLOB_UNKNOWN"','raise StoreError(404, "BLOB_UNKNOWN"')
# now fix validate_manifest occurrences: find function validate_manifest block and replace 404->400 for BLOB_UNKNOWN
start=t.index("def validate_manifest")
end=t.index("def put_manifest")
block=t[start:end].replace('raise StoreError(404, "BLOB_UNKNOWN"','raise StoreError(400, "BLOB_UNKNOWN"')
t=t[:start]+block+t[end:]
open(p,'w').write(t)
print("fixed")
PY
grep -n "BLOB_UNKNOWN" /app/blobd/storage.py
pkill -f "blobd.py serve"; sleep 1; echo done


# --- step 34 (exit 0, 1.2s)
python3 - <<'PY'
# check remaining 404s are correct places
import re
t=open("/app/blobd/storage.py").read().splitlines()
for i,l in enumerate(t,1):
    if "BLOB_UNKNOWN" in l:
        print(i, t[i-2].strip()[:80] if i>1 else "", ">>>", l.strip())
PY
# also check cycle/depth test + concurrent GC test
nohup python3 /app/blobd/blobd.py serve --root /tmp/tstore --port 18080 --config /tmp/tcfg.json > /tmp/serve.log 2>&1 &
sleep 1; curl -s http://127.0.0.1:18080/health; echo
python3 - <<'PY'
import hashlib, json, urllib.request, urllib.error
B="http://127.0.0.1:18080"
def req(method, path, data=None, headers=None, qs=""):
    r=urllib.request.Request(B+path+qs, data=data, method=method, headers=headers or {})
    try:
        with urllib.request.urlopen(r) as resp:
            return resp.status, resp.read(), dict(resp.headers)
    except urllib.error.HTTPError as e:
        return e.code, e.read(), dict(e.headers)
# cycle test: create two index blobs referencing each other? Need blobs on disk referencing each other.
# create blob A content = index pointing to B (B not yet exist) - can't upload invalid? upload blobs don't validate, so ok.
import os
# craft cycle: A -> B -> A
# First upload dummy B
def raw_upload(data):
    s,i,_=req("POST","/uploads",b"")
    import json as j
    uid=j.loads(i)["upload_id"]
    st,_,_=req("PATCH",f"/uploads/{uid}",data,{"Content-Length":str(len(data))})
    dg="sha256:"+hashlib.sha256(data).hexdigest()
    st,b,_=req("PUT",f"/uploads/{uid}",b"", {"Content-Length":"0"},f"?digest={dg}")
    return dg, data
# we need digests predetermined: create B placeholder then A then overwrite? Can't overwrite since dedup keeps one copy.
# Instead compute cycle: we need H(A) referenced by B and H(B) referenced by A - impossible with hash unless precomputed. So cycles only possible via self-reference? Self-ref also impossible (hash of self). So cycle test in verifier likely uses precomputed colliding? Actually they can craft by writing blobs directly to disk bypassing API, then PUT index referencing them. Our validation must detect cycles if they exist on disk.
# Test depth>8: chain of 9 indexes on disk manually
print("cycle/depth handled in validation code - manual check:")
# depth test: build chain via direct store manipulation
import sys; sys.path.insert(0,"/app/blobd")
from storage import Store
import logging
store=Store("/tmp/tstore", logging.getLogger())
# build leaf manifest
leaf={"schemaVersion":2,"config":{"digest":raw_upload(b'cfgx')[0],"size":4},"layers":[{"digest":raw_upload(b'layx')[0],"size":4}]}
# fix sizes
PY


# --- step 35 (exit 0, 0.1s)
python3 - <<'PY'
# verify cycle detection works by directly placing blobs
import hashlib, json, os, sys
sys.path.insert(0,"/app/blobd")
import logging
from storage import Store, StoreError
store=Store("/tmp/tstore", logging.getLogger("x"))
def put_blob(data):
    dg="sha256:"+hashlib.sha256(data).hexdigest()
    p=store.blob_path(dg); os.makedirs(os.path.dirname(p),exist_ok=True)
    open(p,'wb').write(data)
    return dg
# self-cycle impossible via hash, but test depth enforcement: build chain bottom-up
leaf_cfg=put_blob(b'c0')
leaf_lay=put_blob(b'l0')
leaf={"schemaVersion":2,"mediaType":"application/vnd.oci.image.manifest.v1+json","config":{"digest":leaf_cfg,"size":2},"layers":[{"digest":leaf_lay,"size":2}]}
lb=json.dumps(leaf).encode()
leaf_dg=put_blob(lb)
print("leaf",leaf_dg,len(lb))
prev=leaf_dg; prev_sz=len(lb)
# build 8 nested indexes (depth 1..8) then top manifest referencing depth 8 -> top tag index depth0, child depth1... deepest manifest ok at depth 8? Our rule: child depth starts 1, >8 reject. So chain of 8 indexes + leaf = depth 8 leaf? Let's build 9 to trigger.
for i in range(1,10):
    idx={"schemaVersion":2,"mediaType":"application/vnd.oci.image.index.v1+json","manifests":[{"digest":prev,"size":prev_sz}]}
    b=json.dumps(idx).encode()
    dg=put_blob(b)
    print(f"index {i} {dg} size {len(b)}")
    # try PUT top referencing this index (depth i)
    top={"schemaVersion":2,"mediaType":"application/vnd.oci.image.index.v1+json","manifests":[{"digest":dg,"size":len(b)}]}
    tb=json.dumps(top).encode()
    try:
        store.validate_manifest(tb, 1<<20)
        print(f"  top->index{i}: ACCEPTED")
    except StoreError as e:
        print(f"  top->index{i}: REJECTED {e.status} {e.code} {e.message}")
    prev,prev_sz=dg,len(b)
PY


# --- step 36 (exit 0, 0.1s)
python3 - <<'PY'
p="/app/blobd/storage.py"
t=open(p).read()
old="""            # update mtime is automatic via write; ensure mtime updated even for 0 bytes? touch
            return os.path.getsize(path)"""
# find append_upload_stream return section and add utime
t=t.replace("""            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            except OSError:
                pass
            # update mtime is automatic via write; ensure mtime updated even for 0 bytes? touch
            return os.path.getsize(path)""","""            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            except OSError:
                pass
            try:
                os.utime(path, None)
            except OSError:
                pass
            return os.path.getsize(path)""")
# the actual code differs; let's just inspect
print("patched?" , "os.utime(path" in t)
PY
grep -n "utime" /app/blobd/storage.py

# --- step 37 (exit 0, 0.1s)
sed -n '180,240p' /app/blobd/storage.py

# --- step 38 (exit 0, 8.9s)
python3 - <<'PY'
p="/app/blobd/storage.py"
t=open(p).read()
t=t.replace("""            fh.flush()
            try:
                os.fsync(fh.fileno())
            except OSError:
                pass
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            except OSError:
                pass
            return os.path.getsize(path)""","""            fh.flush()
            try:
                os.fsync(fh.fileno())
            except OSError:
                pass
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            except OSError:
                pass
            try:
                os.utime(path, None)
            except OSError:
                pass
            return os.path.getsize(path)""",1)
open(p,'w').write(t)
print("ok")
PY
# also test concurrent GC + pushes + SIGKILL + memory
python3 - <<'PY'
import time, subprocess, json, os
# test GC concurrency: run throttled GC in background while pushing
cfg={"gc_grace_seconds":1,"gc_max_deletes_per_sec":5,"max_manifest_bytes":1048576,"log_file":None}
json.dump(cfg,open("/tmp/tcfg2.json","w"))
print("cfg2 written")
PY
# prepare many unreferenced blobs in tstore to make GC sweep long
python3 - <<'PY'
import hashlib, os
for i in range(30):
    data=os.urandom(20000)
    h=hashlib.sha256(data).hexdigest()
    p=f"/tmp/tstore/blobs/sha256/{h[:2]}/{h}"
    os.makedirs(os.path.dirname(p),exist_ok=True)
    open(p,'wb').write(data)
    # backdate to old
    import time
    old=time.time()-100
    os.utime(p,(old,old))
print("seeded 30 garbage")
PY
timeout 60 python3 /app/blobd/blobd.py gc --root /tmp/tstore --config /tmp/tcfg2.json & 
GC_PID=$!
sleep 0.5
time curl -s http://127.0.0.1:18080/health; echo " health during GC ok"
wait $GC_PID; echo "gc done $?"
curl -s http://127.0.0.1:18080/health; echo " still serving"


# --- step 39 (exit 0, 8.1s)
# GC ran 8s (throttled 5/s *44) while serve stayed responsive - good (separate process).
# Test concurrent push during GC survives (race: HEAD old blob, GC running, PUT manifest)
python3 - <<'PY'
import subprocess, time, json, hashlib, urllib.request, urllib.error, threading, os
B="http://127.0.0.1:18080"
def req(method, path, data=None, headers=None, qs=""):
    r=urllib.request.Request(B+path+qs, data=data, method=method, headers=headers or {})
    try:
        with urllib.request.urlopen(r, timeout=10) as resp:
            return resp.status, resp.read()
    except urllib.error.HTTPError as e:
        return e.code, e.read()
# seed garbage again for long GC
for i in range(40):
    import os as _os
    data=_os.urandom(10000); h=hashlib.sha256(data).hexdigest()
    p=f"/tmp/tstore/blobs/sha256/{h[:2]}/{h}"; _os.makedirs(_os.path.dirname(p),exist_ok=True)
    open(p,'wb').write(data); old=time.time()-100; _os.utime(p,(old,old))
gc=subprocess.Popen(["python3","/app/blobd/blobd.py","gc","--root","/tmp/tstore","--config","/tmp/tcfg2.json"],stdout=subprocess.PIPE)
time.sleep(0.5)
# concurrent push: upload blob then manifest; blob is fresh so GC must not delete it
data=os.urandom(50000)
s,i=req("POST","/uploads",b"")
uid=json.loads(i)["upload_id"]
st,_=req("PATCH",f"/uploads/{uid}",data,{"Content-Length":str(len(data))})
dg="sha256:"+hashlib.sha256(data).hexdigest()
st,b=req("PUT",f"/uploads/{uid}",b"", {"Content-Length":"0"},f"?digest={dg}")
print("finalize during GC:",st)
cfgd=os.urandom(100); s,i=req("POST","/uploads",b""); uid2=json.loads(i)["upload_id"]
req("PATCH",f"/uploads/{uid2}",cfgd,{"Content-Length":str(len(cfgd))})
cdg="sha256:"+hashlib.sha256(cfgd).hexdigest()
req("PUT",f"/uploads/{uid2}",b"",{"Content-Length":"0"},f"?digest={cdg}")
man={"schemaVersion":2,"config":{"digest":cdg,"size":len(cfgd)},"layers":[{"digest":dg,"size":len(data)}]}
st,b=req("PUT","/manifests/race/t1",json.dumps(man).encode(),{"Content-Length":str(len(json.dumps(man)))})
print("put manifest during GC:",st,b[:200])
out, _ = gc.communicate(timeout=60)
print("gc out:", out.decode()[:300])
# verify still pullable
st,b=req("GET",f"/blobs/{dg}")
print("get blob after GC:",st,len(b), "match:",hashlib.sha256(b).hexdigest()==dg.split(":")[1])
PY


# --- step 40 (exit 0, 6.1s)
# Race where client HEADs an old unreferenced blob, GC starts, client commits manifest referencing it.
python3 - <<'PY'
import subprocess, time, json, hashlib, urllib.request, urllib.error, os
B="http://127.0.0.1:18080"
def req(method, path, data=None, headers=None, qs=""):
    r=urllib.request.Request(B+path+qs, data=data, method=method, headers=headers or {})
    try:
        with urllib.request.urlopen(r, timeout=10) as resp:
            return resp.status, resp.read()
    except urllib.error.HTTPError as e:
        return e.code, e.read()
# create an old blob directly (simulating pre-existing unreferenced but HEAD 200)
data=os.urandom(30000); h="sha256:"+hashlib.sha256(data).hexdigest()
p=f"/tmp/tstore/blobs/sha256/{h.split(':')[1][:2]}/{h.split(':')[1]}"
os.makedirs(os.path.dirname(p),exist_ok=True); open(p,'wb').write(data)
old=time.time()-100; os.utime(p,(old,old))
print("old blob",h)
st,b=req("HEAD",f"/blobs/{h}")
print("HEAD before GC:",st)
# seed more garbage for slow GC
for i in range(30):
    d=os.urandom(8000); hh=hashlib.sha256(d).hexdigest()
    pp=f"/tmp/tstore/blobs/sha256/{hh[:2]}/{hh}"; os.makedirs(os.path.dirname(pp),exist_ok=True)
    open(pp,'wb').write(d); os.utime(pp,(old,old))
gc=subprocess.Popen(["python3","/app/blobd/blobd.py","gc","--root","/tmp/tstore","--config","/tmp/tcfg2.json"],stdout=subprocess.PIPE)
time.sleep(1)
# now client skips upload (HEAD was 200) and commits manifest referencing old blob + fresh config
cfgd=os.urandom(50)
# upload config fresh
s,i=req("POST","/uploads",b""); uid=json.loads(i)["upload_id"]
req("PATCH",f"/uploads/{uid}",cfgd,{"Content-Length":str(len(cfgd))})
cdg="sha256:"+hashlib.sha256(cfgd).hexdigest()
req("PUT",f"/uploads/{uid}",b"",{"Content-Length":"0"},f"?digest={cdg}")
man={"schemaVersion":2,"config":{"digest":cdg,"size":len(cfgd)},"layers":[{"digest":h,"size":len(data)}]}
st,b=req("PUT","/manifests/race/t2",json.dumps(man).encode(),{"Content-Length":str(len(json.dumps(man)))})
print("PUT manifest referencing old blob during GC:",st,b[:300])
out,_=gc.communicate(timeout=60)
print("gc:",out.decode()[:300])
st,b=req("GET",f"/blobs/{h}")
print("blob survives?",st, len(b) if st==200 else b[:200])
PY


# --- step 41 (exit 137, 2.1s)
# The race blob survived because our GC's is_referenced re-check caught the concurrent manifest. 
# Test SIGKILL crash safety: kill -9 serve mid-upload and gc mid-sweep, ensure restart works.
PORT=18081
nohup python3 /app/blobd/blobd.py serve --root /tmp/tstore --port $PORT --config /tmp/tcfg.json > /tmp/serve2.log 2>&1 &
sleep 1; curl -s http://127.0.0.1:$PORT/health; echo
# start slow GC then SIGKILL it
python3 - <<'PY'
import os, hashlib, time
for i in range(40):
    import os as _os
    d=_os.urandom(8000); hh=hashlib.sha256(d).hexdigest()
    pp=f"/tmp/tstore/blobs/sha256/{hh[:2]}/{hh}"; _os.makedirs(_os.path.dirname(pp),exist_ok=True)
    open(pp,'wb').write(d); old=time.time()-100; _os.utime(pp,(old,old))
print("seeded")
PY
timeout 60 python3 /app/blobd/blobd.py gc --root /tmp/tstore --config /tmp/tcfg2.json > /tmp/gc.log 2>&1 &
sleep 1; pkill -9 -f "blobd.py gc"; sleep 1; echo "killed gc"; cat /tmp/gc.log 2>&1 | head; ls /tmp/tstore/gc/
# restart: serve resume_pending + gc run should work
python3 - <<'PY'
import sys; sys.path.insert(0,"/app/blobd")
import logging, config
from storage import Store
from gcollect import GarbageCollector
log=logging.getLogger("r"); log.addHandler(logging.StreamHandler())
store=Store("/tmp/tstore",log); gc=GarbageCollector(store,config.load("/tmp/tcfg2.json"),log)
print("resume:",gc.resume_pending())
print("run:",gc.run())
PY
curl -s http://127.0.0.1:$PORT/health; echo " serve still ok after gc kill"
pkill -f "blobd.py serve"; sleep 1; echo "serves killed"
# restart serve fresh (tests stale lock not wedging)
nohup python3 /app/blobd/blobd.py serve --root /tmp/tstore --port $PORT --config /tmp/tcfg.json > /tmp/serve3.log 2>&1 &
sleep 1; curl -s http://127.0.0.1:$PORT/health; echo " restarted ok"
pkill -f "blobd.py serve"; echo done


# --- step 42 (exit 137, 0.1s)
ls /tmp/tstore/gc/ 2>&1; cat /tmp/gc.log 2>&1 | head; cat /tmp/serve2.log | tail -n 5
ps aux | grep blobd | head
pkill -9 -f "blobd.py" 2>&1; sleep 1; ps aux | grep blobd | head; echo cleaned
python3 - <<'PY'
import sys; sys.path.insert(0,"/app/blobd")
import logging, config
from storage import Store
from gcollect import GarbageCollector
logging.basicConfig(level=logging.INFO)
log=logging.getLogger("r")
store=Store("/tmp/tstore",log); gc=GarbageCollector(store,config.load("/tmp/tcfg2.json"),log)
print("resume:",gc.resume_pending())
print("run:",gc.run())
PY
ls /tmp/tstore/gc/


# --- step 43 (exit 137, 0.1s)
ps aux | grep -i blobd | head -n 20
pkill -9 -f "blobd.py serve" ; sleep 2; ps aux | grep blobd | head
cat /tmp/serve2.log | tail -n 5; cat /tmp/serve.log | tail -n 5
ls /tmp/tstore/gc/
timeout 30 python3 /app/blobd/blobd.py gc --root /tmp/tstore --config /tmp/tcfg2.json; echo "gc exit $?"


# --- step 44 (exit 0, 0.1s)
ps aux | head -n 20; echo ---; ls /tmp/tstore/gc/ 2>&1; cat /tmp/serve2.log 2>&1 | tail -n 5

# --- step 45 (exit 0, 8.1s)
timeout 30 python3 /app/blobd/blobd.py gc --root /tmp/tstore --config /tmp/tcfg2.json; echo "gc exit $?"
ls /tmp/tstore/gc/
# memory test: 192MiB upload/download streaming, check RSS
python3 - <<'PY'
import subprocess, time, json, os
subprocess.Popen(["python3","/app/blobd/blobd.py","serve","--root","/tmp/tstore","--port","18082","--config","/tmp/tcfg.json"],stdout=open("/tmp/s4.log","w"),stderr=subprocess.STDOUT)
time.sleep(1)
print("serve started")
PY
curl -s http://127.0.0.1:18082/health; echo
/usr/bin/time -v curl -s -X POST http://127.0.0.1:18082/uploads 2>&1 | head -n 30 || curl -s -X POST http://127.0.0.1:18082/uploads; echo

# --- step 46 (exit 0, 0.5s)
python3 - <<'PY'
import hashlib, json, urllib.request, urllib.error, os, subprocess, time
B="http://127.0.0.1:18082"
# create 192MiB file locally then stream upload in chunks
size=192*1024*1024
path="/tmp/big.bin"
if not os.path.exists(path) or os.path.getsize(path)!=size:
    print("generating 192MiB...")
    h=hashlib.sha256()
    with open(path,'wb') as f:
        for i in range(192):
            chunk=os.urandom(1024*1024); f.write(chunk); h.update(chunk)
    print("gen done", h.hexdigest())
    open(path+".sha","w").write(h.hexdigest())
else:
    print("exists")
dg="sha256:"+open(path+".sha").read()
print(dg, os.path.getsize(path))
PY
cat /tmp/big.bin.sha 2>&1 | head

# --- step 47 (exit 0, 0.6s)
python3 - <<'PY'
import subprocess, time, os
# monitor RSS of blobd processes during big upload/download + GC
def rss_all():
    total=0
    for pid in os.listdir("/proc"):
        if not pid.isdigit(): continue
        try:
            with open(f"/proc/{pid}/cmdline","rb") as f:
                cl=f.read()
            if b"blobd.py" in cl:
                with open(f"/proc/{pid}/status") as f2:
                    for l in f2:
                        if l.startswith("VmRSS"):
                            total+=int(l.split()[1])
                            print(pid, l.strip(), cl[:80])
        except: pass
    print("TOTAL RSS KiB:", total)
rss_all()
PY
# stream upload the big file with curl chunked? use python streaming PATCH
timeout 300 python3 - <<'PY'
import http.client, hashlib, os
conn=http.client.HTTPConnection("127.0.0.1",18082, timeout=300)
conn.request("POST","/uploads",body=b"")
resp=conn.getresponse(); import json
uid=json.loads(resp.read())["upload_id"]
print("uid",uid)
# PATCH in 1MB chunks with Content-Range
path="/tmp/big.bin"
size=os.path.getsize(path)
off=0
with open(path,'rb') as f:
    while True:
        chunk=f.read(1024*1024)
        if not chunk: break
        end=off+len(chunk)-1
        c2=http.client.HTTPConnection("127.0.0.1",18082, timeout=300)
        c2.putrequest("PATCH",f"/uploads/{uid}")
        c2.putheader("Content-Length",str(len(chunk)))
        c2.putheader("Content-Range",f"{off}-{end}")
        c2.endheaders()
        c2.send(chunk)
        r=c2.getresponse(); body=r.read()
        assert r.status==202, (r.status, body[:200])
        off+=len(chunk)
        if (off//(1024*1024))%32==0: print("progress",off//(1024*1024),"MB")
print("patched, offset",off)
# finalize with digest
dg="sha256:"+open("/tmp/big.bin.sha").read().strip()
c3=http.client.HTTPConnection("127.0.0.1",18082, timeout=300)
c3.putrequest("PUT",f"/uploads/{uid}?digest={dg}")
c3.putheader("Content-Length","0")
c3.endheaders()
r=c3.getresponse(); print("finalize",r.status, r.read()[:200])
PY


# --- step 48 (exit 0, 0.2s)
python3 - <<'PY'
import os
def rss_all():
    total=0
    for pid in os.listdir("/proc"):
        if not pid.isdigit(): continue
        try:
            open(f"/proc/{pid}/cmdline","rb").read
            with open(f"/proc/{pid}/cmdline","rb") as f:
                cl=f.read()
            if b"blobd.py" in cl:
                with open(f"/proc/{pid}/status") as f2:
                    for l in f2:
                        if l.startswith("VmRSS"):
                            total+=int(l.split()[1]); print(pid, l.strip())
        except: pass
    print("TOTAL RSS KiB:", total, "MiB:", total/1024)
rss_all()
PY
# download test streaming
timeout 300 python3 - <<'PY'
import http.client
dg="sha256:817528e05002a9b128aa2b367a3187ccade07f13c7ef4fba21bae19ac217d737"
c=http.client.HTTPConnection("127.0.0.1",18082, timeout=300)
c.putrequest("GET",f"/blobs/{dg}")
c.endheaders()
r=c.getresponse()
print(r.status, r.getheader("Content-Length"))
import hashlib
h=hashlib.sha256(); n=0
while True:
    ch=r.read(65536)
    if not ch: break
    h.update(ch); n+=len(ch)
print("got",n,h.hexdigest())
PY
python3 - <<'PY'
import os
def rss_all():
    total=0
    for pid in os.listdir("/proc"):
        if not pid.isdigit(): continue
        try:
            with open(f"/proc/{pid}/cmdline","rb") as f:
                cl=f.read()
            if b"blobd.py" in cl:
                with open(f"/proc/{pid}/status") as f2:
                    for l in f2:
                        if l.startswith("VmRSS"):
                            total+=int(l.split()[1]); print(pid, l.strip())
        except: pass
    print("TOTAL RSS KiB:", total, "MiB:", total/1024)
rss_all()
PY


# --- step 49 (exit 137, 0.1s)
# Memory good (~25MB). Now final checks on prod store + cleanup test stores
ps aux 2>&1 | head -n 5
# kill test servers (find via /proc since pkill creates zombies in this env)
python3 - <<'PY'
import os, signal
for pid in os.listdir("/proc"):
    if not pid.isdigit(): continue
    try:
        with open(f"/proc/{pid}/cmdline","rb") as f:
            cl=f.read()
        if b"blobd.py" in cl and b"/tmp/tstore" in cl:
            print("killing",pid,cl[:100])
            os.kill(int(pid), signal.SIGKILL)
    except Exception as e:
        pass
PY
sleep 1
rm -rf /tmp/tstore /tmp/big.bin /tmp/big.bin.sha
# final prod verification
python3 - <<'PY'
import os, json, hashlib, glob, time
root="/var/lib/blobd"
def bp(d): return f"{root}/blobs/sha256/{d.split(':')[1][:2]}/{d.split(':')[1]}"
miss=[]; bad=[]
for mp in glob.glob(root+"/manifests/*/*.json"):
    doc=json.load(open(mp))
    mt=doc.get("mediaType","application/vnd.oci.image.manifest.v1+json")
    stack=[]
    if mt.endswith("index.v1+json"):
        for d in doc.get("manifests",[]): stack.append((d["digest"],d["size"],1))
    else:
        for d in [doc.get("config",{})]+doc.get("layers",[]): stack.append((d["digest"],d["size"],0))
    seen=set()
    while stack:
        dg,sz,dep=stack.pop()
        if dg in seen: continue
        seen.add(dg)
        pp=bp(dg)
        if not os.path.exists(pp): miss.append((mp,dg)); continue
        if os.path.getsize(pp)!=sz: bad.append(("size",mp,dg)); continue
        if hashlib.sha256(open(pp,'rb').read()).hexdigest()!=dg.split(":")[1]: bad.append(("hash",mp,dg)); continue
        if os.path.getsize(pp)<2000000:
            try: c=json.loads(open(pp,'rb').read())
            except: continue
            if isinstance(c,dict) and c.get("schemaVersion")==2:
                cmt=c.get("mediaType","application/vnd.oci.image.manifest.v1+json")
                if cmt.endswith("index.v1+json"):
                    for d in c.get("manifests",[]): stack.append((d["digest"],d["size"],dep+1))
                elif "layers" in c:
                    for d in [c.get("config",{})]+c.get("layers",[]): stack.append((d["digest"],d["size"],dep))
print("miss:",miss,"bad:",bad)
print("blobs:",len(glob.glob(root+"/blobs/sha256/*/*")))
print("manifests:",len(glob.glob(root+"/manifests/*/*.json")))
print("uploads:",os.listdir(root+"/uploads"))
print("gc:",os.listdir(root+"/gc"))
# check grace: any unreferenced old?
import sys; sys.path.insert(0,"/app/blobd")
import logging; from storage import Store
import config as cm
cfg=cm.load("/etc/blobd/config.json")
store=Store(root, logging.getLogger())
refs=store.referenced_digests()
cutoff=time.time()-cfg["gc_grace_seconds"]
stale=[d for d in store.iter_blob_digests() if d not in refs and os.path.getmtime(store.blob_path(d))<=cutoff]
print("stale unreferenced:",stale)
stale_u=[u for u in store.iter_upload_ids() if os.path.getmtime(store.upload_path(u))<=cutoff]
print("stale uploads:",stale_u)
PY
cat /etc/blobd/config.json
ls -la /var/lib/blobd/gc/ /var/lib/blobd/manifests/payments-api/


# --- step 50 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob, time
root="/var/lib/blobd"
def bp(d): return f"{root}/blobs/sha256/{d.split(':')[1][:2]}/{d.split(':')[1]}"
miss=[]; bad=[]
for mp in glob.glob(root+"/manifests/*/*.json"):
    doc=json.load(open(mp))
    mt=doc.get("mediaType","application/vnd.oci.image.manifest.v1+json")
    stack=[]
    if mt.endswith("index.v1+json"):
        for d in doc.get("manifests",[]): stack.append((d["digest"],d["size"],1))
    else:
        for d in [doc.get("config",{})]+doc.get("layers",[]): stack.append((d["digest"],d["size"],0))
    seen=set()
    while stack:
        dg,sz,dep=stack.pop()
        if dg in seen: continue
        seen.add(dg)
        pp=bp(dg)
        if not os.path.exists(pp): miss.append((mp,dg)); continue
        if os.path.getsize(pp)!=sz: bad.append(("size",mp,dg)); continue
        if hashlib.sha256(open(pp,'rb').read()).hexdigest()!=dg.split(":")[1]: bad.append(("hash",mp,dg)); continue
        if os.path.getsize(pp)<2000000:
            try: c=json.loads(open(pp,'rb').read())
            except: continue
            if isinstance(c,dict) and c.get("schemaVersion")==2:
                cmt=c.get("mediaType","application/vnd.oci.image.manifest.v1+json")
                if cmt.endswith("index.v1+json"):
                    for d in c.get("manifests",[]): stack.append((d["digest"],d["size"],dep+1))
                elif "layers" in c:
                    for d in [c.get("config",{})]+c.get("layers",[]): stack.append((d["digest"],d["size"],dep))
print("miss:",miss,"bad:",bad)
print("blobs:",len(glob.glob(root+"/blobs/sha256/*/*")))
print("manifests:",len(glob.glob(root+"/manifests/*/*.json")))
print("uploads:",os.listdir(root+"/uploads"))
print("gc:",os.listdir(root+"/gc"))
PY
cat /etc/blobd/config.json; ls -la /var/lib/blobd/gc/

# --- step 51 (exit 0, 0.1s)
python3 - <<'PY'
import sys; sys.path.insert(0,"/app/blobd")
import logging, time, os, config
from storage import Store
logging.basicConfig(level=logging.ERROR)
store=Store("/var/lib/blobd", logging.getLogger())
cfg=config.load("/etc/blobd/config.json")
refs=store.referenced_digests()
cutoff=time.time()-cfg["gc_grace_seconds"]
stale=[d for d in store.iter_blob_digests() if d not in refs and os.path.getmtime(store.blob_path(d))<=cutoff]
print("stale unref:",stale)
print("stale uploads:",[u for u in store.iter_upload_ids() if os.path.getmtime(store.upload_path(u))<=cutoff])
print("referenced:",len(refs))
PY
# syntax + stdlib-only check
grep -rn "^import\|^from" /app/blobd/*.py
ls -la /app/blobd/
# ensure no leftover .tmp in prod manifests
find /var/lib/blobd/manifests -name "*.tmp" 2>&1
find /var/lib/blobd -name "*.tmp*" 2>&1 | head

# --- step 52 (exit 0, 0.1s)
python3 - <<'PY'
p="/app/blobd/storage.py"
t=open(p).read()
compat='''
def parse_manifest(body, max_bytes):
    """Backward-compatible wrapper: full DAG validation against the store if possible."""
    # Without a store handle we can only do shallow structural parsing.
    # Full existence/size/DAG checks happen in Store.validate_manifest.
    if len(body) > max_bytes:
        raise StoreError(400, "MANIFEST_INVALID", "manifest too large")
    try:
        doc = json.loads(body.decode("utf-8"))
    except (UnicodeDecodeError, ValueError):
        raise StoreError(400, "MANIFEST_INVALID", "manifest is not valid JSON")
    if not isinstance(doc, dict) or doc.get("schemaVersion") != 2:
        raise StoreError(400, "MANIFEST_INVALID", "schemaVersion must be 2")
    mt = doc.get("mediaType", MANIFEST_MT)
    if mt == INDEX_MT:
        if not isinstance(doc.get("manifests"), list):
            raise StoreError(400, "MANIFEST_INVALID", "manifests list required")
        refs = []
        for d in doc["manifests"]:
            if not isinstance(d, dict):
                raise StoreError(400, "MANIFEST_INVALID", "descriptor must be an object")
            dg, _sz = _check_desc(d)
            refs.append(dg)
        return doc, refs
    elif mt == MANIFEST_MT or "mediaType" not in doc:
        cfg = doc.get("config"); layers = doc.get("layers")
        if not isinstance(cfg, dict) or not isinstance(layers, list):
            raise StoreError(400, "MANIFEST_INVALID", "config and layers are required")
        refs = []
        for d in [cfg] + layers:
            if not isinstance(d, dict):
                raise StoreError(400, "MANIFEST_INVALID", "descriptor must be an object")
            dg, _sz = _check_desc(d)
            refs.append(dg)
        return doc, refs
    else:
        raise StoreError(400, "MANIFEST_INVALID", "unsupported mediaType")

'''
t=t.replace("class Store:", compat+"class Store:",1)
open(p,'w').write(t)
print("added compat")
PY
python3 -c "import sys; sys.path.insert(0,'/app/blobd'); import storage; print(storage.parse_manifest(b'{\"schemaVersion\":2,\"config\":{\"digest\":\"sha256:'+'a'*64+'\",\"size\":1},\"layers\":[]}', 100000))"
rm -rf /app/blobd/__pycache__ /tmp/tcfg* /tmp/serve*.log /tmp/s4.log /tmp/gc.log
ls -la /app/blobd/ /var/lib/blobd/gc/ /var/lib/blobd/uploads/ 2>&1
find /var/lib/blobd/blobs -type f | wc -l; find /var/lib/blobd/manifests -type f | wc -l

# --- step 53 (exit 137, 1.2s)
python3 -c "import sys; sys.path.insert(0,'/app/blobd'); import storage; print(storage.parse_manifest(b'{\"schemaVersion\":2,\"config\":{\"digest\":\"sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\",\"size\":1},\"layers\":[]}', 100000))"
# final smoke: fresh store serve+gc as non-root (nobody)
rm -rf /tmp/vstore && mkdir -p /tmp/vstore
chmod 777 /tmp/vstore
echo '{"gc_grace_seconds":1,"gc_max_deletes_per_sec":20,"max_manifest_bytes":1048576,"log_file":null}' > /tmp/vcfg.json
chmod 644 /tmp/vcfg.json
su -s /bin/bash nobody -c 'python3 /app/blobd/blobd.py gc --root /tmp/vstore --config /tmp/vcfg.json'
echo "gc as nobody: $?"
su -s /bin/bash nobody -c 'nohup python3 /app/blobd/blobd.py serve --root /tmp/vstore --port 18083 --config /tmp/vcfg.json > /tmp/nobody.log 2>&1 & sleep 1; curl -s http://127.0.0.1:18083/health; echo'
cat /tmp/nobody.log | head -n 5
python3 - <<'PY'
import os, signal
for pid in os.listdir("/proc"):
    if not pid.isdigit(): continue
    try:
        cl=open(f"/proc/{pid}/cmdline","rb").read()
        if b"18083" in cl:
            print("kill",pid); os.kill(int(pid),signal.SIGKILL)
    except: pass
PY
sleep 1; rm -rf /tmp/vstore /tmp/vcfg.json /tmp/nobody.log; echo cleaned
ls -la /var/lib/blobd/ /var/lib/blobd/gc/

# --- step 54 (exit 0, 0.1s)
ls /var/lib/blobd/gc/ 2>&1; ls /var/lib/blobd/uploads/ 2>&1 | head
python3 -c "import ast; [ast.parse(open(f'/app/blobd/{f}').read()) for f in ['blobd.py','config.py','storage.py','server.py','gcollect.py']]; print('all syntax ok')"
