import bpy, math, os
import numpy as np
D = os.path.dirname(bpy.data.filepath)
TEXD = os.path.join(D, "textures"); os.makedirs(TEXD, exist_ok=True)

def lerpc(stops, x):
    x = np.clip(x, 0, 1)
    out = np.zeros(x.shape + (3,))
    for (a, ca), (b, cb) in zip(stops[:-1], stops[1:]):
        m = (x >= a) & (x <= b)
        f = ((x - a) / max(b - a, 1e-6))[m][:, None]
        out[m] = np.array(ca) * (1 - f) + np.array(cb) * f
    return out

def make_atlas(W=512, H=512):
    # u (x) — вдоль орбиты: хвост navy → violet → magenta-rose у головы
    u = (np.arange(W) + 0.5) / W
    v = (np.arange(H) + 0.5) / H          # v=0 низ изображения (как UV в Blender)
    U, V = np.meshgrid(u, v)
    grad = lerpc([(0, (0.05, 0.10, 0.45)), (0.45, (0.42, 0.14, 0.95)), (0.85, (0.92, 0.22, 0.68)), (1, (1.0, 0.45, 0.80))], U)
    col = np.zeros((H, W, 3)); emi = np.zeros((H, W))
    vine = V < 0.5
    vr = V / 0.5                            # 0..1 по окружности лозы
    # две тонкие энергетические «жилы» на тёмной лозе (из-за закрутки трубки идут спиралью)
    vein = np.exp(-((vr - 0.18) / 0.035) ** 2) + 0.7 * np.exp(-((vr - 0.66) / 0.025) ** 2)
    core = np.array((0.012, 0.012, 0.035))
    c_vine = core * (1 - 0.6 * vein[..., None]) + grad * (0.10 + 0.9 * vein[..., None])
    col[vine] = c_vine[vine]; emi[vine] = (0.06 + 0.94 * np.clip(vein, 0, 1))[vine]
    # шипы: основание тёмное, к кончику — горячий magenta с белой точкой
    ta = np.clip((V - 0.5) / 0.5, 0, 1)
    tip = ta ** 2.2
    c_th = core * (1 - tip[..., None]) + lerpc([(0, (0.30, 0.10, 0.75)), (0.7, (0.95, 0.25, 0.70)), (1, (1.0, 0.85, 0.95))], ta) * tip[..., None]
    col[~vine] = c_th[~vine]; emi[~vine] = (0.03 + 0.97 * tip)[~vine]
    return col, emi

def save_img(name, arr, alpha=None):
    H, W = arr.shape[:2]
    img = bpy.data.images.get(name) or bpy.data.images.new(name, W, H, alpha=True)
    if img.size[0] != W: img.scale(W, H)
    px = np.ones((H, W, 4)); px[..., :3] = arr
    if alpha is not None: px[..., 3] = alpha
    img.pixels.foreach_set(px.astype(np.float32).ravel())
    img.filepath_raw = os.path.join(TEXD, name + ".png"); img.file_format = "PNG"; img.save()
    return img

def petal_tex(W=256, H=256):
    u = (np.arange(W) + 0.5) / W; v = (np.arange(H) + 0.5) / H
    U, V = np.meshgrid(u, v)
    c = lerpc([(0, (1.0, 0.86, 0.93)), (0.55, (0.97, 0.52, 0.78)), (1, (0.78, 0.28, 0.72))], V)
    vein = np.exp(-((U - 0.5) / 0.02) ** 2) * 0.25 * (1 - V)
    c = c * (1 - vein[..., None]) + vein[..., None] * np.array((1, 1, 1))
    return c

def mat(name):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    return m, nt

