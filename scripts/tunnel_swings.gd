class_name TunnelSwings
extends RefCounted
## THE GRAPPLER-CLASS'S ATTACKS IN A HIVE (the Developer 2026-12-26: "grapplers can do a high swipe", "if it works that way on surface, it
## should in tunnels"; 2026-12-27: "all beta should have their attacks and function as they do on surface"). The surface's own (Swarm.
## _nx_g_attack, _do_swing, _do_dash, _do_pounce): the level hook, stepping in or on the move; the rearing high swipe; the slam; the dash at a
## machine that's down or a pilot on foot; the pounce, wrestled off by a sword stroke, the shield or a dash. The same poses, tells, sounds,
## times, reach and damage; only the ground is the tunnel's (TunnelNav.slide: never through rock or off a ledge).
## One attacking is drawn by its own mesh (its place in the MultiMesh empty meanwhile: TunnelSwarm._write_draw).
## Host: think() from TunnelSwarm._attack, the blow landed here. The others are told of each by the fx "hv" HV_GSWING and run its clock.

const HV_GSWING := 30  # index: which BETA; slot: attack * 2 + 1 for its right claw (a pounce's phases: Swarm.ATK_P_*; ATK_END: cut short)
const ATK_END := 9
const RISE := 25.0  # m its prey may stand over or under it for a bound (a passage slopes)

var sw: TunnelSwarm
var on := {}  # BETA -> {t, mi, smr, a, side, p, hit, snd, miss, mv, fwd; a dash: dv; a pounce: ph, pt, jv, wd, brk, wb}
var _bound := {}  # BETA -> when it may dash or pounce again (TunnelSwarm._t)
var _stun := {}  # BETA -> till when it reels


func _init(swarm: TunnelSwarm) -> void:
	sw = swarm


## Is it open to a punish (Swarm.exposed): a missed slam's recovery, or thrown off a pounce.
func exposed(i: int) -> bool:
	if not on.has(i):
		return false
	var s: Dictionary = on[i]
	return (bool(s["miss"]) and float(s["t"]) > Swarm.SLAM_WINDUP + Swarm.SLAM_STRIKE) or String(s.get("ph", "")) == "b"


func stunned(i: int) -> bool:
	return _stun.has(i) and sw._t < float(_stun[i])


## (host) Its next move on `who` (Swarm._nx_g_attack), its cooldown out. True: it has begun one.
func think(i: int, who, dt: float) -> bool:
	if on.has(i) or sw.claws.lost(i) == 3:
		return false
	var lt = who.get("latched")
	if lt is int and int(lt) >= Swarm.G_LEAVE_COVERED:
		return false  # (left to the Tank-class on it)
	var pos := sw.nav.a_pos[i]
	var d := Vector2(who.pos.x - pos.x, who.pos.z - pos.z).length()
	var up: float = who.pos.y - pos.y
	if d < Swarm.SWING_START_R and up < Swarm.SWING_START_AGL and up > -22.0 and (d < Swarm.G_CONTACT_R + 2.0 or Swarm._slowish(who)):
		if not sw._bites(i, who):
			return false
		var atk := Swarm.g_pick(who, who.get("downed") == true, pos)
		if up > Swarm.SWIPE_REACH_AGL * 0.85:
			atk = Swarm.ATK_HSWIPE
		start(i, who, atk, 0.0, atk == Swarm.ATK_SWIPE and d > Swarm.G_CONTACT_R + 2.0)
		sw.cd[i] = Swarm.SLAM_CD if atk == Swarm.ATK_SLAM else (Swarm.HSWIPE_CD if atk == Swarm.ATK_HSWIPE else Swarm.SWIPE_CD)
		return true
	if sw._t < float(_bound.get(i, 0.0)) or absf(up) > RISE or sw.nav.a_up[i].y < 0.9 or randf() >= dt * Swarm.G_DASH_RATE:
		return false
	var agl := _agl(who)
	var atk := -1
	if Swarm._pounceable(who):
		if d > Swarm.G_POUNCE_MIN and d < Swarm.G_POUNCE_MAX and agl < Swarm.G_POUNCE_AGL and not _pounced_on(int(who.slot)):
			atk = Swarm.ATK_POUNCE
	elif d > Swarm.G_DASH_MIN and d < Swarm.G_DASH_MAX and agl < Swarm.G_LOW_AGL:
		atk = Swarm.ATK_DASH
	if atk < 0 or not sw._bites(i, who):
		return false
	_bound[i] = sw._t + Swarm.G_DASH_CD
	sw.cd[i] = Swarm.SWIPE_CD
	start(i, who, atk, 1.0 if atk == Swarm.ATK_POUNCE else 0.0)
	return true


