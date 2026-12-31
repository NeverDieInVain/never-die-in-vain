class_name PvpMatch
extends Node
## PvP IN GAME OPERATIONS (list item 38, the Developer 2026-12-20: "free for all / team deathmatch against a backdrop of massive
## BETA fighting, or a set kill goal", 4 v 4 to start). An operation's "pvp" change (scripts/custom_missions/variant.gd: CHANGE
## ORDERS > MODE: CO-OP / TEAMS / FREE FOR ALL, KILL GOAL 5 / 10 / 20 / NONE) compiles into the mission's "pvp" and "kill_goal";
## Story.setup makes one of these on every machine then (after its OpRespawn: PvP always respawns, UNLIMITED unless set).
##
## THE SIDES  TEAMS: ALPHA and BRAVO (_split): 01-04 against 05-08 when both halves of an 8-pilot wing hold humans and they're
##            within one of each other, else alternating as the wing filled (the host's first). Worked out the same on every
##            machine from the roster; the host's word ("pvp" {k: teams}) stands if it differs. FREE FOR ALL: every pilot.
##            No AI wingmen fly (main.gd makes none for the wing's empty slots; Game.ai_wing is [] while this lives, so their
##            lines aren't said). A rival is red (TsfFight.is_hostile: its mark, and never a friendly in the line of fire;
##            Hud's radar), a team-mate green.
## THE HITS   humans' rounds never hit humans, except a rival's machine here. Each machine judges its OWN rounds (Weapons'
##            round step: step_round; the native pass hands back a round passing a rival's sphere, spheres()), its own blade, knife and fist (a
##            "sword_target" per rival: SwordCqb._cut_world) and its own shells' bursts (splash), as THE TSF FIGHT's guests do;
##            the HOST decides every one (_host_hit: two human pilots, rivals, the target up in its machine, not in the first
##            GRACE s or a fresh machine's SPAWN_SAFE s, the distance, the line for a round, a rate per kind, the part and the
##            damage capped: docs/architecture/NET_RULES.md) and puts it through the target's own damage (main's _on_swarm_hit:
##            the host's own pilot here, a guest's by Net.send_hit_to: its shield, its sword's parry, its parts). A guest's hits
##            go to the host batched: "pvp" {h: [[slot, part, dmg, kind (r round / b blade / x burst)(, x, y, z)]...]}.
## THE SCORE  (host) every loss (its own pilot's death, Net.pilot_died for a guest, the pod out: an ejection) is a death; the kill
##            is the rival's whose hit came last, within CREDIT_S, unless the BETA (or a Laser-class) did it: then a death with no
##            killer. Every machine is told ("pvp" {k: kill}, the whole tally with it) and shows a kill feed line. The goal met:
##            "pvp" {k: end} and the sortie's results go out; every machine shows the PvP RESULTS over the debrief (the winner,
##            each pilot's kills and deaths). No goal: the same at the mission's own end. Off the record as every operation
##            (main_debrief: no sortie, no credits, no Hall of Heroes, no awards).
## THE HUD    the score's line and a kill feed (3 lines) under the radio's box, top centre (not while you're down: OpRespawn's
##            countdown is there); the whole board (pilot, team, kills, deaths) while the TACTICAL MAP key is held.
## Cost: nothing per BETA; the native round pass stays on: up to 7 spheres in its tick's world (Weapons._trn_ctx), and only a
## round passing one is stepped in GDScript, where the rivals (7 at most) are tested against it. --pvp-gd-pass: the whole GDScript
## pass instead (the A/B: as before 2026-12-21).
## TEST: PVP log lines (setup, teams, every host-checked hit and refusal (--pvp-log: all; else the first ones, then 1 in 25),
## kills, the end); --pvp-fire=<dmg>: this machine's pilot fires at the nearest rival in sight from GRACE s, 8 rounds a second (real
## rounds, judged as any, the gun's damage <dmg>; with --pvp-fire-direct each shot is tested at once, eye to target, no round
## flying; with --pvp-fire-pj the right hand's mod gun's own projectile through ProjectilePass, a shell over its drop, at the
## gun's rate); --pvp-ff-test: one hit on a team-mate, sent as any (the host must refuse it);
## --pvp-blade-test: one cut on the nearest rival (the host takes it within reach, refuses it past); --pvp-board=S: the
## scoreboard up from S mission seconds (pictures).

const Ops := preload("res://scripts/custom_missions/variant.gd")

const DRAW_CTX := "match result"  # (a drawn match, not drawing a sword: make_template.py CONTEXTS)
const TEAM_NAMES := ["ALPHA", "BRAVO"]
const FILL := [4, 3, 2, 5, 6, 7, 8, 1]  # (Net.fill_order's, the host in 04)
const GRACE := 20.0  # s into the mission before a PvP hit counts (the launch; the flight spreads out)
const SPAWN_SAFE := 3.0  # s a fresh machine can't be hit
const CREDIT_S := 10.0  # s: a rival's hit this recent makes the loss (an ejection, a crash) that rival's kill
const HIT_R := 5.5  # m (TsfFight.HIT_R)
const SPHERE_Y := (Prologue.TSF_LO + Prologue.TSF_HI) * 0.5  # (spheres: the capsule's middle)
const SPHERE_R := (Prologue.TSF_HI - Prologue.TSF_LO) * 0.5 + HIT_R + 1.0  # (and all of it, a metre over: the machine's lag)
const RANGE_MAX := 1400.0  # m: a round's hit the host takes (TsfFight.RANGE_NONE and the states' lag)
const BLADE_R := 45.0  # m: a blade's hit the host takes, shooter to target (the reach and the states' lag)
const BLAST_R := 60.0  # m: a burst's hit the host takes, the burst to the target
const BLAST_TO := 3000.0  # m: the shooter to its burst
const CAP := {"r": TsfFight.DMG_ROUND * 12.0, "b": 45.0, "x": 60.0}  # a hit's damage at most (a round: TsfFight's; a heavy cut is 28)
const RATE := {"r": 40, "b": 4, "x": 8}  # hits a second the host takes from one pilot, per kind
const KIND := {"r": "tsf_round", "b": "tsf_sword", "x": "blast"}  # (main._on_player_hit's: the shield, the parry, the label)
const PARTS := ["torso", "l_arm", "r_arm", "l_leg", "r_leg"]
const HIT_EVERY := 0.1
const HIT_CAP := 32
const ML_RATE := 10  # MISSILE LOCK words a second the host relays from one pilot (MissileLock says each rival's again every 1 s)
const LOS_KEEP := 0.5  # s a pair's line of sight is kept
const FEED_N := 3
const BOARD_GAP := 200.0  # px: the board's two columns this far apart, the reticle between them
const STRIP_Y := 216.0  # px: the score's line, under the radio's box (Hud._radio_box, 80-212 px; SimBout's panel)
const FEED_S := 9.0
const GREEN := Color(0.36, 1.0, 0.36)  # (Hud.SQUAD_GREEN)
const RED := Color(1.0, 0.3, 0.25)
const AMBER := Color(1.0, 0.68, 0.2)
const CYAN := Color(0.45, 0.85, 1.0)
const GREY := Color(0.62, 0.66, 0.7)

static var live: PvpMatch = null

