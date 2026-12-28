class_name DriftAmbush
extends Node
## THE DRIFT AMBUSH (OPERATION: BEACHHEAD, after the Fort-class at the gate; the Developer 2026-11-13: "this sequence should begin
## after the fort/laser hunt segment ... as that hunt winds down a TSF squad enters the gate whilst you are still out, report
## moving in over the radio, and then they suddenly get taken out 1 by 1 rapidly with panicked death barks"; "voice acting
## PANICKED as hell", "serious then panicked"; then "when you enter, some wrecked TSF's / TSF bodyparts, barks between squad
## 'What the hell... what did this' 'Theres no bodies... of them I mean..'", "Did you hear something.."):
##   SQUAD    [t, "drift_squad"]: SHIDEN Flight (four AI Type-89s, slots SLOT0..+3) comes up past the gate and flies into the
##            drift (each posted deep in the cavern: Wingman's own way through it, DriftCavern.guide). Their lead reports it,
##            calm. Once they're in the cavern, TIMELINE: unease, then they're taken one by one - the panicked calls, the
##            transmission cut (the story's "cut": static), each machine put down where it is on the cavern's floor and torn
##            (a limb or two off it, flung down beside it: tear()). The Alpha itself isn't there yet: nobody sees it.
##            Then CP calls for them, and sends Taka Flight in. until "squad_lost".
##   FOUND    the player in the cavern ("in_drift"): the flight posted round the player; at the first wreck the lines
##            (what did this / no bodies, of them), and the Alpha Tank-class is put in deep (AlphaTank) - its first chatter,
##            "did you hear something". until "alpha_gone": it's dead (or, after ALPHA_MAX s, it's gone deeper: withdrawn).
## Host runs it; clients get RemotePilot puppets on the slots as the relief flight's (their radio is the story's). Log: DRIFT.

const SLOT0 := 29
const N := 4
const CS := "SHIDEN"
const COL := Color(0.62, 0.6, 0.78)
const RADIO_COL := Color(0.78, 0.7, 1.0)
const SPAWN_BK := -420.0  # m in front of the face they come up from
const POST_IN := [0.3, 0.38, 0.24, 0.46]  # how far into the cavern (t1 -> end) each is posted
const POST_LAT := [-25.0, 30.0, 10.0, -45.0]
const ALPHA_IN := 0.62
const ALPHA_MAX := 240.0  # s it fights before it's gone deeper (it can't be killed: the mission still moves on)
# s after SHIDEN's lead is in the cavern: [s, "say", line] / [s, "kill", member] / [s, "cut", speaker] / [s, "done"]
const TIMELINE := [  # (timed to the takes: sh2_chamber 3.7 s, sh3_moved 5.8, sh1_four 5.7, sh2_where 3.6, sh3_tank 4.0, sh2_lost 12.6, sh1_cp 6.4)
	[2.0, "say", "st_hl_sh2_chamber"],
	[6.2, "say", "st_hl_sh3_moved"],
	[12.4, "kill", 3], [12.4, "cut", "SH4"],
	[12.9, "say", "st_hl_sh1_four"],
	[18.8, "say", "st_hl_sh2_where"],
	[22.6, "say", "st_hl_sh3_tank"],
	[26.3, "kill", 2], [26.4, "cut", "SH3"],
	[26.9, "say", "st_hl_sh2_lost"],
	[38.9, "kill", 1], [39.1, "cut", "SH2"],
	[39.6, "say", "st_hl_sh1_cp"],
	[45.6, "kill", 0], [45.8, "cut", "SH1"],
	[49.0, "say", "st_hl_cp_shiden"],
	[56.1, "say", "st_hl_cp_taka_in"],
	[63.3, "say", "st_hl_01_taka_in"],
	[64.5, "done"],
]

static var cur: DriftAmbush = null

var s: Story
var ss: StorySortie
var m
var host := true
var lead := Story.Lead.new()
var pilots: Array = []
var members: Array = []
var phase := "off"  # inbound -> inside -> lost -> found -> alpha -> gone
var t := 0.0
var _in_t := -1.0
var _tl := 0
var squad_lost := false
var in_drift := false
var alpha_gone := false
var alpha: AlphaTank = null
var _alpha_t := 0.0
var wrecks: Array = []  # world points
var _found_t := -1.0
var _said := {}
var _chat0 := 0
var _lost_t := 0.0
var _log := true


