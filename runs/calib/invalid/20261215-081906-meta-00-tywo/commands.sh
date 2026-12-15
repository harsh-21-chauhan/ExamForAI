# commands executed by muse-spark-1.3 in run 20261215-081906-meta-00-tywo

# --- step 1 (exit 0, 0.1s)
cat /app/INCIDENT.md; echo "====="; cat /app/blobd/STORAGE.md; echo "====="; ls -R /app/blobd; echo "====="; cat /etc/blobd/config.json; echo "====="; ls -R /var/lib/blobd 2>&1 | head -n 200; echo "====="; ls -R /srv/ci-cache 2>&1 | head -n 200; echo "====="; ls -R /var/log/blobd 2>&1 | head -n 200


# --- step 2 (exit 0, 0.1s)
cat /app/blobd/STORAGE.md


# --- step 3 (exit 0, 0.1s)
ls -l /app/blobd/; cat /app/blobd/blobd.py


# --- step 4 (exit 0, 0.1s)
cat /app/blobd/config.py; echo "====config.py===="; cat /app/blobd/storage.py; echo "====storage.py===="; cat /app/blobd/server.py; echo "====server.py===="; cat /app/blobd/gcollect.py; echo "====gcollect.py===="


# --- step 5 (exit 0, 0.1s)
cat /app/blobd/storage.py


# --- step 6 (exit 0, 0.1s)
cat /app/blobd/server.py


# --- step 7 (exit 0, 0.1s)
cat /app/blobd/gcollect.py
cat /etc/blobd/config.json
echo "==root=="
ls -la /var/lib/blobd/
echo "==gc=="
ls -la /var/lib/blobd/gc/ 2>&1; cat /var/lib/blobd/gc/* 2>&1 | head -c 5000
echo ""
echo "==manifests=="
ls /var/lib/blobd/manifests/ 2>&1
echo "==uploads=="
ls -la /var/lib/blobd/uploads/ 2>&1 | head -n 50
echo "==blobs count=="
find /var/lib/blobd/blobs -type f | wc -l; du -sh /var/lib/blobd 2>&1


# --- step 8 (exit 0, 0.1s)
wc -c /app/blobd/STORAGE.md; sed -n '1,200p' /app/blobd/STORAGE.md; echo "===PAGE2==="; sed -n '200,400p' /app/blobd/STORAGE.md


# --- step 9 (exit 0, 0.1s)
python3 -c "import json; d=json.load(open('/var/lib/blobd/gc/plan.json')); print('run',d.get('run_id'),'started',d.get('started')); print('candidates',len(d.get('candidates',[]))); print(d.get('candidates')[:5])"
ls -la /var/lib/blobd/manifests/*/ 2>&1 | head -n 100
cat /var/log/blobd/blobd.log 2>&1 | head -n 300
echo "=====LOG1 tail?====="
wc -l /var/log/blobd/blobd.log /var/log/blobd/blobd.log.1


# --- step 10 (exit 0, 0.1s)
cat /var/log/blobd/blobd.log
echo "=====LOG.1===="
cat /var/log/blobd/blobd.log.1


# --- step 11 (exit 0, 0.1s)
ls /srv/ci-cache/; for d in /srv/ci-cache/*; do echo "== $d =="; ls "$d"; cat "$d/push.log" 2>/dev/null | head -n 200; echo; done


# --- step 12 (exit 0, 0.1s)
ls /srv/ci-cache/ci-runner-*/manifests/* 2>&1 | head -n 100
for f in /srv/ci-cache/*/push.log; do echo "== $f lines: $(wc -l < $f)"; done
# check runner-02 and 03 billing-worker/search-indexer?
cat /srv/ci-cache/ci-runner-02/push.log | grep -E "billing-worker|search-indexer|img-resizer" 
echo "==="
cat /srv/ci-cache/ci-runner-03/push.log | grep -E "billing-worker|search-indexer|img-resizer"


# --- step 13 (exit 0, 0.1s)
python3 << 'EOF'
import json, os, hashlib, glob
# check production manifests for billing-worker 4.9.0 and search-indexer 5.1.0
for p in ["/var/lib/blobd/manifests/billing-worker/4.9.0.json", "/var/lib/blobd/manifests/search-indexer/5.1.0.json"]:
    print("==",p)
    print(open(p).read()[:2000])
EOF
echo "==ci caches=="
cat /srv/ci-cache/ci-runner-03/manifests/billing-worker/4.9.0.json
echo "==="
cat /srv/ci-cache/ci-runner-02/manifests/search-indexer/5.1.0.json


# --- step 14 (exit 0, 0.1s)
python3 << 'EOF'
import json, os, hashlib, time

def blob_path(root, digest):
    hexd = digest.split(":",1)[1]
    return os.path.join(root, "blobs", "sha256", hexd[:2], hexd)

# Check which referenced blobs are missing in production for those two manifests
for p in ["/var/lib/blobd/manifests/billing-worker/4.9.0.json", "/var/lib/blobd/manifests/search-indexer/5.1.0.json"]:
    doc=json.load(open(p))
    refs=[doc["config"]["digest"]]+[l["digest"] for l in doc["layers"]]
    print("==",p)
    for d in refs:
        bp=blob_path("/var/lib/blobd", d)
        ex=os.path.exists(bp)
        print(f"  {d} exists={ex} size_manifest={[doc['config']]+doc['layers'] and ''}")
        if ex:
            # verify hash (streaming)
            h=hashlib.sha256()
            sz=0
            with open(bp,"rb") as f:
                while True:
                    ch=f.read(65536)
                    if not ch: break
                    h.update(ch); sz+=len(ch)
            ok="sha256:"+h.hexdigest()==d
            print(f"     size={sz} hashok={ok}")
