extends Control
## Cached plates in front of the feed. The outer shell, lens mount and cover
## travel separately. Only their transforms move once the viewport is sized.
const Blued := Color("344454")
const Iron := Color("1d2733")
const Dark := Color("080e18")
const Edge := Color("6e8394")
const Yellow := Color("c88434")
const Glass := Color("6ccddb")
var level := 0
var metal := ShaderMaterial.new()

func build(kind: int) -> void:
	level = kind
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	metal.shader = preload("res://scripts/dive/alloy.gdshader")
	material = metal
	resized.connect(queue_redraw)

# Batch the fasteners, bevels and markings into one indexed triangle list per quadrant.
var verts := PackedVector2Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()

func _bar(x: float, y: float, w: float, h: float, col: Color) -> void:
	_plate([Vector2(x,y),Vector2(x+w,y),Vector2(x+w,y+h),Vector2(x,y+h)],col,col)

func _plate(points: Array, a: Color,b: Color) -> void:
	var start := verts.size()
	verts.append_array(PackedVector2Array(points))
	colors.append_array(PackedColorArray([a,a,b,b]))
	indices.append_array(PackedInt32Array([start,start+1,start+2,start,start+2,start+3]))

func _stroke(a: Vector2,b: Vector2,col: Color,width: float,_aa := false) -> void:
	var n := (b-a).normalized().orthogonal()*width*.5
	_plate([a-n,b-n,b+n,a+n],col,col)

func _disc(c: Vector2,r: float,col: Color) -> void:
	var start := verts.size()
	verts.append(c)
	colors.append(col)
	for j in 16:
		verts.append(c+Vector2.from_angle(j*TAU/16.)*r)
		colors.append(col)
		indices.append_array(PackedInt32Array([start,start+j+1,start+(j+1)%16+1]))

func _submit() -> void:
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(),indices,verts,colors)

func _screw(x: float,y: float,r: float) -> void:
	var c := Vector2(x,y)
	_disc(c+Vector2(0,1),r+.9,Blued)
	_disc(c,r+.75,Dark)
	_disc(c,r*.71,Color("53606c"))
	_stroke(c-Vector2(.45,.23)*r,c+Vector2(.45,.23)*r,Dark,r*.38)

# One quadrant, mirrored into all four corners. The deep lip catches reflected fire.
func _lip(w: float,h: float) -> void:
	var path := [Vector2(w*.5+1.,21.),Vector2(173.,21.),Vector2(158.,32.),
		Vector2(103.,32.),Vector2(30.,105.),Vector2(30.,163.),Vector2(21.,178.),Vector2(21.,h*.5+1.)]
	for j in range(path.size()-1):
		var a: Vector2 = path[j]
		var b: Vector2 = path[j+1]
		var v := (b-a).normalized().orthogonal()
		var aa := a - Vector2(0,64) if j<=2 else a-Vector2(64,0)
		var bb := b - Vector2(0,64) if j<=2 else b-Vector2(64,0)
		_plate([aa,bb,b,a],Dark,Iron)
		_stroke(a-6.*v,b-6.*v,Color("101823"),10.)
		_stroke(a-1.5*v,b-1.5*v,Blued,3.)
		_stroke(a,b,Edge if j%2==0 else Blued,1.2,true)
		_stroke(a+1.4*v,b+1.4*v,Dark,1.6,true)
		_stroke(a+2.8*v,b+2.8*v,Color("5b91a6"),.65,true)
	_bar(40,0,65,31,Iron)
	_bar(0,40,28,70,Iron)
	# Concentric ribs and exposed fasteners in the sloping clamp.
	for j in 3:
		var q := Vector2(j*4.,j*4.)
		_stroke(Vector2(91,21)+q,Vector2(19,93)+q,Dark,4.,true)
		_stroke(Vector2(91,22)+q,Vector2(20,93)+q,Blued,1.45,true)
	_screw(121,23,4.)
	_screw(21,126,4.)
	for j in 11:
		_bar(202+j*8,14,5,2,Dark)
		_bar(202+j*8,16,5,1,Blued)
	for j in 6:
		_bar(13,202+j*6,5,2,Dark)

