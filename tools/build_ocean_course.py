"""Builds the unified ocean race course from the designer's GLB set pieces.

    python tools/build_ocean_course.py

Inputs : art_source/ocean_glb/*.glb   (designer originals, NOT bundled)
Outputs: assets/ocean/course.bin.gz    (render meshes, ~0.5 MB)
         assets/ocean/detail.png       (shared grey detail texture)
         assets/ocean/sand.png         (road seabed texture)
         lib/features/descent/sim/course_data.g.dart  (collision voxels,
                                         lane bounds, racing lines, rings)

Every piece is converted into *track-local* space:
    u = lateral offset from the lane centre (world units, +u = right)
    v = distance along the course from the piece entry
    w = height above the piece floor
Domes, water surfaces, god-ray cones and fish are dropped (the game draws its
own), meshes are decimated, texture colour + underwater sunlight are baked into
the vertices, and the solid geometry is voxelised for collisions.
"""
import gzip
import io
import math
import os
import struct
import sys
import zlib
import base64

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra
import fast_simplification

sys.path.insert(0, os.path.dirname(__file__))
from ocean_glb import Glb  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, 'art_source', 'ocean_glb')
OUT_ASSET = os.path.join(ROOT, 'assets', 'ocean')
OUT_DART = os.path.join(ROOT, 'lib', 'features', 'descent', 'sim', 'course_data.g.dart')

CELL = 12.0          # collision voxel size (world units)
GRID_TOP = 480.0     # voxel grid height (flight ceiling is lower)
ROW = 20.0           # lane-bound sample step (matches TrenchTrack.rowStep)
SUN = np.array([0.25, 1.0, 0.35]); SUN /= np.linalg.norm(SUN)
DROP = ('Dome', 'WaterSurface', 'Water', 'GodRays', 'Motes', 'Fish', 'Beam', 'Canopy',
        'PowerUp', 'BoostRing', 'LightBeams', 'SpotlightBeams')


# ----------------------------------------------------------------- helpers

def load_parts(fn, drop=DROP):
    g = Glb(os.path.join(SRC, fn))
    out = []
    for p in g.parts():
        if p['blend'] or any(k in p['name'] for k in drop):
            continue
        out.append(p)
    return g, out


def merge(parts):
    P, C, T, E = [], [], [], []
    o = 0
    for p in parts:
        P.append(p['pos']); C.append(p['col'][:, :3])
        e = 1.0 if p['emissive'].sum() > 0.3 else 0.0
        if e:
            C[-1] = np.tile(np.clip(p['emissive'] * 1.0 + 0.1, 0, 1), (len(p['pos']), 1))
        E.append(np.full(len(p['pos']), e))
        T.append(p['tri'] + o); o += len(p['pos'])
    return np.vstack(P), np.vstack(C), np.vstack(T), np.concatenate(E)


def clean(P, T):
    keep = (T[:, 0] != T[:, 1]) & (T[:, 1] != T[:, 2]) & (T[:, 0] != T[:, 2])
    return T[keep]


def decimate(P, C, E, T, target):
    """Decimate to ~target triangles; carry colour/emissive by nearest source vertex."""
    T = clean(P, T)
    if len(T) <= target:
        return P, C, E, T
    ratio = 1.0 - target / len(T)
    P2, T2 = fast_simplification.simplify(P.astype(np.float32), T.astype(np.int32), target_reduction=ratio, agg=7)
    tree = cKDTree(P)
    _, idx = tree.query(P2, k=4)
    C2 = C[idx].mean(1)
    E2 = E[idx].max(1)
    return P2.astype(np.float64), C2, E2, T2.astype(np.int64)


def vertex_normals(P, T):
    n = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
    vn = np.zeros_like(P)
    for k in range(3):
        np.add.at(vn, T[:, k], n)
    l = np.linalg.norm(vn, axis=1, keepdims=True)
    return vn / np.maximum(l, 1e-9)


def bake_light(P, C, E, T, tint=(0.80, 0.97, 1.05), depth_dark=0.0, gain=1.0):
    """Underwater sunlight: hemispheric sky + sun + height AO, tinted."""
    N = vertex_normals(P, T)  # world/track-local (u, w-up, v) handled by caller order
    up = N[:, 1]
    sun = np.clip(N @ SUN, 0, 1)
    sky = 0.42 + 0.22 * up
    h = P[:, 1]
    ao = np.clip(0.55 + h / 260.0, 0.55, 1.0)
    lit = C * (sky[:, None] * 0.9 + sun[:, None] * 0.75) * ao[:, None]
    lit *= np.array(tint)[None, :]
    lit *= (1.0 - depth_dark) * gain
    out = np.where(E[:, None] > 0.5, C, lit)
    return np.clip(out, 0, 1), N


# ------------------------------------------------------------ voxelisation

