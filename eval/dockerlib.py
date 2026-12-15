"""Minimal Docker helpers shared by qc.py and eval_runner.py (stdlib only).

Every docker command that is executed is appended to a per-run command log so
that QC and calibration runs are fully reproducible from their logs.
"""
import json
import os
import shlex
import subprocess
import time

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
TASK = os.path.join(REPO, "tasks", "blobstore-gc-recovery")


def arch_of(platform):
    return platform.split("/")[-1]


class Docker:
    def __init__(self, platform="linux/arm64", cmdlog=None):
        self.platform = platform
        self.cmdlog = cmdlog

    def _log(self, args, rc, dur):
        if self.cmdlog:
            with open(self.cmdlog, "a") as fh:
                fh.write(json.dumps({"ts": time.strftime("%Y-%m-%dT%H:%M:%S"),
                                     "cmd": " ".join(shlex.quote(a) for a in args),
                                     "rc": rc, "sec": round(dur, 2)}) + "\n")

    def run(self, args, timeout=None, check=True, capture=True, input_bytes=None):
        t0 = time.time()
        try:
            p = subprocess.run(args, capture_output=capture, timeout=timeout, input=input_bytes)
        except subprocess.TimeoutExpired as exc:
            self._log(args, 124, time.time() - t0)
            out = (exc.stdout or b"") + (exc.stderr or b"")
            return 124, out.decode("utf-8", "replace")
        self._log(args, p.returncode, time.time() - t0)
        out = ((p.stdout or b"") + (p.stderr or b"")).decode("utf-8", "replace") if capture else ""
        if check and p.returncode != 0:
            raise RuntimeError(f"command failed ({p.returncode}): {' '.join(args)}\n{out[-3000:]}")
        return p.returncode, out

    # ------------------------------------------------------------ images
    def tags(self):
        a = arch_of(self.platform)
        return f"blobstore-gc-recovery-agent:{a}", f"blobstore-gc-recovery-verifier:{a}"

    def build(self, quiet=True):
        agent, verifier = self.tags()
        for tag, ctx in ((agent, os.path.join(TASK, "environment")),
                         (verifier, os.path.join(TASK, "tests"))):
            args = ["docker", "buildx", "build", "--platform", self.platform, "--load",
                    "-t", tag, ctx]
            if quiet:
                args.insert(3, "-q")
            self.run(args, timeout=1800)
        return agent, verifier

    # -------------------------------------------------------- containers
    def start(self, image, name, cpus=2, memory="2g"):
        self.run(["docker", "rm", "-f", name], check=False)
        self.run(["docker", "run", "-d", "--name", name, "--platform", self.platform,
                  "--network", "none", "--cpus", str(cpus), "--memory", memory,
                  "--memory-swap", memory, image, "sleep", "infinity"])
        return name

    def rm(self, name):
        self.run(["docker", "rm", "-f", name], check=False)

    def exec(self, name, command, timeout=600, user=None, workdir=None):
        args = ["docker", "exec"]
        if user:
            args += ["-u", user]
        if workdir:
            args += ["-w", workdir]
        args += [name, "bash", "-lc", command]
        return self.run(args, timeout=timeout, check=False)

    def cp_in(self, name, src, dst):
        self.run(["docker", "cp", src, f"{name}:{dst}"])

    def cp_out(self, name, src, dst):
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        return self.run(["docker", "cp", f"{name}:{src}", dst], check=False)[0] == 0

    # ---------------------------------------------------------- grading
    def collect_artifacts(self, name, outdir):
        ok1 = self.cp_out(name, "/app/blobd", os.path.join(outdir, "app", "blobd"))
        ok2 = self.cp_out(name, "/var/lib/blobd", os.path.join(outdir, "var", "lib", "blobd"))
        return ok1 and ok2

    def grade(self, artifacts, outdir, name):
        """Fresh verifier container + artifacts -> run tests/test.sh -> reward dict."""
        _agent, verifier = self.tags()
        self.start(verifier, name)
        try:
            app = os.path.join(artifacts, "app", "blobd")
            store = os.path.join(artifacts, "var", "lib", "blobd")
            if os.path.isdir(app):
                self.cp_in(name, app, "/app/blobd")
            if os.path.isdir(store):
                self.exec(name, "mkdir -p /var/lib")
                self.cp_in(name, store, "/var/lib/blobd")
            t0 = time.time()
            rc, out = self.exec(name, "bash /tests/test.sh", timeout=2400)
            os.makedirs(outdir, exist_ok=True)
            with open(os.path.join(outdir, "test_output.txt"), "w") as fh:
                fh.write(out)
            self.cp_out(name, "/logs/verifier", os.path.join(outdir, "verifier"))
            reward_path = os.path.join(outdir, "verifier", "reward.json")
            if rc == 0 and os.path.exists(reward_path):
                with open(reward_path) as fh:
                    reward = json.load(fh)
            else:
                reward = {"reward": None, "verifier_error": f"test.sh exit {rc}"}
            reward["verifier_seconds"] = round(time.time() - t0, 1)
            return reward
        finally:
            self.rm(name)

    def isolation_scan(self, name):
        """Evidence that no grader/solution material is inside the agent container."""
        cmd = ("for p in /tests /solution /oracle /logs/verifier; do "
               "[ -e $p ] && echo \"PRESENT $p\" || echo \"absent $p\"; done; "
               "find / -xdev \\( -name 'test_blobd.py' -o -name 'solve.sh' -o -name 'repair.py' "
               "-o -name 'incident.json' -o -name 'build_incident.py' -o -name 'score.py' \\) "
               "-not -path '/proc/*' 2>/dev/null | sed 's/^/FOUND /'; echo scan-done")
        return self.exec(name, cmd, timeout=120)[1]
