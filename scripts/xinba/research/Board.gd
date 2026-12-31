extends Control
## One responsive canvas. All coordinates below are in the artboard's space.
const XT := preload("res://scripts/xinba/xinba_text.gd")
const MK=preload("res://scripts/xinba/research/Mk57.gd")
const W := 1500.0
const H := 880.0
const FIELD := preload("res://scripts/xinba/research/FieldUI.gd")
var _paper:=FIELD.new()
const INK := FIELD.INK
const BASE := FIELD.BASE
const TILE := FIELD.TILE
const LIGHT := FIELD.LIGHT
const MUTED := FIELD.MUTED
const LINE := FIELD.LINE
const ACCENT := FIELD.ACCENT
const GREEN := FIELD.GREEN
const AMBER := FIELD.AMBER
const SILVER := FIELD.SILVER
const GOLD := FIELD.GOLD
const DANGER := FIELD.DANGER
const CODES := ["CN","US","JP","SU","EX"]
const NAMES := ["统一中华战线", "美利坚合众国", "日本帝国", "苏维埃联盟", "联合研发"]
const EN := ["Third Unified Front", "United States of America", "Japanese Empire", "Soviet Union", "Joint Research"]
const SHORT_ZH := ["统一中华战线", "美利坚合众国", "日本帝国", "苏维埃联盟", "联合研发"]
const SHORT_EN := ["TUF", "USA", "Japanese Empire", "USSR", "Joint Research"]
var MAP := [
	[[0,0],[0,1],[0,2],[0,3],[0,4],[0,5],[0,6],[0,7],[1,3],[1,1],[2,3],[2,4]],
	[[0,0],[0,1],[0,2],[0,3],[0,4],[2,1],[2,2],[2,3],[1,3],[2,4],[1,4],[1,5],[1,2]],
	[[0,0],[0,1],[0,2],[0,3],[0,4],[0,5],[1,4],[1,5],[1,6]],
	[[0,0],[0,1],[0,2],[0,3],[0,4],[2,1],[2,2],[2,3],[1,2],[1,3]],
	[[0,0],[1,0],[2,0],[0,1],[1,1]]]
const ZH_PART := ["燃料与散热","移动速度","转向速度","机体耐久"]
const EN_PART := ["Fuel & heat","Move speed","Turn rate","Durability"]
const BLURB := ["增加燃料续航和连续加力时间","提高步行、跑步、跳跃与飞行速度","提高地面和空中的转向速度","提升等效耐久，降低部件受损"]
const BLURB_EN := ["More fuel and longer boost time","Faster walking, running, jumps and flight","Faster ground and air turns","Reduce incoming damage"]
# The research ID remains stable across languages. A variant or generation
# identifies machines whose model release gives no separate callsign.
const TSF_EN := {
	"m78":["M78","Multirole","Third generation"],
	"f15actv":["F-15 ACTV","Active Control","Heavy NOE fighter"],
	"f47":["F-47","4th generation","Fourth-generation fighter"],
	"t94p3":["Type 94 P3", "Shiranui Phase 3", "Mobile assault"],
	"bmpt":["BMPT", "Terminator 2", "Airborne support"],
	"j8":["J-8","Jian-8","Close combat"],
	"fc31":["FC-31","Gyrfalcon","Stealth carrier fighter"],
	"j8f":["J-8F","1st generation","Fast interceptor"],
	"j9":["J-9","","High-altitude pursuit"],
	"j10":["J-10","Base model","Light dogfighter"],
	"j10b":["J-10B","Vigorous Dragon","Close-range agility"],
	"j11":["J-11","2nd generation","Heavy air superiority"],
	"j16od":["J-16","Lurking Dragon","Heavy multirole"],
	"j20":["J-20","Mighty Dragon","High-speed cruise"],
	"j36":["J-36","4th generation","Long-range air superiority"],
	"j10x":["J-10X","Experimental","Light sprint fighter"],
	"jf17":["JF-17","Thunder","Light, long endurance"],
	"f4usa":["F-4","Phantom II","Armored close support"],
	"f18e":["F-18E","Super Hornet","Carrier multirole"],
	"f14":["F-14","Tomcat","Long-range interceptor"],
	"f15us":["F-15","Eagle","High-speed air superiority"],
	"f16w":["F-16","Fighting Falcon","Light dogfighter"],
	"yf23":["YF-23","Black Widow II","Close air combat"],
	"f22a":["F-22A","Raptor","High-speed interceptor"],
	"f5":["F-5","Freedom Fighter","Light interceptor"],
	"a10k":["A-10","Thunderbolt II","Armored ground support"],
	"a10c":["A-10C","Thunderbolt II","Flight capable"],
	"f15e":["F-15E","Strike Eagle","Heavy ground attack"],
	"f4":["F-4J","Gekishin","Armored defense"],
	"f15":["F-15J","Kagerou","Air superiority"],
	"t94":["Type 94","Shiranui","Balanced close combat"],
	"t97":["Type 97","Fubuki","Agile dogfighter"],
	"type00a":["Type 00A","Takemikazuchi","Close assault"],
	"type00f":["Type 00F","Takemikazuchi","Enhanced assault"],
	"t941c":["Type 94-1C","Shiranui","Air superiority upgrade"],
	"xfj01":["XFJ-01", "Shiranui II · 01", "Agile multirole"],
	"mig21":["MiG-21","1st generation","Light interceptor"],
	"su27":["Su-27","2nd generation","Heavy interceptor"],
	"su37m2":["Su-37M2","2nd generation","Heavy sprint fighter"],
	"su57_022":["T50-1","","Stealth fighter"],
	"su47e":["Su-47E","Berkut","Forward-swept fighter"],
	"mig23":["MiG-23","Cheburashka","Fast assault"],
	"mig29":["MiG-29","Lastochka","Close-range dogfighter"],
	"mig29ovt":["MiG-29OVT","2nd gen. upgrade","Thrust vectoring"],
	"su30t4":["Project100","Fixed weapons","Fixed armament"],
	"su37ub":["Su-37UB","Twin-seat","Long endurance"],
	"fck1":["F-CK-1","Ching-Kuo","Light air defense"],
	"lavi":["Lavi","Israel","Light dogfighter"],
	"ef2000":["EF-2000","Typhoon","Fast interceptor"],
	"rafale":["Rafale","France","Multirole air superiority"]
}
const GUIDE_WINDOW := Rect2(386,201,1035,566)
const GUIDE_TRACK := Rect2(1426,201,28,566)
const GUIDE_LINE := 30.0
const WEAPON_ZH := ["双管","大口径","特殊","导弹"]
const WEAPON_EN := ["Dual cannons","Heavy guns","Special weapons","Missiles"]
const MISSILE_TAB := 3
const WEAPON_LIST := Rect2(30,168,440,624)
var legacy_tsf := false
var guide := false
var lighting_page := false
var armory := false
var gunfit:=false
var weapon := "type87v3"
var weapon_rows: Array = []
var weapon_by_tab: Dictionary = {}
var gun_art: Dictionary = {}
var guide_y := 0.0
var guide_height := 0.0
var guide_title := ""
var guide_meta := ""
var guide_lines: Array = []
var guide_sections: Array = []
var host
var ac
var font: SystemFont
var bold: SystemFont
var expanded := false
var unlock_prompt: Dictionary = {}
var parts := false
var tab := 0
var key := "j8"
var bands: Array = []
var artworks: Dictionary = {}
# Keep full-resolution, mipmapped artwork. Never retain every tab at once.
const PORTRAIT_LIMIT := 16
const WEAPON_LIMIT := 8
var _portrait_use: Array[String] = []
var _weapon_use: Array[String] = []
var _missing_art: Dictionary = {}
var _loading_id := ""
var _loading_task := -1
var _loading_result: Array = [null]
var hits: Dictionary = {}
var hover := ""
var zoom := 1.0
var origin := Vector2.ZERO
var note := ""
var timer := 0.0
var previous_mouse := Input.MOUSE_MODE_VISIBLE
var recent := false
var offset_y := 0.0
var by_tab := [0.0,0.0,0.0,0.0,0.0]
var dragging := false
var grip := 0.0


# Research Board 402 / native rank and flight data
# Each branch keeps its own current selection, including through prerequisite links.
const DUAL_BRANCHES := ["CN","US","JP","SU","EU"]
var _nation_weapon := {}

func _dual_list(nation: String) -> Array:
	var out := []
	for id in weapon_rows[0]:
		if ac.gun_defs[id].nation == nation: out.append(id)
	return out

func _branch_list() -> Array:
	if _weapon_tab() == 0: return _dual_list(ac.gun_defs[weapon].nation)
	return weapon_rows[_weapon_tab()]

func _choose_nation(nation: String) -> void:
	if _weapon_tab()==0 and ac.gun_defs[weapon].nation==nation: return
	var ids := _dual_list(nation)
	if ids.is_empty(): return
	_select_weapon(_nation_weapon.get(nation,ids[0]))

func _draw_nations() -> void:
	var labels := ["China","USA","Japan","USSR","Europe"] if ac.data.en else ["中系","美系","日系","苏系","欧系"]
	for i in DUAL_BRANCHES.size():
		var code: String = DUAL_BRANCHES[i]
		var active: bool = ac.gun_defs[weapon].nation == code
		_button("nation/"+code,Rect2(30+i*89,168,84,41),labels[i],ACCENT if active else MUTED,not _dual_list(code).is_empty(),active)

func _dual_summary(d: Dictionary, left: float, width: float, center: float, tag: String, col: Color) -> void:
	var s: Dictionary = d.stats
	_txt(left,center-57,_t(d.zh,d.en),20,LIGHT,true,width)
	var tier := _t("%d 级   ·   %d 槽   ·   %.1f DPS","Tier %d   ·   %d slot   ·   %.1f DPS" if int(d.slots)==1 else "Tier %d   ·   %d slots   ·   %.1f DPS")
	_txt(left,center-29,tier%[int(d.tier),int(d.slots),float(d.dps)],16,ACCENT,true,width)
	_txt(left,center-2,_t("单发 %.2f   /   %.0f 发/分","%.2f DMG   /   %.0f RPM")%[float(s.dmg),float(s.rate)*60.0],16,LIGHT,false,width)
	_txt(left,center+24,_t("弹匣 %d   /   %.2f mrad","%d rounds   /   %.2f mrad")%[int(s.mag),1000.*float(s.spread)],16,LIGHT,false,width)
	_line(Vector2(left,center+38),Vector2(left+width,center+38))
	_txt(left,center+62,(_t("120 mm 穿甲弹","120 mm AP") if d.get("pylon",false) else _t("36 mm 基础值","36 mm base")),15,MUTED,false,width-102)
	_txt(left+width-100,center+62,tag,17,col,true,100,HORIZONTAL_ALIGNMENT_RIGHT)

func _ace_panel() -> void:
	_box(Rect2(488,168,552,624),FIELD.MASK,LINE)
	_txt(488,496,"？？？",40,MUTED,true,552,HORIZONTAL_ALIGNMENT_CENTER)
	_box(Rect2(1060,98,410,694),BASE,LINE)
	FIELD.corners(self,Rect2(1060,98,410,694),ACCENT,13.)
	draw_rect(Rect2(1060,112,4,34),ACCENT)
	_txt(1060,442,_t("卫士等级达到 ACE 后显示","Revealed at ACE class"),20,AMBER,true,410,HORIZONTAL_ALIGNMENT_CENTER)

func _gun_name(id: String) -> String:
	if ac.classified(id): return "？？？"
	var d: Dictionary = ac.gun_defs[id]
	return _t(d.zh,d.en)

static func _decode_art(path: String) -> Image:
	if not FileAccess.file_exists(path): return null
	var image := Image.load_from_file(path)
	if not image or image.is_empty(): return null
	image.generate_mipmaps()
	return image

static func _decode_gun(path: String, result: Array) -> void:
	# The worker only touches its own image and an existing result slot.
	result[0] = _decode_art(path)

func _remember_art(id: String, gun: bool, image: Image) -> void:
	if not image:
		_missing_art[("gun/" if gun else "tsf/")+id] = true
		return
	var cache := gun_art if gun else artworks
	var usage := _weapon_use if gun else _portrait_use
	var limit := WEAPON_LIMIT if gun else PORTRAIT_LIMIT
	if gun: limit = maxi(limit,weapon_rows[_weapon_tab()].size())
	while usage.size() >= limit: cache.erase(usage.pop_front())
	cache[id] = ImageTexture.create_from_image(image)
	usage.append(id)

func _picture(id: String, gun: bool) -> Texture2D:
	var cache := gun_art if gun else artworks
	if cache.has(id):
		var usage := _weapon_use if gun else _portrait_use
		usage.erase(id)
		usage.append(id)
		return cache[id]
	if not gun and not ac.installed.has(id): return null
	if _missing_art.has(("gun/" if gun else "tsf/")+id): return null
	var path: String = host.root_dir.path_join(("weapons/"+id+".png") if gun else ("art/"+id+".webp"))
	# Small WebPs and the selected weapon appear on the first draw. Stream
	# the other large PNGs one at a time without blocking input or rendering.
	if gun and (id!=weapon or id==_loading_id):
		if _loading_task<0:
			_loading_id = id
			_loading_task = WorkerThreadPool.add_task(_decode_gun.bind(path,_loading_result))
			set_process(true)
		return null
	_remember_art(id,gun,_decode_art(path))
	return cache.get(id)

func _finish_picture() -> void:
	WorkerThreadPool.wait_for_task_completion(_loading_task)
	_loading_task = -1
	var id := _loading_id
	_loading_id = ""
	var image: Image = _loading_result[0]
	_loading_result[0] = null
	if expanded and armory and not guide:
		if id in weapon_rows[_weapon_tab()]: _remember_art(id,true,image)
		queue_redraw()

func _exit_tree() -> void:
	if _loading_task>=0:
		WorkerThreadPool.wait_for_task_completion(_loading_task)
		_loading_task = -1
		_loading_id = ""
		_loading_result[0] = null

func _gun_pic(id: String, area: Rect2) -> void:
	var tex := _picture(id,true)
	if not tex: return
	var size := tex.get_size()
	var factor := minf(area.size.x/size.x,area.size.y/size.y)
	draw_texture_rect(tex,Rect2(area.get_center()-size*factor*.5,size*factor),false)

func _weapon_tab() -> int:
	return int(ac.gun_defs[weapon].col)

func _select_weapon(id: String) -> void:
	if not ac.gun_defs.has(id): return
	if _weapon_tab()==0: _nation_weapon[ac.gun_defs[weapon].nation] = weapon
	weapon_by_tab[_weapon_tab()] = weapon
	weapon = id
	gunfit=false
	note = ""

func _gun_rect(id: String) -> Rect2:
	if int(ac.gun_defs[id].col)==0:
		var order := _dual_list(ac.gun_defs[id].nation)
		return Rect2(30,226+195*order.find(id),440,176)
	var rows: Array = weapon_rows[int(ac.gun_defs[id].col)]
	var gap := clampf(128.0/rows.size(),14.0,28.0)
	var step := (WEAPON_LIST.size.y+gap)/rows.size()
	var row := rows.find(id)
	var y := roundf(step*row)
	return Rect2(WEAPON_LIST.position+Vector2(0,y),Vector2(WEAPON_LIST.size.x,roundf(step*(row+1)-gap)-y))

func _draw_weapon_tabs() -> void:
	for i in weapon_rows.size():
		var ids: Array = weapon_rows[i]
		var owned := 0
		for id in ids:
			if not ac.gun_locked(id): owned += 1
		var token := "weapon_tab/"+str(i)
		var r := Rect2(30+255*i,98,245,52)
		if not ids.is_empty(): hits[token] = r
		var active := _weapon_tab()==i
		_box(r,TILE.lightened(.08) if active or hover==token else BASE)
		_txt(r.position.x+16,132,_t(WEAPON_ZH[i],WEAPON_EN[i]),20,ACCENT if active else LIGHT,true,160)
		_txt(r.end.x-72,131,"%d / %d"%[owned,ids.size()],16,GREEN if owned==ids.size() else MUTED,true,56,HORIZONTAL_ALIGNMENT_RIGHT)
		if active: draw_rect(Rect2(r.position.x,147,r.size.x,3),ACCENT)

func _draw_weapon_rows() -> void:
	if _weapon_tab()==0: _draw_nations()
	var ids := _branch_list()
	for id in ids:
		var d: Dictionary = ac.gun_defs[id]
		var r := _gun_rect(id)
		var chosen: bool = weapon == id
		var own: bool = not ac.gun_locked(id)
		var ok: bool = ac.gun_installed.has(id)
		var available: bool = ac.gun_available(id)
		var col := MUTED if not ok else (GREEN if own else (AMBER if available else MUTED))
		# Only draw edges whose endpoints are visible. Other parents are linked in the profile.
		if d.parent in ids and not ac.classified(id) and not ac.classified(d.parent):
			var prev := _gun_rect(d.parent)
			var x := r.get_center().x
			_route([Vector2(x,prev.end.y),Vector2(x,r.position.y-2)],GREEN if not ac.gun_locked(d.parent) else LINE.lightened(.2))
		var token: String = "gun/"+id
		hits[token] = r
		_box(r,FIELD.SELECTED if chosen else (TILE.lightened(.07) if hover==token else TILE),ACCENT if chosen else LINE)
		draw_rect(Rect2(r.position,Vector2(4,r.size.y)),col)
		if chosen:FIELD.corners(self,r.grow(.5),ACCENT,16,2.6)
		if ac.classified(id):
			_box(r,FIELD.MASK,ACCENT if chosen or hover==token else LINE)
			_txt(r.position.x,r.get_center().y+9,"？？？",28,MUTED,true,r.size.x,HORIZONTAL_ALIGNMENT_CENTER)
			continue
		var compact := r.size.y < 90
		var art_width := 126.0 if compact else clampf(r.size.y+52,156,188)
		var picture := Rect2(r.position+Vector2(12,7),Vector2(art_width,r.size.y-14))
		_box(picture,FIELD.PLATE)
		_gun_pic(id,picture.grow(-3))
		var left := picture.end.x+15
		var width := r.end.x-left-14
		var center := r.get_center().y
		var pad := minf(42,r.size.y*.29)
		var tag := _t("未启用","Not loaded") if not ok else (_t("已解锁","Owned") if own else "%d SL"%int(d.price))
		if d.starter and ok: tag = _t("初始","Starter")
		if _weapon_tab()==0:
			_dual_summary(d,left,width,center,tag,col)
			continue
		var name_y := center-5 if compact else center-pad+6
		var tag_y := center+19 if compact else center+pad+6
		_txt(left,name_y,_gun_name(id),19 if compact else 21,LIGHT,true,width)
		var caption := _t(d.short,d.short_en)
		if d.has("tier"):caption=str(d.nation)+"  •  "+_t("科技 ","Tier ")+str(int(d.tier))+"    %.1f DPS"%float(d.dps)
		if not compact:
			_txt(left,center+6,caption+"    /    "+(MK.label(MK.active(ac)) if id=="mk57" else str(d.label)),16,MUTED,false,width)
			caption = _t("可解锁","Available") if available else _t("未解锁","Locked")
			if own or not ok: caption = ""
		_txt(left,tag_y,caption,16,MUTED,false,width-104)
		_txt(r.end.x-112,tag_y,tag,16 if compact else 17,col,true,98,HORIZONTAL_ALIGNMENT_RIGHT)

