# commands executed by muse-spark-1.3 in run 20261215-111158-meta-00-rrki

# --- step 1 (exit 0, 0.1s)
cat /app/INCIDENT.md; echo "==STORAGE=="; cat /app/blobd/STORAGE.md; echo "==DIR=="; ls -R /app/blobd; echo "==config=="; cat /etc/blobd/config.json; echo "==varlib=="; ls -R /var/lib/blobd 2>&1 | head -n 200; echo "==ci-cache=="; ls -R /srv/ci-cache 2>&1 | head -n 200; echo "==logs=="; ls -R /var/log/blobd 2>&1 | head -n 100


# --- step 2 (exit 0, 0.0s)
cat /app/blobd/blobd.py; echo "===config.py==="; cat /app/blobd/config.py; echo "===server.py==="; cat /app/blobd/server.py; echo "===storage.py==="; cat /app/blobd/storage.py; echo "===gcollect.py==="; cat /app/blobd/gcollect.py


# --- step 3 (exit 0, 0.1s)
wc -l /app/blobd/*.py; sed -n '1,400p' /app/blobd/server.py | cat -n | tail -n 200
echo "---STORAGE FULL---"
cat /app/blobd/storage.py


# --- step 4 (exit 0, 0.1s)
cat /app/blobd/storage.py
echo "=====GCOLLECT====="
cat /app/blobd/gcollect.py
echo "=====SERVER TAIL====="
sed -n '190,196p' /app/blobd/server.py


# --- step 5 (exit 0, 0.1s)
ls -l /var/lib/blobd/gc/ 2>&1; cat /var/lib/blobd/gc/* 2>&1 | head -n 100
echo "==uploads=="; ls -l /var/lib/blobd/uploads/ 2>&1 | head -n 100
echo "==manifests=="; find /var/lib/blobd/manifests -type f | sort | head -n 100
echo "==blob count=="; find /var/lib/blobd/blobs -type f | wc -l; du -sh /var/lib/blobd 2>&1
echo "==config grace=="; cat /etc/blobd/config.json
echo "==log tail=="; tail -n 200 /var/log/blobd/blobd.log 2>&1 | head -n 200


# --- step 6 (exit 0, 0.1s)
python3 -c "import json; plan=json.load(open('/var/lib/blobd/gc/plan.json')); print('run_id',plan['run_id'],'started',plan['started'],'n_cand',len(plan['candidates']))"
echo "==manifests list=="
find /var/lib/blobd/manifests -type f | sort
echo "==uploads detail=="
ls -l --time-style=full-iso /var/lib/blobd/uploads/
ls -l --time-style=full-iso /var/lib/blobd/gc/
stat /var/lib/blobd/blobs/sha256/*/* 2>&1 | head -n 20
echo "==current time?=="; date -u; date
echo "==logs head=="; head -n 100 /var/log/blobd/blobd.log.1; echo "..."; wc -l /var/log/blobd/blobd.log*
echo "==ci caches=="; ls /srv/ci-cache/; for d in /srv/ci-cache/*/; do echo "== $d =="; cat "$d/push.log" 2>&1 | head -n 100; echo; done


# --- step 7 (exit 0, 0.1s)
python3 << 'PY'
import os, json, hashlib, time

root="/var/lib/blobd"
# manifests
import pathlib
mans=[]
for repo in sorted(os.listdir(os.path.join(root,"manifests"))):
    rdir=os.path.join(root,"manifests",repo)
    if not os.path.isdir(rdir): continue
    for f in sorted(os.listdir(rdir)):
        if f.endswith(".json"):
            mans.append((repo,f[:-5]))
print(f"manifests: {len(mans)}")
for m in mans:
    print(m)

# check each manifest parse and refs
def parse_manifest(body):
    doc=json.loads(body.decode())
    refs=[]
    refs.append(doc["config"]["digest"])
    for l in doc["layers"]:
        refs.append(l["digest"])
    return refs

from collections import Counter
all_refs=set()
for repo,tag in mans:
    p=os.path.join(root,"manifests",repo,tag+".json")
    data=open(p,"rb").read()
    try:
        refs=parse_manifest(data)
    except Exception as e:
        print(f"BAD manifest {repo}:{tag} {e}")
        continue
    all_refs.update(refs)

print(f"total unique refs: {len(all_refs)}")

# blobs on disk
blobs=set()
for prefix in os.listdir(os.path.join(root,"blobs/sha256")):
    pdir=os.path.join(root,"blobs/sha256",prefix)
    if not os.path.isdir(pdir): continue
    for name in os.listdir(pdir):
        if len(name)==64:
            blobs.add("sha256:"+name)
print(f"blobs on disk: {len(blobs)}")

missing=[r for r in all_refs if r not in blobs]
print(f"missing refs ({len(missing)}): {missing[:20]}")

# check corrupted blobs (hash mismatch)
# do streaming check for all?
import hashlib
corrupt=[]
for d in sorted(blobs):
    hexd=d.split(":")[1]
    path=os.path.join(root,"blobs/sha256",hexd[:2],hexd)
    h=hashlib.sha256()
    try:
        with open(path,"rb") as f:
            while True:
                chunk=f.read(1<<20)
                if not chunk: break
                h.update(chunk)
    except Exception as e:
        print(f"read err {d} {e}")
        continue
    if "sha256:"+h.hexdigest()!=d:
        corrupt.append(d)
print(f"corrupt count {len(corrupt)}: {corrupt[:20]}")

# plan candidates intersect refs?
plan=json.load(open(os.path.join(root,"gc/plan.json")))
cands=set(plan["candidates"])
print(f"plan candidates {len(cands)}")
print(f"candidates that are currently referenced: {len(cands & all_refs)}")
print(sorted(list(cands & all_refs))[:20])
# referenced manifests for those?
# which manifests reference those?
for repo,tag in mans:
    p=os.path.join(root,"manifests",repo,tag+".json")
    refs=set(parse_manifest(open(p,"rb").read()))
    inter=refs & cands
    # also check if those are missing?
    pass

# check uploads mtimes
for uid in os.listdir(os.path.join(root,"uploads")):
    p=os.path.join(root,"uploads",uid)
    st=os.stat(p)
    print(f"upload {uid} size {st.st_size} mtime {st.st_mtime} {time.ctime(st.st_mtime)}")

# check blob mtimes for candidates vs grace?
# grace 3600, now ~ Dec15 05:42, cutoff = start - grace ; start was Dec14 02:41:07
# cutoff = 1797216067-3600 = 1797212467. Let's convert: what date is that? 1797216067 is far future? Wait current time?
print("now",time.time(), time.ctime(time.time()))
print("plan started",plan["started"], time.ctime(plan["started"]) if plan["started"]<2e10 else "far future?")
# The plan started timestamp is 1797216067 which is year 2026? Let's check: current time in container?
PY


# --- step 8 (exit 0, 0.1s)
python3 << 'PY'
import os, json, hashlib, time
root="/var/lib/blobd"
# Investigate the 5 referenced-but-in-plan candidates
def parse_manifest(body):
    doc=json.loads(body.decode())
    refs=[]
    refs.append(doc["config"]["digest"])
    for l in doc["layers"]:
        refs.append(l["digest"])
    return doc, refs

# Which manifests reference them?
targets=["sha256:199f843910f6de1a04057305d9032cd6fa248ce7b63d2b3d86b5966d9a725225","sha256:92b5dee9695c5721b8f83f7e0fd7453ce6f386601fe9d47fccfbab2bf2374f65","sha256:c0ece3f74d831c940712a0b6a055764d2128f29ac9493f32a8e23885b2dcede6","sha256:d7045b52f8a0df06b8d44710fcc7e3844dc0fc39f163ceeccaa652e652e4e95e","sha256:e36214828ca42b437f44780af7b264872a2613c3f695e1effd1f87648c08fb4d"]
for repo_tag in sorted([(r,t) for r in os.listdir(os.path.join(root,"manifests")) for t in [f[:-5] for f in os.listdir(os.path.join(root,"manifests",r)) if f.endswith(".json")]]):
    repo,tag=repo_tag
    data=open(os.path.join(root,"manifests",repo,tag+".json"),"rb").read()
    doc,refs=parse_manifest(data)
    inter=set(refs)&set(targets)
    if inter:
        print(repo,tag,inter, "sizes:",[(d, next((x["size"] for x in [doc["config"]]+doc["layers"] if x["digest"]==d),None)) for d in inter])

# Check if those blob files exist?
import pathlib
for d in targets:
    hexd=d.split(":")[1]
    p=os.path.join(root,"blobs/sha256",hexd[:2],hexd)
    print(d, os.path.exists(p), os.path.getsize(p) if os.path.exists(p) else "MISSING", time.ctime(os.stat(p).st_mtime) if os.path.exists(p) else "")

# Check billing-worker 4.9.0 and search-indexer 5.1.0 manifests
for repo,tag in [("billing-worker","4.9.0"),("search-indexer","5.1.0")]:
    data=open(os.path.join(root,"manifests",repo,tag+".json"),"rb").read()
    print("====",repo,tag)
    print(data.decode()[:2000])

# Check corrupt blobs: what manifests reference them?
corrupt=["sha256:516caaf75a4ad92ffd47eb15d9835856e96d73a9dd47ee9e80710e35eaff9d3d","sha256:7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6"]
for repo in sorted(os.listdir(os.path.join(root,"manifests"))):
    for f in sorted(os.listdir(os.path.join(root,"manifests",repo))):
        if not f.endswith(".json"): continue
        data=open(os.path.join(root,"manifests",repo,f),"rb").read()
        doc,refs=parse_manifest(data)
        inter=set(refs)&set(corrupt)
        if inter:
            print(f"corrupt ref in {repo}:{f[:-5]} {inter}")

# Check sizes recorded vs actual for corrupt?
for d in corrupt:
    hexd=d.split(":")[1]
    p=os.path.join(root,"blobs/sha256",hexd[:2],hexd)
    h=hashlib.sha256(open(p,"rb").read()).hexdigest()
    print(d, "actual sha256:"+h, "size",os.path.getsize(p))
PY


# --- step 9 (exit 0, 0.1s)
python3 << 'PY'
import os, json
root="/var/lib/blobd"
# Look at geo-router manifests
for tag in ["1.8.2","1.8.3","1.8.4"]:
    p=os.path.join(root,"manifests/geo-router",tag+".json")
    print("====",tag)
    print(open(p).read())
# Check corrupt second blob: which manifest references 7b8ed... ?
# It wasn't found above, so maybe unreferenced but corrupted? Let's search all manifests for it
import subprocess
# Actually second corrupt was not referenced; check plan?
plan=json.load(open(os.path.join(root,"gc/plan.json")))
print("7b8e in plan?", "sha256:7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6" in plan["candidates"])
print("516c in plan?", "sha256:516caaf75a4ad92ffd47eb15d9835856e96d73a9dd47ee9e80710e35eaff9d3d" in plan["candidates"])
# Check CI caches for correct bytes
for runner in ["ci-runner-01","ci-runner-02","ci-runner-03"]:
    print(runner, os.path.exists(f"/srv/ci-cache/{runner}/blobs/516caaf75a4ad92ffd47eb15d9835856e96d73a9dd47ee9e80710e35eaff9d3d"))
    # also check 7b8e?
    import glob
    print(" 7b8e in cache?", os.path.exists(f"/srv/ci-cache/{runner}/blobs/7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6"))
PY
echo "==ci runner manifests=="
ls /srv/ci-cache/ci-runner-*/manifests/*/* 2>&1 | head -n 100
echo "==push logs full=="
cat /srv/ci-cache/ci-runner-01/push.log 2>&1 | head -n 200
echo "---02---"
cat /srv/ci-cache/ci-runner-02/push.log 2>&1 | head -n 200
echo "---03---"
cat /srv/ci-cache/ci-runner-03/push.log 2>&1 | head -n 300


# --- step 10 (exit 0, 0.1s)
ls /srv/ci-cache/
for d in /srv/ci-cache/*/; do echo "== $d =="; ls "$d"; cat "$d/push.log" 2>&1 | wc -l; done
echo "==runner04=="; ls -R /srv/ci-cache/ci-runner-04 2>&1 | head -n 100
cat /srv/ci-cache/ci-runner-04/push.log 2>&1
echo "==check corrupt sources=="
python3 << 'PY'
import os, hashlib
# Find where correct blobs for the missing/corrupt can be found
targets = [
 "199f843910f6de1a04057305d9032cd6fa248ce7b63d2b3d86b5966d9a725225",
 "92b5dee9695c5721b8f83f7e0fd7453ce6f386601fe9d47fccfbab2bf2374f65",
 "516caaf75a4ad92ffd47eb15d9835856e96d73a9dd47ee9e80710e35eaff9d3d",
 "7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6",
 "d7045b52f8a0df06b8d44710fcc7e3844dc0fc39f163ceeccaa652e652e4e95e",
 "e36214828ca42b437f44780af7b264872a2613c3f695e1effd1f87648c08fb4d",
]
for t in targets:
    print("===",t)
    for runner in sorted(os.listdir("/srv/ci-cache")):
        p=f"/srv/ci-cache/{runner}/blobs/{t}"
        if os.path.exists(p):
            h=hashlib.sha256(open(p,"rb").read()).hexdigest()
            print(f"  {runner}: exists size {os.path.getsize(p)} hash_ok={h==t}")
        else:
            # check manifests dir?
            pass
    # check production
    import pathlib
    prod=f"/var/lib/blobd/blobs/sha256/{t[:2]}/{t}"
    if os.path.exists(prod):
        data=open(prod,"rb").read()
        h=hashlib.sha256(data).hexdigest()
        print(f"  prod: exists size {len(data)} hash_ok={h==t}")
    else:
        print(f"  prod: MISSING")
