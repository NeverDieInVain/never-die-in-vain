class_name VrPad
extends Node3D
## A THUMB PAD (VrControls.PADS): a stick clicked and held shows four choices in front of the eyes; pushed toward one and let go,
## that one. Let go with the stick in the middle: nothing. A stick already pushed over when it clicks (a hard shove at full thrust)
## opens nothing. Four words and what each is at now, so nothing has to be remembered.
## A child of the head's camera: it stays low in the middle of the view while it's up.

const AT := Vector3(0.0, -0.22, -1.2)  # real m from the eyes
const OFF := [Vector2(0, 0.1), Vector2(0.24, 0), Vector2(0, -0.1), Vector2(-0.24, 0)]
const PUSH := 0.6  # the stick this far over picks
const CLICK_MID := 0.35  # .. and no further than this as it clicks
const CYAN := Color(0.45, 0.95, 1.0)
const AMBER := Color(1.0, 0.72, 0.25)

var side := -1  # the pad that's up: 0 left, 1 right, -1 none
var pick := -1
var _labels: Array[Label3D] = []


func setup(k: float) -> void:
	position = AT * k
	visible = false
	for i in 5:
		var l := Label3D.new()
		l.no_depth_test = true
		l.render_priority = 110
		l.outline_render_priority = 109
		l.shaded = false
		l.fixed_size = false
		l.font_size = 48
		l.outline_size = 14
		l.pixel_size = 0.0008 * k
		l.outline_modulate = Color(0.0, 0.06, 0.08, 0.85)
		if i < 4:
			l.position = Vector3(OFF[i].x, OFF[i].y, 0.0) * k
		else:
			l.text = "+"
		add_child(l)
		_labels.append(l)


## A stick has clicked at `at`: does its pad come up?
func open(i: int, at: Vector2, m: Node) -> bool:
	if side >= 0 or at.length() > CLICK_MID:
		return false
	side = i
	pick = -1
	for j in 4:
		var c: Array = VrControls.PADS[i][j]
		var st := QuickMenu.state(String(VrControls.TAPS[c[0]]), m) if c[0] in VrControls.STATES else ""
		_labels[j].text = Lang.t(String(c[1])) + ("\n" + Lang.t(st) if st != "" else "")
	_light()
	visible = true
	return true


## The stick while its pad's up: true when the choice under it has changed.
func point(at: Vector2) -> bool:
	var was := pick
	if at.length() < PUSH:
		pick = -1
	elif absf(at.x) > absf(at.y):
		pick = 1 if at.x > 0.0 else 3
	else:
		pick = 0 if at.y > 0.0 else 2
	if pick != was:
		_light()
	return pick != was


## The stick let up: what was picked ("": nothing). `drop`: shut without picking.
func close(drop := false) -> String:
	var out := "" if drop or pick < 0 or side < 0 else String(VrControls.PADS[side][pick][0])
	side = -1
	pick = -1
	visible = false
	return out


func _light() -> void:
	for j in 5:
		_labels[j].modulate = AMBER if j == pick else CYAN
