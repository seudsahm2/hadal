"""ROV-7 REEF STRIKER: the ship of the app logo, as shapes.

Measured from branding/hadal-master.png. One unit is the radius of a turbine's
glowing ring; the bow is +Z, up is +Y and +X is the side the logo shows.
"""
import json
from pathlib import Path

import numpy as np
from scipy.interpolate import CubicSpline, PchipInterpolator

from forge import Island, Surface, mix, smooth

UNIT = 0.74  # model units per ring radius
SPLIT = .62  # everything ahead of this plane is one drawing group, see ORDER
NOSE, TAIL = 5.62, -11.6
MODEL = 'rov7_tidelance'
HOME = {'hull_front': 'hull'}  # island of a part whose paint is used twice
PORTRAIT = 44, 19, -5, 20  # degrees off the bow, above it, bank, and distance in units
TAU = 2 * np.pi
# Outlines read from the logo, as (z, t) on the hull skin.
LINES = {k: [tuple(p) for p in v] for k, v in json.loads(Path(__file__).with_name('rov7_lines.json').read_text()).items()}

# ------------------------------------------------------------------ hull curves
_z = np.array([5.62, 5.35, 4.9, 4.4, 3.9, 3.3, 2.6, 1.8, 1.0, .35, -.4, -1.2, -2.4, -4.2, -6.2, -8.4, -10.4, -11.6])
_half = np.array([0, .561, .87, 1.144, 1.165, 1.23, 1.493, 1.848, 1.955, 1.83, 1.56, 1.42, 1.32, 1.13, .87, .55, .31, .17])
_top = np.array([-.89, -.333, 0, .285, .62, .912, 1.055, 1.115, 1.150, 1.185, 1.195, 1.175, 1.06, .85, .61, .27, .05, -.08])
_low = np.array([-.89, -1.462, -1.777, -1.9, -2.033, -2.136, -2.163, -2.145, -2.034, -1.83, -1.62, -1.46, -1.24, -.98, -.76, -.58, -.45, -.38])


def _root(z):
    return np.sqrt(np.maximum(NOSE - np.asarray(z, float), 0) + 1e-9)


half, top, low = [CubicSpline(_root(_z), k, bc_type='natural') for k in (_half, _top, _low)]
_EX = 2 / 2.15


def _section(z, th):
    r = _root(z)
    a, t, b = half(r), top(r), low(r)
    c, s = np.cos(th), np.sin(th)
    return np.stack(np.broadcast_arrays(
        a * np.sign(c) * np.abs(c) ** _EX,
        (t + b) / 2 + (t - b) / 2 * np.sign(s) * np.abs(s) ** _EX, z), -1)


# Share of the half girth: t = 0 at the top centre, 1 at the keel.
_TH = np.linspace(np.pi / 2, -np.pi / 2, 181)
_ZG = NOSE - np.concatenate([np.linspace(0, 1, 60) ** 2 * 1.2, np.linspace(1.22, NOSE - TAIL, 180)])
_G = _section(_ZG[:, None], _TH[None])
_cum = np.concatenate([np.zeros((len(_ZG), 1)), np.cumsum(np.linalg.norm(np.diff(_G, axis=1), axis=2), 1)], 1)
GIRTH = _cum[:, -1].copy()
_cum = _cum / np.maximum(GIRTH[:, None], 1e-9)
_cum[0] = _cum[1]
_TT = np.linspace(0, 1, 401)
_THT = np.stack([np.interp(_TT, c, _TH) for c in _cum])


def _angle(z, t):
    z, t = np.broadcast_arrays(np.asarray(z, float), np.asarray(t, float))
    i = np.interp(-z, -_ZG, np.arange(len(_ZG)))
    j = np.clip(t, 0, 1) * 400
    i0, j0 = np.clip(i.astype(int), 0, len(_ZG) - 2), np.clip(j.astype(int), 0, 399)
    f, g = i - i0, j - j0
    return ((_THT[i0, j0] * (1 - g) + _THT[i0, j0 + 1] * g) * (1 - f)
            + (_THT[i0 + 1, j0] * (1 - g) + _THT[i0 + 1, j0 + 1] * g) * f)


def girth(z):
    return np.interp(-np.asarray(z, float), -_ZG, GIRTH)


# The bridge glass: its lower and upper edge as z over t. The first knots are
# mirrored, so both halves meet without a fold on the centre line.
def _edge(z0, points, rest):
    k = sorted((t, z) for z, t in points if t > 0)
    k = [(-t, z) for t, z in k[1::-1]] + [(0, z0)] + k + rest
    return PchipInterpolator([t for t, _ in k], [z for _, z in k])


_v0 = _edge(3.970, [p for p in LINES['glass_low'] if p[0] > 2.3], [(.30, 2.20), (.36, 2.12), (.5, 2.12), (1.0, 2.12)])
_v1 = _edge(3.592, LINES['glass_top'], [(.30, 1.85), (.5, 1.78), (1.0, 1.78)])


def glass_low(t):
    return _v0(np.clip(t, 0, 1))


def glass_top(t):
    return _v1(np.clip(t, 0, 1))


def _bridge(z, t):
    """Step of the bridge: sill, sunken glass and the lip of the white dome."""
    a, b = glass_low(t), glass_top(t)
    w = (a - z) / (a - b)
    k = 1 - smooth(.20, .295, t)
    sill = .016 * smooth(-.34, -.06, w) * (w < 0)
    glass = -.020 * ((w >= 0) & (w <= 1))
    dome = .034 * (w > 1) * (1 - smooth(0, 1.15, (b - z)))
    return k * (sill + glass + dome)