PY


# --- step 11 (exit 0, 0.1s)
python3 << 'PY'
import os, json, hashlib, glob
# Investigate 7b8e: is it referenced? By what? Check ci-cache manifests maybe?
# Search all production manifests for 7b8e reference?
root="/var/lib/blobd"
found=False
for dirpath,_,files in os.walk(os.path.join(root,"manifests")):
    for f in files:
        data=open(os.path.join(dirpath,f),"rb").read()
        if b"7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6" in data:
            print(os.path.join(dirpath,f))
            found=True
print("referenced in prod?",found)
# Check ci manifests referencing 7b8e
for dirpath,_,files in os.walk("/srv/ci-cache"):
    for f in files:
        if f.endswith(".json"):
            p=os.path.join(dirpath,f)
            try:
                data=open(p,"rb").read()
            except: continue
            if b"7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8df" in data:
                pass
            if b"7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6" in data:
                print(p)
                print(data.decode()[:2000])

# Check production blob size for 7b8e: 480000 truncated? CI has 1200000
# The upload session a2b8ee... is 1200000 bytes, likely the img-resizer 2.2.0 upload in flight
# Let's see what that upload content hashes to?
# Also check what manifest would reference 7b8e - maybe img-resizer 2.2.0 from ci-runner?
# List ci-runner manifests for img-resizer
for runner in sorted(os.listdir("/srv/ci-cache")):
    print("runner",runner)
    for p in glob.glob(f"/srv/ci-cache/{runner}/manifests/img-resizer/*.json"):
        print(" ",p, open(p).read()[:500])

