extends RefCounted
## PAINT BY PART (0.7.8; the Developer 2026-12-17: "is it possible to add a custom paint mode, more colours and players can assign
## schemes / palettes and paint onto areas of the TSF directly", then "Build it"): the hangar's ADVANCED tab (PaintEditor) puts any
## of the livery's eight colours on a face, a plate or a whole part of the machine. What it is, how it's checked, how it goes over
## the net and how it's put on the model are all here.
##
## A livery's "palette" is EXTRA colours of the player's own, after its main, trim and accent: slots 0..7 together. Its "paint" is
## {style: [records]}, each machine its own, the later ones on top:
##   {"p": part (PARTS), "k": which of its plates (ROLES, the model's own colour groups), "z": how much (SIZES), "c": slot 0..7,
##    "at": [x, y, z], a point on it in the part's frame, m}
## The point finds the plate again (the nearest triangle of that group), so a re-exported model keeps its paint.
##
## A custom TSF (0.7.12, moistbobo's request) keeps its paint under its own id. One in its own materials ("materials": "own") looks as
## its maker left it till something's painted: the painted triangles are then drawn in the livery's paint and left out of the model's
## own mesh (own_split; one more draw a part painted in places, no more on a part painted whole). livery_all: all of it in the livery.
##
## No cost in flight: it's the armour's own vertex colours, in the same meshes and the same draw calls (MechV3.plates). Lit parts
## (the lights), the dark insides, the weapons and the hands don't take it.

## APPEND ONLY, all three: a name's place is its number on the wire.
const PARTS := ["torso", "hatch", "hflank", "door", "bdoorl", "bdoorr", "hips", "hipf", "hipb", "tasl", "tasr", "padl", "padr",
	"arml", "armr", "forel", "forer", "thighl", "thighr", "kguardl", "kguardr", "shinl", "shinr", "footl", "footr", "unitl", "unitr", "head",
	"uarml", "uarmr"]  # (the jump units' arms: only livery_all paints them; the pointer finds TsfDecals.PARTS and the head)
const ROLES := ["lt", "dk", "red", "nose", "fr", "groove", "hazard"]
const SIZES := ["face", "plate", "part"]
const NO_ROLE := 255  # (a triangle that takes no paint)

const BASE := ["main", "trim", "accent"]
const EXTRA := ["#b4281f", "#dda22a", "#2e68ad", "#e6e4dc", "#1d1f24"]  # (red, yellow, blue, white, black, till the player picks their own)
const SLOTS := 8
const MAX := 120  # painted areas on one TSF
const CREASE := 0.87  # (cos 30 degrees: a face ends where the armour turns sharper than this)

const WIRE_V := 1
const REC := 9  # bytes a record


static func part_name(p: String) -> String:
	return "HEAD" if p == "head" else String(TsfDecals.PART_NAMES.get(p, p.to_upper()))


## Can this machine be painted by part? (The same machines that take placed decals.)
static func supports(m: MechModel) -> bool:
	return TsfDecals.supports(m)


## The colour in a slot of the livery's palette.
static func slot_col(liv: Dictionary, i: int) -> Color:
	if i < BASE.size():
		return Livery.col(liv, BASE[i])
	return Color.html(String(extra(liv)[i - BASE.size()]))


static func extra(liv: Dictionary) -> Array:
	var p = liv.get("palette")
	return p if p is Array and (p as Array).size() == EXTRA.size() else EXTRA


## The painted areas this machine wears.
static func records(liv: Dictionary, style: String) -> Array:
	var p = liv.get("paint")
	return p[style] if p is Dictionary and (p as Dictionary).has(style) else []


# ============================================================ checked, whoever wrote it

static func hex(v) -> String:
	return "#" + Color.html(v).to_html(false) if v is String and Color.html_is_valid(v) else ""


static func clean_palette(src) -> Array:
	if not src is Array or (src as Array).size() != EXTRA.size():
		return []
	if (src as Array).is_read_only():
		return src
	var out := []
	for v in src:
		var h := hex(v)
		if h == "":
			return []
		out.append(h)
	out.make_read_only()
	return out


