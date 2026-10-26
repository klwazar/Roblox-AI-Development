"""EH_KickContact_HERO_F05 — ОДИН ключевой кадр «стопа касается мяча» (Art Pass 2).
Метод: симуляция сухой кисти — каждый мазок это пучок из десятков отдельных «волосков» (тонких полилиний),
у каждого свой запас краски, обрыв, дрожание и длина хвоста; поэтому кромки рваные/волосовидные, есть пропуски.
НЕ используются полигоны-лопасти/осколки/звёздное ядро из Art Pass 1 (draw_kick_contact.py).
Холст: 512×512 игровых пикселей вокруг точки контакта (масштаб 3/4-кадра Roblox 1730×619: мяч Ø≈100 px), рендер ×4.
Ось удара: вектор вылета на экране ≈ (1, −0.25). Точка контакта — CONTACT; центр мяча — BALL (только для композиции,
сам мяч не рисуется: вокруг него оставлено отрицательное пространство)."""
import math, os, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.dirname(os.path.abspath(__file__))
S, SS = 512, 4
W = S * SS
CONTACT = np.array([150.0, 290.0]) * SS     # стык носка и мяча
BALL = np.array([200.0, 285.0]) * SS        # центр мяча (r = 50 px)
BALL_R = 50 * SS
LAUNCH = np.array([1.0, -0.25]); LAUNCH /= np.linalg.norm(LAUNCH)
NORM = np.array([-LAUNCH[1], LAUNCH[0]])     # «вниз-вперёд» относительно вылета

INK = np.array([16, 6, 40]); NAVY = np.array([40, 30, 140]); VIOLET = np.array([150, 60, 255])
MAGENTA = np.array([255, 60, 200]); HOT = np.array([255, 205, 250])

def bez(pts, n=160):
    p = np.array(pts, float)
    t = np.linspace(0, 1, n)[:, None]
    if len(p) == 4:
        return (1 - t) ** 3 * p[0] + 3 * (1 - t) ** 2 * t * p[1] + 3 * (1 - t) * t * t * p[2] + t ** 3 * p[3]
    return (1 - t) ** 2 * p[0] + 2 * (1 - t) * t * p[1] + t * t * p[2]

class Layer:
    def __init__(self):
        self.img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

def dry_brush(layer, path, width, rng, cols, bristles=70, ink=1.0, dry=0.55, jitter=0.25, taper=(0.08, 1.6), hair=2.0,
              alpha=235, skip=0.0):
    """Сухая кисть: пучок волосков поперёк ширины. cols(u, off) -> RGB (u — по длине, off — поперёк -1..1).
    dry — насколько быстро кончается краска (рваный хвост), skip — вероятность пропуска (царапина/разрыв)."""
    path = np.asarray(path)
    n = len(path)
    tang = np.gradient(path, axis=0)
    tang /= np.linalg.norm(tang, axis=1, keepdims=True) + 1e-9
    nrm = np.stack([-tang[:, 1], tang[:, 0]], 1)
    t = np.linspace(0, 1, n)
    prof = np.minimum(1, t / max(taper[0], 1e-3)) ** 0.5 * (1 - t) ** taper[1] * 1.6
    prof = np.clip(prof, 0, 1)
    for b in range(bristles):
        off = rng.uniform(-1, 1)
        # волоски у кромки короче и суше → волосовидный край
        edge = abs(off)
        life = ink * (1 - dry * edge ** 1.5) * rng.uniform(0.55, 1.05)
        start = rng.uniform(0, 0.08 + 0.15 * edge)
        ph, fr = rng.uniform(0, 6.28), rng.uniform(3, 9)
        th = hair * SS * rng.uniform(0.6, 1.4) * (1.3 - 0.6 * edge)
        seg = []
        for i in range(n):
            u = t[i]
            if u < start or u > life:
                if len(seg) > 1:
                    _flush(layer, seg, th, cols, alpha, edge, off)
                seg = []
                continue
            if skip and rng.random() < skip:
                if len(seg) > 1:
                    _flush(layer, seg, th, cols, alpha, edge, off)
                seg = []
                continue
            w = width * prof[i]
            o = off * w + math.sin(u * fr + ph) * jitter * w * 0.3 + rng.uniform(-1, 1) * jitter * SS
            p = path[i] + nrm[i] * o
            seg.append((p[0], p[1], u))
        if len(seg) > 1:
            _flush(layer, seg, th, cols, alpha, edge, off)

