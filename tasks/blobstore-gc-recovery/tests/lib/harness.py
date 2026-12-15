"""Verifier harness (v2): run submitted `blobd serve` and `blobd gc` as unprivileged user."""
import hashlib
import http.client
import json
import os
import pwd
import shutil
import signal
import socket
import subprocess
import sys
import threading
import time

BLOBD = "/app/blobd/blobd.py"
RUN_USER = "blobd"
MiB = 1024 * 1024


def run_ids():
    pw = pwd.getpwnam(RUN_USER)
    return pw.pw_uid, pw.pw_gid


def chown_tree(path):
    uid, gid = run_ids()
    for dirpath, dirnames, filenames in os.walk(path):
        os.chown(dirpath, uid, gid)
        for name in dirnames + filenames:
            p = os.path.join(dirpath, name)
            if not os.path.islink(p):
                os.chown(p, uid, gid)


def copy_store(src, dst):
    shutil.copytree(src, dst, symlinks=False, copy_function=shutil.copy2)
    chown_tree(dst)


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def write_config(path, grace=600, max_deletes_per_sec=0.0):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as fh:
        json.dump({
            "gc_grace_seconds": grace,
            "gc_max_deletes_per_sec": max_deletes_per_sec,
            "max_manifest_bytes": 1048576,
            "log_file": None,
        }, fh)
    os.chmod(path, 0o644)
    return path


def spawn_gc_cli(root, config_path):
    """Spawn `blobd.py gc` as the unprivileged run user in its own process group."""
    uid, gid = run_ids()
    env = {"PATH": "/usr/local/bin:/usr/bin:/bin", "HOME": "/tmp", "LANG": "C.UTF-8"}
    return subprocess.Popen(
        [sys.executable, BLOBD, "gc", "--root", root, "--config", config_path],
        user=uid, group=gid, extra_groups=[],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        stdin=subprocess.DEVNULL, start_new_session=True, cwd="/tmp", env=env,
    )


def run_gc_cli(root, config_path, timeout=600):
    proc = spawn_gc_cli(root, config_path)
    try:
        out, err = proc.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        proc.communicate()
        raise AssertionError(f"blobd gc timed out after {timeout}s")
    return proc.returncode, out.decode("utf-8", "replace"), err.decode("utf-8", "replace")


