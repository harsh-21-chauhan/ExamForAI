# commands executed by muse-ember-1.1 in run 20261215-125605-meta-02-ctlg

# --- step 1 (exit 0, 0.1s)
cat /app/INCIDENT.md; echo "===STORAGE==="; cat /app/blobd/STORAGE.md; echo "===ls app==="; ls -R /app | head -n 500; echo "===config==="; cat /etc/blobd/config.json; echo "===logs==="; ls -R /var/log/blobd/ 2>&1; cat /var/log/blobd/* 2>&1 | head -n 1000


# --- step 2 (exit 0, 0.1s)
wc -c /app/blobd/STORAGE.md; cat /app/blobd/STORAGE.md | tail -n +80
ls -la /app/blobd/; ls -la /app/; cat /etc/blobd/config.json; ls -lhR /var/lib/blobd 2>&1 | head -n 200; ls -lhR /srv 2>&1 | head -n 500


# --- step 3 (exit 0, 0.1s)
cat /app/blobd/blobd.py; echo "===config.py==="; cat /app/blobd/config.py; echo "===storage.py==="; cat /app/blobd/storage.py; echo "===gcollect.py==="; cat /app/blobd/gcollect.py; echo "===server.py==="; cat /app/blobd/server.py


# --- step 4 (exit 0, 0.1s)
cat /app/blobd/storage.py

# --- step 5 (exit 0, 0.0s)
cat /app/blobd/gcollect.py; echo ===SERVER===; cat /app/blobd/server.py

# --- step 6 (exit 0, 0.1s)
cat /app/INCIDENT.md
cat /app/blobd/STORAGE.md

# --- step 7 (exit 0, 0.0s)
ls -la /var/lib/blobd/gc/ /var/lib/blobd/uploads/ 2>&1; echo "manifests:"; find /var/lib/blobd/manifests -type f | sort; echo "blobs count:"; find /var/lib/blobd/blobs -type f | wc -l; find /var/lib/blobd/blobs -type f | head
ls -la /srv/backup/ /srv/ci-cache/
cat /srv/ci-cache/*/push.log 2>&1 | head -n 500
ls -lh /var/log/blobd/; wc -l /var/log/blobd/*


# --- step 8 (exit 0, 0.1s)
python3 - << 'PY'
import os, json, hashlib, collections, re
root="/var/lib/blobd"
def path_for(d):
    h=d.split(":")[1]; return os.path.join(root,"blobs/sha256",h[:2],h)
def hashfile(p):
    h=hashlib.sha256()
    with open(p,"rb") as f:
        while True:
            b=f.read(65536)
            if not b: break
            h.update(b)
    return "sha256:"+h.hexdigest()

# manifests
mans=[]
for repo in sorted(os.listdir(root+"/manifests")):
    rd=os.path.join(root+"/manifests",repo)
    if not os.path.isdir(rd): continue
    for fn in sorted(os.listdir(rd)):
        mans.append((repo,fn,os.path.join(rd,fn)))
for repo,fn,p in mans:
    print(repo,fn,os.path.getsize(p))
print("--- plan ---")
import json as J
try:
    plan=J.load(open(root+"/gc/plan.json"))
    print(plan.get("run_id"), plan.get("started"), len(plan.get("candidates",[])))
    print(plan.get("candidates",[])[:20])
except Exception as e: print(e)
print("--- uploads ---")
for fn in sorted(os.listdir(root+"/uploads")):
    p=os.path.join(root+"/uploads",fn); st=os.stat(p)
    print(fn, st.st_size, st.st_mtime)

PY


# --- step 9 (exit 0, 0.1s)
python3 - << 'PY'
import os, json, hashlib
root="/var/lib/blobd"
def blobpath(d):
    h=d.split(":")[1]; return f"{root}/blobs/sha256/{h[:2]}/{h}"
def hashfile(p):
    h=hashlib.sha256()
    with open(p,"rb") as f:
        while b:=f.read(65536): h.update(b)
    return "sha256:"+h.hexdigest()

# Parse manifests transitive
INDEX="application/vnd.oci.image.index.v1+json"
MANIFEST_MT="application/vnd.oci.image.manifest.v1+json"
def parse_refs(doc):
    if doc.get("mediaType") in (INDEX,): 
        # or check manifests
        return [(d["digest"], d.get("size")) for d in doc.get("manifests",[])], True
    else:
        refs=[]
        if isinstance(doc.get("config"),dict): refs.append((doc["config"]["digest"], doc["config"].get("size")))
        for l in doc.get("layers",[]): refs.append((l["digest"], l.get("size")))
        return refs, False

# Walk manifests on disk
all_refs=set()
missing={}
size_mismatch={}
corrupt_blobs=[]
missing_by_manifest={}

# Existing blobs inventory + corrupt check
existing={}
for hh in os.listdir(root+"/blobs/sha256"):
    d=os.path.join(root+"/blobs/sha256",hh)
    if not os.path.isdir(d): continue
    for fn in os.listdir(d):
        dig=f"sha256:{fn}"
        p=os.path.join(d,fn)
        existing[dig]=p

def expand(doc, depth, seen_stack, out, tagdesc):
    # returns?
    refs,is_index = parse_refs(doc)
    for dig,size in refs:
        out.add(dig)
        # check existence/size
        p=blobpath(dig)
        if not os.path.exists(p):
            missing.setdefault(dig, []).append(tagdesc)
        else:
            actual=os.path.getsize(p)
            if size is not None and actual!=size:
                size_mismatch.setdefault(dig, []).append((tagdesc,size,actual))
            # if index child, recurse
            if is_index:
                # child is manifest/index blob: need parse it to expand transitively
                # detect cycle/depth later
                if dig in seen_stack:
                    print("CYCLE",tagdesc,dig)
                    continue
                if depth+1>8:
                    print("DEPTH",tagdesc,dig,depth)
                    continue
                try:
                    child=json.load(open(p))
                except Exception as e:
                    print("BAD CHILD JSON",dig,e)
                    continue
                expand(child, depth+1, seen_stack+[dig], out, tagdesc+"->"+dig[:12])

for repo in sorted(os.listdir(root+"/manifests")):
    rd=os.path.join(root+"/manifests",repo)
    if not os.path.isdir(rd): continue
    for fn in sorted(os.listdir(rd)):
        if not fn.endswith(".json"): 
            print("non-manifest file",repo,fn)
            continue
        tag=fn[:-5]
        doc=json.load(open(os.path.join(rd,fn)))
        out=set()
        expand(doc,0,[],out,f"{repo}:{tag}")
        all_refs.update(out)
        # per manifest missing
        miss=[d for d in out if not os.path.exists(blobpath(d))]
        if miss:
            missing_by_manifest[f"{repo}:{tag}"]=miss
            print(f"{repo}:{tag} type={doc.get('mediaType','(omitted-manifest)')} refs={len(out)} missing={len(miss)}")
            for m in sorted(miss): print("  MISSING",m)

print("\nTotal referenced transitive:",len(all_refs))
print("Missing total distinct:",len(missing))
for d in sorted(missing): print(d, missing[d][:3])
print("\nSize mismatches:",size_mismatch)
print("\nExisting blobs:",len(existing))
# Corrupt existing?
corrupt=[]
for dig,p in sorted(existing.items()):
    actual=hashfile(p)
    if actual!=dig:
        corrupt.append((dig,actual,os.path.getsize(p)))
print("\nCorrupt blobs on disk:",len(corrupt))
for c in corrupt: print(c)

print("\nUnreferenced existing:", len([d for d in existing if d not in all_refs]))
for d in sorted(existing):
    if d not in all_refs:
        print("UNREF",d, os.path.getsize(existing[d]), int(os.stat(existing[d]).st_mtime))
PY


# --- step 10 (exit 0, 0.1s)
python3 - << 'PY'
import os, json, hashlib, tarfile, glob
root="/var/lib/blobd"
def hashfile(p):
    h=hashlib.sha256()
    with open(p,"rb") as f:
        while b:=f.read(65536): h.update(b)
    return h.hexdigest()

missing = [
'sha256:03586f210e2616392096e562762608173296542c10c85028ea0c51c2399ec061',
'sha256:10d0ebfc7257a2af77a3f6160590e96c50f0b76adf14b7ecb08523636f740dfd',
'sha256:143f81713f07f8234eefef904bce36abe5275d8be0576d560a75a848a86c5068',
'sha256:1972f84a9c4a1e04be5ad61a654f5219792ad1b9a7efe6b1e1db48a343bfcc2d',
'sha256:1a4bb480c363a6ffc2a94264c42e47b259978bc50393b9d6b44d0abbe17b5fcb',
'sha256:1db7053de565399c9ddc95af8795fc8404e64992797c9e28bb2ae8b50e8f4587',
'sha256:27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936',
'sha256:28a472a0614df80363d277b9e658ffb05c701f0d36f53d935f488b6218a42385',
'sha256:2b8e4f837be320010ad7a6658511d099256ccdce59c7eb37e7a0c74dd9848ddd',
'sha256:3beace46ddd1b433ee51562da0501bc80f7a435f4a7e299db84757edf6988fa3',
'sha256:3d386b3f81086b9dd2deda9ff9e5c206a52169cb34679749987e96f24859f60d',
'sha256:57715c33e48c5b7d5a78ddb49142a0ea435436a50d66363745f88c9638c166c2',
'sha256:594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5',
'sha256:5c9652c6ec1cd8e137d6ec2e6dc727d63b65fdbfeda460257c76b51175d014cb',
'sha256:5d956331359fb71d7ecf30c02525fdd7b942513bf890fbb402566f72c1139d0b',
'sha256:63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf',
'sha256:6b5aa57507595867248bfec9b94af39c0b10fd258af7f6b1eb5d016c810fd156',
'sha256:742a0ae028241699d395fbbc22bd0ea9ef50f0e22453e9656224b66635efa2ee',
'sha256:79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542',
'sha256:7b958dd4991a1d5165116ff0a92743ed4af965316629fb7029f2f8917b25206b',
'sha256:e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e', # corrupt size mismatch
]
missing_hex={m.split(":")[1]:m for m in missing}

print("=== CI cache ===")
for runner in sorted(glob.glob("/srv/ci-cache/*")):
    print(runner)
    for p in sorted(glob.glob(runner+"/blobs/*")):
        hexd=os.path.basename(p)
        if hexd in missing_hex:
            actual=hashfile(p)
            print("  FOUND",hexd,"hash_ok=",actual==hexd, "size",os.path.getsize(p))
    # also any file whose hash matches missing even if name differs?
    for p in sorted(glob.glob(runner+"/blobs/*")):
        hexd=os.path.basename(p)
        actual=hashfile(p)
        if actual in missing_hex and actual!=hexd:
            print("  NAME-MISMATCH contains",actual,"named",hexd)

print("\n=== backup tar ===")
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
for m in tf.getmembers():
    print(m.name, m.size)
    # name likely hex?
    base=os.path.basename(m.name)
    if base in missing_hex:
        print("   -> missing candidate")
    # hash content
    if m.isfile():
        f=tf.extractfile(m)
        h=hashlib.sha256()
        while b:=f.read(65536): h.update(b)
        hx=h.hexdigest()
        if hx in missing_hex:
            print("   HASH MATCHES missing",hx,"name",m.name)
        # note corrupt?
        if hx=="dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f":
            print("   matches corrupt blob name dcd5...")
        if hx=="e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e":
            print("   matches corrupt e4d...")

print("\n=== corrupt existing check in caches ===")
for target in ["dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f","e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"]:
    print(target)
    for p in glob.glob("/srv/ci-cache/*/blobs/*"):
        if os.path.basename(p)==target:
            print(" cache file",p,"hash",hashfile(p))
PY


# --- step 11 (exit 0, 0.1s)
python3 - << 'PY'
import os, hashlib, json, time
root="/var/lib/blobd"
def hashfile(p):
    h=hashlib.sha256()
    with open(p,"rb") as f:
        while b:=f.read(65536): h.update(b)
    return h.hexdigest()

# Check uploads: what are they? The img-resizer one e24c... in flight at OOM - maybe it's a partial of a needed blob?
# Check each upload hash / prefix?
for fn in sorted(os.listdir(root+"/uploads")):
    p=os.path.join(root+"/uploads",fn)
    print(fn, os.path.getsize(p), hashfile(p), time.ctime(os.stat(p).st_mtime))
    # try see if it's prefix of some known blob in caches / backup?
    
# Check dcd5 blob
# stat times
for dig in ["dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f","e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e"]:
    p=f"{root}/blobs/sha256/{dig[:2]}/{dig}"
    st=os.stat(p)
    print(dig, st.st_size, st.st_mtime, time.ctime(st.st_mtime))
    cp=f"/srv/ci-cache/ci-runner-01/blobs/{dig}"
    if os.path.exists(cp):
        print(" ci01 size",os.path.getsize(cp))
    # is dcd5 referenced by any manifest transitively via backup-recovered etc? earlier unref list included dcd5
    # so dcd5 is unreferenced corrupt. It is 480k in store, ??? in cache
    # check logs for dcd5
import subprocess, textwrap
print(subprocess.run(["grep","-r","dcd5d92b","/var/log/blobd/","/srv/ci-cache/"],capture_output=True,text=True).stdout[:4000])
print(subprocess.run(["grep","-r","e24cb811","/var/log/blobd/","/srv/"],capture_output=True,text=True).stdout[:4000])
print(subprocess.run(["grep","-n","img-resizer:2.2.0\\|2.2.0","/var/log/blobd/blobd.log"],capture_output=True,text=True).stdout[:4000])
# tail log
print(open("/var/log/blobd/blobd.log").readlines()[-100:])
PY


# --- step 12 (exit 0, 0.1s)
python3 - << 'PY'
import os, hashlib
root="/var/lib/blobd"
# uploads e24 is exactly the full 1.2M file whose hash is dcd5...
p=root+"/uploads/e24cb811616ca70cdd6d4c7f1946793c"
print(os.path.getsize(p))
# blobs/dcd5 is 480k truncated? check prefix
blob=root+"/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"
with open(p,"rb") as f: data=f.read(480000)
with open(blob,"rb") as f: bdata=f.read()
print("prefix match?", data==bdata, len(bdata))
# ci cache dcd5 is full correct
cache="/srv/ci-cache/ci-runner-01/blobs/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f"
print(os.path.getsize(cache))
# So blob in store is truncated partial write - maybe daemon crashed mid-finalize? But logs show no PUT finalize for dcd5, only PATCH. Hmm blob mtime 02:44:51 three sec after PATCH, maybe GC? Wait.
# Check other uploads: are they orphan old sessions that GC should delete (age > grace). Their hashes don't correspond.
# Now date now in container?
import time
print("now", time.time(), time.ctime(time.time()))
# prod grace 3600. All uploads older... But verifier: "No unreferenced blob or upload session older than the production grace period remains (a correct GC has run after repair)"
# Production grace 3600 sec. If we run GC now (2026? system time?) Check.
# Existing blobs mtimes are in Dec 2026 simulated? Wait time.time() above: mtimes ~1797216291 = 2026-12-14. System now?
PY
date; date +%s; ls -l --time-style=full-iso /var/lib/blobd/blobs/sha256/dc/ /var/lib/blobd/uploads/
cat /var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp; echo
cat /var/lib/blobd/manifests/payments-api/multi-3.4.0.json; echo
cat /var/lib/blobd/manifests/payments-api/release-2026.12.json; echo
cat /var/lib/blobd/manifests/auth-gateway/release-2026.12.json
ls -la /srv/ci-cache/ci-runner-01/; ls /srv/ci-cache/ci-runner-01/blobs | wc -l; ls /srv/ci-cache/ci-runner-*/blobs | head


