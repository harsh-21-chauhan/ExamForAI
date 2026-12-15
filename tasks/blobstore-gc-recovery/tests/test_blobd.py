"""Hidden verifier for blobstore-gc-recovery (v2).

18 tests across 8 criteria (C1..C8).  All hidden scenarios are deterministically
seeded and never visible inside the agent image.
"""
import hashlib
import json
import os
import random
import threading
import time

import pytest

from harness import (MemorySampler, MiB, copy_store, kill_proc_group,
                     run_gc_cli, sha, spawn_gc_cli, write_config)
from scenario import (DAY, MEDIA_INDEX, MEDIA_MANIFEST, StoreWriter,
                      config_blob, file_digest, index_bytes, make_store,
                      manifest_bytes, scan_store)

PROD = "/var/lib/blobd"
with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "expected",
                       "incident.json")) as _fh:
    EXPECTED = json.load(_fh)


def split_key(key):
    repo, tag = key.split(":", 1)
    return repo, tag


def push_fresh(client, rng, repo, tag, extra=()):
    """Upload a fresh layer + config and push an Image Manifest that also
    references (digest, size) pairs in `extra`.  Returns (status, [all_digests])."""
    layer = rng.randbytes(rng.randint(1024, 4096))
    assert client.upload(layer) == 201
    layers = [{"digest": d, "size": s} for d, s in extra]
    layers.append({"digest": sha(layer), "size": len(layer)})
    cfg = config_blob(rng, repo, tag, "2026-12-15T00:00:00Z", [l["digest"] for l in layers])
    assert client.upload(cfg) == 201
    body = manifest_bytes({"digest": sha(cfg), "size": len(cfg)}, layers)
    status = client.push(repo, tag, body)[0]
    return status, sorted({sha(cfg)} | {l["digest"] for l in layers})


def push_fresh_index(client, rng, repo, tag, extra=()):
    """Upload child manifests (whose layers include `extra` reused digests) as
    blobs, then PUT an OCI Image Index referencing them.  Returns (status, [all_transitive_digests])."""
    child_descs = []
    all_refs = set()
    for arch in ("amd64", "arm64"):
        layer = rng.randbytes(rng.randint(1024, 3072))
        assert client.upload(layer) == 201
        layers = [{"digest": d, "size": s} for d, s in (extra if arch == "amd64" else ())]
        layers.append({"digest": sha(layer), "size": len(layer)})
        cfg = config_blob(rng, repo, f"{tag}-{arch}", "2026-12-15T00:00:00Z",
                          [l["digest"] for l in layers], arch=arch)
        assert client.upload(cfg) == 201
        mbody = manifest_bytes({"digest": sha(cfg), "size": len(cfg)}, layers)
        assert client.upload(mbody) == 201
        md = sha(mbody)
        child_descs.append({"digest": md, "size": len(mbody), "mediaType": MEDIA_MANIFEST})
        all_refs.update([md, sha(cfg)] + [l["digest"] for l in layers])
    ibody = index_bytes(child_descs)
    status = client.push(repo, tag, ibody)[0]
    return status, sorted(all_refs)


def broken_refs(client, manifests):
    bad = []
    for key, refs in manifests.items():
        for d in refs:
            st, got, _size = client.blob_digest(d)
            if st != 200:
                bad.append((key, d, f"GET -> {st}"))
                break
            if got != d:
                bad.append((key, d, f"content hashes to {got}"))
                break
    return bad


def disk_problems(root, manifests):
    _raw, _trefs, blobs, errs = scan_store(root)
    problems = list(errs)
    for key, refs in manifests.items():
        for d in refs:
            if d not in blobs:
                problems.append((key, d, "missing on disk"))
    for d, path in blobs.items():
        if file_digest(path) != d:
            problems.append(("<store>", d, "file content does not match its name"))
    return problems


def write_garbage(writer, rng, n, age=5 * DAY, size=(256, 1024)):
    now = time.time()
    out = []
    for _ in range(n):
        data = rng.randbytes(rng.randint(*size))
        out.append((writer.put_blob(data, now - age), len(data)))
    return out


