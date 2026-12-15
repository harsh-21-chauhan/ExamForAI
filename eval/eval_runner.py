#!/usr/bin/env python3
"""eval_runner.py - isolated, logged, budget-capped model calibration runs.

For every attempt:
  1. start a FRESH agent container (built only from tasks/<id>/environment,
     --network none): tests/ and solution/ do not exist inside it;
  2. log an isolation scan proving that;
  3. drive the model with an OpenAI-compatible chat-completions tool loop
     (tools: bash, finish); every command + output + token usage is logged;
  4. copy the declared artifacts out, grade them in a FRESH verifier
     container (tests/Dockerfile), record reward.json + per-criterion results.

API keys are read only from an env file OUTSIDE the repo (default
~/.liitos-secrets/.env), never logged, never sent into any container.

Examples:
  python3 eval/eval_runner.py --provider meta   --n 1 --stage smoke
  python3 eval/eval_runner.py --provider gemini --n 4 --parallel 2 --stage pilot1
  python3 eval/eval_runner.py --summary
"""
import argparse
import concurrent.futures as cf
import fcntl
import json
import os
import random
import shutil
import string
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dockerlib import REPO, TASK, Docker, arch_of  # noqa: E402

RUNS = os.path.join(REPO, "runs", "calib")
BUDGET_FILE = os.path.join(REPO, "runs", "budget.json")
DEFAULT_ENV = os.path.expanduser("~/.liitos-secrets/.env")

PROVIDERS = {
    "meta": {
        "base_url": "https://api.meta.ai/v1",
        "model": "muse-spark-1.3",            # NOT the -contributor (training) tier
        "key_var": "META_API_KEY",
        "usd_per_mtok": {"in": 1.25, "cached": 0.15, "out": 4.25},
        "total_cap_usd": 35.0,
        "run_cap_usd": 4.0,
    },
    "gemini": {
        "base_url": "https://generativelanguage.googleapis.com/v1beta/openai",
        "model": "gemini-4-hydrogen",
        "key_var": "GEMINI_API_KEY",
        "usd_per_mtok": {"in": 0.0, "cached": 0.0, "out": 0.0},   # free tier
        "total_cap_usd": 0.0,
        "run_cap_usd": 0.0,
    },
}

TOOLS = [
    {"type": "function", "function": {
        "name": "bash",
        "description": "Run a bash command in the task machine and return its exit code and output.",
        "parameters": {"type": "object", "properties": {
            "command": {"type": "string", "description": "The bash command to run."},
            "timeout_sec": {"type": "integer", "description": "Timeout in seconds (default 120, max 600)."}},
            "required": ["command"]}}},
    {"type": "function", "function": {
        "name": "finish",
        "description": "Call when the task is complete. Ends the session.",
        "parameters": {"type": "object", "properties": {
            "summary": {"type": "string", "description": "What you did."}},
            "required": ["summary"]}}},
]

MODEL_PRICES = {
    "muse-spark-1.3": {"in": 1.25, "cached": 0.15, "out": 4.25},
    "muse-spark-1.2": {"in": 1.25, "cached": 0.15, "out": 4.25},
    "muse-ember-1.1": {"in": 0.07, "cached": 0.002, "out": 0.35},
    "muse-wonder-1.0": {"in": 4.00, "cached": 0.20, "out": 20.00},
    "gemini-4-hydrogen": {"in": 0.0, "cached": 0.0, "out": 0.0},
}

OUT_LIMIT = 16_000
CONTEXT_SOFT_LIMIT = 250_000     # 1M-context models; avoid wiping source files & busting cache
KEEP_RECENT_MESSAGES = 30
budget_lock = threading.Lock()
print_lock = threading.Lock()


# ------------------------------------------------------------------ secrets
def load_env(path):
    env = {}
    with open(path) as fh:
        for line in fh:
            line = line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            k, v = line.split("=", 1)
            env[k.strip()] = v.strip().strip('"').strip("'")
    return env


class Redactor:
    def __init__(self, secrets):
        self.secrets = [s for s in secrets if s and len(s) >= 8]

    def __call__(self, text):
        if not isinstance(text, str):
            text = json.dumps(text)
        for s in self.secrets:
            text = text.replace(s, "[REDACTED]")
        return text


