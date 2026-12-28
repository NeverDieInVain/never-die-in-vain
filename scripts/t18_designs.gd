class_name T18Designs
extends RefCounted
## The Type-18A 36 mm assault cannon, second design pass (2026-10-12): four variants for the
## Developer to pick from (renders: builds/trailer/rifle_design/rifle_options.png, .blend files in
## docs/art/weapons/). All share the current Type-18A's hand frame: the grip's top at GRIP raked
## back RAKE, the palm at the origin on the forearm's end, the bore at y 1.6, barrel along -Z, in
## rifle units (x0.62 m on the machine, x1 in the first-person view).
##
## The forearm rides behind the hand: anything behind z 0.5 stays above y 1.45 or outboard of
## |x| 1.2 (tools/check_rifle_hold.gd measures it per pose).
##
## Parts are MechModel._pmesh's: ["b", size, pos, rot_deg, colour, 0, finish, level] boxes,
## ["k", size, pos, rot, colour, chamfer, finish, level, taper] chamfered / tapered boxes and
## ["c", Vector2(radius, length), pos, rot, colour, sides, finish, level, rear radius ratio]
## cylinders. level 1/2: dropped from the 1st/2nd mesh LOD on (bolts, slots, small greebles).
##
##   t18r  A  REFINED: the sheet's layout, re-cut: chamfered stepped receiver, recessed well,
##            raked faces, round barrel and ported round brake, underslung rod launcher.
##   t18s  B  BRACE STOCK: A's front end, a skeletal folding stock riding over the forearm with a
##            pad braced on its armour.
##   t18b  C  BULLPUP: the action behind the hand over the forearm, the magazine behind the grip
##            (canted in on the inner flank), a long fluted barrel in a slim round shroud.
##   t18h  D  HEAVY: fat round finned shroud, a big drum ahead of the grip, a prominent 120 mm
##            breech-loading tube under the barrel, a buffer tube over the forearm.

const DESIGNS := ["t18r", "t18s", "t18b", "t18h", "t18x"]
const GRIP := Vector3(0, 0.82, -0.2)
const RAKE := 0.24
const BORE := 1.6

## Attach points per design (WeaponMeshes.POINTS merges these in).
const POINTS := {
	"t18r": {"muzzle": Vector3(0, BORE, -9.62), "port": Vector3(0.68, 1.95, -0.9), "mag": Vector3(0, -0.42, -2.2),
		"grip": GRIP, "rake": RAKE, "mesh_pos": Vector3.ZERO, "mag_size": Vector3(0.58, 1.12, 0.62), "baked": true},
	"t18s": {"muzzle": Vector3(0, BORE, -9.62), "port": Vector3(0.68, 1.95, -0.9), "mag": Vector3(0, -0.42, -2.2),
		"grip": GRIP, "rake": RAKE, "mesh_pos": Vector3.ZERO, "mag_size": Vector3(0.58, 1.12, 0.62), "baked": true},
	"t18b": {"muzzle": Vector3(0, BORE, -10.1), "port": Vector3(0.72, 2.0, 1.1), "mag": Vector3(-1.62, 0.6, 1.55),
		"grip": GRIP, "rake": RAKE, "mesh_pos": Vector3.ZERO, "mag_size": Vector3(0.3, 1.2, 0.55), "baked": true},
	# B2 (the Developer's pick, 2026-10-12: "option B, full redesign along that line").
	"t18x": {"muzzle": Vector3(0, BORE, -9.55), "port": Vector3(0.7, 2.02, -0.75), "mag": Vector3(0, -0.24, -2.38),
		"grip": GRIP, "rake": RAKE, "mesh_pos": Vector3.ZERO, "mag_size": Vector3(0.56, 1.15, 0.62), "baked": true},
	"t18h": {"muzzle": Vector3(0, BORE, -9.9), "port": Vector3(0.82, 1.95, -0.7), "mag": Vector3(0, -0.55, -2.35),
		"grip": GRIP, "rake": RAKE, "mesh_pos": Vector3.ZERO, "mag_size": Vector3(0.7, 1.15, 1.15), "baked": true},
}

const BODY := Color(0.2, 0.22, 0.3)  # the sheet's navy
const PLATE := Color(0.26, 0.28, 0.37)  # lighter navy: covers, proud panels
const FURN := Color(0.13, 0.14, 0.18)  # dark furniture: grips, rails, collars
const MAGC := Color(0.17, 0.19, 0.25)
const STEEL := Color(0.36, 0.37, 0.4)  # machined: brakes, rings, pins
const TUBE := Color(0.15, 0.16, 0.19)  # barrel steel
const HOLE := Color(0.03, 0.03, 0.035)
const GLASS := Color(0.05, 0.08, 0.1)
const PAD := Color(0.09, 0.09, 0.1)  # rubber

var P := []
var side := 1.0
var cols := {}
const ZZ := Vector3(90, 0, 0)  # a cylinder along z (its +y "top" end to the rear)
const XX := Vector3(0, 0, 90)  # a cylinder along x


func _init(p_side: float, p_cols: Dictionary) -> void:
	side = p_side
	cols = p_cols


## The parts of a design (with the hand in cols {hand, armour, accent}); mag false: without its
## magazine (mid-reload).
static func parts(design: String, p_side: float, p_cols: Dictionary, mag := true) -> Array:
	var d := T18Designs.new(p_side, p_cols)
	match design:
		"t18x":
			d._b2(mag)
		"t18s":
			d._front_a(mag)
			d._stock_b()
		"t18b":
			d._bullpup_c(mag)
		"t18h":
			d._heavy_d(mag)
		_:
			d._front_a(mag)
			d._rear_a()
	d._grip_hand()
	return d.P


