#!/usr/bin/env python3
"""Turn the pytest JUnit report into Harbor rewards (v2: 8 criteria, 18 tests)."""
import json
import sys
import xml.etree.ElementTree as ET

CRITERIA = {
    "c1": "c1_production_store_repaired",
    "c2": "c2_multiprocess_online_gc_and_indexes",
    "c3": "c3_nonblocking_throttled_gc",
    "c4": "c4_dag_validation_and_cycle_safety",
    "c5": "c5_crash_safe_serve_and_gc",
    "c6": "c6_upload_integrity_and_content_range",
    "c7": "c7_bounded_memory",
    "c8": "c8_sessions_durability_and_compat",
}
EXPECTED_TESTS = 18


def main(junit_path, outdir):
    results = {}
    try:
        root = ET.parse(junit_path).getroot()
        for case in root.iter("testcase"):
            name = case.get("name", "")
            failed = any(child.tag in ("failure", "error", "skipped") for child in case)
            msg = ""
            for child in case:
                if child.tag in ("failure", "error"):
                    msg = (child.get("message") or child.text or "")[:400]
            results[name] = (not failed, msg)
    except (OSError, ET.ParseError) as exc:
        print(f"cannot read junit report: {exc}", file=sys.stderr)

    reward = {"reward": 0}
    details = {}
    for prefix, label in CRITERIA.items():
        tests = {n: r for n, r in results.items() if n.startswith(f"test_{prefix}_")}
        ok = bool(tests) and all(passed for passed, _ in tests.values())
        reward[label] = 1 if ok else 0
        details[label] = {n: ("pass" if p else f"FAIL: {m}") for n, (p, m) in tests.items()}
    complete = len(results) == EXPECTED_TESTS
    if not complete:
        details["_warning"] = f"expected {EXPECTED_TESTS} tests, saw {len(results)}"
    reward["reward"] = 1 if complete and all(reward[l] for l in CRITERIA.values()) else 0
    details["_criteria_passed"] = sum(reward[l] for l in CRITERIA.values())

    with open(f"{outdir}/reward.json", "w") as fh:
        json.dump(reward, fh, indent=1)
        fh.write("\n")
    with open(f"{outdir}/reward.txt", "w") as fh:
        fh.write(f"{reward['reward']}\n")
    with open(f"{outdir}/criteria.json", "w") as fh:
        json.dump(details, fh, indent=1)
        fh.write("\n")
    print(json.dumps(reward))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
