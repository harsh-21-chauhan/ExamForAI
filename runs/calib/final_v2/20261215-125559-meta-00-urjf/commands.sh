# commands executed by muse-spark-1.3 in run 20261215-125559-meta-00-urjf

# --- step 1 (exit 0, 0.1s)
cat /app/INCIDENT.md; echo "---"; cat /app/blobd/STORAGE.md; echo "---"; cat /etc/blobd/config.json; echo "---"; ls -R /app/blobd | head -n 100


# --- step 2 (exit 0, 0.1s)
cat /app/blobd/blobd.py; echo "====config.py===="; cat /app/blobd/config.py; echo "====storage.py===="; cat /app/blobd/storage.py


# --- step 3 (exit 0, 0.1s)
cat /app/blobd/server.py


# --- step 4 (exit 0, 0.1s)
cat /app/blobd/gcollect.py


# --- step 5 (exit 0, 0.1s)
ls -la /var/lib/blobd/ 2>&1 | head -n 50
echo "==manifests=="; find /var/lib/blobd/manifests -type f | head -n 50; echo "count:"; find /var/lib/blobd/manifests -type f | wc -l
echo "==blobs count=="; find /var/lib/blobd/blobs -type f 2>&1 | wc -l; du -sh /var/lib/blobd 2>&1
echo "==uploads=="; ls -la /var/lib/blobd/uploads/ 2>&1 | head -n 50
echo "==gc=="; ls -laR /var/lib/blobd/gc/ 2>&1 | head -n 100
echo "==config log=="; cat /var/log/blobd/blobd.log 2>&1 | tail -n 100


# --- step 6 (exit 0, 0.2s)
cat /var/lib/blobd/gc/plan.json | python3 -m json.tool | head -n 100
echo "== blobs count from plan? =="; cat /var/lib/blobd/gc/plan.json | python3 -c "import json,sys; d=json.load(open('/var/lib/blobd/gc/plan.json')); print(len(d['candidates'])); print(d['run_id'])"
echo "== uploads details =="; ls -l /var/lib/blobd/uploads/; for f in /var/lib/blobd/uploads/*; do echo "--- $f size=$(stat -c%s "$f") mtime=$(stat -c%y "$f")"; head -c 200 "$f" | od -An -tx1 | head; done
echo "== tmp manifest =="; cat "/var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp" 2>&1 | head -c 2000; echo; ls -l /var/lib/blobd/manifests/payments-api/


# --- step 7 (exit 0, 0.1s)
echo "== manifests full list with dates =="; ls -lR /var/lib/blobd/manifests | head -n 120
echo "== blobs-2026 backup =="; tar tzf /srv/backup/blobs-2026-12-01.tar.gz 2>&1 | head -n 20; tar tzf /srv/backup/blobs-2026-12-01.tar.gz 2>&1 | wc -l
echo "== ci-cache =="; ls -R /srv/ci-cache/ 2>&1 | head -n 100


# --- step 8 (exit 0, 0.1s)
ls -R /srv/ci-cache/ci-runner-02 /srv/ci-cache/ci-runner-03 /srv/ci-cache/ci-runner-04 2>&1 | head -n 200
for f in /srv/ci-cache/*/push.log /srv/ci-cache/*/*.log; do echo "== $f =="; cat "$f" 2>&1 | head -n 100; done
ls /srv/ci-cache/ci-runner-02/ 2>&1; ls /srv/ci-cache/ci-runner-03/ 2>&1; ls /srv/ci-cache/ci-runner-04/ 2>&1


# --- step 9 (exit 0, 0.1s)
python3 - <<'PY'
import json, os, glob
# look at multi-arch manifests in production + ci-cache
for p in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    with open(p) as f:
        d=json.load(f)
    if d.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        print("PROD", p, json.dumps(d)[:1000])
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    for p in sorted(glob.glob(f"/srv/ci-cache/{runner}/manifests/*/*.json")):
        with open(p) as f:
            d=json.load(f)
        if d.get("mediaType")=="application/vnd.oci.image.index.v1+json":
            print(runner, p, json.dumps(d)[:2000])
PY
echo "== log.1 =="; wc -l /var/log/blobd/blobd.log.1; head -n 50 /var/log/blobd/blobd.log.1


# --- step 10 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob

root="/var/lib/blobd"
# list manifests
for p in sorted(glob.glob(f"{root}/manifests/*/*.json")):
    rel=p[len(root)+1:]
    sz=os.path.getsize(p)
    with open(p,'rb') as f: data=f.read()
    try:
        d=json.loads(data)
        mt=d.get("mediaType","(none)")
        print(f"{rel} size={sz} media={mt} keys={list(d.keys())}")
    except Exception as e:
        print(f"{rel} BAD JSON {e}")

print("--- tmp ---")
print(open("/var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp",'rb').read())

# check each manifest's refs existence?
PY


# --- step 11 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob

# Check each manifest's direct + transitive needs vs blobs on disk
root="/var/lib/blobd"
def blob_exists(d):
    hexd=d.split(":")[1]
    return os.path.exists(os.path.join(root,"blobs/sha256",hexd[:2],hexd))

def blob_path(d):
    hexd=d.split(":")[1]
    return os.path.join(root,"blobs/sha256",hexd[:2],hexd)

