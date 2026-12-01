"""HADAL soundtrack + SFX composer (pure numpy synthesis, encoded with ffmpeg).

Everything is generated from scratch (no samples), so the audio is fully owned.
Music loops are rendered with *circular* reverb so they loop seamlessly.

Usage:  python tools/compose_hadal_audio.py
Output: assets/audio/*.ogg
"""
import os
import subprocess
import tempfile
import wave

import numpy as np

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'audio')
RNG = np.random.default_rng(7)

# ---------------------------------------------------------------- primitives


def t_axis(sec):
    return np.arange(int(sec * SR)) / SR


def midi(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def env_adsr(n, a=0.005, d=0.1, s=0.6, r=0.1, sustain_sec=None):
    a_n, d_n, r_n = int(a * SR), int(d * SR), int(r * SR)
    hold = max(n - a_n - d_n - r_n, 0) if sustain_sec is None else int(sustain_sec * SR)
    e = np.concatenate([
        np.linspace(0, 1, max(a_n, 1)),
        np.linspace(1, s, max(d_n, 1)),
        np.full(hold, s),
        np.linspace(s, 0, max(r_n, 1)),
    ])
    if len(e) < n:
        e = np.pad(e, (0, n - len(e)))
    return e[:n]


def env_exp(n, decay):
    return np.exp(-np.arange(n) / (decay * SR))


def saw(f, t, detune=0.0):
    ph = (f * (1 + detune)) * t
    return 2 * (ph - np.floor(ph + 0.5))


def square(f, t, pw=0.5):
    ph = (f * t) % 1.0
    return np.where(ph < pw, 1.0, -1.0)


def sine(f, t):
    return np.sin(2 * np.pi * f * t)


def noise(n):
    return RNG.uniform(-1, 1, n)


def fft_filter(x, lo=None, hi=None):
    """Brick-ish band filter in the frequency domain with soft edges."""
    n = len(x)
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1 / SR)
    g = np.ones_like(f)
    if hi is not None:
        g *= 1 / (1 + (f / hi) ** 4)
    if lo is not None:
        g *= 1 / (1 + (lo / np.maximum(f, 1e-3)) ** 4)
    return np.fft.irfft(X * g, n)


def sweep_filter(x, f0, f1, chunk=512):
    """Time-varying lowpass (cutoff glides f0→f1) via overlapping chunks."""
    out = np.zeros_like(x)
    n = len(x)
    win = np.hanning(chunk * 2)
    for i in range(0, n, chunk):
        seg = x[max(i - chunk, 0): i + chunk]
        if len(seg) < 8:
            continue
        k = i / max(n, 1)
        fc = f0 * (f1 / f0) ** k
        y = fft_filter(seg, hi=fc)
        w = win[: len(y)] if len(y) == len(win) else np.hanning(len(y))
        out[max(i - chunk, 0): max(i - chunk, 0) + len(y)] += y * w
    return out / 1.0


def reverb_ir(sec=1.8, damp=3000, seed=3):
    r = np.random.default_rng(seed)
    n = int(sec * SR)
    ir = r.uniform(-1, 1, n) * np.exp(-np.arange(n) / (sec * SR / 5))
    ir = fft_filter(ir, hi=damp)
    ir[0] = 0
    return ir / np.sqrt(np.sum(ir ** 2))


def convolve(x, ir, circular=False):
    if circular:
        n = len(x)
        irp = np.zeros(n)
        irp[: min(len(ir), n)] = ir[:n]
        return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(irp), n)
    n = len(x) + len(ir) - 1
    size = 1 << (n - 1).bit_length()
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)
    return y[:n]


def place(buf, sig, at):
    i = int(at * SR)
    if i >= len(buf):
        return
    j = min(len(buf), i + len(sig))
    buf[i:j] += sig[: j - i]


def add(*xs):
    """Sum signals of different lengths (zero-padded)."""
    n = max(len(x) for x in xs)
    out = np.zeros(n)
    for x in xs:
        out[: len(x)] += x
    return out


def norm(x, peak=0.89):
    m = np.max(np.abs(x)) + 1e-9
    return x * (peak / m)


def soft_clip(x, drive=1.2):
    return np.tanh(x * drive) / np.tanh(drive)


