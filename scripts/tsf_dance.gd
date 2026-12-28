class_name TsfDance
extends Node
## DANCE, off the RADIO WHEEL (the Developer 2026-12-23: "add option to dance in game, we are tight on keys so maybe do it from the
## radio wheel"): 6, then - (DANCE), then 1-4 a dance, 0 stop. The base's four Mixamo dances (LobbyDance.CLIPS) on the whole
## machine (DanceClip.apply), looped, whatever it holds still in its hands. Standing on both legs only; moving off, leaving the
## ground, firing, the sword, the shield up, a knock-down: any of them ends it. Nothing else changes: BETA still come for you.
##
## The pose is the model's own last step (MechModel._pose_tail -> Moves.after), undone before the next pose (Moves.before), so
## nothing of it is left in the gait. From the cockpit you see nothing of it: the toast names the chase camera's key.
##
## Multiplayer: Net fx "dance", a = (slot, LobbyDance.code, 0; code 0: over). An older game ignores a kind it doesn't know.
## The others' screens also end it themselves once that machine moves, flies or falls (a lost pilot never dances on).
##
## Test: --tsf-dance-test[=<shots dir>] (solo, by the wheel's keys), --tsf-dance-mp=send|hear (tools/mp_test.sh).

const FX := "dance"
const MOVE := 1.5  # m/s along the ground: walking off
const TRAVEL := 0.35  # of the dancer's wander (LobbyDance.TRAVEL): the machine stays about where it stands
const BLEND := 0.5  # s in, out, from one dance to the next, and from a clip's end round to its start


## One machine's dance (MechModel.dance; null when it has none).
class Moves:
	var clip := ""  # "" on its way out
	var t := 0.0
	var w := 0.0
	var _old := ""  # the dance before, blended from
	var _old_t := 0.0
	var _k := 1.0
	var _undo: Array = []  # [node, its transform in the model's own pose]

	func start(c: String) -> void:
		if clip != "" and w > 0.0:
			_old = clip
			_old_t = t
			_k = 0.0
		clip = c
		t = 0.0

	func stop() -> void:
		_old = clip if clip != "" else _old
		_old_t = t
		clip = ""

	func before() -> void:
		for u: Array in _undo:
			if is_instance_valid(u[0]):
				(u[0] as Node3D).transform = u[1]
		_undo.clear()

	func after(m: MechModel, dt: float) -> void:
		t += dt
		_old_t += dt
		_k = minf(_k + dt / BLEND, 1.0)
		w = move_toward(w, 1.0 if clip != "" else 0.0, dt / BLEND)
		if w <= 0.0:
			if clip == "":
				m.dance = null
			return
		var s := TsfDance.at(clip if clip != "" else _old, t if clip != "" else _old_t)
		if clip != "" and _k < 1.0 and _old != "":
			s = DanceClip.mix(TsfDance.at(_old, _old_t), s, smoothstep(0.0, 1.0, _k))
		if s.is_empty():
			return
		for n: Node3D in [m.hips, m.torso, m.head] + m.arms + m.forearms + m.hands + m.legs + m.shins + m.feet:
			if n != null:
				_undo.append([n, n.transform])
		DanceClip.apply(m, s, smoothstep(0.0, 1.0, w), true)


## The clip at ct s, looped without a jump: its last BLEND s mixed into its first.
static func at(c: String, ct: float) -> Dictionary:
	var n := DanceClip.length(c) - BLEND
	if n <= BLEND:
		return {}
	var x := fposmod(ct, n)
	var s := DanceClip.sample(c, x)
	if ct >= n and x < BLEND:
		s = DanceClip.mix(DanceClip.sample(c, x + n), s, smoothstep(0.0, 1.0, x / BLEND))
	s["h"] = (s["h"] as Vector3) * Vector3(TRAVEL, 1.0, TRAVEL)
	return s


static func begin(m: MechModel, c: String) -> void:
	if m.dance == null:
		m.dance = Moves.new()
	(m.dance as Moves).start(c)


static func end(m: MechModel) -> void:
	if m != null and is_instance_valid(m) and m.dance != null:
		(m.dance as Moves).stop()


static func on(m: MechModel) -> bool:
	return m != null and is_instance_valid(m) and m.dance != null and (m.dance as Moves).clip != ""


var main: Node
var _mine := false
var _test := ""
var _stage := 0
var _t := 0.0
var _bad := 0


func setup(m: Node) -> void:
	main = m
	Net.fx.connect(_on_fx)
	main.weapons.fired.connect(func(_cal): if _mine: stop())
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tsf-dance-"):
			_test = a
	set_physics_process(_test != "")


## Why this machine can't dance now ("" it can).
func refusal() -> String:
	var p = main.player
	if p == null or not p.alive or p.phase != "mech" or p.downed or p.pinned:
		return "DANCE: NOT NOW"
	if (p.broken_mask() & 48) != 0:
		return "DANCE: IT NEEDS BOTH LEGS"
	if not p.grounded or p.hover or p.noe or p.boosting or Vector2(p.vel.x, p.vel.z).length() > MOVE:
		return "DANCE: STAND STILL ON THE GROUND"
	if main.sword != null and main.sword.drawn:
		return "DANCE: PUT THE SWORD AWAY"
	if p.shield_blocking or main.player_model.carry_pose != null or main.player_model.kneel > 0.01:
		return "DANCE: NOT NOW"
	return ""


func dancing() -> bool:
	return _mine


