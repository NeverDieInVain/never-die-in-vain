"""LASERJAGD - THE LINE and THE HARVEST on THE SAKAIGAWA LINE (the Developer 2026-11-27: "We want a front line as established
with trenches from other maps, but also more fortifications, gun emplacements, radar towers etc really sell the front line
aesthetic, so when we are near its busy with lots of firing and stuff going on, lots of missiles and artillery in staggered
salvos etc. Then Like in laserjagd horde, a similar beta placement, they gradually move across the map towards the line. This
faciliates two missions, a laserjagd on this map and a more general culling type mission").

Writes data/sorties/laserjagd_line/ (sortie.json + other_wing.json): LASERJAGD - HORDE (its base: the wall, the droves, the grades,
the stages) with THE LINE's own strength: a three-row trench with far more guns, the role table's fortifications (front.positions),
thinly held flank trenches north and south, and a much busier background front (front_life: more batteries and rocket sites,
firing more often). The mission "mission" block is LASERJAGD's own with the defences swapped: re-run this after changing
data/sorties/laserjagd/sortie.json's mission. The map, its towns and the role table: tools/gen_sakaigawa.py.

Run: python tools/sortie/gen_line.py
"""
import copy
import json
import re
import os

D = "data/sorties/"


def load(p):
    with open(p, encoding="utf-8") as f:
        return json.load(f)


def save(p, d):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "w", encoding="utf-8", newline="\n") as f:
        json.dump(d, f, indent=1, ensure_ascii=False)
        f.write("\n")


DEFENCES = {
    "_doc": "THE SAKAIGAWA LINE (scripts/defences.gd): the core a three-row fire trench thick with guns, the role table's fortifications behind it (front.positions), the flanks carried on north and south as one thin row each.",
    "seed": 53, "garrison": "skeleton",
    "lines": [
        {"line": "role:front.line", "front": "role:front.front_dir", "depth": 3, "row_gap": 70, "comm_every": 240, "bunkers": 9, "pillboxes": 6, "ammo": 4,
         "searchlights": 700,
         "guns": [{"type": "hmg", "count": 30}, {"type": "autocannon", "count": 20}, {"type": "heavy", "count": 8}, {"type": "mortar", "count": 12}, {"type": "rockets", "count": 6}]},
        {"line": "role:front.wide.left", "front": "role:front.front_dir", "depth": 1, "comm_every": 400, "bunkers": 3, "pillboxes": 2, "ammo": 1, "searchlights": 1200,
         "garrison": "skeleton", "guns": [{"type": "hmg", "count": 9}, {"type": "autocannon", "count": 6}, {"type": "heavy", "count": 2}, {"type": "mortar", "count": 3}]},
        {"line": "role:front.wide.right", "front": "role:front.front_dir", "depth": 1, "comm_every": 400, "bunkers": 3, "pillboxes": 2, "ammo": 1, "searchlights": 1200,
         "garrison": "skeleton", "guns": [{"type": "hmg", "count": 9}, {"type": "autocannon", "count": 6}, {"type": "heavy", "count": 2}, {"type": "mortar", "count": 3}]},
    ],
    "positions": "role:front.positions",
}

FRONT_LIFE = {
    "_doc": "THE BUSY LINE (scripts/front_life.gd): nine batteries and six rocket sites behind the line firing nearly twice as often as LASERJAGD's (staggered: each on its own clock), the line's machine guns, mortars and flares.",
    "line": "role:front.wide.all", "front_dir": "role:front.front_dir", "c": "role:front.c", "batteries": 9, "rocket_sites": 6, "arty_k": 1.8,
}


# THE LINE'S ARMOUR (the Developer 2026-11-27: "thin out the literal soldiers it doesnt need tons of little guys, abstract it with
# more gun emplacements and tanks / IFV's"): the trenches on a skeleton garrison, more guns in them, and tank and IFV pairs dug in
# along the core behind the trench. Offsets in the front's face frame from role:front.c (350 m behind the line): [along the line,
# back (+) / forward (-)]; SortieGen._front_face turns them with the line.
def armour():
    out = []
    for i, lat in enumerate((-1500, -500, 500, 1500)):  # (4 + 4 pairs over the sector under attack: 15 pairs cost ~0.47 ms a frame, measured 2026-11-27)
        out.append({"name": "line_mbt_%d" % i, "type": "mbt", "count": 2, "at": "role:front.c", "offset": [float(lat), -190.0], "face": 0.0, "spacing": 70.0, "orders": "hold"})
    for i, lat in enumerate((-1950, -1000, 0, 1000)):
        out.append({"name": "line_ifv_%d" % i, "type": "ifv", "count": 2, "at": "role:front.c", "offset": [float(lat), -240.0], "face": 0.0, "spacing": 55.0, "orders": "hold"})
    return out


