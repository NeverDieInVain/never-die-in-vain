extends RefCounted
const XT := preload("res://scripts/xinba/xinba_text.gd")

const MAX_WRECK_MARKERS:=3

# Select once for both HUD and tactical map. Rescue cues have their own
# priority. Do not sort or truncate the recovery inventory or network list.
static func marker_rows(all:Array, origin:Vector3)->Array:
	if all.size()<=MAX_WRECK_MARKERS:return all
	var visible_rows:=[]
	var nearest:=[]
	for row in all:
		if row.kind!="wreck":
			visible_rows.append(row)
			continue
		var d2:=origin.distance_squared_to(row.pos)
		var i:=0
		while i<nearest.size():
			var other:Dictionary=nearest[i]
			var prev:=origin.distance_squared_to(other.pos)
			if d2<prev or (d2==prev and row.id<other.id):break
			i+=1
		if i>=MAX_WRECK_MARKERS:continue
		nearest.insert(i,row)
		if nearest.size()>MAX_WRECK_MARKERS:nearest.pop_back()
	visible_rows.append_array(nearest)
	return visible_rows

# All positions are in mission space. The tactical map uses local pixels inside
# its clipped chart, while the cockpit camera has a separate render viewport.
class RecoveryOverlay extends Control:
	const Rescue=preload("res://scripts/xinba/research/RescueMarker.gd")
	const GREEN := Color("66ff98")
	const VIEW_RANGE:=2000.
	const INK := Color("031713e6")
	var scene
	var rows: Array = []
	var progress := -1.0
	var en := false
	var message := ""
	var expires := 0
	var unit := 1.0
	var font: Font
	var occupied: Array[Rect2] = []

	func _process(_delta: float) -> void:
		if visible:
			queue_redraw()

	func _draw() -> void:
		if not is_instance_valid(scene):
			return
		var hud = scene.get("hud")
		if not is_instance_valid(hud) or not hud.is_visible_in_tree():
			return
		var tac = hud.get("tac")
		unit = clampf(minf(size.y/900., size.x/1440.), .78, 3.)
		font = tac.get("_font") if is_instance_valid(tac) else null
		if not font:
			font = ThemeDB.fallback_font
		occupied.clear()
		if progress >= 0. or Time.get_ticks_msec() < expires:
			occupied.append(Rect2(Vector2(size.x*.5-120.*unit,size.y*.67),Vector2(240.,41.)*unit))
		if is_instance_valid(tac) and tac.is_visible_in_tree():
			_map(tac)
		elif scene.get("_no_hud") == true:
			return
		else:
			_world(hud)
		_status()

	func _map(tac) -> void:
		var clip := tac.get("_clip") as Control
		if not is_instance_valid(clip) or not tac.has_method("_px3") or tac.get("_m_px") == 0:
			return
		var xf := get_global_transform_with_canvas().affine_inverse() * clip.get_global_transform_with_canvas()
		var bounds := xf * Rect2(Vector2.ZERO, clip.size)
		for row in rows:
			var point: Vector2 = xf * tac._px3(row.pos)
			if bounds.has_point(point):
				_mark(row, point, bounds, true)

	func _world(hud) -> void:
		var world := scene.get("world_root") as Node3D
		if not is_instance_valid(world) or not world.is_inside_tree():
			return
		var screen := world.get_viewport()
		var camera := screen.get_camera_3d()
		var source := screen.get_visible_rect()
		if not is_instance_valid(camera) or not source.has_area():
			return
		occupied.append(Rect2(size*.5 - Vector2(48,57)*unit, Vector2(96,100)*unit))
		var player=scene.get("player")
		if not is_instance_valid(player):return
		var xf:Transform2D=get_global_transform_with_canvas().affine_inverse()*hud.get_global_transform_with_canvas()
		for kind in ["pod","pilot"]:
			for row in rows:
				if row.kind==kind:Rescue.track(self,hud,player,row,xf)
		# Only the wreck/ammo layer retains the old two-kilometre range.
		for row in rows:
			if row.kind!="wreck" or player.pos.distance_squared_to(row.pos)>VIEW_RANGE*VIEW_RANGE:continue
			var at := world.to_global(row.pos)
			if camera.is_position_behind(at):
				continue
			var point := camera.unproject_position(at)
			if point.is_finite() and source.has_point(point):
				_mark(row, (point-source.position)/source.size*size, Rect2(Vector2.ZERO,size), false)

	func _mark(row: Dictionary, point: Vector2, bounds: Rect2, on_map: bool) -> void:
		var pod: bool = row.kind in ["pod","pilot"]
		var title := ("POD" if en else "逃生舱") if pod else ("WRECK" if en else "残骸")
		if not pod and row.get("enemy",false):title="ENEMY WRECK" if en else "敌机残骸"
		if row.kind=="pilot":title="PILOT" if en else "卫士"
		var label := str(row.get("label","")).strip_edges().left(22)
		title=XT.shown(title,en)
		if not label.is_empty():
			title += "  " + label
		if not on_map and is_instance_valid(scene.get("player")):
			var dist: float = scene.player.pos.distance_to(row.pos)
			title += ("  %.1f km" % (dist/1000.)) if dist >= 1000. else ("  %d m" % roundi(dist))
		var px := roundi((13. if on_map else 15.)*unit)
		var extent := Vector2(29.*unit + font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x, 22.*unit)
		var bounds_in := bounds.grow(-3.*unit)
		var offset := Vector2(8., -11.)*unit if on_map else Vector2(-extent.x*.5, -46.*unit)
		var rect := Rect2(point+offset, extent)
		# Wreck and escape pod can occupy the same map pixel. Keep both
		# labels legible while their leaders still end at the original point.
		for step in [0, -1, 1, -2, 2, -3, 3, -4, 4, -5, 5, -6, 6]:
			rect.position = (point+offset+Vector2.DOWN*step*25.*unit).clamp(bounds_in.position, bounds_in.end-extent).round()
			var clear := true
			for prev in occupied:
				if rect.intersects(prev):
					clear = false
					break
			if clear:
				break
		occupied.append(rect.grow(unit))
		var end := point.clamp(rect.position,rect.end)
		draw_line(point,end,INK,3.*unit,true)
		draw_line(point,end,GREEN,unit,true)
		draw_circle(point,3.5*unit,INK,true,-1.,true)
		draw_circle(point,2.*unit,GREEN,true,-1.,true)
		draw_rect(rect,INK)
		var icon := rect.position+Vector2(11,11)*unit
		if pod:
			draw_arc(icon,7.*unit,0.,TAU,24,GREEN,unit,true)
			for axis in [Vector2.RIGHT,Vector2.DOWN]:
				draw_line(icon-axis*4.*unit,icon+axis*4.*unit,GREEN,2.*unit)
		else:
			draw_rect(Rect2(icon-Vector2(7,5)*unit,Vector2(14,10)*unit),GREEN,false,1.5*unit)
			for x in [-3.,0.,3.]:
				draw_line(icon+Vector2(x,-2.5)*unit,icon+Vector2(x,2.5)*unit,GREEN,1.5*unit)
		draw_string(font,rect.position+Vector2(23.*unit,(extent.y+font.get_ascent(px)-font.get_descent(px))*.5).round(),title,HORIZONTAL_ALIGNMENT_LEFT,-1,px,GREEN)

	func _status() -> void:
		var left := expires-Time.get_ticks_msec()
		if progress < 0. and left <= 0:
			return
		var px := roundi(16.*unit)
		var title := ("RESERVE   " if en else "回收备弹   ")+message
		var fade := clampf(float(left)/320.,0.,1.)
		if progress >= 0.:
			title = ("RECOVERING AMMO" if en else "回收弹药") + "  %d%%" % floori(progress*100.)
			fade = 1.
		title=XT.shown(title,en)
		var wide := maxf(214.*unit,font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x+20.*unit)
		# Clear the stock WEAPONS HOLD banner and sit above the weapon HUD.
		var top := Vector2((size.x-wide)*.5,size.y*.67).round()
		draw_rect(Rect2(top,Vector2(wide, (40. if progress >= 0. else 28.)*unit)),Color(INK,INK.a*fade))
		draw_string(font,top+Vector2(0,20.*unit),title,HORIZONTAL_ALIGNMENT_CENTER,wide,px,Color(GREEN,fade))
		if progress >= 0.:
			var bar := Rect2(top+Vector2(9,27)*unit,Vector2(wide-18.*unit,6.*unit))
			draw_rect(bar,Color("26544b"))
			bar.size.x *= progress
			draw_rect(bar,GREEN)

