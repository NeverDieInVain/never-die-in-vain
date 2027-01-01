extends Node
## Lighting is local to the 3-D viewport. Only our own profile is persisted.
const PREFS:="user://xinba_light.cfg"
const TIERS:=["soft","field","ultra"]
var supported:=false
var active:=false
var profile:="field"
var scene
var sun
var vp
var env
var cool
var screen
var screen_mat
var frames:=0
var applied:=false
var snapshot:=[]
var uniforms:=[]
var managed:={}
var material_set:={}
var night:=false
var wet:=0.
var rain_amount:=0.
var weather_id:=""
var volume:={}
var volume_written:={}
var volume_mix:=-1.
var outside:=1.
var hive
var native_dir:=Vector3.UP
var sun_dir:=Vector3.UP
var source:={}
var last:={}
var _last_mech:=0
var shader
var noise
var time:=0.
var auto_scale:=true
var governor
var early:=false # set up in the first frame, to be done again from the settled weather
var keys_known:={} # material -> its uniforms' names, from the first setting up to the second (reading them also fills in their defaults)
const FrameGovernor=preload("res://scripts/xinba/light/Adaptive.gd")
func _ready():
	var folder="res://xinba".path_join("XinbaLight")
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		active=false
		set_process(false)
		set_process_input(false)
		return
	supported=true
	process_priority=840
	var cfg=ConfigFile.new()
	if cfg.load(folder.path_join("profile.cfg"))==OK:
		profile=str(cfg.get_value("light","profile","field"))
		auto_scale=cfg.get_value("light","adaptive",true)==true
	var prefs:=ConfigFile.new()
	if prefs.load(PREFS)==OK:
		profile=str(prefs.get_value("light","profile",profile))
		if prefs.has_section_key("light","enabled"): # (on or off is the game's own setting now: a choice made before it moves there)
			if get_node("/root/Game").get_setting("gameplay","xinba_light",null)==null:
				get_node("/root/Game").save_setting("gameplay","xinba_light",prefs.get_value("light","enabled",true)==true)
			prefs.erase_section_key("light","enabled")
			prefs.save(PREFS)
	active=XinbaLighting.saved()
	for a in OS.get_cmdline_user_args(): # (tests: --xb-light=off|soft|field|ultra for a run, not saved)
		if a.begins_with("--xb-light="):
			active=a.get_slice("=",1)!="off"
			if active:profile=a.get_slice("=",1)
	if profile not in TIERS:profile="field"
	shader=load("res://scripts/xinba/light/Sunlight.gdshader")
	var f=FastNoiseLite.new()
	f.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	f.frequency=.013
	f.fractal_octaves=5
	f.fractal_gain=.54
	f.seed=1571
	noise=NoiseTexture2D.new()
	noise.width=512
	noise.height=512
	noise.seamless=true
	noise.generate_mipmaps=true
	noise.noise=f
	print("LIGHT ready | Alt+F7 on/off | ",profile," enabled ",active)
func get_profile()->String:return profile
func is_enabled()->bool:return supported and active
func is_supported()->bool:return supported
func _save():
	var cfg:=ConfigFile.new()
	get_node("/root/Game").save_setting("gameplay","xinba_light",active) # (SETTINGS > MOD SETTINGS > XINBA'S LIGHTING)
	cfg.set_value("light","profile",profile)
	if cfg.save(PREFS)!=OK:push_warning("Xinba Light | Could not save local graphics preference")
func _exit_tree():
	restore()
func _input(event):
	if event is InputEventKey and event.pressed and not event.echo and event.alt_pressed and event.keycode==KEY_F7:
		set_enabled(not active)
		get_viewport().set_input_as_handled()
func set_profile(which:String):
	if not supported or which not in TIERS or (which==profile and active):return
	restore()
	profile=which
	active=true
	_save()
func set_enabled(on:bool):
	if not supported or on==active:return
	restore()
	active=on
	_save()
	print("LIGHT ",("enabled" if active else "disabled"))
func trial(on:bool): # (not saved: XinbaLighting.trial)
	if not supported or on==active:return
	restore()
	active=on
