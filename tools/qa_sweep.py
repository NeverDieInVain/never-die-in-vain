#!/usr/bin/env python3
"""QA sweep: every mission, test mode and debug scene, headless, with a summary table.

  python tools/qa_sweep.py [--jobs 3] [--only REGEX] [--skip REGEX] [--groups a,b] [--list]
                           [--out DIR] [--compare OLD/results.json] [--full] [--extra "--terrain=v1 ..."]

--extra: more user arguments for every Godot run (the Godot jobs' own and, through SORTIE_EXTRA /
mp_test.sh's -x / -y, both copies in the two-process tests), e.g. --extra=--terrain=v1 sweeps the
version-1 terrain (docs/terrain_versions.md).

Groups: static (the data audits), story (every story mission + FIREFLIES' ff_* starts), sortie
(LASERJAGD rolls on both zones and tiers, op_three_nests, the simulator), debug (every preset in
data/debug_scenes.json, a short --quit), lounge (the iso base's card and pool tables, pause / wing death /
dev flag / bug note tests), validate (--sortie-validate), combos (tools/sortie/combos.py: long,
--full only), perf (tools/perf_guard.py against data/perf_baseline.json: run last, alone), mp (the two-process tests: tools/sortie_test.sh HEADLESS=1 modes and
tools/mp_test.sh HEADLESS=1; fixed ports, so they run one at a time at the end).

Every Godot run: --headless --audio-driver Dummy, stdin closed, a hard timeout; test saves only
(any user argument = test saves, one folder per process: Crash.test_path). Never kills Godot by
image name: only the processes it started (subprocess timeouts kill their own child).

Each log is scanned for: SCRIPT ERROR (unique), engine ERROR / WARNING lines (unique; known
headless-only noise listed in BENIGN is counted apart), crashes (signal / CrashHandler / exit code),
timeouts, NaN positions, leaks at exit (ObjectDB / resources in use), test verdicts (FAIL / PASS
lines), and for missions the MISSION STATUS, the beats reached and the longest beat (a stuck beat).
A job's "expect" line never printed is a FAIL ("missing expect"); a co-op sortie (sortie_test.sh -m together)
whose client didn't fly it as a client and come back one ("SORTIE TEST client2 back: ... role client") is a FAIL.
Writes OUT/results.json and OUT/summary.txt; OUT/<job>.log per run.
"""
import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor, as_completed

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
GODOT = os.environ.get("G", os.path.expanduser("~/AppData/Local/Microsoft/WinGet/Packages/GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe/Godot_v4.7.2-stable_win64_console.exe"))
BASH = os.environ.get("BASH_EXE", "bash")
# QA_EXTRA="--skyfx=high ...": extra game arguments on every Godot job (e.g. a graphics tier).
QA_EXTRA = os.environ.get("QA_EXTRA", "").split()
EXTRA = []  # (--extra: appended to every Godot run's user arguments)

# Headless-only noise (no viewport texture to save, no window): counted, not a bug.
BENIGN = [
    r"save_png",
    r"Parameter \"p_image\" is null|p_image.is_null\(\)",
    r"get_image",
    r"viewport texture",
    r"Condition \"!is_inside_tree\(\)\" is true.*get_viewport",
    r"RID allocations of type",  # (exit-time leak report from the dummy renderer)
    r"ObjectDB instances leaked",  # (reported apart as leaks)
    r"resources still in use at exit",
    r"Pages in use exist at exit",
    r"Parameter \"t\" is null",  # (texture_2d_get on the dummy renderer)
    r"overridden to physics process mode due to use of physics interpolation",  # (engine notice)
    r"instances were leaked at exit",
]


def J(name, group, args, timeout, fixed=False, expect=None, kind="godot", cmd=None, env=None, mission=None):
    return {"name": name, "group": group, "args": args, "timeout": timeout, "fixed": fixed, "expect": expect,
            "kind": kind, "cmd": cmd, "env": env or {}, "mission": mission}


def load(p):
    return json.load(open(os.path.join(ROOT, p), encoding="utf-8"))


