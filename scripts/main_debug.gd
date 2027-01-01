extends "res://scripts/main_net.gd"
## Part of main.gd, split by layer (tools/split_gd.py; docs/architecture/README.md).
## Layer 9 of 9: test hooks, argument parsing, test cams, the test autopilots, screenshots and benches
## Holds no behaviour of its own beyond what was moved here verbatim; the finished
## object is main.gd, which extends the top layer.


## (tests: --op-file=<path>) A GAME OPERATION file (MISSION BUILDER's, ndiv.variant.1) flown straight from the command line:
## its roll set as Variant.launch sets it. Give it a fixed "seed" and every machine of an mp_test flies the same roll (no
## lounge, no prime: ARCADE RESPAWNS' host + guest test, list item 37).
func _op_file(path: String) -> void:
	var Ops := load("res://scripts/custom_missions/variant.gd")
	var doc = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	var err: String = Ops.check(doc) if doc is Dictionary else "can't read it"
	if err != "":
		push_error("--op-file=%s: %s" % [path, err])
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--op-test="):  # (a headless test run with nothing to fly: say so and leave, never the default mission)
				var f := FileAccess.open(a.substr(10), FileAccess.WRITE)
				if f != null:
					f.store_string(JSON.stringify({"schema": "ndiv.test.1", "error": err}))
					f.close()
				get_tree().quit(2)
		return
	Game.mission_id = String(doc["base"])
	SortieGen.forget(Game.mission_id)
	SortieGen.rolls[Game.mission_id] = Ops.roll_for(doc)
	if not Net.online():
		Game.debug_flight = true  # (as MISSION BUILDER's FLY)
		Ops.flying_doc = doc.duplicate(true)
		if "--op-watch" in OS.get_cmdline_user_args():
			SortieGen.rolls[Game.mission_id]["variant"]["watch"] = true  # (as its WATCH: scripts/custom_missions/test_run.gd)
	var players: int = maxi(Ops.PlayerScale.launched, 1)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--op-players=") and not Net.online():
			players = a.get_slice("=", 1).to_int()  # (TEST's AS N PLAYERS)
	Ops.PlayerScale.stamp(Game.mission_id, players)
	if not Net.online():
		Ops.fly_as(players)
	LogBatch.out("OPERATION from %s: %s on %s, seed %s, %s" % [path.get_file(), Game.mission_id, String(doc["zone"]), str(doc.get("seed", "fresh")), JSON.stringify(doc.get("changes", {}))])


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots_dir = a.substr(8)
		elif a.begins_with("--auto="):
			auto_name = a.substr(7)
		elif a.begins_with("--arccam="):
			_force_chase = true
			_arc_cam = int(a.substr(9))
		elif a == "--trshowme":
			_tr_show_me = true
		elif a.begins_with("--trcam="):
			_force_chase = true
			_tr_cam = a.substr(8).split(":")
		elif a.begins_with("--trroll="):
			_tr_roll = float(a.substr(9))
		elif a.begins_with("--trbank="):
			_tr_bank = float(a.substr(9))
		elif a.begins_with("--trsway="):
			var tsw := a.substr(9).split(",")
			_tr_sway = Vector2(float(tsw[0]), float(tsw[1]) if tsw.size() > 1 else 0.35)
		elif a.begins_with("--trshake="):
			_tr_shake = float(a.substr(10))
		elif a.begins_with("--trfov="):
			_tr_fov = float(a.substr(8))
		elif a.begins_with("--trsmooth="):
			_tr_smooth = float(a.substr(11))
		elif a.begins_with("--trlook="):
			var tl := a.substr(9).split(",")
			if tl.size() == 3:
				_tr_look = Vector3(float(tl[0]), float(tl[1]), float(tl[2]))
		elif a == "--hideme":
			_hide_me = true
		elif a.begins_with("--beta-look="):
			# The BETA's look (swarm.gdshader): new (default: the wet, mottled skin and the
			# twitching gait) or old (the look before the 2026-10-12 overhaul).
			Swarm.new_look = a.substr(12) != "old"
			RenderingServer.global_shader_parameter_set("beta_look", 1.0 if Swarm.new_look else 0.0)
		elif a == "--rs-watch":
			_force_chase = true  # (a supply drop watched from the ground: Resupply._watch_tick)
		elif a == "--blowcam":
			_force_chase = true
			_blow_cam = true
		elif a == "--wingcam" or a == "--wingcam=flight":
			_force_chase = true
			_wing_cam = true
			_flight_cam = a == "--wingcam=flight"
		elif a.begins_with("--qcam-from="):
			_qcam_from = float(a.substr(12))  # (tests: --qcam takes over from --wingcam at this mission time)
		elif a.begins_with("--evaccam-at="):
			var eo := a.substr(13).split(",")
			_evac_ov = Vector3(float(eo[0]), float(eo[1]) if eo.size() > 1 else 20.0, float(eo[2]) if eo.size() > 2 else 0.0)
		elif a.begins_with("--evaccam="):
			_force_chase = true
			_evac_cam = a.substr(10)
		elif a == "--chase" or a == "--apcam":
			_force_chase = true
		elif a.begins_with("--followcam="):
			_force_chase = true
			for q in a.substr(12).split(","):
				_follow_cam.append(float(q))
		elif a.begins_with("--fixcam="):
			_force_chase = true
			for q in a.substr(9).split(","):
				_fix_cam.append(float(q))
		elif a.begins_with("--armcam="):  # tests: close on a rifle (L / R), from its ejection-port side; B: both from behind
			_force_chase = true
			_arm_cam = 0 if a.substr(9).to_lower().begins_with("l") else (2 if a.substr(9).to_lower().begins_with("b") else 1)
		elif a == "--sword":
			_sword_at = 0.5  # tests: the Type-79 drawn at the start
		elif a == "--holdfire":
			_hold_fire = true
		elif a == "--manualreload":
			_manual_reload = true
		elif a == "--lowmags":
			_low_mags = true
		elif a == "--formcam":
			_force_chase = true
			_form_cam = true
		elif a.begins_with("--chewcam"):
			_force_chase = true
			var cc := a.substr(10).split(":") if a.length() > 10 else PackedStringArray()
			_chew_cam = float(cc[0]) if cc.size() > 0 else 14.0
			_chew_cam_a = float(cc[1]) if cc.size() > 1 else INF
			_chew_cam_h = float(cc[2]) if cc.size() > 2 else 12.0
		elif a.begins_with("--pylcam="):
			_force_chase = true
			for q in a.substr(9).split(":"):
				_pyl_cam.append(float(q))
		elif a.begins_with("--bracecam="):
			_force_chase = true
			_brace_cam = a.substr(11)
		elif a == "--sidecam" or a == "--sidecam=right":
			_force_chase = true
			_side_cam = true
		elif a.begins_with("--bldshot="):
			_force_chase = true
			for v in a.substr(10).split(","):
				_bld_shot.append(float(v))
		elif a.begins_with("--bldcam="):
			_force_chase = true
			for v in a.substr(9).split(","):
				_bld_cam.append(float(v))
		elif a.begins_with("--zonecam="):
			_force_chase = true
			for s in a.substr(10).split(","):
				_zone_cam.append(float(s))
		elif a.begins_with("--zonecams="):
			_force_chase = true
			for cs in a.substr(11).split(";", false):
				var cam := PackedFloat32Array()
				for s in cs.split(","):
					cam.append(float(s))
				cam.append(3.0)
				_zone_cams.append(cam)
		elif a.begins_with("--zonecams-every="):
			_zone_cams_every = maxf(float(a.substr(17)), 0.05)  # (down to a camera a frame: a list of places along an arc is an orbit)
		elif a.begins_with("--qcam="):
			_force_chase = true
			_qcam = float(a.substr(7).get_slice(":", 0))
			_qcam_kind = a.substr(7).get_slice(":", 1) if ":" in a else ""
		elif a.begins_with("--start="):
			if a.substr(8).is_valid_float():
				start_z = float(a.substr(8))
			else:
				_start_name = a.substr(8)  # a named place in the zone: pad, alpha, nakamura ...
		elif a.begins_with("--zone="):
			_zone_arg = a.substr(7)
		elif a.begins_with("--weather="):
			_weather_arg = a.substr(10)
		elif a.begins_with("--mission=") and not SimBout.chained:
			Game.mission_id = a.substr(10)
		elif a.begins_with("--op-file="):
			_op_file(a.substr(10))
		elif a.begins_with("--quit="):
			quit_at = float(a.substr(7))
		elif a == "--gfx-ab" or a.begins_with("--gfx-ab="):  # (tests: each graphics setting's GPU cost, live; scripts/gfx_ab.gd)
			var gab := GfxAb.new()
			gab.main = self
			add_child.call_deferred(gab)
		elif a == "--vram-list" or a.begins_with("--vram-list="):  # (tests: the pictures loaded now and what they take on the graphics card; scripts/vram_list.gd)
			add_child.call_deferred(load("res://scripts/vram_list.gd").new())
		elif a.begins_with("--screenlook-shots="):
			var v := a.substr(19).split("@")
			_look_dir = v[0]
			if v.size() > 1:
				_look_at = float(v[1])
		elif a.begins_with("--glance-test="):
			_glance_test = Vector2(float(a.substr(14).get_slice("@", 0)), float(a.substr(14).get_slice("@", 1)))
		elif a.begins_with("--realkeys="):
			for s in a.substr(11).split(","):
				var kn := s.get_slice("@", 0).get_slice("~", 0)
				var kc := -1 if kn == "LMB" else (-2 if kn == "RMB" else (-3 if kn == "MMB" else (-4 if kn == "M4" else (-5 if kn == "M5" else OS.find_keycode_from_string(kn)))))  # (LMB / RMB: the triggers; MMB the sword's grip; M4 / M5 the side buttons: M4 the dodge's other key, M5 unbound unless rebound)
				var when := s.get_slice("@", 1)
				if s.contains("~"):
					var per := float(s.get_slice("@", 0).get_slice("~", 1))
					var t := float(when.get_slice("-", 0))
					while t < float(when.get_slice("-", 1)):
						_real_keys.append([kc, t, t + minf(0.06, per * 0.5), false, false])
						t += per
				else:
					var t0 := float(when.get_slice("+", 0))
					_real_keys.append([kc, t0, t0 + (float(when.get_slice("+", 1)) if when.contains("+") else 0.06), false, false])
		elif a.begins_with("--keys="):
			for s in a.substr(7).split(","):
				_keys.append(s)  # KEY@seconds: G (board / get out), N (feed), SPACE (skip)
		elif a.begins_with("--at="):
			for s in a.substr(5).split(","):
				shot_times.append(float(s))
		elif a.begins_with("--break="):
			for s in a.substr(8).split(","):
				_breaks.append(s)  # part[@seconds][:slot]   e.g. l_jump@3  or  legs@4:2
		elif a.begins_with("--wire-run="):  # (tests: --wire-run=<m/s>[,<m over the lowest wire>]: through the nearest power line, then a look back)
			var rv := a.substr(11).split(",")
			_wire_run = [float(rv[0]), float(rv[1]) if rv.size() > 1 else 0.0, -1.0]
		elif a.begins_with("--warp-herd="):  # (tests: --warp-herd=<s>,<alt m>: then into the densest herd's middle, that high; WARPHERD lines)
			var wv := a.substr(12).split(",")
			_warp_herd = PackedFloat64Array([float(wv[0]), float(wv[1]), float(wv[2]) if wv.size() > 2 else 0.0, float(wv[3]) if wv.size() > 3 else 0.0])
		elif a == "--solo":
			Game.ai_wing = []  # no AI wingmates (tests)
		elif a == "--allies-test":
			Game.mission_id = "dev/allies"  # the allied ground forces showcase (not on the board)
		elif a.begins_with("--pin="):
			for s in a.substr(6).split(","):
				_pins.append(s)
		elif a.begins_with("--betacam="):
			_force_chase = true
			_beta_cam = a.substr(10)
		elif a.begins_with("--breach="):
			for s in a.substr(9).split(","):
				_breach_tests.append(s)  # <slot>[@seconds]: knocked down and breached at once
		elif a.begins_with("--kia="):
			for s in a.substr(6).split(","):
				_kias.append(s)  # me|<slot>[@seconds]
		elif a == "--aa-die-after-end":
			_aa_after_end = 1
		elif a.begins_with("--aa-die-at="):
			_aa_die = a.substr(12).get_slice(":", 0)  # the stage (scripts/after_action.gd tests)
			_aa_die_s = float(a.substr(12).get_slice(":", 1)) if a.substr(12).contains(":") else 10.0
		elif a.begins_with("--test-rtb="):
			_test_rtb = float(a.substr(11))
		elif a.begins_with("--down="):
			for s in a.substr(7).split(","):
				_downs.append(s)  # me|<slot>[@seconds]
		elif a.begins_with("--debug-scene="):
			DebugScenes.select(a.substr(14))  # a preset from data/debug_scenes.json (the menu's DEBUG SCENES)
		elif a == "--dimpact-test" or a.begins_with("--dimpact-test="):
			var dit := DImpactTest.new()  # (the Destroyer-class collision model: scripts/dimpact_test.gd, in the debug scene destroyer_impact)
			add_child(dit)
			dit.setup.call_deferred(self)
		elif a == "--gimpact-test":
			var git := GImpactTest.new()  # (NOE OVER GRAPPLERS: deflected off a Grappler-class at speed, scripts/gimpact_test.gd, debug scene noe_over_grapplers)
			add_child(git)
			git.setup.call_deferred(self)
		elif a == "--dza-test":
			var dzt: Node = load("res://scripts/dza_test.gd").new()  # (THE TALL BODY IN THE PATH: the wing round or over Destroyer-class, scripts/dza_test.gd, debug scene dza_strike)
			add_child(dzt)
			dzt.setup.call_deferred(self)
		elif a == "--wingdeath-test":
			var wdt := WingDeathTest.new()
			add_child(wdt)
			wdt.setup.call_deferred(self)
		elif a == "--bark-truth-test":
			var btt := BarkTruthTest.new()  # (the false "I'm hit" / "they're eating me" cases: scripts/bark_truth_test.gd)
			add_child(btt)
			btt.setup.call_deferred(self)
		elif a == "--drift-watch":
			var dwt := DriftWatchTest.new()  # (the wing round the drift mouth, nobody stuck: scripts/drift_watch_test.gd)
			add_child(dwt)
			dwt.setup.call_deferred(self)
		elif a == "--chaff-call-test":
			var cct := ChaffCallTest.new()  # (every AI wingman's chaff call airs: scripts/chaff_call_test.gd)
			add_child(cct)
			cct.setup.call_deferred(self)
		elif a.begins_with("--panic="):
			for s in a.substr(8).split(","):
				_panics.append(s)  # slot:escape|sd|sdeject[@seconds]
	if Game.mission_id.begins_with("dev/allies") and auto_name == "":
		auto_name = "allies"  # stand and watch
	if auto_name == "training":
		Game.mission_id = "training"


## --bldshot: the --bldcam (fixed) that frames the building it asks for (see _bld_shot).
func _bld_shot_cam() -> PackedFloat32Array:
	var min_h := _bld_shot[4] if _bld_shot.size() > 4 else 0.0
	var side := _bld_shot[5] if _bld_shot.size() > 5 else 1.0
	var found: Array = []  # [distance from the player, id]
	for id in props.tree_solids.size():
		if int(_bld_shot[0]) < 0:  # (kind -1: n is the building's prop id)
			if id == int(_bld_shot[1]):
				found.append([0.0, id])
		elif props.is_building(id) and int(props.prop_kind[id]) == int(_bld_shot[0]) and props.tree_solids[id].size.y - 0.5 >= min_h:
			found.append([props.tree_solids[id].get_center().distance_to(player.pos), id])
	if int(_bld_shot[0]) < 0:
		_bld_shot[1] = 0.0
	if found.is_empty():
		return PackedFloat32Array([0, 0, 100, 1, 1, 0])
	found.sort_custom(func(u, v): return u[0] < v[0])
	var id: int = found[mini(int(_bld_shot[1]), found.size() - 1)][1]
	var box: AABB = props.tree_solids[id]
	var c := box.get_center()
	var b := Basis(Vector3.UP, props.prop_yaw[id])
	var d := (b * Vector3(0, 0, -1) + b * Vector3(1, 0, 0) * side * 0.8).normalized() * _bld_shot[2]
	var cam := c + d
	LogBatch.out("BLDSHOT #%d kind %d at %s size %.0f x %.0f x %.0f" % [id, int(_bld_shot[0]), str(c.round()), props.prop_hx[id] * 2.0, box.size.y - 0.5, props.prop_hz[id] * 2.0])
	return PackedFloat32Array([cam.x, cam.z, _bld_shot[3], c.x, c.z, (box.size.y - 0.5) * 0.4])


## Highest thing (building or tree) in the flight path within `ahead` metres; -INF if clear.
func _obstacle_top(hv: Vector3, ahead: float) -> float:
	if hv.length() < 1.0:
		return -INF
	return props.obstacle_top(player.pos, hv.normalized(), ahead)  # snapped trees and poles don't count


func _ace(a: Dictionary) -> Dictionary:
	var lc := _laser_centre()
	var to := lc - player.pos
	var dist := Vector2(to.x, to.z).length()
	if bombing.active:
		_ace_phase = "climb"
	elif dist < 1300.0 and _ace_phase == "approach":
		_ace_phase = "fight"
	var steer_to := lc
	match _ace_phase:
		"approach":
			a["noe"] = true
			a["w"] = 1.0
			a["boost"] = player.heat < (85.0 if _auto_boost else 35.0)  # long burns, then cool right down
			var hv := Vector3(player.vel.x, 0, player.vel.z)
			var dline := swarm.destroyer_ahead(player.pos, hv.normalized(), 900.0) if hv.length() > 1.0 else INF
			var top := _obstacle_top(hv, 900.0)
			var need := maxf(30.0 if dline < INF else 0.0, top - player.ground_h + 12.0)
			a["jump"] = player.agl < need
			a["descend"] = need <= 0.0 and player.agl > 9.0
			a["fire"] = not swarm.near(player.pos, 400.0).is_empty()
		"fight":
			a["noe"] = false
			if not player.hover and player.propellant > 15.0:
				player.set_hover(true)
			a["w"] = 1.0 if dist > 120.0 else 0.0
			a["d"] = 1.0 if fmod(mission_t, 2.6) < 0.08 else 0.0  # jink now and then
			a["jump"] = a["d"] != 0.0  # D + Space: a jet dash
			var hvf := Vector3(player.vel.x, 0, player.vel.z)
			player.hover_alt = 26.0 if (hvf.length() > 1.0 and swarm.destroyer_ahead(player.pos, hvf.normalized(), 250.0) < INF) or swarm.destroyer_charging(player.pos) else 4.0
			var tree_top := _obstacle_top(hvf, 180.0)  # hop trees and roofs in the way, like a pilot would
			if tree_top > player.ground_h:
				player.hover_alt = maxf(player.hover_alt, tree_top - player.ground_h + 6.0)
			# Shoot the lasers when in reach, otherwise whatever is nearest ahead.
			var tgt: Dictionary = {}
			for l in swarm.lasers:
				if Swarm.balive(l) and Swarm.bpos(l).distance_to(player.pos) < 650.0:
					tgt = l
			if tgt.is_empty():
				tgt = swarm.nearest_active(player.pos + Vector3(to.x, 0, to.z).normalized() * 60.0, 220.0)
			weapons.use_pintles = not tgt.is_empty() and Swarm.bkind(tgt) in ["laser", "grappler", "destroyer"]
			if not tgt.is_empty():
				var tp: Vector3 = Swarm.bpos(tgt) + Vector3(0, 1.5, 0)
				steer_to = tp
				var eye := player.pos + Vector3(0, 13.0, 0)
				var dd := tp - eye
				player.aim_pitch = clampf(atan2(dd.y, Vector2(dd.x, dd.z).length()), deg_to_rad(-40), deg_to_rad(30))
				a["fire"] = true
			else:
				player.aim_pitch = 0.0
				a["fire"] = false
		"climb":
			a["noe"] = false  # holding position in the sky: jump mode, hovering
			if not player.hover:
				player.set_hover(true)
			a["jump"] = player.hover_alt < 250.0
			a["w"] = 0.0
			a["fire"] = false
			player.vel = player.vel.move_toward(Vector3(0, player.vel.y, 0), 2.5)
			steer_to = player.pos + Vector3(0, 0, -100)
	var d2 := steer_to - player.pos
	var want_yaw := atan2(-d2.x, -d2.z)
	a["turn"] = clampf(wrapf(want_yaw - player.yaw, -PI, PI), -0.6, 0.6)
	if hud.results.size() > 0 and quit_at <= 0.0:
		quit_at = mission_t + 6.0
	return a


static var _trigger_held := "--triggerheld" in OS.get_cmdline_user_args()  # (tests: the guns firing all the time, no autopilot needed)


func _autopilot() -> void:
	if _trigger_held and player != null:
		player.auto["fire"] = true
	if auto_name == "":
		return
	_autopilot_steer()
	_apply_key_holds()
	if _hold_fire:  # (after every branch: 'full' and 'story' return early)
		player.auto["fire"] = false
	if PvpMatch.live != null:
		PvpMatch.live.test_auto(player)  # (--pvp-ml-test: a mod's rack held on a rival, over the autopilot's keys)


## --keys flight holds on top of whatever the autopilot flies (input is off in tests).
func _apply_key_holds() -> void:
	if _key_holds.is_empty():
		return
	var ax := {"roll": 0.0, "d": 0.0, "w": 0.0}
	var any := {}
	for k in _key_holds.keys():
		if mission_t >= float(_key_holds[k]):
			_key_holds.erase(k)
			continue
		match k:
			"Q": ax["roll"] += 1.0
			"E": ax["roll"] -= 1.0
			"A": ax["d"] -= 1.0
			"D": ax["d"] += 1.0
			"W": ax["w"] += 1.0
			"S": ax["w"] -= 1.0
			"ALT": player.auto["dodge"] = true
			"JUMP": player.auto["jump"] = true
			"C": player.auto["descend"] = true
		any[{"Q": "roll", "E": "roll", "A": "d", "D": "d", "W": "w", "S": "w"}.get(k, "")] = true
	for key in ax:
		if any.has(key):
			player.auto[key] = ax[key]


## (tests, --warp-herd=<s>,<alt>[,<m/s>]: the Developer 2026-11-18, LASERJAGD - HORDE: "i fly by quite a few grapplers right on the
## ground ... they just werent interested"): at <s> the player is put in the middle of the densest awake herd, <alt> m up, at
## rest; then every 2 s a WARPHERD line: the BETA within 300 m of it (in their formation / broken off / hunting it) by kind.
## A 4th number, 1: carried along that line at that speed and height whatever the herd does to it (the leaps, the rams), and a
## HERDFLY line every 0.5 s: of the BETA within 100 m of it how many have broken off and how many are hunting a pilot, and how
## far off all the hunters are (THE REFRESH, swarm_state.gd; --no-refresh: the A/B). 2: the same, back and forth over it.
## --herd-pop: no living BETA may jump from where it was drawn (the Developer 2026-12-14: "if they are no longer in the awake
## slot, they disappear"): a POP line each time one is drawn over 2 m from where it was a tick before, a POPSUM line every 5 s.
var _warp_herd := PackedFloat64Array()
var _pop_on := "--herd-pop" in OS.get_cmdline_user_args()
var _pop_at := PackedVector3Array()  # per BETA: where it was drawn last tick (INF: not drawn)
var _pop_det := PackedByteArray()
var _pop_n := {}  # what it did -> [how many, the furthest, how many within 400 m, how many slots unsound]
var _pop_t := 0.0
var _herd_fly := []  # [direction, speed, height, the next line's time]
var _warp_log_t := 0.0


var _wire_run := []