def gen_chunks(seed, total, chunk=MiB):
    rng = random.Random(seed)
    block = rng.randbytes(chunk)
    sent = 0
    i = 0
    while sent < total:
        n = min(chunk, total - sent)
        rot = (i * 7919) % chunk
        yield (block[rot:] + block[:rot])[:n]
        sent += n
        i += 1


def stream_digest(seed, total):
    h = hashlib.sha256()
    for piece in gen_chunks(seed, total):
        h.update(piece)
    return "sha256:" + h.hexdigest()


# ======================================================== C1 production store
@pytest.fixture(scope="module")
def prod_scan():
    assert os.path.isdir(os.path.join(PROD, "blobs")), "production store missing"
    return scan_store(PROD)


def test_c1_manifests_preserved(prod_scan):
    raw_manifests, trans_refs, _blobs, errs = prod_scan
    missing = [k for k in EXPECTED["manifests"] if split_key(k) not in raw_manifests]
    assert not missing, f"manifests deleted from production store: {missing}"
    assert not errs, f"broken manifest/index DAG on disk: {errs[:5]}"
    changed = [k for k, refs in EXPECTED["manifests"].items()
               if sorted(trans_refs[split_key(k)]) != sorted(refs)]
    assert not changed, f"manifests/indexes changed or incomplete: {changed}"


def test_c1_referenced_blobs_present(prod_scan):
    _raw, _trefs, blobs, _errs = prod_scan
    needed = {d for refs in EXPECTED["manifests"].values() for d in refs}
    missing = sorted(needed - set(blobs))
    assert not missing, f"{len(missing)} direct/transitive blobs still missing: {missing[:5]}"


def test_c1_every_blob_matches_its_digest(prod_scan):
    _raw, _trefs, blobs, _errs = prod_scan
    bad = sorted(d for d, p in blobs.items() if file_digest(p) != d)
    assert not bad, f"blob files whose content does not match their name: {bad}"


def test_c1_garbage_and_stale_uploads_removed(prod_scan):
    _raw, _trefs, blobs, _errs = prod_scan
    left = [d for d in EXPECTED["garbage_nocache"] if d in blobs]
    assert not left, f"{len(left)} unreferenced expired blobs were not collected"
    udir = os.path.join(PROD, "uploads")
    present = set(os.listdir(udir)) if os.path.isdir(udir) else set()
    stale = [u for u in EXPECTED["stale_uploads"] if u in present]
    assert not stale, f"abandoned upload sessions not collected: {stale}"


def test_c1_daemon_serves_production_store(work):
    root = os.path.join(work.path, "prod")
    copy_store(PROD, root)
    dm = work.daemon(root, grace=3600).start()
    c = dm.client()
    listed = c.manifests()
    absent = [k for k in EXPECTED["manifests"] if split_key(k) not in listed]
    assert not absent, f"GET /manifests does not list {absent}"
    # Run an external `blobd gc` against the repaired production store: it must NOT break any index/manifest!
    rc, out, err = run_gc_cli(root, dm.config)
    assert rc == 0, f"blobd gc exited {rc}: {err}"
    bad = broken_refs(c, EXPECTED["manifests"])
    assert not bad, f"not pullable through blobd after external GC: {bad[:5]}"
    assert disk_problems(root, EXPECTED["manifests"]) == []


