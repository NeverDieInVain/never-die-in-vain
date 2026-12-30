extends RefCounted
## Native seeker: dashed search ring, tracking diamond, confirmed squares and lock count.
## Vector strokes stay sharp at HUD resolution, even with a downscaled 3D viewport.
const XT := preload("res://scripts/xinba/xinba_text.gd")
const INK:=Color(.015,.05,.075,.85)

# Keep both the launcher and the overlay on the native weapon sight.
# In F4 the camera looks down over the shoulder, away from the firing
# direction. Project a direction, not a target point or a hard-coded offset.
static func sight_pixel(scene, cam:Camera3D, rect:Rect2)->Vector2:
	if cam!=scene.get("chase_cam"):return rect.get_center()
	var w=scene.get("weapons")
	if not is_instance_valid(w):return Vector2.INF
	var direction:Vector3=w.aim_dir()
	if not direction.is_finite() or direction.is_zero_approx():return Vector2.INF
	var world:Node3D=scene.world_root
	var far_point:Vector3=cam.global_position+(world.global_basis*direction)*5000.
	if cam.is_position_behind(far_point):return Vector2.INF
	return cam.unproject_position(far_point)

static func paint(lock,hud,font,size:Vector2,scene,rack)->void:
	var world:Node3D=scene.world_root
	var vp:=world.get_viewport()
	var cam:=vp.get_camera_3d()
	if not is_instance_valid(cam):return
	var res:=vp.get_visible_rect().size
	if res.x<=0. or res.y<=0.:return
	var shade:Color=hud.shade
	var unit:=clampf(minf(size.x/1440.,size.y/900.),.82,3.0)
	var pixel:=sight_pixel(scene,cam,vp.get_visible_rect())
	if not pixel.is_finite():return
	var center:=pixel*size/res
	var focal:float=(size.x if cam.keep_aspect==Camera3D.KEEP_WIDTH else size.y)*.5/tan(deg_to_rad(cam.fov*.5))
	var radius:=clampf(focal*tan(deg_to_rad(rack.pk.lock_cone)),36.*unit,size.y*.36)
	var width:=1.6*unit
	for j in 16:
		var start:=TAU*(j+.22)/16.
		var end:=TAU*(j+.78)/16.
		hud.draw_arc(center,radius,start,end,10,INK,width+1.8*unit,true)
		hud.draw_arc(center,radius,start,end,10,shade,width,true)
	var count:=mini(lock.n,mini(lock.cap,rack.left))
	for i in range(-1,count):
		var queued:=i<0
		var t=lock.cand if queued else lock.tg[i]
		if t==null or not lock._alive(t):continue
		var point:=world.to_global(lock._xb_aim(t,lock.cand_hh if queued else lock.thh[i]))
		if not point.is_finite() or cam.is_position_behind(point):continue
		var pos:=cam.unproject_position(point)*size/res
		if not Rect2(Vector2.ZERO,size).has_point(pos):continue
		var tone:Color=hud.YELLOW if queued else shade
		var r:float=(12. if queued else 10.)*unit
		var pts:=PackedVector2Array()
		for j in 5:
			pts.append(pos+Vector2.from_angle(j*PI*.5+(0. if queued else PI*.25))*r*(1. if queued else sqrt(2.)))
		hud.draw_polyline(pts,INK,3.8*unit,true)
		hud.draw_polyline(pts,tone,1.85*unit,true)
		if queued and lock.cfg!=null:
			var progress:=clampf(lock.cand_t/maxf(.001,lock.cfg.time_s),0.,1.)
			if progress>.001:
				hud.draw_arc(pos,r+3.*unit,-PI*.5,TAU*progress-PI*.5,48,INK,3.25*unit,true)
				hud.draw_arc(pos,r+3.*unit,-PI*.5,TAU*progress-PI*.5,48,tone,1.55*unit,true)
	if not font is Font:return
	var text:=XT.shown("LOCK %d / %d"%[count,mini(lock.cap,rack.left)])
	var px:=roundi(15.*unit)
	var span:=160.*unit
	var start:=center+Vector2(-span*.5,radius+39.*unit)
	if cam==scene.get("chase_cam"):
		# HAF and mode-change messages occupy the lower middle of the HUD.
		# Leave the seeker and aim point untouched when moving the count.
		var margin:=6.*unit
		var ascent:float=font.get_ascent(px)
		var descent:float=font.get_descent(px)
		var ceiling:=maxf(margin+ascent,size.y*.64-margin-descent)
		span=minf(ceilf(font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x)+2.*margin,size.x-2.*margin)
		start.x=center.x-span*.5
		if start.y>ceiling:
			var clear:=maxf(radius,82.*unit)+10.*unit
			if center.x+clear+span<=size.x-margin:
				start=Vector2(center.x+clear,center.y+(ascent-descent)*.5)
			elif center.x-clear-span>=margin:
				start=Vector2(center.x-clear-span,center.y+(ascent-descent)*.5)
			else:
				start.y=center.y-clear-descent
		start.x=clampf(start.x,margin,size.x-margin-span)
		start.y=clampf(start.y,margin+ascent,ceiling)
	hud.draw_string_outline(font,start,text,HORIZONTAL_ALIGNMENT_CENTER,span,px,roundi(3.*unit),INK)
	hud.draw_string(font,start,text,HORIZONTAL_ALIGNMENT_CENTER,span,px,shade)
