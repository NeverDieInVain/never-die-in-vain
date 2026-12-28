class_name TsfDecals
extends RefCounted
## THE TSF DECALS (0.7.6, the Developer 2026-12-15): any number of decals anywhere on a machine's armour (but the head), up to
## MAX of them, placed by hand in the hangar (DecalEditor) or standing on the old slots' fixed spots.
##
## A PLACED DECAL ("mark"), in a part's own frame (the Blender export's, metres):
##   {"d": a built-in decal's name or "c:<32 hex>" (a player's own image, by its content: DecalImages),
##    "p": the part (PARTS), "at": [x, y, z], "n": [x, y, z] (the way it faces), "r": degrees, "s": metres across (the longer side),
##    "q": true (only on an old slot's own spot: the flat square it always was)}
## A livery's "marks" is {style: [mark, ...]}: each machine has its own list, since no two share a shape. A machine with no list
## wears the livery's "decals" slots (defaults()): every old livery, preset and AI marking looks exactly as it did.
##
## DRAWN as meshes, no projected Decal nodes (they cost a pass a pixel, want a limit per mesh and aren't in every renderer):
## each decal is cut once from the triangles of the armour under it (cut()), and all those on one part are one mesh on that
## part's node, so it moves with the part and is gone when the part is. Every decal in the game shares one material
## (shaders/tsf_decal.gdshader): its picture is a layer of one texture array (layer_of). Hidden past lod_mid with the other fittings.
##
## Everything that comes off the wire or out of a save goes through clean() / unpack_marks(): the part's name, finite numbers,
## ranges and counts. Tests: tools/decals/test_decals.gd. --decals=old: the slots' quads as they were built before (A/B).

const TsfPaint := preload("res://scripts/tsf_paint.gd")
const MAX := 16  # decals on one TSF
const MACHINES := 64  # machines a livery keeps lists for (the built-in ones and the player's custom ones)
const MAX_CUSTOM := 8  # different images of the player's own on one TSF
const SIZE := Vector2(0.15, 3.0)  # metres across, smallest and largest
const REACH := 15.0  # metres from a part's pivot: nothing on a TSF is further
const LIFT := 0.034  # metres off the armour (the old slots' squares sit 3 cm off it: over those)
const FACING := 0.2  # (cos: armour turned further away than this from the way the decal faces isn't painted)
const CELL := 144  # px: a layer of the texture array
const LAYERS_STEP := 16
const LAYERS_MAX := 224

## The parts that take decals. APPEND ONLY (a part's place here is its number on the wire). Never the head.
const PARTS := ["torso", "hatch", "hflank", "door", "bdoorl", "bdoorr", "hips", "hipf", "hipb", "tasl", "tasr", "padl", "padr",
	"arml", "armr", "forel", "forer", "thighl", "thighr", "kguardl", "kguardr", "shinl", "shinr", "footl", "footr", "unitl", "unitr"]
const PART_NAMES := {"torso": "BODY", "hatch": "CHEST", "hflank": "CHEST", "door": "BACK", "bdoorl": "CHEST", "bdoorr": "CHEST", "hips": "HIPS",
	"hipf": "HIPS", "hipb": "HIPS", "tasl": "L SKIRT", "tasr": "R SKIRT", "padl": "L SHOULDER", "padr": "R SHOULDER", "arml": "L UPPER ARM",
	"armr": "R UPPER ARM", "forel": "L FOREARM", "forer": "R FOREARM", "thighl": "L THIGH", "thighr": "R THIGH", "kguardl": "L KNEE",
	"kguardr": "R KNEE", "shinl": "L SHIN", "shinr": "R SHIN", "footl": "L FOOT", "footr": "R FOOT", "unitl": "L JUMP UNIT", "unitr": "R JUMP UNIT"}
## These stand still against each other, shut: a decal on one runs on over the seam onto the next.
const BODY := ["torso", "hatch", "hflank", "door", "bdoorl", "bdoorr"]


static var _builtin: Array = []
static func builtin() -> Array:
	if _builtin.is_empty():
		_builtin = Livery.DECALS.slice(1) + DecalArt.MORE
	return _builtin


static func decal_name(d: String) -> String:
	if d.begins_with("c:"):
		return "YOUR IMAGE"
	var k := Livery.DECALS.find(d)
	return Livery.DECAL_NAMES[k] if k >= 0 else String(DecalArt.NAMES.get(d, d.to_upper()))


static var _old := -1
static func old_way() -> bool:
	if _old < 0:
		_old = 1 if "--decals=old" in OS.get_cmdline_user_args() else 0
	return _old == 1


## Can decals be placed on this machine? (The models on MechV3's code, with their own armour meshes; a custom TSF too since 0.7.12,
## moistbobo's request: a decal is cut from the armour's own triangles, so its UVs and materials don't matter. Its list is under its
## own id, not its base's. It has no fixed spots, so with nothing placed it wears none, as before.)
static func supports(m: MechModel) -> bool:
	return m.style_state.has("v3_dest")


