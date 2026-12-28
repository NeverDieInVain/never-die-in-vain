extends RefCounted
## A single HSST with a forked bow and twin underslung hardpoints.
## The hull and the mounting shoes stay together on one surface in orbit.
const BLACK := Color("121621")
const TILE := Color("242839")
const PANEL := Color("363e53")
const RIM := Color("5f7087")
const SHELL := Color("8595ad")
const DECK := Color("475264")
const MARK := Color("2465ac")
const WINDOW := Color("77d8f5")
const STRIPE := Color("e5ac50")
var skin := ShaderMaterial.new()
var st := SurfaceTool.new()
const MOUNT_X := 8.58
const MOUNT_Y := -11.34

func _tri(a: Vector3,b: Vector3,c: Vector3,col: Color) -> void:
	var n := (c-a).cross(b-a)
	if n.length_squared()<.000001:
		return
	st.set_normal(n.normalized())
	st.set_color(col.srgb_to_linear())
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,col: Color) -> void:
	_tri(a,b,c,col)
	_tri(c,d,a,col)

# Octagonal sections [z, half width, bottom, top, optional lateral displacement].
func _body(x: float, rows: Array, color: Color, trim: Color, cap: Color) -> void:
	var old := PackedVector3Array()
	for i in rows.size():
		var r: Array = rows[i]
		var z := float(r[0])
		var a := float(r[1])
		var lo := float(r[2])
		var hi := float(r[3])
		var cut := minf(a*.37,(hi-lo)*.245)
		var cx := x+(float(r[4]) if r.size()>4 else 0.)
		var loop := PackedVector3Array()
		for p in [Vector2(-a+cut,hi),Vector2(a-cut,hi),Vector2(a,hi-cut),Vector2(a,lo+cut),
				Vector2(a-cut,lo),Vector2(-a+cut,lo),Vector2(-a,lo+cut),Vector2(-a,hi-cut)]:
			loop.append(Vector3(cx+p.x,p.y,z))
		for j in 8:
			var k := (j+1)%8
			var mid := Vector3(cx,(hi+lo)*.5,z)
			if i==0:
				_tri(mid,loop[k],loop[j],cap)
			else:
				_quad(old[j],old[k],loop[k],loop[j],trim if j%2 else color)
			if i==rows.size()-1:
				_tri(mid,loop[j],loop[k],BLACK)
		old = loop

func _bar(x: float,y: float,z: float,w: float,h: float,l: float,c: Color) -> void:
	_body(x,[[z-l*.5,w*.5,y-h*.5,y+h*.5],[z+l*.5,w*.5,y-h*.5,y+h*.5]],c,c,c)

func _wing(s: int) -> void:
	# Recurved delta leading edge, thin upturned tips and a swept tail root.
	var last: Array = []
	for row in [[5.,7.,-24.,35.,2.25],[10.,8.,-14.,34.,1.73],
			[18.,8.7,4.,31.8,1.05],[34.,10.,22.,29.,.68],[39.,10.4,24.5,28.5,.48],
			[41.,12.6,27.,30.6,.4],[42.,16.5,30.6,32.2,.26]]:
		var x := float(row[0])*s
		var y := float(row[1])
		var f := float(row[2])
		var b := float(row[3])
		var h := float(row[4])
		var edge := [Vector3(x,y,f),Vector3(x,y+h*.3,lerpf(f,b,.054)),
			Vector3(x,y+h,lerpf(f,b,.43)),Vector3(x,y+h*.57,lerpf(f,b,.84)),
			Vector3(x,y,b),Vector3(x,y-h*.47,lerpf(f,b,.52))]
		if last.size():
			for j in 6:
				var c: Color = [MARK,RIM,DECK,RIM,DECK,RIM][j]
				_quad(last[j],edge[j],edge[(j+1)%6],last[(j+1)%6],c)
		last = edge
	_bar(42.*s,16.45,31.35,.32,.46,1.43,WINDOW if s>0 else STRIPE)
	# Small triangular control surface on the lower fork.
	var root := Vector3(s*4.6,-.56,-31.)
	var tip := Vector3(s*13.,.44,-18.)
	var back := Vector3(s*7.,1.,-16.)
	_tri(root,tip,back,RIM)
	_quad(root,root+Vector3.DOWN*.45,tip+Vector3.DOWN*.28,tip,SHELL)
	_tri(root+Vector3.DOWN*.45,back,tip+Vector3.DOWN*.28,DECK)

