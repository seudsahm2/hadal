"""ROV-7 REEF STRIKER: the paint of the app logo.

Outlines on the hull are (z, t): place along the ship and share of the half
girth. They were traced on branding/hadal-master.png through its own camera.
"""
import numpy as np

import rov7_shape as S
from forge import mix, smooth
from paint import Canvas, inside, rgb, soft

WHITE = rgb(.80, .805, .82)
WHITE_GLOSS, COAT_GLOSS = .14, .58
WAKE = rgb(.05, .46, .52)         # light that comes from below
ORANGE = rgb(.985, .262, .004)
COAT = rgb(.020, .030, .048)      # glossy black of the nose
GRAPHITE = rgb(.040, .062, .090)  # tower, deck, pylons, wings
VENT = rgb(.010, .014, .020)
STEEL = rgb(.30, .335, .38)
TEAL = rgb(.02, .95, .86)

# ------------------------------------------------------------------ hull lines
L = S.LINES
CHEEK_TOP, CHEEK_LOW, FLASH_UP, FLASH_LOW, GILL2 = L['cheek_top'], L['cheek_low'], L['flash_up'], L['flash_low'], L['gill2']
SHOULDER = L['shoulder'][:3]
FLASH_TAIL = L['flash_up'][:1] + L['flash_tail'][1:] + [(4.40, .800), (4.60, .835)]
GILL1 = [(3.80, .407), (3.439, .4335), (2.997, .4445), (2.822, .449), (2.806, .465), (2.87, .5139), (2.95, .541), (3.05, .5495), (3.242, .552), (3.507, .5424), (3.70, .5335)]
CHIN = L['chin_plate'] + [(4.85, .84)]
GLASS_LOW = [(3.970, 0)] + L['glass_low'][1:]
GLASS_TOP = [(3.592, 0)] + L['glass_top'][1:]
FRAME_LOW = [(4.040, 0)] + L['frame_low'][1:]
FRAME_END = L['frame_end'][::-1]
DOME_LIP = [(3.552, 0)] + L['dome_lip'][1:]
BROW_UP = L['brow'] + L['brow_px'][3:]
BROW_LOW = L['brow_px'][:4]
NOTCH = [(1.80, .2515), (1.614, .2325), (1.073, .1985), (.985, .2045), (1.525, .2415), (1.66, .262)]
SIDE_SEAM, RAIL, TAIL_EDGE = L['side_seam'], L['rail'], L['tail_edge']
SLOT1, SLOT2, SLOT3, SLOT4, SLOT5 = [L['slot%d' % i] for i in range(1, 6)]
VENT0 = [(1.26, .322), (.66, .279), (.42, .300), (.60, .365), (.98, .380)]
BELLY = [(2.62, .775), (2.05, .738), (1.2, .728), (.2, .74), (-1.2, .775), (-1.6, 1.0), (2.2, 1.0), (2.75, .86)]
SLOT_LOW = [(2.50, .70), (2.25, .672), (1.45, .672), (1.20, .705), (1.45, .718), (2.30, .722)]


def rev(p):
    return p[::-1]


def hull_canvas(u0, u1, k=2):
    return Canvas(S.ISLAND['hull'], lambda u, v: S.hull(S.z_of(mix(u0, u1, u)), v), (u0, 0, u1, 1),
                  coords=lambda z, t: ((S.u_of(z) - u0) / (u1 - u0), t), flip=True, k=k, seed=3)


def skin(c, z):
    """Shared base of the hull: glossy black, a trace of brush marks."""
    c.lay(np.ones_like(c.h), COAT, COAT_GLOSS)
    grain = c.cloud(.05, stretch=.35, seed=11) * .5 + c.cloud(.6, seed=12) * .5
    c.rgb *= (1 + .22 * grain)[..., None]
    c.gloss *= 1 + .10 * grain
    speck = np.maximum(c.dust(seed=5) - 2.9, 0)
    c.rgb += (speck * .22)[..., None]


_net = None


def net(c):
    global _net
    if _net is None:
        from PIL import Image
        import studio
        _net = studio.net()
    return c.sunnet(_net)


def white(c, polys, height=.016, bevel=.030, seed=21):
    """Armour plates: light paint, bright rounded edge, chips."""
    m = c.area(*polys)
    grain = .5 * c.cloud(1.1, seed=seed) + .3 * c.cloud(.28, seed=seed + 1) + .2 * c.cloud(.07, seed=seed + 2)
    c.lay(m, WHITE, WHITE_GLOSS)
    c.rgb *= (1 + m * .10 * grain)[..., None]
    d = np.full(c.h.shape, .30, 'f4')
    for p in polys:
        d = np.minimum(d, c.plate(p, m, height, bevel))
    # Broad clouds of light and wear, and the net of the waves, as in the logo.
    c.rgb *= (1 + m * (.10 * c.cloud(1.7, seed=seed + 3) + .05 * np.minimum(c.cloud(.16, stretch=2.5, seed=seed + 4), 0)))[..., None]
    c.rgb += (m * net(c) * .26)[..., None] * rgb(1, .93, .84)
    # The folded edge is worn bright all around, as in the logo.
    c.rgb += (m * np.exp(-((d - .013) / .0085) ** 2) * .20)[..., None]
    return m, d


def orange(c, poly, height=.006):
    m = c.area(poly)
    c.lay(m, ORANGE, .14)
    c.rgb *= (1 + m * .06 * c.cloud(.5, seed=31))[..., None]
    d = c.line(poly, reach=.12, closed=True)
    c.ink *= 1 - .75 * np.exp(-(d / .009) ** 2)
    return m, d