func _mx(at: Vector3) -> Vector3:
	return Vector3(at.x * side, at.y, at.z)


func _mr(rot: Vector3) -> Vector3:
	return Vector3(rot.x, rot.y * side, rot.z * side)


func b(sz: Vector3, at: Vector3, col: Color, fin := MechModel.GF_BODY, lvl := 0, rot := Vector3.ZERO) -> void:
	P.append(["b", sz, _mx(at), _mr(rot), col, 0, fin, lvl])


## A chamfered box; taper (front section x, y scale, front raise) for raked / tapered noses.
func k(sz: Vector3, at: Vector3, col: Color, ch := 0.08, fin := MechModel.GF_BODY, lvl := 0, rot := Vector3.ZERO, taper := Vector3(1, 1, 0)) -> void:
	P.append(["k", sz, _mx(at), _mr(rot), col, ch, fin, lvl, taper])


## A cylinder along z (length l); rr: its rear end's radius / r (a taper).
func c(r: float, l: float, at: Vector3, col: Color, sides := 12, fin := MechModel.GF_RING, lvl := 0, rr := 1.0, rot := ZZ) -> void:
	P.append(["c", Vector2(r, l), _mx(at), _mr(rot), col, sides, fin, lvl, rr])


## A row of bolt heads (little hex studs) on a side face at x (outward sign sx).
func bolts(sx: float, x: float, y: float, zs: Array, lvl := 2) -> void:
	for z: float in zs:
		c(0.055, 0.06, Vector3(sx * x, y, z), STEEL, 6, MechModel.GF_RING, lvl, 1.0, XX)


## Vent slots on both flanks of a part whose side faces sit at |x| = x.
func slots(x: float, ys: Array, zs: Array, h := 0.12, l := 0.42) -> void:
	for sx: float in [-1.0, 1.0]:
		for y: float in ys:
			for z: float in zs:
				b(Vector3(0.05, h, l), Vector3(sx * x, y, z), HOLE, MechModel.GF_PLAIN, 1)


# --- shared pieces -----------------------------------------------------------------------------

## The pistol grip (raked, a palm swell, the trigger guard and trigger) and the TSF's hand round
## it (WeaponMeshes.HAND, in the grip's frame).
func _grip_hand() -> void:
	var gb := Basis(Vector3.RIGHT, -RAKE)
	var RK := Vector3(-rad_to_deg(RAKE), 0, 0)
	k(Vector3(0.56, 2.0, 0.8), GRIP + gb * Vector3(0, -1.0, 0), FURN, 0.12, MechModel.GF_BODY, 0, RK, Vector3(1, 1, 0))
	k(Vector3(0.62, 0.22, 0.95), GRIP + gb * Vector3(0, -2.05, 0.02), FURN, 0.06, MechModel.GF_BODY, 0, RK)  # its heel
	b(Vector3(0.16, 0.1, 1.0), Vector3(0, -0.08, -0.95), FURN, MechModel.GF_RING)
	b(Vector3(0.16, 0.92, 0.1), Vector3(0, 0.37, -1.42), FURN, MechModel.GF_RING)
	var hand: Color = cols["hand"]
	var arm: Color = cols["armour"]
	for i in WeaponMeshes.HAND.size():
		var h: Array = WeaponMeshes.HAND[i]
		var col: Color = arm if h[2] == "armour" else (hand.lightened(0.08) if h[2] == "finger" else hand)
		var lvl := 2 if i >= 5 and i <= 7 else 0
		b(h[1], GRIP + gb * (h[0] as Vector3), col, MechModel.GF_PAINT, lvl, RK)


## A box magazine hanging from (0, top, z) canted forward, ribbed, a slanted base plate and an
## accent band; its well always (a recessed lip round the mouth).
func _box_mag(z: float, top: float, w: float, h: float, d: float, cant: float, mag: bool) -> void:
	k(Vector3(w + 0.2, 0.42, d + 0.34), Vector3(0, top + 0.12, z), FURN, 0.06)  # the well
	b(Vector3(w + 0.05, 0.08, d + 0.08), Vector3(0, top - 0.11, z), HOLE, MechModel.GF_PLAIN, 1)  # its mouth shadow
	if not mag:
		return
	var mb := Basis(Vector3.RIGHT, deg_to_rad(cant))
	var MT := Vector3(cant, 0, 0)
	var mc := Vector3(0, top, z) + mb * Vector3(0, -h * 0.5, 0)
	k(Vector3(w, h, d), mc, MAGC, 0.1, MechModel.GF_DRUM, 0, MT, Vector3(1, 1, 0))
	for sx: float in [-1.0, 1.0]:  # the stiffening ribs down each face
		for zz: float in [d * 0.22, -d * 0.22]:
			b(Vector3(0.06, h * 0.72, 0.12), mc + mb * Vector3(sx * w * 0.5, 0.05, zz), PLATE, MechModel.GF_RING, 2, MT)
	b(Vector3(w + 0.04, 0.14, d + 0.04), mc + mb * Vector3(0, -h * 0.5 + 0.28, 0), cols["accent"], MechModel.GF_PAINT, 0, MT)
	k(Vector3(w + 0.12, 0.2, d + 0.14), mc + mb * Vector3(0, -h * 0.5 - 0.06, 0), FURN, 0.06, MechModel.GF_BODY, 0, MT + Vector3(-6, 0, 0))


