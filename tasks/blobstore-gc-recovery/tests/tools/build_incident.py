#!/usr/bin/env python3
"""Authoring tool (v2): build the production incident fixture for blobstore-gc-recovery.

Simulates 3.5 months of CI pushes against buggy blobd (including December rollout
of multi-arch & nested OCI Image Indexes that buggy GC failed to traverse), the
retention job, and the night of 2026-12-14 when `blobd gc` raced with live CI
pushes and was OOM-killed mid-sweep.

Recovery sources planted realistically:
  - /srv/ci-cache/ci-runner-0{1..4}/ (caches since Nov 1; ci-runner-04 holds a
    corrupted copy of the geo-router layer under its digest name; ci-runner-02
    holds the intact copy)
  - /srv/backup/blobs-2026-12-01.tar.gz (cold backup holding an older pre-Nov-1
    shared platform layer pruned from all runner caches)

Outputs (byte-identical for a given seed):
  environment/fixtures/incident.tar.gz   agent-visible starting state
  tests/expected/incident.json           grader-only ground truth
"""
import argparse
import datetime
import gzip
import hashlib
import io
import json
import os
import random
import shutil
import sys
import tarfile
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
TASK = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(HERE, "..", "lib"))
from scenario import (MEDIA_INDEX, MEDIA_MANIFEST, StoreWriter, config_blob,  # noqa: E402
                      digest_of, hex_of, index_bytes, manifest_bytes,
                      manifest_refs, resolve_dag_digests)

UTC = datetime.timezone.utc


def T(s):
    return datetime.datetime.strptime(s, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=UTC).timestamp()


def iso(t):
    return datetime.datetime.fromtimestamp(t, UTC).strftime("%Y-%m-%dT%H:%M:%SZ")


def logts(t):
    dt = datetime.datetime.fromtimestamp(t, UTC)
    return dt.strftime("%Y-%m-%d %H:%M:%S") + ",%03d" % (int(t * 1000) % 1000)


RUNNERS = ["ci-runner-01", "ci-runner-02", "ci-runner-03", "ci-runner-04"]
HIST_START = T("2026-09-02T08:00:00Z")
CACHE_CUTOFF = T("2026-11-01T00:00:00Z")
BACKUP_TIME = T("2026-12-01T03:00:00Z")
RETENTION = T("2026-12-13T04:00:00Z")
LOG1_START = T("2026-11-20T00:00:00Z")
LOG0_START = T("2026-12-13T00:00:00Z")
GC_START = T("2026-12-14T02:41:07Z")
OOM_KILL = T("2026-12-14T02:44:52Z")

REPOS = [
    ("payments-api", "python"), ("auth-gateway", "go"), ("search-indexer", "python"),
    ("billing-worker", "python"), ("notif-svc", "node"), ("ledger-sync", "go"),
    ("web-frontend", "node"), ("ml-feature-store", "python"), ("geo-router", "go"),
    ("audit-log", "go"), ("img-resizer", "python"), ("chat-relay", "node"),
    ("report-builder", "python"), ("kyc-checker", "python"),
]


