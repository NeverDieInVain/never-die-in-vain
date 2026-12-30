extends RefCounted
var rib_mount=preload("res://scripts/xinba/research/RibMount.gd").new()
# Visual layer. Only the two non-reference stock airframes need a small
# correction here. Workshop hulls already have scaled meshes and joints.
const FixedBody=preload("res://scripts/xinba/research/BMPTBody.gd")
var models:Array=[]
const RACK_PAINT=preload("res://scripts/xinba/research/RackPaint.gd")
const SOVIET=preload("res://scripts/xinba/research/SovietRack.gd")
const MOVED_SWEEP:=&"_xb_moved_sweep"
const SPECIAL_HULLS:=["f15actv","a10c","su30t4","bmpt","f15","t94"]
var phase3_refs:Array=[]
var soviet_refs:Array=[]
var profiles:Dictionary={}
var decals=load("res://scripts/tsf_decals.gd")
var editor_script=load("res://scripts/xinba/research/MarkEditor.gd")
var paints:=ConfigFile.new()
var native_marks:bool=load("res://scripts/tsf_paint.gd").has_method("own_split")
func local_marks(k:String)->bool:
	# Height compensation is optional. A-10C has its own ID and paint even
	# though its inherited A-10K rig needs no camera-height adjustment.
	return k=="bmpt" or (not native_marks and (profiles.has(k) or k=="a10c"))

const FILE:="user://Xinba_Marks_400.cfg"
func init(table:Dictionary)->void:
	profiles=table
	if FileAccess.file_exists(FILE):paints.load(FILE)
func track(m:Node3D)->void:
	models.append(weakref(m))
func saved(key:String)->Array:
	return decals.clean_list(paints.get_value("marks",key,[]))
func put(key:String,items:Array)->void:
	paints.set_value("marks",key,decals.clean_list(items))
	if paints.save(FILE)!=OK:push_warning("Xinba: unable to save local decals")
# A direct launch can precede the native decal browser. Normally the
# game's decals_used cache suffices. For a migrated profile with no cache,
# index local images at most once per session and use only matching hashes.
var mark_files_scanned:=false
func warm_marks(entries:Array)->void:
	for item in entries:
		var id:String=item.get("d","")
		if not id.begins_with("c:"):continue
		var key:=id.substr(2)
		if not decals.is_hash(key):continue
		var source=load("res://scripts/decal_images.gd")
		if source.mine(key)!=null:continue
		if not mark_files_scanned:
			mark_files_scanned=true
			for f in source.files():source.read_file(f)
		if source.mine(key)!=null:source.keep(key)
# The BMPT import keeps the complete 29,496-triangle vehicle under hips.
# Its visible counterpart is six textured meshes with the same local transform.
# Project onto that rigid root only for the duration of the native decal call.
func mark_destination(m)->Array:
	if m.custom!="bmpt" or not m.has_meta(FixedBody.STATE):return []
	var body=m.get_meta(FixedBody.STATE).body
	if not is_instance_valid(body) or body.get_child_count()==0:return []
	return [body,body.get_child(0).transform]
func bind_marks(m)->Array:
	var dest:=mark_destination(m)
	if dest.is_empty() or not m.style_state.get("v3_dest",{}).has("hips"):return []
	var original:Array=m.style_state.v3_dest.hips
	m.style_state.v3_dest.hips=dest
	return original
func restore_marks(m,original:Array)->void:
	if not original.is_empty():m.style_state.v3_dest.hips=original
func show(m,entries:Array,extra={})->void:
	if not is_instance_valid(m) or m.custom=="":return
	# Let the native projection operate on this model's own shoulder and
	# torso surfaces. Never commit the temporary base livery.
	var k:String=m.custom
	var base:String=m.style
	m.style=k
	var native:Dictionary=m.livery
	var overlay:Dictionary=native.duplicate(true)
	overlay.marks={m.style:entries}
	warm_marks(entries)
	m.livery=overlay
	var old_dest:=bind_marks(m)
	m.custom=""
	decals.build(m,extra)
	restore_marks(m,old_dest)
	m.custom=k
	m.style=base
	m.livery=native
func editor(ref:WeakRef)->void:
	var ed=ref.get_ref()
	if not is_instance_valid(ed) or not is_instance_valid(ed.dec):return
	if ed.dec.get_script()==editor_script:return
	if ed.dec.get_script().resource_path!="res://scripts/decal_editor.gd":return
	var customized=editor_script.new(ed)
	customized.hulls=self
	if ed.tree_exiting.is_connected(ed.dec.leave):ed.tree_exiting.disconnect(ed.dec.leave)
	ed.dec=customized
	ed.tree_exiting.connect(customized.leave)
	if ed.tab=="decals" and is_instance_valid(ed.mech):ed.refresh()
