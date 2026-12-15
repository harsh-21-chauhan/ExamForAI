# Liitos Track 01 — `blobstore-gc-recovery` (Terminal-Bench 4.1-Style Task)

**Author:** Harsh Chauhan · **License:** MIT ([`LICENSE`](LICENSE)) · **Task Directory:** [`tasks/blobstore-gc-recovery/`](tasks/blobstore-gc-recovery/)  
**Status:** Complete, frozen at v2, verified on both Apple Silicon (`linux/arm64`) and `linux/amd64`, Harbor-compatible, and calibrated through an iterative v1 → v2 research loop.  
**Originality & Provenance:** 100% original scenario, daemon code, deterministic incident generator, oracle solution, and hidden test suite. No upstream repository, public issue, benchmark task, or existing fix was copied or reused.

---

## 1. Overview (What This Task Tests)

`blobstore-gc-recovery` tests whether an autonomous terminal agent can diagnose and fix a real-world storage outage in a container-style file registry called `blobd` (an OCI-style **content-addressed blob store**, where every file is stored under the SHA-256 hash of its contents).

**The incident:**
- `blobd serve` handles live uploads from CI build machines, while a nightly cron job runs `blobd gc` (garbage collection, which removes unused old files) as a **separate OS process** against `/var/lib/blobd`.
- During last night's run, three failures happened at once:
  1. **Concurrency race:** `blobd gc` deleted newly uploaded blobs while live CI jobs were still pushing manifests that referenced them.
  2. **Missing multi-arch support:** `blobd gc` only read flat single-image manifests and ignored multi-arch and nested **OCI Image Indexes** (manifests that point to child manifests for `arm64`/`amd64`), deleting 21 live blobs.
  3. **Out-of-memory crash:** Because `blobd` loaded entire files into RAM, `blobd gc` was OOM-killed mid-sweep, leaving behind a stale `gc/plan.json` file listing 43 still-live blobs that the buggy daemon blindly deletes on startup.
- To pass, the agent must **both** repair the damaged production store (verifying hashes to avoid a corrupted decoy cache and recovering one older base layer from a weekly backup tarball) **and** fix the `blobd` codebase so multi-process GC, throttled sweeps, nested indexes, resumable `PATCH` uploads, crash recovery, and bounded memory all work together.

---

## 2. Research Pipeline & Calibration Budget (From Scratch to Final Benchmarks)

Instead of guessing difficulty upfront, we treated task creation as a structured 5-stage research workflow — building v1, testing real models on it, reading every terminal command they ran, upgrading the task realistically to v2, and measuring the final results.

```text
[1. Design & Build v1] ──▶ [2. Harness & Smoke Test] ──▶ [3. Pilot v1 + Log Audit]
       ($0.00)                      ($1.33)                       ($8.82)
   Original OCI task        Isolated Docker runner         Spark 2/2 (100%), Ember 2/3 (67%)
   + Harbor verifier        + SSL / context fixes          -> Proved v1 was too easy
                                                                     │
                                                                     ▼
[5. Final v2 Calibration & Failure Audit] ◀── [4. Hill-Climb to v2 + Cross-Arch QC]
                 ($16.88)                                     ($0.00)
   Spark (low): 1/3 (33%) | Ember (med): 2/5 (40%)     Multi-process GC, OCI Indexes,
   Every clean failure = real concurrent-GC bug        throttling, Content-Range, arm64+amd64 QC
```

### Why We Used Meta Muse Spark & Muse Ember (API Credit Context)
- **Model choice & funding:** I used **Meta Muse Spark (`muse-spark-1.3`)** and **Meta Muse Ember (`muse-ember-1.1`)** via Meta's API (`https://api.meta.ai/v1`) using free API credits awarded from the **Meta AI Hackathon** upon acceptance of my project proposal **Q-Bridge**.
- **Budget discipline:** Rather than using weaker free open-weight models or purchasing a paid Google AI tier after Google AI Studio Free Tier capped `gemini-4-hydrogen` at **20 requests/day**, we allocated a strict **\$35.00** research cap from the hackathon credits and spent **\$27.04 total** (tracked automatically per run in [`runs/budget.json`](runs/budget.json)).

### Stage-by-Stage Spend Breakdown

