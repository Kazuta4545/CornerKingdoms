"""Corner Kingdoms sound generator.

Synthesises every sound effect from scratch (standard library only: math,
random, struct, wave). Nothing is downloaded or copied; all sounds are original.

Run from the project folder:
    python tools/make_sfx.py
Writes:
    assets/sfx/<name>.wav      16-bit mono, 44100 Hz (Godot imports these)
    build/sfx_preview.wav      every sound in order with 0.5 s gaps, for listening
                               (build/ has a .gdignore, and git ignores this file)
Safe to re-run: each sound has its own fixed random seed, so the same script
always writes byte-identical files.

To tweak a sound: edit its function below (the numbers are in seconds, Hz and
gain), run the script again, then run Godot once (or the import command) so it
picks up the new file.

Style: soft and natural, not 8-bit. Every sound gets a short fade-in and a
fade-out (no clicks) and is scaled so its loudest sample hits its target peak
(combat about -3 dBFS, UI much quieter).
"""
from __future__ import annotations

import math
import random
import struct
import sys
import wave
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "sfx"
PREVIEW = ROOT / "build" / "sfx_preview.wav"
RATE = 44100
TAU = 2.0 * math.pi


# --------------------------------------------------------------------------
# Building blocks
# --------------------------------------------------------------------------
def rng_for(name: str) -> random.Random:
    """Same name -> same random numbers on every run and every PC."""
    return random.Random(zlib.crc32(name.encode("utf-8")))


def n_of(seconds: float) -> int:
    return int(round(seconds * RATE))


def buf(seconds: float) -> list[float]:
    return [0.0] * n_of(seconds)


def mix(dst: list[float], src: list[float], at: float = 0.0, gain: float = 1.0) -> list[float]:
    """Add `src` into `dst` starting `at` seconds in (clipped to dst's length)."""
    o = n_of(at)
    for i, v in enumerate(src):
        j = o + i
        if j >= len(dst):
            break
        dst[j] += v * gain
    return dst


def noise(r: random.Random, seconds: float) -> list[float]:
    return [r.uniform(-1.0, 1.0) for _ in range(n_of(seconds))]


class Biquad:
    """RBJ cookbook filter: 'lp', 'hp' or 'bp' (band-pass, 0 dB peak)."""

    def __init__(self, kind: str, freq: float, q: float = 0.707):
        self.kind = kind
        self.x1 = self.x2 = self.y1 = self.y2 = 0.0
        self.set(freq, q)

    def set(self, freq: float, q: float = 0.707) -> None:
        freq = min(max(freq, 10.0), RATE * 0.45)
        w0 = TAU * freq / RATE
        cs, sn = math.cos(w0), math.sin(w0)
        alpha = sn / (2.0 * q)
        if self.kind == "lp":
            b0, b1, b2 = (1 - cs) / 2, 1 - cs, (1 - cs) / 2
        elif self.kind == "hp":
            b0, b1, b2 = (1 + cs) / 2, -(1 + cs), (1 + cs) / 2
        else:
            b0, b1, b2 = alpha, 0.0, -alpha
        a0 = 1 + alpha
        self.b0, self.b1, self.b2 = b0 / a0, b1 / a0, b2 / a0
        self.a1, self.a2 = -2 * cs / a0, (1 - alpha) / a0

    def tick(self, x: float) -> float:
        y = self.b0 * x + self.b1 * self.x1 + self.b2 * self.x2 - self.a1 * self.y1 - self.a2 * self.y2
        self.x2, self.x1 = self.x1, x
        self.y2, self.y1 = self.y1, y
        return y


def filt(x: list[float], kind: str, freq: float, q: float = 0.707, passes: int = 1) -> list[float]:
    for _ in range(passes):
        f = Biquad(kind, freq, q)
        x = [f.tick(v) for v in x]
    return x


def sweep_filt(x: list[float], kind: str, f0: float, f1: float, q: float = 1.0) -> list[float]:
    """Filter whose frequency glides from f0 to f1 (exponentially) over the buffer."""
    f = Biquad(kind, f0, q)
    out = []
    n = max(len(x) - 1, 1)
    for i, v in enumerate(x):
        if i % 32 == 0:
            f.set(f0 * (f1 / f0) ** (i / n), q)
        out.append(f.tick(v))
    return out


def env_exp(x: list[float], decay: float, attack: float = 0.002) -> list[float]:
    """Raised-cosine attack, then exponential decay (time constant `decay` s)."""
    na = max(n_of(attack), 1)
    out = []
    for i, v in enumerate(x):
        t = i / RATE
        a = 0.5 - 0.5 * math.cos(math.pi * i / na) if i < na else 1.0
        out.append(v * a * math.exp(-max(t - attack, 0.0) / decay))
    return out


def tone_sweep(seconds: float, f_start: float, f_end: float, glide: float, decay: float,
               attack: float = 0.002) -> list[float]:
    """Sine whose pitch falls from f_start towards f_end (time constant `glide`)."""
    out = []
    ph = 0.0
    for i in range(n_of(seconds)):
        t = i / RATE
        f = f_end + (f_start - f_end) * math.exp(-t / glide)
        ph += TAU * f / RATE
        out.append(math.sin(ph))
    return env_exp(out, decay, attack)


