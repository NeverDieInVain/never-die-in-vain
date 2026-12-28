extends RefCounted

static func prepare(account,m)->void:
	if account==null or not m.get("livery") is Dictionary:return
	var frame:String=account.key_for(m.style_id())
	if "burst" not in account.fleet.balance.roster.get(frame,{}).get("perks",[]):return
	m.set_meta(&"xb_actv",true)
	m.livery=m.livery.duplicate(true)
	m.livery.merge({"pintle":"bare","pylon_guns":["",""],"aux_pylons":["empty","empty"]},true)
	exterior(m)

static func exterior(m)->void:
	for side in m.style_state.get("v3_pint",[]):
		if is_instance_valid(side.get("base")):side.base.hide()
	for key in ["v3_t87","v3_t87_dormant"]:
		for item in m.style_state.get(key,[]):
			if is_instance_valid(item):item.hide()

static func caption(ed,en:bool)->void:
	if ed.tab!="loadout":return
	for column in [ed._left,ed._right]:
		if not is_instance_valid(column):continue
		for slot in ["pylon_l","pylon_r","aux_l","aux_r"]:
			var item=column.get_node_or_null("Slot_"+slot)
			if not is_instance_valid(item) or item.is_queued_for_deletion() or item.has_meta(&"xb_actv"):continue
			var card:Button=ed.call("_card",slot,"ACTV" if en else "ACTV 背部推进器","","Back mount in use" if en else "占用背部挂架")
			if not is_instance_valid(card):continue
			card.disabled=true
			card.set_meta(&"xb_actv",true)
			var index:int=item.get_index()
			column.remove_child(item)
			item.queue_free()
			column.add_child(card)
			column.move_child(card,index)
