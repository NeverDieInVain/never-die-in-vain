extends Node
## The F1 card on its own, as pictures (scripts/controls_card.gd): a tiny background window, the card in viewports of the
## given sizes. Prints what had to be shrunk to fit, the draw's time; CARD SHOTS: PASS / FAIL.
##   <godot> --path . --position 1900,600 --resolution 320x180 res://tools/controls_sheet/card_shots.tscn -- --card-shots=<dir>
##   [--rebind=jump:K,chaff:M5]   (KeyBinds' own test option: the card with keys moved)

class UsCard extends ControlsCard:
	func _us_board() -> bool:
		return true


const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(1024, 768)]


func _ready() -> void:
	var dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--card-shots="):
			dir = a.substr(13)
	DirAccess.make_dir_recursive_absolute(dir)
	var bad := 0
	for kind in ["uk", "us", "pad"]:
		bad += await _shoot(dir, kind)
	print("CARD SHOTS: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	get_tree().quit()


func _shoot(dir: String, kind: String) -> int:
	var bad := 0
	PadInput.using = kind == "pad"
	for s: Vector2i in (SIZES if kind == "uk" else SIZES.slice(0, 1)):
		var vp := SubViewport.new()
		vp.size = s
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(vp)
		var bg := ColorRect.new()
		bg.color = Color(0.35, 0.4, 0.42)
		bg.size = s
		vp.add_child(bg)
		var card: ControlsCard = UsCard.new() if kind == "us" else ControlsCard.new()
		vp.add_child(card)
		await get_tree().process_frame
		card.tick(false)  # (drawn once unseen, as with a mission's load)
		await get_tree().process_frame
		await get_tree().process_frame
		var ms := card.draw_ms
		card.tick(true)
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_png(dir.path_join("card_%s_%dx%d.png" % [kind, s.x, s.y]))
		print("CARD %s %dx%d  scale %.2f px/mm, caps %d px, drawn at the load %.1f ms, at F1 %.1f ms, shrunk: %s" % [kind, s.x, s.y, card._k, card._px(2.5), ms,
			card.draw_ms if card.draw_ms != ms else 0.0, ", ".join(card.overflow) if not card.overflow.is_empty() else "none"])
		bad += card.overflow.size()
		vp.queue_free()
	return bad
