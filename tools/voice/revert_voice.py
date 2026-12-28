"""Voice revert archive (2026-10-20 re-record of the voice-audit outliers, docs/voice_consistency.md).

Every clip the re-record replaced was copied, before it was touched, into archive/voice_revert_2026-10-20/
under its own relative path. A pilot-bank clip (one slice of audio/pilots/<voice>.wav) is archived as its own
8 kHz 8-bit wav: archive/.../audio/pilots/<voice>/<clip>.wav. manifest.csv there lists every archived clip
with its old and new voiceprint scores and the new take's salt.

  python tools/voice/revert_voice.py list [--sheet 03]                    what is archived
  python tools/voice/revert_voice.py revert radio/st_s1_grappler          one line (audit key or file path)
  python tools/voice/revert_voice.py revert --sheet 03                    a character (a voice sheet id)
  python tools/voice/revert_voice.py revert --all                         everything
      --dry-run: only say what would be restored
  python tools/voice/revert_voice.py backup [--salt S] [--tool T] [--scores audit_all.csv] KEY...
      (archive the current takes before a re-record; a clip already archived keeps its ORIGINAL take)
  python tools/voice/revert_voice.py scores [--scores audit_all.csv]      fill the new_* columns (after an audit)

Keys are the voice audit's (docs/voice_audit.csv "clip"): radio/<id>, body/<id>, cs/<file>, briefing/<id>,
pa/<id>, pilots/<voice>/<clip>. A revert first moves the take it replaces to archive/.../_replaced/ (not
committed), so a revert can itself be undone by hand. After a revert, re-import in Godot (--import, twice).
Plain python (stdlib only).
"""
import csv
import os
import shutil
import struct
import sys
import json
from datetime import datetime

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
ARCH = os.path.join(ROOT, 'archive', 'voice_revert_2026-10-20')
MANIFEST = os.path.join(ARCH, 'manifest.csv')
DEFAULT_SCORES = os.path.join(ROOT, '.voiceprint_cache', 'voice_audit_all.csv')
COLS = ['path', 'clip', 'sheet', 'character', 'tier',
        'old_f0_hz', 'old_identity', 'old_severity', 'old_ok', 'old_why',
        'new_f0_hz', 'new_identity', 'new_severity', 'new_ok', 'new_why',
        'salt', 'tool', 'archived']
BANK_PAD = 32  # pilotgen.mjs bankOne: 4 ms of silence at 8 kHz between clips


def rel_of(key):
    """audit key -> (file relpath, bank clip id or None)."""
    kind, _, rest = key.partition('/')
    if kind == 'pilots':
        voice, cid = rest.split('/', 1)
        return 'audio/pilots/%s.wav' % voice, cid
    base = {'radio': 'audio/radio', 'body': 'audio/radio/body', 'cs': 'audio/radio/cs',
            'briefing': 'audio/briefing', 'pa': 'audio/lounge/pa'}[kind]
    return '%s/%s.wav' % (base, rest), None


def key_of(arg):
    """Accepts an audit key or a file path (audio/radio/x.wav, audio/pilots/v.wav#clip)."""
    a = arg.strip().replace('\\', '/')
    if '#' in a:
        f, cid = a.split('#', 1)
        return 'pilots/%s/%s' % (os.path.basename(f)[:-4], cid)
    for pre, kind in (('audio/radio/body/', 'body'), ('audio/radio/cs/', 'cs'), ('audio/radio/', 'radio'),
                      ('audio/briefing/', 'briefing'), ('audio/lounge/pa/', 'pa')):
        if a.startswith(pre):
            return '%s/%s' % (kind, a[len(pre):].rsplit('.wav', 1)[0])
    return a


def manifest_path(key):
    rel, cid = rel_of(key)
    return '%s#%s' % (rel, cid) if cid else rel


def archive_file(key):
    rel, cid = rel_of(key)
    if cid:
        return os.path.join(ARCH, rel[:-4], cid + '.wav')
    return os.path.join(ARCH, rel)


def read_manifest():
    if not os.path.exists(MANIFEST):
        return []
    with open(MANIFEST, encoding='utf-8', newline='') as f:
        return list(csv.DictReader(f))


