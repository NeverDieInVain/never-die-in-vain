extends Node3D
## Terrain versions side by side (graphics overhaul phase 4, docs/terrain_versions.md): both zones'
## ground (terrain + sea, no props) from the same cameras, NOE and from altitude, one PNG each;
## the terrain's GPU time per view; and the CPU/GPU parity check (Terrain.height against the
## shader's terrain_height at 4,096 points over farmland, roads and hills: they must agree, or
## collisions disagree with what's drawn). Windowed (a headless run has no GPU), self-quitting.
##   godot --path . --audio-driver Dummy res://tools/relief_shots.tscn -- --shots=DIR [--terrain=v1|v2 | --both]
## (--both: version 1 then version 2 in the one run.) Writes DIR/<zone>_<view>_v<n>.png; prints
## RELIEFSHOT / RELIEFGPU / PARITY lines.

const VIEWS := {
	"kitayama": [
		["noe_valley", Vector3(700.0, 22.0, 6300.0), Vector3(200.0, 12.0, 3200.0)],
		["noe_hills", Vector3(-2400.0, 25.0, 5600.0), Vector3(400.0, 10.0, 4300.0)],
		["noe_front", Vector3(-400.0, 20.0, 3000.0), Vector3(-300.0, 10.0, 600.0)],
		["noe_east", Vector3(300.0, 22.0, 8200.0), Vector3(3600.0, 40.0, 7400.0)],
		["altitude", Vector3(-4200.0, 1100.0, 10500.0), Vector3(0.0, 0.0, 3000.0)],
	],
	"coast": [
		["noe_plain", Vector3(-2600.0, 20.0, -3300.0), Vector3(-1500.0, 40.0, 600.0)],
		["noe_foothills", Vector3(-4200.0, 25.0, 1500.0), Vector3(-1500.0, 30.0, 1200.0)],
		["noe_inland", Vector3(-5800.0, 22.0, -2300.0), Vector3(-5600.0, 60.0, 1800.0)],
		["altitude", Vector3(2500.0, 1300.0, 7500.0), Vector3(-1500.0, 0.0, -2000.0)],
	],
}

var shots := ""
var both := false
var cam: Camera3D
var view: Node3D
var _steps: Array = []
var _parity_vp: SubViewport
var _parity_pts: Array = []


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8)
		elif a == "--both":
			both = true
	if shots != "":
		DirAccess.make_dir_recursive_absolute(shots)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.62, 0.68, 0.74)
	e.fog_enabled = true
	e.fog_light_color = Color(0.66, 0.71, 0.76)
	e.fog_density = 0.00012
	env.environment = e
	add_child(env)
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.far = 30000.0
	add_child(cam)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_run.call_deferred()


func _run() -> void:
	for ver in ([1, 2] if both else [Terrain.version]):
		Terrain.set_version(ver)
		await _version()
	get_tree().quit()


func _version() -> void:
	var ver := Terrain.version
	for zone in VIEWS:
		Terrain.set_zone(zone)
		if view != null:
			view.queue_free()
			await get_tree().process_frame
		view = preload("res://scripts/terrain_view.gd").new()
		add_child(view)
		view.set_look(Vector3(0.45, 0.6, 0.35).normalized(), Color(1, 0.97, 0.92), 0.0, Color(0.62, 0.68, 0.74))
		await _parity(zone)
		for v in VIEWS[zone]:
			var p: Vector3 = v[1]
			var t: Vector3 = v[2]
			var pos := Vector3(p.x, Terrain.surface(p.x, p.z) + p.y, p.z)
			var at := Vector3(t.x, Terrain.surface(t.x, t.z) + t.y, t.z)
			Game.origin = Vector3(pos.x, 0.0, pos.z)
			RenderingServer.global_shader_parameter_set("origin_xz", Vector2(pos.x, pos.z))
			view.follow(pos)
			cam.position = Game.to_render(pos)
			cam.look_at(Game.to_render(at))
			for i in 15:
				await get_tree().process_frame
			var gpu := 0.0
			var frame := 0.0
			var n := 60
			var t0 := Time.get_ticks_usec()
			for i in n:
				await get_tree().process_frame
				gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
			frame = (Time.get_ticks_usec() - t0) / 1000.0 / n
			print("RELIEFGPU %s %s v%d: world GPU %.3f ms, frame %.2f ms" % [zone, v[0], Terrain.loaded_version, gpu / n, frame])
			if shots != "":
				var f := shots.path_join("%s_%s_v%d.png" % [zone, v[0], Terrain.loaded_version])
				get_viewport().get_texture().get_image().save_png(f)
				print("RELIEFSHOT %s" % f)
	print("RELIEFSHOTS done (terrain version %d)" % ver)


## Draw terrain_height at 64 x 64 points into an 8-bit RGBA target (24 bits of height) and read it back.
func _parity(zone: String) -> void:
	var c: Vector2 = {"kitayama": Vector2(1200.0, 5200.0), "coast": Vector2(-1200.0, -2600.0)}[zone]
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.transparent_bg = false
	var rect := ColorRect.new()
	rect.size = Vector2(64, 64)
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
#include "res://shaders/height.gdshaderinc"
uniform vec2 centre;
uniform float step_m;
void fragment() {
	vec2 cell = floor(FRAGCOORD.xy);
	vec2 p = centre + (cell - 31.5) * step_m + vec2(0.37 * cell.y, 0.61 * cell.x);
	float v = clamp((terrain_height(p) + 500.0) / 3000.0, 0.0, 1.0) * 16777215.0;
	float r = floor(v / 65536.0);
	float g = floor((v - r * 65536.0) / 256.0);
	float b = v - r * 65536.0 - g * 256.0;
	COLOR = vec4(r / 255.0, g / 255.0, b / 255.0, 1.0);
}"""
	mat.shader = sh
	mat.set_shader_parameter("centre", c)
	mat.set_shader_parameter("step_m", 37.3)
	rect.material = mat
	vp.add_child(rect)
	add_child(vp)
	for i in 4:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var worst := 0.0
	var mean := 0.0
	var at := Vector2.ZERO
	for y in 64:
		for x in 64:
			var col := img.get_pixel(x, y)
			var v := roundf(col.r * 255.0) * 65536.0 + roundf(col.g * 255.0) * 256.0 + roundf(col.b * 255.0)
			var hg := v / 16777215.0 * 3000.0 - 500.0
			var p := c + (Vector2(x, y) - Vector2(31.5, 31.5)) * 37.3 + Vector2(0.37 * y, 0.61 * x)
			var hc := Terrain.height(p.x, p.y)
			var d := absf(hc - hg)
			mean += d
			if d > worst:
				worst = d
				at = p
	print("PARITY %s v%d: Terrain.height vs the shader's terrain_height at 4096 points: mean %.4f m, worst %.4f m at (%.0f, %.0f)" % [zone, Terrain.loaded_version, mean / 4096.0, worst, at.x, at.y])
	vp.queue_free()
