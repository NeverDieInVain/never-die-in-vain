class_name UiScale
extends RefCounted
## THE HUD AND TEXT GROW WITH THE WINDOW (the Developer 2026-12-12, on players' feedback: "resolution on some stuff when
## you play at 4k leaves it to be desired"). The HUD, the menus and the base's text are drawn in pixels, so at 4K they came
## out at half the size they are at 1080p. Now everything 2D is laid out for a screen about 1080 lines tall and drawn k
## times bigger (the window's own content scale: text is drawn at its real size, so it stays sharp). Up to 1080p k is 1 and
## nothing has changed, till the window is under 1280 x 720: then it's drawn smaller, so it all still fits (2026-12-14: the
## HUD's pieces lay over each other in a 1024 x 768 window). SETTINGS > GAMEPLAY > HUD SIZE makes it smaller or bigger.
##
## What this means in code: Control sizes, get_viewport_rect() and get_visible_rect() are in HUD pixels; the window has k
## times as many. A picture that should be as sharp as the screen asks win_px() or px(). Mouse motion: read
## event.screen_relative (the mouse's own counts), not .relative (divided by k: the aim would slow down at 4K).

const BASE := Vector2(1920.0, 1080.0)  # a window up to this: drawn 1:1, as it was made
const FIT := Vector2(1280.0, 720.0)  # what the HUD and the pages need: HUD SIZE never leaves them less
const SIZES := [80, 90, 100, 110, 125, 150]  # the setting's choices, %

static var size := 100  # HUD SIZE, % (saved: display / hud_size)
static var k := 1.0  # real pixels to a HUD pixel, now


static func setup(tree: SceneTree) -> void:
	tree.root.size_changed.connect(refresh.bind(tree))
	refresh(tree)


## The window changed, or the setting did.
static func refresh(tree: SceneTree) -> void:
	var w := tree.root
	var want := 1.0 if w.use_xr else k_for(Vector2(w.size), size)  # (VR: the HUD is on a sheet in front of you, its own size)
	if is_equal_approx(want, k) and is_equal_approx(w.content_scale_factor, want):
		return
	k = want
	w.content_scale_factor = want


static func k_for(win: Vector2, pct: int) -> float:
	if win.x < 1.0 or win.y < 1.0:
		return 1.0
	var own := maxf(minf(win.x / BASE.x, win.y / BASE.y), 1.0)
	var most := minf(win.x / FIT.x, win.y / FIT.y)
	return maxf(minf(own * pct / 100.0, most), 0.5)


static func set_size(tree: SceneTree, pct: int) -> void:
	size = pct if pct in SIZES else 100
	Game.save_setting("display", "hud_size", size)
	refresh(tree)


## The window in real pixels.
static func win_px(n: Node) -> Vector2i:
	return Vector2i((n.get_tree().root.get_visible_rect().size * k).round())


## A picture shown at `shown` HUD pixels: the size to draw it at. `least`: what it always had. Only as sharp as the world
## view is meant to be: the pixel presets (POTATO, LOW, RETRO) keep their small pictures.
static func px(shown: Vector2, least: Vector2i) -> Vector2i:
	if not bool(Game.gfx("res").get("smooth", false)):
		return least
	var w := maxi(roundi(shown.x * k), least.x)
	return Vector2i(w, roundi(w * float(least.y) / least.x))


## A picture's filter, to match px().
static func filter() -> CanvasItem.TextureFilter:
	return CanvasItem.TEXTURE_FILTER_LINEAR if bool(Game.gfx("res").get("smooth", false)) else CanvasItem.TEXTURE_FILTER_NEAREST


## A 3D view that fills `area` HUD pixels, drawn at the window's real pixels (a stretching SubViewportContainer is only as
## sharp as its size).
static func fill_sharp(c: Control, area: Vector2) -> void:
	c.set_anchors_preset(Control.PRESET_TOP_LEFT)
	c.position = Vector2.ZERO
	c.scale = Vector2.ONE / k
	c.size = (area * k).round()


## A pop-up camera's viewport, kept at px() (asked every frame it's up: a window resize, a preset changed). A picture drawn
## at its own rate is asked for again at once, so the new size isn't empty until its next turn.
static func fit(vp: SubViewport, shown: Vector2, least: Vector2i) -> void:
	var want := px(shown, least)
	if vp.size == want:
		return
	vp.size = want
	if vp.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