static func _agl(who) -> float:
	var a = who.get("agl")
	return float(a) if a != null else 0.0


func start(i: int, who, atk: int, side := 0.0, mv := false) -> void:
	var s = Game.swarm
	if on.has(i) or s == null or s._swing_mesh == null:
		return
	var cl := sw.claws.lost(i)
	if side == 0.0:
		side = 1.0 if randf() < 0.5 else -1.0
		if cl == Swarm.CLAW_BIT_L or cl == Swarm.CLAW_BIT_R:
			side = 1.0 if cl == Swarm.CLAW_BIT_L else -1.0
	sw.claws.drop(i)
	var mat := Swarm.mat_copy(s._mats["grappler"])
	mat.set_shader_parameter("own_ground", 1.0)
	mat.set_shader_parameter("gait_on", 0.0)
	mat.set_shader_parameter("sweep_side", side)
	mat.set_shader_parameter("claw_lost", float(cl))
	var mi := MeshInstance3D.new()
	mi.mesh = s._swing_mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_instance_shader_parameter("solo_w", sw.ph[i])
	sw.add_child(mi)
	var sm: MeshInstance3D = null
	if atk != Swarm.ATK_SLAM and atk != Swarm.ATK_POUNCE:
		sm = MeshInstance3D.new()
		sm.mesh = s._smear_mesh()
		sm.material_override = s._smear_mat()
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sm.scale = Vector3(side, 1.0, 1.0)
		sm.visible = false
		mi.add_child(sm)
	var g := {"t": 0.0, "mi": mi, "smr": sm, "a": atk, "side": side, "p": who, "hit": false, "snd": 0, "miss": false, "mv": mv or atk == Swarm.ATK_DASH, "fwd": sw.nav.a_fwd[i]}
	if atk == Swarm.ATK_POUNCE:
		g["ph"] = "j"
		g["pt"] = 0.0
		g["jv"] = Vector3.ZERO
	elif atk == Swarm.ATK_DASH and who != null:
		var gap := Vector2(who.pos.x - sw.nav.a_pos[i].x, who.pos.z - sw.nav.a_pos[i].z).length() - (Swarm.G_STAND + 2.0)
		g["dv"] = clampf(gap / Swarm.G_DASH_T, 0.0, 120.0)
	on[i] = g
	_tell(i, atk * 2 + (1 if side > 0.0 else 0))
	_step(i, g, 0.0)
	mi.reset_physics_interpolation()


func _tell(i: int, code: int) -> void:
	if sw.authority and Net.online():
		Net.send_fx("hv", Vector3(HV_GSWING, i, code), Vector3.ZERO)


## A client: the host's word that one has begun, or where a pounce has got to.
func told(i: int, code: int) -> void:
	if sw.authority or i < 0 or i >= sw.n or sw.kind[i] != "grappler":
		return
	var atk := code >> 1
	if atk == ATK_END:
		_end(i)
	elif atk >= Swarm.ATK_P_WRESTLE:
		if on.has(i) and on[i].has("ph"):
			_phase(i, on[i], {Swarm.ATK_P_WRESTLE: "w", Swarm.ATK_P_THROWN: "b", Swarm.ATK_P_MISS: "m", Swarm.ATK_P_PINNED: "p"}.get(atk, "m"))
	elif sw.alive[i] != 0 and sw._stale[i] == 0 and sw.released[i] != 0:
		_end(i)  # (the last one's clock a moment behind the host's)
		start(i, null, atk, 1.0 if code & 1 else -1.0)


func _end(i: int) -> void:
	if on.has(i):
		(on[i]["mi"] as Node).queue_free()
		on.erase(i)