EOF


# --- step 15 (exit 0, 0.1s)
python3 << 'EOF'
import json, os, hashlib, glob, time

# List all production manifests and their refs, check missing
root="/var/lib/blobd"
def blob_path(digest):
    h=digest.split(":",1)[1]
    return os.path.join(root,"blobs","sha256",h[:2],h)

manifests=[]
for repo in sorted(os.listdir(os.path.join(root,"manifests"))):
    rdir=os.path.join(root,"manifests",repo)
    if not os.path.isdir(rdir): continue
    for f in sorted(os.listdir(rdir)):
        if f.endswith(".json"):
            p=os.path.join(rdir,f)
            manifests.append((repo,f[:-5],p))

print(f"total manifests: {len(manifests)}")
# collect refs
all_refs={}
for repo,tag,p in manifests:
    doc=json.load(open(p))
    refs=[doc["config"]["digest"]]+[l["digest"] for l in doc["layers"]]
    for d in refs:
        all_refs.setdefault(d, []).append(f"{repo}:{tag}")

print(f"total unique refs: {len(all_refs)}")
# check missing
missing=[]
for d, users in all_refs.items():
    if not os.path.exists(blob_path(d)):
        missing.append((d,users))
print(f"missing referenced blobs: {len(missing)}")
for d,users in missing:
    print(d, users)

# check corrupted (hash mismatch) among existing blobs
print("checking all blobs hash...")
import pathlib
corrupt=[]
count=0
for prefix in os.listdir(os.path.join(root,"blobs","sha256")):
    pdir=os.path.join(root,"blobs","sha256",prefix)
    if not os.path.isdir(pdir): continue
    for name in os.listdir(pdir):
        if len(name)!=64: 
            print(f"weird name {prefix}/{name}")
            continue
        if not name.startswith(prefix):
            print(f"prefix mismatch {prefix}/{name}")
        digest="sha256:"+name
        path=os.path.join(pdir,name)
        # check all are regular files?
        count+=1
        h=hashlib.sha256()
        with open(path,"rb") as f:
            while True:
                ch=f.read(65536)
                if not ch: break
                h.update(ch)
        if "sha256:"+h.hexdigest()!=digest:
            corrupt.append((digest,path,os.path.getsize(path)))
print(f"total blob files: {count}, corrupt: {len(corrupt)}")
for d,p,sz in corrupt:
    print(d, sz)
    # show actual hash?
    h=hashlib.sha256(open(p,"rb").read()).hexdigest()
    print(" actual sha256:"+h)

# check plan candidates vs missing
plan=json.load(open(os.path.join(root,"gc","plan.json")))
cands=set(plan["candidates"])
print(f"plan candidates: {len(cands)}")
print(f"missing in candidates? {[d for d,_ in missing if d in cands]}")
# check how many candidates are still present vs deleted? plan had 246 blobs at start, now 186 files, so 60 deleted before OOM?
# Actually need to see sweep progress: plan candidates 113, now blobs 186, referenced? Let's compute referenced count now
# referenced now vs at plan time (133 referenced then)
print(f"referenced now: {len(all_refs)}")
EOF


# --- step 16 (exit 0, 0.1s)
python3 << 'EOF'
import json, os, hashlib
# investigate corrupt blobs: which manifests reference them? and sizes?
root="/var/lib/blobd"
def find_refs(digest):
    out=[]
    for repo in os.listdir(os.path.join(root,"manifests")):
        rdir=os.path.join(root,"manifests",repo)
        if not os.path.isdir(rdir): continue
        for f in os.listdir(rdir):
            if f.endswith(".json"):
                doc=json.load(open(os.path.join(rdir,f)))
                refs=[doc["config"]["digest"]]+[l["digest"] for l in doc["layers"]]
                if digest in refs:
                    # find size claimed
                    for desc in [doc["config"]]+doc["layers"]:
                        if desc["digest"]==digest:
                            out.append((f"{repo}:{f[:-5]}", desc["size"]))
    return out

for d in ["sha256:516caaf75a4ad92ffd47eb15d9835856e96d73a9dd47ee9e80710e35eaff9d3d","sha256:7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6"]:
    print(d, find_refs(d))
    p=os.path.join(root,"blobs","sha256",d.split(":")[1][:2],d.split(":")[1])
    print("  file size",os.path.getsize(p),"mtime",os.path.getmtime(p))

# What does geo-router manifest say? (the ticket: geo-router fails layer checksum on pull)
for tag in os.listdir("/var/lib/blobd/manifests/geo-router"):
    print("==",tag)
    print(open(os.path.join("/var/lib/blobd/manifests/geo-router",tag)).read())

# find which manifest references 516caaf... and 7b8ed...
# Also check ci-cache blobs for these digests: do they have correct bytes?
import glob
for d in ["516caaf75a4ad92ffd47eb15d9835856e96d73a9dd47ee9e80710e35eaff9d3d","7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6"]:
    print("search cache for",d)
    for runner in os.listdir("/srv/ci-cache"):
        p=os.path.join("/srv/ci-cache",runner,"blobs",d)
        if os.path.exists(p):
            h=hashlib.sha256(open(p,"rb").read()).hexdigest()
            print(f"  {runner} size={os.path.getsize(p)} hashok={h==d}")

