extends Node
## XINBA'S MOD, BUILT IN: his research tree played through from an empty account, by both ways of buying (his F8 board's ledger,
## Account.gd, and the game's own TSF-NET page, Research.research), in many orders. Nothing may be a dead end, sold twice, sold for
## another price or lost by a reload. Test saves only, headless: tools/xinba_tree.tscn -- --xinba=on. XBTREE PASS / FAIL last.

var fails: Array = []
var ac


func check(ok: bool, what: String) -> bool:
	print("XBTREE %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		fails.append(what)
	return ok


func _ready() -> void:
	await get_tree().process_frame
	check(Pilots.ACCOUNT_FILE != "user://account.json", "a test account")
	if fails.is_empty():
		await _run()
	print("XBTREE %s" % ("PASS" if fails.is_empty() else "FAIL: " + "; ".join(fails)))
	get_tree().quit(0 if fails.is_empty() else 1)


func fresh(rank: String, cls: String, sl := 1000000, ge := 1000000) -> void:
	var f := FileAccess.open(Pilots.ACCOUNT_FILE, FileAccess.WRITE)
	f.store_string(JSON.stringify({"sorties": 0, "unlocks": {}, "research": {"bal": {"xb_sl": sl, "xb_ge": ge}}, "xinba_j8_tree": true}))
	f.close()
	Pilots.account = {}
	Pilots.load_saves()
	role(rank, cls)
	Research.clear()  # (a new start of the game reads the trees again: his rank masks sit on the nodes)
	get_node("/root/Xinba").start()
	await get_tree().process_frame
	await get_tree().process_frame
	ac = get_node("/root/Xinba/XinbaResearch").account


func role(rank: String, cls: String) -> void:
	if not Pilots.has_pilot():
		Pilots.create("TEST PILOT", "TEST", Chibi.default_look())
	Pilots.me["rank"] = rank
	Pilots.me["class"] = cls


func ids() -> Array:  # [section, his key, node id]
	var out: Array = []
	for s: String in ac.tech_ids:
		for k: String in ac.tech_ids[s]:
			out.append([s, k, ac.tech_ids[s][k]])
	return out


func board_buy(r: Array) -> bool:
	return ac.unlock(r[1]) if r[0] == "tsf" else ac.buy_gun(r[1])


## Buys all there is, `how` the way ("board", "page", "mixed"), in a random order. The node ids left.
func buy_all(how: String, rng: RandomNumberGenerator) -> Array:
	var left := ids().filter(func(r): return not Research.researched(r[2]))
	var moved := true
	while moved and not left.is_empty():
		moved = false
		for i in range(left.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var t = left[i]
			left[i] = left[j]
			left[j] = t
		for r: Array in left.duplicate():
			ac.sync_native()  # (his controller does, five times a second)
			var sl := Research.balance("xb_sl")
			var ge := Research.balance("xb_ge")
			var page: bool = how == "page" or (how == "mixed" and rng.randf() < 0.5)
			var could_page := Research.why_not(r[2]) == ""
			var could_board: bool = ac.can_buy(r[1]) if r[0] == "tsf" else (ac.gun_locked(r[1]) and ac.gun_available(r[1]) and sl >= int(ac.gun_defs[r[1]].price))
			if could_page != could_board:
				_differ[r[2]] = "page %s, board %s" % [Research.why_not(r[2]), could_board]
			var ok: bool = Research.research(r[2]) == "" if page else board_buy(r)
			var cost: Dictionary = Research.node(r[2])["cost"]
			var want := [sl - int(cost.get("xb_sl", 0)), ge - int(cost.get("xb_ge", 0))] if ok else [sl, ge]
			if [Research.balance("xb_sl"), Research.balance("xb_ge")] != want:
				_differ[r[2] + " price"] = "%s -> %s, not %s" % [[sl, ge], [Research.balance("xb_sl"), Research.balance("xb_ge")], want]
			if ok:
				moved = true
				left.erase(r)
				if not Research.researched(r[2]):
					_differ[r[2] + " paid"] = "paid for and not researched"
	return left.map(func(r): return r[2])


var _differ := {}


func _run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 80
	await fresh("2ND LT.", "ROOKIE")
	check(ac.native and ac.issue == "", "his ledger is up on an empty account ('%s')" % ac.issue)
	# the two copies of the tree agree
	var bad: Array = []
	for r: Array in ids():
		var n := Research.node(r[2])
		if n.is_empty():
			bad.append("%s: no node" % r[2])
			continue
		var price := int(ac.entries[r[1]][4]) if r[0] == "tsf" else int(ac.gun_defs.get(r[1], {}).get("price", -1))
		var cur := "xb_ge" if r[0] == "tsf" and ac.joint_keys.has(r[1]) else "xb_sl"
		if n["cost"] != {cur: price} and int(n["cost"].get(cur, -1)) != price:
			bad.append("%s: %s, the board %d %s" % [r[2], n["cost"], price, cur])
		if r[1] == "bmpt":
			continue
		var pre: Array = ac.prerequisites(r[1]) if r[0] == "tsf" else ([ac.gun_defs[r[1]].parent] if ac.gun_defs[r[1]].parent != "" else [])
		pre = pre.filter(func(k): return ac.tech_ids[r[0]].has(k)).map(func(k): return ac.tech_ids[r[0]][k])
		pre.sort()
		var req: Array = n["requires"].duplicate()
		req.sort()
		if pre != req:
			bad.append("%s: needs %s, on the board %s" % [r[2], req, pre])
	check(bad.is_empty(), "%d nodes: price and prerequisites the same on the board and in TSF-NET %s" % [ids().size(), bad])
	# rank by rank, one account
	var left := buy_all("board", rng)
	print("XBTREE note  2ND LT. ROOKIE can't have: ", left)
	check(left.all(func(id): return ac.rank_needed(_key(id)) > 0 or id == "xb_tsf_bmpt" or _behind(id)), "a new pilot: only what a rank guards, or what's behind it, is left")
	role("1ST LT.", "ROOKIE")
	left = buy_all("board", rng)
	print("XBTREE note  1ST LT. ROOKIE can't have: ", left)
	role("1ST LT.", "ACE")
	left = buy_all("board", rng)
	check(left.is_empty(), "1ST LT., ACE: everything can be had %s" % [left])
	# many orders, each way
	for how in ["board", "page", "mixed"]:
		var stuck := {}
		for i in 12:
			await fresh("CAPTAIN", "ACE")
			for id in buy_all(how, rng):
				stuck[id] = int(stuck.get(id, 0)) + 1
		check(stuck.is_empty(), "bought by %s, 12 random orders: nothing left over %s" % [how, stuck])
	check(_differ.is_empty(), "the board and TSF-NET offer the same things at the same prices all the way %s" % [_differ])
	# kept by a reload, and open where they're used
	Pilots.load_saves()
	Research.clear()
	get_node("/root/Xinba").start()
	await get_tree().process_frame
	ac = get_node("/root/Xinba/XinbaResearch").account
	bad = ids().filter(func(r): return not Research.researched(r[2]) or (r[0] == "tsf" and (ac.locked(r[1]) or Research.style_locked(r[1]))) or (r[0] != "tsf" and Research.item_locked(r[0], r[1])))
	check(bad.is_empty(), "after a reload all are open in the hangar %s" % [bad])
	# owned ones stay with a pilot of no rank (a new pilot on the same account)
	role("2ND LT.", "ROOKIE")
	ac.sync_native()
	bad = ids().filter(func(r): return Research.state(r[2]) != "done" or not ac.rank_ok(r[1]))
	check(bad.is_empty(), "a new pilot on the account keeps them %s" % [bad])
	# no money: nothing sold, nothing taken
	await fresh("CAPTAIN", "ACE", 0, 0)
	left = buy_all("mixed", rng)
	check(left.size() == ids().size(), "no money: nothing sold")
	# no pilot yet, then a full wallet
	await fresh("CAPTAIN", "ACE", 999990, 999990)
	Research.pay({"xb_sl": 500, "xb_ge": 500})
	ac.sync_native()
	check(Research.balance("xb_sl") == 1000000 and ac.unlock("j9") and Research.balance("xb_sl") == 996750, "a full wallet still buys: %d" % Research.balance("xb_sl"))


func _key(id: String) -> String:
	for r: Array in ids():
		if r[2] == id:
			return r[1]
	return ""


func _behind(id: String) -> bool:
	return Research.node(id)["requires"].any(func(q): return not Research.researched(q))