def write_manifest(rows):
    os.makedirs(ARCH, exist_ok=True)
    rows.sort(key=lambda r: (r['sheet'], r['clip']))
    with open(MANIFEST, 'w', encoding='utf-8', newline='') as f:
        w = csv.DictWriter(f, COLS)
        w.writeheader()
        for r in rows:
            w.writerow({c: r.get(c, '') for c in COLS})


def load_scores(path):
    if not os.path.exists(path):
        return {}
    with open(path, encoding='utf-8', newline='') as f:
        return {r['clip']: r for r in csv.DictReader(f)}


# ---- 8-bit pilot banks (pilotgen.mjs bankOne / readBank) ----

def read_bank(voice):
    wav = os.path.join(ROOT, 'audio/pilots', voice + '.wav')
    idx = json.load(open(os.path.join(ROOT, 'audio/pilots', voice + '.json'), encoding='utf-8'))
    buf = open(wav, 'rb').read()
    at, data, fmt = 12, None, None
    while at + 8 <= len(buf):
        cid, n = buf[at:at + 4], struct.unpack('<I', buf[at + 4:at + 8])[0]
        if cid == b'data':
            data = buf[at + 8:at + 8 + n]
        elif cid == b'fmt ':
            fmt = buf[at + 8:at + 8 + n]
        at += 8 + n + (n & 1)
    rate = struct.unpack('<I', fmt[4:8])[0]
    bits = struct.unpack('<H', fmt[14:16])[0]
    if data is None or bits != 8 or idx.get('bits') != 8 or rate != idx.get('rate'):
        raise SystemExit('bank %s: not an 8-bit bank; refusing to touch it' % voice)
    return {c: data[a:a + n] for c, (a, n) in idx['clips'].items()}, rate


def wav8(pcm, rate):
    return (b'RIFF' + struct.pack('<I', 36 + len(pcm)) + b'WAVEfmt ' + struct.pack('<IHHIIHH', 16, 1, 1, rate, rate, 1, 8)
            + b'data' + struct.pack('<I', len(pcm)) + pcm)


def read_wav8(path):
    buf = open(path, 'rb').read()
    at = 12
    while at + 8 <= len(buf):
        cid, n = buf[at:at + 4], struct.unpack('<I', buf[at + 4:at + 8])[0]
        if cid == b'data':
            return buf[at + 8:at + 8 + n]
        at += 8 + n + (n & 1)
    raise SystemExit('no data in %s' % path)


def write_bank(voice, clips, rate):
    """Repack exactly as pilotgen.mjs does: clips sorted by id, 4 ms of silence after each."""
    parts, index, at = [], {}, 0
    for cid in sorted(clips):
        b = clips[cid]
        index[cid] = [at, len(b)]
        parts += [b, bytes([128]) * BANK_PAD]
        at += len(b) + BANK_PAD
    with open(os.path.join(ROOT, 'audio/pilots', voice + '.wav'), 'wb') as f:
        f.write(wav8(b''.join(parts), rate))
    with open(os.path.join(ROOT, 'audio/pilots', voice + '.json'), 'w', encoding='utf-8', newline='') as f:
        f.write(json.dumps({'rate': rate, 'bits': 8, 'clips': index}, separators=(',', ':')))


# ---- commands ----

def opt(args, name, default=None):
    if name in args:
        i = args.index(name)
        v = args[i + 1]
        del args[i:i + 2]
        return v
    return default


