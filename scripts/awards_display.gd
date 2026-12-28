class_name AwardsDisplay
extends Node
## THE UNIFORM DISPLAY (the Developer 2026-11-04: "all the medals get stacked and layered, viewable from your room as a
## display item"; scripts/awards.gd, data/awards.json): your dress tunic in a glass-fronted case on the west wall of
## your quarters (past the wardrobe, by the corner), wearing what your pilot has earned:
##   * the RIBBON RACK above the left breast pocket: one bar per ribbon (a chain's highest tier, its star device showing
##     the tier), in order of precedence: the seniormost top row, from the wearer's right; the top row is the short one,
##     centred, as real racks are built;
##   * the BADGES pinned on the left breast pocket, under the rack;
##   * the COMMENDATIONS' medals over the right breast pocket.
## The case is GPT art (assets/iso/awards/uniform_case.png, the warm 90s anime room style); the ribbons, badges and medals
## are drawn from the data onto it (flat striped bars: Awards.ribbon_image / badge_image) into one texture, rebuilt only
## when the record changes. E at it: the close-up panel, every award with its name, what it was for, the sortie and
## the date; over them the pilot's PHOTO and whether they've ever died (_record). Lobby hooks: chibi_lobby.gd makes it (_make_sortie) and opens it (_use "uniform").

const CASE := "res://assets/iso/awards/uniform_case.png"
const AT := Vector3(0.02, 1.38, 5.3)  # the bedroom's own metres: on the west wall, past the wardrobe, by the corner
const H := 0.96  # m: the case's height on the wall
# Where things go on the case image (its own pixels, 900 x 1379):
const RACK_X := 603.0  # the left breast pocket's centre (the viewer's right)
const RACK_BOTTOM := 484.0  # just above its flap
const RACK_W := 198.0
const BADGE_Y := 556.0  # on the pocket, under the flap
const MEDAL_X := 305.0  # the right breast pocket's centre (the viewer's left)
const MEDAL_TOP := 392.0

# The photo in the close-up (the Developer 2026-12-16: "a little picture / portrait of the pilot to show who they are ... whether
# they have never died, or have been causality reset - maybe their picture is very blurry if thats the case"): sharp for a
# pilot who has never died; smeared sideways, as the player is in the class photo (KeepsakePhoto), for one who has died
# and was back alive (Causality.times), a little more each time up to SMEAR_N.
const PHOTO := 132.0
const SMEAR := Vector2(0.15, 0.24)  # how far it's smeared each way, of its width: the first time, and from SMEAR_N on
const SMEAR_N := 5
const SMEAR_SHADER := """
shader_type canvas_item;
uniform float reach = 0.15;
void fragment() {
	vec3 sum = vec3(0.0);
	float total = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -24; x <= 24; x++) {
			float k = (float(x) + float(y) / 3.0) / 24.0;  // (the three rows a third of a step apart: no comb of fine stripes)
			float w = exp(-2.5 * k * k) * (y == 0 ? 1.0 : 0.6);
			sum += texture(TEXTURE, clamp(UV + vec2(k * reach, float(y) * 0.016), vec2(0.004), vec2(0.996))).rgb * w;
			total += w;
		}
	}
	COLOR = vec4(sum / total, 1.0);
}
"""

var L  # the iso base (scripts/chibi_lobby.gd)
var _mi: MeshInstance3D
var _room := 0
var _key := ""
var _tex: ImageTexture
var _t := 0.0
var _use := []  # its entry in L._uses


func _init(lobby) -> void:
	L = lobby
	name = "AwardsDisplay"


func _ready() -> void:
	if Awards.test_on():
		_test.call_deferred()
	elif "--uniform-test" in OS.get_cmdline_user_args():
		_record_test.call_deferred()


## --awards-test (home from Awards.test_tick's mission): the ceremony's beats shot as they come, then a room claimed
## for the test pilot, the uniform on its wall shot, its close-up shot; quits.
func _test() -> void:
	var t: SceneTree = L.get_tree()
	var dir := Awards.test_dir()
	var shot := func(n: String):
		await RenderingServer.frame_post_draw
		if dir != "":
			L.get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, n])
		LogBatch.out("AWARDS TEST shot %s" % n)
	var cer: Node = null
	for i in 60:
		await t.create_timer(0.25).timeout
		cer = L.get_node_or_null("AwardsCeremony")
		if cer != null:
			break
	LogBatch.out("AWARDS TEST ceremony %s" % ("running" if cer != null else "NOT FOUND"))
	var seen := {}
	L._zoom_user = 4.0
	while is_instance_valid(cer) and String(cer.stage) != "done":
		var st := String(cer.stage)
		if st in ["cite", "card", "salute", "barks"] and not seen.has(st):
			seen[st] = true
			await t.create_timer(1.6 if st == "cite" else 0.8).timeout
			await shot.call("ceremony_" + st)
		await t.process_frame
	Pilots.server["rooms"]["1"] = {"pilot": String(Pilots.me.get("name", "")), "id": String(Pilots.me.get("id", "")), "state": "claimed"}
	L.quarters.refresh()
	_t = 0.0
	await t.create_timer(1.5).timeout
	var ir: IsoRoom = L.quarters.bedrooms[1]
	L.her.position = ir.position + Vector3(0.95, 0, 5.3)
	L.her.rotation.y = PI * 0.5
	L._zoom_user = 2.6
	await t.create_timer(2.0).timeout
	await shot.call("uniform_room")
	L._zoom_user = 2.1
	await t.create_timer(1.5).timeout
	await shot.call("uniform_room_close")
	open()
	await t.create_timer(0.8).timeout
	await shot.call("uniform_closeup")
	if dir != "":
		compose(Pilots.me).save_png("%s/uniform_texture.png" % dir)
	t.quit()