func change(obj,prop:String,value):
	var original=obj.get(prop)
	if original==value:return
	obj.set(prop,value)
	snapshot.append([weakref(obj),prop,original,obj.get(prop)])
func param(mat,key:String,value):
	var old=mat.get_shader_parameter(key)
	if old is Vector3 and value is Color:value=Vector3(value.r,value.g,value.b) # (a plain vec3 in the shader)
	if old==null or old==value:return
	mat.set_shader_parameter(key,value)
	uniforms.append([weakref(mat),key,old,mat.get_shader_parameter(key)])
func restore():
	_reset_rain()
	if governor:
		governor.reset(vp)
		governor=null
	if is_instance_valid(screen):
		screen.visible=false
		screen.queue_free()
	if is_instance_valid(cool):
		cool.visible=false
		cool.queue_free()
	for row in snapshot:
		var node=row[0].get_ref()
		if not is_instance_valid(node) or (node is Node and not node.is_inside_tree()):continue
		if node.get(row[1])==row[3]:node.set(row[1],row[2])
	for row in uniforms:
		var mat=row[0].get_ref()
		if is_instance_valid(mat) and mat.get_shader_parameter(row[1])==row[3]:mat.set_shader_parameter(row[1],row[2])
	if is_instance_valid(sun) and sun.is_inside_tree():
		for key in last:
			if sun.get(key)==last[key]:sun.set(key,source[key])
	for v in [snapshot,uniforms,managed,material_set,source,last]:v.clear()
	frames=0
	scene=null
	vp=null
	cool=null
	sun=null
	env=null
	screen=null
	screen_mat=null
	applied=false
	hive=null
	outside=1.
	rain_amount=0.
	wet=0.
	_last_mech=0
func _rain(w)->float:
	if not w:return 0.
	if w.get("rain")!=null:return clampf(float(w.get("rain")),0.,1.)
	return .7 if str(w.get("sky_name")) in ["rain","storm","dusk_rain"] else 0.
# A single native Forward+ volume is shared by all lights in the world.
# Keep a separate snapshot because K21 fades this pass while entering cover.
func _reset_rain():
	if is_instance_valid(env):
		for k in volume:
			if env.get(k)==volume_written.get(k):env.set(k,volume[k])
	volume.clear()
	volume_written.clear()
	volume_mix=-1.
func _volume_set(k:String,v):
	if not volume.has(k):volume[k]=env.get(k)
	elif env.get(k)!=volume_written[k]:volume[k]=env.get(k)
	env.set(k,v)
	volume_written[k]=env.get(k)
func _weather_volume():
	if rain_amount<=.01:return
	if outside<=.001:
		if volume:_reset_rain()
		return
	if volume_mix==outside and (frames%20!=0 or (env.volumetric_fog_enabled and env.volumetric_fog_density==volume_written.get("volumetric_fog_density"))):return
	var strength:=smoothstep(0.,.95,rain_amount)
	var reach:float={"soft":480.,"field":910.,"ultra":1280.}[profile]
	var depth:float={"soft":.46,"field":.87,"ultra":1.19}[profile]
	if volume.is_empty():
		_volume_set("volumetric_fog_length",reach)
		_volume_set("volumetric_fog_detail_spread",1.65)
		_volume_set("volumetric_fog_albedo",Color(.77,.80,.82))
		_volume_set("volumetric_fog_anisotropy",.18)
		_volume_set("volumetric_fog_emission",Color(.54,.57,.59))
		_volume_set("volumetric_fog_emission_energy",.028 if night else .42)
		_volume_set("volumetric_fog_ambient_inject",.13 if night else .31)
		_volume_set("volumetric_fog_sky_affect",.46)
		_volume_set("volumetric_fog_temporal_reprojection_enabled",true)
		_volume_set("volumetric_fog_temporal_reprojection_amount",.64)
	_volume_set("volumetric_fog_density",outside*strength*depth/reach)
	_volume_set("volumetric_fog_enabled",true)
	volume_mix=outside