class Grid:
    def __init__(self, u0, u1, length):
        self.u0 = math.floor(u0 / CELL) * CELL
        self.nu = int(math.ceil((u1 - self.u0) / CELL)) + 1
        self.nv = int(math.ceil(length / CELL)) + 1
        self.nw = int(GRID_TOP / CELL)
        self.surf = np.zeros((self.nu, self.nv, self.nw), dtype=bool)

    def splat(self, P, T):
        """Marks every cell touched by a triangle surface (dense barycentric sampling)."""
        a, b, c = P[T[:, 0]], P[T[:, 1]], P[T[:, 2]]
        area = 0.5 * np.linalg.norm(np.cross(b - a, c - a), axis=1)
        edge = np.maximum.reduce([np.linalg.norm(b - a, axis=1), np.linalg.norm(c - b, axis=1), np.linalg.norm(a - c, axis=1)])
        n = np.clip(np.ceil(np.maximum(area / (CELL * 0.35) ** 2, edge / (CELL * 0.4))), 3, 4000).astype(int)
        idx = np.repeat(np.arange(len(T)), n)
        r1 = np.random.default_rng(7).random(len(idx))
        r2 = np.random.default_rng(9).random(len(idx))
        s = np.sqrt(r1)
        pts = a[idx] * (1 - s)[:, None] + b[idx] * (s * (1 - r2))[:, None] + c[idx] * (s * r2)[:, None]
        pts = np.vstack([pts, a, b, c])
        iu = np.floor((pts[:, 0] - self.u0) / CELL).astype(int)
        iv = np.floor(pts[:, 2] / CELL).astype(int)
        iw = np.floor(pts[:, 1] / CELL).astype(int)
        ok = (iu >= 0) & (iu < self.nu) & (iv >= 0) & (iv < self.nv) & (iw >= 0) & (iw < self.nw)
        self.surf[iu[ok], iv[ok], iw[ok]] = True

    def solve(self, umax=1e9, lid=360.0):
        wall = ndimage.binary_dilation(self.surf, iterations=1)
        wall[:, :, 0] = True
        wall[:, :, int(lid / CELL):] = True
        us = self.u0 + (np.arange(self.nu) + 0.5) * CELL
        wall[np.abs(us) > umax, :, :] = True
        lab, n = ndimage.label(~wall)
        band = (np.abs(us) < 220)
        wb = slice(int(24 / CELL), int(300 / CELL))
        seeds = set(np.unique(lab[band, 0, wb])) | set(np.unique(lab[band, -1, wb]))
        seeds.discard(0)
        free = np.isin(lab, list(seeds))
        self.solid = ~free
        self.clear = ndimage.distance_transform_edt(free) * CELL

    def racing_line(self, entry_u=0.0, entry_w=70.0, exit_u=0.0, exit_w=70.0):
        nu, nv, nw = self.solid.shape
        free = ~self.solid
        # Only plan within the flight band.
        free[:, :, int(330 / CELL):] = False
        free[:, :, :1] = False
        ids = -np.ones(free.shape, dtype=np.int64)
        ids[free] = np.arange(free.sum())
        cost = 1.0 + 60.0 / np.maximum(self.clear[free], 1.0) + 0.002 * (np.indices(free.shape)[2][free] * CELL - 80) ** 2 / 100
        rows, cols, wts = [], [], []
        for d in [(1, 0, 0), (0, 1, 0), (0, 0, 1)]:
            a = ids[:nu - d[0], :nv - d[1], :nw - d[2]]
            b = ids[d[0]:, d[1]:, d[2]:]
            m = (a >= 0) & (b >= 0)
            aa, bb = a[m], b[m]
            w = 0.5 * (cost[aa] + cost[bb])
            rows += [aa, bb]; cols += [bb, aa]; wts += [w, w]
        G = coo_matrix((np.concatenate(wts), (np.concatenate(rows), np.concatenate(cols))), shape=(free.sum(),) * 2).tocsr()

        def nearest_free(v, u, w):
            best, bd = None, 1e18
            for iu in range(nu):
                for iw in range(1, int(330 / CELL)):
                    if ids[iu, v, iw] >= 0:
                        d = (self.u0 + iu * CELL - u) ** 2 + (iw * CELL - w) ** 2
                        if d < bd:
                            bd, best = d, ids[iu, v, iw]
            return best
        src = nearest_free(1, entry_u, entry_w)
        dst = nearest_free(nv - 2, exit_u, exit_w)
        dist, pred = dijkstra(G, indices=src, return_predecessors=True)
        coords = np.argwhere(free)
        path = []
        k = dst
        while k >= 0 and k != src:
            path.append(coords[k]); k = pred[k]
        path.append(coords[src])
        path = np.array(path[::-1], dtype=float)
        return path


