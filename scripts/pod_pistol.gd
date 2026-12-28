extends Node
## THE SIDEARM IN THE POD (the Developer 2026-12-22, on a player's suggestion): ejected and down, with BETA at the pod, the
## player can draw their service pistol in the seat. The player only; no AI pilot does any of this.
##   H (HOLSTER) draws / puts it away. RMB held aims it at the hatch, LMB then fires. It does next to nothing: a flash, at best
##   one of them flinches once the armour is open. No damage, no credit, the siege (LastResort._pod_siege) never slows.
##   THE SECOND STEP (SETTINGS > GAMEPLAY > DEATH, Game.pod_own_hand; OFF unless turned on): the armour at OFFER_HULL or less and BETA
##   still there, C (DESCEND) HELD turns the pistol on the pilot (TURN_T), then a moment (PAUSE_T), then a fresh LMB press. Letting go
##   of C, aiming, holstering, a rescue, the BETA gone, a menu, the window losing focus: all stop it, and C must be let go first.
##   The shot: black before the sound (CockpitDeath.quiet), then silence. Nothing is shown. The death is the one that was coming:
##   POD BREACHED, as LastResort's own. The others get the ordinary "died"; no recorder keeps footage of it (FlightRecorder.no_clip).
## Costs nothing until LastResort._pod_siege wakes it, and it goes back to sleep when the pistol's away and the BETA are gone.
## Test: --pod-pistol-test=<case> (scripts/pod_pistol_test.gd).

const DRAW_T := 0.8  # s: off the stick, to the hip, up with it
const OFFER_HULL := 0.5  # of the pod's armour
const TURN_T := 1.2  # s of C held for the pistol to come round
const GUN_K := 0.76  # the gun against the seat's hands
const FILL := 0.9
const PAUSE_T := 1.0  # ...and before the trigger is live
const CALM_T := 3.0  # s with nothing at the pod before it's put away for you
const FX := "nofoot"  # Net fx: a = (slot, 0, 0). Older versions ignore a kind they don't know

# The grip in the eye's frame, and its turn (pitch, yaw, roll).
const HIP := [Vector3(0.3, -0.52, -0.12), Vector3(-0.9, 0.0, 0.0)]
const READY := [Vector3(0.15, -0.2, -0.42), Vector3(0.12, 0.12, 0.0)]
const AIM := [Vector3(0.09, -0.17, -0.4), Vector3(0.03, 0.12, 0.0)]  # (from a little above and beside the slide, its length seen: as Sidearm.VIEW_AT)
const AWAY := [Vector3(0.34, -0.42, -0.2), Vector3(0.5, 1.2, 0.0)]  # (out of the picture, low right: all that's seen of the second step)

var m
var p
var lr
var drawn := false
var ended := false  # it ended here
var _draw := 0.0
var _aim := 0.0
var _turn := 0.0
var _pause := 0.0
var _lift := false  # C must be let go before it counts again
var _fire_up := false  # LMB seen up since the trigger went live
var _cool := 0.0
var _reload := 0.0
var _kick := 0.0
var _flash_t := 0.0
var _look_t := 0.0
var _calm := 0.0
var _at := 0  # BETA at the pod, looked at four times a second
var _gun: MeshInstance3D
var _flash: Node3D
var _fill: OmniLight3D  # a little light on the hand and the gun, no further
var _mid := Vector3.ZERO  # the grip's middle in the gun's frame
var _rig: Node3D  # the LORE seat's pilot while the hand is ours
var _hud: Control
var _key := ""
var _font: Font
var _test = null


func setup(main_node, pilot, last_resort) -> void:
	m = main_node
	p = pilot
	lr = last_resort
	process_priority = 70  # (after the cockpit, the LORE rig and CockpitDeath)
	set_process(false)
	set_process_unhandled_input(false)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pod-pistol-test="):
			_test = load("res://scripts/pod_pistol_test.gd").new()
			_test.setup(self, a.get_slice("=", 1))


## BETA are at the pod (LastResort._pod_siege).
func wake() -> void:
	if not is_processing():
		_look_t = 0.0
		_calm = 0.0
		set_process(true)
		set_process_unhandled_input(true)


