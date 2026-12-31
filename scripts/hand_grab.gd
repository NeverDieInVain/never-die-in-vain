class_name HandGrab
extends RefCounted
## THE EMPTY HANDS (the Developer 2026-10-15): with a hand empty (unarmed, or its rifle on the hip) and
## no sword out, a TAP of its button throws a straight punch (LMB the left, RMB the right: PUNCH_*), and
## the button HELD (past TAP_T) reaches out with that hand and grabs (LMB the left, RMB the right, mirrored:
## the Developer 2026-10-19, playtest note #3). A BETA latched onto the machine is grabbed first, torn off
## the hull (any the hand can reach: _reach_k; one low on a leg bends the machine down to it: BEND_*);
## otherwise the nearest small one (Tank / Soldier-class) near the cursor within GRAB_REACH. It's held up
## in front of the cockpit for HOLD_T, squirming, then crushed in the fist and dropped dead at the feet.
## Nothing there: the hand closes on air. SwordCqb owns one and runs it each tick; the model's arm
## (MechModel.grab_side / grab_palm / grab_w) and the cockpit's (FpArms.grab_i / grab_hand) follow, each
## with the creature in its hand. The *_AT / FP_* constants are the LEFT hand's (torso / sensor frame):
## the right's are them mirrored (_m).
##
## Phases: "reach" (REACH_T, to it) -> "hold" (HOLD_T, lifted in front of the chest) -> "crush"
## (CRUSH_T, the fist closing on it) -> "drop" (DROP_T, it falls, the arm comes back); a miss: "reach"
## -> "miss" (the hand closing on nothing, back).
##
## On a client the swarm is the host's: the creature is held here only, and the crush is a hit
## (Swarm.hit goes to the host) that kills it where it was.

const GRAB_REACH := 15.0  # m from the hull to what the hand can take
const GRAB_CONE := 28.0  # degrees off the cursor a creature may be and still be the one grabbed
const KINDS := ["tank", "warrior"]  # (small enough for one hand)
const REACH_T := 0.38
const HOLD_T := 1.0
const CRUSH_T := 0.28
const DROP_T := 0.5
const MISS_T := 0.35
## The palm held up in front of the chest (the model's torso frame; the cockpit's: FP_HOLD).
const HOLD_AT := Vector3(-1.3, 2.4, -5.2)
const REST_AT := Vector3(-2.8, -0.6, -2.6)
const FP_HOLD := Vector3(-2.6, -2.2, -7.0)  # (sensor space: low left of the view, clear of the HUD's middle)
const HELD_SCALE := 0.9
const FP_HELD_OFF := Vector3(0.1, -0.9, -0.3)  # (the cockpit's: from the fist's mark to the held one's feet)

var cqb  # SwordCqb
var player: PilotMech
var model: MechModel
var phase := ""
var t := 0.0
var c := {}  # the creature in the hand (empty: none)
var _latch_k := -1  # the clinger it's going for (_reach_k: none on the jump units, round the back, on its own arm)
var latched_one := false
var hand := 0  # the hand grabbing (0 left, 1 right); the right's places mirror the left's
var _bend := 0.0  # the machine bent down to a low clinger (0 .. 1: BEND_*), eased
var _from := Vector3.ZERO  # the palm where the reach began (torso frame)
var _to := Vector3.ZERO  # where it reaches (torso frame)
var _to_abs := Vector3.ZERO  # (absolute world) the reach's target
var _mi: MeshInstance3D  # the creature in the model's hand
var _hold_n: Node3D  # its holder: on the forearm where that hand's rifle node is, but never hidden with it (_held_sync)
var _fp_mi: MeshInstance3D  # and in the cockpit's
var _drop_v := Vector3.ZERO
var _drop_p := Vector3.ZERO  # (absolute) the falling body
var grabs := 0
var grabs_by := [0, 0]  # (tests: each hand's grabs, and those off the hull, and the worst hand-to-target gap of those)
var hull_by := [0, 0]
var max_gap := 0.0
## THE TOSS (the Developer 2026-10-17: with a sword in the other hand, a Tank-class on the hull is ripped off
## by the free hand and thrown, not crushed, not scraped off with the blade): start_toss; held a beat,
## then the arm swings out and lets go; it flies, lands TOSS_STUN s stunned, alive (Swarm.toss_land).
var toss := false
var tosses := 0
const TOSS_HOLD := 0.3
const TOSS_T := 0.35  # s the throw's swing
const TOSS_V := Vector3(-15.0, 7.0, -4.0)  # m/s, the machine's frame: out to the left, up, a little ahead
const TOSS_STUN := 2.5
const THROW_AT := Vector3(-5.5, 3.6, -3.0)  # (torso frame: the left arm flung out)
var crushes := 0
## Low on the legs (the Developer 2026-10-19): a clinger under BEND_FROM m up the machine brings it down to it,
## the full BEND_CROUCH / BEND_LEAN by BEND_FROM - BEND_SPAN (a shin's), eased over BEND_T s. The back plate
## (past BACK_Z m behind the chest, torso frame) is out of a hand's reach.
const BEND_FROM := 12.0
const BEND_SPAN := 6.0
const BEND_CROUCH := 1.0
const BEND_LEAN := 58.0
const BEND_T := 0.3
const BACK_Z := 1.5
var _take_gap := INF
var _took_part := ""