## The sensor block on a riser at z: chamfered housing, sun hood, the glass both ends, accent tabs.
func _sensor(z: float, y: float, w := 0.75) -> void:
	k(Vector3(0.36, 0.18, 1.0), Vector3(0, y - 0.38, z), FURN, 0.04)
	k(Vector3(w, 0.6, 1.35), Vector3(0, y, z), BODY, 0.12, MechModel.GF_BODY, 0, Vector3.ZERO, Vector3(0.92, 0.9, 0.02))
	k(Vector3(w + 0.1, 0.08, 0.38), Vector3(0, y + 0.34, z - 0.72), FURN, 0.02, MechModel.GF_BODY, 2)
	b(Vector3(w * 0.7, 0.34, 0.04), Vector3(0, y + 0.01, z - 0.69), GLASS, MechModel.GF_LENS)
	b(Vector3(w * 0.62, 0.28, 0.04), Vector3(0, y, z + 0.69), GLASS, MechModel.GF_LENS, 1)
	for sx: float in [-1.0, 1.0]:
		b(Vector3(0.04, 0.12, 0.5), Vector3(sx * (w * 0.5 + 0.01), y + 0.12, z + 0.2), cols["accent"], MechModel.GF_PAINT, 1)


## A round ported muzzle brake from z0 forward (length l, radius r): a turned core, ported side
## windows (dark slots through it), ring baffles and a dished end with the bore.
func _brake(z0: float, l: float, r: float, y := BORE) -> void:
	c(r, l, Vector3(0, y, z0 - l * 0.5), STEEL, 10, MechModel.GF_BRAKE, 0, 0.94)
	for j in 3:
		var z := z0 - l * (0.22 + j * 0.27)
		for sx: float in [-1.0, 1.0]:
			b(Vector3(0.06, r * 1.0, l * 0.16), Vector3(sx * r * 0.93, y, z), HOLE, MechModel.GF_PLAIN, 1)
		c(r * 1.08, 0.07, Vector3(0, y, z - l * 0.13), STEEL, 10, MechModel.GF_RING, 2)
	c(r * 1.1, 0.12, Vector3(0, y, z0 - l + 0.05), STEEL, 10, MechModel.GF_BRAKE)
	c(r * 0.5, 0.05, Vector3(0, y, z0 - l - 0.02), HOLE, 8, MechModel.GF_BORE)


# --- A: refined Type-18A -------------------------------------------------------------------------

## Receiver, magazine, shroud, barrel, brake and the rod launcher: A's (and B's) front end.
func _front_a(mag: bool) -> void:
	var acc: Color = cols["accent"]
	# Receiver: a chamfered slab raked down at its nose, the lower (trigger housing) stepped in,
	# the top cover proud with a step, the front collar to the shroud.
	k(Vector3(1.3, 1.5, 3.9), Vector3(0, 1.7, -1.25), BODY, 0.14, MechModel.GF_BODY, 0, Vector3.ZERO, Vector3(1, 0.9, -0.05))
	k(Vector3(1.1, 0.26, 3.1), Vector3(0, 0.86, -1.3), FURN, 0.06)
	k(Vector3(1.12, 0.26, 2.6), Vector3(0, 2.58, -1.05), PLATE, 0.1, MechModel.GF_COVER, 0, Vector3.ZERO, Vector3(0.9, 1, -0.04))
	k(Vector3(0.8, 0.12, 1.1), Vector3(0, 2.75, -0.35), FURN, 0.04, MechModel.GF_BODY, 1)  # the cover's latch step
	k(Vector3(1.4, 1.3, 0.4), Vector3(0, 1.66, -3.2), FURN, 0.18, MechModel.GF_RING)
	for sx: float in [-1.0, 1.0]:  # proud armour panels on the flanks with their bolt rows; a seam
		k(Vector3(0.1, 0.62, 1.5), Vector3(sx * 0.68, 1.42, -2.2), PLATE, 0.03, MechModel.GF_BODY, 2, Vector3.ZERO, Vector3(1, 0.8, -0.04))
		bolts(sx, 0.74, 1.62, [-1.65, -2.75])
		b(Vector3(0.03, 0.04, 3.6), Vector3(sx * 0.655, 2.22, -1.25), HOLE, MechModel.GF_PLAIN, 2)
	b(Vector3(0.04, 0.24, 0.72), Vector3(0.66, 1.95, -0.9), HOLE, MechModel.GF_PLAIN, 1)  # ejection port (outer side)
	k(Vector3(0.12, 0.08, 0.92), Vector3(0.7, 2.12, -0.9), FURN, 0.02, MechModel.GF_RING, 1)  # its deflector lip
	k(Vector3(0.26, 0.18, 0.42), Vector3(-0.77, 2.0, -0.3), STEEL, 0.05, MechModel.GF_RING, 1)  # charging handle (inner side)
	b(Vector3(0.36, 0.08, 0.08), Vector3(-0.77, 2.0, -0.55), acc, MechModel.GF_PAINT, 2)
	_box_mag(-2.2, 0.68, 0.95, 1.8, 1.0, 8.0, mag)
	_sensor(-1.25, 3.17)
	# The shroud: a chamfered square-ish section, slightly tapered, two rows of slots each side,
	# a ribbed top rail and a front collar.
	k(Vector3(1.3, 1.25, 3.3), Vector3(0, 1.65, -5.0), BODY, 0.2, MechModel.GF_SHROUD, 0, Vector3.ZERO, Vector3(0.93, 0.93, 0))
	slots(0.64, [1.86, 1.46], [-3.85, -4.5, -5.15, -5.8])
	k(Vector3(0.46, 0.1, 3.0), Vector3(0, 2.32, -5.0), FURN, 0.03, MechModel.GF_BODY, 2)
	for j in 6:
		b(Vector3(0.52, 0.07, 0.12), Vector3(0, 2.4, -3.75 - j * 0.5), FURN, MechModel.GF_RING, 1)
	k(Vector3(1.1, 1.06, 0.3), Vector3(0, 1.62, -6.78), FURN, 0.2, MechModel.GF_RING)
	# The handguard rail under it and the foregrip block (raked forward, a finger ridge).
	k(Vector3(0.75, 0.2, 2.8), Vector3(0, 0.93, -4.95), FURN, 0.05)
	k(Vector3(0.55, 1.0, 0.62), Vector3(0, 0.42, -5.55), FURN, 0.1, MechModel.GF_BODY, 0, Vector3(-12, 0, 0), Vector3(0.9, 1, 0))
	# The barrel: a round heavy tube with turned collars, a painted band; the brake.
	c(0.3, 1.55, Vector3(0, BORE, -7.65), TUBE, 10, MechModel.GF_TUBE, 0, 1.05)
	c(0.42, 0.24, Vector3(0, BORE, -7.05), STEEL, 10)
	c(0.36, 0.1, Vector3(0, BORE, -7.9), acc, 10, MechModel.GF_PAINT)
	_brake(-8.4, 1.22, 0.46)
	# The rod launcher under the barrel: a slim tube, its clamp to the shroud collar and a cap.
	c(0.14, 2.0, Vector3(0, 0.95, -7.5), FURN, 8, MechModel.GF_RING, 0)
	k(Vector3(0.3, 0.82, 0.2), Vector3(0, 1.28, -7.6), FURN, 0.05, MechModel.GF_BODY, 0)
	c(0.18, 0.12, Vector3(0, 0.95, -8.5), acc, 8, MechModel.GF_PAINT, 1)


