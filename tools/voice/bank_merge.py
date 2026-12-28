"""Merges two versions of the generated-pilot voice banks (audio/pilots/<voice>.wav + .json, 8 kHz 8-bit),
clip by clip, without re-encoding anything: every clip of the BASE version, plus (overriding) every clip of
the TOP version. Written to repair 1508483, which re-banked every pool voice from a cache holding only the
new sl_* takes and so dropped the rest of each bank (~440 clips -> 7).
  python tools/voice/bank_merge.py <base git rev> [<top git rev, default HEAD>] [voice ...]
"""
import json
import struct
import subprocess
import sys

ROOT = subprocess.run(['git', 'rev-parse', '--show-toplevel'], capture_output=True, text=True).stdout.strip()


def show(rev, path):
    r = subprocess.run(['git', 'show', f'{rev}:{path}'], capture_output=True, cwd=ROOT)
    return r.stdout if r.returncode == 0 else None


def clips(wav, js):
    idx = json.loads(js)['clips']
    d = wav.index(b'data', 12) + 8
    return {k: wav[d + a:d + a + n] for k, (a, n) in idx.items()}


def write(key, cl, rate=8000):
    pad = bytes([128]) * int(rate * 0.004)
    body = bytearray()
    index = {}
    for k in sorted(cl):
        index[k] = [len(body), len(cl[k])]
        body += cl[k] + pad
    h = b'RIFF' + struct.pack('<I', 36 + len(body)) + b'WAVEfmt ' + struct.pack('<IHHIIHH', 16, 1, 1, rate, rate, 1, 8) + b'data' + struct.pack('<I', len(body))
    open(f'{ROOT}/audio/pilots/{key}.wav', 'wb').write(h + bytes(body))
    open(f'{ROOT}/audio/pilots/{key}.json', 'w', newline='\n').write(json.dumps({'rate': rate, 'bits': 8, 'clips': index}, separators=(',', ':')))


def main():
    base = sys.argv[1]
    top = sys.argv[2] if len(sys.argv) > 2 else 'HEAD'
    keys = sys.argv[3:]
    if not keys:
        ls = subprocess.run(['git', 'ls-tree', '--name-only', top, 'audio/pilots/'], capture_output=True, text=True, cwd=ROOT).stdout.split()
        keys = [p.split('/')[-1][:-5] for p in ls if p.endswith('.json') and not p.endswith('_glue.json')]
    for k in keys:
        bw, bj = show(base, f'audio/pilots/{k}.wav'), show(base, f'audio/pilots/{k}.json')
        tw, tj = show(top, f'audio/pilots/{k}.wav'), show(top, f'audio/pilots/{k}.json')
        cl = clips(bw, bj) if bw and bj else {}
        n0 = len(cl)
        if tw and tj:
            cl.update(clips(tw, tj))
        write(k, cl)
        print(f'{k}: {n0} base + top -> {len(cl)} clips')


main()
