class_name HeatHaze
## HEAT HAZE (Game.GFX "haze"; the Developer 2026-11-14): the air shimmering behind the jump units' plumes while they
## fire (every TSF: the player's, the wing's, the remote pilots', all through MechModel) and briefly round a
## Laser-class's beam (LaserNet.beam). One shared shader (shaders/heat_haze.gdshader), one material and one mesh
## for every plume, one for every beam. GPU only: a refraction of the frame behind, no particles and no GDScript per
## frame (a plume's haze reads how hard it burns from the flame's own scale and shows only while the flame does; a
## beam's fades with the beam's own thinning). Off on POTATO and LOW (the setting, live: MechModel toggles its two
## haze nodes on Game.quality_changed; beams read it per shot). docs/shots/heat_haze

## Past this a plume's haze isn't drawn (a pixel's shimmer: not worth the screen read).
const PLUME_RANGE := 260.0

static var _plume_mat: ShaderMaterial
static var _plume_mesh: CylinderMesh
static var _beam_mat: ShaderMaterial
static var _beam_mesh: CylinderMesh


static func on() -> bool:
	return String(Game.gfx_sel.get("haze", "off")) == "on"


static func _shader() -> Shader:
	return load("res://shaders/heat_haze.gdshader") as Shader


## The plume's haze, for a flame (MechModel.flames: a cone, the nozzle at local y -0.5, the tip at +0.5): a wider
## cone from the nozzle on past the flame's tip, as its child.
static func plume(flame: MeshInstance3D) -> MeshInstance3D:
	if _plume_mat == null:
		_plume_mesh = CylinderMesh.new()
		_plume_mesh.bottom_radius = 0.95  # (the nozzle's end: just round the flame's 0.6)
		_plume_mesh.top_radius = 1.9  # (spreading out past the tip)
		_plume_mesh.height = 1.4
		_plume_mesh.radial_segments = 10
		_plume_mesh.rings = 1
		_plume_mesh.cap_top = false
		_plume_mesh.cap_bottom = false
		_plume_mat = ShaderMaterial.new()
		_plume_mat.shader = _shader()
		_plume_mat.render_priority = -1  # (before the flames: they add their light over the shimmer)
		_plume_mat.set_shader_parameter(&"mesh_h", 1.4)
		_plume_mat.set_shader_parameter(&"shift_m", 0.05)
		_plume_mat.set_shader_parameter(&"flow", 7.0)
	var h := MeshInstance3D.new()
	h.name = "Haze"
	h.mesh = _plume_mesh
	h.material_override = _plume_mat
	h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	h.position = Vector3(0, -0.5 + 0.7, 0)  # (from the nozzle: the mesh's bottom at the flame's)
	h.visibility_range_end = PLUME_RANGE
	h.visible = on()
	flame.add_child(h)
	return h


## A beam's haze layer, [mesh, material] as LaserNet.beam's layers (a unit cylinder round local y, -0.5 .. 0.5).
static func beam_layer() -> Array:
	if _beam_mat == null:
		_beam_mesh = CylinderMesh.new()
		_beam_mesh.top_radius = 1.0
		_beam_mesh.bottom_radius = 1.0
		_beam_mesh.height = 1.0
		_beam_mesh.radial_segments = 8
		_beam_mesh.rings = 0
		_beam_mesh.cap_top = false
		_beam_mesh.cap_bottom = false
		_beam_mat = ShaderMaterial.new()
		_beam_mat.shader = _shader()
		_beam_mat.render_priority = -1  # (before the beam's own light)
		_beam_mat.set_shader_parameter(&"beam", true)
		_beam_mat.set_shader_parameter(&"radius_m", 2.4)
		_beam_mat.set_shader_parameter(&"min_px", 5.0)
		_beam_mat.set_shader_parameter(&"shift_m", 0.06)
		_beam_mat.set_shader_parameter(&"flow", 3.0)
	return [_beam_mesh, _beam_mat]


## For Warmup: both materials compiled at the load, not on the first boost or the first shot.
static func warm_items() -> Array:
	var b := beam_layer()
	if _plume_mat == null:
		var tmp := MeshInstance3D.new()
		tmp.mesh = CylinderMesh.new()
		plume(tmp)
		tmp.free()
	return [[b[0], b[1], false], [_plume_mesh, _plume_mat, false]]
