"""On-disk storage for blobd (reference implementation v2).

Supports:
- OCI Image Manifests & nested Image Indexes (DAG up to depth 8, cycle detection,
  transitive blob existence and descriptor size verification).
- Cross-process coordination via POSIX `fcntl.flock` on `gc/meta.lock` + append-only
  `gc/pins.log` write barrier when `gc/gc.lock` is held by any live GC process.
- Per-upload file locking and strict `Content-Range` validation (416 on mismatch).
- Streaming I/O (bounded memory <= 64 MiB across all processes).
"""
import contextlib
import fcntl
import hashlib
import json
import os
import re
import threading
import time
import uuid

DIGEST_RE = re.compile(r"^sha256:[0-9a-f]{64}$")
REPO_RE = re.compile(r"^[a-z0-9][a-z0-9._-]{0,63}$")
TAG_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9._-]{0,127}$")
UPLOAD_RE = re.compile(r"^[0-9a-f]{32}$")
RANGE_RE = re.compile(r"^(\d+)-(\d+)$")

MEDIA_MANIFEST = "application/vnd.oci.image.manifest.v1+json"
MEDIA_INDEX = "application/vnd.oci.image.index.v1+json"
MAX_DAG_DEPTH = 8
CHUNK = 256 * 1024


class StoreError(Exception):
    def __init__(self, status, code, message, detail=None, headers=None):
        super().__init__(message)
        self.status = status
        self.code = code
        self.message = message
        self.detail = detail
        self.headers = headers or {}


def _validate_desc(desc):
    if not isinstance(desc, dict):
        raise StoreError(400, "MANIFEST_INVALID", "descriptor must be an object")
    digest = desc.get("digest")
    size = desc.get("size")
    if not isinstance(digest, str) or not DIGEST_RE.match(digest):
        raise StoreError(400, "DIGEST_INVALID", "bad digest in manifest")
    if not isinstance(size, int) or isinstance(size, bool) or size < 0:
        raise StoreError(400, "MANIFEST_INVALID", "bad size in manifest")
    return digest, size


def parse_document(body, max_bytes):
    """Validate syntax of an Image Manifest or Image Index.

    Returns (kind, [(digest, size), ...]) where kind is 'manifest' or 'index'.
    """
    if len(body) > max_bytes:
        raise StoreError(400, "MANIFEST_INVALID", "manifest too large")
    try:
        doc = json.loads(body.decode("utf-8"))
    except (UnicodeDecodeError, ValueError):
        raise StoreError(400, "MANIFEST_INVALID", "manifest is not valid JSON")
    if not isinstance(doc, dict) or doc.get("schemaVersion") != 2:
        raise StoreError(400, "MANIFEST_INVALID", "schemaVersion must be 2")
    mtype = doc.get("mediaType")
    if mtype == MEDIA_INDEX:
        entries = doc.get("manifests")
        if not isinstance(entries, list):
            raise StoreError(400, "MANIFEST_INVALID", "index manifests must be a list")
        return "index", [_validate_desc(d) for d in entries]
    if mtype not in (None, MEDIA_MANIFEST):
        raise StoreError(400, "MANIFEST_INVALID", f"unsupported mediaType {mtype!r}")
    config = doc.get("config")
    layers = doc.get("layers")
    if not isinstance(config, dict) or not isinstance(layers, list):
        raise StoreError(400, "MANIFEST_INVALID", "config and layers are required")
    descs = [_validate_desc(config)] + [_validate_desc(d) for d in layers]
    return "manifest", descs


def _fsync_dir(path):
    try:
        fd = os.open(path, os.O_RDONLY)
    except OSError:
        return
    try:
        os.fsync(fd)
    except OSError:
        pass
    finally:
        os.close(fd)


def hash_file(path):
    h = hashlib.sha256()
    size = 0
    with open(path, "rb") as fh:
        while True:
            chunk = fh.read(CHUNK)
            if not chunk:
                break
            h.update(chunk)
            size += len(chunk)
    return "sha256:" + h.hexdigest(), size


