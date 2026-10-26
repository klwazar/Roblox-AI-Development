"""EH_Contact3D_Prototype — сборка сцены и трёх 3D-модулей VFX удара (Blender 5.2, EEVEE).
Запуск внутри EH_Contact3D_Prototype.blend: exec(open(r'...\\eh_contact3d_build.py').read()).
Всё строится из мешей с фиксированной геометрией; анимация = transform/видимость (obj.color.a) по кадрам —
то, что Roblox воспроизводит через MeshPart.CFrame/Size/Transparency из Luau. Никаких billboard-спрайтов."""
import bpy, bmesh, math, random, os
from mathutils import Vector, Matrix, Quaternion

ROOT = r"C:\Users\qusa\Desktop\AuraVFX_Meshes\event_horizon_vfx\contact3d"
TEX = os.path.join(ROOT, "tex")
sc = bpy.context.scene
sc.render.fps = 30
sc.frame_start, sc.frame_end = 1, 74
R = random.Random(43)

INK = (0.02, 0.012, 0.07); NAVY = (0.06, 0.05, 0.32); VIOLET = (0.46, 0.14, 1.0); MAGENTA = (1.0, 0.18, 0.72); HOT = (1.0, 0.86, 1.0)

# ---------------- очистка прошлых сборок ----------------
for c in list(bpy.data.collections):
    if c.name.startswith("EH_FX_"):
        for o in list(c.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.collections.remove(c)
def coll(name):
    c = bpy.data.collections.new(name); sc.collection.children.link(c); return c

ball = bpy.data.objects["V24_Ball"]; rfoot = bpy.data.objects["RightFoot"]; rleg = bpy.data.objects["RightLowerLeg"]
BALL_R = ball.dimensions.x / 2

def ev(o):
    return o.evaluated_get(bpy.context.evaluated_depsgraph_get())
def verts_world(o):
    e = ev(o); m = e.matrix_world; return [m @ v.co for v in e.data.vertices]
def setf(f):
    sc.frame_set(int(math.floor(f)), subframe=f - math.floor(f))

# ---------------- контакт: реальный кадр касания ----------------
best = None
for i in range(400, 450):
    f = i / 10
    setf(f)
    bc = ball.matrix_world.translation.copy()
    vs = verts_world(rfoot)
    d = min((v - bc).length for v in vs)
    if d <= BALL_R and best is None:
        best = f
F_CONTACT = best or 43.0
setf(F_CONTACT)
BC = ball.matrix_world.translation.copy()
vs = verts_world(rfoot)
toe_i = min(range(len(vs)), key=lambda i: (vs[i] - BC).length)
TOE = vs[toe_i]
P_CONTACT = BC + (TOE - BC).normalized() * BALL_R
setf(46)
FLIGHT = (ball.matrix_world.translation - BC).normalized()
print("contact frame", F_CONTACT, "P", P_CONTACT, "flight", FLIGHT)

# ---------------- материалы ----------------
def img(name):
    p = os.path.join(TEX, name + ".png")
    im = bpy.data.images.get(name + ".png") or bpy.data.images.load(p)
    im.reload(); return im

def fx_mat(name, tex=None, color=(1, 1, 1), strength=3.0, attr_t=False):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Strength"].default_value = strength
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    oi = nt.nodes.new("ShaderNodeObjectInfo")
    mul = nt.nodes.new("ShaderNodeMath"); mul.operation = "MULTIPLY"
    if tex:
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = img(tex); t.extension = "CLIP"
        cm = nt.nodes.new("ShaderNodeMixRGB"); cm.blend_type = "MULTIPLY"; cm.inputs[0].default_value = 1.0
        nt.links.new(t.outputs["Color"], cm.inputs[1]); nt.links.new(oi.outputs["Color"], cm.inputs[2])
        nt.links.new(cm.outputs[0], em.inputs["Color"])
        nt.links.new(t.outputs["Alpha"], mul.inputs[0])
    else:
        em.inputs["Color"].default_value = (*color, 1)
        cm = nt.nodes.new("ShaderNodeMixRGB"); cm.blend_type = "MULTIPLY"; cm.inputs[0].default_value = 1.0
        cm.inputs[1].default_value = (*color, 1)
        nt.links.new(oi.outputs["Color"], cm.inputs[2]); nt.links.new(cm.outputs[0], em.inputs["Color"])
        mul.inputs[0].default_value = 1.0
    nt.links.new(oi.outputs["Alpha"], mul.inputs[1])
    nt.links.new(mul.outputs[0], mix.inputs[0])
    nt.links.new(tr.outputs[0], mix.inputs[1]); nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    try:
        m.surface_render_method = "BLENDED"
    except Exception:
        m.blend_method = "BLEND"
    m.use_backface_culling = False
    return m

def ink_mat(name, tex=None):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Color"].default_value = (*INK, 1); em.inputs["Strength"].default_value = 1.0
    tr = nt.nodes.new("ShaderNodeBsdfTransparent"); mix = nt.nodes.new("ShaderNodeMixShader")
    oi = nt.nodes.new("ShaderNodeObjectInfo"); mul = nt.nodes.new("ShaderNodeMath"); mul.operation = "MULTIPLY"
    if tex:
        t = nt.nodes.new("ShaderNodeTexImage"); t.image = img(tex); t.extension = "CLIP"
        nt.links.new(t.outputs["Alpha"], mul.inputs[0])
    else:
        mul.inputs[0].default_value = 0.9
    nt.links.new(oi.outputs["Alpha"], mul.inputs[1]); nt.links.new(mul.outputs[0], mix.inputs[0])
    nt.links.new(tr.outputs[0], mix.inputs[1]); nt.links.new(em.outputs[0], mix.inputs[2]); nt.links.new(mix.outputs[0], out.inputs["Surface"])
    try:
        m.surface_render_method = "BLENDED"
    except Exception:
        m.blend_method = "BLEND"
    m.use_backface_culling = False
    return m

def mesh_obj(name, verts, faces, uvs=None, col=None, mat=None):
    me = bpy.data.meshes.new(name); me.from_pydata(verts, [], faces); me.update()
    if uvs:
        uvl = me.uv_layers.new(name="UVMap")
        for poly in me.polygons:
            for li in poly.loop_indices:
                uvl.data[li].uv = uvs[me.loops[li].vertex_index]
    o = bpy.data.objects.new(name, me)
    (col or sc.collection).objects.link(o)
    if mat: me.materials.append(mat)
    return o

def key_vis(o, keys):
    """keys: [(frame, alpha, (r,g,b) or None)] → obj.color (RGB — тинт, A — видимость)."""
    for f, a, rgb in keys:
        c = list(o.color)
        if rgb: c[0], c[1], c[2] = rgb
        c[3] = a
        o.color = c
        o.keyframe_insert("color", frame=f)
def key_scale(o, keys):
    for f, s in keys:
        o.scale = s if isinstance(s, (tuple, list, Vector)) else (s, s, s)
        o.keyframe_insert("scale", frame=f)

# ---------------- окружение и персонаж (Roblox-подобные плоские цвета) ----------------
def flat(name, rgb, rough=0.6):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True; b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*rgb, 1); b.inputs["Roughness"].default_value = rough
    return m