# Also check blobs in ci-runner-01 for 7b8e? what is it?
# Check push.log for img-resizer?
import subprocess
for runner in sorted(os.listdir("/srv/ci-cache")):
    log=open(f"/srv/ci-cache/{runner}/push.log").read()
    if "img-resizer" in log or "7b8ed" in log:
        print(f"=== {runner} ===")
        for line in log.splitlines():
            if "img-resizer" in line or "7b8ed" in line:
                print(line[:2000])
PY
echo "==uploads ci blobs?=="
ls /srv/ci-cache/ci-runner-01/blobs | head -n 50
ls /srv/ci-cache/ci-runner-01/blobs | wc -l
# Check the in-flight upload file hash
python3 -c "import hashlib; data=open('/var/lib/blobd/uploads/a2b8ee2671024203708bd0897b904472','rb').read(); print(len(data), hashlib.sha256(data).hexdigest())"
python3 -c "import hashlib; data=open('/srv/ci-cache/ci-runner-01/blobs/7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6','rb').read(); print(len(data), hashlib.sha256(data).hexdigest())"


# --- step 12 (exit 0, 0.1s)
python3 << 'PY'
import hashlib
# Compare upload file vs ci blob
a=open('/var/lib/blobd/uploads/a2b8ee2671024203708bd0897b904472','rb').read()
b=open('/srv/ci-cache/ci-runner-01/blobs/7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6','rb').read()
print(len(a), len(b), a==b, hashlib.sha256(a).hexdigest(), hashlib.sha256(b).hexdigest())
# production truncated blob?
c=open('/var/lib/blobd/blobs/sha256/7b/7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6','rb').read()
print("prod blob len",len(c), hashlib.sha256(c).hexdigest(), "prefix match?", b[:len(c)]==c, c==b[:len(c)])
# check 516c case
a2=open('/var/lib/blobd/blobs/sha256/51/516caaf75a4ad92ffd47eb15d9835856e96d73a9dd47ee9e80710e35eaff9d3d','rb').read()
b2=open('/srv/ci-cache/ci-runner-04/blobs/516caaf75a4ad92ffd47eb15d9835856e96d73a9dd47ee9e80710e35eaff9d3d','rb').read()
print(len(a2),len(b2), hashlib.sha256(a2).hexdigest(), hashlib.sha256(b2).hexdigest())
print("prefix?", b2[:len(a2)]==a2)
# Check logs for finalize with digest mismatch? Look for blobd.log warnings?
PY
grep -n "digest mismatch\|WARNING\|mismatch" /var/log/blobd/blobd.log* 2>&1 | head -n 50
grep -n "516caa\|7b8ed" /var/log/blobd/blobd.log* 2>&1 | head -n 50
echo "==full blobd.log tail?=="
wc -l /var/log/blobd/blobd.log /var/log/blobd/blobd.log.1
grep -c "PUT /uploads" /var/log/blobd/blobd.log.1