var m  # main
var mode := "teams"  # "teams" | "ffa"
var goal := 0  # kills to win (0: the mission's own end)
var team := {}  # slot -> 0 ALPHA / 1 BRAVO (TEAMS)
var kills := {}  # slot -> kills
var deaths := {}  # slot -> deaths
var ended := false
var win := -2  # (the end) the winning team or slot, -1 a draw
var why_end := ""
var applied := 0
var refused := 0
var _down := {}  # (host) slot -> its loss counted, till it's up in a machine again
var _last := {}  # (host) target slot -> [shooter slot, mission_t, kind]: the last hit on it
var _safe := {}  # (host) slot -> mission_t its fresh machine can be hit from
var _was_up := {}  # (host) slot -> up in its machine last frame
var _phase := {}  # (host) slot -> its phase last frame (the pod out)
var _budget := {}  # (host) shooter * 4 + kind -> [window start, hits]
var _los := {}  # (host) shooter * 16 + target -> [mission_t, clear]
var _said := {}  # (host) a refusal's reason -> how many
var _hitq: Array = []  # (guest) my hits, to the host
var _ml_budget := {}  # (host) shooter slot -> [window start, lock words]: MISSILE LOCK words relayed, ML_RATE a second at most
var _hit_t := 0.0
var _ai0 = null  # Game.ai_wing as it was
var _verbose := "--pvp-log" in OS.get_cmdline_user_args()
var gd_pass := "--pvp-gd-pass" in OS.get_cmdline_user_args()  # (Weapons._trn_mode: the A/B, every round through the GDScript)
var _fire_dmg := 0.0
var _fire_direct := false  # (--pvp-fire-direct: each shot tested at once, eye to target, through step_round: no round flies)
var _fire_pj := false  # (--pvp-fire-pj: the right hand's mod projectile, ProjectilePass)
var _fire_t := 0.0
var _ff_test := false
var _blade_test := false
var _board_at := -1.0  # (--pvp-board=S: the scoreboard held up from S mission seconds, for pictures)
var _test_shots := 0
var _ml_test := 0  # (--pvp-ml-test: 1 waiting for a rival in reach, 2 RACK SALVO held on it, 3 let go; 0 off: _ml_test_tick)
var _ml_rp = null
var _ml_t := 0.0
var _ml_salvos := 0
# The HUD
var _box: Control
var _strip: RichTextLabel
var _feed_l: RichTextLabel
var _board: Control  # (two columns either side of the reticle: my team / theirs, or the pilots split in two)
var _bp: Array[ColorRect] = []
var _bl: Array[RichTextLabel] = []
var _res: Control
var _res_l: RichTextLabel  # (the winner, the score)
var _res_t: RichTextLabel  # (the table)
var _res_f: RichTextLabel  # (the key, or waiting)
var _feed: Array = []  # [bbcode line, mission_t it goes]
var _dirty := true
var _feed_dirty := true
var _strip_s := ""
var _grace_n := -1
var _vs := Vector2.ZERO


## Is this mission flown as PvP? (A game operation's "pvp".)
static func wanted(mission: Dictionary) -> bool:
	return str(mission.get("pvp", "")) in Ops.PVP_MODES and (Ops.flying(mission) or mission.has("game_operation"))


func setup(main, mission: Dictionary) -> void:
	m = main
	live = self
	name = "PvpMatch"
	mode = str(mission.get("pvp", "teams"))
	var g = mission.get("kill_goal", 0)
	goal = clampi(int(g), 0, Ops.KILL_GOAL_MAX) if (g is int or g is float) else 0
	_ai0 = Game.ai_wing
	Game.ai_wing = []  # (no AI wingmen: their lines aren't said either, Radio.speaker_ok)
	team = _split()
	for s in _humans():
		kills[s] = 0
		deaths[s] = 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pvp-fire="):
			_fire_dmg = clampf(float(a.substr(11)), 0.1, 12.0)
		elif a == "--pvp-fire-direct":
			_fire_direct = true
		elif a == "--pvp-fire-pj":
			_fire_pj = true
		elif a == "--pvp-ff-test":
			_ff_test = true
		elif a == "--pvp-blade-test":
			_blade_test = true
		elif a == "--pvp-ml-test":
			_ml_test = 1
		elif a.begins_with("--pvp-board="):
			_board_at = float(a.substr(12))
	_build_hud()
	for s in _humans():
		if s != Net.my_slot:
			var b := Blade.new()
			b.slot = s
			add_child(b)
	Net.sortie_ev.connect(_on_ev)
	if Net.is_host():
		m.player.died.connect(_on_my_died)
		Net.pilot_died.connect(_on_net_died)
		if Net.online():
			_send({"k": "teams", "t": team})
	LogBatch.out("PVP setup: %s, %s, me slot %d (%s)%s; teams %s" % ["TEAMS" if mode == "teams" else "FREE FOR ALL",
		"first to %d kills" % goal if goal > 0 else "no kill goal", Net.my_slot, _cs(Net.my_slot),
		(" on " + TEAM_NAMES[int(team.get(Net.my_slot, 0))]) if mode == "teams" else "", _teams_text()])


func _exit_tree() -> void:
	if live == self:
		live = null
	Game.ai_wing = _ai0


# =========================================================================================
# The sides
# =========================================================================================

## TEAMS: slot -> 0 / 1. 01-04 against 05-08 when both halves hold humans within one of each other; else alternating in
## the order the wing filled (the host's first), so they're even.
func _split() -> Dictionary:
	var hs := _humans()
	var host := Net.my_slot if Net.is_host() else -1
	for s in Net.roster:
		if int((Net.roster[s] as Dictionary).get("peer", 0)) == 1:
			host = int(s)
	var low := hs.filter(func(s): return s <= Net.FLIGHT)
	var high := hs.filter(func(s): return s > Net.FLIGHT)
	var out := {}
	if not low.is_empty() and not high.is_empty() and absi(low.size() - high.size()) <= 1:
		for s in hs:
			out[s] = 0 if s <= Net.FLIGHT else 1
		return out
	hs.sort_custom(func(a, b): return (-1 if a == host else FILL.find(a)) < (-1 if b == host else FILL.find(b)))
	for i in hs.size():
		out[hs[i]] = i % 2
	return out


## Every human slot in the sortie (this machine's own first).
func _humans() -> Array:
	var out := [Net.my_slot]
	for s in Net.roster:
		if int(s) != Net.my_slot:
			out.append(int(s))
	return out


## Are these two pilots on opposite sides?
func rivals(a: int, b: int) -> bool:
	if a == b or not Net.is_human(a) or not Net.is_human(b):
		return false
	return mode == "ffa" or int(team.get(a, -1)) != int(team.get(b, -1))


## A rival of this machine's own pilot (red on the HUD; fair game for my rounds).
func is_foe(slot: int) -> bool:
	return slot != Net.my_slot and rivals(Net.my_slot, slot)


## A team-mate of this machine's own pilot (green on the HUD).
func is_mate(slot: int) -> bool:
	return mode == "teams" and slot != Net.my_slot and Net.is_human(slot) and team.has(slot) and int(team[slot]) == int(team.get(Net.my_slot, -1))


func _machine(slot: int):
	if slot == Net.my_slot:
		return m.player
	var rp = m.remotes.get(slot)
	return rp if is_instance_valid(rp) else null


## A pilot's name as the HUD's roster shows it (Hud._pilot_name: a reserve pilot's after a respawn), else the callsign, else the slot.
func _cs(slot: int) -> String:
	var cs := ""
	if m != null and m.hud != null:
		cs = String(m.hud._pilot_name(slot))
	if cs == "":
		cs = Pilots.flying_callsign() if slot == Net.my_slot else String((Net.flew(slot) as Dictionary).get("cs", ""))
	return cs.to_upper() if cs != "" else "%02d" % slot


