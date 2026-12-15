"""Deterministic blobd store builder (v2: OCI Image Manifests & Nested Image Indexes).

Used at authoring time to build the production incident fixture and at
grading time to build fresh, seeded scenarios for the hidden tests.  It
writes the documented on-disk layout directly (it never imports agent code).
"""
import hashlib
import json
import os
import random

DAY = 86400
MEDIA_MANIFEST = "application/vnd.oci.image.manifest.v1+json"
MEDIA_INDEX = "application/vnd.oci.image.index.v1+json"


def digest_of(data):
    return "sha256:" + hashlib.sha256(data).hexdigest()


def hex_of(digest):
    return digest.split(":", 1)[1]


def manifest_bytes(config_desc, layer_descs, media_type=MEDIA_MANIFEST):
    doc = {
        "schemaVersion": 2,
        "mediaType": media_type,
        "config": config_desc,
        "layers": list(layer_descs),
    }
    return (json.dumps(doc, indent=2) + "\n").encode("utf-8")


def index_bytes(child_descs):
    doc = {
        "schemaVersion": 2,
        "mediaType": MEDIA_INDEX,
        "manifests": list(child_descs),
    }
    return (json.dumps(doc, indent=2) + "\n").encode("utf-8")


def direct_descs(body):
    """Return (is_index, [descriptor_dicts]) for a manifest or index JSON."""
    doc = json.loads(body.decode("utf-8"))
    if doc.get("mediaType") == MEDIA_INDEX:
        return True, list(doc["manifests"])
    return False, [doc["config"]] + list(doc["layers"])


def manifest_refs(body):
    """Direct digests of a flat Image Manifest (for compatibility)."""
    is_idx, descs = direct_descs(body)
    if is_idx:
        return [d["digest"] for d in descs]
    return [d["digest"] for d in descs]


def resolve_dag_digests(body, blob_getter, max_depth=8):
    """Recursively resolve all direct and transitive blob digests for a manifest/index.

    `blob_getter(digest)` returns bytes or None if missing.
    Returns (all_digests_sorted, missing_digests_sorted, errors).
    """
    seen = set()
    missing = set()
    errors = []

    def walk(raw, depth, stack):
        if depth > max_depth:
            errors.append(f"max depth {max_depth} exceeded")
            return
        try:
            is_idx, descs = direct_descs(raw)
        except Exception as exc:
            errors.append(f"invalid manifest json: {exc}")
            return
        for desc in descs:
            d = desc["digest"]
            seen.add(d)
            if is_idx:
                if d in stack:
                    errors.append(f"cycle detected at {d}")
                    continue
                child_raw = blob_getter(d)
                if child_raw is None:
                    missing.add(d)
                    continue
                if len(child_raw) != desc["size"]:
                    errors.append(f"size mismatch for {d}: expected {desc['size']}, got {len(child_raw)}")
                walk(child_raw, depth + 1, stack | {d})
            else:
                child_raw = blob_getter(d)
                if child_raw is None:
                    missing.add(d)
                elif len(child_raw) != desc["size"]:
                    errors.append(f"size mismatch for {d}: expected {desc['size']}, got {len(child_raw)}")

    walk(body, 0, set())
    return sorted(seen), sorted(missing), errors


class StoreWriter:
    """Writes blobs/manifests/uploads in the blobd v2.0 layout."""

    def __init__(self, root, uid=None, gid=None):
        self.root = root
        self.uid = uid
        self.gid = gid
        for sub in ("blobs/sha256", "uploads", "manifests", "gc"):
            self._mkdirs(os.path.join(root, sub))

    def _mkdirs(self, path):
        missing = []
        p = path
        while not os.path.isdir(p):
            missing.append(p)
            p = os.path.dirname(p)
        for d in reversed(missing):
            os.mkdir(d)
            self._own(d)

    def _own(self, path):
        if self.uid is not None:
            os.chown(path, self.uid, self.gid)

    def blob_path(self, digest):
        h = hex_of(digest)
        return os.path.join(self.root, "blobs", "sha256", h[:2], h)

    def _write(self, path, data, mtime):
        self._mkdirs(os.path.dirname(path))
        with open(path, "wb") as fh:
            fh.write(data)
        self._own(path)
        if mtime is not None:
            os.utime(path, (mtime, mtime))

    def put_blob(self, data, mtime=None):
        digest = digest_of(data)
        self._write(self.blob_path(digest), data, mtime)
        return digest

    def put_raw_blob(self, digest, data, mtime=None):
        """Write bytes under a digest they do not necessarily match."""
        self._write(self.blob_path(digest), data, mtime)

    def put_manifest(self, repo, tag, body, mtime=None):
        path = os.path.join(self.root, "manifests", repo, tag + ".json")
        self._write(path, body, mtime)

    def put_upload(self, upload_id, data, mtime=None):
        self._write(os.path.join(self.root, "uploads", upload_id), data, mtime)

    def put_gc_plan(self, run_id, started, candidates, mtime=None):
        body = json.dumps({"run_id": run_id, "started": started,
                           "candidates": list(candidates)}).encode()
        self._write(os.path.join(self.root, "gc", "plan.json"), body, mtime)


def config_blob(rng, repo, tag, created_iso, layer_digests, arch=None):
    doc = {
        "architecture": arch or rng.choice(["amd64", "arm64"]),
        "os": "linux",
        "created": created_iso,
        "config": {
            "Env": ["PATH=/usr/local/bin:/usr/bin:/bin", f"SERVICE={repo}",
                    f"VERSION={tag}"],
            "Cmd": [f"/srv/{repo}/bin/start"],
            "Labels": {"build": "%08x" % rng.getrandbits(32)},
        },
        "rootfs": {"type": "layers", "diff_ids": list(layer_digests)},
    }
    return (json.dumps(doc, indent=2) + "\n").encode()


