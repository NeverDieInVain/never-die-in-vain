class_name CqbKnife
extends RefCounted
## THE TYPE-65 CQB KNIFE (the Developer 2026-10-16): the machine's last-ditch blade, for a machine with no
## Type-79 on its pylon. Stowed in a forearm compartment (assumed for now: no stowage model yet).
##
##   5                  no sword fitted: the knife drawn (a generic reach across to the other forearm and
##                      out) into a FREE hand (the left first, else the right: the Jian 8's ready pose, the knife
##                      in the left, the gun kept in the right; the Developer 2026-11-11), or put back. One knife, one
##                      hand: the other keeps its rifle, or stays empty (punch / grab: HandGrab). No free
##                      hand (both rifles in hand): holster one first (H + click)
##   LMB / RMB          left / right knife. Tap to slash, cut back and stab. Held: the stroke kept wound up, the soft lock on.
##   Tank on the hull   scrape automatically from idle or immediately on a press, one every SCRAPE_EVERY s.
## A rifle or empty hand keeps its own input. The blade uses its actual swept
## positions, and can land on one target per press.
##
## SwordCqb owns one and runs it each tick after the empty hands (HandGrab), whose punches and grab leave
## the knife hand alone. The model's arm follows through MechModel.punch_w / punch_palm (the punch's arm
## IK), the knife on the hand's node (MechV3.hold_knife); the cockpit's through FpArms.fist_hand and
## FpArms.knife_hand (forward grip, blade out past the thumb).

const DRAW_LEN := 0.9
const DRAW_SHOW := 0.5  # (of DRAW_LEN) the knife's out of the compartment: in the hand from here
const SHEATHE_LEN := 0.7
const STAB_DMG := 1.0  # a Tank-class in two, a Soldier-class in one, a Grappler-class in six
const STAB_PROP := 4.0
const STAB_R := 0.55  # m round the blade's path
## MeleeAI keeps its own rip cadence.
const RIP_LEN := 0.6
const RIP_HIT := 0.4  # (of RIP_LEN) the blade into the one on the hull
## Sample the Jian-8 mesh along +Y from the grip centre, past the
## guard to the point. MechV3 applies the machine's scale to all three.
const BLADE := [Vector3(0, 0.75, 0), Vector3(0, 1.4, 0), Vector3(0, 2.1, 0)]
## The right hand (torso frame; x mirrored for the left): the guard (up in front of the chest, the blade
## hanging), raised for the stab, driven down and out along the aim; the draw's reach across to the other
## forearm.
const GUARD_M := Vector3(3.4, 1.5, -2.8)  # (lower and further ahead than GPT's guard (3.9, 2.7, -1.6): that read as a raised wave, 2026-10-16: by the lower right chest, off the leg's line)
const GUARD_DIR := Vector3(0, -0.65, -0.76)  # (the blade forward-down at the guard, not hanging at the thigh)
## THE READY POSE (the Developer 2026-11-11: EXcaliburK117's Jian 8 CQC ready pose "for when a knife is out"): the knife arm out
## ahead at the shoulder's height, the blade pointed at the enemy, the knife side's shoulder turned forward (GUARD_TWIST, degrees);
## the legs in MechModel.STANCE_PRESETS "v3_knife". GUARD_OFF: the hand from the shoulder joint (torso frame, the right; x mirrored),
## so it sits the same on every machine's own shoulders (_guard_m).
const GUARD_OFF := Vector3(-0.55, -1.43, -4.15)
const GUARD_AIM := Vector3(-0.10, 0.50, -0.86)
const GUARD_TWIST := 16.0
## The Type-65 has one contact per stroke. A press late in a stroke can queue
## one follow-up. Keep the free hand available for a rifle, punch or grab.
const QUEUE_FROM := 0.38
const RESET_AFTER := 0.48
## (the Developer 2026-12-27: "a bit too strong, match it to 1h sword": the first after the sword's own quiet wait, then no sooner
## than its one-handed scrape comes round, pressed or not. It was one every 0.48 s, 0.32 s clicked.)
const SCRAPE_WAIT := SwordCqb.SCRAPE_IDLE
const SCRAPE_EVERY := SwordCqb.SCRAPE_LEN_1H  # s from one scrape's start to the next's
const SCRAPE_LEN := 0.32
const SCRAPE_AT := 0.42
const FP_GUARD := Vector3(4.10, -2.76, -7.30)
const FP_READY := Vector2(31.0, 51.0)
const FP_RIP := Vector3(2.0, -2.0, -8.0)
const FP_DRAW := Vector3(-1.6, -4.4, -6.0)
const DRAW_M := Vector3(-0.9, 0.5, -2.6)

