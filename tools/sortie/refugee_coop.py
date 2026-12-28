#!/usr/bin/env python3
"""REFUGEE EXTRACTION in co-op: a host and a client on this machine (headless, real time: the host
waits for the client in wall-clock seconds), both flying the same roll with the autopilot. PASS =
no script error on either; the client enters the host's beats in order; the client hears from the
host's evacuation (EVAC CLIENT lines: the counts and the crowds); the bridge goes down on both;
both reach a debrief with a mission status; the client's civilians ledger matches the host's.

  python tools/sortie/refugee_coop.py [--roll ...] [--out DIR] [--port 7811] [--secs 560] [--extra "--evac-burn-at=threat_one_1:45"]
(--extra: more user arguments for both; with --evac-burn-at the host and client must also agree on the
withdrawal: rtb_lost and "THE CONVOYS WERE LOST" on both debriefs.)

Never kills Godot by image name: only the two processes it started, by their handles.
"""
import argparse
import os
import re
import subprocess
import sys
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
GODOT = os.environ.get("G", os.path.expanduser("~/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"))
ROLL = "zone:kitayama,start:station,town:small,threat:one,support:army,comp:bridge,exit:last,rtb:home"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--roll", default=ROLL)
    ap.add_argument("--out", default=os.path.join(ROOT, "recordings", "refugee_coop_" + time.strftime("%Y%m%d_%H%M%S")))
    ap.add_argument("--port", type=int, default=7811)
    ap.add_argument("--secs", type=int, default=560)
    ap.add_argument("--extra", default="", help="more user arguments for both (space-separated)")
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    base = ["--mission=refugee_evac", "--auto=story", "--sortie-roll=" + a.roll, "--sortie-seed=77", "--sortie-tier=C", "--tough", "--invuln",
            "--sortie-ace", "--quit=%d" % a.secs] + a.extra.split()
    host = [GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "--", "--host", "--port=%d" % a.port, "--wait=2", "--timeout=90"] + base
    client = [GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "--", "--join=127.0.0.1", "--port=%d" % a.port] + base
    hl, cl = os.path.join(a.out, "host.log"), os.path.join(a.out, "client.log")
    with open(hl, "w", encoding="utf-8", errors="replace") as hf, open(cl, "w", encoding="utf-8", errors="replace") as cf:
        h = subprocess.Popen(host, stdin=subprocess.DEVNULL, stdout=hf, stderr=subprocess.STDOUT)
        time.sleep(4)
        c = subprocess.Popen(client, stdin=subprocess.DEVNULL, stdout=cf, stderr=subprocess.STDOUT)
        for p in (h, c):
            try:
                p.wait(timeout=a.secs + 240)
            except subprocess.TimeoutExpired:
                p.kill()
    ht = open(hl, encoding="utf-8", errors="replace").read()
    ct = open(cl, encoding="utf-8", errors="replace").read()
    probs = []
    for t, who in ((ht, "host"), (ct, "client")):
        e = re.findall(r"SCRIPT ERROR: (.*)", t)
        if e:
            probs.append("%s script error: %s" % (who, e[0][:120]))
    hb = re.findall(r"SORTIE [0-9.]+ stage \w+ beat (\w+)", ht)
    cb = re.findall(r"SORTIE [0-9.]+ stage \w+ beat (\w+)", ct)
    if not hb:
        probs.append("the host entered no beats")
    if [b for b in cb if b in hb] != cb or len(cb) < len(hb) - 1:
        probs.append("the client's beats differ: host %s / client %s" % (">".join(hb), ">".join(cb)))
    if "EVAC CLIENT" not in ct:
        probs.append("the client never heard from the host's evacuation")
    if "zone:coast" in a.roll:
        # BY SEA (the coast, 2026-10-22): the client sees the host's ships, alongside and loading, and out
        if not any(":be " in s or ":be" in s for s in re.findall(r"EVAC CLIENT SEA .*", ct)):
            probs.append("the client never saw a ship alongside")
        if not any(":ou " in s or ":go " in s for s in re.findall(r"EVAC CLIENT SEA .*", ct)):
            probs.append("the client never saw a ship out")
        if "convoy 1 leaves" in ht:
            probs.append("a convoy left by sea")
    if "BRIDGE" in a.roll.upper() or "comp:bridge" in a.roll:
        if "BRIDGE DOWN" not in ht:
            probs.append("the bridge never went down on the host")
    hs = re.search(r"MISSION STATUS refugee_evac: (.*)", ht)
    cs = re.search(r"MISSION STATUS refugee_evac: (.*)", ct)
    if not hs or not cs:
        probs.append("debrief host %s, client %s" % (hs.group(1) if hs else "-", cs.group(1) if cs else "-"))
    hd = re.search(r"EVAC DEBRIEF (.*)", ht)
    cd = re.search(r"EVAC DEBRIEF (.*)", ct)
    if hd and cd:
        def num(s, k):
            m = re.search(r'"%s": (-?\d+)' % k, s)
            return int(m.group(1)) if m else -1
        for k in ("total", "saved", "dead"):
            if abs(num(hd.group(1), k) - num(cd.group(1), k)) > max(5, num(hd.group(1), "total") // 50):
                probs.append("ledger %s: host %d, client %d" % (k, num(hd.group(1), k), num(cd.group(1), k)))
    else:
        probs.append("no civilians ledger (host %s, client %s)" % (bool(hd), bool(cd)))
    if "--evac-burn-at" in a.extra:
        for t, who, st in ((ht, "host", hs), (ct, "client", cs)):
            if "beat rtb_lost" not in t:
                probs.append("%s never entered rtb_lost" % who)
            if not st or "THE CONVOYS WERE LOST" not in st.group(1):
                probs.append("%s's status isn't THE CONVOYS WERE LOST" % who)
    last_client = re.findall(r"EVAC CLIENT .*", ct)
    print("REFUGEE COOP %s" % ("PASS" if not probs else "FAIL: " + "; ".join(probs)))
    print("  host beats:   %s" % ">".join(hb))
    print("  client beats: %s" % ">".join(cb))
    print("  host:   %s | %s" % (hs.group(1) if hs else "-", hd.group(1) if hd else "-"))
    print("  client: %s | %s" % (cs.group(1) if cs else "-", cd.group(1) if cd else "-"))
    if last_client:
        print("  %s" % last_client[-1])
    print("  logs: %s" % a.out)
    sys.exit(0 if not probs else 1)


if __name__ == "__main__":
    main()
