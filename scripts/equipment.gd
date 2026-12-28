class_name Equipment
extends RefCounted
## THE EQUIPMENT REGISTRY (the Developer 2026-12-05: "players can add their own equipment as categories, e.g. shields, guns"):
## every hand gun and shield a TSF can carry is one JSON file, res://data/equipment/<category>/<id>.json, the id its file
## name. The game's own items live there too (the Type 87 family, the Type-92, the Jian), so built-in and modded gear go
## through one path. A mod ADDS an item by shipping a new file (and its model) at a new path; replacing a built-in's file
## changes that item. Mods can't carry code, so the categories and what each can do are the game's:
##
##   guns     a hand gun (Livery "rifle"): its model, the points effects and hands use (WeaponMeshes.POINTS' keys), its
##            stats over the loadout's 36 mm (GUN_STATS), "modes" (its fire selector), "scope" (a two-handed gun's zoom
##            levels), "sounds" ("fire", "reload"), "two_hand" (one gun in both hands: the marksman's rules), a "muzzle2"
##            (a second barrel: the 120 mm on G), "pylon_rack" (the gun may go up onto an empty pylon: the Type 87 only,
##            the pylon shows the 87-P).
##   shields  a shield (Livery "shield_kind"): its model and painted map (built in the Type-92's frame: the handle at
##            MechModel.SHIELD_GRIP), "style" "plates" (the Type-92's reactive plates, "plates" charges) or "edged" (the
##            Jian's cutting bash), "block_lift" (metres the block pose raises it).
##   racks    (0.7.10, list item 32) a pauldron missile rack (Livery "rack"; PauldronRack): its model, "missiles" a rack,
##            "salvo", "salvo_gap", "muzzle" and its "projectile" (ProjectileKind: "missile", or "explosive" rockets). Drawn and
##            fired only on a machine whose data declares "pauldron_mounts".
##   both     "drag" (0.7.10): what carrying it adds to the machine's drag in THE AIR DRAG TRIAL (TsfStats), 0.05 = 5 % more.
##   guns     "projectile" (0.7.10, list item 32): what it fires, if not the game's round (ProjectileKind, read once here: the
##            stats' "pj"): an explosive shell, a beam, a missile, a round with its own fall, pierce, tracer or model.
##   both     "lock" (0.7.10): a missile launcher's seeker (MissileLock: arm, lock-on and salvo), kept on its missile's kind.
##   guns     "pylon" (0.7.10, list item 6): {"ok": true, "offset", "rot", "scale"}: the gun may ride a shoulder pylon in the AC
##            Type 87-P's place (the hangar's PYLON row, Livery "pylon_guns"): _pylon.
##   all      "picker" (0.7.10, list item 87): the hangar picker's tab (PICKER_TABS); left out, the game's own choice.
##
## Read once, at first use (after Mods has loaded every pack). Every value is checked here: a bad item is skipped with a
## line in the log (EQUIPMENT: ...), never a crash. docs/MODDING.md "Adding equipment".

