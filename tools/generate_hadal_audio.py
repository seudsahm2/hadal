import math
import os
import random
import struct
import wave

SAMPLE_RATE = 44100
OUT_DIR = os.path.join("assets", "audio")
os.makedirs(OUT_DIR, exist_ok=True)


def write_wav(filename: str, samples: list[float], normalize: float = 0.88) -> None:
    peak = max((abs(s) for s in samples), default=1.0)
    scale = (normalize / peak) if peak > 1e-6 else 1.0
    path = os.path.join(OUT_DIR, filename)
    with wave.open(path, "w") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        frames = bytearray()
        for s in samples:
            val = max(-1.0, min(1.0, s * scale))
            frames.extend(struct.pack("<h", int(val * 32767)))
        wf.writeframes(frames)
    print(f"Generated {path} ({len(samples) / SAMPLE_RATE:.2f}s)")


def lowpass(samples: list[float], cutoff_hz: float) -> list[float]:
    rc = 1.0 / (2.0 * math.pi * cutoff_hz)
    dt = 1.0 / SAMPLE_RATE
    alpha = dt / (rc + dt)
    out = [0.0] * len(samples)
    y = 0.0
    for i, x in enumerate(samples):
        y += alpha * (x - y)
        out[i] = y
    return out


def apply_fade(samples: list[float], fade_in_s: float, fade_out_s: float) -> list[float]:
    n = len(samples)
    fi = int(fade_in_s * SAMPLE_RATE)
    fo = int(fade_out_s * SAMPLE_RATE)
    out = list(samples)
    for i in range(min(fi, n)):
        out[i] *= i / max(1, fi)
    for i in range(min(fo, n)):
        out[n - 1 - i] *= i / max(1, fo)
    return out


# 1. bgm_abyssal_floor.wav — Seamless 24-second dark underwater ambient synth loop
def gen_bgm_abyssal_floor() -> None:
    dur = 24.0
    n = int(dur * SAMPLE_RATE)
    rng = random.Random(208901)
    pad_notes = [
        (0.0, 8.0, [36.71, 73.42, 110.0, 174.61]),
        (8.0, 16.0, [32.70, 65.41, 98.0, 164.81]),
        (16.0, 24.0, [29.14, 58.27, 87.31, 146.83]),
    ]
    samples = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        lfo_slow = 0.5 + 0.5 * math.sin(2.0 * math.pi * (1.0 / dur) * t)
        lfo_pulse = 0.5 + 0.5 * math.sin(2.0 * math.pi * (6.0 / dur) * t)
        val = 0.0

        sub_f = 882.0 / dur
        val += 0.35 * math.sin(2.0 * math.pi * sub_f * t)
        val += 0.14 * math.sin(2.0 * math.pi * (sub_f * 2.0) * t) * lfo_pulse

        for start, end, freqs in pad_notes:
            if start <= t < end:
                local_t = (t - start) / (end - start)
                env = math.sin(math.pi * local_t) ** 1.4
                for idx, f in enumerate(freqs):
                    detune = 1.0 + 0.0018 * math.sin(2.0 * math.pi * (2.0 / dur) * t + idx)
                    val += (0.11 * env) * math.sin(2.0 * math.pi * f * detune * t)

        echo_t = t % 6.0
        if echo_t < 1.8:
            ping_env = math.exp(-echo_t * 3.4) * (1.0 - math.exp(-echo_t * 60.0))
            val += 0.065 * ping_env * math.sin(2.0 * math.pi * 1318.5 * echo_t)

        val += 0.035 * (0.4 + 0.6 * lfo_slow) * rng.uniform(-1.0, 1.0)
        samples[i] = val

    samples = lowpass(samples, 680.0)
    xf = int(0.5 * SAMPLE_RATE)
    for i in range(xf):
        alpha = i / xf
        samples[i] = samples[i] * alpha + samples[n - xf + i] * (1.0 - alpha)
    write_wav("bgm_abyssal_floor.wav", samples[: n - xf], normalize=0.72)


