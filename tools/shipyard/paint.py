"""Paint for the hulls.

A Canvas covers one surface on the atlas. It knows where every texel lies on
the real shape, so seams, bolts and bevels are laid out in ship units and keep
their size wherever the sheet is stretched. Relief is drawn as height and then
baked as light and shadow, which the game multiplies by its own light.
"""
import numpy as np
from PIL import Image, ImageDraw
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

from forge import mix, smooth, unit

KEY = unit([.38, .80, .46])


def tone(n):
    """The light the relief is baked for: open water above, sun from the front."""
    return .30 + .34 * (n[..., 1] * .5 + .5) + .46 * np.maximum(n @ KEY, 0)


def rgb(*c):
    return np.array(c, 'f4')


def soft(points, n=8):
    """A smooth curve through the points."""
    p = np.asarray(points, float)
    s = np.r_[0, np.cumsum(np.maximum(np.linalg.norm(np.diff(p, axis=0) * [1, 6], axis=1), 1e-6))]
    q = np.unique(np.concatenate([np.linspace(a, b, n) for a, b in zip(s, s[1:])]))
    return np.stack([PchipInterpolator(s, p[:, k])(q) for k in (0, 1)], 1)


def inside(p, polys):
    """Is the point in one of the outlines?"""
    for q in polys:
        hit = False
        for (x0, y0), (x1, y1) in zip(q, q[1:] + q[:1]):
            if (y0 > p[1]) != (y1 > p[1]) and p[0] < (x1 - x0) * (p[1] - y0) / (y1 - y0) + x0:
                hit = not hit
        if hit:
            return True
    return False


