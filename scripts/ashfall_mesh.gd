extends RefCounted
## Shared mesh kit, authored in metres. Repeated per district via MultiMesh.
const WALL := Color(.25,.245,.225,1)
const SLAB := Color(.31,.294,.254,.72)
const ROOF := Color(.24,.23,.21,.53)
const DARK := Color(.036,.033,.031,.23)
const STEEL := Color(.095,.068,.052,.14)
const LOST := [2,5,4,4,1,4,2,6,7,1,3,3,0,0,0]

static func spine_ratio(index: int) -> float:
	if index>=Plan.VIADUCT:
		return 1.0
	return clampf(.25+.16*(index%4),.32,.72)

var st := SurfaceTool.new()
var rng := RandomNumberGenerator.new()
var _detail := PackedInt32Array()
var _corners := 0

func _begin() -> void:
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_detail.clear()
	_corners = 0

func _finish() -> ArrayMesh:
	# Index only identical attributes. Facade seams and hard normals stay split.
	st.index()
	var arrays := st.commit_to_arrays()
	var full: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	assert(full.size() == _corners)
	var lods := {}
	if not _detail.is_empty():
		# SurfaceTool preserves corner order when indexing. Drop whole small
		# boxes together, never individual faces of the remaining structures.
		var mid := PackedInt32Array()
		var first := 0
		for start in _detail:
			mid.append_array(full.slice(first,start))
			first = start + 36
		mid.append_array(full.slice(first))
		if not mid.is_empty():
			lods[0.8] = mid
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,[],lods)
	return mesh

func _face(o: Vector3, a: Vector3, b: Vector3, col: Color) -> void:
	_corners += 6
	var n := b.cross(a).normalized()
	var uv := Vector2(a.length(),b.length())
	st.set_normal(n)
	st.set_color(col)
	for f: Vector2 in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
		st.set_uv(f*uv)
		st.add_vertex(o+a*f.x+b*f.y)

func _box(c: Vector3, size: Vector3, col: Color, tilt := 0.0, yaw := 0.0) -> void:
	# Keep broad slabs even if thin. Ribs, exposed rebar and loose chips
	# disappear only when the entire batch is far enough from the camera.
	if int(size.x < 1.8) + int(size.y < 1.8) + int(size.z < 1.8) >= 2:
		_detail.append(_corners)
	var rot := Basis(Vector3.UP,yaw)*Basis(Vector3.BACK,tilt)
	var x := rot.x*size.x
	var y := rot.y*size.y
	var z := rot.z*size.z
	var p := c-(x+y+z)*.5
	_face(p,x,y,col)
	_face(p+x,z,y,col)
	_face(p+x+z,-x,y,col)
	_face(p+z,-z,y,col)
	_face(p+y,x,z,ROOF if col==WALL else col)
	_face(p+z,x,-z,DARK)

# Distinct industrial and transport landmarks use the same material and
# batches as the city. The broken deck sits on a solid ballast embankment.
const Plan := preload("res://scripts/ashfall_plan.gd")
const RUST := Color(.31,.121,.055,.25)
const CHALK := Color(.57,.535,.42,.29)
const IRON := Color(.074,.085,.093,.25)
const BRICK := Color(.246,.119,.072,.29)

