r"""TRIBOLA PLAYGROUND V2 regression gate: imports the project, then runs every headless suite that exists in this
checkout and writes one JSON summary. A suite passes when Godot exits 0 (T2.2: when t22.json reports 0 failed,
because its exit code is always 0). Suites whose script is absent (not merged yet) are reported as "absent".

  python tools/run_regression.py --godot <Godot_console.exe> --out <dir> [--skip-import] [--only name,name]
"""
import argparse, json, os, re, subprocess, sys, time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SUITES = [
    # name, script (None = main scene), user args
    ("t22", None, ["--t22check={out}/t22"]),
    ("t22_legacy", None, ["--t22check={out}/t22_legacy", "--bodies=legacy"]),  # CP4: same match on Tribola bodies
    ("presenter", "res://character_integration/test_presenter.gd", ["--require-local", "--report={out}/presenter.json"]),
    ("roman_posture", "res://character_integration/test_roman_posture.gd", ["--report={out}/roman_posture.json"]),
    ("m42", "res://character_integration/test_m42.gd", ["--report={out}/m42.json"]),
    ("m42b", "res://character_integration/test_m42b.gd", ["--report={out}/m42b.json"]),
    ("m42c", "res://character_integration/test_m42c.gd", ["--report={out}/m42c.json"]),
    ("m42d", "res://character_integration/test_m42d.gd", ["--report={out}/m42d.json"]),
    ("m42e", "res://character_integration/test_m42e.gd", ["--report={out}/m42e.json"]),
    ("m42e1", "res://character_integration/test_m42e1.gd", ["--report={out}/m42e1.json"]),
    ("m42e2", "res://character_integration/test_m42e2.gd", ["--report={out}/m42e2.json"]),
    ("m42e3", "res://character_integration/test_m42e3.gd", ["--report={out}/m42e3.json"]),
    ("roman_light", "res://character_integration/test_roman_light.gd", ["--report={out}/roman_light.json"]),
    ("combat_core", "res://scripts/combat/test_combat_core.gd", ["--report={out}/combat_core.json"]),
    ("combat_cp51", "res://scripts/combat/test_combat_cp51.gd", ["--report={out}/combat_cp51.json"]),
    ("combat_lab", "res://scripts/combat_lab_test.gd", []),
    ("unit_bridge", "res://character_integration/test_unit_bridge.gd", ["--report={out}/unit_bridge.json"]),
]
# Run and reported, but not gating: later approved milestones changed what these early suites pin down. The
# M4.2E.2-HOTFIX2 handoff names its regression set as M4.2C, D, E, E.1 and E.2 (M4.2E.2-LANCEIRO.md), and M4.2C
# replaced the M4.2/M4.2B playback (M4.2C-LUSITANIAN.md §1.1). Both fail the same way on 985b4a8 alone.
SUPERSEDED = {"m42", "m42b"}
# Suites whose header asks for --fixed-fps 60 (they measure per-frame motion; a variable delta skews them).
FIXED_FPS = {"roman_light", "unit_bridge"}


def res_path(script):
    return os.path.join(ROOT, script.replace("res://", "").replace("/", os.sep))


def run(cmd, log, timeout):
    t = time.time()
    with open(log, "w", encoding="utf-8", errors="replace") as fh:
        try:
            rc = subprocess.run(cmd, cwd=ROOT, stdout=fh, stderr=subprocess.STDOUT, timeout=timeout).returncode
        except subprocess.TimeoutExpired:
            rc = "timeout"
    return rc, round(time.time() - t, 1)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--godot", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--skip-import", action="store_true")
    ap.add_argument("--only", default="")
    ap.add_argument("--timeout", type=int, default=2400)
    a = ap.parse_args()
    out = os.path.abspath(a.out)
    os.makedirs(out, exist_ok=True)
    only = set(filter(None, a.only.split(",")))
    result = {"root": ROOT, "suites": {}}
    if not a.skip_import:
        # A headless import can crash on exit before it finishes; a second pass completes it.
        for i in (1, 2):
            rc, s = run([a.godot, "--headless", "--path", ".", "--import"], os.path.join(out, f"import{i}.log"), a.timeout)
            result[f"import{i}"] = {"exit": rc, "seconds": s}
    for name, script, args in SUITES:
        if only and name not in only:
            continue
        if script and not os.path.isfile(res_path(script)):
            result["suites"][name] = {"status": "absent"}
            continue
        user = [x.format(out=out.replace("\\", "/")) for x in args]
        main_scene = script is None
        if main_scene:
            os.makedirs(os.path.join(out, name), exist_ok=True)
        cmd = [a.godot, "--headless", "--path", "."] + (["--fixed-fps", "60"] if main_scene or name in FIXED_FPS else []) + ([] if main_scene else ["--script", script]) + ["--"] + user
        log = os.path.join(out, f"{name}.log")
        rc, s = run(cmd, log, a.timeout)
        text = open(log, encoding="utf-8", errors="replace").read()
        fails = len(re.findall(r"^FAIL\b", text, re.M))
        passes = len(re.findall(r"^PASS\b", text, re.M))
        ok = rc == 0 and fails == 0
        if main_scene:
            m = re.search(r"t22check done: (\d+) checks, (\d+) failed", text)
            ok = bool(m) and m.group(2) == "0"
            passes, fails = (int(m.group(1)) - int(m.group(2)), int(m.group(2))) if m else (passes, fails)
        status = "pass" if ok else ("superseded-fail" if name in SUPERSEDED else "FAIL")
        result["suites"][name] = {"status": status, "exit": rc, "pass_lines": passes,
                                  "fail_lines": fails, "seconds": s}
        print(f"{name:14} {result['suites'][name]['status']:6} pass={passes} fail={fails} exit={rc} {s}s", flush=True)
    bad = [n for n, r in result["suites"].items() if r["status"] == "FAIL"]
    result["ok"] = not bad
    json.dump(result, open(os.path.join(out, "summary.json"), "w"), indent=1)
    print("GATE", "PASS" if not bad else "FAIL " + ",".join(bad))
    sys.exit(0 if not bad else 1)


if __name__ == "__main__":
    main()
