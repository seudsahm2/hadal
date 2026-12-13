"""Build assets/models/glb_registry.g.json from the v3 GLB masters.

    python tools/inspect_glb_sockets.py

Pure Python (numpy only). For every catalogued model it records:
  * identity (id, kind, display name, master + runtime paths, sha256, bytes)
  * geometry stats (meshes, primitives, triangles, vertices, textures,
    morph targets) and the model-space bounding box
  * every `Socket_*` node: world translation [x, y, z], world rotation
    quaternion [x, y, z, w], parent, and a semantic `role`
    (track_entry, track_exit, boost_gate, hitbox, kill_zone, creature_perch…)
  * named attachment parts (CannonPod_, Thruster_, HelixNova_, ForceAegis_…)
    kept separate from sockets, plus VFX nodes that runtime code should
    hide until their effect is active
  * every animation clip: name, duration (s), channel count, `kind`
    (ambient_loop, overdrive, attack, telegraph, hazard, pickup_idle…)
  * for structures: the resolved track entry/exit sockets, so the modular
    course assembler binds Entry -> Exit without per-file special cases
"""
import hashlib
import json
import os
import re
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import v3_asset_catalog as cat  # noqa: E402
from ocean_glb import Glb  # noqa: E402

ATTACH_PREFIX = ('CannonPod_', 'Thruster_', 'Sonar_', 'Bow_', 'Nose_', 'EMP_', 'WingTip_',
                 'HelixNova_', 'ForceAegis_', 'Disruptor_', 'MaelstromWake_')
VFX_HINT = re.compile(r'(VFX|Aura|Shield|Vortex|Glow|Halo|Ripple|Sparks|Plasma|Beam|Bubble|Wake|Flame|Fire|Trail)', re.I)

# Ordered (regex, role) rules; first match wins.
SOCKET_ROLES = [
    (r'^Socket_Track_Entry', 'track_entry'),
    (r'^Socket_Track_Exit', 'track_exit'),
    (r'^Socket_Track_Mid', 'track_waypoint'),
    (r'_KillZone$', 'kill_zone'),
    (r'Hitbox$', 'hitbox'),
    (r'(HazardZone|HazardLine|HazardFloor|ForceZone|ObscureZone|DarknessVolume|AoEZone|ConeZone|Suction_Zone|Void_Zone|SeizeZone|EMP_ZoneCenter)$', 'hazard_zone'),
    (r'(BoostGate|DraftRing|DraftGate|DraftBoost|WeaveBoost|DriftBoost|SpineWeaveBoost|UpwardBoost|ApexBoost|BoostApex|TimingBoost|ThreadBoost|CorkscrewBoost|GlowDraftBoost|HeatDraft|SlalomGate)', 'boost_gate'),
    (r'(ThreadCenter|Gate\d_[A-Za-z]+_Center|CoilingArch\d_Center)$', 'thread_gate'),
    (r'(CeilingHazard|SlamZone|SeizeZone|TectonicSlam_Impact)', 'hazard_zone'),
    (r'(LavaGeyser_\d_Base|SporePod_\d+_(Lime|Violet))$', 'hazard_emitter'),
    (r'(Fissure|TrenchChasm_Center)', 'creature_path'),
    (r'Flank\w+_Tip$', 'limb_tip'),
    (r'AmbushStalactite', 'creature_perch'),
    (r'AnchorTrap_Base', 'trap_anchor'),
    (r'(AoE_RadiusPlane|Shield_FloorHalo|Player_BoostSurge)', 'vfx_origin'),
    (r'ProximitySkim|CentrifugalDrift', 'proximity_skim'),
    (r'CheckPoint', 'checkpoint'),
    (r'(Perch|Lair|Alcove|Mound|AmbushChasm|ArchAmbush|BlindAmbush|CrossLine|_Mount$)', 'creature_perch'),
    (r'(Trigger|TriggerZone|Proximity_Origin|Proximity_TriggerZone)', 'trigger'),
    (r'(Split|Merge|Decision|Convergence|Route|Fork|Landing|Launch|LaunchRamp|JumpApex|Bridge|DropLip|DropZone|Basin|MidPoint|MidCurve|MidApex|Apex\d|SLoop|Step\d|Island|Tunnel|RecoveryZone|Shelf)', 'route_marker'),
    (r'(PullCenter|Singularity|Core$|Column_Core|LavaFalls_Core|ColumnCore)', 'force_center'),
    (r'(Muzzle|Torpedo|LaunchTube|LaunchOrigin|StingerBay|PulseNet_Muzzle|Harpoon|Grapple|Emitter|Origin)', 'weapon_origin'),
    (r'Thruster|Exhaust|Intake|Wake_Rear|Slipstream', 'propulsion'),
    (r'Camera', 'camera'),
    (r'(MagWinch|Floodlight|Sensor|CannonPod|Sonar_Nose|BowHatch|BlastShield|AnchorDrop|Nose_Cavitator|WingTip|Capacitor|Disruptor_Bow|VortexShield|BowJaw|BowRam|WarpBubble|GhostCloak|HelixNova_Origin|ForceAegis_Origin|EMP_Origin)', 'ship_hardpoint'),
    (r'(Wave\d_(Nose|Tail)|Mini_.*_(Nose|Tail)|Stinger_.*_(Nose|Nozzle)|StingerPod)', 'projectile_part'),
    (r'(Detonation|SearchGrid|BowShock|BoostHalo|TargetLock)', 'vfx_origin'),
    (r'(Pickup_Center)', 'pickup'),
    (r'(Attach_|SternHookPoint|Rival_HUD|ClampTip)', 'attach_point'),
    (r'(Glow|EyeGlow|VisorGlow|Lure)', 'telegraph_light'),
    (r'(Spawn|Debris)', 'spawn_zone'),
]
ANIM_KINDS = [
    (r'(ActiveLoop|RhythmLoop|LivingJungleLoop|CrossCurrentLoop|CurrentDriftLoop|GlowDraftLoop|ActiveCrumbleLoop|ActiveCollapseLoop|ActiveCrushLoop)$', 'ambient_loop'),
    (r'(Overdrive|Surge|Frenzy|Shift|Tremor|Climb)$', 'overdrive'),
    (r'^(Hazard_|VFX_)', 'hazard_or_vfx'),
    (r'^State_', 'telegraph_idle'),
    (r'_Trigger$', 'attack_quick'),
    (r'^(Attack_|Defense_|Trap_AnchorVortex_FullSequence|Boost_|Trap_Trigger_)', 'attack_full_sequence'),
    (r'HeroSpin$', 'showcase_spin'),
    (r'^Special_', 'ship_special'),
    (r'^Swim_', 'ship_cruise'),
    (r'^Maneuver_', 'ship_maneuver'),
    (r'^PowerUp_', 'ship_powerup_demo'),
    (r'^Pickup_', 'pickup_idle'),
    (r'^HUD_', 'hud_overlay'),
    (r'(Only|Loop|Cycle|Idle|Hold|Wave)', 'partial_loop'),
]