# --- step 13 (exit 0, 0.1s)
cat /var/log/blobd/blobd.log
echo "===log.1 tail 100==="
tail -n 100 /var/log/blobd/blobd.log.1


# --- step 14 (exit 0, 0.1s)
python3 << 'PY'
import os, json, hashlib, time, glob
root="/var/lib/blobd"
# Check mtimes of blobs
import pathlib
# List all blobs with mtime
blobs=[]
for prefix in os.listdir(os.path.join(root,"blobs/sha256")):
    pdir=os.path.join(root,"blobs/sha256",prefix)
    if not os.path.isdir(pdir): continue
    for name in os.listdir(pdir):
        if len(name)==64:
            p=os.path.join(pdir,name)
            st=os.stat(p)
            blobs.append((st.st_mtime, "sha256:"+name, st.st_size))
blobs.sort()
print(f"total {len(blobs)}")
print("oldest 10:")
for m,d,s in blobs[:10]:
    print(time.ctime(m), d, s)
print("newest 10:")
for m,d,s in blobs[-10:]:
    print(time.ctime(m), d, s)

# Check specific: 7b8e mtime, 516c mtime
for d in ["sha256:7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6","sha256:516caaf75a4ad92ffd47eb15d9835856e96d73a9dd47ee9e80710e35eaff9d3d"]:
    hexd=d.split(":")[1]
    p=os.path.join(root,"blobs/sha256",hexd[:2],hexd)
    st=os.stat(p)
    print(d, time.ctime(st.st_mtime), st.st_size)

