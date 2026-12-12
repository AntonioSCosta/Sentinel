"""Copy the approved character assets that exist only on the personal PC (D:/SENTINEL) into the private
sentinel-assets checkout, verified against the SHA-256 the public manifests already record. Nothing is rebuilt,
converted or replaced: a file is copied only if its bytes hash to the manifest's value, and a file already in the
checkout is never overwritten.

Two steps:

  plan     read the battle and equipment manifests and write the list of expected files (path under
           character_integration/local/, SHA-256, bytes, status, which manifest lists it). Done in the cloud; the plan
           is committed as data/d-drive-migration-plan.json.
  migrate  on the PC: find each planned file under --source by name (and size when known), hash it, and copy the
           matches to <assets>/tribola_local/<path>. Dry run unless --apply. Writes
           <assets>/tribola_local/MIGRATION-MANIFEST.json and prints the git commands; it never commits or pushes.

  python migrate_d_drive.py plan --manifest data/roman-light-v1.1-battle-manifest.json ... --out data/d-drive-migration-plan.json
  python migrate_d_drive.py migrate --plan data/d-drive-migration-plan.json --source D:/SENTINEL --assets <sentinel-assets> [--apply]
         [--roster <handoff>/SHA256SUMS]   (adds the handoff's own hashes for files the manifests do not list)

Exit codes: 0 all planned files present or copied, 2 some missing (the rest still copied with --apply), 3 a conflict
(a file in the checkout differs from the verified source: nothing is overwritten, resolve by hand).
"""
import argparse
import hashlib
import json
import os
import shutil
import sys
from pathlib import Path, PurePosixPath

DEST = "tribola_local"
SKIP_DIRS = {".git", ".godot", ".import", "node_modules", "__pycache__", "$RECYCLE.BIN", "System Volume Information"}
PATH_KEYS = ("glb", "file", "path")


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def safe_relative(path):
    """A manifest path we may write under the checkout: relative, no '..', no drive."""
    p = PurePosixPath(str(path).replace("\\", "/"))
    if p.is_absolute() or ".." in p.parts or not p.parts or ":" in p.parts[0]:
        raise ValueError(f"unsafe path in manifest: {path}")
    return str(p)


def records(node, found):
    """Every dict with a sha256 and a file path, at any depth. Hash-only records (maps embedded in a GLB) are skipped:
    their bytes travel inside the GLB."""
    if isinstance(node, dict):
        key = next((k for k in PATH_KEYS if isinstance(node.get(k), str)), None)
        if key and isinstance(node.get("sha256"), str) and len(node["sha256"]) == 64:
            found.append({"path": node[key], "sha256": node["sha256"].lower(), "bytes": node.get("bytes")})
        for value in node.values():
            records(value, found)
    elif isinstance(node, list):
        for value in node:
            records(value, found)
    return found


def build_plan(manifests):
    files = {}
    for manifest in manifests:
        data = json.loads(Path(manifest).read_text(encoding="utf-8"))
        status = data.get("status", "")
        for rec in records(data, []):
            path = safe_relative(rec["path"])
            entry = files.setdefault(path, {"path": path, "sha256": rec["sha256"], "bytes": rec["bytes"],
                                            "status": status, "listed_by": []})
            if entry["sha256"] != rec["sha256"]:
                raise ValueError(f"{path}: two manifests disagree on its SHA-256")
            entry["bytes"] = entry["bytes"] or rec["bytes"]
            entry["listed_by"].append(Path(manifest).name)
    return {"schema_version": 1, "dest": DEST, "path_base": "character_integration/local/",
            "files": sorted(files.values(), key=lambda e: e["path"])}


def index_source(source):
    by_name = {}
    for root, dirs, names in os.walk(source):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for name in names:
            by_name.setdefault(name.lower(), []).append(Path(root) / name)
    return by_name


def find(entry, by_name, hashes):
    """The first file under the source with the entry's name (and size, when known) and its SHA-256."""
    for candidate in sorted(by_name.get(PurePosixPath(entry["path"]).name.lower(), [])):
        if entry.get("bytes") and candidate.stat().st_size != entry["bytes"]:
            continue
        if candidate not in hashes:
            hashes[candidate] = sha256(candidate)
        if hashes[candidate] == entry["sha256"]:
            return candidate
    return None


def read_roster(path):
    """A handoff's SHA256SUMS ('<sha>  <relative name>' per line), as plan entries keyed to their local/ target."""
    targets = {  # as stage_local.py installs them
        "humanoids/roman_heavy_v2_smooth_grip.glb": "humanoids/roman_heavy_v2_smooth_grip.glb",
        "attachment-profiles.json": "attachment-profiles.json",
        "animations/heavy_v2s_m22_anims.res": "humanoids/heavy_v2s_m22_anims.res",
    }
    out = []
    for line in Path(path).read_text(encoding="ascii").splitlines():
        if "  " not in line:
            continue
        sha, name = line.split("  ", 1)
        target = targets.get(name.strip())
        if target:
            out.append({"path": safe_relative(target), "sha256": sha.lower(), "bytes": None, "status": "handoff roster",
                        "listed_by": [str(Path(path).name)]})
    return out