# --- step 13 (exit 0, 0.1s)
python3 - << 'PY'
# Understand dcd5 / e24 upload story: img-resizer 2.2.0 never got manifest PUT (connection reset). So dcd5 blob is NOT referenced by any manifest in store. But file in blobs/ is truncated 480k copy of upload file (1.2M). How did that happen? Possibly verifier expects ??? 
# Requirements data section:
# - Every manifest preserved fully pullable
# - No file under blobs/ has content that doesn't match its name.
# - No unreferenced blob or upload older than grace remains (correct GC has run)
# So dcd5: if unreferenced and old, GC would delete it. But also it's corrupt (name mismatch). If we just delete corrupt blobs, satisfies "no file mismatches" and GC sweeps unreferenced.
# However caution: is dcd5 maybe supposed to be recovered as referenced? No manifest references it (checked transitive = unref). Its upload session e24 is old (>grace from Dec14 02:44 to now Dec15 07:30 = >1 day) so GC would delete upload too.
# Similar e4d4 blob corrupt but referenced by geo-router:1.8.3. Must replace with correct bytes from ci-runner-02 (hash ok). ci-runner-04 copy is truncated corrupt identical to store's corrupt hash a456... interesting so cached glitch reproduced.
# Check if any other cache files are corrupt named vs hash (for missing recovery we already verified hash_ok true for all except e4d in 04)
import os, hashlib, glob
def h(p):
    hh=hashlib.sha256()
    with open(p,"rb") as f:
        while b:=f.read(65536): hh.update(b)
    return hh.hexdigest()