def _t_at(z, y):
    """Share of the half girth where the skin reaches the height y."""
    r = _root(z)
    t, b = top(r), low(r)
    s = np.clip((y - (t + b) / 2) / ((t - b) / 2), -1, 1)
    th = np.arcsin(np.sign(s) * np.abs(s) ** (1 / _EX))
    i = np.clip(np.round(np.interp(-np.asarray(z, float), -_ZG, np.arange(len(_ZG)))).astype(int), 0, len(_ZG) - 1)
    k = (np.pi / 2 - th) / np.pi * (len(_TH) - 1)
    k0 = np.clip(k.astype(int), 0, len(_TH) - 2)
    return _cum[i, k0] + (_cum[i, k0 + 1] - _cum[i, k0]) * (k - k0)


def _skin_y(z, x):
    """Height of the skin above the point (x, z)."""
    r = _root(z)
    t, b = top(r), low(r)
    return (t + b) / 2 + (t - b) / 2 * np.clip(1 - np.clip(np.abs(x) / half(r), 0, 1) ** 2.15, 0, 1) ** (1 / 2.15)


def _skin_x(z, y):
    """Half width of the skin at the height y."""
    return hull(z, _t_at(z, y))[..., 0]


def hull(z, t, lift=0.0):
    """Point of the hull skin."""
    p = _section(z, _angle(z, t))
    d = _bridge(z, t) + lift
    if np.any(d != 0):
        r = _root(z)
        c = (top(r) + low(r)) / 2
        q = p - np.stack(np.broadcast_arrays(0, c, z), -1)
        a, h = np.maximum(half(r), 1e-6), np.maximum((top(r) - low(r)) / 2, 1e-6)
        n = np.stack(np.broadcast_arrays(q[..., 0] / a ** 2, q[..., 1] / h ** 2, 0 * p[..., 2]), -1)
        n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-9)
        p = p + n * np.asarray(d)[..., None]
    return p


# Length along the hull so the nose gets its share of paint.
_zs = np.concatenate([NOSE - np.linspace(0, 1, 80) ** 2 * .9, np.linspace(NOSE - .92, TAIL, 200)])
_ss = np.concatenate([[0], np.cumsum(np.hypot(np.diff(_zs), np.diff((half(_root(_zs)) + top(_root(_zs)) - low(_root(_zs))) / 2) * .8))])
LENGTH = _ss[-1]


def z_of(u):
    return np.interp(np.asarray(u, float) * LENGTH, _ss, _zs)


def u_of(z):
    return np.interp(-np.asarray(z, float), -_zs, _ss) / LENGTH


# --------------------------------------------------------------------- nacelle
NX = 3.0
# Shell radius and centre over z, measured on the seams of both turbines: the
# top line stays level while the belly sweeps up to the exhaust.
_cz = np.array([.10, -.42, -1.0, -1.7, -2.4, -3.05])
cowl_r = CubicSpline(-_cz, [1.205, 1.285, 1.24, 1.08, .88, .70], bc_type='natural')
_az = np.array([.44, .10, -.42, -1.0, -1.7, -2.4, -3.05, -4.0, -5.1])
_ax = PchipInterpolator(-_az, [3.0, 3.0, 2.975, 2.92, 2.86, 2.80, 2.76, 2.72, 2.69])
_ay = PchipInterpolator(-_az, [0, 0, .01, .09, .23, .38, .51, .63, .70])


def axis(z):
    """Centre of the turbine at z."""
    k = np.clip(-np.asarray(z, float), -.44, 5.1)
    return _ax(k), _ay(k)


def ring_point(z, r, phi):
    """phi = 0 on top, growing outwards (away from the hull)."""
    x, y = axis(z)
    return np.stack(np.broadcast_arrays(x + r * np.sin(phi), y + r * np.cos(phi), z), -1)


def _path(points, n=None):
    """Curve through (z, r) points with length as its parameter."""
    p = np.array(points, float)
    s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p, axis=0).T))])
    s /= s[-1]
    return lambda u: (np.interp(u, s, p[:, 0]), np.interp(u, s, p[:, 1])), s


def _curve(points):
    p = np.array(points, float)
    s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p, axis=0).T))])
    s /= s[-1]
    fz, fr = PchipInterpolator(s, p[:, 0]), PchipInterpolator(s, p[:, 1])
    return (lambda u: (fz(np.clip(u, 0, 1)), fr(np.clip(u, 0, 1)))), s


# ------------------------------------------------------------------ the islands
A = {  # name: x, y, w, h on the 2048 x 1024 sheet
    'hull': (0, 0, 1720, 512),
    'coat': (1724, 0, 256, 256),
    'metal': (1724, 260, 128, 128),
    'nose': (1724, 392, 320, 120),
    # shapes that go once around the turbine, laid along the sheet
    'cowl': (0, 516, 780, 346),
    'lip': (0, 866, 780, 60),
    'ring': (0, 930, 780, 10),
    'duct': (0, 944, 780, 44),
    'halo': (0, 992, 780, 32),
    'mist': (1690, 704, 354, 32),
    'wing': (784, 516, 220, 220),
    'wing2': (1008, 516, 240, 220),
    'pylon': (1252, 516, 300, 180),
    'mast': (1252, 700, 300, 36),
    'blade': (1556, 516, 130, 220),
    'visor': (1690, 516, 354, 140),
    'back': (1690, 660, 354, 40),
    'tower': (784, 740, 440, 160),
    'spine': (1228, 740, 480, 160),
    'tail': (1712, 740, 200, 160),
    'spin': (1916, 740, 128, 160),
    'cap': (784, 904, 440, 116),
    'core': (1228, 904, 480, 116),
    'plane': (1712, 904, 332, 116),
}
ISLAND = {k: Island(k, *v) for k, v in A.items()}
BLANK = [2012, 32]  # middle of a white field on the sheet, for plain colours

