"""HADAL v3 audio pipeline: WAV masters -> gapless OGG + normalised manifests.

    python tools/prepare_audio.py            # full run
    python tools/prepare_audio.py --check    # validate only (no encoding)

Inputs : art_source/v3_masters/zips/audio/category*.zip  (93 WAV + 8 JSON)
Outputs: assets/audio/ogg/<01_music..07_ui_mp>/<name>.ogg  (libvorbis -q:a 4)
         assets/audio/manifests/*.json  (schema_version 3, normalised)
Masters: art_source/v3_masters/audio_wav/<folder>/*.wav and
         art_source/v3_masters/audio_manifests_original/*.json (untouched)

Normalisation applied to every entry (originals are kept verbatim):
  * one list key `entries` (category 1 used `tracks`, the rest `assets`)
  * `file`/`path` point at the .ogg; `source_wav` keeps the master name
  * `bus`, `category_id`, `streaming`, `preload`, `spatial_3d`, `type`
    filled in from the bus architecture when the designer omitted them
  * `volume` = recommended_volume
  * socket references resolved to EXACT node names from
    assets/models/glb_registry.g.json (range shorthand `_1..4` expanded,
    missing `Socket_` prefixes and stale names repaired, `A / B` split),
    with `socket_owners` listing the model IDs that carry each socket
  * `ship` / `powerup` / `creature` text resolved to canonical model IDs
  * `sync_animation` verified against the model's real clip names
Fails (exit 1) on any unresolved socket/animation, count != 93, empty
output, or total OGG size > 22 MB.
"""
import concurrent.futures as cf
import json
import os
import re
import shutil
import subprocess
import sys
import zipfile

sys.path.insert(0, os.path.dirname(__file__))
import v3_asset_catalog as cat  # noqa: E402

EXPECTED_FILES = 93
MAX_TOTAL_MB = 22.0

# Designer references that name a socket that does not exist in any model.
SOCKET_ALIASES = {
    'Socket_Vortex_Center': ['Socket_Whirlpool_PullCenter', 'Socket_Charybdis_PullCenter'],
    'Bow_Torpedo_Tubes': ['Socket_Torpedo_UpperRight', 'Socket_Torpedo_UpperLeft',
                          'Socket_Torpedo_LowerRight', 'Socket_Torpedo_LowerLeft'],
    'EMP_Origin': ['Socket_EMP_Origin_360'],
}

# Designer clip names that differ from the clip actually exported in the GLB.
ANIM_ALIASES = {
    'Attack_Supercavitation_Flak_Curtain': 'Special_Supercavitation_Flak_Curtain',
}

BUS_DEFAULTS = {
    'bus_bgm': {'streaming': True, 'preload': False, 'spatial_3d': False},
    'bus_ambience': {'streaming': True, 'preload': False, 'spatial_3d': True},
    'bus_engines': {'streaming': False, 'preload': True, 'spatial_3d': True},
    'bus_combat_abilities_powerups': {'streaming': False, 'preload': True, 'spatial_3d': True},
    'bus_creatures': {'streaming': False, 'preload': True, 'spatial_3d': True},
    'bus_ui_economy_mp': {'streaming': False, 'preload': True, 'spatial_3d': False},
}


def unpack():
    zdir = os.path.join(cat.MASTER_ZIPS, 'audio')
    os.makedirs(cat.MASTER_MANIFESTS, exist_ok=True)
    found = {}
    for cid, prefix, folder, _name, _bus in cat.AUDIO_CATEGORIES:
        zips = [z for z in os.listdir(zdir) if z.startswith(prefix) and z.endswith('.zip')]
        if len(zips) != 1:
            sys.exit(f'category {cid}: expected one ZIP starting {prefix!r}, found {zips}')
        out = os.path.join(cat.MASTER_AUDIO, folder)
        os.makedirs(out, exist_ok=True)
        with zipfile.ZipFile(os.path.join(zdir, zips[0])) as z:
            for n in z.namelist():
                base = os.path.basename(n)
                if not base:
                    continue
                data = z.read(n)
                if base.lower().endswith('.wav'):
                    open(os.path.join(out, base), 'wb').write(data)
                elif base.lower().endswith('.json'):
                    open(os.path.join(cat.MASTER_MANIFESTS, base), 'wb').write(data)
        found[cid] = out
    return found


def load_registry():
    reg = json.load(open(cat.GLB_REGISTRY, encoding='utf-8'))
    sockets, anims, ids = {}, {}, {}
    for kind, models in reg['models'].items():
        for m in models:
            ids[m['id']] = m
            for s in m['sockets']:
                sockets.setdefault(s['name'], []).append(m['id'])
            for a in m['animations']:
                anims.setdefault(a['name'], []).append(m['id'])
    return sockets, anims, ids


