class_name VrFake
extends RefCounted
## TEST: pretend controllers for a run with no headset (--vr-dry). --vr-do=<step>;<step>;...  each step "<seconds>:<what>":
##   lp=x,y,z[,s]   move the left hand there in real metres from the eyes, over s seconds (rp: the right)
##   la=p,y,r[,s]   turn it (degrees: pitch, yaw, roll)
##   lg= lt=        its grip, its trigger 0..1; lx= ly= its lower and upper button (X Y, A B), lc= the stick clicked
##   ls=x,y         its stick
##   lk=<key>[,s]   that hand's fingertip over a LORE console key (VrControls.DECK), down onto it for s seconds (0.15), and back to rest
##   win=<w>,<h>         the window's size (headless starts with a tiny one)
##   click=<text>        points at that button of the open menu and pulls the trigger (@field: the first text box)
##   gfx=<key>,<choice>  a choice on the settings pages, as picked in the headset
##   until=<scene or phase>, put=<x>,<z>, pilot=1, quit=1   (VrFront's --vr-front= only) the clock held; the base's pilot moved; one made; the end
##   note=<word>    a line in the log
## Both hands start at rest over the sticks. Seconds are since the rig was made (physics time, so a slow headless run keeps step).

const REST := Vector3(0.264, -0.42, -0.45)

var pos: Array[Vector3] = [REST * Vector3(-1, 1, 1), REST]
var ang: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var stick: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var val: Array[Dictionary] = [{}, {}]
var steps: Array = []
var rig: Node  # VrRig or VrFront
var _wait_t := 0.0
var _mv: Array = []  # [what: "p" | "a", hand, from, to, t0, dur]


static func parse(flag := "--vr-do=") -> VrFake:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(flag):
			var f := VrFake.new()
			for s in a.substr(flag.length()).split(";", false):
				f.steps.append([float(s.get_slice(":", 0)), s.get_slice(":", 1)])
			f.steps.sort_custom(func(x, y): return x[0] < y[0])
			return f
	return null


## VrFront's clock, stopped at an until=<scene> (or until=<phase> of the base's sortie flow) step till it's so.
func wait(t: float, tree: SceneTree) -> float:
	if steps.is_empty() or not String(steps[0][1]).begins_with("until=") or t < float(steps[0][0]):
		return t
	var what := String(steps[0][1]).substr(6)
	var s := tree.current_scene
	if s != null and (s.scene_file_path.get_file().get_basename() == what and s.is_node_ready() or s.get("flow") != null and s.flow.phase == what):
		LogBatch.out("VR DO %.2f -- until %s: so" % [t, what])
		steps.pop_front()
		return t
	return float(steps[0][0])


func tick(t: float) -> void:
	while not steps.is_empty() and t >= float(steps[0][0]) and not String(steps[0][1]).begins_with("until="):
		var s: Array = steps.pop_front()
		_do(String(s[1]), t)
	for i in range(_mv.size() - 1, -1, -1):
		var m: Array = _mv[i]
		var u := clampf((t - float(m[4])) / maxf(float(m[5]), 0.001), 0.0, 1.0)
		var v: Vector3 = (m[2] as Vector3).lerp(m[3], u)
		if m[0] == "p":
			pos[m[1]] = v
		else:
			ang[m[1]] = v
		if u >= 1.0:
			_mv.remove_at(i)


