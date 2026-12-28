"""The Reaver's sounds (scripts/reaver.gd, THE SOUNDS): takes from sound-inbox/sfx_gen (tools/sfx_gen.mjs "rvc_*", ElevenLabs),
layered, cut to start at once and levelled into audio/sfx/reaver_*.mp3.   python tools/reaver_sfx.py [out folder]
The Developer 2026-12-23: "something between "biological construct", menacing and deadly". One voice (the "tell" takes, a horn growl in
a bone chest) lies under its strike, grab and hurt, so they're one creature. Its death has no voice (the Developer: "a bit loud
and weird"): shell cracking and settling, well under the rest.
The coil is made to swell and to stop dead at COIL s, just as the dash goes (Reaver.COIL_T).
"""
import os, subprocess, sys
import numpy as np
SR, COIL = 44100, 0.88
OUT = sys.argv[1] if len(sys.argv) > 1 else 'audio/sfx'
LOOPS = ('air', 'breath')
# sound: (its loudest 50 ms as heard (_ear), dB; drive; [each take: its layers (take, dB, speed, s in)])
PICK = {
    'burst': (-12, 1.6, [[('burstvc', 0, 1, 0)], [('burstxvc', 0, 1, 0), ('bursta', -4, 1, 0)], [('burstvc', 0, .88, 0), ('burstxvc', -5, 1.1, 0)], [('burstxvc', 0, .9, 0), ('bursta', -3, .9, 0)]]),
    'coil': (-11, 1.4, [[('coilvc', 0, .92, 0), ('coilxvd', -6, .8, 0)], [('coilvc', 0, 1, 0), ('coilxvd', -5, .9, 0)]]),
    'pounce': (-9, 1.8, [[('pouncexve', 0, 1, 0), ('tellvc', -5, 1.15, 0)], [('pouncexve', 0, .88, 0), ('pouncexvc', -4, 1, 0), ('tellve', -8, .9, 0)], [('pouncexvb', 0, 1, 0), ('tellvc', -6, .95, 0), ('pouncevc', -6, 1, 0)]]),
    'step': (-16, 1.4, [[('stepc', 0, 1, 0)], [('stepc', 0, .93, 0), ('stepa', -3, .95, 0)], [('stepc', 0, .88, 0), ('stepa', -4, 1, 0)], [('stepc', 0, 1.1, 0), ('stepa', -2, .9, 0)], [('stepc', 0, 1.04, 0), ('stepa', -3, .85, 0)]]),
    'tell': (-12, 1.5, [[('tellve', 0, .8, 0), ('tellxvb', -5, 1, 0)], [('tellve', 0, .86, 0), ('tellxvb', -4, .93, 0)], [('tellve', 0, .92, 0), ('tellxvb', -6, .85, 0)]]),
    'blade': (-12, 1.4, [[('bladevc', 0, .78, 0), ('bladea', -2, .82, 0)], [('bladevc', 0, .85, 0), ('bladea', -3, .9, 0)]]),
    'whip': (-12, 1.4, [[('whipxvd', 0, 1, 0), ('whipxa', -4, 1, 0)], [('whipxa', 0, 1, 0), ('whipvd', -4, 1, 0)]]),
    'grab': (-10, 1.6, [[('grabxa', 0, 1, 0), ('coilvc', -7, 1, .12)], [('grabxa', 0, .9, 0), ('coilvc', -6, .9, .15)]]),
    'hurt': (-11, 1.6, [[('tellvc', 0, 1.3, 0), ('hurtve', -2, 1, 0)], [('tellvc', 0, 1.12, 0), ('hurtve', 0, .9, 0), ('clasha', -9, .8, 0)]]),
    'tear': (-9, 1.6, [[('teara', 0, 1, 0), ('tearvd', -1, 1, 0)], [('tearvd', 0, .92, 0), ('teara', -3, .9, .08)]]),
    'death': (-15, 1.2, [[('deathyb', 0, .9, 0), ('deathya', -4, 1, .1)], [('deathya', 0, .92, 0), ('deathyb', -3, .84, .15)]]),
    'skid': (-15, 1.4, [[('skidve', 0, .9, 0), ('skidb', -4, 1, 0)], [('skidvd', 0, .95, 0), ('skida', -4, .9, 0)]]),
    'clash': (-10, 1.4, [[('clashve', 0, .85, 0), ('clasha', -2, .9, 0)], [('clashve', 0, .8, 0), ('clasha', -4, .95, 0)], [('clashve', 0, .9, 0), ('clasha', -4, 1, 0)], [('clashve', 0, .95, 0), ('clasha', -3, .85, 0)]]),
    'air': (-22, 3.2, [[('airb', 0, 1, 0), ('airc', -3, 1, 0), ('airxvd', -8, 1, 0), ('airxvc', -13, 1, 0)]]),
    'breath': (-21, 2.2, [[('breathxb', 0, 1, 0), ('breatha', -4, 1, 0)]])}


