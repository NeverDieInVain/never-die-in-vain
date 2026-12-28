extends "res://tools/loading_art/shoot.gd"
## Fixed-rate camera passes in the running free-flight map. See sado.md.
## Each shot interpolates between two pairs of points, heights above
## ground at the endpoints. Do not follow the terrain under a moving eye.
var aerial := false
var extension: Array[MeshInstance3D] = []

func _ready() -> void:
	process_priority = 10000
	super()


# Keep the same fine ground and sea rings as the player's free camera.
# At chart altitude, extend the last coarse ring over the outer capes
# and the water beyond. These copies live only in the capture scene.
func _process(dt: float) -> void:
	super(dt)
	if busy and cam != null and is_instance_valid(_main()) and "chase_cam" in _main():
		var m := _main()
		m.chase_cam.global_transform = cam.global_transform
		m.terrain_view.follow(Vector3.ZERO if aerial else cam.global_position+Game.origin)


func _outer_ring(parent: Node, factor: float) -> void:
	var ring := parent.rings[-1].duplicate() as MeshInstance3D
	ring.scale = Vector3(factor,1.0,factor)
	ring.position = Game.to_render(Vector3.ZERO)
	parent.add_child(ring)
	extension.append(ring)


func _point(m: Node, s: Dictionary, pos: Array) -> Vector3:
	if s.get("rel", "") == "start":
		return _place(m,s,pos)
	return Game.to_render(Vector3(pos[0],Terrain.height(pos[0],pos[2])+pos[1],pos[2]))


func _shoot(m: Node, s: Dictionary) -> void:
	if not "chase_cam" in m or not is_instance_valid(m.chase_cam):
		push_error("The free-flight scene did not load")
		get_tree().quit(1)
		return
	var proof := "--tour-proof" in OS.get_cmdline_user_args()
	var stills := "--tour-stills" in OS.get_cmdline_user_args()
	if vp == null:
		vp = SubViewport.new()
		vp.size = SIZE if stills else (Vector2i(1024,576) if proof else Vector2i(1920,1080))
		vp.msaa_3d = Viewport.MSAA_4X
		vp.positional_shadow_atlas_size = 4096
		add_child(vp)
		cam = Camera3D.new()
		cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		cam.near = 0.3
		cam.far = 24000.0
		vp.add_child(cam)
	var src: Camera3D = m.chase_cam if "chase_cam" in m else get_viewport().get_camera_3d()
	vp.world_3d = src.get_viewport().find_world_3d()
	cam.environment = src.environment
	aerial = s.get("near",0.4) >= 10
	if aerial and extension.is_empty():
		_outer_ring(m.terrain_view,2.0)
		for factor in [2.0,4.0,8.0]:
			_outer_ring(m.terrain_view.sea,factor)
	for ring in extension:
		ring.visible = aerial
	var descent := bool(s.get("descent",false))
	var normal_fog := 0.0
	if s.has("haze") or descent:
		var env := src.environment if src.environment != null else vp.world_3d.environment
		if env != null:
			cam.environment = env.duplicate()
			normal_fog = env.fog_density
			cam.environment.fog_density *= float(s.get("haze",1.0))
	cam.attributes = src.attributes
	cam.compositor = src.compositor
	cam.cull_mask = src.cull_mask
	cam.current = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if "hud" in m and m.hud != null:
		m.hud.visible = false

	var eye := _point(m,s,s.eye)
	var finish := _point(m,s,s.end)
	var target := _point(m,s,s.at)
	var aim := _point(m,s,s.aim)
	var count := (9 if descent else 3) if proof else (1 if stills else int(s.frames))
	var settle := 10 if proof else 22
	cam.fov = s.fov
	cam.near = float(s.get("near",0.4))
	cam.far = float(s.get("far",24000.0))
	# The island approach needs sharp detail as it crosses several terrain LODs.
	vp.use_taa = not descent
	for k in count:
		var u := float(s.get("still",0.5)) if stills else float(k)/maxi(1,count-1)
		# Ease slightly while retaining forward motion on either side of a cut.
		u = lerpf(u,smoothstep(0.0,1.0,u),0.19)
		var camera_at := eye.lerp(finish,u)
		var look := target.lerp(aim,u)
		if descent:
			# Ease in log distance so the last kilometre gets time on screen.
			# Centre the coastline early, then flatten out over the sea wall.
			var progress := smoothstep(0.10,1.03,u)
			var ratio := maxf(1.01,eye.y-finish.y+250.0)/250.0
			var approach := (1.0-pow(ratio,-progress))/(1.0-1.0/ratio)
			camera_at = eye.lerp(finish,approach)
			look = target.lerp(aim,approach)
			var altitude := camera_at.y + Game.origin.y
			var close := 1.0-smoothstep(240.0,5900.0,altitude)
			aerial = altitude > 3600.0
			for ring in extension:
				ring.visible = aerial
			cam.near = lerpf(0.8,float(s.near),1.0-close)
			if cam.environment != null:
				cam.environment.fog_density = normal_fog * lerpf(float(s.haze),0.67,pow(close,3.0))
		for i in (settle if k == 0 or proof else 1):
			await get_tree().process_frame
			cam.global_position = camera_at
			cam.look_at(look)
			src.global_transform = cam.global_transform
			await RenderingServer.frame_post_draw
		var frame := vp.get_texture().get_image()
		var path := out.path_join(str(s.n))
		var err: Error
		if stills:
			err = frame.save_png(path+".png")
		elif proof:
			err = frame.save_png(path+"_%d.png"%k)
		else:
			err = frame.save_jpg(path+"_%04d.jpg"%k,0.97)
		if err != OK:
			push_error("Could not write "+path+": "+error_string(err))
			get_tree().quit(1)
			return
		wall_t0 = Time.get_ticks_msec()
	print("TOUR ",s.n," ",count," frames")
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	busy = false
