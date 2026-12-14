"""Create the independent review project from an explicit list of public inputs."""

from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED
import sys

unit = Path(__file__).resolve().parents[1]
project = unit.parent
out = Path(sys.argv[1]).resolve()
files = [
    "scripts/troops.gd",
    "scripts/troops.gd.uid",
    "shaders/xray.gdshader",
    "shaders/xray.gdshader.uid",
    "assets/troops/troops.bin",
    "assets/troops/troops.json",
    "assets/chars/anim_ual1.glb",
    "assets/chars/anim_ual2.glb",
]
files.extend(
    f"assets/kit/models/{name}.glb"
    for name in ("gladius", "pilum", "scutum", "scutum_lod1", "montefortino", "montefortino_lod1")
)
files.extend(
    f"centurion_v1/{name}"
    for name in (
        "review.gd",
        "review.gd.uid",
        "review.tscn",
        "Review.cmd",
        "validate.gd",
        "validate.gd.uid",
        "art/.gdignore",
        "art/concept.png",
        "art/turnaround.jpg",
        "art/lineup.jpg",
        "art/bust.jpg",
        "README.md",
        "validation.json",
        "art/front.jpg",
        "art/side.jpg",
        "art/rear.jpg",
        "art/walk.jpg",
        "art/jog.jpg",
        "art/lod1.jpg",
        "art/lod2.jpg",
    )
)
for i in range(3):
    files.extend(f"centurion_v1/models/Centurion_LOD{i}.glb{suffix}" for suffix in ["", ".import"])
assert all((project / rel).is_file() and not (project / rel).is_symlink() for rel in files)
with ZipFile(out, "w", ZIP_DEFLATED, compresslevel=6) as z:
    z.write(unit / "source" / "review.project", "Centurion-V1/project.godot")
    for rel in files:
        z.write(project / rel, "Centurion-V1/" + rel)
    z.writestr("Centurion-V1/Abrir.cmd", '@echo off\r\ncall "%~dp0centurion_v1\\Review.cmd" %*\r\n')
    z.writestr(
        "Centurion-V1/LEIA-ME.txt",
        (
            "Sentinel | Centuriao romano | 147 a.C.\r\n\r\n"
            "Extraia a pasta completa. Arraste o executavel Godot 4.7.2 para Abrir.cmd.\r\n"
            "Tambem pode importar project.godot no editor e premir F5.\r\n"
            "Espaco muda a animacao. T roda o modelo. C mostra as unidades antigas de Tribola.\r\n"
            "Os ficheiros GLB estao em centurion_v1/models. Veja centurion_v1/README.md.\r\n"
        ),
    )
with ZipFile(out) as z:
    assert z.testzip() is None
print(out, out.stat().st_size, "bytes")
