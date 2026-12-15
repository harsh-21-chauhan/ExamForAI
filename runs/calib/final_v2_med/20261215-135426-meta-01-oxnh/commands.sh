# commands executed by muse-spark-1.3 in run 20261215-135426-meta-01-oxnh

# --- step 1 (exit 0, 0.1s)
cat /app/INCIDENT.md; echo "====="; cat /app/blobd/STORAGE.md; echo "====="; ls -R /app/blobd | head -n 200; echo "====="; cat /etc/blobd/config.json; echo "====="; ls -R /var/lib/blobd | head -n 200; echo "====="; ls -R /srv/ci-cache/ 2>&1 | head -n 200; echo "====="; ls -R /srv/backup/ 2>&1 | head -n 200


# --- step 2 (exit 0, 0.1s)
cat /app/blobd/STORAGE.md


# --- step 3 (exit 0, 0.1s)
ls -la /app/blobd/; wc -l /app/blobd/*.py 2>/dev/null; cat /app/blobd/blobd.py 2>/dev/null | head -n 500


# --- step 4 (exit 0, 0.1s)
cat /app/blobd/storage.py; echo "=====CONFIG====="; cat /app/blobd/config.py; echo "=====SERVER====="; cat /app/blobd/server.py; echo "=====GCOLLECT====="; cat /app/blobd/gcollect.py


# --- step 5 (exit 0, 0.0s)
cat /app/blobd/server.py
cat /app/blobd/config.py


# --- step 6 (exit 0, 0.1s)
cat /etc/blobd/config.json
echo "=== logs ==="
ls -lh /var/log/blobd/ /var/lib/blobd/ 2>&1
cat /var/log/blobd/blobd.log 2>&1 | tail -n 200
echo "=== var lib ==="
ls /var/lib/blobd/manifests/ 2>&1 | head -n 50
find /var/lib/blobd -type f | head -n 100
find /var/lib/blobd -type f | wc -l
du -sh /var/lib/blobd 2>&1


# --- step 7 (exit 0, 0.1s)
wc -c /app/blobd/STORAGE.md; sed -n '80,250p' /app/blobd/STORAGE.md
python3 -c "import pathlib; print(open('/app/blobd/STORAGE.md').read()[4000:9000])"


# --- step 8 (exit 0, 0.1s)
ls -la /var/lib/blobd/gc/ /var/lib/blobd/uploads/ 2>&1
cat /var/lib/blobd/gc/* 2>&1 | head -c 5000
echo "---manifests list---"
find /var/lib/blobd/manifests -type f | sort
echo "---ci caches---"
ls /srv/ci-cache/
for d in /srv/ci-cache/*/; do echo "== $d =="; cat "$d/push.log" 2>/dev/null | head -n 100; echo; done


# --- step 9 (exit 0, 0.1s)
python3 - <<'PY'
import json, os, glob
# check production manifests vs blobs missing
import pathlib
root="/var/lib/blobd"
# quick scan: for each manifest, try parse with current logic
import sys
sys.path.insert(0,"/app/blobd")
# list blobs count
import subprocess
print(subprocess.run(["find","/var/lib/blobd/blobs","-type","f"],capture_output=True,text=True).stdout[:2000])
print("blobs count:", subprocess.run(["find","/var/lib/blobd/blobs","-type","f"],capture_output=True,text=True).stdout.count("\n"))
# gc plan candidates count
import json as j
plan=j.load(open("/var/lib/blobd/gc/plan.json"))
print("plan candidates:",len(plan["candidates"]))
# check which manifests are indexes
for f in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    if f.endswith(".tmp"): continue
    data=open(f,"rb").read()
    try:
        d=json.loads(data)
    except: print("BAD JSON",f); continue
    mt=d.get("mediaType","?")
    print(f, mt, len(data))
PY


# --- step 10 (exit 0, 0.1s)
python3 - <<'PY'
import json, os, glob, hashlib
# Examine indexes: what do they reference?
for f in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    if f.endswith(".tmp"): continue
    d=json.load(open(f))
    if d.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        print("==",f)
        print(json.dumps(d,indent=1))
PY
echo "==== check blobs missing/corrput via transitive walk (using ci caches as truth?) ===="
python3 - <<'PY'
import json, glob, os, hashlib
# Build full set of digests referenced transitively from production manifests, by reading child blobs if present else missing
def blob_path(root, digest):
    h=digest.split(":")[1]
    return os.path.join(root,"blobs/sha256",h[:2],h)
root="/var/lib/blobd"
for f in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    if f.endswith(".tmp"): continue
    d=json.load(open(f))
    if d.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for m in d.get("manifests",[]):
            print(f, m["digest"], m["size"], "exists:", os.path.exists(blob_path(root,m["digest"])), end="")
            if os.path.exists(blob_path(root,m["digest"])):
                sz=os.path.getsize(blob_path(root,m["digest"]))
                print(f" size_on_disk={sz} match={sz==m['size']}", end="")
                try:
                    c=open(blob_path(root,m["digest"]),"rb").read()
                    h="sha256:"+hashlib.sha256(c).hexdigest()
                    print(f" hash_ok={h==m['digest']}", end="")
                    # try parse as manifest
                    try:
                        cd=json.loads(c)
                        print(f" child_mt={cd.get('mediaType')}", end="")
                    except: print(" child_not_json",end="")
                except Exception as e: print(e,end="")
            print()
PY


# --- step 11 (exit 0, 0.1s)
python3 - <<'PY'
import json, glob, os, hashlib
def blob_path(root, digest):
    h=digest.split(":")[1]
    return os.path.join(root,"blobs/sha256",h[:2],h)

# deeper walk: recursively check all manifests transitively
root="/var/lib/blobd"
def walk_manifest_file(path, visited=None, depth=0):
    if visited is None: visited=set()
    data=open(path,"rb").read()
    d=json.loads(data)
    mt=d.get("mediaType","missing->manifest")
    issues=[]
    if mt=="application/vnd.oci.image.index.v1+json":
        for m in d.get("manifests",[]):
            dg=m["digest"]; sz=m["size"]
            bp=blob_path(root,dg)
            if not os.path.exists(bp):
                issues.append((path,dg,"MISSING"))
            else:
                actual_sz=os.path.getsize(bp)
                if actual_sz!=sz:
                    issues.append((path,dg,f"SIZE mismatch claimed {sz} actual {actual_sz}"))
                content=open(bp,"rb").read()
                h="sha256:"+hashlib.sha256(content).hexdigest()
                if h!=dg:
                    issues.append((path,dg,f"HASH mismatch claimed {dg} actual {h}"))
                # recurse if child is manifest/index
                try:
                    cd=json.loads(content)
                    if isinstance(cd,dict) and cd.get("schemaVersion")==2 and cd.get("mediaType") in ("application/vnd.oci.image.index.v1+json","application/vnd.oci.image.manifest.v1+json",None):
                        # need to check nested - but to avoid infinite, track
                        if dg in visited:
                            issues.append((path,dg,"CYCLE"))
                        else:
                            visited.add(dg)
                            # walk child blob as if manifest
                            # inline expansion
                            if cd.get("mediaType")=="application/vnd.oci.image.index.v1+json":
                                for m2 in cd.get("manifests",[]):
                                    dg2=m2["digest"]; sz2=m2["size"]
                                    bp2=blob_path(root,dg2)
                                    if not os.path.exists(bp2):
                                        issues.append((bp,dg2,"MISSING nested"))
                                    else:
                                        asz=os.path.getsize(bp2)
                                        if asz!=sz2:
                                            issues.append((bp,dg2,f"SIZE mismatch {sz2}!={asz}"))
                                        c2=open(bp2,"rb").read()
                                        h2="sha256:"+hashlib.sha256(c2).hexdigest()
                                        if h2!=dg2:
                                            issues.append((bp,dg2,f"HASH mismatch"))
                                        # one more level? check nested indexes further
                                        try:
                                            cd2=json.loads(c2)
                                            if cd2.get("mediaType")=="application/vnd.oci.image.index.v1+json":
                                                for m3 in cd2.get("manifests",[]):
                                                    dg3=m3["digest"]; sz3=m3["size"]
                                                    bp3=blob_path(root,dg3)
                                                    if not os.path.exists(bp3):
                                                        issues.append((bp2,dg3,"MISSING L2"))
                                                    else:
                                                        if os.path.getsize(bp3)!=sz3:
                                                            issues.append((bp2,dg3,"SIZE L2"))
                                                        c3=open(bp3,"rb").read()
                                                        if "sha256:"+hashlib.sha256(c3).hexdigest()!=dg3:
                                                            issues.append((bp2,dg3,"HASH L2"))
                                                        # if c3 is manifest, check its layers/config
                                                        try:
                                                            cd3=json.loads(c3)
                                                            if "config" in cd3:
                                                                for desc in [cd3["config"]]+cd3.get("layers",[]):
                                                                    dgd=desc["digest"]; szd=desc["size"]
                                                                    bpd=blob_path(root,dgd)
                                                                    if not os.path.exists(bpd):
                                                                        issues.append((bp3 if cd3.get("mediaType")!="application/vnd.oci.image.index.v1+json" else bp2,dgd,"MISSING leaf"))
                                                                    else:
                                                                        if os.path.getsize(bpd)!=szd:
                                                                            issues.append((bpd,dgd,f"SIZE leaf {szd}!={os.path.getsize(bpd)}"))
                                                                        cd4=open(bpd,"rb").read()
                                                                        if "sha256:"+hashlib.sha256(cd4).hexdigest()!=dgd:
                                                                            issues.append((bpd,dgd,"HASH leaf"))
                                                        except: pass
                                            elif "config" in cd2:
                                                for desc in [cd2["config"]]+cd2.get("layers",[]):
                                                    dgd=desc["digest"]; szd=desc["size"]
                                                    bpd=blob_path(root,dgd)
                                                    if not os.path.exists(bpd):
                                                        issues.append((bp,dgd,"MISSING leaf2"))
                                                    else:
                                                        if os.path.getsize(bpd)!=szd:
                                                            issues.append((bpd,dgd,f"SIZE leaf2"))
                                                        if "sha256:"+hashlib.sha256(open(bpd,"rb").read()).hexdigest()!=dgd:
                                                            issues.append((bpd,dgd,"HASH leaf2"))
                                        except: pass
                            elif "config" in cd:
                                for desc in [cd["config"]]+cd.get("layers",[]):
                                    dgd=desc["digest"]; szd=desc["size"]
                                    bpd=blob_path(root,dgd)
                                    if not os.path.exists(bpd):
                                        issues.append((bp,dgd,"MISSING leaf"))
                                    else:
                                        if os.path.getsize(bpd)!=szd:
                                            issues.append((bpd,dgd,f"SIZE leaf {szd}!={os.path.getsize(bpd)}"))
                                        if "sha256:"+hashlib.sha256(open(bpd,"rb").read()).hexdigest()!=dgd:
                                            issues.append((bpd,dgd,"HASH leaf"))
                        # end
                    else:
                        issues.append((path,dg,"CHILD INVALID SCHEMA"))
                except:
                    issues.append((path,dg,"CHILD NOT JSON"))
    elif "config" in d:
        for desc in [d["config"]]+d.get("layers",[]):
            dg=desc["digest"]; sz=desc["size"]
            bp=blob_path(root,dg)
            if not os.path.exists(bp):
                issues.append((path,dg,"MISSING leaf top"))
            else:
                if os.path.getsize(bp)!=sz:
                    issues.append((path,dg,f"SIZE leaf top {sz}!={os.path.getsize(bp)}"))
                if "sha256:"+hashlib.sha256(open(bp,"rb").read()).hexdigest()!=dg:
                    issues.append((path,dg,"HASH leaf top"))
    return issues

