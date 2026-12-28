extends RefCounted
const Body=preload("res://scripts/xinba/research/BMPTBody.gd")
const T4=preload("res://scripts/xinba/research/ArmT4.gd")
const KIT:={"rifle":"type87v3","pintle":"bare","shield":false,"hand_sword":"none","hand_empty":"none"}
const SLOTS:=["Slot_hand_l","Slot_hand_r","Slot_pylon_l","Slot_pylon_r","Slot_sweep"]

static func launch(m,side:int,index:=0)->Vector3:
	return m.to_global(Body.tube(side,index))

static func forward(m)->Vector3:
	return -m.global_basis.z.normalized()

static func active(m)->bool:
	return is_instance_valid(m) and m.has_method("style_id") and m.style_id()=="bmpt"

static func prepare(m)->void:
	if T4.mounted(m):
		T4.configure(m)
		return
	if not active(m):return
	if m.livery is Dictionary and not m.has_meta(&"xb_bmpt_kit"):
		m.livery=m.livery.duplicate(true)
		m.livery.merge(KIT,true)
		m.set_meta(&"xb_bmpt_kit",true)

static func cabin(sc)->void:
	var fp=sc.get("fp_arms")
	if is_instance_valid(fp) and fp.visible:fp.hide()

# Slot titles, disabled styles, layout and disabled handlers all come from 0.7.10.
# The original editor rebuilds its two columns for each machine or loadout change.
static func caption(ed,_en:bool)->void:
	if not is_instance_valid(ed.mech) or not ed.mech.has_method("style_id") or ed.tab!="loadout":return
	var k:String=ed.mech.style_id()
	if k not in ["su30t4","bmpt"]:return
	var arm:=k=="su30t4"
	for i in range(0,SLOTS.size()):
		var col=ed._left if i in [0,2] else ed._right
		if not is_instance_valid(col):continue
		var item=col.get_node_or_null(SLOTS[i])
		if not is_instance_valid(item) or item.is_queued_for_deletion() or item.get_meta("xb_armament","")==k:continue
		var rows=item.find_children("*","Label",true,false)
		var en:=not _chinese(rows[0].text) if rows.size()>0 else _en
		var slot:String=SLOTS[i].trim_prefix("Slot_")
		var title:String
		var hint:String
		if i==4:
			title="FIXED LAUNCHERS" if en else "固定发射箱"
			hint="Rack salvo · 0.5 s covers" if en else "肩架发射键  ·  开盖 0.5 秒"
		elif i<2:
			if arm:
				title="120 MM AUTO CANNON" if en else "120 毫米自动炮"
				hint="Per arm  ·  60 loaded + 60 spare" if en else "每臂独立  ·  60 发在膛 + 60 发备用"
			else:
				title="36 MM AUTO CANNON" if en else "36 毫米自动炮"
				hint="Fixed to the hull: cannon only" if en else "机体固定武装，只能使用自动炮"
		else:
			title="R-77 × 6 → MICRO × 32" if arm else "AIM-54CPP × 2"
			hint="Fixed to the hull: missiles only" if en else "机体固定武装，只能使用导弹"
		var card:Button=ed.call("_card",slot,title,"",hint)
		if not is_instance_valid(card) or not card.disabled:
			if is_instance_valid(card):card.free()
			continue
		var order:int=item.get_index()
		card.set_meta("xb_armament",k)
		col.remove_child(item)
		item.queue_free()
		col.add_child(card)
		col.move_child(card,order)
	if not is_instance_valid(ed._summary):return
	var summary:String=ed._summary.text
	var zh:=_chinese(summary)
	if arm:
		ed._summary.text="Project100    ·    2 × 120 mm (60+60)    ·    60 rpm    ·    6 s    ·    R-77 6+6 → MICRO 32+32    ·    F8 "+("弹种" if zh else "AMMO")
	else:ed._summary.text="BMPT    ·    2 × 36 mm    ·    2 × 2 AIM-54CPP"

static func _chinese(s:String)->bool:
	for i in s.length():
		var code:=s.unicode_at(i)
		if code>=0x4e00 and code<=0x9fff:return true
	return false
