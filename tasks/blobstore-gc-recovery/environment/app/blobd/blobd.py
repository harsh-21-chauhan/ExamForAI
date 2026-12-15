#!/usr/bin/env python3
"""blobd - a small content-addressed OCI-style blob registry.

Usage:
    python3 /app/blobd/blobd.py serve --root /var/lib/blobd --port 5050 \
        --config /etc/blobd/config.json
    python3 /app/blobd/blobd.py gc --root /var/lib/blobd \
        --config /etc/blobd/config.json
"""
import argparse
import json
import logging
import os
import signal
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import config as config_mod  # noqa: E402
from gcollect import GarbageCollector  # noqa: E402
from server import BlobdServer  # noqa: E402
from storage import Store  # noqa: E402


def make_logger(cfg):
    log = logging.getLogger("blobd")
    log.setLevel(logging.INFO)
    fmt = logging.Formatter("%(asctime)s %(levelname)s %(message)s")
    handler = logging.StreamHandler(sys.stderr)
    handler.setFormatter(fmt)
    log.addHandler(handler)
    if cfg.get("log_file"):
        try:
            fh = logging.FileHandler(cfg["log_file"])
            fh.setFormatter(fmt)
            log.addHandler(fh)
        except OSError as exc:
            log.warning("cannot open log file %s: %s", cfg["log_file"], exc)
    return log


def cmd_serve(args):
    cfg = config_mod.load(args.config)
    log = make_logger(cfg)
    store = Store(args.root, log)
    collector = GarbageCollector(store, cfg, log)
    collector.resume_pending()
    server = BlobdServer((args.host, args.port), store, collector, cfg, log)

    def _term(_signum, _frame):
        log.info("shutting down")
        raise KeyboardInterrupt

    signal.signal(signal.SIGTERM, _term)
    log.info("blobd listening on %s:%d (root=%s)", args.host, args.port, store.root)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


def cmd_gc(args):
    cfg = config_mod.load(args.config)
    log = make_logger(cfg)
    store = Store(args.root, log)
    collector = GarbageCollector(store, cfg, log)
    result = collector.run()
    print(json.dumps(result))
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(prog="blobd")
    sub = parser.add_subparsers(dest="cmd", required=True)

    serve = sub.add_parser("serve", help="run the registry daemon")
    serve.add_argument("--root", default="/var/lib/blobd")
    serve.add_argument("--port", type=int, default=5050)
    serve.add_argument("--host", default="127.0.0.1")
    serve.add_argument("--config", default="/etc/blobd/config.json")
    serve.set_defaults(func=cmd_serve)

    gc = sub.add_parser("gc", help="run one garbage collection pass against a store")
    gc.add_argument("--root", default="/var/lib/blobd")
    gc.add_argument("--config", default="/etc/blobd/config.json")
    gc.set_defaults(func=cmd_gc)

    args = parser.parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