func _weapon_field(y: float, title: String, value: String, tint: Color=LIGHT) -> void:
	_txt(510,y,title,17,MUTED,false,111)
	_txt(633,y,value,17,tint,false,385)

func _mk57_ready()->bool:
	return ac.issue=="" and not ac.read_only and ac.gun_installed.has("mk57") and not ac.gun_locked("mk57")

func _draw_mk57_ammo(code:int)->void:
	var h:=MK.kind(code)
	var ready:=_mk57_ready()
	_txt(1082,490,_t("弹种","Ammunition"),17,ACCENT,true,160)
	_txt(1243,490,MK.label(code),16,LIGHT,true,204,HORIZONTAL_ALIGNMENT_RIGHT)
	var labels:=[_t("穿甲 AP","AP"),_t("穿甲榴 APHE","APHE"),_t("高爆 HE","HE")]
	for i in 3:
		_button("mk57/ammo/"+str(i),Rect2(1082+124*i,500,117,38),labels[i],ACCENT,ready,i==h)
	_txt(1082,558,_t("装药 %d   /   弹体强度 %d","Charge %d   /   Casing strength %d")%[h,2-h],15,MUTED,false,365,HORIZONTAL_ALIGNMENT_CENTER)

func _carry_pct(scale:float)->String:
	var value:=snappedf((scale-1.0)*100.0,0.1)
	return ("+" if value>0. else ("−" if value<0. else ""))+String.num(absf(value),1)+"%"

func _reserves(s:Dictionary)->int:
	if weapon=="rail99":return 5+int(s.xb_extra)
	if ac.gun_defs[weapon].two:return _two_hand_reserve(s)
	return int(s.spares)

func _draw_carry(s:Dictionary)->void:
	var delta:int=ac.carry_level()
	var mags:=_reserves(s)
	_line(Vector2(1082,570),Vector2(1447,570))
	_txt(1082,595,_t("携弹数量","Ammo load"),17,ACCENT,true,115)
	_txt(1197,595,_t("全部枪炮   ·   备用 %d 匣","All guns   ·   %d spare")%mags,16,LIGHT,true,250,HORIZONTAL_ALIGNMENT_RIGHT)
	var names:=["−1",_t("标准","Stock"),"+1","+2"]
	for i in 4:
		_button("carry/"+str(i-1),Rect2(1082+93*i,605,86,38),names[i],ACCENT,not ac.read_only,i-1==delta)
	var col:=GREEN if delta<0 else (AMBER if delta>0 else MUTED)
	_txt(1082,666,_t("燃油续航 ","Endurance ")+_carry_pct(host.carry.fuel(delta)),16,col,true,196)
	_txt(1280,666,_t("机动 ","Agility ")+_carry_pct(host.carry.agility(delta)),16,col,true,167,HORIZONTAL_ALIGNMENT_RIGHT)

func _draw_mk57_fit()->void:
	var code:=MK.active(ac)
	var bore:=MK.bore(code)
	var h:=MK.kind(code)
	var ready:=_mk57_ready()
	_box(Rect2(488,168,552,624),BASE,LINE)
	FIELD.corners(self,Rect2(488,168,552,624),MUTED,10.)
	_txt(510,211,_t("口径与弹种","Calibre & ammo"),25,LIGHT,true,332)
	_txt(826,210,_t("免费改装","Free refit"),19,GREEN,true,191,HORIZONTAL_ALIGNMENT_RIGHT)
	_txt(510,249,_t("口径独立。装药与弹体强度共用 2 点，增减时自动调配。","Calibre is independent. Charge and casing share two points."),17,MUTED,false,510)
	_box(Rect2(507,277,514,86),TILE,LINE)
	_txt(524,311,_t("口径","Calibre"),20,LIGHT,true,129)
	_txt(524,341,_t("每匣 %d 发","%d rounds")%int(MK.DRUM[bore]),16,ACCENT,false,129)
	for i in 3:
		_button("mk57/bore/"+str(i),Rect2(664+i*116,298,108,45),"%d mm"%int(MK.BORES[i]),ACCENT,ready,i==bore)
	for i in 2:
		var y:=376+99*i
		var part:="charge" if i==0 else "strength"
		var count:=h if i==0 else 2-h
		_box(Rect2(507,y,514,86),TILE,LINE)
		_txt(524,y+34,_t("装药","Charge") if i==0 else _t("弹体强度","Casing strength"),20,LIGHT,true,230)
		_txt(524,y+64,_t("提升爆炸范围","Wider blast radius") if i==0 else _t("增强穿甲能力","More armour penetration"),16,ACCENT,false,230)
		_button("mk57/"+part+"/remove",Rect2(768,y+21,64,45),"−",LIGHT,ready and count>0)
		_txt(838,y+51,"%d / 2"%count,18,GREEN if count>0 else MUTED,true,95,HORIZONTAL_ALIGNMENT_CENTER)
		_button("mk57/"+part+"/add",Rect2(940,y+21,64,45),"+",ACCENT,ready and count<2)
	_line(Vector2(510,586),Vector2(1018,586))
	_txt(510,624,MK.label(code),22,ACCENT,true,300)
	_txt(815,623,_t("已分配  2 / 2","Allocated  2 / 2"),17,GREEN,true,202,HORIZONTAL_ALIGNMENT_RIGHT)
	var effect:=_t("无视装甲，最多贯穿 %d 个目标，不爆炸。","Bypasses armour. Hits up to %d targets. No blast.")%MK.MAX_BODIES
	if h==1:effect=_t("无视装甲，命中首个目标后爆炸，不贯穿。","Bypasses armour. Detonates on the first target.")
	elif h==2:effect=_t("高爆弹命中后爆炸，口径越大，爆炸半径越大。","HE detonates on impact. Larger calibres have a wider blast.")
	_txt(510,658,effect,17,LIGHT,false,506)
	if h>0:_txt(510,687,_t("爆炸半径 %s 米","Blast radius %s m")%String.num(MK.area(code),1),16,MUTED,false,506)
	_txt(510,740,_t("在右侧切换弹种可直接调配两点。","Select a round on the right to assign both points."),16,MUTED,false,507)
	_txt(510,768,_t("自动保存，下次出击生效。","Saved automatically for your next sortie."),16,MUTED,false,507)

func _draw_fit(def:Dictionary)->void:
	if weapon=="mk57":
		_draw_mk57_fit()
		return
	var list:Array=ac.data.gun_parts.get(weapon,[])
	var cap:=int(def.slots)
	var paid:=int(ac.data.gun_slots.get(weapon,0))
	var free:=paid>list.size()
	_box(Rect2(488,168,552,624),BASE,LINE)
	FIELD.corners(self,Rect2(488,168,552,624),MUTED,10.)
	_txt(510,211,_t("武器升级","Weapon upgrades"),25,LIGHT,true,332)
	_txt(826,210,_t("已开槽  ","Unlocked  ")+"%d / %d"%[paid,cap],19,GREEN,true,191,HORIZONTAL_ALIGNMENT_RIGHT)
	_txt(510,249,_t("同型号共享配置。下列三项强化各可装两次。","Shared by model. Free refits. Limit two per upgrade."),17,MUTED,false,510)
	var labels:=[_t("强化弹芯","Projectile"),_t("供弹机构","Feeder"),_t("枪管校准","Calibration")]
	var effects:=[_t("伤害 +5%","Damage +5%"),_t("射速 +10%","Fire rate +10%"),_t("散布 −10%","Spread −10%")]
	for i in 3:
		var attr:String=ac.OPTIONS[i]
		var count:=list.count(attr)
		var lim:int=ac.upgrade_limit(weapon,attr)
		var y:=277+117*i
		_box(Rect2(507,y,514,103),TILE,LINE)
		_txt(524,y+42,labels[i],20,LIGHT,true,175)
		_txt(524,y+72,effects[i],16,ACCENT,false,183)
		_txt(710,y+59,"%d/%d"%[count,lim],18,GREEN if count>0 else MUTED,true,45)
		_button("upgrade/remove/"+attr,Rect2(768,y+29,54,45),"−",LIGHT,count>0)
		var how:="equip" if free else "buy"
		var title:=_t("装配","Fit") if free else _t("开槽  50 金鹰","Unlock  50 GE")
		_button("upgrade/"+how+"/"+attr,Rect2(835,y+29,168,45),title,ACCENT if free else GOLD,count<lim and list.size()<cap and (free or ac.data.gold>=ac.COST),true)
	_line(Vector2(510,637),Vector2(1018,637))
	_txt(510,678,_t("已装配 %d 项    空槽 %d","Fitted %d    Free slots %d")%[list.size(),paid-list.size()],18,GREEN,true,508)
	_txt(510,719,_t("右侧携弹数量适用于所有枪炮，导弹不变。","Ammo load applies to all guns. Missiles are unaffected."),16,MUTED,false,508)
	_txt(510,749,_t("免费调整，不占强化槽。下次出击生效。","Free of charge. No slot required. Applies next sortie."),16,MUTED,false,508)

func _two_hand_reserve(s:Dictionary)->int:
	return 2*int(s.spares)-int(s.xb_extra)

func _draw_weapon_profile(def: Dictionary, effective: Dictionary) -> void:
	_box(Rect2(488,168,552,277),FIELD.PLATE)
	_txt(510,201,str(def.code),19,INK,true,325)
	_txt(842,200,MK.label(MK.active(ac)) if weapon=="mk57" else str(def.label),17,INK,true,176,HORIZONTAL_ALIGNMENT_RIGHT)
	_line(Vector2(510,214),Vector2(1018,214),FIELD.LABEL)
	FIELD.weapon(self)
	_gun_pic(weapon,Rect2(508,224,512,206))
	_box(Rect2(488,461,552,331),BASE,LINE)
	FIELD.corners(self,Rect2(488,461,552,331),MUTED,10.)
	_txt(510,500,_t(def.role,def.role_en),23,ACCENT,true,508)
	var summary := _t(def.line,def.line_en)
	var detail := _t(def.trait,def.trait_en)
	if weapon=="phenix":
		detail = _t("分裂为 12 枚子弹体，每枚 75 伤害，按常规规则判定。","12 bomblets, 75 damage each. Normal damage rules.")
	elif weapon=="amws120":
		summary=_t("单手 / 背挂   ·   6 发 × %d 匣   ·   换弹 3 秒","Hand / pylon   ·   6 × %d rounds   ·   3 s reload")%(1+int(effective.spares))
	elif weapon=="jf120":
		var loaded:=int(effective.mag)
		var reserve:=_two_hand_reserve(effective)
		detail=_t("%d 发装填，%d 匣备用，共 %d 发。","%d loaded plus %d spares, %d total.")%[loaded,reserve,loaded*(1+reserve)]
		summary = _t("双手重炮，使用 M1A2 主炮实录。","Two hands. M1A2 gun recording.")
	_txt(510,535,summary,18,LIGHT,false,508)
	_txt(510,565,detail,18,LIGHT,false,508)
	_line(Vector2(510,586),Vector2(1018,586))
	var prev_name := _t("无，可直接购买","No prerequisite")
	if def.starter: prev_name = _t("初始配发","Standard issue")
	if ac.gun_defs.has(def.parent):
		var link := Rect2(624,595,396,37)
		hits["prereq"] = link
		if hover=="prereq": _box(link,TILE)
		prev_name = _gun_name(def.parent)
		var branch := int(ac.gun_defs[def.parent].col)
		if branch!=_weapon_tab():
			prev_name = _t(WEAPON_ZH[branch],WEAPON_EN[branch])+"   /   "+prev_name
		_weapon_field(620,_t("前置装备","Requires"),prev_name+"   →",ACCENT)
	else:
		_weapon_field(620,_t("前置装备","Requires"),prev_name)
	if _weapon_tab()==MISSILE_TAB:
		_weapon_field(667,_t("肩挂","Mount"),_t("机库 → 肩部兵装，左右成对","Hangar → Pauldron racks"))
		var cost:int=preload("res://scripts/xinba/research/TacEffects.gd").Delivery.RACK_COST[weapon]
		var refill:=_t("每组 %d 份，空投箱、车队和指挥所均可补给","%d unit per refill · Airdrops, convoys or posts")
		if cost>1:
			refill=_t("每组 %d 份，限车队或指挥所，空投箱无法补给","%d units per refill · Convoys or posts only")
		_weapon_field(714,_t("补给","Resupply"),refill%cost)
		_weapon_field(761,_t("转向和加速度","Turn / accel."),_t("每舱 −5%，极速不变","−5% per pod, top speed unchanged"))
		return
	var fire := _t("双手   ·   右键瞄准，Z 变倍","Two hands   ·   RMB aim, Z zoom") if def.two else (_t("单手   ·   G 切换 36 / 120 mm","One hand   ·   G swaps 36 / 120 mm") if def.dual else _t("单手   ·   精确直射","One hand   ·   Precision fire"))
	if def.two and def.dual: fire = _t("双手一把   ·   G 换口径，Z 变倍","Two hands   ·   G swaps calibre, Z zooms")
	var fitting := _t("手持专用","Handheld only")
	if ac.fits_pylon(weapon):
		fitting = _t("机库 → 左 / 右挂架   ·   T 切换背挂，G 切换口径","Hangar → Left / Right pylon   ·   T deploy, G calibre")
	if weapon=="amws120":
		fire=_t("单手   ·   仅 120 mm","One hand   ·   120 mm only")
		fitting=_t("左右均可   ·   AUTO 自动射击","Either side   ·   AUTO tracks and fires")
	_weapon_field(667,_t("操作","Handling"),fire)
	_weapon_field(714,_t("背挂","Pylons"),fitting)
	var speed := _t("跑步与水平飞行 −50%","Run and horizontal flight −50%") if weapon in ["oth1200","rail99"] else _t("无额外减速","No penalty")
	_weapon_field(761,_t("移动速度","Movement"),speed,AMBER if float(def.speed_factor)<1 else ACCENT)

func _draw_missile_stats() -> void:
	# Use the live flight model, including the same cell-count threshold for held fire.
	var missiles = host.rack_ui.pods.missiles
	var spec: Array = missiles.SPECS[weapon]
	var rapid := int(spec[0])>=10
	var values := [
		[_t("每侧载弹量","Missiles per side"),str(int(spec[0]))],
		[_t("单发基础伤害","Base damage"),str(int(spec[2]))],
		[_t("爆炸半径","Blast radius"),str(spec[1]).trim_suffix(".0")+" m"],
		[_t("最大锁定距离","Acquisition range"),"%d m"%int(spec[4])],
		[_t("最高弹速","Top speed"),"%d m/s"%int(spec[3])],
		[_t("最短发射间隔","Min. firing interval"),"%.2f s"%float(missiles.gaps[weapon])],
		[_t("锁定时间","Lock time"),_t("%.1f 秒 / 目标","%.1f s / target") % float(load("res://scripts/equipment.gd").rack(weapon).pj.lock.time_s)],
		[_t("发射方式","Fire mode"),_t("单发 / 最多 6 锁","Tap / 6 locks")]
	]
	if weapon=="phenix":
		values[1]=[_t("子弹体数量 × 单枚伤害","Bomblets × damage"),"%d × %d"%[missiles.CHILD_COUNT,int(spec[2])]]
		values[2]=[_t("单枚子弹体爆炸半径","Radius per bomblet"),"%d m"%int(spec[1])]
	for i in values.size():
		var y := 222+37*i
		_txt(1082,y,values[i][0],18,MUTED,false,224)
		_txt(1310,y,values[i][1],19,LIGHT,true,137,HORIZONTAL_ALIGNMENT_RIGHT)
	_line(Vector2(1082,510),Vector2(1447,510))
	for i in 2:
		var y := 524+41*i
		_box(Rect2(1082,y,98,33),TILE,LINE)
		_txt(1082,y+23,_t("点按","Tap") if i==0 else _t("长按","Hold"),16,ACCENT,true,98,HORIZONTAL_ALIGNMENT_CENTER)
		var hint := _t("开盖后发射一枚","Open and fire one") if i==0 else _t("松开后每个目标一枚","Release for one per lock")
		if i==0 and not rapid:hint=_t("自动选敌，无目标不发射","No target, no launch")
		_txt(1194,y+23,hint,17,LIGHT,false,253)
	_txt(1082,620,_t("原版肩架键 · 默认鼠标 5 / 反引号","Rack salvo · Mouse 5 / backtick"),16,MUTED,false,365,HORIZONTAL_ALIGNMENT_CENTER)

