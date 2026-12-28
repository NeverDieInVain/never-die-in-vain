class_name ResearchPage
extends RefCounted
## TSF-NET's RESEARCH page (list item 12, 0.7.10; scripts/research.gd): each research tree a mod adds, its currencies' balances,
## and its nodes in the order they open (indented by what they need): researched, open, or still locked, with the cost and a
## RESEARCH button. Only there when a tree is (Research.has_trees()): the game's own tree is empty. Drawn and clicked through
## TsfNet (scripts/tsf_net.gd: open_research(), a window of kind "research"); the window's `folder` holds the tree shown, its
## `entry` the last click's message.

const HEAD := 58.0  # the tree's name, its words and the balances (virtual)
const TAB := 20.0  # the trees' tabs (more than one tree)
const ROW := 44.0  # a node
const IND := 12.0  # a node's indent for each node it waits on, in a chain (up to MAX_IND)
const MAX_IND := 4
const BTN_W := 58.0
const C_OK := Color(0.16, 0.5, 0.22)
const C_NO := Color(0.66, 0.14, 0.12)


## Rows in content space: {tab, rect} and {node, depth, rect, btn}.
static func layout(net: TsfNet, w: TsfNet.TnWin) -> void:
	w.items = []
	var ids := Research.tree_ids()
	var y: float = net.px(HEAD)
	if ids.is_empty():
		w.content_h = y
		return
	if not w.folder in ids:
		w.folder = String(ids[0])
	if ids.size() > 1:
		var tx: float = net.px(10)
		for i in ids.size():  # (each as wide as its name, 60-170: a long one is cut with "..")
			var nm := Lang.t(String(Research.tree(String(ids[i])).get("name", ids[i])))
			var tw := clampf(net.f_bold.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, net.fs(8)).x + net.px(16), net.px(60), net.px(170))
			w.items.append({"tab": ids[i], "rect": Rect2(Vector2(tx, y), Vector2(tw, net.px(TAB) - net.px(3)))})
			tx += tw + net.px(4)
		y += net.px(TAB)
	for row: Array in Research.layout(w.folder):
		var r := Rect2(Vector2(0, y), Vector2(w.client.size.x, net.px(ROW)))
		w.items.append({"node": row[0], "depth": mini(int(row[1]), MAX_IND), "rect": r,
			"btn": Rect2(Vector2(r.end.x - net.px(BTN_W) - net.px(8), y + net.px(14)), Vector2(net.px(BTN_W), net.px(16)))})
		y += r.size.y
	w.content_h = y + net.px(8)


static func click(net: TsfNet, w: TsfNet.TnWin, p: Vector2) -> void:
	for row in w.items:
		if row.has("tab") and (row["rect"] as Rect2).has_point(p):
			w.folder = String(row["tab"])
			w.entry = {}
			w.scroll = 0.0
			refresh(net, w)
			return
		if row.has("btn") and (row["btn"] as Rect2).has_point(p):
			var id := String(row["node"])
			if Research.state(id) == "done":
				return
			var why := Research.research(id)
			w.entry = {"msg": why if why != "" else "%s RESEARCHED" % String(Research.node(id).get("name", id)), "ok": why == ""}
			refresh(net, w)
			return


static func refresh(net: TsfNet, w: TsfNet.TnWin) -> void:
	layout(net, w)
	net._clamp_scroll(w)
	w.queue_redraw()
	w.client.queue_redraw()


