extends Camera3D
## Captures (tools/style/detail_shots.sh): --shot-cam=x,z,h,tx,tz,th puts a fixed camera at world
## (x, z), h m over the ground there, looking at (tx, tz), th m over the ground there, in the world
## view (made current every frame: the game's own views give way). Added by GroundDetail.apply only
## when the argument is given; nothing otherwise.

var at := Vector3.ZERO
var look := Vector3.ZERO


static func wanted() -> PackedFloat32Array:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot-cam="):
			var v := a.substr(11).split(",")
			if v.size() >= 6:
				var out := PackedFloat32Array()
				for s in v:
					out.append(float(s))
				return out
	return PackedFloat32Array()


func setup(v: PackedFloat32Array) -> void:
	at = Vector3(v[0], Terrain.height(v[0], v[1]) + v[2], v[1])
	look = Vector3(v[3], Terrain.height(v[3], v[4]) + v[5], v[4])
	fov = 70.0
	far = 30000.0
	near = 0.2
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_dt: float) -> void:
	global_position = Game.to_render(at)
	look_at(Game.to_render(look))
	current = true