# ------------------------------------------------------------------- budget
BUDGET_LOCK_FILE = os.path.join(REPO, "runs", "budget.lock")


def load_budget():
    if os.path.exists(BUDGET_FILE):
        with open(BUDGET_FILE) as fh:
            return json.load(fh)
    return {}


def add_spend(provider, run_id, usd):
    os.makedirs(os.path.dirname(BUDGET_FILE), exist_ok=True)
    with budget_lock:
        fd = os.open(BUDGET_LOCK_FILE, os.O_CREAT | os.O_RDWR, 0o644)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX)
            b = load_budget()
            p = b.setdefault(provider, {"spent_usd": 0.0, "runs": {}})
            p["spent_usd"] = round(p["spent_usd"] + usd, 6)
            p["runs"][run_id] = round(p["runs"].get(run_id, 0.0) + usd, 6)
            tmp = f"{BUDGET_FILE}.tmp-{os.getpid()}-{threading.get_ident()}"
            with open(tmp, "w") as fh:
                json.dump(b, fh, indent=1)
                fh.flush()
                os.fsync(fh.fileno())
            os.replace(tmp, BUDGET_FILE)
            return p["spent_usd"]
        finally:
            try:
                fcntl.flock(fd, fcntl.LOCK_UN)
            finally:
                os.close(fd)


def spent(provider):
    with budget_lock:
        os.makedirs(os.path.dirname(BUDGET_FILE), exist_ok=True)
        fd = os.open(BUDGET_LOCK_FILE, os.O_CREAT | os.O_RDWR, 0o644)
        try:
            fcntl.flock(fd, fcntl.LOCK_SH)
            return load_budget().get(provider, {}).get("spent_usd", 0.0)
        finally:
            try:
                fcntl.flock(fd, fcntl.LOCK_UN)
            finally:
                os.close(fd)


# ---------------------------------------------------------------------- API
class ApiError(Exception):
    pass


def _ssl_context():
    """python.org builds of Python on macOS ship without a CA bundle unless
    'Install Certificates.command' was run; fall back to the system bundle."""
    import ssl
    ctx = ssl.create_default_context()
    if ctx.get_ca_certs():
        return ctx
    try:
        import certifi  # optional
        return ssl.create_default_context(cafile=certifi.where())
    except ImportError:
        pass
    for path in ("/etc/ssl/cert.pem", "/etc/ssl/certs/ca-certificates.crt",
                 "/opt/homebrew/etc/openssl@3/cert.pem", "/usr/local/etc/openssl@3/cert.pem"):
        if os.path.exists(path):
            return ssl.create_default_context(cafile=path)
    return ctx


SSL_CTX = _ssl_context()