var overlay: RecoveryOverlay
var message := ""
var expires := 0

func success(msg: String) -> void:
	message = msg
	expires = Time.get_ticks_msec()+2100

func clear() -> void:
	if is_instance_valid(overlay):
		overlay.hide()
		overlay.get_parent().queue_free()
	overlay = null
	expires = 0
	message = ""

func tick(sc, rows: Array, progress: float, en: bool) -> void:
	if not is_instance_valid(sc) or (is_instance_valid(overlay) and overlay.scene != sc):
		clear()
		if not is_instance_valid(sc):
			return
	if rows.is_empty() and progress < 0. and Time.get_ticks_msec() >= expires:
		if is_instance_valid(overlay):
			overlay.hide()
		return
	if not is_instance_valid(overlay):
		var layer := CanvasLayer.new()
		layer.name = "XinbaRecovery"
		layer.layer = 3
		sc.add_child(layer)
		overlay = RecoveryOverlay.new()
		overlay.name = "RecoveryMarkers"
		overlay.scene = sc
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.process_priority = 210
		layer.add_child(overlay)
		overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.en = en
	overlay.rows = marker_rows(rows,sc.player.pos)
	overlay.progress = minf(progress,1.)
	overlay.message = message
	overlay.expires = expires
	overlay.show()
	overlay.queue_redraw()