func reset() -> void:
	_put_away()
	ended = false
	_sleep()


func _sleep() -> void:
	set_process(false)
	set_process_unhandled_input(false)
	if _hud != null:
		_hud.visible = false
	_key = ""


# ---------------------------------------------------------------- what's allowed

## In the seat of a landed pod with nobody coming for it yet.
func _seat() -> bool:
	return Game.last_resort == lr and lr.can_leave_pod() and p.carried_by == null and not p.pod_saved and not lr.pod_safe \
		and not lr.story_lock and m.training == null


func usable() -> bool:
	return _seat() and _at > 0


## The second step may be taken now.
func offered() -> bool:
	return Game.pod_own_hand and usable() and drawn and lr.pod_hull <= lr.POD_HULL * OFFER_HULL \
		and not (p.invuln or p.no_death or p.iframed("POD BREACHED"))


func live() -> bool:
	return _turn >= 1.0 and _pause >= PAUSE_T and _fire_up


func _free() -> bool:
	return p.input_enabled and not TypingGuard.active() and not (m.pause_menu != null and m.pause_menu.is_open)


func _stop_turn() -> void:
	_pause = 0.0
	_fire_up = false
	_lift = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_turn = 0.0
		_stop_turn()


# ---------------------------------------------------------------- each frame, only while they're at the pod

func _process(dt: float) -> void:
	if _test != null:
		_test.step(dt)
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 0.25
		_at = maxi(int(lr.pod_clingers), lr.pod_eaters() if lr.pod_hull < lr.POD_HULL else 0) if _seat() else 0
	if not _seat():
		_put_away()  # (carried off, out of the pod, a death under way)
		_sleep()
		return
	if _at > 0:
		_calm = 0.0
	else:
		_calm += dt
		if _calm >= CALM_T:
			if drawn:
				toggle(true)
			elif _draw <= 0.0:
				_put_away()
				_sleep()
				return
	if drawn and (m.chase or m._outside or m.cinema):
		drawn = false  # (gone to look from outside)
	var free := _free()
	var aiming: bool = free and drawn and _draw >= 1.0 and Input.is_action_pressed("fire_r")
	# The second step.
	var c := Input.is_action_pressed("descend")
	if not c:
		_lift = false
	if free and c and not _lift and not aiming and _draw >= 1.0 and _reload <= 0.0 and int(lr.sidearm.rounds) > 0 and offered():
		_turn = minf(_turn + dt / TURN_T, 1.0)
		if _turn >= 1.0:
			_pause += dt
			if _pause >= PAUSE_T and not Input.is_action_pressed("fire_l"):
				_fire_up = true
	else:
		if _turn > 0.0 and c:
			_lift = true
		_pause = 0.0
		_fire_up = false
		_turn = maxf(_turn - dt / 0.35, 0.0)
	# The pistol.
	_draw = move_toward(_draw, 1.0 if drawn else 0.0, dt / DRAW_T)
	_aim = move_toward(_aim, 1.0 if aiming else 0.0, dt / 0.22)
	_cool = maxf(_cool - dt, 0.0)
	_kick = move_toward(_kick, 0.0, dt * 7.0)
	if _reload > 0.0:
		_reload -= dt
		if _reload <= 0.0:
			var sa = lr.sidearm
			sa.spares -= 1
			sa.rounds = int(sa.spec.get("mag", 0))
			m.sfx.play("mag_seat", -8.0, 0.08, 0.0, 1.3)
	if aiming:  # (the head to the hatch, ahead of the seat)
		p.aim_pitch = lerpf(p.aim_pitch, 0.0, 1.0 - exp(-8.0 * dt))
		p.free_yaw = lerpf(p.free_yaw, 0.0, 1.0 - exp(-8.0 * dt))
	_pose()
	_flash_t = maxf(_flash_t - dt, 0.0)
	if _flash != null:
		_flash.visible = _flash_t > 0.0
	_hud_tick()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not _seat() or not _free():
		return
	if event.is_action_pressed("holster"):
		toggle()
	elif event.is_action_pressed("reload"):
		reload()
	elif event.is_action_pressed("fire_l"):
		if _turn > 0.0:
			if live() and Input.is_action_pressed("descend") and offered():
				_end()
		elif _aim >= 0.9:
			fire()


