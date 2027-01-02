extends Node
## Native WING pilots only. Equipment stays separate from Pilots.me, livery
## presets, and the host's research ledger. The pilot id follows seat changes.
const PG=preload("res://scripts/pilot_gen.gd")
const LIVERY=preload("res://scripts/livery.gd")
const CONFIG="user://Xinba_WingFit_0711.json"
const FIXED=["a10k","a10c","su30t4","bmpt"]
# Wingman.pintle_gun reads only native pylon types. A custom pylon_guns
# mesh would fire as an 87-P, so only offer the real native combinations.
const RACKS={
	"t87":["双 87-P","Twin 87-P"],
	"t87sword":["左 87-P  ·  右 79 式","87-P left  ·  Type-79 right"],
	"sword_t87":["左 79 式  ·  右 87-P","Type-79 left  ·  87-P right"],
	"t87_none":["左 87-P","87-P left"],
	"none_t87":["右 87-P","87-P right"],
	"dualsword":["双 79 式","Twin Type-79"],
	"bare":["空挂","Bare"]
}
const WING="res://scripts/wingman.gd"
const REMOTE="res://scripts/remote_pilot.gd"
var xp
var ac
var net
var choices:Dictionary={}
var dialog:ConfirmationDialog

func setup(owner_node):
	xp=owner_node
	ac=xp.account
	net=xp.net
	if FileAccess.file_exists(CONFIG):
		var saved=JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
		if saved is Dictionary:choices=saved
	PG.tsf_pick=frame_of
	get_tree().node_added.connect(_observe)
	if multiplayer is SceneMultiplayer:multiplayer.peer_packet.connect(_packet)

func _observe(n:Node)->void:
	if n is Button:
		if not xp.combat and n is not OptionButton:_attach.call_deferred(weakref(n))
	elif n is Node3D and n.get_script():
		var path:String=n.get_script().resource_path
		if path==WING or path==REMOTE:
			_spawn.call_deferred(weakref(n),path==REMOTE)

func _tsf(k:String)->bool:
	return ac.allowed(k) and not ac.locked(k) and xp.models.known(k)

func _gun(k:String,id:String,owned:=true)->bool:
	if k in FIXED:return id.is_empty()
	var spec:Dictionary=ac.gun_defs.get(id,{})
	# Only the host checks research. All peers enforce the same native AI gun list.
	return spec.get("native",false) and spec.has("stats") and not spec.get("pod",false) and ac.gun_installed.has(id) and (not owned or not ac.gun_locked(id))

func _sealed(k:String)->bool:
	return k in FIXED or "burst" in ac.fleet.balance.roster.get(k,{}).get("perks",[])

func _rack(k:String,id:String,owned:=true)->bool:
	if _sealed(k):return id=="bare"
	if not RACKS.has(id):return false
	return not "t87" in id or not owned or ac.can_mount("type87v3")

func _ai_slot(s:int)->bool:
	if s<1 or s>4 or net.is_human(s):return false
	if net.online():
		if s==net.my_slot or s in net.sortie_group:return false
	return true

func _can_edit(id:String,s:int)->bool:
	if not net.is_host() or xp.combat or not is_instance_valid(xp.board):return false
	if s>0 and not _ai_slot(s):return false
	var m:Dictionary=PG.by_id(id)
	return not m.is_empty() and not PG.is_merc(m)

func _attach(ref:WeakRef)->void:
	var b=ref.get_ref()
	if not is_instance_valid(b) or not b.is_inside_tree() or b.is_queued_for_deletion():return
	for item in b.pressed.get_connections():
		var cb:Callable=item.callable
		if not cb.is_valid() or cb.get_method()!=&"tsf_step" or cb.get_bound_arguments_count()!=2:continue
		var board=cb.get_object()
		if not is_instance_valid(board) or not board.get_script() or board.get_script().resource_path!="res://scripts/mission_board.gd":continue
		var args=cb.get_bound_arguments()
		var id:=str(args[0])
		var s:=int(args[1])
		if not _can_edit(id,s):return
		b.pressed.disconnect(cb)
		b.pressed.connect(_open.bind(ref,id,s))
		b.disabled=false # Native ROOKIE was disabled when F-4J was its only choice.
		_caption(b,id)
		return

func _key(id:String)->String:
	return str(PG.roster().get("seed",0))+"/"+id