static func clean_rec(src) -> Dictionary:
	if not src is Dictionary:
		return {}
	var p = src.get("p")
	var k = src.get("k")
	var z = src.get("z")
	var at := TsfDecals._arr3(src.get("at"))
	var c := TsfDecals._num(src.get("c"), -1.0)
	if not (p is String and p in PARTS and k is String and k in ROLES and z is String and z in SIZES) or at.is_empty() or c < 0.0 or c > SLOTS - 1:
		return {}
	if maxf(absf(at[0]), maxf(absf(at[1]), absf(at[2]))) > TsfDecals.REACH:
		return {}
	return {"p": p, "k": k, "z": z, "c": int(c), "at": TsfDecals.arr(TsfDecals.vec(at))}


## The bad ones out; a list longer than MAX isn't one of ours and is refused whole.
static func clean_list(src) -> Array:
	if not src is Array or (src as Array).size() > MAX:
		return []
	return (src as Array).map(clean_rec).filter(func(e): return not e.is_empty())


## A livery's "paint". Read-only out, and read-only straight through, as TsfDecals.clean (Livery.normalize runs over and over).
static func clean(src) -> Dictionary:
	var out := {}
	if not src is Dictionary:
		return out
	if (src as Dictionary).is_read_only():
		return src
	for st in src:
		if st is String and out.size() < TsfDecals.MACHINES and TsfCustom.id_ok(st):
			var l := clean_list(src[st])
			if l.is_empty():
				continue
			for e: Dictionary in l:
				(e["at"] as Array).make_read_only()
				e.make_read_only()
			l.make_read_only()
			out[st] = l
	out.make_read_only()
	return out


# ============================================================ the wire: "<style>:<base64>"
# bytes: version 1, the five extra colours (3 each), then REC a painted area: the part, the slot + 16 x the size, the group,
# x y z (i16, mm).

static func pack(liv: Dictionary, style: String) -> String:
	var list := clean_list(records(liv, style))
	if list.is_empty():
		return ""
	var b := PackedByteArray([WIRE_V])
	for h: String in extra(liv):
		var c := Color.html(h)
		b.append_array([c.r8, c.g8, c.b8])
	for e: Dictionary in list:
		var k := b.size()
		b.resize(k + REC)
		b[k] = PARTS.find(e["p"])
		b[k + 1] = int(e["c"]) | (SIZES.find(e["z"]) << 4)
		b[k + 2] = ROLES.find(e["k"])
		for i in 3:
			b.encode_s16(k + 3 + i * 2, int(roundf(float(e["at"][i]) * 1000.0)))
	return style + ":" + Marshalls.raw_to_base64(b)


## {"palette", "paint"}, or {} for none or anything that isn't ours.
static func unpack(s: String) -> Dictionary:
	var st := s.get_slice(":", 0)
	if not s.contains(":") or not TsfCustom.id_ok(st):
		return {}
	var head := 1 + EXTRA.size() * 3
	var b := TsfDecals.wire_bytes(s.get_slice(":", 1), ceili((head + MAX * REC) / 3.0) * 4)
	if b.size() < head or b[0] != WIRE_V or (b.size() - head) % REC != 0 or (b.size() - head) / REC > MAX:
		return {}
	var pal := []
	for i in EXTRA.size():
		pal.append("#" + Color8(b[1 + i * 3], b[2 + i * 3], b[3 + i * 3]).to_html(false))
	var list := []
	for k in range(head, b.size(), REC):
		var z := int(b[k + 1]) >> 4
		if b[k] >= PARTS.size() or b[k + 2] >= ROLES.size() or z >= SIZES.size():
			continue
		list.append({"p": PARTS[b[k]], "k": ROLES[b[k + 2]], "z": SIZES[z], "c": int(b[k + 1]) & 15,
			"at": [b.decode_s16(k + 3) / 1000.0, b.decode_s16(k + 5) / 1000.0, b.decode_s16(k + 7) / 1000.0]})
	return {"palette": pal, "paint": {st: list}}


# ============================================================ a part's plates and faces

## A colour group's number on a triangle, as MechV3._glb_meshes writes them down while it builds a part ("roles" on its mesh).
static func role_of(colour_key: String) -> int:
	var k := ROLES.find(colour_key)
	return k if k >= 0 else NO_ROLE


