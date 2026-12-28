extends Node
## The AI wing inside a Hive, one forced case at a time (Hive review 2026-12-26): off a Destroyer-class's line, home by the passages, the
## blade on the tunnels' BETA, a mate gone to by the passages, a stuck one put back. HIVEWING lines, PASS / FAIL last. Headless:
##   godot --headless --audio-driver Dummy --path . res://tools/hive_wing_test.tscn -- --debug-scene=hive_voxel_fight

const CASES := ["charge", "blade", "home", "rescue", "stuck"]
var ci := -1
var t := 0.0
var st := ""
var w: Wingman
var p: PilotMech
var ids: Array = []
var k0 := 0
var at0 := Vector3.ZERO
var near0 := 0.0
var far := 0.0
var off := 0.0
var dir := Vector3.ZERO
var backs := 0
var fails := 0
var mate: Wingman
var line0 := Vector3.ZERO
var home0 := Vector3.ZERO
var got := ""


func _ready() -> void:
	process_physics_priority = -20
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var tr := get_tree()
	tr.root.add_child((get_script() as GDScript).new())
	tr.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _physics_process(dt: float) -> void:
	if get_tree().current_scene == self or Game.player == null or TunnelSwarm.live == null or st == "done":
		return
	t += dt
	var tun := TunnelSwarm.live
	p = Game.player
	for i in tun.n:  # (nobody else in it)
		if not i in ids and tun.alive[i] != 0 and tun.nav.a_mode[i] != TunnelNav.M_OFF:
			tun.nav.a_mode[i] = TunnelNav.M_OFF
			tun.released[i] = 0
	if st == "":
		if t < 4.0:
			return
		for x in Game.wing:
			if x is Wingman and w == null:
				w = x
			elif x is Wingman and mate == null:
				mate = x
		home0 = w.pos
		_next()
		return
	for x in Game.wing:
		if x is Wingman:
			x.propellant = 90.0
			x.hold_fire = x != w  # (or they shoot the blade's before it's out)
			x.parts = PilotMech.PART_MAX.duplicate()
	var sp = Terrain.interior
	match String(CASES[ci]):
		"charge":
			off = maxf(off - 24.0 * dt, 0.0)
			var i: int = ids[0]
			tun.nav.a_pos[i] = line0 + dir * off
			tun.nav.a_fwd[i] = -dir
			tun.nav.a_spd[i] = 24.0
			tun.nav.a_mode[i] = TunnelNav.M_FREE
			tun.hp[i] = 5000.0
			tun.cd[i] = 9.0
			tun._look[i] = tun._tick + 9  # (its blow is not this test's)
			var d := Vector3(w.pos.x - line0.x, 0, w.pos.z - line0.z)
			far = maxf(far, (d - dir * d.dot(dir)).length())
			if off <= 12.0:
				_row(far > 14.0 or (w.shield != null and w.shield.up), "%.0f m off its line, dashes %d, shield up %s" % [far, w.dz_dodges, w.shield != null and w.shield.up])
		"blade":
			w.melee.forced = true
			for i in ids:
				tun.nav.a_spd[i] = 0.0
				tun.cd[i] = 9.0
				tun.hp[i] = 1.0 if w.melee.act in ["slash", "lunge", "arc", "spin", "ground"] else 1.0e6  # (only a cut kills one)
			if tun.kills > k0 and int(w.melee.get("kills") if w.melee.get("kills") != null else 0) >= 0 and w.melee.drawn:
				_row(true, "%d cut down in %.1f s, the blade out" % [tun.kills - k0, t])
			elif t > 15.0:
				_row(false, "engaged %s, foe %s, blade %s, fight %s, panic %s, hold %s, post %s, mode %s, doctrine %s, slot %.0f m, seen %d of %d" % [w.melee.engaged, w.melee._foe_name(), w.melee.blade, w._fight, w.panic, WeaponsOrder.hold, w.story_post, w.get("order_mode"), w.get("doctrine"), w._tn_left, w.melee._tunnel_foes(w.pos).size(), ids.size()])
		"home":
			far = maxf(far, w.pos.distance_to(at0))
			if t > 20.0:
				_row(w.home_safe and w.tn_backs - backs < 3, "home %s, %.0f m of %.0f, into the rock %d times" % [w.home_safe, w.pos.distance_to(w._home_pt), near0, w.tn_backs - backs])
		"rescue":
			mate.pos = line0
			mate.vel = Vector3.ZERO
			w.rescue_role = "rescue"
			w.rescue_t = mate
			if w.pos.distance_to(mate.pos) < 70.0:
				_row(w.tn_backs - backs < 3, "at its side (%.0f m to go) in %.1f s" % [near0, t])
			elif t > 25.0:
				_row(false, "still %.0f m off of %.0f" % [w.pos.distance_to(mate.pos), near0])
		"stuck":
			if w._tn_tries == 0 and t < 24.0:
				w.pos = line0  # (held there, as if wedged)
				w.vel = Vector3.ZERO
			elif t >= 24.0 and w._tn_tries == 0 and got == "":
				_row(false, "never put back")
			else:
				got = "y"
				if w._tn_left < 80.0:
					_row(true, "put back, by its lead again at %.1f s" % t)
				elif t > 45.0:
					_row(false, "put back, still %.0f m short" % w._tn_left)


