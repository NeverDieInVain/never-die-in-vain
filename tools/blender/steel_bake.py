"""The bare-steel albedo bake shared by the TSF's blades (the Type-79's, lifted out for the Type-65 knife,
2026-10-16): a joined mesh with its parts' colours as the "Col" colour attribute, UV-unwrapped; baked to one
albedo: the colours, a bare-steel tile box-projected over them (its tone multiplied in), bright worn edges,
fine scratches along the blade, grime and AO in the recesses. Then the material is swapped for a plain
Principled one reading the bake (what the glb exports). Run inside Blender (bpy).

    import steel_bake; steel_bake.bake(obj, png_path, tile_path, tex=1024, tile_m=2.0)
"""
import bpy
import math

nt = None
N = None
L = None


def math_(op, a, b=None, clamp=False):
    n = N("ShaderNodeMath")
    n.operation = op
    n.use_clamp = clamp
    for i, v in enumerate((a, b)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            n.inputs[i].default_value = v
        else:
            L(v, n.inputs[i])
    return n.outputs[0]


def mix(a, b, t):
    """a + (b - a) * t on colours (vector maths: no version-dependent mix sockets)."""
    d = N("ShaderNodeVectorMath")
    d.operation = "SUBTRACT"
    for i, v in enumerate((b, a)):
        if isinstance(v, tuple):
            d.inputs[i].default_value = v
        else:
            L(v, d.inputs[i])
    sc_ = N("ShaderNodeVectorMath")
    sc_.operation = "SCALE"
    L(d.outputs[0], sc_.inputs[0])
    if isinstance(t, (int, float)):
        sc_.inputs["Scale"].default_value = t
    else:
        L(t, sc_.inputs["Scale"])
    ad = N("ShaderNodeVectorMath")
    ad.operation = "ADD"
    L(sc_.outputs[0], ad.inputs[0])
    if isinstance(a, tuple):
        ad.inputs[1].default_value = a
    else:
        L(a, ad.inputs[1])
    return ad.outputs[0]




def bake(obj, png, tile_path, tex=1024, tile_m=2.0, edge_r=0.03, ao_d=0.4, metallic=0.6, roughness=0.45):
    global nt, N, L
    sc = bpy.context.scene
    img = bpy.data.images.new(obj.name + "_albedo", tex, tex, alpha=False)
    mat = bpy.data.materials.new(obj.name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    N = nt.nodes.new
    L = nt.links.new
    vc = N("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    col = vc.outputs["Color"]
    tc = N("ShaderNodeTexCoord")
    # Edges: where the bevelled normal leaves the face's own normal: worn bright steel.
    bev = N("ShaderNodeBevel")
    bev.inputs["Radius"].default_value = edge_r
    bev.samples = 8
    geo = N("ShaderNodeNewGeometry")
    dot = N("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    L(bev.outputs[0], dot.inputs[0])
    L(geo.outputs["Normal"], dot.inputs[1])
    edge = math_("MULTIPLY", math_("SUBTRACT", 1.0, dot.outputs["Value"]), 9.0, clamp=True)
    lum = N("ShaderNodeRGBToBW")
    L(col, lum.inputs[0])
    edge = math_("MULTIPLY", edge, math_("GREATER_THAN", lum.outputs[0], 0.15))  # (no wear on the black grip's facets or the dark grooves)
    ao = N("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = ao_d
    ao.samples = 16


    def noise(scale, sx=1.0, sy=1.0, sz=1.0, detail=4.0):
        mp = N("ShaderNodeMapping")
        L(tc.outputs["Object"], mp.inputs["Vector"])
        mp.inputs["Scale"].default_value = (sx, sy, sz)
        nz = N("ShaderNodeTexNoise")
        L(mp.outputs[0], nz.inputs["Vector"])
        nz.inputs["Scale"].default_value = scale
        nz.inputs["Detail"].default_value = detail
        return nz.outputs["Fac"]


    grime = math_("MULTIPLY", math_("SUBTRACT", noise(1.4), 0.45), 2.0, clamp=True)
    # (scratches stretched along the blade: the sword frame's z is the grip's and roughly the blade's axis)
    scr = math_("MULTIPLY", math_("SUBTRACT", noise(10.0, 6.0, 6.0, 0.25, 8.0), 0.66), 9.0, clamp=True)
    # GPT's bare-steel tile, box-projected (a tile every 2 m), turned so its grain (the image's horizontal)
    # runs along the blade on the flats; its tone about its mean multiplied into the colours.
    tile = bpy.data.images.load(tile_path)
    tile.colorspace_settings.name = "Non-Color"
    mp = N("ShaderNodeMapping")
    L(tc.outputs["Object"], mp.inputs["Vector"])
    mp.inputs["Rotation"].default_value = (math.radians(90.0), 0.0, 0.0)
    mp.inputs["Scale"].default_value = (1.0 / tile_m, 1.0 / tile_m, 1.0 / tile_m)
    ti = N("ShaderNodeTexImage")
    ti.image = tile
    ti.projection = "BOX"
    ti.projection_blend = 0.3
    ti.extension = "REPEAT"
    L(mp.outputs[0], ti.inputs["Vector"])
    bw = N("ShaderNodeRGBToBW")
    L(ti.outputs["Color"], bw.inputs[0])
    tf = math_("ADD", math_("MULTIPLY", math_("SUBTRACT", math_("DIVIDE", bw.outputs[0], 0.444), 1.0), 2.2), 1.0)
    tf = math_("MINIMUM", math_("MAXIMUM", tf, 0.65), 1.7)
    mul = N("ShaderNodeVectorMath")
    mul.operation = "SCALE"
    L(col, mul.inputs[0])
    L(tf, mul.inputs["Scale"])
    col = mul.outputs[0]
    # Wear: bright worn edges, scratches, grime and AO.
    col = mix(col, (0.72, 0.71, 0.68), math_("MULTIPLY", edge, 0.6))
    col = mix(col, (0.62, 0.61, 0.58), math_("MULTIPLY", scr, 0.3))
    col = mix(col, (0.12, 0.1, 0.08), math_("MULTIPLY", grime, 0.25))
    aod = math_("POWER", ao.outputs["AO"], 1.6)
    col = mix((0.02, 0.02, 0.02), col, math_("ADD", math_("MULTIPLY", aod, 0.75), 0.25))
    # (the colours above are authored as sRGB, as the game's vertex colours were: to linear for the bake)
    spc = N("ShaderNodeSeparateColor")
    L(col, spc.inputs[0])
    cmb = N("ShaderNodeCombineColor")
    for i in range(3):
        L(math_("POWER", spc.outputs[i], 2.2), cmb.inputs[i])
    em = N("ShaderNodeEmission")
    L(cmb.outputs[0], em.inputs["Color"])
    out = N("ShaderNodeOutputMaterial")
    L(em.outputs[0], out.inputs["Surface"])
    it = N("ShaderNodeTexImage")
    it.image = img
    nt.nodes.active = it
    it.select = True
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 24
    sc.cycles.device = "CPU"
    bpy.ops.object.bake(type="EMIT", margin=6, use_clear=True)

    bpy.context.view_layer.objects.active = obj
    for o in sc.objects:
        o.select_set(o == obj)
    bpy.ops.object.bake(type="EMIT", margin=6, use_clear=True)
    img.filepath_raw = png
    img.file_format = "PNG"
    img.save()
    nt.nodes.clear()
    bsdf = N("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    it = N("ShaderNodeTexImage")
    it.image = img
    L(it.outputs["Color"], bsdf.inputs["Base Color"])
    out = N("ShaderNodeOutputMaterial")
    L(bsdf.outputs[0], out.inputs["Surface"])
    obj.data.color_attributes.remove(obj.data.color_attributes["Col"])
    return img