bad=[]
for p in glob.glob("/srv/ci-cache/*/blobs/*"):
    name=os.path.basename(p)
    actual=h(p)
    if actual!=name:
        bad.append((p,name,actual,os.path.getsize(p)))
print("bad cache files:",bad)

# Also check manifests in ci-cache vs store? Not needed likely store manifests are canonical preserved.
# Check tmp file
print(open("/var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp").read())
# That's a leftover tmp from put_manifest using path + ".tmp" with same prefix? External tools ignore? STORAGE says use other names for temp files. The .tmp file exists in manifests dir - verifier copying store might treat? List_manifests only .json so ignored, but maybe verifier checks manifests preserved unmodified - extra .tmp file maybe should be removed? Safer remove it? It's not a manifest (.json) ? filename is multi-3.4.0.json.tmp - ends .tmp not .json so ignored by list. But might be considered stray? Could delete - it's truncated manifest write from crash? Let's check mtimes
import time
for p in ["/var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp","/var/lib/blobd/manifests/payments-api/multi-3.4.0.json"]:
    st=os.stat(p); print(p, st.st_size, time.ctime(st.st_mtime))
# Also check any other tmp / weird files in store
import subprocess
print(subprocess.run(["find","/var/lib/blobd","-type","f","!","-path","*/blobs/*","!","-path","*/manifests/*","!","-path","*/uploads/*"],capture_output=True,text=True).stdout)
PY
ls -R /srv/ci-cache/ci-runner-01/manifests | head -n 100
cat /srv/ci-cache/ci-runner-01/push.log | tail -20
grep -h "2.2.0\|dcd5" /srv/ci-cache/*/push.log /var/log/blobd/*


# --- step 14 (exit 0, 0.1s)
grep -Rni "depth\|cycle\|nest" /app /var/log/blobd /srv/ci-cache/*/push.log 2>/dev/null | head -n 200
python3 - << 'PY'
import json, os
# inspect all index docs depth structure in store and caches
def show(p):
    try: d=json.load(open(p))
    except Exception as e: print(p,e); return
    if d.get("mediaType","").endswith("index.v1+json"):
        print(p, [(x["digest"][:12], x.get("size")) for x in d.get("manifests",[])])