def modal(seconds: float, f0: float, ratios, amps, decays, r: random.Random,
          attack: float = 0.001) -> list[float]:
    """Struck object: a few decaying sine 'modes' (wood, metal, coins)."""
    out = buf(seconds)
    na = max(n_of(attack), 1)
    for ratio, amp, dec in zip(ratios, amps, decays):
        f = f0 * ratio
        if f >= RATE * 0.45:
            continue
        ph = r.uniform(0, TAU)
        w = TAU * f / RATE
        k = math.exp(-1.0 / (dec * RATE))
        a = amp
        for i in range(len(out)):
            s = math.sin(ph + w * i) * a
            if i < na:
                s *= 0.5 - 0.5 * math.cos(math.pi * i / na)
            out[i] += s
            a *= k
            if a < 1e-5:
                break
    return out


def pluck(seconds: float, freq: float, damp: float, r: random.Random) -> list[float]:
    """Karplus-Strong plucked string (the bow string)."""
    n = max(int(round(RATE / freq)), 2)
    ring = filt([r.uniform(-1, 1) for _ in range(n)], "lp", 2500)
    out = []
    i = 0
    for _ in range(n_of(seconds)):
        a = ring[i % n]
        b = ring[(i + 1) % n]
        v = 0.5 * (a + b) * damp
        ring[i % n] = v
        out.append(a)
        i += 1
    return out


def horn_note(seconds: float, freq: float, attack: float, r: random.Random,
              vib_start: float = 0.12, harmonics: int = 10, rolloff: float = 1.3) -> list[float]:
    """Warm brass-like note: harmonics falling off as 1/n^rolloff, gentle vibrato."""
    out = []
    phases = [r.uniform(0, TAU) for _ in range(harmonics)]
    ph = 0.0
    na = n_of(attack)
    nrel = n_of(0.08)
    total = n_of(seconds)
    for i in range(total):
        t = i / RATE
        vib = 1.0 + 0.004 * math.sin(TAU * 5.5 * t) * min(max((t - vib_start) / 0.1, 0.0), 1.0)
        ph += TAU * freq * vib / RATE
        s = 0.0
        for h in range(1, harmonics + 1):
            if freq * h > RATE * 0.45:
                break
            s += math.sin(ph * h + phases[h - 1]) / h ** rolloff
        if i < na:
            e = 0.5 - 0.5 * math.cos(math.pi * i / na)
        else:
            e = 0.8 + 0.2 * math.exp(-(t - attack) / 0.08)
        if i > total - nrel:
            e *= (total - i) / nrel
        out.append(s * e)
    return out


def fade(x: list[float], fade_in: float = 0.002, fade_out: float = 0.02) -> list[float]:
    """Raised-cosine fades at both ends so nothing clicks."""
    ni, no = max(n_of(fade_in), 1), max(n_of(fade_out), 1)
    n = len(x)
    for i in range(min(ni, n)):
        x[i] *= 0.5 - 0.5 * math.cos(math.pi * i / ni)
    for i in range(min(no, n)):
        x[n - 1 - i] *= 0.5 - 0.5 * math.cos(math.pi * i / no)
    return x


def smooth_noise(r: random.Random, seconds: float, rate_hz: float) -> list[float]:
    """Slowly wandering value 0..1 (for scrapes and rumbles)."""
    pts = [r.random() for _ in range(int(seconds * rate_hz) + 3)]
    out = []
    for i in range(n_of(seconds)):
        p = i / RATE * rate_hz
        k = int(p)
        f = p - k
        f = f * f * (3 - 2 * f)
        out.append(pts[k] * (1 - f) + pts[k + 1] * f)
    return out


# --------------------------------------------------------------------------
# Combat
# --------------------------------------------------------------------------
def melee_hit():
    """Dull thud (falling sine + low noise) with a short wooden knock and a faint metal tick."""
    r = rng_for("melee_hit")
    out = buf(0.30)
    mix(out, tone_sweep(0.30, 115, 55, 0.025, 0.07))
    mix(out, env_exp(filt(noise(r, 0.30), "lp", 700), 0.03), gain=0.8)
    mix(out, modal(0.25, 380, [1, 2.31, 3.87], [1, 0.5, 0.25], [0.07, 0.04, 0.025], r), gain=0.35)
    mix(out, modal(0.12, 1850, [1, 2.76, 5.40], [1, 0.4, 0.2], [0.05, 0.03, 0.02], r), 0.004, 0.08)
    return fade(filt(out, "lp", 5000), 0.002, 0.03), -3.0


def arrow_fire():
    """Bow-string twang (plucked string) plus an air swish (noise band gliding up)."""
    r = rng_for("arrow_fire")
    out = buf(0.40)
    mix(out, env_exp(filt(pluck(0.35, 165, 0.994, r), "lp", 3000), 0.12), gain=0.7)
    swish = sweep_filt(noise(r, 0.25), "bp", 1100, 3300, 1.2)
    mix(out, env_exp(swish, 0.07, attack=0.03), 0.012, 0.9)
    return fade(filt(out, "lp", 7000), 0.002, 0.04), -3.0


def arrow_hit():
    """Short thunk: falling sine, small wooden knock, tiny noise burst."""
    r = rng_for("arrow_hit")
    out = buf(0.20)
    mix(out, tone_sweep(0.20, 230, 120, 0.015, 0.04))
    mix(out, modal(0.15, 700, [1, 2.4, 4.1], [1, 0.5, 0.25], [0.04, 0.025, 0.015], r), gain=0.4)
    mix(out, env_exp(filt(noise(r, 0.06), "bp", 1000, 1.0), 0.012), gain=0.7)
    return fade(filt(out, "lp", 6000), 0.002, 0.03), -3.0