func _init(owner) -> void:
	cqb = owner
	player = owner.player
	model = owner.model


func busy() -> bool:
	return phase != ""


## Rip the last clinger off the hull with the left hand and throw it (SwordCqb, a sword in the right).
func start_toss() -> bool:
	if phase != "" or _reach_k(0) < 0 or not can_grab(0):
		return false
	toss = true
	_start(0)
	if phase != "reach" or not latched_one:
		toss = false
		return false
	return true


## Hand i is empty and free to punch (and the left to grab): no sword out or coming, the hilt not
## presented (a click takes it then), not down.
func hand_free(i: int) -> bool:
	if model == null or not player.alive or player.phase != "mech" or cqb._pending == "draw":
		return false
	if cqb.drawn and not (i != cqb.model.sword_hand and cqb.one_hand() and not cqb.model.sword2_held):  # (one-handed: the other hand's its own; dual: its sword's)
		return false
	if model.shield_fitted and i == model.shield_side:
		return false  # (the Type-92's hand: on its grip, its button the block)
	if i == 0 and model.left_on_gun():
		return false  # (the Type 87 Support's other hand: on the gun, its button the trigger)
	if player.downed or cqb.presented() or (i == hand and phase != "") or cqb.knife.hand == i:
		return false
	return model._bare_hands or (model.holster_arm[i] and model._holster[i] < 0.0)


## Hand i (0 left, 1 right) can grab: empty (bare / its rifle on the hip, not mid-move), no sword in it, in
## the machine. (One-handed the sword's in the right: the left can still grab.)
func can_grab(i := 0) -> bool:
	if model == null or not player.alive or player.phase != "mech" or cqb._pending == "draw":
		return false
	if cqb.drawn and (i == cqb.model.sword_hand or not cqb.one_hand() or cqb.model.sword2_held):
		return false  # (never the hand holding the sword, the Developer 2026-10-19: LMB held reached out with the sword hand and the Tank-class turned up on the blade)
	if player.downed or cqb.presented():
		return false  # (the hilt presented: the click takes the sword instead)
	if cqb.knife.hand == i:
		return false  # (the knife in that hand: its button stabs: CqbKnife)
	if model.shield_fitted and model.shield_side == i:
		return false  # (the Type-92 on that arm: its button is the block, ShieldBlock)
	return model._bare_hands or (model.holster_arm[i] and model._holster[i] < 0.0)


