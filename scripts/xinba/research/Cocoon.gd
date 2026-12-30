extends Control
## One instance belongs to the local pilot, across remounts. Discard its
## per-sortie state only when NDIV changes the mission scene.
const XT := preload("res://scripts/xinba/xinba_text.gd")
const Sensor := preload("res://scripts/xinba/research/CocoonSense.gd")
var sensor := Sensor.new()
var owner_pilot
var sid := 0
var active_id := ""
var fitted := false
var active := false
var _hud:Control
var _lore:=false
const READY_TINT:=Color(3.1,.23,.26)
var _instruments:Dictionary={}
# Two native draw lists mix flight/weapons with damage and fuel. Tint the
# commands in those lists only, keeping the game's colours inside the gauges.
const PANEL_SHADER:="""
shader_type canvas_item;
uniform vec2 extent;
uniform vec4 status_box;
uniform vec4 extra_box;
uniform vec3 tint;
bool in_box(vec2 p, vec4 box) {
	return all(greaterThanEqual(p, box.xy)) && all(lessThan(p, box.zw));
}
void fragment() {
	vec2 p = SCREEN_UV * extent;
	if (!in_box(p, status_box) && !in_box(p, extra_box)) {
		COLOR.rgb *= tint;
	}
}
"""
var _masks:Dictionary={}
var _panel_shader:Shader
var _layout:=Vector3.ZERO
var _map:Control
var _map_open:=false
var fuel_target:Node
var last_sample := 0.0
var dashed := 0
var prior_dash := -1
var last_threat := ""
var label_font: Font
var _strike_source:Node
var _strike_callback:=Callable()
var _strike_flags:=0

func _ready()->void:
	owner_pilot=get_parent()
	process_priority=8000
	set_process(false)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	process_mode=Node.PROCESS_MODE_PAUSABLE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label_font=owner_pilot.board.bold
	set_process_input(false)
	hide()

func _exit_tree()->void:
	_restore_roll()
	_stop()

# The 0.7.10 local strike listener starts cockpit flash, whiteout and
# camera trauma even if the shield receiver already prevented the kill.
# Gate only this listener. Charge cues, the world beam and the other
# listeners on the same signal must continue without any interruption.
func _restore_strike()->void:
	if is_instance_valid(_strike_source):
		if _strike_source.is_connected(&"strike",_local_strike):
			_strike_source.disconnect(&"strike",_local_strike)
		if _strike_callback.is_valid() and not _strike_source.is_connected(&"strike",_strike_callback):
			_strike_source.connect(&"strike",_strike_callback,_strike_flags)
	_strike_source=null
	_strike_callback=Callable()

func _bind_strike(sc)->void:
	var source=sc.get("lasers")
	if is_instance_valid(_strike_source) and _strike_source==source:return
	_restore_strike()
	if not is_instance_valid(source) or not source.has_signal(&"strike"):return
	var listener:=Callable(sc,&"_on_strike")
	for link in source.get_signal_connection_list(&"strike"):
		if link.callable!=listener:continue
		if source.connect(&"strike",_local_strike)!=OK:return
		_strike_callback=listener
		_strike_source=source
		_strike_flags=int(link.flags)
		source.disconnect(&"strike",listener)
		return

func _local_strike(site:Vector3)->void:
	if not _strike_callback.is_valid():return
	var sc:=_strike_callback.get_object()
	if sc==get_tree().current_scene and sc.get_instance_id()==sid:
		var p=sc.get("player")
		if is_instance_valid(p) and p.alive and p.phase=="mech":
			if block_beam(p,site,false):return
	_strike_callback.call(site)

func _instrument(layer:CanvasItem)->void:
	if not is_instance_valid(layer) or _instruments.has(layer):return
	_instruments[layer]=layer.modulate
	layer.modulate*=READY_TINT

func _draw_glow()->void:
	# The old wash belongs behind the HUD, never over the radio image.
	if active and visible and not _map_open and is_instance_valid(_hud):
		_hud.draw_rect(Rect2(Vector2.ZERO,_hud.size),Color(1.,.04,.04,.025))

func _panel(layer:Control,part:int)->void:
	if not is_instance_valid(layer) or layer.material!=null:return
	if _panel_shader==null:
		_panel_shader=Shader.new()
		_panel_shader.code=PANEL_SHADER
	var mat:=ShaderMaterial.new()
	mat.shader=_panel_shader
	mat.set_shader_parameter("tint",Vector3(READY_TINT.r,READY_TINT.g,READY_TINT.b))
	_masks[part]=[layer,mat]
	layer.material=mat