# Places the game hangs effects on.
SOCKETS = {
    'Camera_Cockpit': (0, .40, 3.90),
    'Harpoon_Muzzle': (0, -.89, 5.72),
    'Thruster_Port': (2.74, .58, -3.70),
    'Thruster_Starboard': (-2.74, .58, -3.70),
    'Wingtip_Port': (3.12, -.83, 1.90),
    'Wingtip_Starboard': (-3.12, -.83, 1.90),
}


def lines(*parts):
    """Grid lines: (from, to, count) runs joined without repeats."""
    out = []
    for a, b, n in parts:
        out += list(np.linspace(a, b, n))
    return np.unique(np.round(out, 6))


def surfaces(whole=False):
    """All shapes; whole=True gives the uncut ones the paint is made on."""
    S = []

    def add(*a, **k):
        k.setdefault('web', k.get('part') not in ('well', 'fan', 'hub', 'mist', 'ring', 'halo', 'nozzle', 'pipe'))
        S.append(Surface(*a, **k))
        return S[-1]

    # ---------------------------------------------------------------- hull skin
    # Grid lines run along the glass edges, so the step of the bridge is clean:
    # g in 0..1 nose to sill, 1..2 the glass, 2..3 the dome and everything aft.
    def skin(z_front, z_back):
        def where(g, t):
            a, b = glass_low(t), glass_top(t)
            z = np.where(g <= 1, NOSE - (NOSE - a) * np.clip(g, 0, 1) ** 1.7,
                         np.where(g <= 2, a - (a - b) * (g - 1),
                                  b - np.clip(g - 2, 0, 1) ** 1.25 * (b - z_back)))
            return z

        def fn(u, v):
            return hull(where(u * 3, v), v)

        def uv(u, v):
            return u_of(where(u * 3, v)), v
        return fn, uv

    fn, uv = skin(NOSE, SPLIT)
    g = {
        'show': np.r_[np.linspace(0, .80, 17), .87, .93, .97, .9999, 1.0001, 1.02, 1.33, 1.66, 1.98, 1.9999, 2.0001, 2.012, 2.05, 2.12, 2.2, np.linspace(2.3, 3, 9)],
        'race': np.r_[0, .1, .2, .32, .45, .6, .75, .9, .9999, 1.0001, 1.5, 1.9999, 2.0001, 2.03, 2.15, 2.4, 2.7, 3],
        'far': np.r_[0, .14, .32, .55, .8, .9999, 1.9999, 2.05, 2.4, 3],
    }
    t = {
        'show': lines((0, GLASS_T, 13), (GLASS_T, 1, 16)),
        'race': lines((0, GLASS_T, 7), (GLASS_T, 1, 9)),
        'far': lines((0, GLASS_T, 4), (GLASS_T, 1, 6)),
    }
    bow = dict(part='front', flip=True, crease_u=[k / 3 for k in (.9999, 1.0001, 1.02, 1.98, 1.9999, 2.0001, 2.012)])
    g = {k: v / 3 for k, v in g.items()}

    def glass(u, v):
        return (u * 3 > 1.0001) & (u * 3 < 1.9999) & (v < GLASS_T)

    def beak(u, v):
        return (u * 3 < 1.0) & (v < GLASS_T)
    # The glossy top of the nose mirrors something else on either side: the far
    # one has its own paint.
    add('hull_front', fn, ISLAND['hull'], g, t, mirror=True, coords=uv, cut=glass if whole else lambda u, v: glass(u, v) | beak(u, v), **bow)
    if not whole:
        add('nose_near', fn, ISLAND['hull'], g, t, sides=(1,), coords=uv, cut=lambda u, v: ~beak(u, v), **bow)
        add('nose_far', fn, ISLAND['nose'], g, t, sides=(-1,), coords=lambda u, v: (uv(u, v)[0] / NOSE_U, v / GLASS_T), cut=lambda u, v: ~beak(u, v), **bow)

    def visor(u, v):
        t = u * GLASS_T
        a, b = glass_low(t), glass_top(t)
        return hull(mix(a - 1e-4, b + 1e-4, v), t)
    add('visor', visor, ISLAND['visor'], {'show': lines((0, 1, 13)), 'race': lines((0, 1, 7)), 'far': lines((0, 1, 4))},
        {'show': [0, .33, .67, 1], 'race': [0, .5, 1], 'far': [0, 1]}, part='front', mirror=True, glow=True)

    def rear(u, v):
        return hull(mix(SPLIT, TAIL, u), v)
    add('hull_rear', rear, ISLAND['hull'],
            {'show': lines((0, .3, 10), (.3, 1, 15)), 'race': lines((0, .3, 6), (.3, 1, 9)), 'far': lines((0, 1, 8))},
            {'show': lines((0, 1, 21)), 'race': lines((0, 1, 12)), 'far': lines((0, 1, 8))}, part='rear', mirror=True, flip=True,
        coords=lambda u, v: (u_of(mix(SPLIT, TAIL, u)), v))


    def stern(u, v):
        c = hull(TAIL, v) * np.array([1, 1, 1.])
        m = np.array([0, (float(top(_root(TAIL))) + float(low(_root(TAIL)))) / 2, TAIL])
        return m + (c - m) * (1 - np.asarray(u, float))[..., None] + np.array([0, 0, -.05]) * np.sin(np.asarray(u, float) * np.pi / 2)[..., None]
    add('stern', stern, ISLAND['tail'], {k: [0, 1] for k in ('show', 'race', 'far')},
        {'show': lines((0, 1, 9)), 'race': lines((0, 1, 6)), 'far': lines((0, 1, 4))},
        part='rear', mirror=True, flip=True, glow=True, env=None, uvrect=(.93, .02, .99, .98))

    # ------------------------------------------------- dorsal deck and its stripe
    def deck(u, v):
        z = mix(*DECK, u)
        a, b = deck_in(z), deck_out(z)
        t = np.where(v <= .7, a * v / .7, a + (b - a) * (v - .7) / .3)
        h = .055 * smooth(1.48, 1.0, z)
        k = np.where(v <= .7, h, h * (1 - (v - .7) / .3) - .012 * (v - .7) / .3)
        return hull(z, t, lift=k)
    add('deck', deck, ISLAND['spine'],
        {'show': lines((0, 1, 15)), 'race': lines((0, 1, 8)), 'far': lines((0, 1, 4))},
        {'show': [0, .35, .7, .85, 1], 'race': [0, .7, 1], 'far': [0, .7, 1]},
        part='deck', mirror=True, flip=True, crease_v=[.7])
    if not whole:
        k = (DECK[0] - SPLIT) / (DECK[0] - DECK[1])
        d = S.pop()
        S += [d.piece('deck_f', 'deck_f', 0, k), d.piece('deck_r', 'deck_r', k, 1)]

    # ------------------------------------------------------------- conning tower
    add('tower', tower, ISLAND['tower'],
        {'show': lines((0, .4, 13), (.4, 1, 9)), 'race': lines((0, .4, 7), (.4, 1, 5)), 'far': lines((0, 1, 7))},
        {'show': [0, .12, .28, .48, .7, .85, 1], 'race': [0, .3, .7, 1], 'far': [0, .7, 1]},
        part='tower', mirror=True, crease_v=[.7])
    add('cap', cap, ISLAND['cap'],
        {'show': lines((0, .4, 13), (.4, 1, 9)), 'race': lines((0, .4, 7), (.4, 1, 4)), 'far': lines((0, 1, 7))},
        {'show': [0, .3, .5, .62, .75, 1], 'race': [0, .5, .7, 1], 'far': [0, .6, 1]},
        part='cap', mirror=True, crease_v=[.5])
    for i, (z, rake, rows) in enumerate(MASTS):
        def mast(u, v, z=z, rake=rake, rows=rows):
            f, _ = _path(rows)
            h, k = f(u)
            a = v * TAU
            return np.stack(np.broadcast_arrays(k * np.sin(a), h, z + k * np.cos(a) - rake * (h - rows[0][0])), -1)
        _, s_ = _path(rows)
        add('mast%d' % i, mast, ISLAND['mast'], {'show': s_, 'race': s_[::2] if len(s_) % 2 else np.r_[s_[::2], 1], 'far': [0, 1]},
            {'show': lines((0, 1, 9)), 'race': lines((0, 1, 6)), 'far': lines((0, 1, 4))},
            part='mast', flip=True, uvrect=(i / 3, 0, (i + .96) / 3, 1))

    # ---------------------------------------------------------- ridge aft of it
    add('ridge', ridge, ISLAND['tail'],
        {'show': lines((0, 1, 9)), 'race': lines((0, 1, 5)), 'far': lines((0, 1, 3))},
        {'show': [0, .4, .7, 1], 'race': [0, .5, 1], 'far': [0, 1]},
        part='ridge', mirror=True, flip=True, crease_v=[.4], uvrect=(0, 0, .9, 1))

    # ------------------------------------------------------------------ turbines
    def turned(points, soft=True):
        f, s_ = (_curve if soft else _path)(points)

        def fn(u, v):
            z, r = f(u)
            return ring_point(z, r, v * TAU)
        return fn, s_

    around = {'show': lines((0, 1, 41)), 'race': lines((0, 1, 21)), 'far': lines((0, 1, 13))}

    def cowl(u, v):
        z = mix(.10, -3.05, u)
        return ring_point(z, cowl_r(-z), v * TAU)
    add('cowl', cowl, ISLAND['cowl'],
        {'show': lines((0, .3, 5), (.3, 1, 7)), 'race': lines((0, .3, 3), (.3, 1, 5)), 'far': lines((0, 1, 5))},
        around, part='pod', mirror=True, flip=True, turn=True)

    lip, s_ = turned([(.02, 1.0), (.12, 1.018), (.24, 1.05), (.32, 1.09), (.34, 1.13), (.31, 1.165), (.22, 1.188), (.10, 1.205)])
    add('lip', lip, ISLAND['lip'], {'show': s_, 'race': s_[[0, 2, 4, 5, 7]], 'far': s_[[0, 3, 7]]}, around,
        part='pod', mirror=True, flip=True, turn=True)
    ring, _ = turned([(.018, 1.0), (.006, .955)], False)
    add('ring', ring, ISLAND['ring'], {k: [0, 1] for k in ('show', 'race', 'far')}, around,
        part='ring', mirror=True, glow=True, env=None, turn=True)
    duct, _ = turned([(.006, .955), (-.10, .95), (-.42, .955)], False)
    add('duct', duct, ISLAND['duct'], {'show': [0, .25, 1], 'race': [0, 1], 'far': [0, 1]}, around,
        part='well', mirror=True, env=None, glow=True, turn=True)
    back, _ = turned([(-.42, .955), (-.46, .28)], False)
    add('back', back, ISLAND['back'], {k: [0, 1] for k in ('show', 'race', 'far')}, around,
        part='well', mirror=True, env=None, glow=True, turn=True)

    for i in range(BLADES):
        add('blade%d' % i, lambda u, v, i=i: blade(u, v, i), ISLAND['blade'], {'show': [0, .18, .38, .6, .8, 1], 'race': [0, .5, 1], 'far': [0, 1]},
            {'show': [0, .33, .67, 1], 'race': [0, .5, 1], 'far': [0, 1]}, part='fan', mirror=True, env=None, glow=True, node='fan', flip=True, both=True)

    spin, s_ = turned([(.115, .0), (.085, .035), (.03, .105), (-.04, .195), (-.115, .275), (-.15, .298), (-.20, .305), (-.42, .30)], False)
    add('spinner', spin, ISLAND['spin'], {'show': s_, 'race': s_[[0, 2, 4, 6, 7]], 'far': s_[[0, 5, 7]]},
        {'show': lines((0, 1, 25)), 'race': lines((0, 1, 11)), 'far': lines((0, 1, 7))},
        part='hub', mirror=True, flip=True, env='metal', node='fan')

    # Lit water in front of the fan: bright at the foot of the ring, dark on top.
    def mist(u, v):
        return ring_point(-.09, mix(.24, .953, u), v * TAU)
    add('mist', mist, ISLAND['mist'], {'show': [0, .3, .6, .8, .92, 1], 'race': [0, .5, .85, 1], 'far': [0, .7, 1]}, around,
        part='mist', mirror=True, env=None, glow=True, soft=.05, turn=True, flip=True)

    # The light around the ring. It lies in the plane of the ring and is drawn
    # over the lip, like the bloom of a camera.
    def halo(u, v):
        return ring_point(.02, mix(*HALO, u), v * TAU)
    add('halo', halo, ISLAND['halo'], {k: [0, .35, .65, 1] for k in ('show', 'race')} | {'far': [0, .5, 1]}, around,
        part='halo', mirror=True, env=None, glow=True, soft=.5, turn=True, flip=True)

    # Exhaust: open fan duct, a core nozzle inside it and the dark tail cone.
    edge, s_ = turned([(-3.05, .70), (-3.075, .68), (-3.05, .66), (-2.80, .655), (-2.35, .66)], False)
    add('exit', edge, ISLAND['core'], {'show': s_, 'race': s_[[0, 2, 4]], 'far': s_[[0, 4]]}, around,
        part='nozzle', mirror=True, flip=True, env=None, uvrect=(0, 0, .22, 1))
    vane, _ = turned([(-2.35, .66), (-2.35, .46)], False)
    add('vanes', vane, ISLAND['core'], {k: [0, 1] for k in ('show', 'race', 'far')}, around,
        part='nozzle', mirror=True, flip=True, env=None, glow=True, uvrect=(.23, 0, .36, 1))
    core, s_ = turned([(-2.35, .505), (-2.8, .50), (-3.08, .477), (-3.25, .46), (-3.60, .395), (-3.62, .375), (-3.58, .355), (-3.35, .35)], False)
    add('core', core, ISLAND['core'], {'show': s_, 'race': s_[[0, 2, 4, 6, 7]], 'far': s_[[0, 2, 4, 7]]}, around,
        part='pipe', mirror=True, flip=True, env='metal', uvrect=(.37, 0, .66, 1))
    if not whole:  # the stretch inside the shell is drawn before the shell
        c = S.pop()
        S += [c.piece('core_in', 'nozzle', 0, s_[2]), c.piece('core', 'pipe', s_[2], 1)]
    heart, _ = turned([(-3.35, .35), (-3.35, .155)], False)
    add('heart', heart, ISLAND['core'], {k: [0, 1] for k in ('show', 'race', 'far')}, around,
        part='pipe', mirror=True, flip=True, env=None, glow=True, uvrect=(.67, 0, .74, 1))
    plug, s_ = turned([(-3.30, .23), (-3.60, .243), (-3.95, .205), (-4.30, .125), (-4.56, .035), (-4.60, .0)], False)
    add('plug', plug, ISLAND['core'], {'show': s_, 'race': s_[[0, 2, 4, 5]], 'far': s_[[0, 2, 5]]},
        {'show': lines((0, 1, 19)), 'race': lines((0, 1, 11)), 'far': lines((0, 1, 7))},
        part='pipe', mirror=True, flip=True, env='metal', uvrect=(.75, 0, 1, 1))

    # --------------------------------------------------------------- the pylons
    held = [(.60 - z) / 3.30 for z in (HELD[0] + .001, HELD[0] - .001, HELD[1] + .001, HELD[1] - .001)]
    add('pylon_front', pylon_front, ISLAND['pylon'], {'show': [0, .5, .775, .85, .925, 1], 'race': [0, .775, .8875, 1], 'far': [0, .775, 1]},
        {k: [0, 1] for k in ('show', 'race', 'far')}, part='pylon', mirror=True, env='coat', uvrect=(0, 0, .30, 1), flip=True)
    add('pylon_top', pylon_top, ISLAND['pylon'], {'show': sorted([0, *held, .25, .37, .65, .82, 1]), 'race': [0, *held, 1], 'far': [0, *held, 1]},
        {'show': [0, .31, .62, .68, .74, .80, 1], 'race': [0, .62, .71, .80, 1], 'far': [0, .62, .80]}, part='pylon', mirror=True, uvrect=(.31, 0, 1, .48), flip=True,
        cut=lambda u, v: (u > held[0]) & (u < held[3]) & (v > .62))
    under = [k * 1.1 for k in held]
    add('pylon_low', pylon_low, ISLAND['pylon'], {'show': sorted([0, *under, .35, .75, 1]), 'race': [0, *under, 1], 'far': [0, *under, 1]},
        {k: [0, 1] for k in ('show', 'race', 'far')}, part='pylon', mirror=True, uvrect=(.31, .52, 1, 1))

    # ---------------------------------------------------------- wings and planes
    add('sleeve', sleeve, ISLAND['wing2'], {'show': lines((0, 1, 11)), 'race': lines((0, 1, 6)), 'far': lines((0, 1, 4))},
        {'show': lines((0, 1, 8)), 'race': lines((0, 1, 5)), 'far': lines((0, 1, 4))}, part='wing', mirror=True, uvrect=(0, 0, .16, 1), flip=True)
    for name, fn, isl, part in (('wing', wing, 'wing', 'wing'), ('plane', plane, 'plane', 'plane')):
        add(name + '_top', lambda u, v, f=fn: f(u, v, 1), ISLAND[isl],
            {'show': [0, .05, .12, .24, .5, .75, .92, .97, 1], 'race': [0, .1, .24, .9, 1], 'far': [0, .2, 1]},
            {'show': [0, .03, .1, .25, .5, .8, 1], 'race': [0, .08, .4, 1], 'far': [0, .15, 1]}, part=part, mirror=True, flip=False)
        add(name + '_low', lambda u, v, f=fn: f(u, v, -1), ISLAND['wing2'] if name == 'wing' else ISLAND['plane'],
            {'show': [0, .05, .12, .24, .6, .92, .97, 1], 'race': [0, .1, .24, .9, 1], 'far': [0, .2, 1]},
            {'show': [0, .03, .1, .3, 1], 'race': [0, .1, 1], 'far': [0, 1]}, part=part, mirror=True, flip=True,
            uvrect=(.18, 0, 1, 1) if name == 'wing' else (0, 0, 1, 1))
    add('rudder', rudder, ISLAND['plane'],
        {'show': [0, .3, .7, 1], 'race': [0, 1], 'far': [0, 1]},
        {'show': [0, .05, .3, 1], 'race': [0, .1, 1], 'far': [0, .2, 1]}, part='rudder', mirror=True)
    return S