static func draw(net: TsfNet, w: TsfNet.TnWin, c: Control) -> void:
	c.draw_rect(Rect2(Vector2.ZERO, c.size), TsfNet.C_PAPER)
	var o := Vector2(0, -w.scroll)
	var t := Research.tree(w.folder)
	var f_ui: Font = net.f_ui
	var f_bold: Font = net.f_bold
	# the head: the tree, its words, the balances; the last click's message
	var hb := Rect2(o + Vector2(net.px(6), net.px(5)), Vector2(c.size.x - net.px(12), net.px(HEAD) - net.px(10)))
	c.draw_rect(hb, TsfNet.C_FACE)
	net._bevel(c, hb, true)
	icon(net, c, hb.position + Vector2(net.px(17), net.px(13)), 0.9)
	c.draw_string(net.f_head, hb.position + Vector2(net.px(36), net.px(15)), Lang.t(String(t.get("name", "RESEARCH"))), HORIZONTAL_ALIGNMENT_LEFT, -1, net.fs(11), TsfNet.C_DARK)
	var msg: Dictionary = w.entry if w.entry is Dictionary else {}
	if String(msg.get("msg", "")) != "":
		var ms := Lang.t(String(msg["msg"]))
		var mw: float = f_bold.get_string_size(ms, HORIZONTAL_ALIGNMENT_LEFT, -1, net.fs(7.5)).x
		c.draw_string(f_bold, Vector2(hb.end.x - net.px(8) - mw, hb.position.y + net.px(14)), ms, HORIZONTAL_ALIGNMENT_LEFT, -1, net.fs(7.5), C_OK if bool(msg.get("ok", false)) else C_NO)
	var words := String(t.get("desc", ""))
	if words == "":
		words = "Earn points on sorties. Research stays with your account."
	c.draw_string(f_ui, hb.position + Vector2(net.px(36), net.px(26)), net._fit(f_ui, Lang.t(words), net.fs(7), hb.size.x - net.px(44)), HORIZONTAL_ALIGNMENT_LEFT, -1, net.fs(7), TsfNet.C_SHADE)
	var bx: float = hb.position.x + net.px(8)
	var by: float = hb.end.y - net.px(15)
	for cid in Research.tree_currencies(w.folder):
		var cur := Research.currency(cid)
		var s := "%s  %d / %d" % [Lang.t(String(cur["name"])), Research.balance(cid), int(cur["cap"])]
		var tex := Research.icon(cid)
		var iw: float = net.px(12) if tex != null else 0.0
		var sw: float = f_bold.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, net.fs(7.5)).x
		var box := Rect2(Vector2(bx, by), Vector2(sw + iw + net.px(10), net.px(12)))
		if box.end.x > hb.end.x - net.px(4):
			break
		net._bevel(c, box, false)
		c.draw_rect(box.grow(-net._t1()), Color(0.9, 0.9, 0.88))
		if tex != null:
			c.draw_texture_rect(tex, Rect2(box.position + Vector2(net.px(3), net.px(1)), Vector2(net.px(10), net.px(10))), false)
		c.draw_string(f_bold, Vector2(box.position.x + net.px(5) + iw, box.end.y - net.px(3)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, net.fs(7.5), TsfNet.C_DARK)
		bx = box.end.x + net.px(6)
	for row in w.items:
		if row.has("tab"):
			var tr: Rect2 = row["rect"]
			tr.position += o
			var on := String(row["tab"]) == w.folder
			if on:
				c.draw_rect(Rect2(Vector2(net.px(6), tr.end.y - net._t1()), Vector2(c.size.x - net.px(12), net._t1())), TsfNet.C_SHADE)
			else:
				tr = Rect2(tr.position + Vector2(0, net.px(2)), tr.size - Vector2(0, net.px(2) + net._t1()))
			c.draw_rect(tr, TsfNet.C_PAPER if on else TsfNet.C_FACE)
			net._bevel(c, tr, true)
			var tn: String = net._fit(f_bold, Lang.t(String(Research.tree(String(row["tab"])).get("name", row["tab"]))), net.fs(8), tr.size.x - net.px(8))
			net._text_c(c, f_bold if on else f_ui, Vector2(tr.get_center().x, tr.end.y - net.px(5)), tn, net.fs(8), TsfNet.C_SEL if on else TsfNet.C_DARK)
			continue
		var r: Rect2 = row["rect"]
		r.position += o
		if r.end.y < 0.0 or r.position.y > c.size.y:
			continue
		_draw_node(net, c, row, r, o)


static func _draw_node(net: TsfNet, c: Control, row: Dictionary, r: Rect2, o: Vector2) -> void:
	var id := String(row["node"])
	var n := Research.node(id)
	var st := Research.state(id)
	var why := Research.why_not(id)
	var f_ui: Font = net.f_ui
	var f_bold: Font = net.f_bold
	c.draw_rect(Rect2(Vector2(net.px(8), r.end.y - net._t1()), Vector2(r.size.x - net.px(16), net._t1())), Color(0.8, 0.8, 0.8))
	var x0: float = net.px(10) + int(row["depth"]) * net.px(IND)
	if int(row["depth"]) > 0:  # (a branch line from what it waits on)
		var lx: float = x0 - net.px(IND) * 0.5
		c.draw_line(Vector2(lx, r.position.y), Vector2(lx, r.position.y + net.px(9)), TsfNet.C_SHADE, net._t1())
		c.draw_line(Vector2(lx, r.position.y + net.px(9)), Vector2(x0, r.position.y + net.px(9)), TsfNet.C_SHADE, net._t1())
	# the mark: a filled box researched, an open box ready, a grey one still waiting
	var mk := Rect2(Vector2(x0, r.position.y + net.px(5)), Vector2(net.px(8), net.px(8)))
	if st == "done":
		c.draw_rect(mk, C_OK)
		c.draw_line(mk.position + Vector2(net.px(1.5), net.px(4)), mk.position + Vector2(net.px(3.5), net.px(6.5)), TsfNet.C_PAPER, net._t1() * 1.5)
		c.draw_line(mk.position + Vector2(net.px(3.5), net.px(6.5)), mk.position + Vector2(net.px(7), net.px(1.5)), TsfNet.C_PAPER, net._t1() * 1.5)
	else:
		c.draw_rect(mk, TsfNet.C_PAPER if st == "open" else Color(0.82, 0.82, 0.82))
		c.draw_rect(mk, TsfNet.C_DARK if st == "open" else TsfNet.C_SHADE, false, net._t1())
	var tx: float = x0 + net.px(14)
	var b: Rect2 = row["btn"]
	b.position += o
	var cost := Lang.t(Research.cost_text(id))
	var cw: float = f_ui.get_string_size(cost, HORIZONTAL_ALIGNMENT_LEFT, -1, net.fs(8)).x
	var ink: Color = TsfNet.C_INK if st != "locked" and st != "broken" else TsfNet.C_SHADE
	c.draw_string(f_bold, Vector2(tx, r.position.y + net.px(12)), net._fit(f_bold, Lang.t(String(n.get("name", id))), net.fs(8.5), b.position.x - cw - net.px(14) - tx), HORIZONTAL_ALIGNMENT_LEFT, -1, net.fs(8.5), ink)
	c.draw_string(f_ui, Vector2(b.position.x - net.px(8) - cw, r.position.y + net.px(12)), cost, HORIZONTAL_ALIGNMENT_LEFT, -1, net.fs(8), TsfNet.C_SHADE if st == "done" else ink)
	c.draw_multiline_string(f_ui, Vector2(tx, r.position.y + net.px(21)), Lang.t(String(n.get("desc", ""))), HORIZONTAL_ALIGNMENT_LEFT, b.position.x - net.px(8) - tx, net.fs(7), 2, TsfNet.C_SHADE)
	if why != "" and st != "done":
		c.draw_string(f_ui, Vector2(tx, r.end.y - net.px(4)), net._fit(f_ui, Lang.t(why), net.fs(7), b.position.x - net.px(8) - tx), HORIZONTAL_ALIGNMENT_LEFT, -1, net.fs(7), C_NO if st == "open" else Color(0.5, 0.5, 0.54))
	if st == "done":
		net._text_c(c, f_bold, Vector2(b.get_center().x, b.end.y - net.px(4)), "RESEARCHED", net.fs(7.5), C_OK)
	else:
		c.draw_rect(b, TsfNet.C_FACE)
		net._bevel(c, b, true)
		net._text_c(c, f_bold, Vector2(b.get_center().x, b.end.y - net.px(4)), "RESEARCH", net.fs(8), TsfNet.C_DARK if why == "" else TsfNet.C_SHADE)


## The RESEARCH icon (the icon bar, the page's head): a lab flask.
static func icon(net: TsfNet, c: CanvasItem, at: Vector2, s: float) -> void:
	var neck := Rect2(at + Vector2(-net.px(2.5), -net.px(10)) * s, Vector2(net.px(5), net.px(6)) * s)
	var body := PackedVector2Array([at + Vector2(-net.px(2.5), -net.px(4)) * s, at + Vector2(net.px(2.5), -net.px(4)) * s,
		at + Vector2(net.px(9), net.px(8)) * s, at + Vector2(-net.px(9), net.px(8)) * s])
	var liquid := PackedVector2Array([at + Vector2(-net.px(5.5), net.px(1.5)) * s, at + Vector2(net.px(5.5), net.px(1.5)) * s,
		at + Vector2(net.px(9), net.px(8)) * s, at + Vector2(-net.px(9), net.px(8)) * s])
	c.draw_colored_polygon(body, Color(0.88, 0.92, 0.95))
	c.draw_colored_polygon(liquid, Color(0.3, 0.62, 0.42))
	c.draw_rect(neck, Color(0.88, 0.92, 0.95))
	var line := PackedVector2Array([neck.position, Vector2(neck.position.x, neck.end.y), body[3], body[2], Vector2(neck.end.x, neck.end.y), Vector2(neck.end.x, neck.position.y)])
	c.draw_polyline(line, TsfNet.C_DARK, net._t1())
	c.draw_line(neck.position - Vector2(net.px(1), 0) * s, Vector2(neck.end.x + net.px(1) * s, neck.position.y), TsfNet.C_DARK, net._t1() * 1.5)
