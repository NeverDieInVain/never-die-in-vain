extends RefCounted
## Fixed scenery for the Sado free-flight map. Replace the parked vehicles with
## the evacuation's actors when a sortie starts using these staging areas.
const VEHICLES := preload("res://scripts/ally_meshes.gd")
const CONCRETE := Color(0.53,0.54,0.53)
const PAINT := Color(0.98,0.77,0.29)
const WHITE := Color(0.88,0.89,0.84)
const RED := Color(0.77,0.24,0.13)
const STEEL := Color(0.22,0.28,0.32)
const SEA_GREEN := Color(0.12,0.46,0.47)
const DECK := 4.25
const STRUCTURE := preload("res://scripts/defence_meshes.gd")
const GLASS := Color(0.055,0.145,0.18)
const ASPHALT := Color(0.20,0.235,0.24)
const OXIDE := Color(0.66,0.075,0.035)
var props: Props
var quay_z := INF
var st := SurfaceTool.new()
var bus_mesh: Mesh
var bus_mat: Material
var buses: Array[Transform3D] = []
var fittings := SurfaceTool.new()
var frames := STRUCTURE.MB.new()


# Separate small trim by location so a camera at one pier doesn't draw all three.
# Godot measures the distance to the centre of the bounding box.
class CloseDetail extends MeshInstance3D:
	func _ready() -> void:
		Game.quality_changed.connect(_update_range)
		_update_range()

	func _update_range() -> void:
		visibility_range_end = mesh.get_aabb().size.length() * 0.5 + float(Game.gfx("buildings"))
		visibility_range_end_margin = 32.0


func _trim(c: Vector3, size: Vector3, tint: Color) -> void:
	props._box(fittings, AABB(_at(c) - size * 0.5, size), tint)


func _finish_trim(label: String) -> void:
	fittings.generate_normals()
	var batch := CloseDetail.new()
	batch.name = "Sado" + label
	batch.mesh = fittings.commit()
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	batch.material_override = PropDetail.vc("metal", 2.0)
	batch.set_meta("sado_boxes", true)
	props.add_child(batch)
	fittings = SurfaceTool.new()
	fittings.begin(Mesh.PRIMITIVE_TRIANGLES)


# Low, striped storm parapets on the outside edge. Leave the service lane open.
func _breakwater(x: float, z: float, side: int) -> void:
	_deck(x,z+208.5,25,497)
	_deck(x-side*256,z+470,536,26)
	var beacon := _at(Vector3(x-side*500,DECK,z+470))
	var col := OXIDE if side == -1 else SEA_GREEN
	for k in 4:
		frames.prism(beacon+Vector3.UP*k*8,beacon+Vector3.UP*(k+1)*8,5.0-k*0.6,4.4-k*0.6,12,col if k%2==0 else WHITE)
	frames.prism(beacon+Vector3.UP*32,beacon+Vector3.UP*34,2.6,5.3,12,STEEL)
	frames.prism(beacon+Vector3.UP*34,beacon+Vector3.UP*35,5.3,5.3,12,col)
	frames.prism(beacon+Vector3.UP*35,beacon+Vector3.UP*40,3,3,10,Color(1,0.86,0.46))
	frames.prism(beacon+Vector3.UP*40,beacon+Vector3.UP*42,4.1,0.6,10,col)
	props.solids.append(AABB(beacon-Vector3(4,0,4),Vector3(8,42,8)))
	for leg in 2:
		var start := Vector3(x,DECK,z-40) if leg == 0 else Vector3(x+side*12,DECK,z+470)
		var along := Vector3.BACK if leg == 0 else Vector3.LEFT*side
		var out := Vector3.RIGHT*side if leg == 0 else Vector3.BACK
		var length := 497.0 if leg == 0 else 536.0
		var mid := start+along*(length*0.5)
		var span := along.abs()*length
		_box(mid+out*10.6+Vector3.UP*0.85,span+out.abs()*3.2+Vector3.UP*1.7,Color(0.35,0.38,0.39))
		_box(mid+out*10.6+Vector3.UP*1.84,span+out.abs()*3.5+Vector3.UP*0.28,WHITE)
		_box(mid-out*9+Vector3.UP*0.05,span+out.abs()*0.55+Vector3.UP*0.10,PAINT)
		for i in int(length/12):
			var at := start+along*(6+i*12)
			_trim(at+out*8.96+Vector3.UP*1.0,along.abs()*5+out.abs()*0.18+Vector3.UP*0.72,PAINT if i%2==0 else GLASS)
			_trim(at+along*5+Vector3.UP*0.029,along.abs()*0.24+out.abs()*17+Vector3.UP*0.058,ASPHALT)
			_trim(at-out*10.5+Vector3.UP*0.5,Vector3(1.35,1,1.35),STEEL)
			# Interlocking concrete wave armour, spaced beyond the seaward face.
			for j in 2:
				var p := at+along*(j*6-3)+out*(14.8+j*1.9)+Vector3.DOWN*(2.5+0.55*(i%3))
				_trim(p,along.abs()*5.25+out.abs()*6.8+Vector3.UP*5.5,Color(0.32,0.34,0.32) if (i+j)%2==0 else CONCRETE)
		_finish_trim("Arm%d_%d" % [side,leg])


