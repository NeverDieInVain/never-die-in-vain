"""A solo bugle playing "Taps" (the melody is public domain; this performance is synthesised here, no
recording is used), for FIREFLIES' funeral (scripts/funeral.gd): a B-flat bugle across an open field,
slow and steady, with the fermatas held, a little lip on each attack, vibrato blooming on the long
notes, the breath between phrases, and the sound coming back off the hangars.

The tone: additive brass (16 harmonics) whose spectrum brightens with loudness (a brass player's
crescendo gets brassier, not just louder), a formant lift round 1.2 kHz (the bell), a lip "scoop" into
each note, a breathy chiff at the tongue, slow vibrato on held notes. Then an outdoor space: a short
early reflection, a long soft tail (Schroeder reverb), a slap echo off the hangar walls, and a touch
of distance (high cut).

  python tools/music/taps.py [out.wav]     (numpy + scipy) -> audio/music/taps_bugle.wav
  ffmpeg -i audio/music/taps_bugle.wav -c:a libvorbis -q:a 5 audio/music/taps_bugle.ogg
"""
import sys

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, lfilter

SR = 44100
BEAT = 1.25  # s per quarter note: slow, ceremonial
# Concert pitch of a B-flat bugle's written G4, C5, E5, G5 (it sounds a major second lower).
LOW_G, C, E, G = 349.23, 466.16, 587.33, 698.46
rng = np.random.default_rng(1863)

# (frequency, beats, fermata stretch, loudness 0..1). The 24 notes in eight groups of three.
SCORE = [
    (LOW_G, 0.75, 1.0, 0.62), (LOW_G, 0.25, 1.0, 0.6), (C, 3.0, 1.35, 0.72),
    (LOW_G, 0.75, 1.0, 0.62), (C, 0.25, 1.0, 0.64), (E, 3.0, 1.35, 0.8),
    (LOW_G, 0.75, 1.0, 0.62), (C, 0.25, 1.0, 0.64), (E, 1.0, 1.0, 0.76),
    (LOW_G, 0.75, 1.0, 0.62), (C, 0.25, 1.0, 0.64), (E, 1.0, 1.0, 0.78),
    (LOW_G, 0.75, 1.0, 0.62), (C, 0.25, 1.0, 0.66), (E, 2.0, 1.15, 0.82),
    (C, 0.75, 1.0, 0.72), (E, 0.25, 1.0, 0.78), (G, 3.0, 1.45, 0.95),
    (E, 0.75, 1.0, 0.8), (C, 0.25, 1.0, 0.7), (LOW_G, 2.0, 1.25, 0.66),
    (LOW_G, 0.75, 1.0, 0.6), (LOW_G, 0.25, 1.0, 0.58), (C, 4.0, 1.6, 0.6),
]
BREATH_AFTER = {2, 5, 8, 11, 14, 17, 20}  # a breath (a short gap) after these notes


