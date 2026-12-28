class_name ProjectileKind
extends RefCounted
## WHAT A GUN FIRES (list item 32, 0.7.10: projectiles, missiles and pauldron racks in JSON for modders). A hand gun's file
## (data/equipment/guns/<id>.json) or a rack's (data/equipment/racks/<id>.json) may carry a "projectile" block; Equipment reads
## it ONCE into one of these (typed fields), kept on the gun's stats as "pj" (Weapons' "gs") and on the rack. Nothing reads the
## JSON again: the flight (ProjectilePass) reads only these fields.
##
##   "kind"      "round" (the default: the game's own traced round), "explosive" (a burst where it lands: "radius", "damage",
##               "falloff"), "beam" (hitscan: a line "range" m long and "width" m wide, drawn a moment: lasers, flamers), "missile"
##               (a slow rocket that homes on what's locked: "turn", "accel", "fuel", "arm", its burst as "explosive")
##   "speed"     m/s, over the gun's stats "speed" (a missile's: its top speed)
##   "gravity"   x the fall a round has (1 as the game's; 0 flies straight)
##   "pierce"    BETA a round or a beam goes on through (the 120 mm slug's way), each struck in full
##   "radius" "damage" "falloff"   the burst: metres, its damage at the middle, the share it loses by the edge (0..1)
##   "range" "width"   a beam's
##   "tracer"    {"color": [r, g, b, a] (0..1) or "#rrggbb", "width": x, "length": x}: the streak drawn
##   "model" "model_scale"   a res:// mesh (or a scene with one) drawn on a slow projectile, nose along -Z
##   missile: "turn" deg/s, "accel" m/s2, "fuel" s of motor, "arm" m before it can go off, "lock_range" m, "lock_cone" deg off
##            the reticle the seeker looks, "launch_speed" m/s out of the tube, "smoke" (true: a smoke trail)
## Every value is checked here: out of range to the nearest, a wrong type left out, a line in the log each (EQUIPMENT: ...).
## docs/MODDING.md "Projectiles, missiles and racks".

const KINDS := ["round", "explosive", "beam", "missile"]
const ROUND := 0
const EXPLOSIVE := 1
const BEAM := 2
const MISSILE := 3
## [min, max] per number (the defaults are the fields' own below).
const NUMS := {"speed": [30.0, 1600.0], "gravity": [0.0, 3.0], "pierce": [0.0, 20.0], "radius": [1.0, 60.0], "damage": [0.0, 500.0],
	"falloff": [0.0, 1.0], "range": [50.0, 1600.0], "width": [0.1, 6.0], "model_scale": [0.05, 10.0], "turn": [10.0, 720.0],
	"accel": [10.0, 1000.0], "fuel": [0.5, 20.0], "arm": [0.0, 500.0], "lock_range": [100.0, 3000.0], "lock_cone": [1.0, 45.0],
	"launch_speed": [10.0, 200.0]}
const MISSILE_TOP := 600.0  # (a missile's "speed" at most: a rocket, not a round)
const TRACER_W := [0.2, 5.0]
const TRACER_L := [0.2, 10.0]

var kind := ROUND
var speed := 0.0  # 0: the gun's own
var gravity := 1.0
var pierce := 0
var radius := 8.0
var damage := 10.0
var falloff := 0.5
var range_m := 800.0
var width := 1.0
var tint := Color(0, 0, 0, 0)  # (alpha 0: the game's own colour)
var tr_w := 1.0
var tr_len := 1.0
var model := ""
var model_scale := 1.0
var turn := 120.0
var accel := 200.0
var fuel := 5.0
var arm := 30.0
var lock_range := 1500.0
var lock_cone := 10.0
var launch_speed := 40.0
var smoke := true
## A missile's launcher's "lock" block (the rack's or the gun's file, not this block: MissileLock.Cfg, set by Equipment), its
## seeker's numbers; the cone and the range are lock_cone / lock_range here. null: not a missile.
var lock = null
## A "round" that only changes its look and speed: flown by the game's own pass (Weapons._tracers, the native one), no cost.
var plain := true
var mesh_xf := Transform3D.IDENTITY  # (a scene's mesh: its own place in the scene)
var _mesh: Mesh = null
var _mesh_tried := false