const ROOT := "res://data/equipment"
const CATEGORIES := ["guns", "shields", "racks"]
const ID_OK := "abcdefghijklmnopqrstuvwxyz0123456789_-"
const NAME_MAX := 32
const ABOUT_MAX := 120
const SHIELD_STYLES := ["plates", "edged"]
## THE EQUIPMENT PICKER's tabs an item may name ("picker", any category; list item 87): left out, the game's own choice (a gun one- or
## two-handed by its "two_hand", a shield SHIELD, a rack OTHER: picker_tab).
const PICKER_TABS := ["one_handed", "two_handed", "blade", "shield", "other"]
## Built-in items (shipped with the game): never part of the multiplayer check (wire()). A file a mod puts at one of these
## paths still counts as modded: its text is hashed (_hash_text).
const BUILTIN := {"guns": ["type87v3", "amws21", "t87s", "amws21s"], "shields": ["t92", "jian"], "racks": []}
## The gun points that are positions (rifle frame, metres) and the ones that are numbers / flags (WeaponMeshes.POINTS).
const GUN_VECS := ["muzzle", "muzzle2", "port", "mag", "grip", "mesh_pos", "mag_size", "two_support", "two_butt", "two_palm"]
const GUN_NUMS := {"rake": [-1.5, 1.5], "wrist": [-90.0, 90.0], "reload_pitch": [-90.0, 90.0], "reload_roll": [-3.2, 3.2]}
const GUN_NEEDS := ["muzzle", "port", "mag", "grip"]
## A gun's stats over the loadout's hand gun entry (Weapons): [min, max]. One left out: the game's own (a one-handed gun the
## Type 87's, a two-handed one the Type 87 Support's). All of them in one Dictionary, Weapons' "gs" on the hand gun's entry and
## Wingman.rgun on the AI's: "pellets" (projectiles a round, "dmg" each), "speed" (m/s), "pen" (0..1: an AP round's energy, the 57 mm's
## 0.75: through what it hits, its damage x what's left), "reload" (s), "spares" (magazines a hip), "sway" (degrees the aim wanders),
## "kick" (x the view's and the arm's kick), "bloom_rounds" (rounds of held fire to the widest cone), "bloom" (that cone, x "spread").
## "speed" stops at 1600: the wire's shot carries 1638 m/s at most (Net.send_shot), the shooter's own speed in it.
## "spares" at 3: the hip racks' slots (MechModel.RACK_SLOTS). (The other tops raised for 0.7.8, a modder's request.)
const GUN_STATS := {"rate": [0.5, 40.0], "dmg": [0.1, 50.0], "spread": [0.0, 0.05], "mag": [10.0, 5000.0],
	"pellets": [1.0, 18.0], "speed": [200.0, 1600.0], "pen": [0.0, 1.0], "reload": [0.8, 18.0], "spares": [0.0, 3.0],
	"sway": [0.0, 3.0], "kick": [0.0, 6.0], "bloom_rounds": [1.0, 300.0], "bloom": [1.0, 15.0]}
const GUN_WHOLE := ["mag", "pellets", "spares"]
## THE PROJECTILE CAP: pellets x rate never over this a second a gun, the rate brought down to fit: what one gun could already put in
## the air ("rate"'s own most). Every one is a traced, drawn round on every machine in the game, the weakest too.
const SHOTS_MAX := 40.0
const RATE_DEFAULT := 18.0  # (Weapons.LOADOUTS' 36 mm and Wingman.RIFLE: a gun with pellets and no "rate")
const MODES := ["AUTO", "SEMI", "BURST"]  # (Weapons.FIRE_MODES)
const SCOPE_RANGE := [2.0, 30.0]  # (ZoomView: a picture under 1 degree falls back wide)
const SCOPE_N := 4
const SOUND_KEYS := ["fire", "reload"]
const SOUND_EXT := ["ogg", "wav", "mp3"]
const SOUND_BYTES := 4 * 1024 * 1024
const PLATES_MAX := 20