def soldier_death():
    """Soft fall: two body thumps (down, then settle) with a little armour rattle."""
    r = rng_for("soldier_death")
    out = buf(0.60)
    for at, g, f0, f1 in ((0.0, 1.0, 90, 50), (0.13, 0.55, 75, 45)):
        mix(out, tone_sweep(0.35, f0, f1, 0.04, 0.09, attack=0.004), at, 0.9 * g)
        mix(out, env_exp(filt(noise(r, 0.3), "lp", 420), 0.06, attack=0.004), at, 0.9 * g)
    for at in (0.02, 0.07, 0.15, 0.21):
        f0 = r.uniform(2000, 2600)
        mix(out, modal(0.08, f0, [1, 2.76, 5.4], [1, 0.4, 0.2], [0.03, 0.02, 0.012], r), at,
            r.uniform(0.08, 0.14))
    return fade(filt(out, "lp", 6000), 0.003, 0.05), -3.0


def enemy_death():
    """Softer, squashier fall: a low 'whoomp' sliding down, muffled noise, dirt trickle."""
    r = rng_for("enemy_death")
    out = buf(0.55)
    mix(out, tone_sweep(0.5, 185, 55, 0.08, 0.12, attack=0.01), gain=0.9)
    mix(out, env_exp(filt(noise(r, 0.5), "lp", 300, passes=2), 0.15, attack=0.012), gain=1.6)
    grains = filt(noise(r, 0.5), "hp", 2200)
    for k in range(12):
        at = 0.05 + 0.35 * (k / 12) ** 1.4 + r.uniform(0, 0.02)
        s = r.randrange(0, len(grains) - n_of(0.03))
        mix(out, env_exp(grains[s:s + n_of(0.03)], 0.008, 0.001), at, r.uniform(0.05, 0.11) * (1 - k / 14))
    return fade(filt(out, "lp", 5500), 0.004, 0.05), -3.0


def wave_start():
    """Low rumble from the cave with a stony scrape and a few pebbles."""
    r = rng_for("wave_start")
    dur = 1.30
    out = buf(dur)
    shape = []
    for i in range(n_of(dur)):
        t = i / RATE
        rise = min(t / 0.3, 1.0)
        rise = 0.5 - 0.5 * math.cos(math.pi * rise)
        fall = 1.0 if t < 0.65 else max(0.0, 1 - (t - 0.65) / 0.65) ** 1.5
        shape.append(rise * fall)
    rumble = filt(noise(r, dur), "lp", 120, passes=2)
    mix(out, [v * e for v, e in zip(rumble, shape)], gain=3.0)
    mix(out, [math.sin(TAU * 48 * i / RATE + 0.3 * math.sin(TAU * 1.7 * i / RATE)) * e
              for i, e in enumerate(shape)], gain=0.35)
    wob = smooth_noise(r, dur, 14)
    scrape = filt(noise(r, dur), "bp", 620, 2.0)
    mix(out, [v * w * e for v, w, e in zip(scrape, wob, shape)], gain=0.9)
    for _ in range(5):
        mix(out, modal(0.06, r.uniform(900, 1400), [1, 2.3], [1, 0.4], [0.02, 0.01], r),
            r.uniform(0.2, 0.9), 0.07)
    return fade(out, 0.01, 0.1), -3.0


# --------------------------------------------------------------------------
# Caves + rewards
# --------------------------------------------------------------------------
def cave_cleared():
    """Short warm fanfare: C-E-G rolled up, then a high C on top (1.7 s)."""
    r = rng_for("cave_cleared")
    dur = 1.70
    out = buf(dur)
    notes = ((261.63, 0.00, 0.8), (329.63, 0.07, 0.7), (392.00, 0.14, 0.7), (523.25, 0.30, 0.75))
    for freq, at, g in notes:
        length = dur - at
        tone = []
        detune = (1.0, 1.0009, 0.9991)
        phases = [[r.uniform(0, TAU) for _ in range(5)] for _ in detune]
        amps = (1.0, 0.45, 0.22, 0.10, 0.05)
        na = n_of(0.025)
        nrel = n_of(0.25)
        total = n_of(length)
        for i in range(total):
            t = i / RATE
            vib = 1.0 + 0.003 * math.sin(TAU * 5.0 * t) * min(max((t - 0.2) / 0.2, 0.0), 1.0)
            s = 0.0
            for d, ph in zip(detune, phases):
                base = TAU * freq * d * vib * t
                for h, a in enumerate(amps, start=1):
                    s += a * math.sin(base * h + ph[h - 1])
            e = (0.5 - 0.5 * math.cos(math.pi * i / na)) if i < na else math.exp(-(t - 0.025) / 0.6)
            if i > total - nrel:
                e *= (total - i) / nrel
            tone.append(s * e)
        mix(out, tone, at, g)
    return fade(filt(out, "lp", 3500), 0.005, 0.2), -3.0


def coins():
    """A few soft coin clinks (inharmonic metal modes, short decay)."""
    r = rng_for("coins")
    out = buf(0.60)
    for at, g in ((0.0, 1.0), (0.085, 0.7), (0.16, 0.85), (0.26, 0.5)):
        f0 = r.uniform(2300, 3000)
        mix(out, modal(0.3, f0, [1, 1.47, 2.09, 2.56], [1, 0.6, 0.4, 0.25], [0.12, 0.08, 0.05, 0.04], r),
            at, g)
    return fade(filt(out, "lp", 7000), 0.002, 0.06), -6.0


