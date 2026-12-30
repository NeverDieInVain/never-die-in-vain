extends RefCounted
## Use separate additive materials so simultaneous large-calibre bursts
## retain full intensity even in the same frame.
const NORMAL:=0
const HALF:=1
const QUARTER:=2
const SCALE:=[1.,.5,.25]
var kind:=NORMAL
var pools:={}
var recent:=[]
var _materials:={}
var _lights:=[]
var _seat
var trace:="--flash36-check" in OS.get_cmdline_user_args()
var tallies:={"local36":0,"other":0,"remote36":0,"remote_other":0,"inner":0,"inner120":0,"remote_mesh":0,
	"phase_local":0,"phase_remote":0,"remote_inner36":0,"remote_inner120":0,"puffs":{}}
const SHADE:=&"_xinba_flash36"

func matches(g:Dictionary)->bool:
	if g.get("slug",false):return false
	var tag:=str(g.get("calibre","")).to_lower().replace(" ","")
	if not tag.is_empty():return tag=="36mm"
	return is_equal_approx(float(g.get("cal",0.)),1.) and g.get("sound","")=="rifle"

func remote_round(cal:float,own:Dictionary)->bool:
	# Some custom main guns are sent using the same visual class as a rifle.
	# A more specific equipment tag wins when the sender provides one.
	if not is_equal_approx(cal,1.) or own.get("slug",false):return false
	if own.get("id","") in ["mk57","jf120","oth1200","j36l","rail99","amws120"]:return false
	var tag:=str(own.get("calibre","")).to_lower().replace(" ","")
	return tag in ["","36mm"]

var _watch_slot:=0

func _in_seat(w,slot:=0)->bool:
	if not is_instance_valid(w) or not w.is_inside_tree():return false
	var sc=w.get_tree().current_scene
	if not is_instance_valid(sc) or sc.get("weapons")!=w or sc.get("chase")!=false:return false
	var sp=sc.get("spectate")
	if is_instance_valid(sp) and sp.active:
		if slot<=0 or not is_instance_valid(sp.target) or not sp.watching(slot):return false
	elif slot!=0 or not is_instance_valid(w.model) or sc.get("player_model")!=w.model:return false
	var chase=sc.get("chase_view")
	return not (is_instance_valid(chase) and chase.visible)

func grade(w,rifle:=true)->int:
	if not _in_seat(w):return NORMAL
	if _watch_slot!=0:
		after_pose()
		_watch_slot=0
	_seat=w
	if not rifle:return NORMAL
	var m=w.model
	return QUARTER if m.has_method("style_id") and m.style_id()=="t94p3" else HALF

func sample(w,start:int,route:String):
	# Diagnostic only. Count actual puffs, not just the requested flash grade.
	tallies[route]+=1
	if not tallies.puffs.has(route):tallies.puffs[route]=[0,0,0,0]
	var counts:Array=tallies.puffs[route]
	for j in range(start,w._puffs.size()):
		var bank=w._puffs[j].pool
		var index:=3
		if bank==w._flash_pool or bank==w._star_pool:index=NORMAL
		elif is_instance_valid(bank):index=_materials.get(bank.get_instance_id(),[null,null,3])[2]
		counts[index]+=1

func dim_material(src,level:int):
	if src is BaseMaterial3D:
		var mat=src.duplicate()
		mat.albedo_color.a*=SCALE[level]
		return mat
	if src is ShaderMaterial:
		var tint=src.get_shader_parameter("tint")
		if tint is Color:
			var mat=src.duplicate()
			tint.a*=SCALE[level]
			mat.set_shader_parameter("tint",tint)
			return mat
	return src

func pool(src):
	if kind==NORMAL or not is_instance_valid(src) or not is_instance_valid(src.node):return src
	# Only rounds from the current cockpit use these banks. Keep the native pools intact.
	var level:=kind
	var id=src.get_instance_id() if level==HALF else ~src.get_instance_id()
	if not pools.has(id):
		var base=src.node.material_override
		var mat=dim_material(base,level)
		pools[id]=src.get_script().new(src.node.get_parent(),src.mm.mesh,mat,src.mm.instance_count,src.mm.use_colors)
		_materials[pools[id].get_instance_id()]=[base,mat,level]
	else:
		var bank=pools[id]
		var mat=_materials[bank.get_instance_id()][1]
		if bank.node.material_override!=mat:bank.node.material_override=mat
	return pools[id]

func light(l,level:int):
	if not is_instance_valid(l):return
	if not l.has_meta(SHADE):
		var color:Color=l.light_color
		var colors:=[color]
		for scale in [.5,.25]:
			var dim:=color.srgb_to_linear()
			dim.r*=scale
			dim.g*=scale
			dim.b*=scale
			colors.append(dim.linear_to_srgb())
		colors.append(-1)
		l.set_meta(SHADE,colors)
	var palette:Array=l.get_meta(SHADE)
	var frame:=Engine.get_physics_frames()
	# The seat light and the two hand lights can be shared with a simultaneous
	# heavy round. Never dim that round because a rifle ran later this tick.
	if level==NORMAL:palette[3]=frame
	elif palette[3]==frame:return
	if level!=NORMAL and not _lights.has(l):_lights.append(l)
	l.light_color=palette[level]

