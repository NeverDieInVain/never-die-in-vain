extends SceneTree
## The 0.7.11 perf fixes against what they replaced (2026-12-22): Livery.hands_only gives normalize's guns, and what each costs; the baked FLIGHT
## PATH MARKER (Hud._fp_mesh) against the strokes it was, by pixels and by time. Windowed for the marker (headless draws nothing):
## godot --path . --resolution 640x360 -s tools/perf_0711_test.gd [-- --out=dir]
const N := 400
class Mark extends Node2D:
	var mm = null  # (a fit: [dark mesh, tint mesh])
	var mode := 0  # 0 none, 1 strokes, 2 baked
	var back := false
	var n := 1
	var us := 0
	func _draw() -> void:
		var t0 := Time.get_ticks_usec()
		for i in n:
			var at := Vector2(40.3 + (i % 20) * 28, 40.6 + (i / 20) * 14)
			if mode == 1: _old(at)
			elif mode == 2:
				var H = load("res://scripts/hud.gd")
				draw_mesh(mm[0] if mm else H._fp_mesh(back, true), null, Transform2D(0.0, at), Color(0.0, 0.04, 0.07, 0.36))
				draw_mesh(mm[1] if mm else H._fp_mesh(back, false), null, Transform2D(0.0, at), Color(0.4, 0.95, 1.0, 0.9))
		us = Time.get_ticks_usec() - t0
	func _old(at: Vector2) -> void:
		var R := 8.0
		for o in [true, false]:
			var k := Color(0.0, 0.04, 0.07, 0.36) if o else Color(0.4, 0.95, 1.0, 0.9)
			var wd := 2.4 if o else 1.3
			draw_arc(at, R, 0.0, TAU, 20, k, wd, true)
			if back:
				var x := R * 0.7071
				draw_line(at + Vector2(-x, -x), at + Vector2(x, x), k, wd, true)
				draw_line(at + Vector2(-x, x), at + Vector2(x, -x), k, wd, true)
			else:
				draw_line(at + Vector2(-R, 0), at + Vector2(-R - 11.0, 0), k, wd, true)
				draw_line(at + Vector2(R, 0), at + Vector2(R + 11.0, 0), k, wd, true)
				draw_line(at + Vector2(0, -R), at + Vector2(0, -R - 7.0), k, wd, true)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var L = load("res://scripts/livery.gd")
	var P = root.get_node("Pilots")
	var RS = load("res://scripts/research.gd")
	var guns: Array = load("res://scripts/weapon_meshes.gd").issued() + ["nonsense"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bad := 0
	var fits := [{}, null, L.DEFAULT]
	for i in 3000:
		var f := {}
		for kv in [["rifle", guns], ["rifle_l", guns], ["rifle_r", guns], ["shield", [true, false]], ["shield_side", ["left", "right"]], ["hand_sword", ["none", "left", "right", "both", "two", "x"]],
				["hand_empty", ["none", "left", "right", "both"]], ["pintle", ["bare", "guns", "x"]], ["hands", [{"left": "gun", "right": "sword", "grip": "two"}, {"left": "shield", "right": "gun"}, {"left": "empty", "right": "gun"}]]]:
			if rng.randf() < 0.45:
				f[kv[0]] = kv[1][rng.randi() % kv[1].size()]
		fits.append(f)
	for f in fits:
		var a: Dictionary = RS.refit(L.normalize(f))
		var b: Dictionary = RS.refit(L.hands_only(f))
		for h in 2:
			if L.gun_of(a, h) != L.gun_of(b, h):
				bad += 1
	print("GUNS %d fits (%d guns): %d differ" % [fits.size(), guns.size() - 1, bad])
	P.me = {"tsf": L.normalize(L.DEFAULT)}
	for h in 2:
		var t0 := Time.get_ticks_usec()
		for i in 2000: L.gun_of(P.sortie_livery(), h)
		var t1 := Time.get_ticks_usec()
		for i in 2000: P.sortie_gun(h)
		var t2 := Time.get_ticks_usec()
		print("GUN hand %d: whole fit %.1f us, hands only %.1f us" % [h, (t1 - t0) / 2000.0, (t2 - t1) / 2000.0])
	var W = load("res://scripts/weapon_meshes.gd")
	var t3 := Time.get_ticks_usec()
	for i in 2000: W.player_type(1)
	print("GUN player_type now: %.1f us a call" % ((Time.get_ticks_usec() - t3) / 2000.0))
	var TR = load("res://scripts/training.gd")
	var MM = load("res://scripts/mech_model.gd")
	for q in [["fit_for", func(): TR.fit_for("x")], ["default_style", func(): MM.is_v3(MM.default_style())], ["issued", func(): W.issued()], ["get_node", func(): root.get_node_or_null("Pilots")], ["nothing", func(): pass]]:
		t3 = Time.get_ticks_usec()
		for i in 2000: q[1].call()
		print("GUN part %s %.1f us" % [q[0], (Time.get_ticks_usec() - t3) / 2000.0])
	var E = load("res://scripts/equipment.gd")
	bad = 0
	for id in E._items["guns"].keys() + Array(W.TYPES if W.TYPES is Array else W.TYPES.keys()) + ["", "nonsense"]:
		if E.is_issued("guns", id) != (id in W.issued()): bad += 1
	print("GUN is_issued: %d differ" % bad)
	bad = 0
	for f in fits.slice(2, 400):  # (the once-a-frame memory: a fit changed in the same frame is seen at once)
		P.me["tsf"] = L.normalize(f)
		for h in 2:
			if P.sortie_gun(h) != L.gun_of(P.sortie_livery(), h): bad += 1
	print("GUN changed within a frame: %d stale" % bad)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		var bg := ColorRect.new()
		bg.color = Color(0.5, 0.6, 0.7)
		bg.size = Vector2(4000, 4000)
		root.add_child(bg)
		var m := Mark.new()
		root.add_child(m)
		for back in [false, true]:
			m.back = back
			var im := []
			for mode in [1, 2]:
				m.n = 1
				m.mode = mode
				m.queue_redraw()
				for i in 4: await process_frame
				await RenderingServer.frame_post_draw
				im.append(root.get_texture().get_image())
			var worst := 0.0
			var cnt := 0
			for y in 80:
				for x in 80:
					var a: Color = im[0].get_pixel(x, y)
					var b: Color = im[1].get_pixel(x, y)
					var d := maxf(maxf(absf(a.r - b.r), absf(a.g - b.g)), absf(a.b - b.b))
					worst = maxf(worst, d)
					if d > 0.02: cnt += 1
			print("MARK back=%s: worst pixel off by %.3f, %d pixels over 0.02" % [back, worst, cnt])
			for k in 2: im[k].get_region(Rect2i(10, 10, 60, 60)).save_png("res://recordings/perf_0711/mark_%s_%s.png" % [back, ["old", "new"][k]])
		if "--fit" in OS.get_cmdline_user_args():
			await _fit(m)
		m.back = false
		m.n = N
		var tot := {0: 0.0, 1: 0.0, 2: 0.0}
		var dr := {0: 0.0, 1: 0.0, 2: 0.0}
		for r in 6:
			for mode in [0, 1, 2]:
				m.mode = mode
				for i in 10:
					m.queue_redraw()
					await process_frame
				var t0 := Time.get_ticks_usec()
				for i in 60:
					m.queue_redraw()
					await process_frame
					dr[mode] += m.us
				tot[mode] += (Time.get_ticks_usec() - t0) / 60.0
		for mode in [1, 2]:
			print("MARK %s: %.1f us a marker a frame (its draw calls in script %.1f us)" % [["", "strokes", "baked"][mode], (tot[mode] - tot[0]) / 6.0 / N, dr[mode] / 360.0 / N])
	quit()

## --fit: which core and feather come nearest the engine's own strokes, over a row of markers at different fractions of a pixel.
func _fit(m: Mark) -> void:
	var H = load("res://scripts/hud.gd")
	m.back = false
	m.n = 1
	m.mode = 1
	m.queue_redraw()
	for i in 3: await process_frame
	var o: Image = root.get_texture().get_image()
	m.mode = 2
	var res := []
	for fe in [0.8, 0.9, 1.0, 1.1, 1.25]:
		for sh in [-0.6, -0.53, -0.46, -0.39, -0.32, -0.25]:
			m.mm = [H._fp_build(false, maxf(1.2 + sh, 0.0), fe), H._fp_build(false, maxf(0.65 + sh, 0.0), fe)]
			m.queue_redraw()
			for i in 3: await process_frame
			var im: Image = root.get_texture().get_image()
			var e := 0.0
			var w := 0.0
			for y in range(20, 60):
				for x in range(12, 70):
					var pa := o.get_pixel(x, y)
					var pb := im.get_pixel(x, y)
					var d := maxf(maxf(absf(pa.r - pb.r), absf(pa.g - pb.g)), absf(pa.b - pb.b))
					e += d
					w = maxf(w, d)
			res.append([e, w, fe, sh])
	res.sort_custom(func(a, b): return a[0] < b[0])
	for r in res.slice(0, 5): print("MARKFIT sum %.2f worst %.3f feather %.2f core half-width %+.2f" % r)
	m.mm = null