func toggle(quiet := false) -> void:
	if drawn:
		drawn = false
		_reload = 0.0
		m.sfx.play("sw_detent", -8.0, 0.08)
		return
	if quiet or not usable():
		return
	if m.chase or m._outside or m.cinema:  # (into the seat, the head square: as HatchCam._open_pod)
		m._outside = false
		m.cinema = false
		m._chase_off()
		m._apply_view()
		p.aim_pitch = 0.0
		p.free_yaw = 0.0
		p.yaw_target = p.yaw
	drawn = true
	_lift = true  # (a C held since before doesn't count)
	m.sfx.play("rifle_cock", -10.0, 0.08, 0.0, 1.35)


func reload() -> void:
	var sa = lr.sidearm
	if not drawn or _turn > 0.0 or _reload > 0.0 or int(sa.spares) <= 0 or int(sa.rounds) >= int(sa.spec.get("mag", 0)):
		return
	_reload = float(sa.spec.get("reload", 2.0))
	m.sfx.play("mag_release", -8.0, 0.08, 0.0, 1.3)


## A round at the hatch. Seen and heard here only: it decides nothing, so nothing is sent.
func fire() -> void:
	var sa = lr.sidearm
	if not drawn or _cool > 0.0 or _reload > 0.0:
		return
	if int(sa.rounds) <= 0:
		m.sfx.play("sw_detent", -6.0, 0.05, 0.0, 1.6)
		reload()
		return
	sa.rounds -= 1
	_cool = float(sa.spec.get("cool", 0.3))
	_kick = 1.0
	_flash_t = 0.05
	_shot_sound()
	m.cockpit.recoil(0.006, 0.004)
	if lr._pod_open >= 0.0 and Game.swarm != null:  # (the armour's open: the nearest of them flinches, no more than that)
		var c: Dictionary = Game.swarm.nearest_active(p.pos, lr.POD_EAT_R)
		if not c.is_empty():
			Game.swarm.react(c, (Swarm.bpos(c) - p.pos).normalized(), 0.01)


func _shot_sound() -> void:
	var s: Dictionary = lr.sidearm.spec
	m.sfx.play(String(s.get("sound", "ar_single")), float(s.get("db", -4.0)), 0.05, 0.0, float(s.get("pitch", 1.2)))


func _end() -> void:
	ended = true
	drawn = false
	if CockpitDeath.inst != null:
		CockpitDeath.inst.quiet(_shot_sound)  # (black first)
	if FlightRecorder.inst != null:
		FlightRecorder.inst.no_clip[Net.my_slot] = true
	Net.send_fx(FX, Vector3(Net.my_slot, 0, 0), Vector3.ZERO)
	p.kill("POD BREACHED")
	_put_away()
	_sleep()
	if p.alive and CockpitDeath.inst != null:  # (refused after all: the picture back)
		ended = false
		CockpitDeath.inst.reset()


# ---------------------------------------------------------------- the hand

func _put_away() -> void:
	drawn = false
	_draw = 0.0
	_aim = 0.0
	_turn = 0.0
	_reload = 0.0
	_kick = 0.0
	_flash_t = 0.0
	_stop_turn()
	if _gun != null:
		_gun.visible = false
		_fill.visible = false
	if m != null and m.cockpit != null and m.cockpit.dress != null:
		m.cockpit.dress.held_grip = null
	_let_go_rig()


func _let_go_rig() -> void:
	if _rig != null:
		if is_instance_valid(_rig):
			_rig.previous[1] = []  # (it poses its arm afresh)
		_rig = null


static func _mix(a: Array, b: Array, k: float) -> Array:
	k = smoothstep(0.0, 1.0, k)
	return [(a[0] as Vector3).lerp(b[0], k), (a[1] as Vector3).lerp(b[1], k)]


