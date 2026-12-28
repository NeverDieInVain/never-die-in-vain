extends Node
## Pictures of own radio lines on the HUD (windowed): tools/own_radio/test.sh hud

const Ops := preload("res://scripts/custom_missions/variant.gd")
var dir := ""
var args := {}


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	await get_tree().create_timer(3.0).timeout
	Ops.launch(Ops.load_doc(dir + "/op_full.json"))
	get_tree().change_scene_to_file("res://main.tscn")
	var n := 0
	var at := {"cp_own": 5.6, "officer_own": 12.5, "civ_woman": 24.5, "cp_call": 30.6, "bus_driver": 65.4, "infantry": 77.6, "tsf_pilot": 101.6}
	for k in at:
		var m = get_tree().current_scene
		while m == null or not "mission_t" in m or m.mission_t < at[k]:
			await get_tree().process_frame
			m = get_tree().current_scene
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/hud_%s.png" % [dir, k])
		n += 1
	print("OWNRADIO HUD: PASS  %d pictures" % n)
	get_tree().quit()