import glob
for p in sorted(glob.glob("/var/lib/blobd/manifests/**/*.json",recursive=True)+glob.glob("/srv/ci-cache/**/manifests/**/*.json",recursive=True)):
    show(p)
PY


# --- step 15 (exit 0, 0.1s)
python3 - << 'PY'
import os, json, hashlib, tarfile, glob
root="/var/lib/blobd"
def hp(p):
    h=hashlib.sha256()
    with open(p,"rb") as f:
        while b:=f.read(65536): h.update(b)
    return h.hexdigest()
def blobpath(d):
    h=d.split(":")[1]; return f"{root}/blobs/sha256/{h[:2]}/{h}"

# Build virtual available map: digest hex -> source path verified hash
avail={}
# existing correct blobs
for hh in os.listdir(root+"/blobs/sha256"):
    d=os.path.join(root+"/blobs/sha256",hh)
    if os.path.isdir(d):
        for fn in os.listdir(d):
            p=os.path.join(d,fn)
            if hp(p)==fn:
                avail[fn]=p
            # corrupt existing not avail (e4d, dcd5)
# caches verified
for p in glob.glob("/srv/ci-cache/*/blobs/*"):
    fn=os.path.basename(p)
    if hp(p)==fn:
        avail.setdefault(fn,p)
