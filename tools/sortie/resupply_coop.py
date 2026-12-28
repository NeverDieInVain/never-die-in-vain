#!/usr/bin/env python3
"""The resupply modules in co-op (scripts/resupply.gd): a host and a client on this machine (headless,
real time), both on LASERJAGD's EXIT: resupply forward, holding the line, both test pilots drained low.

  python tools/sortie/resupply_coop.py --mode convoy|drop [--out DIR] [--port 7821] [--secs 200]

convoy  the supply convoy runs in (a short road, --rs-test=convoy), the frame goes up; both pilots walk
        into the bays. PASS = no script error on either; the client sees the frame deploy and its state
        (RESUPPLY CLIENT lines); the client's own pilot is restocked from the host's word ("restock" ...
        (host)) and the host's bay log for the client's slot agrees with the client's own totals.
drop    a salvo of supply canisters on the flight 4 s in (--rs-test=drop). PASS = no script error; the
        client gets the same canisters (fired, lased or landed: the same count and the same landing
        points to the metre); if the client's pilot opened one, both logs say so with the same load.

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
ROLL = "zone:kitayama,start:farp,front:quiet,push:valley1,find:exact,arty:none,kill:assault,exit:resupply,extra:none,rtb:home"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", default="convoy", choices=["convoy", "drop"])
    ap.add_argument("--out", default=None)
    ap.add_argument("--port", type=int, default=7821)
    ap.add_argument("--secs", type=int, default=200)
    a = ap.parse_args()
    out = a.out or os.path.join(ROOT, "recordings", "resupply_coop_%s_%s" % (a.mode, time.strftime("%Y%m%d_%H%M%S")))
    os.makedirs(out, exist_ok=True)
    base = ["--mission=hunt_laser", "--auto=story", "--sortie-roll=" + ROLL, "--sortie-seed=9", "--beat=exit_rs_fight", "--tough", "--invuln",
            "--rs-test=" + a.mode, "--rs-drain", "--quit=%d" % a.secs]
    if a.mode == "convoy":
        base.append("--rs-nodrop")
    else:
        base.append("--rs-noconvoy")
    host = [GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "--", "--host", "--port=%d" % a.port, "--wait=2", "--timeout=90"] + base
    client = [GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "--", "--join=127.0.0.1", "--port=%d" % a.port] + base
    hl, cl = os.path.join(out, "host.log"), os.path.join(out, "client.log")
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
            probs.append("%s script error: %s" % (who, e[0][:140]))
    cslot = re.search(r"RESUPPLY TEST [0-9.]+ the test pilot drained", ct)
    if a.mode == "convoy":
        if "the frame is UP" not in ht:
            probs.append("the frame never went up on the host")
        if "RESUPPLY CLIENT" not in ct or "the frame deploying" not in ct:
            probs.append("the client never saw the frame deploy")
        # The client's own restocks (host's word) against the host's record for the client's slot.
        cr = re.findall(r"RESUPPLY [0-9.]+ restock slot (\d+) \(frame \(host\)\): \+mags (\d+), \+pintle (\d+)%, \+propellant ([0-9.]+)", ct)
        if not cr:
            probs.append("the client's pilot was never restocked by the host")
        else:
            sl = cr[0][0]
            cm = sum(int(x[1]) for x in cr)
            cp = sum(float(x[3]) for x in cr)
            hb = re.findall(r"RESUPPLY [0-9.]+ bay \d+: slot %s out \((.*?)\) after \w+.*?: loaded mags (\d+), pintle (\d+)%%, propellant ([0-9.]+)" % sl, ht)
            hm = sum(int(x[1]) for x in hb)
            hp = sum(float(x[3]) for x in hb)
            print("RESUPPLY COOP convoy: client slot %s restocked mags %d prop %.1f (client log) / mags %d prop %.1f (host's bay log, %d visits)" % (sl, cm, cp, hm, hp, len(hb)))
            if hb and (cm != hm or abs(cp - hp) > 1.5):
                probs.append("restock mismatch: client mags %d prop %.1f, host mags %d prop %.1f" % (cm, cp, hm, hp))
            if not hb:
                probs.append("the host has no bay record for slot %s" % sl)
    else:
        hl_ = re.findall(r"RESUPPLY [0-9.]+ canister (\d+) LANDED at \((-?\d+), (-?\d+)\)", ht)
        cl_ = re.findall(r"RESUPPLY CLIENT [0-9.]+ canister (\d+) LANDED at \((-?\d+), (-?\d+)\)", ct)
        hz = re.findall(r"RESUPPLY [0-9.]+ canister (\d+) LASED", ht)
        cz = re.findall(r"RESUPPLY CLIENT [0-9.]+ canister (\d+) LASED", ct)
        hf_ = re.findall(r"RESUPPLY [0-9.]+ canister \d+: aim", ht)
        cfn = sum(int(x) for x in re.findall(r"RESUPPLY CLIENT [0-9.]+ (\d+) canisters fired", ct))
        print("RESUPPLY COOP drop: fired host %d / client %d; landed host %s / client %s; lased host %s / client %s" % (len(hf_), cfn,
              hl_, cl_, hz, cz))
        if not hf_ or cfn != len(hf_):
            probs.append("the client didn't get the host's salvos (%d of %d)" % (cfn, len(hf_)))
        hd = {i: (int(x), int(z)) for i, x, z in hl_}
        cd = {i: (int(x), int(z)) for i, x, z in cl_}
        if set(hd) != set(cd) or any(abs(hd[i][0] - cd[i][0]) > 1 or abs(hd[i][1] - cd[i][1]) > 1 for i in hd):
            probs.append("landings differ: host %s client %s" % (hl_, cl_))
        if sorted(hz) != sorted(cz):
            probs.append("lased canisters differ: host %s client %s" % (hz, cz))
        ho = re.findall(r"RESUPPLY [0-9.]+ canister (\d+) (?:OPENED|emptied) by slot (\d+)", ht)
        co = re.findall(r"RESUPPLY CLIENT [0-9.]+ canister (\d+) opened by slot (\d+)", ct)
        print("RESUPPLY COOP drop: opened host %s / client %s" % (ho, co))
        if sorted(ho) != sorted(co):
            probs.append("openings differ: host %s client %s" % (ho, co))
        # The client's own loads from canisters: the host's word, applied on the client.
        hg = re.findall(r"RESUPPLY [0-9.]+ canister (\d+) (?:OPENED|emptied) by slot (\d+): mags (\d+), pintle (\d+)%, propellant ([0-9.]+)", ht)
        cg = re.findall(r"RESUPPLY [0-9.]+ restock slot (\d+) \(canister (\d+) \(host\)\): \+mags (\d+), \+pintle (\d+)%, \+propellant ([0-9.]+)", ct)
        if cg:
            sl = cg[0][0]
            hs_ = sorted((i, m_, p_, round(float(x))) for i, s_, m_, p_, x in hg if s_ == sl)
            cs_ = sorted((i, m_, p_, round(float(x))) for s_, i, m_, p_, x in cg)
            print("RESUPPLY COOP drop: client slot %s loads host %s / client %s" % (sl, hs_, cs_))
            if hs_ != cs_:
                probs.append("canister loads differ for slot %s: host %s client %s" % (sl, hs_, cs_))
    hs = re.search(r"RESUPPLY SUMMARY: (.*)", ht)
    cs = re.search(r"RESUPPLY SUMMARY: (.*)", ct)
    print("host summary: %s" % (hs.group(1) if hs else "-"))
    print("client summary: %s" % (cs.group(1) if cs else "-"))
    print("RESUPPLY COOP %s %s (logs in %s)" % (a.mode, "PASS" if not probs else "FAIL: " + "; ".join(probs), out))
    return 0 if not probs else 1


if __name__ == "__main__":
    sys.exit(main())