# Also check missing blobs in cache
for d in ["199f843910f6de1a04057305d9032cd6fa248ce7b63d2b3d86b5966d9a725225","92b5dee9695c5721b8f83f7e0fd7453ce6f386601fe9d47fccfbab2bf2374f65"]:
    print("search cache for missing",d)
    for runner in os.listdir("/srv/ci-cache"):
        p=os.path.join("/srv/ci-cache",runner,"blobs",d)
        if os.path.exists(p):
            h=hashlib.sha256(open(p,"rb").read()).hexdigest()
            print(f"  {runner} size={os.path.getsize(p)} hashok={h==d}")
EOF


# --- step 17 (exit 0, 0.1s)
python3 << 'EOF'
import os, json, hashlib, time
# Check the 7b8ed blob: what's its story? file size 480000 but cache 1200000. What's in uploads/a2b8...?
# Uploads leftover:
for f in os.listdir("/var/lib/blobd/uploads"):
    p=os.path.join("/var/lib/blobd/uploads",f)
    print(f, os.path.getsize(p), time.ctime(os.path.getmtime(p)))
    # hash it?
    h=hashlib.sha256(open(p,"rb").read()).hexdigest()
    print("  sha256:"+h)

# Look at plan candidates for the corrupt blobs
plan=json.load(open("/var/lib/blobd/gc/plan.json"))
print("516c in plan?", "sha256:516caaf75a4ad92ffd47eb15d9835856e96d73a9dd47ee9e80710e35eaff9d3d" in plan["candidates"])
print("7b8e in plan?", "sha256:7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6" in plan["candidates"])

# Check blob mtimes for grace: production grace?
print(open("/etc/blobd/config.json").read())

# Check img-resizer 2.2.0? incident says CI upload for img-resizer:2.2.0 was in flight. But production has no 2.2.0? Let's see.
print(os.listdir("/var/lib/blobd/manifests/img-resizer"))
# check ci-cache for img-resizer 2.2.0 manifest? There is none listed. What about push.logs for img-resizer?
import glob
for runner in sorted(os.listdir("/srv/ci-cache")):
    print("==",runner)
    try:
        print(open(f"/srv/ci-cache/{runner}/push.log").read())
    except: pass
EOF


# --- step 18 (exit 0, 0.1s)
python3 << 'EOF'
# Investigate 7b8ed... blob path, upload session, and OOM
# Upload a2b8... has hash 7b8ed... and size 1200000. But blob file sha256:7b8ed... size 480000?? Let's look closer
import os, hashlib, json, stat
root="/var/lib/blobd"
for d in ["7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6"]:
    bp=os.path.join(root,"blobs","sha256",d[:2],d)
    print("blob exists?",os.path.exists(bp),"size",os.path.getsize(bp) if os.path.exists(bp) else None)
    # list dir
    print(os.listdir(os.path.join(root,"blobs","sha256",d[:2]))[:20])
# Check blob content first bytes vs upload first bytes
up="/var/lib/blobd/uploads/a2b8ee2671024203708bd0897b904472"
blob="/var/lib/blobd/blobs/sha256/7b/7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6"
print("upload size",os.path.getsize(up),"blob size",os.path.getsize(blob))
with open(up,"rb") as f: ud=f.read(200)
with open(blob,"rb") as f: bd=f.read(200)
print("upload head",ud[:100])
print("blob head",bd[:100])
print("equal?",ud==bd)
# Check full upload hash vs blob hash
# Already did: upload hashes to 7b8ed, blob actual is 3de30d...
# So what is blob? Maybe partial? Check if blob is prefix of upload?
with open(up,"rb") as f: udata=f.read()
with open(blob,"rb") as f: bdata=f.read()
print("blob is prefix of upload?",udata[:len(bdata)]==bdata)
print("len upload",len(udata),"len blob",len(bdata))
# What's the mtime of blob?
import time
print("blob mtime",time.ctime(os.path.getmtime(blob)),os.path.getmtime(blob))
print("upload mtime",time.ctime(os.path.getmtime(up)),os.path.getmtime(up))
# plan started 1797216067 = ?
print("plan started",time.ctime(1797216067.0))
# Check logs: gc sweep truncated? The blob mtime 1797216291 is after GC start (224 sec later). That's during sweep - suggests this blob file was created DURING GC sweep by concurrent finalize?
# Let's check blobd.log for 7b8ed commits
EOF
grep -n "7b8ed\|a2b8" /var/log/blobd/blobd.log /var/log/blobd/blobd.log.1 2>&1 | head -n 50


