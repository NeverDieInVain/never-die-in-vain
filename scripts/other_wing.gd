class_name OtherWing
extends Node
## THE OTHER FLIGHT (LASERJAGD; the Developer 2026-10-19): a second flight of four Type-89 Kagerou,
## fully AI, hunting the same Laser-class wave on its own up a DIFFERENT push route. It launches with
## the player's flight, fights its own advance waves, shares the search (finding the wave first puts
## the player's flight onto it), kills Laser-class groups (they count toward the objective and the
## SL's tally: the groups left are the groups left, whoever killed them), takes losses and can be
## wiped out or stall: its share of the groups then falls back on the player's flight (the kill
## stage hunts every living group). It is outmatched by design (a veteran lead and green wingmen,
## its own waves, the herds surge at it): it helps, it never wins the sortie. At the exit it
## withdraws (if anyone's left) and is taken out of the world once it's back over the line.
##
## A sortie MODIFIER, not a stage (data/sorties/<type>/other_wing.json): SortieGen.roll draws
## subs.other_wing after every other draw (no other pick of a seed changes), weighted per grade
## ("chance"); --sortie-roll=...,wing:on|off or --other-wing=on|off forces it. SortieGen.compile
## calls compile_into (its route, places, waves, the briefing's step, a fact); StorySortie.setup
## makes the node when the compiled story has an "other_wing" block.
##
## Host: four Wingman nodes in slots SLOT0..SLOT0+3 (21-24, in Game.wing: the BETA hunt them, the
## Laser-class burn them, the radar draws them in the other wings' violet), led by their own
## Story.Lead (Story.leader_for) that this node flies through its phases:
##   park -> transit (to its crossing of the line) -> push (its route, its waves woken as it comes)
##   -> find (exact fix: straight on; vague / late / none: it sweeps until it or the player's flight
##   finds them) -> approach (and with guns in the roll, a hold short of the wave until the fire
##   mission or the player's KILL stage) -> attack (a ring on its share of the herds; then helps on
##   the rest once the player's flight is in the kill) -> withdraw -> retired (out of the world)
## and broken / stalled / bingo / dry / the exit -> withdraw; everyone dead -> lost.
## Clients: RemotePilot puppets on the host's state (main.gd sends every AI Wingman's), and its
## radio and its few events over Net.sortie_ev "ow" (NET_PROTOCOL 54).
## Every flight-wide reading of Game.wing (supply, the acting SL, the wind-down, the roster, the
## tally, the debrief's losses, weapons hold) skips its slots: owns().
## Log: OTHERWING lines (phases, waves, groups, losses, a status line every 10 s); --owlog for more.
##
## IN FORMATION (LASERJAGD - ANIME, the Developer 2026-10-27: "a full flight, 8 TSFs, fly together"; the file's
## "formation" block): no route, waves or search of its own. It launches with the player's flight and its lead flies a
## STATION off the flight's lead (the story's lead: one route authority, MISSION_RULES 1.1), "station" over the line
## and the push, "station_kill" in a kill beat; its wingmen fly their slots off her as ever. It's part of the flight's
## kill doctrine (Story._kd_wing: in_formation), never withdraws on its own (the flight's exit is its exit) and is never
## "the other flight" in the briefing's route: Kuze's step says it flies with you. "loadouts": a named loadout per
## slot (data/loadouts.json).

const SLOT0 := 21
const N := 4
const CFG_PATH := "res://data/sorties/%s/other_wing.json"
const COL := Color(0.62, 0.6, 0.78)
const RADIO_COL := Color(0.78, 0.7, 1.0)  # (the radar's FRIEND_OTHER: another wing's pale violet)


## Is wing slot `slot` one of the other flight's (never the player's flight)?
## SETTINGS > HUD & CAMERA > OTHER FLIGHT: false = one summary line on the roster, true = a row per pilot (Hud._roster). Read once, cached.
static var roster_each_cache := -1


static func roster_each() -> bool:
	if roster_each_cache < 0:
		roster_each_cache = 1 if bool(Game.get_setting("display", "other_flight_each", false)) else 0
	return roster_each_cache == 1


static func set_roster_each(on: bool) -> void:
	roster_each_cache = 1 if on else 0
	Game.save_setting("display", "other_flight_each", on)


static func owns(slot) -> bool:
	var s := int(slot)
	return (s >= SLOT0 and s < SLOT0 + N) or ReliefFlight.owns(s) or DriftAmbush.owns(s) or OrbitalDivers.owns(s) or OpFlights.owns(s)  # (THE RELIEF FLIGHT's slots too, SHIDEN's in BEACHHEAD's drift, THE ORBITAL DIVERS', a game operation's TSF FLIGHTS: not the player's flight)


# --- the roll and the compile (static: SortieGen calls in) ---

static var _cfgs := {}  # type -> its other_wing.json ({} none), read once


static func cfg_of(type: String) -> Dictionary:
	if type == "":
		return {}
	if not _cfgs.has(type):
		var p := CFG_PATH % type
		var d = Mods.read_json(p) if FileAccess.file_exists(p) else null
		_cfgs[type] = d if d is Dictionary else {}
	return (_cfgs[type] as Dictionary).duplicate(true)


static func _arg() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--other-wing="):
			return a.substr(13).to_lower()
	return ""


## SortieGen.roll's modifier: 1 the other flight flies, 0 it doesn't, -1 the type has none (no sub-roll).
## One draw whenever the type has one (forced or not), after every other draw of the roll.
static func roll_sub(type: String, grade: String, rng: RandomNumberGenerator, forced: Dictionary) -> int:
	var c := cfg_of(type)
	if c.is_empty():
		return -1
	var x := rng.randf()
	var f := String(forced.get("wing", _arg())).to_lower()
	if f in ["on", "1", "yes", "true"]:
		return 1
	if f in ["off", "0", "no", "false"]:
		return 0
	return 1 if x < float((c.get("chance", {}) as Dictionary).get(grade, 0.0)) else 0


## The flight callsign it flies under: the first of the file's that isn't the player's flight.
static func callsign_for(c: Dictionary, player_flight: String) -> String:
	for x in c.get("callsigns", ["SHIDEN", "OBORO"]):
		if String(x) != player_flight:
			return String(x)
	return "OBORO"