## (tests, --wire-run: the power lines, Landmarks.cut_wires): at 8 s 150 m short of the middle of the nearest span with a clear run at it, carried through
## its wires at that speed, then stood beside its first pylon looking at it; WIRERUN lines: the parts before and after.
func _wire_run_tick(dt: float) -> void:
	var lm = props.landmarks
	if mission_t < 8.0 or lm == null or lm._sp_a.is_empty():
		return
	if float(_wire_run[2]) < 0.0:
		var k := -1
		for i in lm._sp_a.size():
			var o: Vector3 = lm._sp_a[i].lerp(lm._sp_b[i], 0.5)
			var w: Vector3 = lm._sp_b[i] - lm._sp_a[i]
			var clear := true
			for q in [-150.0, -100.0, -50.0, 0.0, 40.0, 70.0]:
				var g: Vector3 = o + Vector3(-w.z, 0, w.x).normalized() * float(q)
				clear = clear and Terrain.surface(g.x, g.z) < lm._span_y(i, 0.5, false) + float(_wire_run[1]) - 8.0
			if clear and (k < 0 or lm._sp_a[i].distance_squared_to(player.pos) < lm._sp_a[k].distance_squared_to(player.pos)):
				k = i
		if k < 0:
			return
		var d: Vector3 = (lm._sp_b[k] - lm._sp_a[k]) * Vector3(1, 0, 1)
		var at: Vector3 = lm._sp_a[k].lerp(lm._sp_b[k], 0.5)
		at.y = lm._span_y(k, 0.5, false) + float(_wire_run[1])
		_wire_run = [_wire_run[0], _wire_run[1], 0.0, at, Vector3(-d.z, 0, d.x).normalized(), -150.0, lm._sp_a[k], d.normalized()]
		LogBatch.out("WIRERUN span %d of %d, before: %s" % [k, lm._sp_a.size(), _parts_str()])
	var past := float(_wire_run[5]) < 70.0
	if past:
		_wire_run[5] = float(_wire_run[5]) + float(_wire_run[0]) * dt
		if float(_wire_run[5]) >= 70.0:
			LogBatch.out("WIRERUN after, at %.2f s: %s" % [mission_t, _parts_str()])
	var dir: Vector3 = _wire_run[4]
	player.pos = (_wire_run[3] as Vector3) + dir * float(_wire_run[5])
	if not past:
		player.pos = (_wire_run[6] as Vector3) + dir * 95.0 + (_wire_run[7] as Vector3) * 45.0
		player.pos.y = Terrain.surface(player.pos.x, player.pos.z) + 22.0
	player.prev_pos = player.pos
	player.vel = dir * float(_wire_run[0]) if past else Vector3.ZERO
	var f := dir if past else -dir - (_wire_run[7] as Vector3) * 0.15
	player.yaw = atan2(-f.x, -f.z)
	player.yaw_target = player.yaw


func _herd_fly_tick(dt: float) -> void:
	var dir: Vector3 = _herd_fly[0]
	if _herd_fly.size() > 4 and dir.dot(player.pos - (_herd_fly[4] as Vector3)) > 450.0:
		dir = -dir  # (past it: round, and back over it)
		_herd_fly[0] = dir
		player.yaw = atan2(-dir.x, -dir.z)
		player.yaw_target = player.yaw
	var at := player.pos + dir * float(_herd_fly[1]) * dt
	at.y = Terrain.surface(at.x, at.z) + float(_herd_fly[2])
	player.pos = at
	player.prev_pos = at
	player.vel = dir * float(_herd_fly[1])
	if mission_t < float(_herd_fly[3]):
		return
	_herd_fly[3] = mission_t + 0.5
	var near := 0
	var loose := 0
	var hunt := 0
	var hd := PackedFloat64Array()
	for c: Dictionary in swarm.creatures:
		var id: int = c["id"]
		if not Swarm.balive(c):
			continue
		var cp: Vector3 = Swarm.bpos(c) if Swarm.bdet(c) else Swarm.bpos(swarm.blobs[Swarm.bblob(c)]) + Swarm.boff(c)
		var d := Vector2(cp.x - at.x, cp.z - at.z).length()
		var hunting: bool = swarm._atk[id] != 0
		if hunting:
			hd.append(d)
		if d < 100.0:
			near += 1
			loose += 1 if Swarm.bdet(c) else 0
			hunt += 1 if hunting else 0
	hd.sort()
	LogBatch.out("HERDFLY %.1f within 100 m: %d BETA, %d broken off, %d hunting | all hunters %d, half of them within %.0f m | actives %d/%d" % [mission_t, near, loose, hunt,
		hd.size(), hd[hd.size() / 2] if not hd.is_empty() else 0.0, swarm._active.size(), swarm.max_active])


func _herd_pop_tick() -> void:
	if swarm == null:
		return
	var n: int = swarm.creatures.size()
	var fresh := _pop_at.size() != n
	if fresh:
		_pop_at.resize(n)
		_pop_at.fill(Vector3.INF)
		_pop_det.resize(n)
	for c: Dictionary in swarm.creatures:
		var id: int = c["id"]
		var b: Dictionary = swarm.blobs[Swarm.bblob(c)]
		if not Swarm.balive(c) or (swarm._fl[id] & (Swarm.F_LATCHED | Swarm.F_SWING)) != 0 or b.get("asleep", false):
			_pop_at[id] = Vector3.INF
			continue
		var bp: Vector3 = Swarm.bpos(b)
		var at: Vector3 = bp + (swarm._xfm[id] as Transform3D).origin
		at.y = 0.0
		var ch: Dictionary = swarm._chv[id]
		var l: Array = ch["list"]
		var i: int = swarm._idx[id]
		var det := 1 if Swarm.bdet(c) else 0
		var sound: bool = i < l.size() and is_same(l[i], c) and (ch["mm"] as MultiMesh).visible_instance_count == l.size() and is_same(ch["mm"], swarm._mmv[id]) and (ch["mi"][0] as Node3D).visible
		var was := _pop_at[id]
		var key := ""
		if not sound:
			key = "unsound slot"
		elif was != Vector3.INF and was.distance_to(at) > 2.0:
			key = "put back" if _pop_det[id] == 1 and det == 0 else ("broken off" if _pop_det[id] == 0 and det == 1 else ("broken off still" if det == 1 else "in the mass still"))
		if key != "" and not fresh:
			var jump := was.distance_to(at) if was != Vector3.INF else 0.0
			var off := Vector2(at.x - player.pos.x, at.z - player.pos.z).length()
			var e: Array = _pop_n.get_or_add(key, [0, 0.0, 0])
			e[0] += 1
			e[1] = maxf(e[1], jump)
			e[2] += 1 if off < 400.0 else 0
			if e[0] <= 40:
				LogBatch.out("POP %.2f #%d %s: %.1f m, %.0f m from the pilot" % [mission_t, id, key, jump, off])
		_pop_at[id] = at
		_pop_det[id] = det
	if mission_t >= _pop_t:
		_pop_t = mission_t + 5.0
		var parts := PackedStringArray()
		for k: String in _pop_n:
			parts.append("%s %d (furthest %.1f m, %d within 400 m)" % [k, _pop_n[k][0], _pop_n[k][1], _pop_n[k][2]])
		# (and the rounds' index of each mass has everyone in it where they are: Swarm._set_place)
		var lost := 0
		for b: Dictionary in swarm.blobs:
			if not b.has("mxe"):
				continue
			var seen := {}
			for k: Vector2i in b["mx"]:
				for c: Dictionary in b["mx"][k]:
					var o := Swarm.boff(c)
					if k == Vector2i(floori(o.x / Swarm.MASS_CELL), floori(o.z / Swarm.MASS_CELL)):
						seen[int(c["id"])] = true
			lost += (b["creatures"] as Array).size() - seen.size()
		if Net.online():  # (POPNET: where the put-back stand, to hold the guest's log against the host's)
			var pl := PackedStringArray()
			for id: int in swarm._home:
				if Swarm.balive(swarm.creatures[id]) and not Swarm.bdet(swarm.creatures[id]):
					var o := Swarm.boff(swarm.creatures[id])
					pl.append("%d:%.1f:%.1f:%.2f" % [id, o.x, o.z, fposmod(Swarm.byaw(swarm.creatures[id]), TAU)])
			LogBatch.out("POPNET %.1f %s" % [mission_t, " ".join(pl)])
		# (the ones in another place, on the graphics card: drawn alive where they are; and how many of all stand inside another)
		var wrong := 0
		if DisplayServer.get_name() != "headless":
			for id: int in swarm._home:
				if not Swarm.balive(swarm.creatures[id]) or Swarm.bdet(swarm.creatures[id]):
					continue
				var mm: MultiMesh = swarm._mmv[id]
				var i: int = swarm._idx[id]
				var o := Swarm.boff(swarm.creatures[id])
				var t := mm.get_instance_transform(i)
				if Vector2(t.origin.x - o.x, t.origin.z - o.z).length() > 0.1 or t.basis.get_scale().y < 0.5 or mm.get_instance_custom_data(i).r > 0.5:
					wrong += 1
		var cells := {}
		var inside := [0, 0, 0]  # both in the mass, one of them, neither
		for id in _pop_at.size():
			var q := _pop_at[id]
			if q == Vector3.INF:
				continue
			var qc := Vector2i(floori(q.x / 3.0), floori(q.z / 3.0))
			for gx in range(qc.x - 1, qc.x + 2):
				for gz in range(qc.y - 1, qc.y + 2):
					for w: int in cells.get(Vector2i(gx, gz), []):
						if _pop_at[w].distance_to(q) < 2.5:
							inside[_pop_det[w] + _pop_det[id]] += 1
			(cells.get_or_add(qc, []) as Array).append(id)
		parts.append("drawn wrong %d, pairs under 2.5 m apart: %d both in the mass, %d one of them, %d neither" % ([wrong] + inside))
		LogBatch.out("POPSUM %.1f refreshed %d, dormant %d, actives %d, in another place %d, not in the rounds' index %d: %s" % [mission_t, swarm.refreshed, swarm._dormant.size(), swarm._active.size(),
			swarm._home.size(), lost, ", ".join(parts)])


func _warp_herd_tick(dt: float) -> void:
	if _pop_on:
		_herd_pop_tick()
	if not _herd_fly.is_empty():
		_herd_fly_tick(dt)
	if _warp_herd[0] >= 0.0:
		if mission_t < _warp_herd[0] or swarm == null:
			return
		var best: Dictionary = {}
		var bn := -1
		for b: Dictionary in swarm.blobs:
			if b.get("asleep", false):
				continue
			var n := 0
			for c in b["creatures"]:
				if Swarm.balive(c) and not Swarm.bdet_or(c, false) and Swarm.boff(c).length() < 300.0:
					n += 1
			if n > bn:
				bn = n
				best = b
		if best.is_empty():
			return
		var bp: Vector3 = Swarm.bpos(best)
		var sp := _warp_herd[2]  # (m/s: NOE through it from 600 m short, heading at its middle (W held with --realkeys); 0: at rest in it)
		if sp > 0.0:
			var dir := Vector3(bp.x - player.pos.x, 0.0, bp.z - player.pos.z).normalized()
			bp -= dir * 600.0
			player.yaw = atan2(-dir.x, -dir.z)
			player.yaw_target = player.yaw
			player.set_noe(true)
			if _warp_herd[3] > 0.0:
				_herd_fly = [dir, sp, _warp_herd[1], mission_t]
				if _warp_herd[3] > 1.5:
					_herd_fly.append(Swarm.bpos(best))
		player.pos = Vector3(bp.x, Terrain.surface(bp.x, bp.z) + _warp_herd[1], bp.z)
		player.prev_pos = player.pos
		if sp <= 0.0 and player.hover:
			player.hover_alt = _warp_herd[1]  # (at rest in it: the hover holds that height)
		player.vel = Basis(Vector3.UP, player.yaw) * Vector3(0, 0, -sp) if sp > 0.0 else Vector3.ZERO
		LogBatch.out("WARPHERD %.1f into herd %d at (%.0f, %.0f), %d of its BETA within 300 m of its middle, %.0f m up" % [mission_t, swarm.blobs.find(best), bp.x, bp.z, bn, _warp_herd[1]])
		_warp_herd[0] = -1.0
		_warp_log_t = 0.0
	_warp_log_t -= dt
	if _warp_log_t > 0.0:
		return
	_warp_log_t = 2.0
	var kinds := {}
	var pp: Vector3 = player.pos
	for b: Dictionary in swarm.blobs:
		if b.get("asleep", false) or Vector2(b["pos"].x - pp.x, b["pos"].z - pp.z).length() > 300.0 + float(b["rx"]) + float(b.get("rz", b["rx"])):
			continue
		for c in b["creatures"]:
			if not Swarm.balive(c):
				continue
			var det: bool = Swarm.bdet_or(c, false)
			var cp: Vector3 = Swarm.bpos(c) if det else b["pos"] + Swarm.boff(c)
			if Vector2(cp.x - pp.x, cp.z - pp.z).length() > 300.0:
				continue
			var k := String(Swarm.bkind(c))
			if not kinds.has(k):
				kinds[k] = [0, 0]
			kinds[k][1 if det else 0] += 1
	var s := ""
	for k in kinds:
		s += "  %s %d in formation / %d broken off" % [k, kinds[k][0], kinds[k][1]]
	LogBatch.out("WARPHERD %.1f within 300 m (agl %.0f, %.0f km/h, swarm actives %d/%d%s):%s" % [mission_t, float(player.agl), Vector2(player.vel.x, player.vel.z).length() * 3.6,
		swarm._active.size(), swarm.max_active, " FULL" if swarm.mass_held else "", s if s != "" else " none"])


func _drive_real_keys() -> void:
	player.input_enabled = true
	player.auto = {}
	if _rk_aim_pitch == _rk_aim_pitch:  # (--rk-aim=<deg>: the mouse held there, + up, in the hull frame)
		player.aim_pitch = _rk_aim_pitch
	if _rk_yaw == _rk_yaw and player.blade_cursor:  # (--rk-yaw=<deg>: the blade cursor held that far round, + left)
		player.blade_yaw = _rk_yaw
	for k in range(0, _rk_pan.size() - 3, 4):  # (--rk-pan=<px a frame>[/<px down>]:<from s>:<to s>[,...]: real mouse motion, + right)
		if mission_t >= _rk_pan[k + 2] and mission_t < _rk_pan[k + 3]:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			var mm := InputEventMouseMotion.new()
			mm.relative = Vector2(_rk_pan[k], _rk_pan[k + 1])
			mm.screen_relative = mm.relative
			Input.parse_input_event(mm)
	if _rk_pan.size() >= 4 and _input_log and Engine.get_process_frames() % 15 == 0:
		LogBatch.out("PAN %.2f yaw=%.1f kmh=%.0f sw=%.1f" % [mission_t, rad_to_deg(player.yaw), Vector2(player.vel.x, player.vel.z).length() * 3.6, player._turn_swing])
	for e in _real_keys:
		var fire_press: bool = not e[3] and mission_t >= float(e[1])
		var fire_release: bool = e[3] and not e[4] and mission_t >= float(e[2])
		if not (fire_press or fire_release):
			continue
		var kc: int = e[0]
		if fire_press:
			e[3] = true
			_rk_down[kc] = true
		else:
			e[4] = true
			_rk_down.erase(kc)
		if kc < 0:
			var mb := InputEventMouseButton.new()
			mb.button_index = [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2][-kc - 1]
			mb.pressed = fire_press
			Input.parse_input_event(mb)
			if _input_log:
				LogBatch.out("RK %.2f %s %s" % [mission_t, ["", "LMB", "RMB", "MMB", "M4", "M5"][-kc], "down" if fire_press else "up"])
			continue
		var ev := InputEventKey.new()
		ev.physical_keycode = kc as Key
		ev.keycode = kc as Key
		ev.pressed = fire_press
		if kc in [KEY_ALT, KEY_SHIFT, KEY_CTRL]:
			ev.location = KEY_LOCATION_LEFT  # (as a real keyboard's left modifier: the dodge is left Alt only)
		ev.shift_pressed = _rk_down.has(KEY_SHIFT)
		ev.ctrl_pressed = _rk_down.has(KEY_CTRL)
		ev.alt_pressed = _rk_down.has(KEY_ALT)
		Input.parse_input_event(ev)
		if _input_log:
			LogBatch.out("RK %.2f %s %s roll=%.1f" % [mission_t, OS.get_keycode_string(kc), "down" if fire_press else "up", rad_to_deg(player.roll)])
	if _input_log:
		_log_inputs()


func _log_inputs() -> void:
	var p := player
	var st := "boosting=%s boost_key=%s mode=%s kick_n=%d" % [p.boosting, Input.is_action_pressed("boost"), Hud.mode_text(p), p.kick_n]
	if st == _il_last and mission_t - _il_t < 0.1:
		return
	_il_last = st
	_il_t = mission_t
	LogBatch.out("IL %.2f %s throttle=%.2f burst=%.2f %d km/h agl=%.1f vy=%.1f pintles=%s heat=%.0f roll=%.1f" % [mission_t, st, p.throttle, p.burst, p.speed_kmh(), p.agl, p.vel.y, weapons.use_pintles, p.heat, rad_to_deg(p.roll)])


## --auto=pivot: the rotation burn (Q+D / A+E chord) on the legs, in the hover and in NOE, with
## yaw logs. Drive the chords with --keys, e.g.
## --keys=Q+D@2,A+E@8,Q+D@9,Q+D@11.5,A+E@20,D*2@24,Q@24.8,Q*1@27,D@27.3,E+D@29
## --auto=noeslow: hover up to ~60 m, NOE flat out, then throttle back to nothing (no autopilot
## hold on NOE): after NOE_SLOW_T under NOE_SLOW_V it should drop to a hover at that height.
func _auto_noeslow() -> Dictionary:
	var a := {}
	if mission_t < 8.0:
		if not player.hover and not _auto_keys.has("ns_hover"):
			_auto_keys["ns_hover"] = true
			player.set_hover(true)
		a["jump"] = player.agl < 60.0
	elif mission_t < 14.0:
		a["noe"] = true
		a["w"] = 1.0
	else:
		a["w"] = -1.0 if mission_t < 17.0 else 0.0
		player.cruise = 0.0
	if int(mission_t * 2.0) != int((mission_t - get_physics_process_delta_time()) * 2.0):
		LogBatch.out("NOESLOW t=%.1f mode=%s hspeed=%.0f agl=%.0f drops=%d" % [mission_t, "noe" if player.noe else ("hover" if player.hover else ("ground" if player.grounded else "air")), Vector2(player.vel.x, player.vel.z).length(), player.agl, player.noe_auto_drops])
	return a


## --auto=sidestack (with --debug-scene=empty_field; players' reports on 0.7.8: "Infinite Acceleration Using Sidethrusters", Q + A /
## E + D pressed again and again, and "Spamming CTRL lets you accelerate indefinitely"): each case from rest over the same spot, the
## presses at the fastest rate the game takes them, the machine put back over the spot after each (its speed kept: no ground or
## bounds in it). A SIDESTACK line after each press: the speed that way (left; Ctrl's forward) and the total over the ground, km/h.
## Cases: one Q alone, then Q + A twenty times, on the legs (the hop), in jump mode (the jet jink) and in NOE (Q Q: the barrel
## roll's kick); the Alt + A hard dash in NOE and in jump mode, once and then twenty times (Alt held, A pressed afresh as fast as
## fingers go: a press too early waits for the link, heat refuses the rest); one Ctrl from a hover at rest, then Ctrl again and
## again (every other step) with W held, twenty times into NOE.
const _SS_CASES := [["legs", 1], ["legs", 20], ["jump", 1], ["jump", 20], ["noe", 1], ["noe", 20], ["noedash", 1], ["noedash", 20],
	["jumpdash", 1], ["jumpdash", 20], ["ctrl", 1], ["ctrl", 20]]
const _SS_SETTLE := {"legs": 1.5, "jump": 1.0, "noe": 2.5, "noedash": 2.5, "jumpdash": 1.0, "ctrl": 1.0}
var _ss := {}
func _auto_sidestack() -> Dictionary:
	var p := player
	var i := int(_ss.get("i", 0))
	if i >= _SS_CASES.size():
		if not _ss.has("done"):
			_ss["done"] = true
			LogBatch.out("SIDESTACK done")
			quit_at = mission_t + 0.2
		return {"noe": false}
	var mode: String = _SS_CASES[i][0]
	var want: int = _SS_CASES[i][1]
	var chain := want > 1
	var in_noe := mode.begins_with("noe")
	var a := {"roll": 0.0, "d": -1.0 if chain and mode != "ctrl" else 0.0, "w": 1.0 if chain and mode == "ctrl" else 0.0}
	if mode != "ctrl":
		a["noe"] = in_noe
	var gy := Terrain.height(0.0, 0.0)
	if not _ss.has("t0"):
		_ss = {"i": i, "t0": mission_t, "n": 0, "logged": 0, "f": 0, "held": false, "top": 0.0, "rest": false, "log_at": -1.0,
			"c0": p.hop_count, "r0": p.barrel_rolls, "h0": p.hd_count}
		if not in_noe and p.noe:
			p.set_noe(false)
		p.pos = Vector3(0.0, gy + (0.3 if mode == "legs" else (40.0 if in_noe else 60.0)), 0.0)
		p.prev_pos = p.pos
		p.vel = Vector3.ZERO
		p.yaw = 0.0
		p.yaw_target = 0.0
		p.propellant = 100.0
		p.heat = 0.0
		if mode == "legs":
			p.set_hover(false)
		elif not in_noe:
			p.set_hover(true, false)
			p.vel = Vector3.ZERO
		var what := "Ctrl x%d with W held" % want if mode == "ctrl" else ("Alt + A x%d" % want if mode.ends_with("dash") else "Q + A x%d" % want)
		LogBatch.out("SIDESTACK case %s %s" % [mode, what if chain else "one press from rest"])
	var te := mission_t - float(_ss["t0"]) - float(_SS_SETTLE[mode])
	if te < 0.0:
		return a
	if not _ss["rest"]:
		_ss["rest"] = true
		if not in_noe:
			p.vel = Vector3.ZERO  # (from rest)
	_ss["f"] = int(_ss["f"]) + 1
	var n := int(_ss["n"])
	var logged := int(_ss["logged"])
	var due := false
	match mode:
		"legs", "jump":
			var ready: bool = p._step_cd <= 0.0 and p.pivot_t < 0.0 and (mode == "jump" or (p.grounded and p._wind < 0.0))
			if n < want and ready and not _ss["held"]:
				a["roll"] = 1.0  # Q
				_ss["held"] = true
				_ss["n"] = n + 1
				if mode == "jump":
					_ss["log_at"] = mission_t + 0.01  # (the next step: the jink's in)
			else:
				_ss["held"] = false
			if mode == "legs" and p.hop_count - int(_ss["c0"]) > logged:
				due = true  # (off the ground: the hop's push is in)
		"noe":
			if p.barrel_rolls - int(_ss["r0"]) < want:
				a["roll"] = 1.0 if int(_ss["f"]) % 6 < 3 else 0.0  # Q tapped as fast as fingers go (Q Q: the roll)
			if p.barrel_rolls - int(_ss["r0"]) > n:
				_ss["n"] = n + 1
				_ss["log_at"] = mission_t + PilotMech.NOE_KICK_T + 0.02  # (the kick's burned)
		"noedash", "jumpdash":
			a["dodge"] = true  # Alt held
			a["d"] = -1.0 if p.hd_count - int(_ss["h0"]) < want and int(_ss["f"]) % 6 < 3 else 0.0  # A pressed afresh
			if p.hd_count - int(_ss["h0"]) > n:
				_ss["n"] = n + 1
				_ss["log_at"] = mission_t + HardDash.WIND_AIR + HardDash.RAMP + 0.005  # (its ramp done: at its top)
		"ctrl":
			if n < want and int(_ss["f"]) % 2 == 1:
				if p.noe:
					p.leave_noe_to_assist()
				else:
					p.set_noe(true)  # (the stance key's own two calls)
					_ss["n"] = n + 1
					due = true
	if float(_ss["log_at"]) >= 0.0 and mission_t >= float(_ss["log_at"]):
		_ss["log_at"] = -1.0
		due = true
	if due:
		logged += 1
		_ss["logged"] = logged
		var hv := Vector3(p.vel.x, 0.0, p.vel.z)
		var way := p.flat_forward() if mode == "ctrl" else -p.flat_right()
		_ss["top"] = maxf(float(_ss["top"]), hv.length())
		LogBatch.out("SIDESTACK %s %s #%d: %s %.0f km/h, total %.0f km/h" % [mode, "chain" if chain else "single", logged, "forward" if mode == "ctrl" else "left", hv.dot(way) * 3.6, hv.length() * 3.6])
		p.pos.x = 0.0  # (back over the spot, the speed kept)
		p.pos.z = 0.0
		p.prev_pos = p.pos
	if logged >= want and not _ss.has("end"):
		_ss["end"] = mission_t + (0.8 if mode == "legs" else (1.5 if mode.ends_with("dash") else 0.3))
	if _ss.has("end") and mission_t >= float(_ss["end"]):
		if chain:
			var hv := Vector3(p.vel.x, 0.0, p.vel.z)
			LogBatch.out("SIDESTACK %s chain: top %.0f km/h over the ground; %.0f km/h %s left at the end" % [mode, float(_ss["top"]) * 3.6,
				hv.dot(p.flat_forward() if mode == "ctrl" else -p.flat_right()) * 3.6, "forward" if mode == "ctrl" else "sideways"])
		if mode == "ctrl" and p.noe:
			p.leave_noe_to_assist()
		_ss = {"i": i + 1}
	return a


