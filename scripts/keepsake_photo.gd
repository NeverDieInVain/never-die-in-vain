class_name KeepsakePhoto
extends RefCounted
## The keepsake photo (docs/romance_stage2.md "The cockpit photo slot" / "The keepsake photo"): at
## PROMISED your partner gives you a photo of themselves (LoungeRomance's "gift" come-over scene); it's
## an ACCOUNT unlock ("photo:<char key>", kept across pilots like the wardrobe), and you pick which photo
## rides in your cockpit, and where on the right-hand wall, at the hangar's TSF terminal (COCKPIT PHOTO).
## The cockpit (scripts/cockpit.gd _keepsake_photo) tapes it up opposite Ace's polaroid: a polaroid
## frame, the portrait (their painted portrait, or a generated pilot's PilotPortrait from their look),
## a handwritten caption. Only in the player's own cockpit, never on models or portraits.
##
## Save: account["unlocks"]["photo:<key>"] (Pilots.grant_unlock) and account["photos"]["photo:<key>"] =
## {cid, name, look | portrait, caption, date, from}; the pilot's choice: me["cockpit_photo"] = {id, place}.
## Placeholder art until the commissioned keepsakes land: the portrait in a polaroid frame.

const PREFIX := "photo:"
## Where on the right-hand wall (mirroring Ace's polaroid and the Captain's pinup on the left: Cockpit.ACE_AT).
const PLACES := {
	"wall": {"name": "BY THE SCREEN", "at": Vector3(2.77, 0.45, 0.9), "roll": 4.0},
	"back": {"name": "FURTHER BACK", "at": Vector3(2.775, 0.4, 1.6), "roll": -3.0},
	"high": {"name": "HIGH UP", "at": Vector3(2.77, 1.0, 1.25), "roll": 7.0},
}
const PLACE_ORDER := ["wall", "back", "high"]
const CAPTIONS := ["Come back to me.", "Fly low. Come home.", "Don't you dare crash.", "For when it's bad out there.", "Yours.", "Eyes front, pilot."]


static func key_of(cid: String) -> String:
	return PREFIX + cid.replace(":", "_")


## Give the player cid's photo (the PROMISED keepsake, or the dev gift). Returns its id.
static func grant(cid: String, from := "keepsake") -> String:
	var id := key_of(cid)
	if not Pilots.account.has("photos") or not (Pilots.account["photos"] is Dictionary):
		Pilots.account["photos"] = {}
	var e := {"cid": cid, "name": Romance.name_of(cid), "date": Time.get_date_string_from_system(), "from": from,
		"caption": CAPTIONS[absi(hash(cid + String(Pilots.me.get("id", "")))) % CAPTIONS.size()]}
	if RomanceGen.is_gen(cid):
		e["look"] = (RomanceGen.member(cid).get("look", {}) as Dictionary).duplicate(true)
	else:
		e["portrait"] = String(((CharChat.data().get("characters", {}) as Dictionary).get(cid, {}) as Dictionary).get("sheet", {}).get("portrait", cid))
	Pilots.account["photos"][id] = e
	Pilots.grant_unlock(id, from)  # (saves the account)
	Pilots.save_account()
	LogBatch.out("KEEPSAKE photo %s granted (%s): %s" % [id, from, e["name"]])
	return id


## The class photo (the new intro's evening, the Developer 2026-11-07: "an anime chatgpt one"): one picture for everyone, your own place in
## it a blur, since you moved as the shutter went (any pilot's looks fit). The blur is ON PURPOSE: a planted hint at the causality story
## to come (why you replay when you die, the Developer 2026-11-07); never sharpen it or put a face in. Kept with the account, and in the
## cockpit from the start unless another's already chosen.
const CLASS_ART := "res://assets/intro/scenes/class_photo.png"


static func grant_class_photo() -> String:
	var id := PREFIX + "class"
	if Pilots._testing or IsoIntro.forced():
		return id  # (tests: nothing on anyone's account)
	if not Pilots.account.has("photos") or not (Pilots.account["photos"] is Dictionary):
		Pilots.account["photos"] = {}
	Pilots.account["photos"][id] = {"cid": "class", "name": "The class", "date": Time.get_date_string_from_system(), "from": "intro", "caption": "All eight of us.", "art": CLASS_ART}
	Pilots.grant_unlock(id, "intro")
	Pilots.save_account()
	if chosen().is_empty():
		choose(id, "wall")
	return id