SKIN = flat("EH_Skin", (0.78, 0.55, 0.42)); SHIRT = flat("EH_Shirt", (0.035, 0.04, 0.13)); PANTS = flat("EH_Pants", (0.02, 0.02, 0.028), 0.45)
for o in bpy.data.objects:
    if o.type != "MESH" or o.parent is None or o.parent.name != "__Rig": continue
    n = o.name
    m = SKIN if ("Head" in n or "Hand" in n or "LowerArm" in n) else SHIRT if ("Torso" in n or "UpperArm" in n) else PANTS
    o.data.materials.clear(); o.data.materials.append(m)
# мяч: белый с тёмными панелями (Voronoi)
bm_ = bpy.data.materials.get("EH_Ball") or bpy.data.materials.new("EH_Ball"); bm_.use_nodes = True
nt = bm_.node_tree; b = nt.nodes.get("Principled BSDF")
for n in list(nt.nodes):
    if n.type == "TEX_VORONOI" or n.type == "VALTORGB": nt.nodes.remove(n)
vor = nt.nodes.new("ShaderNodeTexVoronoi"); vor.inputs["Scale"].default_value = 3.2
tc = nt.nodes.new("ShaderNodeTexCoord")
ramp = nt.nodes.new("ShaderNodeValToRGB"); ramp.color_ramp.elements[0].position = 0.5; ramp.color_ramp.elements[0].color = (0.92, 0.92, 0.95, 1)
ramp.color_ramp.elements[1].position = 0.51; ramp.color_ramp.elements[1].color = (0.02, 0.02, 0.03, 1)
nt.links.new(tc.outputs["Object"], vor.inputs["Vector"]); nt.links.new(vor.outputs["Color"], ramp.inputs[0]); nt.links.new(ramp.outputs[0], b.inputs["Base Color"]); b.inputs["Roughness"].default_value = 0.35
ball.data.materials.clear(); ball.data.materials.append(bm_)
for p in ball.data.polygons: p.use_smooth = True
gnd = bpy.data.objects.get("V24_Ground")
if gnd:
    gm = flat("EH_Grass", (0.03, 0.085, 0.035), 0.9); gnd.data.materials.clear(); gnd.data.materials.append(gm)