# One legible roof number per berth, readable on the inland approach.
func _roof_mark(p: Vector3, number: int, col: Color) -> void:
	_box(p+Vector3.UP*0.06,Vector3(30,0.12,41),col)
	for k in 3:
		if number != 1 or k == 2:
			_box(p+Vector3(0,0.18,14-k*14),Vector3(16,0.12,3),WHITE)
	for k in 2:
		var dx := 0.0 if number == 1 else (-6.5 if number == 2 and k == 1 else 6.5)
		_box(p+Vector3(dx,0.18,7-k*14),Vector3(3,0.12,11),WHITE)


func _terminal(p: Vector3, number: int, col: Color) -> void:
	_box(p+Vector3.UP*6,Vector3(92,12,48),WHITE,true)
	_box(p+Vector3.UP*8,Vector3(93,5,49),GLASS)
	_box(p+Vector3.UP*12,Vector3(99,1.5,55),STEEL)
	_roof_mark(p+Vector3.UP*12.75,number,col)
	_box(p+Vector3(53.5,5,0),Vector3(15,0.9,48),col)
	_box(p+Vector3(46.15,2.2,0),Vector3(0.3,4.4,36),GLASS)
	for side in [-1,1]:
		_box(p+Vector3(0,4.8,side*24.3),Vector3(92,1.0,0.6),col)
		for i in range(-5,6):
			_trim(p+Vector3(i*8,8,side*24.63),Vector3(0.5,5.4,0.32),WHITE)
			_trim(p+Vector3(i*8,2.6,side*24.09),Vector3(5.6,2.35,0.18),GLASS)
		for i in range(-3,4):
			_trim(p+Vector3(side*46.63,8,i*6),Vector3(0.3,5.3,0.5),WHITE)
		for i in range(-1,2):
			_trim(p+Vector3(side*32,13.9,i*12),Vector3(10,2.3,7),CONCRETE)
			_trim(p+Vector3(side*32,15.2,i*12),Vector3(8,0.3,5),GLASS)
	for i in range(-2,3):
		_box(p+Vector3(59.5,2.275,i*10),Vector3(0.85,4.55,0.85),STEEL)
		_trim(p+Vector3(46.42,2.15,i*8),Vector3(0.24,4.3,0.45),WHITE)
	for i in range(-6,7):
		_trim(p+Vector3(69,0.08,i*1.55),Vector3(12,0.08,0.72),WHITE)


func build(p: Props, f: Dictionary) -> void:
	props = p
	fittings.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	bus_mesh = VEHICLES.build("bus").hull
	bus_mat = PropDetail.vc("metal", 2.0, false)
	_muster(f.shelter[0], f.shelter[1])
	_finish_area("Shelter")
	_last_line(f.junction[0], f.junction[1])
	_finish_area("Junction")
	var z: float = f.quay[1]
	quay_z = z
	# Pave straight through to the edge of the east-west port road.
	_deck(f.quay[0], z-72.0, 1940.0, 250.0)
	_box(Vector3(f.quay[0],DECK+0.02,z-158),Vector3(1940,0.04,53),STEEL)
	for i in 96:
		_box(Vector3(f.quay[0]-950+i*20,DECK+0.06,z-158),Vector3(10,0.08,0.56),PAINT)
	var evac := Evac.new()
	for i in f.piers.size():
		_berth(float(f.piers[i]), z, evac, i+1)
		_finish_trim("Berth%d" % (i+1))
	for signum in [-1, 1]:
		var end_x: float = f.quay[0]+signum*1030.0
		_breakwater(end_x,z,signum)
	var steelwork := MeshInstance3D.new()
	steelwork.name = "SadoHarbour"
	steelwork.mesh = frames.commit()
	steelwork.material_override = PropDetail.vc("metal", 3.0)
	steelwork.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	props.add_child(steelwork)
	evac.free()
	_finish_area("Terminal")