## --uniform-test (the lobby's scene started directly; --awards-shots=<dir>; test saves only): the close-up shot for a pilot
## who has never died, one back once, and one back six times; quits.
func _record_test() -> void:
	var t: SceneTree = L.get_tree()
	if not Pilots.has_pilot():
		Pilots.create("AOI SAEKI", "REAPER", Chibi.default_look())
	Pilots.me["awards"] = Awards.order().slice(0, 14).map(func(id): return {"id": id, "date": "2026-12-16", "mission": "THE SEAWALL", "sortie": 5})
	await t.create_timer(3.0).timeout
	for n in [0, 1, 6]:
		Pilots.me.erase(Causality.GIDS)
		for i in n:
			Causality.note(Pilots.me, "Ejected, then eaten alive on foot" if n > 1 else "Laser strike", "CULLING OPERATION: THE LINE" if n > 1 else "THE SEAWALL", ["a", "b", "c"] if n > 1 else [])
		open()
		await t.create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		if Awards.test_dir() != "":
			L.get_viewport().get_texture().get_image().save_png("%s/uniform_record_%d.png" % [Awards.test_dir(), n])
		LogBatch.out("UNIFORM TEST died %d time(s): the record reads %d" % [n, Causality.times(Pilots.me)])
	t.quit()


func _process(d: float) -> void:
	_t -= d
	if _t > 0.0:
		return
	_t = 1.0
	var k: int = L.quarters._mine if L.quarters != null else 0
	var key := JSON.stringify(Pilots.me.get("awards", [])).md5_text() if Pilots.has_pilot() else ""
	if k != _room or key != _key:
		_room = k
		_key = key
		_place()


## The class photo (KeepsakePhoto, the intro's evening) pinned up beside the case, once you have it.
func _class_photo(ir, tex: Texture2D = null) -> void:
	if tex == null:
		tex = KeepsakePhoto.picture(KeepsakePhoto.PREFIX + "class")
	if tex == null or ir.has_node("ClassPhoto"):
		return
	var root := Node3D.new()
	root.name = "ClassPhoto"
	root.position = Vector3(AT.x + 0.012, 1.5, 2.0)  # (above the desk)
	root.rotation = Vector3(0, PI * 0.5, deg_to_rad(2.5))
	root.add_child(KeepsakePhoto._quad(Vector2(0.56, 0.66), Color(0.94, 0.92, 0.87), null))
	var ph := KeepsakePhoto._quad(Vector2(0.5, 0.5), Color.WHITE, tex)
	ph.position = Vector3(0, 0.05, 0.004)
	root.add_child(ph)
	ir.add_child(root)


## On the wall of my room (none: no room, no case).
func _place() -> void:
	if _mi != null:
		_mi.queue_free()
		_mi = null
	if not _use.is_empty():
		L._uses.erase(_use)
		_use = []
	if _room == 0 or not L.quarters.bedrooms.has(_room):
		return
	var ir: IsoRoom = L.quarters.bedrooms[_room]
	_tex = ImageTexture.create_from_image(compose(Pilots.me))
	_mi = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(H * _tex.get_width() / float(_tex.get_height()), H)
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex
	m.roughness = 1.0
	m.metallic_specular = 0.15
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_mi.mesh = qm
	_mi.material_override = m
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.position = AT
	_class_photo(ir)
	_mi.rotation.y = PI * 0.5  # (facing into the room, east)
	ir.add_child(_mi)
	var p: Vector3 = ir.position + Vector3(AT.x, 0.0, AT.z)
	_use = [p + Vector3(0.3, 0, 0), "uniform", ir, Rect2(p.x, p.z - 0.4, 0.5, 0.8), _mi, {}]
	L._uses.append(_use)
	LogBatch.out("AWARDS DISPLAY in quarters %02d: %d awards held" % [_room, Awards.held_of(Pilots.me).size()])