class Sim:
    def __init__(self, seed, root):
        self.rng = random.Random(seed)
        self.root = root
        self.store_dir = os.path.join(root, "var/lib/blobd")
        self.w = StoreWriter(self.store_dir)
        self.blobs = {}          # digest -> true bytes
        self.present = set()     # digests currently in store
        self.blob_mtime = {}
        self.manifests = {}      # (repo, tag) -> raw manifest/index bytes
        self.manifest_time = {}
        self.cache = {r: {"blobs": {}, "manifests": {}, "log": []} for r in RUNNERS}
        self.backup_blobs = {}   # digest -> (bytes, mtime)
        self.log1 = []
        self.log0 = []

    def log(self, t, level, msg):
        line = f"{logts(t)} {level} {msg}"
        if t >= LOG0_START:
            self.log0.append((t, line))
        elif t >= LOG1_START:
            self.log1.append((t, line))

    def access(self, t, method, path, status):
        self.log(t, "INFO", f'127.0.0.1 "{method} {path} HTTP/1.1" {status} -')

    def new_bytes(self, lo, hi):
        return self.rng.randbytes(self.rng.randint(lo, hi))

    def upload(self, t, runner, data, *, stored=None, warn=False, cache_bytes=None):
        d = digest_of(data)
        uid = "%032x" % self.rng.getrandbits(128)
        self.access(t, "POST", "/uploads", 202)
        self.access(t + 0.2, "PATCH", f"/uploads/{uid}", 202)
        if warn and stored is not None:
            self.log(t + 0.3, "WARNING", f"upload {uid}: digest mismatch (claimed {d}, got "
                     f"{digest_of(stored)})")
        if d not in self.present:
            body = data if stored is None else stored
            self.w.put_raw_blob(d, body, t + 0.3)
            self.present.add(d)
            self.blob_mtime[d] = t + 0.3
        self.blobs[d] = data
        size = len(data if stored is None else stored)
        self.log(t + 0.3, "INFO", f"blob {d} committed ({size} bytes)")
        self.access(t + 0.3, "PUT", f"/uploads/{uid}?digest={d}", 201)
        if t >= CACHE_CUTOFF:
            self.cache[runner]["blobs"][d] = (data if cache_bytes is None else cache_bytes, t + 0.3)
        return d

    def push(self, t, runner, repo, tag, layer_datas, *, created=None, corrupt=None,
             corrupt_cache=False, config_upload_at=None, manifest_at=None):
        uploaded, skipped, layers = [], [], []
        cur = t
        for data in layer_datas:
            d = digest_of(data)
            self.access(cur, "HEAD", f"/blobs/{d}", 200 if d in self.present else 404)
            if d in self.present:
                skipped.append(d)
            else:
                stored = None
                cbytes = None
                if corrupt is not None and d == digest_of(corrupt):
                    stored = data[: int(len(data) * 0.6)]
                    if corrupt_cache:
                        cbytes = stored
                self.upload(cur + 0.1, runner, data, stored=stored,
                            warn=stored is not None, cache_bytes=cbytes)
                uploaded.append(d)
            layers.append({"digest": d, "size": len(data)})
            cur += self.rng.uniform(0.6, 3.0)
        cfg = config_blob(self.rng, repo, tag, created or iso(t), [l["digest"] for l in layers])
        cfg_d = digest_of(cfg)
        ct = config_upload_at if config_upload_at is not None else cur
        self.access(ct, "HEAD", f"/blobs/{cfg_d}", 200 if cfg_d in self.present else 404)
        if cfg_d in self.present:
            skipped.append(cfg_d)
        else:
            self.upload(ct + 0.1, runner, cfg)
            uploaded.append(cfg_d)
        body = manifest_bytes({"digest": cfg_d, "size": len(cfg)}, layers)
        mt = manifest_at if manifest_at is not None else ct + self.rng.uniform(0.5, 2.0)
        self.w.put_manifest(repo, tag, body, mt)
        self.manifests[(repo, tag)] = body
        self.manifest_time[(repo, tag)] = mt
        self.log(mt, "INFO", f"manifest {repo}:{tag} stored ({len(layers) + 1} blobs)")
        self.access(mt, "PUT", f"/manifests/{repo}/{tag}", 201)
        if t >= CACHE_CUTOFF:
            c = self.cache[runner]
            c["manifests"][(repo, tag)] = (body, mt)
            c["log"].append({"ts": iso(mt), "repo": repo, "tag": tag,
                             "manifest_digest": digest_of(body), "uploaded": uploaded,
                             "skipped": skipped, "status": 201})
        return body

    def push_index(self, t, runner, repo, tag, arch_specs, *, nested_groups=None):
        """Push an OCI Image Index (1-level or 2-level nested) with child manifests in blobs/."""
        cur = t
        uploaded, skipped = [], []

        def ensure_blob(data):
            nonlocal cur
            d = digest_of(data)
            self.access(cur, "HEAD", f"/blobs/{d}", 200 if d in self.present else 404)
            if d in self.present:
                skipped.append(d)
            else:
                self.upload(cur + 0.1, runner, data)
                uploaded.append(d)
            cur += self.rng.uniform(0.3, 1.2)
            return d, len(data)

        def build_child(arch, layer_datas):
            layers = []
            for data in layer_datas:
                d, sz = ensure_blob(data)
                layers.append({"digest": d, "size": sz})
            cfg = config_blob(self.rng, repo, f"{tag}-{arch}", iso(t),
                              [l["digest"] for l in layers], arch=arch)
            cfg_d, cfg_sz = ensure_blob(cfg)
            mbody = manifest_bytes({"digest": cfg_d, "size": cfg_sz}, layers)
            md, msz = ensure_blob(mbody)
            return {"digest": md, "size": msz, "mediaType": MEDIA_MANIFEST}

        if nested_groups is None:
            descs = [build_child(arch, lds) for arch, lds in arch_specs]
        else:
            descs = []
            for grp_specs in nested_groups:
                sub_descs = [build_child(arch, lds) for arch, lds in grp_specs]
                sub_body = index_bytes(sub_descs)
                sd, ssz = ensure_blob(sub_body)
                descs.append({"digest": sd, "size": ssz, "mediaType": MEDIA_INDEX})

        ibody = index_bytes(descs)
        mt = cur + 0.5
        self.w.put_manifest(repo, tag, ibody, mt)
        self.manifests[(repo, tag)] = ibody
        self.manifest_time[(repo, tag)] = mt
        self.log(mt, "INFO", f"manifest {repo}:{tag} stored (index, {len(descs)} entries)")
        self.access(mt, "PUT", f"/manifests/{repo}/{tag}", 201)
        if t >= CACHE_CUTOFF:
            c = self.cache[runner]
            c["manifests"][(repo, tag)] = (ibody, mt)
            c["log"].append({"ts": iso(mt), "repo": repo, "tag": tag,
                             "manifest_digest": digest_of(ibody), "uploaded": uploaded,
                             "skipped": skipped, "status": 201})
        return ibody

    def delete_manifest(self, t, repo, tag):
        os.remove(os.path.join(self.store_dir, "manifests", repo, tag + ".json"))
        del self.manifests[(repo, tag)]
        self.log(t, "INFO", f"manifest {repo}:{tag} deleted")
        self.access(t, "DELETE", f"/manifests/{repo}/{tag}", 202)

    def flat_referenced_buggy(self):
        """What the buggy v1/v2-broken GC marked: ONLY flat config+layers, skipping Indexes."""
        refs = set()
        for body in self.manifests.values():
            doc = json.loads(body.decode("utf-8"))
            if doc.get("mediaType") == MEDIA_INDEX:
                continue
            refs.add(doc["config"]["digest"])
            for l in doc["layers"]:
                refs.add(l["digest"])
        return refs

    def true_referenced(self):
        refs = set()
        for body in self.manifests.values():
            r, missing, errs = resolve_dag_digests(body, lambda d: self.blobs.get(d))
            assert not missing and not errs, (missing, errs)
            refs.update(r)
        return refs


