# -*- coding: utf-8 -*-
"""CP's last words before the relay dies (bm_cp_last): the take says 必ず帰ってこい, and is cut inside 帰って with a burst of static.
Run once on a fresh take (tools/voice/lines.mjs --force bm_cp_last):  python tools/sortie/marrow_cut.py <seconds into the clip>"""
import sys, wave
import numpy as np
F = "audio/radio/bm_cp_last.wav"
w = wave.open(F); r = w.getframerate(); ch = w.getnchannels(); assert w.getsampwidth() == 2
x = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(float).reshape(-1, ch); w.close()
n = int(float(sys.argv[1]) * r); x = x[:n]
fade = int(0.006 * r); x[-fade:] *= np.linspace(1, 0, fade)[:, None]
level = np.sqrt((x[np.abs(x[:, 0]) > 300] ** 2).mean())
k = int(0.75 * r); s = np.random.default_rng(5).normal(0, 1, k); s = s - np.convolve(s, np.ones(6) / 6, "same")
t = np.arange(k) / r; crack = np.where(np.random.default_rng(6).random(k // 200 + 1).repeat(200)[:k] > 0.35, 1.0, 0.25)
s *= level * 0.75 * np.exp(-t * 3.2) * crack
y = np.vstack([x, np.repeat(s[:, None], ch, 1)]).clip(-32000, 32000).astype("<i2")
w = wave.open(F, "wb"); w.setnchannels(ch); w.setsampwidth(2); w.setframerate(r); w.writeframes(y.tobytes()); w.close()
print("%.2f s" % (len(y) / r))