class Store:
    def __init__(self, root, log):
        self.root = os.path.abspath(root)
        self.log = log
        self._meta_tlock = threading.RLock()
        self._gc_tlock = threading.Lock()
        self._upload_locks_guard = threading.Lock()
        self._upload_tlocks = {}
        self.blobs_dir = os.path.join(self.root, "blobs", "sha256")
        self.uploads_dir = os.path.join(self.root, "uploads")
        self.manifests_dir = os.path.join(self.root, "manifests")
        self.gc_dir = os.path.join(self.root, "gc")
        for d in (self.blobs_dir, self.uploads_dir, self.manifests_dir, self.gc_dir):
            os.makedirs(d, exist_ok=True)
        self.meta_lock_path = os.path.join(self.gc_dir, "meta.lock")
        self.gc_lock_path = os.path.join(self.gc_dir, "gc.lock")
        self.pins_path = os.path.join(self.gc_dir, "pins.log")

    # ----------------------------------------------------------- locking
    @contextlib.contextmanager
    def meta_lock(self):
        """Brief cross-thread AND cross-process exclusive metadata lock."""
        with self._meta_tlock:
            fd = os.open(self.meta_lock_path, os.O_CREAT | os.O_RDWR, 0o644)
            try:
                fcntl.flock(fd, fcntl.LOCK_EX)
                yield
            finally:
                try:
                    fcntl.flock(fd, fcntl.LOCK_UN)
                finally:
                    os.close(fd)

    @contextlib.contextmanager
    def gc_lock(self):
        """Cross-thread AND cross-process exclusive lock held by an active GC."""
        with self._gc_tlock:
            fd = os.open(self.gc_lock_path, os.O_CREAT | os.O_RDWR, 0o644)
            try:
                fcntl.flock(fd, fcntl.LOCK_EX)
                yield
            finally:
                try:
                    fcntl.flock(fd, fcntl.LOCK_UN)
                finally:
                    os.close(fd)

    def _is_gc_active(self):
        """Non-blocking probe: True iff some thread or process holds gc.lock."""
        fd = os.open(self.gc_lock_path, os.O_CREAT | os.O_RDWR, 0o644)
        try:
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                return True
            fcntl.flock(fd, fcntl.LOCK_UN)
            return False
        finally:
            os.close(fd)

    def _record_pins_locked(self, digests):
        """Must be called while holding `meta_lock`."""
        if not digests or not self._is_gc_active():
            return
        with open(self.pins_path, "a", encoding="utf-8") as fh:
            for d in digests:
                fh.write(d + "\n")
            fh.flush()
            os.fsync(fh.fileno())

    def _upload_tlock(self, upload_id):
        with self._upload_locks_guard:
            lock = self._upload_tlocks.get(upload_id)
            if lock is None:
                if len(self._upload_tlocks) > 4096:
                    self._upload_tlocks.clear()
                lock = threading.Lock()
                self._upload_tlocks[upload_id] = lock
            return lock

    # ------------------------------------------------------------------ blobs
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

    def open_blob(self, digest):
        try:
            fh = open(self.blob_path(digest), "rb")
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")
        return fh, os.fstat(fh.fileno()).st_size

    def iter_blob_entries(self):
        with os.scandir(self.blobs_dir) as prefixes:
            for prefix in prefixes:
                if not prefix.is_dir(follow_symlinks=False):
                    continue
                with os.scandir(prefix.path) as entries:
                    for entry in entries:
                        name = entry.name
                        if len(name) != 64 or not name.startswith(prefix.name):
                            continue
                        try:
                            mtime = entry.stat(follow_symlinks=False).st_mtime
                        except FileNotFoundError:
                            continue
                        yield "sha256:" + name, entry.path, mtime

    # ---------------------------------------------------------------- uploads
    def upload_path(self, upload_id):
        if not UPLOAD_RE.match(upload_id):
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        return os.path.join(self.uploads_dir, upload_id)

    def new_upload(self):
        upload_id = uuid.uuid4().hex
        with open(self.upload_path(upload_id), "wb"):
            pass
        return upload_id

    def upload_offset(self, upload_id):
        try:
            return os.path.getsize(self.upload_path(upload_id))
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")

    def append_upload_stream(self, upload_id, rfile, length, content_range=None):
        """Append `length` bytes from `rfile`, validating optional Content-Range."""
        path = self.upload_path(upload_id)
        r_start = None
        if content_range is not None:
            m = RANGE_RE.match(content_range.strip())
            if not m:
                raise StoreError(400, "BAD_REQUEST", "invalid Content-Range")
            r_start, r_end = int(m.group(1)), int(m.group(2))
            if r_end < r_start or (r_end - r_start + 1) != length:
                raise StoreError(400, "BAD_REQUEST", "Content-Range does not match Content-Length")

        with self._upload_tlock(upload_id):
            try:
                fh = open(path, "r+b")
            except FileNotFoundError:
                raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
            with fh:
                fcntl.flock(fh.fileno(), fcntl.LOCK_EX)
                try:
                    # Verify session was not unlinked before we locked it
                    try:
                        if os.fstat(fh.fileno()).st_ino != os.stat(path).st_ino:
                            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
                    except FileNotFoundError:
                        raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
                    fh.seek(0, os.SEEK_END)
                    cur_offset = fh.tell()
                    if r_start is not None and r_start != cur_offset:
                        hdr = f"0-{cur_offset - 1}" if cur_offset > 0 else "0-0"
                        raise StoreError(
                            416, "RANGE_NOT_SATISFIABLE",
                            f"expected range starting at {cur_offset}, got {r_start}",
                            detail={"offset": cur_offset},
                            headers={"Range": hdr},
                        )
                    remaining = length
                    while remaining > 0:
                        chunk = rfile.read(min(CHUNK, remaining))
                        if not chunk:
                            fh.truncate(cur_offset)
                            raise StoreError(400, "BAD_REQUEST", "request body truncated")
                        fh.write(chunk)
                        remaining -= len(chunk)
                    fh.flush()
                    return fh.tell()
                finally:
                    fcntl.flock(fh.fileno(), fcntl.LOCK_UN)

    def cancel_upload(self, upload_id):
        with self._upload_tlock(upload_id):
            try:
                os.remove(self.upload_path(upload_id))
            except FileNotFoundError:
                raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")

    def finalize_upload(self, upload_id, digest):
        if not DIGEST_RE.match(digest or ""):
            raise StoreError(400, "DIGEST_INVALID", "invalid digest")
        path = self.upload_path(upload_id)
        with self._upload_tlock(upload_id):
            try:
                actual, size = hash_file(path)
            except FileNotFoundError:
                raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
            if actual != digest:
                try:
                    os.remove(path)
                except FileNotFoundError:
                    pass
                raise StoreError(400, "DIGEST_INVALID",
                                 f"content digest {actual} does not match {digest}")
            dst = self.blob_path(digest)
            with open(path, "rb") as fh:
                os.fsync(fh.fileno())
            with self.meta_lock():
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                existing = self.blob_size(digest)
                if existing == size:
                    os.remove(path)
                    os.utime(dst, None)
                else:
                    os.replace(path, dst)
                    os.utime(dst, None)
                    _fsync_dir(os.path.dirname(dst))
                self._record_pins_locked([digest])
            return size

    def iter_upload_entries(self):
        with os.scandir(self.uploads_dir) as entries:
            for entry in entries:
                if not UPLOAD_RE.match(entry.name):
                    continue
                try:
                    mtime = entry.stat(follow_symlinks=False).st_mtime
                except FileNotFoundError:
                    continue
                yield entry.name, entry.path, mtime

    # -------------------------------------------------------------- manifests
    def manifest_path(self, repo, tag):
        if not REPO_RE.match(repo) or not TAG_RE.match(tag):
            raise StoreError(400, "NAME_INVALID", "invalid repository or tag")
        return os.path.join(self.manifests_dir, repo, tag + ".json")

    def _resolve_dag(self, body, max_bytes, strict=True):
        """Walk a manifest/index DAG and return the set of all transitive blob digests.

        In strict mode (PUT /manifests), verifies existence, descriptor sizes,
        schema validity of child manifests/indexes, max depth, and acyclicity.
        """
        all_digests = set()
        missing = set()

        def walk(raw, depth, stack):
            if depth > MAX_DAG_DEPTH:
                if strict:
                    raise StoreError(400, "MANIFEST_INVALID",
                                     f"image index nesting exceeds max depth {MAX_DAG_DEPTH}")
                return
            kind, descs = parse_document(raw, max_bytes)
            for digest, declared_size in descs:
                all_digests.add(digest)
                p = self.blob_path(digest)
                try:
                    actual_size = os.path.getsize(p)
                except FileNotFoundError:
                    missing.add(digest)
                    continue
                if strict and actual_size != declared_size:
                    raise StoreError(
                        400, "MANIFEST_INVALID",
                        f"descriptor size mismatch for {digest}: declared {declared_size}, on disk {actual_size}",
                    )
                if kind == "index":
                    if digest in stack:
                        if strict:
                            raise StoreError(400, "MANIFEST_INVALID",
                                             f"cycle detected in image index at {digest}")
                        continue
                    if actual_size > max_bytes:
                        if strict:
                            raise StoreError(400, "MANIFEST_INVALID", "child manifest too large")
                        continue
                    try:
                        with open(p, "rb") as fh:
                            child_raw = fh.read()
                    except FileNotFoundError:
                        missing.add(digest)
                        continue
                    walk(child_raw, depth + 1, stack | {digest})

        walk(body, 0, set())
        if strict and missing:
            raise StoreError(400, "BLOB_UNKNOWN", "manifest references unknown blobs",
                             detail=sorted(missing))
        return all_digests

    def put_manifest(self, repo, tag, body, max_bytes):
        path = self.manifest_path(repo, tag)
        # Fast syntax check before acquiring lock
        parse_document(body, max_bytes)
        with self.meta_lock():
            all_refs = self._resolve_dag(body, max_bytes, strict=True)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            tmp = f"{path}.tmp-{os.getpid()}-{threading.get_ident()}"
            with open(tmp, "wb") as fh:
                fh.write(body)
                fh.flush()
                os.fsync(fh.fileno())
            os.replace(tmp, path)
            _fsync_dir(os.path.dirname(path))
            self._record_pins_locked(all_refs)
        return sorted(all_refs)

    def get_manifest(self, repo, tag):
        try:
            with open(self.manifest_path(repo, tag), "rb") as fh:
                return fh.read()
        except FileNotFoundError:
            raise StoreError(404, "MANIFEST_UNKNOWN", "manifest unknown")

    def delete_manifest(self, repo, tag):
        with self.meta_lock():
            try:
                os.remove(self.manifest_path(repo, tag))
            except FileNotFoundError:
                raise StoreError(404, "MANIFEST_UNKNOWN", "manifest unknown")

    def list_manifests(self):
        out = []
        for repo in sorted(os.listdir(self.manifests_dir)):
            rdir = os.path.join(self.manifests_dir, repo)
            if not os.path.isdir(rdir) or not REPO_RE.match(repo):
                continue
            for name in sorted(os.listdir(rdir)):
                if name.endswith(".json") and TAG_RE.match(name[:-5]):
                    out.append((repo, name[:-5]))
        return out

    def referenced_digests(self, max_bytes=1 << 24):
        """Transitive mark walk over all manifests and nested OCI Image Indexes."""
        refs = set()
        for repo, tag in self.list_manifests():
            try:
                body = self.get_manifest(repo, tag)
            except StoreError:
                # Manifest deleted concurrently during non-blocking mark
                continue
            refs.update(self._resolve_dag(body, max_bytes, strict=False))
        return refs
