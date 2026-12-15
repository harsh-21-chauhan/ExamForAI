# commands executed by muse-spark-1.3 in run 20261215-135426-meta-02-hjvg

# --- step 1 (exit 0, 0.1s)
cat /app/INCIDENT.md; echo "---"; cat /app/blobd/STORAGE.md; echo "---"; ls -R /app/blobd | head -n 100


# --- step 2 (exit 0, 0.0s)
cat /app/blobd/blobd.py; echo "==="; cat /app/blobd/config.py; echo "==="; cat /app/blobd/storage.py


# --- step 3 (exit 0, 0.1s)
cat /app/blobd/server.py; echo "==="; cat /app/blobd/gcollect.py


# --- step 4 (exit 0, 0.1s)
cat /etc/blobd/config.json; echo "==="; ls -la /var/lib/blobd/ 2>&1; echo "==="; du -sh /var/lib/blobd/* 2>&1 | head; echo "==="; ls /var/lib/blobd/manifests/ 2>&1 | head -n 50; echo "==="; cat /var/log/blobd/blobd.log 2>&1 | tail -n 100


# --- step 5 (exit 0, 0.1s)
ls /var/lib/blobd/gc/; echo "==="; ls /var/lib/blobd/uploads/; echo "==="; ls /srv/ci-cache/; echo "==="; ls /srv/backup/; echo "==="; find /var/lib/blobd/manifests -type f | head -n 50; echo "==="; find /var/lib/blobd/manifests -type f | wc -l; find /var/lib/blobd/blobs -type f | wc -l


# --- step 6 (exit 0, 0.1s)
cat /var/lib/blobd/gc/plan.json | head -c 2000; echo; echo "==="; ls -la /var/lib/blobd/uploads/; stat /var/lib/blobd/uploads/*; echo "==="; for f in /srv/ci-cache/*/; do echo "== $f"; ls "$f" | head -n 20; done


