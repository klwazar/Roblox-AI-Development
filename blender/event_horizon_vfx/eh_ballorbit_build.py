# EH_BallOrbit builder (see repo blender/event_horizon_vfx/eh_ballorbit_build.py)
import bpy, bmesh, math
from mathutils import Vector, Matrix, Quaternion
import random

COL_NAME = "EH_BallOrbit"
# качество: "hero" — для Blender-превью, "game" — облегчённые меши для Roblox
Q = {"vine": 10, "wrap": 6, "thorn": 6, "path": 180, "arc_path": 80, "wrap_mul": 4}
Q_GAME = {"vine": 6, "wrap": 4, "thorn": 4, "path": 96, "arc_path": 44, "wrap_mul": 2}

def get_col(name, parent=None):
    c = bpy.data.collections.get(name)
    if not c:
        c = bpy.data.collections.new(name)
        (parent or bpy.context.scene.collection).children.link(c)
    return c

def clear_col(c):
    for o in list(c.all_objects):
        bpy.data.objects.remove(o, do_unlink=True)

def frames_along(pts):
    T = []
    for i in range(len(pts)):
        a = pts[max(i - 1, 0)]
        b = pts[min(i + 1, len(pts) - 1)]
        T.append((b - a).normalized())
    n = T[0].orthogonal().normalized()
    N = [n]
    for i in range(1, len(pts)):
        t0, t1 = T[i - 1], T[i]
        ax = t0.cross(t1)
        if ax.length > 1e-6:
            ang = math.acos(max(-1, min(1, t0.dot(t1))))
            n = Quaternion(ax.normalized(), ang) @ n
        n = (n - t1 * n.dot(t1)).normalized()
        N.append(n)
    B = [T[i].cross(N[i]) for i in range(len(pts))]
    return T, N, B

def sweep(bm, uvl, pts, radii, sides=8, u0=0.0, u1=1.0, cap_start=True, flat=1.0, twist=0.0, vmode="ring"):
    T, N, B = frames_along(pts)
    rings = []
    L = len(pts)
    for i, p in enumerate(pts):
        ring = []
        for s in range(sides):
            a = 2 * math.pi * s / sides + twist * i / max(L - 1, 1)
            off = N[i] * math.cos(a) * radii[i] + B[i] * math.sin(a) * radii[i] * flat
            ring.append(bm.verts.new(p + off))
        rings.append(ring)
    faces = []
    for i in range(L - 1):
        for s in range(sides):
            s2 = (s + 1) % sides
            f = bm.faces.new((rings[i][s], rings[i][s2], rings[i + 1][s2], rings[i + 1][s]))
            faces.append((f, i, s))
    for f, i, s in faces:
        uvs = [(i, s), (i, s + 1), (i + 1, s + 1), (i + 1, s)]
        for loop, (ii, ss) in zip(f.loops, uvs):
            if vmode == "ring":
                vv = 0.5 * ss / sides
            else:
                vv = 0.5 + 0.5 * ii / (L - 1)
            loop[uvl].uv = (u0 + (u1 - u0) * ii / (L - 1), vv)
    if cap_start and radii[0] > 1e-4:
        c = bm.verts.new(pts[0])
        for s in range(sides):
            f = bm.faces.new((c, rings[0][(s + 1) % sides], rings[0][s]))
            for loop in f.loops:
                loop[uvl].uv = (u0, 0.25)
    return rings

def orbit_path(theta0, theta1, n, rad_fn, z_fn):
    pts = []
    for i in range(n):
        t = i / (n - 1)
        th = theta0 + (theta1 - theta0) * t
        r = rad_fn(th, t)
        pts.append(Vector((math.cos(th) * r, math.sin(th) * r, z_fn(th, t))))
    return pts

def thorn(bm, uvl, base, out_dir, back_dir, length, base_r, u_at):
    n = 7
    pts, radii = [], []
    for i in range(n):
        t = i / (n - 1)
        bend = (t ** 1.8) * 0.55 * length
        pts.append(base + out_dir * (length * t) + back_dir * bend)
        radii.append(base_r * (1 - t) ** 1.15 + 0.0015)
    radii[-1] = 0.0008
    # u_at кодирует положение вдоль орбиты; v>1 — пометка «шип» (для маски кончика)
    sweep(bm, uvl, pts, radii, sides=Q["thorn"], u0=u_at, u1=u_at, cap_start=False, flat=0.55, vmode="along")

