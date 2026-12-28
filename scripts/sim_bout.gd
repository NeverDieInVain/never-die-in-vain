class_name SimBout
extends Node
## THE SIMULATOR'S 4 v 4 (the new intro, docs/story/intro_v2_design.md; the Developer 2026-11-06). Eight cadets in a mock
## city (SimCity), two rounds, each round its own mission (data/missions/intro_sim_1 / _2, tools/intro/gen_sim.py: the
## simulator resets between them, and each has its own fit: the player a shield in one and a sword in the other).
##
## Nothing is really hurt: every machine is invulnerable and this keeps the score, on the real parts (PilotMech.PART_MAX), the
## same for every machine, you included (the Developer 2026-11-09). Only the torso is lethal, and it has the heaviest armour:
## a machine gets shot up first, then it's OUT and taken off the simulator. A side with nobody left loses; at the clock, the
## side with the most left.
##
##   Where it lands  by the height and side the round struck (_zone); a part that's gone passes it on into the torso.
##   An arm gone     what it held goes with it: no gun on that side, no shield, no sword.
##   A leg           at LEG_FLOOR it drags, then it's off and its hip jump unit with it: a crawl, little thrust, no blade.
##   Both legs gone  no walking, no flying. The AI goes over and can't fire; you stay where you are.
##
##   Rifle rounds    fly slowing down (DRAG), and do RANGE_FULL m and under: full damage; over RANGE_NONE m: nothing, they
##                   glance off. Between, the chance of a glance rises and the damage falls.
##   A raised shield stops every round from the front, but each wears it (SHIELD_HP); worn through, it's cast aside, melted
##   (ShieldBlock.melt). A blade on it knocks it away for the round. The AI's only goes up under fire from the front or with a
##   sword near, a beat late, and comes down again after SHIELD_HOLD s of quiet.
##   The sword       takes a limb off (a sound leg: cripples it), or CUT_TORSO into the torso.
##
## The ceiling: a simulated laser ceiling just over the tallest roof. Any machine through it is OUT at once, shot from the horizon.
##
## The AI plays cat and mouse (the Developer 2026-11-09). It knows only what it has seen (VIEW_R, its own eyes, no seeing through
## blocks), a rough position called in by a teammate who saw it (CALL_ERR m out), or where a round came from: no one's told where anyone
## is. HUNT toward the last word; on sight STRIKE for a few seconds, weaving; BREAK behind a block, away; SNEAK round to come out
## somewhere else (_pick_spot); and again. Sword-carriers have a gun too and never stop using it (the Developer
## 2026-11-09): they walk and shoot like anyone, make NOE fly-bys down a clear street with the blade out and the gun firing
## (PASS_R), and cut whoever gets close enough (CUT_R). MeleeAI drives the machine for those (hostile on team B, "sim" on
## team A) and its blade's hits land here (blade_on).
##
## Tests: --sim-watch the player's machine is out from the start, the AI fights it out; every out and the result logged.

const DRAG_HALF := 0.6  # s for a round's speed to halve
const SPENT := 160.0  # m/s: a round this slow is gone (not left hanging in the air)
const RANGE_FULL := 150.0
const RANGE_NONE := 600.0
const LONG_FULL := 450.0  # (the two-handed Support gun: it keeps its bite far further out)
const LONG_NONE := 1100.0
const LONG_DMG := 1.5  # x a machine gun's round, at a slower rate
const DMG_ROUND := 5.0  # a round at full damage, everyone's, on PART_MAX (an arm or leg 20 clean hits; the torso 50 from the front, 22 from behind)
const CUT_TORSO := 50.0  # a blade in the torso, past the armour: three of them
const CUT_LIMB := 100.0  # a blade on an arm: off (a sound leg holds at LEG_FLOOR: PilotMech's rule, one more takes it)
const LEG_TOP := 8.0  # m up the machine: below this, the legs
const ARM_X := 3.0  # m out from the middle: past this, the arms
const ARM_LOW := 5.0  # m: how far down they hang
const PRONE_HI := 6.0  # m: the top of a machine that's gone over
const HIT_R := 5.5  # m: every round's hit capsule (arms and shoulders count)
const FLANK_X := 4.0  # plots east of the middle: the swords' way round, as their plans say
const AFTER_OUT_S := 60.0  # s: once you're out, the round's left at most this long
const TEAM_COL := {"A": Color(0.29, 0.66, 1.0), "B": Color(1.0, 0.29, 0.24)}
const FRONT_COS := 0.26  # a raised shield's arc: ~75 degrees either side (ShieldBlock's)
const CUT_R := 35.0  # m: someone this close gets the sword
const CUT_OFF := 70.0  # m: past this, back to walking and shooting
const PASS_R := Vector2(90.0, 320.0)  # m: from this far, down a clear street, a fly-by
const PASS_CD := Vector2(9.0, 16.0)  # s between fly-bys
const PASS_OFF := 70.0  # m on past the target: the fly-by's done
const PASS_MAX_S := 8.0
const PASS_FUEL := 25.0  # % in the tanks to try one
const PASS_LOOK := 60.0  # m ahead: a wall in this and it breaks off
const DUEL_R := 150.0  # m: the two sword-carriers, this close, one with the blade out: their exchange on the radio
const SHIELD_HP := 500.0  # a Type-92's integrity: 100 clean rounds (twice the torso's 50 from the front)
const SHIELD_HOLD := 1.5  # s after the last round from the front: it comes down
const SHIELD_REACT := Vector2(0.3, 0.6)  # s: the pilot's beat before it's up
const SHIELD_BLADE_R := 60.0  # m: a sword-carrier this close and it's up
const WANT_R := {"shield": Vector2(90.0, 180.0), "gun": Vector2(130.0, 250.0), "long": Vector2(320.0, 450.0), "sword": Vector2(80.0, 220.0)}  # m: where each likes to fight from
const SPOT_S := Vector2(2.0, 4.5)  # s at most before it picks another place to be
const VIEW_R := 900.0  # m it can make out a machine
const VIEW_NEAR := 120.0  # m: this close it notices one behind it too
const VIEW_COS := -0.25  # how far round it can see (a little past the shoulder)
const CALL_S := 3.0  # s between one pilot's contact calls
const CALL_ERR := 80.0  # m out, a teammate's call
const SHOT_ERR := 30.0  # m out, where a round seemed to come from
const KNOWN_S := 30.0  # s before what it knows has gone stale
const STRIKE_S := Vector2(2.5, 4.5)  # s out in the open, shooting
const BREAK_S := Vector2(3.0, 5.0)  # s getting out of sight
const SNEAK_S := 9.0  # s to come out somewhere else, then back to hunting
const CLOSE_FIRE := 140.0  # m: this near, it shoots whatever it was doing
const WEAVE := 12.0  # m either side of its line, in sight
const CEIL_PAD := 26.0  # m over the tallest roof (room to stand on it)
const CEIL_WARN := 30.0  # m under the ceiling: the warning
const BODY_TOP := 16.0  # m: the top of a machine above its feet
const FIRE_R := 350.0
const THINK := 0.3
const STAGGER_S := 7.0  # s: the AI's starts spread over this (not all charging from the whistle)

static var live: SimBout = null
static var chained := false  # (the second round's load: a test's --mission= doesn't send it back to the first)
const ROUND2_LINES := ["st_sim_contact_a", "st_sim_contact_b", "st_sim_duel_03", "st_sim_duel_c6", "st_sim_kill_01", "st_sim_kill_03", "st_sim_meout_02", "st_sim_meout_c7",
	"st_sim_out_01", "st_sim_out_02", "st_sim_out_03", "st_sim_out_c5", "st_sim_out_c6", "st_sim_out_c7", "st_sim_out_c8"]  # (each has a "_b" for round two)
static var wins := {"A": 0, "B": 0}  # the rounds won so far (kept across the two missions)

var m: Node
var s: Node
var city: SimCity
var cfg := {}
var st := {}  # cs | "ME" -> {team, hp (the torso's %), out, down, role, blade, think, cool, burst, gun, hands}
var running := false
var over := false
var winner := ""
var clock := 0.0
var _hud_t := 0.0
var _hurt_t := 0.0
var _board: CanvasLayer
var _lbl_score: RichTextLabel
var _lbl_me: Label
var _hit: Label
var _hit_t := 0.0
var _banner: Label
var _dim: ColorRect
var _tags := {}
var _said := {}  # radio lines said once a round
var _boot_t := -1.0  # s into the boot (-1: done)
var _down_t := -1.0  # s into the shutdown
var _mus: AudioStreamPlayer
var _sfx: AudioStreamPlayer
var _black: ColorRect
const BOOT_S := 5.0
const DOWN_S := 1.8
var asking := false  # (the planning minute: Kagari's question is up; the story's cues wait for it)
var _ask_t := 0.0
var _ask_box: PanelContainer
var _ask_lbl: Label
var plan := "mid"
var _way: Label3D
var _start := Vector3.ZERO
var _seen := {}  # a red machine -> in your sight right now (their tags and marks)
var _seen_t := 0.0
var _warned := false
var ceil_y := INF  # the laser ceiling (absolute)
var _ceil: MeshInstance3D
var _ceil_near := -1.0
var _ceil_warned := false
const ASK_S := 14.0  # s to answer before Kagari answers for you
const LEASH := 140.0  # m: how far you can go from your start line before the word
var _watch := "--sim-watch" in OS.get_cmdline_user_args()
var _shots := ""  # (tests: --sim-shots=DIR, a shot every 7 s for 36 s, then quit)
var _shot_at := 1.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sim-shots="):
			_shots = a.substr(12)


## The story's cue: [t, "simbout", "setup" | "go" | "next"].
static func cue(story, c: Array) -> void:
	match String(c[2]):
		"setup":
			if live == null:
				live = SimBout.new()
				live.m = story.m
				live.s = story
				story.m.add_child(live)
				MyMusic.hold(live)  # (the rounds' own music: the player's waits)
				live._setup(story.data["sim_bout"])
		"go":
			live.running = true
			live._unlock()
			live._restock()
			live._play_music("fight", -12.0, 1.0)
			if "--sim-drive" in OS.get_cmdline_user_args():
				live._drive()
			live._say_banner("ROUND %d" % int(live.cfg.get("round", 1)), TEAM_COL["A"], 1.4)
			LogBatch.out("SIMBOUT %.1f go" % live.m.mission_t)
		"ask":
			live._ask()
		"callbacks":
			live._callbacks()
		"next":
			live._next(String(c[3]) if c.size() > 3 else "")
		"home":
			live._home()


## The simulator's fit for the player (Training.fit_for: over the hangar's), {} for any other mission.
static func fit_for(id: String) -> Dictionary:
	match id:
		"intro_sim_1":
			return Livery.loadout("sim_shield")
		"intro_sim_2":
			return Livery.loadout("sim_sword")
	return {}


static func is_mission(id: String) -> bool:
	return id.begins_with("intro_sim_")