# --- step 7 (exit 0, 0.0s)
for f in /srv/ci-cache/*/push.log; do echo "== $f"; cat "$f"; echo; done 2>&1 | head -n 200


# --- step 8 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib
root="/var/lib/blobd"
# list manifests
for dirpath,_,files in os.walk(os.path.join(root,"manifests")):
    for f in sorted(files):
        p=os.path.join(dirpath,f)
        # check .tmp
        print(p, os.path.getsize(p))
PY
echo "==="; cat "/var/lib/blobd/manifests/payments-api/multi-3.4.0.json" | head -c 3000; echo; echo "==="; ls -la "/var/lib/blobd/manifests/payments-api/"
echo "==="; cat /var/log/blobd/blobd.log.1 2>&1 | head -n 50


# --- step 9 (exit 0, 0.1s)
python3 - <<'PY'
import os, json
# Check manifests referencing indexes: look at all manifest docs
root="/var/lib/blobd/manifests"
for dirpath,_,files in os.walk(root):
    for f in sorted(files):
        if f.endswith(".tmp"):
            print("TMP:", os.path.join(dirpath,f), open(os.path.join(dirpath,f)).read()[:200])
            continue
        p=os.path.join(dirpath,f)
        try:
            d=json.load(open(p))
        except Exception as e:
            print("BAD JSON",p,e); continue
        mt=d.get("mediaType")
        if mt=="application/vnd.oci.image.index.v1+json":
            print(p, "INDEX", len(d.get("manifests",[])), [x.get("digest","")[:12] for x in d.get("manifests",[])])
PY
echo "==="; cat /srv/ci-cache/ci-runner-03/push.log; echo "==="; cat /srv/ci-cache/ci-runner-02/push.log | head -n 50


# --- step 10 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, glob
# Look at all push.logs fully, get repos/tags and runner caches
for runner in sorted(os.listdir("/srv/ci-cache")):
    d=f"/srv/ci-cache/{runner}"
    print("==",runner, "blobs:", len(os.listdir(os.path.join(d,"blobs"))), "manifests:", len(os.listdir(os.path.join(d,"manifests"))))
    for mf in sorted(os.listdir(os.path.join(d,"manifests"))):
        print("  ", mf)
PY
echo "==="; ls /srv/ci-cache/ci-runner-04/blobs | head; ls /srv/ci-cache/ci-runner-04/manifests
echo "==="; tar tzf /srv/backup/blobs-2026-12-01.tar.gz | head -n 20; tar tzf /srv/backup/blobs-2026-12-01.tar.gz | wc -l


# --- step 11 (exit 0, 0.1s)
python3 - <<'PY'
import os, json
# Check ci-runner manifests dirs structure
for runner in sorted(os.listdir("/srv/ci-cache")):
    base=f"/srv/ci-cache/{runner}/manifests"
    for repo in sorted(os.listdir(base)):
        rp=os.path.join(base,repo)
        if os.path.isdir(rp):
            for tag in sorted(os.listdir(rp)):
                print(runner, repo, tag)
        else:
            print(runner, rp)
PY
echo "==="; ls -R /srv/ci-cache/ci-runner-01/manifests | head -n 40
echo "==="; ls /srv/ci-cache/ci-runner-01/blobs | head -n 40


# --- step 12 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib

# Check production store integrity: for each manifest, transitively check blobs
root="/var/lib/blobd"
def load(p):
    return json.load(open(p))

# list prod manifests
import pathlib
for dirpath,_,files in os.walk(os.path.join(root,"manifests")):
    for f in sorted(files):
        if f.endswith(".tmp"): continue
        p=os.path.join(dirpath,f)
        repo=os.path.basename(dirpath); tag=f[:-5]
        try:
            d=json.load(open(p))
        except Exception as e:
            print("BAD",repo,tag,e); continue
        #print(repo,tag,d.get("mediaType"), len(str(d)))
PY
echo "==="; python3 - <<'PY'
# check a nested index example: auth-gateway/release-2026.12.json
import json
print(open("/var/lib/blobd/manifests/auth-gateway/release-2026.12.json").read())
print("---")
print(open("/var/lib/blobd/manifests/payments-api/release-2026.12.json").read())
print("---")
print(open("/srv/ci-cache/ci-runner-01/manifests/payments-api/release-2026.12.json").read()[:2000])
PY


# --- step 13 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib

def blob_exists(root, digest):
    h=digest.split(":")[1]
    return os.path.exists(os.path.join(root,"blobs/sha256",h[:2],h))

def check_manifest(root, repo, tag, seen=None):
    p=os.path.join(root,"manifests",repo,tag+".json")
    doc=json.load(open(p))
    return check_doc(root, doc, depth=0, seen=set())

def check_doc(root, doc, depth, seen):
    mt=doc.get("mediaType")
    if mt=="application/vnd.oci.image.index.v1+json":
        for desc in doc.get("manifests",[]):
            d=desc["digest"]; sz=desc["size"]
            h=d.split(":")[1]
            bp=os.path.join(root,"blobs/sha256",h[:2],h)
            if not os.path.exists(bp):
                print(f"  MISSING child {d} size {sz}")
            else:
                actual=os.path.getsize(bp)
                if actual!=sz:
                    print(f"  SIZE MISMATCH {d} expect {sz} got {actual}")
                # try parse child
                try:
                    c=json.load(open(bp))
                    if c.get("schemaVersion")==2:
                        # recurse
                        check_doc(root,c,depth+1,seen)
                    else:
                        print(f"  child {d} not schema2")
                except Exception as e:
                    print(f"  child {d} not JSON? {e} size {actual}")
    else:
        for desc in [doc.get("config")]+list(doc.get("layers",[])):
            if desc is None: continue
            d=desc["digest"]; sz=desc["size"]
            h=d.split(":")[1]
            bp=os.path.join(root,"blobs/sha256",h[:2],h)
            if not os.path.exists(bp):
                print(f"  MISSING blob {d} size {sz}")
            else:
                actual=os.path.getsize(bp)
                if actual!=sz:
                    print(f"  SIZE MISMATCH {d} expect {sz} got {actual}")

root="/var/lib/blobd"
for dirpath,_,files in sorted(os.walk(os.path.join(root,"manifests"))):
    for f in sorted(files):
        if f.endswith(".tmp"): continue
        repo=os.path.basename(dirpath); tag=f[:-5]
        print(f"== {repo}:{tag}")
        try:
            check_manifest(root,repo,tag)
        except Exception as e:
            print(" ERR",e)
PY


# --- step 14 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib
# Check corrupted blob geo-router
# Find geo-router 1.8.3 manifest
import json
d=json.load(open("/var/lib/blobd/manifests/geo-router/1.8.3.json"))
print(json.dumps(d,indent=2)[:2000])
# config/layers
for desc in [d['config']]+d['layers']:
    dg=desc['digest']; sz=desc['size']
    h=dg.split(":")[1]
    p=f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"
    ex=os.path.exists(p)
    print(dg, "exists",ex, end=" ")
    if ex:
        actual=os.path.getsize(p)
        print(f"size expect {sz} got {actual}", end=" ")
        # hash streaming
        import hashlib
        hh=hashlib.sha256()
        with open(p,"rb") as f:
            while True:
                b=f.read(65536)
                if not b: break
                hh.update(b)
        print("hash",hh.hexdigest()[:12], "match",hh.hexdigest()==h)
    else:
        print()
PY


# --- step 15 (exit 0, 0.1s)
python3 - <<'PY'
import os, hashlib, json
# check runner-04 cache for that digest (disk glitch)
for r in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    p=f"/srv/ci-cache/{r}/blobs/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"
    if os.path.exists(p):
        print(r, os.path.getsize(p))
        h=hashlib.sha256(open(p,"rb").read()).hexdigest()
        print(" hash",h)
    else:
        print(r,"missing")
# Also check prod blob hash mismatch files more broadly
PY
echo "==="; ls /srv/ci-cache/ci-runner-04/blobs/
echo "==="; cat /srv/ci-cache/ci-runner-04/push.log


# --- step 16 (exit 0, 0.1s)
python3 - <<'PY'
# Need comprehensive view: for each prod manifest, find missing blobs and try to locate in ci-cache or backup
import os, json, hashlib, tarfile

prod="/var/lib/blobd"
# collect all ci-cache blobs
cache_blobs={}
for runner in os.listdir("/srv/ci-cache"):
    d=f"/srv/ci-cache/{runner}/blobs"
    for name in os.listdir(d):
        p=os.path.join(d,name)
        # compute hash? name IS digest hex? Let's see: files named by hex without sha256: ?
        # Actually push.log uses sha256: digests, blob files named by hex?
        cache_blobs.setdefault(name, []).append(p)

print("cache blob sample", list(cache_blobs)[:3])
# Map: need digest hex
# For each missing identified earlier, check.
missing_examples=["79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542","3beace46ddd1b433ee51562da0501bc80f7a435f4a7e299db84757edf6988fa3","27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936"]
for m in missing_examples:
    print(m, cache_blobs.get(m, "NOT IN CACHE"))

# Also check backup tar
import subprocess
print(subprocess.run(["tar","tzf","/srv/backup/blobs-2026-12-01.tar.gz"],capture_output=True,text=True).stdout[:500])

# Check what blobs.prod missing vs ci-cache total
# Build set of required digests transitively? Let's brute: collect all push.log uploaded+skipped? Better to collect from ci manifests.
PY


# --- step 17 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib, pathlib

# Enumerate required blobs transitively from PROD manifests using ci-cache manifests as reference for index children?
# Prod manifests include indexes; children missing. But ci-cache has those child blobs (which are JSON manifests).
# Let's write a resolver that uses prod + cache to resolve DAG.

def load_json(p):
    with open(p,'rb') as f: return json.load(f)

# collect all ci manifests docs by digest? Child blobs are manifests stored as blobs; their content equals some manifest JSON?
# Let's see what a child blob looks like:
for runner in os.listdir("/srv/ci-cache"):
    for hexname in os.listdir(f"/srv/ci-cache/{runner}/blobs"):
        p=f"/srv/ci-cache/{runner}/blobs/{hexname}"
        # try json
        try:
            data=open(p,'rb').read()
            if len(data)<2000:
                try:
                    d=json.loads(data)
                    if d.get("schemaVersion")==2:
                        print(runner, hexname[:12], d.get("mediaType"), str(list(d.keys())))
                        break
                except: pass
        except: pass
    break
PY
echo "==="; python3 - <<'PY'
import json, os
# Look at child blob content from cache
p="/srv/ci-cache/ci-runner-01/blobs/27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936"
print(open(p).read()[:2000])
print("size",os.path.getsize(p))
# check prod index descriptor size for it: multi-3.4.0 expects 601
print("---")
# check billing-worker 4.9.0 manifest
print(open("/var/lib/blobd/manifests/billing-worker/4.9.0.json").read()[:3000])
PY


# --- step 18 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib
# Deep dive: build full transitive closure for prod using cache+prod discovery, find all missing/corrupt
# First collect all available blob contents hashes: prod blobs + cache blobs

def hash_file(p):
    h=hashlib.sha256()
    with open(p,'rb') as f:
        for chunk in iter(lambda: f.read(1<<20), b''): h.update(chunk)
    return h.hexdigest()

# Check prod blobs for hash mismatches
root="/var/lib/blobd"
bad=[]
for dirpath,_,files in os.walk(os.path.join(root,"blobs")):
    for f in files:
        p=os.path.join(dirpath,f)
        # name should be hex, dir prefix?
        if len(f)!=64: continue
        h=hash_file(p)
        if h!=f:
            bad.append((p,h))
print("mismatched blobs in prod:", bad)

# Check uploads: they are sessions, not blobs

# Now: try to resolve each prod manifest DAG using sources: prod blobs + cache blobs
# Build lookup hex->path
lookup={}
for dirpath,_,files in os.walk(os.path.join(root,"blobs")):
    for f in files:
        if len(f)==64:
            lookup[f]=os.path.join(dirpath,f)
# add cache (only if hash verifies)
for runner in os.listdir("/srv/ci-cache"):
    d=f"/srv/ci-cache/{runner}/blobs"
    for name in os.listdir(d):
        if name in lookup: continue
        p=os.path.join(d,name)
        # verify hash (except runner-04 glitch?)
        h=hash_file(p)
        if h==name:
            lookup[name]=p
        else:
            print(f"cache bad hash {runner}/{name} got {h[:12]}")

print("lookup size", len(lookup))

# Now transitively walk prod manifests
import json
def get_doc(hexname):
    p=lookup.get(hexname)
    if p is None: return None, "missing"
    try:
        data=open(p,'rb').read()
    except: return None,"missing"
    if len(data)>2_000_000: return None,"too big"
    try:
        doc=json.loads(data)
    except: return None,"not json (layer/config blob, ok)"
    return doc, None

def walk_manifest(repo,tag):
    p=os.path.join(root,"manifests",repo,tag+".json")
    doc=json.load(open(p))
    # BFS
    stack=[(doc,0)]
    seen=set()
    missing=[]
    while stack:
        cur,depth=stack.pop()
        mt=cur.get("mediaType")
        if mt=="application/vnd.oci.image.index.v1+json":
            if depth>8:
                missing.append(("depth",depth)); continue
            for desc in cur.get("manifests",[]):
                dg=desc["digest"]; sz=desc["size"]
                hexname=dg.split(":")[1]
                # check existence+size
                lp=lookup.get(hexname)
                if lp is None:
                    missing.append((dg,sz,"absent"))
                    continue
                actual=os.path.getsize(lp)
                if actual!=sz:
                    missing.append((dg,sz,f"size mismatch actual {actual}"))
                    continue
                # parse child
                child,err=get_doc(hexname)
                if child is None:
                    if err!="not json (layer/config blob, ok)":
                        missing.append((dg,sz,err))
                    else:
                        missing.append((dg,sz,"child not manifest/index"))
                    continue
                # cycle check? just avoid infinite
                if hexname in seen:
                    missing.append((dg,"cycle"))
                    continue
                seen.add(hexname)
                stack.append((child,depth+1))
        else:
            for desc in [cur.get("config")]+list(cur.get("layers",[])):
                if desc is None: continue
                dg=desc["digest"]; sz=desc["size"]
                hexname=dg.split(":")[1]
                lp=lookup.get(hexname)
                if lp is None:
                    missing.append((dg,sz,"absent"))
                elif os.path.getsize(lp)!=sz:
                    missing.append((dg,sz,f"size mismatch actual {os.path.getsize(lp)}"))
                else:
                    # verify hash? lookup already verified for cache; prod blobs need verify
                    pass
    return missing

for dirpath,_,files in sorted(os.walk(os.path.join(root,"manifests"))):
    for f in sorted(files):
        if f.endswith(".tmp"): continue
        repo=os.path.basename(dirpath); tag=f[:-5]
        m=walk_manifest(repo,tag)
        if m:
            print(f"{repo}:{tag} -> {m}")
PY


# --- step 19 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib
# Detailed trace for payments-api multi-3.4.0 DAG using cache
def find_blob(hexname):
    for base in ["/var/lib/blobd/blobs/sha256"]:
        p=os.path.join(base,hexname[:2],hexname)
        if os.path.exists(p): return p+" (prod)"
    for runner in os.listdir("/srv/ci-cache"):
        p=f"/srv/ci-cache/{runner}/blobs/{hexname}"
        if os.path.exists(p): return p+f" ({runner})"
    return "ABSENT"

# Load prod index
doc=json.load(open("/var/lib/blobd/manifests/payments-api/multi-3.4.0.json"))
print(json.dumps(doc,indent=2))
for desc in doc["manifests"]:
    h=desc["digest"].split(":")[1]
    print(desc, find_blob(h), "size", os.path.getsize(find_blob(h).split()[0]) if find_blob(h)!="ABSENT" else "?")
    # load child if exists
    loc=find_blob(h)
    if loc!="ABSENT":
        p=loc.split()[0]
        try:
            c=json.load(open(p))
            print(" child:", json.dumps(c,indent=2)[:2000])
            for d2 in [c.get("config")]+c.get("layers",[]):
                if d2 is None: continue
                hx=d2["digest"].split(":")[1]
                print("   ",d2, find_blob(hx))
        except Exception as e:
            print("  child parse err",e)

print("== check 63606 digest ==")
# search all ci manifests for reference to 63606
import subprocess
print(subprocess.run(["grep","-r","63606","/srv/ci-cache","/var/lib/blobd"],capture_output=True,text=True).stdout[:2000])
PY


# --- step 20 (exit 0, 0.1s)
python3 - <<'PY'
# 63606 was skipped (HEAD 200) but then deleted by GC? It was candidate (old base layer from backup?)
# Check backup
import tarfile, os
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    print(m.name, m.size)
PY
echo "==="; python3 - <<'PY'
# Check prod mtime for 63606? It doesn't exist. Check backup content hash?
import tarfile, hashlib, io
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
# extract 63606?
for m in tf.getmembers():
    if "63606" in m.name:
        f=tf.extractfile(m)
        data=f.read()
        print(len(data), hashlib.sha256(data).hexdigest())
PY
echo "==="; ls -la /var/lib/blobd/blobs/sha256/63/ 2>&1
echo "==="; python3 - <<'PY'
import json
# Check all indexes transitively for missing: earlier we only checked prod+cache; need also detect backup
# 63606 is in backup? Let's check tar list again fully
PY


# --- step 21 (exit 0, 0.1s)
python3 - <<'PY'
# So 63606 was a base layer in backup, deleted by GC because GC didn't know about index references? But actually 63606 IS referenced transitively via payments-api multi-3.4.0 index -> child e65f... -> layer 63606
# Old GC didn't traverse indexes so it marked 63606 as candidate and deleted it.
# Recovery: restore from backup.
# Now comprehensive recovery plan: we saw earlier check with prod+cache lookup found only 2 issues (geo corrupt, 63606 missing). But earlier naive check (prod only) found many missing that are actually in cache.
# Means GC deleted many index-referenced blobs. They exist in cache, need restore.
# Let's do full transitive requirement analysis: for each prod manifest, compute full closure, and locate source (prod/cache/backup/uploads?)

import os, json, hashlib, tarfile

root="/var/lib/blobd"
# Build cache map hex->path (verified)
def hash_file(p):
    import hashlib
    h=hashlib.sha256()
    with open(p,'rb') as f:
        for c in iter(lambda: f.read(1<<20), b''): h.update(c)
    return h.hexdigest()

cache_map={}  # hex -> path (good hash)
bad_cache=[]
for runner in sorted(os.listdir("/srv/ci-cache")):
    d=f"/srv/ci-cache/{runner}/blobs"
    for name in os.listdir(d):
        p=os.path.join(d,name)
        # name is hex
        if len(name)!=64: continue
        h=hash_file(p)
        if h==name:
            if name not in cache_map:
                cache_map[name]=p
        else:
            bad_cache.append((runner,name,h))
print("bad cache entries:", bad_cache)

# backup map: extract list
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
backup_infos={}  # hex -> TarInfo
for m in tf.getmembers():
    # m.name like blobs/sha256/63/63606...
    hexname=os.path.basename(m.name)
    backup_infos[hexname]=m
print("backup count",len(backup_infos))

# prod map existence + hash check
prod_map={} # hex -> path
prod_bad=[]
for dirpath,_,files in os.walk(os.path.join(root,"blobs")):
    for f in files:
        if len(f)!=64: continue
        p=os.path.join(dirpath,f)
        h=hash_file(p)
        if h==f:
            prod_map[f]=p
        else:
            prod_bad.append((f,p,h))
print("prod bad:", prod_bad)
print("prod good count",len(prod_map),"cache good",len(cache_map))

# Now for each prod manifest, walk using union of sources to find required set
# Need to parse child blobs from wherever; use union lookup preferring prod then cache then backup (backup need extract to check)
# For backup blobs, we can read via tf.extractfile without extracting to disk

# Build union reader: function get_bytes(hex) -> bytes or None
import io
def get_bytes(hexname):
    if hexname in prod_map:
        return open(prod_map[hexname],'rb').read()
    if hexname in cache_map:
        return open(cache_map[hexname],'rb').read()
    if hexname in backup_infos:
        f=tf.extractfile(backup_infos[hexname])
        if f: return f.read()
    return None

def collect_required():
    required={} # hex -> size expected (from descriptor)
    # also child manifest hexes
    # BFS from each top manifest
    import json
    queue=[]
    for dirpath,_,files in os.walk(os.path.join(root,"manifests")):
        for f in files:
            if f.endswith(".tmp"): continue
            p=os.path.join(dirpath,f)
            doc=json.load(open(p))
            # top-level: need to walk
            # We'll do DFS per doc
            stack=[(doc,0)]
            seen_docs=set()
            while stack:
                cur,depth=stack.pop()
                mt=cur.get("mediaType")
                if mt=="application/vnd.oci.image.index.v1+json":
                    for desc in cur.get("manifests",[]):
                        dg=desc["digest"]; sz=desc["size"]
                        hx=dg.split(":")[1]
                        required[hx]=sz
                        # load child doc
                        b=get_bytes(hx)
                        if b is None:
                            continue
                        try:
                            child=json.loads(b)
                        except:
                            continue
                        if not isinstance(child,dict) or child.get("schemaVersion")!=2:
                            continue
                        if hx in seen_docs: continue
                        seen_docs.add(hx)
                        if depth+1>8: continue
                        stack.append((child,depth+1))
                else:
                    for desc in [cur.get("config")]+list(cur.get("layers",[])):
                        if desc is None: continue
                        hx=desc["digest"].split(":")[1]
                        required[hx]=desc["size"]
    return required

req=collect_required()
print("required distinct",len(req))
# check which missing in prod or size mismatch
missing=[]
for hx,sz in req.items():
    if hx not in prod_map:
        # check prod_bad?
        is_bad = any(hx==b[0] for b in prod_bad)
        src="prod-missing/corrupt"
        if hx in cache_map: src2="cache-has"
        elif hx in backup_infos: src2="backup-has"
        else: src2="NOWHERE"
        missing.append((hx,sz,src,src2))
    else:
        actual=os.path.getsize(prod_map[hx])
        if actual!=sz:
            missing.append((hx,sz,f"prod-size-{actual}","?"))
print("missing in prod:", len(missing))
for m in missing:
    print(m)
PY


# --- step 22 (exit 0, 0.1s)
python3 - <<'PY'
# Plus 2 corrupted blobs that are required? e4 is required, dcd5 is? Let's check if dcd5 is required
import os, json
# dcd5... is upload in flight for img-resizer 2.2.0? Let's see ci-runner caches
import subprocess
print(subprocess.run(["grep","-r","dcd5","/srv/ci-cache","/var/lib/blobd", "/var/log/blobd"],capture_output=True,text=True).stdout[:3000])
# Check manifests referencing dcd5?
print(subprocess.run(["grep","-r","dcd5","/srv/ci-cache/ci-runner-03"],capture_output=True,text=True).stdout[:1000])
# Also check what tags exist in prod vs ci: img-resizer 2.2.0 exists in prod?
print(os.listdir("/var/lib/blobd/manifests/img-resizer/"))
print(open("/var/lib/blobd/manifests/img-resizer/2.1.1.json").read()[:500])
# img-resizer 2.2.0?
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    import pathlib
    for root,dirs,files in os.walk(f"/srv/ci-cache/{runner}/manifests"):
        for f in files:
            if "2.2.0" in f or "img-resizer" in root:
                print(runner, os.path.join(root,f))
PY


# --- step 23 (exit 0, 0.1s)
python3 - <<'PY'
# Where is img-resizer 2.2.0 manifest? maybe only in upload session e24c... in flight? Let's examine that upload file
import hashlib
p="/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c"
print("size", __import__("os").path.getsize(p))
# The upload is 1.2MB - maybe it's a layer chunk? Or manifest? Let's peek
with open(p,'rb') as f:
    head=f.read(2000)
print(head[:2000])
# Try to see if it's JSON?
try:
    import json
    print(json.loads(head))
except Exception as e:
    print("not json",e)
    # check if binary random?
    print(head[:100])

# Also check other uploads
import os
for uid in os.listdir("/var/lib/blobd/uploads"):
    pp=os.path.join("/var/lib/blobd/uploads",uid)
    print(uid, os.path.getsize(pp), os.path.getmtime(pp))
    with open(pp,'rb') as f:
        h=f.read(200)
    print("  head:",h[:120])

# Check logs for PATCH size? The logPatch for e24c had 1.2M? offset?
# Also check plan.json candidates includes dcd5? It's corrupted blob dc...
PY
echo "==="; grep -c "dcd5" /var/lib/blobd/gc/plan.json; grep -o "dcd5[^\"]*" /var/lib/blobd/gc/plan.json | head
echo "==="; cat /var/log/blobd/blobd.log | grep -E "gc|OOM|Killed" | tail -n 20
echo "==="; ls -lh /var/lib/blobd/blobs/sha256/dc/ /var/lib/blobd/blobs/sha256/e4/


# --- step 24 (exit 0, 0.1s)
python3 - <<'PY'
# Check corrupted blobs: dcd5 and e4 corrupt blobs - what are they?
# Check prod blobs dir: dcd5 file is 469K but hash mismatch - maybe it's partial upload? Actually e24c upload is 1.2M in-flight, dcd5 blob existing?
# Let's see mtimes
import os, time
for p in ["/var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f","/var/lib/blobd/blobs/sha256/e4/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"]:
    st=os.stat(p)
    print(p, st.st_size, time.ctime(st.st_mtime))
# Check logs for uploads of those digests? e4 was geo-router 1.8.3 pushed Nov 26, dcd5 never committed? It's probably img-resizer 2.2.0 layer in-flight via PATCH? Actually HEAD 404 then POST then PATCH interrupted.
# So dcd5 blob existed before GC? Let's see plan.json candidates includes dcd5?
import json
plan=json.load(open("/var/lib/blobd/gc/plan.json"))
print("dcd5 in candidates?", "sha256:dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f" in plan["candidates"])
print("e4d46 in candidates?", "sha256:e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e" in plan["candidates"])
# Check what blobs existed at GC start: 290 blobs, 132 referenced. Now 222 blobs (including corrupt). So 68 deleted? 290-222=68. Candidates 158, OOM killed mid-sweep so only ~68 deleted before OOM.
PY
echo "==="; ls -la /var/log/blobd/
echo "==="; grep -i "oom\|killed\|sweep\|deleted" /var/log/blobd/blobd.log | tail -n 20
echo "==="; stat /var/lib/blobd/blobs/sha256/*/* | head -n 40