func _flyover() -> void:
	_box(Vector3(0,-3.,0),Vector3(145.,49.,34.),Color(.093,.078,.064,.3))
	_box(Vector3(0,23.,0),Vector3(146.,5.,37.6),SLAB)
	_box(Vector3(0,25.6,0),Vector3(146.5,.8,38.),Color(.10,.105,.109,.3))
	for side: float in [-1.,1.]:
		var z := side*17.
		_box(Vector3(0,21.,z),Vector3(144.4,2.6,2.4),STEEL)
		_box(Vector3(0,26.18,z),Vector3(143.,.73,.68),SLAB)
		for bay in range(-3,4):
			var x := bay*21.
			_box(Vector3(x,5.,z),Vector3(4.4,32.,3.),SLAB)
			_box(Vector3(x,18.6,z),Vector3(11.,3.,3.1),SLAB)
			if bay!=3:
				_box(Vector3(x+10.,10.,z-.1*side),Vector3(22.,2.2,1.8),STEEL,side*.75)
			_box(Vector3(x,26.08,side*8.7),Vector3(7.,.12,.39),CHALK)
			if absf(x)<49.:
				_box(Vector3(x,26.5,side*18.6),Vector3(20.,1.18,.67),SLAB)
		_box(Vector3(0,26.08,side*1.3),Vector3(134.,.12,.34),RUST)
		# The roadway has broken off beyond the last pier.
		for i in 8:
			var dx := rng.randf_range(2.,9.)
			_box(Vector3(side*(72.+dx*.3),24.-dx*.28,-15.+i*4.2),Vector3(dx,1.15,3.8),SLAB,-side*rng.randf_range(.16,1.2))
			_box(Vector3(side*75.,23.,-15.+i*4.2),Vector3(dx+4.,.38,.36),STEEL,-side*rng.randf_range(.0,1.35))
	_box(Vector3(0,26.45,0),Vector3(141.,1.05,.93),SLAB)

func _works() -> void:
	_box(Vector3(0,6.,0),Vector3(122.,62.,64.),BRICK)
	for side: float in [-1.,1.]:
		var z := 32.*side
		_box(Vector3(0,24.,z),Vector3(120.,11.,.65),WALL)
		_box(Vector3(0,18.,z),Vector3(123.,1.5,1.2),SLAB)
		for i in range(-5,6):
			_box(Vector3(i*11.,13.,z),Vector3(1.2,46.,1.5),STEEL)
			if i%2==0:
				_box(Vector3(i*11.,5.,z+.19*side),Vector3(9.,15.,1.),IRON)
		for j in 5:
			_box(Vector3(side*61.,6.,j*12.-24.),Vector3(1.,22.,8.),STEEL)
		_box(Vector3(side*61.,27.,0),Vector3(.75,8.,61.),WALL)
	# Collapsed roof monitors and rusting trusses.
	for i in 7:
		var x := i*17.-51.
		_box(Vector3(x,37.15,0),Vector3(15.3,.9,62.),IRON)
		if i in [1,4,5]:
			_box(Vector3(x,38.,-13.),Vector3(14.2,1.2,33.),RUST,.135)
			continue
		_box(Vector3(x,38.7,0),Vector3(14.5,.75,61.4),SLAB,.227)
		_box(Vector3(x+6.7,38.55,0),Vector3(.97,3.2,61.),DARK)
		for z in [-29.,-9.,11.,29.]:
			_box(Vector3(x+6.9,38.55,z),Vector3(1.2,3.4,.75),STEEL)

func _stack() -> void:
	# Paired striped exhaust stacks at different heights, both with physical walls.
	_box(Vector3(0,-4.,0),Vector3(18.,41.,18.),SLAB)
	for i in 10:
		var a := i*TAU/10.
		var b := (i+1)*TAU/10.
		var v := Vector3(cos(a),0,sin(a))*8.85
		var u := Vector3(cos(b),0,sin(b))*8.85
		var line := u-v
		_face(v+Vector3.UP*15.,line,Vector3.UP*40.,BRICK)
		for band in 4:
			var y := 55.+band*10.
			_face(v+Vector3.UP*y,line,Vector3.UP*10.,CHALK if band%2==0 else RUST)
		_face(v+Vector3.UP*95.,line,Vector3.UP*5.,DARK)
		# Cap the annulus with trapezoids. A parallelogram protrudes into
		# the next segment on the inside edge of the chimney.
		st.set_normal(Vector3.UP)
		st.set_color(SLAB)
		_corners += 6
		for pt: Vector3 in [v,u,u*.71,v,u*.71,v*.71]:
			st.set_uv(Vector2(pt.x,pt.z))
			st.add_vertex(pt+Vector3.UP*100.)
		_face(v*.71+Vector3.UP*100.,line*.71,Vector3.DOWN*10.,DARK)
	_box(Vector3(0,98.,0),Vector3(12.3,2.,12.3),DARK)