static var _items := {}  # category -> {id -> Dictionary}
static var _order := {}  # category -> [id] (built-ins by "order", then mods' by id)
static var _hash_text := ""
static var _at_path := ""  # (the file being read: Mods.problem_in)
static var _loaded := false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_hash_text = ""  # (a second read, if anything ever makes one, starts the key afresh: never each item twice)
	for cat: String in CATEGORIES:
		_items[cat] = {}
		var dir := ROOT.path_join(cat)
		var files := DirAccess.get_files_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray()  # ("racks" has no built-in folder: only a mod's pack brings one, and a missing folder logged an engine ERROR at every start)
		files.sort()
		var paths: Array = Array(files).map(func(f): return dir.path_join(f))
		var xb := XinbaContent.dir("data/equipment/" + cat)  # (XINBA'S MOD, BUILT IN: after ours)
		if xb != "":
			paths.append_array(Array(DirAccess.get_files_at(xb)).map(func(f): return xb.path_join(f)))
		var rows: Array = []
		for path: String in paths:
			var f := path.get_file()
			if f.get_extension().to_lower() != "json":
				continue
			var id := f.get_basename().to_lower()
			var text := FileAccess.get_file_as_string(path)
			var why := _id_why(id)
			var it := {}
			if why == "":
				var d = Mods.read_json(path)  # (with any mod's patch files laid on: docs/MODDING.md "Patch files")
				if not d is Dictionary:
					why = "not a JSON object"
				else:
					_at = "%s/%s" % [cat, id]
					_at_path = path
					it = _gun(d) if cat == "guns" else (_rack(d) if cat == "racks" else _shield(d))
					why = String(it.get("_why", ""))
			if why != "":
				print("EQUIPMENT: skipped %s: %s" % [path, why])
				Mods.problem_in(path, "%s: skipped" % why)
				continue
			it["id"] = id
			it["builtin"] = id in BUILTIN[cat] and not _modded(path)
			if not it["builtin"]:
				_hash_text += "%s/%s:%s\n" % [cat, id, text.md5_text()]
				for k: String in ["snd_fire", "snd_reload"]:  # (a sound file of the mod's own: the same file on every machine)
					var sp := String((it.get("stats", {}) as Dictionary).get(k, ""))
					if sp.begins_with("res://"):
						_hash_text += "%s %s\n" % [sp, _file_md5(sp)]
			_items[cat][id] = it
			rows.append([0 if it["builtin"] else 1, float(it["order"]), id])
		rows.sort()
		_order[cat] = rows.map(func(r): return r[2])
		if _order[cat].size() > 0:
			print("EQUIPMENT: %s %s" % [cat, ", ".join(_order[cat])])


## True when a loaded mod put this file in (a mod's pack replaces or adds files; the game's own are in its main pack).
static func _modded(path: String) -> bool:
	var m = Engine.get_main_loop().root.get_node_or_null("/root/Mods") if Engine.get_main_loop() is SceneTree else null
	if m == null:
		return false
	for md: Dictionary in m.active:
		if _zip_has(String(md.get("file", "")), path.trim_prefix("res://"), bool(md.get("folder", false))):
			return true
	return false


static func _zip_has(file: String, rel: String, folder: bool) -> bool:
	if folder:
		return FileAccess.file_exists(file.path_join(rel))
	var z := ZIPReader.new()
	if z.open(file) != OK:
		return false
	var has := z.file_exists(rel)
	z.close()
	return has


static func _id_why(id: String) -> String:
	if id.is_empty() or id.length() > 40:
		return "the file name (the item's id) must be 1-40 characters"
	for ch in id:
		if not ch in ID_OK:
			return "the file name (the item's id) may hold only a-z, 0-9, - and _"
	return ""


## A res:// path to a file of the game's (or a mod's) that exists; "" otherwise.
static func _res(v, need := true) -> String:
	var p := String(v) if v is String else ""
	if p == "" and not need:
		return ""
	if not p.begins_with("res://") or p.contains("..") or p.length() > 200:
		return ""
	return p if ResourceLoader.exists(p) else ""


static func _vec(v) -> Variant:
	if not v is Array or (v as Array).size() != 3:
		return null
	var out := Vector3.ZERO
	for i in 3:
		if not (v[i] is float or v[i] is int) or not is_finite(float(v[i])) or absf(float(v[i])) > 50.0:
			return null
		out[i] = float(v[i])
	return out


static func _num(d: Dictionary, k: String, lo: float, hi: float, dflt: float) -> float:
	var v = d.get(k, dflt)
	if not (v is float or v is int) or not is_finite(float(v)):
		return dflt
	return clampf(float(v), lo, hi)