def hull_front(k=2):
    u1 = float(S.u_of(.35))
    c = hull_canvas(0, u1, k)
    z, t = S.z_of(c.U * u1), c.V
    skin(c, z)
    # ---- white armour
    armour = DOME_LIP + BROW_UP + rev(FRAME_END)[:3][1:] + [(1.66, .262)] + rev(CHEEK_TOP)[2:] + CHEEK_LOW[1:] + [(2.795, .466), (2.87, .522)] + \
        CHIN + rev(FLASH_TAIL)[1:] + FLASH_UP[1:] + rev(SHOULDER)[1:] + RAIL[1:3] + [(.1, .28), (.1, 0)]
    m, d = white(c, [armour])
    seams = [soft([(4.49, 0), (4.449, .097), (4.431, .197), (4.439, .342)]),
             soft([(5.51, .59), (5.5, .5), (5.45, .4), (5.38, .356), (5.3, .3485)]), [(5.3, .3485), (4.688, .367), (4.505, .3466), (4.402, .348)],
             soft([(5.51, .59), (5.507, .70), (5.489, .805), (5.314, .856), (5.121, .849), (4.85, .84)]),
             [(4.416, .2006), (3.669, .2235), (3.416, .256), (3.147, .309)], [(4.27, .30), (4.10, .245), (3.82, .222)],
             soft([(4.093, 0)] + L['nose_bow'])]
    c.groove(seams, .012, .012, .80)
    c.groove([(5.62, .72), (5.3, .93), (4.6, .95), (3.4, .94), (2.7, .90)], .012, .012, .7)
    c.groove([L['seam_b'], L['seam_c'],
              [(1.0, .2025)] + SIDE_SEAM[1:4], soft([(1.435, 0), (1.40, .07), (1.528, .1822), (1.803, .2231)]), L['cross0'] + [(.99, .2025)],
              [(.985, .2045), (1.10, .245), (1.32, .322)]], .0125, .014, .92)
    c.groove([L['dome_seam'], [(3.45, 0), (1.45, 0)]], .007, .005, .42)
    c.panels(m)
    # ---- the orange flash
    om, od = orange(c, FLASH_UP + FLASH_LOW)
    tail = np.concatenate([FLASH_TAIL, rev([(a + .02, b + .013) for a, b in FLASH_TAIL])])
    c.lay(c.area(tail), ORANGE * .8, .12)
    # ---- slots between the plates
    n = c.area(NOTCH)
    c.lay(n, VENT, .05)
    c.pit(NOTCH, n, .04, .012)
    m = m * (1 - n)
    # ---- gills: dark throats with leaning slats
    for poly, run, slat in ((GILL1, (z - 2.55 * (t - .44)) / .245 + .12, GRAPHITE * 1.1), (GILL2, (z - 2.1 * (t - .48)) / .27 + .30, GRAPHITE * 1.2)):
        g = c.area(poly)
        c.lay(g, VENT * 1.5, .12)
        q = c.pit(poly, g, .055, .025)
        inside = g * smooth(.022, .034, q)
        if poly is GILL1:
            inside = inside * (1 - smooth(3.60, 3.72, z + 1.2 * (t - .47)))
        c.louvres(inside, run, slat, VENT, .055, .44, .30)
        m = m * (1 - g)
        c.ink *= 1 - .55 * g * np.exp(-(q / .022) ** 2)
    # the bright lip where the chin plate folds into the throat
    lip = c.line(CHIN[:9] + [(4.6, .62), (4.689, .68), (4.759, .739)], reach=.12)
    side = c.area(CHIN + [(3.4, .80), (3.363, .688), (2.9, .60)])
    c.lay(side * (1 - smooth(.018, .030, lip)), rgb(.97, .98, 1.0), .10)
    # ---- hull vent under the shoulder
    v = c.area(VENT0)
    c.lay(v, GRAPHITE, .3)
    vd = c.pit(VENT0, v, .05, .02)
    c.louvres(v * smooth(.05, .065, vd), t / .0225, GRAPHITE * 1.3, VENT, .05, .45)
    # ---- frame of the glass and the black brow
    frame = c.area(FRAME_LOW + FRAME_END + rev(BROW_UP) + rev(DOME_LIP))
    c.lay(frame, rgb(.014, .016, .020), .16)
    brow = BROW_UP[:5] + rev(BROW_LOW)[1:]
    b = c.area(brow)
    c.lay(b, COAT * 1.25, .5)
    c.h += .014 * b
    c.groove([BROW_LOW + [(1.90, .219), (1.725, .230)], [(3.05, .1262), (3.0, .1300)]], .009, .008, .8)
    gl = np.minimum(c.line(GLASS_LOW, .2), c.line(GLASS_TOP, .2))
    c.add += (frame * np.exp(-gl / .010) * .30)[..., None] * rgb(1, .45, .06)
    c.add += (frame * np.exp(-gl / .05) * .04)[..., None] * rgb(1, .42, .05)
    rim = np.exp(-(c.line([FRAME_LOW, DOME_LIP], .1) / .007) ** 2)
    c.add += (rim * .26 * (1 - smooth(.20, .24, t)))[..., None] * rgb(.95, .88, .80)
    c.keep = np.maximum(.62 * (1 - smooth(.0, .085, t)) * (z > 3.9), frame * (1 - smooth(.050, .075, gl)) * (1 - smooth(.195, .225, t)))
    end = c.area([(1.93, .230), (1.655, .240), (1.655, .254), (1.83, .275), (2.03, .280), (1.96, .255)])
    ribs = np.exp(-((((z + .9 * (t - .26)) / .075) % 1 - .5) / .16) ** 2)
    c.add += (end * ribs * .55)[..., None] * rgb(1, .52, .08)
    m = m * (1 - frame)
    # ---- black belly and its slot
    c.groove([BELLY], .013, .013, .85, )
    sl = c.area(SLOT_LOW)
    c.lay(sl, VENT, .05)
    sd = c.pit(SLOT_LOW, sl, .05, .02)
    c.louvres(sl * smooth(.03, .045, sd), (z + 2 * (t - .69)) / .16, GRAPHITE, VENT, .045, .45)
    c.groove([[(2.40, .80), (2.0, .86), (1.9, 1.0)], [(.95, .735), (.85, 1.0)], [(4.85, .84), (3.9, .86), (2.75, .86)],
              [(2.02, .526), (1.294, .5234), (.816, .543), (.4, .575)], [(1.60, .53), (1.45, .672)], [(.9, .54), (.72, .74)]], .011, .010, .8)
    # ---- bolts, chips and wear
    c.bolts([(2.567, .363), (3.798, .628)], .060)
    c.bolts([(1.38, .1463), (2.576, .1302), (3.974, .1283), (4.36, .1695), (4.348, .2196)], .046)
    c.bolts([(2.843, .1029), (2.174, .062), (1.383, .0967), (1.228, .0957), (1.245, .0511), (1.04, .1864), (1.017, .2203), (.636, .204), (1.30, .300),
             (2.18, .312), (2.03, .328), (1.70, .357), (2.50, .428), (2.40, .402), (1.85, .392), (1.22, .408), (3.90, .345), (4.17, .336), (3.40, .357),
             (3.2, .59), (4.35, .57), (2.35, .82), (1.6, .76), (.7, .77)], .024)
    c.bolts([(4.396, .02), (4.38, .10), (5.18, .33), (4.60, .335), (4.05, .20), (3.75, .24), (3.45, .28)], .024, head=(.10, .115, .14))
    c.chips(d, m * (1 - om), .05, .20)
    c.chips(od, om, .05, .16, (.16, .06, .03), 17)
    c.finish()
    return c, z, t


