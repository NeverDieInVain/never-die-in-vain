extends Node3D
## THE BIG BLOCKS COME APART (the Developer 2026-12-14, KUNIHARA: "add in destructability or damage modelling for them, but check its
## cheap"). On a map whose zone says "fell" the sturdy buildings (Props.sturdy) wear down and fall, where on every other they stand
## whatever they take (THE BIG ONES STAND, 2026-11-20: unchanged). Three steps, by how much of its toughness is gone:
##   wounds  up to WOUNDS holes blown in it where it's been hit, growing as it takes more. No mesh: each is a point and a radius in a
##           small texture, and the building shader draws the floors and rooms behind the wall on a hurt building's pixels only
##           (building.gdshaderinc `wounded`). Fires catch in the bigger ones, the soot goes up the wall over them.
##   its top gone (CUT_AT, a tall one's): the upper floors go over the way it was hit and fall in the street; it stands on, shorter (its
##           box too: rounds, bodies and the roof under a TSF's feet all read that), a broken rim round the floor it ends on now
##   down    it sinks on itself in a cloud of dust and leaves a low mound of rubble, not the houses' wreck stretched to its height
## The scars (BuildingScars: chips, scorches, smashed windows) are laid as ever, out of the wounds.
## Co-op: everyone wears a building by everyone's hits (the scars' events); the machine whose round it was says when its top goes and
## when it's down (Net's broken prop, as a house; its top: the code's "shatter"). What's left of the numbers drifts a little apart
## between machines, what stands does not.
## Cheap: nothing runs for a building nobody has touched; a wound is one texel and, at most once a frame, a 24 KB upload; the pieces
## are in MultiMeshes made at the load.

const TOUGH := 2.0  # x a sturdy building's own hp (Props.add_building): a 100 m slab 15 s of both 36 mm rifles, the tallest tower 36 s
const WOUNDS := 4
const SLOTS := 256  # (a hurt building's column in the texture; 0: none)
const VOL := 3.5  # m3 of building blown out per point of damage
const LIGHT := 28.0  # rifle rounds' damage added up before they open anything
const HEAVY := 16.0  # a round's damage that does at once (a 120 mm's)
const R_MAX := 14.0
const CUT_AT := 0.45  # what's left of it when its top goes
const CUT_H := 44.0  # m: only a building this tall has a top to lose
const CROWNS := 32
const MOUNDS := 64
const TOPS := 4  # (falling at once, of each kind)
const FIRES := 24  # (the oldest let go past that)
const TONGUES := 3  # (flames a fire)
const BURNS_AT := 4.2  # m: a hole this big catches
const SMOKE := 2.2  # s between a fire's smoke puffs
const SMOKE_SEEN := 2500.0
const FLAME := preload("res://shaders/building_fire.gdshader")  # (EvacPressure's: one draw for every fire)

var props: Node  # (Props)
var whole := {}  # building id -> its toughness when whole
var _w := {}  # building id -> [[middle (its own frame, m), volume, its fire's slot (-1 none yet, -2 burnt out), the wall's outward normal], ...]
var _slot := {}  # building id -> its column
var _free: Array[int] = []
var _pend := {}  # building id -> [damage, point]: the light rounds not yet a wound
var _cut := {}  # building id -> its crown's instance
var _xf := {}  # building id -> where it stands now, once its top's gone (a MultiMesh gives back what it last drew, not what it was last told)
var _cu := {}  # building id -> its custom data, its slot in it
var _img: Image
var _tex: ImageTexture
var _dirty := false
var _crown: MultiMesh
var _mound: MultiMesh
var _crown_n := 0
var _mound_n := 0
var _flames: MultiMesh
var _fires: Array = []  # fire slot -> its wound (_w's entry), null none
var _fire_at := PackedVector3Array()  # fire slot -> where its smoke comes off
var _fire_n := 0
var _burning := 0
var _smoke_t := 0.0
var _top_mm := {}  # kind -> the falling tops' MultiMesh
var _tops: Array = []  # [kind, instance, t, transform, way, half depth that way, height, v, ground y, colour]
var _falls: Array = []  # [id, t, how long, transform, axis, lean, height, mound instance, mound transform, next puff]
var opened := 0  # (tests)
var usec := 0  # (tests: --prof)


func _init(p: Node) -> void:
	props = p
	name = "BuildingWounds"


