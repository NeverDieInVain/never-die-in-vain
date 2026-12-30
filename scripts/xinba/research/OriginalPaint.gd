extends RefCounted
## Previews use private geometry. Only an explicit reset commits the paint to NDIV.
const FILE := "user://Xinba_OriginalPaint_400.cfg"
const PAINT := {
	"m78":{"lt":"9aa0ab","dk":"40434f","fr":"181822","amber":"db7c35","red":"db0515","visor":"00aaaa","glow":"aa6914","groove":"000000","nose":"8a8e9d","intake":"4f5052","lo":"9aa0ab"},
	"f15actv":{"lt": "bca789", "lo": "9c876d", "dk": "554338", "fr": "342b29", "groove": "191519", "intake": "32282a", "red": "bf2217", "glow": "ffbb57", "visor": "fc7426"},
	"f47":{"lt": "3b424c", "lo": "56585f", "dk": "56585f", "fr": "212831", "red": "aa4e27", "glow": "00a5aa", "visor": "00a5aa"},
	"su57_022":{"lt": "41414a", "dk": "2c2c34", "fr": "212129", "groove": "111115", "red": "c9ab83", "intake": "61616c", "glow": "ff6b28", "visor": "ff9456", "lamp": "e7e4db", "amber": "e6c695"},
	"j8":{"lt": "716759", "lo": "635b50", "dk": "3d3733", "fr": "858389", "groove": "1e1e23", "red": "ff302c", "glow": "ff302c", "visor": "ff1418", "amber": "e7861a", "intake": "576369"},
	"fc31":{"lt": "303758", "lo": "2b304c", "dk": "444961", "fr": "272739", "groove": "10141a", "red": "fb271e", "glow": "03e1ff", "visor": "ff3726", "intake": "565862"},
	"a10c":{"lt":"abb3ba","lo":"808b96","dk":"505966","fr":"303840","red":"616c76","glow":"fa572d","visor":"8cd8fb"},
	"t94p3":{"lt":"eeeff4","lo":"e4e6f0","dk":"777b8a","fr":"323344","red":"1848c3","glow":"187dff","visor":"27b0ff"},
	"mig21":{"lt":"848684","lo":"808181","dk":"526062","fr":"202222","red":"a32920","glow":"d25f32","visor":"f06f30"},
	"j10":{"lt":"485057","lo":"383e44","dk":"272d34","fr":"101216","red":"b03227","glow":"58979a","visor":"68ada9"},
	"mig23":{"lt":"b3afad","lo":"91989a","dk":"586f49","fr":"272d2c","red":"a92820","glow":"db7329","visor":"e87029"},
	"su27":{"lt":"9ca1a3","lo":"828485","dk":"504b49","fr":"282628","red":"bb3027","glow":"df671d","visor":"e97422"},
	"su30t4":{"lt": "a8b8bf", "lo": "7e919e", "dk": "5c6875", "fr": "313644", "red": "ae3025", "glow": "e7ed57", "visor": "f7f382"},
	"su37m2":{"lt":"8393a7","lo":"646e7b","dk":"999896","fr":"342e3a","red":"b63228","glow":"e34414","visor":"f05a1e"},
	"su37ub":{"lt":"82808b","lo":"605a65","dk":"9b999f","fr":"28272c","red":"b73127","glow":"e34a18","visor":"ef5a1e"},
	"f4usa":{"lt":"697384","lo":"5c6678","dk":"414758","fr":"343647","red":"bad4dc","glow":"55baa9","visor":"69ceb9"},
	"f15us":{"lt":"878a89","lo":"707276","dk":"55555b","fr":"292829","red":"db5a20","glow":"f27917","visor":"f7851f"},
	"f15e":{"lt":"717570","lo":"626560","dk":"393a37","fr":"282622","red":"c74618","glow":"e66912","visor":"f28224"},
	"f18e":{"lt":"a69690","lo":"887976","dk":"483e40","fr":"2a2326","red":"eebe16","glow":"f7da38","visor":"ffc728"},
	"f14":{"lt":"a49491","lo":"93837f","dk":"403338","fr":"22191b","red":"e3ba0b","glow":"f4d40a","visor":"f0cb13"},
	"f16w":{"lt":"999c9f","lo":"898b8d","dk":"474839","fr":"17201d","red":"b82521","glow":"dbb320","visor":"ebc231"},
	"f22a":{"lt":"747d6c","lo":"656f64","dk":"33303c","fr":"25232a","red":"ddddda","glow":"46aaa9","visor":"477b7d"},
	"f5":{"lt":"8b8b8c","lo":"787678","dk":"575152","fr":"292625","red":"d5d4d7","glow":"78b5aa","visor":"8bc8bd"},
	"yf23":{"lt":"605950","lo":"554e44","dk":"302d26","fr":"191b18","red":"922c39","glow":"95c83b","visor":"a3d542"},
	"ef2000":{"lt":"bcbec4","lo":"a8a8ac","dk":"535246","fr":"26272b","red":"a52220","glow":"79c0b8","visor":"67bab1"},
	"lavi":{"lt":"b5afa2","lo":"a09a90","dk":"383944","fr":"202329","red":"c62236","glow":"469296","visor":"60b3b0"},
	"f4":{"lt":"5a5956","lo":"58585a","dk":"343538","fr":"1d1f20","red":"962321","glow":"539e97","visor":"46a69d"},
	"f15":{"lt":"6a6162","lo":"615b5b","dk":"373231","fr":"262422","red":"9f1c22","glow":"cf521f","visor":"e55c24"},
	"t94":{"lt":"5a5458","lo":"60575f","dk":"312f34","fr":"232124","red":"813341","glow":"73afb1","visor":"6ca9ae"},
	"t97":{"lt":"4d454e","lo":"4e474f","dk":"2f2930","fr":"1e1920","red":"34303a","glow":"274a7f","visor":"3760a0"},
	"type00a":{"lt":"f7f6fa","lo":"f2f1f5","dk":"97959c","fr":"29292d","red":"7172ac","glow":"6666a9","visor":"616aa8"},
	"type00f":{"lt":"dfc91a","lo":"ddca19","dk":"a46026","fr":"22252a","red":"884e30","glow":"643c79","visor":"76478c"},
	"t941c":{"lt":"c9bfc5","lo":"c6bdc1","dk":"241d2b","fr":"312c33","red":"ca5110","glow":"63a5a7","visor":"6ab5b6"}
}
const META := &"_xinba_original_paint"
var phase3 = preload("res://scripts/xinba/research/Phase3.gd").new()
var prefs := ConfigFile.new()
var previous := {}
var editing := {}
var a10_editor=preload("res://scripts/xinba/research/A10CAirframe.gd").new()

