"""Build the seven Tribola military kit pieces as independent GLB files.

Run from the repository root:
    python3 tools/tribola-kit/build_kit.py

Coordinates are metres, Y up, +Z forward.  For weapons the origin is the
grip and +Z is the point; for shields the origin is the grip, the board lies
in XY and +Z is the outward face; the helmet origin is the head-bone centre.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import numpy as np
import trimesh

from kitlib import (
    MODEL_DIR, ROOT, TAU, blade_outline, build_materials, cylinder_between,
    curved_board, dome_z, ellipse_plate, elliptical_rim, export_piece, lathe, part,
    piece_stats, uv_cyl, uv_sphere, uv_xy,
)


def add(parts: dict, name: str, mesh: trimesh.Trimesh, mat: str, uv=None, scale_uv=1.0):
    parts[name] = part(name, mesh, mat, uv=uv, scale_uv=scale_uv)
    return mesh


def box(size, center=(0, 0, 0), rot=None):
    m = trimesh.creation.box(size)
    if rot is not None:
        m.apply_transform(rot)
    m.apply_translation(center)
    return m


def cyl_z(a: float, b: float, r: float, sections=12, r_b=None):
    return cylinder_between((0, 0, a), (0, 0, b), r, sections=sections, radius_b=r_b)


def uv_blade(v: np.ndarray) -> np.ndarray:
    return np.stack([(v[:, 2] * 5.0) % 1.0, (v[:, 1] * 14.0 + 0.5) % 1.0], axis=1)


def uv_shaft(v: np.ndarray) -> np.ndarray:
    return uv_cyl(v, zscale=2.5)


# ---------------------------------------------------------------------------
# Lusitanian falcata
# ---------------------------------------------------------------------------

def build_falcata() -> dict:
    parts = {}
    # forward-curved, single-edged blade.  The spine is the concave back;
    # the edge is the convex front, so the silhouette reads as a falcata.
    back, edge = [], []
    for i in range(23):
        t = i / 22
        z = 0.085 + 0.555 * t
        yb = 0.014 + 0.150 * (t ** 2.0)
        width = 0.066 * ((1.0 - t) ** 0.36) + 0.005 * math.sin(math.pi * t)
        back.append((z, yb))
        edge.append((z, yb + width))
    poly = back + list(reversed(edge))
    blade = blade_outline(poly, thickness=0.0085, bevel=0.0014)
    add(parts, "blade", blade, "steel_edge", uv=uv_blade(np.asarray(blade.vertices)))
    # bronze guard, flattened oval across the blade
    guard = trimesh.creation.cylinder(radius=0.055, height=0.014, sections=18)
    guard.apply_scale((1.0, 0.28, 1.0))
    guard.apply_translation((0, 0, 0.075))
    add(parts, "guard", guard, "bronze", uv=uv_cyl(np.asarray(guard.vertices), 2.0))
    # leather grip with four bronze/leather wraps
    grip = cyl_z(-0.072, 0.073, 0.0175, 12, r_b=0.0165)
    add(parts, "grip", grip, "leather", uv=uv_shaft(np.asarray(grip.vertices)))
    for i, z in enumerate((-0.055, -0.020, 0.015, 0.050)):
        ring = trimesh.creation.torus(major_radius=0.018, minor_radius=0.0026, major_sections=12, minor_sections=4)
        ring.apply_translation((0, 0, z))
        add(parts, f"wrap_{i}", ring, "bronze_dark", uv=uv_cyl(np.asarray(ring.vertices), 2.0))
    # horse-head pommel: a stylised curved plate with two ears
    pommel_poly = [
        (-0.105, 0.010), (-0.090, 0.040), (-0.060, 0.048), (-0.045, 0.030),
        (-0.048, 0.008), (-0.065, -0.005), (-0.095, -0.010),
    ]
    pommel = blade_outline(pommel_poly, thickness=0.024, bevel=0.002)
    add(parts, "pommel", pommel, "bronze", uv=uv_cyl(np.asarray(pommel.vertices), 2.0))
    for sx in (-1, 1):
        ear = trimesh.creation.cone(radius=0.010, height=0.035, sections=8)
        ear.apply_translation((sx * 0.012, 0, 0))
        ear.apply_transform(trimesh.transformations.rotation_matrix(-0.35, [0, 1, 0]))
        ear.apply_translation((0, 0.045, -0.075))
        add(parts, f"ear_{sx}", ear, "bronze", uv=uv_shaft(np.asarray(ear.vertices)))
    # two small guard rivets
    for sx in (-1, 1):
        rivet = trimesh.creation.icosphere(subdivisions=0, radius=0.0055)
        rivet.apply_translation((sx * 0.036, 0, 0.084))
        add(parts, f"rivet_{sx}", rivet, "bronze_dark", uv=uv_sphere(np.asarray(rivet.vertices)))
    return parts


# ---------------------------------------------------------------------------
# Gladius hispaniensis
# ---------------------------------------------------------------------------

def build_gladius() -> dict:
    parts = {}
    # slight waist, long triangular point
    profile = [
        (0.10, -0.027), (0.30, -0.024), (0.48, -0.025), (0.58, -0.027),
        (0.64, -0.020), (0.70, -0.010), (0.74, 0.0),
        (0.70, 0.010), (0.64, 0.020), (0.58, 0.027), (0.48, 0.025),
        (0.30, 0.024), (0.10, 0.027),
    ]
    blade = blade_outline(profile, thickness=0.0082, bevel=0.0013)
    add(parts, "blade", blade, "steel_edge", uv=uv_blade(np.asarray(blade.vertices)))
    # midrib on both sides
    for sx in (-1, 1):
        rib = trimesh.creation.cylinder(radius=0.006, height=0.47, sections=6)
        rib.apply_translation((sx * 0.0046, 0, 0.38))
        add(parts, f"midrib_{sx}", rib, "iron", uv=uv_shaft(np.asarray(rib.vertices)))
    # oval bronze guard
    guard = trimesh.creation.cylinder(radius=0.055, height=0.030, sections=20)
    guard.apply_scale((1.0, 0.38, 1.0))
    guard.apply_translation((0, 0, 0.095))
    add(parts, "guard", guard, "bronze", uv=uv_cyl(np.asarray(guard.vertices), 2.0))
    # bone/wood grip with three raised bands
    grip = cyl_z(-0.045, 0.080, 0.0165, 12, r_b=0.018)
    add(parts, "grip", grip, "dark_wood", uv=uv_shaft(np.asarray(grip.vertices)))
    for i, z in enumerate((-0.020, 0.018, 0.054)):
        band = trimesh.creation.torus(major_radius=0.018, minor_radius=0.0030, major_sections=12, minor_sections=4)
        band.apply_translation((0, 0, z))
        add(parts, f"band_{i}", band, "bronze_dark", uv=uv_cyl(np.asarray(band.vertices), 2.0))
    # flattened spherical pommel
    pommel = trimesh.creation.icosphere(subdivisions=1, radius=0.037)
    pommel.apply_scale((1.0, 0.72, 0.62))
    pommel.apply_translation((0, 0, -0.067))
    add(parts, "pommel", pommel, "bronze", uv=uv_sphere(np.asarray(pommel.vertices)))
    for sx in (-1, 1):
        rivet = trimesh.creation.icosphere(subdivisions=0, radius=0.006)
        rivet.apply_translation((sx * 0.042, 0, 0.104))
        add(parts, f"rivet_{sx}", rivet, "bronze_dark", uv=uv_sphere(np.asarray(rivet.vertices)))
    return parts


# ---------------------------------------------------------------------------
# Pilum
# ---------------------------------------------------------------------------

def build_pilum() -> dict:
    parts = {}
    shaft = cyl_z(-0.55, 0.64, 0.0140, 10, r_b=0.0125)
    add(parts, "shaft", shaft, "ash_wood", uv=uv_shaft(np.asarray(shaft.vertices)))
    # iron butt ferrule and socket collar
    butt = cyl_z(-0.56, -0.50, 0.0165, 10, r_b=0.015)
    add(parts, "butt", butt, "iron", uv=uv_shaft(np.asarray(butt.vertices)))
    collar = cyl_z(0.60, 0.68, 0.0185, 10, r_b=0.012)
    add(parts, "collar", collar, "iron", uv=uv_shaft(np.asarray(collar.vertices)))
    # narrow iron shank
    shank = cyl_z(0.66, 0.95, 0.0062, 8)
    add(parts, "shank", shank, "iron", uv=uv_shaft(np.asarray(shank.vertices)))
    # long four-sided pyramid, base at the shank and point at +Z
    z0, z1, w = 0.945, 1.115, 0.018
    hv = [(w, 0, z0), (0, w, z0), (-w, 0, z0), (0, -w, z0), (0, 0, z1)]
    hf = [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (0, 3, 2), (0, 2, 1)]
    head = trimesh.Trimesh(vertices=hv, faces=hf, process=True)
    add(parts, "head", head, "steel_edge", uv=uv_shaft(np.asarray(head.vertices)))
    # leather grip and two iron rivets
    grip = cyl_z(-0.055, 0.095, 0.0165, 10)
    add(parts, "grip", grip, "leather", uv=uv_shaft(np.asarray(grip.vertices)))
    for i, z in enumerate((0.62, 0.66)):
        rivet = trimesh.creation.icosphere(subdivisions=1, radius=0.007)
        rivet.apply_translation((0, 0.018, z))
        add(parts, f"rivet_{i}", rivet, "bronze_dark", uv=uv_sphere(np.asarray(rivet.vertices)))
    return parts


# ---------------------------------------------------------------------------
# Lusitanian spear
# ---------------------------------------------------------------------------

def build_spear() -> dict:
    parts = {}
    shaft = cyl_z(-0.82, 1.18, 0.0128, 10, r_b=0.0115)
    add(parts, "shaft", shaft, "ash_wood", uv=uv_shaft(np.asarray(shaft.vertices)))
    butt = cyl_z(-0.85, -0.80, 0.0155, 10, r_b=0.014)
    add(parts, "butt", butt, "iron", uv=uv_shaft(np.asarray(butt.vertices)))
    socket = cyl_z(1.15, 1.235, 0.0175, 10, r_b=0.011)
    add(parts, "socket", socket, "bronze_dark", uv=uv_shaft(np.asarray(socket.vertices)))
    # leaf-shaped head, with a central ridge
    pts = []
    for i in range(17):
        t = i / 16
        z = 1.225 + 0.225 * t
        w = 0.033 * math.sin(math.pi * (t ** 0.72)) * (1.0 - 0.25 * t)
        pts.append((z, -w))
    for i in range(16, -1, -1):
        t = i / 16
        z = 1.225 + 0.225 * t
        w = 0.033 * math.sin(math.pi * (t ** 0.72)) * (1.0 - 0.25 * t)
        pts.append((z, w))
    head = blade_outline(pts, thickness=0.006, bevel=0.0010)
    add(parts, "head", head, "steel_edge", uv=uv_blade(np.asarray(head.vertices)))
    # leather grip and a bronze collar
    grip = cyl_z(-0.07, 0.11, 0.0155, 10)
    add(parts, "grip", grip, "leather", uv=uv_shaft(np.asarray(grip.vertices)))
    for i, z in enumerate((1.155, -0.015)):
        ring = trimesh.creation.torus(major_radius=0.0165, minor_radius=0.0022, major_sections=12, minor_sections=4)
        ring.apply_translation((0, 0, z))
        add(parts, f"ring_{i}", ring, "bronze", uv=uv_cyl(np.asarray(ring.vertices), 2.0))
    return parts


# ---------------------------------------------------------------------------
# Caetra
# ---------------------------------------------------------------------------

def build_caetra(lod: int = 0) -> dict:
    parts = {}
    segments = 24 if lod == 0 else 16
    rings = 5 if lod == 0 else 3
    ai = 0.27
    # painted leather face and back
    board, uvs = ellipse_plate(ai, ai, segments=segments, rings=rings, dome=0.043, thickness=0.012)
    add(parts, "board", board, "shield_lusitanian", uv=uvs)
    # bronze rim: same ellipse and radius in both LODs -> no silhouette popping
    rim = elliptical_rim(ai, ai, -0.006, 0.0125, segments=segments, sections=6 if lod == 0 else 5)
    add(parts, "rim", rim, "bronze", uv=uv_cyl(np.asarray(rim.vertices), 2.0))
    # central bronze boss: a smooth dome, not a faceted sphere
    boss = dome_z(0.058, 0.038, base_z=0.040, segments=24 if lod == 0 else 16, rings=4 if lod == 0 else 3)
    add(parts, "boss", boss, "bronze", uv=uv_sphere(np.asarray(boss.vertices)))
    # eight bronze studs
    count = 8 if lod == 0 else 4
    for i in range(count):
        a = TAU * i / count
        stud = trimesh.creation.icosphere(subdivisions=0, radius=0.010)
        stud.apply_translation((math.cos(a) * 0.205, math.sin(a) * 0.205, 0.035))
        add(parts, f"stud_{i}", stud, "bronze_dark", uv=uv_sphere(np.asarray(stud.vertices)))
    # back grip bar and two leather straps
    grip = cylinder_between((-0.085, 0, -0.060), (0.085, 0, -0.060), 0.013, sections=10)
    add(parts, "grip", grip, "leather", uv=uv_shaft(np.asarray(grip.vertices)))
    for i, x in enumerate((-0.12, 0.12)):
        strap = box((0.035, 0.16, 0.008), center=(x, 0, -0.025))
        add(parts, f"strap_{i}", strap, "leather_light", uv=uv_xy(np.asarray(strap.vertices)))
    return parts


# ---------------------------------------------------------------------------
# Republican oval scutum
# ---------------------------------------------------------------------------

def build_scutum(lod: int = 0) -> dict:
    parts = {}
    segments = 24 if lod == 0 else 16
    rings = 6 if lod == 0 else 4
    a, b, bend = 0.34, 0.575, 0.12
    board, uvs = curved_board(a, b, bend, rings=rings, segments=segments, thickness=0.012, front_z=0.0)
    add(parts, "board", board, "shield_roman", uv=uvs)
    # rim follows the same ellipse and the same edge height in both LODs
    rim = elliptical_rim(a, b, -bend * 0.5, 0.013, segments=segments, sections=6 if lod == 0 else 5)
    add(parts, "rim", rim, "bronze", uv=uv_cyl(np.asarray(rim.vertices), 2.0))
    # vertical wooden spina, following the board curvature and touching it
    spina_parts = []
    n = 8 if lod == 0 else 4
    for i in range(n):
        y0 = -0.46 + 0.92 * i / n
        y1 = -0.46 + 0.92 * (i + 1) / n
        z0 = -bend * 0.5 * (y0 / b) ** 2 + 0.019
        z1 = -bend * 0.5 * (y1 / b) ** 2 + 0.019
        ang = math.atan2(z1 - z0, y1 - y0)
        seg = box((0.048, math.hypot(y1 - y0, z1 - z0) + 0.004, 0.018),
                  center=(0, (y0 + y1) / 2, (z0 + z1) / 2),
                  rot=trimesh.transformations.rotation_matrix(ang, [1, 0, 0]))
        spina_parts.append(seg)
    spina = trimesh.util.concatenate(spina_parts)
    add(parts, "spina", spina, "dark_wood", uv=uv_cyl(np.asarray(spina.vertices), 2.0))
    # bronze umbo: a smooth elongated dome with a narrow base
    umbo = dome_z(0.082, 0.058, base_z=0.022, segments=24 if lod == 0 else 16, rings=4 if lod == 0 else 3)
    umbo.apply_scale((1.0, 1.0, 1.0))
    add(parts, "umbo", umbo, "bronze", uv=uv_sphere(np.asarray(umbo.vertices)))
    # back horizontal grip and two leather straps
    grip = cylinder_between((-0.10, 0, -0.075), (0.10, 0, -0.075), 0.013, sections=10)
    add(parts, "grip", grip, "leather", uv=uv_shaft(np.asarray(grip.vertices)))
    for i, y in enumerate((-0.18, 0.18)):
        strap = box((0.24, 0.040, 0.008), center=(0, y, -0.035))
        add(parts, f"strap_{i}", strap, "leather_light", uv=uv_xy(np.asarray(strap.vertices)))
    # two bronze rivets on the spina
    for i, y in enumerate((-0.38, 0.38)):
        rivet = trimesh.creation.icosphere(subdivisions=0, radius=0.009)
        rivet.apply_translation((0, y, -bend * 0.5 * (y / b) ** 2 + 0.038))
        add(parts, f"rivet_{i}", rivet, "bronze_dark", uv=uv_sphere(np.asarray(rivet.vertices)))
    return parts


# ---------------------------------------------------------------------------
# Montefortino helmet
# ---------------------------------------------------------------------------

def build_montefortino(lod: int = 0) -> dict:
    parts = {}
    sections = 24 if lod == 0 else 16
    # bowl with a flared lower edge
    profile = [
        (0.146, 0.055), (0.150, 0.072), (0.146, 0.105), (0.130, 0.142),
        (0.101, 0.178), (0.058, 0.207), (0.0, 0.225),
    ]
    bowl = lathe(profile, sections=sections, cap_bottom=False, cap_top=True)
    add(parts, "bowl", bowl, "bronze", uv=uv_sphere(np.asarray(bowl.vertices)))
    # flared brim
    brim_profile = [(0.146, 0.050), (0.174, 0.056), (0.176, 0.070), (0.149, 0.076)]
    brim = lathe(brim_profile, sections=sections, cap_bottom=False, cap_top=False)
    # make the brim double-sided so the underside reads
    add(parts, "brim", brim, "bronze", uv=uv_sphere(np.asarray(brim.vertices)))
    # crest knob and finial
    knob = cyl_z(0.220, 0.245, 0.020, 12, r_b=0.014)
    add(parts, "knob", knob, "bronze_dark", uv=uv_cyl(np.asarray(knob.vertices), 2.0))
    finial = trimesh.creation.icosphere(subdivisions=1, radius=0.024)
    finial.apply_translation((0, 0.255, 0))
    add(parts, "finial", finial, "bronze", uv=uv_sphere(np.asarray(finial.vertices)))
    for piece in parts.values():
        piece.apply_scale(0.84)
    return parts


# ---------------------------------------------------------------------------
# manifest
# ---------------------------------------------------------------------------

SOCKETS = {
    "falcata": {
        "bone": "hand_r", "local_position": [0.0, 0.0, 0.0],
        "local_rotation_euler_deg": [0.0, 0.0, 0.0],
        "axis": "+Z", "grip": "origin", "note": "lâmina ao longo de +Z local",
    },
    "gladius": {
        "bone": "hand_r", "local_position": [0.0, 0.0, 0.0],
        "local_rotation_euler_deg": [0.0, 0.0, 0.0],
        "axis": "+Z", "grip": "origin", "note": "lâmina ao longo de +Z local",
    },
    "pilum": {
        "bone": "hand_r", "local_position": [0.0, 0.0, 0.0],
        "local_rotation_euler_deg": [0.0, 0.0, 0.0],
        "axis": "+Z", "grip": "origin", "note": " haste ao longo de +Z local",
    },
    "spear": {
        "bone": "hand_r", "local_position": [0.0, 0.0, 0.0],
        "local_rotation_euler_deg": [0.0, 0.0, 0.0],
        "axis": "+Z", "grip": "origin", "note": "haste ao longo de +Z local",
    },
    "caetra": {
        "bone": "hand_l", "local_position": [0.0, 0.0, 0.0],
        "local_rotation_euler_deg": [0.0, 0.0, 0.0],
        "calibration": {"pose": "Idle_Shield", "frame": 1, "world_offset_m": [-0.08, -0.16, 0.08],
                        "local_basis": "inverse(hand_l global basis at calibration)", "face": "+Z world"},
        "axis": "+Z", "grip": "centro do escudo",
        "note": "preso à mão esquerda; a posição local depende da pose (ver calibration); face +Z para a frente",
    },
    "scutum": {
        "bone": "hand_l", "local_position": [0.0, 0.0, 0.0],
        "local_rotation_euler_deg": [0.0, 0.0, 0.0],
        "calibration": {"pose": "Idle_Shield", "frame": 1, "world_offset_m": [-0.30, -0.16, 0.13],
                        "local_basis": "inverse(hand_l global basis at calibration)", "face": "+Z world"},
        "axis": "+Z", "grip": "centro do escudo",
        "note": "preso à mão esquerda; desviado para a esquerda para não tapar o elmo na demo; offset em espaço do modelo",
    },
    "montefortino": {
        "bone": "Head", "local_position": [0.0, 0.02, 0.0],
        "local_rotation_euler_deg": [0.0, 0.0, 0.0],
        "axis": "+Y", "grip": "centro da cabeça", "note": "base do elmo em +Y local; geometria já à escala 0,84",
    },
}


def main() -> None:
    build_materials()
    pieces = {
        "falcata": build_falcata(),
        "gladius": build_gladius(),
        "pilum": build_pilum(),
        "spear": build_spear(),
        "caetra": build_caetra(0),
        "scutum": build_scutum(0),
        "montefortino": build_montefortino(0),
    }
    lods = {
        "caetra_lod1": build_caetra(1),
        "scutum_lod1": build_scutum(1),
        "montefortino_lod1": build_montefortino(1),
    }
    manifest = {
        "name": "Tribola military kit",
        "version": 1,
        "units": "metres",
        "axes": "Y up, +Z forward; weapon origin = grip, shield origin = grip/centre, helmet origin = head-bone centre",
        "generated_by": "tools/tribola-kit/build_kit.py",
        "blender": None,
        "licence": "Original procedural geometry; Quaternius body/animation assets are CC0 (see assets/CREDITS.md).",
        "sockets": SOCKETS,
        "pieces": {},
        "lod_policy": {
            "small_weapons": "single LOD; no additional LODs without a measurable benefit",
            "large_shields_and_helmet": "LOD1 keeps the same outline, rim radius and attachment point; only segment counts change",
        },
    }
    for name, parts in pieces.items():
        info = export_piece(name, parts)
        info.update(piece_stats(parts))
        info["lod"] = 0
        info["socket"] = SOCKETS[name]
        manifest["pieces"][name] = info
    for name, parts in lods.items():
        base = name.rsplit("_", 1)[0]
        info = export_piece(name, parts)
        info.update(piece_stats(parts))
        info["lod"] = 1
        info["socket"] = SOCKETS[base]
        info["base_piece"] = base
        manifest["pieces"][name] = info
    manifest["totals"] = {
        "lusitanian_lod0_triangles": sum(manifest["pieces"][k]["triangles"] for k in ("falcata", "spear", "caetra")),
        "roman_lod0_triangles": sum(manifest["pieces"][k]["triangles"] for k in ("gladius", "pilum", "scutum", "montefortino")),
        "required_pieces": 7,
    }
    out = MODEL_DIR.parent / "kit_manifest.json"
    out.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(json.dumps(manifest, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
