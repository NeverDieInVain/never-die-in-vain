# NEVER DIE IN VAIN modding kit: check a TSF model's joints before you export it for MODS > TSF BUILDER.
#
# In Blender: open your model, go to the Scripting tab, open this file in the text editor, press Run Script.
# The report prints in Blender's system console (Window > Toggle System Console) and is saved as a text
# block named "TSF CHECK" in the text editor. It changes nothing in your file.
#
# It looks for the joints the game reads: empties or armature bones named JOINT_<part> (README, section 4e).

import difflib

import bmesh
import bpy

REQUIRED = ["hips", "torso_waist", "head", "arml", "armr", "forel", "forer",
            "thighl", "thighr", "shinl", "shinr", "footl", "footr"]
OPTIONAL = ["palml", "palmr", "unitl", "unitr", "uarml", "uarmr", "nozzlel", "nozzler", "padl", "padr"]
# the kit skeleton's other joints: the base machine's own, fine to leave in, their meshes are not used
BASE = ["handl", "handr", "gunl", "gunr", "shield", "pylarm1l", "pylarm1r", "pylarm2l", "pylarm2r",
        "pylplatel", "pylplater", "pylgunl", "pylgunr", "swhingel", "swhinger", "swplatel", "swplater",
        "swpyll", "swpylr", "sword", "sword2"]
COLOURS = ["lt", "dk", "red", "fr", "groove", "glow", "visor", "intake", "slot", "amber", "lamp", "nose", "hazard", "bay"]
# each limb should hang straight down from its joint: (the joint, the next joint down)
STRAIGHT = [("arml", "forel"), ("armr", "forer"), ("thighl", "shinl"), ("thighr", "shinr"), ("shinl", "footl"), ("shinr", "footr")]


def joint_name(name):
    s = name.lower()
    if not s.startswith("joint"):
        return None
    s = s[5:].lstrip("_- ")
    head, dot, tail = s.rpartition(".")
    if dot and tail.isdigit():
        s = head  # Blender's .001
    return s.replace(" ", "_")


def strip_number(name):
    head, dot, tail = name.lower().rpartition(".")
    return head if dot and tail.isdigit() else name.lower()