def _flush(layer, seg, th, cols, alpha, edge, off):
    # рисуем отрезками, чтобы цвет/прозрачность менялись по длине
    for k in range(len(seg) - 1):
        x0, y0, u0 = seg[k]
        x1, y1, _ = seg[k + 1]
        c = cols(u0, off)
        a = int(alpha * (1 - 0.55 * edge) * (1 - 0.6 * u0 ** 2))
        layer.d.line([(x0, y0), (x1, y1)], fill=(int(c[0]), int(c[1]), int(c[2]), max(0, min(255, a))), width=max(1, int(th)))

def mix(a, b, k):
    return a + (b - a) * np.clip(k, 0, 1)

def splatter(layer, center, rng, n, spread, col, size=(1, 4), bias=None):
    for _ in range(n):
        d = rng.gauss(0, 1) * spread, rng.gauss(0, 1) * spread * 0.6
        v = np.array(d)
        if bias is not None:
            v = v + bias * abs(rng.gauss(0, 1)) * spread
        p = center + v
        r = rng.uniform(*size) * SS
        if rng.random() < 0.5:  # вытянутая капля по направлению
            q = p + bias * r * rng.uniform(2, 5) if bias is not None else p
            layer.d.line([tuple(p), tuple(q)], fill=tuple(int(x) for x in col) + (230,), width=int(max(1, r * 0.7)))
        else:
            layer.d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=tuple(int(x) for x in col) + (230,))

def P(u, v):
    """Точка в «осях удара»: u — вдоль вылета, v — поперёк (вниз-вперёд), от точки контакта, в игровых px."""
    return CONTACT + (LAUNCH * u + NORM * v) * SS

