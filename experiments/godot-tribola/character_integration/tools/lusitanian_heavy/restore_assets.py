"""Restore the Lusitanian Heavy assets (V1 to V1.5) from the private repository and verify them against the public
manifests.

Clones (or updates) AntonioSCosta/sentinel-assets with Git LFS into character_integration/local/sentinel-assets/
(git-ignored), then checks the size and SHA-256 of every file listed in data/lusitanian-heavy-v1-manifest.json,
data/lusitanian-heavy-v1.1-manifest.json, data/lusitanian-heavy-v1.2-manifest.json,
data/lusitanian-heavy-v1.3-manifest.json, data/lusitanian-heavy-v1.4-manifest.json and
data/lusitanian-heavy-v1.5-manifest.json.
Exit code 0 only if every file is present and matches. Needs read access to the private repository.
usage: python restore_assets.py [--url <git url>] [--dest <dir>]"""
import argparse
import hashlib
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
CI = os.path.normpath(os.path.join(HERE, "..", ".."))
MANIFESTS = [os.path.join(CI, "data", f"lusitanian-heavy-{v}-manifest.json") for v in ("v1", "v1.1", "v1.2", "v1.3", "v1.4", "v1.5")]
MANIFESTS.append(os.path.join(CI, "data", "draft-ox-v1-manifest.json"))   # the supply cart's ox (scripts/cart.gd)


def sha(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def git(*args, cwd=None):
    subprocess.run(["git", *args], cwd=cwd, check=True)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--url", default="https://github.com/AntonioSCosta/sentinel-assets.git")
    ap.add_argument("--dest", default=os.path.join(CI, "local", "sentinel-assets"))
    a = ap.parse_args()
    if os.path.isdir(os.path.join(a.dest, ".git")):
        git("pull", "--ff-only", cwd=a.dest)
    else:
        git("clone", a.url, a.dest)
    git("lfs", "pull", cwd=a.dest)
    files = [e for m in MANIFESTS for e in json.load(open(m, encoding="utf-8"))["files"]]
    bad = 0
    for e in files:
        p = os.path.join(a.dest, e["path"])
        if not os.path.isfile(p):
            print("MISSING", e["path"])
            bad += 1
        elif os.path.getsize(p) != e["bytes"] or sha(p) != e["sha256"]:
            print("MISMATCH", e["path"], "(an LFS pointer instead of the file means git-lfs did not fetch it)")
            bad += 1
    print(f"{len(files) - bad}/{len(files)} files verified in {a.dest}")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