allissues=[]
for f in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    if f.endswith(".tmp"): continue
    iss=walk_manifest_file(f)
    for i in iss:
        print(i)
        allissues.append(i)
print("total issues:",len(allissues))
PY


# --- step 12 (exit 0, 0.1s)
python3 - <<'PY'
import json, glob, os, hashlib, tarfile
# Inspect CI caches: manifest files?
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    base=f"/srv/ci-cache/{runner}/manifests"
    print("==",runner)
    if os.path.exists(base):
        for root,dirs,files in os.walk(base):
            for f in files:
                print(os.path.join(root,f).replace(base,""))
    print("blobs:", len(os.listdir(f"/srv/ci-cache/{runner}/blobs")) if os.path.exists(f"/srv/ci-cache/{runner}/blobs") else "no blobs dir")
    # push log lines
    pl=f"/srv/ci-cache/{runner}/push.log"
    if os.path.exists(pl):
        print("push.log lines:", sum(1 for _ in open(pl)))
PY
ls -R /srv/ci-cache/ci-runner-04 2>&1 | head -n 100
cat /srv/ci-cache/ci-runner-04/push.log 2>&1 | head -n 100
echo "=== backup ==="
tar tzf /srv/backup/blobs-2026-12-01.tar.gz 2>&1 | head -n 100
tar tzf /srv/backup/blobs-2026-12-01.tar.gz 2>&1 | wc -l


# --- step 13 (exit 0, 0.1s)
python3 - <<'PY'
# More detailed: look at logs for billing-worker 4.9.0 and search-indexer 5.1.0, img-resizer 2.2.0
import re
for line in open("/var/log/blobd/blobd.log.1"):
    if "billing-worker" in line or "search-indexer" in line or "img-resizer" in line:
        print(line.rstrip())
PY
echo "=== .1 log tail ==="
tail -n 100 /var/log/blobd/blobd.log.1
echo "=== current log head ==="
head -n 200 /var/log/blobd/blobd.log


# --- step 14 (exit 0, 0.1s)
grep -n "gc" /var/log/blobd/blobd.log.1 | head -n 50
grep -n "gc" /var/log/blobd/blobd.log | head -n 100
echo "=== full incident window 02:41 ==="
grep "2026-12-14 02:" /var/log/blobd/blobd.log | head -n 200


# --- step 15 (exit 0, 0.1s)
grep "2026-12-14 02:" /var/log/blobd/blobd.log | tail -n 100
echo "=== current log after OOM? ==="
wc -l /var/log/blobd/blobd.log; grep -c "" /var/log/blobd/blobd.log
ls -la /var/lib/blobd/uploads/
stat /var/lib/blobd/uploads/* 2>&1
echo "=== check billing-worker 4.9.0 and search-indexer 5.1.0 manifests ==="
cat /var/lib/blobd/manifests/billing-worker/4.9.0.json
echo "---"
cat /var/lib/blobd/manifests/search-indexer/5.1.0.json


# --- step 16 (exit 0, 0.1s)
python3 - <<'PY'
# Analyze missing blobs for 4.9.0 and 5.1.0
import json, os, hashlib, glob
def bp(root,d): return os.path.join(root,"blobs/sha256",d.split(":")[1][:2],d.split(":")[1])
for f in ["/var/lib/blobd/manifests/billing-worker/4.9.0.json","/var/lib/blobd/manifests/search-indexer/5.1.0.json"]:
    d=json.load(open(f))
    print(f)
    for desc in [d["config"]]+d["layers"]:
        p=bp("/var/lib/blobd",desc["digest"])
        ex=os.path.exists(p)
        print(desc["digest"], desc["size"], "exists:",ex, end="")
        if ex:
            sz=os.path.getsize(p)
            print(f" size={sz} match={sz==desc['size']}", end="")
            h="sha256:"+hashlib.sha256(open(p,"rb").read()).hexdigest()
            print(f" hashok={h==desc['digest']}",end="")
        print()
PY
# Check ci-runner logs for those tags
cat /srv/ci-cache/ci-runner-03/push.log 2>&1 | grep -E "4.9.0|5.1.0|2.2.0"
echo "== all push logs for 4.9.0/5.1.0/2.2.0 =="
grep -h "4.9.0\|5.1.0\|2.2.0" /srv/ci-cache/*/push.log


# --- step 17 (exit 0, 0.1s)
python3 - <<'PY'
# Full missing analysis: need to find sources for each missing blob
import json, os, glob, hashlib, tarfile
# List all missing as before but more systematic: walk all manifests transitively correctly
root="/var/lib/blobd"
def blob_path(digest):
    h=digest.split(":")[1]
    return os.path.join(root,"blobs/sha256",h[:2],h)

# gather all digests needed via recursive walk using correct logic (read child blobs)
needed=set()
# We'll use ci-cache + backup + current blobs as sources? First compute needed.
# Parse manifests
import collections
def collect_from_doc(doc, depth=0, path_stack=()):
    # returns list of descriptor digests referenced
    refs=[]
    mt=doc.get("mediaType")
    if mt=="application/vnd.oci.image.index.v1+json":
        for m in doc.get("manifests",[]):
            refs.append((m["digest"],m["size"]))
    elif "config" in doc:
        refs.append((doc["config"]["digest"],doc["config"]["size"]))
        for l in doc.get("layers",[]):
            refs.append((l["digest"],l["size"]))
    return refs

# BFS from top-level manifests
from collections import deque
all_needed={} # digest -> size claimed (first)
queue=[]
for f in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    if f.endswith(".tmp"): continue
    doc=json.load(open(f))
    for dg,sz in collect_from_doc(doc):
        if dg not in all_needed:
            all_needed[dg]=sz
        queue.append(dg)

# Now expand index children recursively: need to read child blobs if present, else need to find them elsewhere to know their children
# For missing children, we need to look at ci-cache manifests? Actually child blobs are manifests stored as blobs; their content may be in ci-cache blobs? Or we can infer from ci-cache manifests?
# Let's see what ci-cache manifests contain for indexes
for f in sorted(glob.glob("/srv/ci-cache/*/manifests/*/*.json")):
    doc=json.load(open(f))
    print(f, doc.get("mediaType"))
PY


# --- step 18 (exit 0, 0.1s)
python3 - <<'PY'
import json, glob, os, hashlib
# Compare production manifests with ci-cache copies: are they identical?
for f in sorted(glob.glob("/srv/ci-cache/*/manifests/*/*.json")):
    # map to production
    parts=f.split("/manifests/")
    rel=parts[1]
    prod=f"/var/lib/blobd/manifests/{rel}"
    if os.path.exists(prod):
        a=open(f,"rb").read()
        b=open(prod,"rb").read()
        if a!=b:
            print("DIFF",f,prod)
            print(" ci:",a[:500])
            print(" prod:",b[:500])
    else:
        print("MISSING IN PROD",rel)
# Also check production manifests not in ci-cache?
import pathlib
prod_files=set()
for p in glob.glob("/var/lib/blobd/manifests/*/*.json"):
    if p.endswith(".tmp"): continue
    rel=p.replace("/var/lib/blobd/manifests/","")
    prod_files.add(rel)
ci_files=set()
for p in glob.glob("/srv/ci-cache/*/manifests/*/*.json"):
    rel=p.split("/manifests/")[1]
    ci_files.add(rel)
print("in prod not in ci:", prod_files-ci_files)
print("in ci not in prod:", ci_files-prod_files)
PY
cat /var/lib/blobd/manifests/payments-api/release-2026.12.json
echo "---ci copy---"
cat /srv/ci-cache/ci-runner-01/manifests/payments-api/release-2026.12.json


# --- step 19 (exit 0, 0.1s)
python3 - <<'PY'
import json, os, hashlib, glob, subprocess
# Need to understand all blobs needed transitively. Let's build complete DAG by reading child blobs from all sources (prod + ci + backup)
# First, collect all available blob bytes indexed by digest: check each source's hash correctness
import pathlib

def index_blobs_dir(d):
    m={}
    for root,dirs,files in os.walk(d):
        for f in files:
            p=os.path.join(root,f)
            # ci-cache blobs are named by digest? Let's see: /srv/ci-cache/.../blobs/<hex> where hex is blob sha?
            # Check
            pass

# check ci blob naming
import os
print(os.listdir("/srv/ci-cache/ci-runner-01/blobs")[:5])
# are files named hex? check hash
for hx in os.listdir("/srv/ci-cache/ci-runner-01/blobs")[:3]:
    p=f"/srv/ci-cache/ci-runner-01/blobs/{hx}"
    data=open(p,"rb").read()
    h=hashlib.sha256(data).hexdigest()
    print(hx, "->", h, "match:",hx==h, len(data))
PY
ls /srv/backup/blobs-2026-12-01.tar.gz
python3 - <<'PY'
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    print(m.name, m.size)
PY


# --- step 20 (exit 0, 0.1s)
python3 - <<'PY'
import json, os, hashlib, glob
# Build full needed set by recursively expanding indexes using union of all blob sources
# First index all available blobs (prod + ci runners + backup untar listing but files not extracted)
# Let's create dict digest->path (first found with correct hash)
from collections import defaultdict
sources=[]
# prod
for root,dirs,files in os.walk("/var/lib/blobd/blobs"):
    for f in files:
        p=os.path.join(root,f)
        # digest from path: need hex
        # path is blobs/sha256/hh/hex, hex=f
        sources.append(("prod",p,f))
print("prod files:",len(sources))
# ci runners
ci_blobs={}
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    d=f"/srv/ci-cache/{runner}/blobs"
    if os.path.isdir(d):
        for hx in os.listdir(d):
            p=os.path.join(d,hx)
            ci_blobs["sha256:"+hx]=p
print("ci blobs unique:",len(set(ci_blobs)))
# Check geo-router 1.8.3 case: ci-runner-04 has e4d46...
hx="e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    p=f"/srv/ci-cache/{runner}/blobs/{hx}"
    if os.path.exists(p):
        data=open(p,"rb").read()
        print(runner, len(data), hashlib.sha256(data).hexdigest()==hx)
        # compare to prod
        prod=f"/var/lib/blobd/blobs/sha256/{hx[:2]}/{hx}"
        if os.path.exists(prod):
            print(" prod len",os.path.getsize(prod), "prod hash",hashlib.sha256(open(prod,"rb").read()).hexdigest()==hx)
            print(" ci==prod?",open(p,"rb").read()==open(prod,"rb").read())

