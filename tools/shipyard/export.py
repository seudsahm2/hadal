"""Writes a hull as the three GLB models the game reads (render/painted_hull.dart).

Every primitive says in its extras which drawing group it belongs to, what its
gloss mirrors and whether it shines by itself. The document's extras carry the
light, the mirror pictures' places and the drawing order.
"""
import io
import math

import numpy as np
from PIL import Image, ImageFilter

from forge import Glb

LEVELS = {'show': 2048, 'race': 1024, 'far': 512}  # width of the paint sheet
# In a race a hull is a hand's breadth in murky water: rivets melt into the
# paint instead of flickering, and it gets a little more light.
CALM = {'show': 0, 'race': 1.1, 'far': .8}  # blur in pixels of the level's own sheet
GAIN = {'show': 1, 'race': 1.45, 'far': 1.45}
TURN = 1.25  # seconds per turn of the fans


def written(sheet, level):
    """The sheet in one level's size as a WebP picture."""
    width = LEVELS[level]
    im = sheet.resize((width, width * sheet.height // sheet.width), Image.LANCZOS) if width != sheet.width else sheet
    if CALM[level]:
        im = im.convert('RGBa').filter(ImageFilter.GaussianBlur(CALM[level])).convert('RGBA')
    out = io.BytesIO()
    im.save(out, 'WEBP', quality=90, alpha_quality=92, method=6, exact=True)
    return out.getvalue()


class Frame:
    """Ship units to model units. The game shows +X on the right hand side with
    the bow ahead, so the picture's near side is written to -X."""

    def __init__(self, shape):
        self.k = shape.UNIT
        self.middle = np.array([0, 0, (shape.NOSE + shape.TAIL) / 2])
        self.length = (shape.NOSE - shape.TAIL) * self.k

    def points(self, P):
        return (np.asarray(P, float) - self.middle) * self.k * [-1, 1, 1]

    def plane(self, q):
        n = np.array(q[:3], float) * [-1, 1, 1]
        d = (q[3] - np.array(q[:3], float) @ self.middle) * self.k
        return [round(float(v), 5) for v in (*n, d)]

    def order(self, tree):
        if isinstance(tree, list):
            return tree
        return {k: self.plane(v) if k in ('cut', 'when') else self.order(v) for k, v in tree.items()}


def leaves(tree):
    return set(tree) if isinstance(tree, list) else set().union(*(leaves(v) for k, v in tree.items() if k not in ('cut', 'when')))


def model(shape, light, sheet, level):
    """(document, binary writer, counts) of one level."""
    g, f = Glb(), Frame(shape)
    order = shape.ORDER()
    sided = {n[:-1] for n in leaves(order) if n[-1] in '+-'}
    hubs = {s: f.points([sx * shape.NX, 0, 0]) for s, sx in (('+', 1), ('-', -1))}
    patches = {}
    for s in shape.surfaces():
        P, N, T, F = s.grid(level)
        for sx in s.sides:
            side = '+' if sx > 0 else '-'
            p = f.points(P * [sx, 1, 1])
            node = 'hull' if s.node is None else s.node + side
            if s.node is not None:
                p = p - hubs[side] * [1, 1, 0]
            key = node, s.part + side if s.part in sided else s.part, s.env, s.glow, bool(s.soft), s.both
            patches.setdefault(key, []).append((p, N * [-sx, 1, 1], T / [2048, 1024], F[:, ::-1] if sx > 0 else F))
    names = {k[1] for k in patches}
    if names != leaves(order):
        raise SystemExit(f'drawing order and parts differ: {names ^ leaves(order)}')
    nodes = sorted({k[0] for k in patches}, key=lambda n: n != 'hull')
    meshes, verts, tris = {n: [] for n in nodes}, 0, 0
    for (node, part, env, glow, soft, both), items in patches.items():
        base = np.cumsum([0] + [len(i[0]) for i in items])
        P, N, T = [np.concatenate([i[k] for i in items]) for k in range(3)]
        F = np.concatenate([i[3] + b for i, b in zip(items, base)])
        meshes[node].append({
            'attributes': {'POSITION': g.acc(P, 'VEC3'), 'NORMAL': g.acc(N, 'VEC3'), 'TEXCOORD_0': g.acc(T, 'VEC2')},
            'indices': g.acc(F.reshape(-1), 'SCALAR', integer=True), 'material': 0,
            'extras': {'part': part, **({'mirror': env} if env else {}), **({'glow': True} if glow else {}), **({'soft': True} if soft else {}), **({'both': True} if both else {})}})
        verts, tris = verts + len(P), tris + len(F)
    doc_nodes = [{'name': 'Hull', 'mesh': 0}]
    spin = []
    for i, n in enumerate(nodes[1:], 1):
        side = n[-1]
        spin.append((len(doc_nodes), -1 if side == '+' else 1))
        doc_nodes.append({'name': 'Fan_' + ('Port' if side == '+' else 'Starboard'), 'mesh': i, 'translation': [round(float(v), 5) for v in hubs[side] * [1, 1, 0]]})
    for n, p in shape.SOCKETS.items():
        doc_nodes.append({'name': 'Socket_' + n, 'translation': [round(float(v), 4) for v in f.points(p)]})
    # Eight steps a turn: the game blends between them the short way round.
    t = g.acc(np.linspace(0, TURN, 9), 'SCALAR')
    a = np.linspace(0, math.pi, 9)
    turns = {s: g.acc(np.stack([0 * a, 0 * a, s * np.sin(a), np.cos(a)], 1), 'VEC4') for s in (1, -1)}
    picture = g.view(written(sheet, level))
    def rect(n):
        i = shape.ISLAND[n]
        return [i.x + 1, i.y + 1, i.w - 2, i.h - 2]
    doc = {
        'extras': {'length': round(f.length, 4), 'painted': {
            'sheet': [2048, 1024], 'light': [[round(float(v) * GAIN[level], 5) for v in k] for k in light],
            'coat': rect('coat'), 'metal': rect('metal'), 'white': shape.BLANK, 'order': f.order(order)}},
        'scene': 0, 'scenes': [{'nodes': list(range(len(doc_nodes)))}], 'nodes': doc_nodes,
        'meshes': [{'primitives': meshes[n]} for n in nodes],
        'materials': [{'name': 'Paint', 'pbrMetallicRoughness': {'baseColorTexture': {'index': 0}, 'metallicFactor': 0}}],
        'textures': [{'source': 0}], 'images': [{'bufferView': picture, 'mimeType': 'image/webp'}],
        'animations': [{'name': 'Swim_Cruise', 'samplers': [{'input': t, 'output': turns[s]} for _, s in spin],
                        'channels': [{'sampler': k, 'target': {'node': i, 'path': 'rotation'}} for k, (i, _) in enumerate(spin)]}],
    }
    return doc, g, (verts, tris)


def write(shape, light, sheet, folder, name):
    for level in LEVELS:
        doc, g, (v, t) = model(shape, light, sheet, level)
        path = folder / f'{name}.{level}.glb'
        g.save(path, doc)
        print(f'  {path.name}: {v} vertices, {t} triangles, {path.stat().st_size / 1024:.0f} KB')
