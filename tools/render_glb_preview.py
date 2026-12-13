"""Offline reference renders of designer GLBs (textured, z-buffered).

    python tools/render_glb_preview.py <file.glb> <out.png> [yaw pitch dist]

Per-pixel UV texture sampling + Lambert light + emissive, so the result is
an honest picture of the original asset to compare the in-game bake with.
Blend (VFX) materials are composited additively after the opaque pass.
"""
import io
import math
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, __import__('os').path.dirname(__file__))
from ocean_glb import Glb, _local  # noqa: E402


def load(path):
    g = Glb(path)
    j = g.j
    mats = j.get('materials', [])
    out = []
    for ni, wm in g.world_mats().items():
        node = j['nodes'][ni]
        if 'mesh' not in node:
            continue
        if abs(np.linalg.det(wm[:3, :3])) < 1e-6:
            continue
        for p in j['meshes'][node['mesh']]['primitives']:
            at = p['attributes']
            pos = g.accessor(at['POSITION'])
            n = len(pos)
            uv = g.accessor(at['TEXCOORD_0']) if 'TEXCOORD_0' in at else np.zeros((n, 2))
            nrm = g.accessor(at['NORMAL']) if 'NORMAL' in at else np.zeros((n, 3))
            tri = g.accessor(p['indices']).astype(np.int64).reshape(-1, 3) if 'indices' in p else np.arange(n).reshape(-1, 3)
            mat = mats[p['material']] if 'material' in p else {}
            pbr = mat.get('pbrMetallicRoughness', {})
            tex = g.texture(pbr['baseColorTexture']['index']) if 'baseColorTexture' in pbr else None
            etex = g.texture(mat['emissiveTexture']['index']) if 'emissiveTexture' in mat else None
            p4 = np.c_[pos, np.ones(n)] @ wm.T
            nm = nrm @ np.linalg.inv(wm[:3, :3]).T
            nm /= np.maximum(np.linalg.norm(nm, axis=1, keepdims=True), 1e-9)
            out.append(dict(name=node.get('name', ''), mat=mat.get('name', ''), pos=p4[:, :3], nrm=nm, uv=uv, tri=tri,
                            base=np.array(pbr.get('baseColorFactor', [1, 1, 1, 1])), tex=tex, etex=etex,
                            emis=np.array(mat.get('emissiveFactor', [0, 0, 0])),
                            blend=mat.get('alphaMode') == 'BLEND'))
    return out