# мяч: микросжатие в контакте + вращение после удара (backspin)
f0 = math.floor(F_CONTACT)
ball.animation_data_create()
for f, s in ((f0 - 1, (1, 1, 1)), (f0, (1.07, 0.86, 1.07)), (f0 + 1, (0.95, 1.1, 0.95)), (f0 + 3, (1, 1, 1))):
    ball.scale = s; ball.keyframe_insert("scale", frame=f)
ball.rotation_mode = "XYZ"
for f, r in ((1, 0.0), (f0, 0.0), (74, -38.0)):
    ball.rotation_euler = (r, 0, 0); ball.keyframe_insert("rotation_euler", frame=f)
for fc in ball.animation_data.action.fcurves if hasattr(ball.animation_data.action, "fcurves") else []:
    if fc.data_path == "rotation_euler":
        for k in fc.keyframe_points: k.interpolation = "LINEAR"

# ================= МОДУЛЬ B: EH_KickSweep3D =================
# Поверхность, которую реально заметают голень и стопа на хлёсте (кадры f0-6 → контакт): лента между точкой
# на голени и носком, по фактической траектории. Порезана на сегменты по времени → видимость сегментов = «рост» мазка.
CB = coll("EH_FX_B_KickSweep3D")
leg_vs = verts_world(rleg)
setf(F_CONTACT)
lv = verts_world(rleg)
shin_i = max(range(len(lv)), key=lambda i: (lv[i] - TOE).length)   # верх голени (у колена)
SAMPLES = []
t0, t1, dt = F_CONTACT - 6.0, F_CONTACT + 0.5, 0.25
f = t0
while f <= t1 + 1e-6:
    setf(f)
    toe = verts_world(rfoot)[toe_i]; knee = verts_world(rleg)[shin_i]
    SAMPLES.append((f, knee, toe)); f += dt
NSEG = 8
per = math.ceil(len(SAMPLES) / NSEG)
mat_sweep = fx_mat("EH_M_Sweep", "T_EH_SweepBrush", strength=4.0)
mat_ink = ink_mat("EH_M_SweepInk", "T_EH_Ink")
sweep_objs = []
for k in range(NSEG):
    seg = SAMPLES[k * per: (k + 1) * per + 1]
    if len(seg) < 2: continue
    for layer in ("ink", "col"):
        verts, uvs, faces = [], [], []
        for j, (f, knee, toe) in enumerate(seg):
            gi = k * per + j
            u = gi / (len(SAMPLES) - 1)
            d = (toe - knee)
            inner = knee.lerp(toe, 0.66 if layer == "col" else 0.6)
            outer = toe + d.normalized() * (0.42 if layer == "col" else 0.5)
            if layer == "ink":   # подложка чуть позади (по нормали к движению) и шире — объём
                inner = inner - FLIGHT * 0.04; outer = outer - FLIGHT * 0.04
            verts += [inner, outer]; uvs += [(u, 0.0), (u, 1.0)]
            if j > 0:
                a = 2 * (j - 1); faces.append((a, a + 1, a + 3, a + 2))
        o = mesh_obj(f"EH_Sweep_{layer}_{k}", verts, faces, uvs, CB, mat_ink if layer == "ink" else mat_sweep)
        fs, fe = seg[0][0], seg[-1][0]
        # появляется, когда стопа проходит сегмент; живёт ~3 кадра; после контакта всё гаснет за 3 кадра
        # весь серп виден к моменту касания (старшие сегменты тусклее), затем гаснет за ~3 кадра — не висит
        appear = fs; age = (F_CONTACT - fs) / 6.0
        pk = (1.0 if layer == "col" else 0.85) * (1.0 - 0.45 * max(0.0, min(1.0, age)))
        keys = [(appear - 0.5, 0.0, None), (appear + 0.25, pk, None), (F_CONTACT + 0.8, pk * 0.9, None), (F_CONTACT + 3.2, 0.0, None)]
        key_vis(o, keys)
        sweep_objs.append(o)

