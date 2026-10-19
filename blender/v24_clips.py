# v24 clips for Thorn Comet / Event Horizon (prototype milestone 1)
import bpy, math, sys, os
from mathutils import Matrix, Vector, Quaternion

XFER = r"C:\Users\qusa\Desktop\AuraVFX_Meshes\xfer"
sys.path.insert(0, XFER)
import importlib, bxanim
importlib.reload(bxanim)

FPS = 30
RIG = bpy.data.objects["__Rig"]
SC = bpy.context.scene
THIGH, SHIN = 0.82, 0.93

SOCCER = {
    'Root': [-4, 0, 0, 0, -0.2, 0], 'Waist': [0, 0, 0], 'Neck': [-6, 0, 0],
    'RS': [5, 0, 10], 'RE': [15], 'RW': [0], 'LS': [5, 0, -10], 'LE': [15], 'LW': [0],
    'RH': [6, 0, 2], 'RK': [-12], 'RA': [0], 'LH': [-4, 0, -2], 'LK': [-12], 'LA': [0],
}

def pb(name):
    return RIG.pose.bones[name]

def frame(f):
    SC.frame_set(f)
    bpy.context.view_layer.update()

def ankle(side):
    return RIG.matrix_world @ pb(side + 'Foot').head

def solve_leg(side, target, foot_fwd=None):
    th, sh, ft = pb(side + 'UpperLeg'), pb(side + 'LowerLeg'), pb(side + 'Foot')
    bpy.context.view_layer.update()
    P = th.parent.matrix.to_3x3().normalized()
    hip = th.head.copy()
    d = target - hip
    L = max(0.2, min(d.length, THIGH + SHIN - 1e-3))
    dn = d.normalized()
    pole = -(P.col[2].normalized())
    pp = (pole - pole.dot(dn) * dn)
    pp = pp.normalized() if pp.length > 1e-4 else Vector((0, 1, 0))
    ca = (THIGH ** 2 + L ** 2 - SHIN ** 2) / (2 * THIGH * L)
    a = math.acos(max(-1, min(1, ca)))
    tdir = (dn * math.cos(a) + pp * math.sin(a)).normalized()
    X = tdir.cross(pp).normalized()
    Y = -tdir
    Z = X.cross(Y)
    Wt = Matrix((X, Y, Z)).transposed()
    knee = hip + tdir * THIGH
    s = (hip + dn * L - knee).normalized()
    Ys = -s
    Zs = X.cross(Ys)
    Ws = Matrix((X, Ys, Zs)).transposed()
    if foot_fwd is None:
        foot_fwd = pole
    ff = Vector((foot_fwd.x, foot_fwd.y, 0)).normalized()
    Yf = Vector((0, 0, 1))
    Zf = -ff
    Xf = Yf.cross(Zf)
    Wf = Matrix((Xf, Yf, Zf)).transposed()
    th.rotation_quaternion = (P.inverted() @ Wt).to_quaternion()
    sh.rotation_quaternion = (Wt.inverted() @ Ws).to_quaternion()
    ft.rotation_quaternion = (Ws.inverted() @ Wf).to_quaternion()

def key_leg(side, f):
    for b in ('UpperLeg', 'LowerLeg', 'Foot'):
        pb(side + b).keyframe_insert('rotation_quaternion', frame=f, group=side + b)

def pin_feet(act, pins, n):
    RIG.animation_data.action = act
    plan = {}
    for side, lst in pins.items():
        tg = []
        for f0, f1, t in lst:
            if t is None:
                frame(f0)
                t = ankle(side).copy()
            tg.append((f0, f1, Vector(t)))
        plan[side] = tg
    for f in range(1, n + 1):
        frame(f)
        for side, tg in plan.items():
            target = None
            for i, (f0, f1, t) in enumerate(tg):
                if f0 <= f <= f1:
                    target = t
                    break
                if i + 1 < len(tg) and f1 < f < tg[i + 1][0]:
                    t1 = tg[i + 1][2]
                    a = (f - f1) / (tg[i + 1][0] - f1)
                    e = a * a * (3 - 2 * a)
                    target = t.lerp(t1, e) + Vector((0, 0, 0.35 * math.sin(math.pi * a)))
                    break
            if target is not None:
                solve_leg(side, target)
                key_leg(side, f)
    bxanim.smooth_handles(act)

def contact_info(name, f, side='Right'):
    RIG.animation_data.action = bpy.data.actions['BX_' + name]
    frame(f)
    foot = pb(side + 'Foot')
    tip = RIG.matrix_world @ foot.matrix @ Vector((0, 0.0, -0.45))
    hrp = RIG.matrix_world @ pb('HumanoidRootPart').head
    return tip, tip - hrp

def build_turn_strike_keys():
    K = [
        (0.00, {'Root': [-10, 0, 0, 0, -0.35, 0], 'LH': [15], 'LK': [-25], 'RH': [-20], 'RK': [-40],
                'RS': [20, 0, 15], 'LS': [20, 0, -15], 'RE': [40], 'LE': [40], 'Neck': [-10, 0, 0]}),
        (0.13, {'Root': [5, -30, 8, 0, -0.55, 0.1], 'Waist': [0, 20, 0], 'LH': [25, 0, -5], 'LK': [-45],
                'RH': [-55, 0, 5], 'RK': [-105], 'RA': [-30],
                'LS': [35, 0, -55], 'LE': [40], 'RS': [-30, 0, 35], 'RE': [30], 'Neck': [-15, 0, 0]}),
        (0.23, {'Root': [-5, 15, 6, 0, -0.55, 0], 'Waist': [-4, -10, 0], 'RH': [-10, 0, 0], 'RK': [-120],
                'RA': [-40], 'LS': [25, 0, -60], 'LE': [35], 'RS': [20, 0, 45], 'Neck': [-20, 0, 0]}),
        (0.30, {'Root': [-12, 12, 6, 0, -0.5, -0.15], 'Waist': [-8, -8, 0], 'RH': [40, 0, -5], 'RK': [-25],
                'RA': [-45], 'LH': [30, 0, -5], 'LK': [-40], 'LS': [40, 0, -65], 'LE': [30],
                'RS': [-20, 0, 40], 'RE': [20], 'Neck': [-25, 0, 0]}),
        (0.40, {'Root': [-2, 15, 4, 0, -0.35, -0.4], 'RH': [85, 0, -10], 'RK': [-10], 'RA': [-30],
                'LH': [10, 0, -3], 'LK': [-20], 'LS': [10, 0, -60], 'RS': [40, 0, 30], 'Neck': [-10, 0, 0]}),
        (0.53, {'Root': [8, 18, 0, 0, -0.2, -0.6], 'Waist': [5, 5, 0], 'RH': [95, 0, -15], 'RK': [-25],
                'LH': [0, 0, -2], 'LK': [-10], 'LS': [-10, 0, -45], 'RS': [50, 0, 20], 'Neck': [0, 0, 0]}),
        (0.70, {'Root': [-5, 10, 0, 0, -0.45, -1.0], 'Waist': [0, 0, 0], 'RH': [35, 0, 0], 'RK': [-30],
                'RA': [0], 'LH': [-25, 0, -2], 'LK': [-35], 'LS': [10, 0, -25], 'RS': [10, 0, 25]}),
        (0.87, {'Root': [-2, 5, 0, 0, -0.3, -1.1], 'RH': [15], 'RK': [-20], 'LH': [-10], 'LK': [-20],
                'LS': [5, 0, -12], 'RS': [5, 0, 12]}),
        (1.00, {'Root': [-4, 0, 0, 0, -0.22, -1.1], 'RH': [6, 0, 2], 'RK': [-12], 'LH': [-4, 0, -2],
                'LK': [-12], 'LS': [5, 0, -10], 'RS': [5, 0, 10], 'RE': [15], 'LE': [15], 'Neck': [-6, 0, 0]}),
    ]
    return bxanim.make_clip('V_Turn_Strike', K, base=SOCCER, lag=False)

