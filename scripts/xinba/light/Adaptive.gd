extends RefCounted
## Scene-local frame governor. Works on the world SubViewport, never the UI
## or any persistent graphics options. Leave deliberate frame caps alone.
const LIMIT=1000./70.
const KEYS=[&"mesh_lod_threshold",&"scaling_3d_mode",&"scaling_3d_scale",&"msaa_3d",&"screen_space_aa"]
var baseline:={}
var applied:={}
var stage:=0
var blocked:=false
var last:=0
var avg:=0.
var pressure:=0.
var headroom:=0.
var grace:=1.65
var live:=0.
var window_size:=Vector2i.ZERO

func reset(vp):
	if is_instance_valid(vp):
		for k in KEYS:
			if applied.has(k) and vp.get(k)==applied[k] and baseline.has(k):
				vp.set(k,baseline[k])
	baseline.clear()
	applied.clear()
	stage=0
	last=0
	pressure=0.
	headroom=0.
	avg=0.

func configure(vp,level:int):
	if not baseline:
		for k in KEYS:baseline[k]=vp.get(k)
	if not level:
		reset(vp)
		grace=4.
		print("LIGHT native restored")
		return
	var values=baseline.duplicate()
	values.mesh_lod_threshold=maxf(values.mesh_lod_threshold,3.0 if level==1 else 4.0)
	if level==2:
		values.scaling_3d_mode=Viewport.SCALING_3D_MODE_FSR
		values.scaling_3d_scale=.76
		values.msaa_3d=Viewport.MSAA_DISABLED
		values.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA
	for k in KEYS:
		if vp.get(k)!=values[k]:
			vp.set(k,values[k])
			applied[k]=vp.get(k)
	stage=level
	grace=1.25
	headroom=0.
	pressure=0.
	avg=0.
	print("LIGHT adaptive ",stage," ",vp.size," scale ",vp.scaling_3d_scale," msaa ",vp.msaa_3d," lod ",vp.mesh_lod_threshold)

func sample(vp):
	if blocked:return
	if last==0:
		if vp.use_xr or vp.size.x<2450 or not is_equal_approx(vp.scaling_3d_scale,1.) or vp.scaling_3d_mode!=Viewport.SCALING_3D_MODE_BILINEAR or vp.use_taa or (Engine.max_fps>0 and Engine.max_fps<72):
			blocked=true
			return
		if DisplayServer.window_get_vsync_mode()!=DisplayServer.VSYNC_DISABLED and DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())<72.:
			blocked=true
			return
		last=Time.get_ticks_usec()
		window_size=vp.size
		return
	var now:=Time.get_ticks_usec()
	var ms:=(now-last)*.001
	last=now
	if ms<=0. or ms>=95.:return
	var seconds:=ms*.001
	live+=seconds
	if live>.35:
		live=0.
		var override_detected:bool=window_size!=vp.size or vp.use_xr or vp.use_taa or (Engine.max_fps>0 and Engine.max_fps<72)
		for k in KEYS:
			if applied.has(k) and vp.get(k)!=applied[k]:override_detected=true
		if not stage and (not is_equal_approx(vp.scaling_3d_scale,1.) or vp.scaling_3d_mode!=Viewport.SCALING_3D_MODE_BILINEAR):override_detected=true
		if override_detected:
			reset(vp)
			blocked=true
			return
	if grace>0.:
		grace-=seconds
		return
	avg=clampf(ms,2.,32.) if avg==0. else lerpf(avg,clampf(ms,2.,32.),minf(seconds*4.25,1.))
	# A few stalls (compiling shaders or spawning a wave) cannot trigger a switch.
	pressure=maxf(0.,pressure+(seconds if avg>LIMIT else -2.*seconds))
	headroom=maxf(0.,headroom+(seconds if avg<(11.75 if stage==1 else 9.20) else -3.*seconds))
	if stage<2 and pressure>.86:
		configure(vp,2 if stage==1 or avg>16. else 1)
	elif stage>0 and headroom>6.:
		configure(vp,stage-1)