# 2. sfx_sonar_ping.wav — Crisp piezoelectric sonar pulse + underwater canyon echo
def gen_sonar_ping() -> None:
    dur = 1.35
    n = int(dur * SAMPLE_RATE)
    samples = [0.0] * n
    echoes = [(0.0, 1.0, 1860.0), (0.28, 0.36, 1845.0), (0.58, 0.14, 1830.0)]
    for i in range(n):
        t = i / SAMPLE_RATE
        v = 0.0
        for delay, amp, freq in echoes:
            if t >= delay:
                lt = t - delay
                env = math.exp(-lt * 6.5) * (1.0 - math.exp(-lt * 180.0))
                chirp = freq + 90.0 * math.exp(-lt * 45.0)
                v += amp * env * math.sin(2.0 * math.pi * chirp * lt)
        samples[i] = v
    write_wav("sfx_sonar_ping.wav", apply_fade(samples, 0.003, 0.15), normalize=0.85)


# 3. sfx_ore_graze.wav — Rising crystalline emerald harmonic chime
def gen_ore_graze() -> None:
    dur = 0.48
    n = int(dur * SAMPLE_RATE)
    notes = [(0.0, 880.0), (0.065, 1318.5), (0.13, 1760.0)]
    samples = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        v = 0.0
        for onset, f in notes:
            if t >= onset:
                lt = t - onset
                env = math.exp(-lt * 9.5) * (1.0 - math.exp(-lt * 220.0))
                v += env * (
                    0.65 * math.sin(2.0 * math.pi * f * lt)
                    + 0.35 * math.sin(2.0 * math.pi * (f * 2.0) * lt)
                )
        samples[i] = v
    write_wav("sfx_ore_graze.wav", apply_fade(samples, 0.002, 0.08), normalize=0.82)


# 4. sfx_ore_collect.wav — Clean single crystal pickup
def gen_ore_collect() -> None:
    dur = 0.32
    n = int(dur * SAMPLE_RATE)
    samples = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 12.0) * (1.0 - math.exp(-t * 250.0))
        samples[i] = env * (
            0.7 * math.sin(2.0 * math.pi * 1046.5 * t)
            + 0.3 * math.sin(2.0 * math.pi * 1567.98 * t)
        )
    write_wav("sfx_ore_collect.wav", apply_fade(samples, 0.002, 0.06), normalize=0.78)


# 5. sfx_hull_scrape.wav — Metallic titanium screech + low hull thud
def gen_hull_scrape() -> None:
    dur = 0.42
    n = int(dur * SAMPLE_RATE)
    rng = random.Random(11)
    raw = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 8.5)
        thud = math.sin(2.0 * math.pi * (95.0 * math.exp(-t * 8.0)) * t)
        scrape = math.sin(2.0 * math.pi * (420.0 + 180.0 * rng.uniform(-1, 1)) * t)
        raw[i] = env * (0.65 * thud + 0.35 * scrape)
    write_wav("sfx_hull_scrape.wav", apply_fade(lowpass(raw, 1600.0), 0.004, 0.08), normalize=0.88)


# 6. sfx_hull_impact.wav — Heavy head-on basalt impact + pressure groan
def gen_hull_impact() -> None:
    dur = 0.65
    n = int(dur * SAMPLE_RATE)
    rng = random.Random(22)
    raw = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        boom = math.exp(-t * 6.0) * math.sin(2.0 * math.pi * (72.0 * math.exp(-t * 5.0)) * t)
        crunch = math.exp(-t * 14.0) * rng.uniform(-1.0, 1.0)
        groan = math.exp(-t * 4.5) * math.sin(2.0 * math.pi * (145.0 - 35.0 * t) * t)
        raw[i] = 0.6 * boom + 0.35 * crunch + 0.25 * groan
    write_wav("sfx_hull_impact.wav", apply_fade(lowpass(raw, 1100.0), 0.002, 0.12), normalize=0.92)