# ============================================================ the marks, checked

static func _num(v, dflt := 0.0) -> float:
	if not (v is float or v is int) or not is_finite(float(v)):
		return dflt
	return float(v)


static func _arr3(v) -> Array:
	if not v is Array or (v as Array).size() != 3:
		return []
	for f in v:
		if not (f is float or f is int) or not is_finite(float(f)):
			return []
	return [float(v[0]), float(v[1]), float(v[2])]


static func vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func arr(v: Vector3, step := 0.001) -> Array:
	return [snappedf(v.x, step), snappedf(v.y, step), snappedf(v.z, step)]


## A custom image's id, and nothing else.
static func is_hash(h: String) -> bool:
	if h.length() != 32:
		return false
	for c in h:
		if not c in "0123456789abcdef":
			return false
	return true


## One mark checked and put in order, {} if anything about it is wrong.
static func clean_mark(src) -> Dictionary:
	if not src is Dictionary:
		return {}
	var dv = src.get("d")
	var pv = src.get("p")
	if not dv is String or not pv is String or not String(pv) in PARTS:
		return {}
	var d := String(dv)
	if not ((d.begins_with("c:") and is_hash(d.substr(2))) or d in builtin()):
		return {}
	var at := _arr3(src.get("at"))
	var n := _arr3(src.get("n"))
	if at.is_empty() or n.is_empty():
		return {}
	var nv := vec(n)
	if maxf(absf(at[0]), maxf(absf(at[1]), absf(at[2]))) > REACH or nv.length() < 0.5 or nv.length() > 2.0:
		return {}
	var s := _num(src.get("s"), -1.0)
	var r := _num(src.get("r"), NAN)
	if s < SIZE.x - 0.01 or s > SIZE.y + 0.01 or not is_finite(r) or absf(r) > 100000.0:
		return {}
	if absf(nv.length() - 1.0) > 0.001:  # (already a unit long: left as it is, so a mark checked twice is the same mark)
		nv = nv.normalized()
	var out := {"d": d, "p": String(pv), "at": arr(vec(at)), "n": arr(nv, 0.0001), "r": snappedf(fposmod(r, 360.0), 0.01), "s": snappedf(clampf(s, SIZE.x, SIZE.y), 0.001)}
	if src.get("q") is bool and src["q"]:
		out["q"] = true
	return out


## A list of marks: the bad ones out; a list longer than MAX isn't one of ours and is refused whole.
static func clean_list(src) -> Array:
	var out := []
	if not src is Array or (src as Array).size() > MAX:
		return out
	var own := {}
	for e in src:
		var c := clean_mark(e)
		if c.is_empty():
			continue
		if String(c["d"]).begins_with("c:"):
			if not own.has(c["d"]) and own.size() >= MAX_CUSTOM:
				continue
			own[c["d"]] = true
		out.append(c)
	return out


## A livery's "marks": {style: list}. A machine's empty list is kept (it means no decals at all, not the slots).
## What comes out is read-only, and read-only goes straight through: Livery.normalize runs over and over on the same livery, and
## nothing read from a save or the wire is ever read-only. (A duplicate() of it can be changed, and is checked again.)
static func clean(src) -> Dictionary:
	var out := {}
	if not src is Dictionary:
		return out
	if (src as Dictionary).is_read_only():
		return src
	for st in src:
		if st is String and src[st] is Array and out.size() < MACHINES and TsfCustom.id_ok(st):  # (a custom TSF's kept with its mod off)
			out[st] = clean_list(src[st])
			for e: Dictionary in out[st]:
				(e["at"] as Array).make_read_only()
				(e["n"] as Array).make_read_only()
				e.make_read_only()
			(out[st] as Array).make_read_only()
	out.make_read_only()
	return out


## The custom images a livery's machine wears: [hash, ...] (style "": every machine's).
static func images_in(liv: Dictionary, style := "") -> Array:
	var out := []
	var mk: Dictionary = liv.get("marks", {}) if liv.get("marks") is Dictionary else {}
	for st in mk:
		if style == "" or st == style:
			for e in mk[st]:
				var d := String(e["d"])
				if d.begins_with("c:") and not d.substr(2) in out:
					out.append(d.substr(2))
	return out


# ============================================================ the wire: "<style>:<base64>"
# bytes: version 1, how many images n, n x 16 bytes of image id, then 16 bytes a mark: the decal (its place in builtin(), or
# 200 + the image's in the list), the part (+128: "q"), x y z (i16, mm), the facing (2 x u16, octahedral), the turn (u16,
# 65536 = a full turn), the size (u16, mm).

const WIRE_V := 1
const WIRE_MAX := 600  # characters of base64 (a full TSF is 516)


