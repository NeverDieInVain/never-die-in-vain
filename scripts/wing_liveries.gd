extends RefCounted
## THE WINGMATES' PAINT (the Developer 2026-12-25: "apply saved TSF liveries / decal sets in the hangar to wingmates that you fly
## with ... so you can have a pimped out squad"): one of MY LIVERIES (SavedLiveries) on a roster pilot's machine, picked in the
## hangar's PAINT tab (LoadoutEditor). The host's to pick, as their TSF is (PilotGen.set_tsf).
##
## It's kept on the roster member, member["livery"], in the base's server record: saved, theirs in any slot, and at every guest with
## the rest of the record (an older game takes no notice of it: they wear the usual paint there). A copy, not a link: deleting the
## saved livery leaves them in it; saving over it repaints them (renew).
##   {"name", "code": the paint (Livery.pack), "lights", "marks": [TsfDecals.pack_marks, ...], "paint": [TsfPaint.pack, ...]}
## The packed forms, a machine each: the record goes out whole at every change, and what comes in is checked by the unpackers.
##
## Worn where the roster flies (PilotGen.plan_tsf, once, in the load): never in a story, whose cast has its own. The look alone:
## their guns stay their slot's. No AI markings over it (Livery "given").

const SavedLiveries := preload("res://scripts/saved_liveries.gd")
const TsfPaint := preload("res://scripts/tsf_paint.gd")
const KEY := "livery"
const CODE_MAX := 256
const PART_MAX := 2048  # (the longest is a full coat of paint: ~1,480)
const MACHINES := 8
const IMAGES := 24  # the wing's custom decal images a guest asks for, at most


## The roster pilots who fly sorties, flight 1's first.
static func crew() -> Array:
	var all := PilotGen.living().filter(func(m): return PilotGen.flies(m))
	return all.filter(func(m): return int(m.get("flight", 0)) != 2) + all.filter(func(m): return int(m.get("flight", 0)) == 2)


## The machines a class may fly: a livery's decals and paint by part are kept for these before any other.
static func _styles() -> Array:
	var out := [MechModel.AI_STYLE]
	for id: String in PilotRanks.ids():
		for st: String in PilotRanks.machines(id):
			if not st in out:
				out.append(st)
	return out.slice(0, MACHINES)


## The machines whose decals and paint are kept, MACHINES at most: the one flown, what a class may fly, then the livery's others.
static func _kept(l: Dictionary, flown: String) -> Array:
	var all := _styles()
	for k in ["marks", "paint"]:
		for st: String in l.get(k, {}):
			if not st in all:
				all.append(st)
	all = all.filter(func(st): return (l.get("marks", {}) as Dictionary).has(st) or (l.get("paint", {}) as Dictionary).has(st))
	var out := all.slice(0, MACHINES)
	if flown in all and not flown in out:
		out[-1] = flown
	return out


## A look as a member flying `flown` keeps it.
static func entry(nm: String, look: Dictionary, flown := "") -> Dictionary:
	var l := Livery.normalize(look)
	var out := {"name": nm, "code": Livery.pack(l, false), "lights": l["lights"], "marks": [], "paint": []}
	for st: String in _kept(l, flown):
		var mk := TsfDecals.pack_marks(l.get("marks", {}), st)
		if mk != "":
			(out["marks"] as Array).append(mk)
		var pt := TsfPaint.pack(l, st)
		if pt != "":
			(out["paint"] as Array).append(pt)
	return out


## The look a member was given, {} for none (or anything that isn't ours: a guest has it from the host).
static func look_of(m: Dictionary) -> Dictionary:
	return _look(m.get(KEY))


static func _look(e) -> Dictionary:
	if not e is Dictionary or not e.get("code") is String or (e["code"] as String).length() > CODE_MAX:
		return {}
	var l := Livery.unpack(e["code"])
	if l.is_empty():
		return {}
	var marks := {}
	for c in _codes(e.get("marks")):
		marks.merge(TsfDecals.unpack_marks(c))
	var paint := {}
	for c in _codes(e.get("paint")):
		var p := TsfPaint.unpack(c)
		if not p.is_empty():
			l["palette"] = p["palette"]
			paint.merge(p["paint"])
	l["marks"] = marks
	l["paint"] = paint
	if e.get("lights") is String:
		l["lights"] = e["lights"]
	l = Livery.normalize(l)
	var out := {}
	for k: String in SavedLiveries.LOOK:
		if l.has(k):
			out[k] = l[k]
	return out


static func _codes(v) -> Array:
	return (v as Array).slice(0, MACHINES).filter(func(c): return c is String and (c as String).length() <= PART_MAX) if v is Array else []


static func name_of(m: Dictionary) -> String:
	var e = m.get(KEY)
	return String(e["name"]).left(SavedLiveries.Saves.NAME_MAX) if e is Dictionary and e.get("name") is String else ""


## Is this member in the saved livery nm as it is now?
static func wears(m: Dictionary, nm: String, look: Dictionary) -> bool:
	return name_of(m) == nm and m[KEY] == entry(nm, look, PilotGen.tsf_flown(m))


## liv (an AI slot's, its guns) in a given look.
static func dress(liv: Dictionary, look: Dictionary) -> Dictionary:
	if look.is_empty():
		return liv
	var out := SavedLiveries.put_on(liv, look)
	out.erase("ai")
	out["given"] = true
	return out


## (host) The saved livery nm on these roster pilots; "": back to their own paint. Returns "" or why not.
static func give(ids: Array, nm: String) -> String:
	if Net.role == "client":
		return "THE HOST PAINTS THE WING"
	var look := {}
	if nm != "":
		var i := SavedLiveries.index_of(nm)
		if i < 0:
			return "NO SUCH LIVERY"
		look = SavedLiveries.all()[i]["liv"]
		for h: String in TsfDecals.images_in(Livery.normalize(look)):
			DecalImages.keep(h)  # (the player's own images: their files may go)
	var any := false
	for m: Dictionary in crew():
		if String(m["id"]) in ids:
			any = true
			if nm == "":
				m.erase(KEY)
			else:
				m[KEY] = entry(nm, look, PilotGen.tsf_flown(m))
	if not any:
		return "NOT ON THE ROSTER"
	Pilots.save_server()
	if Net.online():
		Net.send_lounge("server", Pilots.server)
	return ""


## A saved livery saved over: whoever wears it gets the new one.
static func renew(nm: String) -> void:
	var ids := crew().filter(func(m): return name_of(m) == nm).map(func(m): return String(m["id"]))
	if not ids.is_empty() and Net.role != "client":
		give(ids, nm)


## Placed decals or paint by part in this look, none of it for the machine this pilot flies?
static func misses(m: Dictionary, look: Dictionary) -> bool:
	var st := PilotGen.tsf_flown(m)
	for k in ["marks", "paint"]:
		var d: Dictionary = look.get(k, {})
		if not d.has(st) and d.values().any(func(l): return not (l as Array).is_empty()):
			return true
	return false


## This sortie's paint for a pilot who joins it under way: it never had the host's roster (JoinRun). slot -> a member's entry.
static func wire(who: Dictionary) -> Dictionary:
	var out := {}
	for s in who:
		if not look_of(who[s]).is_empty():
			out[int(s)] = who[s][KEY]
	return out


## ... and at the pilot joining: slot -> look, checked.
static func unwire(d) -> Dictionary:
	var out := {}
	if d is Dictionary:
		for s in PilotGen.AI_SLOTS:
			var l := _look(d.get(s))
			if not l.is_empty():
				out[s] = l
	return out