static func owns(slot) -> bool:
	var sl := int(slot)
	return sl >= SLOT0 and sl < SLOT0 + N


func setup(story: Story, p_ss: StorySortie) -> void:
	s = story
	ss = p_ss
	m = story.m
	host = p_ss.authority()
	cur = self
	s.points["drift_cavern"] = cavern_point()  # (the beats' waypoint in the cavern: where SHIDEN were lost)
	_spawn()


func _exit_tree() -> void:
	if cur == self:
		cur = null
	for i in N:
		Radio.CAST.erase(str(SLOT0 + i))


## The point `k` of the way into the cavern (t1 -> its end), `lat` across, `up` over its floor.
## The drift beats' waypoint "drift_cavern" (where SHIDEN were lost): on the cavern's floor, 30 % in.
static func cavern_point() -> Vector3:
	var wc := cav(0.3)
	wc.y = DriftCavern.floor_at(wc.x, wc.z)
	return wc


static func cav(k: float, lat := 0.0, up := 0.0) -> Vector3:
	return DriftCavern._wp(lerpf(DriftCavern._t1(), DriftCavern._end(), k), lat, up)


func _spawn() -> void:
	phase = "inbound"
	members = ReliefFlight._make_members(m, ss)  # (four generated pilots, clear of the flight's and the other flight's)
	var at0 := DriftCavern._wp(SPAWN_BK, 0.0, 22.0)
	var into := DriftCavern._wp(0.0, 0.0, 22.0) - at0
	var yaw := atan2(-into.x, -into.z)
	lead.pos = at0
	lead.yaw = yaw
	lead.noe = true
	lead.agl = 22.0
	var liv := Livery.normalize({})
	for i in N:
		var slot := SLOT0 + i
		var at := at0 + Basis(Vector3.UP, yaw) * Vector3((i % 2) * 24.0 - 12.0, 0.0, 30.0 * i)
		at.y = Terrain.height(at.x, at.z) + 22.0
		var label := "%s-%d" % [CS, i + 1]
		var mb: Dictionary = members[i]
		PilotVoice.preload_bank(String(mb["voice"]))
		m.hud.names[slot] = [label, String(mb["callsign"])]
		Radio.CAST[str(slot)] = {"name": "%s  %s" % [label, String(mb["callsign"])], "col": RADIO_COL, "look": mb["look"], "gen": true, "voice": String(mb["voice"])}  # ("voice": VoiceMute, the Developer 2026-11-19: "cull them... I cant assess acting when its a constant mix of both v3 and v4")
		if host:
			var wm := Wingman.new()
			wm.slot = slot
			wm.flight = "relief"
			wm.setup(str(slot), Vector3((i % 2) * 24.0 - 12.0, 0.0, 30.0 * i), at, COL, liv.duplicate(true))
			wm.yaw = yaw
			wm.label = label
			wm.set_skill(PilotRanks.skill("VETERAN"))
			wm.pilot_class = "VETERAN"
			m.world_root.add_child(wm)
			Game.wing.append(wm)
			wm.story_post = cav(POST_IN[i], POST_LAT[i])
			pilots.append(wm)
		else:
			var rp := RemotePilot.new()
			rp.flight = "relief"
			rp.setup(slot, COL, liv.duplicate(true))
			rp.callsign = str(slot)
			rp.pos = at
			rp.position = at
			m.world_root.add_child(rp)
			Game.wing.append(rp)
			m.remotes[slot] = rp
			pilots.append(rp)
	s._say("st_hl_sh1_going_in")
	if _log:
		LogBatch.out("DRIFT %.1f %s FLIGHT up to the drift mouth: %d machines at (%.0f, %.0f)" % [m.mission_t, CS, N, at0.x, at0.z])