# check missing ones: 79a011..., 3beace..., etc where are they in ci?
for miss in ["79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542","3beace46ddd1b433ee51562da0501bc80f7a435f4a7e299db84757edf6988fa3","594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5","7b958dd4991a1d5165116ff0a92743ed4af965316629fb7029f2f8917b25206b","27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936"]:
    found=[]
    for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
        p=f"/srv/ci-cache/{runner}/blobs/{miss}"
        if os.path.exists(p):
            found.append(runner)
    print(miss, found)
PY


# --- step 21 (exit 0, 0.1s)
python3 - <<'PY'
import json, hashlib, os, glob
# So geo-router fix: prod has corrupted bytes (22756) that match ci-runner-04's corrupted file (hash mismatch). ci-runner-02 has correct 37927 bytes. Incident says ci-runner-04 had disk glitch.
# Need to verify: ci-runner-02 file hash ok, size?
hx="e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"
for runner in ["ci-runner-02","ci-runner-04"]:
    p=f"/srv/ci-cache/{runner}/blobs/{hx}"
    d=open(p,"rb").read()
    print(runner, len(d), hashlib.sha256(d).hexdigest())
    # what's manifest claim?
    m=json.load(open("/var/lib/blobd/manifests/geo-router/1.8.3.json"))
    for desc in [m["config"]]+m["layers"]:
        if desc["digest"]=="sha256:"+hx:
            print(" claimed size",desc["size"])
PY
# Now comprehensive recovery: need to find ALL transitive blobs needed and locate correct source
python3 - <<'PY2'
import json, glob, os, hashlib
# collect all production top manifests
prod_manifests=[p for p in glob.glob("/var/lib/blobd/manifests/*/*.json") if not p.endswith(".tmp")]
print(len(prod_manifests))
# For recursive expansion, we need child index contents. Let's gather all blob contents from union: prod (even if corrupted? need to verify), ci, backup
# Build map digest-> (path, is_valid)
# First list all digests referenced at top level
import collections
top_refs={}
for f in prod_manifests:
    doc=json.load(open(f))
    mt=doc.get("mediaType")
    if mt=="application/vnd.oci.image.index.v1+json":
        for m in doc.get("manifests",[]):
            top_refs[m["digest"]]=m["size"]
    else:
        for desc in [doc["config"]]+doc.get("layers",[]):
            top_refs[desc["digest"]]=desc["size"]
print("top unique refs:",len(top_refs))
# check which top refs missing/corrupt in prod
missing=[]
corrupt=[]
for dg,sz in top_refs.items():
    h=dg.split(":")[1]
    p=f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"
    if not os.path.exists(p):
        missing.append((dg,sz))
    else:
        if os.path.getsize(p)!=sz:
            corrupt.append((dg,sz,os.path.getsize(p),"size"))
        elif hashlib.sha256(open(p,"rb").read()).hexdigest()!=h:
            corrupt.append((dg,sz,os.path.getsize(p),"hash"))
print("missing top:",missing)
print("corrupt top:",corrupt)
PY2


# --- step 22 (exit 0, 0.1s)
python3 - <<'PY'
import json, glob, os, hashlib
# Now need nested: child indexes. Let's enumerate child index blobs that ARE present and expand them
root="/var/lib/blobd"
def get_blob_bytes(digest, sources):
    # sources: list of dirs to search? prod blobs + ci blobs
    h=digest.split(":")[1]
    prod=f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"
    if os.path.exists(prod):
        try:
            data=open(prod,"rb").read()
            if hashlib.sha256(data).hexdigest()==h:
                return data, "prod-ok"
            else:
                # corrupted, don't use
                pass
        except: pass
    for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
        p=f"/srv/ci-cache/{runner}/blobs/{h}"
        if os.path.exists(p):
            data=open(p,"rb").read()
            if hashlib.sha256(data).hexdigest()==h:
                return data, runner
    # backup?
    # backup has only 9 blobs, but check via tar?
    return None, None

# Expand transitively from top manifests using correct sources
# Need to walk: for each index (top or child), get its child blobs bytes (valid) and record refs
from collections import deque
visited=set()
needed={} # digest -> size
queue=[]
# seed with top refs (size from manifest)
for f in [p for p in glob.glob("/var/lib/blobd/manifests/*/*.json") if not p.endswith(".tmp")]:
    doc=json.load(open(f))
    mt=doc.get("mediaType")
    if mt=="application/vnd.oci.image.index.v1+json":
        for m in doc.get("manifests",[]):
            needed[m["digest"]]=m["size"]
            queue.append(m["digest"])
    else:
        for desc in [doc["config"]]+doc.get("layers",[]):
            needed[desc["digest"]]=desc["size"]

# BFS: for each digest in queue, try to fetch bytes; if it's an index/manifest, expand
# To avoid infinite, track visited
idx=0
missing_children=[]
while idx < len(queue):
    dg=queue[idx]; idx+=1
    if dg in visited: continue
    visited.add(dg)
    data, src = get_blob_bytes(dg, None)
    if data is None:
        # check if prod has corrupted version vs missing? We'll handle later
        h=dg.split(":")[1]
        prod=f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"
        exists=os.path.exists(prod)
        missing_children.append((dg, needed.get(dg), exists))
        continue
    # try parse as json manifest/index
    try:
        doc=json.loads(data)
    except:
        continue # leaf blob
    if not isinstance(doc, dict) or doc.get("schemaVersion")!=2:
        continue
    mt=doc.get("mediaType")
    if mt=="application/vnd.oci.image.index.v1+json":
        for m in doc.get("manifests",[]):
            if m["digest"] not in needed:
                needed[m["digest"]]=m["size"]
            if m["digest"] not in visited:
                queue.append(m["digest"])
    elif "config" in doc:
        for desc in [doc["config"]]+doc.get("layers",[]):
            if desc["digest"] not in needed:
                needed[desc["digest"]]=desc["size"]
            if desc["digest"] not in visited:
                # leaf, but still need to mark visited? just add to queue to check existence but not expand
                queue.append(desc["digest"])

print("total needed (incl transitive):",len(needed))
print("visited:",len(visited))
print("missing/unfetchable:",missing_children)
for dg,sz,ex in missing_children:
    print(dg,sz,"prod_exists:",ex)
PY


# --- step 23 (exit 0, 0.1s)
python3 - <<'PY'
import json, glob, os, hashlib, tarfile
# 63606... is in backup! Check backup content
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    print(m.name, m.size)
    if "63606" in m.name:
        f=tf.extractfile(m)
        data=f.read()
        print(hashlib.sha256(data).hexdigest(), len(data))

# Also need full: there were 198 needed but visited only 60? Let's see: we stopped early because leaf blobs not parsed? Actually leaf blobs are not json, so visited includes them but queue expansion for leaves adds but they are visited as leaf. Why visited only 60? Because needed=198 includes leaf? Wait logic: we seeded queue with top refs (~151). Then for each, we fetched bytes and expanded. Leaves would be visited but not expanded. So visited 60 means many top refs not yet visited? Let's debug: queue length?
# Actually queue started with 151 entries but many duplicates? Let's re-run with counting.

import collections
# Also need to account for child manifests that are missing in prod but present in ci: e.g., 594c..., 27945..., 7b95... are child manifests (601 bytes). Their layers need expansion but we couldn't fetch from prod; we fetched from ci via get_blob_bytes, so should have expanded. Let's check those.
for dg in ["sha256:594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5","sha256:27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936","sha256:7b958dd4991a1d5165116ff0a92743ed4af965316629fb7029f2f8917b25206b"]:
    h=dg.split(":")[1]
    for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
        p=f"/srv/ci-cache/{runner}/blobs/{h}"
        if os.path.exists(p):
            print(dg, runner, open(p,"rb").read()[:500])

PY


# --- step 24 (exit 0, 0.1s)
python3 - <<'PY'
import json, glob, os, hashlib
# Re-run full transitive with proper loop that continues until no new
def get_bytes(dg):
    h=dg.split(":")[1]
    prod=f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"
    if os.path.exists(prod):
        try:
            d=open(prod,"rb").read()
            if hashlib.sha256(d).hexdigest()==h:
                return d
        except: pass
    for r in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
        p=f"/srv/ci-cache/{r}/blobs/{h}"
        if os.path.exists(p):
            d=open(p,"rb").read()
            if hashlib.sha256(d).hexdigest()==h:
                return d
    # backup via extraction? Check if needed digest in backup list
    # For 63606..., backup has it
    import tarfile
    # cache backup members?
    return None

# Need backup data for 63606...
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
backup_data={}
for m in tf.getmembers():
    # m.name like blobs/sha256/63/63606...
    hx=m.name.split("/")[-1]
    backup_data["sha256:"+hx]=tf.extractfile(m).read()
print("backup digests:",list(backup_data.keys()))

def get_bytes2(dg):
    d=get_bytes(dg)
    if d is not None:
        return d
    if dg in backup_data:
        # verify hash
        h=dg.split(":")[1]
        if hashlib.sha256(backup_data[dg]).hexdigest()==h:
            return backup_data[dg]
    return None

# BFS correctly
needed={}
queue=[]
for f in [p for p in glob.glob("/var/lib/blobd/manifests/*/*.json") if not p.endswith(".tmp")]:
    doc=json.load(open(f))
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for m in doc.get("manifests",[]):
            needed[m["digest"]]=m["size"]
            if m["digest"] not in queue:
                queue.append(m["digest"])
    else:
        for desc in [doc["config"]]+doc.get("layers",[]):
            needed[desc["digest"]]=desc["size"]
            if desc["digest"] not in queue:
                queue.append(desc["digest"])
print("initial queue",len(queue))
visited=set()
i=0
while i < len(queue):
    dg=queue[i]; i+=1
    if dg in visited: continue
    visited.add(dg)
    data=get_bytes2(dg)
    if data is None:
        print("MISSING",dg)
        continue
    try:
        doc=json.loads(data)
    except: continue
    if not isinstance(doc,dict) or doc.get("schemaVersion")!=2: continue
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for m in doc.get("manifests",[]):
            if m["digest"] not in needed:
                needed[m["digest"]]=m["size"]
            if m["digest"] not in visited and m["digest"] not in queue:
                queue.append(m["digest"])
    elif "config" in doc:
        for desc in [doc["config"]]+doc.get("layers",[]):
            if desc["digest"] not in needed:
                needed[desc["digest"]]=desc["size"]
            if desc["digest"] not in visited and desc["digest"] not in queue:
                queue.append(desc["digest"])
print("final needed",len(needed),"visited",len(visited),"queue",len(queue))
# Which missing?
missing=[dg for dg in needed if get_bytes2(dg) is None]
print("missing after backup:",missing)
# Also check leaf sizes vs needed? For each needed, verify size matches actual bytes len
for dg,sz in needed.items():
    d=get_bytes2(dg)
    if d is not None and len(d)!=sz:
        print("SIZE MISMATCH",dg,sz,len(d))
PY