func _layout_panels()->void:
	if _masks.is_empty():return
	var w:=_hud.size.x
	var h:=_hud.size.y
	var fan:bool=_hud.get("fan")==true
	var lore:bool=_hud.get("lore")==true
	var layout:=Vector3(w,h,2.0 if lore else (1.0 if fan else 0.0))
	if _layout==layout:return
	_layout=layout
	# Coordinates in 0.7.12 HUD units, following _gauges(), right_col()
	# and DamageHolo.panel_rect(). Standard and FAN use different corners.
	for part in _masks:
		var mat:ShaderMaterial=_masks[part][1]
		var box:=Vector4.ZERO
		var extra:=Vector4.ZERO
		if part==0:
			if fan:
				var y:=344.0 if lore else 216.0
				box=Vector4(w-405.,28. if lore else y-17.,w,y+50.)
				extra=Vector4(w-257.,y+143.,w-127.,y+179.)
			else:
				box=Vector4(48.,h*.5+67.,420.,h*.5+133.)
		else:
			box=Vector4(w-418.,24.,w,292. if lore else 202.) if fan else Vector4(w-346.,h-201.,w,h-20.)
			extra=Vector4(w*.5-310.,h-182.,w*.5+310.,h-52.)
		mat.set_shader_parameter("extent",_hud.size)
		mat.set_shader_parameter("status_box",box)
		mat.set_shader_parameter("extra_box",extra)

func _ready_hud(hud:Control)->void:
	_hud=hud
	hud.draw.connect(_draw_glow)
	_map=hud.get("tac") as Control
	if is_instance_valid(_map):_map.visibility_changed.connect(_map_changed)
	_map_changed()

func _map_changed()->void:
	if not is_instance_valid(_hud):return
	# TacMap stays visible through its closing animation. Suspend only
	# the display, without touching the charge or the strike interceptor.
	_map_open=is_instance_valid(_map) and _map.visible
	_clear_colors()
	if not _map_open:
		var panels=_hud.get("_statics")
		if panels is Array and panels.size()==4:
			for i in [0,3]:_panel(panels[i],i)
		_layout_panels()
		for key in [&"_over",&"card"]:_instrument(_hud.get(key))
	_hud.queue_redraw()
	queue_redraw()

func _clear_colors()->void:
	for entry in _masks.values():
		var layer=entry[0]
		if is_instance_valid(layer) and layer.material==entry[1]:layer.material=null
	_masks.clear()
	_layout=Vector3.ZERO
	for layer in _instruments:
		if not is_instance_valid(layer):continue
		# The native controls card can animate its opacity during a charge.
		var original:Color=_instruments[layer]
		var current:Color=layer.modulate
		if current.is_equal_approx(Color(original*READY_TINT,current.a)):
			layer.modulate=Color(original,current.a)
	_instruments.clear()

func _clear_effect(exhausted:=false)->void:
	# An already launched dodge can still cancel its own beam.
	if not exhausted:_pending_beams.clear()
	if _pending_beams.is_empty():_restore_strike()
	if is_instance_valid(_map) and _map.visibility_changed.is_connected(_map_changed):
		_map.visibility_changed.disconnect(_map_changed)
	_map=null
	_map_open=false
	if is_instance_valid(_hud) and _hud.draw.is_connected(_draw_glow):
		_hud.draw.disconnect(_draw_glow)
		_hud.queue_redraw()
	_clear_colors()
	if is_instance_valid(fuel_target):fuel_target.remove_meta(&"xb_cocoon_active")
	_hud=null
	fuel_target=null

func _apply_effect(hud,p)->void:
	if not is_instance_valid(_hud) or _hud!=hud or fuel_target!=p:
		# A fresh charge or replacement HUD can overlap the previous beam.
		_clear_effect(fuel_target==null or fuel_target==p)
		fuel_target=p
		p.set_meta(&"xb_cocoon_active",true)
		if hud is Control:_ready_hud(hud)
	_layout_panels()
	# Bind at activation, including unshielded aircraft and pilots who
	# cannot dash. If a repair replaces the receiver, bind that one too.
	var sc=p.get_parent()
	_bind_strike(sc)
	var receiver=sc.get("shield")
	if is_instance_valid(receiver) and p.has_method("_xb_bind_interceptor"):
		p._xb_bind_interceptor(sc,receiver)
	if is_instance_valid(owner_pilot.attack_bonus) and is_instance_valid(sc.get("world_root")):
		owner_pilot.attack_bonus.watch_actors(sc)