func _teams_text() -> String:
	if mode != "teams":
		return "every pilot for themselves: %s" % ", ".join(_humans().map(func(s): return "%d %s" % [s, _cs(s)]))
	var out := []
	for t in 2:
		var who := []
		for s in team:
			if int(team[s]) == t:
				who.append("%d %s" % [int(s), _cs(int(s))])
		out.append("%s: %s" % [TEAM_NAMES[t], ", ".join(who) if not who.is_empty() else "nobody"])
	return "; ".join(out)


# =========================================================================================
# The rounds, the blade, the bursts (every machine: its own; the host decides)
# =========================================================================================

## (Weapons._trn_ctx, a tick with rounds in flight) each rival's machine as a sphere round its hit capsule (HIT_R round the axis
## from TSF_LO to TSF_HI): the native pass hands back a round whose step passes one, and _tracer_step tests it (step_round).
func spheres(hc: PackedVector3Array, hr: PackedFloat32Array) -> void:
	if ended:
		return
	for s in m.remotes:
		var rp = m.remotes[s]
		if is_instance_valid(rp) and rp.alive and rp.phase == "mech" and is_foe(int(s)):
			hc.append((rp.pos as Vector3) + Vector3(0, SPHERE_Y, 0))
			hr.append(SPHERE_R)


## (Weapons' round step, this machine's own rounds) a round's step from a to b: true if it met a rival's machine (done).
func step_round(t: Dictionary, a: Vector3, b: Vector3) -> bool:
	if ended or not bool(t.get("mine", false)) or float(t.get("dmg", 0.0)) <= 0.0:
		return false
	return seg_hit(a, b, t["start"], float(t["dmg"])).is_finite()


## This machine's own shot from `from`, its step a to b (a round's, a mod's projectile's or beam's: ProjectilePass): where it
## met a rival's machine (the first), Vector3.INF if it didn't. `gun_dmg` > 0: its hit too (THE TSF FIGHT's damage); a
## missile's or a rocket's (0): only where it met, its burst the caller's (splash).
func seg_hit(a: Vector3, b: Vector3, from: Vector3, gun_dmg: float) -> Vector3:
	if ended:
		return Vector3.INF
	var seg := a.distance_to(b)
	for s in m.remotes:
		var rp = m.remotes[s]
		if not is_instance_valid(rp) or not rp.alive or rp.phase != "mech" or not is_foe(int(s)):
			continue
		var q: Vector3 = rp.pos
		if Vector2(q.x - b.x, q.z - b.z).length() > seg + 30.0:
			continue
		var cp := Geometry3D.get_closest_points_between_segments(a, b, q + Vector3(0, Prologue.TSF_LO, 0), q + Vector3(0, Prologue.TSF_HI, 0))
		if (cp[0] as Vector3).distance_to(cp[1]) < HIT_R:
			if gun_dmg > 0.0:
				_round_on(rp, int(s), cp[0], from, gun_dmg)
			return cp[0]
	return Vector3.INF


## My round on a rival's machine: THE TSF FIGHT's damage (its falloff with range, a glance past it), the part by where it met.
func _round_on(rp, slot: int, at: Vector3, from: Vector3, gun_dmg: float) -> void:
	var way := (at - from).normalized()
	var k := 1.0 - clampf((from.distance_to(at) - TsfFight.RANGE_FULL) / (TsfFight.RANGE_NONE - TsfFight.RANGE_FULL), 0.0, 1.0)
	if randf() > k:
		_hit_fx(rp, at, way, true)
		return  # (spent: it glanced off)
	var dmg := TsfFight.DMG_ROUND * k * k * clampf(gun_dmg, TsfFight.GUN_K.x, TsfFight.GUN_K.y)
	_hit_fx(rp, at, way, false)
	_hit(slot, _zone(rp, at, way), dmg, "r", at)


## (Weapons._impact: this machine's own shell's burst) a rival inside it: the blast, by how near.
func splash(at: Vector3, radius: float, dmg: float) -> void:
	if ended or radius <= 0.0 or dmg <= 0.0 or not at.is_finite():
		return
	for s in m.remotes:
		var rp = m.remotes[s]
		if not is_instance_valid(rp) or not rp.alive or rp.phase != "mech" or not is_foe(int(s)):
			continue
		var d := ((rp.pos as Vector3) + Vector3(0, 9.0, 0)).distance_to(at)
		var r := minf(radius, BLAST_R - 6.0) + 6.0  # (the machine's own size; a mod's wide burst no wider than the host takes)
		if d < r:
			_hit(int(s), "torso", minf(TsfFight.DMG_ROUND * dmg * 0.5 * (1.0 - d / r), float(CAP["x"])), "x", at)


## (a rival's Blade) my cut, stab or punch on it: a heavy cut's MeleeAI.TSF_K on a TSF's hull, capped.
func blade_hit(slot: int, hit: Dictionary, way: Vector3, dmg: float, what: String) -> String:
	if ended:
		return ""
	var at: Vector3 = hit.get("at", Vector3.INF)
	var rp = m.remotes.get(slot)
	if at.is_finite() and Game.gore != null:
		for _i in 10:
			Game.gore.spark(at, (Vector3(randf_range(-1, 1), randf_range(-0.2, 1.0), randf_range(-1, 1)) + way).normalized() * randf_range(8.0, 22.0))
	if is_instance_valid(rp) and Game.sfx != null:
		Game.sfx.play("tsf_hit", 2.0, 0.12, (rp.pos as Vector3).distance_to(m.player.pos), 1.0, 260.0)
	_hit(slot, String(hit.get("part", "torso")), clampf(dmg * MeleeAI.TSF_K, 0.0, float(CAP["b"])), "b", at)
	if _verbose:
		LogBatch.out("PVP %.1f my %s on slot %d (%s)" % [m.mission_t, what, slot, String(hit.get("part", "?"))])
	return "HIT: %s" % _cs(slot)


## My hit: the host decides it here; a guest sends it.
func _hit(slot: int, part: String, dmg: float, kind: String, at := Vector3.INF) -> void:
	if Net.is_host():
		_host_hit(Net.my_slot, slot, part, dmg, kind, at)
		return
	var h := [slot, part, snappedf(dmg, 0.01), kind]
	if kind == "x":
		h.append_array([snappedf(at.x, 0.1), snappedf(at.y, 0.1), snappedf(at.z, 0.1)])
	if _hitq.size() < HIT_CAP * 8:
		_hitq.append(h)


## Which part a round at `at`, travelling `way`, lands on (THE TSF FIGHT's zones): by its height and side on the machine.
func _zone(o, at: Vector3, way: Vector3) -> String:
	var b := Basis(Vector3.UP, float(o.yaw)).inverse()
	var l: Vector3 = b * (at - (o.pos as Vector3))
	var wv: Vector3 = b * way
	if absf(wv.x) > 0.7:
		var near := "l_" if wv.x > 0.0 else "r_"
		return near + "leg" if l.y < 8.0 else (near + "arm" if randf() < 0.5 else "torso")
	var side := "l_" if l.x < 0.0 else "r_"
	if absf(l.x) > 3.0 and l.y > 5.0:
		return side + "arm"
	return side + "leg" if l.y < 8.0 else "torso"


