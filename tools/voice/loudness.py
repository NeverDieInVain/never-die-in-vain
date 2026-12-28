import wave, sys, struct, math, glob
def stats(p):
    w = wave.open(p)
    n = w.getnframes(); sr = w.getframerate()
    a = struct.unpack('<%dh' % (n * w.getnchannels()), w.readframes(n))
    a = [x / 32768.0 for x in a]
    peak = max(abs(x) for x in a)
    rms = math.sqrt(sum(x * x for x in a) / len(a))
    win = sr // 2
    best = 0
    for i in range(0, len(a) - win, win // 4):
        r = math.sqrt(sum(x * x for x in a[i:i + win]) / win)
        best = max(best, r)
    # loud fraction: share of 50 ms windows above -12 dBFS rms
    w50 = sr // 20; loud = 0; tot = 0
    for i in range(0, len(a) - w50, w50):
        r = math.sqrt(sum(x * x for x in a[i:i + w50]) / w50); tot += 1
        if r > 0.25: loud += 1
    return "%-60s %5.2fs peak %.2f rms %5.1f dB  loudest0.5s %5.1f dB  loud%% %3.0f" % (p[-60:], n / sr, peak, 20 * math.log10(rms + 1e-9), 20 * math.log10(best + 1e-9), 100.0 * loud / max(tot, 1))
for pat in sys.argv[1:]:
    for p in sorted(glob.glob(pat)):
        print(stats(p))