def rows_from_grid(g, path, length, band=0):
    """Per-ROW lane data: racing line (u, w), free lateral span, floor, ceiling.

    band > 0 (v3 structures): the lateral walls are the corridor's outer
    envelope over +-band world units of height around the line - pillars and
    arches inside stay voxel collisions instead of pinching the hard lane
    walls where an open route goes over or under them.
    """
    n = int(math.ceil(length / ROW)) + 1
    g.lane_solid = g.solid | ndimage.binary_closing(g.solid, iterations=3)
    pv = path[:, 1] * CELL + CELL / 2
    pu = g.u0 + path[:, 0] * CELL + CELL / 2
    pw = path[:, 2] * CELL + CELL / 2
    out = np.zeros((n, 6))
    for i in range(n):
        v = i * ROW
        k = np.argsort(np.abs(pv - v))[:6]
        out[i, 0] = pu[k].mean(); out[i, 1] = pw[k].mean()
    # Smooth the line.
    for c in (0, 1):
        out[:, c] = ndimage.uniform_filter1d(out[:, c], 9, mode='nearest')
    for i in range(n):
        iv = min(g.nv - 1, int((i * ROW) / CELL))
        iu = int(np.clip((out[i, 0] - g.u0) / CELL, 0, g.nu - 1))
        iw = int(np.clip(out[i, 1] / CELL, 1, g.nw - 1))
        if band > 0:
            b0 = max(1, iw - int(band / CELL))
            b1 = min(g.nw - 1, iw + int(band / CELL) + 1)
            col = (~g.lane_solid[:, iv, b0:b1]).any(axis=1)
        else:
            col = ~g.lane_solid[:, iv, iw]
        if not col[iu]:
            cand = np.where(col)[0]
            iu = cand[np.argmin(np.abs(cand - iu))] if len(cand) else iu
        l = iu
        while l > 0 and col[l - 1]:
            l -= 1
        r = iu
        while r < g.nu - 1 and col[r + 1]:
            r += 1
        out[i, 2] = g.u0 + l * CELL
        out[i, 3] = g.u0 + (r + 1) * CELL
        cw = ~g.solid[iu, iv, :]
        b = iw
        while b > 0 and cw[b - 1]:
            b -= 1
        t = iw
        while t < g.nw - 1 and cw[t + 1]:
            t += 1
        out[i, 4] = b * CELL
        out[i, 5] = (t + 1) * CELL
    return out


# ------------------------------------------------------------- the pieces

def to_local(P, origin, forward, right, scale, floor):
    """Model coords → (u, w, v) arrays in columns [u, w, v] (y-up kept in column 1)."""
    d = P - origin
    u = d @ right * scale
    v = d @ forward * scale
    w = (P[:, 1] - floor) * scale
    return np.c_[u, w, v]


def piece_canyon_arch():
    # The game draws its own start/finish gate: drop the GLB gate frame.
    g, parts = load_parts('ocean_batch_1_of_6_canyon_arch.glb', drop=DROP + ('LaunchGate', 'AmberBeacons', 'CyanGuides'))
    sand = [p for p in parts if 'Seabed' in p['name']][0]['pos']
    # Centre line of the curved canyon: mean Z of the sand per X bin.
    xs = np.linspace(sand[:, 0].min() + 10, sand[:, 0].max() - 10, 60)
    zc = np.array([sand[np.abs(sand[:, 0] - x) < 30, 2].mean() for x in xs])
    zc = ndimage.uniform_filter1d(zc, 7, mode='nearest')
    floor = np.median(sand[:, 1])
    line = np.c_[xs, zc]
    seg = np.diff(line, axis=0)
    seglen = np.linalg.norm(seg, axis=1)
    cum = np.r_[0, np.cumsum(seglen)]
    scale = 2.4
    su, sw = 3.4, 2.7  # wider and a little taller than long

    def unbend(P):
        q = P[:, [0, 2]]
        best_s = np.zeros(len(q)); best_u = np.zeros(len(q)); best_d = np.full(len(q), 1e18)
        for i in range(len(seg)):
            a = line[i]; d = seg[i]; L2 = seglen[i] ** 2
            t = np.clip(((q - a) @ d) / L2, 0, 1)
            proj = a + t[:, None] * d
            dist = np.linalg.norm(q - proj, axis=1)
            nrm = np.array([-d[1], d[0]]) / seglen[i]
            better = dist < best_d
            best_d[better] = dist[better]
            best_s[better] = cum[i] + t[better] * seglen[i]
            best_u[better] = ((q - proj) @ nrm)[better]
        # Extrapolate before/after the line ends.
        x0 = q[:, 0] < line[0, 0]; best_s[x0] = q[x0, 0] - line[0, 0]
        return np.c_[-best_u * su, (P[:, 1] - floor) * sw, (best_s + 40) * scale]

    P, C, T, E = merge(parts)
    L = unbend(P)
    P, C, E, T = decimate(L, C, E, T, 12000)
    rings = []
    for p in g.parts():
        if p['name'].startswith('B1_BoostRing_0'):
            c = unbend(p['pos'].mean(0, keepdims=True))[0]
            rings.append((c[0], c[2], c[1], 26.0 * scale * 0.5))
    return dict(name='canyon_arch', gain=1.45, umax=335, P=P, C=C, E=E, T=T, rings=rings, dark=0.0,
                tint=(0.86, 1.0, 1.04))