static func pack_marks(marks: Dictionary, style: String) -> String:
	if not marks.has(style):
		return ""
	var list: Array = clean_list(marks[style])
	var imgs := []
	for e in list:
		if String(e["d"]).begins_with("c:") and not e["d"] in imgs:
			imgs.append(e["d"])
	var b := PackedByteArray([WIRE_V, imgs.size()])
	for h: String in imgs:
		b.append_array(h.substr(2).hex_decode())
	for e: Dictionary in list:
		var k := b.size()
		b.resize(k + 16)
		b[k] = 200 + imgs.find(e["d"]) if e["d"] in imgs else builtin().find(e["d"])
		b[k + 1] = PARTS.find(e["p"]) | (128 if e.get("q", false) else 0)
		for i in 3:
			b.encode_s16(k + 2 + i * 2, int(roundf(float(e["at"][i]) * 1000.0)))
		var o := vec(e["n"]).octahedron_encode()
		b.encode_u16(k + 8, clampi(int(roundf(o.x * 65535.0)), 0, 65535))
		b.encode_u16(k + 10, clampi(int(roundf(o.y * 65535.0)), 0, 65535))
		b.encode_u16(k + 12, int(roundf(float(e["r"]) / 360.0 * 65536.0)) & 0xFFFF)
		b.encode_u16(k + 14, int(roundf(float(e["s"]) * 1000.0)))
	return style + ":" + Marshalls.raw_to_base64(b)


## Base64 off the wire as bytes: empty unless it's whole, no longer than `most`, and nothing but base64. (The paint by part's too: TsfPaint.)
static func wire_bytes(t: String, most: int) -> PackedByteArray:
	if t.length() > most or t.length() % 4 != 0 or t == "":
		return PackedByteArray()
	for i in t.length():
		var c := t[i]
		if not (c in "+/" or (c >= "0" and c <= "9") or (c >= "A" and c <= "Z") or (c >= "a" and c <= "z") or (c == "=" and i >= t.length() - 2)):
			return PackedByteArray()
	return Marshalls.base64_to_raw(t)


static func unpack_marks(s: String) -> Dictionary:
	var st := s.get_slice(":", 0)
	var t := s.get_slice(":", 1)
	if not TsfCustom.id_ok(st):
		return {}
	var b := wire_bytes(t, WIRE_MAX)
	if b.size() < 2 or b[0] != WIRE_V or b[1] > MAX_CUSTOM:
		return {}
	var at := 2 + b[1] * 16
	if b.size() < at or (b.size() - at) % 16 != 0 or (b.size() - at) / 16 > MAX:
		return {}
	var out := []
	for k in range(at, b.size(), 16):
		var di := int(b[k])
		var pi := int(b[k + 1]) & 127
		if pi >= PARTS.size() or (di >= 200 and di - 200 >= b[1]) or (di < 200 and di >= builtin().size()):
			continue
		var d: String = "c:" + b.slice(2 + (di - 200) * 16, 18 + (di - 200) * 16).hex_encode() if di >= 200 else builtin()[di]
		var n := Vector3.octahedron_decode(Vector2(b.decode_u16(k + 8) / 65535.0, b.decode_u16(k + 10) / 65535.0))
		out.append({"d": d, "p": PARTS[pi], "at": [b.decode_s16(k + 2) / 1000.0, b.decode_s16(k + 4) / 1000.0, b.decode_s16(k + 6) / 1000.0],
			"n": [n.x, n.y, n.z], "r": b.decode_u16(k + 12) * 360.0 / 65536.0, "s": b.decode_u16(k + 14) / 1000.0, "q": b[k + 1] >= 128})
	return {st: clean_list(out)}


# ============================================================ the old slots as marks

static var _spots := {}  # style's decals json -> its spots


static func _spots_of(m: MechModel) -> Array:
	var path := MechV3.asset(m, "decals")
	if path == "":
		return []
	if not _spots.has(path):
		var j = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
		_spots[path] = j if j is Array else []
	return _spots[path]


## The machine's fixed spots wearing the livery's slots, as marks: what it looks like with nothing placed by hand. A slot can
## have two spots (a shoulder's front and back). The numbers are the spots' own, not rounded.
static func defaults(m: MechModel, slots: Dictionary) -> Array:
	var out := []
	for e: Dictionary in _spots_of(m):
		var d := String(slots.get(String(e["slot"]), "none"))
		var part := String(e["part"])
		if d == "none" or not d in Livery.DECALS or not part in PARTS or not (m.style_state["v3_dest"] as Dictionary).has(part):
			continue
		# (the hatch's and the door's are written in the torso's frame: into the part's own)
		var at := vec(e["pos"])
		if part in ["hatch", "door"]:
			at = _in_torso(m, part).affine_inverse() * at
		out.append({"d": d, "p": part, "at": [at.x, at.y, at.z], "n": e["nrm"], "r": 0.0, "s": float(e["size"]), "q": true})
	return out


## The marks this model wears.
static func marks_of(m: MechModel) -> Array:
	var mk = m.livery.get("marks", null)
	if mk is Dictionary and mk.has(m.style_id()):
		return mk[m.style_id()]
	return defaults(m, m.livery.get("decals", {}))