def write_ogg(name, x, quality=4, stereo=None):
    x = np.clip(x, -1, 1)
    with tempfile.NamedTemporaryFile(suffix='.wav', delete=False) as tmp:
        path = tmp.name
    if stereo is not None:
        data = np.stack([np.clip(stereo[0], -1, 1), np.clip(stereo[1], -1, 1)], axis=1)
        ch = 2
    else:
        data = x[:, None]
        ch = 1
    with wave.open(path, 'w') as w:
        w.setnchannels(ch)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((data * 32767).astype('<i2').tobytes())
    dst = os.path.join(OUT, name + '.ogg')
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', path, '-c:a', 'libvorbis', '-q:a', str(quality), dst], check=True)
    os.remove(path)
    print(f'{name + ".ogg":30s} {len(x) / SR:5.1f}s {os.path.getsize(dst) // 1024:5d} KB')


# ---------------------------------------------------------------- instruments


def kick(dur=0.45, punch=1.0):
    t = t_axis(dur)
    f = 45 + 110 * np.exp(-t * 32)
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) * env_exp(len(t), 0.18)
    click = fft_filter(noise(len(t)), lo=2000) * env_exp(len(t), 0.004) * 0.3
    return soft_clip((body + click) * punch, 1.6)


def snare(dur=0.3):
    t = t_axis(dur)
    tone = (sine(185, t) + 0.5 * sine(330, t)) * env_exp(len(t), 0.05)
    nz = fft_filter(noise(len(t)), lo=1500, hi=9000) * env_exp(len(t), 0.09)
    return tone * 0.5 + nz * 0.9


def clap(dur=0.35):
    n = int(dur * SR)
    out = np.zeros(n)
    for k, d in enumerate([0, 0.011, 0.022]):
        nz = fft_filter(noise(n), lo=900, hi=5000) * env_exp(n, 0.012 if k < 2 else 0.12)
        out[int(d * SR):] += nz[: n - int(d * SR)]
    return out


def hat(dur=0.08, open_=False):
    n = int((0.3 if open_ else dur) * SR)
    nz = fft_filter(noise(n), lo=7000)
    return nz * env_exp(n, 0.09 if open_ else 0.018)


def pluck(f, dur=0.3, bright=4000, kind='saw'):
    t = t_axis(dur)
    osc = saw(f, t) * 0.6 + saw(f, t, 0.006) * 0.4 if kind == 'saw' else square(f, t, 0.3)
    return fft_filter(osc, hi=bright) * env_exp(len(t), dur * 0.35)


def bell(f, dur=1.6):
    t = t_axis(dur)
    mod = sine(f * 3.5, t) * 2.2 * env_exp(len(t), 0.4)
    car = np.sin(2 * np.pi * f * t + mod)
    return car * env_exp(len(t), dur * 0.35) + 0.3 * sine(f * 2, t) * env_exp(len(t), 0.3)


def pad_chord(notes, dur, bright=1800):
    t = t_axis(dur)
    x = np.zeros(len(t))
    for n in notes:
        f = midi(n)
        for d in (-0.004, 0.0, 0.005):
            x += saw(f, t, d)
    x = fft_filter(x, hi=bright) / (len(notes) * 3)
    return x * env_adsr(len(t), a=0.4, d=0.4, s=0.85, r=0.6)


def bass_note(f, dur, cutoff=700):
    t = t_axis(dur)
    x = saw(f, t) * 0.7 + square(f / 2, t) * 0.3
    return fft_filter(x, hi=cutoff) * env_adsr(len(t), a=0.004, d=0.08, s=0.8, r=0.04)


# ---------------------------------------------------------------- music