def piece_by_axis(fn, scale, travel_minus_z, keep_u, floor_q=0.5, extra=None, targets=None, dark=0.0,
                  tint=(0.8, 0.97, 1.05), ship_drop=None):
    g, parts = load_parts(fn, drop=DROP + ('DistantMounds',))
    groups = []
    for p in parts:
        groups.append(p)
    P, C, T, E = merge(groups)
    floor_parts = [p['pos'] for p in groups if any(k in p['name'] for k in ('Seabed', 'Floor', 'Cobble', 'Avenue'))]
    if floor_parts:
        floor = np.quantile(np.vstack(floor_parts)[:, 1], floor_q)
    else:
        floor = np.quantile(P[:, 1], 0.05)
    zmax, zmin = P[:, 2].max(), P[:, 2].min()
    if ship_drop is not None:
        # Lower the floating ship so racers thread between hull and seabed.
        names = np.concatenate([np.full(len(p['pos']), ('Ship' in p['name'])) for p in groups])
        P = P.copy()
        P[names, 1] -= ship_drop
    if travel_minus_z:
        v = (zmax - P[:, 2]); u = -P[:, 0]
    else:
        v = (P[:, 2] - zmin); u = P[:, 0]
    su, sw, sv = scale if isinstance(scale, tuple) else (scale, scale, scale)
    L = np.c_[u * su, (P[:, 1] - floor) * sw, v * sv]
    # Drop far-outside geometry the camera never sees.
    T = clean(L, T)
    cen = L[T].mean(1)
    T = T[np.abs(cen[:, 0]) < keep_u]
    return g, L, C, E, T


def piece_chasm():
    g, L, C, E, T = piece_by_axis('batch3_sea_canyon_chasm_hq.glb', (27.0, 20.0, 20.0), True, 1000, floor_q=0.02)
    # The chasm is a U-shaped shell standing on an outer reef: re-base on the
    # channel's own bed and drop the reef outside (never visible from inside).
    inner = (np.abs(L[:, 0] + 54) < 160) & (L[:, 1] > 40) & (L[:, 1] < 500)
    bed = np.quantile(L[inner, 1], 0.08)
    L = L.copy(); L[:, 1] -= bed
    T = clean(L, T)
    cen = L[T].mean(1)
    T = T[cen[:, 1] > -30]
    P, C, E, T = decimate(L, C, E, T, 14000)
    return dict(name='sea_chasm', gain=1.3, umax=570, P=P, C=C, E=E, T=T, rings=[], dark=0.05, tint=(0.9, 1.0, 1.0))


def piece_mining():
    g, L, C, E, T = piece_by_axis('batch4_deepsea_mining_rig_hq.glb', 24.0, False, 1150, floor_q=0.5,
                                  ship_drop=16.0)
    P, C, E, T = decimate(L, C, E, T, 10000)
    return dict(name='mining_rig', gain=2.3, umax=640, P=P, C=C, E=E, T=T, rings=[], dark=0.22, tint=(0.78, 0.92, 1.08))


def piece_ruins():
    g, L, C, E, T = piece_by_axis('batch5_sunken_atlantean_ruins_hq.glb', 20.0, True, 1100, floor_q=0.5)
    P, C, E, T = decimate(L, C, E, T, 19000)
    return dict(name='atlantean_ruins', gain=1.3, umax=420, P=P, C=C, E=E, T=T, rings=[], dark=0.18, tint=(0.76, 0.93, 1.1))


