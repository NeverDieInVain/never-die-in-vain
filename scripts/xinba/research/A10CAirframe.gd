extends RefCounted
## The custom TSF schema in 0.7.10 only accepts three placeholder bases.
## Bind this entry to the installed game before any editors or pilots are built.
static func install(models, registry) -> void:
	if not registry.has("a10c") or not models.in_build("a10k"): return
	var entry: Dictionary = registry.entry("a10c")
	var donor = models.new(Color.WHITE, Color.BLACK, false, {}, 4, "a10k")
	if donor.style_id() == "a10k" and not donor.rig.is_empty():
		entry.base = "a10k"
		entry.rig = donor.rig.duplicate(true)
		# Save UVs from the same stock model used for this rig, before free().
		# Weapon hands are rendered separately from the 21 armour parts.
		_bake_uv.clear()
		for piece in donor._part_mis + donor.style_state.get("finger_mis",[]):
			if not is_instance_valid(piece) or not piece.mesh is ArrayMesh:continue
			if piece.mesh.get_surface_count()!=1:continue
			var a:Array=piece.mesh.surface_get_arrays(0)
			if a[Mesh.ARRAY_TEX_UV] is PackedVector2Array:
				_bake_uv[hash(a[Mesh.ARRAY_VERTEX])]=[a[Mesh.ARRAY_VERTEX],a[Mesh.ARRAY_INDEX],a[Mesh.ARRAY_TEX_UV]]

		# The donor predates the custom manifest. Reapply the parsed cockpit
		# setting on the private A-10C rig before native body construction.
		if entry.get("cockpit_hide", false):
			entry.rig.cockpit_hide = true
	donor.free()

# 0.7.12 projects custom TSFs into tiled UVs. The borrowed A-10 material
# still reads its own baked atlas there. Repair only an exact topology match,
# on a private copy, once per new mesh. Keep the native camo and brush data.
static var _bake_uv:Dictionary={}
const UV_STAMP:=&"_xb_a10c_uv"

static func fit_uv(m)->void:
	if _bake_uv.is_empty():return
	_fit(m,m._part_mis)
	_fit(m,m.style_state.get("finger_mis",[]))

static func _fit(m,parts:Array)->void:
	for piece in parts:
		if not is_instance_valid(piece) or not piece.mesh is ArrayMesh:continue
		var src:ArrayMesh=piece.mesh
		if piece.get_meta(UV_STAMP,0)==src.get_instance_id():continue
		piece.set_meta(UV_STAMP,src.get_instance_id())
		if src.get_surface_count()!=1 or src.get_blend_shape_count()!=0:continue
		var a:=src.surface_get_arrays(0)
		var original:Array=_bake_uv.get(hash(a[Mesh.ARRAY_VERTEX]),[])
		if original.is_empty() or a[Mesh.ARRAY_VERTEX]!=original[0] or a[Mesh.ARRAY_INDEX]!=original[1]:continue
		if a[Mesh.ARRAY_TEX_UV]==original[2]:continue
		a[Mesh.ARRAY_TEX_UV]=original[2]
		var out:=ArrayMesh.new()
		out.add_surface_from_arrays(src.surface_get_primitive_type(0),a,[],{},src.surface_get_format(0))
		if out.get_surface_count()!=1:continue
		out.surface_set_material(0,src.surface_get_material(0))
		piece.mesh=out
		piece.set_meta(UV_STAMP,out.get_instance_id())
		# OriginalPaint restores only the exact mesh it installed.
		for row in m.get_meta(&"_xinba_original_paint",[]):
			if row[2]==src and row[0].get_ref()==piece:
				row[2]=out
				break


# Work on private vertex colours only. No edits to the shared A-10K geometry,
# deforming parts, cockpit, emissive decals, attachment points or materials.
static func coat(painter, m, piece, palette: Dictionary, target: Dictionary, cache: Dictionary) -> ArrayMesh:
	var source: ArrayMesh = piece.mesh
	var upper: bool = m.torso.is_ancestor_of(piece)
	var chest: bool = piece.get_parent() == m.torso
	var key := "upper" if upper else "lower"
	if not cache.has(key): cache[key] = {}
	# In a solid livery the source often assigns one identical RGB to both
	# channels. Separate the upper surfaces from the lighter undersides by part.
	var colors := target.duplicate()
	if upper: colors.lt = target.lo
	else: colors.lo = target.lt
	return painter._copy(source, palette, colors, cache[key], chest)