def build_run_stop():
    K = [
        (0.00, {'Root': [-18, 0, 0, 0, -0.35, 0], 'RH': [45], 'RK': [-30], 'LH': [-35], 'LK': [-70],
                'RS': [-35, 0, 10], 'RE': [80], 'LS': [50, 0, -10], 'LE': [80], 'Neck': [5, 0, 0]}),
        (0.10, {'Root': [4, 0, 0, 0, -0.42, -0.35], 'RH': [35], 'RK': [-15], 'RA': [15], 'LH': [-25], 'LK': [-60],
                'RS': [10, 0, 20], 'LS': [30, 0, -25], 'Neck': [-5, 0, 0]}),
        (0.25, {'Root': [8, 0, 2, 0, -0.5, -0.75], 'RH': [-10], 'RK': [-35], 'RA': [0], 'LH': [25], 'LK': [-30],
                'LA': [10], 'RS': [20, 0, 25], 'LS': [25, 0, -30], 'Neck': [-10, 0, 0]}),
        (0.40, {'Root': [-10, 0, 0, 0, -0.35, -0.85], 'LH': [15], 'LK': [-25], 'LA': [0], 'RH': [-20], 'RK': [-40],
                'RS': [20, 0, 15], 'LS': [20, 0, -15], 'RE': [40], 'LE': [40], 'Neck': [-10, 0, 0]}),
    ]
    act = bxanim.make_clip('V_Run_Stop', K, base=SOCCER, lag=False)
    n = int(act['bx_len'])
    RP = Vector((0.5, 1.24, ANKLE_Z))
    pin_feet(act, {'Right': [(4, 9, RP)], 'Left': [(8, n, Vector((-0.4, 1.05, ANKLE_Z)))]}, n)
    foot_path(act, 'Right', [(1, Vector((0.5, 0.3, 0.5)), 10), (3, Vector((0.5, 1.0, 0.38)), 15), (4, RP, 0),
                             (9, RP, 0), (10, Vector((0.5, 0.95, 0.5)), -10), (11, Vector((0.5, 0.35, 0.68)), -25),
                             (13, Vector((0.5, -0.43, 0.62)), -20)])
    return act

ANKLE_Z = 0.25

def solve_leg_p(side, target, pitch=0.0):
    solve_leg(side, target)
    if pitch:
        ft = pb(side + 'Foot')
        ft.rotation_quaternion = ft.rotation_quaternion @ Quaternion((1, 0, 0), math.radians(pitch))

def catmull(p0, p1, p2, p3, t):
    t2, t3 = t * t, t * t * t
    return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)

def foot_path(act, side, keys):
    """keys: list of (frame, Vector target, pitch_deg); Catmull-Rom between them, IK each frame."""
    RIG.animation_data.action = act
    fr = [k[0] for k in keys]
    for f in range(fr[0], fr[-1] + 1):
        i = max(j for j in range(len(keys)) if keys[j][0] <= f)
        if i == len(keys) - 1:
            tgt, pit = keys[i][1], keys[i][2]
        else:
            a = (f - keys[i][0]) / (keys[i + 1][0] - keys[i][0])
            p0 = keys[max(0, i - 1)][1]; p1 = keys[i][1]; p2 = keys[i + 1][1]; p3 = keys[min(len(keys) - 1, i + 2)][1]
            tgt = catmull(p0, p1, p2, p3, a)
            pit = keys[i][2] + (keys[i + 1][2] - keys[i][2]) * a
        frame(f)
        solve_leg_p(side, Vector(tgt), pit)
        key_leg(side, f)
    bxanim.smooth_handles(act)

def build_turn_strike2():
    act = build_turn_strike_keys()
    n = int(act['bx_len'])
    PL = Vector((-0.4, 0.2, ANKLE_Z))
    pin_feet(act, {'Left': [(1, 21, PL), (27, n, Vector((-0.42, 1.25, ANKLE_Z)))],
                   'Right': [(21, n, Vector((0.32, 1.85, ANKLE_Z)))]}, n)
    foot_path(act, 'Right', [
        (1, Vector((0.5, -1.28, 0.62)), -20),
        (3, Vector((0.5, -1.05, 1.0)), -15),
        (5, Vector((0.45, -1.15, 1.45)), -20),
        (8, Vector((0.55, -0.55, 0.85)), -45),
        (10, Vector((0.42, 0.45, 0.42)), -50),
        (12, Vector((0.25, 1.35, 0.95)), -40),
        (14, Vector((0.05, 1.85, 1.5)), -30),
        (17, Vector((-0.15, 2.05, 1.8)), -20),
        (20, Vector((0.2, 1.95, 0.9)), 0),
        (21, Vector((0.32, 1.85, ANKLE_Z)), 0),
    ])
    return act


def build_left_fix_runstop(act):
    foot_path(act, 'Left', [(4, Vector((-0.5, -0.86, 0.67)), 0), (5, Vector((-0.48, -0.39, 0.45)), 0),
                            (6, Vector((-0.45, 0.3, 0.42)), 5), (7, Vector((-0.42, 0.86, 0.33)), 5),
                            (8, Vector((-0.4, 1.05, ANKLE_Z)), 0)])

BONES = ['LowerTorso', 'UpperTorso', 'Head', 'RightUpperArm', 'RightLowerArm', 'RightHand', 'LeftUpperArm',
         'LeftLowerArm', 'LeftHand', 'RightUpperLeg', 'RightLowerLeg', 'RightFoot', 'LeftUpperLeg', 'LeftLowerLeg',
         'LeftFoot']

def snap(actname, f):
    RIG.animation_data.action = bpy.data.actions[actname]
    SC.frame_set(int(f), subframe=f - int(f))
    return {b: (pb(b).rotation_quaternion.copy(), pb(b).location.copy()) for b in BONES}

