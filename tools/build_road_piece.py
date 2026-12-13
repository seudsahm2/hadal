"""Bakes a designer structure that carries its own road (helixes, spirals).

Unlike the v2 / straight v3 pieces, these are NOT bent onto the course:
the structure is drawn rigidly, exactly as authored (uniform scale, original
textures + emissive maps, translucent VFX), and the *course follows its road*.

Outputs per structure:
  assets/ocean/structures/<name>.bin.gz   render chunks (piece-local world)
  assets/ocean/structures/<name>_m<k>.png material textures (base + emissive)
and a sim record (collision voxels in the road frame, lane rows, gates and
the road path) that build_ocean_course.py writes into course_data.g.dart.

Frames (must match lib/features/descent/render/course_mesh.dart):
  piece-local world: X right, Y up, Z forward at the road entry; the glTF x
  axis is mirrored once (the game's camera is left-handed).
  road frame at course distance v: centre c(v), heading th(v) (atan2(tx, tz)),
  bank b(v). Rh = (cos th, 0, -sin th);  R' = cos b Rh + sin b Up;
  U' = cos b Up - sin b Rh.  A track point (u, v, w) sits at c + u R' + w U'.
"""
import gzip
import io
import json
import math
import os
import struct
import sys

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree
import fast_simplification

sys.path.insert(0, os.path.dirname(__file__))
from render_glb_preview import load as load_glb  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
V3_DIR = os.path.join(ROOT, 'art_source', 'v3_masters', 'models', 'structures')
OUT_DIR = os.path.join(ROOT, 'assets', 'ocean', 'structures')
LEGACY_DIR = os.path.join(ROOT, 'art_source', 'ocean_glb')

CELL = 12.0
ROW = 20.0
GRID_TOP = 480.0
TEX = 512
SUN = np.array([0.3, 1.0, 0.25]); SUN /= np.linalg.norm(SUN)

# Particles / ambient life: the game draws its own.
DROP = ('Embers', 'EmberShower', 'Splash', 'Bubble', 'Streak', 'Comet', 'GodRays', 'Fish', 'Plankton', 'Debris',
        # Particle meshes not flagged as VFX (would be invisible walls).
        'Shards', 'Spray', 'MantaSchool', 'Motes')
# Fly-through: boost rings, glowing guides, columns of heat.
GHOST = ('Ring', 'Gate', 'Updraft', 'Column', 'Beacon', 'Guide', 'Halo', 'Ribbons')


REG = os.path.join(ROOT, 'assets', 'models', 'glb_registry.g.json')


def sockets(sid):
    """Designer sockets of a structure: name -> mirrored position."""
    reg = json.load(open(REG))
    v = [v for v in reg['models']['structures'] if v['id'] == f'structure_{sid}'][0]
    out = {s['name']: _mirror(np.array([s['translation']], float))[0] for s in v['sockets']}
    return out, v['track']


class RoadSpec:
    """A structure raced on its own road.

    road: name fragment of the road mesh. per/deck: the cross-section layout
    of extruded helix decks (vertices per section, deck vertices); None ->
    the road is traced from the entry socket to the exit socket along the
    deck (via: socket names visited in order, for rings and gaps).
    """

    def __init__(self, sid, name, road, per=None, deck=None, k=24.0, tris=None, vfx_scroll=None,
                 lane_margin=40.0, mouth=0.0, via=(), width=None, spline=False, ring=None, reverse=False,
                 solid=(), vfx_gain=None, src=None, axis=None, drop=(), links=True, sway=1.0, mouth_in=40.0,
                 shell=(), floor=None, min_r=None, drape=False, follow_line=False, clear=48.0, fill_below=False):
        self.sid, self.name, self.road, self.per, self.deck = sid, name, road, per, deck
        self.via = via
        # spline: the route is a smooth curve through the entry, via and exit
        # sockets at deck height (stepped / gapped roads like escalators).
        self.spline = spline
        # drape: lay the spline onto the real deck between sockets.
        self.drape = drape
        # follow_line: route the road along the open racing line (2 passes).
        self.follow_line = follow_line
        # clear: open water (3D) the racing line keeps around it.
        self.clear = clear
        # fill_below: everything under a terrain sheet is solid ground.
        self.fill_below = fill_below
        # ring: socket name of the centre a ring / spiral road winds around;
        # the deck is sampled by angle (clean on circular roads).
        self.ring = ring
        # reverse: race the road from its exit to its entry (e.g. dive down
        # a helix built to climb) - the structure itself is unchanged.
        self.reverse = reverse
        # Name fragments that are rock even if they match GHOST (compactor
        # "gates" are crushing walls, not boost rings).
        self.solid = solid
        # Opacity scale for translucent VFX sheets the race flies through
        # (geyser jets would otherwise white out the screen).
        self.vfx_gain = vfx_gain or {}
        # Older (pre-v3) designer GLBs: src file in art_source/ocean_glb, no
        # sockets; the course follows the floor part (road) along `axis`
        # ('x', '-x', 'z', '-z'), entering at the low end.
        self.src, self.axis, self.drop = src, axis, drop
        # links: join off-ring entry/exit sockets to a ring road (False: the
        # race enters and leaves along the ring's own tangent).
        self.links = links
        # sway: fraction of the via sockets' sideways offset a spline road
        # follows (wide landings: the line need not touch every centre).
        self.sway = sway
        # Deck half-width (model units) where the road is a ribbon too thin
        # or gapped to measure (jump steps, open-water links).
        self.width = width
        # The race arrives from open water along the entry tangent and
        # leaves along the exit tangent: a road-sized mouth is opened through
        # any shell (cavern domes) on those two lines, `mouth` metres long.
        self.mouth = mouth
        # How far the mouth reaches back inside the structure (world units)
        # from the entry / exit point.
        self.mouth_in = mouth_in
        self.k = k
        self.tris = tris or {}
        self.vfx_scroll = vfx_scroll or {}
        self.lane_margin = lane_margin
        # Cave shells enclosing the road (cavern domes, cliff basins): drawn
        # one-sided facing the road (so from outside you see in, never a
        # wall the road passes through), the far walls as a backdrop.
        self.shell = shell
        # axis roads without a floor part: road height = this percentile of
        # the part's heights per slice (the chasm bed).
        self.floor = floor
        # Relax the route until no curve is tighter than this (world units),
        # staying on the deck: the road ahead must stay on screen.
        self.min_r = min_r