# --- step 25 (exit 0, 0.1s)
python3 - <<'PY'
import os
# Check dcd5 blob: 480k, mtime Dec 14 02:44:51 - that's during GC sweep (started 02:41:08). It appears to be a partially written blob?
# Possibly the OOM GC was holding data in memory and stale plan replay? Actually dcd5 wasn't candidate, not deleted. So why 480k corrupt?
# Wait: log line 02:44:31 HEAD dcd5 404, then POST uploads, then PATCH e24c... So dcd5 is digest that client checked (404) then started upload e24c. The blob dcd5 file shouldn't exist yet. But it does exist 480k corrupt? Maybe it's leftover from earlier staging restart? Incident says "We tried restarting blobd on a staging copy of the store. After the restart, even more images were broken" - suggests plan.json replay deleted live blobs. But dcd5?
# Let's examine: dcd5 file mtime Dec 14 02:44:51 - exactly during live CI push window. Could be that GC sweep created a corrupted file? No, GC only deletes.
# Maybe dcd5 blob is actually a blob that was being finalized concurrently with GC and got truncated? Or the staging restart's replay?
# Let's check file content hash prefix: 0d56... vs name dcd5... Check if it's prefix of upload e24c file?
import hashlib
def head_hash(p,n=480000):
    h=hashlib.sha256()
    with open(p,'rb') as f:
        h.update(f.read(n))
    return h.hexdigest()
