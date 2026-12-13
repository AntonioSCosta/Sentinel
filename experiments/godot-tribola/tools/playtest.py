"""Private, read-only asset staging for the existing Godot project. No third-party Python packages."""
import argparse
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import sys
import tempfile

PROJECT = Path(__file__).resolve().parents[1]
CI = Path("character_integration")
DATA = PROJECT / CI / "data"
LOCAL = CI / "local"
REPOSITORY = "https://github.com/AntonioSCosta/sentinel-assets.git"
CACHE = Path(os.environ.get("LOCALAPPDATA") or Path.home() / ".cache") / "Sentinel" / "Tribola"
# Only runtime dependencies. The V1.5 body still uses the approved V1.3 helmet.
RUNTIME = {
    "lusitanian-heavy-v1.3": "lusitanian_heavy_v1_3/runtime/lusitanian_helmet_v1_3.glb",
    "lusitanian-heavy-v1.5": "lusitanian_heavy_v1_5/runtime/lusitanian_heavy_v1_5.glb",
    "draft-ox-v1": "draft_ox_v1/runtime/draft_ox_v1.glb",
}


def sha(path):
    digest = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def read_plan():
    """Return library path, local destination and trusted SHA-256 for each dependency."""
    def read(name):
        return json.loads((DATA / (name + ".json")).read_text(encoding="utf-8"))

    plan = read("d-drive-migration-plan")
    items = [(plan["dest"] + "/" + f["path"], f["path"], f["sha256"]) for f in plan["files"]]
    for name, path in RUNTIME.items():
        rows = [f for f in read(name + "-manifest")["files"] if f["path"] == path]
        if len(rows) != 1:
            raise ValueError(f"Manifesto incompleto em {name}")
        items.append((path, "sentinel-assets/" + path, rows[0]["sha256"]))
    seen = set()
    for src, dst, digest in items:
        for value in (src, dst):
            if (not value or "\\" in value or ":" in value or PurePosixPath(value).is_absolute()
                    or ".." in PurePosixPath(value).parts):
                raise ValueError(f"Caminho inválido no manifesto {value!r}")
        if dst.casefold() in seen or not re.fullmatch("[0-9a-f]{64}", digest):
            raise ValueError(f"Registo inválido no manifesto {dst}")
        seen.add(dst.casefold())
    return items


def verify(path, expected):
    if not path.is_file():
        raise ValueError(f"Falta {path.name}")
    if sha(path) != expected:
        with path.open("rb") as f:
            pointer = f.read(80).startswith(b"version https://git-lfs.github.com/spec/")
        reason = "Ponteiro Git LFS" if pointer else "SHA-256 diferente do aprovado"
        raise ValueError(f"{reason} em {path.name}")


def fetch_library(dest, items):
    """Use the player's Git credential manager. Never update their other clones."""
    if not shutil.which("git"):
        raise ValueError("Instala Git com Git LFS ou indica SENTINEL_ASSETS.")
    subprocess.run(["git", "lfs", "version"], check=True)
    env = dict(os.environ, GIT_LFS_SKIP_SMUDGE="1")
    subprocess.run(["git", "clone", "--depth=1", "--filter=blob:none", "--no-checkout",
                    REPOSITORY, str(dest)], check=True, env=env)
    git = ["git", "-C", str(dest)]
    subprocess.run(git + ["lfs", "install", "--local"], check=True)
    paths = [src for src, _, _ in items]
    tracked = subprocess.check_output(git + ["ls-tree", "-r", "--name-only", "HEAD"],
                                     text=True, encoding="utf-8").splitlines()
    attributes = [f for f in tracked if f == ".gitattributes" or f.endswith("/.gitattributes")]
    missing = [f for f in paths if f not in tracked]
    if missing:
        raise ValueError(f"Biblioteca incompatível com o manifesto. Falta {missing[0]}")
    subprocess.run(git + ["checkout", "HEAD", "--", *attributes, *paths], check=True, env=env)
    subprocess.run(git + ["lfs", "pull", "--include=" + ",".join(paths), "--exclude="], check=True)


def install_library(library, target, items):
    # Reject the complete set before copying even one mismatched file.
    for src, _, digest in items:
        verify(library / src, digest)
    for src, dst, digest in items:
        out = target / dst
        out.parent.mkdir(parents=True, exist_ok=True)
        if not out.exists():
            shutil.copyfile(library / src, out)
        verify(out, digest)