def build_preview(name='BX_V24_Preview', sprint_cs=1.3, sprint_frames=24):
    """sprint (in place, root carried forward at clip speed) -> V_Run_Stop -> V_Turn_Strike, root motion kept."""
    seq = []
    import json
    ADV = json.loads(bpy.data.texts['v24_sprint_adv'].as_string())   # foot-locked advance per sprint frame
    def adv_at(f0, f1):   # distance travelled between clip frames f0 -> f1 (f in 1..17, wraps)
        d = 0.0; f = f0
        while f < f1 - 1e-6:
            i = int((f - 1) % 16); step = min(1 - ((f - 1) % 1), f1 - f)
            d += ADV[i] * step; f += step
        return d
    off = (bpy.data.actions['BX_V_Run_Stop'].get('entry_sprint_phase', 5.0) - 1 - sprint_frames * sprint_cs) % 16
    fs = [1 + ((k * sprint_cs + off) % 16) for k in range(sprint_frames)]
    cum = [0.0]
    for k in range(1, sprint_frames):
        f0 = 1 + (((k - 1) * sprint_cs + off) % 16); f1 = f0 + sprint_cs
        cum.append(cum[-1] + adv_at(f0, f1))
    total = cum[-1] + adv_at(fs[-1], fs[-1] + sprint_cs)
    for k in range(sprint_frames):
        seq.append(('BX_MX_Sprint', fs[k], -(total - cum[k])))
    for f in range(1, int(bpy.data.actions['BX_V_Run_Stop']['bx_len']) + 1):
        seq.append(('BX_V_Run_Stop', f, 0.0))
    for f in range(1, int(bpy.data.actions['BX_V_Turn_Strike']['bx_len']) + 1):
        seq.append(('BX_V_Turn_Strike', f, STOP_DY))
    frames = [(snap(a, f), dy) for a, f, dy in seq]
    old = bpy.data.actions.get(name)
    if old:
        bpy.data.actions.remove(old)
    dst = bpy.data.actions.new(name); dst.use_fake_user = True
    RIG.animation_data.action = dst
    for i, (d, dy) in enumerate(frames):
        for b, (q, l) in d.items():
            p_ = pb(b); p_.rotation_quaternion = q
            p_.keyframe_insert('rotation_quaternion', frame=i + 1, group=b)
            if b == 'LowerTorso':
                # bone-local Z = world -Y  -> forward travel is negative local Z
                p_.location = Vector((l.x, l.y, l.z - dy))
                p_.keyframe_insert('location', frame=i + 1, group=b)
    for fc in bxanim._fcurves(dst):
        for kp in fc.keyframe_points:
            kp.interpolation = 'LINEAR'
    dst['bx_len'] = len(frames)
    return dst, len(seq) - 31

def foot_slide_report(actname, f0, f1):
    """per frame: lower foot world speed (studs/s) when it is on the ground (ankle z < 0.33)"""
    RIG.animation_data.action = bpy.data.actions[actname]
    prev = None; out = []
    for f in range(f0, f1 + 1):
        frame(f)
        L = ankle('Left').copy(); R = ankle('Right').copy()
        if prev:
            for side, cur, pr in (('L', L, prev[0]), ('R', R, prev[1])):
                if cur.z < 0.33 and pr.z < 0.33:
                    v = (Vector((cur.x, cur.y, 0)) - Vector((pr.x, pr.y, 0))).length * FPS
                    out.append((f, side, round(v, 2)))
        prev = (L, R)
    return out


def best_sprint_phase(target_act, tf=1):
    tgt = snap(target_act, tf)
    best = None
    for k in range(64):
        f = 1 + k * 0.25
        d = snap('BX_MX_Sprint', f)
        err = sum(math.degrees(d[b][0].rotation_difference(tgt[b][0]).angle) for b in BONES if b != 'LowerTorso')
        if best is None or err < best[0]:
            best = (err, f)
    return best

def blend_entry_from_sprint(act, phase, nblend=4):
    src = snap('BX_MX_Sprint', phase)
    RIG.animation_data.action = act
    for i in range(nblend):
        f = 1 + i
        w = 1 - i / nblend
        frame(f)
        for b in BONES:
            q0 = src[b][0]; q1 = pb(b).rotation_quaternion.copy()
            if q0.dot(q1) < 0: q0 = -q0
            pb(b).rotation_quaternion = q1.slerp(q0, w)
            pb(b).keyframe_insert('rotation_quaternion', frame=f, group=b)
    act['entry_sprint_phase'] = phase


# ======================================================================
# v2 (19.10, after review of measurements):
#  - V_Run_Stop: realistic braking distance (torso decelerates from sprint ~14 st/s
#    to 0 over STOP_TRAVEL studs, ease-out), torso path corrected per frame;
#    left plant foot locked facing forward; continuous with V_Turn_Strike (STOP_DY).
#  - V_Turn_Strike: arms counter-balance the right-foot strike; left plant foot locked
#    facing the kick direction (no pivot drift).
# ======================================================================
STOP_TRAVEL = 2.8
STOP_DY = 2.5          # Turn_Strike root offset after Run_Stop (keeps torso + left foot continuous)
TS_ARMS = {0.00: ([10, 0, 12], 30, [10, 0, -15], 30), 0.13: ([-25, 0, 15], 25, [40, 0, -45], 25),
           0.23: ([-30, 0, 18], 25, [35, 0, -65], 20), 0.30: ([-35, 0, 18], 30, [25, 0, -70], 20),
           0.40: ([-25, 0, 15], 25, [10, 0, -65], 20), 0.53: ([5, 0, 15], 20, [-5, 0, -50], 20),
           0.70: ([10, 0, 12], 20, [5, 0, -25], 20), 0.87: ([5, 0, 10], 15, [5, 0, -12], 15),
           1.00: ([5, 0, 10], 15, [5, 0, -10], 15)}

_solve_leg_orig = solve_leg
def solve_leg(side, target, foot_fwd=None):
    if foot_fwd is None and side == 'Left':
        foot_fwd = Vector((0, 1, 0))
    return _solve_leg_orig(side, target, foot_fwd)

def build_run_stop_v2(phase=11.75):
    D, DY = STOP_TRAVEL, STOP_DY
    def pz(t):
        u = min(t / 0.4, 1); return -D * (1 - (1 - u) ** 2)
    K = [
        (0.00, {'Root': [-14, 0, 0, 0, -0.35, pz(0)], 'RH': [45], 'RK': [-30], 'LH': [-35], 'LK': [-70],
                'RS': [-35, 0, 10], 'RE': [80], 'LS': [50, 0, -10], 'LE': [80], 'Neck': [5, 0, 0]}),
        (0.10, {'Root': [-6, 0, 0, 0, -0.42, pz(0.10)], 'RH': [35], 'RK': [-15], 'RA': [15], 'LH': [-25], 'LK': [-60],
                'RS': [10, 0, 20], 'LS': [30, 0, -25], 'Neck': [-5, 0, 0]}),
        (0.25, {'Root': [5, 0, 2, 0, -0.5, pz(0.25)], 'RH': [-10], 'RK': [-35], 'RA': [0], 'LH': [25], 'LK': [-30],
                'LA': [10], 'RS': [20, 0, 25], 'LS': [25, 0, -30], 'Neck': [-10, 0, 0]}),
        (0.40, {'Root': [-10, 0, 0, 0, -0.35, pz(0.40)], 'LH': [15], 'LK': [-25], 'LA': [0], 'RH': [-20], 'RK': [-40],
                'RS': [20, 0, 15], 'LS': [20, 0, -15], 'RE': [40], 'LE': [40], 'Neck': [-10, 0, 0]}),
    ]
    act = bxanim.make_clip('V_Run_Stop', K, base=SOCCER, lag=False)
    n = int(act['bx_len'])
    blend_entry_from_sprint(act, phase)
    RIG.animation_data.action = act
    LT = bpy.data.objects['LowerTorso']
    frame(1); y0 = LT.matrix_world.translation.y
    for _ in range(2):
        for f in range(1, n + 1):
            frame(f)
            u = (f - 1) / (n - 1)
            err = y0 + D * (1 - (1 - u) ** 2) - LT.matrix_world.translation.y
            b = pb('LowerTorso'); b.location.z -= err
            b.keyframe_insert('location', frame=f, group='LowerTorso')
    for fc in bxanim._fcurves(act):
        if 'LowerTorso' in fc.data_path and 'location' in fc.data_path:
            for kp in fc.keyframe_points:
                kp.interpolation = 'LINEAR'
    RP = Vector((0.5, 1.7, ANKLE_Z))
    pin_feet(act, {'Right': [(4, 9, RP)], 'Left': [(8, n, Vector((-0.4, 0.2 + DY, ANKLE_Z)))]}, n)
    foot_path(act, 'Right', [(1, Vector((0.5, 0.4, 0.5)), 10), (3, Vector((0.5, 1.55, 0.32)), 10), (4, RP, 0),
                             (9, RP, 0), (10, Vector((0.5, 1.85, 0.5)), -10), (11, Vector((0.5, 1.6, 0.68)), -25),
                             (13, Vector((0.5, -1.28 + DY, 0.62)), -20)])
    foot_path(act, 'Left', [(4, Vector((-0.5, 0.6, 0.67)), 0), (5, Vector((-0.48, 1.35, 0.5)), 0),
                            (6, Vector((-0.45, 2.05, 0.42)), 5), (7, Vector((-0.42, 2.55, 0.33)), 5),
                            (8, Vector((-0.4, 0.2 + DY, ANKLE_Z)), 0)])
    act['entry_sprint_phase'] = phase
    act['stop_travel'] = D
    return act