# THE WAR ROUND US (the Developer 2026-11-27: "the concept is that this is a war not centered around us. Beta attack the line, in
# constant never ending slow streams - eventually this pressure would result in it breaking. We go in with our mission, but the
# backdrop is a greater war going on"; "in laserjagd horde we have a large wave of beta gradually moving, that shoudl be in this
# map, and as they die off more arrive from behind"):
#  - THE WAVE: LASERJAGD - HORDE's wall, its clusters, its late groups and its top-up droves from behind exactly as they are.
#  - THE STREAMS: thin columns of STREAM_N BETA walking in on the line at STREAM_SPEED m/s, one every STREAM_EVERY s, formed up
#    2.2-2.9 km out along the ~3 km of line in front of our sector (the Developer 2026-11-27: "the attack doesnt have to be the
#    lieteral entire length of the line ... the attack might be happening in a more localised region"; the rest of the line's
#    war is front_life's cheap far fire), from the sortie's first second to its last: in every beat, whatever the flight is
#    doing (the director's "default_pace": the pace of a beat that names none, and of the time after the bombers), and in the
#    push and the kill under the wall's own droves. At most STREAM_POOL of them out at once (the director's pool).
#  - THE FIRST STREAMS: six such columns already out in no man's land at the start, so the line's guns are at work as you lift off.
#  - The far line either side: front_life (FRONT_LIFE above). Nothing here ends when our mission does.
STREAM_N = 45
STREAM_EVERY = 14.0
STREAM_SPEED = 7.5
STREAM_POOL = 8
STREAM = {"first": 3.0, "every": STREAM_EVERY, "waves": 9999, "max_alive": 9999, "toward": "line", "arrive": [2200.0, 2900.0], "spread": 1600.0, "speed": STREAM_SPEED}


def first_streams():
    out = []
    for i, (x, z) in enumerate(((-900, 600), (-1200, -1200), (-1500, 1400), (-1800, -400), (-2100, 900), (-2400, -1500))):
        out.append({"group": "line_stream", "nest_slot": 0, "at": [x, z], "rx": 45.0, "rz": 45.0, "count": STREAM_N, "column": [0, z, 380.0], "drift": 0.0,
                    "assault": True, "assault_speed": STREAM_SPEED, "mix": {"tank": 0.78, "grappler": 0.19, "warrior": 0.03}, "lasers": 0})
    return out


def stream_pace(p):
    """A pace of LASERJAGD - HORDE's (its droves from behind kept as they are) with THE STREAMS as its waves."""
    p = copy.deepcopy(p)
    p.update(STREAM)
    return p


def hold_pace(p, count):
    """The hold's waves were `count` strong; the director's formations are STREAM_N now: the same BETA a minute, in thin waves."""
    p = copy.deepcopy(p)
    k = float(count) / STREAM_N
    if "waves" in p:
        p["waves"] = int(round(int(p["waves"]) * k))
    if "every" in p:
        p["every"] = round(float(p["every"]) / k, 1)
    return p


def line_director(horde):
    d = copy.deepcopy(horde["director"])
    base_count = int(d["count"])
    d.update({"pool": STREAM_POOL, "count": STREAM_N, "destroyers": 1, "rx": 130.0, "rz": 32.0, "default_pace": "line"})
    d["pace"]["line"] = dict(STREAM)
    for k in ("push", "kill"):
        d["pace"][k] = stream_pace(d["pace"][k])
    base_hold = copy.deepcopy(d["pace"]["hold"])
    g = copy.deepcopy(horde["grades"])
    for name, spec in g.items():
        if not isinstance(spec, dict) or not isinstance(spec.get("director"), dict):
            continue
        gd = spec["director"]
        gcount = int(gd.get("count", base_count))
        gd.update({"pool": STREAM_POOL, "count": STREAM_N, "destroyers": 1})
        gp = gd.setdefault("pace", {})
        for k in ("push", "kill"):
            if k in gp:
                gp[k] = stream_pace(gp[k])
        gh = dict(base_hold)
        gh.update(gp.get("hold", {}))
        gp["hold"] = hold_pace({k: v for k, v in gh.items() if k in ("waves", "every")} | gp.get("hold", {}), gcount)
    d["pace"]["hold"] = hold_pace(base_hold, base_count)
    return d, g