## Right-hand keys, mirrored once. Time, palm relative to shoulder, blade
## direction, twist and lean in degrees, crouch, sensor fist and blade yaw/pitch.
## The sensor tracks use the same contact and hold times. The point
## leads the descending cut, rises on the return, then drives in from
## a tucked elbow. The link keys keep the wrist moving between taps.
const REST := [0.0, GUARD_OFF, GUARD_AIM, GUARD_TWIST, 0.0, 0.0, FP_GUARD, FP_READY]
const HOME := [1.0, GUARD_OFF, GUARD_AIM, GUARD_TWIST, 0.0, 0.0, FP_GUARD, FP_READY]
const KNIFE_MOVES := [
	{"name": "forehand", "len": 0.32, "hit": Vector2(0.29, 0.64), "keys": [
		REST,
		[0.22, Vector3(1.35, 0.4, -3.4), Vector3(0.35, 0.73, -0.68), -6.0, 2.0, 0.13, Vector3(4.62, -0.18, -6.62), Vector2(-12.0, 57.0)],
		[0.45, Vector3(-1.35, -0.85, -5.55), Vector3(0.16, 0.10, -0.99), 19.0, 12.0, 0.37, Vector3(1.91, -1.46, -8.63), Vector2(33.0, 22.0)],
		[0.66, Vector3(-4.0, -2.2, -3.6), Vector3(-0.79, -0.26, -0.56), 38.0, 14.0, 0.51, Vector3(-0.70, -2.64, -7.95), Vector2(67.0, -8.0)],
		[0.76, Vector3(-3.85, -2.2, -3.2), Vector3(-0.78, -0.18, -0.62), 36.0, 12.0, 0.46, Vector3(-0.88, -2.78, -7.50), Vector2(72.0, -10.0)],
		HOME], "link": [1.0, Vector3(-3.6, -2.35, -3.1), Vector3(-0.74, 0.06, -0.67), 34.0, 10.0, 0.44, Vector3(-0.53, -2.83, -7.25), Vector2(59.0, -9.0)]},
	{"name": "return cut", "len": 0.30, "hit": Vector2(0.28, 0.675), "keys": [
		REST,
		[0.20, Vector3(-3.9, -2.1, -3.5), Vector3(-0.59, 0.19, -0.78), 37.0, 12.0, 0.49, Vector3(-0.55, -2.65, -7.16), Vector2(55.0, -8.0)],
		[0.465, Vector3(-1.45, -1.3, -5.65), Vector3(-0.19, 0.29, -0.94), 22.0, 12.0, 0.37, Vector3(1.84, -1.31, -8.69), Vector2(28.0, 19.0)],
		[0.66, Vector3(1.7, 0.10, -3.95), Vector3(0.75, 0.48, -0.51), -7.0, 3.0, 0.13, Vector3(4.16, -0.54, -7.50), Vector2(-53.0, 34.0)],
		[0.76, Vector3(1.6, 0.12, -3.6), Vector3(0.58, 0.6, -0.59), -5.0, 1.0, 0.09, Vector3(4.36, -0.45, -7.17), Vector2(-64.0, 29.0)],
		HOME], "link": [1.0, Vector3(0.25, -0.95, -3.1), Vector3(0.12, 0.33, -0.94), 2.0, 0.0, 0.15, Vector3(3.87, -1.86, -6.46), Vector2(16.0, 31.0)]},
	{"name": "thrust", "len": 0.345, "hit": Vector2(0.35, 0.65), "keys": [
		REST,
		[0.22, Vector3(-0.41, -1.28, -2.45), Vector3(0.10, 0.17, -0.97), 2.0, 0.0, 0.25, Vector3(3.51, -2.64, -5.91), Vector2(41.0, 28.0)],
		[0.445, Vector3(-0.45, -0.69, -6.15), Vector3(0.23, 0.23, -0.95), 21.0, 13.0, 0.39, Vector3(2.06, -1.41, -9.16), Vector2(31.0, 20.0)],
		[0.61, Vector3(-0.45, -0.74, -6.15), Vector3(0.24, 0.245, -0.95), 22.0, 14.0, 0.42, Vector3(1.96, -1.35, -9.52), Vector2(29.0, 19.0)],
		[0.83, Vector3(-0.4, -1.3, -3.7), Vector3(0.08, 0.26, -0.97), 11.0, 5.0, 0.24, Vector3(2.93, -2.23, -6.97), Vector2(31.0, 29.0)],
		HOME]}
]
var _entry: Array = []
var _link: Array = []

