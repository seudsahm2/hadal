"""Bake the 8 v3 power-up GLBs into small renderer-ready parts (Phase V3-3, part 3).

Each designer GLB is a whole staged scene (the device, a demo ship, the
projectiles, the blast, the pickup capsule, sockets and animations). The game
needs the pieces separately, posed by the simulation:

  capsule  the glass pickup pod (glass + mini device)
  core     the mini device alone: track pods and HUD icons (the glass
           shell hid what the pod holds)
  bolt / missile / claw / pulse        projectiles in flight
  blast / shield / vortex / warp / ...  effects placed by the renderer

Every part is its own GLB: the chosen subtrees only, hidden-at-rest scales
(0.001, the designers' animation start pose) opened to 1, the part root moved
to the origin, textures baked into vertex colour (same rules as the ships)
and decimated to a per-part vertex budget. Animations are dropped: the game
spins / scales / fades parts itself from sim state.

Usage:  python -I tools/bake_powerups.py
Output: assets/models/powerups_lod/<powerup>.<part>.glb  (+ report)
"""

import json
import os
import re
import struct
import sys

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, 'tools'))
from bake_ship_lods import (  # noqa: E402
    TEXEL_MIX, accessor, decimate, local_matrix, material_colours, metal_rough,
    read_glb, sample, subtree)

SRC_DIR = os.path.join(ROOT, 'art_source', 'v3_masters', 'models', 'powerups')
OUT_DIR = os.path.join(ROOT, 'assets', 'models', 'powerups_lod')

# (part, [subtree roots], vertex budget, drop-regex for nodes inside them)
PARTS = {
    'apex_trident': [
        ('core', ['ApexTrident_Pickup_MiniCluster'], 1500, r'Socket_'),
        ('capsule', ['ApexTrident_TrackCapsule_Pickup'], 1700, None),
        ('bolt', ['ApexTrident_Torpedo_Center_Wave1'], 900, r'Socket_'),
        ('blast', ['ApexTrident_DetonationWave_1'], 1400, None),
    ],
    'stinger_swarm': [
        ('core', ['StingerSwarm_Pickup_MiniBundle'], 1500, r'Socket_'),
        ('capsule', ['StingerSwarm_TrackCapsule_Pickup'], 1700, None),
        ('missile', ['StingerSwarm_Missile_1'], 600, r'Socket_'),
        ('blast', ['StingerSwarm_ImpactBurst_1'], 1100, None),
    ],
    'helix_nova': [
        ('core', ['HelixNova_Mini_FragCell'], 1500, r'Socket_'),
        ('capsule', ['HelixNova_TrackCapsule_Pickup'], 1700, None),
        ('blast', ['HelixNova_Blast_Assembly'], 2600, None),
    ],
    'force_aegis': [
        ('core', ['ForceAegis_Pickup_MiniAegis'], 1500, r'Socket_'),
        ('capsule', ['ForceAegis_TrackCapsule_Pickup'], 1700, None),
        ('shield', ['ForceAegis_Barrier_Master'], 2600, r'ImpactRipple|ImpactSparks'),
        ('ripple', ['ForceAegis_ImpactRipple_FrontRight'], 700, None),
    ],
    'anchor_vortex': [
        ('core', ['AnchorVortex_Mini_AnchorDevice'], 1500, r'Socket_'),
        ('capsule', ['AnchorVortex_TrackCapsule_Pickup'], 1700, None),
        ('device', ['AnchorVortex_Live_AnchorDevice'], 1300, None),
        ('vortex', ['AnchorVortex_Whirlpool_Master'], 3000, r'OrbitingRocks'),
    ],
    'slipwarp_surge': [
        ('core', ['SlipwarpSurge_Mini_ThrusterDevice'], 1500, r'Socket_'),
        ('capsule', ['SlipwarpSurge_TrackCapsule_Pickup'], 1700, None),
        ('warp', ['SlipwarpSurge_WarpMaster'], 3000, None),
    ],
    'sonar_disruptor': [
        ('core', ['SonarDisruptor_Mini_EchoArray'], 1500, r'Socket_'),
        ('capsule', ['SonarDisruptor_TrackCapsule_Pickup'], 1700, None),
        ('pulse', ['SonarDisruptor_PulseWave_1'], 900, None),
        ('ailment', ['SonarDisruptor_RivalAilment_Master'], 2400, r'HUDGlitch'),
    ],
    'pulsenet_hook': [
        ('core', ['PulseNetHook_Mini_ClawHead'], 1500, r'Socket_'),
        ('capsule', ['PulseNetHook_TrackCapsule_Pickup'], 1700, None),
        ('claw', ['PulseNetHook_Live_ClawHead'], 1100, r'Socket_'),
        ('net', ['PulseNetHook_EnsnareNet_Master'], 2200, None),
        ('tether', ['PulseNetHook_BraidedEnergyTether'], 500, None),
    ],
}