def resolve_socket(ref, sockets):
    out = []
    for part in [p.strip() for p in str(ref).split('/') if p.strip()]:
        if part in SOCKET_ALIASES:
            out += SOCKET_ALIASES[part]
            continue
        names = [part]
        m = re.match(r'^(.*?)(\d+)\.\.(\d+)(.*)$', part)
        if m:
            pre, a, b, post = m.groups()
            width = len(a)
            names = [f'{pre}{str(i).zfill(width)}{post}' for i in range(int(a), int(b) + 1)]
        for n in names:
            cand = [n, n if n.startswith('Socket_') else 'Socket_' + n]
            hit = next((c for c in cand if c in sockets), None)
            if hit is None:
                # Designer shorthand omitted a middle segment: Gate1_X_ThreadCenter.
                full = n if n.startswith('Socket_') else 'Socket_' + n
                head, _, tail = full.rpartition('_')
                rx = re.compile('^' + re.escape(head) + r'_[A-Za-z0-9]+_' + re.escape(tail) + '$')
                fuzzy = [s for s in sockets if rx.match(s)]
                hit = fuzzy[0] if len(fuzzy) == 1 else None
            if hit is None:
                return None
            out.append(hit)
    return out


def model_for_text(text, ids, kind_prefix):
    """Map designer text like 'Tier 1 — ROV-7 … (tier1_…_hq_v2.glb)' to an id."""
    t = str(text).lower()
    m = re.search(r'(tier|t)\s*(\d)', t) if kind_prefix == 'tier' else re.search(r'(#|\b)(\d)\b', t)
    for mid, rec in ids.items():
        if kind_prefix == 'tier' and rec['kind'] == 'ships' and m and rec.get('tier') == int(m.group(2)):
            return mid
        if kind_prefix == 'creature' and rec['kind'] == 'creatures' and m and rec.get('tier') == int(m.group(2)):
            return mid
        if kind_prefix == 'powerup' and rec['kind'] == 'powerups':
            if rec['display_name'].lower().replace('-', ' ') in t.replace('-', ' '):
                return mid
    return None


def encode(src, dst):
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    r = subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', src, '-c:a', 'libvorbis', '-q:a', '4',
                        '-ar', '44100', dst], capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError(f'ffmpeg failed for {src}: {r.stderr}')
    return dst