## THE KNIFE HELD READY (the Developer 2026-12-17, asked whether the soft lock and its dash should work with the knife too: "Yes, add
## it"), as THE CHAMBERED BLADE: the button held on keeps the stroke at the top of its wind-up, HOLD_BACK (of the move) short of its
## contact window; let go and it lands as ever. A tap is the stroke as before. Not in NOE / HAF. While it's held SwordCqb's soft lock
## takes it as a chambered sword (SwordCqb._lock_held), at the knife's own distances: LOCK_BLADE, the point's reach out from the hull, to
## hit_r of the target's axis. A Tank-class on the hull is still scraped off by itself, then the stroke's wound up again.
const HOLD_BACK := 0.02
const HOLD_TOP := 0.27  # (the thrust's window opens late, the arm half out by then: held sooner)
const LOCK_BLADE := 5.5  # m (a Grappler-class is hit from 10 m off its middle, a Tank-class from ~9)
const LOCK_IN := 1.5  # m inside that the lock dash stops
const LOCK_LEAD := 0.05  # s of the closing speed the stroke's let go sooner by
var held := false
var holds := 0  # (tests)
var _hold_ok := false  # the button held since this stroke's press
var _down := false
var _again := false  # held when a scrape cut in: wound up again after it


var _move := -1
var _queued := false
var _idle := 0.0
var _latched_t := 0.0
var _scrape_at := -INF  # (cqb._t) the last scrape's start
var _rip_part := -1

var cqb  # SwordCqb
var player: PilotMech
var model: MechModel
var hand := -1  # the hand it's in (0 left, 1 right; -1 put away)
var phase := ""  # "draw" | "sheathe" | "stab" | "rip"
var t := 0.0
var _shown := false
var _landed := false
var _prev := PackedVector3Array()
var _rip_abs := Vector3.ZERO  # (render space) the one on the hull it goes for
var stabs := 0
var stab_hits := 0
var rips := 0


func _init(owner) -> void:
	cqb = owner
	player = owner.player
	model = owner.model


## Hand i empty: bare, or its rifle on the hip (not mid-move).
func free_hand(i: int) -> bool:
	if player.part_ratio("l_arm" if i == 0 else "r_arm") <= 0.0:
		return false
	return model._bare_hands or (model.holster_arm[i] and model._holster[i] < 0.0)


## The machine has no Type-79 to draw: 5 is the knife's (the Developer 2026-10-16: why would you want the
## knife if you have a sword).
func fitted() -> bool:
	return model != null and MechModel.is_v3(model.style) and not model.style_state.has("pylon_sword")


