extends Node3D
## A mission's objective drawn in the world (Story Mission 2; the Developer: "a clear objective
## marker: Destroyers are coming from HERE, don't let them reach HERE"):
##   * the approach lane: two red holo lines on the ground down either side of the way the wave
##     comes, red chevrons between them pointing the way it's going, scrolling along it;
##   * the red line: a translucent red curtain standing along the line the BETA must not cross
##     (with a bright stripe on the ground under it);
##   * a label over each (Label3D, fixed size, through terrain), and the same two drawn on the
##     HUD minimap (Hud.radar_lines).
## Built once (two meshes, one shader each, two labels), faded in and out by show_holo(); nothing per
## frame but the fade. Close up it fades away (never in the canopy). Data (the story's "holo"):
## (No class_name: preloaded by scripts/story_front.gd.)
##   {"lane": {"from": [x, z], "to": [x, z], "half_w": m, "label": "..."},
##    "line": [[x, z], ...] (or a name in the story's "lines"), "line_label": "..."}

const RED := Color(1.0, 0.16, 0.07)
const STEP := 40.0  # m between ground samples
const CURTAIN_H := 34.0
const FADE_S := 1.2

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// UV.x: metres along; UV.y: 0..1 up the curtain (the lane: 0 edge line, 1 chevron).
uniform vec4 col : source_color = vec4(1.0, 0.16, 0.07, 1.0);
uniform float alpha = 0.0;
uniform float curtain = 0.0;
varying vec3 v_world;
void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float near = smoothstep(60.0, 220.0, distance(v_world, INV_VIEW_MATRIX[3].xyz));
	float k;
	if (curtain > 0.5) {
		float up = 1.0 - UV.y;
		float scan = 0.6 + 0.4 * step(0.5, fract(UV.y * 7.0 - TIME * 0.5));
		float band = 0.75 + 0.25 * sin(UV.x * 0.05 - TIME * 2.0);
		k = up * up * scan * band * 0.55 + smoothstep(0.93, 1.0, up) * 0.6;
	} else {
		k = (0.55 + 0.45 * sin(UV.x * 0.012 - TIME * 3.0)) * (UV.y > 0.5 ? 0.9 : 0.75);
	}
	ALBEDO = col.rgb * k * alpha * near;
}
"""

var main  # main.gd
var lane_from := Vector3.ZERO
var lane_to := Vector3.ZERO
var lane_hw := 600.0
var line := PackedVector2Array()  # the red line (x, z)
var alpha := 0.0
var want := false
var _mats: Array[ShaderMaterial] = []
var _labels: Array[Label3D] = []


func setup(p_main, spec: Dictionary, line_pts: Array) -> void:
	main = p_main
	visible = false
	var ln: Dictionary = spec.get("lane", {})
	if not ln.is_empty():
		var a: Array = ln["from"]
		var b: Array = ln["to"]
		lane_from = Vector3(float(a[0]), 0, float(a[1]))
		lane_to = Vector3(float(b[0]), 0, float(b[1]))
		lane_hw = float(ln.get("half_w", 600.0))
		_add_mesh(_lane_mesh(), false)
		_add_label(String(ln.get("label", "BETA APPROACH")), lane_from.lerp(lane_to, 0.3), 70.0)
	for q in line_pts:
		line.append(Vector2(float(q[0]), float(q[1])))
	if line.size() >= 2:
		_add_mesh(_curtain_mesh(), true)
		var mid := line[line.size() / 2] if line.size() % 2 == 1 else (line[line.size() / 2 - 1] + line[line.size() / 2]) * 0.5
		_add_label(String(spec.get("line_label", "STOP THEM HERE")), Vector3(mid.x, 0, mid.y), CURTAIN_H + 22.0)


func _ground(x: float, z: float, up: float) -> Vector3:
	return Vector3(x, Terrain.height(x, z) + up, z)


func _add_mesh(mesh: ArrayMesh, curtain: bool) -> void:
	var sh := Shader.new()
	sh.code = SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("col", RED)
	m.set_shader_parameter("curtain", 1.0 if curtain else 0.0)
	_mats.append(m)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _add_label(text: String, at: Vector3, up: float) -> void:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.fixed_size = true
	l.no_depth_test = true
	l.pixel_size = 0.0011
	l.font_size = 22
	l.outline_size = 6
	l.modulate = Color(1.0, 0.3, 0.2, 0.0)
	l.outline_modulate = Color(0.1, 0.0, 0.0, 0.0)
	l.position = _ground(at.x, at.z, up)
	l.render_priority = 10
	add_child(l)
	_labels.append(l)


## A ribbon of quads along a ground path (pts: x, z), w wide, `up` m over the ground; UV.x the
## metres along it from `u0`, UV.y = vy.
func _ribbon(st: SurfaceTool, pts: PackedVector2Array, w: float, up: float, vy: float, u0 := 0.0) -> void:
	var u := u0
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var d := (b - a)
		var n := maxi(1, ceili(d.length() / STEP))
		var side := Vector2(-d.y, d.x).normalized() * w * 0.5
		for k in n:
			var p0 := a.lerp(b, float(k) / n)
			var p1 := a.lerp(b, float(k + 1) / n)
			var l := d.length() / n
			var q := [_ground(p0.x - side.x, p0.y - side.y, up), _ground(p0.x + side.x, p0.y + side.y, up),
				_ground(p1.x + side.x, p1.y + side.y, up), _ground(p1.x - side.x, p1.y - side.y, up)]
			var uv := [Vector2(u, vy), Vector2(u, vy), Vector2(u + l, vy), Vector2(u + l, vy)]
			for j in [0, 1, 2, 0, 2, 3]:
				st.set_uv(uv[j])
				st.add_vertex(q[j])
			u += l


func _lane_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var f2 := Vector2(lane_to.x - lane_from.x, lane_to.z - lane_from.z)
	var len := f2.length()
	var fwd := f2 / maxf(len, 1.0)
	var side := Vector2(-fwd.y, fwd.x)
	var a := Vector2(lane_from.x, lane_from.z)
	for s in [-1.0, 1.0]:
		_ribbon(st, PackedVector2Array([a + side * lane_hw * s, a + side * lane_hw * s + fwd * len]), 12.0, 2.5, 0.0)
	# Chevrons pointing the way the wave comes, every 500 m down the middle.
	var arm := minf(lane_hw * 0.45, 320.0)
	var d := 350.0
	while d < len - 200.0:
		var tip := a + fwd * d
		for s in [-1.0, 1.0]:
			_ribbon(st, PackedVector2Array([tip - fwd * arm * 0.7 + side * arm * s, tip]), 18.0, 3.0, 1.0, d)
		d += 500.0
	return st.commit()


func _curtain_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var u := 0.0
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var n := maxi(1, ceili(a.distance_to(b) / STEP))
		for k in n:
			var p0 := a.lerp(b, float(k) / n)
			var p1 := a.lerp(b, float(k + 1) / n)
			var l := a.distance_to(b) / n
			var g0 := _ground(p0.x, p0.y, 0.5)
			var g1 := _ground(p1.x, p1.y, 0.5)
			var q := [g0, g1, g1 + Vector3(0, CURTAIN_H, 0), g0 + Vector3(0, CURTAIN_H, 0)]
			var uv := [Vector2(u, 0.0), Vector2(u + l, 0.0), Vector2(u + l, 1.0), Vector2(u, 1.0)]
			for j in [0, 1, 2, 0, 2, 3]:
				st.set_uv(uv[j])
				st.add_vertex(q[j])
			u += l
	# The bright stripe on the ground under it.
	_ribbon(st, line, 10.0, 1.5, 0.0)
	return st.commit()


## Fade the markers in (true) or out; the minimap marks go with them.
func show_holo(on: bool) -> void:
	want = on
	if on:
		visible = true
	var hud = main.hud if main != null else null
	if hud != null and "radar_lines" in hud:
		hud.radar_lines = _radar_lines() if on else []


func _radar_lines() -> Array:
	var out: Array = []
	if lane_to != lane_from:
		var f := Vector2(lane_to.x - lane_from.x, lane_to.z - lane_from.z)
		var a := Vector2(lane_from.x, lane_from.z)
		out.append({"pts": PackedVector2Array([a, a + f]), "col": Color(RED, 0.8), "w": 2.0, "arrow": true})
	if line.size() >= 2:
		out.append({"pts": line, "col": RED, "w": 3.0, "arrow": false})
	return out


func _process(dt: float) -> void:
	if not visible:
		return
	alpha = move_toward(alpha, 1.0 if want else 0.0, dt / FADE_S)
	var pulse := 0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.004)
	for m in _mats:
		m.set_shader_parameter("alpha", alpha * pulse)
	for l in _labels:
		l.modulate.a = alpha
		l.outline_modulate.a = alpha * 0.9
	if alpha <= 0.0 and not want:
		visible = false