# The mission's first frame, before the game's warm-up (XinbaMake.light_up). Left to _process if anything isn't there yet.
func begin(main):
	if not active or applied or "--xb-light-late" in OS.get_cmdline_user_args():return
	if not main.get("world_vp") is SubViewport or not main.get("sun") is DirectionalLight3D or not main.get("env") is Environment:return
	if not is_instance_valid(main.get("player")) or not is_instance_valid(main.get("player_model")):return
	if main.world_vp.use_xr or not main.world_vp.get_camera_3d():return
	vp=main.world_vp
	scene=main
	env=scene.env
	sun=scene.sun
	early=true
	setup()

func _process(dt):
	if not active:return
	var main=get_tree().current_scene
	if applied and (not is_instance_valid(scene) or scene!=main or not is_instance_valid(sun) or scene.get("sun")!=sun or scene.get("env")!=env or not is_instance_valid(vp) or scene.get("world_vp")!=vp or vp.use_xr):restore()
	if applied and frames%24==0:
		var w=scene.get("weather")
		if weather_id!=str(w.get("sky_name") if w else "") or absf(_rain(w)-rain_amount)>.035:restore()
	if not is_instance_valid(main) or not main.is_node_ready() or not main.has_method("my_tsf"):return
	if early:
		if not applied:early=false
		else:
			frames+=1
			if frames<7:return
			# What it wrote then came from a sky the mission hadn't set yet: undone and done again, as he had it, now
			# with every pipeline made and every material known.
			early=false
			restore()
			frames=6
	if not applied:
		if not main.get("world_vp") is SubViewport or not main.get("sun") is DirectionalLight3D or not main.get("env") is Environment:return
		if not is_instance_valid(main.get("player")) or not is_instance_valid(main.get("player_model")):return
		vp=main.world_vp
		if vp.use_xr or not vp.get_camera_3d():return
		frames+=1
		if frames<7:return
		scene=main
		env=scene.env
		sun=scene.sun
		setup()
	if not applied:return
	frames+=1
	time=fmod(time+dt,16000.)
	if governor:governor.sample(vp)
	# Optional K21 integration. Fade surface weather during the tunnel
	# transition. Never alter local beacons, sensor marks or flight controls.
	if frames%18==8 and not is_instance_valid(hive):
		hive=scene.get_node_or_null("K21Sortie/K21Hive")
	var below=is_instance_valid(hive) and hive.get("_interior_view")==true
	outside=move_toward(outside,0. if below else 1.,dt*2.5)
	_weather_volume()
	update_sun()
	var model=scene.get("player_model")
	if is_instance_valid(model) and model.get_instance_id()!=_last_mech:
		_last_mech=model.get_instance_id()
		coat(model)
	var cam=vp.get_camera_3d()
	if is_instance_valid(screen_mat) and is_instance_valid(cam):
		var offset:=Vector3.ZERO
		var p=scene.get("player")
		if is_instance_valid(p) and p.get("pos") is Vector3 and is_instance_valid(model) and model.is_inside_tree():
			offset=p.pos-model.global_position
		screen_mat.set_shader_parameter("origin",offset)
		screen_mat.set_shader_parameter("clock",time)
		screen_mat.set_shader_parameter("sun_dir",sun_dir)
		screen_mat.set_shader_parameter("day",outside*clampf(float(source.get("light_energy",1.)),0.,1.) if not night else 0.)
		screen_mat.set_shader_parameter("rain",rain_amount*outside)
		screen.visible=outside>.001 and not vp.use_xr