def build_turn_strike_v2():
    real = bxanim.make_clip
    def patched(name, K, **kw):
        for t, d in K:
            a = TS_ARMS[round(t, 2)]
            d['RS'], d['RE'], d['LS'], d['LE'] = a[0], [a[1]], a[2], [a[3]]
        return real(name, K, **kw)
    bxanim.make_clip = patched
    try:
        act = build_turn_strike2()
    finally:
        bxanim.make_clip = real
    act['contact_frame'] = 11   # measured: foot meets ball at clip frame 11
    return act

def build_all_v2():
    s = build_run_stop_v2()
    t = build_turn_strike_v2()
    return s, t


# ======================================================================
# v3 (19.10, owner review): ONE continuous running kick, no stop.
#   last stride (R stance) -> L plant beside ball -> pelvis/torso wind-up ->
#   whip (knee snaps at contact) -> follow-through high -> momentum step-through.
#   Conventions (probed): +Y forward, +X right, +Z up; Root rx + = lean back,
#   ry + = turn left; RS/LS rx + = arm forward; RS rz + = right arm out, LS rz - = left arm out.
# ======================================================================
RK_N = 34
RK_CONTACT = 12
# pelvis forward speed (studs/frame) at key frames, linearly interpolated
RK_VEL = [(1, 0.43), (6, 0.33), (12, 0.17), (16, 0.2), (22, 0.15), (34, 0.0)]
RK_KEYS = [
    (0.000, {'Root': [-14, 0, 0, 0, -0.35, 0], 'Waist': [0, 0, 0], 'Neck': [5, 0, 0],
             'RS': [-35, 0, 10], 'RE': [80], 'LS': [50, 0, -10], 'LE': [80]}),
    (0.167, {'Root': [-5, -15, 0, 0, -0.5, 0], 'Waist': [0, 5, 0], 'Neck': [-15, 8, 0],
             'RS': [-15, 0, 10], 'RE': [25], 'LS': [30, 0, -45], 'LE': [30]}),
    (0.267, {'Root': [-3, -32, 0, 0, -0.55, 0], 'Waist': [-2, 12, 0], 'Neck': [-25, 18, 0],
             'RS': [-32, 0, 8], 'RE': [20], 'LS': [45, 0, -80], 'LE': [20]}),
    (0.367, {'Root': [-12, 12, 0, 0, -0.62, 0], 'Waist': [-6, -6, 0], 'Neck': [-28, -6, 0],
             'RS': [5, 0, 10], 'RE': [25], 'LS': [10, 0, -85], 'LE': [15]}),
    (0.500, {'Root': [6, 26, 0, 0, -0.4, 0], 'Waist': [2, -6, 0], 'Neck': [-10, -12, 0],
             'RS': [40, 0, 20], 'RE': [40], 'LS': [-25, 0, -70], 'LE': [30]}),
    (0.700, {'Root': [-10, 10, 0, 0, -0.45, 0], 'Waist': [0, 0, 0], 'Neck': [-5, -4, 0],
             'RS': [-10, 0, 20], 'RE': [40], 'LS': [20, 0, -30], 'LE': [40]}),
    (0.900, {'Root': [-6, 2, 0, 0, -0.3, 0], 'Waist': [0, 0, 0], 'Neck': [-6, 0, 0],
             'RS': [5, 0, 12], 'RE': [20], 'LS': [5, 0, -14], 'LE': [20]}),
    (1.100, {'Root': [-4, 0, 0, 0, -0.2, 0], 'Waist': [0, 0, 0], 'Neck': [-6, 0, 0],
             'RS': [5, 0, 10], 'RE': [15], 'LS': [5, 0, -10], 'LE': [15]}),
]

def _vel(f):
    for (f0, v0), (f1, v1) in zip(RK_VEL, RK_VEL[1:]):
        if f0 <= f <= f1:
            return v0 + (v1 - v0) * (f - f0) / (f1 - f0)
    return 0.0

def build_run_kick(phase=None):
    act = bxanim.make_clip('V_Run_Kick', RK_KEYS, base=SOCCER, lag=True)
    n = int(act['bx_len'])
    if phase is not None:
        blend_entry_from_sprint(act, phase, nblend=3)
    RIG.animation_data.action = act
    LT = bpy.data.objects['LowerTorso']
    # target torso y per frame (integrated velocity), corrected through Root location
    P = {1: 0.0}
    for f in range(2, n + 1):
        P[f] = P[f - 1] + _vel(f - 0.5)
    frame(1); y0 = LT.matrix_world.translation.y
    for _ in range(3):
        for f in range(1, n + 1):
            frame(f)
            err = y0 + P[f] - LT.matrix_world.translation.y
            b = pb('LowerTorso'); b.location.z -= err
            b.keyframe_insert('location', frame=f, group='LowerTorso')
    for fc in bxanim._fcurves(act):
        if 'LowerTorso' in fc.data_path and 'location' in fc.data_path:
            for kp in fc.keyframe_points:
                kp.interpolation = 'LINEAR'
    T = {f: y0 + P[f] for f in P}           # torso world y
    Yb = T[RK_CONTACT] + 0.75                 # ball centre y
    Z = ANKLE_Z
    V = lambda x, y, z: Vector((x, y, z))
    RF1 = T[1] + 0.6                          # penultimate right step (sprint lands R ~0.6 ahead of torso)
    LPL = V(-0.45, Yb - 0.3, Z)               # left plant beside ball
    LND_L = V(-0.42, Yb + 1.05, Z)            # momentum hop: left lands
    LND_R = V(0.38, Yb + 1.75, Z)             # right steps through
    LEND = V(-0.4, LND_R.y + 0.15, Z)         # left closes the stance
    pin_feet(act, {'Right': [(1, 4, V(0.48, RF1, Z)), (23, n, LND_R)],
                   'Left': [(6, 16, LPL), (20, 25, LND_L), (30, n, LEND)]}, n)
    foot_path(act, 'Left', [(1, V(-0.45, T[1] - 1.05, 1.0), 0), (3, V(-0.46, T[3] - 0.45, 0.95), 0),
                            (5, V(-0.46, LPL.y - 0.45, 0.45), 5), (6, LPL, 0)])
    foot_path(act, 'Left', [(16, LPL, 0), (18, V(-0.44, (LPL.y + LND_L.y) / 2, 0.55), 0), (20, LND_L, 0)])
    foot_path(act, 'Left', [(25, LND_L, 0), (27, V(-0.42, (LND_L.y + LEND.y) / 2, 0.5), 0), (30, LEND, 0)])
    foot_path(act, 'Right', [
        (4, V(0.48, RF1, Z), 0),
        (5, V(0.48, T[5] - 0.55, 0.4), 15),
        (7, V(0.48, T[7] - 1.0, 0.95), 10),
        (9, V(0.47, Yb - 2.3, 1.5), 0),          # max backswing: heel high behind
        (10, V(0.46, Yb - 2.25, 0.95), -20),     # thigh drives, knee still folded
        (11, V(0.44, Yb - 1.6, 0.5), -45),       # knee snaps open
        (12, V(0.42, Yb - 0.72, 0.56), -60),     # CONTACT: ~27 st/s, instep behind ball centre
        (13, V(0.35, Yb + 0.2, 1.0), -55),
        (14, V(0.27, Yb + 0.75, 1.6), -45),
        (16, V(0.15, Yb + 0.95, 2.05), -35),
        (18, V(0.12, Yb + 1.15, 1.85), -20),
        (20, V(0.25, Yb + 1.5, 0.95), -5),
        (23, LND_R, 0),
    ])
    act['contact_frame'] = RK_CONTACT + 1   # measured: foot reaches the ball on frame 13 (peak whip speed)
    act['ball_y'] = Yb
    act['entry_sprint_phase'] = phase if phase is not None else -1
    return act


