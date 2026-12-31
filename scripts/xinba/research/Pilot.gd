extends CanvasLayer
## NDIV 0.7.10 | companion research and hangar controller
var recovery
var wing_panel
var bmpt
var detail_paint=preload("res://scripts/xinba/research/PartPaint.gd").new()
var quad
var weapon_gate
var side_script:Script
var pod_keys:={"firing":[false,false],"pressed":[false,false]}
var hulls
var soviet
var blades=preload("res://scripts/xinba/research/Blades.gd").new()
var tally
var gun_size
var rack_ui
var center_jet
var original_paint
var ammunition
var account
var models
var registry
var root_dir := ""
var board
var net
var config: Dictionary
var game
var fit = preload("res://scripts/xinba/research/GunFit.gd").new()
var carry = preload("res://scripts/xinba/research/CarryWeight.gd").new()
var handgear = preload("res://scripts/xinba/research/HandGear.gd").new()
var last_machine := "f4"
var editors: Array[WeakRef] = []
var gates: Array[WeakRef] = []
var started := false
var sortie := 0
var token := ""
var paid := false
var combat := false
var results := false
var xb_wait:=0.
var cooperates := true
var _delay := 0.0

func _enter_tree() -> void:
	set_process(false)
	layer = 118
	process_mode = Node.PROCESS_MODE_ALWAYS
	root_dir = "res://xinba".path_join("NDIV_Research")
	if not FileAccess.file_exists("res://xinba/data/research/xb_10_tsf.json"):
		print("Research | enable ndiv_research for the F8 companion")
		return
	var data := JSON.new()
	if data.parse(FileAccess.get_file_as_string(root_dir.path_join("fleet.json"))) != OK or not data.data is Dictionary:
		push_error("Research: unreadable fleet.json")
		return
	config = data.data
	models = load("res://scripts/mech_model.gd")
	registry = load("res://scripts/tsf_custom.gd")
	net = get_node_or_null("/root/Net")
	handgear.watch(self)
	game = get_node_or_null("/root/Game")
	if not models or not registry or not net or not game: return
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists("res://xinba/mod_assets/ndiv_xinba/active.json"):
		print("Xinba | collection disabled, leaving native play intact")
		return
	if FileAccess.file_exists("user://settings.cfg"):cfg.load("user://settings.cfg")
	var weapon_doc := JSON.new()
	if weapon_doc.parse(FileAccess.get_file_as_string(root_dir.path_join("weapons.json"))) != OK or not weapon_doc.data is Dictionary:
		push_error("Research: weapons.json missing")
		return
	var gun_defs: Dictionary = weapon_doc.data
	var available := {}
	for k in ["f4","f15","t94","a10k"]:
		if models.in_build(k): available[k] = true
	registry.ids()
	preload("res://scripts/xinba/research/A10CAirframe.gd").install(models, registry)
	for k in config.models:
		if registry.has(k):
			available[k] = true
	var ledger = load("res://scripts/xinba/research/Account.gd")
	if not ledger or not ledger.can_instantiate(): return
	account = ledger.new()
	account.gun_defs = gun_defs
	account.setup(config,available)
	var equipment = load("res://scripts/equipment.gd")
	var gun_ids: Variant = equipment.ids("guns",false)
	# The game clamps imported rates below 0.5. Apply the actual interval after registration.
	if "oth1200" in gun_ids and gun_defs.has("oth1200"):
		var artillery:Dictionary=equipment.gun("oth1200")
		if artillery.get("calibre","")=="1200mm":
			artillery.stats.rate=float(gun_defs.oth1200.stats.rate)
			# The native data loader floors magazines at 10, so register the smaller OTH load here.
			artillery.stats.mag=int(gun_defs.oth1200.stats.mag)
	if "amws120" in gun_ids and gun_defs.has("amws120"):
		var ac120:Dictionary=equipment.gun("amws120")
		if ac120.get("calibre","")=="120mm" and ac120.has("stats"):
			ac120.stats.merge(gun_defs.amws120.stats,true)
			ac120.stats.mag=6
			ac120.stats.spares=8
	for gun_id in gun_defs:
		if gun_id in gun_ids and equipment.gun(gun_id).get("issued",true):
			account.gun_installed[gun_id] = true
	gun_size=load("res://scripts/xinba/research/GunSize.gd").new()
	gun_size.install(equipment,account.gun_installed)
	recovery=load("res://scripts/xinba/research/Recovery.gd").new()
	bmpt=load("res://scripts/xinba/research/BMPT.gd").new()
	weapon_gate = load("res://scripts/xinba/research/WeaponGate.gd").new()
	cooperates = bool(config.get("cooperativePerformance",true))
	_saved_model = str(cfg.get_value("display","tsf_model_f4","f4"))
	side_script=load("res://scripts/xinba/research/CAWS.gd")
	side_script.register_caws()
	get_tree().node_added.connect(_added)
	started = true
	print("Research | ready ",available.size()," TSFs | owned ",account.data.owned.size()," | sorties ",account.data.count," | save ",account.issue)

