class_name MechT89
extends RefCounted
## The Type-89 Kagerou: a second TSF on the Raijin's rig (MechModel style "t89"). Same skeleton,
## pivots, animation, hooks (hatch, cockpit block, lift, pintles, racks, decals, damage, LOD) as
## v2; only the armour on each pivot is its own, made the v2 way (MechV2's lofts: chamfered,
## tapered, panel lines in the vertex colour, one merged mesh per rigid part).
##
## Adapted from the concept sheet (docs/art/tsf/type89_kagerou_concept.png), not a ratio copy:
## (Round 4 also takes the canonical Type-89's proportions, the Developer's reference: docs/tsf_t89.md.)
##   head        bigger, a single swept blade crest, a strong dark V brow over a narrow yellow V visor,
##               layered side fins, cheek plates
##   torso       a hard V over a thick dark ribbed waist; two outward-facing pectoral plates meeting in a
##               forward point (the boarding hatch) with a dark sternum, a yellow chevron, twin yellow
##               lamps sloping to the sternum; a narrow, plated backpack
##   shoulders   the reference's long, flat-topped horizontal blocks, low over the arms, a stacked lower
##               slab, a round vent in the inner end, pale and slate face panels, yellow lamps and strip
##   pylons      MechModel's shared mount pylons (the Developer's concept) at MechModel.PINTLE_MOUNT_T89
##   back fins   none (the Developer had the wing binders off; the pivots stay, empty)
##   arms        armoured upper arms reaching over the elbow, tapered forearms, narrow pale insets
##   hips        a solid pelvis as wide as the concept's, a slate belt, a tall pale codpiece with a yellow
##               mark, hip plates angled down and out, a rear skirt, blade side skirts
##   legs        massive wedge thighs with blades down the outside, spiked knees, long tapered greaves
##               down over the ankle (on the same joints), big broad boots with a bolted ankle guard
##   jump units  its own (build_units below): thin and long, two long swept control surfaces each
##   stance      upright at rest (STANCE_PRESETS["t89_idle"]), sinking into the braced "t89" crouch
##               (STYLE_BRACE) when firing, pintles out or setting off
## Paint: Livery.KAGEROU (slate, charcoal, yellow) when the livery is the stock one; "pale" is the
## main colour lightened (the concept's light grey plates), so any scheme still drives it.
##
## The shoulder pintle mounts stay generic (the Developer, 2026-10-13: the pintles are articulated
## arms that may one day carry a sword and hand it over): the mount pylons, their arm / mast / yoke /
## gun pivots and meshes are all MechModel.build_pintle's.



static func S(y: float, hx: float, hz: float, ox := 0.0, oz := 0.0) -> Array:
	return [y, hx, hz, ox, oz]


static func pale(c: Color) -> Color:
	if absf(c.a - 0.5) < 0.1:  # a camo pattern: keep it
		return c
	return Color(c.r + (1.0 - c.r) * 0.42, c.g + (1.0 - c.g) * 0.42, c.b + (1.0 - c.b) * 0.42, c.a)


