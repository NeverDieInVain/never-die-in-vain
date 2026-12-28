"""Two dumps of tools/laser_fire_test.gd (--lf-dump=<file>) compared bit for bit: python tools/laser_fire_cmp.py <file A> <file B>"""
import glob, os, struct, sys

a, b = sys.argv[1:3]
names = sorted({os.path.basename(f)[len(os.path.basename(p)) + 1:] for p in (a, b) for f in glob.glob(glob.escape(p) + ".*")})
bad = 0
for n in names:
	try:
		x, y = open(f"{a}.{n}", "rb").read(), open(f"{b}.{n}", "rb").read()
	except OSError as e:
		print("DIFF", n, e)
		bad += 1
		continue
	k = min(len(x), len(y)) // 8
	d = [i for i in range(k) if x[i * 8:i * 8 + 8] != y[i * 8:i * 8 + 8]] if x != y else []
	if x == y:
		print(f"same {n}: {k} values")
	else:
		bad += 1
		i = d[0] if d else k
		print(f"DIFF {n}: {len(d)} of {k} values, lengths {len(x) // 8} / {len(y) // 8}; first at {i}: "
			f"{struct.unpack('<d', x[i * 8:i * 8 + 8])[0] if i < k else '-'} / {struct.unpack('<d', y[i * 8:i * 8 + 8])[0] if i < k else '-'}")
print("LASERFIRE CMP " + ("PASS: every value the same" if not bad and names else f"FAIL ({bad})"))
sys.exit(0 if not bad and names else 1)