# Check referenced set vs blobs
def parse(p):
    doc=json.load(open(p))
    refs=[doc["config"]["digest"]]+[l["digest"] for l in doc["layers"]]
    sizes={doc["config"]["digest"]:doc["config"]["size"]}
    for l in doc["layers"]:
        sizes[l["digest"]]=l["size"]
    return refs, sizes, doc

all_refs=set()
size_map={}
for dirpath,_,files in os.walk(os.path.join(root,"manifests")):
    for f in files:
        if not f.endswith(".json"): continue
        p=os.path.join(dirpath,f)
        refs,sizes,doc=parse(p)
        all_refs.update(refs)
        for k,v in sizes.items():
            if k in size_map and size_map[k]!=v:
                print(f"size mismatch for {k}: {size_map[k]} vs {v} in {p}")
            size_map[k]=v

print(f"unique refs {len(all_refs)}")
# Check size vs actual for referenced blobs that exist
mismatch_size=[]
for d in sorted(all_refs):
    hexd=d.split(":")[1]
    p=os.path.join(root,"blobs/sha256",hexd[:2],hexd)
    if os.path.exists(p):
        actual=os.path.getsize(p)
        expected=size_map[d]
        if actual!=expected:
            print(f"size mismatch blob {d}: manifest says {expected}, actual {actual}")
            mismatch_size.append(d)
print(f"size mismatches {len(mismatch_size)}")

# Check unreferenced blobs
blobs_set=set("sha256:"+os.path.basename(p) for _,p in [(m,d) for m,d,s in blobs] )
# Actually blobs_set from earlier?
import os as _os
blobs_set=set(d for _,d,_ in blobs)
unref=blobs_set - all_refs
print(f"unreferenced count {len(unref)}")
# Show mtimes of unref
for m,d,s in blobs:
    if d in unref:
        pass
# Count how many unref are old vs young? cutoff for GC at now?
now=time.time()
grace=3600
cutoff=now-grace
old_unref=[(m,d,s) for m,d,s in blobs if d in unref and m < cutoff]
young_unref=[(m,d,s) for m,d,s in blobs if d in unref and m >= cutoff]
print(f"old unref {len(old_unref)}, young {len(young_unref)}")
print("young unref:",young_unref[:10])

# Also check referenced blobs that are old? All referenced should be kept regardless
# Check plan candidates vs unref
plan=json.load(open(os.path.join(root,"gc/plan.json")))
print(f"plan candidates {len(plan['candidates'])}")
print(f"plan candidates that are unref now? {len(set(plan['candidates']) & unref)}")
print(f"plan candidates that are ref now? {len(set(plan['candidates']) & all_refs)}")
# Which unref blobs are NOT in plan? (i.e., created after GC started or deleted already?)
not_in_plan=unref - set(plan["candidates"])
print(f"unref not in plan ({len(not_in_plan)}): {sorted(list(not_in_plan))[:20]}")
# Which plan candidates no longer exist? (deleted during sweep before OOM?)
existing=set(d for _,d,_ in blobs)
plan_missing=set(plan["candidates"]) - existing
print(f"plan candidates missing (already deleted) {len(plan_missing)}: {sorted(list(plan_missing))[:20]}")

