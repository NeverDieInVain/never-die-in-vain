class_name LobbyPanels
## The lobbies' small shared panels (the lounge port, phase 5: docs/lobby_iso_port_plan.md), drawn out of lounge.gd so
## the old lounge and the iso base open the same ones. The lobby (L) provides _panel / _label / _button / _close_panel
## and the panel's own action (the PEEPMASTER's _vend(i)).

const LoungeScript := preload("res://scripts/lobby_consts.gd")


## The PEEPMASTER: drinks and snacks (LoungeScript.VEND), free for pilots.
static func open_peep(L: Object) -> void:
	var VEND: Array = LoungeScript.VEND
	var p: Control = L._panel("PEEPMASTER  /  ピープマスター", true)
	var box: VBoxContainer = p.get_meta("box")
	box.add_child(L._label("Free for pilots. Peep responsibly.", 14, Color(0.6, 1.0, 0.6)))
	for sect in [["DRINKS", "can"], ["SNACKS", "packet"]]:
		box.add_child(L._label(sect[0], 15, Color(1, 0.7, 0.3)))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 14)
		box.add_child(grid)
		for i in VEND.size():
			if VEND[i][1] != sect[1]:
				continue
			var b: Button = L._button(("VEND  " if sect[1] == "can" else "PEEP OUT  ") + VEND[i][0], L._vend.bind(i))
			b.add_theme_color_override("font_color", Color.html(VEND[i][2]).lightened(0.45))
			grid.add_child(b)
			grid.add_child(L._label(VEND[i][3], 13, Color(0.7, 0.75, 0.8)))
	box.add_child(L._button("CLOSE", L._close_panel))


## The green-screen ARCHIVE (the CRT terminals): data/lore.json's categories and pages, with infographics. The lobby
## keeps its state: _lore, _arch_cat, _arch_page and the panel's _arch_list / _arch_title / _arch_body / _arch_graphic.
static func open_archive(L: Object) -> void:
	if L._lore.is_empty():
		L._lore = Mods.read_json("res://data/lore.json")["categories"]
	var p: Control = L._panel("ARCHIVE  /  資料室", true)
	p.position = Vector2(40, 24)
	var box: VBoxContainer = p.get_meta("box")
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)
	box.add_child(cols)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(250, 0)
	cols.add_child(left)
	var tabs := HBoxContainer.new()
	left.add_child(tabs)
	for i in L._lore.size():
		tabs.add_child(L._small_button(String(L._lore[i]["title"]), archive_show.bind(L, i, 0)))
	L._arch_list = VBoxContainer.new()
	L._arch_list.add_theme_constant_override("separation", 2)
	left.add_child(L._arch_list)
	var right := VBoxContainer.new()
	cols.add_child(right)
	L._arch_title = L._label("", 20, Color(1, 0.75, 0.3))
	right.add_child(L._arch_title)
	L._arch_graphic = LoreGraphic.new()
	L._arch_graphic.custom_minimum_size = Vector2(560, 250)
	right.add_child(L._arch_graphic)
	L._arch_body = L._label("", 14, Color(0.6, 1.0, 0.7))
	L._arch_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	L._arch_body.custom_minimum_size = Vector2(560, 0)
	right.add_child(L._arch_body)
	var row := HBoxContainer.new()
	box.add_child(row)
	row.add_child(L._button("< PREV", func(): archive_show(L, L._arch_cat, L._arch_page - 1)))
	row.add_child(L._button("NEXT >", func(): archive_show(L, L._arch_cat, L._arch_page + 1)))
	row.add_child(L._button("CLOSE", L._close_panel))
	archive_show(L, L._arch_cat, L._arch_page)


static func archive_show(L: Object, cat: int, page: int) -> void:
	if L._arch_list == null or not is_instance_valid(L._arch_list):
		return
	L._arch_cat = clampi(cat, 0, L._lore.size() - 1)
	var pages: Array = L._lore[L._arch_cat]["pages"]
	L._arch_page = (page + pages.size()) % pages.size()
	for c in L._arch_list.get_children():
		c.queue_free()
	L._arch_list.add_child(L._label("%s  %s" % [L._lore[L._arch_cat]["title"], L._lore[L._arch_cat].get("jp", "")], 14, Color(0.45, 0.85, 1.0)))
	for i in pages.size():
		var b: Button = L._small_button(("> " if i == L._arch_page else "   ") + String(pages[i]["title"]), archive_show.bind(L, L._arch_cat, i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		L._arch_list.add_child(b)
	var pg: Dictionary = pages[L._arch_page]
	L._arch_title.text = "%s   %s" % [pg["title"], pg.get("jp", "")]
	L._arch_body.text = String(pg["body"])
	L._arch_graphic.show_kind(String(pg.get("graphic", "")))
