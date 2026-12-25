"""Shared workshop for the HADAL hulls: surfaces, paint islands and GLB output.

A ship is a list of surfaces. Every surface is a function of (u, v) in 0..1
that returns points, so the mesh can be cut as fine as a level needs while the
paint is always computed from the true shape.
"""
import json
import struct

import numpy as np


def unit(a):
    a = np.asarray(a, float)
    return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)


def smooth(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return a + (b - a) * t


class Island:
    """A rectangle of the paint atlas, in units of the show atlas pixels."""

    def __init__(self, name, x, y, w, h):
        self.name, self.x, self.y, self.w, self.h = name, x, y, w, h

    def uv(self, u, v):
        # Half a pixel inside the rectangle, so filtering never reads a neighbour.
        return self.x + 0.5 + u * (self.w - 1), self.y + 0.5 + v * (self.h - 1)

    def texels(self, k=1):
        w, h = self.w * k, self.h * k
        u = (np.arange(w) + 0.5 - 0.5 * k) / (k * (self.w - 1))
        v = (np.arange(h) + 0.5 - 0.5 * k) / (k * (self.h - 1))
        return np.meshgrid(np.clip(u, 0, 1), np.clip(v, 0, 1))


class Surface:
    """One paintable shape.

    fn(u, v) -> points. us / vs: grid lines per level, dict level -> array.
    part: drawing group. env: 'coat', 'metal' or None (no reflection layer).
    glow: unlit paint. node: animated node name. flip: turn the normals.
    crease_u / crease_v: grid lines where the shading breaks. soft: see-through
    light, drawn over whatever is at most this far in front of it. web: sunlight nets may play on it. coords(u, v) -> place on the island when it is not (u, v) itself.
    cut(u, v): True where the skin has a hole. turn: v runs along the width of the
    island, for shapes that are longer around than along. both: seen from both sides.
    sides: which mirrored copies there are.
    """

    def __init__(self, name, fn, island, us, vs, part='hull', env='coat', glow=False,
                 node=None, flip=False, mirror=False, crease_u=(), crease_v=(),
                 coords=None, cut=None, soft=False, web=True, turn=False, uvrect=(0, 0, 1, 1), both=False, sides=None):
        self.name, self.fn, self.island = name, fn, island
        self.us, self.vs = us, vs
        self.part, self.env, self.glow, self.node = part, env, glow, node
        self.flip, self.mirror = flip, mirror
        self.sides = sides or ((1, -1) if mirror else (1,))
        self.crease_u, self.crease_v = tuple(crease_u), tuple(crease_v)
        self.coords, self.cut, self.soft, self.web, self.turn, self.uvrect = coords, cut, soft, web, turn, uvrect
        self.both = both

    def piece(self, name, part, u0, u1):
        """The stretch u0..u1 of this surface as a shape of its own, same paint."""
        def cut_lines(k):
            k = np.asarray(k, float)
            return (np.r_[u0, k[(k > u0 + 1e-3) & (k < u1 - 1e-3)], u1] - u0) / (u1 - u0)
        r = self.uvrect
        r = (r[0], r[1] + (r[3] - r[1]) * u0, r[2], r[1] + (r[3] - r[1]) * u1) if self.turn else \
            (r[0] + (r[2] - r[0]) * u0, r[1], r[0] + (r[2] - r[0]) * u1, r[3])
        q = Surface(name, lambda u, v: self.fn(mix(u0, u1, np.asarray(u, float)), v), self.island, {k: cut_lines(a) for k, a in self.us.items()}, self.vs,
                    part, self.env, self.glow, self.node, self.flip, self.mirror, (), self.crease_v, None, None, self.soft, self.web, self.turn, r, self.both, self.sides)
        return q

    def normals(self, u, v, e=1e-3):
        """Outward by construction: d/du x d/dv, turned by flip."""
        u, v = np.broadcast_arrays(np.asarray(u, float), np.asarray(v, float))
        u0, u1 = np.clip(u - e, 0, 1), np.clip(u + e, 0, 1)
        v0, v1 = np.clip(v - e, 0, 1), np.clip(v + e, 0, 1)
        du = self.fn(u1, v) - self.fn(u0, v)
        dv = self.fn(u, v1) - self.fn(u, v0)
        # At a pole one of the two vanishes: look a little further inside.
        for d, w, axis in ((du, v, 0), (dv, u, 1)):
            bad = np.linalg.norm(d, axis=-1) < 1e-7
            if bad.any():
                w2 = np.where(w < 0.5, w + 8 * e, w - 8 * e)
                if axis == 0:
                    d2 = self.fn(u1, w2) - self.fn(u0, w2)
                else:
                    d2 = self.fn(w2, v1) - self.fn(w2, v0)
                d[bad] = d2[bad]
        n = unit(np.cross(du, dv))
        return -n if self.flip else n

    def grid(self, level):
        """Vertices, normals, uv and triangles for one level."""
        us, vs = np.asarray(self.us[level], float), np.asarray(self.vs[level], float)

        def runs(k, creases):
            cuts = sorted({0, len(k) - 1} | {int(np.argmin(abs(k - c))) for c in creases})
            return [(a, b) for a, b in zip(cuts, cuts[1:]) if b > a]

        P, N, T, F = [], [], [], []
        base = 0
        eps = 1.5e-3
        for a, b in runs(us, self.crease_u):
            for c, d in runs(vs, self.crease_v):
                uu, vv = us[a:b + 1], vs[c:d + 1]
                U, V = np.meshgrid(uu, vv, indexing='ij')
                # Normals are read just inside the patch, so creases stay sharp.
                Un = np.clip(U, uu[0] + eps, uu[-1] - eps) if uu[-1] - uu[0] > 4 * eps else np.full_like(U, uu.mean())
                Vn = np.clip(V, vv[0] + eps, vv[-1] - eps) if vv[-1] - vv[0] > 4 * eps else np.full_like(V, vv.mean())
                P.append(self.fn(U, V).reshape(-1, 3))
                N.append(self.normals(Un, Vn).reshape(-1, 3))
                r = self.uvrect
                iu, iv = self.coords(U, V) if self.coords else (V, U) if self.turn else (U, V)
                iu, iv = r[0] + iu * (r[2] - r[0]), r[1] + iv * (r[3] - r[1])
                x, y = self.island.uv(np.asarray(iu), np.asarray(iv))
                T.append(np.stack([x, y], -1).reshape(-1, 2))
                n0, n1 = len(uu), len(vv)
                i = np.arange((n0 - 1) * n1).reshape(n0 - 1, n1)[:, :-1].ravel() + base
                q = np.stack([i, i + n1, i + n1 + 1, i + 1], -1)
                if self.cut:
                    mu, mv = [(k[:-1, :-1] + k[1:, 1:]).ravel() / 2 for k in (U, V)]
                    q = q[~self.cut(mu, mv)]
                F.append(np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]))
                base += n0 * n1
        P, N, T, F = map(np.concatenate, (P, N, T, F))
        # Drop triangles without area (poles).
        ar = np.linalg.norm(np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]), axis=1)
        F = F[ar > 1e-9]
        # Wind every triangle so that its front is the painted side.
        turn = (np.cross(P[F[:, 1]] - P[F[:, 0]], P[F[:, 2]] - P[F[:, 0]]) * N[F].sum(1)).sum(1) < 0
        F[turn] = F[turn][:, [0, 2, 1]]
        used = np.unique(F)
        back = np.full(len(P), -1)
        back[used] = np.arange(len(used))
        return P[used], N[used], T[used], back[F]