func _apply(m,local:=false)->void:
	if not m.is_node_ready() or not is_instance_valid(m.get("head")):return
	_fit_ready(m,local,m.style_id())

func _fit_ready(m,local:bool,k:String)->void:
	if m.custom!="" and k!="bmpt" and profiles.has(k):
		preload("res://scripts/xinba/research/HeadLights.gd").fit(m,k)
	var rack_id:String=m.livery.get("rack","")
	var external:bool=rack_id in RACK_PAINT.EXTERNAL
	# Never skip the restore when a missile case is released or swapped.
	if (k=="mig29" or k=="f47") and (external or m.has_meta(MOVED_SWEEP)):_clear_pods(m,k)
	if XB_TRIM_MODELS.has(k):_xb_trim(m)
	if rack_id=="phenix" and m.get_meta("xb_rack_head",0)!=m.head.get_instance_id():
		var children=m.find_children("Missile1","Node3D",true,false)
		if children.size()==2:
			for first in children:
				var rack=first.get_parent()
				if not rack is Node3D or rack.get_node_or_null("Saddle")==null or rack.has_meta("xb_reflected"):continue
				if m.to_local(rack.global_position).x<0:
					for child in rack.get_children():
						if child is Node3D:child.position.x=-child.position.x
					for item in rack.find_children("*","MeshInstance3D",true,false):
						if not item.mesh is ArrayMesh or item.mesh.get_surface_count()!=1:continue
						var key:String=str(item.name,"-",item.get_parent().name)
						if not _port.has(key):
							var a:Array=item.mesh.surface_get_arrays(0)
							for chan in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL]:
								var buf:PackedVector3Array=a[chan]
								for index in buf.size():buf[index].x=-buf[index].x
								for index in range(0,buf.size(),3):
									var temp:Vector3=buf[index]
									buf[index]=buf[index+1]
									buf[index+1]=temp
								a[chan]=buf
							var obj=ArrayMesh.new()
							obj.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
							_port[key]=obj
						item.mesh=_port[key]
				rack.set_meta("xb_reflected",true)
			m.set_meta("xb_rack_head",m.head.get_instance_id())
	if external:
		rib_mount.fit(m,k)
		RACK_PAINT.fit(m)
	if k not in SPECIAL_HULLS and not m.has_meta(FixedBody.STATE) and (k!="f4" or not is_equal_approx(m.unit_nozzle.z,4.046)) and not local_marks(k):return
	if k=="f15actv":preload("res://scripts/xinba/research/Actv.gd").exterior(m)
	if k=="a10c":preload("res://scripts/xinba/research/A10CAirframe.gd").fit_uv(m)
	if k=="su30t4":preload("res://scripts/xinba/research/ArmT4.gd").exterior(m)
	if k=="bmpt" or m.has_meta(FixedBody.STATE):FixedBody.apply(m)
	if k=="bmpt" and not m.has_meta(FixedBody.STATE):return
	# 0.7.9 draws the leading face 10 cm aft of the stock F-4 marker.
	# Seat the visual in the lip once on this instance. Leave custom rigs alone.
	if k=="f4" and is_equal_approx(m.unit_nozzle.z,4.046):
		m.unit_nozzle.z=3.872
		# The hangar can have posed its idle flames before this hook runs.
		# Seat those too, without moving an already refreshed or lit plume twice.
		for i in mini(m.units.size(),m.flames.size()):
			var unit:Node3D=m.units[i]
			var flame:MeshInstance3D=m.flames[i]
			if not is_instance_valid(unit) or not is_instance_valid(flame):continue
			var local_pose:=unit.global_transform.affine_inverse()*flame.global_transform
			var z:float=(local_pose*flame.get_aabb()).position.z
			if absf(z-4.146)<.005:flame.global_position-=unit.global_basis.z*.174
	if k in ["f15","t94"]:
		var factor:float=profiles[k].factor
		if absf(m.scale.y-1.)<.00001:m.scale*=factor
	if not local_marks(k) or m.custom=="" or not paints.has_section_key("marks",k):return
	# Only put local images on the player's own TSF and hangar display.
	var xp=m.get_node("/root/Xinba/XinbaResearch")
	if local:pass
	elif xp.combat:
		if m.get_tree().current_scene.get("player_model")!=m:return
	elif not xp.editors.any(func(r):return is_instance_valid(r.get_ref()) and r.get_ref().mech==m):return
	var tag:=str(k,"-",m.head.get_instance_id())
	if m.get_meta("_xb_marks","")==tag:
		if not m.style_state.get("decal_mis",[]).is_empty():return
		if int(m.get_meta("_xb_retry",0))>=3:return
		m.set_meta("_xb_retry",int(m.get_meta("_xb_retry",0))+1)
	else:m.set_meta("_xb_retry",0)
	m.set_meta("_xb_marks",tag)
	show(m,saved(k))
