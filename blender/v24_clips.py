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
