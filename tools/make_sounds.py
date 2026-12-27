"""Creates all sounds and the music from scratch. No recordings are used.

Needs numpy, scipy and, for the music, ffmpeg with libvorbis:
    python tools/make_sounds.py            everything
    python tools/make_sounds.py chop horn  only these files
The same run always gives the same files.
"""

import subprocess
import sys
import wave
import zlib
from pathlib import Path

import numpy as np
from scipy.signal import butter, lfilter, sosfilt

RATE = 22050
OUT = Path(__file__).resolve().parent.parent / "assets" / "audio"
rng = np.random.default_rng(1)


# --- building blocks ---------------------------------------------------------

def time(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def noise(seconds):
    return rng.uniform(-1.0, 1.0, int(seconds * RATE))


def band(signal, low, high):
    return sosfilt(butter(2, [low, high], "bandpass", fs=RATE, output="sos"), signal)


def low_pass(signal, limit):
    return sosfilt(butter(2, limit, "lowpass", fs=RATE, output="sos"), signal)


def fade(signal, attack=0.004, release=0.03):
    signal = signal.copy()
    rise, fall = max(1, int(attack * RATE)), max(1, int(release * RATE))
    signal[:rise] *= np.linspace(0.0, 1.0, rise)
    signal[-fall:] *= np.linspace(1.0, 0.0, fall)
    return signal


def mix(length, *parts):
    """Adds (start in seconds, signal) pairs."""
    result = np.zeros(int(length * RATE))
    for start, signal in parts:
        first = int(start * RATE)
        end = min(len(result), first + len(signal))
        if end > first:
            result[first:end] += signal[: end - first]
    return result


def echo(signal, seconds=0.6, amount=0.25):
    """Short reverb: a decaying burst of noise as impulse response."""
    tail = rng.normal(0.0, 1.0, int(seconds * RATE)) * np.exp(-time(seconds) * 6.0 / seconds)
    tail = low_pass(tail, 3500.0)
    size = len(signal) + len(tail)
    wet = np.fft.irfft(np.fft.rfft(signal, size) * np.fft.rfft(tail, size), size)
    dry = np.concatenate([signal, np.zeros(len(tail))])
    return dry + wet / (np.abs(wet).max() + 1e-9) * np.abs(signal).max() * amount


def hit(frequency, seconds, decay, partials=((1.0, 1.0),)):
    """Struck object: decaying partials."""
    t = time(seconds)
    result = np.zeros_like(t)
    for ratio, level in partials:
        result += level * np.sin(2 * np.pi * frequency * ratio * t) * np.exp(-t * decay * ratio ** 0.5)
    return result


def pluck(frequency, seconds, brightness=0.5):
    """Plucked string (Karplus and Strong)."""
    period = max(2, int(round(RATE / frequency)))
    burst = np.zeros(int(seconds * RATE))
    burst[:period] = low_pass(rng.uniform(-1.0, 1.0, period), 800.0 + 6000.0 * brightness)
    loss = 0.996
    coefficients = np.zeros(period + 2)
    coefficients[0] = 1.0
    coefficients[period] = -0.5 * loss
    coefficients[period + 1] = -0.5 * loss
    return fade(lfilter([1.0], coefficients, burst), 0.001, 0.05)


def flute(frequency, seconds, level=1.0):
    t = time(seconds)
    vibrato = 1.0 + 0.006 * np.sin(2 * np.pi * 5.1 * t) * np.clip(t * 3.0, 0.0, 1.0)
    phase = 2 * np.pi * np.cumsum(frequency * vibrato) / RATE
    tone = np.sin(phase) + 0.28 * np.sin(2 * phase) + 0.1 * np.sin(3 * phase)
    breath = band(noise(seconds), frequency * 0.9, min(frequency * 3.0, 9000.0)) * 0.22
    return fade((tone + breath) * level, 0.07, 0.12)


def horn(frequency, seconds):
    t = time(seconds)
    phase = 2 * np.pi * np.cumsum(frequency * (1.0 - 0.04 * np.exp(-t * 18.0))) / RATE
    tone = sum(np.sin(n * phase) * np.exp(-0.32 * n) for n in range(1, 11))
    return fade(low_pass(tone, 1800.0), 0.06, 0.15)


VOWELS = {
    "a": (750, 1150, 2500), "e": (420, 2000, 2600), "i": (300, 2250, 3000),
    "o": (430, 800, 2500), "u": (320, 700, 2300), "w": (300, 620, 2200), "l": (360, 1250, 2600), "m": (260, 1000, 2200),
}


def voice(syllables, pitch, roughness=0.0):
    """Made-up words. Every syllable is (vowels, seconds, pitch factor)."""
    parts = []
    for vowels, seconds, factor in syllables:
        t = time(seconds)
        bend = 1.0 + 0.08 * np.sin(np.pi * t / seconds) + roughness * low_pass(noise(seconds), 60.0) * 6.0
        phase = np.cumsum(pitch * factor * bend) / RATE
        source = 2.0 * (phase % 1.0) - 1.0 + 0.12 * noise(seconds)
        path = np.linspace(0.0, len(vowels) - 1.0, 12)
        output = np.zeros_like(t)
        pieces = np.linspace(0, len(t), 13).astype(int)
        for formant, level in ((0, 1.0), (1, 0.6), (2, 0.22)):
            state = np.zeros(2)
            for index in range(12):
                left = VOWELS[vowels[int(path[index])]][formant]
                right = VOWELS[vowels[min(len(vowels) - 1, int(path[index]) + 1)]][formant]
                center = left + (right - left) * (path[index] % 1.0)
                radius = np.exp(-np.pi * (70.0 + 40.0 * formant) / RATE)
                poles = [1.0, -2.0 * radius * np.cos(2 * np.pi * center / RATE), radius * radius]
                piece = slice(pieces[index], pieces[index + 1])
                filtered, state = lfilter([1.0 - radius], poles, source[piece], zi=state)
                output[piece] += filtered * level
        parts.append(fade(output, 0.02, 0.04))
    return low_pass(np.concatenate(parts), 4200.0)


# --- sounds ------------------------------------------------------------------

def knock(frequency, level=1.0):
    return level * hit(frequency, 0.16, 34.0, ((1.0, 1.0), (2.7, 0.5), (4.1, 0.25))) + mix(0.16, (0.0, fade(low_pass(noise(0.03), 1900.0), 0.001, 0.025) * 0.8 * level))


def clang(frequency, seconds=0.45):
    return hit(frequency, seconds, 9.0, ((1.0, 1.0), (1.51, 0.8), (2.43, 0.7), (3.77, 0.45), (5.2, 0.25))) + mix(seconds, (0.0, fade(low_pass(noise(0.03), 4000.0), 0.001, 0.02) * 0.6))


def drum(frequency, seconds=0.5, level=1.0):
    t = time(seconds)
    phase = 2 * np.pi * np.cumsum(frequency * (1.0 + 0.9 * np.exp(-t * 35.0))) / RATE
    return level * (np.sin(phase) * np.exp(-t * 8.0) + 0.25 * band(noise(seconds), 200.0, 1800.0) * np.exp(-t * 40.0))


def swish(low, high, seconds, peak=0.3):
    t = np.linspace(0.0, 1.0, int(seconds * RATE))
    shape = np.where(t < peak, t / peak, (1.0 - t) / (1.0 - peak)) ** 2
    return band(noise(seconds), low, high) * shape


def rumble(seconds, decay):
    return low_pass(noise(seconds), 260.0) * np.exp(-time(seconds) * decay) * 4.0


def hooves(count, gap):
    return mix(count * gap + 0.2, *[(i * gap + (0.05 if i % 2 else 0.0), knock(150.0 + 25.0 * (i % 3), 0.9 - 0.08 * i)) for i in range(count)])


def fanfare(notes, seconds):
    parts = []
    start = 0.0
    for frequency, length in notes:
        parts.append((start, horn(frequency, length)))
        parts.append((start, horn(frequency * 1.5, length) * 0.4))
        start += length * 0.9
    return echo(mix(seconds, *parts), 0.9, 0.35)


def elephant():
    t = time(0.9)
    pitch = 330.0 + 260.0 * np.sin(np.pi * np.clip(t / 0.75, 0.0, 1.0)) + 25.0 * np.sin(2 * np.pi * 31.0 * t)
    phase = 2 * np.pi * np.cumsum(pitch) / RATE
    tone = sum(np.sin(n * phase) / n ** 0.7 for n in range(1, 9))
    return fade(np.tanh(tone * 1.4) + 0.2 * band(noise(0.9), 600.0, 4000.0), 0.08, 0.25)


SOUNDS = {
    "chop_0": lambda: knock(210.0), "chop_1": lambda: knock(185.0), "chop_2": lambda: knock(240.0),
    "mine_0": lambda: clang(1300.0, 0.22) * 0.6 + mix(0.22, (0.0, knock(420.0))),
    "mine_1": lambda: clang(1550.0, 0.22) * 0.6 + mix(0.22, (0.0, knock(380.0))),
    "hammer_0": lambda: knock(330.0), "hammer_1": lambda: knock(290.0),
    "forage_0": lambda: swish(1800.0, 6500.0, 0.22), "forage_1": lambda: swish(1400.0, 5200.0, 0.26),
    "sword_0": lambda: clang(1750.0), "sword_1": lambda: clang(2100.0), "sword_2": lambda: clang(1480.0),
    "club_0": lambda: knock(130.0) + 0.0, "club_1": lambda: knock(110.0),
    "bow_0": lambda: mix(0.35, (0.0, hit(190.0, 0.12, 30.0)), (0.01, swish(900.0, 5000.0, 0.3, 0.1))),
    "bow_1": lambda: mix(0.35, (0.0, hit(220.0, 0.12, 30.0)), (0.01, swish(1100.0, 5600.0, 0.28, 0.1))),
    "catapult": lambda: mix(0.8, (0.0, knock(90.0, 1.3)), (0.05, swish(200.0, 1400.0, 0.6, 0.2) * 2.0), (0.1, knock(140.0, 0.7))),
    "impact": lambda: mix(0.9, (0.0, rumble(0.9, 6.0)), (0.0, drum(70.0, 0.4)), (0.06, knock(300.0, 0.4)), (0.13, knock(260.0, 0.3))),
    "collapse": lambda: mix(2.2, (0.0, rumble(2.2, 1.7)), *[(rng.uniform(0.0, 1.4), knock(rng.uniform(90.0, 380.0), rng.uniform(0.3, 0.9))) for _ in range(22)]),
    "death_0": lambda: voice([("ao", 0.16, 1.25), ("oa", 0.42, 0.85)], 135.0, 0.05),
    "death_1": lambda: voice([("ea", 0.12, 1.4), ("au", 0.45, 0.9)], 150.0, 0.06),
    "death_2": lambda: voice([("ou", 0.5, 0.8)], 120.0, 0.07),
    "villager_0": lambda: voice([("ea", 0.13, 1.0), ("lo", 0.2, 1.2)], 150.0),
    "villager_1": lambda: voice([("mi", 0.12, 1.1), ("ta"[1:] + "e", 0.2, 0.95)], 145.0),
    "villager_2": lambda: voice([("wo", 0.24, 1.15)], 155.0),
    "villager_yes_0": lambda: voice([("ia", 0.16, 1.15), ("o", 0.14, 0.9)], 150.0),
    "villager_yes_1": lambda: voice([("la", 0.12, 1.0), ("ou", 0.12, 1.1), ("la", 0.18, 0.9)], 148.0),
    "villager_yes_2": lambda: voice([("oe", 0.24, 1.0)], 152.0),
    "soldier_0": lambda: voice([("wa", 0.14, 1.0), ("oa", 0.2, 0.9)], 112.0, 0.02),
    "soldier_1": lambda: voice([("ae", 0.22, 1.1)], 108.0, 0.02),
    "soldier_yes_0": lambda: voice([("ua", 0.13, 1.1), ("ma", 0.18, 0.95)], 110.0, 0.02),
    "soldier_yes_1": lambda: voice([("ao", 0.24, 0.95)], 105.0, 0.02),
    "priest": lambda: echo(voice([("oa", 0.35, 1.0), ("me", 0.4, 0.9)], 120.0), 0.8, 0.4),
    "wololo": lambda: echo(voice([("wo", 0.42, 1.0), ("lo", 0.34, 1.22), ("lo", 0.52, 0.95)], 128.0), 0.7, 0.35),
    "heal": lambda: echo(voice([("ao", 0.4, 1.0), ("m", 0.35, 1.0)], 140.0), 0.6, 0.3),
    "horse": lambda: hooves(5, 0.12), "elephant": elephant,
    "lion": lambda: fade(voice([("oa", 0.3, 0.8), ("ao", 0.5, 0.6)], 85.0, 0.25), 0.05, 0.2),
    "siege": lambda: mix(0.6, (0.0, knock(95.0)), (0.12, swish(300.0, 900.0, 0.4) * 1.5), (0.3, knock(120.0, 0.6))),
    "ship": lambda: mix(0.9, (0.0, swish(250.0, 1500.0, 0.8, 0.4) * 1.6), (0.15, hit(160.0, 0.4, 9.0, ((1.0, 0.5), (1.12, 0.5))))),
    "building": lambda: mix(0.4, (0.0, knock(160.0)), (0.12, knock(200.0, 0.6))),
    "town_center": lambda: echo(mix(0.8, (0.0, drum(80.0)), (0.2, drum(105.0)))),
    "barracks": lambda: echo(mix(0.7, (0.0, clang(1200.0) * 0.6), (0.14, clang(1500.0) * 0.5))),
    "temple": lambda: echo(hit(392.0, 1.4, 2.6, ((1.0, 1.0), (2.0, 0.5), (2.76, 0.6), (5.4, 0.2))), 0.9, 0.3),
    "market": lambda: mix(0.6, *[(i * 0.07, hit(2300.0 + 350.0 * (i % 3), 0.25, 16.0, ((1.0, 0.7), (1.5, 0.4)))) for i in range(5)]),
    "farm": lambda: swish(1500.0, 6000.0, 0.4),
    "build_done": lambda: echo(mix(0.7, (0.0, knock(300.0)), (0.13, knock(300.0)), (0.3, pluck(392.0, 0.4)), (0.3, pluck(523.3, 0.4)))),
    "research_done": lambda: echo(mix(1.3, (0.0, pluck(392.0, 0.7)), (0.13, pluck(493.9, 0.7)), (0.26, pluck(587.3, 0.9)), (0.4, pluck(784.0, 0.9)))),
    "age_up": lambda: fanfare([(196.0, 0.3), (261.6, 0.3), (329.6, 0.3), (392.0, 1.0)], 2.2),
    "alarm": lambda: fanfare([(174.6, 0.28), (174.6, 0.7)], 1.2),
    "defeat": lambda: fanfare([(220.0, 0.5), (196.0, 0.5), (164.8, 1.4)], 2.6),
    "victory": lambda: fanfare([(261.6, 0.25), (261.6, 0.25), (329.6, 0.3), (392.0, 0.4), (523.3, 1.4)], 2.9),
    "notice": lambda: echo(mix(0.4, (0.0, pluck(330.0, 0.35)), (0.09, pluck(294.0, 0.3)))),
    "countdown": lambda: echo(mix(1.6, (0.0, drum(60.0, 0.6)), (0.3, drum(60.0, 0.6)), (0.6, horn(146.8, 0.9)))),
    "click": lambda: knock(520.0, 0.6)[: int(0.07 * RATE)],
    "splash": lambda: swish(400.0, 3500.0, 0.6, 0.12),
}


# --- music -------------------------------------------------------------------

SCALES = {
    "hijaz": (0, 1, 4, 5, 7, 8, 10), "dorian": (0, 2, 3, 5, 7, 9, 10), "pentatonic": (0, 3, 5, 7, 10),
}


def pitch_of(root, scale, step):
    octave, degree = divmod(step, len(scale))
    return root * 2.0 ** (octave + scale[degree] / 12.0)


def song(seed, root, scale_name, tempo, bars, lead):
    """Drone, frame drum, lyre and a wandering melody in four-bar phrases."""
    global rng
    rng = np.random.default_rng(seed)
    scale = SCALES[scale_name]
    beat = 60.0 / tempo
    total = bars * 4 * beat + 4.0
    parts = []
    t = time(total)
    drone = sum(np.sin(2 * np.pi * root * factor * t + shift) * level for factor, shift, level in ((0.5, 0.0, 0.5), (0.7492, 1.0, 0.22), (1.0, 2.0, 0.2)))
    drone *= 0.16 * (1.0 + 0.25 * np.sin(2 * np.pi * t / (beat * 16.0))) * np.clip(t / 3.0, 0.0, 1.0) * np.clip((total - t) / 4.0, 0.0, 1.0)
    parts.append((0.0, drone))
    pattern = [(0.0, 75.0, 0.55), (1.5, 140.0, 0.22), (2.0, 75.0, 0.4), (3.0, 140.0, 0.25), (3.5, 170.0, 0.16)]
    accompaniment = [0, 4, 2, 4, 0, 4, 3, 4] if len(scale) == 7 else [0, 3, 2, 3, 0, 3, 1, 3]
    motifs = []
    for _ in range(3):
        motif, spot, step = [], 0.0, int(rng.integers(0, 5))
        while spot < 7.0:
            length = float(rng.choice([0.5, 1.0, 1.0, 1.5, 2.0]))
            motif.append((spot, step, length))
            spot += length
            step = int(np.clip(step + rng.choice([-2, -1, -1, 1, 1, 2]), -1, len(scale) + 3))
        motifs.append(motif)
    for bar in range(bars):
        start = bar * 4 * beat
        shift = [0, 0, 3, 0, 0, 4, 3, 0][(bar // 2) % 8]
        if bar >= 2:
            for spot, frequency, level in pattern:
                parts.append((start + spot * beat + rng.uniform(0.0, 0.008), drum(frequency, 0.4, level)))
        if bar % 8 != 7:
            for index, step in enumerate(accompaniment):
                parts.append((start + index * 0.5 * beat + rng.uniform(0.0, 0.012), pluck(pitch_of(root, scale, step + shift), 1.3, 0.35) * (0.34 if index % 4 == 0 else 0.24)))
        if bar >= 4 and bar % 2 == 0 and bar < bars - 2 and (bar // 2) % 4 != 3:
            motif = motifs[[0, 0, 1, 0, 2, 0, 1, 0][(bar // 2) % 8]]
            for spot, step, length in motif:
                frequency = pitch_of(root * 2.0, scale, step + shift)
                seconds = length * beat * 0.98
                parts.append((start + spot * beat, flute(frequency, seconds, 0.24) if lead == "flute" else pluck(frequency, seconds + 0.9, 0.85) * 0.5))
    parts.append(((bars * 4) * beat, pluck(root, 3.0, 0.5) * 0.5))
    return echo(mix(total, *parts), 1.4, 0.3)


MUSIC = {
    "music_river": lambda: song(11, 146.8, "hijaz", 88.0, 40, "flute"),
    "music_plain": lambda: song(23, 164.8, "dorian", 100.0, 44, "lyre"),
    "music_empire": lambda: song(37, 130.8, "hijaz", 76.0, 36, "lyre"),
    "music_mountain": lambda: song(53, 174.6, "pentatonic", 82.0, 38, "flute"),
}


# --- files -------------------------------------------------------------------

def save(signal, path):
    signal = signal / np.abs(signal).max() * 0.85
    with wave.open(str(path), "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes((signal * 32767.0).astype("<i2").tobytes())


def main():
    global rng
    wanted = sys.argv[1:]
    (OUT / "effects").mkdir(parents=True, exist_ok=True)
    (OUT / "music").mkdir(parents=True, exist_ok=True)
    for name, create in SOUNDS.items():
        if not wanted or name in wanted:
            rng = np.random.default_rng(zlib.crc32(name.encode()))
            save(fade(create(), 0.001, 0.02), OUT / "effects" / f"{name}.wav")
    for name, create in MUSIC.items():
        if not wanted or name in wanted:
            raw = OUT / "music" / f"{name}.wav"
            save(create(), raw)
            subprocess.run(
                ["ffmpeg", "-y", "-loglevel", "error", "-i", str(raw), "-c:a", "libvorbis", "-q:a", "3", "-fflags", "+bitexact", "-flags:a", "+bitexact", str(raw.with_suffix(".ogg"))],
                check=True,
            )
            raw.unlink()


if __name__ == "__main__":
    main()