# ================= МОДУЛЬ A: EH_ContactCore3D =================
CA = coll("EH_FX_A_ContactCore3D")
fwd = FLIGHT; side = fwd.cross(Vector((0, 0, 1))).normalized(); upv = side.cross(fwd).normalized()
mat_rib = fx_mat("EH_M_Rib", None, MAGENTA, strength=6.0)
mat_rib2 = fx_mat("EH_M_Rib2", None, VIOLET, strength=6.0)
mat_hot = fx_mat("EH_M_Hot", None, HOT, strength=8.0)
mat_coreink = ink_mat("EH_M_CoreInk")

def spike_mesh(name, origin, direction, length, r0, bend, sides=5, rings=9, mat=None, col=None):
    """Тонкий 3D-шип (сужается в остриё), изогнут; origin — точка роста (в локальном (0,0,0))."""
    direction = direction.normalized()
    a = direction.cross(Vector((0.31, 0.77, 0.55))).normalized(); b = direction.cross(a).normalized()
    verts, faces = [], []
    for i in range(rings):
        t = i / (rings - 1)
        c = direction * length * t + bend * (t * t)
        r = r0 * (1 - t) ** 1.3 * (1.0 if i else 0.6)
        for s in range(sides):
            an = 2 * math.pi * s / sides
            verts.append(c + (a * math.cos(an) + b * math.sin(an)) * r)
    for i in range(rings - 1):
        for s in range(sides):
            p0 = i * sides + s; p1 = i * sides + (s + 1) % sides
            faces.append((p0, p1, p1 + sides, p0 + sides))
    o = mesh_obj(name, verts, faces, None, col, mat); o.location = origin
    return o

# 1) направленный всплеск: тонкие рёбра-разломы веером ВПЕРЁД (по вылету) и в стороны, не назад к стопе
ribs = []
for i in range(16):
    az = R.uniform(-1.4, 1.4); el = R.uniform(-0.25, 0.85)
    d = (fwd * math.cos(az) * math.cos(el) + side * math.sin(az) * math.cos(el) + upv * math.sin(el)).normalized()
    if d.dot(fwd) < 0.05: d = (d + fwd * 0.6).normalized()
    L = R.uniform(0.7, 1.9) * (1.3 if abs(az) < 0.5 else 1.0)
    bend = (side * R.uniform(-0.25, 0.25) + upv * R.uniform(-0.1, 0.2)) * L
    o = spike_mesh(f"EH_Rib_{i}", P_CONTACT + d * 0.03, d, L, R.uniform(0.028, 0.05), bend, mat=(mat_rib if i % 2 else mat_rib2), col=CA)
    dl = R.uniform(0, 0.6)
    key_scale(o, [(F_CONTACT - 0.01 + dl, 0.001), (F_CONTACT + 0.6 + dl, 1.15), (F_CONTACT + 1.5 + dl, 1.0), (F_CONTACT + 3.2 + dl, (0.25, 1.3, 0.25))])
    key_vis(o, [(F_CONTACT - 0.02, 0.0, None), (F_CONTACT + dl, 1.0, HOT), (F_CONTACT + 1.2 + dl, 1.0, (1, 1, 1)), (F_CONTACT + 3.4 + dl, 0.0, None)])
    ribs.append(o)
