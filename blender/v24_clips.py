# v24 clips for Thorn Comet / Event Horizon (prototype milestone 1)
# Authored with bxanim.make_clip (Roblox joint convention, degrees),
# then feet are pinned to the ground with analytic 2-bone IK (no foot sliding).
# Run inside AuraAnims_v24.blend:  exec(open(r"...\xfer\v24_clips.py").read())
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

# neutral soccer stance (Roblox convention: +rx hip = leg forward, -knee = flex,
# Root = [rx, ry, rz, px, py, pz]; -rx = lean forward; +ry = turn left; -pz = forward)
SOCCER = {
    'Root': [-4, 0, 0, 0, -0.2, 0], 'Waist': [0, 0, 0], 'Neck': [-6, 0, 0],
    'RS': [5, 0, 10], 'RE': [15], 'RW': [0], 'LS': [5, 0, -10], 'LE': [15], 'LW': [0],
    'RH': [6, 0, 2], 'RK': [-12], 'RA': [0], 'LH': [-4, 0, -2], 'LK': [-12], 'LA': [0],
}


# ---------------------------------------------------------------- helpers
def pb(name):
    return RIG.pose.bones[name]


def frame(f):
    SC.frame_set(f)
    bpy.context.view_layer.update()


def ankle(side):
    return RIG.matrix_world @ pb(side + 'Foot').head


def solve_leg(side, target, foot_fwd=None):
    """2-bone IK in armature space; sets quaternions of thigh, shin and foot."""
    th, sh, ft = pb(side + 'UpperLeg'), pb(side + 'LowerLeg'), pb(side + 'Foot')
    bpy.context.view_layer.update()
    P = th.parent.matrix.to_3x3().normalized()        # LowerTorso orientation
    hip = th.head.copy()
    d = target - hip
    L = max(0.2, min(d.length, THIGH + SHIN - 1e-3))
    dn = d.normalized()
    pole = -(P.col[2].normalized())                    # character forward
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
    """pins: {side: [(f0, f1, target|None)]}; None = position at f0.
    Between pins the foot travels on an arc (lift 0.35) from previous pin to next."""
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
    # sample all frames first (positions) then key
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
    tip = RIG.matrix_world @ foot.matrix @ Vector((0, 0.0, -0.45))  # front of the foot (instep/toe)
    hrp = RIG.matrix_world @ pb('HumanoidRootPart').head
    return tip, tip - hrp