def hull_rear(k=2):
    u0 = float(S.u_of(.35))
    c = hull_canvas(u0, 1, k)
    z, t = S.z_of(mix(u0, 1, c.U)), c.V
    skin(c, z)
    body = smooth(-3.6, -5.6, z)
    c.lay(body * .7 + .3 * smooth(.45, .5, t), GRAPHITE, .42)
    flank = [(.8, 0), (.8, .290)] + RAIL[1:] + TAIL_EDGE[1:]
    m, d = white(c, [flank], .016, .030, 51)
    seams = [SIDE_SEAM, L['cross1'], L['cross1b'], L['cross2'], L['cross3'], L['cross4'], L['cross5'], [(-.30, .10), (-.33, .19)], [(-.52, .245), (-.70, .305)],
             [(-2.36, .2945), (-2.55, .352)], [(-4.12, .324), (-4.30, .39)]]
    c.groove(seams, .0115, .013, .90)
    c.groove([[(.35, .125), (-1.0, .155), (-2.6, .195), (-5.0, .245)]], .007, .005, .38)
    c.panels(m, seed=5)
    for poly, slats in ((SLOT1, .0), (SLOT2, .15), (SLOT3, 0), (SLOT4, 0), (SLOT5, .16)):
        g = c.area(poly)
        c.lay(g, GRAPHITE * .8, .30)
        q = c.pit(poly, g, .030, .02)
        if poly is SLOT1:
            for w in (L['vent1a'], L['vent1b']):
                inner = c.area(w)
                c.lay(inner, VENT, .05)
                c.pit(w, inner, .03, .012)
                c.louvres(inner, (z + 3.0 * (t - .24)) / .17, GRAPHITE * 1.2, VENT, .03, .5)
        elif slats:
            c.louvres(g * smooth(.022, .032, q), (z + 2.0 * (t - .30)) / slats, GRAPHITE * 1.4, VENT, .04, .45)
        else:
            c.lay(g * smooth(.02, .03, q), VENT, .05)
        m = m * (1 - g)
    # ---- the dark tail: long plates, an arrow in the colours of the bow
    c.groove([soft([(a, 0), (a - .10, .3), (a - .02, .6), (a, 1)]) for a in (-6.6, -7.55, -8.5, -10.35)]
             + [[(-6.1, .46), (-11.6, .50)], [(-5.7, .24), (-6.6, .22), (-11.6, .22)], [(.35, .60), (-2.6, .62), (-6.6, .70), (-11.6, .74)],
                [(-.8, .50), (-.95, .62)], [(-2.4, .47), (-2.6, .62)], [(-4.2, .47), (-4.4, .66)]], .0125, .012, .80)
    arrow = lambda a, w: [(a, 0), (a - .62, .46), (a - .10, 1), (a - w - .10, 1), (a - w - .62, .46), (a - w, 0)]
    wm, wd = white(c, [arrow(-8.62, .44)], .012, .026, 61)
    om, od = orange(c, arrow(-9.10, .20))
    # ---- belly
    c.groove([[(.6, .737), (.2, .74), (-1.2, .775), (-1.6, 1.0)]], .013, .013, .85)
    c.groove([[(-.55, .757), (-.7, 1.0)]], .011, .010, .8)
    pts = []
    r = np.random.default_rng(9)
    for a in np.arange(.15, -5.3, -.62):
        s = float(np.interp(-a, [-p[0] for p in SIDE_SEAM], [p[1] for p in SIDE_SEAM]))
        pts += [(a + r.uniform(-.08, .08), s - .022 - r.uniform(0, .006)), (a + r.uniform(-.2, .2), s - .075 - r.uniform(0, .03))]
        lo = float(np.interp(-a, [-p[0] for p in RAIL], [p[1] for p in RAIL]))
        if lo - s > .03:
            pts.append((a + r.uniform(-.08, .08), (s + lo) / 2))
    dark = [SLOT1, SLOT2, SLOT3, SLOT4, SLOT5]
    pts = [p for p in pts if not any(inside((p[0] + a, p[1] + b), dark) for a in (-.05, .05) for b in (-.012, .012))]
    c.bolts(pts, .021)
    c.bolts([(a, b) for a in (-6.7, -7.65, -8.55, -10.45) for b in (.08, .19, .33, .43, .53, .64, .8)], .020, head=(.16, .18, .21))
    c.chips(d, m, .05, .22, seed=8)
    c.chips(wd, wm, .05, .16, seed=9)
    c.finish()
    return c, z, t


# ----------------------------------------------------------------- other parts
SURF = {s.name: s for s in S.surfaces(whole=True)}


def on(name, k=2, seed=1):
    s = SURF[name]
    return Canvas(s.island, s.fn, s.uvrect, flip=s.flip, turn=s.turn, k=k, seed=seed)


# The camera of the logo, solved on both turbine rings and the hull outline.
CAM_F = 2554.152
CAM_R = np.array([[.9125267, -.02130541, -.40846187], [.11320479, -.94647507, .30227407], [-.39303906, -.322073, -.8612719]])
CAM_T = -CAM_R @ np.array([7.1646, 4.7661, 15.1373])


# Parts the logo shows, and on which side of the ship.
SEEN = {'hull_front': (1,), 'hull_rear': (1,), 'deck': (1,), 'tower': (1,), 'cap': (1,), 'mast0': (1,), 'mast1': (1,), 'mast2': (1,), 'ridge': (1,),
        'cowl': (1, -1), 'pylon_front': (1,), 'pylon_top': (1,), 'sleeve': (1,), 'wing_top': (1,), 'wing_low': (1,)}
# The parts the light is read from: the nose on both sides and flat tops.
# Paint for a place of its own: (part it is taken from, how far u and v go, sides seen).
PATCHES = {'nose': ('hull_front', S.NOSE_U, S.GLASS_T, (-1,))}
LIT_BY = {'hull_front': (1, -1), 'hull_rear': (1,), 'deck': (1,), 'cowl': (1, -1), 'wing_top': (1,)}
# Water and bubbles in front of the ship, in pixels of the logo.
HIDE = [
    [(985, 690), (1040, 668), (1105, 640), (1150, 610), (1180, 585), (1200, 590), (1215, 560), (1254, 480), (1254, 1254), (965, 1254), (965, 730)],
    [(1212, 330), (1254, 330), (1254, 600), (1175, 600), (1185, 565), (1212, 520), (1226, 470), (1226, 420)],
    [(1146, 200), (1254, 200), (1254, 335), (1182, 335), (1158, 300)],
    [(955, 300), (1000, 262), (1050, 262), (1035, 292), (1000, 303), (965, 318)],
    [(395, 238), (440, 254), (480, 267), (520, 282), (548, 299), (600, 262), (600, 180), (395, 180)],
    [(1000, 200), (1160, 200), (1160, 262), (1050, 262), (1000, 240)],
]


def logo_at(P):
    """Colours of the logo at 3D points."""
    from logo import PICTURE, SIZE
    from PIL import Image
    from scipy.ndimage import map_coordinates
    im = np.asarray(Image.open(PICTURE).convert('RGB'), 'f4') / 255
    q = P @ CAM_R.T + CAM_T
    x, y = SIZE / 2 + CAM_F * q[..., 0] / q[..., 2], SIZE / 2 + CAM_F * q[..., 1] / q[..., 2]
    return np.stack([map_coordinates(im[..., k], [y, x], order=1, mode='nearest') for k in range(3)], -1)