CULL_BRIEF = {}  # (LASERJAGD's briefer and params: CULLING's own, off THE LINE's mission)


def main():
    base = load(D + "laserjagd/sortie.json")
    mission = copy.deepcopy(base["mission"])
    mission["zone"] = "sakaigawa"
    mission["defences"] = DEFENCES
    # (the briefer and the params are LASERJAGD - HORDE's: Sakaigawa is one of its maps, Kurenai briefs it, the
    # Developer 2026-12-01; CULLING keeps LASERJAGD's own, CULL_BRIEF)
    CULL_BRIEF.update({k: mission.pop(k) for k in ("briefer", "params")})
    horde = load(D + "laserjagd_horde/sortie.json")
    director, grades = line_director(horde)
    line = {
        "_doc": "LASERJAGD - THE LINE (the Developer 2026-11-27). GENERATED by tools/sortie/gen_line.py (edit that and re-run it). LASERJAGD - HORDE on THE SAKAIGAWA LINE with the line's own strength: the heavier trench line and fortifications (mission.defences; the rest of 'mission' is LASERJAGD's own, copied), the busier background front (front_life). Everything else is its base's.",
        "id": "laserjagd_line", "base": "laserjagd_horde",
        "mission": mission,
        "front_life": FRONT_LIFE,
        "weathers": {"clear": 4, "overcast": 4, "rain": 1},  # (the Developer 2026-11-27, report #1: "no sunset missions for this map please": LASERJAGD's "dusk" left out)
        "nest_formations": horde["nest_formations"] + first_streams(),
        "director": director,
        "grades": grades,
        "allies_extra": [dict(a, spacing=400.0) if a.get("name") == "line_a10" else a for a in load(D + "laserjagd_horde/sortie.json")["allies_extra"]] + armour(),  # (the A-10s 400 m apart, were HORDE's 100: the Developer's playtest 2026-11-27 19:21 #5, "space the a10s out so they arent both righ next to each other")
    }
    save(D + "laserjagd_line/sortie.json", line)
    save(D + "laserjagd_line/other_wing.json", load(D + "laserjagd_horde/other_wing.json"))
    tpl = load("data/missions/hunt_laser_line.json")
    tpl["sortie"] = "laserjagd_line"
    save("data/missions/hunt_laser_line.json", tpl)
    print("laserjagd_line written")


# --- CULLING OPERATION: THE LINE (the Developer 2026-11-27: "a more general culling type mission, where the goal is to just kill
# large numbers of beta instead of just laser class"): the same wall marching on the same line, the objective the flights' kill
# count (the kill beat's until "kills": Story's own rule), no bombers: when the count's made the flight goes back behind the line
# and home (no GET CLEAR stage). The Laser-class are still in the wave (the ceiling, the danger), just not the objective.
QUOTA = 2000  # (every kill on the map, the guns' too, the Developer 2026-11-28: "yes they should count, we cani ncrease the killcap accordingly"; the guns made about half the kills in a 45 s look, so twice the thousand)
QUOTA_S = format(QUOTA, ",")