## --auto=legsout (with --debug-scene=empty_field; a player's report on 0.7.8, "Leg damage state - Caps Lock walk": both legs red,
## the Caps Lock walk "appears to be floating and slowly drifting"): at 0.5 s both legs hit to their floor (PilotMech.LEG_FLOOR,
## still on); W held 5 s from 1.5 s with the walk toggle off, then back to the start and W held 5 s from 8.5 s with it on (Caps
## Lock); then the right leg mended (the left alone at its floor: THE DEAD LEG), back to the start and W held 5 s from 15.5 s,
## the toggle off, and again from 22.5 s with it on. LEGSOUT lines every 0.5 s: where it is, its speed (km/h), the gait (the model's
## run mode, the rig's run table's weight, the gait's size and phase, which legs it drags), the hips' height (~10.4 m standing) and
## each foot's height over the ground, both lowest - highest over the half second (the ankle's: ~1.33 m is a foot planted; the dead
## leg's toe-down ankle stands ~3 m up), and how far a dragged leg folds to put its toe on the ground (0 - 3 m: on it).
func _auto_legsout() -> Dictionary:
	var p := player
	var m = player_model
	var a := {"noe": false, "w": 0.0}
	if mission_t >= 0.5 and not _auto_keys.has("lo_hit"):
		_auto_keys["lo_hit"] = true
		p.take_damage("l_leg", 95.0, "TEST")
		p.take_damage("r_leg", 95.0, "TEST")
		_auto_keys["lo_p0"] = p.pos
		LogBatch.out("LEGSOUT %.1f both legs hit: l %.0f r %.0f (floor %.0f), crippled %d, leg_factor %.2f" % [mission_t, float(p.parts["l_leg"]),
			float(p.parts["r_leg"]), PilotMech.LEG_FLOOR, PilotMech.crippled_legs(p.parts), p.leg_factor()])
	var caps := (mission_t >= 7.5 and mission_t < 14.5) or mission_t >= 21.5
	for k in [["lo_back", 7.5], ["lo_back2", 14.5], ["lo_back3", 21.5]]:
		if mission_t >= float(k[1]) and not _auto_keys.has(k[0]):
			_auto_keys[k[0]] = true
			p.pos = _auto_keys["lo_p0"]
			p.prev_pos = p.pos
			p.vel = Vector3.ZERO
			p.yaw = 0.0
			p.yaw_target = 0.0
			if k[0] == "lo_back2":
				p.parts["r_leg"] = PilotMech.PART_MAX["r_leg"]
				LogBatch.out("LEGSOUT %.1f right leg mended: l %.0f r %.0f, crippled %d, leg_factor %.2f" % [mission_t, float(p.parts["l_leg"]),
					float(p.parts["r_leg"]), PilotMech.crippled_legs(p.parts), p.leg_factor()])
	p.walk_slow = caps
	a["w"] = 1.0 if (mission_t >= 1.5 and mission_t < 6.5) or (mission_t >= 8.5 and mission_t < 13.5) or (mission_t >= 15.5 and mission_t < 20.5) or (mission_t >= 22.5 and mission_t < 27.5) else 0.0
	var fl: Array = _auto_keys.get("lo_f", [99.0, -99.0, 99.0, -99.0, 99.0, -99.0, 99.0, -99.0])
	if m != null and m.feet.size() == 2:
		var hh: float = m.hips.global_position.y + Game.origin.y - Terrain.height(p.pos.x, p.pos.z)
		fl[4] = minf(float(fl[4]), hh)
		fl[5] = maxf(float(fl[5]), hh)
		for i in 2:
			if m._leg_dead(i):  # (the dragged leg's toe: how far it folds to stand on the ground, MechModel's own sum; 0..3 m on it)
				var fold: float = m._reach[i] - (m._hip_y - m._hip_j)
				fl[6] = minf(float(fl[6]), fold)
				fl[7] = maxf(float(fl[7]), fold)
		for i in 2:
			var f: Vector3 = m.feet[i].global_position + Game.origin
			var h := f.y - Terrain.height(f.x, f.z)
			fl[i * 2] = minf(float(fl[i * 2]), h)
			fl[i * 2 + 1] = maxf(float(fl[i * 2 + 1]), h)
	_auto_keys["lo_f"] = fl
	if mission_t >= 1.0 and int(mission_t * 2.0) != int((mission_t - get_physics_process_delta_time()) * 2.0) and fmod(mission_t, 7.0) >= 0.9:
		var p0: Vector3 = _auto_keys.get("lo_p0", p.pos)
		LogBatch.out("LEGSOUT %.1f %s W %s: moved %.1f m, %.1f km/h, grounded %s, hull %.2f m up | gait: run_mode %s, run table %.2f, size %.2f, stride %.2f, drags L %s R %s | hips %.2f-%.2f m | feet L %.2f-%.2f m R %.2f-%.2f m" % [
			mission_t, "CAPS" if caps else "    ", "held" if a["w"] > 0.0 else "up  ", Vector2(p.pos.x - p0.x, p.pos.z - p0.z).length(),
			Vector2(p.vel.x, p.vel.z).length() * 3.6, p.grounded, p.pos.y - Terrain.height(p.pos.x, p.pos.z),
			m.run_mode if m != null else false, m._ra_w if m != null else 0.0, m._amp if m != null else 0.0, m.stride if m != null else 0.0,
			m._leg_dead(0) if m != null else false, m._leg_dead(1) if m != null else false,
			fl[4], fl[5], fl[0], fl[1], fl[2], fl[3]] + (" | dragged leg folds %.2f-%.2f m to put its toe down" % [fl[6], fl[7]] if float(fl[7]) > -99.0 else ""))
		_auto_keys["lo_f"] = [99.0, -99.0, 99.0, -99.0, 99.0, -99.0, 99.0, -99.0]
	if mission_t >= 28.0 and not _auto_keys.has("lo_end"):
		_auto_keys["lo_end"] = true
		quit_at = mission_t + 0.1
	return a


## --auto=aero (THE AIR DRAG TRIAL, 0.7.10; TsfStats, PilotMech._aero_drag; E桐子's proposal's own training trial): five short NOE
## runs from the same start, each an AERO line, to compare --aero=off with --aero=on per machine (--tsf=f4|f15|t94). Headless,
## ~60 s, best on --debug-scene=empty_field (no BETA, no wing):
##   cruise    W held from 150 m/s for 8 s: the settled cruise top
##   dash      at cruise, Alt + W once (THE HARD DASH's surge), W held on: its peak, and the speed 3 s after it went
##   strafe    at cruise, D held 3 s, then let go: how far and how long it slides on sideways
##   kick      at cruise, one NOE kick to the right (forced: PilotMech._noe_kick): how far and how long it slides once the
##             kick's own slide time is over
##   reversal  at cruise, the mouse swung 180 degrees at once, W held: how far it overshoots along its old way, and how long
##             until it's coming back
## (Alt + D's hard dash brakes itself to a stop, so it leaves no slide to measure.)
## --aero-only=reversal,strafe: just those cases (cruise is always first: the machine settles there). --aero-track: an AETRK line
## every other tick from half a second before each case goes (case, s from its go, x, z, yaw, vx, vz), the reversal flown on to
## 9 s: the paths for a top-down picture.
const _AE_CASES := ["cruise", "dash", "strafe", "kick", "reversal"]
const _AE_SETTLE := 6.0
var _ae := {}
var _ae_list: Array = []


func _ae_cases() -> Array:
	if _ae_list.is_empty():
		_ae_list = _AE_CASES.duplicate()
		for s in OS.get_cmdline_user_args():
			if s.begins_with("--aero-only="):
				_ae_list = ["cruise"]
				for c in s.substr(12).split(","):
					if c in _AE_CASES and c != "cruise":
						_ae_list.append(c)
	return _ae_list


func _auto_aero() -> Dictionary:
	var p := player
	var a := {"noe": true, "assist": true, "w": 1.0, "roll": 0.0, "d": 0.0}
	if mission_t < 1.0:
		return a
	var i := int(_ae.get("i", 0))
	if i >= _ae_cases().size():
		if not _ae.has("done"):
			_ae["done"] = true
			LogBatch.out("AERO done")
			quit_at = mission_t + 0.3
		return a
	var case: String = _ae_cases()[i]
	if not _ae.has("t0"):
		_ae = {"i": i, "t0": mission_t, "f": 0}
		p.pos = Vector3(0.0, Terrain.height(0.0, 0.0) + 40.0, 0.0)
		p.prev_pos = p.pos
		p.yaw = 0.0
		p.yaw_target = 0.0
		p.yaw_rate = 0.0
		p.roll = 0.0
		p.vel = Vector3(0.0, 0.0, -150.0)
		p.noe_agl = 40.0
		p.cruise = 1.0
		if i == 0:
			LogBatch.out("AERO start %s trial %s: %s" % [player_model.style_id(), "ON" if Game.aero_trial else "off", TsfStats.describe(player_model.style_id(), my_livery())])
		return a
	p.propellant = 100.0
	p.heat = 0.0
	var t := mission_t - float(_ae["t0"])
	_ae["f"] = int(_ae["f"]) + 1
	if "--aero-mk" in OS.get_cmdline_user_args() and int(mission_t) != int(mission_t - get_physics_process_delta_time()):
		# (FLIGHT PATH MARKER check, windowed runs: where Hud._fp_marker puts it, beside the reticle, once a second)
		var wc: Camera3D = hud.world_cam
		var th: bool = wc != null and wc.current and wc.is_inside_tree()
		var fr: Vector3 = (wc.global_position + Game.origin) if th else p.origin()
		LogBatch.out("AERO mk t %.0f %s third %s hud %s mark %s reticle %s nose-to-path %.0f deg" % [mission_t, case, th, hud.size,
			hud._proj(fr + p.vel.normalized() * 3000.0, true), hud._ret_at, rad_to_deg(p.vel.angle_to(p.basis() * Vector3.FORWARD))])
	var hv := Vector3(p.vel.x, 0.0, p.vel.z)
	var track := "--aero-track" in OS.get_cmdline_user_args()
	if track and case != "cruise" and t >= _AE_SETTLE - 0.5 and int(_ae["f"]) % 2 == 0:
		LogBatch.out("AETRK %s %.3f %.2f %.2f %.4f %.2f %.2f" % [case, t - _AE_SETTLE, p.pos.x, p.pos.z, p.yaw, p.vel.x, p.vel.z])
	if case == "cruise":
		if t >= 8.0:
			LogBatch.out("AERO cruise top %.0f km/h (8 s of W from 540)" % (hv.length() * 3.6))
			_ae = {"i": i + 1}
		return a
	if t < _AE_SETTLE:
		return a
	if not _ae.has("go"):
		_ae["go"] = mission_t
		_ae["v0"] = hv.length()
		_ae["p0"] = p.pos
		_ae["dir0"] = p.flat_forward()
		_ae["fr0"] = p.flat_right()
		_ae["h0"] = p.hd_count
		_ae["peak"] = hv.length()
	var tg := mission_t - float(_ae["go"])
	var fresh: bool = p.hd_count == int(_ae["h0"])
	match case:
		"dash":
			if fresh:
				a["dodge"] = true
				a["w"] = 0.0 if int(_ae["f"]) % 6 < 3 else 1.0  # (W pressed afresh with Alt held)
			_ae["peak"] = maxf(float(_ae["peak"]), hv.length())
			if tg >= 3.0:
				LogBatch.out("AERO dash from %.0f km/h: peak %.0f, 3 s after %.0f km/h" % [float(_ae["v0"]) * 3.6, float(_ae["peak"]) * 3.6, hv.length() * 3.6])
				_ae = {"i": i + 1}
		"strafe", "kick":
			var fr0: Vector3 = _ae["fr0"]
			var lat := hv.dot(fr0)
			if case == "strafe" and tg < 3.0:
				a["d"] = 1.0  # (D held)
			elif case == "kick" and not _ae.has("kicked"):
				_ae["kicked"] = true
				p._noe_kick(1, 1.0)
				return a
			_ae["lpeak"] = maxf(float(_ae.get("lpeak", 0.0)), absf(lat))
			var free: bool = p._kick_t <= 0.0 and p._slide_t <= 0.0 and float(a["d"]) == 0.0 and tg > 0.05
			if free and not _ae.has("let"):
				_ae["let"] = mission_t
				_ae["lat_let"] = lat
				_ae["x_let"] = (p.pos - (_ae["p0"] as Vector3)).dot(fr0)
			if _ae.has("let") and (absf(lat) < 3.0 or mission_t - float(_ae["let"]) > 8.0):
				var x_end := (p.pos - (_ae["p0"] as Vector3)).dot(fr0)
				LogBatch.out("AERO %s: peak %.0f km/h across, %.0f km/h when let go (%.2f s in); then slid %.0f m more in %.2f s (%.0f m across in all)" % [
					case, float(_ae["lpeak"]) * 3.6, float(_ae["lat_let"]) * 3.6, float(_ae["let"]) - float(_ae["go"]), x_end - float(_ae["x_let"]),
					mission_t - float(_ae["let"]), x_end])
				_ae = {"i": i + 1}
		"reversal":
			var dir0: Vector3 = _ae["dir0"]
			a["turn"] = clampf(wrapf(PI - p.yaw, -PI, PI), -PilotMech.MAX_TURN_LEAD, PilotMech.MAX_TURN_LEAD)
			var along := (p.pos - (_ae["p0"] as Vector3)).dot(dir0)
			_ae["over"] = maxf(float(_ae.get("over", 0.0)), along)
			_ae["vmin"] = minf(float(_ae.get("vmin", 9999.0)), hv.length())
			if not _ae.has("round") and absf(wrapf(p.yaw - PI, -PI, PI)) < deg_to_rad(3.0):
				_ae["round"] = tg
			if hv.dot(dir0) < 0.0 and not _ae.has("back"):
				_ae["back"] = tg  # (coming back along the old way: the overshoot is done)
			var past: bool = _ae.has("back") and _ae.has("round") and tg > float(_ae["round"]) + 1.0  # (on a second past the hull coming round)
			if (past and (not track or tg > 9.0)) or tg > 15.0:
				LogBatch.out("AERO reversal from %.0f km/h: overshoot %.0f m along the old way, coming back after %.2f s (hull round at %.2f s), slowest %.0f km/h" % [
					float(_ae["v0"]) * 3.6, float(_ae["over"]), float(_ae.get("back", -1.0)), float(_ae.get("round", -1.0)), float(_ae["vmin"]) * 3.6])
				_ae = {"i": i + 1}
	return a


func _auto_bankturn() -> Dictionary:
	var boost := "--bt-speed=boost" in OS.get_cmdline_user_args()
	var spd := 215.0 if boost else 148.0
	var a := {"noe": true, "w": 1.0 if boost else 0.0, "boost": boost, "assist": true, "roll": 0.0}
	if mission_t < 1.0:
		return a
	var p := player
	var i := int(_bt.get("i", 0))
	if i >= _BT_CASES.size():
		if not _bt.has("done"):
			_bt["done"] = true
			LogBatch.out("BANKTURN done")
			quit_at = mission_t + 0.5
		return a
	var hv := Vector3(p.vel.x, 0.0, p.vel.z)
	if not _bt.has("t0"):
		_bt["t0"] = mission_t
		p.pos = Vector3(0.0, Terrain.height(0.0, 0.0) + 40.0, 0.0)
		p.yaw = 0.0
		p.yaw_target = 0.0
		p.yaw_rate = 0.0
		p.roll = deg_to_rad(float(_BT_CASES[i][1]))
		p.vel = Vector3(0.0, 0.0, -spd)
		p.noe_agl = 40.0
		p.propellant = 100.0
		p.heat = 0.0
		p.cruise = 1.0
		_bt["y0"] = p.pos.y
		_bt["last"] = 0.0
		_bt["turned"] = 0.0
		_bt["minv"] = spd
		_bt["miny"] = 40.0
		_bt["p0"] = p.pos
		return a
	var t := mission_t - float(_bt["t0"])
	var h := atan2(-hv.x, -hv.z)
	_bt["turned"] = float(_bt["turned"]) + wrapf(h - float(_bt["last"]), -PI, PI)
	_bt["last"] = h
	_bt["minv"] = minf(float(_bt["minv"]), hv.length())
	_bt["miny"] = minf(float(_bt["miny"]), p.agl)
	var how: String = _BT_CASES[i][2]
	match how:
		"swipe":  # the mouse swung 180 left at once and stopped there
			a["turn"] = clampf(PI - p.yaw, -PilotMech.MAX_TURN_LEAD, PilotMech.MAX_TURN_LEAD)
		"lead":  # a held turn, the nose kept 30 degrees inside the flight path
			a["turn"] = clampf(wrapf(h + deg_to_rad(30.0) - p.yaw, -PI, PI), -PilotMech.MAX_TURN_LEAD, PilotMech.MAX_TURN_LEAD)
		_:  # hands off the mouse: the bank alone
			a["turn"] = 0.0
	var turned := rad_to_deg(float(_bt["turned"]))
	if turned >= 179.0 or (absf(wrapf(h - PI, -PI, PI)) < 0.02 and hv.length() > 5.0) or t > 30.0:
		var d: Vector3 = p.pos - (_bt["p0"] as Vector3)
		LogBatch.out("BANKTURN %s %s v0=%.0f t180=%.2fs diam=%.0fm vout=%.0f vmin=%.0f sag=%.1fm roll_end=%.0f turned=%.0f" % [
			_BT_CASES[i][0], "boost" if boost else "cruise", spd, t, absf(d.x), hv.length(), float(_bt["minv"]),
			40.0 - float(_bt["miny"]), rad_to_deg(p.roll), turned])
		_bt.erase("t0")
		_bt["i"] = i + 1
	elif int(t * 2.0) != int((t - get_physics_process_delta_time()) * 2.0):
		LogBatch.out("BT %s t=%.1f turned=%.0f v=%.0f roll=%.0f yaw=%.0f agl=%.1f vy=%.1f" % [_BT_CASES[i][0], t, turned, hv.length(), rad_to_deg(p.roll), rad_to_deg(p.yaw), p.agl, p.vel.y])
	return a


func _auto_rollpath() -> Dictionary:
	var p := player
	var a := {"noe": true, "assist": false, "roll": 0.0, "w": 0.0}
	if "--pivot-feet" in OS.get_cmdline_user_args():
		p.pivot_w = 0.0
	if not _rp.has("p0"):
		_rp["p0"] = Vector3(0.0, Terrain.height(0.0, 0.0) + 40.0, 0.0)
	# Held still in the air: only the roll moves anything.
	p.pos = _rp["p0"]
	p.prev_pos = p.pos
	p.vel = Vector3.ZERO
	p.yaw = 0.0
	p.yaw_target = 0.0
	p.propellant = 100.0
	p.heat = 0.0
	if mission_t < 2.0:
		return a
	var eye: Vector3 = cockpit.eye_mount + Game.origin
	if not _rp.has("e0"):
		_rp["e0"] = eye
		_rp["max"] = 0.0
		_rp["acc"] = 0.0
		_rp["last_roll"] = p.roll
		_rp["t"] = 0.0
		LogBatch.out("ROLLPATH start (pivot %s) eye %s roll %.0f" % ["feet" if p.pivot_w == 0.0 else "cockpit", eye, rad_to_deg(p.roll)])
	var acc := float(_rp["acc"]) + absf(wrapf(p.roll - float(_rp["last_roll"]), -PI, PI))
	_rp["acc"] = acc
	_rp["last_roll"] = p.roll
	var d := eye - (_rp["e0"] as Vector3)
	_rp["max"] = maxf(float(_rp["max"]), d.length())
	if mission_t >= float(_rp["t"]):
		_rp["t"] = mission_t + 0.1
		LogBatch.out("ROLLPATH t=%.1f roll=%4.0f rolled=%3.0f eye=(%.2f, %.2f, %.2f) moved=%.2f m" % [mission_t, rad_to_deg(p.roll), rad_to_deg(acc), eye.x, eye.y, eye.z, d.length()])
	if acc < TAU:
		a["roll"] = 1.0  # Q, held
	elif not _rp.has("done"):
		_rp["done"] = true
		LogBatch.out("ROLLPATH done: a full roll (%.0f deg), the eye strayed at most %.2f m (pivot %s)" % [rad_to_deg(acc), float(_rp["max"]), "feet" if p.pivot_w == 0.0 else "cockpit"])
		quit_at = mission_t + 0.3
	return a


func _auto_pivot() -> Dictionary:
	var a := {"dodge": false}
	if mission_t < 6.0:
		a["noe"] = false
	elif mission_t < 15.0:
		a["noe"] = false
		if not player.hover and not _auto_keys.has("pv_hover"):
			_auto_keys["pv_hover"] = true
			player.set_hover(true)
	else:
		a["noe"] = true
		a["w"] = 1.0
		a["boost"] = mission_t > 15.5 and mission_t < 19.5
	if player.pivot_count != int(_auto_keys.get("pv_n", 0)):
		_auto_keys["pv_n"] = player.pivot_count
		_auto_keys["pv_y0"] = player.yaw
		LogBatch.out("PIVOT #%d start t=%.2f mode=%s yaw=%.1f vel=(%.1f, %.1f) %d km/h prop=%.1f heat=%.0f" % [player.pivot_count, mission_t, "noe" if player.noe else ("hover" if player.hover else ("ground" if player.grounded else "air")), rad_to_deg(player.yaw), player.vel.x, player.vel.z, player.speed_kmh(), player.propellant, player.heat])
		_auto_keys["pv_on"] = true
	if _auto_keys.get("pv_on", false):
		if player.pivot_t < 0.0:
			_auto_keys["pv_on"] = false
			var fw := player.flat_forward()
			LogBatch.out("PIVOT end t=%.2f yaw=%.1f turned=%.1f deg  vel=(%.1f, %.1f) %d km/h  vel.fwd=%.1f (negative: flying backwards)" % [mission_t, rad_to_deg(player.yaw), rad_to_deg(player.yaw - float(_auto_keys["pv_y0"])), player.vel.x, player.vel.z, player.speed_kmh(), Vector3(player.vel.x, 0, player.vel.z).dot(fw)])
		else:
			LogBatch.out("PIVOT   t=%.2f yaw=%.1f rate=%.0f deg/s throttle=%.2f thrust=%s" % [mission_t, rad_to_deg(player.yaw), rad_to_deg(player.yaw_rate), player.throttle, player.thrust_local])
	if int(mission_t * 2.0) != int((mission_t - get_physics_process_delta_time()) * 2.0):
		LogBatch.out("PV %.1f yaw=%.1f noe=%s hover=%s grounded=%s agl=%.1f %d km/h vel.fwd=%.1f roll=%.2f hops=%d dashes=%d pivots=%d" % [mission_t, rad_to_deg(player.yaw), player.noe, player.hover, player.grounded, player.agl, player.speed_kmh(), Vector3(player.vel.x, 0, player.vel.z).dot(player.flat_forward()), player.roll, player.hop_count, player.dash_count, player.pivot_count])
	return a