def build_preview_kick(name='BX_V24_Preview2', sprint_cs=1.0, sprint_frames=30, kick='BX_V_Run_Kick'):
    """sprint (root advanced by foot-locked table) -> running kick; kick offset solved so the torso is continuous."""
    import json
    ADV = json.loads(bpy.data.texts['v24_sprint_adv'].as_string())
    def adv_at(f0, f1):
        d = 0.0; f = f0
        while f < f1 - 1e-6:
            i = int((f - 1) % 16); step = min(1 - ((f - 1) % 1), f1 - f)
            d += ADV[i] * step; f += step
        return d
    ph = bpy.data.actions[kick].get('entry_sprint_phase', 1.0)
    off = (ph - 1 - sprint_frames * sprint_cs) % 16
    fs = [1 + ((k * sprint_cs + off) % 16) for k in range(sprint_frames)]
    cum = [0.0]
    for k in range(1, sprint_frames):
        cum.append(cum[-1] + adv_at(fs[k - 1], fs[k - 1] + sprint_cs))
    LT = bpy.data.objects['LowerTorso']
    def torso_y(act, f, dy):
        RIG.animation_data.action = bpy.data.actions[act]; SC.frame_set(int(f), subframe=f - int(f))
        bpy.context.view_layer.update()
        return LT.matrix_world.translation.y - dy   # location.z - dy  => world y + dy
    # where the sprint torso would be one frame after its last frame
    last = sprint_frames - 1
    y_next = torso_y('BX_MX_Sprint', fs[last], 0) + cum[last] + adv_at(fs[last], fs[last] + sprint_cs)
    y_kick1 = torso_y(kick, 1, 0)
    kick_dy = y_next - y_kick1
    seq = [('BX_MX_Sprint', fs[k], cum[k]) for k in range(sprint_frames)]
    for f in range(1, int(bpy.data.actions[kick]['bx_len']) + 1):
        seq.append((kick, f, kick_dy))
    frames = [(snap(a, f), dy) for a, f, dy in seq]
    old = bpy.data.actions.get(name)
    if old:
        bpy.data.actions.remove(old)
    dst = bpy.data.actions.new(name); dst.use_fake_user = True
    RIG.animation_data.action = dst
    for i, (d, dy) in enumerate(frames):
        for b, (q, l) in d.items():
            p_ = pb(b); p_.rotation_quaternion = q
            p_.keyframe_insert('rotation_quaternion', frame=i + 1, group=b)
            if b == 'LowerTorso':
                p_.location = Vector((l.x, l.y, l.z - dy))
                p_.keyframe_insert('location', frame=i + 1, group=b)
    for fc in bxanim._fcurves(dst):
        for kp in fc.keyframe_points:
            kp.interpolation = 'LINEAR'
    dst['bx_len'] = len(frames)
    dst['kick_start'] = sprint_frames + 1
    dst['kick_dy'] = kick_dy
    return dst


# ======================================================================
# v4 (19.10, owner review #2): stronger pelvis/torso coil, bigger backswing,
# arms in counter-phase, longer follow-through + 3 settling steps (44 fr),
# and a TURNING variant (approach at TURN degrees to the kick line; the body
# coils through the turn instead of the root just being rotated).
# Kick frame: ball centre (0.38, 0, 0.62), kick direction +Y. Contact = frame 13.
# Root ry + = turn left; rz + = lean left; rx + = lean back.
# ======================================================================
K4_N, K4_CONTACT = 44, 13
K4_SPEED = [(1, 0.43), (6, 0.34), (12, 0.18), (14, 0.17), (20, 0.14), (28, 0.09), (36, 0.04), (44, 0.0)]
K4_HEAD_W = [(1, 1.0), (6, 0.8), (10, 0.45), (13, 0.2), (20, 0.1), (44, 0.06)]    # travel-heading weight of TURN

def _lin(tab, f):
    if f <= tab[0][0]: return tab[0][1]
    for (f0, v0), (f1, v1) in zip(tab, tab[1:]):
        if f0 <= f <= f1:
            return v0 + (v1 - v0) * (f - f0) / (f1 - f0)
    return tab[-1][1]