## SortieGen.compile: the other flight's block (story["other_wing"]), its waves (into forms: before
## the grade's BETA knobs), its briefing step and its fact. Nothing when the roll didn't draw it.
static func compile_into(template: Dictionary, r: Dictionary, ctx: Dictionary, story: Dictionary, forms: Array,
		briefing: Array, facts: Array, packs: Array) -> void:
	if int(r.get("subs", {}).get("other_wing", 0)) != 1:
		return
	var type := String(r.get("type", ""))
	var c := cfg_of(type)
	if c.is_empty():
		return
	var grade := String(r.get("grade", "B"))
	if grade == "":
		grade = "B"
	if c.has("formation"):
		_compile_formation(template, r, c, grade, story, briefing, facts)
		return
	# The player's push route: the push pack's exit ("role:push.<route>.2").
	var mine := ""
	var guns := true
	for e in packs:
		var pk: Dictionary = e[1]
		if String(e[0]) == "push":
			var ex := String(pk.get("exit", {}).get("at", ""))
			if ex.begins_with("role:push."):
				mine = ex.get_slice(".", 1)
		elif String(e[0]) == "arty":
			guns = bool(pk.get("guns", true)) and String(r["picks"].get("arty", "none")) != "none"
	var routes: Dictionary = ctx["roles"].get("push", {})
	var cands: Array = routes.keys().filter(func(k): return String(k) != mine and routes[k] is Array and (routes[k] as Array).size() >= 2)
	cands.sort()
	if cands.is_empty():
		push_warning("other wing: no second push route on zone %s (the player's: %s): not flown" % [ctx["zone"], mine])
		return
	# The route on the wave's side: the one whose end is nearest the rolled site (seeded on a tie).
	var sites: Array = ctx["roles"].get("nest_sites", [])
	var sc := Vector2.ZERO
	if not sites.is_empty():
		var si := clampi(int(r.get("subs", {}).get("nest_site", 0)), 0, sites.size() - 1)
		sc = Vector2(float(sites[si]["c"][0]), float(sites[si]["c"][1]))
	var route := String(cands[0])
	var bd := INF
	for k in cands:
		var pts: Array = routes[k]
		var endp: Array = pts[pts.size() - 1]
		var d := Vector2(float(endp[0]), float(endp[1])).distance_to(sc) + float(absi(hash(str(r.get("seed", 0)) + String(k))) % 100)  # (a tie: the seed's)
		if d < bd:
			bd = d
			route = String(k)
	var rpts: Array = []
	for q in routes[route]:
		rpts.append([float(q[0]), float(q[1])])
	# Its crossing: the point of the line nearest its route's first point; and 600 m back on our side.
	var line = SortieGen._res("role:front.line", ctx)
	var fdv = SortieGen._res("role:front.front_dir", ctx)
	var fwd := Vector2(0, -1)
	if fdv is Array and (fdv as Array).size() >= 2 and not (fdv[0] is Array):
		fwd = Vector2(float(fdv[0]), float(fdv[1])).normalized()
	var r0 := Vector2(float(rpts[0][0]), float(rpts[0][1]))
	var cross := r0 - fwd * 900.0
	if line is Array and (line as Array).size() >= 2 and line[0] is Array:
		var best := INF
		for i in (line as Array).size() - 1:
			var a := Vector2(float(line[i][0]), float(line[i][1]))
			var b := Vector2(float(line[i + 1][0]), float(line[i + 1][1]))
			var ab := b - a
			var tq := clampf((r0 - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
			var q := a + ab * tq
			if q.distance_to(r0) < best:
				best = q.distance_to(r0)
				cross = q
	var back := cross - fwd * 700.0
	var path := [[snappedf(back.x, 1.0), snappedf(back.y, 1.0)], [snappedf(cross.x, 1.0), snappedf(cross.y, 1.0)]] + rpts
	# Its own waves, on its route (push_waves.<route>.<n>): asleep till it comes.
	var wv: Array = []
	var wcfg: Array = (c.get("waves", {}) as Dictionary).get(grade, (c.get("waves", {}) as Dictionary).get("B", []))
	for i in wcfg.size():
		var w: Dictionary = wcfg[i]
		var at = SortieGen._role(ctx, "push_waves.%s.%d" % [route, int(w.get("at", 0))])
		if at is Dictionary and at.has("x"):
			at = [float(at["x"]), float(at["z"])]
		if not (at is Array) or (at as Array).size() < 2:
			continue
		var g := "ow_w%d" % (i + 1)
		forms.append({"group": g, "at": [float(at[0]), float(at[1])], "rx": float(c.get("wave_rx", 330.0)), "rz": float(c.get("wave_rz", 150.0)),
			"count": int(w.get("count", 250)), "asleep": true, "drift": 0.0, "mix": (c.get("wave_mix", {"tank": 0.6, "warrior": 0.3, "grappler": 0.1}) as Dictionary).duplicate()})
		wv.append({"group": g, "at": [float(at[0]), float(at[1])]})
	# The search (the roll's FIND): exact, it knows; vague / late, the search area; none, every site's
	# search point, nearest its route's end first (the true one moves with the wave).
	var fix := String(r["picks"].get("find", "exact"))
	if fix == "tracked":
		fix = "exact"  # (FIND tracked, 2026-10-25: the satellites have the wave's area; it goes there as on an exact fix)
	var search: Array = []
	if fix in ["vague", "late"]:
		search.append(SortieGen._res("role:nest.search", ctx))
	elif fix == "none" and not sites.is_empty():
		var si2 := clampi(int(r.get("subs", {}).get("nest_site", 0)), 0, sites.size() - 1)
		var endv := Vector2(float(rpts[rpts.size() - 1][0]), float(rpts[rpts.size() - 1][1]))
		var order: Array = []
		for i in sites.size():
			var sp: Array = sites[i].get("search", sites[i]["c"])
			var q := [float(sp[0]), float(sp[1])]
			if i == si2:
				q = SortieGen._moving(ctx, q)
			order.append(q)
		order.sort_custom(func(a, b): return Vector2(float(a[0]), float(a[1])).distance_to(endv) < Vector2(float(b[0]), float(b[1])).distance_to(endv))
		search = order
	var fl := Radio.flight_for(template, String(template.get("id", "")))
	var cs := callsign_for(c, fl)
	var names: Dictionary = ctx.get("names", {})
	var rname := String(names.get("route_" + route, route.to_upper()))
	var rname_ja := String(names.get("route_%s_ja" % route, rname))
	var wings: Dictionary = Radio.callsigns().get("wings", {})
	var cs_ja := String(wings.get(cs, {}).get("ja", cs))
	var blk: Dictionary = c.duplicate(true)
	for k in ["_doc", "chance", "waves", "_waves_doc", "classes", "_classes_doc", "callsigns", "_callsigns_doc"]:
		blk.erase(k)
	blk["callsign"] = cs
	blk["route"] = route
	blk["player_route"] = mine
	blk["path"] = path
	# The start's own way out (the player's flight flies it too: off Hill 512's ridge, out of the wave's sight).
	var outw = SortieGen._role(ctx, "rtb.this.out")
	var outl: Array = []
	for q in (outw if outw is Array else []):
		if q is Dictionary and q.has("x"):
			outl.append([float(q["x"]), float(q["z"])])
		elif q is Array and (q as Array).size() >= 2 and not (q[0] is Array):
			outl.append([float(q[0]), float(q[1])])
	blk["out"] = outl
	blk["waves"] = wv
	blk["fix"] = fix
	blk["search"] = search
	blk["guns"] = guns
	blk["grade"] = grade
	blk["classes"] = (c.get("classes", {}) as Dictionary).get(grade, ["VETERAN", "PILOT", "ROOKIE", "ROOKIE"])
	blk["seed"] = int(r.get("seed", 0))
	blk["route_name"] = rname
	story["other_wing"] = blk
	var label := "%s FLIGHT" % cs
	facts.append({"en": "%s: %s" % [label, rname], "ja": "%s小隊：%s" % [cs_ja, rname_ja], "when": "brief", "stage": "push"})
	# The briefing: its route on the map after the player's push, Col. Kuze's word on it (sj_b_ow_<cs>, when recorded).
	var bline := "sj_b_ow_%s" % cs.to_lower()
	var has_line := false
	var bl = Mods.read_json("res://data/briefing_lines.json") if FileAccess.file_exists("res://data/briefing_lines.json") else {}
	for l in (bl.get("lines", []) if bl is Dictionary else []):
		if String(l.get("id", "")) == bline:
			has_line = true
	var step := {"title": "%s - %s" % [label, rname], "chip": 2,
		"cam": {"fit": [path[1], path[path.size() - 1], SortieGen._res("role:nest.sector", ctx)], "pad": 900},
		"do": [{"t": "route", "id": "ow_route", "pts": path.slice(1), "col": "ally", "flight": 4, "label": label, "label_at": 1, "secs": 2.5, "keep": true}]}
	if has_line:
		step["line"] = bline
	else:
		step["secs"] = 5.0
	var at_i := briefing.size()
	for i in briefing.size():
		var st = briefing[i]
		if st is Dictionary:
			for d in st.get("do", []):
				if d is Dictionary and String(d.get("id", "")) == "push":
					at_i = i + 1
	briefing.insert(at_i, step)


## IN FORMATION's compile: the block (no route, waves or search), a fact and Kuze's step on the map.
static func _compile_formation(template: Dictionary, r: Dictionary, c: Dictionary, grade: String, story: Dictionary,
		briefing: Array, facts: Array) -> void:
	var fl := Radio.flight_for(template, String(template.get("id", "")))
	# ("callsign": "flight": the player's own flight's, numbered on from "number_from": TAKA 5-8, one flight of 8)
	var fc: Dictionary = c.get("formation", {})
	var cs := fl if String(fc.get("callsign", "")) == "flight" else callsign_for(c, fl)
	var wings: Dictionary = Radio.callsigns().get("wings", {})
	var cs_ja := String(wings.get(cs, {}).get("ja", cs))
	var blk: Dictionary = c.duplicate(true)
	for k in ["_doc", "chance", "waves", "_waves_doc", "classes", "_classes_doc", "callsigns", "_callsigns_doc"]:
		blk.erase(k)
	blk["callsign"] = cs
	blk["path"] = []
	blk["out"] = []
	blk["waves"] = []
	blk["search"] = []
	blk["fix"] = "exact"
	blk["grade"] = grade
	blk["classes"] = (c.get("classes", {}) as Dictionary).get(grade, ["VETERAN", "PILOT", "PILOT", "ROOKIE"])
	blk["seed"] = int(r.get("seed", 0))
	story["other_wing"] = blk
	var n0 := int(fc.get("number_from", 1))
	if n0 > 1 and numbers_taken():
		n0 = 1  # (the lobby's humans in 05-08: it'll fly under its own name, setup)
		cs = own_name(fl)
		cs_ja = String(wings.get(cs, {}).get("ja", cs))
	var label := "%s %d-%d" % [cs, n0, n0 + N - 1] if n0 > 1 else "%s FLIGHT" % cs
	facts.append({"en": "%s: THE SECOND WING, ABREAST OF YOU (8 TSF)" % label, "ja": "%s：第二分隊、並列飛行（戦術機8機）" % label.replace(cs, cs_ja), "when": "brief", "stage": "start"})


## WING SIZE 8 (list item 26): a human flies one of 05-08 this sortie, the numbers IN FORMATION's flight takes as the player
## flight's 5-8 ("callsign": "flight"); it flies under a name of its own, 1-4, then, so no two pilots answer to one callsign on
## the radio, the HUD or the debrief. Every machine in the sortie has the same roster (the flight's humans).
static func numbers_taken() -> bool:
	for sl in range(Net.FLIGHT + 1, Net.MAX_PILOTS + 1):
		if Net.is_human(sl):
			return true
	return false


## ...and the name it takes then: one no other flight of these sorties uses (THE RELIEF FLIGHT's OBORO / SHIDEN, BEACHHEAD's
## drift SHIDEN: DriftAmbush.CS), never the player flight's own.
static func own_name(player_flight: String) -> String:
	for x in OWN_NAMES:
		if String(x) != player_flight:
			return String(x)
	return "HOMURA"


const OWN_NAMES := ["HAYATE", "SHIGURE"]


static func in_formation(slot) -> bool:
	return owns(slot) and not ReliefFlight.owns(int(slot)) and not OrbitalDivers.owns(int(slot)) and not OpFlights.owns(int(slot)) and _formation_on


static var _formation_on := false  # (this run's other flight flies in formation: set by setup)


# --- the run ---

var s: Story
var ss: StorySortie
var m
var cfg: Dictionary = {}
var host := true
var lead := Story.Lead.new()
var _nav: FlightNav = lead.navi("OTHERWING", "the other flight")  # HOW it moves: the shared layer (scripts/flight_nav.gd)
var pilots: Array = []  # Wingman (host) / RemotePilot (client), index 0..3 = slots SLOT0..SLOT0+3
var members: Array = []  # the generated pilots flying them (PilotGen.generate dictionaries)
var cs := "SHIDEN"
var first_n := 1  # its first number (IN FORMATION's "number_from": TAKA-5..8; 1 when WING SIZE 8 has humans there: numbers_taken)
var cs_en := "Shiden"
var cs_ja := "シデン"
var phase := "park"
var t := 0.0
var phase_t := 0.0
var path: Array = []  # Vector3: back of the line, the crossing, its route's points
var path_i := 0
var lost := 0
var found := false  # it found the Laser-class first (StorySortie._found takes it as the flight's)
var groups_killed := 0
var lasers_killed := 0
var outcome := ""  # "" flying; "withdrawn", "lost", "stalled", "broken"...
var retired := false
var _why := ""
var _gi := -1  # the objective group's swarm nest index
var _share: Array = []  # the herds (blob indices) that are its own job
var _target := -1  # the herd it's on
var _herds := {}  # blob -> [living Laser-class centroid (Vector3), n]
var _herd_t := 0.0
var _dead_seen := {}  # laser id -> true
var _last_by := {}  # blob -> the slot of the last Laser-class of it to die
var _kill_t := -100.0  # its last Laser-class kill
var _waves: Array = []  # {group, at, gi, woken}
var _wave_t := 0.0
var _go_at := -1.0
var _search_i := 0
var _hold_t := 0.0
var _stand := 0.0  # the ring's standoff now
var _cover_t := 0.0
var _cover_who := -1
var _pinned_t := 0.0
var _near_n := 0
var _near_t := 0.0
var _pending: Array = []  # [due t, Callable]: a change that waits for its order to be said
var _say_q: Array = []  # [due t, Callable]: lines that wait a beat
var _chat_t := -100.0
var _kill_say_t := -100.0
var _griefs := 0
var _loss_calls := 0
var _contact_said := false
var _across_said := false
var _log_t := 0.0
var _surge_t := 0.0
var _seen_contact := false
var _log := true
var _vlog := "--owlog" in OS.get_cmdline_user_args()
var _lull_test := "--ow-lull-test" in OS.get_cmdline_user_args()
var _init_sent := 0


func setup(story: Story, p_ss: StorySortie, block: Dictionary) -> void:
	s = story
	ss = p_ss
	m = story.m
	cfg = block
	host = Net.is_host()
	_formation_on = cfg.has("formation")
	cs = String(cfg.get("callsign", "SHIDEN"))
	first_n = int(cfg.get("formation", {}).get("number_from", 1))
	if first_n > 1 and numbers_taken():
		cs = own_name(cs)  # (its own name, numbered 1-4)
		first_n = 1
	var wd: Dictionary = Radio.callsigns().get("wings", {}).get(cs, {})
	cs_en = String(wd.get("en", cs.capitalize()))
	cs_ja = String(wd.get("ja", cs))
	_nav.alt = float(cfg.get("agl", 28.0))
	_nav.log = _log
	_gi = int(s.groups.get(ss.obj_group, -1))
	for q in cfg.get("path", []):
		path.append(_v3(q))
	for q in cfg.get("out", []):
		_out.append(_v3(q))
	for w in cfg.get("waves", []):
		_waves.append({"group": String(w["group"]), "at": _v3(w["at"]), "gi": int(s.groups.get(String(w["group"]), -1)), "woken": false})
	members = _make_members()
	_face_on_the_net()
	for mb in members:
		PilotVoice.preload_bank(String(mb["voice"]))
	PilotVoice.preload_bank("_glue")
	# Where it stands: a second row behind the player's flight, in the start's own frame.
	var st0: Array = Story.start_of(m.mission_data, 0)
	var base: Vector3 = st0[0]
	var yaw: float = st0[1]
	var b := Basis(Vector3.UP, yaw)
	var parks: Array = cfg.get("park", [[-90.0, 170.0], [-30.0, 170.0], [30.0, 170.0], [90.0, 170.0]])
	# ("park_hangar": its own places when the start is THE SEAWALL's box hangar: on the four launch spots, the first to go;
	# set down on the hall's floor, not the hill's top over it)
	var in_hangar: bool = SeawallSite.hangar and cfg.has("park_hangar") and SeawallHangar.inside(Vector3(base.x, SeawallSite.tube_o.y, base.z))
	if in_hangar:
		parks = cfg["park_hangar"]
	lead.pos = base + b * Vector3(float(parks[0][0]) if _formation_on else 0.0, 0, float(parks[0][1]))
	lead.pos.y = Terrain.height(lead.pos.x, lead.pos.z)
	_home = lead.pos  # (where it comes back to: its own row, not on top of the player's flight)
	lead.yaw = yaw
	lead.noe = false
	lead.agl = _nav.alt
	var liv := Livery.normalize(cfg.get("livery", {}))
	var classes: Array = cfg.get("classes", ["VETERAN", "PILOT", "ROOKIE", "ROOKIE"])
	for i in N:
		var slot := SLOT0 + i
		var pk: Array = parks[mini(i, parks.size() - 1)]
		var at := base + b * Vector3(float(pk[0]), 0, float(pk[1]))
		at.y = Terrain.height(at.x, at.z)
		if in_hangar:
			at.y = Terrain.ground_top(at.x, at.z)
		var label := "%s-%d" % [cs, i + first_n]  # (IN FORMATION: TAKA-5..8)
		var mb: Dictionary = members[i]
		m.hud.names[slot] = [label, String(mb["callsign"])]
		Radio.CAST[str(slot)] = {"name": "%s  %s" % [label, String(mb["callsign"])], "col": RADIO_COL, "look": mb["look"], "gen": true, "voice": String(mb["voice"])}  # ("voice": VoiceMute, the Developer 2026-11-19: "cull them... I cant assess acting when its a constant mix of both v3 and v4")
		var l2 := liv.duplicate(true)
		var los: Array = cfg.get("loadouts", [])
		if i < los.size() and String(los[i]) != "":
			l2 = Livery.with_loadout(l2, String(los[i]))  # (IN FORMATION: the slot's named loadout, data/loadouts.json)
		else:
			l2 = Livery.with_wing_loadout(l2, i + 1)  # (none named: its position's fit, THE WING'S OWN LOADOUTS, data/loadouts.json "wing_loadouts")
		if _log:
			LogBatch.out("OTHERWING fit %s: %s (pintle %s, shield %s, hand sword %s)" % [label, Livery.loadout_of(l2), l2.get("pintle", ""), l2.get("shield", false), l2.get("hand_sword", "none")])
		if host:
			var wm := Wingman.new()
			wm.slot = slot
			wm.flight = "other"  # (THE TSF CHOICE: MechModel.style_for)
			wm.radio_call.connect(_on_call.bind(i))
			wm.died.connect(_on_died)
			wm.setup(str(slot), _off("slots", i), at, COL, l2)
			wm.yaw = yaw
			wm.label = label
			wm.story_park = true
			var fl := _off("flanks", i)
			wm.flank = fl
			var cl := String(classes[mini(i, classes.size() - 1)])
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--ow-class="):
					var oc := arg.substr(11).to_upper().split(",")
					cl = oc[mini(i, oc.size() - 1)]  # (tests: its machines at these classes in slot order, the last repeated: ROOKIE, or VETERAN,ROOKIE)
			var cl0 := cl
			cl = PilotGen.pt_class("shiden", cl)  # (the PLAYTESTING page's WING SKILL for SHIDEN)
			if cl != cl0:
				LogBatch.out("PILOTRANKS %s flies as %s (PLAYTESTING: SHIDEN %s; rolled %s)" % [label, cl, String(PilotGen.pt_skill.get("shiden", "")), cl0])
			if cl in PilotRanks.ids():
				wm.set_skill(PilotRanks.skill(cl))
				wm.pilot_class = cl
			if i == 0:
				wm.hunt_nest = _gi  # (its lead goes for the Laser-class first, wherever they are: Wingman._pick_target; the green ones fight what's on them)
			m.world_root.add_child(wm)
			Game.wing.append(wm)
			pilots.append(wm)
		else:
			var rp := RemotePilot.new()
			rp.flight = "other"
			rp.setup(slot, COL, l2)
			rp.callsign = str(slot)
			rp.pos = at
			rp.position = at
			m.world_root.add_child(rp)
			Game.wing.append(rp)
			m.remotes[slot] = rp
			pilots.append(rp)
	if host:  # (their figures for an eject or a drag-out, built now at the load: Set4Figure.warm_more)
		var looks: Array = []
		for w in pilots:
			looks.append(PilotFigure.look_of(w))
		var tw0 := Time.get_ticks_usec()
		var nw := Set4Figure.warm_more(looks)
		LogBatch.out("FIGURES warmed %d more for the other flight in %.0f ms" % [nw, (Time.get_ticks_usec() - tw0) / 1000.0])
	if host and _formation_on:
		for w in pilots:
			if w is Wingman:
				w.hunt_nest = -1  # (IN FORMATION: the flight's doctrine hands out the Laser-class, as to the player's wingmen)
	Net.sortie_ev.connect(_on_net)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ow-map="):
			_dump_map(a.substr(9))
	if _log:
		var mlist := []
		for i in N:
			mlist.append("%d %s (%s, %s, voice %s)" % [SLOT0 + i, members[i]["callsign"], classes[mini(i, classes.size() - 1)], members[i]["pers"], members[i]["voice"]])
		LogBatch.out("OTHERWING setup: %s FLIGHT on %s (the player's flight: %s), fix %s, guns %s, %d waves, path %s; %s%s" % [cs, cfg.get("route", "?"), cfg.get("player_route", "?"),
			cfg.get("fix", "?"), cfg.get("guns", false), _waves.size(), str(cfg.get("path", [])), ", ".join(mlist), "" if host else " (client: puppets)"])


func _exit_tree() -> void:
	_formation_on = false
	for i in N:
		Radio.CAST.erase(str(SLOT0 + i))
	if host and not _summary_done and _log:
		_summary()  # (the sortie's over with it still out there: where it was)


static func _v3(q) -> Vector3:
	var x := float(q[0])
	var z := float(q[1])
	return Vector3(x, Terrain.height(x, z), z)


func _off(key: String, i: int) -> Vector3:
	var a: Array = (cfg.get(key, {}) as Dictionary).get(str(i), [0.0, 0.0, 0.0])
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## THE FLIGHT'S VOICE ON THE NET (the Developer's playtest 2026-11-09, "incorrect portrait on shiden": the "SD" lines showed the army's
## radio operator): the face of one of its own pilots, a woman's as the voice is (Radio's "SD", data/radio_lines.json; HUD: a "look" is drawn as a pilot's face).
## With no members, SD's own portrait (assets/portraits/sd.png, f24affdbc) is what shows.
func _face_on_the_net() -> void:
	if not Radio.CAST.has("SD") or members.is_empty():
		return
	var face: Dictionary = members[0]
	for mb in members:
		if String((mb["look"] as Dictionary).get("body", "")) == "female":
			face = mb
			break
	Radio.CAST["SD"]["look"] = face["look"]


## The four pilots (PilotGen.generate, seeded from the roll: every machine draws the same four), clear of
## each other and of the generated pilots flying in the player's flight (their voices and callsigns).
func _make_members() -> Array:
	var taken := {"callsign": {}, "portrait": {}, "voice": {}}
	for sl in range(1, Net.MAX_PILOTS + 1):
		var fm := PilotGen.flying(sl)
		if not fm.is_empty():
			taken["callsign"][String(fm.get("callsign", ""))] = true
			taken["voice"][String(fm.get("voice", ""))] = true
			taken["portrait"][String(fm.get("look", {}).get("portrait", ""))] = true
	var out := []
	var seed := int(cfg.get("seed", 1)) * 31 + 7
	var k := 0
	while out.size() < N and k < 40:
		var mb := PilotGen.generate(seed, k, taken)
		k += 1
		if taken["callsign"].has(mb["callsign"]) or taken["voice"].has(mb["voice"]):
			continue
		taken["callsign"][mb["callsign"]] = true
		taken["voice"][mb["voice"]] = true
		taken["portrait"][String(mb["look"].get("portrait", ""))] = true
		out.append(mb)
	while out.size() < N:
		out.append(PilotGen.generate(seed, 100 + out.size(), {}))
	return out


# --- the host's tick ---

func tick(dt: float) -> void:
	t += dt
	phase_t += dt
	_tick_lines()
	if not host:
		return
	if _lull_test and t >= 3.0:
		# (tests, --ow-lull-test: the player with the flight's most kills, then the day's word: to Taka-4 by name)
		_lull_test = false
		Game.add_stat(Game.player.slot, "kills", 99.0)
		_lull_say("ow_you_did", false)
	if _init_sent < 3 and Net.online() and t >= [0.5, 3.0, 10.0][_init_sent]:
		_init_sent += 1
		Net.send_sortie_ev("ow", {"k": "init", "members": members.map(func(mb): return {"callsign": mb["callsign"], "voice": mb["voice"], "look": mb["look"]})})
	if retired or phase == "lost":
		return
	if not _skip_checked:
		_skip_checked = true
		_skip_ahead()
	for i in range(_pending.size() - 1, -1, -1):
		if t >= float(_pending[i][0]):
			var f: Callable = _pending[i][1]
			_pending.remove_at(i)
			f.call()
	_lull_tick(dt)
	if _formation_on:
		_formation_tick(dt)
		_log_tick(dt)
		return
	_herd_t -= dt
	if _herd_t <= 0.0:
		_herd_t = 0.25
		_look_herds()
	_near_t -= dt
	if _near_t <= 0.0:
		_near_t = 0.5
		_near_n = m.swarm.near(lead.pos, float(cfg.get("stall", {}).get("r", 380.0))).size()
	_waves_tick(dt)
	_surge_tick(dt)
	_lod_tick(dt)
	_rules()
	match phase:
		"park":
			_park_tick()
		"transit", "push":
			_route_tick(dt)
		"find":
			_find_tick(dt)
		"approach", "hold":
			_approach_tick(dt)
		"go", "withdraw_order":
			_nav.guard(Vector3.INF, phase)
			_nav.coast(dt, true)  # (the order's being said: as it was, slowing; over a herd never below the guard's floor)
		"attack":
			_attack_tick(dt)
		"screen":
			_screen_tick(dt)
		"withdraw":
			_withdraw_tick(dt)
	_log_tick(dt)


## ITS WORD IN A LULL (the Developer 2026-10-30: "shiden could comment on the mission during lulls e.g. good job, we did
## all the work if they did etc"): once nothing's been within LULL_R of any of its machines for LULL_QUIET s, one of them
## calls Taka (its own pool lines, "ow_*"; low chatter: never over a call or the story's own lines), LULL_GAP s apart at
## least: after Taka lost someone, a word on it (once); with the job done, on the day: "we did most of the work" when its
## kills beat ours by a third, "you stole the whole show" the other way, else "good shooting" (once); before that, a
## nervous check-in (twice at most). The wind-down asks for one more (lull_word).
const LULL_R := 600.0
const LULL_QUIET := 20.0
const LULL_GAP := 75.0
var _lull_q := 0.0
var _lull_t := -100.0
var _lull_said := {}
var _lull_chk := 0.0
var _lull_fought := false  # (a lull is only one after a fight: no "how are you holding up?" in the transit, where it fell into the
# story's own exchange and Taka-1's "Cut the chatter, Inazuma" seemed to answer it; the Developer 2026-11-19)


func _lull_tick(dt: float) -> void:
	if phase in ["park", "lost"] or alive_n() == 0 or SeawallSite.current != null:  # (THE SEAWALL: its own battle talk, by what's really going on: "it's gone quiet" in a siege was nonsense)
		return
	_lull_chk -= dt
	if _lull_chk > 0.0:
		_lull_q += dt
		return
	_lull_chk = 1.0
	for w in pilots:
		if w is Wingman and w.alive and not (m.swarm.nearest_active(w.pos, LULL_R) as Dictionary).is_empty():
			_lull_q = 0.0
			_lull_fought = true
			return
	_lull_q += dt
	if _lull_q < LULL_QUIET or t - _lull_t < LULL_GAP or not _lull_fought:
		return
	var cat := _lull_cat(false)
	if cat != "" and _lull_say(cat, true) > 0.0:
		_lull_q = 0.0


## The moment's category ("" nothing to say). end: the wind-down's (a check-in doesn't fit there).
func _lull_cat(end: bool) -> String:
	var lost := false
	for w in Game.wing:
		if not w.alive and not OtherWing.owns(int(w.slot)):
			lost = true
	if Game.player != null and not Game.player.alive:
		lost = true
	if lost and not _lull_said.has("ow_loss"):
		return "ow_loss"
	if s.ss != null and s.ss.objective_done():
		var ours := 0
		var theirs := 0
		for sl in Game.stats:
			if OtherWing.owns(int(sl)):
				ours += int(Game.stats[sl]["kills"])
			else:
				theirs += int(Game.stats[sl]["kills"])
		var c := "ow_good"
		if ours > theirs * 4 / 3 + 20:
			c = "ow_we_did"
		elif theirs > ours * 4 / 3 + 20:
			c = "ow_you_did"
		return "" if _lull_said.has("ow_day") else c
	if end or int(_lull_said.get("ow_lull", 0)) >= 2:
		return ""
	return "ow_lull"


func _lull_say(cat: String, low: bool) -> float:
	var who: Array = []
	for i in pilots.size():
		if pilots[i] is Wingman and pilots[i].alive:
			who.append(i)
	if who.is_empty():
		return 0.0
	var ln := _pilot_say(who[randi() % who.size()], cat, _lull_to(cat), false, low)
	if ln > 0.0:
		_lull_t = t
		var k := "ow_day" if cat in ["ow_good", "ow_we_did", "ow_you_did"] else cat
		_lull_said[k] = int(_lull_said.get(k, 0)) + 1
		if _log:
			LogBatch.out("OTHERWING %.1f lull word: %s (quiet %.0f s)" % [m.mission_t, cat, _lull_q])
	return ln


## Who a lull word goes to: the player's flight lead ("taka"), or the player ("player") for praise of the
## shooting when the player made most of their flight's kills: "You stole the whole show" over the net to
## Taka-1 read as meant for the player (the Developer 2026-11-02 #11), so it goes to them by name.
func _lull_to(cat: String) -> String:
	if not cat in ["ow_good", "ow_you_did"] or Game.player == null or not Game.stats.has(Game.player.slot):
		return "taka"
	var mine := int(Game.stats[Game.player.slot]["kills"])
	for sl in Game.stats:
		if not OtherWing.owns(int(sl)) and int(sl) != Game.player.slot and int(Game.stats[sl]["kills"]) >= mine:
			return "taka"
	return "player"


## The wind-down's turn (StorySortie._winddown_start's "ow" step): its word on the day, if it has one left.
func lull_word() -> bool:
	if not host or retired or alive_n() == 0:
		return false
	var cat := _lull_cat(true)
	return cat != "" and _lull_say(cat, false) > 0.0


## IN FORMATION: parked with the flight till it moves, then on its station off the flight's lead (the story's lead,
## the point the flight flies: one route authority). Its pace is the lead's plus the gap closed in STATION_K s, never
## under the lead's (MISSION_RULES 2: nobody slows near BETA), capped at STATION_V.
const STATION_K := 6.0
const STATION_V := 190.0


# --- THE SPLIT (LASERJAGD - ANIME, the Developer 2026-10-28: "splitting up the two wings so they are a bit further apart,
# hunting 2 (or 3) big groups of Laser-class. Still get that big battle feeling"; the formation's "split") ---
## Over the line and up the push on its station; at THE SATELLITE FIX (StorySortie.sat_done) it claims the Laser-class
## group furthest from the flight's lead (claimed(): the story's own kill waypoint leaves it alone while it lives and
## there's another) and goes for it: in at NOE to `hold_r` m short of it (outside the near field), holding there at
## speed till the flight's kill starts (or it's that close anyway), then THE KILL on its own: its lead on a post `post`
## m off the group on the legs, its machines grinding it (doctrine grind, their flank spots facing it: face_at, THE FRAY).
## Its group down with another left: back abreast of the flight to help (the story's doctrine and front from then on).
var _claim := -1  # the swarm blob (Laser-class group) it's on now
var _claims: Array = []  # THE PACKS: every group it's taken (its own packs), worked through nearest first
var _split_done := false
var _orbit_a := 0.0


func claimed() -> int:
	if _claim >= 0 and _herds.has(_claim) and alive_n() > 0:
		return _claim
	return -1


## Every group it's taken and that still has living Laser-class (the story's waypoint leaves them to it: Story._lhp_eligible).
func claimed_list() -> Array:
	var out := []
	if alive_n() > 0:
		for bi in _claims:
			if _herds.has(bi):
				out.append(bi)
	return out


func _split_on() -> bool:
	return (cfg.get("formation", {}) as Dictionary).has("split")


## What it takes at the split: with "packs": n (LASERJAGD (NEW) 2026-10-29, the Developer: "Taka hunts 2 packs of ~4 or 5
## Laser-class each, so does Shiden hunt their own packs, then a large more substantial chunk (10-15) in a main wave"),
## the n packs (strike_max or fewer Laser-class) furthest out on its side of the flight's way to the main wave (the
## biggest group); without, the one group furthest from the flight's lead (LASERJAGD - ANIME's split).
func _split_pick(sp: Dictionary) -> Array:
	var np := int(sp.get("packs", 0))
	if np <= 0:
		var bd := -1.0
		var far := -1
		for bi in _herds:
			var d := _flat(_herds[bi][0], s.lead.pos)
			if d > bd:
				bd = d
				far = int(bi)
		return [far] if far >= 0 else []
	var smax := int(sp.get("strike_max", 6))
	var main := -1
	var mn := -1
	for bi in _herds:
		if int(_herds[bi][1]) > mn:
			mn = int(_herds[bi][1])
			main = int(bi)
	var axis := Vector3(1, 0, 0)
	if main >= 0:
		var ax: Vector3 = _herds[main][0] - s.lead.pos
		ax.y = 0.0
		if ax.length() > 1.0:
			axis = ax.normalized()
	var right := Vector3(-axis.z, 0.0, axis.x)
	var side := 1.0 if float((cfg["formation"].get("station", [152, 0, 0]) as Array)[0]) >= 0.0 else -1.0
	var cand := []
	var far := String(sp.get("pick", "")) == "far"  # (LASERJAGD - HORDE, the Developer 2026-11-18: "the other 4 can fight further away from us though for FPS savings": the groups deepest in, the main one too)
	for bi in _herds:
		if (int(bi) != main or far) and int(_herds[bi][1]) <= smax:
			var off: Vector3 = _herds[bi][0] - s.lead.pos
			cand.append([_flat(_herds[bi][0], s.lead.pos) if far else off.dot(right) * side, int(bi)])
	cand.sort_custom(func(a, b): return float(a[0]) > float(b[0]))
	var out := []
	for i in mini(np, cand.size()):
		out.append(int(cand[i][1]))
	return out


## Returns true while the split flies the lead (the station's own tick is off).
func _split_tick(dt: float) -> bool:
	if not _split_on() or _split_done:
		return false
	var sp: Dictionary = cfg["formation"]["split"]
	if _claims.is_empty():
		if not (ss.sat_done or s.kd.active()) or _herds.size() < 2:
			return false
		_claims = _split_pick(sp)
		if _claims.is_empty():
			_split_done = true
			return false
		_set_phase("split", "it takes %s, off the flight" % ", ".join(_claims.map(func(b): return "herd %d (%d Laser-class)" % [b, int(_herds[b][1]) if _herds.has(b) else 0])))
		for w in pilots:
			if w is Wingman:
				w.hunt_nest = _gi
	# (on to its nearest group still standing)
	var bd := INF
	_claim = -1
	for bi in _claims:
		if _herds.has(bi):
			var d0 := _flat(_herds[bi][0], lead.pos)
			if d0 < bd:
				bd = d0
				_claim = int(bi)
	if _claim < 0:
		# its groups are down: back to the flight (at the main wave by now)
		_split_done = true
		for w in pilots:
			if w is Wingman:
				w.face_at = Vector3.INF
				w.doctrine = ""
		_set_phase("escort", "its groups are down: back abreast of the flight")
		return false
	var hp: Vector3 = _herds[_claim][0]
	var away := Vector3(lead.pos.x - hp.x, 0.0, lead.pos.z - hp.z)
	if away.length() < 1.0:
		away = Vector3(0, 0, 1)
	away = away.normalized()
	var d := _flat(hp, lead.pos)
	if phase == "split" and s.kd.active():
		_set_phase("attack_own", "the kill: on its own group")
	if phase == "split":
		var hold := hp + away * float(sp.get("hold_r", 1700.0))
		hold.y = Terrain.height(hold.x, hold.z)
		# (on its way at NOE; there, orbiting it at speed: never stopped near BETA, MISSION_RULES 2.2)
		var to := hold
		if _flat(hold, lead.pos) < 250.0:
			var a := t * 0.35
			to = hold + Vector3(cos(a), 0.0, sin(a)) * 400.0
		_fly(to, 120.0, dt, true)
		return true
	# ("grind": true, LASERJAGD - HORDE, the Developer 2026-11-18: "I dont want them flying in NOE constantly, they should go
	# to jump mode, and try and blaze away a bit, thin the numbers down": every group by the grind, strike_max only picks)
	var strike := int(sp.get("packs", 0)) > 0 and int(_herds[_claim][1]) <= int(sp.get("strike_max", 6)) and not bool(sp.get("grind", false))
	_go_at_group(hp, strike, sp, d, away, dt)
	return true


## THE WAVE (the Developer's playtest 2026-11-30, CULLING OPERATION: THE LINE: "shiden were sat in a field being useless
## shits not doing anything for several minutes"): a grind split ("grind": LASERJAGD - HORDE and the missions built on it)
## with no groups of its own (none picked, or TAKA's flight got there first) went back to its station off TAKA's lead and stand there
## for the rest of the kill, 0 BETA in its reach. Now, through the kill, it grinds the nearest part of the wave instead:
## an awake mass of WAVE_MIN or more, WAVE_MATE_R or more off TAKA's lead (its own fight, not on top of the player's) and
## within WAVE_R of it, kept till it's under WAVE_DONE or out of that ring (looked at every WAVE_EVERY s). None: the station.
const WAVE_MIN := 15
const WAVE_DONE := 5
const WAVE_MATE_R := 700.0
const WAVE_R := 4000.0
const WAVE_EVERY := 3.0
const WAVE_POST := 300.0  # m off its live BETA's middle (the split's 450 left the guns, PICK_R 450, short of most of it)
var _wave_bi := -1
var _wave_at := Vector3.ZERO  # (its live BETA's middle: the blob's own pos can sit off them)
var _wv_look_t := 0.0


func _wave_alive(b: Dictionary) -> int:
	var n := 0
	for c in b["creatures"]:
		if Swarm.balive(c):
			n += 1
	return n


## The middle of a mass's live BETA (its pos if none).
func _wave_mid(b: Dictionary) -> Vector3:
	var at := Vector3.ZERO
	var n := 0
	for c in b["creatures"]:
		if Swarm.balive(c):
			at += s._cpos(c)
			n += 1
	return at / float(n) if n > 0 else (b["pos"] as Vector3)


func _wave_tick(dt: float) -> bool:
	var sp: Dictionary = cfg.get("formation", {}).get("split", {})
	if not (bool(sp.get("grind", false)) and (s.kd.active() or taka_stage() == "kill") and hunt_mode == "" and hold_at == Vector3.INF):
		_wave_drop("")
		return false
	_wv_look_t -= dt
	if _wv_look_t <= 0.0:
		_wv_look_t = WAVE_EVERY
		var keep := false
		if _wave_bi >= 0 and _wave_bi < m.swarm.blobs.size():
			var b: Dictionary = m.swarm.blobs[_wave_bi]
			var dm := _flat(b["pos"], s.lead.pos)
			keep = _wave_alive(b) >= WAVE_DONE and dm >= WAVE_MATE_R * 0.6 and dm <= WAVE_R * 1.2
			if keep:
				_wave_at = _wave_mid(b)
		if not keep:
			var was := _wave_bi
			_wave_bi = -1
			var bd := INF
			for bi in m.swarm.blobs.size():
				var b: Dictionary = m.swarm.blobs[bi]
				if bool(b.get("asleep", false)) or bool(b.get("hidden", false)):
					continue
				var dm := _flat(b["pos"], s.lead.pos)
				if dm < WAVE_MATE_R or dm > WAVE_R:
					continue
				var d := _flat(b["pos"], lead.pos)
				if d < bd and _wave_alive(b) >= WAVE_MIN:
					bd = d
					_wave_bi = bi
			if _wave_bi >= 0:
				_wave_at = _wave_mid(m.swarm.blobs[_wave_bi])
			if _wave_bi != was:
				if _wave_bi >= 0:
					LogBatch.out("OTHERWING WAVE %.1f %s takes mass %d (%d BETA) %.1f km off, %.1f km from TAKA's lead" % [m.mission_t, cs, _wave_bi,
						_wave_alive(m.swarm.blobs[_wave_bi]), bd / 1000.0, _flat(m.swarm.blobs[_wave_bi]["pos"], s.lead.pos) / 1000.0])
				else:
					_wave_drop("nothing of the wave in reach: back on its station")
	if _wave_bi < 0:
		return false
	var hp: Vector3 = _wave_at
	if phase != "wave":
		_set_phase("wave", "the kill: grinding the wave on its own")
	var away := Vector3(lead.pos.x - hp.x, 0.0, lead.pos.z - hp.z)
	away = away.normalized() if away.length() > 1.0 else Vector3(0, 0, 1)
	_go_at_group(hp, false, {"post": WAVE_POST}, _flat(hp, lead.pos), away, dt)
	return true


func _wave_drop(why: String) -> void:
	if _wave_bi < 0 and phase != "wave":
		return
	_wave_bi = -1
	for w in pilots:
		if w is Wingman:
			w.face_at = Vector3.INF
			w.doctrine = ""
	if why != "":
		LogBatch.out("OTHERWING WAVE %.1f %s: %s" % [m.mission_t, cs, why])


## At a Laser-class group: a strike's passes or a grind's post (THE SPLIT's, THE HUNT's).
func _go_at_group(hp: Vector3, strike: bool, sp: Dictionary, d: float, away: Vector3, dt: float) -> void:
	if strike:
		# THE STRIKE on a pack: runs over it at NOE speed, round and round (KillDoctrine's orbit: ~STRIKE_ORBIT r),
		# its machines on the doctrine's strike (chaff on a charge, the guns on the pass)
		if d > float(sp.get("orbit_r", 500.0)) * 1.6:
			_orbit_a = atan2(lead.pos.z - hp.z, lead.pos.x - hp.x)
			_fly(hp, KillDoctrine.STRIKE_V, dt, true)
		else:
			_orbit_a += dt * KillDoctrine.STRIKE_V / float(sp.get("orbit_r", 500.0))
			var op := hp + Vector3(cos(_orbit_a), 0.0, sin(_orbit_a)) * float(sp.get("orbit_r", 500.0))
			_fly(op, KillDoctrine.STRIKE_V, dt, true)
	else:
		# THE GRIND on a big one: a post off its group, on the legs; its machines grinding it
		var post := hp + away * float(sp.get("post", 450.0))
		post.y = Terrain.height(post.x, post.z)
		_nav.fly(post, 30.0 if d < 900.0 else 110.0, dt, d >= 900.0, 2.0, 0.6, 5.0, false, "dir", phase)
	for w in pilots:
		if w is Wingman and w.alive:
			w.face_at = hp
			w.doctrine = KillDoctrine.STRIKE if strike else KillDoctrine.GRIND
			if not strike:
				w.fray_t += dt


## THE HUNT (a story's "ow_mode", THE SEAWALL; the Developer 2026-11-05: "they are TSFs, they should be flanking destroyers
## that are pounding in the wall, then when it ramps up trying to be proactive"). The flight in formation stops flying a
## station and goes where it's needed, one job at a time, kept till it's done or something worse turns up:
##   "flank": a Destroyer-class at the wall, nearest its stretch and clear of the flight's lead (HUNT_MATE_R): on its rear
##             quarter, where the rounds bite (Swarm.frontal; Wingman's pick won't shoot one from ahead).
##   "hunt":  through a breach, a Destroyer-class in the city first (it's levelling it); then a Laser-class group, a
##             Fort-class at the wall (HUNT_FORT_R; only once the Laser-class have dropped: sent after them on the march it
##             killed the first in 35 s, four by 4:15, and the carrier never reached the wall to drop its Laser-class), the
##             wall's Destroyer-class (within HUNT_NEAR_R: no hops across the map for these).
## Nothing to do: its station, along the wall (a world axis: off the lead's yaw it swung onto the beach as she turned, and
## SHIDEN stood there 4 min of THE BREACH, the audit 2026-11-05). The RTB ends it.
const HUNT_EVERY := 1.0
const HUNT_R := {"flank": 2200.0, "hunt": 5000.0}
const HUNT_MATE_R := 120.0  # (350 till the wall's attacked stretch was narrowed, 2026-11-06: that kept SHIDEN out of the fight altogether)
const HUNT_NEAR_R := 2500.0
const HUNT_FORT_R := 500.0
const FLANK_BACK := 110.0  # m behind it
const FLANK_SIDE := 150.0  # m to the side
const HUNT_RANK := {"city": 0, "laser": 1, "fort": 2, "wall": 3, "mass": 5, "": 9}
const HUNT_MASS_S := 25.0
var _hunt_mass := Vector3.INF
var _hunt_mass_face := Vector3.ZERO
var _hunt_mass_t := 0.0
## ("flank": the fleet and the wall's guns kill most Destroyer-class within seconds: taken from anywhere on its stretch, 10 jobs
## in 2 min, each dead before it got there, back and forth over 2 km without firing. Within FLANK_REACH of where it is, then;
## and a job over, it stays and fights there FLANK_LINGER s before going back to its station. 2026-11-05)
const FLANK_REACH := 1200.0
const FLANK_LINGER := 15.0
var _hunt_linger := 0.0
## (a Destroyer-class neither hurt nor killed in HUNT_DRY_S: off it for HUNT_DRY_OFF: 230 s parked on one, 2026-11-05)
const HUNT_DRY_S := 30.0
const HUNT_DRY_OFF := 60.0
var _hunt_hp := 0.0
var _hunt_hp_t := 0.0
var _hunt_off := {}  # creature id -> t it may be taken again
const HUNT_WALL_R := 300.0  # m from the wall: a Destroyer-class charging it counts as well as one already ramming
const HUNT_LASER_S := 50.0  # s without a Laser-class down: not getting anywhere, off that group...
const HUNT_LASER_OFF := 120.0  # ...for this long (four minutes of orbiting one, its rounds unfired, a pilot lost every 50 s: 2026-11-05)
var hunt_lasers := 0
var _hunt_skip := {}  # blob -> t it may be taken again
var _hunt_left := 0
var _hunt_kill_t := 0.0
var hunt_mode := ""  # "" | "flank" | "hunt"
var hunt_kills := 0
var _hunt_t := 0.0
var _hunt_kind := ""
var _hunt_c: Dictionary = {}
var _hunt_fort = null
var _hunt_bi := -1
var _hunt_side := 1.0
var _hunt_n := 0


## On a job (or lingering after one): its machines are off their line posts (Story's LINEPOSTS leaves them be).
func on_job() -> bool:
	return hunt_mode != "" and (_hunt_kind != "" or _hunt_linger > 0.0)


## (the posts held its four machines where they were while only its Story.Lead went flanking: 800+ m off the job, 2026-11-05)
func _hunt_posts(off: bool) -> void:
	var posts: Dictionary = s._lpst.get("posts", {})
	for w in pilots:
		if not (w is Wingman) or not w.alive or w.rearming:
			continue
		if off:
			w.story_post = Vector3.INF
		elif w.story_post == Vector3.INF and posts.has("OTHER:%d" % int(w.slot)):
			var e: Array = posts["OTHER:%d" % int(w.slot)]
			w.story_post = e[0]
			w.story_face = float(e[1])


func _hunt_clear() -> void:
	_hunt_kind = ""
	_hunt_c = {}
	_hunt_fort = null
	_hunt_bi = -1
	for w in pilots:
		if w is Wingman:
			w.face_at = Vector3.INF
			w.doctrine = ""
			w.focus_c = {}
			w.focus_blob = -1


## The job's still on? (Its Destroyer-class alive, its group standing, its Fort-class up.)
func _hunt_valid() -> bool:
	match _hunt_kind:
		"city", "wall":
			if not bool(Swarm.balive_or(_hunt_c, false)):
				if owns(_hunt_c.get("by", 0)):
					hunt_kills += 1
				return false
			if not bool(Swarm.bdet_or(_hunt_c, false)):
				return false  # (gone back into its mass: no one to flank)
			var hp := float(Swarm.bhp(_hunt_c))
			if hp < _hunt_hp - 0.01:
				_hunt_hp = hp
				_hunt_hp_t = t
			elif t - _hunt_hp_t > HUNT_DRY_S:
				_hunt_off[int(_hunt_c["id"])] = t + HUNT_DRY_OFF
				LogBatch.out("OTHERWING HUNT %.1f %s: off a Destroyer-class, no damage in %.0f s (hp %.1f, %.0f m from the lead, %s)" % [m.mission_t, cs, HUNT_DRY_S, hp, _flat(Swarm.bpos(_hunt_c), lead.pos), "ramming" if _hunt_c.has("wram") else "not at the wall"])
				return false
			return true
		"mass":
			return t < _hunt_mass_t
		"fort":
			return is_instance_valid(_hunt_fort) and not _hunt_fort.dead
		"laser":
			return int(_hunt_laser_group(_hunt_bi)[1]) > 0
	return false


## [the middle, how many alive] of Laser-class group bi.
func _hunt_laser_group(bi: int) -> Array:
	var at := Vector3.ZERO
	var n := 0
	for c in m.swarm.lasers:
		if int(Swarm.bblob(c)) == bi and Swarm.balive(c):
			at += s._cpos(c)
			n += 1
	return [at / float(maxi(n, 1)), n]


func _hunt_pick(anchor: Vector3) -> void:
	var r := float(HUNT_R.get(hunt_mode, 2200.0))
	var site = SeawallSite.current
	var best := {}
	var best_rank := int(HUNT_RANK[_hunt_kind])
	var best_d := INF
	var mate: Vector3 = s.lead.pos
	for c: Dictionary in m.swarm._active:
		if not Swarm.balive(c) or Swarm.bkind(c) != "destroyer":
			continue
		var d := _flat(Swarm.bpos(c), anchor)
		if d > r:
			continue
		var kind := "city" if hunt_mode == "hunt" and site != null and site.pour_on and site._inland(Swarm.bpos(c)) else "wall"
		if hunt_mode == "flank" and _flat(Swarm.bpos(c), lead.pos) > FLANK_REACH and not c.has("wram"):
			continue  # (one ramming the wall stays there: worth the flight; #10: "destroyers massing at wall and neither TSF wing is doing anything")
		if kind == "wall" and d > HUNT_NEAR_R:
			continue
		if t < float(_hunt_off.get(int(c["id"]), -1.0)):
			continue
		if kind == "wall" and ((not c.has("wram") and (site == null or not site._near_wall(Swarm.bpos(c), HUNT_WALL_R))) or (_flat(Swarm.bpos(c), mate) < HUNT_MATE_R and hold_at == Vector3.INF)):
			continue
		var rk := int(HUNT_RANK[kind])
		if rk < best_rank or (rk == best_rank and d < best_d and _hunt_kind != kind):
			best_rank = rk
			best_d = d
			best = {"kind": kind, "c": c}
	if hunt_mode == "hunt":
		var seen := {}
		for c in m.swarm.lasers:
			var bi := int(Swarm.bblob(c))
			if seen.has(bi) or not Swarm.balive(c) or bool(m.swarm.blobs[bi].get("asleep", false)) or t < float(_hunt_skip.get(bi, -1.0)):
				continue
			seen[bi] = true
			var g := _hunt_laser_group(bi)
			var d := _flat(g[0], anchor)
			var rk := int(HUNT_RANK["laser"])
			if d < r and (rk < best_rank or (rk == best_rank and d < best_d and _hunt_kind != "laser")):
				best_rank = rk
				best_d = d
				best = {"kind": "laser", "bi": bi}
		for f in FortClass.all:
			if not is_instance_valid(f) or f.dead or f.submerged or not f.awake or site == null or not site._lz_dropped or not site._near_wall(f.pos, HUNT_FORT_R):
				continue
			var d := _flat(f.pos, anchor)
			var rk := int(HUNT_RANK["fort"])
			if d < r and (rk < best_rank or (rk == best_rank and d < best_d and _hunt_kind != "fort")):
				best_rank = rk
				best_d = d
				best = {"kind": "fort", "f": f}
	if best.is_empty():
		# (the Developer's playtest 2026-11-09: "whats shiden 4 doing?": nothing left on the list, stood on the sand beside its lead: to the nearest hole, to fight round it)
		if hunt_mode == "hunt" and _hunt_kind == "" and site != null:
			var h: int = site._hole_for(Vector2(anchor.x, anchor.z))
			if h >= 0:
				var mp: Vector3 = site.seg_mid[h]
				var sn: Vector2 = site.seg_n[h]
				_hunt_mass_face = Vector3(mp.x, Terrain.height(mp.x, mp.z), mp.z)
				var bx := mp.x - sn.x * 220.0
				var bz := mp.z - sn.y * 220.0
				_hunt_mass = Vector3(bx, Terrain.height(bx, bz), bz)
				_hunt_mass_t = t + HUNT_MASS_S
				_hunt_kind = "mass"
				_hunt_c = {}
				_hunt_n += 1
		return
	_hunt_kind = String(best["kind"])
	_hunt_c = best.get("c", {})
	_hunt_fort = best.get("f", null)
	_hunt_bi = int(best.get("bi", -1))
	_hunt_n += 1
	if _hunt_kind == "laser":
		_hunt_left = int(_hunt_laser_group(_hunt_bi)[1])
		_hunt_kill_t = t
	if _hunt_kind in ["city", "wall"]:
		# (the side she's already on: no crossing its front to reach the other)
		_hunt_hp = float(Swarm.bhp(_hunt_c))
		_hunt_hp_t = t
		var yaw := float(Swarm.byaw(_hunt_c))
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		_hunt_side = 1.0 if (lead.pos - Swarm.bpos(_hunt_c)).dot(right) >= 0.0 else -1.0
	LogBatch.out("OTHERWING HUNT %.1f %s %s: %s %.0f m off (job %d; down so far: %d Destroyer-class, %d Laser-class)" % [m.mission_t, cs, hunt_mode, _hunt_kind, best_d, _hunt_n, hunt_kills, hunt_lasers])


## Returns true while the hunt flies the lead (the station's own tick is off).
func _hunt_tick(dt: float) -> bool:
	if hunt_mode == "":
		return false
	if String(s.beat.get("stage", "")) == "rtb":
		hunt_mode = ""
		_hunt_linger = 0.0
		_hunt_clear()
		_cull_g = ""
		return false
	if hunt_mode == "cull":
		return _cull_tick(dt)
	if _hunt_kind != "" and not _hunt_valid():
		_hunt_clear()
		_hunt_t = 0.0
		_hunt_linger = FLANK_LINGER if hunt_mode == "flank" else 0.0
		if _hunt_linger <= 0.0:
			_hunt_posts(false)
	_hunt_t -= dt
	if _hunt_t <= 0.0:
		_hunt_t = HUNT_EVERY
		_hunt_pick(hold_at if hold_at != Vector3.INF else (_station_point() if hunt_mode == "flank" else lead.pos))
	if _hunt_kind == "":
		if _hunt_linger <= 0.0:
			return false
		_hunt_linger -= dt
		if _hunt_linger <= 0.0:
			_hunt_posts(false)
		_nav.fly(lead.pos, 0.0, dt, false, 2.0, 0.6, 5.0, false, "dir", phase)
		return true
	_hunt_posts(true)
	if phase != hunt_mode:
		_set_phase(hunt_mode, "its own job: %s" % _hunt_kind)
	match _hunt_kind:
		"city", "wall":
			var at: Vector3 = Swarm.bpos(_hunt_c)
			var yaw := float(Swarm.byaw(_hunt_c))
			var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
			var right := Vector3(cos(yaw), 0.0, -sin(yaw))
			var post := at - fwd * FLANK_BACK + right * _hunt_side * FLANK_SIDE
			post = FortClass.safe_spot(Vector3(post.x, Terrain.height(post.x, post.z), post.z), Wingman.FORT_PAD + 20.0)
			var d := _flat(post, lead.pos)
			_nav.fly(post, 35.0 if d < 500.0 else 120.0, dt, d >= 500.0, 2.0, 0.6, 5.0, false, "dir", phase)
			_hunt_wing(at, _hunt_c)
		"mass":
			var d := _flat(_hunt_mass, lead.pos)
			_nav.fly(FortClass.safe_spot(_hunt_mass, Wingman.FORT_PAD + 20.0), 35.0 if d < 500.0 else 120.0, dt, d >= 500.0, 2.0, 0.6, 5.0, false, "dir", phase)
			_hunt_wing(_hunt_mass_face, {})
		"fort":
			var fp: Vector3 = _hunt_fort.pos
			var post := FortClass.safe_spot(Vector3(fp.x, Terrain.height(fp.x, fp.z), fp.z), Wingman.FORT_PAD + 60.0)
			var d := _flat(post, lead.pos)
			_nav.fly(post, 35.0 if d < 500.0 else 120.0, dt, d >= 500.0, 2.0, 0.6, 5.0, false, "dir", phase)
			_hunt_wing(fp, {})
		"laser":
			var g := _hunt_laser_group(_hunt_bi)
			var hp: Vector3 = g[0]
			var away := Vector3(lead.pos.x - hp.x, 0.0, lead.pos.z - hp.z)
			away = away.normalized() if away.length() > 1.0 else Vector3(0, 0, 1)
			_go_at_group(hp, int(g[1]) <= 6, {}, _flat(hp, lead.pos), away, dt)
			for w in pilots:
				if w is Wingman:
					w.focus_c = {}
					w.focus_blob = _hunt_bi
			if int(g[1]) < _hunt_left:
				hunt_lasers += _hunt_left - int(g[1])
				_hunt_left = int(g[1])
				_hunt_kill_t = t
			elif t - _hunt_kill_t > HUNT_LASER_S:
				_hunt_skip[_hunt_bi] = t + HUNT_LASER_OFF
				LogBatch.out("OTHERWING HUNT %.1f %s: off the Laser-class group %d, no kill in %.0f s (%d down so far)" % [m.mission_t, cs, _hunt_bi, HUNT_LASER_S, hunt_lasers])
				_hunt_clear()
				_hunt_t = 0.0
	return true


## THE CULL (CULLING OPERATION v2, story "ow_mode": "cull"; the Developer 2026-11-22: "maybe there are other TSF's as part of the
## mission in the far background, you could go help them, maybe some are injured and need a rescue"; docs/missions/culling_op_v2.md):
## SHIDEN hunts its own herds across the basin, one at a time. SortieHunt's groups (found or not: it has its own recon picture), the
## nearest to it of those CULL_SPLIT_R or more off TAKA's lead and not the herd TAKA's fighting; never THE WALL or a herd with Laser-class in it
## (TAKA's jobs: outmatched by design, it helps, it doesn't win the sortie). It grinds it (THE GRIND's post, its machines on it)
## till the hunt calls it culled, then the next. Two of it down while it's on one: cull_trouble() names that herd, and SortieHunt's
## lead takes it first (THE DISTRESS CALL). Nothing to take: its station off TAKA's lead.
const CULL_SPLIT_R := 2500.0
const CULL_PICK_R := 9000.0
const CULL_POST := 320.0
var _cull_g := ""  # the hunt group it's on ("" none)
var _cull_t := 0.0
var cull_herds := 0  # herds culled while it was on them


## The herd SHIDEN's in trouble on ("" none): two of its four down while it's on one.
func cull_trouble() -> String:
	if hunt_mode != "cull" or _cull_g == "" or alive_n() == 0:
		return ""
	return _cull_g if alive_n() <= N - 2 else ""


func _cull_tick(dt: float) -> bool:
	var h: SortieHunt = ss.hunt
	if h == null:
		return false
	var gi := -1
	if _cull_g != "":
		for i in h.groups.size():
			if String(h.groups[i]["name"]) == _cull_g:
				gi = i
				break
		if gi < 0 or bool(h.groups[gi]["dead"]):
			cull_herds += 1
			LogBatch.out("OTHERWING CULL %.1f %s: %s culled (%d so far), %d of 4 up" % [m.mission_t, cs, _cull_g, cull_herds, alive_n()])
			_cull_g = ""
			gi = -1
			_cull_t = 4.0  # (a breath before the next one)
			_hunt_posts(false)
			for w in pilots:
				if w is Wingman:
					w.face_at = Vector3.INF
					w.doctrine = ""
	_cull_t -= dt
	if _cull_g == "" and _cull_t <= 0.0:
		_cull_t = 3.0
		var bd := CULL_PICK_R
		for i in h.groups.size():
			var g: Dictionary = h.groups[i]
			if bool(g["dead"]) or String(g["state"]) == "dormant" or bool(g.get("wall", false)) or String(g.get("kind", "")) != "main" \
					or String(g.get("arch", "")) in ["", "laser_herd"] or bool(g.get("lasers", false)) or i == h._fight_gi or bool(g.get("flee", false)):
				continue
			if _flat(g["pos"], s.lead.pos) < CULL_SPLIT_R:
				continue
			var d := _flat(g["pos"], lead.pos)
			if d < bd:
				bd = d
				gi = i
		if gi >= 0:
			_cull_g = String(h.groups[gi]["name"])
			LogBatch.out("OTHERWING CULL %.1f %s takes %s (%s, %d BETA) %.1f km off, %.1f km from TAKA's lead" % [m.mission_t, cs, _cull_g, String(h.groups[gi]["label"]),
				int(h.groups[gi]["alive"]), bd / 1000.0, _flat(h.groups[gi]["pos"], s.lead.pos) / 1000.0])
	if gi < 0:
		return false
	var hp: Vector3 = h.groups[gi]["pos"]
	_hunt_posts(true)
	if phase != "cull":
		_set_phase("cull", "its own herd: %s" % String(h.groups[gi]["label"]))
	var away := Vector3(lead.pos.x - hp.x, 0.0, lead.pos.z - hp.z)
	away = away.normalized() if away.length() > 1.0 else Vector3(0, 0, 1)
	_go_at_group(hp, false, {"post": CULL_POST}, _flat(hp, lead.pos), away, dt)
	return true


func _hunt_wing(at: Vector3, c: Dictionary) -> void:
	for w in pilots:
		if w is Wingman and w.alive:
			w.face_at = at
			w.doctrine = KillDoctrine.GRIND
			w.focus_c = c


## The station off the flight's lead, along the world's x (the wall), on the side nearer "toward".
func _station_point() -> Vector3:
	var L = s.lead
	var st: Array = cfg.get("formation", {}).get("station", [0.0, 0.0, 240.0])
	var to: Vector3 = L.pos + Vector3(float(st[0]), 0.0, float(st[2]))
	var tw = cfg.get("formation", {}).get("toward", null)
	if tw is Array:
		var alt: Vector3 = L.pos + Vector3(-float(st[0]), 0.0, float(st[2]))
		var tv := Vector2(float(tw[0]), float(tw[1]))
		if Vector2(alt.x, alt.z).distance_to(tv) < Vector2(to.x, to.z).distance_to(tv):
			to = alt
	return to


func _formation_tick(dt: float) -> void:
	if phase == "park":
		_park_tick()
		return
	if alive_n() == 0:
		_set_phase("lost", "everyone's down")
		return
	_herd_t -= dt
	if _herd_t <= 0.0:
		_herd_t = 0.25
		_look_herds()  # (its kills, its "group down!" to the flight: THE SPLIT)
	if rally_at != Vector3.INF:
		# (its supply salvo: the lead held on where it was called, out of the split and the hunt, while its pilots stand the
		# perimeter round the canisters and take their turns at them: Resupply's rally)
		var rt := FortClass.safe_spot(Vector3(rally_at.x, Terrain.height(rally_at.x, rally_at.z), rally_at.z), Wingman.FORT_PAD + 20.0)
		var rg := Vector2(rt.x - lead.pos.x, rt.z - lead.pos.z).length()
		_nav.fly(rt, clampf(rg / STATION_K, 0.0, STATION_V), dt, rg > 900.0, 2.0, 0.6, 5.0, rg < 30.0, "dir_noe", phase)
		return
	if _split_tick(dt):
		return
	if _hunt_tick(dt):
		return
	if _wave_tick(dt):
		return
	if phase != "escort":
		_set_phase("escort", "on its station off the flight's lead")
	var L = s.lead
	var kill := s.kd.active()
	var st: Array = cfg.get("formation", {}).get("station_kill" if kill else "station", [0.0, 0.0, 240.0])
	var to: Vector3 = L.pos + Basis(Vector3.UP, L.yaw) * Vector3(float(st[0]), 0.0, float(st[2]))
	var tw = cfg.get("formation", {}).get("toward", null)
	if hold_at != Vector3.INF:
		# (the story's "ow_hold": a place of its own to hold, not the station off the lead: THE SEAWALL's SHIDEN keeps the
		# wall while TAKA's off at the lift pad rearming)
		to = FortClass.safe_spot(Vector3(hold_at.x, Terrain.height(hold_at.x, hold_at.z), hold_at.z), Wingman.FORT_PAD + 20.0)
		var hg := Vector2(to.x - lead.pos.x, to.z - lead.pos.z).length()
		_nav.fly(to, clampf(hg / STATION_K, 0.0, STATION_V), dt, hg > 900.0, 2.0, 0.6, 5.0, hg < 30.0, "dir_noe", phase)
		return
	if hunt_mode != "":
		to = _station_point()  # (along the wall: not swung round by the lead's yaw)
	elif tw is Array:
		# (THE SEAWALL's SHIDEN, holding its own stretch of the wall: the station's side is whichever of the two lies nearer
		# "toward" (the wall's middle), so it never holds out past the wall's end)
		var alt: Vector3 = L.pos + Basis(Vector3.UP, L.yaw) * Vector3(-float(st[0]), 0.0, float(st[2]))
		var tv := Vector2(float(tw[0]), float(tw[1]))
		# (the side held till the other is TW_SIDE_GAP m nearer: flying straight at "toward" the two sides are about as near,
		# and it flipped from one to the other 2.8 km apart, tick by tick: stalled, then off the wrong way; the Developer
		# 2026-12-09 #1, "where is shiden going???")
		var d_r := Vector2(to.x, to.z).distance_to(tv)
		var d_l := Vector2(alt.x, alt.z).distance_to(tv)
		if _tw_side == 0:
			_tw_side = -1 if d_l < d_r else 1
		elif _tw_side == 1 and d_l < d_r - TW_SIDE_GAP:
			_tw_side = -1
		elif _tw_side == -1 and d_r < d_l - TW_SIDE_GAP:
			_tw_side = 1
		if _tw_side == -1:
			to = alt
	var q := fly_station(L, lead, _nav, to, dt, phase)
	_st_max = maxf(_st_max, q.x)
	_st_log -= dt
	if _st_log <= 0.0:
		_st_log = 5.0
		LogBatch.out("OTHERWING STATION %.1f %s %s: %.0f m off its station (the most in 5 s %.0f m), lead %.0f m/s, ours %.0f m/s" % [m.mission_t, cs,
			"kill" if kill else "flight", q.x, _st_max, q.y, Vector2(lead.vel.x, lead.vel.z).length()])
		_st_max = 0.0


## A flight's lead `own` flown (by its `nav`) to keep the station `to` off the lead L, at her pace and the gap's: the other flight's
## (_formation_tick) and THE ORBITAL DIVERS'. Returns (the gap m, her speed m/s).
static func fly_station(L, own, nav: FlightNav, to: Vector3, dt: float, tag: String) -> Vector2:
	to.y = Terrain.height(to.x, to.z)
	# (an awake Fort-class's stinger reaching the station: off it, out of its reach or round out of its front arc,
	# BEACHHEAD 2026-11-04: all four held it beside one at 0 m/s and were run through one by one; Wingman._fort_think
	# takes each pilot off a slot that's still in it)
	to = FortClass.safe_spot(to, Wingman.FORT_PAD + 20.0)
	var lv := Vector2(L.vel.x, L.vel.z).length()
	var gap := Vector2(to.x - own.pos.x, to.z - own.pos.z).length()
	var v := clampf(lv + gap / STATION_K, lv, STATION_V)
	var agl: float = maxf(float(L.agl), 2.0)
	var kk := 0.6 if not L.noe else 1.5
	# (the station moves at the lead's pace: aim lv / kk ahead of it along her way, or FlightNav.fly's ease-in by
	# distance holds the station ~lv / kk m behind for good: 100 m at 145 m/s)
	var aim := to + Vector3(L.vel.x, 0.0, L.vel.z) / kk
	nav.fly(aim, v, dt, bool(L.noe), agl, kk, 5.0, lv < 3.0 and gap < 30.0, "dir_noe", tag)
	return Vector2(gap, lv)


var _st_log := 0.0
var _tw_side := 0  # the station's side with a "toward" (1 its own, -1 mirrored; 0 not picked yet)
const TW_SIDE_GAP := 400.0
var _st_max := 0.0
var hold_at := Vector3.INF  # (the story's "ow_hold": its own place to hold; INF its station off the flight's lead)
var rally_at := Vector3.INF  # (its own supply salvo called: the lead held on it while the flight rearms round it, Resupply._rally_start)


var _skip_checked := false
var _out: Array = []  # the start's way out (the compile's "out": rtb.<start>.out), flown before its crossing
var _out_i := 0


## The story started past its START (--beat=<id>, a DEBUG SCENES midpoint): the other flight is where it
## would be by then (at its crossing, up its route, or at the end of it), in the air; past the KILL stage
## it has already gone home.
func _skip_ahead() -> void:
	var st := taka_stage()
	if _formation_on and not (st in ["start", ""]):
		# (IN FORMATION: already on its station off the flight's lead, in the air)
		var L = s.lead
		var b0 := Basis(Vector3.UP, L.yaw)
		var stv: Array = cfg.get("formation", {}).get("station", [0.0, 0.0, 240.0])
		lead.pos = L.pos + b0 * Vector3(float(stv[0]), 0.0, float(stv[2]))
		lead.pos.y = Terrain.height(lead.pos.x, lead.pos.z) + maxf(float(L.agl), 2.0)
		lead.yaw = L.yaw
		lead.noe = bool(L.noe)
		for i in pilots.size():
			var w = pilots[i]
			if w is Wingman:
				w.story_park = false
				w.pos = lead.pos + b0 * _off("slots", i)
				w.pos.y = Terrain.height(w.pos.x, w.pos.z) + maxf(float(L.agl), 2.0)
				w.position = w.pos
				w.yaw = lead.yaw
				w.vel = Vector3.ZERO
				w.reset_physics_interpolation()
		_set_phase("escort", "the story started at %s: on its station already" % s.beat.get("id", "?"))
		return
	if st in ["start", ""] or path.size() < 3:
		return
	if st in ["exit", "extra", "rtb"]:
		outcome = "withdrawn"
		_retire()
		return
	_out_i = _out.size()
	var at: Vector3 = path[0]
	var p := "transit"
	path_i = 1
	if st == "push":
		at = path[2]
		p = "push"
		path_i = 3
	elif st != "front":
		at = path[path.size() - 1]
		p = "find"
		path_i = path.size()
	lead.pos = at + Vector3(0, float(cfg.get("agl", 28.0)), 0)
	lead.noe = true
	_nav.alt = float(cfg.get("agl", 28.0))
	var nxt: Vector3 = path[mini(path_i, path.size() - 1)]
	var dv := Vector3(nxt.x - at.x, 0, nxt.z - at.z)
	lead.yaw = atan2(-dv.x, -dv.z) if dv.length() > 1.0 else lead.yaw
	var b := Basis(Vector3.UP, lead.yaw)
	for i in pilots.size():
		var w = pilots[i]
		if w is Wingman:
			w.story_park = false
			w.pos = at + b * _off("slots", i)
			w.pos.y = Terrain.height(w.pos.x, w.pos.z) + float(cfg.get("agl", 28.0))
			w.position = w.pos
			w.yaw = lead.yaw
			w.vel = Vector3.ZERO
			w.reset_physics_interpolation()
	_set_phase(p, "the story started at %s: the flight's up its route already" % s.beat.get("id", "?"))


func _set_phase(p: String, why := "") -> void:
	if p == phase:
		return
	if _log:
		LogBatch.out("OTHERWING %.1f %s: %s -> %s%s (alive %d, lead at (%.0f, %.0f))" % [m.mission_t, cs, phase, p, (": " + why) if why != "" else "", alive_n(), lead.pos.x, lead.pos.z])
	phase = p
	phase_t = 0.0


func alive_n() -> int:
	var n := 0
	for w in pilots:
		if is_instance_valid(w) and w.alive:
			n += 1
	return n


## The flight's lowest living slot index (its acting lead's voice), -1 none.
func _voice_lead() -> int:
	for i in pilots.size():
		var w = pilots[i]
		if w.alive and w.phase == "mech":
			return i
	return -1


## The slot leading the player's flight now (StorySortie.sl: 01, or the acting lead with 01 down), -1 none left.
func _taka_lead() -> int:
	if s.ss != null:
		return int(s.ss.sl()[0])
	var best := -1
	if Game.player != null and Game.player.alive:
		best = int(Game.player.slot)
	for w in Game.wing:
		if w.alive and w.phase == "mech" and not OtherWing.owns(int(w.slot)) and (best < 0 or int(w.slot) < best):
			best = int(w.slot)
	return best


func taka_stage() -> String:
	return String(s.beat.get("stage", ""))


## Move the lead toward `to` at `speed` (NOE at its height, or on the legs): FlightNav.fly (the herd guard, the
## banked turn, the climb). stop: `to` is a post it waits at (a herd on it: it waits at the standoff instead),
## not a point it flies through or fights at.
func _fly(to: Vector3, speed: float, dt: float, noe := true, stop := false) -> float:
	return _nav.fly(to, speed, dt, noe, float(cfg.get("agl", 28.0)), 0.6 if not noe else 1.5, 5.0, stop, "dir_noe", phase)


func _park_tick() -> void:
	if _formation_on and _go_at >= 0.0 and t >= _go_at:
		for w in pilots:
			if w is Wingman:
				w.story_park = false
		lead.pos.y = Terrain.height(lead.pos.x, lead.pos.z) + 2.0
		_nav.alt = 2.0
		_set_phase("escort", "launched with the flight")
		return
	if _go_at < 0.0:
		var moving: bool = Vector2(s.lead.vel.x, s.lead.vel.z).length() > 15.0 or not (taka_stage() in ["start", ""])
		if moving:
			_go_at = t + float(cfg.get("launch_after", 6.0))
		return
	if t < _go_at:
		return
	for w in pilots:
		if w is Wingman:
			w.story_park = false
	lead.pos.y = Terrain.height(lead.pos.x, lead.pos.z) + 2.0
	_nav.alt = 2.0
	path_i = 0
	_set_phase("transit", "launched")


## THE SEAWALL's box hangar (SeawallHangar._release): its four shot out of the mouth by the catapults. The point they form on
## goes out with them at their speed, and it's flying: on its station, or holding where the story put it ("ow_hold").
func cat_out(at: Vector3, v: Vector3, yaw: float) -> void:
	lead.pos = Vector3(at.x, Terrain.surface(at.x, at.z) + 2.0, at.z)
	lead.vel = v
	lead.yaw = yaw
	lead.noe = true
	_nav.alt = 2.0
	_go_at = t
	for w in pilots:
		if w is Wingman:
			w.story_park = false
	_set_phase("escort" if _formation_on else "transit", "shot out of the hangar's mouth")


func _route_tick(dt: float) -> void:
	if path_i >= path.size():
		_set_phase("find", "end of its route")
		return
	var to: Vector3 = path[path_i]
	var sp := float(cfg.get("speed", {}).get("push" if phase == "push" else "transit", 140.0))
	if _covering(dt):
		return
	# The route from here (the start's own way out first, as the player's flight flies it: off Hill 512's ridge, not
	# over it; then its push route), flown as ONE curvature-limited route (FlightNav.fly_route: the same route
	# system as the player's flight; a turn point beside or behind it passed, never turned back to)
	var pts: Array = []
	var n_out := 0
	if phase == "transit" and _out_i < _out.size():
		pts.append_array(_out.slice(_out_i))
		n_out = pts.size()
	pts.append_array(path.slice(path_i))
	var passed := _nav.fly_route(pts, sp, dt, float(cfg.get("agl", 28.0)), phase)
	for k in passed:
		if n_out > 0:
			_out_i += 1
			n_out -= 1
			continue
		to = path[mini(path_i, path.size() - 1)]
		path_i += 1
		if path_i == 2:
			_set_phase("push", "across the line at (%.0f, %.0f)" % [to.x, to.z])
			if not _across_said:
				_across_said = true
				_cp("st_ow_cp_across_%s" % cs.to_lower(), false, true)
	if phase == "push" and not _contact_said and _near_n >= 4:
		_contact_said = true
		var i := _speaker_near()
		if i >= 0:
			_pilot_say(i, "contact", "", false, true)
		_later(4.0, func(): _cp("st_ow_cp_contact_%s" % cs.to_lower(), false, true))
		if _log:
			LogBatch.out("OTHERWING %.1f %s in contact on its route (%d BETA within %.0f m)" % [m.mission_t, cs, _near_n, float(cfg.get("stall", {}).get("r", 380.0))])


## A mate down, pinned or swamped near the lead: it halts over them, on the legs, fighting (up to cover.max s).
## True while it covers.
func _covering(dt: float) -> bool:
	var cc: Dictionary = cfg.get("cover", {})
	var who := -1
	for i in pilots.size():
		var w = pilots[i]
		if not (w is Wingman) or not w.alive or w.phase != "mech":
			continue
		if (w.downed or w.pinned or int(w.latched) >= int(cc.get("latched", 2))) and _flat(w.pos, lead.pos) < float(cc.get("r", 600.0)):
			who = i
			break
	if who < 0 or _cover_t >= float(cc.get("max", 40.0)):
		if who < 0 and _cover_t > 0.0:
			_cover_t = maxf(_cover_t - dt * 0.5, 0.0)  # (the clock bleeds back off once they're clear)
		if who >= 0 and _cover_who == who and _cover_t >= float(cc.get("max", 40.0)) and _log and fmod(phase_t, 10.0) < dt:
			LogBatch.out("OTHERWING %.1f %s leaves %s-%d: can't stay any longer" % [m.mission_t, cs, cs, who + 1])
		_cover_who = -1 if who < 0 else _cover_who
		return false
	if _cover_who != who:
		_cover_who = who
		if _log:
			LogBatch.out("OTHERWING %.1f %s covers %s-%d (%s)" % [m.mission_t, cs, cs, who + 1, "down" if pilots[who].downed else ("pinned" if pilots[who].pinned else "swamped")])
	_cover_t += dt
	_pinned_t += dt
	var at: Vector3 = pilots[who].pos
	if _nav.hot:
		# (BETA in reach: it doesn't set down in the herd round them (the Developer 2026-10-25 #10: SHIDEN covered a
		# swamped mate on the legs at 30 m/s and lost three of four): it circles over them at NOE at speed, guns on them)
		_fly(at, float(cfg.get("speed", {}).get("approach", 110.0)), dt, true)
	else:
		_fly(at, 30.0, dt, false)
	return true


func _find_tick(dt: float) -> void:
	if _known():
		_set_phase("approach", "found by %s" % ("it" if found else "the player's flight / the fix"))
		return
	if _covering(dt):
		return
	var sl: Array = cfg.get("search", [])
	if _search_i < sl.size():
		var to := s.pt(sl[_search_i])
		if _fly(to, float(cfg.get("speed", {}).get("search", 60.0)), dt) < 200.0 or _nav.passed:
			_search_i += 1
	else:
		_fly(lead.pos, 0.0, dt, true, true)


## Does it know where they are? An exact fix; the player's flight has them (past its FIND, or the late fix
## is in); or it found them.
func _known() -> bool:
	if found or String(cfg.get("fix", "exact")) == "exact":
		return true
	var st := taka_stage()
	if st in ["arty", "kill", "exit", "extra", "rtb"]:
		return true
	var bid := String(s.beat.get("id", ""))
	return bid.ends_with("_found") or bid == "find_late_fix"


func _approach_tick(dt: float) -> void:
	if _herds.is_empty():
		return
	if _share.is_empty():
		_pick_share()
	var tg := _next_target()
	if tg < 0:
		_set_phase("screen", "nothing of its own left to hunt")
		return
	_target = tg
	var hp: Vector3 = _herds[tg][0]
	var away := Vector3(lead.pos.x - hp.x, 0, lead.pos.z - hp.z)
	if away.length() < 1.0:
		away = Vector3(0, 0, 1)
	var hold := _must_hold()
	var hr := float(cfg.get("hold", {}).get("r", 1500.0))
	var ring := float(cfg.get("ring", {}).get("standoff", 340.0))
	if hold:
		if phase != "hold" and away.length() < hr + 200.0:
			_set_phase("hold", "short of the wave for the guns / the player's flight")
		_hold_t += dt
		_fly(hp + away.normalized() * hr, float(cfg.get("speed", {}).get("approach", 110.0)), dt, true, true)  # (a wait short of the wave: a post)
		return
	if phase == "hold" or away.length() < ring + 400.0:
		# The lead's go ("They're recharging! NOW! Go, go, go!" or the like): they go in once it's said.
		var i := _voice_lead()
		var ln := 0.0
		if i >= 0:
			# (the Developer's LASERJAGD notes 2026-10-21 #4 / 2026-10-22, "recharging bark out of sync": its hold ends on
			# a clock or the player's kill stage, so "They're recharging!" only when its herd's Laser-class are; else
			# the plain go, "engage")
			ln = _pilot_say(i, "sl_gonow" if _target_recharging() else "engage", "", true)
		_stand = ring
		_set_phase("go", "on herd %d" % _target)
		_later(ln + 0.9, func():
			if phase == "go":
				_set_phase("attack", "the order's out"))
		return
	_fly(hp + away.normalized() * ring, float(cfg.get("speed", {}).get("approach", 110.0)), dt)


## With guns in the roll it waits short of the wave for the fire mission (and its splash), or for the
## player's flight to go in; never longer than hold.max.
func _must_hold() -> bool:
	var hc: Dictionary = cfg.get("hold", {})
	if _hold_t >= float(hc.get("max", 100.0)):
		return false
	if taka_stage() in ["kill", "exit", "extra", "rtb"]:
		return false
	if not bool(cfg.get("guns", false)):
		return _last_group_rule()
	if ss._fire_called:
		if _fire_t0 < 0.0:
			_fire_t0 = t
		return t - _fire_t0 < float(hc.get("fire_after", 20.0))
	return true


var _fire_t0 := -1.0


## The last living group is the player's flight's to take (its hunt's own end): it never goes for it
## before the player's flight is in the KILL stage.
func _last_group_rule() -> bool:
	return _herds.size() <= 1 and not (taka_stage() in ["kill", "exit", "extra", "rtb"])


func _pick_share() -> void:
	var n := _herds.size()
	var k := maxi(1, n / 2)
	var endp: Vector3 = path[path.size() - 1] if not path.is_empty() else lead.pos
	var hs: Array = _herds.keys()
	hs.sort_custom(func(a, b): return _flat(_herds[a][0], endp) < _flat(_herds[b][0], endp))
	_share = hs.slice(0, mini(k, hs.size()))
	if _log:
		LogBatch.out("OTHERWING %.1f %s takes herd%s %s of %d (nearest its route); the rest are the player's flight's" % [m.mission_t, cs, "s" if _share.size() > 1 else "", str(_share), n])


## The herd to hunt now: its own share's nearest still alive; done with those, the nearest of the rest
## once the player's flight is in the kill (helping), else none. Never the last group before then.
func _next_target() -> int:
	var best := -1
	var bd := INF
	for b in _share:
		if _herds.has(b) and _flat(_herds[b][0], lead.pos) < bd:
			bd = _flat(_herds[b][0], lead.pos)
			best = b
	if best < 0 and taka_stage() == "kill" and alive_n() >= 2:
		for b in _herds:
			if _flat(_herds[b][0], lead.pos) < bd:
				bd = _flat(_herds[b][0], lead.pos)
				best = b
	if best >= 0 and _last_group_rule():
		return -1
	return best


func _attack_tick(dt: float) -> void:
	if not _herds.has(_target):
		var nt := _next_target()
		if nt < 0:
			_set_phase("screen", "its groups are down")
			return
		_target = nt
		_stand = float(cfg.get("ring", {}).get("standoff", 340.0))
		if _log:
			LogBatch.out("OTHERWING %.1f %s on to herd %d" % [m.mission_t, cs, _target])
	if _last_group_rule():
		_set_phase("screen", "the last group is the player's flight's")
		return
	var rc: Dictionary = cfg.get("ring", {})
	if t - _kill_t > float(rc.get("after", 12.0)):
		_stand = maxf(_stand - float(rc.get("press", 6.0)) * dt, float(rc.get("min", 120.0)))
	var hp: Vector3 = _herds[_target][0]
	var away := Vector3(lead.pos.x - hp.x, 0, lead.pos.z - hp.z)
	if away.length() < 1.0:
		away = Vector3(0, 0, 1)
	var to := hp + away.normalized() * _stand
	var noe := away.length() > float(rc.get("noe_r", 750.0))
	_fly(to, float(cfg.get("speed", {}).get("ring", 32.0)) if not noe else float(cfg.get("speed", {}).get("approach", 110.0)), dt, noe)


## Its share done (or the rest is the player's flight's): it stands off the wave on its side, guns up,
## until the exit (or the player's flight goes in and there's still a group to help with).
func _screen_tick(dt: float) -> void:
	var nt := _next_target()
	if nt >= 0:
		_target = nt
		_stand = float(cfg.get("ring", {}).get("standoff", 340.0))
		_set_phase("attack", "helping on herd %d" % nt)
		return
	if _herds.is_empty():
		_fly(lead.pos, 0.0, dt, false, true)
		return
	var best := Vector3.ZERO
	var bd := INF
	for b in _herds:
		if _flat(_herds[b][0], lead.pos) < bd:
			bd = _flat(_herds[b][0], lead.pos)
			best = _herds[b][0]
	var away := Vector3(lead.pos.x - best.x, 0, lead.pos.z - best.z)
	if away.length() < 1.0:
		away = Vector3(0, 0, 1)
	_fly(best + away.normalized() * 1200.0, 60.0, dt, true, true)


var _wd_path: Array = []


func _withdraw_tick(dt: float) -> void:
	if _wd_path.is_empty():
		# The way back: its route reversed from the nearest point of it, over the line, then home.
		var ni := 0
		var bd := INF
		for i in path.size():
			if _flat(path[i], lead.pos) < bd:
				bd = _flat(path[i], lead.pos)
				ni = i
		for i in range(ni, -1, -1):
			_wd_path.append(path[i])
		for i in range(_out.size() - 1, -1, -1):
			_wd_path.append(_out[i])  # (the start's way home, as it came out)
		_wd_path.append(_v3(_home_xz()))
	if _covering(dt):
		return
	var to: Vector3 = _wd_path[0]
	if _wd_path.size() == 1 and _flat(to, lead.pos) < 220.0:
		# Home: down on its legs beside it, then each machine parks, engines idle (nothing left to simulate).
		_fly(to, 20.0, dt, false)
		for w in pilots:
			if w is Wingman and w.alive and w.phase == "mech" and not w.story_park and not w.downed and w.agl < 1.5 \
					and Vector2(w.vel.x, w.vel.z).length() < 6.0 and _flat(w.pos, lead.pos) < 260.0:
				w.story_park = true
				if _log:
					LogBatch.out("OTHERWING %.1f %s home: parked" % [m.mission_t, w.label])
	else:
		var passed := _nav.fly_route(_wd_path, float(cfg.get("speed", {}).get("withdraw", 140.0)), dt, float(cfg.get("agl", 28.0)), phase)
		for k in passed:
			if _wd_path.size() > 1:
				_wd_path.pop_front()
	# Back over the line, far from every human: out of the world.
	var rt: Dictionary = cfg.get("retire", {})
	if path.size() >= 2 and _behind_line() > float(rt.get("back", 1500.0)) and _human_dist() > float(rt.get("far", 2500.0)):
		_retire()


var _home := Vector3.ZERO


func _home_xz() -> Array:
	return [_home.x, _home.z]


## How far the lead is behind its crossing of the line, on our side (m; negative: still out there).
func _behind_line() -> float:
	var cross: Vector3 = path[1]
	var back: Vector3 = path[0]
	var dir := Vector3(back.x - cross.x, 0, back.z - cross.z).normalized()
	return Vector3(lead.pos.x - cross.x, 0, lead.pos.z - cross.z).dot(dir)


func _human_dist() -> float:
	var d := INF
	if s.p.alive:
		d = _flat(s.p.pos, lead.pos)
	for k in m.remotes:
		var r = m.remotes[k]
		if is_instance_valid(r) and Net.is_human(int(k)) and r.alive:
			d = minf(d, _flat(r.pos, lead.pos))
	return d


## Out of the world: not drawn, not simulated, off the wing (its fate is on the record: the log).
func _retire() -> void:
	if retired:
		return
	retired = true
	if outcome == "":
		outcome = "withdrawn"
	for w in pilots:
		_hide(w)
	if Net.online():
		Net.send_sortie_ev("ow", {"k": "retire"})
	if alive_n() > 0:
		_cp("st_ow_cp_out_%s" % cs.to_lower(), false, true)
	if _log:
		LogBatch.out("OTHERWING %.1f %s retired: back across the line (%s), %d of %d home, %d group%s, %d Laser-class" % [m.mission_t, cs, outcome, alive_n(), N,
			groups_killed, "" if groups_killed == 1 else "s", lasers_killed])
	_summary()


func _hide(w) -> void:
	if not is_instance_valid(w):
		return
	w.visible = false
	w.process_mode = Node.PROCESS_MODE_DISABLED
	Game.wing.erase(w)


var _summary_done := false


func _summary() -> void:
	_summary_done = true
	var dead := []
	for i in pilots.size():
		if is_instance_valid(pilots[i]) and not pilots[i].alive:
			dead.append("%s-%d %s (%s)" % [cs, i + 1, members[i]["callsign"], pilots[i].cause])
	LogBatch.out("OTHERWING SUMMARY %s FLIGHT: %s; %d of %d alive; groups %d, Laser-class %d; lost: %s" % [cs, outcome if outcome != "" else phase, alive_n(), N, groups_killed, lasers_killed,
		", ".join(dead) if not dead.is_empty() else "none"])


# --- the rules every phase answers to ---

func _rules() -> void:
	if phase in ["park", "withdraw", "withdraw_order", "lost"]:
		return
	var st := taka_stage()
	if ss.hunt_done or ss.aborted or st in ["exit", "extra", "rtb"]:
		_withdraw("exit", "the hunt's over" if ss.hunt_done else "the player's flight is withdrawing")
		return
	var sc: Dictionary = cfg.get("stall", {})
	if phase in ["push", "find", "approach", "attack"] and _near_n >= int(sc.get("n", 14)) and lead.vel.length() < 25.0:
		_pinned_t += get_physics_process_delta_time()
	if _pinned_t > float(sc.get("max", 150.0)):
		_withdraw("stalled", "pinned %.0f s" % _pinned_t)
		return
	if lost >= int(cfg.get("broken", 2)) and alive_n() > 0:
		_withdraw("broken", "%d lost" % lost)
		return
	var lo := 100.0
	var am := 0.0
	var n := 0
	for w in pilots:
		if w is Wingman and w.alive and w.phase == "mech":
			lo = minf(lo, w.propellant)
			am += w.ammo_frac()
			n += 1
	if n > 0 and (lo < float(cfg.get("bingo", 18.0)) or am / n < float(cfg.get("dry", 0.12))):
		_withdraw("bingo" if lo < float(cfg.get("bingo", 18.0)) else "dry", "tank %.0f%%, rounds %.0f%%" % [lo, am / n * 100.0])


func _withdraw(why: String, detail := "") -> void:
	if phase in ["withdraw", "withdraw_order", "lost"] or retired:
		return
	outcome = why if why != "exit" else "withdrawn"
	var i := _voice_lead()
	var ln := 0.0
	if i >= 0:
		var cat: String = {"bingo": "sl_bingo", "dry": "sl_winchester"}.get(why, "sl_recall")
		ln = _pilot_say(i, cat, "", true)
	match why:
		"stalled":
			_later(ln + 2.0, func(): _cp("st_ow_cp_pinned_%s" % cs.to_lower(), false))
		"broken":
			_later(ln + 2.0, func(): _cp("st_ow_cp_broken_%s" % cs.to_lower(), false))
	if _log:
		LogBatch.out("OTHERWING %.1f %s withdraws (%s%s): alive %d, groups %d" % [m.mission_t, cs, why, (", " + detail) if detail != "" else "", alive_n(), groups_killed])
	_wd_path.clear()
	# (the order said first, then they turn: AI reacts after the radio order)
	var was := phase
	_set_phase("withdraw", why)
	if ln > 0.0:
		phase = "withdraw_order"
		_later(ln + 0.8, func():
			if phase == "withdraw_order":
				phase = "withdraw"
				if _log:
					LogBatch.out("OTHERWING %.1f %s turns for home (was %s)" % [m.mission_t, cs, was]))


func _later(after: float, f: Callable) -> void:
	_pending.append([t + after, f])


# --- the Laser-class: its herds, its kills ---

func _look_herds() -> void:
	var hs := {}
	for c in m.swarm.lasers:
		var bi := int(Swarm.bblob(c))
		if int(m.swarm.blobs[bi].get("nest", -1)) != _gi:
			continue
		if Swarm.balive(c):
			var e: Array = hs.get(bi, [Vector3.ZERO, 0])
			e[0] = (e[0] as Vector3) + s._cpos(c)
			e[1] = int(e[1]) + 1
			hs[bi] = e
		elif not _dead_seen.has(int(c["id"])):
			_dead_seen[int(c["id"])] = true
			var by := int(c.get("by", 0))
			_last_by[bi] = by
			if owns(by):
				lasers_killed += 1
				_kill_t = t
				if _vlog:
					LogBatch.out("OTHERWING %.1f %s-%d killed a Laser-class (herd %d)" % [m.mission_t, cs, by - SLOT0 + 1, bi])
				if t - _kill_say_t > 20.0 and pilots[by - SLOT0].alive:
					_kill_say_t = t
					_pilot_say(by - SLOT0, "kill", "", false, true)
	for bi in hs:
		hs[bi][0] = (hs[bi][0] as Vector3) / float(hs[bi][1])
	# A herd gone since the last look: whose was the last of it?
	for bi in _herds:
		if not hs.has(bi):
			_group_down(int(bi), hs.size())
	_herds = hs
	# Found it first (the player's flight still searching)?
	if not found and phase in ["find", "push", "transit"] and not _known():
		for bi in hs:
			if _flat(hs[bi][0], lead.pos) < float(cfg.get("find_r", 1300.0)):
				_found_it()
				break


func _group_down(bi: int, left: int) -> void:
	var by := int(_last_by.get(bi, 0))
	if not owns(by):
		if _log:
			LogBatch.out("OTHERWING %.1f herd %d down (by slot %d: not ours), %d group%s left" % [m.mission_t, bi, by, left, "" if left == 1 else "s"])
		return
	groups_killed += 1
	if _log:
		LogBatch.out("OTHERWING %.1f %s: a Laser-class group down (herd %d, the last by %s-%d): %d group%s left" % [m.mission_t, cs, bi, cs, by - SLOT0 + 1, left, "" if left == 1 else "s"])
	if left <= 0:
		return  # (the last of them: the player's flight's own calls say it, the sky's open)
	var i := _voice_lead()
	if i < 0:
		return
	# "Taka-1, this is Shiden-1. Group down! Two left!": over the net to the player's lead (the SL's
	# count, from the other flight: StorySortie._kill_calls stays quiet for a group of ours).
	_pilot_say(i, "sl_lzg_%d" % mini(left, 3), "taka", true)


func _found_it() -> void:
	found = true
	if _log:
		LogBatch.out("OTHERWING %.1f %s found the Laser-class first (the player's flight in %s)" % [m.mission_t, cs, s.beat.get("id", "?")])
	var i := _voice_lead()
	var ln := 0.0
	if i >= 0:
		ln = _pilot_say(i, "in_sight", "", true)
	# The player's flight's "Got them!" would be a lie: their found beat goes on CP's word instead.
	_silence("st_sj_02_found")
	if Net.online():
		Net.send_sortie_ev("ow", {"k": "alias", "id": "st_sj_02_found"})
	_later(ln + 0.4, func(): _cp("st_ow_cp_found_%s" % cs.to_lower(), true))


# --- its waves and the wave's surge ---

func _waves_tick(dt: float) -> void:
	_wave_t -= dt
	if _wave_t > 0.0:
		return
	_wave_t = 1.0
	var wr := float(cfg.get("wake_r", 2300.0))
	for w in _waves:
		var gi := int(w["gi"])
		if gi < 0:
			continue
		if not bool(w["woken"]):
			if phase in ["transit", "push", "find", "approach", "hold", "attack"] and _flat(w["at"], lead.pos) < wr:
				w["woken"] = true
				m.swarm.wake_nest(gi)
				if _log:
					LogBatch.out("OTHERWING %.1f %s's wave %s wakes (%.0f m off)" % [m.mission_t, cs, w["group"], _flat(w["at"], lead.pos)])
			continue
		# Woken: it rolls on the flight (re-aimed as it moves), while the flight's anywhere near.
		for b in m.swarm.nest_blobs(gi):
			var bi: int = m.swarm.blobs.find(b)
			var near: bool = alive_n() > 0 and not retired and _flat(b["pos"], lead.pos) < 3000.0
			if near:
				s._advancing[bi] = [Vector3(lead.pos.x, 0, lead.pos.z), float(cfg.get("wave_speed", 16.0)) * m.swarm.speed_k, false, 0.0]
			elif s._advancing.has(bi) and not (s._advancing[bi] as Array)[2]:
				s._advancing.erase(bi)


## PERFORMANCE: kilometres from every human, nobody sees its fight up close: each machine steps every 2nd
## (LOD_MID m off the nearest human) or 3rd (LOD_FAR m) tick with that many ticks' time (Wingman.lod_every),
## and the BETA round it think at the swarm's further-off rates (Wingman.lod_k: Swarm._tlk). Near a human:
## every tick, as any wingman. --ow-lod-off: always every tick (the A/B).
const LOD_MID := 1200.0
const LOD_FAR := 2600.0
const LOD_NEAR := 600.0  # (perf 2026-11-08: past it every 2nd tick too, its lod_k unchanged; never in the zoom's view)
var _lod_t := 0.0
static var _lod_off := "--ow-lod-off" in OS.get_cmdline_user_args()


func _lod_tick(dt: float) -> void:
	_lod_t -= dt
	if _lod_t > 0.0:
		return
	_lod_t = 0.5
	var hum: Array = []
	if s.p.alive:
		hum.append(s.p.pos)
	for k in m.remotes:
		var r = m.remotes[k]
		if is_instance_valid(r) and Net.is_human(int(k)) and r.alive:
			hum.append(r.pos)
	for w in pilots:
		if not (w is Wingman):
			continue
		var d := INF
		for q in hum:
			d = minf(d, _flat(q, w.pos))
		var n := 1 if _lod_off or d < LOD_MID else (2 if d < LOD_FAR else 3)
		var kn := n
		if n == 1 and not _lod_off and d >= LOD_NEAR and not (Game.swarm != null and Game.swarm.in_zoom(w.pos)):
			n = 2
		if n != w.lod_every and _vlog:
			LogBatch.out("OTHERWING %.1f %s LOD: every %d tick%s (%.0f m from the nearest human)" % [m.mission_t, w.label, n, "" if n == 1 else "s", d])
		w.lod_ext = true  # (its LOD is this flight's: main.gd's _ai_lod leaves it be)
		w.lod_every = n
		w.lod_k = [1.0, 1.0, 1.5, 2.0][kn]  # (the BETA on it: every tick within 80-107 m still; the fight's outcome mustn't hang on the LOD)
	Wingman.lod_spread(pilots)


## A herd of the wave within surge.r of it (and the player's flight away: the march's own surge is theirs)
## surges at it, as the march's herds do at the player's flight (Story._march_tick: to surge.stop m short).
func _surge_tick(dt: float) -> void:
	_surge_t -= dt
	if _surge_t > 0.0:
		return
	_surge_t = 1.0
	if s._march.is_empty() or s.march_halt or ss.hunt_done or alive_n() == 0 or not (phase in ["find", "approach", "hold", "attack", "screen"]):
		return
	var sc: Dictionary = cfg.get("surge", {})
	var tr := float(s._march.get("surge_r", 1400.0))
	for b in m.swarm.nest_blobs(_gi):
		var bi: int = m.swarm.blobs.find(b)
		var st := String(s._march_state.get(bi, "march"))
		if st != "march":
			continue
		var bp: Vector3 = b["pos"]
		if _flat(bp, s.lead.pos) < tr or _flat(bp, s.p.pos) < tr:
			continue  # (the player's flight is near: the march surges on them)
		if _flat(bp, lead.pos) < float(sc.get("r", 1300.0)):
			var was: bool = s._advancing.has(bi)
			s._advancing[bi] = [Vector3(lead.pos.x, 0, lead.pos.z), float(sc.get("speed", 7.0)) * m.swarm.speed_k, false, float(sc.get("stop", 600.0))]
			if not was and _vlog:
				LogBatch.out("OTHERWING %.1f herd %d surges at %s" % [m.mission_t, bi, cs])


# --- losses ---

func _on_died(slot: int, why: String) -> void:
	var i := slot - SLOT0
	lost += 1
	if _log:
		LogBatch.out("OTHERWING %.1f %s-%d %s KIA: %s (phase %s, %d left)" % [m.mission_t, cs, i + 1, members[i]["callsign"], why, phase, alive_n()])
	if Net.online():
		Net.send_sortie_ev("ow", {"k": "died", "i": i, "why": why})
	if alive_n() == 0:
		_wiped()
		return
	# A mate screams their name (the first griefs only: the channel isn't theirs alone).
	if _griefs < int(cfg.get("radio", {}).get("grief_max", 2)) and t - _grief_t > 10.0:
		var best := -1
		var bd := INF
		for j in pilots.size():
			if pilots[j].alive and pilots[j].phase == "mech" and _flat(pilots[j].pos, pilots[i].pos) < bd:
				bd = _flat(pilots[j].pos, pilots[i].pos)
				best = j
		if best >= 0:
			_griefs += 1
			_grief_t = t
			_ev_t = t
			_say_after(1.6, func(): _pilot_say(best, "n_grief", "name:%d" % i, true))
	if _loss_calls < int(cfg.get("radio", {}).get("loss_calls", 1)):
		_loss_calls += 1
		_say_after(6.0, func():
			if not (outcome in ["broken", "stalled", "lost"]) and not retired:  # (else CP's broken / pinned / gone call says more)
				_cp("st_ow_cp_loss_%s" % cs.to_lower(), false, true))


## Everyone's gone: CP calls them into silence, then tells the player's flight.
func _wiped() -> void:
	outcome = "lost"
	var was := phase
	_set_phase("lost", "every machine lost")
	for w in _waves:
		for b in m.swarm.nest_blobs(int(w["gi"])):
			s._advancing.erase(m.swarm.blobs.find(b))
	var lc := cs.to_lower()
	_say_after(3.0, func(): _cp_to_ow("st_sj_aa_cp_report", "", "urgent"))
	_say_after(9.0, func(): _cp_to_ow("st_sj_aa_cp_call1", "", "urgent"))
	_say_after(15.0, func(): _cp(("st_ow_cp_gone_late_%s" if ss.hunt_done else "st_ow_cp_gone_%s") % lc, false))
	if _log:
		LogBatch.out("OTHERWING %.1f %s FLIGHT LOST: all four (was %s), %d group%s, %d Laser-class" % [m.mission_t, cs, was, groups_killed, "" if groups_killed == 1 else "s", lasers_killed])
	_summary()


# --- the radio ---

## A pilot's own bark (Wingman.radio_call): their own voice, their words for it.
func _on_call(id: String, i: int) -> void:
	var cat := ""
	var to := ""
	var ev := false
	var urgent := false
	for pre in ["lasered_", "eaten_", "breached_", "killed_", "grappled_", "impaled_", "crash_"]:
		if id.begins_with(pre):
			cat = {"eaten_": "eaten", "breached_": "breached"}.get(pre, "lasered")
			ev = true
			urgent = true
	if cat == "":
		if id.begins_with("panic_"):
			cat = "panic"; ev = true; urgent = true
		elif id.begins_with("sd_abort_"):
			cat = ""
		elif id.begins_with("sd_"):
			cat = "sd"; ev = true; urgent = true
		elif id.begins_with("eject_"):
			cat = "eject"; ev = true; urgent = true
		elif id.begins_with("bail_"):
			cat = "bail"; ev = true; urgent = true
		elif id.begins_with("jam_"):
			cat = "jam"; ev = true; urgent = true  # (the eject jammed: Wingman._jammed)
		elif id.begins_with("downed_"):
			cat = "c_downed"; to = "lead"; ev = true
		elif id.begins_with("onme_"):
			cat = "onme"
		elif id.begins_with("hit_"):
			cat = "c_hit"; to = "lead"
		elif id.begins_with("thanks_"):
			cat = "thanks"
		elif id.begins_with("ammo_"):
			cat = "ammo"
		elif id.begins_with("chaff_"):
			cat = "chaff_out"
		elif id.begins_with("rescue_abort_"):
			cat = "rescue_abort"; ev = true; urgent = true  # (THE RESCUE: Wingman._rescue_think, docs/wing_ai.md 6)
		elif id.begins_with("rescue_"):
			cat = "rescue_go"; ev = true; urgent = true
		elif id.begins_with("cover_"):
			cat = "rescue_cover"; ev = true
		elif id.begins_with("podgrab_"):
			cat = "pod_grab"; ev = true; urgent = true
		elif id.begins_with("podsafe_"):
			cat = "pod_safe"; ev = true
		elif id.begins_with("react_down_") or id.begins_with("react_sd_") or id.begins_with("react_panic_") or id.begins_with("react_eject_"):
			# (a mate's reaction to this one: the nearest of them, by name)
			var k := id.get_slice("_", 1)
			var j := _mate_of(i)
			if j >= 0:
				_pilot_say(j, "n_react_" + k, "name:%d" % i, false, true)
			return
	if cat == "":
		return
	if ev:
		# (sparse: a death's own scream always; their other trouble calls one at most every EV_GAP s, the
		# channel isn't theirs alone)
		var death: bool = cat in ["lasered", "eaten", "breached"]
		if not death and t - _ev_t < EV_GAP:
			return
		_ev_t = t
		_pilot_say(i, cat, to, urgent)
	else:
		_pilot_say(i, cat, to, false, true)


const EV_GAP := 7.0
var _ev_t := -100.0
var _grief_t := -100.0


func _mate_of(i: int) -> int:
	var best := -1
	var bd := INF
	for j in pilots.size():
		if j != i and pilots[j].alive and pilots[j].phase == "mech" and _flat(pilots[j].pos, pilots[i].pos) < bd:
			bd = _flat(pilots[j].pos, pilots[i].pos)
			best = j
	return best


func _speaker_near() -> int:
	for i in pilots.size():
		if pilots[i].alive and pilots[i].phase == "mech":
			return i
	return -1


## Pilot i says category `cat` in their voice: to "" (free), "lead" (its own lead: Shiden-1, this is
## Shiden-3...), "taka" (the player's flight lead, over the net), "player" (the player's own machine, over the net), "cp", "name:<j>" (a mate by name).
## `low`: chatter: one at most every radio.gap s, and never over the player's flight's own story.
## Returns the line's length (s), 0 if nothing was said.
## Its herd's Laser-class cycling (a quarter of them at least): its lead's "They're recharging!" is true.
func _target_recharging() -> bool:
	if _target < 0 or m.lasers == null:
		return false
	var n := 0
	var r := 0
	for c in m.swarm.lasers:
		if Swarm.balive(c) and int(Swarm.bblob(c)) == _target:
			n += 1
			if m.lasers.recharging(c):
				r += 1
	return n > 0 and float(r) / float(n) >= 0.25


func _pilot_say(i: int, cat: String, to := "", urgent := false, low := false) -> float:
	if i < 0 or i >= members.size() or m.radio == null:
		return 0.0
	var radio: Radio = m.radio
	if low:
		if t - _chat_t < float(cfg.get("radio", {}).get("gap", 28.0)) or not s._queue.is_empty() or radio._top_tier() >= 2 or radio.queue.size() >= 2:
			return 0.0
	var b := _build(i, cat, to)
	if b.is_empty():
		return 0.0
	if low:
		_chat_t = t
	var id := "ow_%s_%d" % [cat, SLOT0 + i]
	if low:
		radio.low[id] = true
		radio.chatter[id] = true  # (any real call cuts it off: Radio.say)
	var sp := str(SLOT0 + i)
	radio.say(id, sp, b[1], urgent, false, b[0])
	if Net.online():
		Net.send_sortie_ev("ow", {"k": "say", "id": id, "sp": sp, "text": b[1], "u": urgent, "low": low, "pv": b[2]})
	if _log:
		LogBatch.out("OTHERWING %.1f radio %s-%d (%s): %s" % [m.mission_t, cs, i + 1, members[i]["voice"], String(b[1]).get_slice("\n", 1)])
	return PilotVoice.secs(b[0])


## [stream, "ja\nen", parts] for pilot i's line of category `cat`, or [].
func _build(i: int, cat: String, to: String) -> Array:
	var mb: Dictionary = members[i]
	PilotRadio._need_slot = -1  # (the other flight's machines: a "hurt" take never fits blind)
	var lid := PilotRadio.pick(mb, cat)
	if lid == "":
		return []
	var l: Dictionary = PilotGen.pool()["lines"][lid]
	var vk := String(mb["voice"])
	var inten := PilotRadio._intensity(l)
	var lto := String(l.get("to", ""))
	var addr := []  # [clip, en, ja]
	var from := []
	var my_n := i + 1
	var lead_i := _voice_lead()
	var cs_l := cs.to_lower()
	var flight := String(m.radio._wing_id).to_lower()
	var num_ja: Array = Radio.callsigns().get("numbers", {}).get("ja", ["ワン", "ツー", "スリー", "フォー"])
	var num_en: Array = Radio.callsigns().get("numbers", {}).get("en", ["One", "Two", "Three", "Four"])
	# (a flight sharing the player's callsign is its 5-8: BEACHHEAD's other TAKA flight, the Developer 2026-11-07: "taka 5 said she was
	# taka 1"; no clip for those numbers, so the spoken address drops and the text says "Taka-5")
	var off := 4 if cs_l == flight else 0
	var nm := func(arr: Array, n: int) -> String:
		return String(arr[n - 1]) if n >= 1 and n <= arr.size() else str(n)
	var mine_addr := func(n: int) -> Array:
		return ["to_%s%d_%s" % [cs_l, n + off, inten], "%s-%s" % [cs_en, nm.call(num_en, n + off)], cs_ja + nm.call(num_ja, n + off)]
	var who := to
	if who == "" and lto in ["leader", "player", "slot", "name", "self"]:
		who = {"leader": "lead", "self": "self"}.get(lto, "mate")
	match who:
		"lead":
			if lead_i < 0 or lead_i == i:
				addr = ["to_cp_" + inten, "CP", "CP"]
			else:
				addr = mine_addr.call(lead_i + 1)
				from = ["from_%s%d_urgent" % [cs_l, my_n + off], "%s-%s" % [cs_en, nm.call(num_en, my_n + off)], cs_ja + nm.call(num_ja, my_n + off)]
		"self":
			addr = mine_addr.call(my_n)
		"cp":
			addr = ["to_cp_" + inten, "CP", "CP"]
		"taka", "player":
			var wd: Dictionary = Radio.callsigns().get("wings", {}).get(String(m.radio._wing_id), {})
			# ("taka": whoever leads the flight now, not a fixed 1: Taka-8 kept calling a dead Taka-1 (NDIV-3G); nobody left: CP)
			var tn := int(Game.player.slot) if who == "player" and Game.player != null and Game.player.alive else _taka_lead()
			if tn < 1 or tn > 4:
				addr = ["to_cp_" + inten, "CP", "CP"]
			else:
				addr = ["to_%s%d_%s" % [flight, tn, inten], "%s-%s" % [String(wd.get("en", flight.capitalize())), num_en[tn - 1]], String(wd.get("ja", flight)) + String(num_ja[tn - 1])]
			from = ["from_%s%d_urgent" % [cs_l, my_n + off], "%s-%s" % [cs_en, nm.call(num_en, my_n + off)], cs_ja + nm.call(num_ja, my_n + off)]
		"mate":
			var j := _mate_of(i)
			if j >= 0:
				addr = mine_addr.call(j + 1)
		_:
			if who.begins_with("name:"):
				var j := int(who.substr(5))
				var tm: Dictionary = members[j]
				var nclip := PilotRadio.name_form(vk, String(tm["callsign"]), inten)
				if PilotVoice.has(vk, nclip):
					addr = PilotRadio._casual_addr(vk, String(tm["callsign"]), inten, [nclip, PilotGen.display(tm), String(tm.get("ja", tm["callsign"]))])
				else:
					addr = mine_addr.call(j + 1)
	if not addr.is_empty() and not PilotVoice.has(vk, String(addr[0])):
		addr = []
	if not from.is_empty() and (addr.is_empty() or not PilotVoice.has(vk, String(from[0]))):
		from = []
	var en := String(l["en"])
	var ja := String(l["ja"])
	if not addr.is_empty():
		var to_en := String(addr[1]).to_upper() if inten == "scream" else String(addr[1])
		if l.has("en_tpl"):
			en = String(l["en_tpl"]).format({"to": to_en})
		elif not from.is_empty():
			en = "%s, this is %s. %s" % [to_en, from[1], en]
		else:
			var w := en.get_slice(" ", 0)
			if w != w.to_upper() and not (w == "I" or w.begins_with("I'")):
				en = en.left(1).to_lower() + en.substr(1)
			en = "%s, %s" % [to_en, en]
		ja = ("%s、こちら%s。%s" % [addr[2], from[2], ja]) if not from.is_empty() else ("%s、%s" % [addr[2], ja])
	en = en.left(1).to_upper() + en.substr(1)
	var parts := []
	var g := (absi(lid.hash()) % 3) + 1
	var tight: float = PilotRadio.TIGHT.get(inten, PilotRadio.XFADE)
	if not addr.is_empty():
		parts.append([vk, addr[0], 0.0])
	if not from.is_empty():
		if inten == "calm":
			parts.append(["_glue", "sq_%d" % g, PilotRadio.XFADE])
		parts.append([vk, from[0], PilotRadio.XFADE if inten == "calm" else tight])
	if not parts.is_empty() and inten == "calm":
		parts.append(["_glue", "bed_%d" % g, PilotRadio.XFADE])
	parts.append([vk, "line_" + lid, PilotRadio.XFADE if inten == "calm" or parts.is_empty() else tight])
	var st := PilotVoice.join(parts, true)
	if st == null:
		return []
	return [st, "%s\n%s" % [ja, en], parts]


## A line of the player's flight's that isn't true any more, silenced for the rest of the sortie (the story
## resets the radio's aliases to its base set at every beat: both).
func _silence(id: String) -> void:
	if m.radio != null:
		m.radio.alias[id] = []
	if not s._base_alias.is_empty():
		s._base_alias[id] = []  # (empty: the next beat copies the radio's, this one with it)


## CP's word to the player's flight about the other flight (a call: "Taka, this is CP. Shiden's lost a
## machine."): data/radio_lines_otherwing.json, a take per callsign. `low`: only when the air's quiet.
func _cp(id: String, urgent := false, low := false) -> void:
	var radio: Radio = m.radio
	if radio == null or not radio.EVENTS.has(id):
		if _log:
			LogBatch.out("OTHERWING %.1f (no CP line %s)" % [m.mission_t, id])
		return
	if low and (not s._queue.is_empty() or radio._top_tier() >= 2 or not radio.queue.is_empty()):
		if _log:
			LogBatch.out("OTHERWING %.1f CP's %s dropped: the air's busy" % [m.mission_t, id])
		return
	if low:
		radio.low[id] = true  # (tier 0, chatter: the player's flight's own lines cut it, never wait on it: Radio.say)
		radio.chatter[id] = true
	radio.event(id, true, urgent)
	if Net.online():
		Net.send_sortie_ev("ow", {"k": "ev", "id": id, "u": urgent, "low": low})
	if _log:
		LogBatch.out("OTHERWING %.1f radio CP: %s" % [m.mission_t, id])


## CP calls the other flight itself (its callsign clip in CP's voice + a recorded name-free body:
## "Shiden, report! What's your status?!").
func _cp_to_ow(body_id: String, n := "", inten := "urgent") -> void:
	var radio: Radio = m.radio
	if radio == null:
		return
	var key := cs.to_lower() + n
	var paths := ["res://audio/radio/cs/cp_%s_to_%s.wav" % [key, inten], "res://audio/radio/body/%s.wav" % body_id]
	var b := _cp_stream(paths)
	var l: Dictionary = radio.CALLS.get(body_id, {})
	var en := String(l.get("en", "Report!"))
	var ja := String(l.get("ja", "応答せよ！"))
	var who_en := cs_en if n == "" else "%s-%s" % [cs_en, n]
	var text := "%s、%s\n%s, %s" % [cs_ja, ja, who_en, en]
	var id := "ow_cp_%s" % body_id
	radio.say(id, "CP", text, inten != "calm", false, b)
	if Net.online():
		Net.send_sortie_ev("ow", {"k": "say", "id": id, "sp": "CP", "text": text, "u": inten != "calm", "low": false, "rc": paths})
	if _log:
		LogBatch.out("OTHERWING %.1f radio CP to %s: %s" % [m.mission_t, cs, text.get_slice("\n", 1)])


func _cp_stream(paths: Array) -> AudioStreamWAV:
	var radio: Radio = m.radio
	var parts := []
	for p in paths:
		var c: AudioStreamWAV = radio._clip(String(p))
		if c != null:
			parts.append([c, 0 if parts.is_empty() else Radio.TIGHT["urgent"]])
	if parts.is_empty():
		return null
	return radio._join(parts)


func _say_after(after: float, f: Callable) -> void:
	_say_q.append([t + after, f])


func _tick_lines() -> void:
	for i in range(_say_q.size() - 1, -1, -1):
		if t >= float(_say_q[i][0]):
			var f: Callable = _say_q[i][1]
			_say_q.remove_at(i)
			f.call()


# --- co-op clients ---

func _on_net(kind: String, d: Dictionary, _from: int) -> void:
	if kind != "ow" or host:
		return
	match String(d.get("k", "")):
		"say":
			var radio: Radio = m.radio
			if radio == null:
				return
			var st: AudioStreamWAV = null
			if d.has("pv"):
				st = PilotVoice.join(d["pv"], true)
			elif d.has("rc"):
				st = _cp_stream(d["rc"])
			if bool(d.get("low", false)):
				radio.low[String(d["id"])] = true
				radio.chatter[String(d["id"])] = true
			radio.say(String(d["id"]), String(d["sp"]), String(d["text"]), bool(d.get("u", false)), false, st)
		"ev":
			if m.radio != null:
				if bool(d.get("low", false)):
					m.radio.low[String(d["id"])] = true
					m.radio.chatter[String(d["id"])] = true
				m.radio.event(String(d["id"]), true, bool(d.get("u", false)))
		"alias":
			_silence(String(d["id"]))
		"died":
			var i := int(d.get("i", -1))
			if i >= 0 and i < pilots.size():
				pilots[i].alive = false
				pilots[i].cause = String(d.get("why", ""))
				lost += 1
		"retire":
			retired = true
			for w in pilots:
				_hide(w)
		"init":
			var ml: Array = d.get("members", [])
			for i in mini(ml.size(), members.size()):
				var mb: Dictionary = ml[i]
				if String(mb.get("voice", "")) != String(members[i]["voice"]) or String(mb.get("callsign", "")) != String(members[i]["callsign"]):
					members[i]["voice"] = String(mb.get("voice", members[i]["voice"]))
					members[i]["callsign"] = String(mb.get("callsign", members[i]["callsign"]))
					members[i]["look"] = mb.get("look", members[i]["look"])
					PilotVoice.preload_bank(String(members[i]["voice"]))
					var slot := SLOT0 + i
					m.hud.names[slot] = ["%s-%d" % [cs, i + 1], String(members[i]["callsign"])]
					Radio.CAST[str(slot)] = {"name": "%s-%d  %s" % [cs, i + 1, members[i]["callsign"]], "col": RADIO_COL, "look": members[i]["look"], "gen": true, "voice": String(members[i]["voice"])}


# --- the map (tests / captures) ---

## --ow-map=<base>: what a top-down overlay needs, to <base>.json + <base>_h.bin (the zone's heights on a
## 40 m grid): the line, the player's flight's push route, this flight's crossing and route, both flights'
## waves, the Laser-class sites (the rolled one), the start. tools/sortie/other_wing_map.py draws it (and,
## given the run's log, the tracks flown).
func _dump_map(base: String) -> void:
	var md: Dictionary = m.mission_data
	var r: Dictionary = md.get("sortie_roll", {})
	var zone := String(r.get("zone", Terrain.zone))
	var roles := SortieGen.roles(zone)
	var ctx := {"roles": roles, "r": r, "picks": r.get("picks", {}), "zone": zone, "zone_roles": {}, "moving": {}}
	var mine := String(cfg.get("player_route", ""))
	var push: Array = roles.get("push", {}).get(mine, [])
	var waves := {"player": [], "other": []}
	var gnames := {}
	for k in s.groups:
		gnames[int(s.groups[k])] = String(k)
	for f in md.get("formations", []):
		var gn := String(gnames.get(int(f.get("nest", -1)), ""))
		var e := [float(f.get("wx", 0.0)), float(f.get("z", 0.0)), float(f.get("rx", 300.0)), float(f.get("rz", 150.0)), int(f.get("count", 0))]
		if gn.begins_with("push_w") and not gn.ends_with("_line"):
			waves["player"].append(e)
		elif gn.begins_with("ow_w"):
			waves["other"].append(e)
	var st: Dictionary = SortieGen._role(ctx, "start.this")
	var xs: Array = [float(st.get("x", 0.0))]
	var zs: Array = [float(st.get("z", 0.0))]
	for q in cfg.get("path", []) + push:
		xs.append(float(q[0]))
		zs.append(float(q[1]))
	var sites: Array = roles.get("nest_sites", [])
	for si in sites:
		xs.append(float(si["c"][0]))
		zs.append(float(si["c"][1]))
	var step := 40.0
	var x0: float = xs.min() - 2500.0
	var x1: float = xs.max() + 2500.0
	var z0: float = zs.min() - 2000.0
	var z1: float = zs.max() + 1500.0
	var w := int((x1 - x0) / step)
	var h := int((z1 - z0) / step)
	var hs := PackedFloat32Array()
	hs.resize(w * h)
	for j in h:
		for i in w:
			hs[j * w + i] = Terrain.height(x0 + (i + 0.5) * step, z0 + (j + 0.5) * step)
	var d := {"zone": zone, "roll": SortieGen.picks_string(r), "grade": String(r.get("grade", "")), "seed": int(r.get("seed", 0)),
		"extent": [x0, x1, z0, z1], "w": w, "h": h, "step": step,
		"line": SortieGen._res("role:front.line", ctx), "player_route": [SortieGen._res("role:front.cross", ctx)] + push, "player_route_name": mine,
		"other_route": cfg.get("path", []), "other_route_name": String(cfg.get("route", "")), "callsign": cs,
		"waves": waves, "sites": sites, "site": int(r.get("subs", {}).get("nest_site", 0)), "start": [float(st.get("x", 0.0)), float(st.get("z", 0.0))],
		"start_name": String(st.get("name", ""))}
	var f2 := FileAccess.open(base + ".json", FileAccess.WRITE)
	if f2 == null:
		push_warning("--ow-map: can't write %s.json" % base)
		return
	f2.store_string(JSON.stringify(d))
	f2.close()
	var f3 := FileAccess.open(base + "_h.bin", FileAccess.WRITE)
	f3.store_buffer(hs.to_byte_array())
	f3.close()
	LogBatch.out("OTHERWING map: %s.json + _h.bin (%d x %d, %s)" % [base, w, h, d["roll"]])


# --- the log ---

func _log_tick(dt: float) -> void:
	_log_t -= dt
	if _log_t > 0.0 or not _log:
		return
	_log_t = 10.0
	var ws := ""
	for i in pilots.size():
		var w = pilots[i]
		if not w.alive:
			ws += "  %d KIA" % (i + 1)
			continue
		ws += "  %d %.0fm%s%s%s" % [i + 1, _flat(w.pos, lead.pos), " DOWN" if w.downed else "", " PIN" if w.pinned else "", (" x%d" % int(w.latched)) if int(w.latched) > 0 else ""]
		if w is Wingman:
			ws += " p%.0f a%.0f%%" % [w.propellant, w.ammo_frac() * 100.0]
	var hd := ""
	if _target >= 0 and _herds.has(_target):
		hd = " herd %d (%d left) %.0f m, stand %.0f" % [_target, int(_herds[_target][1]), _flat(_herds[_target][0], lead.pos), _stand]
	LogBatch.out("OTHERWING %.0f %s %s lead (%.0f, %.0f) %.0f m/s %s, %d BETA near, pinned %.0f s, cover %.0f s%s | groups %d lasers %d | groups alive %d |%s" % [m.mission_t, cs, phase,
		lead.pos.x, lead.pos.z, Vector2(lead.vel.x, lead.vel.z).length(), "NOE" if lead.noe else "jump", _near_n, _pinned_t, _cover_t, hd, groups_killed, lasers_killed, _herds.size(), ws])


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