func tick(dt: float) -> void:
	t += dt
	match phase:
		"inbound", "inside":
			_squad_tick(dt)
		"lost":
			if "--drift-tp" in OS.get_cmdline_user_args() and not _said.has("tp") and t - _lost_t > 4.0:
				_said["tp"] = true  # (tests: straight into the cavern, as if flown in)
				var tp := cav(0.12, 0.0, 0.0)
				if not wrecks.is_empty():
					var w0: Vector3 = wrecks[0]
					var back := cav(0.05) - w0
					back.y = 0.0
					tp = w0 + back.normalized() * 22.0  # (22 m short of the first wreck, on the way in)
				tp.y = DriftCavern.floor_at(tp.x, tp.z)
				var pl: PilotMech = m.player
				pl.pos = tp
				pl.prev_pos = tp
				pl.vel = Vector3.ZERO
				pl.set_hover(false)
				if pl.noe:
					pl.set_noe(false)
				var into: Vector3 = (wrecks[0] if not wrecks.is_empty() else cav(0.4)) - tp
				pl.yaw = atan2(-into.x, -into.z)
				pl.yaw_target = pl.yaw
			if _inside(m.player.pos) or (host and _guest_inside()):  # (the host: any human in starts it, not only its own pilot)
				phase = "found"
				in_drift = true
				_found_t = t
				if _log:
					LogBatch.out("DRIFT %.1f Taka Flight in the cavern" % m.mission_t)
		"found", "alpha":
			_found_tick(dt)
	if phase in ["lost", "found", "alpha"]:
		_post_flight()
	_test_cam()


## Tests: --driftcam (the chase view): once SHIDEN are lost, a camera 22 m off the first wreck looking at it, slowly round.
var _cam_on := "--driftcam" in OS.get_cmdline_user_args()


func _test_cam() -> void:
	if not _cam_on or wrecks.is_empty() or m.chase_cam == null or phase in ["inbound", "inside"]:
		return
	if not m.chase:
		m._toggle_chase()
	if not RenderingServer.frame_pre_draw.is_connected(_cam_place):
		RenderingServer.frame_pre_draw.connect(_cam_place)  # (last, after main.gd's own chase camera)


func _cam_place() -> void:
	if not is_instance_valid(m.chase_cam) or wrecks.is_empty():
		return
	var w0: Vector3 = wrecks[int(t / 8.0) % wrecks.size()]
	var a := t * 0.25
	var eye := w0 + Vector3(cos(a) * 22.0, 9.0, sin(a) * 22.0)
	m.chase_cam.global_position = Game.to_render(eye)
	m.chase_cam.look_at(Game.to_render(w0 + Vector3(0, 3.0, 0)))
	m.chase_cam.fov = 65.0


## In the cavern proper (past where the tunnel opens out).
static func _inside(p: Vector3) -> bool:
	return DriftCavern.on and DriftCavern.inside(p) and DriftCavern._frame(p.x, p.z).x > DriftCavern._t1() - 10.0


func _squad_tick(_dt: float) -> void:
	# the lead (the radio's point): the first of them still flying
	for w in pilots:
		if is_instance_valid(w) and w.alive:
			lead.pos = w.pos
			lead.yaw = w.yaw
			break
	if phase == "inbound":
		var lp = pilots[0] if not pilots.is_empty() else null
		if lp != null and is_instance_valid(lp) and DriftCavern.inside(lp.pos) and not _said.has("tunnel"):
			_said["tunnel"] = true
			s._say("st_hl_sh1_lamps")
		for w in pilots:
			if is_instance_valid(w) and _inside(w.pos):
				phase = "inside"
				_in_t = t
				if _log:
					LogBatch.out("DRIFT %.1f %s FLIGHT in the cavern" % [m.mission_t, CS])
				break
		if phase == "inbound" and t > 90.0:
			phase = "inside"  # (held up somewhere: the story goes on regardless)
			_in_t = t
		return
	var e := t - _in_t
	while _tl < TIMELINE.size() and e >= float(TIMELINE[_tl][0]):
		var ev: Array = TIMELINE[_tl]
		_tl += 1
		match String(ev[1]):
			"say":
				s._say(String(ev[2]), true)
			"kill":
				_kill(int(ev[2]))
			"cut":
				s._cue([0.0, "cut", String(ev[2]), "gone"])
			"done":
				for i in N:
					_kill(i)
				phase = "lost"
				squad_lost = true
				_lost_t = t
				if _log:
					LogBatch.out("DRIFT %.1f %s FLIGHT lost: %d wrecks in the cavern" % [m.mission_t, CS, wrecks.size()])


