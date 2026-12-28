extends Node
## THE SEAWALL in a Fort-class's reach (the Developer 2026-12-26: "do fort class stab through the seawall"), and a wingman's blade on its
## knee isn't the player's. godot --headless --audio-driver Dummy --path . res://tools/fort_wall_test.tscn -- --debug-scene=seawall_beach
## A Fort-class stood against the sea face, a pilot behind the wall, beside it, up on the top and behind a breach: FORTWALL lines.

var n := 0
var fails := 0


func _ready() -> void:
	if get_tree().current_scene == self:
		_go.call_deferred()


func _go() -> void:
	var t := get_tree()
	var k: Node = (get_script() as GDScript).new()
	t.root.add_child(k)
	t.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))


func _say(what: String, got: Variant, want: Variant) -> void:
	if got != want:
		fails += 1
	print("FORTWALL %s %s: %s (want %s)" % ["ok  " if got == want else "BAD ", what, got, want])


func _physics_process(_dt: float) -> void:
	var sw := SeawallSite.current
	if get_tree().current_scene == self or sw == null or Game.player == null or Swarm._cur == null:
		return
	n += 1
	if n != 60:
		return
	var m = get_tree().current_scene
	var i := sw.seg_mid.size() / 2
	var out := Vector3(sw.seg_n[i].x, 0, sw.seg_n[i].y)
	var mid := Vector3(sw.seg_mid[i].x, 0, sw.seg_mid[i].z)
	var on := func(d: float) -> Vector3:
		var q: Vector3 = mid + out * d
		q.y = Terrain.height(q.x, q.z)
		return q
	var at: Vector3 = on.call(sw._hw + 12.0)
	var f := FortClass.new(m, at, atan2(out.x, out.z))  # (facing the wall)
	m.world_root.add_child(f)
	f.set_process(false)
	f.set_physics_process(false)
	await get_tree().physics_frame
	var p: PilotMech = m.player
	var r := f.root()
	print("FORTWALL wall half %.0f m thick, top %.0f m; the Fort-class %.0f m off its line, the abdomen's tip %s from it, %.0f m up" % [sw._hw, sw._top, sw._hw + 12.0, roundf((r - mid).dot(out)), r.y])
	var along := Vector3(-out.z, 0, out.x)
	var look := func(what: String, d: float, y: float, want: bool, wall: bool, side := 0.0) -> void:
		var q: Vector3 = on.call(d) + along * side
		p.pos = q if y < 0.0 else Vector3(q.x, y, q.z)
		p.prev_pos = p.pos
		if not wall:
			SeawallSite.current = null
		_say(what, f.in_reach(p), want)
		f.poise = r + Vector3.UP * 10.0
		f.target = p
		f.aim_pt = f.torso_of(p)
		f._strike_line()
		_say(what + ", the barb gets to them", f.strike_end.distance_to(f.torso_of(p)) <= FortClass.IMPALE_R, want)
		SeawallSite.current = sw
	var back := -(sw._hw + 6.0)
	look.call("behind the wall, no wall check (as it was)", back, -1.0, true, false)
	look.call("behind the wall", back, -1.0, false, true)
	look.call("on its own side", sw._hw + 12.0, -1.0, true, true, 45.0)
	look.call("on top of the wall", 0.0, sw._top + 1.0, true, true)
	var was: int = sw.seg_broken[i]
	sw.seg_broken[i] = 1
	look.call("behind a breached segment", back, -1.0, true, true)
	sw.seg_broken[i] = was
	# a blade through a knee: a wingman's, then the player's
	for mine in [false, true]:
		var li := 1 if mine else 0
		f._my_hit_t = -99.0
		var kn: Vector3 = f._xf() * f._posed(f._knee_tr[li])
		var cut := FortClass.sword_cut_all(kn + Vector3(-9, 0, -6), kn + Vector3(9, 0, -6), kn + Vector3(-9, 0, 6), kn + Vector3(9, 0, 6), false, mine)
		_say("%s blade takes the knee" % ("your" if mine else "a wingman's"), cut and (f.severed & (1 << li)) != 0, true)
	print("FORT WALL TEST %s" % ("PASS" if fails == 0 else "FAIL (%d)" % fails))
	get_tree().quit()
