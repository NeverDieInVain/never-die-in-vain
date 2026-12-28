class_name Research
extends RefCounted
## RESEARCH TREES (list item 12, 0.7.10; the Developer 2026-12-20: a research tree in JSON that mods build and extend, with
## currencies of its own, "can the research tree json stuff accomodate accrual of resources / points of varying kinds"). The game
## ships the SYSTEM; its own tree is empty, so every TSF and gun stays open as before and nothing changes without a mod.
##
##   * Trees are data: every res://data/research/*.json (the game's own, empty, and any a mod adds at that path), read in file-name
##     order. A file names its tree ("tree", else its file name); a second file naming the same tree adds to it (a mod extends
##     another's tree), and a currency, earning row or node id it gives again replaces the earlier one (the log says so).
##   * Currencies {id, name, short, icon, start, cap}: ids are global, so any tree's nodes may cost any declared currency.
##     Balances are the ACCOUNT's (Pilots.account["research"]["bal"]): kept across pilots, like the cosmetics. A currency never
##     paid into has its "start".
##   * Earning: "earn" {currency id: row}, paid on each player's own debrief (main_debrief.gd _award_rewards -> debrief()), the
##     way the commissary's credits are (data/sortie_payout.json): a row adds "sortie" + "outcome"[outcome] + "grade"[grade] x
##     "outcome_k"[outcome] + "kill" x every BETA kill + "kills"[class] x that class's kills + "missions"[mission id], rounded
##     down, at most "max" a sortie, the balance at most the currency's cap; "only": [mission ids] pays on those alone. The
##     commissary's credits stay apart.
##   * Nodes {id, name, desc, cost {currency: n}, requires [node ids], unlocks [ids]}: researching one spends its cost and grants
##     the account-wide unlocks (Pilots.grant_unlock) "tech:<node id>" and "tech:<id>" for each of "unlocks".
##   * Content locked by research: an equipment item (data/equipment/*/<id>.json) or a custom TSF (tsf/<id>/tsf.json) may carry
##     "requires_tech": "<node or unlock id>"; a built-in machine is locked by data/tsf_models.json "requires_tech" {style: id}.
##     A locked one isn't offered in the hangar (LoadoutEditor, SettingsRows.tsf_picks) and the player's own livery and machine
##     fall back to the defaults (Pilots.livery, MechModel._style_for). The default gun, shield and machine (NEVER_LOCKED) can't
##     be locked. Other players' machines are never checked: in multiplayer each player has their own research, and a guest's
##     researched gun shows on the host as it is.
##
## Every value is checked here: a bad one is left out with a line in the log (RESEARCH: ...), a bad file skipped, never a crash.
## The TSF-NET page: scripts/research_page.gd. docs/MODDING.md "Research trees"; example: mods_example/example_research.

const DIR := "res://data/research"
const TECH := "tech:"
const ID_OK := "abcdefghijklmnopqrstuvwxyz0123456789_-"
const NAME_MAX := 32
const SHORT_MAX := 4
const DESC_MAX := 240
const NUM_MAX := 1000000.0
const CAP_DEFAULT := 99999
const OUTCOMES := ["victory", "pyrrhic", "withdrawn", "total_loss"]  # (MissionStatus ids)
const GRADES := ["S", "A", "B", "C", "D"]
## A row's "kills" classes -> the key the sortie's tally keeps them under (Game.stats; fort / heavy_laser: Awards.sortie).
const KILL_KEYS := {"tank": "tanks", "warrior": "warriors", "grappler": "grapplers", "destroyer": "destroyers", "laser": "lasers",
	"fort": "fort", "heavy_laser": "heavy_laser", "blade": "blade"}
## What nothing may lock (a hangar must always have a gun, a shield and a machine left to give).
const NEVER_LOCKED := {"guns": "type87v3", "shields": "t92", "tsf": "f4"}
const TSF_MODELS := "res://data/tsf_models.json"

