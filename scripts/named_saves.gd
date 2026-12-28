extends RefCounted
## What a player names and keeps on the account, so it outlives the pilot: account[key] = [{"name": String, field: ...}, ...],
## oldest first. The hangar's MY LIVERIES (SavedLiveries) and MY PALETTES (SavedPalettes).

const NAME_MAX := 20


static func all(key: String, field: String) -> Array:
	var a = Pilots.account.get(key, [])
	return (a as Array).filter(func(e): return e is Dictionary and e.get(field) != null and String(e.get("name", "")) != "") if a is Array else []


static func clean_name(t: String) -> String:
	return t.strip_edges().strip_escapes().to_upper().left(NAME_MAX).strip_edges()


static func index_of(key: String, field: String, nm: String) -> int:
	var a := all(key, field)
	for i in a.size():
		if String(a[i]["name"]) == nm:
			return i
	return -1


## A name for one saved without: the first <stem> <n> not taken.
static func free_name(key: String, field: String, stem: String) -> String:
	var n := 1
	while index_of(key, field, "%s %d" % [stem, n]) >= 0:
		n += 1
	return "%s %d" % [stem, n]


## Kept under nm, over the one of that name if there is one. False: no room for another.
static func keep(key: String, field: String, nm: String, what, most: int) -> bool:
	var a := all(key, field)
	var i := index_of(key, field, nm)
	if nm == "" or (i < 0 and a.size() >= most):
		return false
	var e := {"name": nm, field: what}
	if i >= 0:
		a[i] = e
	else:
		a.append(e)
	Pilots.account[key] = a
	Pilots.save_account()
	return true


static func remove(key: String, field: String, nm: String) -> void:
	Pilots.account[key] = all(key, field).filter(func(e): return String(e["name"]) != nm)
	Pilots.save_account()