func _exit_tree() -> void:
	if live == self:
		live = null
	MeleeAI.player_off = false


func _setup(c: Dictionary) -> void:
	cfg = c
	clock = float(c.get("duration", 210.0))
	city = SimCity.new()
	m.world_root.add_child(city)
	city.build(Vector2(float(c["at"][0]), float(c["at"][1])))
	if "--simcity-probe" in OS.get_cmdline_user_args():
		_probe()
	if int(c.get("round", 1)) == 1:
		wins = {"A": 0, "B": 0}
	_make_ceiling()
	var teams: Dictionary = c["teams"]
	for k in teams:
		var td: Dictionary = teams[k]
		var edge := int(td["edge"])
		var cols: Array = td["cols"]
		var mem: Array = td["members"]
		for i in mem.size():
			var cs := String(mem[i])
			var at := city.start_at(int(cols[i]), edge)
			st[cs] = {"team": k, "hp": 100.0, "shield_hp": SHIELD_HP, "out": false, "down": false, "hands": ["", ""], "role": "gun", "blade": false, "think": randf_range(1.0, STAGGER_S), "cool": randf_range(0.5, 2.0), "burst": 0, "gun": 1}
			var face := 0.0 if edge > 0 else PI
			if cs == "ME":
				st[cs]["role"] = String(c.get("me_role", "shield"))
				m.player.pos = at
				m.player.yaw = face
				m.player.invuln = true
				_start = at
				continue
			var wm: Wingman = s.flight[cs]
			wm.pos = at
			wm.position = at
			wm.yaw = face
			wm.vel = Vector3.ZERO
			wm.story_park = false
			wm.story_post = at
			wm.story_face = face
			wm.story_alt = -1.0
			wm.hold_fire = true
			wm._immortal = true
			var hand_l := Livery.hand_of(wm.model.livery, 0)
			var hand_r := Livery.hand_of(wm.model.livery, 1)
			st[cs]["role"] = "sword" if "sword" in [hand_l, hand_r] else ("shield" if "shield" in [hand_l, hand_r] else ("long" if WeaponMeshes.two_handed(String(Livery.normalize(wm.model.livery).get("rifle", ""))) else "gun"))
			_make_tag(cs, wm, k)
			st[cs]["gun"] = 0 if hand_l == "gun" else 1
			st[cs]["hands"] = [hand_l, hand_r]
			_melee_for(wm, k == "B")
	m.weapons.pintle_lock = "SIM: ARMS ONLY"
	m.weapons.safe["pintles"] = true
	_unlock()  # (the planning minute: the guns work and nothing counts, step_round: the Developer 2026-11-07)
	if _watch:
		_out("ME", "")
	_make_board()
	_begin_boot()
	if "--sim-parts-test" in OS.get_cmdline_user_args():
		_parts_test()
	if "--sim-pass-test" in OS.get_cmdline_user_args():
		_pass_test()
	if "--sim-next-test" in OS.get_cmdline_user_args() and int(c.get("round", 1)) == 1:
		get_tree().create_timer(2.0).timeout.connect(func(): _next("intro_sim_2"))  # (tests: on to round two at once)
	if "--sim-move-test" in OS.get_cmdline_user_args():
		_move_test()
	if "--sim-shield-test" in OS.get_cmdline_user_args():
		_shield_test()
	LogBatch.out("SIMBOUT setup: round %d, %s" % [int(c.get("round", 1)), str(st.keys().map(func(x): return "%s %s" % [x, st[x]["role"]]))])


## Tests: how flat the ground is under a city at each spot of a coarse grid (the mission's "at" is picked from this).
func _probe() -> void:
	for z in range(-6000, 15001, 1500):
		var row := ""
		for x in range(-9000, 9001, 1500):
			var lo := INF
			var hi := -INF
			for dz in range(-400, 401, 100):
				for dx in range(-400, 401, 100):
					var h := Terrain.height(x + dx, z + dz)
					lo = minf(lo, h)
					hi = maxf(hi, h)
			row += " %4.0f" % (hi - lo)
		LogBatch.out("SIMCITY probe z %6d:%s" % [z, row])


## Every machine has a MeleeAI ready: team B's are the "hostile" ones, so the player's cuts and team A's reach them.
func _melee_for(wm: Wingman, b_team: bool) -> void:
	# (Wingman.update makes one at its first tick, usually already here)
	var fresh: bool = wm.melee == null
	var hm: MeleeAI = MeleeAI.of(wm) if fresh else wm.melee
	hm.hostile = b_team
	hm.sim = true
	hm.foe_pick = "any"
	hm.modes = ["foot", "boost"]
	hm.hp = 100000.0  # (the score's here: blade_on)
	wm.hostile = b_team
	wm.melee = hm
	if fresh:
		wm.add_child(hm)
	elif b_team:
		hm.add_to_group("sword_target")
	hm.setup("ROOKIE", "", String(wm.label if wm.label != "" else wm.callsign).to_lower())


func _unlock() -> void:
	if st.has("ME") and st["ME"]["out"]:
		return
	m.weapons.arms_lock = ""
	m.weapons.safe["arms"] = false
	m.weapons.pintle_lock = "SIM: ARMS ONLY"
	if m.weapons.use_pintles:
		m.weapons.use_pintles = false


func _shot_tick() -> void:
	if _shots == "" or m.mission_t < _shot_at:
		return
	_shot_at += 7.0
	DirAccess.make_dir_recursive_absolute(_shots)
	get_viewport().get_texture().get_image().save_png("%s/sim_%03d.png" % [_shots, int(m.mission_t)])
	if m.mission_t > 36.0:
		get_tree().quit()


func _process(dt: float) -> void:
	if _board != null:
		_board.visible = m == null or m.embark == null or not m.embark.busy()  # (the screens are still dark: the score comes up with the feed)
	_shot_tick()
	_boot_tick(dt)
	_seen_tick(dt)
	if asking:
		_ask_tick(dt)
	if not running and not over:
		_leash()
	if running and not st["ME"]["out"]:
		_limp("ME")
	_ceiling_tick()
	if _way != null and (m.player.pos.distance_to(_way.position) < 200.0 or clock < float(cfg.get("duration", 240.0)) - 70.0):
		_way.queue_free()
		_way = null
	if _hit != null:
		_hit_t -= dt
		_hit.visible = _hit_t > 0.0
	if not running or over:
		_update_board()
		return
	clock -= dt
	var left := _left()
	if int(left["A"]) == 0 or int(left["B"]) == 0 or clock <= 0.0:
		_finish(left)
		return
	for cs in st:
		if cs == "ME" or st[cs]["out"]:
			continue
		_ai(String(cs), dt)
	_update_board()


func _left() -> Dictionary:
	var left := {"A": 0, "B": 0}
	for cs in st:
		if not st[cs]["out"]:
			left[st[cs]["team"]] = int(left[st[cs]["team"]]) + 1
	return left


func _finish(left: Dictionary) -> void:
	over = true
	running = false
	if int(left["A"]) != int(left["B"]):
		winner = "A" if int(left["A"]) > int(left["B"]) else "B"
	else:
		winner = "tie"
	if winner != "tie":
		wins[winner] = int(wins[winner]) + 1
	m.weapons.arms_lock = "SIM HOLD"
	m.weapons.safe["arms"] = true
	for cs in st:
		if cs != "ME":
			var wm: Wingman = s.flight[cs]
			wm.puppet = null
			wm.hold_fire = true
			wm.story_post = wm.pos
	var r := int(cfg.get("round", 1))
	if r == 1:
		get_tree().create_timer(3.5).timeout.connect(func():
			if winner == "tie":
				_once("end", "st_sim_tie_ku")
			else:
				_once("end", "st_sim_won_01" if winner == "A" else "st_sim_lost_c5")
				_once("end2", "st_sim_won_c5" if winner == "A" else "st_sim_lost_03"))
	var said := "A DRAW" if winner == "tie" else ("YOUR TEAM WINS" if winner == "A" else "THE RED TEAM WINS")
	_play_music("", -12.0, 2.5)
	_result_card(r, said, TEAM_COL.get(winner, Color.WHITE), left)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sim-cardshot="):  # (tests: the result card, a shot, quit)
			await get_tree().create_timer(1.0).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(a.substr(15))
			get_tree().quit()
	LogBatch.out("SIMBOUT %.1f over: %s wins, left %s, rounds %s, %.0f s left on the clock" % [m.mission_t, winner, str(left), str(wins), clock])
	_update_board()


# --- the machines ---

func _pos(cs: String) -> Vector3:
	return m.player.pos if cs == "ME" else (s.flight[cs] as Wingman).pos


func _vel(cs: String) -> Vector3:
	return m.player.vel if cs == "ME" else (s.flight[cs] as Wingman).vel


func _yaw(cs: String) -> float:
	return m.player.yaw if cs == "ME" else (s.flight[cs] as Wingman).yaw


func _cs_of(slot: int) -> String:
	if slot == m.player.slot:
		return "ME"
	for cs in s.flight:
		if int((s.flight[cs] as Wingman).slot) == slot:
			return String(cs)
	return ""


func _cs_of_machine(x) -> String:
	if x == m.player:
		return "ME"
	for cs in s.flight:
		if s.flight[cs] == x:
			return String(cs)
	return ""


func _nearest_enemy(cs: String) -> String:
	var me := _pos(cs)
	var best := ""
	var bd := INF
	for o in st:
		if st[o]["team"] != st[cs]["team"] and not st[o]["out"]:
			var d := _pos(o).distance_to(me)
			if d < bd:
				bd = d
				best = o
	return best


func _sees(a: Vector3, b: Vector3) -> bool:
	return not city.blocks(a + Vector3(0, 12, 0), b + Vector3(0, 9, 0))


func _ai(cs: String, dt: float) -> void:
	var wm: Wingman = s.flight[cs]
	var e: Dictionary = st[cs]
	if bool(e["down"]):
		return  # (no legs under it: it lies there till it's finished off)
	_limp(cs)
	e["pass_cd"] = float(e.get("pass_cd", randf_range(PASS_CD.x * 0.5, PASS_CD.y))) - dt
	e["pass_t"] = float(e.get("pass_t", 0.0)) + dt
	e["think"] = float(e["think"]) - dt
	if float(e["think"]) <= 0.0:
		e["think"] = THINK
		_look(cs, wm, e)
		_ai_think(cs, wm, e)
	if bool(e["blade"]):
		wm.melee.foe_pick = "any"
	_shield_think(cs, wm, e)
	e["cool"] = float(e["cool"]) - dt
	var tgt := String(e.get("seen", ""))
	if tgt == "" or st[tgt]["out"]:
		return
	var tp := _pos(tgt)
	var d := wm.pos.distance_to(tp)
	if not _sees(wm.pos, tp):
		return
	if d < FIRE_R:
		_once("contact_" + String(e["team"]), "st_sim_contact_%s" % String(e["team"]).to_lower())
	if float(e["cool"]) <= 0.0 and d < (LONG_NONE if e["role"] == "long" else FIRE_R) and (String(e.get("mode", "hunt")) == "strike" or bool(e["blade"]) or d < CLOSE_FIRE):
		_ai_fire(wm, e, tgt, tp, d)


