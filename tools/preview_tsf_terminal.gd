extends SceneTree
## The hangar's TSF TERMINAL (scripts/tsf_terminal.gd: THE TSF HANGAR, scripts/loadout_editor.gd) on its own, with the TSF beside it, for shots of the livery UI:
## the panel, then one slot's decal list open. Nothing is saved (no pilot: Pilots.set_livery does nothing).
## Usage (windowed): godot --path . -s tools/preview_tsf_terminal.gd -- <out prefix> [livery code] [decal slot to open]
## Writes <prefix>_panel.png and <prefix>_list.png.

var f := 0
var out := "shots/tsf_terminal"
var code := ""
var slot := "l_shoulder"
var host: Node
var term


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	if a.size() > 1:
		code = a[1]
	if a.size() > 2:
		slot = a[2]


func _process(_d: float) -> bool:
	f += 1
	if f == 3:  # (the autoloads are up by now)
		host = (load("res://tools/preview_tsf_terminal_host.gd") as GDScript).new()
		root.add_child(host)
		var LV = load("res://scripts/livery.gd")
		var liv: Dictionary = LV.unpack(code) if code != "" else LV.normalize(LV.DEFAULT)
		host.tsf = (load("res://scripts/mech_sprite.gd") as GDScript).new()
		host.tsf.scale = Vector2(2.0, 2.0)
		var vs := root.get_visible_rect().size
		host.tsf.position = Vector2(vs.x - 190.0, vs.y - 40.0)
		host._ui.add_child(host.tsf)
		host.tsf.set_livery(liv, 4)
		term = (load("res://scripts/tsf_terminal.gd") as GDScript).new(host)
		term.liv = liv
		term._tsf_panel("paint")  # (THE TSF HANGAR on its PAINT tab: the decal lists)
	elif f == 40:
		root.get_texture().get_image().save_png(out + "_panel.png")
		var ob = host.panel.find_child("Decal_" + slot, true, false)
		if ob is OptionButton:
			(ob as OptionButton).show_popup()
	elif f == 50:
		root.get_texture().get_image().save_png(out + "_list.png")
		print("TSF TERMINAL SHOTS: %s_panel.png, %s_list.png" % [out, out])
		quit()
	return false
