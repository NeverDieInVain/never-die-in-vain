class_name StrainWatch
extends Node
## THE NEW STRAINS in a sortie (the Developer 2026-10-23: "throw in the new beta strains: heavy laser class (ship
## killers), fort class (these on the higher / highest difficulty and used sparingly), across sorties"): the Heavy
## Laser-class (scripts/heavy_laser.gd) and the Fort-class (scripts/fort_class.gd) a sortie's roll drew
## (SortieGen STRAINS, data/sorties/strains.json: the odds per type and grade, where they stand, the briefing's
## "heavy laser signature reported"). StorySortie makes one when the mission has either.
##
## What it adds in flight: CP's call the first time one is really there (a Heavy Laser-class's first charge, or a
## pilot of the flight within SPOT_R of it; the Fort-class within SPOT_R of anyone, or awake), the SL's word on how to
## fight it, the fact on the ticker ("HEAVY LASER-CLASS CONFIRMED"), its mark on the HUD's maps (red, named) from then
## on, and CP's word when it dies. The host decides (Net.sortie_ev "strain"); every machine says the lines.
##
## THE FORT-CLASS'S CARGO (the Developer 2026-11-20, THE CULL: "Fort class present, with a chance to drop laser class when
## you approach"; canon: the Fort-class carries smaller BETA inside it): a mission Fort-class with "drop": <group> (a
## lurking Laser-class formation at its feet, SortieGen._cull_layout) lets them out the moment it wakes (a pilot within its
## wake_r): "fort_drop", every machine: the formation moved under it and unlurked (Swarm.unlurk: real, on the ceiling),
## CP's call, the toast; the host's hunt (SortieHunt.fort_drop) puts their group in play. Any sortie can carry it.

const SPOT_R := 3600.0
const FORT_SPOT_R := 2600.0

var m
var s  # Story
var authority := true
var hl_seen := {}  # HeavyLaser idx -> true
var hl_dead := {}
var fort_seen := {}  # FortClass net_id -> true
var fort_dead := {}
var fort_dropped := {}  # FortClass net_id -> true (its cargo let out)
var _t := 0.0
var _log := true


func setup(story) -> void:
	s = story
	m = story.m
	name = "StrainWatch"
	authority = not Net.online() or Net.is_host()
	Net.sortie_ev.connect(_on_net)


var _said_count := false
var _hl_quiet := false  # (the mission's "hl_spot_charge": set on the first tick)
var _hl_scripted := false  # (the mission's "hl_calls_scripted": its story calls the Heavy Laser-class itself, spotted and down)


func tick(dt: float) -> void:
	if not _said_count and _log:
		_said_count = true  # (on the first tick: main.gd spawns them after the story's set up)
		_hl_quiet = s.ss != null and bool(s.ss.mission.get("hl_spot_charge", false))
		# (OPERATION: BEACHHEAD's alarm and its "it's down" are the story's own: these said them a second time, the Developer
		# 2026-11-12: "cp spamming heavy laser line". The marks and toasts stay)
		_hl_scripted = s.ss != null and bool(s.ss.mission.get("hl_calls_scripted", false))
		LogBatch.out("STRAINS in this sortie: %d Heavy Laser-class, %s" % [HeavyLaser.all.size(), ("no Fort-class" if FortClass.all.is_empty() else ("a Fort-class" if FortClass.all.size() == 1 else "%d Fort-class" % FortClass.all.size()))])
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.5
	if authority:
		for hl in HeavyLaser.all:
			if not is_instance_valid(hl):
				continue
			# ("hl_spot_charge" (THE SEAWALL, 2026-11-05 audit: it lay 2 km off the launch tubes and was "confirmed" before the
			# flight was out of the mountain, over CP's launch order): only once it charges: THE SURGE's heavy_go)
			if not hl_seen.has(hl.idx) and hl.state != "dead" and (hl.state != "idle" or hl.wall_first or (not _hl_quiet and _flight_near(hl.pos, SPOT_R))):
				_event("hl_spot", hl.idx)
			if hl_seen.has(hl.idx) and not hl_dead.has(hl.idx) and hl.state == "dead":
				_event("hl_dead", hl.idx)
		for f in FortClass.all:
			if not is_instance_valid(f):
				continue
			if not fort_seen.has(f.net_id) and not f.dead and not f.submerged and (f.awake or _flight_near(f.pos, FORT_SPOT_R)):  # (#2: "no fort class here yet barks wrong": still under the surf)
				_event("fort_spot", f.net_id)
			if not fort_dead.has(f.net_id) and f.dead:
				_event("fort_dead", f.net_id)
			if f.awake and not f.dead and not f.submerged and not fort_dropped.has(f.net_id) and _drop_of(f.net_id) != "":
				_event("fort_drop", f.net_id)
	_marks()