## What this pilot can make out for itself: the nearest in view (e["seen"]), and everything it knows (e["intel"]: enemy -> [where, when]).
func _look(cs: String, wm: Wingman, e: Dictionary) -> void:
	if not e.has("intel"):
		e["intel"] = {}
	var fwd := -Basis(Vector3.UP, wm.yaw).z
	var best := ""
	var bd := INF
	for o in st:
		if st[o]["team"] == e["team"] or st[o]["out"]:
			continue
		var q := _pos(String(o))
		var to := Vector3(q.x - wm.pos.x, 0.0, q.z - wm.pos.z)
		var d := to.length()
		if d > VIEW_R or (d > VIEW_NEAR and fwd.dot(to / maxf(d, 0.1)) < VIEW_COS) or not _sees(wm.pos, q):
			continue
		e["intel"][o] = [q, m.mission_t]
		if m.mission_t - float(e.get("call_t", -99.0)) >= CALL_S:
			e["call_t"] = m.mission_t
			_call_contact(cs, String(o), q)
		if d < bd:
			bd = d
			best = String(o)
	e["seen"] = best


## "Contact!" on the radio: the rest of the team get a rough idea, no better than what they've got themselves.
func _call_contact(cs: String, o: String, q: Vector3) -> void:
	for a in st:
		if a == cs or a == "ME" or st[a]["team"] != st[cs]["team"] or st[a]["out"]:
			continue
		var i: Dictionary = st[a].get("intel", {})
		if not i.has(o) or m.mission_t - float(i[o][1]) > 1.0:
			i[o] = [q + Vector3(randf_range(-CALL_ERR, CALL_ERR), 0, randf_range(-CALL_ERR, CALL_ERR)), m.mission_t]
			st[a]["intel"] = i


## Shot at: roughly where from.
func _heard(o: String, who: String, from: Vector3) -> void:
	if o == "ME":
		return
	var i: Dictionary = st[o].get("intel", {})
	i[who] = [from + Vector3(randf_range(-SHOT_ERR, SHOT_ERR), 0, randf_range(-SHOT_ERR, SHOT_ERR)), m.mission_t]
	st[o]["intel"] = i


## Where to think the enemy is: the freshest word of the nearest, or else a guess at some crossing in the middle of the city.
func _known_point(wm: Wingman, e: Dictionary) -> Vector3:
	var best := Vector3.INF
	var bs := INF
	var i: Dictionary = e.get("intel", {})
	for o in i:
		var age: float = m.mission_t - float(i[o][1])
		if st[o]["out"] or age > KNOWN_S:
			continue
		var sc: float = (i[o][0] as Vector3).distance_to(wm.pos) + age * 30.0
		if sc < bs:
			bs = sc
			best = i[o][0]
	if best.is_finite():
		return best
	if m.mission_t >= float(e.get("guess_t", -1.0)):
		e["guess_t"] = m.mission_t + randf_range(12.0, 20.0)
		e["guess"] = city.node_pos(Vector2i(randi_range(SimCity.N / 2 - 3, SimCity.N / 2 + 3), randi_range(SimCity.N / 2 - 2, SimCity.N / 2 + 2)))
	return e["guess"]


func _set_mode(e: Dictionary, mode: String, t: float) -> void:
	e["mode"] = mode
	e["mode_t"] = t
	e["spot_t"] = 0.0


## Cat and mouse: out, shoot, away, round, out again; a new place to be every few seconds, weaving while anyone can see it.
func _ai_move(wm: Wingman, e: Dictionary, tp: Vector3, sees: bool) -> void:
	var mode := String(e.get("mode", "hunt"))
	e["mode_t"] = float(e.get("mode_t", 0.0)) - THINK
	var t := float(e["mode_t"])
	var k := 1.6 if e["role"] in ["long", "shield"] else 1.0  # (the guns that can stand it stay out a little longer)
	match mode:
		"hunt", "sneak":
			if sees:
				e["struck_at"] = wm.pos
				_set_mode(e, "strike", randf_range(STRIKE_S.x, STRIKE_S.y) * k)
			elif mode == "sneak" and t <= 0.0:
				_set_mode(e, "hunt", 0.0)
		"strike":
			if t <= 0.0:
				_set_mode(e, "break", randf_range(BREAK_S.x, BREAK_S.y))
		"break":
			if t <= 0.0:
				_set_mode(e, "sneak", SNEAK_S)
	e["spot_t"] = float(e.get("spot_t", 0.0)) - THINK
	var spot: Vector3 = e.get("spot", Vector3.INF)
	if float(e["spot_t"]) <= 0.0 or not spot.is_finite() or Vector2(spot.x - wm.pos.x, spot.z - wm.pos.z).length() < 22.0:
		spot = _pick_spot(wm, e, tp)
		e["spot"] = spot
		e["spot_t"] = randf_range(SPOT_S.x, SPOT_S.y)
	var to := Vector3(spot.x - wm.pos.x, 0.0, spot.z - wm.pos.z)
	if sees and to.length() > 30.0:
		spot += to.normalized().cross(Vector3.UP) * sin(m.mission_t * 1.6 + float(e.get("phase", 0.0))) * WEAVE
	wm.story_post = spot


## The next crossing to go to, by what it's up to: to a line of fire at its range (strike), out of sight and further off (break),
## a line of fire from somewhere new (sneak), toward the last word (hunt). Never bunching up with its own side.
func _pick_spot(wm: Wingman, e: Dictionary, tp: Vector3) -> Vector3:
	if not e.has("phase"):
		e["phase"] = randf() * TAU
	var mode := String(e.get("mode", "hunt"))
	var band: Vector2 = WANT_R.get(e["role"], WANT_R["gun"])
	var from: Vector3 = e.get("struck_at", wm.pos)
	var n: Vector2i = city._node_of(wm.pos)
	var here := city.node_pos(n)
	var offs: Array = [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	if Vector2(wm.pos.x - here.x, wm.pos.z - here.z).length() > 40.0:  # (between two crossings: along this street only)
		offs = [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0)] if absf(wm.pos.x - here.x) > absf(wm.pos.z - here.z) else [Vector2i.ZERO, Vector2i(0, 1), Vector2i(0, -1)]
	var last: Vector3 = e.get("spot", Vector3.INF)
	var best := here
	var bs := -INF
	for off: Vector2i in offs:
		var c := n + off
		if c.x < 0 or c.y < 0 or c.x > SimCity.N or c.y > SimCity.N:
			continue
		var q := city.node_pos(c)
		var dq := q.distance_to(tp)
		var see := not city.blocks(q + Vector3(0, 12, 0), tp + Vector3(0, 9, 0))
		var sc := randf() * 0.6
		match mode:
			"strike":
				sc += (1.2 if see else 0.0) - absf(dq - clampf(dq, band.x, band.y)) / SimCity.CELL * 2.0
			"break":
				sc += (3.0 if not see else 0.0) + clampf((dq - tp.distance_to(wm.pos)) / SimCity.CELL, -1.0, 1.0)
			"sneak":
				sc += (1.6 if see else 0.0) + clampf(q.distance_to(from) / SimCity.CELL * 0.8, 0.0, 2.0) - absf(dq - clampf(dq, band.x, band.y * 1.3)) / SimCity.CELL
			_:
				sc -= absf(dq - clampf(dq, band.x, band.y)) / SimCity.CELL * 1.2 - (0.4 if not see else 0.0)
		if last.is_finite() and q.distance_to(last) < 20.0:
			sc -= 0.7
		for o in st:
			if st[o] != e and st[o]["team"] == e["team"] and not st[o]["out"] and (st[o].get("spot", Vector3.INF) as Vector3).distance_to(q) < 90.0:
				sc -= 1.0
		if sc > bs:
			bs = sc
			best = q
	return best


func _ai_think(cs: String, wm: Wingman, e: Dictionary) -> void:
	var tgt := String(e.get("seen", ""))
	var sees: bool = tgt != "" and not st[tgt]["out"]
	var tp := _pos(tgt) if sees else _known_point(wm, e)
	var d := wm.pos.distance_to(tp)
	if sees:
		e["round"] = true  # (found: no more of the flanking route)
	if e["role"] == "sword":
		_sword_think(cs, wm, e, tp, d if sees else INF, sees)
		if bool(e["blade"]):
			return
	var to := tp - wm.pos
	if e["role"] == "sword" and not bool(e.get("round", false)):
		var side := int(city.centre.y < wm.pos.z)  # (their start edge: 1 south, 0 north)
		var way := Vector3(city.centre.x + FLANK_X * SimCity.CELL, wm.pos.y, city.centre.y + (-1.0 if side == 1 else 1.0) * 2.0 * SimCity.CELL)
		if Vector2(way.x - wm.pos.x, way.z - wm.pos.z).length() < 120.0 or m.mission_t > float(e.get("flank_end", 70.0)):
			e["round"] = true
		else:
			wm.story_post = city.next_node(wm.pos, way)
			var go0 := wm.story_post - wm.pos
			if go0.length() > 1.0:
				wm.story_face = atan2(-go0.x, -go0.z)
			return
	_ai_move(wm, e, tp, sees)
	if sees:
		wm.story_face = atan2(-to.x, -to.z)
	else:
		var go := wm.story_post - wm.pos
		if go.length() > 1.0:
			wm.story_face = atan2(-go.x, -go.z)


## A sword-carrier's sword: a cut if someone's close enough, a fly-by down a clear street now and then; its gun doesn't stop for either (_ai).
func _sword_think(cs: String, wm: Wingman, e: Dictionary, tp: Vector3, d: float, sees: bool) -> void:
	if not _can_blade(wm, e):
		if bool(e["blade"]):
			_blade_off(cs, wm, e)
		return
	if bool(e["blade"]):
		if String(e.get("how", "")) == "pass":
			var run: Dictionary = wm.melee._run
			var hv := Vector3(wm.vel.x, 0, wm.vel.z)
			var wall := hv.length() > 5.0 and city.blocks(wm.pos + Vector3(0, 8, 0), wm.pos + Vector3(0, 8, 0) + hv.normalized() * PASS_LOOK)
			if (bool(run.get("passed", false)) and d > PASS_OFF) or float(e["pass_t"]) > PASS_MAX_S or wall:
				_blade_off(cs, wm, e)
				if d < CUT_R:
					_blade_on(cs, wm, e, "foot", d)
		elif d > CUT_OFF:
			_blade_off(cs, wm, e)
		return
	if d < CUT_R:
		_blade_on(cs, wm, e, "foot", d)
		return
	if float(e["pass_cd"]) > 0.0 or d < PASS_R.x or d > PASS_R.y or not sees or wm.propellant < PASS_FUEL:
		return
	var to := (tp - wm.pos).normalized()
	var beyond := tp + Vector3(to.x, 0, to.z) * PASS_OFF * 1.5
	if not city.blocks(wm.pos + Vector3(0, 8, 0), beyond + Vector3(0, 8, 0)):
		_blade_on(cs, wm, e, "pass", d)