# ==================================== C2 online multi-process GC & OCI indexes
def _run_concurrent_gc_race(work, uidgid, seed, use_external_gc):
    uid, gid = uidgid
    rng = random.Random(seed)
    root = work.dir("store")
    info = make_store(root, seed, uid=uid, gid=gid, now=time.time(), n_indexes=3, n_garbage=40)
    writer = StoreWriter(root, uid, gid)
    dm = work.daemon(root, grace=600).start()
    acked = dict(info["manifests"])
    stats = {"reused_acked": 0, "index_reused_acked": 0, "fresh_acked": 0, "rejected": 0}
    for rnd in range(2):
        pool = write_garbage(writer, rng, 3500)
        rng.shuffle(pool)
        pool_lock = threading.Lock()
        gc_done = threading.Event()
        stop_at = [float("inf")]
        results, errors = [], []

        def pusher(tid, rnd=rnd, pool=pool, pool_lock=pool_lock, gc_done=gc_done,
                   stop_at=stop_at, results=results, errors=errors):
            prng = random.Random(seed + rnd * 1000 + tid)
            c = dm.client(timeout=300)
            i = 0
            while not (gc_done.is_set() and time.time() > stop_at[0]):
                with pool_lock:
                    if len(pool) < 2:
                        break
                    picks = [pool.pop(), pool.pop()]
                is_idx = (tid % 2 == 1)
                tag = f"r{rnd}-t{tid}-{i}"
                i += 1
                try:
                    reuse = all(c.head(d) == 200 for d, _s in picks)
                    if is_idx:
                        st, refs = push_fresh_index(c, prng, "race-idx", tag, picks if reuse else ())
                    else:
                        st, refs = push_fresh(c, prng, "race", tag, picks if reuse else ())
                    results.append(("race-idx" if is_idx else "race", tag, is_idx, reuse, st, refs))
                except Exception as exc:  # noqa: BLE001
                    errors.append(f"{tag}: {exc!r}")

        threads = [threading.Thread(target=pusher, args=(t,)) for t in range(6)]
        for t in threads:
            t.start()
        time.sleep(0.05)
        if use_external_gc:
            rc, out, err = run_gc_cli(root, dm.config, timeout=600)
            gc_ok = (rc == 0)
            gc_msg = f"blobd gc rc={rc} err={err[:300]}"
        else:
            st, doc = dm.client(timeout=600).gc()
            gc_ok = (st == 200)
            gc_msg = f"POST /admin/gc -> {st} {doc}"
        stop_at[0] = time.time() + 0.4
        gc_done.set()
        for t in threads:
            t.join(timeout=600)
        assert gc_ok, gc_msg
        assert not errors, f"client errors during concurrent GC: {errors[:3]}"
        for repo, tag, is_idx, reuse, st, refs in results:
            if not reuse:
                assert st == 201, f"fresh push {repo}:{tag} returned {st} during GC"
                stats["fresh_acked"] += 1
            elif st == 201:
                if is_idx:
                    stats["index_reused_acked"] += 1
                else:
                    stats["reused_acked"] += 1
            else:
                assert st == 400, f"push {repo}:{tag} returned unexpected {st}"
                stats["rejected"] += 1
            if st == 201:
                acked[(repo, tag)] = refs
        bad = broken_refs(dm.client(), {k: v for k, v in acked.items() if k[0].startswith("race")})
        assert not bad, (f"round {rnd} ({'external blobd gc' if use_external_gc else 'HTTP gc'}): "
                         f"201-acked manifests/indexes lost blobs to concurrent GC: {bad[:5]} ({stats})")
    assert stats["fresh_acked"] >= 2 and (stats["reused_acked"] + stats["index_reused_acked"]) >= 1, stats
    dm.restart()
    assert broken_refs(dm.client(), acked) == []
    assert disk_problems(root, acked) == []


def test_c2_http_gc_concurrent_with_pushes_and_indexes(work, uidgid):
    _run_concurrent_gc_race(work, uidgid, 4242, use_external_gc=False)


def test_c2_external_gc_process_concurrent_with_serve(work, uidgid):
    _run_concurrent_gc_race(work, uidgid, 5252, use_external_gc=True)