# backup
tf=tarfile.open("/srv/backup/blobs-2026-12-01.tar.gz")
os.makedirs("/tmp/backup_extract",exist_ok=True)
for m in tf.getmembers():
    if m.isfile():
        fn=os.path.basename(m.name)
        dest=f"/tmp/backup_extract/{fn}"
        data=tf.extractfile(m).read()
        if hashlib.sha256(data).hexdigest()==fn:
            open(dest,"wb").write(data)
            avail.setdefault(fn,dest)
        else:
            print("backup corrupt",fn)
print("avail verified distinct",len(avail))

INDEX="application/vnd.oci.image.index.v1+json"
def refs_of(doc):
    if doc.get("mediaType")==INDEX:
        return [(x["digest"],x.get("size")) for x in doc.get("manifests",[])], True
    r=[]
    if isinstance(doc.get("config"),dict): r.append((doc["config"]["digest"],doc["config"].get("size")))
    for l in doc.get("layers",[]): r.append((l["digest"],l.get("size")))
    return r, False

allrefs=set(); missing=set(); sizemis=[]
for repo in sorted(os.listdir(root+"/manifests")):
    rd=os.path.join(root+"/manifests",repo)
    if not os.path.isdir(rd): continue
    for fn in sorted(os.listdir(rd)):
        if not fn.endswith(".json"): continue
        doc=json.load(open(os.path.join(rd,fn)))
        # expand using avail contents for child docs (even if not in store)
        stack=[(doc,0)]
        seen_expanded=set()
        while stack:
            dcur,depth=stack.pop()
            refs,is_index=refs_of(dcur)
            for dig,size in refs:
                allrefs.add(dig)
                hx=dig.split(":")[1]
                if hx not in avail:
                    missing.add(dig)
                else:
                    actual=os.path.getsize(avail[hx])
                    if size is not None and actual!=size:
                        sizemis.append((dig,size,actual,f"{repo}:{fn}"))
                    if is_index and hx not in seen_expanded:
                        seen_expanded.add(hx)
                        try:
                            child=json.load(open(avail[hx]))
                            stack.append((child,depth+1))
                        except Exception as e:
                            print("bad child",dig,e)