func _blade_on(cs: String, wm: Wingman, e: Dictionary, how: String, d: float) -> void:
	e["blade"] = true
	e["how"] = how
	e["pass_t"] = 0.0
	e["round"] = true  # (it's found the fight: no going back to the flanking route after)
	wm.melee.modes = ["noe"] if how == "pass" else ["foot", "boost"]
	wm.story_post = Vector3.INF
	wm.hold_fire = true
	wm.puppet = wm.melee
	LogBatch.out("SIMBOUT %.1f %s: %s (%.0f m)" % [m.mission_t, cs, "NOE fly-by, gun and sword" if how == "pass" else "the sword, up close", d])
	if st.has("03") and st.has("C6") and _pos("03").distance_to(_pos("C6")) < DUEL_R:
		_once("duel", "st_sim_duel_03")
		_once("duel2", "st_sim_duel_c6")


## Back to walking and shooting.
func _blade_off(cs: String, wm: Wingman, e: Dictionary) -> void:
	if String(e.get("how", "")) == "pass":
		e["pass_cd"] = randf_range(PASS_CD.x, PASS_CD.y)
	e["blade"] = false
	wm.puppet = null
	wm.melee._disengage("sim")
	wm.noe = false
	wm.story_post = wm.pos


func _ai_fire(wm: Wingman, e: Dictionary, tgt: String, tp: Vector3, d: float) -> void:
	var i := _fire_arm(wm, e)
	if i < 0:
		e["cool"] = 1.0  # (nothing left to shoot with)
		return
	var from: Vector3 = wm.pos + Basis(Vector3.UP, wm.yaw) * Vector3(-5.5 if i == 0 else 5.5, 11.0, -6.0)
	if wm.model != null and wm.model.is_inside_tree():
		from = wm.model.rifle_muzzle(i) + Game.origin
		wm.model.fire_rifle(i, true)
	var long_gun: bool = e["role"] == "long"
	var spread := (0.006 if long_gun else 0.022) * (4.0 if long_gun and float(wm.parts["l_arm"]) * float(wm.parts["r_arm"]) <= 0.0 else 1.0)  # (a two-handed gun, one-handed)
	if int(e["burst"]) == 0:
		e["aim"] = Vector2(randf_range(-4.0, 4.0), randf_range(3.0, 15.0))  # (a burst goes at some part of it: the limbs get hit too)
	var off: Vector2 = Vector2(0.0, 2.0) if bool(st[tgt]["down"]) else e["aim"]
	var aim := tp + (tp - wm.pos).normalized().cross(Vector3.UP) * off.x + Vector3(0, off.y, 0) + _vel(tgt) * (d / Weapons.BULLET_SPEED) * randf_range(0.6, 1.0)
	var dir := ((aim - from).normalized() + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spread).normalized()
	var col: Color = Color(String(cfg["teams"][e["team"]]["colour"]))
	m.weapons._spawn(from, dir * Weapons.BULLET_SPEED + wm.vel, 1.0, 0.0, 1.0, false, wm.slot, Color(col.r, col.g, col.b, 0.5), 2.6)
	if Game.sfx:
		Game.sfx.play("rifle", -9.0, 0.08, from.distance_to(m.player.pos), 1.0, 300.0)
	e["burst"] = int(e["burst"]) + 1
	e["shots"] = int(e.get("shots", 0)) + 1
	if long_gun:
		e["burst"] = 0
		e["cool"] = randf_range(0.55, 0.9)  # (single aimed rounds)
	elif int(e["burst"]) >= 6:
		e["burst"] = 0
		e["cool"] = randf_range(0.7, 1.6)
	else:
		e["cool"] = 1.0 / 14.0


# --- the rounds (Weapons._tracer_step, every round of the sortie) ---

## A round's step from a to b. True: it's done (struck something).
func step_round(t: Dictionary, a: Vector3, b: Vector3, dt: float) -> bool:
	var who0 := "ME" if bool(t.get("mine", false)) else _cs_of(int(t.get("by", 0)))  # (your own rounds carry no slot: they never scored before, note #17)
	var half := DRAG_HALF * (2.5 if who0 != "" and st.has(who0) and st[who0]["role"] == "long" else 1.0)
	t["vel"] = (t["vel"] as Vector3) * pow(0.5, dt / half)
	if (t["vel"] as Vector3).length() < SPENT:
		return true
	var gh := Terrain.height(b.x, b.z)
	var stop := b
	var wall := city.trace(a, b) if city != null else Vector3.INF
	if wall != Vector3.INF:
		stop = wall
	var who := who0
	if running and who != "" and st.has(who):  # (before the word: rounds hit walls and nothing else)
		var seg := a.distance_to(stop)
		for o in st:
			if st[o]["team"] == st[who]["team"] or st[o]["out"]:
				continue
			var q := _pos(o)
			var base := q + Vector3(0, Prologue.TSF_LO, 0)
			if Vector2(base.x - stop.x, base.z - stop.z).length() > seg + 30.0:
				continue
			var cp := Geometry3D.get_closest_points_between_segments(a, stop, base, q + Vector3(0, PRONE_HI if bool(st[o]["down"]) else Prologue.TSF_HI, 0))
			if (cp[0] as Vector3).distance_to(cp[1]) < HIT_R:
				_round_on(String(o), who, cp[0], t)
				return true
	if wall != Vector3.INF:
		_puff(wall, (b - a).normalized())
		return true
	if b.y < gh:
		return true  # (the bare ground: no sparks, it flashed all over the city, note #15)
	return false


func _round_on(o: String, who: String, at: Vector3, t: Dictionary) -> void:
	var from := (t["start"] as Vector3)
	var dist := from.distance_to(at)
	var way := (at - from).normalized()
	var mine := who == "ME"
	var fwd := -Basis(Vector3.UP, _yaw(o)).z
	var facing := fwd.dot(-way)
	_heard(o, who, from)
	if String(st[o].get("mode", "hunt")) in ["hunt", "sneak"] and randf() < 0.5:
		_set_mode(st[o], "break", randf_range(BREAK_S.x, BREAK_S.y))  # (caught in the open: out of there, as often as not)
	var long_gun: bool = st[who]["role"] == "long"
	var k := 1.0 - clampf((dist - (LONG_FULL if long_gun else RANGE_FULL)) / ((LONG_NONE - LONG_FULL) if long_gun else (RANGE_NONE - RANGE_FULL)), 0.0, 1.0)
	var dmg := DMG_ROUND * k * k * (LONG_DMG if long_gun else 1.0)
	if facing >= FRONT_COS:
		_fired_on(o)
		if _shield_up(o):
			_clang(at, way, mine)
			_shield_wear(o, dmg, at, mine)
			return
	if randf() > k:
		_clang(at, way, mine)  # (slow and spent: it bounces off)
		if who == "ME":
			_mark("GLANCED OFF", Color(0.7, 0.75, 0.8))
		return
	_sparks(at, way, 2)
	if who == "ME" and Game.sfx and Time.get_ticks_msec() - _ric_ms > 70:
		_ric_ms = Time.get_ticks_msec()
		Game.sfx.play("claw_hit", -12.0, 0.05, 0.0)
	var part := _hit_part(o, _zone(o, at, way), dmg, who, at, facing)
	if who == "ME" and not st[o]["out"]:
		_mark("HIT  %s  %s  %d %%" % [_name_of(o), PilotMech.PART_NAMES[part], ceili(100.0 * float(_parts_of(o)[part]) / float(PilotMech.PART_MAX[part]))], TEAM_COL["B"])


## A round from the front at an AI's shield-carrier: it'll have the shield up, a beat later.
func _fired_on(o: String) -> void:
	var e: Dictionary = st[o]
	if o == "ME" or e["role"] != "shield":
		return
	e["fired_t"] = m.mission_t
	if float(e.get("react_at", -1.0)) < 0.0:
		e["react_at"] = m.mission_t + randf_range(SHIELD_REACT.x, SHIELD_REACT.y)


## The AI's shield: up under fire from the front or with a sword near, down again when it's quiet.
func _shield_think(cs: String, wm: Wingman, e: Dictionary) -> void:
	if e["role"] != "shield" or wm.shield == null:
		return
	var blade := false
	for o in st:
		if st[o]["team"] != e["team"] and not st[o]["out"] and st[o]["role"] == "sword" and _pos(o).distance_to(wm.pos) < SHIELD_BLADE_R:
			blade = true
			break
	if blade and float(e.get("react_at", -1.0)) < 0.0:
		e["react_at"] = m.mission_t + randf_range(SHIELD_REACT.x, SHIELD_REACT.y)
	if not blade and m.mission_t - float(e.get("fired_t", -99.0)) >= SHIELD_HOLD:
		e["react_at"] = -1.0
	elif float(e.get("react_at", -1.0)) >= 0.0 and m.mission_t >= float(e["react_at"]):
		wm.shield.show_t = 0.2


## Bulletproof, but every round stopped wears it; worn through, it's ruined and thrown aside.
func _shield_wear(o: String, dmg: float, at: Vector3, mine: bool) -> void:
	var e: Dictionary = st[o]
	e["shield_hp"] = float(e["shield_hp"]) - dmg
	MechV3.shield_wear(m.player_model if o == "ME" else (s.flight[o] as Wingman).model, 1.0 - float(e["shield_hp"]) / SHIELD_HP)
	if mine:
		_mark("%s'S SHIELD  %d %%" % [_name_of(o), maxi(ceili(float(e["shield_hp"]) * 100.0 / SHIELD_HP), 0)], Color(0.7, 0.75, 0.8))
	if float(e["shield_hp"]) <= 0.0:
		_knock_shield(o, at, true)


func _shield_up(o: String) -> bool:
	if o == "ME":
		var sh = m.get("shield")
		return sh != null and bool(sh.get("blocking")) and float(sh.get("broken_t")) <= 0.0
	var wm: Wingman = s.flight[o]
	return wm.shield != null and bool(wm.shield.up)


func _parts_of(o: String) -> Dictionary:
	return m.player.parts if o == "ME" else (s.flight[o] as Wingman).parts


## Which part a blow at `at`, travelling `way`, lands on: by its height and side on the machine. From the flank the near arm covers the body.
func _zone(o: String, at: Vector3, way: Vector3) -> String:
	if bool(st[o]["down"]):
		return "torso"
	var b := Basis(Vector3.UP, _yaw(o)).inverse()
	var l: Vector3 = b * (at - _pos(o))
	var w: Vector3 = b * way
	if absf(w.x) > 0.7:
		var near := "l_" if w.x > 0.0 else "r_"
		if l.y < LEG_TOP:
			return near + "leg"
		return near + "arm" if randf() < 0.5 else "torso"
	var side := "l_" if l.x < 0.0 else "r_"
	if absf(l.x) > ARM_X and l.y > ARM_LOW:
		return side + "arm"
	return side + "leg" if l.y < LEG_TOP else "torso"