func _draw_gun_stats(s: Dictionary) -> void:
	var values := [
		[_t("基础伤害","Base damage"),"%.2f"%float(s.dmg)],
		[_t("射速（发/分）","Rounds / min"),"%.1f"%(float(s.rate)*60)],
		[_t("弹速（m/s）","Speed (m/s)"),str(int(s.speed))],
		[_t("基础散布（mrad）","Spread (mrad)"),"%.2f"%(float(s.spread)*1000.0)],
		[_t("穿透系数","Penetration"),"%.2f"%float(s.pen)],
		[_t("弹匣容量","Magazine"),str(int(s.mag))],
		[_t("单枪携弹量（发）","Rounds per gun"),str(int(s.mag)*(1+_reserves(s)))],
		[_t("换弹（秒）","Reload (s)"),"%.2f"%float(s.reload)],
		[_t("后坐力","Recoil"),"%.2f"%float(s.kick)],
		[_t("连射散布上限","Max spread multiplier"),"%.2f ×"%float(s.bloom)]
	]
	if ac.gun_defs[weapon].get("dual",false) and not ac.gun_defs[weapon].two:
		values[9]=[_t("连射散布上限","Max spread (mrad)"),"%.2f mrad"%(1000.*float(s.spread)*float(s.bloom))]
	if weapon in ["j36l","rail99"]:
		values[2]=[_t("贯穿距离","Piercing range"),"1000 m" if weapon=="rail99" else "2200 m"]
	elif weapon=="oth1200":
		values[4]=[_t("爆炸半径","Blast radius"),"210 m"]
	if weapon=="rail99":
		values[0]=[_t("命中 BETA","Effect on BETA"),_t("立即摧毁","Instant kill")]
		values[1]=[_t("蓄力时间","Charge time"),"2 s"]
		values[3]=[_t("伤害判定直径","Hit diameter"),"51 m"]
		values[4]=[_t("持续照射","Beam duration"),"5 s"]
		values[5]=[_t("每次装填","Rounds per load"),_t("1 发","1")]
		values[7]=[_t("每发换弹","Reload after each shot"),"10 s"]
		values[8]=[_t("蓄力与照射时转速","Turn (charge / fire)"),"20%"]
		values[9]=[_t("命中间隔 × 判定次数","Hit interval × checks"),"0.25 s × 20"]
	if weapon=="mk57":
		var code:=int(s.xb_mk)
		values[0][0]=_t("直击伤害","Direct damage")
		values[3][1]="%.3f"%(float(s.spread)*1000.)
		values[4]=[_t("最多贯穿目标","Max targets"),str(MK.MAX_BODIES)] if MK.kind(code)==0 else [_t("爆炸半径","Blast radius"),String.num(MK.area(code),1)+" m"]
	var he:bool=host.ammunition.mode=="HE"
	var can:bool=host.ammunition.mode=="CAN"
	if weapon in ["jf120","amws120"]:
		values[0][1]="%.2f"%(s.xb_damage*(host.ammunition.HE_DAMAGE if he else host.ammunition.AP_DAMAGE))
		values[2][1]="1100"
		values[4]=[_t("爆炸半径","Blast radius"),"%d m"%int(host.ammunition.RADIUS)] if he else [_t("穿透系数","Penetration"),"%.2f"%host.ammunition.AP_PEN]
		if can:
			values[0]=[_t("弹丸数 × 单丸基础伤害","Pellets × damage"),"%d × %.1f"%[host.ammunition.PELLET_COUNT,host.ammunition.PELLET_DAMAGE*s.xb_damage]]
			values[2]=[_t("弹丸速度（m/s）","Pellet speed (m/s)"),str(int(host.ammunition.PELLET_SPEED))]
			values[4]=[_t("100 米处弹群半径","Radius at 100 m"),"≈ 5 m"]
	for i in values.size():
		var y := 216+26*i
		_txt(1082,y,values[i][0],18,MUTED,false,261)
		_txt(1341,y,values[i][1],19,LIGHT,true,105,HORIZONTAL_ALIGNMENT_RIGHT)
	_line(Vector2(1082,465),Vector2(1447,465))
	if weapon=="mk57":
		_draw_mk57_ammo(int(s.xb_mk))
		return
	_txt(1082,490,_t("120 mm 弹种","120 mm ammo"),17,ACCENT,true,160)
	var gain:float=s.xb_damage if ac.gun_defs[weapon].dual or weapon in ["jf120","amws120"] else 1.
	var brief:=_t("高爆 %.1f  ·  %d m","%.1f DMG  ·  %d m")%[host.ammunition.HE_DAMAGE*gain,int(host.ammunition.RADIUS)] if he else (_t("钢针  ·  %.1f 伤害","APFSDS  ·  %.1f DMG")%(host.ammunition.AP_DAMAGE*gain))
	if can:brief="%.1f / %dm  %d×%.1f"%[host.ammunition.CARRIER_DAMAGE*gain,host.ammunition.OPEN_AT,host.ammunition.PELLET_COUNT,host.ammunition.PELLET_DAMAGE*gain]
	_txt(1243,490,brief,16,LIGHT,true,204,HORIZONTAL_ALIGNMENT_RIGHT)
	_button("shell/AP",Rect2(1082,500,117,38),_t("穿甲弹 AP","AP"),ACCENT,true,not he and not can)
	_button("shell/HE",Rect2(1206,500,117,38),_t("高爆弹 HE","HE"),AMBER,true,he)
	_button("shell/CAN",Rect2(1330,500,117,38),_t("霰弹 CAN","Canister"),GREEN,true,can)
	var ammo_hint := _t("手持、全部背炮及枭龙   ·   单机及合作","Hands, all pylons and JF-120  ·  Solo / co-op")
	if not ac.gun_defs[weapon].dual and weapon not in ["jf120","amws120"]:
		ammo_hint = _t("仅设置其他武器的 120 mm 弹种","Sets the ammo for your other 120 mm guns")
	if host.rack_ui.online():
		var special=host.get_node_or_null("SpecialWeapons")
		ammo_hint = _t("合作已同步   ·   房主判伤","Co-op active  ·  Host resolves damage") if is_instance_valid(special) and special.coop.active else _t("原版判伤   ·   出击后全员同版启用","Stock damage until all pilots sync in flight")
	_txt(1082,558,ammo_hint,15,MUTED,false,365,HORIZONTAL_ALIGNMENT_CENTER)

func _draw_armory() -> void:
	_draw_weapon_tabs()
	_draw_weapon_rows()
	if ac.classified(weapon):
		_ace_panel()
		return
	var def: Dictionary = ac.gun_defs[weapon]
	var missile := _weapon_tab()==MISSILE_TAB
	var effective:Dictionary={} if missile else host.fit.stats(ac,"" if host.last_machine=="su30t4" else host.last_machine,weapon)
	# Pane has a private stats copy. Actual extra damage is applied only at hit time.
	if effective.get("xb_eo",false):
		effective.dmg*=1.1
		effective.xb_damage*=1.1
	if gunfit and not missile and not ac.gun_locked(weapon):_draw_fit(def)
	else:_draw_weapon_profile(def,effective)
	_box(Rect2(1060,98,410,694),BASE,LINE)
	FIELD.corners(self,Rect2(1060,98,410,694),ACCENT,13.)
	draw_rect(Rect2(1060,112,4,34),ACCENT)
	_txt(1082,139,_gun_name(weapon),25,LIGHT,true,365)
	var heading := _t("肩挂导弹  ","Shoulder missiles  ") if missile else _t("主炮性能    /    ","Primary weapon    /    ")
	if missile:_txt(1082,172,heading+str(def.label),17,ACCENT,true,363)
	else:
		var bonus:=roundi(100.*float(effective.xb_bonus))
		var title:=_t("同国 +4%","National +4%") if bonus==4 else (_t("联合研发 +2%","Joint +2%") if bonus==2 else _t("无派系加成","No bonus"))
		_txt(1082,172,_label(ac.key_for(host.last_machine)) if ac.entries.has(ac.key_for(host.last_machine)) else host.last_machine,16,MUTED,false,222)
		_txt(1306,172,_t("固定武装","Fixed weapons") if host.last_machine=="su30t4" else title,16,ACCENT,true,141,HORIZONTAL_ALIGNMENT_RIGHT)
	_line(Vector2(1082,189),Vector2(1447,189))
	if missile: _draw_missile_stats()
	else:
		_draw_gun_stats(effective)
		_draw_carry(effective)
	var divider:=634 if missile else 679
	_line(Vector2(1082,divider),Vector2(1447,divider))
	var remain := maxi(0,int(def.price)-int(ac.data.silver))
	var installed: bool = ac.gun_installed.has(weapon)
	var unlocked: bool = not ac.gun_locked(weapon)
	var message := _t("可购买","Available")
	if not installed: message = _t("缺少导弹组件，请检查安装","Missing launcher files. Check installation.") if missile else _t("请先启用此武器包并重启","Enable this weapon pack and restart")
	elif unlocked and host.last_machine=="su30t4": message = _t("固定武装，此项仅供其他机体","Fixed weapons. For other TSFs only.")
	elif unlocked and weapon=="phenix": message = _t("F-14 独立肩挂，可同时保留四枪","F-14 shoulders keep all four guns")
	elif unlocked and missile: message = _t("请在机库「肩部兵装」中成对选装","Equip the pair in Pauldron Racks.")
	elif unlocked: message = _t("可在机库手持或背挂选装","Equip in hand or on a pylon") if ac.fits_pylon(weapon) else _t("请在机库的手持武器列表中选装","Equip in the hangar loadout menu")
	elif not ac.gun_available(weapon): message = _t("请先解锁  ","Unlock first  ")+_gun_name(def.parent)
	elif remain: message = _t("还需 %d 银狮","Need %d more SL")%remain
	_txt(1082,672 if missile else 705,message,18 if missile else 16,GREEN if unlocked and installed else AMBER,true,365,HORIZONTAL_ALIGNMENT_CENTER)
	var button_label := _t("解锁    %d 银狮","Unlock    %d SL")%int(def.price)
	if unlocked and not missile and installed:
		var caption:=_t("返回武器资料","Weapon overview") if gunfit else (_t("升级    %d / %d","Upgrades    %d / %d")%[ac.data.gun_parts.get(weapon,[]).size(),def.slots])
		if weapon=="mk57" and not gunfit:caption=_t("口径与弹种","Calibre & ammo")
		_button("gunfit",Rect2(1082,720,365,52),caption,ACCENT,true,true)
		return
	if unlocked: button_label = _t("已解锁","Owned")
	_button("buy_gun",Rect2(1082,702,365,65) if missile else Rect2(1082,720,365,52),button_label,AMBER,ac.gun_available(weapon) and not unlocked and remain==0 and ac.issue=="",true)

func _ready() -> void:
	ac = host.account
	legacy_tsf = ac.fleet.joint.choices.size()==3
	if legacy_tsf: MAP[4] = [[0,0],[1,0],[2,0]]
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","SimHei","Noto Sans CJK SC","Arial"])
	bold = font.duplicate() as SystemFont
	bold.font_weight = 700
	for line in ac.fleet.lines:
		var ids := []
		for row in line.main: ids.append(row[0])
		for branch in line.branches:
			for n in branch.slice(1): ids.append(n[0])
		bands.append(ids)
	bands.append(ac.fleet.joint.choices.filter(func(n):return n[0]!="bmpt").map(func(n):return n[0]))
	_sync_bmpt()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for i in WEAPON_ZH.size(): weapon_rows.append([])
	for gun_id in ac.gun_defs:
		weapon_rows[int(ac.gun_defs[gun_id].col)].append(gun_id)
	for rows in weapon_rows:
		rows.sort_custom(func(a,b):return int(ac.gun_defs[a].row)<int(ac.gun_defs[b].row))
	get_viewport().size_changed.connect(queue_redraw)
	set_process(false)

func _t(cn: String, en: String) -> String:
	return en if ac.data.en else cn

func _label(k: String) -> String:
	if ac.classified(k):return "？？？"
	return TSF_EN[k][0] if ac.data.en and TSF_EN.has(k) else str(ac.entries[k][1])

func _name_of(k: String) -> String:
	if ac.classified(k):return "？？？"
	if ac.data.en and k in TSF_EN and TSF_EN[k][1].ends_with(" generation"):return ""
	if legacy_tsf and k=="xfj01" and ac.data.en: return "Shiranui Second"
	return TSF_EN[k][1] if ac.data.en and TSF_EN.has(k) else str(ac.entries[k][2])

func _role(k: String) -> String:
	if ac.classified(k):return "？？？"
	var info:Dictionary=ac.fleet.balance.roster[k]
	var gen:=int(info.generation)
	return _t("第 %d 代","Gen %d")%gen


func _finish_unlock(accept: bool) -> void:
	if unlock_prompt.is_empty(): return
	var confirmed := unlock_prompt
	unlock_prompt = {}
	hits.clear()
	hover = ""
	dragging = false
	queue_redraw()
	if not accept or not expanded or (host.combat and not host.results): return
	if confirmed.has("formation"):
		if parts and key=="f47" and ac.fit_formation(true,true):
			_notify(_t("超控指挥数据链已装配    −200 金鹰","Datalink fitted    −200 GE"))
		else:_notify(_t("未购买，请检查机体与余额。","No purchase. Check the TSF and balance."))
		return
	if confirmed.has("foil"):
		if parts and key==ac.FOIL_MODEL and ac.buy_foil():
			_notify(_t("箔条扩容已永久解锁    −200 金鹰","Chaff upgrade unlocked    −200 GE"))
		else:_notify(_t("未购买，请检查机体、余额和解锁状态。","No purchase. Check the airframe, balance and upgrade status."))
		return
	if confirmed.has("j20_blades"):
		if parts and key=="j20" and confirmed.j20_blades==key and ac.buy_j20_blades():
			_notify(_t("四刀联动已永久解锁    −%d 金鹰","Four-Blade Link unlocked    −%d GE")%ac.J20_BLADES_COST)
		else:_notify(_t("未购买，请检查机体、余额和解锁状态。","No purchase. Check the airframe, balance and upgrade status."))
		return
	if confirmed.has("cocoon"):
		if parts and confirmed.cocoon==key and ac.buy_cocoon(key):
			_notify(_t("茧系统已永久解锁    −200 金鹰","Cocoon unlocked    −200 GE"))
		else:_notify(_t("未购买，请检查机体、余额和解锁状态。","No purchase. Check the airframe, balance and upgrade status."))
		return
	if confirmed.has("speed"):
		if key=="j36" and parts and ac.buy_speed():
			_notify(_t("高速增伤已永久解锁    −200 金鹰","Speed damage unlocked    −200 GE"))
		else:_notify(_t("未购买，请检查机体、余额和解锁状态。","No purchase. Check the airframe, balance and upgrade status."))
		return
	if confirmed.has("premium"):
		if ac.buy_premium():_notify(_t("高级账号已启用，剩余 50 场。","Premium active for 50 sorties."))
		elif ac.issue=="":_notify(_t("请检查剩余场次和金鹰余额。","Check your remaining sorties and GE."))
		return

