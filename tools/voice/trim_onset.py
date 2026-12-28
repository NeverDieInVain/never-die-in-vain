# Trims a take so it opens AT its peak: drops everything before the first moment the voice is
# near full level (lead-in breaths, grunts, a stray word) and keeps at most --max seconds after
# it. For screams the game cuts off hard a second or two in (data/radio_lines_breach.json
# *_bite): only the opening is ever heard, so it has to be the scream.
#   python tools/voice/trim_onset.py [--max 4.0] [--level 0.45] [--skip 0.0] <file.wav> ...
# --skip drops that many seconds first (a lead-in that's as loud as the scream: QC by ear).
# 16-bit PCM WAV in, same format out (in place). Prints what it cut.
import array, sys, wave

args = sys.argv[1:]
MAX = 4.0
LEVEL = 0.45
SKIP = 0.0
while args and args[0].startswith("--"):
    flag = args.pop(0)
    if flag == "--max":
        MAX = float(args.pop(0))
    elif flag == "--level":
        LEVEL = float(args.pop(0))
    elif flag == "--skip":
        SKIP = float(args.pop(0))

for path in args:
    with wave.open(path, "rb") as w:
        params = w.getparams()
        raw = w.readframes(w.getnframes())
    assert params.sampwidth == 2, path + ": 16-bit only"
    a = array.array("h", raw)
    ch = params.nchannels
    rate = params.framerate
    a = a[int(SKIP * rate) * ch:]
    win = int(rate * 0.05) * ch
    rms = []
    for i in range(0, len(a) - win, win):
        s = 0
        for v in a[i:i + win]:
            s += v * v
        rms.append((s / win) ** 0.5)
    if not rms:
        continue
    peak = max(rms)
    start = next(i for i, r in enumerate(rms) if r >= peak * LEVEL)
    s0 = max(0, start * win - int(rate * 0.03) * ch)
    s1 = min(len(a), s0 + int(rate * MAX) * ch)
    out = a[s0:s1]
    with wave.open(path, "wb") as w:
        w.setparams(params)
        w.writeframes(out.tobytes())
    print("%s: cut %.2f s of lead-in, %.2f s kept" % (path, s0 / ch / rate, len(out) / ch / rate))