def build_race(name, bpm, prog, scale_root, dark=False, bars=16):
    beat = 60 / bpm
    bar = beat * 4
    total = bars * bar
    n = int(total * SR)
    drums = np.zeros(n)
    bass = np.zeros(n)
    pads = np.zeros(n)
    arp = np.zeros(n)
    lead = np.zeros(n)
    pump = np.ones(n)
    k = kick(punch=1.2 if dark else 1.0)
    for b in range(bars):
        t0 = b * bar
        chord = prog[b % len(prog)]
        for q in range(4):
            place(drums, k, t0 + q * beat)
            i = int((t0 + q * beat) * SR)
            dk = int(beat * SR)
            pump[i: i + dk] = np.minimum(pump[i: i + dk], 0.35 + 0.65 * np.linspace(0, 1, len(pump[i: i + dk])) ** 0.6)
        if b % 4 != 0 or b > 0:
            for q in (1, 3):
                place(drums, snare() * 0.6, t0 + q * beat)
                place(drums, clap() * 0.5, t0 + q * beat)
        for s in range(16):
            amp = 0.35 if s % 2 else 0.2
            place(drums, hat(open_=(s % 4 == 2)) * amp, t0 + s * beat / 4)
        # offbeat rolling bass
        root = chord[0] - 24
        for e in range(8):
            note = root + (12 if e % 4 == 3 else 0)
            place(bass, bass_note(midi(note), beat / 2 * 0.9, 500 if dark else 800), t0 + e * beat / 2 + (beat / 4 if e % 2 == 0 else 0) * 0)
        place(pads, pad_chord([c for c in chord], bar, 1400 if dark else 2200), t0)
        # 16th arpeggio over the chord (enters at bar 4)
        if b >= 4:
            pattern = [0, 1, 2, 1, 0, 2, 1, 2]
            for s in range(16):
                note = chord[pattern[s % 8]] + 12 + (12 if s % 8 == 6 else 0)
                place(arp, pluck(midi(note), beat / 4 * 1.6, 3200 if dark else 5200), t0 + s * beat / 4)
        # hook melody (bars 8-15)
        if b >= 8:
            hook = [7, None, 5, 3, None, 5, 7, 10] if not dark else [3, None, 2, 0, None, 2, 3, 7]
            for e, step in enumerate(hook):
                if step is None:
                    continue
                f = midi(scale_root + 12 + step)
                place(lead, add(pluck(f, beat * 0.9, 2600, kind='square'), 0.4 * bell(f * 2, beat * 1.5)), t0 + e * beat / 2)
    # build-up riser in the last bar → loop restart feels like a drop
    t = t_axis(bar)
    riser = fft_filter(noise(len(t)), lo=400) * np.linspace(0, 1, len(t)) ** 2 * 0.25
    place(drums, riser, total - bar)

    ir = reverb_ir(1.6)
    wet_pad = convolve(pads * pump, ir, circular=True)
    wet_lead = convolve(lead + arp * 0.6, ir, circular=True)
    left = drums * 0.9 + bass * 0.75 + (pads * pump) * 0.35 + wet_pad * 0.25 + arp * 0.32 + lead * 0.4 + wet_lead * 0.18
    right = drums * 0.9 + bass * 0.75 + (pads * pump) * 0.35 + np.roll(wet_pad, 311) * 0.25 + np.roll(arp, 160) * 0.3 + lead * 0.4 + np.roll(wet_lead, 401) * 0.18
    mix = soft_clip(np.stack([left, right]) * 0.9, 1.3)
    mix = mix * (0.86 / np.max(np.abs(mix)))
    write_ogg(name, mix[0], quality=4, stereo=(mix[0], mix[1]))


def build_menu(name):
    bpm = 84
    beat = 60 / bpm
    bar = beat * 4
    prog = [[57, 60, 64], [53, 57, 60], [60, 64, 67], [55, 59, 62]]  # Am F C G
    bars = 16
    total = bars * bar
    n = int(total * SR)
    pads = np.zeros(n)
    bells = np.zeros(n)
    bass = np.zeros(n)
    perc = np.zeros(n)
    whale = np.zeros(n)
    motif = [(0, 76), (1.5, 74), (2, 72), (3, 71), (4.5, 69), (6, 72), (7, 74)]
    for b in range(bars):
        t0 = b * bar
        chord = prog[b % 4]
        place(pads, pad_chord(chord + [chord[0] + 12], bar * 1.05, 1500), t0)
        place(bass, bass_note(midi(chord[0] - 24), bar * 0.95, 300) * 0.9, t0)
        if b % 2 == 0 and b >= 2:
            for off, note in motif:
                place(bells, bell(midi(note), 2.2) * 0.5, t0 + off * beat / 2)
        for q in (0, 2):
            place(perc, kick(0.5, 0.6) * 0.5, t0 + q * beat)
        for s in range(8):
            place(perc, hat(0.05) * (0.12 if s % 2 else 0.07), t0 + s * beat / 2)
    # distant whale-song glides
    for at in (2.0, total * 0.55):
        t = t_axis(4.5)
        f = 180 + 120 * np.sin(np.linspace(0, np.pi, len(t))) ** 2
        ph = 2 * np.pi * np.cumsum(f) / SR
        place(whale, np.sin(ph) * env_adsr(len(t), 1.2, 0.5, 0.7, 2.0) * 0.18, at)
    ir = reverb_ir(3.2, 2400)
    wet = convolve(pads + bells + whale, ir, circular=True)
    left = pads * 0.5 + bells * 0.35 + bass * 0.6 + perc * 0.7 + wet * 0.55
    right = pads * 0.5 + np.roll(bells, 520) * 0.35 + bass * 0.6 + perc * 0.7 + np.roll(wet, 733) * 0.55
    mix = np.stack([left, right])
    mix = mix * (0.8 / np.max(np.abs(mix)))
    write_ogg(name, mix[0], quality=4, stereo=(mix[0], mix[1]))