func toggle() -> void:
	if phase == "draw" or phase == "sheathe":
		return
	if hand >= 0:
		_go("sheathe")
		cqb._sfx("knife_draw", -8.0)
		cqb._say("TYPE-65 AWAY")
		return
	if not cqb.can_draw():
		return
	var i := -1
	if free_hand(0) and cqb.grab.phase == "":
		i = 0
	elif free_hand(1):
		i = 1
	if i < 0:
		cqb._say("HANDS FULL   [H + LMB / RMB] HOLSTER A RIFLE, THEN [5]")
		return
	hand = i
	_go("draw")
	cqb._sfx("knife_draw", -3.0)
	if cqb.main.has_method("battle_cry"):
		cqb.main.battle_cry()
	cqb._say("TYPE-65 KNIFE   [%s] SLASH / SLASH / STAB   [5] SHEATHE" % ["LMB", "RMB"][i])
	if cqb.main.get("cockpit") != null:
		cqb.main.cockpit.gesture("holster")
	if cqb.log_on:
		LogBatch.out("KNIFE draw %s at %.2f" % [["left", "right"][i], cqb._t])


func _go(ph: String) -> void:
	phase = ph
	held = false
	_hold_ok = false
	_again = false
	_queued = false
	_entry = []
	_link = []
	_idle = 0.0
	_latched_t = 0.0
	if ph != "stab":
		_move = -1
	t = 0.0
	_landed = false
	_prev = PackedVector3Array()


## Gone at once (dead, downed, out of the machine).
func drop() -> void:
	if hand < 0:
		return
	_place(hand, 0.0, Vector3.ZERO, Vector3.INF)
	model.knife_dir = Vector3.ZERO
	hand = -1
	_go("")
	_show(false)
	cqb.knife_gone()


## Each physics tick (SwordCqb.update, after HandGrab's).
var _test_draw := 3.0 if "--knife-draw" in OS.get_cmdline_user_args() else -1.0  # (tests: --knife-draw: [5] by itself 3 s in, for captures)