var _saved_model := "f4"
var _refresh_ledger := 0.0
# WATCH is chosen at launch. F6 can return control to a watcher, while a
# pilot lost during a normal sortie may use the free camera and still earn XP.
var _xb_watch_only := false

static func _xb_launched_watching(scene) -> bool:
	var mission = scene.get("mission_data")
	if not mission is Dictionary: return false
	var op = mission.get("game_operation")
	if not op is Dictionary: return false
	if op.get("watch") == true: return true
	var camera = scene.get("free_cam")
	return is_instance_valid(camera) and camera.get("along") == true

var _payout_frame := -1

func _ready() -> void:
	if not started: return
	var pilots:=get_node_or_null("/root/Pilots")
	if is_instance_valid(pilots) and not pilots.is_node_ready():await pilots.ready
	if not account.bind_native(pilots,root_dir):
		push_warning("Research | account unavailable, companion suspended: "+str(account.issue))
		started=false
		if get_tree().node_added.is_connected(_added):get_tree().node_added.disconnect(_added)
		return
	print("Research | native ledger, owned ",account.data.owned.size()," TSFs")
	attack_bonus.account=account
	side_script.describe_caws(account.data.en)
	weapon_gate.setup(self)
	if account.installed.has(_saved_model) and models.known(_saved_model) and not account.locked(_saved_model) and models.style_default == "f4":
		models.style_default = _saved_model
	_guard()
	var layout = load("res://scripts/xinba/research/Board.gd")
	if not layout or not layout.can_instantiate():
		started = false
		get_tree().node_added.disconnect(_added)
		return
	rack_ui = load("res://scripts/xinba/research/RackController.gd").new()
	rack_ui.setup(self)
	quad=load("res://scripts/xinba/research/Quad.gd").new(self)
	center_jet=load("res://scripts/xinba/research/CenterJet.gd").new()
	print("Research | weapons ",account.gun_installed.size()," loaded | ",account.gun_count()," owned")
	original_paint = load("res://scripts/xinba/research/OriginalPaint.gd").new()
	hulls=load("res://scripts/xinba/research/Hull.gd").new()
	hulls.init(config.heights)
	soviet=preload("res://scripts/xinba/research/SovietRack.gd").new()
	soviet.name="SovietRack"
	add_child(soviet)
	tally=load("res://scripts/xinba/research/Tally.gd").new()
	ammunition=load("res://scripts/xinba/research/Ammo.gd").new()
	var special=load("res://scripts/xinba/research/SpecialWeapons.gd").new()
	special.name="SpecialWeapons"
	add_child(special)
	var link20=preload("res://scripts/xinba/research/J20Link.gd").new()
	link20.name="J20Link"
	add_child(link20)
	var sync20=preload("res://scripts/xinba/research/J20Net.gd").new()
	sync20.name="J20Net"
	add_child(sync20)
	_boot_sonic.call_deferred()
	_boot_light.call_deferred()
	board = layout.new()
	board.host = self
	add_child(board)
	var wing_fit = preload("res://scripts/xinba/research/WingFit.gd").new()
	wing_fit.name = "WingFit"
	add_child(wing_fit)
	wing_fit.setup(self)
	if account.installed.has(account.FOIL_MODEL):
		var foil:=preload("res://scripts/xinba/research/Foil.gd").new()
		foil.name="Foil"
		add_child(foil)
	# Unassigned traits must not poll inputs or scan combat scenes.
	for record in account.fleet.balance.roster.values():
		if record.get("special","")=="cocoon":
			var cocoon:=preload("res://scripts/xinba/research/Cocoon.gd").new()
			cocoon.name="Cocoon"
			add_child(cocoon)
			break
	var tac_input:=preload("res://scripts/xinba/research/TacInput.gd").new()
	tac_input.name="TacInput"
	add_child(tac_input)
	var tac_orders:=preload("res://scripts/xinba/research/TacOrders.gd").new()
	tac_orders.name="TacOrders"
	add_child(tac_orders)
	set_process(true)