func _autopilot_steer() -> void:
	if _force_chase and not chase and mission_t > 0.2:
		_toggle_chase()
	var a := {}
	if _low_mags and mission_t > 1.0 and not _auto_keys.has("lowmags"):
		_auto_keys["lowmags"] = true  # tests: every rifle magazine nearly empty, to see reloads soon
		for g in weapons.guns["arms"]:
			if g.has("mag"):
				g["left"] = 25
		for wm in Game.wing:
			if wm is Wingman:
				wm.ammo["rifle"] = [25, 25]
	if auto_name == "training" and training != null:
		player.auto = training.autopilot()
		return
	if auto_name == "live":  # tools/trailer: live-flight footage (scripts/live_pilot.gd)
		if _live == null:
			_live = LivePilot.new(self)
		player.auto = _gate_boost(_live.fly())
		return
	if auto_name == "full" or (auto_name == "story" and story != null):
		if story != null:
			var sa: Dictionary = story.autopilot(a)
			if free_cam != null:
				sa = free_cam.steer(sa)  # (a custom mission's test run, or a watcher's TSF online: scripts/custom_missions/test_pilot.gd)
			player.auto = _gate_boost(_persona(story.watch_auto(sa)))
			return
		player.auto = _gate_boost(operation.autopilot(a) if operation != null else _ace(a))
		return
	match auto_name:
		"dtest":
			a = _auto_dtest()
		"bump":
			a = _auto_bump()
		"gfight":
			a = _auto_gfight()
		"pounce":
			a = _auto_pounce()
		"tsfbump":
			a = _auto_tsfbump()
		"iff":
			a = _auto_iff()
		"cruise":
			a = {"noe": true, "w": 1.0}
		"boost":
			a = {"noe": true, "w": 1.0, "boost": mission_t > 3.0}
		"haf":  # High Altitude Flight: refused (locked, too low), authorised, climb, engage, cruise, turn, drop out
			a = Haf.autopilot(self)
		"modes":  # the HUD mode figure's tour: every movement state in turn (scripts/mode_figure.gd)
			a = ModeFigure.autopilot(self)
		"pose":  # model pose flavour check: boost, a hard turn, then brake
			a = {"noe": true, "w": -1.0 if mission_t > 8.0 else 1.0, "boost": mission_t > 2.0 and mission_t < 5.5, "turn": 0.6 if mission_t > 5.5 and mission_t < 7.5 else 0.0}
		"climb":
			a = {"noe": true, "w": 1.0, "roll": 1.0 if mission_t > 2.0 and mission_t < 3.1 else 0.0}
		"chase":
			a = {"noe": true, "w": 1.0}
			if not chase and mission_t > 0.5:
				_toggle_chase()
		"front":  # F3's front chase camera, flying forward (judging the body on the move)
			a = {"noe": true, "w": 1.0, "boost": mission_t > 2.0 and mission_t < 5.0}
			if not chase and mission_t > 0.5:
				_toggle_chase()
				_chase_front = true
		"ground":
			a = {"noe": false, "w": 1.0, "boost": true, "turn": 0.3 if mission_t > 6.0 else 0.0}
		"fire":
			a = {"noe": true, "w": 1.0, "fire": mission_t > 2.0}
		"bighunt":  # (tests: a mod's big BETA, BigCreature): stand, turn to its softest part showing, fire
			a = {"noe": false, "fire": false, "turn": 0.0}
			for bc: BigCreature in BigCreature.all:
				if is_instance_valid(bc) and bc.can_be_hit():
					var soft: Array = bc.parts()[0]
					for pt in bc.parts():
						if float(pt[2]) > float(soft[2]):
							soft = pt
					var at: Vector3 = (soft[0] as Vector3) - (player.pos + Vector3(0, AlphaTank.EYE_UP, 0))
					var err := wrapf(atan2(-at.x, -at.z) - player.yaw, -PI, PI)
					a["turn"] = clampf(err * 2.0, -0.6, 0.6)
					player.aim_pitch = move_toward(player.aim_pitch, atan2(at.y, Vector2(at.x, at.z).length()), 2.0 * get_process_delta_time())
					a["fire"] = absf(err) < 0.08
					break
		"alphahunt":  # (tests: the Alpha Tank-class, alpha_cavern) turn to it, lay the guns on it, fire once on it: it should dodge
			a = {"noe": false, "fire": false, "turn": 0.0}
			var al: AlphaTank = AlphaTank.nearest(player.pos)
			if al != null:
				# (as a person would: the machine turns at its own rate, the eye a quarter-second behind it, the trigger only once
				# the aim's settled on it; --alphaflick: the old instant mouse-flick)
				var flick := "--alphaflick" in OS.get_cmdline_user_args()
				var tgt: Vector3 = al.centre() if flick else al.lagged_centre(0.25)
				var at: Vector3 = tgt - (player.pos + Vector3(0, AlphaTank.EYE_UP, 0))
				var want := atan2(-at.x, -at.z)
				if flick:
					player.yaw = lerp_angle(player.yaw, want, 0.35)
					player.yaw_target = player.yaw
				var err := wrapf(want - player.yaw, -PI, PI)
				a["turn"] = clampf(err * 2.0, -0.6, 0.6)
				player.aim_pitch = move_toward(player.aim_pitch, atan2(at.y, Vector2(at.x, at.z).length()), (2.0 if not flick else 50.0) * get_process_delta_time())
				_ah_on = (_ah_on + get_process_delta_time()) if absf(err) < 0.06 else 0.0
				a["fire"] = _ah_on > (0.15 if not flick else 0.0) and mission_t > 2.0
		"hover":
			a = {"noe": false}
			if mission_t > 1.0 and not player.hover:
				player.set_hover(true)
			a["w"] = 1.0 if mission_t < 4.0 else 0.0
			a["d"] = 1.0 if fmod(mission_t, 1.0) < 0.1 and mission_t > 4.0 else 0.0
			a["jump"] = a["d"] != 0.0  # D + Space: a jet dash
		"skim":  # jump mode on boost: skim forward, stop, skim right, stop (the hanging legs)
			var st := mission_t - 1.0
			a = {"noe": false, "w": 1.0 if st > 0.0 and st < 5.0 else 0.0, "d": 1.0 if st > 7.0 and st < 10.0 else 0.0,
				"boost": (st > 0.0 and st < 5.0) or (st > 7.0 and st < 10.0)}
		"walk":
			a = {"noe": false, "w": 1.0 if mission_t < 3.0 else 0.0, "d": 1.0 if mission_t > 3.0 and mission_t < 5.0 else 0.0}
		"noejump":  # (NOE to 4 s, then the pilot's Ctrl: PilotMech.leave_noe_to_assist; NOEJUMP lines: the height held)
			if mission_t < 4.0:
				a = {"noe": true, "w": 1.0}
			else:
				if player.noe:
					player.leave_noe_to_assist()
				a = {}
			if int(mission_t * 2.0) != int((mission_t - get_process_delta_time()) * 2.0):
				LogBatch.out("NOEJUMP t=%.1f noe=%s hover=%s assist=%s agl=%.1f vy=%.1f" % [mission_t, player.noe, player.hover, player.hover_assist, player.agl, player.vel.y])
		"skateside":  # (THE SURFACE SKATE from the side: jump mode low, W + Shift held; Space held 7-10 s climbs out of it)
			a = {"noe": false, "w": 1.0, "boost": true, "jump": mission_t > 7.0 and mission_t < 10.0}
			if not chase and mission_t > 0.3:
				_toggle_chase()
			if chase:
				_chase_side = true
		"hoverjets":  # (the jets test: up into a hover at 1 s, idle, Space held 3-6 s, idle, C held 8-9.5 s; side chase)
			a = {"noe": false, "jump": (mission_t > 1.0 and mission_t < 1.3) or (mission_t > 3.0 and mission_t < 6.0),
				"descend": mission_t > 8.0 and mission_t < 9.5}
			if mission_t > 1.35 and not player.hover:
				player.set_hover(true)
			if not chase and mission_t > 0.3:
				_toggle_chase()
				_chase_side = true
			if int(mission_t * 4.0) != int((mission_t - get_process_delta_time()) * 4.0):
				LogBatch.out("JETS t=%.2f vy=%.1f throttle=%.2f td=%s unit0_off_vertical=%.0f dir_local=%s uout=%.0f retro=%.2f" % [mission_t, player.vel.y, player.throttle,
					str(player.thrust_local), rad_to_deg(acos(clampf(-(player_model.units[0].global_basis * Vector3(0, 0, 1)).normalized().y, -1.0, 1.0))), str((player_model.global_basis.inverse() * player_model.units[0].global_basis * Vector3(0, 0, 1)).normalized()),
					rad_to_deg(player_model._uout[0]), player_model.retro_k])
		"legs", "legsfront", "legsside":  # on the legs, straight ahead: a slow walk to 6 s, then the run (chase camera; legsfront: F3's front chase; legsside: from the side)
			player.walk_slow = mission_t < 6.0
			a = {"noe": false, "w": 1.0 if mission_t > 0.5 else 0.0}
			if not chase and mission_t > 0.3:
				_toggle_chase()
				_chase_front = auto_name == "legsfront"
				_chase_side = auto_name == "legsside"
		"firestand":
			a = {"noe": false, "fire": mission_t > 1.0, "turn": 0.15 * sin(mission_t * 0.8)}
			player.aim_pitch = deg_to_rad(-22.0)  # rounds into the dirt ahead: shows the churn
			weapons.use_pintles = mission_t > 4.0  # then everything at once
		"firesel":  # the fire selector (4) on a stand: AUTO bursts 1-5 s, SEMI pulls 5-10 s (5 a second
			# offered, then mashed at 12), BURST pulls 10-13 s, AUTO again 13-16; chase view (outside) from 8 s.
			var st := mission_t - 1.0
			var want := "AUTO" if st < 4.0 or st >= 12.0 else ("SEMI" if st < 9.0 else "BURST")
			while Weapons.fire_mode != want and want in weapons.gun_modes():
				weapons.cycle_fire_mode()
			var pull := false
			if want == "AUTO":
				pull = fmod(st, 2.0) < (1.2 if st < 4.0 else 2.0) and st < 14.5  # 1.2 s bursts, then a long one
			elif want == "SEMI":
				pull = fmod(st, 0.2) < 0.08 if st < 6.5 else fmod(st, 1.0 / 12.0) < 0.04  # pulls at 5 Hz, then at 12 Hz
			else:
				pull = fmod(st, 0.6) < 0.06
			a = {"noe": false, "fire": false, "fire_l": pull and st > 0.0, "fire_r": false, "turn": 0.1 * sin(mission_t * 0.8)}
			player.aim_pitch = deg_to_rad(-22.0)
			if mission_t > 8.0 and not chase:
				_toggle_chase()
		"safeties":  # firestand with the master arm: 1 at 2 s, pintles out at 4, 2 at 6.5, 1 at 8, 2 at 9.5
			a = {"noe": false, "fire": mission_t > 1.0, "turn": 0.15 * sin(mission_t * 0.8)}
			player.aim_pitch = deg_to_rad(-22.0)
			weapons.use_pintles = mission_t > 4.0
			for step in [["s1", 2.0, "arms"], ["s2", 6.5, "pintles"], ["s3", 8.0, "arms"], ["s4", 9.5, "pintles"]]:
				if mission_t >= float(step[1]) and not _auto_keys.has(step[0]):
					_auto_keys[step[0]] = true
					weapons.toggle_safety(step[2])
		"reload":  # magazines: the left one runs dry and auto-reloads; then R twice (rounds lost logged; one spare a gun: the right takes its own, then nothing's left, -1)
			a = {"noe": false, "fire": mission_t > 1.0 and mission_t < 15.0, "turn": 0.1 * sin(mission_t * 0.8)}
			player.aim_pitch = deg_to_rad(-18.0)
			if not _auto_keys.has("mags") and mission_t > 0.3:
				_auto_keys["mags"] = true
				weapons.guns["arms"][0]["left"] = 30
				weapons.guns["arms"][1]["left"] = 220
			for step in [["r1", 9.0], ["r2", 12.5], ["r3", 13.0]]:
				if mission_t >= float(step[1]) and not _auto_keys.has(step[0]):
					_auto_keys[step[0]] = true
					LogBatch.out("RELOADTEST t=%.1f R pressed: lost %d" % [mission_t, weapons.manual_reload()])
			if mission_t >= 15.5 and not _auto_keys.has("sum"):
				_auto_keys["sum"] = true
				for g in weapons.guns["arms"]:
					LogBatch.out("RELOADTEST end: %d in mag, %d spare, total %d" % [g["left"], g["spare"], Weapons.rounds_total(g)])
		"crossload":  # FIREFLIES report #10 (2026-10-21): the right rifle dry with no magazines of its own, the left 216 in and one spare: R
			a = {"noe": false, "fire": false, "turn": 0.0}
			if not _auto_keys.has("mags") and mission_t > 0.3:
				_auto_keys["mags"] = true
				weapons.guns["arms"][0]["left"] = 216
				weapons.guns["arms"][0]["spare"] = 1
				weapons.guns["arms"][1]["left"] = 0
				weapons.guns["arms"][1]["spare"] = 0
			if mission_t >= 2.0 and not _auto_keys.has("r"):
				_auto_keys["r"] = true
				LogBatch.out("CROSSLOAD TEST t=%.1f R pressed: lost %d" % [mission_t, weapons.manual_reload()])
			if mission_t >= 6.0 and not _auto_keys.has("sum"):
				_auto_keys["sum"] = true
				var l: Dictionary = weapons.guns["arms"][0]
				var r: Dictionary = weapons.guns["arms"][1]
				var ok: bool = int(l["left"]) == 216 and int(l["spare"]) == 0 and int(r["left"]) == int(r["mag"]) and int(r["spare"]) == 0
				LogBatch.out("CROSSLOAD TEST %s: left %d in mag / %d spare, right %d in mag / %d spare" % ["PASS" if ok else "FAIL", l["left"], l["spare"], r["left"], r["spare"]])
		"hop":
			a = {"noe": true, "w": 1.0, "jump": mission_t > 13.0 and mission_t < 15.0, "descend": mission_t > 19.0 and mission_t < 20.5, "fire": mission_t > 15.0}
		"ascend":
			a = {"noe": true, "w": 1.0, "jump": mission_t > 2.0}
		"brawl":
			a = {"noe": false, "w": 1.0 if mission_t < 6.0 else 0.0, "boost": mission_t < 6.0, "fire": true}
			weapons.use_pintles = mission_t > 4.0 and mission_t < 8.0
		"bombwatch":
			# Debug: lasers die at once, then hover south of the herd and watch the bombing.
			if mission_t > 0.5 and swarm.lasers_alive() > 0:
				for l in swarm.lasers:
					swarm.hit(l, 999.0, Vector3.ZERO)
			a = {"noe": true, "jump": player.agl < 260.0, "w": 0.0, "turn": 0.0}
			player.vel = player.vel.move_toward(Vector3(0, player.vel.y, 0), 4.0)
		"finale":
			if bombing.active:
				a = {"noe": true, "jump": player.agl < 220.0, "w": 0.3, "turn": 0.0}
				if bombing.eta() <= 0.0:
					a["w"] = 0.0
					player.vel = player.vel.move_toward(Vector3(0, player.vel.y, 0), 3.0)  # hold station to watch
			else:
				a = {"noe": false, "w": 1.0 if mission_t < 5.0 else 0.0, "boost": mission_t < 5.0, "fire": true}
		"standstill":
			a = {"noe": false, "fire": false}
		"lookdown":
			a = {"noe": false}
			player.aim_pitch = deg_to_rad(-40.0)
		"chaff":
			a = {"noe": true, "w": 1.0, "assist": false, "jump": mission_t > 4.0 and mission_t < 7.0}
			if mission_t > 1.0 and Game.chaff.loads > 0:
				Game.chaff.deploy(player)
		"zoom":
			a = {"noe": true, "w": 1.0, "assist": false, "jump": mission_t > 1.0 and mission_t < 4.0}
		"gunrun":
			a = _auto_gunrun()
		"selfdestruct", "sdstay", "bailout":
			a = _auto_last_resort()
		"ram":
			a = _auto_ram()
		"route":
			a = _auto_route()
		"raze":
			a = _auto_raze()
		"shootbld":
			a = _auto_shootbld()
		"longshot":
			a = _auto_longshot()
		"gunfeel":
			a = _auto_gunfeel()
		"apslug":
			a = _auto_apslug()
		"wrecks":
			a = _auto_wrecks()
		"shoottrees":
			a = _auto_shoottrees()
		"treetour":
			a = _auto_treetour()
		"showcase":
			a = _auto_showcase()
		"jumpctl":
			a = _auto_jumpctl()
		"cdrop":
			a = _auto_cdrop()
		"pivot":
			a = _auto_pivot()
		"noeslow":
			a = _auto_noeslow()
		"sidestack":
			a = _auto_sidestack()
		"legsout":
			a = _auto_legsout()
		"bankturn":
			a = _auto_bankturn()
		"aero":
			a = _auto_aero()
		"rollpath":
			a = _auto_rollpath()
		"formation":
			a = _auto_formation()
		"ceilform":
			a = _auto_ceilform()
		"scope":
			a = _auto_scope()
		"noestop":
			# NOE brought to a stop low over the ground: after a moment it drops to the legs.
			a = {"w": 1.0 if mission_t < 2.0 else -1.0}
			if mission_t < 2.0:
				a["noe"] = true
			if mission_t > 2.0 and not _auto_keys.has("ns_log") and not player.noe:
				_auto_keys["ns_log"] = true
				LogBatch.out("NOESTOP %.1f dropped to the legs (drops %d, %d km/h, agl %.1f)" % [mission_t, player.noe_auto_drops, player.speed_kmh(), player.agl])
			if mission_t > 2.0 and int(mission_t * 2.0) != int((mission_t - get_physics_process_delta_time()) * 2.0):
				LogBatch.out("NOESTOP %.1f noe %s grounded %s %d km/h agl %.1f" % [mission_t, player.noe, player.grounded, player.speed_kmh(), player.agl])
		"strafe":
			# Nozzle gimbal check: hover, push right for a few seconds, then forward.
			a = {"noe": false, "d": 1.0 if mission_t > 2.0 and mission_t < 5.0 else 0.0, "w": 1.0 if mission_t > 6.0 else 0.0}
			if mission_t > 0.5 and not player.hover:
				player.set_hover(true)
	player.auto = _gate_boost(a)