# Edges of the raised deck: inner (top of the orange chamfer) and outer, t over z.
deck_in, deck_out = [PchipInterpolator(*np.array(LINES[k][::-1]).T) for k in ('deck_in', 'deck_out')]
DECK = 1.47, -2.95


# ----------------------------------------------------------------------- tower
def _plan(u, z0, z1, w, n=2.3, m=.42):
    """Half outline of a level, front to back: round bow, straight sides."""
    k = np.clip(u, 0, 1)
    # First m of the way is the round front, the rest the tapering side.
    a = np.clip(k / m, 0, 1) * np.pi / 2
    r = w * 1.05
    x0, zf = w * np.sin(a) ** .95, z0 - r * (1 - np.cos(a))
    q = np.clip((k - m) / (1 - m), 0, 1)
    zs = mix(z0 - r, z1, q)
    xs = w * (1 - .14 * smooth(.45, 1, q) - .86 * smooth(.95, 1, q) ** 2)
    return np.where(k < m, x0, xs), np.where(k < m, zf, zs)


def tower(u, v):
    """Wall (v < .7) and the shoulder that runs in under the cap."""
    e = np.clip(v / .7, 0, 1)
    g = np.clip((v - .7) / .3, 0, 1)
    flare = (1 - e) ** 2.6
    k = smooth(.30, .62, np.asarray(u, float))  # only the flanks have a shoulder
    x1, z1 = _plan(u, mix(-2.06, -2.30, e) + .42 * flare, mix(-5.60, -5.32, e), mix(.555, .47, e) + .075 * flare)
    x2, z2 = _plan(u, -2.38, -4.95, .385)
    x, z = mix(x1, x2, g), mix(z1, z2, g)
    roof = 1.62 - .155 * (-z - 2.4)
    wall = mix(roof - .015, 1.37 - .125 * (-z - 3.5), k)
    foot = _skin_y(z1, x1) - .02
    y = np.where(v < .7, mix(foot, wall, e), mix(wall, roof, g))
    return np.stack(np.broadcast_arrays(x, y, z), -1)