static var _segs := {}  # TsfDecals._geo_key -> {"n", "roles", "p" (a triangle's three corners in a row), "mid", "plate", "face" (a triangle's plate and face, once asked for)}


static func seg(m: MechModel, part: String) -> Dictionary:
	var key := TsfDecals._geo_key(m, part) + ("|a" if bool(m.livery.get("accent_trim", true)) else "")
	if not _segs.has(key):
		var base: Array = m.style_state.get("v3_base", [])
		var mesh: ArrayMesh = (base[0] as Dictionary).get(part) if not base.is_empty() else null
		if mesh == null or not mesh.has_meta("roles"):
			return {}
		var a := mesh.surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var p := PackedVector3Array()
		p.resize(ix.size())
		for i in ix.size():
			p[i] = v[ix[i]]
		var n := ix.size() / 3
		var mid := PackedVector3Array()
		mid.resize(n)
		for t in n:
			mid[t] = (p[t * 3] + p[t * 3 + 1] + p[t * 3 + 2]) / 3.0
		_segs[key] = {"n": n, "roles": mesh.get_meta("roles"), "p": p, "mid": mid}
	return _segs[key]


## Which plate (what hangs together) and which face (what's flat together) each triangle is of: a triangle number of it.
static func _split(g: Dictionary) -> void:
	if g.has("plate"):
		return
	var n: int = g["n"]
	var p: PackedVector3Array = g["p"]
	var roles: PackedByteArray = g["roles"]
	var ids := {}
	var w := PackedInt32Array()  # each corner's point: corners in the same place, of the same group, are one
	w.resize(n * 3)
	for i in n * 3:
		var q := p[i] * 1000.0
		var k := Vector4i(roundi(q.x), roundi(q.y), roundi(q.z), roles[i / 3])
		var id: int = ids.get(k, -1)
		if id < 0:
			id = ids.size()
			ids[k] = id
		w[i] = id
	var up := PackedInt32Array(range(ids.size()))
	var fu := PackedInt32Array(range(n))
	var nm := PackedVector3Array()
	nm.resize(n)
	var edges := {}
	for t in n:
		var i := t * 3
		nm[t] = (p[i + 1] - p[i]).cross(p[i + 2] - p[i]).normalized()
		var a := _root(up, w[i])
		for c in [1, 2]:
			var b := _root(up, w[i + c])
			if b != a:
				up[b] = a
		for c in 3:
			var e0 := w[i + c]
			var e1 := w[i + (c + 1) % 3]
			if e0 == e1:
				continue
			var ek := (mini(e0, e1) << 24) | maxi(e0, e1)
			var o: int = edges.get(ek, -1)
			if o < 0:
				edges[ek] = t
			elif nm[o].dot(nm[t]) > CREASE:
				var r0 := _root(fu, o)
				var r1 := _root(fu, t)
				if r0 != r1:
					fu[maxi(r0, r1)] = mini(r0, r1)
	var plate := PackedInt32Array()
	plate.resize(n)
	var face := PackedInt32Array()
	face.resize(n)
	for t in n:
		plate[t] = _root(up, w[t * 3])
		face[t] = _root(fu, t)
	g["plate"] = plate
	g["face"] = face
	g["w"] = w


static func _root(up: PackedInt32Array, i: int) -> int:
	while up[i] != i:
		i = up[i]
	return i


## The triangle of a group nearest a point (by their middles), -1 if the part has none.
static func nearest(g: Dictionary, role: int, at: Vector3) -> int:
	var mid: PackedVector3Array = g["mid"]
	var roles: PackedByteArray = g["roles"]
	var best := -1
	var bd := INF
	for t in mid.size():
		if roles[t] == role:
			var d := mid[t].distance_squared_to(at)
			if d < bd:
				bd = d
				best = t
	return best