def piece_pillars():
    """Mossy sea-stack forest (built procedurally; the source GLB is one solid block)."""
    g = Glb(os.path.join(SRC, 'batch2_mossy_pillars_hq.glb'))
    tex = None
    for p in g.j['materials']:
        if 'Mossy' in p.get('name', ''):
            tex = g.texture(p['pbrMetallicRoughness']['baseColorTexture']['index'])
    tex = np.asarray(Image.fromarray((tex * 255).astype(np.uint8)).resize((256, 256)), dtype=float) / 255
    rng = np.random.default_rng(42)
    length = 3000.0
    Ps, Cs, Ts = [], [], []
    o = 0

    def sample(uu, vv):
        x = (np.mod(uu, 1) * 255).astype(int); y = (np.mod(vv, 1) * 255).astype(int)
        return tex[y, x]

    def pillar(cu, cv, r, H, segs, rings):
        nonlocal o
        ph = rng.random(4) * 6.28
        verts, cols = [], []
        for k in range(rings + 1):
            t = k / rings
            h = t * H
            bulge = 1 + 0.18 * math.sin(t * 7 + ph[0]) + 0.10 * math.sin(t * 13 + ph[1])
            taper = 1.05 - 0.35 * t
            for s in range(segs):
                a = s / segs * 2 * math.pi
                rr = r * bulge * taper * (1 + 0.16 * math.sin(a * 3 + ph[2] + t * 4) + 0.08 * math.sin(a * 5 + ph[3]))
                verts.append((cu + math.cos(a) * rr, h, cv + math.sin(a) * rr))
        verts.append((cu, H + r * 0.15, cv))
        V = np.array(verts)
        ang = np.r_[np.tile(np.arange(segs) / segs, rings + 1), 0]
        hh = V[:, 1] / H
        base = sample(ang * 3, hh * H / 220)
        moss = np.array([0.20, 0.46, 0.20])
        mossy = np.clip(0.35 + 0.65 * np.sin(ang * 6.28 + ph[0]) * 0.5 + hh * 0.4, 0, 1)
        col = base * (1 - 0.45 * mossy[:, None]) + moss * 0.45 * mossy[:, None]
        col *= (0.55 + 0.45 * hh)[:, None]
        tri = []
        for k in range(rings):
            for s in range(segs):
                a = k * segs + s; b = k * segs + (s + 1) % segs
                c = a + segs; d = b + segs
                tri += [(a, c, b), (b, c, d)]
        top = len(V) - 1
        for s in range(segs):
            a = rings * segs + s; b = rings * segs + (s + 1) % segs
            tri.append((a, top, b))
        Ps.append(V); Cs.append(col); Ts.append(np.array(tri) + o); o += len(V)

    # Slalom spine: alternating stacks with gates; walls of stacks on both flanks.
    v = 260.0
    side = 1
    while v < length - 250:
        r = rng.uniform(55, 95)
        pillar(side * rng.uniform(110, 260), v, r, rng.uniform(700, 1150), 14, 12)
        if rng.random() < 0.35:
            # A gate: second stack opposite with a 130–170 gap.
            gap = rng.uniform(230, 290)
            pillar(-side * (gap + r + 40), v + rng.uniform(-40, 40), rng.uniform(45, 70), rng.uniform(600, 950), 12, 10)
        v += rng.uniform(380, 480)
        side = -side
    for v in np.arange(0, length, 150):
        for sgn in (-1, 1):
            pillar(sgn * rng.uniform(640, 730), v + rng.uniform(-50, 50), rng.uniform(70, 130), rng.uniform(800, 1300), 9, 6)
    # Mossy seabed.
    nu, nv = 28, 60
    us = np.linspace(-820, 820, nu); vs = np.linspace(-40, length + 40, nv)
    UU, VV = np.meshgrid(us, vs, indexing='ij')
    HH = 6 * np.sin(UU / 90) * np.cos(VV / 130) + rng.normal(0, 3, UU.shape) - 4
    V = np.c_[UU.ravel(), HH.ravel(), VV.ravel()]
    col = sample(UU.ravel() / 300, VV.ravel() / 300) * 0.55 + np.array([0.12, 0.28, 0.16]) * 0.45
    tri = []
    for i in range(nu - 1):
        for j in range(nv - 1):
            a = i * nv + j; b = a + 1; c = a + nv; d = c + 1
            tri += [(a, b, c), (b, d, c)]
    Ps.append(V); Cs.append(col); Ts.append(np.array(tri) + o); o += len(V)
    P = np.vstack(Ps); C = np.vstack(Cs); T = np.vstack(Ts)
    L = np.c_[P[:, 0], P[:, 1], P[:, 2]]
    return dict(name='mossy_pillars', umax=780, P=L, C=C, E=np.zeros(len(L)), T=T, rings=[], dark=0.08,
                tint=(0.78, 1.0, 0.95))


# ------------------------------------------------ v3 structures (V3-4)

V3_DIR = os.path.join(ROOT, 'art_source', 'v3_masters', 'models', 'structures')
# World units per designer metre: keeps the designers' ship:structure
# proportions (ships ~12 m there, ~77 units here => 6.4) with ~25 % extra
# room so a pack of four fits.
V3_K = 8.0
# Lateral / vertical stretch on top of V3_K: the designers' gaps are sized
# for one ship; widened so a pack of four (and the voxel safety margin)
# fits - the v2 pieces did the same (canyon 3.4 wide vs 2.4 long).
V3_WIDE, V3_TALL = 1.45, 1.15
# Never drawn: designer FX, particles, ambient life (the game draws its own).
V3_DROP = ('_VFX_', 'VFX_', 'Bubble', 'Streak', 'Comet', 'Manta', 'School', 'Fish', 'Plankton',
           'FloatingSpores', 'GodRays', 'Slipstream', 'DriftRing',
           # Animated hazards (crushers, jaws, shifting ceilings, creaking
           # ribs): frozen in their rest pose they wall off the corridor.
           # Left out until V3-5 animates them with timed collision.
           'Compactor', 'JawGate', 'ShiftingCeiling', 'CreakingRib', 'Crumbling', 'Crusher', 'Piston')
