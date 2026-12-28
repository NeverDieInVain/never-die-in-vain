extends Node
## Count actual world-view submissions in the game's two free-flight scenes.
## godot --path . res://tools/map_triangles.tscn -- --auto=stand --chase --nohud --debug-scene=sado_city --quality=potato
## Replace sado_city with seawall_shiomi for the reference. No extra viewport.
## Seawall peaks at 1280x720, clear weather, 70 degrees. Each pair is
## world-visible primitives and all frame primitives. Keep the limits
## independent from the map being tested.
const SEAWALL := {
	"potato": [5382672,5382674], "low": [5881708,5881710],
	"retro": [6939168,6939170], "medium": [6939168,6939170], "sharp": [6941352,6941354], "native": [6941352,6941354]
}
const STATIONS := {
	"seawall_shiomi": [
		[0,-6660,16], [0,-7950,23], [0,-8800,97], [300,-5900,250],
		[-1320,-8040,76], [1500,-7750,70], [0,-7410,330], [0,-7870,900]],
	"sado_city": [
		[-4640,3180,16], [-3900,2625,23], [-5040,3480,97], [-5610,3908,250],
		[-4460,1810,76], [2500,-4000,70], [-3900,2625,330], [-3900,2625,900],
		[2500,-4000,900], [3800,-4570,120], [-1290,110,230], [-4820,3315,1550],
		[-4510,3090,7], [-4250,2850,17], [-3900,2625,90], [2740,-4020,16],
		[-5900,4110,165], [1150,-1920,500], [4050,-4750,40], [-2050,-550,1300]]
}
var id := ""
var busy := false
var peak := 0
var frame_peak := 0
var poses := 0
var eye := Vector3.ZERO
var angle := Vector3.ZERO

func _hold(cam: Camera3D) -> void:
	cam.global_transform = Transform3D(Basis.from_euler(angle),Game.to_render(eye))
	cam.current = true
	cam.fov = 70.0

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--debug-scene="):
			id = arg.get_slice("=",1)
	if not STATIONS.has(id):
		push_error("Choose --debug-scene=seawall_shiomi or --debug-scene=sado_city")
		get_tree().quit(1)
		return
	process_priority = 950
	_start.call_deferred()

func _start() -> void:
	var tree := get_tree()
	get_parent().remove_child(self)
	tree.root.add_child(self)
	tree.change_scene_to_file("res://main.tscn")

func _process(_dt: float) -> void:
	var m := get_tree().current_scene
	if busy:
		_hold(m.chase_cam)
		return
	if m == null or m == self or not "mission_t" in m or m.mission_t < 1.25:
		return
	busy = true
	_sweep(m)

func _sweep(m: Node) -> void:
	if id == "sado_city" and (m.props.town_fronts.size() < 1500 or m.props.town_wrecks.size() < 2700 or m.props.find_child("SadoSignal_*",false,false) == null):
		push_error("Sado street geometry missing, refusing to count an incomplete map")
		get_tree().quit(1)
		return
	var cam: Camera3D = m.chase_cam
	var vp := cam.get_viewport()
	var rid := vp.get_viewport_rid()
	print("TRI START ",id," ",Game.gfx_sel.models," ",vp.size," ",Terrain.zone)
	for i in STATIONS[id].size():
		var a: Array = STATIONS[id][i]
		var pos := Vector3(a[0],Terrain.height(a[0],a[1])+a[2],a[1])
		var pitch := -atan2(a[2]*0.8,700.0)
		for k in 8:
			var count := 0
			var total := 0
			eye = pos
			angle = Vector3(pitch,k*TAU/8,0)
			_hold(cam)
			for frame in 10:
				await RenderingServer.frame_post_draw
				if frame >= 7:
					if vp.get_camera_3d() != cam or not cam.global_transform.is_equal_approx(Transform3D(Basis.from_euler(angle),Game.to_render(eye))):
						push_error("Triangle sweep camera was overridden")
						get_tree().quit(1)
						return
					count = maxi(count,RenderingServer.viewport_get_render_info(rid,RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
					total = maxi(total,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
				await get_tree().process_frame
			print("TRI pose ",i," ",k," ",count," ",total)
			poses += 1
			peak = maxi(peak,count)
			frame_peak = maxi(frame_peak,total)
	print("TRI PEAK ",id," ",Game.gfx_sel.models," ",poses," ",peak," ",frame_peak)
	var passed := peak > 0 and frame_peak > 0
	if id == "sado_city":
		var cap: Array = SEAWALL[Game.gfx_sel.models]
		passed = passed and peak <= cap[0] and frame_peak <= cap[1]
		print("TRI BUDGET ", "PASS" if passed else "FAIL", " vs Seawall ", cap)
	get_tree().quit(0 if passed else 1)