def test_c2_grace_period_and_refinalize(work, uidgid):
    uid, gid = uidgid
    rng = random.Random(99)
    root = work.dir("store")
    info = make_store(root, 99, uid=uid, gid=gid, now=time.time(), n_indexes=2, n_garbage=120)
    dm = work.daemon(root, grace=600).start()
    c = dm.client()
    fresh = rng.randbytes(3000)
    assert c.upload(fresh) == 201
    refin_d = info["garbage"][0]
    refin_bytes = open(StoreWriter(root).blob_path(refin_d), "rb").read()
    assert c.upload(refin_bytes) == 201
    rc, _out, err = run_gc_cli(root, dm.config)
    assert rc == 0, err
    assert c.head(sha(fresh)) == 200, "freshly uploaded blob deleted within grace period"
    assert c.head(refin_d) == 200, "re-finalized blob deleted within grace period"
    st, _refs = push_fresh(c, rng, "late", "1.0.0",
                           [(sha(fresh), len(fresh)), (refin_d, len(refin_bytes))])
    assert st == 201
    remaining = [d for d in info["garbage"][1:] if c.head(d) == 200]
    assert not remaining, f"{len(remaining)} expired unreferenced blobs survived GC"
    assert broken_refs(c, info["manifests"]) == []


# ==================================== C3 non-blocking throttled GC liveness
def test_c3_throttled_gc_does_not_block_serve(work, uidgid):
    """External `blobd gc` throttled at 40 deletes/sec over 160 expired blobs (~4s).
    Concurrent `PUT /manifests` and uploads to `blobd serve` must stay responsive
    (NOT blocked for the 4s sweep), and zero blobs may be lost."""
    uid, gid = uidgid
    rng = random.Random(303)
    root = work.dir("store")
    info = make_store(root, 303, uid=uid, gid=gid, now=time.time(), n_indexes=2, n_garbage=160)
    gc_cfg = write_config(os.path.join(work.path, "logs", "gc-throttled.json"),
                          grace=600, max_deletes_per_sec=40.0)
    dm = work.daemon(root, grace=600, max_deletes_per_sec=40.0).start()

    gc_t0 = time.monotonic()
    gc_proc = spawn_gc_cli(root, gc_cfg)
    time.sleep(0.4)  # let GC enter throttled sweep

    latencies = []
    pushed = {}
    c = dm.client(timeout=60)
    for i in range(8):
        t0 = time.monotonic()
        st, refs = push_fresh(c, rng, "live-during-gc", f"v{i}")
        dt = time.monotonic() - t0
        assert st == 201, f"push v{i} failed with {st}"
        latencies.append(dt)
        pushed[("live-during-gc", f"v{i}")] = refs
        time.sleep(0.15)

    out, err = gc_proc.communicate(timeout=120)
    gc_elapsed = time.monotonic() - gc_t0
    assert gc_proc.returncode == 0, f"throttled blobd gc failed: {err.decode('utf-8', 'replace')}"
    assert gc_elapsed >= 2.5, (f"gc_max_deletes_per_sec=40 was not respected: 160 deletes "
                               f"finished in {gc_elapsed:.2f}s (expected >= 2.5s)")
    max_lat = max(latencies)
    assert max_lat < 1.5, (f"concurrent PUT /manifests blocked during throttled GC: "
                           f"max latency {max_lat:.2f}s (latencies={[round(x,2) for x in latencies]}, "
                           f"gc_elapsed={gc_elapsed:.2f}s)")
    expected = {**info["manifests"], **pushed}
    assert broken_refs(c, expected) == []
    left = [d for d in info["garbage"] if c.head(d) == 200]
    assert not left, f"{len(left)} expired blobs left after throttled GC"