## A mission Fort-class's cargo: the lurking group it drops ("drop"), or "".
func _drop_of(i: int) -> String:
	if s.ss == null:
		return ""
	var fl: Array = s.ss.mission.get("forts", [])
	return String((fl[i] as Dictionary).get("drop", "")) if i >= 0 and i < fl.size() and fl[i] is Dictionary else ""


func _flight_near(p: Vector3, r: float) -> bool:
	if m.player != null and m.player.alive and Vector2(m.player.pos.x - p.x, m.player.pos.z - p.z).length() < r:
		return true
	for w in Game.wing:
		if w != null and is_instance_valid(w) and w.get("alive") and Vector2(w.pos.x - p.x, w.pos.z - p.z).length() < r:
			return true
	return false


func _event(k: String, i: int) -> void:
	_apply(k, i)
	if authority and Net.online():
		Net.send_sortie_ev("strain", {"k": k, "i": i})


func _apply(k: String, i: int) -> void:
	var by_sea: bool = m.story != null and m.story.ss != null and m.story.ss.evac != null and m.story.ss.evac.by_sea
	var fleet: bool = HeavyLaser.ship_src is FleetDamage  # (THE FLEET offshore, OPERATION: BEACHHEAD: its own CP call, scripts/fleet_damage.gd)
	match k:
		"hl_spot":
			if hl_seen.has(i):
				return
			hl_seen[i] = true
			for hl in HeavyLaser.all:
				if is_instance_valid(hl) and hl.idx == i:
					hl.marked = true  # (its brackets at any range from now on)
			if hl_seen.size() == 1 and not _hl_quiet and not _hl_scripted:  # ("hl_spot_charge": THE SEAWALL has its own calls for it, st_sw_cp_hl / st_sw_01_hl)
				_say("st_hl_cp_hl_fleet" if fleet else ("st_rf_cp_hl" if by_sea else "st_sx_cp_hl_spot"), true)
				_say("st_sx_01_hl", false)
			_reveal("HEAVY LASER-CLASS CONFIRMED")
			# (THE SEAWALL's wall burners: marked and called as they come up, not at the charge, so there's time to hunt them down)
			var burner := HeavyLaser.all.any(func(h): return is_instance_valid(h) and h.idx == i and h.wall_first)
			if burner and SeawallSite.current != null:
				SeawallSite.current.burner_up()
			m.hud.toast("HEAVY LASER-CLASS - %s" % ("IT'S TARGETING THE WALL" if burner else ("IT'S TARGETING THE SHIPS" if by_sea or fleet else "STAY UNDER THE DECK")), 4.0)
		"hl_dead":
			if hl_dead.has(i):
				return
			hl_dead[i] = true
			hl_seen[i] = true
			if not _hl_scripted:
				_say_spaced("st_sx_cp_hl_dead")
		"fort_spot":
			if fort_seen.has(i):
				return
			fort_seen[i] = true
			if fort_seen.size() == 1:
				if not _hl_quiet:  # (THE SEAWALL has its own calls: st_sw_cp_fort)
					_say("st_sx_cp_fort_spot", true)
					_say("st_sx_01_fort", false)
				_reveal("FORT-CLASS CONFIRMED")
				m.hud.toast("FORT-CLASS - GO FOR THE KNEES", 4.0)
			# (no "ANOTHER FORT-CLASS" toast for the later ones: it popped up for one surfacing kilometres off, out of sight, the
			# Developer 2026-12-09 #18: "stop the random AI messages")
		"fort_drop":
			if fort_dropped.has(i):
				return
			fort_dropped[i] = true
			var grp := _drop_of(i)
			var ni := int(s.groups.get(grp, -1))
			var fp := Vector3.INF
			for f in FortClass.all:
				if is_instance_valid(f) and f.net_id == i:
					fp = f.pos
			if ni >= 0:
				for b in m.swarm.nest_blobs(ni):
					if fp != Vector3.INF:
						m.swarm.move_formation(b, Vector3(fp.x, Terrain.height(fp.x, fp.z), fp.z))  # (out from under it)
				var nl: int = m.swarm.unlurk(ni)
				if Game.lasers != null:
					for b in m.swarm.nest_blobs(ni):
						Game.lasers.confirm_blob(m.swarm.blobs.find(b), "found")
						Game.lasers.reveal_blob(m.swarm.blobs.find(b), "found")
				m.hud.toast("THE FORT-CLASS DROPPED %d LASER-CLASS" % nl, 5.0)
				_reveal("FORT-CLASS DROPPED LASER-CLASS")
				_say("st_cl_cp_fort_drop", true)
				_say("st_sd_01_lasers", false)
				if authority and s.ss != null and s.ss.hunt != null:
					s.ss.hunt.fort_drop(grp)
		"fort_dead":
			if fort_dead.has(i):
				return
			fort_dead[i] = true
			fort_seen[i] = true
			# (no radio call, the Developer 2026-11-06: "we dont need constant spam about fort class being down, unless its one
			# specifically weve been told to kill for the mission (which we havent yet)"; the HUD's toast stays. st_sx_cp_fort_dead
			# is kept for such a mission)
	if _log:
		LogBatch.out("STRAIN %.1f %s %d" % [m.mission_t, k, i])