func start(i: int) -> void:
	var no := refusal()
	if no != "":
		main.hud.toast(no, 1.6)
		return
	var c: String = LobbyDance.CLIPS[i]
	begin(main.player_model, c)
	_mine = true
	set_physics_process(true)
	Net.send_fx(FX, Vector3(Net.my_slot, LobbyDance.code(c), 0), Vector3.ZERO)
	main.cockpit.gesture("order")  # (the pilot's hand on the radio switch)
	var see := "" if main.chase else "      WATCH IT: %s" % KeyBinds.short("chase_view")
	main.hud.toast("DANCE: %s      MOVE TO STOP%s" % [LobbyDance.NAMES[i], see], 3.0)


func stop() -> void:
	if not _mine:
		return
	_mine = false
	end(main.player_model)
	Net.send_fx(FX, Vector3(Net.my_slot, 0, 0), Vector3.ZERO)


func _on_fx(kind: String, a: Vector3, _b: Vector3) -> void:
	if kind != FX or int(a.x) == Net.my_slot:
		return
	var w := _mate(int(a.x))
	if _test != "":
		LogBatch.out("TSFDANCE fx slot %d code %d: %s" % [int(a.x), int(a.y), "no machine" if w == null else "alive %s phase %s grounded %s fallen %s vel %s" % [w.alive, w.phase, w.model.grounded, w.model.fallen, w.vel]])
	if w == null:
		return
	var c := LobbyDance.from_code(int(a.y))
	if c == "":
		end(w.model)
	elif _can(w):
		begin(w.model, c)
		set_physics_process(true)


func _mate(slot: int) -> RemotePilot:
	for w in Game.wing:
		if is_instance_valid(w) and w is RemotePilot and int(w.slot) == slot:
			return w
	return null


static func _can(w: RemotePilot) -> bool:
	return w.alive and w.phase == "mech" and w.model.grounded and not w.model.fallen and Vector2(w.vel.x, w.vel.z).length() < MOVE * 2.0


func _physics_process(_dt: float) -> void:
	if _mine and (refusal() != "" or not on(main.player_model)):
		stop()  # (or a fresh machine: a respawn)
	var busy := _mine
	for w in Game.wing:
		if is_instance_valid(w) and w is RemotePilot and on(w.model):
			if _can(w):
				busy = true
			else:
				end(w.model)
	if _test != "":
		_test_tick()
	elif not busy:
		set_physics_process(false)


# --- tests ---

func _say(what: String, ok: bool) -> void:
	if not ok:
		_bad += 1
	LogBatch.out("TSFDANCE %s %s" % ["ok  " if ok else "FAIL", what])


func _feet() -> float:
	var m: MechModel = main.player_model
	return minf((m.global_transform.affine_inverse() * m.feet[0].global_position).y, (m.global_transform.affine_inverse() * m.feet[1].global_position).y)


func _test_tick() -> void:
	var mt := Hitch.mission_t
	var rw := RadioWheel.live
	if _test.begins_with("--tsf-dance-mp="):
		if _test.ends_with("send"):
			if _stage == 0 and mt > 10.0 and (refusal() == "" or mt > 18.0):
				_stage = 1
				_t = mt
				var no := refusal()
				start(1)
				_say("sent %s (%.1f m/s, grounded %s)" % [no, main.player.vel.length(), main.player.grounded], _mine)
			elif _stage == 1 and mt > _t + 5.0:
				_stage = 2
				stop()
		else:
			var seen := false
			for w in Game.wing:
				seen = seen or (is_instance_valid(w) and w is RemotePilot and on(w.model))
			if _stage == 0 and seen:
				_stage = 1
				_t = mt
				_say("sees the other machine dance", true)
			elif _stage == 1 and not seen:
				_stage = 2
				_say("sees it end after %.1f s" % (mt - _t), mt - _t > 3.0)
		return
	var dir := _test.get_slice("=", 1) if _test.contains("=") else ""
	var m: MechModel = main.player_model
	if _stage == 0 and mt > 4.0 and rw._refusal() == "":
		_stage = 1
		_t = mt
		rw._key(KEY_6)
	elif _stage == 1 and mt > _t + 0.4:
		_stage = 2
		_t = mt
		_say("the wheel is up, DANCE on it", rw.step == 1 and rw._items.any(func(it): return int(it["val"]) == RadioWheel.DANCE))
		if dir != "":
			rw._shot(dir.path_join("wheel_who.png"))
		rw._key(KEY_MINUS)
	elif _stage == 2 and mt > _t + 0.4:
		_stage = 3
		_t = mt
		_say("- opens the dances", rw.step == 5 and rw._items.size() == LobbyDance.CLIPS.size())
		if dir != "":
			rw._shot(dir.path_join("wheel_dances.png"))
		rw._key(KEY_2)
	elif _stage >= 3 and _stage <= 8 and mt > _t + 1.5:
		_t = mt
		if _stage == 3:
			_say("2 dances, the wheel shut", _mine and on(m) and rw.step == 0 and (m.dance as Moves).clip == LobbyDance.CLIPS[1])
		var f := _feet()
		_say("stands on the ground (lower ankle %.2f m)" % f, f > 0.0 and f < 3.0)
		if dir != "":
			rw._shot(dir.path_join("dance_%d.png" % _stage))
		_stage += 1
	elif _stage == 9:
		_stage = 10
		_t = mt
		main.player.auto["w"] = 1.0
	elif _stage == 10 and mt > _t + 1.5:
		_stage = 11
		_say("walking off ends it (%.1f m/s)" % Vector2(main.player.vel.x, main.player.vel.z).length(), not _mine and m.dance == null)
		_say("the hips back over the feet (x %.3f)" % m.hips.position.x, absf(m.hips.position.x) < 0.5)
		LogBatch.out("TSFDANCE %s" % ("PASS" if _bad == 0 else "FAILED %d" % _bad))
		LogBatch.flush()
		get_tree().quit()