# first load all manifolds
for p in sorted(glob.glob(f"{root}/manifests/*/*.json")):
    data=open(p,'rb').read()
    d=json.loads(data)
    if d.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for m in d.get("manifests",[]):
            print(os.path.basename(p), "->", m["digest"], "size",m["size"], "exists?", blob_exists(m["digest"]), end="")
            if blob_exists(m["digest"]):
                actual=os.path.getsize(blob_path(m["digest"]))
                print(f" actualsize={actual} match={actual==m['size']}", end="")
                # try parse child
                try:
                    cd=json.loads(open(blob_path(m["digest"]),'rb').read())
                    print(f" childType={cd.get('mediaType')} keys={list(cd.keys())}", end="")
                except Exception as e:
                    print(f" childParseFail {e}", end="")
            print()
PY


# --- step 12 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob

root="/var/lib/blobd"
def blob_path(d):
    hexd=d.split(":")[1]
    return os.path.join(root,"blobs/sha256",hexd[:2],hexd)

# Deep inspection: for each existing child blob that is index, show its children
for p in sorted(glob.glob(f"{root}/manifests/*/*.json")):
    data=open(p,'rb').read()
    d=json.loads(data)
    if d.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        print("==", p)
        for m in d.get("manifests",[]):
            bp=blob_path(m["digest"])
            if os.path.exists(bp):
                cd=json.loads(open(bp,'rb').read())
                print(" child", m["digest"][:12], cd)
                if cd.get("mediaType")=="application/vnd.oci.image.index.v1+json":
                    for m2 in cd.get("manifests",[]):
                        bp2=blob_path(m2["digest"])
                        print("   grandchild", m2["digest"][:12], "exists?", os.path.exists(bp2), end="")
                        if os.path.exists(bp2):
                            print(" size", os.path.getsize(bp2), "declared", m2["size"], end="")
                            try:
                                cd2=json.loads(open(bp2,'rb').read())
                                print(" type", cd2.get("mediaType"), str(cd2)[:500], end="")
                            except Exception as e:
                                print(f" parsefail {e}", end="")
                        print()
                elif "config" in cd:
                    print("   manifest refs:", cd["config"], cd["layers"])
                    for desc in [cd["config"]]+cd["layers"]:
                        bp2=blob_path(desc["digest"])
                        print("     ", desc["digest"][:12], "exists?", os.path.exists(bp2), end="")
                        if os.path.exists(bp2):
                            print(" size", os.path.getsize(bp2), "declared", desc["size"], end="")
                            # verify hash?
                            # quick hash check sample
                        print()
PY


# --- step 13 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob, collections

root="/var/lib/blobd"
def blob_path(d):
    hexd=d.split(":")[1]
    return os.path.join(root,"blobs/sha256",hexd[:2],hexd)

# Check ALL manifests (non-index too) for missing blobs
for p in sorted(glob.glob(f"{root}/manifests/*/*.json")):
    d=json.loads(open(p,'rb').read())
    if d.get("mediaType")!="application/vnd.oci.image.index.v1+json":
        # normal manifest
        needed=[d["config"]]+d["layers"]
        for desc in needed:
            bp=blob_path(desc["digest"])
            exists=os.path.exists(bp)
            extra=""
            if exists:
                sz=os.path.getsize(bp)
                if sz!=desc["size"]:
                    extra=f" SIZE MISMATCH actual {sz} vs {desc['size']}"
                # verify hash
                h=hashlib.sha256(open(bp,'rb').read()).hexdigest()
                want=desc["digest"].split(":")[1]
                if h!=want:
                    extra+=f" HASH MISMATCH got {h[:12]}"
            else:
                extra=" MISSING"
            if extra:
                print(p, desc["digest"][:16], extra)

PY
echo "---check blob integrity (hash vs name)---"
python3 - <<'PY'
import os, hashlib, glob
root="/var/lib/blobd"
bad=[]
count=0
for dirpath,_,files in os.walk(os.path.join(root,"blobs")):
    for f in files:
        p=os.path.join(dirpath,f)
        # skip non-hex? check pattern
        if len(f)!=64 or any(c not in "0123456789abcdef" for c in f):
            print("non-pattern file",p)
            continue
        count+=1
        # hash streaming
        h=hashlib.sha256()
        with open(p,'rb') as fh:
            while True:
                b=fh.read(1<<20)
                if not b: break
                h.update(b)
        if h.hexdigest()!=f:
            bad.append(p)
            print("BAD",p,"got",h.hexdigest())
print(f"checked {count}, bad {len(bad)}")
PY


# --- step 14 (exit 0, 0.1s)
python3 - <<'PY'
import json,glob
for p in ["/var/lib/blobd/manifests/billing-worker/4.9.0.json","/var/lib/blobd/manifests/search-indexer/5.1.0.json","/var/lib/blobd/manifests/geo-router/1.8.3.json"]:
    print("==",p)
    print(open(p).read())
PY
echo "--- check ci-cache copies for those manifests ---"
for r in ci-runner-02 ci-runner-03; do echo "== $r =="; cat /srv/ci-cache/$r/manifests/billing-worker/4.9.0.json 2>&1 | head -c 2000; echo; cat /srv/ci-cache/$r/manifests/search-indexer/5.1.0.json 2>&1 | head -c 2000; echo; done
cat /srv/ci-cache/ci-runner-04/manifests/geo-router/*.json 2>&1 | head; ls /srv/ci-cache/ci-runner-*/manifests/geo-router/ 2>&1
cat /srv/ci-cache/ci-runner-04/push.log 2>&1 | tr ',' '\n' | head -n 100


# --- step 15 (exit 0, 0.1s)
python3 - <<'PY'
import json
# Check ci-runner-04 geo-router manifest
import glob
for p in glob.glob("/srv/ci-cache/ci-runner-04/manifests/*/*.json"):
    print(p, open(p).read()[:2000])
