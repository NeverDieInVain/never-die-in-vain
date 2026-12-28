class_name CockpitPinup
extends RefCounted
## The cockpit's PINUP (the Developer 2026-10-24: "do posters for Tachibana and Yashiro like you did for
## Kurenai as unlockables for the TSF and bedroom"). The FRONTLINE glamour-magazine covers that hang on the
## cockpit's left wall beside Ace's polaroid (cockpit.gd _ace_photo, the slot itself never moves): the
## Captain's SUMMER ISSUE, 1st Lt. Tachibana's FIREFLY ISSUE (an older issue, from before Hotaru Flight),
## 1st Lt. Yashiro's AUTUMN ISSUE and her SEASIDE ISSUE (2026-11-02). Only in the player's own cockpit: nothing is synced.
##
## Owning one: the Captain's is everyone's (it has hung there since 2026-10-20, so current players see no
## change). The others are COMMISSARY posters (data/bedroom_catalog.json "posters": pinup_<id>, the entry's
## "cockpit" key names the cover): buying one for your bedroom (user://bedroom.json "owned") lets you hang
## it in the cockpit too. An account unlock "pinup:<id>" (Pilots.grant_unlock: a future reward) counts as
## well. Both outlive pilots.
## Choosing: the hangar's TSF terminal, COCKPIT PINUP (lounge.gd _tsf_panel). Saved account-wide like the
## wardrobe: Pilots.account["cockpit_pinup"] = "" (none) | "kurenai" | "tachibana" | "yashiro" | "yashiro_seaside"; missing =
## "kurenai". A cover no longer owned falls back to the Captain's.
## Tests / captures: --pinup=<none|kurenai|tachibana|yashiro|yashiro_seaside> overrides the choice for a run (nothing saved).

const ORDER := ["kurenai", "tachibana", "yashiro", "yashiro_seaside"]
const DEFAULT := "kurenai"
const NAMES := {"": "NONE", "kurenai": "KURENAI", "tachibana": "TACHIBANA", "yashiro": "YASHIRO", "yashiro_seaside": "YASHIRO SEASIDE"}
const ISSUES := {"kurenai": "SUMMER ISSUE", "tachibana": "FIREFLY ISSUE", "yashiro": "AUTUMN ISSUE", "yashiro_seaside": "SEASIDE ISSUE"}
const UNLOCK_PREFIX := "pinup:"
const BEDROOM_SAVE := "user://bedroom.json"


## The cover's texture for the cockpit wall (640 x 960, 2:3).
static func texture_path(id: String) -> String:
	return "res://assets/cockpit/%s_pinup.png" % id


## The Pilots autoload, looked up (the cockpit is also built in tool scenes without autoloads).
static func _p():
	var ml := Engine.get_main_loop()
	return (ml as SceneTree).root.get_node_or_null("Pilots") if ml is SceneTree else null


static func owned(id: String) -> bool:
	if id == DEFAULT:
		return true
	if not ORDER.has(id):
		return false
	var p = _p()
	if p != null and p.has_unlock(UNLOCK_PREFIX + id):
		return true
	if FileAccess.file_exists(BEDROOM_SAVE):
		var j = JSON.parse_string(FileAccess.get_file_as_string(BEDROOM_SAVE))
		if j is Dictionary and j.get("owned") is Array:
			return (j["owned"] as Array).has("pinup_" + id)
	return false


## The covers you can hang: "" (none) first, then those owned, in ORDER.
static func available() -> Array:
	var out: Array = [""]
	for id in ORDER:
		if owned(id):
			out.append(id)
	return out


## What hangs in the cockpit now ("" = nothing).
static func chosen() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pinup="):
			var v := a.get_slice("=", 1)
			return "" if v == "none" else (v if ORDER.has(v) else DEFAULT)
	var p = _p()
	if p == null:
		return DEFAULT
	var c = p.account.get("cockpit_pinup", DEFAULT)
	var id := String(c) if c is String else DEFAULT
	if id != "" and not owned(id):
		return DEFAULT
	return id


static func choose(id: String) -> void:
	var p = _p()
	if p == null or (id != "" and not owned(id)):
		return
	p.account["cockpit_pinup"] = id
	p.save_account()
	LogBatch.out("PINUP cockpit: %s" % (id if id != "" else "none"))