# Drawn but not solid: fly-through gates / rings, glowing guides, pods.
V3_GHOST = ('Ring', 'Gate', 'Tracker', 'Beacon', 'SporePod', 'Glint', 'Glow', 'Guide',
            # Animated hazards: their rest pose blocks routes they are meant
            # to open and close. Drawn, not solid, until V3-5 animates them
            # with timed collision.
            'ShiftingCeiling', 'CreakingRib', 'Crumbling', 'Shifting', 'Crusher', 'Piston')


def piece_v3(sid, name, tint=(0.82, 0.97, 1.05), dark=0.0, gain=0.95, tris=15000, wide=V3_WIDE, tall=V3_TALL):
    """A v3 structure: straight run along +Z (entry near z~2, exit at the far end)."""
    g = Glb(os.path.join(V3_DIR, f'structure_{sid}.glb'))
    wms = g.world_mats()
    keep, solid, gates = [], [], {}
    for p in g.parts():
        nm, mat = p['name'], p['material']
        if p['blend'] or any(k in nm or k in mat for k in V3_DROP):
            continue
        # Hidden at rest (animation start pose scale 0.001): an invisible
        # speck would still become a collision voxel.
        if abs(np.linalg.det(wms[p['node']][:3, :3])) < 1e-6:
            continue
        # Rock / road materials carry an emissive colour the designers apply
        # through a mask texture (lava cracks, glowing seams); treating the
        # whole part as glowing painted entire walls orange / cyan.
        if not mat.startswith('Emissive_'):
            p = dict(p, emissive=np.zeros(3))
        keep.append(p)
        if any(k in nm for k in V3_GHOST):
            # Boost gates / rings only (Compactor_Gate*, JawGate* are crushers).
            if ('Ring' in nm or 'BoostGate' in nm or 'SlalomGate' in nm) and not any(
                    k in nm for k in ('Compactor', 'Jaw', 'Crush', 'DriftRing')):
                key = nm.split('_Ring')[0].split('_SpinCore')[0].split('_Mount')[0]
                gates.setdefault(key, []).append(p['pos'])
            continue
        solid.append(p)
    P, C, T, E = merge(keep)
    SP, _, ST, _ = merge(solid)
    roads = [p['pos'] for p in solid if any(k in p['name'] for k in ('Road', 'Floor', 'Seabed', 'Bed'))]
    floor = np.quantile(np.vstack(roads)[:, 1], 0.3) if roads else np.quantile(SP[:, 1], 0.05)
    zmin = SP[:, 2].min()

    def local(Q):
        return np.c_[Q[:, 0] * V3_K * wide, (Q[:, 1] - floor) * V3_K * tall, (Q[:, 2] - zmin) * V3_K]

    L, SL = local(P), local(SP)
    P2, C2, E2, T2 = decimate(L, C, E, T, tris)
    rings = []
    for pts in gates.values():
        Q = local(np.vstack(pts))
        c = (Q.min(0) + Q.max(0)) / 2
        r = max(Q.max(0)[0] - Q.min(0)[0], Q.max(0)[1] - Q.min(0)[1]) / 2
        rings.append((c[0], c[2], c[1], r * 0.8))
    umax = float(np.abs(SL[:, 0]).max())
    return dict(name=name, gain=gain, umax=umax, P=P2, C=C2, E=E2, T=T2, CP=SL, CT=clean(SL, ST), band=96,
                rings=sorted(rings, key=lambda r: r[1]), dark=dark, tint=tint)