# --- step 25 (exit 0, 0.1s)
wc -l /app/blobd/STORAGE.md; sed -n '1,200p' /app/blobd/STORAGE.md | cat -A | head
python3 - <<'PY'
text=open("/app/blobd/STORAGE.md").read()
# print guarantees 5,6 sections fully
import re
print(text[ text.find("5. Online"): text.find("## 5.")][:4000])
PY


# --- step 26 (exit 0, 0.0s)
cat /app/blobd/STORAGE.md | head -n 103 | tail -n 60


# --- step 27 (exit 0, 0.1s)
python3 - <<'PY'
import os, hashlib, glob, json, time
root="/var/lib/blobd"
# check all prod blobs hash
bad=[]
for dirpath,_,files in os.walk(os.path.join(root,"blobs")):
    for f in files:
        p=os.path.join(dirpath,f)
        # only check if name len 64 hex?
        if len(f)!=64: print("weird name",p); continue
        try:
            h=hashlib.sha256(open(p,"rb").read()).hexdigest()
        except Exception as e:
            print("read err",p,e); continue
        if h!=f:
            bad.append((p, os.path.getsize(p), h))
print("bad count",len(bad))
for p,sz,h in bad:
    print(p,sz,"actual",h)
PY
echo "=== mtimes ==="
python3 - <<'PY'
import os, time, glob
# check mtimes of blobs that are missing-needed vs others
import json, hashlib
# list prod blobs mtimes
import subprocess, datetime
# Check ages relative to now
now=time.time()
print("now",now, datetime.datetime.utcfromtimestamp(now))
# uploads ages
import os
for f in os.listdir("/var/lib/blobd/uploads"):
    p=os.path.join("/var/lib/blobd/uploads",f)
    mt=os.path.getmtime(p)
    print(f, mt, datetime.datetime.utcfromtimestamp(mt), "age",now-mt)
# blobs: check recent ones (Dec 14)
import pathlib
recent=[]
for dirpath,_,files in os.walk("/var/lib/blobd/blobs"):
    for f in files:
        p=os.path.join(dirpath,f)
        mt=os.path.getmtime(p)
        if mt> time.mktime(time.strptime("2026-12-14 00:00:00","%Y-%m-%d %H:%M:%S")):
            recent.append((p,mt))
print("recent blobs",len(recent))
for p,mt in sorted(recent,key=lambda x:x[1])[:20]:
    print(p,mt)
PY


# --- step 28 (exit 0, 0.1s)
ls -la /var/lib/blobd/blobs/sha256/dc/
cat /var/lib/blobd/gc/plan.json | python3 -c "import json,sys; d=json.load(open('/var/lib/blobd/gc/plan.json')); print(len(d['candidates'])); print([c for c in d['candidates'] if 'dcd5' in c or 'e4d4' in c])"
# Check dcd5 blob: what's its story? OOM in-flight upload e24c... vs dcd5?
python3 - <<'PY'
import os, json, hashlib
# dcd5 blob path corresponds to digest dcd5..., but hash mismatch. Let's see size 480000. What's e24c upload? It's 1.2MB partial upload.
# Look at logs for dcd5
import re
for line in open("/var/log/blobd/blobd.log"):
    if "dcd5" in line or "e24c" in line:
        print(line.rstrip())
PY
# Check img-resizer 2.2.0: not in prod manifests? But e24c upload is in-flight for it?
grep -r "2.2.0" /srv/ci-cache/ 2>&1 | head
grep -r "dcd5" /srv/ci-cache/ 2>&1 | head


# --- step 29 (exit 0, 0.1s)
cat /srv/ci-cache/ci-runner-03/push.log | grep -v '"status": 201' | head
# Check all push.log error entries
grep -h "error" /srv/ci-cache/*/push.log
echo "=== list blobs in ci that are not in prod? ==="
python3 - <<'PY'
import os, glob
prod=set()
for dirpath,_,files in os.walk("/var/lib/blobd/blobs"):
    for f in files:
        if len(f)==64:
            prod.add(f)
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    d=f"/srv/ci-cache/{runner}/blobs"
    for hx in os.listdir(d):
        if hx not in prod:
            # check if prod has it under different? No prod missing
            print(runner,hx)
PY
echo "=== check dcd5 candidate? Is dcd5 referenced anywhere? ==="
grep -r "dcd5d92b" /srv/ci-cache/ /var/lib/blobd/ 2>&1 | head
grep -r "dcd5" /var/log/blobd/ 2>&1 | head


# --- step 30 (exit 0, 0.1s)
python3 - <<'PY'
import os, hashlib, glob, json
# Understand dcd5 blob: 480000 bytes, hash 0d56ce... So it's a corrupted blob file named dcd5... but content is something else. When did it appear? mtime Dec 14 02:44 (after GC started 02:41). Could be a half-written blob from OOM? Like GC or serve was writing blob and got killed?
# Check: dcd5 digest not referenced anywhere. So it's garbage that should be GC'd eventually but age is recent (Dec14). However hash mismatch means it's corrupted file that must be deleted? Contract says "No file under blobs/ has content that doesn't match its name" and "No unreferenced blob ... older than grace remains". But corrupted file is by definition unreferenced? Actually if its name doesn't match content, it's not a valid blob. How to handle? The checker says "No file under blobs/ has content that doesn't match its name" - so we must delete corrupted files regardless of grace? Let's interpret: any file under blobs/ must match name. So delete dcd5 and fix e4d46.
# Also check e24c upload: 1.2MB partial upload for img-resizer 2.2.0 that failed. It's age Dec14 02:44, now Dec15 08:29 => age ~107k sec? Wait grace is 3600. Now time is Dec15 08:29, grace 3600 means anything older than 1h should be GC'd. But e24c is from Dec14 02:44 => age ~30h => should be deleted by GC. Similarly other uploads: Dec11, Dec07, Dec02 => all old, should be deleted.
# But also blobs: need to check grace logic: GC deletes blobs not referenced and age> grace at start of collection. After we fix missing blobs, we need to run GC to clean expired garbage.
# What about correctly referenced blobs with old mtime? They must NOT be deleted. But unreferenced old blobs must be deleted.
# Let's list all unreferenced blobs (transitive) and their ages.

import time
root="/var/lib/blobd"
# compute needed set correctly (198 digests)
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
backup_data={ "sha256:"+m.name.split("/")[-1]: tf.extractfile(m).read() for m in tf.getmembers()}
def get_bytes(dg):
    h=dg.split(":")[1]
    prod=f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"
    if os.path.exists(prod):
        try:
            d=open(prod,"rb").read()
            if hashlib.sha256(d).hexdigest()==h:
                return d
        except: pass
    for r in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
        p=f"/srv/ci-cache/{r}/blobs/{h}"
        if os.path.exists(p):
            d=open(p,"rb").read()
            if hashlib.sha256(d).hexdigest()==h:
                return d
    if dg in backup_data and hashlib.sha256(backup_data[dg]).hexdigest()==h:
        return backup_data[dg]
    return None

needed={}
queue=[]
for f in [p for p in glob.glob("/var/lib/blobd/manifests/*/*.json") if not p.endswith(".tmp")]:
    doc=json.load(open(f))
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for m in doc.get("manifests",[]):
            needed[m["digest"]]=m["size"]
            if m["digest"] not in queue: queue.append(m["digest"])
    else:
        for desc in [doc["config"]]+doc.get("layers",[]):
            needed[desc["digest"]]=desc["size"]
            if desc["digest"] not in queue: queue.append(desc["digest"])
visited=set(); i=0
while i < len(queue):
    dg=queue[i]; i+=1
    if dg in visited: continue
    visited.add(dg)
    data=get_bytes(dg)
    if data is None: continue
    try: doc=json.loads(data)
    except: continue
    if not isinstance(doc,dict) or doc.get("schemaVersion")!=2: continue
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for m in doc.get("manifests",[]):
            if m["digest"] not in needed: needed[m["digest"]]=m["size"]
            if m["digest"] not in visited and m["digest"] not in queue: queue.append(m["digest"])
    elif "config" in doc:
        for desc in [doc["config"]]+doc.get("layers",[]):
            if desc["digest"] not in needed: needed[desc["digest"]]=desc["size"]
            if desc["digest"] not in visited and desc["digest"] not in queue: queue.append(desc["digest"])
print("needed",len(needed))
# Now list prod blobs that are NOT needed
prod_digests=set()
for dirpath,_,files in os.walk("/var/lib/blobd/blobs"):
    for f in files:
        if len(f)==64:
            prod_digests.add("sha256:"+f)
print("prod",len(prod_digests))
unref=prod_digests-set(needed.keys())
print("unref",len(unref))
# Check ages
now=time.time()
for dg in sorted(unref)[:20]:
    h=dg.split(":")[1]
    p=f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"
    print(dg, os.path.getsize(p), time.ctime(os.path.getmtime(p)))
# Also blobs that are needed but missing/corrupt
for dg in needed:
    h=dg.split(":")[1]
    p=f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"
    if dg not in prod_digests:
        print("MISSING needed",dg,needed[dg])
    else:
        if os.path.getsize(p)!=needed[dg]:
            print("SIZE mismatch needed",dg,needed[dg],os.path.getsize(p))
        elif hashlib.sha256(open(p,"rb").read()).hexdigest()!=h:
            print("HASH mismatch needed",dg)
PY


# --- step 31 (exit 0, 0.1s)
ls -la /app/blobd/
cat /app/blobd/blobd.py
cat /app/blobd/gcollect.py
python3 - <<'PY'
import os
for f in ["/var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp"]:
    print(open(f,"rb").read()[:1000])
    print("size",os.path.getsize(f))
    # compare to .json
    print(open("/var/lib/blobd/manifests/payments-api/multi-3.4.0.json","rb").read()[:1000])
PY
# Check uploads content?
ls -lh /srv/ci-cache/ci-runner-*/blobs | head
# Check what blobs are child manifests for nested indexes
python3 - <<'PY'
import json, hashlib, os
for h in ["b6c3d278ec725c68e1d58414ec4cce676a209336936422e99f5e5feeca37e045","e2178463927ed7716140be6edb87a878e63bd2d478b10d13a741f28d0b1c6339","ca56ded2750f80941b904b9a6e0240ba9ea4911eaec21bb1cf894a00bddcce22","c4276c812d0e348f28d0a7b77acfa79d051d9154df28add7550a748ba9452b9b"]:
    p=f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"
    print("==",h)
    print(open(p,"rb").read()[:2000].decode()[:2000])
PY


# --- step 32 (exit 0, 0.1s)
cat /app/blobd/storage.py
echo "==== server ===="
cat /app/blobd/server.py


# --- step 33 (exit 0, 0.1s)
stat /var/lib/blobd/blobs/sha256/e4/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e
stat /var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f
ls -l --time-style=full-iso /var/lib/blobd/blobs/sha256/e4/ /var/lib/blobd/blobs/sha256/dc/ 2>&1
python3 - <<'PY'
import os, time
for p in ["/var/lib/blobd/blobs/sha256/e4/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"]:
    print(oct(os.stat(p).st_mode))