## A flat square ("q") is only ever an old slot's: on its spot, its size, unturned. Anything else is cut to the armour, so a
## livery off the wire can't hang squares in the air.
static func _is_spot(m: MechModel, e: Dictionary) -> bool:
	if not e.get("q", false) or absf(fposmod(float(e["r"]) + 0.5, 360.0) - 0.5) > 0.02:
		return false
	for sp: Dictionary in _spots_of(m):
		if sp["part"] == e["p"] and absf(float(sp["size"]) - float(e["s"])) < 0.01:
			var at := vec(sp["pos"])
			if sp["part"] in ["hatch", "door"]:
				at = _in_torso(m, String(sp["part"])).affine_inverse() * at
			if at.distance_to(vec(e["at"])) < 0.02 and vec(sp["nrm"]).normalized().dot(vec(e["n"]).normalized()) > 0.999:
				return true
	return false


# ============================================================ the pictures: one texture array

static var _mat: ShaderMaterial
static var _arr: Texture2DArray
static var _layers: Array[Image] = []  # (every layer's picture, CELL px with its mipmaps)
static var _key_at := {}  # picture key -> its layer
static var _rect := {}  # picture key -> [uv rect, soft (0 / 1), width / height]
static var _fresh: Array[int] = []  # layers drawn since the last flush
static var _live: Array[WeakRef] = []  # every model wearing decals


## What tells one picture from another: the decal, its accent if it takes one, the unit number if it's that.
static func _key(d: String, accent: Color, number: int) -> String:
	if d.begins_with("c:"):
		return d
	return d + ("#" + accent.to_html(false) if DecalArt.uses_accent(d) else "") + ("#%d" % clampi(number, 0, 99) if d == "number" else "")


## The decal's picture as it is (null: an image not here, or not to be shown).
static func picture(d: String, accent: Color, number: int) -> Image:
	if d.begins_with("c:"):
		return DecalImages.image(d.substr(2))
	return Livery.decal_image(d, accent, number) if d in builtin() else null


## The decal's layer in the array, drawn the first time it's wanted; -1: no picture (or the array is full of ones in use).
static func layer_of(d: String, accent: Color, number: int) -> int:
	var key := _key(d, accent, number)
	if _key_at.has(key):
		return _key_at[key]
	var img := picture(d, accent, number)
	if img == null or img.get_width() > DecalImages.MAX_PX or img.get_height() > DecalImages.MAX_PX:
		return -1
	if _key_at.size() >= LAYERS_MAX:
		_sweep()
		if _key_at.size() >= LAYERS_MAX:
			return -1
	var at := _layers.size()
	var taken := _key_at.values()
	for k in _layers.size():
		if not k in taken:
			at = k
			break
	var w := img.get_width()
	var h := img.get_height()
	img = img.duplicate() as Image
	img.convert(Image.FORMAT_RGBA8)
	var soft := 0.0
	if not d.begins_with("c:") or maxi(w, h) <= 48:  # (pixel art: whole pixels, so the nearest filter shows it as drawn)
		var k := CELL / maxi(w, h)
		w *= k
		h *= k
		img.resize(w, h, Image.INTERPOLATE_NEAREST)
	else:
		soft = 1.0
	var cell := Image.create(CELL, CELL, false, Image.FORMAT_RGBA8)
	var o := Vector2i((CELL - w) / 2, (CELL - h) / 2)
	cell.blit_rect(img, Rect2i(0, 0, w, h), o)
	cell.fix_alpha_edges()  # (a soft edge doesn't go dark)
	cell.generate_mipmaps()
	if at == _layers.size():
		_layers.append(cell)
	else:
		_layers[at] = cell
	_fresh.append(at)
	_key_at[key] = at
	_rect[key] = [Rect2(Vector2(o) / CELL, Vector2(w, h) / CELL), soft, float(w) / float(h)]
	return at


## The new layers to the graphics card: one at a time into the array, the whole array again only when it has to grow.
static func _flush() -> void:
	if _fresh.is_empty():
		return
	var cap := _arr.get_layers() if _arr != null else 0
	if _layers.size() > cap:
		var all: Array[Image] = _layers.duplicate()
		var blank := Image.create(CELL, CELL, true, Image.FORMAT_RGBA8)
		while all.size() % LAYERS_STEP != 0:
			all.append(blank)
		if _arr == null:
			_arr = Texture2DArray.new()
		_arr.create_from_images(all)
	else:
		for k in _fresh:
			_arr.update_layer(_layers[k], k)
	_fresh.clear()


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/tsf_decal.gdshader")
	if _arr != null and _mat.get_shader_parameter(&"decals") != _arr:
		_mat.set_shader_parameter(&"decals", _arr)
		_mat.set_shader_parameter(&"decals_soft", _arr)
	return _mat


static func _models() -> Array:
	var out := []
	var keep: Array[WeakRef] = []
	for w in _live:
		var m = w.get_ref()
		if m != null and not (m as MechModel).is_queued_for_deletion():
			out.append(m)
			keep.append(w)
	_live = keep
	return out


