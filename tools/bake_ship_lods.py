"""Bake the 8 v3 ship GLBs into renderer-ready LODs (Phase V3-2, part 1).

The game draws ships with a CPU-lit software renderer (render/ship_model.dart),
so the designer hulls (12-36k verts, 4-9 tiled 2K textures, ability VFX meshes)
are baked into lean GLBs it can draw 4x per frame at 60 fps:

* VFX nodes hidden at rest (scale 0) and oversized always-on auras are
  stripped - ability visuals are drawn by the game's FX system from sockets.
* Tiled surface textures (UVs repeat up to 6x, which the renderer cannot do)
  are baked into per-vertex colour: material mean x factor, plus 35 % of the
  real texel at each vertex for wear/variation. No textures ship at all.
* Meshes are decimated to a per-LOD vertex budget (race / showcase).
* A root node normalises every hull to the same nose axis (+Z), centre and
  target length, so sim collision sizes stay meaningful.
* Node hierarchy, sockets and animations are kept (channels on stripped
  nodes removed), so later phases can animate parts and read sockets.

Usage:  python -I tools/bake_ship_lods.py
Output: assets/models/ships_lod/<id>.race.glb and <id>.show.glb + report.
"""

import io
import json
import os
import struct
import sys

import numpy as np
from PIL import Image
from scipy.spatial import cKDTree
import fast_simplification

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'tools'))
import v3_asset_catalog as cat  # noqa: E402

OUT_DIR = os.path.join(ROOT, 'assets', 'models', 'ships_lod')
REGISTRY = os.path.join(ROOT, 'assets', 'models', 'glb_registry.g.json')

# Instanced vertex budgets per LOD (the old jet: 6.3k and ran 4-up at 60 fps).
# `far`: rivals beyond ~140 px on screen (most of a race) - keeps 4-up
# racing cheap on low-end phones.
BUDGETS = {'far': 2200, 'race': 6500, 'show': 16000}

# Hulls built from many thin parts (the ROV's open frame) collapse into a
# blob at 6.5k; they get a larger race budget (one such ship ~ +3k verts).
RACE_BUDGET_OVERRIDE = {'tier1_rov7_reef_striker': 9500}
FAR_BUDGET_OVERRIDE = {'tier1_rov7_reef_striker': 3200}

# Hull length in model units after normalisation (old jet = 11.8). Heavier
# classes read a touch bigger on track; sim hitboxes are separate.
TARGET_LEN = {
    'tier1_rov7_reef_striker': 11.0,
    'tier2_uaf9_shadow_ray': 11.4,
    'tier3_vx1_abyssal_viper': 11.6,
    'tier4_s12_barracuda': 12.2,
    'tier5_kr5_crimson_mako': 12.4,
    'tier6_x13_cavitation_dart': 12.6,
    'tier7_tr7_manta_sovereign': 12.6,
    'tier8_ox1_trench_leviathan': 13.4,
}

TEXEL_MIX = 0.35
CT = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8, 5122: np.int16, 5120: np.int8}
NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}


# ----------------------------------------------------------------- glTF io

def read_glb(path):
    b = open(path, 'rb').read()
    jl = struct.unpack_from('<I', b, 12)[0]
    j = json.loads(b[20:20 + jl])
    bl = struct.unpack_from('<I', b, 20 + jl)[0]
    return j, b[28 + jl:28 + jl + bl]


def accessor(j, binary, i):
    a = j['accessors'][i]
    n = NC[a['type']]
    dt = np.dtype(CT[a['componentType']])
    count = a['count']
    if 'bufferView' not in a:
        out = np.zeros((count, n), np.float32)
    else:
        v = j['bufferViews'][a['bufferView']]
        off = v.get('byteOffset', 0) + a.get('byteOffset', 0)
        stride = v.get('byteStride', n * dt.itemsize)
        raw = np.frombuffer(binary, np.uint8, count=stride * (count - 1) + n * dt.itemsize, offset=off)
        out = np.ndarray((count, n), dt, raw, 0, (stride, dt.itemsize)).astype(np.float64)
        if a.get('normalized'):
            out = out / float(np.iinfo(dt).max)
    if 'sparse' in a:
        raise ValueError('sparse accessors not supported')
    return out