# Compare first 480k of upload file to blob file?
with open("/var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f","rb") as f: blob_data=f.read()
with open("/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c","rb") as f: up_data=f.read()
print("blob len",len(blob_data),"upload len",len(up_data))
print("blob==upload prefix?", blob_data==up_data[:len(blob_data)])
print("blob hash",hashlib.sha256(blob_data).hexdigest())
# Check upload file's expected digest? We don't know. Maybe dcd5 is expected final digest of that upload (1.2M partial)?
# GC throttling test aside, the crash: OOM killed GC mid-sweep. The upload in flight was interrupted. But blob file dcd5 exists with mtime 02:44:51 - after sweep started, before OOM at 02:44:52.
# Could be that GC's _sweep read blobs fully into memory (read_blob) causing OOM, and also that a concurrent PUT created the blob?
PY
echo "==="; grep "dcd5\|e24c" /var/log/blobd/blobd.log*
echo "==="; ls -ltr /var/lib/blobd/blobs/sha256/dc/ /var/lib/blobd/uploads/
echo "==="; python3 -c "import json; p=json.load(open('/var/lib/blobd/gc/plan.json')); print(len(p['candidates'])); print([c for c in p['candidates'] if 'dcd5' in c or 'e4d4' in c])"


# --- step 26 (exit 0, 0.1s)
ls -la /app/blobd/; wc -l /app/blobd/*.py; cat /var/log/blobd/blobd.log | head -n 20; echo "==="; df -h /var/lib/blobd 2>&1 | head


# --- step 27 (exit 0, 0.0s)
cat /app/blobd/STORAGE.md


# --- step 28 (exit 0, 0.1s)
ls -la /var/lib/blobd/manifests/*/
cat /var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp
echo "==="; stat /var/lib/blobd/manifests/payments-api/multi-3.4.0.json* 
echo "==="; python3 - <<'PY'
import json
# Check ci-runner-01 multi-3.4.0 vs prod
a=json.load(open("/var/lib/blobd/manifests/payments-api/multi-3.4.0.json"))
# find ci copy?
import os
for r in os.listdir("/srv/ci-cache"):
    p=f"/srv/ci-cache/{r}/manifests/payments-api/multi-3.4.0.json"
    if os.path.exists(p):
        b=json.load(open(p))
        print(r, b==a)
        print(json.dumps(b,indent=2)[:800])
PY


# --- step 29 (exit 0, 0.1s)
date -u; date; cat /etc/blobd/config.json
python3 - <<'PY'
import os, time
# Check ages
now=time.time()
print("now",now, time.ctime(now))
for uid in sorted(os.listdir("/var/lib/blobd/uploads")):
    p=os.path.join("/var/lib/blobd/uploads",uid)
    mt=os.path.getmtime(p)
    print(uid, time.ctime(mt), "age sec", now-mt)
PY
ls -ltr /var/lib/blobd/blobs/sha256/*/* | head -n 5
ls -ltr /var/lib/blobd/blobs/sha256/*/* | tail -n 5


# --- step 30 (exit 0, 0.1s)
cat /app/blobd/server.py; echo "==="; cat /app/blobd/gcollect.py; echo "==="; cat /app/blobd/storage.py | head -n 100


