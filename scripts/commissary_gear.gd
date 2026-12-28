extends RefCounted
## Field equipment shares the commissary's account balance and ownership list.
## It travels with the pilot and never occupies a slot in the room.
const WEEV := "weev"


static func listing(cat: Dictionary, save: Dictionary) -> Dictionary:
	var item: Dictionary = cat["equipment"][WEEV].duplicate()
	item["id"] = WEEV
	item["tab"] = "EQUIPMENT"
	item["cat"] = "ESCAPE POD"
	item["owned"] = WEEV in save["owned"]
	item["can"] = not item["owned"] and int(save["credits"]) >= int(item["price"])
	item["square"] = true
	return item


static func buy(cat: Dictionary, save: Dictionary, path: String) -> bool:
	var item := listing(cat, save)
	if not item["can"]:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	var updated := save.duplicate()
	updated["credits"] = int(save["credits"]) - int(item["price"])
	updated["owned"] = (save["owned"] as Array) + [WEEV]
	if not f.store_string(JSON.stringify(updated, " ")):
		return false
	save.merge(updated, true)
	return true


## Read once at sortie setup. The practice presets mount directly.
static func owns_weev() -> bool:
	var path := SortiePayout.save_path()
	if not FileAccess.file_exists(path):
		return false
	var save = JSON.parse_string(FileAccess.get_file_as_string(path))
	return save is Dictionary and save.get("owned") is Array and WEEV in save["owned"]