static var trees := {}  # tree id -> {id, name, desc, order, nodes: [node ids, in the files' order]}
static var nodes := {}  # node id -> {id, tree, name, desc, cost {cur: int}, requires [ids], unlocks [ids], broken ""|why}
static var currencies := {}  # currency id -> {id, name, short, icon, start, cap, tree}
static var earn_rows := {}  # currency id -> its checked row
static var _order: Array = []  # tree ids to show (with nodes), by "order" then id
static var _style_tech := {}  # TSF style -> the tech it needs (tsf_models.json, custom TSFs' tsf.json), "" none
static var _icons := {}  # res path -> Texture2D or null
static var _loaded := false
static var _from := {}  # "node <id>" / "earn <currency>" -> the file it's in (_finish's lines name it)
static var _at := ""  # the file being read (for _note)


# --- loading ---

static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	load_dir(DIR)
	var xb := XinbaContent.dir("data/research")  # (XINBA'S MOD, BUILT IN)
	if xb != "":
		load_dir(xb)


## Reads every tree file in `dir` (DIR at first use; the tests may add another). Returns how many files it took.
static func load_dir(dir: String) -> int:
	_loaded = true
	var files := Array(DirAccess.get_files_at(dir))
	files.sort()
	var n := 0
	for f: String in files:
		if f.get_extension().to_lower() == "json" and load_file(dir.path_join(f)):
			n += 1
	_finish()
	return n


static func load_file(path: String) -> bool:
	_at = path.get_file()
	var d = Mods.read_json(path) if FileAccess.file_exists(path) else null
	if not d is Dictionary:
		_note("skipped: not a JSON object")
		return false
	var tid := _id(d.get("tree", path.get_file().get_basename()))
	if tid == "":
		_note("skipped: \"tree\" (or the file name) must be 1-40 of a-z, 0-9, - and _")
		return false
	if not trees.has(tid):
		trees[tid] = {"id": tid, "name": tid.to_upper(), "desc": "", "order": 100.0, "nodes": []}
	var t: Dictionary = trees[tid]
	var nm := _text(d.get("name", ""), NAME_MAX).to_upper()
	if nm != "":
		t["name"] = nm
	if d.has("desc"):
		t["desc"] = _text(d["desc"], DESC_MAX)
	if d.has("order"):
		t["order"] = _num(d["order"], -1000.0, 1000.0, 100.0, "order")
	var cs = d.get("currencies", [])
	if cs is Array:
		for c in cs:
			_currency(c, tid)
	else:
		_note("\"currencies\" must be a list: left out")
	var er = d.get("earn", {})
	if er is Dictionary:
		for cid in er:
			var row := _row(er[cid])
			var id := _id(cid)
			if id == "" or row.is_empty():
				_note("earn \"%s\": left out (an id of a-z, 0-9, - and _, and an object)" % cid)
				continue
			if earn_rows.has(id):
				print("RESEARCH: %s: earn \"%s\": replaces the row read before" % [_at, id])  # (a mod may mean to: no problem of its)
			earn_rows[id] = row
			_from["earn " + id] = _at
	else:
		_note("\"earn\" must be an object: left out")
	var ns = d.get("nodes", [])
	if ns is Array:
		for nd in ns:
			_node(nd, tid)
	else:
		_note("\"nodes\" must be a list: left out")
	return true


static func _currency(c, tid: String) -> void:
	if not c is Dictionary:
		_note("a currency must be an object: left out")
		return
	var id := _id(c.get("id", ""))
	if id == "":
		_note("a currency's \"id\" must be 1-40 of a-z, 0-9, - and _: left out")
		return
	var cur := {"id": id, "tree": tid}
	cur["name"] = _text(c.get("name", id), NAME_MAX).to_upper()
	cur["short"] = _text(c.get("short", id), SHORT_MAX).to_upper()
	cur["icon"] = ""
	var ic := String(c.get("icon", "")) if c.get("icon", "") is String else ""
	if ic != "":
		if ic.begins_with("res://") and not ".." in ic and (ResourceLoader.exists(ic) or FileAccess.file_exists(ic)):
			cur["icon"] = ic
		else:
			_note("currency %s: \"icon\" must be a res:// picture in the game or the mod: left out" % id)
	cur["start"] = int(_num(c.get("start", 0), 0.0, NUM_MAX, 0.0, "start"))
	cur["cap"] = int(_num(c.get("cap", CAP_DEFAULT), 1.0, NUM_MAX, float(CAP_DEFAULT), "cap"))
	cur["start"] = mini(int(cur["start"]), int(cur["cap"]))
	if currencies.has(id):
		print("RESEARCH: %s: currency %s: replaces the one read before (tree %s)" % [_at, id, currencies[id]["tree"]])
	currencies[id] = cur