## Once every building is in (Props._breakage): the tough ones made tougher, everything that will be drawn made now.
func setup(mat: ShaderMaterial) -> void:
	for id in props.sturdy:
		if props.broken[id] == 0:
			props.prop_hp[id] *= TOUGH
			whole[id] = props.prop_hp[id]
	for k in range(SLOTS - 1, 0, -1):
		_free.append(k)
	_img = Image.create_empty(SLOTS, WOUNDS + 1, false, Image.FORMAT_RGBAF)
	_tex = ImageTexture.create_from_image(_img)
	mat.set_shader_parameter("wounds", _tex)
	_crown = _multi(_crown_mesh(), CROWNS, mat)
	_mound = _multi(_mound_mesh(), MOUNDS, mat)
	for kind in [Props.KIND_FLATS, Props.KIND_GLASS]:
		_top_mm[kind] = _multi(props._building_mesh(kind, false), TOPS, mat)
	var fm := ShaderMaterial.new()
	fm.shader = FLAME
	_flames = _multi(_flame_mesh(), FIRES * TONGUES, fm)
	_fires.resize(FIRES)
	_fire_at.resize(FIRES)
	# (a MultiMesh made and left alone has no copy of itself here: the first question asked of it fetches the whole of it back from the
	# GPU, 5-30 ms, mid-fight. Asked now, in the load)
	var seen := {}
	for id in whole:
		for mi in [props._prop_mm[id], props._prop_far_mm[id]]:
			if mi >= 0 and not seen.has(mi):
				seen[mi] = true
				(props._mms[mi] as MultiMesh).get_instance_transform(0)
				if props._mm_twin.has(mi):
					(props._mm_twin[mi] as MultiMesh).get_instance_transform(0)
	set_physics_process(false)
	if "--wounds-log" in OS.get_cmdline_user_args():  # (tests: how a fight treats the town)
		var t := Timer.new()
		t.wait_time = 10.0
		t.autostart = true
		t.timeout.connect(_tally)
		add_child(t)


func _tally() -> void:
	var low := 0
	var worst := 1.0
	for id in whole:
		var k := float(props.prop_hp[id]) / float(whole[id])
		worst = minf(worst, k)
		if k < 0.9:
			low += 1
	LogBatch.out("WOUNDS TALLY: %d big buildings stand, %d hurt, %d of them under 90%%, the worst %d%%, %d tops gone, %d down, %d fires, %d holes blown, %.2f ms in all" % [whole.size(), _slot.size(), low, roundi(worst * 100.0), _crown_n, _mound_n - _crown_n, _burning, opened, usec / 1000.0])


func _multi(mesh: Mesh, n: int, mat: Material) -> MultiMesh:
	var m := MultiMesh.new()
	m.transform_format = MultiMesh.TRANSFORM_3D
	m.use_custom_data = true
	m.mesh = mesh
	m.instance_count = n
	for i in n:
		m.set_instance_transform(i, props._hidden)  # (written once before it's drawn: see Props.commit_buildings)
	m.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-40000, -2000, -40000), Vector3(80000, 6000, 80000))
	add_child(mi)
	return m


## `dmg` into building id going `dir`, at `at` (a round's point) or from a blast at `by`. True if that brought it down.
func hurt(id: int, dmg: float, dir: Vector3, at: Vector3, by: Vector3) -> bool:
	var t0 := Time.get_ticks_usec()
	props.prop_hp[id] -= dmg
	var p := at if at.is_finite() else by
	if p.is_finite() and dmg > 0.0:
		_wear(id, p, dmg, dir)
	var fl := Vector3(dir.x, 0, dir.z)
	var down := false
	if props.prop_hp[id] <= 0.0:
		down = props.break_prop(id, fl, 20.0)
		if down:
			Net.send_prop_break(Props.net_code(id, fl))
	elif props.prop_hp[id] < float(whole[id]) * CUT_AT and cut(id, fl):
		Net.send_prop_break(Props.net_code(id, fl, true))
	usec += Time.get_ticks_usec() - t0
	return down


## Another machine's hit (BuildingScars.remote): worn here too, never felled here.
func remote(id: int, dmg: float, dir: Vector3, at: Vector3) -> void:
	if not whole.has(id):
		return
	props.prop_hp[id] = maxf(props.prop_hp[id] - dmg, 1.0)
	_wear(id, at, dmg, dir)


## Is p (world) in one of building id's wounds? (No scar is laid on a wall that isn't there.)
func inside(id: int, p: Vector3) -> bool:
	var l = _w.get(id)
	if l == null:
		return false
	var q := _local(id, p)
	for w in l:
		if q.distance_to(w[0]) < _r(id, w[1]) * 0.95:
			return true
	return false


func _r(id: int, v: float) -> float:
	var h: float = (props.tree_solids[id] as AABB).size.y
	return minf(pow(v * 0.2387, 1.0 / 3.0), minf(R_MAX, h * 0.36))


func _foot(id: int) -> Vector3:
	var c := (props.tree_solids[id] as AABB).get_center()
	return Vector3(c.x, (props.tree_solids[id] as AABB).position.y + 0.5, c.z)


func _local(id: int, p: Vector3) -> Vector3:
	var d := p - _foot(id)
	var a: float = props.prop_yaw[id]
	return Vector3(d.x * cos(a) - d.z * sin(a), d.y, d.x * sin(a) + d.z * cos(a))


func _world(id: int, q: Vector3) -> Vector3:
	return _foot(id) + Basis(Vector3.UP, props.prop_yaw[id]) * q