def build_stinger(name, notes, step, final_hold, minor=False):
    total = step * len(notes) + final_hold
    n = int(total * SR)
    x = np.zeros(n)
    for i, note in enumerate(notes):
        dur = final_hold if i == len(notes) - 1 else step * 2
        sig = add(bell(midi(note), dur + 0.6) * 0.6, pluck(midi(note), dur, 4000) * 0.5)
        place(x, sig, i * step)
    chord = notes[-1]
    place(x, pad_chord([chord - 12, chord - 8 if not minor else chord - 9, chord - 5], final_hold, 3000) * 1.2, step * (len(notes) - 1))
    if not minor:
        t = t_axis(final_hold)
        sparkle = sum(sine(midi(chord + 24 + k), t) * env_exp(len(t), 0.3) * (0.15 / (k + 1)) for k in (0, 4, 7))
        place(x, sparkle, step * (len(notes) - 1))
    ir = reverb_ir(2.0)
    y = convolve(x, ir)[: n + int(1.0 * SR)]
    out = np.zeros(len(y))
    out[:n] += x
    out += y * 0.5
    write_ogg(name, norm(out, 0.85), quality=4)


# ---------------------------------------------------------------- sfx


def sfx(name, x, peak=0.9):
    write_ogg(name, norm(x, peak), quality=3)


def whoosh(dur, f0, f1, amp=1.0):
    n = int(dur * SR)
    return sweep_filter(noise(n), f0, f1) * env_adsr(n, dur * 0.3, dur * 0.2, 0.7, dur * 0.4) * amp


def tone_sweep(dur, f0, f1, kind='sine'):
    t = t_axis(dur)
    f = f0 * (f1 / f0) ** (t / dur)
    ph = np.cumsum(f) / SR
    if kind == 'saw':
        return 2 * (ph - np.floor(ph + 0.5))
    if kind == 'square':
        return np.where((ph % 1) < 0.5, 1.0, -1.0)
    return np.sin(2 * np.pi * ph)


def metal(dur, base, decay=0.6):
    t = t_axis(dur)
    parts = [1.0, 2.76, 5.40, 8.93, 13.34]
    x = sum(sine(base * p, t) * env_exp(len(t), decay / (1 + k * 0.6)) / (k + 1) for k, p in enumerate(parts))
    return x


def explosion(dur=1.6, size=1.0):
    n = int(dur * SR)
    t = t_axis(dur)
    body = sweep_filter(noise(n), 3000 * size, 120) * env_exp(n, 0.45 * size)
    sub = np.sin(2 * np.pi * np.cumsum(40 + 60 * np.exp(-t * 6)) / SR) * env_exp(n, 0.5)
    crack = fft_filter(noise(n), lo=2500) * env_exp(n, 0.02)
    return soft_clip(body * 1.2 + sub * 1.0 + crack * 0.6, 1.8)


