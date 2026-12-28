class_name MaterialDetail
extends RefCounted
## MATERIAL DETAIL (the Developer 2026-11-11, of the "modern graphics leap" list: "push those 3", this the first): the
## TSFs' armour and the big BETA answer the light like a newer game, still PS2-era, grim used kit. One shared system,
## shaders/material_detail.gdshaderinc (its tiles: tools/material_detail_tex.py), read by mech.gdshader (the per-pixel
## twin near the camera: MechModel.pp_material), swarm.gdshader and fort.gdshader; docs/graphics_overhaul.md section 10.
## Behind MODEL DETAIL (Game.GFX "models" "mat"): STANDARD / FAR / FARTHEST on, SHORTEST / SHORT off (the old look,
## no samples). --mat-detail=off|on overrides (A/B shots); --mat-ab with --prof times it on the same frames (main.gd).


static func forced() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mat-detail="):
			return a.substr(13)
	return ""


## The shaders' switch from a MODEL DETAIL choice's dictionary (main.gd's quality pass, live; the Grey Room).
static func apply(md: Dictionary) -> void:
	var k := float(md.get("mat", 0.0))
	match forced():
		"off":
			k = 0.0
		"on":
			k = 1.0
	RenderingServer.global_shader_parameter_set(&"mat_detail", k)
	LitMode.apply(int(md.get("lit", 0)))  # (PER-PIXEL LIGHTING, the same MODEL DETAIL choice: scripts/lit_mode.gd)