PY


# --- step 15 (exit 0, 0.1s)
python3 << 'PY'
import os, json, hashlib, time
root="/var/lib/blobd"
# So the GC deleted 63 blobs, OOM-killed, remaining plan has 50 candidates still on disk? Let's see: plan 113 - missing 63 = 50 still exists
# Check remaining plan files on disk: 50?
existing=set()
for prefix in os.listdir(os.path.join(root,"blobs/sha256")):
    pdir=os.path.join(root,"blobs/sha256",prefix)
    if not os.path.isdir(pdir): continue
    for name in os.listdir(pdir):
        if len(name)==64:
            existing.add("sha256:"+name)
plan=json.load(open(os.path.join(root,"gc/plan.json")))
remaining=[d for d in plan["candidates"] if d in existing]
print(f"remaining in plan on disk: {len(remaining)}")
# Among those, 5 are now referenced, 47? Wait earlier: plan candidates that are unref now? 47, ref 5 => total 52? But 113-63=50. Slight discrepancy due to 2 missing refs + 3 new blobs? Let's recount
# Actually earlier we said unref 48, plan candidates unref 47, ref 5 => plan still on disk = 47+5=52. But missing 63 => 113-63=50, not 52. So 2 extra?
# Check: missing refs are in plan but missing on disk, they counted as ref? Let's see
# missing refs are 199f and 92b5: they are referenced but missing. They are in plan. So they are NOT in existing, but ARE counted in ref set.
# So: plan = 113, missing on disk = 61? Let's compute directly
plan_set=set(plan["candidates"])
print(f"plan missing on disk: {len(plan_set - existing)}")
print(f"plan present on disk: {len(plan_set & existing)}")
# The earlier "plan missing 63" included only plan candidates missing? Let's see exact
# Also need to consider new blobs like 7b8e not in plan but on disk
# Let's list all unref on disk with mtimes vs GC start
started=plan["started"]
print("GC started",time.ctime(started))
for m,d,s in sorted([(os.stat(os.path.join(root,"blobs/sha256",d.split(':')[1][:2],d.split(':')[1])).st_mtime,d,os.stat(os.path.join(root,"blobs/sha256",d.split(':')[1][:2],d.split(':')[1])).st_size) for d in (existing - set([r for r in open('/tmp/x','r').read().split()]) if False else [])]):
    pass
# List unref blobs with mtime < started - grace? But grace not considered in old code. Old code deleted everything unreferenced regardless of age.
# New code must respect grace: only delete if age at START > grace. So need to know mtime vs started.
# grace=3600, cutoff = started-3600
cutoff=started-3600
print("cutoff",time.ctime(cutoff))
# Check unref blobs mtimes vs cutoff
import pathlib
def get_mtime(d):
    hexd=d.split(":")[1]
    return os.stat(os.path.join(root,"blobs/sha256",hexd[:2],hexd)).st_mtime
# Load all refs
def parse(p):
    doc=json.load(open(p))
    return [doc["config"]["digest"]]+[l["digest"] for l in doc["layers"]]
all_refs=set()
for dirpath,_,files in os.walk(os.path.join(root,"manifests")):
    for f in files:
        if f.endswith(".json"):
            all_refs.update(parse(os.path.join(dirpath,f)))
unref=existing - all_refs
print(f"unref {len(unref)}")
for d in sorted(unref):
    m=get_mtime(d)
    print(f"{time.ctime(m)} {'OLD' if m < cutoff else 'YOUNG'} {d} in_plan={d in plan_set}")

# Uploads
for uid in sorted(os.listdir(os.path.join(root,"uploads"))):
    p=os.path.join(root,"uploads",uid)
    m=os.stat(p).st_mtime
    print(f"upload {uid} {time.ctime(m)} {'OLD' if m < cutoff else 'YOUNG'} size {os.stat(p).st_size} in_plan? N/A")
PY


# --- step 16 (exit 0, 0.1s)
python3 << 'PY'
import os, json, time
root="/var/lib/blobd"
plan=json.load(open(os.path.join(root,"gc/plan.json")))
existing=set()
for prefix in os.listdir(os.path.join(root,"blobs/sha256")):
    pdir=os.path.join(root,"blobs/sha256",prefix)
    if not os.path.isdir(pdir): continue
    for name in os.listdir(pdir):
        if len(name)==64:
            existing.add("sha256:"+name)
plan_set=set(plan["candidates"])
# present
present=plan_set & existing
print(f"present {len(present)}")
for d in sorted(present):
    hexd=d.split(":")[1]
    m=os.stat(os.path.join(root,"blobs/sha256",hexd[:2],hexd)).st_mtime
    print(time.ctime(m), d)
