extends Node
## Renders one ARCHIVE infographic (LoreGraphic) to a PNG (run as a scene, so the autoloads exist).
## Usage: godot --path . --resolution 1280x720 res://tools/preview_lore.tscn -- <kind> <out.png> [w h]

var g: LoreGraphic
var n := 0
var out := ""


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[1]
	g = LoreGraphic.new()
	g.size = Vector2(float(a[2]) if a.size() > 2 else 565.0, float(a[3]) if a.size() > 3 else 255.0)
	add_child(g)
	g.show_kind(a[0])


func _process(_dt: float) -> void:
	n += 1
	if n == 4:
		var img := get_viewport().get_texture().get_image()
		img.get_region(Rect2i(Vector2i.ZERO, Vector2i(g.size))).save_png(out)
		get_tree().quit()
