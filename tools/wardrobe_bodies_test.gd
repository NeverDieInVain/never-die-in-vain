extends SceneTree
## WHO A WARDROBE ITEM IS FOR (scripts/wardrobe_fit.gd fits, worn): a jacket by its cuts, a hat by its "bodies"; the terminal's
## list, the model a look gets, and a "fitted" jacket worn as made. The items are made here, from the game's own models.
##   godot --headless --audio-driver Dummy --path . -s tools/wardrobe_bodies_test.gd
## Prints WARDROBE BODIES lines and PASS or FAIL last; exit 1 on a failure.

const CUT := "res://assets/wardrobe/jackets/jacket_varsity_f.glb"
const HAT := "res://assets/wardrobe/hats/hat_boonie.glb"
const HERS := {"master_": CUT, "msf_": CUT}
var S4: GDScript
var Cos: GDScript
var Lobby: GDScript
var bad := 0
var n := 0


func _initialize() -> void:
	_run.call_deferred()


func _ok(good: bool, what: String) -> void:
	n += 1
	if not good:
		bad += 1
		print("WARDROBE BODIES FAIL: ", what)


func _run() -> void:
	S4 = load("res://scripts/set4_pilot.gd")
	Cos = load("res://scripts/cosmetics.gd")
	Lobby = load("res://scripts/chibi_lobby.gd")
	for it in Cos.items():
		for b in ["female", "male"]:
			_ok(S4.FIT.fits(it, b) and S4.FIT.made_for(it) == "", "the game's own %s isn't for everyone" % it.id)
	_add({"id": "t_hers", "slot": "jacket", "cuts": HERS})
	_add({"id": "t_casual", "slot": "jacket", "cuts": {"master_": CUT}})
	_add({"id": "t_his", "slot": "jacket", "cuts": {"m_": CUT}})
	_add({"id": "t_fitted", "slot": "jacket", "cuts": HERS, "fitted": true})
	_add({"id": "t_hat", "slot": "head", "model": HAT, "bodies": ["male"]})
	_ok(S4.FIT.made_for(Cos.item("t_hers")) == "For women. " and S4.FIT.made_for(Cos.item("t_hat")) == "For men. ", "the COMMISSARY's label")

	# the model a look gets: the suit under a jacket, and hat hair, only with an item that is worn
	for t in [["female", "hardsuit", {"jacket": "t_hers"}, "msf_bob"], ["male", "hardsuit", {"jacket": "t_hers"}, "mhs_crewcut"],
			["female", "hardsuit", {"jacket": "t_casual"}, "hsd_bob"], ["male", "hardsuit", {"jacket": "jacket_varsity"}, "msm_crewcut"],
			["female", "casual", {"head": "t_hat"}, "master_bob"], ["male", "casual", {"head": "t_hat"}, "m_cap"]]:
		var got := String(S4.path_for(_look(t[0], t[2]), t[1])).get_file().get_basename()
		_ok(got == t[3], "%s: %s" % [t, got])

	# on the pilot
	var hers := _dressed("master_bob", _look("female", {"jacket": "t_hers"}))
	var made := _dressed("master_bob", _look("female", {"jacket": "t_fitted"}))
	var src := (load(CUT) as PackedScene).instantiate()
	var own := (src.find_children("jacket*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	_ok(hers.jacket != null and made.jacket != null, "no jacket on her")
	_ok(_far(made.jacket, own) == 0.0, "a fitted jacket isn't as made: %.4f m" % _far(made.jacket, own))
	_ok(_far(hers.jacket, own) > 0.01, "a plain one isn't reshaped")
	_ok(_far(made.body, hers.body) == 0.0 and _far(made.body, _dressed("master_bob", _look("female", {})).body) > 0.01, "the body under a fitted jacket isn't drawn in the same")
	src.free()
	_ok(_dressed("m_crewcut", _look("male", {"jacket": "t_hers"})).jacket == null, "her jacket on him")
	_ok(not _dressed("master_bob", _look("female", {"head": "t_hat"})).hat and _dressed("m_crewcut", _look("male", {"head": "t_hat"})).hat, "his hat")
	# the dog: the men's cut, m_ too, even with an old save's "female"
	var dog := _look("female", {"jacket": "t_his"})
	dog.head = "doge"
	_ok(_dressed("doge_rigged", dog).jacket != null, "no jacket on the dog")
	dog.cos = {"jacket": "t_hers"}
	_ok(_dressed("doge_rigged", dog).jacket == null, "her jacket on the dog")

	_add({"id": "t_lost", "slot": "jacket", "cuts": {"m_": "res://assets/wardrobe/jackets/no_such.glb"}})
	_ok(_dressed("m_crewcut", _look("male", {"jacket": "t_lost"})).body != null, "a jacket whose file isn't there")

	# the terminal: what it lists for each, and the account's loadout kept
	var pilots := root.get_node("Pilots")
	pilots.account = {"wardrobe": {"jacket": "t_hers"}}
	for b in ["female", "male"]:
		pilots.me = {"look": _look(b, {})}
		var w = load("res://scripts/wardrobe.gd").new()
		root.add_child(w)
		var ids: Array = w._grid.get_children().filter(func(c): return not c.is_queued_for_deletion()).map(func(c): return String(c.get_meta("id")))
		_ok(ids.has("t_hers") == (b == "female") and ids.has("jacket_varsity"), "%s: the list %s" % [b, ids])
		_ok(w._worn("jacket") == ("t_hers" if b == "female" else ""), b + ": the slot shows " + w._worn("jacket"))
		_ok(String(w._info.text).contains("3 more made for the women") == (b == "male"), b + ": " + w._info.text)
		w.pick("")
		_ok(w.draft.has("jacket") == (b == "male"), b + ": NONE takes hers off, and leaves one he isn't shown")
		w.free()
	# a mod's mistakes: the hardsuit stays on where no jacket goes over it, and a "fitted" that isn't true is a plain jacket
	_add({"id": "t_null", "slot": "jacket", "cuts": null})
	_add({"id": "t_text", "slot": "jacket", "cuts": CUT})
	for id in ["t_lost", "t_null", "t_text"]:
		for t in [["female", "hsd_bob"], ["male", "mhs_crewcut"]]:
			var got := String(S4.path_for(_look(t[0], {"jacket": id}), "hardsuit")).get_file().get_basename()
			_ok(got == t[1], "%s, %s in the hardsuit: '%s'" % [id, t[0], got])
	for v in ["true", 1.0]:
		var id := "t_fitted_%d" % typeof(v)
		_add({"id": id, "slot": "jacket", "cuts": HERS, "fitted": v})
		var j: Mesh = _dressed("master_bob", _look("female", {"jacket": id})).jacket
		_ok(j != null and _far(j, (_dressed("master_bob", _look("female", {"jacket": "t_fitted"})).jacket)) > 0.01, '"fitted": %s isn\'t a plain jacket' % JSON.stringify(v))
	print("WARDROBE BODIES %s: %d checks, %d bad" % ["FAIL" if bad else "PASS", n, bad])
	quit(1 if bad else 0)


func _add(it: Dictionary) -> void:
	it.merge({"name": it.id, "tier": "starter", "desc": ""})
	Cos.items().append(it)
	Cos._items[it.id] = it


func _look(body: String, cos: Dictionary) -> Dictionary:
	return {"body": body, "refined": true, "set4_hair": "bob" if body == "female" else "crewcut", "cos": cos}


## {jacket, body: their meshes, hat: whether one is on}
func _dressed(model: String, look: Dictionary) -> Dictionary:
	var p = S4.new()
	root.add_child(p)
	p.build(S4.DIR + model + ".glb")
	p.wear(look)
	var out := {"jacket": null, "body": null, "hat": p._sk.get_node_or_null("HatAt") != null}
	for m: MeshInstance3D in p.model.find_children("*", "MeshInstance3D", true, false):
		if m.name.begins_with("jacket"):
			out.jacket = m.mesh
		elif m.skin and not m.name.begins_with("hair") and out.body == null:
			out.body = m.mesh
	p.free()
	return out


## How far two meshes' points are apart at most, metres.
func _far(a: Mesh, b: Mesh) -> float:
	var far := 0.0
	for s in a.get_surface_count():
		var va: PackedVector3Array = a.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		var vb: PackedVector3Array = b.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		if va.size() != vb.size():
			return INF
		for i in va.size():
			far = maxf(far, va[i].distance_to(vb[i]))
	return far
