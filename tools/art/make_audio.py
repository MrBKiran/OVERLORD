"""Synthesises every sound and the three music layers. Original material, made
from oscillators and noise with numpy:   python tools/art/make_audio.py
"""

import os
import wave

import numpy as np

RATE = 32000
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio")
rng = np.random.default_rng(10)


def times(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def sweep(seconds, start, end, shape="sine", curve=1.0):
    t = times(seconds)
    k = (t / max(seconds, 1e-6)) ** curve
    freq = start * (end / start) ** k
    phase = np.cumsum(freq) / RATE
    if shape == "sine":
        return np.sin(2 * np.pi * phase)
    if shape == "saw":
        return 2 * (phase % 1.0) - 1
    if shape == "square":
        return np.sign(np.sin(2 * np.pi * phase))
    return 2 * np.abs(2 * (phase % 1.0) - 1) - 1


def noise(seconds):
    return rng.uniform(-1, 1, int(seconds * RATE))


def lowpass(signal, cutoff):
    """One pole, with a cutoff that may vary over the signal."""
    cutoff = np.broadcast_to(cutoff, signal.shape)
    alpha = 1 - np.exp(-2 * np.pi * cutoff / RATE)
    out = np.empty_like(signal)
    y = 0.0
    for i in range(len(signal)):
        y += alpha[i] * (signal[i] - y)
        out[i] = y
    return out


def highpass(signal, cutoff):
    return signal - lowpass(signal, cutoff)


def env(seconds, attack=0.005, decay=2.0):
    t = times(seconds)
    return np.minimum(t / attack, 1.0) * np.clip(1 - t / seconds, 0, 1) ** decay


def echo(signal, delay=0.09, feedback=0.35, taps=4):
    step = int(delay * RATE)
    out = np.concatenate([signal, np.zeros(step * taps)])
    for i in range(1, taps + 1):
        out[step * i:step * i + len(signal)] += signal * feedback ** i
    return out


def mix(*parts):
    size = max(len(p) for p in parts)
    out = np.zeros(size)
    for part in parts:
        out[:len(part)] += part
    return out


def at(seconds, signal):
    return np.concatenate([np.zeros(int(seconds * RATE)), signal])


def save(name, signal, peak=0.9, pan=0.0):
    signal = signal / max(np.abs(signal).max(), 1e-6) * peak
    left, right = signal * min(1 - pan, 1), signal * min(1 + pan, 1)
    channels = 1 if pan == 0 else 2
    data = signal if channels == 1 else np.stack([left, right], axis=1).ravel()
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as handle:
        handle.setnchannels(channels)
        handle.setsampwidth(2)
        handle.setframerate(RATE)
        handle.writeframes((np.clip(data, -1, 1) * 32767).astype("<i2").tobytes())


# --- effects -----------------------------------------------------------------

def warning(start, end, seconds=0.55, pulses=3):
    """A rising or falling klaxon with a mechanical wind-up underneath."""
    t = times(seconds)
    tone = sweep(seconds, start, end, "saw") * 0.6 + sweep(seconds, start * 1.5, end * 1.5, "square") * 0.25
    gate = 0.55 + 0.45 * np.sign(np.sin(2 * np.pi * pulses / seconds * t))
    body = lowpass(tone * gate, 2600)
    wind = lowpass(noise(seconds), np.linspace(200, 3000, len(t))) * (t / seconds) * 0.9
    return (body + wind) * env(seconds, 0.01, 0.35)


def effects():
    save("warn_opening", warning(220, 330), 0.7)
    save("warn_left", warning(260, 620), 0.7, -0.8)
    save("warn_right", warning(260, 620), 0.7, 0.8)
    save("warn_pulse", warning(640, 200), 0.72)
    ticks = mix(*[at(i * 0.16, sweep(0.05, 1800 + i * 160, 1500, "square") * env(0.05)) for i in range(6)])
    save("warn_delay", echo(ticks, 0.05, 0.3, 2), 0.6)
    save("warn_twin", mix(warning(230, 540, 0.6, 4), warning(345, 810, 0.6, 4) * 0.7), 0.75)

    boom = sweep(0.55, 150, 34, curve=0.5) * env(0.55, 0.002, 1.8)
    crack = highpass(noise(0.18), 1800) * env(0.18, 0.001, 3)
    rumble = lowpass(noise(0.7), 420) * env(0.7, 0.01, 1.4) * 2.2
    zap = sweep(0.22, 2600, 180, "saw", 0.4) * env(0.22, 0.001, 2)
    save("strike", echo(mix(boom, crack * 0.8, rumble, zap * 0.45), 0.11, 0.28, 3), 0.92)
    save("hurt", mix(sweep(0.45, 420, 55, "square", 0.6) * env(0.45, 0.002, 1.2) * 0.6,
                     lowpass(noise(0.3), 1400) * env(0.3, 0.001, 1.5) * 1.6,
                     sweep(0.4, 95, 40) * env(0.4)), 0.95)
    whoosh = lowpass(noise(0.2), np.linspace(3800, 500, int(0.2 * RATE))) * env(0.2, 0.03, 1.5)
    save("dodge", mix(highpass(whoosh, 300), sweep(0.1, 500, 900) * env(0.1) * 0.15), 0.45)
    save("shot", mix(sweep(0.14, 1700, 320, "square", 0.5) * env(0.14, 0.001, 2) * 0.5,
                     highpass(noise(0.05), 3000) * env(0.05)), 0.45)
    ring = sum(sweep(0.35, f, f * 0.99) * env(0.35, 0.001, 3) * a
               for f, a in ((880, 0.6), (1318, 0.4), (2217, 0.25)))
    save("core_hit", mix(ring, lowpass(noise(0.12), 2500) * env(0.12) * 1.5,
                         sweep(0.18, 220, 70) * env(0.18)), 0.7)
    clank = sum(sweep(0.22, f, f) * env(0.22, 0.001, 4) * a
                for f, a in ((233, 0.7), (617, 0.45), (1493, 0.2)))
    save("shield", mix(clank, highpass(noise(0.03), 2000) * env(0.03)), 0.55)
    hiss = highpass(lowpass(noise(0.8), np.linspace(6000, 1200, int(0.8 * RATE))), 500) * env(0.8, 0.02, 1.3)
    save("vent", mix(hiss, sweep(0.5, 110, 220) * env(0.5, 0.1, 1) * 0.3), 0.5)
    charge = (sweep(0.5, 180, 1250, "tri", 1.6) * 0.7 + sweep(0.5, 362, 2510, "sine", 1.6) * 0.3)
    charge *= np.linspace(0.15, 1.0, len(charge)) * (0.75 + 0.25 * np.sin(2 * np.pi * np.cumsum(
        np.linspace(8, 42, len(charge))) / RATE))
    save("charge", charge * np.minimum(1, (len(charge) - np.arange(len(charge))) / (0.02 * RATE)), 0.5)
    save("charge_cancel", sweep(0.18, 700, 150, "tri") * env(0.18, 0.002, 1.5), 0.35)
    beam = sweep(0.6, 140, 70, "saw") * env(0.6, 0.002, 1.2)
    save("lance", echo(mix(lowpass(beam, 3200), sweep(0.5, 3200, 400, "square", 0.3) * env(0.5, 0.001, 2) * 0.35,
                           highpass(noise(0.35), 1500) * env(0.35, 0.001, 2) * 0.7,
                           sweep(0.6, 70, 30) * env(0.6) * 1.2), 0.1, 0.3, 3), 0.92)
    save("nerve", mix(*[at(i * 0.05, sweep(0.14, f, f) * env(0.14, 0.002, 2)) for i, f in enumerate((880, 1175, 1760))]),
         0.45)
    chord = [at(i * 0.07, mix(sweep(0.4, f, f, "tri") * env(0.4, 0.002, 2),
                              sweep(0.4, f * 2, f * 2) * env(0.4, 0.002, 3) * 0.3))
             for i, f in enumerate((587, 880, 1175, 1760))]
    save("baited", echo(mix(*chord), 0.13, 0.4, 4), 0.6)
    save("shell_close", echo(mix(sweep(0.4, 90, 60, "square") * env(0.4, 0.01, 1) * 0.5,
                                 sweep(0.5, 200, 800, "sine", 2.0) * env(0.5, 0.2, 1),
                                 clank), 0.1, 0.3, 3), 0.75)
    glass = sum(sweep(0.5, f, f * 0.96) * env(0.5, 0.001, 4) * rng.uniform(0.2, 0.6)
                for f in (1900, 2350, 3100, 3720, 4400, 5300))
    save("shell_break", echo(mix(glass, highpass(noise(0.4), 2500) * env(0.4, 0.001, 3),
                                 sweep(0.5, 130, 40) * env(0.5) * 1.5), 0.08, 0.35, 4), 0.9)
    fanfare = [at(t, mix(*[lowpass(sweep(d, f, f, "saw"), 2400) * env(d, 0.01, 1.0) for f in notes]))
               for t, d, notes in ((0.0, 0.22, (294, 370)), (0.2, 0.22, (370, 440)),
                                   (0.4, 1.3, (440, 587, 740, 294)))]
    booms = [at(i * 0.14, mix(lowpass(noise(0.4), 700) * env(0.4) * 2.5, sweep(0.4, 120, 35) * env(0.4)))
             for i in range(5)]
    save("victory", echo(mix(mix(*booms), at(0.55, mix(*fanfare))), 0.16, 0.3, 4), 0.85)
    fall = sum(sweep(1.5, f, f * 0.25, "saw", 0.7) * a for f, a in ((220, 0.6), (233, 0.5), (110, 0.6)))
    save("defeat", echo(mix(lowpass(fall, np.linspace(2500, 200, len(fall))) * env(1.5, 0.01, 1),
                            lowpass(noise(1.0), 300) * env(1.0) * 2), 0.2, 0.35, 3), 0.85)
    save("ui_move", sweep(0.07, 700, 990, "tri") * env(0.07), 0.3)
    save("ui_confirm", mix(sweep(0.1, 520, 520, "tri") * env(0.1), at(0.07, sweep(0.2, 1040, 1040, "tri")
                           * env(0.2))), 0.4)


# --- music -------------------------------------------------------------------

BPM = 112
BEAT = 60.0 / BPM
BARS = 8
LOOP = int(round(BARS * 4 * BEAT * RATE))
# Two bars each: D minor, B flat, G minor, A.
CHORDS = [(38, (50, 57, 62, 65)), (34, (50, 58, 62, 65)), (31, (50, 55, 58, 62)), (33, (49, 57, 61, 64))]


def hz(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def place(track, beat, signal):
    """Adds at a beat position; tails wrap round so the loop has no seam."""
    start = int(beat * BEAT * RATE)
    index = (start + np.arange(len(signal))) % LOOP
    np.add.at(track, index, signal)


def music():
    base = np.zeros(LOOP)
    drums = np.zeros(LOOP)
    lead = np.zeros(LOOP)
    for bar_pair, (root, notes) in enumerate(CHORDS):
        start = bar_pair * 8
        # Slow pad.
        seconds = 8 * BEAT + 0.6
        pad = sum(sweep(seconds, hz(n) * d, hz(n) * d, "saw") for n in notes for d in (0.996, 1.004))
        t = times(seconds)
        swell = np.minimum(t / 0.8, 1) * np.minimum((seconds - t) / 0.6, 1)
        place(base, start, lowpass(pad * swell, 620 + 180 * np.sin(2 * np.pi * t / seconds)) * 0.09)
        # Driving eighth-note bass.
        for i in range(16):
            octave = 12 if i % 8 in (3, 7) else 0
            seconds = BEAT * 0.46
            note = sweep(seconds, hz(root + octave), hz(root + octave), "saw") * 0.6 \
                + sweep(seconds, hz(root + octave - 12 + 12), hz(root + octave), "square") * 0.3
            place(base, start + i * 0.5, lowpass(note, np.linspace(1100, 180, len(note))) * env(seconds, 0.004, 0.8)
                  * (0.5 if i % 2 == 0 else 0.36))
        # Sixteenth-note arpeggio.
        order = [0, 2, 1, 3, 2, 0, 3, 1]
        for i in range(32):
            n = notes[order[i % 8]] + 12 + (12 if i % 16 >= 12 else 0)
            seconds = BEAT * 0.24
            pluck = sweep(seconds, hz(n), hz(n), "square") * env(seconds, 0.002, 2.5)
            place(lead, start + i * 0.25, lowpass(pluck, 2800) * (0.16 if i % 4 == 0 else 0.1))
            place(lead, start + i * 0.25 + 0.75, lowpass(pluck, 1500) * 0.045)
    for beat in range(BARS * 4):
        kick = sweep(0.22, 130, 42, curve=0.4) * env(0.22, 0.001, 2)
        place(drums, beat, kick * 0.9)
        if beat % 2 == 1:
            snare = mix(highpass(noise(0.18), 900) * env(0.18, 0.001, 3) * 0.45,
                        sweep(0.14, 210, 150) * env(0.14) * 0.3)
            place(drums, beat, snare)
        for half in (0.0, 0.5):
            hat = highpass(noise(0.045), 6000) * env(0.045, 0.001, 2)
            place(drums, beat + half, hat * (0.2 if half else 0.12))
        if beat % 8 == 7:
            for k in range(4):
                place(drums, beat + k * 0.25, sweep(0.12, 190 - k * 25, 80) * env(0.12) * 0.45)
    save("music_base", base, 0.7)
    save("music_drums", drums, 0.75)
    save("music_lead", lead, 0.5)


effects()
music()
print("wrote", len(os.listdir(OUT)), "files to", os.path.normpath(OUT))