## Each physics tick (SwordCqb.update): the buttons (a tap punches, LMB held grabs), the punches and
## the grab under way.
func update(dt: float) -> void:
	var live: bool = player.input_enabled and not cqb.chord_held()
	var lmb_p := live and Input.is_action_just_pressed("fire_l")
	var lmb_h := live and Input.is_action_pressed("fire_l")
	var rmb_p := live and Input.is_action_just_pressed("fire_r")
	var rmb_h := live and Input.is_action_pressed("fire_r")
	var grab_now := -1  # (the hand to grab with this tick)
	if bool(player.auto.get("grab", false)):
		grab_now = 0
	elif bool(player.auto.get("grab_r", false)):
		grab_now = 1
	for k in ["grab", "grab_r", "punch_l", "punch_r"]:
		if player.auto.has(k) and k.begins_with("punch"):
			_punch(0 if k == "punch_l" else 1)
		player.auto.erase(k)
	# Each button: let go inside TAP_T, a straight from that hand; still held at TAP_T, that hand's grab.
	# (RMB with the right unable to grab, a Type-92 on that arm say: the punch at once, as ever.)
	if lmb_p and phase == "" and hand_free(0):
		_btn_t[0] = 0.0
	if rmb_p and hand_free(1):
		if phase == "" and can_grab(1):
			_btn_t[1] = 0.0
		else:
			_punch(1)
	for i in 2:
		if _btn_t[i] < 0.0:
			continue
		_btn_t[i] += dt
		if not (lmb_h if i == 0 else rmb_h):
			_btn_t[i] = -1.0
			_punch(i)
		elif _btn_t[i] >= TAP_T:
			_btn_t[i] = -1.0
			if grab_now < 0:
				grab_now = i
	model.punch_crouch = 0.0
	model.punch_twist = 0.0
	model.punch_lean = 0.0
	for i in 2:
		_punch_tick(i, dt)
	if phase == "":
		if grab_now >= 0 and can_grab(grab_now):
			_start(grab_now)
		else:
			_bend = 0.0
			_pose(0.0)
			return
	t += dt
	match phase:
		"reach":
			_retarget(dt)
			var k := SwordMoves.soft(t / REACH_T)
			_pose(k, _from.lerp(_to, k))
			if t >= REACH_T:
				_take()
		"miss":
			var k2 := 1.0 - SwordMoves.soft(t / MISS_T)
			_bend = move_toward(_bend, 0.0, dt / BEND_T)
			_pose(k2, _from.lerp(_to, k2))
			if t >= MISS_T:
				_end()
		"hold":
			var k3 := SwordMoves.soft(t / 0.35)
			var sq := sin(t * 23.0) * 0.12 + sin(t * 37.0) * 0.07  # (it fights the grip)
			_bend = move_toward(_bend, 0.0, dt / BEND_T)  # (up again with it from a low one)
			_pose(1.0, _to.lerp(_m(HOLD_AT), k3) + Vector3(sq, sq * 0.6, 0.0) * 0.6)
			_held_look(1.0, sq)
			if toss and t >= TOSS_HOLD:
				_next("throw")
				_drop_p = model.rifles[hand].global_position + Game.origin
				_drop_v = player.basis() * _m(TOSS_V) + player.vel * 0.5
				cqb._sfx("punch_swing", 0.0)
				player.jolt.emit(0.35)
			elif not toss and t >= HOLD_T:
				_next("crush")
				cqb._sfx("grab_crush", 2.0)
				player.jolt.emit(0.45)
		"crush":
			var k4 := clampf(t / CRUSH_T, 0.0, 1.0)
			_pose(1.0, _m(HOLD_AT) + Vector3(0.0, -0.3, 0.25) * k4)  # (the arm pulls in as the fist clenches)
			_held_look(1.0 - 0.7 * k4, 0.0)
			if t >= CRUSH_T:
				_crush()
		"throw":
			# (the arm flung out and back; the one thrown flying on its own arc till it lands)
			var kt := SwordMoves.soft(t / TOSS_T)
			_pose(1.0 - SwordMoves.span(t, TOSS_T, TOSS_T + 0.4), _m(HOLD_AT).lerp(_m(THROW_AT), kt))
			_drop_v.y -= 9.8 * 2.0 * dt
			_drop_p += _drop_v * dt
			if _mi != null:
				_mi.top_level = true
				_mi.global_position = _drop_p - Game.origin
				_mi.rotate_x(dt * 9.0)
			if _fp_mi != null:
				_fp_mi.visible = false
			var gy := Terrain.floor_under(_drop_p)
			if _drop_p.y <= gy + 0.5 or t > 3.0:
				var sw = Game.swarm
				if sw != null and sw.authority:
					sw.toss_land(c, _drop_p, TOSS_STUN)
				elif sw != null:
					sw.cq_send("ts", {"at": _drop_p, "stun": TOSS_STUN})  # (a guest's throw: the host lands it)
				if Game.gore != null:
					Game.gore.dirt(Vector3(_drop_p.x, gy, _drop_p.z), 2.0, 12)
				cqb._sfx("stomp_crush", -8.0)
				tosses += 1
				if cqb.log_on:
					LogBatch.out("GRAB tossed %s, landed %.0f m off, stunned at %.2f (tosses %d)" % [Swarm.bkind_or(c, "?"), Vector2(_drop_p.x - player.pos.x, _drop_p.z - player.pos.z).length(), cqb._t, tosses])
				_end()
		"drop":
			var k5 := 1.0 - SwordMoves.soft(t / DROP_T)
			_pose(k5, _m(HOLD_AT).lerp(_m(REST_AT), 1.0 - k5))
			_drop_v.y -= 9.8 * 2.0 * dt
			_drop_p += _drop_v * dt
			var gy := Terrain.floor_under(_drop_p)
			if _drop_p.y < gy:
				_drop_p.y = gy
			if _mi != null:
				_mi.top_level = true
				_mi.global_position = _drop_p - Game.origin
			if t >= DROP_T:
				_end()


