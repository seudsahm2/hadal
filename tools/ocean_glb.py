"""Minimal glTF/GLB reader for the ocean set-piece pipeline.

Loads every mesh primitive with node world transforms applied and bakes the
material colour (baseColorFactor x baseColorTexture x COLOR_0) into per-vertex
RGBA, so the result is a flat list of coloured triangle soups per node.
"""
import io
import json
import struct

import numpy as np
from PIL import Image

_COMP = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
_NCOMP = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}


def _quat_mat(q):
    x, y, z, w = q
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ])


def _local(node):
    m = np.eye(4)
    if 'matrix' in node:
        return np.array(node['matrix'], dtype=float).reshape(4, 4).T
    s = np.array(node.get('scale', [1, 1, 1]), dtype=float)
    r = _quat_mat(node.get('rotation', [0, 0, 0, 1]))
    m[:3, :3] = r * s[None, :]
    m[:3, 3] = node.get('translation', [0, 0, 0])
    return m


class Glb:
    def __init__(self, path):
        data = open(path, 'rb').read()
        jlen = struct.unpack('<I', data[12:16])[0]
        self.j = json.loads(data[20:20 + jlen])
        self.bin = data[20 + jlen + 8:]
        self._tex_cache = {}

    def accessor(self, i):
        a = self.j['accessors'][i]
        v = self.j['bufferViews'][a['bufferView']]
        n = _NCOMP[a['type']]
        dt = np.dtype(_COMP[a['componentType']])
        off = v.get('byteOffset', 0) + a.get('byteOffset', 0)
        stride = v.get('byteStride', 0)
        cnt = a['count']
        if stride and stride != n * dt.itemsize:
            raw = np.frombuffer(self.bin, dtype=np.uint8, count=stride * cnt, offset=off).reshape(cnt, stride)
            arr = raw[:, :n * dt.itemsize].copy().view(dt).reshape(cnt, n)
        else:
            arr = np.frombuffer(self.bin, dtype=dt, count=cnt * n, offset=off).reshape(cnt, n)
        arr = arr.astype(np.float64)
        if a.get('normalized'):
            arr /= float(np.iinfo(dt).max)
        return arr

    def texture(self, ti):
        if ti in self._tex_cache:
            return self._tex_cache[ti]
        src = self.j['textures'][ti]['source']
        img = self.j['images'][src]
        v = self.j['bufferViews'][img['bufferView']]
        off = v.get('byteOffset', 0)
        im = Image.open(io.BytesIO(self.bin[off:off + v['byteLength']])).convert('RGB')
        arr = np.asarray(im, dtype=np.float64) / 255.0
        self._tex_cache[ti] = arr
        return arr

    def world_mats(self):
        nodes = self.j['nodes']
        out = {}
        scene = self.j.get('scenes', [{}])[self.j.get('scene', 0)]
        roots = scene.get('nodes') or [i for i in range(len(nodes))]

        def visit(i, parent):
            m = parent @ _local(nodes[i])
            out[i] = m
            for c in nodes[i].get('children', []):
                visit(c, m)

        for r in roots:
            visit(r, np.eye(4))
        return out

    def parts(self):
        """Yields dicts: node, name, material, pos (N,3), nrm, col (N,4), tri (M,3)."""
        nodes = self.j['nodes']
        mats = self.j.get('materials', [])
        for ni, wm in self.world_mats().items():
            node = nodes[ni]
            if 'mesh' not in node:
                continue
            for p in self.j['meshes'][node['mesh']]['primitives']:
                at = p['attributes']
                pos = self.accessor(at['POSITION'])
                n = len(pos)
                nrm = self.accessor(at['NORMAL']) if 'NORMAL' in at else np.zeros((n, 3))
                uv = self.accessor(at['TEXCOORD_0']) if 'TEXCOORD_0' in at else None
                vc = self.accessor(at['COLOR_0']) if 'COLOR_0' in at else None
                tri = self.accessor(p['indices']).astype(np.int64).reshape(-1, 3) if 'indices' in p else np.arange(n).reshape(-1, 3)
                mat = mats[p['material']] if 'material' in p else {}
                pbr = mat.get('pbrMetallicRoughness', {})
                base = np.array(pbr.get('baseColorFactor', [1, 1, 1, 1]), dtype=float)
                col = np.tile(base, (n, 1))
                if 'baseColorTexture' in pbr and uv is not None:
                    tex = self.texture(pbr['baseColorTexture']['index'])
                    h, w, _ = tex.shape
                    u = np.mod(uv[:, 0], 1.0)
                    v = np.mod(uv[:, 1], 1.0)
                    px = np.clip((u * w).astype(int), 0, w - 1)
                    py = np.clip((v * h).astype(int), 0, h - 1)
                    col[:, :3] *= tex[py, px]
                if vc is not None:
                    col[:, :vc.shape[1]] *= vc[:, :min(4, vc.shape[1])]
                emis = np.array(mat.get('emissiveFactor', [0, 0, 0]), dtype=float)
                p4 = np.c_[pos, np.ones(n)] @ wm.T
                nm = nrm @ np.linalg.inv(wm[:3, :3]).T
                ln = np.linalg.norm(nm, axis=1, keepdims=True)
                nm = nm / np.maximum(ln, 1e-9)
                yield dict(node=ni, name=node.get('name', ''), material=mat.get('name', ''),
                           blend=mat.get('alphaMode') == 'BLEND', emissive=emis,
                           pos=p4[:, :3], nrm=nm, col=col, tri=tri)