## (host) Parried, or a plate in its face (Swarm.parry_stun): its attack gone, reeling t s.
func stun(i: int, from: Vector3, t: float) -> void:
	if i < 0 or i >= sw.n or sw.alive[i] == 0:
		return
	if on.has(i):
		_end(i)
		_tell(i, ATK_END * 2)
	sw.cd[i] = maxf(sw.cd[i], t)
	_stun[i] = sw._t + t
	sw.nav.a_spd[i] = 0.0
	sw.claws.drop(i)
	var away := sw.nav.a_pos[i] - from
	away.y = 0.0
	if away.length_squared() > 0.01:
		sw.nav.slide(i, away.normalized() * 1.5)


# --- the pounce, from outside (Swarm.pounce_break, pounce_break_after, pouncer_on, pounce_push) ---

func _pounced_on(slot: int) -> bool:
	for i: int in on:
		if on[i].has("ph") and on[i]["p"] != null and is_instance_valid(on[i]["p"]) and int(on[i]["p"].slot) == slot:
			return true
	return false


## The one wrestling this slot's machine, -1 none.
func pouncer_on(slot: int) -> int:
	for i: int in on:
		if String(on[i].get("ph", "")) == "w" and on[i]["p"] != null and is_instance_valid(on[i]["p"]) and int(on[i]["p"].slot) == slot:
			return i
	return -1


func pounce_break(slot: int) -> void:
	var i := pouncer_on(slot)
	if i >= 0:
		on[i]["brk"] = true


func pounce_break_after(slot: int, t: float) -> void:
	var i := pouncer_on(slot)
	if i >= 0:
		on[i]["wb"] = t


## The nearest one's push on a machine at `at`, as [its way, how near], or [].
func push(at: Vector3, r: float) -> Array:
	var out := []
	for i: int in on:
		if on[i].has("ph"):
			var d := at - sw.nav.a_pos[i]
			d.y = 0.0
			if d.length() < r and d.length() > 0.1:
				r = d.length()
				out = [d.normalized(), r]
	return out


# --- each tick ---

func tick(dt: float) -> void:
	for i: int in on.keys():
		if not on.has(i):
			continue  # (ended by one before it in this same tick: a bash or a parry stuns every Grappler-class near. It crashed BLACK MARROW, NDIV-AN)
		var s: Dictionary = on[i]
		if sw.alive[i] == 0 or sw._stale[i] == 1 or sw.released[i] == 0:
			_end(i)
			continue
		_step(i, s, dt)


func _step(i: int, s: Dictionary, dt: float) -> void:
	s["t"] = float(s["t"]) + dt
	if s["p"] != null and not is_instance_valid(s["p"]):
		s["p"] = null
	if int(s["a"]) == Swarm.ATK_POUNCE:
		_pounce(i, s, dt)
		return
	if int(s["a"]) == Swarm.ATK_DASH:
		if float(s["t"]) < Swarm.G_DASH_T:
			_dash(i, s, dt)
			return
		s["a"] = Swarm.ATK_SWIPE  # (landed: straight on into a swipe, still coming)
		s["t"] = float(s["t"]) - Swarm.G_DASH_T
		s["snd"] = 0
	_swing(i, s, dt)


## It turns on its prey, no faster than w rad/s (its own heading kept: the nav would turn it to face at once).
func _track(i: int, s: Dictionary, w: float) -> void:
	var up := sw.nav.a_up[i]
	var f: Vector3 = s["fwd"]
	var to: Vector3 = (s["p"].pos as Vector3) - sw.nav.a_pos[i]
	to -= up * to.dot(up)
	if to.length_squared() > 1.0:
		s["fwd"] = f.rotated(up, clampf(f.signed_angle_to(to, up), -w, w)).normalized()


func _face(i: int, s: Dictionary) -> Vector3:
	if sw.authority:
		sw.nav.a_fwd[i] = s["fwd"]
	return sw.nav.a_fwd[i]