## The array is full: the pictures no machine is wearing make room (a session of repainting).
static func _sweep() -> void:
	var used := {}
	for m: MechModel in _models():
		for e in marks_of(m):
			used[_key(String(e["d"]), Livery.col(m.livery, "accent"), m.number)] = true
	for k in _key_at.keys():
		if not used.has(k):
			_key_at.erase(k)
			_rect.erase(k)
	_meshes.clear()  # (they have their layers' numbers in them)


## An image arrived, went, or may no longer be shown: every machine that wears it built again. hash "": any custom image.
static func images_changed(hash := "") -> void:
	for k: String in _key_at.keys():
		if k.begins_with("c:") and (hash == "" or k == "c:" + hash) and DecalImages.image(k.substr(2)) == null:
			_key_at.erase(k)
			_rect.erase(k)
	_meshes.clear()
	for m: MechModel in _models():
		for e in marks_of(m):
			if String(e["d"]).begins_with("c:") and (hash == "" or e["d"] == "c:" + hash):
				build(m)
				break


# ============================================================ cutting one from the armour

static var _faces := {}  # "<shape_key>|<jump units>|<part>" -> {"v", "n" (a triangle's three in a row), "box", "tri" (TriangleMesh)}


static func _geo_key(m: MechModel, part: String) -> String:
	return "%s|%s|%s" % [m.shape_key(), m.livery.get("jump", "detail") if part.begins_with("unit") else "", part]


## A custom machine registered again or gone (MechV3.forget_custom): what was worked out from its shape.
static func forget(id: String) -> void:
	for c: Dictionary in [_faces, TsfPaint._segs]:
		for k: String in c.keys():
			if k.begins_with(id + "#"):
				c.erase(k)


## A big part's triangles by where they are (a player's model can have tens of thousands on one part, and a decal under the pointer is
## cut every frame): {"cells": {cell: [triangle's first corner, ...]}, "reach": the furthest any triangle runs from its middle}.
const GRID_FROM := 12000  # corners: a part with fewer is just gone through
const GRID_CELL := 0.5  # m
static func _grid(g: Dictionary) -> Dictionary:
	if not g.has("grid"):
		var v: PackedVector3Array = g["v"]
		var cells := {}
		var reach := 0.0
		for i in range(0, v.size(), 3):
			var mid := (v[i] + v[i + 1] + v[i + 2]) / 3.0
			reach = maxf(reach, maxf(mid.distance_squared_to(v[i]), maxf(mid.distance_squared_to(v[i + 1]), mid.distance_squared_to(v[i + 2]))))
			var k := Vector3i((mid / GRID_CELL).floor())
			if cells.has(k):
				(cells[k] as Array).append(i)
			else:
				cells[k] = [i]
		g["grid"] = {"cells": cells, "reach": sqrt(reach)}
	return g["grid"]


## The triangles that can be inside a box, in the mesh's order.
static func _near(g: Dictionary, lo: Vector3, hi: Vector3) -> Array:
	var v: PackedVector3Array = g["v"]
	if v.size() < GRID_FROM:
		return range(0, v.size(), 3)
	var gr := _grid(g)
	var pad := Vector3.ONE * float(gr["reach"])
	var a := Vector3i(((lo - pad) / GRID_CELL).floor())
	var b := Vector3i(((hi + pad) / GRID_CELL).floor())
	var cells: Dictionary = gr["cells"]
	var out := []
	if (b.x - a.x + 1) * (b.y - a.y + 1) * (b.z - a.z + 1) > cells.size():
		for k: Vector3i in cells:
			if k.x >= a.x and k.x <= b.x and k.y >= a.y and k.y <= b.y and k.z >= a.z and k.z <= b.z:
				out.append_array(cells[k])
	else:
		for x in range(a.x, b.x + 1):
			for y in range(a.y, b.y + 1):
				for z in range(a.z, b.z + 1):
					var l = cells.get(Vector3i(x, y, z))
					if l != null:
						out.append_array(l)
	out.sort()
	return out


## A part's armour triangles in its own frame.
static func geo(m: MechModel, part: String) -> Dictionary:
	var key := _geo_key(m, part)
	if not _faces.has(key):
		var mesh: ArrayMesh = (m.style_state.get("v3_parts", {}) as Dictionary).get(part)
		if mesh == null:
			return {}
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		for s in mesh.get_surface_count():
			var a := mesh.surface_get_arrays(s)
			var av: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var an: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(av.size()))
			for i in ix:
				v.append(av[i])
				n.append(an[i])
		var tri := TriangleMesh.new()
		tri.create_from_faces(v)
		_faces[key] = {"v": v, "n": n, "box": mesh.get_aabb(), "tri": tri}
	return _faces[key]


## A decal's axes on the armour: [x (its right), y (its top), n], the top as near the part's up as it goes, then turned r degrees.
static func axes(n: Vector3, r: float) -> Array:
	var up := Vector3.UP if absf(n.y) < 0.95 else Vector3(0, 0, -1)
	var y := (up - n * up.dot(n)).normalized()
	var x := y.cross(n)
	var a := deg_to_rad(r)
	return [x * cos(a) + y * sin(a), y * cos(a) - x * sin(a), n]