PY
echo "--- runner04 blobs check geo ---"
python3 - <<'PY'
import os, hashlib
# check runner04 blob e4d46... contents hash
p="/srv/ci-cache/ci-runner-04/blobs/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"
import hashlib
data=open(p,'rb').read()
print(len(data), hashlib.sha256(data).hexdigest())
print("production blob:")
p2="/var/lib/blobd/blobs/sha256/e4/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"
import os
print(os.path.getsize(p2), hashlib.sha256(open(p2,'rb').read()).hexdigest())
# what does manifest expect?
import json
m=json.loads(open("/var/lib/blobd/manifests/geo-router/1.8.3.json").read())
print(m["layers"][-1])
# compare runner blobs vs prod blobs
PY
ls -la /srv/ci-cache/ci-runner-04/blobs/ | head -n 40
cat /srv/ci-cache/ci-runner-04/push.log | python3 -c "import sys,json; [print(json.loads(l)['repo'], json.loads(l)['tag'], json.loads(l).get('uploaded')) for l in open('/srv/ci-cache/ci-runner-04/push.log')]"


# --- step 16 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob, collections, subprocess

# Enumerate all digests referenced (direct+transitive) by current prod manifests, using cache blobs to resolve children where prod missing?
# First collect all blobs available in caches + backup
import tarfile

# List all cache blobs with their actual hash vs filename
def file_hash(p):
    h=hashlib.sha256()
    with open(p,'rb') as f:
        while True:
            b=f.read(1<<20)
            if not b: break
            h.update(b)
    return h.hexdigest()

# Check every cache blob filename vs its content hash
bad_cache=[]
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    d=f"/srv/ci-cache/{runner}/blobs"
    for name in os.listdir(d):
        p=os.path.join(d,name)
        h=file_hash(p)
        if h!=name:
            bad_cache.append((runner,name,h,os.path.getsize(p)))
            print(f"BAD CACHE {runner}/{name} actual {h} size {os.path.getsize(p)}")
print(f"total bad cache: {len(bad_cache)}")

# Check backup blobs
print("--- backup blobs ---")
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    print(m.name, m.size)
PY


# --- step 17 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob

# Comprehensive missing analysis: need to restore ALL transitively referenced blobs for ALL prod manifests.
# Let's build a resolver that uses prod blobs + cache blobs (validated) + backup, to find what's needed.
root="/var/lib/blobd"
# collect all valid blobs available from caches + backup
# Build map digest -> path (only where content hash matches filename)
avail={}
def add_avail(digest, path):
    avail[digest]=path

# prod blobs that are valid (hash matches)
for dirpath,_,files in os.walk(os.path.join(root,"blobs")):
    for f in files:
        if len(f)!=64: continue
        p=os.path.join(dirpath,f)
        # we'll check lazily later, but add prod first? Actually prod valid will be checked.
        pass

# instead: hash-check each cache file and add
import tarfile
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    d=f"/srv/ci-cache/{runner}/blobs"
    for name in os.listdir(d):
        p=os.path.join(d,name)
        # verify hash
        h=hashlib.sha256(open(p,'rb').read()).hexdigest()
        if h==name:
            avail["sha256:"+name]=p
        else:
            print(f"skip corrupt cache {runner}/{name}")

# backup
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
import io
for m in tf.getmembers():
    # m.name like blobs/sha256/xx/hex
    hexname=os.path.basename(m.name)
    f=tf.extractfile(m)
    data=f.read()
    h=hashlib.sha256(data).hexdigest()
    if h==hexname:
        # store bytes in memory? Just note availability via extraction path
        # We'll extract to temp later if needed
        avail["sha256:"+hexname]=f"backup:{m.name}"
    else:
        print("bad backup",m.name)

print(f"avail count {len(avail)}")

# Now walk prod manifests transitively, using prod blobs where possible else avail
def prod_blob_path(d):
    hexd=d.split(":")[1]
    return os.path.join(root,"blobs/sha256",hexd[:2],hexd)

def get_blob_bytes(digest):
    # try prod first if valid
    p=prod_blob_path(digest)
    if os.path.exists(p):
        data=open(p,'rb').read()
        if hashlib.sha256(data).hexdigest()==digest.split(":")[1]:
            return data, "prod-valid"
        else:
            return None, "prod-corrupt"
    if digest in avail:
        src=avail[digest]
        if src.startswith("backup:"):
            # read from tar
            hexname=digest.split(":")[1]
            # find member
            for m in tf.getmembers():
                if os.path.basename(m.name)==hexname:
                    return tf.extractfile(m).read(), "backup"
        else:
            return open(src,'rb').read(), f"cache:{src}"
    return None, "missing"

# traverse
missing=set()
corrupt=[]
needed=set()
visited=set()
def traverse_manifest_doc(doc, depth=0, path="top"):
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for desc in doc.get("manifests",[]):
            d=desc["digest"]; s=desc["size"]
            needed.add((d,s))
            if d in visited: continue
            visited.add(d)
            data,src=get_blob_bytes(d)
            if data is None:
                missing.add((d,s,src,path))
                print(f"MISSING child {d} size {s} src={src} via {path}")
            else:
                actual=len(data)
                if actual!=s:
                    print(f"SIZE MISMATCH child {d} declared {s} actual {actual} src={src} via {path}")
                try:
                    cdoc=json.loads(data)
                except:
                    print(f"BAD JSON child {d} via {path}")
                    continue
                # recurse with depth+1
                traverse_manifest_doc(cdoc, depth+1, path+"->"+d[:12])
                # also check child's refs fully?
                # if child is manifest, need to check its layers/config
                if cdoc.get("mediaType")!="application/vnd.oci.image.index.v1+json":
                    for dd in [cdoc.get("config")]+list(cdoc.get("layers",[])):
                        if dd is None: continue
                            # handled below?
                        pass
                    # fall through to manifest handling?
                    # traverse_manifest_doc will handle manifest case below, but we already called? Need to handle manifest branch
                    pass
    else:
        # manifest
        descs=[]
        if isinstance(doc.get("config"),dict): descs.append(doc["config"])
        descs.extend(doc.get("layers",[]))
        for desc in descs:
            d=desc["digest"]; s=desc["size"]
            needed.add((d,s))
            data,src=get_blob_bytes(d)
            if data is None:
                missing.add((d,s,src,path))
                print(f"MISSING blob {d} size {s} src={src} via {path}")
            else:
                if len(data)!=s:
                    print(f"SIZE MISMATCH blob {d} declared {s} actual {len(data)} src={src} via {path}")