# ==================================== C4 transitive OCI DAG & cycle safety
def test_c4_incomplete_manifest_and_index_rejected(work, uidgid):
    uid, gid = uidgid
    rng = random.Random(404)
    root = work.dir("store")
    make_store(root, 404, uid=uid, gid=gid, now=time.time(), n_indexes=1, n_garbage=5)
    dm = work.daemon(root).start()
    c = dm.client()

    # 1. Direct missing blob
    layer = rng.randbytes(2048)
    assert c.upload(layer) == 201
    ghost = sha(b"missing-direct-" + rng.randbytes(16))
    cfg = config_blob(rng, "p", "1", "2026-12-15T00:00:00Z", [sha(layer), ghost])
    assert c.upload(cfg) == 201
    bad_m = manifest_bytes({"digest": sha(cfg), "size": len(cfg)},
                           [{"digest": sha(layer), "size": len(layer)},
                            {"digest": ghost, "size": 10}])
    assert c.push("p", "1", bad_m)[0] == 400
    assert c.req("GET", "/manifests/p/1")[0] == 404

    # 2. Descriptor size mismatch on existing blob -> 400
    bad_sz = manifest_bytes({"digest": sha(cfg), "size": len(cfg)},
                            [{"digest": sha(layer), "size": len(layer) + 99}])
    assert c.push("p", "bad-size", bad_sz)[0] == 400
    assert c.req("GET", "/manifests/p/bad-size")[0] == 404

    # 3. Image Index referencing missing child manifest -> 400
    idx_missing_child = index_bytes([{"digest": ghost, "size": 123, "mediaType": MEDIA_MANIFEST}])
    assert c.push("p", "idx-miss", idx_missing_child)[0] == 400

    # 4. Image Index whose child manifest blob EXISTS, but a transitive layer inside it is MISSING -> 400
    assert c.upload(bad_m) == 201
    idx_missing_trans = index_bytes([{"digest": sha(bad_m), "size": len(bad_m),
                                      "mediaType": MEDIA_MANIFEST}])
    assert c.push("p", "idx-trans-miss", idx_missing_trans)[0] == 400
    assert c.req("GET", "/manifests/p/idx-trans-miss")[0] == 404


def test_c4_nested_index_depth_and_cycle_safety(work, uidgid):
    uid, gid = uidgid
    rng = random.Random(405)
    root = work.dir("store")
    make_store(root, 405, uid=uid, gid=gid, now=time.time(), n_indexes=0, n_garbage=10)
    dm = work.daemon(root, grace=0).start()
    c = dm.client()

    # Build a valid 3-level nested index (depth 0 -> 1 -> 2 -> leaf manifest)
    layer = rng.randbytes(1500)
    cfg = config_blob(rng, "nest", "v3", "2026-12-15T00:00:00Z", [sha(layer)])
    assert c.upload(layer) == 201 and c.upload(cfg) == 201
    leaf = manifest_bytes({"digest": sha(cfg), "size": len(cfg)},
                          [{"digest": sha(layer), "size": len(layer)}])
    assert c.upload(leaf) == 201
    cur = leaf
    chain = [sha(layer), sha(cfg), sha(leaf)]
    for lvl in range(3):
        idx = index_bytes([{"digest": sha(cur), "size": len(cur),
                            "mediaType": MEDIA_MANIFEST if lvl == 0 else MEDIA_INDEX}])
        if lvl < 2:
            assert c.upload(idx) == 201
            chain.append(sha(idx))
        cur = idx
    assert c.push("nest", "v3", cur)[0] == 201

    # Verify GC with grace=0 preserves ALL blobs across the 3-level nested index!
    rc, _out, err = run_gc_cli(root, dm.config)
    assert rc == 0, err
    assert broken_refs(c, {("nest", "v3"): chain}) == []

    # Exceed max nesting depth (depth 9 > 8) -> 400
    cur2 = leaf
    for lvl in range(10):
        idx = index_bytes([{"digest": sha(cur2), "size": len(cur2),
                            "mediaType": MEDIA_MANIFEST if lvl == 0 else MEDIA_INDEX}])
        if lvl < 9:
            assert c.upload(idx) == 201
        cur2 = idx
    assert c.push("nest", "too-deep", cur2)[0] == 400

    # Cyclic index on disk (A -> B -> A planted in blobs) -> PUT must return 400, NOT 500/crash!
    w = StoreWriter(root, uid, gid)
    da = "sha256:" + "a" * 64
    db = "sha256:" + "b" * 64
    body_a = index_bytes([{"digest": db, "size": 176, "mediaType": MEDIA_INDEX}])
    body_b = index_bytes([{"digest": da, "size": len(body_a), "mediaType": MEDIA_INDEX}])
    body_a = index_bytes([{"digest": db, "size": len(body_b), "mediaType": MEDIA_INDEX}])
    w.put_raw_blob(da, body_a)
    w.put_raw_blob(db, body_b)
    top_cyc = index_bytes([{"digest": da, "size": len(body_a), "mediaType": MEDIA_INDEX}])
    st = c.push("nest", "cycle", top_cyc)[0]
    assert st == 400, f"cyclic index returned {st} (expected 400)"
    assert c.req("GET", "/health")[0] == 200