func _init() -> void:
	if FileAccess.file_exists(FILE):
		prefs.load(FILE)

func active(key: String) -> bool:
	return PAINT.has(key) and prefs.get_value("original", key, true) == true

func toggle(key: String) -> bool:
	if not PAINT.has(key): return false
	prefs.set_value("original", key, not active(key))
	prefs.set_value("committed",key,false)
	return prefs.save(FILE) == OK

# NDIV sends three base colours and the camouflage selection to the other pilots.
# Recognise that exact combination on the matching model, not the viewer's preferences.
func _painted(key:String,liv:Dictionary)->bool:
	var brushes=liv.get("paint")
	return brushes is Dictionary and brushes.has(key)

func matches(key:String,liv:Dictionary)->bool:
	if _painted(key,liv):return false
	if not PAINT.has(key) or liv.get("pattern","solid")!="solid":return false
	var p:Dictionary=PAINT[key]
	return liv.get("main")=="#"+p.lt and liv.get("trim")=="#"+p.dk and liv.get("accent")=="#"+p.red and liv.get("lights","red")=="red" and liv.get("accent_trim",true)==true

const FIELDS:=["main","lower","trim","frame","visor","accent","accent_trim","lights","pattern","advanced","parts","palette"]
func _colours(liv:Dictionary)->Dictionary:
	var result:={}
	for field in FIELDS:
		if liv.has(field):result[field]=liv[field]
	return result.duplicate(true)

func _write(host,ed,liv:Dictionary,colours:Dictionary)->void:
	# Preserve everything outside the colour channels, including decals and weapons.
	var coat:=liv.duplicate(true)
	for field in FIELDS:coat.erase(field)
	coat.merge(colours,true)
	if ed!=null:
		editing.erase(ed.get_instance_id())
		host.detail_paint._restore(ed.mech)
		_restore(ed.mech)
		ed._apply(coat,"")
		coat=ed.liv.duplicate(true)
	var pilots=host.get_node_or_null("/root/Pilots")
	if pilots and pilots.has_pilot() and pilots.livery()!=coat:
		pilots.set_livery(coat)
	if host.net.online() and not host.combat:
		host.net.tell_tsf(coat)