## A's rear: the block over the forearm with a cheek riser and the butt pad, raked.
func _rear_a() -> void:
	k(Vector3(1.0, 1.0, 1.9), Vector3(0, 1.97, 1.65), BODY, 0.14, MechModel.GF_BODY, 0, Vector3.ZERO, Vector3(1.05, 1.08, 0.0))
	k(Vector3(0.7, 0.22, 1.3), Vector3(0, 2.58, 1.7), FURN, 0.06, MechModel.GF_BODY, 2)
	k(Vector3(1.12, 1.16, 0.3), Vector3(0, 1.97, 2.75), PAD, 0.12, MechModel.GF_PLAIN)
	for sx: float in [-1.0, 1.0]:
		b(Vector3(0.03, 0.04, 1.5), Vector3(sx * 0.5, 2.1, 1.65), HOLE, MechModel.GF_PLAIN, 2)


# --- B: brace stock --------------------------------------------------------------------------------

## A skeletal folding stock: a hinge knuckle on the receiver's rear, a top strut and a lower
## strut (both well above the forearm), a raked butt yoke with a rubber pad, a saddle pad under
## the top strut braced on the forearm's armour and a cheek rest.
func _stock_b() -> void:
	var acc: Color = cols["accent"]
	k(Vector3(1.05, 1.0, 0.75), Vector3(0, 1.97, 0.95), BODY, 0.14)  # the receiver's end block
	c(0.22, 1.12, Vector3(0, 2.3, 1.38), STEEL, 8, MechModel.GF_RING, 0, 1.0, XX)  # hinge knuckle (folds outboard)
	k(Vector3(0.42, 0.26, 3.0), Vector3(0, 2.45, 2.85), FURN, 0.08, MechModel.GF_BODY, 0, Vector3(4, 0, 0))  # top strut
	k(Vector3(0.34, 0.2, 2.6), Vector3(0, 1.72, 2.75), FURN, 0.07, MechModel.GF_BODY, 0, Vector3(-3, 0, 0))  # lower strut
	for z: float in [2.05, 3.0]:  # lightening holes: dark slots along the top strut
		b(Vector3(0.44, 0.08, 0.5), Vector3(0, 2.45, z), HOLE, MechModel.GF_PLAIN, 1)
	k(Vector3(0.62, 1.2, 0.3), Vector3(0, 2.05, 4.2), BODY, 0.12, MechModel.GF_BODY, 0, Vector3(-8, 0, 0))  # butt yoke
	k(Vector3(0.7, 1.28, 0.2), Vector3(0, 2.07, 4.43), PAD, 0.12, MechModel.GF_PLAIN, 0, Vector3(-8, 0, 0))  # rubber pad
	k(Vector3(0.8, 0.14, 1.3), Vector3(0, 1.56, 2.7), PAD, 0.06, MechModel.GF_PLAIN)  # the saddle on the forearm
	k(Vector3(0.5, 0.18, 0.9), Vector3(0, 2.66, 2.9), PLATE, 0.06, MechModel.GF_BODY, 1)  # cheek rest
	b(Vector3(0.46, 0.06, 0.2), Vector3(0, 2.59, 3.7), acc, MechModel.GF_PAINT, 1)
	c(0.08, 0.6, Vector3(0, 2.05, 4.0), STEEL, 6, MechModel.GF_RING, 2, 1.0, XX)  # yoke pin


# --- C: bullpup --------------------------------------------------------------------------------------