class Canvas:
    def __init__(self, island, point, rect=(0, 0, 1, 1), coords=None, flip=False, turn=False, k=2, seed=1):
        w1, h1 = island.w - 1, island.h - 1
        x0, x1 = int(np.floor(rect[0] * w1)), int(np.ceil(rect[2] * w1)) + 1
        y0, y1 = int(np.floor(rect[1] * h1)), int(np.ceil(rect[3] * h1)) + 1
        self.k, self.box = k, (island.x + x0, island.y + y0, island.x + x1, island.y + y1)
        self.W, self.H = (x1 - x0) * k, (y1 - y0) * k
        self._x = lambda u: ((rect[0] + u * (rect[2] - rect[0])) * w1 + .5 - x0) * k - .5
        self._y = lambda v: ((rect[1] + v * (rect[3] - rect[1])) * h1 + .5 - y0) * k - .5
        u = (((np.arange(self.W) + .5) / k + x0 - .5) / w1 - rect[0]) / (rect[2] - rect[0])
        v = (((np.arange(self.H) + .5) / k + y0 - .5) / h1 - rect[1]) / (rect[3] - rect[1])
        self.U, self.V = np.meshgrid(np.clip(u, 0, 1), np.clip(v, 0, 1))
        self.turn = turn
        if turn:
            self.U, self.V = self.V, self.U
        self.point, self.coords = point, coords or (lambda a, b: (a, b))
        self.P = np.asarray(point(self.U, self.V), 'f4')
        dx, dy = np.gradient(self.P, axis=1), np.gradient(self.P, axis=0)
        self.su = np.maximum(np.linalg.norm(dx, axis=-1), 2e-4)
        self.sv = np.maximum(np.linalg.norm(dy, axis=-1), 2e-4)
        self.tx, self.ty = dx / self.su[..., None], dy / self.sv[..., None]
        n = np.cross(self.tx, self.ty)
        self.N = unit(-n if flip != turn else n).astype('f4')
        self.keep = None  # where the logo must not paint over this
        self.unit = float(np.median(self.su)), float(np.median(self.sv))
        shape = self.U.shape
        self.rgb = np.zeros(shape + (3,), 'f4')
        self.gloss = np.zeros(shape, 'f4')
        self.h = np.zeros(shape, 'f4')
        self.ink = np.ones(shape, 'f4')          # dark lines, multiplied last
        self.add = np.zeros(shape + (3,), 'f4')  # light that needs no lamp
        self.alpha = None
        self.rand = np.random.default_rng(seed)
        self._flat = self.P.reshape(-1, 3)

    # ------------------------------------------------------------- geometry
    def px(self, pts):
        p = np.asarray(pts, float)
        u, v = self.coords(p[:, 0], p[:, 1])
        if self.turn:
            u, v = v, u
        return np.stack([self._x(np.asarray(u)), self._y(np.asarray(v))], 1)

    def space(self, pts):
        p = np.asarray(pts, float)
        return self.point(*self.coords(p[:, 0], p[:, 1]))

    def trail(self, pts, closed=False, step=.008):
        """The same line as many points on the true surface."""
        p = np.asarray(pts, float)
        if closed:
            p = np.concatenate([p, p[:1]])
        q = self.space(p)
        out = []
        for a, b, d in zip(p, p[1:], np.linalg.norm(np.diff(q, axis=0), axis=1)):
            n = max(2, int(d * 1.3 / step))
            out.append(a + (b - a) * np.linspace(0, 1, n, endpoint=False)[:, None])
        out.append(p[-1:])
        return self.space(np.concatenate(out))

    def near(self, points, reach):
        """Distance (and index) of the closest of the 3D points, up to reach."""
        d, i = cKDTree(points).query(self._flat, distance_upper_bound=reach, workers=-1)
        return np.minimum(d, reach).reshape(self.U.shape).astype('f4'), i.reshape(self.U.shape)

    def line(self, lines, reach=.12, closed=False):
        """Distance to a line or to the closest of several."""
        if np.ndim(lines[0][0]) == 0:
            lines = [lines]
        return self.near(np.concatenate([self.trail(q, closed) for q in lines]), reach)[0]

    def area(self, *polys):
        """Smooth-edged mask of one or more outlines."""
        s = 2
        im = Image.new('L', (self.W * s, self.H * s), 0)
        d = ImageDraw.Draw(im)
        for q in polys:
            d.polygon([(float(x + .5) * s, float(y + .5) * s) for x, y in self.px(q)], fill=255)
        a = np.asarray(im, 'f4').reshape(self.H, s, self.W, s).mean((1, 3)) / 255
        return a

    def where(self, a0, a1, b0, b1, r=.01):
        """Soft rectangle in surface parameters."""
        return (smooth(a0 - r, a0 + r, self.U) * (1 - smooth(a1 - r, a1 + r, self.U))
                * smooth(b0 - r, b0 + r, self.V) * (1 - smooth(b1 - r, b1 + r, self.V))).astype('f4')

    # ---------------------------------------------------------------- noise
    def cloud(self, size, stretch=1.0, seed=None):
        """Soft noise in -1..1 with features of about `size` units."""
        r = self.rand if seed is None else np.random.default_rng(seed)
        w = max(3, int(self.W * self.unit[0] / size / stretch) + 2)
        h = max(3, int(self.H * self.unit[1] / size) + 2)
        a = r.random((h, w)).astype('f4') * 255
        im = Image.fromarray(a).resize((self.W, self.H), Image.BICUBIC)
        return np.asarray(im, 'f4') / 127.5 - 1

    def sunnet(self, picture, size=2.9):
        """The net of light under waves, thrown on the shape from above."""
        from scipy.ndimage import map_coordinates
        n = picture.shape[0]
        x, y = self.P[..., 0] / size * n, (self.P[..., 2] * .78 - self.P[..., 1] * .62) / size * n
        a = map_coordinates(picture, [y % n, x % n], order=1, mode='grid-wrap')
        return a * smooth(-.10, .60, self.N[..., 1] * .78 + self.N[..., 2] * .40).astype('f4')

    def dust(self, seed=None):
        r = self.rand if seed is None else np.random.default_rng(seed)
        return r.standard_normal(self.U.shape).astype('f4')

    # ------------------------------------------------------------- material
    def lay(self, mask, colour, gloss=None):
        m = np.asarray(mask, 'f4')
        self.rgb += (np.asarray(colour, 'f4') - self.rgb) * m[..., None]
        if gloss is not None:
            self.gloss += (gloss - self.gloss) * m

    def tint(self, f):
        self.rgb *= np.asarray(f, 'f4')[..., None]

    # --------------------------------------------------------------- relief
    def plate(self, poly, mask, height=.014, bevel=.028):
        """Raise an armour plate with a rounded edge; returns the edge distance."""
        d = self.line(poly, reach=.30, closed=True)
        k = np.clip(d / bevel, 0, 1)
        self.h += mask * height * np.sqrt(np.clip(1 - (1 - k) ** 2, 0, 1))
        return d

    def pit(self, poly, mask, depth=.05, wall=.02):
        d = self.line(poly, reach=.30, closed=True)
        self.h -= mask * depth * smooth(0, wall, d)
        return d

    def groove(self, lines, width=.013, depth=.012, ink=.85):
        d = self.line(lines, reach=width * 5)
        g = np.exp(-(d / width) ** 2)
        self.h -= depth * g
        self.ink *= 1 - ink * np.exp(-(d / (width * .78)) ** 2)
        # Dirt gathers beside a seam.
        self.rgb *= (1 - .15 * np.exp(-d / (width * 2.6)))[..., None]
        return d

    def panels(self, mask, spread=.045, seed=3):
        """Every plate between the seams gets its own faint tone."""
        from scipy.ndimage import label
        lab, n = label((mask[::2, ::2] > .5) & (self.ink[::2, ::2] > .62))
        t = np.random.default_rng(seed).uniform(-spread, spread, n + 1).astype('f4')
        t[0] = 0
        t = np.repeat(np.repeat(t[lab], 2, 0), 2, 1)[:self.H, :self.W]
        self.rgb *= (1 + t * mask)[..., None]

    def bolts(self, pts, r=.034, head=(.17, .185, .21), mark=None):
        d, _ = self.near(self.space(pts), r * 1.9)
        q = d / r
        inside = 1 - smooth(.92, 1.08, q)
        self.lay(inside, head, .30)
        cup = np.exp(-((q - .86) / .16) ** 2)
        self.h += np.where(q < .72, .45 * r * np.sqrt(np.clip(1 - (q / .74) ** 2, 0, 1)), 0) - .55 * r * cup
        self.ink *= 1 - .88 * cup
        # The rim of the hole catches light.
        self.h -= .25 * r * np.exp(-((q - 1.12) / .12) ** 2)

    def louvres(self, mask, s, slat, dark=(.012, .016, .022), depth=.05, gap=.42, gloss=.25):
        """Slats over the running number s (one per unit)."""
        f = s - np.floor(s)
        face = smooth(gap - .05, gap + .03, f)
        self.lay(mask, dark, 0)
        self.lay(mask * face, slat, gloss)
        self.h += mask * depth * (face * (1 - .75 * (f - gap) / (1 - gap)) - .5)
        lip = np.exp(-((f - gap - .05) / .05) ** 2)
        self.rgb += (mask * lip * .20)[..., None]

    def chips(self, d, mask, reach=.05, amount=.5, colour=(.10, .11, .13), seed=7):
        """Paint knocked off along edges: d = distance to the edge."""
        n = .62 * self.cloud(.045, seed=seed) + .5 * self.cloud(.018, seed=seed + 1)
        c = smooth(.52, .60, n + amount * np.exp(-(d / reach) ** 2) - .35) * mask
        self.lay(c, colour, .02)
        self.h -= .004 * c
        return c

    # --------------------------------------------------------------- output
    def finish(self, shade=1.0, sparkle=.35):
        """Bake the relief; returns the canvas for more paint."""
        self.flat, self.shine = self.rgb.copy(), self.gloss.copy()
        gx = np.gradient(self.h, axis=1) / self.su
        gy = np.gradient(self.h, axis=0) / self.sv
        gx, gy = np.clip(gx, -1.6, 1.6), np.clip(gy, -1.6, 1.6)
        n = unit(self.N - gx[..., None] * self.tx - gy[..., None] * self.ty)
        q = (tone(n) + .05) / (tone(self.N) + .05)
        q = np.clip(q, .25, 2.4)
        s = (.022 / self.unit[1], .022 / self.unit[0])
        cavity = np.exp(-22 * np.maximum(gaussian_filter(self.h, s) - self.h, 0))
        self.rgb *= (np.where(q > 1, 1 + (q - 1) * shade, q ** shade) * cavity)[..., None]
        self.rgb += (sparkle * np.clip(q - 1.12, 0, .8))[..., None] * rgb(1, .98, .95)
        self.gloss *= np.clip(cavity * np.minimum(1, q), 0, 1)
        self.rgb *= self.ink[..., None]
        self.gloss *= self.ink
        return self

    def small(self, a):
        k = self.k
        return a.reshape(self.H // k, k, self.W // k, k, *a.shape[2:]).mean((1, 3))

    def result(self, shadow=None):
        """Everything the sheet needs, at atlas size."""
        c, g = self.rgb, self.gloss
        if shadow is not None:
            c, g = c * shadow[..., None], g * np.clip(shadow, 0, 1)
        out = dict(c=np.clip(self.small(c + self.add), 0, 1), g=self.small(g), P=self.small(self.P), N=unit(self.small(self.N)))
        if self.alpha is not None:
            out['a'] = self.small(self.alpha)
        if self.keep is not None:
            out['keep'] = self.small(self.keep)
        if hasattr(self, 'flat'):
            out['flat'], out['shine'] = np.clip(self.small(self.flat), 0, 1), self.small(self.shine)
        return out


class Sheet:
    """The atlas: colour and cover."""

    def __init__(self, w, h):
        self.c = np.zeros((h, w, 3), 'f4')
        self.a = np.ones((h, w), 'f4')
        self.used = np.zeros((h, w), bool)

    def put(self, box, c, a):
        x0, y0, x1, y1 = box
        self.c[y0:y1, x0:x1], self.a[y0:y1, x0:x1], self.used[y0:y1, x0:x1] = c, a, True

    def bleed(self):
        """Fill the gaps with the closest paint, so small sizes stay clean."""
        from scipy.ndimage import distance_transform_edt
        i = distance_transform_edt(~self.used, return_distances=False, return_indices=True)
        self.c, self.a = self.c[tuple(i)], self.a[tuple(i)]

    def image(self):
        a = np.dstack([self.c, self.a])
        return Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype('u1'), 'RGBA')
