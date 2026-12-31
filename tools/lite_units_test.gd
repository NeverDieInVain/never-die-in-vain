extends Node
## THE DISTANT POSE's jump units (player note NDIV-A1, "F14-Tomcat thrusters 90 degrees in hanger"): a machine that has only ever
## been posed as a distant one (MechModel._plain) has its units where a near one has them, standing and through a flight.
## UNITSTEST PASS / FAIL. Headless:
##   godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://tools/lite_units_test.tscn -- --xinba=on
## --before: the distant pose without MechModel._units_lay, as it was (fails). --only=f14,f4: these machines.

const STYLES := ["f14", "f4", "f15", "k89", "s94", "t94", "a10k"]
## The distant pose as it was: nothing lays the units.
class Before extends MechModel:
	func _units_lay(_delta: float) -> void:
		pass


const TOL := 8.0  # degrees: the plume splay (_plume_clear) and the poses' spacing
var fails := 0


func _ready() -> void:
	var cam := Camera3D.new()  # (the lobby's: looking on level from 40 m)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 40.0
	cam.far = 2000.0
	add_child(cam)
	cam.position = Vector3(0, 9, 100)
	cam.make_current()
	var styles: Array = STYLES
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			styles = Array(a.substr(7).split(","))
	for st: String in styles:
		await _one(st, "standing", 0.0, Vector3.ZERO, 0.0)
		await _one(st, "again", 0.0, Vector3.ZERO, 0.0)  # (built a second time: no far silhouette to bake, so nothing has posed it near)
		await _one(st, "ahead", 1.0, Vector3(0, 0.25, -1), 0.8)
		await _one(st, "sideways", 0.0, Vector3(1, 0.4, 0), 0.8)
	await _cost()
	print("UNITSTEST %s" % ("PASS" if fails == 0 else "FAIL: %d" % fails))
	get_tree().quit(mini(fails, 1))


func _make(st: String, before := "--before" in OS.get_cmdline_user_args()) -> MechModel:
	var m: MechModel = Before.new(Color.WHITE, Color.WHITE, false, {}, 4, st) if before else MechModel.new(Color.WHITE, Color.WHITE, false, {}, 4, st)
	m.auto_pose = false
	add_child(m)
	return m


func _fly(m: MechModel, stance: float, td: Vector3, thr: float) -> void:
	m.stance = stance
	m.thrust_dir = td
	m.throttle = thr
	m.grounded = thr == 0.0


## Every machine on its own: a pose budget and the tiers are shared by all of them.
func _angles(m: MechModel, k: float, secs: float) -> Array:
	MechModel.anim_px_k = k  # (EFFECTS & ANIMATION (CPU): 2.4 is POTATO's)
	for i in int(secs * 60.0):
		await get_tree().process_frame
	var out := []
	for u in m.units:
		out.append(u.basis)
	return out


func _one(st: String, what: String, stance: float, td: Vector3, thr: float) -> void:
	var m := _make(st)
	if m.units.size() != 2 or m.no_units:
		print("UNITSTEST skip  %s: no units" % st)
		m.free()
		return
	_fly(m, stance, td, thr)
	var far: Array = await _angles(m, 2.4, 3.0)
	var plain := m._plain
	var near: Array = await _angles(m, 0.01, 3.0)
	var off := 0.0
	for i in 2:
		off = maxf(off, rad_to_deg((far[i] as Basis).get_rotation_quaternion().angle_to((near[i] as Basis).get_rotation_quaternion())))
	var ok := plain and not m._plain and off < TOL
	if not ok:
		fails += 1
	print("UNITSTEST %s  %-5s %-9s exhaust down: distant %5.1f / %5.1f, near %5.1f / %5.1f deg, furthest apart %.1f (was distant: %s)" % ["ok  " if ok else "FAIL", st, what,
		_down(far[0]), _down(far[1]), _down(near[0]), _down(near[1]), off, plain])
	m.free()


## The exhaust's angle below straight back: 0 level, 90 straight down.
func _down(b: Basis) -> float:
	return rad_to_deg(atan2(-b.z.y, b.z.z))


## What laying them costs a distant pose, on its own: at rest (nothing written), and with both units turning at every pose.
func _cost() -> void:
	var m := _make("f4", false)
	_fly(m, 0.0, Vector3.ZERO, 0.0)
	await _angles(m, 2.4, 2.0)
	m.pose_hold = true
	for turning: bool in [false, true]:
		var us := []
		for r in 41:
			var t := Time.get_ticks_usec()
			for i in 200:
				if turning:
					m._ubase[0] = Basis(Vector3.RIGHT, 0.01 * (i % 50))
					m._ubase[1] = m._ubase[0]
				m._units_lay(1.0 / 30.0)
			us.append((Time.get_ticks_usec() - t) / 200.0)
		us.sort()
		print("UNITSTEST cost  f4 %s: %.2f us a pose (median of 41)" % ["units turning" if turning else "units at rest", us[20]])
	m.free()
