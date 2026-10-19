import bpy, bmesh, math, random
from mathutils import Vector, Matrix, Euler
sc = bpy.context.scene
COL = bpy.data.collections["EH_BallOrbit"]
F_END = 96
F_CONTACT = 74
KICK = Vector((0.80, 0.60, 0.10)).normalized()
rng = random.Random(11)

def clear_anim(o):
    o.animation_data_clear()

def key(o, path, f, val=None, idx=-1):
    if val is not None:
        setattr(o, path, val)
    o.keyframe_insert(data_path=path, frame=f, index=idx)

def ease_all(o, interp="BEZIER"):
    ad = o.animation_data
    if ad and ad.action:
        for fc in ad.action.fcurves if hasattr(ad.action, "fcurves") else []:
            for kp in fc.keyframe_points:
                kp.interpolation = interp

def seg_objs(prefix):
    return sorted([o for o in COL.objects if o.name.startswith(prefix) and o.name.endswith("_core")], key=lambda o: o.name)

def make_filaments():
    for o in [o for o in COL.objects if o.name.startswith("EH_Fil_")]:
        bpy.data.objects.remove(o, do_unlink=True)
    m = bpy.data.materials.get("EH_M_Filament") or bpy.data.materials.new("EH_M_Filament")
    m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
    em = nt.nodes.new("ShaderNodeEmission"); em.inputs[0].default_value = (0.5, 0.32, 1.0, 1); em.inputs[1].default_value = 6
    out = nt.nodes.new("ShaderNodeOutputMaterial"); nt.links.new(em.outputs[0], out.inputs[0])
    import importlib
    ns = {}
    exec(compile(bpy.data.texts["eh_ballorbit_build.py"].as_string(), "b", "exec"), ns)
    fils = []
    for k in range(5):
        a = rng.uniform(0, 2 * math.pi); z = rng.uniform(-0.5, 0.5)
        d = Vector((math.cos(a), math.sin(a), z)).normalized()
        start = d * 0.7
        pts = [start]
        p = start
        for i in range(7):
            step = (d * 0.09 + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * 0.06)
            p = p + step
            pts.append(p)
        bm = bmesh.new(); uvl = bm.loops.layers.uv.new("UVMap")
        ns["sweep"](bm, uvl, pts, [0.0035 * (1 - i / 8) + 0.0008 for i in range(len(pts))], sides=4, cap_start=False)
        me = bpy.data.meshes.new(f"EH_Fil_{k}"); bm.to_mesh(me); bm.free()
        o = bpy.data.objects.new(f"EH_Fil_{k}", me); COL.objects.link(o); me.materials.append(m)
        fils.append(o)
    return fils