def quat_mat(q):
    x, y, z, w = q
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)],
    ])


def local_matrix(n):
    if 'matrix' in n:
        return np.array(n['matrix'], np.float64).reshape(4, 4).T
    m = np.eye(4)
    m[:3, :3] = quat_mat(n.get('rotation', [0, 0, 0, 1])) * np.array(n.get('scale', [1, 1, 1]))
    m[:3, 3] = n.get('translation', [0, 0, 0])
    return m


# ------------------------------------------------------------- analysis

def world_matrices(j):
    nodes = j['nodes']
    parent = {}
    for i, n in enumerate(nodes):
        for c in n.get('children', []):
            parent[c] = i
    cache = {}

    def w(i):
        if i not in cache:
            m = local_matrix(nodes[i])
            cache[i] = m if i not in parent else w(parent[i]) @ m
        return cache[i]

    return [w(i) for i in range(len(nodes))], parent


def subtree(j, i):
    out = [i]
    for c in j['nodes'][i].get('children', []):
        out += subtree(j, c)
    return out


def node_bounds(j, binary, world, ids):
    lo, hi = np.full(3, np.inf), np.full(3, -np.inf)
    for i in ids:
        n = j['nodes'][i]
        if 'mesh' not in n:
            continue
        for p in j['meshes'][n['mesh']]['primitives']:
            a = j['accessors'][p['attributes']['POSITION']]
            for corner in np.array(np.meshgrid(*zip(a['min'], a['max']))).T.reshape(-1, 3):
                q = world[i] @ np.append(corner, 1)
                lo, hi = np.minimum(lo, q[:3]), np.maximum(hi, q[:3])
    return lo, hi


def pick_stripped(j, binary, vfx_names):
    """VFX hidden at rest, or always-on VFX that balloon past the hull."""
    world, _ = world_matrices(j)
    names = {n.get('name', ''): i for i, n in enumerate(j['nodes'])}
    vfx = [names[v] for v in vfx_names if v in names]
    vfx_all = set()
    for v in vfx:
        vfx_all.update(subtree(j, v))
    hull_ids = [i for i in range(len(j['nodes'])) if i not in vfx_all]
    hlo, hhi = node_bounds(j, binary, world, hull_ids)
    hsize = hhi - hlo
    strip, why = set(), {}
    for v in vfx:
        n = j['nodes'][v]
        if any(abs(s) < 0.01 for s in n.get('scale', [1, 1, 1])):
            why[n['name']] = 'hidden at rest'
        else:
            lo, hi = node_bounds(j, binary, world, subtree(j, v))
            if np.all(np.isfinite(lo)) and np.any((hi - lo) > hsize * 1.15):
                why[n['name']] = 'oversized aura'
        if n['name'] in why:
            strip.update(subtree(j, v))
    # Transparent designer FX (wakes, halos, plumes) anywhere on the hull: the
    # game draws its own afterburners/trails, and this renderer can't do
    # additive translucency, so they'd read as solid cones.
    mats = j.get('materials', [])
    for i, n in enumerate(j['nodes']):
        if i in strip or 'mesh' not in n:
            continue
        prims = j['meshes'][n['mesh']]['primitives']
        if prims and all(mats[p.get('material', 0)].get('name', '').startswith('VFX_') for p in prims):
            strip.add(i)
            why[n.get('name', f'node{i}')] = 'designer FX material'
    return strip, why, (hlo, hhi)


# ---------------------------------------------------------- texture bake

