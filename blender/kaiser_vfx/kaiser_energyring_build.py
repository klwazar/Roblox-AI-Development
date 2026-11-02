"""Kaiser_EnergyRing_v1 — разорванное энергетическое кольцо из 3 вложенных слоёв (Blender 5.2).
Слой A «Thorn» (Deep Violet): 10 асимметричных изогнутых сегментов, ромбическое сечение, острые концы-крюки, шипы наружу.
Слой B «Blade» (Electric Blue): 8 плоских лезвий-дуг (широкие и тонкие), другой силуэт — серп с зубцом.
Слой C «Wire» (Cyan): 12 тонких проволочных штрихов с изломом, ближе к мячу.
Единицы: 1 Blender-единица = 1 stud. Центр кольца = (0,0,0) = центр мяча. Каждый сегмент — отдельный объект
(имена Kaiser_ER_<слой>_<nn>), origin = центр кольца. Маркер Kaiser_ER_Center в (0,0,0) — для привязки после импорта.
Без Torus; без Bloom (эмиссия в Blender = Neon-цвет в Roblox)."""
import bpy, bmesh, math, random, os
from mathutils import Vector, Matrix

OUT = r"C:\Users\qusa\Desktop\AuraVFX_Meshes\kaiser_vfx"
os.makedirs(OUT, exist_ok=True)
R = random.Random(2611)

bpy.ops.wm.read_homefile(use_empty=True)
sc = bpy.context.scene
col = bpy.data.collections.new("Kaiser_EnergyRing_v1"); sc.collection.children.link(col)

PAL = {"A": (0.30, 0.08, 0.95), "B": (0.05, 0.30, 1.0), "C": (0.15, 0.95, 1.0)}   # Deep Violet / Electric Blue / Cyan
def mat(name, rgb, strength):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; nt.nodes.clear()
    o = nt.nodes.new("ShaderNodeOutputMaterial"); e = nt.nodes.new("ShaderNodeEmission")
    e.inputs["Color"].default_value = (*rgb, 1); e.inputs["Strength"].default_value = strength
    nt.links.new(e.outputs[0], o.inputs[0]); return m
MATS = {k: mat(f"M_Kaiser_ER_{k}", v, 1.6) for k, v in PAL.items()}

def ring_point(r, a, z):
    return Vector((math.cos(a) * r, math.sin(a) * r, z))

def sweep(name, layer, path, frames, widths, heights, sides_profile):
    """path: список точек; frames: (tangent, normal_out, binormal); widths/heights по точкам; профиль — 2D-контур (u,v)."""
    bm = bmesh.new()
    rings = []
    for p, (t, n, b), w, h in zip(path, frames, widths, heights):
        ring = []
        for (u, v) in sides_profile:
            ring.append(bm.verts.new(p + n * (u * w) + b * (v * h)))
        rings.append(ring)
    k = len(sides_profile)
    for i in range(len(rings) - 1):
        for s in range(k):
            bm.faces.new((rings[i][s], rings[i][(s + 1) % k], rings[i + 1][(s + 1) % k], rings[i + 1][s]))
    # закрыть концы (у острых концов ширина ≈0 — получится иглой)
    bm.faces.new(list(reversed(rings[0]))); bm.faces.new(rings[-1])
    return bm

def add_spike(bm, base, direction, length, radius, sides=4):
    d = direction.normalized()
    a = d.cross(Vector((0.3, 0.2, 0.93))).normalized(); b = d.cross(a)
    vs = [bm.verts.new(base + (a * math.cos(2 * math.pi * s / sides) + b * math.sin(2 * math.pi * s / sides)) * radius) for s in range(sides)]
    tip = bm.verts.new(base + d * length)
    for s in range(sides):
        bm.faces.new((vs[s], vs[(s + 1) % sides], tip))
    bm.faces.new(list(reversed(vs)))

LAYER_TILT = {"A": Matrix.Identity(4), "B": Matrix.Rotation(math.radians(16), 4, "X"), "C": Matrix.Rotation(math.radians(-24), 4, "Y")}
def finish(name, layer, bm):
    if name != "Kaiser_ER_Center":
        bmesh.ops.transform(bm, matrix=LAYER_TILT[layer], verts=bm.verts)
    me = bpy.data.meshes.new(name); bm.normal_update(); bm.to_mesh(me); bm.free()
    for p in me.polygons: p.use_smooth = False
    o = bpy.data.objects.new(name, me); col.objects.link(o); me.materials.append(MATS[layer])
    o["layer"] = layer
    return o