func _start(i := 0) -> void:
	var sw = Game.swarm
	hand = i
	_from = _m(REST_AT)
	t = 0.0
	c = {}
	latched_one = false
	var inv := model.torso.global_transform.affine_inverse()
	# Something on the hull it can reach: that first (the last to latch on that this hand can get at).
	_latch_k = _reach_k(i)
	if sw != null and _latch_k >= 0:
		latched_one = true
		var at := model.torso.global_position + model.torso.global_basis * _m(Vector3(-1.0, 2.6, -1.2))
		if _latch_k < model._clingers.size():
			at = model._clingers[_latch_k].global_position
		_to = inv * at
		_to_abs = at + Game.origin
		phase = "reach"
		if cqb.log_on:
			LogBatch.out("GRAB reach %s hand for clinger #%d (%s) at %.2f" % ["left" if i == 0 else "right", _latch_k, _part_name(_latch_k), cqb._t])
		if main_cockpit() != null:
			main_cockpit().gesture("holster")
		return
	if _pod_reach(i, inv):
		return
	var best := {}
	if sw != null:
		var fwd: Vector3 = Game.weapons.aim_dir() if Game.weapons != null else -player.basis().z
		var eye := player.pos + Vector3(0.0, 14.0, 0.0)
		var bc := cos(deg_to_rad(GRAB_CONE))
		var bd := -1.0
		for o in sw.near(player.pos, GRAB_REACH + 4.0):
			if not (String(Swarm.bkind(o)) in KINDS) or Swarm.blatched(o) or Swarm.binert(o):
				continue
			var flat := Vector2(Swarm.bpos(o).x - player.pos.x, Swarm.bpos(o).z - player.pos.z).length()
			if flat > GRAB_REACH:
				continue
			var dc := fwd.dot((Swarm.bpos(o) - eye).normalized())
			if dc >= bc and dc > bd:
				bd = dc
				best = o
	if not best.is_empty():
		c = best
		var p: Vector3 = Swarm.bpos(best) + Vector3(0.0, 1.2, 0.0)
		_to_abs = p
		_to = inv * (p - Game.origin)
		phase = "reach"
	else:
		# (nothing there: the hand goes out toward the cursor and closes on air)
		var fwd2: Vector3 = Game.weapons.aim_dir() if Game.weapons != null else -player.basis().z
		var p2 := player.pos + Vector3(0.0, 9.0, 0.0) + fwd2 * 9.0
		_to_abs = p2
		_to = inv * (p2 - Game.origin)
		phase = "miss"
		if int(player.latched) > 0:
			cqb._say("OUT OF REACH - USE OTHER HAND")
	_to = _clamp_reach(_to)
	if cqb.log_on:
		LogBatch.out("GRAB %s %s %s hand at %.2f" % [phase, String(Swarm.bkind_or(c, "air")) if not c.is_empty() else "air", "left" if i == 0 else "right", cqb._t])
	if main_cockpit() != null:
		main_cockpit().gesture("holster")


## THE POD CARRY (scripts/pod_carry.gd): a landed pod in this empty hand's reach: the hand closes on the block and
## carries it (set down at home or by a friendly unit). The reach's motion, then the hand stays closed on it. False:
## no pod there (or not grabbable now), nothing started.
func _pod_reach(i: int, inv: Transform3D) -> bool:
	if not PodCarry.player_grab(player, i):
		return false
	_to = inv * (PodCarry.hand_pos(player, i) - Game.origin)
	_to_abs = PodCarry.hand_pos(player, i)
	phase = "miss"
	var ld = PodPickup._load(player)
	var foot: bool = ld != null and String(ld.phase) == "foot"
	cqb._say((("PILOT IN HAND - TAKE THEM HOME" if foot else "POD IN HAND - TAKE IT HOME") if Net.is_host() else "REACHING") + ("   (RIGHT HAND)" if i == 1 else ""))  # (a guest: PodCarry.on_fx says when the host has said yes)
	if main_cockpit() != null:
		main_cockpit().gesture("holster")  # (the hand's switch: the cockpit gesture for every action)
	return true


## THE POD PICKUP (PodPickup: I held by a landed pod): hand i straight for the pod, nothing else first (no clinger).
## True: the hand's on its way to it.
func start_pod(i: int) -> bool:
	if phase != "" or not can_grab(i):
		return false
	hand = i
	_from = _m(REST_AT)
	t = 0.0
	c = {}
	latched_one = false
	_latch_k = -1
	return _pod_reach(i, model.torso.global_transform.affine_inverse())


## Hand i could take a pod once its rifle's on the hip (PodPickup frees it as the AI wing's is): can_grab, the rifle
## in it allowed. Never the sword's hand, the Type-92's, the knife's, the two-handed gun's support hand, mid-rack.
func can_free(i: int) -> bool:
	if model == null or not player.alive or player.phase != "mech" or cqb._pending == "draw" or phase != "":
		return false
	if cqb.drawn and (i == cqb.model.sword_hand or not cqb.one_hand() or cqb.model.sword2_held):
		return false
	if cqb.hand_mask() & (1 << i) or player.downed or cqb.presented() or cqb.knife.hand == i:
		return false
	if model.shield_fitted and model.shield_side == i:
		return false
	if i == 0 and model.left_on_gun():
		return false
	return model.holster_to[i] < 0


## The clinger hand i can get at (-1: none): the last to latch on that's in its reach. Anywhere on the front
## and sides of the machine (the chest, the head, the other arm, either leg down to the shin: a low one bends
## the machine down to it), not round the back (the jump units, the back plate: the sword's scrape and a jump
## for those) and not on its own arm (a hand can't take hold of its own forearm: the other hand's).
func _reach_k(i: int) -> int:
	var parts = cqb.main.get("cling_parts")
	var pa: PackedByteArray = parts if parts is PackedByteArray else PackedByteArray()
	var inv := model.torso.global_transform.affine_inverse() if model != null and model.is_inside_tree() else Transform3D.IDENTITY
	for k in range(int(player.latched) - 1, -1, -1):
		if reachable(pa, k, i, inv):
			return k
	return -1