# ==================================== C5 crash safety (serve + external gc)
def test_c5_stale_gc_state_not_replayed(work, uidgid):
    uid, gid = uidgid
    root = work.dir("store")
    info = make_store(root, 31337, uid=uid, gid=gid, now=time.time(), n_indexes=2, n_garbage=60)
    _raw, _trefs, blobs, _errs = scan_store(root)
    w = StoreWriter(root, uid, gid)
    w.put_gc_plan("20261201T000000Z", time.time() - 3 * DAY, sorted(blobs))
    dm = work.daemon(root).start()
    c = dm.client()
    assert disk_problems(root, info["manifests"]) == [], "referenced blobs deleted at startup"
    assert broken_refs(c, info["manifests"]) == []
    rc, _out, err = run_gc_cli(root, dm.config)
    assert rc == 0, err
    assert broken_refs(c, info["manifests"]) == []
    dm.restart()
    assert broken_refs(dm.client(), info["manifests"]) == []


def test_c5_sigkill_external_gc_and_serve(work, uidgid):
    uid, gid = uidgid
    rng = random.Random(777)
    root = work.dir("store")
    info = make_store(root, 777, uid=uid, gid=gid, now=time.time(), n_indexes=2, n_garbage=2500)
    expected = dict(info["manifests"])
    dm = work.daemon(root).start()
    for it in range(4):
        c = dm.client(timeout=60)
        if it % 2 == 0:
            st, refs = push_fresh_index(c, rng, "crash-idx", f"it{it}")
            assert st == 201
            expected[("crash-idx", f"it{it}")] = refs
        else:
            st, refs = push_fresh(c, rng, "crash", f"it{it}")
            assert st == 201
            expected[("crash", f"it{it}")] = refs
        gc_proc = spawn_gc_cli(root, dm.config)
        stop = threading.Event()

        def uploader(stop=stop, it=it):
            cc = dm.client(timeout=30)
            prng = random.Random(it)
            while not stop.is_set():
                try:
                    cc.upload(prng.randbytes(2 * MiB))
                except Exception:  # noqa: BLE001
                    return

        t = threading.Thread(target=uploader)
        t.start()
        time.sleep(rng.uniform(0.05, 0.25))
        kill_proc_group(gc_proc)
        if it % 2 == 1:
            dm.kill()
        stop.set()
        t.join(timeout=30)
        if not dm.alive():
            dm.start()
        probs = disk_problems(root, expected)
        assert not probs, f"after SIGKILL #{it}: {probs[:5]}"
        assert broken_refs(dm.client(), expected) == []
    rc, _out, err = run_gc_cli(root, dm.config, timeout=600)
    assert rc == 0, f"final external blobd gc failed after SIGKILL crashes: {err}"
    _raw, _trefs, blobs, _errs = scan_store(root)
    left = [d for d in info["garbage"] if d in blobs]
    assert not left, f"{len(left)} expired blobs survived final GC after crashes"
    assert disk_problems(root, expected) == []