func _added(n: Node) -> void:
	var script=n.get_script()
	if script==null:
		if n is MeshInstance3D:blades.added(n)
		if not n is Button:return
	if script!=null and n is MeshInstance3D:blades.added(n)
	if hulls and n is Node3D and n.has_method("style_id") and n.has_method("repaint"):
		preload("res://scripts/xinba/research/Actv.gd").prepare(account,n)
		bmpt.prepare(n)
		hulls.track(n)
	if n is Button:
		if n.name in [&"Opt_p87",&"Opt_aux_t87"]:
			_player_pylons.call_deferred(weakref(n))
		if str(n.name).begins_with("Opt_aux_"):
			_limit_aux.call_deferred(weakref(n))
		if n.has_meta("research_key"): return
		if n is OptionButton:
			_track_picker.call_deferred(weakref(n))
		else:
			for item in n.pressed.get_connections():
				var cb: Callable = item.callable
				if cb.get_method() == &"_preset" and cb.get_bound_arguments_count() == 1:
					var ed = cb.get_object()
					if ed is Control and ed.get_script() == preload("res://scripts/loadout_editor.gd"):
						n.pressed.disconnect(cb)
						n.pressed.connect(_paint_preset.bind(ed, cb.get_bound_arguments()[0]))
						break
				if str(cb.get_method()) == "_pick_machine" and cb.get_bound_arguments_count() == 1:
					var k := str(cb.get_bound_arguments()[0])
					if account.entries.has(account.key_for(k)):
						n.set_meta("research_key",k)
						n.set_meta("research_text",n.text)
						gates.append(weakref(n))
						_gate(n)
						var column := n.get_parent()
						if not column.has_meta("xinba_machine_list"):
							column.set_meta("xinba_machine_list",true)
							_fit_hangar.call_deferred(weakref(column))
					break
	elif n is Control and n.get_script()==preload("res://scripts/equipment_picker.gd"):
		n.visibility_changed.connect(_picker_visibility.bind(weakref(n)))
		_picker_visibility.call_deferred(weakref(n))
	elif n is Control and n.has_method("_pick_machine") and n.has_method("_rebuild_model"):
		var ref: WeakRef = weakref(n)
		editors.append(ref)
		hulls.editor.call_deferred(ref)
		if not n.visibility_changed.is_connected(board.queue_redraw):
			n.visibility_changed.connect(board.queue_redraw)
		n.tree_exited.connect(_forget_editor.bind(ref),CONNECT_ONE_SHOT)
		board.queue_redraw()
	elif n.get_parent() == get_tree().root and n.has_method("my_tsf"):
		_guard()

func _forget_editor(ref: WeakRef) -> void:
	# Detach even when the editor is pooled and remains a valid object.
	editors.erase(ref)
	if is_instance_valid(board): board.queue_redraw()

