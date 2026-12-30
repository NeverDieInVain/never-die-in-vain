class_name WireFall
extends MeshInstance3D
## A power line's span torn off by a TSF (Landmarks.cut_wires; the Developer 2026-12-29: "id just have it rip the wires off or
## something with a sound effect, light damage maybe"): each of its eight wires parts where the machine went through, and the
## two halves swing down to hang off their pylons' insulators, the rest of them along the ground. Cosmetic: nothing hits them.

const DUR := 2.4  # s from the snap to the ground
const SEGS := 9  # points along each half, less one
const TICK := 1.0 / 40.0

var _t := 0.0
var _next := 0.0
var _p0 := PackedVector3Array()  # where each point was
var _p1 := PackedVector3Array()  # where it comes to rest
var _side := PackedVector3Array()  # two offsets a point: across, and up and along
var _k := PackedFloat32Array()  # its start: the torn end goes first
var _idx := PackedInt32Array()
var _col := PackedColorArray()
var _nrm := PackedVector3Array()
var _v := PackedVector3Array()


## wires: [x across, y at the pylon, sag, half width] each (Landmarks._wire_list); a, b the pylons' feet; cut 0..1 along.
func setup(wires: Array, a: Vector3, b: Vector3, cut: float, at_rest: bool) -> void:
	var flat := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var length := flat.length()
	var along := flat / maxf(length, 0.01)
	var across := Vector3(along.z, 0.0, -along.x)
	for wv in wires:
		for half in 2:
			var u0 := float(half)
			var out := along if half == 0 else -along  # (away from its pylon)
			var top := (a if half == 0 else b) + across * float(wv[0]) + Vector3(0, wv[1], 0)
			var drop := maxf(top.y - Terrain.height(top.x, top.z) - 0.15, 0.5)
			var first := _p0.size()
			for i in SEGS + 1:
				var f := float(i) / SEGS
				var u := lerpf(u0, cut, f)
				_p0.append(a.lerp(b, u) + across * float(wv[0]) + Vector3(0, float(wv[1]) - float(wv[2]) * 4.0 * u * (1.0 - u), 0))
				var s := absf(u - u0) * length
				var q := top + out * (0.06 * minf(s, drop)) - Vector3(0, minf(s, drop), 0)
				if s > drop:
					q += out * (s - drop) + across * (sin(s * 0.09 + float(wv[0])) * minf((s - drop) * 0.08, 2.5))
					q.y = Terrain.height(q.x, q.z) + 0.15
				_p1.append(q)
				_k.append(0.25 * (1.0 - f))
				_side.append(across * float(wv[3]))
				_side.append((out + Vector3.UP).normalized() * float(wv[3]))
				if i > 0:
					var n := (first + i) * 4
					for o: int in [0, 2]:
						_idx.append_array(PackedInt32Array([n + o - 4, n + o, n + o + 1, n + o - 4, n + o + 1, n + o - 3]))
	_col.resize(_p0.size() * 4)
	_col.fill(Color(0.12, 0.12, 0.12))
	_nrm.resize(_p0.size() * 4)
	_nrm.fill(Vector3.UP)
	_v.resize(_p0.size() * 4)
	mesh = ArrayMesh.new()
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var box := AABB(_p0[0], Vector3.ZERO)
	for i in _p0.size():
		box = box.expand(_p0[i]).expand(_p1[i])
	custom_aabb = box.grow(2.0)
	_t = DUR if at_rest else 0.0
	_draw()
	set_process(not at_rest)


func _process(dt: float) -> void:
	_t += dt
	_next -= dt
	if _t < DUR and _next > 0.0:
		return
	_next = TICK
	_draw()
	if _t >= DUR:
		set_process(false)


func _draw() -> void:
	var t := clampf(_t / DUR, 0.0, 1.0)
	for i in _p0.size():
		var x := clampf((t - _k[i] * 0.5) / (1.0 - _k[i] * 0.5), 0.0, 1.0)
		var c := _p0[i].lerp(_p1[i], x * x * (1.6 - 0.6 * x))
		var s0 := _side[i * 2]
		var s1 := _side[i * 2 + 1]
		var n := i * 4
		_v[n] = c + s0
		_v[n + 1] = c - s0
		_v[n + 2] = c + s1
		_v[n + 3] = c - s1
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _v
	arr[Mesh.ARRAY_NORMAL] = _nrm
	arr[Mesh.ARRAY_COLOR] = _col
	arr[Mesh.ARRAY_INDEX] = _idx
	var am := mesh as ArrayMesh
	am.clear_surfaces()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