def note(f, dur, loud, long_note):
    n = int(dur * SR)
    t = np.arange(n) / SR
    # Envelope: the tongue (fast rise), the body (a slight swell on long notes), the release.
    att = 0.014  # the tongue: a hard, fast front
    rel = min(0.16, dur * 0.3)
    env = np.ones(n)
    a = int(att * SR)
    env[:a] = np.linspace(0, 1, a) ** 0.5
    spike = 1.0 + 0.35 * np.exp(-t / 0.05)  # the burst of the attack, before the note settles
    env *= spike
    r = int(rel * SR)
    env[-r:] *= np.linspace(1, 0, r) ** 1.6
    if long_note:
        env *= 0.86 + 0.14 * np.sin(np.clip(t / dur, 0, 1) * np.pi) ** 0.8
    env *= loud
    # Pitch: the lip scoops up into the note, vibrato blooms on held notes, sags at the end.
    cents = -38.0 * np.exp(-t / 0.035)
    if long_note and dur > 2.0:
        # Straight and steady; only the tail of a long hold wavers, irregularly (the lip tiring).
        tail = np.clip((t - (dur - 1.8)) / 1.2, 0, 1)
        wob = np.cumsum(rng.normal(0, 1, n))
        wob = lfilter(*butter(1, 6.0 / (SR / 2)), wob)
        wob = wob / (np.max(np.abs(wob)) + 1e-9)
        cents += 7.0 * tail * wob + 4.0 * tail * np.sin(2 * np.pi * 4.6 * t)
    cents += -12.0 * np.clip((t - (dur - rel)) / rel, 0, 1) ** 2
    cents += np.cumsum(rng.normal(0, 0.04, n))[:n] * 0.0 + 1.5 * np.sin(2 * np.pi * 0.7 * t)  # a player's drift
    phase = 2 * np.pi * np.cumsum(f * 2 ** (cents / 1200.0)) / SR
    # Brass: brighter as it gets louder (per-sample spectral tilt from the envelope).
    out = np.zeros(n)
    for h in range(1, 17):
        if f * h > SR * 0.45:
            break
        bright = np.clip(env / 1.35, 0, 1) ** (0.28 * (h - 1))
        amp = (1.0 / h ** 0.75) * bright
        formant = 1.0 + 1.1 * np.exp(-((f * h - 1200.0) / 650.0) ** 2) + 0.5 * np.exp(-((f * h - 2600.0) / 900.0) ** 2)
        out += amp * formant * np.sin(h * phase + rng.uniform(0, 0.4))
    # The tongue's chiff and a whisper of breath through the note.
    noise = rng.normal(0, 1, n)
    b, a2 = butter(2, [900 / (SR / 2), 4200 / (SR / 2)], btype="band")
    chiff = lfilter(b, a2, noise) * np.exp(-t / 0.02) * 0.9
    breath = lfilter(b, a2, noise) * 0.012
    return (out * env * 0.22 + (chiff + breath) * loud) .astype(np.float64)


def reverb(x, mix=0.18):
    pad = np.concatenate([x, np.zeros(SR * 4)])
    wet = np.zeros_like(pad)
    for d, g in [(1557, 0.86), (1617, 0.85), (1491, 0.87), (1422, 0.87), (1277, 0.88), (1356, 0.87)]:
        d = int(d * 2.2)
        a = np.zeros(d + 1)
        a[0] = 1.0
        a[d] = -g
        wet += lfilter([1.0], a, pad)
    b, a2 = butter(1, 3200 / (SR / 2))
    wet = lfilter(b, a2, wet)  # (the air soaks up the top of the tail)
    for d in [556, 441]:
        d = int(d * 2.2)
        g = 0.5
        bb = np.zeros(d + 1)
        bb[0] = -g
        bb[d] = 1.0
        aa = np.zeros(d + 1)
        aa[0] = 1.0
        aa[d] = -g
        wet = lfilter(bb, aa, wet)
    wet = wet / (np.max(np.abs(wet)) + 1e-9) * np.max(np.abs(x))
    return pad * (1 - mix) + wet * mix


def main():
    out_path = sys.argv[1] if len(sys.argv) > 1 else "audio/music/taps_bugle.wav"
    parts = [np.zeros(int(SR * 1.2))]
    for i, (f, beats, stretch, loud) in enumerate(SCORE):
        dur = beats * BEAT * stretch
        long_note = beats >= 1.0
        # Short notes are played a touch detached; the held ones run to the next tongue.
        dur *= rng.uniform(0.94, 1.08) if long_note else rng.uniform(0.9, 1.12)  # rubato: a person, not a sequencer
        sound = dur * (0.8 if not long_note else 0.96)
        parts.append(note(f, sound, loud, long_note))
        parts.append(np.zeros(int(SR * (dur - sound))))
        if i in BREATH_AFTER:
            parts.append(np.zeros(int(SR * 0.35)))
    dry = np.concatenate(parts + [np.zeros(SR * 2)])
    # The hangar wall's slap echo, then the field.
    echo = np.zeros(len(dry) + int(SR * 0.5))
    echo[: len(dry)] += dry
    d = int(SR * 0.42)
    echo[d: d + len(dry)] += lfilter(*butter(1, 2500 / (SR / 2)), dry) * 0.16  # off the hangars, far off
    wet = reverb(echo)
    b, a = butter(2, 6500 / (SR / 2))
    wet = lfilter(b, a, wet)
    wet = wet / (np.max(np.abs(wet)) + 1e-9) * 0.85
    wavfile.write(out_path, SR, (wet * 32767).astype(np.int16))
    print("taps:", out_path, "%.1f s" % (len(wet) / SR))


if __name__ == "__main__":
    main()
