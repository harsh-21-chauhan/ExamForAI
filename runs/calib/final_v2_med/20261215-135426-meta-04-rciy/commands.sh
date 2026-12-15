# commands executed by muse-spark-1.3 in run 20261215-135426-meta-04-rciy

# --- step 1 (exit 0, 0.1s)
cat /app/INCIDENT.md; echo "====="; cat /app/blobd/STORAGE.md


# --- step 2 (exit 0, 0.1s)
ls -R /app/blobd; echo "====="; cat /etc/blobd/config.json; echo "====="; ls -la /var/lib/blobd/ 2>&1 | head -n 50; echo "====="; ls /srv/ci-cache/ 2>&1; ls /srv/backup/ 2>&1


# --- step 3 (exit 0, 0.0s)
cat /app/blobd/blobd.py; echo "=====CONFIG====="; cat /app/blobd/config.py


# --- step 4 (exit 0, 0.1s)
cat /app/blobd/storage.py


# --- step 5 (exit 0, 0.0s)
cat /app/blobd/server.py


# --- step 6 (exit 0, 0.1s)
cat /app/blobd/gcollect.py


# --- step 7 (exit 0, 0.0s)
ls -la /var/lib/blobd/manifests/ | head -n 30
echo "---repos/tags---"
find /var/lib/blobd/manifests -type f | head -n 50
echo "---gc---"
ls -la /var/lib/blobd/gc/ 2>&1
echo "---uploads---"
ls -la /var/lib/blobd/uploads/ 2>&1 | head -n 50
echo "---blobs count---"
find /var/lib/blobd/blobs -type f | wc -l
du -sh /var/lib/blobd 2>&1
echo "---logs tail---"
tail -n 100 /var/log/blobd/blobd.log 2>&1 | head -n 120


# --- step 8 (exit 0, 0.1s)
cat /var/lib/blobd/gc/plan.json | python3 -c "import json,sys; d=json.load(open('/var/lib/blobd/gc/plan.json')); print('run',d.get('run_id'),'started',d.get('started')); print('candidates',len(d.get('candidates',[]))); print(d.get('candidates')[:10])"
echo "---"
ls -la /var/log/blobd/
cat /var/log/blobd/blobd.log.1 2>&1 | head -n 200


# --- step 9 (exit 0, 0.1s)
ls -R /srv/ci-cache | head -n 100
echo "==="
for d in /srv/ci-cache/*; do echo "--- $d ---"; ls -la "$d" | head -n 30; done


# --- step 10 (exit 0, 0.1s)
for f in /srv/ci-cache/*/push.log; do echo "===== $f ====="; cat "$f"; echo; done


# --- step 11 (exit 0, 0.2s)
python3 - <<'EOF'
import glob
for f in sorted(glob.glob('/srv/ci-cache/*/push.log')):
    print("=== ", f)
    for line in open(f):
        import json
        d=json.loads(line)
        print(d['ts'], d['repo']+':'+d['tag'], 'up:',len(d.get('uploaded',[])), 'skip:',len(d.get('skipped',[])))
EOF
echo "==== runner manifests ===="
ls -R /srv/ci-cache/*/manifests | head -n 120
echo "==== blob counts per runner ===="
for d in /srv/ci-cache/*; do echo -n "$d: "; ls "$d/blobs" | wc -l; done
echo "==== backup ===="
tar tzf /srv/backup/blobs-2026-12-01.tar.gz | head -n 20
tar tzf /srv/backup/blobs-2026-12-01.tar.gz | wc -l


# --- step 12 (exit 0, 0.1s)
python3 - <<'EOF'
import json, os, glob
# look at multi-arch manifests in cache
for f in sorted(glob.glob('/srv/ci-cache/*/manifests/*/*.json')):
    if 'multi' in f or 'release' in f:
        print("=== ", f)
        print(open(f).read()[:2000])
        print()
        break
EOF
echo "==== production manifests list ===="
find /var/lib/blobd/manifests -type f | sort
echo "==== check .tmp ===="
ls -la /var/lib/blobd/manifests/payments-api/
cat /var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp 2>&1 | head -c 2000; echo


# --- step 13 (exit 0, 0.1s)
python3 - <<'EOF'
import json, os, hashlib, glob

# Diagnose production store: for each manifest, check transitive closure
def load_blob(store_root, digest):
    hexd = digest.split(':')[1]
    p = os.path.join(store_root, 'blobs/sha256', hexd[:2], hexd)
    if not os.path.exists(p):
        return None
    return open(p,'rb').read()

def check_manifest(store_root, repo, tag):
    path = os.path.join(store_root, 'manifests', repo, tag+'.json')
    body = open(path,'rb').read()
    doc = json.loads(body)
    issues = []
    # walk DAG
    # use stack
    visited=set()
    stack=[(doc,0)]
    # need to track which digests referenced
    refs=[]
    def walk_doc(d, depth, path_stack):
        mt = d.get('mediaType')
        if depth>8:
            return [('depth', depth)]
        errs=[]
        if mt == 'application/vnd.oci.image.index.v1+json':
            for desc in d.get('manifests',[]):
                dg=desc.get('digest'); sz=desc.get('size')
                blob = load_blob(store_root, dg)
                if blob is None:
                    errs.append(('missing',dg))
                    continue
                if len(blob)!=sz:
                    errs.append(('size-mismatch',dg,len(blob),sz))
                actual='sha256:'+hashlib.sha256(blob).hexdigest()
                if actual!=dg:
                    errs.append(('hash-mismatch',dg,actual))
                # check child is manifest/index?
                try:
                    cdoc=json.loads(blob)
                except: 
                    errs.append(('bad-child-json',dg))
                    continue
                # recurse; cycle detection
                if dg in path_stack:
                    errs.append(('cycle',dg))
                    continue
                errs.extend(walk_doc(cdoc, depth+1, path_stack|{dg}))
            return errs
        else:
            # image manifest
            for desc in [d.get('config')]+list(d.get('layers',[])):
                if not isinstance(desc,dict): 
                    errs.append(('bad-desc',str(desc)[:80]))
                    continue
                dg=desc.get('digest'); sz=desc.get('size')
                blob = load_blob(store_root, dg)
                if blob is None:
                    errs.append(('missing',dg))
                    continue
                if len(blob)!=sz:
                    errs.append(('size-mismatch',dg,len(blob),sz))
                actual='sha256:'+hashlib.sha256(blob).hexdigest()
                if actual!=dg:
                    errs.append(('hash-mismatch',dg,actual))
            return errs
    errs = walk_doc(doc, 0, set())
    return errs, doc

store='/var/lib/blobd'
for repo in sorted(os.listdir(os.path.join(store,'manifests'))):
    rdir=os.path.join(store,'manifests',repo)
    if not os.path.isdir(rdir): continue
    for name in sorted(os.listdir(rdir)):
        if not name.endswith('.json') or name.endswith('.tmp'): continue
        if '.tmp' in name: continue
        tag=name[:-5]
        # skip the .tmp file
        errs,doc=json.loads(open(os.path.join(rdir,name)).read()),None
        errs2,doc2=check_manifest(store,repo,tag)
        mt=doc2.get('mediaType','(none)')
        if errs2:
            print(f"{repo}:{tag} mt={mt} ISSUES: {errs2[:6]}")
        #else:
        #    print(f"{repo}:{tag} OK mt={mt}")
EOF


# --- step 14 (exit 0, 0.1s)
python3 - <<'EOF'
import os, hashlib, glob, json
# Check for corrupted blobs (hash mismatch) in production
store='/var/lib/blobd'
bad=[]
for prefix in os.listdir(os.path.join(store,'blobs/sha256')):
    pdir=os.path.join(store,'blobs/sha256',prefix)
    if not os.path.isdir(pdir): continue
    for name in os.listdir(pdir):
        p=os.path.join(pdir,name)
        if len(name)!=64: 
            print("weird name",p); continue
        data=open(p,'rb').read()
        actual=hashlib.sha256(data).hexdigest()
        if actual!=name:
            bad.append((p, len(data), actual))
            print(f"CORRUPT {p} size={len(data)} actual={actual}")
print(f"total corrupt: {len(bad)}")
# Also check all blobs count
EOF
echo "=== uploads mtimes ==="
ls -la --time-style=full-iso /var/lib/blobd/uploads/
stat /var/lib/blobd/uploads/* 2>&1 | head -n 40
echo "=== blob mtimes sample ==="
find /var/lib/blobd/blobs -type f -printf "%T@ %p\n" | sort -n | head -n 20
find /var/lib/blobd/blobs -type f -printf "%T@ %p\n" | sort -n | tail -n 20


# --- step 15 (exit 0, 0.1s)
python3 - <<'EOF'
import os, json, hashlib, tarfile, glob

# Understand the data recovery problem more deeply.
# List all referenced digests according to current prod manifests (transitive)
# then find where each missing/corrupt blob can be recovered from.

def load_blob_bytes(path):
    return open(path,'rb').read()

# Build index of ci-cache blobs: hex -> path
cache_index={}
for runner in glob.glob('/srv/ci-cache/*'):
    bdir=os.path.join(runner,'blobs')
    for name in os.listdir(bdir):
        p=os.path.join(bdir,name)
        cache_index[name]=p

# Extract backup list
import tarfile
tf=tarfile.open('/srv/backup/blobs-2026-12-01.tar.gz')
backup_names=set()
for m in tf.getmembers():
    # blobs/sha256/xx/hex
    parts=m.name.split('/')
    if len(parts)==4:
        backup_names.add(parts[3])
print("backup blobs:", len(backup_names))

# For each issue found earlier, check recoverability
issues = {
 'billing-worker:4.9.0': ['79a011298ac63715827a932a8246670f52d6dd533d119917abced150b0422542'],
 'search-indexer:5.1.0': ['3beace46ddd1b433ee51562da0501bc80f7a435f4a7e299db84757edf6988fa3'],
 'geo-router:1.8.3-corrupt': ['e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e'],
 'dc-corrupt': ['dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f'],
}
for k,v in issues.items():
    for hx in v:
        in_cache = hx in cache_index
        in_backup = hx in backup_names
        print(k,hx[:12], 'cache=',in_cache,'backup=',in_backup)
        if in_cache:
            p=cache_index[hx]
            data=open(p,'rb').read()
            print('  cache file size',len(data),'hash-ok?',hashlib.sha256(data).hexdigest()==hx)

# Now check ALL transitive missing: enumerate full closure needed
import json
store='/var/lib/blobd'
def blob_path_for(store, digest):
    hx=digest.split(':')[1]
    return os.path.join(store,'blobs/sha256',hx[:2],hx)

def get_all_needed():
    needed={}  # digest -> size claimed
    # need to parse manifests including indexes transitively
    # first collect top-level docs
    todo=[]
    for repo in os.listdir(os.path.join(store,'manifests')):
        rdir=os.path.join(store,'manifests',repo)
        if not os.path.isdir(rdir): continue
        for name in os.listdir(rdir):
            if not name.endswith('.json') or '.tmp' in name: continue
            tag=name[:-5]
            body=open(os.path.join(rdir,name),'rb').read()
            doc=json.loads(body)
            todo.append((doc,0))
            # also direct manifest doc itself? no
    seen_blobs=set()
    # BFS over child blobs that are manifests
    # We need to read child blobs from store OR cache? For enumeration use claimed digests recursively reading from wherever available (store/cache)
    # First just enumerate claimed digests from top-level docs without resolving children missing in store: need child docs from cache if missing in store
    # Let's collect by reading child docs preferring store then cache
    def read_blob_any(digest):
        p=blob_path_for(store,digest)
        if os.path.exists(p):
            return open(p,'rb').read()
        hx=digest.split(':')[1]
        if hx in cache_index:
            return open(cache_index[hx],'rb').read()
        return None
    stack=[]
    for repo in os.listdir(os.path.join(store,'manifests')):
        rdir=os.path.join(store,'manifests',repo)
        if not os.path.isdir(rdir): continue
        for name in os.listdir(rdir):
            if not name.endswith('.json') or '.tmp' in name: continue
            body=open(os.path.join(rdir,name),'rb').read()
            stack.append((json.loads(body),0,set()))
    all_claimed={}
    visited_child=set()
    while stack:
        doc,depth,path = stack.pop()
        mt=doc.get('mediaType')
        if mt=='application/vnd.oci.image.index.v1+json':
            for desc in doc.get('manifests',[]):
                dg=desc.get('digest'); sz=desc.get('size')
                all_claimed[dg]=sz
                if dg in visited_child: continue
                visited_child.add(dg)
                child_data=read_blob_any(dg)
                if child_data is None:
                    continue
                try:
                    cdoc=json.loads(child_data)
                except: continue
                # only recurse if looks like manifest/index
                if isinstance(cdoc,dict) and cdoc.get('schemaVersion')==2:
                    stack.append((cdoc,depth+1,path|{dg}))
        else:
            for desc in [doc.get('config')]+list(doc.get('layers',[]) or []):
                if not isinstance(desc,dict): continue
                dg=desc.get('digest'); sz=desc.get('size')
                all_claimed[dg]=sz
    return all_claimed

claimed=get_all_needed()
print("total claimed digests (transitive):",len(claimed))
missing=[]
corrupt=[]
for dg,sz in claimed.items():
    p=blob_path_for(store,dg)
    if not os.path.exists(p):
        missing.append((dg,sz))
    else:
        data=open(p,'rb').read()
        if hashlib.sha256(data).hexdigest()!=dg.split(':')[1]:
            corrupt.append((dg,sz,len(data)))
        elif len(data)!=sz:
            corrupt.append((dg,sz,len(data),'size-mismatch'))
print("missing:",len(missing))
for dg,sz in missing[:30]:
    hx=dg.split(':')[1]
    print(" MISSING",dg,"size",sz,"in_cache",hx in cache_index,"in_backup",hx in backup_names)
print("corrupt/size-mismatch in store but claimed:",len(corrupt))
for c in corrupt:
    print(" CORRUPT",c, "in_cache",c[0].split(':')[1] in cache_index)
EOF


# --- step 16 (exit 0, 0.1s)
python3 - <<'EOF'
import os, hashlib, json, glob
# check geo-router 1.8.3 details: cache file hash mismatch?
cache_index={}
for runner in glob.glob('/srv/ci-cache/*'):
    for name in os.listdir(os.path.join(runner,'blobs')):
        cache_index.setdefault(name, []).append(os.path.join(runner,'blobs',name))
hx='e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e'
print(cache_index.get(hx))
for p in cache_index.get(hx,[]):
    data=open(p,'rb').read()
    print(p, len(data), hashlib.sha256(data).hexdigest())
    print(data[:500])

# check manifest geo-router 1.8.3 in prod vs cache
for f in glob.glob('/srv/ci-cache/*/manifests/geo-router/1.8.3.json'):
    print("=== cache",f)
    print(open(f).read())