def classify(name, rules, default):
    for rx, role in rules:
        if re.search(rx, name):
            return role
    return default


def mat_to_quat(m):
    r = m[:3, :3].copy()
    for k in range(3):
        n = np.linalg.norm(r[:, k])
        if n > 1e-12:
            r[:, k] /= n
    t = np.trace(r)
    if t > 0:
        s = np.sqrt(t + 1.0) * 2
        w, x, y, z = 0.25 * s, (r[2, 1] - r[1, 2]) / s, (r[0, 2] - r[2, 0]) / s, (r[1, 0] - r[0, 1]) / s
    elif r[0, 0] > r[1, 1] and r[0, 0] > r[2, 2]:
        s = np.sqrt(1.0 + r[0, 0] - r[1, 1] - r[2, 2]) * 2
        w, x, y, z = (r[2, 1] - r[1, 2]) / s, 0.25 * s, (r[0, 1] + r[1, 0]) / s, (r[0, 2] + r[2, 0]) / s
    elif r[1, 1] > r[2, 2]:
        s = np.sqrt(1.0 + r[1, 1] - r[0, 0] - r[2, 2]) * 2
        w, x, y, z = (r[0, 2] - r[2, 0]) / s, (r[0, 1] + r[1, 0]) / s, 0.25 * s, (r[1, 2] + r[2, 1]) / s
    else:
        s = np.sqrt(1.0 + r[2, 2] - r[0, 0] - r[1, 1]) * 2
        w, x, y, z = (r[1, 0] - r[0, 1]) / s, (r[0, 2] + r[2, 0]) / s, (r[1, 2] + r[2, 1]) / s, 0.25 * s
    return [round(float(v), 5) for v in (x, y, z, w)]


def rnd(v, k=4):
    return [round(float(x), k) for x in v]