# 2) маленькое тёмное ядро (неровное) прямо в точке касания, на поверхности мяча — не закрывает носок
bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=1.0, location=P_CONTACT + (P_CONTACT - BC).normalized() * 0.02)
core = bpy.context.active_object; core.name = "EH_DarkCore"
for v in core.data.vertices: v.co *= R.uniform(0.6, 1.25)
for c in core.users_collection: c.objects.unlink(core)
CA.objects.link(core); core.data.materials.append(mat_coreink)
core.scale = (0.001,) * 3
key_scale(core, [(F_CONTACT - 0.01, 0.001), (F_CONTACT + 0.3, 0.16), (F_CONTACT + 1.2, 0.12), (F_CONTACT + 2.2, 0.001)])
key_vis(core, [(F_CONTACT - 0.02, 0.0, None), (F_CONTACT, 1.0, None), (F_CONTACT + 2.2, 0.0, None)])
# горячая искра (белый — только на пике, крошечная)
bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1.0, location=P_CONTACT + (P_CONTACT - BC).normalized() * 0.05)
hot = bpy.context.active_object; hot.name = "EH_HotSpark"
for c in hot.users_collection: c.objects.unlink(hot)
CA.objects.link(hot); hot.data.materials.append(mat_hot)
key_scale(hot, [(F_CONTACT - 0.01, 0.001), (F_CONTACT + 0.2, (0.13, 0.05, 0.13)), (F_CONTACT + 0.9, (0.07, 0.02, 0.07)), (F_CONTACT + 1.6, 0.001)])
key_vis(hot, [(F_CONTACT - 0.02, 0.0, None), (F_CONTACT, 1.0, None), (F_CONTACT + 1.6, 0.0, None)])
# 3) трещины энергии по поверхности мяча (привязаны к мячу — летят и крутятся вместе с ним)
CR = []
mat_crack = fx_mat("EH_M_Crack", None, MAGENTA, strength=7.0)
setf(F_CONTACT)
bm_inv = ball.matrix_world.inverted()
for i in range(7):
    pts = []
    pdir = (P_CONTACT - BC).normalized()
    tang = (fwd * R.uniform(0.3, 1) + side * R.uniform(-1, 1) + upv * R.uniform(-0.6, 1)).normalized()
    tang = (tang - pdir * tang.dot(pdir)).normalized()
    cur = pdir.copy()
    for s in range(9):
        pts.append(cur.copy())
        tang = (tang + Vector((R.uniform(-.5, .5), R.uniform(-.5, .5), R.uniform(-.5, .5)))).normalized()
        tang = (tang - cur * tang.dot(cur)).normalized()
        cur = (cur + tang * R.uniform(0.09, 0.16)).normalized()
    verts, faces = [], []
    for j, p in enumerate(pts):
        nrm = p
        t = j / (len(pts) - 1)
        nxt = pts[min(j + 1, len(pts) - 1)] - pts[max(j - 1, 0)]
        wv = nrm.cross(nxt).normalized() * 0.022 * (1 - t) ** 0.8
        wp = BC + p * (BALL_R * 1.012)
        verts += [wp + wv, wp - wv]
        if j: a = 2 * (j - 1); faces.append((a, a + 1, a + 3, a + 2))
    o = mesh_obj(f"EH_Crack_{i}", [bm_inv @ v for v in verts], faces, None, CA, mat_crack)
    o.parent = ball
    dl = i * 0.12
    key_vis(o, [(F_CONTACT - 0.02, 0.0, None), (F_CONTACT + dl, 1.0, HOT), (F_CONTACT + 1.0 + dl, 1.0, (1, 1, 1)), (F_CONTACT + 4.5, 0.0, None)])
    CR.append(o)

# ================= МОДУЛЬ C: EH_BallRelease3D =================
CC = coll("EH_FX_C_BallRelease3D")
# 1) рваный конус-ударная волна: рождается, когда мяч УЖЕ отделился (F_CONTACT+1), ось = вектор вылета, раскрыт назад
mat_shock = fx_mat("EH_M_Shock", "T_EH_ShockTorn", strength=4.0)
setf(F_CONTACT + 1.0)
REL = ball.matrix_world.translation.copy()
seg = 36
verts, faces, uvs = [], [], []
for ring, (rad, back) in enumerate(((0.5, 0.0), (1.05, -1.3))):
    for s in range(seg + 1):
        an = 2 * math.pi * s / seg
        verts.append(side * math.cos(an) * rad + upv * math.sin(an) * rad + fwd * back)
        uvs.append((s / seg, ring * 1.0))
for s in range(seg):
    faces.append((s, s + 1, seg + 1 + s + 1, seg + 1 + s))
shock = mesh_obj("EH_ShockCone", verts, faces, uvs, CC, mat_shock)
shock.location = REL - fwd * 0.2
key_scale(shock, [(F_CONTACT + 0.9, 0.3), (F_CONTACT + 2.0, 1.0), (F_CONTACT + 5.0, (1.6, 1.6, 1.6))])
key_vis(shock, [(F_CONTACT + 0.9, 0.0, None), (F_CONTACT + 1.3, 1.0, None), (F_CONTACT + 3.0, 0.7, None), (F_CONTACT + 5.0, 0.0, None)])
# 2) винтовой хлыст за мячом: 2 ленты по реальной траектории мяча, вращаются вокруг неё, короткая жизнь
mat_whip = fx_mat("EH_M_Whip", "T_EH_SweepBrush", strength=4.0)
PATH = []
f = F_CONTACT + 1.0
while f <= F_CONTACT + 9.0:
    setf(f); PATH.append((f, ball.matrix_world.translation.copy())); f += 0.25