func _bullpup_c(mag: bool) -> void:
	var acc: Color = cols["accent"]
	# The action behind the hand, over the forearm: a long chamfered body raked at both ends.
	k(Vector3(1.25, 1.35, 3.6), Vector3(0, 2.15, 1.35), BODY, 0.18, MechModel.GF_BODY, 0, Vector3.ZERO, Vector3(0.95, 0.85, -0.05))
	k(Vector3(1.05, 0.3, 3.2), Vector3(0, 2.92, 1.25), PLATE, 0.1, MechModel.GF_COVER, 0, Vector3.ZERO, Vector3(0.9, 1, -0.05))
	k(Vector3(1.0, 0.8, 0.35), Vector3(0, 2.1, 3.3), PAD, 0.14, MechModel.GF_PLAIN)  # the butt
	# The front of the frame down to the grip and trigger group, ahead of the hand.
	k(Vector3(1.1, 1.3, 1.9), Vector3(0, 1.55, -1.1), BODY, 0.14, MechModel.GF_BODY, 0, Vector3.ZERO, Vector3(0.95, 0.9, 0.05))
	k(Vector3(0.95, 0.24, 1.6), Vector3(0, 0.84, -0.95), FURN, 0.05)
	for sx: float in [-1.0, 1.0]:
		b(Vector3(0.03, 0.04, 3.2), Vector3(sx * 0.625, 2.45, 1.35), HOLE, MechModel.GF_PLAIN, 2)
		bolts(sx, 0.64, 1.75, [0.2, 1.2, 2.3])
		k(Vector3(0.08, 0.5, 1.2), Vector3(sx * 0.62, 1.95, 2.25), PLATE, 0.03, MechModel.GF_BODY, 2)
	b(Vector3(0.04, 0.26, 0.8), Vector3(0.63, 2.0, 1.1), HOLE, MechModel.GF_PLAIN, 1)  # port, outer side behind the hand
	k(Vector3(0.12, 0.08, 1.0), Vector3(0.67, 2.18, 1.1), FURN, 0.02, MechModel.GF_RING, 1)
	k(Vector3(0.24, 0.18, 0.4), Vector3(0.0, 2.2, -2.1), STEEL, 0.05, MechModel.GF_RING, 1)  # forward charging handle
	# The magazine behind the grip on the inner flank: its well on the side of the action, the box
	# canted in along the forearm's flank.
	var mw := Vector3(-1.0, 1.45, 1.55)
	k(Vector3(0.5, 0.55, 0.8), mw, FURN, 0.08)
	if mag:
		var MT := Vector3(0, 0, -12)
		var mc: Vector3 = POINTS["t18b"]["mag"]
		k(Vector3(0.3, 1.5, 0.62), mc, MAGC, 0.08, MechModel.GF_DRUM, 0, MT, Vector3(1, 1, 0))
		var mb := Basis(Vector3.BACK, deg_to_rad(MT.z))
		b(Vector3(0.34, 0.12, 0.66), mc + mb * Vector3(0, -0.45, 0), acc, MechModel.GF_PAINT, 0, MT)
		k(Vector3(0.38, 0.16, 0.7), mc + mb * Vector3(0, -0.78, 0), FURN, 0.05, MechModel.GF_BODY, 0, MT)
	# Optic on a long top rail.
	k(Vector3(0.5, 0.1, 3.4), Vector3(0, 3.12, 0.6), FURN, 0.03, MechModel.GF_BODY, 1)
	_sensor(0.0, 3.55, 0.7)
	# A slim round shroud with cooling rings and a slotted top, a front collar.
	c(0.55, 4.6, Vector3(0, BORE, -4.4), BODY, 12, MechModel.GF_SHROUD, 0, 1.08)
	for j in 5:
		c(0.6, 0.1, Vector3(0, BORE, -2.7 - j * 0.75), FURN, 12, MechModel.GF_RING, 1)
	for z: float in [-3.1, -3.85, -4.6, -5.35]:
		b(Vector3(0.05, 0.14, 0.5), Vector3(0.55, BORE + 0.15, z), HOLE, MechModel.GF_PLAIN, 1)
		b(Vector3(0.05, 0.14, 0.5), Vector3(-0.55, BORE + 0.15, z), HOLE, MechModel.GF_PLAIN, 1)
	c(0.64, 0.3, Vector3(0, BORE, -6.75), FURN, 12, MechModel.GF_RING)
	# A short rail under it and an angled foregrip.
	k(Vector3(0.6, 0.22, 2.6), Vector3(0, 0.98, -3.8), FURN, 0.05)
	k(Vector3(0.5, 1.05, 0.6), Vector3(0, 0.4, -4.3), FURN, 0.1, MechModel.GF_BODY, 0, Vector3(-18, 0, 0), Vector3(0.9, 1, 0))
	# The long barrel: fluted look (flats), a gas block, a band; the brake.
	c(0.26, 2.3, Vector3(0, BORE, -8.05), TUBE, 8, MechModel.GF_TUBE, 0, 1.12)
	k(Vector3(0.62, 0.62, 0.32), Vector3(0, BORE - 0.06, -7.4), STEEL, 0.14, MechModel.GF_RING)
	c(0.31, 0.1, Vector3(0, BORE, -8.65), acc, 8, MechModel.GF_PAINT)
	_brake(-9.05, 1.05, 0.4)


# --- D: heavy ------------------------------------------------------------------------------------------