static func owned() -> Array:
	return Pilots.unlocks(PREFIX).filter(func(i): return info(i).size() > 0)


static func info(id: String) -> Dictionary:
	var ps = Pilots.account.get("photos", {})
	return (ps.get(id, {}) as Dictionary) if ps is Dictionary and ps.get(id) is Dictionary else {}


## The portrait for a photo (null if it can't be drawn: a headless run, a missing file).
static func picture(id: String) -> Texture2D:
	var e := info(id)
	if e.has("art"):  # (a picture of its own: the class photo)
		return load(String(e["art"]))
	if e.has("look"):
		return PilotPortrait.texture(e["look"])
	var p := "res://assets/portraits/%s.png" % String(e.get("portrait", ""))
	return load(p) if ResourceLoader.exists(p) else null


## The cockpit choice: {id, place} ({} = none, or a photo no longer owned).
static func chosen() -> Dictionary:
	var c = Pilots.me.get("cockpit_photo", {}) if Pilots.has_pilot() else {}
	if not c is Dictionary or String(c.get("id", "")) == "" or info(String(c["id"])).is_empty():
		return {}
	if not PLACES.has(String(c.get("place", ""))):
		c["place"] = "wall"
	return c


static func choose(id: String, place := "") -> void:
	if not Pilots.has_pilot():
		return
	if id == "":
		Pilots.me.erase("cockpit_photo")
	else:
		var was: Dictionary = Pilots.me.get("cockpit_photo", {}) if Pilots.me.get("cockpit_photo") is Dictionary else {}
		Pilots.me["cockpit_photo"] = {"id": id, "place": place if PLACES.has(place) else String(was.get("place", "wall"))}
	Pilots.save_pilot()
	LogBatch.out("KEEPSAKE cockpit photo: %s" % str(Pilots.me.get("cockpit_photo", "none")))


## Its caption line: "KAGARI · Come back to me."
static func label(id: String) -> String:
	var e := info(id)
	return "%s  ·  \"%s\"" % [String(e.get("name", "?")).to_upper(), String(e.get("caption", ""))]


## The cockpit's photo (cockpit.gd): the polaroid frame, the portrait on it, the caption under it, at
## the chosen place on the right wall, facing into the cockpit (-x). null = no photo chosen.
static func build_3d() -> Node3D:
	var c := chosen()
	if c.is_empty():
		return null
	var id := String(c["id"])
	var pl: Dictionary = PLACES[String(c["place"])]
	var root := Node3D.new()
	root.name = "KeepsakePhoto"
	# (facing -x: the quad's front is +z, turned to -x; rolled a few degrees, taped up crooked)
	root.transform = Transform3D(Basis(Vector3.UP, -PI * 0.5) * Basis(Vector3.BACK, deg_to_rad(float(pl["roll"]))), pl["at"])
	var frame := _quad(Vector2(0.46, 0.56), Color(0.93, 0.91, 0.86), null)
	root.add_child(frame)
	var pic := picture(id)
	var ph := _quad(Vector2(0.4, 0.4), Color.WHITE, pic)
	ph.position = Vector3(0, 0.05, 0.004)
	root.add_child(ph)
	var cap := Label3D.new()
	cap.text = String(info(id).get("caption", ""))
	cap.font_size = 28
	cap.pixel_size = 0.0011
	cap.modulate = Color(0.12, 0.12, 0.2)
	cap.outline_size = 0
	cap.position = Vector3(0, -0.21, 0.006)
	cap.double_sided = false
	root.add_child(cap)
	var tape := _quad(Vector2(0.16, 0.05), Color(0.95, 0.92, 0.75, 0.75), null)
	tape.position = Vector3(0, 0.28, 0.008)
	tape.rotation.z = deg_to_rad(-6.0)
	root.add_child(tape)
	return root


static func _quad(size: Vector2, col: Color, tex: Texture2D) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	if tex != null:
		m.albedo_texture = tex
	if col.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.9
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