func _stop(exhausted:=false)->void:
	_clear_effect(exhausted)
	active=false
	last_sample=0.
	prior_dash=-1
	sensor.reset()
	set_process_input(false)
	# spend() redraws the blue counter immediately, without a blank frame.
	if not exhausted:hide()

func _ready_mech(sc,p)->bool:
	return not owner_pilot.results and not get_tree().paused and is_instance_valid(p) and p.alive and p.phase=="mech" and p.input_enabled and not p.locked_out and not sc.get("paused") and not owner_pilot.board.expanded

# All progress belongs to this pilot's sortie. Read the personal score even
# while armed so neither the excess of a salvo nor kills during protection
# can roll into the next charge. Never use squad or mission totals.
var goal:=100
var progress:=0
var high_water:=0
# Game.stats outlives the scene. A nonzero first sample can still be the
# previous debrief, even if the player is already in the new mech.
var _last_native:=0
var _opening:=true
var _seen_opening:=false

func _observe_native()->void:
	var slot:int=owner_pilot.net.my_slot
	if slot<=0:return
	var score:=int(owner_pilot.game.stats.get(slot,{}).get("kills",0))
	if _opening:
		if owner_pilot.sortie!=sid or owner_pilot.results:return
		# An empty row is the normal zero-kill start. If we join with
		# kills, confirm the opening value on the next physics tick.
		if score>0 and (not _seen_opening or score==_last_native):
			_seen_opening=true
			return
		_opening=false
	_last_native=score

func _kills()->int:
	var slot:int=owner_pilot.net.my_slot
	if slot<=0:return 0
	var personal:=0 if _opening else _last_native
	# Per-class messages can arrive ahead of game.stats on a guest.
	# They refer to the same kills. Never sum the two sources together.
	var tally=owner_pilot.tally
	if tally!=null and tally.scene==get_tree().current_scene and tally.totals.has(slot):
		var total:=0
		for n in tally.totals[slot]:total+=int(n)
		personal=maxi(personal,total)
	return personal

func _score(eligible:bool)->void:
	_observe_native()
	var now:=_kills()
	if now<=high_water:return
	var delta:=now-high_water
	high_water=now
	if not eligible or active:return
	progress=mini(goal,progress+delta)
	active=progress==goal
	queue_redraw()

func spend(p)->bool:
	if not active or not is_instance_valid(p) or p!=fuel_target:return false
	_score(false)
	goal=mini(300,goal+100)
	progress=0
	_stop(true)
	queue_redraw()
	return true

func block_beam(p,point:Vector3,heavy:bool)->bool:
	if evaded_beam(p,point,heavy):return true
	if not active or p!=fuel_target:return false
	# The shield and cockpit listeners may both receive this strike.
	# Preserve a match only for that beam, never a blanket invulnerability.
	_remember_beam(p.get_parent(),p,heavy,point)
	return spend(p)

func _physics_process(dt:float)->void:
	var sc=get_tree().current_scene
	if not is_instance_valid(sc):
		_stop()
		return
	if sid!=sc.get_instance_id():
		_stop()
		sid=sc.get_instance_id()
		active_id=""
		goal=100
		progress=0
		high_water=0
		_opening=true
		_seen_opening=false
		queue_redraw()
		dashed=0
		fitted=false
		last_threat=""
	if not sc.has_method("my_tsf") or not sc.is_node_ready():return
	var model=sc.get("player_model")
	if not is_instance_valid(model):
		_score(false)
		if active or visible:_stop()
		return
	var k:=str(model.style_id())
	if k!=active_id:
		_stop()
		active_id=k
		fitted=owner_pilot.account.cocoon_unlocked(owner_pilot.account.key_for(k))
		queue_redraw()
	var p=sc.get("player")
	var eligible:bool=fitted and is_instance_valid(p) and p.alive and p.phase=="mech" and p.slot==owner_pilot.net.my_slot and not owner_pilot.results
	_score(eligible)
	if eligible and progress==goal:active=true
	if not eligible:
		if active or visible or not _pending_beams.is_empty():_stop()
		return
	if not _pending_beams.is_empty():_beam_tick(dt)
	if not active and _pending_beams.is_empty() and is_instance_valid(_strike_source):_restore_strike()
	var ready:=_ready_mech(sc,p)
	var hud=sc.get("hud")
	var lore:bool=is_instance_valid(hud) and hud.get("lore")==true
	if lore!=_lore:
		_lore=lore
		queue_redraw()
	var show_hud:bool=ready and not sc.get("_no_hud") and is_instance_valid(hud) and hud.is_visible_in_tree()
	if visible!=show_hud:
		visible=show_hud
		if is_instance_valid(_hud):_hud.queue_redraw()
	if not active:return
	_apply_effect(hud,p)
	last_sample+=dt
	if not ready or p.overheated or p.propellant<=0. or p.units_cut or p.jump_lost or p.pinned or p.latched>0 or p.blast!=0 or p.stun_t>0. or p.tumble_t>0.:return
	if p.hd_phase!=0 and (prior_dash<0 or p.hd_count!=prior_dash):return
	var direction:=sensor.sense(p,last_sample)
	last_sample=0.
	if not direction.is_zero_approx() and _evade(p,direction):
		last_threat=sensor.reason
		if last_threat in ["laser","heavy_laser"]:
			_remember_beam(sc,p,last_threat=="heavy_laser")
			if p.has_method("_xb_cocoon_roll") and p._xb_cocoon_roll(direction):
				set_process(true)
		dashed+=1
		spend(p)

