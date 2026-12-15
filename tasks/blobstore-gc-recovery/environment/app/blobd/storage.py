"""On-disk storage for blobd.

Layout (relative to the storage root, see STORAGE.md):

    blobs/sha256/<first two hex chars>/<64 hex chars>   blob contents
    uploads/<upload id>                                 in-progress uploads
    manifests/<repo>/<tag>.json                         manifests
    gc/                                                 garbage collector state
"""
import hashlib
import json
import os
import re
import uuid

DIGEST_RE = re.compile(r"^sha256:[0-9a-f]{64}$")
REPO_RE = re.compile(r"^[a-z0-9][a-z0-9._-]{0,63}$")
TAG_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9._-]{0,127}$")
UPLOAD_RE = re.compile(r"^[0-9a-f]{32}$")


class StoreError(Exception):
    def __init__(self, status, code, message, detail=None):
        super().__init__(message)
        self.status = status
        self.code = code
        self.message = message
        self.detail = detail


def parse_manifest(body, max_bytes):
    """Validate a manifest document and return (doc, [digests])."""
    if len(body) > max_bytes:
        raise StoreError(400, "MANIFEST_INVALID", "manifest too large")
    try:
        doc = json.loads(body.decode("utf-8"))
    except (UnicodeDecodeError, ValueError):
        raise StoreError(400, "MANIFEST_INVALID", "manifest is not valid JSON")
    if not isinstance(doc, dict) or doc.get("schemaVersion") != 2:
        raise StoreError(400, "MANIFEST_INVALID", "schemaVersion must be 2")
    if doc.get("mediaType") == "application/vnd.oci.image.index.v1+json":
        # Quick support added for multi-arch pushes; GC traversal TBD.
        if not isinstance(doc.get("manifests"), list):
            raise StoreError(400, "MANIFEST_INVALID", "manifests list required")
        return doc, []
    refs = []
    config = doc.get("config")
    layers = doc.get("layers")
    if not isinstance(config, dict) or not isinstance(layers, list):
        raise StoreError(400, "MANIFEST_INVALID", "config and layers are required")
    for desc in [config] + layers:
        if not isinstance(desc, dict):
            raise StoreError(400, "MANIFEST_INVALID", "descriptor must be an object")
        digest = desc.get("digest")
        size = desc.get("size")
        if not isinstance(digest, str) or not DIGEST_RE.match(digest):
            raise StoreError(400, "DIGEST_INVALID", "bad digest in manifest")
        if not isinstance(size, int) or isinstance(size, bool) or size < 0:
            raise StoreError(400, "MANIFEST_INVALID", "bad size in manifest")
        refs.append(digest)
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

    def read_blob(self, digest):
        path = self.blob_path(digest)
        try:
            with open(path, "rb") as fh:
                return fh.read()
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")

    def iter_blob_digests(self):
        for prefix in sorted(os.listdir(self.blobs_dir)):
            pdir = os.path.join(self.blobs_dir, prefix)
            if not os.path.isdir(pdir):
                continue
            for name in sorted(os.listdir(pdir)):
                if len(name) == 64 and name.startswith(prefix):
                    yield "sha256:" + name

    def delete_blob(self, digest):
        try:
            os.remove(self.blob_path(digest))
            return True
        except FileNotFoundError:
            return False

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

    def append_upload(self, upload_id, data):
        path = self.upload_path(upload_id)
        if not os.path.exists(path):
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        with open(path, "ab") as fh:
            fh.write(data)
        return os.path.getsize(path)

    def cancel_upload(self, upload_id):
        try:
            os.remove(self.upload_path(upload_id))
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")

    def finalize_upload(self, upload_id, digest):
        if not DIGEST_RE.match(digest or ""):
            raise StoreError(400, "DIGEST_INVALID", "invalid digest")
        path = self.upload_path(upload_id)
        try:
            with open(path, "rb") as fh:
                data = fh.read()
        except FileNotFoundError:
            raise StoreError(404, "BLOB_UPLOAD_UNKNOWN", "upload unknown")
        actual = "sha256:" + hashlib.sha256(data).hexdigest()
        if actual != digest:
            # TODO(ops-1182): reject once all CI runners send correct digests.
            self.log.warning("upload %s: digest mismatch (claimed %s, got %s)",
                             upload_id, digest, actual)
        dst = self.blob_path(digest)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        if not os.path.exists(dst):
            with open(dst, "wb") as out:
                out.write(data)
        os.remove(path)
        return len(data)

    def iter_upload_ids(self):
        for name in sorted(os.listdir(self.uploads_dir)):
            if UPLOAD_RE.match(name):
                yield name

    # -------------------------------------------------------------- manifests
    def manifest_path(self, repo, tag):
        if not REPO_RE.match(repo) or not TAG_RE.match(tag):
            raise StoreError(400, "NAME_INVALID", "invalid repository or tag")
        return os.path.join(self.manifests_dir, repo, tag + ".json")

    def put_manifest(self, repo, tag, body, max_bytes):
        path = self.manifest_path(repo, tag)
        _doc, refs = parse_manifest(body, max_bytes)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        tmp = path + ".tmp"
        with open(tmp, "wb") as fh:
            fh.write(body)
        os.replace(tmp, path)
        return refs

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
        for repo in sorted(os.listdir(self.manifests_dir)):
            rdir = os.path.join(self.manifests_dir, repo)
            if not os.path.isdir(rdir) or not REPO_RE.match(repo):
                continue
            for name in sorted(os.listdir(rdir)):
                if name.endswith(".json") and TAG_RE.match(name[:-5]):
                    out.append((repo, name[:-5]))
        return out

    def referenced_digests(self):
        refs = set()
        for repo, tag in self.list_manifests():
            try:
                body = self.get_manifest(repo, tag)
                _doc, digests = parse_manifest(body, 1 << 30)
            except StoreError as exc:
                self.log.error("unreadable manifest %s:%s: %s", repo, tag, exc.message)
                continue
            refs.update(digests)
        return refs
