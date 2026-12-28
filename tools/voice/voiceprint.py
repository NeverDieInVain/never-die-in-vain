"""Voice fingerprints: keeps every character's ElevenLabs voice in ONE performance (docs/voice_consistency.md).

A character's sheet (data/voice_sheets.json) carries a fingerprint computed from its reference clips:
the F0 distribution over voiced frames (median, 10th-90th percentile, in MIDI semitones; per tier, the
offset and spread of the character's accepted takes), the spectral brightness, and a speaker embedding
(speechbrain ECAPA, 192-d, through an LDA trained on the accepted takes; mean of the refs). A new take is
compared to it: its F0 median must sit inside the character's band for the take's intensity tier, its
embedding similarity above the tier's floor, and (calm / urgent) it must not sit nearer a SIBLING sheet
(another character on the same ElevenLabs voice) than its own.

Pitch goes through one front end: 16 kHz, band-passed 300-3400 Hz, so dry takes, radio takes (vox /
voxPart, 24 kHz) and the 8 kHz 8-bit pilot banks are measured alike. The embedding takes plain 16 kHz.
Prints are kept per DOMAIN (radio / clean / pa): a take is compared to its own domain's print, else the
sheet's main one.

Runs in its own venv (speechbrain + torch CPU, see docs/voice_consistency.md), always with -I:
  VP="$LOCALAPPDATA/ndiv_voiceprint/venv/Scripts/python.exe"     (or $VOICEPRINT_PY)
  $VP -I tools/voice/voiceprint.py inventory                  shipped clips per sheet / tier / domain
  $VP -I tools/voice/voiceprint.py build [--refs-only] [ids]  pick refs (if a sheet has none) + fingerprints
  $VP -I tools/voice/voiceprint.py train                      the LDA over ECAPA embeddings (voice classes)
  $VP -I tools/voice/voiceprint.py calibrate                  tier thresholds from the accepted clips
  $VP -I tools/voice/voiceprint.py check <sheet> <tier> <domain> <wav> [...]   one-off check (JSON lines)
  $VP -I tools/voice/voiceprint.py serve                      JSON-lines server for the node tools
  $VP -I tools/voice/voiceprint.py audit                      docs/voice_audit.md + docs/voice_audit.csv
  $VP -I tools/voice/voiceprint.py separation                 sibling sheets (one voice, two characters)
  $VP -I tools/voice/voiceprint.py features | reformat       fill the feature cache / rewrite the sheets' layout
"""
import base64
import csv
import glob
import hashlib
import json
import os
import pickle
import re
import sys

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, resample_poly, sosfiltfilt

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHEETS_PATH = os.path.join(ROOT, 'data/voice_sheets.json')
CACHE_PATH = os.path.join(ROOT, '.voiceprint_cache', 'features.pkl')
SR = 16000
TIERS = ['calm', 'urgent', 'shout', 'scream']


def jload(p):
    with open(os.path.join(ROOT, p), encoding='utf-8') as f:
        return json.load(f)


def load_sheets():
    with open(SHEETS_PATH, encoding='utf-8') as f:
        return json.load(f)


def save_sheets(d):
    # one sheet per line block, fingerprints on one line each: readable diffs
    with open(SHEETS_PATH, 'w', encoding='utf-8', newline='\n') as f:
        f.write(dumps(d))


def dumps(d):
    """JSON with 1-space indent, but every 'fingerprint' / 'prints' value on a single line."""
    def enc(o, ind):
        pad = ' ' * ind
        if isinstance(o, dict):
            if not o:
                return '{}'
            items = []
            for k, v in o.items():
                if k in ('fingerprint', 'prints', 'refs', 'speakers', 'words', 'stability', 'sim_floor', 'f0_up', 'f0_down', 'f0_min_w', 'f0_k', 'tier_offset', 'per_tier_heldout', 'sibling_accepted_by_gap', 'sibling_pairs') or not isinstance(v, (dict, list)):
                    items.append('%s %s: %s' % (pad, json.dumps(k, ensure_ascii=False), json.dumps(v, ensure_ascii=False, separators=(', ', ': '))))
                else:
                    items.append('%s %s: %s' % (pad, json.dumps(k, ensure_ascii=False), enc(v, ind + 1)))
            return '{\n' + ',\n'.join(items) + '\n' + pad + '}'
        if isinstance(o, list) and o and isinstance(o[0], dict):
            return '[\n' + ',\n'.join(pad + ' ' + enc(v, ind + 1) for v in o) + '\n' + pad + ']'
        return json.dumps(o, ensure_ascii=False)
    return enc(d, 0) + '\n'


# ---------------------------------------------------------------- tiers

def tier_of(tags, rules, intensity=None):
    """calm < urgent < shout < scream from a line's v3 tags (rules: voice_sheets.json tiers.words)."""
    if intensity in ('scream',):
        return 'scream'
    t = str(tags or '').lower()
    for tier in ('scream', 'shout', 'urgent'):
        if any(w in t for w in rules[tier]):
            return tier
    if intensity == 'urgent':
        return 'urgent'
    return 'calm'


# ---------------------------------------------------------------- audio

def read_wav(path, start=None, n=None):
    sr, x = wavfile.read(path, mmap=start is not None)
    if start is not None:
        x = np.array(x[start:start + n])
        start = None
    if x.dtype == np.uint8:
        x = (x.astype(np.float32) - 128) / 128
    elif x.dtype == np.int16:
        x = x.astype(np.float32) / 32768
    elif x.dtype == np.int32:
        x = x.astype(np.float32) / 2147483648
    else:
        x = x.astype(np.float32)
    if x.ndim > 1:
        x = x.mean(axis=1)
    if start is not None:
        x = x[start:start + n]
    return sr, x


_SOS = butter(4, [300, 3400], btype='band', fs=SR, output='sos')


def front(sr, x):
    """16 kHz, 300-3400 Hz: every domain (dry, radio, 8 kHz bank) measured alike (for pitch)."""
    x = resample16(sr, x)
    if len(x) < 200:
        return x
    return sosfiltfilt(_SOS, x).astype(np.float32)


# F0 on band-limited speech: the radio chain (vox / voxPart: high-pass 480 Hz, low-pass ~2.6 kHz, hard clipping)
# removes a man's fundamental and its first harmonics, and autocorrelation / pYIN then lock onto a formant
# (600-900 Hz for every voice). A harmonic COMB instead: per frame, the whitened log spectrum summed at k*f0
# minus at (k+1/2)*f0 over 330-3300 Hz, for f0 candidates 55-1000 Hz (96 per octave); the best candidate wins.
# The true f0 lights every peak and no trough; 2*f0 has the odd harmonics in its troughs; f0/2 gains nothing.
# Checked against full-band pYIN on 30 clean briefing takes: median error 0.3 st, 1/30 over 2 st.
F0_VERSION = 6
_NFFT = 4096
_BIN = SR / _NFFT
_CAND = 55 * 2 ** (np.arange(0, int(96 * np.log2(1000 / 55)) + 1) / 96)