def setup():
    col, emi = make_atlas()
    atlas = save_img("EH_Orbit_Atlas", col)
    emask = save_img("EH_Orbit_EmissiveMask", np.repeat(emi[..., None], 3, axis=2))
    ptex = save_img("EH_Petal_Color", petal_tex())
    # --- CORE: тёмная лоза/шипы + эмиссия по маске (как SurfaceAppearance ColorMap + Emissive в Roblox)
    m, nt = mat("EH_M_OrbitCore")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    ti = nt.nodes.new("ShaderNodeTexImage"); ti.image = atlas; ti.interpolation = "Linear"; ti.extension = "EXTEND"
    tm = nt.nodes.new("ShaderNodeTexImage"); tm.image = emask; tm.image.colorspace_settings.name = "Non-Color"; tm.extension = "EXTEND"
    mul = nt.nodes.new("ShaderNodeMix"); mul.data_type = "RGBA"; mul.blend_type = "MULTIPLY"; mul.inputs[0].default_value = 1
    nt.links.new(ti.outputs[0], mul.inputs[6]); nt.links.new(tm.outputs[0], mul.inputs[7])
    pw = nt.nodes.new("ShaderNodeValue"); pw.name = "EmitPower"; pw.outputs[0].default_value = 6.0
    nt.links.new(ti.outputs[0], bsdf.inputs["Base Color"])
    nt.links.new(mul.outputs[2], bsdf.inputs["Emission Color"])
    nt.links.new(pw.outputs[0], bsdf.inputs["Emission Strength"])
    bsdf.inputs["Roughness"].default_value = 0.32
    bsdf.inputs["Specular IOR Level"].default_value = 0.6
    nt.links.new(bsdf.outputs[0], out.inputs[0])
    # --- RIM: светящаяся кромка (fresnel). В Roblox — MeshPart Material=ForceField поверх core
    m2, nt2 = mat("EH_M_OrbitRim")
    m2.surface_render_method = "BLENDED"; m2.use_transparency_overlap = False
    o2 = nt2.nodes.new("ShaderNodeOutputMaterial")
    lw = nt2.nodes.new("ShaderNodeLayerWeight"); lw.inputs[0].default_value = 0.25
    pw2 = nt2.nodes.new("ShaderNodeMath"); pw2.operation = "POWER"; pw2.inputs[1].default_value = 3.5
    nt2.links.new(lw.outputs["Facing"], pw2.inputs[0])
    uvn = nt2.nodes.new("ShaderNodeUVMap")
    sep = nt2.nodes.new("ShaderNodeSeparateXYZ"); nt2.links.new(uvn.outputs[0], sep.inputs[0])
    cr = nt2.nodes.new("ShaderNodeValToRGB")
    e = cr.color_ramp.elements
    e[0].position = 0.0; e[0].color = (0.10, 0.25, 1.0, 1)
    e[1].position = 1.0; e[1].color = (1.0, 0.25, 0.75, 1)
    mid = e.new(0.45); mid.color = (0.55, 0.18, 1.0, 1)
    nt2.links.new(sep.outputs[0], cr.inputs[0])
    em = nt2.nodes.new("ShaderNodeEmission"); nt2.links.new(cr.outputs[0], em.inputs[0])
    rs = nt2.nodes.new("ShaderNodeValue"); rs.name = "RimPower"; rs.outputs[0].default_value = 5.0
    nt2.links.new(rs.outputs[0], em.inputs[1])
    tr = nt2.nodes.new("ShaderNodeBsdfTransparent")
    mx = nt2.nodes.new("ShaderNodeMixShader")
    nt2.links.new(pw2.outputs[0], mx.inputs[0]); nt2.links.new(tr.outputs[0], mx.inputs[1]); nt2.links.new(em.outputs[0], mx.inputs[2])
    nt2.links.new(mx.outputs[0], o2.inputs[0])
    # --- PETAL
    m3, nt3 = mat("EH_M_Petal")
    o3 = nt3.nodes.new("ShaderNodeOutputMaterial"); b3 = nt3.nodes.new("ShaderNodeBsdfPrincipled")
    t3 = nt3.nodes.new("ShaderNodeTexImage"); t3.image = ptex
    nt3.links.new(t3.outputs[0], b3.inputs["Base Color"]); nt3.links.new(t3.outputs[0], b3.inputs["Emission Color"])
    b3.inputs["Emission Strength"].default_value = 0.35; b3.inputs["Roughness"].default_value = 0.55
    b3.inputs["Subsurface Weight"].default_value = 0.25
    nt3.links.new(b3.outputs[0], o3.inputs[0])
    # --- BALL
    m4, nt4 = mat("EH_M_BallWhite"); o4 = nt4.nodes.new("ShaderNodeOutputMaterial"); b4 = nt4.nodes.new("ShaderNodeBsdfPrincipled")
    b4.inputs["Roughness"].default_value = 0.7; b4.inputs["Specular IOR Level"].default_value = 0.25; nt4.links.new(b4.outputs[0], o4.inputs[0])
    import mathutils
    tc = nt4.nodes.new("ShaderNodeTexCoord")
    nrm = nt4.nodes.new("ShaderNodeVectorMath"); nrm.operation = "NORMALIZE"; nt4.links.new(tc.outputs["Object"], nrm.inputs[0])
    phi = (1 + 5 ** 0.5) / 2
    C = [mathutils.Vector(v).normalized() for v in [(0,1,phi),(0,-1,phi),(0,1,-phi),(0,-1,-phi),(1,phi,0),(-1,phi,0),(1,-phi,0),(-1,-phi,0),(phi,0,1),(-phi,0,1),(phi,0,-1),(-phi,0,-1)]]
    prev = None
    for c in C:
        dp = nt4.nodes.new("ShaderNodeVectorMath"); dp.operation = "DOT_PRODUCT"; dp.inputs[1].default_value = c
        nt4.links.new(nrm.outputs[0], dp.inputs[0])
        if prev is None:
            prev = dp.outputs["Value"]
        else:
            mx = nt4.nodes.new("ShaderNodeMath"); mx.operation = "MAXIMUM"
            nt4.links.new(prev, mx.inputs[0]); nt4.links.new(dp.outputs["Value"], mx.inputs[1]); prev = mx.outputs[0]
    mr = nt4.nodes.new("ShaderNodeMapRange"); mr.inputs["From Min"].default_value = 0.952; mr.inputs["From Max"].default_value = 0.958
    nt4.links.new(prev, mr.inputs["Value"])
    mix = nt4.nodes.new("ShaderNodeMix"); mix.data_type = "RGBA"
    mix.inputs[6].default_value = (0.85, 0.86, 0.9, 1); mix.inputs[7].default_value = (0.015, 0.015, 0.02, 1)
    nt4.links.new(mr.outputs[0], mix.inputs[0]); nt4.links.new(mix.outputs[2], b4.inputs["Base Color"])
    m5, nt5 = mat("EH_M_BallBlack"); o5 = nt5.nodes.new("ShaderNodeOutputMaterial"); b5 = nt5.nodes.new("ShaderNodeBsdfPrincipled")
    b5.inputs["Base Color"].default_value = (0.015, 0.015, 0.02, 1); b5.inputs["Roughness"].default_value = 0.4; nt5.links.new(b5.outputs[0], o5.inputs[0])
    for o in bpy.data.collections["EH_BallOrbit"].all_objects:
        if o.type != "MESH": continue
        o.data.materials.clear()
        if o.name.endswith("_core"): o.data.materials.append(m)
        elif o.name.endswith("_rim"): o.data.materials.append(m2)
        elif o.name.startswith("EH_Petal"): o.data.materials.append(m3)
        elif o.name == "EH_Ball": o.data.materials.append(m4); o.data.materials.append(m5)
    # --- мир, свет, камера, EEVEE, bloom
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 1280, 720
    sc.render.fps = 30
    w = sc.world or bpy.data.worlds.new("World"); sc.world = w; w.use_nodes = True
    bg = w.node_tree.nodes.get("Background"); bg.inputs[0].default_value = (0.006, 0.007, 0.014, 1); bg.inputs[1].default_value = 1.0
    sc.view_settings.view_transform = "AgX"; sc.view_settings.look = "AgX - Medium High Contrast"
    def light(name, typ, loc, rot, energy, color, size=1.0):
        L = bpy.data.objects.get(name)
        if not L:
            ld = bpy.data.lights.new(name, typ); L = bpy.data.objects.new(name, ld); bpy.data.collections["EH_BallOrbit"].objects.link(L)
        L.location = loc; L.rotation_euler = rot; L.data.energy = energy; L.data.color = color
        if typ == "AREA": L.data.size = size
        return L
    light("EH_KeyLight", "AREA", (-2.5, -3.0, 3.2), (math.radians(50), 0, math.radians(-38)), 260, (0.75, 0.8, 1.0), 2.5)
    light("EH_RimLight", "AREA", (2.6, 3.2, 1.6), (math.radians(-70), 0, math.radians(140)), 420, (0.6, 0.3, 1.0), 2.0)
    cam = bpy.data.objects.get("EH_Cam")
    if not cam:
        cam = bpy.data.objects.new("EH_Cam", bpy.data.cameras.new("EH_Cam")); bpy.data.collections["EH_BallOrbit"].objects.link(cam)
    cam.data.lens = 50
    import mathutils
    eye = mathutils.Vector((4.8, -6.5, 2.1)); tgt = mathutils.Vector((0.3, 0, 0.0))
    cam.location = eye; cam.rotation_euler = (tgt - eye).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    # bloom через компоновщик (Glare/Bloom), умеренный
    sc.use_nodes = True
    ct = sc.compositing_node_group if hasattr(sc, "compositing_node_group") else sc.node_tree
    if ct is None:
        ct = bpy.data.node_groups.new("EH_Comp", "CompositorNodeTree"); sc.compositing_node_group = ct
    ct.nodes.clear()
    rl = ct.nodes.new("CompositorNodeRLayers")
    gl = ct.nodes.new("CompositorNodeGlare")
    gl.inputs["Type"].default_value = "Bloom"; gl.inputs["Threshold"].default_value = 0.9
    gl.inputs["Strength"].default_value = 0.55; gl.inputs["Size"].default_value = 0.55
    outn = None
    for typ in ("NodeGroupOutput", "CompositorNodeComposite"):
        try:
            outn = ct.nodes.new(typ); break
        except Exception:
            continue
    if outn.bl_idname == "NodeGroupOutput" and not ct.interface.items_tree:
        ct.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
    ct.links.new(rl.outputs["Image"], gl.inputs[0])
    ct.links.new(gl.outputs[0], outn.inputs[0])
    print("glare inputs:", [i.name for i in gl.inputs])
    return gl