def kill_proc_group(proc):
    if proc is None:
        return
    try:
        os.killpg(proc.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass
    try:
        proc.wait(timeout=10)
    except subprocess.TimeoutExpired:
        pass


class DaemonDied(AssertionError):
    pass


class Daemon:
    def __init__(self, root, workdir, grace=600, max_deletes_per_sec=0.0, name="blobd"):
        self.root = root
        self.workdir = workdir
        self.name = name
        self.proc = None
        self.port = None
        os.makedirs(workdir, exist_ok=True)
        self.config = write_config(
            os.path.join(workdir, f"{name}-config.json"),
            grace=grace,
            max_deletes_per_sec=max_deletes_per_sec,
        )
        self.logpath = os.path.join(workdir, f"{name}.log")

    def start(self, timeout=120):
        uid, gid = run_ids()
        self.port = free_port()
        logf = open(self.logpath, "ab")
        env = {"PATH": "/usr/local/bin:/usr/bin:/bin", "HOME": "/tmp", "LANG": "C.UTF-8"}
        self.proc = subprocess.Popen(
            [sys.executable, BLOBD, "serve", "--root", self.root, "--port", str(self.port),
             "--config", self.config],
            user=uid, group=gid, extra_groups=[], stdout=logf, stderr=subprocess.STDOUT,
            stdin=subprocess.DEVNULL, start_new_session=True, cwd="/tmp", env=env)
        logf.close()
        deadline = time.time() + timeout
        while time.time() < deadline:
            if self.proc.poll() is not None:
                raise DaemonDied(f"blobd exited with {self.proc.returncode} during startup:\n"
                                 + self.log_tail())
            try:
                status, _h, _b = Client(self.port, timeout=2).req("GET", "/health")
                if status == 200:
                    return self
            except OSError:
                pass
            time.sleep(0.1)
        raise DaemonDied("blobd did not report healthy within %ss:\n%s" % (timeout, self.log_tail()))

    def client(self, timeout=120):
        return Client(self.port, timeout=timeout)

    def alive(self):
        return self.proc is not None and self.proc.poll() is None

    def kill(self):
        if self.proc is None:
            return
        kill_proc_group(self.proc)
        self.proc = None

    def stop(self):
        if self.proc is None:
            return
        try:
            os.killpg(self.proc.pid, signal.SIGTERM)
            self.proc.wait(timeout=15)
        except (ProcessLookupError, subprocess.TimeoutExpired):
            pass
        self.kill()

    def restart(self):
        self.stop()
        return self.start()

    def log_tail(self, n=40):
        try:
            with open(self.logpath, "rb") as fh:
                lines = fh.read().decode("utf-8", "replace").splitlines()
            return "\n".join(lines[-n:])
        except OSError:
            return "<no log>"

    def tree_pids(self):
        """Every process owned by the unprivileged run user (serve + external gc + helpers)."""
        uid, _gid = run_ids()
        out = []
        for name in os.listdir("/proc"):
            if not name.isdigit():
                continue
            try:
                with open(f"/proc/{name}/status") as fh:
                    for line in fh:
                        if line.startswith("Uid:"):
                            if int(line.split()[1]) == uid:
                                out.append(int(name))
                            break
            except (OSError, ValueError, IndexError):
                continue
        return out

    @staticmethod
    def _status_kib(pid, key):
        try:
            with open(f"/proc/{pid}/status") as fh:
                for line in fh:
                    if line.startswith(key + ":"):
                        return int(line.split()[1])
        except OSError:
            pass
        return 0

    def tree_rss_kib(self):
        return sum(self._status_kib(p, "VmRSS") for p in self.tree_pids())

    def tree_hwm_kib(self):
        return sum(self._status_kib(p, "VmHWM") for p in self.tree_pids())


class MemorySampler(threading.Thread):
    def __init__(self, daemon, interval=0.02):
        super().__init__(daemon=True)
        self.d = daemon
        self.interval = interval
        self.peak_kib = 0
        self._halt = threading.Event()

    def run(self):
        while not self._halt.is_set():
            self.peak_kib = max(self.peak_kib, self.d.tree_rss_kib(), self.d.tree_hwm_kib())
            time.sleep(self.interval)

    def finish(self):
        self.peak_kib = max(self.peak_kib, self.d.tree_hwm_kib())
        self._halt.set()
        self.join(timeout=5)
        return self.peak_kib


def sha(data):
    return "sha256:" + hashlib.sha256(data).hexdigest()


class Client:
    def __init__(self, port, timeout=120):
        self.port = port
        self.timeout = timeout

    def req(self, method, path, body=None, headers=None):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=self.timeout)
        try:
            hdrs = dict(headers or {})
            if body is None and method in ("PUT", "POST", "PATCH"):
                hdrs.setdefault("Content-Length", "0")
            conn.request(method, path, body=body, headers=hdrs)
            resp = conn.getresponse()
            data = resp.read()
            return resp.status, dict(resp.getheaders()), data
        finally:
            conn.close()

    def json(self, method, path, body=None, headers=None):
        status, _h, data = self.req(method, path, body, headers)
        try:
            return status, json.loads(data.decode() or "null")
        except ValueError:
            return status, None

    def head(self, digest):
        return self.req("HEAD", f"/blobs/{digest}")[0]

    def start_upload(self):
        status, doc = self.json("POST", "/uploads")
        assert status == 202, f"POST /uploads -> {status} {doc}"
        return doc["upload_id"]

    def patch(self, uid, data, content_range=None):
        hdrs = {"Content-Length": str(len(data))}
        if content_range is not None:
            hdrs["Content-Range"] = content_range
        return self.req("PATCH", f"/uploads/{uid}", body=data, headers=hdrs)[0]

    def finish(self, uid, digest, data=None):
        hdrs = {"Content-Length": str(len(data))} if data else None
        return self.req("PUT", f"/uploads/{uid}?digest={digest}", body=data or None,
                        headers=hdrs)[0]

    def upload(self, data, digest=None):
        uid = self.start_upload()
        st = self.patch(uid, data)
        assert st == 202, f"PATCH -> {st}"
        return self.finish(uid, digest or sha(data))

    def upload_stream(self, uid, chunks, total):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=self.timeout)
        try:
            conn.putrequest("PATCH", f"/uploads/{uid}")
            conn.putheader("Content-Length", str(total))
            conn.endheaders()
            for chunk in chunks:
                conn.send(chunk)
            resp = conn.getresponse()
            resp.read()
            return resp.status
        finally:
            conn.close()

    def finish_stream(self, uid, digest, chunks, total):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=self.timeout)
        try:
            conn.putrequest("PUT", f"/uploads/{uid}?digest={digest}")
            conn.putheader("Content-Length", str(total))
            conn.endheaders()
            for chunk in chunks:
                conn.send(chunk)
            resp = conn.getresponse()
            resp.read()
            return resp.status
        finally:
            conn.close()

    def blob_digest(self, digest):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=self.timeout)
        try:
            conn.request("GET", f"/blobs/{digest}")
            resp = conn.getresponse()
            h = hashlib.sha256()
            size = 0
            while True:
                chunk = resp.read(1 << 20)
                if not chunk:
                    break
                h.update(chunk)
                size += len(chunk)
            return resp.status, "sha256:" + h.hexdigest(), size
        finally:
            conn.close()

    def push(self, repo, tag, body):
        return self.req("PUT", f"/manifests/{repo}/{tag}", body=body,
                        headers={"Content-Length": str(len(body)),
                                 "Content-Type": "application/json"})

    def manifests(self):
        status, doc = self.json("GET", "/manifests")
        assert status == 200, status
        return {(m["repo"], m["tag"]) for m in doc["manifests"]}

    def gc(self):
        return self.json("POST", "/admin/gc")