## Clinger k (parts: Swarm.latched_parts' order) within hand i's reach (inv: the torso's world inverse).
func reachable(pa: PackedByteArray, k: int, i: int, inv: Transform3D) -> bool:
	var part := int(pa[k]) if k < pa.size() else 0
	if part >= 0 and part < Swarm.CLING_PARTS.size():
		var pn := String(Swarm.CLING_PARTS[part])
		if pn.ends_with("_jump") or pn == ("l_arm" if i == 0 else "r_arm"):
			return false
	if model != null and k < model._clingers.size() and model._clingers[k].is_inside_tree():
		if (inv * model._clingers[k].global_position).z > BACK_Z:
			return false  # (on the back plate: behind the shoulders)
	return true


func _part_name(k: int) -> String:
	var parts = cqb.main.get("cling_parts")
	var part := int((parts as PackedByteArray)[k]) if parts is PackedByteArray and k < (parts as PackedByteArray).size() else 0
	return String(Swarm.CLING_PARTS[clampi(part, 0, Swarm.CLING_PARTS.size() - 1)])


## The palm no further than the arm reaches (the shoulder's own reach, a touch short).
func _clamp_reach(p: Vector3) -> Vector3:
	var sh := MechModel._sx(model.rig["arm"], -1.0 if hand == 0 else 1.0)
	var r := (model.rig["elbow"] as Vector3).length() + model._grip.length() - 0.2
	var v := p - sh
	return sh + v.limit_length(r)


## A left-hand place (torso / sensor frame) for the hand grabbing: the right's mirrored.
func _m(v: Vector3) -> Vector3:
	return v if hand == 0 else Vector3(-v.x, v.y, v.z)


## The reach for one on the hull follows it live (the machine bends, it sways), and one low on a leg
## brings the machine down to it: the knees bent and the chest over (BEND_*: the Developer 2026-10-19,
## playtest note #2: "cant get this tank class off with my free hand grab, its on the front leg").
func _retarget(dt: float) -> void:
	var want := 0.0
	if latched_one and _latch_k >= 0 and _latch_k < model._clingers.size():
		var mi := model._clingers[_latch_k]
		if mi.is_inside_tree():
			var at := mi.global_position
			var up := (at - model.global_position).dot(model.global_basis.y.normalized())  # (its height up the machine)
			want = clampf((BEND_FROM - up) / BEND_SPAN, 0.0, 1.0)
			_to = model.torso.global_transform.affine_inverse() * at
			_to_abs = at + Game.origin
	_bend = move_toward(_bend, want, dt / BEND_T)
	_to = _clamp_reach(_to)


## How far the hand is from the one it's going for (m; INF: not going for one on the hull).
func reach_gap() -> float:
	if not latched_one or _latch_k < 0 or _latch_k >= model._clingers.size():
		return INF
	return model.rifles[hand].global_position.distance_to(model._clingers[_latch_k].global_position)


func _next(ph: String) -> void:
	phase = ph
	t = 0.0


## Reached it: it's in the hand (off the hull / out of the herd).
func _take() -> void:
	var sw = Game.swarm
	_take_gap = reach_gap()
	_took_part = _part_name(_latch_k) if latched_one else ""
	if latched_one:
		if cqb.main.has_method("self_cleared"):
			cqb.main.self_cleared()
		c = sw.take_latched_at(player.slot, _latch_k) if sw != null and sw.authority else {}
		if c.is_empty() and sw != null and not sw.authority:
			c = {"kind": "tank", "remote": true}
			sw.cq_send("tk", {"k": _latch_k})  # (a guest's: the host takes it off the hull into this hand)
	elif not c.is_empty():
		if not bool(Swarm.balive_or(c, false)):
			c = {}
		elif sw != null and sw.authority:
			sw.take(c)
		elif sw != null:
			sw.cq_send("tg", {"id": int(c["id"])})  # (a guest's: the host takes it off the ground)
	if c.is_empty():
		_next("miss")
		_from = REST_AT
		return
	grabs += 1
	grabs_by[hand] += 1
	if latched_one:
		hull_by[hand] += 1
		if is_finite(_take_gap):
			max_gap = maxf(max_gap, _take_gap)
	_to = _clamp_reach(_to)
	_next("hold")
	_held_make()
	cqb._sfx("grab_clamp", -2.0)
	cqb._sfx("grab_squirm", -4.0)
	player.jolt.emit(0.3)
	if cqb.log_on:
		LogBatch.out("GRAB took %s %s hand at %.2f%s" % [Swarm.bkind_or(c, "?"), "left" if hand == 0 else "right", cqb._t,
				(" from the hull (%s), the hand %.1f m off it, bent %.2f" % [_took_part, _take_gap, _bend]) if latched_one else ""])