## --auto=ceilform (the player report "Weird Laser Ceiling tomfoolery during culling missions", 0.7.9): THE CEILING IN
## FORMATION, forced. With a story sortie on an NOE leg behind an AI commander (a debug scene's "story" preset): NOE; once she
## flies (over 30 m/s) put on your slot, matched, and F locks it; --cf-t s later (default 4) --cf-n Laser-class (default 4) are
## brought --cf-at=ahead,right m (default 2400,600) off the commander along her flight path (story_bring: the nearest awake ones), stood
## still (inert: they see and fire), their group confirmed. Every --cf-every ticks (default 1) a CEILFORM line for you and
## each wingman: feet (world y), over the ground and the sea, the stance and the body top the rules use, the displayed and
## burn ceilings there (feet over the ground, fresh), in sight, seen (over the burn), the shooter with a clear line, the
## charge; yours also the lock's height terms (Formation.y_*). Beams: CEILFORM BEAM lines (the wing's: --wingceillog). The
## lock letting go: a "F: released" line. --cf-wing-alt=<slot>@<m>@<s>: that wingman held that high from then (a side by
## side with you). --cf-shot=<folder>: one screenshot, locked in sight with the ceiling sheet up. --formceil-old: the old
## height rule (Formation._old_ceil), for the before. The forced repro (2026-12-21): a story preset on THE LINE through
## --debug-scenes-file (line_cull, seed 7102 B, from the FARP, invuln, tough), --cf-t=7 --cf-at=400,850 (the lock's tree
## hop into a 23 m sight line).
func _auto_ceilform() -> Dictionary:
	formation.allowed = true
	var a := {"noe": true}
	if mission_t < 2.0:
		return a
	var c = formation.commander()
	var ua := OS.get_cmdline_user_args()
	if not _auto_keys.has("cf_lock") and c != null and c != player and formation._valid(c) and Vector2(c.vel.x, c.vel.z).length() > 30.0:
		_auto_keys["cf_lock"] = mission_t
		var hdg: float = atan2(-c.vel.x, -c.vel.z) if Vector2(c.vel.x, c.vel.z).length() > 5.0 else c.yaw
		player.pos = c.pos + Basis(Vector3.UP, hdg) * formation.slot_spot(c)
		player.pos.y = Terrain.height(player.pos.x, player.pos.z) + maxf(float(c.agl), 8.0)
		player.prev_pos = player.pos
		player.vel = c.vel
		player.yaw = hdg
		player.yaw_target = hdg
		Game.formation_on = true  # (not saved: press() would save the switch if it found it off)
		formation.press()
		LogBatch.out("CEILFORM %.2f F: %s on %s (slot %d, its spot %s)" % [mission_t, "locked" if formation.locked() else "NOT locked", formation.label, player.slot, formation.slot_spot(c).round()])
	var cf_t := 4.0
	var cf_n := 4
	var cf_at := Vector2(2400.0, 600.0)
	var every := 1
	for s in ua:
		if s.begins_with("--cf-t="):
			cf_t = float(s.substr(7))
		elif s.begins_with("--cf-n="):
			cf_n = int(s.substr(7))
		elif s.begins_with("--cf-every="):
			every = maxi(int(s.substr(11)), 1)
		elif s.begins_with("--cf-at="):
			var p2 := s.substr(8).split(",")
			cf_at = Vector2(float(p2[0]), float(p2[1]))
	if _auto_keys.has("cf_lock") and mission_t >= float(_auto_keys["cf_lock"]) + cf_t and not _auto_keys.has("cf_place") and c != null and c != player:
		_auto_keys["cf_place"] = true
		var hdg: float = atan2(-c.vel.x, -c.vel.z) if Vector2(c.vel.x, c.vel.z).length() > 5.0 else c.yaw
		var b := Basis(Vector3.UP, hdg)
		var at: Vector3 = c.pos + b * Vector3(cf_at.y, 0.0, -cf_at.x)
		var placed: Array = []
		for i in cf_n:
			var spot := at + b * Vector3((i % 2) * 40.0 - 20.0, 0.0, floorf(i * 0.5) * 40.0)
			var got: Dictionary = swarm.story_bring("laser", spot, c.pos - spot, placed)
			if got.is_empty():
				break
			placed.append(int(got["id"]))
			swarm.debug_inert(got)
			lasers.confirm_blob(int(Swarm._cur._bl[int(got["id"])]), "reported")
		lasers._place()
		LogBatch.out("CEILFORM %.2f placed %d Laser-class at (%.0f, %.0f) ground %.1f: %.0f m ahead, %.0f m right of %s (sites now %d)" % [mission_t, placed.size(), at.x, at.z, Terrain.height(at.x, at.z), cf_at.x, cf_at.y, formation.label, lasers.sites.size()])
	for s in ua:
		if s.begins_with("--cf-wing-alt="):  # <slot>@<m over the ground>@<s>: that wingman held there from then (Wingman.story_alt: the rule as ever)
			var e := s.substr(14).split("@")
			if e.size() == 3 and mission_t >= float(e[2]) and not _auto_keys.has("cf_walt" + e[0]):
				_auto_keys["cf_walt" + e[0]] = true
				for w in Game.wing:
					if w is Wingman and int(w.slot) == int(e[0]):
						w.story_alt = float(e[1])
						LogBatch.out("CEILFORM %.2f W%s held %.0f m over the ground" % [mission_t, w.callsign, float(e[1])])
	var lk := formation.locked()
	if bool(_auto_keys.get("cf_was", false)) and not lk:
		var g0 := Terrain.height(player.pos.x, player.pos.z)
		LogBatch.out("CEILFORM %.2f F: released (break %d; last look: cap %s, roofs / trees %s over the ground)" % [mission_t, formation.breaks, _cf_h(formation.y_cap, g0), _cf_h(formation.y_obst, g0)])
		_auto_keys["cf_rel_t"] = mission_t
	_auto_keys["cf_was"] = lk
	for s in ua:
		if s.begins_with("--cf-shot-release=") and mission_t >= float(_auto_keys.get("cf_rel_t", INF)) + 0.4 and not _auto_keys.has("cf_shot_rel"):
			# <folder>: the screen once, 0.4 s after the lock let go (its message up): <folder>/release.png
			_auto_keys["cf_shot_rel"] = true
			DirAccess.make_dir_recursive_absolute(s.substr(18))
			get_viewport().get_texture().get_image().save_png(s.substr(18) + "/release.png")
			LogBatch.out("CEILFORM %.2f SHOT released -> %s/release.png" % [mission_t, s.substr(18)])
		if s.begins_with("--cf-shot=") and lk and lasers.level >= 1 and ceil_holo != null and ceil_holo.alpha >= 0.95 and _auto_keys.has("cf_place") and not _auto_keys.has("cf_shot"):
			# <folder>: the screen once, locked and under a Laser-class's sight, the ceiling sheet faded in: <folder>/ceilform.png
			_auto_keys["cf_shot"] = true
			DirAccess.make_dir_recursive_absolute(s.substr(10))
			get_viewport().get_texture().get_image().save_png(s.substr(10) + "/ceilform.png")
			LogBatch.out("CEILFORM %.2f SHOT locked, level %d, margin %.1f m -> %s/ceilform.png" % [mission_t, lasers.level, lasers.margin, s.substr(10)])
	if Engine.get_physics_frames() % every != 0:
		return a
	if lasers._firing and not _auto_keys.has("cf_beam%d" % lasers.shots_fired):
		_auto_keys["cf_beam%d" % lasers.shots_fired] = true
		LogBatch.out("CEILFORM BEAM %.2f at the player: y %.1f agl %.1f, from site %d" % [mission_t, player.pos.y, player.pos.y - Terrain.height(player.pos.x, player.pos.z), lasers.seen_by])
	var sea: float = Terrain.sea_level if Terrain.has_sea() else 0.0
	var ptop := LaserNet.body_top(player.stance)
	var pr: Array = lasers.feet_both(player.pos.x, player.pos.z, ptop)
	var pg := Terrain.height(player.pos.x, player.pos.z)
	var line := "CEILFORM %.2f P%d y %.1f agl %.1f sea %.1f stance %.2f top %.1f | disp %s burn %s in %d site %d | seen %d (net %d) lvl %d insight %d by %d aim %d chg %.2f masked %d" % [
		mission_t, player.slot, player.pos.y, player.pos.y - pg, player.pos.y - sea, player.stance, ptop,
		_cf_h(float(pr[0]), pg), _cf_h(float(pr[3]), pg), 1 if bool(pr[2]) else 0, int(pr[4]),
		1 if player.pos.y > float(pr[3]) and int(pr[4]) >= 0 else 0, 1 if lasers.burn_margin < 0.0 else 0, lasers.level, 1 if lasers.in_sight else 0,
		lasers.seen_by, lasers._aim_id, lasers.charge, 1 if lasers.masked else 0]
	if formation.locked():
		line += " | form own %s cap %s lead %s obst %s want %s err %.0f" % [_cf_h(formation.y_own, pg), _cf_h(formation.y_cap, pg), _cf_h(formation.y_lead, pg), _cf_h(formation.y_obst, pg),
			_cf_h(float(player.formation.get("y", NAN)), pg), formation.slot_err]
	LogBatch.out(line)
	for w in Game.wing:
		if not (w is Wingman) or not w.alive:
			continue
		var wt := LaserNet.body_top(w.model.stance)
		var wr: Array = lasers.feet_both(w.pos.x, w.pos.z, wt)
		var wg := Terrain.height(w.pos.x, w.pos.z)
		LogBatch.out("CEILFORM %.2f W%s y %.1f agl %.1f sea %.1f stance %.2f top %.1f | disp %s burn %s in %d site %d | seen %d (own %d: burn %s) hold %d exp %.2f noe %d dist %.0f" % [
			mission_t, w.callsign, w.pos.y, w.pos.y - wg, w.pos.y - sea, w.model.stance, wt,
			_cf_h(float(wr[0]), wg), _cf_h(float(wr[3]), wg), 1 if bool(wr[2]) else 0, int(wr[4]),
			1 if w.pos.y > float(wr[3]) and int(wr[4]) >= 0 else 0, 1 if int(w._ceil_res[4]) >= 0 and w.pos.y > float(w._ceil_res[3]) else 0, _cf_h(float(w._ceil_res[3]), wg),
			w._hold_by, w._expose_t, 1 if w.noe else 0, Vector2(w.pos.x - player.pos.x, w.pos.z - player.pos.z).length()])
	return a


func _cf_h(y: float, g: float) -> String:
	return "inf" if is_inf(y) else ("nan" if is_nan(y) else "%.1f" % (y - g))


## --auto=formation (with --mission=story_01 --beat=patrol2: the flight cruising NOE): where the
## beat put it (or, --fm-far, at 2 s well off its slot: 250 m left, 450 m behind the commander,
## at her speed), hands off; F at 3 s locks on the COMMANDER and flies into its slot (04:
## the tail of the box) smoothly (FORMSLOT lines: the slot error once a second). At 16 s a held
## W (1 s) breaks it; at 22.5 s it's put back near the slot, matched, hands off: the 60 s
## cooldown keeps it from re-locking by itself. At 26 s F (W still held) rejoins at once; the W
## let go and held again from 30 s breaks it; 34 s F with the commander 2 km off switches the
## feature off; 36 s F on. 38 s put back near the slot, 39 s F locks; 50 s the commander is
## killed (the lock lets go, no other lead is taken); 52 s F: only the link-down note.
func _auto_formation() -> Dictionary:
	if mission_t < 2.0:
		return {"noe": true}
	if not _auto_keys.has("fm_place"):
		_auto_keys["fm_place"] = true
		var best = formation.commander()
		if best != null and best != player and (_auto_keys.has("fm_place2") or "--fm-far" in OS.get_cmdline_user_args()):
			var hdg: float = atan2(-best.vel.x, -best.vel.z) if Vector2(best.vel.x, best.vel.z).length() > 5.0 else best.yaw
			var b := Basis(Vector3.UP, hdg)
			var near := _auto_keys.has("fm_place2")
			var off: Vector3 = (formation.slot_spot(best) + Vector3(30.0, 4.0, 20.0)) if near else Vector3(-250.0, 15.0, 450.0)
			player.pos = best.pos + b * off
			player.pos.y = maxf(player.pos.y, Terrain.height(player.pos.x, player.pos.z) + 10.0)
			player.prev_pos = player.pos
			player.vel = best.vel
			player.yaw = hdg
			player.yaw_target = hdg
			LogBatch.out("FORMATION %.1f placed %s off %s (%.0f km/h), slot %s" % [mission_t, off.round(), hud.callsign(int(best.slot)), best.vel.length() * 3.6, formation.slot_spot(best).round()])
	var a := {}
	if mission_t >= 3.0 and not _auto_keys.has("fm_f0"):
		_auto_keys["fm_f0"] = true
		if not formation.locked():  # (already locked by itself: leave it)
			formation.press()
		LogBatch.out("FORMATION %.1f F pressed (far): %s" % [mission_t, "locked" if formation.locked() else "not locked"])
	if mission_t >= 16.0 and mission_t < 17.0:
		a["w"] = 1.0  # a sustained input: breaks it
	if mission_t >= 25.5 and mission_t < 27.0:
		a["w"] = 1.0  # held through the F press: ignored until let go
	if mission_t >= 30.0 and mission_t < 31.0:
		a["w"] = 1.0  # held again: breaks it
	if mission_t >= 26.0 and not _auto_keys.has("fm_f1"):
		_auto_keys["fm_f1"] = true
		formation.press()
		LogBatch.out("FORMATION %.1f F pressed: %s" % [mission_t, "locked" if formation.locked() else "not locked"])
	if mission_t >= 33.5 and not _auto_keys.has("fm_away"):
		_auto_keys["fm_away"] = true
		player.pos += player.flat_right() * 2000.0
		player.prev_pos = player.pos
	if mission_t >= 34.0 and not _auto_keys.has("fm_f2"):
		_auto_keys["fm_f2"] = true
		formation.press()
		LogBatch.out("FORMATION %.1f F pressed alone: feature %s" % [mission_t, "on" if Game.formation_on else "off"])
	if mission_t >= 36.0 and not _auto_keys.has("fm_f3"):
		_auto_keys["fm_f3"] = true
		formation.press()
		LogBatch.out("FORMATION %.1f F pressed alone: feature %s" % [mission_t, "on" if Game.formation_on else "off"])
	if mission_t >= 22.5 and not _auto_keys.has("fm_place2"):
		_auto_keys["fm_place2"] = true
		_auto_keys.erase("fm_place")  # (put back near the slot, matched, next step)
	if mission_t >= 38.0 and not _auto_keys.has("fm_place3"):
		_auto_keys["fm_place3"] = true
		_auto_keys.erase("fm_place")
	if mission_t >= 39.0 and not _auto_keys.has("fm_f4"):
		_auto_keys["fm_f4"] = true
		formation.press()
		LogBatch.out("FORMATION %.1f F pressed: %s" % [mission_t, "locked" if formation.locked() else "not locked"])
	if mission_t >= 50.0 and not _auto_keys.has("fm_kill"):
		_auto_keys["fm_kill"] = true
		var c = formation.commander()
		if c is Wingman:
			c._die("TEST")
			LogBatch.out("FORMATION %.1f commander %s killed: link %s" % [mission_t, hud.callsign(int(c.slot)), "up" if formation.has_command_link() else "down"])
	if mission_t >= 52.0 and not _auto_keys.has("fm_f5"):
		_auto_keys["fm_f5"] = true
		var was := Game.formation_on
		formation.press()
		LogBatch.out("FORMATION %.1f F pressed, link down: %s, feature %s (was %s)" % [mission_t, "locked" if formation.locked() else "not locked", "on" if Game.formation_on else "off", "on" if was else "off"])
	if int(mission_t * 2.0) != int((mission_t - get_physics_process_delta_time()) * 2.0):
		var ld = formation.leader
		LogBatch.out("FORMATION %.1f locked %s  %d km/h  agl %.0f  gap %s  slot err %s" % [mission_t, formation.label if ld != null else "-", player.speed_kmh(), player.agl,
			"%.0f m" % player.pos.distance_to(ld.pos) if ld != null else "-", "%.1f m" % formation.slot_err if ld != null else "-"])
	return a


## --auto=scope: NOE cruise with the optics: x5 at 6 s, x10 at 9, x20 at 12, off at 15; at 17 a
## story-style force() onto the nearest BETA (x10, 4 s); --prof compares 0-6 s (off) with 6-15 s.
func _auto_scope() -> Dictionary:
	for k in [6.0, 9.0, 12.0, 15.0]:
		if mission_t >= k and not _auto_keys.has("zs%d" % int(k)):
			_auto_keys["zs%d" % int(k)] = true
			zoom.cycle()
	if mission_t >= 17.0 and not _auto_keys.has("zforce"):
		_auto_keys["zforce"] = true
		var tgt = lasers.sites[0] if not lasers.sites.is_empty() else player.pos + player.flat_forward() * 3000.0
		zoom.force(tgt, 10.0, 4.0, "HOTARU-1")
	player.aim_pitch = deg_to_rad(0.5)
	return {"noe": true, "w": 1.0}


## --auto=gunrun: the gun stream at rest and at speed (tracer look and velocity inheritance).
## 0-3 s on the legs firing; 3 s NOE, boost held 4-14 s; firing again 6-20 s: straight, a
## left turn 8-10.5, straight, a right turn 11.5-14; the x5 optics on at 15 with a gentle turn.
## Add --chase / --sidecam to watch from outside.
func _auto_gunrun() -> Dictionary:
	if mission_t >= 15.0 and not _auto_keys.has("gz"):
		_auto_keys["gz"] = true
		zoom.cycle()
	var t := mission_t
	var a := {"noe": t > 3.0, "w": 1.0 if t > 3.0 else 0.0, "boost": t > 4.0 and t < 14.0}
	a["fire"] = t > 0.5 and t < 3.0 or t > 6.0 and t < 20.0
	a["turn"] = 0.6 if t > 8.0 and t < 10.5 else (-0.6 if t > 11.5 and t < 14.0 else (0.3 if t > 16.0 else 0.0))
	player.aim_pitch = deg_to_rad(-6.0 if t < 3.0 else -1.5)
	return a


func _auto_ram() -> Dictionary:
	var kind := "pole"
	var kmh := 30.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ram="):
			var v := arg.substr(6).split(",")
			kind = v[0]
			if v.size() > 1:
				kmh = float(v[1])
	var fast := kmh > 150.0
	if _ram_id < 0:
		if mission_t < 0.3:
			return {"noe": fast}
		_ram_id = _ram_pick(kind)
		var c: Vector3 = props.tree_solids[_ram_id].get_center()
		var back := 420.0 if fast else 45.0
		var z0 := c.z + back
		var start := Vector3(Terrain.road_x(z0), 0, z0)
		_ram_dir = Vector3(c.x - start.x, 0, c.z - start.z).normalized()
		start = Vector3(c.x, 0, c.z) - _ram_dir * back
		player.pos = Vector3(start.x, Terrain.height(start.x, start.z) + (7.0 if fast else 0.0), start.z)
		player.prev_pos = player.pos
		player.yaw = atan2(-_ram_dir.x, -_ram_dir.z)
		player.yaw_target = player.yaw
		player.set_noe(fast)
		player.grounded = not fast
		_ram_v = kmh / 3.6
		player.vel = _ram_dir * _ram_v
		LogBatch.out("RAM %s #%d (size %.2f, %.1f m tall) from %.0f m at %.0f km/h" % [kind, _ram_id, props.prop_size[_ram_id],
			props.tree_solids[_ram_id].size.y, back, kmh])
	var a := {"noe": fast, "w": 1.0 if fast else 0.0, "boost": fast, "turn": 0.0}
	if not props.is_broken(_ram_id) or not fast:  # (walking, it walks on through)
		player.vel.x = _ram_dir.x * _ram_v  # dead straight at it, at exactly that speed
		player.vel.z = _ram_dir.z * _ram_v
	return a


func _auto_route() -> Dictionary:
	if _route_alt < 0.0:
		_route_alt = 40.0
		var names := "pad,minamida,alpha,kamiyama,bravo,nakamura,charlie,ishida"
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--route="):
				names = arg.substr(8)
			elif arg.begins_with("--alt="):
				_route_alt = float(arg.substr(6))
		for n in names.split(","):
			if ":" in n:  # (a raw x:z: e.g. into a section of LASERJAGD's broad front, the stray test)
				_route.append(Vector3(float(n.get_slice(":", 0)), 0.0, float(n.get_slice(":", 1))))
				continue
			var pt := Terrain.point(n)
			if not pt.is_empty():
				_route.append(Vector3(float(pt["x"]), 0.0, float(pt["z"])))
		LogBatch.out("ROUTE %s at %.0f m: %d points" % [names, _route_alt, _route.size()])
	if _route.is_empty():
		return {"noe": true}
	var tgt: Vector3 = _route[0]
	var to := Vector3(tgt.x - player.pos.x, 0, tgt.z - player.pos.z)
	if to.length() < 300.0 and _route.size() > 1:
		_route.pop_front()
		LogBatch.out("ROUTE reached, next %s  t=%.1f" % [str(_route[0].round()), mission_t])
	var a := {"noe": true, "w": 1.0, "assist": true}
	a["boost"] = to.length() > 2500.0 and player.heat < 80.0
	a["jump"] = player.agl < _route_alt
	a["descend"] = player.agl > _route_alt + 40.0
	if _route.size() == 1 and to.length() < 600.0:
		to = to.rotated(Vector3.UP, 1.2)  # circle the last point
	a["turn"] = clampf(wrapf(atan2(-to.x, -to.z) - player.yaw, -PI, PI), -0.6, 0.6)
	return a


func _auto_raze() -> Dictionary:
	if _raze_v <= 0.0:
		if mission_t < 0.3:
			return {"noe": true}
		var vid := "kamiyama"
		var kmh := 250.0
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--village="):
				vid = arg.substr(10)
			elif arg.begins_with("--razekmh="):
				kmh = float(arg.substr(10))
		var v := Terrain.point(vid)
		var c := Vector3(float(v.get("x", 0.0)), 0, float(v.get("z", 0.0)))
		# Aim along the line with the most houses on it: past the densest building near the centre.
		var best := c
		var bd := INF
		for id in props.tree_solids.size():
			if props.is_building(id) and int(props.prop_kind[id]) <= Props.KIND_HOUSE2:
				var bc: Vector3 = props.tree_solids[id].get_center()
				var d := Vector2(bc.x - c.x, bc.z - c.z).length()
				if d < bd:
					bd = d
					best = bc
		var road_dir := Vector3(Terrain.road_x(c.z - 1.0) - Terrain.road_x(c.z + 1.0), 0, -2.0).normalized()
		_raze_dir = road_dir.rotated(Vector3.UP, 0.35)
		var start := Vector3(best.x, 0, best.z) - _raze_dir * 600.0
		player.pos = Vector3(start.x, Terrain.height(start.x, start.z) + 3.0, start.z)
		player.prev_pos = player.pos
		player.yaw = atan2(-_raze_dir.x, -_raze_dir.z)
		player.yaw_target = player.yaw
		player.set_noe(true)
		_raze_v = kmh / 3.6
		player.vel = _raze_dir * _raze_v
		LogBatch.out("RAZE %s at %.0f km/h from %s" % [vid, kmh, str(player.pos.round())])
	player.vel.x = _raze_dir.x * _raze_v
	player.vel.z = _raze_dir.z * _raze_v
	return {"noe": true, "w": 1.0, "assist": false, "descend": player.agl > 3.0, "turn": 0.0}


func _auto_longshot() -> Dictionary:
	if mission_t < 0.3:
		return {"noe": false}
	var rng := 1200.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--range="):
			rng = float(arg.substr(8))
	if _ls_blob < 0:
		var most := 0
		for i in swarm.blobs.size():
			var b: Dictionary = swarm.blobs[i]
			if not b.get("asleep", false) and b["creatures"].size() > most:
				most = b["creatures"].size()
				_ls_blob = i
		if _ls_blob < 0:
			return {"noe": false}
	var b: Dictionary = swarm.blobs[_ls_blob]
	var bp: Vector3 = b["pos"]
	var away := Vector3(player.pos.x - bp.x, 0, player.pos.z - bp.z).normalized()
	var edge := minf(float(b["rx"]), float(b["rz"])) * 0.6
	var aim := bp + away * edge  # well inside the near edge of the mass
	var flat := Vector2(player.pos.x - aim.x, player.pos.z - aim.z).length()
	if flat < rng - 250.0 or flat > rng + 600.0:
		var side := Vector3(-away.z, 0, away.x) * 60.0 * Net.my_slot
		var at := aim + away * rng + side
		player.pos = Vector3(at.x, Terrain.height(at.x, at.z), at.z)
		player.prev_pos = player.pos
		player.set_noe(false)
		player.vel = Vector3.ZERO
		player.grounded = true
		LogBatch.out("LONGSHOT stand-off %.0f m from the mass (blob %d, %d creatures), t=%.1f" % [rng, _ls_blob, b["creatures"].size(), mission_t])
	aim.y = Terrain.height(aim.x, aim.z) + 1.5
	var d: Vector3 = aim - (player.pos + Vector3(0, 13.0, 0))
	var L := Vector2(d.x, d.z).length()
	var tof := L / Weapons.BULLET_SPEED
	var drop := atan(0.5 * 9.8 * tof * tof / maxf(L, 1.0))
	player.aim_pitch = clampf(atan2(d.y, L) + drop + deg_to_rad(0.15 * sin(mission_t * 1.3)), deg_to_rad(-40), deg_to_rad(30))
	weapons.use_pintles = fmod(mission_t, 12.0) > 8.0
	if mission_t > 14.0 and not _auto_keys.has("lszoom"):
		_auto_keys["lszoom"] = true  # the optics at x10 from here on (screenshots of the hits landing)
		zoom.cycle()
		zoom.cycle()
	if mission_t - _ls_log > 2.0:
		_ls_log = mission_t
		var by_slot := ""
		for s in Game.stats:
			by_slot += " %s:%d" % [s, int(Game.stats[s].get("kills", 0))]
		LogBatch.out("LONGSHOT t=%.1f range %.0f m  my kills %d hits %d  mass kills %d  (kills by slot%s; predicted %d confirmed %d)" % [mission_t, L,
			int(Game.stats.get(Net.my_slot, {}).get("kills", 0)), int(Game.stats.get(Net.my_slot, {}).get("hits", 0)), swarm.mass_kills, by_slot,
			swarm.predicted, swarm.confirmed])
	var want := atan2(-d.x, -d.z) + deg_to_rad(4.0) * sin(mission_t * 0.5)
	return {"noe": false, "fire": mission_t > 1.5, "turn": clampf(wrapf(want - player.yaw, -PI, PI) * 2.0, -0.6, 0.6)}