func _do(s: String, t: float) -> void:
	var k := s.get_slice("=", 0)
	var v := s.get_slice("=", 1)
	if k == "note":
		LogBatch.out("VR DO %.2f -- %s: %s" % [t, v, rig.say() if rig != null else ""])
		return
	if k == "win":
		rig.get_tree().root.size = Vector2i(int(v.get_slice(",", 0)), int(v.get_slice(",", 1)))
		return
	if k == "put":  # (the base: my pilot's feet somewhere else, not to walk the whole way)
		var L := rig.get_tree().current_scene
		for u: Array in L._uses:
			if String(u[1]) == v:  # (put=<what it is>: at that use point)
				L.her.position = Vector3(u[0].x, 0, u[0].z)
				return
		L.her.position = Vector3(float(v.get_slice(",", 0)), 0, float(v.get_slice(",", 1)))
		return
	if k == "pilot":  # (test saves only: one to fly as)
		if Pilots._testing:
			Pilots.create("TESTER", "TEST", Chibi.default_look())
		return
	if k == "quit":
		rig.get_tree().quit()
		return
	if k == "click":
		_aim_at(v, t)
		return
	if k == "gfx":
		Game.set_gfx(v.get_slice(",", 0), v.get_slice(",", 1))
		return
	var i := 0 if k[0] == "l" else 1
	var what := k.substr(1)
	var n := v.split_floats(",")
	match what:
		"k":
			_reach(i, v.get_slice(",", 0), n[1] if n.size() > 1 else 0.15, t)
		"p", "a":
			for j in range(_mv.size() - 1, -1, -1):
				if _mv[j][0] == what and _mv[j][1] == i:
					_mv.remove_at(j)
			_mv.append([what, i, pos[i] if what == "p" else ang[i], Vector3(n[0], n[1], n[2]), t, n[3] if n.size() > 3 else 0.0])
		"s":
			stick[i] = Vector2(n[0], n[1])
		_:
			val[i][{"g": &"grip", "t": &"trigger", "c": &"primary_click", "x": &"ax_button", "y": &"by_button", "m": &"menu_button"}[what]] = float(v)


func _reach(i: int, key: String, secs: float, t: float) -> void:
	for side in 2:
		for j in 10:
			if VrControls.DECK[side][j][0] != key:
				continue
			var d := VrControls.deck_xf(side)
			val[i][&"grip"] = 0.0
			var way: Array = [[0.0, d * (VrControls.key_at(j) + Vector3(0, 0.05, 0)), 0.15], [0.25, d * VrControls.key_at(j), 0.08],
				[0.33 + secs, d * (VrControls.key_at(j) + Vector3(0, 0.05, 0)), 0.08], [0.5 + secs, REST * Vector3(2.0 * i - 1.0, 1, 1) + VrRig.TIP, 0.15]]
			for w: Array in way:
				var p: Vector3 = w[1] - VrRig.TIP
				steps.append([t + float(w[0]), "%sp=%f,%f,%f,%f" % ["l" if i == 0 else "r", p.x, p.y, p.z, w[2]]])
			steps.sort_custom(func(x, y): return x[0] < y[0])
			return


## The right hand pointed at the middle of the button in the open menu that says `text`, then its trigger pulled.
func _aim_at(text: String, t: float) -> void:
	for b: Control in rig.get_tree().root.find_children("*", "LineEdit" if text == "@field" else "Button", true, false):
		if not b.is_visible_in_tree() or b is Button and (b.disabled or not b.text.contains(text) or text.length() == 1 and b.text != text):
			continue
		var uv: Vector2 = (b.get_global_transform_with_canvas() * (b.size * 0.5)) / rig.px()
		var z: Vector2 = (rig._sheet.mesh as QuadMesh).size
		var to: Vector3 = rig.origin.global_transform.affine_inverse() * rig._sheet.global_transform * Vector3((uv.x - 0.5) * z.x, (0.5 - uv.y) * z.y, 0.0)
		ang[1] = Basis.looking_at(to - pos[1]).get_euler() * (180.0 / PI)
		steps.append([t + 0.2, "rt=1"])
		steps.append([t + 0.35, "rt=0"])
		steps.sort_custom(func(x, y): return x[0] < y[0])
		return
	LogBatch.out("VR DO no button '%s'" % text)


func xf(i: int) -> Transform3D:
	return Transform3D(Basis.from_euler(ang[i] * (PI / 180.0)), pos[i])