## A round on a rival's machine, seen and heard (THE TSF FIGHT's): sparks, the strike's sound, my reticle's hit mark.
func _hit_fx(o, at: Vector3, way: Vector3, glance: bool) -> void:
	if Game.gore != null and at.distance_to(m.player.pos) < 600.0:
		for _i in (2 if glance else 7):
			Game.gore.spark(at, (-way + Vector3(randf_range(-0.8, 0.8), randf_range(0.0, 0.9), randf_range(-0.8, 0.8))).normalized() * randf_range(15.0, 40.0))
	if Game.swarm != null:
		Game.swarm.mark_hit_ms = Time.get_ticks_msec()
		Game.swarm.mark_glance = glance
		Game.swarm.mark_weak = false
	if Game.sfx != null:
		var d := at.distance_to(m.player.pos)
		if glance:
			Game.sfx.play("ricochet", -8.0, 0.15, d, 1.0, 200.0)
		else:
			Game.sfx.play("tsf_hit", 1.0, 0.12, d, 1.0, 260.0)


# =========================================================================================
# The host's word on every hit
# =========================================================================================

## (host) A hit from shooter on target: checked, then through the target's own damage. "" taken, else why not.
func _host_hit(shooter: int, target: int, part: String, dmg: float, kind: String, at := Vector3.INF) -> String:
	var why := _refuse(shooter, target, part, dmg, kind, at)
	if why != "":
		refused += 1
		var n := int(_said.get(why, 0)) + 1
		_said[why] = n
		if _verbose or n <= 5 or n % 25 == 0:
			LogBatch.out("PVP %.1f REFUSED a %s from slot %d (%s) on slot %d (%s), %s %.1f: %s (%d so)" % [m.mission_t, _kind_word(kind), shooter, _cs(shooter),
				target, _cs(target), part, dmg, why, n])
		return why
	dmg = clampf(dmg, 0.0, float(CAP[kind]))
	_last[target] = [shooter, m.mission_t, kind]
	applied += 1
	if _verbose or applied <= 30 or applied % 25 == 0:
		var tm = _machine(target)
		LogBatch.out("PVP %.1f HIT %s: slot %d (%s) on slot %d (%s) %s %.1f at %.0f m (%d taken, %d refused)" % [m.mission_t, _kind_word(kind), shooter, _cs(shooter),
			target, _cs(target), part, dmg, (_machine(shooter).pos as Vector3).distance_to(tm.pos), applied, refused])
	m._on_swarm_hit(target, part, dmg, String(KIND[kind]))
	return ""


func _refuse(shooter: int, target: int, part: String, dmg: float, kind: String, at: Vector3) -> String:
	if ended:
		return "the match is over"
	if not KIND.has(kind):
		return "no such hit"
	if shooter == target or not Net.is_human(shooter) or not Net.is_human(target):
		return "not two pilots"
	if not rivals(shooter, target):
		return "a team-mate"
	if m.mission_t < GRACE:
		return "weapons hold (the first %d s)" % int(GRACE)
	if not part in PARTS:
		return "no such part"
	if not is_finite(dmg) or dmg < 0.0:
		return "bad damage"
	var tm = _machine(target)
	if tm == null or not bool(tm.alive) or String(tm.phase) != "mech":
		return "the target isn't up"
	if m.mission_t < float(_safe.get(target, -1.0)):
		return "a fresh machine"
	var sm = _machine(shooter)
	if sm == null:
		return "no shooter"
	var d: float = (sm.pos as Vector3).distance_to(tm.pos)
	match kind:
		"r":
			if d > RANGE_MAX:
				return "out of range (%.0f m)" % d
			if not _line(shooter, target, sm, tm):
				return "no line of sight"
		"b":
			if not bool(sm.alive) or d > BLADE_R:
				return "out of reach (%.0f m)" % d
		"x":
			if not at.is_finite() or at.distance_to((tm.pos as Vector3) + Vector3(0, 9.0, 0)) > BLAST_R or (sm.pos as Vector3).distance_to(at) > BLAST_TO:
				return "not in the burst"
	var key := shooter * 4 + "rbx".find(kind)
	var bud: Array = _budget.get(key, [m.mission_t, 0])
	if m.mission_t - float(bud[0]) >= 1.0:
		bud = [m.mission_t, 0]
	_budget[key] = bud
	if int(bud[1]) >= int(RATE[kind]):
		return "too many hits a second"
	bud[1] = int(bud[1]) + 1
	return ""


## (host) The ground and the buildings clear between them (to the body or the head), kept LOS_KEEP s a pair.
func _line(shooter: int, target: int, sm, tm) -> bool:
	var key := shooter * 16 + target
	var c: Array = _los.get(key, [-100.0, false])
	if m.mission_t - float(c[0]) < LOS_KEEP:
		return bool(c[1])
	var a: Vector3 = (sm.pos as Vector3) + Vector3(0, 12.0, 0)
	var ok := Wingman.los_exact(a, (tm.pos as Vector3) + Vector3(0, 9.0, 0)) or Wingman.los_exact(a, (tm.pos as Vector3) + Vector3(0, 17.0, 0))
	_los[key] = [m.mission_t, ok]
	return ok


static func _kind_word(kind: String) -> String:
	return {"r": "round", "b": "blade", "x": "burst"}.get(kind, kind)


## (host) A guest's hits (its own rounds, blade and bursts, judged on its screen): untrusted, each through _host_hit.
func _guest_hits(h, from_slot: int) -> void:
	if not h is Array:
		return
	for x in (h as Array).slice(0, HIT_CAP):
		if not x is Array or (x as Array).size() < 4 or not x[3] is String or not x[1] is String:
			continue
		var at := Vector3.INF
		if (x as Array).size() >= 7:
			at = Vector3(_num(x[4], INF), _num(x[5], INF), _num(x[6], INF))
		_host_hit(from_slot, int(_num(x[0], -1.0)), (x[1] as String).left(8), _num(x[2], -1.0), (x[3] as String).left(2), at)


## A number from the wire, else `def` (not a number, or not finite).
static func _num(v, def: float) -> float:
	return float(v) if (v is int or (v is float and is_finite(v))) else def


# =========================================================================================
# The score (the host keeps it)
# =========================================================================================

func _on_my_died(cause: String) -> void:
	_loss(Net.my_slot, cause)


func _on_net_died(slot: int, cause: String) -> void:
	if slot != Net.my_slot and Net.is_human(slot):
		_loss(slot, String(cause))


## (host) A pilot lost: a death, and a kill for the rival whose hit came last (not the BETA's doing).
func _loss(slot: int, cause: String) -> void:
	if ended or _down.has(slot) or not Net.is_human(slot):
		return
	_down[slot] = true
	deaths[slot] = int(deaths.get(slot, 0)) + 1
	var by := -1
	var l: Array = _last.get(slot, [])
	var how := "beta" if _beta(cause) else ("ejected" if cause == "EJECTED" else "")
	if not l.is_empty() and m.mission_t - float(l[1]) <= CREDIT_S and how != "beta" and rivals(int(l[0]), slot):
		by = int(l[0])
		kills[by] = int(kills.get(by, 0)) + 1
		how = String(l[2])
	_last.erase(slot)
	LogBatch.out("PVP %.1f %s: slot %d (%s) %s (%s)%s; kills %s, deaths %s" % [m.mission_t, "KILL" if by >= 0 else "DEATH", slot, _cs(slot),
		"killed by slot %d (%s), %s" % [by, _cs(by), _kind_word(how)] if by >= 0 else "down, no killer", cause,
		"" if mode != "teams" else ", %s %d - %d %s" % [TEAM_NAMES[0], _team_kills()[0], _team_kills()[1], TEAM_NAMES[1]], _tally(kills), _tally(deaths)])
	var d := {"k": "kill", "v": slot, "by": by, "how": how, "ks": kills.duplicate(), "ds": deaths.duplicate()}
	_send(d)
	_on_kill(d)
	_check_goal()