## A blow on a part, the same for every machine: PilotMech's rules on the real parts (the HUD's diagram, the model's lost limbs and the
## walking all read them). The torso's left at 1 (the real game's kill stays out of it: _out is what counts here). What it landed on.
func _hit_part(o: String, part: String, amount: float, who: String, at: Vector3, facing := 0.0, armoured := true) -> String:
	var e: Dictionary = st[o]
	var p := _parts_of(o)
	if part != "torso" and float(p[part]) <= 0.0:
		part = "torso"  # (nothing left there: on into the hull)
	if part == "torso" and armoured and not bool(e["down"]):
		amount *= PilotMech.CHEST_ARMOUR if facing > 0.35 else (PilotMech.BACK_VULN if facing < -0.3 else 1.0)
	var was := float(p[part])
	var now := was - amount
	if part.ends_with("_leg") and was > PilotMech.LEG_FLOOR and now < PilotMech.LEG_FLOOR:
		now = PilotMech.LEG_FLOOR  # (a sound leg hangs on, dragging)
	if o == "ME":
		m.player.jolt.emit(0.25)
	if part == "torso":
		p[part] = maxf(now, 1.0)
		e["hp"] = maxf(now, 0.0) * 100.0 / float(PilotMech.PART_MAX["torso"])
		_tag_update(o)
		if now <= 0.0:
			_out(o, who)
		return part
	p[part] = maxf(now, 0.0)
	_tag_update(o)
	if now <= 0.0 and was > 0.0:
		_limb_lost(o, part, at)
	return part


func _toast(text: String) -> void:
	if m.hud and m.hud.has_method("toast"):
		m.hud.toast(text)


## An arm or leg shot off.
func _limb_lost(o: String, part: String, at: Vector3) -> void:
	var e: Dictionary = st[o]
	var p := _parts_of(o)
	_sparks(at, Vector3.UP, 20)
	if Game.sfx:
		Game.sfx.play("metal_twist", -2.0, 0.08, at.distance_to(m.player.pos))
	LogBatch.out("SIMBOUT %.1f %s lost %s" % [m.mission_t, o, part])
	var i := 0 if part.begins_with("l_") else 1
	if part.ends_with("_leg"):
		p[part.replace("_leg", "_jump")] = 0.0  # (the hip's jump unit goes with it)
		if float(p["l_leg"]) <= 0.0 and float(p["r_leg"]) <= 0.0:
			_legs_gone(o)
		return
	var held: String = String(Livery.hand_of(m.player_model.livery, i)) if o == "ME" else String(e["hands"][i])
	if held == "shield":
		_knock_shield(o, at)
	if o != "ME" and held == "sword" and e["role"] == "sword":
		e["role"] = "gun"
		_bladeless(o)


func _bladeless(o: String) -> void:
	var wm: Wingman = s.flight[o]
	st[o]["blade"] = false
	wm.puppet = null
	wm.melee.engaged = false


## Both legs off: no walking and no flying. The AI goes over where it stood; you stay where you are, still able to shoot.
func _legs_gone(o: String) -> void:
	if o == "ME":
		m.player.jump_lost = true
		m.player.hover = false
		return
	var wm: Wingman = s.flight[o]
	_bladeless(o)
	st[o]["down"] = true
	wm.jump_lost = true
	wm.stay_down = true  # (not up again, and no bailing out: Wingman._clear_up)
	wm.story_post = wm.pos
	wm.knock_down("LEGS")


## A leg dragging or gone: a crawl (every machine's the same; the Wingman and the player only slow for one at its floor).
func _limp(o: String) -> void:
	var p := _parts_of(o)
	var l := float(p["l_leg"]) > PilotMech.LEG_FLOOR
	var r := float(p["r_leg"]) > PilotMech.LEG_FLOOR
	if (l and r) or (o == "ME" and not m.player.grounded):
		return
	var mech = m.player if o == "ME" else s.flight[o]
	var h := Vector2(mech.vel.x, mech.vel.z).limit_length(PilotMech.RUN_SPEED * (PilotMech.CRIPPLE_ONE if l or r else PilotMech.CRIPPLE_BOTH))
	mech.vel.x = h.x
	mech.vel.z = h.y


## Which arm an AI fires with: its gun's, else the other if that holds a gun too (a two-handed gun: either). -1: nothing to shoot with.
func _fire_arm(wm: Wingman, e: Dictionary) -> int:
	var a := int(e["gun"])
	if float(wm.parts["l_arm" if a == 0 else "r_arm"]) > 0.0:
		return a
	var b := 1 - a
	if float(wm.parts["l_arm" if b == 0 else "r_arm"]) > 0.0 and (e["role"] == "long" or e["hands"][b] == "gun"):
		return b
	return -1


## A sword needs its arm and two good legs under it.
func _can_blade(wm: Wingman, e: Dictionary) -> bool:
	var i: int = 0 if e["hands"][0] == "sword" else 1
	return float(wm.parts["l_arm" if i == 0 else "r_arm"]) > 0.0 and float(wm.parts["l_leg"]) > PilotMech.LEG_FLOOR and float(wm.parts["r_leg"]) > PilotMech.LEG_FLOOR


## A TSF blade landed (MeleeAI._hurt, _hit_player, sword_hit): `on` the Wingman or the player. On a raised shield from the
## front: the shield's knocked away for the round. Anywhere else: on the part it landed on, past the armour (the same for everyone).
func blade_on(x, at: Vector3, by: Node = null) -> void:
	var o := _cs_of_machine(x)
	if o == "" or not st.has(o) or st[o]["out"]:
		return
	var who := ""
	if by is MeleeAI:
		who = _cs_of_machine((by as MeleeAI).w)
	else:
		who = "ME"  # (the player's cut: MeleeAI.sword_hit)
	var way := (at - _pos(o))
	way.y = 0.0
	var fwd := -Basis(Vector3.UP, _yaw(o)).z
	if fwd.dot(way.normalized()) >= FRONT_COS and _shield_up(o):
		_knock_shield(o, at)
		return
	_sparks(at, Vector3.UP, 16)
	if Game.sfx:
		Game.sfx.play("sword_clang", 2.0, 0.1, at.distance_to(m.player.pos))
	var part := _zone(o, at, (_pos(o) + Vector3(0, 9.0, 0) - at).normalized())
	if float(_parts_of(o)[part]) <= 0.0:
		part = "torso"
	_hit_part(o, part, CUT_TORSO if part == "torso" else CUT_LIMB, who, at, 0.0, false)


func _knock_shield(o: String, at: Vector3, worn := false) -> void:
	var mo: MechModel = m.player_model if o == "ME" else (s.flight[o] as Wingman).model
	if worn:
		ShieldBlock.melt(mo, at)
	else:
		MechV3.set_shield(mo, false)
		mo.shield_gone = true
		mo.shield_block = false
		mo.shield_broken = false
		mo._hands_state()
	if o == "ME":
		var sh = m.get("shield")
		if sh != null:
			sh.set("melted", true)
			sh.set("blocking", false)
	else:
		var wm: Wingman = s.flight[o]
		wm.shield.up = false
		st[o]["role"] = "gun"
	_sparks(at, Vector3.UP, 24)
	if Game.sfx:
		Game.sfx.play("sword_clang", 4.0, 0.1, at.distance_to(m.player.pos))
	LogBatch.out("SIMBOUT %.1f %s's shield %s" % [m.mission_t, o, "worn through, cast aside" if worn else "knocked away"])


func _out(o: String, who: String) -> void:
	var e: Dictionary = st[o]
	e["out"] = true
	e["hp"] = 0.0
	LogBatch.out("SIMBOUT %.1f %s OUT%s, %s" % [m.mission_t, o, " (by %s)" % who if who != "" else "", str(_left())])
	if o == "ME":
		_once("me_out", "st_sim_meout_02" if st.has("02") and not st["02"]["out"] else "st_sim_meout_c7")
	else:
		_once("out_" + o, "st_sim_out_" + o.to_lower())
	if who == "ME":
		_once("me_kill", "st_sim_kill_01" if not st["01"]["out"] else "st_sim_kill_03")
		m.kills += 1
		m.hud.kills = m.kills
		_mark("%s IS OUT" % _name_of(o), Color(1.0, 0.85, 0.3), 2.0)
	if o == "ME":
		MeleeAI.player_off = true
		m.weapons.arms_lock = "SIM: YOU'RE OUT"
		m.weapons.safe["arms"] = true
		m.player.input_enabled = false  # (powered down where it stands: the Developer 2026-11-06)
		clock = minf(clock, AFTER_OUT_S)
		if _dim != null:
			_dim.visible = true
		_say_banner("MACHINE DISABLED", Color(1.0, 0.55, 0.3), 3.0)
		return
	var wm: Wingman = s.flight[o]
	wm.puppet = null
	wm.melee.sim_out = true
	wm.melee.engaged = false
	wm.hold_fire = true
	wm.story_post = wm.pos
	_sparks(wm.pos + Vector3(0, 10, 0), Vector3.UP, 12)
	# (the simulator takes it off the board)
	var tw := wm.create_tween()
	tw.tween_interval(1.0)
	tw.tween_callback(func(): wm.visible = false)


# --- the laser ceiling ---

func _make_ceiling() -> void:
	var top := -INF
	for b: AABB in city._boxes:
		top = maxf(top, b.end.y)
	ceil_y = top + CEIL_PAD
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE * SimCity.N * SimCity.CELL * 3.0
	_ceil = MeshInstance3D.new()
	_ceil.mesh = pm
	var mt := ShaderMaterial.new()
	mt.shader = load("res://shaders/sim_ceiling.gdshader")
	_ceil.material_override = mt
	_ceil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ceil.visible = false  # (till the city's up)
	m.world_root.add_child(_ceil)
	_ceil.position = Vector3(city.centre.x, ceil_y, city.centre.y)
	LogBatch.out("SIMBOUT laser ceiling at y %.0f (%.0f m over the tallest roof)" % [ceil_y, CEIL_PAD])


func _ceiling_tick() -> void:
	if _ceil == null:
		return
	var gap: float = ceil_y - (m.player.pos.y + BODY_TOP)
	var near := snappedf(clampf(1.0 - gap / 200.0, 0.0, 1.0), 0.02)
	if near != _ceil_near:
		_ceil_near = near
		(_ceil.material_override as ShaderMaterial).set_shader_parameter("near", near * near)
	if not running or over:
		return
	if not st["ME"]["out"] and gap < CEIL_WARN:
		_mark("LASER CEILING", Color(1.0, 0.25, 0.15), 0.3)
		if not _ceil_warned and Game.sfx and Game.sfx.has("laser_warn"):
			Game.sfx.play("laser_warn", -4.0, 0.0, 0.0)
		_ceil_warned = true
	elif gap > CEIL_WARN + 20.0:
		_ceil_warned = false
	for cs in st:
		if not st[cs]["out"] and _pos(String(cs)).y + BODY_TOP > ceil_y:
			_lased(String(cs))


