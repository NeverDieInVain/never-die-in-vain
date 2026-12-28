"""Splits a one-take briefing (tools/voice/onetake.mjs) into its per-step files.

  python tools/voice/onetake_split.py <sound-inbox/onetake/<mission>/takeN> [--out DIR] [--install]
       [--target-db -20.0] [--gain-db G] [--per-piece]

Where to cut: with a transcript (<take>.stt.json from tools/voice/onetake_stt.mjs, ElevenLabs scribe,
per-character times) the steps' `ja` texts are matched to it (difflib over the whole take) and the
break lies between the start of step i's last matched character and the end of step i+1's first; the
cut goes in the middle of the longest quiet run there (10 ms frames under -45 dB re the take's peak).
Every matched character must then fall inside its own step's piece, or the piece is flagged
(STT CHARS OUTSIDE). Without a transcript, ElevenLabs' TTS character timestamps bracket the break
instead (they drift 0.5-2 s on long takes: only good for short briefings), the quiet run (>= 80 ms)
nearest the middle of the bracket.
Then each piece is trimmed to its sound with a low threshold (-52 dB re peak: soft openings such as
うん / し / あ and breathy endings sit well above it), keeping 0.10 s before the first sound and 0.30 s
after the last (never past the cut), with a 10 ms fade-in / 40 ms fade-out in that silence.
Loudness: ONE gain for the whole take (the performance's own dynamics between steps stay as read),
so its speech RMS (frames within 35 dB of the peak) lands on --target-db; the peak is capped at
-0.5 dBFS. --per-piece: each piece to the target on its own instead (for modular pieces that are
recombined in any order, e.g. Kuze's sortie briefings). Prints each cut's pause length and each file's edge levels; a pause under 80 ms is flagged.
Writes <DIR>/<id>.wav (default <take>_split/), or audio/briefing/<id>.wav with --install.
"""
import json
import os
import sys

import numpy as np
from scipy.io import wavfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
args = sys.argv[1:]
base = args.pop(0)
out_dir = base + '_split'
target_db = -20.0
gain_db = None
install = False
per_piece = False
while args:
    a = args.pop(0)
    if a == '--out':
        out_dir = args.pop(0)
    elif a == '--per-piece':
        per_piece = True
    elif a == '--install':
        install = True
    elif a == '--target-db':
        target_db = float(args.pop(0))
    elif a == '--gain-db':
        gain_db = float(args.pop(0))
if install:
    out_dir = os.path.join(ROOT, 'audio', 'briefing')
os.makedirs(out_dir, exist_ok=True)

meta = json.load(open(base + '.json', encoding='utf8'))
al = meta['alignment']
cs, ce = al['character_start_times_seconds'], al['character_end_times_seconds']
sr, x = wavfile.read(base + '.wav')
x = x.astype(np.float64) / 32768.0
peak = np.max(np.abs(x)) + 1e-12
hop = int(sr * 0.01)
nf = len(x) // hop
frames = x[:nf * hop].reshape(nf, hop)
db = 20 * np.log10(np.sqrt(np.mean(frames ** 2, axis=1)) / peak + 1e-12)

spans = meta['spans']

# The transcript, matched to the script: per step, the STT times of its matched characters.
stt_marks = None
if os.path.exists(base + '.stt.json'):
    import difflib
    import re
    lines = {l['id']: l for l in json.load(open(os.path.join(ROOT, 'data/briefing_lines.json'), encoding='utf8'))['lines']}
    for _f in ('radio_lines.json', 'radio_lines_sortie.json', 'radio_lines_refugee.json', 'radio_lines_seawall.json', 'radio_lines_landing.json', 'radio_lines_captain.json', 'radio_lines_snd.json', 'radio_lines_otherwing.json', 'radio_lines_armynet.json'):
        try:  # (radio barks read as a one-take session: their text is `say`, else `ja`)
            for _k, _v in json.load(open(os.path.join(ROOT, 'data', _f), encoding='utf8'))['lines'].items():
                lines.setdefault(_k, {'id': _k, 'ja': _v.get('say') or _v['ja']})
        except OSError:
            pass
    norm = lambda t: re.sub(r'[\s、。！？!?…・「」『』—\-,.()（）]', '', t)
    script, owner = '', []
    for k, sp_ in enumerate(spans):
        t = norm(lines[sp_['id']]['ja'])
        script += t
        owner += [k] * len(t)
    heard, times = '', []
    for w in json.load(open(base + '.stt.json', encoding='utf8'))['words']:
        if w.get('type') != 'word':
            continue
        t = norm(w['text'])
        heard += t
        times += [(w['start'], w['end'])] * len(t)
    stt_marks = [[] for _ in spans]
    for bl in difflib.SequenceMatcher(None, script, heard, autojunk=False).get_matching_blocks():
        for j in range(bl.size):
            stt_marks[owner[bl.a + j]].append(times[bl.b + j])
    if any(len(m) < 2 for m in stt_marks):
        print('  (transcript matched too little of a step: using the TTS alignment)')
        stt_marks = None
