extends SceneTree
## Checks how a rifle type sits in the TSF's hands across the poses (headless, no render):
## per pose and arm, how much of the gun's body behind and above the hand sinks into the forearm
## armour (% of sample points inside it), the gap from the forearm's end to the palm, and how far
## the drawn bore is off the aim line (deg, while the arms are up on the aim).
## Usage: godot --headless --path . -s tools/check_rifle_hold.gd -- [type] [v1|v2]

var type := WeaponMeshes.DEFAULT_RIFLE
var style := "v1"
var m: MechModel
var f := 0
var pose := 0
const HOLD := 50  # frames per pose (springs settle)
## [name, stance, aim pitch deg, aim yaw deg, arms_up, fire, reload t (-1 none), throttle, grounded]
const POSES := [
	["idle", 0.0, 0.0, 0.0, 0.0, false, -1.0, 0.0, true],
	["walk", 0.0, 0.0, 0.0, 0.0, false, -1.0, 0.6, true],
	["aim up 30", 0.0, 30.0, 0.0, 1.0, false, -1.0, 0.0, true],
	["aim down 40", 0.0, -40.0, 0.0, 1.0, false, -1.0, 0.0, true],
	["aim yaw +50", 0.0, 0.0, 50.0, 1.0, false, -1.0, 0.0, true],
	["aim yaw -50", 0.0, 0.0, -50.0, 1.0, false, -1.0, 0.0, true],
	["recoil", 0.0, 0.0, 0.0, 1.0, true, -1.0, 0.0, true],
	["NOE glide", 1.0, 0.0, 0.0, 0.0, false, -1.0, 0.8, false],
	["NOE arms up", 1.0, 0.0, 0.0, 1.0, false, -1.0, 0.8, false],
	["NOE up 25", 1.0, 25.0, 20.0, 1.0, false, -1.0, 0.8, false],
	["NOE down 35", 1.0, -35.0, -20.0, 1.0, false, -1.0, 0.8, false],
	["reload at rack", 0.0, 0.0, 0.0, 0.0, false, 0.3, 0.0, true],
	["reload coming up", 0.0, 0.0, 0.0, 0.0, false, 0.7, 0.0, true],
]


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		type = WeaponMeshes.parse_type(args[0])
	if args.size() > 1:
		style = args[1]
	var liv := Livery.normalize(Livery.DEFAULT)
	liv["rifle"] = type
	m = MechModel.new(Color.WHITE, Color.WHITE, true, liv, 4, style)
	get_root().add_child(m)
	print("HOLD %s (%s)" % [type, style])


func _process(_d: float) -> bool:
	var p: Array = POSES[pose]
	m.stance = p[1]
	m.aim = Vector2(deg_to_rad(p[2]), deg_to_rad(p[3]))
	m.arms_up = p[4]
	if not p[5]:
		m._fire_hold = 0.0
		m._arms_k = p[4]  # (set: the spring runs on the motion clock, which a standing model barely ticks)
	m.throttle = p[7]
	m.grounded = p[8]
	m.stride += 0.05
	if p[5] and f % 6 == 0:
		m.fire_rifle(-1)
	if float(p[6]) >= 0.0:
		m._reload = PackedFloat32Array([p[6], p[6]])
	f += 1
	if f % HOLD == 0:
		_measure(String(p[0]), bool(p[5]))
		pose += 1
		if pose >= POSES.size():
			quit()
	return false


func _measure(nm: String, firing: bool) -> void:
	var line := "%-18s" % nm
	var tb := m.global_basis
	var aim_w := (tb * Basis(Vector3.UP, m._aim_y.x) * Basis(Vector3.RIGHT, m._aim_p.x) * Vector3.FORWARD).normalized()
	for i in 2:
		var to_fore := m.forearms[i].global_transform.affine_inverse() * m.rifles[i].global_transform
		var inside := 0
		var n := 0
		# Every vertex of the drawn gun (and a baked hand), against the forearm armour box (a
		# little shrunk: touching it is fine, sinking in is not).
		for c in m.rifles[i].get_children():
			var mi := c as MeshInstance3D
			if mi == null or mi.mesh == null or mi.mesh is QuadMesh:
				continue
			var vs: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for v in vs:
				var q := to_fore * (mi.transform * v)
				n += 1
				if absf(q.x) < 0.7 and absf(q.y + 1.5) < 1.25 and absf(q.z) < 0.8:
					inside += 1
		var palm := to_fore * Vector3.ZERO
		var gap := palm.distance_to(Vector3(0, -2.8, 0))
		var err := rad_to_deg(m.rifle_bore(i).angle_to(aim_w))
		line += "  %s: sunk %4.1f%% gap %.2f m bore-off-aim %5.1f deg" % ["L" if i == 0 else "R", 100.0 * inside / n, gap, err]
	print(line + ("  (recoil)" if firing else "") + "  [se %.2f arms %.2f aim %.0f/%.0f deg]" % [m._stance_eased, m._arms_k, rad_to_deg(m._aim_p.x), rad_to_deg(m._aim_y.x)])