func setup():
	var t0:=Time.get_ticks_usec()
	applied=true
	if auto_scale and profile=="field":governor=FrameGovernor.new()
	var weather=scene.get("weather")
	var sky=str(weather.get("sky_name") if weather else "")
	weather_id=sky
	rain_amount=_rain(weather)
	wet=rain_amount
	if sky in ["overcast","fog"]:wet=maxf(.57,wet)
	hive=scene.get_node_or_null("K21Sortie/K21Hive")
	if is_instance_valid(hive) and hive.get("_interior_view")==true:outside=0.
	night="night" in sky or sun.light_energy<.17
	var soft=profile=="soft"
	var ultra=profile=="ultra"
	# Keep light direction and shadows anchored in world space. Let the weather
	# system retain its live exposure changes, lightning and warning flashes.
	native_dir=sun.global_basis.z.normalized()
	sun_dir=native_dir
	if not night and wet<.4:
		var v=Vector3(native_dir.x-.30,.403,native_dir.z*.76).normalized()
		change(sun,"global_basis",Basis.looking_at(-v,Vector3.UP))
		sun_dir=sun.global_basis.z.normalized()
	change(sun,"shadow_enabled",not night)
	change(sun,"directional_shadow_mode",DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if not soft else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	change(sun,"directional_shadow_max_distance",1480. if ultra else (465. if soft else 880.))
	change(sun,"directional_shadow_split_1",.21 if soft else .065)
	change(sun,"directional_shadow_split_2",.19)
	change(sun,"directional_shadow_split_3",.485)
	change(sun,"directional_shadow_blend_splits",true)
	change(sun,"directional_shadow_fade_start",.74)
	change(sun,"directional_shadow_pancake_size",240.)
	change(sun,"shadow_bias",.035)
	change(sun,"shadow_normal_bias",1.25)
	change(sun,"shadow_blur",1.32 if not soft else 1.1)
	change(sun,"shadow_opacity",lerpf(.94,.58,wet))
	change(sun,"light_specular",1.10)
	if ultra:change(sun,"light_angular_distance",.42)
	change(env,"ssao_enabled",true)
	change(env,"ssao_radius",3.15)
	change(env,"ssao_intensity",2.85)
	change(env,"ssao_power",1.75)
	change(env,"ssao_detail",.62)
	change(env,"ssao_horizon",.041)
	change(env,"ssao_light_affect",.48)
	change(env,"ssao_sharpness",.94)
	if ultra:
		change(env,"ssil_enabled",true)
		change(env,"ssil_radius",4.6)
		change(env,"ssil_intensity",.45)
		change(env,"ssil_sharpness",.92)
	if EnvFx.outside:EnvFx.set_outside(env,true) # (on foot: both off until the cockpit again)
	if not night:
		change(env,"ambient_light_color",Color(.50,.647,.853).lerp(Color(.57,.655,.77),wet))
		change(env,"ambient_light_energy",lerpf(.55,.69,wet))
		change(env,"ambient_light_sky_contribution",.38)
		change(env,"tonemap_exposure",lerpf(.953,1.018,wet))
		change(env,"tonemap_white",3.48)
		change(env,"fog_light_color",Color(.654,.735,.817).lerp(Color(.52,.589,.687),wet))
		change(env,"fog_sun_scatter",.46)
		change(env,"fog_aerial_perspective",.72)
	change(env,"glow_enabled",true)
	change(env,"glow_intensity",.37 if night else .49)
	change(env,"glow_hdr_threshold",1.25 if night else 1.12)
	change(env,"glow_hdr_scale",1.65)
	change(env,"glow_bloom",.012)
	change(env,"adjustment_enabled",true)
	change(env,"adjustment_contrast",1.025 if night else lerpf(1.12,1.062,wet))
	change(env,"adjustment_saturation",lerpf(1.015 if night else .965,.71,rain_amount))
	cool=DirectionalLight3D.new()
	cool.name="XinbaBounce"
	cool.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	cool.light_color=Color(.685,.818,1.)
	cool.light_specular=1.75
	cool.shadow_enabled=false
	cool.light_volumetric_fog_energy=0.
	vp.add_child(cool)
	cool.global_basis=Basis.looking_at(Vector3(sun_dir.x,-.23,sun_dir.z).normalized(),Vector3.UP)
	for root in [scene.get("terrain_view"),scene.get("skystyle"),scene.get("world_root")]:
		if not is_instance_valid(root):continue
		coat(root)
	if shader:
		screen=MeshInstance3D.new()
		screen.name="XinbaAtmosphere"
		screen.mesh=QuadMesh.new()
		screen.mesh.size=Vector2(2,2)
		screen.extra_cull_margin=16384.
		screen.ignore_occlusion_culling=true
		screen.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		screen_mat=ShaderMaterial.new()
		screen_mat.shader=shader
		screen_mat.render_priority=-119
		screen_mat.set_shader_parameter("turbulence",noise)
		screen_mat.set_shader_parameter("rain",rain_amount)
		screen_mat.set_shader_parameter("nightfall",night)
		screen_mat.set_shader_parameter("quality",0 if soft else 2 if ultra else 1)
		screen.material_override=screen_mat
		vp.add_child(screen)
	if not early:keys_known.clear()
	print("LIGHT active ",profile," ",vp.size," sky ",sky," sun ",sun.light_energy," ",native_dir," -> ",sun_dir," shaders ",material_set.size()," casters ",managed.size()," in %.1f ms"%((Time.get_ticks_usec()-t0)*.001))
func update_sun():
	for key in ["light_color","light_energy"]:
		var curr=sun.get(key)
		if not last.has(key) or curr!=last[key]:
			source[key]=curr
			var next
			if key=="light_color":next=curr*Color(1.,.974,.920).lerp(Color.WHITE,wet) if not night else curr
			else:next=curr*(lerpf(1.68,1.14,wet) if not night else 1.05)
			sun.set(key,next)
			last[key]=sun.get(key)
	cool.light_energy=(minf(.43,float(source.get("light_energy",.5))*.352) if not night else .047)*lerpf(.25,1.,outside)
func coat(root):
	for mi in root.find_children("*","MeshInstance3D",true,false):
		if not mi.mesh or not mi.mesh.get_surface_count():continue
		var mat=mi.get_active_material(0)
		if mat==null:continue
		var suit:=false
		if mat is ShaderMaterial:
			var ident=mat.get_instance_id()
			if not material_set.has(ident):
				var params={}
				if keys_known.has(ident):params=keys_known[ident]
				else:
					for p in mat.get_property_list():
						if str(p.name).begins_with("shader_parameter/"):params[str(p.name).trim_prefix("shader_parameter/")]=true
					if early:keys_known[ident]=params
				material_set[ident]=tune(mat,params)
			suit=material_set[ident]
		if suit and mi.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			change(mi,"cast_shadow",GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
			managed[mi.get_instance_id()]=true
func tune(mat,params:Dictionary)->bool:
	if params.has("hot_rough") and params.has("metal_gain"):
		param(mat,"gloss",1.21)
		param(mat,"hot_rough",.42)
		param(mat,"metal_gain",1.56)
		param(mat,"surf_k",1.5)
		param(mat,"panel_k",.23)
		return true
	if params.has("roughness_k") and params.has("metallic_k"):
		param(mat,"metallic_k",.32)
		param(mat,"roughness_k",.59)
		param(mat,"specular_k",.46)
		return true
	if params.has("lit_shadow"):
		for key in ["lit_shadow","lit_amb","lit_share","lit_lights","rl_k","sun_dir","wet"]:
			if OS.has_environment("XBLAB"):print("LIGHT ground ",key," ",mat.get_shader_parameter(key))
		if mat.get_shader_parameter("lit_shadow") is bool:param(mat,"lit_shadow",true)
		else:param(mat,"lit_shadow",.55)
		param(mat,"sun_dir",sun_dir)
		param(mat,"rl_k",1.69)
	if params.has("range_dark") and not night:
		param(mat,"contrast",1.52)
		param(mat,"mist_k",.89)
		param(mat,"range_dark",1.1)
		param(mat,"near_lit",Color(.39,.52,.58))
		param(mat,"near_sh",Color(.13,.236,.39))
		param(mat,"mid_lit",Color(.52,.628,.74))
		param(mat,"mid_sh",Color(.198,.32,.467))
		param(mat,"far_lit",Color(.673,.76,.887))
		param(mat,"far_sh",Color(.387,.508,.688))
		param(mat,"light_tint",Color(1.,.965,.915).lerp(Color(.863,.9,.972),wet))
		param(mat,"haze_k",.88)
		param(mat,"sun_dir",sun_dir)
	if params.has("shade_tint") and params.has("clouds") and not night:
		param(mat,"shade_tint",Color(.60,.727,.915).lerp(Color(.675,.75,.81),wet))
		param(mat,"lit_col",Color(1.,.969,.9).lerp(Color(.748,.794,.845),wet))
		param(mat,"away_col",Color(.814,.89,.996).lerp(Color(.534,.657,.8),wet))
		param(mat,"sun_dir",sun_dir)
	return params.has("roughness_v") or (params.has("dk_col") and params.has("lt_col"))