# The P3's settled pose in the equipment editor. Keep each model's pivots
# and local child transforms. Never pose the player or a network replica.
var _stand_left:=Basis(Vector3.RIGHT,deg_to_rad(61.))*Basis(Vector3.UP,-asin(.082352))
var _stand_right:=Basis(Vector3.RIGHT,deg_to_rad(61.))*Basis(Vector3.UP,asin(.082352))
func _stand_units(ed,m)->void:
	if not is_instance_valid(ed) or not is_instance_valid(m) or ed.mech!=m:return
	if not ed.is_visible_in_tree() or m.units.size()!=2:return
	# The A-10 pair use native camera framing, so neither has a height entry.
	# Recheck the current model after the deferred call in case the user switched.
	var k:String=m.style_id()
	if k=="bmpt" or (not profiles.has(k) and k not in ["a10k","a10c"]):return
	for i in 2:
		var jet:Node3D=m.units[i]
		if not is_instance_valid(jet):continue
		var stand:Basis=_stand_left if i==0 else _stand_right
		var target:=stand*Basis.from_scale(jet.scale)
		if not jet.basis.is_equal_approx(target):jet.basis=target

func fit(ed)->void:
	if not is_instance_valid(ed.mech) or not ed.is_visible_in_tree():return
	var k:String=ed.mech.style_id()
	if k!="bmpt":_stand_units.call_deferred(ed,ed.mech)
	if not profiles.has(k):return
	var tag:=k+"/"+str(ed.tab)
	if ed.get_meta("_xb_view","")==tag:return
	ed.set_meta("_xb_view",tag)
	if ed.tab not in ["loadout","paint","advanced"]:return
	# Frame taller models only once per change. Keep the player's zoom input free.
	var preferred:=46.0+maxf(0.,float(profiles[k].m)-17.1)*4.1
	if k=="bmpt":preferred=55.0
	if ed._dist_to<preferred:
		ed._dist_to=preferred
		ed._dist=maxf(preferred,ed._dist)
# Resolve each weak reference once. The later rig passes still run at their
# native priorities. Rebuild membership every frame, even on a reused model.
func update(controlled=null)->void:
	phase3_refs.clear()
	soviet_refs.clear()
	for i in range(models.size()-1,-1,-1):
		var ref=models[i]
		var m=ref.get_ref()
		if not is_instance_valid(m) or not m.is_inside_tree():
			models.remove_at(i)
			continue
		if not m.is_node_ready():continue
		var k:String=m.style_id()
		if k=="t94p3":phase3_refs.push_front(ref)
		elif k in SOVIET.FLEET:soviet_refs.push_front(ref)
		if m==controlled or not is_instance_valid(m.get("head")):continue
		_fit_ready(m,false,k)

var _port:Dictionary={}

# The travelling 87-P crosses the shoulder case in the stock overhead path.
# Keep the pilot's sweep and the networked livery untouched. Only substitute
# the native movement data on the active gun's own already-built linkage.
const CLEAR_SWEEP:=&"xb_saved_sweep"
const SWEEP_FIELDS:=["ext1","ext2","qp","mode","la","lb","pre","ct","qf","q1","q2","qh","auto_direct"]
var _forward_path:Dictionary={}

func _sweep_values(side:Dictionary)->Dictionary:
	var out:={}
	for field in SWEEP_FIELDS:
		if side.has(field):out[field]=side[field]
	return out.duplicate(true)

func _stock_forward(m,k:String)->Array:
	if _forward_path.has(k):return _forward_path[k]
	# As on P3, sample the native builder once. Do not keep the model, weapon
	# nodes or skeletons. Each side needs its own mirrored target and pivots.
	var coat:={"pintle":"t87","rack":"none","sweep":"forward","sweep_v":2}
	var sample=m.get_script().new(Color.WHITE,Color.BLACK,true,coat,1,k)
	sample.visible=false
	m.add_child(sample)
	var pair:Array=[]
	for side in sample.style_state.get("v3_pint",[]):
		if side.get("mode")=="fwd":pair.append(_sweep_values(side))
	m.remove_child(sample)
	sample.free()
	if pair.size()==2:_forward_path[k]=pair
	return pair