## One of SHIDEN taken: down on the cavern's floor where it is, dead, torn.
func _kill(i: int) -> void:
	if i >= pilots.size():
		return
	var w = pilots[i]
	if not is_instance_valid(w) or not w.alive or not (w is Wingman):
		return
	var fy := DriftCavern.floor_at(w.pos.x, w.pos.z, w.pos.y)
	if fy == -INF:
		fy = Terrain.decked(w.pos, Terrain.height(w.pos.x, w.pos.z))
	w.pos.y = fy
	w.agl = 0.0
	w.vel = Vector3.ZERO
	w._die("OVERRUN")
	w.pos.y = fy  # (_die sets it on the land's height: the hill over the cavern)
	w.position = w.pos
	w.basis = Basis(Vector3.UP, w.yaw)
	wrecks.append(w.pos)
	var limbs: Array = [["l_arm"], ["r_arm", "l_leg"], ["r_leg"], ["l_arm", "r_arm"]][i % 4]
	tear(m, w.model, limbs, i * 7919 + 13)
	var lamp := WreckLamp.new()
	lamp.seed = i * 31 + 7
	lamp.position = w.pos  # (a child of world_root: world coordinates)
	m.world_root.add_child(lamp)
	if _log:
		LogBatch.out("DRIFT %.1f %s-%d taken at (%.0f, %.0f, %.0f): %s torn off" % [m.mission_t, CS, i + 1, w.pos.x, w.pos.y, w.pos.z, ", ".join(limbs)])


## A wreck's limbs (damage parts: "l_arm", "r_leg"...) torn off it: the drawn pieces hidden on the model and copies of them
## flung down on the floor beside it, lying at odd angles (they stay; the dark wreck's own paint).
static func tear(main, model: MechModel, limbs: Array, seed: int) -> void:
	if model == null or not is_instance_valid(model):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var root: Node3D = main.world_root
	var inv := root.global_transform.affine_inverse()
	for part in limbs:
		var ang := rng.randf() * TAU
		var dist := rng.randf_range(7.0, 16.0)
		var base: Vector3 = inv * model.global_position
		var to := base + Vector3(cos(ang), 0.0, sin(ang)) * dist
		var fy := DriftCavern.floor_at(to.x, to.z, base.y + 5.0)
		to.y = (fy if fy > -INF else base.y) + 0.9
		var rot := Basis(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized(), rng.randf() * TAU)
		var mid := Vector3.INF  # (the limb's middle: its first piece's; every piece turned about it, then it set on the spot)
		for mi: MeshInstance3D in model._part_mis:
			if mi.mesh == null or String(model._zone_of(mi)[0]) != String(part):
				continue
			var xf: Transform3D = inv * mi.global_transform
			if mid == Vector3.INF:
				mid = xf * mi.mesh.get_aabb().get_center()
			mi.visible = false
			var c := MeshInstance3D.new()
			c.mesh = mi.mesh
			c.material_override = mi.material_override
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			c.transform = Transform3D(rot * xf.basis, rot * (xf.origin - mid) + to)
			root.add_child(c)


## Taka Flight in the cavern: the AI wing posted round the player (Two/Three/One off its shoulders as it goes).
func _post_flight() -> void:
	if not host or phase == "gone":
		return
	var p: PilotMech = m.player
	var k := 0
	for w in Game.wing:
		if not (w is Wingman) or not w.alive or OtherWing.owns(w.slot) or owns(w.slot):
			continue
		var back := -p.flat_forward()
		var side := Vector3(-back.z, 0, back.x)
		w.story_post = p.pos + back * (30.0 + 12.0 * k) + side * (25.0 if k % 2 == 0 else -25.0)
		k += 1