def cap(u, v):
    """Side of the cap (v < .5) and its roof."""
    g = np.clip((v - .5) / .5, 0, 1)
    s = np.clip(v / .5, 0, 1)
    k = (1 - .30 * smooth(0, .2, g)) * (1 - smooth(.2, 1, g)) + 0
    x, z = _plan(u, -2.36 - .02 * s, -4.72, .415 - .02 * s)
    mid = -3.5
    z = mid + (z - mid) * mix(1, .12, 1 - k) if np.ndim(g) else z
    x = x * k
    y = 1.575 + .29 * s + .055 * np.sqrt(np.clip(1 - (1 - g) ** 2, 0, 1)) - .155 * (-z - 2.4)
    return np.stack(np.broadcast_arrays(x, y, z), -1)


# mast: z, rake, (height, radius) rows
MASTS = [
    (-2.98, .10, [(1.78, .13), (1.86, .13), (1.88, .085), (2.02, .075), (2.04, .125), (2.20, .13), (2.29, .09), (2.32, 0)]),
    (-3.74, .34, [(1.66, .17), (1.74, .17), (1.76, .115), (1.98, .105), (2.0, .125), (2.18, .125), (2.21, .075), (2.50, .07), (2.52, .035), (2.98, .02), (3.0, 0)]),
    (-4.34, .18, [(1.56, .13), (1.66, .12), (1.68, .07), (1.92, .055), (1.94, .04), (2.48, .015), (2.5, 0)]),
]