def visor(k=2):
    """The amber bridge glass, taken from the logo itself."""
    s = SURF['visor']

    def coords(z, t):
        a, b = S.glass_low(t), S.glass_top(t)
        return np.clip(t / S.GLASS_T, 0, 1), np.clip((a - z) / (a - b), 0, 1)
    c = Canvas(s.island, s.fn, coords=coords, k=k)
    t = c.U * S.GLASS_T
    a, b = S.glass_low(t), S.glass_top(t)
    z = mix(a, b, c.V)
    m = c.area(GLASS_LOW + rev(GLASS_TOP))
    lit = logo_at(c.P)
    # Behind the glass the patch still covers the dark end of its frame.
    c.lay(np.ones_like(c.h), np.clip(lit * np.where(m > .5, 1.04, .85)[..., None], 0, 1), 0)
    d = c.line([GLASS_LOW, GLASS_TOP], .12)
    c.rgb *= (1 - .55 * m * np.exp(-(d / .016) ** 2))[..., None]
    return c


def deck(k=2):
    s = SURF['deck']
    zf, zb = S.DECK
    c = Canvas(s.island, s.fn, coords=lambda z, v: ((zf - z) / (zf - zb), v), flip=s.flip, k=k, seed=4)
    z, v = mix(zf, zb, c.U), c.V
    c.lay(np.ones_like(c.h), GRAPHITE * .70, .46)
    c.rgb *= (1 + .10 * c.cloud(.5) + .06 * c.cloud(.08))[..., None]
    front = smooth(1.22, 1.27, z) * (v < .7)
    c.lay(front, WHITE, WHITE_GLOSS)  # the dome runs on to the foot of the deck
    # fold and orange edge
    band = smooth(.695, .705, v)
    c.lay(band, ORANGE, .14)
    c.rgb *= (1 + band * .06 * c.cloud(.5, seed=31))[..., None]
    c.groove([[(zf, .70), (zb, .70)]], .010, .008, .75)
    c.groove([[(zf, .985), (zb, .985)]], .012, .008, .85)
    # the big intake
    scoop = [(1.06, 0), (1.05, .40), (.95, .47), (.44, .42), (.30, .33), (.27, 0), (.27, -.05), (1.06, -.05)]
    g = c.area(scoop)
    c.lay(g, VENT, .05)
    q = c.line([scoop[:6]], .3)
    c.h -= g * .06 * smooth(0, .03, q)
    c.louvres(g * smooth(.045, .06, q), z / .105, GRAPHITE * 1.5, VENT, .05, .40, .35)
    rim = np.exp(-((q - .012) / .011) ** 2) * (1 - g)
    c.rgb += (rim * .42)[..., None] * rgb(.95, 1, 1.05)
    c.h += .012 * np.exp(-((q - .018) / .022) ** 2) * (1 - g)
    # the small hatch behind it
    hat = [(-.33, -.05), (-.33, .22), (-.42, .32), (-.98, .27), (-1.08, .18), (-1.08, -.05)]
    g = c.area(hat)
    q = c.line([hat], .3)
    c.lay(g, VENT, .05)
    c.h -= g * .035 * smooth(0, .02, q)
    c.louvres(g * smooth(.04, .055, q), z / .085, GRAPHITE * 1.4, VENT, .035, .42, .3)
    rim = np.exp(-((q - .014) / .012) ** 2) * (1 - g)
    c.rgb += (rim * .26)[..., None] * rgb(.9, 1, 1.1)
    c.h += .012 * np.exp(-((q - .02) / .022) ** 2) * (1 - g)
    c.groove([[(.10, 0), (.06, .70)], [(-1.28, 0), (-1.34, .70)]], .011, .010, .8)
    c.groove([[(-.02, .72), (-.14, 1)], [(-1.55, .72), (-1.68, 1)]], .010, .006, .7)
    c.bolts([(.22, .58), (-.08, .58), (-1.16, .55), (-1.46, .55), (-.08, .15), (-1.20, .12), (-1.46, .12), (1.25, .45), (1.25, .15)], .020, head=(.10, .13, .17))
    c.bolts([(.62, .84), (-.35, .84), (-1.9, .84)], .016, head=(.34, .10, .02))
    d = np.minimum(c.line([[(zf, .70), (zb, .70)], [(zf, .985), (zb, .985)]], .1), .1)
    c.chips(d, band, .04, .08, (.12, .05, .03), 19)
    return c.finish()


def tower(k=2):
    c = on('tower', k, 5)
    u, v = c.U, c.V
    c.lay(np.ones_like(c.h), GRAPHITE * .58, .46)
    c.rgb *= (1 + .10 * c.cloud(.5) + .07 * c.cloud(.06))[..., None]
    stripe_l = [(.22, .10), (.255, .195), (.33, .21), (.41, .26), (.46, .32), (.50, .39), (.54, .52), (.595, .68), (.61, .70)]
    stripe_r = [(.47, .02), (.495, .15), (.55, .24), (.61, .315), (.625, .40), (.665, .60), (.69, .65)]
    plate = [(.245, .10), (.265, .195), (.31, .42), (.335, .45), (.42, .62), (.44, .68), (.50, .90), (.54, 1.05), (1.03, 1.05), (1.03, .70)] + rev(stripe_l)
    m, d = white(c, [plate], .014, .026, 71)
    om, od = orange(c, stripe_l + [(.96, .69), (.99, .665), (.97, .645)] + rev(stripe_r))
    c.lay(c.area([(.695, .652), (.745, .65), (.752, .678), (.70, .682)]), WHITE, .15)
    c.groove([[(.33, .41), (.42, .425), (.50, .395)], [(.70, .70), (.78, 1)], [(.80, .70), (.88, 1)], [(.52, .74), (.56, 1)]], .009, .009, .80)
    slit = [(.452, .695), (.470, .690), (.507, .88), (.500, .90)]
    c.lay(c.area(slit), VENT, .05)
    # recessed panel with upright ribs
    win = [(.690, .605), (.915, .605), (.925, .345), (.655, .345)]
    g = c.area(win)
    q = c.pit(win, g, .035, .02)
    c.lay(g, GRAPHITE * .8, .35)
    c.louvres(g * smooth(.03, .042, q) * (1 - smooth(.79, .80, u)), u / .046, GRAPHITE * 1.25, VENT, .032, .34, .35)
    c.groove([[(.61, .285), (.96, .27)], [(0, .33), (.20, .375), (.305, .42)], [(.62, .30), (.64, .02)], [(.10, .37), (.10, .95)], [(.225, .40), (.235, .95)]], .009, .009, .75)
    door = [(-.02, .36), (.022, .36), (.022, .62), (-.02, .62)]
    g = c.area(door)
    c.pit(door, g, .03, .012)
    c.lay(g, VENT * 1.2, .5)
    c.bolts([(.395, .295), (.445, .495), (.29, .24), (.62, .80), (.74, .80), (.88, .80), (.95, .80)], .019)
    c.bolts([(.06, .22), (.16, .26), (.14, .50), (.19, .60), (.68, .14), (.80, .14), (.92, .14)], .016, head=(.10, .13, .17))
    c.chips(d, m, .05, .14, seed=8)
    return c.finish()


