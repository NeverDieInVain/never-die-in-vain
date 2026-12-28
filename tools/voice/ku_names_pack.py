"""Kurenai's welcome names (tools/voice/ku_names.mjs) into the game: each raw take levelled to her briefing pieces
(speech RMS, frames within 35 dB of the peak, to --target-db, as onetake_split.py does; peak capped at -1 dBFS),
0.12 s of silence before and 0.22 s after (the pieces are played back to back: PilotGen.welcome_steps), 10 / 40 ms
fades, then Ogg Vorbis (mono 24 kHz, q4) to audio/briefing/names/<key>.ogg.
  python tools/voice/ku_names_pack.py [--target-db -16.5] [--skip key,key] [--only key,key]
(--only: pack just these, e.g. new callsigns, and leave every other .ogg as it is)
"""
import json, os, subprocess, sys, tempfile, wave
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
SRC = os.path.join(ROOT, 'sound-inbox', 'ku_names')
OUT = os.path.join(ROOT, 'audio', 'briefing', 'names')
args = sys.argv[1:]
target_db = -16.5
skip = set()
only = None
while args:
    a = args.pop(0)
    if a == '--target-db':
        target_db = float(args.pop(0))
    elif a == '--skip':
        skip = set(args.pop(0).split(','))
    elif a == '--only':
        only = set(args.pop(0).split(','))
os.makedirs(OUT, exist_ok=True)


def read(p):
    with wave.open(p) as w:
        sr = w.getframerate()
        x = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float32) / 32768.0
        if w.getnchannels() > 1:
            x = x.reshape(-1, w.getnchannels()).mean(axis=1)
    return x, sr


n = 0
for f in sorted(os.listdir(SRC)):
    if not f.endswith('.wav'):
        continue
    key = f[:-4]
    if key in skip or (only is not None and key not in only):
        continue
    x, sr = read(os.path.join(SRC, f))
    if len(x) == 0:
        print('EMPTY', key)
        continue
    hop = int(0.02 * sr)
    frames = x[: len(x) // hop * hop].reshape(-1, hop)
    fr = np.sqrt((frames ** 2).mean(axis=1)) + 1e-12
    act = fr > fr.max() * 10 ** (-35 / 20)
    rms = np.sqrt((frames[act] ** 2).mean()) if act.any() else np.sqrt((x ** 2).mean())
    g = 10 ** ((target_db - 20 * np.log10(rms + 1e-12)) / 20)
    peak = np.abs(x).max() * g
    if peak > 10 ** (-1 / 20):
        g *= 10 ** (-1 / 20) / peak
    y = x * g
    fi, fo = int(0.01 * sr), int(0.04 * sr)
    y[:fi] *= np.linspace(0, 1, fi)
    y[-fo:] *= np.linspace(1, 0, fo)
    y = np.concatenate([np.zeros(int(0.12 * sr)), y, np.zeros(int(0.22 * sr))])
    with tempfile.NamedTemporaryFile(suffix='.wav', delete=False) as t:
        tmp = t.name
    with wave.open(tmp, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr)
        w.writeframes((np.clip(y, -1, 1) * 32767).astype(np.int16).tobytes())
    out = os.path.join(OUT, key + '.ogg')
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', tmp, '-ac', '1', '-ar', '24000', '-c:a', 'libvorbis', '-q:a', '4', out], check=True)
    os.unlink(tmp)
    n += 1
print(f'{n} names packed into {OUT}')