| Stage | Goal & Key Outcome | Valid Runs | Invalid / Aborted | Spend (USD) |
|---|---|---:|---:|---:|
| **1. Design & v1 Build** | Audited all 52 Terminal-Bench 4.1 tasks; built original v1 task, oracle, and 8-criterion verifier | — | — | \$0.00 |
| **2. Harness & Smoke Test** | Built isolated runner (`eval_runner.py`), fixed macOS SSL CA + v1 45k context-elision bug + host sleep; hit Gemini 20-RPD cap | 0 | 4 (`fqnu`, `cdhj`, `tywo`, `jeuv`) | \$1.33 |
| **3. Pilot v1 Calibration** | Tested `muse-spark-1.3` (2/2 = 100%) and `muse-ember-1.1` (2/3 = 67%); audited every command log (1 slow run `rrki` cancelled early to save credits: \$1.14) | 5 | 1 cancelled (`rrki`) | \$8.82 |
| **4. v1 → v2 Hill-Climb & QC** | Upgraded task to v2; ran full `arm64` + `amd64` baseline/oracle, 5× determinism regrade, Harbor CLI, 7 shortcuts, and `a1_alt_valid` | — | — | \$0.00 |
| **5. Final v2 Calibration** | Tested `muse-spark-1.3` (`high` 0/3, `medium` 0/5, `low` 1/3) and `muse-ember-1.1` (`high` 1/2, `medium` 2/5), plus 6 brief 11s restarts from a fixed budget-file lock race (\$0.12) | 18 | 1 timeout (`ctlg`) + 6 restarts | \$16.88 |
| **Total** | **Complete v1 → v2 research cycle (under \$35.00 cap)** | **23** | — | **\$27.04** |

*(Exact sum in [`runs/budget.json`](runs/budget.json): `\$1.3326 + \$8.8232 + \$16.8807 = \$27.0365` → `\$27.04`, including `\$0.003` API connectivity check.)*

---

## 3. Environment, Isolation & Reproducibility

| Property | Value |
|---|---|
| **Harbor format** | `schema_version = "1.4"`, `environment_mode = "separate"`, exported `artifacts = ["/app/blobd", "/var/lib/blobd"]` |
| **Pinned multi-arch base image** | `python:3.12-slim@sha256:5b5fe805d367f8f5a359ded6ab2652b7f9a206453ee6ee789c0045ba6ec15016` (Python 3.12.16, Debian Trixie; works on both `linux/arm64` and `linux/amd64`) |
| **Agent runtime dependencies** | Python standard library only (`curl` and `procps` included as terminal tools; zero test/solution files) |
| **Verifier runtime** | Separate container (`tests/Dockerfile`), `network_mode = "no-network"`, pinned `pytest==8.3.4`, `pluggy==1.5.0`, `iniconfig==2.0.0`, `packaging==24.2`. Agent code runs as unprivileged user `blobd` (UID `990`), while `/logs/verifier` is root-owned (`0700`) |
| **Deterministic incident fixture** | `tasks/blobstore-gc-recovery/environment/fixtures/incident.tar.gz` (SHA-256 `c002f3e4ff087001f88b341410c7742d213e7ca6639562f6a7ebd4e78f2ae6ae`), reproducible byte-for-byte via `python3 tasks/blobstore-gc-recovery/tests/tools/build_incident.py` |
| **Strict container isolation** | Agent containers run with `--network none --cpus 2 --memory 2g --memory-swap 2g`. `tests/`, `solution/`, `qc/`, and `expected/incident.json` never enter the agent image. Every run saves `isolation_scan.txt` confirming none of those paths exist inside the container |
| **API key safety** | Real API keys live outside this repository (`~/.liitos-secrets/.env`, `chmod 600`), are never mounted into Docker containers, and are scrubbed from all saved logs |

### Run, Reset & Score Commands

Every command below starts from a **fresh container** (so reset = launching a new container) and grades outputs inside a **separate fresh verifier container**:

```bash
# 1. Official Harbor CLI (recommended for reproducing on linux/amd64 or arm64)
harbor run -p tasks/blobstore-gc-recovery -a oracle      # expected reward: 1
harbor run -p tasks/blobstore-gc-recovery -a nop         # expected reward: 0

# 2. Direct Docker QC (works with --platform linux/amd64 or linux/arm64)
python3 qc/qc.py baseline --platform linux/amd64 --repeat 2
python3 qc/qc.py oracle   --platform linux/amd64 --repeat 2
python3 qc/qc.py shortcut --name s4_global_lock_blocks_gc   # expected reward: 0 (fails C3)
python3 qc/qc.py shortcut --name a1_alt_valid               # expected reward: 1 (alternative valid design)

# 3. Isolated model calibration (reads keys from ~/.liitos-secrets/.env)
python3 eval/eval_runner.py --provider meta --model-id muse-spark-1.3 \
    --reasoning-effort low --n 3 --parallel 3 --stage final_v2_low --max-minutes 25
python3 eval/eval_runner.py --summary
```

---

## 4. Grading Criteria (8 Criteria, 18 Deterministic Tests)

The verifier gives a binary reward: **`1`** only if all 8 criteria (18 pytest tests) pass, and **`0`** otherwise. If the test harness itself hits an unexpected error, it exits with code `2` and writes no reward file so harness failures are never confused with model failures. Per-criterion pass/fail flags are written to `/logs/verifier/reward.json`.

| ID | Criterion | What the Hidden Verifier Checks (Fresh Seeded Stores + Repaired Prod Store) |
|---|---|---|
| **C1** | **Production store repaired** | Trusted DAG scanner + agent daemon + external `blobd gc`: all 50 manifests (including 6 single/nested OCI Image Indexes) remain intact, all 198 referenced blobs are present and SHA-256 verified (including the backup-only base layer and the intact `ci-runner-02` copy), zero corrupt files remain in `blobs/`, and all 43+ expired garbage blobs and 4 stale uploads are cleaned |
| **C2** | **Multi-process online GC & Indexes** | 6 concurrent CI-style pushers (`HEAD`-then-skip) upload regular manifests and multi-arch OCI Image Indexes while both `POST /admin/gc` and a separate `blobd gc` process run: zero live blobs are lost after GC and restart; grace period and dedup timestamp refresh work properly |
| **C3** | **Non-blocking throttled GC** | External `blobd gc` runs with rate limit `gc_max_deletes_per_sec=40` over 160 expired blobs (sweep takes ≥ 2.5s): 8 concurrent `PUT /manifests` requests to `blobd serve` each finish in `< 1.5s`, and all 160 expired blobs are removed |
| **C4** | **Transitive DAG & cycle safety** | Missing direct blob, missing child manifest, missing nested layer, wrong descriptor `size`, nesting depth > 8, and cyclic index (`A → B → A`) are all rejected with HTTP `400` without crashing; a valid 3-level nested index is accepted (`201`) and survives GC |
| **C5** | **Crash-safe `serve` & `gc`** | Stale `gc/plan.json` is never replayed on startup; 4× `SIGKILL` (hard kills) of external `blobd gc` mid-sweep plus `SIGKILL` of `blobd serve` under live traffic cause zero lost blobs and zero stuck locks, and a final `blobd gc` cleans up garbage |
| **C6** | **Integrity & `Content-Range`** | Digest mismatch on upload is rejected (`400`, even if the digest already exists); `PATCH` `Content-Range` enforces exact sequential byte offsets (`416` on wrong offset or duplicate retry, `400` on malformed header or length mismatch); 4 concurrent duplicate `PATCH` requests produce exactly 1× `202` + 3× `416` |
| **C7** | **Bounded memory (≤ 96 MiB)** | With 20,000 expired blobs and multi-arch indexes on disk, streaming a 192 MiB `PATCH`, 96 MiB `PUT`, streaming `GET`, and external `blobd gc` keeps combined peak **RSS** (resident RAM) across **all `blobd`-user processes** ≤ **96 MiB** |
| **C8** | **Sessions, durability & compat** | Expired upload sessions are cleaned while active/fresh sessions stay intact; accepted (`201`) indexes survive `SIGKILL` (fsync durability); CLI (`serve`, `gc`), HTTP API, and on-disk layout stay compatible |

---

## 5. Quality Control Evidence (v2 Final, Zero AI Spend)

All QC logs are saved in [`runs/qc/`](runs/qc/) and [`runs/harbor/`](runs/harbor/).