## The triangles round triangle t that go with it at this size.
static func area(g: Dictionary, t: int, size: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	if t < 0:
		return out
	var by: PackedInt32Array
	if size != "part":
		_split(g)
		by = g[size]
	var roles: PackedByteArray = g["roles"]
	for i in roles.size():
		if roles[i] == roles[t] and (size == "part" or by[i] == by[t]):
			out.append(i)
	return out


static func area_of(g: Dictionary, e: Dictionary) -> PackedInt32Array:
	return area(g, nearest(g, ROLES.find(e["k"]), TsfDecals.vec(e["at"])), e["z"])


## A record for an area: its point is its biggest triangle's middle.
static func record(g: Dictionary, part: String, tris: PackedInt32Array, size: String, slot: int) -> Dictionary:
	var p: PackedVector3Array = g["p"]
	var best := tris[0]
	var ba := -1.0
	for t in tris:
		var a := (p[t * 3 + 1] - p[t * 3]).cross(p[t * 3 + 2] - p[t * 3]).length_squared()
		if a > ba:
			ba = a
			best = t
	return {"p": part, "k": ROLES[(g["roles"] as PackedByteArray)[best]], "z": size, "c": slot, "at": TsfDecals.arr((g["mid"] as PackedVector3Array)[best])}


# ============================================================ on the model

static var _made := {}  # a painted part's key -> its mesh
const MADE_MAX := 320  # (eight players' machines painted all over)


## The machine's part meshes with its paint on: `base` as built, the painted parts made again. cols: the livery's own three (slots
## 0..2) as the model wears them (a camouflage main is the camouflage). keep false: not kept for later (the hangar, a click a mesh).
static func painted(m: MechModel, base: Dictionary, cols: Array, keep := true, was := {}) -> Dictionary:
	var list := records(m.livery, m.style_id())
	if list.is_empty():
		return base
	var all: Array = cols.duplicate()
	for i in range(BASE.size(), SLOTS):
		all.append(slot_col(m.livery, i))
	var by := {}
	for e: Dictionary in list:
		if not by.has(e["p"]):
			by[e["p"]] = []
		(by[e["p"]] as Array).append(e)
	var out := base.duplicate()
	for part: String in by:
		var used := {}
		var pal := _low(m, part, all) if is_own(m, part) else all
		for e: Dictionary in by[part]:
			used[e["c"]] = pal[e["c"]]
		for k: String in [part, part + "_far"]:  # (the jump units' plain stand-ins for range too)
			if not base.has(k):
				continue
			var mesh: ArrayMesh = base[k]
			var key := ("%d|%s|%s" % [mesh.get_instance_id(), by[part], used]).md5_text()
			var old = was.get(k)
			if old != null and String((old as ArrayMesh).get_meta("paint", "")) == key:
				out[k] = old
				continue
			if _made.has(key):
				out[k] = _made[key]
				continue
			var made := _paint(mesh, seg(m, k), by[part], pal)
			if made == null:
				continue
			made.set_meta("paint", key)
			out[k] = made
			if keep:
				if _made.size() >= MADE_MAX:
					_made.erase(_made.keys()[0])
				_made[key] = made
	return out


## The colours on a part of a machine in its own materials: a TWO-TONE's legs take the lower colour (a built-in one's have it unpainted).
static func _low(m: MechModel, part: String, cols: Array) -> Array:
	if String(m.livery.get("pattern", "")) != "split" or not part in MechV3.LOWER_PARTS.get(m.style, []):
		return cols
	var out := cols.duplicate()
	out[0] = (m.style_state["v3_P"] as Dictionary)["lo"]
	return out


# ============================================================ a machine in its own materials ("own_src" on its part meshes)

static func is_own(m: MechModel, part: String) -> bool:
	var base: Array = m.style_state.get("v3_base", [])
	return not base.is_empty() and (base[0] as Dictionary).has(part) and ((base[0] as Dictionary)[part] as Mesh).has_meta("own_src")


static func has_own(m: MechModel) -> bool:
	return PARTS.any(func(p): return is_own(m, p))


static var _splits := {}  # a painted part's key and its own mesh -> own_split's answer


## What's drawn of a part in its own materials: [its own mesh without the painted triangles (null: none left), those in the livery's
## paint (null: none)].
static func own_split(painted_mesh: Mesh, own_mesh: ArrayMesh, keep := true) -> Array:
	if not painted_mesh.has_meta("on"):
		return [own_mesh, null]
	var key := "%s|%d" % [painted_mesh.get_meta("paint", ""), own_mesh.get_instance_id()]
	if _splits.has(key):
		return _splits[key]
	var on: PackedByteArray = painted_mesh.get_meta("on")
	var src: PackedInt32Array = painted_mesh.get_meta("own_src")
	var left := []  # each surface's triangles still its own
	for s in own_mesh.get_surface_count():
		left.append([])
	var a := painted_mesh.surface_get_arrays(0)
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nm: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var at := PackedInt32Array()  # a vertex's new place, -1 not wanted
	at.resize(v.size())
	at.fill(-1)
	var pv := PackedVector3Array()
	var pn := PackedVector3Array()
	var pc := PackedColorArray()
	var pi := PackedInt32Array()
	for t in on.size():
		if on[t] == 255:
			(left[src[t] >> 24] as Array).append(src[t] & 0xFFFFFF)
			continue
		for q in 3:
			var j := ix[t * 3 + q]
			if at[j] < 0:
				at[j] = pv.size()
				pv.append(v[j])
				pn.append(nm[j])
				pc.append(c[j])
			pi.append(at[j])
	var rest := ArrayMesh.new()
	for s in left.size():
		var tris: Array = left[s]
		if tris.is_empty():
			continue
		var sa := own_mesh.surface_get_arrays(s)
		var six = sa[Mesh.ARRAY_INDEX]
		var out := PackedInt32Array()
		for t: int in tris:
			for q in 3:
				out.append((six as PackedInt32Array)[t * 3 + q] if six != null else t * 3 + q)
		sa[Mesh.ARRAY_INDEX] = out
		rest.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sa)
		rest.surface_set_material(rest.get_surface_count() - 1, own_mesh.surface_get_material(s))
	var pa := []
	pa.resize(Mesh.ARRAY_MAX)
	pa[Mesh.ARRAY_VERTEX] = pv
	pa[Mesh.ARRAY_NORMAL] = pn
	pa[Mesh.ARRAY_COLOR] = pc
	pa[Mesh.ARRAY_INDEX] = pi
	var pm := ArrayMesh.new()
	pm.set_meta("puv", true)
	pm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pa)
	var got := [rest if rest.get_surface_count() > 0 else null, MechModel._merge([["g", pm, Transform3D.IDENTITY, Color.WHITE, true]])]
	if keep:
		if _splits.size() >= MADE_MAX:
			_splits.erase(_splits.keys()[0])
		_splits[key] = got
	return got


