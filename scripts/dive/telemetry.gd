extends Control
const ICE := Color("cef6ff")
const GOLD := Color("ffb45a")
const DIM := Color("8bb9c8")
var destination := String(Terrain.zone_data.get("name",Terrain.zone)).to_upper()
var avenue := Terrain.zone=="ashfall"
var landing := "SOUTH AVE" if avenue else "LZ A"
var stamp := 0.
var phase := ""
var agl := 0.
var site := Vector2.INF
var other := Vector2.INF
var landed := 0
var far_landed := 0
var sections := 2
var near_n := 4  # (a wing's own numbers: scripts/op_orbital.gd)
var far_n := 4
var warning := false
var street := false
var pov := false
var roll := 0.
var lag := Vector2.ZERO
var aperture := 0.
var sink := 0.
var dead := 0
var bent := 0
var leave_hint := false
var said := []  # [who, words] on the radio (insertion.gd "words"), up till said_till
var said_till := -100.0
var can_skip := true  # (a guest in a wing: the host skips for everyone)

func _text(x: float,y: float,s: String,px: int,col: Color,right := false) -> void:
	var f := Game.font
	if right:
		x -= f.get_string_size(Lang.t(s),HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var at := Vector2(x,y)
	draw_string_outline(f,at,Lang.t(s),HORIZONTAL_ALIGNMENT_LEFT,-1,px,4,Color(0,.025,.06,.76))
	draw_string(f,at,Lang.t(s),HORIZONTAL_ALIGNMENT_LEFT,-1,px,col)

func _point(uv: Vector2, label: String, dim: Vector2) -> void:
	if not uv.is_finite() or uv.x<.09 or uv.x>.88 or uv.y<.18 or uv.y>.79:
		return
	var q := dim*uv
	var col := Color(ICE,.83)
	for i in 4:
		var a := Vector2.RIGHT.rotated(PI*i*.5)
		var b := a.orthogonal()
		draw_polyline(PackedVector2Array([q+9.*a-4.*b,q+13.*a,q+9.*a+4.*b]),col,1.6,true)
	_text(q.x+20,q.y+5,label,13,col)

func _tape(at: Vector2, value: float, unit: String, step: float, sign_x: float, col: Color) -> void:
	var shift := fposmod(value/step,1.)
	for i in range(-4,6):
		var pitch := (float(i)-shift)*19.
		if absf(pitch)>83. or value+pitch*step/19.<-.01:
			continue
		var long_tick := (floori(value/step)+i)%5==0
		var start := at+Vector2(0,-pitch)
		draw_line(start,start+Vector2(sign_x*(22. if long_tick else 10.),0.),Color(col,.84-absf(pitch)*.007),1.6)
	var pts := PackedVector2Array([at,at+Vector2(-9.*sign_x,-6.),at+Vector2(-9.*sign_x,6.)])
	draw_colored_polygon(pts,col)
	var x := at.x-sign_x*17.
	_text(x,at.y+7,"%03d" % roundi(value),21,col,sign_x>0.)
	_text(x,at.y+25,unit,12,ICE,sign_x>0.)

func _pilot(dim: Vector2) -> void:
	if aperture<.94:
		return
	var w := dim.x
	var h := dim.y
	var c := GOLD if warning else ICE
	var center := dim*.5+lag*.35
	var tinted := Color(ICE,.77)
	var x := 124.
	draw_circle(Vector2(x,h*.104-4.),3.,GOLD if warning else Color("62efd5"))
	_text(x+12,h*.104,"RCV  01   /   VENTRAL",14,ICE)
	_text(x-3,h*.104+26,phase,20,c)
	_text(w-x,h*.104,"EURASIA   /   "+destination,14,ICE,true)
	_text(w-x,h*.104+25,"SOUTH AVENUE" if avenue else "LANDING ZONE A",17,ICE,true)
	var terrain := stamp>=20.8
	var metric := agl<10000.
	var alt := agl if metric else agl*.001
	_tape(Vector2(w-141.,h*.5),alt,"AGL   M" if terrain else ("ALT   M" if metric else "ALT   KM"),100. if metric else 10.,-1.,c)
	if terrain:
		_tape(Vector2(141,h*.5),sink,"M/S",25.,1.,c)
	else:
		_tape(Vector2(141,h*.5),maxf(0.,31.2-stamp),"SEC",2.,1.,ICE)
	# Inertial roll scale and the outline of the fixed sensor axis.
	for i in range(-6,7):
		var axis := Vector2.UP.rotated(i*.085+roll)
		var r := 102.
		draw_line(center+axis*r,center+axis*(r+(9. if i%3==0 else 4.)),Color(ICE,.85-.075*absf(i)),1.35,true)
	draw_colored_polygon(PackedVector2Array([center-Vector2(0,99),center-Vector2(4,92),center+Vector2(4,-92)]),c)
	for i in 4:
		draw_arc(center,25.,i*PI*.5+.27,(i+1)*PI*.5-.27,14,tinted,1.6,true)
	for s in [-1,1]:
		draw_line(center+Vector2(33*s,0),center+Vector2(57*s,0),tinted,1.5,true)
	draw_circle(center,1.65,ICE)
	if terrain:
		_point(site,"A",dim)
		_second_site(dim)
	else:
		_point(site,destination,dim)
	var caption := "PAIRED   /   02" if stamp<5.75 else "FLIGHT   /   04"
	if bent>0:
		caption = "DEFLECTED    %02d" % bent
	if dead>0:
		caption = "BETA DOWN    %03d" % dead
	_text(x,h-68.,caption,15,c)
	var hint := "V   /   CINEMATIC      ENTER   /   SKIP" if can_skip else "V   /   CINEMATIC"
	_text(w-x,h-68.,"ESC AGAIN   /   MENU" if leave_hint else hint,13,ICE,true)
	var countdown := 3.2-stamp if stamp<3.2 else 31.2-stamp
	var label := "DROP" if stamp<3.2 else "SPLIT"
	_text(w*.5-12,h-69.,label,14,tinted,true)
	_text(w*.5+2,h-68.,"%05.2f" % maxf(countdown,0.),19,GOLD if countdown<3. else ICE)

func _draw() -> void:
	var k := minf(size.x/1280.,size.y/720.)
	if k<=0.:
		return
	draw_set_transform(Vector2.ZERO,0.,Vector2.ONE*k)
	var dim := size/k
	if stamp<said_till and not said.is_empty():
		_subtitle(dim)
	if pov:
		_pilot(dim)
		return
	var w := dim.x
	var h := dim.y
	var c := GOLD if warning else ICE
	for i in [-1,1]:
		for j in [-1,1]:
			var pt := dim*.5 + (dim*.5-Vector2(32,28))*Vector2(i,j)
			draw_polyline(PackedVector2Array([pt-Vector2(i*32,0),pt,pt-Vector2(0,j*19)]),Color(c,.76),2.)
	draw_rect(Rect2(51,52,9,9),Color("ff663b") if fposmod(stamp,1.)<.72 else Color("803c2e"))
	var cam := "SHUTTLE   /   01" if stamp<3.68 else ("RCV   /   EXTERNAL" if stamp<31.2 else "TSF   /   CHASE")
	if stamp<0.:
		cam = "ORBITAL   /   SURVEY"
	elif street:
		cam = "LZ   /   "+landing if avenue else "LZ A   /   GROUND"
	elif stamp>=13.65 and stamp<15.36:
		cam = "RCV   /   HULL  02"
	_text(72,63,cam,16,ICE)
	_text(51,92,phase,22,c)
	_text(w-51,63,destination+"    /    "+landing,16,ICE,true)
	var alt := "%05d M" % roundi(agl) if agl<10000. else "%05.1f KM" % (agl*.001)
	_text(w-51,92,alt,23,c,true)
	_text(w-51,113,"AGL" if stamp>=20.8 else "ALT",13,DIM,true)
	if stamp>=21.4:
		_text(w-51,144,"%03d M/S" % roundi(sink),20,c,true)
		_text(w-51,164,"DESCENT",13,DIM,true)
	if dead>0:
		_text(51,119,"BETA DOWN    %03d" % dead,16,GOLD)
	elif bent>0 and stamp<30.:
		_text(51,119,"DEFLECTED    %02d" % bent,15,ICE)
	_text(51,h-76,"A    %d / %d      B    %d / %d" % [landed,near_n,far_landed,far_n] if sections>1 else "%d / %d" % [landed,near_n],17,ICE)
	_text(51,h-52,"TSFs DOWN",13,DIM)
	var timer := stamp-3.2
	_text(w-51,h-74,"T%s%05.2f" % ["−" if timer<0. else "+",absf(timer)],18,ICE,true)
	var hint := "V   /   POD CAM       ENTER   /   SKIP" if can_skip else "V   /   POD CAM"
	_text(w-51,h-52,"ESC AGAIN   /   MENU" if leave_hint else hint,13,GOLD if leave_hint else ICE,true)
	for j in range(-3,4):
		var y := h*.5+j*22.
		for x in [44.,w-44.]:
			draw_line(Vector2(x,y),Vector2(x+signf(w*.5-x)*(18. if j==0 else 7.),y),Color(c,.7),1.5)
	_point(site,destination if stamp<0. else "A",dim)
	_second_site(dim)

func _subtitle(dim: Vector2) -> void:
	var rows: Array = [String(said[0])]+Array(String(said[1]).split("\n"))
	var y := dim.y*.79-23.*(rows.size()-1)
	for i in rows.size():
		var px := 13 if i==0 else 18
		var wide := Game.font.get_string_size(rows[i],HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
		var at := Vector2((dim.x-wide)*.5,y+i*23.)
		draw_string_outline(Game.font,at,rows[i],HORIZONTAL_ALIGNMENT_LEFT,-1,px,5,Color(0,.02,.05,.85))
		draw_string(Game.font,at,rows[i],HORIZONTAL_ALIGNMENT_LEFT,-1,px,GOLD if i==0 else Color.WHITE)

func _second_site(dim: Vector2) -> void:
	# In a custom flight the second section can be in the same tight formation.
	if other.is_finite() and (not site.is_finite() or ((other-site)*dim).length()>42.):
		_point(other,"B  /  EAST" if DebugScenes.current!="" else "B",dim)