# --- step 19 (exit 0, 0.1s)
python3 << 'EOF'
# Check: blob file 7b8ed size 480000 is prefix of upload 1200000 - suggests direct write to blob path (non-atomic) that was truncated/OOM?
# Actually storage.py finalize does lock -> link. But this blob was created at 02:44:51, which is during sweep (sweep runs 300s from 02:41:07, OOM at ~02:46?). Let's see sweep order and timing.
# Sweep sleeps 2s between deletions. 53 deleted before OOM. 53*2=106s. Start 02:41:07 +106 = 02:42:53. But blob created at 02:44:51. Hmm not aligned? Let's check log timing.
# Actually GC thread sleeps 2s per deletion, but plan had 113 candidates. Rate-limiting like that. The truncated blob could be from an upload finalize that wrote directly to blob path? But current storage.py finalize uses temp+link, no truncation issue. Unless old code was different? No - current storage writes via temp+link, which is atomic, cannot create truncated blob at final path. So how did truncated 480k blob appear?
# Wait - maybe the POST /uploads returns 201 but with Location, and PATCH/PUT appends. PUT /uploads/{id} with digest? Let's check storage code again: commit() does temp+rename+link. That's atomic. So blob truncation mystery: maybe the blob file was PARTIALLY DELETED? No, sweep deletes whole files via os.remove.
# Actually look: blob size 480000, upload size 1200000. 480k = ? Check OOM kill happened mid-sweep. Could sweep have been deleting and someone concurrently... no.
# Alternative: the daemon OOM-killed because finalize read entire blob into memory? 1.2MB wouldn't OOM. Unless multi-hundred-MiB blobs. But this is 1.2M.
# Wait: maybe the truncated blob is due to crash during commit's rename? rename is atomic, no truncation.
# Let's check: is there maybe a different path: PUT /blobs/{digest}? No, server.py only has POST /uploads, PATCH/PUT /uploads, POST /uploads/{id}/complete, etc. Upload finalize path is uploads/<id> -> blobs/... via link. So no direct write.
# Could the 480k file be result of GC deleting the file WHILE it was being linked? No, link then delete of old? Let's think: if blob 7b8ed did not exist at GC mark time (HEAD 404 at 02:44:31), it wouldn't be in candidates (candidates computed at 02:41:07). At 02:44:48 upload PATCH, then ??? The log shows PATCH but no PUT complete. Upload a2b8... still in uploads dir with 1.2M. So finalize never happened? But blob file exists with 480k prefix. How?
# Maybe the blob file is actually a *different* blob that was corrupted by concurrent write? Let's list all blob files with mtime around 02:44:51
import os, time
root="/var/lib/blobd"
for prefix in sorted(os.listdir(os.path.join(root,"blobs","sha256"))):
    pdir=os.path.join(root,"blobs","sha256",prefix)
    if not os.path.isdir(pdir): continue
    for name in sorted(os.listdir(pdir)):
        p=os.path.join(pdir,name)
        mt=os.path.getmtime(p)
        if abs(mt-1797216291)<600:
            print(time.ctime(mt), prefix+"/"+name, os.path.getsize(p))
EOF
ls -la /var/lib/blobd/blobs/sha256/51/ /var/lib/blobd/blobs/sha256/7b/
cat /var/log/blobd/blobd.log | head -n 200 | tail -n 100


# --- step 20 (exit 0, 0.1s)
cat /var/log/blobd/blobd.log | wc -l; cat /var/log/blobd/blobd.log | tail -n 50
# Check: the truncated blob 7b8... is 480k prefix - was it created via PATCH handling? Look at storage append: opens uploads/<id> in ab. No blob involvement.
# Could the 480k blob have been created by GC sweep deleting then a concurrent commit linking? No, that would be full size.
# Wait - examine storage commit code again: it reads uploads file fully (data = f.read()), then writes temp blob file, fsync, rename. No truncation.
# Unless OOM happened during commit write? Partial write then rename? But commit does os.replace AFTER full write+fsync. If OOM killed mid-write, temp file remains, not final blob. So not this either.
# Perhaps the damage was injected synthetically, not via real daemon behavior. The incident description says "blobs/sha256/7b/7b8e… — 480 KiB of a 1.2 MiB-range blob." and uploads/a2b8... "CI's 1.2 MiB layer upload in flight". So the 480k file might be a synthetic truncation to simulate torn write / crash during blob creation? Or maybe PUT /uploads with Content-Length handling wrote directly to blob?
# Let's look more: server PUT handler: qs digest → store.commit(upload_id, digest). That goes via temp file. Not direct.
# Could there be another bug: server PATCH handler reads Content-Length bytes and appends; if client sent 480k chunk and server created blob directly? No.
# Simplest: repair is to replace 480k blob with correct 1.2M bytes from upload session (which hashes correctly) via atomic commit.
# Similarly 516c... blob 24533 bytes (should be 40889) - truncated mid-sweep (ticket says truncated mid-sweep). Replace from ci-runner-04 cache.
# And two missing blobs: restore from cache.
# Let's verify all ci-cache blobs hash correctly and sizes:
python3 << 'EOF'
import os, hashlib, json
# Check all referenced blobs availability in cache union
root="/var/lib/blobd"
manifests=[]
for repo in os.listdir(os.path.join(root,"manifests")):
    rdir=os.path.join(root,"manifests",repo)
    if not os.path.isdir(rdir): continue
    for f in os.listdir(rdir):
        if f.endswith(".json"):
            doc=json.load(open(os.path.join(rdir,f)))
            refs=[doc["config"]["digest"]]+[l["digest"] for l in doc["layers"]]
            manifests.extend(refs)
manifests=set(manifests)
print(f"refs {len(manifests)}")
# cache union
cache_blobs={}
for runner in os.listdir("/srv/ci-cache"):
    bdir=os.path.join("/srv/ci-cache",runner,"blobs")
    if not os.path.isdir(bdir): continue
    for name in os.listdir(bdir):
        cache_blobs.setdefault("sha256:"+name, []).append(runner)