def ridge(u, v):
    """Raised ridge behind the tower: roof (v < .4) and slanted sides."""
    z = mix(-6.1, -10.5, u)
    h = .17 * smooth(.10, .36, u) * (1 - smooth(.66, 1, u)) + .014
    w = .30 * (1 - .55 * u)
    x = np.where(v <= .4, w * .62 * v / .4, w * mix(.62, 1.35, (v - .4) / .6))
    q = np.where(v <= .4, h, h * (1 - (v - .4) / .6) - .015 * (v - .4) / .6)
    return np.stack(np.broadcast_arrays(x, _skin_y(z, x) + q, z), -1)


# ---------------------------------------------------------------------- pylons
_join = np.array([(z, *hull(z, t)[:2]) for z, t in [(.60, .2985)] + LINES['band_low']])[::-1].T
_join_x, _join_y = [PchipInterpolator(_join[0], k, extrapolate=True) for k in _join[1:]]


HELD = .10, -1.0  # between these the pylon runs into the turbine's shell


def _beside(z, y):
    """Outer edge of the pylon at the height y, and whether it stands free there.

    It meets the shell where that is widest; behind that it keeps its line and
    leaves the shell's tail free, so the two never cross."""
    ax, ay = axis(np.minimum(z, .1))
    r = cowl_r(-np.clip(z, -3.05, .10))
    skin = ax - np.sqrt(np.maximum(r ** 2 - (y - ay) ** 2, .01))
    free = (z > HELD[0] + 1e-6) | (z < HELD[1] - 1e-6)
    return np.where(z > HELD[0] + 1e-6, 2.02, np.where(free, 1.67, skin + .015)), free