static func _row(r) -> Dictionary:
	if not r is Dictionary:
		return {}
	var row := {"sortie": _num(r.get("sortie", 0), 0.0, NUM_MAX, 0.0, "sortie"), "kill": _num(r.get("kill", 0), 0.0, NUM_MAX, 0.0, "kill"),
		"max": int(_num(r.get("max", 0), 0.0, NUM_MAX, 0.0, "max"))}
	row["outcome"] = _table(r.get("outcome", {}), OUTCOMES, "outcome")
	row["outcome_k"] = _table(r.get("outcome_k", {}), OUTCOMES, "outcome_k")
	row["grade"] = _table(r.get("grade", {}), GRADES, "grade")
	row["kills"] = _table(r.get("kills", {}), KILL_KEYS.keys(), "kills")
	var ms := {}
	var mv = r.get("missions", {})
	if mv is Dictionary:
		for k in mv:
			var id := String(k).strip_edges()
			if id != "":
				ms[id] = _num(mv[k], 0.0, NUM_MAX, 0.0, "missions")
	row["missions"] = ms
	var only: Array = []
	var ov = r.get("only", [])
	if ov is Array:
		for k in ov:
			if String(k).strip_edges() != "":
				only.append(String(k).strip_edges())
	row["only"] = only
	return row


static func _table(v, keys: Array, what: String) -> Dictionary:
	var out := {}
	if not v is Dictionary:
		_note("\"%s\" must be an object: left out" % what)
		return out
	for k in v:
		var key := String(k).strip_edges().to_upper() if what == "grade" else String(k).strip_edges().to_lower()
		if not key in keys:
			_note("\"%s\": \"%s\" isn't one of %s: left out" % [what, k, ", ".join(keys)])
			continue
		out[key] = _num(v[k], 0.0, NUM_MAX, 0.0, what)
	return out


static func _node(nd, tid: String) -> void:
	if not nd is Dictionary:
		_note("a node must be an object: left out")
		return
	var id := _id(nd.get("id", ""))
	if id == "":
		_note("a node's \"id\" must be 1-40 of a-z, 0-9, - and _: left out")
		return
	var n := {"id": id, "tree": tid, "name": _text(nd.get("name", id), NAME_MAX).to_upper(), "desc": _text(nd.get("desc", ""), DESC_MAX)}
	var cost := {}
	var cv = nd.get("cost", {})
	if cv is Dictionary:
		for k in cv:
			var c := _id(k)
			var v := int(_num(cv[k], 0.0, NUM_MAX, 0.0, "cost"))
			if c != "" and v > 0:
				cost[c] = v
	else:
		_note("node %s: \"cost\" must be an object: free" % id)
	n["cost"] = cost
	for key: String in ["requires", "unlocks"]:
		var out: Array = []
		var lv = nd.get(key, [])
		if lv is String:
			lv = [lv]
		if lv is Array:
			for x in lv:
				var xid := _id(x)
				if xid != "" and not xid in out:
					out.append(xid)
				elif xid == "":
					_note("node %s: \"%s\" holds \"%s\", not an id: left out" % [id, key, x])
		n[key] = out
	if nodes.has(id):
		print("RESEARCH: %s: node %s: replaces the one read before (tree %s)" % [_at, id, nodes[id]["tree"]])
		(trees[String(nodes[id]["tree"])]["nodes"] as Array).erase(id)
	nodes[id] = n
	_from["node " + id] = _at
	(trees[tid]["nodes"] as Array).append(id)