static func _common(d: Dictionary) -> Dictionary:
	var it := {}
	it["name"] = String(d.get("name", "")).strip_edges().to_upper().substr(0, NAME_MAX)
	it["about"] = String(d.get("about", "")).strip_edges().substr(0, ABOUT_MAX)
	it["order"] = _num(d, "order", -1000.0, 1000.0, 100.0)
	it["requires_tech"] = String(d.get("requires_tech", "")).strip_edges().to_lower() if d.get("requires_tech", "") is String else ""  # (RESEARCH, list item 12: hidden in the hangar until that tech is researched: Research.item_locked)
	it["picker"] = ""  # (THE EQUIPMENT PICKER's tab, list item 87; "" the game's own choice: picker_tab)
	if d.has("picker"):
		var pk := String(d["picker"]).strip_edges().to_lower() if d["picker"] is String else ""
		if pk in PICKER_TABS:
			it["picker"] = pk
		else:
			_note("\"picker\" must be one of %s: left out" % ", ".join(PICKER_TABS))
	if it["name"] == "":
		it["_why"] = "no \"name\""
	return it


static func _gun(d: Dictionary) -> Dictionary:
	var it := _common(d)
	if it.has("_why"):
		return it
	it["model"] = _res(d.get("model"))
	if it["model"] == "":
		return {"_why": "\"model\" must be a res:// path to a model in the game or the mod"}
	var pd = d.get("points", {})
	if not pd is Dictionary:
		return {"_why": "\"points\" must be an object"}
	var pts := {"mesh_pos": Vector3.ZERO}  # (built round the TSF's hand: the palm at the origin)
	for k: String in GUN_VECS:
		if pd.has(k):
			var v = _vec(pd[k])
			if v == null:
				return {"_why": "point \"%s\" must be [x, y, z] in metres (each within 50)" % k}
			pts[k] = v
	for k: String in GUN_NUMS:
		if pd.has(k):
			pts[k] = _num(pd, k, GUN_NUMS[k][0], GUN_NUMS[k][1], 0.0)
	if bool(pd.get("two_hand", false)):
		pts["two_hand"] = true
	for k: String in GUN_NEEDS:
		if not pts.has(k):
			return {"_why": "point \"%s\" is missing (needed: %s)" % [k, ", ".join(GUN_NEEDS)]}
	it["points"] = pts
	it["stats"] = _gun_stats(d, bool(pts.get("two_hand", false)))
	var pr: Array = ProjectileKind.parse(d.get("projectile", null))  # (list item 32: what it fires, read once: the stats' "pj")
	for n: String in pr[1]:
		_note(n)
	if pr[0] != null:
		var pk: ProjectileKind = pr[0]
		it["stats"]["pj"] = pk
		if pk.kind == ProjectileKind.MISSILE:
			_lock(pk, d)
		if pk.speed > 0.0 and pk.kind != ProjectileKind.MISSILE:
			it["stats"]["speed"] = minf(pk.speed, float(GUN_STATS["speed"][1]))  # (the round's speed: the fire control's lead too)
	var heat := {}
	var hd = d.get("heat", {})
	if hd is Dictionary and not hd.is_empty():
		var bz = hd.get("barrel_z", [])
		if bz is Array and bz.size() == 2 and (bz[0] is float or bz[0] is int) and (bz[1] is float or bz[1] is int):
			heat["barrel_z"] = Vector2(clampf(float(bz[0]), -50, 50), clampf(float(bz[1]), -50, 50))
		heat["bore_y"] = _num(hd, "bore_y", -50.0, 50.0, 0.0)
		heat["bore_r"] = _num(hd, "bore_r", 0.0, 5.0, 0.3)
	it["heat"] = heat
	it["normal_map"] = _res(d.get("normal_map"), false)
	it["rm_map"] = _res(d.get("rm_map"), false)
	it["pylon_rack"] = bool(d.get("pylon_rack", false))
	it["pylon"] = _pylon(d.get("pylon", null))
	it["issued"] = bool(d.get("issued", true))
	it["calibre"] = _calibre(d.get("calibre"))
	it["drag"] = _drag(d)
	return it