static func build_kagerou(m: MechModel, P: Dictionary) -> void:
	var lt: Color = P["lt"]
	var lo: Color = P["lo"]
	var dk: Color = P["dk"]
	var fr: Color = P["fr"]
	var ac: Color = P["red"]
	var glow: Color = P["glow"]
	var visor: Color = P["visor"]
	var pl := pale(lt)
	var eye := Color(ac.r, ac.g, ac.b, 0.0) if absf(ac.a - 0.5) > 0.1 else Color(1.0, 0.75, 0.2, 0.0)  # unlit: glows in the dark
	var rtype := String(m.livery.get("rifle", ""))
	MechV2.strip(m)  # (the shared mount pylons stay, merged into the torso mesh)

	# --- Hips / pelvis ---------------------------------------------------------------------
	var h := m.hips
	# The pelvis: a solid block as wide as the concept's (out to the thighs' inner edges, over the
	# hip joints), a slate belt on top, the dark crotch below tapering to the keel.
	MechV2.loft(m, h, [S(-1.05, 0.95, 0.72, 0, 0.05), S(-0.5, 1.4, 0.9), S(0.3, 1.52, 0.94), S(0.37, 1.52, 0.94), S(0.85, 1.38, 0.84), S(1.15, 1.15, 0.78)],
		0.3, [fr, lo, MechV2.line(lo), lo, lo])
	MechV2.cbox(m, h, Vector3(1.0, 0.6, 1.4), Vector3(0, -1.1, 0.25), MechV2.line(fr), Vector3.ZERO, 0.15)  # keel
	# Front skirt: the concept's tall pale plate between the thighs, pointed downward, a panel
	# line across, a small yellow mark near the top; narrow enough below the belt that the
	# thighs swing past it.
	MechV2.loft(m, h, [S(-3.65, 0.08, 0.12, 0, -1.1), S(-2.6, 0.38, 0.22, 0, -1.2), S(-0.65, 0.54, 0.26, 0, -1.2), S(-0.58, 0.54, 0.26, 0, -1.19),
		S(0.15, 0.7, 0.3, 0, -1.12), S(0.8, 0.74, 0.3, 0, -1.0)], 0.1, [pl, pl, MechV2.line(pl), pl, lt])
	MechV2.loft(m, h, [S(-2.6, 0.03, 0.04, 0, -1.43), S(-0.8, 0.1, 0.05, 0, -1.47)], 0.0, MechV2.line(pl))  # centre ridge
	MechV2.cbox(m, h, Vector3(0.36, 0.16, 0.06), Vector3(0, -0.15, -1.48), ac, Vector3.ZERO, 0.0)  # the yellow mark
	# (Round 4) the rear skirt: a long, narrow, tapered blue tail plate between the thighs at the back.
	MechV2.loft(m, h, [S(-2.9, 0.08, 0.1, 0, 1.02), S(-1.8, 0.36, 0.2, 0, 1.06), S(-0.3, 0.5, 0.24, 0, 0.98), S(0.6, 0.55, 0.24, 0, 0.9)], 0.08, lt)
	for side in [-1.0, 1.0]:  # (round 4) the hip plates either side of it: pale above, blue below, angled down and out
		var hpx := Transform3D(Basis(Vector3.BACK, side * deg_to_rad(14.0)) * Basis(Vector3.RIGHT, deg_to_rad(-13.0)), Vector3(side * 1.38, -0.1, -1.16))
		MechV2.loft(m, h, [S(-1.75, 0.06, 0.06, side * 0.55), S(-1.0, 0.56, 0.08, side * 0.24), S(0.15, 0.8, 0.09, -side * 0.04), S(0.75, 0.76, 0.08, -side * 0.08)], 0.03, [lt, lt, pl], hpx)
	for side in [-1.0, 1.0]:
		# Side skirt: a blade, pale at the point, flaring out at the bottom.
		var sk := Transform3D(Basis(Vector3.BACK, side * deg_to_rad(9.0)), Vector3(side * 2.25, -0.45, -0.2))
		MechV2.loft(m, h, [S(-1.8, 0.05, 0.1, 0, -0.3), S(-1.25, 0.15, 0.6, 0, -0.06), S(-0.6, 0.18, 0.8), S(-0.53, 0.18, 0.81), S(0.7, 0.16, 0.72)],
			0.08, [pl, pl, MechV2.line(lt), lt], sk)
		MechV2.cbox(m, h, Vector3(0.18, 1.25, 2.0), Vector3(side * 2.68, -0.5, -0.25), fr, Vector3.ZERO, 0.05)  # magazine rail plate
		MechV2.cbox(m, h, Vector3(0.3, 0.16, 2.0), Vector3(side * 2.75, 0.12, -0.25), fr, Vector3.ZERO, 0.05)
		MechV2.cbox(m, h, Vector3(0.5, 0.35, 0.5), Vector3(side * 1.4, 0.62, -0.55), MechV2.line(fr), Vector3.ZERO, 0.1)  # hardpoint
		MechV2.cbox(m, h, Vector3(0.1, 0.5, 0.12), Vector3(side * 2.62, -0.15, -1.1), ac, Vector3.ZERO, 0.0)  # accent tab

	# --- Torso -----------------------------------------------------------------------------
	var t := m.torso
	# Waist: dark and ribbed, the concept's proportion (round 4: about half the chest's width, not a stalk).
	MechV2.loft(m, t, [S(-0.2, 1.0, 0.8, 0, 0.1), S(0.3, 1.04, 0.84, 0, 0.1), S(0.38, 0.94, 0.76, 0, 0.1), S(0.48, 1.04, 0.84, 0, 0.1),
		S(0.95, 1.06, 0.86, 0, 0.1), S(1.03, 0.96, 0.78, 0, 0.1), S(1.12, 1.08, 0.88, 0, 0.1), S(1.55, 1.12, 0.9, 0, 0.1)],
		0.3, [dk, MechV2.line(dk), dk, dk, MechV2.line(dk), dk, dk])
	# Chest: sharper (a big chamfer), broad at the top under the shoulders.
	# (A hard V: broad under the shoulders, tapering to the narrow waist.)
	MechV2.loft(m, t, [S(1.0, 0.96, 0.8, 0, 0.2), S(2.1, 1.04, 1.1, 0, 0.04), S(3.1, 1.2, 1.26, 0, 0.06), S(3.17, 1.23, 1.24, 0, 0.06), S(4.05, 2.4, 1.36, 0, -0.04), S(4.55, 2.1, 1.18, 0, 0.02)],
		0.45, [dk, lt, MechV2.line(lt), lt, lt])  # (round 4: the dark under the pectorals, shallower outer ribs)
	for side in [-1.0, 1.0]:  # the dark shoulder yokes between the slimmer chest and the shoulder joints
		MechV2.loft(m, t, [S(-0.55, 0.66, 0.74), S(0.55, 0.66, 0.78)], 0.24, lt, Transform3D(MechV2.AX_X, Vector3(side * 2.25, 3.9, 0.1)))
	MechV2.loft(m, t, [S(4.15, 1.15, 1.15, 0, 0.2), S(4.7, 1.05, 1.08, 0, 0.22), S(5.05, 0.85, 0.9, 0, 0.32)], 0.3, dk)  # collar
	# Back pack: narrower, with side vents and two exhaust ports underneath.
	# (Round 4: narrower, tapering to the waist, in three sections.)
	MechV2.loft(m, t, [S(1.5, 0.55, 0.45, 0, 1.75), S(2.1, 0.8, 0.62, 0, 1.9), S(2.75, 0.92, 0.66, 0, 1.95), S(2.82, 0.9, 0.64, 0, 1.95), S(3.45, 1.05, 0.7, 0, 1.97),
		S(3.52, 1.03, 0.68, 0, 1.97), S(4.2, 1.12, 0.72, 0, 1.95), S(4.55, 0.95, 0.55, 0, 1.88)], 0.3, [dk, dk, MechV2.line(dk), dk, MechV2.line(dk), dk, dk],
		Transform3D(Basis().scaled(Vector3(0.88, 1, 1)), Vector3.ZERO))
	for side in [-1.0, 1.0]:  # (round 4) slate framing plates on its back face, either side of the spine
		MechV2.cbox(m, t, Vector3(0.55, 1.9, 0.1), Vector3(side * 0.5, 3.2, 2.7), lt, Vector3.ZERO, 0.04)
		MechV2.cbox(m, t, Vector3(0.9, 0.7, 0.12), Vector3(side * 0.55, 4.45, 2.6), lt, Vector3(deg_to_rad(-20.0), 0, side * deg_to_rad(-12.0)), 0.05)  # (the shoulder-root transition plates)
		MechV2.cbox(m, t, Vector3(0.4, 0.9, 0.1), Vector3(side * 0.55, 1.95, 2.55), lt, Vector3.ZERO, 0.04)  # (and lower, overlapping)
	for side in [-1.0, 1.0]:  # its slate side shells
		MechV2.loft(m, t, [S(2.0, 0.1, 0.5, side * 0.92, 1.92), S(4.2, 0.1, 0.6, side * 1.04, 1.95)], 0.04, lt)
	m._decal(t, "back", Vector3(0, 3.0, 2.69), 0.0, 1.8)
	MechV2.loft(m, t, [S(-0.7, 0.12, 0.42), S(0.7, 0.1, 0.4)], 0.04, fr, Transform3D(Basis(), Vector3(0, 3.0, 2.7)), 3)  # spine strake
	for side in [-1.0, 1.0]:
		for k in 3:
			MechV2.cbox(m, t, Vector3(0.08, 0.12, 1.0), Vector3(side * 1.47, 2.5 + k * 0.35, 1.95), MechV2.line(dk), Vector3.ZERO, 0.0)
		MechV2.cyl(m, t, 0.3, 0.4, Vector3(side * 0.85, 1.45, 2.05), fr)
		MechV2.cyl(m, t, 0.12, 0.05, Vector3(side * 0.85, 1.23, 2.05), glow)
		# (The pintle mounts are MechModel's shared mount pylons now (the Developer's concept), at
		# MechModel.PINTLE_MOUNT_T89, merged into this torso mesh by MechV2.strip.)
	MechV2.loft(m, t, [S(1.25, 0.48, 0.22, 0, -1.04), S(2.3, 0.62, 0.32, 0, -1.14)], 0.12, dk)  # cockpit hatch underside
	MechV2.tri(m, t, 0.45, Vector3(0, 1.95, -1.5), ac)
	# The V prow is the cockpit hatch (MechModel's boarding hooks), as v2's: its bay, inner face
	# and hazard lip, the plates on the hatch pivot.
	var hp: Node3D = m.hatch_pivot if m.hatch_pivot else t
	var hinge: Vector3 = MechModel.HATCH_HINGE if m.hatch_pivot else Vector3.ZERO
	if m.hatch_pivot:
		MechV2.cbox(m, t, Vector3(2.0, 2.1, 0.06), Vector3(0, 3.2, -1.48), Color(0.03, 0.035, 0.04, 1.0), Vector3.ZERO, 0.0)  # bay
		MechV2.cbox(m, hp, Vector3(2.3, 1.9, 0.08), Vector3(0, -1.0, 0.1), fr, Vector3.ZERO, 0.0)  # inner face
		MechV2.cbox(m, hp, Vector3(2.3, 0.14, 0.1), Vector3(0, -1.9, 0.12), Color(0.95, 0.72, 0.1, 1.0), Vector3.ZERO, 0.0)  # hazard lip
	# (Round 4) the dark sternum between the two pectoral plates.
	MechV2.cbox(m, hp, Vector3(0.24, 1.8, 0.42), Vector3(0, 3.0, -2.12) - hinge, Color(0.05, 0.055, 0.065, 1.0), Vector3(deg_to_rad(14.0), 0, 0), 0.06)
	for side in [-1.0, 1.0]:
		var prow_yaw := deg_to_rad(-side * 21.0)  # (round 4: the plates face outward, meeting in a forward point)
		var prow_pos := Vector3(side * 0.82, 3.25, -1.62) - hinge
		var pb := Basis(Vector3.UP, prow_yaw) * Basis(Vector3.BACK, -side * deg_to_rad(15.0)) * Basis(Vector3.RIGHT, deg_to_rad(15.0))
		MechV2.loft(m, hp, [S(-1.3, 0.24, 0.18, -side * 0.42, 0.12), S(-0.75, 0.6, 0.35, -side * 0.1), S(0.62, 0.88, 0.35, side * 0.06), S(0.68, 0.88, 0.35, side * 0.06), S(1.0, 0.84, 0.24, side * 0.06, 0.1)],
			0.07, [lt, lt, MechV2.line(lt), lt], Transform3D(pb, prow_pos))
		# The yellow chevron: one arm per plate, meeting low in the middle.
		MechV2.cbox(m, hp, Vector3(0.95, 0.13, 0.06), prow_pos + pb * Vector3(-side * 0.32, 0.42, -0.36), ac, (pb * Basis(Vector3.BACK, side * deg_to_rad(28.0))).get_euler(), 0.0)
		if side < 0.0:
			var n0 := hp.get_child_count()
			m._decal(hp, "chest", prow_pos + pb * Vector3(0, -0.25, -0.38), PI + prow_yaw, 1.0)
			if hp.get_child_count() > n0:  # lie on the plate's lean
				(hp.get_child(n0) as Node3D).rotation.x = -deg_to_rad(11.0)
		# The concept's chest lamps: a yellow strip in a dark recess high on each prow plate, either
		# side of the V. (Round 2's intakes and lamps sat behind the prow plates, never seen: gone.)
		var lb := pb * Basis(Vector3.BACK, side * deg_to_rad(26.0))
		MechV2.cbox(m, hp, Vector3(0.8, 0.52, 0.06), prow_pos + pb * Vector3(side * 0.3, 0.48, -0.36), Color(0.03, 0.035, 0.04, 1.0), lb.get_euler(), 0.0)
		for k in 2:  # (two strips, stacked, as the concept's)
			MechV2.cbox(m, hp, Vector3(0.56, 0.12, 0.06), prow_pos + pb * Vector3(side * 0.3, 0.58 - k * 0.2, -0.39), eye, lb.get_euler(), 0.0)
		MechV2.cbox(m, t, Vector3(0.35, 0.35, 0.5), Vector3(side * 2.1, 4.38, -0.6), fr, Vector3.ZERO, 0.08)  # shoulder hardpoint
		MechV2.cbox(m, t, Vector3(0.5, 1.2, 1.4), Vector3(side * 2.62, 3.9, 0.05), lt, Vector3.ZERO, 0.2)  # (round 4) the collar root fairing
	# (Round 4: no wing binders on the back-fin pivots: the Developer had them off. The pivots stay,
	# empty, so nothing that reads them changes.)

	# --- Head --------------------------------------------------------------------------------
	# (Raised HU on a longer neck: the concept's head stands clear of the shoulders.)
	var hd := m.head
	var hu := Transform3D(Basis().scaled(Vector3(1.48, 1.44, 1.28)), Vector3(0, 0.14, -0.06))  # (and 17% bigger, round 4: 30% wider)
	MechV2.cyl(m, hd, 0.4, 0.95, Vector3(0, 0.08, 0.1), fr)
	MechV2.loft(m, hd, [S(-0.05, 0.5, 0.66, 0, 0.08), S(0.5, 0.58, 0.74), S(0.85, 0.5, 0.64, 0, 0.02), S(1.15, 0.3, 0.42, 0, 0.12)], 0.25, lt, hu)
	MechV2.loft(m, hd, [S(0.05, 0.18, 0.2, 0, -0.76), S(0.35, 0.28, 0.26, 0, -0.86), S(0.58, 0.27, 0.2, 0, -0.8)], 0.07, dk, hu)  # face mask (round 4: a narrower aperture)
	MechV2.loft(m, hd, [S(-0.18, 0.04, 0.14, 0, -0.86), S(0.3, 0.12, 0.26, 0, -0.98)], 0.04, dk, hu)  # chin prow
	for side in [-1.0, 1.0]:
		MechV2.cbox(m, hd, Vector3(0.58, 0.14, 0.08), hu * Vector3(side * 0.23, 0.62, -0.98), MechV2.line(dk), Vector3(0, -side * deg_to_rad(24.0), side * deg_to_rad(30.0)), 0.0)  # the dark V brow
		MechV2.cbox(m, hd, Vector3(0.48, 0.09, 0.08), hu * Vector3(side * 0.21, 0.47, -0.98), eye, Vector3(0, -side * deg_to_rad(24.0), side * deg_to_rad(16.0)), 0.0)  # the V visor
		MechV2.cyl(m, hd, 0.17, 0.12, hu * Vector3(side * 0.58, 0.45, -0.25), fr, MechV2.AX_X)  # side sensor
		MechV2.cyl(m, hd, 0.1, 0.14, hu * Vector3(side * 0.59, 0.45, -0.25), visor, MechV2.AX_X)
		# Ear fins: short blades swept well back and out.
		MechV2.loft(m, hd, [S(-0.45, 0.07, 0.38), S(1.55, 0.02, 0.08, 0, 0.2)], 0.02, lt,
			Transform3D(Basis.from_euler(Vector3(deg_to_rad(42.0), 0, deg_to_rad(-side * 28.0))), hu * Vector3(side * 0.55, 0.75, 0.0)))
		MechV2.loft(m, hd, [S(-0.3, 0.05, 0.24), S(0.9, 0.02, 0.06, 0, 0.12)], 0.02, lt,
			Transform3D(Basis.from_euler(Vector3(deg_to_rad(55.0), 0, deg_to_rad(-side * 62.0))), hu * Vector3(side * 0.55, 0.45, 0.0)))  # (a lower, shorter fin)
		# Cheek guards.
		MechV2.loft(m, hd, [S(-0.35, 0.1, 0.1, -side * 0.14, -0.7), S(0.1, 0.16, 0.36, -side * 0.08, -0.48), S(0.65, 0.13, 0.44, 0, -0.32)], 0.03, lt, hu * Transform3D(Basis(), Vector3(side * 0.6, 0.0, 0.0)))
	# The crest: one tall blade, swept back, a yellow root.
	MechV2.loft(m, hd, [S(0.0, 0.1, 0.45), S(0.35, 0.09, 0.4, 0, 0.02), S(1.4, 0.05, 0.17, 0, 0.26), S(2.0, 0.01, 0.03, 0, 0.4)], 0.03, [ac, lt, lt],
		Transform3D(Basis(Vector3.RIGHT, deg_to_rad(8.0)), hu * Vector3(0, 1.05, -0.35)))
	MechV2.cyl(m, hd, 0.08, 0.08, hu * Vector3(0, 0.86, -0.69), visor, MechV2.AX_FWD)  # forehead camera

	# --- Arms --------------------------------------------------------------------------------
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var arm: Node3D = m.arms[i]
		MechV2.cyl(m, arm, 0.56, 0.8, Vector3.ZERO, fr, MechV2.AX_X)  # shoulder joint
		MechV2.cbox(m, arm, Vector3(1.3, 0.7, 1.1), Vector3(-side * 0.7, 0.2, -0.05), dk, Vector3.ZERO, 0.1)  # (the collar under the inner block)
		# Shoulder block (round 4; proportions from the canonical Type-89 reference, styling from the
		# concept): a long, flat-topped, horizontal box sticking far out sideways, from over the chest
		# corner (a round vent in its inner end) to well past the arm, low over it, with a second
		# slab stacked under its outer half; crisp rounded-square edges; a flush pale front panel
		# with two yellow lamps, the yellow strip and the decal on the outer end.
		# sx: lofts outward (local x up, so ox = -side * up).
		var sx := Basis(Vector3.BACK, -side * PI * 0.5)
		# (Its centre line drops 0.6 m over its length: the idle arm swings out ~9 degrees, so it sits level.)
		var blk := [[-1.35, 0.58, 0.95, 0.85, -0.05], [-1.15, 0.7, 1.1, 0.82, -0.1], [2.9, 0.7, 1.12, 0.3, -0.12], [2.97, 0.69, 1.11, 0.29, -0.12],
			[3.3, 0.64, 1.04, 0.26, -0.12], [3.45, 0.5, 0.86, 0.28, -0.12]]
		var secs := []
		for b: Array in blk:
			secs.append(S(b[0], b[1], b[2], -side * b[3], b[4]))
		MechV2.loft(m, arm, secs, 0.1, [lt, lt, MechV2.line(lt), lt, lt], Transform3D(sx, Vector3.ZERO))
		MechV2.loft(m, arm, [S(0.7, 0.26, 0.9, side * 0.24, -0.05), S(3.1, 0.26, 0.9, side * 0.62, -0.05)], 0.06, lt, Transform3D(sx, Vector3.ZERO))  # the lower slab, inset
		MechV2.cyl(m, arm, 0.56, 0.16, Vector3(-side * 1.4, 0.85, -0.1), lo, MechV2.AX_X)  # the inner end's round vent: a rim,
		MechV2.cyl(m, arm, 0.42, 0.2, Vector3(-side * 1.4, 0.85, -0.1), dk, MechV2.AX_X)  # its dark throat,
		MechV2.cbox(m, arm, Vector3(0.06, 0.1, 0.5), Vector3(-side * 1.5, 0.85, -0.1), ac, Vector3.ZERO, 0.0)  # (a yellow vane)
		MechV2.loft(m, arm, [S(-0.6, 0.4, 0.04, -side * 0.28, 0.0), S(1.2, 0.44, 0.04, -side * 0.06, 0.0)], 0.03, pl,
			Transform3D(sx, Vector3(0, 0.55, -1.24)))  # the pale front panel (lofted outward, 0.04 proud)
		MechV2.loft(m, arm, [S(1.35, 0.42, 0.04, side * 0.13, 0.0), S(2.8, 0.42, 0.04, side * 0.33, 0.0)], 0.03, lo,
			Transform3D(sx, Vector3(0, 0.55, -1.22)))  # a second slate panel toward the outer end
		MechV2.loft(m, arm, [S(-1.1, 0.06, 0.05, -side * 0.0, 0.0), S(3.2, 0.06, 0.05, side * 0.6, 0.0)], 0.0, dk,
			Transform3D(sx, Vector3(0, 0.0, -1.16)))  # the dark recessed strip along the lower front edge
		for k in 2:
			MechV2.cbox(m, arm, Vector3(0.24, 0.2, 0.06), Vector3(side * (-0.3 + k * 0.42), 0.92, -1.3), ac, Vector3.ZERO, 0.0)
		MechV2.cbox(m, arm, Vector3(0.08, 0.12, 1.5), Vector3(side * 3.48, 0.66, -0.12), ac, Vector3.ZERO, 0.0)  # outer-end strip
		m._decal(arm, "l_shoulder" if side < 0.0 else "r_shoulder", Vector3(side * 3.48, 0.22, -0.12), side * PI * 0.5, 0.85)  # on the outer end
		# (Round 2's long pale blade off the outer end is gone: the Developer erased it from the concept.)
		# Upper arm (round 4): the concept's armoured bulk under the shoulder block, a panel line
		# across, a pale front plate.
		MechV2.loft(m, arm, [S(-3.32, 0.5, 0.56), S(-2.75, 0.68, 0.72), S(-1.45, 0.72, 0.76), S(-1.38, 0.72, 0.76), S(-0.6, 0.64, 0.68)],
			0.22, [lo, lo, MechV2.line(lo), lo])
		MechV2.loft(m, arm, [S(-2.75, 0.26, 0.08, 0, -0.76), S(-1.5, 0.32, 0.1, 0, -0.8), S(-0.95, 0.28, 0.08, 0, -0.74)], 0.04, pl)  # front plate
		var fore: Node3D = m.forearms[i]
		MechV2.cyl(m, fore, 0.45, 1.0, Vector3.ZERO, fr, MechV2.AX_X)  # elbow
		# Elbow fin: a short blade off the back of the elbow.
		MechV2.loft(m, fore, [S(-0.6, 0.12, 0.3, 0, 0.6), S(0.3, 0.1, 0.42, 0, 0.75), S(0.9, 0.04, 0.08, 0, 1.25)], 0.03, pl)
		# Forearm: slimmer than the Raijin's, a layered guard.
		MechV2.loft(m, fore, [S(-2.8, 0.46, 0.54), S(-2.35, 0.54, 0.66), S(-1.3, 0.7, 0.8), S(-1.22, 0.7, 0.8), S(-0.2, 0.6, 0.68)],
			0.26, [lo, lo, MechV2.line(lo), lo])
		MechV2.loft(m, fore, [S(-2.5, 0.1, 0.5, side * 0.76, 0.0), S(-0.5, 0.12, 0.62, side * 0.76, -0.08), S(-0.2, 0.1, 0.45, side * 0.74, -0.1)], 0.05, dk)  # outer guard
		MechV2.loft(m, fore, [S(-2.2, 0.16, 0.08, 0, -0.84), S(-0.6, 0.2, 0.1, 0, -0.86)], 0.04, pl)  # front plate
		MechV2.cbox(m, fore, Vector3(0.1, 0.45, 0.12), Vector3(side * 0.88, -1.5, -0.32), ac, Vector3.ZERO, 0.0)  # accent tab
		if not WeaponMeshes.has_hand(Livery.gun_of(m.livery, i) if m.livery.has("rifle") else rtype):  # (this hand's own gun: list item 40)
			MechV2.cbox(m, fore, Vector3(0.85, 0.85, 0.85), Vector3(0, -3.2, 0), fr, Vector3.ZERO, 0.12, true)  # fist

	# --- Legs --------------------------------------------------------------------------------
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var leg: Node3D = m.legs[i]
		MechV2.cyl(m, leg, 0.55, 1.1, Vector3.ZERO, fr, MechV2.AX_X)  # hip joint
		MechV2.loft(m, leg, [S(-4.2, 0.48, 0.52), S(-0.2, 0.56, 0.6)], 0.18, fr)  # thigh frame
		MechV2.loft(m, leg, [S(-3.75, 0.56, 0.6, side * 0.06, -0.02), S(-3.1, 0.82, 0.88, side * 0.12, -0.06), S(-2.05, 0.98, 0.98, side * 0.14, -0.06), S(-1.98, 0.98, 0.98, side * 0.14, -0.06),
			S(-1.1, 0.98, 0.96, side * 0.14, -0.1), S(-0.5, 0.8, 0.82, side * 0.1, -0.06)], 0.3, [lo, lo, MechV2.line(lo), lo, lo])  # (round 4: a long, massive wedge: the reference's)
		MechV2.loft(m, leg, [S(-3.2, 0.14, 0.1, side * 0.22, -0.95), S(-2.6, 0.2, 0.1, side * 0.24, -1.05), S(-1.4, 0.32, 0.12, side * 0.3, -1.12), S(-0.5, 0.28, 0.1, side * 0.28, -1.0)], 0.04, pl)  # front inset, outboard
		MechV2.loft(m, leg, [S(-1.7, 0.05, 0.1, side * 0.5, 0.95), S(-0.4, 0.38, 0.3, side * 0.42, 0.88)], 0.04, lt)  # the small rear thigh skirt
		MechV2.cbox(m, leg, Vector3(0.2, 0.9, 0.55), Vector3(side * 0.93, -2.4, 0.15), fr, Vector3.ZERO, 0.06)  # thigh hardpoint
		# The long blade down the outside of the thigh (the concept's skirt blades; on the thigh so it
		# swings with the leg and never cuts through it), pale at the point.
		MechV2.loft(m, leg, [S(-4.9, 0.05, 0.05, 0, -0.6), S(-3.6, 0.12, 0.5, 0, -0.35), S(-0.9, 0.17, 1.0, 0, -0.12), S(-0.84, 0.17, 1.0, 0, -0.12),
			S(0.3, 0.15, 0.92, 0, -0.04)], 0.05, [pl, lt, MechV2.line(lt), lt], Transform3D(Basis(Vector3.BACK, side * deg_to_rad(11.0)), Vector3(side * 1.12, -0.3, -0.15)))
		MechV2.cbox(m, leg, Vector3(0.1, 0.4, 0.12), Vector3(side * 0.95, -1.3, -0.5), ac, Vector3.ZERO, 0.0)
		var shin: Node3D = m.shins[i]
		MechV2.cyl(m, shin, 0.52, 1.2, Vector3.ZERO, fr, MechV2.AX_X)  # knee joint
		MechV2.cyl(m, shin, 0.36, 1.26, Vector3.ZERO, ac, MechV2.AX_X)  # the yellow ring
		MechV2.cyl(m, shin, 0.22, 1.3, Vector3.ZERO, dk, MechV2.AX_X)
		# Knee armour: rising to a point above the joint.
		MechV2.loft(m, shin, [S(-0.75, 0.45, 0.16, 0, -0.86), S(-0.3, 0.7, 0.34, 0, -1.08), S(0.15, 0.74, 0.4, 0, -1.16), S(0.85, 0.42, 0.28, 0, -1.22),
			S(1.45, 0.06, 0.05, 0, -1.3)], 0.14, [lt, lt, lt, pl])
		MechV2.tri(m, shin, 0.4, Vector3(0, -0.05, -1.57), ac)
		# Greave: long (round 3: down over the ankle, 0.5 m lower than round 2's, on the same
		# joints), flaring out toward its hem, a panel line low down.
		MechV2.loft(m, shin, [S(-4.5, 0.7, 1.02, side * 0.12, 0.02), S(-4.1, 0.8, 1.1, side * 0.12, 0.04), S(-3.55, 0.9, 1.18, side * 0.1, 0.07), S(-3.48, 0.9, 1.18, side * 0.1, 0.07),
			S(-1.5, 1.28, 1.32, side * 0.12, 0.3), S(-0.5, 0.98, 1.14, 0, 0.28)], 0.42, [lo, lo, MechV2.line(lo), lo, lo])
		MechV2.cbox(m, shin, Vector3(0.1, 2.2, 1.3), Vector3(side * 1.1, -2.45, 0.1), lo, Vector3.ZERO, 0.06)  # flat side plate (the decal)
		m._decal(shin, "l_leg" if side < 0.0 else "r_leg", Vector3(side * 1.16, -2.45, 0.1), side * PI * 0.5, 1.3)
		# The big pale shin blade, knee to the greave's hem, pointed at the bottom.
		MechV2.loft(m, shin, [S(-4.55, 0.06, 0.08, 0, -1.4), S(-3.75, 0.18, 0.13, 0, -1.4), S(-1.0, 0.22, 0.13, 0, -1.32), S(-0.6, 0.17, 0.1, 0, -1.2)], 0.05, pl)
		MechV2.loft(m, shin, [S(-3.6, 0.04, 0.1, 0, -1.36), S(-1.0, 0.05, 0.12, 0, -1.45)], 0.0, lt)  # (the forward ridge, raking back as it descends)
		for k in 2:
			MechV2.cbox(m, shin, Vector3(0.4, 0.08, 0.06), Vector3(0, -1.9 - k * 0.3, -1.45), MechV2.line(pl), Vector3.ZERO, 0.0)
		# Calf fin: a blade down the back, past the ankle.
		MechV2.loft(m, shin, [S(-3.9, 0.06, 0.08, 0, 1.55), S(-3.0, 0.16, 0.45, 0, 1.55), S(-1.5, 0.26, 0.74, 0, 1.75), S(-0.6, 0.2, 0.5, 0, 1.4)], 0.05, [lt, lo, lo])  # (the calf's high rear bulge)
		MechV2.cbox(m, shin, Vector3(0.1, 0.5, 0.1), Vector3(side * 0.66, -2.6, -1.36), ac, Vector3.ZERO, 0.0)
		# Ankle: the yoke (v2's), under the greave down to the pivot.
		MechV2.loft(m, shin, [S(-4.62, 0.6, 0.64, 0, 0.05), S(-4.3, 0.64, 0.7, 0, 0.05), S(-3.88, 0.62, 0.68, 0, 0.08)], 0.2, fr, Transform3D.IDENTITY, 1)
		var foot: Node3D = m.feet[i]
		# The ankle joint, its caps showing at the sides under the greave's hem (the concept's
		# yellow ankle rings).
		MechV2.cyl(m, foot, 0.6, 2.6, Vector3.ZERO, fr, MechV2.AX_X)  # ankle drum (centred on the pivot)
		MechV2.cyl(m, foot, 0.42, 2.72, Vector3.ZERO, ac, MechV2.AX_X)  # the yellow ankle ring
		MechV2.cyl(m, foot, 0.24, 2.8, Vector3.ZERO, dk, MechV2.AX_X)
		# The boot: lower than round 2's (its top 0.2 m lower), so the long greave reads to the ankle.
		var fx := Transform3D(MechV2.AX_FWD, Vector3.ZERO)  # lofts along the foot (oz up)
		MechV2.loft(m, foot, [S(-1.4, 1.05, 0.24, 0, -0.96), S(-1.05, 1.3, 0.3, 0, -0.9), S(1.4, 1.45, 0.3, 0, -0.9), S(1.47, 1.44, 0.29, 0, -0.91),
			S(2.2, 1.05, 0.28, 0, -0.92), S(3.2, 0.35, 0.12, 0, -1.0)], 0.12, [dk, dk, MechV2.line(dk), dk, lo], fx)  # (round 4: toes 0.55 m longer)
		MechV2.loft(m, foot, [S(-0.05, 1.05, 0.4, 0, -0.26), S(1.6, 1.25, 0.32, 0, -0.44), S(2.8, 0.4, 0.07, 0, -0.76)], 0.06, lo, fx)  # instep
		MechV2.loft(m, foot, [S(1.3, 0.62, 0.05, 0, -0.38), S(2.55, 0.28, 0.05, 0, -0.66)], 0.03, pl, Transform3D(MechV2.AX_FWD, Vector3(0, 0.06, 0)))  # toe plate
		MechV2.loft(m, foot, [S(-2.15, 0.85, 0.26, 0, -0.94), S(-1.3, 1.05, 0.4, 0, -0.8)], 0.06, fr, fx)  # heel skid
		MechV2.cbox(m, foot, Vector3(0.1, 0.56, 2.1), Vector3(0, -0.9, -2.6), MechV2.line(dk), Vector3.ZERO, 0.0)  # the split toe's groove
		# Flared side guards.
		for fs in [-1.0, 1.0]:
			MechV2.loft(m, foot, [S(-0.9, 0.22, 0.24, fs * 1.36, -0.86), S(0.8, 0.26, 0.32, fs * 1.52, -0.78), S(1.75, 0.14, 0.18, fs * 1.42, -0.88)], 0.05, lt, fx)
		MechV2.cbox(m, foot, Vector3(2.5, 0.42, 0.5), Vector3(0, -0.2, -0.98), lo, Vector3(deg_to_rad(-12.0), 0, 0), 0.08)  # the ankle guard (the reference's), bolted
		for fs in [-1.0, 1.0]:  # (wrapping round the sides)
			MechV2.cbox(m, foot, Vector3(0.3, 0.4, 1.3), Vector3(fs * 1.2, -0.25, -0.35), lo, Vector3.ZERO, 0.06)
		for k in 3:
			MechV2.cyl(m, foot, 0.08, 0.06, Vector3((k - 1) * 0.45, -0.16, -1.25), dk, MechV2.AX_FWD)

	build_units(m, P, pl, ac)