def build_strand(name, path_pts, u0, u1, r_fn, thorn_every, thorn_len, seed, wrap=True, flat=0.7):
    rng = random.Random(seed)
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    L = len(path_pts)
    radii = [r_fn(i / (L - 1)) for i in range(L)]
    sweep(bm, uvl, path_pts, radii, sides=Q["vine"], u0=u0, u1=u1, flat=flat, twist=math.pi * 3)
    T, N, B = frames_along(path_pts)
    if wrap:
        # тонкая лоза-усик: 1.6 витка на сегмент, плотная выборка (без зигзага), толщина «дышит»
        wpts, wr = [], []
        turns = 1.6
        M = (L - 1) * Q["wrap_mul"]
        for k in range(M + 1):
            t = k / M
            x = t * (L - 1)
            i = min(int(x), L - 2)
            f = x - i
            p = path_pts[i].lerp(path_pts[i + 1], f)
            nn = N[i].lerp(N[i + 1], f).normalized()
            bb = B[i].lerp(B[i + 1], f).normalized()
            rad = radii[i] * (1 - f) + radii[i + 1] * f
            a = 2 * math.pi * turns * t + seed
            rr = rad * 1.05 + 0.006
            wpts.append(p + nn * math.cos(a) * rr + bb * math.sin(a) * rr)
            wr.append(0.0025 + 0.0055 * math.sin(math.pi * t) ** 0.6)
        sweep(bm, uvl, wpts, wr, sides=Q["wrap"], u0=u0, u1=u1, cap_start=False)
    acc = 0.0
    side = 1
    for i in range(1, L - 1):
        acc += (path_pts[i] - path_pts[i - 1]).length
        t = i / (L - 1)
        if acc >= thorn_every * (0.75 + 0.5 * rng.random()):
            acc = 0.0
            side = -side
            radial = Vector((path_pts[i].x, path_pts[i].y, 0)).normalized()
            ang = rng.uniform(-0.9, 0.9) + (0.5 * side)
            out = (radial * math.cos(ang) + Vector((0, 0, 1)) * math.sin(ang)).normalized()
            out = (out - T[i] * out.dot(T[i])).normalized()
            back = -T[i]
            ug = u0 + (u1 - u0) * t
            ln = thorn_len * (0.7 + 0.6 * rng.random()) * (0.45 + 0.55 * math.sin(math.pi * min(1, ug * 1.05)))
            base = path_pts[i] + out * radii[i] * 0.15
            thorn(bm, uvl, base, out, back, ln, radii[i] * 0.85 + 0.008, ug)
    core = bpy.data.meshes.new(name + "_core")
    bm.to_mesh(core)
    bm.free()
    rim = core.copy()
    rim.name = name + "_rim"
    bm2 = bmesh.new()
    bm2.from_mesh(rim)
    bm2.normal_update()
    for v in bm2.verts:
        v.co += v.normal * 0.006
    bm2.to_mesh(rim)
    bm2.free()
    for m in (core, rim):
        for p in m.polygons:
            p.use_smooth = True
    return core, rim

def petal_mesh(name):
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new("UVMap")
    nu, nv = 9, 7
    grid = []
    for j in range(nv):
        v = j / (nv - 1)
        w = math.sin(math.pi * min(1, v * 1.05)) ** 0.8 * 0.5
        row = []
        for i in range(nu):
            u = i / (nu - 1) * 2 - 1
            notch = 0.0
            if v > 0.86:
                notch = -0.16 * (1 - abs(u)) * (v - 0.86) / 0.14
            z = 0.18 * u * u * (0.3 + v) + 0.12 * v * v
            row.append(bm.verts.new((u * w * 0.11, (v + notch) * 0.16, z * 0.16)))
        grid.append(row)
    for j in range(nv - 1):
        for i in range(nu - 1):
            f = bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
            for loop, (ii, jj) in zip(f.loops, [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]):
                loop[uvl].uv = (ii / (nu - 1), jj / (nv - 1))
    m = bpy.data.meshes.new(name)
    bm.to_mesh(m)
    bm.free()
    for p in m.polygons:
        p.use_smooth = True
    return m