func update(dt: float) -> void:
	if _test_draw > 0.0:
		_test_draw -= dt
		if _test_draw <= 0.0:
			player.auto["knife_draw"] = true
	if hand < 0:
		if player.auto.has("knife_draw"):  # (tests: [5], the left rifle holstered first if it's in the hand)
			player.auto.erase("knife_draw")
			if not free_hand(1) and not free_hand(0):
				model.holster_hand(0, true, false)
			toggle()
		return
	if not player.alive or player.phase != "mech" or player.downed or player.pinned or not MechModel.is_v3(model.style):
		drop()
		return
	var i := hand
	if player.part_ratio("l_arm" if i == 0 else "r_arm") <= 0.0:  # (the knife's arm gone: the knife with it)
		cqb._say("TYPE-65 LOST")
		drop()
		return
	var live: bool = player.input_enabled and not cqb.chord_held()
	var btn := live and Input.is_action_just_pressed("fire_l" if i == 0 else "fire_r")
	_down = live and Input.is_action_pressed("fire_l" if i == 0 else "fire_r")
	if player.auto.has("knife_stab"):
		btn = true
		player.auto.erase("knife_stab")
	if phase == "":
		_idle += dt
		var reachable := Game.swarm != null and int(player.latched) > 0 and _reach_k() >= 0
		var can_scrape: bool = cqb.grab.phase == "" and not cqb.chord_held()
		var due: bool = cqb._t - _scrape_at >= SCRAPE_EVERY
		_latched_t = _latched_t + dt if reachable and can_scrape and live else 0.0
		if reachable and can_scrape and due and (btn or _latched_t >= SCRAPE_WAIT):
			_rip_start()
		elif btn:
			_strike_start()
	elif btn and phase == "stab" and t >= float(KNIFE_MOVES[_move]["len"]) * QUEUE_FROM:
		_queued = true
		# Buffered cuts carry the follow-through into the next wind-up. A late
		# click after recovery began keeps the normal return to guard.
		var move: Dictionary = KNIFE_MOVES[_move]
		if t <= float(move.len) * float(move["keys"][-2][0]):
			_link = move.get("link", [])
	t += dt
	_hold_tick(dt)
	var flip := Vector3(-1, 1, 1) if i == 0 else Vector3.ONE
	var gm := _guard_m()
	match phase:
		"draw":
			var u := t / DRAW_LEN
			model.knife_dir = GUARD_AIM * flip
			_show(u >= DRAW_SHOW)
			model.punch_twist = deg_to_rad(GUARD_TWIST) * SwordMoves.soft(clampf((u - 0.4) / 0.6, 0.0, 1.0)) * (1.0 if i == 1 else -1.0)  # (the knife shoulder turning forward as it comes up)
			var m: Vector3
			var f: Vector3
			if u < 0.45:  # (across to the other forearm's compartment)
				var k := SwordMoves.soft(u / 0.45)
				m = (gm * flip).lerp(DRAW_M * flip, k)
				f = (FP_GUARD * flip).lerp(FP_DRAW * flip, k)
			else:  # (and out, the blade turned down, up into the guard)
				var k2 := SwordMoves.soft((u - 0.45) / 0.55)
				m = (DRAW_M * flip).lerp(gm * flip, k2)
				f = (FP_DRAW * flip).lerp(FP_GUARD * flip, k2)
			_place(i, SwordMoves.soft(clampf(u / 0.3, 0.0, 1.0)), m, f)  # (eased off the rifle's hold, not snapped onto the reach)
			if u >= 1.0:
				phase = ""
		"sheathe":
			var u2 := t / SHEATHE_LEN
			_show(u2 < 0.55)
			var k3 := SwordMoves.soft(minf(u2 / 0.55, 1.0))
			model.punch_twist = deg_to_rad(GUARD_TWIST) * (1.0 - k3) * (1.0 if i == 1 else -1.0)
			var w := 1.0 - SwordMoves.span(u2, 0.6, 1.0)
			_place(i, w, (gm * flip).lerp(DRAW_M * flip, k3), (FP_GUARD * flip).lerp(FP_DRAW * flip, k3))
			if u2 >= 1.0:
				drop()
				if cqb.log_on:
					LogBatch.out("KNIFE away at %.2f" % cqb._t)
		"stab":
			_strike(i, flip)
		"rip":
			_scrape(i, flip, gm)
		_:
			_show(true)
			var sway := Vector3(randf_range(-0.03, 0.03), randf_range(-0.03, 0.03), 0.0)  # (a mechanical tremor, no bob: GPT)
			model.knife_dir = GUARD_AIM * flip
			model.punch_twist = deg_to_rad(GUARD_TWIST) * (1.0 if i == 1 else -1.0)
			_place(i, 1.0, gm * flip + sway, FP_GUARD * flip)
	cqb.knife_lock(dt)


## Each tick of a stroke whose button is still down: kept at the top of its wind-up. A clinger in reach is scraped off from here too
## (not in a hard dash: the stroke's wanted at its end).
func _hold_tick(dt: float) -> void:
	var was := held
	held = false
	if phase != "stab" or not _hold_ok:
		return
	if not _down or player.noe or player.haf:
		_hold_ok = false
		return
	var mv: Dictionary = KNIFE_MOVES[_move]
	var top := minf((mv["hit"] as Vector2).x - HOLD_BACK, HOLD_TOP) * float(mv["len"])
	if t < top:
		return
	t = top
	held = true
	if not was:
		holds += 1
		if cqb.log_on:
			LogBatch.out("KNIFE held ready (%s) at %.2f" % [mv["name"], cqb._t])
	var scrape: bool = player.hd_phase == HardDash.PHASE_NONE and Game.swarm != null and int(player.latched) > 0 and _reach_k() >= 0 and cqb.grab.phase == ""
	_latched_t = _latched_t + dt if scrape else 0.0
	if _latched_t >= SCRAPE_WAIT and cqb._t - _scrape_at >= SCRAPE_EVERY:
		_rip_start()
		_again = true