def k4_keys(turn):
    # body yaw = straight-kick coil  - turn * remaining heading weight (pelvis turns WITH the run, then through the ball)
    def ry(base, wb): return base - turn * wb
    def neck_y(rootry, waisty): return max(-35, min(35, -0.5 * (rootry + waisty)))
    rows = [
        # t,   rx,  ry_base, wb,  rz,  py,    waist(rx,ry,rz), RS, RE, LS, LE, RW, LW
        (0.000, -14,   0,  1.00,  0, -0.35, (0, 0, 0),    [-35, 0, 10], 80, [50, 0, -10], 80),
        (0.100, -8,   -8,  0.90,  3, -0.42, (0, 4, 0),    [-30, 0, 12], 55, [45, 0, -25], 55),
        (0.167, -4,  -20,  0.75,  6, -0.52, (0, 8, -2),   [-28, 0, 15], 35, [45, 0, -45], 35),
        (0.233, -2,  -38,  0.55,  10, -0.56, (-2, 14, -3), [5, 0, 22], 45, [60, 0, -75], 25),
        (0.300, -3,  -48,  0.40,  13, -0.58, (-3, 18, -4), [20, 0, 25], 45, [62, 0, -88], 20),
        (0.367, -10, -15,  0.18,  14, -0.63, (-6, 6, -2),  [-10, 0, 20], 35, [25, 0, -90], 20),
        (0.400, -14,  18,  0.10,  13, -0.64, (-8, -8, 0),  [-35, 0, 20], 30, [-5, 0, -80], 20),
        (0.467, -2,   34,  0.06,  10, -0.50, (-2, -12, 2), [-10, 0, 18], 50, [-30, 0, -60], 30),
        (0.533,  8,   42,  0.04,  8, -0.38, (2, -10, 2),  [40, 0, 12], 65, [-38, 0, -45], 40),
        (0.633,  2,   28,  0.03,  4, -0.42, (0, -6, 0),   [30, 0, 12], 55, [-15, 0, -30], 45),
        (0.733, -8,   14,  0.02,  0, -0.46, (0, -2, 0),   [-20, 0, 12], 45, [25, 0, -18], 50),
        (0.933, -6,    4,  0.0,  -2, -0.36, (0, 0, 0),    [18, 0, 10], 35, [-15, 0, -12], 35),
        (1.167, -5,    0,  0.0,   0, -0.28, (0, 0, 0),    [-8, 0, 10], 25, [8, 0, -10], 25),
        (1.433, -4,    0,  0.0,   0, -0.20, (0, 0, 0),    [5, 0, 10], 15, [5, 0, -10], 15),
    ]
    K = []
    for t, rx, rb, wb, rz, py, w, RS, RE, LS, LE in rows:
        yaw = ry(rb, wb)
        K.append((t, {'Root': [rx, yaw, rz, 0, py, 0], 'Waist': list(w), 'Neck': [-12 if t < 0.5 else -6, neck_y(yaw, w[1]), 0],
                      'RS': RS, 'RE': [RE], 'LS': LS, 'LE': [LE], 'RW': [-10], 'LW': [-10]}))
    return K

def _dir(a):
    return Vector((math.sin(math.radians(a)), math.cos(math.radians(a)), 0))

def k4_torso_path(turn, n=K4_N, anchor=(-0.05, -0.75), af=12):
    pos = {1: Vector((0, 0, 0))}
    for f in range(2, n + 1):
        a = turn * _lin(K4_HEAD_W, f - 0.5)
        pos[f] = pos[f - 1] + _dir(a) * _lin(K4_SPEED, f - 0.5)
    off = Vector((anchor[0], anchor[1], 0)) - pos[af]
    return {f: pos[f] + off for f in pos}

FOOT_FWD_FN = None
_solve_leg_v2 = solve_leg
def solve_leg(side, target, foot_fwd=None):
    if foot_fwd is None and FOOT_FWD_FN is not None:
        foot_fwd = FOOT_FWD_FN(side, SC.frame_current)
    return _solve_leg_v2(side, target, foot_fwd)

def build_kick4(name='V_Run_Kick', turn=0.0, phase=13.5):
    global FOOT_FWD_FN
    def _fwd(side, f):                 # planted feet keep a fixed heading (no pivot drift)
        if side == 'Right':
            if f <= 4: return _dir(turn * _lin(K4_HEAD_W, 1))
            if f >= 23: return _dir(turn * _lin(K4_HEAD_W, 23))
            return None                # swing: knee-pole orientation
        if 6 <= f <= 17: return Vector((0, 1, 0))
        if f < 6: return None
        return _dir(turn * _lin(K4_HEAD_W, 20))
    FOOT_FWD_FN = _fwd
    act = bxanim.make_clip(name, k4_keys(turn), base=SOCCER, lag=True)
    n = int(act['bx_len'])
    blend_entry_from_sprint(act, phase, nblend=3)
    RIG.animation_data.action = act
    LT = bpy.data.objects['LowerTorso']
    TP = k4_torso_path(turn, n)
    for _ in range(3):
        for f in range(1, n + 1):
            frame(f)
            w = LT.matrix_world.translation
            e = TP[f] - Vector((w.x, w.y, 0))
            b = pb('LowerTorso'); b.location.x += e.x; b.location.z -= e.y
            b.keyframe_insert('location', frame=f, group='LowerTorso')
    for fc in bxanim._fcurves(act):
        if 'LowerTorso' in fc.data_path and 'location' in fc.data_path:
            for kp in fc.keyframe_points:
                kp.interpolation = 'LINEAR'
    Z = ANKLE_Z
    V = lambda v, z: Vector((v.x, v.y, z))
    def heading(f): return _dir(turn * _lin(K4_HEAD_W, f))
    def body(f):                         # body facing from the yaw keys (approx: same weights)
        return heading(f)
    def right(d): return Vector((d.y, -d.x, 0))
    d1 = heading(1)
    RF1 = V(TP[1] + d1 * 0.6 + right(d1) * 0.48, Z)
    LPL = Vector((-0.45, -0.3, Z))
    def step(f, side, fwd=0.35):
        d = heading(f); return V(TP[f] + d * fwd + right(d) * (0.45 if side == 'R' else -0.45), Z)
    RL1, LL1 = step(23, 'R', 0.55), step(20, 'L', 0.25)
    LL2, RL2 = step(31, 'L', 0.35), step(37, 'R', 0.2)
    pin_feet(act, {'Right': [(1, 4, RF1), (23, 33, RL1), (37, n, RL2)],
                   'Left': [(6, 17, LPL), (20, 28, LL1), (31, n, LL2)]}, n)
    d3 = heading(3)
    foot_path(act, 'Left', [(1, V(TP[1] - d1 * 1.05 - right(d1) * 0.45, 1.0), 0),
                            (3, V(TP[3] - d3 * 0.4 - right(d3) * 0.46, 0.95), 0),
                            (5, V((TP[5] + LPL) * 0.5 + Vector((0, -0.2, 0)), 0.5), 5), (6, LPL, 0)])
    # kicking leg: backswing follows the coiled body (behind it), then swings through the ball line
    b9 = heading(9); b10 = heading(10)
    B = Vector((0.38, 0.0, 0))
    foot_path(act, 'Right', [
        (4, RF1, 0),
        (5, V(TP[5] - heading(5) * 0.55 + right(heading(5)) * 0.48, 0.45), 15),
        (7, V(TP[7] - heading(7) * 1.15 + right(heading(7)) * 0.5, 1.15), 10),
        (9, V(B - b9 * 2.45 + right(b9) * 0.35, 1.85), 0),        # high heel, far back
        (10, V(B - b10 * 2.35 + right(b10) * 0.3, 1.25), -20),
        (11, Vector((0.46, -2.05, 0.8)), -40),
        (12, Vector((0.44, -1.4, 0.5)), -55),
        (13, Vector((0.42, -0.5, 0.58)), -62),                    # CONTACT (~27 st/s)
        (14, Vector((0.36, 0.3, 1.05)), -55),
        (15, Vector((0.28, 0.9, 1.75)), -45),
        (17, Vector((0.12, 1.3, 2.4)), -30),                      # high finish
        (19, Vector((0.1, 1.5, 2.15)), -15),
        (21, V((Vector((0.2, 1.7, 0)) + RL1) * 0.5, 1.0), -5),
        (23, RL1, 0),
    ])
    act['contact_frame'] = K4_CONTACT + 1   # measured: foot meets the ball between fr 13 and 14 (closest on 14)
    act['turn'] = turn
    act['entry_sprint_phase'] = phase
    act['tp1'] = list(TP[1][:2])
    FOOT_FWD_FN = None
    return act