def read(t):
    r = subprocess.run(['ffmpeg', '-v', 'error', '-i', 'sound-inbox/sfx_gen/rvc_%s_1.mp3' % t, '-ac', '1', '-ar', str(SR), '-f', 'f32le', '-'], capture_output=True, check=True)
    return np.frombuffer(r.stdout, np.float32).astype(float)


def shape(a, lo, slope):  # (a low cut, in the round: a loop stays a loop)
    f = np.fft.rfftfreq(len(a), 1 / SR)
    return np.fft.irfft(np.fft.rfft(a) * (f / np.hypot(f, lo)) ** slope, len(a))


def ear(a):  # what a small speaker and an ear make of it: little under 120 Hz
    return shape(a, 120, 2)


def env(a, n=SR // 20):
    return np.array([np.sqrt((a[i:i + n] ** 2).mean()) for i in range(0, max(len(a) - n, 1), n // 4)])


def layer(t, speed, loop):
    a = shape(read(t), 38, 3)
    if loop:
        return a / np.sqrt((a ** 2).mean())
    on = np.nonzero(np.abs(a) > np.abs(a).max() * 0.12)[0]
    a = a[max(on[0] - SR // 200, 0):on[-1] + SR // 8]
    if speed != 1:
        a = np.interp(np.arange(0, len(a) - 1, speed), np.arange(len(a)), a)
    return a / env(a).max()


if __name__ == '__main__':
    for snd, (level, drive, takes) in PICK.items():
        loop = snd in LOOPS
        for k, layers in enumerate(takes, 1):
            got = [(layer(t, sp, loop) * 10 ** (db / 20), int(at * SR)) for t, db, sp, at in layers]
            a = np.zeros(min(len(x) for x, _ in got) if loop else max(len(x) + at for x, at in got))
            for x, at in got:
                x = x[:len(a) - at]
                a[at:at + len(x)] += x
            if snd == 'coil':
                a = np.interp(np.linspace(0, len(a) - 1, int(COIL * SR)), np.arange(len(a)), a)
                a = a / np.maximum(np.interp(np.arange(len(a)), np.arange(len(env(a))) * (SR // 80), env(a)), env(a).max() * .2)  # (even, then the swell)
                a = a * 10 ** (np.linspace(-20, 0, len(a)) / 20)
            a = np.tanh(a / env(a).max() * 0.35 * drive)  # (driven: its lows heard on a small speaker too)
            a = a * 10 ** (level / 20) / env(ear(a)).max()
            pk = np.abs(a).max()
            a = np.where(np.abs(a) > .6, np.sign(a) * (.6 + .36 * np.tanh((np.abs(a) - .6) / .36)), a)
            if not loop:
                f = SR // 100 if snd == 'coil' else SR // 20
                a[-f:] *= np.linspace(1, 0, f)
            subprocess.run(['ffmpeg', '-y', '-v', 'error', '-f', 'f32le', '-ar', str(SR), '-ac', '1', '-i', '-', '-b:a', '160k', os.path.join(OUT, 'reaver_%s_%d.mp3' % (snd, k))], input=a.astype(np.float32).tobytes(), check=True)
            print('%-7s %d  %.2f s  peak %.2f (%.2f before)  level %.1f' % (snd, k, len(a) / SR, np.abs(a).max(), pk, 20 * np.log10(env(ear(a)).max())))
