class_name BuildingScars
extends Node3D
## THE SCARS ON THE BIG BUILDINGS (the Developer 2026-11-20: "some kind of visible damage system for larger buildings that dont
## get destroyed"; GPT's advice: pooled decal quads in MultiMeshes, damage tiers, fires, no per-building meshes or textures).
## The sturdy buildings (Props.sturdy: walls and roofs to a TSF, never brought down) take what's thrown at them on their faces:
##   a rifle round: now and then a cluster of chipped craters (never stacked: one within CRATER_MERGE m already, none)
##   a heavy round (120 mm, dmg HEAVY_DMG+): a blasted hole with a scorch round it, sometimes a crack web; by a corner, a
##   spalled-off corner; a shell's blast nearby (Props.splash): a scorch on the face it faces
## and, as a building's own tally of damage passes its tiers (TIER_DMG, more for a bigger block): its windows smashed round
## where it was hit, then burnt-out windows with soot streaks above and a fire in them (Bombing.burn_puff, the shared fire and
## smoke: FIRE_MAX burning at once, the oldest let go, none lit past FIRE_SEEN m from the player).
## One atlas (assets/props/building_scars.png, tools/style/key_decals.py), one material, CHUNKS MultiMeshes of CHUNK quads
## used round as a ring (the oldest scar goes first): a hit rewrites one chunk's buffer, never the lot. Cosmetic: laid from
## the rounds this machine traces against buildings (its own and, on the host, the AI's), and sent on to everyone else
## (send_hit / send_blast / remote, Net.EV_SCAR): the same marks in roughly the same places, not to the texel.

const CHUNK := 512
const CHUNKS := 6  # (3072 scars at once)
const CRATER_MERGE := 2.6  # m: a rifle hit this near a crater cluster already on the face makes no new one
const CRATER_CHANCE := 0.4  # of the rifle hits that would make one
const HEAVY_DMG := 8.0  # a round's damage from here up: a hole (the 120 mm's 20-60; the rifles' 0.6-1.5, the 57 mm's 4-12)
const TIER_DMG := [45.0, 160.0, 420.0]  # a standard block's tally for: windows smashed, burning, burning more (x its size)
const OFF := 0.12  # m off the wall (each scar a hair further than the last on that face: no fighting)
const FIRE_MAX := 20
const FIRE_SEEN := 2500.0
const FIRE_EVERY := 0.9  # s, round all the fires: one puff a step

enum { SC_SCORCH, SC_CRATERS, SC_HOLE, SC_CRACKS, SC_WINDOWS, SC_BURNT, SC_SPALL, SC_STREAK }

var props: Node  # (Props)
var _mms: Array[MultiMesh] = []
var _n := 0  # scars laid (the ring's next slot: _n % (CHUNK * CHUNKS))
var _owner := PackedInt32Array()  # slot -> building id (-1 free)
var _pos := PackedVector3Array()  # slot -> where (clear_in: asking the MultiMesh would wait on the render thread)
var _recent := {}  # building id -> [[point, kind], ...] its last few scars (the merge test)
var _acc := {}  # building id -> damage tally
var _tier := {}  # building id -> tiers passed
var _hits := {}  # building id -> [[point, normal], ...] its last heavy hits (where its windows go and its fires start)
var _layer := {}  # building id -> scars laid on it (each a hair further off the wall)
var _fires: Array = []  # [point, outward normal, size]
var _fire_t := 0.0
var _rng := RandomNumberGenerator.new()
var laid := 0  # (tests)


func _init(p: Node) -> void:
	props = p
	name = "BuildingScars"
	_rng.seed = 20261120
	_owner.resize(CHUNK * CHUNKS)
	_owner.fill(-1)
	_pos.resize(CHUNK * CHUNKS)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/building_scar.gdshader")
	mat.set_shader_parameter("atlas", load("res://assets/props/building_scars.png"))
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	for c in CHUNKS:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = quad
		mm.instance_count = CHUNK
		var buf := PackedFloat32Array()
		buf.resize(CHUNK * 16)  # (all hidden: zero scale, far below)
		for i in CHUNK:
			buf[i * 16 + 7] = -9999.0
		mm.buffer = buf
		mm.get_instance_transform(0)  # (its own copy of itself made here, in the load: the first scar fetched it back from the GPU, 26 ms mid-fight)
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(Vector3(-40000, -2000, -40000), Vector3(80000, 6000, 80000))
		add_child(mmi)
		_mms.append(mm)