RADIO = {
    "st_lc_01_in": {"speaker": "01", "tags": "[focused] [firm]",
                    "ja": "タカ全機、今日はレーザー級狩りじゃない。数を減らす。群れの先頭を叩くよ。撃てるだけ撃て。上には出るな、レーザー級はまだ中にいる。",
                    "en": "All Taka, we're not hunting Laser-class today. We're thinning them out. We hit the front of the wave and kill everything we can. Stay low, the Laser-class are still in there."},
    "st_lc_01_push1": {"speaker": "01", "tags": "[firm] [urgent]", "ja": "減ってきた。タカ全機、前に出るよ。押し戻す。ついてきて。",
                       "en": "They're thinning out. All Taka, we're moving up. Push them back. Stay with me."},
    "st_lc_01_push2": {"speaker": "01", "tags": "[firm] [urgent]", "ja": "まだ押せる。もっと前へ。撃ち続けて。",
                       "en": "We can push further. Keep moving up. Keep shooting."},
    "st_lc_cp_done": {"speaker": "CP", "tags": "[firm] [relieved]",
                      "ja": "CPより全機。所定の撃破数に達した。残敵は防衛線の火砲で阻止できる。戦闘を離脱し、防衛線後方へ戻れ。",  # (GPT's wording 2026-11-27; recorded: audio/radio/st_lc_cp_done.wav)
                      "en": "CP to all flights. That's the count. The line's guns can stop what's left. Break off and get back behind the line."},
    "st_lc_01_out": {"speaker": "01", "tags": "[firm]", "ja": "聞いたね。全機、離脱。低いまま線まで戻るよ。",
                     "en": "You heard them. All Taka, break off. Stay low all the way back to the line."},
    "st_lc_03_out": {"speaker": "03", "tags": "[tired] [wry]", "ja": "二千やって、まだあんなにいるのかよ。",
                     "en": "Two thousand of them dead and there are still that many left."},
}
# (recorded lines: the Developer 2026-11-27, report #14 "did we get a proper recall order?": CP's call voiced; the rest text only)
VOICED = {"st_lc_cp_done"}
# The generated pilots' stand-ins for the wing's lines (data/pilot_pool.json "map", as tools/sortie/gen_snd_lines.py's): without one a
# generated 01 / 03 says nothing at all for a st_lc_* line (the radio helper's finding 2026-11-27: "generated pilot 01 has no
# stand-in"): the lead's orders in her own pool words (sl_move: "on me, move"; sl_recall as LASERJAGD's st_sj_01_out), 03's relief.
# Since 2026-12-21 (wingvoice) each line has its own pool take in every voice (lc_01_in.a ...: tools/sortie/gen_wing_pool_lines.py
# writes them); the old generic stand-in is the alt.
POOL_MAP = {
    "st_lc_01_in": {"cat": "lc_01_in", "alt": "sl_move"}, "st_lc_01_push1": {"cat": "lc_01_push1", "alt": "sl_move"},
    "st_lc_01_push2": {"cat": "lc_01_push2", "alt": "sl_move"}, "st_lc_01_out": {"cat": "lc_01_out", "alt": "sl_recall"},
    "st_lc_03_out": {"cat": "lc_03_out", "alt": "relief"},
}
BRIEF = [
    {"id": "lc_b_open", "speaker": "HQ", "tags": "[cold] [measured] [stern]",
     "ja": "境川防衛線だ。西から大群が線に向かって動いている。線の砲は、この数をそのままでは止めきれない。爆撃隊は今日は別の戦区にいる。だから、お前たちが数を減らす。",
     "en": "This is the Sakaigawa line. A wave is moving on it from the west, and the line's guns can't stop that many as they are. The bombers are in another sector today. So you are going to thin it out."},
    {"id": "lc_b_kill", "speaker": "HQ", "tags": "[cold] [measured]",
     "ja": "目標は撃破数だ。両小隊と砲の戦果を合わせて二千。大群は線から三キロまで来ている。線の砲が届く距離でその先頭を叩き、倒しながら押し戻せ。レーザー級は群れの中にまだいる。狙う必要はないが、頭を上げれば撃たれる。数に達したら、線の後ろへ戻れ。",
     "en": "The objective is the count: two thousand, between the two flights and the guns. The wave is three kilometres from the line. Hit its front where the line's guns can reach, and push it back as you kill. The Laser-class are still inside it. You don't have to hunt them, but they will shoot you if you climb. When you've made the count, come back behind the line."},
]
DESCS = {
    "C": "Full support: the guns, mostly the short run from the FARP. One huge wall of BETA marching on the line, topped up as you kill. Make the count with SHIDEN flight, then come home.",
    "B": "The pad or the FARP, the guns. One huge wall of BETA marching on the line, Laser-class through it, topped up as you kill. Make the count with SHIDEN flight, then come home.",
    "A": "Dangerous: the long run in, a bigger wall, faster Laser-class. Make the count, then come home.",
    "S": "Aces only: the biggest wall, the fast-recharging Laser-class through it. Make the count, then come home.",
}


