"""Reads light, reflections and paint out of the app logo.

The camera of the picture is known, so every place on a hull can be looked up
in it. Where the picture shows a surface well, the light of the picture is
taken off again and what remains is the paint itself, with every scratch.
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter, map_coordinates, maximum_filter, minimum_filter

import studio
from forge import smooth, unit

ROOT = Path(__file__).resolve().parents[2]
PICTURE = ROOT / 'branding' / 'hadal-master.png'
SIZE = 1254


def basis(n):
    """Nine smooth functions of a view normal (right, up, towards the eye)."""
    x, y, z = n[..., 0], n[..., 1], n[..., 2]
    return np.stack([np.ones_like(x), x, y, z, x * y, y * z, x * z, x * x - y * y, 3 * z * z - 1], -1)


class Logo:
    def __init__(self, mesh, R, t, f, hide=()):
        self.R, self.t, self.f = R, t, f
        self.eye = -R.T @ t
        self.im = np.asarray(Image.open(PICTURE).convert('RGB'), 'f4') / 255
        self.view = np.stack([R[0], -R[1], -R[2]])
        d = studio.distance(mesh, R, t, f, SIZE / 2, SIZE / 2, SIZE, SIZE)
        self.depth = d
        self.front = minimum_filter(d, 13)   # closest thing within six pixels
        self.behind = maximum_filter(d, 11)  # furthest one: an outline is near
        bad = np.zeros((SIZE, SIZE), 'f4')
        if hide:
            from PIL import ImageDraw
            m = Image.new('L', (SIZE, SIZE), 0)
            for q in hide:
                ImageDraw.Draw(m).polygon([tuple(p) for p in q], fill=255)
            bad = gaussian_filter(np.asarray(m, 'f4') / 255, 4)
        self.bad = bad

    def turned(self, n):
        return n @ self.view.T

    def see(self, P, N, rim=.45):
        """Colour of the picture at the points and how far it can be trusted."""
        q = P @ self.R.T + self.t
        x, y, z = SIZE / 2 + self.f * q[..., 0] / q[..., 2], SIZE / 2 + self.f * q[..., 1] / q[..., 2], q[..., 2]
        at = lambda a, o: map_coordinates(a, [y, x], order=o, mode='nearest')
        col = np.stack([at(self.im[..., k], 1) for k in range(3)], -1)
        face = -(N * unit(P - self.eye)).sum(-1)
        i, j = np.clip(np.round(y).astype(int), 0, SIZE - 1), np.clip(np.round(x).astype(int), 0, SIZE - 1)
        lean = np.sqrt(np.maximum(1 / np.maximum(face, .08) ** 2 - 1, 0))
        ok = (z < self.depth[i, j] + .05 + .012 * lean) & (z < self.front[i, j] + .22 + .06 * lean) & (self.behind[i, j] < z + rim + .06 * lean)
        ok &= (x > 3) & (x < SIZE - 4) & (y > 3) & (y < SIZE - 4)
        w = ok * smooth(.10, .32, face) * (1 - np.clip(at(self.bad, 1) * 1.5, 0, 1))
        return col, w.astype('f4')


class Light:
    """What the picture's water does to a surface: light on paint, mirror on gloss."""

    def __init__(self, k, coat):
        self.k, self.coat = np.asarray(k, 'f4'), coat

    def paint(self, n):
        return np.clip(basis(n) @ self.k, .02, 1).astype('f4')

    def mirror(self, n):
        h = self.coat.shape[0]
        x, y = (n[..., 0] / 1.04 * .5 + .5) * h - .5, (.5 - n[..., 1] / 1.04 * .5) * h - .5
        return np.stack([map_coordinates(self.coat[..., c], [y, x], order=1, mode='nearest') for c in range(3)], -1)

    def save(self, path):
        np.savez(path, k=self.k, coat=self.coat.astype('f2'))

    @staticmethod
    def load(path):
        d = np.load(path)
        return Light(d['k'], d['coat'].astype('f4'))


def disc(n):
    """View normals over the mirror picture."""
    a = (np.arange(n) + .5) / n * 2 - 1
    x, y = np.meshgrid(a * 1.04, -a * 1.04)
    r = np.hypot(x, y)
    f = np.minimum(1, .999 / np.maximum(r, 1e-6))
    x, y = x * f, y * f
    return np.stack([x, y, np.sqrt(np.clip(1 - x * x - y * y, 0, 1))], -1), np.minimum(r, 1)


def gather(n, col, w, size, keep=.5):
    """Middle colour of all samples that share a view normal; holes stay empty."""
    i = np.clip(((n[:, 0] / 1.04 * .5 + .5) * size).astype(int), 0, size - 1)
    j = np.clip(((.5 - n[:, 1] / 1.04 * .5) * size).astype(int), 0, size - 1)
    b = j * size + i
    lum = col @ np.array([.3, .55, .15], 'f4')
    order = np.lexsort((lum, b))
    b, col, w = b[order], col[order], w[order]
    out, full = np.zeros((size * size, 3), 'f4'), np.zeros(size * size, 'f4')
    cut = np.flatnonzero(np.diff(b)) + 1
    for s in np.split(np.arange(len(b)), cut):
        if len(s) < 3:
            continue
        a, e = int(len(s) * (.5 - keep / 2)), max(int(len(s) * (.5 + keep / 2)), int(len(s) * (.5 - keep / 2)) + 1)
        out[b[s[0]]] = col[s[a:e]].mean(0)
        full[b[s[0]]] = min(len(s) / 12, 1)
    return out.reshape(size, size, 3), full.reshape(size, size)


def fill(a, w, sigma):
    """Spread the known cells over the unknown ones, far ones ever softer."""
    out, have = np.zeros_like(a), np.zeros(w.shape, 'f4')
    for s in (sigma, 2 * sigma, 4 * sigma, 9 * sigma, 20 * sigma):
        g = gaussian_filter(w, s)
        v = np.stack([gaussian_filter(a[..., c] * w, s) for c in range(3)], -1) / np.maximum(g, 1e-6)[..., None]
        k = np.clip(g * 6, 0, 1) * (1 - have)
        out += v * k[..., None]
        have += k
    return out / np.maximum(have, 1e-6)[..., None]