print("=== prod")
print(open('/var/lib/blobd/manifests/geo-router/1.8.3.json').read())

# check runner-04 blobs for that hex - maybe correct version exists elsewhere?
# also check push.log for geo-router 1.8.3
import json as J
for log in glob.glob('/srv/ci-cache/*/push.log'):
    for line in open(log):
        d=J.loads(line)
        if d['repo']=='geo-router' and d['tag']=='1.8.3':
            print(log, d)
EOF


# --- step 17 (exit 0, 0.1s)
python3 - <<'EOF'
# Investigate ci-runner-04 cached bad file vs ci-runner-02 good file
# On-call says ci-runner-04 had disk glitch - verify hashes
import hashlib
for p in ['/srv/ci-cache/ci-runner-02/blobs/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e',
          '/srv/ci-cache/ci-runner-04/blobs/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e',
          '/var/lib/blobd/blobs/sha256/e4/e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e']:
    d=open(p,'rb').read()
    print(p, len(d), hashlib.sha256(d).hexdigest()[:16], 'ok' if hashlib.sha256(d).hexdigest()=='e4d46f8844a3700fd7ef080ac12e9103e463c096d723489f79eeccea90f06b3e' else 'BAD')

# Also check the dcd5... blob: production has corrupt truncated? vs cache?
import os
for p in ['/var/lib/blobd/blobs/sha256/dc/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f']:
    d=open(p,'rb').read()
    print('prod dcd5', len(d), hashlib.sha256(d).hexdigest())
for runner in ['ci-runner-01','ci-runner-02','ci-runner-03','ci-runner-04']:
    import glob
    for f in glob.glob(f'/srv/ci-cache/{runner}/blobs/dcd5*'):
        d=open(f,'rb').read()
        print(runner, len(d), hashlib.sha256(d).hexdigest()[:16], 'ok' if hashlib.sha256(d).hexdigest()=='dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f' else 'BAD')

# What is dcd5? Which manifest references it? Check img-resizer 2.2.0 in-flight upload
# Look at uploads file e24cb8... what is it?
print("upload e24cb8 size:", os.path.getsize('/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c'))
d=open('/var/lib/blobd/uploads/e24cb811616ca70cdd6d4c7f1946793c','rb').read()
print("upload hash:", hashlib.sha256(d).hexdigest())
print("upload head:", d[:200])
# Check ci caches for dcd5: maybe it's the img-resizer layer?
# Search push.log for img-resizer 2.2.0
import json
for log in glob.glob('/srv/ci-cache/*/push.log'):
    for line in open(log):
        dd=json.loads(line)
        if 'img-resizer' in dd['repo']:
            print(log.split('/')[3], dd)