# THE CULL AT THE LINE (the Developer 2026-11-27, after flying both: "the culling one is very similiar to laserjagd, could we start our
# fight close to the front line, so its more of a pushing back the beta as we cull, rather than flying in the middle like for
# laserjagd"): the same wave (LASERJAGD - HORDE's slices, clusters and late groups) but already close: its front row CULL_NEAR m
# out from the line, its back row CULL_FAR m, marching on the trench. The flight meets it in front of the wire (CULL_POSTS[0])
# and goes forward a post at a time as the count climbs (CULL_STEPS kills at each): pushing them back off the line.
# Playtest 2 (the Developer 2026-11-27, player-debug_2026-11-27_15-40-23 #1 "bizarre waypointing just happened", #2 "beta need to be
# moved up, i didnt say we literally stand on the line and fight, i just said we fight closer to the line instead of flying ages
# into the middle of the beta horde away from the line"; "I didnt say 'a static fight on the front line', because now we looped
# back around, stand on the line where nothing is happening. I just meant the fight takes place CLOSER to the front line, nearer
# our allies vs laserjagd flying deep into beta formation"): the first post was 700 m from the trench, close enough that the line's
# own hold rule (LinePosts) took the lead back onto the trench's posts. Now: the wave 3-4.5 km out, the flight meeting its front
# edge 2.2 km out (in sight and reach of the line's guns, far outside the trench posts) and going on out from there.
CULL_NEAR = 3000
CULL_FAR = 4000  # (was 4500: packed 2026-12-05 to a densest km^2 of ~210, as the zone's wall: tools/gen_sakaigawa.py)
# FROM THE LINE OUT (the Developer 2026-12-06: "have the TSFs land near the front line and just engage from there, advancing into the pack
# as they kill, rather than trying to fly into the middle of it all"; the herds now keep coming on when engaged, Swarm ENGAGED_ADVANCE):
# the flight lands on the first post 1.75 km out from the line (well clear of the trench posts' 700 m) and steps out 300 m a post as
# the count climbs, to the wave's front edge at most (its front row starts 3 km out), never into the middle of the wall as before
# (-2200 / -3000 / -3800).
CULL_POSTS = [[-1500, 0], [-1800, 0], [-2100, 0], [-2400, 0], [-2700, 0]]
CULL_STEPS = [400, 400, 400, 400, 400]
CULL_ADVANCE = 30.0  # km/h, Taka-1 forward from post to post (was 90, then 45: the Developer 2026-12-06, "a general advance slowly killing everything")
FORT_KILLS = 100  # a Fort-class killed counts this many (the Developer 2026-11-28; the Fort-class themselves: data/sorties/strains.json "line_cull")
assert sum(CULL_STEPS) == QUOTA


def cull_beats():
    """The kill: one beat a post (CULL_POSTS), each ending on CULL_STEPS kills; the lead down on her legs at each (end "post"),
    the flight fighting round her in jump mode, then on to the next post at walking pace."""
    out = []
    made = 0
    say = {1: [[0.0, "reveal", "THEY'RE THINNING - PUSH OUT"], [0.3, "urgent", "st_lc_01_push1"]], 3: [[0.3, "urgent", "st_lc_01_push2"]]}
    for i, post in enumerate(CULL_POSTS):
        bid = "kill_in" if i == 0 else "kill_push%d" % i
        b = {"id": bid, "objective": "CULL THE WAVE", "tally": [made, QUOTA], "kills_all": True, "fort_kills": FORT_KILLS,
             "key": "LAND - KILL EVERYTHING - STAY UNDER THE CEILING" if i == 0 else "FORWARD WITH TAKA-1 - KEEP KILLING", "waypoint": post,
             "pilot": "fight", "director": "kill"}
        if i == 0:
            b.update({"merge": "kill", "start": "role:front.cross", "start_heading": post})  # (a debug start: from the line's front)
        else:
            b.update({"start": CULL_POSTS[i - 1], "start_heading": post})
        b["awake"] = ["nest"]
        b["lead"] = {"mode": "plan", "to": post, "speed": 110.0 if i == 0 else CULL_ADVANCE, "agl": 12.0, "end": "post", "standoff": 0.0}
        b["plan_label"] = "ADVANCE"
        b["cues"] = [[0.0, "urgent", "st_lc_01_in"]] if i == 0 else say.get(i, [])
        made += CULL_STEPS[i]
        b["until"] = {"kills": CULL_STEPS[i]}
        b["next"] = "kill_push%d" % (i + 1) if i + 1 < len(CULL_POSTS) else "kill_done"
        out.append(b)
    return out