func tower(index: int,f: Array,near: bool) -> ArrayMesh:
	rng.seed = 431+index
	_begin()
	if index>=Plan.VIADUCT:
		match index:
			Plan.VIADUCT: _flyover()
			Plan.MILL: _works()
			Plan.STACK: _stack()
		return _finish()
	var w := float(f[0])
	var h := float(f[1])
	var d := float(f[2])
	var lost := int(LOST[index])
	var deck := h-4.0*lost
	_box(Vector3(0,deck*.5,0),Vector3(w,deck,d),WALL)
	# A collapsed corner. Each surviving plate steps back towards the standing lift core.
	var side := -1.0 if index%2==0 else 1.0
	var spine := spine_ratio(index)
	var cx := side*w*(1.-spine)*.5
	var cz := d*.079
	# Stop the core just inside the last plate. Never give two batches
	# the same top surface, even where the torn plate covers only one side.
	var inset := .18 if near else 0.
	_box(Vector3(cx,deck+lost*2.-inset*.5,cz),Vector3(w*spine-.15,lost*4.-inset,d*.84),WALL)
	if near:
		for j in lost:
			var frac := float(j+1)/lost
			var ww := w*minf(.997,spine + (1.-spine)*(1.0-.68*frac)*rng.randf_range(.77,1.18))
			var shift := side*(w-ww)*.5
			var yy := deck+(j+1)*4.
			var dd := d*rng.randf_range(.77,.99)
			_box(Vector3(shift,yy-.28,0),Vector3(ww,.56,dd),SLAB)
			# Daylight between floors, broken pilings, peeled floor edges.
			for k in range(1,ceili(ww/7.)):
				if k*7. > ww-1. or k*7.<spine*w-1.:
					continue
				for s in [-1.,1.]:
					var px := side*(w*.5-k*7.)
					_box(Vector3(px,yy-2.,s*(dd*.5-1.)),Vector3(.8,3.56,.8),DARK)
			_box(Vector3(shift-side*(ww*.5+1.2),yy-1.3,rng.randf_range(-.21,.21)*d),Vector3(6.,.58,dd*.43),SLAB,side*.44,.09)
		# Recessed parapets and vertical structural ribs break the flat silhouette.
		for s in [-1.,1.]:
			_box(Vector3(0,deck+.41,s*(d*.5-.48)),Vector3(w-.28,.83,.74),SLAB)
			for i in range(1,ceili(w/13.)):
				_box(Vector3(-w*.5+13.*i,deck*.5,s*(d*.5+.19)),Vector3(.63,deck-.32,.69),SLAB)
		for j in range(1,ceili(deck/8.)):
			for s in [-1.,1.]:
				_box(Vector3(0,8.*j,s*d*.5),Vector3(w-.46,.61,1.65),SLAB)
		for j in 12:
			var l := rng.randf_range(.9,4.5)
			_box(Vector3(cx-side*w*spine*.46,h+l*.42,rng.randf_range(-.31,.36)*d),Vector3(.19,l,.2),STEEL,rng.randf_range(-.36,.36))
		for j in 3:
			_box(Vector3(cx,h+.77,cz+(j-1)*d*.22),Vector3(w*spine*.21,1.54,d*.117),SLAB)
		for j in 14:
			var sx := -side*(w*.5-rng.randf_range(1.6,w*(1.-spine)*.65))
			_box(Vector3(sx,deck+.24,rng.randf_range(-.38,.38)*d),Vector3(rng.randf_range(1.,6.),.85,2.),STEEL if j%4==0 else SLAB,rng.randf_range(-.4,.4),rng.randf_range(-2.,2.))
	# A heavy skirt into the ground, also on the low side of a subsided block.
	_box(Vector3(0,-14.8,0),Vector3(w-.06,30.,d-.06),DARK)
	return _finish()