def paint():
    rng = random.Random(527)
    ink = Layer()      # тёмная чернильная подложка (объём и контраст)
    col = Layer()      # цветные мазки
    hot = Layer()      # горячий акцент только в точке касания

    # 1) ГЛАВНЫЙ ХЛЁСТ: из-под стопы, обнимает нижнюю кромку мяча и уходит вперёд по вылету, тонкий хвост
    main = bez([P(-12, 14), P(30, 80), P(170, 92), P(330, 8)])  # рождается в точке касания
    dry_brush(ink, main + np.array([0, 3 * SS]), 30 * SS, rng, lambda u, o: INK, bristles=60, dry=0.6, alpha=210, hair=2.6, taper=(0.3, 1.5))
    dry_brush(col, main, 26 * SS, rng, lambda u, o: mix(mix(HOT, MAGENTA, u * 3 + abs(o) * 0.8), VIOLET, (u - 0.35) * 1.6),
              bristles=90, dry=0.5, hair=2.0, skip=0.004, taper=(0.3, 1.5))

    # 2) ВТОРОЙ мазок: короче, над мячом, рваный, с разрывом посередине (пропуск)
    sec = bez([P(-20, -35), P(60, -95), P(170, -90), P(290, -45)])
    dry_brush(ink, sec + np.array([0, -2 * SS]), 16 * SS, rng, lambda u, o: INK, bristles=40, dry=0.7, alpha=200, skip=0.01)
    dry_brush(col, sec, 13 * SS, rng, lambda u, o: mix(MAGENTA, VIOLET, u * 1.4 + abs(o) * 0.4), bristles=55, dry=0.65,
              hair=1.7, skip=0.012, taper=(0.15, 1.3))

    # 2б) чёрные чернильные хлысты вдоль мазков (как в концепте: тёмные волосяные линии сквозь цвет)
    for path, dv in ((main, 10), (sec, -8)):
        p2 = path + NORM * dv * SS
        dry_brush(ink, p2[20:], 3.5 * SS, rng, lambda u, o: INK, bristles=6, dry=0.35, hair=1.3, taper=(0.1, 1.2), alpha=240,
                  skip=0.02)
    # 3) импульс скорости: несколько волосяных линий по вылету (впереди мяча, не по нему)
    for i in range(7):
        v = rng.uniform(-70, 75)
        if abs(v) < 52:
            v = math.copysign(52 + abs(v) * 0.4, v if v != 0 else 1)
        u0 = rng.uniform(40, 110)
        ln = rng.uniform(90, 200)
        line = bez([P(u0, v), P(u0 + ln * 0.5, v + rng.uniform(-6, 6)), P(u0 + ln, v + rng.uniform(-10, 4))], 60)
        dry_brush(col, line, rng.uniform(2.5, 5) * SS, rng, lambda u, o: mix(VIOLET, NAVY, u) if i % 2 else mix(MAGENTA, VIOLET, u),
                  bristles=8, dry=0.3, hair=1.2, taper=(0.05, 2.0), alpha=220)

    # 4) чернильные царапины и брызги у точки касания и за ней (умеренно)
    for i in range(5):
        a0 = rng.uniform(-2.6, -0.4) if i % 2 else rng.uniform(0.6, 2.2)
        p0 = P(rng.uniform(-30, 10), rng.uniform(-25, 25))
        p1 = p0 + np.array([math.cos(a0), math.sin(a0)]) * rng.uniform(40, 90) * SS
        dry_brush(ink, bez([p0, (p0 + p1) / 2 + np.array([rng.uniform(-10, 10), rng.uniform(-10, 10)]) * SS, p1], 40),
                  rng.uniform(4, 8) * SS, rng, lambda u, o: INK, bristles=10, dry=0.4, hair=1.6, alpha=230)
    splatter(ink, P(-10, 0), rng, 40, 28 * SS, INK, size=(0.8, 3.2), bias=-LAUNCH)
    splatter(col, P(40, 20), rng, 26, 30 * SS, MAGENTA, size=(0.6, 2.2), bias=LAUNCH)

    # 5) КОМПАКТНАЯ вспышка в точке касания: короткие горячие волоски веером (радиус ≈ 30 px), без звезды и круга
    for k in range(26):
        a = rng.uniform(-1.9, 1.9) + (math.pi if k % 5 == 0 else 0)
        ln = rng.uniform(16, 44) * (1.4 if abs(a) < 0.6 else 1.0)
        d = np.array([math.cos(a) * LAUNCH[0] - math.sin(a) * LAUNCH[1], math.sin(a) * LAUNCH[0] + math.cos(a) * LAUNCH[1]])
        p0 = CONTACT + d * rng.uniform(0, 5) * SS
        p1 = p0 + d * ln * SS
        dry_brush(hot, bez([p0, (p0 + p1) / 2, p1], 24), rng.uniform(2, 4.5) * SS, rng,
                  lambda u, o: mix(HOT, MAGENTA, u * 1.3), bristles=6, dry=0.3, hair=1.4, taper=(0.02, 1.4), alpha=250)
    # маленькое горячее ядро-свечение прямо в точке касания (≈18 px), не круг-заливка: мягкое пятно под волосками
    r = 16 * SS
    hot.d.ellipse([CONTACT[0] - r, CONTACT[1] - r * 0.8, CONTACT[0] + r, CONTACT[1] + r * 0.8], fill=(255, 150, 235, 150))
    # тонкий белый «надлом» — острый акцент
    crack = bez([P(-6, -16), P(6, -4), P(-2, 8), P(14, 22)], 30)
    hot.d.line([tuple(p) for p in crack], fill=(255, 245, 255, 255), width=int(1.6 * SS))

    # 6) пара лепестков — второстепенно
    for c, ang, sc in ((P(250, -70), -0.5, 1.0), (P(-40, -60), 0.9, 0.7)):
        pts = []
        for i in range(24):
            tt = i / 23 * 2 * math.pi
            r = (9 * sc) * SS * (0.55 + 0.45 * math.cos(tt)) 
            x, y = math.cos(tt) * r * 1.6, math.sin(tt) * r * 0.75
            pts.append((c[0] + x * math.cos(ang) - y * math.sin(ang), c[1] + x * math.sin(ang) + y * math.cos(ang)))
        col.d.polygon(pts, fill=(255, 110, 200, 235))

    # сборка: чернила → цвет → горячее; свечение = размытие цветного и горячего слоёв (аддитивно в альфе)
    base = Image.alpha_composite(Image.alpha_composite(ink.img, col.img), hot.img)
    glow_src = Image.alpha_composite(col.img, hot.img)
    g = glow_src.filter(ImageFilter.GaussianBlur(9 * SS))
    ga = np.asarray(g).astype(np.float32)
    ga[..., 3] *= 0.55
    glow = Image.fromarray(ga.clip(0, 255).astype(np.uint8))
    out = Image.alpha_composite(glow, base)
    return out.resize((S, S), Image.LANCZOS)

def main():
    img = paint()
    img.save(os.path.join(OUT, "EH_KickContact_HERO_F05.png"))
    # проверочный фон: тёмный и травяной
    sheet = Image.new("RGB", (S * 2, S), (0, 0, 0))
    for i, bg in enumerate(((14, 12, 28), (70, 120, 70))):
        t = Image.new("RGB", (S, S), bg)
        t.paste(img, (0, 0), img)
        sheet.paste(t, (i * S, 0))
    sheet.save(os.path.join(OUT, "EH_KickContact_HERO_F05_on_bg.png"))
    print("ok")

if __name__ == "__main__":
    main()