def cap(k=2):
    c = on('cap', k, 6)
    u, v = c.U, c.V
    c.lay(np.ones_like(c.h), GRAPHITE * .60, .50)
    c.rgb *= (1 + .10 * c.cloud(.4) + .06 * c.cloud(.05))[..., None]
    for a0, a1, b0, b1, l0, l1 in ((-.02, .30, .07, .29, .040, .232), (.935, 1.02, .10, .28, .962, 1.01)):
        band = [(a0, b0), (a1 - .02, b0), (a1, b0 + .05), (a1, b1 - .05), (a1 - .02, b1), (a0, b1)] if a0 < 0 else \
            [(a0 + .02, b0), (a1, b0), (a1, b1), (a0 + .02, b1), (a0, b1 - .05), (a0, b0 + .05)]
        g = c.area(band)
        c.pit(band, g, .03, .012)
        c.lay(g, VENT, .25)
        y = (b0 + b1) / 2
        slit = c.where(l0, l1, y - .048, y + .042, .006)
        halo = g * np.exp(-((v - y) / .07) ** 2) * smooth(l0 - .05, l0 + .01, u) * (1 - smooth(l1 - .01, l1 + .06, u))
        core = np.exp(-((v - y) / .022) ** 2)
        c.add += slit[..., None] * (rgb(1, .58, .02) + core[..., None] * rgb(0, .36, .42)) + (halo * .60)[..., None] * rgb(1, .38, .02)
        dots = c.where(l1 + .012, l1 + .022, y - .035, y + .03, .003)
        c.add += dots[..., None] * rgb(1, .5, .05)
    c.groove([[(0, .47), (1, .47)], [(.34, .30), (.45, .30), (.46, .12), (.52, .12)], [(.55, 0), (.55, .47)], [(.70, 0), (.70, .47)], [(.02, .36), (.30, .36)]], .008, .007, .75)
    c.groove([[(0, .60), (1, .60)], [(.30, .60), (.30, 1)], [(.72, .60), (.72, 1)]], .008, .007, .7)
    hat = [(.40, .68), (.60, .68), (.60, .92), (.40, .92)]
    g = c.area(hat)
    c.plate(hat, g, .012, .015)
    c.bolts([(.33, .55), (.50, .55), (.66, .55), (.08, .55), (.90, .55), (.50, .22), (.62, .32), (.76, .22), (.12, .40), (.36, .40)], .014, head=(.16, .18, .21))
    return c.finish()


def mast(i, k=2):
    c = on('mast%d' % i, k, 7 + i)
    c.lay(np.ones_like(c.h), GRAPHITE * .85, .42)
    for a in (.16, .30, .46, .62):
        c.rgb += (np.exp(-((c.U - a) / .012) ** 2) * .16)[..., None]
        c.ink *= 1 - .6 * np.exp(-((c.U - a - .03) / .014) ** 2)
    if i == 0:
        c.add += c.where(.64, .74, .0, 1, .01)[..., None] * rgb(.02, .10, .10)
    return c.finish()


def ridge(k=2):
    c = on('ridge', k, 8)
    u, v = c.U, c.V
    c.lay(np.ones_like(c.h), GRAPHITE * .7, .44)
    top = [(.04, -.05), (.06, .45), (.13, .62), (.25, .92), (.36, .90), (.45, .57), (.49, .54), (.66, .58), (.80, .66), (.92, .45), (1.0, -.05)]
    m, d = white(c, [top], .010, .022, 81)
    om, od = orange(c, [(.27, .74), (.34, .70), (.45, .57), (.49, .54), (.53, .64), (.56, .76), (.47, 1.03), (.33, 1.03)])
    for w in ([(.195, .33), (.265, .36), (.285, .47), (.245, .56), (.20, .46)], [(.305, .48), (.44, .50), (.435, .57), (.36, .675), (.285, .66), (.27, .59)]):
        g = c.area(w)
        c.pit(w, g, .02, .012)
        c.lay(g, rgb(.015, .035, .055), .60)
    c.groove([[(.145, -.05), (.155, .68)], [(.60, -.05), (.62, 1)], [(.80, -.05), (.82, 1)], [(.02, .30), (.02, 1)]], .009, .009, .8)
    c.bolts([(.10, .25), (.20, .18), (.40, .25), (.55, .25), (.70, .25), (.66, .50), (.88, .25)], .015)
    c.chips(d, m, .04, .14, seed=8)
    return c.finish()


def stern_light(k=2):
    c = on('stern', k, 9)
    c.add += rgb(1, .62, .16) * (1 - .45 * c.U[..., None])
    c.gloss *= 0
    return c