# --------------------------------------------------------------------------
# Town
# --------------------------------------------------------------------------
def build():
    """Wood knock, a second smaller knock as it settles, then a breath of dust."""
    r = rng_for("build")
    out = buf(0.50)
    for at, g, f0 in ((0.0, 1.0, 260), (0.10, 0.55, 205)):
        mix(out, modal(0.3, f0, [1, 2.32, 3.9, 5.3], [1, 0.55, 0.3, 0.15], [0.09, 0.05, 0.03, 0.02], r), at, g)
        mix(out, tone_sweep(0.2, 125, 70, 0.02, 0.05), at, 0.5 * g)
        mix(out, env_exp(filt(noise(r, 0.05), "lp", 1500), 0.01), at, 0.4 * g)
    mix(out, env_exp(filt(noise(r, 0.35), "lp", 800), 0.15, attack=0.03), 0.12, 0.15)
    return fade(filt(out, "lp", 6000), 0.002, 0.05), -4.0


def demolish():
    """Crumble: a low thud, then many little falling bits that thin out."""
    r = rng_for("demolish")
    dur = 0.75
    out = buf(dur)
    mix(out, tone_sweep(0.4, 95, 45, 0.04, 0.12, attack=0.003), gain=0.8)
    mix(out, env_exp(filt(noise(r, 0.3), "lp", 500), 0.08, attack=0.003), gain=1.0)
    banks = [filt(noise(r, 0.12), "bp", f, 1.5) for f in (350, 600, 900, 1300, 1700)]
    for _ in range(40):
        t = 0.62 * r.random() ** 1.6
        b = r.choice(banks)
        ln = n_of(r.uniform(0.015, 0.04))
        s = r.randrange(0, len(b) - ln)
        mix(out, env_exp(b[s:s + ln], ln / RATE / 3, 0.001), 0.02 + t, r.uniform(0.6, 1.4) * (1 - t / dur))
    return fade(filt(out, "lp", 4000), 0.003, 0.06), -4.0


def trained():
    """Short horn call: a low note leading up a fourth (G3 -> C4)."""
    r = rng_for("trained")
    out = buf(0.95)
    mix(out, horn_note(0.24, 196.0, 0.04, r), 0.0, 0.8)
    mix(out, horn_note(0.70, 261.63, 0.045, r), 0.21, 1.0)
    breath = env_exp(filt(noise(r, 0.12), "bp", 1200, 1.0), 0.03, attack=0.02)
    mix(out, breath, 0.0, 0.05)
    mix(out, breath, 0.21, 0.05)
    return fade(filt(out, "lp", 1900, passes=2), 0.005, 0.08), -7.0


def blocked():
    """Soft low 'thup': not allowed."""
    r = rng_for("blocked")
    out = buf(0.22)
    mix(out, tone_sweep(0.22, 145, 95, 0.03, 0.06, attack=0.004))
    mix(out, env_exp(filt(noise(r, 0.08), "lp", 300), 0.02, attack=0.003), gain=0.4)
    return fade(out, 0.003, 0.04), -9.0


# --------------------------------------------------------------------------
# UI
# --------------------------------------------------------------------------
def click():
    """Small wooden tick."""
    r = rng_for("click")
    out = buf(0.07)
    mix(out, modal(0.07, 1300, [1, 2.6], [1, 0.4], [0.012, 0.007], r))
    mix(out, env_exp(filt(noise(r, 0.02), "hp", 2000), 0.003), gain=0.2)
    return fade(out, 0.001, 0.015), -12.0


def hover():
    """Barely-there tick."""
    r = rng_for("hover")
    out = modal(0.05, 2100, [1, 2.4], [1, 0.3], [0.008, 0.005], r)
    return fade(out, 0.001, 0.015), -24.0


def _menu(r: random.Random, first: float, second: float, f0: float, f1: float) -> list[float]:
    out = buf(0.26)
    mix(out, modal(0.15, first, [1, 2.5], [1, 0.35], [0.025, 0.012], r))
    mix(out, modal(0.15, second, [1, 2.5], [1, 0.35], [0.025, 0.012], r), 0.07, 0.9)
    mix(out, env_exp(sweep_filt(noise(r, 0.18), "bp", f0, f1, 1.2), 0.05, attack=0.03), 0.0, 0.25)
    return fade(out, 0.002, 0.04)


def menu_open():
    """Two soft wooden ticks going up with a little page swish."""
    return _menu(rng_for("menu_open"), 650, 900, 800, 2000), -10.0


def menu_close():
    """The same going down."""
    return _menu(rng_for("menu_close"), 900, 650, 2000, 800), -10.0


def slider_tick():
    """Tiny tick for each slider step."""
    r = rng_for("slider_tick")
    out = modal(0.045, 1700, [1, 2.7], [1, 0.3], [0.01, 0.006], r)
    return fade(out, 0.001, 0.012), -14.0


SOUNDS = [
    melee_hit, arrow_fire, arrow_hit, soldier_death, enemy_death, wave_start,
    cave_cleared, coins,
    build, demolish, trained, blocked,
    click, hover, menu_open, menu_close, slider_tick,
]