# A wedge of crushed concrete under the upper plates. Sink the broken
# perimeter below the tangent plane so the downhill edges meet the slope.
func _scree(index: int) -> void:
	var tip := Vector3(-6.+9.*index,3.5,-2.+3.*index)
	var rim := PackedVector3Array()
	for i in 13:
		var a := TAU*i/13.
		var radius := 1.+.15*sin(i*3.6+index)
		rim.append(Vector3(cos(a)*42.*radius,-4.7,sin(a)*25.*radius))
	for i in 13:
		var p := rim[i]
		var q := rim[(i+1)%13]
		st.set_normal((q-tip).cross(p-tip).normalized())
		st.set_color(Color(.163,.142,.125,.31) if i%3 else Color(.121,.115,.104,.31))
		_corners += 3
		for pt: Vector3 in [tip,p,q]:
			st.set_uv(Vector2(pt.x,pt.z))
			st.add_vertex(pt)

func rubble(index: int) -> ArrayMesh:
	rng.seed = index+1781
	_begin()
	_scree(index)
	# A pancake of collapsed, rotated floors and torn girders in a 65 x 40 m footprint.
	for i in 7:
		var h := rng.randf_range(1.45,3.2)
		_box(Vector3(rng.randf_range(-12,12),h*.45,rng.randf_range(-7,7)),Vector3(rng.randf_range(14.,41.),h,rng.randf_range(7.,18.)),SLAB if i%3 else DARK,rng.randf_range(-.19,.19),rng.randf_range(-.4,.4))
	for i in 23:
		var size := rng.randf_range(.4,4.1)
		var p := Vector3(rng.randfn(0,16.),rng.randf_range(-.2,1.9),rng.randfn(0,9.))
		var c := rng.randf_range(.052,.24)
		_box(p,Vector3(size*1.65,size*.69,size),Color(c,c*.95,c*.87,.31),rng.randf_range(-.74,.74),rng.randf()*TAU)
	for i in 9:
		var p := Vector3(rng.randf_range(-17,17),1.7,rng.randf_range(-11,11))
		_box(p,Vector3(.39,rng.randf_range(3.,9.),.48),STEEL,rng.randf_range(-1.5,1.5),rng.randf()*TAU)
	return _finish()

# A collapsed perimeter, dislocated column stubs and a fan of concrete fragments.
# One combined mesh. No individual physics shapes or nodes for the small debris.
func foundation(index: int) -> ArrayMesh:
	rng.seed = 9109+index
	_begin()
	for i in 9:
		for side: float in [-1.,1.]:
			if rng.randf()<.24:
				continue
			var h := rng.randf_range(.4,3.5)
			var center := Vector3((i-4)*10.,h*.33,side*16.)
			_box(center,Vector3(1.3,h+1.,1.6),STEEL if i%3==0 else DARK,rng.randf_range(-.5,.5))
			if rng.randf()<.6:
				_box(center+Vector3(4.,-h*.24,0),Vector3(9.,h*.7+1.,1.3),SLAB,rng.randf_range(-.23,.23))
	for i in 16:
		var c := rng.randf_range(.056,.25)
		var tilt := rng.randf_range(-.24,.24)
		var width := rng.randf_range(4.,21.)
		_box(Vector3(rng.randf_range(-37.,37.),rng.randf_range(.2,1.8),rng.randf_range(-13.,13.)),Vector3(width,rng.randf_range(.48,1.5),rng.randf_range(2.,9.)),Color(c,c*.87,c*.76,.27),tilt,rng.randf_range(-.72,.72))
	for i in 21:
		var size := rng.randf_range(.54,2.45)
		var c := rng.randf_range(.045,.23)
		var pp := Vector3(rng.randf_range(-55.,55.),.05,rng.randf_range(-26.,32.))
		_box(pp,Vector3(size*1.64,size*.82,size),Color(c,c*.94,c*.9,.24),rng.randf_range(-.8,.8),rng.randf()*TAU)
	return _finish()