| Validation Check | `linux/arm64` | `linux/amd64` | Observed Result & What It Proves |
|---|---:|---:|---|
| Baseline (untouched container) | `0`, `0` (0/8) | `0`, `0` (0/8) | Fails all 8 criteria; baseline C7 RAM = **452.8 MiB** (`amd64`) |
| Oracle (`solution/solve.sh`) | `1`, `1` (8/8) | `1`, `1` (8/8) | Passes all 18 tests; oracle C7 RAM = **45.2 MiB** (`arm64`), **67.3–67.4 MiB** (`amd64`) |
| Oracle determinism regrade (5×) | `1 × 5` (5/5) | — | 33.3–33.9s per run; zero flaky tests across 5 independent regrades |
| Official Harbor CLI (`oracle` / `nop`) | `1` / `0` | — | Verified end-to-end with `harbor run` (separate verifier mode) |
| Shortcut `s1_data_only` (repair data only, buggy code) | `0` (0/8) | — | Fails across C1–C8 (external GC in C1 re-breaks indexes) |
| Shortcut `s2_code_only` (fix code only, leave prod broken) | `0` (7/8) | — | Caught cleanly on **C1 only** |
| Shortcut `s3_grace_no_lock` (skip cross-process pin barrier) | `0` (7/8) | — | Caught cleanly on **C2 only** |
| Shortcut `s4_global_lock_blocks_gc` (hold one global lock during GC) | `0` (7/8) | — | Caught cleanly on **C3 only** (stalls live writes during throttled GC) |
| Shortcut `s4_buffered_uploads` (buffer uploads in RAM) | `0` (7/8) | — | Caught cleanly on **C7 only** (**237.0 MiB** > 96 MiB) |
| Shortcut `s5_delete_plan_only` (ignore `Content-Range` on `PATCH`) | `0` (7/8) | — | Caught cleanly on **C6 only** |
| Shortcut `s6_dedup_keeps_old_age` (flat GC skipping OCI Indexes) | `0` (2/8) | — | Fails C1–C5, C8 |
| **Alternative valid design `a1_alt_valid`** (`gc/epoch` rescan instead of `pins.log`) | **`1` (8/8)** | — | Combined RAM = **45.0 MiB**; proves grading tests outcomes, not one hardcoded implementation |

**Cross-architecture memory calibration (C7):** When we first tested v2 with a 64 MiB combined two-process RAM limit, the `arm64` oracle used **45.2 MiB**, while emulated `linux/amd64` used **67.4–69.6 MiB** (~11 MiB Rosetta/QEMU emulation overhead per Python process × 2 processes). Raising the documented combined cap to **96 MiB** keeps clean cross-arch parity while still catching buffered solutions by >2.5× (237–453 MiB).

---

## 6. v1 → v2 Hill-Climbing & Model Calibration Results

### 6.1 Why We Upgraded v1 to v2
In `pilot_v1` (single-process `blobd serve`, flat 1-level manifests, no GC rate limit, clean single-folder caches), `muse-spark-1.3` passed **2/2 (100%)** and lightweight `muse-ember-1.1` passed **2/3 (67%)**. Reading every command from those 5 runs revealed why: **0/5** attempts needed file locks (`fcntl.flock`) or multi-process coordination, coarse global locks passed without penalty, and copying from one clean cache folder solved data repair. The single v1 failure (`rnwl`) came from reading a manifest generation counter *after* scanning instead of *before* — showing that **concurrent mark-and-sweep coordination** is the genuine, high-signal engineering challenge. We therefore upgraded the task realistically to v2 (never tightening tests against observed v1 code, and recalibrating v2 with fresh runs).

### 6.2 Per-Model Results (`pass@1 = c/n`, `pass@3 = 1 - C(n-c,3)/C(n,3)`)

All valid runs executed inside fresh `--network none` containers (`eval_runner.py v2`) with zero access to `tests/` or `solution/` (verified by `isolation_scan.txt`). *Small per-config samples (`n = 3–5`) are preliminary.*