def build_preview4(kick, name, sprint_cs=1.0, sprint_frames=30):
    import json
    ADV = json.loads(bpy.data.texts['v24_sprint_adv'].as_string())
    def adv_at(f0, f1):
        d = 0.0; f = f0
        while f < f1 - 1e-6:
            i = int((f - 1) % 16); st = min(1 - ((f - 1) % 1), f1 - f)
            d += ADV[i] * st; f += st
        return d
    A = bpy.data.actions[kick]
    turn = A.get('turn', 0.0); ph = A.get('entry_sprint_phase', 13.5)
    a1 = turn * _lin(K4_HEAD_W, 1); d1 = _dir(a1)
    TP1 = Vector((A['tp1'][0], A['tp1'][1], 0))
    off = (ph - 1 - sprint_frames * sprint_cs) % 16
    fs = [1 + ((k * sprint_cs + off) % 16) for k in range(sprint_frames)]
    cum = [0.0]
    for k in range(1, sprint_frames):
        cum.append(cum[-1] + adv_at(fs[k - 1], fs[k - 1] + sprint_cs))
    total = cum[-1] + adv_at(fs[-1], fs[-1] + sprint_cs)
    qy = Quaternion(Vector((0, 1, 0)), math.radians(-a1))      # world yaw (body faces travel dir)
    LT = bpy.data.objects['LowerTorso']
    frames = []
    for k in range(sprint_frames):
        d = snap('BX_MX_Sprint', fs[k])
        q, l = d['LowerTorso']
        d['LowerTorso'] = (qy @ q, l)
        frames.append(('S', d, TP1 - d1 * (total - cum[k])))
    for f in range(1, int(A['bx_len']) + 1):
        frames.append(('K', snap(kick, f), None))
    old = bpy.data.actions.get(name)
    if old: bpy.data.actions.remove(old)
    dst = bpy.data.actions.new(name); dst.use_fake_user = True
    RIG.animation_data.action = dst
    for i, (kind, d, want) in enumerate(frames):
        for b, (q, l) in d.items():
            p_ = pb(b); p_.rotation_quaternion = q
            p_.keyframe_insert('rotation_quaternion', frame=i + 1, group=b)
            if b == 'LowerTorso':
                p_.location = l.copy(); p_.keyframe_insert('location', frame=i + 1, group=b)
        if kind == 'S':        # place sprint torso on the approach line
            SC.frame_set(i + 1); bpy.context.view_layer.update()
            for _ in range(2):
                w = LT.matrix_world.translation; e = want - Vector((w.x, w.y, 0))
                p_ = pb('LowerTorso'); p_.location.x += e.x; p_.location.z -= e.y
                p_.keyframe_insert('location', frame=i + 1, group='LowerTorso')
                SC.frame_set(i + 1); bpy.context.view_layer.update()
    for fc in bxanim._fcurves(dst):
        for kp in fc.keyframe_points:
            kp.interpolation = 'LINEAR'
    dst['bx_len'] = len(frames); dst['kick_start'] = sprint_frames + 1
    dst['contact'] = sprint_frames + K4_CONTACT
    return dst



# ======================================================================
# v5 (19.10, owner review #3): more expressive coil / whip / finish.
#  finish='run'  : after the kick the player carries on into a jog (no return to neutral)
#  finish='pose' : held, asymmetric finishing pose facing past the target
#  The turn kick (turn=90) gets a deeper pelvis-shoulder coil (X-factor ~ 28 deg),
#  lower weight on the plant leg, lean onto the plant side, and a held high finish.
# ======================================================================
K5_ROWS = {
 'straight': [
  (0.000, -14,   0, 0,  -0.35, (0, 0, 0),    [-35, 0, 10], 80, [50, 0, -10], 80),
  (0.100, -8,  -10, 4,  -0.42, (0, 5, 0),    [-30, 0, 12], 55, [45, 0, -25], 55),
  (0.167, -4,  -24, 7,  -0.54, (0, 10, -2),  [-25, 0, 15], 35, [50, 0, -50], 32),
  (0.233, -1,  -44, 11, -0.58, (-2, 18, -3), [12, 0, 24], 48, [65, 0, -80], 24),
  (0.300, -2,  -56, 14, -0.60, (-3, 24, -4), [25, 0, 26], 48, [68, 0, -92], 20),
  (0.367, -11, -16, 15, -0.64, (-7, 7, -2),  [-12, 0, 22], 35, [28, 0, -92], 20),
  (0.400, -15,  20, 13, -0.64, (-9, -9, 0),  [-40, 0, 22], 30, [-5, 0, -82], 20),
  (0.467,  0,   40, 10, -0.48, (-2, -13, 2), [-15, 0, 18], 50, [-32, 0, -62], 30),
  (0.533, 12,   50, 7,  -0.34, (3, -12, 2),  [45, 0, 12], 68, [-42, 0, -48], 40),
  (0.633,  2,   30, 3,  -0.40, (0, -6, 0),   [30, 0, 12], 60, [-10, 0, -30], 50),
  (0.733, -10,  10, 0,  -0.38, (0, 4, 0),    [-35, 0, 10], 80, [45, 0, -10], 80),
  (0.967, -12,  -4, 0,  -0.38, (0, -4, 0),   [40, 0, 10], 80, [-35, 0, -10], 80),
  (1.200, -12,   4, 0,  -0.38, (0, 4, 0),    [-35, 0, 10], 80, [45, 0, -10], 80),
  (1.433, -12,  -4, 0,  -0.38, (0, -4, 0),   [40, 0, 10], 80, [-35, 0, -10], 80),
 ],
 'turn': [
  (0.000, -14,   0, 0,  -0.35, (0, 0, 0),    [-35, 0, 10], 80, [50, 0, -10], 80),
  (0.100, -8,  -10, 4,  -0.45, (0, 6, 0),    [-30, 0, 12], 55, [48, 0, -25], 55),
  (0.167, -2,  -26, 10, -0.60, (2, 12, -3),  [-25, 0, 15], 35, [50, 0, -50], 30),
  (0.233,  0,  -50, 16, -0.68, (0, 22, -5),  [15, 0, 25], 50, [70, 0, -80], 25),
  (0.300, -2,  -62, 18, -0.68, (-2, 28, -6), [30, 0, 28], 50, [75, 0, -95], 20),
  (0.367, -12, -18, 16, -0.60, (-8, 8, -3),  [-15, 0, 22], 35, [30, 0, -95], 20),
  (0.400, -16,  20, 14, -0.55, (-10, -10, 0),[-45, 0, 22], 30, [-5, 0, -85], 20),
  (0.467, -2,   44, 10, -0.40, (-2, -14, 3), [-20, 0, 20], 50, [-35, 0, -65], 30),
  (0.533, 12,   58, 6,  -0.25, (4, -14, 4),  [45, 0, 15], 70, [-45, 0, -50], 40),
  (0.633, 10,   60, 4,  -0.30, (3, -12, 3),  [45, 0, 15], 70, [-40, 0, -50], 40),
  (0.767, -4,   46, 2,  -0.45, (0, -8, 0),   [20, 0, 15], 50, [-25, 0, -40], 45),
  (0.933, -6,   34, 0,  -0.38, (0, -6, 0),   [10, 0, 18], 40, [-20, 0, -35], 35),
  (1.200, -3,   28, 0,  -0.30, (2, -4, 0),   [12, 0, 20], 30, [-18, 0, -30], 30),
  (1.433, -2,   26, 0,  -0.28, (2, -4, 0),   [10, 0, 22], 28, [-16, 0, -32], 28),
 ]}
