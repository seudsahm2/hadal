"""Import the v3 designer GLBs into the bundled asset tree.

    python tools/import_v3_models.py

1. Reads every ZIP under art_source/v3_masters/zips/<kind>/ and extracts its
   single .glb to art_source/v3_masters/models/<kind>/<canonical_id>.glb
   (lossless designer master, never bundled).
2. For RUNTIME_KINDS writes an optimised copy to
   assets/models/<kind>/<canonical_id>.glb:
     * embedded textures downscaled to TEXTURE_MAX[kind] and re-encoded
       (JPEG q85 for opaque maps, optimised PNG where alpha is used);
     * 32-bit indices -> 16-bit when every primitive has < 65,536 verts;
     * float COLOR_0 -> normalised UNSIGNED_BYTE (core glTF, lossless at
       display precision).
   Node names (sockets), hierarchy, morph targets and animations are
   untouched. Structures are build-time inputs and stay masters-only.
"""
import io
import json
import os
import struct
import sys
import zipfile

from PIL import Image

sys.path.insert(0, os.path.dirname(__file__))
import v3_asset_catalog as cat  # noqa: E402


def read_glb(data):
    magic, version, _ = struct.unpack('<4sII', data[:12])
    assert magic == b'glTF' and version == 2, 'not a glTF 2.0 binary'
    jlen, jtype = struct.unpack('<II', data[12:20])
    assert jtype == 0x4E4F534A
    j = json.loads(data[20:20 + jlen])
    off = 20 + jlen
    binary = b''
    if off < len(data):
        blen, btype = struct.unpack('<II', data[off:off + 8])
        assert btype == 0x004E4942
        binary = data[off + 8:off + 8 + blen]
    return j, binary


def write_glb(j, binary):
    js = json.dumps(j, separators=(',', ':')).encode('utf-8')
    js += b' ' * ((4 - len(js) % 4) % 4)
    binary += b'\x00' * ((4 - len(binary) % 4) % 4)
    total = 12 + 8 + len(js) + (8 + len(binary) if binary else 0)
    out = struct.pack('<4sII', b'glTF', 2, total) + struct.pack('<II', len(js), 0x4E4F534A) + js
    if binary:
        out += struct.pack('<II', len(binary), 0x004E4942) + binary
    return out


def recode_image(raw, max_edge):
    im = Image.open(io.BytesIO(raw))
    im.load()
    has_alpha = im.mode in ('RGBA', 'LA') or (im.mode == 'P' and 'transparency' in im.info)
    if has_alpha:
        a = im.convert('RGBA').getchannel('A')
        has_alpha = a.getextrema()[0] < 250
    w, h = im.size
    if max(w, h) > max_edge:
        k = max_edge / max(w, h)
        im = im.resize((max(1, round(w * k)), max(1, round(h * k))), Image.LANCZOS)
    buf = io.BytesIO()
    if has_alpha:
        im.convert('RGBA').save(buf, 'PNG', optimize=True)
        mime = 'image/png'
    else:
        im.convert('RGB').save(buf, 'JPEG', quality=85, optimize=True, progressive=False)
        mime = 'image/jpeg'
    new = buf.getvalue()
    if len(new) >= len(raw) and max(w, h) <= max_edge:
        return raw, None  # already optimal: keep the original bytes
    return new, mime


def _view_users(j):
    users = {}
    for i, a in enumerate(j.get('accessors', [])):
        if 'bufferView' in a:
            users.setdefault(a['bufferView'], []).append(i)
    return users