## THE PYLON GUNS (0.7.10, list item 6, moistbobo's ask): "pylon": {"ok": true} lets the gun ride a shoulder pylon's arm in the AC
## Type 87-P's place: its model where the game seats a Type 87 there (the hand's size; the F-4's gun arm: where its hand Type 87
## sits), then "offset" [x, y, z] (its model's own units, as its "points"; within 50), "rot" [x, y, z] (degrees, within 360, about
## its origin) and "scale" (x that size, 0.1 to 5). {} when it can't ("ok" left out or false).
static func _pylon(v) -> Dictionary:
	if v == null:
		return {}
	if not v is Dictionary:
		_note("\"pylon\" must be an object: left out")
		return {}
	if not bool((v as Dictionary).get("ok", false)):
		return {}
	var out := {"offset": Vector3.ZERO, "rot": Vector3.ZERO, "scale": _num(v, "scale", 0.1, 5.0, 1.0)}
	for k: String in ["offset", "rot"]:
		if not (v as Dictionary).has(k):
			continue
		var a = v[k]
		var lim := 50.0 if k == "offset" else 360.0
		var ok: bool = a is Array and (a as Array).size() == 3
		var vv := Vector3.ZERO
		for i in 3:
			ok = ok and (a[i] is float or a[i] is int) and is_finite(float(a[i])) and absf(float(a[i])) <= lim
			if ok:
				vv[i] = float(a[i])
		if ok:
			out[k] = vv
		else:
			_note("pylon \"%s\" must be [x, y, z] (each within %d): left out" % [k, int(lim)])
	return out


## Can the gun ride a pylon ("pylon" ok)?
static func pylon_ok(id: String) -> bool:
	return id != "" and not (gun(id).get("pylon", {}) as Dictionary).is_empty()


## Every gun that can ride a pylon, in the hangar's order (issued_only: those the hangar offers).
static func pylon_guns(issued_only := true) -> Array:
	return ids("guns", issued_only).filter(func(id): return pylon_ok(String(id)))


## A gun's "calibre" on the LORE HUD's weapon rows, in place of the 36 mm (a player 2026-12-17: "could expose a "hud_caliber"
## parameter that overrides this value, otherwise default to 36mm"; the Developer: "Build all four"): millimetres (57 -> "57mm",
## "57" the same) or a few letters of its own (".50 CAL"), CALIBRE_MAX at most; "" left out, the HUD then reads the name
## (HudLore._calibre_name: "57mm MK.57" says 57mm, a name with none 36mm).
const CALIBRE_MAX := 8


static func _calibre(v) -> String:
	if v == null:
		return ""
	if v is String and (v as String).strip_edges().is_valid_float():
		v = (v as String).strip_edges().to_float()
	if v is float or v is int:
		var mm := float(v)
		if not is_finite(mm) or mm <= 0.0 or mm >= 1000.0:
			_note("\"calibre\" must be millimetres, over 0 and under 1000: left out")
			return ""
		return (str(roundi(mm)) if is_equal_approx(mm, roundf(mm)) else String.num(mm, 1)) + "mm"
	if v is String:
		return (v as String).strip_edges().substr(0, CALIBRE_MAX)
	_note("\"calibre\" must be a number of millimetres or a few letters: left out")
	return ""


static var _at := ""  # (the item being read, for _note)


## What carrying it adds to the TSF's drag in THE AIR DRAG TRIAL (TsfStats.load_drag): a share, 0.05 = 5 % more; 0 left out.
static func _drag(d: Dictionary) -> float:
	if not d.has("drag"):
		return 0.0
	var v = d["drag"]
	if not (v is float or v is int) or not is_finite(float(v)):
		_note("\"drag\" must be a number: left out")
		return 0.0
	var n := clampf(float(v), TsfStats.GEAR_DRAG[0], TsfStats.GEAR_DRAG[1])
	if n != float(v):
		_note("\"drag\" %s -> %s (%s to %s)" % [v, n, TsfStats.GEAR_DRAG[0], TsfStats.GEAR_DRAG[1]])
	return n