def build_sfx():
    ir_small = reverb_ir(0.6, 5000, 9)

    def wet(x, mix=0.25):
        y = convolve(x, ir_small)
        out = np.zeros(len(y))
        out[: len(x)] += x
        return out + y * mix

    # UI
    t = t_axis(0.09)
    sfx('ui_tap', (sine(1400, t) * 0.5 + sine(2100, t) * 0.3) * env_exp(len(t), 0.02) + fft_filter(noise(len(t)), lo=3000) * env_exp(len(t), 0.004) * 0.3, 0.6)
    a = np.concatenate([bell(midi(79), 0.12)[: int(0.09 * SR)], bell(midi(86), 0.4)])
    sfx('ui_confirm', wet(a), 0.7)
    # Countdown
    t = t_axis(0.22)
    sfx('countdown_beep', wet((sine(880, t) + 0.4 * sine(1760, t)) * env_adsr(len(t), 0.004, 0.05, 0.6, 0.08)), 0.8)
    go = add(pad_chord([72, 76, 79, 84], 0.9, 6000) * 2, whoosh(0.9, 400, 6000, 0.6))
    t = t_axis(0.9)
    go = add(go, (sine(1046, t) + sine(1318, t)) * env_exp(len(t), 0.25) * 0.5)
    sfx('countdown_go', wet(go, 0.35), 0.9)
    # Movement
    sfx('boost', whoosh(0.9, 200, 7000) + tone_sweep(0.9, 180, 720, 'saw') * env_adsr(int(0.9 * SR), 0.05, 0.3, 0.5, 0.4) * 0.25)
    sfx('pickup', wet(add(*[np.pad(bell(midi(n), 0.5) * 0.6, (int(i * 0.06 * SR), 0)) for i, n in enumerate([76, 81, 88])])), 0.8)
    sparkle = np.zeros(int(0.5 * SR))
    for i, f in enumerate([2637, 3520, 4186]):
        t = t_axis(0.3)
        place(sparkle, sine(f, t) * env_exp(len(t), 0.06), i * 0.035)
    sfx('graze', wet(sparkle, 0.4), 0.55)
    # Collisions
    sfx('scrape', fft_filter(noise(int(0.45 * SR)), lo=900, hi=5000) * env_adsr(int(0.45 * SR), 0.01, 0.1, 0.5, 0.2) + metal(0.45, 610, 0.15) * 0.3, 0.75)
    t = t_axis(0.9)
    thump = np.sin(2 * np.pi * np.cumsum(60 + 140 * np.exp(-t * 25)) / SR) * env_exp(len(t), 0.18)
    sfx('impact', soft_clip(thump * 1.2 + metal(0.9, 180, 0.5) * 0.6 + fft_filter(noise(len(t)), lo=1200) * env_exp(len(t), 0.03) * 0.6, 1.5))
    t = t_axis(0.35)
    sfx('bump', np.sin(2 * np.pi * np.cumsum(90 + 120 * np.exp(-t * 30)) / SR) * env_exp(len(t), 0.1) + metal(0.35, 320, 0.08) * 0.25, 0.8)
    # Weapons
    t = t_axis(0.7)
    thud = np.sin(2 * np.pi * np.cumsum(70 + 200 * np.exp(-t * 20)) / SR) * env_exp(len(t), 0.12)
    sfx('torpedo_fire', thud * 0.8 + whoosh(0.7, 3000, 300, 0.9) + fft_filter(noise(len(t)), lo=200, hi=900) * env_exp(len(t), 0.25) * 0.3)
    nova = explosion(1.4, 0.7) * 0.7 + tone_sweep(1.4, 900, 90, 'sine') * env_exp(int(1.4 * SR), 0.3) * 0.6
    sfx('nova', wet(nova, 0.4))
    sfx('lance_charge', tone_sweep(0.5, 220, 1760, 'saw') * env_adsr(int(0.5 * SR), 0.05, 0.1, 0.8, 0.05) * 0.35 + tone_sweep(0.5, 440, 3520) * 0.25, 0.6)
    t = t_axis(0.6)
    zap = tone_sweep(0.6, 2400, 120, 'saw') * env_exp(len(t), 0.18) + fft_filter(noise(len(t)), lo=3000) * env_exp(len(t), 0.06) * 0.6
    sfx('lance_fire', wet(soft_clip(zap, 1.4), 0.35))
    sfx('fusion_fire', thud * 0.6 + whoosh(0.7, 900, 200, 0.6))
    sfx('explosion', wet(explosion(1.8, 1.0), 0.3))
    pew = np.zeros(int(0.5 * SR))
    for i in range(2):
        place(pew, tone_sweep(0.16, 2200, 500, 'square') * env_exp(int(0.16 * SR), 0.05) * 0.5, i * 0.07)
    sfx('flak_fire', wet(pew, 0.2), 0.7)
    t = t_axis(0.25)
    sfx('ricochet', tone_sweep(0.25, 3800, 2600) * env_exp(len(t), 0.07) + metal(0.25, 1800, 0.05) * 0.3, 0.55)
    chain = np.zeros(int(0.7 * SR))
    for i in range(6):
        place(chain, metal(0.08, 900 + 120 * i, 0.03), i * 0.045)
    sfx('harpoon_fire', chain * 0.7 + whoosh(0.7, 2500, 400, 0.5), 0.8)
    t = t_axis(0.5)
    sfx('harpoon_hit', metal(0.5, 260, 0.35) + np.sin(2 * np.pi * np.cumsum(80 + 200 * np.exp(-t * 20)) / SR) * env_exp(len(t), 0.1), 0.85)
    sw = np.zeros(int(0.7 * SR))
    for i in range(5):
        place(sw, tone_sweep(0.14, 1800 + i * 220, 3400, 'square') * env_exp(int(0.14 * SR), 0.04) * 0.4, i * 0.045)
    sfx('swarm_fire', wet(sw, 0.3), 0.7)
    t = t_axis(0.8)
    ice = sum(sine(f, t) * env_exp(len(t), 0.35) for f in (2093, 2637, 3136, 4186)) * 0.25
    crack = fft_filter(noise(len(t)), lo=2000) * env_exp(len(t), 0.02)
    sfx('cryo', wet(ice + crack * 0.7 + whoosh(0.8, 6000, 1500, 0.3), 0.45), 0.8)
    # Getting hit / ecosystem
    t = t_axis(0.7)
    elec = (square(110, t) * 0.4 + fft_filter(noise(len(t)), lo=1500) * 0.6) * (0.5 + 0.5 * square(23, t)) * env_exp(len(t), 0.25)
    sfx('shock', soft_clip(elec, 2.0), 0.8)
    t = t_axis(0.6)
    sfx('hit_taken', soft_clip(np.sin(2 * np.pi * np.cumsum(50 + 160 * np.exp(-t * 18)) / SR) * env_exp(len(t), 0.2) * 1.2 + metal(0.6, 140, 0.3) * 0.4 + elec[: len(t)] * 0.3, 1.6))
    wob = np.sin(2 * np.pi * np.cumsum(500 + 300 * np.sin(np.arange(int(0.45 * SR)) / SR * 2 * np.pi * 18)) / SR) * env_exp(int(0.45 * SR), 0.15)
    sfx('jelly_zap', wob * 0.6 + elec[: int(0.45 * SR)] * 0.3, 0.6)
    bub = np.zeros(int(0.9 * SR))
    for i in range(9):
        f = 300 + RNG.uniform(0, 500)
        tt = t_axis(0.12)
        place(bub, np.sin(2 * np.pi * np.cumsum(f * (1 + 2.5 * tt / 0.12)) / SR) * env_exp(len(tt), 0.03), i * 0.06 + RNG.uniform(0, 0.03))
    sfx('urchin_pop', wet(bub + whoosh(0.9, 1200, 300, 0.4), 0.3), 0.7)
    sfx('current', whoosh(1.2, 300, 1500, 0.8) + sine(220, t_axis(1.2)) * env_adsr(int(1.2 * SR), 0.3, 0.3, 0.5, 0.5) * 0.15, 0.5)
    sfx('vent', fft_filter(noise(int(0.8 * SR)), lo=2000) * env_adsr(int(0.8 * SR), 0.05, 0.1, 0.8, 0.3) * 0.8 + whoosh(0.8, 800, 200, 0.5), 0.6)
    # Finish
    fin = np.zeros(int(2.4 * SR))
    for i, n in enumerate([72, 76, 79, 84, 88]):
        place(fin, bell(midi(n), 1.8) * 0.6, i * 0.08)
    sfx('lantern_touch', wet(fin, 0.5), 0.85)


def main():
    os.makedirs(OUT, exist_ok=True)
    build_menu('music_menu')
    # Twilight/Midnight: A minor drive. Abyss: darker D minor.
    build_race('music_race_a', 126, [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]], 57)
    build_race('music_race_b', 132, [[50, 53, 57], [46, 50, 53], [43, 46, 50], [45, 49, 52]], 50, dark=True)
    build_stinger('stinger_win', [72, 76, 79, 84], 0.11, 1.6)
    build_stinger('stinger_lose', [69, 67, 64, 60], 0.16, 1.4, minor=True)
    build_sfx()


if __name__ == '__main__':
    main()