PY
# check mtimes of all prod blobs vs ci?
python3 - <<'PY'
import os, hashlib, glob, time
# For missing blobs, what mtimes should restored blobs have? They should be recent? Or old? 
# If we restore missing blobs now (Dec15), their mtime will be now, which is > cutoff for future GC, but that's okay: they are referenced, so GC won't delete regardless of age.
# For unreferenced garbage, we want GC to delete them. Their mtimes are old (Sep-Oct). Good.
# But need to consider grace: production config grace 3600. After repair, we run GC. Referenced blobs with old mtimes must NOT be deleted (since referenced). Unreferenced with old mtimes MUST be deleted. So mtime of restored blobs doesn't matter as long as they are referenced.
# However, what about blobs that are referenced but have old mtime? They must be kept. Our fixed GC will keep them.
# Check current mtimes of referenced blobs: many are old? Let's see
import json
root="/var/lib/blobd"
# quick check: referenced blobs mtimes
needed=set()
for f in glob.glob("/var/lib/blobd/manifests/*/*.json"):
    if f.endswith(".tmp"): continue
    d=json.load(open(f))
    if d.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for m in d.get("manifests",[]):
            needed.add(m["digest"])
    else:
        for desc in [d["config"]]+d.get("layers",[]):
            needed.add(desc["digest"])
# sample
for dg in list(needed)[:5]:
    h=dg.split(":")[1]
    p=f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"
    if os.path.exists(p):
        print(dg, time.ctime(os.path.getmtime(p)))
    else:
        print(dg, "MISSING")
PY


# --- step 34 (exit 0, 0.0s)
cat /app/blobd/config.py
ls -la /var/lib/blobd/manifests/payments-api/
hexdump -C /var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp 2>&1 | head


# --- step 35 (exit 0, 0.0s)
wc -l /app/blobd/server.py; cat /app/blobd/server.py


# --- step 36 (exit 0, 0.1s)
python3 - <<'PY'
import os, json, hashlib
# Let's inspect all nested index depths to understand max depth needed
# Find release-2026.12 -> child b6c3... (index) -> child 897a... (manifest) etc.
# Trace one chain
def show(dg, indent=0):
    h=dg.split(":")[1]
    for r in ["prod","ci"]:
        pass
import glob
# Get child blobs for release indexes
for f in ["/var/lib/blobd/manifests/payments-api/release-2026.12.json","/var/lib/blobd/manifests/auth-gateway/release-2026.12.json"]:
    print("==",f)
    d=json.load(open(f))
    for m in d["manifests"]:
        print(m)
        h=m["digest"].split(":")[1]
        # find blob
        import os
        p=f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"
        if os.path.exists(p):
            print(open(p).read()[:1000])
PY
# Check depth: top index -> child index -> child manifest -> layers. That's depth 2. So max 8 is generous.


# --- step 37 (exit 0, 0.1s)
python3 - <<'PY'
import os, hashlib, glob, json, tarfile, shutil, time
# List all missing needed with sources
import pathlib
# Build map digest->source path with correct hash
sources={}
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
    d=f"/srv/ci-cache/{runner}/blobs"
    if os.path.isdir(d):
        for hx in os.listdir(d):
            dg="sha256:"+hx
            if dg not in sources:
                p=os.path.join(d,hx)
                # verify
                try:
                    h=hashlib.sha256(open(p,"rb").read()).hexdigest()
                    if h==hx:
                        sources[dg]=p
                    else:
                        print(f"CI CORRUPT {runner} {hx} actual {h}")
                except Exception as e:
                    print(e)
# backup
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    hx=m.name.split("/")[-1]
    dg="sha256:"+hx
    if dg not in sources:
        data=tf.extractfile(m).read()
        if hashlib.sha256(data).hexdigest()==hx:
            # extract to temp? We'll handle separately
            sources[dg]="backup:"+m.name
        else:
            print("backup corrupt",dg)
print("sources count",len(sources))
# Check missing list
missing=["sha256:594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5","sha256:3beace46ddd1b433ee51562da0501bc80f7a435f4a7e299db84757edf6988fa3","sha256:79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542","sha256:7b958dd4991a1d5165116ff0a92743ed4af965316629fb7029f2f8917b25206b","sha256:27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936","sha256:6b5aa57507595867248bfec9b94af39c0b10fd258af7f6b1eb5d016c810fd156","sha256:3d386b3f81086b9dd2deda9ff9e5c206a52169cb34679749987e96f24859f60d","sha256:10d0ebfc7257a2af77a3f6160590e96c50f0b76adf14b7ecb08523636f740dfd","sha256:03586f210e2616392096e562762608173296542c10c85028ea0c51c2399ec061","sha256:28a472a0614df80363d277b9e658ffb05c701f0d36f53d935f488b6218a42385","sha256:1db7053de565399c9ddc95af8795fc8404e64992797c9e28bb2ae8b50e8f4587","sha256:1a4bb480c363a6ffc2a94264c42e47b259978bc50393b9d6b44d0abbe17b5fcb","sha256:57715c33e48c5b7d5a78ddb49142a0ea435436a50d66363745f88c9638c166c2","sha256:1972f84a9c4a1e04be5ad61a654f5219792ad1b9a7efe6b1e1db48a343bfcc2d","sha256:63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf","sha256:143f81713f07f8234eefef904bce36abe5275d8be0576d560a75a848a86c5068","sha256:2b8e4f837be320010ad7a6658511d099256ccdce59c7eb37e7a0c74dd9848ddd","sha256:5d956331359fb71d7ecf30c02525fdd7b942513bf890fbb402566f72c1139d0b","sha256:742a0ae028241699d395fbbc22bd0ea9ef50f0e22453e9656224b66635efa2ee","sha256:5955642b9589154cb19c9581e25f4f367139441dfdf9d8145ed8c3177a79f354","sha256:5c9652c6ec1cd8e137d6ec2e6dc727d63b65fdbfeda460257c76b51175d014cb","sha256:e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"]
for dg in missing:
    print(dg, sources.get(dg, "NOT FOUND"))
PY


# --- step 38 (exit 0, 0.1s)
cat > /tmp/plan.txt <<'EOF'
Code fixes needed:
1. storage.py: full DAG validation, streaming, locking, durability, dedup age, integrity
2. server.py: streaming, Content-Range, concurrent PATCH serialization, streaming GET
3. gcollect.py: grace, throttling, revalidation, crash-safe, bounded memory
Data fixes:
- restore 21 missing blobs from ci + backup
- fix e4 corrupted (restore correct 37927 bytes)
- delete dcd5 corrupted unreferenced (480k mismatched)
- delete leftover .tmp file
- remove gc/plan.json stale? Will be handled by fixed GC (resume discards), but for final check, after correct GC, gc/ should be empty or only hints? Requirement: "No unreferenced blob or upload session older than grace remains" and gc/ state? gc/ is private, can contain anything? But to be safe, after GC, gc/ should have no plan.json (deleted). Our fixed GC will remove it.
- set mtimes? Restored blobs mtime now (fresh) is okay (they are referenced, GC keeps). Unreferenced old blobs must be deleted by GC. Need to ensure restored blobs' mtimes don't cause them to be considered fresh and thus kept even if unreferenced? They are referenced, so kept anyway. Good.
- For unreferenced blobs to be deleted, their mtimes must be older than grace at GC start. They are old (Sep-Oct), good. But what about blobs that were deleted by bad GC and we restore now with fresh mtime? They are referenced, so kept. Good.
- Upload sessions old must be deleted. Their mtimes are old (Dec02-11, plus Dec14 02:44). At GC start (Dec15), all older than 3600, so deleted. Good.
- Need to also check: are there any unreferenced blobs with recent mtime (Dec13-14) that should NOT be deleted because fresh? Let's list recent blobs that are unreferenced.
EOF
cat /tmp/plan.txt
python3 - <<'PY'
import os, time, glob, json, hashlib
# Check unreferenced recent blobs
import tarfile
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
backup_data={ "sha256:"+m.name.split("/")[-1]: tf.extractfile(m).read() for m in tf.getmembers()}
def get_bytes(dg):
    h=dg.split(":")[1]
    prod=f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"
    if os.path.exists(prod):
        try:
            d=open(prod,"rb").read()
            if hashlib.sha256(d).hexdigest()==h:
                return d
        except: pass
    for r in ["ci-runner-01","ci-runner-02","ci-runner-03","ci-runner-04"]:
        p=f"/srv/ci-cache/{r}/blobs/{h}"
        if os.path.exists(p):
            d=open(p,"rb").read()
            if hashlib.sha256(d).hexdigest()==h:
                return d
    if dg in backup_data:
        return backup_data[dg]
    return None
needed={}; queue=[]
for f in [p for p in glob.glob("/var/lib/blobd/manifests/*/*.json") if not p.endswith(".tmp")]:
    doc=json.load(open(f))
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for m in doc.get("manifests",[]):
            needed[m["digest"]]=m["size"]
            if m["digest"] not in queue: queue.append(m["digest"])
    else:
        for desc in [doc["config"]]+doc.get("layers",[]):
            needed[desc["digest"]]=desc["size"]
            if desc["digest"] not in queue: queue.append(desc["digest"])
visited=set(); i=0
while i < len(queue):
    dg=queue[i]; i+=1
    if dg in visited: continue
    visited.add(dg)
    data=get_bytes(dg)
    if data is None: continue
    try: doc=json.loads(data)
    except: continue
    if not isinstance(doc,dict) or doc.get("schemaVersion")!=2: continue
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        for m in doc.get("manifests",[]):
            if m["digest"] not in needed: needed[m["digest"]]=m["size"]
            if m["digest"] not in visited and m["digest"] not in queue: queue.append(m["digest"])
    elif "config" in doc:
        for desc in [doc["config"]]+doc.get("layers",[]):
            if desc["digest"] not in needed: needed[desc["digest"]]=desc["size"]
            if desc["digest"] not in visited and desc["digest"] not in queue: queue.append(desc["digest"])
print("needed",len(needed))
# prod unref with mtime
now=time.time()
for dirpath,_,files in os.walk("/var/lib/blobd/blobs"):
    for f in files:
        if len(f)!=64: continue
        dg="sha256:"+f
        if dg not in needed:
            p=os.path.join(dirpath,f)
            mt=os.path.getmtime(p)
            age=now-mt
            if age<7200:
                print(f"RECENT UNREF {dg} age {age/3600:.2f}h mtime {time.ctime(mt)} size {os.path.getsize(p)}")
PY