def bake_part(j, binary, mats, cache, roots, budget, drop):
    nodes = j['nodes']
    names = {n.get('name', ''): i for i, n in enumerate(nodes)}
    drop_re = re.compile(drop) if drop else None
    keep = []
    for r in roots:
        for i in subtree(j, names[r]):
            nm = nodes[i].get('name', '')
            if drop_re and drop_re.search(nm):
                continue
            keep.append(i)
    keep_set = set(keep)
    # A dropped node takes its subtree with it.
    parent = {}
    for i, n in enumerate(nodes):
        for c in n.get('children', []):
            parent[c] = i
    def alive(i):
        while i in parent and i not in [names[r] for r in roots]:
            if i not in keep_set:
                return False
            i = parent[i]
        return i in keep_set
    keep = [i for i in keep if alive(i)]
    keep_set = set(keep)

    def opened(n):
        n = dict(n)
        s = n.get('scale')
        if s and any(abs(v) < 0.01 for v in s):
            n['scale'] = [1.0 if abs(v) < 0.01 else v for v in s]
        return n

    # Local matrices with hidden scales opened; roots at the origin.
    root_ids = [names[r] for r in roots]
    loc = {}
    for i in keep:
        n = opened(nodes[i])
        if i in root_ids:
            n = dict(n)
            n['translation'] = [0, 0, 0]
        loc[i] = local_matrix(n)
    world = {}
    def w(i):
        if i not in world:
            world[i] = loc[i] if (i in root_ids or parent.get(i) not in keep_set) else w(parent[i]) @ loc[i]
        return world[i]

    # Budget -> per-mesh keep ratio (same curve as the ships).
    uses = {}
    for i in keep:
        if 'mesh' in nodes[i]:
            uses[nodes[i]['mesh']] = uses.get(nodes[i]['mesh'], 0) + 1
    def mesh_verts(mi):
        return sum(j['accessors'][p['attributes']['POSITION']]['count'] for p in j['meshes'][mi]['primitives'])
    total = sum(mesh_verts(mi) * c for mi, c in uses.items())
    def keep_for(scale):
        return {mi: 1.0 if mesh_verts(mi) < 120 else min(1.0, max(0.04, scale * mesh_verts(mi) ** 0.7 / mesh_verts(mi)))
                for mi in uses}
    lo_s, hi_s = 0.0, 1e4
    for _ in range(60):
        mid = (lo_s + hi_s) / 2
        if sum(mesh_verts(mi) * c * keep_for(mid)[mi] for mi, c in uses.items()) > budget:
            hi_s = mid
        else:
            lo_s = mid
    ratio = keep_for(lo_s)

    out_bin = bytearray()
    views, accs = [], []

    def add(arr, ctype, typ, target=None, minmax=False):
        arr = np.ascontiguousarray(arr)
        while len(out_bin) % 4:
            out_bin.append(0)
        off = len(out_bin)
        out_bin.extend(arr.tobytes())
        v = {'buffer': 0, 'byteOffset': off, 'byteLength': arr.nbytes}
        if target:
            v['target'] = target
        views.append(v)
        a = {'bufferView': len(views) - 1, 'componentType': ctype, 'count': int(arr.shape[0]), 'type': typ}
        if minmax:
            a['min'] = arr.min(0).tolist()
            a['max'] = arr.max(0).tolist()
        accs.append(a)
        return len(accs) - 1

    new_mesh, out_meshes, kept = {}, [], 0
    lo, hi = np.full(3, np.inf), np.full(3, -np.inf)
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
            tex, f, mean = mats[mat_i]
            if tex is not None and 'TEXCOORD_0' in p['attributes']:
                uv = accessor(j, binary, p['attributes']['TEXCOORD_0'])
                C = mean * (1 - TEXEL_MIX) + sample(tex, uv) * f * TEXEL_MIX
            else:
                C = np.tile(mean, (len(P), 1))
            P2, T2, src = decimate(P, T, ratio[mi])
            if len(T2) == 0:
                continue
            kept += len(P2) * uses[mi]
            prims.append({'attributes': {
                'POSITION': add(P2.astype(np.float32), 5126, 'VEC3', 34962, minmax=True),
                'NORMAL': add(N[src].astype(np.float32), 5126, 'VEC3', 34962),
                'COLOR_0': add(np.clip(C[src], 0, 1).astype(np.float32), 5126, 'VEC3', 34962),
            }, 'indices': add(T2.astype(np.uint16).reshape(-1, 1), 5123, 'SCALAR', 34963), 'material': mat_i})
            # Part bounds (every instance of this mesh).
            for i in keep:
                if nodes[i].get('mesh') == mi:
                    q = (w(i) @ np.c_[P2, np.ones(len(P2))].T).T[:, :3]
                    lo, hi = np.minimum(lo, q.min(0)), np.maximum(hi, q.max(0))
        if prims:
            new_mesh[mi] = len(out_meshes)
            out_meshes.append({'name': j['meshes'][mi].get('name', ''), 'primitives': prims})

    out_mats = []
    for m in j.get('materials', []):
        pbr = m.get('pbrMetallicRoughness', {})
        metal, rough = metal_rough(j, binary, m, cache)
        nm = {'name': m.get('name', ''), 'pbrMetallicRoughness': {
            'baseColorFactor': [1, 1, 1, pbr.get('baseColorFactor', [1, 1, 1, 1])[3]],
            'metallicFactor': round(metal, 3), 'roughnessFactor': round(rough, 3)}}
        for key in ('alphaMode', 'doubleSided', 'emissiveFactor'):
            if key in m:
                nm[key] = m[key]
        out_mats.append(nm)

    remap = {old: new for new, old in enumerate(keep)}
    out_nodes = []
    for i in keep:
        n = opened(nodes[i])
        if i in root_ids:
            n['translation'] = [0, 0, 0]
        for k in ('mesh', 'skin', 'weights', 'children'):
            n.pop(k, None)
        if nodes[i].get('mesh') in new_mesh:
            n['mesh'] = new_mesh[nodes[i]['mesh']]
        ch = [remap[c] for c in nodes[i].get('children', []) if c in remap]
        if ch:
            n['children'] = ch
        out_nodes.append(n)

    centre = (lo + hi) / 2
    radius = float(np.max(np.linalg.norm(np.array([lo, hi]) - centre, axis=1))) if np.all(np.isfinite(lo)) else 1.0
    gj = {
        'asset': {'version': '2.0', 'generator': 'HADAL tools/bake_powerups.py'},
        'scene': 0,
        'scenes': [{'nodes': [remap[r] for r in root_ids]}],
        'nodes': out_nodes,
        'meshes': out_meshes,
        'materials': out_mats,
        'accessors': accs,
        'bufferViews': views,
        'buffers': [{'byteLength': 0}],
        'extras': {'lo': lo.round(4).tolist(), 'hi': hi.round(4).tolist(),
                   'centre': centre.round(4).tolist(), 'radius': round(radius, 4),
                   'source_vertices': int(total)},
    }
    while len(out_bin) % 4:
        out_bin.append(0)
    gj['buffers'][0]['byteLength'] = len(out_bin)
    js = json.dumps(gj, separators=(',', ':')).encode()
    js += b' ' * (-len(js) % 4)
    glb = (struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(out_bin))
           + struct.pack('<II', len(js), 0x4E4F534A) + js
           + struct.pack('<II', len(out_bin), 0x004E4942) + bytes(out_bin))
    return glb, kept, total, (lo, hi)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    grand = 0
    for pid, parts in PARTS.items():
        j, binary = read_glb(os.path.join(SRC_DIR, f'pwr_{pid}.glb'))
        cache = {}
        mats = material_colours(j, binary, cache)
        for part, roots, budget, drop in parts:
            glb, kept, total, (lo, hi) = bake_part(j, binary, mats, cache, roots, budget, drop)
            path = os.path.join(OUT_DIR, f'{pid}.{part}.glb')
            open(path, 'wb').write(glb)
            grand += len(glb)
            size = hi - lo
            print(f'{pid:16} {part:8} verts {total:6} -> {kept:5}  size {size.round(2).tolist()}  {len(glb) / 1e3:5.0f} KB')
    print(f'total {grand / 1e6:.2f} MB')


if __name__ == '__main__':
    main()
