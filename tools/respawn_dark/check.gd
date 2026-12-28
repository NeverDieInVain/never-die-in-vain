extends SceneTree
## A RESPAWN'S COCKPIT, checked (a player 2026-12-22: "When respawning the cockpit does not show any outside view", and the
## mission ending a few seconds later). Flies an operation with respawns, kills you one way, and says what the seat shows after.
##   "$G" --headless --audio-driver Dummy --path . -s tools/respawn_dark/check.gd --fixed-fps 60 -- --op-file=tools/respawn_dark/op.json --quit=100 \
##       --rd-kind=<KIND> --rd-wing=dead|alive  (+ --death-scenes=off, --ck-layout=lore)
## KIND: plain crush laser sd smash impale tank soldier hatch (the feeds dying as you're killed), eject (alive in the pod),
##   pod_eaten, quiet (the sidearm), foot (out of the pod), foot_dead
##   --rd-n=N: the same N times over (3 respawns: the 4th loss is for good)   --rd-watch=S: how long after the last respawn (25)
##   --rd-feedoff: the sensor feed switched off (N) before the death     --rd-shot=<png>: a windowed run's picture 4 s after the respawn
##   --rd-kind=none: nobody dies here, only watched for the end (a co-op host; tools/respawn_dark/mp.sh)
## Prints RD lines, then RD PASS / RD FAIL.

var kind := "plain"
var wing := "dead"
var n := 1
var watch := 25.0
var shot := ""
var feedoff := false
var stage := 0
var t := 0.0
var done := 0
var bad := []
var _spec := false
var _respawned := 0
var _rows := 0
var _hist := -1  # the radio's history at the last respawn: CP's "signal lost" isn't to come after it


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var v := a.get_slice("=", 1)
		if a.begins_with("--rd-kind="): kind = v
		elif a.begins_with("--rd-wing="): wing = v
		elif a.begins_with("--rd-n="): n = int(v)
		elif a.begins_with("--rd-watch="): watch = float(v)
		elif a.begins_with("--rd-shot="): shot = v
		elif a == "--rd-feedoff": feedoff = true
	var online := Array(OS.get_cmdline_user_args()).any(func(a): return a == "--host" or a.begins_with("--join="))
	change_scene_to_file("res://menu.tscn" if online else "res://main.tscn")  # (the menu hosts / joins)


func _view(m) -> Dictionary:
	var c = m.cockpit
	return {"screens": c.screens, "world": m.world_vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "sides": c.side_feeds,
		"seat3d": not m.get_viewport().disable_3d, "arms": m.fp_arms.visible, "hud": snappedf(m.hud.modulate.a, 0.01),
		"static": snappedf(c.static_amount, 0.01), "feed_off": m.feed_off, "outside": m._outside, "chase": m.chase, "black": root.find_child("CockpitDeath", true, false)._black != null,
		"sensor_cam": m.sensor_cam.current, "fade": snappedf(c.video_fade, 0.01), "quiet": c.retinal_quiet, "phase": m.player.phase}


func _ok(m) -> bool:
	var v := _view(m)
	return v.screens == "video" and v.world and v.sides and v.seat3d and v.arms and v.hud > 0.9 and v.static < 0.1 and not v.black and v.sensor_cam and v.fade > 0.99 and not v.quiet and v.phase == "mech"


func say(m, s: String) -> void:
	print("RD %.1f %s" % [m.mission_t, s])


func _lost_calls(m, from: int) -> int:
	return m.radio.history.slice(from).filter(func(q): return String(q[0]).begins_with("signal_lost")).size()


func _finish(m) -> void:
	if _hist >= 0 and n == 1 and _lost_calls(m, _hist) > 0:
		bad.append("CP's signal lost after the respawn")
	print("RD %s %s wing=%s x%d %s" % ["PASS" if bad.is_empty() else "FAIL", kind, wing, n, "; ".join(bad)])
	stage = 99
	quit()