func _pose() -> void:
	var ck = m.cockpit
	var dress = ck.dress
	if _draw <= 0.0:
		if dress.held_grip != null or _rig != null:
			_put_away()
		return
	if _gun == null:
		_build()
	var up := clampf(_draw * 2.0 - 1.0, 0.0, 1.0)  # (the second half: up from the hip with it)
	var w := _mix(HIP, _mix(_mix(READY, AIM, _aim), AWAY, _turn), up)
	var rl := sin(clampf(1.0 - _reload / maxf(float(lr.sidearm.spec.get("reload", 2.0)), 0.01), 0.0, 1.0) * PI) if _reload > 0.0 else 0.0
	var at: Vector3 = w[0] + Vector3(0.0, -0.08 * rl, 0.03 * _kick)
	var rot: Vector3 = w[1] + Vector3(0.14 * _kick - 0.5 * rl, 0.0, 0.4 * rl)
	var grip: Transform3D = ck.pilot_cam.global_transform * Transform3D(Basis.from_euler(rot), at)
	var reach := clampf(_draw * 2.0, 0.0, 1.0)  # (the first half: off the stick to the hip)
	_gun.visible = up > 0.0 and _turn < 1.0
	_fill.visible = _gun.visible
	_fill.light_energy = FILL * up * (1.0 - _turn)
	_fill.global_position = ck.pilot_cam.global_transform * Vector3(-0.08, 0.06, -0.12)
	var gun_in := Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * GUN_K), Vector3.ZERO)
	gun_in.origin = -(gun_in.basis * _mid)
	var rig: Node3D = ck.lore_root.get_node_or_null("Type92") if ck.lore and ck.lore_root != null else null
	if rig != null and rig.get("sk") != null:
		_pose_rig(rig, grip, reach)
		_gun.global_transform = grip.orthonormalized() * Transform3D(Basis(), Vector3(0.0, -0.02, 0.0)) * gun_in
		return
	_let_go_rig()
	dress.held_grip = dress.global_transform.affine_inverse() * grip
	dress.held_k = reach
	_gun.global_transform = (dress._hand_node[1] as Node3D).global_transform.orthonormalized() * Transform3D(Basis(), Vector3(0.021, 0.034, 0.0)) * gun_in  # (in the palm, its foot at the heel of the hand)


## The LORE seat's own right arm (assets/cockpit/type92.gd), after it has posed: its fist off the stick, round the grip.
func _pose_rig(rig: Node3D, grip: Transform3D, reach: float) -> void:
	_rig = rig
	var g: Transform3D = (rig.global_transform.affine_inverse() * grip).orthonormalized()
	var stick := Vector3(-0.208, 0.978, 0.0).normalized()
	var foot := Vector3(0.264, -0.5348, -0.294)
	var fist: Vector3 = foot + stick * (rig.loc("middle_02_r") - foot).dot(stick)
	var lean := Basis(Quaternion(stick, Vector3.UP))
	var turn := Basis(Quaternion.IDENTITY.slerp((g.basis * lean).get_rotation_quaternion(), smoothstep(0.0, 1.0, reach)))
	var c := fist.lerp(g.origin, smoothstep(0.0, 1.0, reach))
	rig.limb("upperarm_r", "lowerarm_r", "hand_r", c + turn * (rig.loc("hand_r") - fist), turn)
	var up := Vector3(-0.208, 0.978, 0.0).normalized()
	for f in ["index", "middle", "ring", "pinky"]:
		var bend: Array = [0.15, 0.9, 1.2] if f == "index" else [0.25, 1.06, 1.54]
		for j in 3:
			rig.rotate_part("%s_0%d_r" % [f, j + 1], turn * Basis(up, float(bend[j])))
	# The thumb down off the stick's cap and forward along the slide's left side (links turned from where they rest).
	var way := [Vector3(-0.75, 0.2, -0.6), Vector3(-0.25, 0.05, -1.0), Vector3(0.05, -0.05, -1.0)]
	var link := ["thumb_01_r", "thumb_02_r", "thumb_03_r", "thumb_04_leaf_r"]
	for j in 3:
		var from: Vector3 = (rig.loc(link[j + 1]) - rig.loc(link[j])).normalized()
		rig.rotate_part(link[j], turn * lean.inverse() * Basis(Quaternion(lean * from, (way[j] as Vector3).normalized())) * lean)