def cmd_backup(args):
    salt = opt(args, '--salt', '')
    tool = opt(args, '--tool', '')
    scores = load_scores(opt(args, '--scores', DEFAULT_SCORES))
    rows = read_manifest()
    have = {r['clip']: r for r in rows}
    banks = {}
    n = 0
    for arg in args:
        key = key_of(arg)
        rel, cid = rel_of(key)
        if key in have:
            # already archived: the ORIGINAL take stays; this is just a newer salt
            if salt:
                have[key]['salt'] = salt
            if tool:
                have[key]['tool'] = tool
            continue
        dst = archive_file(key)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        if cid:
            voice = os.path.basename(rel)[:-4]
            if voice not in banks:
                banks[voice] = read_bank(voice)
            clips, rate = banks[voice]
            if cid not in clips:
                print('  not in bank: %s' % key)
                continue
            with open(dst, 'wb') as f:
                f.write(wav8(clips[cid], rate))
        else:
            src = os.path.join(ROOT, rel)
            if not os.path.exists(src):
                print('  no file: %s' % rel)
                continue
            shutil.copy2(src, dst)
        s = scores.get(key, {})
        r = {'path': manifest_path(key), 'clip': key, 'sheet': s.get('sheet', ''), 'character': s.get('character', ''),
             'tier': s.get('tier', ''), 'old_f0_hz': s.get('f0_hz', ''), 'old_identity': s.get('identity', ''),
             'old_severity': s.get('severity', ''), 'old_ok': s.get('ok', ''), 'old_why': s.get('why', ''),
             'salt': salt, 'tool': tool, 'archived': datetime.now().strftime('%Y-%m-%d %H:%M')}
        rows.append(r)
        have[key] = r
        n += 1
    write_manifest(rows)
    print('archived %d new clip(s); manifest: %d' % (n, len(rows)))


def cmd_scores(args):
    scores = load_scores(opt(args, '--scores', DEFAULT_SCORES))
    rows = read_manifest()
    for r in rows:
        s = scores.get(r['clip'])
        if s:
            r.update(new_f0_hz=s['f0_hz'], new_identity=s['identity'], new_severity=s['severity'], new_ok=s['ok'], new_why=s['why'])
    write_manifest(rows)
    print('scores filled for %d of %d' % (sum(1 for r in rows if scores.get(r['clip'])), len(rows)))


def pick(args):
    rows = read_manifest()
    sheet = opt(args, '--sheet')
    if '--all' in args:
        args.remove('--all')
        return rows
    if sheet:
        return [r for r in rows if r['sheet'] == sheet]
    want = {key_of(a) for a in args}
    got = [r for r in rows if r['clip'] in want]
    for k in want - {r['clip'] for r in got}:
        print('  not archived: %s' % k)
    return got


def cmd_list(args):
    for r in pick(args if args else ['--all']):
        print('%-48s %-14s old %s %s  new %s %s  salt %s' % (r['clip'], r['sheet'], r['old_ok'], r['old_severity'], r['new_ok'] or '-', r['new_severity'] or '-', r['salt'] or '-'))


def cmd_revert(args):
    dry = '--dry-run' in args
    if dry:
        args.remove('--dry-run')
    rows = pick(args)
    stamp = datetime.now().strftime('%Y%m%d_%H%M%S')
    banks = {}
    for r in rows:
        key = r['clip']
        rel, cid = rel_of(key)
        src = archive_file(key)
        print('%s %s' % ('would restore' if dry else 'restore', r['path']))
        if dry:
            continue
        keep = os.path.join(ARCH, '_replaced', stamp, os.path.relpath(src, ARCH))
        os.makedirs(os.path.dirname(keep), exist_ok=True)
        if cid:
            voice = os.path.basename(rel)[:-4]
            if voice not in banks:
                banks[voice] = read_bank(voice)
            clips, rate = banks[voice]
            if cid in clips:
                with open(keep, 'wb') as f:
                    f.write(wav8(clips[cid], rate))
            clips[cid] = read_wav8(src)
        else:
            dst = os.path.join(ROOT, rel)
            if os.path.exists(dst):
                shutil.copy2(dst, keep)
            shutil.copy2(src, dst)
    for voice, (clips, rate) in banks.items():
        write_bank(voice, clips, rate)
        print('  repacked audio/pilots/%s.wav' % voice)
    if rows and not dry:
        print('%d clip(s) restored; the replaced takes are in %s. Re-import in Godot (--import, twice).'
              % (len(rows), os.path.relpath(os.path.join(ARCH, '_replaced', stamp), ROOT)))


if __name__ == '__main__':
    cmd, *rest = sys.argv[1:] or ['list']
    {'backup': cmd_backup, 'scores': cmd_scores, 'list': cmd_list, 'revert': cmd_revert}[cmd](rest)