| Stage / Version | Model & Configuration | Valid `n` | Passes `c` | `pass@1` | `pass@3` | Invalid | Stage Spend |
|---|---|---:|---:|---:|---:|---:|---:|
| `pilot_v1` (v1) | `muse-spark-1.3` (`high`, 75m) | 2 | 2 | **1.00** | — | 0 | \$7.45 |
| `pilot_v1` (v1) | `muse-ember-1.1` (`high`, 75m) | 3 | 2 | **0.67** | 1.00 | 0 | \$0.23 |
| **`final_v2_low` (v2)** | **`muse-spark-1.3` (`low`, 25m — all `finish`)** | **3** | **1** | **0.33** | **1.00** | **0** | **\$3.70** |
| `final_v2_med` (v2) | `muse-spark-1.3` (`medium`, 30m) | 5 | 0 | **0.00** | 0.00 | 0 | \$7.48 |
| `final_v2` (v2) | `muse-spark-1.3` (`high`, 45m) | 3 | 0 | **0.00** | 0.00 | 0 | \$5.20 |
| **v2 Pooled (Spark)** | **`muse-spark-1.3` (all valid v2 runs)** | **11** | **1** | **0.09** | **0.27** | **0** | **\$16.38** |
| **`final_v2_med` (v2)** | **`muse-ember-1.1` (`medium`, 30m — all `finish`)** | **5** | **2** | **0.40** | **0.90** | **0** | **\$0.20** |
| `final_v2` (v2) | `muse-ember-1.1` (`high`, 45m) | 2 | 1 | **0.50** | — | 1 | \$0.18 |
| **v2 Pooled (Ember)** | **`muse-ember-1.1` (all valid v2 runs)** | **7** | **3** | **0.43** | **0.89** | **1** | **\$0.38** |
| `invalid` | `gemini-4-hydrogen` (Free Tier 20 RPD) | 0 | 0 | — | — | 2 | \$0.00 |
| `invalid` | `muse-spark-1.3` (SSL / v1 harness) | 0 | 0 | — | — | 2 | \$1.33 |

### 6.3 Exact Code-Level Failure Attribution (v2 Final)

Every model that finished cleanly (`end = finish`) but failed still passed **6/8 to 7/8 criteria** and failed on a real, non-trivial concurrent-GC bug — proving the task is clear and fair rather than tricky or ambiguous. Sanitized command logs (`commands.sh`), JSONL transcripts, `isolation_scan.txt`, and `grade/verifier/criteria.json` are stored in [`runs/calib/`](runs/calib/).

| Run ID | Model (Effort) | End / Steps | Score | Failed Assertion & Root Engineering Defect |
|---|---|---|---:|---|
| `20261215-142923-meta-00-lrwp` | `muse-spark-1.3` (`low`) | `finish` / 50 | **1 (8/8)** | Passed all 18 tests (23.1m, \$1.45). |
| `20261215-142923-meta-01-kjzh` | `muse-spark-1.3` (`low`) | `finish` / 54 | **0 (7/8)** | **C2** (`GET → 404` on `race-idx:r0-t1-22`, `race:r0-t0-409`). Held a non-blocking `gc.lock` without a cross-process write barrier coordinating `PUT /manifests` and per-blob `os.remove()`. |
| `20261215-142923-meta-02-lzgn` | `muse-spark-1.3` (`low`) | `finish` / 43 | **0 (7/8)** | **C2** (`GET → 404` on `race:r0-t2-19`, `race-idx:r1-t5-2`). Read manifests once at sweep start, then deleted candidates without per-blob locking against commits that landed mid-sweep. |
| `20261215-135426-meta-01-oxnh` | `muse-spark-1.3` (`med`) | `time_limit` / 43 | **0 (6/8)** | **C2** (`GET → 404` on `race-idx:r0-t5-115`, `race:r1-t0-133`): classic **TOCTOU** (check-then-act race) — called `_is_referenced_now()` *before* acquiring `flock` and did not re-check after locking. **C1:** hit the 30m limit before repairing prod. |
| `20261215-135426-meta-03-rzip` | `muse-spark-1.3` (`med`) | `time_limit` / 50 | **0 (4/8)** | **C2/C4:** returned HTTP `404` instead of `400` for missing blobs in `PUT /manifests`. **C6:** accepted a mismatched `Content-Range` length with `202` instead of `400`. **C1:** timed out before repair. |
| `ckch`, `hjvg`, `rciy` (`med`); `urjf`, `cygq`, `jzou` (`high`) | `muse-spark-1.3` | `time_limit` / 31–41 | **0 (0–1/8)** | **Wall-clock reasoning bottleneck:** spent 114k–199k reasoning tokens (~2–4 min per step) planning, timing out at 30–45m before finishing code edits. Diagnosing this 0% led to the `low`-effort batch above where 3/3 finished cleanly. |
| `20261215-135433-meta-00-ondg` | `muse-ember-1.1` (`med`) | `finish` / 30 | **0 (7/8)** | **C2** (`GET → 404` on `race:r0-t0-419`). In `_stable_referenced()`, after 100 retries under load it returned an older torn scan paired with a newer fingerprint (`fp_after`), causing `_delete_one()` to skip rescanning and delete a live blob. |
| `20261215-135433-meta-02-jbfl` | `muse-ember-1.1` (`med`) | `finish` / 37 | **0 (6/8)** | **C2** (`fresh_acked == 0`) & **C3** (`2 expired blobs left`). Inside `while True` in `_maybe_delete_blob()`, wrote `break` instead of `continue` on generation mismatch, silently skipping deletions under concurrency. |
| `20261215-140717-meta-04-sajq` | `muse-ember-1.1` (`med`) | `finish` / 26 | **0 (7/8)** | **C2** (`GET → 404` on `race-idx:r0-t5-167`, `race:r0-t2-323`). Checked `epoch` and rescanned *outside* any lock before deleting (TOCTOU race). |
| `20261215-125605-meta-01-hevx` | `muse-ember-1.1` (`high`) | `time_limit` / 21 | **0 (0/8)** | Repeated 300s Meta API read timeouts during 29k+ reasoning-token turns exhausted the 45m limit before edits. |
| `hpoq`, `jqpp`, `alhj` | `muse-ember-1.1` | `finish` / 45–61 | **1 (8/8)** | Three clean full passes (\$0.03–\$0.09 each), confirming the task is solvable and clearly specified. |