func _gate(b: Button) -> void:
	var k := str(b.get_meta("research_key"))
	var lock: bool = account.locked(k)
	if k=="bmpt": b.visible=account.allowed(k)
	b.disabled = lock
	b.text = "？？？" if account.classified(k) else ("[F8]  " if lock else "")+str(b.get_meta("research_text"))
	b.tooltip_text = _lock_hint() if lock else ""

func _lock_hint() -> String:
	return "F8   Unlock in Research" if account.data.en else "F8   研发解锁"

func refresh_language() -> void:
	if side_script:side_script.describe_caws(account.data.en)
	# Only update injected text. Rebuilding a native editor would also close
	# its current picker and discard any in-progress selection.
	for ref in gates:
		var b = ref.get_ref()
		if is_instance_valid(b) and b is Button and b.has_meta("research_key"):
			b.tooltip_text = _lock_hint() if account.locked(str(b.get_meta("research_key"))) else ""
	if rack_ui and rack_ui.has_method("refresh_language"):
		rack_ui.refresh_language()

func _fit_hangar(ref: WeakRef) -> void:
	# The stock machine list grows beyond the window with a full roster.
	# Keep its own buttons and put only this list in a viewport.
	var box = ref.get_ref()
	if not is_instance_valid(box) or not box.is_inside_tree() or not box is VBoxContainer or box.get_child_count()<7: return
	var parent: Node = box.get_parent()
	if not parent is VBoxContainer: return
	var index: int = box.get_index()
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(315,181)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	parent.add_child(scroll)
	parent.move_child(scroll,index)
	box.reparent(scroll,false)
	var machine_editor:Control
	for editor in editors:
		var ed = editor.get_ref()
		if is_instance_valid(ed) and ed.is_ancestor_of(scroll):
			machine_editor=ed
			if ed.has_method("_style_bar"): ed.call("_style_bar",scroll.get_v_scroll_bar())
			if ed.has_method("_layout"): ed.call_deferred("_layout")
			break

	# Stock rebuilds this list on every change, including weapon selection.
	# Reuse the old offset and move only far enough to show a new TSF.
	var selected:=str(models.style_default)
	await get_tree().process_frame
	if not is_instance_valid(scroll) or not scroll.is_inside_tree() or not is_instance_valid(box):return
	if not is_instance_valid(machine_editor) or str(models.style_default)!=selected:return
	var fitted:Control
	if machine_editor.get_meta(&"xb_last_tsf","")!=selected:
		for option in box.get_children():
			if option is Button and option.get_meta("research_key","")==selected:
				fitted=option
				break
	machine_editor.set_meta(&"xb_last_tsf",selected)
	_restore_list(scroll,int(machine_editor.get_meta(&"xb_tsf_scroll",0)),fitted)
	machine_editor.set_meta(&"xb_tsf_scroll",scroll.scroll_vertical)
	scroll.get_v_scroll_bar().value_changed.connect(func(value):
		if is_instance_valid(machine_editor) and scroll.is_inside_tree():
			machine_editor.set_meta(&"xb_tsf_scroll",int(value)))

func _track_picker(ref: WeakRef) -> void:
	var b = ref.get_ref()
	if not is_instance_valid(b) or b.item_count < 3: return
	var match_ids := {}
	for i in b.item_count:
		var label := str(b.get_item_text(i)).to_upper()
		if "F-15J" in label or "KAGEROU" in label or "阳炎" in label: match_ids[i] = "f15"
		elif "SHIRANUI" in label or "不知火" in label: match_ids[i] = "t94"
		elif label.begins_with("A-10C") or label.begins_with("A10C"):match_ids[i]="a10c"
		elif label.begins_with("A-10") or label.begins_with("A10 ") or label in ["A10","A10K"] or "雷电 II" in label:match_ids[i]="a10k"
		for k in config.models:
			if account.installed.has(k) and label == str(registry.name_of(k)).to_upper(): match_ids[i] = k
	if match_ids.size() < 2 and not match_ids.values().has("bmpt"): return
	b.set_meta("research_picker",match_ids)
	b.set_meta("original_items",Array(range(b.item_count)).map(func(i):return b.get_item_text(i)))
	gates.append(ref)
	_picker(b)

