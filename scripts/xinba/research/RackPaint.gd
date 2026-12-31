extends RefCounted
# Read the colours actually on this model, including the factory preview.
# Never consult the local pilot's preferences for a remote shoulder.
const Factory=preload("res://scripts/xinba/research/OriginalPaint.gd")
const EXTERNAL:=["phenix","pod16","mltms18","aim54cpp","r376m"]
const STAMP:=&"_xb_rack_coat"

static func palette(m)->Array:
	if not is_instance_valid(m):return []
	if m.has_meta(Factory.META):
		var stock:Dictionary=Factory.PAINT.get(m.style_id(),{})
		if stock.has("lt") and stock.has("dk"):return [Color(stock.lt),Color(stock.dk)]
	var coat:Dictionary=m.style_state.get("v3_P",{})
	if coat.get("lt") is Color and coat.get("dk") is Color:return [_plain(coat.lt,m,"main"),_plain(coat.dk,m,"trim")]
	return []

# A camo coat is a texture: NDIV stores white at half alpha in its place
# (MechModel._paint). The racks have no camo, so use the livery's own colour.
static func _plain(colour:Color,m,key:String)->Color:
	return Livery.col(m.livery,key) if absf(colour.a-.5)<.1 else colour

static func _material(source:BaseMaterial3D,colour:Color,cache:Dictionary)->BaseMaterial3D:
	if not cache.has(source):
		var copy:=source.duplicate() as BaseMaterial3D
		colour.a=source.albedo_color.a
		copy.albedo_color=colour
		cache[source]=copy
	return cache[source]

static func fit(m)->void:
	var id:String=m.livery.get("rack","")
	if id not in EXTERNAL:return
	var pads:Array=m.style_state.get("v3_pads",[])
	if pads.is_empty():return
	var colours:=palette(m)
	if colours.is_empty():return
	for i in mini(2,pads.size()):
		if not is_instance_valid(pads[i]):continue
		var rack=pads[i].get_node_or_null("PauldronRack"+str(i))
		if not is_instance_valid(rack):continue
		var saddle=rack.get_node_or_null("Saddle")
		if not saddle is MeshInstance3D or not saddle.mesh:continue
		# Native racks may arrive a frame before the three-rib support.
		var mesh_id:int=saddle.mesh.get_instance_id()
		if rack.has_meta(STAMP):
			var last:Array=rack.get_meta(STAMP)
			if last.size()==4 and last[0]==id and last[1]==colours[0] and last[2]==colours[1] and last[3]==mesh_id:continue
		if not rack.has_node("Missile1"):continue
		var primary:={}
		for part in rack.find_children("*","MeshInstance3D",true,false):
			var role:=String(part.name).get_slice("_",String(part.name).count("_"))
			if role not in ["armor","round"]:continue
			if part.material_override is BaseMaterial3D:
				part.material_override=_material(part.material_override,colours[0],primary)
		# Mesh resources are shared between all pilots. Only override this
		# saddle instance, leaving the projectile sockets and lid nodes intact.
		var secondary:={}
		if saddle.material_override is BaseMaterial3D:
			saddle.material_override=_material(saddle.material_override,colours[1],secondary)
		else:
			for j in saddle.mesh.get_surface_count():
				var src=saddle.mesh.surface_get_material(j)
				if src is BaseMaterial3D:
					var tone:Color=colours[1]
					if saddle.mesh is ArrayMesh:
						match saddle.mesh.surface_get_name(j):
							"f14_armor":tone=colours[0]
							"f14_trim":tone=colours[1].lerp(colours[0],.48)
							"f14_frame":tone=colours[1].darkened(.30)
					saddle.set_surface_override_material(j,_material(src,tone,secondary))
		rack.set_meta(STAMP,[id,colours[0],colours[1],mesh_id])
