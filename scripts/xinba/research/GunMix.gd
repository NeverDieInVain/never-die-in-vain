extends RefCounted
## Change gain on the actual voice after NDIV chooses a randomized take.
## Keep sample gains separate from the local cockpit correction.
# 3.3.3 already used 1.30. Add 20% to the 57 and 120 mm voices only.
const PREVIOUS_GAIN := 1.30
const BOOSTED_GAIN := PREVIOUS_GAIN * 1.20
const JF_GAIN := PREVIOUS_GAIN * 1.50
var voices:Array=[]
var prev:Dictionary={}
var trace:=false
var shots:Dictionary={}
var _path_keys:Dictionary={}

# OwnGunL/R feed OwnGun. Correct their parent once. The native rifle mix
# also adds radio and kill attenuation to that bus, so its live fader is
# not an indicator of which camera profile is active.
const _OWN_PROFILE=preload("res://scripts/rifle_fx.gd")
const _OTHER_PROFILE=preload("res://scripts/gun_audio.gd")
var _source:WeakRef
var _amps:Dictionary={}
var _camera_bits:=-1
var _verify_at:=-1
var _bus_count:=-1

func _remove_gain(key:StringName)->void:
	var effect=_amps.get(key)
	if effect==null:return
	var bus:=AudioServer.get_bus_index(key)
	if bus>=0:
		for n in AudioServer.get_bus_effect_count(bus):
			if AudioServer.get_bus_effect(bus,n)==effect:
				AudioServer.remove_bus_effect(bus,n)
				break
	_amps.erase(key)

func _release_seat()->void:
	for key in _amps.keys():_remove_gain(key)
	_camera_bits=-1
	_verify_at=-1
	_bus_count=-1

func _unbind()->void:
	_release_seat()
	var old=_source.get_ref() if _source else null
	if is_instance_valid(old) and old.tree_exiting.is_connected(_unbind):
		old.tree_exiting.disconnect(_unbind)
	_source=null

func _camera_gain(key:StringName,db:float)->void:
	if is_zero_approx(db):
		_remove_gain(key)
		return
	var bus:=AudioServer.get_bus_index(key)
	if bus<0:return
	var effect:AudioEffectAmplify=_amps.get(key)
	if effect!=null:
		for n in AudioServer.get_bus_effect_count(bus):
			if AudioServer.get_bus_effect(bus,n)==effect:return
	else:
		effect=AudioEffectAmplify.new()
		effect.volume_db=db
		_amps[key]=effect
	# Keep filter, EQ, panning, limiter, sample and user gains in place.
	AudioServer.add_bus_effect(bus,effect)

func _seat(sc)->void:
	var w=_source.get_ref() if _source else null
	if not is_instance_valid(w) or not w.is_inside_tree():return
	if not is_instance_valid(sc) or w.get_tree().current_scene!=sc or sc.get("weapons")!=w:
		if not _amps.is_empty():_release_seat()
		return
	var game=w.get_node_or_null("/root/Game")
	var other=game.get("gun_audio") if is_instance_valid(game) else null
	var own_in:bool=is_instance_valid(w.fx) and w.fx.inside and w.fx._space_set
	var others_in:bool=is_instance_valid(other) and other.inside
	var bits:=int(own_in)+2*int(others_in)
	var tick:=Engine.get_physics_frames()
	# A layout can be rebuilt during a sortie. Check by resource identity.
	if bits==_camera_bits and AudioServer.bus_count==_bus_count and tick<_verify_at:return
	_camera_bits=bits
	_verify_at=tick+30
	_bus_count=AudioServer.bus_count
	var own:float=_OWN_PROFILE.SPACE[false][1]-_OWN_PROFILE.SPACE[true][1] if own_in else 0.
	var world:float=_OTHER_PROFILE.OUTSIDE_DB-_OTHER_PROFILE.SEAT_DB if others_in else 0.
	_camera_gain(&"OwnGun",own)
	for i in _OTHER_PROFILE.BUSES:_camera_gain("Guns%d"%i,world)
	for i in _OTHER_PROFILE.EMP_VOICES:_camera_gain("GunsE%d"%i,world)
	_camera_gain(&"GunsMany",world)


func bind(w:Node)->void:
	_unbind()
	_source=weakref(w)
	w.tree_exiting.connect(_unbind)
	voices.clear()
	prev.clear()
	_path_keys.clear()
	trace="--mix-log" in OS.get_cmdline_user_args()
	for n in w.get_children():
		if n.get_script() and n.get_script().resource_path=="res://scripts/rifle_fx.gd":
			# Leave all native 36 mm loop, shot, tail and mechanical layers intact.
			voices.append_array(n.find_children("*","AudioStreamPlayer",true,false))
	if trace:print("MIX pool ",voices.size())

# Cache only the filename classification, never the current voice, bus,
# gain or weapon. An empty basename still needs live checks on every pass.
func _path_key(path:String)->String:
	if _path_keys.has(path):return _path_keys[path]
	var name:=path.get_file().get_basename().to_lower()
	var key:=""
	if name.begins_with("ac57_"):key="ac57"
	elif name.begins_with("slug120b_"):key="slug120b"
	elif name=="mk57_mk46":key="mk57"
	elif name=="oth1200":key="oth1200"
	elif name=="":key="@memory"
	_path_keys[path]=key
	return key

func update(sc)->void:
	if not is_instance_valid(sc):return
	_seat(sc)
	var model=sc.get("player_model")
	var held:String=model.livery.get("rifle","") if is_instance_valid(model) else ""
	for a in voices:
		if not is_instance_valid(a):continue
		if not a.playing or not a.stream:
			prev.erase(a)
			continue
		var stream:AudioStream=a.stream
		var key:=_path_key(stream.resource_path)
		# Mod WAVs are loaded from memory by the native player and have no path.
		if key=="@memory":
			key=""
			if is_equal_approx(stream.get_length(),1.22):key="slug120b"
			elif str(a.bus).begins_with("OwnGun"):
				if held=="oth1200" and absf(stream.get_length()-2.25)<.01:key="oth1200"
				elif held=="mk57" and absf(stream.get_length()-.49)<.01:key="mk57"
		if key=="":
			prev.erase(a)
			continue
		var old:float=a.volume_db
		if prev.has(a) and prev[a][0]==stream and is_equal_approx(old,prev[a][1]):continue
		var gain:=BOOSTED_GAIN if key in ["ac57","mk57","slug120b"] else PREVIOUS_GAIN
		# The JF and the pylon guns share a sample. Only the held JF gets the larger boost.
		if key=="slug120b" and held=="jf120" and sc.weapons.last_slot=="arms":
			gain=JF_GAIN
		a.volume_db=old+linear_to_db(gain)
		prev[a]=[stream,a.volume_db]
		shots[key]=int(shots.get(key,0))+1
		if trace:print("MIX ",key," ",stream.resource_path.get_file().get_basename().to_lower()," length=",stream.get_length()," ",a.bus," base=",old," db=",a.volume_db," ratio=",db_to_linear(a.volume_db-old))