func _wear(id: int, p: Vector3, dmg: float, dir: Vector3) -> void:
	if dmg < HEAVY:
		var e = _pend.get(id)
		if e == null:
			_pend[id] = [dmg, p]
			return
		e[0] = float(e[0]) + dmg
		e[1] = p
		if float(e[0]) < LIGHT:
			return
		dmg = e[0]
		_pend.erase(id)
	_open(id, p, dmg, dir)


## A wound opened, or the one there made bigger.
func _open(id: int, p: Vector3, dmg: float, dir: Vector3) -> void:
	if not _slot.has(id):
		if _free.is_empty():
			return
		_take_slot(id)
	var f: Array = props.scars._face(id, p) if props.scars != null else []
	if f.is_empty():
		return
	var q := _local(id, f[0])
	var l: Array = _w.get(id, [])
	_w[id] = l
	var near := -1
	var nd := INF
	for k in l.size():
		var d := q.distance_to(l[k][0]) - _r(id, l[k][1])
		if d < nd:
			nd = d
			near = k
	var v := minf(dmg, 1200.0) * VOL
	if near < 0 or (nd > 3.5 and l.size() < WOUNDS):
		near = l.size()
		l.append([q, v, -1, f[1]])
	else:
		var w: Array = l[near]
		w[0] = (w[0] as Vector3).lerp(q, clampf(v / (float(w[1]) + v), 0.0, 0.5))
		w[1] = float(w[1]) + v
	var wd: Array = l[near]
	var r := _r(id, wd[1])
	opened += 1
	_img.set_pixel(int(_slot[id]), near, Color(wd[0].x, wd[0].y, wd[0].z, r))
	_dirty = true
	set_process(true)
	var at := _world(id, wd[0])
	if props.scars != null:
		props.scars.clear_in(id, at, r * 0.95)
	var n: Vector3 = f[1]
	if int(wd[2]) == -1 and r > BURNS_AT:
		_light(wd)
	if int(wd[2]) >= 0:
		_flame_put(id, wd, r)
	# what's blown out of it
	var far := Game.player == null or (Game.player.pos as Vector3).distance_squared_to(at) > 1200.0 * 1200.0
	var col := Color(0.55, 0.53, 0.5)
	for k in (2 if far else 5):
		props._spawn(props._splinter_pool, at + Vector3(randf_range(-r, r), randf_range(-r, r), randf_range(-r, r)) * 0.4, n * randf_range(3.0, 12.0) + Vector3(randf_range(-4, 4), randf_range(0, 7), randf_range(-4, 4)),
			randf_range(1.6, 3.0), randf_range(0.8, 2.4), col * randf_range(0.6, 1.1))
	if not far:
		props._spawn(props._puff_pool, at + n * 2.0, n * 5.0 + Vector3(0, 1.0, 0), randf_range(1.4, 2.2), clampf(r * 1.4, 4.0, 11.0), Color(0.55, 0.52, 0.47, 0.6))


# --- Its fires (EvacPressure's flames, standing in the mouth of the hole; Bombing's pooled smoke off them) -----------------------------

func _light(w: Array) -> void:
	var i := _fire_n % FIRES
	_fire_n += 1
	if _fires[i] != null:
		_fires[i][2] = -2
	else:
		_burning += 1
	_fires[i] = w
	w[2] = i
	_flames.visible_instance_count = mini(_fire_n, FIRES) * TONGUES


## A fire set in its hole, as big as the hole is now.
func _flame_put(id: int, w: Array, r: float) -> void:
	var i := int(w[2])
	var at := _world(id, w[0])
	var n: Vector3 = w[3]
	var t := n.cross(Vector3.UP).normalized() if absf(n.y) < 0.9 else Vector3.RIGHT
	var y := maxf(at.y - r * 0.75, _foot(id).y)
	_fire_at[i] = Vector3(at.x, at.y + r * 0.6, at.z) + n * 3.0
	for k in TONGUES:
		var h := clampf(r * [1.45, 0.95, 0.75][k], 4.5, 15.0)
		var q := _local(id, at + t * r * [-0.12, 0.45, -0.6][k])
		if absf(_local(id, _foot(id) + n).x) > 0.7:  # (on the wall, not out past the end of it)
			var hz := maxf(float(props.prop_hz[id]) - h * 0.3, 0.0)
			q.z = clampf(q.z, -hz, hz)
		else:
			var hx := maxf(float(props.prop_hx[id]) - h * 0.3, 0.0)
			q.x = clampf(q.x, -hx, hx)
		var p := _world(id, q) + n * 0.7
		p.y = y + r * 0.14 * k
		_flames.set_instance_transform(i * TONGUES + k, Transform3D(Basis(t * h * 0.95, Vector3.UP * h, n * h * 0.8), p))
		_flames.set_instance_custom_data(i * TONGUES + k, Color(fposmod(i * 0.37 + k * 0.53, 1.0), 0.95, fposmod(i * 0.61 + k * 0.3, 0.6), 0.0))


func _douse(w: Array) -> void:
	var i := int(w[2])
	if i < 0:
		return
	w[2] = -2
	_fires[i] = null
	_burning -= 1
	for k in TONGUES:
		_flames.set_instance_transform(i * TONGUES + k, props._hidden)


