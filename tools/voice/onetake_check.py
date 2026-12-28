"""Checks a split one-take briefing against an independent transcript (tools/voice/onetake_stt.mjs):
prints each piece's transcribed words next to its step's script, flags a word that straddles a cut
or runs past a piece's kept edges (a clipped syllable), and a text match score per piece.
  python tools/voice/onetake_check.py <sound-inbox/onetake/<mission>/takeN> [--quiet]
"""
import difflib
import json
import os
import re
import sys

base = sys.argv[1]
QUIET = '--quiet' in sys.argv  # (only the flagged pieces and those matching under 0.85)
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
LINES = {l['id']: l for l in json.load(open(os.path.join(ROOT, 'data/briefing_lines.json'), encoding='utf8'))['lines']}
for _f in ('radio_lines_seawall.json', 'radio_lines_landing.json', 'radio_lines_armynet.json'):
  for _k, _v in json.load(open(os.path.join(ROOT, 'data', _f), encoding='utf8'))['lines'].items():
    LINES.setdefault(_k, {'id': _k, 'ja': _v.get('say') or _v['ja']})
meta = json.load(open(base + '.json', encoding='utf8'))
stt = json.load(open(base + '.stt.json', encoding='utf8'))
cuts = json.load(open(base + '_split/cuts.json', encoding='utf8'))
words = [w for w in stt['words'] if w.get('type') == 'word']
TOL = 0.04
strip = lambda s: re.sub(r'[\s、。！？!?…・「」『』\-—,.]', '', s)
bad = 0
for i, p in enumerate(cuts['pieces']):
    span = meta['spans'][i]
    script = meta['text'][span['start']:span['end']]
    mine = [w for w in words if p['cut_from'] <= (w['start'] + w['end']) / 2 < p['cut_to']]
    heard = ''.join(w['text'] for w in mine)
    notes = []
    for w in mine:
        if w['start'] < p['from'] - TOL or w['end'] > p['to'] + TOL:
            notes.append(f'EDGE {w["text"]} {w["start"]:.2f}-{w["end"]:.2f}')
    if i + 1 < len(cuts['pieces']):
        c = p['cut_to']
        for w in words:
            if w['start'] < c - TOL and w['end'] > c + TOL:
                notes.append(f'STRADDLES CUT {w["text"]} {w["start"]:.2f}-{w["end"]:.2f}')
    # (against the spoken script and the kanji text: the transcript writes kanji where `say` has kana)
    score = max(difflib.SequenceMatcher(None, strip(t), strip(heard)).ratio() for t in (script, LINES[p['id']]['ja']))
    bad += bool(notes)
    if QUIET and not notes and score >= 0.85:
        continue
    print(f'{p["id"]}: match {score:.2f} {" ".join(notes)}\n   script: {script}\n   heard:  {heard}')
print(f'{base}: {bad} piece(s) flagged')
