"""The pilot's on-foot footsteps, sliced out of ElevenLabs step sequences (tools/sfx_gen.mjs,
sound-inbox/sfx_gen/fstep_<gait>_<surface>_<k>.mp3: one soldier in light boots with a little
suit/gear rattle, walking or running on dirt, grass or asphalt).

Each sequence is split at its footfall onsets (an RMS envelope, peaks a gait's minimum gap apart);
the clearest single steps (no neighbour bleeding in, a strong attack) are kept, trimmed with a
short lead-in and a fade, and levelled to the same peak so the game sets the loudness:
  audio/sfx/foot_<surface>_<n>.ogg      walking (n = 1..6)
  audio/sfx/footrun_<surface>_<n>.ogg   running
Mono 44.1 kHz Ogg Vorbis. Run from the repo root:  python tools/sfx_footsteps.py
"""
import glob
import subprocess

import numpy as np

SRC = "sound-inbox/sfx_gen"
OUT = "audio/sfx"
SR = 44100
KEEP = 6
# gait: (min gap between footfalls s, longest slice s, fade s)
GAIT = {"walk": (0.30, 0.42, 0.10), "run": (0.20, 0.26, 0.08)}
PEAK_DB = -1.0  # (no take louder than this)
BODY_DB = -15.0  # the RMS of a step's first 0.2 s: every take as loud as the others
SECOND_DB = -7.0  # a second hit later in the slice this close to the first: two steps, dropped


def load(path: str) -> np.ndarray:
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()


def onsets(x: np.ndarray, gap: float) -> list:
    hop = int(0.005 * SR)
    win = int(0.012 * SR)
    n = (len(x) - win) // hop
    env = np.array([np.sqrt(np.mean(x[i * hop:i * hop + win] ** 2)) for i in range(n)])
    flux = np.maximum(np.diff(env, prepend=env[0]), 0.0)
    thr = max(np.percentile(flux, 90) * 1.5, flux.max() * 0.12)
    out = []
    g = int(gap / 0.005)
    i = 0
    while i < n:
        if flux[i] > thr:
            j = i + int(np.argmax(flux[i:i + g // 2]))  # the steepest rise near here
            out.append((j * hop, float(env[j:j + 20].max())))
            i = j + g
        else:
            i += 1
    return out


def write(seg: np.ndarray, dst: str) -> None:
    body = np.sqrt(np.mean(seg[:int(0.2 * SR)] ** 2))
    seg = seg * min(10 ** (BODY_DB / 20.0) / max(body, 1e-6), 10 ** (PEAK_DB / 20.0) / max(np.abs(seg).max(), 1e-6))
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "5", dst], input=seg.astype(np.float32).tobytes(), check=True)


for gait, (gap, longest, fade) in GAIT.items():
    for surface in ["dirt", "grass", "asphalt"]:
        cands = []
        for path in sorted(glob.glob("%s/fstep_%s_%s_*.mp3" % (SRC, gait, surface))):
            x = load(path)
            ons = onsets(x, gap)
            for k, (s, strength) in enumerate(ons):
                a = max(s - int(0.015 * SR), 0)
                nxt = ons[k + 1][0] if k + 1 < len(ons) else len(x)
                e = min(a + int(longest * SR), nxt - int(0.02 * SR))
                if e - a < int(0.12 * SR):
                    continue  # (the next step is on top of it)
                seg = x[a:e].copy()
                f = min(int(fade * SR), len(seg) // 2)
                seg[-f:] *= np.linspace(1.0, 0.0, f) ** 2
                seg[:int(0.004 * SR)] *= np.linspace(0.0, 1.0, int(0.004 * SR))
                # One step: the loudest moment early, nothing near as loud after it.
                w = int(0.02 * SR)
                env = np.array([np.sqrt(np.mean(seg[i:i + w] ** 2)) for i in range(0, len(seg) - w, w)])
                if np.argmax(env) > 4 or 20 * np.log10(env[6:].max() / env.max() + 1e-9) > SECOND_DB:
                    continue
                # A clean step: its attack well above what's under it just before.
                pre = np.sqrt(np.mean(x[max(a - int(0.04 * SR), 0):a] ** 2)) if a > 0 else 0.0
                cands.append((strength / (pre + 1e-4), strength, seg, path, s / SR))
        cands.sort(key=lambda c: -c[0])
        best = cands[:KEEP]
        name = "foot" if gait == "walk" else "footrun"
        for n, (clean, strength, seg, path, t) in enumerate(best, 1):
            dst = "%s/%s_%s_%d.ogg" % (OUT, name, surface, n)
            write(seg, dst)
            print("%s  <- %s @ %.2f s  (%.0f ms, clean %.1f)" % (dst, path.split("/")[-1], t, len(seg) / SR * 1000, clean))
        print("%s %s: %d candidates, kept %d" % (gait, surface, len(cands), len(best)))