## --auto=gunfeel [--gf-view=chase] [--gf-alt] (with a GUN RANGE debug scene): the guns' feel and sound
## on a script, for before/after clips (13 s). 1-3 s single taps of the left Type 87, 3.2-6.5 both held,
## let go (the tail), 7.3-10.8 the pylons alone (the hand guns on SAFE), 10.8-12.3 everything, let go.
## --gf-alt: the Type 87s' 120 mm slug instead, a round every 2.5 s, the hands in turn (--gf-seq=destroyer,warrior,..:
## the kind each shot goes at; the 120MM: SLUG RANGE with --slug-notest). Aims at the nearest held BETA of the
## kind each phase wants (taps Soldier-class, bursts Tank-class, pylons Grappler-class), else 150 m ahead.
func _auto_gunfeel() -> Dictionary:
	var args := OS.get_cmdline_user_args()
	if "--gf-view=chase" in args and not chase and mission_t > 0.3:
		_toggle_chase()
	var t := mission_t
	var alt := "--gf-alt" in args
	var want_kind := "warrior" if t < 3.1 else ("tank" if t < 7.0 or t > 10.8 else "grappler")
	for ga in args:  # (--gf-pylons=<kind>: the pylons' phase at that kind instead, e.g. warrior: the Soldier-class at 90 m, close)
		if ga.begins_with("--gf-pylons=") and t > 7.0 and t < 10.8:
			want_kind = ga.substr(12)
		if ga.begins_with("--gf-seq=") and alt:  # (--gf-seq=destroyer,tank,...: the 120 mm's targets, a kind a 2.5 s shot)
			var seq := ga.substr(9).split(",")
			want_kind = seq[clampi(int((t - 1.0) / 2.5), 0, seq.size() - 1)]
	var aim := Vector3.INF
	var best := INF
	if swarm:
		for pass_kind in [want_kind, ""]:
			for b in swarm.blobs:
				if b.get("asleep", false):
					continue
				for c in b["creatures"]:
					if not Swarm.balive(c) or (pass_kind != "" and String(Swarm.bkind(c)) != pass_kind):
						continue
					var cp: Vector3 = Swarm.bpos(c)
					var dd := Vector2(cp.x - player.pos.x, cp.z - player.pos.z).length()
					if dd < best and dd < 450.0:
						best = dd
						aim = cp + Vector3(0, 7.0 if String(Swarm.bkind(c)) == "grappler" else (9.0 if String(Swarm.bkind(c)) == "destroyer" else 2.0), 0)
			if aim.is_finite():
				break
	if not aim.is_finite():
		aim = player.pos + player.basis() * Vector3(0, 0, -150.0)
		aim.y = Terrain.height(aim.x, aim.z) + 1.0
	var d: Vector3 = aim - (player.pos + Vector3(0, 13.0, 0))
	var L := Vector2(d.x, d.z).length()
	player.aim_pitch = clampf(atan2(d.y, L), deg_to_rad(-40), deg_to_rad(30))
	var want := atan2(-d.x, -d.z)
	var a := {"noe": false, "fire": false, "turn": clampf(wrapf(want - player.yaw, -PI, PI) * 4.0, -1.0, 1.0)}  # (no fire_l / fire_r key unless pulsed: they'd hide "fire")
	if alt:
		if t > 0.8 and not _auto_keys.has("gfalt"):
			_auto_keys["gfalt"] = true
			weapons.toggle_alt()
		# (the slug's breech: 0.8 a second; a shot every 2.5 s, the hands in turn, aimed by then)
		var ph := fmod(t - 1.0, 2.5)
		var left := int((t - 1.0) / 2.5) % 2 == 0
		a["fire_l"] = t > 2.5 and t < 12.6 and ph > 2.0 and ph < 2.1 and left
		a["fire_r"] = t > 2.5 and t < 12.6 and ph > 2.0 and ph < 2.1 and not left
		return a
	weapons.use_pintles = t > 6.6 and t < 12.4
	weapons.safe["arms"] = t > 6.6 and t < 10.8
	if t > 1.0 and t < 3.0:
		a["fire_l"] = fmod(t - 1.0, 0.5) < 0.05
		a["fire_r"] = false
	elif t > 3.2 and t < 6.5:
		a["fire"] = true
	elif t > 7.3 and t < 12.3:
		a["fire"] = true
	if int(t * 2.0) != int((t - get_physics_process_delta_time()) * 2.0) and "--gunlog" in args:
		LogBatch.out("GUNFEEL t=%.1f target %s at %.0f m, pylons %s, kills %d hits %d shots %d" % [t, want_kind, L, weapons.use_pintles,
			int(Game.stats.get(Net.my_slot, {}).get("kills", 0)), int(Game.stats.get(Net.my_slot, {}).get("hits", 0)), int(Game.stats.get(Net.my_slot, {}).get("shots", 0))])
	return a


func _auto_apslug() -> Dictionary:
	if mission_t < 0.3:
		return {"noe": false}
	if _ls_blob < 0:
		var rng := 260.0
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--range="):
				rng = float(arg.substr(8))
		var most := 0
		for i in swarm.blobs.size():
			var b: Dictionary = swarm.blobs[i]
			if not b.get("asleep", false) and b["creatures"].size() > most:
				most = b["creatures"].size()
				_ls_blob = i
		if _ls_blob < 0:
			return {"noe": false}
		var b: Dictionary = swarm.blobs[_ls_blob]
		var bp: Vector3 = b["pos"]
		var away := Vector3(player.pos.x - bp.x, 0, player.pos.z - bp.z).normalized()
		var at := bp + away * (minf(float(b["rx"]), float(b["rz"])) * 0.6 + rng)
		player.pos = Vector3(at.x, Terrain.height(at.x, at.z), at.z)
		player.prev_pos = player.pos
		player.set_noe(false)
		player.vel = Vector3.ZERO
		player.grounded = true
		_ap_yaw = atan2(away.x, away.z)
		player.yaw = _ap_yaw
		player.yaw_target = _ap_yaw
		weapons.safe["arms"] = true  # the cannons only
		LogBatch.out("APTEST stand-off %.0f m off blob %d (%d creatures)" % [rng, _ls_blob, b["creatures"].size()])
	weapons.use_pintles = true
	var eye := player.origin() + player.basis() * Vector3(0, lerpf(15.0, 6.5, player.stance), 0)
	var cands := swarm.near(player.pos, 520.0)
	if mission_t - _ap_bal > 6.0 and cands.size() > 10:
		_ap_bal = mission_t
		_ap_balance(eye, cands)
	if mission_t - _ap_pick > 0.45 and not cands.is_empty():
		_ap_pick = mission_t
		var best: Dictionary = {}
		var bn := -1
		var aimrand := "--aimrand" in OS.get_cmdline_user_args()
		for k in mini(cands.size(), 60):
			var c: Dictionary = cands[randi() % cands.size()]
			var tp: Vector3 = Swarm.bpos(c) + Vector3(0, float(Swarm.KINDS[Swarm.bkind(c)]["h"]) * 0.5, 0)
			var n := 0 if aimrand else int(weapons.ap_dry_run(eye, (tp - eye).normalized())[1])
			if n > bn:
				bn = n
				best = c
		if not best.is_empty():
			var tp: Vector3 = Swarm.bpos(best) + Vector3(0, float(Swarm.KINDS[Swarm.bkind(best)]["h"]) * 0.5, 0)
			if _ap_tp == Vector3.ZERO or _ap_tp.distance_to(tp) > 60.0 or int(mission_t / 4.0) != int((mission_t - 0.45) / 4.0):
				_ap_tp = tp  # (the camera moves only now and then)
			var d := tp - eye
			_ap_yaw = atan2(-d.x, -d.z)
			player.yaw = _ap_yaw
			player.yaw_target = _ap_yaw
			var L := Vector2(d.x, d.z).length()
			var tof := L / Weapons.BULLET_SPEED
			player.aim_pitch = clampf(atan2(d.y, L) + atan(0.5 * 9.8 * tof * tof / maxf(L, 1.0)), deg_to_rad(-40), deg_to_rad(30))
	if int(mission_t * 60.0) % 180 == 0:
		LogBatch.out("APTEST t=%.1f slugs %d, BETA hit %d (went through %d), killed %d; my kills %d, pintle rounds left %d/%d" % [mission_t,
			weapons.ap_stats["slugs"], weapons.ap_stats["hits"], weapons.ap_stats["through"], weapons.ap_stats["kills"],
			int(Game.stats.get(Net.my_slot, {}).get("kills", 0)), int(weapons.guns["pintles"][0]["left"]), int(weapons.guns["pintles"][1]["left"])])
	return {"noe": false, "fire": mission_t > 3.0, "turn": 0.0}


## The dry-run balance: the slug against the old HE shell on the BETA as they stand now.
func _ap_balance(eye: Vector3, cands: Array) -> void:
	var sums := {"rand": [0, 0, 0, 0], "col": [0, 0, 0, 0]}
	var kinds := {}
	for c in cands:
		kinds[Swarm.bkind(c)] = int(kinds.get(Swarm.bkind(c), 0)) + 1
	for k in 300:
		var c: Dictionary = cands[randi() % cands.size()]
		var tp: Vector3 = Swarm.bpos(c) + Vector3(0, float(Swarm.KINDS[Swarm.bkind(c)]["h"]) * 0.5, 0)
		var dir := ((tp - eye).normalized() + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.004).normalized()
		var r: Array = weapons.ap_dry_run(eye, dir)
		var s: Array = sums["rand"]
		s[0] += r[0]
		s[1] += r[1]
		s[2] += r[2]
		s[3] += 1
	# Lined up: the best of 20 tries each time (what a pilot taking a moment to line up gets).
	for k in 60:
		var best: Array = [0, 0, 0]
		for j in 20:
			var c: Dictionary = cands[randi() % cands.size()]
			var tp: Vector3 = Swarm.bpos(c) + Vector3(0, float(Swarm.KINDS[Swarm.bkind(c)]["h"]) * 0.5, 0)
			var r: Array = weapons.ap_dry_run(eye, (tp - eye).normalized())
			if int(r[1]) > int(best[1]):
				best = r
		var s: Array = sums["col"]
		s[0] += best[0]
		s[1] += best[1]
		s[2] += best[2]
		s[3] += 1
	for key in sums:
		var s: Array = sums[key]
		LogBatch.out("APBAL %s (%d shots, %d BETA in reach %s): kills/shell slug %.2f (BETA hit %.2f) vs old HE burst %.2f" % [
			"aimed at random BETA" if key == "rand" else "lined up (best of 20)", s[3], cands.size(), str(kinds),
			float(s[0]) / s[3], float(s[1]) / s[3], float(s[2]) / s[3]])


func _auto_shootbld() -> Dictionary:
	if mission_t < 0.3:
		return {"noe": false}
	if _sb_id < 0 or props.is_broken(_sb_id):
		var vid := "kamiyama"
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--village="):
				vid = arg.substr(10)
		var v := Terrain.point(vid)
		var c := Vector3(float(v.get("x", 0.0)), 0, float(v.get("z", 0.0)))
		var first := _sb_id < 0
		var bd := INF
		_sb_id = -1
		for id in props.tree_solids.size():
			if props.is_building(id) and not props.is_broken(id) and int(props.prop_kind[id]) <= Props.KIND_KURA:
				var bc: Vector3 = props.tree_solids[id].get_center()
				var d := Vector2(bc.x - c.x, bc.z - c.z).length() if first else bc.distance_to(player.pos)
				if d < bd:
					bd = d
					_sb_id = id
		if _sb_id < 0:
			return {"noe": false}
		var bc: Vector3 = props.tree_solids[_sb_id].get_center()
		if first:
			var from := Vector3(bc.x, 0, bc.z) + Vector3(0.6, 0, 0.8).normalized() * 140.0
			player.pos = Vector3(from.x, Terrain.height(from.x, from.z), from.z)
			player.prev_pos = player.pos
			player.set_noe(false)
			player.vel = Vector3.ZERO
			player.grounded = true
		LogBatch.out("SHOOTBLD target #%d (%s) at %.0f m, t=%.1f" % [_sb_id, Props.BUILDING[int(props.prop_kind[_sb_id])][2], bc.distance_to(player.pos), mission_t])
	var tc: Vector3 = props.tree_solids[_sb_id].get_center()
	var d: Vector3 = tc - (player.pos + Vector3(0, 13.0, 0))
	player.aim_pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), deg_to_rad(-40), deg_to_rad(30))
	weapons.use_pintles = fmod(mission_t, 10.0) > 6.0
	return {"noe": false, "fire": mission_t > 1.0, "turn": clampf(wrapf(atan2(-d.x, -d.z) - player.yaw, -PI, PI), -0.6, 0.6)}


func _auto_wrecks() -> Dictionary:
	var slot := int((mission_t - 0.5) / 4.0)
	if mission_t < 0.5 or slot > Props.KIND_HALL - Props.KIND_FIRST_BUILDING:
		return {"noe": false}
	if slot != _wk_slot:
		_wk_slot = slot
		var kind := Props.KIND_FIRST_BUILDING + slot
		var vid := "kamiyama"
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--village="):
				vid = arg.substr(10)
		var v := Terrain.point(vid)
		var c := Vector3(float(v.get("x", 0.0)), 0, float(v.get("z", 0.0)))
		var best := -1
		var bd := INF
		for id in props.tree_solids.size():
			if int(props.prop_kind[id]) == kind and not props.is_broken(id):
				var bc: Vector3 = props.tree_solids[id].get_center()
				var d := Vector2(bc.x - c.x, bc.z - c.z).length()
				if d < bd:
					bd = d
					best = id
		if best < 0:
			return {"noe": false}
		var box: AABB = props.tree_solids[best]
		var bc := box.get_center()
		var span := maxf(box.size.x, box.size.z)
		var back := Vector3(0.6, 0, 0.8).normalized()
		var dist := clampf(span * 2.2, 34.0, 80.0)
		var from := Vector3(bc.x, 0, bc.z) + back * dist
		player.pos = Vector3(from.x, Terrain.height(from.x, from.z), from.z)
		player.prev_pos = player.pos
		player.set_noe(false)
		player.vel = Vector3.ZERO
		player.grounded = true
		player.yaw = atan2(back.x, back.z)
		player.yaw_target = player.yaw
		var d := Vector3(bc.x, box.position.y + 1.0, bc.z) - (player.pos + Vector3(0, 15.0, 0))
		player.aim_pitch = atan2(d.y, Vector2(d.x, d.z).length())
		var across := back.rotated(Vector3.UP, PI * 0.5)
		var n := 0
		for id in props.tree_solids.size():
			if n >= 3:
				break
			if int(props.prop_kind[id]) == kind and not props.is_broken(id) and (id == best or props.tree_solids[id].get_center().distance_to(bc) < 70.0):
				props.break_prop(id, across, 30.0)
				n += 1
		LogBatch.out("WRECKS %s: #%d and %d more (variant %d) at %.0f m" % [Props.BUILDING[kind][2], best, n - 1, Props._variant(best), dist])
	return {"noe": false}


func _auto_shoottrees() -> Dictionary:
	if mission_t < 0.3:
		return {"noe": false}
	if _st_aim == Vector3.ZERO:
		var best := -1
		var best_n := 0
		var p0 := player.pos
		for id in props.tree_solids.size():
			if props.prop_kind[id] > Props.KIND_LEAFY or id % 7 != 0:
				continue
			var c: Vector3 = props.tree_solids[id].get_center()
			if Vector2(c.x - p0.x, c.z - p0.z).length() > 4000.0:
				continue
			var n := props.hits(Vector3(c.x, c.y - 50.0, c.z), 26.0, 120.0).size()
			if n > best_n:
				best_n = n
				best = id
		if best < 0:
			return {"noe": false}
		_st_aim = props.tree_solids[best].get_center()
		var back := Vector3(_st_aim.x - p0.x, 0, _st_aim.z - p0.z).normalized()
		var from := Vector3(_st_aim.x, 0, _st_aim.z) - back * 110.0
		player.pos = Vector3(from.x, Terrain.height(from.x, from.z), from.z)
		player.prev_pos = player.pos
		player.set_noe(false)
		player.vel = Vector3.ZERO
		player.grounded = true
		_st_yaw = atan2(-back.x, -back.z)
		player.yaw = _st_yaw
		player.yaw_target = _st_yaw
		LogBatch.out("SHOOTTREES at #%d (%d around it) %s from %s" % [best, best_n, str(_st_aim), str(player.pos.round())])
	var sweep := sin(mission_t * 0.5) * 0.08
	var d := _st_aim - (player.pos + Vector3(0, 15.0, 0))
	player.aim_pitch = atan2(d.y - 3.0, Vector2(d.x, d.z).length())
	weapons.use_pintles = mission_t > 9.0
	if int(mission_t) != int(mission_t - get_physics_process_delta_time()) and int(mission_t) % 3 == 0:
		var down := 0
		for id in props.tree_solids.size():
			if props.broken[id] != 0 and props.prop_kind[id] <= Props.KIND_LEAFY:
				down += 1
		LogBatch.out("TREES down %d at t=%.0f" % [down, mission_t])
	return {"noe": false, "fire": mission_t > 1.0, "turn": clampf(wrapf(_st_yaw + sweep - player.yaw, -PI, PI), -0.6, 0.6)}


func _auto_treetour() -> Dictionary:
	if mission_t < 0.3:
		return {"noe": true}
	if _tt_c == Vector3.INF:
		var best := Vector2i.ZERO
		var bn := 0
		for k in props._tree_grid:
			if absf(k.x * 100.0) > 12000.0 or absf(k.y * 100.0) > 12000.0 or (k.x + k.y) % 3 != 0:
				continue
			var n := 0  # trees in the 7 x 7 cells round it: a big forest, not one thick clump
			for oz in range(-3, 4):
				for ox in range(-3, 4):
					n += props._tree_grid.get(k + Vector2i(ox, oz), []).size()
			if n > bn:
				bn = n
				best = k
		_tt_c = Vector3(best.x * 100.0 + 50.0, 0, best.y * 100.0 + 50.0)
		_tt_c.y = Terrain.height(_tt_c.x, _tt_c.z)
		# Run along the slope (across the fall line), so the flight stays over the trees.
		var nrm := Terrain.normal(_tt_c.x, _tt_c.z)
		_tt_dir = Vector3(-nrm.z, 0, nrm.x).normalized() if Vector2(nrm.x, nrm.z).length() > 0.05 else Vector3(1, 0, 0)
		LogBatch.out("TREETOUR at %s (%d trees in the cell), heading %s" % [str(_tt_c.round()), bn, str(_tt_dir)])
	var a := {"noe": true, "w": 0.0, "assist": false, "turn": 0.0}
	if mission_t < 12.0:
		var p := _tt_c + _tt_dir * (mission_t - 6.0) * 70.0
		player.pos = Vector3(p.x, Terrain.height(p.x, p.z) + 25.0, p.z)
		player.prev_pos = player.pos - _tt_dir * 70.0 / 60.0
		player.vel = _tt_dir * 70.0
		player.yaw = atan2(-_tt_dir.x, -_tt_dir.z)
		player.yaw_target = player.yaw
		player.aim_pitch = deg_to_rad(-6.0)
	elif mission_t < 24.0:
		var back := _tt_dir.rotated(Vector3.UP, PI * 0.5)
		var p := _tt_c - back * 1500.0
		player.pos = Vector3(p.x, maxf(Terrain.height(p.x, p.z), _tt_c.y) + 90.0, p.z)
		player.prev_pos = player.pos
		player.vel = Vector3.ZERO
		player.yaw = atan2(-back.x, -back.z)
		player.yaw_target = player.yaw
		player.aim_pitch = deg_to_rad(-6.0)
	else:
		var back := _tt_dir.rotated(Vector3.UP, PI * 0.5)
		var p := _tt_c - back * 160.0
		player.pos = Vector3(p.x, Terrain.height(p.x, p.z) + 2.0, p.z)
		player.prev_pos = player.pos
		player.vel = Vector3.ZERO
		player.yaw = atan2(-back.x, -back.z)
		player.yaw_target = player.yaw
		player.aim_pitch = deg_to_rad(-4.0)
	return a


func _ram_pick(kind: String) -> int:
	var best := -1
	var best_d := INF
	for id in props.tree_solids.size():
		var pole: bool = props.prop_kind[id] == Props.KIND_POLE
		if pole != (kind == "pole") or props.is_broken(id):
			continue
		var c: Vector3 = props.tree_solids[id].get_center()
		if c.z > player.pos.z - 600.0:
			continue
		if not pole and (props.prop_size[id] < 1.0 or absf(c.x - Terrain.road_x(c.z)) > 75.0):
			continue  # a big tree at the roadside, clear of the forest behind it
		var d := Vector2(c.x - player.pos.x, c.z - player.pos.z).length()
		if d < best_d:
			best_d = d
			best = id
	return best


func _auto_dtest() -> Dictionary:
	var a := {"noe": false, "w": 0.0, "fire": false}
	# --legless=<t>[:slot]: at t, both legs gone without the knock-down (as when they're shot off
	# in the air and it comes down on the stumps): this machine, or that wingman.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--legless=") and not _auto_keys.has(arg) and mission_t >= float(arg.substr(10).get_slice(":", 0)):
			_auto_keys[arg] = true
			var who = _wingman(int(arg.get_slice(":", 1))) if ":" in arg else player
			if who != null:
				who.parts["l_leg"] = 0.0
				who.parts["r_leg"] = 0.0
				LogBatch.out("LEGLESS %s at %.1f s (downed %s)" % ["me" if who == player else who.callsign, mission_t, who.downed])
	if swarm.ram_log:
		_bump_log -= get_physics_process_delta_time()
		if _bump_log <= 0.0:
			_bump_log = 0.5
			for m in [player] + Game.wing.filter(func(w): return w is Wingman):
				var nd := INF
				for c in swarm.near(m.pos, 80.0):
					if Swarm.bkind(c) == "destroyer":
						nd = minf(nd, Swarm.bpos(c).distance_to(m.pos))
				LogBatch.out("TSFPOS %.1f s %s at (%.1f, %.1f) alive %s downed %s immobile %s, nearest destroyer %.0f m" % [mission_t,
					"me" if m == player else m.callsign, m.pos.x, m.pos.z, m.alive, m.downed, _immobile(m), nd])
	var best := {}
	var bd := 600.0
	for c in swarm.near(player.pos, 600.0):
		if Swarm.bkind(c) == "destroyer" and Swarm.bpos(c).distance_to(player.pos) < bd:
			bd = Swarm.bpos(c).distance_to(player.pos)
			best = c
	if best.is_empty():
		a["w"] = 1.0  # walk up to the line
		return a
	var aim: Vector3 = Swarm.bpos(best) + Vector3(0, 8.0, 0)
	var daim := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--daim="):
			daim = arg.substr(7)
	if daim == "legs" or (daim == "cycle" and fmod(mission_t, 8.0) > 4.0):
		# A front leg (one side per Destroyer, so the aim settles): low under the shield's brow, out wide.
		var yaw := float(Swarm.byaw(best))
		var right := Vector3(cos(yaw), 0, -sin(yaw))
		var side := 1.0 if int(best["id"]) % 2 == 0 else -1.0
		aim = Swarm.bpos(best) + right * side * 10.8 + Vector3(0, 2.2, 0) + Vector3(-sin(yaw), 0, -cos(yaw)) * 9.0
	var d: Vector3 = aim - (player.pos + Vector3(0, 13.0, 0))
	a["turn"] = clampf(wrapf(atan2(-d.x, -d.z) - player.yaw, -PI, PI), -0.6, 0.6)
	player.aim_pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), deg_to_rad(-30), deg_to_rad(20))
	a["fire"] = bd < 400.0
	weapons.use_pintles = fmod(mission_t, 6.0) > 3.0
	if float(Swarm.bv_or(best, 0.0)) > 10.0 and bd < 110.0 and _dt_side <= 0.0 and not "--dstand" in OS.get_cmdline_user_args():
		_dt_side = 1.8
	if _dt_side > 0.0:
		_dt_side -= get_physics_process_delta_time()
		a["d"] = 1.0
		a["boost"] = true
	return a