def make_store(root, seed, *, uid=None, gid=None, now, n_repos=6,
               tags_per_repo=4, n_indexes=2, n_shared=4, n_garbage=200,
               layer_size=(512, 6144), garbage_size=(256, 2048),
               ref_age=2 * DAY, garbage_age=5 * DAY):
    """Build a healthy store with regular manifests, multi-arch OCI Image Indexes,
    and aged garbage.

    Returns a dict with manifests {(repo, tag): [all_transitive_digests]}.
    """
    rng = random.Random(seed)
    w = StoreWriter(root, uid, gid)
    ref_mtime = now - ref_age
    shared = []
    for _ in range(n_shared):
        data = rng.randbytes(rng.randint(*layer_size))
        shared.append((w.put_blob(data, ref_mtime), len(data)))
    manifests = {}
    referenced = set()
    for r in range(n_repos):
        repo = f"svc-{seed % 1000:03d}-{r}"
        for t in range(tags_per_repo):
            tag = f"1.{t}.{rng.randint(0, 9)}"
            layers = []
            for d, size in rng.sample(shared, k=min(2, len(shared))):
                layers.append({"digest": d, "size": size})
            for _ in range(rng.randint(1, 3)):
                data = rng.randbytes(rng.randint(*layer_size))
                layers.append({"digest": w.put_blob(data, ref_mtime), "size": len(data)})
            cfg = config_blob(rng, repo, tag, "2026-12-01T00:00:00Z",
                              [l["digest"] for l in layers])
            cfg_desc = {"digest": w.put_blob(cfg, ref_mtime), "size": len(cfg)}
            body = manifest_bytes(cfg_desc, layers)
            w.put_manifest(repo, tag, body, ref_mtime)
            refs = [cfg_desc["digest"]] + [l["digest"] for l in layers]
            manifests[(repo, tag)] = refs
            referenced.update(refs)
    # Multi-arch OCI Image Indexes
    for idx_i in range(n_indexes):
        repo = f"idx-{seed % 1000:03d}-{idx_i}"
        tag = "multi-1.0"
        child_descs = []
        all_refs = []
        for arch in ("amd64", "arm64"):
            layers = [{"digest": d, "size": s} for d, s in rng.sample(shared, k=1)]
            for _ in range(2):
                data = rng.randbytes(rng.randint(*layer_size))
                layers.append({"digest": w.put_blob(data, ref_mtime), "size": len(data)})
            cfg = config_blob(rng, repo, f"{tag}-{arch}", "2026-12-01T00:00:00Z",
                              [l["digest"] for l in layers], arch=arch)
            cfg_d = w.put_blob(cfg, ref_mtime)
            mbody = manifest_bytes({"digest": cfg_d, "size": len(cfg)}, layers)
            md = w.put_blob(mbody, ref_mtime)
            child_descs.append({"digest": md, "size": len(mbody), "mediaType": MEDIA_MANIFEST})
            all_refs.extend([md, cfg_d] + [l["digest"] for l in layers])
        ibody = index_bytes(child_descs)
        w.put_manifest(repo, tag, ibody, ref_mtime)
        manifests[(repo, tag)] = sorted(set(all_refs))
        referenced.update(all_refs)
    garbage = []
    for _ in range(n_garbage):
        data = rng.randbytes(rng.randint(*garbage_size))
        d = w.put_blob(data, now - garbage_age)
        if d not in referenced:
            garbage.append(d)
    return {"writer": w, "manifests": manifests, "referenced": referenced,
            "garbage": garbage, "rng": rng}


def scan_store(root):
    """Trusted DAG reader.

    Returns (manifests{(repo,tag): raw_bytes}, transitive_refs{(repo,tag): sorted_digests},
             blobs{digest: path}, errors).
    """
    blobs = {}
    bdir = os.path.join(root, "blobs", "sha256")
    if os.path.isdir(bdir):
        for prefix in sorted(os.listdir(bdir)):
            pdir = os.path.join(bdir, prefix)
            if not os.path.isdir(pdir):
                continue
            for name in os.listdir(pdir):
                if len(name) == 64 and all(c in "0123456789abcdef" for c in name) \
                        and name.startswith(prefix):
                    blobs["sha256:" + name] = os.path.join(pdir, name)

    def get_blob(d):
        p = blobs.get(d)
        if not p:
            return None
        with open(p, "rb") as fh:
            return fh.read()

    raw_manifests = {}
    trans_refs = {}
    all_errors = []
    mdir = os.path.join(root, "manifests")
    if os.path.isdir(mdir):
        for repo in sorted(os.listdir(mdir)):
            rdir = os.path.join(mdir, repo)
            if not os.path.isdir(rdir):
                continue
            for name in sorted(os.listdir(rdir)):
                if not name.endswith(".json"):
                    continue
                body = open(os.path.join(rdir, name), "rb").read()
                key = (repo, name[:-5])
                raw_manifests[key] = body
                refs, missing, errs = resolve_dag_digests(body, get_blob)
                trans_refs[key] = refs
                for m in missing:
                    all_errors.append((key, m, "missing on disk"))
                for e in errs:
                    all_errors.append((key, None, e))
    return raw_manifests, trans_refs, blobs, all_errors


def file_digest(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        while True:
            chunk = fh.read(1 << 20)
            if not chunk:
                break
            h.update(chunk)
    return "sha256:" + h.hexdigest()