for h in range(2):
    for k in range(0, len(PATH) - 4, 4):
        segp = PATH[k:k + 5]
        verts, faces, uvs = [], [], []
        for j, (f, p) in enumerate(segp):
            tt = (f - F_CONTACT)
            ang = tt * 2.2 + h * math.pi
            rad = 0.55 * math.exp(-tt * 0.08)
            off = side * math.cos(ang) * rad + upv * math.sin(ang) * rad
            w = 0.14 * (1.0 - 0.06 * tt)
            radial = off.normalized()
            c = p + off - fwd * 0.4
            verts += [c - radial * w, c + radial * w]
            u = (k + j) / (len(PATH) - 1)
            uvs += [(1 - u, 0.0), (1 - u, 1.0)]
            if j: a = 2 * (j - 1); faces.append((a, a + 1, a + 3, a + 2))
        o = mesh_obj(f"EH_Whip_{h}_{k // 4}", verts, faces, uvs, CC, mat_whip)
        fs = segp[0][0]
        key_vis(o, [(fs - 0.3, 0.0, None), (fs + 0.2, 1.0, None), (fs + 2.2, 0.5, None), (fs + 3.2, 0.0, None)])
# 3) несколько лепестков — второстепенно
mat_petal = bpy.data.materials.get("EH_M_Petal") or bpy.data.materials.new("EH_M_Petal")
mat_petal.use_nodes = True
pb = mat_petal.node_tree.nodes.get("Principled BSDF"); pb.inputs["Base Color"].default_value = (1.0, 0.35, 0.65, 1)
pb.inputs["Emission Color"].default_value = (1.0, 0.25, 0.6, 1); pb.inputs["Emission Strength"].default_value = 0.8
for i in range(6):
    verts = []
    for s in range(10):
        t = s / 9 * math.pi
        verts.append(Vector((math.sin(t) * 0.07 * (1 - 0.3 * math.cos(t)), -math.cos(t) * 0.11, 0.01 * math.sin(t * 2))))
    o = mesh_obj(f"EH_Petal_{i}", [Vector((0, 0, 0))] + verts, [(0, s + 1, s + 2) for s in range(8)], None, CC, mat_petal)
    v = fwd * R.uniform(2.5, 5) + side * R.uniform(-1.6, 1.6) + upv * R.uniform(0.3, 1.8)
    o.rotation_mode = "XYZ"
    for f in range(int(F_CONTACT) + 1, int(F_CONTACT) + 24, 2):
        tt = (f - F_CONTACT - 1) / 30
        o.location = P_CONTACT + v * (1 - math.exp(-tt * 3)) / 3 + Vector((0, 0, -0.6 * tt * tt))
        o.rotation_euler = (tt * R.uniform(8, 14), tt * R.uniform(6, 12), tt * 5)
        o.keyframe_insert("location", frame=f); o.keyframe_insert("rotation_euler", frame=f)
    o.scale = (0.001,) * 3; o.keyframe_insert("scale", frame=int(F_CONTACT))
    o.scale = (1.4,) * 3; o.keyframe_insert("scale", frame=int(F_CONTACT) + 2)
    o.keyframe_insert("scale", frame=int(F_CONTACT) + 16)
    o.scale = (0.001,) * 3; o.keyframe_insert("scale", frame=int(F_CONTACT) + 24)

# ---------------- рендер: EEVEE + bloom (Glare в композиторе) ----------------
sc.render.engine = "BLENDER_EEVEE"
sc.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in sc.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
sc.view_settings.look = "None"
try:
    ng = bpy.data.node_groups.get("EH_Comp") or bpy.data.node_groups.new("EH_Comp", "CompositorNodeTree")
    ng.nodes.clear()
    rl = ng.nodes.new("CompositorNodeRLayers")
    gl = ng.nodes.new("CompositorNodeGlare")
    try:
        gl.glare_type = "BLOOM"
    except Exception:
        pass
    for k, v in (("Threshold", 0.9), ("Size", 0.6), ("Strength", 0.7)):
        if k in gl.inputs: gl.inputs[k].default_value = v
    go = ng.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor") if not ng.interface.items_tree else None
    out = ng.nodes.new("NodeGroupOutput")
    ng.links.new(rl.outputs["Image"], gl.inputs["Image"]); ng.links.new(gl.outputs["Image"], out.inputs[0])
    sc.compositing_node_group = ng
    print("compositor ok")
except Exception as e:
    print("compositor skipped:", e)
bpy.ops.wm.save_mainfile()
print("BUILD OK", "contact", F_CONTACT, "sweep segs", len(sweep_objs), "ribs", len(ribs), "cracks", len(CR))