## A kill call not within KILL_CALL_GAP s of the last of its kind (the Developer 2026-11-06: "shes spamming you got the fort class":
## three Fort-class in 11 s, four Heavy Laser-class in 30 s, each a "You did it!"; the kills still count and still toast).
const KILL_CALL_GAP := 45.0
var _kill_call_t := {}
func _say_spaced(id: String) -> void:
	if m.mission_t - float(_kill_call_t.get(id, -1000.0)) < KILL_CALL_GAP:
		return
	_kill_call_t[id] = m.mission_t
	_say(id, true)


func _say(id: String, urgent: bool) -> void:
	if not m.radio.EVENTS.has(id):
		return
	if urgent:
		s._say(id, true)
	else:
		s._queue_line(id, 0.0, false)


func _reveal(t: String) -> void:
	if m.story != null and m.story.ss != null and m.story.ss.has_method("_reveal"):
		m.story.ss._reveal(t, true)


## Their marks on the maps (Hud.line_marks, tagged "strain"): red, named, once they're confirmed; gone when dead.
func _marks() -> void:
	if m.hud == null or (m.story != null and not bool(m.story.data.get("strain_marks", true))):
		return  # (a story's "strain_marks": false: none on the maps; THE SEAWALL, the Developer 2026-11-04)
	var lm: Array = (m.hud.line_marks as Array).filter(func(k): return not bool(k.get("strain", false)))
	for hl in HeavyLaser.all:
		if is_instance_valid(hl) and hl_seen.has(hl.idx) and hl.state != "dead":
			lm.append({"pos": hl.pos, "label": "HEAVY LASER-CLASS", "short": "HEAVY LASER", "col": "red", "solo": true, "strain": true})
	for f in FortClass.all:
		if is_instance_valid(f) and fort_seen.has(f.net_id) and not f.dead:
			lm.append({"pos": f.pos, "label": "FORT-CLASS", "short": "FORT", "col": "red", "solo": true, "strain": true})
	m.hud.line_marks = lm


func _on_net(kind: String, d: Dictionary, _from: int) -> void:
	if authority or kind != "strain":
		return
	_apply(String(d.get("k", "")), int(d.get("i", 0)))