def _compact_geometry(j, binary, replace):
    """Shrink index and vertex-colour accessors whose view they own alone."""
    import numpy as np
    views = j['bufferViews']
    users = _view_users(j)
    accs = j['accessors']

    def owned(ai):
        a = accs[ai]
        v = a.get('bufferView')
        return (v is not None and users.get(v) == [ai]
                and not views[v].get('byteStride') and a.get('byteOffset', 0) == 0)

    def raw(ai, dtype, n):
        v = views[accs[ai]['bufferView']]
        return np.frombuffer(binary, dtype=dtype, count=accs[ai]['count'] * n,
                             offset=v.get('byteOffset', 0))

    for m in j.get('meshes', []):
        for p in m['primitives']:
            ii = p.get('indices')
            if ii is not None and accs[ii]['componentType'] == 5125 and owned(ii):
                idx = raw(ii, '<u4', 1)
                if idx.size and idx.max() < 65535:
                    replace[accs[ii]['bufferView']] = idx.astype('<u2').tobytes()
                    accs[ii]['componentType'] = 5123
            ci = p['attributes'].get('COLOR_0')
            if ci is not None and accs[ci]['componentType'] == 5126 and owned(ci):
                n = 4 if accs[ci]['type'] == 'VEC4' else 3
                col = raw(ci, '<f4', n).reshape(-1, n)
                q = np.clip(np.round(col * 255.0), 0, 255).astype(np.uint8)
                if n == 3:  # glTF needs 4-byte aligned vertex elements
                    q = np.concatenate([q, np.full((len(q), 1), 255, np.uint8)], 1)
                    accs[ci]['type'] = 'VEC4'
                replace[accs[ci]['bufferView']] = q.tobytes()
                accs[ci]['componentType'] = 5121
                accs[ci]['normalized'] = True
                accs[ci].pop('min', None)
                accs[ci].pop('max', None)


def optimise(data, max_edge):
    j, binary = read_glb(data)
    views = j.get('bufferViews', [])
    replace = {}
    _compact_geometry(j, binary, replace)
    for img in j.get('images', []):
        if 'bufferView' not in img:
            continue
        bv = views[img['bufferView']]
        o = bv.get('byteOffset', 0)
        raw = binary[o:o + bv['byteLength']]
        new, mime = recode_image(raw, max_edge)
        if mime:
            img['mimeType'] = mime
        replace[img['bufferView']] = new
    # Repack the BIN chunk view by view (4-byte aligned), preserving order.
    out = bytearray()
    for i, bv in enumerate(views):
        if bv.get('buffer', 0) != 0:
            continue
        o = bv.get('byteOffset', 0)
        chunk = replace.get(i, binary[o:o + bv['byteLength']])
        while len(out) % 4:
            out.append(0)
        bv['byteOffset'] = len(out)
        bv['byteLength'] = len(chunk)
        out += chunk
    if j.get('buffers'):
        j['buffers'][0]['byteLength'] = len(out)
    j.setdefault('asset', {})['extras'] = {
        **j['asset'].get('extras', {}),
        'hadal_runtime_textures_max': max_edge,
    }
    return write_glb(j, bytes(out))


def main():
    total_in = total_out = 0
    count = 0
    for kind in cat.KINDS:
        zdir = os.path.join(cat.MASTER_ZIPS, kind)
        mdir = os.path.join(cat.MASTER_MODELS, kind)
        odir = os.path.join(cat.MODELS_OUT, kind)
        os.makedirs(mdir, exist_ok=True)
        if kind in cat.RUNTIME_KINDS:
            os.makedirs(odir, exist_ok=True)
        seen = set()
        for zname in sorted(os.listdir(zdir)):
            if not zname.lower().endswith('.zip'):
                continue
            entry = cat.match(kind, zname)
            if entry is None:
                sys.exit(f'{kind}/{zname}: not in catalog')
            cid = entry[1]
            if cid in seen:
                sys.exit(f'{kind}: two archives map to {cid}')
            seen.add(cid)
            with zipfile.ZipFile(os.path.join(zdir, zname)) as z:
                glbs = [n for n in z.namelist() if n.lower().endswith('.glb')]
                if len(glbs) != 1:
                    sys.exit(f'{zname}: expected exactly one .glb, found {glbs}')
                data = z.read(glbs[0])
            open(os.path.join(mdir, cid + '.glb'), 'wb').write(data)
            total_in += len(data)
            count += 1
            if kind not in cat.RUNTIME_KINDS:
                print(f'{kind:10s} {cid:46s} {len(data) / 1e6:5.2f} MB  (master only: build-time input)')
                continue
            opt = optimise(data, cat.TEXTURE_MAX[kind])
            read_glb(opt)  # round-trip sanity check
            open(os.path.join(odir, cid + '.glb'), 'wb').write(opt)
            total_out += len(opt)
            print(f'{kind:10s} {cid:46s} {len(data) / 1e6:5.2f} MB -> {len(opt) / 1e6:5.2f} MB')
        expected = len(cat.KINDS[kind])
        if len(seen) != expected:
            sys.exit(f'{kind}: imported {len(seen)} of {expected}')
    print(f'\n{count} models imported ({total_in / 1e6:.1f} MB of masters); '
          f'bundled runtime GLBs: {total_out / 1e6:.1f} MB')


if __name__ == '__main__':
    main()