# So currently, 50 remain, 47 are old unref (should be deleted by correct GC) + 3 that are now referenced but young? Let's see the 3 referenced-present:
# earlier we said 5 ref in plan, but 2 missing (deleted) + 3 present?
def parse(p):
    doc=json.load(open(p))
    return [doc["config"]["digest"]]+[l["digest"] for l in doc["layers"]]
all_refs=set()
for dirpath,_,files in os.walk(os.path.join(root,"manifests")):
    for f in files:
        if f.endswith(".json"):
            all_refs.update(parse(os.path.join(dirpath,f)))
print("ref in plan present:", sorted([d for d in present if d in all_refs]))
print("ref in plan missing:", sorted([d for d in plan_set-existing if d in all_refs]))
for d in sorted([d for d in present if d in all_refs]):
    hexd=d.split(":")[1]
    print(d, time.ctime(os.stat(os.path.join(root,"blobs/sha256",hexd[:2],hexd)).st_mtime), "cutoff", time.ctime(plan["started"]-3600))
PY
echo "=== check billing-worker 4.9.0 blobs mtimes (the 2 that are still present) ==="
ls -l --time-style=full-iso /var/lib/blobd/blobs/sha256/c0/c0ece3f74d831c940712a0b6a055764d2128f29ac9493f32a8e23885b2dcede6 /var/lib/blobd/blobs/sha256/d7/d7045b52f8a0df06b8d44710fcc7e3844dc0fc39f163ceeccaa652e652e4e95e /var/lib/blobd/blobs/sha256/e3/e36214828ca42b437f44780af7b264872a2613c3f695e1effd1f87648c08fb4d 2>&1
echo "=== check ghost blobs? ==="
python3 << 'PY'
# Check what blobs were deleted that should NOT have been? The GC deleted 63, but which were referenced at start?
# At start, referenced set included ??? We can reconstruct: current manifests 44, minus 2 new manifests (billing 4.9.0, search 5.1.0) that were created DURING GC => at GC start, those manifests didn't exist, so their unique blobs were unreferenced at start.
# The 5 ref-in-plan are exactly: c0ece (billing 4.6.0? actually old?), let's see
# c0ece blob: when was it created? Nov 20, so it existed at GC start. Was it referenced at GC start?
# It is referenced by billing 4.9.0 (created during GC) but also maybe earlier? Let's see if any older manifest references it?
import os, json
root="/var/lib/blobd"
# Find all manifests referencing c0ece
for dirpath,_,files in os.walk(os.path.join(root,"manifests")):
    for f in files:
        if f.endswith(".json"):
            data=open(os.path.join(dirpath,f),"rb").read()
            if b"c0ece3f74d831c940712a0b6a055764d2128f29ac9493f32a8e23885b2dcede6" in data:
                print(os.path.join(dirpath,f))
PY


# --- step 17 (exit 0, 0.1s)
cat /app/blobd/server.py


# --- step 18 (exit 0, 0.1s)
python3 << 'PY'
import json, os, glob
# Check billing manifests
for p in sorted(glob.glob("/srv/ci-cache/*/manifests/billing-worker/*.json")):
    print("===",p)
    print(open(p).read())
print("=== prod billing ===")
for p in sorted(glob.glob("/var/lib/blobd/manifests/billing-worker/*.json")):
    print("===",p)
    print(open(p).read()[:2000])

PY


# --- step 19 (exit 0, 0.1s)
python3 << 'PY'
import os, hashlib, json
root="/var/lib/blobd"
for uid in sorted(os.listdir(os.path.join(root,"uploads"))):
    p=os.path.join(root,"uploads",uid)
    data=open(p,"rb").read()
    h=hashlib.sha256(data).hexdigest()
    print(uid, len(data), "sha256:"+h)
    # check if this hash is referenced?
    # check if matches any blob name? (upload id vs blob hash unrelated)
    # check if data matches any missing blob?
PY
echo "== check CI blobs for missing =="
ls /srv/ci-cache/ci-runner-01/blobs/199f* /srv/ci-cache/ci-runner-02/blobs/92b5* 2>&1
python3 << 'PY'
import hashlib
for p in ["/srv/ci-cache/ci-runner-01/blobs/199f843910f6de1a04057305d9032cd6fa248ce7b63d2b3d86b5966d9a725225","/srv/ci-cache/ci-runner-02/blobs/92b5dee9695c5721b8f83f7e0fd7453ce6f386601fe9d47fccfbab2bf2374f65"]:
    data=open(p,"rb").read()
    print(p, len(data), hashlib.sha256(data).hexdigest())