def inspect(path, kind, entry, runtime_path):
    g = Glb(path)
    j = g.j
    world = g.world_mats()
    parents = {}
    for i, n in enumerate(j['nodes']):
        for c in n.get('children', []):
            parents[c] = i
    names = [n.get('name', f'node_{i}') for i, n in enumerate(j['nodes'])]

    tris = verts = prims = morphs = 0
    lo = np.full(3, np.inf)
    hi = np.full(3, -np.inf)
    for ni, n in enumerate(j['nodes']):
        if 'mesh' not in n or ni not in world:
            continue
        for p in j['meshes'][n['mesh']]['primitives']:
            prims += 1
            a = j['accessors'][p['attributes']['POSITION']]
            verts += a['count']
            tris += (j['accessors'][p['indices']]['count'] if 'indices' in p else a['count']) // 3
            morphs += len(p.get('targets', []))
            if 'min' in a and 'max' in a:
                mn, mx = np.array(a['min']), np.array(a['max'])
                corners = np.array([[x, y, z, 1] for x in (mn[0], mx[0]) for y in (mn[1], mx[1]) for z in (mn[2], mx[2])])
                wc = corners @ world[ni].T
                lo = np.minimum(lo, wc[:, :3].min(0))
                hi = np.maximum(hi, wc[:, :3].max(0))

    sockets, attach, vfx = [], [], []
    for i, nm in enumerate(names):
        if i not in world:
            continue
        m = world[i]
        rec = {
            'name': nm,
            'translation': rnd(m[:3, 3]),
            'rotation': mat_to_quat(m),
            'parent': names[parents[i]] if i in parents else None,
        }
        if nm.startswith('Socket_'):
            rec['role'] = classify(nm, SOCKET_ROLES, 'marker')
            sockets.append(rec)
        elif nm.startswith(ATTACH_PREFIX):
            attach.append(rec)
        if 'mesh' in j['nodes'][i] and VFX_HINT.search(nm) and not nm.startswith('Socket_'):
            vfx.append(nm)

    anims = []
    for a in j.get('animations', []):
        dur = 0.0
        for s in a['samplers']:
            acc = j['accessors'][s['input']]
            if 'max' in acc:
                dur = max(dur, float(acc['max'][0]))
        nm = a.get('name', '')
        anims.append({'name': nm, 'duration_sec': round(dur, 3), 'channels': len(a['channels']),
                      'kind': classify(nm, ANIM_KINDS, 'other')})

    data = open(path, 'rb').read()
    rec = {
        'id': entry[1],
        'kind': kind,
        'display_name': entry[2],
        **entry[3],
        'master_path': os.path.relpath(path, cat.ROOT).replace('\\', '/'),
        'runtime_path': runtime_path,
        'bundled': runtime_path is not None,
        'sha256': hashlib.sha256(data).hexdigest(),
        'master_bytes': len(data),
        'runtime_bytes': os.path.getsize(os.path.join(cat.ROOT, runtime_path)) if runtime_path else None,
        'generator': j.get('asset', {}).get('generator'),
        'stats': {'nodes': len(names), 'meshes': len(j.get('meshes', [])), 'primitives': prims,
                  'triangles': tris, 'vertices': verts, 'morph_targets': morphs,
                  'materials': len(j.get('materials', [])), 'textures': len(j.get('images', []))},
        'bounds': {'min': rnd(lo), 'max': rnd(hi), 'size': rnd(hi - lo)},
        'sockets': sockets,
        'attachment_nodes': attach,
        'vfx_nodes': sorted(set(vfx)),
        'animations': anims,
    }
    if kind == 'structures':
        entry_s = [s['name'] for s in sockets if s['role'] == 'track_entry']
        exit_s = [s['name'] for s in sockets if s['role'] == 'track_exit']
        rec['track'] = {
            'entry_socket': entry_s[0] if len(entry_s) == 1 else None,
            'exit_socket': exit_s[0] if len(exit_s) == 1 else None,
            'creature_perches': [s['name'] for s in sockets if s['role'] == 'creature_perch'],
            'boost_gates': [s['name'] for s in sockets if s['role'] == 'boost_gate'],
            'kill_zones': [s['name'] for s in sockets if s['role'] == 'kill_zone'],
        }
    return rec


def main():
    out = {'schema_version': cat.SCHEMA_VERSION, 'generated_by': 'tools/inspect_glb_sockets.py',
           'note': 'GENERATED — do not edit. Re-run the tool after changing any GLB master.',
           'models': {}}
    problems = []
    for kind, entries in cat.KINDS.items():
        out['models'][kind] = []
        for entry in entries:
            master = os.path.join(cat.MASTER_MODELS, kind, entry[1] + '.glb')
            if not os.path.exists(master):
                problems.append(f'missing master {master}')
                continue
            rt = f'assets/models/{kind}/{entry[1]}.glb' if kind in cat.RUNTIME_KINDS else None
            if rt and not os.path.exists(os.path.join(cat.ROOT, rt)):
                problems.append(f'missing runtime {rt}')
                rt = None
            rec = inspect(master, kind, entry, rt)
            if not rec['sockets']:
                problems.append(f"{rec['id']}: no Socket_* nodes")
            if not rec['animations']:
                problems.append(f"{rec['id']}: no animations")
            if kind == 'structures' and (not rec['track']['entry_socket'] or not rec['track']['exit_socket']):
                problems.append(f"{rec['id']}: unresolved track entry/exit")
            out['models'][kind].append(rec)
    out['totals'] = {k: len(v) for k, v in out['models'].items()}
    out['totals']['all'] = sum(out['totals'].values())
    os.makedirs(os.path.dirname(cat.GLB_REGISTRY), exist_ok=True)
    with open(cat.GLB_REGISTRY, 'w', encoding='utf-8') as f:
        json.dump(out, f, indent=1, ensure_ascii=False)
    print(f"registry: {out['totals']}  ->  {os.path.relpath(cat.GLB_REGISTRY, cat.ROOT)} "
          f"({os.path.getsize(cat.GLB_REGISTRY) // 1024} KB)")
    for p in problems:
        print('PROBLEM:', p)
    sys.exit(1 if problems else 0)


if __name__ == '__main__':
    main()