func _burn(dt: float) -> void:
	_smoke_t -= dt
	if _smoke_t > 0.0:
		return
	_smoke_t = SMOKE / _burning  # (one puff a step, round them all)
	var i := randi() % FIRES
	while _fires[i] == null:
		i = (i + 1) % FIRES
	if Game.bombing != null and Game.player != null and (Game.player.pos as Vector3).distance_squared_to(_fire_at[i]) < SMOKE_SEEN * SMOKE_SEEN:
		Game.bombing.smoke_puff(_fire_at[i] + Vector3(randf_range(-2, 2), randf_range(0, 3), randf_range(-2, 2)), randf_range(0.35, 0.6))


## Building id's column, marked over its wall colour in every tier's instance (building.gdshaderinc: r, g, b carry twice its fours of bits).
func _take_slot(id: int) -> void:
	var s: int = _free.pop_back()
	_slot[id] = s
	for k in WOUNDS:
		_img.set_pixel(s, k, Color(0, 0, 0, 0))
	var cu: Color = props.prop_cu(id)
	_storeys(id, floori(cu.a))
	_cu[id] = Color(cu.r + 2.0 * (s & 15), cu.g + 2.0 * ((s >> 4) & 15), cu.b, cu.a)
	props._ruin_tint(id, _cu[id])
	if props.skyline.has(id):props.skyline[id].mark(s)


## Row 4: where its floors are (the same sums as the shader's windows), and which way it faces.
func _storeys(id: int, style: int) -> void:
	var h: float = ((props.tree_solids[id] as AABB).size.y - 0.5) * 14.4 / 15.0 - 0.3
	var lob: float = [0.0, 4.2, 4.2, 4.2, 5.2][style]
	var sh: float = [2.85, 3.7, 3.3, 3.8, 3.9][style]
	sh = (h - lob) / maxf(1.0, floorf((h - lob) / sh))
	var a: float = props.prop_yaw[id]
	_img.set_pixel(int(_slot[id]), WOUNDS, Color(0.3 + lob, -sh if _cut.has(id) else sh, cos(a), sin(a)))


## A building's wall colour without its slot (Props lays a wreck in it).
static func plain(cu: Color) -> Color:
	return Color(fposmod(cu.r, 2.0), fposmod(cu.g, 2.0), fposmod(cu.b, 2.0), cu.a)


# --- Its top goes ------------------------------------------------------------------------------------------------------------------

## The upper floors of building id go over the way of dir. False: it has none to lose, or they're gone already.
func cut(id: int, dir: Vector3) -> bool:
	var box: AABB = props.tree_solids[id]
	if _cut.has(id) or not whole.has(id) or props.broken[id] != 0 or box.size.y < CUT_H or not _top_mm.has(int(props.prop_kind[id])):
		return false
	if not _slot.has(id):
		if _free.is_empty():
			return false
		_take_slot(id)
	if JoinRun.host_live != null:
		JoinRun.host_live.cut(id, dir)  # (for a pilot who joins later)
	# (which way, as the network carries it; how much of it, from its id: the same on every machine)
	var qa := float(posmod(roundi(atan2(dir.x, dir.z) / TAU * 64.0), 64)) / 64.0 * TAU
	dir = Vector3(sin(qa), 0.0, cos(qa))
	var keep := lerpf(0.52, 0.7, Props._col_hash(id)[0])
	var tower = props.skyline.get(id)
	var xf: Transform3D = tower.initial if tower!=null else props.prop_xf(id)
	var cu: Color = _cu[id]
	var sz := xf.basis.get_scale()
	var h := sz.y * 15.0
	var h1 := h * keep
	var low := Transform3D(Basis(xf.basis.x, xf.basis.y * keep, xf.basis.z), xf.origin)
	if tower!=null:tower.split_at(h1)
	else:props._bld_xf(id, low)
	_xf[id] = low
	if tower==null and props._prop_far_mm[id] >= 0:
		var fx: Transform3D = props.prop_far_xf(id)
		props._far_xf(id, Transform3D(Basis(fx.basis.x, fx.basis.y * keep, fx.basis.z), fx.origin))
	box.size.y = 0.5 + h1
	props.tree_solids[id] = box
	_cut[id] = _crown_n % CROWNS
	_crown_n += 1
	_crown.visible_instance_count = mini(_crown_n, CROWNS)
	var rim := Transform3D(xf.basis * Basis.from_scale(Vector3(1.0, 1.0 / sz.y, 1.0)), xf.origin + Vector3(0, h1 * 14.4 / 15.0, 0))
	_crown.set_instance_transform(_cut[id], props._hidden if tower!=null else rim)
	var rc := _rubble_col(plain(cu))
	_crown.set_instance_custom_data(_cut[id], rc)
	# its wounds up there go with it: the rest keep to what stands
	for w in _w.get(id, []):
		w[0].y = minf(w[0].y, h1 * 0.96 - 1.0)
		if int(w[2]) >= 0:
			_flame_put(id, w, _r(id, w[1]))
	_storeys(id, floori(cu.a))
	_pixels(id)
	if props.scars != null:
		props.scars.clear_in(id, xf.origin + Vector3(0, h1 + 500.0, 0), 500.0)  # (every scar and fire over the break)
	# the top itself, over the edge
	var kind := int(props.prop_kind[id])
	var tm: MultiMesh = _top_mm[kind]
	var ti := _tops.size()
	var used: Array = []
	for t in _tops:
		if int(t[0]) == kind:
			used.append(int(t[1]))
	ti = 0
	while used.has(ti):
		ti += 1
	var hx: float = props.prop_hx[id]
	var hz: float = props.prop_hz[id]
	var reach := absf(dir.dot(xf.basis.x.normalized())) * hx + absf(dir.dot(xf.basis.z.normalized())) * hz
	var up := xf.origin + Vector3(0, h1 if tower!=null else h1 * 14.4 / 15.0, 0)
	if ti < TOPS:
		var txf := Transform3D(Basis(xf.basis.x, xf.basis.y * (1.0 - keep), xf.basis.z), up)
		tm.visible_instance_count = TOPS
		tm.set_instance_transform(ti, props._hidden if tower!=null else txf)
		tm.set_instance_custom_data(ti, Color(cu.r, cu.g, cu.b, cu.a + (0.5 if fposmod(cu.a, 1.0) < 0.5 else 0.0)))  # (darker: in its own dust)
		tm.reset_instance_physics_interpolation(ti)
		_tops.append([kind, ti, 0.0, txf, dir, reach, h - h1, Vector3.ZERO, Terrain.height(up.x + dir.x * reach * 1.6, up.z + dir.z * reach * 1.6), plain(cu), 0.0, id])
		set_physics_process(true)
	elif tower!=null:tower.lose_top()
	var fx_k := _dust(up, reach, 8)
	if fx_k > 0.0 and Game.sfx and Game.player:
		var d := (Game.player.pos as Vector3).distance_to(up)
		Game.sfx.play("tree_crash", 2.0, 0.08, d, 0.62)
		if Game.sfx.has("expl_debris"):
			Game.sfx.play("expl_debris", 0.0, 0.1, d, 0.7)
	LogBatch.out("WOUNDS #%d loses its top: %.0f m to %.0f" % [id, h, h1])
	return true