## A round into sturdy building id at `at` (world), going `dir`, doing `dmg`: its scar, and the building's tally.
func hit(id: int, at: Vector3, dir: Vector3, dmg: float, tally := -1.0) -> void:
	var f := _face(id, at)
	if tally >= 0.0 and not f.is_empty():  # (a bundle of light rounds from another machine: one round's scar, all their tally)
		if not f[4] and _rng.randf() < CRATER_CHANCE * 2.0 and not _near(id, f[0], SC_CRATERS, CRATER_MERGE):
			_lay(id, f, SC_CRATERS, _rng.randf_range(2.2, 3.6), 1.0, true)
		_tally(id, tally, f)
		return
	if f.is_empty():
		return
	var heavy := dmg >= HEAVY_DMG
	if f[4]:  # (the roof: only a heavy round marks it)
		if heavy:
			_lay(id, f, SC_SCORCH, _rng.randf_range(6.0, 9.0), 0.85, true)
		_tally(id, dmg, f)
		return
	if heavy:
		_lay(id, f, SC_SCORCH, _rng.randf_range(7.0, 10.0), 0.8, true)
		var edge: float = f[3]  # (m from the face's nearer side edge)
		if props.wounds != null and props.wounds.whole.has(id):
			pass  # (THE BIG BLOCKS COME APART: the hole's a real one)
		elif edge < 2.5 and _rng.randf() < 0.7:
			_lay(id, f, SC_SPALL, _rng.randf_range(4.5, 6.5), 1.0, false, true)
		else:
			_lay(id, f, SC_HOLE, _rng.randf_range(3.5, 5.5), 1.0, true)
		if _rng.randf() < 0.3:
			_lay(id, f, SC_CRACKS, _rng.randf_range(7.0, 10.0), 0.9, true)
		var hl: Array = _hits.get(id, [])
		hl.append([f[0], f[1]])
		if hl.size() > 8:
			hl.pop_front()
		_hits[id] = hl
	elif dmg >= 2.5:  # (the 57 mm's and the like: a small scorch and pits)
		if not _near(id, f[0], SC_SCORCH, 3.0):
			_lay(id, f, SC_SCORCH, _rng.randf_range(3.5, 5.5), 0.75, true)
		if not _near(id, f[0], SC_CRATERS, CRATER_MERGE):
			_lay(id, f, SC_CRATERS, _rng.randf_range(2.5, 3.5), 1.0, true)
	elif _rng.randf() < CRATER_CHANCE and not _near(id, f[0], SC_CRATERS, CRATER_MERGE):
		_lay(id, f, SC_CRATERS, _rng.randf_range(2.2, 3.6), 1.0, true)
	_tally(id, dmg, f)


## A blast at `at` (r m) by sturdy building id: a scorch on the face it faces, and the tally.
func blast(id: int, at: Vector3, r: float, dmg: float) -> void:
	var f := _face(id, at)
	if f.is_empty():
		return
	var d := (at - (f[0] as Vector3)).length()
	if d > r:
		return
	var s := clampf(r * 0.9, 5.0, 16.0) * (1.0 - 0.4 * d / maxf(r, 1.0))
	if not _near(id, f[0], SC_SCORCH, s * 0.4):
		_lay(id, f, SC_SCORCH, s, 0.85, true)
	if r >= 8.0 and _rng.randf() < 0.5 and not f[4]:
		_lay(id, f, SC_CRACKS, s * 0.9, 0.8, true)
	_tally(id, dmg * 0.5, f)


## THE RUINED TOWNS (Props.commit_buildings, a city feature's "ruin" "scarred"): a big building still standing in a town
## wrecked long before the mission: shell holes and scorches on its faces, windows smashed, some burnt out with soot up the
## wall, all long cold (no fires, and its tally already past every tier: nothing more catches from these marks).
func ruin_marks(id: int, rng: RandomNumberGenerator) -> void:
	var box: AABB = props.tree_solids[id]
	var c := box.get_center()
	_tier[id] = TIER_DMG.size()
	var marks: Array = []
	for k in rng.randi_range(3, 7):
		var a := rng.randf() * TAU
		var at := Vector3(c.x + sin(a) * box.size.x, lerpf(box.position.y + 3.0, box.end.y - 1.5, rng.randf()), c.z + cos(a) * box.size.z)
		hit(id, at, Vector3.ZERO, rng.randf_range(20.0, 50.0))
		marks.append(at)
	for k in rng.randi_range(2, 5):
		var f := _face(id, marks[rng.randi() % marks.size()] + Vector3(rng.randf_range(-6, 6), rng.randf_range(-4, 4), rng.randf_range(-6, 6)))
		if f.is_empty() or f[4]:
			continue
		if rng.randf() < 0.55:
			_lay(id, f, SC_WINDOWS, rng.randf_range(4.5, 6.5), 1.0, false)
		else:
			_lay(id, f, SC_BURNT, rng.randf_range(3.8, 5.2), 1.0, false)
			var fu := _face(id, (f[0] as Vector3) + Vector3(0, 6.0, 0))
			if not fu.is_empty() and not fu[4]:
				fu[0] = (f[0] as Vector3) + Vector3(0, 6.5, 0)
				_lay(id, fu, SC_STREAK, rng.randf_range(7.0, 10.0), 0.85, false)