func _auto_gfight() -> Dictionary:
	var how := "stand"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--gfight="):
			how = arg.substr(9)
	var a := {"noe": false, "w": 0.0, "fire": false, "dodge": false}
	var near: Dictionary = {}
	var bd := 200.0
	for c in swarm.near(player.pos, 200.0):
		if Swarm.bkind(c) == "grappler" and Swarm.balive(c):
			var d := Swarm.bpos(c).distance_to(player.pos)
			if d < bd:
				bd = d
				near = c
	if not near.is_empty():
		var to: Vector3 = Swarm.bpos(near) - player.pos
		a["turn"] = clampf(wrapf(atan2(-to.x, -to.z) - player.yaw, -PI, PI), -0.6, 0.6)
	_gf_hop -= get_physics_process_delta_time()
	if "--gshots" in OS.get_cmdline_user_args() and shots_dir != "" and not near.is_empty() and near.has("swing"):
		# (tests: a screenshot at each beat of the attack: wound up, the blow, after it)
		var s: Dictionary = near["swing"]
		var st := float(s["t"])
		var beats: Array = [0.6, 1.1, 1.3, 1.45, 2.4] if int(s["a"]) == Swarm.ATK_SLAM else [0.3, 0.41, 0.5, 0.56, 0.75]
		var done: int = s.get("shot", 0)
		if done < beats.size() and st >= float(beats[done]):
			s["shot"] = done + 1
			shot_times.push_front(mission_t)
			LogBatch.out("GSHOT #%d %s beat %d (%.2f s in)" % [near["id"], "SLAM" if int(s["a"]) == Swarm.ATK_SLAM else "SWIPE", done, st])
	if how == "react" and not near.is_empty() and bd < 30.0 and near.has("swing"):
		var s: Dictionary = near["swing"]
		if int(s["a"]) == Swarm.ATK_SLAM and float(s["t"]) > 0.25 and float(s["t"]) < Swarm.SLAM_WINDUP:
			a["w"] = -1.0
			a["d"] = _gf_side
			if _gf_hop <= 0.0:
				_gf_hop = 1.0
				a["dodge"] = true
				if swarm.grapp_log:
					LogBatch.out("GFIGHT dodge %+d from #%d's slam (%.2f s into the wind-up) at %.1f s" % [int(_gf_side), near["id"], float(s["t"]), mission_t])
		elif _gf_hop < 0.4:
			_gf_side = -_gf_side if randf() < 0.5 else _gf_side
	elif how == "strafe":
		a["d"] = 1.0 if fmod(mission_t, 5.0) < 2.5 else -1.0
		if _gf_hop <= 0.0:
			_gf_hop = 1.2
			a["dodge"] = true
	return a


func _auto_pounce() -> Dictionary:
	var how := "stand"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pounce="):
			how = arg.substr(9)
	var a := {"noe": false, "w": 0.0, "fire": false, "dodge": false}
	var dt := get_physics_process_delta_time()
	_pc_hop -= dt
	var near: Dictionary = {}
	var bd := 300.0
	var cue := false
	for c in swarm.near(player.pos, 300.0):
		if Swarm.bkind(c) != "tank" or not Swarm.balive(c) or Swarm.blatched(c):
			continue
		var d := Vector2(Swarm.bpos(c).x - player.pos.x, Swarm.bpos(c).z - player.pos.z).length()
		if d < bd:
			bd = d
			near = c
		if d > 85.0:
			continue
		var id: int = c["id"]
		var key := ""
		if how == "react" and Swarm.bfx(c, Swarm.X_WU, "wu"):
			key = "w%d" % id
		elif how == "late" and Swarm.bair(c) and not c.has("flung"):
			key = "a%d" % id
		if key == "":
			continue
		if not _pc_seen.has(key):
			_pc_seen[key] = mission_t
		elif mission_t - float(_pc_seen[key]) >= (0.3 if how == "react" else 0.15) and float(_pc_seen[key]) >= 0.0:
			_pc_seen[key] = -1.0  # (reacted to)
			cue = true
	if _pc_seen.size() > 400:
		_pc_seen.clear()
	if not near.is_empty():
		var to: Vector3 = Swarm.bpos(near) - player.pos
		a["turn"] = clampf(wrapf(atan2(-to.x, -to.z) - player.yaw, -PI, PI), -0.6, 0.6)
	if cue and _pc_hop <= 0.0:
		_pc_hop = 0.6
		_pc_side = -_pc_side if randf() < 0.5 else _pc_side
		a["d"] = _pc_side
		a["dodge"] = true
		if swarm.pounce_log or swarm._tlog_on:
			LogBatch.out("PDODGE %+d at %.2f s" % [int(_pc_side), mission_t])
	elif _pc_hop > 0.3:
		a["d"] = _pc_side
	if how == "walk":
		a["d"] = 1.0 if fmod(mission_t, 6.0) < 3.0 else -1.0
	return a


func _auto_bump() -> Dictionary:
	var a := {"noe": false, "w": 0.0, "fire": false}
	var kind := "grappler"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bump="):
			kind = arg.substr(7)
	if kind != "destroyer" and not _auto_keys.has("nod"):
		_auto_keys["nod"] = true  # (no Destroyer lines in the way of the other tests: they'd trample it first)
		for c in swarm.creatures:
			if Swarm.bkind(c) == "destroyer" and Swarm.balive(c):
				swarm.hit(c, 9999.0, Vector3.ZERO)
	if _bump_c.is_empty() or not Swarm.balive(_bump_c):
		if not _bump_c.is_empty() and swarm.ram_log:
			LogBatch.out("BUMP target #%d dead at %.1f s (by slot %d)" % [_bump_c["id"], mission_t, int(_bump_c.get("by", -1))])
		_bump_c = {}
		var bd := 600.0
		for c in swarm.near(player.pos, 600.0):
			var d := Swarm.bpos(c).distance_to(player.pos)
			if Swarm.bkind(c) == kind and d < bd:
				bd = d
				_bump_c = c
		if not _bump_c.is_empty() and "--bumpclear" in OS.get_cmdline_user_args() and not _auto_keys.has("bumpclear"):
			# (tests: that one alone, everything else within 2 km gone, so nothing else gets in the way)
			_auto_keys["bumpclear"] = true
			var n := 0
			var keep := "--bumpkeep" in OS.get_cmdline_user_args()  # (all of that kind stay: a crowd)
			for c in swarm.creatures:
				if Swarm.balive(c) and not is_same(c, _bump_c) and Swarm.bpos(c).distance_to(player.pos) < 2000.0 \
						and not (keep and Swarm.bkind(c) == kind):
					swarm._die(c, true)
					n += 1
			LogBatch.out("BUMPCLEAR %d BETA cleared, #%d %s left" % [n, _bump_c["id"], kind])
	if _bump_c.is_empty():
		a["w"] = 1.0
		return a
	var aim: Vector3 = Swarm.bpos(_bump_c)
	if swarm.ram_log:
		_bump_log -= get_physics_process_delta_time()
		if _bump_log <= 0.0:
			_bump_log = 1.0
			var hp := 0.0
			for k in player.parts:
				hp += float(player.parts[k])
			var to_me: Vector3 = player.pos - Swarm.bpos(_bump_c)
			to_me.y = 0.0
			var ty := float(Swarm.byaw(_bump_c))
			LogBatch.out("RAMSTAT %.1f s  alive %s  hull %.1f  speed %.1f  latched %d  downed %s  breach %.1f  kills %d  target #%d %.0f m, me at its front %.2f" % [
				mission_t, player.alive, hp, Vector2(player.vel.x, player.vel.z).length(), player.latched, player.downed, last_resort.breach, kills,
				_bump_c["id"], to_me.length(), to_me.normalized().dot(Vector3(-sin(ty), 0, -cos(ty)))])
	var how := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bumpaim="):
			how = arg.substr(10)
	if how != "" and kind != "tank":
		# --bumpaim=claw|front|flank|rear: runs straight at it, the target held turned so that
		# side of it faces this machine (a Grappler busy with someone else, side- or back-on;
		# a Destroyer: --bumphold also keeps its speed 0, stood still).
		var to_me: Vector3 = player.pos - aim
		to_me.y = 0.0
		var f: Vector3 = to_me.normalized()
		if how == "flank":
			f = Vector3(-f.z, 0.0, f.x) * (1.0 if int(_bump_c["id"]) % 2 == 0 else -1.0)
		elif how == "rear":
			f = -f
		Swarm.set_byaw(_bump_c, atan2(-f.x, -f.z))
		if kind == "destroyer" and "--bumphold" in OS.get_cmdline_user_args():
			Swarm.set_bv(_bump_c, 0.0)
	elif kind == "destroyer":
		# Into its flank, not across its charge (that's the trample, another test).
		var yaw := float(Swarm.byaw(_bump_c))
		aim += Vector3(cos(yaw), 0, -sin(yaw)) * (6.0 if int(_bump_c["id"]) % 2 == 0 else -6.0) + Vector3(sin(yaw), 0, cos(yaw)) * 6.0
	var d: Vector3 = aim - player.pos
	a["turn"] = clampf(wrapf(atan2(-d.x, -d.z) - player.yaw, -PI, PI), -0.6, 0.6)
	player.aim_pitch = deg_to_rad(-8.0)
	if _bump_t > 0.5 and "--bumpdown" in OS.get_cmdline_user_args() and not _auto_keys.has("bumpdown"):
		_auto_keys["bumpdown"] = true  # (tests, with --downlog: knocked over at the first contact, in among them)
		LogBatch.out("BUMPDOWN at %.1f s" % mission_t)
		player.knock_down("TEST")
	if _bump_t > 0.5:
		_bump_back = 3.0
	if _bump_back > 0.0:
		_bump_back -= get_physics_process_delta_time()
		a["w"] = -1.0
		return a
	a["w"] = 1.0
	a["boost"] = kind != "tank" or "--bumpboost" in OS.get_cmdline_user_args()
	if "--bumpslow" in OS.get_cmdline_user_args():
		a["boost"] = false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--bumpw="):
			a["w"] = float(arg.substr(8))  # (a part-throttle walk in)
			a["boost"] = false
	return a


func _auto_tsfbump() -> Dictionary:
	var a := {"noe": false, "w": 0.0, "fire": false}
	var wm: Wingman = null
	for w in Game.wing:
		if w is Wingman and w.alive and (wm == null or w.pos.distance_to(player.pos) < wm.pos.distance_to(player.pos)):
			wm = w
	if quit_at > 0.0 and mission_t > quit_at - 0.1 and not _auto_keys.has("tb_perf"):
		_auto_keys["tb_perf"] = true
		LogBatch.out("TSFBUMPPERF %d bumps, %.2f us/tick over %d ticks" % [tsf_bodies.bumps, float(tsf_bodies.cost_us) / maxf(tsf_bodies.ticks, 1), tsf_bodies.ticks])
		var tb0 := Time.get_ticks_usec()
		for k in 1000:
			tsf_bodies._broad(1.0 / 60.0)
		var tb1 := Time.get_ticks_usec()
		for k in 1000:
			weapons._iff_update()
		LogBatch.out("TSFBUMPPERF bench: broad phase %.2f us, IFF check %.2f us (%d TSFs)" % [(tb1 - tb0) / 1000.0, (Time.get_ticks_usec() - tb1) / 1000.0, Game.wing.size() + 1])
		var tb2 := Time.get_ticks_usec()
		for k in 1000:
			tsf_bodies._pairs(0.0)  # (the full pass; dt 0: no avoidance steering, test's over anyway)
		LogBatch.out("TSFBUMPPERF bench: full pass %.2f us" % [(Time.get_ticks_usec() - tb2) / 1000.0])
	if wm == null or mission_t < 1.0:
		return a
	var d: Vector3 = wm.pos - player.pos
	a["turn"] = clampf(wrapf(atan2(-d.x, -d.z) - player.yaw, -PI, PI), -0.6, 0.6)
	if tsf_bodies.bumps > _tb_seen:
		_tb_seen = tsf_bodies.bumps
		_tb_back = 2.5
	if int(mission_t * 2.0) != int((mission_t - get_physics_process_delta_time()) * 2.0):
		LogBatch.out("TSFBUMPTEST %.1f gap %.1f m to %s  me %.0f km/h  them %.0f km/h  bumps %d" % [mission_t, Vector2(d.x, d.z).length(), wm.callsign,
			Vector2(player.vel.x, player.vel.z).length() * 3.6, Vector2(wm.vel.x, wm.vel.z).length() * 3.6, tsf_bodies.bumps])
	if _tb_back > 0.0:
		_tb_back -= get_physics_process_delta_time()
		a["w"] = -1.0
		return a
	a["w"] = 1.0
	a["boost"] = mission_t > 9.0
	return a


func _auto_iff() -> Dictionary:
	var a := {"noe": false, "w": 0.0, "fire": false}
	if not _auto_keys.has("iff_place"):
		_auto_keys["iff_place"] = true
		_iff_w = _wingman(2)
		for c in swarm.creatures:
			if Swarm.bkind(c) == "destroyer" and Swarm.balive(c):
				swarm.hit(c, 9999.0, Vector3.ZERO)
		var tank: Dictionary = {}
		for c in swarm.creatures:
			if Swarm.balive(c) and Swarm.bkind(c) == "tank" and (tank.is_empty() or Swarm.bpos(c).distance_to(player.pos) < Swarm.bpos(tank).distance_to(player.pos)):
				tank = c
		if not tank.is_empty() and _iff_w != null:
			var tp: Vector3 = Swarm.bpos(tank)
			var away := Vector3(player.pos.x - tp.x, 0, player.pos.z - tp.z).normalized()
			var at := tp + away * 350.0
			player.pos = Vector3(at.x, Terrain.height(at.x, at.z), at.z)
			player.prev_pos = player.pos
			player.vel = Vector3.ZERO
			var wat := tp + away * 230.0 + away.cross(Vector3.UP) * 20.0
			_iff_w.pos = Vector3(wat.x, Terrain.height(wat.x, wat.z), wat.z)
			_iff_w.vel = Vector3.ZERO
			_iff_w.reset_physics_interpolation()
			for w in Game.wing:
				if w is Wingman and w != _iff_w:
					w.pos = player.pos + away.cross(Vector3.UP) * (-90.0 if w.slot == 1 else 90.0) + away * 40.0
					w.pos.y = Terrain.height(w.pos.x, w.pos.z)
					w.vel = Vector3.ZERO
					w.reset_physics_interpolation()
			LogBatch.out("IFFTEST placed 350 m off the nearest Tank-class, 02 at 120 m between")
	if _iff_w == null or not _iff_w.alive:
		LogBatch.out("IFFTEST %.1f: no 02" % mission_t)
		return a
	var t := mission_t
	var tgt: Vector3 = _iff_w.pos + Vector3(0, 8.0, 0)
	var d := tgt - (player.origin() + player.basis() * Vector3(0, lerpf(15.0, 6.5, player.stance), 0))
	var bearing := atan2(-d.x, -d.z)
	var off := 0.0
	if t < 3.0:
		off = lerpf(-0.25, 0.25, clampf((t - 1.0) / 2.0, 0.0, 1.0))
	elif t < 5.0 or (t >= 7.0 and t < 11.0):
		off = 0.0
	else:
		off = 0.25 * sin((t - 5.0) * 1.6)
	player.yaw = bearing + off
	player.yaw_target = player.yaw
	player.yaw_rate = 0.0
	player.aim_pitch = atan2(d.y, Vector2(d.x, d.z).length())
	a["fire"] = t > 1.0 and t < 14.0 and not (t >= 7.0 and t < 8.0)
	if int(t * 2.0) != int((t - get_physics_process_delta_time()) * 2.0):
		LogBatch.out("IFFTEST %.1f iff %s  02 at %.0f m  latched %d pinned %s  shots %d  held ticks %d" % [t, ["CLEAR", "HOLD", "OVERRIDE"][weapons.iff],
			d.length(), _iff_w.latched, _iff_w.pinned, int(Game.stats.get(player.slot, {}).get("shots", 0)), weapons.iff_held_rounds])
	if quit_at > 0.0 and t > quit_at - 0.1 and not _auto_keys.has("iff_perf"):
		_auto_keys["iff_perf"] = true
		LogBatch.out("IFFPERF %.2f us/check over %d checks" % [float(weapons.iff_us) / maxf(weapons.iff_n, 1), weapons.iff_n])
		var b0 := Time.get_ticks_usec()
		for k in 1000:
			weapons._iff_update()
		LogBatch.out("IFFPERF bench %.2f us/check (%s, %d TSFs)" % [(Time.get_ticks_usec() - b0) / 1000.0, ["CLEAR", "HOLD", "OVERRIDE"][weapons.iff], Game.wing.size() + 1])
	return a


func _auto_last_resort() -> Dictionary:
	var a := {}
	if player.phase == "mech":
		a = {"noe": false, "w": 0.0, "fire": true}
		var dline := false
		for c in swarm.near(player.pos, 160.0):
			if Swarm.bkind(c) == "destroyer":
				dline = true
		_auto_jet_hop(a, dline, 22.0)  # hop the Destroyer's charge (it hits anything under 16 m)
		var c: Dictionary = swarm.nearest_active(player.pos, 300.0)
		if not c.is_empty():
			var d: Vector3 = Swarm.bpos(c) - player.pos
			a["turn"] = clampf(wrapf(atan2(-d.x, -d.z) - player.yaw, -PI, PI), -0.6, 0.6)
			player.aim_pitch = deg_to_rad(-12.0)
		var steps := {"k1": 8.0, "k2": 8.7, "j": 10.6}
		if auto_name != "bailout":
			for k in ["k1", "k2"]:
				if mission_t >= float(steps[k]) and not _auto_keys.has(k):
					_auto_keys[k] = true
					last_resort.press_sd()
		if auto_name == "selfdestruct" and mission_t >= float(steps["j"]) and not _auto_keys.has("j"):
			_auto_keys["j"] = true
			last_resort.press_eject()
		if auto_name == "bailout" and last_resort.can_eject() and not _auto_keys.has("j"):
			_auto_keys["j"] = true
			last_resort.press_eject()
	elif player.phase == "pod":
		# Down in the pod: sit tight a moment, then open it and get out (--staypod: stay in).
		if last_resort.can_leave_pod() and not "--staypod" in OS.get_cmdline_user_args():
			_auto_keys["pod_t"] = float(_auto_keys.get("pod_t", 0.0)) + get_physics_process_delta_time()
			if float(_auto_keys["pod_t"]) >= 2.5:
				last_resort.press_eject()
	elif player.phase == "foot":
		# Out on foot: turn toward the nearest BETA and walk (never sprinting: no Shift).
		a = {"w": 1.0}
		var c: Dictionary = swarm.nearest_active(player.pos, 600.0)
		if not c.is_empty():
			var d: Vector3 = Swarm.bpos(c) - player.pos
			a["turn"] = clampf(wrapf(atan2(-d.x, -d.z) - player.yaw, -PI, PI), -0.3, 0.3)
			player.aim_pitch = deg_to_rad(-5.0)
	return a


func _auto_showcase() -> Dictionary:
	var a := {}
	if player.phase != "mech":
		return _auto_last_resort()
	if player.downed:
		if _show_down_t < 0.0:
			_show_down_t = mission_t
		var dt := mission_t - _show_down_t
		for step in [["k1", 7.0], ["k2", 7.8]]:
			if dt >= float(step[1]) and not _auto_keys.has(step[0]):
				_auto_keys[step[0]] = true
				last_resort.press_sd()
		if dt >= 10.6 and not _auto_keys.has("j") and last_resort.can_eject():
			_auto_keys["j"] = true
			last_resort.press_eject()
		return {"noe": false}
	var near: Array = swarm.nearest(player.pos)
	if float(near[0]) > 450.0 and not _auto_keys.has("landed"):
		return _ace({})  # run in low and fast like the ace (it hops trees and pylons)
	_auto_keys["landed"] = true
	a = {"noe": false, "w": 0.0, "fire": true}
	var dline := false
	for c in swarm.near(player.pos, 160.0):
		if Swarm.bkind(c) == "destroyer":
			dline = true
	_auto_jet_hop(a, dline, 22.0)
	var c: Dictionary = swarm.nearest_active(player.pos, 300.0)
	if not c.is_empty():
		var d: Vector3 = Swarm.bpos(c) - player.pos
		a["turn"] = clampf(wrapf(atan2(-d.x, -d.z) - player.yaw, -PI, PI), -0.6, 0.6)
		player.aim_pitch = deg_to_rad(-10.0)
	weapons.use_pintles = fmod(mission_t, 14.0) > 9.0  # bursts of 120 mm now and then
	return a


## A jet hop off the ground the way a pilot does it: tap Space (a jump on the legs), press again
## and hold (the jump units light and climb) to `top` metres, let go and drop with the hover (X)
## on so it catches; back on the legs once `want` is over.
func _auto_jet_hop(a: Dictionary, want: bool, top: float) -> void:
	if player.grounded:
		a["jump"] = want
	elif player._leg_air:
		a["jump"] = want and player.vel.y < PilotMech.LEG_JUMP_V - 2.0  # released, then the second press
	elif player.jets_lit and not player.hover:
		a["jump"] = (want and player.agl < top and player._air_press) or player._ign_t >= 0.0
		if not a.get("jump", false) and player.agl > 6.0 and player.vel.y < 2.0:
			player.set_hover(true)  # drop and catch
	if player.hover and not want and player.agl < 7.0:
		player.set_hover(false)


## --auto=cdrop: C held all the way to the ground, three ways. NOE (assist on) from ~250 m:
## it must flare and hold the deck, not slam in; jump mode (assist off) from ~150 m: it lands;
## a leg jump with C at the apex: it stomps down. A CDROP line per result (touchdown speeds,
## the fastest sink, alive), then quits.
func _auto_cdrop() -> Dictionary:
	var k := _auto_keys
	var stg := int(k.get("cd", 0))
	var st := mission_t - float(k.get("cd_t", 0.0))
	var a := {"noe": false}
	if not player.alive:
		if not k.has("cd_dead"):
			k["cd_dead"] = true
			LogBatch.out("CDROP FAIL stage %d: dead (%s) at %.1f s" % [stg, player.cause, mission_t])
			quit_at = mission_t + 1.0
		return a
	k["cd_vmin"] = minf(float(k.get("cd_vmin", 0.0)), player.vel.y)
	k["cd_amin"] = minf(float(k.get("cd_amin", 9999.0)), player.agl)
	var nxt := func(s: int) -> void:
		k["cd"] = s
		k["cd_t"] = mission_t
		k["cd_vmin"] = 0.0
		k["cd_amin"] = 9999.0
	if not player.landed.is_connected(_on_cd_landed):
		player.landed.connect(_on_cd_landed)
	match stg:
		0:
			if mission_t > 1.0:
				nxt.call(1)
		1:  # NOE up to ~250 m on the assist
			a = {"noe": true, "w": 0.3, "jump": player.agl < 260.0}
			if player.agl >= 250.0:
				LogBatch.out("CDROP NOE at %.0f m, %d km/h: C held" % [player.agl, player.speed_kmh()])
				nxt.call(2)
		2:  # NOE: C held 12 s
			a = {"noe": true, "w": 0.3, "descend": true}
			if st > 12.0:
				LogBatch.out("CDROP NOE C held 12 s: fastest sink %.1f m/s, lowest %.1f m AGL, now %.1f m, alive %s" % [-float(k["cd_vmin"]), float(k["cd_amin"]), player.agl, player.alive])
				nxt.call(3)
		3:  # down onto the legs
			if player.grounded and st > 3.0:
				nxt.call(4)
		4:  # jump mode, assist off, up to ~150 m
			a["jump"] = player.grounded or player.hover
			if not player.grounded and not player.hover:
				player.set_hover(true, false)
			if player.hover and player.agl >= 150.0:
				LogBatch.out("CDROP JUMP MODE at %.0f m: C held" % player.agl)
				k["cd_land"] = -1.0
				nxt.call(5)
		5:
			a["descend"] = true
			if player.grounded and float(k.get("cd_land", -1.0)) >= 0.0:
				LogBatch.out("CDROP JUMP MODE landed at %.1f m/s (fastest sink %.1f), alive %s" % [float(k["cd_land"]), -float(k["cd_vmin"]), player.alive])
				nxt.call(6)
		6:
			if st > 2.0:
				k["cd_land"] = -1.0
				k["cd_up"] = false
				nxt.call(7)
		7:  # a leg jump, C from the apex
			if not k["cd_up"]:
				a["jump"] = player.grounded
				if not player.grounded:
					k["cd_up"] = true
			elif player.vel.y < 2.0 or player.jets_lit:
				a["descend"] = true
			if k["cd_up"] and player.grounded and float(k.get("cd_land", -1.0)) >= 0.0:
				LogBatch.out("CDROP LEG JUMP + C landed at %.1f m/s (fastest sink %.1f), alive %s" % [float(k["cd_land"]), -float(k["cd_vmin"]), player.alive])
				LogBatch.out("CDROP DONE")
				nxt.call(8)
				quit_at = mission_t + 1.0
	return a


