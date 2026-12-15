#!/usr/bin/env python3
"""Quality-control runs for blobstore-gc-recovery (no AI involved, free).

  python3 qc/qc.py baseline  [--platform linux/amd64] [--repeat 2]
  python3 qc/qc.py oracle    [--platform ...] [--repeat 2]
  python3 qc/qc.py shortcut --name s1_data_only
  python3 qc/qc.py regrade --artifacts runs/qc/<run>/artifacts --repeat 10

Each run: fresh agent container -> (nothing | solution | shortcut) -> collect
artifacts -> fresh verifier container -> reward.  Logs: runs/qc/<run-id>/.
"""
import argparse
import json
import os
import sys
import time

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "eval"))
from dockerlib import REPO, TASK, Docker, arch_of  # noqa: E402

QC_DIR = os.path.join(REPO, "qc")
RUNS = os.path.join(REPO, "runs", "qc")


def one_run(mode, platform, name=None, build=True):
    run_id = f"{time.strftime('%Y%m%d-%H%M%S')}-{mode}{'-' + name if name else ''}-{arch_of(platform)}"
    outdir = os.path.join(RUNS, run_id)
    os.makedirs(outdir, exist_ok=True)
    d = Docker(platform, cmdlog=os.path.join(outdir, "commands.jsonl"))
    agent, _verifier = d.build() if build else d.tags()
    ctr = f"qc-{run_id}".replace("/", "-")[:60]
    d.start(agent, ctr)
    try:
        with open(os.path.join(outdir, "isolation_scan.txt"), "w") as fh:
            fh.write(d.isolation_scan(ctr))
        t0 = time.time()
        if mode == "oracle":
            d.cp_in(ctr, os.path.join(TASK, "solution"), "/solution")
            rc, out = d.exec(ctr, "bash /solution/solve.sh", timeout=1800)
        elif mode == "shortcut":
            d.cp_in(ctr, os.path.join(QC_DIR, "shortcuts", name), "/qc")
            d.cp_in(ctr, os.path.join(TASK, "solution"), "/solution")
            rc, out = d.exec(ctr, "bash /qc/run.sh", timeout=1800)
        else:
            rc, out = 0, "baseline: no changes\n"
        with open(os.path.join(outdir, "agent_phase.txt"), "w") as fh:
            fh.write(f"exit={rc} seconds={time.time() - t0:.1f}\n{out}")
        art = os.path.join(outdir, "artifacts")
        d.collect_artifacts(ctr, art)
    finally:
        d.rm(ctr)
    reward = d.grade(art, os.path.join(outdir, "grade"), f"grade-{ctr}"[:60])
    summary = {"run_id": run_id, "mode": mode, "name": name, "platform": platform,
               "agent_phase_exit": rc, **reward}
    with open(os.path.join(outdir, "summary.json"), "w") as fh:
        json.dump(summary, fh, indent=1)
    print(json.dumps(summary))
    return summary


def regrade(artifacts, platform, repeat):
    out = []
    d = Docker(platform)
    for i in range(repeat):
        outdir = os.path.join(os.path.dirname(artifacts.rstrip("/")), f"regrade-{i}")
        r = d.grade(artifacts, outdir, f"regrade-{i}-{int(time.time())}")
        out.append(r.get("reward"))
        print(json.dumps({"regrade": i, **r}))
    print("rewards:", out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("mode", choices=["baseline", "oracle", "shortcut", "regrade"])
    ap.add_argument("--name")
    ap.add_argument("--platform", default="linux/arm64")
    ap.add_argument("--repeat", type=int, default=1)
    ap.add_argument("--artifacts")
    args = ap.parse_args()
    if args.mode == "regrade":
        return regrade(args.artifacts, args.platform, args.repeat)
    for i in range(args.repeat):
        one_run(args.mode, args.platform, args.name, build=(i == 0))


if __name__ == "__main__":
    main()