## Sturdy building id gone after all (Props._collapse): its scars and fires go with it.
func clear_building(id: int) -> void:
	for s in _owner.size():
		if _owner[s] == id:
			_owner[s] = -1
			(_mms[s / CHUNK] as MultiMesh).set_instance_transform(s % CHUNK, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -9999, 0)))
	_recent.erase(id)
	_hits.erase(id)
	var box: AABB = props.tree_solids[id]
	var grown := box.grow(3.0)
	_fires = _fires.filter(func(fe): return not grown.has_point(fe[0]))


## THE BIG BLOCKS COME APART (BuildingWounds): building id's scars and fires within r m of c gone: the wall they were on is.
func clear_in(id: int, c: Vector3, r: float) -> void:
	var s := _owner.find(id)
	while s >= 0:
		if _pos[s].distance_squared_to(c) < r * r:
			_owner[s] = -1
			(_mms[s / CHUNK] as MultiMesh).set_instance_transform(s % CHUNK, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -9999, 0)))
		s = _owner.find(id, s + 1)
	if r > 100.0:
		_fires = _fires.filter(func(fe): return (fe[0] as Vector3).distance_squared_to(c) > r * r)


## The face of building id nearest `at`: [point on it (at, put on the face), outward normal, along (the face's tangent, unit),
## m from its nearer side edge, roof?, half width, the face's bottom y, top y, which side edge is nearer (+1 / -1 along the
## tangent)], or [] if not a building.
func _face(id: int, at: Vector3) -> Array:
	var box: AABB = props.tree_solids[id]
	var hx: float = props.prop_hx[id]
	var hz: float = props.prop_hz[id]
	if hx <= 0.0:
		return []
	var b := Basis(Vector3.UP, props.prop_yaw[id])
	var c := Vector3(box.get_center().x, 0.0, box.get_center().z)
	var rel := b.inverse() * Vector3(at.x - c.x, 0.0, at.z - c.z)
	var y0 := box.position.y + 0.5
	var y1 := box.end.y
	if at.y > y1 - 0.8 and absf(rel.x) < hx - 0.5 and absf(rel.z) < hz - 0.5:
		return [Vector3(at.x, y1 + 0.08, at.z), Vector3.UP, b.x, 99.0, true, minf(hx, hz), y1, y1, 1.0]
	var n_l: Vector3
	var t_l: Vector3
	var along: float
	var hw: float
	var hn: float
	if absf(rel.x) / hx > absf(rel.z) / hz:
		n_l = Vector3(signf(rel.x), 0, 0)
		t_l = Vector3(0, 0, 1)
		along = rel.z
		hw = hz
		hn = hx
	else:
		n_l = Vector3(0, 0, signf(rel.z))
		t_l = Vector3(1, 0, 0)
		along = rel.x
		hw = hx
		hn = hz
	var n := b * n_l
	var t := b * t_l
	along = clampf(along, -hw, hw)
	var p := c + n * hn + t * along
	p.y = clampf(at.y, y0, y1)
	return [p, n, t, hw - absf(along), false, hw, y0, y1, 1.0 if along >= 0.0 else -1.0]


## Is there a scar of `kind` on building id within r m of p?
func _near(id: int, p: Vector3, kind: int, r: float) -> bool:
	for e in _recent.get(id, []):
		if int(e[1]) == kind and (e[0] as Vector3).distance_to(p) < r:
			return true
	return false