def cowl(k=2):
    """Shell of a turbine: u from lip to nozzle, v once around from the top, outside first."""
    c = on('cowl', k, 10)
    u, v = c.U, c.V
    c.lay(np.ones_like(c.h), GRAPHITE * .8, .42)
    c.rgb *= (1 + .10 * c.cloud(.7) + .06 * c.cloud(.08))[..., None]
    s1, s2, s3 = .150, .520, .900
    low = .2475  # the white ends level with the axis, below it the shell is dark
    band = [[(-.02, -.02), (s1, -.02), (s1, low), (-.02, low)], [(-.02, .885), (s1, .883), (s1, 1.02), (-.02, 1.02)]]
    upper = [(s1, .078), (s2 - .01, .078), (s2 + .01, .0), (s2 + .01, -.02), (s3, -.02), (s3, low), (s1, low), (s1, .196), (.46, .19), (s2 - .02, .13), (s2 - .02, .117), (s1, .118)]
    inner = [(s1, .888), (.33, .888), (.50, .875), (.66, .856), (s3, .832), (s3, 1.02), (s2 + .01, 1.02), (s2 - .01, .942), (s1, .945)]
    m, d = white(c, band + [upper, inner], .015, .028, 91)
    # orange: a flash outside, the long stripe inside
    o1, e1 = orange(c, [(s1, .118), (s2 - .02, .117), (s2 - .02, .133), (s1, .143)])
    o2, e2 = orange(c, [(-.02, .846), (.155, .848), (.20, .861), (.32, .8755), (.50, .8595), (.66, .841), (.835, .820), (.862, .834), (.66, .856), (.50, .875), (.33, .888), (-.02, .884)])
    c.lay(c.area([(.115, .189), (.205, .189), (.205, .196), (.115, .196)], [(.112, .231), (.21, .231), (.21, .238), (.112, .238)]), ORANGE, .1)
    # the dark roof panel and its vents
    roof = [[(s1, -.02), (s2 + .01, -.02), (s2 + .01, 0), (s2 - .01, .078), (s1, .078)], [(s1, .945), (s2 - .01, .942), (s2 + .01, 1.02), (s1, 1.02)]]
    r = c.area(*roof)
    c.lay(r, COAT * 1.5, .52)
    c.groove([roof[0][2:], [(s1, .945), (s2 - .01, .942), (s2 + .01, 1.0)]], .012, .012, .9)

    def vents(a0, a1, b0, b1, n, lean=.0, base=GRAPHITE * 1.2):
        p = [(a0, b0), (a1, b0 + lean), (a1, b1 + lean), (a0, b1)]
        g = c.area(p)
        q = c.pit(p, g, .03, .014)
        c.louvres(g * smooth(.008, .018, q), (v - b0 - lean * (u - a0) / (a1 - a0)) / (b1 - b0) * n, base, VENT, .03, .5, .3)
    vents(.27, .44, .020, .052, 3)
    vents(.27, .44, .952, .985, 3)
    side = [(s1 + .02, .150), (.445, .143), (.475, .160), (.44, .186), (s1 + .03, .188)]
    g = c.area(side)
    c.pit(side, g, .02, .014)
    c.lay(g, GRAPHITE * .7, .4)
    c.louvres(g * c.where(.21, .43, .152, .182, .01), (u - 1.6 * (v - .166)) / .036, GRAPHITE * 1.3, VENT, .025, .45, .3)
    # inside: recessed service panel with its orange post
    pan = [(.165, .735), (.80, .735), (.86, .815), (.66, .834), (.50, .852), (.32, .868), (.20, .854), (.165, .853)]
    g = c.area(pan)
    c.pit(pan, g, .025, .016)
    c.lay(g, GRAPHITE * .62, .42)
    post = c.area([(.170, .858), (.198, .858), (.222, .775), (.190, .775)])
    c.lay(post, ORANGE * .92, .12)
    c.louvres(c.where(.27, .40, .795, .85, .008) * g, (u - .9 * (v - .82)) / .030, GRAPHITE * 1.1, VENT, .025, .45, .3)
    c.groove([[(.45, .735), (.45, .855)], [(.62, .735), (.62, .84)]], .010, .010, .8)
    # seams all around and along
    c.groove([[(s1, 0), (s1, 1)], [(s2, .13), (s2, .74)], [(-.01, low), (s3, low)], [(s3, 0), (s3, 1)], [(.71, 0), (.71, .74)], [(.71, .85), (.71, 1)]], .012, .013, .92)
    c.groove([[(0, .013), (s3, .013)], [(0, .125), (s1, .125)], [(0, .38), (s3, .38)], [(0, .945), (s1, .945)], [(s2, .078), (s3, .074)],
              [(s2, .945), (s3, .945)], [(.30, .196), (.30, .38)], [(0, .56), (s3, .56)], [(0, .70), (s3, .70)]], .011, .011, .85)
    c.panels(m, seed=7)
    # belly vents
    vents(.24, .46, .47, .52, 4, 0, GRAPHITE * 1.1)
    c.bolts([(s1 - .022, x) for x in (.05, .098, .205, .915, .968)], .022)
    c.bolts([(.018, x) for x in (.07, .137, .22, .905, .98)], .017)
    c.bolts([(s1 + .03, .10), (.47, .098), (.73, .038), (.55, .11), (.86, .12), (.60, .225), (.80, .16), (s1 + .03, .915), (.48, .905), (.74, .885), (.55, .97), (.88, .97)], .019)
    c.bolts([(.18, .035), (.49, .035), (.18, .965), (.49, .965), (.23, .60), (.55, .66), (.85, .5), (.27, .29), (.60, .29), (.45, .36), (.7, .36), (.23, .44), (.85, .42)], .016, head=(.10, .13, .17))
    c.chips(d, m, .05, .16, seed=8)
    # dark hot end
    hot = smooth(s3 - .003, s3 + .003, u)
    c.lay(hot, GRAPHITE * .75, .45)
    c.rgb *= (1 - hot * .5 * (np.abs(((u - s3) / .025) % 1 - .5) < .10))[..., None]
    c.lay(c.where(s3 + .012, s3 + .035, .035, .075, .003), ORANGE * .9, .1)
    return c.finish()


def around(v):
    """1 at the foot of a turbine, 0 on top."""
    return .5 - .5 * np.cos(v * 2 * np.pi)


def lip(k=3):
    """u from the ring over the crest to the shell, v once around."""
    c = on('lip', k, 11)
    u, v = c.U, c.V
    c.lay(np.ones_like(c.h), GRAPHITE * .55, .55)
    # The shell's white and orange run on over the outer half of the lip.
    m = c.area([(.64, -.02), (1.05, -.02), (1.05, .2475), (.64, .2475)], [(.64, .884), (1.05, .884), (1.05, 1.02), (.64, 1.02)])
    c.lay(m, WHITE, WHITE_GLOSS)
    o = c.area([(.64, .846), (1.05, .846), (1.05, .884), (.64, .884)])
    c.lay(o, ORANGE, .14)
    c.groove([[(.62, 0), (.62, 1)]], .009, .010, .9)
    c.rgb += (np.exp(-((u - .575) / .022) ** 2) * (1 - .8 * around(v)) * .42)[..., None] * rgb(.92, 1, 1.05)
    c.groove([[(.64, a), (1.02, a)] for a in (.013, .125, .2475, .846, .884, .945)] + [[(.30, a), (.62, a)] for a in np.arange(0, 1, 1 / 8) + .04], .008, .007, .8)
    c.finish()
    near = np.exp(-u / .16)
    c.add += near[..., None] * TEAL * (.34 + .34 * around(v))[..., None]
    c.add += (np.exp(-((u - .50) / .05) ** 2) * (1 - m) * (1 - o) * .13)[..., None] * rgb(.7, 1, .95)
    return c


def ring(k=4):
    c = on('ring', k)
    core = np.exp(-((c.U - .5) / .36) ** 2)
    c.add += (.90 + .10 * around(c.V))[..., None] * TEAL + (core * (.62 + .30 * around(c.V)))[..., None] * rgb(1, .06, .14)
    return c


def duct(k=2):
    """Inner wall between ring and fan, lit by the ring."""
    c = on('duct', k, 12)
    f = around(c.V)
    c.add += rgb(.003, .030, .034) + ((.40 + .45 * f) * np.exp(-c.U / .10) + (.03 + .13 * f) * np.exp(-c.U / .40))[..., None] * TEAL
    c.add *= (1 - .5 * np.exp(-((c.U - .42) / .03) ** 2))[..., None]
    return c