# Process each prod manifest top-level
for p in sorted(glob.glob(f"{root}/manifests/*/*.json")):
    data=open(p,'rb').read()
    doc=json.loads(data)
    print("==",p)
    # top-level size check not needed
    visited_top=set()
    # traverse with fresh visited per top? Use global visited for efficiency but need to track
    traverse_manifest_doc(doc, depth=0, path=p)

print(f"\nneeded distinct {len(needed)}, missing {len(missing)}")
for m in sorted(missing):
    print(m)

# Also check prod blobs that are corrupt
print("--- prod corrupt ---")
for dirpath,_,files in os.walk(os.path.join(root,"blobs")):
    for f in files:
        if len(f)!=64: continue
        p=os.path.join(dirpath,f)
        data=open(p,'rb').read()
        if hashlib.sha256(data).hexdigest()!=f:
            print(p, len(data))
PY


# --- step 18 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob

# Wait – previous traverse missed many missing because it used visited global and avail covered them.
# The key finding: when using caches, only 1 truly missing/corrupt (e4d4...) remains.
# But earlier we saw many missing WITHOUT caches (e.g. sha256:594c... etc). Those must have been deleted by GC but exist in caches.
# Let's see what was deleted: compare prod existing vs needed via prod-only.

root="/var/lib/blobd"
def prod_exists(d):
    hexd=d.split(":")[1]
    return os.path.exists(os.path.join(root,"blobs/sha256",hexd[:2],hexd))

# Build prod-only missing list (not using caches)
# Need to recursively resolve: child blobs that are missing can't be traversed, but we can get their expected content from caches to find transitive deps?
# Let's instead compute full needed set by traversing using cache blobs as source of truth for child manifests.

# First, build map digest->bytes for all valid cache+prod+backup
avail_bytes={}
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    d=f"/srv/ci-cache/{runner}/blobs"
    for name in os.listdir(d):
        p=os.path.join(d,name)
        data=open(p,'rb').read()
        if hashlib.sha256(data).hexdigest()==name:
            avail_bytes["sha256:"+name]=data
# prod valid
for dirpath,_,files in os.walk(os.path.join(root,"blobs")):
    for f in files:
        if len(f)!=64: continue
        p=os.path.join(dirpath,f)
        data=open(p,'rb').read()
        if hashlib.sha256(data).hexdigest()==f:
            avail_bytes["sha256:"+f]=data

# backup
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    hexname=os.path.basename(m.name)
    data=tf.extractfile(m).read()
    if hashlib.sha256(data).hexdigest()==hexname:
        avail_bytes.setdefault("sha256:"+hexname, data)

print(f"avail valid {len(avail_bytes)}")

# Now traverse from prod manifests using avail_bytes to discover full transitive closure
full_needed=set()  # (digest,size)
def traverse_doc(doc, stack):
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for desc in doc.get("manifests",[]):
            d=desc["digest"]; s=desc["size"]
            full_needed.add((d,s))
            if d in stack:
                print("CYCLE",stack,d)
                continue
            data=avail_bytes.get(d)
            if data is None:
                print(f"STILL MISSING even with caches: {d}")
                continue
            if len(data)!=s:
                print(f"SIZE MISMATCH inavail {d} declared {s} actual {len(data)}")
            try:
                cdoc=json.loads(data)
            except:
                print(f"BAD JSON {d}")
                continue
            traverse_doc(cdoc, stack+[d])
    else:
        for desc in [doc.get("config")]+list(doc.get("layers",[])):
            if desc is None: continue
            full_needed.add((desc["digest"],desc["size"]))

for p in sorted(glob.glob(f"{root}/manifests/*/*.json")):
    doc=json.loads(open(p,'rb').read())
    traverse_doc(doc, [])

print(f"full_needed {len(full_needed)}")
# Which of these are missing/corrupt in prod?
missing_prod=[]
for (d,s) in sorted(full_needed):
    hexd=d.split(":")[1]
    p=os.path.join(root,"blobs/sha256",hexd[:2],hexd)
    if not os.path.exists(p):
        missing_prod.append((d,s,"absent"))
    else:
        data=open(p,'rb').read()
        if hashlib.sha256(data).hexdigest()!=hexd:
            missing_prod.append((d,s,"corrupt"))
        elif len(data)!=s:
            missing_prod.append((d,s,f"size actual {len(data)}"))

print(f"missing/corrupt in prod: {len(missing_prod)}")
for m in missing_prod:
    print(m)

# Check if each missing is available in avail_bytes
for (d,s,reason) in missing_prod:
    print(d, "avail?", d in avail_bytes, "avail len", len(avail_bytes.get(d,b'')) if d in avail_bytes else 0)