func _swing(i: int, s: Dictionary, dt: float) -> void:
	var nav := sw.nav
	var t: float = s["t"]
	var side: float = s["side"]
	var atk: int = s["a"]
	var slam := atk == Swarm.ATK_SLAM
	var high := atk == Swarm.ATK_HSWIPE
	var st := Swarm.swing_t(atk, bool(s["miss"]))
	var up := nav.a_up[i]
	var who = s["p"]
	var host: bool = sw.authority and who != null and dt > 0.0
	if host and t < (Swarm.SLAM_TRACK_END if slam else st.x):
		_track(i, s, (Swarm.SLAM_TRACK if slam else Swarm.SWIPE_TRACK) * dt)
	if host and not slam and not high and (s["mv"] or t < st.x + st.y) and up.y > 0.9:
		var to := Vector3(who.pos.x - nav.a_pos[i].x, 0.0, who.pos.z - nav.a_pos[i].z)
		var dl := to.length()
		if dl > Swarm.G_STAND:
			nav.slide(i, to / dl * minf((Swarm.G_SWIPE_V if s["mv"] else Swarm.SWIPE_STEP) * dt, dl - Swarm.G_STAND))
	var pos := nav.a_pos[i]
	var fwd := _face(i, s)
	var pinv := 0.0
	if slam and t >= st.x + st.y and not s["miss"]:
		if not s.has("pin"):
			s["pin"] = _downed_ahead(pos, fwd)
		if s["pin"]:
			var kp := clampf((t - st.x - st.y) / (st.z - st.x - st.y), 0.0, 1.0)
			pinv = smoothstep(0.0, 0.15, kp) * (1.0 - smoothstep(0.7, 1.0, kp))
	var pose := Swarm.swing_pose(atk, side, t, bool(s["miss"]), bool(s["mv"]), pinv)
	var mi: MeshInstance3D = s["mi"]
	var mat := mi.material_override as ShaderMaterial
	Swarm.apply_swing_pose(mat, side, pose)
	var jy := Swarm.HSWIPE_JUMP * sin(PI * Swarm._g_air(t, Swarm.HSWIPE_AIR)) if high else 0.0
	mat.set_shader_parameter("g_lift", 0.0 if Swarm._G_VAT else jy)
	var smr: MeshInstance3D = s["smr"]
	if smr != null:
		var k := (t - st.x + Swarm.SMEAR_LEAD) / (st.y + Swarm.SMEAR_LEAD)
		smr.visible = k >= 0.0 and t <= st.x + st.y + Swarm.SMEAR_FADE
		smr.position.y = Swarm.HSWIPE_SMEAR_UP + jy if high else 0.0
		if smr.visible:
			smr.set_instance_shader_parameter("smear_p", clampf(k * 1.1, 0.0, 1.0))
			smr.set_instance_shader_parameter("smear_a", clampf(1.0 - (t - st.x - st.y) / Swarm.SMEAR_FADE, 0.0, 1.0) * smoothstep(0.0, 0.25, k))
	var me = Game.player
	var hd: float = pos.distance_to(me.pos) if me != null else 0.0
	if int(s["snd"]) == 0:
		s["snd"] = 1
		if slam or high:
			Game.sfx.play("g_groan", 2.0 if slam else 0.0, 0.08, hd, 0.9 if slam else 1.1, 90.0)
		else:
			Game.sfx.play("g_groan", -3.0, 0.1, hd, 1.5, 70.0)
	elif int(s["snd"]) == 1 and t >= st.x:
		s["snd"] = 2
		Game.sfx.play("whoosh", 0.0 if slam else -2.0, 0.1, hd, 0.6 if slam else 0.8)
	elif int(s["snd"]) == 2 and t >= st.x + st.y * 0.75:
		s["snd"] = 3
		if slam:
			Game.sfx.play("g_slam", 4.0, 0.06, hd, 1.0, 120.0)
			if me != null and hd < 90.0:
				me.jolt.emit(clampf(1.4 - hd / 70.0, 0.2, 1.2))
	if high:
		_thud(s, t, Swarm.HSWIPE_AIR.y, hd)
	if sw.authority and not s["hit"] and t >= st.x + st.y * (0.7 if slam else 0.5):
		s["hit"] = true
		var landed: bool = who != null and who.alive and _land(i, who, side, atk, jy)
		if slam and not landed:
			s["miss"] = true
	_draw(i, mi, fwd, pose[4], fwd * pose[6] + up * pose[5])
	if t >= st.z:
		_end(i)


func _draw(i: int, mi: MeshInstance3D, fwd: Vector3, pitch: float, off: Vector3) -> void:
	var up := sw.nav.a_up[i]
	var x := up.cross(-fwd).normalized()
	mi.transform = Transform3D(Basis(x, up, x.cross(up).normalized()) * Basis(Vector3.RIGHT, pitch), sw.nav.a_pos[i] + off)