static func shade_nose(a: Array, colors: PackedColorArray, coat_color: Color) -> void:
	var vertices: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals = a[Mesh.ARRAY_NORMAL]
	if not normals is PackedVector3Array or normals.size() != vertices.size(): return
	var dark := Color("464e56")
	var matte := Color("2d333a")
	for i in vertices.size():
		var p := vertices[i]
		if p.z > -0.18 or absf(p.x) > 1.35: continue
		var c := colors[i]
		if c.a < 0.98 or not c.is_equal_approx(coat_color): continue
		if p.y >= 3.20 and normals[i].y > 0.90:
			colors[i] = Color(matte, c.a)
		elif p.z <= -2.143:
			colors[i] = Color(dark, c.a)

# The stock editor may already have the desired swatch selected. A click
# then doesn't change the livery dictionary, and the grey overlay used to
# keep hiding it. Offer a direct switch inside that editor and handle a
# swatch/preset press even when it re-selects the current colour.
var _switch:WeakRef
func offer_custom(host,ed,painter)->void:
	var btn=_switch.get_ref() if _switch else null
	if not is_instance_valid(btn) or not ed.is_ancestor_of(btn) or not btn.is_visible_in_tree():
		var panel:VBoxContainer
		var example:Button
		for grid in ed.find_children("*","GridContainer",true,false):
			if not grid.is_visible_in_tree() or grid.get_child_count()<2:continue
			var sample=grid.get_child(0)
			if not sample is Button:continue
			if grid.columns==2 and sample.text!="":example=sample
			if grid.columns>=4 and sample.text=="" and grid.get_parent() is VBoxContainer:
				panel=grid.get_parent()
		if not panel or not example:return
		btn=example.duplicate(Node.DUPLICATE_USE_INSTANTIATION)
		btn.name="XbA10Paint"
		btn.toggle_mode=false
		btn.disabled=false
		btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_toggle.bind(weakref(ed),weakref(host)))
		for opt in ed.find_children("*","Button",true,false):
			if not opt.is_visible_in_tree():continue
			if opt.get_parent() is GridContainer or opt.get_parent() is HFlowContainer or (opt.get_parent() is HBoxContainer and opt.text=="" and opt.get_child_count()==0):
				var pick:=_custom.bind(weakref(ed),weakref(host))
				opt.pressed.connect(pick)
		panel.add_child(btn)
		_switch=weakref(btn)
	btn.text=host.board._t("A-10C  ·  使用自定义涂装","A-10C  ·  USE CUSTOM PAINT") if painter.active("a10c") else host.board._t("A-10C  ·  使用双色灰","A-10C  ·  TWO-TONE GREY")

func _custom(editor:WeakRef,xp:WeakRef)->void:
	var host=xp.get_ref()
	if host and host.original_paint.active("a10c"):_toggle(editor,xp)

func _toggle(editor:WeakRef,xp:WeakRef)->void:
	var ed=editor.get_ref()
	var host=xp.get_ref()
	if not is_instance_valid(host) or not is_instance_valid(ed) or not is_instance_valid(ed.mech) or ed.mech.style_id()!="a10c":return
	var painter=host.original_paint
	var was_active:bool=painter.active("a10c")
	host.detail_paint._restore(ed.mech)
	painter._restore(ed.mech)
	if not painter.toggle("a10c"):push_warning("A-10C paint preference could not be saved")
	# An F8 factory reset explicitly saved the stock values in the
	# pilot record. Recover their previous palette on the manual switch.
	if was_active and painter.matches("a10c",ed.liv) and painter.prefs.has_section_key("carry","a10c"):
		painter._write(host,ed,ed.liv,painter.prefs.get_value("carry","a10c"))