## A death the BETA (or a Laser-class) caused: no killer.
static func _beta(cause: String) -> bool:
	var k := DeathCause.which(cause)
	if k != "":
		return not k.begins_with("tsf")
	var u := cause.strip_edges().to_upper()
	return u == DeathCause.OVERRUN or u.contains("CLASS") or u.contains("LASER") or u.contains("BREACH") or u.contains("EATEN")


func _team_kills() -> Array:
	var t := [0, 0]
	for s in kills:
		if team.has(s):
			t[int(team[s])] += int(kills[s])
	return t


static func _tally(d: Dictionary) -> String:
	return ", ".join(d.keys().map(func(s): return "%d:%d" % [int(s), int(d[s])]))


## (host) The goal met: the end.
func _check_goal() -> void:
	if goal <= 0 or ended:
		return
	if mode == "teams":
		var t := _team_kills()
		for i in 2:
			if int(t[i]) >= goal:
				_end(i, "goal")
				return
	else:
		for s in kills:
			if int(kills[s]) >= goal:
				_end(int(s), "goal")
				return


## The side ahead now: a team (TEAMS) or a slot (FFA); -1 level.
func _leader() -> int:
	if mode == "teams":
		var t := _team_kills()
		return -1 if t[0] == t[1] else (0 if t[0] > t[1] else 1)
	var best := -1
	var bk := -1
	for s in kills:
		if int(kills[s]) > bk:
			bk = int(kills[s])
			best = int(s)
		elif int(kills[s]) == bk:
			best = -1
	return best


## (host) The match is over: every machine told; with the goal met, the sortie's results go out (the world stops behind them).
func _end(w: int, why: String) -> void:
	if ended:
		return
	var d := {"k": "end", "w": w, "why": why, "ks": kills.duplicate(), "ds": deaths.duplicate()}
	_send(d)
	_on_end(d)
	if why == "goal" and m.hud.results.is_empty():
		var rows: Array = m._results_rows()
		Net.send_results(rows)
		m._show_results(rows)


# =========================================================================================
# The network
# =========================================================================================

## (host) To every other machine.
func _send(d: Dictionary) -> void:
	Net.send_sortie_ev("pvp", d)


func _on_ev(kind: String, d: Dictionary, from_slot: int) -> void:
	if kind != "pvp" or not d is Dictionary:
		return
	if Net.is_host():
		if from_slot != Net.my_slot and d.has("h"):
			_guest_hits(d["h"], from_slot)
		if from_slot != Net.my_slot and d.has("ml"):
			_guest_lock(d["ml"], from_slot)
		return  # (a guest sends hits and its missile locks alone: the rest is the host's word, Net._sortie_ev)
	match str(d.get("k", "")):
		"teams":
			if d.get("t") is Dictionary:
				var t := {}
				for s in (d["t"] as Dictionary).keys().slice(0, Net.MAX_PILOTS):
					var sl := int(_num(s, -1.0))
					if sl >= 1 and sl <= Net.MAX_PILOTS:
						t[sl] = clampi(int(_num(d["t"][s], 0.0)), 0, 1)
				if t != team:
					LogBatch.out("PVP the host's teams differ from mine: %s (mine %s)" % [t, team])
				team = t
				_dirty = true
		"kill":
			_take_tally(d)
			var v := int(_num(d.get("v"), -1.0))
			if v >= 1 and v <= Net.MAX_PILOTS:
				_on_kill({"v": v, "by": clampi(int(_num(d.get("by"), -1.0)), -1, Net.MAX_PILOTS), "how": str(d.get("how", "")).left(8)})
		"ml":  # (the host's word: a rival's missile lock on me on / off, MissileLock.warn)
			var by := int(_num(d.get("by"), -1.0))
			if by >= 1 and by <= Net.MAX_PILOTS and by != Net.my_slot:
				MissileLock.warn(by, int(_num(d.get("on"), 0.0)) != 0)
		"end":
			if not ended:
				_take_tally(d)
				_on_end({"w": clampi(int(_num(d.get("w"), -1.0)), -1, Net.MAX_PILOTS), "why": str(d.get("why", "")).left(8)})


## The host's tally (every pilot's kills and deaths) over mine.
func _take_tally(d: Dictionary) -> void:
	for pair in [["ks", kills], ["ds", deaths]]:
		var src = d.get(pair[0])
		if not src is Dictionary:
			continue
		var dst: Dictionary = pair[1]
		for s in (src as Dictionary).keys().slice(0, Net.MAX_PILOTS):
			var sl := int(_num(s, -1.0))
			if sl >= 1 and sl <= Net.MAX_PILOTS:
				dst[sl] = clampi(int(_num(src[s], 0.0)), 0, 9999)
	_dirty = true


## THE MISSILE LOCK WORD (MissileLock: my seeker's lock on a rival, or my missiles on their way at it, on / off): to that
## pilot's machine, through the host. Nothing of the lock itself goes (the locks are this machine's own).
func send_lock(slot: int, on: bool) -> void:
	if ended or (on and not is_foe(slot)):
		return
	if Net.is_host():
		_lock_to(Net.my_slot, slot, on)
	elif Net.online():
		Net.send_sortie_ev("pvp", {"ml": [slot, 1 if on else 0]})


## (host) A guest's word [target slot, on]: a rival of its, the guest up in its machine (for an "on"), ML_RATE a second at most.
func _guest_lock(v, from_slot: int) -> void:
	if not v is Array or (v as Array).size() != 2:
		return
	var tgt := int(_num(v[0], -1.0))
	var on := int(_num(v[1], 0.0)) != 0
	if tgt < 1 or tgt > Net.MAX_PILOTS or not rivals(from_slot, tgt):
		return
	var sm = _machine(from_slot)
	if on and (sm == null or not bool(sm.alive) or String(sm.phase) != "mech"):
		return
	var b: Array = _ml_budget.get(from_slot, [0.0, 0])
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(b[0]) >= 1.0:
		b = [now, 0]
	if int(b[1]) >= ML_RATE:
		return
	b[1] = int(b[1]) + 1
	_ml_budget[from_slot] = b
	_lock_to(from_slot, tgt, on)


## (host) The word to the locked pilot: my own warning, or a guest's (the sortie event "pvp" {k: ml} to that slot alone).
func _lock_to(shooter: int, target: int, on: bool) -> void:
	if target == Net.my_slot:
		MissileLock.warn(shooter, on)
	elif Net.online():
		Net.send_sortie_ev("pvp", {"k": "ml", "by": shooter, "on": 1 if on else 0}, target)


# =========================================================================================
# The tick
# =========================================================================================

func _process(dt: float) -> void:
	if m == null or not is_instance_valid(m) or m.player == null:
		return
	if Net.is_host():
		_host_tick()
	else:
		_hit_t -= dt
		if _hit_t <= 0.0 and not _hitq.is_empty():
			_hit_t = HIT_EVERY
			Net.send_sortie_ev("pvp", {"h": _hitq.slice(0, HIT_CAP)})
			_hitq = _hitq.slice(HIT_CAP)
	if not ended and not m.hud.results.is_empty():
		# (the mission's own end, no goal met: the winner by the tally; the host says so too)
		if Net.is_host():
			_end(_leader(), "mission")
		else:
			_on_end({"w": _leader(), "why": "mission"})
	_test_tick(dt)
	_hud_tick()


