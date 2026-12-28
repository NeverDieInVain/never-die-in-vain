class_name VrSwords
extends RefCounted
## VR: THE TYPE-79s IN THE HANDS (the Developer 2026-12-23: "make swords swingable per controller, unholstered by grabbing above you").
##
##   DRAW     a hand up over its own shoulder (in_zone; a tick in the controller says it's there) and its grip squeezed: that side's
##            pylon gives its sword to that hand. A gun in the hand goes to the hip first and comes back once the sword's away.
##   HOLD     while the grip's held the blade goes where the hand goes. Let go and it stays where it was left, cutting nothing, and
##            the hand is free for the switches; squeezed again it's back on the hand.
##   PUT BACK over the same shoulder and let go (or squeeze there with the sword already in that hand).
##   CUT      a real swing: the blade's tip past CUT_V with CUT_TRAVEL behind it, going one way. HEAVY_V and up is the heavy cut.
##            A shake never gets there: turning back starts the stroke again. One cut of each BETA a stroke.
##
## Whose sword, whose rules: all SwordCqb's. It draws, stows, damages, sounds, tells the other players and loses arms as ever, this
## only stands in for the buttons and says where the blade is (SwordCqb.vr: tick, tick2, blade, dmg). The blade is placed from the
## controller alone, the seat's own way round, never from the machine's pose outside.

const K := 10.3  # the machine's arms to the pilot's: a hand 60 cm out is the grip 6 m out
const TIP_AT := 0.9  # real m: the blade's tip past the hand, at that scale (what the swing's speed is taken at)
const UP := deg_to_rad(15.0)  # the grip's tilt back from where the controller points (the blade's own curve adds some 20 more)
const CUT_V := 3.5  # real m/s at the tip (13 km/h; a brisk turn of the wrist is about 10)
const KEEP_V := 2.5  # .. a stroke that's cutting goes on down to this
const HEAVY_V := 6.5  # real m/s (23 km/h): an arm's full swing
const CUT_TRAVEL := 0.7  # real m of the tip's path one way first
const LONG := 4.0  # real m: a stroke this long (round and round) begins again
const QUICK := 2.5  # the draw and the stow, times as fast as the buttons' (the hand's waiting for it)
const WAIT_S := 3.0  # s: a draw asked for that can't be had (a gun stuck on its way, the other sword moving) is given up after

var rig: VrRig
var s: SwordCqb
var live: Array[bool] = [false, false]  # each hand's stroke is cutting
var speed: Array[float] = [0.0, 0.0]  # real m/s, the tip
var _fresh: Array[bool] = [false, false]  # a stroke began to cut: SwordCqb's next tick starts its move
var _loc: Array[Transform3D] = [Transform3D(), Transform3D()]  # the sword in each hand: the hull's axes, metres from its eye
var _eye := Vector3.ZERO  # the machine's eye, from its place, the hull's axes
var _tip: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _v: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _way: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _travel: Array[float] = [0.0, 0.0]
var _zone: Array[bool] = [false, false]
var _left: Array[bool] = [true, true]  # the hand has been out of the zone since it took its sword
var _want: Array[float] = [0.0, 0.0]  # s left to draw into that hand
var _gun: Array[bool] = [false, false]  # that hand's gun was put on the hip for the sword
var _hold: Array[float] = [0.0, 0.0]  # 0 the blade where it was left .. 1 on the hand
var _was_in: Array[bool] = [false, false]
var _quiet := 0.0


func setup(r: VrRig) -> void:
	rig = r


func off() -> void:
	if s != null:
		s.vr = null


func _attach(m: Node) -> bool:
	if s == null and m.sword != null:
		s = m.sword
		s.vr = self
	return s != null


# --- what's where ---

## The hand THE sword (SwordCqb's first) is in; the second one's always in the left.
func hand1() -> int:
	return 1 if s.model.sword2_held else s.model.sword_hand


## A sword in that hand, or on its way in or out of it.
func has(i: int) -> bool:
	return s != null and (s.model.sword2_held and i == 0 or s.drawn and i == hand1())


## .. and following it.
func driven(i: int) -> bool:
	return has(i) and rig._gripped[i]


func _act(i: int) -> String:
	return s.act2 if s.model.sword2_held and i == 0 else s.act