## The list with every part that's in its own materials painted in the livery's main, trim and accent, by its colour groups (what
## already is painted there goes). The lights, the frame's metal and what the maker marked "none" stay the model's own.
static func livery_all(m: MechModel, list: Array) -> Array:
	var out := list.filter(func(e): return not is_own(m, e["p"]))
	for part: String in PARTS:
		if not is_own(m, part):
			continue
		var g := seg(m, part)
		for slot in BASE.size():
			var t := (g["roles"] as PackedByteArray).find(ROLES.find(["lt", "dk", "red"][slot]))
			if t >= 0:
				out.append(record(g, part, area(g, t, "part"), "part", slot))
	return out


static func _paint(base: ArrayMesh, g: Dictionary, list: Array, cols: Array) -> ArrayMesh:
	if g.is_empty():
		return null
	var n: int = g["n"]
	var on := PackedByteArray()  # each triangle's slot, 255 none
	on.resize(n)
	on.fill(255)
	var any := false
	for e: Dictionary in list:
		for t in area_of(g, e):
			on[t] = e["c"]
			any = true
	if not any:
		return null
	var a := base.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nm: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var was: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var c := was.duplicate()
	var has_uv := a[Mesh.ARRAY_TEX_UV] != null
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if has_uv else PackedVector2Array()
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var by := PackedByteArray()  # the slot each vertex went to (254: none yet): one two colours share is made twice
	by.resize(v.size())
	by.fill(254)
	var twice := {}
	for t in n:
		var s := on[t]
		for q in 3:
			var j := ix[t * 3 + q]
			if by[j] == 254:
				by[j] = s
				if s != 255:
					c[j] = cols[s]
			elif by[j] != s:
				var key := j * 256 + s
				var w: int = twice.get(key, -1)
				if w < 0:
					w = v.size()
					twice[key] = w
					v.append(v[j])
					nm.append(nm[j])
					c.append(cols[s] if s != 255 else was[j])
					if has_uv:
						uv.append(uv[j])
				ix[t * 3 + q] = w
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = nm
	out[Mesh.ARRAY_COLOR] = c
	if has_uv:
		out[Mesh.ARRAY_TEX_UV] = uv
	out[Mesh.ARRAY_INDEX] = ix
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	mesh.set_meta("part", base.get_meta("part", ""))
	if base.has_meta("own_src"):
		mesh.set_meta("own_src", base.get_meta("own_src"))
		mesh.set_meta("on", on)
	if base.has_meta("puv"):
		mesh.set_meta("puv", true)
	return mesh


