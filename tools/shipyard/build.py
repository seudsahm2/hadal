"""Builds a hull: paint, light, the three game models and its pictures.

    python tools/shipyard/build.py rov7 paint [part ...]   repaint (all or some)
    python tools/shipyard/build.py rov7 light              read the light of the logo
    python tools/shipyard/build.py rov7 sheet              put the atlas together
    python tools/shipyard/build.py rov7 models             write the game's models
    python tools/shipyard/build.py rov7 portrait           draw its still picture
    python tools/shipyard/build.py rov7 proof              draw what the game must match

Work files stay in build/shipyard; only the finished assets are written to the
app.
"""
import importlib
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path.insert(0, str(HERE))
import export  # noqa: E402
import studio  # noqa: E402
from forge import mix  # noqa: E402
from logo import Light, Logo, basis, disc, fill, gather  # noqa: E402
from paint import Sheet  # noqa: E402

SHEET = 2048, 1024
MODELS = ROOT / 'assets' / 'models' / 'ships_lod'
IMAGES = ROOT / 'assets' / 'images'
PROOF = ROOT / 'test' / 'support' / 'hulls'
UNLIT = 'visor', 'ring', 'stern', 'vanes', 'heart', 'halo', 'mist', 'duct', 'back', 'blade0'


class Ship:
    def __init__(self, name):
        self.name = name
        self.shape = importlib.import_module(name + '_shape')
        self.paint = importlib.import_module(name + '_paint')
        self.work = ROOT / 'build' / 'shipyard' / name
        self.work.mkdir(parents=True, exist_ok=True)

    def paint_parts(self, names=()):
        surf = self.shape.surfaces()
        mesh = studio.assemble(surf, 'show', skip=('halo', 'mist'))
        lo, hi = mesh[0].min(0), mesh[0].max(0)
        centre, radius = (lo + hi) / 2, float(np.linalg.norm(hi - lo) / 2) * 1.02
        for n in names or self.paint.PARTS:
            t0 = time.time()
            c = self.paint.PARTS[n]()
            shade = None
            if n not in UNLIT:
                q = 4 if c.W * c.H > 400000 else 2
                P, N = c.P[::q, ::q], c.N[::q, ::q]
                o = studio.openness(P.reshape(-1, 3), N.reshape(-1, 3), mesh, centre, radius).reshape(P.shape[:2])
                o = np.asarray(Image.fromarray((o * 255).astype('f4')).resize((c.W, c.H), Image.BICUBIC), 'f4') / 255
                shade = np.clip(.16 + .84 * np.clip(o, 0, 1) ** .9, 0, 1)
            d = c.result(shade)
            np.savez(self.work / f'{n}.npz', box=c.box, **{k: v.astype('f4' if k == 'P' else 'f2') for k, v in d.items()})
            print(f'  {n} {time.time() - t0:.1f}s', flush=True)

    # --------------------------------------------------------------- the logo
    def part(self, n):
        d = np.load(self.work / f'{n}.npz')
        return {k: d[k] if k == 'box' else d[k].astype('f4') for k in d.files}

    def logo(self):
        if not hasattr(self, '_logo'):
            mesh = studio.assemble(self.shape.surfaces(), 'show', skip=('halo', 'mist'))
            p = self.paint
            self._logo = Logo(mesh, p.CAM_R, p.CAM_T, p.CAM_F, p.HIDE)
        return self._logo

    def light(self):
        """What the picture's water does to white paint and to glossy black."""
        from scipy.ndimage import gaussian_filter, minimum_filter
        k = self.logo()
        white, black, orange = [], [], []
        for n, sides in self.paint.LIT_BY.items():
            d = self.part(n)
            f, g = d['flat'], d['shine']
            calm = np.abs(d['c'] - f * d['c'].mean(-1, keepdims=True) / np.maximum(f.mean(-1, keepdims=True), 1e-3)).max(-1) < .08
            for sx in sides:
                m = np.array([sx, 1, 1], 'f4')
                col, w = k.see(d['P'] * m, d['N'] * m)
                v = k.turned(d['N'] * m)
                for kind, out in ((f.min(-1) > .5, white), ((f.max(-1) < .16) & (g > .35), black), ((f[..., 0] > .8) & (f[..., 2] < .1), orange)):
                    # The nose mirrors warm light; elsewhere warm means a lamp close by.
                    warm = 2.6 if out is black and n == 'hull_front' else 1.35
                    cold = (col[..., 0] < warm * col[..., 2] + .06) == (out is not orange)
                    on = minimum_filter((kind & calm).astype('u1'), 5).astype(bool) & (w > .8) & cold
                    out.append((v[on], col[on], w[on]))
        size = 64
        n, r = disc(size)
        cv, cc, cw = map(np.concatenate, zip(*black))
        a, h = gather(cv, cc, cw, size)
        coat = np.clip(gaussian_filter(fill(a, h, 1.0), (.6, .6, 0)) / self.paint.COAT_GLOSS, 0, 1)
        big = np.stack([np.asarray(Image.fromarray(coat[..., c]).resize((256, 256), Image.BICUBIC)) for c in range(3)], -1)
        light = Light(np.zeros((9, 3)), np.clip(big, 0, 1))
        wv, wc, ww = map(np.concatenate, zip(*white))
        a, h = gather(wv, wc, ww, size)
        on = h > 0
        g, W = self.paint.WHITE_GLOSS, np.asarray(self.paint.WHITE)
        y = (a[on] - g * light.mirror(n[on])) / ((1 - g) * W)
        # Below the ship no white is seen: the glowing wake lights it.
        low = np.array([[0, -1, 0], [.5, -.86, 0], [-.5, -.86, 0], [0, -.8, .6]], float)
        ov, oc, ow = map(np.concatenate, zip(*orange))
        a2, h2 = gather(ov, oc, ow, size)
        o2 = h2 > 0
        red = (a2[o2] - g * light.mirror(n[o2]))[:, 0] / ((1 - g) * self.paint.ORANGE[0])
        ks = []
        for c in range(3):
            X, Y, q = [basis(n[on]), basis(low)], [y[:, c], np.full(4, self.paint.WAKE[c])], [h[on], np.full(4, 14.)]
            if c == 0:  # orange paint shows how much red the water lets through
                X, Y, q = X + [basis(n[o2])], Y + [red], q + [h2[o2]]
            X, Y, q = map(np.concatenate, (X, Y, q))
            sol, k1 = q, None
            for _ in range(12):  # rather too bright than clipped: the paint can be darker, not brighter than white
                k1 = np.linalg.solve((X * sol[:, None]).T @ X + .6 * np.eye(9), (X * sol[:, None]).T @ Y)
                sol = q * np.where(Y > X @ k1, .82, .18)
            ks.append(k1)
        light.k = np.stack(ks, 1).astype('f4')
        light.save(self.work / 'light.npz')
        print('  white cells', int(on.sum()), 'orange cells', int(o2.sum()))
        return light

    @staticmethod
    def wide(a, w, P, size):
        """Average over about `size` ship units, only of the places in w."""
        from scipy.ndimage import gaussian_filter
        su, sv = [max(float(np.median(np.linalg.norm(np.gradient(P, axis=k), axis=-1))), 1e-4) for k in (1, 0)]
        s = size / sv, size / su
        g = gaussian_filter(w, s)
        return np.stack([gaussian_filter(a[..., k] * w, s) for k in range(3)], -1) / np.maximum(g, 1e-3)[..., None]

    def merged(self, d, sides, light):
        """The paint of one part, taken from the picture wherever it shows it."""
        c, a = d['c'], d['a'] if 'a' in d else 1 - d['g']
        if not sides:
            return c, a
        k, g0 = self.logo(), d['shine']
        got, sure, gloss = np.zeros_like(c), np.zeros(c.shape[:2], 'f4'), np.zeros(c.shape[:2], 'f4')
        for sx in sides:
            m = np.array([sx, 1, 1], 'f4')
            col, w = k.see(d['P'] * m, d['N'] * m)
            v = k.turned(d['N'] * m)
            mir = light.mirror(v)
            g = np.clip(np.minimum(g0, .96 * (col / (mir + .02)).min(-1)), 0, 1)
            p = np.clip((col - g[..., None] * mir) / ((1 - g)[..., None] * light.paint(v)), 0, 1)
            # The first side goes first, the other fills what it cannot see.
            q = w * (1 - sure)
            got += p * q[..., None]
            gloss += g * q
            sure += q
        got /= np.maximum(sure, 1e-5)[..., None]
        gloss /= np.maximum(sure, 1e-5)
        w = np.clip(sure, 0, 1)
        if 'keep' in d:
            w = w * (1 - d['keep'])
        # Lamps mirrored in black paint move with the eye. What the mirror
        # already shows must not stay behind in the paint.
        black = ((d['flat'].max(-1) < .16) & (g0 > .35)).astype('f4') * w
        low = self.wide(got, black, d['P'], .30)
        got = np.clip(got - (black * .85)[..., None] * np.maximum(low - .05, 0), 0, 1)
        return mix(c, got, w[..., None]), 1 - mix(1 - a, gloss, w)

    def patch(self, n):
        """A stretch of another part's paint, laid out for a place of its own."""
        from scipy.ndimage import map_coordinates
        src, u1, v1, sides = self.paint.PATCHES[n]
        d, i, j = self.part(src), self.shape.ISLAND[n], self.shape.ISLAND[self.shape.HOME[src]]
        box = d.pop('box')
        u, v = i.texels()
        x, y = j.uv(u * u1, v * v1)
        at = [y - .5 - box[1], x - .5 - box[0]]
        look = lambda a: map_coordinates(a, at, order=1, mode='nearest')
        out = {k: look(a) if a.ndim == 2 else np.stack([look(a[..., c]) for c in range(3)], -1) for k, a in d.items()}
        return (i.x, i.y, i.x + i.w, i.y + i.h), self.merged({k: a.astype('f4') for k, a in out.items()}, sides, light=self.lit)

    def sheet(self):
        self.lit = light = Light.load(self.work / 'light.npz')
        s = Sheet(*SHEET)
        for n in self.paint.PARTS:
            d = self.part(n)
            s.put(tuple(d['box']), *self.merged(d, self.paint.SEEN.get(n), light))
        for n in self.paint.PATCHES:
            box, look = self.patch(n)
            s.put(box, *look)
        for n, im in (('coat', light.coat), ('metal', self.paint.metal_light(self.shape.ISLAND['metal'].w))):
            i = self.shape.ISLAND[n]
            s.put((i.x, i.y, i.x + i.w, i.y + i.h), im, 1)
        x, y = self.shape.BLANK
        s.put((x - 24, y - 24, x + 24, y + 24), np.ones((48, 48, 3), 'f4'), 1)
        s.bleed()
        im = s.image()
        im.save(self.work / 'atlas.png', compress_level=1)
        return im

    def models(self):
        export.write(self.shape, Light.load(self.work / 'light.npz').k, Image.open(self.work / 'atlas.png'), MODELS, self.shape.MODEL)

    def portrait(self, w=1024, h=640, margin=.045):
        """The still picture of the ship on lists, cards and results."""
        az, el, roll, dist = self.shape.PORTRAIT
        a, e, r = np.radians((az, el, roll))
        ahead = -np.array([np.sin(a) * np.cos(e), np.sin(e), np.cos(a) * np.cos(e)])
        right = np.cross(ahead, [0, 1, 0])
        right /= np.linalg.norm(right)
        R = np.stack([right, np.cross(ahead, right), ahead])
        R = np.array([[np.cos(r), -np.sin(r), 0], [np.sin(r), np.cos(r), 0], [0, 0, 1]]) @ R
        mesh = studio.assemble(self.shape.surfaces(), 'show', skip=('halo', 'mist'))
        eye = (mesh[0].min(0) + mesh[0].max(0)) / 2 - ahead * dist
        q = (mesh[0] - eye) @ R.T
        x, y = q[:, 0] / q[:, 2], q[:, 1] / q[:, 2]
        W, H = 2 * w, 2 * h
        f = (1 - 2 * margin) * min(W / np.ptp(x), H / np.ptp(y))
        cx, cy = W / 2 - f * (x.min() + x.max()) / 2, H / 2 - f * (y.min() + y.max()) / 2
        light = Light.load(self.work / 'light.npz').k
        look = studio.Look(self.shape.surfaces(), self.shape.ISLAND, np.asarray(Image.open(self.work / 'atlas.png')), light, 'show', W, H)
        im = look.draw(R, -R @ eye, f, cx, cy, eye).astype('f4')
        # The picture holds premultiplied colour; PNG wants it plain.
        small = im.reshape(h, 2, w, 2, 4).mean((1, 3))
        small[..., :3] *= 255 / np.maximum(small[..., 3:], 1)
        file = IMAGES / f'ship_{self.shape.MODEL}.png'
        Image.fromarray(np.clip(small + .5, 0, 255).astype('u1')).save(file, optimize=True)
        print(f'  {file.name}: {file.stat().st_size // 1024} KB')

    def proof(self, w=480, h=320, back=20., up=5., focal=560.):
        """The hull with a true depth buffer, seen like test/painted_hull_test.dart sees it."""
        PROOF.mkdir(parents=True, exist_ok=True)
        fit = export.Frame(self.shape)
        light = Light.load(self.work / 'light.npz').k
        atlas = np.asarray(Image.open(self.work / 'atlas.png'))
        look = studio.Look(self.shape.surfaces(), self.shape.ISLAND, atlas, light, 'show', w, h)
        for name, yaw in (('bow', np.pi - .42), ('stern', .5)):
            c, s = np.cos(yaw), np.sin(yaw)
            # Shape (+X the shown side, +Y up, +Z bow) to the track (right, ahead, up).
            M = np.array([[c, s, 0], [-s, c, 0], [0, 0, 1]]) @ np.array([[-1, 0, 0], [0, 0, 1], [0, 1, 0]])
            C = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0.]])
            R = C @ M
            t = C @ -np.array([0, -back, up]) / fit.k - R @ fit.middle
            eye = -R.T @ t
            e = (eye - fit.middle) / np.linalg.norm(eye - fit.middle)
            ahead = -(M @ e)
            right = np.array([ahead[1], -ahead[0], 0]) / np.hypot(ahead[0], ahead[1])
            view = np.stack([right @ M, np.cross(right, ahead) @ M, e])
            im = look.draw(R, t, focal, w / 2, h / 2 - up * focal / back, eye, view=view)
            over = np.asarray(im, 'f4')[..., :3]  # premultiplied, so over black
            Image.fromarray(over.astype('u1')).save(PROOF / f'{self.name}_{name}.png', optimize=True)


if __name__ == '__main__':
    ship, what, *rest = sys.argv[1:]
    s = Ship(ship)
    if what == 'paint':
        s.paint_parts(rest)
    if what == 'light':
        s.light()
    if what in ('light', 'sheet'):
        s.sheet()
    if what == 'models':
        s.models()
    if what == 'portrait':
        s.portrait()
    if what == 'proof':
        s.proof()
