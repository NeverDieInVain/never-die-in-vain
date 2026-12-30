extends Control
## A small companion column attached to the native HUD, in its UI coordinates.
const CAPACITY := preload("res://scripts/xinba/research/SpecialHit.gd").MAX_PILOTS
var pilot
var scene
var hud
var order:Array[int]=[]
var labels:Dictionary={}
var rects:Array[Rect2]=[]
var _next:=0.
var _top:=-1.
var _step:=-1.
var _size:=Vector2.ZERO
var _en:=false
var _lore:=false
var _font:Font

func setup(xp,sc,h):
	pilot=xp
	scene=sc
	hud=h
	name="XinbaWingModels"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	process_priority=210
	process_physics_priority=210
	h.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _model(actor):
	if not is_instance_valid(actor):return null
	var m=actor.get("model")
	return m if is_instance_valid(m) else actor.get("mech")

func _label(slot:int,model)->String:
	var id:=""
	# A peer may be rendered with the fallback body until its Mod loads.
	# The stock lobby transmits the selected style before the fallback (~).
	if pilot.net.online() and slot!=scene.player.slot:
		var wire=pilot.net.liveries.get(slot)
		if wire is String and wire.contains("|"):
			var advertised:String=pilot.account.key_for(wire.get_slice("|",1).get_slice("~",0))
			if pilot.account.entries.has(advertised):id=advertised
	if id.is_empty() and is_instance_valid(model) and model.has_method("style_id"):
		id=pilot.account.key_for(str(model.style_id()))
	if pilot.account.entries.has(id):return pilot.board._label(id)
	if not id.is_empty():return id.to_upper().left(14)
	return labels.get(slot,"—")

func _refresh():
	var models:={}
	var own:int=scene.player.slot
	if own in range(1,CAPACITY+1):models[own]=scene.player_model
	for w in pilot.game.wing:
		if not is_instance_valid(w) or w.get("hostile")==true:continue
		var slot=w.get("slot")
		if slot is int and slot in range(1,CAPACITY+1) and slot!=own:models[slot]=_model(w)
	var remotes=scene.get("remotes")
	if remotes is Dictionary:
		for slot in remotes:
			if slot is int and slot in range(1,CAPACITY+1) and slot!=own and is_instance_valid(remotes[slot]) and remotes[slot].get("hostile")!=true:
				models[slot]=_model(remotes[slot])
	var seats:Array[int]=[]
	var text:={}
	for slot in range(1,CAPACITY+1):
		if not models.has(slot):continue
		seats.append(slot)
		text[slot]=_label(slot,models[slot])
	# Wait out a partial roster update instead of assigning a name to the wrong row.
	var complete:=false
	if pilot.net.online() and seats.size()>4 and seats.size()==pilot.net.sortie_group.size():
		complete=true
		for s in seats:
			if not pilot.net.sortie_group.has(s):
				complete=false
				break
	if not complete and seats.size()!=hud._roster_n():
		seats.clear()
		text.clear()
	var top:float=hud.roster_top()
	var step:float=hud._roster_step()
	if labels==text and _top==top and _step==step and _size==size:return
	_top=top
	_step=step
	_size=size
	labels=text
	order=seats
	_font=hud.get("_font_over")
	if not _font:_font=ThemeDB.fallback_font
	queue_redraw()

# Specific force at the pilot. Keep the normal HUD magnitude separate
# from signed head-to-foot loading. Never change movement or controls.
var _g_player
var _g_velocity:=Vector3.ZERO
var _g_ready:=false
var _g_reading:=1.
var _g_axis:=1.
var _g_dim:=0.
var _g_red:=0.
var _g_overlay:ColorRect

func _g_inside()->bool:
	if not is_instance_valid(scene) or not is_instance_valid(hud) or not scene.is_node_ready():return false
	if scene.chase or scene.spectate.active or scene.free_cam.on or scene.get("paused") or pilot.results or pilot.board.expanded:return false
	if not is_instance_valid(scene.fp_arms) or not scene.fp_arms.is_visible_in_tree():return false
	return is_instance_valid(scene.sensor_cam) and scene.sensor_cam.current and is_instance_valid(scene.player_model) and is_instance_valid(scene.player_model.torso) and (not is_instance_valid(hud.tac) or not hud.tac.visible)

func _g_clear()->void:
	_g_ready=false
	_g_dim=0.
	_g_red=0.
	_g_axis=1.
	if is_instance_valid(_g_overlay):_g_overlay.hide()

func _g_effect(force:Vector3,velocity:Vector3,previous:Vector3,up:Vector3,dt:float)->void:
	# Game response curve. An impulse cannot saturate the effect in one tick.
	_g_axis=force.dot(up)/9.81
	var pos:=smoothstep(3.5,8.,_g_axis)
	var neg:=smoothstep(1.5,3.5,-_g_axis)
	if pos>0. or neg>0.:
		var speed:=previous.length()
		var bend:=0.
		if speed>75.:
			var lateral:Vector3=(velocity-previous).slide(previous/speed)
			bend=smoothstep(75.,155.,minf(speed,velocity.length()))*smoothstep(10.,29.,lateral.length()/dt)
		pos*=.54+.46*bend
		neg*=.54+.46*bend
	_g_dim=move_toward(_g_dim,pos,dt*(.78 if pos>_g_dim else .61))
	_g_red=move_toward(_g_red,neg,dt*(1.02 if neg>_g_red else .78))