# 7. sfx_sabotage_launch.wav — Upward electromagnetic capacitor discharge across fault line
def gen_sabotage_launch() -> None:
    dur = 0.45
    n = int(dur * SAMPLE_RATE)
    samples = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 6.5) * (1.0 - math.exp(-t * 140.0))
        sweep = 260.0 + 1450.0 * (t / dur) ** 1.6
        samples[i] = env * (
            0.65 * math.sin(2.0 * math.pi * sweep * t)
            + 0.35 * math.sin(2.0 * math.pi * (sweep * 1.5) * t)
        )
    write_wav("sfx_sabotage_launch.wav", apply_fade(samples, 0.003, 0.08), normalize=0.84)


# 8. sfx_emp_detonate.wav — Deep sub-aquatic shockwave + electric arc crackle
def gen_emp_detonate() -> None:
    dur = 0.95
    n = int(dur * SAMPLE_RATE)
    rng = random.Random(88)
    raw = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        sub_drop = math.exp(-t * 4.2) * math.sin(2.0 * math.pi * (120.0 * math.exp(-t * 4.5) + 28.0) * t)
        arc = math.exp(-t * 9.0) * rng.uniform(-1.0, 1.0) * (1.0 if (i % 7) < 3 else 0.2)
        raw[i] = 0.72 * sub_drop + 0.38 * arc
    write_wav("sfx_emp_detonate.wav", apply_fade(lowpass(raw, 2200.0), 0.002, 0.18), normalize=0.94)


# 9. sfx_thruster_boost.wav — Hydro-jet cavitation surge
def gen_thruster_boost() -> None:
    dur = 0.55
    n = int(dur * SAMPLE_RATE)
    rng = random.Random(44)
    raw = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.sin(math.pi * (t / dur)) ** 0.7
        hum = math.sin(2.0 * math.pi * (85.0 + 55.0 * (t / dur)) * t)
        bubbles = rng.uniform(-1.0, 1.0)
        raw[i] = env * (0.45 * hum + 0.55 * bubbles)
    write_wav("sfx_thruster_boost.wav", apply_fade(lowpass(raw, 950.0), 0.02, 0.1), normalize=0.76)


# 10. sfx_jelly_shock.wav — Bioluminescent bio-electric zap + dampened slow
def gen_jelly_shock() -> None:
    dur = 0.38
    n = int(dur * SAMPLE_RATE)
    samples = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 9.0)
        fm = math.sin(2.0 * math.pi * 62.0 * t)
        carrier = math.sin(2.0 * math.pi * (540.0 + 240.0 * fm) * t)
        samples[i] = env * carrier
    write_wav("sfx_jelly_shock.wav", apply_fade(samples, 0.002, 0.07), normalize=0.80)


# 11. sfx_hull_breach.wav — Critical structural implosion + warning klaxon pulse
def gen_hull_breach() -> None:
    dur = 1.45
    n = int(dur * SAMPLE_RATE)
    rng = random.Random(99)
    raw = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        implosion = math.exp(-t * 3.2) * (
            0.65 * math.sin(2.0 * math.pi * (65.0 * math.exp(-t * 2.5) + 24.0) * t)
            + 0.45 * rng.uniform(-1.0, 1.0)
        )
        klaxon_gate = 1.0 if ((t % 0.36) < 0.18 and t < 1.1) else 0.0
        klaxon = 0.25 * klaxon_gate * math.sin(2.0 * math.pi * 520.0 * t)
        raw[i] = implosion + klaxon
    write_wav("sfx_hull_breach.wav", apply_fade(lowpass(raw, 1400.0), 0.004, 0.25), normalize=0.92)


if __name__ == "__main__":
    gen_bgm_abyssal_floor()
    gen_sonar_ping()
    gen_ore_graze()
    gen_ore_collect()
    gen_hull_scrape()
    gen_hull_impact()
    gen_sabotage_launch()
    gen_emp_detonate()
    gen_thruster_boost()
    gen_jelly_shock()
    gen_hull_breach()
    print("All 11 HADAL audio assets generated cleanly in assets/audio/.")