## Through the ceiling: shot out of the sky from the horizon, out of the round.
func _lased(o: String) -> void:
	var at := _pos(o) + Vector3(0, 10, 0)
	var dir := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
	var from := at + dir * 2500.0 + Vector3(0, -120.0, 0)
	_beam(from, at)
	_sparks(at, Vector3.UP, 30)
	if Game.sfx:
		Game.sfx.play("sword_clang", 4.0, 0.1, at.distance_to(m.player.pos))
	LogBatch.out("SIMBOUT %.1f %s through the laser ceiling at y %.0f" % [m.mission_t, o, _pos(o).y])
	_out(o, "")
	if o == "ME":
		_say_banner("LASERED", Color(1.0, 0.3, 0.2), 3.0)


func _beam(from: Vector3, to: Vector3) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = 1.6
	cm.bottom_radius = 1.6
	cm.height = from.distance_to(to)
	cm.radial_segments = 6
	cm.rings = 1
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mt.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mt.albedo_color = Color(1.0, 0.3, 0.15, 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mt
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.world_root.add_child(mi)
	var y := (to - from).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	mi.transform = Transform3D(Basis(x, y, x.cross(y)), (from + to) * 0.5)
	var tw := mi.create_tween()
	tw.tween_property(mt, "albedo_color:a", 0.0, 0.5)
	tw.tween_callback(mi.queue_free)


func _puff(at: Vector3, n: Vector3) -> void:
	if at.distance_to(m.player.pos) < 350.0:
		_sparks(at, -n, 1)


func _sparks(at: Vector3, n: Vector3, count: int) -> void:
	if Game.gore == null:
		return
	for _i in count:
		Game.gore.spark(at, (n + Vector3(randf_range(-0.8, 0.8), randf_range(0.0, 0.9), randf_range(-0.8, 0.8))).normalized() * randf_range(15.0, 40.0))


func _clang(at: Vector3, way: Vector3, mine: bool) -> void:
	_sparks(at, -way, 1)
	if Game.sfx and Time.get_ticks_msec() - _ric_ms > 90:
		_ric_ms = Time.get_ticks_msec()
		Game.sfx.play("ricochet" if Game.sfx.has("ricochet") else "claw_hit", -10.0 if mine else -13.0, 0.15, at.distance_to(m.player.pos))


var _ric_ms := 0


## The guns' convergence (Weapons._find_aim_point): the enemy under the reticle, else the wall or ground it's on. Without it a
## hand gun 6 m off the view's centre shot past anything close, the reticle dead on it.
func aim_point(eye: Vector3, d: Vector3, reach: float) -> Vector3:
	var best := Vector3.INF
	var bt := INF
	for o in st:
		if st[o]["out"] or st[o]["team"] == "A":
			continue
		var mid := _pos(o) + Vector3(0, 9.0, 0)
		var t := (mid - eye).dot(d)
		if t > 0.0 and t < bt and (eye + d * t).distance_to(mid) < 9.0 + t * 0.012:
			bt = t
			best = eye + d * t  # (at the machine's range, where the reticle is: an arm or a leg can be aimed at)
	if best != Vector3.INF:
		return best
	var far := eye + d * reach
	var wall := city.trace(eye, far) if city != null else Vector3.INF
	return wall if wall != Vector3.INF else far


## The word's given: what you fired off in the planning minute given back.
func _restock() -> void:
	for g: Dictionary in m.weapons.guns["arms"]:
		if g.has("mag"):
			g["left"] = mini(int(g["mag"]), int(g["ammo"]))
			g["spare"] = maxi(int(g["ammo"]) / maxi(int(g["mag"]), 1) - 1, 0)
			g["reload"] = 0.0
	m.weapons._racks_synced = false


## The planning minute: Kagari's question, on the screen, with the mouse still flying the machine: 8 or 9 (1 and 2 are the safeties).
func _ask() -> void:
	asking = true
	_ask_t = 0.3 if _watch or "--sim-drive" in OS.get_cmdline_user_args() else ASK_S
	var r := int(cfg.get("round", 1))
	_ask_box = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.04, 0.05, 0.88)
	sb.border_color = TEAM_COL["A"]
	sb.set_border_width_all(2)
	sb.set_content_margin_all(12)
	_ask_box.add_theme_stylebox_override("panel", sb)
	_ask_box.set_anchors_preset(Control.PRESET_CENTER)
	_ask_box.position = Vector2(-300, 70)
	_ask_box.custom_minimum_size = Vector2(600, 0)
	_board.add_child(_ask_box)
	_ask_lbl = Label.new()
	_ask_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ask_lbl.add_theme_font_size_override("font_size", 20)
	_ask_lbl.text = ("YOUR CALL\n[8]  STAY AT KAGARI'S SHOULDER\n[9]  EAST SIDE WITH HAYABUSA") if r == 1 else ("YOUR CALL\n[8]  COVER KAGARI\n[9]  COVER HAYABUSA ON THE EAST SIDE")
	_ask_box.add_child(_ask_lbl)
	if "--sim-warmtest" in OS.get_cmdline_user_args():
		_key(KEY_W, true)
		get_tree().create_timer(1.0).timeout.connect(func(): _key(KEY_9, true))


func _ask_tick(dt: float) -> void:
	_ask_t -= dt
	if _ask_t <= 0.0:
		_answer(0)


func _input(e: InputEvent) -> void:
	if asking and e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_8, KEY_9]:
		get_viewport().set_input_as_handled()
		_answer(0 if e.keycode == KEY_8 else 1)


func _answer(i: int) -> void:
	asking = false
	s._quiet_t = 0.0
	if "--sim-warmtest" in OS.get_cmdline_user_args():
		LogBatch.out("SIMBOUT warm test: %.0f m from the start line, arms safe %s, C5 %d %%" % [Vector2(m.player.pos.x - _start.x, m.player.pos.z - _start.z).length(), str(m.weapons.safe["arms"]), int(st["C5"]["hp"])])
	plan = "east" if i == 1 else "mid"
	if _ask_box != null:
		_ask_box.queue_free()
		_ask_box = null
	var r := int(cfg.get("round", 1))
	LogBatch.out("SIMBOUT plan: %s" % plan)
	s._say("st_sim_me_%s%d" % [plan, r])  # (you answer, in your own voice)
	if plan == "mid":
		s._say("st_sim_01_mid%d" % r)
		return
	s._say("st_sim_03_east%d" % r)
	if r == 1:
		s._say("st_sim_c6_east1")
	_way = Label3D.new()
	_way.font = Game.font
	_way.font_size = 34
	_way.outline_size = 10
	_way.pixel_size = 0.0012
	_way.fixed_size = true
	_way.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_way.no_depth_test = true
	_way.modulate = Color(1.0, 0.85, 0.35)
	_way.text = "EAST SIDE"
	m.world_root.add_child(_way)
	_way.position = Vector3(city.centre.x + FLANK_X * SimCity.CELL, 30.0, city.centre.y)


## What you were told in the free time, remembered on the radio (who you talked to: IsoIntro's save).
func _callbacks() -> void:
	if int(cfg.get("round", 1)) != 1:
		return
	var talked: Dictionary = IsoIntro.got("talked", {}) if IsoIntro.pending() else {}
	if talked.has("kagari") and plan == "mid":
		s._say("st_sim_cb_01")
	if talked.has("tsukikage"):
		s._say("st_sim_cb_02")
	if talked.has("hayabusa"):
		s._say("st_sim_cb_03")
		s._say("st_sim_cb_c6")


## Before the word: not off the start line.
func _leash() -> void:
	var off := Vector2(m.player.pos.x - _start.x, m.player.pos.z - _start.z)
	if off.length() <= LEASH:
		return
	off = off.normalized() * LEASH
	m.player.pos.x = _start.x + off.x
	m.player.pos.z = _start.z + off.y
	m.player.vel.x = 0.0
	m.player.vel.z = 0.0
	if not _warned:
		_warned = true
		_mark("HOLD THE START LINE", Color(1.0, 0.75, 0.3), 1.5)


## Which red machines you can see: their tags and marks only then (the streets are cover, the flank's a flank: no names through the walls).
func _seen_tick(dt: float) -> void:
	_seen_t -= dt
	if _seen_t > 0.0 or city == null:
		return
	_seen_t = 0.2
	var me := _pos("ME")
	for cs in st:
		if cs == "ME" or st[cs]["team"] == "A":
			continue
		var q := _pos(String(cs))
		var on := me.distance_to(q) < 900.0 and _sees(me, q)
		_seen[cs] = on
		if _tags.has(cs):
			(_tags[cs] as Label3D).visible = on


## May the HUD mark this machine? Your own team always; the red team when in your sight.
func mark_shown(wm) -> bool:
	var cs := _cs_of_machine(wm)
	return not st.has(cs) or st[cs]["team"] == "A" or bool(_seen.get(cs, false))


## A radio line, once a round, from someone still on the air.
func _once(key: String, id: String) -> void:
	if _said.has(key):
		return
	_said[key] = true
	s._say(id + "_b" if int(cfg.get("round", 1)) == 2 and id in ROUND2_LINES else id)


# --- tests ---

## --sim-move-test: the AI fights it out for 50 s (you parked): how far each has moved and how much of that time it stood still; then Kagari is put through the ceiling.
func _move_test() -> void:
	await get_tree().create_timer(1.0).timeout
	running = true
	var last := {}
	var moved := {}
	var still := {}
	for cs in st:
		last[cs] = _pos(cs)
		moved[cs] = 0.0
		still[cs] = 0
	var tally := {}
	var seen := {}
	for cs in st:
		tally[cs] = {}
		seen[cs] = 0
	for t in 200:
		await get_tree().create_timer(0.25).timeout
		for cs in st:
			var md := String(st[cs].get("mode", "hunt"))
			tally[cs][md] = int(tally[cs].get(md, 0)) + 1
			seen[cs] = int(seen[cs]) + (1 if String(st[cs].get("seen", "")) != "" else 0)
			var step: float = (_pos(cs) as Vector3).distance_to(last[cs])
			moved[cs] = float(moved[cs]) + step
			still[cs] = int(still[cs]) + (1 if step < 1.0 else 0)
			last[cs] = _pos(cs)
	for cs in st:
		if cs != "ME":
			LogBatch.out("MOVETEST %s %s: moved %.0f m, still %.0f s of 50, out %s; time in each mode %s, target seen %.0f s, shots %d" % [cs, st[cs]["role"], moved[cs], float(still[cs]) * 0.25, st[cs]["out"], str(tally[cs]), float(seen[cs]) * 0.25, int(st[cs].get("shots", 0))])
	var o := "01"
	if not st[o]["out"]:
		(s.flight[o] as Wingman).pos.y = ceil_y + 5.0
		await get_tree().create_timer(0.3).timeout
		LogBatch.out("MOVETEST %s put through the ceiling: out %s" % [o, st[o]["out"]])
	get_tree().quit()


