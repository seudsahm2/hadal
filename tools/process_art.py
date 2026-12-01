"""HADAL art pipeline (docs/HADAL_V2_DESIGN.md §9).

Raw generated images (black backgrounds, no alpha) live in art_source/ and are
NOT bundled. This script keys out the black background into alpha, trims,
downsizes to draw size, makes the rock texture seamless, and writes named PNGs
into assets/images/.

Usage: python tools/process_art.py [raw_dir]
"""
import os
import shutil
import sys

import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
IMAGES = os.path.join(ROOT, 'assets', 'images')
RAW = os.path.join(ROOT, 'art_source', 'raw_2026-12-01')
PREFIX = 'photo_{}_2026-12-01_07-16-11.jpg'

# number -> (output name, mode, max size)
#   cutout : key black -> alpha, trim, fit within max size
#   tile   : seamless opaque texture, square max size
#   opaque : keep as-is (no alpha), fit within max size
MAP = {
    1: ('ent_electric_stingray', 'cutout', 384),
    2: ('ent_electric_gulper', 'cutout', 384),
    3: ('ent_bioluminescent_kelp', 'cutout', 512),
    4: ('bg_sperm_whale', 'cutout', 512),
    5: ('bg_abyssal_anglerfish', 'cutout', 384),
    6: ('bg_colossal_squid', 'cutout', 448),
    7: ('bg_giant_oarfish', 'cutout', 448),
    8: ('bg_hammerhead_shark', 'cutout', 384),
    9: ('bg_sperm_whale_b', 'cutout', 512),
    10: ('proj_abyssal_rail_lance', 'cutout', 512),
    11: ('wpn_bioluminescent_swarm', 'cutout', 384),
    12: ('proj_vortex_tow_harpoon', 'cutout', 320),
    13: ('proj_depth_charge_fusion', 'cutout', 256),
    14: ('proj_cavitation_torpedo', 'cutout', 320),
    15: ('proj_hydro_shock_nova', 'cutout', 384),
    16: ('bg_trench_backdrop', 'opaque', 900),
    17: ('lumen_crystal', 'cutout', 160),
    18: ('glass_jelly', 'cutout', 256),
    19: ('thermal_vent', 'cutout', 384),
    20: ('rock_basalt_tile', 'tile', 512),
    21: ('supply_cache', 'cutout', 192),
}


def key_black(img: Image.Image, lo=10.0, hi=46.0) -> Image.Image:
    """Alpha from brightness; un-premultiply colour so edges don't go grey."""
    a = np.asarray(img.convert('RGB')).astype(np.float32)
    lum = a.max(axis=2)
    alpha = np.clip((lum - lo) / (hi - lo), 0.0, 1.0)
    alpha = alpha * alpha * (3 - 2 * alpha)  # smoothstep
    safe = np.maximum(alpha, 1e-3)[..., None]
    rgb = np.where(alpha[..., None] > 0, np.clip(a / safe, 0, 255) * (alpha[..., None] < 1) + a * (alpha[..., None] >= 1), 0)
    out = np.dstack([rgb, alpha * 255]).astype(np.uint8)
    return Image.fromarray(out, 'RGBA')


def trim(img: Image.Image, pad=6) -> Image.Image:
    alpha = np.asarray(img)[..., 3]
    ys, xs = np.where(alpha > 8)
    if len(xs) == 0:
        return img
    x0, x1 = max(xs.min() - pad, 0), min(xs.max() + pad, img.width)
    y0, y1 = max(ys.min() - pad, 0), min(ys.max() + pad, img.height)
    return img.crop((x0, y0, x1, y1))


def fit(img: Image.Image, max_size: int) -> Image.Image:
    s = min(1.0, max_size / max(img.size))
    if s < 1.0:
        img = img.resize((round(img.width * s), round(img.height * s)), Image.LANCZOS)
    return img