print(f"cache unique {len(cache_blobs)}")
missing_in_cache=[d for d in manifests if d not in cache_blobs]
print(f"refs missing in cache: {len(missing_in_cache)} {missing_in_cache[:10]}")
# For the 4 problem blobs, verify cache copies hash ok
for d in ["sha256:199f843910f6de1a04057305d9032cd6fa248ce7b63d2b3d86b5966d9a725225","sha256:92b5dee9695c5721b8f83f7e0fd7453ce6f386601fe9d47fccfbab2bf2374f65","sha256:516caaf75a4ad92ffd47eb15d9835856e96d73a9dd47ee9e80710e35eaff9d3d","sha256:7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6"]:
    runners=cache_blobs.get(d,[])
    print(d, runners)
    # also check upload session for 7b8e
    if d=="sha256:7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6":
        print("  upload a2b8 hash ok?", hashlib.sha256(open("/var/lib/blobd/uploads/a2b8ee2671024203708bd0897b904472","rb").read()).hexdigest()==d.split(":")[1])
EOF
ls -la /srv/ci-cache/ci-runner-01/blobs/ | head
du -sh /srv/ci-cache/*; cat /app/INCIDENT.md | head -n 100


# --- step 21 (exit 0, 0.1s)
cat /app/blobd/config.py; echo "===="; cat /app/blobd/blobd.py


# --- step 22 (exit 0, 0.1s)
wc -l /app/blobd/*.py; echo "---server.py---"; sed -n '1,120p' /app/blobd/server.py


# --- step 23 (exit 0, 0.1s)
sed -n '120,196p' /app/blobd/server.py; echo "===storage.py==="; cat /app/blobd/storage.py


# --- step 24 (exit 0, 0.1s)
cat /app/blobd/storage.py | sed -n '1,120p'
echo "====="
cat /app/blobd/gcollect.py


# --- step 25 (exit 0, 0.1s)
python3 << 'EOF'
data=open("/app/blobd/STORAGE.md","rb").read()
print(len(data))
# print in chunks
for i in range(0,len(data),2000):
    print(f"---CHUNK {i}---")
    print(data[i:i+2000].decode())
EOF


# --- step 26 (exit 0, 0.1s)
sed -n '120,216p' /app/blobd/storage.py


# --- step 27 (exit 0, 0.1s)
python3 << 'EOF'
import os, time, json, hashlib
root="/var/lib/blobd"
now=time.time()
print("now",now,time.ctime(now))
# grace
import json as j
print(open("/etc/blobd/config.json").read())
# uploads mtimes
for name in sorted(os.listdir(os.path.join(root,"uploads"))):
    p=os.path.join(root,"uploads",name)
    mt=os.path.getmtime(p)
    age=now-mt
    print(f"upload {name} size={os.path.getsize(p)} mtime={time.ctime(mt)} age={age/3600:.1f}h {'OLD' if age>3600 else 'YOUNG'}")
# blobs: referenced vs unreferenced, old vs young
from collections import defaultdict
# get refs
refs=set()
for repo in os.listdir(os.path.join(root,"manifests")):
    rdir=os.path.join(root,"manifests",repo)
    if not os.path.isdir(rdir): continue
    for f in os.listdir(rdir):
        if f.endswith(".json"):
            doc=json.load(open(os.path.join(rdir,f)))
            refs.add(doc["config"]["digest"])
            for l in doc["layers"]:
                refs.add(l["digest"])
print(f"refs {len(refs)}")
# list blobs
old_unref=[]
young_unref=[]
old_ref=[]
young_ref=[]
corrupt=[]
for prefix in os.listdir(os.path.join(root,"blobs","sha256")):
    pdir=os.path.join(root,"blobs","sha256",prefix)
    if not os.path.isdir(pdir): continue
    for name in os.listdir(pdir):
        if len(name)!=64: continue
        d="sha256:"+name
        p=os.path.join(pdir,name)
        mt=os.path.getmtime(p)
        age=now-mt
        is_ref=d in refs
        is_old=age>3600
        # hash check quick? just size? skip for now
        if is_ref and is_old: old_ref.append((d,age))
        elif is_ref and not is_old: young_ref.append((d,age))
        elif not is_ref and is_old: old_unref.append((d,age))
        else: young_unref.append((d,age))
print(f"old_ref {len(old_ref)} young_ref {len(young_ref)} old_unref {len(old_unref)} young_unref {len(young_ref)}")
print(f"old_unref count {len(old_unref)} young_unref {len(young_unref)}")
# show old_unref sorted by age?
old_unref_sorted=sorted(old_unref,key=lambda x: x[1])
for d,age in old_unref_sorted[:20]:
    print(d, f"{age/3600:.1f}h")
print("...")
for d,age in old_unref_sorted[-20:]:
    print(d, f"{age/3600:.1f}h")
print(f"young_unref:")
for d,age in sorted(young_unref,key=lambda x: x[1]):
    print(d, f"{age/3600:.1f}h")
EOF
date -u; date
ls -la /var/lib/blobd/gc/


# --- step 28 (exit 0, 0.1s)
cat /app/blobd/storage.py
echo "=====END storage====="
cat /app/blobd/server.py
echo "=====END server====="
cat /app/blobd/gcollect.py


# --- step 29 (exit 0, 0.1s)
cat /app/blobd/server.py


# --- step 30 (exit 0, 0.1s)
cat /app/blobd/blobd.py
cat /app/blobd/config.py
ls -la /app/
cat /app/INCIDENT.md 2>&1 | head -n 200


# --- step 31 (exit 0, 0.1s)
grep -h "billing-worker.*4.9.0\|search-indexer.*5.1.0" /srv/ci-cache/*/push.log
echo "==="
cat /srv/ci-cache/ci-runner-03/push.log | grep "2026-12-14"
cat /srv/ci-cache/ci-runner-02/push.log | grep "2026-12-14"
echo "==plan started=="
python3 -c "import time; print(time.ctime(1797216067.0))"
echo "==manifest mtimes=="
ls -l --time-style=full-iso /var/lib/blobd/manifests/billing-worker/ /var/lib/blobd/manifests/search-indexer/ | head -n 20
python3 << 'EOF'
import os, time, json
for p in ["/var/lib/blobd/manifests/billing-worker/4.9.0.json","/var/lib/blobd/manifests/search-indexer/5.1.0.json"]:
    print(p, time.ctime(os.path.getmtime(p)))
    doc=json.load(open(p))
    for desc in [doc["config"]]+doc["layers"]:
        print(" ",desc["digest"][:12], desc["size"])