func _draw_unlock_prompt() -> void:
	# Replace every underlying hit area, including the footer and scroll bar.
	hits.clear()
	_box(Rect2(0,0,W,H),FIELD.DIM)
	_box(Rect2(403,270,694,340),BASE,LINE)
	_box(Rect2(403,270,694,4),AMBER)
	FIELD.corners(self,Rect2(403,270,694,340),AMBER,14.)
	if unlock_prompt.has("formation"):
		var can_buy:bool=key=="f47" and parts and ac.allowed(key) and not ac.locked(key) and not ac.formation_owned() and ac.data.gold>=ac.FORMATION_PRICE and ac.issue=="" and not ac.read_only
		_txt(438,321,_t("F-47    /    编队　超控指挥数据链","F-47    /    Formation · Command Override Datalink"),25,AMBER,true,624)
		_txt(438,361,_t("本队 AI 战斗水平 +1 级。剑圣强化至上限，保留战斗偏好。","Wing AI fight one class higher. Kensei reach peak skill and retain style."),18,LIGHT,true,624)
		_txt(438,395,_t("每名其他真人队友使命令点恢复加快 33.3%，最多 100%。","CP recovery +33.3% per other human pilot, up to +100%."),17,LIGHT,false,624)
		_txt(438,426,_t("仅房主可消耗命令点。多机不叠加，名册等级不变。","Only the host spends CP. No stacking or permanent promotions."),17,MUTED,false,624)
		_txt(438,457,_t("永久解锁，可免费装卸，不占普通槽位。","Permanent unlock. Free refits, no regular slot used."),17,ACCENT,true,624)
		_txt(438,495,_t("当前 %d 金鹰    /    解锁后 %d 金鹰","Balance %d GE    /    After purchase %d GE")%[ac.data.gold,maxi(0,ac.data.gold-ac.FORMATION_PRICE)],19,GOLD,true,624)
		_button("unlock_cancel",Rect2(438,533,298,50),_t("取消   [Esc]","Cancel   [Esc]"),LIGHT)
		_button("unlock_confirm",Rect2(764,533,298,50),_t("解锁并装配    200 金鹰","Unlock & fit    200 GE"),AMBER,can_buy,true)
		return
	if unlock_prompt.has("foil"):
		var can_buy:bool=key==ac.FOIL_MODEL and parts and not ac.locked(key) and not ac.foil_unlocked() and ac.data.gold>=ac.FOIL_COST and ac.issue=="" and not ac.read_only
		_txt(438,322,_label(key)+_t("   /   箔条扩容","   /   Chaff upgrade"),28,AMBER,true,624)
		_txt(438,365,_t("每次出击携带 5 发箔条，发射间隔 1 秒。","Carry 5 chaff loads per sortie. 1 s between shots."),20,LIGHT,true,624)
		_txt(438,405,_t("沿用箔条按键（默认 Y）。战场补给不会恢复箔条。","Use the chaff key (default Y). No field refills."),18,MUTED,false,624)
		_txt(438,443,_t("永久生效，不可拆卸，不占用 12 个普通槽位。","Permanent. Cannot be removed. Uses no regular slots."),19,ACCENT,true,624)
		_txt(438,488,_t("当前 %d 金鹰    /    解锁后 %d 金鹰","Balance %d GE    /    After purchase %d GE")%[ac.data.gold,maxi(0,ac.data.gold-ac.FOIL_COST)],20,GOLD,true,624)
		_button("unlock_cancel",Rect2(438,533,298,50),_t("取消   [Esc]","Cancel   [Esc]"),LIGHT)
		_button("unlock_confirm",Rect2(764,533,298,50),_t("永久解锁    200 金鹰","Unlock    200 GE"),AMBER,can_buy,true)
		return
	if unlock_prompt.has("j20_blades"):
		var cost:int=ac.J20_BLADES_COST
		var can_buy:bool=key=="j20" and parts and ac.allowed(key) and not ac.locked(key) and not ac.j20_blades_unlocked() and ac.data.gold>=cost and ac.issue=="" and not ac.read_only
		_txt(438,319,_t("歼-20   /   四刀联动    ·    单机与联机","J-20   /   Four-Blade Link    ·    Solo & co-op"),25,AMBER,true,624)
		_txt(438,352,_t("流光随判定距离延长，单刀伤害与机体速度不变。","Trails match the longer reach. Damage per blade and speed are unchanged."),16,LIGHT,true,624)
		_txt(438,381,_t("双刀    NOE 原握姿，判定 +20%    ·    Q+D / E+A 转身斩 +25%","Twin NOE    Stock grip, reach +20%    ·    Q+D / E+A pivot +25%"),17,ACCENT,true,624)
		_txt(438,410,_t("四刀    NOE X 形 +20%    ·    Q+D / E+A 转身斩 +40%","Four blades    NOE X stance +20%    ·    Q+D / E+A pivot +40%"),17,ACCENT,true,624)
		_txt(438,439,_t("Alt 冲刺和双刀特殊动作会带动背刀。","The back blades follow Alt dashes and special twin-blade moves."),16,LIGHT,false,624)
		_txt(438,466,_t("永久解锁，不占普通槽位。联机时由房主判定命中。","Permanent, no slot required. The host resolves co-op hits."),16,MUTED,false,624)
		_txt(438,501,_t("当前 %d 金鹰    /    解锁后 %d 金鹰","Balance %d GE    /    After purchase %d GE")%[ac.data.gold,maxi(0,ac.data.gold-cost)],19,GOLD,true,624)
		_button("unlock_cancel",Rect2(438,533,298,50),_t("取消   [Esc]","Cancel   [Esc]"),LIGHT)
		_button("unlock_confirm",Rect2(764,533,298,50),_t("永久解锁    %d 金鹰","Unlock    %d GE")%cost,AMBER,can_buy,true)
		return
	if unlock_prompt.has("cocoon"):
		var can_buy:bool=key in ac.COCOON_MODELS and key==unlock_prompt.cocoon and parts and not ac.locked(key) and not ac.cocoon_unlocked(key) and ac.data.gold>=ac.COCOON_COST and ac.issue=="" and not ac.read_only
		_txt(438,322,_label(key)+_t("   /   茧系统","   /   Cocoon"),28,AMBER,true,624)
		_txt(438,365,_t("个人击杀满 100 / 200 / 300 后自动充能，之后每 300 杀一次。","Charge after 100, then 200, then every 300 personal kills."),20,LIGHT,true,624)
		_txt(438,405,_t("红色待命时不累计击杀，成功闪避或拦截一次后从零计数。","One charge. No progress while ready. A dodge or block resets the count."),18,MUTED,false,624)
		_txt(438,443,_t("永久生效，不可拆卸，不占用 12 个普通槽位。","Permanent. Cannot be removed. Uses no regular slots."),19,ACCENT,true,624)
		_txt(438,488,_t("当前 %d 金鹰    /    解锁后 %d 金鹰","Balance %d GE    /    After purchase %d GE")%[ac.data.gold,maxi(0,ac.data.gold-ac.COCOON_COST)],20,GOLD,true,624)
		_button("unlock_cancel",Rect2(438,533,298,50),_t("取消   [Esc]","Cancel   [Esc]"),LIGHT)
		_button("unlock_confirm",Rect2(764,533,298,50),_t("永久解锁    200 金鹰","Unlock    200 GE"),AMBER,can_buy,true)
		return
	if unlock_prompt.has("speed"):
		var can_buy:bool=key=="j36" and parts and not ac.locked(key) and not ac.speed_unlocked() and ac.data.gold>=ac.SPEED_COST and ac.issue=="" and not ac.read_only
		_txt(438,322,_t("歼-36   /   高速增伤","J-36   /   Speed damage"),28,AMBER,true,624)
		_txt(438,365,_t("超过 700 km/h 后，每快满 10 km/h，全武器伤害 +1%。","Above 700 km/h, each full 10 km/h adds 1% to all damage."),20,LIGHT,true,624)
		_txt(438,405,_t("每 0.5 秒更新。900 km/h 时伤害提升 20%。","Updates every 0.5 s. At 900 km/h the bonus is 20%."),18,MUTED,false,624)
		_txt(438,443,_t("永久生效，不可拆卸，不占用 12 个普通槽位。","Permanent. Cannot be removed. Uses no regular slots."),19,ACCENT,true,624)
		_txt(438,488,_t("当前 %d 金鹰    /    解锁后 %d 金鹰","Balance %d GE    /    After purchase %d GE")%[ac.data.gold,maxi(0,ac.data.gold-ac.SPEED_COST)],20,GOLD,true,624)
		_button("unlock_cancel",Rect2(438,533,298,50),_t("取消   [Esc]","Cancel   [Esc]"),LIGHT)
		_button("unlock_confirm",Rect2(764,533,298,50),_t("永久解锁    200 金鹰","Unlock    200 GE"),AMBER,can_buy,true)
		return
	if unlock_prompt.has("premium"):
		var n:int=ac.remaining()
		var ready:bool=n==0 and ac.data.gold>=ac.PREMIUM_PRICE and ac.issue==""
		_txt(438,322,_t("高级账号","Premium account"),30,AMBER,true,624)
		_txt(438,365,_t("200 金鹰购买 50 场，任务失败也计一次。","200 GE for 50 sorties. Failed missions also count."),20,LIGHT,true,624)
		_txt(438,405,_t("完成任务    生还 200   获救 100   阵亡 50 银狮","Mission success    Survived 200   Rescued 100   KIA 50 SL"),19,SILVER,false,624)
		_txt(438,439,_t("高级账号    完成奖励 ×2    击杀银狮 +50%    金鹰不变","Premium    Completion ×2    Kill SL +50%    GE unchanged"),19,ACCENT,true,624)
		_txt(438,487,_t("剩余 %d 场      当前 %d 金鹰","%d sortie left       Balance %d GE" if n==1 else "%d sorties left       Balance %d GE") % [n,ac.data.gold],21,GREEN,true,624)
		var offer:=_t("确认购买  ·  200 金鹰","Buy for 200 GE") if ready else (_t("生效中","Active") if n else _t("金鹰不足","Insufficient GE"))
		_button("unlock_cancel",Rect2(438,533,298,50),_t("返回   [Esc]","Back   [Esc]"),LIGHT)
		_button("unlock_confirm",Rect2(764,533,298,50),offer,AMBER,ready,true)
		return

# Local display preference only. Neither the research ledger nor pilot saves
# are written when reading, dismissing or opting out of these notes.
const MOD_VERSION := "v4.1.7"
const NEWS_FILE := "user://Xinba_ResearchNews_400.cfg"
var news_visible := false
var traits:=false
var news_hidden := false
var news_error := false
var news_language_error := false

func _news_opened() -> void:
	news_visible = false
	news_error = false
	news_language_error = false
	dragging = false
	if not expanded: return
	var cfg := ConfigFile.new()
	news_hidden = cfg.load(NEWS_FILE) == OK and cfg.get_value("updates","hidden_version","") == MOD_VERSION
	news_visible = not news_hidden
	if news_visible: _load_guide()

func _switch_language() -> bool:
	dragging = false
	if not ac.language(): return false
	note = ""
	if guide or news_visible:
		var fraction := guide_y/maxf(1.0,_guide_max())
		_load_guide()
		_guide_scroll(fraction*_guide_max())
	host.refresh_language()
	return true

var previous_guide_y := 0.0

func _news_action(id: String) -> void:
	if id == "news_language":
		news_language_error = not _switch_language()
	elif id == "news_hide":
		if ac.read_only: return
		var cfg := ConfigFile.new()
		cfg.set_value("updates","hidden_version","" if news_hidden else MOD_VERSION)
		news_error = cfg.save(NEWS_FILE) != OK
		if not news_error: news_hidden = not news_hidden
	elif id == "news_continue":
		news_visible = false
		dragging = false
		hits.clear()
		hover = ""
		if guide:
			_load_guide()
			_guide_scroll(previous_guide_y * _guide_max())
	elif id.begins_with("guide/"):
		var i := int(id.get_slice("/",1))
		if i >= 0 and i < guide_sections.size(): _guide_scroll(guide_sections[i].y)
	else: return
	queue_redraw()