# Season 1 straight structures (V3-4 part 1). Name = runtime piece name.
V3_PIECES = [
    ('03_shattering_glacial_maze', 'glacial_maze', (0.86, 1.0, 1.1), 0.05, 1.8, 1.5),
    ('13_cryogenic_frost_shelf_labyrinth', 'frost_shelf', (0.86, 1.0, 1.12), 0.05),
    ('04_shifting_tectonic_crush', 'tectonic_crush', (1.06, 0.9, 0.82), 0.15),
    ('14_magma_rift_fault_crush', 'magma_rift', (1.1, 0.86, 0.78), 0.2),
    ('05_bramble_overgrowth_maze', 'bramble_maze', (0.86, 1.02, 0.9), 0.18),
    ('15_toxic_tanglewood_abyss', 'tanglewood', (0.84, 1.04, 0.88), 0.22),
    ('06_spire_slalom', 'spire_slalom', (0.84, 0.98, 1.06), 0.02),
    ('07_multitier_subduction_gorge', 'subduction_gorge', (0.84, 0.98, 1.06), 0.06),
    ('16_needle_spire_colonnade', 'needle_colonnade', (0.84, 0.98, 1.06), 0.02),
    ('09_fossil_megaribs_tunnel', 'fossil_ribs', (0.9, 0.96, 1.0), 0.15, 1.9, 1.6),
    ('19_ancient_leviathan_spine_vault', 'leviathan_vault', (0.9, 0.96, 1.0), 0.15),
    ('10_pitchblack_void_loop', 'void_loop', (0.7, 0.86, 1.1), 0.35),
    ('20_midnight_void_slalom_loop', 'void_slalom', (0.7, 0.86, 1.1), 0.35, 1.8),
]


# ---------------------------------------------------------------- output

def axis_code(N):
    a = np.abs(N)
    return np.argmax(a, axis=1)  # 0: u-facing, 1: up-facing, 2: v-facing


def chunkify(P, T, length, step=110.0):
    cv = P[T].mean(1)[:, 2]
    k = np.clip(np.floor(cv / step), -2, length / step + 2).astype(int)
    order = np.argsort(k, kind='stable')
    T = T[order]; k = k[order]
    chunks = []
    for kk in np.unique(k):
        idx = np.where(k == kk)[0]
        vs = P[T[idx]][:, :, 2]
        chunks.append((float(vs.min()), float(vs.max()), int(idx[0]), int(len(idx))))
    return T, chunks