func _saved(m:Dictionary)->Dictionary:
	var raw=choices.get(_key(str(m.id)))
	var k:String=PG.tsf_of(m)
	if not _tsf(k):k="f4"
	var g:=""
	if raw is Dictionary:
		if _tsf(str(raw.get("frame",""))):k=str(raw.frame)
		g=str(raw.get("gun",""))
	if not _gun(k,g):g="" if k in FIXED else "type87v3"
	var r:=str(raw.get("rack","t87")) if raw is Dictionary else "t87"
	if not _rack(k,r):r="t87" if _rack(k,"t87") else "bare"
	return {"frame":k,"gun":g,"rack":r}

# The machine _spawn puts this pilot in, "" when it leaves them in the native one.
func frame_of(m:Dictionary)->String:
	if not m.has("id") or PG.is_merc(m):return ""
	if not choices.has(_key(str(m.id))) and _tsf(PG.tsf_of(m)):return ""
	var fit:=_saved(m)
	return fit.frame if _tsf(fit.frame) and _gun(fit.frame,fit.gun) else ""

func _gun_label(g:String)->String:
	return xp.board._gun_name(g) if g!="" else ("Fixed armament" if ac.data.en else "固定武装")

func _caption(b:Button,id:String)->void:
	var fit:=_saved(PG.by_id(id))
	var name0:String=xp.board._label(fit.frame)
	b.text=name0+"  >"
	b.tooltip_text=name0+"  ·  "+_gun_label(fit.gun)
	if not _sealed(fit.frame):b.tooltip_text+="  ·  "+RACKS[fit.rack][int(ac.data.en)]
	b.clip_text=true
	b.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS

func _picker(root:Container,label:String)->OptionButton:
	var title:=Label.new()
	title.text=label
	root.add_child(title)
	var picker:=OptionButton.new()
	picker.name=label
	picker.custom_minimum_size=Vector2(440,40)
	picker.fit_to_longest_item=false
	picker.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	picker.get_popup().max_size=Vector2i(660,420)
	root.add_child(picker)
	return picker

func _item(picker:OptionButton,caption:String,id:String,current:String)->void:
	picker.add_item(caption)
	picker.set_item_metadata(picker.item_count-1,id)
	if id==current:picker.select(picker.item_count-1)

func _guns(_i:int,frames:OptionButton,guns:OptionButton,racks:OptionButton,current:String,rack:String)->void:
	var frame:String=frames.get_selected_metadata()
	if guns.selected>=0 and guns.get_selected_metadata()!="":current=guns.get_selected_metadata()
	if racks.selected>=0 and not racks.disabled:rack=racks.get_selected_metadata()
	racks.clear()
	racks.disabled=_sealed(frame)
	if racks.disabled:
		_item(racks,_gun_label("") if frame in FIXED else "ACTV","bare","bare")
	else:
		for code in RACKS:
			if _rack(frame,code):_item(racks,RACKS[code][int(ac.data.en)],code,rack)
	guns.clear()
	guns.disabled=frame in FIXED
	if guns.disabled:
		_item(guns,_gun_label(""),"","")
	else:
		for g in ac.gun_defs:
			if _gun(frame,g):_item(guns,_gun_label(g),g,current)
		if guns.selected<0 and guns.item_count>0:guns.select(0)

func _open(ref:WeakRef,id:String,s:int)->void:
	var b=ref.get_ref()
	if not is_instance_valid(b) or not b.is_visible_in_tree() or not _can_edit(id,s):return
	if is_instance_valid(dialog) and dialog.visible:return
	var m:Dictionary=PG.by_id(id)
	var fit:=_saved(m)
	var en:bool=ac.data.en
	var d:=ConfirmationDialog.new()
	dialog=d
	d.title=("AI wingmate" if en else "AI 僚机")+"  ·  "+PG.shown_callsign(m)
	d.ok_button_text="Apply" if en else "确定"
	d.cancel_button_text="Cancel" if en else "取消"
	var box:=VBoxContainer.new()
	box.add_theme_constant_override("separation",10)
	d.add_child(box)
	var frames:=_picker(box,"TSF" if en else "战术机")
	var guns:=_picker(box,"Hand weapon" if en else "手持武器")
	var racks:=_picker(box,"Shoulder pylons" if en else "肩部挂架")
	for k in ac.entries:
		if _tsf(k):_item(frames,xp.board._label(k)+"   "+xp.board._name_of(k),k,fit.frame)
	if frames.item_count==0:
		d.free()
		return
	frames.item_selected.connect(_guns.bind(frames,guns,racks,fit.gun,fit.rack))
	_guns(0,frames,guns,racks,fit.gun,fit.rack)
	var note:=Label.new()
	note.text=("Host research only. AI uses standard rounds.\nMission-issued equipment takes priority." if en else "限房主已研发的装备。AI 使用原版弹种。\n任务指定的装备优先。")
	box.add_child(note)
	b.add_child(d)
	d.confirmed.connect(_confirm.bind(ref,id,s,frames,guns,racks))
	d.visibility_changed.connect(func():
		if not d.visible:d.queue_free())
	d.popup_centered()

