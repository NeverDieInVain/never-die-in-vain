extends SceneTree
## A LOST HOST WATCHING A FRIEND, checked with a real host and guest (tools/spectate_out/mp.sh): a player 2026-12-25, eaten on foot with the
## AI wing dead: the header said SPECTATING and the view stayed on the spot where they died.
## Host: the wing killed (--so-wing=alive: left), out of the machine and killed --so-kind= (foot: eaten on foot, pod: in the pod, seat:
## in the machine), then where the picture is taken from in every view (the seat, F3, F4, F6). Guest: 900 m off, moving; at --so-out=S it
## ejects, S + 25 it climbs out, S + 45 it's killed. The host's view has to be with it all along. SO lines, then SO PASS / SO FAIL.

var kind := "foot"
var wing := "dead"
var out_at := 75.0
var host := false
var t := 0.0
var stage := 0
var step := 0
var bad := []
var seen := {}
var said := 0.0
const KEYS := ["chase_view", "chase_view", "chase_view", "chase_view", "high_view", "high_view", "free_camera", "free_camera"]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1)
		if a.begins_with("--so-kind="): kind = v
		elif a.begins_with("--so-wing="): wing = v
		elif a.begins_with("--so-out="): out_at = float(v)
		elif a == "--host": host = true
	change_scene_to_file("res://menu.tscn")


func _go(s: int) -> void:
	stage = s
	t = 0.0


func _eject(m) -> void:
	m.last_resort.doom_t = 5.0
	m.last_resort.press_eject()
	m.last_resort.doom_t = -1.0


func _tap(action: String) -> void:
	for down in [true, false]:
		var ev := InputEventAction.new()
		ev.action = action
		ev.pressed = down
		Input.parse_input_event(ev)


func _process(dt: float) -> bool:
	var m = current_scene
	if m == null or m.get("mission_t") == null or m.player == null or m.get("story") == null or stage == 99:
		return false
	t += dt
	if host:
		_host(m)
	else:
		_guest(m)
	return false


func _guest(m) -> void:
	var p = m.player
	p.invuln = m.mission_t < out_at + 45.0
	if p.alive and p.phase == "mech" and m.mission_t > 6.0 and m.mission_t < out_at:
		var g = root.get_node("Game")
		var a: float = m.mission_t * 0.15
		var c: Vector3 = m.mission_data.get("_so_at", p.pos)
		m.mission_data["_so_at"] = c
		p.input_enabled = false
		p.pos = Vector3(c.x + 900.0 + cos(a) * 120.0, 0, c.z + sin(a) * 120.0)
		p.pos.y = p.ground_h + 25.0
		p.vel = Vector3(-sin(a), 0, cos(a)) * 18.0
	if stage == 0 and m.mission_t > out_at:
		_eject(m)
		_go(1)
	elif stage == 1 and t > 25.0 and m.last_resort.can_leave_pod():
		m.last_resort.leave_pod()
		_go(2)
	elif stage == 2 and m.mission_t > out_at + 45.0 and t > 12.0:
		p.kill("EATEN ALIVE")
		_go(3)
	if m.mission_t - said > 5.0:
		said = m.mission_t
		print("SO guest %.1f alive %s phase %s at %s" % [m.mission_t, p.alive, p.phase, p.pos.round()])


## Where the picture's taken from: m to the friend, m to my own body.
func _look(m, what: String, want_near: float) -> void:
	var g = root.get_node("Game")
	var cam: Camera3D = m.world_vp.get_camera_3d()
	var at: Vector3 = cam.global_position + g.origin
	var fr = m.remotes.values().filter(func(r): return r.slot != m.player.slot and root.get_node("Net").is_human(r.slot))
	if fr.is_empty():
		return
	var d: float = at.distance_to(fr[0].pos)
	var mine: float = at.distance_to(m.player.pos)
	var ok: bool = d < want_near and m.spectate.active
	print("SO host %.1f %-28s %s: %5.0f m from the friend (%s), %5.0f m from where I died | cam %s, spectating %s '%s', outside %s" % [m.mission_t, what, "ok   " if ok else "WRONG",
		d, fr[0].phase, mine, "chase" if m.chase_cam.current else "seat", m.spectate.active, m.hud.spectating.get("cs", ""), m._outside])
	if not ok:
		bad.append(what)
	seen[what] = true


func _host(m) -> void:
	var p = m.player
	var fr = m.remotes.values().filter(func(r): return root.get_node("Net").is_human(r.slot))
	match stage:
		0:
			if m.mission_t < 20.0:  # (the start on the pad is over: getting in would undo it)
				return
			if wing == "dead":
				for w in root.get_node("Game").wing.duplicate():
					if w.alive and w.has_method("_die"):
						w._die("TEST")
			if kind == "seat":
				p.kill("TEST")
				_go(3)
			else:
				_eject(m)
				_go(1)
		1:
			if not m.last_resort.can_leave_pod():
				if t > 40.0:
					bad.append("the pod never came down")
					_end()
				return
			if kind == "foot":
				m.last_resort.leave_pod()
			_go(2)
		2:
			if t > 1.0:
				p.kill("EATEN ALIVE")
				_go(3)
		3:
			if m.spectate.active:
				print("SO host %.1f spectating %.1f s after my death on %s" % [m.mission_t, m.dead_t, p.phase])
				_go(4)
			elif t > 25.0:
				bad.append("never spectated")
				_end()
		4:
			if t > 1.5:
				_look(m, "seat" if step == 0 else "after %s #%d" % [KEYS[step - 1], step], 140.0)
				if step < KEYS.size():
					_tap(KEYS[step])
					step += 1
					t = 0.0
				else:
					_go(5)
		5:
			if fr.is_empty():
				return
			var ph: String = fr[0].phase if fr[0].alive else "dead"
			if ph in ["pod", "foot"] and not seen.has("friend in " + ph):
				if step != (1 if ph == "pod" else 2):
					step = 1 if ph == "pod" else 2
					t = 0.0
				if t > 4.0:
					_look(m, "friend in " + ph, 40.0)
			elif ph == "dead" or m.mission_t > out_at + 80.0:
				for k in ["friend in pod", "friend in foot"]:
					if not seen.has(k):
						bad.append("not seen: " + k)
				_go(6)
		6:
			if t > 3.0:
				print("SO host %.1f friend gone: spectating %s, outside %s, results %d, after-action %s" % [m.mission_t, m.spectate.active, m._outside, m.hud.results.size(), m.after_action != null])
				_end()


func _end() -> void:
	print("SO %s %s wing=%s %s" % ["PASS" if bad.is_empty() else "FAIL", kind, wing, "; ".join(bad)])
	stage = 99
	quit()