def chat(base_url, key, payload, timeout=300, retries=6):
    url = base_url.rstrip("/") + "/chat/completions"
    data = json.dumps(payload).encode()
    delay = 5
    last = None
    for attempt in range(retries):
        req = urllib.request.Request(url, data=data, method="POST", headers={
            "Authorization": f"Bearer {key}", "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=timeout, context=SSL_CTX) as resp:
                return json.loads(resp.read().decode())
        except urllib.error.HTTPError as exc:
            body = exc.read().decode("utf-8", "replace")[:800]
            last = f"HTTP {exc.code}: {body}"
            if exc.code in (408, 409, 429, 500, 502, 503, 504):
                if exc.code == 429 and ("per day" in body.lower() or "free_tier_requests" in body.lower()):
                    raise ApiError(f"daily quota exhausted (not retried): {last}")
                with print_lock:
                    print(f"[api retry {attempt + 1}/{retries}] HTTP {exc.code}, sleeping {delay}s", flush=True)
                time.sleep(delay + random.uniform(0, 2))
                delay = min(delay * 2, 120)
                continue
            raise ApiError(last)
        except (urllib.error.URLError, TimeoutError, ConnectionError) as exc:
            last = repr(exc)
            if "CERTIFICATE_VERIFY_FAILED" in last:
                raise ApiError(f"TLS certificate problem (not retried): {last}")
            with print_lock:
                print(f"[api retry {attempt + 1}/{retries}] {last[:120]}, sleeping {delay}s", flush=True)
            time.sleep(delay)
            delay = min(delay * 2, 120)
    raise ApiError(f"giving up after {retries} attempts: {last}")


def cost_of(usage, prices):
    p_in = usage.get("prompt_tokens", 0) or 0
    p_out = usage.get("completion_tokens", 0) or 0
    cached = ((usage.get("prompt_tokens_details") or {}).get("cached_tokens") or 0)
    return ((p_in - cached) * prices["in"] + cached * prices["cached"] + p_out * prices["out"]) / 1e6


def truncate(text):
    if len(text) <= OUT_LIMIT:
        return text
    head, tail = text[:9000], text[-6000:]
    return f"{head}\n... [{len(text) - 15000} characters truncated] ...\n{tail}"


def elide_old(messages):
    """Shrink old tool outputs once the context gets large (keeps prefix stable
    afterwards, so provider-side prompt caching keeps working)."""
    cutoff = len(messages) - KEEP_RECENT_MESSAGES
    n = 0
    for i, m in enumerate(messages):
        if i >= cutoff:
            break
        if m.get("role") == "tool" and not m.get("_elided") and len(m["content"]) > 300:
            m["content"] = m["content"][:200] + "\n[older output elided to save context]"
            m["_elided"] = True
            n += 1
    return n


def task_fingerprint():
    import hashlib
    h = hashlib.sha256()
    for rel in ("instruction.md", "task.toml", "environment/app/INCIDENT.md",
                "environment/app/blobd/STORAGE.md", "environment/app/blobd/blobd.py",
                "environment/app/blobd/storage.py", "environment/app/blobd/gcollect.py",
                "environment/app/blobd/server.py", "tests/test_blobd.py"):
        p = os.path.join(TASK, rel)
        if os.path.exists(p):
            h.update(rel.encode() + b"\0" + open(p, "rb").read())
    return h.hexdigest()[:12]


# ----------------------------------------------------------------- one run
def attempt(provider, cfg, key, args, stage, idx, redact):
    rid = time.strftime("%Y%m%d-%H%M%S") + f"-{provider}-{idx:02d}-" + \
        "".join(random.choices(string.ascii_lowercase, k=4))
    outdir = os.path.join(RUNS, stage, rid)
    os.makedirs(outdir)
    d = Docker(args.platform, cmdlog=os.path.join(outdir, "docker_commands.jsonl"))
    agent_img, _ = d.tags()
    ctr = f"calib-{rid}"[:60]
    with open(os.path.join(TASK, "instruction.md")) as fh:
        instruction = fh.read()
    if instruction.startswith("<!--"):
        instruction = instruction.split("-->", 1)[1].lstrip()
    with open(os.path.join(os.path.dirname(__file__), "system_prompt.md")) as fh:
        system = fh.read().format(max_steps=args.max_steps, max_minutes=args.max_minutes)
    meta = {"run_id": rid, "stage": stage, "provider": provider, "model": cfg["model"],
            "base_url": cfg["base_url"], "platform": args.platform, "harness": "eval_runner.py v2",
            "task_hash": task_fingerprint(),
            "max_steps": args.max_steps, "max_minutes": args.max_minutes,
            "run_cap_usd": cfg["run_cap_usd"], "temperature": args.temperature,
            "reasoning_effort": args.reasoning_effort,
            "started": time.strftime("%Y-%m-%dT%H:%M:%S")}
    transcript = open(os.path.join(outdir, "transcript.jsonl"), "w")
    cmdsh = open(os.path.join(outdir, "commands.sh"), "w")
    cmdsh.write(f"# commands executed by {cfg['model']} in run {rid}\n")

    def tlog(rec):
        transcript.write(redact(json.dumps(rec)) + "\n")
        transcript.flush()

    messages = [{"role": "system", "content": system}, {"role": "user", "content": instruction}]
    tlog({"type": "prompt", "system": system, "user": instruction})
    status, end_reason, steps, usd = "ok", None, 0, 0.0
    tokens = {"prompt": 0, "completion": 0, "cached": 0}
    t0 = time.time()
    d.start(agent_img, ctr)
    try:
        with open(os.path.join(outdir, "isolation_scan.txt"), "w") as fh:
            fh.write(d.isolation_scan(ctr))
        no_tool_streak = 0
        warned = False
        while True:
            if steps >= args.max_steps:
                end_reason = "step_limit"
                break
            if time.time() - t0 > args.max_minutes * 60:
                end_reason = "time_limit"
                break
            if cfg["run_cap_usd"] and usd >= cfg["run_cap_usd"]:
                end_reason = "run_budget_limit"
                break
            if cfg["total_cap_usd"] and spent(provider) >= cfg["total_cap_usd"]:
                end_reason = "total_budget_limit"
                break
            payload = {"model": cfg["model"], "messages":
                       [{k: v for k, v in m.items() if not k.startswith("_")} for m in messages],
                       "tools": TOOLS, "tool_choice": "auto"}
            if args.temperature is not None:
                payload["temperature"] = args.temperature
            if args.reasoning_effort is not None:
                payload["reasoning_effort"] = args.reasoning_effort
            try:
                resp = chat(cfg["base_url"], key, payload)
            except ApiError as exc:
                status, end_reason = "invalid", f"api_error: {redact(str(exc))}"
                break
            usage = resp.get("usage") or {}
            c = cost_of(usage, cfg["usd_per_mtok"])
            usd += c
            if c:
                add_spend(provider, rid, c)
            tokens["prompt"] += usage.get("prompt_tokens", 0) or 0
            tokens["completion"] += usage.get("completion_tokens", 0) or 0
            tokens["cached"] += (usage.get("prompt_tokens_details") or {}).get("cached_tokens", 0) or 0
            choice = (resp.get("choices") or [{}])[0]
            msg = choice.get("message") or {}
            calls = msg.get("tool_calls") or []
            p_in = usage.get("prompt_tokens", 0) or 0
            p_ca = (usage.get("prompt_tokens_details") or {}).get("cached_tokens", 0) or 0
            p_out = usage.get("completion_tokens", 0) or 0
            with print_lock:
                print(f"[{rid}] step={steps} in={p_in}(ca={p_ca}) out={p_out} "
                      f"usd=${usd:.3f} elapsed={(time.time()-t0)/60:.1f}m calls={len(calls)}", flush=True)
            assistant = {"role": "assistant", "content": msg.get("content") or ""}
            if calls:
                assistant["tool_calls"] = calls
            for extra in ("reasoning_content",):
                if msg.get(extra):
                    assistant[extra] = msg[extra]
            messages.append(assistant)
            tlog({"type": "assistant", "step": steps, "content": msg.get("content"),
                  "tool_calls": calls, "usage": usage, "usd": round(c, 5),
                  "finish_reason": choice.get("finish_reason")})
            if not calls:
                no_tool_streak += 1
                if no_tool_streak >= 3:
                    end_reason = "no_tool_calls"
                    break
                messages.append({"role": "user", "content":
                                 "Continue working using the bash tool, or call finish if the task is complete."})
                continue
            no_tool_streak = 0
            finished = False
            for call in calls:
                fn = (call.get("function") or {})
                name = fn.get("name")
                try:
                    fargs = json.loads(fn.get("arguments") or "{}")
                except ValueError:
                    fargs = {}
                if name == "finish":
                    finished = True
                    result = "Session finished."
                    tlog({"type": "finish", "summary": fargs.get("summary")})
                elif name == "bash":
                    steps += 1
                    command = str(fargs.get("command", ""))
                    timeout = max(1, min(int(fargs.get("timeout_sec") or 120), 600))
                    ts = time.time()
                    rc, out = d.exec(ctr, command, timeout=timeout + 5, workdir="/app")
                    if rc == 124:
                        out += f"\n[command timed out after {timeout}s]"
                    result = truncate(f"exit_code={rc}\n{out}")
                    cmdsh.write(f"\n# --- step {steps} (exit {rc}, {time.time() - ts:.1f}s)\n{command}\n")
                    cmdsh.flush()
                    tlog({"type": "tool", "step": steps, "command": command, "exit_code": rc,
                          "seconds": round(time.time() - ts, 2), "output": result})
                else:
                    result = f"Unknown tool {name!r}. Available tools: bash, finish."
                messages.append({"role": "tool", "tool_call_id": call.get("id", ""),
                                 "content": redact(result)})
            if finished:
                end_reason = "finish"
                break
            if not warned and (steps >= args.max_steps - 15
                               or time.time() - t0 > args.max_minutes * 60 * 0.85
                               or (cfg["run_cap_usd"] and usd >= cfg["run_cap_usd"] * 0.85)):
                warned = True
                messages[-1]["content"] += ("\n\n[harness notice] You are close to your budget limit "
                                            f"({steps}/{args.max_steps} tool calls, "
                                            f"{(time.time() - t0) / 60:.0f}/{args.max_minutes} min). "
                                            "Make sure your work is saved and complete.")
                tlog({"type": "budget_warning", "step": steps, "usd": round(usd, 4)})
            if (usage.get("prompt_tokens") or 0) > CONTEXT_SOFT_LIMIT:
                n = elide_old(messages)
                if n:
                    tlog({"type": "context_elision", "messages_elided": n})
        art = os.path.join(outdir, "artifacts")
        d.collect_artifacts(ctr, art)
    finally:
        d.rm(ctr)
        transcript.close()
        cmdsh.close()
    agent_sec = time.time() - t0
    if status == "invalid":
        reward = {"reward": None}
    else:
        reward = d.grade(os.path.join(outdir, "artifacts"), os.path.join(outdir, "grade"),
                         f"grade-{rid}"[:60])
        if reward.get("reward") is None:
            status = "invalid"
            end_reason = (end_reason or "") + " | verifier_error"
    result = {**meta, "status": status, "end_reason": end_reason, "steps": steps,
              "agent_seconds": round(agent_sec, 1), "usd": round(usd, 4), "tokens": tokens,
              "reward": reward.get("reward"),
              "criteria": {k: v for k, v in reward.items() if k.startswith("c")}}
    with open(os.path.join(outdir, "result.json"), "w") as fh:
        json.dump(result, fh, indent=1)
    print(json.dumps({k: result[k] for k in ("run_id", "status", "end_reason", "steps",
                                             "usd", "reward")}), flush=True)
    return result


# ---------------------------------------------------------------- summary
def pass_at_k(n, c, k):
    from math import comb
    if n < k:
        return None
    if n - c < k:
        return 1.0
    return 1.0 - comb(n - c, k) / comb(n, k)


def summarize(stages=None):
    rows = []
    for stage in sorted(os.listdir(RUNS)) if os.path.isdir(RUNS) else []:
        if stages and stage not in stages:
            continue
        for rid in sorted(os.listdir(os.path.join(RUNS, stage))):
            p = os.path.join(RUNS, stage, rid, "result.json")
            if os.path.exists(p):
                with open(p) as fh:
                    rows.append(json.load(fh))
    by_model = {}
    for r in rows:
        by_model.setdefault((r["stage"], r["model"]), []).append(r)
    lines = ["| stage | model | valid n | passes c | pass@1 | pass@3 | invalid | spend (USD) |",
             "|---|---|---|---|---|---|---|---|"]
    for (stage, model), rs in sorted(by_model.items()):
        valid = [r for r in rs if r["status"] == "ok" and r["reward"] is not None]
        c = sum(1 for r in valid if r["reward"] == 1)
        n = len(valid)
        p1 = f"{c / n:.2f}" if n else "-"
        p3 = pass_at_k(n, c, 3)
        lines.append(f"| {stage} | {model} | {n} | {c} | {p1} | "
                     f"{'-' if p3 is None else f'{p3:.2f}'} | {len(rs) - n} | "
                     f"{sum(r.get('usd', 0) for r in rs):.2f} |")
    lines += ["", "| run | model | status | end | steps | reward | failed criteria |",
              "|---|---|---|---|---|---|---|"]
    for r in rows:
        failed = [k for k, v in (r.get("criteria") or {}).items()
                  if k != "criteria_passed" and v == 0]
        lines.append(f"| {r['run_id']} | {r['model']} | {r['status']} | {r['end_reason']} | "
                     f"{r['steps']} | {r['reward']} | {', '.join(failed)} |")
    text = "\n".join(lines)
    print(text)
    return text


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--provider", choices=sorted(PROVIDERS))
    ap.add_argument("--model-id", help="override the provider's default model id")
    ap.add_argument("--n", type=int, default=1)
    ap.add_argument("--parallel", type=int, default=1)
    ap.add_argument("--stage", default="smoke")
    ap.add_argument("--max-steps", type=int, default=150)
    ap.add_argument("--max-minutes", type=int, default=75)
    ap.add_argument("--temperature", type=float, default=None)
    ap.add_argument("--reasoning-effort", default=None,
                    help="optional reasoning_effort parameter (e.g. medium, high)")
    ap.add_argument("--platform", default="linux/arm64")
    ap.add_argument("--env-file", default=DEFAULT_ENV)
    ap.add_argument("--run-cap-usd", type=float)
    ap.add_argument("--summary", action="store_true")
    ap.add_argument("--check-api", action="store_true",
                    help="send one tiny tool-calling request and report support (costs < $0.001)")
    ap.add_argument("--no-build", action="store_true")
    args = ap.parse_args()
    if args.summary:
        summarize()
        return
    if not args.provider:
        ap.error("--provider is required")
    cfg = dict(PROVIDERS[args.provider])
    if args.model_id:
        cfg["model"] = args.model_id
        if args.model_id in MODEL_PRICES:
            cfg["usd_per_mtok"] = MODEL_PRICES[args.model_id]
        if "-contributor" in args.model_id.lower():
            sys.exit("Refusing to run a -contributor (training-mode) model per Liitos guidelines.")
    if args.run_cap_usd is not None:
        cfg["run_cap_usd"] = args.run_cap_usd
    env = load_env(args.env_file)
    key = env.get(cfg["key_var"])
    if not key:
        sys.exit(f"{cfg['key_var']} not found in {args.env_file}")
    redact = Redactor([key] + [v for k, v in env.items() if "KEY" in k])
    if args.check_api:
        payload = {"model": cfg["model"], "tools": TOOLS, "tool_choice": "auto",
                   "messages": [{"role": "user", "content":
                                 "Use the bash tool to run `echo hello`."}]}
        if args.reasoning_effort is not None:
            payload["reasoning_effort"] = args.reasoning_effort
        try:
            resp = chat(cfg["base_url"], key, payload, retries=2)
        except ApiError as exc:
            sys.exit(f"[check-api] {args.provider}/{cfg['model']}: {redact(str(exc))}")
        msg = (resp.get("choices") or [{}])[0].get("message") or {}
        usage = resp.get("usage") or {}
        c = cost_of(usage, cfg["usd_per_mtok"])
        if c:
            add_spend(args.provider, "check-api", c)
        print(json.dumps({"provider": args.provider, "model": resp.get("model", cfg["model"]),
                          "tool_calls": msg.get("tool_calls"), "content": msg.get("content"),
                          "usage": usage, "usd": round(c, 6)}, indent=1))
        return
    if cfg["total_cap_usd"]:
        projected = spent(args.provider) + cfg["run_cap_usd"] * args.n
        print(f"[budget] {args.provider}: spent ${spent(args.provider):.2f} of "
              f"${cfg['total_cap_usd']:.2f}; worst case after this batch ${projected:.2f}")
        if spent(args.provider) + cfg["run_cap_usd"] > cfg["total_cap_usd"]:
            sys.exit("[budget] refusing to start: total cap would be exceeded")
    if not args.no_build:
        Docker(args.platform).build()
    if sys.platform == "darwin" and shutil.which("caffeinate"):
        subprocess.Popen(["caffeinate", "-i", "-m", "-s", "-w", str(os.getpid())],
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    with cf.ThreadPoolExecutor(max_workers=args.parallel) as pool:
        futs = [pool.submit(attempt, args.provider, cfg, key, args, args.stage, i, redact)
                for i in range(args.n)]
        for f in cf.as_completed(futs):
            try:
                f.result()
            except Exception as exc:  # noqa: BLE001
                print(f"[run crashed] {exc!r}", flush=True)
    summarize([args.stage])


if __name__ == "__main__":
    main()