## The held stroke goes, as if the button were let go (SwordCqb._slock_auto).
func let_go() -> void:
	_hold_ok = false


## How near a blade point has to pass a BETA's axis to cut it (_stab_hit).
static func hit_r(kind: String) -> float:
	# A Grappler's movement radius includes the splayed legs. At
	# chest height the short blade must reach its narrower body.
	return float((Swarm.KINDS.get(kind, {}) as Dictionary).get("r", 3.0)) * (0.46 if kind == "grappler" else 0.8) + STAB_R


func _strike_start() -> void:
	_move = (_move + 1) % KNIFE_MOVES.size() if _idle < RESET_AFTER else 0
	_go("stab")
	_hold_ok = true
	stabs += 1
	cqb._sfx("knife_swing", -2.0)
	if cqb.log_on:
		LogBatch.out("KNIFE %s at %.2f" % [KNIFE_MOVES[_move]["name"], cqb._t])


func _strike(i: int, flip: Vector3) -> void:
	var mv: Dictionary = KNIFE_MOVES[_move]
	var u := minf(t / float(mv.len), 1.0)
	var keys: Array = mv["keys"]
	var j := 0
	while j < keys.size() - 2 and u > float(keys[j+1][0]):
		j += 1
	var a: Array = _entry if j == 0 and not _entry.is_empty() else keys[j]
	var b: Array = _link if j == keys.size() - 2 and not _link.is_empty() else keys[j+1]
	var s := inverse_lerp(float(keys[j][0]), float(keys[j+1][0]), u)
	# Carry the hand through contact. Ease on the load, extension and recovery.
	var w := SwordMoves.soft(s)
	if _move != 2 and (j == 1 or j == 2):
		w = s*s*(2.0-s) if j == 1 else s*(1.0+s-s*s)
	var sh := MechModel._sx(model.rig["arm"], 1.0)
	var palm := sh + (a[1] as Vector3).lerp(b[1], w)
	model.knife_dir = (a[2] as Vector3).lerp(b[2], w).normalized() * flip
	model.punch_twist = deg_to_rad(lerpf(a[3], b[3], w)) * flip.x
	model.punch_lean = maxf(model.punch_lean, deg_to_rad(lerpf(a[4], b[4], w)))
	model.punch_crouch = maxf(model.punch_crouch, lerpf(a[5], b[5], w))
	var wrist := (a[7] as Vector2).lerp(b[7], w)
	_place(i, 1.0, palm * flip, (a[6] as Vector3).lerp(b[6], w) * flip, wrist)
	var window: Vector2 = mv.hit
	if u >= window.x and u <= window.y:
		_stab_hit()
	if u >= 1.0:
		phase = ""
		if _queued and player.input_enabled and not cqb.chord_held():
			var carry := _link
			_strike_start()
			_entry = carry


func _part_at(k: int) -> int:
	var parts = cqb.main.get("cling_parts")
	return int(parts[k]) if parts is PackedByteArray and k >= 0 and k < parts.size() else 0


