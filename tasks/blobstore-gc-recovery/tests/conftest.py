import os
import shutil
import sys

import pytest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "lib"))

from harness import Daemon, chown_tree, run_ids  # noqa: E402

BASE = "/tmp/blobd-verifier"


class Work:
    def __init__(self, path):
        self.path = path
        self.daemons = []

    def dir(self, name):
        d = os.path.join(self.path, name)
        os.makedirs(d, exist_ok=True)
        chown_tree(d)
        return d

    def daemon(self, root, grace=600, max_deletes_per_sec=0.0, name="blobd"):
        dm = Daemon(root, os.path.join(self.path, "logs"), grace=grace,
                    max_deletes_per_sec=max_deletes_per_sec, name=name)
        self.daemons.append(dm)
        return dm


@pytest.fixture
def work(request):
    os.makedirs(BASE, exist_ok=True)
    os.chmod(BASE, 0o755)
    path = os.path.join(BASE, request.node.name)
    shutil.rmtree(path, ignore_errors=True)
    os.makedirs(path)
    os.chmod(path, 0o755)
    w = Work(path)
    yield w
    for dm in w.daemons:
        if dm.proc is not None:
            print(f"--- {dm.name} log tail ---\n{dm.log_tail()}")
        dm.stop()
    shutil.rmtree(path, ignore_errors=True)


@pytest.fixture(scope="session")
def uidgid():
    return run_ids()