## A painted machine's own key for the model's caches ("" unpainted: the same as ever).
static func key(liv: Dictionary, style: String) -> String:
	var list := records(liv, style)
	return "" if list.is_empty() else "|" + str([list, extra(liv)]).md5_text()


# ============================================================ painting it (the hangar's ADVANCED tab)

## What the pointer's on: {"part", "tri", "role", "at"}, {"part": "other"} the weapons or hands, {} nothing.
static func pick(m: MechModel, from: Vector3, dir: Vector3) -> Dictionary:
	var h := TsfDecals.pick(m, from, dir)
	if h.is_empty() or String(h["part"]) == "other":
		return h
	var part := String(h["part"])
	var at: Array = m.style_state["v3_dest"][part]
	var xf: Transform3D = (at[0] as Node3D).global_transform * (at[1] as Transform3D)
	var r: Dictionary = (TsfDecals.geo(m, part)["tri"] as TriangleMesh).intersect_ray(xf.affine_inverse() * from, (xf.basis.inverse() * dir).normalized())
	var g := seg(m, part)
	if r.is_empty() or g.is_empty():
		return {}
	var t := int(r["face_index"])
	return {"part": part, "tri": t, "role": (g["roles"] as PackedByteArray)[t], "at": r["position"]}


## The slot a group of plates has with no paint on it (-1: none of the palette's).
static func own_slot(m: MechModel, part: String, role: int) -> int:
	if is_own(m, part):
		return -1  # (in the model's own materials: none of them)
	match ROLES[role]:
		"lt":
			return -1 if String(m.livery.get("pattern", "")) == "split" and part in MechV3.LOWER_PARTS.get(m.style, []) else 0  # (a TWO-TONE's legs are the lower colour)
		"dk":
			return 1
		"red":
			return 2
	return -1


static func _inside(a: PackedInt32Array, of: Dictionary) -> bool:
	for t in a:
		if not of.has(t):
			return false
	return true


## The list with an area painted: what it covers whole goes, then it's on top. Painted its own colour: nothing on top.
static func lay(m: MechModel, list: Array, part: String, tri: int, size: String, slot: int) -> Array:
	var g := seg(m, part)
	var tris := area(g, tri, size)
	var of := {}
	for t in tris:
		of[t] = true
	var role := (g["roles"] as PackedByteArray)[tri]
	var out := []
	var under := false
	for e: Dictionary in list:
		if e["p"] == part and e["k"] == ROLES[role]:
			var a := area_of(g, e)
			if _inside(a, of):
				continue
			if of.has(a[0]) or a.has(tri):
				under = true
		out.append(e)
	if under or own_slot(m, part, role) != slot:
		out.append(record(g, part, tris, size, slot))
	return out


## The list with the paint off an area: what lies inside it or, with nothing there, the whole of what shows at the pointer.
static func lift(m: MechModel, list: Array, part: String, tri: int, size: String) -> Array:
	var g := seg(m, part)
	var of := {}
	for t in area(g, tri, size):
		of[t] = true
	var role := (g["roles"] as PackedByteArray)[tri]
	var out := []
	for e: Dictionary in list:
		if e["p"] != part or e["k"] != ROLES[role] or not _inside(area_of(g, e), of):
			out.append(e)
	if out.size() == list.size():
		var i := top(m, out, part, tri)
		if i >= 0:
			out.remove_at(i)
	return out


