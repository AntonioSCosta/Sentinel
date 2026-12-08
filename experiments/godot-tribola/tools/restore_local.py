r"""Restore character_integration/local/ (private, gitignored assets) from the verified D:\SENTINEL library.

The library stores each file once by SHA-256 and records every original path in Manifests/pathmap-*.csv.
This copies every file recorded under --source-prefix to --dest, keeping its relative path, and checks the
SHA-256 of each copy. Existing files with the right hash are left alone; nothing is overwritten with other content,
except Godot's .import metadata, which Godot rewrites on import and is put back from the library. Paths keep the
case of the original (res:// paths are case-sensitive in an exported build); an existing copy whose name differs
only in case is renamed.
Afterwards it checks every file named by the battle manifests in character_integration/data/*-battle-manifest.json.

  python tools/restore_local.py --library D:/SENTINEL \
      --source-prefix "C:/.../sentinel-roman-light-v1/experiments/godot-tribola/character_integration/local" \
      --dest character_integration/local
"""
import argparse, csv, glob, hashlib, json, os, shutil, sys


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def norm(p):
    return os.path.abspath(p).replace("\\", "/")


def fix_case(root, rel):
    """Rename each existing component of root/rel whose on-disk name differs from rel only in case."""
    here = root
    for part in rel.split("/"):
        if not os.path.isdir(here):
            return
        actual = next((e for e in os.listdir(here) if e.lower() == part.lower()), None)
        if actual is not None and actual != part:
            tmp = os.path.join(here, part + ".casefix")
            os.rename(os.path.join(here, actual), tmp)
            os.rename(tmp, os.path.join(here, part))
        here = os.path.join(here, part)


def exists_exact(root, rel):
    """True when root/rel exists with exactly this case in every component."""
    here = root
    for part in rel.replace("\\", "/").split("/"):
        if not os.path.isdir(here) or part not in os.listdir(here):
            return False
        here = os.path.join(here, part)
    return True


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--library", required=True)
    ap.add_argument("--source-prefix", required=True, action="append")
    ap.add_argument("--dest", required=True)
    ap.add_argument("--manifests", default=os.path.join(os.path.dirname(__file__), "..", "character_integration", "data"))
    a = ap.parse_args()
    prefixes = [norm(p).rstrip("/") + "/" for p in a.source_prefix]
    fixed_case = 0
    wanted = {}  # relative path -> (sha, stored); later rows (newer runs) win
    for pm in sorted(glob.glob(os.path.join(a.library, "Manifests", "pathmap-*.csv"))):
        with open(pm, encoding="utf-8") as fh:
            for r in csv.DictReader(fh):
                if not r["sha256"]:
                    continue
                o = norm(r["original"])
                for p in prefixes:
                    if o.lower().startswith(p.lower()):
                        wanted[o[len(p):]] = (r["sha256"], r["stored"])
    copied = kept = bad = 0
    for rel, (digest, stored) in sorted(wanted.items()):
        dst = os.path.join(a.dest, rel)
        if os.path.isfile(dst):
            before = os.path.realpath(dst)
            fix_case(a.dest, rel)
            fixed_case += os.path.realpath(dst) != before
            if sha256(dst) == digest:
                kept += 1
                continue
            if rel.endswith(".import"):
                os.remove(dst)  # regenerated metadata: the library copy is restored below
            else:
                print(f"CONFLICT (left untouched): {rel} has other content than the library", file=sys.stderr)
                bad += 1
                continue
        src = os.path.join(a.library, stored)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copy2(src, dst + ".part")
        if sha256(dst + ".part") != digest:
            os.remove(dst + ".part")
            print(f"HASH MISMATCH: {rel}", file=sys.stderr)
            bad += 1
            continue
        os.replace(dst + ".part", dst)
        copied += 1
    missing = []
    for m in glob.glob(os.path.join(a.manifests, "*-battle-manifest.json")):
        man = json.load(open(m, encoding="utf-8"))
        stack = [man.get(k) for k in ("character", "equipment", "sockets", "shared_dependencies")]
        while stack:
            o = stack.pop()
            if isinstance(o, dict):
                f = o.get("file") or o.get("glb") or o.get("path")
                if isinstance(f, str) and o.get("sha256"):
                    p = os.path.join(a.dest, f)
                    if not exists_exact(a.dest, f) or sha256(p) != o["sha256"]:
                        missing.append(f"{os.path.basename(m)}: {f}")
                stack.extend(o.values())
            elif isinstance(o, list):
                stack.extend(o)
    print(json.dumps({"library_files": len(wanted), "copied": copied, "already_ok": kept, "case_fixed": fixed_case, "problems": bad,
                      "manifest_files_missing_or_wrong": missing}, ensure_ascii=False))
    sys.exit(1 if bad or missing or not wanted else 0)


if __name__ == "__main__":
    main()
