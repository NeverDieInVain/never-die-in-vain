"""The army net: FIREFLIES' depot troops being overrun, heard faint under the radio (scripts/army_net.gd).
Takes the an_* takes (tools/voice/lines.mjs: the radio chain) and puts them further off: a narrower,
dirtier band (a cheap set on a crowded net), a touch of overdrive, steady static with crackle, a squelch
burst on the key-up and the key-down, and where the line has "net_cut" (data/radio_lines.json), the
transmission dies that far in: a crackle and nothing (the man's gone). Writes audio/army_net/<id>.wav.

  python tools/voice/armynet.py [id ...]      (no ids: every an_* line)      numpy + scipy
  python tools/voice/armynet.py audio/sfx/eaten_m_1.ogg=death_e1 ...   any sound file (ffmpeg decodes it) as
                                              that army-net id (the screams: death_N, death_eN)
"""
import json
import zlib
import os
import sys

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, lfilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..')
lines = json.load(open(os.path.join(ROOT, 'data/radio_lines.json'), encoding='utf-8'))['lines']
# REFUGEE EXTRACTION's civilians (cv_*: the crowd heard on the net) live in their own lines file.
# The wider net (men and women, beach and Hive chatter: an_f_*, an_m_*, an_beach_*, an_hive_*) in its own file too.
for _f in ('data/radio_lines_refugee.json', 'data/radio_lines_armynet.json'):
    _extra = os.path.join(ROOT, _f)
    if os.path.exists(_extra):
        lines.update(json.load(open(_extra, encoding='utf-8'))['lines'])
ids = sys.argv[1:] or sorted(k for k in lines if k.startswith('an_'))
os.makedirs(os.path.join(ROOT, 'audio/army_net'), exist_ok=True)
for i in ids:
    src = os.path.join(ROOT, 'audio/radio/%s.wav' % i)
    if '=' in i:
        # (a sound file of any kind as an army-net take: decoded to a temporary 44.1 kHz mono wav)
        import subprocess
        import tempfile
        f, i = i.split('=', 1)
        src = os.path.join(tempfile.gettempdir(), 'armynet_%s.wav' % i)
        subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', os.path.join(ROOT, f), '-ac', '1', '-ar', '44100', src], check=True)
    sr, x = wavfile.read(src)
    x = x.astype(np.float64) / 32768.0
    if x.ndim > 1:
        x = x.mean(axis=1)
    rng = np.random.default_rng(zlib.crc32(i.encode()))
    cut = float(lines.get(i, {}).get('net_cut', 0.0))
    if cut > 0.0:
        x = x[: int(len(x) * cut)]
    b, a = butter(2, [550 / (sr / 2), 2400 / (sr / 2)], btype='band')
    v = lfilter(b, a, x)
    v = np.tanh(v * 3.0) / np.tanh(3.0)  # (overdriven: a cheap set, shouted into)
    sq = int(sr * 0.11)
    n = len(v) + 2 * sq + int(sr * (0.05 if cut > 0.0 else 0.25))
    out = np.zeros(n)
    out[sq: sq + len(v)] = v * 0.8
    hiss = lfilter(*butter(2, [900 / (sr / 2), 3800 / (sr / 2)], btype='band'), rng.standard_normal(n)) * 0.05
    out += hiss
    for _ in range(int(n / sr * 7)):  # crackle
        p = rng.integers(0, n - 200)
        out[p: p + rng.integers(20, 200)] += rng.standard_normal() * 0.25
    burst = rng.standard_normal(sq) * np.linspace(0.5, 0.05, sq)
    out[:sq] += burst  # the key-up
    e = sq + len(v)
    if cut > 0.0:
        k = min(int(sr * 0.18), n - e)
        out[e: e + k] += rng.standard_normal(k) * np.linspace(0.6, 0.0, k)  # cut dead: a crackle, then the carrier's gone
        out[e + k:] = 0.0
    else:
        k = min(sq, n - e)
        out[e: e + k] += burst[:k][::-1] * 0.6  # the key-down
    out = out / (np.max(np.abs(out)) + 1e-9) * 0.89
    dst = os.path.join(ROOT, 'audio/army_net/%s.wav' % i)
    wavfile.write(dst, sr, (out * 32767).astype(np.int16))
    print('army net', i, '%.2f s' % (n / sr), '(cut %.2f)' % cut if cut else '')