func _process(dt: float) -> bool:
	var m = current_scene
	if m == null or m.get("mission_t") == null or m.player == null or m.get("story") == null or stage == 99:
		return false
	var p = m.player
	var lr = m.last_resort
	t += dt
	var over: bool = not m.hud.results.is_empty()
	match stage:
		0:
			if m.mission_t < 7.0 or p.phase != "mech":
				return false
			say(m, "up: wing %d alive, %s, %s" % [_up(m), "LORE" if m.cockpit.lore else "CLASSIC", _view(m)])
			if feedoff:
				m.toggle_feed()
			if wing == "dead":
				for w in root.get_node("Game").wing.duplicate():
					if w.alive and w.has_method("_die"):
						w._die("TEST")
			_go(4 if kind == "none" else 1)
		1:
			if t < 1.5:
				return false
			say(m, "death %d: %s, %d wingmen up" % [done + 1, kind, _up(m)])
			_die(m, p, lr)
			_go(2)
		2:
			_after(m, p, lr)
			var o0 = root.find_child("OpRespawn", true, false)
			if o0 != null and o0.respawned == _respawned:
				_rows = m.comms._log.filter(func(e): return "lost." in String(e[2])).size()
			if m.spectate.active and not _spec:
				_spec = true
				t = 0.0
			if _spec and t > 2.0 and t < 90.0:
				t = 100.0
				var v := _view(m)
				say(m, "spectating: %s" % v)
				if not (v.world and v.screens == "video"):
					bad.append("spectating dark (%s)" % v.screens)
			var o = root.find_child("OpRespawn", true, false)
			if t < 90.0 and t > 60.0 and not over and o != null and not p.alive and done < 3:
				bad.append("never came back")
				_finish(m)
			elif o != null and o.respawned > _respawned:
				_respawned = o.respawned
				var rows: Array = m.comms._log.filter(func(e): return "lost." in String(e[2]))
				say(m, "CP's signal lost before the respawn: %d; on the HUD's log a frame before %d, now %d" % [_lost_calls(m, 0), _rows, rows.size()])
				if not rows.is_empty():
					bad.append("signal lost still on the HUD")
				_hist = m.radio.history.size()
				done += 1
				say(m, "respawned (end clock %.1f, beat %s)" % [m.story._end_t, m.story.beat.get("id", "?")])
				_go(3)
			elif over:
				say(m, "DEBRIEF before a respawn")
				if done < 3:
					bad.append("the mission ended before the respawn")
				_finish(m)
			elif done >= 3 and t > 60.0 and t < 90.0:
				bad.append("none left and no end")
				_finish(m)
		3:
			if t < 4.0:
				return false
			say(m, "4 s on: %s" % _view(m))
			if not _ok(m):
				bad.append("respawn %d's cockpit: %s" % [done, _view(m)])
			if shot != "":
				_shot(m)
			_go(4)
		4:
			if over or m.story._end_t > 0.0 or m.story.ss.aborted:
				say(m, "ENDING %.1f s after the respawn: results %s, end clock %.1f, aborted %s" % [t + 4.0, over, m.story._end_t, m.story.ss.aborted])
				bad.append("the mission ended after the respawn")
				_finish(m)
			elif not p.alive:
				say(m, "killed by the BETA: %s" % p.cause)
				_finish(m)
			elif done < n and t > 3.0:
				_spec = false
				_go(1)
			elif t > watch:
				_finish(m)
	return false


func _go(s: int) -> void:
	stage = s
	t = 0.0
	_step = 0


func _up(_m) -> int:
	return root.get_node("Game").wing.filter(func(w): return is_instance_valid(w) and w.alive).size()


var _step := 0
func _die(m, p, lr) -> void:
	var cd = root.find_child("CockpitDeath", true, false)
	match kind:
		"plain": p.kill("TEST")
		"crush":
			p.knock_down("TEST")
			p.kill("GRAPPLER-CLASS")
		"laser": lr.lasered()
		"sd": lr._detonate(true)
		"smash":
			if root.get_node("Game").death_scenes:
				cd.smash("wall")
			p.kill("IMPACT")
		"impale": lr.impaled("FORT-CLASS")
		"tank": lr._breached()
		"soldier":
			if root.get_node("Game").death_scenes:
				lr._soldier_in()
				lr._death_cause = "BREACHED"
			else:
				lr._breached()
		"hatch":
			m.cockpit.set_screens("dark")  # (as HatchCam._failing leaves them, the pilot killed by something else)
			m._sync_views()
			p.kill("TEST")
		_:
			lr.doom_t = 5.0  # (a dying machine: the handles work)
			lr.press_eject()
			lr.doom_t = -1.0


## Out of the machine: what happens to the pod once it's down.
func _after(m, p, lr) -> void:
	if _step > 0 or not (kind in ["pod_eaten", "quiet", "foot", "foot_dead"]) or not lr.can_leave_pod():
		return
	_step = 1
	match kind:
		"pod_eaten": lr._pod_eaten()
		"quiet": lr.pod_pistol._end()
		"foot": lr.leave_pod()
		"foot_dead":
			lr.leave_pod()
			p.kill("EATEN ALIVE")
	say(m, "the pod's down: %s" % kind)


func _shot(m) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(shot)
	say(m, "shot %s" % shot)