## The turn that puts a decal's top along `top` (in the part's frame), for a decal facing n.
static func turn_for(n: Vector3, top: Vector3) -> float:
	var ax := axes(n, 0.0)
	return fposmod(rad_to_deg(atan2(-top.dot(ax[0]), top.dot(ax[1]))), 360.0)


## The armour under a decal: the part's triangles facing its way inside its box, clipped to it. c, ax, half (its half width and
## height) and the result ([points, normals, uvs], three of each a triangle) are in the part's frame.
static func cut(g: Dictionary, c: Vector3, ax: Array, half: Vector2) -> Array:
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	var ou := PackedVector2Array()
	if g.is_empty():
		return [ov, on, ou]
	var x: Vector3 = ax[0]
	var y: Vector3 = ax[1]
	var n: Vector3 = ax[2]
	var deep := clampf(maxf(half.x, half.y) * 0.8 + 0.1, 0.2, 1.1)
	var r := Vector3(half.x, half.y, deep).length()
	if not (g["box"] as AABB).grow(r).has_point(c):
		return [ov, on, ou]
	var v: PackedVector3Array = g["v"]
	var nm: PackedVector3Array = g["n"]
	var lo := c - Vector3(r, r, r)
	var hi := c + Vector3(r, r, r)
	for i: int in _near(g, lo, hi):
		var p0 := v[i]
		var p1 := v[i + 1]
		var p2 := v[i + 2]
		var t0 := p0.min(p1).min(p2)
		var t1 := p0.max(p1).max(p2)
		if t0.x > hi.x or t1.x < lo.x or t0.y > hi.y or t1.y < lo.y or t0.z > hi.z or t1.z < lo.z:
			continue
		var fn := (p2 - p0).cross(p1 - p0)  # (Godot's front faces wind clockwise)
		if fn.length_squared() < 1e-14:
			continue
		fn = fn.normalized()
		if fn.dot(n) < FACING:
			continue
		# [point, normal], the point in the decal's own box: x, y across it, z out of the armour
		var poly := []
		for j in 3:
			var q := v[i + j] - c
			poly.append([Vector3(q.dot(x), q.dot(y), q.dot(n)), nm[i + j]])
		for side: Array in [[0, half.x], [1, half.y], [2, deep]]:
			poly = _clip(poly, side[0], 1.0, side[1])
			poly = _clip(poly, side[0], -1.0, side[1])
			if poly.size() < 3:
				break
		for j in range(1, poly.size() - 1):
			for e: Array in [poly[0], poly[j], poly[j + 1]]:
				var q: Vector3 = e[0]
				ov.append(c + x * q.x + y * q.y + n * (q.z + LIFT))
				on.append((e[1] as Vector3).normalized())
				ou.append(Vector2(0.5 + q.x / (half.x * 2.0), 0.5 - q.y / (half.y * 2.0)))
	return [ov, on, ou]


static func _clip(poly: Array, axis: int, s: float, lim: float) -> Array:
	var out := []
	for i in poly.size():
		var a: Array = poly[i]
		var b: Array = poly[(i + 1) % poly.size()]
		var da := lim - (a[0] as Vector3)[axis] * s
		var db := lim - (b[0] as Vector3)[axis] * s
		if da >= 0.0:
			out.append(a)
		if (da >= 0.0) != (db >= 0.0):
			var k := da / (da - db)
			out.append([(a[0] as Vector3).lerp(b[0], k), (a[1] as Vector3).lerp(b[1], k)])
	return out


## A decal's flat square on an old slot's spot.
static func _square(c: Vector3, ax: Array, half: Vector2) -> Array:
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	var ou := PackedVector2Array()
	for q: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		ov.append(c + (ax[0] as Vector3) * q.x * half.x + (ax[1] as Vector3) * q.y * half.y)
		on.append(ax[2])
		ou.append(Vector2(0.5 + q.x * 0.5, 0.5 - q.y * 0.5))
	return [ov, on, ou]


# ============================================================ on the model

## Where a part's frame stands in the torso's, shut and at rest (BODY parts only).
static func _in_torso(m: MechModel, part: String) -> Transform3D:
	var at: Array = m.style_state["v3_dest"][part]
	if at[0] == m.torso:
		return at[1]
	if not m.style_state.has("decal_rest"):
		m.style_state["decal_rest"] = {}
	var rest: Dictionary = m.style_state["decal_rest"]
	if not rest.has(part):
		rest[part] = (at[0] as Node3D).transform * (at[1] as Transform3D)  # (the first time: as it's built, everything shut: build())
	return rest[part]