## (host) Each pilot's machine: the pod out (an ejection) is a loss; a fresh machine up again can't be hit for a moment.
func _host_tick() -> void:
	for s in _humans():
		var w = _machine(s)
		if w == null:
			continue
		var ph := String(w.phase)
		if ph == "pod" and String(_phase.get(s, "mech")) == "mech" and bool(w.alive):
			_loss(s, "EJECTED")
		_phase[s] = ph
		var up: bool = bool(w.alive) and ph == "mech"
		if up and not bool(_was_up.get(s, true)):
			_safe[s] = m.mission_t + SPAWN_SAFE
			_down.erase(s)
		_was_up[s] = up


# =========================================================================================
# The HUD: the score, the kill feed, the scoreboard (the tactical map's key held), the results
# =========================================================================================

func _build_hud() -> void:
	_box = Control.new()
	_box.name = "PvpHud"
	_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.hud.get_parent().add_child(_box)
	_strip = _rich(16)
	_feed_l = _rich(14)
	_board = Control.new()
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.visible = false
	_box.add_child(_board)
	for _i in 2:
		var bg := ColorRect.new()
		bg.color = Color(0.02, 0.04, 0.06, 0.82)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_board.add_child(bg)
		_bp.append(bg)
		_bl.append(_rich(16, _board))
	_res = Control.new()
	_res.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_res.set_anchors_preset(Control.PRESET_FULL_RECT)
	_res.visible = false
	_box.add_child(_res)
	var rbg := ColorRect.new()
	rbg.color = Color(0.015, 0.025, 0.035, 1.0)  # (in place of the debrief: it's hidden, and not clicked through)
	rbg.set_anchors_preset(Control.PRESET_FULL_RECT)
	rbg.mouse_filter = Control.MOUSE_FILTER_STOP
	_res.add_child(rbg)
	_res_l = _rich(20, _res)
	_res_t = _rich(20, _res)
	_res_f = _rich(20, _res)


func _rich(size: int, parent: Control = null) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("normal_font_size", size)
	l.add_theme_font_size_override("bold_font_size", size)
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	(parent if parent != null else _box).add_child(l)
	return l


static func _hex(c: Color) -> String:
	return "#" + c.to_html(false)


## A pilot's name in their side's colour (mine white).
func _who(slot: int) -> String:
	var c := Color.WHITE if slot == Net.my_slot else (RED if is_foe(slot) else GREEN)
	return "[color=%s]%s[/color]" % [_hex(c), _cs(slot)]


## (the tables) the name, the slot after it, dim.
func _who_slot(slot: int) -> String:
	return "%s [color=%s]%02d[/color]" % [_who(slot), _hex(GREY), slot]


## Every machine: a pilot down (the host's word, or the host's own), its kill feed line and what it means for me.
func _on_kill(d: Dictionary) -> void:
	var v := int(d["v"])
	var by := int(d.get("by", -1))
	var how := String(d.get("how", ""))
	var line := ""
	if by >= 0:
		line = "%s [color=%s]KILLED[/color] %s" % [_who(by), _hex(GREY), _who(v)]
	elif how == "beta":
		line = "%s [color=%s]DOWN: BETA[/color]" % [_who(v), _hex(AMBER)]
	elif how == "ejected":
		line = "%s [color=%s]EJECTED[/color]" % [_who(v), _hex(GREY)]
	else:
		line = "%s [color=%s]DOWN[/color]" % [_who(v), _hex(GREY)]
	_feed.append([line, m.mission_t + FEED_S])
	if _feed.size() > FEED_N:
		_feed = _feed.slice(_feed.size() - FEED_N)
	_feed_dirty = true
	_dirty = true
	if by == Net.my_slot and v != Net.my_slot:
		m.hud.toast("YOU KILLED %s" % _cs(v), 2.5)
		if Game.swarm != null:
			Game.swarm.mark_kill_ms = Time.get_ticks_msec()  # (the reticle's kill mark)
	elif v == Net.my_slot and by >= 0:
		m.hud.toast("KILLED BY %s" % _cs(by), 3.0)
	if not Net.is_host():
		LogBatch.out("PVP %.1f the host says: slot %d (%s) %s; kills %s, deaths %s" % [m.mission_t, v, _cs(v), "killed by slot %d (%s)" % [by, _cs(by)] if by >= 0 else "down (%s)" % how,
			_tally(kills), _tally(deaths)])


## Every machine: the match is over (the goal met, or the mission's own end): the results over the debrief.
func _on_end(d: Dictionary) -> void:
	ended = true
	win = int(d.get("w", -1))
	why_end = String(d.get("why", ""))
	_hitq.clear()
	_dirty = true
	LogBatch.out("PVP END %.1f (%s): %s; kills %s, deaths %s%s" % [m.mission_t, "the kill goal" if why_end == "goal" else "the mission's end", _winner_text(),
		_tally(kills), _tally(deaths), "" if mode != "teams" else ", %s %d - %d %s" % [TEAM_NAMES[0], _team_kills()[0], _team_kills()[1], TEAM_NAMES[1]]])
	_show_results()


func _winner_text() -> String:
	if win < 0:
		return "DRAW"
	if mode == "teams":
		return "%s WINS" % TEAM_NAMES[clampi(win, 0, 1)]
	return "%s WINS" % _cs(win)


## The pilots in the scoreboard's order: the most kills first, then the fewest deaths; by team in TEAMS.
func _rows() -> Array:
	var out := _humans()
	for s in kills:
		if not out.has(int(s)):
			out.append(int(s))  # (one who left: still on the board)
	out.sort_custom(func(a, b):
		var ta := int(team.get(a, 0)) if mode == "teams" else 0
		var tb := int(team.get(b, 0)) if mode == "teams" else 0
		if ta != tb:
			return ta < tb
		if int(kills.get(a, 0)) != int(kills.get(b, 0)):
			return int(kills.get(a, 0)) > int(kills.get(b, 0))
		return int(deaths.get(a, 0)) < int(deaths.get(b, 0)))
	return out


## The table: PILOT (TEAM) KILLS DEATHS.
func _table() -> String:
	var cols := 4 if mode == "teams" else 3
	var t := "[table=%d]" % cols
	var dim := _hex(GREY)
	t += "[cell][color=%s]PILOT     [/color][/cell]" % dim
	if mode == "teams":
		t += "[cell][color=%s]TEAM     [/color][/cell]" % dim
	t += "[cell][color=%s]KILLS   [/color][/cell][cell][color=%s]DEATHS[/color][/cell]" % [dim, dim]
	for s in _rows():
		t += "[cell]%s     [/cell]" % _who_slot(s)
		if mode == "teams":
			t += "[cell]%s[/cell]" % TEAM_NAMES[int(team.get(s, 0))]
		t += "[cell]%d[/cell][cell]%d[/cell]" % [int(kills.get(s, 0)), int(deaths.get(s, 0))]
	return t + "[/table]"


func _show_results() -> void:
	var col := CYAN
	if win >= 0:
		var mine: bool = (mode == "teams" and int(team.get(Net.my_slot, -1)) == win) or (mode == "ffa" and win == Net.my_slot)
		col = GREEN if mine else RED
	var winner := Lang.t("DRAW", DRAW_CTX) if win < 0 else _winner_text()
	var s := "[center][font_size=34][color=%s]%s[/color][/font_size]\n" % [_hex(col), winner]
	s += "[color=%s]PVP RESULTS   /   %s   /   OFF THE RECORD[/color]\n" % [_hex(GREY), ("FIRST TO %d KILL%s" % [goal, "" if goal == 1 else "S"]) if why_end == "goal" else "THE MISSION'S END"]
	if mode == "teams":
		var t := _team_kills()
		s += "[font_size=26][color=%s]%s %d[/color]   [color=%s]%d %s[/color][/font_size]" % [_hex(GREEN if int(team.get(Net.my_slot, 0)) == 0 else RED), TEAM_NAMES[0], t[0],
			_hex(GREEN if int(team.get(Net.my_slot, 0)) == 1 else RED), t[1], TEAM_NAMES[1]]
	_res_l.text = s + "[/center]"
	_res_t.text = _table()
	_res_f.text = "[center][color=%s]%s[/color][/center]" % [_hex(AMBER), ("[%s] RETURN TO BASE" % KeyBinds.short("restart")) if Net.is_host() else "WAITING FOR THE HOST"]
	_res.visible = true
	_board.visible = false