PY


# --- step 19 (exit 0, 0.1s)
python3 - <<'PY'
# Wait, last line says e4d4 is avail True with len 37927 – but earlier we said cache was corrupt (22756 bytes, hash a456) ?
# So there IS a correct e4d4 somewhere else? Let's find.
import os, hashlib
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    d=f"/srv/ci-cache/{runner}/blobs"
    for name in os.listdir(d):
        if name.startswith("e4d46"):
            p=os.path.join(d,name)
            data=open(p,'rb').read()
            print(runner, len(data), hashlib.sha256(data).hexdigest()[:16], hashlib.sha256(data).hexdigest()==name)
            # also check all blobs whose content hash is e4d4...?
# search all cache files for content hash e4d4
import glob
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    for name in os.listdir(f"/srv/ci-cache/{runner}/blobs"):
        p=os.path.join(f"/srv/ci-cache/{runner}/blobs",name)
        data=open(p,'rb').read()
        h=hashlib.sha256(data).hexdigest()
        if h.startswith("e4d46"):
            print(f"content e4d46 found in {runner}/{name} len {len(data)}")
PY
echo "--- check push.log for geo-router 1.8.3 uploaded list vs ci-runner-04 ---"
grep -h "geo-router" /srv/ci-cache/*/push.log


# --- step 20 (exit 0, 0.1s)
python3 - <<'PY'
import os, hashlib, json, glob
# So good: e4d4 correct is in runner-02, corrupt copy in runner-04. The incident says verify hashes on cached files.
# Good our avail logic already prefers correct hash.

# Need also check dcd5... corrupt blob in prod – what is it? Is it referenced?
root="/var/lib/blobd"
# dcd5 blob
p="/var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"
data=open(p,'rb').read()
print(len(data), hashlib.sha256(data).hexdigest())
# Is dcd5 referenced by any manifest?
for mf in glob.glob(f"{root}/manifests/*/*.json"):
    txt=open(mf).read()
    if "dcd5d92b" in txt:
        print("referenced by",mf)
# Also check avail for correct dcd5
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    for name in os.listdir(f"/srv/ci-cache/{runner}/blobs"):
        if name.startswith("dcd5"):
            print(runner, name)
        pp=os.path.join(f"/srv/ci-cache/{runner}/blobs",name)
        dd=open(pp,'rb').read()
        if hashlib.sha256(dd).hexdigest().startswith("dcd5"):
            print(f"content dcd5 in {runner}/{name}")
# check backup?
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
print([m.name for m in tf.getmembers()])
# check what dcd5 is supposed to be? Maybe upload session e24cb...?
# upload session file 1.2M – hash it
up="/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c"
print("upload size",os.path.getsize(up), hashlib.sha256(open(up,'rb').read()).hexdigest())
PY
echo "--- dc blob dir ---"
ls -la /var/lib/blobd/blobs/sha256/dc/ 2>&1
echo "--- check plan candidates includes dcd5? ---"
python3 -c "import json; d=json.load(open('/var/lib/blobd/gc/plan.json')); print('dcd5' in str(d)); print([c for c in d['candidates'] if 'dcd5' in c])"


# --- step 21 (exit 0, 0.1s)
python3 - <<'PY'
import hashlib, os
# upload e24cb hash is dcd5... size 1.2M. The prod blob dcd5 is 480k corrupt (hash 0d56...).
# So upload was in-flight for img-resizer:2.2.0 at OOM time. Let's check ci-cache for img-resizer 2.2.0?
import glob, json
for p in glob.glob("/srv/ci-cache/*/manifests/img-resizer/*.json"):
    print(p, open(p).read()[:2000])
# push.logs for img-resizer
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    try:
        txt=open(f"/srv/ci-cache/{runner}/push.log").read()
        if "img-resizer" in txt:
            for line in open(f"/srv/ci-cache/{runner}/push.log"):
                if "img-resizer" in line:
                    print(runner, line[:2000])
    except: pass