## After every file: a node costing an unknown currency or needing an unknown node can never be researched (shown, marked);
## earning rows for no currency are dropped; the trees with nodes are the ones shown.
static func _finish() -> void:
	_at = "trees"
	for id in nodes:
		var n: Dictionary = nodes[id]
		n["broken"] = ""
		for c in n["cost"]:
			if not currencies.has(c):
				n["broken"] = "costs \"%s\", which no tree declares" % c
		for r in n["requires"]:
			if not nodes.has(r):
				n["broken"] = "needs node \"%s\", which no tree has" % r
		if n["broken"] != "":
			_at = _from.get("node " + String(id), "trees")
			_note("node %s can't be researched: it %s" % [id, n["broken"]])
	for c in earn_rows.keys():
		if not currencies.has(c):
			_at = _from.get("earn " + String(c), "trees")
			_note("earn \"%s\": no tree declares that currency: left out" % c)
			earn_rows.erase(c)
	var rows: Array = []
	for tid in trees:
		if not (trees[tid]["nodes"] as Array).is_empty():
			rows.append([float(trees[tid]["order"]), String(tid)])
	rows.sort()
	_order = rows.map(func(r): return r[1])
	_style_tech = {}
	if not _order.is_empty() or not currencies.is_empty():
		LogBatch.out("RESEARCH: %d tree(s) %s, %d node(s), currencies %s" % [_order.size(), ", ".join(_order), nodes.size(), ", ".join(currencies.keys())])


## Forget everything read (the tests: a second load_dir starts afresh).
static func clear() -> void:
	trees = {}
	nodes = {}
	currencies = {}
	earn_rows = {}
	_order = []
	_style_tech = {}
	_from = {}
	_loaded = false


static func _note(s: String) -> void:
	print("RESEARCH: %s: %s" % [_at, s])
	if Mods != null and _at.get_extension() != "":
		Mods.problem_in("data/research/" + _at, s)


static func _id(v) -> String:
	if not (v is String or v is StringName):
		return ""
	var s := String(v).strip_edges().to_lower()
	if s.is_empty() or s.length() > 40:
		return ""
	for ch in s:
		if not ch in ID_OK:
			return ""
	return s


static func _text(v, most: int) -> String:
	return String(v).strip_edges().substr(0, most) if v is String else ""


static func _num(v, lo: float, hi: float, dflt: float, what: String) -> float:
	if not (v is float or v is int) or not is_finite(float(v)):
		_note("\"%s\" must be a number: %s" % [what, dflt])
		return dflt
	var n := clampf(float(v), lo, hi)
	if n != float(v):
		_note("\"%s\" %s -> %s (%s to %s)" % [what, v, n, lo, hi])
	return n


# --- reading the trees ---

## The trees to show (those with nodes), in order. Empty: no research in this game (no mod adds any): no RESEARCH page.
static func tree_ids() -> Array:
	_ensure()
	return _order


static func has_trees() -> bool:
	return not tree_ids().is_empty()


static func tree(tid: String) -> Dictionary:
	_ensure()
	return trees.get(tid, {})


static func node(id: String) -> Dictionary:
	_ensure()
	return nodes.get(id, {})


static func currency(id: String) -> Dictionary:
	_ensure()
	return currencies.get(id, {})


## The currencies a tree's nodes spend or it declares, in declaration order (the page's balances, the debrief's line).
static func tree_currencies(tid: String) -> Array:
	_ensure()
	var out: Array = []
	for c in currencies:
		if String(currencies[c]["tree"]) == tid:
			out.append(c)
	for nid in tree(tid).get("nodes", []):
		for c in nodes[nid]["cost"]:
			if currencies.has(c) and not c in out:
				out.append(c)
	return out


## A tree's nodes with their depth (0: needs nothing; 1 + the deepest it needs), in an order where each comes after what it
## needs: [[node id, depth]].
static func layout(tid: String) -> Array:
	var depth := {}
	var ids: Array = tree(tid).get("nodes", [])
	for _pass in ids.size() + 1:
		var moved := false
		for id in ids:
			var dd := 0
			for r in nodes[id]["requires"]:
				dd = maxi(dd, int(depth.get(r, -1)) + 1)
			if int(depth.get(id, -1)) != dd:
				depth[id] = mini(dd, 16)  # (a ring of requires: stops growing)
				moved = true
		if not moved:
			break
	var rows: Array = []
	for i in ids.size():
		rows.append([int(depth.get(ids[i], 0)), i, ids[i]])
	rows.sort()
	return rows.map(func(r): return [r[2], r[0]])