def build():
    os.makedirs(OUT_ASSET, exist_ok=True)
    pieces = [piece_canyon_arch(), piece_chasm(), piece_pillars(), piece_mining(), piece_ruins()]
    pieces += [piece_v3(sid, name, tint=t[0], dark=t[1], wide=t[2] if len(t) > 2 else V3_WIDE,
                        tall=t[3] if len(t) > 3 else V3_TALL)
               for sid, name, *t in V3_PIECES]
    blob = io.BytesIO()
    blob.write(b'HOC1'); blob.write(struct.pack('<I', len(pieces)))
    dart_pieces = []
    for pc in pieces:
        P, C, E, T = pc['P'], pc['C'], pc['E'], clean(pc['P'], pc['T'])
        # Trim to the course window.
        cen = P[T].mean(1)
        T = T[(cen[:, 2] > -260) & (cen[:, 1] < 1600)]
        used = np.unique(T)
        remap = -np.ones(len(P), dtype=np.int64); remap[used] = np.arange(len(used))
        P, C, E, T = P[used], C[used], E[used], remap[T]
        length = float(np.ceil(np.quantile(P[:, 2], 0.995) / 20) * 20)
        lit, N = bake_light(P, C, E, T, tint=pc['tint'], depth_dark=pc['dark'], gain=pc.get('gain', 1.15))
        ax = axis_code(N)
        T, chunks = chunkify(P, T, length)
        # Voxels.
        uabs = min(1100.0, float(np.abs(P[:, 0]).max()))
        g = Grid(-uabs, uabs, length)
        # v3 structures collide only with their solid parts (gates, glowing
        # guides and pods are fly-through).
        g.splat(pc.get('CP', P), pc.get('CT', T))
        g.solve(umax=pc.get('umax', 1e9))
        path = g.racing_line()
        rows = rows_from_grid(g, path, length, band=pc.get('band', 0))
        print(f"{pc['name']:16s} verts {len(P):6d} tris {len(T):6d} len {length:6.0f} grid {g.solid.shape} "
              f"solid {g.solid.mean():.2f} chunks {len(chunks)}")
        # Render blob.
        blob.write(struct.pack('<fIII', length, len(P), len(T), len(chunks)))
        q = np.clip(np.round(P * 4), -32767, 32767).astype('<i2')
        blob.write(q[:, [0, 2, 1]].tobytes())  # u, v, w
        rgb = np.clip(np.round(lit / 0.82 * 255), 0, 255).astype(np.uint8)
        flags = (ax.astype(np.uint8) | (E > 0.5).astype(np.uint8) << 2)
        blob.write(np.c_[rgb, flags].astype(np.uint8).tobytes())
        blob.write(T.astype('<u2').tobytes())
        for c in chunks:
            blob.write(struct.pack('<ffII', *c))
        # Sim data.
        bits = np.packbits(g.solid.transpose(1, 0, 2).ravel())  # v-major, then u, then w
        dart_pieces.append(dict(name=pc['name'], length=length, u0=g.u0, nu=g.nu, nv=g.nv, nw=g.nw,
                                bits=base64.b64encode(zlib.compress(bits.tobytes(), 9)).decode(),
                                rows=rows, rings=pc['rings']))
    # Road structures (helixes...): drawn rigidly from their own files
    # (assets/ocean/structures); an empty entry keeps mesh indices aligned.
    import build_road_piece
    for rp in build_road_piece.build_all():
        blob.write(struct.pack('<fIII', rp['length'], 0, 0, 0))
        dart_pieces.append(rp)
    blob.seek(4)
    blob.write(struct.pack('<I', len(dart_pieces)))
    data = gzip.compress(blob.getvalue(), 9)
    open(os.path.join(OUT_ASSET, 'course.bin.gz'), 'wb').write(data)
    print('course.bin.gz', len(data) // 1024, 'KB')
    write_textures()
    write_dart(dart_pieces)


def write_caustics(path, size=256, cells=10, seed=3):
    """Tileable caustic web: bright ridges where Worley F2 - F1 is small."""
    rng = np.random.default_rng(seed)
    pts = rng.random((cells * cells, 2)) * size
    ys, xs = np.mgrid[0:size, 0:size].astype(float)
    d1 = np.full((size, size), 1e9)
    d2 = np.full((size, size), 1e9)
    for ox in (-size, 0, size):
        for oy in (-size, 0, size):
            for p in pts:
                d = np.hypot(xs - (p[0] + ox), ys - (p[1] + oy))
                closer = d < d1
                d2 = np.where(closer, d1, np.minimum(d2, d))
                d1 = np.where(closer, d, d1)
    edge = d2 - d1
    c = np.exp(-edge / 5.5)
    c = (c - c.min()) / (c.max() - c.min())
    c = c ** 1.3
    img = np.clip(c * 255, 0, 255).astype(np.uint8)
    from PIL import ImageFilter
    Image.fromarray(img, 'L').filter(ImageFilter.GaussianBlur(1.2)).save(path, optimize=True)


def write_textures():
    write_caustics(os.path.join(OUT_ASSET, 'caustics.png'))
    g = Glb(os.path.join(SRC, 'ocean_batch_1_of_6_canyon_arch.glb'))
    for m in g.j['materials']:
        name = m.get('name', '')
        pbr = m.get('pbrMetallicRoughness', {})
        if 'baseColorTexture' not in pbr:
            continue
        t = g.texture(pbr['baseColorTexture']['index'])
        if name == 'Reef_CraggyRock':
            grey = t.mean(2)
            grey = (grey - grey.mean()) / (grey.std() + 1e-6)
            det = np.clip(0.82 + grey * 0.16, 0.45, 1.0)
            Image.fromarray((det * 255).astype(np.uint8)).resize((256, 256), Image.LANCZOS).save(
                os.path.join(OUT_ASSET, 'detail.png'), optimize=True)
        if name == 'Seabed_RippledSand':
            Image.fromarray((np.clip(t, 0, 1) * 255).astype(np.uint8)).resize((256, 256), Image.LANCZOS).save(
                os.path.join(OUT_ASSET, 'sand.png'), optimize=True)


def write_dart(pieces):
    L = []
    L.append('// GENERATED by tools/build_ocean_course.py — do not edit.')
    L.append('// Collision voxels, lane bounds and racing lines for the ocean set pieces.')
    L.append('// ignore_for_file: lines_longer_than_80_chars')
    L.append('')
    L.append("part of 'ocean_course.dart';")
    L.append('')
    L.append('const List<_PieceData> _pieceData = [')
    for p in pieces:
        rows = p['rows']
        flat = ','.join(str(int(round(x))) for x in rows.ravel())
        rings = ','.join(f'{x:.0f}' for r in p['rings'] for x in r)
        L.append('  _PieceData(')
        L.append(f"    name: '{p['name']}',")
        L.append(f"    length: {p['length']:.0f},")
        L.append(f"    u0: {p['u0']:.0f},")
        L.append(f"    nu: {p['nu']}, nv: {p['nv']}, nw: {p['nw']},")
        L.append(f"    bits: '{p['bits']}',")
        L.append(f'    rows: [{flat}],')
        L.append(f'    rings: [{rings}],')
        if 'path' in p:
            path = p['path']
            flat = ','.join(f'{int(round(a))},{int(round(b))},{int(round(c))},{int(round(d * 1000))},{int(round(e * 1000))}'
                            for a, b, c, d, e in path)
            L.append(f'    path: [{flat}],')
        L.append('  ),')
    L.append('];')
    L.append('')
    L.append(f'const double _cell = {CELL:.0f};')
    open(OUT_DART, 'w', encoding='utf-8').write('\n'.join(L) + '\n')
    print('dart data', os.path.getsize(OUT_DART) // 1024, 'KB')


if __name__ == '__main__':
    build()
