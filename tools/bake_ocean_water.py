"""Bake the v3 master ocean water volume into lean runtime layers.

Input:  art_source/v3_masters/ocean_water/ (hadal_master_ocean_water_system_v3.zip)
Output: assets/ocean_water/water_layers.json + water_layers.bin + <layer>.png

The designer tile (160 x 96 x 54 m, 21.7k verts, 15 textures) is atmosphere:
Snell's window ceiling, volumetric god rays, caustic projector sheets that
light the seabed, depth-absorption veils, 3-layer marine snow, rising
bubbles. The race renderer draws each layer as ONE textured, additive
drawVertices call (glow), chained tile after tile along the course, so:

* layers are kept as separate meshes with their own texture;
* the optional floor + kelp are dropped (the course has its own seabed) and
  so are the depth shell (the course fog does that) and the 8 %-alpha lens
  veils (the post-process shader does refraction);
* bubbles are tiny 3D spheres in the source - each becomes one camera-facing
  quad (same look at chase-camera range, ~1/20 of the vertices);
* the Snell's window sheet is decimated; particles are thinned to budget;
* textures are premultiplied (rgb x alpha) for additive drawing and
  downsized to 256 px.

Usage:  python -I tools/bake_ocean_water.py
"""

import io
import json
import os
import struct
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'tools'))
from bake_ship_lods import accessor, decimate, read_glb  # noqa: E402

SRC = os.path.join(ROOT, 'art_source', 'v3_masters', 'ocean_water', 'hadal_master_ocean_water_volume_hq.glb')
OUT = os.path.join(ROOT, 'assets', 'ocean_water')

# layer -> (source nodes, mode, budget). mode: mesh (budget = verts) |
# quads (budget = quads kept) | spheres (budget = bubbles kept, each -> one quad)
LAYERS = {
    # Budgets sized for a phone (the first cut cost ~4 ms/frame of CPU and
    # made the race stutter): ~2.3k verts per tile in total.
    'snell': (['Ocean_Surface_SnellsWindow_Ceiling'], 'mesh', 260),
    'caustics': (['Ocean_CausticProjector_LayerA'], 'mesh', 420),
    'godrays': (['Ocean_Volumetric_GodRays_GroupA', 'Ocean_Volumetric_GodRays_GroupB'], 'mesh', 620),
    'snow_near': (['Ocean_MarineSnow_NearFast'], 'quads', 90),
    'snow_mid': (['Ocean_MarineSnow_MidDrift'], 'quads', 80),
    'bubbles': (['Ocean_RisingBubbles_StreamA', 'Ocean_RisingBubbles_StreamB'], 'spheres', 60),
}
TEX_PX = 256


