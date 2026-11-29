"""Rebuild LoB's original, deterministic mechanical feedback (no sampled assets)."""
import hashlib
import json
import math
from pathlib import Path
import random
import struct
import wave

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "새-게임-프로젝트/assets/audio/feedback"
RATE = 44100
# duration, body frequency, noise mix, decay, output peak
SOUNDS = {
    "click": (.045, 760, .32, 85, .16),
    "load": (.13, 340, .58, 34, .32),
    "confirm": (.18, 190, .40, 25, .36),
    "fire": (.22, 110, .76, 24, .58),
    "fire_power": (.30, 75, .72, 18, .65),
    "hit": (.12, 430, .65, 38, .35),
    "armor": (.20, 940, .25, 26, .32),
    "overheat": (.36, 520, .07, 8, .33),
    "reload": (.27, 240, .62, 17, .32),
    "cool": (.34, 180, .93, 9, .25),
    "ready": (.18, 610, .15, 25, .24),
    "reward": (.38, 660, .07, 11, .30),
}


def build(name, spec):
    duration, frequency, noise_mix, decay, peak = spec
    rng = random.Random(name)
    samples = []
    low = 0.0
    for i in range(round(duration * RATE)):
        t = i / RATE
        # Low-pass the noise instead of using piercing full-band white noise.
        low += .24 * (rng.uniform(-1, 1) - low)
        local_t = t
        f = frequency
        if name == "overheat":
            local_t = t % .18
            f *= 1 if t < .18 else .79
        elif name == "reward":
            local_t = t % .126
            f *= (1, 1.25, 1.5)[min(2, int(t / .126))]
        body = math.sin(2 * math.pi * f * local_t) + .22 * math.sin(2 * math.pi * f * 2.71 * local_t)
        envelope = min(1, local_t / .002) * math.exp(-decay * local_t)
        envelope *= min(1, (duration - t) / .018)
        value = (body * (1-noise_mix) + low * noise_mix * 2.4) * envelope
        # A second mechanical contact gives the magazine latch a tactile double step.
        if name in ("load", "confirm", "reload") and t > .055:
            dt = t - .055
            value += .28 * math.sin(2*math.pi*frequency*1.7*dt) * math.exp(-65*dt) * min(1, dt/.002)
        samples.append(value)
    maximum = max(abs(x) for x in samples)
    pcm = [round(x / maximum * peak * 32767) for x in samples]
    path = OUT / (name + ".wav")
    with wave.open(str(path), "wb") as file:
        file.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        file.writeframes(struct.pack("<" + "h" * len(pcm), *pcm))
    assert max(abs(x) for x in pcm) < 32767
    return {"file": path.name, "duration": duration, "peak": peak, "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}

# ---------------------------------------------------------------------------------------------
# Designed cues (presentation feel F, 2026-11-17): layered from small deterministic parts —
# pitch-swept tones, inharmonic metal rings, low-passed noise bursts and short clicks — placed at
# offsets. The twelve cues above are unchanged.

def _tone(t, f0, f1, length, decay):
    """Sine whose pitch slides linearly from f0 to f1 over `length`, then holds f1."""
    if t < 0:
        return 0.0
    if t <= length:
        phase = f0 * t + (f1 - f0) * t * t / (2 * length)
    else:
        phase = f0 * length + (f1 - f0) * length / 2 + f1 * (t - length)
    return math.sin(2 * math.pi * phase) * math.exp(-decay * t) * min(1, t / .0015)


def _ring(t, f, decay, ratios=(1.0, 2.76, 5.40, 8.93), amps=(1.0, .55, .32, .18)):
    """Struck metal: inharmonic partials that die faster the higher they are."""
    if t < 0:
        return 0.0
    v = 0.0
    for r, a in zip(ratios, amps):
        v += a * math.sin(2 * math.pi * f * r * t) * math.exp(-decay * (1 + r * .35) * t)
    return v * min(1, t / .001)


def _click(t, f, decay=260.0):
    return 0.0 if t < 0 else math.sin(2 * math.pi * f * t) * math.exp(-decay * t)


def _after(t, start):
    return 1.0 if t >= start else 0.0


class _Noise:
    def __init__(self, seed, cutoff):
        self.rng = random.Random(seed)
        self.low = 0.0
        self.cutoff = cutoff

    def next(self):
        self.low += self.cutoff * (self.rng.uniform(-1, 1) - self.low)
        return self.low * 2.4


def _designed(name, t, n, h):
    if name == "fire_single":        # 리벳: one crisp crack and a rivet clack
        return .9 * _click(t, 2300, 320) + .8 * _tone(t, 190, 85, .08, 30) + .9 * n * math.exp(-42 * t) + .35 * _ring(t - .035, 880, 55)
    if name == "fire_burst":         # 래칫: two pawl clicks, then the shot
        return .55 * _click(t, 1750, 220) + .55 * _click(t - .028, 1900, 220) + .8 * _tone(t - .03, 150, 80, .07, 32) + .85 * n * math.exp(-34 * max(0.0, t - .03)) * _after(t, .03)
    if name == "fire_scatter":       # 스플린터: a spread of small cracks over a wide hiss
        return .45 * _click(t, 2100) + .4 * _click(t - .012, 2600) + .4 * _click(t - .026, 1700) + .8 * h * math.exp(-24 * t) + .5 * _tone(t, 160, 95, .06, 30)
    if name == "fire_heavy":         # 리액터: deep boom and a venting hiss tail
        return 1.0 * _tone(t, 95, 42, .18, 9) + .7 * n * math.exp(-14 * t) + .22 * h * math.exp(-6 * max(0.0, t - .08)) * _after(t, .08)
    if name == "fire_amplifier":     # 스파이크: a hard snap and a falling zap
        return .9 * _click(t, 2700, 300) + .55 * _tone(t, 950, 280, .09, 18) + .6 * n * math.exp(-48 * t)
    if name == "kill":               # the body gives way: thump, metal ring, crunch
        return .9 * _tone(t, 125, 58, .12, 16) + .55 * _ring(t, 520, 13) + .6 * n * math.exp(-28 * t)
    if name == "finish":             # the last break: boom, long ring and two echoes
        ring = _ring(t, 330, 4.2) + .38 * _ring(t - .13, 330, 5.5) + .2 * _ring(t - .28, 330, 7.0)
        return 1.0 * _tone(t, 110, 38, .35, 4.5) + .5 * ring + .55 * n * math.exp(-8 * t)
    if name == "part":               # the chip lights: a two-step latch
        return .8 * _click(t, 1500, 240) + .7 * _click(t - .022, 2150, 280) + .25 * _ring(t, 1200, 55)
    if name == "amplify":            # rises for 0.11s, lands as the number grows
        rise = math.sin(math.pi * min(1.0, t / .11) * .5) ** 2 if t < .11 else 0.0
        landing = .9 * _tone(t - .11, 165, 90, .06, 30) + .55 * _click(t - .11, 1700, 240) + .45 * _ring(t - .11, 640, 22)
        return .32 * _tone(t, 380, 760, .11, 0) * rise + landing
    if name == "equip_rare":         # a warm two-note chime
        warm = (1.0, 2.0, 3.0, 4.2)
        return .3 * _click(t, 1300, 300) + .6 * _ring(t, 660, 6.5, warm) + .55 * _ring(t - .09, 990, 6.5, warm)
    if name == "gate":               # 보스 등장 (2026-11-26): a heavy iron gate — deep boom, slow low ring, two latch clanks
        clanks = .55 * _click(t - .30, 900, 160) + .45 * _ring(t - .30, 420, 18) + .5 * _click(t - .42, 760, 160) + .4 * _ring(t - .42, 380, 18)
        return 1.0 * _tone(t, 70, 46, .5, 3.2) + .55 * _ring(t, 140, 2.6) + .45 * n * math.exp(-6 * t) + clanks
    if name == "elite":              # 정예 등장: one bolt thrown back and a short low ring
        return .7 * _click(t, 1100, 200) + .8 * _tone(t, 120, 70, .14, 9) + .45 * _ring(t, 260, 6.5) + .45 * n * math.exp(-18 * t)
    raise KeyError(name)


# duration, output peak
DESIGNED = {
    "fire_single": (.22, .56), "fire_burst": (.22, .56), "fire_scatter": (.26, .54),
    "fire_heavy": (.46, .62), "fire_amplifier": (.24, .55),
    "kill": (.40, .62), "finish": (1.05, .62),
    "part": (.11, .30), "amplify": (.34, .46), "equip_rare": (.62, .34),
    "gate": (1.35, .60), "elite": (.55, .50),
}


def build_designed(name, spec):
    duration, peak = spec
    noise = _Noise(name, .12 if name == "fire_heavy" else .30)
    hiss = _Noise(name + "/hiss", .62)
    samples = []
    for i in range(round(duration * RATE)):
        t = i / RATE
        samples.append(_designed(name, t, noise.next(), hiss.next()) * min(1, (duration - t) / .02))
    maximum = max(abs(x) for x in samples)
    pcm = [round(x / maximum * peak * 32767) for x in samples]
    path = OUT / (name + ".wav")
    with wave.open(str(path), "wb") as file:
        file.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        file.writeframes(struct.pack("<" + "h" * len(pcm), *pcm))
    assert max(abs(x) for x in pcm) < 32767
    return {"file": path.name, "duration": duration, "peak": peak, "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    sounds = [build(name, spec) for name, spec in SOUNDS.items()] + [build_designed(name, spec) for name, spec in DESIGNED.items()]
    manifest = {"origin": "Original procedural synthesis for ProjectLoB; no third-party recordings", "sample_rate": RATE,
                "generator": "tools/build_feedback_audio.py", "sounds": sounds}
    (OUT / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Generated {len(sounds)} original mono WAV cues; unclipped, bounded duration.")