# --- the account: balances and what's researched ---

static func _bal() -> Dictionary:
	var r = Pilots.account.get("research", {})
	return r.get("bal", {}) if r is Dictionary and r.get("bal", {}) is Dictionary else {}


## This account's balance of a currency (its "start" until it's first paid into or spent).
static func balance(cid: String) -> int:
	var c := currency(cid)
	if c.is_empty():
		return 0
	var b := _bal()
	return mini(int(b[cid]) if b.has(cid) else int(c["start"]), int(c["cap"]))


static func _set_bal(cid: String, v: int) -> void:
	var r = Pilots.account.get("research", {})
	if not r is Dictionary:
		r = {}
	if not r.has("bal") or not r["bal"] is Dictionary:
		r["bal"] = {}
	r["bal"][cid] = v
	Pilots.account["research"] = r


## Is this tech open on this account? A node id or one of a node's "unlocks" ("" = needs nothing).
static func is_open(tech: String) -> bool:
	return tech == "" or Pilots.has_unlock(TECH + tech)


static func researched(id: String) -> bool:
	return Pilots.has_unlock(TECH + id)


## "done" researched, "open" every node it needs is researched, "locked" not yet, "broken" never (an unknown currency or node).
static func state(id: String) -> String:
	var n := node(id)
	if n.is_empty() or String(n.get("broken", "")) != "":
		return "broken"
	if researched(id):
		return "done"
	for r in n["requires"]:
		if not researched(r):
			return "locked"
	return "open"


## "" when it can be researched now; else why not (shown on the page).
static func why_not(id: String) -> String:
	match state(id):
		"done":
			return "RESEARCHED"
		"broken":
			return "UNAVAILABLE"
		"locked":
			var need: Array = []
			for r in node(id)["requires"]:
				if not researched(r):
					need.append(String(node(r).get("name", r)))
			return "NEEDS " + ", ".join(need)
	for c in node(id)["cost"]:
		if balance(c) < int(node(id)["cost"][c]):
			return "NOT ENOUGH " + String(currency(c)["short"])
	return ""


## Research it: spends its cost, grants "tech:<id>" and its unlocks. "" done, else why not (why_not).
static func research(id: String) -> String:
	var why := why_not(id)
	if why != "":
		return why
	var n := node(id)
	for c in n["cost"]:
		_set_bal(c, balance(c) - int(n["cost"][c]))
	var from := "research:" + String(n["tree"])
	Pilots.grant_unlock(TECH + id, from)  # (saves the account: the balances with it)
	for u in n["unlocks"]:
		Pilots.grant_unlock(TECH + String(u), from)
	Pilots.save_account()
	LogBatch.out("RESEARCH %s (%s): researched, cost %s, unlocks %s" % [id, n["tree"], JSON.stringify(n["cost"]), ", ".join(n["unlocks"])])
	return ""


## Its cost as the page shows it: "20 CD  4 SP" ("FREE" with none).
static func cost_text(id: String) -> String:
	var parts: Array = []
	var cost: Dictionary = node(id).get("cost", {})
	for c in cost:
		parts.append("%d %s" % [int(cost[c]), String(currency(c).get("short", c.to_upper()))])
	return "  ".join(parts) if not parts.is_empty() else "FREE"


## A currency's picture (its "icon": an imported texture, or a plain PNG / JPEG / WebP in the mod), null with none.
static func icon(cid: String) -> Texture2D:
	var p := String(currency(cid).get("icon", ""))
	if p == "":
		return null
	if not _icons.has(p):
		var tex: Texture2D = null
		if ResourceLoader.exists(p):
			tex = load(p) as Texture2D
		if tex == null:
			var img := Image.load_from_file(p)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
		_icons[p] = tex
	return _icons[p]


# --- earning ---