func _pixels(id: int) -> void:
	var l: Array = _w.get(id, [])
	for k in l.size():
		_img.set_pixel(int(_slot[id]), k, Color(l[k][0].x, l[k][0].y, l[k][0].z, _r(id, l[k][1])))
	_dirty = true
	set_process(true)


static func _rubble_col(cu: Color) -> Color:
	var g := cu.r * 0.3 + cu.g * 0.55 + cu.b * 0.15
	var c := Color(g, g, g).lerp(cu, 0.35).lerp(Color(0.44, 0.42, 0.385), 0.65)
	var roof := fposmod(cu.a, 1.0)
	return Color(c.r, c.g, c.b, (roof if roof < 0.5 else roof - 0.5) + 5.0)  # (5: the shader's rubble)


# --- Down --------------------------------------------------------------------------------------------------------------------------

## Building id comes down (Props._collapse): on itself, into its own dust.
func fell(id: int, dir: Vector3) -> void:
	var xf: Transform3D = _xf[id] if _xf.has(id) else (props.skyline[id].initial if props.skyline.has(id) else props.prop_xf(id))
	var cu := plain(_cu[id] if _cu.has(id) else props.prop_cu(id))
	var h: float = xf.basis.get_scale().y * 15.0
	var rnd := Props._col_hash(id)
	var dur := clampf(1.3 * sqrt(2.0 * h / 9.8), 2.0, 5.5) * lerpf(0.9, 1.12, rnd[1])
	if props._prop_far_mm[id] >= 0:
		(props._mms[props._prop_far_mm[id]] as MultiMesh).set_instance_transform(props._prop_far_inst[id], props._hidden)
	var mi := _lay_mound(xf, _rubble_col(cu), 1.14, 3.5 + 0.075 * h, rnd)
	_falls.append([id, 0.0, dur, xf, Vector3.UP.cross(dir).normalized(), deg_to_rad(lerpf(4.0, 11.0, rnd[2])), h, mi[0], mi[1], 0.0])
	set_physics_process(true)
	_pend.erase(id)
	whole.erase(id)
	for w in _w.get(id, []):
		_douse(w)
	var d := (Game.player.pos as Vector3).distance_to(xf.origin) if Game.player else INF
	if Game.sfx and d < 2500.0:
		Game.sfx.play("tree_crash", 4.0, 0.06, d, 0.55)
		if Game.sfx.has("expl_debris"):
			Game.sfx.play("expl_debris", 3.0, 0.08, d, 0.6)
		if Game.sfx.has("wall_breach"):
			Game.sfx.play("wall_breach", -2.0, 0.08, d, 0.85)
	LogBatch.out("WOUNDS #%d down: %.0f m, %.1f s" % [id, h, dur])