static func _note(s: String) -> void:
	print("EQUIPMENT: %s: %s" % [_at, s])
	Mods.problem_in(_at_path, s)


## A gun's numbers, selector, scope and sounds in one Dictionary, only what its file gives and only what's good: a bad value is left
## out (the game's own stands) and one out of range brought to the nearest, each with a line in the log.
static func _gun_stats(d: Dictionary, two_hand: bool) -> Dictionary:
	var stats := {}
	var sd = d.get("stats", {})
	if not sd is Dictionary:
		_note("\"stats\" must be an object: left out")
		sd = {}
	for k in sd:
		if not GUN_STATS.has(k):
			_note("stats \"%s\" isn't one the game knows: left out" % str(k).substr(0, 40))
	for k: String in GUN_STATS:
		if not sd.has(k):
			continue
		var v = sd[k]
		if not (v is float or v is int) or not is_finite(float(v)):
			_note("stats \"%s\" must be a number: left out" % k)
			continue
		var lo: float = GUN_STATS[k][0]
		var hi: float = GUN_STATS[k][1]
		var n := clampf(float(v), lo, hi)
		if k in GUN_WHOLE:
			n = roundf(n)
		if n != float(v):
			_note("stats \"%s\" %s -> %s (%s to %s%s)" % [k, v, n, lo, hi, ", whole" if k in GUN_WHOLE else ""])
		stats[k] = n
	var pl := int(stats.get("pellets", 1))
	if pl > 1:
		var most := SHOTS_MAX / pl
		if float(stats.get("rate", RATE_DEFAULT)) > most:
			_note("%d pellets: \"rate\" %.1f -> %.1f a second (%d projectiles a second at most)" % [pl, float(stats.get("rate", RATE_DEFAULT)), most, int(SHOTS_MAX)])
			stats["rate"] = most
	if d.has("modes"):
		var ms: Array = []
		if d["modes"] is Array:
			for m: String in MODES:  # (the selector's own order)
				if m in (d["modes"] as Array).map(func(x): return str(x).to_upper()):
					ms.append(m)
		if ms.is_empty():
			_note("\"modes\" must list one or more of %s: left out" % ", ".join(MODES))
		else:
			stats["modes"] = ms
	if d.has("scope"):
		var lv: Array = []
		if d["scope"] is Array:
			for x in d["scope"]:
				if (x is float or x is int) and is_finite(float(x)) and lv.size() < SCOPE_N:
					lv.append(clampf(float(x), SCOPE_RANGE[0], SCOPE_RANGE[1]))
		if not two_hand:
			_note("\"scope\" is a two-handed gun's: left out")
		elif lv.is_empty():
			_note("\"scope\" must list 1 to %d zoom levels (%d to %d): left out" % [SCOPE_N, int(SCOPE_RANGE[0]), int(SCOPE_RANGE[1])])
		else:
			stats["scope"] = lv
	if d.has("sounds"):
		if d["sounds"] is Dictionary:
			for k: String in SOUND_KEYS:
				if d["sounds"].has(k):
					var sn := _sound_ok(d["sounds"][k])
					if sn == "":
						_note("sound \"%s\" must be one of the game's (audio/sfx, its name without _1) or a res:// .ogg, .wav or .mp3: left out" % k)
					else:
						stats["snd_" + k] = sn
		else:
			_note("\"sounds\" must be an object: left out")
	return stats


## A sound's name as the game's audio/sfx has it, or a mod's res:// file; "" for neither.
static func _sound_ok(v) -> String:
	var s := String(v) if v is String else ""
	if s.begins_with("res://"):
		if s.contains("..") or s.length() > 200 or not s.get_extension().to_lower() in SOUND_EXT:
			return ""
		return s if ResourceLoader.exists(s) or FileAccess.file_exists(s) else ""
	if _id_why(s) != "":
		return ""
	return s if not _sfx_paths(s).is_empty() else ""