## One row's pay for a sortie (pure). ctx: {mission, outcome (a MissionStatus id), grade (S..D or ""), kills (every BETA),
## k {class: kills}: KILL_KEYS' classes}.
static func row_pay(row: Dictionary, ctx: Dictionary) -> int:
	var mid := String(ctx.get("mission", ""))
	if not (row.get("only", []) as Array).is_empty() and not mid in row["only"]:
		return 0
	var oc := String(ctx.get("outcome", ""))
	var v := float(row.get("sortie", 0.0)) + float((row.get("outcome", {}) as Dictionary).get(oc, 0.0))
	var gr := String(ctx.get("grade", ""))
	if gr != "":
		v += float((row.get("grade", {}) as Dictionary).get(gr, 0.0)) * float((row.get("outcome_k", {}) as Dictionary).get(oc, 1.0))
	v += float(row.get("kill", 0.0)) * float(ctx.get("kills", 0))
	var ks: Dictionary = ctx.get("k", {})
	for cls in row.get("kills", {}):
		v += float(row["kills"][cls]) * float(ks.get(cls, 0))
	v += float((row.get("missions", {}) as Dictionary).get(mid, 0.0))
	var n := int(floor(v + 0.0001))
	if int(row.get("max", 0)) > 0:
		n = mini(n, int(row["max"]))
	return maxi(n, 0)


## What a sortie earns: {currency id: n}, every currency with a row (0s included).
static func earnings(ctx: Dictionary) -> Dictionary:
	_ensure()
	var out := {}
	for c in earn_rows:
		out[c] = row_pay(earn_rows[c], ctx)
	return out


## Pays it in (each balance at most its cap) and saves the account. Returns what each balance actually rose by.
static func pay(earned: Dictionary) -> Dictionary:
	var added := {}
	for c in earned:
		if currency(c).is_empty():
			continue
		var b := balance(c)
		var nb := mini(b + maxi(int(earned[c]), 0), int(currency(c)["cap"]))
		added[c] = nb - b
		if nb != b or not _bal().has(c):
			_set_bal(c, nb)
	if not added.is_empty():
		Pilots.save_account()
	return added


## The debrief's lines: one a tree that pays, "R&D: +22 CD  +0 SP" (earned, before the cap: the line says what the sortie
## was worth; a full balance says FULL). Empty when nothing has a row.
static func lines(earned: Dictionary) -> Array:
	var out: Array = []
	for tid in tree_ids():
		var parts: Array = []
		var any := false
		for c in tree_currencies(tid):
			if not earned.has(c) or _home_tree(c) != tid:
				continue
			var cur := currency(c)
			parts.append("+%d %s%s" % [int(earned[c]), cur["short"], " (FULL)" if balance(c) >= int(cur["cap"]) and int(earned[c]) > 0 else ""])
			any = any or int(earned[c]) > 0
		if any:
			out.append("%s:  %s" % [String(tree(tid)["name"]), "  ".join(parts)])
	return out


## The tree whose debrief line shows a currency (once, however many trees spend it): the one declaring it, or if that one has
## no nodes, the first shown tree that spends it.
static func _home_tree(cid: String) -> String:
	var t := String(currency(cid).get("tree", ""))
	if t in tree_ids():
		return t
	for tid in tree_ids():
		if cid in tree_currencies(tid):
			return String(tid)
	return ""


## The sortie's facts on this machine's debrief (main.gd), for earnings().
static func context(main) -> Dictionary:
	var st: Dictionary = Game.stats.get(Net.my_slot, {})
	var k := {}
	for cls: String in KILL_KEYS:
		var key: String = KILL_KEYS[cls]
		k[cls] = int(Awards.sortie.get(key, 0)) if cls in ["fort", "heavy_laser"] else int(st.get(key, 0))
	var kills := int(st.get("kills", 0))
	for row in main.hud.results:
		if int(row[0]) == Net.my_slot:
			kills = int(row[3])
	return {"mission": String(main._story_id()), "outcome": String(main.hud.grade.get("id", "")),
		"grade": String(main.sortie_final.get("grade", main.mission_data.get("sortie_tier", ""))), "kills": kills, "k": k}