func _picker(b: OptionButton) -> void:
	var pairs: Dictionary = b.get_meta("research_picker")
	for i in pairs:
		if i < b.item_count:
			b.set_item_disabled(i,account.locked(pairs[i]))
			b.set_item_text(i,"？？？" if account.classified(pairs[i]) else str(b.get_meta("original_items")[i]))

func _guard() -> void:
	var id := str(models.style_default)
	if account.locked(id):
		if account.locked(last_machine) or not models.known(last_machine):last_machine="f4"
		if account.key_for(id)=="a10k" and game.has_method("set_tsf_model"):
			for ref in editors:
				var ed=ref.get_ref()
				if is_instance_valid(ed) and ed.is_inside_tree() and is_instance_valid(ed.get("mech")):
					if account.key_for(ed.mech.style_id())=="a10k":ed.call("_pick_machine",last_machine)
			if str(models.style_default)!=last_machine:game.set_tsf_model(last_machine)
		models.style_default = last_machine
		if board: board.notify_lock(account.key_for(id))
	elif models.known(id):
		last_machine = id

func refresh_gates() -> void:
	if weapon_gate: weapon_gate.refresh()
	gates = gates.filter(func(ref):return is_instance_valid(ref.get_ref()))
	for ref in gates:
		var n = ref.get_ref()
		if n is OptionButton: _picker(n)
		elif n is Button: _gate(n)

func in_hangar() -> bool:
	for ref in editors:
		var ed = ref.get_ref()
		if is_instance_valid(ed) and ed.is_visible_in_tree(): return true
	return false

func select_aircraft(k: String) -> bool:
	if combat or not account.allowed(k) or account.locked(k) or not models.known(k): return false
	editors = editors.filter(func(ref):return is_instance_valid(ref.get_ref()))
	for ref in editors:
		var ed = ref.get_ref()
		if ed.is_visible_in_tree():
			ed.call("_pick_machine",k)
			break
	if models.style_default != k: game.call("set_tsf_model",k)
	_guard()
	return models.style_default == k

func apply_profile(k: String, profile: Dictionary) -> Dictionary:
	if not started: return profile
	return account.tune(k,profile)

func profile(k: String) -> Dictionary:
	var perf := get_node_or_null("/root/Xinba/FrameStats")
	if perf and perf.get("_profiles") is Dictionary and perf.get("_profiles").has(k):
		return apply_profile(k,perf.get("_profiles")[k])
	return config.profiles.get(k,{})

const TestRange=preload("res://scripts/xinba/research/TestRange.gd")
var range_filter=TestRange.new()
static func _xb_report_mission(mission:Dictionary)->bool:
	if TestRange.is_range(mission):return false
	if mission.is_empty():return false
	for flag in ["dev","tutorial","intro","simulation","training","debug","test"]:
		if mission.get(flag) is bool and mission[flag]:return false
	if str(mission.get("category","")).to_lower() in ["training","test","debug","tutorial"]:return false
	var id:=str(mission.get("id",""))
	return not (id=="training" or id.begins_with("training_") or id.begins_with("dev/") or id in ["dev_frontline","dev_allies","dev_allies_overrun","dev_allies_stress"])

# Consider bonus eligibility only after the mission has supplied a graded report.
func _xb_personal_report(scene, actor) -> bool:
	if not is_instance_valid(actor) or not is_instance_valid(net):return false
	if net.my_slot <= 0 or actor.slot != net.my_slot:return false
	if net.online() and not net.roster.has(net.my_slot):return false
	var m = scene.get("mission_data")
	if not m is Dictionary or not _xb_report_mission(m):return false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--debug-scene="):return false
	if not m.has("game_operation"):
		var kit = preload("res://scripts/debug_scenes.gd")
		if not kit.scene_of(str(m.get("id",""))).is_empty():return false
	return true