func _saddle(s: int) -> void:
	# Two pads meet the actual plate profile on the mounted pod. The rail and
	# warning stripes stay with the shuttle when the capsule drops away.
	var x := s*MOUNT_X
	_body(x,[[-13.,1.15,-5.2,-1.6],[-9.,2.3,-5.9,-.9],[8.,2.4,-5.9,-.9],[12.,1.4,-5.,-2.]],TILE,DECK,RIM)
	for z in [-5.35,3.6]:
		_bar(x,-6.19,z,14.36,2.12,2.64,PANEL)
		_bar(x,-7.4,z,7.6,.94,2.36,BLACK)
		# The outer guides overlap the shoulders in silhouette. The pod can
		# slide straight down between them, leaving both shoes on the hull.
		for edge in [-1.,1.]:
			var out := float(edge)
			_bar(x+out*7.39,-8.39,z,.9,5.96,2.51,DECK)
			_bar(x+out*7.16,-10.83,z,.69,1.52,2.14,BLACK)
			_bar(x+out*7.83,-7.67,z,.19,1.65,1.86,TILE)
			_bar(x+out*7.87,-9.51,z,.17,.56,2.39,STRIPE)
			_bar(x+out*7.9,-7.71,z,.12,.31,1.37,WINDOW)
		_bar(x+s*2.5,-4.13,z,.7,2.03,2.7,RIM)
	_bar(x,-6.07,-.7,2.4,.58,6.,BLACK)
	_bar(x+s*2.32,-4.28,-.75,.3,.42,5.23,MARK)

func _finish() -> ArrayMesh:
	st.index()
	var mesh := st.commit()
	skin.shader = preload("res://scripts/dive/skin.gdshader")
	mesh.surface_set_material(0,skin)
	return mesh

func shuttle() -> ArrayMesh:
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Forked prow, underslung bay, stepped engine deck and flared tail.
	_body(0,[[-52.,.21,.46,.79],[-48.,2.9,-.44,1.37],[-39.,5.6,-1.86,1.85],
		[-26.,7.44,-3.09,2.12],[-14.,10.6,-4.,4.38],[1.,11.24,-4.27,7.11],[16.,10.,-3.85,7.67],
		[34.,6.62,-.33,6.64],[44.,4.2,2.4,5.36],[48.,.65,3.51,4.18]],RIM,SHELL,BLACK)
	_body(0,[[-45.,.4,10.6,11.04],[-42.,3.44,9.24,12.07],[-36.,5.6,8.,13.39],
		[-27.,7.4,7.1,14.14],[-17.,8.4,6.,14.31],[-9.,9.4,3.,13.74],
		[5.,9.3,3.,12.22],[18.,7.,4.,9.8],[25.,4.,4.,8.]],SHELL,DECK,PANEL)
	_body(0,[[-38.,1.,1.,9.57],[-34.,3.68,-.3,10.5],[-28.,4.25,-1.5,11.],
		[-23.,3.46,-2.,9.83],[-17.,1.9,-1.,7.61]],DECK,RIM,MARK)
	# A long faceted canopy follows the crown of the forward spine.
	_body(0,[[-39.,.52,12.,12.46],[-32.,3.39,12.51,15.16],[-28.,3.87,13.24,16.02],
		[-22.,3.84,13.64,16.43],[-16.,2.78,13.3,15.34]],BLACK,WINDOW,WINDOW)
	_body(0,[[-26.,2.9,15.01,16.28],[-22.,4.,14.1,16.68],[-17.,4.5,13.15,16.2],
		[-5.,2.,11.41,13.64],[5.,.6,10.,12.1]],RIM,SHELL,DECK)
	_body(0,[[-17.,2.,-4.1,-2.],[-11.,5.,-5.75,-2.],[11.,5.,-5.7,-1.],[19.,1.7,-3.48,-2.]],BLACK,DECK,BLACK)
	for s in [-1,1]:
		_wing(s)
		_body(s*7.,[[-2.,.9,7.8,11.],[4.,2.6,6.5,14.],[12.,4.46,5.,18.71],
			[19.,5.22,4.91,20.52],[28.,5.03,5.17,20.12],[37.,4.,6.4,18.8]],DECK,SHELL,PANEL)
		_body(s*7.,[[35.,4.38,6.37,19.],[39.,4.3,7.,18.5],[41.,3.55,8.5,17.1]],BLACK,RIM,BLACK)
		_body(s*7.,[[11.,.6,16.5,18.],[20.,1.,18.,24.,s*1.65],[29.,.82,18.,29.,s*3.7],
			[33.,.41,17.,29.,s*4.02],[32.9,.24,17.,18.5,s*.58]],RIM,SHELL,MARK)
		for y in [10.45,14.99]:
			_bar(s*7,y,41.1,5.8,3.29,.6,DECK)
			_bar(s*7,y,41.48,5.04,2.21,.42,WINDOW)
		for k in 6:
			_bar(s*12.,13.,17.+2.*k,.5,4.,1.45,TILE)
		_saddle(s)
		# RCS ports along the keel and painted inspection bands above the pods.
		for k in 7:
			_bar(s*10.84,-.3,-12.+k*2.24,.36,1.3,1.66,TILE)
			_bar(s*11.03,-.3,-12.+k*2.24,.2,.38,1.16,RIM)
		for k in 4:
			_bar(s*8.25,11.5,-20.+k*4.1,.46,3.4,.38,PANEL)
		_bar(s*7.84,12.8,-25.,.5,1.7,5.,BLACK)
		_bar(s*7.97,13.,-25.,.52,.65,4.6,WINDOW)
		_bar(s*8.4,11.,-17.,.36,1.4,15.,MARK)
		_bar(s*8.4,11.,-26.,.36,1.4,2.,WINDOW)
	return _finish()