def prepare(public, library):
    """Separate immutable source copies per revision and mode. Never write into a source worktree."""
    digest = hashlib.sha256()
    files = []
    for root, dirs, names in os.walk(PROJECT):
        dirs[:] = sorted(d for d in dirs if d.lower() not in {".godot", ".git", "local", "builds", "__pycache__"})
        for name in sorted(names):
            p = Path(root) / name
            if p.suffix.lower() in {".exe", ".zip", ".log", ".tmp", ".pyc"}:
                continue
            rel = p.relative_to(PROJECT)
            files.append(rel)
            digest.update(rel.as_posix().encode())
            digest.update(sha(p).encode())
    target = CACHE / (("public-" if public else "slice-") + digest.hexdigest()[:16])
    items = [] if public else read_plan()
    CACHE.mkdir(parents=True, exist_ok=True)
    if not target.exists():
        with tempfile.TemporaryDirectory(dir=CACHE) as temporary:
            stage = Path(temporary) / "game"
            for rel in files:
                (stage / rel).parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(PROJECT / rel, stage / rel)
            if items:
                if not library:
                    print("A obter os modelos privados com a tua conta GitHub...", flush=True)
                    library = Path(temporary) / "library"
                    fetch_library(library, items)
                install_library(library, stage / LOCAL, items)
            stage.rename(target)
    for _, dst, expected in items:
        verify(target / LOCAL / dst, expected)
    if public:
        if (target / LOCAL).exists():
            raise ValueError("A cópia de diagnóstico contém ficheiros privados.")
        print("DIAGNÓSTICO · corpos e bovinos de referência. Os modelos privados ficam desativados.")
    else:
        print(f"{len(items)} ficheiros privados confirmados por SHA-256.")
    return target


def find_godot(explicit):
    candidates = [explicit] if explicit else [shutil.which("godot4"), shutil.which("godot")]
    if os.name == "nt" and not explicit:
        for folder in (PROJECT, Path("C:/Godot"), Path.home() / "Godot"):
            for pattern in ("Godot*4.7*console.exe", "Godot*4.7*.exe"):
                candidates.extend(sorted(folder.glob(pattern), reverse=True))
                candidates.extend(sorted(folder.glob("Godot*4.7*/" + pattern), reverse=True))
    for candidate in candidates:
        if not candidate or not Path(candidate).is_file():
            continue
        path = str(Path(candidate).resolve())
        result = subprocess.run([path, "--version"], capture_output=True, text=True, timeout=20)
        if result.returncode == 0 and re.match(r"^4\.7(?:\.|$)", result.stdout.strip()):
            return path
    raise ValueError("Indica o executável Godot 4.7.x em GODOT4 ou --godot. Preferir a versão console.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT4"))
    parser.add_argument("--assets", type=Path, default=os.environ.get("SENTINEL_ASSETS"))
    parser.add_argument("--public", action="store_true", help="Diagnóstico explícito com os modelos de referência")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--verify", action="store_true", help="Testar montagem, animações e navegação")
    group.add_argument("--measure", action="store_true", help="Medir no GPU local sem limitar os FPS")
    args = parser.parse_args()
    godot = find_godot(args.godot)
    library = args.assets
    if not args.public and not library:
        for folder in (PROJECT / LOCAL / "sentinel-assets", PROJECT.parent / "sentinel-assets",
                       PROJECT.parent.parent.parent / "sentinel-assets",
                       Path("C:/SENTINEL/sentinel-assets"), Path("D:/SENTINEL/sentinel-assets")):
            if (folder / "tribola_local").is_dir():
                library = folder
                break
    root = prepare(args.public, library)
    print(f"Cópia isolada em {root}", flush=True)
    cmd = [godot, "--path", str(root)]
    print("A importar no Godot. A primeira execução pode demorar alguns minutos.", flush=True)
    log = root.parent / (root.name + "-import.log")
    with log.open("w", encoding="utf-8") as f:
        subprocess.run(cmd + ["--headless", "--import"], stdout=f, stderr=f, check=True)
    errors = [line for line in log.read_text(encoding="utf-8", errors="replace").splitlines()
              if "SCRIPT ERROR:" in line or "ERROR:" in line]
    if errors:
        raise ValueError(f"Erro na importação. Consulta {log}\n{errors[0]}")
    user = ["--seed=3", "--combat-mode=core_cp5", "--lh"]
    user += ["--slice-public", "--bodies=legacy"] if args.public else ["--slice-strict", "--lh-strict"]
    if args.measure or args.verify:
        cmd += (["--headless", "--quit-after", "10"] if args.verify else
                ["--resolution", "1600x900", "--disable-vsync", "--quit-after", "5000"])
        cmd += ["--script", "res://tools/test_slice.gd"]
        report = root.parent / (root.name + ("-performance.json" if args.measure else "-check.json"))
        report.unlink(missing_ok=True)
        user += ["--report=" + report.as_posix()]
        if args.measure:
            user += ["--measure"]
        print(f"Relatório em {report}", flush=True)
    session_log = root.parent / (root.name + "-session.log")
    print(f"Registo da sessão em {session_log}", flush=True)
    subprocess.run(cmd + ["--log-file", str(session_log), "--", *user], check=True)
    if args.measure or args.verify:
        log_text = session_log.read_text(encoding="utf-8", errors="replace")
        if "SCRIPT ERROR:" in log_text or "SHADER ERROR:" in log_text:
            raise ValueError(f"O Godot registou um erro de execução. Consulta {session_log}")
        if not report.is_file() or json.loads(report.read_text(encoding="utf-8")).get("ok") is not True:
            raise ValueError("O Godot não concluiu os testes. Verifica a consola.")
        print(f"Teste concluído. Relatório em {report}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        print(f"Não foi possível iniciar Tribola. {error}", file=sys.stderr)
        sys.exit(1)