func paint(node,level:int):
	if not node is MeshInstance3D or not is_instance_valid(node.mesh) or node.mesh.get_surface_count()==0:return
	if not node.has_meta(SHADE):
		if level==NORMAL:return
		var base=node.get_active_material(0)
		if not is_instance_valid(base):return
		node.set_meta(SHADE,[node.material_override,null,null,base,NORMAL,0])
	var mats:Array=node.get_meta(SHADE)
	if level!=NORMAL and mats[level]==null:mats[level]=dim_material(mats[3],level)
	# The native rack animator writes its shared material back after the shot.
	# Track only recent emitters and stop as soon as the barrel switches calibre.
	if level!=NORMAL and mats[4]==NORMAL:recent.append(node)
	if level==NORMAL:
		if mats[4]!=NORMAL:recent.erase(node)
		if node.material_override==mats[mats[4]]:node.material_override=mats[NORMAL]
		mats[4]=NORMAL
		return
	mats[4]=level
	mats[5]=Engine.get_physics_frames()+10
	node.material_override=mats[level]

func after_pose():
	# A camera change is possible between the final physics shot and draw.
	# Restore lingering puffs as well as lights even if the trigger was released.
	if _seat!=null and not _in_seat(_seat,_watch_slot):
		_seat=null
		for l in _lights:
			if is_instance_valid(l) and l.has_meta(SHADE):l.light_color=l.get_meta(SHADE)[NORMAL]
		_lights.clear()
		for bank in pools.values():
			if is_instance_valid(bank.node):bank.node.material_override=_materials[bank.get_instance_id()][0]
	if recent.is_empty():return
	var now:=Engine.get_physics_frames()
	for j in range(recent.size()-1,-1,-1):
		var mi=recent[j]
		if not is_instance_valid(mi) or not mi.has_meta(SHADE):
			recent.remove_at(j)
			continue
		var mats:Array=mi.get_meta(SHADE)
		if _seat==null or now>mats[5]:
			if mi.material_override==mats[mats[4]]:mi.material_override=mats[NORMAL]
			mats[4]=NORMAL
			recent.remove_at(j)
		elif mi.material_override!=mats[mats[4]]:
			mi.material_override=mats[mats[4]]

func emitter(m,rack:bool,i:int):
	if not is_instance_valid(m):return null
	if rack:
		var pair=m.style_state.get("v3_t87",[])
		if pair.size()>i and is_instance_valid(pair[i]):return pair[i].get_node_or_null("gun/barrel/flash")
	elif m._rflash_mi.size()>i:return m._rflash_mi[i]
	return null

func local(w,slot:String,i:int,level:int):
	if i not in [0,1] or (level==NORMAL and _seat==null):return
	if trace and level==QUARTER:tallies.phase_local+=1
	var rack:=slot=="pintles"
	var j:=i+(2 if rack else 0)
	if is_instance_valid(w.fx) and w.fx._lights.size()>j:light(w.fx._lights[j],level)
	if is_instance_valid(w.cockpit):light(w.cockpit._gun_light,level)
	# Never modify w.model. The external model shares the native world layer.
	if rack and is_instance_valid(w.fp) and w.fp.pintles.size()>i and w.fp.pintles[i] is Node3D and is_instance_valid(w.fp.pintles[i]):
		paint(w.fp.pintles[i].get_node_or_null("gun/barrel/flash"),level)

func inner(w,i:int,slug:=false):
	var level:=grade(w,not slug)
	if level==NORMAL and _seat==null:return
	if is_instance_valid(w.fx) and w.fx._lights.size()>i:light(w.fx._lights[i],level)
	if is_instance_valid(w.fp):
		var path:=^"Phase3Cockpit/InnerLeft/gun/barrel/flash" if i==0 else ^"Phase3Cockpit/InnerRight/gun/barrel/flash"
		paint(w.fp.get_node_or_null(path),level)


# The spectator may be viewing an AI or a peer with a different TSF.
# Ask the stock camera which slot it is following on this client.
func watched(w,slot:int,rifle:bool)->int:
	if slot<=0 or not _in_seat(w,slot):return NORMAL
	if _seat!=null and _watch_slot!=slot:after_pose()
	_seat=w
	_watch_slot=slot
	var level:=NORMAL
	if rifle:
		var actor=w.get_tree().current_scene.spectate.target
		var model=actor.get("model")
		if not is_instance_valid(model):model=actor.get("mech")
		var p3:bool=is_instance_valid(model) and model.has_method("style_id") and model.style_id()=="t94p3"
		level=QUARTER if p3 else HALF
		if trace and p3:tallies.phase_remote+=1
	if is_instance_valid(w.cockpit):light(w.cockpit._gun_light,level)
	return level