func _thud(s: Dictionary, t: float, down: float, hd: float) -> void:
	if t >= down and not s.has("landed"):
		s["landed"] = true
		Game.sfx.play("ground_hit", 0.0, 0.1, hd, 0.7, 90.0)


func _downed_ahead(pos: Vector3, fwd: Vector3) -> bool:
	for w in sw._mechs:
		if w.alive and w.get("downed") == true:
			var to: Vector3 = w.pos - pos
			if absf(to.y) < 12.0 and Vector2(to.x, to.z).length() < Swarm.SLAM_REACH + 4.0 and to.dot(fwd) > 0.0:
				return true
	return false


## The claw comes through (Swarm._do_swing's test): near enough, in front, not over it, no rock between. True: it landed.
func _land(i: int, who, side: float, atk: int, jy: float) -> bool:
	var slam := atk == Swarm.ATK_SLAM
	var cl := sw.claws.lost(i)
	if cl == 3 or (not slam and (cl & (Swarm.CLAW_BIT_R if side > 0.0 else Swarm.CLAW_BIT_L)) != 0):
		return false  # (shot off in the wind-up)
	var pos := sw.nav.a_pos[i]
	var fwd := sw.nav.a_fwd[i]
	var to := Vector3(who.pos.x - pos.x, 0.0, who.pos.z - pos.z)
	var dist := to.length()
	var lat := 0.0
	var v = who.get("vel")
	if v is Vector3 and dist > 0.5:
		var nn := to / dist
		var fv := Vector3(v.x, 0.0, v.z)
		lat = (fv - nn * nn.dot(fv)).length()
	var reach := Swarm.SLAM_REACH if slam else Swarm.SWIPE_REACH - Swarm.SWIPE_DODGE * lat
	var flat := Vector3(fwd.x, 0.0, fwd.z)
	var off := flat.angle_to(to) if dist > 0.5 and flat.length_squared() > 1e-4 else 0.0
	var up: float = who.pos.y - pos.y
	var top := Swarm.SLAM_AGL if slam else (Swarm.HSWIPE_REACH_AGL + jy if atk == Swarm.ATK_HSWIPE else Swarm.SWIPE_REACH_AGL)
	if dist >= reach or off >= (Swarm.SLAM_ARC if slam else Swarm.SWIPE_ARC) or up >= top or up < -22.0 or not sw._bites(i, who):
		return false
	if who != Game.player and Game.player != null:
		Game.sfx.play("g_slam_hit" if slam else "g_swipe_hit", 2.0 if slam else 0.0, 0.06, (who.pos as Vector3).distance_to(Game.player.pos), 1.0, 90.0)
	if slam:
		sw._blow(who, "slam", Swarm.CLAW_SLAM_K if cl != 0 else 1.0, "grappler_slam")
		return true
	var right := fwd.cross(Vector3.UP).normalized()
	var from: Vector3 = pos + right * side * 12.0 - (who.pos as Vector3)
	var y := float(who.yaw)
	var lx := from.x * cos(y) - from.z * sin(y)
	sw._blow(who, "swipe_r" if lx > 0.0 else "swipe_l", 1.0 if dist < reach * Swarm.SWIPE_GLANCE else Swarm.SWIPE_CLIP, "grappler")
	return true


func _dash(i: int, s: Dictionary, dt: float) -> void:
	var nav := sw.nav
	var t: float = s["t"]
	var who = s["p"]
	if sw.authority and who != null and dt > 0.0:
		_track(i, s, Swarm.G_DASH_TRACK * dt)
		var dl := Vector2(who.pos.x - nav.a_pos[i].x, who.pos.z - nav.a_pos[i].z).length()
		var k := smoothstep(0.1, 0.22, t) * (1.0 - smoothstep(0.42, Swarm.G_DASH_T, t))
		if dl > Swarm.G_STAND + 2.0:
			var f: Vector3 = s["fwd"]
			nav.slide(i, f * minf(float(s.get("dv", 0.0)) * 1.6 * k * dt, dl - Swarm.G_STAND - 2.0))
	var fwd := _face(i, s)
	var mi: MeshInstance3D = s["mi"]
	var mat := mi.material_override as ShaderMaterial
	var ja := Swarm._g_air(t, Swarm.G_DASH_AIR)
	mat.set_shader_parameter("g_swing", Vector4(float(Swarm._G_SWING[5]), clampf(t / Swarm.G_DASH_T, 0.0, 1.0), 0.0, 0.0))
	mat.set_shader_parameter("slam_tell", 0.0)
	mat.set_shader_parameter("g_lift", 0.0 if Swarm._G_VAT else Swarm.G_DASH_JUMP * sin(PI * ja))
	var hd: float = nav.a_pos[i].distance_to(Game.player.pos) if Game.player != null else 0.0
	if int(s["snd"]) == 0:
		s["snd"] = 1
		Game.sfx.play("g_groan", 0.0, 0.12, hd, 1.25, 90.0)
	_thud(s, t, Swarm.G_DASH_AIR.y, hd)
	_draw(i, mi, fwd, 0.0 if Swarm._G_VAT else Swarm.G_DASH_PITCH * sin(PI * ja), Vector3.ZERO)