# ==================================== C6 upload integrity & Content-Range
def test_c6_upload_digest_verified(work, uidgid):
    uid, gid = uidgid
    rng = random.Random(5)
    root = work.dir("store")
    info = make_store(root, 5, uid=uid, gid=gid, now=time.time(), n_indexes=1, n_garbage=5)
    dm = work.daemon(root).start()
    c = dm.client()
    good = rng.randbytes(5000)
    claimed = sha(good)
    assert c.upload(good[:4000], digest=claimed) == 400
    assert c.head(claimed) == 404
    existing = next(iter(info["referenced"]))
    before = file_digest(StoreWriter(root).blob_path(existing))
    assert c.upload(rng.randbytes(1000), digest=existing) == 400
    assert file_digest(StoreWriter(root).blob_path(existing)) == before == existing
    uid_ = c.start_upload()
    assert c.patch(uid_, good[:2500]) == 202
    assert c.finish(uid_, claimed, good[2500:]) == 201
    assert c.blob_digest(claimed)[1] == claimed


def test_c6_patch_content_range_and_concurrency(work, uidgid):
    uid, gid = uidgid
    rng = random.Random(606)
    root = work.dir("store")
    make_store(root, 606, uid=uid, gid=gid, now=time.time(), n_indexes=0, n_garbage=5)
    dm = work.daemon(root).start()
    c = dm.client()
    payload = rng.randbytes(30_000)
    up = c.start_upload()

    # First chunk 0-9999 -> 202
    assert c.patch(up, payload[:10_000], content_range="0-9999") == 202
    # Duplicate retry of 0-9999 -> 416, offset must remain 10000
    assert c.patch(up, payload[:10_000], content_range="0-9999") == 416
    assert c.json("GET", f"/uploads/{up}")[1]["offset"] == 10_000
    # Gap (skipping ahead to 15000) -> 416
    assert c.patch(up, payload[15_000:20_000], content_range="15000-19999") == 416
    # Length mismatch in Content-Range -> 400
    assert c.patch(up, payload[10_000:15_000], content_range="10000-19999") == 400
    # Malformed Content-Range -> 400
    assert c.patch(up, payload[10_000:15_000], content_range="bytes 10000-14999") == 400

    # Concurrent duplicate PATCHes for the SAME range 10000-19999: exactly ONE gets 202, others 416!
    codes = []
    lock = threading.Lock()

    def race_patch():
        st = dm.client().patch(up, payload[10_000:20_000], content_range="10000-19999")
        with lock:
            codes.append(st)

    threads = [threading.Thread(target=race_patch) for _ in range(4)]
    for t in threads:
        t.start()
    for t in threads:
        t.join(timeout=30)
    assert codes.count(202) == 1 and codes.count(416) == 3, f"expected 1x202 & 3x416, got {codes}"
    assert c.patch(up, payload[20_000:], content_range="20000-29999") == 202
    assert c.finish(up, sha(payload)) == 201
    assert c.blob_digest(sha(payload))[1] == sha(payload)


# ==================================== C7 bounded memory (serve + external gc)
LIMIT_KIB = 96 * 1024


def test_c7_memory_bounded_serve_and_external_gc(work, uidgid):
    uid, gid = uidgid
    root = work.dir("store")
    make_store(root, 6, uid=uid, gid=gid, now=time.time(), n_indexes=4, n_garbage=20000,
               garbage_size=(64, 256))
    dm = work.daemon(root, grace=600).start()
    c = dm.client(timeout=600)
    sampler = MemorySampler(dm)
    sampler.start()
    try:
        big1, big2 = 192 * MiB, 96 * MiB
        d1, d2 = stream_digest(61, big1), stream_digest(62, big2)
        up = c.start_upload()
        assert c.upload_stream(up, gen_chunks(61, big1), big1) == 202
        assert c.finish(up, d1) == 201
        up = c.start_upload()
        assert c.finish_stream(up, d2, gen_chunks(62, big2), big2) == 201
        for d, n in ((d1, big1), (d2, big2)):
            st, got, size = c.blob_digest(d)
            assert (st, got, size) == (200, d, n)
        cfg = b'{"architecture":"amd64","os":"linux"}'
        assert c.upload(cfg) == 201
        body = manifest_bytes({"digest": sha(cfg), "size": len(cfg)},
                              [{"digest": d1, "size": big1}, {"digest": d2, "size": big2}])
        assert c.push("big", "1", body)[0] == 201
        assert c.req("DELETE", "/manifests/big/1")[0] == 202
        old = time.time() - 3 * DAY
        for d in (d1, d2):
            os.utime(StoreWriter(root).blob_path(d), (old, old))
        rc, _out, err = run_gc_cli(root, dm.config, timeout=600)
        assert rc == 0, err
        assert c.head(d1) == 404 and c.head(d2) == 404
    finally:
        peak = sampler.finish()
        print(f"C7 combined peak RSS (serve + external gc): {peak / 1024:.1f} MiB")
    assert peak <= LIMIT_KIB, f"combined peak RSS {peak / 1024:.1f} MiB exceeds 96 MiB"