## audio/sfx's takes of a name: name_1 .. name_8, or the bare one (Sfx._takes' rule).
static func _sfx_paths(s: String) -> Array:
	var out: Array = []
	for tail: String in ["_1", "_2", "_3", "_4", "_5", "_6", "_7", "_8", ""]:
		if tail == "" and not out.is_empty():
			break
		for ext: String in SOUND_EXT:
			var p := XinbaContent.file("res://audio/sfx/%s%s.%s" % [s, tail, ext])
			if ResourceLoader.exists(p):
				out.append(p)
				break
	return out


static var _snd := {}  # a gun's sound (stats "snd_*") -> [AudioStream]


## The takes of a gun's sound, loaded once: imported files, or a mod's plain .ogg / .wav / .mp3 as it is.
static func sound_takes(s: String) -> Array:
	if _snd.has(s):
		return _snd[s]
	var out: Array = []
	for p: String in ([s] if s.begins_with("res://") else _sfx_paths(s)):
		var st: AudioStream = null
		if ResourceLoader.exists(p):
			st = load(p) as AudioStream
		else:
			var b := FileAccess.get_file_as_bytes(p)
			if b.size() > 0 and b.size() <= SOUND_BYTES:
				match p.get_extension().to_lower():
					"ogg":
						st = AudioStreamOggVorbis.load_from_buffer(b)
					"mp3":
						st = AudioStreamMP3.load_from_buffer(b)
					"wav":
						st = AudioStreamWAV.load_from_buffer(b)
		if st != null:
			out.append(st)
		else:
			print("EQUIPMENT: the sound %s couldn't be read (%d MB at most): silent" % [p, SOUND_BYTES / 1048576])
	_snd[s] = out
	return out


## What a file holds, for the join check: itself, or what its import points to (a Godot export has only that).
static func _file_md5(p: String) -> String:
	if FileAccess.file_exists(p):
		return FileAccess.get_md5(p)
	var cf := ConfigFile.new()
	if cf.load(p + ".import") == OK:
		return FileAccess.get_md5(String(cf.get_value("remap", "path", "")))
	return ""


static func _shield(d: Dictionary) -> Dictionary:
	var it := _common(d)
	if it.has("_why"):
		return it
	it["model"] = _res(d.get("model"))
	if it["model"] == "":
		return {"_why": "\"model\" must be a res:// path to a model in the game or the mod"}
	it["albedo"] = _res(d.get("albedo"))
	if it["albedo"] == "":
		return {"_why": "\"albedo\" must be a res:// path to its painted map (a texture) in the game or the mod"}
	var st := String(d.get("style", "plates"))
	if not st in SHIELD_STYLES:
		return {"_why": "\"style\" must be one of %s" % ", ".join(SHIELD_STYLES)}
	it["style"] = st
	it["plates"] = int(_num(d, "plates", 0.0, PLATES_MAX, 7.0)) if st == "plates" else 0
	it["block_lift"] = _num(d, "block_lift", -3.0, 3.0, 0.0)
	it["issued"] = bool(d.get("issued", true))
	it["drag"] = _drag(d)
	return it


