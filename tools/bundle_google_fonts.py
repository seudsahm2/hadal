"""Bundle the exact Google Fonts files the app uses so text works offline.

Reads hashes from the google_fonts package source, downloads from Google's
font CDN, verifies SHA-256 + length, writes assets/google_fonts/<Family>-<Variant>.ttf.
"""
import hashlib, os, re, sys, urllib.request

PKG = os.path.expanduser('~/AppData/Local/Pub/Cache/hosted/pub.dev/google_fonts-6.3.3/lib/src/google_fonts_parts')
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'google_fonts')
NAMES = {100:'Thin',200:'ExtraLight',300:'Light',400:'Regular',500:'Medium',600:'SemiBold',700:'Bold',800:'ExtraBold',900:'Black'}
WANT = {
    ('rajdhani', 'part_r.g.dart', 'Rajdhani'): [(400,'normal'),(500,'normal'),(600,'normal'),(700,'normal')],
    ('jetBrainsMono', 'part_j.g.dart', 'JetBrainsMono'): [(400,'normal'),(500,'normal'),(600,'normal'),(700,'normal'),(800,'normal')],
    ('lilitaOne', 'part_l.g.dart', 'LilitaOne'): [(400,'normal')],
    ('nunito', 'part_n.g.dart', 'Nunito'): [(400,'normal'),(600,'normal'),(700,'normal'),(800,'normal'),(900,'normal')],
    ('inter', 'part_i.g.dart', 'Inter'): [(400,'normal'),(500,'normal'),(600,'normal'),(700,'normal')],
    ('exo2', 'part_e.g.dart', 'Exo2'): [(600,'normal'),(700,'normal'),(800,'italic'),(900,'italic')],
}
for (fn, part, fam), variants in WANT.items():
    src = open(os.path.join(PKG, part), encoding='utf-8').read()
    start = src.index(f'static TextStyle {fn}(')
    block = src[start:src.index('return googleFontsTextStyle', start)]
    entries = re.findall(r"fontWeight: FontWeight\.w(\d+),\s*fontStyle: FontStyle\.(\w+),\s*\): GoogleFontsFile\(\s*'([0-9a-f]+)',\s*(\d+)", block)
    table = {(int(w), s): (h, int(n)) for w, s, h, n in entries}
    for w, s in variants:
        h, n = table[(w, s)]
        part_name = NAMES[w]
        if s == 'italic':
            part_name = 'Italic' if w == 400 else part_name + 'Italic'
        path = os.path.join(OUT, f'{fam}-{part_name}.ttf')
        if os.path.exists(path) and hashlib.sha256(open(path, 'rb').read()).hexdigest() == h:
            continue
        for attempt in range(4):
            try:
                data = urllib.request.urlopen(f'https://fonts.gstatic.com/s/a/{h}.ttf', timeout=90).read()
                break
            except Exception as e:  # flaky network: retry
                print('retry', os.path.basename(path), e)
        else:
            sys.exit(f'download failed: {path}')
        if len(data) != n or hashlib.sha256(data).hexdigest() != h:
            sys.exit(f'checksum mismatch for {path}')
        open(path, 'wb').write(data)
        print('ok', os.path.basename(path), n)
