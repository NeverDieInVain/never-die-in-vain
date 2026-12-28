extends RefCounted
## One profile is shared by the native gun instance, the bench and the host.
## code = bore_idx * 3 + charge. Strength is derived, so no illegal 1/2 or 2/2
## round can be saved, assembled or selected even briefly.
const BORES := [57,105,220]
const RPM := 120.
const DRUM := [90,46,20]
const RELOAD := [4.2,4.8,5.6]
const KICK := [1.35,1.85,2.65]
const VELOCITY := 1450.
const CONE := .00002625
const NAMES := ["AP","APHE","HE"]
const POWER := [[15.5,28.,10.],[21.,42.,14.],[33.,83.,19.]]
const FRAG := [2.,3.,4.]
const HE_RADIUS := [14.,22.,48.] # Metres by BORES index, independent of the standard 120 mm.
const APHE_RADIUS := 4.
const MAX_BODIES := 4
const KEY := "mk57_loadout"
const DEFAULT := 1
const REGISTER := 7
const LAST := REGISTER+8

static func known(code:Variant)->bool:
	return (code is int or code is float) and is_finite(float(code)) and int(code)==code and code>=0 and code<=8

static func valid(data:Dictionary)->bool:
	if not data.has(KEY):return true
	var code=data[KEY]
	return known(code)

static func active(ac)->int:
	return int(ac.data.get(KEY,DEFAULT)) if valid(ac.data) else DEFAULT

static func bore(code:int)->int:
	return floori(code/3.)

static func kind(code:int)->int:
	return code%3

static func on_wire(k:int)->bool:
	return k>=REGISTER and k<=LAST

static func power(code:int)->float:
	return POWER[bore(code)][kind(code)]

static func area(code:int)->float:
	match kind(code):
		1:return APHE_RADIUS
		2:return HE_RADIUS[bore(code)]
	return 0.

static func label(code:int)->String:
	return "%d mm  %s"%[BORES[bore(code)],NAMES[kind(code)]]

static func profile(s:Dictionary,code:int)->void:
	var n:=bore(code)
	s.xb_mk=code
	s.dmg=power(code)
	s.rate=RPM/60.
	s.mag=DRUM[n]
	s.spares=3
	s.reload=RELOAD[n]
	s.kick=KICK[n]
	s.pen=1. if kind(code)==0 else 0.
	s.speed=VELOCITY
	s.sway=0.
	s.spread=CONE
	s.bloom=12.
	s.bloom_rounds=4
	s.pellets=1
	s.modes=["AUTO","SEMI"]

# The two-hand stock barrel owns both spare pools. Only scale existing rounds,
# never fill a depleted gun or its empty support hand on a refit.
static func fit(g:Dictionary,gs:Dictionary)->void:
	var code:=int(gs.xb_mk)
	var old_size:=maxi(int(g.mag),1)
	var size:=int(gs.mag)
	if old_size!=size:
		g.left=clampi(floori(float(g.left)*size/old_size),0,size)
		g.ammo=clampi(floori(float(g.ammo)*size/old_size),0,(int(g.spare)+2)*size)
		g.mag=size
	g.calibre="%dmm"%BORES[bore(code)]
	g.name="MK57  "+label(code)

static func tune(ac,part:String,action:String)->bool:
	if ac.issue!="" or ac.read_only or not ac.gun_installed.has("mk57") or ac.gun_locked("mk57"):return false
	var code:=active(ac)
	var b:=bore(code)
	var h:=kind(code)
	var next:Dictionary=ac.data.duplicate(true)
	if part=="bore" and action in ["0","1","2"]:
		b=int(action)
	elif part=="charge" or part=="strength":
		if not action in ["add","remove"]:return false
		h+=(1 if action=="add" else -1)*(1 if part=="charge" else -1)
	elif part=="ammo" and action in ["0","1","2"]:
		h=int(action)
	else:return false
	if h<0 or h>2 or code==b*3+h:return false
	next[KEY]=b*3+h
	return ac._commit(next)

