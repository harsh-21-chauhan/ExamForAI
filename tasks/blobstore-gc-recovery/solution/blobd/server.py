"""HTTP API for blobd (reference implementation v2)."""
import json
import re
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from storage import CHUNK, StoreError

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
    server_version = "blobd/2.0"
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
        self._send_json(exc.status, payload, exc.headers)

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
        if length > self.server.cfg["max_manifest_bytes"]:
            raise StoreError(400, "MANIFEST_INVALID", "manifest too large")
        return self.rfile.read(length) if length else b""

    def _drain_small(self, length):
        """Drain small unread request bodies so clients cleanly read 4xx responses."""
        rem = min(length, 4 * 1024 * 1024)
        while rem > 0:
            chunk = self.rfile.read(min(CHUNK, rem))
            if not chunk:
                break
            rem -= len(chunk)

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
        body = self._read_body()
        refs = self.server.store.put_manifest(repo, tag, body, self.server.cfg["max_manifest_bytes"])
        self.server.log.info("manifest %s:%s stored (%d transitive blobs)", repo, tag, len(refs))
        self._send_json(201, {"repo": repo, "tag": tag, "blobs": len(refs)})

    def delete_manifest(self, repo, tag):
        self.server.store.delete_manifest(repo, tag)
        self.server.log.info("manifest %s:%s deleted", repo, tag)
        self._send_json(202, {"deleted": f"{repo}:{tag}"})

    def head_blob(self, digest):
        size = self.server.store.blob_size(digest)
        if size is None:
            raise StoreError(404, "BLOB_UNKNOWN", "blob unknown")
        self.send_response(200)
        self.send_header("Content-Length", str(size))
        self.send_header("Docker-Content-Digest", digest)
        self.end_headers()

    def get_blob(self, digest):
        fh, size = self.server.store.open_blob(digest)
        with fh:
            self.send_response(200)
            self.send_header("Content-Type", "application/octet-stream")
            self.send_header("Content-Length", str(size))
            self.send_header("Docker-Content-Digest", digest)
            self.end_headers()
            remaining = size
            while remaining > 0:
                chunk = fh.read(min(CHUNK, remaining))
                if not chunk:
                    break
                self.wfile.write(chunk)
                remaining -= len(chunk)

    def start_upload(self):
        upload_id = self.server.store.new_upload()
        self._send_json(202, {"upload_id": upload_id, "offset": 0},
                        {"Location": f"/uploads/{upload_id}"})

    def get_upload(self, upload_id):
        self._send_json(200, {"upload_id": upload_id,
                              "offset": self.server.store.upload_offset(upload_id)})

    def patch_upload(self, upload_id):
        length = self._content_length()
        crange = self.headers.get("Content-Range")
        try:
            offset = self.server.store.append_upload_stream(upload_id, self.rfile, length, crange)
        except StoreError:
            self._drain_small(length)
            raise
        self._send_json(202, {"upload_id": upload_id, "offset": offset})

    def finish_upload(self, upload_id):
        digest = (self.query.get("digest") or [""])[0]
        length = self._content_length()
        if length:
            self.server.store.append_upload_stream(upload_id, self.rfile, length)
        size = self.server.store.finalize_upload(upload_id, digest)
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