func _heavy_d(mag: bool) -> void:
	var acc: Color = cols["accent"]
	# A deeper receiver, a stepped cover, a big front block that also carries the 120 mm tube.
	k(Vector3(1.5, 1.6, 3.9), Vector3(0, 1.62, -1.2), BODY, 0.16, MechModel.GF_BODY, 0, Vector3.ZERO, Vector3(1, 0.92, -0.04))
	k(Vector3(1.2, 0.28, 3.1), Vector3(0, 0.77, -1.3), FURN, 0.06)
	k(Vector3(1.28, 0.3, 2.7), Vector3(0, 2.55, -1.0), PLATE, 0.12, MechModel.GF_COVER, 0, Vector3.ZERO, Vector3(0.9, 1, -0.05))
	k(Vector3(1.6, 2.3, 0.5), Vector3(0, 1.15, -3.35), FURN, 0.2, MechModel.GF_RING)
	for sx: float in [-1.0, 1.0]:
		k(Vector3(0.12, 0.8, 1.7), Vector3(sx * 0.78, 1.45, -2.15), PLATE, 0.04, MechModel.GF_BODY, 2, Vector3.ZERO, Vector3(1, 0.8, -0.05))
		bolts(sx, 0.85, 1.75, [-1.5, -2.2, -2.9])
	b(Vector3(0.04, 0.28, 0.8), Vector3(0.76, 1.95, -0.7), HOLE, MechModel.GF_PLAIN, 1)
	k(Vector3(0.12, 0.1, 1.0), Vector3(0.8, 2.15, -0.7), FURN, 0.02, MechModel.GF_RING, 1)
	k(Vector3(0.3, 0.2, 0.5), Vector3(-0.87, 2.0, -0.3), STEEL, 0.05, MechModel.GF_RING, 1)
	# Over the forearm: a short block and a heavy recoil buffer tube with a cap.
	k(Vector3(1.1, 0.9, 1.0), Vector3(0, 1.95, 1.0), BODY, 0.14)
	c(0.36, 2.0, Vector3(0, 2.05, 2.4), FURN, 10, MechModel.GF_RING, 0, 1.0)
	c(0.42, 0.25, Vector3(0, 2.05, 3.45), PAD, 10, MechModel.GF_PLAIN)
	c(0.4, 0.1, Vector3(0, 2.05, 1.7), acc, 10, MechModel.GF_PAINT, 1)
	# The drum ahead of the grip (axis across), its feed neck and the accent hub.
	k(Vector3(0.8, 0.5, 1.0), Vector3(0, 0.45, -2.35), FURN, 0.08)
	if mag:
		var dc: Vector3 = POINTS["t18h"]["mag"]
		c(1.0, 0.82, dc, MAGC, 16, MechModel.GF_DRUM, 0, 1.0, XX)
		for sx: float in [-1.0, 1.0]:
			c(0.72, 0.05, dc + Vector3(sx * 0.42, 0, 0), PLATE, 16, MechModel.GF_RING, 0, 1.0, XX)
			c(0.3, 0.06, dc + Vector3(sx * 0.44, 0, 0), acc, 12, MechModel.GF_PAINT, 0, 1.0, XX)
			c(0.16, 0.06, dc + Vector3(sx * 0.47, 0, 0), STEEL, 8, MechModel.GF_RING, 1, 1.0, XX)
		c(1.03, 0.08, dc, FURN, 16, MechModel.GF_RING, 1, 1.0, XX)  # the drum's seam band
	_sensor(-1.2, 3.2, 0.82)
	# The fat round shroud with fins, a ribbed top rail and the front collar.
	c(0.78, 3.5, Vector3(0, BORE + 0.05, -5.35), BODY, 12, MechModel.GF_SHROUD, 0, 1.0)
	for j in 6:
		c(0.86, 0.12, Vector3(0, BORE + 0.05, -3.95 - j * 0.55), FURN, 12, MechModel.GF_RING, 1)
	k(Vector3(0.44, 0.12, 3.2), Vector3(0, BORE + 0.9, -5.3), FURN, 0.03, MechModel.GF_BODY, 2)
	c(0.86, 0.32, Vector3(0, BORE + 0.05, -7.2), FURN, 12, MechModel.GF_RING)
	# The 120 mm tube: a breech block with its lever behind, the tube under the shroud, a muzzle
	# ring and a dark bore; clamps to the shroud.
	k(Vector3(1.15, 1.0, 1.1), Vector3(0, 0.0, -4.05), FURN, 0.16, MechModel.GF_RING)
	k(Vector3(0.14, 0.62, 0.22), Vector3(0.65, -0.12, -3.75), STEEL, 0.03, MechModel.GF_RING, 1, Vector3(-25, 0, 0))
	c(0.47, 3.3, Vector3(0, -0.05, -6.2), TUBE, 12, MechModel.GF_TUBE, 0, 1.06)
	c(0.55, 0.3, Vector3(0, -0.05, -7.85), STEEL, 12, MechModel.GF_BRAKE)
	c(0.36, 0.05, Vector3(0, -0.05, -8.02), HOLE, 10, MechModel.GF_BORE)
	c(0.5, 0.1, Vector3(0, -0.05, -7.55), acc, 12, MechModel.GF_PAINT)
	for z: float in [-5.0, -6.6]:
		k(Vector3(0.5, 1.15, 0.24), Vector3(0, 0.75, z), FURN, 0.06)
	# The barrel and a big brake.
	c(0.34, 1.0, Vector3(0, BORE, -7.85), TUBE, 10, MechModel.GF_TUBE, 0, 1.05)
	_brake(-8.3, 1.6, 0.56)


