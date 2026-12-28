extends "res://scripts/decal_editor.gd"
var hulls
func _init(editor:LoadoutEditor)->void:
	super(editor)
func _xb()->bool:
	return hulls!=null and is_instance_valid(E.mech) and E.mech.custom!="" and hulls.local_marks(E.mech.custom)
func active()->bool:
	if _xb():return E.tab=="decals"
	return super.active()
func build_tab(left:VBoxContainer,right:VBoxContainer)->void:
	if not _xb():
		super.build_tab(left,right)
		return
	# The stock palette performs its own supported-model test even if
	# active() is true. Only present the custom ID while it builds the UI.
	var m=E.mech
	var key:String=m.custom
	var base:String=m.style
	var old_dest:Array=hulls.bind_marks(m)
	var old_liv:Dictionary=m.livery
	m.livery=old_liv.duplicate(true)
	m.livery.marks={key:hulls.saved(key)}
	m.style=key
	m.custom=""
	super.build_tab(left,right)
	m.custom=key
	m.style=base
	m.livery=old_liv
	hulls.restore_marks(m,old_dest)
func _own()->bool:
	if _xb():return hulls.paints.has_section_key("marks",E.mech.custom)
	return super._own()
func _take()->void:
	if not _xb():
		super._take()
		return
	var m=E.mech
	var code:String=m.custom
	var old_style:String=m.style
	m.style=code
	var old_liv:Dictionary=m.livery
	m.livery=old_liv.duplicate(true)
	m.livery.marks={m.style:hulls.saved(code)}
	m.custom=""
	super._take()
	m.style=old_style
	m.custom=code
	m.livery=old_liv
	list.assign(hulls.saved(code))
	_show()
func _write(own:bool=true)->void:
	if not _xb():
		super._write(own)
		return
	# Use the game's local image cache so a placed PNG is available before
	# the next visit to the image browser, including a direct mission start.
	if own:
		var images=load("res://scripts/decal_images.gd")
		for item in list:
			var id:String=item.get("d","")
			if id.begins_with("c:") and hulls.decals.is_hash(id.substr(2)):
				images.keep(id.substr(2))
	hulls.put(E.mech.custom,list if own else [])
	_show()
func _show()->void:
	if _xb():hulls.show(E.mech,list,_ghost)
	else:super._show()
func _xf(part:String)->Transform3D:
	if _xb() and part=="hips":
		var dest:Array=hulls.mark_destination(E.mech)
		if not dest.is_empty():return dest[0].global_transform*dest[1]
	return super._xf(part)
func _mark_at(p:Vector2,d:String,top:Vector3,turn:float,s:float,tell:bool=false)->Dictionary:
	if not _xb():return super._mark_at(p,d,top,turn,s,tell)
	var m=E.mech
	var k:String=m.custom
	var old_style:String=m.style
	var old_dest:Array=hulls.bind_marks(m)
	m.style=k
	m.custom=""
	var result=super._mark_at(p,d,top,turn,s,tell)
	m.style=old_style
	m.custom=k
	hulls.restore_marks(m,old_dest)
	return result

# 0.7.9 names decal sets by style. The native callbacks run after build_tab
# has restored the donor style. Use the custom ID only for a set action,
# leaving custom intact so wear_set still reaches our local _write().
func keep_set(t:String)->void:
	if not _xb():
		super.keep_set(t)
		return
	var m=E.mech
	var donor:String=m.style
	m.style=m.custom
	super.keep_set(t)
	if is_instance_valid(m):m.style=donor
func wear_set(nm:String)->void:
	if not _xb():
		super.wear_set(nm)
		return
	var m=E.mech
	var donor:String=m.style
	m.style=m.custom
	super.wear_set(nm)
	if is_instance_valid(m):m.style=donor
func delete_set(nm:String)->void:
	if not _xb():
		super.delete_set(nm)
		return
	var m=E.mech
	var donor:String=m.style
	m.style=m.custom
	super.delete_set(nm)
	if is_instance_valid(m):m.style=donor