func _on_cd_landed(vn: float) -> void:
	_auto_keys["cd_land"] = vn


func _jlog(s: String) -> void:
	LogBatch.out("JUMPCTL %6.2f  %s   [engine %.2f hard %.2f kicks %d]" % [mission_t, s, audio._eng_lvl, audio._eng_hard_lvl, player.kick_n])


func _jc_next() -> void:
	_jc += 1
	_jc_t = mission_t
	_jc_mark = 0.0
	_jc_mark2 = 0.0
	_jc_flag = false
	_jc_flag2 = false
	_jc_peak = 0.0
	_jc_vmax = 0.0
	_jc_pos = player.pos
	_jc_legs = player.parts["l_leg"] + player.parts["r_leg"]


func _jc_legs_lost() -> float:
	return _jc_legs - (player.parts["l_leg"] + player.parts["r_leg"])


func _on_jc_landed(v: float) -> void:
	_jlog("touchdown at %.1f m/s (step %d)  legs L%.0f R%.0f" % [v, _jc, player.parts["l_leg"], player.parts["r_leg"]])


## Space as a pilot types it: a tap on the ground, then the second press held `hold` seconds
## (a tap if short), or on until `until_agl` metres.
func _jc_double(a: Dictionary, hold: float, until_agl: float) -> void:
	if not _jc_flag:
		a["jump"] = player.grounded
		if not player.grounded:
			_jc_flag = true
			_jlog("leg jump (first tap)")
	elif not player.jets_lit and player._leg_air:
		a["jump"] = player.vel.y < 9.0
	elif player.jets_lit:
		if _jc_mark == 0.0:
			_jc_mark = mission_t
			_jlog("units lit (second press) at agl %.1f" % player.agl)
		a["jump"] = mission_t - _jc_mark < hold or (until_agl > 0.0 and player.agl < until_agl and player._air_press)


func _jc_cross(st: float, t: float) -> bool:
	return st >= t and st - get_physics_process_delta_time() < t


func _jc_moved() -> String:
	var rel := player.pos - _jc_pos
	return "fwd %.1f m, right %.1f m" % [rel.dot(player.flat_forward()), rel.dot(player.flat_right())]


func _auto_jumpctl() -> Dictionary:
	var a := {"noe": false}
	var st := mission_t - _jc_t
	_jc_peak = maxf(_jc_peak, player.agl)
	_jc_vmax = maxf(_jc_vmax, player.vel.y)
	match _jc:
		0:
			if not player.landed.is_connected(_on_jc_landed):
				player.landed.connect(_on_jc_landed)
			if mission_t > 1.5:
				_jc_next()
				_jlog("TAP JUMP")
		1:
			a["jump"] = player.grounded and not _jc_flag
			if not player.grounded:
				_jc_flag = true
			elif _jc_flag:
				_jlog("tap jump done: apex %.1f m, %.2f s, jets lit %s" % [_jc_peak, st, player.jets_lit])
				_jc_next()
		2:
			if st > 1.0:
				_jc_next()
				_jlog("DOUBLE TAP -> AUTO HOVER")
		3:
			_jc_double(a, 0.08, 0.0)
			if player.hover and not _jc_flag2:
				_jc_flag2 = true
				_jlog("hover on (auto) at agl %.1f vy %.1f" % [player.agl, player.vel.y])
			if player.hover and absf(player.agl - PilotMech.HOVER_HEIGHT) < 0.6 and absf(player.vel.y) < 0.6 and st > 0.5:
				_jlog("settled in hover at %.1f m, %.2f s after the first tap, peak %.1f m" % [player.agl, st, _jc_peak])
				_jc_next()
		4:
			if st > 1.5 and player.hover:
				player.set_hover(false)
				_jlog("X OFF from the hover: dropping")
			if player.grounded and st > 2.0:
				_jc_next()
				_jlog("Q HOP")
		5:
			a["roll"] = 1.0 if st < 0.1 else 0.0
			if st > 0.3 and player.grounded:
				_jlog("Q hop done: %.2f s, apex %.1f m, %s" % [st, _jc_peak, _jc_moved()])
				_jc_next()
		6:
			a["roll"] = -1.0 if st > 0.8 and st < 0.9 else 0.0
			if st > 1.2 and player.grounded:
				_jlog("E hop done (pressed 0.8 s after landing): apex %.1f m, %s" % [_jc_peak, _jc_moved()])
				_jc_next()
				_jc_mark = player.yaw
				_jlog("WALK W, then D, then A")
		7:
			a["w"] = 1.0 if st < 2.0 else 0.0
			if st < 2.0 and player.speed_kmh() >= 100.0 and not _jc_flag:
				_jc_flag = true
				_jlog("walk W: 0 -> 100 km/h in %.2f s" % st)
			a["d"] = 1.0 if st > 2.5 and st < 4.5 else (-1.0 if st > 5.0 and st < 7.0 else 0.0)
			for tt in [2.0, 4.5, 7.0]:
				if st >= tt and st - get_physics_process_delta_time() < tt:
					_jlog("walk: %s  speed %.0f km/h  yaw change %.1f deg" % [_jc_moved(), player.speed_kmh(), rad_to_deg(wrapf(player.yaw - _jc_mark, -PI, PI))])
					_jc_pos = player.pos
			if st > 8.0:
				_jc_next()
				_jlog("TAP-HOLD CLIMB to 150 m")
		8:
			_jc_double(a, 0.3, 150.0)
			if _jc_mark > 0.0 and not _jc_flag2 and not a.get("jump", false):
				_jc_flag2 = true
				_jc_mark2 = mission_t
				_jlog("released at agl %.1f: %.2f s after the units lit, top climb %.1f m/s, hover %s, heat %.0f prop %.1f" % [player.agl, mission_t - _jc_mark, _jc_vmax, player.hover, player.heat, player.propellant])
			if _jc_flag2 and player.vel.y <= 0.0 and _jc_mark2 > 0.0:
				_jlog("braked to a stop at agl %.1f in %.2f s" % [player.agl, mission_t - _jc_mark2])
				_jc_next()
				_jlog("X OFF FALL")
		9:
			for tt in [1.0, 2.0]:
				if st >= tt and st - get_physics_process_delta_time() < tt:
					_jlog("falling: vy %.1f m/s at %.1f s, agl %.1f" % [player.vel.y, st, player.agl])
					if tt > 1.5:
						_jlog("measured fall accel %.2f m/s^2 (G %.1f)" % [player.vel.y - _jc_peak2, PilotMech.G])
					_jc_peak2 = player.vel.y
			if player.vel.y < -25.0:
				_jc_next()
				player.set_hover(true)
				_jlog("X ON mid-fall: agl %.1f vy %.1f -> DROP & CATCH" % [player.agl, player.vel.y])
				_jc_peak = 9999.0
		10:
			_jc_peak = minf(_jc_peak, player.agl) if _jc_peak > 0.0 else player.agl
			if player.catch_burn and not _jc_flag:
				_jc_flag = true
				_jlog("catch burn lit at agl %.1f vy %.1f" % [player.agl, player.vel.y])
			if player.hover and not player.catching and absf(player.agl - player.hover_alt) < 0.8 and absf(player.vel.y) < 1.0:
				_jlog("caught: hovering at %.1f m, %.2f s after X, min agl %.1f, legs lost %.1f, grounded %s" % [player.agl, st, _jc_peak, _jc_legs_lost(), player.grounded])
				_jc_next()
		11:
			# Hovering: WASD flying, then A/D/S + Space dashes, then a dash that turns into a climb.
			var hs := Vector2(player.vel.x, player.vel.z).length()
			a["w"] = 1.0 if st < 2.5 or (st >= 21.0 and st < 24.0) else (-1.0 if st >= 15.0 and st < 15.1 else 0.0)
			a["boost"] = st >= 21.0 and st < 24.0
			if (st < 2.5 or (st >= 21.0 and st < 24.0)) and hs * 3.6 >= 150.0 and not _jc_flag2:
				_jc_flag2 = true
				_jlog("hover %s: 0 -> 150 km/h in %.2f s" % ["W + SHIFT" if st > 20.0 else "W", st - (21.0 if st > 20.0 else 0.0)])
			if _jc_cross(st, 20.0) or _jc_cross(st, 0.02):
				_jc_flag2 = false
			if _jc_cross(st, 24.0):
				_jlog("hover W + SHIFT: %.0f km/h after 3 s, heat %.0f prop %.1f" % [hs * 3.6, player.heat, player.propellant])
			a["d"] = 1.0 if (st >= 4.5 and st < 6.5) or (st >= 11.5 and st < 11.6) or (st >= 18.5 and st < 18.6) else (-1.0 if st >= 8.0 and st < 8.1 else 0.0)
			a["jump"] = (st >= 8.0 and st < 8.06) or (st >= 11.5 and st < 11.56) or (st >= 15.0 and st < 15.06) or (st >= 18.5 and st < 19.7)
			if _jc_cross(st, 2.5):
				_jlog("hover W: %.0f km/h after 2.5 s, %s, prop %.1f" % [hs * 3.6, _jc_moved(), player.propellant])
				_jc_mark = mission_t
			if _jc_mark > 0.0 and st > 2.5 and st < 4.5 and hs < 2.0:
				_jlog("hover released: braked to a stop in %.2f s" % (mission_t - _jc_mark))
				_jc_mark = 0.0
			if _jc_cross(st, 4.5):
				_jc_pos = player.pos
			if _jc_cross(st, 6.5):
				_jlog("hover D (strafe): %.0f km/h after 2 s, %s" % [hs * 3.6, _jc_moved()])
			for e in [[8.0, "A + SPACE dash"], [11.5, "D + SPACE dash"], [15.0, "S + SPACE dash"]]:
				if _jc_cross(st, e[0]):
					_jc_pos = player.pos
					_jc_mark2 = player.agl
					_jc_flag = false
					_jc_peak2 = player.propellant
				if _jc_cross(st, e[0] + 0.6):
					_jlog("%s: %.0f km/h at 0.6 s" % [e[1], hs * 3.6])
				if st > e[0] + 0.6 and st < e[0] + 3.4 and hs < 1.0 and not _jc_flag:
					_jc_flag = true
					_jlog("%s: stopped after %.2f s, %s, height change %+.1f m, dashes %d, heat %.0f, propellant used %.2f%%" % [e[1], st - e[0], _jc_moved(), player.agl - _jc_mark2, player.dash_count, player.heat, _jc_peak2 - player.propellant])
			if _jc_cross(st, 18.5):
				_jc_pos = player.pos
				_jc_mark2 = player.agl
			if _jc_cross(st, 19.7):
				_jlog("D + SPACE held 1.2 s: dash then climb: %s, climbed %+.1f m" % [_jc_moved(), player.agl - _jc_mark2])
			a["descend"] = st > 24.5 and st < 28.0  # C: back down to the floor first
			for tt in [24.5, 26.0, 28.0]:
				if _jc_cross(st, tt):
					_jlog("C dive: agl %.1f vy %.1f" % [player.agl, player.vel.y])
			if st > 28.0 and player.hover:
				player.set_hover(false)
				_jlog("X OFF")
			if player.grounded and st > 28.5:
				_jc_next()
				_jlog("HARD FALL: climb to 120 m, X off all the way down")
		12:
			_jc_double(a, 0.3, 120.0)
			if _jc_mark > 0.0 and not a.get("jump", false) and not _jc_flag2:
				_jc_flag2 = true
				_jlog("released at agl %.1f" % player.agl)
			if _jc_flag2 and player.grounded:
				_jlog("hard landing: legs lost %.1f (L%.0f R%.0f), alive %s" % [_jc_legs_lost(), player.parts["l_leg"], player.parts["r_leg"], player.alive])
				_jc_next()
		13:
			if st > 2.0 and quit_at <= 0.0:
				quit_at = mission_t + 0.5
	return a


## THE PERSONAS (the overnight test runs, tools/overnight/run.py; the Developer 2026-11-21: "bot skill personas on the existing
## autopilots: reaction delay, aim error, dash/fuel use -> rookie, decent, expert. Deterministic code"): --persona=rookie|decent|
## expert wraps the story autopilot's keys. Fire held back till it's been wanted PERSONA_REACT s; the turn given a slow wobble
## (aim error, by the mission clock: the same run every time); dodges taken only part of the time; the rookie burns boost.
## No --persona: the autopilot as it is.
const PERSONAS := {
	"rookie": {"react": 0.9, "wobble": 0.22, "dodge": 0.25, "boost_waste": true},
	"decent": {"react": 0.45, "wobble": 0.1, "dodge": 0.6, "boost_waste": false},
	"expert": {"react": 0.15, "wobble": 0.03, "dodge": 1.0, "boost_waste": false},
}
var _persona_name := ""
var _persona_fire_t := 0.0
var _persona_read := false


func _persona(a: Dictionary) -> Dictionary:
	if not _persona_read:
		_persona_read = true
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--persona="):
				_persona_name = arg.substr(10)
				LogBatch.out("PERSONA %s" % _persona_name)
	if story != null and story.ss != null and mission_t - float(story.ss.cat_out_t) < 6.0:
		# (THE SEAWALL's portal: the follow autopilot turned straight back for the lead behind the mountain and flew into the cliff
		# it was shot out of (the overnight run seawall_101_decent, GROUND COLLISION 4 s out): straight on out over the water first)
		a["turn"] = 0.0
		a["noe"] = true
		a["w"] = 1.0
		return a
	if not PERSONAS.has(_persona_name):
		return a
	var pc: Dictionary = PERSONAS[_persona_name]
	var dt := get_process_delta_time()
	if bool(a.get("fire", false)):
		_persona_fire_t += dt
		if _persona_fire_t < float(pc["react"]):
			a["fire"] = false
	else:
		_persona_fire_t = 0.0
	var wob := float(pc["wobble"]) * (sin(mission_t * 1.7) * 0.6 + sin(mission_t * 4.3 + 1.1) * 0.4)
	a["turn"] = clampf(float(a.get("turn", 0.0)) + wob, -1.0, 1.0)
	if bool(a.get("dodge", false)) and fposmod(mission_t * 0.37, 1.0) > float(pc["dodge"]):
		a["dodge"] = false  # (this one not read in time)
	if bool(pc["boost_waste"]) and player.noe and player.agl > 40.0 and fposmod(mission_t, 12.0) < 5.0:  # (up in the open: low among THE SEAWALL's flats it flew into one, seawall_101 rookie)
		a["boost"] = true  # (held in long stretches, never flickered: test-flight-inputs)
	return a


func _gate_boost(a: Dictionary) -> Dictionary:
	var want := bool(a.get("boost", false))
	var held := mission_t - _auto_boost_t
	if _auto_boost and player.overheated:
		want = false  # locked out anyway: let go
		held = INF
	if want != _auto_boost and held >= (AUTO_BOOST_MIN_ON if _auto_boost else AUTO_BOOST_MIN_OFF):
		_auto_boost = want
		_auto_boost_t = mission_t
	a["boost"] = _auto_boost
	return a


func _shots() -> void:
	if _reload_at >= 0.0 and not _reloaded and mission_t >= _reload_at:
		_reloaded = true
		get_tree().reload_current_scene()
		return
	if _look_dir != "":
		_screenlook_tick()
	if shots_dir == "":
		if quit_at > 0.0 and mission_t >= quit_at:
			_prop_modes_summary()
			_prof_summary()
			if "--treeaudit" in OS.get_cmdline_user_args():
				_tree_audit()
			_wing_fit_report()
			print(WingWatch.summary())  # (THE WATCHDOG's counts)
			get_tree().quit()  # --quit works on its own too (test runs must never be left open)
		return
	if not shot_times.is_empty() and mission_t >= float(shot_times[0]):
		var want := float(shot_times.pop_front())
		var img := get_viewport().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(shots_dir)
		var path := "%s/%s_%05.1f.png" % [shots_dir, auto_name, mission_t]
		if absf(want * 10.0 - roundf(want * 10.0)) > 0.001:  # (--at=4.07: finer than 0.1 s, named by the asked time)
			path = "%s/%s_%06.2f.png" % [shots_dir, auto_name, want]
		if img != null:  # (headless: nothing is drawn, no picture)
			img.save_png(path)
		if cockpit.looking or cockpit.look.length() > 0.01:
			LogBatch.out("VLOOK head %+.0f/%+.0f deg  hull yaw %.1f deg  yaw_target %.1f  aim pitch %.1f  heading %.1f deg" % [rad_to_deg(cockpit.look.x),
				rad_to_deg(cockpit.look.y), rad_to_deg(player.yaw), rad_to_deg(player.yaw_target), rad_to_deg(player.aim_pitch),
				rad_to_deg(atan2(-player.vel.x, -player.vel.z))])
		LogBatch.out("shot %s  speed %d km/h  agl %.1f  ceil %+.0f  laser %d  pos %s  swarm %s  %s  kills %d latched %d parts %s" % [path, player.speed_kmh(), player.agl, lasers.margin, lasers.level, player.pos.round(), swarm.nearest(player.pos), player.cause if not player.alive else "alive", kills, player.latched, "%s prop %.0f heat %.0f hover %s lasers %d" % [_ace_phase, player.propellant, player.heat, player.hover, swarm.lasers_alive()]])
	if quit_at > 0.0 and mission_t >= quit_at:
		_props_summary()
		_prop_modes_summary()
		_prof_summary()
		_wing_fit_report()
		print(WingWatch.summary())  # (THE WATCHDOG's counts)
		get_tree().quit()


func _screenlook_tick() -> void:
	if _look_state == 0 and mission_t >= _look_at - 1.2:
		_look_state = 1
		zoom.cycle()
	elif _look_state == 1 and mission_t >= _look_at:
		_look_state = 2
		_screenlook_run()


func _screenlook_run() -> void:
	get_tree().paused = true
	DirAccess.make_dir_recursive_absolute(_look_dir)
	var names: Array = (Game.GFX["screenlook"]["choices"] as Array).map(func(c): return String(c[0]))
	for zoomed in [false, true]:
		zoom.tex.visible = zoomed
		zoom._over.visible = zoomed
		for i in names.size():
			cockpit.set_look(i)
			zoom.set_look(i)
			await get_tree().create_timer(0.3).timeout
			await RenderingServer.frame_post_draw
			var path := _look_dir.path_join("look_%d_%s%s.png" % [i, names[i], "_zoom" if zoomed else ""])
			var img := get_viewport().get_texture().get_image()
			if img != null:
				img.save_png(path)
			LogBatch.out("SCREENLOOK shot %s" % path)
	var raw := world_vp.get_texture().get_image()
	if raw != null:
		raw.save_png(_look_dir.path_join("feed_raw.png"))
	LogBatch.out("SCREENLOOK done (world view %s, window %s)" % [world_vp.size, UiScale.win_px(self)])
	get_tree().quit()


## Test runs: what's down at the end, so a host's and a client's logs can be compared (the
## same count and checksum = the same trees, poles and buildings broken).
func _props_summary() -> void:
	var n := 0
	var bld := 0
	var sum := 0
	for id in props.broken.size():
		if props.broken[id] != 0:
			n += 1
			sum = (sum + id * 2654435761) % 4294967291
			if props.is_building(id):
				bld += 1
	LogBatch.out("PROPSUM broken %d (buildings %d) checksum %d" % [n, bld, sum])
	if "--treeaudit" in OS.get_cmdline_user_args():
		_tree_audit()


## --treeaudit (tests, at --quit): every drawn batch by its parent and its material (the shader or the
## texture): TREEAUDIT lines. CLASSIC tree art (assets/trees/tree_atlas.png) still drawn under TREES
## PAINTERLY shows here (the Developer 2026-10-16: "old asset trees").
func _tree_audit() -> void:
	var agg := {}
	var stack: Array = [get_tree().root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if not n is GeometryInstance3D or not (n as GeometryInstance3D).visible:
			continue
		var g := n as GeometryInstance3D
		var mat: Material = g.material_override
		var key := "none"
		if mat == null:
			var msh: Mesh = null
			if g is MeshInstance3D:
				msh = (g as MeshInstance3D).mesh
			elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh:
				msh = (g as MultiMeshInstance3D).multimesh.mesh
			if msh != null and msh.get_surface_count() > 0:
				mat = msh.surface_get_material(0)
				key = "mesh(%s)" % msh.resource_path.get_file()
		if mat is ShaderMaterial and (mat as ShaderMaterial).shader:
			key = ("" if key == "none" else key + " ") + (mat as ShaderMaterial).shader.resource_path.get_file()
		elif mat is StandardMaterial3D:
			var tx: Texture2D = (mat as StandardMaterial3D).albedo_texture
			key = ("" if key == "none" else key + " ") + "std:" + (tx.resource_path.get_file() if tx else "-")
		var inst := 1
		if g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh:
			inst = (g as MultiMeshInstance3D).multimesh.visible_instance_count
			if inst < 0:
				inst = (g as MultiMeshInstance3D).multimesh.instance_count
		var par := n.get_parent()
		var scr: Script = par.get_script() as Script
		var k := "%s <- %s%s" % [key, par.name, (" [%s]" % scr.resource_path.get_file()) if scr else ""]
		if not agg.has(k):
			agg[k] = [0, 0]
		agg[k][0] += 1
		agg[k][1] += inst
	for k in agg:
		LogBatch.out("TREEAUDIT %s: %d nodes, %d instances" % [k, agg[k][0], agg[k][1]])


func _gfx_bench_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gfx-bench="):
			var v := a.get_slice("=", 1).split("@")
			for q in v[0].split(","):
				if q in Game.QUALITIES:
					_bench.append(q)
			if v.size() > 1:
				_bench_slice = float(v[1])
			if v.size() > 2:
				_bench_warm = float(v[2])
		elif a.begins_with("--gfx-bench-dir="):
			_bench_dir = a.get_slice("=", 1)
	if not _bench.is_empty():
		Game._quality_arg = true  # (switching presets for the bench never saves them)


func _gfx_bench_tick() -> void:
	var now := Time.get_ticks_usec()
	var dt := now - _bench_last
	_bench_last = now
	if mission_t < _bench_warm:
		return
	var slot := int((mission_t - _bench_warm) / _bench_slice)
	var i := slot % _bench.size()
	if i != _bench_i or _bench_i < 0:
		if _bench_i >= 0 and _bench_dir != "" and not _bench_shot.has(_bench[_bench_i]):
			_bench_shot[_bench[_bench_i]] = true  # (the slice that just ended: its last frame)
			DirAccess.make_dir_recursive_absolute(_bench_dir)
			get_viewport().get_texture().get_image().save_png(_bench_dir.path_join("bench_%s.png" % _bench[_bench_i]))
		_bench_i = i
		_bench_t0 = mission_t
		Game.set_quality(_bench[i])
		LogBatch.out("GFXBENCH %.1f s: %s" % [mission_t, _bench[i]])
		if _bench_dir != "" and quit_at > 0.0 and mission_t + _bench_slice > quit_at - 2.5 and _bench_shot.size() >= _bench.size():
			pause_menu.open()  # (the last slice: the page over the scene, for the record)
			pause_menu._show("settings")
			pause_menu.open_gfx()
			get_tree().create_timer(1.0, true).timeout.connect(func():
				get_viewport().get_texture().get_image().save_png(_bench_dir.path_join("pause_gfx_live.png"))
				LogBatch.out("GFXBENCH page shot")
				_prof_summary()  # (the menu holds the mission clock: end here)
				get_tree().quit())
		return
	if mission_t - _bench_t0 < 1.5 or get_tree().paused:
		return
	if not _bench_dts.has(_bench[i]):
		_bench_dts[_bench[i]] = []
	(_bench_dts[_bench[i]] as Array).append(dt)
