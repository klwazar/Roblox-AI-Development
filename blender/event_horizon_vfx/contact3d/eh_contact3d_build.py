"""EH_Contact3D_Prototype — ITERATION 2 — сборка сцены и трёх 3D-модулей VFX удара (Blender 5.2, EEVEE).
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
mat_sweep = fx_mat("EH_M_Sweep", "T_EH_SweepBrush", strength=2.6)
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


# ================= ЧАСЫ МОДУЛЯ A =================
# Модуль A живёт на «часах удара» (идут во время hitstop, когда риг и мяч стоят) — ключи хранятся в свойстве
# объекта eh_keys (JSON) и вычисляются рендер-скриптом. В Roblox это та же таблица кадров в Luau.
import json
def reg(o, kind, keys):
    d = json.loads(o.get("eh_keys", "{}")); d[kind] = keys; o["eh_keys"] = json.dumps(d)

def rim_mat(name, rim, strength=3.0, power=2.4, body=INK):
    """Тёмное тело + светящаяся кромка по силуэту (facing): объём и чёткий силуэт без белого пересвета."""
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    lw = nt.nodes.new("ShaderNodeLayerWeight"); lw.inputs["Blend"].default_value = 0.35
    pw = nt.nodes.new("ShaderNodeMath"); pw.operation = "POWER"; pw.inputs[1].default_value = power   # >1 — кромка уже, тело темнее
    nt.links.new(lw.outputs["Facing"], pw.inputs[0])
    mx = nt.nodes.new("ShaderNodeMixRGB"); mx.inputs[1].default_value = (*body, 1); mx.inputs[2].default_value = (*rim, 1)
    nt.links.new(pw.outputs[0], mx.inputs[0])
    oi = nt.nodes.new("ShaderNodeObjectInfo")
    tint = nt.nodes.new("ShaderNodeMixRGB"); tint.blend_type = "MULTIPLY"; tint.inputs[0].default_value = 1.0
    nt.links.new(mx.outputs[0], tint.inputs[1]); nt.links.new(oi.outputs["Color"], tint.inputs[2])
    em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Strength"].default_value = strength
    nt.links.new(tint.outputs[0], em.inputs["Color"])
    tr = nt.nodes.new("ShaderNodeBsdfTransparent"); mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(oi.outputs["Alpha"], mix.inputs[0]); nt.links.new(tr.outputs[0], mix.inputs[1]); nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    try: m.surface_render_method = "BLENDED"
    except Exception: m.blend_method = "BLEND"
    m.use_backface_culling = False
    return m

# ================= МОДУЛЬ A: EH_ContactCore3D (iteration 2) =================
# Направленный РАЗРЫВ: корона толстых граненых клинков-разломов, раскрытая вперёд по вылету (конус ~40°),
# тёмное тело + magenta/violet кромка (объём, силуэт); тёмная рваная масса в точке касания; рваная воронка-
# ударная волна вокруг мяча по оси вылета; трещины на мяче. Белого нет.
CA = coll("EH_FX_A_ContactCore3D")
fwd = FLIGHT; side = fwd.cross(Vector((0, 0, 1))).normalized(); upv = side.cross(fwd).normalized()
M_SHARD_M = rim_mat("EH_M2_ShardMag", MAGENTA, 3.2); M_SHARD_V = rim_mat("EH_M2_ShardVio", VIOLET, 3.4)
M_CORE = rim_mat("EH_M2_Core", (0.6, 0.1, 0.55), 2.0, power=3.0)
nrm_c = (P_CONTACT - BC).normalized()

def shard_mesh(name, origin, direction, length, width, thick, bend, col, mat):
    """Гранёный клинок-разлом: ромбическое сечение (ширина ≠ толщина), острие, лёгкий изгиб, зазубрина."""
    direction = direction.normalized()
    a = direction.cross(upv if abs(direction.dot(upv)) < 0.9 else side).normalized(); b = direction.cross(a).normalized()
    verts, faces = [], []
    rings = 8
    notch = R.randint(2, 5)
    for i in range(rings):
        t = i / (rings - 1)
        c = direction * length * t + bend * (t * t)
        k = (1 - t) ** 1.1 * (1.0 if i else 0.55) * (0.6 if i == notch else 1.0)
        verts += [c + a * width * k, c + b * thick * k, c - a * width * k * 0.8, c - b * thick * k]
    for i in range(rings - 1):
        for s in range(4):
            p0 = i * 4 + s; p1 = i * 4 + (s + 1) % 4
            faces.append((p0, p1, p1 + 4, p0 + 4))
    o = mesh_obj(name, verts, faces, None, col, mat); o.location = origin
    return o

SHARDS = []
for i in range(10):
    ring = i / 10 * 2 * math.pi + R.uniform(-0.2, 0.2)
    cone = R.uniform(0.45, 1.15)            # угол раскрытия от оси вылета
    d = (fwd * math.cos(cone) + (side * math.cos(ring) + upv * math.sin(ring) * 0.8) * math.sin(cone)).normalized()
    if d.dot(-nrm_c) > 0.55: d = (d + fwd * 0.8).normalized()     # не внутрь мяча
    L = R.uniform(1.6, 3.0) * (1.2 if cone < 0.7 else 1.0)
    o = shard_mesh(f"EH_Shard_{i}", P_CONTACT + d * 0.05, d, L, R.uniform(0.2, 0.32), R.uniform(0.07, 0.1),
                   (side * R.uniform(-0.3, 0.3) + upv * R.uniform(-0.15, 0.25)) * L, CA, M_SHARD_M if i % 2 else M_SHARD_V)
    dl = R.uniform(0.0, 0.5)
    # часы A: 0 = касание. Рост за ~1 кадр, держится в hitstop, затем «рвётся» (вытягивается, тоньшает) и гаснет
    reg(o, "scale", [[dl - 0.01, [0.001] * 3], [dl + 0.9, [1.0] * 3], [2.4, [1.05] * 3], [4.6, [0.15, 0.15, 1.6]]])
    reg(o, "vis", [[-0.02, 0.0], [dl, 1.0], [2.6, 0.95], [4.8, 0.0]])
    SHARDS.append(o)

# тёмная рваная масса (не круг): вытянута по вылету, шипастая
bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1.0, location=P_CONTACT + nrm_c * 0.04)
core = bpy.context.active_object; core.name = "EH_RuptureCore"
for v in core.data.vertices:
    v.co *= R.uniform(0.55, 1.0) if R.random() < 0.7 else R.uniform(1.4, 1.9)
for c_ in core.users_collection: c_.objects.unlink(core)
CA.objects.link(core); core.data.materials.append(M_CORE)
core.rotation_mode = "QUATERNION"; core.rotation_quaternion = fwd.to_track_quat("Z", "Y")
reg(core, "scale", [[-0.01, [0.001] * 3], [0.5, [0.26, 0.26, 0.42]], [2.2, [0.22, 0.22, 0.5]], [3.4, [0.001] * 3]])
reg(core, "vis", [[-0.02, 0.0], [0.0, 1.0], [3.2, 0.0]])

# рваная воронка-ударная волна: от точки касания вокруг мяча, раскрыта по вылету
mat_shock = fx_mat("EH_M2_Shock", "T_EH_ShockTorn", strength=3.0)
seg = 40; verts, faces, uvs = [], [], []
for rg, (rad, ahead) in enumerate(((0.35, 0.0), (1.25, 1.6))):
    for s in range(seg + 1):
        an = 2 * math.pi * s / seg
        verts.append(side * math.cos(an) * rad + upv * math.sin(an) * rad * 0.85 + fwd * ahead)
        uvs.append((s / seg, float(rg)))
for s in range(seg): faces.append((s, s + 1, seg + 2 + s, seg + 1 + s))
funnel = mesh_obj("EH_ShockFunnel", verts, faces, uvs, CA, mat_shock); funnel.location = P_CONTACT
reg(funnel, "scale", [[0.3, [0.2] * 3], [1.4, [0.8] * 3], [2.4, [1.0] * 3], [4.6, [1.5] * 3]])
reg(funnel, "vis", [[0.3, 0.0], [0.8, 1.0], [2.6, 0.8], [4.6, 0.0]])

# трещины на мяче (привязаны к мячу)
mat_crack = fx_mat("EH_M2_Crack", None, MAGENTA, strength=3.5)
setf(F_CONTACT); bm_inv = ball.matrix_world.inverted()
for i in range(7):
    pts = []; tang = (fwd * R.uniform(0.3, 1) + side * R.uniform(-1, 1) + upv * R.uniform(-0.6, 1)).normalized()
    tang = (tang - nrm_c * tang.dot(nrm_c)).normalized(); cur = nrm_c.copy()
    for s_ in range(9):
        pts.append(cur.copy())
        tang = (tang + Vector((R.uniform(-.5, .5), R.uniform(-.5, .5), R.uniform(-.5, .5)))).normalized()
        tang = (tang - cur * tang.dot(cur)).normalized(); cur = (cur + tang * R.uniform(0.09, 0.16)).normalized()
    verts, faces = [], []
    for j, p in enumerate(pts):
        t = j / (len(pts) - 1); nxt = pts[min(j + 1, len(pts) - 1)] - pts[max(j - 1, 0)]
        wv = p.cross(nxt).normalized() * 0.026 * (1 - t) ** 0.8; wp = BC + p * (BALL_R * 1.012)
        verts += [wp + wv, wp - wv]
        if j: a_ = 2 * (j - 1); faces.append((a_, a_ + 1, a_ + 3, a_ + 2))
    o = mesh_obj(f"EH_Crack_{i}", [bm_inv @ v for v in verts], faces, None, CA, mat_crack); o.parent = ball
    reg(o, "vis", [[-0.02, 0.0], [0.15 * i, 1.0], [3.0, 1.0], [6.0, 0.0]])

# ================= МОДУЛЬ C: EH_BallRelease3D (iteration 2) — терновый хлыст =================
# Толстая терновая лоза тянется ЗА мячом по его реальной траектории: волна нарастает к хвосту, шипы назад,
# тёмное тело + magenta-кромка. Сегменты по 1 кадру исходника; каждый живёт ~3 кадра и истончается.
CC = coll("EH_FX_C_BallRelease3D")
M_VINE = rim_mat("EH_M2_Vine", MAGENTA, 3.2, power=2.6)
M_THORN = rim_mat("EH_M2_Thorn", VIOLET, 3.2)
PATH = []
f = F_CONTACT + 0.2
while f <= F_CONTACT + 14.0:
    setf(f); PATH.append((f, ball.matrix_world.translation.copy())); f += 0.25
def vine_point(i):
    f, p = PATH[i]
    tt = f - F_CONTACT
    amp = 0.12 + 0.05 * tt
    return p - fwd * 0.55 + side * math.sin(tt * 1.7) * amp + upv * math.cos(tt * 1.1) * amp * 0.6, f
SEGN = 4
for k in range(0, len(PATH) - SEGN, SEGN):
    verts, faces = [], []
    pts = [vine_point(i)[0] for i in range(k, k + SEGN + 1)]
    sides_n = 6
    for j, p in enumerate(pts):
        tdir = (pts[min(j + 1, len(pts) - 1)] - pts[max(j - 1, 0)]).normalized()
        a = tdir.cross(upv).normalized(); b = tdir.cross(a).normalized()
        r = 0.11
        for s_ in range(sides_n):
            an = 2 * math.pi * s_ / sides_n
            verts.append(p + (a * math.cos(an) + b * math.sin(an)) * r)
    for j in range(len(pts) - 1):
        for s_ in range(sides_n):
            p0 = j * sides_n + s_; p1 = j * sides_n + (s_ + 1) % sides_n
            faces.append((p0, p1, p1 + sides_n, p0 + sides_n))
    vo = mesh_obj(f"EH_Vine_{k // SEGN}", verts, faces, None, CC, M_VINE)
    fs = PATH[k][0]
    vo.location = (0, 0, 0)
    key_vis(vo, [(fs - 0.3, 0.0, None), (fs + 0.15, 1.0, None), (fs + 2.0, 0.85, None), (fs + 3.2, 0.0, None)])
    # шипы: 2 на сегмент, загнуты назад (против полёта)
    for t_ in range(2):
        j = 1 + t_ * 2; p = pts[j]
        tdir = (pts[j + 1] - pts[j - 1]).normalized()
        out_ = (side * R.uniform(-1, 1) + upv * R.uniform(-0.4, 1)).normalized()
        d = (out_ - tdir * 0.9).normalized()
        th = shard_mesh(f"EH_VineThorn_{k // SEGN}_{t_}", p, d, R.uniform(0.35, 0.6), 0.07, 0.04, -tdir * 0.05, CC, M_THORN)
        key_vis(th, [(fs - 0.3, 0.0, None), (fs + 0.3, 1.0, None), (fs + 1.8, 0.8, None), (fs + 3.0, 0.0, None)])
# лепестки — крупнее, светлее
mat_petal = bpy.data.materials.get("EH_M_Petal") or bpy.data.materials.new("EH_M_Petal")
mat_petal.use_nodes = True
pb = mat_petal.node_tree.nodes.get("Principled BSDF"); pb.inputs["Base Color"].default_value = (1.0, 0.35, 0.65, 1)
pb.inputs["Emission Color"].default_value = (1.0, 0.25, 0.6, 1); pb.inputs["Emission Strength"].default_value = 1.5
for i in range(7):
    verts = []
    for s_ in range(10):
        t = s_ / 9 * math.pi
        verts.append(Vector((math.sin(t) * 0.11 * (1 - 0.3 * math.cos(t)), -math.cos(t) * 0.17, 0.015 * math.sin(t * 2))))
    o = mesh_obj(f"EH_Petal_{i}", [Vector((0, 0, 0))] + verts, [(0, s_ + 1, s_ + 2) for s_ in range(8)], None, CC, mat_petal)
    v = fwd * R.uniform(2.5, 5) + side * R.uniform(-1.8, 1.8) + upv * R.uniform(0.3, 2.0)
    o.rotation_mode = "XYZ"
    for f in range(int(F_CONTACT) + 1, int(F_CONTACT) + 30, 2):
        tt = (f - F_CONTACT - 1) / 30
        o.location = P_CONTACT + v * (1 - math.exp(-tt * 3)) / 3 + Vector((0, 0, -0.6 * tt * tt))
        o.rotation_euler = (tt * R.uniform(8, 14), tt * R.uniform(6, 12), tt * 5)
        o.keyframe_insert("location", frame=f); o.keyframe_insert("rotation_euler", frame=f)
    o.scale = (0.001,) * 3; o.keyframe_insert("scale", frame=int(F_CONTACT))
    o.scale = (1.0,) * 3; o.keyframe_insert("scale", frame=int(F_CONTACT) + 2); o.keyframe_insert("scale", frame=int(F_CONTACT) + 22)
    o.scale = (0.001,) * 3; o.keyframe_insert("scale", frame=int(F_CONTACT) + 30)
sc["EH_F_CONTACT"] = F_CONTACT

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
    for k, v in (("Threshold", 1.0), ("Size", 0.6), ("Strength", 0.55)):
        if k in gl.inputs: gl.inputs[k].default_value = v
    go = ng.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor") if not ng.interface.items_tree else None
    out = ng.nodes.new("NodeGroupOutput")
    ng.links.new(rl.outputs["Image"], gl.inputs["Image"]); ng.links.new(gl.outputs["Image"], out.inputs[0])
    sc.compositing_node_group = ng
    print("compositor ok")
except Exception as e:
    print("compositor skipped:", e)
bpy.ops.wm.save_mainfile()
print("BUILD OK it2", F_CONTACT, len(sweep_objs), len(SHARDS))