# --- B2: the stocked Type-18A (the Developer's pick) ---------------------------------------------
# A redesign round B's idea: a skeletal folding stock whose saddle braces on the forearm armour.
# Silhouette, rear to front: the butt pad and the open stock triangle over the forearm, the hinge
# block, a stepped receiver raked at its nose with the sensor block on top, the magazine curving
# forward ahead of the grip, the 120 mm breech housing under a long octagonal shroud, the
# exposed barrel and a squared-off ported brake; the 120 mm tube under the shroud.

func _b2(mag: bool) -> void:
	var acc: Color = cols["accent"]
	# Receiver: the upper (bore inside it), raked at the nose; the lower (trigger housing) narrower
	# and tapered; the dust cover proud on top.
	k(Vector3(1.32, 1.08, 3.7), Vector3(0, 2.0, -1.35), BODY, 0.16, MechModel.GF_RECEIVER, 0, Vector3.ZERO, Vector3(0.96, 0.82, -0.08))
	k(Vector3(1.06, 0.56, 3.0), Vector3(0, 1.18, -1.4), FURN, 0.1, MechModel.GF_BODY, 0, Vector3.ZERO, Vector3(0.9, 0.7, 0.08))
	k(Vector3(1.1, 0.2, 2.5), Vector3(0, 2.63, -1.15), PLATE, 0.08, MechModel.GF_COVER, 0, Vector3.ZERO, Vector3(0.8, 1, -0.06))
	for sx: float in [-1.0, 1.0]:  # proud side armour with a raked front edge, its bolts, a seam
		k(Vector3(0.1, 0.62, 1.7), Vector3(sx * 0.69, 1.82, -2.15), PLATE, 0.03, MechModel.GF_BODY, 1, Vector3.ZERO, Vector3(1, 0.55, -0.12))
		bolts(sx, 0.75, 2.0, [-2.75])
		b(Vector3(0.03, 0.04, 3.2), Vector3(sx * 0.665, 1.47, -1.3), HOLE, MechModel.GF_PLAIN, 2)
	b(Vector3(0.04, 0.24, 0.72), Vector3(0.67, 2.02, -0.75), HOLE, MechModel.GF_PLAIN, 1)  # ejection port (outer)
	k(Vector3(0.14, 0.09, 0.9), Vector3(0.72, 2.2, -0.75), FURN, 0.0, MechModel.GF_RING, 1)  # its deflector
	k(Vector3(0.28, 0.2, 0.44), Vector3(-0.78, 2.05, -0.2), STEEL, 0.0, MechModel.GF_RING, 1)  # charging handle (inner)
	b(Vector3(0.3, 0.07, 0.07), Vector3(-0.8, 2.05, -0.44), acc, MechModel.GF_PAINT, 2)
	# The sensor block on its mount: a wedge housing (sloped front hood), the glass both ends.
	k(Vector3(0.42, 0.2, 0.9), Vector3(0, 2.83, -1.5), FURN, 0.0, MechModel.GF_BODY, 2)
	k(Vector3(0.72, 0.56, 1.3), Vector3(0, 3.18, -1.55), BODY, 0.14, MechModel.GF_BODY, 0, Vector3.ZERO, Vector3(0.9, 0.62, -0.1))
	b(Vector3(0.5, 0.28, 0.04), Vector3(0, 3.1, -2.2), GLASS, MechModel.GF_LENS)
	b(Vector3(0.44, 0.26, 0.04), Vector3(0, 3.18, -0.89), GLASS, MechModel.GF_LENS, 1)
	b(Vector3(0.74, 0.05, 0.3), Vector3(0, 3.47, -1.1), acc, MechModel.GF_PAINT, 1)
	# The magazine well and the curved magazine (two canted segments read as a curve), its base.
	k(Vector3(1.0, 0.36, 1.2), Vector3(0, 0.78, -2.2), FURN, 0.08)
	b(Vector3(0.86, 0.06, 0.98), Vector3(0, 0.59, -2.2), HOLE, MechModel.GF_PLAIN, 1)
	if mag:
		var mb := Basis(Vector3.RIGHT, deg_to_rad(12.0))
		var MT := Vector3(12, 0, 0)
		var mc := Vector3(0, 0.62, -2.2) + mb * Vector3(0, -0.88, 0)
		k(Vector3(0.84, 1.76, 0.94), mc, MAGC, 0.1, MechModel.GF_DRUM, 0, MT, Vector3(1, 1, -0.12))
		b(Vector3(0.88, 0.12, 0.98), mc + mb * Vector3(0, -0.45, 0), acc, MechModel.GF_PAINT, 0, MT)
		k(Vector3(0.96, 0.18, 1.08), mc + mb * Vector3(0, -0.94, -0.02), FURN, 0.0, MechModel.GF_BODY, 0, MT + Vector3(-4, 0, 0))
		for sx: float in [-1.0, 1.0]:  # a rib down each flank
			b(Vector3(0.05, 1.1, 0.16), mc + mb * Vector3(sx * 0.43, 0.15, 0), PLATE, MechModel.GF_RING, 2, MT)
	# The front collar, the long octagonal shroud tapering to the barrel, its cooling slots and
	# a short ribbed top rail.
	k(Vector3(1.42, 1.22, 0.34), Vector3(0, 1.72, -3.3), FURN, 0.26, MechModel.GF_RING)
	k(Vector3(1.16, 1.0, 3.3), Vector3(0, 1.7, -5.12), BODY, 0.3, MechModel.GF_SHROUD, 0, Vector3.ZERO, Vector3(0.82, 0.84, -0.04))
	slots(0.565, [1.74], [-3.95, -4.6, -5.25], 0.16, 0.48)
	k(Vector3(0.4, 0.1, 2.4), Vector3(0, 2.25, -4.75), FURN, 0.03, MechModel.GF_BODY, 1)
	for ri in 4:
		b(Vector3(0.46, 0.07, 0.12), Vector3(0, 2.33, -3.95 - ri * 0.55), FURN, MechModel.GF_RING, 2)
	# The barrel: a gas block at the shroud's mouth, the tube, a painted band; the brake: a squared
	# octagon with two port windows each side and a flared end plate.
	k(Vector3(0.62, 0.66, 0.36), Vector3(0, BORE - 0.04, -6.9), STEEL, 0.16, MechModel.GF_RING)
	c(0.25, 1.5, Vector3(0, BORE, -7.75), TUBE, 8, MechModel.GF_TUBE, 0, 1.12)
	c(0.29, 0.1, Vector3(0, BORE, -8.25), acc, 8, MechModel.GF_PAINT, 1)
	k(Vector3(0.8, 0.8, 1.0), Vector3(0, BORE, -8.95), STEEL, 0.22, MechModel.GF_BRAKE)
	for z: float in [-8.72, -9.12]:
		b(Vector3(0.84, 0.36, 0.2), Vector3(0, BORE, z), HOLE, MechModel.GF_PLAIN, 1)
	k(Vector3(0.92, 0.92, 0.12), Vector3(0, BORE, -9.49), STEEL, 0.26, MechModel.GF_BRAKE)
	c(0.17, 0.04, Vector3(0, BORE, -9.56), HOLE, 6, MechModel.GF_BORE)
	# The 120 mm: its breech housing under the receiver's nose (a little grip under its front,
	# the breech lever on the outer side), the fat tube under the shroud, a clamp, the muzzle ring.
	k(Vector3(0.98, 0.84, 1.3), Vector3(0, 0.62, -3.75), FURN, 0.16, MechModel.GF_RING, 0, Vector3.ZERO, Vector3(0.88, 0.9, 0.04))
	k(Vector3(0.36, 0.72, 0.42), Vector3(0, -0.05, -4.15), FURN, 0.08, MechModel.GF_BODY, 2, Vector3(-16, 0, 0))
	k(Vector3(0.12, 0.55, 0.18), Vector3(0.52, 0.55, -3.45), STEEL, 0.0, MechModel.GF_RING, 1, Vector3(-28, 0, 0))
	c(0.36, 2.9, Vector3(0, 0.68, -5.85), TUBE, 8, MechModel.GF_TUBE, 0, 1.0)
	k(Vector3(0.44, 0.62, 0.26), Vector3(0, 1.12, -6.1), FURN, 0.0, MechModel.GF_BODY, 2)
	c(0.43, 0.26, Vector3(0, 0.68, -7.3), STEEL, 8, MechModel.GF_BRAKE)
	c(0.27, 0.04, Vector3(0, 0.68, -7.44), HOLE, 6, MechModel.GF_BORE)
	c(0.4, 0.08, Vector3(0, 0.68, -7.05), acc, 8, MechModel.GF_PAINT, 1)
	# The stock (all above the forearm, y > 1.45 behind z 0.5): the hinge block and knuckle, an
	# upper strut with a cheek riser, a lower strut rising to the butt (an open triangle), the
	# butt yoke and rubber pad, and the saddle that rests on the forearm armour.
	k(Vector3(1.0, 1.0, 0.55), Vector3(0, 2.0, 0.78), BODY, 0.16, MechModel.GF_BODY, 0, Vector3.ZERO, Vector3(1.05, 1.05, 0))
	c(0.21, 1.12, Vector3(0, 2.3, 1.1), STEEL, 8, MechModel.GF_RING, 2, 1.0, XX)
	k(Vector3(0.46, 0.34, 2.75), Vector3(0, 2.4, 2.45), FURN, 0.1, MechModel.GF_BODY, 0, Vector3.ZERO, Vector3(1.0, 1.15, 0))
	k(Vector3(0.38, 0.28, 2.9), Vector3(0, 1.92, 2.42), FURN, 0.09, MechModel.GF_BODY, 0, Vector3(-9, 0, 0))
	b(Vector3(0.48, 0.1, 0.34), Vector3(0, 2.4, 2.0), HOLE, MechModel.GF_PLAIN, 1)  # the length-adjust holes
	b(Vector3(0.48, 0.1, 0.34), Vector3(0, 2.4, 2.6), HOLE, MechModel.GF_PLAIN, 1)
	k(Vector3(0.5, 0.18, 1.05), Vector3(0, 2.6, 2.75), PLATE, 0.06, MechModel.GF_BODY, 2, Vector3.ZERO, Vector3(1, 1, -0.05))
	k(Vector3(0.62, 1.3, 0.34), Vector3(0, 2.2, 3.98), BODY, 0.14, MechModel.GF_BODY, 0, Vector3(-6, 0, 0), Vector3(0.9, 0.95, 0))
	k(Vector3(0.7, 1.38, 0.18), Vector3(0, 2.22, 4.22), PAD, 0.14, MechModel.GF_PLAIN, 0, Vector3(-6, 0, 0))
	b(Vector3(0.64, 0.08, 0.2), Vector3(0, 2.72, 3.98), acc, MechModel.GF_PAINT, 1, Vector3(-6, 0, 0))
	k(Vector3(0.32, 0.34, 0.5), Vector3(0, 1.8, 3.15), FURN, 0.0, MechModel.GF_BODY, 2)  # the saddle's post
	k(Vector3(0.92, 0.13, 1.0), Vector3(0, 1.57, 3.15), PAD, 0.06, MechModel.GF_PLAIN)