## The painted area showing at a triangle: its place in the list, -1 none.
static func top(m: MechModel, list: Array, part: String, tri: int) -> int:
	var g := seg(m, part)
	var role := (g["roles"] as PackedByteArray)[tri]
	for i in range(list.size() - 1, -1, -1):
		var e: Dictionary = list[i]
		if e["p"] == part and e["k"] == ROLES[role] and area_of(g, e).has(tri):
			return i
	return -1


## The same place on the other side: [part, triangle] on the twin part, or across the middle of one that has no twin; [] if there's
## nothing like it there, or it's the very same area.
static func across(m: MechModel, part: String, tri: int, size: String) -> Array:
	var stem := part.left(-1)
	var twin := stem + ("r" if part.ends_with("l") else "l") if stem + "r" in PARTS and stem + "l" in PARTS else part
	var g := seg(m, part)
	var o := seg(m, twin)
	if g.is_empty() or o.is_empty():
		return []
	var role := (g["roles"] as PackedByteArray)[tri]
	if size == "part":
		var t := (o["roles"] as PackedByteArray).find(role)
		return [twin, t] if t >= 0 and twin != part else []
	_split(g)
	var own: int = g[size][tri]
	var a: Array = _areas(g, size)[own]
	var want := Vector3(-(a[0] as Vector3).x, (a[0] as Vector3).y, (a[0] as Vector3).z)
	var there := _areas(o, size)
	var best := -1
	var bd := maxf(0.3, sqrt(float(a[1])) * 0.2)  # (the two sides aren't always cut up alike: a bigger area may be further out)
	for id: int in there:
		var b: Array = there[id]
		if (o["roles"] as PackedByteArray)[b[2]] != role or float(b[1]) < float(a[1]) * 0.5 or float(b[1]) > float(a[1]) * 2.0:
			continue
		var d := (b[0] as Vector3).distance_to(want)
		if d < bd:
			bd = d
			best = id
	if best < 0 or (twin == part and best == own):
		return []
	return [twin, there[best][2]]


## Every plate or face of a part: its number -> [its middle, its size in m2, one of its triangles].
static func _areas(g: Dictionary, size: String) -> Dictionary:
	if g.has(size + "s"):
		return g[size + "s"]
	_split(g)
	var by: PackedInt32Array = g[size]
	var p: PackedVector3Array = g["p"]
	var mid: PackedVector3Array = g["mid"]
	var out := {}
	for t in by.size():
		var a := (p[t * 3 + 1] - p[t * 3]).cross(p[t * 3 + 2] - p[t * 3]).length() * 0.5
		if not out.has(by[t]):
			out[by[t]] = [Vector3.ZERO, 0.0, t]
		var e: Array = out[by[t]]
		e[0] += mid[t] * a
		e[1] += a
	for id in out:
		out[id][0] = (out[id][0] as Vector3) / maxf(out[id][1], 1e-6)
	g[size + "s"] = out
	return out


## The pointer's highlight, in the part's frame: the area's triangles a little off the armour, then the lines round its edge.
static func shell(m: MechModel, part: String, tri: int, size: String) -> ArrayMesh:
	var g := seg(m, part)
	_split(g)
	var p: PackedVector3Array = g["p"]
	var w: PackedInt32Array = g["w"]
	var v := PackedVector3Array()
	var rim := {}  # edge -> its two ends; gone again if a second triangle has it
	for t in area(g, tri, size):
		var i := t * 3
		var n := (p[i + 2] - p[i]).cross(p[i + 1] - p[i]).normalized() * 0.02  # (Godot's front faces wind clockwise)
		v.append_array([p[i] + n, p[i + 1] + n, p[i + 2] + n])
		for c in 3:
			var d := (c + 1) % 3
			var k := (mini(w[i + c], w[i + d]) << 24) | maxi(w[i + c], w[i + d])
			if rim.has(k):
				rim[k] = []
			else:
				rim[k] = [p[i + c] + n * 2.0, p[i + d] + n * 2.0]
	var l := PackedVector3Array()
	for k in rim:
		l.append_array(rim[k])
	var mesh := ArrayMesh.new()
	for s: Array in [[Mesh.PRIMITIVE_TRIANGLES, v], [Mesh.PRIMITIVE_LINES, l]]:
		if (s[1] as PackedVector3Array).is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = s[1]
		mesh.add_surface_from_arrays(s[0], a)
	return mesh