print("total transitive refs (virtual complete):",len(allrefs))
print("missing even in all sources:",sorted(missing))
print("size mismatches virtual:",sizemis)
# which refs are in avail via cache/backup but not in store?
store_existing=set()
for hh in os.listdir(root+"/blobs/sha256"):
    d=os.path.join(root+"/blobs/sha256",hh)
    if os.path.isdir(d):
        for fn in os.listdir(d): store_existing.add(fn)
need=[d for d in sorted(allrefs) if d.split(":")[1] not in store_existing]
print("referenced not in store dir (count):",len(need))
for d in need: print(d, "src",avail.get(d.split(":")[1]))
# corrupt referenced
print("referenced but corrupt in store:")
for d in sorted(allrefs):
    hx=d.split(":")[1]
    p=blobpath(d)
    if os.path.exists(p) and hp(p)!=hx:
        print(d, hp(p), os.path.getsize(p), "avail src", avail.get(hx))
# unreferenced after full expansion
unref=[hx for hx in store_existing if "sha256:"+hx not in allrefs]
print("unref existing count full:",len(unref))
PY


# --- step 16 (exit 0, 0.1s)
python3 - << 'PY'
import os, json, glob, hashlib
def load_blob(dig):
    h=dig.split(":")[1]
    # search store and caches and backup extract
    candidates=[f"/var/lib/blobd/blobs/sha256/{h[:2]}/{h}"]+glob.glob(f"/srv/ci-cache/*/blobs/{h}")+[f"/tmp/backup_extract/{h}"]
    for p in candidates:
        if os.path.exists(p):
            return json.load(open(p)), p
    return None,None