def main():
    found = {}    # joint -> (what it is, its place in the world)
    unknown = []  # JOINT_ names the game doesn't know
    twice = []
    for ob in bpy.data.objects:
        places = []
        if ob.type == "ARMATURE":
            for b in ob.data.bones:
                places.append((b.name, "bone of " + ob.name, ob.matrix_world @ b.head_local))
        elif ob.type != "MESH":
            places.append((ob.name, "object", ob.matrix_world.translation.copy()))
        for name, what, at in places:
            j = joint_name(name)
            if j is None:
                continue
            if j not in REQUIRED + OPTIONAL + BASE:
                unknown.append(name)
            elif j in found:
                twice.append(name)
            else:
                found[j] = (what, at)

    lines = ["TSF CHECK: %s" % (bpy.data.filepath or "(unsaved file)"), ""]
    missing = [j for j in REQUIRED if j not in found]
    lines.append("REQUIRED JOINTS: %d of %d found." % (len(REQUIRED) - len(missing), len(REQUIRED)))
    for j in missing:
        lines.append("  MISSING   JOINT_%s" % j)
    for name in unknown:
        near = difflib.get_close_matches(joint_name(name), REQUIRED + OPTIONAL, 1, 0.5)
        lines.append("  MISNAMED  %s  (not a joint the game knows%s)" % (name, ": did you mean JOINT_%s?" % near[0] if near else ""))
    for name in twice:
        lines.append("  TWICE     %s  (the same joint is in the file more than once: the game uses the first)" % name)
    have = [j for j in OPTIONAL if j in found]
    lines.append("OPTIONAL JOINTS: %s." % (", ".join("JOINT_" + j for j in have) if have else "none"))
    for j in [x for x in OPTIONAL if x not in found]:
        lines.append("  not in the file: JOINT_%s (the base machine's measure is used; the builder's sliders can set it)" % j)

    lines.append("")
    lines.append("REST POSE (limbs should hang straight down):")
    ok = True
    for a, b in STRAIGHT:
        if a in found and b in found:
            d = found[b][1] - found[a][1]
            off = (d.x ** 2 + d.y ** 2) ** 0.5  # Blender is Z up: sideways and forward are X and Y
            if off > 0.08 * abs(d.z) + 0.05:
                ok = False
                lines.append("  JOINT_%s is %.2f m off straight under JOINT_%s (over %.2f m): the game hangs it straight" % (b, off, a, abs(d.z)))
    if ok:
        lines.append("  fine")
    if "hips" in found:
        lines.append("  the hips are %.2f m over the ground (the F-4's: 10.40 m)" % found["hips"][1].z)

    lines.append("")
    lines.append("MESHES:")
    loose = []
    plain = set()
    weighted = 0
    for ob in bpy.data.objects:
        if ob.type != "MESH":
            continue
        up = ob
        on = None
        while up is not None and on is None:
            if up.parent is not None and up.parent_type == "BONE" and joint_name(up.parent_bone or "") is not None:
                on = up.parent_bone
            elif up.parent is not None and joint_name(up.parent.name) is not None:
                on = up.parent.name
            up = up.parent
        skinned = any(m.type == "ARMATURE" for m in ob.modifiers) and any(joint_name(g.name) is not None for g in ob.vertex_groups)
        if skinned:
            weighted += 1
        if on is None and not skinned:
            loose.append(ob.name)
        for slot in ob.material_slots:
            nm = strip_number(slot.material.name) if slot.material else ""
            if nm not in COLOURS and nm.rpartition("_")[2] not in COLOURS and strip_number(ob.name).rpartition("_")[2] not in COLOURS:
                plain.add(slot.material.name if slot.material else "(no material) on " + ob.name)
    for name in loose:
        lines.append("  NOT ON A JOINT  %s  (parent it to its JOINT_<part>, or weight it to the bones: it is left out otherwise)" % name)
    if weighted:
        lines.append("  %d mesh(es) weighted to the bones: each triangle goes to the bone that weighs most on it (parts are rigid)" % weighted)
    if plain:
        lines.append("  painted the livery's MAIN colour (name a material lt, dk, red, fr ... to choose): " + ", ".join(sorted(plain)))
    if not loose and not plain:
        lines.append("  fine")

    lines.append("")
    lines.append("FACING (the game draws only the front of each face):")
    inside_out = []
    mixed = []
    for ob in bpy.data.objects:
        if ob.type != "MESH" or len(ob.data.polygons) == 0:
            continue
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        closed = all(e.is_manifold for e in bm.edges)
        turned = sum(1 for e in bm.edges if e.is_manifold and not e.is_contiguous)
        if turned:
            mixed.append((ob.name, turned))
        elif closed and bm.calc_volume(signed=True) < 0.0:
            inside_out.append(ob.name)
        bm.free()
    for name in inside_out:
        lines.append("  INSIDE OUT  %s  (its faces point inwards. The game turns a closed piece like this round itself, but fix it here:"
                     " Edit Mode, select all, Mesh > Normals > Recalculate Outside)" % name)
    for name, n in mixed:
        lines.append("  MIXED       %s  (%d edge(s) between faces pointing opposite ways: the wrong ones show their back, which the game"
                     " doesn't draw. Edit Mode, select all, Mesh > Normals > Recalculate Outside)" % (name, n))
    if not inside_out and not mixed:
        lines.append("  fine")

    lines.append("")
    bad = len(missing) + len(unknown) + len(loose) + len(inside_out) + len(mixed)
    lines.append("RESULT: %s" % ("ready to export (File > Export > glTF 2.0, Format: glTF Binary .glb)." if bad == 0
                                 else "%d thing(s) to fix above. The builder still loads what it can." % bad))
    text = "\n".join(lines)
    print(text)
    block = bpy.data.texts.get("TSF CHECK") or bpy.data.texts.new("TSF CHECK")
    block.clear()
    block.write(text + "\n")


main()