def back(k=2):
    c = on('back', k, 13)
    c.add += rgb(.002, .012, .014) + (.05 * (1 - c.U) ** 2)[..., None] * TEAL
    return c


def blade(k=3):
    """u hub to tip, v front edge to back edge: a blade of the logo itself."""
    from scipy.ndimage import gaussian_filter, median_filter
    c = on('blade0', k, 14)
    # Taken from the blade right above the axis, clear of ring and bubbles.
    lit = median_filter(logo_at(S.blade(c.U * .88, c.V * .80, first=.960)), (3 * k, 3 * k, 1), mode='nearest')
    c.add += gaussian_filter(lit, (k * .6, k * .6, 0)) * (1 - .35 * smooth(.90, 1, c.U))[..., None]
    c.add += (np.exp(-(c.V / .030) ** 2) * (.10 + .22 * smooth(.1, .7, c.U)))[..., None] * rgb(.45, 1, .96)
    return c


def mist(k=2):
    c = on('mist', k)
    f = around(c.V)
    r = mix(.24, .953, c.U)
    a = (.03 + .46 * f ** 2) * np.exp(-(.953 - r) / (.05 + .11 * f)) + .06 * f * smooth(.24, .9, r)
    top = .40 * (1 - f) ** 1.5 * smooth(.24, .5, r)
    k = a + top * (1 - a)
    c.rgb[:] = rgb(.03, 1.0, .92) * (a / np.maximum(k, 1e-4))[..., None]
    c.alpha = np.clip(k, 0, 1).astype('f4')
    return c


def spinner(k=3):
    """Flat cone with turned rings."""
    c = on('spinner', k, 15)
    u = c.U
    c.lay(np.ones_like(c.h), rgb(.030, .075, .098), .82)
    c.rgb *= (1 + .16 * c.cloud(.012, stretch=60, seed=3))[..., None]
    c.groove([[(a, 0), (a, 1)] for a in (.36, .585)], .005, .006, .8)
    c.finish()
    for a, g in ((.385, .10), (.61, .16)):
        c.add += (np.exp(-((u - a) / .012) ** 2) * g)[..., None] * rgb(.55, 1, 1)
    c.gloss *= 1 - .45 * smooth(.57, .60, u)
    c.add += (.10 * smooth(.64, .80, u) + .16 * smooth(.80, 1, u))[..., None] * TEAL
    return c


def exit_ring(k=2):
    c = on('exit', k, 16)
    c.lay(np.ones_like(c.h), GRAPHITE * .8, 0)
    c.rgb += (.55 * smooth(.45, 1, c.U) ** 2)[..., None] * TEAL
    c.rgb += (np.exp(-((c.U - .10) / .05) ** 2) * .22)[..., None]
    return c


def vanes(k=2):
    c = on('vanes', k, 17)
    f = np.abs((c.V * 26 + .22 * c.U) % 1 - .5) * 2
    lit = .16 + .84 * smooth(.25, .75, f)
    c.add += (lit * (.55 + .45 * (1 - c.U)))[..., None] * TEAL * .95 + (lit * smooth(.7, 1, f))[..., None] * rgb(.35, .04, .08)
    return c


def core(k=2):
    c = on('core', k, 18)
    c.lay(np.ones_like(c.h), rgb(.10, .115, .135), .55)
    c.groove([[(a, 0), (a, 1)] for a in (.18, .40, .62)], .008, .008, .8)
    c.groove([[(.18, a), (.62, a)] for a in np.arange(10) / 10 + .03], .007, .007, .7)
    c.finish()
    c.add += (.55 * smooth(.80, 1, c.U))[..., None] * TEAL
    c.add += (.22 * (1 - smooth(0, .2, c.U)))[..., None] * TEAL
    return c


def heart(k=2):
    c = on('heart', k, 19)
    f = np.abs((c.V * 14) % 1 - .5) * 2
    c.add += (.70 + .30 * f)[..., None] * (TEAL + rgb(.55, .05, .12) * smooth(.1, .7, 1 - np.abs(c.U - .45) * 1.6)[..., None])
    return c


def plug(k=2):
    c = on('plug', k, 20)
    c.lay(np.ones_like(c.h), rgb(.075, .088, .105), .62)
    c.groove([[(a, 0), (a, 1)] for a in (.22, .36, .50, .64)], .008, .008, .75)
    c.finish()
    c.add += (.55 * np.exp(-c.U / .10))[..., None] * TEAL
    return c


def pylon_front(k=2):
    c = on('pylon_front', k, 21)
    u, v = c.U, c.V
    c.lay(np.ones_like(c.h), GRAPHITE * .55, .40)
    g = c.where(.08, .94, .14, .80, .015)
    c.h -= g * .04
    c.lay(g, VENT, .05)
    c.louvres(g, (u - .16 * (v - .5)) / .145, GRAPHITE * 1.2, VENT, .045, .52, .35)
    c.rgb += (np.exp(-((v - .055) / .014) ** 2) * .55)[..., None] * rgb(1, .95, .90)
    c.ink *= 1 - .8 * np.exp(-((v - .10) / .02) ** 2)
    return c.finish()


def pylon_top(k=2):
    """u front to back; v from the seam on the hull over the top, down the outer side."""
    c = on('pylon_top', k, 22)
    u, v = c.U, c.V
    c.lay(np.ones_like(c.h), GRAPHITE * .90, .42)
    c.rgb *= (1 + .10 * c.cloud(.4))[..., None]
    blue = rgb(.16, .33, .46)
    pads = [([(.035, .10), (.19, .06), (.21, .30), (.255, .50), (.24, .57), (.045, .60)], blue, .34), ([(.215, .05), (.285, .04), (.335, .44), (.30, .50), (.27, .50), (.225, .30)], WHITE * .80, .2),
            ([(.36, .05), (.58, .06), (.52, .40), (.41, .46)], blue * .9, .34), ([(.62, .06), (.95, .06), (.90, .30), (.60, .38)], GRAPHITE * 1.5, .40)]
    for p, col, gl in pads:
        g = c.area(p)
        c.lay(g, col, gl)
        c.plate(p, g, .010, .02)
    c.groove([[(0, .03), (1, .03)], [(.345, .04), (.38, .52)], [(.60, .04), (.57, .45)]], .012, .012, .9)
    # light edge along the shoulder
    e = np.exp(-((v - .655) / .018) ** 2) + .8 * np.exp(-((v - .72) / .012) ** 2)
    c.rgb += (e * .55 * (1 - .5 * u))[..., None] * rgb(1, 1, 1)
    c.bolts([(.06, .53), (.17, .53), (.06, .17), (.17, .14), (.44, .14), (.50, .30), (.70, .14), (.84, .14)], .016, head=(.10, .13, .17))
    c.rgb += (np.exp(-(u / .014) ** 2) * .35)[..., None] * rgb(1, .95, .9)
    return c.finish()


