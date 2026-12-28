"""Every @rpc("any_peer") function in scripts/net.gd must say who may send it.

  python tools/rpc_lint.py

Any pilot can call an any_peer RPC on any machine, so its body must check the sender
(_sender_is(slot), multiplayer.get_remote_sender_id()) or carry a "# rpc-open: <why>" comment
saying why anyone may send it. The security review of 2026-11-16 found 9 that did neither.
See docs/architecture/NET_RULES.md. Prints one line per offender; exit 1 if any.
"""
import re
import sys

PATH = "scripts/net.gd"
OK_MARKS = ("_sender_is(", "get_remote_sender_id()", "rpc-open:")

lines = open(PATH, encoding="utf-8").read().replace("\r\n", "\n").split("\n")
bad, seen = [], 0
for i, line in enumerate(lines):
    if not (line.startswith("@rpc(") and '"any_peer"' in line):
        continue
    j = i + 1
    while j < len(lines) and not lines[j].startswith("func "):
        j += 1
    m = re.match(r"func (\w+)", lines[j]) if j < len(lines) else None
    if m is None:
        bad.append(f"{PATH}:{i + 1}: @rpc with no func after it")
        continue
    k, body = j + 1, []
    while k < len(lines) and (lines[k].startswith("\t") or lines[k].strip() == ""):
        body.append(lines[k])
        k += 1
    seen += 1
    text = "\n".join(body)
    if not any(mark in text for mark in OK_MARKS):
        bad.append(f"{PATH}:{j + 1}: {m.group(1)}() is any_peer with no sender check and no '# rpc-open:' reason")
for b in bad:
    print("RPC LINT", b)
print(f"RPC LINT {'PASS' if not bad else 'FAIL'}: {seen} any_peer RPCs, {len(bad)} unchecked")
sys.exit(1 if bad else 0)