## Lay one scar on face f of building id: `kind` (SC_*), s m across, its opacity; turned a random way (spin), or upright;
## a spalled corner (corner) put at the face's nearer side edge, turned to break off it.
func _lay(id: int, f: Array, kind: int, s: float, alpha: float, spin: bool, corner := false) -> void:
	var p: Vector3 = f[0]
	if props.wounds != null and props.wounds.inside(id, p):
		return  # (no wall there: THE BIG BLOCKS COME APART)
	var n: Vector3 = f[1]
	var t: Vector3 = f[2]
	var roof: bool = f[4]
	var hw: float = f[5]
	var up := Vector3.UP if not roof else t.cross(n).normalized()
	var side := up.cross(n).normalized()
	var mirror := _rng.randf() < 0.5
	if not roof:
		# kept on the face: not past its sides, its foot or its top (less a little)
		var half := minf(s * 0.5, hw)
		var e: float = f[3]  # (m to the nearer side edge)
		if corner:
			var dir_edge: float = f[8]
			p += t * dir_edge * (e - s * 0.47)  # (flush to the edge: the break along it, nothing hanging in the air)
			mirror = dir_edge < 0.0
		elif e < half * 0.85:
			p -= t * float(f[8]) * (half * 0.85 - e)
		p.y = clampf(p.y, float(f[6]) + s * 0.4, float(f[7]) - s * 0.45)
	var b := Basis(side, up, n)
	if spin:
		b = b.rotated(n, _rng.randf_range(-PI, PI))
	elif not corner:
		b = b.rotated(n, _rng.randf_range(-0.04, 0.04))
	var layer: int = int(_layer.get(id, 0)) + 1
	_layer[id] = layer
	var o := n * (OFF + 0.006 * float(layer % 40))
	var xf := Transform3D(b.scaled(Vector3(s, s, 1.0)), p + o)
	var slot := _n % (CHUNK * CHUNKS)
	_n += 1
	var mm: MultiMesh = _mms[slot / CHUNK]
	var i := slot % CHUNK
	mm.visible_instance_count = maxi(mm.visible_instance_count, i + 1)
	mm.set_instance_transform(i, xf)
	var wc: Color = props.prop_col[id] if id < props.prop_col.size() else Color(0.7, 0.7, 0.68)
	var wall := float(roundi(wc.r * 255.0) * 65536 + roundi(wc.g * 255.0) * 256 + roundi(wc.b * 255.0))  # (the wall's colour, packed: the broken concrete takes it)
	mm.set_instance_custom_data(i, Color(float(kind), alpha * _rng.randf_range(0.85, 1.0), 1.0 if mirror else 0.0, wall))
	_owner[slot] = id
	_pos[slot] = p
	var rl: Array = _recent.get(id, [])
	rl.append([p, kind])
	if rl.size() > 40:
		rl.pop_front()
	_recent[id] = rl
	laid += 1


## Building id's tally: past a tier, its windows smashed, then burning.
func _tally(id: int, dmg: float, f: Array) -> void:
	var box: AABB = props.tree_solids[id]
	var k := clampf(sqrt(box.size.x * box.size.y * box.size.z / 7140.0), 1.0, 4.0)
	var acc: float = float(_acc.get(id, 0.0)) + dmg
	_acc[id] = acc
	var tier: int = _tier.get(id, 0)
	if tier >= TIER_DMG.size() or acc < float(TIER_DMG[tier]) * k:
		return
	_tier[id] = tier + 1
	if props.wounds != null and props.wounds.whole.has(id):
		return  # (its windows and fires are its wounds': BuildingWounds)
	var spots: Array = _hits.get(id, []).duplicate()
	spots.append([f[0], f[1]])
	match tier:
		0:  # windows smashed round where it was hit
			for k2 in 3:
				_lay_near(id, spots[_rng.randi() % spots.size()], SC_WINDOWS, _rng.randf_range(4.5, 6.5), 1.0, 8.0)
		_:  # burning: a burnt-out window, soot up the wall over it, and a fire in it
			for k2 in (1 if tier == 1 else 2):
				var sp: Array = spots[_rng.randi() % spots.size()]
				var w := _lay_near(id, sp, SC_BURNT, _rng.randf_range(3.8, 5.2), 1.0, 6.0)
				if w.is_empty():
					continue
				var fu: Array = _face(id, w[0] + Vector3(0, 6.0, 0))
				if not fu.is_empty() and not fu[4]:
					fu[0] = (w[0] as Vector3) + Vector3(0, 6.5, 0)
					_lay(id, fu, SC_STREAK, _rng.randf_range(7.0, 10.0), 0.85, false)
				_fires.append([(w[0] as Vector3) + (w[1] as Vector3) * 1.0, w[1], _rng.randf_range(0.28, 0.45)])
				if _fires.size() > FIRE_MAX:
					_fires.pop_front()