## The block read and checked: [ProjectileKind or null, [notes]] (null: no block, or one that isn't an object).
static func parse(d) -> Array:
	var notes: Array[String] = []
	if d == null:
		return [null, notes]
	if not d is Dictionary:
		notes.append("\"projectile\" must be an object: left out")
		return [null, notes]
	var pk := ProjectileKind.new()
	var k := String(d.get("kind", "round")).to_lower() if d.get("kind", "round") is String else ""
	if not k in KINDS:
		notes.append("projectile \"kind\" must be one of %s: \"round\"" % ", ".join(KINDS))
		k = "round"
	pk.kind = KINDS.find(k)
	for key in d:
		if not (key in NUMS or key in ["kind", "tracer", "model", "smoke"]):
			notes.append("projectile \"%s\" isn't one the game knows: left out" % str(key).substr(0, 40))
	var v := {}
	for key: String in NUMS:
		if not d.has(key):
			continue
		var x = d[key]
		if not (x is float or x is int) or not is_finite(float(x)):
			notes.append("projectile \"%s\" must be a number: left out" % key)
			continue
		var lo: float = NUMS[key][0]
		var hi: float = NUMS[key][1]
		if key == "speed" and pk.kind == MISSILE:
			hi = MISSILE_TOP
		var n := clampf(float(x), lo, hi)
		if key == "pierce":
			n = roundf(n)
		if n != float(x):
			notes.append("projectile \"%s\" %s -> %s (%s to %s)" % [key, x, n, lo, hi])
		v[key] = n
	pk.speed = float(v.get("speed", 250.0 if pk.kind == MISSILE else 0.0))
	pk.gravity = float(v.get("gravity", 1.0))
	pk.pierce = int(v.get("pierce", 0.0))
	pk.radius = float(v.get("radius", 8.0))
	pk.damage = float(v.get("damage", 10.0))
	pk.falloff = float(v.get("falloff", 0.5))
	pk.range_m = float(v.get("range", 800.0))
	pk.width = float(v.get("width", 1.0))
	pk.model_scale = float(v.get("model_scale", 1.0))
	pk.turn = float(v.get("turn", 120.0))
	pk.accel = float(v.get("accel", 200.0))
	pk.fuel = float(v.get("fuel", 5.0))
	pk.arm = float(v.get("arm", 30.0))
	pk.lock_range = float(v.get("lock_range", 1500.0))
	pk.lock_cone = float(v.get("lock_cone", 10.0))
	pk.launch_speed = float(v.get("launch_speed", 40.0))
	pk.smoke = bool(d.get("smoke", true)) if d.get("smoke", true) is bool else true
	var tr = d.get("tracer", null)
	if tr != null:
		if tr is Dictionary:
			if tr.has("color"):
				var c = _color(tr["color"])
				if c == null:
					notes.append("projectile tracer \"color\" must be [r, g, b] or [r, g, b, a] (0 to 1) or \"#rrggbb\": left out")
				else:
					pk.tint = c
			pk.tr_w = _num(tr, "width", TRACER_W, 1.0, notes)
			pk.tr_len = _num(tr, "length", TRACER_L, 1.0, notes)
		else:
			notes.append("projectile \"tracer\" must be an object: left out")
	if d.has("model"):
		var p := String(d["model"]) if d["model"] is String else ""
		if p.begins_with("res://") and not p.contains("..") and p.length() <= 200 and ResourceLoader.exists(p):
			pk.model = p
		else:
			notes.append("projectile \"model\" must be a res:// path to a mesh or a scene in the game or the mod: left out")
	pk.plain = pk.kind == ROUND and pk.pierce == 0 and pk.model == "" and is_equal_approx(pk.gravity, 1.0)
	return [pk, notes]


static func _num(d: Dictionary, k: String, r: Array, dflt: float, notes: Array[String]) -> float:
	if not d.has(k):
		return dflt
	var x = d[k]
	if not (x is float or x is int) or not is_finite(float(x)):
		notes.append("projectile tracer \"%s\" must be a number: left out" % k)
		return dflt
	var n := clampf(float(x), float(r[0]), float(r[1]))
	if n != float(x):
		notes.append("projectile tracer \"%s\" %s -> %s (%s to %s)" % [k, x, n, r[0], r[1]])
	return n


static func _color(v) -> Variant:
	if v is String and Color.html_is_valid(String(v)):
		var c := Color.html(String(v))
		return Color(c.r, c.g, c.b, 0.6)
	if v is Array and ((v as Array).size() == 3 or (v as Array).size() == 4):
		var out := Color(0, 0, 0, 0.6)
		for i in (v as Array).size():
			if not (v[i] is float or v[i] is int) or not is_finite(float(v[i])):
				return null
			out[i] = clampf(float(v[i]), 0.0, 1.0)
		out.a = maxf(out.a, 0.05)
		return out
	return null


## The model's mesh (a Mesh resource, or the first MeshInstance3D's in a scene), loaded once; null for none.
func mesh() -> Mesh:
	if _mesh_tried:
		return _mesh
	_mesh_tried = true
	if model == "":
		return null
	var r = load(model)
	if r is Mesh:
		_mesh = r
	elif r is PackedScene:
		var n: Node = (r as PackedScene).instantiate()
		var mi := _first_mesh(n)
		if mi != null:
			_mesh = mi.mesh
			var q: Node = mi
			while q != null and q != n:
				if q is Node3D:
					mesh_xf = (q as Node3D).transform * mesh_xf
				q = q.get_parent()
		n.free()
	if _mesh == null:
		print("EQUIPMENT: projectile model %s has no mesh: drawn as a streak" % model)
	return _mesh


static func _first_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return n
	for c in n.get_children():
		var m := _first_mesh(c)
		if m != null:
			return m
	return null


## A burst's size on screen, m.
func burst_size() -> float:
	return clampf(radius * 0.8, 3.0, 40.0)


## One line for --equipment-check (modders' check of what was read).
func describe() -> String:
	var s := "%s speed %s gravity %.2f pierce %d" % [KINDS[kind], ("%.0f" % speed) if speed > 0.0 else "the gun's", gravity, pierce]
	if kind == BEAM:
		s += " range %.0f width %.1f" % [range_m, width]
	if kind == EXPLOSIVE or kind == MISSILE:
		s += " radius %.1f damage %.1f falloff %.2f" % [radius, damage, falloff]
	if kind == MISSILE:
		s += " turn %.0f accel %.0f fuel %.1f arm %.0f lock %.0f m / %.0f deg launch %.0f%s" % [turn, accel, fuel, arm, lock_range, lock_cone, launch_speed, "" if smoke else " no smoke"]
		if lock != null:
			s += " | " + String(lock.describe())
	if tint.a > 0.0:
		s += " tracer #%s w %.1f l %.1f" % [tint.to_html(false), tr_w, tr_len]
	if model != "":
		s += " model %s x%.1f" % [model, model_scale]
	return s