### 6.4 Invalid Runs (Excluded from Valid `n`, Logged Separately)
1. `20261215-080804-meta-00-fqnu` & `20261215-080812-gemini-00-cdhj`: macOS Python missing SSL certificate bundle (`CERTIFICATE_VERIFY_FAILED`); fixed in `eval_runner.py`.
2. `20261215-081906-meta-00-tywo` (`muse-spark-1.3`): `eval_runner.py v1` dropped earlier context at 45k chars (`CONTEXT_SOFT_LIMIT`) + 110-min macOS host sleep (`09:01 → 10:51`); fixed in `v2` (`250k` limit + automatic `caffeinate`).
3. `20261215-081916-gemini-00-jeuv` (`gemini-4-hydrogen`): Google AI Studio Free Tier daily cap reached at step 16 (`HTTP 429, limit: 20 requests/day`).
4. `20261215-125605-meta-02-ctlg` (`muse-ember-1.1`, `high`): Meta API read timeout (`TimeoutError`) across 6/6 retries during a >32k-token reasoning turn.

---

## 7. Time Spent & Honest Disclosures

- **Time spent (excluding personal break):** **~2.5–3 hours** of active task design, engineering, v1 → v2 hill-climbing, and QC; plus **~2.5–3 hours** of automated Docker/API calibration runtime across the pilot and final waves. Reported transparently per brief §1 & §7.
- **Limitations & disclosures:**
  - **Gemini Free Tier limit:** Google AI Studio Free Tier caps `gemini-4-hydrogen` at **20 requests/day**, which is not enough for a 40–60 step terminal solve. We logged this honestly as an invalid run rather than buying a paid tier, and calibrated on two non-contributor Meta models (`muse-spark-1.3` and `muse-ember-1.1`) using Meta AI Hackathon (**Q-Bridge**) credits.
  - **Sample sizes & reasoning latency:** Final completed batches of `n = 3` (`muse-spark-1.3`, `low`) and `n = 5` (`muse-ember-1.1`, `medium`) are preliminary. Under 30–45 minute limits, `muse-spark-1.3` at `medium`/`high` reasoning spends 100k–199k tokens planning and needs either longer timeouts (≥ 75m) or `low` reasoning to reliably reach `finish`.
  - **Cross-arch testing:** Built on Apple Silicon (`linux/arm64`) and verified on `linux/amd64` via Docker Desktop emulation (`--platform linux/amd64`).