func _hud_tick() -> void:
	var vs: Vector2 = _box.size
	if vs != _vs:
		_vs = vs
		_dirty = true
		_feed_dirty = true
	var t: float = m.mission_t
	if not _feed.is_empty() and t > float(_feed[0][1]):
		_feed = _feed.filter(func(f): return t <= float(f[1]))
		_feed_dirty = true
	var gn := ceili(GRACE - t) if t < GRACE else -1
	if gn != _grace_n:
		_grace_n = gn
		_dirty = true
	if _res.visible:
		# (the table centred by its own width, under the winner; the key under it)
		var y := maxf(vs.y * 0.18, 60.0)
		_res_l.size = Vector2(minf(vs.x - 80.0, 760.0), 0)
		_res_l.position = Vector2((vs.x - _res_l.size.x) * 0.5, y)
		y += _res_l.get_content_height() + 26.0
		_res_t.size = Vector2(minf(vs.x - 80.0, 760.0), 0)
		_res_t.position = Vector2((vs.x - minf(float(_res_t.get_content_width()), _res_t.size.x)) * 0.5, y)
		y += _res_t.get_content_height() + 34.0
		_res_f.size = _res_l.size
		_res_f.position = Vector2(_res_l.position.x, y)
		_strip.visible = false
		_feed_l.visible = false
		return
	# The score and the feed under the radio's box, top centre (SimBout's spot); not while I'm down (OpRespawn's countdown and
	# the spectating header are there then).
	var up: bool = m.player.alive and m.player.phase == "mech"
	_strip.visible = up
	_feed_l.visible = up and not _feed.is_empty()
	if _dirty:
		_dirty = false
		_strip.text = _strip_text()
		_strip.size = Vector2(640, 0)
		_strip.position = Vector2((vs.x - 640.0) * 0.5, STRIP_Y)
		if _board.visible:
			_board_text()
	if _feed_dirty:
		_feed_dirty = false
		_feed_l.text = "[center]" + "\n".join(_feed.map(func(f): return String(f[0]))) + "[/center]"
		_feed_l.size = Vector2(640, 0)
		_feed_l.position = Vector2((vs.x - 640.0) * 0.5, STRIP_Y + 24.0)
	# The whole board while the tactical map's key is held: under the score line, a column either side of the reticle (the
	# feed hidden under it).
	var want: bool = Input.is_action_pressed("tactical_map") or (_board_at >= 0.0 and t >= _board_at)
	if want != _board.visible:
		_board.visible = want
		if want:
			_board_text()
	if _board.visible:
		_feed_l.visible = false
		var wd := 0.0
		var ht := 0.0
		for l in _bl:
			wd = maxf(wd, float(l.get_content_width()))
			ht = maxf(ht, float(l.get_content_height()))
		wd = maxf(wd + 24.0, 220.0)
		for i in 2:
			var x: float = vs.x * 0.5 - BOARD_GAP * 0.5 - wd if i == 0 else vs.x * 0.5 + BOARD_GAP * 0.5
			_bp[i].position = Vector2(x, STRIP_Y + 28.0)
			_bp[i].size = Vector2(wd, ht + 16.0)
			_bl[i].size = Vector2(wd - 24.0, 0)
			_bl[i].position = _bp[i].position + Vector2(12, 8)


## The board's two columns: TEAMS my team left (green), theirs right (red); FREE FOR ALL the pilots by kills, split in two.
func _board_text() -> void:
	var rows := _rows()
	if mode == "teams":
		var mt := int(team.get(Net.my_slot, 0))
		var tk := _team_kills()
		for i in 2:
			var tm := mt if i == 0 else 1 - mt
			_bl[i].text = _col_table(rows.filter(func(s): return int(team.get(s, 0)) == tm), "[color=%s]%s  %d[/color]" % [_hex(GREEN if i == 0 else RED), TEAM_NAMES[tm], tk[tm]])
	else:
		var half := ceili(rows.size() * 0.5)
		_bl[0].text = _col_table(rows.slice(0, half), "[color=%s]FREE FOR ALL[/color]" % _hex(CYAN))
		_bl[1].text = _col_table(rows.slice(half), "[color=%s]FIRST TO %d[/color]" % [_hex(CYAN), goal] if goal > 0 else "[color=%s]NO KILL GOAL[/color]" % _hex(CYAN))


## A column: its title, then PILOT KILLS DEATHS.
func _col_table(slots: Array, title: String) -> String:
	var dim := _hex(GREY)
	var t := title + "\n[table=3][cell][color=%s]PILOT     [/color][/cell][cell][color=%s]KILLS   [/color][/cell][cell][color=%s]DEATHS[/color][/cell]" % [dim, dim, dim]
	for s in slots:
		t += "[cell]%s     [/cell][cell]%d[/cell][cell]%d[/cell]" % [_who_slot(s), int(kills.get(s, 0)), int(deaths.get(s, 0))]
	return t + "[/table]"


## One line: the score (my side green, theirs red), the goal, my kills and deaths; the weapons hold's countdown first.
func _strip_text() -> String:
	if _grace_n > 0:
		return "[center][color=%s]PVP: WEAPONS FREE IN %d[/color][/center]" % [_hex(AMBER), _grace_n]
	var score := ""
	if mode == "teams":
		var t := _team_kills()
		var mt := int(team.get(Net.my_slot, 0))
		score = "[color=%s]%s %d[/color] [color=%s]-[/color] [color=%s]%d %s[/color]" % [_hex(GREEN), TEAM_NAMES[mt], t[mt], _hex(GREY), _hex(RED), t[1 - mt], TEAM_NAMES[1 - mt]]
	else:
		var lead := -1
		var lk := -1
		for s in kills:
			if int(s) != Net.my_slot and int(kills[s]) > lk:
				lk = int(kills[s])
				lead = int(s)
		score = "[color=%s]YOU %d[/color] [color=%s]-[/color] [color=%s]%s[/color]" % [_hex(GREEN), int(kills.get(Net.my_slot, 0)), _hex(GREY), _hex(RED),
			("%s %d" % [_cs(lead), lk]) if lead >= 0 else "NO RIVALS"]
	return "[center]%s   [color=%s]%s   K/D %d / %d[/color][/center]" % [score, _hex(CYAN), ("FIRST TO %d" % goal) if goal > 0 else "NO KILL GOAL",
		int(kills.get(Net.my_slot, 0)), int(deaths.get(Net.my_slot, 0))]


# =========================================================================================
# Tests
# =========================================================================================