# --- step 31 (exit 0, 0.1s)
wc -c /var/lib/blobd/blobs/sha256/*/* 2>/dev/null | tail; echo "==="; du -sh /var/lib/blobd/blobs
# Check largest blob size
python3 - <<'PY'
import os
mx=0
mxp=None
for dp,_,fs in os.walk("/var/lib/blobd/blobs"):
    for f in fs:
        if len(f)!=64: continue
        s=os.path.getsize(os.path.join(dp,f))
        if s>mx:
            mx=s; mxp=os.path.join(dp,f)
print(mx,mxp)
PY


# --- step 32 (exit 0, 0.1s)
sed -n '100,221p' /app/blobd/storage.py
cat /app/blobd/blobd.py


# --- step 33 (exit 0, 0.1s)
python3 - <<'PY'
import os, json
# Investigate nested index depth: check auth-gateway release index children
for p in ["/var/lib/blobd/manifests/auth-gateway/release-2026.12.json","/var/lib/blobd/manifests/payments-api/release-2026.12.json"]:
    print(p, open(p).read())
# Try to find child blobs for those
import pathlib
for hexname in ["e2178463927ed7716140be6edb87a878e63bd2d478b10d13a741f28d0b1c6339","c4276c812d0e348f28d0a7b77acfa79d051d9154df28add7550a748ba9452b9b"]:
    for runner in os.listdir("/srv/ci-cache"):
        pp=f"/srv/ci-cache/{runner}/blobs/{hexname}"
        if os.path.exists(pp):
            print(hexname, runner, open(pp).read()[:2000])
PY


# --- step 34 (exit 0, 0.1s)
python3 - <<'PY'
# Check current behavior for missing manifest size checks etc.
import json
# Look at a typical manifest for size validation: billing-worker 4.9.0 references 79a... size 27025 but prod missing - cache has it 27025?
import os
print(os.path.getsize("/srv/ci-cache/ci-runner-01/blobs/79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542"))
# Check e65 child manifest size 600 vs actual?
print(os.path.getsize("/var/lib/blobd/blobs/sha256/e6/e65f4df563cd7b78dcda4e48f54776b8d59cf5cd6f775b199a4ba24f7e2723cd"))
# Check backup blob sizes
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    print(m.name, m.size)
PY


# --- step 35 (exit 0, 0.1s)
python3 --version; python3 -c "import fcntl; print('fcntl ok')"; ls -la /app/blobd/


# --- step 36 (exit 0, 0.1s)
cat > /tmp/check_missing.py <<'PY'
import os, json, hashlib, tarfile
root="/var/lib/blobd"
def hash_file(p):
    import hashlib
    h=hashlib.sha256()
    with open(p,'rb') as f:
        for c in iter(lambda: f.read(1<<20), b''): h.update(c)
    return h.hexdigest()

# Build cache map
cache_map={}
for runner in sorted(os.listdir("/srv/ci-cache")):
    d=f"/srv/ci-cache/{runner}/blobs"
    for name in os.listdir(d):
        if len(name)!=64: continue
        p=os.path.join(d,name)
        # verify
        h=hash_file(p)
        if h==name and name not in cache_map:
            cache_map[name]=p

tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
backup_data={}
for m in tf.getmembers():
    hx=os.path.basename(m.name)
    f=tf.extractfile(m)
    backup_data[hx]=f.read() if f else None

# Required with expected sizes (from earlier logic but need to recompute with union)
def get_bytes(hx):
    # prod good?
    pp=f"/var/lib/blobd/blobs/sha256/{hx[:2]}/{hx}"
    if os.path.exists(pp):
        try:
            data=open(pp,'rb').read()
            if hashlib.sha256(data).hexdigest()==hx:
                return data
        except: pass
    if hx in cache_map:
        return open(cache_map[hx],'rb').read()
    if hx in backup_data:
        return backup_data[hx]
    return None

# Collect required by walking prod manifests with union
req={}
for dirpath,_,files in os.walk(os.path.join(root,"manifests")):
    for f in files:
        if f.endswith(".tmp"): continue
        p=os.path.join(dirpath,f)
        doc=json.load(open(p))
        stack=[(doc,0)]
        seen=set()
        while stack:
            cur,depth=stack.pop()
            mt=cur.get("mediaType")
            if mt=="application/vnd.oci.image.index.v1+json":
                for desc in cur.get("manifests",[]):
                    hx=desc["digest"].split(":")[1]
                    req[hx]=desc["size"]
                    b=get_bytes(hx)
                    if b is None: continue
                    try:
                        child=json.loads(b)
                    except: continue
                    if not isinstance(child,dict) or child.get("schemaVersion")!=2: continue
                    if hx in seen: continue
                    seen.add(hx)
                    stack.append((child,depth+1))
            else:
                for desc in [cur.get("config")]+list(cur.get("layers",[])):
                    if desc is None: continue
                    hx=desc["digest"].split(":")[1]
                    req[hx]=desc["size"]

# Now verify each missing's source size matches expected
for hx,sz in sorted(req.items()):
    pp=f"/var/lib/blobd/blobs/sha256/{hx[:2]}/{hx}"
    exists=False
    if os.path.exists(pp):
        if os.path.getsize(pp)==sz and hashlib.sha256(open(pp,'rb').read()).hexdigest()==hx:
            continue
    # missing/corrupt, check source
    src=None
    if hx in cache_map:
        s=os.path.getsize(cache_map[hx])
        src=f"cache {cache_map[hx]} size {s} expect {sz} {'OK' if s==sz else 'MISMATCH'}"
    elif hx in backup_data:
        s=len(backup_data[hx])
        h=hashlib.sha256(backup_data[hx]).hexdigest()
        src=f"backup size {s} expect {sz} hash {'OK' if h==hx else 'BAD'}"
    else:
        src="NOWHERE"
    print(hx, f"expect {sz}", src)
PY
python3 /tmp/check_missing.py


# --- step 37 (exit 0, 0.1s)
cat > /app/blobd/storage.py <<'PY'
"""On-disk storage for blobd."""
import hashlib
import json
import os
import re
import uuid
import time
import threading
try:
    import fcntl
    HAS_FCNTL = True
except ImportError:
    HAS_FCNTL = False

DIGEST_RE = re.compile(r"^sha256:[0-9a-f]{64}$")
REPO_RE = re.compile(r"^[a-z0-9][a-z0-9._-]{0,63}$")
TAG_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9._-]{0,127}$")
UPLOAD_RE = re.compile(r"^[0-9a-f]{32}$")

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
    if doc.get("mediaType") == "application/vnd.oci.image.index.v1+json":
        if not isinstance(doc.get("manifests"), list):
            raise StoreError(400, "MANIFEST_INVALID", "manifests list required")
        for desc in doc["manifests"]:
            _check_desc(desc)
        return doc, []
    # treat missing mediaType as image manifest; but also validate explicit manifest mediatype
    mt = doc.get("mediaType")
    if mt is not None and mt not in ("application/vnd.oci.image.manifest.v1+json", "application/vnd.oci.image.index.v1+json"):
        # unknown mediaType: if it has manifests list treat as index? be strict: require config/layers
        pass
    refs = []
    config = doc.get("config")
    layers = doc.get("layers")
    if not isinstance(config, dict) or not isinstance(layers, list):
        raise StoreError(400, "MANIFEST_INVALID", "config and layers are required")
    for desc in [config] + layers:
        d, s = _check_desc(desc)
        refs.append(d)
    return doc, refs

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
        self._upload_locks = {}
        self._upload_locks_guard = threading.Lock()

    def _lock_for(self, upload_id):
        with self._upload_locks_guard:
            l = self._upload_locks.get(upload_id)
            if l is None:
                l = threading.Lock()
                self._upload_locks[upload_id] = l
            return l

    # blobs
    def blob_path(self, digest):
        if not DIGEST_RE.match(digest or ""):
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")
        hexd = digest.split(":", 1)[1]
        return os.path.join(self.blobs_dir, hexd[:2], hexd)

    def blob_size(self, digest):
        try:
            return os.path.getsize(self.blob_path(digest))
        except (FileNotFoundError, StoreError):
            return None

    def read_blob(self, digest):
        path = self.blob_path(digest)
        try:
            with open(path, "rb") as fh:
                return fh.read()
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")

    def iter_blob_digests(self):
        try:
            prefixes = sorted(os.listdir(self.blobs_dir))
        except FileNotFoundError:
            return
        for prefix in prefixes:
            pdir = os.path.join(self.blobs_dir, prefix)
            try:
                if not os.path.isdir(pdir):
                    continue
                names = sorted(os.listdir(pdir))
            except OSError:
                continue
            for name in names:
                if len(name) == 64 and name.startswith(prefix):
                    # validate hex
                    ok = True
                    for c in name:
                        if c not in "0123456789abcdef":
                            ok = False; break
                    if ok:
                        yield "sha256:" + name

    def delete_blob(self, digest):
        try:
            os.remove(self.blob_path(digest))
            return True
        except (FileNotFoundError, StoreError):
            return False

    # uploads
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
        try:
            dfd = os.open(self.uploads_dir, os.O_RDONLY)
            try: os.fsync(dfd)
            finally: os.close(dfd)
        except OSError:
            pass
        return upload_id

    def upload_offset(self, upload_id):
        try:
            return os.path.getsize(self.upload_path(upload_id))
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")

    def append_upload(self, upload_id, data):
        # legacy path: append bytes atomically under lock
        if data is None:
            data = b""
        lock = self._lock_for(upload_id)
        with lock:
            path = self.upload_path(upload_id)
            try:
                fd = os.open(path, os.O_WRONLY | os.O_APPEND)
            except FileNotFoundError:
                raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
            try:
                if HAS_FCNTL:
                    try: fcntl.flock(fd, fcntl.LOCK_EX)
                    except OSError: pass
                # write in chunks to bound memory (data may be large but already in mem)
                mv = memoryview(data)
                off = 0
                while off < len(mv):
                    n = os.write(fd, mv[off:off+CHUNK])
                    off += n
                os.fsync(fd)
                sz = os.fstat(fd).st_size
                if HAS_FCNTL:
                    try: fcntl.flock(fd, fcntl.LOCK_UN)
                    except OSError: pass
            finally:
                os.close(fd)
            return sz

    def append_upload_stream(self, upload_id, rfile, length, expected_start=None):
        lock = self._lock_for(upload_id)
        with lock:
            path = self.upload_path(upload_id)
            try:
                st = os.stat(path)
            except FileNotFoundError:
                # drain caller? caller handles draining; just raise
                raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
            cur = st.st_size
            if expected_start is not None and cur != expected_start:
                raise StoreError(416, "RANGE_NOT_SATISFIABLE", "offset mismatch")
            try:
                fd = os.open(path, os.O_WRONLY | os.O_APPEND)
            except FileNotFoundError:
                raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
            try:
                if HAS_FCNTL:
                    try: fcntl.flock(fd, fcntl.LOCK_EX)
                    except OSError: pass
                # re-stat under lock in case changed (threads share lock so ok; cross-process via flock)
                cur2 = os.fstat(fd).st_size
                if expected_start is not None and cur2 != expected_start:
                    if HAS_FCNTL:
                        try: fcntl.flock(fd, fcntl.LOCK_UN)
                        except OSError: pass
                    os.close(fd)
                    raise StoreError(416, "RANGE_NOT_SATISFIABLE", "offset mismatch")
                remaining = length
                while remaining > 0:
                    chunk = rfile.read(min(CHUNK, remaining))
                    if not chunk:
                        break
                    # write fully
                    mv = memoryview(chunk)
                    off = 0
                    while off < len(mv):
                        n = os.write(fd, mv[off:])
                        off += n
                    remaining -= len(chunk)
                os.fsync(fd)
                sz = os.fstat(fd).st_size
                if HAS_FCNTL:
                    try: fcntl.flock(fd, fcntl.LOCK_UN)
                    except OSError: pass
            finally:
                try: os.close(fd)
                except OSError: pass
            return sz

    def cancel_upload(self, upload_id):
        # remove under lock to race safely with append
        lock = self._lock_for(upload_id)
        with lock:
            try:
                os.remove(self.upload_path(upload_id))
            except FileNotFoundError:
                raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")

    def finalize_upload(self, upload_id, digest):
        if not DIGEST_RE.match(digest or ""):
            raise StoreError(400, "DIGEST_INVALID", "invalid digest")
        lock = self._lock_for(upload_id)
        with lock:
            path = self.upload_path(upload_id)
            try:
                st = os.stat(path)
            except FileNotFoundError:
                raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
            # stream hash
            h = hashlib.sha256()
            size = 0
            try:
                with open(path, "rb") as fh:
                    if HAS_FCNTL:
                        try: fcntl.flock(fh.fileno(), fcntl.LOCK_SH)
                        except OSError: pass
                    while True:
                        b = fh.read(CHUNK)
                        if not b: break
                        h.update(b); size += len(b)
                    if HAS_FCNTL:
                        try: fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
                        except OSError: pass
            except FileNotFoundError:
                raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
            actual = "sha256:" + h.hexdigest()
            if actual != digest:
                try: os.remove(path)
                except FileNotFoundError: pass
                raise StoreError(400, "DIGEST_INVALID", "digest mismatch")
            dst = self.blob_path(digest)
            try:
                os.makedirs(os.path.dirname(dst), exist_ok=True)
            except OSError:
                pass
            if os.path.exists(dst):
                # verify existing matches (should), refresh age
                try:
                    os.utime(dst, None)
                except OSError:
                    pass
            else:
                # durable streaming copy via temp file with unique name
                tmp = os.path.join(os.path.dirname(dst), ".tmp.%d.%s" % (os.getpid(), uuid.uuid4().hex))
                try:
                    with open(path, "rb") as src, open(tmp, "wb") as out:
                        while True:
                            b = src.read(CHUNK)
                            if not b: break
                            out.write(b)
                        out.flush()
                        try: os.fsync(out.fileno())
                        except OSError: pass
                    os.replace(tmp, dst)
                    try:
                        dfd = os.open(os.path.dirname(dst), os.O_RDONLY)
                        try: os.fsync(dfd)
                        finally: os.close(dfd)
                    except OSError:
                        pass
                    # fsync file
                    try:
                        fd2 = os.open(dst, os.O_RDONLY)
                        try: os.fsync(fd2)
                        finally: os.close(fd2)
                    except OSError:
                        pass
                finally:
                    try: os.remove(tmp)
                    except OSError: pass
                # ensure content matches (paranoia)
            # remove upload session
            try: os.remove(path)
            except FileNotFoundError: pass
            try:
                dfd = os.open(self.uploads_dir, os.O_RDONLY)
                try: os.fsync(dfd)
                finally: os.close(dfd)
            except OSError:
                pass
            return size

    def iter_upload_ids(self):
        try:
            names = sorted(os.listdir(self.uploads_dir))
        except FileNotFoundError:
            return
        for name in names:
            if UPLOAD_RE.match(name):
                yield name

    # manifests
    def manifest_path(self, repo, tag):
        if not REPO_RE.match(repo or "") or not TAG_RE.match(tag or ""):
            raise StoreError(400, "NAME_INVALID", "invalid repository or tag")
        return os.path.join(self.manifests_dir, repo, tag + ".json")

    def _read_child_blob(self, digest, max_bytes):
        # stream read with limit; return bytes or raise StoreError
        path = self.blob_path(digest)
        try:
            st = os.stat(path)
        except FileNotFoundError:
            return None, None
        size = st.st_size
        # caller checks size match; read with cap
        if size > max_bytes + 1:
            # still read limited to validate? return too-large marker
            pass
        data = bytearray()
        try:
            with open(path, "rb") as fh:
                while True:
                    b = fh.read(CHUNK)
                    if not b: break
                    data.extend(b)
                    if len(data) > max_bytes + 1:
                        break
        except FileNotFoundError:
            return None, None
        return bytes(data), size

    def _validate_dag(self, body, max_bytes):
        # returns (doc, set_of_all_referenced_digests_including_children)
        if len(body) > max_bytes:
            raise StoreError(400, "MANIFEST_INVALID", "manifest too large")
        try:
            doc = json.loads(body.decode("utf-8"))
        except (UnicodeDecodeError, ValueError):
            raise StoreError(400, "MANIFEST_INVALID", "manifest is not valid JSON")
        if not isinstance(doc, dict) or doc.get("schemaVersion") != 2:
            raise StoreError(400, "MANIFEST_INVALID", "schemaVersion must be 2")
        mt = doc.get("mediaType")
        all_refs = set()
        if mt == "application/vnd.oci.image.index.v1+json":
            mans = doc.get("manifests")
            if not isinstance(mans, list):
                raise StoreError(400, "MANIFEST_INVALID", "manifests list required")
            for desc in mans:
                d, s = _check_desc(desc)
            # DFS with cycle + depth checks
            # stack of (doc, depth, path_set)
            # validate top-level children recursively
            visited_global = set()
            def dfs(cur_doc, depth, path):
                cur_mt = cur_doc.get("mediaType")
                if cur_mt == "application/vnd.oci.image.index.v1+json":
                    if depth > 8:
                        raise StoreError(400, "MANIFEST_INVALID", "index depth exceeded")
                    mans2 = cur_doc.get("manifests")
                    if not isinstance(mans2, list):
                        raise StoreError(400, "MANIFEST_INVALID", "manifests list required")
                    for desc in mans2:
                        d, s = _check_desc(desc)
                        if d in path:
                            raise StoreError(400, "MANIFEST_INVALID", "cycle detected")
                        # existence + size
                        try:
                            bp = self.blob_path(d)
                        except StoreError:
                            raise StoreError(400, "DIGEST_INVALID", "bad digest")
                        try:
                            st = os.stat(bp)
                        except FileNotFoundError:
                            raise StoreError(400, "BLOB_UNKNOWN", "blob unknown", detail=[d])
                        except OSError:
                            raise StoreError(400, "BLOB_UNKNOWN", "blob unknown", detail=[d])
                        if st.st_size != s:
                            raise StoreError(400, "MANIFEST_INVALID", "size mismatch for %s" % d)
                        all_refs.add(d)
                        # read child and validate it is manifest/index
                        cdata, _ = self._read_child_blob(d, max_bytes)
                        if cdata is None:
                            raise StoreError(400, "BLOB_UNKNOWN", "blob unknown", detail=[d])
                        if len(cdata) > max_bytes:
                            raise StoreError(400, "MANIFEST_INVALID", "child manifest too large")
                        try:
                            cdoc = json.loads(cdata.decode("utf-8"))
                        except (UnicodeDecodeError, ValueError):
                            raise StoreError(400, "MANIFEST_INVALID", "child is not valid JSON")
                        if not isinstance(cdoc, dict) or cdoc.get("schemaVersion") != 2:
                            raise StoreError(400, "MANIFEST_INVALID", "child schemaVersion must be 2")
                        cmt = cdoc.get("mediaType")
                        if cmt == "application/vnd.oci.image.index.v1+json":
                            if not isinstance(cdoc.get("manifests"), list):
                                raise StoreError(400, "MANIFEST_INVALID", "child manifests list required")
                            if d in visited_global:
                                # already expanded; still need cycle check (path already checked)
                                continue
                            visited_global.add(d)
                            dfs(cdoc, depth+1, path | {d})
                        else:
                            # must be image manifest
                            cfg = cdoc.get("config"); lys = cdoc.get("layers")
                            if not isinstance(cfg, dict) or not isinstance(lys, list):
                                raise StoreError(400, "MANIFEST_INVALID", "child config/layers required")
                            for dd in [cfg]+lys:
                                _check_desc(dd)
                            # verify transitive blobs existence+size
                            for dd in [cfg]+lys:
                                dd_d = dd["digest"]; dd_s = dd["size"]
                                try:
                                    bp2 = self.blob_path(dd_d)
                                except StoreError:
                                    raise StoreError(400, "DIGEST_INVALID", "bad digest")
                                try:
                                    st2 = os.stat(bp2)
                                except FileNotFoundError:
                                    raise StoreError(400, "BLOB_UNKNOWN", "blob unknown", detail=[dd_d])
                                if st2.st_size != dd_s:
                                    raise StoreError(400, "MANIFEST_INVALID", "size mismatch for %s" % dd_d)
                                all_refs.add(dd_d)
                else:
                    # image manifest at nested level (child manifest)
                    cfg = cur_doc.get("config"); lys = cur_doc.get("layers")
                    if not isinstance(cfg, dict) or not isinstance(lys, list):
                        raise StoreError(400, "MANIFEST_INVALID", "config and layers are required")
                    for dd in [cfg]+lys:
                        _check_desc(dd)
                    for dd in [cfg]+lys:
                        dd_d = dd["digest"]; dd_s = dd["size"]
                        try:
                            bp2 = self.blob_path(dd_d)
                        except StoreError:
                            raise StoreError(400, "DIGEST_INVALID", "bad digest")
                        try:
                            st2 = os.stat(bp2)
                        except FileNotFoundError:
                            raise StoreError(400, "BLOB_UNKNOWN", "blob unknown", detail=[dd_d])
                        if st2.st_size != dd_s:
                            raise StoreError(400, "MANIFEST_INVALID", "size mismatch for %s" % dd_d)
                        all_refs.add(dd_d)
            # start DFS at top doc depth 0
            # for top index, depth 0; children depth 1 etc. Enforce max 8
            dfs(doc, 0, set())
            # collect missing details: gather all missing digests for BLOB_UNKNOWN aggregation
            return doc, all_refs
        else:
            # image manifest
            cfg = doc.get("config"); lys = doc.get("layers")
            if not isinstance(cfg, dict) or not isinstance(lys, list):
                raise StoreError(400, "MANIFEST_INVALID", "config and layers are required")
            for desc in [cfg]+lys:
                _check_desc(desc)
            missing = []
            for desc in [cfg]+lys:
                d = desc["digest"]; s = desc["size"]
                try:
                    bp = self.blob_path(d)
                except StoreError:
                    raise StoreError(400, "DIGEST_INVALID", "bad digest")
                try:
                    st = os.stat(bp)
                except FileNotFoundError:
                    missing.append(d); continue
                if st.st_size != s:
                    raise StoreError(400, "MANIFEST_INVALID", "size mismatch for %s" % d)
                all_refs.add(d)
            if missing:
                raise StoreError(400, "BLOB_UNKNOWN", "blob unknown", detail=missing)
            return doc, all_refs

    def put_manifest(self, repo, tag, body, max_bytes):
        path = self.manifest_path(repo, tag)
        doc, refs = self._validate_dag(body, max_bytes)
        # durable write
        try:
            os.makedirs(os.path.dirname(path), exist_ok=True)
        except OSError:
            pass
        tmp = "%s.tmp.%d.%s" % (path, os.getpid(), uuid.uuid4().hex)
        with open(tmp, "wb") as fh:
            # stream write
            mv = memoryview(body)
            off = 0
            while off < len(mv):
                n = fh.write(mv[off:off+CHUNK])
                if n is None: break
                off += n
            fh.flush()
            try: os.fsync(fh.fileno())
            except OSError: pass
        os.replace(tmp, path)
        try:
            dfd = os.open(os.path.dirname(path), os.O_RDONLY)
            try: os.fsync(dfd)
            finally: os.close(dfd)
        except OSError:
            pass
        # fsync file
        try:
            fd2 = os.open(path, os.O_RDONLY)
            try: os.fsync(fd2)
            finally: os.close(fd2)
        except OSError:
            pass
        return list(refs)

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
            try:
                if not os.path.isdir(rdir) or not REPO_RE.match(repo):
                    continue
            except OSError:
                continue
            try:
                names = sorted(os.listdir(rdir))
            except OSError:
                continue
            for name in names:
                if name.endswith(".json") and TAG_RE.match(name[:-5]):
                    out.append((repo, name[:-5]))
        return out

    def _collect_transitive_refs(self, max_bytes):
        refs = set()
        for repo, tag in self.list_manifests():
            try:
                with open(self.manifest_path(repo, tag), "rb") as fh:
                    body = fh.read(max_bytes+1)
                    if len(body) > max_bytes:
                        continue
                    doc = json.loads(body.decode("utf-8"))
            except (OSError, ValueError, UnicodeDecodeError):
                continue
            if not isinstance(doc, dict) or doc.get("schemaVersion") != 2:
                continue
            # BFS limited
            stack = [(doc, 0)]
            seen_idx = set()
            # track path for cycle avoidance (just avoid infinite)
            while stack:
                cur, depth = stack.pop()
                if depth > 8:
                    continue
                mt = cur.get("mediaType")
                if mt == "application/vnd.oci.image.index.v1+json":
                    mans = cur.get("manifests")
                    if not isinstance(mans, list):
                        continue
                    for desc in mans:
                        try:
                            if not isinstance(desc, dict): continue
                            d = desc.get("digest"); s = desc.get("size")
                            if not isinstance(d, str) or not DIGEST_RE.match(d): continue
                            if not isinstance(s, int) or isinstance(s, bool) or s < 0: continue
                        except Exception:
                            continue
                        refs.add(d)
                        if d in seen_idx:
                            continue
                        seen_idx.add(d)
                        # load child
                        try:
                            bp = self.blob_path(d)
                        except StoreError:
                            continue
                        try:
                            st = os.stat(bp)
                        except OSError:
                            continue
                        if st.st_size != s:
                            continue
                        if st.st_size > max_bytes:
                            continue
                        try:
                            with open(bp, "rb") as fh2:
                                cdata = fh2.read(max_bytes+1)
                            if len(cdata) > max_bytes:
                                continue
                            cdoc = json.loads(cdata.decode("utf-8"))
                        except (OSError, ValueError, UnicodeDecodeError):
                            continue
                        if not isinstance(cdoc, dict) or cdoc.get("schemaVersion") != 2:
                            continue
                        cmt = cdoc.get("mediaType")
                        if cmt == "application/vnd.oci.image.index.v1+json":
                            stack.append((cdoc, depth+1))
                        else:
                            cfg = cdoc.get("config"); lys = cdoc.get("layers")
                            if not isinstance(cfg, dict) or not isinstance(lys, list):
                                continue
                            ok = True
                            for dd in [cfg]+lys:
                                if not isinstance(dd, dict): ok=False; break
                                dd_d = dd.get("digest"); dd_s = dd.get("size")
                                if not isinstance(dd_d, str) or not DIGEST_RE.match(dd_d): ok=False; break
                                if not isinstance(dd_s, int) or isinstance(dd_s, bool) or dd_s<0: ok=False; break
                            if not ok:
                                continue
                            for dd in [cfg]+lys:
                                refs.add(dd["digest"])
                else:
                    cfg = cur.get("config"); lys = cur.get("layers")
                    if not isinstance(cfg, dict) or not isinstance(lys, list):
                        continue
                    for dd in [cfg]+lys:
                        if not isinstance(dd, dict): continue
                        dd_d = dd.get("digest")
                        if isinstance(dd_d, str) and DIGEST_RE.match(dd_d):
                            refs.add(dd_d)
        return refs

    def referenced_digests(self, max_bytes=1048576):
        # use cfg max if available? default 1MiB; caller passes cfg value
        return self._collect_transitive_refs(max_bytes)
PY


# --- step 38 (exit 0, 0.1s)
cat > /app/blobd/server.py <<'PY'
"""HTTP API for blobd (see STORAGE.md for the contract)."""
import json
import re
import urllib.parse
import os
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
            try:
                self.wfile.write(body)
            except (BrokenPipeError, ConnectionResetError):
                pass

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
            length = int(value.strip())
        except (ValueError, AttributeError):
            raise StoreError(400, "BAD_REQUEST", "bad Content-Length")
        if length < 0:
            raise StoreError(400, "BAD_REQUEST", "bad Content-Length")
        return length

    def _drain(self, n):
        # discard n bytes from rfile without buffering all at once
        remaining = n
        while remaining > 0:
            b = self.rfile.read(min(CHUNK, remaining))
            if not b:
                break
            remaining -= len(b)

    def _read_body(self, limit=None):
        length = self._content_length()
        if limit is not None and length > limit:
            # drain to keep connection usable, then raise
            self._drain(length)
            raise StoreError(400, "MANIFEST_INVALID", "manifest too large")
        if length == 0:
            return b""
        # stream into bytearray but bounded
        buf = bytearray()
        remaining = length
        while remaining > 0:
            b = self.rfile.read(min(CHUNK, remaining))
            if not b:
                break
            buf.extend(b)
            remaining -= len(b)
        return bytes(buf)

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
            # ensure any unread body drained? For PATCH/PUT with Content-Length we already read via handlers.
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
            # stream
            off = 0
            while off < len(body):
                try:
                    self.wfile.write(body[off:off+CHUNK])
                except (BrokenPipeError, ConnectionResetError):
                    break
                off += CHUNK

    def put_manifest(self, repo, tag):
        body = self._read_body()
        refs = self.server.store.put_manifest(repo, tag, body, self.server.cfg["max_manifest_bytes"])
        self.server.log.info("manifest %s:%s stored (%d blobs)", repo, tag, len(refs))
        self._send_json(201, {"repo": repo, "tag": tag, "blobs": len(refs)})

    def delete_manifest(self, repo, tag):
        self.server.store.delete_manifest(repo, tag)
        self.server.log.info("manifest %s:%s deleted", repo, tag)
        self._send_json(202, {"deleted": f"{repo}:{tag}"})

    def head_blob(self, digest):
        # validate format -> 404 BLOB_UNKNOWN per contract? blob_size raises 404 for invalid
        try:
            size = self.server.store.blob_size(digest)
        except StoreError as e:
            raise e
        if size is None:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")
        self.send_response(200)
        self.send_header("Content-Length", str(size))
        self.send_header("Docker-Content-Digest", digest)
        self.end_headers()

    def get_blob(self, digest):
        # validate digest format
        from storage import DIGEST_RE as _DR
        if not _DR.match(digest or ""):
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")
        path = self.server.store.blob_path(digest)
        try:
            st = os.stat(path)
        except FileNotFoundError:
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
                    b = fh.read(CHUNK)
                    if not b: break
                    try:
                        self.wfile.write(b)
                    except (BrokenPipeError, ConnectionResetError):
                        break
        except FileNotFoundError:
            pass

    def start_upload(self):
        # drain any body if present
        try:
            l = self._content_length()
            if l: self._drain(l)
        except StoreError:
            pass
        upload_id = self.server.store.new_upload()
        self._send_json(202, {"upload_id": upload_id, "offset": 0},
                        {"Location": f"/uploads/{upload_id}"})

    def get_upload(self, upload_id):
        self._send_json(200, {"upload_id": upload_id,
                              "offset": self.server.store.upload_offset(upload_id)})

    def _parse_content_range(self, length):
        cr = self.headers.get("Content-Range")
        if cr is None:
            return None
        cr = cr.strip()
        # expect start-end
        try:
            if "-" not in cr:
                raise ValueError()
            # allow "bytes start-end" prefix?
            if cr.lower().startswith("bytes"):
                cr = cr[5:].strip()
            s, e = cr.split("-", 1)
            s = int(s.strip()); e = int(e.strip())
        except ValueError:
            raise StoreError(400, "BAD_REQUEST", "bad Content-Range")
        if e < s or (e - s + 1) != length:
            raise StoreError(400, "BAD_REQUEST", "bad Content-Range")
        if s < 0:
            raise StoreError(400, "BAD_REQUEST", "bad Content-Range")
        return s

    def patch_upload(self, upload_id):
        length = self._content_length()
        start = self._parse_content_range(length)
        # stream append with offset check without buffering whole body first
        try:
            offset = self.server.store.append_upload_stream(upload_id, self.rfile, length, expected_start=start)
        except StoreError as e:
            if e.status in (404, 416):
                # need to drain unread body on 404/416 (we haven't read it)
                if e.status == 404:
                    # validate upload id format already handled; drain
                    self._drain(length)
                elif e.status == 416:
                    self._drain(length)
                raise
            raise
        self._send_json(202, {"upload_id": upload_id, "offset": offset})

    def finish_upload(self, upload_id):
        digest = (self.query.get("digest") or [""])[0]
        # stream optional final chunk directly into upload without full buffering
        length = self._content_length()
        if length:
            # append, but if upload missing -> 404; drain handled inside?
            try:
                self.server.store.append_upload_stream(upload_id, self.rfile, length, expected_start=None)
            except StoreError as e:
                if e.status == 404:
                    self._drain(0)  # already consumed? append consumed; just raise
                raise
        size = self.server.store.finalize_upload(upload_id, digest)
        self.server.log.info("blob %s committed (%d bytes)", digest, size)
        self._send_json(201, {"digest": digest, "size": size},
                        {"Location": f"/blobs/{digest}"})

    def cancel_upload(self, upload_id):
        self.server.store.cancel_upload(upload_id)
        self.send_response(204)
        self.end_headers()

    def run_gc(self):
        # drain body if any
        try:
            l = self._content_length()
            if l: self._drain(l)
        except StoreError:
            pass
        result = self.server.collector.run()
        self._send_json(200, result)
PY