def seamless(img: Image.Image, size: int) -> Image.Image:
    img = img.convert('RGB').resize((size, size), Image.LANCZOS)
    a = np.asarray(img).astype(np.float32)
    shifted = np.roll(np.roll(a, size // 2, axis=0), size // 2, axis=1)
    t = np.linspace(-1, 1, size)
    wx = 1 - np.abs(t)
    w = np.minimum.outer(wx, wx)  # 1 at centre, 0 at edges
    w = np.clip(w * 2.2, 0, 1)[..., None]
    out = a * w + shifted * (1 - w)
    return Image.fromarray(out.astype(np.uint8), 'RGB')


def derived() -> None:
    """Sprites cut or recoloured from other paintings."""
    fan = Image.open(os.path.join(IMAGES, 'wpn_bioluminescent_swarm.png')).convert('RGBA')
    w, h = fan.size
    bolt = trim(fan.crop((int(w * 0.44), 0, int(w * 0.56), h)))
    bolt.save(os.path.join(IMAGES, 'proj_bioluminescent_swarm.png'), optimize=True)
    # Flak: same bolt, shifted from violet to hot cyan.
    a = np.asarray(bolt).astype(np.float32)
    r, g, b, al = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
    lum = (r * 0.3 + g * 0.59 + b * 0.11) / 255.0
    flak = np.dstack([lum * 120 + 40, lum * 255, lum * 255, al]).clip(0, 255).astype(np.uint8)
    Image.fromarray(flak, 'RGBA').save(os.path.join(IMAGES, 'proj_trench_bouncer_flak.png'), optimize=True)
    # Cryo cutter: the beam, bleached to ice white-blue.
    beam = np.asarray(Image.open(os.path.join(IMAGES, 'proj_abyssal_rail_lance.png')).convert('RGBA')).astype(np.float32)
    lum = (beam[..., 0] * 0.3 + beam[..., 1] * 0.59 + beam[..., 2] * 0.11) / 255.0
    ice = np.dstack([lum * 200 + 40, lum * 235 + 20, lum * 255, beam[..., 3]]).clip(0, 255).astype(np.uint8)
    Image.fromarray(ice, 'RGBA').save(os.path.join(IMAGES, 'proj_cryo_wake_cutter.png'), optimize=True)
    for f in ['proj_bioluminescent_swarm', 'proj_trench_bouncer_flak', 'proj_cryo_wake_cutter']:
        print(f'{f:28s} {Image.open(os.path.join(IMAGES, f + ".png")).size}')


def main() -> None:
    raw = sys.argv[1] if len(sys.argv) > 1 else RAW
    os.makedirs(raw, exist_ok=True)
    # Move raw drops out of the bundled assets folder.
    for n in MAP:
        src = os.path.join(IMAGES, PREFIX.format(n))
        if os.path.exists(src):
            shutil.move(src, os.path.join(raw, PREFIX.format(n)))
    for n, (name, mode, size) in MAP.items():
        path = os.path.join(raw, PREFIX.format(n))
        img = Image.open(path)
        if mode == 'tile':
            out = seamless(img, size)
        elif mode == 'opaque':
            out = fit(img.convert('RGB'), size)
        else:
            out = fit(trim(key_black(img)), size)
        dst = os.path.join(IMAGES, name + '.png')
        out.save(dst, optimize=True)
        print(f'{name:28s} {out.size} {os.path.getsize(dst) // 1024} KB')
    derived()


# Existing assets that were shipped far larger than they are drawn.
# name -> (max size, output name or None to keep). Originals are kept in
# art_source/legacy_originals/ (not bundled).
LEGACY = {
    'mod_emp_charge.png': (256, None),
    'mod_gyro_scramble.png': (256, None),
    'mod_phantom_echo.png': (256, None),
    'mod_pressure_shear.png': (256, None),
    'mod_silt_cloud.png': (256, None),
    'emp_mine.png': (192, None),
    'aether_ore.png': (256, None),
    'pod_vespera_dart.png': (720, None),
    'pod_aegis_bastion.png': (720, None),
    'pod_specter_mk4.png': (720, None),
    'photo_1_2026-11-28_23-22-05.jpg': (512, 'hadal_logo.jpg'),
    'photo_2_2026-11-28_23-22-05.jpg': (1280, 'splash_backdrop.jpg'),
}
# Unused in the bundle: moved to art_source only.
RETIRE = ['mod_emp_charge.jpg', 'mod_gyro_scramble.jpg', 'mod_phantom_echo.jpg',
          'mod_pressure_shear.jpg', 'mod_silt_cloud.jpg']


def legacy() -> None:
    keep = os.path.join(ROOT, 'art_source', 'legacy_originals')
    os.makedirs(keep, exist_ok=True)
    for f in RETIRE + list(LEGACY):
        src = os.path.join(IMAGES, f)
        if os.path.exists(src) and not os.path.exists(os.path.join(keep, f)):
            shutil.move(src, os.path.join(keep, f))
        elif os.path.exists(src) and f in RETIRE:
            os.remove(src)
    for f, (size, out_name) in LEGACY.items():
        img = Image.open(os.path.join(keep, f))
        img = fit(img, size)
        dst = os.path.join(IMAGES, out_name or f)
        if dst.endswith('.jpg'):
            img.convert('RGB').save(dst, quality=88, optimize=True)
        else:
            img.save(dst, optimize=True)
        print(f'{os.path.basename(dst):28s} {img.size} {os.path.getsize(dst) // 1024} KB')


if __name__ == '__main__':
    if len(sys.argv) > 1 and sys.argv[1] == '--legacy':
        legacy()
    else:
        main()