ROAD_PIECES = [
    # Sunlit Vortex Shelf (ocean 1, the starter): open canyon -> sunken
    # avenue -> spiral descent around the Vortex Caldera -> the Charybdis Eye.
    RoadSpec(None, 'canyon_road', 'Seabed', src='ocean_batch_1_of_6_canyon_arch.glb', axis='-x', k=3.4,
             width=70.0, mouth=0, lane_margin=60.0,
             drop=('LaunchGate', 'PowerUp_Crystal', 'WaterSurface')),
    RoadSpec(None, 'ruins_avenue', 'Avenue', src='batch5_sunken_atlantean_ruins_hq.glb', axis='-z', k=40.0,
             width=8.0, mouth=0, drop=('AtmosphereDome', 'SnellsWindow'),
             # Full detail: brick-built meshes can't be reduced without
             # losing whole walls or smearing their textures.
             ),
    RoadSpec('01_vortex_caldera', 'caldera', 'SpiralTrack', k=56.0, shell=('CliffBasin',),  ring='Socket_Whirlpool_PullCenter',
             via=('Socket_CheckPoint_Arch1', 'Socket_CheckPoint_Arch2', 'Socket_CheckPoint_Arch3'), mouth=0,
             vfx_scroll={'Whirlpool_Outer': (0.3, 0.0), 'Whirlpool_Inner': (0.5, 0.0), 'SpiralCurrents': (0.4, 0.0),
                         'MaelstromCrest': (0.25, 0.0)}),
    RoadSpec('11_abyssal_charybdis_eye', 'charybdis', 'RimRingTrack', k=44.0, shell=('SeaCave',),  ring='Socket_Charybdis_PullCenter',
             via=('Socket_CentrifugalDrift_Apex3', 'Socket_CentrifugalDrift_Apex2'), drop=('SeaSpray',), links=False, mouth=0,
             vfx_scroll={'OuterFunnel': (0.3, 0.0), 'InnerThroat': (0.5, 0.0), 'CentrifugalSlipstreams': (0.4, 0.0)}),
    # Volcanic Helix (ocean 2). Uniform scales keep curves >= ~1000 units in
    # radius so the road ahead stays on screen at race speed.
    # The magma corkscrew is dived top -> bottom ("drop into the volcano"):
    # with both helixes climbing, the roads between had to fall ~4.7 km.
    RoadSpec('02_magma_helix_corkscrew', 'magma_helix', 'CorkscrewTrack', 10, 6, k=64.0, shell=('VolcanicChute',),  reverse=True, mouth=0,
             tris={'HeatDraftGate': 900}, vfx_scroll={'LavaFalls': (0.0, -0.35), 'Updraft': (0.0, 0.5),
                                                       'Ribbons': (0.25, 0.0)}),
    RoadSpec('12_hydrothermal_helix_spiral', 'hydro_helix', 'SpiralHighwayDeck', 6, 6, k=52.0, shell=('Cavern',),  mouth=0,
             tris={'BoostGate': 900}, vfx_scroll={'Waterfalls': (0.0, -0.4), 'Inferno': (0.0, 0.45),
                                                   'Steam': (0.0, 0.25)}),
    # Stepped climb between pagoda chimneys, geyser lifts at each step.
    RoadSpec('08_geothermal_vent_escalator', 'geo_escalator', 'JumpSteps_Roadway', k=32.0, spline=True, width=7.0, mouth=0,
             sway=0.45,
             via=('Socket_Step1_Landing', 'Socket_Step2_HeroCenterShelf', 'Socket_Step3_Landing',
                  'Socket_Step4_Landing'),
             tris={'BoostRing': 900, 'PagodaChimneys': 16000, 'FireStrokeJet': 700, 'SteamPlume': 500},
             vfx_scroll={'FireStrokeJet': (0.0, 0.6), 'SteamPlume': (0.0, 0.3), 'UpwardRibbons': (0.0, 0.5)},
             vfx_gain={'FireStrokeJet': 0.35, 'SteamPlume': 0.3, 'UpwardRibbons': 0.6}),
    # Obsidian road threading four compactor gates (static in this build).
    RoadSpec('04_shifting_tectonic_crush', 'tectonic_road', 'TectonicCrush_Roadway', k=32.0, mouth=0,
             tris={'TimingBoost': 900}, vfx_scroll={'RiftHeatHaze': (0.0, 0.2)}, solid=('Compactor',)),
    # ---- Spire Colonnade (ocean 3)
    RoadSpec('06_spire_slalom', 'spire_road', 'SpireSlalom_Roadway', k=36.0, min_r=700.0,
             tris={'_Ring': 900, 'JetSheath': 700, 'Ribbons': 500}),
    RoadSpec('07_multitier_subduction_gorge', 'gorge_road', 'SubductionGorge_MultiTierRoads', k=34.0, shell=('TerracedCliffs',),  spline=True, drape=True, sway=0.7,
             min_r=700.0, via=('Socket_UpperTier_LaunchRamp1', 'Socket_UpperTier_JumpApex1', 'Socket_UpperTier_MidIsland',
                  'Socket_UpperTier_JumpApex2', 'Socket_UpperTier_Landing')),
    RoadSpec('16_needle_spire_colonnade', 'needle_road', 'Colonnade_SeabedFloor', k=40.0, spline=True, drape=True, sway=1.0, min_r=650.0, lane_margin=140.0,
             follow_line=True, clear=72.0, solid=('Mount',),
             tris={'SpinCore': 1200, 'CoralReefGardens': 6000},
             via=('Socket_SlalomGate_01', 'Socket_SlalomGate_02', 'Socket_SlalomGate_03', 'Socket_SlalomGate_04',
                  'Socket_SlalomGate_05', 'Socket_SlalomGate_06')),
    RoadSpec('17_cascade_tiered_subduction_trench', 'cascade_road', 'CascadeTrench_TieredRoadways', k=32.0, lane_margin=100.0, shell=('TerracedSlateCliffs',), 
             spline=True, drape=True, sway=0.6, min_r=700.0,
             via=('Socket_UpperRamp1_Launch', 'Socket_Waterfall1_DropLip', 'Socket_SplashBasin1_Landing',
                  'Socket_ArmoredBridge2_Launch', 'Socket_Waterfall2_DropZone')),
    # ---- Cryogenic Frost-Shelf (ocean 4)
    RoadSpec('03_shattering_glacial_maze', 'glacial_road', 'GlacialMaze_SplitRoadways', k=34.0, shell=('GlacierWalls',),  spline=True, drape=True, sway=0.6, min_r=700.0,
             via=('Socket_SplitDecision_Point', 'Socket_RouteCenter_Shortcut', 'Socket_MergePoint')),
    RoadSpec('13_cryogenic_frost_shelf_labyrinth', 'frost_road', 'FrostLabyrinth_BranchingIceFloor', k=34.0, shell=('PillarsArches_And_Ceiling',),  min_r=700.0,
             spline=True, drape=True, sway=0.6,
             via=('Socket_BlindFork_Decision', 'Socket_ForkCenter_BoostApex', 'Socket_ForkConvergence_Merge')),
    RoadSpec(None, 'chasm_road', 'Hero_SeaCanyon_Chasm', src='batch3_sea_canyon_chasm_hq.glb', axis='-z', k=40.0, 
             floor=22, width=8.0, min_r=700.0, drop=('WaterSurface',), fill_below=True, tris={'Hero_SeaCanyon_Chasm': 30000}),
]


def is_ghost(nm, spec):
    """Fly-through parts: boost rings / gates, light guides, heat columns.
    Matched on whole name tokens - substring matching made solid parts
    ghosts (Charybdis' 'RimRingTrack' road, Hydro Helix's
    'Cavern_And_CentralColumn' walls), and ships flew through them."""
    if spec.road in nm or any(k in nm for k in spec.solid):
        return False
    for t in nm.split('_'):
        if (t in GHOST or t.endswith('Ring') or t.endswith('Gate') or t.endswith('Guides') or t.endswith('Halo')
                or t.endswith('Arrows')):
            return True
    return False


SHELL_NEAR = 260.0


def _subdivide(P, T, uv, light, lmax):
    """Split triangles (4-way, midpoints) until no edge exceeds lmax."""
    P, uv, light = list(P), list(uv), list(light)
    out = []
    stack = [tuple(t) for t in T]
    while stack:
        a, b, c = stack.pop()
        pa, pb, pc = P[a], P[b], P[c]
        if max(np.linalg.norm(pa - pb), np.linalg.norm(pb - pc), np.linalg.norm(pc - pa)) <= lmax:
            out.append((a, b, c))
            continue
        mids = []
        for i, j in ((a, b), (b, c), (c, a)):
            P.append((P[i] + P[j]) / 2)
            uv.append((uv[i] + uv[j]) / 2)
            light.append((light[i] + light[j]) / 2)
            mids.append(len(P) - 1)
        ab, bc, ca = mids
        stack += [(a, ab, ca), (ab, b, bc), (ca, bc, c), (ab, bc, ca)]
    return np.array(P), np.array(out, dtype=np.int64), np.array(uv), np.array(light)


def _emit(chunks, mid, P, T, tri_s, uv, light, raw=False):
    """Chunks of 240 road units (painter's sort granularity), or one per
    distinct key when raw."""
    bucket = tri_s.astype(np.int64) if raw else np.floor(tri_s / 240).astype(int)
    for bk in np.unique(bucket):
        sel = T[bucket == bk]
        used = np.unique(sel)
        remap = -np.ones(len(P), dtype=np.int64)
        remap[used] = np.arange(len(used))
        cp = P[used]
        cen = (cp.min(0) + cp.max(0)) / 2
        chunks.append(dict(mat=mid, s=0.0 if raw else float(bk * 240 + 120), cen=cen,
                           rad=float(np.linalg.norm(cp - cen, axis=1).max()),
                           P=cp, uv=uv[used], light=light[used], T=remap[sel]))