func _factory(host,ed,key:String,liv:Dictionary)->void:
	var p:Dictionary=PAINT[key]
	# The stock editor carries one paint scheme between machines. Hand its
	# previous colours back when leaving the explicitly reset airframe.
	if not matches(key,liv):
		prefs.set_value("carry",key,_colours(liv))
	_write(host,ed,liv,{"main":"#"+p.lt,"trim":"#"+p.dk,"accent":"#"+p.red,
		"pattern":"solid","lights":"red","accent_trim":true})

func restore_factory(host,key:String)->bool:
	if not PAINT.has(key) or not host.detail_paint.clear_overrides(key):return false
	prefs.set_value("original",key,true)
	prefs.set_value("committed",key,true)
	var visible:=false
	for ref in host.editors:
		var ed=ref.get_ref()
		if not is_instance_valid(ed):continue
		if is_instance_valid(ed.get("adv")) and ed.adv.has_method("forget_paint"):ed.adv.forget_paint(key)
		if not ed.is_visible_in_tree() or not is_instance_valid(ed.mech):continue
		visible=true
		if ed.mech.style_id()==key:_factory(host,ed,key,ed.liv)
	if not visible and host.models.style_default==key:
		var pilots=host.get_node_or_null("/root/Pilots")
		if pilots and pilots.has_pilot():_factory(host,null,key,pilots.livery())
	return prefs.save(FILE)==OK

func _enter(host,ed,key:String)->void:
	# When F8 was used on a different research card, defer changing the
	# pilot's current equipment until that aircraft is actually selected.
	if prefs.has_section("carry"):
		for old in prefs.get_section_keys("carry"):
			if old!=key and matches(old,ed.liv):
				_write(host,ed,ed.liv,prefs.get_value("carry",old))
				break
	if active(key) and prefs.get_value("committed",key,false) and not _painted(key,ed.liv) and not matches(key,ed.liv):
		_factory(host,ed,key,ed.liv)
		if prefs.save(FILE)!=OK:push_warning("Unable to save paint preference")

func _map(vertex: Color, from: Dictionary, to: Dictionary) -> Color:
	# The alpha byte distinguishes emissive and metallic parts. Preserve it.
	for channel in to:
		if not from.has(channel): continue
		var c: Color = from[channel]
		if (vertex.a < 0.1) != (c.a < 0.1): continue
		if absf(c.r-vertex.r) < .004 and absf(c.g-vertex.g) < .004 and absf(c.b-vertex.b) < .004:
			return Color(Color.from_string(to[channel], vertex), vertex.a)
	return vertex

func _copy(source: ArrayMesh, colors: Dictionary, target: Dictionary, lookup: Dictionary, a10c_nose := false) -> ArrayMesh:
	if source.get_blend_shape_count() != 0 or source.get_surface_count() == 0: return null
	var out := ArrayMesh.new()
	var changed := false
	for i in source.get_surface_count():
		var a := source.surface_get_arrays(i)
		if a[Mesh.ARRAY_COLOR] is PackedColorArray:
			var packed: PackedColorArray = a[Mesh.ARRAY_COLOR]
			for j in packed.size():
				var c := packed[j]
				if not lookup.has(c):
					lookup[c] = _map(c, colors, target)
				if c != lookup[c]:
					changed = true
					packed[j] = lookup[c]
			if a10c_nose:
				preload("res://scripts/xinba/research/A10CAirframe.gd").shade_nose(a, packed, Color(target.lt))
			a[Mesh.ARRAY_COLOR] = packed
		out.add_surface_from_arrays(source.surface_get_primitive_type(i), a, [], {}, source.surface_get_format(i))
		if out.get_surface_count() <= i: return null
		out.surface_set_material(i, source.surface_get_material(i))
	return out if changed else null