EOF
ls -R /srv/ci-cache/ci-runner-*/blobs | grep -i dcd5
echo "=== check img-resizer manifests in cache ==="
find /srv/ci-cache -name "*.json" | xargs grep -l "img-resizer" 2>/dev/null
find /srv/ci-cache -path "*img-resizer*" | head -n 20
cat /srv/ci-cache/ci-runner-*/manifests/img-resizer/* 2>&1 | head -n 100


# --- step 18 (exit 0, 0.1s)
python3 - <<'EOF'
import os, glob, json, hashlib
# Check what blobs the img-resizer 2.2.0 push was doing - look at server log around 02:44
# The upload e24cb8 has hash dcd5... but the stored blob file dc/dcd5 is corrupt (480k vs 1.2M)
# It seems GC or something truncated it? Actually the stored blob is 480k which is different content.
# Let's see: the upload file is the correct full 1.2M? The stored blob path has different hash -> corrupt file under that name.

# Let's enumerate all missing digests recovery source:
# for 63606... which is missing from cache but in backup
hx='63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf'
import tarfile
tf=tarfile.open('/srv/backup/blobs-2026-12-01.tar.gz')
for m in tf.getmembers():
    if hx in m.name:
        print(m.name, m.size)
        f=tf.extractfile(m)
        data=f.read()
        print(len(data), hashlib.sha256(data).hexdigest()==hx)

# What does 63606... correspond to? Find manifest referencing it
for mf in glob.glob('/srv/ci-cache/*/manifests/*/*.json'):
    txt=open(mf).read()
    if hx[:16] in txt:
        print(mf)

# Check prod manifests referencing 63606
for mf in glob.glob('/var/lib/blobd/manifests/*/*.json'):
    if '.tmp' in mf: continue
    txt=open(mf).read()
    if hx[:16] in txt:
        print("prod",mf)
        print(txt[:1500])
EOF
echo "=== all prod manifests content check for index nesting ==="
python3 - <<'EOF'
import json, glob
for f in sorted(glob.glob('/var/lib/blobd/manifests/*/*.json')):
    if '.tmp' in f: continue
    d=json.load(open(f))
    mt=d.get('mediaType','(none)')
    if 'index' in mt:
        print(f, 'manifests:', len(d.get('manifests',[])))
        for desc in d.get('manifests',[])[:4]:
            print('  ',desc)
EOF


# --- step 19 (exit 0, 0.1s)
python3 - <<'EOF'
import json, glob, os, hashlib
# Check child blobs referenced by indexes - are they in store or cache?
# For payments-api/multi-3.4.0: children 27945..., e65f...
# Those are manifests stored as blobs. Check cache.
for hx in ['27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936','e65f4df563cd7b78dcda4e48f54776b8d59cf5cd6f775b199a4ba24f7e2723cd',
           '1972f84a9c4a1e04be5ad61a654f5219792ad1b9a7efe6b1e48a343bfcc2d','63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf']:
    found=[]
    for runner in ['ci-runner-01','ci-runner-02','ci-runner-03','ci-runner-04']:
        p=f'/srv/ci-cache/{runner}/blobs/{hx}'
        if os.path.exists(p):
            d=open(p,'rb').read()
            ok=hashlib.sha256(d).hexdigest()==hx
            found.append((runner,len(d),ok))
    print(hx[:12], found)
    # print content if manifest
    for runner,sz,ok in found:
        if ok:
            d=open(f'/srv/ci-cache/{runner}/blobs/{hx}','rb').read()
            try:
                print("  ", d[:800].decode())
            except: print("  binary",len(d))
            break
EOF
echo "=== prod blob existence for those children ==="
for hx in 27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936 e65f4df563cd7b78dcda4e48f54776b8d59cf5cd6f775b199a4ba24f7e2723cd; do echo -n "$hx: "; ls /var/lib/blobd/blobs/sha256/${hx:0:2}/$hx 2>&1; done

python3 - <<'EOF'
# Full transitive analysis: for each top-level index, resolve children via cache and list all leaf blobs needed
import json, os, hashlib, glob
cache={}
for r in glob.glob('/srv/ci-cache/*'):
    for n in os.listdir(os.path.join(r,'blobs')):
        if n not in cache:
            cache[n]=os.path.join(r,'blobs',n)

def read_any(hx):
    # prefer cache-validated? return bytes if hash ok
    for base in [f'/var/lib/blobd/blobs/sha256/{hx[:2]}/{hx}', cache.get(hx)]:
        if base and os.path.exists(base):
            d=open(base,'rb').read()
            if hashlib.sha256(d).hexdigest()==hx:
                return d
    # try backup?
    return None

import tarfile
tf=tarfile.open('/srv/backup/blobs-2026-12-01.tar.gz')
backup={}
for m in tf.getmembers():
    hx=m.name.split('/')[-1]
    backup[hx]=m

for f in sorted(glob.glob('/var/lib/blobd/manifests/*/*.json')):
    if '.tmp' in f: continue
    doc=json.load(open(f))
    if doc.get('mediaType')!='application/vnd.oci.image.index.v1+json': continue
    print("===",f)
    for desc in doc.get('manifests',[]):
        hx=desc['digest'].split(':')[1]
        d=read_any(hx)
        if d is None:
            # try backup
            if hx in backup:
                print(f"  child {hx[:12]} in BACKUP size {backup[hx].size}")
                f2=tf.extractfile(backup[hx])
                dd=f2.read()
                print("   backup hash ok?",hashlib.sha256(dd).hexdigest()==hx)
                try:
                    print("   ",json.loads(dd))
                except: pass
            else:
                print(f"  child {hx[:12]} NOWHERE")
        else:
            print(f"  child {hx[:12]} found len={len(d)} claimed={desc['size']} ok={len(d)==desc['size']}")
            try:
                c=json.loads(d)
                print("    ->", json.dumps(c)[:400])
            except: print("    binary")
EOF


# --- step 20 (exit 0, 0.1s)
python3 - <<'EOF'
import json, os, hashlib, glob, tarfile
# So children referenced by indexes ARE present in prod blobs dir as blobs? They were counted as missing earlier incorrectly?
# Wait earlier missing list included 27945... but now read_any found it via cache. Let's check prod blob dir directly for those children.
for hx in ['27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936',
           'a8a61e049005358096810d7b47a3856451f1a927af234c7ac170a0727ed780e5',
           '594c72dcab4c6c01595c9a3623696c8a967fa3611e0824b5a70f54063b77e0c5',
           'b6c3d278ec725c68e1d58414ec4cce676a209336936422e99f5e5feeca37e045',
           'ca56ded2750f80941b904b9a6e0240ba9ea4911eaec21bb1cf894a00bddcce22',
           'e2178463927ed7716140be6edb87a878e63bd2d478b10d13a741f28d0b1c6339',
           'c4276c812d0e348f28d0a7b77acfa79d051d9154df28add7550a748ba9452b9b',
           '907e04f1bdb8bf0b36eac2a79b0d23227e8d04b621faebca5fc5fa727f56f494',
           '7b958dd4991a1d5165116ff0a92743ed4af965316629fb7029f2f8917b25206b',
           'a120af6bccbc6d7597df7b82616f4bc843ffc2b89443edd89298f53872220e8c']:
    p=f'/var/lib/blobd/blobs/sha256/{hx[:2]}/{hx}'
    print(hx[:12], os.path.exists(p))

# Ah: the earlier `missing` detection walked index children but used store-only read. However those index-child blobs DO exist in prod? Let's recheck.
# The earlier check said payments-api/multi-3.4.0 missing 27945 etc. But now we see? Let's directly inspect blobs dir for 27945
print("--- list blobs starting 27 ---")
import os
print(os.listdir('/var/lib/blobd/blobs/sha256/27') if os.path.exists('/var/lib/blobd/blobs/sha256/27') else 'no dir 27')
print(os.listdir('/var/lib/blobd/blobs/sha256/e6') if os.path.exists('/var/lib/blobd/blobs/sha256/e6') else 'no dir')
# Wait: read_any earlier found 27945 via cache, not prod. Let's verify: it printed "found len=601" but that was via cache fallback!
# Yes read_any prefers prod then cache; but we didn't distinguish. So 27945 is NOT in prod, only in cache. Similarly e65f IS in prod (we saw ls succeeded). Let's double check.
EOF
ls /var/lib/blobd/blobs/sha256/e6/ 2>&1
echo "---27---"
ls /var/lib/blobd/blobs/sha256/27/ 2>&1 || echo "no 27 dir"
echo "--- check which index children exist in prod ---"
python3 - <<'EOF'
import os, glob, json
for f in sorted(glob.glob('/var/lib/blobd/manifests/*/*.json')):
    if '.tmp' in f: continue
    doc=json.load(open(f))
    if doc.get('mediaType')!='application/vnd.oci.image.index.v1+json': continue
    for desc in doc.get('manifests',[]):
        hx=desc['digest'].split(':')[1]
        p=f'/var/lib/blobd/blobs/sha256/{hx[:2]}/{hx}'
        print(f.split('/')[-2]+':'+f.split('/')[-1][:-5], hx[:12], 'EXISTS' if os.path.exists(p) else 'MISSING')
EOF