func _confirm(ref:WeakRef,id:String,s:int,frames:OptionButton,guns:OptionButton,racks:OptionButton)->void:
	var b=ref.get_ref()
	if not is_instance_valid(b) or not b.is_visible_in_tree() or not _can_edit(id,s):return
	if frames.selected<0 or guns.selected<0 or racks.selected<0:return
	var k:String=frames.get_selected_metadata()
	var g:String=guns.get_selected_metadata()
	var r:String=racks.get_selected_metadata()
	if not _tsf(k) or not _gun(k,g) or not _rack(k,r):return
	choices[_key(id)]={"frame":k,"gun":g,"rack":r}
	var out=FileAccess.open(CONFIG,FileAccess.WRITE)
	if out:
		out.store_string(JSON.stringify(choices))
		out.close()
	else:push_warning("WingFit | unable to save AI preferences")
	# A livery with more machines than a pilot keeps must keep the new one.
	var worn:String=PG.WingLiveries.name_of(PG.by_id(id))
	if worn!="":PG.WingLiveries.give([id],worn)
	_caption(b,id)

# A refit recreates the native body as well as both weapon pools. Do it once
# at spawn, before combat. Never refit an existing pilot on a load or ammo change.
func _loadout(k:String,g:String,r:String)->Dictionary:
	var lo:={"pylons":r}
	if k in FIXED:
		lo={"rifle":"type87v3","hand_sword":"none","shield":false,"hand_empty":"none","pylons":"bare","pylon_guns":["",""]}
	else:
		lo["rifle"]=g
		if ac.gun_defs[g].two:
			lo["hand_sword"]="none"
			lo["shield"]=false
			lo["hand_empty"]="none"
	if "burst" in ac.fleet.balance.roster.get(k,{}).get("perks",[]):
		lo["pylons"]="bare"
		lo["pylon_guns"]=["",""]
	return lo

func _eligible(w,sc)->bool:
	if not is_instance_valid(sc) or not is_instance_valid(w) or not w.is_inside_tree() or not sc.is_ancestor_of(w):return false
	if not is_instance_valid(w.get("model")) or not w.alive or w.get("hostile")==true or not _ai_slot(w.slot):return false
	var player=sc.get("player")
	if not is_instance_valid(player) or w.slot==player.slot:return false
	var md=sc.get("mission_data")
	if md is Dictionary:
		var slots=md.get("slot_loadouts",{})
		if slots is Dictionary and (slots.has(w.slot) or slots.has(str(w.slot))):return false
		if slots is Array and slots.size()>=w.slot and str(slots[w.slot-1])!="":return false
	return true

func _spawn(ref:WeakRef,remote:bool)->void:
	var w=ref.get_ref()
	var sc=get_tree().current_scene
	if not remote and is_instance_valid(w) and is_instance_valid(w.get("model")) and w.model.style_id()=="f15actv":
		w.refit_pylons("bare")
	if not _eligible(w,sc):return
	if remote:
		if not net.is_host() and sc.remotes.get(w.slot)==w:_ask(w)
		return
	if not net.is_host() or not xp.game.wing.has(w) or sc.remotes.has(w.slot):return
	var m:Dictionary=PG.member_for_slot(w.slot)
	if m.is_empty() or not m.has("id") or PG.is_merc(m):return
	var k0:=_key(m.id)
	# Also stop an old vanilla preset from granting a now-locked machine.
	if not choices.has(k0) and _tsf(str(w.model.style_id())):return
	var fit:=_saved(m)
	if not _tsf(fit.frame) or not _gun(fit.frame,fit.gun):return
	var k:String=fit.frame
	var g:String=fit.gun
	# style_id prefers custom over style. Clear only the outgoing AI body's
	# old override so an existing custom preset cannot mask the chosen id.
	w.model.custom=""
	w.model.style=k
	w.refit_loadout(_loadout(k,g,fit.rack))
	if k=="f15actv":preload("res://scripts/xinba/research/Actv.gd").prepare(ac,w.model)
	w.set_meta(&"xb_wing_fit",fit)
	print("WingFit | AI ",w.slot," ",w.model.style_id()," ",g if g!="" else "fixed")
	_publish(w)