func _u(i: int) -> float:
	return s.u2 if s.model.sword2_held and i == 0 else s.u


## In the hand to be seen: off the pylon, and not back on it.
func _seen(i: int) -> bool:
	var a := _act(i)
	return has(i) and not (a == "draw" and _u(i) < SwordMoves.DRAW_TAKE) and not (a == "sheathe" and _u(i) > 0.45)


## Has that side a sword (or, with no sword fitted, the knife) for its hand to reach for?
func _mount(i: int) -> bool:
	if s.sword_lost or s.hand_mask() != 0:
		return false
	if s.knife.fitted():
		return true
	if s.model.shield_fitted:  # (the Type-92's hand is taken: the other draws, whichever pylon it's on)
		return i == 1 - s.model.shield_side
	return MechV3.pylon_sword_key(s.model, i) != ""


## Up over its own shoulder, or above the head. From the eyes, the seat's way round, real metres.
func in_zone(i: int) -> bool:
	var p := _from_head(i)
	return p.x * (2.0 * i - 1.0) > -0.05 and (p.y > -0.05 and p.z > -0.08 or p.y > 0.15 and p.z > -0.30)


func _from_head(i: int) -> Vector3:
	return (rig.hand_xf(i).origin - rig.origin.transform * rig.cam.position) / rig.origin.world_scale


# --- the hand's side ---

func process(dt: float, m: Node) -> void:
	if not _attach(m):
		return
	var p: PilotMech = m.player
	var ck := rig.cockpit
	_eye = ck._vr_world.inverse() * (ck.eye_mount - Game.to_render(p.render_origin()))
	for i in 2:
		var z := rig.seated() and in_zone(i)
		if z and not _zone[i] and (has(i) or _mount(i)):
			rig.buzz(i, 0.25, 0.03)
		_zone[i] = z
		if not z:
			_left[i] = true
		_drawing(dt, i)
		_swing(dt, i)
		var seen := _seen(i)
		if seen and not _was_in[i]:
			rig.buzz(i, 0.9, 0.12)  # (it's in the hand)
			_hold[i] = 1.0
			_place(i)  # (at the hand from the start, holding it or not: one drawn by its console key, or carried from the launch, stood up through the eyes till its grip was squeezed)
			if not rig._gripped[i]:
				_hold[i] = 0.0
		_was_in[i] = seen


## A grip squeezed: true, it was for a sword.
func grip(i: int, m: Node) -> bool:
	if not _attach(m):
		return false
	if not in_zone(i):
		_tip[i] = Vector3.INF
		return has(i)
	if not has(i) and not _mount(i):
		return false
	key(i, m)
	return true


## .. let go: over the shoulder, the sword's put back.
func let_go(i: int, _m: Node) -> void:
	_want[i] = 0.0 if not has(i) and _want[i] < WAIT_S - 0.5 else _want[i]
	if has(i) and _left[i] and in_zone(i) and _act(i) != "draw":
		_stow(i)


## Out if it's in, in if it's out (the reach, and the consoles' SWORD keys).
func key(i: int, m: Node) -> void:
	if not _attach(m):
		return
	if s.knife.fitted():
		s.knife.toggle()
		rig.buzz(i, 0.6, 0.08)
	elif has(i):
		_stow(i)
	elif _mount(i) and s.can_draw():
		_left[i] = false
		_want[i] = WAIT_S
	else:
		rig.buzz(i, 0.2, 0.2)  # (nothing there for it)


func _stow(i: int) -> void:
	var a := _act(i)
	if a == "draw" or a == "sheathe":
		return
	if s.hand_mask() != 0:
		s._say(SwordCqb.HAND_NOTE)
		return
	rig.buzz(i, 0.6, 0.08)
	if s.model.sword2_held:
		s._stow_one(i)
	else:
		s._gesture(1 << i)
		s.stow()


