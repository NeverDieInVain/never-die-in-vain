"""Tears the loudest moments of a radio take, as if the mic itself overloaded on a scream: a soft
saturation (tanh) that only bites where the envelope is near the top, blended in by how loud it is,
then renormalised. Light: the performance has to carry it (used on st_s5_kaede, FIREFLIES).

  python tools/voice/tear.py <in.wav> <out.wav> [drive=2.2] [knee_db=-7]
"""
import math
import struct
import sys
import wave

src, dst = sys.argv[1], sys.argv[2]
drive = float(sys.argv[3]) if len(sys.argv) > 3 else 2.2
knee = 10 ** ((float(sys.argv[4]) if len(sys.argv) > 4 else -7.0) / 20.0)
w = wave.open(src)
par = w.getparams()
n = w.getnframes()
a = [x / 32768.0 for x in struct.unpack('<%dh' % n, w.readframes(n))]
env = 0.0
out = []
for x in a:
    env = max(abs(x), env * 0.9993)  # ~60 ms release at 24 kHz
    k = min(max((env - knee) / max(1.0 - knee, 1e-6), 0.0), 1.0)
    sat = math.tanh(x * drive) / math.tanh(drive)
    out.append(x * (1.0 - k) + sat * k)
peak = max(abs(x) for x in out) or 1.0
o = wave.open(dst, 'wb')
o.setparams(par)
o.writeframes(struct.pack('<%dh' % len(out), *[int(max(-1.0, min(1.0, x * 0.95 / peak)) * 32767) for x in out]))
o.close()
print('torn', dst)