# Host sends only two registered ids. No equipped inventory, stats, currency or
# player profile is taken from a client. Peers reproduce just the remote AI mesh.
const MAGIC:=0x31465758
var nonce:=0
var pending:Dictionary={}
var live_fits:Dictionary={}
var waits:Dictionary={}

func _send(to:int,s:int,ticket:int,fit:Dictionary)->void:
	var api=multiplayer as SceneMultiplayer
	if not api or not api.has_multiplayer_peer() or not api.get_peers().has(to):return
	var b=PackedByteArray()
	b.resize(9)
	b.encode_u32(0,MAGIC)
	b[4]=s
	b.encode_u32(5,ticket)
	if not fit.is_empty():b.append_array((fit.frame+"|"+fit.gun+"|"+fit.rack).to_ascii_buffer())
	api.send_bytes(b,to,MultiplayerPeer.TRANSFER_MODE_RELIABLE,0)

func _ask(w)->void:
	if not net.online():return
	nonce=(nonce+1)&0x7fffffff
	pending[w.slot]=[weakref(w),nonce]
	_send(1,w.slot,nonce,{})

func _publish(w)->void:
	if not net.online():return
	live_fits[w.slot]=weakref(w)
	for peer in waits.get(w.slot,{}):
		_send(peer,w.slot,waits[w.slot][peer],w.get_meta(&"xb_wing_fit"))
	waits.erase(w.slot)

func _packet(sender:int,b:PackedByteArray)->void:
	if b.size()<9 or b.size()>64 or b.decode_u32(0)!=MAGIC or not net.online():return
	var s:=int(b[4])
	if not _ai_slot(s):return
	var ticket:=b.decode_u32(5)
	var sc=get_tree().current_scene
	if net.is_host():
		if sender==1 or b.size()!=9 or not net.sortie_group.has(net.slot_of_peer(sender)):return
		var a=live_fits[s].get_ref() if live_fits.has(s) else null
		if _eligible(a,sc) and a.get_script().resource_path==WING and a.slot==s:
			_send(sender,s,ticket,a.get_meta(&"xb_wing_fit"))
		else:
			if not waits.has(s):waits[s]={}
			waits[s][sender]=ticket
		return
	if sender!=1 or not pending.has(s) or pending[s][1]!=ticket:return
	var w=pending[s][0].get_ref()
	pending.erase(s)
	if not _eligible(w,sc) or w.get_script().resource_path!=REMOTE or sc.remotes.get(s)!=w or w.slot!=s:return
	var fields=b.slice(9).get_string_from_ascii().split("|")
	if fields.size()!=3:return
	var k:String=fields[0]
	var g:String=fields[1]
	if not ac.installed.has(k) or not ac.entries.has(k) or not xp.models.known(k):return
	if not _gun(k,g,false):return
	if not _rack(k,fields[2],false):return
	_remote(w,k,g,fields[2])

func _remote(w,k:String,g:String,r:String)->void:
	var old=w.model
	var liv=LIVERY.apply_loadout(old.livery.duplicate(true),_loadout(k,g,r))
	var fresh=xp.models.new(Color.WHITE,Color.BLACK,false,liv,w.slot,k)
	fresh.transform=old.transform
	fresh.visible=old.visible
	# Node.replace_by migrates the old model's children as well. Detach
	# that entire rig instead, otherwise both hulls would be visible.
	var parent=old.get_parent()
	var index=old.get_index()
	w.model=fresh
	parent.remove_child(old)
	parent.add_child(fresh)
	parent.move_child(fresh,index)
	if AuxPylons.watch.get(w.slot)==old:AuxPylons.watch[w.slot]=fresh
	if A10Guns.watch.get(w.slot)==old:A10Guns.watch.erase(w.slot) # (his FIXED machines are never bought for the wing)
	old.queue_free()