def _profile(z, v):
    """Pylon cross-section: top from the seam on the hull, shoulder, side."""
    z = np.asarray(z, float)
    q = np.clip(z, -2.75, .6)
    x0, y0 = _join_x(q) - .04, _join_y(q) - .012
    y1 = np.interp(q, [-2.75, -2.3, -.9, .1, .6], [.40, .50, .62, .65, .735])
    xo, free = _beside(z, y1)
    w = .14 * free
    a = np.clip(v / .62, 0, 1)
    b = np.clip((v - .62) / .18, 0, 1) * np.pi / 2
    c = np.clip((v - .80) / .20, 0, 1)
    x = mix(x0, xo - w, a) + w * np.sin(b)
    y = mix(y0, y1, a) - .14 * (1 - np.cos(b)) - c * .62
    return x, y


def pylon_front(u, v):
    """Front face: u from the hull outwards, v down from the top edge."""
    x, y = _profile(np.full(np.shape(u), .60), np.asarray(u, float) * .80)
    low = mix(.02, -.06, u)
    return np.stack(np.broadcast_arrays(x, mix(y, low, v), .60 + .05 * np.sin(np.asarray(v, float) * np.pi)), -1)


def pylon_top(u, v):
    z = mix(.60, -2.7, u)
    x, y = _profile(z, v)
    return np.stack(np.broadcast_arrays(x, y, z), -1)


def pylon_low(u, v):
    z = mix(.60, -2.4, u)
    y = mix(.02, -.06, v) + .25 * smooth(0, 1, u)
    return np.stack(np.broadcast_arrays(mix(1.30, _beside(z, y)[0], v), y, z), -1)


# ------------------------------------------------------------ wings and planes
def _foil(c):
    """Half thickness over the chord, round nose and thin tail."""
    return 1.48 * np.sqrt(np.maximum(c, 0)) - .63 * c - 1.76 * c ** 2 + 1.42 * c ** 3 - .52 * c ** 4


def _fin(u, v, side, root, tip, thick, cuff=0.0):
    """u: root to tip, v: nose to tail. root/tip: (x, y, z nose, z tail)."""
    r, t = np.array(root, float), np.array(tip, float)
    k = np.clip(u, 0, 1)
    p = r + (t - r) * k[..., None] if np.ndim(k) else r + (t - r) * k
    q = np.clip((k - .92) / .08, 0, 1)
    pull = .16 * (1 - np.sqrt(np.clip(1 - q ** 2, 0, 1)))
    chord = p[..., 2] - p[..., 3]
    k0 = np.clip(1 - k / .24, 0, 1)
    zn = p[..., 2] - pull * chord - cuff * (1 - np.sqrt(np.clip(1 - k0 ** 2, 0, 1)))
    zt = p[..., 3] + pull * chord * .6
    th = thick * mix(1, .62, k) * (1 - .55 * q ** 2)
    c = np.clip(v, 0, 1)
    h = side * _foil(c) * th
    return p[..., 0], p[..., 1], h, mix(zn, zt, c)


def sleeve(u, v):
    """Fairing that carries the wing: u bow to stern, v from top to keel side."""
    u, v = np.broadcast_arrays(np.asarray(u, float), np.asarray(v, float))
    z = mix(2.92, SPLIT + .03, u)
    b = np.sqrt(np.clip(1 - np.abs(np.clip(2 * u - 1, -1, 1)) ** 2.6, 0, 1))
    a = mix(np.pi / 2, -np.pi / 2, v)
    y = -.83 - .05 * u + .205 * b * np.sin(a)
    return np.stack([_skin_x(z, y) - .01 + (.01 + .12 * b) * np.cos(a), y, z], -1)


def wing(u, v, side):
    u, v = np.broadcast_arrays(np.asarray(u, float), np.asarray(v, float))
    x, y, h, z = _fin(u, v, side, (1.50, -.83, 3.03, .90), (3.12, -.83, 2.44, 1.50), .15, .62)
    # The root follows the skin: nothing of the wing lies inside the hull.
    x = x + (_skin_x(z, y) - .02 - 1.50) * (1 - u)
    return np.stack([x, y + h, z], -1)