def pylon_low(k=2):
    c = on('pylon_low', k, 23)
    c.lay(np.ones_like(c.h), GRAPHITE * .7, .40)
    c.groove([[(.3, 0), (.3, 1)], [(.7, 0), (.7, 1)], [(0, .5), (1, .5)]], .011, .011, .8)
    return c.finish()


def sleeve(k=2):
    c = on('sleeve', k, 26)
    u, v = c.U, c.V
    c.lay(np.ones_like(c.h), GRAPHITE * .80, .50)
    c.rgb *= (1 + .10 * c.cloud(.3))[..., None]
    c.groove([[(.0, .5), (1, .5)], [(.22, 0), (.22, 1)], [(.80, 0), (.80, 1)]], .009, .010, .8)
    c.bolts([(.16, .3), (.16, .7), (.28, .3), (.28, .7), (.74, .3), (.74, .7)], .015, head=(.10, .13, .17))
    return c.finish()


def wing(name, k=2):
    """u root to tip, v nose to tail."""
    c = on(name, k, 24)
    u, v = c.U, c.V
    c.lay(np.ones_like(c.h), GRAPHITE * 1.05, .50)
    c.rgb *= (1 + .10 * c.cloud(.4) + .08 * c.cloud(.05, stretch=.3))[..., None]
    om, od = orange(c, [(.545, -.03), (.585, .365), (.90, .365), (.945, .40), (.952, .74), (1.03, .74), (1.03, -.03)])
    c.groove([[(.18, .385), (.90, .375), (.945, .41), (.955, .74), (.93, .96)], [(.30, .78), (.93, .80)], [(.30, .385), (.30, 1)], [(.24, .39), (.24, .66)]], .010, .011, .85)
    flap = [(.34, .82), (.92, .835), (.90, .985), (.34, .985)]
    c.plate(flap, c.area(flap), .008, .02)
    c.bolts([(.21, .22), (.40, .20), (.52, .20), (.21, .33), (.34, .44), (.60, .44), (.88, .44), (.34, .72), (.60, .73), (.90, .74), (.27, .48), (.27, .60)], .017, head=(.14, .16, .19))
    c.chips(np.minimum(od, .1), om, .04, .06, (.14, .05, .03), 17)
    c.finish()
    c.rgb += (np.exp(-(v / .022) ** 2) * .20)[..., None] * rgb(1, .95, .9)
    return c


def plane(k=2):
    c = on('plane_top', k, 25)
    u, v = c.U, c.V
    c.lay(np.ones_like(c.h), GRAPHITE * 1.0, .46)
    c.rgb *= (1 + .10 * c.cloud(.4))[..., None]
    m, d = white(c, [[(.36, -.03), (.42, .40), (.42, .74), (.70, .74), (.70, .40), (.64, -.03)]], .008, .02, 96)
    om, od = orange(c, [(.70, -.03), (.76, .40), (.76, 1.03), (1.03, 1.03), (1.03, -.03)])
    c.groove([[(.06, .74), (.76, .76)], [(.20, 0), (.20, 1)]], .009, .010, .85)
    c.bolts([(.12, .2), (.12, .6), (.28, .2), (.28, .6), (.48, .5), (.62, .5), (.5, .86), (.3, .86)], .014, head=(.14, .16, .19))
    return c.finish()


def halo(k=2):
    """Light around the ring, seen from the front."""
    c = on('halo', k)
    r = mix(*S.HALO, c.U)
    f = around(c.V)
    a = (.20 + .34 * f) * np.exp(-np.abs(r - .978) / .050) + (.10 + .20 * f) * np.exp(-((r - .978) / .15) ** 2)
    a *= smooth(0, .16, c.U) * (1 - smooth(.72, 1, c.U))
    c.rgb[:] = rgb(.04, 1.0, .92)
    c.alpha = a.astype('f4')
    return c


# ------------------------------------------------------------ what is mirrored
def _disc(n):
    a = (np.arange(n) + .5) / n * 2 - 1
    x, y = np.meshgrid(a * 1.04, -a * 1.04)
    r = np.hypot(x, y)
    f = np.minimum(1, .999 / np.maximum(r, 1e-6))
    x, y = x * f, y * f
    return x, y, np.sqrt(np.clip(1 - x * x - y * y, 0, 1)), np.minimum(r, 1)


def metal_light(n=252):
    """Turned steel: the light the logo shows around the cone of the fan."""
    from scipy.ndimage import gaussian_filter1d
    s, view = SURF['spinner'], np.stack([CAM_R[0], -CAM_R[1], -CAM_R[2]])
    u, v = np.meshgrid(np.linspace(.10, .30, 24), (np.arange(180) + .5) / 180, indexing='ij')
    m = (s.normals(u, v) @ view.T).mean(0)
    order = np.argsort(np.arctan2(m[:, 1], m[:, 0]))
    ang, col = np.arctan2(m[:, 1], m[:, 0])[order], logo_at(s.fn(u, v)).mean(0)[order]
    col = np.stack([gaussian_filter1d(np.interp(np.linspace(-np.pi, np.pi, 360, endpoint=False), ang, col[:, k], period=2 * np.pi), 2.5, mode='wrap') for k in range(3)], 1)
    x, y, z, r = _disc(n)
    a = (np.arctan2(y, x) + np.pi) / (2 * np.pi) * 360
    c = np.stack([np.interp(a, np.arange(361), np.r_[col[:, k], col[:1, k]]) for k in range(3)], -1)
    calm = np.sort(col, 0)[60:150].mean(0)
    k = smooth(.02, .26, r)[..., None]
    return np.clip((calm * (1 - k) + c * k) / .78, 0, 1).astype('f4')


PARTS = {
    'hull_front': lambda: hull_front()[0], 'hull_rear': lambda: hull_rear()[0], 'visor': visor, 'deck': deck, 'tower': tower, 'cap': cap,
    'mast0': lambda: mast(0), 'mast1': lambda: mast(1), 'mast2': lambda: mast(2), 'ridge': ridge, 'stern': stern_light, 'cowl': cowl,
    'lip': lip, 'ring': ring, 'duct': duct, 'back': back, 'blade0': blade, 'spinner': spinner, 'exit': exit_ring, 'vanes': vanes, 'core': core,
    'heart': heart, 'plug': plug, 'pylon_front': pylon_front, 'pylon_top': pylon_top, 'pylon_low': pylon_low,
    'mist': mist, 'sleeve': sleeve, 'wing_top': lambda: wing('wing_top'), 'wing_low': lambda: wing('wing_low'), 'plane_top': plane, 'halo': halo,
}