cuts = [0]
report = []
for i in range(len(spans) - 1):
    if stt_marks:
        # From the START of step i's last character to the END of step i+1's first: scribe smears a
        # character next to a pause into the pause (an end late, a start early), so these two bounds
        # stay inside speech and the whole pause lies between them.
        e_i, s_n = max(t[0] for t in stt_marks[i]), min(t[1] for t in stt_marks[i + 1])
        a_t, b_t = min(e_i, s_n) - 0.05, max(e_i, s_n) + 0.05
    else:
        a_t = ce[spans[i]['end'] - 1] - 0.3
        b_t = cs[spans[i + 1]['start']] + 0.3
    fa, fb = max(0, int(a_t * 100)), min(nf, int(b_t * 100))
    quiet = db[fa:fb] < -45
    runs, k = [], 0  # the quiet runs in the window: (first frame, length)
    while k < len(quiet):
        if quiet[k]:
            j = k
            while j < len(quiet) and quiet[j]:
                j += 1
            runs.append((fa + k, j - k))
            k = j
        else:
            k += 1
    # The pause nearest the alignment's break (not simply the longest: a short word between two
    # pauses, e.g. a step's opening 以上, must not slip into the step before).
    mid = (ce[spans[i]['end'] - 1] + cs[spans[i + 1]['start']]) / 2 * 100
    real = [r for r in runs if r[1] >= 8] or runs
    if real:
        if stt_marks:  # (a tight bracket: the step break is its longest pause)
            start, best = max(real, key=lambda r: r[1])
        else:
            start, best = min(real, key=lambda r: abs(r[0] + r[1] / 2 - mid))
        cut_f = start + best // 2
    else:
        best, cut_f = 0, fa + int(np.argmin(db[fa:fb]))
    cuts.append(cut_f * hop)
    report.append((spans[i]['id'], spans[i + 1]['id'], best * 0.01, cut_f * 0.01))
cuts.append(len(x))

# Loudness: one gain for the take.
act = db > -35
speech_rms_db = 20 * np.log10(np.sqrt(np.mean(frames[act] ** 2)) + 1e-12)
g = gain_db if gain_db is not None else target_db - speech_rms_db
g = min(g, 20 * np.log10(10 ** (-0.5 / 20) / peak))
k = 10 ** (g / 20)
print(f'{os.path.basename(base)}: {len(x) / sr:.2f} s, speech RMS {speech_rms_db:.1f} dBFS, gain {g:+.2f} dB')
for a_id, b_id, gap, t in report:
    flag = '  <-- SHORT PAUSE' if gap < 0.08 else ''
    print(f'  cut {a_id}|{b_id} at {t:6.2f} s, pause {gap:.2f} s{flag}')

pre, post = int(0.10 * sr), int(0.30 * sr)
pieces = []
for i, s in enumerate(spans):
    a, b = cuts[i], cuts[i + 1]
    fa, fb = a // hop, b // hop
    loud = np.where(db[fa:fb] > -52)[0]
    first, last = (fa + loud[0]) * hop, (fa + loud[-1] + 1) * hop
    lo, hi = max(a, first - pre), min(b, last + post)
    y = x[lo:hi] * k
    if per_piece:  # each piece to the target on its own (pieces recombined in any order: Kuze's sortie modules)
        pf = y[:len(y) // hop * hop].reshape(-1, hop)
        pr = np.sqrt(np.mean(pf ** 2, axis=1))
        pact = 20 * np.log10(pr / (pr.max() + 1e-12) + 1e-12) > -35
        pg = target_db - 20 * np.log10(np.sqrt(np.mean(pf[pact] ** 2)) + 1e-12)
        pg = min(pg, 20 * np.log10(10 ** (-0.5 / 20) / (np.max(np.abs(y)) + 1e-12)))
        y = y * 10 ** (pg / 20)
    fi, fo = int(0.01 * sr), int(0.04 * sr)
    tail_rms = np.sqrt(np.mean(x[hi - int(0.02 * sr):hi] ** 2)) / peak
    if i == len(spans) - 1 and hi == len(x) and 20 * np.log10(tail_rms + 1e-12) > -45:
        # v3 sometimes stops the audio before the take's last sound has died away: a longer fade
        # makes the cut-short final vowel decay instead of stopping dead (flagged: prefer a clean take).
        fo = int(0.12 * sr)
        print(f'  ({s["id"]}: the take ends mid-sound: 120 ms fade-out)')
    y[:fi] *= np.linspace(0, 1, fi)
    y[-fo:] *= np.linspace(1, 0, fo)
    edge = lambda seg: 20 * np.log10(np.sqrt(np.mean(seg ** 2)) / (peak * k) + 1e-12)
    al_a, al_b = cs[s['start']], ce[s['end'] - 1]  # where the alignment puts the step's text
    off = max(abs(first / sr - al_a), abs(last / sr - al_b))
    if stt_marks:
        out_ = [t for t in stt_marks[i] if t[1] < lo / sr + 0.02 or t[0] > hi / sr - 0.02]  # (wholly outside: a smeared span may poke out)
        flag = f'  <-- STT CHARS OUTSIDE: {len(out_)}' if out_ else ''
    else:
        flag = f'  <-- ALIGNMENT OFF {off:.2f} s: check the cut' if off > 0.35 else ''
    print(f'  {s["id"]}: {lo / sr:6.2f}-{hi / sr:6.2f} s ({(hi - lo) / sr:.2f} s), lead {(first - lo) / sr:.2f} s, tail {(hi - last) / sr:.2f} s, '
          f'edge in {edge(x[lo:lo + int(0.02 * sr)] * k):.0f} dB, out {edge(x[hi - int(0.02 * sr):hi] * k):.0f} dB{flag}')
    wavfile.write(os.path.join(out_dir, s['id'] + '.wav'), sr, np.clip(y * 32767, -32768, 32767).astype(np.int16))
    pieces.append({'id': s['id'], 'from': lo / sr, 'to': hi / sr, 'cut_from': a / sr, 'cut_to': b / sr})
if not install:
    json.dump({'take': base, 'gain_db': g, 'pieces': pieces}, open(os.path.join(out_dir, 'cuts.json'), 'w'), indent=1)