# The native strike calls shield.laser_block(origin, heavy) before its
# delayed fatal animation. Match that callback rather than filtering kill()
# by a shared death string. Aborted charges and unrelated shots pass through.
var _pending_beams:Array=[]
const EYE_EPS_SQ:=0.01

func _heavy_at(sc,point:Vector3):
	# A grounded pilot can intercept a strike without ever running sense().
	# Resolve the eye once, on impact, rather than reusing a previous warning.
	if not is_instance_valid(sc.get("world_root")):return null
	for actor in sc.world_root.get_children():
		if actor.is_queued_for_deletion() or not actor.has_method("_charging_me"):continue
		if actor.state=="fire" and point.distance_squared_to(actor.eye_world())<=EYE_EPS_SQ:return actor
	return null

func _remember_beam(sc,p,heavy:bool,point:Vector3=Vector3.INF)->void:
	if not p.has_method("_xb_bind_interceptor") or not is_instance_valid(sc.get("shield")):return
	var impact:=point.is_finite()
	var src=sc.lasers
	if heavy:src=_heavy_at(sc,point) if impact else sensor.heavy_source
	if not is_instance_valid(src):return
	p._xb_bind_interceptor(sc,sc.shield)
	# seen_by indexes the current sites array. The aim and shot IDs refer
	# to the actual BETA and need not be valid array indexes.
	var id:int=-1 if heavy else src.seen_by
	var shooter:int=-1 if heavy else (src._shot_id if impact else src._aim_id)
	var b:={"source":src,"target":p,"site":id,"shooter":shooter,"heavy":heavy,"age":0.,"fired":false,"origin":Vector3.ZERO}
	if impact:
		if not _beam_live(b) or not b.fired or point.distance_squared_to(b.origin)>EYE_EPS_SQ:return
	_pending_beams.append(b)

func _beam_live(b:Dictionary)->bool:
	var src=b.source
	if not is_instance_valid(src) or src.is_queued_for_deletion():return false
	# Only the prediction expires. Native fire lasts longer than the lead
	# window and the same shot can still reach another local listener.
	if b.heavy:
		if src.state!="fire":
			return not b.fired and b.age<=0.45 and src.state=="charge" and src.hp>0. and src._charging_me()
		# st restarts for a new attack even if a network update skipped vent.
		if b.fired and src.st<b.fire_time:return false
		b.fire_time=src.st
		if not b.fired:b.origin=src.eye_world()
	else:
		if not src._firing:
			return not b.fired and b.age<=0.45 and src._charging and not src.blind and src.seen_by==b.site
		if src._shot_id!=b.shooter:return false
		if not b.fired:
			if b.site<0 or b.site>=src.sites.size():return false
			b.origin=src.eye_at(b.site)
			b.shot=src._shot_at
		elif b.shot!=src._shot_at:return false
	if not b.fired:
		b.fired=true
		b.age=0.
	return true

func _beam_tick(dt:float)->void:
	for i in range(_pending_beams.size()-1,-1,-1):
		var b:Dictionary=_pending_beams[i]
		b.age+=dt
		if not _beam_live(b):_pending_beams.remove_at(i)

func evaded_beam(p,point:Vector3,heavy:bool)->bool:
	if not fitted or _pending_beams.is_empty() or not p.alive or p.phase!="mech":return false
	if p.get_parent().get_instance_id()!=sid:return false
	for i in range(_pending_beams.size()-1,-1,-1):
		var b:Dictionary=_pending_beams[i]
		if b.target!=p or b.heavy!=heavy or not _beam_live(b) or not b.fired:continue
		if point.distance_squared_to(b.origin)>EYE_EPS_SQ:continue
		return true
	return false