func _process(dt: float) -> void:
	if not started or not is_instance_valid(board):return
	var scene := get_tree().current_scene
	if not is_instance_valid(scene): return
	_guard()
	var in_play := scene.has_method("my_tsf")
	var id := scene.get_instance_id()
	if sortie != id:
		sortie = id
		if scene.scene_file_path=="res://scenes/chibi_lobby.tscn":
			var badges=preload("res://scripts/xinba/research/BriefReady.gd").new()
			badges.name="XBBriefReady"
			badges.host=self
			scene.add_child(badges)
		token = str(Time.get_unix_time_from_system())+"-"+str(id)+"-"+str(Time.get_ticks_usec())
		paid = false
		_xb_watch_only = false
		results = false
		combat = in_play
		xb_wait=0.
		if combat:
			range_filter.start(scene)
			account.begin_sortie()
		board.transition()
		_delay = 0.0
	original_paint.update(self,scene)
	hulls.update(scene.get("player_model") if combat else null)
	if combat and is_instance_valid(scene.get("player_model")):
		var panel_hud=scene.get("hud")
		if is_instance_valid(panel_hud) and panel_hud.is_node_ready() and is_instance_valid(scene.get("weapons")):
			quad.guns.instrument(scene,self,panel_hud)
		if is_instance_valid(panel_hud) and panel_hud.is_node_ready() and (not is_instance_valid(wing_panel) or wing_panel.get_parent()!=panel_hud):
			wing_panel=preload("res://scripts/xinba/research/WingPanel.gd").new()
			wing_panel.setup(self,scene,panel_hud)
		hulls._apply(scene.player_model,true)
		detail_paint.apply_model(self,scene.player_model)
		if bmpt.active(scene.player_model):bmpt.cabin(scene)
		elif bmpt.T4.mounted(scene.player_model):bmpt.T4.cabin(scene)
	for ref in editors:
		var e=ref.get_ref()
		if is_instance_valid(e) and is_instance_valid(e.mech):
			hulls._apply(e.mech,true)
			hulls.fit(e)
			detail_paint.tick(self,e)
	if not editors.is_empty():
		rack_ui.captions.call_deferred()
	quad.update(scene,dt)
	board.put_away(not combat and scene.has_method("corner_taken") and scene.corner_taken() and not in_hangar())
	if not combat:
		_refresh_ledger-=dt
		if _refresh_ledger<=0.0:
			_refresh_ledger=0.20
			if account.sync_native():
				refresh_gates()
				board._sync_bmpt()
				board.queue_redraw()
		_delay -= dt
		if _delay <= 0:
			_delay = 2.0
			if gates.size() > 160: gates = gates.filter(func(ref):return is_instance_valid(ref.get_ref()))
		return
	if paid: return
	_xb_watch_only = _xb_watch_only or _xb_launched_watching(scene)
	range_filter.observe(scene)
	var hud = scene.get("hud")
	if not is_instance_valid(hud): return
	var rows: Variant = hud.get("results")
	if not rows is Array or rows.is_empty(): return
	if not results:
		results = true
		_payout_frame = Engine.get_process_frames()
	# Account changes and the HUD may arrive on different frames.
	if account.read_only or _xb_watch_only:
		paid=true
		board.transition()
		return
	if Engine.get_process_frames()<=_payout_frame+1:return
	if range_filter.observe(scene,true):
		# Give the stock award call time to finish, on both host and client.
		xb_wait+=minf(dt,.10)
		if xb_wait<.35:return
		if account.skip_range() or not account.issue.is_empty():
			paid=true
			print("Research | Testing - report only, no XB currency")
			board.transition()
		return
	# Ignore synthetic UI samples, training and spectating. Only the final personal row pays.
	if scene.get("training") != null or Array(OS.get_cmdline_user_args()).any(func(a):return a.begins_with("--debrieftest=")):
		paid = true
		board.transition()
		return
	if tally and tally.scene==scene:tally.tick(get_node("SpecialWeapons").coop)
	# Grade is the objective verdict shown by NDIV, independent of the
	# campaign letter or the route flown on withdrawal.
	var grade=hud.get("grade")
	if not grade is Dictionary or not grade.get("completed") is bool:return
	var actor=scene.get("player")
	var rescued:bool=is_instance_valid(actor) and actor.get("pod_saved")==true
	var counts:Array=tally.totals.get(net.my_slot,[0,0,0,0,0,0,0]).duplicate()
	var slot_stats:Dictionary=game.stats.get(net.my_slot,{})
	for i in 4:
		var stat:String=["warriors","tanks","grapplers","destroyers"][i]
		if slot_stats.has(stat):counts[i]=int(slot_stats[stat])
	var extra:bool=_xb_personal_report(scene, actor)
	if extra:
		# Native pay and co-op class totals can arrive after the HUD.
		xb_wait+=minf(dt,.10)
		if xb_wait<.35:return
		for i in [4,5,6]:
			var label:String=["forts","lasers","heavy_lasers"][i-4]
			if slot_stats.has(label):counts[i]=maxi(counts[i],int(slot_stats[label]))
	if account.settle(rows,int(net.get("my_slot")),token,counts,grade.completed,rescued,extra):
		paid = true
		print("Research | debrief ",account.data.last)
		board.transition()
	elif not account.issue.is_empty():
		paid = true
		board.transition()