## A draw that's been asked for: the gun to the hip, then the sword as soon as the hand and the rules allow. And the gun back after.
func _drawing(dt: float, i: int) -> void:
	var md := s.model
	if _want[i] > 0.0:
		_want[i] -= dt
		if has(i) or not s.can_draw():
			_want[i] = 0.0
		elif not s.hand_empty(i):
			if not s.unarmed and not md._carry[i] and md._holster[i] < 0.0 and md.holster_to[i] < 0 and not md.holster_arm[i]:
				md.holster_hand(i, true)
				_gun[i] = true
		elif s.dual_fitted() and not md.shield_fitted:
			s._dual_toggle(1 << i)
		elif not s.drawn:
			s.toggle()
		if has(i):
			_want[i] = 0.0
	elif _gun[i] and not has(i) and not md.holstering():
		_gun[i] = false
		if md.holster_arm[i] and s.can_draw():
			md.holster_hand(i, false)


## The swing, from the controller in the seat (not from the head, so a turn of the head is no cut).
func _swing(dt: float, i: int) -> void:
	var on := _seen(i) and rig._gripped[i] and _act(i) != "draw" and _act(i) != "sheathe"
	if not on or not rig.tracked(i):
		_tip[i] = Vector3.INF
		_v[i] = Vector3.ZERO
		speed[i] = 0.0
		live[i] = false
		_travel[i] = 0.0
		if has(i) and rig._gripped[i]:
			_place(i)
		return
	_hold[i] = minf(_hold[i] + dt / 0.12, 1.0)
	_place(i)
	var hx := rig.hand_xf(i)
	var tip := hx.origin / rig.origin.world_scale + (hx.basis.orthonormalized() * Vector3.FORWARD) * TIP_AT
	if not _tip[i].is_finite():
		_tip[i] = tip
		return
	_v[i] = _v[i].lerp((tip - _tip[i]) / dt, 1.0 - exp(-40.0 * dt))
	_tip[i] = tip
	var sp := _v[i].length()
	speed[i] = sp
	var d := _v[i] / maxf(sp, 0.001)
	if sp < 1.0 or d.dot(_way[i]) < 0.2 or _travel[i] > LONG:
		_travel[i] = 0.0
		live[i] = false
		_way[i] = d
	_way[i] = _way[i].lerp(d, 1.0 - exp(-12.0 * dt)).normalized() if _way[i] != Vector3.ZERO else d
	_travel[i] += sp * dt
	if live[i]:
		live[i] = sp >= KEEP_V
	elif sp >= CUT_V and _travel[i] >= CUT_TRAVEL:
		live[i] = true
		_fresh[i] = true


## Where the sword in hand i is: the grip out along the hand's line from the eyes, the blade the controller's way.
func _place(i: int) -> void:
	var b := rig.hand_xf(i).basis.orthonormalized() * Basis(Vector3.RIGHT, UP - PI * 0.5)  # (the sword's y up the blade, its back z)
	var to := Transform3D(b, _from_head(i) * K)
	if not rig.tracked(i):  # (no controller there yet: where a hand rests)
		to = Transform3D(Basis(Vector3.RIGHT, UP - PI * 0.5), VrFake.REST * Vector3(2.0 * i - 1.0, 1, 1) * K)
	_loc[i] = to if _hold[i] >= 1.0 else _loc[i].interpolate_with(to, _hold[i])


# --- SwordCqb's side (its physics tick) ---

## The blade as it's drawn (render space): by the guard, the middle, the tip.
func blade(i: int) -> PackedVector3Array:
	if not _seen(i):
		return PackedVector3Array()
	var g := Transform3D(s.player.basis(), s.player.pos - Game.origin) * Transform3D(Basis(), _eye) * _sword_xf(i)
	return PackedVector3Array([g * MechV3.SWORD_FORTE, g * MechV3.blade_pt(MechV3.SWORD_MID), g * MechV3.blade_pt(MechV3.SWORD_TIP)])


func _sword_xf(i: int) -> Transform3D:
	var b := _loc[i].basis.scaled(Vector3.ONE * MechV3.sword_scale)
	return Transform3D(b, _loc[i].origin - b * Vector3(0, MechV3.SWORD_UP, 0))


## What a cut does now: nothing unless the hand's swinging.
func dmg(i: int) -> float:
	if not live[i]:
		return 0.0
	return SwordCqb.SLASH_DMG if speed[i] >= HEAVY_V else SwordCqb.QUICK_DMG