# --------------------------------------------------------------------------
# Dungeon sounds (dungeon chat). Kept in their own list: DUNGEON_SOUNDS.
# --------------------------------------------------------------------------
def bone_rattle():
    """Dry bones falling apart: a quick scatter of small hollow knocks, then a skull bounce."""
    r = rng_for("bone_rattle")
    out = buf(0.70)
    t = 0.0
    for i in range(14):
        f0 = r.uniform(900, 1600)
        mix(out, modal(0.06, f0, [1, 2.3, 3.9], [1, 0.5, 0.25], [0.018, 0.012, 0.008], r), t,
            r.uniform(0.25, 0.5) * (1.0 - i / 18))
        t += r.uniform(0.012, 0.045)
    for at, g in ((0.36, 0.6), (0.50, 0.35), (0.58, 0.2)):     # skull: lower, rounder
        mix(out, modal(0.10, 520, [1, 2.1, 3.3], [1, 0.4, 0.2], [0.04, 0.025, 0.015], r), at, g)
    mix(out, env_exp(filt(noise(r, 0.2), "bp", 2500, 1.2), 0.05), 0.0, 0.15)
    return fade(filt(out, "lp", 7000), 0.002, 0.05), -3.0


def bolt_cast():
    """Magic bolt leaving the staff: a rising airy whistle with a soft shimmer."""
    r = rng_for("bolt_cast")
    out = buf(0.45)
    ph = 0.0
    tone = []
    for i in range(n_of(0.40)):
        t = i / RATE
        f = 380 + 900 * (t / 0.40) ** 0.7
        ph += TAU * f / RATE
        tone.append(math.sin(ph) + 0.3 * math.sin(2.01 * ph))
    mix(out, env_exp(tone, 0.14, attack=0.03), 0.0, 0.45)
    swish = sweep_filt(noise(r, 0.40), "bp", 900, 4200, 3.0)
    mix(out, env_exp(swish, 0.12, attack=0.02), 0.0, 0.7)
    return fade(out, 0.004, 0.06), -4.0


def bolt_hit():
    """Bolt bursting on a soldier: a soft fizzing pop."""
    r = rng_for("bolt_hit")
    out = buf(0.30)
    mix(out, tone_sweep(0.25, 700, 220, 0.03, 0.06, attack=0.002), 0.0, 0.6)
    mix(out, env_exp(filt(noise(r, 0.28), "hp", 2500), 0.05, attack=0.001), 0.0, 0.5)
    return fade(out, 0.001, 0.04), -4.0


def cleave_windup():
    """The boss lifting its great sword: a slow metal scrape that rises (warning)."""
    r = rng_for("cleave_windup")
    out = buf(0.80)
    scrape = sweep_filt(noise(r, 0.80), "bp", 500, 1800, 6.0)
    env = [min(1.0, i / n_of(0.6)) for i in range(len(scrape))]
    mix(out, [s * e for s, e in zip(scrape, env)], 0.0, 0.8)
    ring = modal(0.8, 310, [1, 2.71, 4.1], [1, 0.4, 0.2], [0.5, 0.3, 0.2], r, attack=0.3)
    mix(out, ring, 0.0, 0.25)
    return fade(out, 0.02, 0.05), -5.0


def cleave():
    """The great sword coming down: a heavy whoosh and a deep thud."""
    r = rng_for("cleave")
    out = buf(0.75)
    whoosh = sweep_filt(noise(r, 0.35), "bp", 2400, 300, 1.5)
    mix(out, env_exp(whoosh, 0.15, attack=0.08), 0.0, 0.8)
    mix(out, tone_sweep(0.45, 120, 42, 0.05, 0.15, attack=0.003), 0.22, 1.0)
    mix(out, env_exp(filt(noise(r, 0.4), "lp", 380), 0.10, attack=0.003), 0.22, 0.8)
    mix(out, modal(0.3, 1350, [1, 2.4, 3.8], [1, 0.4, 0.2], [0.08, 0.05, 0.03], r), 0.22, 0.12)
    return fade(filt(out, "lp", 6000), 0.003, 0.08), -2.0


def door_hit():
    """A blow on a heavy wooden door: deep knock with an iron band buzz."""
    r = rng_for("door_hit")
    out = buf(0.35)
    mix(out, modal(0.3, 140, [1, 2.2, 3.6, 5.1], [1, 0.6, 0.3, 0.15], [0.09, 0.06, 0.04, 0.03], r), 0.0, 1.0)
    mix(out, env_exp(filt(noise(r, 0.2), "lp", 900), 0.03), 0.0, 0.5)
    mix(out, modal(0.2, 820, [1, 2.9], [1, 0.4], [0.05, 0.03], r), 0.0, 0.08)
    return fade(out, 0.001, 0.05), -3.0


def door_break():
    """The door giving way: a loud crack, then planks and splinters falling."""
    r = rng_for("door_break")
    out = buf(1.20)
    mix(out, env_exp(filt(noise(r, 0.1), "bp", 1600, 0.8), 0.02, attack=0.001), 0.0, 1.0)
    mix(out, modal(0.4, 120, [1, 2.3, 3.7], [1, 0.5, 0.3], [0.12, 0.08, 0.05], r), 0.0, 0.9)
    t = 0.12
    for i in range(16):
        f0 = r.uniform(180, 520)
        mix(out, modal(0.15, f0, [1, 2.2, 3.4], [1, 0.4, 0.2], [0.05, 0.035, 0.02], r), t,
            r.uniform(0.2, 0.5) * (1.0 - i / 20))
        t += r.uniform(0.02, 0.07)
    mix(out, env_exp(filt(noise(r, 0.9), "lp", 1200), 0.3, attack=0.05), 0.1, 0.25)
    return fade(out, 0.001, 0.1), -2.0