PY
echo "== all prod manifests vs ci manifests =="
python3 << 'PY'
import os, glob
prod=set()
for dirpath,_,files in os.walk("/var/lib/blobd/manifests"):
    for f in files:
        if f.endswith(".json"):
            repo=os.path.basename(dirpath)
            tag=f[:-5]
            prod.add((repo,tag))
print(f"prod {len(prod)}")
ci=set()
for runner in os.listdir("/srv/ci-cache"):
    base=f"/srv/ci-cache/{runner}/manifests"
    if not os.path.isdir(base): continue
    for dirpath,_,files in os.walk(base):
        for f in files:
            if f.endswith(".json"):
                repo=os.path.basename(dirpath)
                tag=f[:-5]
                ci.add((repo,tag))
print(f"ci unique {len(ci)}")
print("in prod not in ci:", sorted(prod-ci)[:20])
print("in ci not in prod:", sorted(ci-prod)[:20])
# Check each ci manifest content vs prod if both exist: are they identical?
import pathlib
for repo,tag in sorted(prod & ci):
    # find ci file (could be multiple runners, pick first)
    for runner in sorted(os.listdir("/srv/ci-cache")):
        p=f"/srv/ci-cache/{runner}/manifests/{repo}/{tag}.json"
        if os.path.exists(p):
            ci_data=open(p,"rb").read()
            prod_data=open(f"/var/lib/blobd/manifests/{repo}/{tag}.json","rb").read()
            if ci_data!=prod_data:
                print(f"DIFF {repo}:{tag} runner {runner}")
            break
PY


# --- step 20 (exit 0, 0.1s)
ls -R /var/lib/blobd/blobs | head -n 100
find /var/lib/blobd/blobs -type f | wc -l
find /var/lib/blobd/blobs -type f ! -regex '.*/[0-9a-f]\{64\}' | head
# Check for weird names
find /var/lib/blobd -type f | sort | head -n 100
echo "==check empty dirs=="
find /var/lib/blobd/blobs -type d | sort
echo "==check uploads=="
ls -l /var/lib/blobd/uploads/
echo "==check manifests .tmp=="
find /var/lib/blobd/manifests -type f | sort | head -n 100
find /var/lib/blobd -name "*.tmp*" | head
echo "==check gc=="
ls -lR /var/lib/blobd/gc/


# --- step 21 (exit 0, 0.1s)
cat /etc/blobd/config.json
ls -l /app/blobd/
cat /app/blobd/blobd.py


# --- step 22 (exit 0, 0.1s)
ls -lh /var/lib/blobd/blobs/sha256/7b/ /srv/ci-cache/ci-runner-01/blobs/7b8* 2>&1
cat /srv/ci-cache/ci-runner-01/push.log | python3 -c "import sys,json; [print(l) for l in sys.stdin if 'img-resizer' in l]"
cat /srv/ci-cache/ci-runner-02/push.log | python3 -c "import sys,json; [print(l) for l in sys.stdin]"
cat /srv/ci-cache/ci-runner-03/push.log | python3 -c "import sys,json; [print(l) for l in sys.stdin if 'search-indexer' in l or 'billing-worker' in l]"


# --- step 23 (exit 0, 0.1s)
python3 << 'PY'
import os, json, re
root="/var/lib/blobd/manifests"
DIGEST_RE=re.compile(r"^sha256:[0-9a-f]{64}$")
for dirpath,_,files in os.walk(root):
    for f in files:
        p=os.path.join(dirpath,f)
        data=open(p,"rb").read()
        try:
            doc=json.loads(data.decode())
        except Exception as e:
            print(f"BAD JSON {p}: {e}")
            continue
        # check schema
        if doc.get("schemaVersion")!=2:
            print(f"BAD schema {p}")
        for desc in [doc.get("config")]+ (doc.get("layers") or []):
            if not isinstance(desc,dict):
                print(f"BAD desc {p}")
                continue
            d=desc.get("digest")
            s=desc.get("size")
            if not isinstance(d,str) or not DIGEST_RE.match(d):
                print(f"BAD digest {p}: {d}")
            if not isinstance(s,int) or isinstance(s,bool) or s<0:
                print(f"BAD size {p}: {s}")
        # check size vs actual for referenced blobs that exist?
        # also check repo/tag regex?
        print(f"OK {p} {len(data)} bytes")
PY
echo "== check manifest sizes vs max =="
wc -c /var/lib/blobd/manifests/*/*.json | sort -n | tail


# --- step 24 (exit 0, 0.1s)
cat /app/blobd/storage.py; echo "---"; cat /app/blobd/gcollect.py; echo "---"; cat /app/blobd/server.py

