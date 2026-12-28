"""How consistent a briefer's steps are with each other: per step the median pitch (autocorrelation
F0 over voiced frames), the speech level and the pace (script characters per second of speech),
then the spread across the briefing. For old per-line takes vs a split one-take set.
  python tools/voice/briefing_consistency.py <mission | name=id,prefix*,...> <dir> [<dir> ...]
(dir: audio/briefing, an archive folder, or sound-inbox/onetake/<mission>/takeN_split)
"""
import json
import os
import re
import sys

import numpy as np
from scipy.io import wavfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
all_lines = json.load(open(os.path.join(ROOT, 'data/briefing_lines.json'), encoding='utf8'))['lines']
lines = {l['id']: l for l in all_lines}
spec = sys.argv[1]
if '=' in spec:  # the same set syntax as tools/voice/onetake_set.mjs
    ids = []
    for item in spec.split('=', 1)[1].split(','):
        ids += [l['id'] for l in all_lines if l['id'].startswith(item[:-1])] if item.endswith('*') else [item]
else:
    mission = json.load(open(os.path.join(ROOT, 'data/missions', spec + '.json'), encoding='utf8'))
    ids = [s['line'] for s in mission['briefing'] if 'line' in s] if 'briefing' in mission else         [i for sl in mission.get('slides', []) for i in sl.get('lines', [])]


def f0_stats(path):
    sr, x = wavfile.read(path)
    x = x.astype(np.float64) / 32768
    pk = np.abs(x).max() + 1e-9
    win, hop = int(sr * 0.04), int(sr * 0.01)
    lo, hi = int(sr / 450), int(sr / 90)
    f0s, act, lv = [], 0, []
    for i in range(0, len(x) - win, hop):
        f = x[i:i + win]
        r = np.sqrt(np.mean(f ** 2))
        if 20 * np.log10(r / pk + 1e-12) < -30:
            continue
        act += 1
        lv.append(r)
        f = f - f.mean()
        ac = np.correlate(f, f, 'full')[win - 1:]
        if ac[0] <= 0:
            continue
        ac = ac / ac[0]
        lag = lo + int(np.argmax(ac[lo:hi]))
        if ac[lag] > 0.55:
            f0s.append(sr / lag)
    return np.median(f0s), act * 0.01, 20 * np.log10(np.sqrt(np.mean(np.square(lv))))


strip = lambda s: re.sub(r'[\s、。！？!?…・「」]', '', s)
for d in sys.argv[2:]:
    rows = []
    for i in ids:
        f0, secs, lvl = f0_stats(os.path.join(d, i + '.wav'))
        chars = len(strip(lines[i].get('say', lines[i]['ja'])))
        rows.append((i, f0, chars / secs, lvl))
    f0 = np.array([r[1] for r in rows])
    st = 12 * np.log2(f0 / np.median(f0))
    pace = np.array([r[2] for r in rows])
    lvl = np.array([r[3] for r in rows])
    print(f'{d}')
    print('   ' + '  '.join(f'{r[0]}:{r[1]:.0f}Hz/{r[2]:.1f}c/s' for r in rows))
    print(f'   pitch median {np.median(f0):.0f} Hz, spread (sd) {st.std():.2f} st, range {np.ptp(st):.2f} st | '
          f'pace {pace.mean():.1f} c/s, CV {100 * pace.std() / pace.mean():.0f}% | level range {np.ptp(lvl):.1f} dB')