func _scrape(i: int, flip: Vector3, gm: Vector3) -> void:
	var u := minf(t / SCRAPE_LEN, 1.0)
	var inv := model.torso.global_transform.affine_inverse()
	if not _landed and _rip_k >= 0 and _rip_k < model._clingers.size():
		_rip_abs = model._clingers[_rip_k].global_position
	var spot: Vector3 = inv * _rip_abs
	var to := _clamp_reach(i, spot + Vector3(0.48 * flip.x, 0.4, -1.35))
	var from := gm * flip
	var cut := SwordMoves.span(u, 0.0, SCRAPE_AT) * (1.0 - SwordMoves.span(u, SCRAPE_AT, 1.0))
	var swipe := SwordMoves.span(u, 0.25, 0.68)
	var travel := Vector3(0.45 * flip.x, 1.8, 0.0) * (0.5 - swipe)
	var dir := (spot - to).normalized()
	model.knife_dir = (GUARD_AIM * flip).lerp(dir, cut).normalized()
	model.punch_twist = deg_to_rad(lerpf(GUARD_TWIST, 6.0, cut)) * flip.x
	model.punch_lean = maxf(model.punch_lean, deg_to_rad(8.0) * cut)
	var fp = cqb.main.get("fp_arms")
	var fto := FP_RIP * flip
	if fp != null:
		fto = ((fp.global_transform.affine_inverse() * _rip_abs) as Vector3).limit_length(9.0)
	var wrist := FP_READY.lerp(Vector2(54.0, -12.0), cut)
	_place(i, 1.0, from.lerp(to + travel, cut), (FP_GUARD * flip).lerp(fto + travel, cut), wrist)
	if u >= SCRAPE_AT and not _landed:
		_landed = true
		if _rip_k >= 0 and _reach_k() == _rip_k and _part_at(_rip_k) == _rip_part:
			_rip_kill()
	if u >= 1.0:
		phase = ""
		if _again and _down:
			_strike_start()


## The ready pose's knife hand on this machine (torso frame, the right): its own shoulder joint + GUARD_OFF.
func _guard_m() -> Vector3:
	return MechModel._sx(model.rig["arm"], 1.0) + GUARD_OFF


## The arm (model: punch_w / punch_palm, the reach the limit; seat: FpArms.fist_hand).
func _place(i: int, w: float, m: Vector3, f: Vector3, wrist := FP_READY) -> void:
	model.punch_w[i] = w
	if w > 0.0:
		model.punch_palm[i] = _clamp_reach(i, m)
	var fp = cqb.main.get("fp_arms")
	if fp != null:
		fp.fist_hand[i] = f if w > 0.0 else Vector3.INF
		fp.knife_wrist = wrist * w


func _clamp_reach(i: int, p: Vector3) -> Vector3:
	var sh := MechModel._sx(model.rig["arm"], -1.0 if i == 0 else 1.0)
	var r := (model.rig["elbow"] as Vector3).length() + model._grip.length() - 0.05
	return sh + (p - sh).limit_length(r)


## The knife in the hand (the model's, the cockpit's) or not.
func _show(on: bool) -> void:
	if on == _shown and model.knife_hand == (hand if on else -1):
		return
	_shown = on
	MechV3.hold_knife(model, hand if on else -1)
	var fp = cqb.main.get("fp_arms")
	if fp != null:
		fp.knife_hand = hand if on else -1


## The blade's points now (absolute world), from the knife on the model's hand.
func _blade() -> PackedVector3Array:
	var out := PackedVector3Array()
	var kn := model.rifles[hand].get_node_or_null("knife") as Node3D if hand >= 0 else null
	if kn == null:
		return out
	var xf := kn.global_transform
	for p in BLADE:
		out.append(xf * (p as Vector3) + Game.origin)
	return out


