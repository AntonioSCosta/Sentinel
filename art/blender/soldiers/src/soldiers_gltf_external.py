"""Rewrites the exported kit pieces so their textures are shared files instead of embedded JPEGs.

  python art/blender/soldiers/src/soldiers_gltf_external.py <kit_v2 dir> <textures dir>

Godot 4.7 imports an embedded JPEG inside a GLB without binding it to the material (the image
comes out null), while the same bytes load fine as a .jpg on disk. The pieces therefore reference
`textures/<name>.jpg` instead: every glTF loader resolves it, the atlas is stored once instead of
eleven times, and the GLB keeps only mesh data.
"""

import json
import os
import struct
import sys


def read_glb(path):
    b = open(path, "rb").read()
    assert b[:4] == b"glTF"
    jl = struct.unpack("<I", b[12:16])[0]
    j = json.loads(b[20:20 + jl])
    off = 20 + jl
    bl = struct.unpack("<I", b[off:off + 4])[0]
    return j, b, off + 8, bl


def write_glb(path, j, blob):
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    blob = blob + b"\0" * ((4 - len(blob) % 4) % 4)
    out = b"glTF" + struct.pack("<II", 2, 12 + 8 + len(js) + 8 + len(blob))
    out += struct.pack("<II", len(js), 0x4E4F534A) + js
    out += struct.pack("<II", len(blob), 0x004E4942) + blob
    open(path, "wb").write(out)


def main():
    kit, texdir = sys.argv[1], sys.argv[2]
    os.makedirs(texdir, exist_ok=True)
    written = {}
    for name in sorted(os.listdir(kit)):
        if not name.endswith(".glb"):
            continue
        path = os.path.join(kit, name)
        j, b, base, _ = read_glb(path)
        images = j.get("images", [])
        if not images:
            continue
        # the bytes of every image, written once as textures/<name>.jpg
        for im in images:
            bv = j["bufferViews"][im.pop("bufferView")]
            start = base + bv.get("byteOffset", 0)
            data = b[start:start + bv["byteLength"]]
            fname = im.get("name", "atlas") + ".jpg"
            if written.get(fname) != len(data):
                open(os.path.join(texdir, fname), "wb").write(data)
                written[fname] = len(data)
            im["uri"] = "textures/" + fname
            im.pop("mimeType", None)
        # rebuild the binary chunk with only what the mesh needs
        used = sorted({a["bufferView"] for a in j.get("accessors", []) if "bufferView" in a})
        blob = bytearray()
        remap = {}
        for old in used:
            bv = j["bufferViews"][old]
            start = base + bv.get("byteOffset", 0)
            chunk = b[start:start + bv["byteLength"]]
            pad = (4 - len(blob) % 4) % 4
            blob += b"\0" * pad
            remap[old] = len(blob)
            blob += chunk
        newviews = []
        for old in used:
            bv = dict(j["bufferViews"][old])
            bv["byteOffset"] = remap[old]
            newviews.append(bv)
        index = {old: i for i, old in enumerate(used)}
        for a in j["accessors"]:
            if "bufferView" in a:
                a["bufferView"] = index[a["bufferView"]]
        j["bufferViews"] = newviews
        j["buffers"] = [{"byteLength": len(blob)}]
        write_glb(path, j, bytes(blob))
        print("%-16s %6d bytes, textures -> %s" % (name, len(blob), ", ".join(im["uri"] for im in images)))
    print("textures in", texdir, ":", ", ".join(sorted(written)))


if __name__ == "__main__":
    main()