## --sim-shield-test: rounds forced at an idle shield-carrier from the front: late up, held, down in the quiet, worn through.
func _shield_test() -> void:
	await get_tree().create_timer(1.0).timeout
	running = true
	for cs in st:
		st[cs]["think"] = 999.0
		st[cs]["cool"] = 999.0
	var o := "C8"
	var wm: Wingman = s.flight[o]
	var one := func() -> void:
		var bas := Basis(Vector3.UP, _yaw(o))
		var at: Vector3 = _pos(o) + bas * Vector3(0, 11, 0)
		_round_on(o, "ME", at, {"start": at - bas.z * 50.0})
	LogBatch.out("SHIELDTEST idle: up %s" % wm.shield.up)
	one.call()
	LogBatch.out("SHIELDTEST first round: up %s, torso %d %%, shield %d" % [wm.shield.up, int(st[o]["hp"]), int(st[o]["shield_hp"])])
	for i in 10:
		await get_tree().create_timer(0.1).timeout
		one.call()
	LogBatch.out("SHIELDTEST after 1 s of fire: up %s, torso %d %%, shield %d" % [wm.shield.up, int(st[o]["hp"]), int(st[o]["shield_hp"])])
	await get_tree().create_timer(1.0).timeout
	LogBatch.out("SHIELDTEST 1.0 s quiet: up %s" % wm.shield.up)
	await get_tree().create_timer(1.5).timeout
	LogBatch.out("SHIELDTEST 2.5 s quiet: up %s" % wm.shield.up)
	var n := 0
	while n < 400 and wm.shield.up == false and n < 40:
		one.call()
		n += 1
		await get_tree().create_timer(0.05).timeout
	n = 0
	while n < 300 and not wm.model.shield_gone:
		one.call()
		n += 1
		if n % 10 == 0:
			await get_tree().process_frame
	LogBatch.out("SHIELDTEST worn through after %d more rounds: gone %s, fitted %s, role %s, shield %d, torso %d %%" % [n, wm.model.shield_gone, wm.model.shield_fitted, st[o]["role"], int(st[o]["shield_hp"]), int(st[o]["hp"])])
	await get_tree().create_timer(0.5).timeout
	get_tree().quit()


## --sim-pass-test: Hayabusa 260 m down a clear street from Shigure, nobody else moving: the fly-by, then a cut when she's put close.
func _pass_test() -> void:
	await get_tree().create_timer(1.0).timeout
	running = true
	for cs in st:
		if cs != "03":
			st[cs]["think"] = 999.0
			st[cs]["cool"] = 999.0
	var c: Vector2i = city._node_of(Vector3(city.centre.x, 0, city.centre.y))
	var a: Wingman = s.flight["03"]
	var b: Wingman = s.flight["C8"]
	var put := func(w: Wingman, at: Vector3):
		w.pos = at
		w.position = at
		w.vel = Vector3.ZERO
		w.story_post = at
	put.call(b, city.node_pos(c))
	put.call(a, city.node_pos(c + Vector2i(0, 2)) + Vector3(0, 0, -40))
	st["03"]["pass_cd"] = 0.0
	st["03"]["think"] = 0.0
	var mpos: Array = [["C5", -900.0], ["C6", 900.0], ["C7", 1200.0]]
	for q in mpos:
		put.call(s.flight[q[0]], b.pos + Vector3(float(q[1]), 0, 900.0))
	for t in 24:
		await get_tree().create_timer(0.5).timeout
		LogBatch.out("PASSTEST %.1f: blade %s how %s mode '%s' noe %s speed %.0f, %.0f m from C8, shots %d, C8 %d %%, gun on show %s" % [(t + 1) * 0.5, st["03"]["blade"], st["03"].get("how", ""), a.melee.mode, a.noe,
			Vector2(a.vel.x, a.vel.z).length(), a.pos.distance_to(b.pos), int(st["03"].get("shots", 0)), int(st["C8"]["hp"]), MechV3._rifle_mesh(a.model.rifles[0]).is_visible_in_tree()])
	put.call(a, b.pos + Vector3(0, 0, 25.0))
	st["03"]["think"] = 0.0
	await get_tree().create_timer(3.0).timeout
	LogBatch.out("PASSTEST close: blade %s how %s mode '%s', %.0f m, C8 %d %%, shots %d" % [st["03"]["blade"], st["03"].get("how", ""), a.melee.mode, a.pos.distance_to(b.pos), int(st["C8"]["hp"]), int(st["03"].get("shots", 0))])
	get_tree().quit()


## --sim-parts-test: rounds forced onto one AI machine and onto yours, part by part; what each costs and what it takes away.
func _parts_test() -> void:
	await get_tree().create_timer(1.0).timeout
	running = true
	for cs in st:
		st[cs]["think"] = 999.0
		st[cs]["cool"] = 999.0
	var shoot := func(o: String, by: String, part: String, local: Vector3) -> int:
		var n := 0
		while n < 400 and not st[o]["out"] and float(_parts_of(o)[part]) > (0.0 if part != "torso" else 1.0):
			var bas := Basis(Vector3.UP, _yaw(o))
			var at: Vector3 = _pos(o) + bas * local
			_round_on(o, by, at, {"start": at - bas.z * 50.0})
			n += 1
		return n
	var o := "C8"
	var wm: Wingman = s.flight[o]
	LogBatch.out("PARTSTEST %s role %s hands %s" % [o, st[o]["role"], str(st[o]["hands"])])
	LogBatch.out("PARTSTEST left arm: %d hits, fire arm now %d" % [shoot.call(o, "ME", "l_arm", Vector3(-4, 11, 0)), _fire_arm(wm, st[o])])
	LogBatch.out("PARTSTEST right arm: %d hits, fire arm now %d" % [shoot.call(o, "ME", "r_arm", Vector3(4, 11, 0)), _fire_arm(wm, st[o])])
	LogBatch.out("PARTSTEST left leg: %d hits, jump unit %d" % [shoot.call(o, "ME", "l_leg", Vector3(-1.4, 4, 0)), int(wm.parts["l_jump"])])
	wm.story_post = Vector3(wm.pos.x, wm.pos.y, wm.pos.z + 300.0)
	st[o]["think"] = 999.0
	wm.vel = Vector3(0, 0, 25.0)
	await get_tree().create_timer(1.0).timeout
	LogBatch.out("PARTSTEST one leg: speed %.1f" % Vector2(wm.vel.x, wm.vel.z).length())
	LogBatch.out("PARTSTEST right leg: %d hits, down %s, stay_down %s, jump_lost %s" % [shoot.call(o, "ME", "r_leg", Vector3(1.4, 4, 0)), st[o]["down"], wm.stay_down, wm.jump_lost])
	await get_tree().create_timer(4.0).timeout
	LogBatch.out("PARTSTEST 4 s later: downed %s, panic '%s', out %s, torso %d %%" % [wm.downed, wm.panic, st[o]["out"], int(st[o]["hp"])])
	LogBatch.out("PARTSTEST torso, down: %d hits, out %s" % [shoot.call(o, "ME", "torso", Vector3(0, 3, 0)), st[o]["out"]])
	var c := "C5"
	LogBatch.out("PARTSTEST front torso on %s (no limbs lost): %d hits, out %s" % [c, shoot.call(c, "ME", "torso", Vector3(0, 11, 0)), st[c]["out"]])
	var p: PilotMech = m.player
	LogBatch.out("PARTSTEST ME: left arm %d hits, gun_ok L %s R %s" % [shoot.call("ME", "C8" if false else "C6", "l_arm", Vector3(-4, 11, 0)), m.weapons.gun_ok("arms", 0), m.weapons.gun_ok("arms", 1)])
	LogBatch.out("PARTSTEST ME: right leg %d hits, leg_factor %.2f, thrust %.2f" % [shoot.call("ME", "C6", "r_leg", Vector3(1.4, 4, 0)), p.leg_factor(), p.thrust_factor()])
	LogBatch.out("PARTSTEST ME: left leg %d hits, jump_lost %s, legless %s, out %s" % [shoot.call("ME", "C6", "l_leg", Vector3(-1.4, 4, 0)), p.jump_lost, p.legless(), st["ME"]["out"]])
	await get_tree().create_timer(1.0).timeout
	LogBatch.out("PARTSTEST ME 1 s later: downed %s, alive %s, model broken %d" % [p.downed, p.alive, m.player_model.broken])
	get_tree().quit()


## --sim-drive: the player's side, with real input: walks into a block (it should stop), then shoots at an enemy from 60 m.
func _drive() -> void:
	await get_tree().create_timer(2.0).timeout
	var box: AABB = city._boxes[city._boxes.size() / 2]
	var c := box.get_center()
	m.player.pos = Vector3(c.x, Terrain.height(c.x, box.end.z + 40.0), box.end.z + 40.0)
	m.player.yaw = 0.0
	LogBatch.out("SIMDRIVE to the block: wall at z %.1f, from z %.1f" % [box.end.z, m.player.pos.z])
	_key(KEY_W, true)
	for i in 8:
		await get_tree().create_timer(1.0).timeout
		LogBatch.out("SIMDRIVE %d z %.1f (inside %s)" % [i, m.player.pos.z, box.has_point(m.player.pos + Vector3(0, 1, 0))])
	_key(KEY_W, false)
	m.player.pos.z = box.end.z + 90.0
	m.player.pos.y += 12.0
	m.player.vel = Vector3(0, 0, -80.0)
	await get_tree().create_timer(1.6).timeout
	LogBatch.out("SIMDRIVE flown at the wall (z %.1f): now z %.1f y %.1f, inside %s" % [box.end.z, m.player.pos.z, m.player.pos.y, box.has_point(m.player.pos + Vector3(0, 1, 0))])
	var o := "C8"
	var q := _pos(o)
	m.player.pos = q + Vector3(0, 0, 60.0)
	m.player.yaw = 0.0
	var hp0 := float(st[o]["hp"])
	st[o]["think"] = 99.0
	st[o]["cool"] = 99.0
	(s.flight[o] as Wingman).story_post = q
	for bt in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		var ev := InputEventMouseButton.new()
		ev.button_index = bt
		ev.pressed = true
		Input.parse_input_event(ev)
	for i in 40:
		await get_tree().create_timer(0.1).timeout
		m.player.pos = _pos(o) + Vector3(0, 0, 60.0)
		m.player.yaw = 0.0
	LogBatch.out("SIMDRIVE shooting %s: %.0f -> %.0f, iff %d, locks '%s'" % [o, hp0, float(st[o]["hp"]), int(m.weapons.iff), String(m.weapons.arms_lock)])
	get_viewport().get_texture().get_image().save_png(_shots + "/drive_end.png") if _shots != "" else null
	get_tree().quit()