def lfs_patterns(assets):
    attributes = Path(assets) / ".gitattributes"
    if not attributes.exists():
        return set()
    return {line.split()[0] for line in attributes.read_text(encoding="utf-8").splitlines()
            if "filter=lfs" in line and line.split()}


def migrate(plan, source, assets, apply, rosters):
    entries = list(plan["files"])
    planned = {e["path"] for e in entries}
    for roster in rosters:
        entries += [e for e in read_roster(roster) if e["path"] not in planned]
    by_name = index_source(source)
    hashes = {}
    report = {"copied": [], "present": [], "missing": [], "conflicts": []}
    dest_root = Path(assets) / plan.get("dest", DEST)
    for entry in entries:
        dest = dest_root / entry["path"]
        if dest.exists():
            if sha256(dest) == entry["sha256"]:
                report["present"].append(entry["path"])
            else:
                report["conflicts"].append(entry["path"])
            continue
        found = find(entry, by_name, hashes)
        if found is None:
            report["missing"].append(entry["path"])
            continue
        record = dict(entry, source=str(Path(found).relative_to(source)).replace("\\", "/"))
        if apply:
            dest.parent.mkdir(parents=True, exist_ok=True)
            tmp = dest.with_name(dest.name + ".part")
            shutil.copyfile(found, tmp)
            if sha256(tmp) != entry["sha256"]:  # the copy itself, checked before it takes the final name
                tmp.unlink()
                raise IOError(f"copy of {found} does not hash to the manifest")
            tmp.replace(dest)
        report["copied"].append(record)
    if apply and report["copied"]:
        written = dest_root / "MIGRATION-MANIFEST.json"
        previous = json.loads(written.read_text(encoding="utf-8")) if written.exists() else {"files": []}
        done = {f["path"]: f for f in previous["files"]}
        for rec in report["copied"]:
            done[rec["path"]] = rec
        dest_root.mkdir(parents=True, exist_ok=True)
        written.write_text(json.dumps({"schema_version": 1, "path_base": plan.get("path_base"),
                                       "files": sorted(done.values(), key=lambda f: f["path"])}, indent=2) + "\n",
                           encoding="utf-8")
    patterns = lfs_patterns(assets)
    untracked = sorted({"*" + Path(r["path"]).suffix for r in report["copied"]
                        if Path(r["path"]).suffix and "*" + Path(r["path"]).suffix not in patterns
                        and Path(r["path"]).suffix != ".json"})
    return report, untracked


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("plan")
    p.add_argument("--manifest", action="append", required=True)
    p.add_argument("--out", required=True)
    m = sub.add_parser("migrate")
    m.add_argument("--plan", required=True)
    m.add_argument("--source", required=True, type=Path)
    m.add_argument("--assets", required=True, type=Path)
    m.add_argument("--roster", action="append", default=[])
    m.add_argument("--apply", action="store_true")
    args = parser.parse_args(argv)
    if args.cmd == "plan":
        plan = build_plan(args.manifest)
        Path(args.out).write_text(json.dumps(plan, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"plan: {len(plan['files'])} files -> {args.out}")
        return 0
    if not (args.assets / ".git").exists():
        print(f"{args.assets} is not a git checkout of sentinel-assets", file=sys.stderr)
        return 1
    plan = json.loads(Path(args.plan).read_text(encoding="utf-8"))
    report, untracked = migrate(plan, args.source, args.assets, args.apply, args.roster)
    verb = "copied" if args.apply else "would copy"
    for rec in report["copied"]:
        print(f"{verb}: {rec['path']}  <-  {rec['source']}")
    for key in ("present", "missing", "conflicts"):
        for path in report[key]:
            print(f"{key}: {path}")
    print(f"\n{len(report['copied'])} {verb}, {len(report['present'])} already present, "
          f"{len(report['missing'])} missing, {len(report['conflicts'])} conflicts")
    if untracked:
        print(f"Git LFS does not track {', '.join(untracked)} yet: git lfs track " + " ".join(f'"{u}"' for u in untracked))
    if args.apply and report["copied"]:
        print(f"\nNext, in {args.assets}:\n  git add .gitattributes {plan.get('dest', DEST)}\n"
              f"  git commit -m \"Add approved Tribola character assets from the PC (private)\"\n  git push origin main")
    if not args.apply:
        print("\nDry run: nothing written. Run again with --apply to copy.")
    return 3 if report["conflicts"] else 2 if report["missing"] else 0


if __name__ == "__main__":
    sys.exit(main())