def stairs():
    """Footsteps on stone steps: three soft scuffs."""
    r = rng_for("stairs")
    out = buf(0.55)
    for at in (0.0, 0.17, 0.34):
        mix(out, tone_sweep(0.12, 160, 90, 0.02, 0.03, attack=0.002), at, 0.6)
        mix(out, env_exp(filt(noise(r, 0.12), "bp", 1400, 1.0), 0.025, attack=0.002), at, 0.35)
    return fade(out, 0.002, 0.05), -6.0


DUNGEON_SOUNDS = [
    bone_rattle, bolt_cast, bolt_hit, cleave_windup, cleave, door_hit, door_break, stairs,
]


# --------------------------------------------------------------------------
# Output
# --------------------------------------------------------------------------
# --------------------------------------------------------------------------
# Raid + biome sounds (raids + biomes chat). Kept in their own list too:
# RAID_SOUNDS, so the 25 older WAVs stay byte-identical.
# --------------------------------------------------------------------------
def building_hit():
    """An axe/club biting into timber and plaster: dull knock + short crunch."""
    r = rng_for("building_hit")
    out = buf(0.40)
    mix(out, modal(0.3, 150, [1, 2.1, 3.3, 4.6], [1, 0.5, 0.3, 0.15], [0.07, 0.05, 0.03, 0.02], r), 0.0, 1.0)
    mix(out, tone_sweep(0.2, 90, 55, 0.03, 0.06), 0.0, 0.6)
    mix(out, env_exp(filt(noise(r, 0.12), "bp", 900, 0.9), 0.03, attack=0.001), 0.005, 0.7)
    return fade(filt(out, "lp", 4500), 0.001, 0.05), -4.0


def building_collapse():
    """A building giving way: a deep crack, a long rumble and timbers falling."""
    r = rng_for("building_collapse")
    dur = 1.4
    out = buf(dur)
    mix(out, env_exp(filt(noise(r, 0.12), "bp", 1300, 0.8), 0.03, attack=0.001), 0.0, 0.9)
    mix(out, tone_sweep(1.0, 80, 38, 0.2, 0.45, attack=0.01), 0.02, 0.9)
    mix(out, env_exp(filt(noise(r, 1.2), "lp", 300, passes=2), 0.35, attack=0.02), 0.02, 2.2)
    t = 0.15
    for i in range(18):
        f0 = r.uniform(140, 420)
        mix(out, modal(0.18, f0, [1, 2.3, 3.6], [1, 0.4, 0.2], [0.06, 0.04, 0.02], r), t,
            r.uniform(0.25, 0.55) * (1.0 - i / 22))
        t += r.uniform(0.03, 0.08)
    return fade(filt(out, "lp", 3500), 0.002, 0.15), -2.0


def raid_horn():
    """A low, rough war horn from the caves: two long falling notes."""
    r = rng_for("raid_horn")
    out = buf(1.6)
    mix(out, horn_note(0.7, 110, 0.06, r, rolloff=1.1), 0.0, 0.8)
    mix(out, horn_note(0.85, 98, 0.05, r, rolloff=1.1), 0.72, 0.8)
    rasp = filt(noise(r, 1.6), "bp", 330, 1.5)
    shape = [min(1.0, i / n_of(0.1)) * (1 - i / n_of(1.6)) for i in range(n_of(1.6))]
    mix(out, [v * e for v, e in zip(rasp, shape)], 0.0, 0.25)
    return fade(filt(out, "lp", 2500), 0.01, 0.15), -3.0


def object_break():
    """A crate, barrel or rock breaking: crack, splinters/pebbles scattering."""
    r = rng_for("object_break")
    out = buf(0.8)
    mix(out, env_exp(filt(noise(r, 0.08), "bp", 1900, 0.8), 0.02, attack=0.001), 0.0, 1.0)
    mix(out, modal(0.3, 210, [1, 2.4, 3.8], [1, 0.45, 0.25], [0.08, 0.05, 0.03], r), 0.0, 0.8)
    t = 0.06
    for i in range(12):
        f0 = r.uniform(400, 1100)
        mix(out, modal(0.1, f0, [1, 2.2], [1, 0.4], [0.03, 0.02], r), t, r.uniform(0.2, 0.45) * (1 - i / 14))
        t += r.uniform(0.02, 0.06)
    return fade(filt(out, "lp", 6000), 0.001, 0.08), -3.0


def research_done():
    """A bright little chime: three rising bell notes."""
    r = rng_for("research_done")
    out = buf(1.2)
    for at, f0, g in ((0.0, 784, 0.8), (0.12, 988, 0.7), (0.24, 1175, 0.85)):
        mix(out, modal(0.9, f0, [1, 2.76, 5.4], [1, 0.35, 0.15], [0.45, 0.2, 0.1], r), at, g)
    return fade(filt(out, "lp", 7000), 0.002, 0.15), -6.0


RAID_SOUNDS = [building_hit, building_collapse, raid_horn, object_break, research_done]