# Give each site its own bounds. A single mesh spanning the valley drew all
# the port markings at the shelter, and the reverse. Batch parked buses locally.
func _finish_area(label: String) -> void:
	var scenery := props._add(st)
	scenery.name = "Sado" + label
	scenery.set_meta("sado_boxes",true)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	if buses.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bus_mesh
	mm.instance_count = buses.size()
	for i in buses.size():
		mm.set_instance_transform(i,buses[i])
	var group := MultiMeshInstance3D.new()
	group.name = "Sado" + label + "Buses"
	group.multimesh = mm
	group.material_override = bus_mat
	group.visibility_range_end = 3200.0
	group.visibility_range_end_margin = 125.0
	props.add_child(group)
	buses.clear()


# Terminal plans measure outwards from the quay. Ships face north into Ryotsu Bay.
func _at(c: Vector3) -> Vector3:
	if quay_z != INF:
		c.z = 2.0*quay_z-c.z
	return c


func _box(c: Vector3, size: Vector3, tint: Color, solid := false) -> void:
	var box := AABB(_at(c) - size * 0.5, size)
	props._box(st, box, tint)
	if solid:
		props.solids.append(box)


func _deck(x: float, z: float, width: float, length: float) -> void:
	var box := AABB(_at(Vector3(x,-10,z))-Vector3(width*0.5,0,length*0.5), Vector3(width,DECK+10,length))
	props._box(st, box, CONCRETE)
	var wall := SeawallSite.current
	wall.quay_decks.append(box)
	wall.quay_min_z = minf(wall.quay_min_z, box.position.z)


func _bus(x: float, y: float, z: float) -> void:
	buses.append(Transform3D(Basis(Vector3.UP,PI if quay_z == INF else 0.0),_at(Vector3(x,y,z))))


func _muster(x: float, z: float) -> void:
	var shelter := load("res://assets/seawall/shelter.glb") as PackedScene
	for side in [-1,1]:
		var sx: float = x+side*101.0
		var y := Terrain.height(sx,z)+0.25
		_box(Vector3(sx,y-0.6,z),Vector3(138,1.2,238),CONCRETE)
		_box(Vector3(x+side*20.5,y-0.5,z),Vector3(23,1,145),STEEL)
		# Keep both bus queues on a marked strip beside the through road.
		_box(Vector3(x+side*68.5,y+0.02,z),Vector3(35,0.04,228),ASPHALT)
		for k in range(-2,3):
			var sz := z+k*42
			var n := shelter.instantiate() as Node3D
			n.position = Vector3(x+side*143.0,y,sz)
			n.rotation.y = side*PI/2
			props.add_child(n)
			var m := n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
			props.solids.append(n.transform * m.transform * m.get_aabb())
			# Covered boarding point and a pedestrian crossing from the shelter.
			var pad := Vector3(x+side*92,y,sz)
			for d in [-1,1]:
				_box(pad+Vector3(0,2.3,d*9),Vector3(0.85,4.6,0.85),STEEL)
			_box(pad+Vector3.UP*4.95,Vector3(10,0.7,24),SEA_GREEN)
			_box(pad+Vector3.UP*5.36,Vector3(2.5,0.12,24),PAINT)
			for j in range(-4,5):
				_trim(pad+Vector3(side*14,0.05,j*1.6),Vector3(16,0.1,0.75),WHITE)
			for offset in [54,68,82]:
				_trim(Vector3(x+side*offset,y+0.1,sz+5),Vector3(0.4,0.12,32),PAINT)
			_bus(x+side*62.0,y+0.05,sz)
			_bus(x+side*75.0,y+0.05,sz+13.0)
		# Red and white marker towers above the two queues.
		_mast(Vector3(sx,y,z+108))
		_finish_trim("Shelter%d" % side)


func _mast(at: Vector3) -> void:
	for i in 5:
		_box(at+Vector3(0,4+i*8,0),Vector3(2,8,2),RED if i%2==0 else WHITE)
	_box(at+Vector3(0,40,0),Vector3(7,2,4),STEEL)
	_box(at+Vector3(0,41,0),Vector3(6,1,3),WHITE)
	props.solids.append(AABB(_at(at)-Vector3(1,0,1),Vector3(2,42,2)))


func _last_line(x: float, z: float) -> void:
	# Staggered positions looking back up the expressway. Both roads stay open.
	for side in [-1,1]:
		for k in 2:
			var px: float = x + side*(105+k*155)
			if side > 0:
				px += 110.0  # The lakeshore link bends east here.
			var pz := z + 110 + k*22
			var y := Terrain.height(px,pz)
			_box(Vector3(px,y+2,pz),Vector3(94,8,9),CONCRETE,true)
			_box(Vector3(px,y+6,pz),Vector3(88,0.5,6),STEEL)
			# Recessed-looking observation slots and striped end markers on the approach face.
			for i in range(-2,3):
				_box(Vector3(px+i*15,y+4.1,pz+4.6),Vector3(10,1.05,0.2),GLASS)
				_box(Vector3(px+i*15,y+4.9,pz+5.0),Vector3(11,0.45,1.0),STEEL)
			for d in [-1,1]:
				for i in 4:
					_box(Vector3(px+d*42,y+1.1+i*1.3,pz+4.68),Vector3(5,1.3,0.36),PAINT if i%2 else GLASS)
			for d in [-1,1]:
				_box(Vector3(px+d*39,y+3,pz-5),Vector3(9,7,4),CONCRETE,true)
			if k == 0:
				_mast(Vector3(px,y,pz+16))