## A mound of rubble over the footprint of xf (a building's transform), `spread` x as wide, `high` m: [instance, transform].
func _lay_mound(xf: Transform3D, col: Color, spread: float, high: float, rnd: PackedFloat32Array) -> Array:
	var i := _mound_n % MOUNDS
	_mound_n += 1
	_mound.visible_instance_count = mini(_mound_n, MOUNDS)
	var b := xf.basis
	var fx := -1.0 if rnd[2] < 0.5 else 1.0
	var fz := -1.0 if rnd[3] < 0.5 else 1.0
	var m := Transform3D(Basis(b.x * spread * fx, Vector3.UP * high, b.z * spread * fz), xf.origin - Vector3(0, 0.2, 0))
	_mound.set_instance_transform(i, Transform3D(m.basis * Basis.from_scale(Vector3(1, 0.05, 1)), m.origin))
	_mound.set_instance_custom_data(i, col)
	_mound.reset_instance_physics_interpolation(i)
	return [i, m]


## Dust round `at`, n puffs w m about: how much of it was worth drawing (0 too far off).
func _dust(at: Vector3, w: float, n: int) -> float:
	var d := (Game.player.pos as Vector3).distance_to(at) if Game.player else INF
	var k := 1.0 if d < 900.0 else (0.5 if d < 2000.0 else 0.0)
	for i in roundi(n * k * props._fx_k):
		var a := randf() * TAU
		var o := Vector3(cos(a), 0, sin(a))
		props._spawn(props._puff_pool, at + o * w * randf_range(0.5, 1.0) + Vector3(0, randf_range(0.0, 4.0), 0), o * randf_range(6.0, 16.0) + Vector3(0, randf_range(1.0, 5.0), 0),
			randf_range(2.8, 4.4), randf_range(15.0, 25.0), Color(0.52, 0.49, 0.44, 0.9) * randf_range(0.86, 1.04))
	return k


func _process(dt: float) -> void:
	if _dirty:
		_dirty = false
		_tex.update(_img)
	if _burning > 0:
		_burn(dt)
	else:
		set_process(false)


func _physics_process(dt: float) -> void:
	var i := _falls.size() - 1
	while i >= 0:
		var f: Array = _falls[i]
		f[1] = float(f[1]) + dt
		var u := minf(float(f[1]) / float(f[2]), 1.0)
		var xf: Transform3D = f[3]
		var id: int = f[0]
		var h: float = f[6]
		var mxf: Transform3D = f[8]
		_mound.set_instance_transform(f[7], Transform3D(mxf.basis * Basis.from_scale(Vector3(1, clampf(u * 1.4, 0.05, 1.0), 1)), mxf.origin))
		if u >= 1.0:
			if props.skyline.has(id):props.skyline[id].finish()
			props._bld_xf(id, props._hidden)
			(props._mms[props._prop_mm[id]] as MultiMesh).reset_instance_physics_interpolation(props._prop_inst[id])
			if _slot.has(id):
				_free.append(int(_slot[id]))
				_slot.erase(id)
			_w.erase(id)
			_xf.erase(id)
			_cu.erase(id)
			_drop_crown(id)
			_dust(xf.origin, maxf(props.prop_hx[id], props.prop_hz[id]), 8)
			props._smoke.append([xf.origin + Vector3(0, 2.0, 0), 12.0, 0.2, 9.0, maxf(props.prop_hx[id], props.prop_hz[id]) * 0.8])
			_falls.remove_at(i)
			i -= 1
			continue
		# down it goes, the pace of a thing falling, a lean growing as its near side goes first
		var r := Basis(f[4], float(f[5]) * u * u)
		var sh := sin(float(f[1]) * 41.0) * 0.12 * (1.0 - u)
		var org := xf.origin + Vector3(sh, -h * 1.02 * u * u, sh * 0.7)
		if props.skyline.has(id):props.skyline[id].shift_base(r,org)
		else:props._bld_xf(id, Transform3D(r * xf.basis, org))
		if _cut.has(id) and not props.skyline.has(id):
			var ci: int = _cut[id]
			var up := Vector3(0, h * 14.4 / 15.0, 0)
			_crown.set_instance_transform(ci, Transform3D(r * xf.basis * Basis.from_scale(Vector3(1.0, 1.0 / xf.basis.get_scale().y, 1.0)), org + r * up))
		f[9] = float(f[9]) - dt
		if float(f[9]) <= 0.0:
			f[9] = 0.2
			_dust(xf.origin, maxf(props.prop_hx[id], props.prop_hz[id]) * 1.05, 5)
		i -= 1
	i = _tops.size() - 1
	while i >= 0:
		var t: Array = _tops[i]
		var tower = props.skyline.get(t[11])
		var tm: MultiMesh = _top_mm[int(t[0])]
		t[2] = float(t[2]) + dt
		var xf: Transform3D = t[3]
		var way: Vector3 = t[4]
		var axis := Vector3.UP.cross(way).normalized()
		var piv: Vector3 = xf.origin + way * float(t[5])
		var tt := float(t[2])
		const TIP := 1.9
		var r: Basis
		var org: Vector3
		if tt < TIP:  # over the edge
			var u := tt / TIP
			r = Basis(axis, deg_to_rad(52.0) * u * u)
			org = piv + r * (xf.origin - piv) - Vector3(0, 1.5 * u * u, 0)
		else:  # and down
			var s := tt - TIP
			r = Basis(axis, deg_to_rad(52.0 + 34.0 * s))
			org = piv + r * (xf.origin - piv) - Vector3(0, 1.5 + 6.0 * s + 4.9 * s * s, 0) + way * 9.0 * s
		var body := Transform3D(r * xf.basis, org)
		var mid := body * Vector3(0, 7.5, 0)
		if mid.y < float(t[8]) + 1.0 or tt > 9.0:
			if tower!=null:tower.lose_top()
			tm.set_instance_transform(int(t[1]), props._hidden)
			tm.reset_instance_physics_interpolation(int(t[1]))
			var g := Vector3(mid.x, Terrain.height(mid.x, mid.z), mid.z)
			var sc := xf.basis.get_scale()
			var foot := Transform3D(Basis(Vector3.UP, atan2(xf.basis.x.x, xf.basis.x.z) - PI * 0.5) * Basis.from_scale(Vector3(sc.x, 1.0, sc.z)), g)
			var rnd := PackedFloat32Array([randf(), randf(), randf(), randf()])
			var mi := _lay_mound(foot, _rubble_col(t[9]), 0.72, 2.6 + 0.12 * float(t[6]), rnd)
			_mound.set_instance_transform(mi[0], mi[1])
			_dust(g, float(t[5]), 16)
			props._smoke.append([g + Vector3(0, 2.0, 0), 9.0, 0.2, 8.0, float(t[5]) * 0.7])
			if Game.sfx and Game.player:
				Game.sfx.play("tree_crash", 3.0, 0.08, (Game.player.pos as Vector3).distance_to(g), 0.58)
			_tops.remove_at(i)
			if not _tops.any(func(o): return o[0] == t[0]):
				tm.visible_instance_count = 0
			i -= 1
			continue
		if tower!=null:tower.shift_top(r,org)
		else:tm.set_instance_transform(int(t[1]), body)
		t[10] = float(t[10]) - dt
		if float(t[10]) <= 0.0:
			t[10] = 0.3
			_dust(mid, float(t[5]) * 0.8, 2)
		i -= 1
	if _falls.is_empty() and _tops.is_empty():
		set_physics_process(false)