class Glb:
    """A small GLB writer for what the game reads."""

    def __init__(self):
        self.bin = bytearray()
        self.views, self.accs = [], []

    def view(self, raw):
        while len(self.bin) % 4:
            self.bin.append(0)
        self.views.append({'buffer': 0, 'byteOffset': len(self.bin), 'byteLength': len(raw)})
        self.bin.extend(raw)
        return len(self.views) - 1

    def acc(self, a, kind, integer=False):
        a = np.asarray(a, dtype='<u2' if integer else '<f4')
        v = self.view(a.tobytes())
        d = {'bufferView': v, 'componentType': 5123 if integer else 5126,
             'count': len(a), 'type': kind}
        if kind == 'VEC3':
            d['min'], d['max'] = a.min(0).tolist(), a.max(0).tolist()
        self.accs.append(d)
        return len(self.accs) - 1

    def save(self, path, doc):
        doc = {'asset': {'version': '2.0', 'generator': 'HADAL shipyard'}, **doc,
               'bufferViews': self.views, 'accessors': self.accs,
               'buffers': [{'byteLength': len(self.bin)}]}
        j = json.dumps(doc, separators=(',', ':')).encode()
        j += b' ' * (-len(j) % 4)
        b = bytes(self.bin) + b'\0' * (-len(self.bin) % 4)
        with open(path, 'wb') as f:
            f.write(struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(j) + 8 + len(b)))
            f.write(struct.pack('<II', len(j), 0x4E4F534A) + j)
            f.write(struct.pack('<II', len(b), 0x004E4942) + b)