func _berth(x: float, z: float, evac: Evac, number: int) -> void:
	var col: Color = [SEA_GREEN,OXIDE,Color(0.12,0.27,0.55)][number-1]
	_box(Vector3(x,DECK+0.018,z-57),Vector3(136,0.036,138),ASPHALT)
	# The apron ends at +53. A 36 m finger pier extends another 197 m.
	_deck(x,z+151.5,36,197)
	for side in [-1,1]:
		_box(Vector3(x+side*15.5,DECK+0.07,z-145),Vector3(0.55,0.12,96),PAINT)
		_box(Vector3(x+side*15.5,DECK+0.075,z+127),Vector3(0.55,0.08,232),PAINT)
		for i in 12:
			_box(Vector3(x+side*18,DECK-3,z+62+i*16),Vector3(1.2,7,2),STEEL)
			_trim(Vector3(x+side*18,DECK+0.72,z+62+i*16),Vector3(1.45,0.44,2.25),PAINT)
		_box(Vector3(x+side*47,DECK+0.07,z+38),Vector3(54,0.14,2.4),col)
		for i in 20:
			_trim(Vector3(x+side*(24+i*8),DECK+0.064,z+51),Vector3(4,0.128,1.7),PAINT if i%2==0 else GLASS)
		for i in 7:
			_box(Vector3(x+side*(24+i*7),DECK+0.076,z-46),Vector3(0.32,0.08,105),WHITE)
		for i in 4:
			_bus(x+side*(27.5+i*7),DECK+0.03,z-74+i*7)
	for i in 18:
		_box(Vector3(x,DECK+0.065,z-104+i*19),Vector3(0.48,0.08,9),WHITE)
	var ship := evac._ship_mesh(0)
	ship.position = _at(Vector3(x+26.5,0,z+190))
	props.add_child(ship)
	props.solids.append(AABB(_at(Vector3(x+20,0,z+222)),Vector3(13,14,64)))
	_box(Vector3(x+19.6,DECK+0.08,z+177),Vector3(4.5,0.25,7),STEEL)
	# Ferry terminal, glass strip and canopy on the landward side.
	_terminal(Vector3(x-141,DECK,z-43),number,col)
	_mast(Vector3(x-75,DECK,z+38))
	# Portal crane and cargo stacks outside the approach lane.
	var c := Vector3(x+136,DECK,z+20)
	for i in [-1,1]:
		for j in [-1,1]:
			_box(c+Vector3(i*14,19,j*14),Vector3(3,38,3),RED,true)
		_box(c+Vector3(i*14,38,7),Vector3(4,5,54),RED)
		_box(c+Vector3(i*13,51,4),Vector3(3,24,3),WHITE)
		_box(c+Vector3(i*13,63,4),Vector3(3.5,3,3.5),RED)
		# Stays and knee braces share one static mesh with both harbour lights.
		for tip in [-24,48,89]:
			frames.beam(_at(c+Vector3(i*13,63,4)),_at(c+Vector3(i*13,41,tip)),0.82,STEEL)
		for d in [-1,1]:
			frames.beam(_at(c+Vector3(i*14,12,d*14)),_at(c+Vector3(i*14,36,0)),1.4,RED)
			_box(c+Vector3(i*14,1.5,d*14),Vector3(5,3.2,8),STEEL)
		_trim(c+Vector3(i*3,24,56),Vector3(0.29,15,0.29),GLASS)
	_trim(c+Vector3(0,16,56),Vector3(11,1.4,4),PAINT)
	_box(c+Vector3(0,43,-19),Vector3(20,5,14),WHITE)
	_box(c+Vector3(0,44,-19),Vector3(20.4,2.4,14.4),GLASS)
	_box(c+Vector3(0,39,32),Vector3(33,5,119),RED)
	_box(c+Vector3(0,34,56),Vector3(9,5,9),STEEL)
	for k in 4:
		for j in 5:
			var h := 3.0*(1+((k*3+j*7)%3))
			var cargo: Color = [RED, SEA_GREEN, STEEL, WHITE][(j+k*3)%4]
			_box(c+Vector3(-31+j*15,h*0.5,-56-k*6),Vector3(13,h,4),cargo)
	props.solids.append(AABB(_at(c+Vector3(-38,0,-54)),Vector3(74,8,22)))