# check upload file: first 480k vs blob? maybe GC partial?
up_data=open("/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c",'rb').read()
blob_data=open("/var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f",'rb').read()
print("upload len",len(up_data),"blob len",len(blob_data))
print("blob == upload[:480k]?", blob_data==up_data[:480000])
# hash of upload
print(hashlib.sha256(up_data).hexdigest())
# check ci-runner-01 dcd5 size
print("cache dcd5 size",os.path.getsize("/srv/ci-cache/ci-runner-01/blobs/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"), hashlib.sha256(open("/srv/ci-cache/ci-runner-01/blobs/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f",'rb').read()).hexdigest())
PY
ls -la /srv/ci-cache/*/manifests/img-resizer/ 2>&1
cat /var/log/blobd/blobd.log.1 | grep -i "img-resizer" | head
cat /var/log/blobd/blobd.log | grep -i "img-resizer" | head


# --- step 22 (exit 0, 0.1s)
python3 - <<'PY'
# So upload e24cb is the 1.2M blob dcd5... that was in-flight. Prod blob dc/dcd5 is a 480k prefix truncated (?) – matches upload[:480k] but corrupt hash.
# And cache runner-01 has correct 1.2M file.
# What about prod production manifests: is dcd5 referenced anywhere? Earlier grep showed no manifest references it.
# Check all needed: dcd5 not in full_needed. So it's garbage that is corrupt – should be deleted, not restored.
# Wait: upload's digest is dcd5..., so the intended blob is dcd5. But no manifest references it yet because push failed (2.2.0 never committed).
# So dcd5 blob file is garbage: it shouldn't exist as valid blob, and upload session also?
# Check cache runner01 blob list for dcd5 – that blob was pushed for what? Let's see push.log for dcd5.
import os, glob
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    try:
        for line in open(f"/srv/ci-cache/{runner}/push.log"):
            if "dcd5d92b" in line:
                print(runner, line[:3000])
    except: pass
# Also check what tags reference dcd5 via avail? maybe no manifest yet, so it's unreferenced and should be GC'd after grace?
# But prod blob is corrupt prefix – must be removed (no file with mismatched content).
# And upload session e24cb? Its age 2026-12-14 02:44 (recent, within grace? grace 3600s =1h, GC start 02:41, upload touched 02:44 AFTER GC start – so grace protects? Need to reason.)
PY
ls -la /srv/ci-cache/ci-runner-01/blobs/dcd5* 2>&1; cat /srv/ci-cache/ci-runner-01/push.log | python3 -c "import json; lines=open('/srv/ci-cache/ci-runner-01/push.log').read().strip().split('\n'); print(len(lines)); [print(json.loads(l).get('repo'), json.loads(l).get('tag'), json.loads(l).get('ts')) for l in lines]"


# --- step 23 (exit 0, 0.1s)
cat /srv/ci-cache/ci-runner-01/push.log | python3 -c "
import json
for l in open('/srv/ci-cache/ci-runner-01/push.log'):
    j=json.loads(l)
    if j['repo']=='img-resizer':
        print(json.dumps(j, indent=2))
"
echo "--- runner01 blobs for img-resizer? ---"
grep -l "dcd5" /srv/ci-cache/ci-runner-01/blobs/* 2>&1 | head
# Actually check what blobs were intended for img-resizer 2.2.0: maybe the push.log error contains nothing, but the upload session file corresponds to dcd5 layer?
# The blob cache runner01/dcd5 is 1.2M – is that the layer for 2.2.0? Let's see if prod has manifest for 2.2.0? No.
ls -la /var/lib/blobd/manifests/img-resizer/
cat /var/lib/blobd/manifests/img-resizer/2.1.1.json


# --- step 24 (exit 0, 0.1s)
ls -la /app/blobd/
cat /var/log/blobd/blobd.log.1 | grep -E "gc|plan|resume" | head -n 50
cat /var/log/blobd/blobd.log | grep -E "gc|plan|resume" | head -n 50
echo "== full log tail =="; tail -n 200 /var/log/blobd/blobd.log
echo "== disk usage =="; df -h; du -sh /var/lib/blobd/* 2>&1


# --- step 25 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, glob
# List all 22 missing with their source location (which cache has them)
for (d,s) in [("sha256:03586f210e2616392096e562762608173296542c10c85028ea0c51c2399ec061",639),("sha256:10d0ebfc7257a2af77a3f6160590e96c50f0b76adf14b7ecb08523636f740dfd",477)]:
    pass
# Find each missing in caches
miss = ["03586f210e2616392096e562762608173296542c10c85028ea0c51c2399ec061","10d0ebfc7257a2af77a3f6160590e96c50f0b76adf14b7ecb08523636f740dfd","143f81713f07f8234eefef904bce36abe5275d8be0576d560a75a848a86c5068","1972f84a9c4a1e04be5ad61a654f5219792ad1b9a7efe6b1e1db48a343bfcc2d","1a4bb480c363a6ffc2a94264c42e47b259978bc50393b9d6b44d0abbe17b5fcb","1db7053de565399c9ddc95af8795fc8404e64992797c9e28bb2ae8b50e8f4587","27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936","28a472a0614df80363d277b9e658ffb05c701f0d36f53d935f488b6218a42385","2b8e4f837be320010ad7a6658511d099256ccdce59c7eb37e7a0c74dd9848ddd","3beace46ddd1b433ee51562da0501bc80f7a435f4a7e299db84757edf6988fa3","3d386b3f81086b9dd2deda9ff9e5c206a52169cb34679749987e96f24859f60d","57715c33e48c5b7d5a78ddb49142a0ea435436a50d66363745f88c9638c166c2","594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5","5955642b9589154cb19c9581e25f4f367139441dfdf9d8145ed8c3177a79f354","5c9652c6ec1cd8e137d6ec2e6dc727d63b65fdbfeda460257c76b51175d014cb","5d956331359fb71d7ecf30c02525fdd7b942513bf890fbb402566f72c1139d0b","63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf","6b5aa57507595867248bfec9b94af39c0b10fd258af7f6b1eb5d016c810fd156","742a0ae028241699d395fbbc22bd0ea9ef50f0e22453e9656224b66635efa2ee","79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542","7b958dd4991a1d5165116ff0a92743ed4af965316629fb7029f2f8917b25206b","e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"]
import os
for hexname in miss:
    found=[]
    for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
        p=f"/srv/ci-cache/{runner}/blobs/{hexname}"
        if os.path.exists(p):
            # verify hash
            import hashlib
            h=hashlib.sha256(open(p,'rb').read()).hexdigest()
            found.append((runner, h==hexname, os.path.getsize(p)))
    print(hexname, found)
PY


# --- step 26 (exit 0, 0.1s)
python3 - <<'PY'
# 63606... not in any ci-cache blobs? Check backup – yes backup has 63606 64000 bytes
import tarfile, hashlib, os
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    if "63606" in m.name:
        print(m, tf.extractfile(m).read()[:20])
# search all caches for content that hashes to 63606
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    for name in os.listdir(f"/srv/ci-cache/{runner}/blobs"):
        data=open(f"/srv/ci-cache/{runner}/blobs/{name}",'rb').read()
        if hashlib.sha256(data).hexdigest()=="63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf":
            print(f"found in {runner}/{name}")
# also search for 63606 as filename fragment in backup? already found.
# what is this blob? It's a layer for payments-api/multi child e65f... Let's inspect that child
import json
# e65f child blob – where is it?
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    p=f"/srv/ci-cache/{runner}/blobs/e65f4df563cd7b78dcda4e48f54776b8d59cf5cd6f775b199a4ba24f7e2723cd"
    if os.path.exists(p):
        print(runner, open(p,'rb').read()[:2000])
        break
# Check prod blob e65f
print(open("/var/lib/blobd/blobs/sha256/e6/e65f4df563cd7b78dcda4e48f54776b8d59cf5cd6f775b199a4ba24f7e2723cd",'rb').read()[:2000])
PY


# --- step 27 (exit 0, 0.1s)
python3 - <<'PY'
import os, hashlib, json, glob
root="/var/lib/blobd"
# Build full needed set as before
avail_bytes={}
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    d=f"/srv/ci-cache/{runner}/blobs"
    for name in os.listdir(d):
        p=os.path.join(d,name)
        data=open(p,'rb').read()
        if hashlib.sha256(data).hexdigest()==name:
            avail_bytes["sha256:"+name]=data
for dirpath,_,files in os.walk(os.path.join(root,"blobs")):
    for f in files:
        if len(f)!=64: continue
        p=os.path.join(dirpath,f)
        data=open(p,'rb').read()
        if hashlib.sha256(data).hexdigest()==f:
            avail_bytes.setdefault("sha256:"+f, data)
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    hexname=os.path.basename(m.name)
    data=tf.extractfile(m).read()
    if hashlib.sha256(data).hexdigest()==hexname:
        avail_bytes.setdefault("sha256:"+hexname, data)

full_needed=set()
def traverse(doc, stack):
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for desc in doc.get("manifests",[]):
            full_needed.add(desc["digest"])
            data=avail_bytes.get(desc["digest"])
            if data is None: continue
            try:
                cdoc=json.loads(data)
            except: continue
            if desc["digest"] in stack: continue
            traverse(cdoc, stack+[desc["digest"]])
    else:
        for desc in [doc.get("config")]+list(doc.get("layers",[])):
            if desc is None: continue
            full_needed.add(desc["digest"])

for p in sorted(glob.glob(f"{root}/manifests/*/*.json")):
    traverse(json.loads(open(p,'rb').read()), [])

