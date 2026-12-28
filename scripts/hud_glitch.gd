extends Node
## A HIT'S INTERFERENCE ON THE HUD, with the LORE cockpit's picture (Cockpit.hit_ripple has the hit; shaders/hud_glitch the look).
## AESTHETICS > HIT INTERFERENCE (Game.hit_glitch) on VIEW + HUD, from the seat only: the third-person HUD stays as it is.
## The material is on the HUD's layers only while a front is running: nothing is paid for it the rest of the time.

const SHADER := preload("res://shaders/hud_glitch.gdshader")
const WARM_FRAMES := 30  # the HUD's first frames, under the load: drawn with it once, so the first hit doesn't stop to build it
var hud: Hud
var cockpit: Cockpit
var _mat := ShaderMaterial.new()
var _items: Array[CanvasItem] = []
var _on := false
var _warm := WARM_FRAMES


func setup(h: Hud, ck: Cockpit) -> void:
	hud = h
	cockpit = ck
	_mat.shader = SHADER
	process_mode = Node.PROCESS_MODE_ALWAYS  # (a pause mustn't leave the picture stuck half torn)
	for c: CanvasItem in [hud, hud._over, hud._radar_frame, hud.mode_fig, hud.dmg_holo] + hud._statics:
		if c != null and c.material == null:
			_items.append(c)
	_put(true)


func _put(on: bool) -> void:
	_on = on
	for c in _items:
		if is_instance_valid(c):
			c.material = _mat if on else null


func _process(_dt: float) -> void:
	if hud == null or not is_instance_valid(hud) or not is_instance_valid(cockpit):
		return
	if _warm > 0:
		if hud.is_visible_in_tree():
			_warm -= 1
		if _warm == 0:
			_put(false)
		return
	var k := cockpit.ripple_live()
	if k > 0.0 and Game.hit_glitch == 2 and cockpit.vr == null and not (hud.world_cam.current and hud.world_cam.is_inside_tree()):
		var cam := cockpit.pilot_cam
		var sz := hud.get_viewport_rect().size
		var tv := tan(deg_to_rad(cam.fov) * 0.5)
		_mat.set_shader_parameter(&"ripple_k", k)
		_mat.set_shader_parameter(&"ripple_at", cockpit.ripple_at())
		_mat.set_shader_parameter(&"ripple_dir", cam.basis.transposed() * cockpit.ripple_dir())
		_mat.set_shader_parameter(&"tans", Vector2(tv * sz.x / maxf(sz.y, 1.0), tv))
		_mat.set_shader_parameter(&"view_size", sz)
		if not _on:
			_put(true)
	elif _on:
		_mat.set_shader_parameter(&"ripple_k", 0.0)
		_put(false)
