#!/usr/bin/env python3
"""Show which declarations split_gd.py's "resolve" moved, and where to: split_moves.py <file.gd> <plan.json>"""
import json, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import split_gd as S
path, planf = sys.argv[1], sys.argv[2]
_, decls, _, _, _ = S.parse(path)
plan = json.load(open(planf, encoding="utf-8"))
labels = [L["suffix"] for L in plan["layers"]] + ["LEAF"]
p2 = dict(plan); p2["resolve"] = False
a = S.assign2(decls, p2)
import io, contextlib
with contextlib.redirect_stdout(io.StringIO()):
    b = S.assign2(decls, plan)
for d in decls:
    if a[d.name] != b[d.name]:
        print("%-28s %s -> %s  (%d lines)" % (d.name, labels[a[d.name]], labels[b[d.name]], len(d.lines)))