func _shell(w: float,h: float) -> void:
	_plate([Vector2(-32,-32),Vector2(w*.5+1,-32),Vector2(w*.5+1,11),Vector2(-32,11)],Dark,Blued)
	_plate([Vector2(-32,-32),Vector2(11,-32),Vector2(11,h*.5+1),Vector2(-32,h*.5+1)],Blued,Dark)
	_plate([Vector2(-22,-22),Vector2(176,-22),Vector2(139,17),Vector2(-22,17)],Iron,Blued)
	_plate([Vector2(-22,-22),Vector2(17,-22),Vector2(17,139),Vector2(-22,176)],Blued,Iron)
	_plate([Vector2(-24,107),Vector2(107,-24),Vector2(96,16),Vector2(16,96)],Dark,Blued)
	_stroke(Vector2(16,96),Vector2(96,16),Edge,1.3,true)
	_stroke(Vector2(16,93),Vector2(93,16),Dark,2.4,true)
	for j in 5:
		var q := Vector2(29.+j*7.,69.-j*7.)
		_plate([q,q+Vector2(4,-4),q+Vector2(5,3),q+Vector2(1,7)],Color("744626"),Yellow)
	_screw(20,81,4.)
	_screw(81,20,4.)
	_bar(6,6,22,22,Dark)
	_bar(8,8,18,18,Iron)
	_screw(17,17,6.)
	var mid := w*.5
	_plate([Vector2(mid-108,-7),Vector2(mid+1,-7),Vector2(mid+1,27),Vector2(mid-78,27)],Iron,Dark)
	_stroke(Vector2(mid-77,26),Vector2(mid+1,26),Blued,1.6)
	_bar(mid-57,13,58,7,Dark)
	_bar(mid-33,15,34,2,Glass)
	_screw(mid-68,17,3.6)
	var cy := h*.5
	_plate([Vector2(-5,cy-79),Vector2(30,cy-52),Vector2(30,cy+1),Vector2(-5,cy+1)],Blued,Iron)
	_bar(10,cy-42,13,43,Dark)
	for j in 4:
		_bar(13,cy-33+j*8,7,3,Yellow if j==0 else Blued)
	_screw(13,cy-55,3.8)

func _cover(w: float,h: float) -> void:
	var seam := h*.5+2.
	_bar(-32,-32,w+64,seam+32,Dark)
	_plate([Vector2(0,0),Vector2(w,0),Vector2(w,seam-7),Vector2(0,seam-7)],Dark,Iron)
	_bar(0,seam-3,w,1,Edge)
	for s in [-1,1]:
		var x := w*.5+float(s)*w*.29
		_bar(x-4,-8,8,seam,Dark)
		_bar(x+4,-8,1,seam-8,Blued)
		_bar(x-76,seam-44,152,24,Dark)
		for j in 14:
			var p := Vector2(x-68.+j*9.6,seam-41.)
			_plate([p,p+Vector2(5,0),p+Vector2(11,17),p+Vector2(6,17)],Color("704622"),Yellow)
		for j in [-1,1]:
			_screw(x+j*91,seam-32,6.)
	_bar(w*.5-58,seam-25,116,8,Dark)
	_bar(w*.5-52,seam-22,104,2,Color("e9ac63"))

func _draw() -> void:
	var k := minf(size.x/1280.,size.y/720.)
	if k<=0.:
		return
	var w := size.x/k
	var h := size.y/k
	verts.clear()
	indices.clear()
	colors.clear()
	if level>=2:
		draw_set_transform(Vector2(0.,0. if level==2 else size.y),0.,Vector2(k,k if level==2 else -k))
		_cover(w,h)
		_submit()
		return
	if level==0:
		_lip(w,h)
	else:
		_shell(w,h)
	for x in [-1,1]:
		for y in [-1,1]:
			draw_set_transform(Vector2(size.x if x<0 else 0.,size.y if y<0 else 0.),0.,Vector2(x,y)*k)
			_submit()