# --------------------------------------------------------------------------
# The great wolf (ALIVE stage 7). Its own list: WOLF_SOUNDS.
# --------------------------------------------------------------------------
def howl():
    """A soft wolf howl: a breathy tone that rises, holds with a slow waver, then falls away."""
    r = rng_for("howl")
    secs = 1.7
    total = n_of(secs)
    out = []
    ph = 0.0
    phases = [r.uniform(0, TAU) for _ in range(5)]
    for i in range(total):
        t = i / RATE
        # pitch: 330 Hz rising to 560 over 0.35 s, a slow waver, then a fall to 380 at the end
        rise = 1.0 - math.exp(-t / 0.12)
        f = 330 + 230 * rise
        if t > 1.1:
            f -= 180 * ((t - 1.1) / (secs - 1.1)) ** 1.6
        f *= 1.0 + 0.012 * math.sin(TAU * 4.2 * t) * min(max((t - 0.4) / 0.2, 0.0), 1.0)
        ph += TAU * f / RATE
        s = 0.0
        for h, amp in zip(range(1, 6), (1.0, 0.35, 0.16, 0.07, 0.03)):
            s += math.sin(ph * h + phases[h - 1]) * amp
        a = min(t / 0.18, 1.0)
        a = 0.5 - 0.5 * math.cos(math.pi * a)
        if t > 1.2:
            a *= max(0.0, 1.0 - (t - 1.2) / (secs - 1.2)) ** 1.3
        out.append(s * a)
    breath = filt(noise(r, secs), "bp", 900, 0.9)
    shape = [min(1.0, i / n_of(0.15)) * max(0.0, 1.0 - i / total) for i in range(total)]
    mix(out, [v * e for v, e in zip(breath, shape)], 0.0, 0.08)
    return fade(filt(out, "lp", 3200), 0.01, 0.12), -5.0


WOLF_SOUNDS = [howl]


# --------------------------------------------------------------------------
# Building sites built in chunks (2026-12-14). Its own list: SITE_SOUNDS.
# --------------------------------------------------------------------------
def tok():
    """One block set into place: a small, dry wooden tap, softer and higher than
    build's knock (it repeats a lot, so it stays short and quiet)."""
    r = rng_for("tok")
    out = buf(0.16)
    mix(out, modal(0.12, 430, [1, 2.41, 3.7], [1, 0.4, 0.15], [0.035, 0.02, 0.012], r), 0.0, 1.0)
    mix(out, env_exp(filt(noise(r, 0.02), "bp", 2200, 1.2), 0.004), 0.0, 0.25)
    return fade(filt(out, "lp", 5000), 0.001, 0.03), -9.0


SITE_SOUNDS = [tok]


# --------------------------------------------------------------------------
# Dusk UI sounds (A-ui: transitions, the Esc menu's throw, exit, the save
# badge). Its own list: DUSK_SOUNDS, so the older WAVs stay byte-identical.
# All quiet: no louder than menu_open (-10 dBFS peak).
# --------------------------------------------------------------------------
def transition_whoosh():
    """Screen transition: a soft, low breath of air (0.3 s)."""
    r = rng_for("transition_whoosh")
    dur = 0.30
    out = buf(dur)
    air = sweep_filt(noise(r, dur), "bp", 620, 240, 1.4)
    mix(out, env_exp(air, 0.09, attack=0.06), 0.0, 1.0)
    mix(out, tone_sweep(dur, 190, 110, 0.12, 0.11, attack=0.05), 0.0, 0.45)
    return fade(filt(out, "lp", 1600), 0.01, 0.06), -14.0


def menu_throw():
    """The Esc menu throwing up: a short rising fwip."""
    r = rng_for("menu_throw")
    dur = 0.18
    out = buf(dur)
    mix(out, env_exp(sweep_filt(noise(r, dur), "bp", 650, 2600, 1.6), 0.05, attack=0.012), 0.0, 0.9)
    mix(out, tone_sweep(dur, 420, 760, 0.09, 0.06, attack=0.01), 0.0, 0.35)
    return fade(filt(out, "lp", 4200), 0.003, 0.03), -13.0


def exit_close():
    """Leaving the game: a soft falling tone."""
    r = rng_for("exit_close")
    dur = 0.34
    out = buf(dur)
    mix(out, tone_sweep(dur, 440, 165, 0.10, 0.13, attack=0.012), 0.0, 0.8)
    mix(out, env_exp(filt(noise(r, dur), "lp", 520, passes=2), 0.10, attack=0.02), 0.0, 0.35)
    return fade(filt(out, "lp", 2200), 0.004, 0.07), -13.0


def save_chime():
    """A save: two quiet notes, a fifth up, soft bell modes."""
    r = rng_for("save_chime")
    dur = 0.48
    out = buf(dur)
    mix(out, modal(0.22, 660, [1, 2.0, 3.0], [1, 0.22, 0.08], [0.11, 0.06, 0.04], r), 0.0, 0.8)
    mix(out, modal(0.30, 990, [1, 2.0, 3.0], [1, 0.22, 0.08], [0.14, 0.07, 0.04], r), 0.11, 0.75)
    return fade(filt(out, "lp", 3000), 0.004, 0.08), -13.0


DUSK_SOUNDS = [transition_whoosh, menu_throw, exit_close, save_chime]


# --------------------------------------------------------------------------
# Dusk C-torches: the quiet flame crackle near the camera at night. Its own
# list (TORCH_SOUNDS), quieter than menu_open: peak -19 dBFS against -10.
# --------------------------------------------------------------------------
def crackle():
    """A torch crackle: a few tiny dry pops over a soft low bed (0.4 s)."""
    r = rng_for("crackle")
    dur = 0.40
    out = buf(dur)
    # a soft low bed under the pops
    mix(out, env_exp(filt(noise(r, dur), "bp", 1500, 0.8), 0.15, attack=0.03), 0.0, 0.22)
    # dry 3-5 ms pops at seeded times (band-passed noise bursts)
    for _k in range(7):
        at = 0.015 + r.random() * 0.32
        ln = 0.004 + r.random() * 0.007
        burst = env_exp(filt(noise(r, ln), "bp", 2300 + r.random() * 2200, 1.5), 0.004, attack=0.0005)
        mix(out, burst, at, 0.45 + r.random() * 0.55)
    return fade(filt(out, "hp", 260), 0.004, 0.05), -19.0


