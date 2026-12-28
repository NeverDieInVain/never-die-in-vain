extends Node
## Pictures of the objectives in flight (windowed): one, two and more than four of them with the radio talking, done and failed, the
## tactical map and the debrief.   KIND=plain | lore | ring | big tools/objectives/test.sh hud
## big: the HUD at one and a half times its size, as HUD SIZE 150 has it (RES=1920x1080).

const Ops := preload("res://scripts/custom_missions/variant.gd")
var dir := ""
var args := {}
var kind := "plain"


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	kind = String(args.get("--ob-kind", "plain"))
	await get_tree().create_timer(3.0).timeout
	if kind in ["lore", "ring"]:
		Game.gfx_trial({"hudstyle": kind})
	if kind == "big":
		get_window().content_scale_factor = 1.5
	Ops.launch(Ops.load_doc(dir + "/op_show.json"))
	get_tree().change_scene_to_file("res://main.tscn")
	for q in [[6.0, "one"], [11.2, "new"], [15.0, "two"], [18.6, "more"], [22.5, "four"], [25.8, "settled"], [31.5, "after"]]:
		await _until(q[0])
		await _shot(q[1])
	_key("tactical_map", true)
	await _until(33.5)
	await _shot("map")
	_key("tactical_map", false)
	var t := 0.0
	while _main() != null and _main().hud.results.is_empty() and t < 40.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
	await get_tree().create_timer(4.0).timeout
	await _shot("debrief")
	print("OBJECTIVES HUD: PASS")
	get_tree().quit()


func _key(a: String, down: bool) -> void:
	var e := InputEventAction.new()
	e.action = a
	e.pressed = down
	Input.parse_input_event(e)


func _main() -> Node:
	return get_tree().current_scene


func _until(t: float) -> void:
	while _main() == null or not "mission_t" in _main() or _main().mission_t < t:
		await get_tree().process_frame


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/hud_%s_%s.png" % [dir, kind, n])
	print("OBJECTIVES SHOT hud_%s_%s.png" % [kind, n])
