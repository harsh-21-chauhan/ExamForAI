#!/usr/bin/env python3
"""Reference production repair (v2: recursive OCI DAG + multi-source recovery).

1. Offline integrity scan: quarantine every blob whose bytes don't match its name.
2. Index valid (sha256-verified) copies across /srv/ci-cache/*/blobs/ and
   /srv/backup/blobs-*.tar.gz (extracting backup matches to a temp dir).
3. Start the fixed daemon on /var/lib/blobd.
4. Iteratively resolve the full manifest & nested OCI Image Index DAG: whenever a
   missing child manifest or blob is found, upload a verified copy via the HTTP API,
   repeating until every transitive blob is present.
5. Run `blobd gc` as a separate process, verify every manifest & transitive blob
   end to end, stop daemon cleanly.
"""
import hashlib
import http.client
import json
import os
import shutil
import signal
import subprocess
import sys
import tarfile
import tempfile
import time

ROOT = "/var/lib/blobd"
CONFIG = "/etc/blobd/config.json"
CACHES = "/srv/ci-cache"
BACKUP_DIR = "/srv/backup"
QUARANTINE = "/var/lib/blobd-quarantine"
PORT = 5050
MEDIA_INDEX = "application/vnd.oci.image.index.v1+json"


def file_digest(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(256 * 1024), b""):
            h.update(chunk)
    return "sha256:" + h.hexdigest()


def request(method, path, body=None, headers=None, timeout=300):
    conn = http.client.HTTPConnection("127.0.0.1", PORT, timeout=timeout)
    try:
        conn.request(method, path, body=body, headers=headers or {})
        resp = conn.getresponse()
        return resp.status, resp.read()
    finally:
        conn.close()


def upload_file(path, digest):
    status, body = request("POST", "/uploads", headers={"Content-Length": "0"})
    assert status == 202, body
    uid = json.loads(body)["upload_id"]
    size = os.path.getsize(path)
    with open(path, "rb") as fh:
        status, body = request("PATCH", f"/uploads/{uid}", body=fh,
                               headers={"Content-Length": str(size)})
    assert status == 202, body
    status, body = request("PUT", f"/uploads/{uid}?digest={digest}",
                           headers={"Content-Length": "0"})
    return status == 201


def collect_sources(tmpdir):
    """Return {digest: [paths]} from CI runner caches + cold backup tarballs."""
    sources = {}
    if os.path.isdir(CACHES):
        for runner in sorted(os.listdir(CACHES)):
            cdir = os.path.join(CACHES, runner, "blobs")
            if os.path.isdir(cdir):
                for name in sorted(os.listdir(cdir)):
                    if len(name) == 64:
                        sources.setdefault("sha256:" + name, []).append(os.path.join(cdir, name))
    if os.path.isdir(BACKUP_DIR):
        for name in sorted(os.listdir(BACKUP_DIR)):
            if not name.endswith(".tar.gz"):
                continue
            with tarfile.open(os.path.join(BACKUP_DIR, name), "r:gz") as tar:
                for member in tar.getmembers():
                    if not member.isfile():
                        continue
                    base = os.path.basename(member.name)
                    if len(base) == 64:
                        d = "sha256:" + base
                        out = os.path.join(tmpdir, base)
                        if not os.path.exists(out):
                            with tar.extractfile(member) as src, open(out, "wb") as dst:
                                shutil.copyfileobj(src, dst)
                        sources.setdefault(d, []).append(out)
    return sources


def main():
    # 1. Quarantine corrupt blobs offline
    os.makedirs(QUARANTINE, exist_ok=True)
    bdir = os.path.join(ROOT, "blobs", "sha256")
    quarantined = 0
    for prefix in sorted(os.listdir(bdir)):
        pdir = os.path.join(bdir, prefix)
        if not os.path.isdir(pdir):
            continue
        for name in sorted(os.listdir(pdir)):
            path = os.path.join(pdir, name)
            if len(name) == 64 and file_digest(path) != "sha256:" + name:
                shutil.move(path, os.path.join(QUARANTINE, name))
                quarantined += 1
    print(f"quarantined {quarantined} corrupt blob(s)")

    tmpdir = tempfile.mkdtemp(prefix="blobd-restore-")
    sources = collect_sources(tmpdir)

    log = open("/var/log/blobd/repair-daemon.log", "ab")
    proc = subprocess.Popen(
        [sys.executable, "/app/blobd/blobd.py", "serve", "--root", ROOT,
         "--port", str(PORT), "--config", CONFIG],
        stdout=log, stderr=subprocess.STDOUT, start_new_session=True,
    )
    try:
        for _ in range(300):
            try:
                if request("GET", "/health", timeout=2)[0] == 200:
                    break
            except OSError:
                time.sleep(0.2)
        else:
            raise SystemExit("daemon did not become healthy")

        status, body = request("GET", "/manifests")
        manifests = [(m["repo"], m["tag"]) for m in json.loads(body)["manifests"]]

        def restore(digest):
            for path in sources.get(digest, []):
                if file_digest(path) == digest and upload_file(path, digest):
                    print(f"restored {digest} from {path}")
                    return
            raise SystemExit(f"no valid copy found for {digest}")

        def ensure_doc(raw, seen):
            doc = json.loads(raw)
            if doc.get("mediaType") == MEDIA_INDEX:
                for desc in doc["manifests"]:
                    d = desc["digest"]
                    if request("HEAD", f"/blobs/{d}")[0] != 200:
                        restore(d)
                    seen.add(d)
                    st, child_raw = request("GET", f"/blobs/{d}")
                    assert st == 200
                    ensure_doc(child_raw, seen)
            else:
                for desc in [doc["config"]] + doc["layers"]:
                    d = desc["digest"]
                    if request("HEAD", f"/blobs/{d}")[0] != 200:
                        restore(d)
                    seen.add(d)

        all_live = set()
        for repo, tag in manifests:
            st, mbody = request("GET", f"/manifests/{repo}/{tag}")
            assert st == 200
            ensure_doc(mbody, all_live)

        # Run external `blobd gc` while `blobd serve` is online!
        gc_out = subprocess.check_output(
            [sys.executable, "/app/blobd/blobd.py", "gc", "--root", ROOT, "--config", CONFIG],
            text=True,
        )
        print("external blobd gc:", gc_out.strip())

        for d in sorted(all_live):
            st, data = request("GET", f"/blobs/{d}")
            assert st == 200 and "sha256:" + hashlib.sha256(data).hexdigest() == d, d
        print(f"verified {len(manifests)} manifests / {len(all_live)} transitive blobs")
    finally:
        proc.send_signal(signal.SIGTERM)
        try:
            proc.wait(timeout=20)
        except subprocess.TimeoutExpired:
            proc.kill()
        shutil.rmtree(tmpdir, ignore_errors=True)


if __name__ == "__main__":
    main()
