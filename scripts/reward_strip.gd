class_name RewardStrip
extends Control
## The debrief's REWARDS (scripts/cosmetics.gd debrief_rewards): once the debrief has faded up, a card per
## unlock pops in, one after another (quick: ~0.3 s each): its tier, a live preview (a cosmetic: your pilot
## wearing it, turning slowly; a Beta-Bash card: the card), its name. Added to the HUD by main.gd.

const W := 190.0
const H := 250.0
const GAP := 14.0
const STEP := 0.32

var hud: Hud
var rewards: Array = []
var look := {}
var _t := -1.0
var _shown := 0
var _cards: Array = []


func _init(p_hud: Hud, p_rewards: Array, p_look: Dictionary) -> void:
	hud = p_hud
	rewards = p_rewards
	look = p_look.duplicate(true)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	size = Vector2(rewards.size() * (W + GAP) - GAP + 28, H + 76)
	pivot_offset = size


func _ready() -> void:
	hud.reward_area = size
	hud.resized.connect(_layout)
	_layout()


func _exit_tree() -> void:
	hud.reward_area = Vector2.ZERO
	hud.resized.disconnect(_layout)


func _layout() -> void:
	position = hud.size - size
	scale = Vector2.ONE * float(hud.debrief_geom()["reward_scale"])


func _process(dt: float) -> void:
	if hud == null or hud.results.is_empty():
		return
	if _t < 0.0:
		if float(hud.get("_fade")) < 1.0:
			if float(hud.get("_fade")) >= 0.85:
				_prebuild()  # (the screen all but black: the build's frame isn't seen)
			return
		_t = 0.0
		_layout()
		_header()
	_t += dt
	while _shown < rewards.size() and _t > 0.25 + _shown * STEP:
		_pop(_shown)
		_shown += 1
	for c in _cards:
		if (c as Control).has_meta("spr"):
			(c.get_meta("spr") as ChibiSprite).facing += dt * 0.9


func _header() -> void:
	var cards := rewards.any(func(r): return r.get("kind") == "card")
	var clothing := rewards.any(func(r): return r.get("kind") == "cos")
	var hint := "Kept by your account"
	if cards and not clothing:
		hint = "Card binder in quarters"
	elif clothing and not cards:
		hint = "Wardrobe in quarters"
	var caption := "REWARDS  /  報酬" if rewards.size() == 1 else "REWARDS  /  報酬   -   Kept by your account"
	var title := _label(caption, 15, Color(1.0, 0.68, 0.2))
	add_child(title)
	var footer := _label(hint, 13, Color(0.55, 0.85, 1.0))
	footer.position = Vector2(0, H + 30)
	add_child(footer)


func _pop(i: int) -> void:
	var r: Dictionary = rewards[i]
	var tier := String(r.get("tier", "D"))
	var col: Color = Cosmetics.TIER_COLOURS.get(tier, Color.WHITE)
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.05, 0.08, 0.92)
	sb.border_color = col
	sb.set_border_width_all(2)
	sb.shadow_color = Color(col, 0.45)
	sb.shadow_size = 10
	p.add_theme_stylebox_override("panel", sb)
	p.size = Vector2(W, H)
	p.position = Vector2(i * (W + GAP), 24)
	p.pivot_offset = p.size * 0.5
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(p)
	_cards.append(p)
	var top := _label("NEW  " + ("STORY" if tier == "story" else "%s TIER" % tier), 13, col)
	top.position = Vector2(10, 6)
	p.add_child(top)
	var is_card: bool = r.get("kind") == "card"
	var kind := _label("BETA-BASH" if is_card else Cosmetics.slot_name(String(r.get("slot", ""))), 11, Color(0.6, 0.75, 0.85))
	kind.position = Vector2(W - 81, 7) if is_card else Vector2(10, 24)
	p.add_child(kind)
	var preview: CanvasItem = _pre.get(i)
	if preview:
		remove_child(preview)
	else:
		preview = _preview(r)
	if preview is BetaBashCard:
		var face := preview as BetaBashCard
		face.position = Vector2((W - face.size.x) / 2, 25)
		p.add_child(face)
	elif preview is ChibiSprite:
		var spr := preview as ChibiSprite
		spr.scale = Vector2(1.45, 1.45)
		spr.position = Vector2(W * 0.5, 200)
		spr.facing = PI
		p.add_child(spr)
		p.set_meta("spr", spr)
	# A modded reward without a matching definition still gets its own name.
	if not preview is BetaBashCard:
		var nm := _label(String(r.get("name", "?")), 15, Color(0.92, 0.95, 1.0))
		nm.position = Vector2(10, H * 0.45 if is_card else H - 42)
		nm.size = Vector2(W - 20, 0)
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		p.add_child(nm)
	p.scale = Vector2(0.2, 0.2)
	p.modulate = Color(2.0, 2.0, 2.0, 0.0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(p, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(p, "modulate", Color.WHITE, 0.3)
	LogBatch.out("REWARD SHOWN %s (%s %s)" % [r.get("uid", "?"), tier, r.get("name", "")])


## Your pilot wearing the reward (a cosmetic's card).
func _look_of(r: Dictionary) -> Dictionary:
	var lk := look.duplicate(true)
	var worn: Dictionary = (lk.get("cos", {}) as Dictionary).duplicate()
	worn[String(r["slot"])] = String(r["id"])
	lk["cos"] = worn
	if String(r["slot"]) == "hair" and String(lk.get("head", "human")) != "human":
		lk["head"] = "human"  # (a hairstyle shows on a human head)
	return lk


## Prepare one preview per frame during the fade so the reveal doesn't wait
## for a texture upload, a new shader or a dressed pilot.
var _pre := {}  # reward index -> BetaBashCard or ChibiSprite


func _preview(r: Dictionary) -> CanvasItem:
	if r.get("kind") == "cos":
		var spr := ChibiSprite.new(Vector2i(80, 104), _look_of(r))
		spr.facing = PI
		return spr
	var info := BetaBash.card(String(r.get("id", "")))
	if info.is_empty():
		return null
	var face := BetaBashCard.new()
	face.size = BetaBashCard.SMALL
	face.show_card(info, BetaBash.elements())
	return face


func _prebuild() -> void:
	for i in rewards.size():
		if _pre.has(i):
			continue
		var preview = _preview(rewards[i])
		_pre[i] = preview
		if preview:
			preview.position = Vector2(-4000, -4000)
			add_child(preview)
		return


func _label(t: String, fs: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", Game.font)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", c)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
