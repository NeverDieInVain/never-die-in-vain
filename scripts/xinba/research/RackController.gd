extends RefCounted
## Each installed gun uses a normal 87-P pylon. The choice of variant is saved per TSF.
const XT := preload("res://scripts/xinba/xinba_text.gd")
var host
var launch_cue
var pods
const DEFAULT := "type87v3"
const PAIRS := {"t87":[true,true],"t87_none":[true,false],"t87sword":[true,false],"none_t87":[false,true],"sword_t87":[false,true]}
var elapsed := 0.0

func setup(pilot: Node) -> void:
	host = pilot
	pods=load("res://scripts/xinba/research/Shoulder.gd").new(pilot)

func online() -> bool:
	return not host.net.has_method("online") or host.net.online()

func _key(mech) -> String:
	if not is_instance_valid(mech) or not mech.has_method("style_id"): return ""
	return str(mech.style_id())

func _guns(mech, coat: Dictionary) -> Array:
	var mask: Array = PAIRS.get(coat.get("pintle","t87"),[false,false])
	var key := _key(mech)
	if key=="su30t4":return ["r77","r77"]
	if key=="bmpt":return ["bmpt54","bmpt54"]
	var choices=coat.get("pylon_guns",[])
	var picks:=["",""]
	for i in 2:
		if mask[i]:
			var gun:=str(choices[i]) if choices is Array and choices.size()>i else ""
			picks[i]=gun if gun not in ["","t87","same"] else DEFAULT
	return picks

func native_pod(coat:Dictionary)->bool:
	return str(coat.get("rack","")) not in ["","none","bare"]

func _t(zh: String, en: String) -> String:
	return en if host.account.data.en else zh

func _name(id: String) -> String:
	if id in pods.IDS or id in ["bmpt54","r77"]:return pods.label(id)
	if id=="gau8":return "GAU-8"
	if id==DEFAULT: return _t("87 式挂架炮","Type 87-P")
	if not host.account.gun_defs.has(id):return id.to_upper()
	var d: Dictionary = host.account.gun_defs[id]
	return _t(d.zh,d.en)

func refresh_language()->void:
	var changes:Dictionary=host.weapon_gate.refresh_language()
	for ref in host.editors:
		var ed=ref.get_ref()
		if is_instance_valid(ed) and is_instance_valid(ed._right):
			_translate_rack(ed)
	var stage=host.get_tree().current_scene
	if is_instance_valid(stage) and is_instance_valid(stage.get("weapons")):
		var w=stage.weapons
		if w.get("guns") is Dictionary:
			for bank in [w.guns.get("arms",[]),w.guns.get("pintles",[]),host.quad.guns.slots]:
				for gun in bank:
					if not gun is Dictionary:continue
					var main:Dictionary=gun.alt if gun.get("slug",false) and gun.has("alt") else gun
					var title:=str(main.get("name",""))
					if changes.has(title):main.name=changes[title]

# Observe only the right-hand column and its direct parent. EquipmentPicker
# caches shaped text; changing the registry alone leaves an open picker stale.
func _watch_racks(ed)->void:
	if not is_instance_valid(ed._right) or ed._right.has_meta(&"xb_rack_i18n"):return
	var panel=ed._right.get_parent()
	if not is_instance_valid(panel):return
	ed._right.set_meta(&"xb_rack_i18n",true)
	var added:=_rack_added.bind(ed)
	ed._right.child_entered_tree.connect(added)
	if not panel.child_entered_tree.is_connected(added):panel.child_entered_tree.connect(added)
	_translate_rack.call_deferred(ed)

func _rack_added(child:Node,ed)->void:
	if child.name in [&"Slot_rack",&"EquipmentPicker"]:_translate_rack.call_deferred(ed)

func _translate_rack(ed)->void:
	if not is_instance_valid(ed) or not is_instance_valid(ed._right) or not ed._right.is_inside_tree():return
	var card=ed._cards.get("rack")
	if not is_instance_valid(card) or card.is_queued_for_deletion():return
	var titles:Dictionary=host.weapon_gate.rack_titles
	var en:=int(host.account.data.en)
	var title:=_t("肩部导弹舱","PAULDRON RACKS")
	var id:=str(ed.liv.get("rack","none"))
	if id in ["","bare"]:id="none"
	var names:Array=titles.get(id,[])
	for l in card.find_children("*","Label",true,false):
		var s:=str(l.text)
		if s.ends_with("PAULDRON RACKS") or s=="肩部导弹舱":
			_rack_label(l,title)
		elif s=="肩部兵装":
			l.hide()
		elif s in ["CHANGE  >","更换  >"]:_rack_label(l,_t("更换  >","CHANGE  >"))
		elif s in ["CLOSE  ^","关闭  ^"]:_rack_label(l,_t("关闭  ^","CLOSE  ^"))
		elif s in names:
			_rack_label(l,names[en+(2 if names.find(s)>=2 else 0)])
	var picker=ed._right.get_parent().get_node_or_null("EquipmentPicker")
	if not is_instance_valid(picker) or picker.get("slot")!="rack" or not is_instance_valid(picker._title):return
	_rack_label(picker._title,title)
	if is_instance_valid(picker._title_jp):picker._title_jp.hide()
	_rack_label(picker._close,_t("关闭  [ESC]","CLOSE  [ESC]"))
	_rack_label(picker._none,_t("没有符合条件的导弹舱","NOTHING MATCHES"))
	var all=picker._tabs.get_node_or_null("PTab_all")
	if is_instance_valid(all):_rack_label(all,_t("全部  ","ALL  ")+str(picker._rows.size()))
	picker._search.placeholder_text=_t("搜索名称、说明或编号","search: name, description or id")
	if not picker._hint_pad:_rack_label(picker._hint,_t("点击或回车 装备      星标或 F 收藏      Tab 筛选      方向键 移动      输入文字 搜索      Esc 关闭","CLICK / ENTER  fit      STAR / F  favourite      TAB  filter      ARROWS  move      TYPE  search      ESC  close"))
	for row in picker._rows:
		var key:=str(row.e.id)
		if not titles.has(key) or not is_instance_valid(row.tile):continue
		var t:Array=titles[key]
		var text:String=t[en+2]
		row.e.name=t[en]
		row.shown=XT.shown(t[en],en==1)
		row.e.about=text
		row.tile.tooltip_text=text
		var extra:=str(row.e.also)
		if extra.begins_with("SALVO: ") or extra.begins_with("发射："):
			row.e.also=_t("发射：","SALVO: ")+extra.trim_prefix("SALVO: ").trim_prefix("发射：")
		# Search either language without changing the user's filter or focus.
		if not row.has("xb_bilingual"):
			for term in t:row.hay+=char(1)+picker.fold(term)
			row.xb_bilingual=true
		row.erase("tx")
		row.tile.queue_redraw()
		if row.e.current and DisplayServer.get_name()!="headless":
			# The native picker allocates the fitted tag on the first draw.
			var paint:=_current_tag.bind(picker,row,en)
			if not RenderingServer.frame_post_draw.is_connected(paint):
				RenderingServer.frame_post_draw.connect(paint,CONNECT_ONE_SHOT)