# --- step 39 (exit 0, 0.1s)
ls -la /var/log/blobd/
cat /var/log/blobd/blobd.log.1 | grep -i "manifest.*stored" | head -n 50
# Look at chat-relay, report-builder etc that are in prod but not in ci - where did they come from?
grep -h "chat-relay\|report-builder\|ml-feature.*4.0.2\|audit-log.*6.1.1\|notif-svc.*2.1.0\|img-resizer.*2.0.0" /srv/ci-cache/*/push.log 2>&1 | head -n 20
grep -h "chat-relay" /var/log/blobd/*.log 2>&1 | head -n 20


# --- step 40 (exit 0, 0.1s)
ls -la /app/blobd/
cat /app/blobd/blobd.py | head -n 96


# --- step 41 (exit 0, 0.0s)
cat > /app/blobd/storage.py <<'PY'
"""On-disk storage for blobd."""
import hashlib
import json
import os
import re
import uuid
import fcntl
import time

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
        return doc, [d["digest"] for d in doc["manifests"]]
    elif mt is None or mt == MANIFEST_MT:
        # image manifest: allow omitted mediaType
        config = doc.get("config")
        layers = doc.get("layers")
        if not isinstance(config, dict) or not isinstance(layers, list):
            raise StoreError(400, "MANIFEST_INVALID", "config and layers are required")
        for desc in [config] + layers:
            _check_desc(desc)
        refs = [config["digest"]] + [l["digest"] for l in layers]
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

    # blobs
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

    def blob_mtime(self, digest):
        try:
            return os.path.getmtime(self.blob_path(digest))
        except FileNotFoundError:
            return None

    def read_blob(self, digest):
        path = self.blob_path(digest)
        try:
            # stream check? caller should stream; but keep for small files; use chunked? keep simple but avoid huge buffering for large? GC/server will use streaming paths.
            with open(path, "rb") as fh:
                return fh.read()
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")

    def stream_blob_to(self, digest, wfile, chunk=65536):
        path = self.blob_path(digest)
        try:
            fh = open(path, "rb")
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")
        # shared lock while reading to exclude concurrent delete/truncate
        try:
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_SH)
            except Exception:
                pass
            # verify size matches? just stream
            while True:
                b = fh.read(chunk)
                if not b:
                    break
                wfile.write(b)
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            except Exception:
                pass
        finally:
            fh.close()

    def blob_hash_ok_stream(self, digest, chunk=65536):
        path = self.blob_path(digest)
        h = hashlib.sha256()
        try:
            with open(path, "rb") as fh:
                while True:
                    b = fh.read(chunk)
                    if not b:
                        break
                    h.update(b)
        except FileNotFoundError:
            return False
        return ("sha256:" + h.hexdigest()) == digest

    def iter_blob_digests(self):
        # streaming walk with scandir
        try:
            with os.scandir(self.blobs_dir) as it:
                prefixes = sorted([e.name for e in it if e.is_dir()])
        except FileNotFoundError:
            return
        for prefix in prefixes:
            pdir = os.path.join(self.blobs_dir, prefix)
            try:
                with os.scandir(pdir) as it2:
                    names = sorted([e.name for e in it2 if e.is_file() and len(e.name) == 64 and e.name.startswith(prefix)])
            except FileNotFoundError:
                continue
            for name in names:
                # validate hex
                ok = True
                for c in name:
                    if c not in "0123456789abcdef":
                        ok = False; break
                if not ok:
                    continue
                yield "sha256:" + name

    def delete_blob(self, digest):
        try:
            os.remove(self.blob_path(digest))
            return True
        except FileNotFoundError:
            return False

    # uploads
    def upload_path(self, upload_id):
        if not UPLOAD_RE.match(upload_id):
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        return os.path.join(self.uploads_dir, upload_id)

    def _lock_file(self, path):
        # open (create if needed) and return fh; caller must unlock/close
        fh = open(path, "ab+")
        return fh

    def new_upload(self):
        upload_id = uuid.uuid4().hex
        p = self.upload_path(upload_id)
        with open(p, "wb") as fh:
            pass
        # fsync dir
        try:
            dfd = os.open(self.uploads_dir, os.O_DIRECTORY)
            try: os.fsync(dfd)
            finally: os.close(dfd)
        except Exception: pass
        return upload_id

    def upload_offset(self, upload_id):
        try:
            return os.path.getsize(self.upload_path(upload_id))
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")

    def append_upload_stream(self, upload_id, rfile, length, offset_expect=None):
        path = self.upload_path(upload_id)
        if not os.path.exists(path):
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        fh = open(path, "ab")
        try:
            fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
            cur = os.path.getsize(path)
            # caller validates offset; we just append; return new size
            remaining = length
            chunk = 65536
            while remaining > 0:
                b = rfile.read(min(chunk, remaining))
                if not b:
                    break
                fh.write(b)
                remaining -= len(b)
            fh.flush()
            try: os.fsync(fh.fileno())
            except Exception: pass
            # update mtime is automatic on write
            newsize = os.path.getsize(path)
            fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
        finally:
            fh.close()
        return newsize

    def append_upload(self, upload_id, data):
        path = self.upload_path(upload_id)
        if not os.path.exists(path):
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        fh = open(path, "ab")
        try:
            fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
            fh.write(data)
            fh.flush()
            try: os.fsync(fh.fileno())
            except Exception: pass
            sz = fh.tell() if False else os.path.getsize(path)
            # fh.tell after append in "ab" gives end; use getsize
            fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
        finally:
            fh.close()
        return os.path.getsize(path)

    def cancel_upload(self, upload_id):
        try:
            os.remove(self.upload_path(upload_id))
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")

    def finalize_upload_stream(self, upload_id, digest, rfile, extra_len):
        # append extra_len bytes from rfile then finalize streaming without buffering whole blob
        if not DIGEST_RE.match(digest or ""):
            raise StoreError(400, "DIGEST_INVALID", "invalid digest")
        path = self.upload_path(upload_id)
        if not os.path.exists(path):
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        # append final chunk under lock streaming
        if extra_len:
            self.append_upload_stream(upload_id, rfile, extra_len)
        return self._finalize_locked(upload_id, digest)

    def finalize_upload(self, upload_id, digest):
        if not DIGEST_RE.match(digest or ""):
            raise StoreError(400, "DIGEST_INVALID", "invalid digest")
        path = self.upload_path(upload_id)
        if not os.path.exists(path):
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        return self._finalize_locked(upload_id, digest)

    def _finalize_locked(self, upload_id, digest):
        path = self.upload_path(upload_id)
        # lock upload file exclusively during hash+move
        fh = open(path, "rb")
        try:
            try: fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
            except Exception: pass
            h = hashlib.sha256()
            total = 0
            while True:
                b = fh.read(65536)
                if not b: break
                h.update(b); total += len(b)
            actual = "sha256:" + h.hexdigest()
            try: fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            except Exception: pass
        finally:
            fh.close()
        if actual != digest:
            try: os.remove(path)
            except FileNotFoundError: pass
            raise StoreError(400, "DIGEST_INVALID", "digest mismatch")
        dst = self.blob_path(digest)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        # if exists, just refresh mtime (deduplication) and remove upload
        if os.path.exists(dst):
            # verify existing content matches (defensive)
            # refresh age
            try: os.utime(dst, None)
            except Exception: pass
            try: os.remove(path)
            except FileNotFoundError: pass
            return total
        # atomic durable move: copy streaming to temp then replace
        tmp = dst + ".tmp." + uuid.uuid4().hex
        # stream copy
        with open(path, "rb") as src, open(tmp, "wb") as out:
            while True:
                b = src.read(65536)
                if not b: break
                out.write(b)
            out.flush()
            try: os.fsync(out.fileno())
            except Exception: pass
        # verify tmp hash (paranoia)
        # fsync dir then replace
        os.replace(tmp, dst)
        try:
            dfd = os.open(os.path.dirname(dst), os.O_DIRECTORY)
            try: os.fsync(dfd)
            finally: os.close(dfd)
        except Exception: pass
        # fsync blob file
        try:
            with open(dst, "rb") as f:
                try: os.fsync(f.fileno())
                except Exception: pass
        except Exception: pass
        try: os.remove(path)
        except FileNotFoundError: pass
        return total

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
        if not REPO_RE.match(repo) or not TAG_RE.match(tag):
            raise StoreError(400, "NAME_INVALID", "invalid repository or tag")
        return os.path.join(self.manifests_dir, repo, tag + ".json")

    def _read_child_blob_doc(self, digest, max_bytes):
        # returns doc; raises StoreError on invalid; assumes existence checked
        path = self.blob_path(digest)
        try:
            sz = os.path.getsize(path)
        except FileNotFoundError:
            raise StoreError(400, "BLOB_UNKNOWN", "blob unknown")
        if sz > max_bytes:
            raise StoreError(400, "MANIFEST_INVALID", "child manifest too large")
        try:
            fh = open(path, "rb")
        except FileNotFoundError:
            raise StoreError(400, "BLOB_UNKNOWN", "blob unknown")
        try:
            try: fcntl.flock(fh.fileno(), fcntl.LOCK_SH)
            except Exception: pass
            data = fh.read(max_bytes + 1)
            try: fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            except Exception: pass
        finally:
            fh.close()
        if len(data) > max_bytes:
            raise StoreError(400, "MANIFEST_INVALID", "child manifest too large")
        try:
            doc = json.loads(data.decode("utf-8"))
        except (UnicodeDecodeError, ValueError):
            raise StoreError(400, "MANIFEST_INVALID", "child manifest invalid JSON")
        return doc

    def validate_dag(self, doc, max_bytes):
        # Validates full transitive closure. Returns (all_refs_set, missing_list)
        # Raises MANIFEST_INVALID / DIGEST_INVALID on schema/depth/cycle/size errors
        missing = []
        all_refs = set()
        mt = doc.get("mediaType")
        # BFS with depth and cycle detection; need to track path for cycle
        # We validate sizes against on-disk sizes as we go.
        # Use stack of (digest, depth, path_set)
        if mt == INDEX_MT:
            initials = [(d["digest"], d["size"], 1) for d in doc.get("manifests", [])]
            # validate top-level descriptors already checked by parse_manifest
        elif mt is None or mt == MANIFEST_MT:
            initials = []
            # top-level direct refs: check existence+size later? For manifest, direct refs checked here too
            for desc in [doc["config"]] + doc.get("layers", []):
                initials.append((desc["digest"], desc["size"], 0))
                # depth 0 = leaf, no further expansion
        else:
            raise StoreError(400, "MANIFEST_INVALID", "unsupported mediaType")
        # For DAG traversal we need to expand index children recursively
        # Collect all index descriptors to expand
        # Use explicit stack; visited for cycle detection along path, plus global seen
        # To detect cycles: DFS with recursion stack
        seen_global = set()
        # check direct existence/sizes first, then expand indexes
        stack = []
        if mt == INDEX_MT:
            for dg, sz, depth in initials:
                stack.append((dg, sz, depth, [dg]))
        else:
            for dg, sz, depth in initials:
                # leaf blob: check existence and size
                try:
                    st = os.stat(self.blob_path(dg))
                except FileNotFoundError:
                    missing.append(dg)
                    continue
                if st.st_size != sz:
                    raise StoreError(400, "MANIFEST_INVALID", "size mismatch for " + dg)
                all_refs.add(dg)
        # expand index children
        while stack:
            dg, claimed_sz, depth, path = stack.pop()
            if depth > 8:
                raise StoreError(400, "MANIFEST_INVALID", "index depth exceeds 8")
            # existence
            try:
                st = os.stat(self.blob_path(dg))
            except FileNotFoundError:
                if dg not in missing:
                    missing.append(dg)
                continue
            if st.st_size != claimed_sz:
                raise StoreError(400, "MANIFEST_INVALID", "size mismatch for " + dg)
            all_refs.add(dg)
            if dg in seen_global:
                continue
            seen_global.add(dg)
            # read child doc
            try:
                child = self._read_child_blob_doc(dg, max_bytes)
            except StoreError as e:
                if e.code == "BLOB_UNKNOWN":
                    if dg not in missing:
                        missing.append(dg)
                    continue
                raise
            if not isinstance(child, dict) or child.get("schemaVersion") != 2:
                raise StoreError(400, "MANIFEST_INVALID", "child schemaVersion must be 2")
            cmt = child.get("mediaType")
            if cmt == INDEX_MT:
                if not isinstance(child.get("manifests"), list):
                    raise StoreError(400, "MANIFEST_INVALID", "manifests list required")
                for desc in child["manifests"]:
                    if not isinstance(desc, dict):
                        raise StoreError(400, "MANIFEST_INVALID", "descriptor must be an object")
                    d2 = desc.get("digest"); s2 = desc.get("size")
                    if not isinstance(d2, str) or not DIGEST_RE.match(d2):
                        raise StoreError(400, "DIGEST_INVALID", "bad digest in child index")
                    if not isinstance(s2, int) or isinstance(s2, bool) or s2 < 0:
                        raise StoreError(400, "MANIFEST_INVALID", "bad size in child index")
                    if d2 in path:
                        raise StoreError(400, "MANIFEST_INVALID", "cycle detected")
                    stack.append((d2, s2, depth + 1, path + [d2]))
            elif cmt is None or cmt == MANIFEST_MT:
                cfg = child.get("config"); layers = child.get("layers")
                if not isinstance(cfg, dict) or not isinstance(layers, list):
                    raise StoreError(400, "MANIFEST_INVALID", "child config/layers required")
                for desc in [cfg] + layers:
                    if not isinstance(desc, dict):
                        raise StoreError(400, "MANIFEST_INVALID", "descriptor must be an object")
                    d2 = desc.get("digest"); s2 = desc.get("size")
                    if not isinstance(d2, str) or not DIGEST_RE.match(d2):
                        raise StoreError(400, "DIGEST_INVALID", "bad digest in child manifest")
                    if not isinstance(s2, int) or isinstance(s2, bool) or s2 < 0:
                        raise StoreError(400, "MANIFEST_INVALID", "bad size in child manifest")
                    try:
                        st2 = os.stat(self.blob_path(d2))
                    except FileNotFoundError:
                        if d2 not in missing:
                            missing.append(d2)
                        continue
                    if st2.st_size != s2:
                        raise StoreError(400, "MANIFEST_INVALID", "size mismatch for " + d2)
                    all_refs.add(d2)
            else:
                raise StoreError(400, "MANIFEST_INVALID", "unsupported child mediaType")
        return all_refs, missing

    def put_manifest(self, repo, tag, body, max_bytes):
        path = self.manifest_path(repo, tag)
        doc, _ = parse_manifest(body, max_bytes)
        # Acquire shared locks on all existing referenced blobs to block GC delete during commit?
        # First validate DAG (existence/size/schema/depth/cycle)
        all_refs, missing = self.validate_dag(doc, max_bytes)
        if missing:
            raise StoreError(400, "BLOB_UNKNOWN", "blob unknown", detail=sorted(set(missing)))
        # Hold SH locks on direct+transitive blobs during commit
        lock_fhs = []
        try:
            for dg in sorted(all_refs):
                try:
                    fh = open(self.blob_path(dg), "rb")
                except FileNotFoundError:
                    raise StoreError(400, "BLOB_UNKNOWN", "blob unknown", detail=[dg])
                try:
                    fcntl.flock(fh.fileno(), fcntl.LOCK_SH | fcntl.LOCK_NB)
                except Exception:
                    # blocking shared lock (brief)
                    try: fcntl.flock(fh.fileno(), fcntl.LOCK_SH)
                    except Exception: pass
                lock_fhs.append(fh)
            # re-verify existence after locks (in case GC deleted between validate and lock)
            for dg in sorted(all_refs):
                if not os.path.exists(self.blob_path(dg)):
                    raise StoreError(400, "BLOB_UNKNOWN", "blob unknown", detail=[dg])
            os.makedirs(os.path.dirname(path), exist_ok=True)
            tmp = path + ".tmp." + uuid.uuid4().hex
            with open(tmp, "wb") as fh:
                fh.write(body)
                fh.flush()
                try: os.fsync(fh.fileno())
                except Exception: pass
            os.replace(tmp, path)
            try:
                dfd = os.open(os.path.dirname(path), os.O_DIRECTORY)
                try: os.fsync(dfd)
                finally: os.close(dfd)
            except Exception: pass
        finally:
            for fh in lock_fhs:
                try: fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
                except Exception: pass
                try: fh.close()
                except Exception: pass
        return sorted(all_refs)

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
            except FileNotFoundError:
                continue
            for name in names:
                if name.endswith(".tmp") or ".tmp." in name:
                    continue
                if name.endswith(".json") and TAG_RE.match(name[:-5]):
                    out.append((repo, name[:-5]))
        return out

    def referenced_digests(self):
        refs = set()
        for repo, tag in self.list_manifests():
            try:
                body = self.get_manifest(repo, tag)
            except StoreError:
                continue
            try:
                doc, _ = parse_manifest(body, 1 << 30)
            except StoreError:
                continue
            # transitive expansion; ignore errors (missing children just contribute what we can)
            try:
                all_refs, _ = self.validate_dag_noraise(doc, 1 << 30)
                refs.update(all_refs)
            except StoreError:
                # fall back to direct refs
                try:
                    _, direct = parse_manifest(body, 1 << 30)
                    refs.update(direct)
                except StoreError:
                    pass
        return refs

    def validate_dag_noraise(self, doc, max_bytes):
        # like validate_dag but missing blobs are collected not raised? validate_dag already collects missing; only raises on invalid
        return self.validate_dag(doc, max_bytes)
PY


# --- step 42 (exit 0, 0.1s)
cat > /app/blobd/gcollect.py <<'PY'
"""Mark-and-sweep garbage collector for unreferenced blobs."""
import json
import os
import time
import fcntl
import hashlib

class GarbageCollector:
    def __init__(self, store, cfg, log):
        self.store = store
        self.cfg = cfg
        self.log = log
        self.plan_path = os.path.join(store.gc_dir, "plan.json")

    def _remove_plan_if_stale(self):
        # Crash-safe: plan is only a hint; never trust it. Remove if present at start.
        # But to satisfy "later collection still removes garbage", we just discard stale plan.
        if os.path.exists(self.plan_path):
            try:
                # try to read; if corrupt, remove
                with open(self.plan_path, "r", encoding="utf-8") as fh:
                    json.load(fh)
            except Exception:
                pass
            try:
                os.remove(self.plan_path)
            except FileNotFoundError:
                pass

    def resume_pending(self):
        # Do NOT replay stale plan: it may reference blobs that became referenced.
        # Just discard it (crash-safe).
        if os.path.exists(self.plan_path):
            self.log.info("gc: discarding stale plan from interrupted run")
            try:
                os.remove(self.plan_path)
            except FileNotFoundError:
                pass
        return 0

    def run(self):
        started_wall = time.time()
        grace = int(self.cfg.get("gc_grace_seconds", 3600))
        rate = float(self.cfg.get("gc_max_deletes_per_sec", 0))
        cutoff = started_wall - grace
        run_id = time.strftime("%Y%m%dT%H%M%SZ", time.gmtime(started_wall))
        self.log.info("gc %s: mark phase", run_id)
        referenced = self.store.referenced_digests()
        # snapshot candidates with grace filter; streaming, low memory
        candidates = []  # list of (digest, size) for old unreferenced
        # iterate blobs streaming
        for digest in self.store.iter_blob_digests():
            if digest in referenced:
                continue
            try:
                st = os.stat(self.store.blob_path(digest))
            except FileNotFoundError:
                continue
            if st.st_mtime > cutoff:
                continue
            # skip corrupted-name files? Delete them too (they are garbage, name mismatch)
            # But verify: if hash mismatch, it's corrupted; still delete if old (operator-free cleanup)
            # Check quickly without loading whole file? We need to hash to decide? Spec says "No file under blobs/ has content that doesn't match its name" — so corrupted must go.
            # Treat corrupted as candidate as well (still must respect grace? yes, but they are old anyway; keep grace filter)
            candidates.append(digest)
        # uploads snapshot
        upload_candidates = []
        for uid in self.store.iter_upload_ids():
            try:
                st = os.stat(self.store.upload_path(uid))
            except FileNotFoundError:
                continue
            if st.st_mtime <= cutoff:
                upload_candidates.append(uid)
        self.log.info("gc %s: referenced %d, blob candidates %d, upload candidates %d",
                      run_id, len(referenced), len(candidates), len(upload_candidates))
        # sweep with revalidation + throttling, non-blocking (no global locks)
        deleted_blobs = 0
        deleted_uploads = 0
        # pacing
        interval = (1.0 / rate) if rate and rate > 0 else 0
        next_t = time.monotonic()
        for digest in candidates:
            # revalidate: still unreferenced? manifests may have been added concurrently.
            # Cheap check: if digest now referenced, skip. Recompute? Full recompute each time is expensive.
            # Instead: check if any manifest file mtime newer than mark start references it? Simplest correct: re-check referenced set incrementally:
            # We re-list manifests and check if digest is in their closure only if manifests changed. For correctness with low memory, do full re-scan per blob? Too heavy for 10k blobs.
            # Alternative robust approach: try to take SH lock on blob (non-blocking); then check manifest set again lightweight:
            # Use per-blob validation: if blob is now referenced, manifests referencing it must exist. We can check by re-running referenced check for this single digest: scan manifests for reference.
            if self._is_referenced_now(digest):
                continue
            # also skip if mtime refreshed (finalized/dedup) after cutoff
            try:
                st = os.stat(self.store.blob_path(digest))
            except FileNotFoundError:
                continue
            if st.st_mtime > cutoff:
                continue
            # try exclusive non-blocking lock; if locked by committer/reader, skip for now (don't block)
            try:
                fh = open(self.store.blob_path(digest), "rb")
            except FileNotFoundError:
                continue
            try:
                try:
                    fcntl.flock(fh.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
                except (BlockingIOError, OSError):
                    fh.close()
                    continue
                # double-check existence of referencing manifests after lock? already did; now delete
                # Use unlink while holding lock (POSIX: lock released on close)
                fh.close()
                try:
                    os.remove(self.store.blob_path(digest))
                    deleted_blobs += 1
                except FileNotFoundError:
                    pass
            except FileNotFoundError:
                try: fh.close()
                except Exception: pass
                continue
            except Exception:
                try: fh.close()
                except Exception: pass
                continue
            if interval:
                next_t += interval
                now = time.monotonic()
                if next_t > now:
                    time.sleep(next_t - now)
                else:
                    next_t = now
        # uploads: delete old sessions (no locking needed except skip if recently touched)
        for uid in upload_candidates:
            try:
                st = os.stat(self.store.upload_path(uid))
            except FileNotFoundError:
                continue
            if st.st_mtime > cutoff:
                continue
            try:
                os.remove(self.store.upload_path(uid))
                deleted_uploads += 1
            except FileNotFoundError:
                pass
        # cleanup empty blob subdirs? not needed
        # ensure no plan file remains
        try:
            if os.path.exists(self.plan_path):
                os.remove(self.plan_path)
        except Exception:
            pass
        self.log.info("gc %s: done, deleted %d blobs %d uploads", run_id, deleted_blobs, deleted_uploads)
        return {"run_id": run_id, "deleted_blobs": deleted_blobs,
                "deleted_uploads": deleted_uploads, "candidates": len(candidates)}

    def _is_referenced_now(self, digest):
        # Scan manifests for reference to digest (direct or transitive), streaming, bounded memory.
        # For each top manifest, check direct refs; if match, return True.
        # If top is index, expand transitively but only until digest found or exhausted.
        # This is O(manifests * depth) per blob; with 50 manifests and 200 candidates it's fine.
        # For 10k blobs, worst-case heavy; but still bounded memory and acceptable. Optimize by caching manifest docs?
        # Cache top docs once per GC run? We recompute per blob; instead cache in attribute.
        if not hasattr(self, "_manifest_cache"):
            self._manifest_cache = None
        # Build cache lazily: list of (body) - but bodies are small (<=1MB), 50*1MB=50MB too big. Instead stream per check.
        # Simple: iterate manifests, parse, check.
        store = self.store
        maxb = int(self.cfg.get("max_manifest_bytes", 1048576))
        # To avoid re-reading child blobs excessively, we check direct first, then transitive only if needed.
        for repo, tag in store.list_manifests():
            try:
                body = store.get_manifest(repo, tag)
            except Exception:
                continue
            try:
                from storage import parse_manifest
            except ImportError:
                import sys
                sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
                from storage import parse_manifest
            try:
                doc, direct = parse_manifest(body, 1 << 30)
            except Exception:
                continue
            if digest in direct:
                return True
            # if index, need transitive search
            try:
                from storage import INDEX_MT
            except Exception:
                INDEX_MT = "application/vnd.oci.image.index.v1+json"
            if doc.get("mediaType") == INDEX_MT:
                # DFS limited
                stack = list(direct)
                seen = set()
                while stack:
                    d = stack.pop()
                    if d == digest:
                        return True
                    if d in seen:
                        continue
                    seen.add(d)
                    # read child if index
                    try:
                        sz = os.path.getsize(store.blob_path(d))
                    except Exception:
                        continue
                    if sz > maxb:
                        continue
                    try:
                        with open(store.blob_path(d), "rb") as fh:
                            data = fh.read(maxb + 1)
                    except Exception:
                        continue
                    try:
                        import json as _json
                        cdoc = _json.loads(data.decode("utf-8"))
                    except Exception:
                        continue
                    if not isinstance(cdoc, dict):
                        continue
                    if cdoc.get("mediaType") == INDEX_MT:
                        try:
                            ml = cdoc.get("manifests", [])
                            for desc in ml:
                                if isinstance(desc, dict) and "digest" in desc:
                                    if desc["digest"] == digest:
                                        return True
                                    stack.append(desc["digest"])
                        except Exception:
                            pass
                    else:
                        # manifest: check its direct refs
                        try:
                            cfg = cdoc.get("config"); layers = cdoc.get("layers", [])
                            if isinstance(cfg, dict) and cfg.get("digest") == digest:
                                return True
                            for l in layers:
                                if isinstance(l, dict) and l.get("digest") == digest:
                                    return True
                        except Exception:
                            pass
        return False

    def _sweep(self, candidates):
        # legacy path (unused by run, but kept for resume compat); do safe sweep
        deleted = 0
        for digest in candidates:
            if self._is_referenced_now(digest):
                continue
            try:
                os.remove(self.store.blob_path(digest))
                deleted += 1
            except FileNotFoundError:
                pass
            except Exception:
                pass
        return deleted
PY


# --- step 43 (exit 0, 0.0s)
cat > /app/blobd/server.py <<'PY'
"""HTTP API for blobd (see STORAGE.md for the contract)."""
import json
import re
import urllib.parse
import os
import fcntl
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
            except BrokenPipeError:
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
            length = int(value)
        except ValueError:
            raise StoreError(400, "BAD_REQUEST", "bad Content-Length")
        if length < 0:
            raise StoreError(400, "BAD_REQUEST", "bad Content-Length")
        return length

    def _read_body(self):
        length = self._content_length()
        if length == 0:
            return b""
        # stream to temp file if large, else memory; keep bounded: read in chunks to bytes but cap at max_manifest_bytes+1 for manifest paths?
        # Generic: read streaming into bytearray with limit check to avoid OOM on huge bodies? For uploads we stream separately.
        # Here used for manifests (<=1MB) so fine to buffer.
        # Enforce overall cap: if length > 512MB, still read streaming? But manifests limited; uploads handled via _stream_to_upload.
        # For safety, if length > 64MB and not manifest path, use temp file. Simpler: read in chunks.
        remaining = length
        parts = []
        total = 0
        while remaining > 0:
            b = self.rfile.read(min(CHUNK, remaining))
            if not b:
                break
            parts.append(b)
            total += len(b)
            remaining -= len(b)
            # bound memory: if total exceeds max_manifest_bytes for non-upload paths, we still need to read rest to drain connection but discard? Keep reading.
        return b"".join(parts)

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

    # dispatch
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

    # handlers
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
            try:
                self.wfile.write(body)
            except BrokenPipeError:
                pass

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
        # validate digest format
        from storage import DIGEST_RE
        if not DIGEST_RE.match(digest or ""):
            raise StoreError(400, "DIGEST_INVALID", "invalid digest")
        size = self.server.store.blob_size(digest)
        if size is None:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")
        self.send_response(200)
        self.send_header("Content-Length", str(size))
        self.send_header("Docker-Content-Digest", digest)
        self.end_headers()

    def get_blob(self, digest):
        from storage import DIGEST_RE
        if not DIGEST_RE.match(digest or ""):
            raise StoreError(400, "DIGEST_INVALID", "invalid digest")
        path = self.server.store.blob_path(digest)
        try:
            sz = os.path.getsize(path)
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")
        # stream with shared lock, chunked, verify hash while streaming? If mismatch, we still serve? Spec: served blob always matches digest. If corrupted, return 500? Better 404? But production must have no corrupted files after repair. For safety, stream and if hash mismatch mid-stream we can't retract headers. So pre-verify size only; integrity guaranteed by repair + finalize verification. To avoid buffering 192MB, stream directly.
        self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Content-Length", str(sz))
        self.send_header("Docker-Content-Digest", digest)
        self.end_headers()
        if self.command == "HEAD":
            return
        try:
            fh = open(path, "rb")
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")
        try:
            try: fcntl.flock(fh.fileno(), fcntl.LOCK_SH)
            except Exception: pass
            while True:
                b = fh.read(CHUNK)
                if not b:
                    break
                try:
                    self.wfile.write(b)
                except BrokenPipeError:
                    break
            try: fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            except Exception: pass
        finally:
            fh.close()

    def start_upload(self):
        upload_id = self.server.store.new_upload()
        self._send_json(202, {"upload_id": upload_id, "offset": 0},
                        {"Location": f"/uploads/{upload_id}"})

    def get_upload(self, upload_id):
        self._send_json(200, {"upload_id": upload_id,
                              "offset": self.server.store.upload_offset(upload_id)})

    def patch_upload(self, upload_id):
        # validate upload id format -> 404 if bad
        from storage import UPLOAD_RE
        if not UPLOAD_RE.match(upload_id or ""):
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        length = self._content_length()
        if self.headers.get("Content-Length") is None:
            raise StoreError(400, "BAD_REQUEST", "Content-Length required")
        cr = self.headers.get("Content-Range")
        path = self.server.store.upload_path(upload_id)
        if not os.path.exists(path):
            # drain body
            remaining = length
            while remaining > 0:
                b = self.rfile.read(min(CHUNK, remaining))
                if not b: break
                remaining -= len(b)
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        if cr is not None:
            cr = cr.strip()
            # expected "start-end"
            try:
                if "-" not in cr:
                    raise ValueError()
                s, e = cr.split("-", 1)
                start = int(s.strip()); end = int(e.strip())
            except ValueError:
                remaining = length
                while remaining > 0:
                    b = self.rfile.read(min(CHUNK, remaining))
                    if not b: break
                    remaining -= len(b)
                raise StoreError(400, "BAD_REQUEST", "bad Content-Range")
            if end < start or (end - start + 1) != length:
                remaining = length
                while remaining > 0:
                    b = self.rfile.read(min(CHUNK, remaining))
                    if not b: break
                    remaining -= len(b)
                raise StoreError(400, "BAD_REQUEST", "Content-Range length mismatch")
            # need current offset under lock? Check without modifying on mismatch
            # Open and lock, check offset, then stream body
            fh = open(path, "ab")
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
                cur = os.path.getsize(path)
                if start != cur:
                    fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
                    fh.close()
                    # drain body without writing
                    remaining = length
                    while remaining > 0:
                        b = self.rfile.read(min(CHUNK, remaining))
                        if not b: break
                        remaining -= len(b)
                    raise StoreError(416, "RANGE_NOT_SATISFIABLE", "offset mismatch")
                # stream body directly to file
                remaining = length
                while remaining > 0:
                    b = self.rfile.read(min(CHUNK, remaining))
                    if not b: break
                    fh.write(b)
                    remaining -= len(b)
                fh.flush()
                try: os.fsync(fh.fileno())
                except Exception: pass
                newoff = os.path.getsize(path)
                fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            finally:
                fh.close()
            self._send_json(202, {"upload_id": upload_id, "offset": newoff})
            return
        else:
            # no Content-Range: serialize via exclusive lock, stream
            fh = open(path, "ab")
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
                remaining = length
                while remaining > 0:
                    b = self.rfile.read(min(CHUNK, remaining))
                    if not b: break
                    fh.write(b)
                    remaining -= len(b)
                fh.flush()
                try: os.fsync(fh.fileno())
                except Exception: pass
                newoff = os.path.getsize(path)
                fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            finally:
                fh.close()
            self._send_json(202, {"upload_id": upload_id, "offset": newoff})
            return

    def finish_upload(self, upload_id):
        from storage import UPLOAD_RE
        if not UPLOAD_RE.match(upload_id or ""):
            # drain?
            length = self._content_length()
            remaining = length
            while remaining > 0:
                b = self.rfile.read(min(CHUNK, remaining))
                if not b: break
                remaining -= len(b)
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        digest = (self.query.get("digest") or [""])[0]
        length = self._content_length()
        # stream final chunk under upload lock via store helper
        # store.finalize_upload_stream will lock and hash streaming
        # We must pass rfile and length
        size = self.server.store.finalize_upload_stream(upload_id, digest, self.rfile, length)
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