def arc_segment(layer, idx, r, a0, span, z0, zwave, tilt, wmax, hmax, n=28, profile=None, hook=0.0, spikes=0):
    path, frames, ws, hs = [], [], [], []
    for i in range(n + 1):
        t = i / n
        a = a0 + span * t
        rr = r * (1 + 0.06 * math.sin(t * math.pi * 1.7 + idx) ) + hook * (t ** 3) * r * 0.25   # крюк наружу на конце
        z = z0 + zwave * math.sin(t * math.pi + idx * 0.7) + tilt * (t - 0.5)
        path.append(ring_point(rr, a, z))
    for i, p in enumerate(path):
        tt = (path[min(i + 1, n)] - path[max(i - 1, 0)]).normalized()
        nout = Vector((p.x, p.y, 0)).normalized(); nout = (nout - tt * nout.dot(tt)).normalized()
        b = tt.cross(nout).normalized()
        frames.append((tt, nout, b))
        t = i / n
        # асимметричный профиль толщины: тупое «тело» ближе к началу, длинное острое жало к концу
        prof = (min(1.0, t / 0.12) ** 0.5) * ((1 - t) ** 0.65) / 0.93 if t < 1 else 0   # тупая голова, длинное жало
        ws.append(max(wmax * prof, 0.002)); hs.append(max(hmax * prof, 0.002))
    bm = sweep(f"Kaiser_ER_{layer}_{idx:02d}", layer, path, frames, ws, hs, profile)
    for k in range(spikes):
        t = R.uniform(0.15, 0.8); i = int(t * n)
        p, (tt, nout, b) = path[i], frames[i]
        d = (nout * 1.0 - tt * R.uniform(0.25, 0.7) + b * R.uniform(-0.35, 0.35))    # шип наружу и назад (против вращения)
        add_spike(bm, p + nout * ws[i] * 0.5, d, R.uniform(0.45, 0.9) * (ws[i] / wmax * 0.7 + 0.3), ws[i] * 0.38)
    return finish(f"Kaiser_ER_{layer}_{idx:02d}", layer, bm)

DIAMOND = [(1, 0), (0, 1), (-1, 0), (0, -1)]
BLADE = [(1, 0), (0.2, 0.25), (-1, 0), (0.2, -0.25)]           # плоское лезвие, острая внешняя кромка
WIRE = [(1, 0), (0, 1), (-1, 0), (0, -1)]

objs = []
# ---- слой A: 10 терновых сегментов, R ≈ 3.2 ----
a = R.uniform(0, 6.28)
spans = [R.uniform(0.38, 0.78) for _ in range(10)]
scale = (2 * math.pi * 0.84) / sum(spans)
for i in range(10):
    sp = spans[i] * scale
    objs.append(arc_segment("A", i + 1, 3.2 + R.uniform(-0.15, 0.2), a, sp, R.uniform(-0.12, 0.12), R.uniform(0.08, 0.22),
                            R.uniform(-0.25, 0.25), R.uniform(0.075, 0.11), R.uniform(0.05, 0.075), profile=DIAMOND,
                            hook=R.uniform(0.2, 0.9), spikes=R.randint(2, 4)))
    a += sp + R.uniform(0.05, 0.16)
# ---- слой B: 8 лезвий, R ≈ 2.45, наклон к слою A (другая плоскость) ----
a = R.uniform(0, 6.28)
for i in range(8):
    sp = R.uniform(0.35, 0.75)
    o = arc_segment("B", i + 1, 2.45 + R.uniform(-0.08, 0.1), a, sp, 0, 0.05, R.uniform(-0.1, 0.1),
                    R.uniform(0.10, 0.15), R.uniform(0.018, 0.026), profile=BLADE, hook=R.uniform(-0.3, 0.3), spikes=R.randint(0, 1))
    objs.append(o); a += sp + R.uniform(0.12, 0.32)
# ---- слой C: 12 проволочных штрихов, R ≈ 1.75 ----
a = R.uniform(0, 6.28)
for i in range(12):
    sp = R.uniform(0.18, 0.42)
    objs.append(arc_segment("C", i + 1, 1.75 + R.uniform(-0.05, 0.08), a, sp, R.uniform(-0.05, 0.05), 0.03, R.uniform(-0.08, 0.08),
                            0.028, 0.028, n=14, profile=WIRE, hook=0.0, spikes=0))
    a += sp + R.uniform(0.1, 0.25)
# маркер центра (крошечный тетраэдр)
bm = bmesh.new(); vs = [bm.verts.new(v) for v in ((0.02, 0, 0), (-0.01, 0.017, 0), (-0.01, -0.017, 0), (0, 0, 0.02))]
for f in ((0, 1, 2), (0, 3, 1), (1, 3, 2), (2, 3, 0)): bm.faces.new([vs[i] for i in f])
c = finish("Kaiser_ER_Center", "C", bm)

# мяч-ориентир (не экспортируется) и превью
bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=32, v_segments=16, radius=0.625)
me = bpy.data.meshes.new("REF_Ball"); bm.to_mesh(me); bm.free()
for p in me.polygons: p.use_smooth = True
ball = bpy.data.objects.new("REF_Ball", me); sc.collection.objects.link(ball)
bm_ = bpy.data.materials.new("REF_Ball"); bm_.use_nodes = True; bm_.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.9, 0.9, 0.92, 1)
ball.data.materials.append(bm_)
tri = sum(len(o.data.polygons) for o in objs)
print("objects", len(objs), "faces", tri)
for o in objs:
    m = o.data; print(o.name, len(m.vertices), len(m.polygons))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "Kaiser_EnergyRing_v1.blend"))