## The pieces of one mark: [[part, points, normals, uvs], ...] in each part's own frame.
static var _cuts := {}
static func pieces(m: MechModel, e: Dictionary, aspect: float) -> Array:
	var part := String(e["p"])
	var dest: Dictionary = m.style_state["v3_dest"]
	if not dest.has(part):
		return []
	var flat := _is_spot(m, e)
	var key := "%s|%s|%s|%s|%s|%s|%s" % [_geo_key(m, part), e["at"], e["n"], e["r"], e["s"], snappedf(aspect, 0.001), flat]
	if _cuts.has(key):
		return _cuts[key]
	var c := vec(e["at"])
	var ax := axes(vec(e["n"]).normalized(), float(e["r"]))
	var s := float(e["s"]) * 0.5
	var half := Vector2(s, s / aspect) if aspect >= 1.0 else Vector2(s * aspect, s)
	var out := []
	if flat:
		out.append([part] + _square(c, ax, half))
	else:
		for p: String in (BODY if part in BODY else [part]):
			if not dest.has(p):
				continue
			var xf := Transform3D.IDENTITY
			if p != part:  # (the decal in the neighbour's frame)
				xf = _in_torso(m, p).affine_inverse() * _in_torso(m, part)
			var got := cut(geo(m, p), xf * c, [xf.basis * (ax[0] as Vector3), xf.basis * (ax[1] as Vector3), xf.basis * (ax[2] as Vector3)], half)
			if not (got[0] as PackedVector3Array).is_empty():
				out.append([p] + got)
	if _cuts.size() > 1024:
		_cuts.clear()
	_cuts[key] = out
	return out


## Every decal off the model.
static func clear(m: MechModel) -> void:
	for mi in m.style_state.get("decal_mis", []):
		if is_instance_valid(mi):
			m._fittings.erase(mi)
			mi.get_parent().remove_child(mi)
			mi.queue_free()
	m.style_state["decal_mis"] = []
	m.chest_decal = null


static var _meshes := {}  # everything that shapes one part's mesh -> that mesh (a wing in the same paint shares them)


## The model's decals (its livery's: marks_of), built or built again: a mesh a part that has any. extra: one more, not placed yet
## (the hangar's, under the pointer).
static func build(m: MechModel, extra := {}) -> void:
	if not m.style_state.has("v3_dest"):
		return
	clear(m)
	var dest: Dictionary = m.style_state["v3_dest"]
	for p: String in BODY:
		if dest.has(p):
			_in_torso(m, p)  # (noted now, while everything's shut)
	var list := marks_of(m)
	if not extra.is_empty():
		list = list + [extra]
	if list.is_empty():
		return
	var accent := Livery.col(m.livery, "accent")
	var by := {}  # node, and whether it's over the belly doors -> its decals' pieces
	for k in list.size():
		var e: Dictionary = list[k]
		var d := String(e["d"])
		var layer := layer_of(d, accent, m.number)
		if layer < 0:
			continue
		var rc: Array = _rect[_key(d, accent, m.number)]
		for pc: Array in pieces(m, e, rc[2]):
			var part := String(pc[0])
			var node: Node3D = dest[part][0]
			if part.begins_with("unit"):
				node = m.units[0 if part == "unitl" else 1]  # (not its near build's own node: they'd vanish where the plain one takes over)
			# (the chest's, over the Kagerou's belly doors: hidden while those are open, MechModel.set_board_b)
			var over: bool = part == "torso" and dest.has("bdoorr") and float(e["n"][2]) < -0.3
			var bk := "%d|%s" % [node.get_instance_id(), over]
			if not by.has(bk):
				by[bk] = {"node": node, "over": over, "key": "", "bits": []}
			by[bk]["key"] += "%s|%s|%s|%s|%d|%d;" % [_geo_key(m, part), d, [e["p"], e["at"], e["n"], e["r"], e["s"]], e.get("q", false), layer, k]
			(by[bk]["bits"] as Array).append([layer, rc, pc, dest[part][1], k, vec(e["n"]), _is_spot(m, e)])
	_flush()
	_note(m)
	if by.is_empty():
		return
	var mat := material()
	for bk: String in by:
		var b: Dictionary = by[bk]
		var mk := String(b["key"])
		if not _meshes.has(mk):
			if _meshes.size() > 256:
				_meshes.clear()
			_meshes[mk] = _mesh(b["bits"])
		var mi := MeshInstance3D.new()
		mi.name = "Decals"
		mi.mesh = _meshes[mk]
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = MechModel.lod_mid if m.use_mid_lod and MechModel.lod_mid < 1e8 else 0.0
		(b["node"] as Node3D).add_child(mi)
		(m.style_state["decal_mis"] as Array).append(mi)
		m._fittings.append(mi)
		if b["over"]:
			m.chest_decal = mi
			mi.visible = m.belly_open < 0.005


static func _note(m: MechModel) -> void:
	for w in _live:
		if w.get_ref() == m:
			return
	if _live.size() > 64:
		_models()
	_live.append(weakref(m))