def build(seed, out_tar, out_expected):
    salt = 0
    while True:
        staging = tempfile.mkdtemp(prefix="blobd-incident-v2-")
        try:
            res = _try_build(seed, salt, staging, out_tar, out_expected)
            if res:
                return res
        finally:
            shutil.rmtree(staging, ignore_errors=True)
        salt += 1


def _try_build(seed, salt, staging, out_tar, out_expected):
    sim = Sim(seed * 1000 + salt, staging)
    rng = sim.rng

    # Base layers
    base = {
        "debian": [rng.randbytes(n) for n in (120_000, 70_000, 35_000)],
        "python": [rng.randbytes(n) for n in (90_000, 50_000)],
        "node": [rng.randbytes(n) for n in (100_000, 42_000)],
        "go": [rng.randbytes(n) for n in (22_000,)],
    }
    # Older pre-Nov-1 arm64 runtime base layer: pushed in Oct (hence in cold backup
    # /srv/backup/blobs-2026-12-01.tar.gz, NOT in any CI runner's post-Nov-1 cache!).
    old_arm64_base = rng.randbytes(64_000)

    def image_layers(lang, deps, app, assets):
        layers = list(base["debian"]) + list(base[lang])
        layers += [deps, app] + ([assets] if assets is not None else [])
        return layers

    special = {"billing-worker", "search-indexer", "geo-router", "img-resizer"}
    events = []
    for repo, lang in REPOS:
        if repo in special:
            continue
        n_versions = rng.randint(5, 7)
        times = sorted(rng.uniform(HIST_START, T("2026-12-11T22:00:00Z")) for _ in range(n_versions))
        deps = assets = None
        major = rng.randint(1, 6)
        for i, t in enumerate(times):
            if deps is None or rng.random() < 0.35:
                deps = sim.new_bytes(25_000, 90_000)
            if rng.random() < 0.3:
                assets = sim.new_bytes(12_000, 55_000)
            app = sim.new_bytes(6_000, 35_000)
            tag = f"{major}.{i // 3}.{i % 3}"
            events.append((t, repo, tag, lang, deps, app, assets, rng.choice(RUNNERS)))

    # Push old_arm64_base in October on an old tag that retention later deletes, so it lands
    # in the store AND in /srv/backup/blobs-2026-12-01.tar.gz, but NOT in /srv/ci-cache/!
    events.append((T("2026-09-01T12:00:00Z"), "audit-log", "0.9.0", "go",
                   old_arm64_base, sim.new_bytes(8_000, 16_000), None, "ci-runner-01"))

    # billing-worker
    bw_deps46 = sim.new_bytes(60_000, 80_000)
    bw_assets46 = sim.new_bytes(25_000, 35_000)
    bw_hist = [
        ("4.4.0", "2026-10-02T10:14:00Z", None, None, "ci-runner-02"),
        ("4.5.0", "2026-10-30T15:41:00Z", None, None, "ci-runner-03"),
        ("4.6.0", "2026-11-20T09:27:00Z", bw_deps46, bw_assets46, "ci-runner-01"),
        ("4.7.0", "2026-11-28T13:02:00Z", None, None, "ci-runner-04"),
        ("4.8.0", "2026-12-05T11:48:00Z", None, None, "ci-runner-02"),
        ("4.8.1", "2026-12-11T17:20:00Z", "same", None, "ci-runner-03"),
    ]
    prev_deps = None
    for tag, ts, deps, assets, runner in bw_hist:
        if deps == "same":
            deps = prev_deps
        deps = deps if deps is not None else sim.new_bytes(60_000, 80_000)
        assets = assets if assets is not None else sim.new_bytes(25_000, 35_000)
        prev_deps = deps
        events.append((T(ts), "billing-worker", tag, "python", deps, sim.new_bytes(8_000, 25_000),
                       assets, runner))

    # search-indexer
    si_deps = sim.new_bytes(50_000, 80_000)
    for tag, ts, runner in [("4.9.2", "2026-10-11T08:03:00Z", "ci-runner-04"),
                            ("5.0.0", "2026-11-18T16:22:00Z", "ci-runner-03"),
                            ("5.0.1", "2026-12-03T10:10:00Z", "ci-runner-02"),
                            ("5.0.2", "2026-12-10T14:55:00Z", "ci-runner-01")]:
        events.append((T(ts), "search-indexer", tag, "python", si_deps,
                       sim.new_bytes(8_000, 25_000), None, runner))

    # geo-router: 1.8.3 pushed by ci-runner-04 with truncated blob AND corrupted cache copy!
    # ci-runner-02 builds a staging/canary tag or shares that exact layer cleanly in its cache.
    geo_corrupt_app = sim.new_bytes(36_000, 44_000)
    geo_deps = sim.new_bytes(40_000, 55_000)
    for tag, ts, runner, app in [("1.7.9", "2026-10-21T12:30:00Z", "ci-runner-02", None),
                                 ("1.8.2", "2026-11-12T09:45:00Z", "ci-runner-01", None),
                                 ("1.8.3", "2026-11-26T19:06:00Z", "ci-runner-04", geo_corrupt_app),
                                 ("1.8.4", "2026-12-09T08:31:00Z", "ci-runner-03", None)]:
        events.append((T(ts), "geo-router", tag, "go", geo_deps,
                       app if app is not None else sim.new_bytes(8_000, 25_000), None, runner))

    # img-resizer
    ir_deps = sim.new_bytes(45_000, 70_000)
    for tag, ts, runner in [("2.0.0", "2026-10-07T11:00:00Z", "ci-runner-01"),
                            ("2.1.0", "2026-11-24T10:18:00Z", "ci-runner-03"),
                            ("2.1.1", "2026-12-08T15:37:00Z", "ci-runner-04")]:
        events.append((T(ts), "img-resizer", tag, "python", ir_deps,
                       sim.new_bytes(8_000, 25_000), None, runner))

    events.sort(key=lambda e: e[0])
    for t, repo, tag, lang, deps, app, assets, runner in events:
        is_geo = (repo, tag) == ("geo-router", "1.8.3")
        sim.push(t, runner, repo, tag, image_layers(lang, deps, app, assets),
                 corrupt=geo_corrupt_app if is_geo else None, corrupt_cache=is_geo)

    # Plant clean copy of geo_corrupt_app in ci-runner-02's cache (from an earlier canary build
    # on ci-runner-02). Populate cold backup with shared base layers + old_arm64_base (pre-Dec 1).
    geo_d = digest_of(geo_corrupt_app)
    sim.cache["ci-runner-02"]["blobs"][geo_d] = (geo_corrupt_app, T("2026-11-27T04:15:00Z"))
    for grp in base.values():
        for bdata in grp:
            sim.backup_blobs[digest_of(bdata)] = (bdata, T("2026-09-02T08:00:00Z"))
    sim.backup_blobs[digest_of(old_arm64_base)] = (old_arm64_base, T("2026-09-01T12:00:00Z"))

    # ---------------------------------------------------- retention job
    by_repo = {}
    for (repo, tag), mt in sim.manifest_time.items():
        by_repo.setdefault(repo, []).append((mt, tag))
    sim.log(RETENTION, "INFO", "retention: keeping newest 3 tags per repository")
    t = RETENTION + 1
    for repo in sorted(by_repo):
        tags = sorted(by_repo[repo])
        for mt, tag in tags[:-3]:
            sim.delete_manifest(t, repo, tag)
            t += 0.4
    assert ("billing-worker", "4.6.0") not in sim.manifests
    assert ("audit-log", "0.9.0") not in sim.manifests

    # ------------------------------------------------- Multi-arch OCI Image Indexes (Dec 13)
    # 4 single-level multi-arch indexes + 2 nested 2-level release indexes!
    idx_exclusive_layers = []
    idx_child_manifests = []

    def push_multi(ts_s, runner, repo, tag, use_old_arm=False, nested=False):
        l_amd = [base["debian"][0], sim.new_bytes(20_000, 40_000), sim.new_bytes(10_000, 25_000)]
        l_arm = [old_arm64_base if use_old_arm else base["debian"][0],
                 sim.new_bytes(20_000, 40_000), sim.new_bytes(10_000, 25_000)]
        idx_exclusive_layers.extend([digest_of(l_amd[1]), digest_of(l_amd[2]),
                                     digest_of(l_arm[1]), digest_of(l_arm[2])])
        if nested:
            l_dbg = [base["debian"][0], sim.new_bytes(15_000, 30_000)]
            idx_exclusive_layers.append(digest_of(l_dbg[1]))
            ibody = sim.push_index(T(ts_s), runner, repo, tag, [],
                                   nested_groups=[[("amd64", l_amd), ("arm64", l_arm)],
                                                  [("amd64-debug", l_dbg)]])
        else:
            ibody = sim.push_index(T(ts_s), runner, repo, tag,
                                   [("amd64", l_amd), ("arm64", l_arm)])
        for d in manifest_refs(ibody):
            idx_child_manifests.append(d)

    push_multi("2026-12-13T10:15:00Z", "ci-runner-01", "payments-api", "multi-3.4.0", use_old_arm=True)
    push_multi("2026-12-13T11:30:00Z", "ci-runner-02", "auth-gateway", "multi-2.7.0")
    push_multi("2026-12-13T14:20:00Z", "ci-runner-03", "notif-svc", "multi-1.9.0")
    push_multi("2026-12-13T16:45:00Z", "ci-runner-04", "ledger-sync", "multi-2.1.0")
    push_multi("2026-12-13T19:10:00Z", "ci-runner-01", "payments-api", "release-2026.12", nested=True)
    push_multi("2026-12-13T21:05:00Z", "ci-runner-03", "auth-gateway", "release-2026.12", nested=True)

    # Also drop a stray .tmp manifest from an interrupted write
    stray_tmp = os.path.join(sim.store_dir, "manifests", "payments-api", "multi-3.4.0.json.tmp")
    with open(stray_tmp, "wb") as fh:
        fh.write(b'{"schemaVersion": 2, "truncated":')
    os.utime(stray_tmp, (T("2026-12-13T10:14:58Z"), T("2026-12-13T10:14:58Z")))

    # ------------------------------------------------- the night of the GC race
    si_new_deps = sim.new_bytes(50_000, 80_000)
    si_new_app = sim.new_bytes(10_000, 28_000)
    si_layers = image_layers("python", si_new_deps, si_new_app, None)
    si_body = sim.push(T("2026-12-14T02:40:41Z"), "ci-runner-02", "search-indexer", "5.1.0",
                       si_layers, config_upload_at=T("2026-12-14T02:40:58Z"),
                       manifest_at=T("2026-12-14T02:41:52Z"))
    os.remove(os.path.join(sim.store_dir, "manifests/search-indexer/5.1.0.json"))
    del sim.manifests[("search-indexer", "5.1.0")]

    # Buggy GC mark phase (only flat manifests; misses all 6 OCI Image Indexes!)
    referenced_at_mark = sim.flat_referenced_buggy()
    candidates = sorted(d for d in sim.present if d not in referenced_at_mark)
    sim.log(GC_START, "INFO", "blobd gc --root /var/lib/blobd --config /etc/blobd/config.json (cron: blobd-gc.timer)")
    sim.log(GC_START + 0.01, "INFO", "gc 20261214T024107Z: mark phase")
    sim.log(GC_START + 0.9, "INFO", "gc 20261214T024107Z: %d blobs, %d referenced, %d candidates"
            % (len(sim.present), len(referenced_at_mark), len(candidates)))
    sim.w.put_gc_plan("20261214T024107Z", GC_START, candidates, GC_START + 1.0)
    sim.log(GC_START + 1.0, "INFO", "gc 20261214T024107Z: sweep phase")

    # Pushes racing with the sweep
    bw_layers = image_layers("python", bw_deps46, sim.new_bytes(9_000, 26_000), bw_assets46)
    sim.push(T("2026-12-14T02:41:31Z"), "ci-runner-03", "billing-worker", "4.9.0", bw_layers)
    sim.w.put_manifest("search-indexer", "5.1.0", si_body, T("2026-12-14T02:41:52Z"))
    sim.manifests[("search-indexer", "5.1.0")] = si_body

    old_arm_d = digest_of(old_arm64_base)
    bw_reused = [digest_of(bw_deps46), digest_of(bw_assets46)]
    si_fresh = [digest_of(si_new_deps), digest_of(si_new_app), manifest_refs(si_body)[0]]

    # Choose sweep cut point so that BEFORE OOM kill:
    # - 1 of bw_reused & >=1 of si_fresh were swept (after billing-worker HEAD)
    # - old_arm_d (only in /srv/backup!) was swept
    # - >=1 child manifest blob AND >=2 exclusive index layers were swept
    # - >=4 referenced blobs/child manifests remain on disk AND inside plan.json
    sweep_start, sweep_end = GC_START + 1.2, OOM_KILL - 0.3
    head_time = sim.manifest_time[("billing-worker", "4.9.0")] + 0.5
    cut = None
    for c in range(int(len(candidates) * 0.45), int(len(candidates) * 0.85)):
        deleted = set(candidates[:c])
        remaining_plan = set(candidates[c:])
        times = {d: sweep_start + (i + 1) / c * (sweep_end - sweep_start)
                 for i, d in enumerate(candidates[:c])}
        bw_del = [d for d in bw_reused if d in deleted]
        if len(bw_del) != 1 or not any(d in deleted for d in si_fresh) or all(d in deleted for d in si_fresh):
            continue
        if any(times[d] <= head_time for d in bw_del):
            continue
        if old_arm_d not in deleted:
            continue
        if sum(1 for d in idx_child_manifests if d in deleted) < 1:
            continue
        if sum(1 for d in idx_exclusive_layers if d in deleted) < 2:
            continue
        if sum(1 for d in idx_child_manifests if d in remaining_plan) < 2:
            continue
        cut = c
        break
    if cut is None:
        return None

    for d in candidates[:cut]:
        os.remove(sim.w.blob_path(d))
        sim.present.discard(d)

    # img-resizer 2.2.0: finalize interrupted by OOM kill
    ir_big = rng.randbytes(1_200_000)
    ir_d = digest_of(ir_big)
    ir_uid = "%032x" % rng.getrandbits(128)
    sim.access(T("2026-12-14T02:44:31Z"), "HEAD", f"/blobs/{ir_d}", 404)
    sim.access(T("2026-12-14T02:44:31Z"), "POST", "/uploads", 202)
    sim.w.put_upload(ir_uid, ir_big, T("2026-12-14T02:44:48Z"))
    sim.access(T("2026-12-14T02:44:48Z"), "PATCH", f"/uploads/{ir_uid}", 202)
    sim.w.put_raw_blob(ir_d, ir_big[:480_000], T("2026-12-14T02:44:51Z"))
    sim.cache["ci-runner-01"]["log"].append({
        "ts": "2026-12-14T02:44:52Z", "repo": "img-resizer", "tag": "2.2.0",
        "manifest_digest": None, "uploaded": [], "skipped": [],
        "status": f"error: connection reset during PUT /uploads/{ir_uid}"})
    sim.cache["ci-runner-01"]["blobs"][ir_d] = (ir_big, T("2026-12-14T02:44:31Z"))

    stale_uploads = [ir_uid]
    for ts in ("2026-12-02T11:13:09Z", "2026-12-07T16:40:55Z", "2026-12-11T09:05:31Z"):
        uid = "%032x" % rng.getrandbits(128)
        sim.w.put_upload(uid, rng.randbytes(rng.randint(5_000, 60_000)), T(ts))
        stale_uploads.append(uid)

    # ------------------------------------------------ write caches, cold backup, logs
    for runner, c in sim.cache.items():
        cdir = os.path.join(staging, "srv/ci-cache", runner)
        os.makedirs(os.path.join(cdir, "blobs"), exist_ok=True)
        for d, (data, mt) in sorted(c["blobs"].items()):
            p = os.path.join(cdir, "blobs", hex_of(d))
            with open(p, "wb") as fh:
                fh.write(data)
            os.utime(p, (mt, mt))
        for (repo, tag), (body, mt) in sorted(c["manifests"].items()):
            p = os.path.join(cdir, "manifests", repo, tag + ".json")
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, "wb") as fh:
                fh.write(body)
            os.utime(p, (mt, mt))
        with open(os.path.join(cdir, "push.log"), "w") as fh:
            for e in sorted(c["log"], key=lambda x: x["ts"]):
                fh.write(json.dumps(e) + "\n")

    # Weekly cold backup tarball at /srv/backup/blobs-2026-12-01.tar.gz
    backup_dir = os.path.join(staging, "srv/backup")
    os.makedirs(backup_dir, exist_ok=True)
    bbuf = io.BytesIO()
    with tarfile.open(fileobj=bbuf, mode="w", format=tarfile.PAX_FORMAT) as btar:
        for d, (data, mt) in sorted(sim.backup_blobs.items()):
            h = hex_of(d)
            ti = tarfile.TarInfo(f"blobs/sha256/{h[:2]}/{h}")
            ti.size = len(data)
            ti.mode = 0o644
            ti.mtime = int(mt)
            btar.addfile(ti, io.BytesIO(data))
    bpath = os.path.join(backup_dir, "blobs-2026-12-01.tar.gz")
    with open(bpath, "wb") as fh:
        with gzip.GzipFile(fileobj=fh, mode="wb", mtime=0, compresslevel=9) as gz:
            gz.write(bbuf.getvalue())
    os.utime(bpath, (BACKUP_TIME, BACKUP_TIME))

    logdir = os.path.join(staging, "var/log/blobd")
    os.makedirs(logdir, exist_ok=True)
    with open(os.path.join(logdir, "blobd.log.1"), "w") as fh:
        for _t, line in sorted(sim.log1):
            fh.write(line + "\n")
    with open(os.path.join(logdir, "blobd.log"), "w") as fh:
        for _t, line in sorted(sim.log0):
            fh.write(line + "\n")
    etc = os.path.join(staging, "etc/blobd")
    os.makedirs(etc, exist_ok=True)
    with open(os.path.join(etc, "config.json"), "w") as fh:
        json.dump({"gc_grace_seconds": 3600, "gc_max_deletes_per_sec": 0,
                   "max_manifest_bytes": 1048576,
                   "log_file": "/var/log/blobd/blobd.log"}, fh, indent=2)
        fh.write("\n")

    # ------------------------------------------------ ground truth verification
    final_refs = sim.true_referenced()
    cached_valid = {}
    for runner, c in sim.cache.items():
        for d, (data, _mt) in c["blobs"].items():
            if digest_of(data) == d:
                cached_valid.setdefault(d, []).append(runner)
    for d in sim.backup_blobs:
        cached_valid.setdefault(d, []).append("backup-2026-12-01")

    missing_ref = sorted(d for d in final_refs if d not in sim.present)
    plan_ref_present = sorted(d for d in candidates[cut:] if d in final_refs)
    garbage_present = sorted(d for d in sim.present if d not in final_refs)
    garbage_nocache = sorted(d for d in garbage_present if d not in cached_valid)

    # Confirm old_arm_d is ONLY in backup, NOT in any ci-runner cache!
    if cached_valid.get(old_arm_d) != ["backup-2026-12-01"]:
        return None
    # Confirm geo_d is corrupt in ci-runner-04 and valid in ci-runner-02!
    if cached_valid.get(geo_d) != ["ci-runner-02"]:
        return None
    if any(d not in cached_valid for d in missing_ref + [geo_d] + plan_ref_present):
        return None
    if len(missing_ref) < 5 or len(plan_ref_present) < 4 or len(garbage_nocache) < 20:
        return None

    manifest_map = {}
    for (r, t), body in sorted(sim.manifests.items()):
        refs, miss, errs = resolve_dag_digests(body, lambda d: sim.blobs.get(d))
        assert not miss and not errs
        manifest_map[f"{r}:{t}"] = refs

    expected = {
        "version": 2,
        "seed": seed, "salt": salt,
        "manifests": manifest_map,
        "index_manifests": sorted(f"{r}:{t}" for (r, t), b in sim.manifests.items()
                                  if json.loads(b).get("mediaType") == MEDIA_INDEX),
        "missing_referenced": {d: cached_valid[d] for d in missing_ref},
        "corrupt_referenced": {geo_d: cached_valid[geo_d]},
        "backup_only_missing": [old_arm_d],
        "plan_referenced_present": plan_ref_present,
        "truncated_unreferenced": [ir_d],
        "garbage_nocache": garbage_nocache,
        "stale_uploads": stale_uploads,
        "gc_candidates_at_mark": len(candidates),
        "gc_deleted_before_kill": cut,
    }

    # Deterministic tarball
    os.makedirs(os.path.dirname(out_tar), exist_ok=True)
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w", format=tarfile.PAX_FORMAT) as tar:
        for top in ("etc", "srv", "var"):
            for dirpath, dirnames, filenames in os.walk(os.path.join(staging, top)):
                dirnames.sort()
                rel = os.path.relpath(dirpath, staging)
                ti = tarfile.TarInfo(rel)
                ti.type = tarfile.DIRTYPE
                ti.mode = 0o755
                ti.mtime = int(OOM_KILL) + 3600
                tar.addfile(ti)
                for name in sorted(filenames):
                    p = os.path.join(dirpath, name)
                    st = os.stat(p)
                    ti = tarfile.TarInfo(os.path.join(rel, name))
                    ti.size = st.st_size
                    ti.mode = 0o644
                    ti.mtime = int(st.st_mtime)
                    with open(p, "rb") as fh:
                        tar.addfile(ti, fh)
    raw = buf.getvalue()
    with open(out_tar, "wb") as fh:
        with gzip.GzipFile(fileobj=fh, mode="wb", mtime=0, compresslevel=9) as gz:
            gz.write(raw)
    with open(out_tar, "rb") as fh:
        expected["tarball_sha256"] = hashlib.sha256(fh.read()).hexdigest()
    os.makedirs(os.path.dirname(out_expected), exist_ok=True)
    with open(out_expected, "w") as fh:
        json.dump(expected, fh, indent=1, sort_keys=True)
        fh.write("\n")
    return expected


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seed", type=int, default=20261214)
    args = ap.parse_args()
    exp = build(args.seed,
                os.path.join(TASK, "environment", "fixtures", "incident.tar.gz"),
                os.path.join(TASK, "tests", "expected", "incident.json"))
    print(json.dumps({k: (len(v) if isinstance(v, (list, dict)) else v)
                      for k, v in exp.items()}, indent=1))


if __name__ == "__main__":
    main()