func _evade(p,dir:Vector3)->bool:
	# Reuse NDIV's own dash, fuel debit, heat, trajectory and collision step.
	# Only our previous evasion may be chained. Never cancel a pilot's manual dash.
	if p.hd_phase!=0:
		if p.hd_count!=prior_dash:return false
		p._hd_end()
	var old_cd:float=p.hd_cd
	p.hd_cd=0.
	if not p._hd_can():
		p.hd_cd=old_cd
		return false
	p._hd_start(0,100.)
	if p.hd_phase==1:p._hd_light()
	if p.hd_phase!=2:
		p.hd_cd=old_cd
		return false
	prior_dash=p.hd_count
	p._hd_dir=dir.normalized()
	if sensor.reason=="destroyer":
		# The 5 m warning leaves only a few physics frames before contact.
		p._hd_v0=maxf(p._hd_v0,85.)
	return true

func _draw()->void:
	if not visible or _map_open:return
	var unit:=clampf(minf(size.y/900.,size.x/1440.),.66,2.5)
	# Radio subtitles span the upper HUD. Stay in the same lower strip in
	# standby and while active, below the weapon rows and above the footer.
	# DATALINK reaches x=596 in HUD units, even on a 1024 px display.
	var extent:=Vector2(320.,32.)*unit
	var x:=maxf(604.,(size.x-extent.x)*.5)
	var bottom:=size.y-clampf(60.*unit,42.,62.)
	if _lore:
		# Leave the compass and heading unobstructed. On compact displays
		# NDIV lifts its compass above the weapon panels, freeing the footer.
		x=(size.x-extent.x)*.5
		bottom=size.y-(90. if size.x>=1200. else 32.)
	elif x+extent.x>size.x-200.:
		x=(size.x-extent.x)*.5
		bottom=minf(bottom,size.y-109.)
	var box:=Rect2(Vector2(x,bottom-extent.y).round(),extent)
	var color:=Color("ff565f") if active else Color("88d7ee")
	var en:bool=owner_pilot.account.data.en
	var message:="COCOON   %d / %d   %s"%[progress,goal,"KILLS" if en else "击杀"]
	if active:message="COCOON   READY   1 / 1" if en else "茧系统就绪   1 / 1"
	message=XT.shown(message,en)
	if active:
		draw_rect(Rect2(Vector2.ZERO,size),Color(1.,.1,.14,.6),false,3.*unit)
	draw_rect(box,Color("39060be0") if active else Color("061722bf"))
	draw_rect(Rect2(box.position,Vector2(box.size.x*float(progress)/float(goal),2.*unit)),color)
	var px:=roundi(16*unit)
	while px>10 and label_font.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>box.size.x-12.*unit:px-=1
	draw_string(label_font,box.position+Vector2(0,22)*unit,message,HORIZONTAL_ALIGNMENT_CENTER,box.size.x,px,color)

# Dash cancels NOE. The stock jump pose ignores the pilot's bank, so
# rotate the display model after the rig and restore it before simulation.
var _posed:Node3D
var _original_pose:Transform3D
func _restore_roll()->void:
	if is_instance_valid(_posed):_posed.transform=_original_pose
	_posed=null

func _process(_delta:float)->void:
	_restore_roll()
	var sc=get_tree().current_scene
	if not is_instance_valid(sc) or sc.get_instance_id()!=sid:
		set_process(false)
		return
	var p=sc.get("player")
	var m=sc.get("player_model")
	if not is_instance_valid(p) or not is_instance_valid(m) or not p.has_method("_xb_cocoon_roll") or p._xb_bank_clock<0. or not p.alive or p.phase!="mech":
		set_process(false)
		return
	if not is_instance_valid(m.torso):return
	var pivot:=Vector3.UP*clampf(m.to_local(m.torso.global_position).y*.62,8.,11.)
	var axis:=Basis(Vector3.BACK,p._xb_bank_out)
	_original_pose=m.transform
	_posed=m
	m.transform=_original_pose*Transform3D(axis,pivot-axis*pivot)
	if not get_tree().physics_frame.is_connected(_restore_roll):
		get_tree().physics_frame.connect(_restore_roll,CONNECT_ONE_SHOT)
	if not get_tree().process_frame.is_connected(_restore_roll):
		get_tree().process_frame.connect(_restore_roll,CONNECT_ONE_SHOT)
