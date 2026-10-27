"""ITERATION 2 рендер: ремап времени (замедление замаха → рывок стопы → hitstop → медленный выход → 1x),
вывод 60 fps; отдельный замедленный проход вокруг удара. Модуль A считается по «часам удара» (eh_keys).
MODE задаётся до exec: 'test' | 'main34' | 'side' | 'slow34'."""
import bpy, os, json, math, random
sc = bpy.context.scene
OUT = r"C:\Users\qusa\Desktop\AuraVFX_Meshes\event_horizon_vfx\contact3d\review\it2"
os.makedirs(OUT, exist_ok=True)
FC = float(sc.get("EH_F_CONTACT", 42.9))
HIT = 0.13                     # hitstop, с (≈4 кадра при 30 fps)
A_RATE_HIT = 0.6               # скорость часов A во время hitstop

def rate(src, after):
    """Скорость исходника (1 = 30 кадров/с). before: 1x → 0.3x (замах) → 1.3x (рывок стопы); after: 0.35x → 1x."""
    if not after:
        if src < 33.5: return 1.0
        if src < 35.5: return 1.0 - 0.7 * (src - 33.5) / 2.0
        if src < 40.6: return 0.3
        if src < 41.4: return 0.3 + 1.0 * (src - 40.6) / 0.8
        return 1.3
    if src < FC + 2.0: return 0.35
    if src < FC + 6.0: return 0.35 + 0.65 * (src - FC - 2.0) / 4.0
    return 1.0

def timeline(dt):
    """→ список (t_out, src, a_clock, hit_phase)."""
    out = []; t = 0.0; src = 1.0; hit_t = None; a_off = 0.0
    while src < 74.0:
        if hit_t is None and src >= FC:
            src = FC; hit_t = 0.0
        if hit_t is not None and hit_t < HIT:
            a = hit_t * 30 * A_RATE_HIT
            out.append((t, src, a, hit_t / HIT)); hit_t += dt; t += dt
            a_off = HIT * 30 * A_RATE_HIT
            continue
        after = hit_t is not None
        a = (src - FC) + (a_off if after else 0.0)
        out.append((t, src, a, None))
        src += rate(src, after) * 30 * dt; t += dt
    return out

def interp(keys, x):
    if x <= keys[0][0]: return keys[0][1]
    if x >= keys[-1][0]: return keys[-1][1]
    for (x0, v0), (x1, v1) in zip(keys, keys[1:]):
        if x0 <= x <= x1:
            k = (x - x0) / max(x1 - x0, 1e-6); k = k * k * (3 - 2 * k)
            if isinstance(v0, list): return [a + (b - a) * k for a, b in zip(v0, v1)]
            return v0 + (v1 - v0) * k
A_OBJS = [o for o in bpy.data.objects if "eh_keys" in o]
def apply_A(a):
    for o in A_OBJS:
        d = json.loads(o["eh_keys"])
        if "scale" in d: o.scale = interp(d["scale"], a)
        if "vis" in d:
            c = list(o.color); c[3] = interp(d["vis"], a); o.color = c

CAM = {
    "EH_Cam34": [(1, (10.5, -8.0, 3.2), (-6, -3, 2.2)), (30, (9.6, -5.8, 2.8), (-1.8, -2.0, 2.0)), (40, (8.8, -4.4, 2.5), (-0.4, -1.0, 1.9)),
                 (FC, (8.3, -3.9, 2.3), (0.2, -0.5, 1.8)), (FC + 6, (9.4, -3.4, 2.5), (0.3, 1.2, 1.7)), (74, (11.0, -1.5, 2.8), (0.4, 6.0, 1.7))],
    "EH_CamSide": [(1, (12, -1.5, 2.2), (-6, -3, 2.0)), (30, (11, -1.2, 2.0), (-1.8, -2.0, 1.8)), (FC, (9.5, -0.6, 1.6), (0.1, -0.5, 1.4)),
                   (FC + 6, (9.5, 0.4, 1.6), (0.3, 2.2, 1.3)), (74, (10, 3, 1.8), (0.4, 9.0, 1.4))],
}
def lerp3(a, b, k): return tuple(x + (y - x) * k for x, y in zip(a, b))
def cam_at(name, src):
    ks = CAM[name]
    if src <= ks[0][0]: return ks[0][1], ks[0][2]
    for (f0, c0, t0), (f1, c1, t1) in zip(ks, ks[1:]):
        if f0 <= src <= f1:
            k = (src - f0) / (f1 - f0); k = k * k * (3 - 2 * k)
            return lerp3(c0, c1, k), lerp3(t0, t1, k)
    return ks[-1][1], ks[-1][2]
tg = bpy.data.objects["EH_CamTarget"]; tg.animation_data_clear()
for n in CAM:
    c = bpy.data.objects[n]; c.animation_data_clear(); c.data.lens = 24
    for k in list(c.constraints): c.constraints.remove(k)
    t = c.constraints.new("TRACK_TO"); t.target = tg; t.track_axis = "TRACK_NEGATIVE_Z"; t.up_axis = "UP_Y"

def render(name, cam, frames, pct):
    sc.camera = bpy.data.objects[cam]
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = 1280, 720, pct
    sc.render.image_settings.file_format = "PNG"
    d = os.path.join(OUT, name); os.makedirs(d, exist_ok=True)
    rng = random.Random(5)
    for i, (t, src, a, hp) in enumerate(frames):
        f0 = math.floor(src); sc.frame_set(int(f0), subframe=src - f0)
        apply_A(a)
        cl, tl = cam_at(cam, src)
        if hp is not None:      # тряска только в hitstop, затухает
            s = 0.05 * (1 - hp)
            cl = (cl[0] + rng.uniform(-s, s), cl[1] + rng.uniform(-s, s), cl[2] + rng.uniform(-s, s))
            # лёгкий «дожим» камеры к удару во время hitstop
            cl = lerp3(cl, tl, 0.06 * math.sin(math.pi * hp))
        bpy.data.objects[cam].location = cl; tg.location = tl
        sc.render.filepath = os.path.join(d, f"f_{i:04d}.png")
        bpy.ops.render.render(write_still=True)
    with open(os.path.join(d, "timing.json"), "w") as fp:
        json.dump([[round(t, 4), round(src, 3), round(a, 3), hp] for t, src, a, hp in frames], fp)

MODE = globals().get("MODE", "test")
TL60 = timeline(1 / 60)
if MODE == "test":
    pick = []
    for want in (30, 40, 42.0):
        pick.append(min(TL60, key=lambda r: abs(r[1] - want) if r[3] is None and r[2] <= 0 else 1e9))
    hits = [r for r in TL60 if r[3] is not None]; pick += [hits[0], hits[len(hits) // 2], hits[-1]]
    post = [r for r in TL60 if r[3] is None and r[2] > 0]
    pick += [min(post, key=lambda r: abs(r[1] - (FC + w))) for w in (1.5, 4, 9)]
    render("test34", "EH_Cam34", pick, 50)
    render("testside", "EH_CamSide", pick[2:6], 50)
elif MODE == "main34":
    render("main34_60fps", "EH_Cam34", TL60, 80)
elif MODE == "side":
    render("side_60fps", "EH_CamSide", TL60, 50)
elif MODE == "slow34":
    TL = timeline(1 / 240)
    tc = next(t for t, s, a, h in TL if h is not None)
    render("slow34_x4", "EH_Cam34", [r for r in TL if tc - 0.40 <= r[0] <= tc + 0.55], 80)
print("render", MODE, "frames60", len(TL60), "dur", round(TL60[-1][0], 2))