## The blade's path since last tick against the BETA (not those on the hull), the dummy, the props.
func _stab_hit() -> void:
	if _landed:
		return
	var b := _blade()
	if b.is_empty():
		return
	var a := _prev if _prev.size() == b.size() else b
	_prev = b
	var tip: Vector3 = b[2]
	var way := (tip - (a[2] as Vector3))
	way = way.normalized() if way.length_squared() > 0.0001 else -player.basis().z
	var landed := false
	var sw = Game.swarm
	if sw != null:
		var chosen := {}
		var closest := INF
		var at := Vector3.ZERO
		for o in sw.near(tip, 20.0):
			if Swarm.blatched(o) or not bool(Swarm.balive(o)):
				continue
			var kind := String(Swarm.bkind(o))
			var kd: Dictionary = Swarm.KINDS.get(kind, {})
			var h := float(kd.get("h", 3.0))
			var r := hit_r(kind)
			var near := Vector3.INF
			var d := INF
			for k in b.size():
				# (the body's axis, foot to crown, against each blade point's sweep)
				var pts := Geometry3D.get_closest_points_between_segments(a[k], b[k], Swarm.bpos(o), Swarm.bpos(o) + Vector3(0, h, 0))
				var dist := (pts[0] as Vector3).distance_squared_to(pts[1])
				if dist <= r * r and dist < d:
					d = dist
					near = pts[0]
			if not near.is_finite():
				continue
			if d < closest:
				closest = d
				chosen = o
				at = near
		if not chosen.is_empty():
			var o: Dictionary = chosen
			var id := int(o["id"])
			var near := at
			sw.hit_cause = Swarm.CAUSE_BLAST
			sw.blade_hit(o, STAB_DMG, way, player.slot, near, Swarm.HIT_KNIFE_BIT)
			landed = true
			stab_hits += 1
			if Game.gore != null:
				Game.gore.burst(near, 0.8, Color(0.55, 0.06, 0.05), 8)
			if cqb.log_on:
				LogBatch.out("KNIFE HIT %s #%d %s at %.2f" % [Swarm.bkind(o), id, "KILL" if not bool(Swarm.balive(o)) else "", cqb._t])
	for n in cqb.main.get_tree().get_nodes_in_group("sword_target"):
		if landed:
			break
		var hit: Dictionary = n.sword_test(b, a)
		if hit.is_empty():
			continue
		cqb._say(String(n.sword_hit(hit, way, STAB_DMG, player, "stab")))
		landed = true
		stab_hits += 1
		if cqb.log_on:
			LogBatch.out("KNIFE HIT dummy %s at %.2f" % [hit.get("part", "?"), cqb._t])
	var props = Game.props
	if props != null and not landed:
		for id in props.hits(tip - Vector3(0, 1.0, 0), STAB_R, 2.0):
			props.damage(id, STAB_PROP, way, tip)
			landed = true
			break
	if landed:
		_landed = true
		cqb._sfx("knife_stab", 0.0)
		player.jolt.emit(0.35)


## The clinger in its reach (Swarm.reachable_k: not round the back on the jump units; -1 none).
func _reach_k() -> int:
	var parts = cqb.main.get("cling_parts")
	return Swarm.reachable_k(parts if parts is PackedByteArray else PackedByteArray(), int(player.latched))


var _rip_k := -1


func _rip_start() -> void:
	_go("rip")
	_scrape_at = cqb._t
	_rip_k = _reach_k()
	_rip_part = _part_at(_rip_k)
	_rip_abs = model.torso.global_position + model.torso.global_basis * Vector3(1.0 if hand == 1 else -1.0, 2.6, -1.2)
	if _rip_k >= 0 and _rip_k < model._clingers.size():
		_rip_abs = model._clingers[_rip_k].global_position
	cqb._sfx("knife_swing", -2.0)
	if cqb.log_on:
		LogBatch.out("KNIFE rip at %.2f (latched %d)" % [cqb._t, int(player.latched)])


## The blade in: it's dead, off the hull, dropped below (the gore where it was).
func _rip_kill() -> void:
	var sw = Game.swarm
	var at := _rip_abs + Game.origin
	var land := Vector3(at.x, Terrain.height(at.x, at.z), at.z)
	if sw == null or not sw.kill_latched(player.slot, _rip_k, land):
		return
	rips += 1
	if cqb.main.has_method("self_cleared"):
		cqb.main.self_cleared()
	if Game.gore != null:
		Game.gore.burst(at, 1.2, Color(0.55, 0.06, 0.05), 14)
		Game.gore.blood(land, 1.4)
	cqb._sfx("knife_stab", 2.0)
	player.jolt.emit(0.5)
	if cqb.log_on:
		LogBatch.out("KNIFE rip kill at %.2f (rips %d, latched now %d)" % [cqb._t, rips, int(player.latched)])