func _apply(m, key: String, override := {}, remote_original:=false) -> void:
	if m.has_meta(META): return
	var palette: Dictionary = m.style_state.get("v3_P", {})
	if palette.is_empty() or not m.get("_part_mis") is Array: return
	if key=="t94p3" and (remote_original or active(key) or phase3.solid(m)):
		var inserts:Array=phase3.bind(m,remote_original or active(key),override)
		if not inserts.is_empty():
			m.set_meta(META,inserts)
			return
	var lookup := {}
	var switched := []
	for piece in m._part_mis:
		if not is_instance_valid(piece) or not piece is MeshInstance3D or not piece.mesh is ArrayMesh: continue
		var mesh: ArrayMesh
		if key == "a10c" and override.is_empty():
			mesh = preload("res://scripts/xinba/research/A10CAirframe.gd").coat(self, m, piece, palette, PAINT[key], lookup)
		else:
			mesh = _copy(piece.mesh, palette, PAINT[key] if override.is_empty() else override, lookup)
		if mesh == null: continue
		switched.append([weakref(piece), piece.mesh, mesh])
		piece.mesh = mesh
	if not switched.is_empty(): m.set_meta(META, switched)

func _restore(m) -> void:
	if not is_instance_valid(m) or not m.has_meta(META): return
	for record in m.get_meta(META):
		var n = record[0].get_ref()
		if not is_instance_valid(n): continue
		# The first brush stroke can replace the mesh before we release the
		# Phase 3 atlas. Restore only the bindings we still own, independently.
		if n.mesh == record[2]:
			n.mesh = record[1]
		if record.size() > 4 and n.material_override == record[4]:
			n.material_override = record[3]
	m.remove_meta(META)

func update(host, scene: Node) -> void:
	var now := {}
	var sessions := {}
	if host.combat or not host.editors.is_empty():
		if host.combat:
			var m = scene.get("player_model")
			if is_instance_valid(m) and m.has_method("style_id"):
				var key:String=m.style_id()
				if not _painted(key,m.livery) and (active(key) or (key=="t94p3" and phase3.solid(m))):
					var mid:int=m.get_instance_id()
					now[mid]=previous[mid] if previous.has(mid) else weakref(m)
			var remotes=scene.get("remotes")
			if remotes is Dictionary:
				for slot in remotes:
					var pilot=remotes[slot]
					if not is_instance_valid(pilot):continue
					var hull=pilot.get("model")
					if not is_instance_valid(hull):hull=pilot.get("mech")
					if not is_instance_valid(hull) or not hull.has_method("style_id") or not hull.is_node_ready():continue
					var style:String=hull.style_id()
					if hull.livery is Dictionary and matches(style,hull.livery):
						var rid:int=hull.get_instance_id()
						now[rid]=previous.get(rid) if previous.has(rid) else weakref(hull)
						if not hull.has_meta(META):_apply(hull,style,{},true)
		else:
			for ref in host.editors:
				var ed = ref.get_ref()
				if not is_instance_valid(ed) or not ed.is_visible_in_tree() or not is_instance_valid(ed.mech): continue
				var m = ed.mech
				var key: String = m.style_id()
				var editor_id: int = ed.get_instance_id()
				var last: Array = editing.get(editor_id, [])
				if last.is_empty() or last[0]!=key:
					_enter(host,ed,key)
					m=ed.mech
					if not is_instance_valid(m):continue
				sessions[editor_id]=[key]
				if key=="a10c" and ed.tab=="paint":
					a10_editor.offer_custom(host,ed,self)
				if not PAINT.has(key): continue
				var paint := [key]
				for field in FIELDS:
					paint.append(ed.liv.get(field))
				if active(key) and not last.is_empty() and last[0] == key and last != paint:
					toggle(key)
				sessions[editor_id] = paint.duplicate(true)
				# 0.7.9 isolates each model natively. Use the same reversible paint as in a sortie.
				if not _painted(key,ed.liv) and (active(key) or (key=="t94p3" and phase3.solid(m))): now[m.get_instance_id()] = weakref(m)
	for id in previous:
		if not now.has(id):
			var old=previous[id].get_ref()
			# Unwind custom detail strokes first, or their stored base
			# would keep the factory coat when the user changes paint.
			if is_instance_valid(old) and old.style_id()=="a10c":
				host.detail_paint._restore(old)
			_restore(old)
	for id in now:
		var m = now[id].get_ref()
		if is_instance_valid(m) and not m.has_meta(META): _apply(m, m.style_id())
	previous = now
	editing = sessions