## A pauldron rack (list item 32, PauldronRack): its model, its missiles and how they're fired.
static func _rack(d: Dictionary) -> Dictionary:
	var it := _common(d)
	if it.has("_why"):
		return it
	it["model"] = _res(d.get("model"))
	if it["model"] == "":
		return {"_why": "\"model\" must be a res:// path to a model (a scene or a mesh) in the game or the mod"}
	var pr: Array = ProjectileKind.parse(d.get("projectile", {"kind": "missile"}))
	for n: String in pr[1]:
		_note(n)
	var pk: ProjectileKind = pr[0]
	if pk == null or not pk.kind in [ProjectileKind.MISSILE, ProjectileKind.EXPLOSIVE]:
		return {"_why": "\"projectile\" must be a missile (\"kind\": \"missile\") or rockets (\"kind\": \"explosive\")"}
	it["pj"] = pk
	if pk.kind == ProjectileKind.MISSILE:
		_lock(pk, d)
	it["missiles"] = int(_num(d, "missiles", 1.0, 24.0, 4.0))
	it["salvo"] = int(_num(d, "salvo", 1.0, 24.0, 2.0))
	it["gap"] = _num(d, "salvo_gap", 0.05, 2.0, 0.25)
	var mz = _vec(d.get("muzzle", [0, 0, 0]))
	if mz == null:
		_note("\"muzzle\" must be [x, y, z] in metres (each within 50): the model's origin")
		mz = Vector3.ZERO
	it["muzzle"] = mz
	it["issued"] = bool(d.get("issued", true))
	it["drag"] = _drag(d)
	return it


static func rack(id: String) -> Dictionary:
	return item("racks", id)


## A missile launcher's "lock" block (a rack's or a missile gun's file; MissileLock: arm, lock-on and salvo), read once onto its
## missile's kind (ProjectileKind "lock"); none: the defaults. docs/MODDING.md "Missiles: arm, lock-on and salvo".
static func _lock(pk: ProjectileKind, d: Dictionary) -> void:
	var lr: Array = MissileLock.parse(d.get("lock", null))
	for n: String in lr[1]:
		_note(n)
	pk.lock = lr[0]


# --- lookups ---

## The item (its checked values), or {} when there's none by that id.
static func item(cat: String, id: String) -> Dictionary:
	_load()
	return (_items.get(cat, {}) as Dictionary).get(id, {})


static func has(cat: String, id: String) -> bool:
	return not item(cat, id).is_empty()


## THE EQUIPMENT PICKER's tab for an item (list item 87): its "picker", else a gun ONE- or TWO-HANDED by its "two_hand", a
## shield SHIELD, a rack OTHER; "" for one not in the registry.
static func picker_tab(cat: String, id: String) -> String:
	var it := item(cat, id)
	if it.is_empty():
		return ""
	if String(it.get("picker", "")) != "":
		return String(it["picker"])
	match cat:
		"guns":
			return "two_handed" if bool((it.get("points", {}) as Dictionary).get("two_hand", false)) else "one_handed"
		"shields":
			return "shield"
	return "other"


## Every item's id in a category, in the registry's order ("order"; the hangar's picker sorts by name); issued_only: those the hangar offers.
static func ids(cat: String, issued_only := true) -> Array:
	_load()
	var out: Array = []
	for id in _order.get(cat, []):
		if not issued_only or bool(_items[cat][id].get("issued", true)):
			out.append(id)
	return out


## Is it one of ids(cat), without making the list?
static func is_issued(cat: String, id: String) -> bool:
	var it := item(cat, id)
	return not it.is_empty() and bool(it.get("issued", true))


static func gun(id: String) -> Dictionary:
	return item("guns", id)


## A gun's own numbers (_gun_stats), {} for one that gives none: every built-in.
static func gun_stats(id: String) -> Dictionary:
	return item("guns", id).get("stats", {})


static func shield(id: String) -> Dictionary:
	return item("shields", id)


## The modded equipment on this machine, for the join check (Version.wire "eq"): "" with none; else a short hash of every
## modded item's id and text, so two players with the same mods match and a missing or changed one is caught.
static func wire() -> String:
	_load()
	return "" if _hash_text == "" else _hash_text.md5_text().substr(0, 10)


## The modded items by name, for the join refusal's message.
static func modded_names() -> String:
	_load()
	var out: Array = []
	for cat: String in CATEGORIES:
		for id in _order.get(cat, []):
			if not bool(_items[cat][id]["builtin"]):
				out.append(String(_items[cat][id]["name"]))
	return ", ".join(out) if not out.is_empty() else "none"