def ball_mesh():
    # мяч-масштаб 1.25 стада; 12 круглых пятен рисует шейдер EH_M_BallWhite (как игровой SoccerBall)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=5, radius=0.625)
    b = bpy.context.active_object
    b.name = "EH_Ball"
    for p in b.data.polygons:
        p.use_smooth = True
    return b

def build():
    col = get_col(COL_NAME)
    clear_col(col)
    for m in list(bpy.data.meshes):
        if m.users == 0:
            bpy.data.meshes.remove(m)
    def link(o):
        for c in list(o.users_collection):
            c.objects.unlink(o)
        col.objects.link(o)
        return o
    link(ball_mesh())
    def make_rig(name, rot):
        e = bpy.data.objects.new(name, None)
        e.empty_display_type = "SPHERE"
        e.empty_display_size = 0.2
        e.rotation_euler = rot
        col.objects.link(e)
        return e
    main_rig = make_rig("EH_OrbitRig_Main", (math.radians(64), math.radians(-12), 0))
    th0, th1 = 0.0, math.radians(300)
    main_pts = orbit_path(th0, th1, Q["path"],
                          lambda th, t: 1.14 + 0.17 * math.sin(2 * th + 0.6) + 0.08 * t,
                          lambda th, t: 0.20 * math.sin(th + 0.4) + 0.10 * (t - 0.5))
    NM = len(main_pts) - 1
    main_r = lambda t: 0.008 + 0.072 * (math.sin(math.pi * min(1.0, t * 1.08)) ** 0.75) * (1 - 0.35 * t)
    SEG = 6
    for s in range(SEG):
        a = int(s * NM / SEG)
        b = int((s + 1) * NM / SEG)
        pts = main_pts[a:b + 1]
        rr = lambda t, a=a, b=b: main_r((a + t * (b - a)) / NM)
        core, rim = build_strand(f"EH_Main_S{s+1}", pts, a / NM, b / NM, rr, 0.17, 0.27, 100 + s)
        oc = bpy.data.objects.new(f"EH_Main_S{s+1}_core", core)
        orr = bpy.data.objects.new(f"EH_Main_S{s+1}_rim", rim)
        col.objects.link(oc); col.objects.link(orr)
        oc.parent = main_rig
        orr.parent = oc
    arcs = [
        ("ArcA", (math.radians(-38), math.radians(48), math.radians(20)), 1.55, math.radians(150), 0.042, 0.17, 2),
        ("ArcB", (math.radians(20), math.radians(-70), math.radians(-30)), 0.95, math.radians(105), 0.032, 0.13, 2),
    ]
    for nm, rot, rad, span, thick, tl, nseg in arcs:
        rig = make_rig(f"EH_OrbitRig_{nm}", rot)
        pts = orbit_path(0, span, Q["arc_path"], lambda th, t, rad=rad: rad + 0.06 * math.sin(3 * th), lambda th, t: 0.08 * math.sin(2 * th))
        n = len(pts) - 1
        rf = lambda t, thick=thick: 0.004 + thick * math.sin(math.pi * t) ** 0.8
        for s in range(nseg):
            a = int(s * n / nseg)
            b = int((s + 1) * n / nseg)
            sub = pts[a:b + 1]
            rr = lambda t, a=a, b=b, rf=rf, n=n: rf((a + t * (b - a)) / n)
            core, rim = build_strand(f"EH_{nm}_S{s+1}", sub, a / n, b / n, rr, 0.24, tl, 300 + s + len(nm), wrap=False, flat=0.6)
            oc = bpy.data.objects.new(f"EH_{nm}_S{s+1}_core", core)
            orr = bpy.data.objects.new(f"EH_{nm}_S{s+1}_rim", rim)
            col.objects.link(oc); col.objects.link(orr)
            oc.parent = rig
            orr.parent = oc
    pm = petal_mesh("EH_Petal")
    for i in range(10):
        o = bpy.data.objects.new(f"EH_Petal_{i:02d}", pm)
        col.objects.link(o)
    print("built", len(col.all_objects))