func _key(k: int, on: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = on
	Input.parse_input_event(e)


# --- on to the next round ---

func _next(mission: String) -> void:
	if mission == "":
		return
	Game.mission_id = mission
	chained = true
	await _shutdown()
	LoadingScreen.dark_next = true  # (the pod's screens go dark and boot up again for the next round)
	LoadingScreen.go.call_deferred(get_tree(), "res://main.tscn", LoadingScreen.mission_title(mission))


## The last round's over: back to the pods. No debrief, grade, ribbon or sortie on the record: this was an exercise.
func _home() -> void:
	Pilots.last_mission = {"returned": true, "kia": {}, "simulation": true}
	chained = false
	if IsoIntro.pending():  # (the score kept, and only now on to the pods: a quit in the rounds comes back to the rounds)
		IsoIntro.note("wins", wins)
		IsoIntro.note("chapter", "pods")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _shutdown()
	get_tree().change_scene_to_file(Game.lobby_scene if Game.lobby_scene != "" else LobbyLayout.scene())


# --- the boot and the shutdown ---

func _play_music(cue: String, db := -12.0, t := 1.5) -> void:
	if _mus != null:
		var o := _mus
		var tw := create_tween()
		tw.tween_property(o, "volume_db", -60.0, t)
		tw.tween_callback(o.queue_free)
		_mus = null
	var path := "res://audio/music/intro/%s.ogg" % cue
	if cue == "" or not ResourceLoader.exists(path):
		return
	var st: AudioStream = load(path)
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	_mus = AudioStreamPlayer.new()
	_mus.bus = Game.music_bus()  # (SETTINGS > AUDIO: MUSIC, MUSIC VOLUME)
	_mus.stream = st
	_mus.volume_db = -50.0
	add_child(_mus)
	_mus.play()
	create_tween().tween_property(_mus, "volume_db", db, t)


func _play_sfx(cue: String, db := -4.0) -> void:
	var path := "res://audio/music/intro/%s.ogg" % cue
	if ResourceLoader.exists(path):
		if _sfx == null:
			_sfx = AudioStreamPlayer.new()
			_sfx.bus = Game.sfx_bus()
			add_child(_sfx)
		_sfx.stream = load(path)
		_sfx.volume_db = db
		_sfx.play()


## The grid spreads out from your machine, the city rises out of it, the machines appear.
func _begin_boot() -> void:
	_boot_t = 0.0
	city.set_rise(0.0)
	_set_grid(0.0)
	for cs in st:
		if cs != "ME":
			(s.flight[cs] as Wingman).visible = false
	_play_sfx("sim_boot")
	_play_music("build", -15.0, 3.0)


func _set_grid(r: float) -> void:
	var p: Vector3 = m.player.pos
	for mi in m.terrain_view.rings:
		(mi.material_override as ShaderMaterial).set_shader_parameter("spot", Vector3(p.x, p.z, r))


func _boot_tick(dt: float) -> void:
	if _boot_t >= 0.0:
		_boot_t += dt
		var k := clampf(_boot_t / 2.6, 0.0, 1.0)
		_set_grid(lerpf(0.0, 4000.0, k * k))
		city.set_rise(smoothstep(1.2, 3.8, _boot_t))
		var n := 0
		for cs in st:
			if cs != "ME":
				if _boot_t > 3.4 + n * 0.14 and not st[cs]["out"]:
					(s.flight[cs] as Wingman).visible = true
				n += 1
		if _boot_t >= BOOT_S:
			_boot_t = -1.0
			_set_grid(4000.0)
			city.set_rise(1.0)
			if _ceil != null:
				_ceil.visible = true
	if _down_t >= 0.0:
		_down_t += dt
		var k2 := clampf(_down_t / DOWN_S, 0.0, 1.0)
		city.set_rise(1.0 - smoothstep(0.0, 1.0, k2))
		_set_grid(lerpf(4000.0, 0.0, sqrt(k2)))


## The world dissolves back into the grid, then black.
func _shutdown() -> void:
	_play_sfx("sim_down")
	_play_music("", -12.0, DOWN_S)
	for cs in st:
		if cs != "ME":
			(s.flight[cs] as Wingman).visible = false
	_down_t = 0.0
	await get_tree().create_timer(DOWN_S).timeout
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 0)
	_black.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_black)
	var tw := create_tween()
	tw.tween_property(_black, "color:a", 1.0, 0.45)
	await tw.finished


## The round's result: a card slides in, whose round it was, who's left, the rounds so far.
func _result_card(r: int, said: String, col: Color, left: Dictionary) -> void:
	var box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.04, 0.07, 0.93)
	sb.border_color = col
	sb.set_border_width_all(2)
	sb.border_width_left = 8
	sb.set_content_margin_all(22)
	box.add_theme_stylebox_override("panel", sb)
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.custom_minimum_size = Vector2(620, 0)
	box.position = Vector2(-310, -190)  # (under the radio's portrait, not over it)
	box.modulate.a = 0.0
	_board.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	box.add_child(v)
	var line := func(t: String, sz: int, c: Color):
		var l := Label.new()
		l.text = t
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", sz)
		l.add_theme_color_override("font_color", c)
		v.add_child(l)
	line.call("ROUND %d OF 2" % r, 16, Color(0.7, 0.78, 0.86))
	line.call(said, 38, col)
	line.call("STILL STANDING:  YOUR TEAM %d   -   RED TEAM %d" % [int(left["A"]), int(left["B"])], 17, Color(0.86, 0.9, 0.95))
	line.call("YOUR KILLS: %d" % int(m.kills), 17, Color(1.0, 0.85, 0.4))
	line.call("ROUNDS:  YOU %d  -  %d  THEM" % [int(wins["A"]), int(wins["B"])], 20, Color.WHITE)
	var tw := create_tween().set_parallel()
	tw.tween_property(box, "modulate:a", 1.0, 0.35)
	tw.tween_property(box, "position:y", box.position.y + 50.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- what you can see ---

func _name_of(cs: String) -> String:
	return String(cfg.get("names", {}).get(cs, cs))


## Over each machine: its name in its team's colour, and how it's doing.
func _make_tag(cs: String, wm: Wingman, team: String) -> void:
	var l := Label3D.new()
	l.font = Game.font
	l.font_size = 26
	l.outline_size = 8
	l.pixel_size = 0.0011
	l.fixed_size = true
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.modulate = TEAM_COL[team]
	l.position = Vector3(0, 25.0, 0)
	wm.add_child(l)
	_tags[cs] = l
	_tag_update(cs)


## What's gone, short: "  -L ARM -R LEG".
func _lost_text(cs: String) -> String:
	var out := ""
	var p := _parts_of(cs)
	for part in ["l_arm", "r_arm", "l_leg", "r_leg"]:
		if float(p[part]) <= 0.0:
			out += "  -%s %s" % [String(part[0]).to_upper(), String(part.substr(2)).to_upper()]
	return out


func _tag_update(cs: String) -> void:
	if _tags.has(cs):
		(_tags[cs] as Label3D).text = "%s  %d %%%s" % [_name_of(cs), maxi(ceili(float(st[cs]["hp"])), 0), _lost_text(cs)]


## A machine's marker over its head (Hud): its team's colour.
func mark_col(wm) -> Color:
	var cs := _cs_of_machine(wm)
	return TEAM_COL[st[cs]["team"]] if st.has(cs) else TEAM_COL["A"]


func _mark(text: String, col: Color, secs := 0.5) -> void:
	if _hit == null:
		return
	_hit.text = text
	_hit.add_theme_color_override("font_color", col)
	_hit_t = secs


func _say_banner(text: String, col: Color, secs: float) -> void:
	if _banner == null:
		return
	_banner.text = text
	_banner.add_theme_color_override("font_color", col)
	_banner.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(secs)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.8)


# --- the board ---

func _make_board() -> void:
	_board = CanvasLayer.new()
	_board.layer = 6
	add_child(_board)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.04, 0.05, 0.78)
	sb.border_color = Color(0.45, 0.85, 1.0, 0.6)
	sb.set_border_width_all(1)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	panel.position = Vector2(-190, 216)  # (under the radio's portrait, not over it: note #18)
	panel.custom_minimum_size = Vector2(380, 0)
	_board.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	_lbl_score = RichTextLabel.new()
	_lbl_score.bbcode_enabled = true
	_lbl_score.fit_content = true
	_lbl_score.scroll_active = false
	_lbl_score.add_theme_font_size_override("normal_font_size", 16)
	box.add_child(_lbl_score)
	_lbl_me = Label.new()
	_lbl_me.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_me.add_theme_font_size_override("font_size", 13)
	box.add_child(_lbl_me)
	_dim = ColorRect.new()
	_dim.color = Color(0.0, 0.0, 0.02, 0.62)
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.visible = false
	_board.add_child(_dim)
	_board.move_child(_dim, 0)
	_hit = Label.new()
	_hit.set_anchors_preset(Control.PRESET_CENTER)
	_hit.position = Vector2(-220, 40)
	_hit.custom_minimum_size = Vector2(440, 0)
	_hit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hit.add_theme_font_size_override("font_size", 18)
	_hit.add_theme_color_override("font_outline_color", Color.BLACK)
	_hit.add_theme_constant_override("outline_size", 5)
	_hit.visible = false
	_board.add_child(_hit)
	_banner = Label.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER)
	_banner.position = Vector2(-500, -190)
	_banner.custom_minimum_size = Vector2(1000, 0)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_size_override("font_size", 30)
	_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	_banner.add_theme_constant_override("outline_size", 8)
	_banner.modulate.a = 0.0
	_board.add_child(_banner)
	_update_board()


func _update_board() -> void:
	if _board == null:
		return
	var left := _left()
	var teams: Dictionary = cfg["teams"]
	_lbl_score.text = "[center][color=#%s]%s  %d LEFT[/color]     %d:%02d     [color=#%s]%d LEFT  %s[/color][/center]" % [TEAM_COL["A"].to_html(false), String(teams["A"]["name"]), int(left["A"]), int(maxf(clock, 0.0)) / 60, int(maxf(clock, 0.0)) % 60, TEAM_COL["B"].to_html(false), int(left["B"]), String(teams["B"]["name"])]
	if over:
		_lbl_me.text = "A DRAW" if winner == "tie" else "%s WINS THE ROUND" % String(teams[winner]["name"])
	elif not running:
		_lbl_me.text = "SIMULATOR ROUND %d  -  STAND BY" % int(cfg.get("round", 1))
	elif st["ME"]["out"]:
		_lbl_me.text = "YOU'RE OUT"
	else:
		_lbl_me.text = "TORSO  %d %%%s%s" % [ceili(float(st["ME"]["hp"])), _lost_text("ME"), "   SHIELD %d %%" % ceili(float(st["ME"]["shield_hp"]) * 100.0 / SHIELD_HP) if st["ME"]["role"] == "shield" and m.player_model.shield_fitted else ""]