def animate():
    sc.frame_start, sc.frame_end = 1, F_END
    rigs = {n: bpy.data.objects[f"EH_OrbitRig_{n}"] for n in ("Main", "ArcA", "ArcB")}
    base_rot = {"Main": (64, -12, 0), "ArcA": (-38, 48, 20), "ArcB": (20, -70, -30)}
    spin = {"Main": [(1, 0), (24, 35), (58, 150), (73, 330)], "ArcA": [(1, 0), (24, -30), (58, -120), (73, -270)], "ArcB": [(1, 0), (24, 50), (58, 170), (73, 380)]}
    for n, r in rigs.items():
        clear_anim(r)
        rx, ry, rz = [math.radians(v) for v in base_rot[n]]
        for f, deg in spin[n]:
            r.rotation_euler = (rx, ry, rz + math.radians(deg)); r.keyframe_insert("rotation_euler", frame=f)
        # сжатие к мячу перед контактом; затем держим масштаб
        for f, s in [(1, 1.0), (40, 1.03), (56, 1.0), (73, 0.82 if n != "ArcA" else 0.72)]:
            r.scale = (s, s, s); r.keyframe_insert("scale", frame=f)
    # появление сегментов по очереди (вырастают от мяча наружу)
    order = [(o, 2 + 3 * i) for i, o in enumerate(seg_objs("EH_Main_S"))]
    order += [(o, 10 + 4 * i) for i, o in enumerate(seg_objs("EH_ArcA_S"))]
    order += [(o, 16 + 4 * i) for i, o in enumerate(seg_objs("EH_ArcB_S"))]
    for o, f0 in order:
        clear_anim(o)
        o.location = (0, 0, 0); o.rotation_euler = (0, 0, 0)
        for f, s in [(1, 0.001), (f0, 0.001), (f0 + 4, 1.06), (f0 + 7, 1.0)]:
            o.scale = (s, s, s); o.keyframe_insert("scale", frame=f)
        o.keyframe_insert("location", frame=F_CONTACT); o.keyframe_insert("rotation_euler", frame=F_CONTACT)
    # распад по вектору удара: каждый сегмент улетает (в локальных осях рига), крутится, сжимается
    sc.frame_set(F_CONTACT)
    for o, f0 in order:
        rig = o.parent
        RM = rig.matrix_world.to_3x3()
        cen_l = Vector((0, 0, 0))
        vs = o.data.vertices
        for i in range(0, len(vs), 37): cen_l += vs[i].co
        cen_l /= max(1, len(range(0, len(vs), 37)))
        cen_w = rig.matrix_world @ cen_l
        radial = Vector((cen_w.x, cen_w.y, cen_w.z)).normalized()
        w_off = KICK * rng.uniform(1.6, 2.6) + radial * rng.uniform(0.5, 1.0) + Vector((0, 0, rng.uniform(-0.2, 0.4)))
        l_off = RM.inverted() @ w_off
        rot = Euler((rng.uniform(-1.5, 1.5), rng.uniform(-1.5, 1.5), rng.uniform(-2, 2)))
        dur = rng.randint(14, 20)
        o.location = l_off * 0.45; o.keyframe_insert("location", frame=F_CONTACT + 4)
        o.location = l_off; o.keyframe_insert("location", frame=F_CONTACT + dur)
        o.rotation_euler = rot; o.keyframe_insert("rotation_euler", frame=F_CONTACT + dur)
        for f, s in [(F_CONTACT, 1.0), (F_CONTACT + 2, 1.12), (F_CONTACT + dur - 4, 0.55), (F_CONTACT + dur, 0.001)]:
            o.scale = (s, s, s); o.keyframe_insert("scale", frame=f)
    # мощность свечения: нарастание напряжения → пик в контакте → угасание
    for mname, node, keys in [("EH_M_OrbitCore", "EmitPower", [(1, 3), (24, 5), (56, 7), (72, 14), (74, 22), (80, 9), (96, 4)]),
                              ("EH_M_OrbitRim", "RimPower", [(1, 1.2), (24, 2.0), (56, 2.6), (72, 5.0), (74, 8.0), (82, 2.0), (96, 0.8)])]:
        nd = bpy.data.materials[mname].node_tree.nodes[node]
        nt = bpy.data.materials[mname].node_tree
        if nt.animation_data: nt.animation_data_clear()
        for f, v in keys:
            nd.outputs[0].default_value = v; nd.outputs[0].keyframe_insert("default_value", frame=f)
    # мяч: лёгкое вращение, после контакта — вылет по вектору удара
    ball = bpy.data.objects["EH_Ball"]; clear_anim(ball)
    for f, loc, rz in [(1, (0, 0, 0), 0), (F_CONTACT, (0, 0, 0), 0.6), (F_CONTACT + 2, tuple(KICK * 0.05), 0.8), (F_END, tuple(KICK * 2.3), 6.0)]:
        ball.location = loc; ball.rotation_euler = (rz * 0.4, 0, rz)
        ball.keyframe_insert("location", frame=f); ball.keyframe_insert("rotation_euler", frame=f)
    # лепестки: едут на главной орбите, в распаде — по вектору удара, кувыркаясь и опускаясь
    main = rigs["Main"]
    petals = sorted([o for o in COL.objects if o.name.startswith("EH_Petal_")], key=lambda o: o.name)
    for i, p in enumerate(petals):
        clear_anim(p)
        p.parent = None
        a = 2 * math.pi * i / len(petals) + rng.uniform(-0.2, 0.2)
        rad = 1.25 + rng.uniform(-0.1, 0.25)
        z = rng.uniform(-0.25, 0.25)
        f_in = 6 + 3 * i
        for f in range(1, F_CONTACT + 1, 3):
            sc.frame_set(f)
            ang = a + (f / 30.0) * (1.6 + 0.4 * (i % 3)) + (max(0, f - 56) / 30.0) * 3.0
            rr = rad * (1.0 if f < 58 else 1.0 - 0.3 * (f - 58) / 16)
            loc = main.matrix_world.to_3x3().normalized() @ Vector((math.cos(ang) * rr, math.sin(ang) * rr, z))
            p.location = loc
            p.rotation_euler = (f * 0.11 + i, f * 0.07, f * 0.13 + i * 0.5)
            s = 0.001 if f < f_in else min(1.0, (f - f_in) / 4)
            p.scale = (s, s, s)
            for dp in ("location", "rotation_euler", "scale"): p.keyframe_insert(dp, frame=f)
        start = Vector(p.location)
        vel = KICK * rng.uniform(2.0, 3.2) + Vector((rng.uniform(-0.6, 0.6), rng.uniform(-0.6, 0.6), rng.uniform(0.1, 0.8)))
        for f in range(F_CONTACT + 2, F_END + 1, 2):
            t = (f - F_CONTACT) / 30.0
            p.location = start + vel * (1 - math.exp(-t * 3)) / 3 * 2.2 + Vector((0, 0, -0.9 * t * t))
            p.rotation_euler = (f * 0.25 + i, f * 0.18, f * 0.3)
            s = max(0.001, 1.0 - max(0, f - 88) / 8)
            p.scale = (s, s, s)
            for dp in ("location", "rotation_euler", "scale"): p.keyframe_insert(dp, frame=f)
    # тонкие разряды: мерцают в сжатии и в первые кадры распада
    fils = make_filaments()
    for k, o in enumerate(fils):
        clear_anim(o)
        vis = set()
        for f in range(56 + k, F_CONTACT + 6, 5):
            vis.update({f, f + 1})
        for f in range(1, F_END + 1):
            hide = f not in vis
            if f == 1 or (hide != ((f - 1) not in vis)):
                o.hide_render = hide; o.hide_viewport = hide
                o.keyframe_insert("hide_render", frame=f); o.keyframe_insert("hide_viewport", frame=f)
    sc.frame_set(1)
    print("animated")