## THE sword, in place of the buttons (SwordCqb.update).
func tick(dt: float) -> void:
	var i := hand1()
	if not s.model.sword_one_hand and s.act != "draw":
		s._set_grip(true)  # (each hand its own: never both on one grip)
	var noe: bool = s.model.stance > 0.7
	if noe != s._noe_was:
		s._noe_was = noe
		s.brace = SwordCqb.BRACE_HOME
	var fresh := _fresh[i]
	_fresh[i] = false
	if s.act == "scrape":
		s.u += dt / s._len
		if s.u >= SwordCqb.SCRAPE_KILL and s._scrape_k >= 0:
			s._scrape_kill()
	else:
		s.u = minf(s.u + dt / s._len * (QUICK if s.act == "draw" else 1.0), 1.0)
	if fresh and s.act != "draw":
		s._start("slash", 0 if speed[i] >= HEAVY_V else 1, SwordMoves.SLASH_LEN)
		s.u = SwordMoves.SLASH_CUT.x  # (the others see the cut itself, not a wind-up behind the hand)
		_cry(i)
	elif s.u >= 1.0 and s.act != "" and not (s.act == "slash" and live[i]):
		s._start("", s.brace, SwordMoves.RETURN_LEN)
	# A Tank-class on the hull and the blade idle: scraped off, as with the buttons.
	_quiet = 0.0 if live[0] or live[1] else _quiet + dt
	if s.act == "" and _quiet >= SwordCqb.SCRAPE_IDLE and int(s.player.latched) > 0 and s.grab.phase == "":
		_quiet = 0.0
		s._scrape_start()
	s._push()
	_felt(i, s._cut.bind(dt))
	s.player.sword_code = s.code()
	s.player.sword_u = s.u


## The second one, in the left hand (SwordCqb._update2).
func tick2(dt: float) -> void:
	var fresh := _fresh[0]
	_fresh[0] = false
	s.u2 = minf(s.u2 + dt / s._len2 * (QUICK if s.act2 == "draw" or s.act2 == "sheathe" else 1.0), 1.0)
	if fresh and s.act2 != "draw" and s.act2 != "sheathe":
		s._start2("slash", 0 if speed[0] >= HEAVY_V else 1, SwordMoves.SLASH_LEN)
		s.u2 = SwordMoves.SLASH_CUT.x
		_cry(0)
	elif s.u2 >= 1.0 and s.act2 == "sheathe":
		MechV3.hold_sword2(s.model, false)
		s.act2 = ""
	elif s.u2 >= 1.0 and s.act2 != "" and not (s.act2 == "slash" and live[0]):
		s._start2("", 0, SwordMoves.RETURN_LEN)
	s._push2()
	_felt(0, s._cut2)


func _cry(i: int) -> void:
	s._sfx("sword_swing", 1.0)
	s._servo(-3.0)
	if s.log_on:
		LogBatch.out("VR SWING %s at %.2f: %.1f m/s at the tip, %s" % [["left", "right"][i], s._t, speed[i], "heavy" if speed[i] >= HEAVY_V else "quick"])


func _felt(i: int, cut: Callable) -> void:
	var was := s.hits
	cut.call()
	if s.hits > was:
		rig.buzz(i, 1.0, 0.09)


# --- the cockpit's own arms (main, right after _sword_fp) ---

## FpArms' swords and the fists on them put where the hands are.
func fp(f: FpArms) -> void:
	if s == null:
		return
	f.vr_held[0] = false
	f.vr_held[1] = false
	if not f.visible:
		return
	f.pylon_view(false, Transform3D.IDENTITY, Vector3.ZERO)  # (the sword coming over the shoulder is the machine's own move: the hand has gone for it itself)
	f.sword_view(false, Transform3D.IDENTITY, [])
	f.sword2_view(false, Transform3D.IDENTITY, Vector3.ZERO)
	var inv := Transform3D(f.global_basis.orthonormalized().inverse() * rig.cockpit._vr_world, Vector3.ZERO)
	for i in 2:
		if not _seen(i):
			continue
		if driven(i):
			_place(i)  # (this frame's hand)
		f.vr_held[i] = true
		f.vr_sword(i, s.model.sword2_held and i == 0, inv * _sword_xf(i), inv * _loc[i].origin)