func _put(k: String, at: Vector3) -> int:
	var tun := TunnelSwarm.live
	for q in tun.n:
		if tun.kind[q] == k and not q in ids:
			tun._whole(q)
			tun.released[q] = 1
			tun._come_in(q)
			tun.nav.a_mode[q] = TunnelNav.M_FREE
			tun.nav.a_em[q] = 0.0
			tun.nav.a_up[q] = Vector3.UP
			tun.nav.a_pos[q] = Vector3(at.x, Terrain.interior.floor_at(at + Vector3(0, 4, 0)), at.z)
			ids.append(q)
			return q
	return -1


## The way from q with the most room.
func _open(q: Vector3) -> Vector3:
	var best := -1.0
	var o := Vector3.FORWARD
	for i in 16:
		var d := Vector3(sin(TAU * i / 16.0), 0, cos(TAU * i / 16.0))
		var r: Vector3 = Terrain.interior.ray(q + Vector3(0, 8, 0), q + Vector3(0, 8, 0) + d * 200.0)
		var l := 200.0 if not r.is_finite() else r.distance_to(q)
		if l > best:
			best = l
			o = d
	return o


## A place on the passages `run` m of way from the player.
func _down(run: float) -> Vector3:
	var nv := TunnelSwarm.live.nav
	var best := Vector3.INF
	var bd := INF
	for i in nv.vp.size():
		var way: PackedVector3Array = Terrain.interior.navmesh.path(p.pos, nv.vp[i])
		var l := 0.0
		for k in range(1, way.size()):
			l += way[k].distance_to(way[k - 1])
			if l >= run:
				return way[k]
	return best


func _next() -> void:
	ci += 1
	var tun := TunnelSwarm.live
	for i in ids:
		tun.nav.a_mode[i] = TunnelNav.M_OFF
		tun.released[i] = 0
	ids = []
	if ci >= CASES.size():
		st = "done"
		print("HIVEWING %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
		get_tree().quit()
		return
	st = "run"
	t = 0.0
	k0 = tun.kills
	at0 = w.pos
	far = 0.0
	backs = w.tn_backs
	match String(CASES[ci]):
		"charge":
			dir = _open(w.pos)
			line0 = w.pos
			off = 95.0
			_put("destroyer", w.pos + dir * off)
		"blade":
			w.pos = home0
			w.vel = Vector3.ZERO
			w._dz_dash = 0.0
			w.melee.blade = "sword"
			w.melee.modes = ["foot"]
			var o := _open(w.pos)
			for s in [22.0, 27.0, 32.0]:
				_put("tank", w.pos + o * s)
			w.ammo["rifle"] = [0, 0]
			w.ammo["cannon"] = [0, 0]
			w.spare_mags = [0, 0]
		"home":
			w.melee.forced = false
			w._home_pt = _down(420.0)
			near0 = w.pos.distance_to(w._home_pt)
			w._go_home("bingo")
		"rescue":
			w.going_home = false
			w.panic = ""
			line0 = _down(60.0)
			near0 = w.pos.distance_to(line0)
		"stuck":
			w.rescue_role = ""
			w.rescue_t = null
			w._tn_tries = 0
			line0 = _down(300.0)


func _row(ok: bool, note: String) -> void:
	fails += 0 if ok else 1
	print("HIVEWING %s %-7s %s" % ["ok " if ok else "BAD", CASES[ci], note])
	_next()