def cull_wall(line):
    """THE LINE's formations with the wall, the clusters and the late groups placed by hand close to the line (not the zone's
    "horde" table: that one is LASERJAGD's, 5-7 km out). The first streams as they are."""
    zs = (-1950, -650, 650, 1950)  # (were +-850 / +-2550: packed 2026-12-05)
    at = {}
    for i, z in enumerate(zs):
        at["role:nest.h%d" % i] = [-CULL_FAR, z + 400]
        at["role:nest.h%d" % (i + 4)] = [-CULL_NEAR, z]
    mid = -(CULL_NEAR + CULL_FAR) // 2
    for i, z in enumerate((-1750, -350, 950, 2200)):
        at["role:nest.c%d" % i] = [mid, z]
    out = copy.deepcopy(line["nest_formations"])
    for f in out:
        k = f.get("at")
        if isinstance(k, str) and k in at:
            f["at"] = at[k]
            if k.startswith("role:nest.h"):
                f["rx"], f["rz"] = 500.0, 800.0  # (the zone's slices: rx its depth toward the line, rz its width along it)
    return out


def cull():
    v2 = load(D + "laserjagd_v2/sortie.json")
    horde = load(D + "laserjagd_line/sortie.json")  # (THE LINE's own grades: the streams at the line)
    stages = [st for st in v2["stages"] if st["id"] != "exit"]
    grades = copy.deepcopy(horde["grades"])
    for g, spec in grades.items():
        if not isinstance(spec, dict) or not spec.get("allowed"):
            continue
        spec["weights"].pop("exit", None)
        spec.pop("hold_timer", None)
        spec["desc"] = DESCS.get(g, spec.get("desc", ""))
        dr = spec.get("director", {})
        dr.pop("setpiece", None)  # (the charge at the line belonged to the hold: no hold here)
        dr.get("pace", {}).pop("hold", None)
    label = "THE WAVE: %s KILLS BEFORE IT REACHES THE LINE" % QUOTA_S
    # HIS BRIEFING, HIS VOICE (the Developer 2026-12-12: "kuzes voice is apparenetly female (kurenais)"): HORDE's own briefing
    # blocks (intel, pack_briefing, briefing_close) are Kurenai's recordings, and CULLING took them from its base with Col. Kuze
    # at the lectern. His own again: LASERJAGD (NEW)'s threat estimate, each pack's own lines (the cull's target among them,
    # which HORDE's "find the Laser-class" had replaced), his close. The supply salvo's step has no voice: his recording
    # says there's no resupply, and there is one here (the guns pack's "request"), as HORDE's rows say.
    hb = load(D + "laserjagd_horde/sortie.json")
    cull_brief = dict(CULL_BRIEF, params=copy.deepcopy(hb["mission"]["params"]))
    kuze_close = copy.deepcopy(load(D + "laserjagd/sortie.json")["briefing_close"][-1])
    supply = dict({k: v for k, v in hb["briefing_close"][0].items() if k != "line"}, secs=5.0)
    # (the launch in his takes that name no place: the packs' own say Kamiyama and thirteen kilometres, Kitayama's; the push
    # without HORDE's "save your rounds for the Laser-class": here it's the count)
    packs = {}
    for k in ("pad", "farp"):
        packs["start_" + k] = copy.deepcopy(load(D + "laserjagd_v2/start_%s.json" % k)["briefing"])
        packs["start_" + k][0]["line"] = "sj_b_%s_g" % k
    through = copy.deepcopy(load(D + "laserjagd_horde/push_contested.json")["briefing"])
    through = json.loads(json.dumps(through).replace('"role:nest.approach"', json.dumps(CULL_POSTS[0])))
    for k, cut in (("en", " Go through the front of it and save your rounds for the Laser-class."), ("ja", "前縁を突き抜けて、弾はレーザー級のために取っておけ。")):
        assert through[0][k].endswith(cut)
        through[0][k] = through[0][k][:-len(cut)]
    packs["push_contested"] = through
    sortie = {
        "_doc": "CULLING OPERATION: THE LINE (the Developer 2026-11-27: 'a more general culling type mission, where the goal is to just kill large numbers of beta instead of just laser class'). GENERATED by tools/sortie/gen_line.py (edit that and re-run it). Built on LASERJAGD - THE LINE (the wall marching on THE SAKAIGAWA LINE, the droves, the busy line): the kill beat ends on the flights' kill count (QUOTA, kill_assault.json), there are no bombers and no GET CLEAR stage: count made, back behind the line, home. The Laser-class stay in the wave as the ceiling.",
        "id": "line_cull", "base": "laserjagd_line",
        "mission": cull_brief,  # (its briefer: LASERJAGD's, as before; Sakaigawa's LASERJAGD now has HORDE's)
        "intel": copy.deepcopy(load(D + "laserjagd_v2/sortie.json")["intel"]),
        "pack_briefing": packs,
        "briefing_close": [supply, kuze_close],
        "stages": stages,
        "grades": grades,
        "nest_formations": cull_wall(horde),
        "nest_groups": {"8": {"names": {"nest_label": label, "nest_count": "one wave"},
                              "facts": [{"stage": "kill", "en": "TARGET: " + label + "; LASER-CLASS STILL IN IT; IT KEEPS BEING TOPPED UP",
                                         "ja": "目標：大群が防衛線に達する前に%d体撃破。群れの中にレーザー級あり。後続が絶えず補充される" % QUOTA, "when": "brief"}]}},
        "briefing_open": [{"line": "lc_b_open", "title": "CULLING OPERATION: THE SAKAIGAWA LINE", "cam": {"fit": ["role:start.this", "role:nest.sector"], "pad": 1500}, "params": ["FLIGHT"],
                           "do": [{"t": "mark", "at": "role:start.this", "kind": "base", "label": "TAKA FLIGHT", "keep": True},
                                  {"t": "area", "id": "sector", "at": "role:nest.sector", "r": 2800, "label": "THE WAVE (TRACKED)", "col": "laser", "delay": 1.0, "keep": True},
                                  {"t": "route", "id": "march", "pts": ["role:nest.sector", "role:front.c"], "col": "laser", "dashed": True,
                                   "label": "ON THE MOVE: MARCHING ON {front_name}", "label_at": 0, "delay": 2.0, "secs": 2.0}]}],
    }
    save(D + "line_cull/sortie.json", sortie)
    # A GENERAL ADVANCE (the Developer 2026-12-06 player-debug 12-55-27 #5: "for culling, lasers shoudlnt be a specific waypoint
    # target leading us through the entire horde, this is a general advance slowly killing everything mission"): SHIDEN keeps
    # its station abreast on the wave (no split off for Laser-class groups), the kill's posts are named ADVANCE (not LASERS),
    # no Laser-class tally, and Taka-1 walks the line forward slowly (CULL_ADVANCE km/h between posts).
    ow = load(D + "laserjagd_horde/other_wing.json")
    ow["formation"].pop("split", None)
    ow["_doc"] = "CULLING OPERATION: THE LINE's second wing (tools/sortie/gen_line.py): LASERJAGD - HORDE's, without its split for Laser-class groups: on its station abreast of Taka the whole cull (the Developer 2026-12-06: a general advance). " + ow.get("_doc", "")
    save(D + "line_cull/other_wing.json", ow)
    # the push ends in front of the wire, not at the wave's far side (LASERJAGD - HORDE's pack with its end moved)
    push = json.loads(json.dumps(load(D + "laserjagd_horde/push_contested.json")).replace('"role:nest.approach"', json.dumps(CULL_POSTS[0])))
    save(D + "line_cull/push_contested.json", push)
    kill = {
        "stage": "kill", "id": "assault", "name": "CULL THE WAVE",
        "about": "Stage 3, THE CULL: the flight down into the wave in jump mode (THE GRIND), the director's droves topping it up; the beat ends when the flights' kills since it began reach the count (until kills). Then back behind the line (kill_done).",
        "entry": {"mode": "any"}, "exit": {"mode": "noe", "at": "role:front.approach"},
        "briefing": [{"line": "lc_b_kill", "title": "CULL THE WAVE: %s KILLS" % QUOTA_S, "chip": 4, "cam": [CULL_POSTS[0], 7000],
                      "do": [{"t": "objective", "id": "kill", "at": CULL_POSTS[0], "r": 1400, "label": label}]}],
        # THE COUNT ON SCREEN (the Developer 2026-11-28: "it needs a kill coutn so we know how close we are ... the kill count should
        # be global i.e. allies included"): a beat's "tally": [made before it, of]: the objective reads CULL THE WAVE: 412 / 1,000
        # (Story: everyone's kills, both flights').
        "beats": cull_beats() + [
            {"id": "kill_done", "objective": "COUNT MADE - BACK BEHIND THE LINE", "key": "FOLLOW TAKA-1 - NOE", "waypoint": "role:front.approach", "pilot": "follow",
             "start": CULL_POSTS[-1], "start_heading": "role:front.approach", "awake": ["nest"],
             "lead": {"mode": "plan", "to": "role:front.approach", "speed": 140.0, "agl": 30.0, "end": "through"},
             "cues": [[0.0, "hunt_done"], [0.2, "reveal", "COUNT MADE: %s BETA KILLED" % QUOTA_S], ["+0.3", "urgent", "st_lc_cp_done"], ["+0.3", "urgent", "st_lc_01_out"],
                      ["+0.4", "say", "st_lc_03_out"]],
             "until": {"cues": 0.3, "t": 60.0}, "next": "@next"},
        ],
    }
    save(D + "line_cull/kill_assault.json", kill)
    save("data/radio_lines_line.json", {
        "_doc": "CULLING OPERATION: THE LINE's lines (written by tools/sortie/gen_line.py: edit that and re-run it). \"unvoiced\": written, not recorded yet (the Developer approves the mission first; then docs/VOICE_PROMPTING.md).",
        "lines": {k: (dict(v) if k in VOICED else dict(v, unvoiced=True)) for k, v in RADIO.items()}})
    # Col. Kuze's briefing pieces into data/briefing_lines.json (as tools/sortie/gen_strike.py does: added, or replaced while unvoiced)
    p = "data/briefing_lines.json"
    raw = open(p, encoding="utf-8").read()
    nl = "\r\n" if "\r\n" in raw else "\n"
    d = json.loads(raw)
    have = {x["id"]: i for i, x in enumerate(d["lines"])}
    for b in BRIEF:
        v = dict(b, unvoiced=True)
        if b["id"] in have:
            if d["lines"][have[b["id"]]].get("unvoiced"):
                d["lines"][have[b["id"]]] = v
        else:
            d["lines"].append(v)
    with open(p, "w", encoding="utf-8", newline="") as f:
        f.write((json.dumps(d, ensure_ascii=False, indent=2) + "\n").replace("\n", nl))
    # (pilot_pool.json is hand-formatted: the map's entries are inserted / replaced as text, one line each)
    pp = "data/pilot_pool.json"
    raw = open(pp, encoding="utf-8").read()
    nl2 = "\r\n" if "\r\n" in raw else "\n"
    body = raw.replace("\r\n", "\n")
    for k in POOL_MAP:
        body = re.sub(r'\n  "%s": \{[^}]*\},' % re.escape(k), "", body)
    i = body.index('\n "map": {') + len('\n "map": {')
    body = body[:i] + "".join('\n  "%s": %s,' % (k, json.dumps(v, ensure_ascii=False)) for k, v in POOL_MAP.items()) + body[i:]
    assert all(k in json.loads(body)["map"] for k in POOL_MAP)
    with open(pp, "w", encoding="utf-8", newline="") as f:
        f.write(body.replace("\n", nl2))
    tpl = load("data/missions/hunt_laser_line.json")
    for k in ("obsolete", "_obsolete"):  # (THE LINE's LASERJAGD went off the board 2026-12-01; the cull didn't)
        tpl.pop(k, None)
    tpl.update({"id": "line_cull", "name": "CULLING OPERATION: THE LINE", "name_ja": "間引き作戦・境川", "order": 7, "sortie": "line_cull",
                "board_art": "res://assets/board/culling_line.png",
                "_doc": "CULLING OPERATION: THE LINE (the Developer 2026-11-27: 'a more general culling type mission, where the goal is to just kill large numbers of beta instead of just laser class'): LASERJAGD - THE LINE's wall on THE SAKAIGAWA LINE with a kill count as the objective and no bombers (data/sorties/line_cull, tools/sortie/gen_line.py).",
                "description": "A wave is marching on the Sakaigawa line and the guns can't stop that many. Go down into it with SHIDEN flight and help the guns kill two thousand of them before it reaches the trenches. The Laser-class are still in there."})
    save("data/missions/line_cull.json", tpl)
    print("line_cull written (quota %d)" % QUOTA)


main()
cull()