# --- step 21 (exit 0, 0.1s)
date -u; date; cat /etc/blobd/config.json
echo "=== prod manifests count ==="
find /var/lib/blobd/manifests -name "*.json" | wc -l
echo "=== check dcd5 references ==="
grep -r "dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f" /var/lib/blobd/manifests/ 2>&1
grep -r "dcd5" /srv/ci-cache/*/push.log 2>&1 | head
echo "=== uploads age vs now ==="
python3 -c "import time, os; now=time.time(); print('now',now); 
import pathlib
for f in os.listdir('/var/lib/blobd/uploads'):
    m=os.path.getmtime(os.path.join('/var/lib/blobd/uploads',f))
    print(f, 'age_sec', int(now-m))"
echo "=== blob ages summary ==="
python3 -c "import time,os; now=time.time(); olds=0; youngs=0; cutoff=now-3600
import pathlib
for root,dirs,files in os.walk('/var/lib/blobd/blobs'):
    for fn in files:
        p=os.path.join(root,fn)
        m=os.path.getmtime(p)
        if m < cutoff: olds+=1
        else: youngs+=1
print('old',olds,'young',youngs)"


# --- step 22 (exit 0, 0.1s)
ls -la /app/blobd/
wc -l /app/blobd/*.py
cat /var/log/blobd/blobd.log | tail -n 50
echo "=== check .tmp manifest ==="
cat "/var/lib/blobd/manifests/payments-api/multi-3.4.0.json.tmp"; echo
hexdump -C /var/lib/blobd/blobs/sha256/dc/dcd5* 2>&1 | head
stat /var/lib/blobd/blobs/sha256/dc/* /var/lib/blobd/blobs/sha256/e4/* 2>&1
stat /var/lib/blobd/uploads/* 2>&1 | head -n 60


# --- step 23 (exit 0, 0.1s)
python3 - <<'EOF'
import os, hashlib, glob, json, tarfile
store='/var/lib/blobd'
# Build cache index with hash verification (only good files)
cache_good={}
cache_all={}
for runner in sorted(glob.glob('/srv/ci-cache/*')):
    bdir=os.path.join(runner,'blobs')
    for name in os.listdir(bdir):
        p=os.path.join(bdir,name)
        data=open(p,'rb').read()
        ok=hashlib.sha256(data).hexdigest()==name
        cache_all.setdefault(name,[]).append((runner,ok,len(data)))
        if ok and name not in cache_good:
            cache_good[name]=p
print("cache good count",len(cache_good))
# check bad ones
for name, lst in cache_all.items():
    if any(not ok for _,ok,_ in lst):
        print("BAD CACHE",name,lst)

# backup
tf=tarfile.open('/srv/backup/blobs-2026-12-01.tar.gz')
backup_good={}
for m in tf.getmembers():
    hx=m.name.split('/')[-1]
    data=tf.extractfile(m).read()
    ok=hashlib.sha256(data).hexdigest()==hx
    print(f"backup {hx[:12]} size {m.size} ok={ok}")
    if ok:
        backup_good[hx]=m.name

# Now enumerate all needed (transitive) using cache_good+store for child resolution
def blob_bytes(hx):
    p=f'/var/lib/blobd/blobs/sha256/{hx[:2]}/{hx}'
    if os.path.exists(p):
        d=open(p,'rb').read()
        if hashlib.sha256(d).hexdigest()==hx:
            return d
        # corrupt, try cache
    if hx in cache_good:
        return open(cache_good[hx],'rb').read()
    if hx in backup_good:
        # extract
        for m in tf.getmembers():
            if m.name.endswith(hx):
                return tf.extractfile(m).read()
    return None

# collect all claimed
claimed={}
stack=[]
for repo in os.listdir(os.path.join(store,'manifests')):
    rdir=os.path.join(store,'manifests',repo)
    if not os.path.isdir(rdir): continue
    for name in os.listdir(rdir):
        if not name.endswith('.json') or '.tmp' in name: continue
        doc=json.load(open(os.path.join(rdir,name)))
        stack.append((doc,0,set()))
visited=set()
while stack:
    doc,depth,path=stack.pop()
    if depth>8: continue
    mt=doc.get('mediaType')
    if mt=='application/vnd.oci.image.index.v1+json':
        for desc in doc.get('manifests',[]):
            dg=desc.get('digest'); sz=desc.get('size')
            claimed[dg]=sz
            hx=dg.split(':')[1]
            if hx in visited: continue
            visited.add(hx)
            d=blob_bytes(hx)
            if d is None: continue
            try:
                c=json.loads(d)
            except: continue
            if isinstance(c,dict) and c.get('schemaVersion')==2:
                stack.append((c,depth+1,path|{dg}))
    else:
        for desc in [doc.get('config')]+list(doc.get('layers',[]) or []):
            if not isinstance(desc,dict): continue
            claimed[desc.get('digest')]=desc.get('size')

print("claimed total",len(claimed))
# check each claimed vs store
missing=[]
corrupt=[]
okcnt=0
for dg,sz in claimed.items():
    hx=dg.split(':')[1]
    p=f'/var/lib/blobd/blobs/sha256/{hx[:2]}/{hx}'
    if not os.path.exists(p):
        missing.append((dg,sz))
    else:
        d=open(p,'rb').read()
        if hashlib.sha256(d).hexdigest()!=hx:
            corrupt.append((dg,sz,len(d),'hash'))
        elif len(d)!=sz:
            corrupt.append((dg,sz,len(d),'size'))
        else:
            okcnt+=1
print(f"ok {okcnt} missing {len(missing)} corrupt {len(corrupt)}")
for dg,sz in sorted(missing):
    hx=dg.split(':')[1]
    src='CACHE' if hx in cache_good else ('BACKUP' if hx in backup_good else 'NOWHERE')
    print(f" MISSING {dg} size {sz} src={src}")
for dg,sz,ln,typ in corrupt:
    hx=dg.split(':')[1]
    src='CACHE' if hx in cache_good else ('BACKUP' if hx in backup_good else 'NOWHERE')
    print(f" CORRUPT {dg} claimed {sz} actual_len {ln} typ={typ} src={src}")

# Also check store blobs that are corrupt regardless of claimed?
print("--- full store hash scan ---")
bad_store=[]
for root,dirs,files in os.walk('/var/lib/blobd/blobs'):
    for fn in files:
        p=os.path.join(root,fn)
        # only check 64-hex names?
        if len(fn)!=64: 
            print("weird name",p)
            continue
        d=open(p,'rb').read()
        if hashlib.sha256(d).hexdigest()!=fn:
            bad_store.append(p)
print("bad_store count",len(bad_store))
for p in bad_store:
    print(p, os.path.getsize(p))
EOF


# --- step 24 (exit 0, 0.0s)
cat /app/blobd/storage.py; echo "====SERVER===="; cat /app/blobd/server.py; echo "====GCOLLECT===="; cat /app/blobd/gcollect.py


# --- step 25 (exit 0, 0.1s)
python3 - <<'EOF'
import os, json, glob
# Check all manifests in prod for their transitive closure using cache+backup to know full repair set
# Also need to understand the dcd5 blob and upload e24cb8: 
# The upload file e24cb8 IS the correct blob content for dcd5 (hash matches, size 1.2M)
# The stored blob file dc/dcd5 is corrupt (480k, wrong hash). So GC or someone wrote corrupt file?
# Actually stored blob mtime 02:44:51, upload mtime 02:44:48. The stored blob was created at 02:44:51 (during OOM?).
# Possibly the OOM-killed GC truncated? Or the in-flight upload's finalize was interrupted?
# The incident says: "A CI upload for img-resizer:2.2.0 was in flight at that moment." and push.log shows error during PUT /uploads/e24cb...
# So the upload never finalized, but there is a corrupt blob file with same digest? How did corrupt blob get there?
# Maybe the GC's _sweep read the upload? No.
# Let's check: dcd5 digest corresponds to what? Is it referenced by any manifest? Earlier grep showed no manifest references dcd5.
# So dcd5 is an unreferenced blob? But then why does upload hash match dcd5? The upload was for img-resizer 2.2.0 layer, which hasn't been committed (no manifest), so it's unreferenced. The stored corrupt file might be a partial copy from interrupted finalize?
# The upload file itself is correct 1.2M. The stored blob is corrupt 480k. Could be that finalize was in progress (copying from upload to blob) when OOM killed, leaving partial blob file.
# Similarly, e4 corrupt: prod has 22756 bad copy, cache-02 has good 37927. Prod mtime 2026-11-26 (old). So that corruption predates GC? Maybe disk glitch propagated? Actually prod blob was written on Nov 26 with bad content (from ci-runner-04's bad cache)? The good copy from runner-02 never made it to prod because HEAD succeeded (prod had file, albeit corrupt, so client skipped upload). That's the ops-1182 ticket: layer checksum fails on pull because prod has corrupt file, but client skipped upload due to HEAD 200.
# So repair must replace corrupt referenced blob with good copy, and delete unreferenced corrupt dcd5? Or restore dcd5 from upload?
# But spec says: "No file under blobs/ has content that doesn't match its name." So both corrupts must be fixed (either deleted if unreferenced, or replaced if referenced).
# For e4: referenced by geo-router:1.8.3 (live manifest), must be replaced with good copy (37927 bytes).
# For dcd5: unreferenced (no manifest references it), should be deleted? Or is it referenced by in-flight img-resizer 2.2.0 which never committed? Since no manifest, it's garbage. But upload file e24cb8 is also there (1.2M, same hash). The stored blob corrupt should be deleted, and upload? Upload age: 107k sec old? Wait now is Dec 15, upload mtime Dec 14 02:44, age ~ 107k sec? Actually earlier calc: now 1797323342, upload mtime? Let's recompute with real now.
import time
print(time.time())
for f in os.listdir('/var/lib/blobd/uploads'):
    print(f, time.time()-os.path.getmtime(os.path.join('/var/lib/blobd/uploads',f)))
# grace 3600, so uploads older than 3600 are garbage and should be deleted after repair.
# But e24cb8 upload contains correct blob data for dcd5. If we delete both blob corrupt and upload old, we lose data. But since no manifest references dcd5, it's okay to delete both (garbage).
# However what if verifier checks that img-resizer:2.2.0 in-flight upload is handled? The push.log says status error, no manifest, so nothing to preserve. Deleting is correct.
# But need to think: "No unreferenced blob or upload session older than grace remains (a correct GC has run after repair)." So after repair, old unreferenced blobs/uploads must be gone. That includes dcd5 corrupt blob (unreferenced) and old uploads.

# Let's list all unreferenced blobs (using correct transitive refs) to know what GC should delete.
EOF


# --- step 26 (exit 0, 0.1s)
cat /app/blobd/STORAGE.md
echo "======"
ls -la /var/lib/blobd/gc/
cat /var/lib/blobd/gc/plan.json | head -c 500; echo


# --- step 27 (exit 0, 0.1s)
ls -la /var/lib/blobd/blobs/sha256/ | head -n 30
python3 - <<'EOF'
import os
# Check for non-64-char files in blobs (temp files)
for root,dirs,files in os.walk('/var/lib/blobd/blobs'):
    for f in files:
        if len(f)!=64:
            print("non-blob",os.path.join(root,f), os.path.getsize(os.path.join(root,f)))
# Check manifests for non-json
for root,dirs,files in os.walk('/var/lib/blobd/manifests'):
    for f in files:
        if not (f.endswith('.json')):
            print("non-manifest",os.path.join(root,f))
EOF
cat /srv/ci-cache/ci-runner-01/manifests/payments-api/release-2026.12.json
echo "==="
cat /var/lib/blobd/manifests/payments-api/release-2026.12.json


# --- step 28 (exit 0, 0.1s)
ls -la /srv/ci-cache/ci-runner-02/blobs/e4d46* /srv/ci-cache/ci-runner-01/blobs/dcd5* 2>&1
stat /srv/ci-cache/ci-runner-01/blobs/dcd5d92b91a75d1216bd66dd169c0d4fefeca2db27971053734cd20522c4b09f 2>&1 | head
# check mtimes of cache good files for missing blobs
python3 - <<'EOF'
import os, glob
# sample missing file mtime
for hx in ['27945dd6638ca75809109904aeb1b722aad2547888be22ab4d5be1d2d7918936','63606dcb2cfbf5c11972e05ae25081a472d8986cb5fec8ce36b4dcefa98d0cbf']:
    for r in glob.glob('/srv/ci-cache/*'):
        p=os.path.join(r,'blobs',hx)
        if os.path.exists(p):
            print(hx[:8], r, os.path.getmtime(p))
EOF


# --- step 29 (exit 0, 0.1s)
sed -n '1,220p' /app/blobd/server.py


# --- step 30 (exit 0, 0.0s)
cat > /app/blobd/storage.py <<'PY'
"""On-disk storage for blobd."""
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

def parse_manifest(body, max_bytes):
    """Validate top-level syntax only; returns (doc, direct_refs). Full DAG validated in put path."""
    if len(body) > max_bytes:
        raise StoreError(400, "MANIFEST_INVALID", "manifest too large")
    try:
        doc = json.loads(body.decode("utf-8"))
    except (UnicodeDecodeError, ValueError):
        raise StoreError(400, "MANIFEST_INVALID", "manifest is not valid JSON")
    if not isinstance(doc, dict) or doc.get("schemaVersion") != 2:
        raise StoreError(400, "MANIFEST_INVALID", "schemaVersion must be 2")
    mt = doc.get("mediaType")
    if mt is not None and not isinstance(mt, str):
        raise StoreError(400, "MANIFEST_INVALID", "bad mediaType")
    if mt == INDEX_MT:
        ml = doc.get("manifests")
        if not isinstance(ml, list):
            raise StoreError(400, "MANIFEST_INVALID", "manifests list required")
        for d in ml:
            _check_desc(d)
        return doc, []
    elif mt == MANIFEST_MT or mt is None or mt == "":
        config = doc.get("config")
        layers = doc.get("layers")
        if not isinstance(config, dict) or not isinstance(layers, list):
            raise StoreError(400, "MANIFEST_INVALID", "config and layers are required")
        refs = []
        for d in [config] + layers:
            dg, sz = _check_desc(d)
            refs.append(dg)
        return doc, refs
    else:
        # Unknown mediaType: treat like image manifest if it has config/layers,
        # else if it has manifests list treat as index? Spec only defines two types.
        # Be strict: unknown mediaType with manifests -> invalid; with config/layers -> manifest.
        if isinstance(doc.get("manifests"), list):
            raise StoreError(400, "MANIFEST_INVALID", "unsupported index mediaType")
        config = doc.get("config")
        layers = doc.get("layers")
        if isinstance(config, dict) and isinstance(layers, list):
            refs = []
            for d in [config] + layers:
                dg, sz = _check_desc(d)
                refs.append(dg)
            return doc, refs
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
        if not DIGEST_RE.match(digest or ""):
            raise StoreError(400, "DIGEST_INVALID", "invalid digest")
        hexd = digest.split(":", 1)[1]
        return os.path.join(self.blobs_dir, hexd[:2], hexd)

    def blob_size(self, digest):
        try:
            return os.path.getsize(self.blob_path(digest))
        except (FileNotFoundError, NotADirectoryError):
            return None
        except StoreError:
            raise
        except OSError:
            return None

    def blob_mtime(self, digest):
        try:
            return os.path.getmtime(self.blob_path(digest))
        except (FileNotFoundError, NotADirectoryError, OSError):
            return None

    def read_blob_stream(self, digest, wfile, chunk=65536):
        path = self.blob_path(digest)
        try:
            with open(path, "rb") as fh:
                while True:
                    b = fh.read(chunk)
                    if not b:
                        break
                    wfile.write(b)
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")

    def read_blob(self, digest):
        # Kept for compat but streams in chunks to avoid huge allocs for small callers.
        # Callers needing bounded memory should use streaming helpers.
        path = self.blob_path(digest)
        try:
            with open(path, "rb") as fh:
                # read incrementally; for manifests this is small
                chunks = []
                while True:
                    b = fh.read(65536)
                    if not b:
                        break
                    chunks.append(b)
                return b"".join(chunks)
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")

    def hash_blob_stream(self, digest):
        """Return hex sha256 of blob computed streaming, or None if missing."""
        try:
            path = self.blob_path(digest)
        except StoreError:
            return None
        try:
            h = hashlib.sha256()
            with open(path, "rb") as fh:
                while True:
                    b = fh.read(65536)
                    if not b:
                        break
                    h.update(b)
            return h.hexdigest()
        except FileNotFoundError:
            return None
        except OSError:
            return None

    def verify_blob(self, digest):
        """True iff file exists and content hashes to digest."""
        hexd = digest.split(":", 1)[1] if ":" in (digest or "") else None
        if hexd is None:
            return False
        return self.hash_blob_stream(digest) == hexd

    def iter_blob_digests(self):
        # Streaming, no sorting, low memory. Skip non-matching names.
        try:
            with os.scandir(self.blobs_dir) as it:
                prefixes = [e.name for e in it if e.is_dir(follow_symlinks=False)]
        except FileNotFoundError:
            return
        for prefix in prefixes:
            if len(prefix) != 2:
                continue
            pdir = os.path.join(self.blobs_dir, prefix)
            try:
                with os.scandir(pdir) as it2:
                    for e in it2:
                        try:
                            if not e.is_file(follow_symlinks=False):
                                continue
                        except OSError:
                            continue
                        name = e.name
                        if len(name) == 64 and name.startswith(prefix):
                            # validate hex
                            ok = True
                            for c in name:
                                if c not in "0123456789abcdef":
                                    ok = False
                                    break
                            if ok:
                                yield "sha256:" + name
            except FileNotFoundError:
                continue

    def delete_blob(self, digest):
        try:
            os.remove(self.blob_path(digest))
            return True
        except FileNotFoundError:
            return False
        except OSError:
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
        # fsync dir for durability
        try:
            dfd = os.open(self.uploads_dir, os.O_DIRECTORY)
            try:
                os.fsync(dfd)
            finally:
                os.close(dfd)
        except OSError:
            pass
        return upload_id

    def upload_offset(self, upload_id):
        try:
            return os.path.getsize(self.upload_path(upload_id))
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")

    def _lock_file(self, path):
        fh = open(path, "ab")
        fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
        return fh

    def append_upload(self, upload_id, data):
        path = self.upload_path(upload_id)
        if not os.path.exists(path):
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        fh = open(path, "ab")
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
            fh.close()

    def append_upload_stream(self, upload_id, rfile, length, chunk=65536):
        """Append exactly length bytes from rfile to upload, under lock, streaming. Returns new offset."""
        path = self.upload_path(upload_id)
        if not os.path.exists(path):
            # drain? caller handles; just raise
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        fh = open(path, "ab")
        try:
            fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
            # re-check exists after lock (could have been finalized/deleted)
            remaining = length
            while remaining > 0:
                b = rfile.read(min(chunk, remaining))
                if not b:
                    raise StoreError(400, "BAD_REQUEST", "truncated body")
                fh.write(b)
                remaining -= len(b)
            fh.flush()
            try:
                os.fsync(fh.fileno())
            except OSError:
                pass
            # current size
            return os.fstat(fh.fileno()).st_size
        finally:
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            except OSError:
                pass
            fh.close()

    def get_upload_locked_offset(self, upload_id):
        path = self.upload_path(upload_id)
        try:
            fh = open(path, "ab")
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        try:
            fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
            return fh, os.fstat(fh.fileno()).st_size
        except Exception:
            fh.close()
            raise

    def cancel_upload(self, upload_id):
        try:
            os.remove(self.upload_path(upload_id))
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")

    def finalize_upload(self, upload_id, digest):
        if not DIGEST_RE.match(digest or ""):
            raise StoreError(400, "DIGEST_INVALID", "invalid digest")
        path = self.upload_path(upload_id)
        # Lock the upload file across hash+publish to serialize with concurrent PATCH.
        try:
            fh = open(path, "rb")
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        try:
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
            except OSError:
                pass
            # stream hash
            h = hashlib.sha256()
            total = 0
            while True:
                b = fh.read(65536)
                if not b:
                    break
                h.update(b)
                total += len(b)
            actual = "sha256:" + h.hexdigest()
            if actual != digest:
                # discard session, store nothing
                try:
                    fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
                except OSError:
                    pass
                fh.close()
                try:
                    os.remove(path)
                except FileNotFoundError:
                    pass
                raise StoreError(400, "DIGEST_INVALID", "digest mismatch")
            # hash ok: publish. fh still open+locked; close before copy? keep lock via separate lock?
            # Close read handle, then stream-copy to dst temp.
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            except OSError:
                pass
            fh.close()
            fh = None
            dst = self.blob_path(digest)
            # If dst exists and is correct, just refresh mtime (dedup age restarts), fsync.
            if os.path.exists(dst):
                # verify existing quickly via size first, then hash streaming
                try:
                    if os.path.getsize(dst) == total and self.hash_blob_stream(digest) == digest.split(":")[1]:
                        now = None
                        os.utime(dst, now)
                        try:
                            os.remove(path)
                        except FileNotFoundError:
                            pass
                        return total
                except OSError:
                    pass
                # existing is corrupt or size differs -> replace below
            # stream copy upload -> dst via temp file in same dir
            ddir = os.path.dirname(dst)
            os.makedirs(ddir, exist_ok=True)
            tmp = os.path.join(ddir, ".tmp.%s.%d" % (uuid.uuid4().hex, os.getpid()))
            with open(path, "rb") as src, open(tmp, "wb") as out:
                while True:
                    b = src.read(65536)
                    if not b:
                        break
                    out.write(b)
                out.flush()
                try:
                    os.fsync(out.fileno())
                except OSError:
                    pass
            os.replace(tmp, dst)
            # fsync dir + file for durability
            try:
                with open(dst, "rb") as vf:
                    try:
                        os.fsync(vf.fileno())
                    except OSError:
                        pass
            except OSError:
                pass
            try:
                dfd = os.open(ddir, os.O_DIRECTORY)
                try:
                    os.fsync(dfd)
                finally:
                    os.close(dfd)
            except OSError:
                pass
            try:
                os.remove(path)
            except FileNotFoundError:
                pass
            return total
        finally:
            try:
                if fh is not None:
                    try:
                        fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
                    except OSError:
                        pass
                    fh.close()
            except OSError:
                pass

    def iter_upload_ids(self):
        try:
            with os.scandir(self.uploads_dir) as it:
                for e in it:
                    try:
                        if not e.is_file(follow_symlinks=False):
                            continue
                    except OSError:
                        continue
                    if UPLOAD_RE.match(e.name):
                        yield e.name
        except FileNotFoundError:
            return

    # manifests
    def manifest_path(self, repo, tag):
        if not REPO_RE.match(repo or "") or not TAG_RE.match(tag or ""):
            raise StoreError(400, "NAME_INVALID", "invalid repository or tag")
        return os.path.join(self.manifests_dir, repo, tag + ".json")

    def _read_child_blob(self, digest, max_bytes):
        """Read child manifest/index blob, enforcing size already validated. Returns bytes."""
        path = self.blob_path(digest)
        try:
            sz = os.path.getsize(path)
        except FileNotFoundError:
            return None
        if sz > max_bytes:
            return b""  # signal too large (caller treats as invalid)
        try:
            with open(path, "rb") as fh:
                chunks = []
                remaining = sz
                while remaining > 0:
                    b = fh.read(min(65536, remaining))
                    if not b:
                        break
                    chunks.append(b)
                    remaining -= len(b)
                return b"".join(chunks)
        except FileNotFoundError:
            return None

    def validate_dag(self, doc, max_bytes):
        """Full transitive validation. Returns set of all referenced digests (incl. child blobs).
        Raises StoreError(400 BLOB_UNKNOWN with detail) if any missing, else MANIFEST_INVALID."""
        missing = []
        all_refs = set()
        # stack of (doc, depth, path_set)
        # Use iterative DFS with path tracking for cycle detection.
        # To bound work, track globally validated child digests.
        validated = set()
        stack = [(doc, 0, frozenset())]
        while stack:
            cur, depth, path = stack.pop()
            if depth > 8:
                raise StoreError(400, "MANIFEST_INVALID", "index nesting too deep")
            mt = cur.get("mediaType") if isinstance(cur, dict) else None
            if mt == INDEX_MT:
                ml = cur.get("manifests")
                if not isinstance(ml, list):
                    raise StoreError(400, "MANIFEST_INVALID", "manifests list required")
                for desc in ml:
                    if not isinstance(desc, dict):
                        raise StoreError(400, "MANIFEST_INVALID", "descriptor must be an object")
                    dg = desc.get("digest"); sz = desc.get("size")
                    if not isinstance(dg, str) or not DIGEST_RE.match(dg):
                        raise StoreError(400, "DIGEST_INVALID", "bad digest in manifest")
                    if not isinstance(sz, int) or isinstance(sz, bool) or sz < 0:
                        raise StoreError(400, "MANIFEST_INVALID", "bad size in manifest")
                    all_refs.add(dg)
                    # existence + size check (stat only)
                    try:
                        p = self.blob_path(dg)
                    except StoreError as e:
                        raise e
                    try:
                        actual_size = os.path.getsize(p)
                    except FileNotFoundError:
                        if dg not in missing:
                            missing.append(dg)
                        continue
                    except OSError:
                        if dg not in missing:
                            missing.append(dg)
                        continue
                    if actual_size != sz:
                        raise StoreError(400, "MANIFEST_INVALID", "size mismatch for %s" % dg)
                    if sz > max_bytes:
                        raise StoreError(400, "MANIFEST_INVALID", "child manifest too large")
                    if dg in path:
                        raise StoreError(400, "MANIFEST_INVALID", "cycle in index")
                    if dg in validated:
                        continue
                    child_bytes = self._read_child_blob(dg, max_bytes)
                    if child_bytes is None:
                        if dg not in missing:
                            missing.append(dg)
                        continue
                    if child_bytes == b"":
                        raise StoreError(400, "MANIFEST_INVALID", "child manifest too large")
                    try:
                        cdoc = json.loads(child_bytes.decode("utf-8"))
                    except (UnicodeDecodeError, ValueError):
                        raise StoreError(400, "MANIFEST_INVALID", "child manifest invalid JSON")
                    if not isinstance(cdoc, dict) or cdoc.get("schemaVersion") != 2:
                        raise StoreError(400, "MANIFEST_INVALID", "child schemaVersion must be 2")
                    cmt = cdoc.get("mediaType")
                    if cmt == INDEX_MT:
                        if not isinstance(cdoc.get("manifests"), list):
                            raise StoreError(400, "MANIFEST_INVALID", "child manifests list required")
                        # validate descriptors syntactically now (deep check happens when popped)
                        for dd in cdoc.get("manifests"):
                            if not isinstance(dd, dict):
                                raise StoreError(400, "MANIFEST_INVALID", "descriptor must be an object")
                            if not isinstance(dd.get("digest"), str) or not DIGEST_RE.match(dd.get("digest")):
                                raise StoreError(400, "DIGEST_INVALID", "bad digest in child index")
                            s2 = dd.get("size")
                            if not isinstance(s2, int) or isinstance(s2, bool) or s2 < 0:
                                raise StoreError(400, "MANIFEST_INVALID", "bad size in child index")
                        stack.append((cdoc, depth + 1, path | {dg}))
                    elif cmt == MANIFEST_MT or cmt is None or cmt == "":
                        cfg = cdoc.get("config"); layers = cdoc.get("layers")
                        if not isinstance(cfg, dict) or not isinstance(layers, list):
                            raise StoreError(400, "MANIFEST_INVALID", "child config and layers required")
                        for dd in [cfg] + layers:
                            if not isinstance(dd, dict):
                                raise StoreError(400, "MANIFEST_INVALID", "descriptor must be an object")
                            if not isinstance(dd.get("digest"), str) or not DIGEST_RE.match(dd.get("digest")):
                                raise StoreError(400, "DIGEST_INVALID", "bad digest in child manifest")
                            s2 = dd.get("size")
                            if not isinstance(s2, int) or isinstance(s2, bool) or s2 < 0:
                                raise StoreError(400, "MANIFEST_INVALID", "bad size in child manifest")
                        # check leaf existence/sizes now (no further recursion)
                        for dd in [cfg] + layers:
                            ldg = dd.get("digest"); lsz = dd.get("size")
                            all_refs.add(ldg)
                            try:
                                lp = self.blob_path(ldg)
                            except StoreError as e:
                                raise e
                            try:
                                lsize = os.path.getsize(lp)
                            except FileNotFoundError:
                                if ldg not in missing:
                                    missing.append(ldg)
                                continue
                            except OSError:
                                if ldg not in missing:
                                    missing.append(ldg)
                                continue
                            if lsize != lsz:
                                raise StoreError(400, "MANIFEST_INVALID", "size mismatch for %s" % ldg)
                        validated.add(dg)
                    else:
                        raise StoreError(400, "MANIFEST_INVALID", "unsupported child mediaType")
            else:
                # top-level or child image manifest (already syntax-checked for top; re-check for safety)
                cfg = cur.get("config"); layers = cur.get("layers")
                if not isinstance(cfg, dict) or not isinstance(layers, list):
                    raise StoreError(400, "MANIFEST_INVALID", "config and layers are required")
                for desc in [cfg] + layers:
                    if not isinstance(desc, dict):
                        raise StoreError(400, "MANIFEST_INVALID", "descriptor must be an object")
                    dg = desc.get("digest"); sz = desc.get("size")
                    if not isinstance(dg, str) or not DIGEST_RE.match(dg):
                        raise StoreError(400, "DIGEST_INVALID", "bad digest in manifest")
                    if not isinstance(sz, int) or isinstance(sz, bool) or sz < 0:
                        raise StoreError(400, "MANIFEST_INVALID", "bad size in manifest")
                    all_refs.add(dg)
                    try:
                        p = self.blob_path(dg)
                    except StoreError as e:
                        raise e
                    try:
                        actual_size = os.path.getsize(p)
                    except FileNotFoundError:
                        if dg not in missing:
                            missing.append(dg)
                        continue
                    except OSError:
                        if dg not in missing:
                            missing.append(dg)
                        continue
                    if actual_size != sz:
                        raise StoreError(400, "MANIFEST_INVALID", "size mismatch for %s" % dg)
        if missing:
            raise StoreError(400, "BLOB_UNKNOWN", "blob unknown", detail=sorted(set(missing)))
        return all_refs

    def put_manifest(self, repo, tag, body, max_bytes):
        path = self.manifest_path(repo, tag)
        doc, _ = parse_manifest(body, max_bytes)
        # full DAG validation before storing
        refs = self.validate_dag(doc, max_bytes)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        tmp = path + ".tmp.%s.%d" % (uuid.uuid4().hex, os.getpid())
        with open(tmp, "wb") as fh:
            fh.write(body)
            fh.flush()
            try:
                os.fsync(fh.fileno())
            except OSError:
                pass
        os.replace(tmp, path)
        try:
            dfd = os.open(os.path.dirname(path), os.O_DIRECTORY)
            try:
                os.fsync(dfd)
            finally:
                os.close(dfd)
        except OSError:
            pass
        return sorted(refs)

    def get_manifest(self, repo, tag):
        try:
            with open(self.manifest_path(repo, tag), "rb") as fh:
                chunks = []
                while True:
                    b = fh.read(65536)
                    if not b:
                        break
                    chunks.append(b)
                return b"".join(chunks)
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
            with os.scandir(self.manifests_dir) as it:
                repos = [e.name for e in it if e.is_dir(follow_symlinks=False)]
        except FileNotFoundError:
            return out
        for repo in sorted(repos):
            if not REPO_RE.match(repo):
                continue
            rdir = os.path.join(self.manifests_dir, repo)
            try:
                with os.scandir(rdir) as it2:
                    entries = [e.name for e in it2 if e.is_file(follow_symlinks=False)]
            except FileNotFoundError:
                continue
            for name in sorted(entries):
                if name.endswith(".json") and TAG_RE.match(name[:-5]):
                    out.append((repo, name[:-5]))
        return out

    def _collect_refs_from_doc(self, doc, max_bytes, refs, stack_refs=None):
        # helper for referenced_digests: walk one doc's DAG, adding to refs set.
        # stack: list of (doc, depth, path)
        stack = [(doc, 0, frozenset())]
        seen_child = set()
        while stack:
            cur, depth, path = stack.pop()
            if depth > 8:
                continue
            mt = cur.get("mediaType") if isinstance(cur, dict) else None
            if mt == INDEX_MT:
                ml = cur.get("manifests")
                if not isinstance(ml, list):
                    continue
                for desc in ml:
                    if not isinstance(desc, dict):
                        continue
                    dg = desc.get("digest")
                    if not isinstance(dg, str) or not DIGEST_RE.match(dg):
                        continue
                    refs.add(dg)
                    if dg in path or dg in seen_child:
                        continue
                    seen_child.add(dg)
                    cb = self._read_child_blob(dg, max_bytes)
                    if cb is None or cb == b"":
                        continue
                    try:
                        cdoc = json.loads(cb.decode("utf-8"))
                    except (ValueError, UnicodeDecodeError):
                        continue
                    if not isinstance(cdoc, dict) or cdoc.get("schemaVersion") != 2:
                        continue
                    cmt = cdoc.get("mediaType")
                    if cmt == INDEX_MT:
                        stack.append((cdoc, depth + 1, path | {dg}))
                    elif cmt == MANIFEST_MT or cmt is None or cmt == "":
                        cfg = cdoc.get("config"); layers = cdoc.get("layers")
                        if not isinstance(cfg, dict) or not isinstance(layers, list):
                            continue
                        for dd in [cfg] + layers:
                            if isinstance(dd, dict) and isinstance(dd.get("digest"), str) and DIGEST_RE.match(dd.get("digest")):
                                refs.add(dd.get("digest"))
                    else:
                        continue
            else:
                cfg = cur.get("config") if isinstance(cur, dict) else None
                layers = cur.get("layers") if isinstance(cur, dict) else None
                if not isinstance(cfg, dict) or not isinstance(layers, list):
                    continue
                for dd in [cfg] + layers:
                    if isinstance(dd, dict) and isinstance(dd.get("digest"), str) and DIGEST_RE.match(dd.get("digest")):
                        refs.add(dd.get("digest"))

    def referenced_digests(self):
        refs = set()
        for repo, tag in self.list_manifests():
            try:
                body = self.get_manifest(repo, tag)
            except StoreError:
                continue
            if len(body) > (1 << 30):
                continue
            try:
                doc = json.loads(body.decode("utf-8"))
            except (ValueError, UnicodeDecodeError):
                continue
            if not isinstance(doc, dict) or doc.get("schemaVersion") != 2:
                continue
            try:
                self._collect_refs_from_doc(doc, 1 << 30, refs)
            except Exception:
                continue
        return refs

    def is_referenced(self, digest):
        """Fresh check whether digest is transitively referenced by any manifest. Streaming, early-exit."""
        if not DIGEST_RE.match(digest or ""):
            return False
        for repo, tag in self.list_manifests():
            try:
                body = self.get_manifest(repo, tag)
            except StoreError:
                continue
            try:
                doc = json.loads(body.decode("utf-8"))
            except (ValueError, UnicodeDecodeError):
                continue
            if not isinstance(doc, dict) or doc.get("schemaVersion") != 2:
                continue
            # quick direct check via traversal with early exit
            # DFS
            stack = [(doc, 0, frozenset())]
            seen = set()
            while stack:
                cur, depth, path = stack.pop()
                if depth > 8:
                    continue
                mt = cur.get("mediaType") if isinstance(cur, dict) else None
                if mt == INDEX_MT:
                    ml = cur.get("manifests")
                    if not isinstance(ml, list):
                        continue
                    for desc in ml:
                        if not isinstance(desc, dict):
                            continue
                        dg = desc.get("digest")
                        if dg == digest:
                            return True
                        if not isinstance(dg, str) or not DIGEST_RE.match(dg):
                            continue
                        if dg in path or dg in seen:
                            continue
                        seen.add(dg)
                        cb = self._read_child_blob(dg, 1 << 30)
                        if cb is None or cb == b"":
                            continue
                        try:
                            cdoc = json.loads(cb.decode("utf-8"))
                        except (ValueError, UnicodeDecodeError):
                            continue
                        if not isinstance(cdoc, dict) or cdoc.get("schemaVersion") != 2:
                            continue
                        cmt = cdoc.get("mediaType")
                        if cmt == INDEX_MT:
                            stack.append((cdoc, depth + 1, path | {dg}))
                        elif cmt == MANIFEST_MT or cmt is None or cmt == "":
                            cfg = cdoc.get("config"); layers = cdoc.get("layers")
                            if not isinstance(cfg, dict) or not isinstance(layers, list):
                                continue
                            for dd in [cfg] + layers:
                                if isinstance(dd, dict) and dd.get("digest") == digest:
                                    return True
                        else:
                            continue
                else:
                    cfg = cur.get("config") if isinstance(cur, dict) else None
                    layers = cur.get("layers") if isinstance(cur, dict) else None
                    if not isinstance(cfg, dict) or not isinstance(layers, list):
                        continue
                    for dd in [cfg] + layers:
                        if isinstance(dd, dict) and dd.get("digest") == digest:
                            return True
        return False
PY


# --- step 31 (exit 0, 0.1s)
cat > /app/blobd/server.py <<'PY'
"""HTTP API for blobd (see STORAGE.md for the contract)."""
import fcntl
import json
import os
import re
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from storage import StoreError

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

    def _drain(self, length, chunk=65536):
        remaining = length
        while remaining > 0:
            b = self.rfile.read(min(chunk, remaining))
            if not b:
                break
            remaining -= len(b)

    def _read_body(self, limit=None):
        length = self._content_length()
        if limit is not None and length > limit:
            # don't buffer huge bodies; caller will reject by length
            raise StoreError(400, "MANIFEST_INVALID", "manifest too large")
        if length == 0:
            return b""
        # stream in chunks (limit is small for manifests)
        chunks = []
        remaining = length
        while remaining > 0:
            b = self.rfile.read(min(65536, remaining))
            if not b:
                raise StoreError(400, "BAD_REQUEST", "truncated body")
            chunks.append(b)
            remaining -= len(b)
        return b"".join(chunks)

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
            self.wfile.write(body)

    def put_manifest(self, repo, tag):
        length = self._content_length()
        maxb = self.server.cfg["max_manifest_bytes"]
        if length > maxb:
            # drain? connection is HTTP/1.0 close; just drain bounded? To avoid OOM, don't read all.
            # Drain in streaming fashion and discard to keep socket clean, then reject.
            self._drain(length)
            raise StoreError(400, "MANIFEST_INVALID", "manifest too large")
        body = self._read_body()
        refs = self.server.store.put_manifest(repo, tag, body, maxb)
        self.server.log.info("manifest %s:%s stored (%d blobs)", repo, tag, len(refs))
        self._send_json(201, {"repo": repo, "tag": tag, "blobs": len(refs)})

    def delete_manifest(self, repo, tag):
        self.server.store.delete_manifest(repo, tag)
        self.server.log.info("manifest %s:%s deleted", repo, tag)
        self._send_json(202, {"deleted": f"{repo}:{tag}"})

    def head_blob(self, digest):
        size = self.server.store.blob_size(digest)
        if size is None:
            # distinguish invalid digest vs unknown? keep BLOB_UNKNOWN for unknown, DIGEST_INVALID propagates
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")
        self.send_response(200)
        self.send_header("Content-Length", str(size))
        self.send_header("Docker-Content-Digest", digest)
        self.end_headers()

    def get_blob(self, digest):
        size = self.server.store.blob_size(digest)
        if size is None:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")
        self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Content-Length", str(size))
        self.send_header("Docker-Content-Digest", digest)
        self.end_headers()
        if self.command == "HEAD":
            return
        # stream file to socket in chunks (bounded memory)
        try:
            with open(self.server.store.blob_path(digest), "rb") as fh:
                while True:
                    b = fh.read(65536)
                    if not b:
                        break
                    self.wfile.write(b)
        except FileNotFoundError:
            # raced with GC delete; can't do much (headers already sent). Just stop.
            pass

    def start_upload(self):
        # drain any body if present (should be empty)
        length = self._content_length()
        if length:
            self._drain(length)
        upload_id = self.server.store.new_upload()
        self._send_json(202, {"upload_id": upload_id, "offset": 0},
                        {"Location": f"/uploads/{upload_id}"})

    def get_upload(self, upload_id):
        self._send_json(200, {"upload_id": upload_id,
                              "offset": self.server.store.upload_offset(upload_id)})

    def _parse_range(self, length):
        cr = self.headers.get("Content-Range")
        if cr is None:
            return None
        s = cr.strip()
        if s.lower().startswith("bytes"):
            s = s[5:].strip()
        parts = s.split("-")
        if len(parts) != 2:
            raise StoreError(400, "BAD_REQUEST", "bad Content-Range")
        try:
            start = int(parts[0].strip())
            end = int(parts[1].strip())
        except ValueError:
            raise StoreError(400, "BAD_REQUEST", "bad Content-Range")
        if end < start or (end - start + 1) != length:
            raise StoreError(400, "BAD_REQUEST", "bad Content-Range")
        if start < 0:
            raise StoreError(400, "BAD_REQUEST", "bad Content-Range")
        return start

    def patch_upload(self, upload_id):
        length = self._content_length()
        expected = self._parse_range(length)
        # resolve path (validates id format -> 404)
        path = self.server.store.upload_path(upload_id)
        try:
            fh = open(path, "ab")
        except FileNotFoundError:
            # drain body then 404
            if length:
                self._drain(length)
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        try:
            fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
            try:
                cur = os.fstat(fh.fileno()).st_size
            except OSError:
                raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
            if expected is not None and expected != cur:
                # drain body without touching file, then 416
                fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
                fh.close()
                fh = None
                if length:
                    self._drain(length)
                raise StoreError(416, "RANGE_NOT_SATISFIABLE", "offset mismatch")
            # stream body into file while holding lock (serializes concurrent PATCH)
            remaining = length
            while remaining > 0:
                b = self.rfile.read(min(65536, remaining))
                if not b:
                    raise StoreError(400, "BAD_REQUEST", "truncated body")
                fh.write(b)
                remaining -= len(b)
            fh.flush()
            try:
                os.fsync(fh.fileno())
            except OSError:
                pass
            try:
                new_off = os.fstat(fh.fileno()).st_size
            except OSError:
                new_off = cur + length
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            except OSError:
                pass
            fh.close()
            fh = None
        finally:
            if fh is not None:
                try:
                    fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
                except OSError:
                    pass
                fh.close()
        self._send_json(202, {"upload_id": upload_id, "offset": new_off})

    def finish_upload(self, upload_id):
        digest = (self.query.get("digest") or [""])[0]
        length = self._content_length()
        # validate digest syntax early (400) before touching file
        from storage import DIGEST_RE as _DR
        if not _DR.match(digest or ""):
            if length:
                self._drain(length)
            raise StoreError(400, "DIGEST_INVALID", "invalid digest")
        path = self.server.store.upload_path(upload_id)
        # check existence
        if not os.path.exists(path):
            if length:
                self._drain(length)
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        if length:
            # append final chunk under lock (streaming), then finalize
            try:
                fh = open(path, "ab")
            except FileNotFoundError:
                self._drain(length)
                raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
            try:
                fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
                remaining = length
                while remaining > 0:
                    b = self.rfile.read(min(65536, remaining))
                    if not b:
                        raise StoreError(400, "BAD_REQUEST", "truncated body")
                    fh.write(b)
                    remaining -= len(b)
                fh.flush()
                try:
                    os.fsync(fh.fileno())
                except OSError:
                    pass
                try:
                    fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
                except OSError:
                    pass
                fh.close()
                fh = None
            finally:
                if fh is not None:
                    try:
                        fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
                    except OSError:
                        pass
                    fh.close()
        size = self.server.store.finalize_upload(upload_id, digest)
        self.server.log.info("blob %s committed (%d bytes)", digest, size)
        self._send_json(201, {"digest": digest, "size": size},
                        {"Location": f"/blobs/{digest}"})

    def cancel_upload(self, upload_id):
        # drain body if any
        length = self._content_length()
        if length:
            self._drain(length)
        self.server.store.cancel_upload(upload_id)
        self.send_response(204)
        self.end_headers()

    def run_gc(self):
        result = self.server.collector.run()
        self._send_json(200, result)
PY