# ---------------------------------------------------------------- V_Turn_Strike
def build_turn_strike():
    K = [
        (0.00, {'Root': [-10, 0, 0, 0, -0.35, 0], 'LH': [15], 'LK': [-25], 'RH': [-20], 'RK': [-40],
                'RS': [20, 0, 15], 'LS': [20, 0, -15], 'RE': [40], 'LE': [40], 'Neck': [-10, 0, 0]}),
        # load: plant left, sink, pelvis opens right, kicking leg cocked back
        (0.13, {'Root': [5, -25, 8, 0, -0.55, 0.1], 'Waist': [0, 15, 0], 'LH': [25, 0, -5], 'LK': [-45],
                'RH': [-55, 0, 5], 'RK': [-105], 'RA': [-30],
                'LS': [40, 0, -75], 'LE': [20], 'RS': [-30, 0, 35], 'RE': [30], 'Neck': [-15, 0, 0]}),
        # whip start: hips drive toward target, shin lags behind
        (0.23, {'Root': [-5, 15, 6, 0, -0.55, 0], 'Waist': [-4, -10, 0], 'RH': [-10, 0, 0], 'RK': [-120],
                'RA': [-40], 'LS': [30, 0, -80], 'RS': [20, 0, 45], 'Neck': [-20, 0, 0]}),
        # CONTACT (f10): leg snaps straight, toes pointed, head over the ball
        (0.30, {'Root': [-12, 10, 6, 0, -0.5, -0.15], 'Waist': [-8, -5, 0], 'RH': [40, 0, -5], 'RK': [-25],
                'RA': [-45], 'LH': [30, 0, -5], 'LK': [-40], 'LS': [45, 0, -85], 'LE': [15],
                'RS': [-20, 0, 40], 'RE': [20], 'Neck': [-25, 0, 0]}),
        # follow-through
        (0.40, {'Root': [-2, 15, 4, 0, -0.35, -0.4], 'RH': [85, 0, -10], 'RK': [-10], 'RA': [-30],
                'LH': [10, 0, -3], 'LK': [-20], 'LS': [10, 0, -60], 'RS': [40, 0, 30], 'Neck': [-10, 0, 0]}),
        (0.53, {'Root': [8, 18, 0, 0, -0.2, -0.6], 'Waist': [5, 5, 0], 'RH': [95, 0, -15], 'RK': [-25],
                'LH': [0, 0, -2], 'LK': [-10], 'LS': [-10, 0, -45], 'RS': [50, 0, 20], 'Neck': [0, 0, 0]}),
        # kicking foot lands forward, weight transfer
        (0.70, {'Root': [-5, 10, 0, 0, -0.45, -1.0], 'Waist': [0, 0, 0], 'RH': [35, 0, 0], 'RK': [-30],
                'RA': [0], 'LH': [-25, 0, -2], 'LK': [-35], 'LS': [10, 0, -25], 'RS': [10, 0, 25]}),
        (0.87, {'Root': [-2, 5, 0, 0, -0.3, -1.1], 'RH': [15], 'RK': [-20], 'LH': [-10], 'LK': [-20],
                'LS': [5, 0, -12], 'RS': [5, 0, 12]}),
        (1.00, {'Root': [-4, 0, 0, 0, -0.22, -1.1], 'RH': [6, 0, 2], 'RK': [-12], 'LH': [-4, 0, -2],
                'LK': [-12], 'LS': [5, 0, -10], 'RS': [5, 0, 10], 'RE': [15], 'LE': [15], 'Neck': [-6, 0, 0]}),
    ]
    act = bxanim.make_clip('V_Turn_Strike', K, base=SOCCER)
    n = int(act['bx_len'])
    # left plant from load to the landing of the kicking foot, then a short step to stance;
    # right foot pinned after it lands.
    pin_feet(act, {
        'Left': [(4, 21, None), (27, n, None)],
        'Right': [(21, n, None)],
    }, n)
    return act


# ---------------------------------------------------------------- V_Run_Stop
def build_run_stop():
    # two braking steps out of the sprint; ends on the first pose of V_Turn_Strike
    K = [
        (0.00, {'Root': [-18, 0, 0, 0, -0.35, 0], 'RH': [45], 'RK': [-30], 'LH': [-35], 'LK': [-70],
                'RS': [-35, 0, 10], 'RE': [80], 'LS': [50, 0, -10], 'LE': [80], 'Neck': [5, 0, 0]}),
        # brake 1: right heel strikes ahead, torso pitches back
        (0.10, {'Root': [4, 0, 0, 0, -0.42, -0.35], 'RH': [35], 'RK': [-15], 'RA': [15], 'LH': [-25], 'LK': [-60],
                'RS': [10, 0, 20], 'LS': [30, 0, -25], 'Neck': [-5, 0, 0]}),
        # brake 2: left foot plants beside the ball, deep absorb
        (0.25, {'Root': [8, 0, 2, 0, -0.5, -0.75], 'RH': [-10], 'RK': [-35], 'RA': [0], 'LH': [25], 'LK': [-30],
                'LA': [10], 'RS': [20, 0, 25], 'LS': [25, 0, -30], 'Neck': [-10, 0, 0]}),
        (0.40, {'Root': [-10, 0, 0, 0, -0.35, -0.85], 'LH': [15], 'LK': [-25], 'LA': [0], 'RH': [-20], 'RK': [-40],
                'RS': [20, 0, 15], 'LS': [20, 0, -15], 'RE': [40], 'LE': [40], 'Neck': [-10, 0, 0]}),
    ]
    act = bxanim.make_clip('V_Run_Stop', K, base=SOCCER, lag=False)
    n = int(act['bx_len'])
    pin_feet(act, {'Right': [(4, 9, None)], 'Left': [(8, n, None)]}, n)
    return act


if __name__ == "__main__" or True:
    a1 = build_turn_strike()
    a2 = build_run_stop()
    print('V_Turn_Strike', a1['bx_len'], 'V_Run_Stop', a2['bx_len'])