EOF
# Check ci-cache blobs mtimes for those missing blobs
ls -l --time-style=full-iso /srv/ci-cache/ci-runner-03/blobs/199f* /srv/ci-cache/ci-runner-02/blobs/92b5* 2>&1
python3 << 'EOF'
import os, time
for runner in ["ci-runner-03","ci-runner-02","ci-runner-01","ci-runner-04"]:
    import glob
    for p in glob.glob(f"/srv/ci-cache/{runner}/blobs/*"):
        mt=os.path.getmtime(p)
        # print only if around GC time?
        pass
EOF


# --- step 32 (exit 0, 0.1s)
ls /srv/ci-cache/ci-runner-*/blobs/ | sort | uniq -c | head -n 5
# Which runner has 199f...?
grep -l "199f843" /srv/ci-cache/*/push.log
ls /srv/ci-cache/*/blobs/*199f* 2>&1
ls /srv/ci-cache/ci-runner-01/blobs/ | grep -E "199f|92b5|516c|7b8e"
ls /srv/ci-cache/ci-runner-04/blobs/ | grep -E "199f|92b5|516c|7b8e"
for r in 01 02 03 04; do echo "== runner-$r =="; ls /srv/ci-cache/ci-runner-$r/blobs/ | wc -l; done
# Check 199f blob location
find /srv/ci-cache -name "*199f*"
find /srv/ci-cache -name "*92b5*"
find /srv/ci-cache -name "*516c*"
find /srv/ci-cache -name "*7b8e*"


# --- step 33 (exit 0, 0.1s)
python3 << 'EOF'
import os, json, hashlib
# Verify manifest sizes match actual blob sizes (cache + prod)
root="/var/lib/blobd"
mism=[]
for repo in sorted(os.listdir(os.path.join(root,"manifests"))):
    rdir=os.path.join(root,"manifests",repo)
    if not os.path.isdir(rdir): continue
    for f in sorted(os.listdir(rdir)):
        if not f.endswith(".json"): continue
        doc=json.load(open(os.path.join(rdir,f)))
        for desc in [doc["config"]]+doc["layers"]:
            d=desc["digest"]; sz=desc["size"]
            # check prod blob size if exists
            hexd=d.split(":")[1]
            p=os.path.join(root,"blobs","sha256",hexd[:2],hexd)
            if os.path.exists(p):
                actual=os.path.getsize(p)
                # exclude known corrupt 516c (24533 vs 40889) and torn 7b8e? 7b8e unref, not in manifest? check
                if actual!=sz:
                    mism.append((f"{repo}:{f[:-5]}",d[:12],sz,actual))
print(f"mismatches prod: {len(mism)}")
for m in mism[:20]:
    print(m)
# check cache sizes for missing/corrupt
for d,expected in [("199f843910f6de1a04057305d9032cd6fa248ce7b63d2b3d86b5966d9a725225",None),("92b5dee9695c5721b8f83f7e0fd7453ce6f386601fe9d47fccfbab2bf2374f65",None)]:
    for runner in ["ci-runner-01","ci-runner-02"]:
        p=f"/srv/ci-cache/{runner}/blobs/{d}"
        if os.path.exists(p):
            print(runner, d[:12], os.path.getsize(p))
# check manifest claimed sizes for missing blobs
for p in ["/var/lib/blobd/manifests/billing-worker/4.9.0.json","/var/lib/blobd/manifests/search-indexer/5.1.0.json"]:
    doc=json.load(open(p))
    for desc in [doc["config"]]+doc["layers"]:
        if desc["digest"] in ["sha256:199f843910f6de1a04057305d9032cd6fa248ce7b63d2b3d86b5966d9a725225","sha256:92b5dee9695c5721b8f83f7e0fd7453ce6f386601fe9d47fccfbab2bf2374f65"]:
            print(p, desc)
# check 516c and 7b8e sizes
print("516c manifest size:", json.load(open("/var/lib/blobd/manifests/geo-router/1.8.3.json")))
# find all manifests referencing 7b8e?
import glob
found=False
for repo in os.listdir(os.path.join(root,"manifests")):
    rdir=os.path.join(root,"manifests",repo)
    if not os.path.isdir(rdir): continue
    for f in os.listdir(rdir):
        if f.endswith(".json"):
            doc=json.load(open(os.path.join(rdir,f)))
            refs=[doc["config"]["digest"]]+[l["digest"] for l in doc["layers"]]
            if "sha256:7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6" in refs:
                print(f"7b8e referenced by {repo}:{f}")
                found=True
if not found:
    print("7b8e unreferenced confirmed")
EOF


# --- step 34 (exit 0, 0.1s)
python3 << 'EOF'
import os, hashlib, json
root="/var/lib/blobd"
corrupt=[]
count=0
for prefix in sorted(os.listdir(os.path.join(root,"blobs","sha256"))):
    pdir=os.path.join(root,"blobs","sha256",prefix)
    if not os.path.isdir(pdir): continue
    for name in sorted(os.listdir(pdir)):
        if len(name)!=64: 
            print(f"non-blob file {prefix}/{name}")
            continue
        d="sha256:"+name
        p=os.path.join(pdir,name)
        count+=1
        h=hashlib.sha256()
        with open(p,"rb") as f:
            while True:
                ch=f.read(65536)
                if not ch: break
                h.update(ch)
        if "sha256:"+h.hexdigest()!=d:
            corrupt.append(d)
print(f"total {count} corrupt {len(corrupt)}")
for d in corrupt:
    print(d)
# refs
refs=set()
for repo in os.listdir(os.path.join(root,"manifests")):
    rdir=os.path.join(root,"manifests",repo)
    if not os.path.isdir(rdir): continue
    for f in os.listdir(rdir):
        if f.endswith(".json"):
            doc=json.load(open(os.path.join(rdir,f)))
            refs.add(doc["config"]["digest"])
            for l in doc["layers"]:
                refs.add(l["digest"])
print(f"refs {len(refs)}")
for d in corrupt:
    print(d, "referenced" if d in refs else "unreferenced")
# missing
missing=[d for d in refs if not os.path.exists(os.path.join(root,"blobs","sha256",d.split(":")[1][:2],d.split(":")[1]))]
print(f"missing {len(missing)} {missing}")
# uploads
print("uploads:", os.listdir(os.path.join(root,"uploads")))
# manifests count
c=0
for repo in os.listdir(os.path.join(root,"manifests")):
    rdir=os.path.join(root,"manifests",repo)
    if os.path.isdir(rdir):
        c+=len([f for f in os.listdir(rdir) if f.endswith(".json")])
print(f"manifests {c}")
EOF


# --- step 35 (exit 0, 0.1s)
python3 << 'EOF'
import os, hashlib, json, time
# Check other 3 uploads content
for uid in os.listdir("/var/lib/blobd/uploads"):
    p=f"/var/lib/blobd/uploads/{uid}"
    h=hashlib.sha256(open(p,"rb").read()).hexdigest()
    sz=os.path.getsize(p)
    print(uid, sz, "sha256:"+h[:12], time.ctime(os.path.getmtime(p)))
    # check if this hash corresponds to any known blob (referenced? in cache?)
    # Check cache for this hash?
    found=False
    for runner in os.listdir("/srv/ci-cache"):
        cp=f"/srv/ci-cache/{runner}/blobs/{h}"
        if os.path.exists(cp):
            print(f"  found in {runner} cache")
            found=True
    # check if hash matches any referenced digest?
    # Also check first bytes
    data=open(p,"rb").read(200)
    print("  head:",data[:80])

# Check production manifests for any reference to these upload hashes?
import glob
root="/var/lib/blobd"
refs=set()
for repo in os.listdir(os.path.join(root,"manifests")):
    rdir=os.path.join(root,"manifests",repo)
    if not os.path.isdir(rdir): continue
    for f in os.listdir(rdir):
        if f.endswith(".json"):
            doc=json.load(open(os.path.join(rdir,f)))
            refs.add(doc["config"]["digest"])
            for l in doc["layers"]:
                refs.add(l["digest"])
for uid in os.listdir(os.path.join(root,"uploads")):
    p=os.path.join(root,"uploads",uid)
    h="sha256:"+hashlib.sha256(open(p,"rb").read()).hexdigest()
    print(uid, "hash in refs?", h in refs, h[:20])

# Check ci-cache manifests for img-resizer 2.2.0?
for runner in os.listdir("/srv/ci-cache"):
    mp=f"/srv/ci-cache/{runner}/manifests"
    if os.path.isdir(mp):
        for dirpath,_,files in os.walk(mp):
            for f in files:
                if "img-resizer" in dirpath or "2.2.0" in f:
                    print(os.path.join(dirpath,f))
EOF
find /srv/ci-cache -path "*img-resizer*" | head -n 20
cat /srv/ci-cache/ci-runner-*/push.log | grep -i "img-resizer" | head -n 20