def _image(j, binary, tex_index, cache):
    src = j['textures'][tex_index]['source']
    if src not in cache:
        im = j['images'][src]
        v = j['bufferViews'][im['bufferView']]
        data = binary[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']]
        pil = Image.open(io.BytesIO(data)).convert('RGB')
        pil.thumbnail((256, 256))
        cache[src] = np.asarray(pil, np.float64) / 255.0
    return cache[src]


def metal_rough(j, binary, m, cache):
    """glTF factors x the mean of the metallicRoughness texture (G rough, B metal)."""
    pbr = m.get('pbrMetallicRoughness', {})
    metal = pbr.get('metallicFactor', 1.0)
    rough = pbr.get('roughnessFactor', 1.0)
    t = pbr.get('metallicRoughnessTexture')
    if t is not None:
        mean = _image(j, binary, t['index'], cache).reshape(-1, 3).mean(0)
        rough *= mean[1]
        metal *= mean[2]
    return float(metal), float(rough)


def material_colours(j, binary, cache):
    """Per material: (texture as float RGB array or None, factor RGB, mean RGB).

    Everything stays in display space: that is what the designers saw and
    what the renderer's lighting multiplies (no sRGB/linear round trip).
    """
    out = []
    for m in j.get('materials', []):
        pbr = m.get('pbrMetallicRoughness', {})
        f = np.array(pbr.get('baseColorFactor', [1, 1, 1, 1])[:3], np.float64)
        t = pbr.get('baseColorTexture')
        if t is None:
            out.append((None, f, f))
            continue
        arr = _image(j, binary, t['index'], cache)
        out.append((arr, f, arr.reshape(-1, 3).mean(0) * f))
    return out


def sample(arr, uv):
    h, w, _ = arr.shape
    u = np.mod(uv[:, 0], 1.0) * (w - 1)
    v = np.mod(uv[:, 1], 1.0) * (h - 1)
    return arr[v.astype(int), u.astype(int)]


# ---------------------------------------------------------------- bake

def decimate(P, T, ratio):
    if ratio >= 0.98 or len(P) < 120 or len(T) < 60:
        return P, T, np.arange(len(P))
    P2, T2 = fast_simplification.simplify(P.astype(np.float32), T.astype(np.int32),
                                          target_reduction=1 - ratio, agg=7)
    _, src = cKDTree(P).query(P2)
    return P2.astype(np.float64), T2, src


def bake(ship_id, src_path, vfx_names, lod):
    j, binary = read_glb(src_path)
    strip, why, (hlo, hhi) = pick_stripped(j, binary, vfx_names)
    cache = {}
    mats = material_colours(j, binary, cache)
    nodes = j['nodes']

    # Instanced vertex count of what we keep -> one decimation ratio.
    uses = {}
    for i, n in enumerate(nodes):
        if i not in strip and 'mesh' in n:
            uses[n['mesh']] = uses.get(n['mesh'], 0) + 1
    def mesh_verts(mi):
        return sum(j['accessors'][p['attributes']['POSITION']]['count'] for p in j['meshes'][mi]['primitives'])
    total = sum(mesh_verts(mi) * c for mi, c in uses.items())
    budget = {'race': RACE_BUDGET_OVERRIDE, 'far': FAR_BUDGET_OVERRIDE}.get(lod, {}).get(ship_id, BUDGETS[lod])

    def keep_for(scale):
        out = {}
        for mi in uses:
            v = mesh_verts(mi)
            out[mi] = 1.0 if v < 120 else min(1.0, max(0.05, scale * v ** 0.7 / v))
        return out

    lo_s, hi_s = 0.0, 1e4
    for _ in range(60):
        mid = (lo_s + hi_s) / 2
        k = keep_for(mid)
        if sum(mesh_verts(mi) * c * k[mi] for mi, c in uses.items()) > budget:
            hi_s = mid
        else:
            lo_s = mid
    keep_ratio = keep_for(lo_s)
    ratio = min(keep_ratio.values()) if keep_ratio else 1.0

    # Normalisation root: centre the hull, scale to target length (nose +Z).
    size = hhi - hlo
    k = TARGET_LEN[ship_id] / size[2]
    centre = (hlo + hhi) / 2

    out_bin = bytearray()
    out_views, out_accs = [], []

    def add(arr, ctype, typ, target=None, minmax=False):
        arr = np.ascontiguousarray(arr)
        while len(out_bin) % 4:
            out_bin.append(0)
        off = len(out_bin)
        out_bin.extend(arr.tobytes())
        view = {'buffer': 0, 'byteOffset': off, 'byteLength': arr.nbytes}
        if target:
            view['target'] = target
        out_views.append(view)
        acc = {'bufferView': len(out_views) - 1, 'componentType': ctype,
               'count': int(arr.shape[0]), 'type': typ}
        if minmax:
            acc['min'] = arr.min(0).tolist()
            acc['max'] = arr.max(0).tolist()
        out_accs.append(acc)
        return len(out_accs) - 1

    # Meshes.
    new_mesh = {}
    out_meshes = []
    kept_verts = 0
    for mi in sorted(uses):
        prims = []
        for p in j['meshes'][mi]['primitives']:
            if p.get('mode', 4) != 4:
                continue
            P = accessor(j, binary, p['attributes']['POSITION'])
            N = accessor(j, binary, p['attributes']['NORMAL']) if 'NORMAL' in p['attributes'] else np.zeros_like(P)
            T = (accessor(j, binary, p['indices']).astype(np.int64).reshape(-1, 3)
                 if 'indices' in p else np.arange(len(P)).reshape(-1, 3))
            mat_i = p.get('material', 0)
            tex, f, mean = mats[mat_i] if mats else (None, np.ones(3), np.ones(3))
            if tex is not None and 'TEXCOORD_0' in p['attributes']:
                uv = accessor(j, binary, p['attributes']['TEXCOORD_0'])
                C = mean * (1 - TEXEL_MIX) + sample(tex, uv) * f * TEXEL_MIX
            else:
                C = np.tile(mean, (len(P), 1))
            if 'COLOR_0' in p['attributes']:
                C = C * accessor(j, binary, p['attributes']['COLOR_0'])[:, :3]
            P2, T2, src = decimate(P, T, keep_ratio[mi])
            N2, C2 = N[src], C[src]
            C2 = np.clip(C2, 0, 1)
            if len(T2) == 0:
                continue
            kept_verts += len(P2) * uses[mi]
            attrs = {
                'POSITION': add(P2.astype(np.float32), 5126, 'VEC3', 34962, minmax=True),
                'NORMAL': add(N2.astype(np.float32), 5126, 'VEC3', 34962),
                'COLOR_0': add(C2.astype(np.float32), 5126, 'VEC3', 34962),
            }
            idx = add(T2.astype(np.uint16).reshape(-1, 1), 5123, 'SCALAR', 34963)
            prims.append({'attributes': attrs, 'indices': idx, 'material': mat_i})
        if prims:
            new_mesh[mi] = len(out_meshes)
            out_meshes.append({'name': j['meshes'][mi].get('name', ''), 'primitives': prims})

    # Materials: drop textures, keep factors / blend / emissive.
    out_mats = []
    for m in j.get('materials', []):
        pbr = m.get('pbrMetallicRoughness', {})
        metal, rough = metal_rough(j, binary, m, cache)
        nm = {'name': m.get('name', ''), 'pbrMetallicRoughness': {
            'baseColorFactor': [1, 1, 1, pbr.get('baseColorFactor', [1, 1, 1, 1])[3]],
            'metallicFactor': round(metal, 3),
            'roughnessFactor': round(rough, 3),
        }}
        for key in ('alphaMode', 'doubleSided', 'emissiveFactor'):
            if key in m:
                nm[key] = m[key]
        if 'emissiveTexture' in m and 'emissiveFactor' not in m:
            nm['emissiveFactor'] = [1, 1, 1]
        out_mats.append(nm)

    # Nodes: keep all non-stripped, remap indices, wrap in a normalising root.
    keep = [i for i in range(len(nodes)) if i not in strip]
    remap = {old: new for new, old in enumerate(keep)}
    out_nodes = []
    for i in keep:
        n = dict(nodes[i])
        n.pop('mesh', None)
        n.pop('skin', None)
        n.pop('weights', None)
        if 'mesh' in nodes[i] and nodes[i]['mesh'] in new_mesh:
            n['mesh'] = new_mesh[nodes[i]['mesh']]
        ch = [remap[c] for c in nodes[i].get('children', []) if c in remap]
        if ch:
            n['children'] = ch
        else:
            n.pop('children', None)
        out_nodes.append(n)
    scene_roots = [remap[r] for r in j['scenes'][j.get('scene', 0)]['nodes'] if r in remap]
    root = len(out_nodes)
    out_nodes.append({'name': 'HADAL_NormalisedRoot', 'children': scene_roots,
                      'scale': [k, k, k],
                      'translation': (-centre * k).tolist()})

    # Animations: keep channels on kept nodes (T/R/S only; morph weights dropped).
    out_anims = []
    for a in j.get('animations', []):
        chans, samplers, smap = [], [], {}
        for c in a['channels']:
            t = c['target']
            if t.get('node') not in remap or t['path'] not in ('translation', 'rotation', 'scale'):
                continue
            s = c['sampler']
            if s not in smap:
                sj = a['samplers'][s]
                inp = accessor(j, binary, sj['input']).astype(np.float32)
                outp = accessor(j, binary, sj['output']).astype(np.float32)
                smap[s] = len(samplers)
                samplers.append({'input': add(inp, 5126, 'SCALAR', minmax=True),
                                 'output': add(outp, 5126, 'VEC4' if outp.shape[1] == 4 else 'VEC3'),
                                 'interpolation': sj.get('interpolation', 'LINEAR')})
            chans.append({'sampler': smap[s], 'target': {'node': remap[t['node']], 'path': t['path']}})
        if chans:
            out_anims.append({'name': a.get('name', ''), 'channels': chans, 'samplers': samplers})

    gj = {
        'asset': {'version': '2.0', 'generator': 'HADAL tools/bake_ship_lods.py'},
        'scene': 0,
        'scenes': [{'nodes': [root]}],
        'nodes': out_nodes,
        'meshes': out_meshes,
        'materials': out_mats,
        'accessors': out_accs,
        'bufferViews': out_views,
        'buffers': [{'byteLength': len(out_bin)}],
        'extras': {'hadal_ship': ship_id, 'lod': lod, 'length': TARGET_LEN[ship_id],
                   'stripped': why, 'source_vertices': int(total)},
    }
    if out_anims:
        gj['animations'] = out_anims
    while len(out_bin) % 4:
        out_bin.append(0)
    gj['buffers'][0]['byteLength'] = len(out_bin)
    js = json.dumps(gj, separators=(',', ':')).encode()
    js += b' ' * (-len(js) % 4)
    glb = (struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(out_bin))
           + struct.pack('<II', len(js), 0x4E4F534A) + js
           + struct.pack('<II', len(out_bin), 0x004E4942) + bytes(out_bin))
    return glb, {'verts': kept_verts, 'src': total, 'stripped': len(why), 'ratio': ratio}


def main():
    reg = json.load(open(REGISTRY))
    os.makedirs(OUT_DIR, exist_ok=True)
    total = 0
    for m in reg['models']['ships']:
        src = os.path.join(ROOT, m['master_path'])
        if not os.path.exists(src):
            src = os.path.join(ROOT, m['runtime_path'])
        for lod in BUDGETS:
            glb, st = bake(m['id'], src, m['vfx_nodes'], lod)
            path = os.path.join(OUT_DIR, f"{m['id']}.{lod}.glb")
            open(path, 'wb').write(glb)
            total += len(glb)
            print(f"{m['id']:28} {lod:5} verts {st['src']:6} -> {st['verts']:6}  "
                  f"stripped {st['stripped']:2} VFX  {len(glb) / 1e3:7.0f} KB")
    print(f'total {total / 1e6:.2f} MB')


if __name__ == '__main__':
    main()