var attack_bonus=preload("res://scripts/xinba/research/AttackBonus.gd").new()
func _physics_process(_delta: float) -> void:
	if not started or not rack_ui: return
	var sc := get_tree().current_scene
	if is_instance_valid(sc) and sc.has_method("my_tsf"):
		if sc.is_node_ready() and is_instance_valid(sc.get("swarm")):
			attack_bonus.tick(sc,_delta)
			tally.start(self,sc)
			tally.tick(get_node("SpecialWeapons").coop)
		var w=sc.get("weapons")
		if is_instance_valid(w) and w.has_method("xb_fit"):w.xb_fit()
		rack_ui.tick(sc)
		handgear.finish(self,sc,w)
		fit.sync(self,sc,w)
		carry.sync(self,sc,w)
		handgear.prepare(self,sc,w,_delta)
		quad.physics(sc,_delta)
		if sc.is_node_ready() and is_instance_valid(sc.get("player")):
			center_jet.tick(sc,get_node("SpecialWeapons").coop,_delta)
			var hud=sc.get("hud")
			var ending:bool=results or (is_instance_valid(hud) and hud.get("results") is Array and not hud.results.is_empty())
			if ending:
				if recovery.sid:recovery.reset()
			else:recovery.tick(sc,_delta,get_node("SpecialWeapons").coop,account.data.en)
	elif recovery.sid:recovery.reset()

func _boot_sonic() -> void:
	if not started or get_node_or_null("/root/XinbaSonic")!=null:return
	var sonic=load("res://scripts/xinba/sonic/Sonic.gd").new()
	sonic.name="XinbaSonic"
	sonic.process_mode=Node.PROCESS_MODE_PAUSABLE
	add_child(sonic)


# Keep scroll offsets on the editor instance, never in pilot or loadout data.
# Both native lists have a single VBox/Grid child. Child coordinates stay valid
# even before the scroll bar's new value has propagated to the canvas.
func _restore_list(scroll:ScrollContainer,offset:int,item:Control)->void:
	var page:=int(scroll.get_v_scroll_bar().page)
	if page>0 and is_instance_valid(item) and item.is_visible_in_tree():
		var top:=floori(item.position.y)
		var bottom:=ceili(item.position.y+item.size.y)
		offset=clampi(offset,maxi(0,bottom-page),top)
	scroll.scroll_vertical=offset