def jobs(out, full):
    sh = os.path.join(out, "shots")
    L = []
    # --- static audits (python, no Godot)
    L.append(J("audit_radio_audio", "static", [], 60, kind="audit"))
    L.append(J("audit_story_lines", "static", [], 60, kind="audit"))
    L.append(J("audit_wav_headers", "static", [], 300, kind="audit"))
    L.append(J("audit_voice_gaps", "static", [], 300, kind="audit"))  # (tools/voice/gap_check.py: chopped say texts, stalls in a take)
    # --- story missions: the chain (the test pilot can't die: every beat reached) and a real run
    for m in ["prologue_01", "tutorial_02", "story_01", "story_02"]:
        L.append(J("story_%s_chain" % m, "story", ["--mission=" + m, "--auto=story", "--invuln", "--tough", "--radiolog", "--quit=2400"], 1500, True, mission=m))
        L.append(J("story_%s_real" % m, "story", ["--mission=" + m, "--auto=story", "--quit=2400"], 1500, True, mission=m))
    for p in load("data/debug_scenes.json")["presets"]:
        st = p.get("story", {})
        if st.get("mission") == "story_01":
            L.append(J("ff_%s" % p["id"], "story", ["--debug-scene=" + p["id"], "--auto=story", "--quit=900"], 900, True, mission="story_01"))
    # --- sorties
    rolls = [("kitayama", s) for s in (11, 22, 33, 44)] + [("coast", s) for s in (55, 66, 77)]
    for zone, seed in rolls:
        L.append(J("lj_%s_%d" % (zone, seed), "sortie", ["--mission=hunt_laser", "--auto=story", "--sortie-roll=zone:" + zone, "--sortie-seed=%d" % seed, "--radiolog", "--quit=1800"], 1500, True, mission="hunt_laser"))
    for tier in ["D", "C", "B", "A", "S"]:  # (the board's DIFFICULTY grades; a type allows a subset)
        L.append(J("lj_grade_%s" % tier, "sortie", ["--mission=hunt_laser", "--auto=story", "--sortie-grade=" + tier, "--sortie-seed=909", "--invuln", "--tough", "--sortie-ace", "--quit=1800"], 1500, True, mission="hunt_laser"))
    # Any other modular sortie type (a template with "sortie": refugee extraction ...): a few rolls each.
    import glob
    for mp in sorted(glob.glob(os.path.join(ROOT, "data", "missions", "*.json"))):
        mid = os.path.basename(mp)[:-5]
        try:
            md = json.load(open(mp, encoding="utf-8"))
        except (OSError, ValueError):
            continue
        if mid == "hunt_laser" or not md.get("sortie") or md.get("obsolete"):
            continue
        for seed in (101, 202, 303):
            L.append(J("%s_%d" % (mid, seed), "sortie", ["--mission=" + mid, "--auto=story", "--sortie-seed=%d" % seed, "--radiolog", "--quit=1800"], 1500, True, mission=mid))
        L.append(J("%s_chain" % mid, "sortie", ["--mission=" + mid, "--auto=story", "--sortie-seed=404", "--invuln", "--tough", "--radiolog", "--quit=1800"], 1500, True, mission=mid))
    # THE CAPTAIN'S WING (D / C only): each grade's chain (the test pilot can't die), a real run each, and
    # Kurenai's recall (her machine knocked past the threshold mid-job: FAILURE - WITHDRAWN, RECALLED BY CAPT. KURENAI).
    for g in ["D", "C"]:
        L.append(J("cw_grade_%s" % g, "sortie", ["--mission=captain_wing", "--auto=story", "--sortie-grade=" + g, "--sortie-seed=515", "--invuln", "--tough", "--sortie-ace", "--radiolog", "--quit=1800"], 1500, True, mission="captain_wing"))
        L.append(J("cw_real_%s" % g, "sortie", ["--mission=captain_wing", "--auto=story", "--sortie-grade=" + g, "--sortie-seed=616", "--quit=1800"], 1500, True, mission="captain_wing"))
    # 0.6.7 reports #4/#5 ("rookies spamming being down", THE CAPTAIN'S WING): a downed wingmate's "I'm down!" once as
    # they go over, then only now and then (Wingman.DOWN_REPEAT_MIN..MAX s after the last one aired, alone, none queued).
    # Two (and Three, later) put down mid-fight on the report's roll: DOWNCALL VERDICT per pilot (FAIL: a repeat too soon).
    L.append(J("cw_downcall", "sortie", ["--mission=captain_wing", "--auto=story", "--sortie-grade=C", "--sortie-seed=2307273102",
               "--sortie-roll=zone:coast,start:farp,main:grapplers,comp:charge2,extra:none,rtb:home", "--invuln", "--tough",
               "--down=2@150,3@200", "--downcall-log", "--radiolog", "--quit=330"], 1200, True, expect="DOWNCALL VERDICT", mission="captain_wing"))
    L.append(J("cw_recall", "sortie", ["--mission=captain_wing", "--auto=story", "--sortie-grade=C", "--sortie-roll=main:probe", "--sortie-seed=717", "--invuln", "--tough", "--captain-hurt-at=90", "--quit=1800"], 1500, True,
               expect="RECALLED BY CAPT. KURENAI", mission="captain_wing"))
    # The wing's movement modes (the Developer 2026-10-19, reports #21 / #25: "no one is moving in NOE just walking slowly",
    # "walking home again"): the playtest's roll (coast C, seed 2392882987) and a Kitayama one, the test pilot in jump
    # mode on every follow leg (--pace-test=hover, as the Developer flew it): the AI flight mostly NOE in transit and RTB
    # (scripts/wing_mode_watch.gd: WINGMODE VERDICT); and the Destroyer-class charging at their reach (report #24:
    # Swarm.D_ACTIVE_R, --dcharge-log: a MISS line is one left in its formation's mass inside it).
    CWP = ["--mission=captain_wing", "--auto=story", "--sortie-grade=C", "--invuln", "--tough", "--wingmode-log", "--dcharge-log", "--quit=1800"]
    L.append(J("cw_wingmode_coast", "sortie", CWP + ["--sortie-seed=2392882987", "--sortie-roll=zone:coast,start:patrol,main:breach,comp:leak,extra:hold,rtb:home", "--pace-test=hover"], 1500, True,
               expect="WINGMODE VERDICT PASS", mission="captain_wing"))
    L.append(J("cw_wingmode_kitayama", "sortie", CWP + ["--sortie-seed=818", "--sortie-roll=zone:kitayama,start:pad,main:charge,extra:hold", "--pace-test=hover"], 1500, True,
               expect="WINGMODE VERDICT PASS", mission="captain_wing"))
    L.append(J("cw_dcharge", "sortie", CWP + ["--sortie-seed=2392882987", "--sortie-roll=zone:coast,start:patrol,main:breach,comp:leak,extra:hold,rtb:home"], 1500, True,
               expect="DCHARGE FIRST CHARGE", mission="captain_wing"))
    # Round 2 (the Developer's playtest 2026-10-20, kitayama C seed 2204321233): the AI flight holds on the HOLD
    # area with the player, never far behind it (report #9: scripts/hold_pos_watch.gd, --holdpos-log), on the
    # playtest's roll and a flank / second-wave one.
    L.append(J("cw_holdpos", "sortie", CWP + ["--sortie-seed=2204321233", "--sortie-roll=zone:kitayama,start:pad,main:cutoff,comp:leak,extra:hold,rtb:home", "--holdpos-log"], 1500, True,
               expect="HOLDPOS VERDICT PASS", mission="captain_wing"))
    L.append(J("cw_holdpos_flank", "sortie", CWP + ["--sortie-seed=919", "--sortie-roll=zone:kitayama,start:farp,main:flank,comp:second,extra:hold,rtb:home", "--holdpos-log"], 1500, True,
               expect="HOLDPOS VERDICT PASS", mission="captain_wing"))
    # (report #10: "destroyers should be charging not walking slowly at this distance": the vanguard, Swarm.D_VANGUARD_R:
    # an awake formation's Destroyer-class run at the line or a pilot from 1.4 km; the playtest's roll has them run at the trench)
    L.append(J("cw_dcharge_line", "sortie", CWP + ["--sortie-seed=2204321233", "--sortie-roll=zone:kitayama,start:pad,main:cutoff,comp:leak,extra:hold,rtb:home"], 1500, True,
               expect="m from the line", mission="captain_wing"))
    # (reports #11 / #12: the zoom's own individuals, Swarm._zoom_promote, the story's zoom_show on the cut-off
    # platoon's attackers; a halted formation's mass stands, Swarm._herd_still_tick)
    L.append(J("cw_zoom_promote", "sortie", CWP + ["--sortie-seed=2204321233", "--sortie-roll=zone:kitayama,start:pad,main:cutoff,comp:leak,extra:hold,rtb:home", "--zoomlog"], 1500, True,
               expect="ZOOM PROMOTE", mission="captain_wing"))
    L.append(J("cw_herd_still", "sortie", CWP + ["--sortie-seed=2204321233", "--sortie-roll=zone:kitayama,start:pad,main:cutoff,comp:leak,extra:hold,rtb:home", "--stilllog"], 1500, True,
               expect="at a stand: its mass stands", mission="captain_wing"))
    # NEAR SIMULATION (the Developer 2026-10-22, report #1 "beta movement being simulated here even though it's so close";
    # main.gd _near_check): within 1 km of every human no far-LOD k, no formation rolled in lurches, none left lying
    # dormant (not crowded), and the BETA on the think-rate LOD glide between steps. The report's own roll, a hunt, a refugee run.
    L.append(J("near_sim_cw", "sortie", ["--mission=captain_wing", "--auto=story", "--sortie-grade=C", "--sortie-seed=2307273102", "--invuln", "--tough",
               "--sortie-roll=zone:coast,start:farp,main:grapplers,comp:charge2,extra:none,rtb:home", "--nearlog", "--quit=330"], 1200, True,
               expect="NEARSIM CHECK PASS", mission="captain_wing"))
    L.append(J("near_sim_snd", "sortie", ["--mission=search_destroy", "--auto=story", "--sortie-seed=818", "--invuln", "--tough", "--nearlog=240", "--quit=420"], 1200, True,
               expect="NEARSIM CHECK PASS", mission="search_destroy"))
    L.append(J("near_sim_refugee", "sortie", ["--mission=refugee_evac", "--auto=story", "--sortie-seed=707", "--sortie-grade=B", "--invuln", "--tough", "--nearlog=300", "--quit=480"], 1200, True,
               expect="NEARSIM CHECK PASS", mission="refugee_evac"))
    # THE STALL WATCH (the Developer 2026-10-25: "BETA just hanging out running on the spot, not updating"; scripts/stall_watch.gd,
    # docs/swarm_bugs_2026-10-25.md): no BETA running on the spot, stood still with somewhere to go, stuck in a passing state,
    # dead but stepped, without a goal, inside another Destroyer-class, off the ground, frozen by the LOD or left a statue in
    # a pilot's reach (STALL WATCH PASS: none flagged). The Developer's two playtest rolls (the coast LASERJAGD of report
    # 2026-10-25 #4/#6/#7 and the Kitayama one of 2026-10-24 #4), and the SWARM BEHAVIOUR SOAK on three seeds (one on the
    # coast): 8 minutes each of the whole sortie with the wing going down, out and up. These are the C++ port's parity suite.
    STW = ["--auto=story", "--invuln", "--tough", "--stall-watch"]
    L.append(J("stall_lj_coast_report", "sortie", ["--mission=hunt_laser"] + STW + ["--sortie-grade=B", "--sortie-seed=3150510982",
               "--sortie-roll=zone:coast,start:farp,front:engaged,push:west2,find:tracked,arty:al,kill:assault,exit:shotdown,extra:none,rtb:home",
               "--stall-out=" + os.path.join(out, "stall_lj_coast_report"), "--quit=560"], 1800, True, expect="STALL WATCH PASS", mission="hunt_laser"))
    L.append(J("stall_lj_kitayama_report", "sortie", ["--mission=hunt_laser"] + STW + ["--sortie-grade=A", "--sortie-seed=3584997663",
               "--sortie-roll=zone:kitayama,start:pad,front:hit,push:valley3,find:tracked,arty:al,kill:assault,exit:delayed,extra:none,rtb:home",
               "--stall-out=" + os.path.join(out, "stall_lj_kitayama_report"), "--quit=420"], 1800, True, expect="STALL WATCH PASS", mission="hunt_laser"))
    for seed, zone in [(3584997663, ""), (1001, ""), (2002, "coast")]:
        nm = "swarm_soak_%d%s" % (seed, "_" + zone if zone else "")
        L.append(J(nm, "sortie", ["--debug-scene=swarm_soak", "--soak-seed=%d" % seed] + (["--soak-zone=" + zone] if zone else []) +
                   ["--stall-out=" + os.path.join(out, nm), "--quit=480"], 1800, True, expect="STALL WATCH PASS", mission="hunt_laser"))
    # The Destroyer-class (bugs 2026-10-25 #2, #7): they flatten the trees in their way (FELL CHECK: a charge through the densest
    # stand near Nakamura brings trees down), never run through one another (DSEP CHECK: thirty packed together milling round
    # you, no pair one inside the other); and the Laser-class walk after their group (LASER FOLLOW CHECK, bugs #5).
    L.append(J("swarm_dforest", "debug", ["--debug-scene=destroyer_forest", "--stall-watch", "--quit=22"], 300, True, expect="FELL CHECK PASS"))
    L.append(J("swarm_dcrowd", "debug", ["--debug-scene=destroyer_crowd", "--stall-watch", "--quit=32"], 300, True, expect="DSEP CHECK PASS"))
    L.append(J("swarm_laser_march", "debug", ["--debug-scene=laser_group_march", "--stall-watch", "--quit=42"], 300, True, expect="LASER FOLLOW CHECK PASS"))
    # The second element (the Developer 2026-10-22, 0.6.7 report #2: "like refugees, captain's squad needs to be more
    # proactive"; scripts/captain_element.gd): Two and Three sent off on jobs of their own (FLANK / GRAPPLER / LINE / LEAK)
    # out from Kurenai, every order taken up only once its words are over (CWEL VERDICT PASS), on the playtest's roll and
    # a Kitayama probe / leak / hold one.
    CWE = ["--mission=captain_wing", "--auto=story", "--sortie-grade=C", "--invuln", "--tough", "--radiolog", "--orderlog", "--cwel-verdict", "--quit=1800"]
    L.append(J("cw_element_play", "sortie", CWE + ["--sortie-seed=2307273102", "--sortie-roll=zone:coast,start:farp,main:grapplers,comp:charge2,extra:none,rtb:home"], 1500, True,
               expect="CWEL VERDICT PASS", mission="captain_wing"))
    L.append(J("cw_element_probe", "sortie", CWE + ["--sortie-seed=919", "--sortie-roll=zone:kitayama,start:farp,main:probe,comp:leak,extra:hold,rtb:home"], 1500, True,
               expect="CWEL VERDICT PASS", mission="captain_wing"))
    L.append(J("line_probe", "static", [], 300, kind="cmd", cmd=[GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "-s", "tools/sortie/line_probe.gd"], expect="LINE PROBE PASS"))
    # SEARCH AND DESTROY (data/sorties/snd/, scripts/sortie_hunt.gd): each grade on every zone (kitayama, coast, asagiri) (the chain: the test pilot
    # can't die; every group found and killed), a real run per zone, each module's variants forced (expect: the HUNT log line
    # that proves it ran), the cost (--hunt-idle: the lead never hunts, the groups get where they're going), the recall
    # with groups still loose (FAILURE - WITHDRAWN - RECALLED).
    SD = ["--mission=search_destroy", "--auto=story"]
    for zi, zone in enumerate(["kitayama", "coast", "asagiri"]):
        for gi, g in enumerate(["C", "B", "A", "S"]):
            L.append(J("sd_%s_%s" % (zone, g), "sortie", SD + ["--sortie-grade=" + g, "--sortie-roll=zone:" + zone, "--sortie-seed=%d" % (120 + 10 * gi + zi), "--invuln", "--tough", "--radiolog", "--quit=2400"],
                       1500, True, expect="0 groups still loose", mission="search_destroy"))
        L.append(J("sd_%s_real" % zone, "sortie", SD + ["--sortie-roll=zone:" + zone, "--sortie-seed=%d" % (171 + zi), "--radiolog", "--quit=2400"], 1500, True, mission="search_destroy"))
    sd_forced = [("start:pad", "beat start_pad_up"), ("start:farp", "beat start_farp_up"), ("start:post", "beat start_post_up"),
                 ("intel:good", "intel good;"), ("intel:vague", "intel vague;"), ("intel:poor", "intel poor;"),
                 ("groups:few", "0 groups still loose"), ("groups:many", "0 groups still loose"), ("groups:big", "0 groups still loose"), ("groups:lasers", "lz DESTROYED"),
                 ("twist:none", "beat end_"), ("twist:split", "t0 DESTROYED"), ("twist:leak", "t1 DESTROYED"), ("twist:convoy", "the convoy is"), ("twist:cutoff", "the cut-off unit is"),
                 ("end:rtb", "ending A"), ("end:recall", "ending R"), ("end:divert", "dv DESTROYED")]
    for i, (pick, exp) in enumerate(sd_forced):
        zone = "kitayama" if i % 2 == 0 else "coast"
        L.append(J("sd_force_%s" % pick.replace(":", "_"), "sortie", SD + ["--sortie-roll=zone:%s,%s" % (zone, pick), "--sortie-seed=%d" % (300 + i), "--invuln", "--tough", "--quit=2400"],
                   1500, True, expect=exp, mission="search_destroy"))
    L.append(J("sd_cost", "sortie", SD + ["--sortie-roll=zone:kitayama,twist:none", "--sortie-seed=331", "--hunt-idle", "--hunt-speed=3", "--invuln", "--tough", "--radiolog", "--quit=700"],
               900, True, expect="the cost begins", mission="search_destroy"))
    L.append(J("sd_recall_loose", "sortie", SD + ["--sortie-grade=B", "--sortie-roll=zone:coast,end:recall", "--sortie-seed=332", "--hunt-idle", "--invuln", "--tough", "--quit=1500"],
               1200, True, expect="RECALLED - ", mission="search_destroy"))
    # THE OTHER FLIGHT (scripts/other_wing.gd): the modifier forced on across the grades, the FIND variants and both zones;
    # its run must end on its summary (OTHERWING SUMMARY: withdrawn / broken / stalled / lost, its groups and losses).
    for name, grade, roll, seed in [("lj_otherwing_B", "B", "zone:kitayama,start:farp,push:valley1,find:tracked,arty:al", 4242),
                                    ("lj_otherwing_A", "A", "zone:kitayama,push:valley3,find:tracked,arty:al", 777),
                                    ("lj_otherwing_C", "C", "zone:kitayama,push:east2,find:tracked", 5151),
                                    ("lj_otherwing_S", "S", "zone:kitayama", 8383),
                                    ("lj_otherwing_coast", "B", "zone:coast", 6262)]:
        L.append(J(name, "sortie", ["--mission=hunt_laser", "--auto=story", "--sortie-grade=" + grade, "--sortie-roll=%s,wing:on" % roll, "--sortie-seed=%d" % seed,
                                    "--invuln", "--tough", "--radiolog", "--quit=1800"], 1500, True, expect="OTHERWING SUMMARY", mission="hunt_laser"))
    # THE RELIEF FLIGHT (scripts/relief_flight.gd; the Developer's LASERJAGD notes 2026-10-22 #5): the hold after the hunt
    # (HELP THE LINE) has a relief flight coming; at B (ETA brought in for the test) it flies in and takes the line.
    LJR = ["--mission=hunt_laser", "--auto=story", "--sortie-roll=zone:kitayama,start:farp,front:hit,push:valley1,find:tracked,arty:al,kill:assault,exit:bomb,extra:help,rtb:home",
           "--beat=extra_help_check", "--invuln", "--radiolog"]
    L.append(J("lj_relief_B", "sortie", LJR + ["--sortie-grade=B", "--sortie-seed=2157088834", "--relief-eta=55", "--quit=200"], 600, True, expect="beat extra_help_relieved", mission="hunt_laser"))
    # (the Developer 2026-10-23 #3, "the line asked for help, but then didn't need it": the wave already gone (bombed) brings
    # no order; gone on the way there, CP belays it)
    L.append(J("lj_help_gone", "sortie", LJR + ["--sortie-grade=B", "--sortie-seed=2157088834", "--gone-group=help_wave@extra_help_check", "--quit=120"], 600, True,
               expect="extra_help_check: help_wave down to 0%, gone", mission="hunt_laser"))
    L.append(J("lj_help_belay", "sortie", LJR + ["--sortie-grade=B", "--sortie-seed=2157088834", "--gone-group=help_wave@extra_help_order", "--quit=120"], 600, True,
               expect="beat extra_help_belay", mission="hunt_laser"))
    # (the Developer 2026-10-23 #2, PRIORITY: on this roll the lead braked to a stop under ORDER PACE over a herd at the
    # find leg and the whole wing was crushed: the herd guard keeps them moving; HERD AUDIT PASS: nobody idle over a herd,
    # the lead's turns bounded)
    L.append(J("lj_herd_guard", "sortie", ["--mission=hunt_laser", "--auto=story", "--sortie-seed=1531381033", "--sortie-grade=B",
               "--sortie-roll=zone:coast,start:post,front:quiet,push:east2,find:tracked,arty:al,kill:assault,exit:bomb,extra:help,rtb:home",
               "--invuln", "--quit=160"], 600, True, expect="HERD AUDIT PASS", mission="hunt_laser"))
    L.append(J("lj_relief_S", "sortie", LJR + ["--sortie-grade=S", "--sortie-seed=77", "--quit=200"], 600, True, expect="FLIGHT (grade S)",mission="hunt_laser"))
    # THE TIMED HOLD at B (the Developer's LASERJAGD report 2026-10-25 #9 / #10, the report's own roll: exit SHOT DOWN, from
    # the fall-back): the relief flight comes (relief.json's timed_hold) and gets on station; the supply rounds land, the
    # AI wing walks to them and they're opened. With the AI wing bone dry (--rs-dry-wing) nobody stands on the ground among
    # the BETA (DRY AUDIT PASS: up over their reach, off to rearm, or withdrawn).
    LJH = ["--mission=hunt_laser", "--auto=story", "--sortie-grade=B", "--sortie-seed=3150510982",
           "--sortie-roll=zone:coast,start:farp,front:engaged,push:west2,find:tracked,arty:al,kill:assault,exit:shotdown,extra:none,rtb:home",
           "--beat=exit_sd_down", "--invuln", "--tough", "--radiolog"]
    # (--rs-nolase: the deep group's Laser-class don't burn the canisters, so they're there to open every run; the
    # drained wing rearms at the frame or a canister, and the flight holds through to the bombers' final run, not recalled)
    L.append(J("lj_hold_B_support", "sortie", LJH + ["--rs-drain-wing", "--rs-nolase", "--quit=330"], 1200, True,
               expect=["FLIGHT (grade B) [timed_hold]", r"re:RELIEF [0-9.]+ on station", r"re:RESUPPLY [0-9.]+ canister \d+ OPENED",
                       r"re:walks to (canister|bay)", "beat exit_sd_final"], mission="hunt_laser"))
    # (report 2026-10-25 #16, coast A, "it shouldn't be FOUR minutes ... send some backup TSFs": the hold is 2:15 at A
    # and the relief is on the line inside it; at S nobody comes, and CP says so)
    LJA = ["--mission=hunt_laser", "--auto=story", "--sortie-seed=901723055",
           "--sortie-roll=zone:coast,start:pad,front:engaged,push:west2,find:tracked,arty:al,kill:assault,exit:shotdown,extra:none,rtb:home",
           "--beat=exit_sd_down", "--invuln", "--tough", "--radiolog"]
    L.append(J("lj_hold_A_relief", "sortie", LJA + ["--sortie-grade=A", "--quit=260"], 1200, True,
               expect=["FLIGHT (grade A) [timed_hold]", r"re:RELIEF [0-9.]+ on station", "st_sj_cp_relief_join", "beat exit_sd_final"], mission="hunt_laser"))
    L.append(J("lj_hold_S_none", "sortie", LJA + ["--sortie-grade=S", "--quit=120"], 900, True,
               expect=["FLIGHT (grade S) [timed_hold]: NONE", "st_sj_cp_relief_none"], mission="hunt_laser"))
    L.append(J("lj_wing_dry", "sortie", LJH + ["--rs-dry-wing", "--quit=330"], 1200, True, expect=["DRY AUDIT PASS", r"re:DRY \S+: out of rounds"], mission="hunt_laser"))
    # The Developer's playtest 2026-10-24 / 25 (LASERJAGD flow):
    # #1 "the laser ceiling basically went to nothing despite tons of trees": the woods are cover on every sight line now
    # (LaserNet._cover): COVERTEST, on the report's Kitayama roll, the ceiling lifted behind woods at no extra trace cost.
    L.append(J("lj_cover", "sortie", ["--mission=hunt_laser", "--auto=story", "--sortie-grade=A", "--sortie-seed=635975482",
               "--sortie-roll=zone:kitayama,start:pad,front:engaged,push:east2,find:tracked,arty:al,kill:assault,exit:straggler,extra:help,rtb:home",
               "--cover-test", "--quit=5"], 400, True, expect="COVERTEST PASS", mission="hunt_laser"))
    # #3 "WHY ARE WE SLOWING DOWN AGAIN" (coast A, no guns): the kill beat's ring crawled in from a kilometre out at its
    # 32 m/s shuffle pace; now in at NOE (FlightNav.ring_speed); LEAD PACE AUDIT: no crawl far from her point without a reason.
    L.append(J("lj_lead_pace", "sortie", ["--mission=hunt_laser", "--auto=story", "--sortie-grade=A", "--sortie-seed=1807503852",
               "--sortie-roll=zone:coast,start:pad,front:hit,push:valley2,find:tracked,arty:al,kill:assault,exit:straggler,extra:help,rtb:home",
               "--invuln", "--tough", "--quit=320"], 900, True, expect="LEAD PACE AUDIT PASS", mission="hunt_laser"))
    # THE PATH AUDIT and THE SLOW AUDIT (FlightNav: on in every automated run; the Developer 2026-10-25 #11 "flights going
    # over angular waypoints and getting MUGGED because they slow down", 2026-10-25 15:33 #5 "once again, IDIOT WAYPOINTS"):
    # no lead route with a turn tighter than its speed allows (no hairpins, no SHARP kinks), no flown point turning
    # harder than ~4 g at NOE, no flight lead at NOE under 100 m/s with BETA in reach. The Developer's rolls (with the
    # other flight on), the 2026-10-24 ones, the 2026-10-25 coast one; the FAIL line fails the job, the SLOW one is expected.
    # (2026-10-26: THE WAYPOINT AUDIT, no zig-zag / target flapping / flying off a Laser-class group plainly ahead,
    # FlightNav.waypoint_sample; THE BARK AUDIT, no situational radio line aired against its precondition,
    # scripts/bark_context.gd + data/bark_context.json; docs/playtest_ljv2_2026-10-26.md)
    FLIGHT_AUDITS = ["PATH AUDIT PASS", "SLOW AUDIT PASS", "FOLLOW AUDIT PASS", "PLACE AUDIT PASS", "LOOP AUDIT PASS", "WAYPOINT AUDIT PASS", "BARK AUDIT PASS"]
    for nm, grade, seed, roll in [
            ("dev_coast_A", "A", 901723055, "zone:coast,start:pad,front:engaged,push:west2,find:none,arty:none,kill:assault,exit:shotdown,extra:none,rtb:home,wing:on"),
            ("n5_coast_B", "B", 1703121201, "zone:coast,start:pad,front:quiet,push:valley1,find:none,arty:conventional,kill:assault,exit:delayed,extra:none,rtb:home,wing:on"),
            ("n5_kitayama_C", "C", 3771978035, "zone:kitayama,start:farp,front:quiet,push:valley1,find:exact,arty:conventional,kill:assault,exit:bomb,extra:help,rtb:home,wing:on"),
            ("d24_coast_A", "A", 1807503852, "zone:coast,start:pad,front:hit,push:valley2,find:none,arty:none,kill:assault,exit:straggler,extra:help,rtb:home"),
            ("d24_kitayama_A", "A", 635975482, "zone:kitayama,start:pad,front:engaged,push:east2,find:vague,arty:none,kill:assault,exit:straggler,extra:help,rtb:home"),
            ("d25_coast_B", "B", 3150510982, "zone:coast,start:farp,front:engaged,push:west2,find:exact,arty:conventional,kill:assault,exit:shotdown,extra:none,rtb:home"),
            ("kitayama_valley3", "A", 777, "zone:kitayama,push:valley3,find:none,arty:none,wing:on")]:
        L.append(J("flight_audit_" + nm, "sortie", ["--mission=hunt_laser", "--auto=story", "--sortie-grade=" + grade, "--sortie-seed=%d" % seed,
                   "--sortie-roll=" + roll, "--invuln", "--tough", "--quit=420"], 1200, True, expect=FLIGHT_AUDITS, mission="hunt_laser"))
    for zone, seed in [("kitayama", 171), ("coast", 172), ("asagiri", 173)]:
        L.append(J("flight_audit_sd_" + zone, "sortie", ["--mission=search_destroy", "--auto=story", "--sortie-roll=zone:" + zone, "--sortie-seed=%d" % seed,
                   "--invuln", "--tough", "--quit=480"], 1200, True, expect=FLIGHT_AUDITS, mission="search_destroy"))
    # 2026-10-25 #3 "laser class are dead but still a waypoint here": the objective's Laser-class killed in the push: the
    # sortie goes straight on to the kill's own way out (StorySortie.objective_gone), no fix, no window, no dead waypoint.
    L.append(J("lj_nest_dead_early", "sortie", ["--mission=hunt_laser", "--auto=story", "--sortie-grade=B", "--sortie-seed=3150510982",
               "--sortie-roll=zone:coast,start:farp,front:engaged,push:west2,find:tracked,arty:al,kill:assault,exit:shotdown,extra:none,rtb:home",
               "--invuln", "--tough", "--nest-dead-at=125", "--quit=200"], 900, True, expect="straight on to kill_done", mission="hunt_laser"))
    # The Developer's playtests 2026-10-26 (player-debug_2026-10-26_08-15-26 / 18-55-56), their own seeds:
    # 08-15 #2 "waypoint here is pointing nowhere near the marker for the Laser-class (tracked)": THE ONE POINT (the lead's
    # "to": "@waypoint", Story._wp_to_tick): the PLACE AUDIT's "mark" check, her point within 300 m of the HUD's marker on
    # every Laser-class beat (the old role:nest.approach / role:nest.c "to" FAILS it: 1855 m off for 50 s); 18-55 #2 "the AL
    # chaff appears without the rounds being fired": THE AL SHELLS (Allies.fire_al): real rounds, the Laser-class shoot some
    # down (scattered early bursts), every cloud from a burst (AL AUDIT); 08-15 #1 / #3 the false "I'm hit" and "they're
    # eating me" (BARKTRUTH: scripts/bark_truth_test.gd, each case fails on the old triggers); 18-55 #3 "wingmates just
    # circle mindlessly when we've reached the line": THE LINE POSTS (scripts/line_posts.gd), the LINE AUDIT (--line-posts=off,
    # the old orbit over the line, FAILS it).
    LJ1026 = ["--mission=hunt_laser", "--auto=story", "--sortie-grade=A", "--sortie-seed=1249486102",
              "--sortie-roll=zone:coast,start:pad,front:engaged,push:valley2,find:tracked,arty:al,kill:assault,exit:shotdown,extra:none,rtb:home", "--invuln", "--tough"]
    L.append(J("lj_wp_marker", "sortie", LJ1026 + ["--quit=330"], 1200, True,
               expect=[r"re:PLACE AUDIT PASS.*\(([1-9]\d*) on a Laser-class beat", "beat find_tracked", "beat kill_in"], mission="hunt_laser"))
    L.append(J("lj_al_shells", "sortie", LJ1026 + ["--allog", "--quit=260"], 1200, True,
               expect=[r"re:AL AUDIT PASS: \d+ salvo\(s\), [1-9]\d* AL shells fired, [1-9]\d* shot down", r"re:ALSHELL [0-9.]+ shot at", "FIRE MISSION called"], mission="hunt_laser"))
    L.append(J("lj_bark_truth", "sortie", ["--mission=hunt_laser", "--auto=story", "--sortie-grade=A", "--sortie-seed=1249486102", "--invuln", "--bark-truth-test", "--quit=120"], 600, True,
               expect=["BARKTRUTH PASS", "BARKTRUTH hit_a_nothing PASS", "BARKTRUTH pod_a_empty PASS"], mission="hunt_laser"))
    L.append(J("lj_v2_line_posts", "sortie", ["--mission=hunt_laser_v2", "--auto=story", "--sortie-seed=1667145539",
               "--sortie-roll=zone:coast,start:pad,push:contested,arty:guns,kill:assault,exit:bomb,rtb:home", "--invuln", "--tough", "--quit=330"], 1200, True,
               expect=["LINE AUDIT PASS", r"re:LINEPOSTS [0-9.]+ exit_bomb: the flight on \d+ firing positions", "AL AUDIT PASS"], mission="hunt_laser_v2"))
    # #6 / #7 "nothing's happening, we cleared the wave" / "burn what, everything's dead": the bombers' hold is never left
    # quiet (StorySortie._hold_pace_tick: the beat's next wave brought on, then a stream from the valley); HOLDPACE DEAD AIR.
    L.append(J("lj_hold_pace", "sortie", ["--mission=hunt_laser", "--auto=story", "--sortie-grade=C", "--sortie-seed=2268446464",
               "--sortie-roll=zone:coast,start:post,front:quiet,push:valley1,find:tracked,arty:al,kill:assault,exit:delayed,extra:none,rtb:home",
               "--invuln", "--tough", "--hold-pace-log", "--quit=560"], 1200, True, expect="HOLDPACE DEAD AIR PASS", mission="hunt_laser"))
    # REVEAL ON FIRE (the Developer 2026-10-25: "satellites are tracking ... BETA reveal themselves as soon as they start
    # firing"; LaserNet.reveal_on_fire): FIND is one behaviour (the satellites track the area) and the guns always fire AL
    # and HE. A Laser-class group is on the HUD only after it has fired (REVEAL AUDIT PASS: never shown before, at least
    # one held off the HUD), a group revealed, the fire mission went in, the flight reached the kill.
    L.append(J("lj_reveal_on_fire", "sortie", ["--mission=hunt_laser", "--auto=story", "--sortie-grade=B", "--sortie-seed=5150",
               "--sortie-roll=zone:kitayama,start:farp,front:quiet,push:valley1,kill:assault,exit:bomb,extra:none,rtb:home",
               "--invuln", "--tough", "--radiolog", "--quit=520"], 1200, True,
               expect=["REVEAL AUDIT PASS", "beat find_tracked", "FIRE MISSION called", r"re:LASERREVEAL [0-9.]+ group \(blob \d+\) revealed: (fired|contact)", "beat kill_in"], mission="hunt_laser"))
    # (a "fired" reveal isn't required: when the AL clouds blind every group, none fires before the flight is in plain
    # sight of it, which is the chaff doing its job; the REVEAL AUDIT still fails any group shown before it fired)
    # The Developer's 2026-10-25 seeds (docs/sortie_modules.md "THE DESTROYER BUDGET, THE GENERAL ATTACK"): DGOAL CHECK (at most 35 %
    # of the Destroyer-class near a human after one: the general attack, not every one at the player; --dgoal-old FAILs) and POPIN
    # CHECK (no formation comes into sight inside 900 m of a human: the hold waves' "from" put down by the intercepting flight,
    # report 15-33-28 #6 "destroyers appeared out of nowhere"; --pop-clear=off FAILs).
    L.append(J("lj_dev_popin", "sortie", ["--mission=hunt_laser", "--auto=story", "--sortie-grade=B", "--sortie-seed=1703121201",
               "--sortie-roll=zone:coast,start:pad,front:quiet,push:valley1,find:tracked,arty:al,kill:assault,exit:delayed,extra:none,rtb:home",
               "--invuln", "--tough", "--dgoal-check", "--quit=1800"], 1500, True, expect=["POPIN CHECK PASS", "DGOAL CHECK PASS"], mission="hunt_laser"))
    L.append(J("lj_dev_magnet", "sortie", ["--mission=hunt_laser", "--auto=story", "--sortie-grade=A", "--sortie-seed=901723055", "--sortie-roll=zone:coast",
               "--invuln", "--tough", "--dgoal-check", "--quit=1800"], 1500, True, expect=["DGOAL CHECK PASS", "POPIN CHECK PASS"], mission="hunt_laser"))
    # LASERJAGD (NEW) (docs/laserjagd_v2.md, hunt_laser_v2): the streamlined hunt on the mission director, flown whole by
    # the autopilot (the test pilot can't die, so every stage is reached) on each grade, both zones, two seeds each (one
    # with the hold forced where the grade has one), with the stall watch. Every audit printed at the end must PASS:
    # the ROLL line, PATH / SLOW / FOLLOW / PLACE (scripts/flight_route.gd), the DESTROYER CAP (scripts/wave_director.gd),
    # the HOLD and RELIEF audits on a hold, STALL WATCH.
    # (2026-10-26, THE KILL DOCTRINE, scripts/kill_doctrine.gd: the lead calls STRIKE or GRIND for the kill and the wing
    # never sits on the ground in the herd: WING GROUNDED IN HERD AUDIT, no AI wingman up and on her feet with 6+ BETA
    # within 120 m for over 2 s in the kill; --kill-doctrine=old, the old kill on the legs, FAILS it)
    LJ2_AUDITS = ["re:ROLL laserjagd_v2 seed", "PATH AUDIT PASS", "SLOW AUDIT PASS", "FOLLOW AUDIT PASS", "PLACE AUDIT PASS", "LOOP AUDIT PASS", "WAYPOINT AUDIT PASS", "BARK AUDIT PASS", "DESTROYER CAP PASS",
                  "STALL WATCH PASS", "MISSION STATUS", "WING GROUNDED IN HERD AUDIT PASS", r"re:KILLDOCTRINE [0-9.]+ kill_in: (STRIKE|GRIND) by",
                  # (2026-10-26 late, THE KILL PRESSURE, scripts/kill_pressure.gd: every AI wing death readable and called first; the
                  # reinforcement trickle formed up far out of sight; the Laser-class groups' shields never clipping, docs/laserjagd_v2.md)
                  "FAIR DEATH AUDIT PASS", "TRICKLE AUDIT PASS", "SHIELD AUDIT PASS", "re:KILL TIME kill_in"]
    for grade, seeds in [("C", (4101, 4102)), ("B", (4201, 4202)), ("A", (4301, 4302)), ("S", (4401, 4402))]:
        for zone in ["kitayama", "coast"]:
            for k, seed in enumerate(seeds):
                hold = k == 1 and grade != "C"  # (the second seed of B / A / S: the hold forced, so its audits run)
                roll = "zone:" + zone + (",exit:hold" if hold else "")
                nm = "ljv2_%s_%s_%d" % (grade, zone, seed)
                L.append(J(nm, "sortie", ["--mission=hunt_laser_v2", "--auto=story", "--sortie-grade=" + grade, "--sortie-seed=%d" % seed, "--sortie-roll=" + roll,
                                          "--invuln", "--tough", "--stall-watch", "--stall-out=" + os.path.join(out, nm), "--radiolog", "--quit=1500"], 1800, True,
                           expect=LJ2_AUDITS + (["HOLD AUDIT PASS", "RELIEF AUDIT PASS"] if hold else []), mission="hunt_laser_v2"))
    # THE KILL DOCTRINE forced (the lead still calls it, the flight takes it up after the call): the strike's NOE runs over
    # the herd and the grind's push from a stand-off, each with every audit and WING GROUNDED IN HERD.
    for doc, zone, seed, ros in [("strike", "coast", 4202, "ACE/40/900,ACE/40/900,ACE/40/900,ACE/40/900"),
                                 ("grind", "kitayama", 4201, "ROOKIE/2,ROOKIE/2,ROOKIE/1,ROOKIE/3")]:
        nm = "ljv2_kill_" + doc
        L.append(J(nm, "sortie", ["--mission=hunt_laser_v2", "--auto=story", "--sortie-grade=B", "--sortie-seed=%d" % seed, "--sortie-roll=zone:" + zone,
                                  "--test-flight=" + ros, "--kill-doctrine=" + doc, "--invuln", "--tough", "--stall-watch", "--stall-out=" + os.path.join(out, nm),
                                  "--radiolog", "--orderlog", "--quit=1500"], 1800, True,
                   expect=LJ2_AUDITS + [r"re:KILLDOCTRINE [0-9.]+ kill_in: %s by forced" % doc.upper(), "the lead takes up %s" % doc.upper(),
                                        r"re:ORDER \d+ [0-9.]+ the kill doctrine %s: RELEASED" % doc.upper()], mission="hunt_laser_v2"))
    # THE KILL PRESSURE's anti-cheese check (docs/laserjagd_v2.md): a grind that never pushes in off its stand-off
    # (--grind-standoff) against the shields and the trickle: every audit still PASS (its KILL TIME line is the measure).
    nm = "ljv2_kill_standoff"
    L.append(J(nm, "sortie", ["--mission=hunt_laser_v2", "--auto=story", "--sortie-grade=B", "--sortie-seed=4201", "--sortie-roll=zone:kitayama",
                              "--test-flight=VETERAN/20/400,VETERAN/20/400,VETERAN/20/400,VETERAN/20/400", "--kill-doctrine=grind", "--grind-standoff",
                              "--invuln", "--tough", "--stall-watch", "--stall-out=" + os.path.join(out, nm), "--radiolog", "--quit=700"], 1500, True,
               expect=[a for a in LJ2_AUDITS if a != "MISSION STATUS"], mission="hunt_laser_v2"))  # (held at the stand-off it never gets there: no mission end)
    L.append(J("op_three_nests", "sortie", ["--mission=op_three_nests", "--auto=full", "--quit=900"], 900, True, mission="op_three_nests"))
    L.append(J("training", "sortie", ["--mission=training", "--auto=training", "--quit=900"], 900, True, mission="training"))
    # (the Developer's 0.6.7 report #4: killed by a landing after the debrief was called: no death, no after-action)
    L.append(J("aa_after_end", "sortie", ["--mission=hunt_laser", "--auto=story", "--sortie-seed=909", "--sortie-grade=C", "--invuln", "--tough", "--aa-die-after-end", "--quit=1800"], 1500, True,
               expect="AA AFTER END PASS", mission="hunt_laser"))
    L.append(J("aa_die_push", "sortie", ["--mission=hunt_laser", "--auto=story", "--sortie-seed=101", "--aa-die-at=push", "--aa-test", "--quit=1500"], 1200, True, mission="hunt_laser"))
    # MISCONDUCT (scripts/misconduct.gd, docs/misconduct.md): sustained fire on the army ends in the lockout; a fight's
    # incidental strays get one warning at most, and it lifts (the 0.6.3 playtest's headroom).
    # REFUGEE EXTRACTION's pace and the AI flight's reactions (the Developer 2026-10-21: "boring with nothing happening,
    # then confusing", "your squad needs to be a lot more aggressive and reactive"; tools/sortie/pace_audit.py): no
    # stretch over 45 s with no contact and no phase / objective event, the AI wing killing within 10 s of BETA
    # coming within 700 m of it; on the playtest's roll (report #16/#17) and a sea-threat fallback roll. And the last
    # convoy's boarding counted down (report #17: "the loading phase takes too long"; scripts/evac.gd board_left).
    # (2026-10-22, the Developer: the coast goes BY SEA, no buses: the playtest's bus roll moved to Kitayama's big town; the
    # sea roll is Minato by sea now, the 0.6.7 report's own roll, sea threat and all)
    for nm, seed, grade, roll in [("play", 482908137, "A", "zone:kitayama,start:pad,town:large,threat:one,support:none,comp:grapplers,exit:last,rtb:home"),
                                  ("sea", 505, "C", "zone:coast,start:pad,town:port,threat:sea,support:army,comp:none,exit:ships,rtb:home")]:
        L.append(J("refugee_pace_%s" % nm, "sortie", [], 2400, kind="cmd", cmd=[sys.executable, os.path.join(ROOT, "tools", "sortie", "pace_audit.py"),
                   "--run=" + os.path.join(out, "refugee_pace_%s_game.log" % nm), "--", "--mission=refugee_evac", "--auto=story", "--sortie-seed=%d" % seed,
                   "--sortie-grade=" + grade, "--sortie-roll=" + roll, "--invuln", "--tough", "--radiolog", "--quit=1500"], expect="PACE AUDIT PASS", mission="refugee_evac"))
    # The squad split into two elements (the Developer 2026-10-22; scripts/evac.gd _element_tick): Two and Three sent off
    # on a job of their own at least once (a CUT / PUSH), out from the SL (SQUAD SPLIT PASS), their orders paced.
    # (by road on Kitayama's big town; by sea at Minato: Two and Three cut toward the crowds walking down to the quay, cover it)
    for nm, roll in [("", "zone:kitayama,start:pad,town:large,threat:two,support:none,comp:none,exit:last,rtb:home"),
                     ("_coast", "zone:coast,start:pad,town:port,threat:two,support:none,comp:none,exit:ships,rtb:home")]:
        L.append(J("refugee_squad_two" + nm, "sortie", [], 2400, kind="cmd", cmd=[sys.executable, os.path.join(ROOT, "tools", "sortie", "pace_audit.py"),
                   "--run=" + os.path.join(out, "refugee_squad_two%s_game.log" % nm), "--", "--mission=refugee_evac", "--auto=story", "--sortie-seed=707",
                   "--sortie-grade=B", "--sortie-roll=" + roll, "--invuln", "--tough",
                   "--radiolog", "--orderlog", "--quit=1500"], expect="SQUAD SPLIT PASS", mission="refugee_evac"))
    L.append(J("refugee_boarding", "sortie", ["--mission=refugee_evac", "--auto=story", "--sortie-seed=482908137", "--sortie-grade=A", "--invuln", "--tough",
               "--sortie-roll=zone:kitayama,start:pad,town:large,threat:one,support:none,comp:grapplers,exit:last,rtb:home", "--quit=900"], 1500, True,
               expect="BOARDING over after", mission="refugee_evac"))
    # BY SEA on the coast (the Developer's 0.6.7 reports #6-#9, 2026-10-22: "for this map they should just go by ship"): the
    # report's own roll (Minato, B, the sea threat): no bus or truck, the crowds walk down to the quay, ship after ship takes
    # them out, the objective names the quay, Two and Three take jobs of their own (EVAC SEA VERDICT PASS, scripts/evac.gd).
    L.append(J("refugee_coast_ship", "sortie", ["--mission=refugee_evac", "--auto=story", "--sortie-seed=3971566141", "--sortie-grade=B", "--sortie-roll=zone:coast,strain:none", "--evac-events=none",
               "--invuln", "--tough", "--radiolog", "--quit=1300"], 1800, True, expect="EVAC SEA VERDICT PASS", mission="refugee_evac"))
    # REFUGEE v3 (the Developer 2026-10-23, scripts/evac_pressure.gd): the lulls (the pressure lets up after a peak: EVAC
    # LULL VERDICT), each event forced on its own (the laser window, the small Destroyer-class pack, the relief column:
    # EVAC EVENT VERDICT <kind> PASS), the Heavy Laser-class as the ship killer by sea (it charges on a ship).
    L.append(J("refugee_v3_lull", "sortie", ["--mission=refugee_evac", "--auto=story", "--sortie-seed=3971566141", "--sortie-grade=B", "--sortie-roll=zone:coast,strain:none",
               "--evac-events=none", "--invuln", "--tough", "--radiolog", "--quit=1300"], 1800, True, expect="EVAC LULL VERDICT PASS", mission="refugee_evac"))
    for ev, roll in [("lasers", "zone:coast,comp:trapped"), ("destroyers", "zone:kitayama,comp:none"), ("relief", "zone:kitayama,support:none")]:
        L.append(J("refugee_ev_%s" % ev, "sortie", ["--mission=refugee_evac", "--auto=story", "--sortie-seed=515", "--sortie-grade=B", "--sortie-roll=%s,strain:none" % roll,
                   "--evac-events=" + ev, "--invuln", "--tough", "--radiolog", "--quit=1300"], 1800, True, expect="EVAC EVENT VERDICT %s PASS" % ev, mission="refugee_evac"))
    L.append(J("refugee_hl_ships", "sortie", ["--mission=refugee_evac", "--auto=story", "--sortie-seed=616", "--sortie-grade=B", "--sortie-roll=zone:coast,start:station,strain:heavy",
               "--evac-events=none", "--invuln", "--tough", "--radiolog", "--quit=900"], 1500, True, expect="HEAVY LASER-CLASS charging on ship", mission="refugee_evac"))
    # THE NEW STRAINS across the sorties (data/sorties/strains.json): their odds per type and grade (STRAIN ODDS PASS), and one
    # forced into each type: spawned, called in flight (STRAINS in this sortie / STRAIN ... spot lines).
    L.append(J("sortie_strain_odds", "validate", ["--strain-odds", "--n=400"], 900, expect="STRAIN ODDS PASS"))
    L.append(J("brief_voices", "validate", ["--brief-voice-audit"], 600, expect="BRIEF VOICE AUDIT: PASS"))  # (each briefing in its briefer's own voice)
    # THE ROLLED GRADE (LASERJAGD (NEW), scripts/sortie_grade.gd): the roll sampled for four rookies, mixed flights, four
    # aces, after a loss and after an S against the targets; the briefed estimate; the FINAL grade from the bad rolls that
    # happened; the payout's maths (scripts/sortie_payout.gd) against the commissary's prices.
    L.append(J("ljv2_grade_roll", "validate", ["--grade-roll-test", "--n=6000"], 600, expect=["GRADE ROLL PASS", "HARDSHIP PASS", "PAYOUT PASS"]))
    # THE DESTROYER BUDGET (the Developer 2026-10-25: a handful a wave, one set-piece charge at most; SortieGen._destroyer_budget):
    # every type and grade, N seeds; fails on a wave over the handful (5), two set-pieces in a sortie, a set-piece over 40.
    L.append(J("destroyer_census", "validate", ["--destroyer-census", "--n=150"], 900, expect="DESTROYER CENSUS PASS"))
    for nm, mission, grade, sx, want in [("lj_strain_heavy", "hunt_laser", "A", "heavy", "STRAINS in this sortie: 1 Heavy Laser-class"),
                                          ("sd_strain_fort", "search_destroy", "S", "fort", "STRAINS in this sortie: 0 Heavy Laser-class, a Fort-class"),
                                          ("cw_strain_heavy", "captain_wing", "C", "heavy", "STRAINS in this sortie: 1 Heavy Laser-class"),
                                          ("refugee_strain_both", "refugee_evac", "S", "both", "STRAINS in this sortie: 1 Heavy Laser-class, a Fort-class")]:
        L.append(J(nm, "sortie", ["--mission=" + mission, "--auto=story", "--sortie-seed=717", "--sortie-grade=" + grade, "--sortie-roll=strain:" + sx,
                   "--invuln", "--tough", "--radiolog", "--quit=900"], 1500, True, expect=want, mission=mission))
    # (report #6, "the road out should actually be a road for the buses": every bus town's main road out 95 % on the roads and
    # every point it turns at on one; tools/sortie/evac_roads.gd, the by-sea coast skipped)
    L.append(J("refugee_evac_roads", "static", [], 600, kind="cmd", cmd=[GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "-s", "tools/sortie/evac_roads.gd", "--", "--x"],
               expect="EVAC ROADS PASS"))
    L.append(J("misconduct_ff_army", "sortie", ["--mission=refugee_evac", "--auto=story", "--sortie-seed=101", "--sortie-roll=zone:kitayama", "--conduct-test=ff_army", "--conduct-log", "--quit=600"], 900, True,
               expect="REMOTE LOCKOUT on my machine", mission="refugee_evac"))
    L.append(J("misconduct_ff_incidental", "sortie", ["--mission=refugee_evac", "--auto=story", "--sortie-seed=101", "--invuln", "--tough", "--conduct-test=ff_incidental", "--conduct-log", "--quit=420"], 900, True,
               expect="friendly-fire warning lifted on my screen", mission="refugee_evac"))
    # 0.6.7 report #3 ("FF warning not going away", THE CAPTAIN'S WING, solo): the army fired on till the first
    # warning, then held: the WATCH YOUR FIRE banner must leave the screen when its time runs out (it used to stay
    # drawn for good: the overlay stopped redrawing with it still up), and the warning lift.
    L.append(J("misconduct_ff_burst_cw", "sortie", ["--mission=captain_wing", "--auto=story", "--sortie-grade=C", "--sortie-seed=2307273102",
               "--sortie-roll=zone:coast,start:farp,main:grapplers,comp:charge2,extra:none,rtb:home", "--invuln", "--tough",
               "--conduct-test=ff_burst", "--conduct-log", "--quit=300"], 900, True, expect="MISCONDUCT TEST ff_burst PASS", mission="captain_wing"))
    # (the Developer's 0.6.7 report #8, "can't shoot tanks off the buses": Tank-class put on a bus in a bus zone, my
    # rounds at each where it clings must kill it; then strays into the bus count as friendly fire. scripts/misconduct.gd)
    L.append(J("refugee_bus_clingers", "sortie", ["--mission=refugee_evac", "--auto=story", "--sortie-seed=101", "--sortie-roll=zone:kitayama", "--invuln", "--tough",
               "--conduct-test=bus_clingers", "--conduct-log", "--quit=330"], 900, True, expect="BUS CLINGERS PASS", mission="refugee_evac"))
    # --- debug scenes (a short look each)
    # (scenes whose own check needs scripted keys: their jobs below; a bare look would print the check's FAIL)
    scripted = {"grab_right_leg", "grab_left_leg", "retro_burn", "retro_burn_boost", "hand_sword_gun", "hand_shield_sword", "hand_sword_2h", "hand_sword_dual"}
    for p in load("data/debug_scenes.json")["presets"]:
        if p["id"] in scripted:
            continue
        L.append(J("dbg_%s" % p["id"], "debug", ["--debug-scene=" + p["id"], "--quit=30"], 240, True))
    # THE HIVE'S TUNNELS (scripts/hive_tunnels.gd, docs/maps/hive_tunnels.md): along every bore's axis a TSF stands in
    # free space on its own floor (no false walls at the kit's joints), every named point on a floor; then a run
    # down a drift (Shift + W for 20 s: the floors, slopes and walls held, nothing thrown out of the stab)
    L.append(J("hive_tunnels_check", "debug", ["--debug-scene=hive_tunnels", "--tunnel-check", "--quit=3"], 240, True,
               expect="TUNNEL CHECK PASS"))
    L.append(J("hive_tunnels_run", "debug", ["--debug-scene=hive_tunnels", "--start=mid_drift", "--realkeys=W@1+20,Shift@1+20", "--tunnel-watch", "--quit=22"], 240, True,
               expect="TUNNEL WATCH PASS"))
    # THE TUNNELS' BETA (scripts/tunnel_nav.gd, scripts/tunnel_swarm.gd, docs/maps/hive_tunnel_swarm.md): the swarm test's
    # waves through the graph at an invulnerable player: every one brought into its prey's chamber or bore, none ever in the
    # rock or a level off its floor, the Destroyer-class never in a cramped bore (TUNNEL SWARM CHECK PASS); the same down
    # the chimney; and the guns held on the nearest one: rounds kill them, the rock stops the rest (TUNNEL FIRE PASS).
    L.append(J("hive_tunnel_swarm_check", "debug", ["--debug-scene=hive_tunnels_swarm", "--invuln", "--tunnel-swarm-check=100", "--quit=102"], 400, True,
               expect="TUNNEL SWARM CHECK PASS"))
    L.append(J("hive_tunnel_swarm_chimney", "debug", ["--debug-scene=hive_tunnels_swarm_chimney", "--invuln", "--tunnel-swarm-check=80", "--quit=82"], 400, True,
               expect="TUNNEL SWARM CHECK PASS"))
    L.append(J("hive_tunnel_swarm_fire", "debug", ["--debug-scene=hive_tunnels_swarm", "--invuln", "--tunnel-aim", "--realkeys=LMB@12+20", "--tunnel-fire-check=33", "--quit=35"], 300, True,
               expect="TUNNEL FIRE PASS"))
    # THE FPS BENCHMARK (scripts/fps_bench.gd, the FPS / PERFORMANCE scenes): each preset briefly, the whole flow:
    # the warm-up lock, GO, the run (the auto route's end by its duration, the free play's by --bench-end), the
    # results and the results file written (its test folder): BENCH FLOW PASS.
    for p in load("data/debug_scenes.json")["presets"]:
        if "bench" in p:
            end = "--bench-duration=8" if "auto" in p["bench"] else "--realkeys=F10@8"  # (free play: the real F10 key ends it)
            L.append(J("bench_%s" % p["id"], "debug", ["--debug-scene=" + p["id"], "--bench-test", "--bench-warm=2", end, "--quit=120"], 400, True,
                       expect="BENCH FLOW PASS"))
    # The POTATO preset (very weak PCs: EFFECTS & ANIMATION POTATO's HUD / crew / shadow / gore rates, the integer-scaled
    # ~480x270 world view, no scatter): the fly-through and the hold wave flown at it, the whole flow, no script errors.
    for sid in ["bench_flythrough", "bench_lj_hold"]:
        L.append(J("bench_potato_%s" % sid[6:], "debug", ["--debug-scene=" + sid, "--quality=potato", "--bench-test", "--bench-warm=2", "--bench-duration=8", "--quit=120"], 400, True,
                   expect="BENCH FLOW PASS"))
    # THE CATCH-UP GUARD (scripts/frame_guard.gd): the full battle in real time (not --fixed-fps) on a CPU slowed to
    # ~2.5x its cost a tick (--cpu-scale: heavy ticks, the laptop's case), one frame stalled 200 ms: the cap must be
    # the heavy one (2) and the stall dropped, not paid back over the next frames (the multi-tick spiral).
    L.append(J("spiral_guard", "debug", ["--debug-scene=stress_full_battle", "--cpu-scale=2.5", "--spiral-test=15", "--quit=30"], 400, False,
               expect="SPIRAL TEST PASS"))
    # PERF GUARD (tools/perf_guard.py): the fly-through and the full battle, 2 runs each on their fixed seeds, the
    # median CPU frame times, lows, worst, frames over 25 / 33 ms, load and memory against data/perf_baseline.json.
    # Its own group, run last and alone (serial): --groups perf for it on its own.
    L.append(J("perf_guard", "perf", [], 3600, kind="cmd", cmd=[sys.executable, os.path.join(ROOT, "tools", "perf_guard.py"), "--runs", "2", "--wait", "180",
                                                             "--out", os.path.join(out, "perf_guard")], expect="PERF GUARD PASS"))
    # The build cache (scripts/build_cache.gd): the mission loaded twice in one run (--reload-at), the second load must
    # find every deterministic build cached (BUILDCACHE SECOND LOAD PASS), and each hit is checked against a fresh build
    # byte for byte (--build-cache-verify: a mismatch prints a FAIL). The run's own test folder: no real cache touched.
    L.append(J("cache_twice_corridor", "debug", ["--debug-scene=gun_range_beta", "--reload-at=3", "--build-cache-test", "--build-cache-verify", "--quit=6"], 400, True,
               expect="BUILDCACHE SECOND LOAD PASS"))
    L.append(J("cache_twice_kitayama", "debug", ["--mission=hunt_laser", "--auto=story", "--sortie-roll=zone:kitayama", "--sortie-seed=101", "--reload-at=3",
                                                 "--build-cache-test", "--build-cache-verify", "--quit=6"], 600, True, expect="BUILDCACHE SECOND LOAD PASS", mission="hunt_laser"))
    L.append(J("cache_twice_asagiri", "debug", ["--mission=search_destroy", "--auto=story", "--sortie-roll=zone:asagiri", "--sortie-seed=173", "--reload-at=3",
                                                "--build-cache-test", "--build-cache-verify", "--quit=6"], 600, True, expect="BUILDCACHE SECOND LOAD PASS", mission="search_destroy"))
    L.append(J("cache_twice_captain", "debug", ["--mission=captain_wing", "--auto=story", "--sortie-grade=C", "--sortie-seed=616", "--reload-at=3",
                                                "--build-cache-test", "--build-cache-verify", "--quit=6"], 600, True, expect="BUILDCACHE SECOND LOAD PASS", mission="captain_wing"))
    # CQB (the Developer's 2026-10-19 sword / shield notes; SwordCqb's --sword-test): the swords drawn and put away
    # per hand (5, 5 + LMB / RMB / both, real keys); a cut's way locked once chosen (an up-drag, then the view turned:
    # still the overhead, straight down the middle); the one-handed backhand from the far side; a Tank-class on the
    # hull scraped off by the blade with the shield in the other hand and nothing pressed.
    L.append(J("cqb_draw", "debug", ["--debug-scene=sword_dual", "--sword-test=draw", "--gesturelog", "--realkeys=" + ",".join([
        "5@1+0.3", "RMB@1.05+0.1", "5@3.5+0.3", "LMB@3.55+0.1", "5@6+0.3", "RMB@6.05+0.1", "5@9+0.3", "LMB@9.05+0.1", "5@12+0.3", "LMB@12.05+0.1",
        "5@14.5+0.3", "RMB@14.55+0.1", "5@17+0.3", "LMB@17.05+0.1", "5@20.5", "5@23+0.3", "LMB@23.05+0.2", "RMB@23.07+0.2", "5@26"]), "--quit=30"], 300, True,
        expect="SWORD TEST draw PASS"))
    L.append(J("cqb_lock", "debug", ["--debug-scene=sword_dummy", "--sword", "--sword-test=lock", "--realkeys=LMB@3+1.0", "--sword-drag-seq=0,0@0;0,60@0.1;300,60@0.6", "--quit=6"], 240, True,
               expect="SWORD TEST lock PASS"))
    L.append(J("cqb_overhead", "debug", ["--debug-scene=sword_dummy", "--sword", "--sword-test=overhead", "--realkeys=LMB@3+1.0", "--sword-drag=0,0", "--quit=6"], 240, True,
               expect="SWORD TEST overhead PASS"))
    L.append(J("cqb_backhand", "debug", ["--debug-scene=sword_dummy", "--shield", "--sword", "--sword-test=backhand", "--realkeys=LMB@3+0.8", "--sword-drag=60,0", "--quit=6"], 240, True,
               expect="SWORD TEST backhand PASS"))
    L.append(J("cqb_hull_scrape", "debug", ["--debug-scene=shield_sword_hull", "--swordlog", "--quit=12"], 240, True, expect="SWORD scraped one off"))
    # The HAND-CARRIED Type-79 (docs/cqb_module.md, 2026-10-20): in hand from the launch, 5 leaves it there, it cuts, the
    # Type-92 blocks beside it, the 2H grip switches, and the wingman with the same hands fights with it (never firing that hand).
    for hj, scene, keys, tag in [("gun", "hand_sword_gun", "5@2+0.2,RMB@3+0.8", "right"), ("shield", "hand_shield_sword", "5@2+0.2,LMB@3+0.8,RMB@5+1.0", "left_shield"),
                                 ("2h", "hand_sword_2h", "5@2+0.2,LMB@3+0.8,MMB@6.5,MMB@8.5", "right_two"), ("dual", "hand_sword_dual", "5@2+0.2,LMB@3+0.8", "both")]:
        L.append(J("cqb_hand_" + hj, "debug", ["--debug-scene=" + scene, "--sword-test=hand", "--swordlog", "--meleelog", "--realkeys=" + keys, "--quit=15"], 300, True,
                   expect="SWORD TEST hand_%s PASS" % tag))
    # The BETA lineup (docs in scripts/debug_scenes.gd "lineup"): five kinds frozen in a row (no AI), then their death.
    L.append(J("beta_lineup", "debug", ["--debug-scene=beta_lineup", "--lineup-test", "--quit=14"], 240, True, expect="LINEUP death PASS"))
    # LJ round 3 report #2: a TSF hovering low over Grapplers, a swipe that would have killed it: swatted down,
    # alive, the beating (the hatch timer) begun (GSWAT lines, main.gd _on_player_hit).
    L.append(J("grappler_hover_swat", "debug", ["--debug-scene=grappler_hover_swat", "--grapplog", "--quit=25"], 240, True, expect="GSWAT PASS"))
    # CHAFF REFRACTION (the Developer 2026-10-22): a Laser-class charging on you (not invulnerable) with chaff between:
    # it still fires, refracted on the cloud, twice (its recharge between), and you take nothing (CHAFFREFRACT lines).
    L.append(J("chaff_refract", "debug", ["--debug-scene=chaff_refract", "--quit=21"], 300, True, expect="CHAFFREFRACT chaff_refract PASS: refracted 2"))
    # On foot: the pilot's own boots walking and running, someone else's by distance, back aboard
    # the TSF's stomp, out again (FOOTTEST stage lines; SFX foot_* / footrun_* / mech_step).
    # The Destroyer-class collision model (scripts/dimpact_test.gd): rams at 40/70/100% of its top speed into a
    # standing, fleeing and charging TSF, a glancing blow, a blow while down, from above at four sink rates, an AI
    # wingman; a pod in its path (crushed) and off it (it doesn't turn for it; the small BETA go for the pod).
    L.append(J("dimpact_rams", "debug", ["--debug-scene=destroyer_impact", "--dimpact-test", "--quit=500"], 600, True, expect="DTEST SUMMARY PASS"))
    L.append(J("dimpact_pod_on", "debug", ["--debug-scene=destroyer_impact", "--dimpact-test=pod_on", "--quit=200"], 300, True, expect="DTEST POD pod_on PASS"))
    # NOE OVER GRAPPLERS (scripts/gimpact_test.gd, the Developer 2026-10-25: fast TSFs stopped dead clipping a Grappler's
    # head): over its shoulders / crown or glancing off it at NOE speed, deflected (15-35% of the speed lost, hurt) and
    # flying on; square on into its body low, stopped; into a mass, knocked flat; clear over the crown, nothing. The old
    # contact (--gcontact=old: the full-height cylinder, reflected) must fail it.
    L.append(J("noe_over_grapplers", "debug", ["--debug-scene=noe_over_grapplers", "--gimpact-test", "--quit=120"], 400, True, expect="GTEST SUMMARY PASS"))
    L.append(J("noe_over_grapplers_old", "debug", ["--debug-scene=noe_over_grapplers", "--gimpact-test", "--gcontact=old", "--quit=120"], 400, True,
               expect="GTEST A/B: the old contact BREAKS"))
    # EJECTION v2 (scripts/eject_pod.gd, the Developer 2026-10-22): the rear exit on a full burn lands 85-95 m back, its
    # apex under 20 m, outside the self-destruct's 75 m (EJECTV2 LANDED ... PASS); the jam: two pulls jam (the charges fire,
    # the block stays), one inside EJECT_RETRY is refused, the next gets out; an AI wingmate's pod the same arc.
    L.append(J("eject_v2_flight", "debug", ["--debug-scene=eject_v2", "--quit=12"], 300, True, expect="burn 1.0: PASS (after 0 jams, 0 too soon)"))
    L.append(J("eject_v2_jam", "debug", ["--debug-scene=eject_v2_jam", "--quit=12"], 300, True, expect="PASS (after 2 jams, 1 too soon)"))
    L.append(J("eject_v2_wing", "debug", ["--debug-scene=eject_v2_wing", "--quit=12"], 300, True, expect="EJECTV2 WING 02 PASS"))
    # THE POD BREACH (the Developer 2026-10-26: "the pod breaching scene should play when you've ejected and are still in
    # your pod"): ejected, landed, Tank-class at the pod, its armour gives, they're in: the machine breach's scene from the
    # seat (HatchCam's pod tear), BreachScene's drag-out on the pod, one death, POD BREACHED; a wingmate's the same, on
    # your DATALINK inset with the wing's reactions (PODBREACH lines).
    L.append(J("pod_breach_scene", "debug", ["--debug-scene=pod_breach_fp", "--breachlog", "--quit=20"], 300, True,
               expect=["PODBREACH pod_breach_fp me PASS", "POD EATEN at", "the breach scene", "HATCH CAM: the pod's front torn open"]))
    L.append(J("pod_breach_scene_wing", "debug", ["--debug-scene=pod_breach_wing", "--quit=26"], 300, True,
               expect=["PODBREACH pod_breach_wing wing:2 PASS", "POD BREACHED 02: dragged out of the pod"]))
    L.append(J("dimpact_pod_off", "debug", ["--debug-scene=destroyer_impact", "--dimpact-test=pod_off", "--quit=200"], 300, True, expect="DTEST SMALL PASS"))
    # The free hands' grab (scripts/hand_grab.gd, the Developer's playtest 2026-10-19 notes #2 / #3): the RIGHT hand
    # (its rifle holstered by H + RMB) tears Tank-class off the front of the right leg (the shin: the TSF bends down) and
    # off the left arm; the LEFT hand low on its own leg and across to the right arm, refused its own arm (the right takes it).
    L.append(J("grab_right_leg", "debug", ["--debug-scene=grab_right_leg", "--swordlog", "--realkeys=H@2.5+0.5,RMB@2.6,RMB@4.5+0.6,RMB@7.5+0.6,RMB@10.5+0.6", "--quit=15"], 300, True,
               expect="GRABTEST grab_right_leg right_hand PASS"))
    L.append(J("grab_left_leg", "debug", ["--debug-scene=grab_left_leg", "--swordlog", "--realkeys=LMB@3+0.6,LMB@6+0.6,LMB@9+0.6,LMB@13+0.6,RMB@15.5+0.6", "--quit=20"], 300, True,
               expect="GRABTEST grab_left_leg left_low_own_arm PASS"))
    # C C's freefall and C again's RETRO-BURN (PilotMech.retro_relight, the Developer's playtest note #12): a true dead
    # drop after the cut (C still held from the double tap no longer dives / brakes unseen), the relit units driving it
    # down on their own thrust (no boost heat) and flaring it onto the legs; with Shift held the boost's heat applies.
    L.append(J("retro_burn", "debug", ["--debug-scene=retro_burn", "--realkeys=C@3,C@3.12,C@5+20", "--gesturelog", "--quit=26"], 300, True,
               expect="RETROTEST retro_burn cut_then_retro PASS"))
    L.append(J("retro_burn_boost", "debug", ["--debug-scene=retro_burn_boost", "--realkeys=C@3,C@3.12,C@5+20,Shift@5.5+3", "--quit=26"], 300, True,
               expect="RETROTEST retro_burn_boost retro_with_boost PASS"))
    # THE HARD DASH (scripts/hard_dash.gd, docs/hard_dash.md; the Developer 2026-10-25): Left Alt + a way on the legs, real
    # keys: each way's distance and propellant, one press swallowed mid-dash (HDTEST four_ways); ten chained, no heat (hd_chain); four Tank-class on
    # the hull and three dashes: fewer clinging after (clingers_shed); the sword's boosted attacks by the double tap and
    # by the hard dash, the same attack each way (SWORD TEST hdlunge); the AI wing by PILOT CLASS: the ACE's well-judged
    # dashes against the ROOKIE's (HDAI by_class).
    L.append(J("hd_distance", "debug", ["--debug-scene=hard_dash_range", "--hdlog", "--gesturelog", "--realkeys=Alt@2+0.4,W@2.1+0.2,Alt@2.5+0.4,D@2.6+0.2,"
               "Alt@9+0.4,S@9.1+0.2,Alt@15+0.4,A@15.1+0.2,Alt@21+0.4,D@21.1+0.2", "--quit=30"], 300, True, expect="HDTEST hard_dash_range four_ways PASS"))
    L.append(J("hd_chain", "debug", ["--debug-scene=hard_dash_chain", "--hdlog", "--realkeys=Alt@2+0.3,D@2.05+0.15,Alt@5+0.3,A@5.05+0.15,Alt@8+0.3,D@8.05+0.15,Alt@11+0.3,A@11.05+0.15,Alt@14+0.3,D@14.05+0.15,Alt@17+0.3,A@17.05+0.15,Alt@20+0.3,D@20.05+0.15,Alt@23+0.3,A@23.05+0.15,Alt@26+0.3,D@26.05+0.15,Alt@29+0.3,A@29.05+0.15", "--quit=36"], 300, True,
               expect="HDTEST hard_dash_chain chain PASS"))
    L.append(J("hd_hover", "debug", ["--debug-scene=hard_dash_hover", "--hdlog", "--realkeys=Alt@2+0.4,W@2.1+0.2,Alt@8+0.4,S@8.1+0.2,"
               "Alt@14+0.4,A@14.1+0.2,Alt@20+0.4,D@20.1+0.2", "--quit=30"], 300, True, expect="HDTEST hard_dash_hover air_four_ways PASS"))
    L.append(J("hd_noe", "debug", ["--debug-scene=hard_dash_noe", "--hdlog", "--realkeys=W@1+7.8,Alt@3+0.4,D@3.1+0.2,Alt@9+0.4,S@9.1+0.2,W@10+12,"
               "Alt@13.5+0.4,A@13.6+0.2,Alt@19.5+0.4", "--quit=25"], 300, True, expect="HDTEST hard_dash_noe noe_slams PASS"))
    L.append(J("hd_noe_turned", "debug", ["--debug-scene=hard_dash_noe_turned", "--hdlog", "--realkeys=Q@3+0.25,D@3+0.25,Alt@6+0.4,W@6.1+0.2", "--quit=10"], 120, True, expect="HDTEST hard_dash_noe_turned noe_turned PASS"))
    L.append(J("hd_clingers", "debug", ["--debug-scene=hard_dash_clingers", "--hdlog", "--realkeys=Alt@3+0.4,D@3.1+0.2,Alt@9+0.4,A@9.1+0.2,Alt@15+0.4,D@15.1+0.2",
               "--quit=24"], 300, True, expect="HDTEST hard_dash_clingers clingers_shed PASS"))
    L.append(J("cqb_hd_lunge", "debug", ["--debug-scene=sword_dummy", "--sword", "--sword-test=hdlunge", "--swordlog", "--hdlog", "--realkeys="
               "W@3,W@3.15,LMB@3.25,S@6,S@6.15,LMB@6.25,A@9,A@9.15,LMB@9.25,D@12,D@12.15,LMB@12.25,"
               "Alt@15+0.3,W@15.05+0.1,LMB@15.2,Alt@21.5+0.3,S@21.55+0.1,LMB@21.7,Alt@28+0.3,A@28.05+0.1,LMB@28.2,Alt@34.5+0.3,D@34.55+0.1,LMB@34.7",
               "--quit=40"], 300, True, expect="SWORD TEST hdlunge PASS"))
    L.append(J("hd_ai_by_class", "debug", ["--debug-scene=hard_dash_wing", "--wing-immortal", "--wingdodgelog", "--quit=88"], 420, True,
               expect="HDAI hard_dash_wing by_class PASS"))
    L.append(J("foot_steps", "debug", ["--debug-scene=board_tsf", "--footstep-test", "--inputlog", "--quit=60"], 240, True, expect="FOOTTEST done"))
    # BOARDING B, the belly shaft hoist (docs/cockpit_access_eject_rescue.md, 2026-10-23; scripts/boarding_b.gd): G out
    # (the kneel, the belly, down the cable, on foot, the machine left knelt and shut), G back in (the walk, up the
    # cable, the seat, the seal, the stand-up): every stage checked (BOARDING B CHECK lines); the old platform lift still
    # boards and gets out behind --board=lift; the mission-start embark on the pad and in the hangar (the rookies too).
    L.append(J("boarding_b", "debug", ["--debug-scene=gun_range_empty", "--boarding-b-test", "--quit=40"], 300, True, expect="BOARDING B TEST: PASS"))
    # THE 120 mm SLUG (the elephant gun, 2026-10-25): one test slug down each lane of the SLUG RANGE: a Destroyer-class
    # killed head on through its crest and gone through, five small ones in a line, two Grapplers, a Laser-class; the
    # ones behind each lane still standing (SLUG120 CHECK).
    L.append(J("slug120_check", "debug", ["--debug-scene=slug120_range", "--aplog", "--quit=14"], 300, True, expect="SLUG120 CHECK PASS"))
    L.append(J("foot_steps_lift", "debug", ["--debug-scene=board_tsf", "--footstep-test", "--board=lift", "--quit=45"], 240, True, expect="FOOTTEST done"))
    L.append(J("embark_story_01", "debug", ["--mission=story_01", "--embark", "--quit=16"], 300, True, expect="EMBARK embark done at 12.3 s (phase mech) (boarding B)"))
    L.append(J("embark_hangar", "debug", ["--mission=tutorial_02", "--embark", "--quit=20"], 300, True, expect="(6 rookies, boarding B)"))
    # --- lounge and the other tests
    # (THE OLD LOUNGE RETIRED 2026-11-16, archive/mothballed/2026-11-16/. Its lobby tests that drive shared code run on the
    # iso base now (scripts/iso_net_tests.gd "lobby", ChibiLobby passes the flags on): fallen, boardtalk, moods, chatround-*,
    # briefing-*, pause-lounge, bugnote-lounge, devflags-briefing, lounge-cancel (soloc). Retired for good, they tested
    # the old 2D lounge's own rooms and UI: lounge-tour/walk/board/watch/hangar/mates/seats/cast/roster/callsign/hall/lobby
    # (+ the 2d / h3c builds), tvduck, tvch, terminal, flight, flight2, cast-room (+ news, prologue), wing, roster3, zero,
    # newgame, funeral_room, romance-follow. The iso base's own tests (--nav-test, --hall-test, --cast-iso-test,
    # --outfit-test, --follow-test ...) are windowed screenshot checks that don't finish headless, so they're not here yet.
    # The old jobs are in the tag checkpoint-pre-old-lounge-mothball-2026-11-16.)
    # The card table and the pool table in the iso base (scripts/iso_net_tests.gd: the scene goes before the --).
    iso = [GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "res://scenes/chibi_lobby.tscn", "--"]
    L.append(J("bb-sim", "lounge", [], 300, kind="cmd", cmd=iso + ["--iso-test-bb=sim:" + sh, "--bb-sim=300"]))  # BETA-BASH: bot vs bot through the rules
    L.append(J("bb-solo", "lounge", [], 420, kind="cmd", cmd=iso + ["--iso-test-bb=solo:" + sh]))  # BETA-BASH: a game vs the bot at the rec room's card table
    L.append(J("pool-sim", "lounge", [], 600, kind="cmd", cmd=iso + ["--iso-test-pool=sim:" + sh, "--pool-sim=40"]))  # 8-ball: bot vs bot, 1v1 and 2v2, rules + determinism
    L.append(J("pool-solo", "lounge", [], 900, kind="cmd", cmd=iso + ["--iso-test-pool=solo:" + sh]))  # 8-ball: a 1v1 and a 2v2 vs bots at the pool table
    L.append(J("lounge-cancel", "lounge", [], 200, kind="cmd", cmd=iso + ["--iso-test-sortie=soloc:" + sh], expect="CANCEL TEST soloc: PASS"))  # CANCEL SORTIE: mid-briefing, in the countdown
    L.append(J("lounge-fallen", "lounge", ["--lounge-test-fallen=" + sh], 300))  # the death records, the cast's memories of them (Fallen.test_steps)
    L.append(J("lounge-boardtalk", "lounge", ["--lounge-test-boardtalk=" + sh, "--chat-nokey"], 300, expect="BOARDTALK PASS"))  # a WING pick unprimed vs primed: the pilots' lines and chat prompt (CharChat.board_talk_steps)
    # SORTIES FLOWN and the pilot moods / earned traits (scripts/pilot_mood_test.gd): the record, grief and its decay, the
    # trait rolls, the prompt's digest and state of mind, the canned lines naming the dead; canned and mock chat
    L.append(J("lounge-moods", "lounge", ["--lounge-test-moods=" + sh, "--chat-nokey"], 300, expect="MOODS TEST DONE 0 failed"))
    L.append(J("lounge-moods-mock", "lounge", ["--lounge-test-moods=" + sh, "--chat-nokey", "--chat-mock"], 300, expect="MOODS TEST DONE 0 failed"))
    # The 2026-10-22 chat round (scripts/chat_round_test.gd): the prompt's TOPIC HOOKS + topic memory + validator, the TALK
    # MENU, the DEV keepsake-photo gift + the hangar's COCKPIT PHOTO, a partner coming over (accept / later / decline).
    gcast0 = "--test-cast=MUFFIN:female,BISCUIT:male,MOCHI:female"
    for case, more in [("hooks", ["--chat-mock", "--chat-hour=2"]), ("menu", []), ("gift", []), ("approach", [])]:
        L.append(J("chatround-" + case, "lounge", ["--lounge-test-chatround=%s:%s" % (case, sh), "--chat-nokey", gcast0] + more, 400,
                   expect="CHATROUND %s DONE 0 failed" % case))
    # The tactical briefing in the iso base (IsoNetTests._briefing_steps): primed, sat, every step, one back, the rest skipped.
    for m in ["prologue_01", "tutorial_02", "story_01", "story_02", "hunt_laser", "captain_wing", "search_destroy"]:
        L.append(J("briefing-%s" % m, "lounge", ["--briefing-test=%s:%s" % (m, sh)], 600, expect="BRIEFING TEST %s: PASS" % m))
    L.append(J("briefing-welcome", "lounge", ["--briefing-test=line_cull+welcome:%s" % sh], 600, expect="BRIEFING TEST line_cull: PASS"))  # (Capt. Kurenai welcomes a newcomer, then Col. Kuze briefs: each figure talks in its own steps only)
    L.append(J("pause-lounge", "lounge", [], 300, kind="cmd", cmd=iso + ["--pause-test-lounge=" + sh], expect="PAUSE TEST: PASS"))  # (the base's Esc menu)
    # Dating (scripts/lounge_romance.gd test_steps, run on the iso base's IsoRomance by IsoNetTests: --romance-test passes through)
    for case in ["ask", "herkia", "mekia", "rules"]:
        # (--invuln --tough: the test pilot mustn't fly into the ground on the way; mekia kills them on purpose)
        extra = {"ask": ["--test-rtb=25", "--invuln", "--tough"], "herkia": ["--kia=1@10", "--test-rtb=25", "--invuln", "--tough"], "mekia": ["--kia=me@10"], "rules": []}[case]
        L.append(J("romance-%s" % case, "lounge", ["--romance-test=%s:%s" % (case, sh), "--chat-nokey", "--auto=cruise"] + extra, 900,
                   expect="ROMANCE TEST FLOW PASS" if case == "ask" else None))
    # The whole dating flow on the other sortie classes and Story Mission 2: ask her out in the lounge, fly it
    # with her in the wing (both come home), back in the lobby she walks over from her seat and answers: dating.
    for m, more in [("refugee_evac", []), ("captain_wing", ["--sortie-grade=C"]), ("story_02", [])]:
        L.append(J("romance-flow-%s" % m, "lounge", ["--romance-test=ask:" + sh, "--mission=" + m, "--chat-nokey", "--auto=story", "--test-rtb=60", "--invuln", "--tough"] + more, 900,
                   expect="ROMANCE TEST FLOW PASS"))
    # Dating the generated pilots (scripts/romance_gen.gd): every ask outcome, the pairing rule, the free-text detector,
    # both answers after a sortie, the prompt's DATING stage (mock replies); then a real sortie flown with one, both answers.
    gcast = "--test-cast=MUFFIN:female,BISCUIT:male,MOCHI:female"
    L.append(J("romance-gen", "lounge", ["--romance-test=gen:" + sh, "--chat-nokey", "--chat-mock", "--auto=cruise", gcast], 600, expect="ROMANCE GEN PASS"))
    for ans in ["yes", "no"]:
        L.append(J("romance-genask-%s" % ans, "lounge", ["--romance-test=genask:" + sh, "--chat-nokey", "--auto=cruise", "--test-rtb=25", "--invuln", "--tough",
                                                         "--romance-answer=" + ans, gcast], 900, expect="ROMANCE TEST FLOW PASS"))
    # Dating stage 2+ (docs/romance_stage2.md): a dating save set up directly, CLOSE (she comes over), the crisis, the
    # promise (yes; --romance-level=wait: not yet), the break-up and its cooldowns, the typed detector, keyless topics.
    for lv in ["yes", "wait"]:
        L.append(J("romance-stage2-%s" % lv, "lounge", ["--romance-test=stage2:" + sh, "--chat-nokey", "--auto=cruise", "--romance-level=" + lv, gcast], 600,
                   expect="ROMANCE S2 PASS"))
    L.append(J("pause-mission", "lounge", ["--mission=story_02", "--auto=story", "--pause-test=" + sh, "--quit=120"], 400))  # (real time: the radio check waits wall-clock seconds)
    L.append(J("pause-abandon", "lounge", ["--mission=hunt_laser", "--auto=story", "--pause-test=" + sh, "--pause-test-abandon", "--quit=200"], 400))  # (real time: the radio check waits wall-clock seconds)
    L.append(J("pause-quit", "lounge", ["--mission=hunt_laser", "--auto=story", "--pause-test=" + sh, "--pause-test-quit", "--quit=200"], 400))  # (QUIT TO DESKTOP: quits by itself, no error)
    L.append(J("pause-down", "lounge", ["--mission=hunt_laser", "--auto=story", "--pause-test=" + sh, "--pause-test-down", "--quit=200"], 400))  # (real time: the radio check waits wall-clock seconds)
    L.append(J("wingdeath", "lounge", ["--mission=hunt_laser", "--auto=full", "--wingdeath-test", "--quit=200"], 400, True))
    L.append(J("wingdeath-gen", "lounge", ["--mission=hunt_laser", "--auto=full", "--wingdeath-test", "--gen-wing", "--radiolog", "--quit=200"], 400, True))
    # THE TACTICAL MAP (Tab, held: scripts/tac_map.gd): held over LASERJAGD - HORDE (2026-11-20: off the obsolete hunt_laser) (twice, the second at the
    # widest zoom), over Story Mission 2's objective lanes, and by the real Tab key (the visor gesture).
    L.append(J("tacmap-lj", "lounge", ["--mission=hunt_laser_horde", "--auto=story", "--invuln", "--tacmap-hold=8:20,26:30", "--prof", "--quit=34"], 300, True, expect="TACMAP PASS"))
    L.append(J("tacmap-story02", "lounge", ["--mission=story_02", "--beat=reveal", "--auto=story", "--invuln", "--tacmap-hold=6:24", "--tacmap-zoom=3", "--quit=26"], 300, True, expect="TACMAP PASS", mission="story_02"))
    L.append(J("tacmap-key", "lounge", ["--debug-scene=destroyer_stampede", "--realkeys=Tab@4+3", "--tacmap-log", "--gesturelog", "--quit=9"], 240, True, expect="GESTURE visor contact"))
    # The FLIGHT RECORDER on FIREFLIES' depot: Asakura and Ogata die; both clips froze and played through.
    # (the radio's said-only-when-true rules: the Developer's S&D playtest 2026-10-19, scripts/radio_gating_test.gd)
    L.append(J("radio_gating", "lounge", ["--radio-gating-test"], 120, expect="RADIO GATING PASS"))
    # The RADIO WHEEL (scripts/radio_wheel.gd): 6 1 1 (CATCHPHRASE to Taka-1), then 6 0 2 (BATTLE CRY to the flight)
    # by its keys; both on the air in the pilot's voice, a third refused while transmitting, a generated mate answers.
    L.append(J("radio_wheel", "lounge", ["--mission=hunt_laser_horde", "--auto=full", "--gen-wing", "--radio-wheel-test", "--rwlog", "--radiolog", "--invuln", "--quit=100"], 400, True,
               expect="RADIOWHEEL TEST PASS"))
    # 6 > CP > REQUEST SUPPLY (LASERJAGD with guns): not offered before the guns are ready, then the pilot's call, the
    # emergency salvo requested only once it's out, CP's answer after it, not offered again (one a sortie).
    L.append(J("radio_wheel_supply", "lounge", ["--mission=hunt_laser", "--auto=story", "--sortie-roll=arty:al", "--sortie-seed=11", "--radio-wheel-supply",
                                                "--rwlog", "--radiolog", "--invuln", "--tough", "--quit=150"], 600, True, expect=["RADIOWHEEL SUPPLY PASS", "RADIOWHEEL DENY PASS"]))
    # THE COMMAND SET (6 > 9 CP: procedural calls only): the supply job above goes on with the refusal (my rifles emptied
    # with the supply on its way: WITHDRAWAL OUT OF AMMO offered, CP "Negative, hold your position, support is on its
    # way", nobody withdraws); here the grant: no withdrawal offered while the flight's up, the AI wing lost at 30 s,
    # WITHDRAWAL (FLIGHT LOST) offered, 6 9 3, CP's st_sj_cp_ack_rtb after the call, the flight withdrawn (the RTB path).
    L.append(J("radio_wheel_withdraw", "lounge", ["--mission=hunt_laser", "--auto=story", "--sortie-seed=11", "--sortie-alone-at=30", "--radio-wheel-withdraw",
                                                  "--rwlog", "--radiolog", "--invuln", "--tough", "--quit=90"], 500, True, expect="RADIOWHEEL WITHDRAW PASS"))
    # (FIREFLIES report #5, 2026-10-21: Tachibana's slaved zoom on the Grappler wave is locked: Z pressed for real must not close it)
    # (FIREFLIES reports #8 / #9, 2026-10-21: the test pilot parks 70 m short of its farm post: the key counts the metres, Kurosawa calls him in)
    L.append(J("ff_post_nudge", "story", ["--debug-scene=ff_farm", "--auto=story", "--postnudge-test", "--quit=200"], 700, True,
               expect="POST NUDGE TEST PASS", mission="story_01"))
    # (FIREFLIES report #10, 2026-10-21: R with the right rifle dry and no magazines of its own: one passed across, the left's 216 kept)
    L.append(J("ammo_crossload", "lounge", ["--auto=crossload", "--quit=8"], 300, expect="CROSSLOAD TEST PASS"))
    L.append(J("ff_zoom_lock", "story", ["--debug-scene=ff_grapplers", "--auto=story", "--zoom-lock-test", "--zoomlog", "--quit=60"], 600, True,
               expect="ZOOM LOCK TEST PASS", mission="story_01"))
    # (the KIA camera for a death by flying into a building: report #1 2026-10-19; the wreck stops at the wall)
    L.append(J("recorder_wall", "lounge", ["--mission=search_destroy", "--auto=story", "--sortie-roll=zone:coast", "--sortie-seed=3334215570", "--kia=wall@20", "--recorderlog", "--quit=45"], 400,
               expect="killer none"))  # (and the IMPACT line: solids round it, the wreck a few m on, not 200)
    # (FIREFLIES' death inset: Kurosawa's death seen in the corner, after a knock-down's hatch timer; it opens, draws, closes,
    # and the slaved optics wait under it: note 15, 2026-10-21)
    L.append(J("deathcam_inset", "lounge", ["--debug-scene=ff_kurosawa", "--auto=story", "--deathcam-test", "--quit=40"], 400, True,
               expect="DEATHCAM TEST PASS", mission="story_01"))
    # (funeral_room retired with the old lounge 2026-11-16: --funeral-stale-room went with it)
    L.append(J("recorder_ff_depot", "lounge",["--debug-scene=ff_depot", "--auto=story", "--recorder-test=2", "--quit=600"], 700, True, mission="story_01"))
    L.append(J("devflags-radio", "lounge", ["--devflags-test=radio", "--mission=story_02", "--auto=story", "--quit=200"], 400))  # (real time: it times the late press by the wall clock)
    L.append(J("devflags-briefing", "lounge", ["--devflags-test=briefing", "--briefing-test=story_01:" + sh], 400, expect="DEVFLAGS TEST briefing: PASS"))
    L.append(J("devflags-off", "lounge", ["--devflags-test=off", "--no-devflags", "--mission=story_02", "--auto=story", "--quit=200"], 400))
    # The BUG NOTE (Delete): a solo sortie (paused, resumed, the files, the zip, no secrets).
    L.append(J("bugnote-sortie", "lounge", ["--bugnote-test=sortie", "--mission=story_02", "--auto=story", "--quit=200"], 400, expect="BUGNOTE TEST sortie: PASS"))
    L.append(J("bugnote-lounge", "lounge", ["--bugnote-test=lounge"], 300, expect="BUGNOTE TEST lounge: PASS"))  # (the base: never paused)
    L.append(J("menu", "lounge", ["--menu-test=" + sh], 300))
    # MODS (tools/patch_check.gd): patch files, the multiplayer key, "requires", network settings locked, and the safety check
    # catching a zip swapped for one with a script in it (the Developer 2026-12-21: "Close both").
    L.append(J("mod_patches", "static", [], 300, kind="cmd",
               cmd=[GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "res://tools/patch_check.tscn", "--", "--xinba=off",  # (it counts the patches there are: Xinba's would be among them)
                    "--mods-dir=" + os.path.join(ROOT, "mods_example").replace("\\", "/"), "--mods=example_equipment,example_patch"],
               expect=["PATCHTEST PASS", "the swapped zip is checked again and refused"]))
    for nm, extra in [("mod_settings", []), ("mod_settings_flipped", ["--mod-setting=example_settings/hard_rounds=off", "--mod-setting=example_settings/cheap_hats=on"])]:
        L.append(J(nm, "static", [], 300, kind="cmd",  # (a mod's own on/off settings, as they come and the other way round)
                   cmd=[GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "res://tools/mod_settings_check.tscn", "--", "--xinba=off",
                        "--mods-dir=" + os.path.join(ROOT, "mods_example").replace("\\", "/"), "--mods=example_settings"] + extra,
                   expect="MODSETTINGS PASS"))
    L.append(J("mod_missions", "static", [], 300, kind="cmd",  # (a mod's own mission board tab and main menu entry; its missions out of the multiplayer key)
               cmd=[GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "res://tools/mod_missions_check.tscn", "--", "--xinba=off",
                    "--mods-dir=" + os.path.join(ROOT, "mods_example").replace("\\", "/"), "--mods=example_big_beta,example_beta_class"],
               expect="MODMISSIONS PASS"))
    L.append(J("mission_keys", "static", [], 600, kind="cmd",  # (the MISSION KEYs: a guest's real key presses fire the mission's events on both machines)
               cmd=[sys.executable, "-B", "tools/mission_keys_check.py"], expect="MISSIONKEYS PASS"))
    L.append(J("mission_zip", "static", [], 480, kind="cmd",
               cmd=[sys.executable, "-B", "tools/mission_kit_smoke.py", "--case", "share", "--godot", GODOT],
               expect="MISSION KIT SMOKE share errors=0"))
    L.append(J("mission_academy", "static", [], 960, kind="cmd",
               cmd=[sys.executable, "-B", "tools/mission_kit_smoke.py", "--case", "academy", "--godot", GODOT],
               expect="MISSION KIT SMOKE academy errors=0"))
    L.append(J("menu-gfx", "lounge", ["--menu-test=" + sh + ":gfx", "--settings-file=gfxtest"], 300))
    # XINBA'S MOD, BUILT IN, switched on (docs/architecture/XINBA_MOD.md): every machine, gun and stat figure, then real sorties with his
    # classes bound: THE SEAWALL's BETA, a Fort-class, a Heavy Laser-class. Off in every other job, unless NDIV_XINBA=on.
    L.append(J("xinba_check", "static", [], 300, kind="cmd", cmd=[GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "res://tools/xinba_check.tscn", "--", "--xinba=on"],
               expect="XINBATEST PASS"))
    # (his whole tree from an empty account, by the F8 board and by our TSF-NET page, in random orders: nothing can be stranded)
    L.append(J("xinba_tree", "static", [], 300, kind="cmd", cmd=[GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "res://tools/xinba_tree.tscn", "--", "--xinba=on"],
               expect="XBTREE PASS"))
    for sc, tsf in [("play_seawall", "su47e"), ("fort_duel", "t94p3"), ("heavy_laser", "su37ub")]:
        L.append(J("xinba_" + sc, "combat", [], 300, kind="cmd", cmd=[GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "res://tools/xinba_sortie.tscn", "--",
                                                                      "--xinba=on", "--debug-scene=" + sc, "--xb-tsf=" + tsf, "--xb-secs=20"], expect="XBSORTIE PASS"))
    # AUTO-CONFIGURE GRAPHICS (scripts/auto_config.gd): the decision on synthetic machines (strong desktop, the
    # Developer's laptop, a weak iGPU PC: tools/autoconfig_unit.gd), and the whole flow from the main menu with short
    # passes: the button, START, both passes, the results, APPLY (saved, read back); with the verify pass; Esc in pass 1.
    L.append(J("autoconfig_unit", "static", [], 120, kind="cmd", cmd=[GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "-s", "tools/autoconfig_unit.gd"],
               expect="AUTOCONFIG UNIT PASS"))
    # THE FLIGHT LEAD (scripts/pilot_gen.gd, the Developer 2026-10-22): everyone but the player dead -> a transfer-in
    # veteran above the player's rank flies 01; a senior survivor leads with no transfer forced; the board, co-op, player_leads.
    L.append(J("flight_lead", "static", [], 120, kind="cmd", cmd=[GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "res://tools/flight_lead_test.tscn", "--", "--flight-lead-test"],
               expect="FLIGHT LEAD TEST PASS"))
    # THE TWO-FLIGHT WING (docs/two_flight_wing.md, the Developer 2026-10-22): the wing's strength (7), RECRUITMENT,
    # command's floor and lead, the two flights, flight 2's turn (not spammy, the settings), its off-screen sortie and its record, co-op.
    L.append(J("two_flight", "static", [], 200, kind="cmd", cmd=[GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "res://tools/two_flight_test.tscn", "--", "--two-flight-test"],
               expect="TWO FLIGHT TEST PASS"))
    # THE CAPTAIN'S WINGMATES (docs/two_flight_wing.md, the Developer 2026-12-21): Kagari, Tsukikage and Hayabusa recruitable
    # into the sorties (never by default): the tab's group, RECRUIT / BACK TO THE BASE, their flights and slots, a full wing, the dead.
    L.append(J("zero_recruit", "static", [], 120, kind="cmd", cmd=[GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "res://tools/zero_recruit_test.tscn", "--", "--zero-recruit-test"],
               expect="ZERO RECRUIT TEST PASS"))
    # Destroyer-class corpses: their wound pieces (ribs, spine, crest spikes) start on the dead body (the Developer's
    # LASERJAGD notes 2026-10-21 #13: "ribs and bones high up from their corpses")
    L.append(J("destroyer_corpse", "static", [], 300, kind="cmd", cmd=[GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "-s", "tools/destroyer_corpse_check.gd"],
               expect="DCORPSE VERDICT PASS"))
    # The coast's FARP / post / pad slabs follow the ground (the Developer's LASERJAGD notes 2026-10-21 #1)
    L.append(J("pad_ground", "static", [], 300, kind="cmd", cmd=[GODOT, "--headless", "--audio-driver", "Dummy", "--path", ROOT, "-s", "tools/pad_ground_check.gd", "--", "--zone=coast"],
               expect="PADCHECK VERDICT PASS"))
    for nm, mode in [("", ""), ("-verify", "=verify"), ("-cancel", "=cancel")]:
        L.append(J("menu-autoconfig" + nm, "lounge", ["--menu-test=" + sh + ":autoconfig" + mode, "--settings-file=actest" + nm.replace("-", "_"),
                                                     "--autoconfig-pass=8", "--autoconfig-warm=1"], 600, True, expect="AUTOCONFIG FLOW PASS"))
    # (weak integrated graphics, 0.7.12: one measuring flight; and SAFE SETTINGS with none)
    for nm, mode in [("-weak", ""), ("-safe", "=safe")]:
        L.append(J("menu-autoconfig" + nm, "lounge", ["--menu-test=" + sh + ":autoconfig" + mode, "--settings-file=actest" + nm.replace("-", "_"),
                                                     "--autoconfig-gpu=old", "--autoconfig-pass=8", "--autoconfig-warm=1"], 600, True, expect="AUTOCONFIG FLOW PASS"))
    # --- static validation
    L.append(J("sortie_validate", "validate", ["--mission=hunt_laser", "--sortie-validate"], 900))
    L.append(J("sortie_validate_captain", "validate", ["--mission=captain_wing", "--sortie-validate"], 900))
    L.append(J("sortie_validate_snd", "validate", ["--mission=search_destroy", "--sortie-validate"], 900, expect="SORTIE VALIDATE PASS"))
    # --- the long ones
    if full:
        L.append(J("combos", "combos", [], 4 * 3600, kind="python", cmd=[sys.executable, os.path.join(ROOT, "tools/sortie/combos.py"), "--out", os.path.join(out, "combos"), "--jobs", "3"]))
    # --- two-process multiplayer tests (fixed ports: one at a time)
    base = 8200 + (os.getpid() % 400) * 2  # (our own ports: another helper's run of the same test never joins ours)
    # (sortie_test.sh, every mode on the iso base: scripts/iso_net_tests.gd)
    for i, mode in enumerate(["alone", "together", "watch", "watchhost", "cancel", "alonekia", "lock", "kiri"]):
        L.append(J("mp_sortie_%s" % mode, "mp", [], 400, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/sortie_test.sh"), "-m", mode, "-o", os.path.join(out, "mp_sortie_" + mode)], env={"HEADLESS": "1", "PORT": str(base + i % 2)}))
    # REFUGEE EXTRACTION BY SEA in co-op (2026-10-22, NET_PROTOCOL 69): host and client fly Minato to the debrief; the
    # client sees the host's ships alongside and out (EVAC CLIENT SEA), the ledgers match (tools/sortie/refugee_coop.py).
    L.append(J("mp_refugee_coast", "mp", [], 1500, kind="cmd", cmd=[sys.executable, os.path.join(ROOT, "tools", "sortie", "refugee_coop.py"), "--roll",
               "zone:coast,start:station,town:port,threat:sea,support:guns,comp:none,exit:ships,rtb:home,strain:none", "--secs", "1000", "--port", str(base + 640),
               "--out", os.path.join(out, "mp_refugee_coast")], expect="REFUGEE COOP PASS"))
    # REFUGEE v3 + THE NEW STRAINS in co-op (NET_PROTOCOL 72): the events (the Destroyer-class pack, the relief column) and a
    # Fort-class: the host's lulls and events reach the client, its Fort follows the host's (fx "ft"), the ledgers match.
    L.append(J("mp_refugee_v3", "mp", [], 1500, kind="cmd", cmd=[sys.executable, os.path.join(ROOT, "tools", "sortie", "refugee_coop.py"), "--roll",
               "zone:kitayama,start:station,town:small,threat:one,support:army,comp:trapped,exit:last,rtb:home,strain:fort", "--secs", "700", "--port", str(base + 650),
               "--extra", "--evac-events=destroyers,relief --fortlog", "--out", os.path.join(out, "mp_refugee_v3")], expect="REFUGEE COOP PASS"))
    # THE CAPTAIN'S WING in co-op: the host primes it (C), both fly it 120 s (Kurenai the host's, a puppet on the client).
    L.append(J("mp_sortie_captain", "mp", [], 500, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/sortie_test.sh"), "-m", "together", "-o", os.path.join(out, "mp_sortie_captain")],
               env={"HEADLESS": "1", "PORT": str(base + 2), "MAXT": "260", "SORTIE_EXTRA": "--sortie-test-mission=captain_wing --sortie-test-rtb=120 --sortie-seed=818 --auto=story --tough --invuln"}))
    # The near simulation in co-op (main.gd _near_check on the host, both humans' 1 km): THE CAPTAIN'S WING, 220 s.
    L.append(J("mp_near_sim_captain", "mp", [], 600, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/sortie_test.sh"), "-m", "together", "-o", os.path.join(out, "mp_near_sim_captain")],
               env={"HEADLESS": "1", "PORT": str(base + 8), "MAXT": "360", "SORTIE_EXTRA": "--sortie-test-mission=captain_wing --sortie-test-rtb=220 --sortie-seed=818 --auto=story --tough --invuln --nearlog=150"},
               expect="NEARSIM CHECK PASS"))
    # SEARCH AND DESTROY in co-op: the host primes it, both fly it 150 s (the hunt the host's: its state, circles, finds and lines on the client).
    L.append(J("mp_sortie_snd", "mp", [], 500, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/sortie_test.sh"), "-m", "together", "-o", os.path.join(out, "mp_sortie_snd")],
               env={"HEADLESS": "1", "PORT": str(base + 4), "MAXT": "300", "SORTIE_EXTRA": "--sortie-test-mission=search_destroy --sortie-test-rtb=150 --sortie-seed=818 --auto=story --tough --invuln"}))
    # THE OTHER FLIGHT in co-op: the host flies its four (slots 21-24), the client draws them as puppets and hears its radio.
    L.append(J("mp_sortie_otherwing", "mp", [], 600, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/sortie_test.sh"), "-m", "together", "-o", os.path.join(out, "mp_sortie_otherwing")],
               env={"HEADLESS": "1", "PORT": str(base + 690), "MAXT": "380", "SORTIE_EXTRA": "--sortie-roll=zone:kitayama,start:farp,push:valley1,find:tracked,wing:on --sortie-seed=4242 --sortie-test-rtb=220 --auto=story --tough --invuln"}))
    # The board's MAP in co-op: the host picks the coast for SEARCH AND DESTROY; the client flies the leader's map.
    L.append(J("mp_sortie_map", "mp", [], 500, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/sortie_test.sh"), "-m", "together", "-o", os.path.join(out, "mp_sortie_map")],
               env={"HEADLESS": "1", "PORT": str(base + 6), "MAXT": "220", "SORTIE_EXTRA": "--sortie-test-mission=search_destroy --sortie-map=coast --sortie-test-rtb=60 --sortie-seed=919 --auto=story --tough --invuln"},
               expect="MAP coast, zone coast"))
    # LASERJAGD (NEW) in co-op: the roll in the prime, the director on the host; the client flies the same sortie (its ROLL line, the beats).
    L.append(J("mp_ljv2_together", "mp", [], 600, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/sortie_test.sh"), "-m", "together", "-o", os.path.join(out, "mp_ljv2_together")],
               env={"HEADLESS": "1", "PORT": str(base + 720), "MAXT": "360", "SORTIE_EXTRA": "--sortie-test-mission=hunt_laser_v2 --sortie-grade=B --sortie-test-rtb=200 --sortie-seed=818 --auto=story --tough --invuln"},
               expect=["re:ROLL laserjagd_v2 seed 818 grade B"]))
    # The BUG NOTE in a co-op sortie: the shared world never pauses, only the controls are held (both copies).
    L.append(J("mp_sortie_together_bugnote", "mp", [], 400, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/sortie_test.sh"), "-m", "together", "-o", os.path.join(out, "mp_sortie_together_bugnote")],
               env={"HEADLESS": "1", "PORT": str(base + 650), "SORTIE_EXTRA": "--bugnote-test=mp"}))
    # The MULTIPLAYER panel (F2): host + client, lounge and sortie, under --netsim (nonzero ping and loss): NETPANEL TEST ... PASS on both.
    L.append(J("mp_netpanel", "mp", [], 400, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/sortie_test.sh"), "-m", "together", "-o", os.path.join(out, "mp_netpanel")],
               env={"HEADLESS": "1", "PORT": str(base + 660), "SORTIE_EXTRA": "--netpanel-test --netsim=60,10,2"}))
    # The RADIO WHEEL in co-op: the client barks (6 0 2) at 10 s, the host (6 0 1) at 16 s; each hears the other's in
    # their pilot's voice, the client gets its own relayed back by the host (RADIOWHEEL MP PASS host / client).
    L.append(J("mp_radio_wheel", "mp", [], 500, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/sortie_test.sh"), "-m", "together", "-o", os.path.join(out, "mp_radio_wheel")],
               env={"HEADLESS": "1", "PORT": str(base + 700), "MAXT": "260", "SORTIE_EXTRA": "--sortie-test-rtb=70 --sortie-seed=818 --rwlog --radiolog --invuln",
                    "HOST_EXTRA": "--radio-wheel-mp=hear", "CLIENT_EXTRA": "--radio-wheel-mp=send"},
               expect="RADIOWHEEL MP PASS client"))
    # BOARDING B in co-op (NET_PROTOCOL 72): both board at the start; each sees the other's kneel, belly and rider (REMOTE BOARD lines).
    L.append(J("mp_boarding_b", "mp", [], 500, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/sortie_test.sh"), "-m", "together", "-o", os.path.join(out, "mp_boarding_b")],
               env={"HEADLESS": "1", "PORT": str(base + 710), "SORTIE_EXTRA": "--embark=board --boardlog"}, expect="rider on the cable"))
    # Dying in co-op (docs/multiplayer.md): the client dies first, spectates the host, returns to the lobby (KIA, the enlist), hears the result;
    # the host dies first, spectates the client, the sortie runs on to the end.
    L.append(J("mp_death_client_first", "mp", [], 400, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/sortie_test.sh"), "-m", "together", "-o", os.path.join(out, "mp_death_client_first")],
               env={"HEADLESS": "1", "PORT": str(base + 670), "MAXT": "200", "HOST_EXTRA": "--invuln", "CLIENT_EXTRA": "--kia=me@15 --spectate-leave=20", "SORTIE_EXTRA": "--spectate-test --sortie-test-rtb=80"}))
    L.append(J("mp_death_host_first", "mp", [], 400, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/sortie_test.sh"), "-m", "together", "-o", os.path.join(out, "mp_death_host_first")],
               env={"HEADLESS": "1", "PORT": str(base + 680), "MAXT": "200", "HOST_EXTRA": "--kia=me@15", "CLIENT_EXTRA": "--invuln", "SORTIE_EXTRA": "--spectate-test --sortie-test-rtb=70"}))
    L.append(J("bb_net", "mp", [], 400, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/beta_bash_test.sh"), "-m", "net", "-o", os.path.join(out, "bb_net")], env={"PORT": str(base + 600)}))  # BETA-BASH: host vs client over the net
    L.append(J("pool_net", "mp", [], 1000, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/pool_test.sh"), "-m", "net", "-o", os.path.join(out, "pool_net")], env={"PORT": str(base + 610)}))  # 8-ball: a 2v2 host + client over the net
    L.append(J("iso_net", "mp", [], 300, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/iso_mp_test.sh"), "-o", os.path.join(out, "iso_net")], env={"PORT": str(base + 620)}))  # the iso base with two pilots: join, walk, chat, prime a sortie, the briefing room, scrub it (lobby_net / lobby_net_h3c / dance_net retired with the old lounge)
    L.append(J("ai_share_net", "mp", [], 300, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/ai_share_test.sh"), "-o", os.path.join(out, "ai_share_net")], env={"PORT": str(base + 630)}))  # AI chat sharing: a guest through the host's (mock) relay, the limits, OFF, its own key first
    L.append(J("mp_test", "mp", [], 300, kind="shell", cmd=[BASH, os.path.join(ROOT, "tools/mp_test.sh"), "-t", "90", "-a", "full", "-p", str(8200 + (os.getpid() % 400) * 2 + 1000), "-o", os.path.join(out, "mp_test")], env={"HEADLESS": "1"}))
    # THE NATIVE SWARM'S PARITY (docs/native_swarm.md): the stall suite's runs, a LASERJAGD (NEW) and the swarm scenes with
    # --swarm-parity: the GDScript step runs, the C++ one shadows every think and separation pass on the same state and is
    # compared field by field (SWARM PARITY PASS: no divergence). A parity run is slower (each think done twice, its state
    # copied): longer timeouts. (The same suite with --extra=--swarm=cpp runs the C++ step for real.)
    by = {j["name"]: j for j in L}
    for src in ["stall_lj_coast_report", "stall_lj_kitayama_report", "swarm_soak_3584997663", "swarm_soak_1001", "swarm_soak_2002_coast",
                "lj_grade_B", "ljv2_B_coast_4202", "ljv2_S_coast_4401", "swarm_dforest", "swarm_dcrowd", "swarm_laser_march", "noe_over_grapplers", "bench_bench_lj_hold"]:
        if src in by:
            j = by[src]
            args = [("--stall-out=" + os.path.join(out, "parity_" + src)) if a.startswith("--stall-out=") else a for a in j["args"]] + ["--swarm-parity"]
            L.append(J("parity_" + src, "parity", args, j["timeout"] * 3, j["fixed"], expect="SWARM PARITY PASS", mission=j["mission"]))
    # (a job for a mothballed mission, its file gone to archive/mothballed/: dropped. 2026-11-27)
    L = [j for j in L if not j["mission"] or os.path.exists(os.path.join(ROOT, "data", "missions", j["mission"] + ".json"))]
    return L


# --------------------------------------------------------------------------- running

def run_piped(args, log, timeout, env):
    """A Godot job's output through a pipe, copied to the log by a thread. A debug build of Godot on Windows
    FlushFileBuffers() its stdout after every print: to a file that is a disk write, ~2 ms a print (the game's
    frame times and the jobs' wall time paid for every log line); to a pipe that is read at once, ~10 us
    (docs/perf_audit.md, 2026-10-18). Returns (exit code or None, timed out)."""
    with open(log, "wb") as f:
        p = subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, env=env, cwd=ROOT)
        pump = threading.Thread(target=shutil.copyfileobj, args=(p.stdout, f, 65536), daemon=True)
        pump.start()
        try:
            p.wait(timeout=timeout)
            rc, timed_out = p.returncode, False
        except subprocess.TimeoutExpired:
            p.kill()
            p.wait()
            rc, timed_out = None, True
        pump.join(30)
    return rc, timed_out


def run(job, out):
    log = os.path.join(out, job["name"] + ".log")
    t0 = time.time()
    rc = None
    timed_out = False
    if job["kind"] == "audit":
        txt = {"audit_radio_audio": audit_radio_audio, "audit_story_lines": audit_story_lines, "audit_wav_headers": audit_wav_headers,
               "audit_voice_gaps": audit_voice_gaps}[job["name"]]()
        open(log, "w", encoding="utf-8").write(txt)
        return analyse(job, txt, 0, False, time.time() - t0)
    if job["kind"] == "godot":
        args = [GODOT, "--headless", "--audio-driver", "Dummy"] + (["--fixed-fps", "60"] if job["fixed"] else []) + ["--path", ROOT, "--"] + job["args"] + QA_EXTRA + EXTRA
    else:
        args = list(job["cmd"])
        if EXTRA and job["kind"] == "shell" and os.path.basename(args[1]) == "mp_test.sh":
            args += ["-x", " ".join(EXTRA), "-y", " ".join(EXTRA)]
    env = dict(os.environ)
    env.update(job["env"])
    if EXTRA and job["kind"] == "shell":
        env["SORTIE_EXTRA"] = (env.get("SORTIE_EXTRA", "") + " " + " ".join(EXTRA)).strip()
    env["G"] = GODOT
    if job["kind"] == "godot":
        rc, timed_out = run_piped(args, log, job["timeout"], env)
    else:
        with open(log, "w", encoding="utf-8", errors="replace") as f:
            try:
                p = subprocess.run(args, stdin=subprocess.DEVNULL, stdout=f, stderr=subprocess.STDOUT, timeout=job["timeout"], env=env, cwd=ROOT)
                rc = p.returncode
            except subprocess.TimeoutExpired:
                timed_out = True
    txt = open(log, encoding="utf-8", errors="replace").read()
    if job["kind"] == "shell":  # the shell tests keep the Godot logs in their own folder
        sub = job["cmd"][job["cmd"].index("-o") + 1]
        for fn in sorted(os.listdir(sub)) if os.path.isdir(sub) else []:
            if fn.endswith(".log"):
                txt += "\n===== %s\n" % fn + open(os.path.join(sub, fn), encoding="utf-8", errors="replace").read()
    return analyse(job, txt, rc, timed_out, time.time() - t0)


def uniq_lines(txt, pat):
    seen = {}
    for m in re.finditer(pat, txt, re.M):
        k = re.sub(r"\d+(\.\d+)?", "#", m.group(1).strip())[:200]
        seen[k] = seen.get(k, 0) + 1
    return seen


def analyse(job, txt, rc, timed_out, secs):
    r = {"name": job["name"], "group": job["group"], "secs": round(secs), "rc": rc, "timeout": timed_out}
    se = {}
    for m in re.finditer(r"SCRIPT ERROR: (.*)\n(?:\s*at: (.*))?", txt):
        k = (m.group(1).strip() + "  @ " + (m.group(2) or "").strip())[:260]
        se[k] = se.get(k, 0) + 1
    r["script_errors"] = se
    errs = uniq_lines(txt, r"^(?:ERROR|USER ERROR): (.*)$")
    errs = {k: v for k, v in errs.items() if not k.startswith("SCRIPT ERROR")}
    warns = uniq_lines(txt, r"^(?:WARNING|USER WARNING): (.*)$")
    ben = re.compile("|".join(BENIGN))
    r["errors"] = {k: v for k, v in errs.items() if not ben.search(k)}
    r["benign"] = sum(v for k, v in errs.items() if ben.search(k))
    r["warnings"] = {k: v for k, v in warns.items() if not ben.search(k)}
    r["leaks"] = len(re.findall(r"ObjectDB instances (?:were )?leaked|resources still in use at exit|Leaked instance", txt))
    r["nan"] = len(re.findall(r"[(,]\s*-?nan\b|\bpos[^\n]*\bnan\b", txt))
    r["crash"] = bool(re.search(r"CrashHandlerException|Program crashed with signal|Dumping the backtrace|EXCEPTION_ACCESS_VIOLATION", txt))
    r["fails"] = sorted(set(l.strip()[:200] for l in re.findall(r"^.*\b(?:FAIL|FAILED)\b.*$", txt, re.M)
                            if not re.search(r"FAIL(ED)?:? 0\b|PASS/FAIL|FAILURE - WITHDRAWN|FAILURE|no fails|result: FAILED|^RESUPPLY .*chute (at .*)?FAIL", l)))
    r["passes"] = len(re.findall(r"\bPASS\b", txt))
    st = re.findall(r"MISSION STATUS (\S+): (.*)", txt)
    r["status"] = st[-1][1].strip() if st else ""
    beats = [(float(t), b) for t, b in re.findall(r"^STORY ([0-9.]+) beat (\S+)", txt, re.M)]
    beats += [(float(t), "%s:%s" % (s, b)) for t, s, b in re.findall(r"^SORTIE ([0-9.]+) stage (\w+) beat (\S+)", txt, re.M)]
    beats.sort()
    r["beats"] = len(beats)
    r["last_beat"] = beats[-1][1] if beats else ""
    longest = (0.0, "")
    for i in range(len(beats) - 1):
        d = beats[i + 1][0] - beats[i][0]
        if d > longest[0]:
            longest = (d, beats[i][1])
    r["longest_beat"] = [round(longest[0]), longest[1]]
    deaths = re.findall(r"^STORY ([0-9.]+) Four is dead \((.*?)\) in beat (\S+)", txt, re.M)
    r["death"] = "%s@%s" % (deaths[-1][1], deaths[-1][2]) if deaths else ""
    r["radio_skipped"] = len(re.findall(r"skipped: missing|no radio line", txt))
    # With --radiolog: lines that never existed, story lines cut short, queued lines gone stale.
    r["radio_noline"] = sorted(set(re.findall(r"RADIOLOG [0-9.]+ no line (\S+)", txt)))
    r["radio_cut"] = len(re.findall(r"RADIOLOG [0-9.]+ CUT ", txt))
    r["radio_stale"] = len(re.findall(r"RADIOLOG [0-9.]+ skipped queued \S+ \(stale", txt))
    if job["kind"] == "audit":
        r["fails"] = [l for l in txt.splitlines() if l.startswith(("MISSING", "CHOPPY-SAY", "GAP "))][:200]
    # A job's own expected line ("expect"): never printed is a FAIL (it was never checked before 2026-10-19).
    # (a list: every one of them; regex lines: "re:<pattern>")
    for ex in (job["expect"] if isinstance(job.get("expect"), list) else [job.get("expect")]):
        if ex and not (re.search(ex[3:], txt) if ex.startswith("re:") else ex in txt):
            r["fails"] = r["fails"] + ["missing expect: %s" % ex]
    # A co-op sortie (sortie_test.sh -m together): the client must really fly it as a client and come back one
    # (2026-10-19: a client dropped mid-build flew solo, came back "role solo", and the job still passed).
    if job["kind"] == "shell" and job["cmd"] and "together" in job["cmd"] and os.path.basename(str(job["cmd"][1])) == "sortie_test.sh":
        if not re.search(r"SORTIE TEST client2 back: slot \d+ role client( |$)", txt):
            back = re.search(r"SORTIE TEST client2 back: slot \d+ role (\w+)", txt)
            r["fails"] = r["fails"] + ["co-op client did not fly the sortie as a client (back as %s)" % (back.group(1) if back else "never")]
    bad = []
    if r["crash"]:
        bad.append("CRASH")
    if timed_out:
        bad.append("TIMEOUT")
    elif rc not in (0, None) and job["kind"] == "godot":
        bad.append("rc=%s" % rc)
    if se:
        bad.append("SCRIPT")
    if r["fails"]:
        bad.append("FAIL")
    if r["nan"]:
        bad.append("NAN")
    r["result"] = "OK" if not bad else ",".join(bad)
    return r


# --------------------------------------------------------------------------- static audits

def audit_story_lines():
    """Every radio line id a mission's story cues or say pools name, that no lines file has."""
    import glob
    lines = set()
    for f in glob.glob(os.path.join(ROOT, "data", "radio_lines*.json")):
        d = json.load(open(f, encoding="utf-8"))
        lines |= set((d.get("lines", d) if isinstance(d, dict) else {}).keys())
    bl = os.path.join(ROOT, "data", "briefing_lines.json")
    if os.path.exists(bl):
        d = json.load(open(bl, encoding="utf-8"))
        bd = d.get("lines", d) if isinstance(d, dict) else d
        lines |= set(bd.keys()) if isinstance(bd, dict) else set(x.get("id", "") for x in bd if isinstance(x, dict))
    out, n = [], 0

    def walk(o, path, found):
        if isinstance(o, list):
            if len(o) >= 3 and isinstance(o[1], str) and o[1] in ("say", "urgent", "interrupt", "over") and isinstance(o[2], str):
                found.append((o[2], path))
                if o[1] == "interrupt" and len(o) > 4 and isinstance(o[4], str):
                    found.append((o[4], path))
            for x in o:
                walk(x, path, found)
        elif isinstance(o, dict):
            for k, v in o.items():
                if k == "say" and isinstance(v, dict):
                    for vv in v.values():
                        for x in (vv if isinstance(vv, list) else [vv]):
                            for y in (x if isinstance(x, list) else [x]):
                                if isinstance(y, str):
                                    found.append((y, path + "/say"))
                walk(v, path + "/" + str(k), found)

    for m in sorted(glob.glob(os.path.join(ROOT, "data", "missions", "*.json"))):
        found = []
        walk(json.load(open(m, encoding="utf-8")), os.path.basename(m), found)
        n += len(found)
        for lid in sorted(set(i for i, _ in found if i not in lines and not i.startswith("@") and "_" in i)):  # (a bare word: a mode, e.g. the marker say's "cue")
            out.append("MISSING %s (named in %s)" % (lid, os.path.basename(m)))
    return "AUDIT story cue lines: %d references, %d unknown ids\n" % (n, len(out)) + "\n".join(out) + "\n"


def audit_wav_headers():
    """WAV files whose chunks claim more bytes than the file has (Godot's importer: 'p_position >
    length'; the clip may be cut short or carry junk)."""
    import struct
    out, n = [], 0
    for base, _, files in os.walk(os.path.join(ROOT, "audio")):
        for fn in files:
            if not fn.lower().endswith(".wav"):
                continue
            p = os.path.join(base, fn)
            n += 1
            try:
                b = open(p, "rb").read()
            except OSError:
                continue
            rel = os.path.relpath(p, ROOT).replace("\\", "/")
            if b[:4] != b"RIFF" or b[8:12] != b"WAVE":
                out.append("MISSING-HEADER %s" % rel)
                continue
            i = 12
            while i + 8 <= len(b):
                cid, size = b[i:i + 4], struct.unpack("<I", b[i + 4:i + 8])[0]
                if i + 8 + size > len(b):
                    out.append("MISSING %s: chunk %r claims %d bytes, %d left" % (rel, cid, size, len(b) - i - 8))
                    break
                i += 8 + size + (size & 1)
    return "AUDIT wav headers: %d files, %d bad\n" % (n, len(out)) + "\n".join(out) + "\n"


def audit_voice_gaps():
    """The stilted-voice checks (the Developer 2026-10-25 #8): a say text with pauses its script hasn't (CHOPPY-SAY),
    a radio take that stalls mid-line (GAP, over 1.5 s of silence). tools/voice/gap_check.py."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("gap_check", os.path.join(ROOT, "tools", "voice", "gap_check.py"))
    gc = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(gc)
    return gc.report(1.5)[0]


def audit_radio_audio():
    """Every radio line id with no take on disk (a silent subtitle in game)."""
    out = []
    ext = ("wav", "ogg", "mp3")
    def has(p):
        return any(os.path.exists(os.path.join(ROOT, "audio", "radio", "%s.%s" % (p, e))) for e in ext)
    radio_files = os.listdir(os.path.join(ROOT, "audio", "radio")) + os.listdir(os.path.join(ROOT, "audio", "radio", "body"))
    army = set(os.listdir(os.path.join(ROOT, "audio", "army_net"))) if os.path.isdir(os.path.join(ROOT, "audio", "army_net")) else set()
    # A wing line (speaker 01-04) a generated pilot says in its own words: data/pilot_pool.json map -> a pool category whose take
    # says this line (same "en"), held by the pool voices' banks (audio/pilots/<key>.json; tools/sortie/gen_wing_pool_lines.py,
    # gen_seawall_lines.py). Voiced when every voice with a bank holds it; MISSING-POOL when only some do.
    pool = load("data/pilot_pool.json")
    banks = {}
    for v in pool.get("voices", []):
        bf = os.path.join(ROOT, "audio", "pilots", "%s.json" % v["key"])
        if os.path.exists(bf):
            banks[v["key"]] = set(load("audio/pilots/%s.json" % v["key"]).get("clips", {}))
    def pool_takes(lid, en):
        cat = str(pool.get("map", {}).get(lid, {}).get("cat", ""))
        own = [k for k, pl in pool.get("lines", {}).items() if cat and k.startswith(cat + ".") and str(pl.get("en", "")) == en]
        if not own:
            return None
        return sum(1 for c in banks.values() if any("line_" + k in c for k in own))
    n_pool = 0
    n = 0
    for fn in sorted(os.listdir(os.path.join(ROOT, "data"))):
        if not fn.startswith("radio_lines") or not fn.endswith(".json"):
            continue
        d = load("data/" + fn)
        lines = d.get("lines", d) if isinstance(d, dict) else {}
        if isinstance(lines, list):
            lines = {l.get("id"): l for l in lines if isinstance(l, dict)}
        for lid, l in lines.items():
            if not isinstance(l, dict) or lid.startswith("_") or lid.startswith("pool_"):
                continue  # (pool_*: the source of audio/sfx/intense_male_death_N, never played on the radio)
            n += 1
            sp = str(l.get("speaker", l.get("who", "")))
            if has(lid) or os.path.exists(os.path.join(ROOT, "audio", "radio", "body", lid + ".wav")) or lid + ".wav" in army:
                continue
            if sp == "ME" and any(f.startswith(lid + "_") for f in radio_files):
                continue  # (the player's line: one take per chosen voice, <id>_<voice>)
            if sp in ("01", "02", "03", "04"):
                got = pool_takes(lid, str(l.get("en", "")))
                if got is not None and banks and got == len(banks):
                    n_pool += 1
                    continue  # (said by the generated pilot in that slot, from their voice's bank)
                if got:
                    out.append("MISSING-POOL %s (%s, %s): in %d of %d pool banks" % (lid, fn, sp, got, len(banks)))
                    continue
            out.append("MISSING %s (%s, %s): %s" % (lid, fn, sp, str(l.get("en", ""))[:80]))
    return ("AUDIT radio lines: %d checked, %d with no take (%d wing lines voiced by every pool bank)\n" % (n, len(out), n_pool)
            + "\n".join(out) + "\n")


# --------------------------------------------------------------------------- report

COLS = ["job", "result", "s", "scrErr", "err", "warn", "leak", "verdict / status", "note"]


def row(r):
    verdict = r["status"] or ("%d PASS" % r["passes"] if r["passes"] else "")
    if r["fails"]:
        verdict = "%d FAIL" % len(r["fails"])
    note = []
    if r["beats"]:
        note.append("%d beats, last %s" % (r["beats"], r["last_beat"]))
        if r["longest_beat"][0] > 240:
            note.append("longest %ss in %s" % tuple(r["longest_beat"]))
    if r["death"]:
        note.append("died " + r["death"])
    if r["radio_skipped"]:
        note.append("%d radio missing" % r["radio_skipped"])
    if r.get("radio_noline"):
        note.append("no line: " + ",".join(r["radio_noline"][:3]))
    if r.get("radio_cut") or r.get("radio_stale"):
        note.append("radio cut %d stale %d" % (r.get("radio_cut", 0), r.get("radio_stale", 0)))
    if r["benign"]:
        note.append("%d headless-noise" % r["benign"])
    return [r["name"], r["result"], str(r["secs"]), str(sum(r["script_errors"].values())), str(len(r["errors"])),
            str(len(r["warnings"])), str(r["leaks"]), verdict[:44], "; ".join(note)[:90]]


def table(results):
    rows = [COLS] + [row(r) for r in results]
    w = [max(len(x[i]) for x in rows) for i in range(len(COLS))]
    lines = []
    for i, x in enumerate(rows):
        lines.append(" | ".join(x[j].ljust(w[j]) for j in range(len(COLS))))
        if i == 0:
            lines.append("-+-".join("-" * w[j] for j in range(len(COLS))))
    return "\n".join(lines)


def details(results):
    out = []
    for r in results:
        if not (r["script_errors"] or r["errors"] or r["fails"] or r["result"] != "OK"):
            continue
        out.append("== %s (%s)" % (r["name"], r["result"]))
        for k, v in r["script_errors"].items():
            out.append("   SCRIPT x%d %s" % (v, k))
        for k, v in list(r["errors"].items())[:12]:
            out.append("   ERROR  x%d %s" % (v, k))
        for k in r["fails"][:12]:
            out.append("   FAIL   %s" % k)
    return "\n".join(out)


def compare(old, new):
    o = {r["name"]: r for r in old}
    out = ["job | before | after"]
    for r in new:
        b = o.get(r["name"])
        if b is None:
            out.append("%s | (new) | %s" % (r["name"], r["result"]))
        elif b["result"] != r["result"] or len(b["script_errors"]) != len(r["script_errors"]) or len(b["errors"]) != len(r["errors"]):
            out.append("%s | %s se%d e%d | %s se%d e%d" % (r["name"], b["result"], len(b["script_errors"]), len(b["errors"]), r["result"], len(r["script_errors"]), len(r["errors"])))
    return "\n".join(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--jobs", type=int, default=3)
    ap.add_argument("--only", default="")
    ap.add_argument("--skip", default="")
    ap.add_argument("--groups", default="")
    ap.add_argument("--out", default="")
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--full", action="store_true", help="also the long combos run")
    ap.add_argument("--compare", default="")
    ap.add_argument("--game-args", default="", help="extra game args for every Godot job, e.g. --game-args=--anime=light")
    ap.add_argument("--extra", default="", help="more user arguments for every Godot run (e.g. --terrain=v1)")
    a = ap.parse_args()
    EXTRA[:] = a.extra.split()
    out = os.path.abspath(a.out or os.path.join(ROOT, "recordings", "qa_" + time.strftime("%Y%m%d_%H%M%S")))
    os.makedirs(os.path.join(out, "shots"), exist_ok=True)
    L = jobs(out, a.full)
    if a.groups:
        L = [j for j in L if j["group"] in a.groups.split(",")]
    if a.only:
        L = [j for j in L if re.search(a.only, j["name"])]
    if a.skip:
        L = [j for j in L if not re.search(a.skip, j["name"])]
    if a.game_args:
        for j in L:
            if j["kind"] == "godot" and j["args"] is not None:
                j["args"] = j["args"] + a.game_args.split()
    if a.list:
        for j in L:
            print(j["group"], j["name"], " ".join(j["args"] or j["cmd"] or []))
        return
    par = [j for j in L if j["group"] not in ("mp", "perf")]
    ser = [j for j in L if j["group"] == "mp"] + [j for j in L if j["group"] == "perf"]  # (perf last, alone: nothing else running)
    results = []
    print("QA sweep: %d jobs (%d parallel x%d, %d serial) -> %s" % (len(L), len(par), a.jobs, len(ser), out), flush=True)
    t0 = time.time()

    def done(r):
        results.append(r)
        print("[%4ds] %-34s %-14s %4ss  se=%d err=%d %s" % (time.time() - t0, r["name"], r["result"], r["secs"], len(r["script_errors"]), len(r["errors"]), r["status"]), flush=True)
        json.dump(sorted(results, key=lambda x: [j["name"] for j in L].index(x["name"])), open(os.path.join(out, "results.json"), "w"), indent=1)

    # The longest first, so the pool ends together.
    par.sort(key=lambda j: -j["timeout"])
    with ThreadPoolExecutor(max_workers=a.jobs) as ex:
        for f in as_completed([ex.submit(run, j, out) for j in par]):
            done(f.result())
    for j in ser:
        done(run(j, out))
    order = [j["name"] for j in L]
    results.sort(key=lambda x: order.index(x["name"]))
    txt = "QA SWEEP %s  (%d jobs, %d min)\n\n%s\n\n%s\n" % (time.strftime("%Y-%m-%d %H:%M"), len(results), (time.time() - t0) / 60, table(results), details(results))
    if a.compare:
        txt += "\nCHANGES vs %s\n%s\n" % (a.compare, compare(json.load(open(a.compare)), results))
    open(os.path.join(out, "summary.txt"), "w", encoding="utf-8").write(txt)
    print("\n" + txt)


if __name__ == "__main__":
    main()