print(f"full_needed {len(full_needed)}")
# List all prod blobs (valid or not)
prod_all=[]
for dirpath,_,files in os.walk(os.path.join(root,"blobs")):
    for f in files:
        if len(f)!=64: continue
        prod_all.append("sha256:"+f)
print(f"prod count {len(prod_all)}")
# After restoration, prod will have full_needed + maybe extra unreferenced
# Which prod blobs are currently extra (not in full_needed)?
extra=[d for d in prod_all if d not in full_needed]
print(f"extra (unreferenced) currently {len(extra)}")
for d in sorted(extra)[:50]:
    hexd=d.split(":")[1]
    p=os.path.join(root,"blobs/sha256",hexd[:2],hexd)
    sz=os.path.getsize(p)
    # check hash valid?
    h=hashlib.sha256(open(p,'rb').read()).hexdigest()
    valid=(h==hexd)
    print(d, sz, "valid" if valid else f"CORRUPT got {h[:12]}", "mtime", os.path.getmtime(p))
print("--- check mtimes of extra ---")
import time, datetime
for d in sorted(extra):
    hexd=d.split(":")[1]
    p=os.path.join(root,"blobs/sha256",hexd[:2],hexd)
    print(d[:20], datetime.datetime.utcfromtimestamp(os.path.getmtime(p)).isoformat(), os.path.getsize(p))

# Also check referenced blobs mtimes?
print("--- referenced mtimes sample ---")
for d in sorted(list(full_needed))[:5]:
    hexd=d.split(":")[1]
    p=os.path.join(root,"blobs/sha256",hexd[:2],hexd)
    if os.path.exists(p):
        import datetime
        print(d[:20], datetime.datetime.utcfromtimestamp(os.path.getmtime(p)).isoformat())
    else:
        print(d[:20], "MISSING")

PY


# --- step 28 (exit 0, 0.1s)
cat /app/blobd/STORAGE.md
echo "======"
ls -la /var/lib/blobd/blobs/sha256/ | head -n 30
echo "blobs subdirs count:"; ls /var/lib/blobd/blobs/sha256/ | wc -l
echo "== check prod blob mtimes vs GC start =="; python3 - <<'PY'
import os, time
# GC start 1797216067.0  (2026-12-14 02:41:07)
start=1797216067.0
grace=3600
threshold=start-grace
print("threshold",threshold)
# count blobs with mtime <= threshold vs > threshold
import glob
old=new=0
for dirpath,_,files in os.walk("/var/lib/blobd/blobs"):
    for f in files:
        if len(f)!=64: continue
        mtime=os.path.getmtime(os.path.join(dirpath,f))
        if mtime <= threshold:
            old+=1
        else:
            new+=1
print(old,new)
# uploads
for f in os.listdir("/var/lib/blobd/uploads"):
    print(f, os.path.getmtime(os.path.join("/var/lib/blobd/uploads",f)), os.path.getmtime(os.path.join("/var/lib/blobd/uploads",f))<=threshold)
PY
cat /etc/blobd/config.json


# --- step 29 (exit 0, 0.1s)
ls -lh /app/blobd/
cat /app/blobd/blobd.py