func _build() -> void:
	_gun = MeshInstance3D.new()
	_gun.name = "PodPistol"
	_gun.mesh = lr.sidearm._model()
	_gun.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.cockpit.add_child(_gun)
	_fill = OmniLight3D.new()
	_fill.light_color = Color(1.0, 0.93, 0.88)
	_fill.omni_range = 0.75
	_fill.shadow_enabled = false
	_fill.visible = false
	m.cockpit.add_child(_fill)
	if _gun.mesh != null:  # (the grip's middle: as Sidearm._fit_hand)
		var ab := _gun.mesh.get_aabb()
		var zs := 0.0
		var n := 0
		for q in (_gun.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			if q.y < ab.position.y + ab.size.y * 0.3:
				zs += q.z
				n += 1
		_mid = Vector3(0.0, ab.position.y + ab.size.y * 0.38, zs / maxf(n, 1))
	_flash = lr.sidearm._flash_node(0.6)
	var mz: Array = lr.sidearm.spec.get("muzzle", [0.0, 0.1, 0.19])
	_flash.position = Vector3(float(mz[0]), float(mz[1]), float(mz[2]) + 0.02)
	_flash.visible = false
	_gun.add_child(_flash)


# ---------------------------------------------------------------- the prompt

## The lines up now ([first, second]).
func lines() -> Array:
	var on: bool = _at > 0 and _seat() and (m.hud == null or m.hud.results.is_empty())
	if not on and not drawn:
		return ["", ""]
	var sa = lr.sidearm
	var h := KeyBinds.short("holster")
	if not drawn:
		return ["[%s]  DRAW SIDEARM" % h, ""]
	if _turn > 0.0:
		return ["[%s]  FIRE" % KeyBinds.short("fire_l") if live() else "", "LET GO OF [%s] TO STOP" % KeyBinds.short("descend")]
	var state := "RELOADING" if _reload > 0.0 else ("EMPTY" if int(sa.rounds) == 0 and int(sa.spares) == 0 else "ROUNDS %d   MAGS %d" % [sa.rounds, sa.spares])
	var a := "HOLD [%s]  AIM AT THE HATCH     [%s]  HOLSTER     %s" % [KeyBinds.short("fire_r"), h, state]
	if _aim > 0.5:
		a = "[%s]  FIRE     %s" % [KeyBinds.short("fire_l"), state]
	return [a, "HOLD [%s]  TURN IT ON YOURSELF" % KeyBinds.short("descend") if offered() and _aim <= 0.5 and int(sa.rounds) > 0 else ""]


func _hud_tick() -> void:
	var l := lines()
	var key := "%s|%s" % l
	if key == _key:
		return
	_key = key
	if _hud == null:
		_font = Game.own_font()
		var layer := CanvasLayer.new()
		layer.layer = 3
		add_child(layer)
		_hud = Control.new()
		_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
		_hud.draw.connect(_draw_hud)
		layer.add_child(_hud)
	_hud.visible = key != "|"
	_hud.queue_redraw()


func _draw_hud() -> void:
	var l := lines()
	var w := _hud.size.x
	var h := _hud.size.y
	for i in 2:
		if l[i] != "":
			var s := Lang.t(String(l[i]))
			var at := Vector2(0, h * (0.175 + 0.036 * i))  # (over the hand and the EJECTED block)
			var tw := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
			_hud.draw_rect(Rect2((w - tw) * 0.5 - 10.0, at.y - 18.0, tw + 20.0, 25.0), Color(0.0, 0.03, 0.05, 0.7))
			_hud.draw_string_outline(_font, at, s, HORIZONTAL_ALIGNMENT_CENTER, w, 17, 4, Color(0, 0, 0, 0.7))
			_hud.draw_string(_font, at, s, HORIZONTAL_ALIGNMENT_CENTER, w, 17, Color(0.45, 0.85, 1.0) if i == 0 else Color(0.8, 0.84, 0.88))