## The Kagerou's jump units: v2's pivots, nozzle exit (NOZZLE_Z) and plume, in its own design
## language. Round 4 (the Developer): much thinner and a bit longer, a slim dark core under slate
## shells, a pale side plate, yellow stripes, a slim squared nozzle bell; and two long, slender, swept
## control surfaces on each, both on the fin pivot: one rising up and back off the top, one canted
## out and down off the outer side.
static func build_units(m: MechModel, P: Dictionary, pl: Color, ac: Color) -> void:
	var lt: Color = P["lt"]
	var dk: Color = P["dk"]
	var fr: Color = P["fr"]
	var glow: Color = P["glow"]
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var u: Node3D = m.units[i]
		var bx := Transform3D(MechV2.AX_BACK, Vector3.ZERO)  # lofts along the unit (oz down)
		MechV2.loft(m, u, [S(-2.6, 0.18, 0.16), S(-2.0, 0.38, 0.36), S(1.6, 0.42, 0.42), S(1.68, 0.41, 0.41), S(2.1, 0.38, 0.4)], 0.12, [dk, dk, MechV2.line(dk), dk], bx)
		# Slate shells: one over the top, one down the outside, a pale plate layered on its front.
		MechV2.loft(m, u, [S(-2.5, 0.26, 0.06, 0, -0.38), S(-1.9, 0.36, 0.07, 0, -0.45), S(1.5, 0.4, 0.07, 0, -0.48), S(1.95, 0.3, 0.06, 0, -0.44)], 0.03, lt, bx)
		MechV2.loft(m, u, [S(-2.4, 0.08, 0.24, side * 0.46), S(-1.8, 0.08, 0.36, side * 0.48), S(1.55, 0.08, 0.36, side * 0.48), S(1.95, 0.07, 0.28, side * 0.46, 0.05)], 0.03, lt, bx)
		MechV2.loft(m, u, [S(-2.2, 0.05, 0.2, side * 0.56, 0.02), S(-1.1, 0.05, 0.3, side * 0.57), S(-0.85, 0.05, 0.26, side * 0.56)], 0.02, pl, bx)
		m._decal(u, "jump", Vector3(side * 0.58, 0, 0.55), side * PI * 0.5, 0.7)
		MechV2.cbox(m, u, Vector3(0.06, 0.07, 3.2), Vector3(side * 0.57, -0.28, 0.2), ac, Vector3.ZERO, 0.0)  # yellow stripe
		MechV2.cbox(m, u, Vector3(0.5, 0.05, 0.1), Vector3(0, 0.55, -1.6), ac, Vector3.ZERO, 0.0)
		MechV2.cbox(m, u, Vector3(0.3, 0.26, 1.5), Vector3(side * 0.36, 0.5, 0.75), lt, Vector3.ZERO, 0.1)  # the surfaces' root fairing (top)
		MechV2.cbox(m, u, Vector3(0.26, 0.3, 1.4), Vector3(side * 0.5, -0.3, 0.75), lt, Vector3.ZERO, 0.1)  # (outer side)
		MechV2.cbox(m, u, Vector3(0.36, 0.08, 0.6), Vector3(0, -0.4, -1.2), MechV2.line(dk), Vector3.ZERO, 0.0)  # intake
		# Nozzle: a slim squared bell, a yellow band at its root, the dark inner wall, the glowing throat.
		MechV2.loft(m, u, [S(1.98, 0.42, 0.42), S(2.06, 0.42, 0.42)], 0.12, ac, bx, 0)
		MechV2.loft(m, u, [S(2.06, 0.4, 0.4), S(2.4, 0.5, 0.5), S(2.75, 0.6, 0.6)], 0.12, fr, bx, 1)
		MechV2.loft(m, u, [S(2.28, 0.34, 0.34), S(2.75, 0.54, 0.54)], 0.1, MechV2.line(fr), bx, 0, true)
		MechV2.loft(m, u, [S(2.2, 0.34, 0.34), S(2.29, 0.34, 0.34)], 0.1, glow, bx, 2)
		# The two control surfaces (on v2's fin pivot, so they swing with it): long, slender and
		# swept well back, a yellow band and tip; the upper off the top, the lower canted out and down.
		var fin: Node3D = m.unit_fins[i]
		MechV2.loft(m, fin, [S(-0.35, 0.08, 1.0, 0, 0.1), S(1.3, 0.06, 0.6, 0, 1.45), S(1.36, 0.06, 0.54, 0, 1.5), S(2.4, 0.03, 0.14, 0, 2.9)], 0.02, [lt, ac, pl],
			Transform3D(Basis(Vector3.RIGHT, deg_to_rad(22.0)), Vector3.ZERO))
		MechV2.loft(m, fin, [S(-0.1, 0.08, 0.9, 0, 0.1), S(1.3, 0.05, 0.55, 0, 1.35), S(1.36, 0.05, 0.49, 0, 1.4), S(2.5, 0.03, 0.12, 0, 2.8)], 0.02, [lt, ac, pl],
			Transform3D(Basis(Vector3.BACK, -side * deg_to_rad(150.0)), Vector3(-side * 0.02, -1.2, 0.0)))
		# What's left when it's blown off: a torn, blackened mount (v2's).
		var stub: Node3D = m._unit_stub[i]
		MechV2.cbox(m, stub, Vector3(1.1, 1.0, 1.0), Vector3.ZERO, Color(0.08, 0.07, 0.07, 1.0), Vector3.ZERO, 0.15)
		MechV2.cbox(m, stub, Vector3(0.5, 0.4, 0.9), Vector3(side * 0.3, -0.4, 0.5), Color(0.2, 0.08, 0.04, 1.0), Vector3(0.3, 0.2, 0.1), 0.08)
