"""Just enough glTF to place the kit on the Quaternius body, in numpy.

The kit is mounted rigidly: a helmet rides the Head bone, the shield the left hand, and

so on. To keep the shield in front of the chest when the arm comes to guard, its shape is

authored in the guard pose and then brought back into the bind pose, exactly what

`rig.attachInPose` does at runtime. This module reads the rest transforms, the joint list

and the animation channels so that both poses can be evaluated offline.
"""

import json
import struct

import numpy as np

_COMP = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
_N = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Gltf:
    def __init__(self, path):
        d = open(path, "rb").read()
        magic, ver, total = struct.unpack("<III", d[:12])
        if magic != 0x46546C67:
            raise SystemExit("gltfmath: not a GLB: " + path)
        off = 12
        self.json = None
        self.bin = b""
        while off < total:
            ln, ty = struct.unpack("<II", d[off:off + 8])
            chunk = d[off + 8:off + 8 + ln]
            if ty == 0x4E4F534A:
                self.json = json.loads(chunk)
            elif ty == 0x004E4942:
                self.bin = chunk
            off += 8 + ln
        self.j = self.json
        self.nodes = self.j["nodes"]
        self.parent = {}
        for i, n in enumerate(self.nodes):
            for c in n.get("children", []):
                self.parent[c] = i

    def acc(self, i):
        """One accessor, honouring a buffer view's byte stride (attributes are interleaved)."""
        a = self.j["accessors"][i]
        bv = self.j["bufferViews"][a["bufferView"]]
        off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
        ct = _COMP[a["componentType"]]
        n = _N[a["type"]]
        count = a["count"]
        size = np.dtype(ct).itemsize
        stride = bv.get("byteStride") or size * n
        if stride == size * n:
            arr = np.frombuffer(self.bin, ct, count * n, off).reshape(count, n)
        else:
            view = self.bin[off:off + stride * count]
            if len(view) < stride * count:                       # the last element may run past the buffer
                view = view + b"\0" * (stride * count - len(view))
            dt = np.dtype({"names": ["v"], "formats": [(ct, (n,))], "offsets": [0], "itemsize": stride})
            arr = np.frombuffer(view, dt, count)["v"]
        return arr if n > 1 else arr[:, 0]

    def node_index(self, name):
        for i, n in enumerate(self.nodes):
            if n.get("name") == name:
                return i
        return -1

    def local(self, i):
        n = self.nodes[i]
        M = np.eye(4)
        M[:3, :3] = quat_to_mat(np.array(n.get("rotation", [0, 0, 0, 1]), np.float64))
        M[:3, 3] = np.array(n.get("translation", [0, 0, 0]), np.float64)
        s = n.get("scale")
        if s:
            M[:3, :3] = M[:3, :3] @ np.diag(np.array(s, np.float64))
        return M

    def world(self, i, override=None):
        """World matrix of node i, with `override` = {node: local matrix} replacing some locals."""
        chain = []
        k = i
        while k is not None:
            chain.append(k)
            k = self.parent.get(k)
        M = np.eye(4)
        for k in reversed(chain):
            M = M @ (override[k] if override and k in override else self.local(k))
        return M

    def clip(self, name):
        for i, a in enumerate(self.j.get("animations", [])):
            if a.get("name") == name:
                return i
        return -1

    def clip_duration(self, ci):
        a = self.j["animations"][ci]
        end = 0.0
        for s in a["samplers"]:
            times = self.acc(s["input"])
            end = max(end, float(times[-1]))
        return end

    def sample(self, ci, t):
        """Local matrices of every node the clip animates, at time t (seconds)."""
        a = self.j["animations"][ci]
        out = {}
        for ch in a["channels"]:
            s = a["samplers"][ch["sampler"]]
            path = ch["target"]["path"]
            node = ch["target"]["node"]
            times = np.atleast_1d(self.acc(s["input"])).astype(np.float64)
            vals = self.acc(s["output"])
            vals = vals if vals.ndim > 1 else vals[:, None]
            t = min(max(t, float(times[0])), float(times[-1]))
            k = int(np.searchsorted(times, t, side="right") - 1)
            k = min(k, len(times) - 2) if len(times) > 1 else 0
            if len(times) > 1:
                span = float(times[k + 1] - times[k]) or 1.0
                f = (t - float(times[k])) / span
            else:
                f = 0.0
            v0 = np.array(vals[k], np.float64)
            v1 = np.array(vals[min(k + 1, len(vals) - 1)], np.float64)
            if path == "rotation" and v0.shape == (4,):
                pass
            elif path == "rotation" and v0.shape == ():
                v0 = v0.reshape(4)
                v1 = v1.reshape(4)
            if path == "rotation":
                v = np.array(v0 * (1 - f) + v1 * f, np.float64)
                v = v / np.linalg.norm(v)
            else:
                v = v0 * (1 - f) + v1 * f
            M = out.get(node, np.eye(4))
            if path == "rotation":
                M[:3, :3] = quat_to_mat(v)
            elif path == "translation":
                M[:3, 3] = v
            elif path == "scale":
                M[:3, :3] = M[:3, :3] @ np.diag(v)
            out[node] = M
        return out


def quat_to_mat(q):
    x, y, z, w = q
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ], np.float64)


def rot_x(a):
    c, s = np.cos(a), np.sin(a)
    M = np.eye(4)
    M[1, 1], M[1, 2], M[2, 1], M[2, 2] = c, -s, s, c
    return M


def rot_y(a):
    c, s = np.cos(a), np.sin(a)
    M = np.eye(4)
    M[0, 0], M[0, 2], M[2, 0], M[2, 2] = c, s, -s, c
    return M


def rot_z(a):
    c, s = np.cos(a), np.sin(a)
    M = np.eye(4)
    M[0, 0], M[0, 1], M[1, 0], M[1, 1] = c, -s, s, c
    return M


def move(x, y, z):
    M = np.eye(4)
    M[:3, 3] = (x, y, z)
    return M