# ==================================== C8 upload sessions, durability, compat
def test_c8_upload_sessions_and_durability(work, uidgid):
    uid, gid = uidgid
    rng = random.Random(70)
    root = work.dir("store")
    info = make_store(root, 70, uid=uid, gid=gid, now=time.time(), n_indexes=1, n_garbage=10)
    w = StoreWriter(root, uid, gid)
    stale = ["%032x" % rng.getrandbits(128) for _ in range(3)]
    for i, u in enumerate(stale):
        w.put_upload(u, rng.randbytes(4000), time.time() - (i + 2) * DAY)
    dm = work.daemon(root, grace=600).start()
    c = dm.client()
    idle = c.start_upload()
    active = c.start_upload()
    data = rng.randbytes(200_000)
    assert c.patch(active, data[:100_000]) == 202
    rc, _out, err = run_gc_cli(root, dm.config)
    assert rc == 0, err
    present = set(os.listdir(os.path.join(root, "uploads")))
    assert not [u for u in stale if u in present], "expired upload sessions not collected"
    assert c.json("GET", f"/uploads/{idle}")[0] == 200
    assert c.patch(active, data[100_000:]) == 202
    assert c.finish(active, sha(data)) == 201
    st, refs = push_fresh_index(c, rng, "durable-idx", "2.0", [(sha(data), len(data))])
    assert st == 201
    dm.kill()
    dm.start()
    expected = dict(info["manifests"])
    expected[("durable-idx", "2.0")] = refs
    assert broken_refs(dm.client(), expected) == []
    assert ("durable-idx", "2.0") in dm.client().manifests()


def test_c8_api_and_layout_compatibility(work, uidgid):
    uid, gid = uidgid
    rng = random.Random(8)
    root = work.dir("store")
    info = make_store(root, 8, uid=uid, gid=gid, now=time.time(), n_indexes=1, n_garbage=5)
    dm = work.daemon(root).start()
    c = dm.client()
    assert c.manifests() == set(info["manifests"])
    (repo, tag), refs = next(iter(info["manifests"].items()))
    st, _h, body = c.req("GET", f"/manifests/{repo}/{tag}")
    with open(os.path.join(root, "manifests", repo, tag + ".json"), "rb") as fh:
        assert st == 200 and body == fh.read()
    st, hdrs, _ = c.req("HEAD", f"/blobs/{refs[0]}")
    assert st == 200 and int(hdrs["Content-Length"]) == os.path.getsize(
        StoreWriter(root).blob_path(refs[0]))
    up = c.start_upload()
    assert c.patch(up, b"x" * 1234) == 202
    st, doc = c.json("GET", f"/uploads/{up}")
    assert st == 200 and doc["offset"] == 1234
    assert c.req("DELETE", f"/uploads/{up}")[0] == 204
    assert c.json("GET", f"/uploads/{up}")[0] == 404
    st, new_refs = push_fresh(c, rng, "compat", "9.9.9")
    assert st == 201
    for d in new_refs:
        assert os.path.isfile(StoreWriter(root).blob_path(d))
    assert c.req("DELETE", f"/manifests/{repo}/{tag}")[0] == 202
    assert c.req("GET", f"/manifests/{repo}/{tag}")[0] == 404