TORCH_SOUNDS = [crackle]


# --------------------------------------------------------------------------
# Dusk C-weather-fx: the weather loops (rain, wind) and thunder. Their own
# list (WEATHER_SOUNDS), so the older WAVs stay byte-identical. Quiet: the
# loops are seamless (their ends meet, no fade) and peak at -18 / -19 dBFS,
# thunder at -9.
# --------------------------------------------------------------------------
def _loop_wrap(x: list[float], n: int, fade_s: float) -> list[float]:
    """Make `x` (n + m samples) loop over its first n samples: the extra tail
    (m = n_of(fade_s)) is crossfaded over the head, so the end meets the start."""
    m = len(x) - n
    out = x[:n]
    for i in range(m):
        w = i / max(m, 1)
        out[i] = x[i] * w + x[n + i] * (1.0 - w)
    return out


def rain():
    """A steady rain loop (3 s, seamless): soft low patter under a light high
    hiss, breathing a little."""
    r = rng_for("rain")
    dur, fade_s = 3.0, 0.4
    secs = dur + fade_s
    low = filt(noise(r, secs), "bp", 420, 0.6)
    mid = filt(noise(r, secs), "bp", 1500, 0.5)
    hiss = filt(noise(r, secs), "bp", 5200, 0.7)
    swell = smooth_noise(r, secs, 0.6)
    x = [l * 0.35 * (0.7 + 0.3 * s) + m * 0.55 + h * 0.40 * (0.75 + 0.25 * s)
         for l, m, h, s in zip(low, mid, hiss, swell)]
    return _loop_wrap(x, n_of(dur), fade_s), -18.0


def wind():
    """A slow wind loop (4 s, seamless): a low hollow whoosh that swells and
    falls with a breath of air on top."""
    r = rng_for("wind")
    dur, fade_s = 4.0, 0.6
    secs = dur + fade_s
    low = filt(noise(r, secs), "bp", 320, 0.8, passes=2)
    air = filt(noise(r, secs), "bp", 820, 1.4)
    swell = smooth_noise(r, secs, 0.35)
    x = [l * (0.3 + 0.7 * s) + a * 0.35 * (0.2 + 0.8 * s) * s
         for l, a, s in zip(low, air, swell)]
    return _loop_wrap(x, n_of(dur), fade_s), -19.0


def thunder():
    """Thunder rolling in: a small crack then a low rumble that rolls away (2 s)."""
    r = rng_for("thunder")
    dur = 2.0
    out = buf(dur)
    roll = smooth_noise(r, dur, 2.2)
    body = filt(noise(r, dur), "lp", 240, passes=2)
    sub = filt(noise(r, dur), "lp", 90, passes=2)
    n = len(out)
    for i in range(n):
        t = i / RATE
        env = math.exp(-t / 0.85) * (0.55 + 0.45 * roll[i])
        out[i] = body[i] * env + sub[i] * env * 0.9
    crack = env_exp(filt(noise(r, 0.5), "bp", 900, 0.8), 0.08, attack=0.004)
    mix(out, crack, 0.02, 0.35)
    return fade(filt(out, "lp", 1400), 0.004, 0.25), -9.0


WEATHER_SOUNDS = [rain, wind, thunder]
WEATHER_LOOPS = (rain, wind)


def to_pcm(samples: list[float], peak_db: float) -> bytes:
    peak = max(abs(s) for s in samples) or 1.0
    gain = 10 ** (peak_db / 20) / peak
    return b"".join(struct.pack("<h", int(round(max(-1.0, min(1.0, s * gain)) * 32767))) for s in samples)


def write_wav(path: Path, pcm: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm)


def main(argv) -> int:
    gap = b"\x00\x00" * n_of(0.5)
    preview = []
    total = 0.0
    all_fns = SOUNDS + DUNGEON_SOUNDS + RAID_SOUNDS + WOLF_SOUNDS + SITE_SOUNDS + DUSK_SOUNDS + TORCH_SOUNDS + WEATHER_SOUNDS
    for fn in all_fns:
        samples, peak_db = fn()
        if fn in WEATHER_LOOPS:
            samples = filt(samples, "hp", 25)   # a loop's ends already meet: no outer fade
        else:
            samples = fade(filt(samples, "hp", 25), 0.001, 0.005)   # remove any DC drift
        pcm = to_pcm(samples, peak_db)
        write_wav(OUT / f"{fn.__name__}.wav", pcm)
        secs = len(samples) / RATE
        total += secs + 0.5
        preview += [pcm, gap]
        print(f"  {fn.__name__ + '.wav':20s} {secs:5.2f} s  peak {peak_db:+.0f} dBFS")
    write_wav(PREVIEW, b"".join(preview))
    all_sounds = SOUNDS + DUNGEON_SOUNDS + RAID_SOUNDS + WOLF_SOUNDS + SITE_SOUNDS + DUSK_SOUNDS + TORCH_SOUNDS + WEATHER_SOUNDS
    print(f"wrote {len(all_sounds)} sounds to assets/sfx/ and build/sfx_preview.wav ({total:.1f} s)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