func _clear_pods(m,k:String)->void:
	var sides:Array=m.style_state.get("v3_pint",[])
	var fits:bool=m.livery.get("rack","") in ["phenix","pod16","mltms18","aim54cpp","r376m"]
	if fits:
		fits=false
		var pads:Array=m.style_state.get("v3_pads",[])
		for i in pads.size():
			if not is_instance_valid(pads[i]):continue
			var rack=pads[i].get_node_or_null("PauldronRack"+str(i))
			if is_instance_valid(rack) and rack.visible:
				fits=true
				break
	for i in sides.size():
		var side:Dictionary=sides[i]
		if side.get("jian")!="gun" or not is_instance_valid(side.get("base")):continue
		var base:Node3D=side.base
		if fits and side.get("mode")=="over":
			var pair:=_stock_forward(m,k)
			if pair.size()!=2:return
			m.set_meta(MOVED_SWEEP,true)
			base.set_meta(CLEAR_SWEEP,_sweep_values(side))
			side.merge(pair[1 if side.side=="r" else 0].duplicate(true),true)
		elif not fits and base.has_meta(CLEAR_SWEEP):
			var original:Dictionary=base.get_meta(CLEAR_SWEEP)
			for field in SWEEP_FIELDS:
				if not original.has(field):side.erase(field)
			side.merge(original,true)
			base.remove_meta(CLEAR_SWEEP)
	if not fits and m.has_meta(MOVED_SWEEP):m.remove_meta(MOVED_SWEEP)

# Only the 43 models measured with the F-4 two-handed stance on 0.7.13.
# The -0.7 rad torso twist otherwise exceeds the original 32 degree servo
# travel even at zero aim. The overhead yoke is inverted, so the local
# rotation uses the same sign as the stance. Do not alter slot limits, FCS,
# hand placement, native bones or stowed transforms.
const XB_TRIM_MODELS:={
	"m78":true,
	"ef2000":true,"f14":true,"f15e":true,"f15us":true,"f16w":true,"f18e":true,
	"f22a":true,"f4":true,"f47":true,"f4usa":true,"f5":true,"fc31":true,
	"fck1":true,"j10":true,"j10b":true,"j10x":true,"j11":true,"j16od":true,
	"j20":true,"j36":true,"j8":true,"j8f":true,"j9":true,"jf17":true,
	"lavi":true,"mig21":true,"mig23":true,"mig29":true,"mig29ovt":true,"rafale":true,
	"su27":true,"su37m2":true,"su37ub":true,"su47e":true,"su57_022":true,"t941c":true,
	"t94p3":true,"t97":true,"type00a":true,"type00f":true,"xfj01":true,"yf23":true,
}
const XB_TRIM:=&"xb_two_hand_yoke"

func _xb_trim(m)->void:
	var k:=smoothstep(0.,1.,float(m._two_k))*smoothstep(.78,.98,float(m.pintle_deploy.x))
	if k<=0. and not m.has_meta(XB_TRIM):return
	var turn:float=float(m.rig.get("two_twist",0.))*k
	var active:=not is_zero_approx(turn)
	if active:
		if not m.has_meta(XB_TRIM):m.set_meta(XB_TRIM,true)
	elif m.has_meta(XB_TRIM):m.remove_meta(XB_TRIM)
	var sides:Array=m.style_state.get("v3_pint",[])
	for i in mini(2,sides.size()):
		var side:Dictionary=sides[i]
		if side.get("jian")!="gun" or not side.has("yoke_q"):continue
		if not active:
			if side.has(XB_TRIM):
				side.yoke_q=side[XB_TRIM]
				side.erase(XB_TRIM)
			continue
		if not side.has(XB_TRIM):side[XB_TRIM]=side.yoke_q
		# A manual forward sweep (including the missile-box clearance path)
		# uses an upright grip. AUTO uses the inverted overhead slots even
		# on the same arm. Follow the actual side as it folds, not a saved
		# livery preference that may describe the other sweep.
		var angle:=turn
		if side.get("mode")=="fwd" and not side.get("auto_direct",false):
			angle*=lerpf(-1.,1.,smoothstep(.20,.80,float(m.pyl_slot_k[i])))
		# On the right, rotating just about Y lifts the second AUTO slot
		# too high to follow a target at 45 degrees. Scale the measured
		# local pitch and yaw with the actual motion through the fold.
		if i==1 and angle<0.:
			side.yoke_q=side[XB_TRIM]*Quaternion(Vector3.RIGHT,-angle*(.165/.7))*Quaternion(Vector3.UP,angle*(.61/.7))
		else:
			side.yoke_q=side[XB_TRIM]*Quaternion(Vector3.UP,angle)