def render(parts, eye, target, W=960, H=600, fov=60, bg=(8, 20, 34), sun=(0.3, 1.0, 0.4), fog=0.0):
    eye = np.array(eye, float); target = np.array(target, float)
    f = target - eye; f /= np.linalg.norm(f)
    r = np.cross(f, [0, 1, 0]); r /= np.linalg.norm(r)
    u = np.cross(r, f)
    foc = W / 2 / math.tan(math.radians(fov) / 2)
    sun = np.array(sun) / np.linalg.norm(sun)
    img = np.zeros((H, W, 3)); img[:] = np.array(bg) / 255
    zb = np.full((H, W), np.inf)
    add = np.zeros((H, W, 3))
    for pass_ in (0, 1):
        for p in parts:
            if p['blend'] != (pass_ == 1):
                continue
            d = p['pos'] - eye
            cz = d @ f; cx = d @ r; cy = d @ u
            sx = W / 2 + cx / np.maximum(cz, 1e-3) * foc
            sy = H / 2 - cy / np.maximum(cz, 1e-3) * foc
            lam = p['light'] if 'light' in p else 0.35 + 0.65 * np.clip(p['nrm'] @ sun, 0, 1)
            for t in p['tri']:
                z = cz[t]
                if (z < 0.3).any():
                    continue
                xs, ys = sx[t], sy[t]
                x0, x1 = int(max(0, math.floor(xs.min()))), int(min(W - 1, math.ceil(xs.max())))
                y0, y1 = int(max(0, math.floor(ys.min()))), int(min(H - 1, math.ceil(ys.max())))
                if x0 > x1 or y0 > y1:
                    continue
                gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
                (ax, bx, cx_), (ay, by, cy_) = xs, ys
                den = (by - cy_) * (ax - cx_) + (cx_ - bx) * (ay - cy_)
                if abs(den) < 1e-9:
                    continue
                w0 = ((by - cy_) * (gx - cx_) + (cx_ - bx) * (gy - cy_)) / den
                w1 = ((cy_ - ay) * (gx - cx_) + (ax - cx_) * (gy - cy_)) / den
                w2 = 1 - w0 - w1
                m = (w0 >= -1e-4) & (w1 >= -1e-4) & (w2 >= -1e-4)
                if not m.any():
                    continue
                # perspective-correct
                iz = w0 / z[0] + w1 / z[1] + w2 / z[2]
                depth = 1 / iz
                uvp = (w0[..., None] * p['uv'][t[0]] / z[0] + w1[..., None] * p['uv'][t[1]] / z[1] +
                       w2[..., None] * p['uv'][t[2]] / z[2]) * depth[..., None]
                col = np.ones(gx.shape + (3,)) * p['base'][:3]
                if p['tex'] is not None:
                    th, tw, _ = p['tex'].shape
                    tx = np.clip((np.mod(uvp[..., 0], 1) * tw).astype(int), 0, tw - 1)
                    ty = np.clip((np.mod(uvp[..., 1], 1) * th).astype(int), 0, th - 1)
                    col = col * p['tex'][ty, tx]
                e = np.ones(gx.shape + (3,)) * p['emis']
                if p['etex'] is not None:
                    th, tw, _ = p['etex'].shape
                    tx = np.clip((np.mod(uvp[..., 0], 1) * tw).astype(int), 0, tw - 1)
                    ty = np.clip((np.mod(uvp[..., 1], 1) * th).astype(int), 0, th - 1)
                    e = e * p['etex'][ty, tx]
                elif not p['mat'].startswith('Emissive_'):
                    e = e * 0
                l = (w0 * lam[t[0]] + w1 * lam[t[1]] + w2 * lam[t[2]])[..., None]
                c = col * l + e
                if fog > 0:
                    k = np.exp(-depth * fog)[..., None]
                    c = c * k + np.array(bg) / 255 * (1 - k)
                ys_, xs_ = np.nonzero(m)
                yy, xx = ys_ + y0, xs_ + x0
                if pass_ == 0:
                    closer = depth[ys_, xs_] < zb[yy, xx]
                    yy, xx, ys_, xs_ = yy[closer], xx[closer], ys_[closer], xs_[closer]
                    zb[yy, xx] = depth[ys_, xs_]
                    img[yy, xx] = c[ys_, xs_]
                else:
                    vis = depth[ys_, xs_] < zb[yy, xx]
                    a = p['base'][3]
                    add[yy[vis], xx[vis]] += c[ys_[vis], xs_[vis]] * a * 0.35
    img = np.clip(img + add, 0, 1)
    return Image.fromarray((img * 255).astype(np.uint8))


if __name__ == '__main__':
    src, out = sys.argv[1], sys.argv[2]
    yaw = float(sys.argv[3]) if len(sys.argv) > 3 else 35
    pitch = float(sys.argv[4]) if len(sys.argv) > 4 else 25
    dist = float(sys.argv[5]) if len(sys.argv) > 5 else 1.6
    parts = load(src)
    allp = np.vstack([p['pos'] for p in parts if not p['blend']])
    c = (allp.min(0) + allp.max(0)) / 2
    rad = np.linalg.norm(allp.max(0) - allp.min(0)) / 2
    a, b = math.radians(yaw), math.radians(pitch)
    eye = c + rad * dist * np.array([math.sin(a) * math.cos(b), math.sin(b), math.cos(a) * math.cos(b)])
    render(parts, eye, c).save(out)
    print('wrote', out)