## THE DEBRIEF (main_debrief.gd _award_rewards, after the commissary's payout): this machine's player's own research points,
## paid into the account and shown under the payout. Nothing without a tree that earns.
static func debrief(main) -> void:
	_ensure()
	if earn_rows.is_empty() or Pilots.is_stand_in():
		return
	var ctx := context(main)
	var earned := earnings(ctx)
	var added := pay(earned)
	for ln in lines(earned):
		main.hud.debrief_lines.append([ln, Color(0.62, 0.85, 1.0)])
	LogBatch.out("RESEARCH PAY %s [%s %s, %d kills %s]: %s (paid in %s)" % [ctx["mission"], ctx["outcome"], ctx["grade"], int(ctx["kills"]),
		JSON.stringify(ctx["k"]), JSON.stringify(earned), JSON.stringify(added)])


# --- content locked by research ---

## Is this equipment item (guns / shields, by id) locked for this player? (Never the default gun or shield.)
static func item_locked(cat: String, id: String) -> bool:
	if String(NEVER_LOCKED.get(cat, "")) == id:
		return false
	var t := String(Equipment.item(cat, id).get("requires_tech", ""))
	return t != "" and not is_open(t)


## Is this machine (a built-in style or a custom TSF's id) locked for this player? (Never the Gekishin.)
static func style_locked(st: String) -> bool:
	if st == String(NEVER_LOCKED["tsf"]) or st == "":
		return false
	var t := style_tech(st)
	return t != "" and not is_open(t)


## The tech a machine needs ("" none): a custom TSF's tsf.json "requires_tech", else data/tsf_models.json's "requires_tech" map.
static func style_tech(st: String) -> String:
	_ensure()
	if not _style_tech.has(st):
		var t := ""
		var p := XinbaContent.file("res://tsf/%s/tsf.json" % st)
		if TsfCustom.has(st) and FileAccess.file_exists(p):
			var d = JSON.parse_string(FileAccess.get_file_as_string(p))
			if d is Dictionary:
				t = _id(d.get("requires_tech", ""))
		else:
			if not _style_tech.has("_map"):
				var m := {}
				var d = Mods.read_json(TSF_MODELS) if FileAccess.file_exists(TSF_MODELS) else null
				var rq = d.get("requires_tech", {}) if d is Dictionary else {}
				if rq is Dictionary:
					for k in rq:
						m[String(k)] = _id(rq[k])
				_style_tech["_map"] = m
			t = String((_style_tech["_map"] as Dictionary).get(st, ""))
		_style_tech[st] = t
	return String(_style_tech[st])


## `ids` without the items locked for this player (the hangar's hand picks).
static func open_items(cat: String, ids: Array) -> Array:
	return ids.filter(func(id): return not item_locked(cat, String(id)))


## `styles` without the machines locked for this player (the hangar's and the settings' machine picks).
static func open_styles(styles: Array) -> Array:
	return styles.filter(func(st): return not style_locked(String(st)))


## The player's own livery with anything locked swapped for the default (Pilots.livery): a code pasted in, a save from before a
## research mod, a tree changed under it.
static func refit(liv: Dictionary) -> Dictionary:
	if item_locked("guns", String(liv.get("rifle", ""))):
		liv["rifle"] = NEVER_LOCKED["guns"]
	if liv.has("rifle_l") and item_locked("guns", String(liv["rifle_l"])):
		liv["rifle_l"] = NEVER_LOCKED["guns"]  # (the left hand's own gun too: list item 40)
		if liv["rifle_l"] == liv["rifle"]:
			liv.erase("rifle_l")
	if item_locked("shields", String(liv.get("shield_kind", ""))):
		liv["shield_kind"] = NEVER_LOCKED["shields"]
	if liv.has("rack") and item_locked("racks", String(liv["rack"])):
		liv.erase("rack")  # (a mod's pauldron racks: none, list item 32)
	if liv.get("pylon_guns") is Array and (liv["pylon_guns"] as Array).size() == 2:
		var pg: Array = (liv["pylon_guns"] as Array).duplicate()
		for i in 2:
			if String(pg[i]) != "" and item_locked("guns", String(pg[i])):
				pg[i] = ""  # (a locked gun on a pylon: the 87-P, list item 6)
		liv["pylon_guns"] = pg
	return liv