def texture(j, binary, mat, cache):
    pbr = mat.get('pbrMetallicRoughness', {})
    t = pbr.get('baseColorTexture') or mat.get('emissiveTexture')
    src = j['textures'][t['index']]['source']
    if src in cache:
        return cache[src]
    v = j['bufferViews'][j['images'][src]['bufferView']]
    im = Image.open(io.BytesIO(binary[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']])).convert('RGBA')
    im = im.resize((TEX_PX, TEX_PX), Image.LANCZOS)
    a = np.asarray(im, np.float64) / 255
    pm = a[..., :3] * a[..., 3:4]  # premultiplied: additive glow
    out = Image.fromarray((np.clip(pm, 0, 1) * 255).astype(np.uint8), 'RGB')
    cache[src] = out
    return out


def main():
    j, binary = read_glb(SRC)
    names = {n.get('name', ''): i for i, n in enumerate(j['nodes'])}
    os.makedirs(OUT, exist_ok=True)
    rng = np.random.default_rng(7)
    blob = bytearray()
    meta = {'tile_m': {'length_z': 160.0, 'width_x': 96.0, 'height_y': 54.0, 'floor_y': -4.0, 'surface_y': 44.0},
            'layers': []}
    tex_cache, tex_files = {}, {}
    total = 0
    for name, (nodes, mode, budget) in LAYERS.items():
        P_all, UV_all, T_all = [], [], []
        mat = None
        for nn in nodes:
            n = j['nodes'][names[nn]]
            prim = j['meshes'][n['mesh']]['primitives'][0]
            mat = j['materials'][prim['material']]
            P = accessor(j, binary, prim['attributes']['POSITION'])
            UV = accessor(j, binary, prim['attributes']['TEXCOORD_0'])
            T = accessor(j, binary, prim['indices']).astype(np.int64).reshape(-1, 3)
            if mode == 'mesh':
                ratio = min(1.0, budget / max(1, len(P) * len(nodes)))
                P2, T2, src = decimate(P, T, ratio) if ratio < 0.98 else (P, T, np.arange(len(P)))
                UV2 = UV[src]
                P, UV, T = P2, UV2, T2
            elif mode == 'quads':
                quads = len(P) // 4
                # budget = quads kept for this layer (spread over its nodes)
                want = min(quads, max(1, budget // len(nodes)))
                keep = np.sort(rng.choice(quads, want, replace=False))
                idx = (keep[:, None] * 4 + np.arange(4)).reshape(-1)
                remap = -np.ones(len(P), np.int64)
                remap[idx] = np.arange(len(idx))
                Tk = remap[T]
                T = Tk[(Tk >= 0).all(1)]
                P, UV = P[idx], UV[idx]
            else:  # spheres -> camera-facing quads (XY plane; the chase camera looks down +Z)
                # Connected components = bubbles.
                parent = np.arange(len(P))
                def find(a):
                    while parent[a] != a:
                        parent[a] = parent[parent[a]]
                        a = parent[a]
                    return a
                for t in T:
                    ra, rb, rc = find(t[0]), find(t[1]), find(t[2])
                    parent[rb] = ra
                    parent[rc] = ra
                roots = np.array([find(i) for i in range(len(P))])
                quadsP, quadsUV, quadsT = [], [], []
                comps = np.unique(roots)
                if budget and len(comps) > budget // len(nodes):
                    comps = np.sort(rng.choice(comps, budget // len(nodes), replace=False))
                for k, r in enumerate(comps):
                    pts = P[roots == r]
                    c = (pts.min(0) + pts.max(0)) / 2
                    rad = (pts.max(0) - pts.min(0)).max() / 2
                    base = len(quadsP)
                    for dx, dy, u, v in ((-1, -1, 0, 1), (1, -1, 1, 1), (1, 1, 1, 0), (-1, 1, 0, 0)):
                        quadsP.append([c[0] + dx * rad, c[1] + dy * rad, c[2]])
                        quadsUV.append([u, v])
                    quadsT += [[base, base + 1, base + 2], [base, base + 2, base + 3]]
                P, UV, T = np.array(quadsP), np.array(quadsUV), np.array(quadsT)
            T_all.append(T + sum(len(x) for x in P_all))
            P_all.append(P)
            UV_all.append(UV)
        P = np.concatenate(P_all).astype(np.float32)
        UV = np.concatenate(UV_all).astype(np.float32)
        T = np.concatenate(T_all).astype(np.uint16)
        total += len(P)
        tex = texture(j, binary, mat, tex_cache)
        key = id(tex)
        if key not in tex_files:
            tex_files[key] = f'tex_{len(tex_files)}.png'
            tex.save(os.path.join(OUT, tex_files[key]), optimize=True)
        pbr = mat.get('pbrMetallicRoughness', {})
        layer = {
            'name': name,
            'texture': tex_files[key],
            'emissive': [round(x, 3) for x in mat.get('emissiveFactor', [1, 1, 1])],
            'alpha': round(pbr.get('baseColorFactor', [1, 1, 1, 1])[3], 3),
            'vertices': int(len(P)),
            'triangles': int(len(T)),
        }
        for arr, key2 in ((P, 'pos'), (UV, 'uv'), (T.reshape(-1), 'idx')):
            while len(blob) % 4:
                blob.append(0)
            layer[key2] = [len(blob), int(arr.nbytes)]
            blob.extend(np.ascontiguousarray(arr).tobytes())
        meta['layers'].append(layer)
        print(f'{name:10} {len(P):5} verts {len(T):5} tris  {tex_files[key]}')
    open(os.path.join(OUT, 'water_layers.bin'), 'wb').write(bytes(blob))
    json.dump(meta, open(os.path.join(OUT, 'water_layers.json'), 'w'), indent=1)
    # Lens-shader caustics texture (screen-space), downsized.
    Image.open(os.path.join(ROOT, 'art_source', 'v3_masters', 'ocean_water', 'ocean_caustics_voronoi_1k.png')) \
        .convert('RGB').resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, 'lens_caustics.png'), optimize=True)
    print(f'total {total} verts, bin {len(blob) / 1e3:.0f} KB')


if __name__ == '__main__':
    main()
