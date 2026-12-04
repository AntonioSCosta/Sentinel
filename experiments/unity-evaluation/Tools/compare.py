"""Compare completed paired benchmark runs and print a Markdown timing table."""
import argparse
import csv
from pathlib import Path


COUNTS = [1, 10, 25, 50, 100, 200]
STATES = ["idle", "walk", "run", "combat"]
MATRIX = [(count, state) for count in COUNTS for state in STATES]


def read_run(folder):
    if not (folder / "complete.txt").is_file():
        raise ValueError(f"{folder} has no completion marker.")
    with (folder / "setup.txt").open(encoding="utf-8-sig") as stream:
        setup = dict(line.rstrip().split("=", 1) for line in stream if "=" in line)
    with (folder / "summary.csv").open(newline="", encoding="utf-8-sig") as stream:
        rows = list(csv.DictReader(stream))
    data = {(int(row["count"]), row["state"]): row for row in rows}
    if set(data) != set(MATRIX) or len(rows) != len(MATRIX):
        raise ValueError(f"{folder} does not contain exactly the 24 expected cases.")
    if setup.get("variant") != "paired" or setup.get("resolution") != "1600x900" or setup.get("vsync") != "0":
        raise ValueError(f"{folder} is not a paired 1600x900 run with VSync disabled.")
    if setup.get("development", "").lower() == "true" or setup.get("profile", "baseline") != "baseline":
        raise ValueError(f"{folder} is not a release baseline.")
    for (count, state), row in data.items():
        name = f"baseline-{count}-{state}.csv" if "unity" in setup else f"{count}-{state}.csv"
        with (folder / name).open(newline="", encoding="utf-8-sig") as stream:
            samples = [float(item["frame_ms"]) for item in csv.DictReader(stream)]
        if len(samples) != int(row["frames"]) or not 14_900 <= sum(samples) <= 17_000 or max(samples) > 2_000:
            raise ValueError(f"{folder / name} contains an interrupted or incomplete 15-second sample.")
    return setup, data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path)
    parser.add_argument("--unity", required=True, type=Path)
    args = parser.parse_args()
    godot_setup, godot = read_run(args.godot)
    unity_setup, unity = read_run(args.unity)
    gpu = godot_setup.get("gpu", "")
    if gpu != unity_setup.get("gpu") or "gtx 1060" not in gpu.lower():
        raise ValueError("Both runs must identify the same GTX 1060.")
    print("| Soldados | Estado | Godot FPS | Unity FPS | Godot p95 / p99 ms | Unity p95 / p99 ms |")
    print("| ---: | --- | ---: | ---: | ---: | ---: |")
    for count, state in MATRIX:
        g, u = godot[count, state], unity[count, state]
        print(f"| {count} | {state} | {float(g['fps']):.1f} | {float(u['fps']):.1f} | "
              f"{float(g['p95_ms']):.2f} / {float(g['p99_ms']):.2f} | "
              f"{float(u['p95_ms']):.2f} / {float(u['p99_ms']):.2f} |")


if __name__ == "__main__":
    main()