func _drop_crown(id: int) -> void:
	if _cut.has(id):
		_crown.set_instance_transform(int(_cut[id]), props._hidden)
		_crown.reset_instance_physics_interpolation(int(_cut[id]))
		_cut.erase(id)


# --- The pieces (the blocks' footprint, 34 x 14, stretched as they are; heights in metres) -------------------------------------------

## The broken rim of a building that's lost its top: jagged wall stumps, a few columns and slabs of the floor above, rubble.
func _crown_mesh() -> ArrayMesh:
	var st := _begin()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4171
	var w: Color = Props._W
	var runs := [[Vector2(-16.9, -6.95), Vector2(16.9, -6.95)], [Vector2(-16.9, -6.95), Vector2(-16.9, 6.95)], [Vector2(16.9, -6.95), Vector2(16.9, 6.95)], [Vector2(-16.9, 6.95), Vector2(16.9, 6.95)]]
	for k in 4:
		var a: Vector2 = runs[k][0]
		var b: Vector2 = runs[k][1]
		var n := 11 if k == 0 or k == 3 else 6
		var ha := rng.randf_range(1.0, 5.0)
		for s in n:
			var hb := clampf(ha + rng.randf_range(-2.6, 2.6), 0.5, 6.8)
			props._slab(st, a.lerp(b, float(s) / n), a.lerp(b, float(s + 1) / n), -0.6, ha, hb, 0.22, Props._shade(w, rng.randf_range(0.6, 0.95)))
			ha = hb if rng.randf() < 0.75 else rng.randf_range(0.5, 5.0)
	for x in [-11.0, -4.0, 3.5, 11.5]:
		for z in [-3.0, 2.6]:
			var hh := rng.randf_range(1.5, 5.5)
			props._box(st, AABB(Vector3(x - 0.22, -0.3, z - 0.12), Vector3(0.44, hh, 0.24)), Props._shade(Props._STONE, rng.randf_range(0.8, 1.1)))
	for k in 5:
		var x := rng.randf_range(-13.0, 13.0)
		var z := rng.randf_range(-4.5, 4.5)
		props._panel(st, Vector3(x, rng.randf_range(1.8, 3.8), z), Vector3(x + rng.randf_range(-4.0, 4.0), 0.1, z + rng.randf_range(-2.0, 2.0)), rng.randf_range(1.6, 3.2), 0.4, Props._shade(Props._STONE, rng.randf_range(0.7, 1.15)))
	_chunks(st, rng, 26, 15.5, 6.0, 0.2, 1.1)
	st.generate_normals()
	return st.commit()