## Crushed: the body dropped from the fist, dead (the corpse where it lands); the gore.
func _crush() -> void:
	var sw = Game.swarm
	crushes += 1
	var at := model.rifles[hand].global_position + Game.origin
	if Game.gore != null:
		Game.gore.burst(at + Vector3(0, 0.4, 0), 1.2, Color(0.55, 0.06, 0.05), 14)  # (absolute, as Gore takes them)
		Game.gore.blood(Vector3(at.x, Terrain.height(at.x, at.z), at.z), 1.6)
	_drop_p = at
	_drop_v = player.vel * 0.5 + Vector3(0, -2.0, 0)
	var land := Vector3(at.x, Terrain.height(at.x, at.z), at.z)
	if sw != null:
		if sw.authority:
			sw.crush_taken(c, land)
		else:
			sw.cq_send("cr", {"at": land})  # (a guest's: the host crushes the one it holds for this slot)
	if cqb.log_on:
		LogBatch.out("GRAB crushed %s at %.2f (grabs %d crushes %d)" % [Swarm.bkind_or(c, "?"), cqb._t, grabs, crushes])
	_next("drop")


func _end() -> void:
	phase = ""
	toss = false
	c = {}
	_pose(0.0)
	if _mi != null:
		_mi.queue_free()
		_mi = null
	if _hold_n != null and is_instance_valid(_hold_n):
		_hold_n.queue_free()
	_hold_n = null
	if model != null and model.has_meta("held_kind"):
		model.remove_meta("held_kind")
	if _fp_mi != null:
		_fp_mi.visible = false


## The arms: the model's (MechModel.grab_side / grab_w / grab_palm, torso frame) and the cockpit's; the
## machine bent down to a low one (_bend).
func _pose(w: float, palm := Vector3.ZERO) -> void:
	model.grab_w = w
	model.grab_side = hand
	if w > 0.0:
		model.grab_palm = palm
	if _bend > 0.0:
		var kb := SwordMoves.soft(_bend)
		model.punch_crouch = maxf(model.punch_crouch, BEND_CROUCH * kb)
		model.punch_lean = maxf(model.punch_lean, deg_to_rad(BEND_LEAN) * kb)
	var fp = cqb.main.get("fp_arms")
	if fp == null:
		return
	if w <= 0.0:
		fp.grab_hand = Vector3.INF
		return
	fp.grab_i = hand
	# (the cockpit's arm: from its own rest out to the target as seen from the seat, then the hold)
	var inv: Transform3D = fp.global_transform.affine_inverse()
	var tgt: Vector3 = inv * (_to_abs - Game.origin)
	var rest := FpArms.HAND * (Vector3(-1, 1, 1) if hand == 0 else Vector3.ONE)
	var h: Vector3
	match phase:
		"reach", "miss":
			h = rest.lerp(tgt.limit_length(16.0), w)
		"hold", "crush":
			h = _m(FP_HOLD) + (palm - _m(HOLD_AT)) * 0.6
		_:
			h = _m(FP_HOLD).lerp(rest, 1.0 - w)
	fp.grab_hand = h
	if _fp_mi != null:
		_fp_mi.visible = phase == "hold" or phase == "crush"
		_fp_mi.position = h + _m(FP_HELD_OFF)  # (its middle in the fist: the mesh's origin is its feet; the Developer 2026-10-18: it sat off the hand)