def plane(u, v, side):
    u, v = np.broadcast_arrays(np.asarray(u, float), np.asarray(v, float))
    x, y, h, z = _fin(u, v, side, (.12, -.30, -9.0, -10.9), (1.12, -1.12, -10.05, -11.25), .10)
    # Outwards along the fin until it leaves the hull, a hair inside the skin.
    r = _root(z)
    a, c, d = half(r), (top(r) + low(r)) / 2, (top(r) - low(r)) / 2
    lo, hi = np.zeros_like(z), np.full_like(z, .6)
    for _ in range(18):
        k = (lo + hi) / 2
        out = np.abs((.12 + k) / a) ** 2.15 + np.abs((-.30 - .82 * k - c) / d) ** 2.15 > 1
        lo, hi = np.where(out, lo, k), np.where(out, k, hi)
    k = np.maximum(lo - .02, 0) * (1 - u)
    return np.stack([x + k + h * .63, y - .82 * k + h * .77, z], -1)


def rudder(u, v):
    u, v = np.broadcast_arrays(np.asarray(u, float), np.asarray(v, float))
    x, y, h, z = _fin(u, v, 1, (0, -.35, -9.3, -11.1), (0, -1.45, -10.2, -11.2), .08)
    return np.stack([h, y, z], -1)


# The fan of the logo: twelve broad blades, swept with the turn.
BLADES = 12
SWEEP = PchipInterpolator([.27, .33, .47, .61, .75, .86, .95], [0, .0, .017, .073, .152, .223, .285])


def blade(u, v, i=0, first=1.456):
    """u hub to tip, v from the bright front edge under the next blade."""
    u, v = np.broadcast_arrays(np.asarray(u, float), np.asarray(v, float))
    r = mix(.27, .953, u)
    a = first + i * TAU / BLADES + SWEEP(r) + v * mix(.60, .62, u)
    z = -.13 - .02 * u - mix(.20, .13, u) * v - .05 * np.sin(v * np.pi) * u
    x, y = axis(0.)
    return np.stack([x + r * np.sin(a), y + r * np.cos(a), z], -1)


GLASS_T = .285  # the glass and the end of its frame reach this share of the girth
NOSE_U = float(u_of(glass_low(GLASS_T)))  # the patch for the far side of the nose ends here
HALO = .62, 1.42  # inner and outer radius of the light around a ring


# ------------------------------------------------------- what is drawn first
def cut(n, d, front, back):
    """Both sides of a plane n.p = d: the far side is drawn before the near one."""
    return {'cut': [*map(float, n), float(d)], 'front': front, 'back': back}


def when(n, d, then, other):
    """Only one of the two, by the side the camera is on."""
    return {'when': [*map(float, n), float(d)], 'then': then, 'else': other}


def ORDER():
    def through(p, q, n):
        """Plane through two points, as close to the normal n as possible."""
        p, q, n = np.array(p, float), np.array(q, float), np.array(n, float)
        e = (q - p) / np.linalg.norm(q - p)
        n = n - e * (n @ e)
        n /= np.linalg.norm(n)
        return n, n @ p

    def side(s, plane):
        n, d = plane
        return n * [s, 1, 1], d

    def turbine(s):
        return when((0, 0, 1), .30, ['pipe' + s, 'well' + s, 'fan' + s, 'hub' + s, 'mist' + s, 'ring' + s, 'pod' + s, 'halo' + s],
                    when((0, 0, 1), -3.06, ['pipe' + s, 'pod' + s], ['nozzle' + s, 'pod' + s, 'pipe' + s]))
    beside = np.array([1, 0, -.25]) / np.hypot(1, .25), 1.72 / np.hypot(1, .25)
    # The hull is widest above the wing: only its own slope there keeps it inside.
    z, t = np.array([1.8]), _t_at(np.array([1.8]), np.array([-.85]))
    out = np.cross(hull(z, t + .01) - hull(z, t - .01), hull(z + .05, t) - hull(z - .05, t))[0]
    out *= np.sign(out[0]) / np.linalg.norm(out)
    wing_root = out, out @ hull(z, t)[0]
    join = through((float(_join_x(.5)), float(_join_y(.5)), .5), (float(_join_x(-2.6)), float(_join_y(-2.6)), -2.6), (.6, .8, 0))
    fin = np.array([.97, -.24, 0]) / np.hypot(.97, .24), .35 / np.hypot(.97, .24)
    core = cut((0, .9938, -.111), 1.22 * .9938,
               cut((0, 0, 1), -5.85, cut((0, .988, -.153), (1.60 + .155 * 2.4) * .988, cut((0, .988, -.153), (1.885 + .155 * 2.4) * .988, ['mast'], ['cap']), ['deck_r', 'tower']), ['ridge']),
               cut(*side(1, fin), ['plane+'], cut(*side(-1, fin), ['plane-'], cut((0, -1, 0), .36, ['rudder'], ['rear']))))
    for s, t in (('+', 1), ('-', -1)):
        core = cut(*side(t, join), ['pylon' + s], core)
    for s, t in (('+', 1), ('-', -1)):
        core = cut(*side(t, beside), turbine(s), core)
    bow = cut((0, 1, 0), 1.16, ['deck_f'], ['front'])
    for s, t in (('+', 1), ('-', -1)):
        bow = cut(*side(t, wing_root), ['wing' + s], bow)
    return cut((0, 0, 1), SPLIT, bow, core)