func _picker_visibility(ref:WeakRef)->void:
	var picker=ref.get_ref()
	if not is_instance_valid(picker) or not is_instance_valid(picker.E):return
	var slot:=str(picker.slot)
	if slot not in ["hand_l","hand_r","pylon_l","pylon_r","aux_l","aux_r","rack"]:return
	var key:=StringName("xb_scroll_"+slot)
	if not picker.visible:
		if is_instance_valid(picker._scroll) and picker._tab=="all" and picker._search.text=="":
			picker.E.set_meta(key,picker._scroll.scroll_vertical)
		return
	await get_tree().process_frame
	# The native picker positions its fitted tile on the same frame.
	# Run after that callback so the two offsets cannot be added together.
	_restore_picker.call_deferred(ref,slot,key)

func _restore_picker(ref:WeakRef,slot:String,key:StringName)->void:
	var picker=ref.get_ref()
	if not is_instance_valid(picker) or not picker.is_visible_in_tree() or picker.slot!=slot:return
	if picker._tab!="all" or picker._search.text!="" or not is_instance_valid(picker.E):return
	var fitted:Control
	for row in picker._rows:
		if row.e.current:
			fitted=row.tile
			break
	_restore_list(picker._scroll,int(picker.E.get_meta(key,0)),fitted)


# Filter only the player editor's choices. The standard pylon's p87 and
# auxiliary t87 are separate entries from pg:type87v3 and aux:type87v3.
# Let the native picker rebuild counts, search, favourites and focus together.
func _player_pylons(ref:WeakRef)->void:
	var tile=ref.get_ref()
	if not is_instance_valid(tile) or not tile.is_inside_tree() or tile.is_queued_for_deletion():return
	var picker=tile.get_parent()
	while picker and picker.get_script()!=preload("res://scripts/equipment_picker.gd"):
		picker=picker.get_parent()
	if not picker or not picker.visible or not is_instance_valid(picker.E):return
	var slot:=str(picker.slot)
	if slot not in ["pylon_l","pylon_r","aux_l","aux_r"]:return
	var hidden:="t87" if slot.begins_with("aux_") else "p87"
	var entries:=[]
	for row in picker._rows:
		if row.e.id!=hidden:entries.append(row.e)
	if entries.size()!=picker._rows.size():
		picker.open(slot,[picker._title.text,picker._title_jp.text],entries,true)

func _limit_aux(ref:WeakRef):
	var b=ref.get_ref()
	if not is_instance_valid(b) or not b.is_inside_tree():return
	var id:=str(b.name).trim_prefix("Opt_aux_")
	if id in ["same","empty","t87","amws120"] or account.gun_defs.get(id,{}).get("dual",false):return
	for handle in editors:
		var ed=handle.get_ref()
		if is_instance_valid(ed) and ed.is_visible_in_tree() and is_instance_valid(ed.mech) and ed.mech.style_id()=="t94p3":
			b.disabled=true
			b.tooltip_text="Dual guns only" if account.data.en else "内挂仅限双管炮"
			return

func _boot_light() -> void:
	if not started or get_node_or_null("/root/XinbaLight")!=null:return
	var script=load("res://scripts/xinba/light/Light.gd")
	if not script or not script.can_instantiate():return
	var light=script.new()
	light.name="XinbaLight"
	light.process_mode=Node.PROCESS_MODE_PAUSABLE
	get_tree().root.add_child(light)

# Native presets rebuild the livery from scratch and lose pylon_guns.
# Use the live fit at click time so the editor, preview and save all receive
# the same loadout in the one native _apply call.
func _paint_preset(ed, index: int) -> void:
	var coat: Dictionary = ed.liv.duplicate(true)
	var preset: Dictionary = Livery.normalize(Livery.PRESETS[index][1])
	for key in ["main", "trim", "accent", "pattern", "decals"]:
		coat[key] = preset[key]
	ed._apply(coat)