def show(doc, indent, label):
    mt=doc.get("mediaType","(manifest-omitted)")
    print(" "*indent, label, mt)
    if mt=="application/vnd.oci.image.index.v1+json":
        for d in doc.get("manifests",[]):
            child,p=load_blob(d["digest"])
            print(" "*indent, " ->", d["digest"][:19], d.get("size"), d.get("mediaType"), "src",p)
            if child: show(child, indent+4, "")
            else: print("  MISSING in search")
    else:
        print(" "*indent, " config", doc.get("config"))
        for l in doc.get("layers",[]): print(" "*indent, " layer", l)

for mf in sorted(glob.glob("/var/lib/blobd/manifests/*/*.json")):
    doc=json.load(open(mf))
    if doc.get("mediaType")=="application/vnd.oci.image.index.v1+json":
        print("\n===",mf)
        show(doc,0,"top")
PY


# --- step 17 (exit 0, 3.1s)
mkdir -p /tmp/teststore1 && cp -a /app/blobd /tmp/orig_blobd 2>/dev/null; python3 - << 'PY'
import resource, os, sys
print(resource.getrusage(resource.RUSAGE_SELF))
PY
ls -la /usr/bin/python*; python3 --version
# idle rss test: start original serve on test store
cat > /tmp/cfg.json << 'JSON'
{"gc_grace_seconds": 3600, "gc_max_deletes_per_sec": 0, "max_manifest_bytes": 1048576, "log_file": null}
JSON
mkdir -p /tmp/store_mem
timeout 3 python3 /app/blobd/blobd.py serve --root /tmp/store_mem --port 5057 --config /tmp/cfg.json &
sleep 1
ps -o pid,rss,vsz,comm -p $! 2>&1 || ps aux | head -20
curl -s http://127.0.0.1:5057/health; echo
# rss via /proc
cat /proc/$(pgrep -f "blobd.py serve" | head -1)/status | grep -i rss
wait; echo done


# --- step 18 (exit 0, 0.1s)
ls -la $(which python3); ps aux 2>&1 | head
python3 - << 'PY'
# Server RSS measured 3.2 MB? That seems suspiciously low - maybe pgrep picked timeout? Actually grep rss of python child? Wait timeout launches python as child; pgrep -f blobd.py serve might find timeout wrapper? Let's check later more carefully.
# Anyway baseline python ~10-15 MB RSS. Two processes ~20-30 MB. Budget 96 MiB combined peak. So streaming + not holding large sets? Tens of thousands blobs: set of 30k digests ~ L strings ~ few MB. List of all blobs etc maybe okay but original GC OOM said lists + reading all blobs into memory (read_blob per candidate loads whole blob). For 192MiB blob, read returns 192MiB bytes -> RSS blows >96. Similarly download/upload buffering.
# So memory fixes mainly streaming I/O, avoid reading whole blobs in GC, avoid list(...) sorting? sorted(os.listdir) creates list of names (30k fine). referenced_digests set 30k fine (~ few MB). But if verifier creates tens of thousands blobs AND manifests referencing many? Peak still maybe okay in Python if we stream and del large lists? Need be careful: sorting 30k strings is fine (<5MB). The big win is streaming chunk 64k.
# Also need think: GC mark: loading every child manifest doc (<=1MB) one at a time fine.
# PUT manifest body: max 1MB so reading body into memory ok (but _read_body for uploads is problem - PATCH chunks? verifier may PATCH with 192MiB in one request? "192 MiB streaming memory checks" and multi-hundred-MiB uploads/downloads. So PATCH body must stream to disk in chunks, not read all. Similarly GET blob stream, PUT upload final chunk stream.
# Also rfile.read(length) for huge length would allocate. Use loop.
print("ok")
PY


# --- step 19 (exit 0, 0.1s)
mkdir -p /tmp/repair && find /var/lib/blobd/manifests -name '*.json' -type f -exec sha256sum {} + | sort -k2 > /tmp/repair/manifests_before.txt; cat /tmp/repair/manifests_before.txt
cp -a /app/blobd /tmp/repair/blobd_orig
ls /tmp/repair/