def _area(P, T):
    a = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
    return float(np.linalg.norm(a, axis=1).sum() / 2)


def _mirror(p):
    q = p.copy()
    q[:, 0] *= -1
    return q


def road_path(spec, parts):
    c, left, right = _road_path(spec, parts)
    if spec.reverse:
        c, left, right = c[::-1].copy(), right[::-1].copy(), left[::-1].copy()
    return c, left, right


def _road_path(spec, parts):
    if spec.axis:
        return axis_road(spec, parts)
    if spec.per is None:
        return trace_road(spec, parts)
    road = [p for p in parts if spec.road in p['name']][0]
    P = _mirror(road['pos'])
    per, deck = spec.per, spec.deck
    S = P[:len(P) // per * per].reshape(-1, per, 3)[:, :deck]
    c = S.mean(1)
    left, right = S[:, 0], S[:, -1]
    return c, left, right


def trace_road(spec, parts, step=0.5):
    """Follows the deck of the road mesh from the entry socket to the exit
    socket (through spec.via). Off the deck (gaps, open-water links) the line
    flies straight at the next waypoint. Returns centre, left, right edges."""
    socks, track = sockets(spec.sid)
    roads = [p for p in parts if spec.road in p['name']]
    pts = []
    for p in roads:
        P = _mirror(p['pos'])
        T = p['tri']
        a, b, c = P[T[:, 0]], P[T[:, 1]], P[T[:, 2]]
        n = np.cross(b - a, c - a)
        n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
        T = T[np.abs(n[:, 1]) > 0.35]  # deck faces (either winding)
        if len(T):
            pts.append(splat_points(P, T, 0.25))
    Q = np.vstack(pts)
    if len(Q) > 60000:
        Q = Q[np.random.default_rng(3).choice(len(Q), 60000, replace=False)]
    qtree = cKDTree(Q)
    wps = [socks[track['entry_socket']]] + [socks[v] for v in spec.via] + [socks[track['exit_socket']]]
    ride = 2.6  # sockets sit about a ride height above the deck

    def deck_below(x):
        m = np.hypot(Q[:, 0] - x[0], Q[:, 2] - x[2]) < 2.0
        m &= (Q[:, 1] < x[1] + 1.0) & (Q[:, 1] > x[1] - 8)
        if not m.any():
            return x - np.array([0, ride, 0])
        return np.array([x[0], Q[m, 1].max(), x[2]])

    if spec.spline:
        C, left, right = spline_road(spec, [deck_below(w) for w in wps])
        if spec.drape:
            C = _drape(C, Q, qtree)
            T = np.gradient(C, axis=0)
            th = np.arctan2(T[:, 0], T[:, 2])
            R = np.stack([np.cos(th), np.zeros_like(th), -np.sin(th)], 1)
            h = spec.width or 6.0
            left, right = C - h * R, C + h * R
        return C, left, right
    if spec.ring:
        return ring_road(spec, Q, [deck_below(w) for w in wps], socks[spec.ring])
    p = deck_below(wps[0])
    d = wps[1] - wps[0]
    d[1] = 0
    d /= np.linalg.norm(d)
    wmax = 3.0 * (spec.width or 4.0)
    C, H, B = [p.copy()], [spec.width or 4.0], [0.0]
    wi = 1
    for _ in range(4000):
        tgt = wps[wi]
        last = wi == len(wps) - 1
        hz = np.hypot(*(tgt - p)[[0, 2]])
        if not last and (hz < 5.0 or ((tgt - p) @ d < 0 and hz < 9.0)):
            wi += 1
            continue
        if last and hz < step * 1.5:
            break
        to_e = tgt - p
        to_e[1] = 0
        if last and np.linalg.norm(tgt - p) < 14 and (to_e / (np.linalg.norm(to_e) + 1e-9)) @ d > 0.94:
            # The road ends at / points to the exit: fly straight out.
            n = int(np.linalg.norm(to_e) / step)
            for i in range(1, n + 1):
                q = p + (tgt - np.array([0, ride, 0]) - p) * (i / n)
                C.append(q)
                H.append(H[-1])
                B.append(B[-1] * (1 - i / n))
            break
        g = p + d * step
        nrm = np.array([d[2], 0, -d[0]]) / (np.hypot(d[0], d[2]) + 1e-9)
        idx = np.array(qtree.query_ball_point(g, wmax + step), dtype=int)
        Qn = Q[idx] if len(idx) else np.zeros((0, 3))
        q = Qn - g
        along = q @ d
        lat = q @ nrm
        m = (np.abs(along) < step * 0.75) & (np.abs(lat) < wmax) & (np.abs(q[:, 1]) < 2.5)
        to_t = tgt - p
        to_t[1] = 0
        to_t /= np.linalg.norm(to_t) + 1e-9
        if m.sum() > 6:
            lm = lat[m]
            cl = (lm.min() + lm.max()) / 2
            new = g + nrm * cl
            mid = np.abs(lm - cl) < 1.0
            new[1] = Qn[m][mid, 1].mean() if mid.any() else Qn[m, 1].mean()
            half = (lm.max() - lm.min()) / 2
            A = np.c_[np.ones(m.sum()), lm]
            slope = np.linalg.lstsq(A, Qn[m, 1], rcond=None)[0][1]
            bias = 0.06
        else:
            new = p + to_t * step
            # glide to the next deck / waypoint height
            new[1] = p[1] + np.clip((tgt[1] - ride - p[1]) * 0.08, -0.4, 0.4)
            half, slope, bias = H[-1], 0.0, 0.5
        nd = new - p
        nd[1] = 0
        nd /= np.linalg.norm(nd) + 1e-9
        d = d * 0.5 + nd * 0.5 + to_t * bias
        d[1] = 0
        d /= np.linalg.norm(d)
        p = new
        C.append(p.copy())
        H.append(spec.width or half)
        B.append(math.atan(slope))
    C = np.array(C)
    C[-1] = C[-1]
    H = ndimage.median_filter(np.array(H), 9, mode='nearest')
    B = ndimage.gaussian_filter1d(np.array(B), 3, mode='nearest')
    T = np.gradient(C, axis=0)
    th = np.arctan2(T[:, 0], T[:, 2])
    Rh = np.stack([np.cos(th), np.zeros_like(th), -np.sin(th)], 1)
    up = np.array([0, 1.0, 0])
    R = np.cos(B)[:, None] * Rh + np.sin(B)[:, None] * up
    return C, C - H[:, None] * R, C + H[:, None] * R


def _drape(C, Q, qtree, r=2.5, up=3.0, down=6.0):
    """Lays a spline (drawn between socket heights) onto the real deck: a
    multi-tier road rises and falls between its sockets, and a straight
    spline ran inside the deck (gorge lane 12 wide, 6 of headroom)."""
    Y = C[:, 1].copy()
    got = np.zeros(len(C), dtype=bool)
    for i, c in enumerate(C):
        idx = qtree.query_ball_point(c, r + down)
        if not idx:
            continue
        q = Q[idx]
        m = (np.hypot(q[:, 0] - c[0], q[:, 2] - c[2]) < r) & (q[:, 1] < c[1] + up) & (q[:, 1] > c[1] - down)
        if m.any():
            Y[i] = q[m, 1].max()
            got[i] = True
    # Off the deck (jumps, gaps) keep the spline's own height: carry the
    # deck offset, fading out over ~10 units, not absolute heights.
    off = np.where(got, Y - C[:, 1], 0.0)
    w = ndimage.gaussian_filter1d(got.astype(float), 20, mode='nearest')
    off = ndimage.gaussian_filter1d(off, 20, mode='nearest') / np.maximum(w, 1e-3) * np.minimum(1, w * 3)
    out = C.copy()
    out[:, 1] = C[:, 1] + np.where(got, Y - C[:, 1], off)
    out[:, 1] = ndimage.gaussian_filter1d(out[:, 1], 12, mode='nearest')
    print(f'  drape: on deck {got.mean():.0%}, shift {np.abs(out[:, 1] - C[:, 1]).max():.1f}')
    return out


def ring_road(spec, Q, W, centre):
    """Ring / spiral road: sweep by angle around centre through the
    waypoints W (entry, via..., exit) in their order."""
    W = np.array(W)
    ang = np.arctan2(W[:, 2] - centre[2], W[:, 0] - centre[0])
    rad = np.hypot(W[:, 0] - centre[0], W[:, 2] - centre[2])
    d1 = (ang[1] - ang[0] + np.pi) % (2 * np.pi) - np.pi
    sign = 1.0 if d1 > 0 else -1.0
    un = [ang[0]]
    for a in ang[1:]:
        un.append(un[-1] + sign * ((sign * (a - un[-1])) % (2 * np.pi)))
    un = np.array(un)
    qa = np.arctan2(Q[:, 2] - centre[2], Q[:, 0] - centre[0])
    qr = np.hypot(Q[:, 0] - centre[0], Q[:, 2] - centre[2])
    # Deck radius band (the ring itself, not the links to the sockets).
    rmed = np.median(qr)
    C, L, R = [], [], []
    a0, a1 = un[0], un[-1]
    n = int(abs(a1 - a0) * rmed / 0.5)
    y_prev = None
    for i in range(n + 1):
        a = a0 + (a1 - a0) * i / n
        ye = np.interp(a * sign, un * sign, W[:, 1])
        if y_prev is not None:
            ye = 0.5 * ye + 0.5 * y_prev
        da = (qa - a + np.pi) % (2 * np.pi) - np.pi
        m = (np.abs(da) * qr < 0.6) & (np.abs(Q[:, 1] - ye) < 4.0)
        if m.sum() < 6:
            continue
        r_in, r_out = np.percentile(qr[m], 2), np.percentile(qr[m], 98)
        rc = (r_in + r_out) / 2
        yc = Q[m, 1][np.abs(qr[m] - rc) < 1.0].mean() if (np.abs(qr[m] - rc) < 1.0).any() else Q[m, 1].mean()
        A = np.c_[np.ones(m.sum()), qr[m]]
        slope = np.linalg.lstsq(A, Q[m, 1], rcond=None)[0][1]
        y_prev = yc
        u = np.array([np.cos(a), 0, np.sin(a)])
        cc = np.array([centre[0], 0, centre[2]]) + u * rc
        cc[1] = yc
        hw = (r_out - r_in) / 2
        C.append(cc)
        L.append(cc - u * hw - np.array([0, slope * hw, 0]))
        R.append(cc + u * hw + np.array([0, slope * hw, 0]))
    C, L, R = np.array(C), np.array(L), np.array(R)
    # Rings are authored as circles / ellipses: fit radius (and height) with
    # low harmonics in angle; edge noise from bridges and coral goes away.
    phi = np.arctan2(C[:, 2] - centre[2], C[:, 0] - centre[0])
    phi = np.unwrap(phi)
    rr = np.hypot(C[:, 0] - centre[0], C[:, 2] - centre[2])
    t = (phi - phi.mean()) / (np.ptp(phi) + 1e-9)  # spirals: radius trends with angle
    A = np.c_[np.ones_like(phi), np.cos(phi), np.sin(phi), np.cos(2 * phi), np.sin(2 * phi)]
    if np.ptp(phi) > 2 * np.pi:
        A = np.c_[A, t, t * t]
    rr = A @ np.linalg.lstsq(A, rr, rcond=None)[0]
    yy = ndimage.gaussian_filter1d(C[:, 1], 10, mode='nearest')
    dr0 = (R - L) / (np.linalg.norm(R - L, axis=1, keepdims=True) + 1e-9)
    dr0 = ndimage.gaussian_filter1d(dr0, 10, axis=0, mode='nearest')
    C = np.c_[centre[0] + rr * np.cos(phi), yy, centre[2] + rr * np.sin(phi)]
    hw0 = np.linalg.norm(R - L, axis=1) / 2
    L, R = C - dr0 * hw0[:, None], C + dr0 * hw0[:, None]
    hw = np.median(np.linalg.norm(R - L, axis=1)) / 2
    if spec.width:
        hw = spec.width
    # Constant designer width; keep the measured bank.
    dr = (R - L) / (np.linalg.norm(R - L, axis=1, keepdims=True) + 1e-9)
    L, R = C - dr * hw, C + dr * hw
    # Links from the entry socket and to the exit socket when they sit off
    # the ring: smooth tangent blends (Catmull-Rom through socket and ring).
    out = []
    if not spec.links:
        pass
    elif np.linalg.norm(W[0] - C[0]) > 2.0:
        out.append(('in', W[0]))
    if spec.links and np.linalg.norm(W[-1] - C[-1]) > 2.0:
        out.append(('out', W[-1]))
    for kind, w in out:
        if kind == 'in':  # noqa: SIM114
            k = max(1, int(len(C) * 0.08))
            ctrl = np.array([w + (w - C[k]) * 0.5, w, C[k], C[2 * k]])
            seg = _catmull(ctrl, 0.5)
            C = np.vstack([seg[:-1], C[k:]])
            L = np.vstack([seg[:-1] - (R[k] - C[0]) * 0 - dr[k] * hw, L[k:]])
            R = np.vstack([seg[:-1] + dr[k] * hw, R[k:]])
        else:
            k = max(1, int(len(C) * 0.08))
            ctrl = np.array([C[-1 - 2 * k], C[-1 - k], w, w + (w - C[-1 - k]) * 0.5])
            seg = _catmull(ctrl, 0.5)
            C = np.vstack([C[:-k], seg[1:]])
            L = np.vstack([L[:-k], seg[1:] - dr[-k] * hw])
            R = np.vstack([R[:-k], seg[1:] + dr[-k] * hw])
    # Smooth the joins (samples are 0.5 model units apart).
    C = ndimage.gaussian_filter1d(C, 6, axis=0, mode='nearest')
    L = ndimage.gaussian_filter1d(L, 6, axis=0, mode='nearest')
    R = ndimage.gaussian_filter1d(R, 6, axis=0, mode='nearest')
    return C, L, R


def _catmull(P, step):
    """Points on the Catmull-Rom segment P[1] -> P[2]."""
    p0, p1, p2, p3 = P
    n = max(4, int(np.linalg.norm(p2 - p1) / step))
    t = (np.arange(n + 1) / n)[:, None]
    return 0.5 * (2 * p1 + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t +
                  (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3)


def axis_road(spec, parts):
    """Centre line of a floor (seabed / avenue) along a main axis."""
    F = np.vstack([_mirror(p['pos']) for p in parts if spec.road in p['name']])
    ax = {'x': (0, 1.0), '-x': (0, -1.0), 'z': (2, 1.0), '-z': (2, -1.0)}[spec.axis]
    lat_i = 2 if ax[0] == 0 else 0
    a = F[:, ax[0]] * ax[1]
    lo, hi = np.percentile(a, 1), np.percentile(a, 99)
    n = 80
    edges = np.linspace(lo, hi, n + 1)
    C = []
    for i in range(n):
        m = (a >= edges[i]) & (a < edges[i + 1])
        if m.sum() < 4:
            continue
        lat = F[m, lat_i]
        c = np.zeros(3)
        c[ax[0]] = (edges[i] + edges[i + 1]) / 2 * ax[1]
        if spec.floor is not None:
            # Centre of the bed: the low vertices of this slice only.
            low = F[m, 1] < np.percentile(F[m, 1], spec.floor + 10)
            lat = F[m][low, lat_i]
        c[lat_i] = (np.percentile(lat, 10) + np.percentile(lat, 90)) / 2
        c[1] = np.median(F[m, 1]) if spec.floor is None else np.percentile(F[m, 1], spec.floor)
        C.append(c)
    C = np.array(C)
    C[:, lat_i] = ndimage.gaussian_filter1d(C[:, lat_i], 4, mode='nearest')
    C[:, 1] = ndimage.gaussian_filter1d(C[:, 1], 4, mode='nearest')
    # densify (resample works on any spacing)
    T = np.gradient(C, axis=0)
    th = np.arctan2(T[:, 0], T[:, 2])
    R = np.stack([np.cos(th), np.zeros_like(th), -np.sin(th)], 1)
    h = spec.width or 6.0
    return C, C - h * R, C + h * R


def spline_road(spec, W):
    """Catmull-Rom centre line through deck-height waypoints W."""
    W = np.array(W)
    if spec.sway != 1.0 and len(W) > 2:
        a, b = W[0], W[-1]
        ab = (b - a) / np.linalg.norm(b - a)
        for i in range(1, len(W) - 1):
            q = W[i] - a
            on = a + ab * (q @ ab)
            off = W[i] - on
            off[1] = 0
            W[i] = W[i] - off * (1 - spec.sway)
    P = np.vstack([2 * W[0] - W[1], W, 2 * W[-1] - W[-2]])
    C = []
    for i in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[i - 1], P[i], P[i + 1], P[i + 2]
        n = max(4, int(np.linalg.norm(p2 - p1) / 0.5))
        for t in np.arange(n) / n:
            C.append(0.5 * (2 * p1 + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t +
                            (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    C.append(W[-1])
    C = np.array(C)
    T = np.gradient(C, axis=0)
    th = np.arctan2(T[:, 0], T[:, 2])
    R = np.stack([np.cos(th), np.zeros_like(th), -np.sin(th)], 1)
    h = spec.width or 6.0
    return C, C - h * R, C + h * R


def _relax(C, min_r, half):
    """Smooth the route where it turns tighter than min_r, never leaving
    the deck (deviation <= 90% of the local half-width) or moving the ends."""
    C0 = C.copy()
    lim = np.maximum(half * 0.9, 160.0)
    for _ in range(3000):
        T = np.gradient(C[:, [0, 2]], axis=0)
        th = np.unwrap(np.arctan2(T[:, 0], T[:, 1]))
        seg = np.maximum(np.linalg.norm(T, axis=1), 1e-6)
        kap = np.abs(np.gradient(th)) / seg
        bad = kap > 1.0 / min_r
        bad[:3] = bad[-3:] = False
        if not bad.any():
            break
        m = ndimage.binary_dilation(bad, iterations=6)
        m[:2] = m[-2:] = False
        lap = np.zeros_like(C)
        lap[1:-1] = (C[:-2] + C[2:]) / 2 - C[1:-1]
        C[m, 0] += 0.5 * lap[m, 0]
        C[m, 2] += 0.5 * lap[m, 2]
        dv = C[:, [0, 2]] - C0[:, [0, 2]]
        dn = np.linalg.norm(dv, axis=1)
        over = dn > lim
        C[over, 0] = C0[over, 0] + dv[over, 0] / dn[over] * lim[over]
        C[over, 2] = C0[over, 2] + dv[over, 1] / dn[over] * lim[over]
    C[:, 1] = ndimage.gaussian_filter1d(C[:, 1], 2.0, mode='nearest')
    # Dives (waterfall drops) no steeper than ~31 degrees.
    for _ in range(200):
        sl = np.abs(np.gradient(C[:, 1])) / np.maximum(np.linalg.norm(np.gradient(C[:, [0, 2]], axis=0), axis=1), 1e-6)
        if sl.max() <= 0.6:
            break
        m = ndimage.binary_dilation(sl > 0.6, iterations=20)
        m[:2] = m[-2:] = False
        y = ndimage.gaussian_filter1d(C[:, 1], 8.0, mode='nearest')
        C[m, 1] = y[m]
    return C


def resample(c, left, right, k, min_r=None):
    """Road samples every ROW world units: centre, heading, bank, half-width."""
    seg = np.linalg.norm(np.diff(c, axis=0), axis=1) * k
    s = np.r_[0, np.cumsum(seg)]
    L = s[-1]
    n = int(L // ROW) + 1
    ss = np.arange(n) * ROW

    def interp(a):
        return np.stack([np.interp(ss, s, a[:, j]) for j in range(3)], 1)

    C, Lf, Rt = interp(c * k), interp(left * k), interp(right * k)
    C = ndimage.gaussian_filter1d(C, 1.5, axis=0, mode='nearest')
    if min_r:
        Cr = _relax(C.copy(), min_r, np.linalg.norm(Rt - Lf, axis=1) / 2)
        # Road edges move with the route (else the measured bank is wrong).
        Lf, Rt, C = Lf + (Cr - C), Rt + (Cr - C), Cr
    # Smoothing pulls the end samples inward: re-sample at true arc length so
    # course distance and world distance agree right up to the mouths.
    s2 = np.r_[0, np.cumsum(np.linalg.norm(np.diff(C, axis=0), axis=1))]
    n2 = int(s2[-1] // ROW) + 1
    ss = np.arange(n2) * ROW
    idx = np.interp(ss, s2, np.arange(len(C)))
    ii = np.arange(len(C))
    C = np.stack([np.interp(idx, ii, C[:, j]) for j in range(3)], 1)
    Lf = np.stack([np.interp(idx, ii, Lf[:, j]) for j in range(3)], 1)
    Rt = np.stack([np.interp(idx, ii, Rt[:, j]) for j in range(3)], 1)
    T = np.gradient(C, axis=0)
    th = np.unwrap(np.arctan2(T[:, 0], T[:, 2]))
    th = ndimage.gaussian_filter1d(th, 1.5, mode='nearest')
    Rh = np.stack([np.cos(th), np.zeros_like(th), -np.sin(th)], 1)
    d = Rt - Lf
    if (np.einsum('ij,ij->i', d, Rh)).mean() < 0:
        d = -d
    bank = np.arctan2(d[:, 1], np.einsum('ij,ij->i', d, Rh))
    bank = ndimage.gaussian_filter1d(bank, 8.0, mode='nearest')  # designer banks are smooth; measured ones wobble
    half = np.linalg.norm(d, axis=1) / 2
    return ss, C, th, bank, half


def frame(th, b):
    Rh = np.stack([np.cos(th), np.zeros_like(th), -np.sin(th)], -1)
    up = np.array([0.0, 1.0, 0.0])
    Rp = np.cos(b)[..., None] * Rh + np.sin(b)[..., None] * up
    Up = np.cos(b)[..., None] * up - np.sin(b)[..., None] * Rh
    return Rp, Up


def splat_points(P, T, step):
    a, b, c = P[T[:, 0]], P[T[:, 1]], P[T[:, 2]]
    area = 0.5 * np.linalg.norm(np.cross(b - a, c - a), axis=1)
    edge = np.maximum.reduce([np.linalg.norm(b - a, axis=1), np.linalg.norm(c - b, axis=1), np.linalg.norm(a - c, axis=1)])
    n = np.clip(np.ceil(np.maximum(area / (step * 0.35) ** 2, edge / (step * 0.4))), 3, 6000).astype(int)
    idx = np.repeat(np.arange(len(T)), n)
    r1 = np.random.default_rng(7).random(len(idx))
    r2 = np.random.default_rng(9).random(len(idx))
    s = np.sqrt(r1)
    pts = a[idx] * (1 - s)[:, None] + b[idx] * (s * (1 - r2))[:, None] + c[idx] * (s * r2)[:, None]
    return np.vstack([pts, a, b, c])


def build(spec, route=None):
    if spec.follow_line and route is None:
        # Pass 1 finds the open racing line; pass 2 routes the road along it
        # so the hull does not slalom +-200 sideways in the road frame (the
        # needle's gate-to-gate route zigzagged around a straight line).
        return build(spec, route=build(spec, route='probe'))
    path = os.path.join(LEGACY_DIR, spec.src) if spec.src else os.path.join(V3_DIR, f'structure_{spec.sid}.glb')
    parts = load_glb(path)
    parts = [p for p in parts if not any(k in p['name'] for k in DROP + tuple(spec.drop))]
    k = spec.k
    if isinstance(route, tuple):
        c, left, right = route
    else:
        c, left, right = road_path(spec, parts)
    ss, C, th, bank, half = resample(c, left, right, k, spec.min_r)
    if spec.spline:
        # Socket splines ride flat landings: no measured bank (steep drops
        # made the edge-based measure meaningless).
        bank = np.zeros_like(bank)
    slope = np.gradient(C[:, 1]) / ROW
    print(f'  {spec.name}: max slope {np.abs(slope).max():.2f} at s={ss[np.abs(slope).argmax()]:.0f}')
    # Piece-local frame: entry centre at origin, entry heading +Z.
    o, th0 = C[0].copy(), th[0]
    cs, sn = math.cos(-th0), math.sin(-th0)

    def to_local(Q):
        q = Q - o
        x = q[:, 0] * cs + q[:, 2] * sn
        z = -q[:, 0] * sn + q[:, 2] * cs
        return np.c_[x, q[:, 1], z]

    # Heading convention atan2(tx, tz): rotating world by -th0 about Y.
    def rot(Q):
        return to_local(Q)

    C = rot(C)
    th = th - th0
    L = float(ss[-1])
    Rp, Up = frame(th, bank)

    # Mouths: capsules along the approach (behind the entry) and departure
    # (beyond the exit) lines, wide enough for the lane and the camera.
    rad = float(half.max() + spec.lane_margin + 70)
    ends = []
    for i, sign in ((0, -1.0), (len(C) - 1, 1.0)):
        t = np.array([math.sin(th[i]), 0.0, math.cos(th[i])])
        ends.append((C[i] + np.array([0, 60.0, 0]), t * sign))

    def in_mouth(Q):
        out = np.zeros(len(Q), dtype=bool)
        for a, d in ends:
            q = Q - a
            along = q @ d
            perp = np.linalg.norm(q - along[:, None] * d[None, :], axis=1)
            out |= (along > -spec.mouth_in) & (along < spec.mouth * k) & (perp < rad)
        return out

    # ---------------------------------------------------- render geometry
    mats, chunks = [], []
    tree = cKDTree(C)
    solid = []
    solid_names = []
    gates = {}
    for p in parts:
        P = rot(_mirror(p['pos']) * k)
        N = _mirror(p['nrm'])
        Nl = to_local(N + o) - to_local(o[None, :])  # rotation only
        T = p['tri'][:, ::-1]  # mirrored: keep winding
        nm, mat = p['name'], p['mat']
        if spec.road not in nm and spec.mouth > 0:
            T = T[~in_mouth(P[T].mean(1))]
            if len(T) == 0:
                continue
        ghost = is_ghost(nm, spec)
        additive = p['blend']
        if not additive and not ghost:
            solid.append((P, T))
            solid_names.append(nm)
        if ghost and ('Ring' in nm or 'Gate' in nm) and not additive:
            key = nm.split('_Ring')[0]
            gates.setdefault(key, []).append(P)
        # Optional decimation (dense torus rings).
        tgt = next((v for kk, v in spec.tris.items() if kk in nm), None)
        uv = p['uv']
        if tgt and len(T) > tgt:
            # Weld first: on unwelded meshes (every face its own vertices)
            # the simplifier ate ~85% of the ruins' surface. Never accept a
            # reduction that loses visible area.
            q = np.round(P / 1e-4).astype(np.int64)
            uq, inv = np.unique(q, axis=0, return_inverse=True)
            inv = inv.ravel()
            Pw = np.zeros((len(uq), 3))
            Pw[inv] = P
            P2, T2 = fast_simplification.simplify(Pw.astype(np.float32), inv[T].astype(np.int32),
                                                  target_reduction=1 - tgt / len(T), agg=7)
            if _area(P2, T2) >= 0.95 * _area(P, T):
                _, idx = cKDTree(P).query(P2)
                uv, Nl = uv[idx], Nl[idx]
                P, T = P2.astype(np.float64), T2.astype(np.int64)
                # Nearest-vertex UVs smear into zigzag stripes on decimated
                # rock: project the texture from position instead (planar on
                # each vertex's dominant normal axis).
                ax = np.abs(Nl).argmax(1)
                ua = np.where(ax == 0, P[:, 2], P[:, 0])
                va = np.where(ax == 1, P[:, 2], P[:, 1])
                uv = np.c_[ua, va] / 200.0
            else:
                print(f'  keep full detail: {nm} (reduction would lose surface)')
        lam = np.clip(Nl @ SUN, 0, 1)
        sky = 0.5 + 0.18 * Nl[:, 1]
        light = np.clip(sky + 0.55 * lam, 0.35, 1.25)
        cent = P[T].mean(1)
        dist, jn = tree.query(cent)
        tri_s = ss[jn]
        xf = np.zeros(len(T), dtype=int)
        if any(k in nm for k in spec.shell) and not additive:
            # Face every shell triangle toward the road, cull the far side
            # (flag 8); walls well away from the road are backdrop (16).
            nrm = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
            away = np.einsum('ij,ij->i', nrm, C[jn] - cent) < 0
            T = T.copy()
            T[away] = T[away][:, ::-1]
            xf[:] = 8
            # Backdrop = the cave around everything: not at the road (arches,
            # pillars) and not the core the road winds around (a central
            # column within the road's height range).
            axis = C[:, [0, 2]].mean(0)
            rr = np.linalg.norm(C[:, [0, 2]] - axis, axis=1)
            rt = np.linalg.norm(cent[:, [0, 2]] - axis, axis=1)
            core = (rt < rr.min() - 60) & (cent[:, 1] > C[:, 1].min() - 60) & (cent[:, 1] < C[:, 1].max() + 300)
            xf[(dist > SHELL_NEAR) & ~core] |= 16
        for f in np.unique(xf):
            key_mid = next((i for i, m in enumerate(mats) if m['mat'] == mat and m['blend'] == p['blend']
                            and m.get('xflags', 0) == f), -1)
            if key_mid < 0:
                mats.append(dict(p, xflags=int(f)))
                key_mid = len(mats) - 1
            if f == 8:
                # Cave rock right at the road: small triangles in small 3D
                # cells, so the painter's sort orders it against the road.
                P2, T2, uv2, l2 = _subdivide(P, T[xf == f], uv, light, 110.0)
                cell = np.floor(P2[T2].mean(1) / 170.0).astype(np.int64)
                ck = (cell[:, 0] * 73856093) ^ (cell[:, 1] * 19349663) ^ (cell[:, 2] * 83492791)
                _emit(chunks, key_mid, P2, T2, ck.astype(np.float64), uv2, l2, raw=True)
            else:
                _emit(chunks, key_mid, P, T[xf == f], tri_s[xf == f], uv, light)

    # ------------------------------------------------- collision (road frame)
    allP = np.vstack([P for P, _ in solid])
    pts = np.vstack([splat_points(P, T, CELL) for P, T in solid])
    lo = allP.min(0) - 3 * CELL
    dims = np.ceil((allP.max(0) + 3 * CELL - lo) / CELL).astype(int) + 1
    occ = np.zeros(dims, dtype=bool)
    ij = np.floor((pts - lo) / CELL).astype(int)
    occ[ij[:, 0], ij[:, 1], ij[:, 2]] = True
    occ = ndimage.binary_dilation(occ, iterations=1)
    if spec.fill_below:
        # Terrain sheets (no underside): water under the lowest rock of each
        # column is ground, else the race threads beneath a bumpy bed.
        occ |= np.cumsum(occ, axis=1) == 0

    umax = float(half.max() + spec.lane_margin + 3 * CELL)
    u0 = -math.ceil(umax / CELL) * CELL
    nu = int(round(-2 * u0 / CELL))
    nv = int(math.ceil(L / CELL)) + 1
    nw = int(GRID_TOP / CELL)
    us = u0 + (np.arange(nu) + 0.5) * CELL
    vs = (np.arange(nv) + 0.5) * CELL
    ws = (np.arange(nw) + 0.5) * CELL
    fi = np.clip(vs / ROW, 0, len(ss) - 1.001)
    i0 = fi.astype(int)
    t = (fi - i0)[:, None]
    Cv = C[i0] * (1 - t) + C[i0 + 1] * t
    thv = th[i0] * (1 - t[:, 0]) + th[i0 + 1] * t[:, 0]
    bv = bank[i0] * (1 - t[:, 0]) + bank[i0 + 1] * t[:, 0]
    Rv, Uv = frame(thv, bv)
    W = (Cv[:, None, None, :] + us[None, :, None, None] * Rv[:, None, None, :] +
         ws[None, None, :, None] * Uv[:, None, None, :])
    ijk = np.floor((W - lo) / CELL).astype(int)
    inside = np.all((ijk >= 0) & (ijk < dims), axis=-1)
    hit = np.zeros(inside.shape, dtype=bool)
    q = ijk[inside]
    hit[inside] = occ[q[:, 0], q[:, 1], q[:, 2]]
    solid_vuw = hit  # (nv, nu, nw)
    # The lane: the road deck plus a margin; beyond it is out of bounds.
    halfv = np.interp(vs, ss, half) + spec.lane_margin
    oob = np.abs(us)[None, :] > halfv[:, None]
    wall = solid_vuw | oob[:, :, None]
    wall[:, :, 0] = True
    lab, _ = ndimage.label(~wall)
    band = np.abs(us) < 60
    seeds = set(np.unique(lab[0, band, 3:12])) | set(np.unique(lab[-1, band, 3:12]))
    seeds.discard(0)
    free = np.isin(lab, list(seeds))
    solid_grid = ~free  # (nv, nu, nw)

    # Lane rows every ROW: lineU, lineW, laneL, laneR, floor, ceil.
    # The racing line runs through the most open water near the deck (max
    # clearance, biased to the road centre and a 60-90 ride height).
    clear = ndimage.distance_transform_edt(free) * CELL
    n = int(math.ceil(L / ROW)) + 1
    rows = np.zeros((n, 6))
    UU, WW = np.meshgrid(us, ws, indexing='ij')
    pref = -0.12 * np.abs(UU) - 0.4 * np.abs(WW - 75)
    # Racing line: best continuous path through free water (Viterbi over the
    # (u, w) cells of each row, one cell of sideways / vertical travel per
    # row). Picking each row's best cell independently flipped between
    # passages around a pier and smoothing then ran the line through it.
    S = np.zeros((n, nu, nw))
    for i in range(n):
        iv = min(nv - 1, int(i * ROW / CELL))
        cl = clear[iv]
        # Open water first (narrow slots are heavily penalised), then the
        # road centre and a 60-90 ride height.
        sc = np.minimum(cl, 120) - 3.0 * np.maximum(0, spec.clear - cl) + pref
        sc[WW > 200] -= 1e3
        sc[~free[iv]] = -1e9
        S[i] = sc
    acc = S[0].copy()
    back = np.zeros((n, nu, nw, 2), dtype=np.int8)
    for i in range(1, n):
        best_v = np.full((nu, nw), -np.inf)
        arg = np.zeros((nu, nw, 2), dtype=np.int8)
        for du in (-1, 0, 1):
            for dw in (-1, 0, 1):
                sh = np.full((nu, nw), -np.inf)
                us0, us1 = max(0, du), nu + min(0, du)
                ws0, ws1 = max(0, dw), nw + min(0, dw)
                sh[us0:us1, ws0:ws1] = acc[us0 - du:us1 - du, ws0 - dw:ws1 - dw]
                sh -= 2.0 * (abs(du) + abs(dw))  # prefer a calm line
                m = sh > best_v
                best_v[m] = sh[m]
                arg[m] = (du, dw)
        acc = best_v + S[i]
        back[i] = arg
    iu, iw = np.unravel_index(np.argmax(acc), acc.shape)
    path = np.zeros((n, 2), dtype=int)
    for i in range(n - 1, -1, -1):
        path[i] = iu, iw
        du, dw = back[i, iu, iw]
        iu, iw = iu - du, iw - dw
    raw = np.c_[us[path[:, 0]], ws[path[:, 1]]]
    # Elastic band: smooth hard while staying inside the open corridor around
    # the path (each row's free span at the path cell, less a margin), so the
    # line drifts toward a gap early instead of swerving at it.
    safe = clear >= spec.clear
    lo = np.zeros((n, 2))
    hi = np.zeros((n, 2))
    for i in range(n):
        iv = min(nv - 1, int(i * ROW / CELL))
        iu0, iw0 = path[i]
        row = free[iv, :, iw0]
        l = r = iu0
        while l > 0 and row[l - 1]:
            l -= 1
        while r < nu - 1 and row[r + 1]:
            r += 1
        col = free[iv, iu0, :]
        b0 = t0 = iw0
        while b0 > 0 and col[b0 - 1]:
            b0 -= 1
        while t0 < nw - 1 and col[t0 + 1]:
            t0 += 1
        for j, (a, z, c) in enumerate(((us[l], us[r], raw[i, 0]), (ws[b0], ws[t0], raw[i, 1]))):
            m = 36.0
            lo[i, j] = min(c, a + m)
            hi[i, j] = max(c, z - m)
            if j == 0 and safe[iv, iu0, iw0]:
                # Sideways: stay in water 48+ clear in 3D - the row span
                # alone let the smoothed line cut past a spire's front face.
                srow = safe[iv, :, iw0]
                l2 = r2 = iu0
                while l2 > 0 and srow[l2 - 1]:
                    l2 -= 1
                while r2 < nu - 1 and srow[r2 + 1]:
                    r2 += 1
                lo[i, 0], hi[i, 0] = us[l2], us[r2]
            if j == 1:
                # Vertically, keep real headroom: the raw path may hug an
                # arch (chasm line 29 under a rock bridge).
                if z - a >= 88.0:
                    lo[i, j], hi[i, j] = a + 44.0, z - 44.0
                else:
                    lo[i, j] = hi[i, j] = (a + z) / 2
                if safe[iv, iu0, iw0]:
                    # ...and 48+ clear in 3D (a drop lip ahead / behind).
                    scol = safe[iv, iu0]
                    b2 = t2 = iw0
                    while b2 > 0 and scol[b2 - 1]:
                        b2 -= 1
                    while t2 < nw - 1 and scol[t2 + 1]:
                        t2 += 1
                    lo[i, 1] = max(lo[i, 1], ws[b2]) if ws[b2] <= hi[i, 1] else lo[i, 1]
                    hi[i, 1] = min(hi[i, 1], ws[t2]) if ws[t2] >= lo[i, 1] else hi[i, 1]
    best = raw.copy()
    for _ in range(400):
        best = np.c_[ndimage.gaussian_filter1d(best[:, 0], 2, mode='nearest'),
                     ndimage.gaussian_filter1d(best[:, 1], 2, mode='nearest')]
        best = np.clip(best, lo, hi)
    # Second pass: vertical bounds from the column the smoothed line really
    # uses (the raw path's column can have a higher ceiling).
    for _ in range(3):
        for i in range(n):
            iv = min(nv - 1, int(i * ROW / CELL))
            iu = int(np.argmin(np.abs(us - best[i, 0])))
            iw = int(np.clip(best[i, 1] / CELL, 0, nw - 1))
            cw = free[iv, iu]
            if not cw[iw]:
                continue
            b0 = t0 = iw
            while b0 > 0 and cw[b0 - 1]:
                b0 -= 1
            while t0 < nw - 1 and cw[t0 + 1]:
                t0 += 1
            a, z = ws[b0], ws[t0]
            if z - a >= 88.0:
                lo[i, 1], hi[i, 1] = max(lo[i, 1], a + 44.0), min(hi[i, 1], z - 44.0)
            else:
                lo[i, 1] = hi[i, 1] = (a + z) / 2
            if lo[i, 1] > hi[i, 1]:
                lo[i, 1] = hi[i, 1] = (a + z) / 2
        for _ in range(120):
            best[:, 1] = ndimage.gaussian_filter1d(best[:, 1], 2, mode='nearest')
            best = np.clip(best, lo, hi)
    for i in range(n):
        iv = min(nv - 1, int(i * ROW / CELL))
        col = free[iv]
        iu = int(np.clip(np.argmin(np.abs(us - best[i, 0])), 0, nu - 1))
        iw = int(np.clip(best[i, 1] / CELL, 1, nw - 1))
        span = col[:, iw]
        l = r = iu
        while l > 0 and span[l - 1]:
            l -= 1
        while r < nu - 1 and span[r + 1]:
            r += 1
        rows[i, 0], rows[i, 1] = best[i]
        rows[i, 2] = us[l] - CELL / 2
        rows[i, 3] = us[r] + CELL / 2
        cw = col[iu]
        b = t = iw
        while b > 0 and cw[b - 1]:
            b -= 1
        while t < nw - 1 and cw[t + 1]:
            t += 1
        rows[i, 4] = max(12.0, b * CELL)
        rows[i, 5] = (t + 1) * CELL

    # Designer boost rings -> (u, v, w, r) in the road frame.
    rings = []
    for pts_list in gates.values():
        Q = np.vstack(pts_list)
        cen = (Q.min(0) + Q.max(0)) / 2
        j = tree.query(cen)[1]
        d = cen - C[j]
        r = float(np.max(Q.max(0) - Q.min(0)) / 2)
        rings.append((float(d @ Rp[j]), float(ss[j]), float(d @ Up[j]), r * 0.8))
    rings.sort(key=lambda r: r[1])

    diag = os.environ.get('HRP_DIAG')
    if diag:
        lowm = (np.abs(us)[:, None] < 150) & (ws[None, :] < 160)
        prof = []
        for i2 in range(0, n, 10):
            iv2 = min(nv - 1, int(i2 * ROW / CELL))
            prof.append(f'{i2*ROW:.0f}:{rows[i2,4]:.0f}/{rows[i2,1]:.0f}/{rows[i2,5]:.0f}')
        print('  low-free/lineW ' + ' '.join(prof))
        cl_line = []
        for i2 in range(n):
            iv2 = min(nv - 1, int(i2 * ROW / CELL))
            iu2 = int(np.argmin(np.abs(us - rows[i2, 0])))
            iw2 = int(np.clip(rows[i2, 1] / CELL, 0, nw - 1))
            cl_line.append(clear[iv2, iu2, iw2])
        cl_line = np.array(cl_line)
        print('  line clearance <48 at: ' + ' '.join(f'{i2*ROW:.0f}:{cl_line[i2]:.0f}' for i2 in np.where(cl_line < 48)[0]))
        # Debug: which solid parts sit on the racing line at the given v.
        for v in (float(x) for x in diag.split(',')):
            i = min(n - 1, int(v / ROW))
            j = min(len(C) - 1, int(v / ROW))
            Rr, Ur = frame(th[j:j + 1], bank[j:j + 1])
            pt = C[j] + rows[i, 0] * Rr[0] + rows[i, 1] * Ur[0]
            print(f'  v{v:.0f} line u{rows[i,0]:.0f} w{rows[i,1]:.0f} lane {rows[i,2]:.0f}..{rows[i,3]:.0f} fl {rows[i,4]:.0f} ce {rows[i,5]:.0f}')
            iv = min(nv - 1, int(v / CELL))
            for kw in range(nw - 1, -1, -2):
                print('     |' + ''.join('#' if solid_vuw[iv, ku, kw] else ('.' if free[iv, ku, kw] else ':') for ku in range(nu)) + f'| w{ws[kw]:.0f}')
            for (P, T), nm in zip(solid, solid_names):
                d = np.linalg.norm(P - pt, axis=1)
                if d.min() < 160:
                    print(f'     {nm}: {int((d < 160).sum())} verts, nearest {d.min():.0f}')
    if route == 'probe':
        m = min(n, len(C))
        u = ndimage.gaussian_filter1d(rows[:m, 0], 5, mode='nearest')
        Pl = C[:m] + u[:, None] * Rp[:m]
        Pw = np.c_[Pl[:, 0] * cs - Pl[:, 2] * sn, Pl[:, 1], Pl[:, 0] * sn + Pl[:, 2] * cs] + o
        Rw = np.c_[Rp[:m, 0] * cs - Rp[:m, 2] * sn, Rp[:m, 1], Rp[:m, 0] * sn + Rp[:m, 2] * cs]
        hw = half[:m, None]
        print(f'  follow_line: line offset max {np.abs(u).max():.0f}')
        return Pw / k, (Pw - hw * Rw) / k, (Pw + hw * Rw) / k
    write_render(spec, mats, chunks)
    path = np.c_[C, th, bank]
    print(f'{spec.name:12s} len {L:6.0f} chunks {len(chunks):3d} tris {sum(len(ch["T"]) for ch in chunks):6d} '
          f'grid {nv}x{nu}x{nw} solid {solid_grid.mean():.2f} turn {math.degrees(th[-1]):.0f} '
          f'rise {C[-1, 1]:.0f} minR {1 / max(1e-6, np.abs(np.gradient(th)).max() / ROW):.0f} bank {math.degrees(bank.min()):.0f}..{math.degrees(bank.max()):.0f} gates {len(rings)}')
    bits = np.packbits(solid_grid.ravel())  # v-major, then u, then w
    import base64, zlib  # noqa: E401
    return dict(name=spec.name, length=float(L), u0=u0, nu=nu, nv=nv, nw=nw,
                bits=base64.b64encode(zlib.compress(bits.tobytes(), 9)).decode(),
                rows=rows, rings=rings, path=path)


def write_render(spec, mats, chunks):
    os.makedirs(OUT_DIR, exist_ok=True)
    blob = io.BytesIO()
    blob.write(b'HRP1')
    blob.write(struct.pack('<II', len(mats), len(chunks)))
    for mi, p in enumerate(mats):
        tex = p['tex']
        name = ''
        if tex is not None:
            img = np.clip(tex * p['base'][:3], 0, 1)
            if p['etex'] is not None:
                e = p['etex']
                if e.shape != img.shape:
                    e = np.asarray(Image.fromarray((e * 255).astype(np.uint8)).resize(img.shape[1::-1]), float) / 255
                img = np.clip(img + e * p['emis'], 0, 1)
            elif p['mat'].startswith('Emissive_'):
                img = np.clip(img + p['emis'] * 0.6, 0, 1)
            name = f'{spec.name}_m{mi}.png'
            Image.fromarray((img * 255).astype(np.uint8)).resize((TEX, TEX), Image.LANCZOS).save(
                os.path.join(OUT_DIR, name), optimize=True)
        flags = 0
        if p['blend']:
            flags |= 1
        if p['mat'].startswith('Emissive_') or p['blend']:
            flags |= 2
        if spec.road in p['name']:
            flags |= 4
        flags |= p.get('xflags', 0)
        scroll = next((v for kk, v in spec.vfx_scroll.items() if kk in p['name']), (0.0, 0.0))
        # Self-lit colour: the base hue lifted by the glow (adding and
        # clipping turned molten orange into yellow).
        col = np.clip(p['base'][:3] * 0.8 + (p['emis'] * 0.45 if p['mat'].startswith('Emissive_') else 0), 0, 1)
        nb = name.encode()
        blob.write(struct.pack('<B', len(nb)))
        blob.write(nb)
        gain = next((v for kk, v in spec.vfx_gain.items() if kk in p['name']), 1.0)
        blob.write(struct.pack('<B4fff', flags, *col, float(p['base'][3]) * gain, *scroll))
    for ch in chunks:
        P, T = ch['P'], ch['T']
        blob.write(struct.pack('<Iff3ffII', ch['mat'], ch['s'], 0.0, *ch['cen'], ch['rad'], len(P), len(T)))
        blob.write(np.clip(np.round(P * 4), -32767, 32767).astype('<i2').tobytes())
        blob.write((ch['uv'] * TEX).astype('<f4').tobytes())
        blob.write(np.clip(np.round(ch['light'] * 200), 0, 255).astype(np.uint8).tobytes())
        blob.write(T.astype('<u2').tobytes())
    data = gzip.compress(blob.getvalue(), 9)
    open(os.path.join(OUT_DIR, f'{spec.name}.bin.gz'), 'wb').write(data)
    print(f'  {spec.name}.bin.gz {len(data) // 1024} KB, {len(mats)} materials')


def build_all(names=()):
    return [build(s) for s in ROAD_PIECES if not names or s.name in names]


if __name__ == '__main__':
    build_all(sys.argv[1:])