# --- the picture ---

## The case with the pilot's ribbons, badges and medals on the tunic.
static func compose(pilot: Dictionary) -> Image:
	var src: Texture2D = load(CASE)
	var img: Image = src.get_image().duplicate() if src != null else Image.create(900, 1379, false, Image.FORMAT_RGBA8)
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	_rack(img, Awards.rack_of(pilot, "ribbon"))
	_badges(img, Awards.rack_of(pilot, "badge"))
	_medals(img, Awards.rack_of(pilot, "commendation"))
	return img


static func _rack(img: Image, rib: Array) -> void:
	if rib.is_empty():
		return
	var per := 3 if rib.size() <= 12 else 4
	var w := int(RACK_W / per)
	var h := int(round(w * 0.3))
	var rows := ceili(rib.size() / float(per))
	var first := rib.size() - (rows - 1) * per  # (the top row: the short one, centred)
	var i := 0
	for r in rows:
		var n := first if r == 0 else per
		var y := int(RACK_BOTTOM - (rows - r) * h)
		var x0 := int(RACK_X - n * w * 0.5)
		for k in n:
			var bar := Awards.ribbon_image(rib[i]["def"], w, h)
			img.blend_rect(bar, Rect2i(0, 0, w, h), Vector2i(x0 + k * w, y))
			i += 1
	# (a soft shadow line under the rack, as a bar stands proud of the cloth)
	img.blend_rect(_shade(per * w, 3), Rect2i(0, 0, mini(per, rib.size()) * w, 3), Vector2i(int(RACK_X - mini(per, rib.size()) * w * 0.5), int(RACK_BOTTOM)))


static func _shade(w: int, h: int) -> Image:
	var s := Image.create(maxi(1, w), h, false, Image.FORMAT_RGBA8)
	s.fill(Color(0, 0, 0, 0.25))
	return s


static func _badges(img: Image, bad: Array) -> void:
	var s := 50
	var per := 4
	for i in bad.size():
		var row := i / per
		var n := mini(per, bad.size() - row * per)
		var x := int(RACK_X - n * (s + 4) * 0.5 + (i % per) * (s + 4))
		var bi := Awards.badge_image(bad[i]["def"], s)
		img.blend_rect(bi, Rect2i(0, 0, s, s), Vector2i(x, int(BADGE_Y + row * (s + 6))))


static func _medals(img: Image, med: Array) -> void:
	var rw := 34
	var rh := 34
	var s := 44
	var n := mini(med.size(), 5)
	for i in n:
		var x := int(MEDAL_X - n * (s + 2) * 0.5 + i * (s + 2))
		var e: Dictionary = med[i]["def"]
		var rib := Awards.ribbon_image(e, rw, rh)  # (the suspension ribbon, hanging down to the medal)
		img.blend_rect(rib, Rect2i(0, 0, rw, rh), Vector2i(x + (s - rw) / 2, int(MEDAL_TOP)))
		var md := Awards.badge_image({"metal": e.get("metal", "bronze"), "emblem": "medal"}, s)
		img.blend_rect(md, Rect2i(0, 0, s, s), Vector2i(x, int(MEDAL_TOP) + rh - 2))


# --- the close-up ---

func open() -> void:
	var p: Control = L._panel("DRESS UNIFORM  /  礼装   -   %s" % ("%s %s" % [Pilots.me.get("rank", ""), Pilots.me.get("name", "")]).strip_edges(), true)
	var box: VBoxContainer = p.get_meta("box")
	var vs: Vector2 = L.get_viewport().get_visible_rect().size
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	box.add_child(row)
	var pic := TextureRect.new()
	pic.texture = _tex if _tex != null else ImageTexture.create_from_image(compose(Pilots.me))
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var ph := minf(vs.y - 190.0, 640.0)
	pic.custom_minimum_size = Vector2(ph * 900.0 / 1379.0, ph)
	row.add_child(pic)
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 14)
	row.add_child(side)
	side.add_child(_record())
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(minf(620.0, vs.x - pic.custom_minimum_size.x - 200.0), 0.0)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL  # (the uniform's height, less the photo's)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(sc)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	var held := Awards.held_of(Pilots.me)
	if held.is_empty():
		list.add_child(_lab("Nothing on it yet. Ribbons, badges and commendations are earned on sorties and shown here.", 15, Color(0.75, 0.8, 0.85)))
	var kinds := [["commendation", "COMMENDATIONS  /  賞詞"], ["ribbon", "RIBBONS  /  記章"], ["badge", "BADGES  /  徽章"]]
	for kd in kinds:
		var some := held.filter(func(h): return String(h["def"]["kind"]) == kd[0])
		if some.is_empty():
			continue
		list.add_child(_lab(kd[1], 18, Color(1.0, 0.8, 0.35)))
		for h in some:
			list.add_child(_entry(h))
	var close := Button.new()
	close.text = "CLOSE  (Esc)"
	close.add_theme_font_override("font", Game.font)
	close.pressed.connect(L._close_panel)
	box.add_child(close)
	LogBatch.out("AWARDS DISPLAY close-up: %d awards" % held.size())