func _news_input(e: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	_guide_input(e)
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_F8: toggle()
			KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE: _news_action("news_continue")
			KEY_SPACE: _news_action("news_hide")
	elif e is InputEventMouseMotion:
		var id := _hit(e.position)
		if hover != id:
			hover = id
			queue_redraw()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		_news_action(_hit(e.position))

func _draw_news() -> void:
	_box(Rect2(0,0,W,79),BASE)
	FIELD.heading(self)
	_box(Rect2(30,18,109,43),ACCENT)
	_txt(42,50,"NDIV",29,INK,true)
	_txt(161,50,_t("更新公告","Patch notes"),27,LIGHT,true,244)
	_txt(431,48,"Xinba    /    "+MOD_VERSION,21,ACCENT,true,500)
	_txt(991,47,"NDIV     "+str(ProjectSettings.get_setting("application/config/version")),16,MUTED,true,296,HORIZONTAL_ALIGNMENT_RIGHT)
	_button("news_language",Rect2(1312,18,158,43),_t(XT.language(),"中文"),ACCENT)
	_guide_page()
	_box(Rect2(30,806,1440,59),BASE,LINE)
	hits.news_hide = Rect2(45,809,430,52)
	var c := ACCENT if news_hidden or hover == "news_hide" else MUTED
	_box(Rect2(54,823,24,24),ACCENT if news_hidden else INK,c)
	if news_hidden:
		_line(Vector2(59,835),Vector2(65,841),INK,3)
		_line(Vector2(65,841),Vector2(74,828),INK,3)
	_txt(94,842,_t("本版本不再显示    [空格]","Hide until next update    [Space]"),19,LIGHT,false,386)
	if news_error or news_language_error:
		_txt(492,842,_t("偏好保存失败，请重试。","Could not save this preference. Try again."),17,AMBER,false,644)
	else:
		_txt(492,842,_t("可在「游玩须知」重新打开公告","Reopen these notes from the Player Guide."),17,MUTED,false,644)
	_button("news_continue",Rect2(1189,814,261,43),_t("返回    [Enter]","Back    [Enter]") if guide else _t("进入研发    [Enter]","Research    [Enter]"),ACCENT,true,true)

# Keep classified names out of the reader until the corresponding purchase
# becomes visible. The documentation on disk is complete.
func _reader_names(source: String) -> String:
	if ac.classified("f47"): source = source.replace("F-47","???")
	if ac.classified("su57_022"): source = source.replace("T50-1","???")
	if ac.classified("t94p3"):
		source = source.replace("不知火 Phase 3","？？？").replace("P3","???")
	if ac.classified("su30t4"): source = source.replace("Project100","???")
	if ac.classified("j36"):
		source = source.replace("歼-36 战术机","？？？").replace("J-36 TSF","???").replace("歼-36 机体","？？？").replace("J-36 airframe","???")
	if ac.classified("rail99"): source = source.replace("99 式电磁炮","？？？").replace("Type 99 railgun","???")
	if ac.classified("oth1200"): source = source.replace("1200 mm OTH","???")
	return source

func _wrap_reader(s: String) -> void:
	# Binary search avoids repeatedly shaping entire paragraphs for long notes.
	while not s.is_empty():
		var n := 1
		var upper := s.length()
		while n < upper:
			var m := ceili((n+upper)*0.5)
			if font.get_string_size(s.left(m),HORIZONTAL_ALIGNMENT_LEFT,-1,20).x <= GUIDE_WINDOW.size.x-28: n = m
			else: upper = m-1
		if n<s.length():
			if ac.data.en:
				var boundary := s.left(n+1).rfind(" ")
				if boundary > (n/2 if Lang.on else 0): n = boundary  # (a language written without spaces: cut where the line is full)
			elif n>1:
				var chars := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789./_%+-°"
				if s[n] in "，。；！、）”》」：": n -= 1
				var edge:=n
				while edge>0 and s[edge] in chars and s[edge-1] in chars: edge -= 1
				if edge>0:n=edge
		guide_lines.append({"text":s.left(n),"y":guide_height,"heading":false})
		guide_height += GUIDE_LINE
		s = s.substr(n).strip_edges()
	guide_height += 7

func _load_guide() -> void:
	guide_sections.clear()
	guide_lines.clear()
	guide_y = 0
	guide_height = 0
	var filename := ("UPDATES_" if news_visible else "NOTICE_")+_t("ZH","EN")+".txt"
	var path: String = host.root_dir.path_join(filename)
	var source := ""
	if FileAccess.file_exists(path):
		source = FileAccess.get_file_as_string(path).trim_prefix("\ufeff").replace("\r","").strip_edges()
	var lines := source.split("\n")
	for i in lines.size():  # (whole paragraphs, before they are cut into lines)
		lines[i] = _reader_names(XT.shown(lines[i].strip_edges(),ac.data.en))
	guide_title = _t("更新公告","Patch notes") if news_visible else _t("游玩须知","Player Guide")
	guide_meta = ""
	if lines.size() < 3:
		guide_meta = _t("请检查文件  ","Check file  ")+filename
		return
	guide_title = lines[0]
	guide_meta = lines[1]
	var heading := true
	for i in range(2,lines.size()):
		var s := lines[i].strip_edges()
		if s.is_empty():
			heading = true
			continue
		if heading:
			if guide_height > 0: guide_height += 19
			guide_sections.append({"text":s,"y":guide_height})
			guide_lines.append({"text":s,"y":guide_height,"heading":true})
			guide_height += 43
			heading = false
		else: _wrap_reader(s)
	guide_height += 11


func transition() -> void:
	if expanded: toggle()
	recent = host.results and ac.data.last.get("token","") == host.token
	hover = ""
	queue_redraw()

func toggle() -> void:
	if not expanded and host.combat and not host.results: return
	unlock_prompt = {}
	expanded = not expanded
	lighting_page = false
	traits=false
	_news_opened()
	armory = false
	melee_page = false
	guide = false
	host.layer = 510 if expanded else 118
	if expanded:
		previous_mouse = Input.mouse_mode
		_sync_bmpt()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var cur: String = ac.key_for(host.last_machine)
		for i in bands.size():
			if cur in bands[i]:
				key = cur
				tab = i
				_scroll_to(MAP[tab][bands[i].find(cur)][1]*180.0-180.0)
				break
		parts = false
	else:
		dragging = false
		Input.mouse_mode = previous_mouse
	mouse_filter = Control.MOUSE_FILTER_STOP if expanded else Control.MOUSE_FILTER_IGNORE
	hover = ""
	hits.clear()
	queue_redraw()

func notify_lock(k: String) -> void:
	_notify(_label(k)+_t("  尚未解锁   [F8]","   Locked   [F8]"))

func _notify(s: String) -> void:
	note = s
	timer = 3.5
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	if timer > 0:
		timer -= delta
		if timer <= 0:
			note = ""
			queue_redraw()
	if _loading_task>=0 and WorkerThreadPool.is_task_completed(_loading_task):
		_finish_picture()
	if timer<=0 and _loading_task<0: set_process(false)

func _hit(p: Vector2) -> String:
	var at := (p-origin)/zoom
	for id in hits:
		if hits[id].has_point(at): return id
	return ""

func _armory_input(e: InputEvent) -> void:
	var branch := _weapon_tab()
	var ids := _branch_list()
	var row := ids.find(weapon)
	var next := row
	if e is InputEventKey and e.pressed:
		match e.keycode:
			KEY_Q,KEY_E:
				if not e.echo and branch==0:
					var idx := DUAL_BRANCHES.find(ac.gun_defs[weapon].nation)
					_action("nation/"+DUAL_BRANCHES[posmod(idx+(1 if e.keycode==KEY_E else -1),DUAL_BRANCHES.size())])
				return
			KEY_LEFT,KEY_RIGHT:
				if not e.echo:
					var step := 1 if e.keycode==KEY_RIGHT else -1
					_action("weapon_tab/"+str(posmod(branch+step,weapon_rows.size())))
				return
			KEY_UP: next -= 1
			KEY_DOWN: next += 1
			KEY_HOME: next = 0
			KEY_END: next = ids.size()-1
	elif e is InputEventMouseButton and e.pressed and WEAPON_LIST.has_point((Vector2(e.position)-origin)/zoom):
		if e.button_index==MOUSE_BUTTON_WHEEL_UP: next -= 1
		elif e.button_index==MOUSE_BUTTON_WHEEL_DOWN: next += 1
	if next!=row and next>=0 and next<ids.size(): _action("gun/"+str(ids[next]))

func _input(e: InputEvent) -> void:
	if host.combat and not host.results: return
	if expanded and news_visible:
		_news_input(e)
		return
	if expanded and not unlock_prompt.is_empty():
		get_viewport().set_input_as_handled()
		if e is InputEventKey and e.pressed and not e.echo:
			if e.keycode == KEY_ESCAPE: _finish_unlock(false)
			elif e.keycode == KEY_F8: toggle()
		elif e is InputEventMouseMotion:
			var id := _hit(e.position)
			if hover != id:
				hover = id
				queue_redraw()
		elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			_action(_hit(e.position))
		return
	var used := expanded
	if expanded and guide:
		if not lighting_page:
			_guide_input(e)
		elif e is InputEventKey and e.alt_pressed and e.keycode == KEY_F7:
			queue_redraw()
	elif expanded and melee_page:
		_melee_input(e)
	elif expanded and armory:
		_armory_input(e)
	elif expanded and not parts and not traits and not armory and _max_scroll()>0:
		if e is InputEventMouseButton:
			var coord := (Vector2(e.position)-origin)/zoom
			if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				_scroll_to(offset_y+(-1 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1)*180.0*e.factor)
			if e.button_index==MOUSE_BUTTON_LEFT:
				if not e.pressed: dragging = false
				elif _track().has_point(coord):
					dragging = true
					var thumb := _handle()
					grip = coord.y-thumb.position.y if thumb.has_point(coord) else thumb.size.y/2
					_scroll_to((coord.y-grip-237)*_max_scroll()/(538-thumb.size.y))
		if dragging and e is InputEventMouseMotion:
			_scroll_to(((e.position.y-origin.y)/zoom-grip-237)*_max_scroll()/(538-_handle().size.y))
		if e is InputEventKey and e.pressed and e.keycode in [KEY_DOWN,KEY_UP,KEY_PAGEDOWN,KEY_PAGEUP,KEY_HOME,KEY_END]:
			match e.keycode:
				KEY_HOME: _scroll_to(0)
				KEY_END: _scroll_to(_max_scroll())
				KEY_UP,KEY_PAGEUP: _scroll_to(offset_y-(180.0 if e.keycode==KEY_UP else 540.0))
				_: _scroll_to(offset_y+(180.0 if e.keycode==KEY_DOWN else 540.0))
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_F8 or (expanded and e.keycode == KEY_ESCAPE):
			if guide and expanded and e.keycode == KEY_ESCAPE:
				_action("guide_back")
			elif (armory or melee_page) and expanded and e.keycode == KEY_ESCAPE:
				_action("airframes")
			elif traits and expanded and e.keycode == KEY_ESCAPE:
				_action("traits_back")
			elif parts and expanded and e.keycode == KEY_ESCAPE:
				_action("parts")
			else: toggle()
			used = true
		elif expanded and not guide and not armory and not melee_page and e.keycode in [KEY_LEFT,KEY_RIGHT]:
			_action("tab"+str(posmod(tab+(1 if e.keycode==KEY_RIGHT else -1),5)))
	elif e is InputEventMouseMotion:
		var h := _hit(e.position)
		if h != hover:
			if melee_page and h.begins_with("blade/"):
				blade_cursor=host.blades.index_of(h.get_slice("/",1))
			hover = h
			queue_redraw()
	elif e is InputEventMouseButton:
		var id := _hit(e.position)
		if e.button_index == MOUSE_BUTTON_LEFT and not id.is_empty():
			used = true
			if e.pressed: _action(id)
	if used: get_viewport().set_input_as_handled()

func _action(id: String) -> void:
	if id in ["traits","traits_back"] and expanded and not news_visible:
		parts=false
		traits=not traits
		hits.clear()
		queue_redraw()
		return
	if id!="en":traits=false
	if news_visible:
		_news_action(id)
		return
	if not unlock_prompt.is_empty():
		if id == "unlock_cancel": _finish_unlock(false)
		elif id == "unlock_confirm": _finish_unlock(true)
		return
	if id == "open" or id == "close":
		toggle()
		return
	if not expanded: return
	if id == "guide":
		dragging = false
		guide = true
		_load_guide()
	elif guide and id == "lighting":
		dragging = false
		lighting_page = true
	elif guide and lighting_page and id == "guide_back":
		lighting_page = false
	elif guide and lighting_page and id.begins_with("lighting/"):
		_light_command(id.get_slice("/",1))
	elif id == "guide_back":
		dragging = false
		guide = false
	elif id == "en":
		_switch_language()
	elif guide:
		if id=="updates":
			previous_guide_y=guide_y/maxf(1.0,_guide_max())
			dragging=false
			news_visible=true
			hits.clear()
			hover=""
			_load_guide()
		elif id.begins_with("guide/"):
			var idx := int(id.get_slice("/",1))
			if idx >= 0 and idx < guide_sections.size(): _guide_scroll(guide_sections[idx].y)
	elif id in ["buy_formation","fit_formation","unfit_formation"] and parts and key=="f47" and ac.allowed(key) and not ac.locked(key):
		if (host.combat and not host.results) or ac.read_only or ac.issue!="":return
		ac.sync_native()
		if id=="buy_formation" and not ac.formation_owned():
			if int(ac.data.gold)<ac.FORMATION_PRICE:_notify(_t("金鹰不足，还需 %d 金鹰","Need %d more GE")%(ac.FORMATION_PRICE-int(ac.data.gold)))
			else:unlock_prompt={"formation":true}
		elif id!="buy_formation" and ac.fit_formation(id=="fit_formation"):
			_notify(_t("超控指挥数据链已装配","Datalink fitted") if ac.formation_fitted() else _t("超控指挥数据链已拆下","Datalink removed"))
		hits.clear()
		queue_redraw()
		return
	elif id=="buy_foil" and parts and key==ac.FOIL_MODEL and not ac.locked(key) and not ac.foil_unlocked():
		if int(ac.data.gold)<ac.FOIL_COST:_notify(_t("金鹰不足，还需 %d 金鹰","Need %d more GE")%(ac.FOIL_COST-int(ac.data.gold)))
		else:unlock_prompt={"foil":true}
	elif id=="buy_j20_blades" and parts and key=="j20" and not ac.locked(key) and not ac.j20_blades_unlocked():
		if int(ac.data.gold)<ac.J20_BLADES_COST:_notify(_t("金鹰不足，还需 %d 金鹰","Need %d more GE")%(ac.J20_BLADES_COST-int(ac.data.gold)))
		else:unlock_prompt={"j20_blades":key}
	elif id=="buy_cocoon" and parts and key in ac.COCOON_MODELS and not ac.locked(key) and not ac.cocoon_unlocked(key):
		if int(ac.data.gold)<ac.COCOON_COST:_notify(_t("金鹰不足，还需 %d 金鹰","Need %d more GE")%(ac.COCOON_COST-int(ac.data.gold)))
		else:unlock_prompt={"cocoon":key}
	elif id=="buy_speed" and parts and key=="j36" and not ac.locked(key) and not ac.speed_unlocked():
		if int(ac.data.gold)<ac.SPEED_COST:_notify(_t("金鹰不足，还需 %d 金鹰","Need %d more GE")%(ac.SPEED_COST-int(ac.data.gold)))
		else:unlock_prompt={"speed":true}
	elif id=="premium" and not parts:
		dragging=false
		unlock_prompt={"premium":true}
	elif id in ["armory","airframes","melee"]:
		armory = id=="armory"
		melee_page = id=="melee"
		if melee_page:blade_cursor=host.blades.index_of(host.blades.selected)
		gunfit=false
		parts = false
		dragging = false
		note = ""
	elif melee_page:
		if id.begins_with("blade/"):
			var code:=id.get_slice("/",1)
			if host.blades.choose(code):
				blade_cursor=host.blades.index_of(code)
				note=""
			else:_notify(_t("外观载入或保存失败，保留原选择。","Could not load or save this skin. Selection unchanged."))
	elif armory:
		if id.begins_with("nation/") and _weapon_tab()==0:
			_choose_nation(id.get_slice("/",1))
		elif ac.classified(weapon) and not (id.begins_with("gun/") or id.begins_with("weapon_tab/")): return
		elif id=="gunfit":
			gunfit=not gunfit
		elif weapon=="mk57" and id.begins_with("mk57/"):
			var part:=id.get_slice("/",1)
			var choice:=id.get_slice("/",2)
			if (gunfit or part=="ammo") and _mk57_ready():
				var code:=MK.active(ac)
				if (part=="bore" and choice==str(MK.bore(code))) or (part=="ammo" and choice==str(MK.kind(code))):return
				if MK.tune(ac,part,choice):note=""
				else:_notify(_t("无法保存 MK57 配置，保留原选择。","Could not save MK57 settings. Previous selection retained."))
		elif _weapon_tab()!=MISSILE_TAB and id.begins_with("carry/"):
			var step:=id.get_slice("/",1)
			if step not in ["-1","0","1","2"]:return
			if ac.set_carry(int(step)):note=""
			else:_notify(_t("携弹数量未能保存，已保留原配置。","Ammo load not saved. Previous setting kept."))
		elif gunfit and id.begins_with("upgrade/"):
			var how:=id.get_slice("/",1)
			if ac.gun_upgrade(weapon,id.get_slice("/",2),how):
				if how=="buy": _notify(_t("武器开槽并装配   −50 金鹰","Weapon slot fitted   −50 GE"))
			else:_notify(_t("请检查槽位、重复上限和余额。","Check slots, repeat limit and GE."))
		elif id.begins_with("weapon_tab/"):
			var branch := int(id.get_slice("/",1))
			if branch>=0 and branch<weapon_rows.size() and branch!=_weapon_tab() and not weapon_rows[branch].is_empty():
				_select_weapon(weapon_by_tab.get(branch,weapon_rows[branch][0]))
		elif id=="prereq":
			_select_weapon(ac.gun_defs[weapon].parent)
		elif id.begins_with("shell/") and _weapon_tab()!=MISSILE_TAB:
			if not host.ammunition.choose(id.get_slice("/",1)):
				_notify(_t("弹种保存失败，已保留上次选择","Save failed. Previous shell retained."))
			else:
				_notify(_t("已保存弹种，手持和全部背挂 120 mm 炮同步切换。","Saved for all 120 mm guns, including inner pylons."))
		elif id.begins_with("gun/"):
			_select_weapon(id.get_slice("/",1))
		elif id == "buy_gun" and ac.buy_gun(weapon):
			host.refresh_gates()
			_notify(_gun_name(weapon)+(_t("  已解锁，供其他机体使用。","  Unlocked for other TSFs.") if host.last_machine=="su30t4" else _t("  已解锁，可在机库选装。","  Unlocked. Equip in the hangar.")))
	elif id.begins_with("tab"):
		tab = int(id.right(1))
		_scroll_to(by_tab[tab])
		key = bands[tab][clampi(roundi(offset_y/180),0,bands[tab].size()-1)]
		parts = false
	elif id.begins_with("select/"):
		var pick := id.get_slice("/",1)
		if pick in bands[tab]: key = pick
	elif id == "buy":
		if ac.unlock(key):
			_sync_bmpt()
			host.refresh_gates()
			_notify(_label(key)+_t("   已解锁","   Unlocked"))
	elif id == "use":
		if host.select_aircraft(key): _notify(_t("已选择  ","Selected  ")+_label(key))
	elif id == "original" and not ac.locked(key):
		if host.original_paint.restore_factory(host,key):
			_notify(_label(key)+_t("  已恢复原作配色","  Original paint restored"))
		else:
			_notify(_t("涂装偏好未保存","Paint preference not saved"))
	elif id == "parts": parts = not parts
	elif id.contains("/"):
		var action := id.get_slice("/",0)
		var attr := id.get_slice("/",1)
		if ac.part(key,attr,action) and action == "buy":
			_notify(_t("已开槽并装配   −50 金鹰","Slot unlocked and fitted   −50 GE"))
	hover = ""
	hits.clear()
	queue_redraw()

func _txt(x: float, y: float, s: String, sz: int=18, c: Color=LIGHT, strong: bool=false, width: float=-1.0, align: int=HORIZONTAL_ALIGNMENT_LEFT) -> void:
	s = XT.shown(s,ac.data.en)
	var f: Font = bold if strong else font
	var fs := sz
	if width>0:
		while fs>12 and f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x > width: fs -= 1
	draw_string(f,Vector2(x,y),s,align,width,fs,c)

func _line(a: Vector2,b: Vector2,c: Color=LINE,w: float=1.0) -> void:
	draw_line(a,b,c,w,true)

func _box(r: Rect2, bg: Color, edge: Color=Color.TRANSPARENT) -> void:
	draw_rect(r,bg)
	if edge.a>0: draw_rect(r,edge,false,1.2)

func _button(id: String, r: Rect2, s: String, c: Color, on: bool=true, primary: bool=false) -> void:
	if on: hits[id] = r
	var hot := on and id==hover
	var fill := c.lightened(0.14) if hot else c
	if on and id=="use":
		fill=ACCENT.lightened(.14) if hot else ACCENT
	if on and not hot and id in ["premium","guide","close","en"] and not (id=="premium" and primary):
		_box(r,BASE if id!="en" else TILE,LINE)
		_txt(r.position.x+6,r.get_center().y+6,s,18,GOLD if id=="premium" else LIGHT,true,r.size.x-12,HORIZONTAL_ALIGNMENT_CENTER)
		return
	if not on: fill = LINE
	_box(r,fill if primary else TILE.lerp(fill,0.25 if hot else 0.05),fill if on else LINE)
	if id=="use" and on:FIELD.bars(self,r)
	_txt(r.position.x+6,r.get_center().y+6,s,18,INK if primary and on else (c if on else MUTED),true,r.size.x-12,HORIZONTAL_ALIGNMENT_CENTER)

func _coin(x: float,y: float,gold: bool,r: float=12.0) -> void:
	var c := GOLD if gold else SILVER
	if not expanded: c=Color("ffcf57") if gold else Color("d5e5ee")
	var p := Vector2(x,y)
	draw_circle(p,r,c,true,-1,true)
	draw_arc(p,r-2,0,TAU,32,c.darkened(0.38),1.0,true)
	var shape := [Vector2(-.79,-.25),Vector2(-.19,-.12),Vector2(0,-.43),Vector2(.19,-.12),Vector2(.79,-.25),Vector2(.52,.12),Vector2(.19,.2),Vector2(0,.65),Vector2(-.19,.2),Vector2(-.52,.12)] if gold else [Vector2(-.53,-.55),Vector2(-.18,-.34),Vector2(0,-.48),Vector2(.18,-.34),Vector2(.53,-.55),Vector2(.48,.24),Vector2(0,.62),Vector2(-.48,.24)]
	var pts := PackedVector2Array()
	for v in shape: pts.append(p + v*r)
	draw_colored_polygon(pts,INK if expanded else Color("0a121a"))
	if not gold:
		for i in [-1,1]: draw_circle(p+Vector2(i*.22,-.02)*r,r*.09,c)

var _chip_bottom:=0.0

## Where the closed chip ends in the top right, so the game's own boxes can sit under it; 0 while it isn't there.
func chip_bottom()->float:
	return _chip_bottom if is_visible_in_tree() and host.visible else 0.0

## The closed chip off the screen while something else has it (F8 still opens the board); hits: hidden, it must not take clicks.
func put_away(away: bool)->void:
	var show_it:=expanded or not away
	if visible==show_it: return
	visible=show_it
	if not show_it: hits.clear()

func _draw() -> void:
	hits.clear()
	_chip_bottom = 0.0
	if not host or (host.combat and not host.results): return
	var v := get_viewport_rect().size
	if v.x<10 or v.y<10: return
	zoom = minf(v.x/W,v.y/H)
	origin = (v-Vector2(W,H)*zoom)*.5
	if not expanded:
		zoom = clampf(zoom,.72,1.5)
		origin = Vector2(v.x-318*zoom,46*zoom)
		if host.in_hangar(): origin = Vector2(v.x*.5-148*zoom,84*zoom)
		else: _chip_bottom = origin.y+(88 if recent or note!="" or ac.issue!="" else 43)*zoom
		draw_set_transform(origin,0,Vector2.ONE*zoom)
		var b := Rect2(0,0,296,43)
		hits.open = b
		_box(b,Color("152d3bf5") if hover!="open" else Color("1b303f").lightened(.1),Color("62d5e8"))
		_txt(13,28,_t("研发  F8","R&D  F8"),17,Color("62d5e8"),true)
		_coin(111,22,false,10)
		_txt(128,28,ac.balance_text(),17,Color("d5e5ee"),true,70)
		_coin(211,22,true,10)
		_txt(228,28,str(int(ac.data.gold)),17,Color("ffcf57"),true,61)
		if recent or note!="" or ac.issue!="":
			_box(Rect2(0,46,296,42),Color("101e29"),Color("334d5c"))
			_txt(6,73,_message() if ac.issue!="" or note!="" else _gains(),16,Color("ffb65c"),true,284,HORIZONTAL_ALIGNMENT_CENTER)
		return
	draw_rect(Rect2(Vector2.ZERO,v),INK)
	draw_set_transform(origin,0,Vector2.ONE*zoom)
	if news_visible:
		_draw_news()
		return
	if guide:
		if lighting_page: _light_draw()
		else: _guide_page()
	elif melee_page:
		_draw_melee()
	elif armory:
		_draw_armory()
	elif traits:
		_trait_sheet()
	elif parts:
		_box(Rect2(30,168,1024,622),BASE,LINE)
		_equipment()
	else: _tree()
	_box(Rect2(0,0,W,79),BASE)
	FIELD.heading(self)
	_box(Rect2(30,18,109,43),ACCENT)
	_txt(42,50,"NDIV",29,INK,true)
	if parts or guide:
		_txt(159,49,(_t("光影设置","SHADER") if lighting_page else _t("游玩须知","PLAYER GUIDE")) if guide else _t("战术机研发","TSF RESEARCH"),26,LIGHT,true,248)
		_txt(425,47,"XINBA",16,MUTED,true)
	else:
		var titles:=[_t("战术机研发","TSF research"),_t("远程武器","Ranged"),_t("近战武器","Melee")]
		for page in 3:
			var active_tab:=page==(2 if melee_page else (1 if armory else 0))
			var rect:=Rect2(153+page*151,15,146,50)
			var token:String=["airframes","armory","melee"][page]
			if not active_tab:hits[token]=rect
			_box(rect,TILE if active_tab or hover==token else BASE)
			_txt(rect.position.x+5,47,titles[page],20,ACCENT if active_tab else LIGHT,true,136,HORIZONTAL_ALIGNMENT_CENTER)
			if active_tab:draw_rect(Rect2(rect.position.x,62,146,3),ACCENT)
		var title:=_t("高级账号","Premium") if ac.remaining()==0 else _t("高级 %d","Pro %d")%ac.remaining()
		_button("premium",Rect2(611,18,107,43),title,GOLD,true,ac.remaining()>0)
	if guide:
		if not lighting_page:
			_button("lighting",Rect2(493,18,122,43),_t("光影设置","Shader"),ACCENT)
		_button("guide_back",Rect2(626,18,190,43),_t("←  游玩须知","←  Guide") if lighting_page else _t("←  返回","←  Back"),ACCENT)
	else:
		_button("guide",Rect2(724,18,96,43),_t("须知 · 光影","Guide · FX"),ACCENT)
	_coin(846,39,false,14)
	_txt(867,46,ac.balance_text()+_t("  银狮","  SL"),20,SILVER,true,122)
	_coin(1010,39,true,14)
	_txt(1031,46,str(int(ac.data.gold))+_t("  金鹰","  GE"),20,GOLD,true,96)
	_button("en",Rect2(1133,18,88,43),_t(XT.language(),"中文"),ACCENT,true,true)
	_button("close",Rect2(1231,18,86,43),_t("关闭  ×","Close  ×"),LIGHT)
	_box(Rect2(1331,16,145,47),FIELD.BADGE,GREEN)
	_box(Rect2(1331,16,47,47),GREEN)
	_txt(1334,45,"MOD",16,INK,true,41,HORIZONTAL_ALIGNMENT_CENTER)
	_txt(1380,48,MOD_VERSION,24,GREEN,true,94,HORIZONTAL_ALIGNMENT_CENTER)
	if guide: return
	if melee_page:
		if not unlock_prompt.is_empty():_draw_unlock_prompt()
		return
	if armory:
		_box(Rect2(30,808,1440,51),BASE,LINE)
		var info := _t("← →  切换分支      ↑ ↓  选择武器      沿箭头顺序花费银狮解锁，无需先研发机体。","← →  Change branch      ↑ ↓  Select weapon      Follow the arrows to unlock with SL. No TSF required.")
		if _weapon_tab()==0:
			info = _t("← →  切换分支      Q / E  切换国家      ↑ ↓  选择武器      左侧显示基础值，右侧计入升级和派系加成。","← →  Branch     Q / E  Nation     ↑ ↓  Weapon     Base stats on left. Upgrades and affinity on right.")
		var cost_left := 0
		for id in ac.gun_defs:
			if ac.gun_locked(id): cost_left += int(ac.gun_defs[id].price)
		_txt(49,841,_message() if note!="" or ac.issue!="" else info,18,AMBER if note!="" or ac.issue!="" else MUTED,false,975)
		_txt(1030,841,_t("未购总价  %d SL","Remaining  %d SL")%cost_left,16,MUTED,true,209,HORIZONTAL_ALIGNMENT_RIGHT)
		_txt(1270,841, _t("已拥有  ","Owned  ")+str(ac.gun_count())+" / "+str(ac.gun_defs.size()),17,GREEN,true,173,HORIZONTAL_ALIGNMENT_RIGHT)
		if not unlock_prompt.is_empty(): _draw_unlock_prompt()
		return
	for i in 5:
		var pos := Rect2(30+i*207,98,196,52)
		var id := "tab"+str(i)
		hits[id] = pos
		_box(pos,TILE.lightened(.08) if hover==id or tab==i else BASE)
		var owned := 0
		var total := 0
		for a in bands[i]:
			if ac.allowed(a):
				total += 1
				if not ac.locked(a): owned += 1
		if legacy_tsf:
			_txt(pos.position.x+14,131,CODES[i],16,ACCENT if tab==i else MUTED,true)
			_txt(pos.position.x+57,132,_t(["中国","美国","日本","苏系","联合研发"][i],["China","USA","Japan","Soviet","Joint"][i]),20,LIGHT,true)
		else: _txt(pos.position.x+12,132,_t(SHORT_ZH[i],SHORT_EN[i]),20,ACCENT if tab==i else LIGHT,true,137 if i==2 else 123)
		_txt(pos.position.x+139,131,"%d/%d"%[owned,total],16,MUTED,true,46,HORIZONTAL_ALIGNMENT_RIGHT)
		if tab==i: draw_rect(Rect2(pos.position.x,147,196,3),ACCENT)
	_details()
	FIELD.corners(self,Rect2(30,168,1024,622),MUTED,10)
	_box(Rect2(30,808,1440,51),BASE,LINE)
	_txt(49,841,_message(),17,AMBER if ac.issue!="" or note!="" else MUTED,false,960)
	if ac.data.last.is_empty():FIELD.barcode(self)
	if not ac.data.last.is_empty(): _txt(1035,841,_t("上次结算  ","Last sortie   ")+_gains(),17,GREEN,true,415,HORIZONTAL_ALIGNMENT_RIGHT)
	if not unlock_prompt.is_empty(): _draw_unlock_prompt()

func _message() -> String:
	if ac.read_only:return _t("校验模式下研发账户只读，未导入旧存档。","Validation mode. Research is read-only. No legacy import.")
	if ac.issue!="": return _t("原版账户保存失败，请检查账户文件及备份。","Account save failed. Check the account file and backup.")
	if note!="": return note
	return _t("银狮   士兵 0.2  ·  战车 1  ·  要击 2  ·  突击 5       金鹰   要塞 1  ·  光线 1  ·  重光线 5","SL   Soldier 0.2 / Tank 1 / Grappler 2 / Destroyer 5     GE   Fort 1 / Laser 1 / Heavy Laser 5")

func _gains() -> String:
	return "+%s %s     +%d %s" % [ac.silver_text(ac.data.last.silver,ac.data.last.get("silverTenths",0)),_t("银狮","SL"),ac.data.last.gold,_t("金鹰","GE")]

func _guide_max() -> float:
	return maxf(0.0,guide_height-GUIDE_WINDOW.size.y)

func _guide_scroll(next: float) -> void:
	guide_y = clampf(next,0.0,_guide_max())
	queue_redraw()

func _guide_handle() -> Rect2:
	var h := GUIDE_TRACK.size.y
	var thumb := maxf(38,h*h/maxf(guide_height,h))
	return Rect2(GUIDE_TRACK.position.x+9,GUIDE_TRACK.position.y+guide_y/maxf(1.0,_guide_max())*(h-thumb),10,thumb)

func _guide_input(e: InputEvent) -> void:
	if _guide_max() <= 0: return
	if e is InputEventKey and e.pressed:
		match e.keycode:
			KEY_HOME: _guide_scroll(0)
			KEY_END: _guide_scroll(_guide_max())
			KEY_UP: _guide_scroll(guide_y-GUIDE_LINE)
			KEY_DOWN: _guide_scroll(guide_y+GUIDE_LINE)
			KEY_PAGEUP: _guide_scroll(guide_y-GUIDE_WINDOW.size.y+60)
			KEY_PAGEDOWN: _guide_scroll(guide_y+GUIDE_WINDOW.size.y-60)
	elif e is InputEventMouseButton:
		var coord := (Vector2(e.position)-origin)/zoom
		if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var step := -GUIDE_LINE if e.button_index==MOUSE_BUTTON_WHEEL_UP else GUIDE_LINE
			_guide_scroll(guide_y+3*step*e.factor)
		if e.button_index==MOUSE_BUTTON_LEFT:
			if not e.pressed:
				dragging = false
				queue_redraw()
			elif GUIDE_TRACK.has_point(coord):
				dragging = true
				var thumb := _guide_handle()
				grip = coord.y-thumb.position.y if thumb.has_point(coord) else thumb.size.y/2
				_guide_scroll((coord.y-grip-GUIDE_TRACK.position.y)*_guide_max()/(GUIDE_TRACK.size.y-thumb.size.y))
	elif dragging and e is InputEventMouseMotion:
		var y: float = (e.position.y-origin.y)/zoom-grip-GUIDE_TRACK.position.y
		_guide_scroll(y*_guide_max()/(GUIDE_TRACK.size.y-_guide_handle().size.y))

func _guide_page() -> void:
	_box(Rect2(30,98,319,692),BASE,LINE)
	FIELD.corners(self,Rect2(30,98,319,692),MUTED,10.)
	_box(Rect2(367,98,1103,692),BASE,LINE)
	FIELD.corners(self,Rect2(367,98,1103,692),MUTED,10.)
	_txt(53,144,_t("目录","Contents"),24,LIGHT,true,126)
	if not news_visible:
		_button("updates",Rect2(185,112,146,41),_t("更新公告","Patch notes"),ACCENT)
	_txt(53,182,_t("阅读进度","Read"),17,MUTED)
	var progress := clampf(guide_y/maxf(1.0,_guide_max()),0,1)
	_txt(232,182,"%d%%" % roundi(progress*100),17,ACCENT,true,97,HORIZONTAL_ALIGNMENT_RIGHT)
	_box(Rect2(51,193,278,3),LINE)
	_box(Rect2(51,193,278*progress,3),ACCENT)
	var current := 0
	for i in guide_sections.size():
		if guide_sections[i].y <= guide_y+16: current = i
	if guide_y > 0 and is_equal_approx(guide_y,_guide_max()): current = guide_sections.size()-1
	# Keep the last section above the keyboard hints in both languages.
	var section_step := mini(70,floori(466.0/maxi(1,guide_sections.size())))
	var section_h := mini(57,section_step-8)
	for i in guide_sections.size():
		var section: Dictionary = guide_sections[i]
		var id := "guide/"+str(i)
		var r := Rect2(47,213+i*section_step,285,section_h)
		hits[id] = r
		_box(r,TILE.lightened(.06) if hover==id else (TILE if current==i else INK))
		if i==current: draw_rect(Rect2(r.position,Vector2(4,section_h)),ACCENT)
		if i==current: FIELD.corners(self,r,ACCENT,7.)
		_txt(61,r.get_center().y+6,"%02d" % (i+1),16,ACCENT if current==i else MUTED,true)
		_txt(102,r.get_center().y+6,section.text,18,LIGHT,current==i,217)
	_txt(53,703,_t("滚轮   ·   上下方向键","Wheel   /   Up and Down"),16,MUTED)
	_txt(53,743,_t("翻页   Page Up / Page Down","Page Up   /   Page Down"),16,MUTED)
	for line in guide_lines:
		var y: float = GUIDE_WINDOW.position.y + line.y - guide_y
		if y < GUIDE_WINDOW.position.y-31 or y + GUIDE_LINE > GUIDE_WINDOW.end.y: continue
		var title: bool = line.heading
		_txt(400,y+24,line.text,24 if title else 20,ACCENT if title else LIGHT,title,GUIDE_WINDOW.size.x-28)
	_box(Rect2(385,151,1037,50),BASE)
	_box(Rect2(385,767,1037,22),BASE)
	_txt(399,139,guide_title,24,AMBER if news_visible else LIGHT,true,1015)
	_txt(399,171,guide_meta,18,LIGHT if news_visible else MUTED,false,1015)
	_line(Vector2(399,188),Vector2(1446,188))
	if _guide_max()>0:
		_box(Rect2(1437,201,6,566),INK)
		_box(_guide_handle(),ACCENT if dragging else MUTED)
	if news_visible: return
	_box(Rect2(30,808,1440,51),BASE,LINE)
	_txt(53,841,_t("Esc  返回     /     F8  关闭研发","Esc  Back     /     F8  Close research"),17,LIGHT,true)
	if ac.issue!="": _txt(528,841,_message(),16,AMBER,false,740)
	_txt(1275,841,"%d%%" % roundi(100.0*guide_y/maxf(1.0,_guide_max())),17,ACCENT,true,167,HORIZONTAL_ALIGNMENT_RIGHT)

func _position(i: int) -> Rect2:
	var xy: Array = MAP[tab][i]
	return Rect2(53+330*xy[0],239+180*xy[1]-offset_y,293,162)

func _max_scroll() -> float:
	var rows := 0
	for pt in MAP[tab]: rows = maxi(rows,pt[1]+1)
	return maxf(0,rows*180.0-565.0)

func _track() -> Rect2:
	return Rect2(1022,237,26,538)

func _handle() -> Rect2:
	var track := _track()
	var h := 538*557/(557+_max_scroll())
	return Rect2(1030,237+offset_y/maxf(1,_max_scroll())*(538-h),10,h)

func _scroll_to(y: float) -> void:
	offset_y = clampf(y,0,_max_scroll())
	by_tab[tab] = offset_y
	queue_redraw()

func _route(points: Array, col: Color) -> void:
	for j in range(1,points.size()): _line(points[j-1],points[j],col,2.0)
	var dir: Vector2 = (points[-1]-points[-2]).normalized()
	var p: Vector2 = points[-1]
	var side := Vector2(-dir.y,dir.x)*5
	draw_colored_polygon(PackedVector2Array([p,p-dir*9+side,p-dir*9-side]),col)

# The last slot is reserved for the original BMPT prerequisite check.
func _sync_bmpt() -> void:
	var ids: Array = bands[4]
	var shown: bool = ac.allowed("bmpt")
	if shown == ids.has("bmpt"): return
	if shown:
		ids.append("bmpt")
		MAP[4].append([2,1])
	else:
		ids.erase("bmpt")
		MAP[4].pop_back()
		hits.erase("select/bmpt")
		if key=="bmpt":
			key=ids[0]
			parts=false

func _bmpt_info() -> void:
	_txt(548,616,_t("特殊机体","SPECIAL VEHICLE"),20,ACCENT,true,467)
	_txt(548,646,_t("已解锁全部 48 架前置机体","All 48 prerequisites unlocked"),17,LIGHT,true,467)
	_txt(548,676,_t("等效耐久 ×5，飞行性能为标准值。","5× effective durability. Standard flight performance."),16,MUTED,false,467)
	_txt(548,702,_t("双 36 mm 机炮，左右各两枚 AIM-54CPP。","Two 36 mm cannons. Two AIM-54CPPs per side."),16,MUTED,false,467)
	_txt(548,728,_t("导弹使用原版肩架发射键，开盖 0.5 秒。","Stock rack action · 0.5 s to open."),16,MUTED,false,467)

func _tree() -> void:
	_box(Rect2(30,168,1024,622),BASE,LINE)
	_paper.tree(self)
	var ids: Array = bands[tab]
	for i in ids.size():
		var k: String = ids[i]
		for p in ac.prerequisites(k):
			if not p in ids or ac.classified(p) or ac.classified(k): continue
			var a := _position(ids.find(p)).get_center()
			var b := _position(i).get_center()
			var c := ACCENT if not ac.locked(p) else LINE.lightened(.16)
			if k=="jf17" and p=="j10":b.x-=60
			if k=="f15actv" and p=="f15e":
				var lane := (a.x+b.x)*0.5
				_route([a+Vector2(146.5,0),Vector2(lane,a.y),Vector2(lane,b.y),b-Vector2(146.5,0)],c)
			elif a.x==b.x:
				if b.y-a.y>180 and k!="jf17": continue
				_route([a+Vector2(0,81),b-Vector2(0,81)],c)
			else:
				var elbow := a.y+90.0
				_route([a+Vector2(0,81),Vector2(a.x,elbow),Vector2(b.x,elbow),b-Vector2(0,81)],c)
	for i in ids.size():
		var k: String = ids[i]
		var r := _position(i)
		if r.end.y<227 or r.position.y>787: continue
		var item: Array = ac.entries[k]
		var hot := hover=="select/"+k
		var ready: bool = ac.allowed(k)
		var owned: bool = not ac.locked(k)
		var reachable: bool = ac.rank_ok(k) and ac.missing_parent(k)==""
		var c := GREEN if owned else (AMBER if reachable else MUTED)
		if not ready: c = MUTED
		var x := r.position.x
		var y := r.position.y
		var bg := TILE if ready else BASE
		if key==k: bg = FIELD.SELECTED
		hits["select/"+k]=r.intersection(Rect2(42,228,973,558))
		_box(r,bg.lightened(.08) if hot else bg,ACCENT if key==k or hot else LINE)
		draw_rect(Rect2(x,y,4,162),c)
		FIELD.machine(self,r,key==k,ac.slots(k) if owned else -1,key==k and bold.get_string_size(XT.shown(_label(k),ac.data.en),HORIZONTAL_ALIGNMENT_LEFT,-1,22).x>108)
		if not ready:
			for j in range(0,289,12):draw_rect(Rect2(x+j,y,6,2),MUTED)
		if ac.classified(k):
			_box(r,FIELD.MASK,ACCENT if hot or key==k else LINE)
			_txt(x,y+77,"？？？",28,FIELD.MUTED,true,r.size.x,HORIZONTAL_ALIGNMENT_CENTER)
			continue
		var portrait := _picture(k,false)
		if portrait:
			draw_texture_rect(portrait,Rect2(x+10,y+6,129,150),false,Color.WHITE if owned or reachable or hot else Color(.83,.84,.79))
		else: _txt(x+12,y+80,"—",34,MUTED,true,93,HORIZONTAL_ALIGNMENT_CENTER)
		_txt(x+148,y+37,_label(k),22,LIGHT,true,135)
		_txt(x+148,y+68,_name_of(k),16,MUTED,false,135)
		var count: int = ac.fleet.balance.roster[k].perks.size()
		var extra := _t("   ·   词条 × %d","   ·   %d trait" if count==1 else "   ·   %d traits")%count if count else ""
		_txt(x+148,y+99,_role(k)+extra,14,ACCENT if count else MUTED,false,135)
		if owned: _txt(x+148,y+138,_t("已解锁","Owned"),16,c,true,71)
		elif ready:
			_coin(x+157,y+132,ac.joint_keys.has(k),9)
			_txt(x+170,y+138,str(int(item[4])),17,GOLD if ac.joint_keys.has(k) else c,true,51)
		else: _txt(x+148,y+138,_t("暂缺","Planned"),16,c,true)
		var badge := _t("待解锁","Locked")
		if not ready: badge=_t("跳过","Skip")
		elif owned: badge = _t("当前机体","In use") if host.last_machine==k else "%d / 12" % ac.slots(k)
		elif not ac.rank_ok(k): badge=_t("需中尉","1st Lt.")
		elif reachable: badge=_t("可研发","Ready")
		_txt(x+222,y+138,badge,14,c,true,60,HORIZONTAL_ALIGNMENT_RIGHT)
	if tab==4 and legacy_tsf:
		_line(Vector2(52,415),Vector2(1028,415))
		_txt(55,470,_t("联合研发","JOINT RESEARCH"),27,LIGHT,true)
		_txt(55,515,_t("经国、幼狮、阵风可以任意顺序购买。","F-CK-1, Lavi and Rafale can be purchased in any order."),20,MUTED)
		_txt(55,555,_t("不影响中、美、日、苏四条路线的研发进度。","These aircraft do not change progress on any national branch."),18,MUTED)
	elif tab==4 and ids.has("bmpt"):
		_bmpt_info()
	elif tab==4:
		_line(Vector2(52,585),Vector2(1028,585))
		_txt(55,630,_t(NAMES[4],EN[4]),27,LIGHT,true,962)
		_txt(55,675,_t("经国、幼狮、阵风、台风和 M78 可以任意顺序购买。","Buy F-CK-1, Lavi, Rafale, EF-2000 and M78 in any order."),20,MUTED)
		_txt(55,715,_t("全线不限军衔。经国、幼狮各 300 金鹰，其他机体各 600 金鹰，已含词条。","No rank gate. F-CK-1 and Lavi cost 300 GE each. Others cost 600 GE, traits included."),18,GOLD)
		_txt(55,750,_t("解锁原有 48 架前置机体后，BMPT 才会出现。无需购买 M78。","BMPT requires the original 48 TSFs. M78 is optional."),18,MUTED)
	# Clip artwork at the scroll boundary before painting the fixed header and footer.
	_box(Rect2(25,-1600,1035,1768),INK)
	_box(Rect2(25,790,1035,1700),INK)
	_box(Rect2(30,168,1024,60),BASE,LINE)
	_line(Vector2(30,790),Vector2(1054,790))
	if _max_scroll()>0:
		_box(Rect2(1032,237,6,538),INK)
		_box(_handle(),ACCENT if dragging else MUTED)
		_txt(53,206,_t("主线","Main line"),19,LIGHT,true,116)
		_txt(173,205,_t("向下滚动  ↓","Scroll down  ↓"),16,ACCENT,false,202)
		_txt(383,206,_t("支线","Branches"),19,LIGHT,true,150)
		if legacy_tsf: _txt(628,205,_t("按箭头解锁，虚线机型可跳过","Follow the arrows. Skip dashed cards."),16,MUTED,false,375,HORIZONTAL_ALIGNMENT_RIGHT)
		if not legacy_tsf: _txt(540,206,_t(NAMES[tab],EN[tab]),20,ACCENT,true,484,HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		if tab==4 and ids.has("bmpt"):
			_txt(53,206,_t("经国、幼狮 300 金鹰  ·  其余 600 金鹰","F-CK-1 and Lavi 300 GE  ·  Others 600 GE"),18,GOLD,true,480)
		else: _txt(53,206,_t("独立购买，无路线前置要求","Independent purchases. No prerequisites."),18,MUTED,false,480)
		if not legacy_tsf: _txt(540,206,_t(NAMES[tab],EN[tab]),20,ACCENT,true,484,HORIZONTAL_ALIGNMENT_RIGHT)

func _equipment() -> void:
	_txt(52,211,_t("插件装配","MODIFICATIONS"),24,LIGHT,true,204)
	_txt(260,209,_t("每件 +5%    /    每项最多 4 件（+20%）    /    仅限本机","+5% per module    /    Max 4 per stat (+20%)    /    This TSF only"),17,MUTED,false,618)
	_txt(884,209,_t("已购槽位  ","Slots paid  ")+str(int(ac.data.air_slots.get(key,0)))+"/12",16,ACCENT,true,145,HORIZONTAL_ALIGNMENT_RIGHT)
	_txt(54,270,_t("已安装","Equipped")+"    %d / 12" % ac.slots(key),18,GREEN,true)
	var idx := 0
	var cols := [ACCENT,AMBER,GREEN,FIELD.STEEL]
	for n in 4:
		var attr: String = ac.ATTR[n]
		for i in ac.level(key,attr):
			var slot := Rect2(249+idx*65,243,61,39)
			_box(slot,cols[n].darkened(.72),cols[n])
			_txt(slot.position.x,269,_t(ZH_PART[n].left(2),["Fuel","Speed","Turn","Armor"][n]),15,cols[n],true,61,HORIZONTAL_ALIGNMENT_CENTER)
			idx += 1
	for i in range(idx,12):
		_box(Rect2(249+i*65,243,61,39),INK,LINE)
		_txt(249+i*65,269,"+" if i<int(ac.data.air_slots.get(key,0)) else "·",18,ACCENT if i<int(ac.data.air_slots.get(key,0)) else MUTED,true,61,HORIZONTAL_ALIGNMENT_CENTER)
	for n in 4:
		var attr: String = ac.ATTR[n]
		var free:int=int(ac.data.air_slots.get(key,0))-ac.slots(key)
		var fitted: int = ac.level(key,attr)
		var y := 303+n*105
		var c: Color = cols[n]
		_box(Rect2(51,y,980,92),TILE,LINE)
		draw_rect(Rect2(51,y,4,92),c)
		_txt(72,y+36,_t(ZH_PART[n],EN_PART[n]),21,LIGHT,true,164)
		_txt(237,y+36,"+%d%%" % (5*fitted),21,c,true)
		_txt(72,y+68,_t(BLURB[n],BLURB_EN[n]),15,MUTED,false,322)
		for i in 4:
			_box(Rect2(411+i*38,y+20,32,13),c if i<fitted else INK,c if i<fitted else LINE)
		_txt(411,y+65,_t("已装  ","Fitted   ")+str(fitted)+"/4",16,MUTED)
		_button("remove/"+attr,Rect2(584,y+21,63,49),"−",LIGHT,fitted>0)
		_button("equip/"+attr,Rect2(658,y+21,63,49),"+",LIGHT,free>0 and fitted<4)
		var label := _t("用 + 装配空槽","Use + for free slot") if free>0 else _t("开槽    50 金鹰","New slot    50 GE")
		_button("buy/"+attr,Rect2(750,y+21,258,49),label,GOLD,free==0 and fitted<4 and ac.slots(key)<12 and ac.data.gold>=ac.COST,true)
	if key=="f47":
		var owns:bool=ac.formation_owned()
		var on:bool=ac.formation_fitted()
		var tone:Color=GREEN if on else (ACCENT if owns else GOLD)
		_box(Rect2(51,720,980,59),INK,tone)
		_box(Rect2(65,732,64,34),TILE,tone)
		_txt(66,756,_t("编队","Wing"),18,tone,true,62,HORIZONTAL_ALIGNMENT_CENTER)
		_txt(143,756,_t("超控指挥数据链","Command Override Link"),20,LIGHT,true,190)
		_txt(348,744,_t("本队 AI +1 级，剑圣强化至上限。","Wing AI +1 class. Kensei reach peak skill."),16,LIGHT,true,428)
		_txt(348,766,_t("每名真人队友使命令点恢复 +33.3%，最多 +100%。","CP regen +33.3% per human teammate, max +100%."),15,MUTED,false,428)
		var writable:bool=ac.issue=="" and not ac.read_only and not ac.locked(key)
		if not owns:_button("buy_formation",Rect2(793,729,218,41),_t("解锁   200 金鹰","Unlock   200 GE"),GOLD,writable,true)
		elif on:_button("unfit_formation",Rect2(793,729,218,41),_t("已装配    /    拆下","Fitted    /    Remove"),GREEN,writable)
		else:_button("fit_formation",Rect2(793,729,218,41),_t("免费装配","Fit for free"),ACCENT,writable,true)
		return
	if key==ac.FOIL_MODEL:
		var paid:bool=ac.foil_unlocked()
		var tone:Color=GREEN if paid else GOLD
		_box(Rect2(51,721,980,57),INK,tone)
		_txt(68,756,_t("特殊升级   /   箔条扩容","Special   /   Chaff"),18,tone,true,235)
		_txt(310,744,_t("每次出击 5 发箔条，发射间隔 1 秒。","5 chaff loads per sortie. 1 s cooldown."),16,LIGHT,true,465)
		_txt(310,766,_t("默认 Y 键。战场补给不恢复，不占普通槽。","Default Y. No field refills. Uses no regular slot."),15,MUTED,false,465)
		if paid:_txt(788,756,_t("已永久解锁","Unlocked"),19,GREEN,true,224,HORIZONTAL_ALIGNMENT_CENTER)
		else:_button("buy_foil",Rect2(791,729,224,41),_t("解锁   200 金鹰","Unlock   200 GE"),GOLD,ac.issue=="" and not ac.read_only)
		return
	if key=="j20":
		var paid:bool=ac.j20_blades_unlocked()
		var tone:Color=GREEN if paid else GOLD
		_box(Rect2(51,721,980,57),INK,tone)
		_txt(68,745,_t("特殊升级   /   四刀联动","Four-Blade Link"),18,tone,true,230)
		_txt(68,766,_t("单机与联机   ·   不占普通槽","Solo & co-op   ·   No slot"),15,MUTED,false,230)
		_txt(307,744,_t("双刀仅判定 +20%   四刀 NOE +20%    Q+D / E+A +25% / +40%","Twin hit reach +20%   Four +20%    Q+D / E+A +25% / +40%"),15,LIGHT,true,473)
		_txt(307,766,_t("Alt 冲刺和双刀特殊动作联动背刀，伤害与速度不变。","Back blades join Alt dashes and special twin-blade moves."),15,MUTED,false,473)
		if paid:_txt(788,756,_t("已永久解锁","Unlocked"),19,GREEN,true,224,HORIZONTAL_ALIGNMENT_CENTER)
		else:_button("buy_j20_blades",Rect2(791,729,224,41),_t("解锁   %d 金鹰","Unlock   %d GE")%ac.J20_BLADES_COST,GOLD,ac.allowed(key) and not ac.locked(key) and ac.issue=="" and not ac.read_only)
		return
	if key in ac.COCOON_MODELS:
		var paid:bool=ac.cocoon_unlocked(key)
		var tone:Color=GREEN if paid else GOLD
		_box(Rect2(51,721,980,57),INK,tone)
		_txt(68,756,_t("特殊升级   /   茧系统","Special   /   Cocoon"),18,tone,true,235)
		_txt(310,744,_t("依次击杀 100、200、300 充能，之后每 300 杀一次。","100, then 200, then every 300 personal kills."),16,LIGHT,true,465)
		_txt(310,766,_t("待命不累计，自动闪避或挡住一次攻击后重新计数。","No stacking. A dodge or block resets progress."),15,MUTED,false,465)
		if paid:_txt(788,756,_t("已永久解锁","Unlocked"),19,GREEN,true,224,HORIZONTAL_ALIGNMENT_CENTER)
		else:_button("buy_cocoon",Rect2(791,729,224,41),_t("解锁   200 金鹰","Unlock   200 GE"),GOLD,ac.issue=="" and not ac.read_only)
		return
	if key=="j36":
		var paid:bool=ac.speed_unlocked()
		var tone:Color=GREEN if paid else GOLD
		_box(Rect2(51,721,980,57),INK,tone)
		_txt(68,756,_t("特殊升级   /   高速增伤","Special   /   Speed damage"),18,tone,true,235)
		_txt(310,744,_t("超过 700 km/h 后，每快满 10 km/h，全武器伤害 +1%。","Above 700 km/h, +1% damage per full 10 km/h."),16,LIGHT,true,465)
		_txt(310,766,_t("永久生效，不可拆卸，不占普通槽位。","Permanent, non-removable. No normal slot required."),15,MUTED,false,465)
		if paid:_txt(788,756,_t("已永久解锁","Unlocked"),19,GREEN,true,224,HORIZONTAL_ALIGNMENT_CENTER)
		else:_button("buy_speed",Rect2(791,729,224,41),_t("解锁   200 金鹰","Unlock   200 GE"),GOLD,ac.issue=="" and not ac.read_only)
		return
	_box(Rect2(51,725,318,49),INK,LINE)
	_txt(66,756,_t("特殊槽位","Special slot"),17,LIGHT,true,111)
	_line(Vector2(183,737),Vector2(183,762))
	_txt(190,756,_t("无特殊升级","No special upgrade"),16,MUTED,false,170,HORIZONTAL_ALIGNMENT_CENTER)
	_txt(390,756,_t("开槽自动装配。拆下后空槽可免费换装其他项目，下次出击生效。","Unlock a slot to fit a module. Refit for free. Applies on your next sortie."),17,MUTED,false,640)

# Prices come from the same research data as the buy action. Leave the live
# performance comparison and the purchase controls in the right column.
func _trait_sheet() -> void:
	var balance: Dictionary = ac.fleet.balance
	var meta: Dictionary = balance.roster[key]
	var list: Array = meta.perks
	if ac.classified(key) or list.is_empty():
		_tree()
		return
	var total := int(ac.entries[key][4])
	_box(Rect2(30,168,1024,622),BASE,LINE)
	_txt(53,206,_label(key)+"    "+_t("机体词条","Airframe traits")+"   × "+str(list.size()),22,LIGHT,true,510)
	_button("traits_back",Rect2(819,180,212,43),_t("←  返回科技树","←  Back to tree"),ACCENT)
	var issued:bool=key in ac.fleet.starters
	var joint:bool=ac.joint_keys.has(key)
	var cost:=_t("机体总价   %d 银狮","TSF total   %d SL")%total
	if issued:
		cost=_t("初始免费 · 词条免收","Starter · No charge")
	elif joint:
		cost=_t("%d 金鹰 · 词条免收","%d GE · No extra fees")%total
	_txt(566,205,cost,18,GOLD if joint else AMBER,true,231,HORIZONTAL_ALIGNMENT_RIGHT)
	var g: Dictionary = balance.generations[meta.rules]
	var stats := PackedStringArray()
	if g.has("leg_hp"):
		var p: Dictionary = host.profile(key)
		var armor := float(p.get("armor",g.armor))/maxf(.001,float(g.armor))
		stats.append(_t("单腿耐久 %.1f","Leg HP %.1f")%(float(g.leg_hp)*armor))
		for field in ["landing","braking","vertical_accel"]:
			var ratio := float(g.get(field,1.))
			if is_equal_approx(ratio,1.):continue
			var text: String = {"landing":_t("安全着陆速度","Safe landing speed"),"braking":_t("制动距离","Braking distance"),"vertical_accel":_t("爬升加速度","Climb acceleration")}[field]
			stats.append(text+"  %+.0f%%"%((ratio-1.)*100.))
		if not is_zero_approx(float(g.get("heavy_delta",0.))):
			stats.append(_t("重装速度 %+.0f 个百分点","Heavy load speed %+.0f pp")%(float(g.heavy_delta)*100.))
	_txt(53,247,"     ·     ".join(stats),17,MUTED,false,970)
	# The longest installed list contains seven entries. Giving the title its
	# own column leaves space for two full-size lines per description.
	var step := minf(112.,512./list.size())
	for i in list.size():
		var item: Dictionary = balance.traits[list[i]]
		var y := 267+step*i
		var h := step-5.
		_box(Rect2(52,y,980,h),TILE,LINE)
		draw_rect(Rect2(52,y,4,h),ACCENT)
		_line(Vector2(281,y+10),Vector2(281,y+h-10))
		var price := int(item.price)
		var label := _t("参考价  %d 银狮","List price  %d SL")%price if issued else _t("+%d 银狮","+%d SL")%price
		if joint or list[i]=="ngad": label=_t("已含在总价内","Included in price")
		var title:=XT.shown(_t(item.zh,item.en),ac.data.en)
		var block:=minf(h,54. if bold.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x<=202 else 80.)
		var top:=y+(h-block)*.5
		_trait_text(bold,title,Rect2(71,top+1,202,block-21),ACCENT,18)
		_txt(71,top+block-7,label,15,MUTED if issued or joint else AMBER,false,202)
		_trait_text(font,_t(item.desc_zh,item.desc_en),Rect2(299,y,715,h),LIGHT,18)

func _trait_text(face: Font, text: String, bounds: Rect2, color: Color, size_px: int) -> void:
	text = XT.shown(text,ac.data.en)
	var fmt := HORIZONTAL_ALIGNMENT_LEFT
	var flags := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	var h:=face.get_multiline_string_size(text,fmt,bounds.size.x,size_px,-1,flags).y
	while h>bounds.size.y-8. and size_px>14:
		size_px-=1
		h=face.get_multiline_string_size(text,fmt,bounds.size.x,size_px,-1,flags).y
	var baseline := bounds.position + Vector2(0,roundf((bounds.size.y-h)*.5)+face.get_ascent(size_px))
	draw_multiline_string(face,baseline,text,fmt,bounds.size.x,size_px,-1,color,flags)

# Compare the actual mod profile (including purchased modules) to the unmodified F-4J.
func _performance_values(p: Dictionary, std: Dictionary) -> Array:
	var turn := float(p.get("turn",1.0))/maxf(.001,float(std.get("turn",1.0)))
	var armor := float(p.get("armor",1.0))/maxf(.001,float(std.get("armor",1.0)))
	var speeds := []
	var move := float(p.noe_cruise)/maxf(.001,float(std.noe_cruise))
	for field in ["walk_mps","run_mps","jump_mps","hover_mps","hover_boost_mps"]:
		speeds.append(roundi(3.6*float(std[field])*move))
	for field in ["noe_cruise","noe_boost","haf_cruise","haf_boost"]:
		speeds.append(roundi(3.6*float(p[field])))
	return [
		[speeds[0],speeds[1]],
		[speeds[2]],
		[speeds[3],speeds[4]],
		[speeds[5],speeds[6]],
		[speeds[7],speeds[8]],
		[snappedf(float(std.ground_turn)*turn,.1),snappedf(float(std.air_turn)*turn,.1)],
		[snappedf(100.*float(p.get("fuel",1)),.1)],
		[snappedf(float(std.hull)*armor,.1)],
		[snappedf(100.*float(std.reduction),.1)],
		[snappedf(float(std.front)*armor,.1)],
		[snappedf(float(std.side)*armor,.1)],
		[snappedf(24.0*3.6*float(std.get("landing",1.0)),.1)]
	]

func _performance(p: Dictionary, std: Dictionary) -> void:
	var stock: Dictionary = ac.fleet.balance.stock_f4
	var mine := _performance_values(p,std)
	var compare := _performance_values(stock,stock)
	var names := [
		_t("步行 / 跑步","Walk / run"),
		_t("起跳初速","Takeoff"),
		_t("跳跃 巡航 / 加力","Hover / boost"),
		_t("贴地 巡航 / 加力","NOE / boost"),
		_t("高空 巡航 / 加力","HAF / boost"),
		_t("转向 地面/贴地 °/s","Turn G / NOE °/s"),
		_t("燃料容量","Fuel capacity"),
		_t("躯干耐久","Hull HP"),
		_t("正面减伤","Front resist."),
		_t("正面等效耐久","Front EHP"),
		_t("侧面等效耐久","Side EHP"),
		_t("安全着陆速度","Safe landing speed")
	]
	_box(Rect2(1087,365,370,26),TILE)
	draw_rect(Rect2(1087,365,3,26),ACCENT)
	_txt(1096,384,_t("速度 km/h","Speed km/h"),16,ACCENT,true,130)
	_txt(1228,384,_t("本机","Selected"),16,LIGHT,true,105,HORIZONTAL_ALIGNMENT_RIGHT)
	_txt(1340,384,_t("原版 F-4J","Stock F-4J"),15,MUTED,true,106,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in names.size():
		var y := 410+20*i
		if i%2==0:draw_rect(Rect2(1087,y-15,370,20),Color(LIGHT,.03))
		if i in [5,7,11]: _line(Vector2(1096,y-15),Vector2(1446,y-15))
		_txt(1096,y,names[i],16,LIGHT,false,128)
		for side in 2:
			var right := 1333+113*side
			if side==0 and key=="a10k" and i==3:
				# The stock A-10's NOE cruise cap of 69.4 m/s is separate
				# from jump mode and has no afterburner.
				var ratio:=float(p.noe_cruise)/maxf(.001,float(std.noe_cruise))
				var low:=roundi(69.4*3.6*float(std.get("tsa_scale",.95))*ratio)
				_txt(right-105,y,"%d  /  —"%low,16,LIGHT,true,105,HORIZONTAL_ALIGNMENT_RIGHT)
				continue
			if side==0 and key=="a10k" and i==4:
				_txt(right-105,y,"TSA  —",16,MUTED,true,105,HORIZONTAL_ALIGNMENT_RIGHT)
				continue
			var a: Array = mine[i] if side==0 else compare[i]
			var suffix := "%" if i in [6,8] else ""
			if a.size()==2: _txt(right-56,y,"/",15,MUTED,false,9,HORIZONTAL_ALIGNMENT_CENTER)
			for j in a.size():
				var v: float = a[j]
				var ref: float = compare[i][j]
				var tint := LIGHT if is_equal_approx(v,ref) else (GREEN if v>ref else AMBER)
				var x := right-105 if j==0 else right-46
				var val := str(roundi(v)) if is_equal_approx(roundf(v),v) else "%.1f"%v
				_txt(x,y,val+(" km/h" if i==11 else suffix),16,tint if side==0 else MUTED,side==0,105 if a.size()==1 else 46,HORIZONTAL_ALIGNMENT_RIGHT)

func _details() -> void:
	var row: Array = ac.entries[key]
	var p: Dictionary = host.profile(key)
	var owned: bool = not ac.locked(key)
	var avail: bool = ac.allowed(key)
	_box(Rect2(1074,98,396,692),BASE,LINE)
	FIELD.corners(self,Rect2(1074,98,396,692),ACCENT,13.)
	draw_rect(Rect2(1074,112,4,34),ACCENT)
	if ac.classified(key):
		_box(Rect2(1096,125,352,267),FIELD.MASK)
		_txt(1097,272,"？？？",39,MUTED,true,350,HORIZONTAL_ALIGNMENT_CENTER)
		_txt(1097,442,_t("卫士等级达到 ACE 后显示","Revealed at ACE class"),18,AMBER,true,350,HORIZONTAL_ALIGNMENT_CENTER)
		return
	_txt(1097,141,_label(key),29,LIGHT,true,186)
	_txt(1290,139,_name_of(key),18,ACCENT,true,156,HORIZONTAL_ALIGNMENT_RIGHT)
	_line(Vector2(1097,159),Vector2(1447,159))
	if not avail:
		_txt(1097,243,_t("暂不可用","Unavailable"),25,AMBER,true)
		_txt(1097,292,_role(key),18,LIGHT,false,350)
		if row[3] in ["source","review"]:
			_txt(1097,337,_t("预留节点可跳过，不会扣款。","Planned nodes cost nothing and are skipped."),16,MUTED,false,350)
		else:
			_txt(1097,337,_t("请启用此机体模组并重启。","Enable this model in MODS and restart."),16,MUTED,false,350)
		return
	var portrait := _picture(key,false)
	if portrait: draw_texture_rect(portrait,Rect2(1097,160,174,203),false)
	if portrait: FIELD.photo(self)
	var fast:bool=key in ["f47","j20","j36"] or key in ac.COCOON_MODELS or key==ac.FOIL_MODEL
	var fitted := _t("插件  ","Fitted  ")+"%d / 12" % ac.slots(key)
	if key=="j20":
		var unlocked:bool=ac.j20_blades_unlocked()
		_txt(1281,193,_role(key)+"    "+fitted,17,ACCENT,true,166)
		_txt(1281,242,_t("四刀联动","Four-Blade Link"),16,GREEN if unlocked else GOLD,true,166)
		_txt(1281,267,_t("已永久解锁","Unlocked") if unlocked else _t("%d 金鹰","%d GE")%ac.J20_BLADES_COST,16,GREEN if unlocked else GOLD,true,166)
		_txt(1281,289,_t("单机与联机","Solo & co-op"),15,MUTED,true,166)
	elif key=="f47":
		var fitted_link:bool=ac.formation_fitted()
		var status:=_t("已装配","Fitted") if fitted_link else (_t("已拆下","Removed") if ac.formation_owned() else _t("200 金鹰","200 GE"))
		_txt(1281,193,_role(key)+"    "+fitted,17,ACCENT,true,166)
		_txt(1281,242,_t("编队   ·   ","Wing   ·   ")+status,16,GREEN if fitted_link else GOLD,true,166)
		_txt(1281,267,_t("超控指挥数据链","Command Override Link"),16,ACCENT,true,166)
		_txt(1281,289,_t("AI +1 级  /  命令点加速","AI +1  /  Faster CP"),15,LIGHT,false,166)
	elif key==ac.FOIL_MODEL:
		var unlocked:bool=ac.foil_unlocked()
		_txt(1281,193,_role(key)+"    "+fitted,17,ACCENT,true,166)
		_txt(1281,242,_t("箔条扩容已解锁","Chaff upgraded") if unlocked else _t("箔条扩容   200 金鹰","Chaff   200 GE"),16,GREEN if unlocked else GOLD,true,166)
		_txt(1281,267,_t("每次出击 5 发","5 loads per sortie"),16,ACCENT,true,166)
		_txt(1281,289,_t("发射间隔 1 秒","1 s cooldown"),16,GREEN,true,166)
	elif key in ac.COCOON_MODELS:
		var unlocked:bool=ac.cocoon_unlocked(key)
		_txt(1281,193,_role(key)+"    "+fitted,17,ACCENT,true,166)
		_txt(1281,242,_t("茧系统已解锁","Cocoon unlocked") if unlocked else _t("茧系统   200 金鹰","Cocoon   200 GE"),16,GREEN if unlocked else GOLD,true,166)
		_txt(1281,267,_t("100 / 200 / 300 杀","100 / 200 / 300 kills"),16,ACCENT,true,166)
		_txt(1281,289,_t("自动充能 · 1 层","1 auto charge"),16,GREEN,true,166)
	elif fast:
		_txt(1281,193,_role(key)+"    "+fitted,17,ACCENT,true,166)
		_txt(1281,242,_t("高速增伤已解锁","Speed damage active") if ac.speed_unlocked() else _t("特殊升级   200 金鹰","Special upgrade   200 GE"),16,GREEN if ac.speed_unlocked() else GOLD,true,166)
		_txt(1281,266,_t("超过 700 km/h 后","Above 700 km/h"),16,ACCENT,true,166)
		_txt(1281,289,_t("每快 10 km/h，伤害 +1%","+1% damage per 10 km/h"),16,GREEN,true,166)
	else:
		_txt(1281,207,_role(key)+("  ·  TSA" if key=="a10k" else (_t("  ·  飞行型","  ·  Flight") if key=="a10c" else "")),20,LIGHT,true,166)
		_txt(1281,246,fitted,17,ACCENT,true,166)
	var prev: String = ac.missing_parent(key)
	var parents:Array=ac.prerequisites(key)
	var value := _t("无前置","Independent") if parents.is_empty() else _t("前置  ","Requires  ")+_label(parents[0])
	if parents.size()>1:value=_t("前置  ","Needs  ")+_label(parents[0])+" + "+_label(parents[1])
	if key=="bmpt":
		var total:int=ac.fleet.joint.bmptRequiresAll.size()
		value=_t("前置已完成  %d / %d","Requires  %d / %d") % [total,total]
	if key in ac.fleet.starters: value = _t("初始免费","Starter")
	_txt(1281,217 if fast else 286,value,17,MUTED,false,166)
	var details:Dictionary=ac.fleet.balance.roster[key]
	var extras:Array=details.perks
	if extras.is_empty() or traits:
		_txt(1281,321,_t("已解锁","Owned") if owned else _t("未解锁","Locked"),17,GREEN if owned else AMBER,true)
	else:
		_button("traits",Rect2(1280,308,167,38),_t("查看词条 × %d  ›","View traits × %d  ›")%extras.size(),ACCENT,true)
	if p.is_empty(): return
	var baseline: Dictionary = ac.fleet.balance.stock_a10k if key=="a10k" else ac.fleet.balance.generations[details.rules]
	_performance(p,baseline)
	if owned:
		var active: bool = host.last_machine==key
		var perf := get_node_or_null("/root/Xinba/FrameStats")
		var ready: bool = perf and perf.get("_profiles").has(key)
		var msg := _t("返回科技树","Back to tree") if parts else _t("装配插件","Modifications")
		var has_paint: bool = host.original_paint.PAINT.has(key) and not parts
		if has_paint:
			var factory: bool = host.original_paint.active(key)
			var label_paint := _t("原作配色","Original paint")
			_button("original",Rect2(1276,643,171,52),label_paint,GREEN if factory else ACCENT,true)
		_button("parts",Rect2(1097,643,170 if has_paint else 350,52),msg if ready else _t("性能包未启用","Performance pack off"),ACCENT,ready)
		var label := _t("当前机体","In use") if active else _t("选择此机体","Select aircraft")
		if host.combat: label = _t("返航后可选择","Select after returning")
		_button("use",Rect2(1097,711,350,55),label,GREEN,not active and not host.combat,true)
	else:
		var price := int(row[4])
		var joint:bool=ac.joint_keys.has(key)
		var remain := price-int(ac.data.gold if joint else ac.data.silver)
		var label := _t("可立即购买","Ready for purchase")
		if not ac.rank_ok(key): label=_t("晋升中尉后可研发","First Lieutenant rank required")
		elif prev!="" and ac.locked(prev): label=_t("请先解锁   ","Unlock first   ")+_label(prev)
		elif remain>0: label=(_t("还需 %d 金鹰","Need %d more GE") if joint else _t("还需 %d 银狮","Need %d more SL"))%remain
		var tone:=GOLD if joint else AMBER
		_txt(1097,671,label,19,tone,true,350,HORIZONTAL_ALIGNMENT_CENTER)
		var offer:=_t("解锁    %d 金鹰","Unlock    %d GE") if joint else _t("解锁    %d 银狮","Unlock    %d SL")
		_button("buy",Rect2(1097,704,350,62),offer%price,tone,ac.can_buy(key),true)


# Global appearance. Never place these identifiers in the gun registry or savegame.
var melee_page:=false
var blade_cursor:=2

func _melee_input(event:InputEvent)->void:
	if not event is InputEventKey or not event.pressed:return
	match event.keycode:
		KEY_UP:blade_cursor=posmod(blade_cursor-1,host.blades.ITEMS.size())
		KEY_DOWN:blade_cursor=posmod(blade_cursor+1,host.blades.ITEMS.size())
		KEY_HOME:blade_cursor=0
		KEY_END:blade_cursor=host.blades.ITEMS.size()-1
		KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:
			if not event.echo:_action("blade/"+str(host.blades.ITEMS[blade_cursor][0]))
		_:return
	hover=""
	queue_redraw()

# The small list textures stay resident. Only one full-size preview is held.
var _blade_icons:Dictionary={}
var _blade_large:Texture2D
var _blade_shown:=""

func _blade_picture(code:String,small:bool)->Texture2D:
	if small and _blade_icons.has(code):return _blade_icons[code]
	if not small and _blade_shown==code:return _blade_large
	var file:String=host.root_dir.path_join("blade_art/"+code+("_sm.png" if small else ".png"))
	var im:=_decode_art(file)
	var texture:Texture2D=ImageTexture.create_from_image(im) if im else null
	if small:
		_blade_icons[code]=texture
	else:
		_blade_shown=code
		_blade_large=texture
	return texture

func _draw_melee()->void:
	var skins=host.blades
	var chosen:Array=skins.ITEMS[skins.index_of(skins.selected)]
	var focus:int=clampi(blade_cursor,0,skins.ITEMS.size()-1)
	var preview:Array=skins.ITEMS[focus]
	var code:String=preview[0]
	_box(Rect2(30,98,1440,94),BASE,LINE)
	draw_rect(Rect2(30,98,4,94),ACCENT)
	_txt(56,137,_t("长刀外观    ·    全部免费","Longsword skins    /    All free"),26,LIGHT,true,550)
	_txt(56,171,_t("机库装备 79 式长刀后，所有机体的左右手和背挂都会使用选定的外观。","Equip the Type 79 in the hangar to use this skin on both hands and racks across all TSFs."),18,MUTED,false,1170)
	_txt(891,138,_t("当前使用    ","Equipped    ")+_t(chosen[1],chosen[2]),20,GREEN,true,548,HORIZONTAL_ALIGNMENT_RIGHT)
	_txt(49,228,_t("编号","ID"),17,MUTED,true)
	_txt(119,228,_t("外观","Skin"),17,MUTED,true,105,HORIZONTAL_ALIGNMENT_CENTER)
	_txt(250,228,_t("名称","Name"),17,MUTED,true)
	for i in skins.ITEMS.size():
		var it:Array=skins.ITEMS[i]
		var id:String=it[0]
		var token:="blade/"+id
		var current:bool=id==skins.selected
		var hot:bool=focus==i
		var y:float=242.+61.*i
		var row:=Rect2(30,y,625,55)
		hits[token]=row
		var fill:=FIELD.BADGE if current else (TILE if i%2==0 else BASE)
		_box(row,fill.lightened(.043) if hot else fill,GREEN if current else (ACCENT if hot else LINE))
		if current or hot:draw_rect(Rect2(30,y,4,55),GREEN if current else ACCENT)
		if hot:FIELD.corners(self,row,ACCENT,8.)
		_txt(49,y+35,id,18,ACCENT,true)
		var icon:=_blade_picture(id,true)
		if icon:draw_texture_rect(icon,Rect2(115,y+4.75,112,45.5),false)
		_txt(250,y+35,_t(it[1],it[2]),19,LIGHT,true,279)
		_txt(531,y+35,_t("已使用","Equipped") if current else _t("使用    ›","Apply    ›"),17,GREEN if current else ACCENT,true,104,HORIZONTAL_ALIGNMENT_RIGHT)
	_txt(680,228,_t("外观预览","Skin preview"),17,MUTED,true)
	_txt(1290,228,"%02d  /  %02d"%[focus+1,skins.ITEMS.size()],17,MUTED,true,178,HORIZONTAL_ALIGNMENT_RIGHT)
	var panel:=Rect2(676,242,794,543)
	_box(panel,BASE,LINE)
	FIELD.corners(self,panel,ACCENT,13.)
	var field:=Rect2(677,316,792,395)
	draw_rect(field,FIELD.MAT)
	for x in range(713,1469,36):_line(Vector2(x,316),Vector2(x,711),FIELD.GRID)
	for y in range(352,711,36):_line(Vector2(677,y),Vector2(1469,y),FIELD.GRID)
	FIELD.corners(self,field.grow(-8.),MUTED,12.)
	for j in 75:draw_rect(Rect2(701+j*10,691,1,9 if j%5==0 else 4),Color(MUTED,.68))
	_txt(702,289,code,20,ACCENT,true)
	_txt(782,290,_t(preview[1],preview[2]),26,LIGHT,true,520)
	if code==skins.STOCK:_txt(1304,288,_t("原版","Default"),18,AMBER,true,139,HORIZONTAL_ALIGNMENT_RIGHT)
	var art:=_blade_picture(code,false)
	if art:
		var dst:=Rect2(689,357.5,768,312)
		draw_texture_rect(art,Rect2(dst.position+Vector2(0,7),dst.size),false,Color(0,0,0,.25))
		draw_texture_rect(art,dst,false)
	else:
		_txt(702,522,_t("预览图不可用","Preview unavailable"),20,MUTED,false,742,HORIZONTAL_ALIGNMENT_CENTER)
	_txt(702,755,_t("悬停预览，点击使用","Hover to preview, click to apply"),18,MUTED,false,490)
	_txt(1193,755,_t("已使用","Equipped") if code==skins.selected else _t("预览中","Previewing"),18,GREEN if code==skins.selected else ACCENT,true,249,HORIZONTAL_ALIGNMENT_RIGHT)
	_box(Rect2(30,808,1440,51),BASE,LINE)
	_txt(54,841,note if note!="" else _t("仅更换外观。攻击距离、伤害和挥刀速度保持原版。","Cosmetic only. Reach, damage and attack speed stay the same."),18,AMBER if note!="" else MUTED,false,965)
	_txt(1000,841,_t("↑ ↓  选择       Enter  使用       Esc  返回","↑ ↓  Select     Enter  Apply     Esc  Back"),17,ACCENT,true,442,HORIZONTAL_ALIGNMENT_RIGHT)

# F8 lighting controls. The runtime owns preferences and renderer checks.
const LIGHT_PROFILES := ["soft", "field", "ultra"]

func _light_module() -> Node:
	var service := get_node_or_null("/root/XinbaLight")
	if service:
		for method in ["get_profile", "is_enabled", "is_supported", "set_profile", "set_enabled"]:
			if not service.has_method(method): return null
	return service

func _light_command(option: String) -> void:
	var service := _light_module()
	if not service or not service.call("is_supported"): return
	if option in LIGHT_PROFILES:
		service.call("set_profile",option)
	elif option in ["on","off"]:
		service.call("set_enabled",option=="on")

func _light_draw() -> void:
	var service := _light_module()
	var ready_fx := service != null and bool(service.call("is_supported"))
	var enabled := ready_fx and bool(service.call("is_enabled"))
	var profile := str(service.call("get_profile")) if ready_fx else ""
	var titles := [_t("轻量","Light"), _t("均衡","Balanced"), _t("极致","Ultra")]
	var details := [
		_t("缩短动态阴影距离，适合大规模交战。","Shorter dynamic shadows for large battles."),
		_t("自动调节渲染精度，目标 70 帧。","Adapts rendering quality to target 70 FPS."),
		_t("延长远景阴影，增加间接光照。","Extends distant shadows and adds indirect lighting.")
	]
	var status := _t("选择任一档位即可开启。关闭后保留档位。","Select a preset to enable the shader. Switching it off keeps your preset.")
	if not service:
		status = _t("光影模块未加载或版本不兼容。","The shader module is missing or out of date.")
	elif not ready_fx:
		status = _t("当前渲染模式或启动设置不支持光影。","The shader is unavailable with the current renderer or startup options.")
	_box(Rect2(30,98,1440,144),BASE,LINE)
	FIELD.corners(self,Rect2(30,98,1440,144),MUTED,10.)
	_txt(62,157,_t("战场光影","Battlefield Shader"),30,LIGHT,true,760)
	_txt(63,202,status,20,MUTED if ready_fx else AMBER,false,975)
	_button("lighting/off",Rect2(1096,140,160,60),_t("关闭","Off"),ACCENT,ready_fx,not enabled)
	_button("lighting/on",Rect2(1268,140,160,60),_t("开启","On"),ACCENT,ready_fx,enabled)
	_box(Rect2(30,260,1440,394),BASE,LINE)
	_txt(63,304,_t("画质档位","Quality preset"),18,MUTED,true)
	_txt(395,304,_t("效果","Effects"),18,MUTED,true)
	_txt(1255,304,_t("显卡负载","GPU load"),18,MUTED,true,140,HORIZONTAL_ALIGNMENT_CENTER)
	for i in LIGHT_PROFILES.size():
		var id := "lighting/"+str(LIGHT_PROFILES[i])
		var chosen: bool = profile==LIGHT_PROFILES[i]
		var hot := ready_fx and hover==id
		var r := Rect2(54,324+i*104,1392,94)
		var cy := r.get_center().y
		if ready_fx: hits[id]=r
		var tint := ACCENT if chosen and enabled else (LIGHT if ready_fx else MUTED)
		_box(r,FIELD.SELECTED if chosen and enabled else (TILE if hot or chosen else INK),ACCENT if hot or (chosen and enabled) else LINE)
		draw_circle(Vector2(88,cy),10.,tint,false,2.,true)
		if chosen: draw_circle(Vector2(88,cy),5.,tint,true,-1.,true)
		_txt(122,cy+9,titles[i],25,tint,true,205)
		_txt(395,cy+7,details[i],20,LIGHT if ready_fx else MUTED,false,788)
		for step in 3:
			_box(Rect2(1278+step*33,cy-7,27,14),tint if step<=i else LINE)
	_box(Rect2(30,672,1440,118),BASE,LINE)
	_txt(62,718,_t("雨天体积雾","Volumetric rain fog"),20,GREEN,true)
	_txt(62,759,_t("雨天启用灰色体积雾，均衡和极致档增加湿地反光。光影不影响索敌和命中判定。","Rain adds grey volumetric fog. Balanced and Ultra add wet reflections. Targeting and hit detection are unchanged."),19,LIGHT,false,1360)
	_box(Rect2(30,808,1440,51),BASE,LINE)
	_txt(53,841,_t("Esc  返回须知     /     F8  关闭研发","Esc  Back to guide     /     F8  Close research"),17,LIGHT,true)
# End F8 lighting controls.