## What's left of one that's down: a wide low heap (its height 1: scaled to it), slabs lying in it, a few stumps of its walls.
func _mound_mesh() -> ArrayMesh:
	var st := _begin()
	var rng := RandomNumberGenerator.new()
	rng.seed = 991
	var nx := 16
	var nz := 9
	var dust := [Color(0.30, 0.285, 0.265, 0.0), Color(0.25, 0.24, 0.225, 0.0), Color(0.36, 0.34, 0.315, 0.0), Color(0.19, 0.18, 0.172, 0.0)]
	var pts: Array = []
	for j in nz + 1:
		var row: Array = []
		for i in nx + 1:
			var u := float(i) / nx * 2.0 - 1.0
			var v := float(j) / nz * 2.0 - 1.0
			var e := clampf(maxf(absf(u), absf(v)) * 0.6 + sqrt(u * u + v * v) * 0.4, 0.0, 1.2)
			var edge := maxf(absf(u), absf(v)) > 0.99
			var y := (1.0 - smoothstep(0.1, 1.08, e)) * rng.randf_range(0.72, 1.0) if not edge else -0.12
			row.append(Vector3(u * 18.8 + rng.randf_range(-0.8, 0.8), y, v * 8.4 + rng.randf_range(-0.6, 0.6)))
		pts.append(row)
	for j in nz:
		for i in nx:
			var q := [pts[j][i], pts[j][i + 1], pts[j + 1][i + 1], pts[j + 1][i]]
			props._tri(st, q[0], q[1], q[2], Props._shade(dust[rng.randi() % 4], rng.randf_range(0.7, 1.05)), Vector3(0, -30, 0))
			props._tri(st, q[0], q[2], q[3], Props._shade(dust[rng.randi() % 4], rng.randf_range(0.7, 1.05)), Vector3(0, -30, 0))
	for k in 26:  # (its floors, broken up, lying every way)
		var x := rng.randf_range(-15.0, 15.0)
		var z := rng.randf_range(-6.0, 6.0)
		var up := 1.0 - 0.75 * maxf(absf(x) / 18.0, absf(z) / 8.0)
		props._panel(st, Vector3(x, up * rng.randf_range(0.8, 1.15), z), Vector3(x + rng.randf_range(-3.0, 3.0), up * rng.randf_range(0.2, 0.6), z + rng.randf_range(-1.3, 1.3)), rng.randf_range(0.8, 2.4), 0.045,
			Props._shade(dust[k % 3], rng.randf_range(0.8, 1.2)) if k % 4 != 0 else Props._shade(Props._W, rng.randf_range(0.55, 0.8)))
	for s in [[Vector2(-17.0, -7.0), Vector2(-9.0, -7.0), 0.75], [Vector2(17.0, -2.0), Vector2(17.0, 6.8), 0.9], [Vector2(2.0, 7.0), Vector2(9.5, 7.0), 0.5], [Vector2(-17.0, -7.0), Vector2(-17.0, -2.5), 0.85]]:
		var ha: float = s[2]
		for k in 9:
			var hb := clampf(ha + rng.randf_range(-0.35, 0.28), 0.1, 1.05)
			props._slab(st, (s[0] as Vector2).lerp(s[1], k / 9.0), (s[0] as Vector2).lerp(s[1], (k + 1) / 9.0), 0.0, ha, hb, 0.2, Props._shade(Props._W, rng.randf_range(0.5, 0.8)))
			ha = hb
	_chunks(st, rng, 110, 19.5, 8.8, 0.02, 0.16)
	st.generate_normals()
	return st.commit()


## Three upright 1 x 1 quads: along the wall, across it, and between. The root at 0.
func _flame_mesh() -> ArrayMesh:
	var st := _begin()
	for d in [Vector3(0.5, 0, 0), Vector3(0, 0, 0.5), Vector3(0.35, 0, 0.35)]:
		var v := [-d, d, d + Vector3.UP, -d + Vector3.UP]
		var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for j in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[j])
			st.add_vertex(v[j])
	return st.commit()


func _chunks(st: SurfaceTool, rng: RandomNumberGenerator, n: int, rx: float, rz: float, y: float, hy: float) -> void:
	for k in n:
		var p := Vector3(rng.randf_range(-rx, rx), y + rng.randf_range(0.0, hy), rng.randf_range(-rz, rz))
		props._box(st, AABB(p - Vector3(rng.randf_range(0.3, 1.0), hy * 0.4, rng.randf_range(0.2, 0.6)), Vector3(rng.randf_range(0.6, 2.2), hy * rng.randf_range(0.5, 1.2), rng.randf_range(0.4, 1.2))),
			Props._shade([Props._W, Props._STONE, Props._STONE][k % 3], rng.randf_range(0.5, 1.05)))


func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st