K5_WB = [(0.0, 1.0), (0.100, 0.92), (0.167, 0.78), (0.233, 0.58), (0.300, 0.42), (0.367, 0.18), (0.400, 0.10),
         (0.467, 0.06), (0.533, 0.04), (0.633, 0.03), (0.767, 0.02), (0.933, 0.0), (1.5, 0.0)]
K5_SPEED = {'run': [(1, 0.43), (6, 0.34), (12, 0.18), (14, 0.17), (20, 0.2), (28, 0.25), (44, 0.3)],
            'pose': [(1, 0.43), (6, 0.34), (12, 0.18), (14, 0.17), (20, 0.12), (26, 0.06), (32, 0.02), (36, 0.0), (44, 0.0)]}

def k5_keys(turn, style):
    K = []
    for t, rx, rb, rz, py, w, RS, RE, LS, LE in K5_ROWS[style]:
        wb = _lin([(int(round(a * 1000)), b) for a, b in K5_WB], int(round(t * 1000)))
        yaw = rb - turn * wb
        ny = max(-35, min(35, -0.5 * (yaw + w[1])))
        K.append((t, {'Root': [rx, yaw, rz, 0, py, 0], 'Waist': list(w), 'Neck': [-14 if t < 0.45 else -4, ny, 0],
                      'RS': RS, 'RE': [RE], 'LS': LS, 'LE': [LE], 'RW': [-10], 'LW': [-10]}))
    return K

def k5_torso_path(turn, finish, n=K4_N, anchor=(-0.05, -2.35), af=12):
    pos = {1: Vector((0, 0, 0))}
    for f in range(2, n + 1):
        a = turn * _lin(K4_HEAD_W, f - 0.5)
        pos[f] = pos[f - 1] + _dir(a) * _lin(K5_SPEED[finish], f - 0.5)
    off = Vector((anchor[0], anchor[1], 0)) - pos[af]
    return {f: pos[f] + off for f in pos}

def build_kick5(name, turn=0.0, finish='run', style='straight', phase=13.5):
    global FOOT_FWD_FN
    H = lambda f: _dir(turn * _lin(K4_HEAD_W, f))
    def _fwd(side, f):
        if side == 'Right':
            if f <= 4: return H(1)
            if f >= 23: return H(23)
            return None
        if 6 <= f <= 17: return Vector((0, 1, 0))
        if f < 6: return None
        return H(20)
    FOOT_FWD_FN = _fwd
    act = bxanim.make_clip(name, k5_keys(turn, style), base=SOCCER, lag=True)
    n = int(act['bx_len'])
    blend_entry_from_sprint(act, phase, nblend=3)
    RIG.animation_data.action = act
    LT = bpy.data.objects['LowerTorso']
    TP = k5_torso_path(turn, finish, n)
    for _ in range(3):
        for f in range(1, n + 1):
            frame(f)
            w = LT.matrix_world.translation
            e = TP[f] - Vector((w.x, w.y, 0))
            b = pb('LowerTorso'); b.location.x += e.x; b.location.z -= e.y
            b.keyframe_insert('location', frame=f, group='LowerTorso')
    for fc in bxanim._fcurves(act):
        if 'LowerTorso' in fc.data_path and 'location' in fc.data_path:
            for kp in fc.keyframe_points:
                kp.interpolation = 'LINEAR'
    Z = ANKLE_Z
    V = lambda v, z: Vector((v.x, v.y, z))
    right = lambda d: Vector((d.y, -d.x, 0))
    def step(f, side, fwd=0.35, lat=0.42):
        d = H(f); return V(TP[f] + d * fwd + right(d) * (lat if side == 'R' else -lat), Z)
    d1 = H(1)
    RF1 = V(TP[1] + d1 * 0.6 + right(d1) * 0.48, Z)
    LPL = Vector((-0.5, -0.6, Z))
    if finish == 'run':
        R1, L1, L2, R2, L3 = step(23, 'R', 0.45), step(20, 'L', 0.25), step(30, 'L', 0.45), step(37, 'R', 0.45), step(44, 'L', 0.45)
        pins = {'Right': [(1, 4, RF1), (23, 27, R1), (37, 41, R2)],
                'Left': [(6, 17, LPL), (20, 23, L1), (30, 34, L2), (44, n, L3)]}
        land_r = R1
    else:
        R1 = step(24, 'R', 0.65, 0.35)
        L1 = step(21, 'L', 0.2)
        dE = H(n)
        L2 = V(TP[n] - dE * 0.55 - right(dE) * 0.42, Z)          # back foot of the finishing stance
        pins = {'Right': [(1, 4, RF1), (24, n, R1)], 'Left': [(6, 17, LPL), (21, 27, L1), (31, n, L2)]}
        land_r = R1
    pin_feet(act, pins, n)
    d3 = H(3)
    foot_path(act, 'Left', [(1, V(TP[1] - d1 * 1.05 - right(d1) * 0.45, 1.0), 0),
                            (3, V(TP[3] - d3 * 0.4 - right(d3) * 0.46, 0.95), 0),
                            (5, V((TP[5] + LPL) * 0.5 + Vector((0, -0.2, 0)), 0.5), 5), (6, LPL, 0)])
    b9, b10 = H(9), H(10)
    B = Vector((0.38, 0.0, 0))
    deep = 1.15 if turn else 1.0
    lf = 23 if finish == 'run' else 24
    foot_path(act, 'Right', [
        (4, RF1, 0),
        (5, V(TP[5] - H(5) * 0.55 + right(H(5)) * 0.48, 0.45), 15),
        (7, V(TP[7] - H(7) * 1.2 + right(H(7)) * 0.5, 1.2), 10),
        (9, V(B - b9 * (1.75 if turn else 2.15) + right(b9) * 0.4, 2.3 if turn else 2.15), 0),   # heel high, knee folded
        (10, V(B - b10 * (1.75 if turn else 2.05) + right(b10) * 0.35, 1.8 if turn else 1.6), -20),
        (11, Vector((0.47, -2.45, 1.3)), -35),                    # heel up behind the hip, knee folded
        (12, Vector((0.45, -1.7, 0.7)), -55),                     # thigh drives, knee still folded
        (13, Vector((0.42, -0.5, 0.4)), -62),                     # CONTACT: leg ~straight, instep into the lower half of the ball
        (14, Vector((0.32, 0.45, 1.05)), -55),
        (15, Vector((0.18, 0.85, 1.95)), -45),
        (17, Vector((-0.05, 1.05, 2.7)), -30),                     # high finish across the body
        (19, Vector((0.0, 1.25, 2.5)), -20),
        (21, V((Vector((0.15, 1.8, 0)) + land_r) * 0.5, 1.1), -5),
        (lf, land_r, 0),
    ])
    if finish == 'run':                # right leg keeps running after its last contact (no drag)
        dR = H(41)
        foot_path(act, 'Right', [(41, R2, 0), (43, V(R2 - dR * 0.5, 0.55), 15), (n, V(R2 - dR * 0.6, 0.85), 20)])
    FOOT_FWD_FN = None
    act['contact_frame'] = 13
    act['turn'] = turn
    act['entry_sprint_phase'] = phase
    act['tp1'] = list(TP[1][:2])
    act['finish'] = finish
    return act