func _phase(i: int, s: Dictionary, ph: String) -> void:
	if s["ph"] == ph:
		return
	s["ph"] = ph
	s["pt"] = 0.0
	s.erase("landed")
	_tell(i, int({"w": Swarm.ATK_P_WRESTLE, "b": Swarm.ATK_P_THROWN, "m": Swarm.ATK_P_MISS, "p": Swarm.ATK_P_PINNED}[ph]) * 2 + 1)
	var hd: float = sw.nav.a_pos[i].distance_to(Game.player.pos) if Game.player != null else 0.0
	match ph:
		"w":
			Game.sfx.play("g_swipe_hit", 2.0, 0.06, hd, 0.8, 90.0)
		"b":
			Game.sfx.play("g_groan", 0.0, 0.1, hd, 1.4, 90.0)
		"p":
			Game.sfx.play("g_slam", 2.0, 0.06, hd, 1.0, 120.0)
	LogBatch.out("TUN GPOUNCE #%d %s slot %d" % [i, {"w": "ON", "b": "THROWN OFF", "m": "MISSED", "p": "PINNED"}[ph], int(s["p"].slot) if s["p"] != null else -1])


## THE POUNCE (Swarm._do_pounce): the crouch, the bound, then on its prey (wrestling), thrown off, pinned it, or missed.
func _pounce(i: int, s: Dictionary, dt: float) -> void:
	var nav := sw.nav
	var t: float = s["t"]
	s["pt"] = float(s["pt"]) + dt
	var pt: float = s["pt"]
	var who = s["p"]
	var host: bool = sw.authority and dt > 0.0
	var pos := nav.a_pos[i]
	var to := Vector3(who.pos.x - pos.x, 0.0, who.pos.z - pos.z) if who != null else Vector3.ZERO
	var hd: float = pos.distance_to(Game.player.pos) if Game.player != null else 0.0
	var ci := -1
	var u := 0.0
	var lift := 0.0
	var pitch := 0.0
	match String(s["ph"]):
		"j":
			if host and who != null:
				_track(i, s, Swarm.G_DASH_TRACK * dt)
				if t >= Swarm.G_POUNCE_TELL:
					var v = who.get("vel")
					var fv := Vector3(v.x, 0.0, v.z) if v is Vector3 else Vector3.ZERO
					var rt := maxf(Swarm.G_POUNCE_T - t, 0.05)
					var dl := to.length()
					var aim := to + fv * rt * Swarm.G_POUNCE_LEAD
					var want := (aim - aim.normalized() * Swarm.G_WRESTLE_D) / rt if dl > Swarm.G_WRESTLE_D else Vector3.ZERO
					want = want.limit_length(Swarm.G_POUNCE_VMAX)
					var jv: Vector3 = s["jv"]
					if not s.has("sprung"):
						s["sprung"] = true
						jv = want
						Game.sfx.play("whoosh", 0.0, 0.1, hd, 0.6)
					else:
						jv = jv.move_toward(want, Swarm.G_POUNCE_STEER * dt)
					s["jv"] = jv
					if dl > Swarm.G_WRESTLE_D:
						nav.slide(i, jv * dt)  # (rock in the way: it comes down short)
			if host and t >= Swarm.G_POUNCE_T:
				var up: float = maxf(_agl(who), who.pos.y - nav.a_pos[i].y) if who != null else INF
				var catch: bool = who != null and who.alive and Swarm._pounceable(who) and to.length() < Swarm.G_POUNCE_CATCH and up < Swarm.G_POUNCE_AGL \
						and who.pos.y - nav.a_pos[i].y > -12.0 and sw.claws.lost(i) != 3 and sw._bites(i, who)
				_phase(i, s, "w" if catch else "m")
				if catch:
					s["wd"] = to.normalized() if to.length() > 0.5 else (s["fwd"] as Vector3)
					sw._blow(who, "pounce", 0.0, "grappler_pounce_on")
			elif not sw.authority and t > Swarm.G_POUNCE_T + 0.6:
				_phase(i, s, "m")  # (no word from the host)
			if int(s["snd"]) == 0:
				s["snd"] = 1
				Game.sfx.play("g_groan", 1.0, 0.1, hd, 1.1, 90.0)
			if Swarm._G_POUNCE >= 0:
				ci = Swarm._G_POUNCE
				u = clampf(t / Swarm.G_POUNCE_T, 0.0, 1.0)
			else:
				ci = Swarm._G_SWING[5]
				var ja := Swarm._g_air(t, Swarm.G_POUNCE_AIR)
				u = 0.24 if t < Swarm.G_POUNCE_TELL else lerpf(0.3, 0.75, ja)
				lift = Swarm.G_POUNCE_JUMP * sin(PI * 0.82 * ja)
				pitch = Swarm.G_DASH_PITCH * sin(PI * ja)
		"w":
			if host:
				if who == null or not who.alive or who.get("downed") == true or Swarm._on_foot(who):
					_phase(i, s, "p")  # (gone or down already: it lets go)
				else:
					if to.length() > 0.5:
						s["wd"] = to.normalized()
					var wd: Vector3 = s["wd"]
					s["fwd"] = wd
					nav.slide(i, Vector3(who.pos.x - pos.x, 0.0, who.pos.z - pos.z) - wd * Swarm.G_WRESTLE_D)
					if s.get("brk", false) or (s.has("wb") and pt >= float(s["wb"])) or sw.claws.lost(i) == 3:
						_phase(i, s, "b")
					elif pt >= Swarm.G_WRESTLE_T:
						_phase(i, s, "p")
						sw._blow(who, "pounce", 1.0, "grappler_pounce")
			if Swarm._G_WRESTLE >= 0:
				ci = Swarm._G_WRESTLE
				u = fposmod(pt, 1.0)
			else:
				ci = Swarm._G_SWING[6]
				u = 0.3 + 0.04 * sin(pt * TAU * 2.0)
		"b", "m":
			var thrown := String(s["ph"]) == "b"
			var dur := Swarm.G_THROWN_T if thrown else Swarm.G_POUNCE_MISS_T
			if host:
				if thrown:
					nav.slide(i, -(s.get("wd", s["fwd"]) as Vector3) * (2.0 * Swarm.G_THROWN_DIST / dur) * maxf(1.0 - pt / dur, 0.0) * dt)
				else:
					nav.slide(i, (s["jv"] as Vector3) * maxf(1.0 - pt / (dur * 0.6), 0.0) * 0.5 * dt)
			ci = Swarm._G_SWING[5]
			u = lerpf(0.62, 1.0, clampf(pt / dur, 0.0, 1.0))
			_thud(s, pt, 0.05, hd)
			if pt >= dur:
				sw.cd[i] = 0.8 if thrown else 0.4
				_end(i)
				return
		"p":
			ci = Swarm._G_WRESTLE if Swarm._G_WRESTLE >= 0 else Swarm._G_SWING[6]
			u = fposmod(pt, 1.0) if Swarm._G_WRESTLE >= 0 else 0.3
			if pt >= 0.45:
				sw.cd[i] = 0.3  # (on the machine it dragged down: the slam next)
				_end(i)
				return
	var mi: MeshInstance3D = s["mi"]
	var mat := mi.material_override as ShaderMaterial
	mat.set_shader_parameter("g_swing", Vector4(float(ci), u, 0.0, 0.0))
	mat.set_shader_parameter("slam_tell", 0.0)
	mat.set_shader_parameter("g_lift", lift)
	_draw(i, mi, _face(i, s), pitch, Vector3.ZERO)