def _comb_matrix(lo=330, hi=3300):
    """(bins x candidates) sparse: +1 at each candidate's harmonics k*f0, -1 at the midpoints (k+1/2)*f0, in band."""
    from scipy.sparse import csr_matrix
    rows, cols, vals = [], [], []
    for j, f in enumerate(_CAND):
        k = np.arange(1, int(hi / f) + 2)
        pk = f * k
        tr = f * (k + 0.5)
        pk = pk[(pk >= lo) & (pk <= hi)]
        tr = tr[(tr >= lo) & (tr <= hi)]
        if len(pk) < 3:
            continue
        for fr_, v in ((pk, 1.0), (tr, -1.0)):
            rows += list(np.round(fr_ / _BIN).astype(int))
            cols += [j] * len(fr_)
            vals += [v] * len(fr_)
    W = csr_matrix((vals, (rows, cols)), shape=(_NFFT // 2 + 1, len(_CAND)), dtype=np.float32)
    usable = np.asarray(abs(W).sum(axis=0)).ravel() > 0
    return W, usable


def _comb_scores(fr):
    from scipy.ndimage import maximum_filter1d, uniform_filter1d
    S = np.log(np.abs(np.fft.rfft(fr * np.hanning(fr.shape[1])[None, :], _NFFT, axis=1)) + 1e-6).astype(np.float32)
    S = S - uniform_filter1d(S, size=int(450 / _BIN), axis=1)   # whitened: harmonics stand out of the envelope
    S = maximum_filter1d(S, size=3, axis=1)                       # +-1 bin of slack at high harmonics
    return np.asarray((_W.T @ S.T).T)


_W, _USABLE = _comb_matrix()
# Each candidate's score on noise (mean, sd): candidates with more harmonics in band sum more noise, so raw
# scores favour low f0 on breath and whisper. Scores are standardised against band-passed white noise.
_nz = np.random.default_rng(7).standard_normal(SR * 20).astype(np.float32)
_nz = sosfiltfilt(_SOS, _nz)
_nzf = _nz[np.arange(640)[None, :] + 160 * np.arange((len(_nz) - 640) // 160)[:, None]]
_NS = _comb_scores(_nzf)
_MU, _SD = _NS.mean(axis=0), _NS.std(axis=0) + 1e-6
del _nz, _nzf, _NS


def f0_track(x):
    """Per-frame F0 (Hz, 0 = unvoiced / quiet) and the comb score; 40 ms frames, 10 ms hop."""
    from scipy.ndimage import maximum_filter1d, uniform_filter1d
    win, hop = 640, 160
    if len(x) < win + hop:
        return np.zeros(0), np.zeros(0)
    nf = 1 + (len(x) - win) // hop
    idx = np.arange(win)[None, :] + hop * np.arange(nf)[:, None]
    fr = x[idx]
    rms = np.sqrt(np.mean(fr ** 2, axis=1)) + 1e-9
    loud = 20 * np.log10(rms / rms.max()) > -30
    f0 = np.zeros(nf)
    sc_all = np.zeros(nf)
    li = np.nonzero(loud)[0]
    if len(li):
        sc = _comb_scores(fr[li])
        sc[:, ~_USABLE] = -1e9
        b = np.argmax(sc, axis=1)
        f0[li] = _CAND[b]
        # voiced: the frame really repeats at the picked period. Normalised autocorrelation at lag SR/f0
        # (best of +-2 samples) above 0.4; breath, whisper and hiss pick a steady-looking low f0 from the comb
        # but do not repeat. (Band-limited speech keeps its periodicity even without its fundamental.)
        g = fr[li] - fr[li].mean(axis=1, keepdims=True)
        spec = np.fft.rfft(g, 2 * win, axis=1)
        ac = np.fft.irfft(np.abs(spec) ** 2, axis=1)[:, :win]
        ac = ac / (ac[:, :1] + 1e-12)
        ac = ac * (win / np.maximum(win - np.arange(win), 1))[None, :]   # unbiased: longer lags see fewer samples
        lag = np.clip(np.round(SR / _CAND[b]).astype(int), 3, win - 3)
        per = np.max(np.stack([ac[np.arange(len(lag)), lag + d] for d in (-2, -1, 0, 1, 2)]), axis=0)
        sc_all[li] = per
        f0 = np.where(loud & (sc_all > 0.4), f0, 0.0)
    return f0, sc_all


def midi(f):
    return 69 + 12 * np.log2(np.asarray(f) / 440.0)


def hz(m):
    return 440 * 2 ** ((m - 69) / 12)


_ENC = None
EMB_VERSION = 2
VP_HOME = os.environ.get('VOICEPRINT_HOME') or os.path.join(os.environ.get('LOCALAPPDATA') or os.path.expanduser('~'), 'ndiv_voiceprint')


def encoder():
    """speechbrain's ECAPA-TDNN speaker model (spkrec-ecapa-voxceleb, 192-d), downloaded once into
    VOICEPRINT_HOME/models/ecapa and loaded from there. (resemblyzer was tried first: on radio-processed
    takes it named the right voice of 30 only 45% of the time; ECAPA 64%, 74% with the LDA below.)"""
    global _ENC
    if _ENC is None:
        import logging
        logging.disable(logging.WARNING)
        os.environ.setdefault('HF_HOME', os.path.join(VP_HOME, 'models', 'hf'))
        from speechbrain.inference.speaker import EncoderClassifier
        from speechbrain.utils.fetching import LocalStrategy
        d = os.path.join(VP_HOME, 'models', 'ecapa')
        src = d if os.path.exists(os.path.join(d, 'embedding_model.ckpt')) else 'speechbrain/spkrec-ecapa-voxceleb'
        _ENC = EncoderClassifier.from_hparams(source=src, savedir=d, run_opts={'device': 'cpu'}, local_strategy=LocalStrategy.COPY)
    return _ENC


def embed(x16):
    """The speaker embedding of 16 kHz audio (raw ECAPA, 192-d; compare after project())."""
    import torch
    if len(x16) < SR * 0.25:
        return None
    with torch.no_grad():
        return encoder().encode_batch(torch.from_numpy(np.ascontiguousarray(x16, dtype=np.float32))[None]).squeeze().numpy().astype(np.float32)


def resample16(sr, x):
    if sr == SR:
        return x.astype(np.float32)
    g = np.gcd(int(sr), SR)
    return resample_poly(x, SR // g, int(sr) // g).astype(np.float32)


def features(sr, x, want_emb=True):
    """want_emb: True = compute the embedding; else the (cached) embedding to keep."""
    x16 = resample16(sr, x)
    y = front(SR, x16)
    f0, _ = f0_track(y)
    v = f0[f0 > 0]
    out = {'dur': len(x) / sr, 'voiced_s': len(v) * 0.01, 'v': F0_VERSION, 'ev': EMB_VERSION}
    if len(v) >= 25:  # a quarter second of steady voicing, else no pitch (whispers, breaths)
        m = midi(v)
        out.update(f0=float(np.median(m)), p10=float(np.percentile(m, 10)), p90=float(np.percentile(m, 90)))
    else:
        out.update(f0=None, p10=None, p90=None)
    # brightness: spectral centroid of the loud frames (Hz)
    if len(y) > 2048:
        S = np.abs(np.fft.rfft(y[: len(y) // 512 * 512].reshape(-1, 512) * np.hanning(512), axis=1))
        e = S.sum(axis=1)
        keep = e > np.percentile(e, 50)
        fr = np.fft.rfftfreq(512, 1 / SR)
        out['bright'] = float(np.median((S[keep] * fr).sum(axis=1) / (S[keep].sum(axis=1) + 1e-9)))
    else:
        out['bright'] = None
    if want_emb is True:
        out['emb'] = embed(x16) if out['voiced_s'] >= 0.25 else None
    else:
        out['emb'] = want_emb  # (an F0-only refresh keeps the cached embedding)
    return out


# ---------------------------------------------------------------- feature cache

_cache = None


def cache():
    global _cache
    if _cache is None:
        try:
            with open(CACHE_PATH, 'rb') as f:
                _cache = pickle.load(f)
        except Exception:
            _cache = {}
    return _cache


def save_cache():
    os.makedirs(os.path.dirname(CACHE_PATH), exist_ok=True)
    with open(CACHE_PATH + '.tmp', 'wb') as f:
        pickle.dump(cache(), f)
    os.replace(CACHE_PATH + '.tmp', CACHE_PATH)


def clip_features(c):
    """c: an inventory entry (path, start, n). Cached by file size + mtime + slice."""
    k = cache_key(c)
    C = cache()
    if k not in C or C[k].get('v') != F0_VERSION or C[k].get('ev') != EMB_VERSION:
        C[k] = _work(c, C[k]['emb'] if k in C and C[k].get('ev') == EMB_VERSION else True)
    return C[k]


# ---------------------------------------------------------------- inventory of shipped clips

def all_lines():
    d = jload('data/radio_lines.json')
    L = dict(d['lines'])
    for f in sorted(glob.glob(os.path.join(ROOT, 'data/radio_lines_*.json'))):
        L.update(json.load(open(f, encoding='utf-8'))['lines'])
    return d, L


def inventory():
    """Every shipped voice clip: {key, path, start?, n?, sheet, tier, domain, line}."""
    S = load_sheets()
    rules = S['tiers']['words']
    d, L = all_lines()
    cs = d['callsigns']
    out = []
    by_speaker = {}
    for sid, sh in S['sheets'].items():
        for sp in sh.get('speakers', []):
            by_speaker[sp] = sid
    pv = {k[3:]: k for k in cs['voices'] if k.startswith('ME_')}  # bright -> ME_bright
    persona = {k: 'ME_' + k for k in cs.get('persona_voices', {}) if not k.startswith('_')}

    def add(key, path, sheet, tier, domain, line, **kw):
        if sheet and os.path.exists(path):
            out.append(dict(key=key, path=path, sheet=sheet, tier=tier, domain=domain, line=line, **kw))

    rd = os.path.join(ROOT, 'audio/radio')
    for f in sorted(os.listdir(rd)):
        if not f.endswith('.wav'):
            continue
        b = f[:-4]
        if b in L:
            l = L[b]
            if l.get('speaker') == 'ME':
                continue
            add('radio/' + b, os.path.join(rd, f), by_speaker.get(l.get('speaker')), tier_of(l.get('tags'), rules, l.get('intensity')),
                'clean' if l.get('dry') else 'radio', b)
            continue
        m = re.match(r'(.+)_([a-z0-9]+)$', b)
        if m and m.group(1) in L and L[m.group(1)].get('speaker') == 'ME':
            sfx = m.group(2)
            sid = by_speaker.get(pv.get(sfx)) or by_speaker.get(persona.get(sfx))
            l = L[m.group(1)]
            add('radio/' + b, os.path.join(rd, f), sid, tier_of(l.get('tags'), rules, l.get('intensity')), 'clean' if l.get('dry') else 'radio', m.group(1))
    # bodies of the modular calls
    bd = os.path.join(rd, 'body')
    for f in sorted(os.listdir(bd)):
        if not f.endswith('.wav'):
            continue
        b = f[:-4]
        lid, sfx = b, None
        if lid not in L:
            m = re.match(r'(.+)_([a-z0-9]+)$', b)
            if not m:
                continue
            lid, sfx = m.group(1), m.group(2)
        l = L.get(lid)
        if not l:
            continue
        sid = by_speaker.get(pv.get(sfx)) if l.get('speaker') == 'ME' else by_speaker.get(l.get('speaker'))
        add('body/' + b, os.path.join(bd, f), sid, tier_of(l.get('tags'), rules, l.get('intensity')), 'radio', lid)
    # callsign clips: <voice>_<name>_<to|from>_<intensity>
    cd = os.path.join(rd, 'cs')
    vk = {k.lower(): k for k in cs['voices']}
    for f in sorted(os.listdir(cd)):
        m = re.match(r'(me_[a-z]+|[a-z0-9]+)_(.+)_(to|from)_(calm|urgent|scream)\.wav$', f)
        if not m:
            continue
        sp = vk.get(m.group(1))
        tier = {'calm': 'calm', 'urgent': 'shout', 'scream': 'scream'}[m.group(4)]
        add('cs/' + f[:-4], os.path.join(cd, f), by_speaker.get(sp), tier, 'radio', None, short=True)
    # briefings (clean), PA
    B = jload('data/briefing_lines.json')
    for l in B['lines']:
        add('briefing/' + l['id'], os.path.join(ROOT, 'audio/briefing', l['id'] + '.wav'), by_speaker.get(l.get('speaker', 'KU')),
            tier_of(l.get('tags'), rules), 'clean', l['id'])
    P = jload('data/pa_lines.json')
    for l in P['lines']:
        add('pa/' + l['id'], os.path.join(ROOT, 'audio/lounge/pa', l['id'] + '.wav'), by_speaker.get(l.get('speaker', 'KU')),
            tier_of(l.get('tags'), rules), 'pa', l['id'])
    # generated-pilot banks: one file per pool voice, clips by offset
    pool = jload('data/pilot_pool.json')
    for v in pool['voices']:
        jf = os.path.join(ROOT, 'audio/pilots', v['key'] + '.json')
        wf = os.path.join(ROOT, 'audio/pilots', v['key'] + '.wav')
        if not os.path.exists(jf):
            continue
        bank = json.load(open(jf, encoding='utf-8'))
        sid = 'pool:' + v['key']
        for cid, (a, n) in bank['clips'].items():
            if cid.startswith('line_'):
                lid = cid[5:]
                l = pool['lines'].get(lid, {})
                tier = tier_of(l.get('tags'), rules, l.get('intensity'))
                short = False
            else:
                m = re.search(r'_(calm|urgent|scream)$', cid)
                tier = {'calm': 'calm', 'urgent': 'shout', 'scream': 'scream'}[m.group(1)] if m else (
                    'calm' if cid.startswith('namec_') else 'scream' if cid.startswith('names_') else 'shout')
                short = True
                lid = None
            add('pilots/%s/%s' % (v['key'], cid), wf, sid, tier, 'radio', lid, start=a, n=n, short=short)
    return out


# ---------------------------------------------------------------- fingerprints

def b64(v):
    return base64.b64encode(np.asarray(v, dtype=np.float16).tobytes()).decode()


def unb64(s):
    return np.frombuffer(base64.b64decode(s), dtype=np.float16).astype(np.float32)


def unit(v):
    v = np.asarray(v, dtype=np.float32)
    return v / (np.linalg.norm(v) + 1e-9)


# LDA over the ECAPA embeddings, trained on the accepted takes with the ElevenLabs VOICE as the class
# (voiceprint.py train): it keeps the directions that tell these voices apart through this game's radio
# chain and drops the ones the chain and the acting smear. tools/voice/voiceprint_lda.npz (tracked).
LDA_PATH = os.path.join(ROOT, 'tools/voice/voiceprint_lda.npz')
_LDA = None


def project(e):
    global _LDA
    if _LDA is None:
        _LDA = dict(np.load(LDA_PATH)) if os.path.exists(LDA_PATH) else {}
    e = np.asarray(e, dtype=np.float32)
    if _LDA and len(e) == len(_LDA['mu']):
        return unit((e - _LDA['mu']) @ _LDA['P'])
    return unit(e)


def print_of(feats, tiers=None, G=None):
    """A fingerprint from a list of clip features (tiers: each ref's tier; G: the global tier offsets)."""
    f0 = [f['f0'] for f in feats if f['f0'] is not None]
    embs = [f['emb'] for f in feats if f['emb'] is not None]
    br = [f['bright'] for f in feats if f.get('bright')]
    p = {'n': len(feats)}
    if f0:
        p['f0'] = round(float(np.median(f0)), 2)
        p['f0_hz'] = round(float(440 * 2 ** ((np.median(f0) - 69) / 12)), 1)
        if tiers and G:
            # the refs' pitch brought to a CALM read (a sheet whose refs all shout, the army's, has a high median)
            p['f0_calm'] = round(float(np.median([f['f0'] - G[t] for f, t in zip(feats, tiers) if f['f0'] is not None])), 2)
        p['f0_sd'] = round(float(np.std(f0)), 2)
        p['range'] = [round(float(np.median([f['p10'] for f in feats if f['p10'] is not None])), 2),
                      round(float(np.median([f['p90'] for f in feats if f['p90'] is not None])), 2)]
    if br:
        p['bright'] = round(float(np.median(br)))
    if embs:
        c = unit(np.mean([project(e) for e in embs], axis=0))
        p['sim_refs'] = round(float(np.min([project(e) @ c for e in embs])), 3)
        p['emb'] = b64(c)
    return p


def tier_stats(clips, f0):
    """{tier: [median offset st, spread st, n]} of a sheet's accepted full lines vs its print's f0.
    spread = (p90 - p10) / 2.56 (a robust sd)."""
    out = {}
    for t in TIERS:
        d = np.array([c['f']['f0'] - f0 for c in clips if c['tier'] == t and not c.get('short') and c['f']['f0'] is not None])
        if len(d) >= 3:
            out[t] = [round(float(np.median(d)), 2), round(float((np.percentile(d, 90) - np.percentile(d, 10)) / 2.56), 2), int(len(d))]
    return out


def apply_tier_stats(S, inv, keep=lambda c: True):
    by = {}
    for c in inv:
        if keep(c):
            by.setdefault((c['sheet'], c['domain']), []).append(c)
    for sid, sh in S['sheets'].items():
        for d, p in (sh.get('fingerprint') or {}).items():
            if isinstance(p, dict) and 'f0' in p:
                p['tiers'] = tier_stats(by.get((sid, d), []), p['f0'])


def domain_print(sheet, domain):
    fp = sheet.get('fingerprint') or {}
    if domain in fp:
        return fp[domain], domain
    main = fp.get('main')
    if main and main in fp:
        return fp[main], main
    for k, v in fp.items():
        if isinstance(v, dict):
            return v, k
    return None, None


def judge(S, sid, tier, domain, f, short=False):
    """One take vs a sheet: {ok, f0, d_st, sim, why[], nearer?}."""
    sheet = S['sheets'][sid]
    T = S['tiers']
    p, used = domain_print(sheet, domain)
    r = {'sheet': sid, 'tier': tier, 'domain': used, 'f0': f['f0'], 'voiced_s': f['voiced_s'], 'why': []}
    if p is None:
        r['ok'] = None
        r['why'].append('no fingerprint')
        return r
    lee = sheet.get('leeway', {})
    up = T['f0_up'][tier] + lee.get('f0', 0)
    down = T['f0_down'][tier] + lee.get('f0', 0)
    centre = p.get('f0')
    ts = (p.get('tiers') or {}).get(tier)
    if ts and ts[2] >= T.get('tier_min_n', 8) and centre is not None:
        # this character's own band for the tier: the median offset of its accepted takes at that tier,
        # +- max(min width, k x their spread): a steady character gets a tight band, an extreme tier more room
        kk = T['f0_k'][tier] if isinstance(T['f0_k'], dict) else T['f0_k']
        w = max(T['f0_min_w'][tier], kk * max(ts[1], T.get('spread_floor', 0))) + lee.get('f0', 0) + (T.get('short_f0', 0) if short else 0)
        centre = centre + ts[0]
        up = down = w
        r['band_kind'] = 'sheet'
    else:
        # fallback: the calm-equivalent centre plus the cast's typical offset for this tier
        r['band_kind'] = 'global'
        if centre is not None:
            centre = p.get('f0_calm', centre) + T.get('tier_offset', {}).get(tier, 0)
        if short:
            up += T.get('short_f0', 0)
            down += T.get('short_f0', 0)
    floor = T['sim_floor'][tier] - lee.get('sim', 0) - (T.get('cross_domain_sim', 0) if used != domain else 0)
    if short:
        floor -= T.get('short_sim', 0)
    ok = True
    if f['f0'] is not None and 'f0' in p:
        d = f['f0'] - p['f0']
        r['d_st'] = round(d, 2)
        r['d_glob'] = round(f['f0'] - p.get('f0_calm', p['f0']) - T.get('tier_offset', {}).get(tier, 0), 2)
        if f['f0'] > centre + up or f['f0'] < centre - down:
            ok = False
            r['why'].append('pitch %.0f Hz, %+.1f st off the %s band %.0f-%.0f Hz' % (
                hz(f['f0']), (f['f0'] - centre - up) if f['f0'] > centre else (f['f0'] - centre + down), tier, hz(centre - down), hz(centre + up)))
    else:
        r['d_st'] = None
    if f['emb'] is not None and 'emb' in p:
        e = project(f['emb'])
        s = float(e @ unit(unb64(p['emb'])))
        r['sim'] = round(s, 3)
        # identity = the similarity to this print MINUS the best similarity to any OTHER voice's print
        # (cohort-normalised: a take is judged against the whole cast, not an absolute number; at the same
        # false-positive rate it lets ~4x fewer other voices through than the raw similarity)
        cohort = cohort_max(S, sheet['voice'], used, e)
        idm = s - cohort if cohort is not None else s
        r['ident'] = round(idm, 3)
        if idm < floor:
            ok = False
            r['why'].append('identity %.2f < %.2f (sim %.2f, nearest other voice %.2f)' % (idm, floor, s, cohort if cohort is not None else -1))
        # nearer a sibling (another character on the same voice) than its own sheet?
        for oid in siblings(S, sid):
            op, _ = domain_print(S['sheets'][oid], domain)
            if not op or 'emb' not in op or 'f0' not in op or f['f0'] is None:
                continue
            # both characters' centres FOR THIS TIER (an urgent take sits above a calm print)
            # (only where both are known at this tier: a sibling with no takes at it has no centre to slip into)
            ots = (op.get('tiers') or {}).get(tier)
            if not ots or ots[2] < T.get('tier_min_n', 8) or r['band_kind'] != 'sheet':
                continue
            oc = op['f0'] + ots[0]
            gap = abs(oc - centre)
            if gap < T.get('sibling_min_gap', 3.0):
                continue  # the two performances are not apart in pitch: nothing to slip into
            # ... and they must be two PERFORMANCES (calm prints apart, as calibrate counts siblings): two sheets on
            # one performance (Hayabusa and the Laura pool: calm prints 0.1 st apart) differ at a tier only by
            # their line mix, so "nearer the sibling" there is no slip (2026-10-20: every urgent Hayabusa take
            # above ~265 Hz was rejected as the Laura pool's)
            if abs(op.get('f0_calm', op['f0']) - p.get('f0_calm', p['f0'])) < T.get('sibling_min_gap', 3.0):
                continue
            so = float(e @ unit(unb64(op['emb'])))
            # slipped: clearly nearer the sibling's centre (by a third of the gap) than its own
            if abs(f['f0'] - oc) + gap / 3 < abs(f['f0'] - centre) and tier in ('calm', 'urgent'):
                ok = False
                r['nearer'] = oid
                r['why'].append('pitch nearer %s (%s, %.1f st apart)' % (oid, S['sheets'][oid].get('character', oid), gap))
            r.setdefault('sib_sim', {})[oid] = round(so, 3)
    else:
        r['sim'] = None
    r['floor'] = round(floor, 3)
    r['band'] = [round(centre - down, 2), round(centre + up, 2)] if 'f0' in p else None
    r['ok'] = ok
    return r


_COHORT = {}


def cohort_max(S, voice, domain, e):
    """The best similarity of e to any print (this domain's, else the main one) of a voice other than `voice`."""
    k = (id(S), domain)
    if k not in _COHORT:
        vs, es = [], []
        for sh in S['sheets'].values():
            p, _ = domain_print(sh, domain)
            if p and 'emb' in p:
                vs.append(sh['voice'])
                es.append(unit(unb64(p['emb'])))
        _COHORT[k] = (np.array(vs), np.stack(es) if es else None)
    vs, E = _COHORT[k]
    if E is None:
        return None
    m = vs != voice
    return float((E[m] @ e).max()) if m.any() else None


def siblings(S, sid):
    v = S['sheets'][sid].get('voice')
    return [k for k, s in S['sheets'].items() if k != sid and s.get('voice') == v and s.get('fingerprint')]


# ---------------------------------------------------------------- commands

def cmd_inventory(args):
    inv = inventory()
    from collections import Counter, defaultdict
    per = defaultdict(Counter)
    for c in inv:
        per[c['sheet']][c['tier']] += 1
    S = load_sheets()
    for sid in S['sheets']:
        print('%-14s %-28s %s' % (sid, S['sheets'][sid].get('voice'), dict(per.get(sid, {}))))
    print(len(inv), 'clips')


def cache_key(c):
    st = os.stat(c['path'])
    return '%s|%s|%s|%d|%d' % (os.path.relpath(c['path'], ROOT), c.get('start'), c.get('n'), st.st_size, int(st.st_mtime))


def _work(c, emb=True):
    sr, x = read_wav(c['path'], c.get('start'), c.get('n'))
    f = features(sr, x, emb)
    if emb is not True:
        f['ev'] = EMB_VERSION
    return f


def _work2(a):
    return _work(*a)


def _init_worker():
    import torch
    torch.set_num_threads(1)


def featurise(inv, label=''):
    """Features for every entry (cached; the missing ones in parallel worker processes)."""
    C = cache()
    todo = []
    for c in inv:
        k = cache_key(c)
        if k in C and C[k].get('v') == F0_VERSION and C[k].get('ev') == EMB_VERSION:
            c['f'] = C[k]
        else:
            todo.append((k, c, C[k]['emb'] if k in C and C[k].get('ev') == EMB_VERSION else True))
    if len(todo) > 40:
        import multiprocessing as mp
        n = int(os.environ.get('VOICEPRINT_JOBS', max(2, (os.cpu_count() or 4) - 2)))
        with mp.Pool(n, initializer=_init_worker) as pool:
            for i, f in enumerate(pool.imap(_work2, [(c, e) for _, c, e in todo], chunksize=16)):
                k, c, _ = todo[i]
                C[k] = c['f'] = f
                if (i + 1) % 2000 == 0:
                    save_cache()
                    print('  %s%d/%d' % (label, i + 1, len(todo)), file=sys.stderr, flush=True)
    else:
        for k, c, e in todo:
            C[k] = c['f'] = _work(c, e)
    if todo:
        save_cache()
    return inv


def pick_refs(clips, k=5):
    """The k most central accepted takes of a sheet (calm/urgent, full lines, >= 1 s voiced):
    nearest the embedding mean and the median pitch."""
    cand = [c for c in clips if not c.get('short') and c['tier'] in ('calm', 'urgent') and c['f']['emb'] is not None
            and c['f']['f0'] is not None and c['f']['voiced_s'] >= 0.8]
    if len(cand) < 3:
        cand = [c for c in clips if c['f']['emb'] is not None and c['f']['f0'] is not None and c['f']['voiced_s'] >= 0.4]
    if not cand:
        return []
    m = unit(np.mean([project(c['f']['emb']) for c in cand], axis=0))
    med = np.median([c['f']['f0'] for c in cand])
    sd = np.std([c['f']['f0'] for c in cand]) + 1.0
    score = [(project(c['f']['emb']) @ m) - 0.05 * abs(c['f']['f0'] - med) / sd for c in cand]
    order = np.argsort(score)[::-1]
    return [cand[i]['key'] for i in order[:k]]


def cmd_build(args):
    """Refs (a sheet's own list, else picked) -> per-domain fingerprints."""
    refs_only = '--refs-only' in args
    repick = '--repick' in args
    only = [a for a in args if not a.startswith('--')]
    S = load_sheets()
    inv = inventory()
    by = {}
    for c in inv:
        by.setdefault(c['sheet'], []).append(c)
    keyed = {c['key']: c for c in inv}
    for sid, sh in S['sheets'].items():
        if only and sid not in only:
            continue
        clips = by.get(sid, [])
        if not clips:
            continue
        featurise(clips, sid + ' ')
        if repick or not sh.get('refs'):
            # per domain: up to 5 refs in the domain with most clips, 3 in each other domain
            doms = {}
            for c in clips:
                doms.setdefault(c['domain'], []).append(c)
            main = max(doms, key=lambda d: sum(1 for c in doms[d] if not c.get('short')))
            refs = pick_refs(doms[main], 5)
            for d, cl in doms.items():
                if d != main:
                    refs += pick_refs(cl, 3)
            sh['refs'] = refs
        if refs_only:
            continue
        fp = {}
        for d in ('radio', 'clean', 'pa'):
            rc = [keyed[k] for k in sh['refs'] if k in keyed and keyed[k]['domain'] == d]
            fs = [c['f'] if 'f' in c else clip_features(c) for c in rc]
            if fs:
                fp[d] = print_of(fs, [c['tier'] for c in rc], S['tiers'].get('tier_offset'))
        if fp:
            fp['main'] = max((d for d in fp), key=lambda d: fp[d]['n'])
            for d, p in fp.items():
                if isinstance(p, dict) and 'f0' in p:
                    p['tiers'] = tier_stats([c for c in clips if c['domain'] == d], p['f0'])
            sh['fingerprint'] = fp
        missing = [k for k in sh['refs'] if k not in keyed]
        if missing:
            print('  %s: refs not shipped: %s' % (sid, missing))
        print('%-14s %-26s refs %d  %s' % (sid, sh.get('voice'), len(sh['refs']),
              '  '.join('%s f0 %.1f (%.0f Hz) sd %.1f simref %.2f' % (d, p.get('f0', 0), p.get('f0_hz', 0), p.get('f0_sd', 0), p.get('sim_refs', 0))
                        for d, p in fp.items() if isinstance(p, dict))))
    save_cache()
    save_sheets(S)


def half(key):
    return int(hashlib.md5(key.encode()).hexdigest(), 16) % 2


def cmd_train(args):
    """The LDA over ECAPA embeddings: classes = ElevenLabs voices, data = the accepted full lines of the FIT
    half (half(key) == 0: calibrate measures on the other half). -> tools/voice/voiceprint_lda.npz"""
    S = load_sheets()
    inv = featurise(inventory())
    X, y = [], []
    for c in inv:
        if c.get('short') or c['f']['emb'] is None or half(c['key']) != 0:
            continue
        X.append(unit(c['f']['emb']))
        y.append(S['sheets'][c['sheet']]['voice'])
    X = np.array(X)
    y = np.array(y)
    cls = sorted(set(y))
    mu = X.mean(axis=0)
    Sw = np.zeros((X.shape[1],) * 2)
    Sb = np.zeros_like(Sw)
    for cl in cls:
        Z = X[y == cl]
        m = Z.mean(axis=0)
        Sw += (Z - m).T @ (Z - m)
        Sb += len(Z) * np.outer(m - mu, m - mu)
    Sw /= len(X)
    Sb /= len(X)
    Sw += 1e-2 * np.eye(len(Sw)) * np.trace(Sw) / len(Sw)
    Li = np.linalg.inv(np.linalg.cholesky(Sw))
    w, U = np.linalg.eigh(Li @ Sb @ Li.T)
    dims = min(64, len(cls) - 1)
    P = Li.T @ U[:, np.argsort(w)[::-1][:dims]]
    np.savez(LDA_PATH, mu=mu.astype(np.float32), P=P.astype(np.float32))
    global _LDA
    _LDA = None
    # held-out: is the clip's own voice the nearest voice centroid?
    cent = {cl: unit(np.mean([project(e) for e in X[y == cl]], axis=0)) for cl in cls}
    C = np.array([cent[cl] for cl in cls])
    ok = {t: [0, 0] for t in TIERS}
    for c in inv:
        if c.get('short') or c['f']['emb'] is None or half(c['key']) != 1:
            continue
        v = S['sheets'][c['sheet']]['voice']
        if v not in cent:
            continue
        ok[c['tier']][0] += cls[int(np.argmax(C @ project(c['f']['emb'])))] == v
        ok[c['tier']][1] += 1
    print('LDA: %d voices, %d fit clips, %d dims; held-out nearest-voice: %s' % (
        len(cls), len(X), dims, ', '.join('%s %d%%' % (t, 100 * a / max(n, 1)) for t, (a, n) in ok.items())))


def scored(S, inv):
    rows = []
    for c in inv:
        sh = S['sheets'].get(c['sheet'])
        if not sh or not sh.get('fingerprint'):
            continue
        r = judge(S, c['sheet'], c['tier'], c['domain'], c['f'], c.get('short', False))
        r.update(key=c['key'], line=c.get('line'), short=bool(c.get('short')), ref=c['key'] in sh.get('refs', []))
        rows.append(r)
    return rows


def cmd_calibrate(args):
    """Per tier: the pitch deviation and embedding similarity of the accepted (shipped) full-line takes
    of every sheet vs its own print. Thresholds are set at the 99th / 1st percentile, then the
    false-positive rate is measured on the HELD-OUT half (odd/even split by key hash) and on short clips."""
    S = load_sheets()
    inv = featurise(inventory())
    T = S['tiers']
    # the per-sheet tier bands from the FIT half only (the held-out half must not shape its own bands)
    apply_tier_stats(S, inv, lambda c: half(c['key']) == 0)
    # loosen everything, then score: raw distances
    saved = {k: dict(T[k]) for k in ('f0_up', 'f0_down', 'sim_floor', 'f0_min_w')}
    for t in TIERS:
        T['f0_up'][t] = T['f0_down'][t] = T['f0_min_w'][t] = 99
        T['sim_floor'][t] = -1
    rows = [r for r in scored(S, inv) if not r['ref']]
    full = [r for r in rows if not r['short']]
    fit = [r for r in full if half(r['key']) == 0]
    test = [r for r in full if half(r['key']) == 1]
    new = {'f0_up': {}, 'f0_down': {}, 'sim_floor': {}}
    q = float(T.get('calib_quantile', 0.99))
    for t in TIERS:
        rs = [r for r in fit if r['tier'] == t and r.get('d_glob') is not None]
        ss = [r['ident'] for r in fit if r['tier'] == t and r.get('ident') is not None]
        if len(rs) < 20:
            new['f0_up'][t], new['f0_down'][t], new['sim_floor'][t] = saved['f0_up'][t], saved['f0_down'][t], saved['sim_floor'][t]
            continue
        d = np.array([r['d_glob'] for r in rs])
        new['f0_up'][t] = round(float(max(np.quantile(d, q), 2.0)) + 0.5, 1)
        new['f0_down'][t] = round(float(max(-np.quantile(d, 1 - q), 2.0)) + 0.5, 1)
        new['sim_floor'][t] = round(float(np.quantile(ss, 1 - q)) - 0.01, 3)
        print('%-7s n=%4d  pitch dev p1 %+.1f p50 %+.1f p99 %+.1f st | identity p1 %.3f p50 %.3f' % (
            t, len(rs), np.quantile(d, 0.01), np.median(d), np.quantile(d, 0.99), np.quantile(ss, 0.01), np.median(ss)))
    # monotone leeway: an extreme tier never tighter than a calmer one
    for i in range(1, len(TIERS)):
        a, b = TIERS[i - 1], TIERS[i]
        new['f0_up'][b] = max(new['f0_up'][b], new['f0_up'][a])
        new['f0_down'][b] = max(new['f0_down'][b], new['f0_down'][a])
        new['sim_floor'][b] = min(new['sim_floor'][b], new['sim_floor'][a])
    for k in new:
        T[k] = new[k]
    T['f0_min_w'] = saved['f0_min_w']
    # k for the per-sheet bands: the 99th percentile, over the fit half, of how many spreads each accepted
    # take sits from its sheet's tier centre (takes inside the minimum width need no k)
    need = []
    for c in inv:
        if c.get('short') or half(c['key']) != 0 or c['f']['f0'] is None or c['key'] in S['sheets'][c['sheet']].get('refs', []):
            continue
        p, _ = domain_print(S['sheets'][c['sheet']], c['domain'])
        ts = ((p or {}).get('tiers') or {}).get(c['tier'])
        if not ts or ts[2] < T.get('tier_min_n', 8):
            continue
        off = abs(c['f']['f0'] - p['f0'] - ts[0])
        need.append((c['tier'], 0 if off <= T['f0_min_w'][c['tier']] else off / max(ts[1], T.get('spread_floor', 0), 0.3)))
    T['f0_k'] = {t: round(float(np.quantile([n for tt, n in need if tt == t] or [3.0], q)) + 0.1, 2) for t in TIERS}
    for i in range(1, len(TIERS)):
        T['f0_k'][TIERS[i]] = max(T['f0_k'][TIERS[i]], T['f0_k'][TIERS[i - 1]])
    print('per-sheet band k (spreads) %s (%d fit takes)' % (T['f0_k'], len(need)))
    # short clips (callsigns, names: under a second, so a noisier embedding and pitch): their own extra
    # leeway, from the fit half's short clips at the same quantile
    shs = [r for r in rows if r['short'] and half(r['key']) == 0]
    gap_sim = [new['sim_floor'][r['tier']] - r['ident'] for r in shs if r.get('ident') is not None]
    T['short_sim'] = round(max(0.0, float(np.quantile(gap_sim, q))) + 0.01, 2) if gap_sim else T.get('short_sim', 0.05)
    print('short clips: identity floor lowered by %.2f' % T['short_sim'])
    rows = [r for r in scored(S, inv) if not r['ref']]
    test_keys = {r['key'] for r in test}
    tr = [r for r in rows if r['key'] in test_keys]
    sh = [r for r in rows if r['short']]
    fp = lambda rs: (sum(1 for r in rs if r['ok'] is False), len(rs))
    a, n = fp(tr)
    b, m = fp(sh)
    c, k = fp(rows)
    T['calibration'] = {
        'quantile': q, 'fit_clips': len(fit),
        'fp_heldout': '%d/%d (%.1f%%)' % (a, n, 100 * a / max(n, 1)),
        'fp_short_clips': '%d/%d (%.1f%%)' % (b, m, 100 * b / max(m, 1)),
        'fp_all_shipped': '%d/%d (%.1f%%)' % (c, k, 100 * c / max(k, 1)),
        'per_tier_heldout': {t: '%d/%d' % fp([r for r in tr if r['tier'] == t]) for t in TIERS},
    }
    # does it catch anything? The same accepted full lines judged against the WRONG sheet:
    #  - impostor: the different-voice sheet nearest in pitch (the hardest other voice to tell apart);
    #  - sibling: a sheet on the SAME ElevenLabs voice (another character's performance), when the two prints
    #    are >= sibling_min_gap st apart (closer siblings are the same register: nothing to slip into).
    sheets = {k: v for k, v in S['sheets'].items() if v.get('fingerprint')}
    main = {k: domain_print(v, 'radio')[0] for k, v in sheets.items()}
    imp_n = imp_ok = sib_n = sib_ok = rnd_n = rnd_ok = 0
    sib_pairs = {}
    gap_acc = {}
    rng = np.random.default_rng(3)
    for c in inv:
        if c.get('short') or c['sheet'] not in sheets or c['f']['f0'] is None or c['domain'] != 'radio':
            continue
        own = sheets[c['sheet']]
        p0 = main[c['sheet']]
        if not p0 or 'f0' not in p0:
            continue
        others = [k for k in sheets if sheets[k]['voice'] != own['voice'] and main[k] and 'f0' in main[k]]
        if others:
            k = min(others, key=lambda k: abs(main[k].get('f0_calm', main[k]['f0']) - p0.get('f0_calm', p0['f0'])))
            r = judge(S, k, c['tier'], 'radio', c['f'])
            imp_n += 1
            imp_ok += bool(r['ok'])
            k = others[int(rng.integers(len(others)))]
            r = judge(S, k, c['tier'], 'radio', c['f'])
            rnd_n += 1
            rnd_ok += bool(r['ok'])
        for k in siblings(S, c['sheet']):
            if main[k] and 'f0' in main[k] and abs(main[k].get('f0_calm', main[k]['f0']) - p0.get('f0_calm', p0['f0'])) >= T.get('sibling_min_gap', 3.0) and c['tier'] in ('calm', 'urgent'):
                r = judge(S, k, c['tier'], 'radio', c['f'])
                sib_n += 1
                sib_ok += bool(r['ok'])
                g = abs(main[k].get('f0_calm', main[k]['f0']) - p0.get('f0_calm', p0['f0']))
                gb = '3-5 st' if g < 5 else '5-8 st' if g < 8 else '8+ st'
                gap_acc.setdefault(gb, [0, 0])
                gap_acc[gb][0] += bool(r['ok'])
                gap_acc[gb][1] += 1
                key = '%s->%s' % (c['sheet'], k)
                sib_pairs.setdefault(key, [0, 0])
                sib_pairs[key][0] += bool(r['ok'])
                sib_pairs[key][1] += 1
    T['calibration']['impostor_accepted'] = '%d/%d (%.1f%%)' % (imp_ok, imp_n, 100 * imp_ok / max(imp_n, 1))
    T['calibration']['random_other_voice_accepted'] = '%d/%d (%.1f%%)' % (rnd_ok, rnd_n, 100 * rnd_ok / max(rnd_n, 1))
    T['calibration']['sibling_accepted'] = '%d/%d (%.1f%%)' % (sib_ok, sib_n, 100 * sib_ok / max(sib_n, 1))
    T['calibration']['sibling_accepted_by_gap'] = {g: '%d/%d' % tuple(v) for g, v in sorted(gap_acc.items())}
    T['calibration']['sibling_pairs'] = {k: '%d/%d' % tuple(v) for k, v in sorted(sib_pairs.items())}
    print(json.dumps(T['calibration'], indent=1))
    print('thresholds', json.dumps(new))
    apply_tier_stats(S, inv)  # the shipped bands: from every accepted take
    save_sheets(S)


def check_files(S, sid, tier, domain, files, short=False):
    out = []
    for p in files:
        sr, x = read_wav(p)
        f = features(sr, x)
        r = judge(S, sid, tier, domain, f, short)
        r['file'] = p
        out.append(r)
    return out


def cmd_check(args):
    sid, tier, domain = args[:3]
    S = load_sheets()
    for r in check_files(S, sid, tier, domain, args[3:]):
        print(json.dumps(r, ensure_ascii=False))


def cmd_serve(args):
    """JSON lines on stdin: {"id", "sheet", "tier", "domain", "file", "short"?} -> one JSON line each."""
    S = load_sheets()
    encoder()
    print(json.dumps({'ready': True}), flush=True)
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            q = json.loads(line)
            if q.get('reload'):
                S = load_sheets()
                print(json.dumps({'id': q.get('id'), 'reloaded': True}), flush=True)
                continue
            r = check_files(S, q['sheet'], q['tier'], q.get('domain', 'radio'), [q['file']], q.get('short', False))[0]
            r['id'] = q.get('id')
        except Exception as e:  # never kill the generator over a check
            r = {'id': q.get('id') if isinstance(q, dict) else None, 'ok': None, 'why': ['check error: %s' % e]}
        print(json.dumps(r, ensure_ascii=False), flush=True)


def cmd_separation(args):
    """Sheets that share one ElevenLabs voice: how far apart their prints are (pitch, embedding), and
    how many of each one's accepted takes the other's sheet would wrongly accept."""
    S = load_sheets()
    by_voice = {}
    for sid, sh in S['sheets'].items():
        if sh.get('fingerprint'):
            by_voice.setdefault(sh['voice'], []).append(sid)
    out = []
    for v, ids in sorted(by_voice.items()):
        if len(ids) < 2:
            continue
        for i in range(len(ids)):
            for j in range(i + 1, len(ids)):
                a, b = S['sheets'][ids[i]], S['sheets'][ids[j]]
                pa, _ = domain_print(a, 'radio')
                pb, _ = domain_print(b, 'radio')
                if not pa or not pb or 'f0' not in pa or 'f0' not in pb:
                    continue
                sim = float(unit(unb64(pa['emb'])) @ unit(unb64(pb['emb']))) if 'emb' in pa and 'emb' in pb else None
                out.append((v, ids[i], ids[j], pb['f0'] - pa['f0'], sim))
    for v, a, b, d, s in out:
        tag = 'distinct pitch' if abs(d) >= S['tiers'].get('sibling_min_gap', 3.0) else 'same register'
        print('%-22s %-10s vs %-12s pitch %+.1f st  emb %.3f  %s' % (v, a, b, d, s if s is not None else -1, tag))
    return out


CSV_COLS = ['clip', 'sheet', 'character', 'voice', 'tier', 'domain', 'short', 'ref', 'f0_hz', 'dev_st', 'band_lo_hz', 'band_hi_hz', 'band',
            'sim', 'identity', 'identity_floor', 'severity', 'ok', 'why']


def csv_row(S, r):
    sh = S['sheets'][r['sheet']]
    b = r.get('band') or [None, None]
    return [r['key'], r['sheet'], sh.get('character'), sh.get('voice'), r['tier'], r['domain'], int(r['short']), int(r['ref']),
            '' if r['f0'] is None else round(hz(r['f0'])), '' if r.get('d_st') is None else r['d_st'],
            '' if b[0] is None else round(hz(b[0])), '' if b[1] is None else round(hz(b[1])), r.get('band_kind', ''),
            '' if r.get('sim') is None else r['sim'], '' if r.get('ident') is None else r['ident'], r.get('floor', ''),
            round(severity(S, r), 2), {True: 'PASS', False: 'FAIL', None: '?'}[r['ok']], '; '.join(r['why'])]


def cmd_audit(args):
    """Every shipped clip vs its sheet. docs/voice_audit.csv: the outliers (FAIL); docs/voice_audit.md: the
    summary; .voiceprint_cache/voice_audit_all.csv: every clip. Nothing is re-recorded."""
    S = load_sheets()
    inv = featurise(inventory())
    rows = scored(S, inv)
    for path, keep in ((os.path.join(ROOT, 'docs/voice_audit.csv'), lambda r: r['ok'] is False),
                       (os.path.join(os.path.dirname(CACHE_PATH), 'voice_audit_all.csv'), lambda r: True)):
        with open(path, 'w', encoding='utf-8', newline='') as f:
            w = csv.writer(f)
            w.writerow(CSV_COLS)
            for r in sorted((r for r in rows if keep(r)), key=lambda r: (-severity(S, r), r['key'])):
                w.writerow(csv_row(S, r))
    write_audit_md(S, rows)


def severity(S, r):
    """How far outside the limits (0 = on the edge): semitones outside the pitch band + identity shortfall x 20
    (+1 for a take nearer a sibling performance)."""
    s = 0.0
    if r.get('band') and r.get('f0') is not None:
        s += max(0, r['band'][0] - r['f0'], r['f0'] - r['band'][1])
    if r.get('ident') is not None and r.get('floor') is not None:
        s += max(0, r['floor'] - r['ident']) * 20
    if r.get('nearer'):
        s += 1
    return s


def write_audit_md(S, rows):
    from collections import defaultdict
    T = S['tiers']
    fails = [r for r in rows if r['ok'] is False]
    full_fail = [r for r in fails if not r['short']]
    tot = defaultdict(int)
    per = defaultdict(list)
    for r in rows:
        tot[r['sheet']] += 1
    for r in fails:
        per[r['sheet']].append(r)
    # a line that fails for several voices is its TAGS / tier (the script asks for another register), not drift
    by_line = defaultdict(list)
    for r in full_fail:
        if r['key'].startswith('pilots/'):
            by_line[r['key'].split('/')[-1]].append(r)
    systemic = {k: v for k, v in by_line.items() if len(v) >= 3}
    sys_keys = {r['key'] for v in systemic.values() for r in v}
    drift = [r for r in full_fail if r['key'] not in sys_keys]
    cal = T.get('calibration', {})
    hzr = lambda r: '' if r['f0'] is None else '%d' % round(hz(r['f0']))
    L = ['# Voice audit (generated by `tools/voice/voiceprint.py audit`)', '',
         "Every shipped clip checked against its character's voice sheet (data/voice_sheets.json, docs/voice_consistency.md). "
         'Nothing was re-recorded. The outliers with their scores: docs/voice_audit.csv (worst first).', '',
         '## Summary', '',
         '- **Clips checked: %d**: %d full lines and %d short callsign / name clips (audio/radio, bodies, cs, briefings, PA, every pilot bank).'
         % (len(rows), sum(1 for r in rows if not r['short']), sum(1 for r in rows if r['short'])),
         '- **Outliers: %d**: %d full lines and %d short clips, across %d of %d sheets.' % (len(fails), len(full_fail), len(fails) - len(full_fail), len(per), len(tot)),
         '  - %d of the full-line outliers are **%d bark lines that fail for 3+ pool voices**: the line\'s tags put it in one tier while every '
         'voice acts it in another, so they are a script / tier issue, not drift (below).' % (len(sys_keys), len(systemic)),
         '  - That leaves **%d full lines** that look like a voice or performance slip.' % len(drift),
         '- **False positives on accepted clips** (thresholds fitted on one half, measured on the other): **%s** of full lines; short clips %s; '
         'everything shipped %s.' % (cal.get('fp_heldout'), cal.get('fp_short_clips'), cal.get('fp_all_shipped')),
         '- **What it catches** (accepted full lines judged against the WRONG sheet): another voice nearest in pitch is accepted %s, '
         'a random other voice %s. Another performance of the SAME voice: accepted %s.'
         % (cal.get('impostor_accepted'), cal.get('random_other_voice_accepted'),
            ', '.join('%s when the two are %s apart' % (v, g) for g, v in (cal.get('sibling_accepted_by_gap') or {}).items()) or '-'),
         '', '## Thresholds', '',
         '- **Pitch, per sheet** (a tier with %d+ accepted takes): its median offset from the print, +- max(min width, k x the takes\' spread), '
         'k = %s; min width %s st; short clips +%.1f st.' % (T.get('tier_min_n', 8), T.get('f0_k'), T.get('f0_min_w'), T.get('short_f0', 0)),
         '- **Pitch, fallback** (fewer takes at that tier): from the print\'s median, ' +
         ', '.join('%s -%.1f / +%.1f st' % (t, T['f0_down'][t], T['f0_up'][t]) for t in TIERS) + '.',
         '- **Identity** (similarity to the print minus the best similarity to any other voice\'s print) at least ' +
         ', '.join('%s %.2f' % (t, T['sim_floor'][t]) for t in TIERS) + '; short clips %.2f lower.' % T.get('short_sim', 0),
         '- **Sibling slip** (calm / urgent): a take clearly nearer another character\'s pitch centre on the same voice (3+ st apart) fails.',
         '', '## Worst full-line outliers (voice / performance slips)', '',
         '| clip | sheet | character | tier | F0 Hz | identity | why |', '|---|---|---|---|---|---|---|']
    for r in sorted(drift, key=lambda r: -severity(S, r))[:40]:
        L.append('| %s | %s | %s | %s | %s | %s | %s |' % (r['key'], r['sheet'], S['sheets'][r['sheet']].get('character'), r['tier'], hzr(r),
                                                       '' if r.get('ident') is None else '%.2f' % r['ident'], '; '.join(r['why'])))
    L += ['', '## Lines that fail for many voices (tags / tier, not drift)', '', '| bark clip | voices | median F0 offset st | tier |', '|---|---|---|---|']
    for k, v in sorted(systemic.items(), key=lambda kv: -len(kv[1])):
        L.append('| %s | %d | %+.1f | %s |' % (k, len(v), float(np.median([r['d_st'] for r in v if r.get('d_st') is not None] or [0])), v[0]['tier']))
    L += ['', '## Per sheet', '', '| sheet | character | voice | clips | outliers | full lines | worst |', '|---|---|---|---|---|---|---|']
    for sid in sorted(tot, key=lambda s: -len(per.get(s, []))):
        if not per.get(sid):
            continue
        sh = S['sheets'][sid]
        w = sorted(per[sid], key=lambda r: -severity(S, r))[:3]
        L.append('| %s | %s | %s | %d | %d | %d | %s |' % (sid, sh.get('character'), sh.get('voice'), tot[sid], len(per[sid]),
                                                      sum(1 for r in per[sid] if not r['short']), ', '.join(r['key'].split('/')[-1] for r in w)))
    clean = sorted(s for s in tot if not per.get(s))
    L += ['', 'No outliers: %s.' % (', '.join(clean) or '-'), '']
    with open(os.path.join(ROOT, 'docs/voice_audit.md'), 'w', encoding='utf-8', newline='\n') as f:
        f.write('\n'.join(L))
    print('\n'.join(L[5:12]))


if __name__ == '__main__':
    cmd, *rest = sys.argv[1:] or ['inventory']
    {'train': cmd_train, 'features': lambda a: featurise(inventory()), 'reformat': lambda a: save_sheets(load_sheets()), 'inventory': cmd_inventory, 'build': cmd_build, 'calibrate': cmd_calibrate, 'check': cmd_check, 'serve': cmd_serve,
     'audit': cmd_audit, 'separation': cmd_separation}[cmd](rest)