def main():
    check_only = '--check' in sys.argv
    wav_dirs = unpack()
    sockets, anims, ids = load_registry()
    master_src = json.load(open(os.path.join(cat.MASTER_MANIFESTS, 'master_audio_index_all_7_categories.json'),
                                encoding='utf-8'))
    buses = master_src['bus_architecture']
    problems = []
    manifests = {}
    jobs = []
    seen_ids = set()
    for cid, prefix, folder, name, bus in cat.AUDIO_CATEGORIES:
        src_name = next(c['manifest'] for c in master_src['categories'] if c['category_id'] == cid)
        src = json.load(open(os.path.join(cat.MASTER_MANIFESTS, src_name), encoding='utf-8'))
        raw_entries = src.get('assets') or src.get('tracks') or []
        entries = []
        for e in raw_entries:
            e = dict(e)
            wav = e.pop('filename')
            ogg = os.path.splitext(wav)[0] + '.ogg'
            if e['id'] in seen_ids:
                problems.append(f"duplicate id {e['id']}")
            seen_ids.add(e['id'])
            src_path = os.path.join(wav_dirs[cid], wav)
            if not os.path.exists(src_path):
                problems.append(f'{wav}: master missing')
            norm = {
                'id': e.pop('id'),
                'file': ogg,
                'path': f'assets/audio/ogg/{folder}/{ogg}',
                'source_wav': wav,
                'category_id': cid,
                'bus': bus,
                'type': e.pop('type', None) or ('loop' if e.get('loop') else 'oneshot'),
                'loop': bool(e.pop('loop', False)),
                'duration_sec': e.pop('duration_sec', None),
                'volume': e.pop('recommended_volume', None),
                **{k: e.pop(k, v) for k, v in BUS_DEFAULTS[bus].items()},
            }
            refs = e.pop('attach_to_sockets', None)
            one = e.pop('attach_to_socket', None)
            if refs is None and one is not None:
                refs = [one]
            if isinstance(refs, str):
                refs = [refs]
            if refs:
                resolved, owners = [], {}
                for ref in refs:
                    r = resolve_socket(ref, sockets)
                    if r is None:
                        problems.append(f"{norm['id']}: unresolved socket {ref!r}")
                        continue
                    for s in r:
                        if s not in resolved:
                            resolved.append(s)
                            owners[s] = sockets[s]
                norm['attach_to_sockets'] = resolved
                norm['socket_owners'] = owners
            for field, kp in (('ship', 'tier'), ('creature', 'creature'), ('powerup', 'powerup')):
                if field in e:
                    label = str(e[field])
                    mid = '*' if 'shared' in label.lower() else model_for_text(label, ids, kp)
                    norm[field + '_label'] = e.pop(field)
                    if mid is None:
                        problems.append(f"{norm['id']}: cannot resolve {field} {norm[field + '_label']!r}")
                    norm[field + '_id'] = mid
            anim = e.get('sync_animation')
            if anim:
                names = [ANIM_ALIASES.get(a, a) for a in (anim if isinstance(anim, list) else [anim])]
                for a in names:
                    if a not in anims:
                        problems.append(f"{norm['id']}: sync_animation {a!r} not in any model")
                e['sync_animation'] = names if isinstance(anim, list) else names[0]
                norm['animation_owners'] = {a: anims.get(a, []) for a in names}
            norm.update(e)  # every remaining designer field, verbatim
            entries.append(norm)
            jobs.append((src_path, os.path.join(cat.AUDIO_OGG_OUT, folder, ogg)))
        manifests[cid] = {
            'schema_version': cat.SCHEMA_VERSION,
            'category_id': cid,
            'category_key': folder,
            'name': name,
            'bus': bus,
            'folder': f'assets/audio/ogg/{folder}/',
            'source_manifest': src_name,
            'global_mix_rules': src.get('global_mix_rules', {}),
            **({'ram_preload_note': src['ram_preload_note']} if 'ram_preload_note' in src else {}),
            'entry_count': len(entries),
            'entries': entries,
        }

    if len(jobs) != EXPECTED_FILES:
        problems.append(f'expected {EXPECTED_FILES} audio files, manifests list {len(jobs)}')
    if problems:
        for p in problems:
            print('PROBLEM:', p)
        sys.exit(1)

    if not check_only:
        if shutil.which('ffmpeg') is None:
            sys.exit('ffmpeg not found on PATH')
        with cf.ThreadPoolExecutor(max_workers=os.cpu_count() or 4) as ex:
            list(ex.map(lambda j: encode(*j), jobs))
        sizes = [os.path.getsize(d) for _, d in jobs]
        if min(sizes) == 0:
            sys.exit('an encoded file is empty')
        total_mb = sum(sizes) / 1e6
        if total_mb > MAX_TOTAL_MB:
            sys.exit(f'total OGG size {total_mb:.1f} MB exceeds {MAX_TOTAL_MB} MB')
        for cid, m in manifests.items():
            m['total_bytes'] = sum(os.path.getsize(os.path.join(cat.ROOT, e['path'])) for e in m['entries'])

    os.makedirs(cat.AUDIO_MANIFEST_OUT, exist_ok=True)
    index = {
        'schema_version': cat.SCHEMA_VERSION,
        'project': 'HADAL — v3 soundbank',
        'audio_engine': 'flutter_soloud',
        'format': 'OGG Vorbis q4, 44.1 kHz stereo (masters: 16-bit 44.1 kHz WAV in art_source/v3_masters)',
        'total_audio_files': len(jobs),
        'bus_architecture': buses,
        'categories': [],
    }
    for cid, prefix, folder, name, bus in cat.AUDIO_CATEGORIES:
        m = manifests[cid]
        fname = m['source_manifest']
        json.dump(m, open(os.path.join(cat.AUDIO_MANIFEST_OUT, fname), 'w', encoding='utf-8'),
                  indent=1, ensure_ascii=False)
        index['categories'].append({
            'category_id': cid, 'key': folder, 'name': name, 'bus': bus,
            'manifest': f'assets/audio/manifests/{fname}', 'folder': m['folder'],
            'file_count': m['entry_count'], 'total_bytes': m.get('total_bytes'),
        })
    if not check_only:
        index['total_bytes'] = sum(c['total_bytes'] for c in index['categories'])
    json.dump(index, open(os.path.join(cat.AUDIO_MANIFEST_OUT, 'master_audio_index_all_7_categories.json'), 'w',
                          encoding='utf-8'), indent=1, ensure_ascii=False)
    tot = index.get('total_bytes')
    print(f'{len(jobs)} entries, 8 manifests written'
          + (f', OGG total {tot / 1e6:.2f} MB' if tot else ' (check only)'))


if __name__ == '__main__':
    main()
