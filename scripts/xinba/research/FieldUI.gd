extends RefCounted
## Xinba / field terminal. Paint only. All input rectangles belong to the original controls.
const INK := Color("10140f")
const BASE := Color("1c231b")
const TILE := Color("2a3428")
const LIGHT := Color("f0efdc")
const MUTED := Color("b4beaa")
const LINE := Color("495641")
const ACCENT := Color("edc577")
const GREEN := Color("b8d69c")
const AMBER := Color("ffa466")
const SILVER := Color("e1e5cd")
const GOLD := Color("f1cf8b")
const DANGER := Color("ff8977")
const SELECTED := Color("49452c")
const PLATE := Color("b7bcaf")
const BADGE := Color("2e382a")
const STEEL := Color("aac8c4")
const GRID := Color("364333")
const MAT := Color("263124")
const DIM := Color("080b07ce")
const MASK := Color("080b07")
const LABEL := Color("697663")

# Coordinates are design pixels. Cache the contour paths per board. Neither scroll
# nor a viewport change requires re-evaluating the topographic function.
var _paths:Array[PackedVector2Array]=[]
var _tones:Array[Color]=[]
var _crosses:=PackedVector2Array()
const _CLIP:=Rect2(32,231,995,553)

func _terrain() -> void:
	for n in range(-12,45):
		var path:=PackedVector2Array()
		var tone:=Color(MUTED,.115 if n%5==0 else .055)
		for i in 250:
			var x:=33.0+i*3.98
			var f:=n*16.0+x*.35+130.0
			var y:=f+64.*sin(x*.011+sin(f*.008))+26.*sin(x*.024+f*.01)+6.*cos(x*.053-f*.012)+2.*sin(x*.09+f*.02)
			var pt:=Vector2(x,y)
			if _CLIP.has_point(pt):
				path.append(pt)
			elif not path.is_empty():
				if path.size()>1:
					_paths.append(path)
					_tones.append(tone)
				path=PackedVector2Array()
		if path.size()>1:
			_paths.append(path)
			_tones.append(tone)
	for x in range(51,1022,62):
		for y in range(245,782,62):
			_crosses.append(Vector2(x-3,y))
			_crosses.append(Vector2(x+3,y))
			_crosses.append(Vector2(x,y-3))
			_crosses.append(Vector2(x,y+3))

func tree(c:CanvasItem) -> void:
	if _paths.is_empty():_terrain()
	for i in _paths.size():c.draw_polyline(_paths[i],_tones[i],1.,true)
	c.draw_multiline(_crosses,Color(MUTED,.28),1.,true)
	for j in 53:
		var y:=245+j*10
		c.draw_line(Vector2(1026,y),Vector2(1017 if j%5==0 else 1022,y),Color(MUTED,.53),1.,true)

static func corners(c:CanvasItem,r:Rect2,tint:Color=ACCENT,length_px:float=11.,weight:float=1.6) -> void:
	for i in 2:
		for j in 2:
			var p:=r.position+Vector2(i,j)*r.size
			c.draw_line(p,p+Vector2((1-2*i)*length_px,0),tint,weight,true)
			c.draw_line(p,p+Vector2(0,(1-2*j)*length_px),tint,weight,true)

static func heading(c:CanvasItem) -> void:
	c.draw_line(Vector2(0,79),Vector2(1500,79),LINE,1.,true)
	for j in 11:
		var x:=31+j*10
		c.draw_line(Vector2(x,69),Vector2(x,73 if j%5==0 else 71),Color(ACCENT,.68),1.,true)

static func machine(c:CanvasItem,r:Rect2,active:bool,slots:int,long_label:bool) -> void:
	if active:
		corners(c,r.grow(.5),ACCENT,16,2.6)
		for i in 2:c.draw_rect(Rect2(r.end.x-28+7*i,r.position.y+(5 if long_label else 14),4,7 if long_label else 9),ACCENT)
	var p:=r.position
	c.draw_line(p+Vector2(148,114),Vector2(r.end.x-12,p.y+114),Color(MUTED,.31),1.,true)
	if slots>=0:
		for i in 12:
			c.draw_rect(Rect2(p.x+223+i*4.8,p.y+146,3.,3.),GREEN if i<slots else Color(GREEN,.44))

static func photo(c:CanvasItem) -> void:
	corners(c,Rect2(1101,164,166,195),INK,13)
	for j in 13:
		var a:=Vector2(1101,179+j*13)
		c.draw_line(a,a+Vector2(7 if j%3==0 else 3,0),Color(INK,.76),1.,true)

static func weapon(c:CanvasItem) -> void:
	corners(c,Rect2(496,176,536,261),INK)
	for j in 51:c.draw_rect(Rect2(514+j*10,424,1,9 if j%5==0 else 4),Color(INK,.6))

static func bars(c:CanvasItem,r:Rect2) -> void:
	for x in [r.position.x+14,r.end.x-32]:
		for j in 3:c.draw_rect(Rect2(x+j*7,r.get_center().y-6,4,12),Color(INK,.62))

static func barcode(c:CanvasItem) -> void:
	for i in 24:
		c.draw_rect(Rect2(1348+4*i,825,2 if i%3==0 else 1,15 if i%4==0 else 11),Color(MUTED,.56))
