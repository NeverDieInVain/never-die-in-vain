"""Builds audio/sfx/expl_*.mp3 for ExplosionAudio (scripts/explosion_audio.gd).

The Mixkit takes (Mixkit Sound Effects Free License) are read from sound-inbox/mixkit/: each is
trimmed (start, max length), faded out, peak-normalised to -1 dBFS and re-encoded; nothing is
filtered, so the low end stays. Two layers are synthesised: expl_subdrop (a 74 -> 26 Hz sine
sweep, the weight under big blasts) and expl_ring (a faint 4 kHz ear ring after a close one).
Usage: python tools/prep_explosions.py   (from the repo root; needs ffmpeg on PATH)
"""
import os, re, subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(ROOT, "sound-inbox", "mixkit")
OUT = os.path.join(ROOT, "audio", "sfx")
# out name, Mixkit source, start s, max length s
JOBS = [
	("expl_carpet_1", "explosion_in_battle_2809", 0.0, 5.4),
	("expl_carpet_2", "bomb_explosion_battle_2800", 0.0, 2.9),
	("expl_selfdestruct_1", "massive_explosion_battle_2777", 0.0, 7.6),
	("expl_shell_1", "explosion_hit_1704", 0.0, 6.0),
	("expl_shell_2", "war_field_explosion_1702", 0.0, 4.8),
	("expl_part_1", "dramatic_metal_impact_1687", 0.0, 4.0),
	("expl_part_2", "car_explosion_debris_1562", 0.0, 7.0),
	("expl_distant_1", "distant_explosion_1690", 0.0, 5.2),
	("expl_distant_2", "underground_impact_echo_1686", 0.0, 3.8),
	("expl_distant_3", "distant_thunder_explosion_1278", 0.0, 8.0),
	("expl_debris_1", "explosion_rocks_debris_1703", 0.0, 6.8),
	("expl_sub_1", "heavy_shockwave_impact_2599", 3.6, 2.65),  # skip the 3.5 s riser: the hit only
]
SYNTH = [
	("expl_subdrop_1", "0.85*(1-exp(-t*90))*exp(-t*1.5)*(sin(2*PI*(26*t+12*(1-exp(-4*t))))+0.3*sin(4*PI*(26*t+12*(1-exp(-4*t)))))", 3.2, "160k"),
	("expl_ring_1", "(1-exp(-t*12))*exp(-t*1.6)*(0.45*sin(2*PI*3900*t)+0.2*sin(2*PI*4130*t))", 2.4, "128k"),
]


def peak_db(path, af):
	r = subprocess.run(["ffmpeg", "-hide_banner", "-i", path, "-af", af + ",volumedetect", "-f", "null", "-"], capture_output=True, text=True)
	return float(re.search(r"max_volume: (-?[\d.]+) dB", r.stderr).group(1))


for name, src, start, length in JOBS:
	path = os.path.join(RAW, src + ".mp3")
	fade = min(0.6, length * 0.15)
	af = f"atrim=start={start}:duration={length},asetpts=PTS-STARTPTS,afade=t=in:d=0.004,afade=t=out:st={length - fade}:d={fade}"
	gain = -1.0 - peak_db(path, af)
	subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", path, "-af", af + f",volume={gain:.2f}dB", "-ar", "44100",
		"-c:a", "libmp3lame", "-b:a", "192k", os.path.join(OUT, name + ".mp3")], check=True)
	print(f"{name:22s} <- {src} start {start} len {length} gain {gain:+.1f} dB")
for name, expr, length, rate in SYNTH:
	subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "lavfi", "-i", f"aevalsrc='{expr}':s=44100:d={length}", "-ac", "1",
		"-c:a", "libmp3lame", "-b:a", rate, os.path.join(OUT, name + ".mp3")], check=True)
	print(f"{name:22s} <- synthesised, {length} s")
