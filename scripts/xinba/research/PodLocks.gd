extends RefCounted

# The cockpit is rendered with a separate camera. Project targets with the
# mission world's active sensor/chase camera, then map that viewport to the HUD.
class LockOverlay extends Control:
	const AMBER := Color("ffb444")
	const HALO := Color("0c1520")
	const PADDING := 21.
	var scene
	var aims := PackedVector3Array()
	var marks := PackedVector2Array()
	var unit := 1.0

	func _process(_delta: float):
		# Reproject after camera updates even on frames between physics ticks.
		if not aims.is_empty():
			queue_redraw()

	func _draw():
		marks.clear()
		if aims.is_empty() or not is_instance_valid(scene) or scene.get("_no_hud") == true:
			return
		var world := scene.get("world_root") as Node3D
		if not is_instance_valid(world) or not world.is_inside_tree():
			return
		var screen := world.get_viewport()
		var camera := screen.get_camera_3d()
		if not is_instance_valid(camera):
			return
		var source := screen.get_visible_rect()
		var target := get_viewport_rect()
		if source.size.x <= 0. or source.size.y <= 0.:
			return
		unit = clampf(minf(target.size.y/900.,target.size.x/1440.),.78,3.)
		var chase: bool = scene.get("chase_cam") == camera
		var center := target.get_center()
		# In chase view the inner sight sits just above screen center.
		if chase:
			center.y -= .021*target.size.y
		var clearance := 68. if chase else 50.
		for aim in aims:
			var at := world.to_global(aim)
			if camera.is_position_behind(at):
				continue
			var point := camera.unproject_position(at)
			if not point.is_finite() or not source.has_point(point):
				continue
			var pos := target.position + (point-source.position)/source.size*target.size
			# Keep the whole sight above the target and clear of the central reticle.
			pos.y -= 36.*unit
			var relative := (pos-center)/unit
			if absf(relative.x)<66. and absf(relative.y)<clearance:
				pos.y=center.y-clearance*unit
			pos.y=maxf(pos.y,target.position.y+PADDING*unit)
			pos.x=clampf(pos.x,target.position.x+PADDING*unit,target.end.x-PADDING*unit)
			pos=pos.round()
			var duplicate := false
			for seen in marks:
				if seen.distance_squared_to(pos)<28.*28.*unit*unit:
					duplicate=true
					break
			if not duplicate:
				marks.append(pos)
				_padlock(pos)

	func _padlock(pos: Vector2):
		draw_set_transform(pos,0.,Vector2.ONE*unit)
		# Paint the outline first so crossing strokes stay continuous on bright terrain.
		draw_circle(Vector2.ZERO,10.,Color("0c1520d9"),true,-1.,true)
		for outline in [true,false]:
			var color := HALO if outline else AMBER
			var width := 4.4 if outline else 2.2
			draw_arc(Vector2.ZERO,10.,0.,TAU,40,color,width,true)
			for i in 4:
				var angle := i*PI*.5
				var axis := Vector2.from_angle(angle)
				draw_arc(Vector2.ZERO,14.7,angle+.21,angle+PI*.5-.21,12,color,width,true)
				draw_line(axis*10.,axis*17.5,color,width,true)
				draw_circle(axis*17.5,width*.5,color,true,-1.,true)
		# The filled body and dark keyhole remain distinct at 720p.
		draw_arc(Vector2(0,-3.),2.9,PI,TAU,16,AMBER,1.8,true)
		for x in [-2.9,2.9]: draw_line(Vector2(x,-3.),Vector2(x,-1.),AMBER,1.8,true)
		draw_rect(Rect2(-5.,-2.,10.,8.),AMBER,true,-1.,true)
		draw_circle(Vector2(0,1.),1.4,HALO,true,-1.,true)
		draw_line(Vector2(0,1.),Vector2(0,4.2),HALO,1.6,true)

var overlay: LockOverlay

func tick(sc, owner: int, shots: Dictionary) -> void:
	if is_instance_valid(overlay):
		overlay.aims.clear()
	if shots.is_empty() or not is_instance_valid(sc):
		if is_instance_valid(overlay) and overlay.visible:
			overlay.marks.clear()
			overlay.hide()
		return
	for key in shots:
		if key.x != owner:
			continue
		if not is_instance_valid(overlay) or overlay.scene != sc:
			var layer := CanvasLayer.new()
			layer.name = "XinbaPodLocks"
			layer.layer = 4
			sc.add_child(layer)
			overlay = LockOverlay.new()
			overlay.name = "TargetLocks"
			overlay.scene = sc
			overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
			overlay.process_priority = 200
			layer.add_child(overlay)
			overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		overlay.aims.append(shots[key].aim)
	if is_instance_valid(overlay):
		overlay.visible = not overlay.aims.is_empty()
		if overlay.visible:
			overlay.queue_redraw()
		else:
			overlay.marks.clear()