func _current_tag(picker,row:Dictionary,en:int)->void:
	if not is_instance_valid(picker) or not is_instance_valid(row.tile) or en!=int(host.account.data.en):return
	var tag=row.get("tx",{}).get("tag")
	if tag is TextLine:
		var font:Font=row.tile.get_theme_font("font")
		var txt:=XT.shown(_t("已装备","FITTED"),en==1)
		var size:=10
		while size>7 and font.get_string_size(txt,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x>32.:size-=1
		tag.clear()
		tag.add_string(txt,font,size)
		row.tile.queue_redraw()

func _rack_label(label,value:String)->void:
	label.auto_translate_mode=Node.AUTO_TRANSLATE_MODE_ALWAYS if Lang.on and host.account.data.en and not Lang.code.begins_with("zh") else Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text=value

const Hatch=preload("res://scripts/xinba/research/Hatch.gd")
const Fixed=preload("res://scripts/xinba/research/FixedRack.gd")
const Launcher=preload("res://scripts/xinba/research/LidRack.gd")

func captions() -> void:
	for ref in host.editors:
		var ed=ref.get_ref()
		if not is_instance_valid(ed) or not ed.is_visible_in_tree() or not is_instance_valid(ed.mech):continue
		var k:=_key(ed.mech)
		_watch_racks(ed)
		host.bmpt.caption(ed,host.account.data.en)
		if ed.mech.has_meta(&"xb_actv"):preload("res://scripts/xinba/research/Actv.gd").caption(ed,host.account.data.en)
		if k in ["bmpt","su30t4"]:Fixed.hangar(ed.mech)
		elif native_pod(ed.liv):Hatch.show_lids(ed.mech,0.0)

func tick(sc:Node)->void:
	if not is_instance_valid(sc) or not sc.is_node_ready():return
	var mech=sc.get("player_model")
	var w=sc.get("weapons")
	if not is_instance_valid(mech) or not is_instance_valid(w) or not mech.get("livery") is Dictionary:return
	var k:=_key(mech)
	if k=="t94p3":
		# Stale saved fits from 4.0.8 must not add two pods above the four pylons.
		if native_pod(mech.livery):mech.livery["rack"]="none"
		var old=w.get("pauldron")
		if old!=null:
			for box in old.nodes:
				if is_instance_valid(box):box.hide()
			w.pauldron=null
	elif k in ["su30t4","bmpt"] or native_pod(mech.livery):
		Launcher.attach(w,mech,k)
	var rack=w.get("pauldron")
	if is_instance_valid(rack) and rack.has_method("xb_indicator") and DisplayServer.get_name()!="headless":
		var hud=sc.get("hud")
		if is_instance_valid(hud) and hud.is_node_ready() and (not is_instance_valid(launch_cue) or launch_cue.get_parent()!=hud):
			launch_cue=preload("res://scripts/xinba/research/LaunchCue.gd").new()
			launch_cue.setup(host,hud)
		if is_instance_valid(launch_cue) and launch_cue.get_parent()==hud:rack.xb_reader=launch_cue
	if is_instance_valid(sc.get("player")):
		if pods.missiles.sc==sc and not pods.missiles.detached.is_empty():
			pods.missiles._fall_away(host.get_physics_process_delta_time())
		var count:=0
		if rack!=null and rack.has_method("xb_draw"):
			if not rack.integrated:count=rack._shed.count(false)
			elif rack.p100!=null and not rack.p100.detached:count=2
		if sc.player.get_meta(&"xb_pod_count",0)!=count:sc.player.set_meta(&"xb_pod_count",count)
	if online():
		var co=host.get_node("SpecialWeapons").coop
		if co.active and k not in ["a10","a10k","a10c"]:co.sync_racks(_guns(mech,mech.livery))
