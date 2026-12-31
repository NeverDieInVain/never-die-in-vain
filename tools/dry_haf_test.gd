extends SceneTree
## Dry tanks: neither NOE (Ctrl) nor HAF (H) comes on, and neither adds speed; with propellant both do (GitHub issue #9).
## Also: Xinba's 120 mm support gun finds its model, with the gun's own surfaces (NDIV-AB: it asked for a missing file every frame).
##   godot --headless --audio-driver Dummy --path . -s tools/dry_haf_test.gd

var bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		bad += 1


func _mech(fuel: float):
	var p = load("res://scripts/pilot_mech.gd").new()
	p.alive = true
	p.phase = "mech"
	p.haf_allowed = true
	p.grounded = false
	p.agl = 400.0
	p.pos = Vector3(0, 400, 0)
	p.vel = Vector3.ZERO
	p.propellant = fuel
	return p


func _run() -> void:
	var said := []
	var p = _mech(0.0)
	p.haf_event.connect(func(w): said.append(w))
	for i in 5:
		p.toggle_haf()
		p.set_noe(true)
	_check("dry: H and Ctrl five times, no HAF, no NOE", not p.haf and not p.noe)
	_check("dry: no speed gained (%.1f m/s)" % p.vel.length(), p.vel.length() < 0.01)
	_check("dry: nothing announced %s" % [said], not said.has("on"))
	var q = _mech(50.0)
	q.toggle_haf()
	_check("with propellant: H puts it in HAF and NOE", q.haf and q.noe)
	for m in [p, q]:
		if m is Node:
			m.free()
	var path: String = load("res://scripts/xinba/research/Grip.gd").SUPPORT_SCN
	var sc = load(path) if ResourceLoader.exists(path) else null
	_check("the support gun's model is there", sc is PackedScene)
	if sc is PackedScene:
		var r: Node = sc.instantiate()
		var parts := r.find_children("*", "MeshInstance3D", true, false)
		_check("it has a mesh with its own materials", not parts.is_empty() and parts[0].mesh.surface_get_material(0) != null)
		r.free()
	print("DRY HAF TEST: %s" % ("PASS" if bad == 0 else "FAIL (%d)" % bad))
	quit(1 if bad else 0)