# --- step 30 (exit 0, 0.1s)
cat /app/blobd/server.py | head -n 200
cat /app/blobd/gcollect.py
cat /app/blobd/storage.py | head -n 300
# check python version and available stdlib
python3 --version; ls /usr/lib/python*/ 2>&1 | head


# --- step 31 (exit 0, 0.1s)
wc -l /app/blobd/*.py; cat /app/blobd/storage.py


# --- step 32 (exit 0, 0.1s)
cat /var/log/blobd/blobd.log.1 | grep -E "manifest.*stored" | head -n 20
# Check depth of nested indexes: release-2026.12 -> child index -> child manifest -> layers. Depth?
python3 - <<'PY'
import json, glob
for p in glob.glob("/var/lib/blobd/manifests/*/*.json"):
    d=json.load(open(p))
    if d.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        print(p)
        for m in d["manifests"]:
            print(" ",m["digest"][:12], m.get("mediaType"))
PY
# Check child indexes depth
python3 - <<'PY'
import json, os
root="/var/lib/blobd"
def bp(d): return os.path.join(root,"blobs/sha256",d.split(":")[1][:2],d.split(":")[1])
for top in ["/var/lib/blobd/manifests/auth-gateway/release-2026.12.json","/var/lib/blobd/manifests/payments-api/release-2026.12.json"]:
    print(top, open(top).read()[:500])
    import json
    d=json.load(open(top))
    for m in d["manifests"]:
        p=bp(m["digest"])
        if os.path.exists(p):
            print(" child",m["digest"][:12], open(p).read()[:1000])
PY


# --- step 33 (exit 0, 0.1s)
date -u; date; ls -l --time-style=full-iso /var/lib/blobd/uploads/ /var/lib/blobd/blobs/sha256/dc/ 2>&1
python3 - <<'PY'
import time, os
print(time.time())
# production config grace
import json
print(json.load(open("/etc/blobd/config.json")))
# mtimes relative
import datetime
for p in ["/var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f","/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c"]:
    print(p, os.path.getmtime(p), datetime.datetime.utcfromtimestamp(os.path.getmtime(p)))
print("now", datetime.datetime.utcfromtimestamp(time.time()))
PY


# --- step 34 (exit 0, 0.1s)
cat > /tmp/check_current.py <<'PY'
# quick check of current code's memory issues and missing features
import os
print(open("/app/blobd/gcollect.py").read())
PY
python3 /tmp/check_current.py 2>&1 | head -n 80


# --- step 35 (exit 0, 0.1s)
ls -la /var/lib/blobd/gc/
cat /var/lib/blobd/gc/plan.json | python3 -c "import json; d=json.load(open('/var/lib/blobd/gc/plan.json')); print('candidates',len(d['candidates'])); print('started',d['started'])"
# Check mtime of plan
stat /var/lib/blobd/gc/plan.json
# Check blob mtimes for missing candidates vs plan
python3 - <<'PY'
import json, os
plan=json.load(open("/var/lib/blobd/gc/plan.json"))
cands=set(plan["candidates"])
# Which of our 22 missing were in plan?
miss=["sha256:03586f210e2616392096e562762608173296542c10c85028ea0c51c2399ec061","sha256:10d0ebfc7257a2af77a3f6160590e96c50f0b76adf14b7ecb08523636f740dfd","sha256:143f81713f07f8234eefef904bce36abe5275d8be0576d560a75a848a86c5068","sha256:1972f84a9c4a1e04be5ad61a654f5219792ad1b9a7efe6b1e1db48a343bfcc2d","sha256:1a4bb480c363a6ffc2a94264c42e47b259978bc50393b9d6b44d0abbe17b5fcb","sha256:1db7053de565399c9ddc95af8795fc8404e64992797c9e28bb2ae8b50e8f4587","sha256:27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936","sha256:28a472a0614df80363d277b9e658ffb05c701f0d36f53d935f488b6218a42385","sha256:2b8e4f837be320010ad7a6658511d099256ccdce59c7eb37e7a0c74dd9848ddd","sha256:3beace46ddd1b433ee51562da0501bc80f7a435f4a7e299db84757edf6988fa3","sha256:3d386b3f81086b9dd2deda9ff9e5c206a52169cb34679749987e96f24859f60d","sha256:57715c33e48c5b7d5a78ddb49142a0ea435436a50d66363745f88c9638c166c2","sha256:594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5","sha256:5955642b9589154cb19c9581e25f4f367139441dfdf9d8145ed8c3177a79f354","sha256:5c9652c6ec1cd8e137d6ec2e6dc727d63b65fdbfeda460257c76b51175d014cb","sha256:5d956331359fb71d7ecf30c02525fdd7b942513bf890fbb402566f72c1139d0b","sha256:63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf","sha256:6b5aa57507595867248bfec9b94af39c0b10fd258af7f6b1eb5d016c810fd156","sha256:742a0ae028241699d395fbbc22bd0ea9ef50f0e22453e9656224b66635efa2ee","sha256:79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542","sha256:7b958dd4991a1d5165116ff0a92743ed4af965316629fb7029f2f8917b25206b"]
for m in miss:
    print(m, m in cands)
PY


# --- step 36 (exit 0, 0.1s)
cat > /tmp/plan.txt <<'PY'
# Quick design for fixed code
# storage.py: implement transitive validation, streaming finalize, locking, durability
# server.py: streaming, Content-Range
# gcollect.py: safe GC
PY
cat /tmp/plan.txt
ls -la /var/lib/blobd/manifests/payments-api/
cat "/var/lib/blobd/manifests/payments-api/release-2026.12.json"