## A scar of `kind` on building id near spot [point, normal] (within r m on its face, upright): its [point, normal] or [].
func _lay_near(id: int, spot: Array, kind: int, s: float, alpha: float, r: float) -> Array:
	var n: Vector3 = spot[1]
	if n.is_equal_approx(Vector3.UP):
		return []
	var t := Vector3.UP.cross(n).normalized()
	var q: Vector3 = (spot[0] as Vector3) + t * _rng.randf_range(-r, r) + Vector3(0, _rng.randf_range(-r * 0.5, r * 0.6), 0)
	var f := _face(id, q - n * 0.5)
	if f.is_empty() or f[4]:
		return []
	_lay(id, f, kind, s, alpha, false)
	return [f[0], f[1]]


## The network (SCARS FOR EVERYONE, 2026-11-20): what this machine laid goes to the others (Net.send_scar, after hit() /
## blast() here). A heavy or 57 mm round goes as it is; rifle rounds into a building are bundled, NET_LIGHT_EVERY s, as one
## (its last point, the sum of their damage): a wing emptying magazines into a block is a few events a second, not dozens.
const NET_LIGHT_EVERY := 0.25
const NET_HIT := 0
const NET_LIGHT := 1
const NET_BLAST := 2
var _net_light := {}  # building id -> [point, direction, damage summed]
var _net_t := 0.0


func send_hit(id: int, at: Vector3, dir: Vector3, dmg: float) -> void:
	if not Net.online():
		return
	if dmg < 2.5:
		var p = _net_light.get(id)
		if p == null:
			_net_light[id] = [at, dir, dmg]
		else:
			p[0] = at
			p[1] = dir
			p[2] = float(p[2]) + dmg
		return
	Net.send_scar(id, NET_HIT, at - (props.tree_solids[id] as AABB).get_center(), dir, dmg)


func send_blast(id: int, at: Vector3, r: float, dmg: float) -> void:
	if Net.online():
		Net.send_scar(id, NET_BLAST, at - (props.tree_solids[id] as AABB).get_center(), Vector3(r, 0, 0), dmg)


## Another machine's hit (Net.scar, connected in Main._connect_net): laid here as if traced here.
func remote(_origin: int, id: int, kind: int, rel: Vector3, v: Vector3, dmg: float) -> void:
	if id < 0 or id >= props.tree_solids.size() or not props.sturdy.has(id) or props.is_broken(id):
		return
	if not is_finite(dmg) or dmg < 0.0:
		return
	var at := (props.tree_solids[id] as AABB).get_center() + rel
	if props.wounds != null and dmg > 0.0:  # (THE BIG BLOCKS COME APART: its wear is everyone's; a blast's as Props.splash has it)
		var blow := kind == NET_BLAST
		props.wounds.remote(id, minf(dmg, 5000.0) * (2.4 if blow else 1.0), Vector3.FORWARD if blow or v.length() < 1.0 else v.normalized(), at)
	match kind:
		NET_HIT:
			hit(id, at, v.normalized() if v.length() > 1.0 else Vector3.FORWARD, minf(dmg, 500.0))
		NET_LIGHT:
			hit(id, at, v.normalized() if v.length() > 1.0 else Vector3.FORWARD, 1.0, minf(dmg, 500.0))
		NET_BLAST:
			blast(id, at, clampf(v.x, 0.0, 127.0), minf(dmg, 5000.0))


func _flush_net() -> void:
	for id in _net_light:
		var p: Array = _net_light[id]
		if (props.tree_solids.size() > id) and not props.is_broken(id):
			Net.send_scar(id, NET_LIGHT, (p[0] as Vector3) - (props.tree_solids[id] as AABB).get_center(), p[1], p[2])
	_net_light.clear()


func _process(dt: float) -> void:
	if not _net_light.is_empty():
		_net_t -= dt
		if _net_t <= 0.0:
			_net_t = NET_LIGHT_EVERY
			_flush_net()
	if _fires.is_empty() or Game.bombing == null:
		return
	_fire_t -= dt
	if _fire_t > 0.0:
		return
	_fire_t = FIRE_EVERY / float(_fires.size())
	var fe: Array = _fires[_rng.randi() % _fires.size()]
	var at: Vector3 = fe[0]
	if Game.player != null and (Game.player.pos as Vector3).distance_to(at) > FIRE_SEEN:
		return
	Game.bombing.burn_puff(at + Vector3(_rng.randf_range(-1.5, 1.5), _rng.randf_range(-0.5, 1.5), _rng.randf_range(-1.5, 1.5)), float(fe[2]) * _rng.randf_range(0.8, 1.15))