## The creature in each hand: the Tank-class mesh (the clingers', MechModel) at the palm.
func _held_make() -> void:
	var mesh := BetaMeshes.tank()
	_mi = MeshInstance3D.new()
	_mi.mesh = mesh
	_mi.material_override = BetaMeshes.chew_mat(77)
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (not on the rifle node itself: that's hidden whenever the rifle's away or the hands are bare - just when a
	# hand grabs - and took the creature with it in the third-person view: the Developer 2026-10-18)
	_hold_n = Node3D.new()
	model.rifles[hand].get_parent().add_child(_hold_n)
	model.set_meta("held_kind", 2 if String(Swarm.bkind_or(c, "")) == "warrior" else 1)  # (the others see it in the hand: MechModel.cqb_net)
	_held_sync()
	_hold_n.add_child(_mi)
	_mi.set_instance_shader_parameter("solo_w", float(Swarm.bph_or(c, 0.0)))  # (its own looks: swarm.gdshader solo_w)
	_mi.position = Vector3(0.0, 0.2, -1.0)
	_mi.scale = Vector3.ONE * HELD_SCALE * (0.8 if String(Swarm.bkind_or(c, "")) == "warrior" else 1.0)
	var fp = cqb.main.get("fp_arms")
	if fp != null:
		if _fp_mi == null:
			_fp_mi = MeshInstance3D.new()
			_fp_mi.mesh = mesh
			_fp_mi.material_override = BetaMeshes.chew_mat(78)
			_fp_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_fp_mi.layers = 2
			fp.add_child(_fp_mi)
		_fp_mi.visible = true
		_fp_mi.set_instance_shader_parameter("solo_w", float(Swarm.bph_or(c, 0.0)))


## The holder onto that hand's rifle node's place in the hand (it moves with the aim).
func _held_sync() -> void:
	if _hold_n != null and is_instance_valid(_hold_n) and hand < model.rifles.size():
		_hold_n.transform = model.rifles[hand].transform


## The held one squirming (sq) and squashed (k 1 whole .. 0.3 crushed flat).
func _held_look(k: float, sq: float) -> void:
	_held_sync()
	var s := HELD_SCALE * (0.8 if String(Swarm.bkind_or(c, "")) == "warrior" else 1.0)
	var sc := Vector3(s * (1.0 + (1.0 - k) * 0.5), s * k, s * (1.0 + (1.0 - k) * 0.4))
	var rot := Basis(Vector3.FORWARD, sq * 2.0) * Basis(Vector3.UP, sq * 1.5)
	if _mi != null:
		_mi.basis = rot.scaled(sc)
	if _fp_mi != null:
		_fp_mi.basis = (Basis(Vector3.UP, PI * 0.8) * rot).scaled(sc * 0.7)


func main_cockpit():
	return cqb.main.get("cockpit")


# --- Straight punches (the Developer 2026-10-15: fists with empty hands, a tap a punch) ---

const TAP_T := 0.22  # s: a hand's button let go before this, a punch; held this long, that hand's grab
const PUNCH_LEN := 0.5
const PUNCH_HIT := Vector2(0.27, 0.56)  # (of PUNCH_LEN) the fist out and landing
const PUNCH_DMG := 1.2  # a Soldier-class in one, a Tank-class in two
const PUNCH_PROP := 6.0  # a shed or a fence in one; a house in four or five
const PUNCH_PUSH := 6.0  # m/s: what's hit and still standing is knocked back
const PUNCH_R := 1.4  # m round the fist's path
const LOW_CROUCH := 1.0  # aimed 55 deg down: the full jump crouch ...
const LOW_LEAN := 40.0  # ... and the chest this far over
## The right fist (torso frame; x mirrored for the left): up in front of the chest, drawn back, thrown out
## along the aim.
const GUARD_M := Vector3(1.7, 1.3, -3.0)
const WIND_M := Vector3(2.0, 1.0, -1.4)
const STRIKE_M := Vector3(0.6, 2.4, -7.5)
## The same from the seat (sensor space, the right; FpArms.fist_hand): the guard low in the corners, the
## punch out to the middle of the view.
const FP_GUARD := Vector3(3.3, -2.5, -7.0)
const FP_WIND := Vector3(3.7, -3.0, -5.4)
const FP_STRIKE := Vector3(0.9, -0.8, -12.5)
var punch_t := [-1.0, -1.0]
var _btn_t := [-1.0, -1.0]  # each hand's button held this long (-1: not), till TAP_T tells a punch from a grab
var _punch_prev: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _punch_hits := [{}, {}]
var punches := 0
var punch_hits := 0


## (the Developer 2026-12-11: "remove the empty hand punch functinality": a tap does nothing now, a hold still grabs)
const PUNCH_ON := false


func _punch(i: int) -> void:
	if not PUNCH_ON or not hand_free(i) or (punch_t[i] >= 0.0 and punch_t[i] < PUNCH_LEN * 0.6):
		return
	punch_t[i] = 0.0
	_punch_prev[i] = Vector3.INF
	(_punch_hits[i] as Dictionary).clear()
	punches += 1
	cqb._sfx("punch_swing", -3.0)
	if cqb.log_on:
		LogBatch.out("PUNCH %s at %.2f" % ["left" if i == 0 else "right", cqb._t])


## Punch i's place this tick (k 0..1 along it) for the model and the seat, and its hits.
func _punch_tick(i: int, dt: float) -> void:
	var fp = cqb.main.get("fp_arms")
	if punch_t[i] < 0.0:
		model.punch_w[i] = 0.0
		if fp != null:
			fp.fist_hand[i] = Vector3.INF
		return
	punch_t[i] += dt
	var u: float = punch_t[i] / PUNCH_LEN
	if u >= 1.0 or not hand_free(i):
		punch_t[i] = -1.0
		model.punch_w[i] = 0.0
		if fp != null:
			fp.fist_hand[i] = Vector3.INF
		return
	var flip := Vector3(-1, 1, 1) if i == 0 else Vector3.ONE
	var tb := model.hips.basis * model.torso.basis
	var off := SwordMoves.aim_offset(model, tb)
	var sh := MechModel._sx(model.rig["arm"], -1.0 if i == 0 else 1.0)
	var r := (model.rig["elbow"] as Vector3).length() + model._grip.length() - 0.05
	# The strike: along the aim (turned about the chest by its yaw / pitch), the arm's reach the limit. (An
	# 18 m machine's fist bottoms out ~6 m up even bowed right over: Tank / Soldier-class on the ground are
	# under it. Grappler / Destroyer-class, the dummy, buildings and trees are what it lands on.)
	var rot := Basis(Vector3.UP, deg_to_rad(off.y)) * Basis(Vector3.RIGHT, deg_to_rad(off.x))
	var strike := SwordMoves.AIM_PIVOT + rot * (STRIKE_M * flip - SwordMoves.AIM_PIVOT)
	var m := _punch_path(u, GUARD_M * flip, WIND_M * flip, strike)
	m = sh + (m - sh).limit_length(r)
	model.punch_w[i] = SwordMoves.soft(u / 0.12) * (1.0 - SwordMoves.span(u, 0.82, 1.0))
	# (aimed low the whole machine goes down into it: the knees, and the chest over: LOW_*)
	var lowk := clampf(-off.x / 55.0, 0.0, 1.0) * float(model.punch_w[i])
	model.punch_crouch = maxf(model.punch_crouch, LOW_CROUCH * lowk)
	model.punch_lean = maxf(model.punch_lean, deg_to_rad(LOW_LEAN) * lowk)
	model.punch_palm[i] = m
	if fp != null:
		fp.fist_hand[i] = _punch_path(u, FP_GUARD, FP_WIND, FP_STRIKE) * flip
	if u >= PUNCH_HIT.x and u <= PUNCH_HIT.y:
		_punch_hit(i)


## guard -> drawn back (a quarter) -> thrown out fast (to 0.42) -> held a beat -> back to the guard.
static func _punch_path(u: float, g: Vector3, w: Vector3, s: Vector3) -> Vector3:
	if u < 0.25:
		return g.lerp(w, SwordMoves.soft(u / 0.25))
	if u < 0.42:
		var k := (u - 0.25) / 0.17
		return w.lerp(s, 1.0 - (1.0 - k) * (1.0 - k))  # (ease out: fastest off the shoulder)
	if u < 0.55:
		return s
	return s.lerp(g, SwordMoves.soft((u - 0.55) / 0.45))


## The fist's path since last tick against the BETA, the dummy, the props and the ground detail.
func _punch_hit(i: int) -> void:
	var pos: Vector3 = model.rifles[i].global_position + Game.origin
	var prev: Vector3 = _punch_prev[i] if _punch_prev[i].is_finite() else pos
	_punch_prev[i] = pos
	var way := pos - prev
	way = way.normalized() if way.length_squared() > 0.0001 else -player.basis().z
	var hit_ids: Dictionary = _punch_hits[i]
	var landed := false
	var sw = Game.swarm
	if sw != null:
		for o in sw.near(pos, 14.0):
			var id := int(o["id"])
			if hit_ids.has(id) or Swarm.blatched(o):
				continue
			var kd: Dictionary = Swarm.KINDS.get(String(Swarm.bkind(o)), {})
			var h := float(kd.get("h", 3.0))
			var ctr: Vector3 = Swarm.bpos(o) + Vector3(0, h * 0.5, 0)
			var near := Geometry3D.get_closest_point_to_segment(ctr, prev, pos)
			if ctr.distance_to(near) > float(kd.get("r", 3.0)) * 0.8 + PUNCH_R:
				continue
			hit_ids[id] = true
			sw.hit_cause = Swarm.CAUSE_BLAST  # (pulped)
			sw.hit(o, PUNCH_DMG, way, player.slot, near)
			if bool(Swarm.balive(o)):  # (a guest's too: Swarm.knock_code asks the host, docs/MP_AUDIT.md 8)
				sw.knock_g(o, Vector3(way.x, 0.0, way.z).normalized() * PUNCH_PUSH, 0.8)
			landed = true
			punch_hits += 1
			if cqb.log_on:
				LogBatch.out("PUNCH HIT %s #%d %s at %.2f" % [Swarm.bkind(o), id, "KILL" if not bool(Swarm.balive(o)) else "", cqb._t])
	for n in cqb.main.get_tree().get_nodes_in_group("sword_target"):
		var key := "t%d" % n.get_instance_id()
		if hit_ids.has(key):
			continue
		var hit: Dictionary = n.sword_test(PackedVector3Array([pos, pos, pos]), PackedVector3Array([prev, prev, prev]))
		if hit.is_empty():
			continue
		hit_ids[key] = true
		cqb._say(String(n.sword_hit(hit, way, PUNCH_DMG, player, "punch")))
		landed = true
		punch_hits += 1
		if cqb.log_on:
			LogBatch.out("PUNCH HIT dummy %s at %.2f" % [hit.get("part", "?"), cqb._t])
	var props = Game.props
	if props != null:
		for id in props.hits(pos - Vector3(0, 1.5, 0), PUNCH_R, 3.0):
			if hit_ids.has("p%d" % id):
				continue
			hit_ids["p%d" % id] = true
			props.damage(id, PUNCH_PROP, way, pos)
			landed = true
	for layer in [GroundDetail.current, FarmItems.current]:
		if layer != null and layer.is_visible_in_tree():
			layer.smash_at(pos - Vector3(0, 2.0, 0), PUNCH_R, 4.0, way * 20.0, true)
	if landed and not hit_ids.has("felt"):
		hit_ids["felt"] = true
		cqb._sfx("punch_hit", 0.0)
		player.jolt.emit(0.4)