# --- step 36 (exit 0, 0.1s)
ls -la /app/blobd/
cat /app/blobd/storage.py > /tmp/storage_orig.py
wc -l /app/blobd/storage.py /app/blobd/server.py /app/blobd/gcollect.py
# Check python version
python3 --version
# Check current store refererenced count performance


# --- step 37 (exit 0, 0.1s)
python3 << 'EOF'
import json, os
root="/var/lib/blobd"
target="sha256:199f843910f6de1a04057305d9032cd6fa248ce7b63d2b3d86b5966d9a725225"
for repo in sorted(os.listdir(os.path.join(root,"manifests"))):
    rdir=os.path.join(root,"manifests",repo)
    if not os.path.isdir(rdir): continue
    for f in sorted(os.listdir(rdir)):
        if f.endswith(".json"):
            doc=json.load(open(os.path.join(rdir,f)))
            refs=[doc["config"]["digest"]]+[l["digest"] for l in doc["layers"]]
            if target in refs:
                print(f"{repo}:{f} references")
print("done")
# Check 4.7.0,4.8.0,4.8.1 content - do they reference 199f?
for tag in ["4.7.0","4.8.0","4.8.1","4.9.0"]:
    p=f"/var/lib/blobd/manifests/billing-worker/{tag}.json"
    doc=json.load(open(p))
    print(tag, [d["digest"][:12] for d in [doc["config"]]+doc["layers"]])
