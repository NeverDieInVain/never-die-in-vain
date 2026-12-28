extends Node
## The lounge TV's cutscene trial on its own (LoungeAmenities.TvView, TV_CUTSCENE): the TV view up over a grey
## screen, then stills of it at SHOT_T, then quit. Windowed (it renders), muted:
##   godot --audio-driver Dummy --path . res://tools/tv_cutscene_test.tscn -- --tv-shots=<dir>
## Headless it only checks that the cutscene's world comes up and plays (TV PLAYING ... at the end).

const SHOT_T := [1.5, 5.0, 7.5, 11.0, 15.5]
var tv
var _t := 0.0
var _i := 0
var _dir := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tv-shots="):
			_dir = a.substr(11)
	if _dir != "":
		DirAccess.make_dir_recursive_absolute(_dir)
	var bg := ColorRect.new()
	bg.color = Color(0.3, 0.32, 0.36)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	tv = LoungeAmenities.TvView.new()
	add_child(tv)


func _process(dt: float) -> void:
	_t += dt
	if _i < SHOT_T.size() and _t >= SHOT_T[_i]:
		if _dir != "" and DisplayServer.get_name() != "headless":
			get_viewport().get_texture().get_image().save_png("%s/tv_%02d.png" % [_dir, _i])
		_i += 1
	if _i >= SHOT_T.size():
		var st = tv._stage
		print("TV PLAYING %s: clock %.2f of %.2f, %d actors" % [LoungeAmenities.TvView.TV_CUTSCENE, st.clock if st != null else -1.0,
			st.cs.length if st != null else 0.0, st.puppets.size() if st != null else 0])
		get_tree().quit()