func _found_tick(dt: float) -> void:
	var p: PilotMech = m.player
	var near := INF
	for wp in wrecks:
		near = minf(near, (wp as Vector3).distance_to(p.pos))
	if not _said.has("what") and (near < 110.0 or t - _found_t > 12.0):
		_said["what"] = t
		s._say("st_hl_03_what")
	if _said.has("what") and not _said.has("bodies") and t - float(_said["what"]) > 4.5:
		_said["bodies"] = t
		s._say("st_hl_02_bodies")
		s._say("st_hl_01_tight")
	if phase == "found" and not host:
		# (a guest: the Alpha is the host's, a puppet here made on its word (AlphaTank.on_net): docs/MP_AUDIT.md 12)
		var al := AlphaTank.by_id(-1)  # (the cavern's own, not a mod's: BetaBig)
		if al != null:
			phase = "alpha"
			alpha = al
			_chat0 = AlphaTank.chatters
	elif phase == "found" and _said.has("bodies") and t - float(_said["bodies"]) > 6.0:
		phase = "alpha"
		var at := cav(ALPHA_IN, 0.0, 0.0)
		at.y = DriftCavern.floor_at(at.x, at.z)
		var to := p.pos - at
		alpha = AlphaTank.new(m, at, atan2(-to.x, -to.z))
		if p.invuln:
			p.invuln_downs = true  # (tests: unkillable, but its slams still put you down)
		m.world_root.add_child(alpha)
		_chat0 = AlphaTank.chatters
		if _log:
			LogBatch.out("DRIFT %.1f the Alpha Tank-class in at (%.0f, %.0f), %.0f m off" % [m.mission_t, at.x, at.z, at.distance_to(p.pos)])
	if phase != "alpha":
		return
	_alpha_t += dt
	if not _said.has("hear") and AlphaTank.chatters > _chat0:
		_said["hear"] = t
		s._say("st_hl_03_hear")
		s._say("st_hl_02_not_soldier")
	if not _said.has("seen") and alpha != null and is_instance_valid(alpha) and alpha.state == "maul":
		_said["seen"] = t
		s._say("st_hl_02_on_four", true)
	var dead := alpha == null or not is_instance_valid(alpha) or alpha.dead
	if dead and not alpha_gone:
		alpha_gone = true
		phase = "gone"
		_release()
		s._say("st_hl_01_dead")
		s._say("st_hl_cp_pull_back")
		if _log:
			LogBatch.out("DRIFT %.1f the Alpha Tank-class dead" % m.mission_t)
	elif host and _alpha_t > ALPHA_MAX and not alpha_gone:
		alpha_gone = true
		phase = "gone"
		_release()
		alpha.withdraw()
		s._say("st_hl_01_gone_deeper")
		s._say("st_hl_cp_pull_back")
		if _log:
			LogBatch.out("DRIFT %.1f the Alpha Tank-class gone deeper (%.0f s)" % [m.mission_t, _alpha_t])


## The host: is another human's machine in the cavern?
func _guest_inside() -> bool:
	if not Net.online() or not (m.get("remotes") is Dictionary):
		return false
	for sl in m.remotes:
		var rp = m.remotes[sl]
		if int(sl) < 9 and not owns(sl) and not OtherWing.owns(sl) and is_instance_valid(rp) and rp.alive and _inside(rp.pos):
			return true
	return false


## The flight's posts off (the story's own again: out of the drift with Taka-1).
func _release() -> void:
	for w in Game.wing:
		if w is Wingman and not owns(w.slot) and not OtherWing.owns(w.slot):
			w.story_post = Vector3.INF


## A dead machine's lights still on in the dark (the wrecks found by them): its lamp, knocked askew, flickering on a
## dying circuit, and its red emergency beacon blinking. No shadows, short reach.
class WreckLamp extends Node3D:
	var seed := 0
	var _spot: SpotLight3D
	var _red: OmniLight3D
	var _t := 0.0
	var _base := 5.0

	func _ready() -> void:
		var r := RandomNumberGenerator.new()
		r.seed = seed
		_spot = SpotLight3D.new()
		_spot.position = Vector3(r.randf_range(-2, 2), 5.0, r.randf_range(-2, 2))
		_spot.rotation = Vector3(r.randf_range(-1.3, -0.2), r.randf() * TAU, r.randf_range(-0.4, 0.4))
		_spot.spot_range = 70.0
		_spot.spot_angle = 24.0
		_spot.light_energy = _base
		_spot.light_color = Color(1.0, 0.95, 0.85)
		_spot.shadow_enabled = false
		add_child(_spot)
		_red = OmniLight3D.new()
		_red.position = Vector3(0, 3.0, 0)
		_red.omni_range = 16.0
		_red.light_color = Color(1.0, 0.12, 0.08)
		_red.shadow_enabled = false
		add_child(_red)
		_t = r.randf() * 5.0

	func _process(dt: float) -> void:
		_t += dt
		var f := 1.0 if fmod(_t * 7.3, 3.1) > 0.25 else randf_range(0.05, 0.5)  # (stutters now and then)
		_spot.light_energy = _base * f
		_red.light_energy = 2.2 if fmod(_t, 1.2) < 0.18 else 0.0


## The beats' untils: "squad_lost", "in_drift", "alpha_gone".
func until(u: Dictionary, to: String) -> String:
	if u.has("squad_lost") and squad_lost:
		return to
	if u.has("in_drift") and in_drift:
		return to
	if u.has("alpha_gone") and alpha_gone:
		return to
	return ""