func _test_tick(dt: float) -> void:
	if ended or m.mission_t < GRACE + 1.0:
		return
	if _ff_test and m.mission_t > GRACE + 3.0:
		_ff_test = false
		var mates := _humans().filter(func(s): return is_mate(s))
		if mates.is_empty():
			LogBatch.out("PVP TEST team-mate hit: no team-mate here")
		else:
			LogBatch.out("PVP TEST a hit on my team-mate slot %d (%s), sent as any" % [mates[0], _cs(mates[0])])
			_hit(int(mates[0]), "torso", 10.0, "r")
	if _blade_test and m.mission_t > GRACE + 4.0:
		_blade_test = false
		var f = _nearest_foe(100000.0, false)
		if f == null:
			LogBatch.out("PVP TEST blade: no rival")
		else:
			LogBatch.out("PVP TEST a cut on slot %d (%s) at %.0f m" % [int(f.slot), _cs(int(f.slot)), m.player.pos.distance_to(f.pos)])
			blade_hit(int(f.slot), {"part": "torso", "at": (f.pos as Vector3) + Vector3(0, 10.0, 0)}, Vector3.FORWARD, SwordCqb.SLASH_DMG, "cut")
	if _ml_test > 0:
		_ml_test_tick(dt)
	if _fire_dmg > 0.0 and m.player.alive and m.player.phase == "mech" and m.weapons != null:
		_fire_t -= dt
		if _fire_t > 0.0:
			return
		_fire_t = 0.125
		var f = _nearest_foe(650.0, true)
		if f == null:
			return
		var eye: Vector3 = m.player.pos + Vector3(0, 11.0, 0)
		var tp: Vector3 = (f.pos as Vector3) + Vector3(0, 11.5, 0)  # (the torso's middle)
		var pk: ProjectileKind = Equipment.gun_stats(WeaponMeshes.player_type(1)).get("pj", null) if _fire_pj else null
		if pk != null and not pk.plain:
			var gs: Dictionary = Equipment.gun_stats(WeaponMeshes.player_type(1))
			_fire_t = 1.0 / maxf(float(gs.get("rate", 3.0)), 0.5)
			var sp := pk.speed if pk.speed > 0.0 else Weapons.BULLET_SPEED
			var tt := eye.distance_to(tp) / sp
			tp += (f.vel as Vector3) * tt + Vector3(0, 4.9 * pk.gravity * tt * tt, 0)
			var aim := (tp - eye).normalized()
			m.weapons.projectiles().fire_gun(pk, 1, eye, aim * sp, aim, 0.0, sp, _fire_dmg, 1)
		elif _fire_direct:
			seg_hit(eye, tp + (tp - eye).normalized() * 8.0, eye, _fire_dmg)
		else:
			var tt := eye.distance_to(tp) / Weapons.BULLET_SPEED
			tp += (f.vel as Vector3) * tt + Vector3(0, 4.9 * tt * tt, 0)  # (led, and over the drop)
			m.weapons._spawn(eye, (tp - eye).normalized() * Weapons.BULLET_SPEED, _fire_dmg, 0.0, 1.0, true, Net.my_slot)
		_test_shots += 1
		if _test_shots == 1 or _test_shots % 40 == 0:
			LogBatch.out("PVP TEST %.1f firing at slot %d (%s) %.0f m off: %d rounds" % [m.mission_t, int(f.slot), _cs(int(f.slot)), eye.distance_to(tp), _test_shots])


func _nearest_foe(within: float, sight: bool):
	var best = null
	var bd := within
	for s in m.remotes:
		var rp = m.remotes[s]
		if not is_instance_valid(rp) or not rp.alive or rp.phase != "mech" or not is_foe(int(s)):
			continue
		var d: float = m.player.pos.distance_to(rp.pos)
		if d < bd and (not sight or Wingman.los_exact(m.player.pos + Vector3(0, 12, 0), (rp.pos as Vector3) + Vector3(0, 9, 0))):
			bd = d
			best = rp
	return best


## (--pvp-ml-test, a mod's missile rack fitted: --rack=; a calm autopilot, e.g. --auto=walk) THE MISSILE LOCK in PvP, live: turned
## square on to the nearest rival within the rack's lock range, RACK SALVO held ML_HOLD s (the seeker locks it: MissileLock sends
## it the MISSILE LOCK word through the host), then let go (the salvo at it); ML_SALVOS times, ML_GAP s apart. The keys go on over
## the autopilot's each tick (test_auto). Each step logged: PVP TEST ML; with --mllog and --pjlog the locks, the words, the missiles.
const ML_HOLD := 2.0
const ML_GAP := 8.0
const ML_SALVOS := 2


func _ml_test_tick(dt: float) -> void:
	var p = m.player
	var rk = m.weapons.pauldron if m.weapons != null else null
	if not p.alive or p.phase != "mech" or rk == null:
		return
	_ml_t += dt
	if _ml_test == 1:
		if _ml_salvos >= ML_SALVOS or _ml_t < (ML_GAP if _ml_salvos > 0 else 0.0):
			return
		var f = _nearest_foe(rk.pk.lock_range * 0.9, false)
		if f == null:
			return
		_ml_rp = f
		_ml_t = 0.0
		_ml_test = 2
		LogBatch.out("PVP TEST ML %.1f RACK SALVO held on slot %d (%s) at %.0f m, %d missiles on the racks" % [m.mission_t, int(f.slot), _cs(int(f.slot)),
			(p.pos as Vector3).distance_to(f.pos), int(rk.left)])
	elif _ml_test == 2 and _ml_t >= ML_HOLD:
		var ml = m.weapons.missile_lock
		LogBatch.out("PVP TEST ML %.1f let go: %d lock(s)" % [m.mission_t, int(ml.n) if ml != null else -1])
		_ml_salvos += 1
		_ml_t = 0.0
		_ml_test = 1


## (main._autopilot, each tick after the autopilot's own keys) --pvp-ml-test's RACK SALVO held and its aim on the rival.
func test_auto(p) -> void:
	if _ml_test == 2 and not ended:
		p.auto["rack_fire"] = true
		if is_instance_valid(_ml_rp):
			_ml_aim(_ml_rp)


## (--pvp-ml-test) My machine turned square on to a rival's, the guns on its middle (as the debug scenes' "aim").
func _ml_aim(rp) -> void:
	var p = m.player
	var to: Vector3 = (rp.pos as Vector3) + Vector3(0, SPHERE_Y, 0) - m.weapons.aim_from()
	p.yaw = atan2(-to.x, -to.z)
	p.yaw_target = p.yaw
	p.aim_pitch = atan2(to.y, Vector2(to.x, to.z).length())


## A rival's machine as my blade, knife and fists find it (the "sword_target" group: SwordCqb._cut_world, CqbKnife, HandGrab).
class Blade extends Node:
	var slot := 0

	func _ready() -> void:
		add_to_group("sword_target")

	func sword_test(b: PackedVector3Array, a: PackedVector3Array) -> Dictionary:
		var pm: PvpMatch = PvpMatch.live
		if pm == null or pm.ended or not pm.is_foe(slot):
			return {}
		var rp = pm.m.remotes.get(slot)
		if not is_instance_valid(rp) or not rp.alive or rp.phase != "mech" or (b[2] as Vector3).distance_to(rp.pos) > 40.0:
			return {}
		var at := MeleeAI._vs_body(b, a, rp.pos)
		if not at.is_finite():
			return {}
		var h := at.y - (rp.pos as Vector3).y
		var lx: float = (Basis(Vector3.UP, float(rp.yaw)).inverse() * (at - (rp.pos as Vector3))).x
		var side := "l_" if lx < 0.0 else "r_"
		return {"part": side + "leg" if h < 8.0 else (side + "arm" if absf(lx) > 3.0 else "torso"), "at": at}

	func sword_hit(hit: Dictionary, way: Vector3, dmg: float, _by, what := "cut") -> String:
		var pm: PvpMatch = PvpMatch.live
		return pm.blade_hit(slot, hit, way, dmg, what) if pm != null else ""