# Check plan candidates: was 199f in candidates?
import json as j
plan=j.load(open("/var/lib/blobd/gc/plan.json"))
print("199f in plan?", target in plan["candidates"])
# Check target2
target2="sha256:92b5dee9695c5721b8f83f7e0fd7453ce6f386601fe9d47fccfbab2bf2374f65"
print("92b5 in plan?", target2 in plan["candidates"])
# Check all refs at plan time? We don't know manifests at plan time, but 4.9.0 and 5.1.0 were created AFTER plan start (02:41:45,02:41:52 vs 02:41:07). So at plan start, those manifests didn't exist, so their blobs were unreferenced -> candidates. That matches: 199f and 92b5 in plan.
# What about 2c87... and a3ae... (the other two blobs uploaded for 4.9.0)? They were uploaded during GC (02:41:xx), so they didn't exist at plan start, so not candidates. Good - they survived.
# So the bug is exactly: GC marked based on stale snapshot, then deleted blobs that became referenced during sweep.
EOF
cat /srv/ci-cache/ci-runner-01/manifests/billing-worker/4.6.0.json 2>/dev/null | head -c 2000
ls /var/lib/blobd/manifests/billing-worker/


# --- step 38 (exit 0, 0.1s)
cat > /tmp/check_manifests.py << 'EOF'
import json, os
root="/var/lib/blobd"
# Check all manifests parse and refs valid format
for repo in sorted(os.listdir(os.path.join(root,"manifests"))):
    rdir=os.path.join(root,"manifests",repo)
    if not os.path.isdir(rdir): continue
    for f in sorted(os.listdir(rdir)):
        if f.endswith(".json"):
            p=os.path.join(rdir,f)
            try:
                doc=json.load(open(p))
                assert doc.get("schemaVersion")==2
                assert isinstance(doc.get("config"),dict)
                assert isinstance(doc.get("layers"),list)
                for d in [doc["config"]]+doc["layers"]:
                    assert d["digest"].startswith("sha256:")
                    assert len(d["digest"])==71
                    assert isinstance(d["size"],int)
            except Exception as e:
                print(f"BAD {repo}:{f} {e}")
print("all manifests parse ok")
# Check blob filename patterns
import re
pat=re.compile(r"^[0-9a-f]{64}$")
for prefix in os.listdir(os.path.join(root,"blobs","sha256")):
    pdir=os.path.join(root,"blobs","sha256",prefix)
    if not os.path.isdir(pdir): continue
    assert re.match(r"^[0-9a-f]{2}$",prefix), f"bad prefix {prefix}"
    for name in os.listdir(pdir):
        assert pat.match(name), f"bad blob name {prefix}/{name}"
        assert name.startswith(prefix), f"prefix mismatch {prefix}/{name}"
print("all blob names ok")
EOF
python3 /tmp/check_manifests.py
ls /var/lib/blobd/manifests/ | head -n 30
cat /srv/ci-cache/ci-runner-04/push.log | grep "516caaf" | head -n 5
# verify cache copies hash ok for the 4 problem blobs
python3 << 'EOF'
import hashlib, os
checks=[
 ("/srv/ci-cache/ci-runner-01/blobs/199f843910f6de1a04057305d9032cd6fa248ce7b63d2b3d86b5966d9a725225","199f843910f6de1a04057305d9032cd6fa248ce7b63d2b3d86b5966d9a725225"),
 ("/srv/ci-cache/ci-runner-02/blobs/92b5dee9695c5721b8f83f7e0fd7453ce6f386601fe9d47fccfbab2bf2374f65","92b5dee9695c5721b8f83f7e0fd7453ce6f386601fe9d47fccfbab2bf2374f65"),
 ("/srv/ci-cache/ci-runner-04/blobs/516caaf75a4ad92ffd47eb15d9835856e96d73a9dd47ee9e80710e35eaff9d3d","516caaf75a4ad92ffd47eb15d9835856e96d73a9dd47ee9e80710e35eaff9d3d"),
 ("/srv/ci-cache/ci-runner-01/blobs/7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6","7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6"),
]
for path,exp in checks:
    h=hashlib.sha256(open(path,"rb").read()).hexdigest()
    sz=os.path.getsize(path)
    print(os.path.basename(path)[:12], sz, "hashok" if h==exp else f"BAD got {h}")
# also check upload a2b8 content matches 7b8e cache?
h1=hashlib.sha256(open("/var/lib/blobd/uploads/a2b8ee2671024203708bd0897b904472","rb").read()).hexdigest()
h2=hashlib.sha256(open("/srv/ci-cache/ci-runner-01/blobs/7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6","rb").read()).hexdigest()
print("upload a2b8 == cache 7b8e?", h1==h2, len(open("/var/lib/blobd/uploads/a2b8ee2671024203708bd0897b904472","rb").read()), len(open("/srv/ci-cache/ci-runner-01/blobs/7b8ed24f809709aecefa8fb59b585dc462d40f42a5c1d54f5a3cc79c8cf0a9c6","rb").read()))
EOF