static func _mesh(bits: Array) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	for b: Array in bits:
		var rect: Rect2 = b[1][0]
		var xf: Transform3D = b[3]
		var off: Vector3 = (b[5] as Vector3).normalized() * 0.0025 * (0.0 if b[6] else float(b[4]))  # (one over another: in the order they were placed; the old slots' squares stay just where they were)
		var pc: Array = b[2]
		var pv: PackedVector3Array = pc[1]
		var pn: PackedVector3Array = pc[2]
		var pu: PackedVector2Array = pc[3]
		for i in pv.size():
			v.append(xf * (pv[i] + off))
			n.append(xf.basis * pn[i])
			uv.append(rect.position + pu[i] * rect.size)
			uv2.append(Vector2(float(b[0]), float(b[1][1])))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	var st := SurfaceTool.new()
	st.create_from_arrays(a)
	st.index()
	return st.commit()


# ============================================================ pointing at the armour (the hangar)

## What a ray (world) meets first on the model: {"part", "at", "n" (the part's frame), "d"}; {"part": "head"} or {"part": "other"}
## where no decal goes (the head; a weapon, a hand, a pylon in the way); {} nothing at all.
static func pick(m: MechModel, from: Vector3, dir: Vector3) -> Dictionary:
	if not supports(m):
		return {}
	var best := {}
	var bd := INF
	var dest: Dictionary = m.style_state["v3_dest"]
	for part: String in PARTS + ["head"]:
		if not dest.has(part) or not (dest[part][0] as Node3D).is_visible_in_tree():
			continue
		var xf: Transform3D = (dest[part][0] as Node3D).global_transform * (dest[part][1] as Transform3D)
		var h := hit(m, part, xf.affine_inverse() * from, (xf.basis.inverse() * dir).normalized())
		if not h.is_empty():
			var d := from.distance_to(xf * (h["at"] as Vector3))
			if d < bd:
				bd = d
				best = {"part": part, "at": h["at"], "n": h["n"], "d": d} if part != "head" else {"part": "head", "d": d}
	# (anything else drawn in front of it: the guns, the sword, the hands on their own nodes)
	for g in m.find_children("*", "MeshInstance3D", true, false):
		var mi := g as MeshInstance3D
		if mi.mesh == null or mi.skin != null or mi in m._part_mis or mi == m._sil or mi.material_override == _mat or not mi.is_visible_in_tree() \
				or mi in m.flames or mi in m._hazes or mi in m.retro_flames or mi.has_meta("own_mesh"):  # (own_mesh: a custom machine's own-material part, the same shape as its painted part)
			continue
		if (mi.global_transform * mi.mesh.get_aabb()).intersects_ray(from, dir) == null:
			continue
		if not _others.has(mi.mesh):
			if _others.size() > 64:
				_others.clear()
			_others[mi.mesh] = mi.mesh.generate_triangle_mesh()
		var inv := mi.global_transform.affine_inverse()
		var tm: TriangleMesh = _others[mi.mesh]
		var r: Dictionary = tm.intersect_ray(inv * from, (inv.basis * dir).normalized()) if tm != null else {}
		if not r.is_empty():
			var d := from.distance_to(mi.global_transform * (r["position"] as Vector3))
			if d < bd - 0.05:
				bd = d
				best = {"part": "other", "d": d}
	return best


static var _others := {}  # mesh -> its TriangleMesh


## A ray in a part's frame against that part's armour: {"at", "n"} or {}.
static func hit(m: MechModel, part: String, from: Vector3, dir: Vector3) -> Dictionary:
	var g := geo(m, part)
	if g.is_empty():
		return {}
	var r: Dictionary = (g["tri"] as TriangleMesh).intersect_ray(from, dir)
	if r.is_empty():
		return {}
	var n: Vector3 = (r["normal"] as Vector3).normalized()
	return {"at": r["position"], "n": -n if n.dot(dir) > 0.0 else n}


## A mark put back down on its part's armour after a move ({} if there's none under it).
static func settle(m: MechModel, e: Dictionary) -> Dictionary:
	var n := vec(e["n"]).normalized()
	var h := hit(m, String(e["p"]), vec(e["at"]) + n * 0.8, -n)
	if h.is_empty() or (h["at"] as Vector3).distance_to(vec(e["at"])) > 0.9:
		return {}
	var out := e.duplicate(true)
	out.erase("q")
	out["at"] = arr(h["at"])
	out["n"] = arr(h["n"], 0.0001)
	return out


## The same decal on the other side: the twin part (a left one's right one), or across the middle of one that has no twin.
static func mirrored(m: MechModel, e: Dictionary) -> Dictionary:
	var out := e.duplicate(true)
	var p := String(e["p"])
	var stem := p.left(-1)
	out["p"] = stem + ("r" if p.ends_with("l") else "l") if stem + "r" in PARTS and stem + "l" in PARTS else p
	out["at"] = [-float(e["at"][0]), e["at"][1], e["at"][2]]
	out["n"] = [-float(e["n"][0]), e["n"][1], e["n"][2]]
	out["r"] = fposmod(-float(e["r"]), 360.0)
	if e.get("q", false) and _is_spot(m, out):
		return out
	var down := settle(m, out)
	if down.is_empty():
		return {}
	down["n"] = out["n"]  # (its own facing, not that of the one face under its middle: the twin of what was placed)
	return down
