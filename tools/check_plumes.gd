extends SceneTree
## Plume clearance check: poses one MechModel in each flight posture (as preview_poses does) and
## prints each jump unit's outward swing and its plume's closest approach to either leg.
## Usage: godot --path . -s tools/check_plumes.gd

const POSES := [["hover", 0.0, 0.0, 0.0, 0.0, Vector3(0, 1, 0)], ["glide", 1.0, 0.0, 0.0, 0.0, Vector3(0, 0.25, -1)],
	["dive", 1.0, 1.0, 0.0, 0.0, Vector3(0, 0.25, -2)], ["flare", 1.0, 0.0, 1.0, 0.0, Vector3(0, 0.25, 1.2)],
	["bank", 1.0, 0.0, 0.0, 0.4, Vector3(-0.7, 0.25, -1)], ["haf", 1.0, 0.0, 0.0, 0.0, Vector3(0, 0, -1)]]
var mechs: Array[MechModel] = []
var frames := 0


func _init() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	for pz in POSES:
		var m := MechModel.new()
		m.auto_pose = false
		m.stance = pz[1]
		m.dive = Vector2(pz[2], 0)
		m.flare = Vector2(pz[3], 0)
		m.bank = Vector2(pz[4], 0)
		m.thrust_dir = pz[5]
		m.throttle = 0.8
		m.grounded = false
		if pz[0] == "haf":
			m.haf = 1.0
		root.add_child(m)
		mechs.append(m)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 60:
		for k in mechs.size():
			var m := mechs[k]
			var line := "%-6s" % POSES[k][0]
			for i in 2:
				var b := m.units[i].basis
				var d := b * Vector3(0, 0, 1)
				var n := m.units[i].position + b * Vector3(0, 0, MechModel.NOZZLE_Z)
				var best := INF
				for j in 2:
					var lx := m.legs[j].transform
					var sx := lx * m.shins[j].transform
					var fx := sx * m.feet[j].transform
					for sv: float in [1.0, 2.5, 4.0, 5.5]:
						var q := n + d * sv
						for seg: Array in [[lx.origin, sx.origin], [sx.origin, fx.origin]]:
							best = minf(best, q.distance_to(Geometry3D.get_closest_point_to_segment(q, seg[0], seg[1])))
				line += "  unit %d: out %4.1f deg, dir (%.2f %.2f %.2f), nearest leg axis %.2f m" % [i, rad_to_deg(m._uout[i]), d.x, d.y, d.z, best]
			print(line)
		quit()
	return false