func _g_show()->void:
	if (_g_dim<.001 and _g_red<.001) or not _g_ready or not _g_inside():
		if is_instance_valid(_g_overlay):_g_overlay.hide()
		return
	if not is_instance_valid(_g_overlay):
		var shader:=Shader.new()
		shader.code=G_MASK
		var mat:=ShaderMaterial.new()
		mat.shader=shader
		var image:=Image.load_from_file("res://xinba".path_join("NDIV_Research/art/pilot_vessels.png"))
		if image and not image.is_empty():
			mat.set_shader_parameter("vessels",ImageTexture.create_from_image(image))
		_g_overlay=ColorRect.new()
		_g_overlay.name="GLoad"
		_g_overlay.material=mat
		_g_overlay.mouse_filter=Control.MOUSE_FILTER_IGNORE
		add_child(_g_overlay)
		_g_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_g_overlay.material.set_shader_parameter("levels",Vector2(_g_dim,_g_red))
	_g_overlay.show()

func _physics_process(dt:float)->void:
	if not is_instance_valid(hud) or not hud.is_node_ready() or not is_instance_valid(scene):
		_g_clear()
		return
	var p=hud.get("p")
	if dt<=0. or dt>.2 or not is_instance_valid(p) or p!=scene.player or not p.alive or p.phase!="mech" or pilot.results or scene.get("paused"):
		_g_clear()
		return
	var v:Vector3=p.vel
	if not v.is_finite():
		_g_clear()
		return
	if not _g_ready or p!=_g_player:
		_g_clear()
		_g_player=p
		_g_reading=p.G/9.81
		_g_ready=true
	else:
		var force:Vector3=(v-_g_velocity)/dt+Vector3.UP*p.G
		_g_reading=lerpf(_g_reading,force.length()/9.81,1.-exp(-6.*dt))
		if _g_inside() and p.input_enabled:
			var up:Vector3=scene.player_model.torso.global_basis.y.normalized()
			_g_effect(force,v,_g_velocity,up,dt)
		else:
			_g_dim=0.
			_g_red=0.
	_g_velocity=v

const G_MASK="""
shader_type canvas_item;
render_mode unshaded;
uniform vec2 levels;
uniform sampler2D vessels : filter_linear, repeat_disable;
void fragment() {
	vec2 q = (UV-vec2(0.5))*2.0;
	float r = length(q);
	float s = max(levels.x,levels.y);
	float red = levels.y / max(0.001,s);
	// Keep the central sightline clear at all loads and aspect ratios.
	float edge = smoothstep(mix(0.77,0.19,s),mix(1.34,0.84,s),r);
	float film = 0.0;
	vec3 tint = vec3(0.002,0.003,0.006);
	if (red>0.001) {
		vec2 tex = texture(vessels,UV).rg;
		float stain = tex.g;
		float vein = tex.r*smoothstep(0.24,0.69,r);
		float haze = smoothstep(0.32,1.12,r+0.16*(stain-0.5));
		vec3 blood = mix(vec3(0.73,0.16,0.105),vec3(0.29,0.003,0.006),haze);
		blood *= (0.62+0.68*stain)*(1.0-0.84*vein);
		tint = mix(tint,blood,red);
		film = red * (0.32*vein+0.14*stain)*smoothstep(0.21,0.60,r);
	}
	COLOR = vec4(tint,s*min(0.992,edge*0.984+film));
}
"""

func _process(dt):
	_g_show()
	if not is_instance_valid(hud) or not is_instance_valid(scene):return
	if _g_ready and is_instance_valid(_g_player) and hud.p==_g_player:hud.g_felt=_g_reading
	var tac=hud.get("tac")
	var show_now:bool=hud.is_visible_in_tree() and not pilot.results and not pilot.board.expanded and scene.get("_no_hud")!=true and is_instance_valid(scene.get("player")) and not (is_instance_valid(tac) and tac.is_visible_in_tree())
	if not show_now:
		hide()
		return
	_next-=dt
	if not visible or _next<=0. or pilot.account.data.en!=_en or hud.lore!=_lore or size!=_size:
		_en=pilot.account.data.en
		_lore=hud.lore
		_next=.25
		_refresh()
		show()

func _draw():
	rects.clear()
	if order.is_empty() or not _font:return
	var width:=70.
	var height:=minf(26.,_step-3.)
	var nominal:=mini(14,floori(height-3.))
	for slot in order:width=maxf(width,ceilf(_font.get_string_size(labels[slot],HORIZONTAL_ALIGNMENT_LEFT,-1,nominal).x)+18.)
	width=minf(width,110.)
	for row in order.size():
		var text:String=labels[order[row]]
		var rect:=Rect2(234.,roundf(_top+row*_step-height*.5-1.),width,height)
		rects.append(rect)
		draw_rect(rect,Color("091522dc"))
		var px:=nominal
		while px>10 and _font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width-10.:px-=1
		var baseline:=roundf((rect.size.y+_font.get_ascent(px)-_font.get_descent(px))*.5)
		draw_string(_font,rect.position+Vector2(0,baseline),text,HORIZONTAL_ALIGNMENT_CENTER,width,px,Color("a2edf6"))
