"""Transfer the approved grip deformations onto the original Lusitanian Light GLB."""

import argparse
import json
import struct
from pathlib import Path

import numpy as np

GRIP_LINES = {
    'Left': ((0.76060, 1.26753, -0.03349), (0.0, 0.0, 1.0), 0.021),
    'Right': ((-0.76059, 1.26654, -0.02123), (-0.707107, 0.0, 0.707107), 0.019),
}


class HandMesh:
    def __init__(self, path):
        raw = path.read_bytes()
        _, version, size, json_size, chunk_type = struct.unpack_from('<4sIIII', raw)
        if raw[:4] != b'glTF' or version != 2 or size != len(raw) or chunk_type != 0x4E4F534A:
            raise ValueError(f'Expected an embedded glTF 2.0 binary: {path}')
        self.doc = json.loads(raw[20:20 + json_size])
        self.binary = bytearray(raw[28 + json_size:])
        self.mesh, = self.doc['meshes']
        self.primitive, = self.mesh['primitives']
        skin, = self.doc['skins']
        self.joints = [self.doc['nodes'][index]['name'] for index in skin['joints']]
        attributes = self.primitive['attributes']
        self.positions = self.read(attributes['POSITION'])
        weights = self.read(attributes['WEIGHTS_0'])
        indices = self.read(attributes['JOINTS_0'])
        self.dominant_joint = indices[np.arange(len(weights)), weights.argmax(axis=1)]
        del weights, indices

    def read(self, index):
        accessor = self.doc['accessors'][index]
        view = self.doc['bufferViews'][accessor['bufferView']]
        components = {'VEC3': 3, 'VEC4': 4}[accessor['type']]
        dtype = np.dtype({5121: 'u1', 5123: '<u2', 5126: '<f4'}[accessor['componentType']])
        offset = view.get('byteOffset', 0) + accessor.get('byteOffset', 0)
        stride = view.get('byteStride', components * dtype.itemsize)
        return np.ndarray((accessor['count'], components), dtype=dtype, buffer=self.binary,
                          offset=offset, strides=(stride, dtype.itemsize)).copy()

    def hand(self, side):
        joint = self.joints.index(f'mixamorig:{side}Hand')
        mask = self.dominant_joint == joint
        points = self.positions[mask]
        low = points.min(axis=0)
        span = points.max(axis=0) - low
        return mask, (points - low) / span, span

    def append_vectors(self, points):
        start = len(self.binary)
        data = np.asarray(points, dtype='<f4').tobytes()
        self.binary.extend(data)
        view = len(self.doc['bufferViews'])
        self.doc['bufferViews'].append({'buffer': 0, 'byteOffset': start, 'byteLength': len(data), 'target': 34962})
        accessor = len(self.doc['accessors'])
        self.doc['accessors'].append({'bufferView': view, 'componentType': 5126, 'count': len(points),
                                      'type': 'VEC3', 'min': points.min(axis=0).tolist(), 'max': points.max(axis=0).tolist()})
        return accessor

    def write(self, path):
        self.doc['buffers'][0]['byteLength'] = len(self.binary)
        encoded = json.dumps(self.doc, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
        encoded += b' ' * (-len(encoded) % 4)
        with path.open('wb') as stream:
            stream.write(struct.pack('<4sIIII', b'glTF', 2, 28 + len(encoded) + len(self.binary), len(encoded), 0x4E4F534A))
            stream.write(encoded)
            stream.write(struct.pack('<II', len(self.binary), 0x004E4942))
            stream.write(self.binary)


def grip(source, target, side):
    source_mask, source_points, source_span = source.hand(side)
    target_mask, target_points, target_span = target.hand(side)
    index = source.mesh['extras']['targetNames'].index(f'Grip_{side}')
    shape = source.primitive['targets'][index]

    # Interpolate the donor field in each hand's normalized rest-space box.
    # The span scaling follows the fingers' length and preserves wrist vertices.
    distance = np.sum(((target_points[:, None] - source_points[None, :]) * source_span) ** 2, axis=2)
    neighbors = np.argpartition(distance, 5, axis=1)[:, :5]
    weights = 1.0 / np.maximum(np.take_along_axis(distance, neighbors, axis=1), 1e-8)
    weights /= weights.sum(axis=1, keepdims=True)
    along = target_points[:, 0] if side == 'Left' else 1.0 - target_points[:, 0]
    fade = np.clip((along - 0.06) / 0.22, 0.0, 1.0)
    fade = (fade ** 2 * (3.0 - 2.0 * fade))[:, None]
    channels = {}
    for channel, scale in (('POSITION', target_span / source_span), ('NORMAL', 1.0)):
        field = source.read(shape[channel])[source_mask]
        delta = np.sum(field[neighbors] * weights[:, :, None], axis=1) * scale * fade
        if channel == 'POSITION':
            center, axis, radius = GRIP_LINES[side]
            axis = np.asarray(axis)
            offset = target.positions[target_mask] + delta - center
            radial = offset - (offset @ axis)[:, None] * axis
            distance = np.linalg.norm(radial, axis=1, keepdims=True)
            fingertip = np.clip((along - 0.50) / 0.42, 0.0, 1.0)[:, None]
            # Seat the longer Lusitanian fingers around the shared handle opening.
            gap = np.maximum(0.0, distance - radius)
            delta -= radial / np.maximum(distance, 1e-6) * np.minimum(gap * 0.65, 0.025) * fingertip
        points = np.zeros_like(target.positions)
        points[target_mask] = delta
        channels[channel] = target.append_vectors(points)
    return channels


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path, help='Original Lusitanian Light Smooth GLB')
    parser.add_argument('donor', type=Path, help='Approved Roman Grip GLB')
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    if args.output.resolve() in (args.source.resolve(), args.donor.resolve()):
        parser.error('Output must be a separate derived GLB')
    source = HandMesh(args.donor)
    target = HandMesh(args.source)
    if target.primitive.get('targets'):
        raise ValueError('The destination model already contains morph targets')
    sides = ('Left', 'Right')
    target.primitive['targets'] = [grip(source, target, side) for side in sides]
    target.mesh.setdefault('extras', {})['targetNames'] = [f'Grip_{side}' for side in sides]
    target.mesh['weights'] = [0.0] * len(sides)
    target.write(args.output)


if __name__ == '__main__':
    main()