## Who they are, over the awards: the photo in its white border, the callsign, and the flight surgeon's note. In the world a
## death that didn't hold is GIDS, a medical matter (docs/story/gids_causality.md): the pilot (and any wingmates there) insist they
## died, the base puts it down to a false memory. It never says they did (a player 2026-12-24: "how would they know i am dead?").
func _record() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var frame := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.94, 0.92, 0.87)
	sb.set_content_margin_all(6)
	sb.content_margin_bottom = 14
	frame.add_theme_stylebox_override("panel", sb)
	row.add_child(frame)
	var photo := TextureRect.new()
	photo.texture = PilotPortrait.texture(Pilots.me.get("look", {}))
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.custom_minimum_size = Vector2(PHOTO, PHOTO)
	frame.add_child(photo)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 4)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var line := func(t: String, fs: int, c: Color):  # (one line each, never wrapped: a wrapping label with no width yet asks for a tall panel, which stays)
		var l := _lab(t, fs, c)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		col.add_child(l)
	line.call(Pilots.session_callsign(), 24, Color(0.92, 0.95, 1.0))
	var cls := PilotRanks.of(Pilots.me)
	line.call("%s    %s" % [Lang.t(PilotRanks.name(cls)), PilotRanks.progress_shown(Pilots.me)], 15, PilotRanks.colour(cls))
	var n := Causality.times(Pilots.me)
	if n == 0:
		line.call("NO MEDICAL NOTES", 18, Color(0.55, 0.95, 0.65))
		return row
	var sh := Shader.new()
	sh.code = SMEAR_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("reach", remap(mini(n, SMEAR_N), 1, SMEAR_N, SMEAR.x, SMEAR.y))
	photo.material = m
	var g: Dictionary = Pilots.me[Causality.GIDS]
	line.call("GIDS: %d EPISODE%s" % [n, "" if n == 1 else "S"], 18, Color(1.0, 0.72, 0.35))
	var c := Color(0.75, 0.82, 0.88)
	line.call("Insists they died: %s, %s" % [g.get("mission", "?"), g.get("date", "?")], 13, c)
	line.call("What they remember: %s" % ChatLog._lower_first(String(g.get("cause", "Killed in action"))), 13, c)
	var saw: int = (g["saw"] as Array).size() if g.get("saw") is Array else 0  # (the AI pilots who flew it with them: Causality.witnesses)
	if saw > 0:
		line.call("Wingmates who insist they saw it happen: %d" % saw, 13, c)
	line.call("Flight surgeon: false memory, a mild case of GIDS. Cleared to fly.", 13, c)
	return row


func _entry(h: Dictionary) -> Control:
	var e: Dictionary = h["def"]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var icon := TextureRect.new()
	var img: Image = Awards.ribbon_image(e, 66, 20) if String(e["kind"]) == "ribbon" else Awards.badge_image(e if String(e["kind"]) == "badge" else {"metal": e.get("metal", "bronze"), "emblem": "medal"}, 40)
	icon.texture = ImageTexture.create_from_image(img)
	icon.custom_minimum_size = Vector2(66, 40)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	row.add_child(icon)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var cnt := int(h["count"])
	col.add_child(_lab("%s   %s%s" % [String(e["name"]).to_upper(), e.get("name_ja", ""), ("   x%d" % cnt) if cnt > 1 else ""], 15, Color(0.92, 0.95, 1.0)))
	var first: Dictionary = h["first"]
	var why := _lab(Awards.for_shown(String(first.get("for", e.get("desc", "")))), 12, Color(0.75, 0.82, 0.88))
	why.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED  # (put together from translated parts, as the line under it)
	col.add_child(why)
	var when: Array = (h["all"] as Array).slice(-3).map(func(a): return ("%s, %s (sortie %d)" % [a.get("date", "?"), String(a.get("mission", "?")), int(a.get("sortie", 0))]) if int(a.get("sortie", 0)) > 0 \
		else "%s, %s" % [a.get("date", "?"), String(a.get("mission", "?"))])  # (earned before a first completed sortie: no number)
	var got := _lab(Lang.t("Awarded:") + " " + ";  ".join(when.map(func(x): return Lang.t(x))), 12, Color(0.55, 0.85, 1.0, 0.85))
	got.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	col.add_child(got)
	return row


func _lab(t: String, fs: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l
