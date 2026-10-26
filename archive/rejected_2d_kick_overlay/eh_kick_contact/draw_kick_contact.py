"""EH_KickContact_2D — 14 покадрово нарисованных кадров контактной вспышки удара ногой по мячу.
Каждый кадр рисуется отдельно: свои силуэты мазков, ширина, обрывы и направленность (не трансформация одного PNG).
Ось удара: +X картинки = направление вылета мяча. Точка контакта — CONTACT (левее центра).
Рендер: 4x суперсэмплинг -> 256x256 RGBA на кадр, атлас 4x4 = 1024x1024 (последние 2 ячейки пустые).
Запуск: python3 draw_kick_contact.py  (PIL + numpy)."""
import math, os, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.dirname(os.path.abspath(__file__))
N = 14
S = 256          # итоговый размер кадра
SS = 4           # суперсэмплинг
W = S * SS
CONTACT = (0.34 * W, 0.52 * W)

INK = (22, 8, 48)          # тёмное «чернильное» ядро
INDIGO = (58, 24, 150)
VIOLET = (140, 60, 255)
MAGENTA = (255, 70, 190)
LILAC = (255, 196, 246)    # очень светлый акцент (минимум белого)

def lerp(a, b, t):
    return a + (b - a) * t

def bez(p0, p1, p2, p3, n=48):
    pts = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        x = u**3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t**3 * p3[0]
        y = u**3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t**3 * p3[1]
        pts.append((x, y))
    return pts

def stroke_poly(pts, w0, rng, head=0.35, tail=1.6, rough=0.18, bias=0.0):
    """Мазок кистью: ширина по профилю (тупой «нажим» у начала, острый кончик), рваный край."""
    n = len(pts)
    L, R = [], []
    ph = rng.uniform(0, 6.28)
    for i, (x, y) in enumerate(pts):
        t = i / (n - 1)
        # профиль: быстрый нажим, длинный острый сход в ноль
        prof = (min(1, t / max(head, 1e-3)) ** 0.6) * ((1 - t) ** tail if t > 0 else 0)
        prof = max(prof, 0)
        a = pts[min(i + 1, n - 1)]
        b = pts[max(i - 1, 0)]
        dx, dy = a[0] - b[0], a[1] - b[1]
        d = math.hypot(dx, dy) or 1
        nx, ny = -dy / d, dx / d
        jit = 1 + rough * (math.sin(t * 23 + ph) * 0.6 + rng.uniform(-0.5, 0.5))
        wl = w0 * prof * jit * (1 + bias)
        wr = w0 * prof * (1 + rough * rng.uniform(-0.5, 0.5)) * (1 - bias)
        L.append((x + nx * wl, y + ny * wl))
        R.append((x - nx * wr, y - ny * wr))
    return L + R[::-1]

def brush(d, pts, w, rng, col, dark=True, hi=True, **kw):
    """Три слоя: тёмная подложка (объём), основной цвет, тонкий светлый «надрез»."""
    if dark:
        d.polygon(stroke_poly(pts, w * 1.35, rng, **kw), fill=INK + (235,))
    d.polygon(stroke_poly(pts, w, rng, **kw), fill=col + (255,))
    if hi and w > 6 * SS:
        inner = [(x, y) for (x, y) in pts[: int(len(pts) * 0.8)]]
        if len(inner) > 3:
            d.polygon(stroke_poly(inner, w * 0.28, rng, rough=0.35, tail=2.2), fill=LILAC + (225,))

def shard(d, cx, cy, ang, ln, wd, col, rng):
    """Острый осколок-треугольник с асимметричным кончиком."""
    ca, sa = math.cos(ang), math.sin(ang)
    px, py = -sa, ca
    k = rng.uniform(-0.35, 0.35)
    tip = (cx + ca * ln, cy + sa * ln)
    b1 = (cx + px * wd * (1 + k), cy + py * wd * (1 + k))
    b2 = (cx - px * wd * (1 - k), cy - py * wd * (1 - k))
    mid = (cx + ca * ln * 0.35 + px * wd * rng.uniform(-0.6, 0.6), cy + sa * ln * 0.35 + py * wd * rng.uniform(-0.6, 0.6))
    d.polygon([b1, mid, tip, b2], fill=col + (255,))

def blade(d, cx, cy, a, r0, r1, width, curve, col, rng, cut=None):
    """Широкий серповидный мазок-«лопасть» веера удара: две кривые Безье сходятся в острый кончик,
    у основания — рваный срез. Сначала тёмная подложка, затем цвет, затем светлый надрез вдоль внешней кромки."""
    ca, sa = math.cos(a), math.sin(a)
    px, py = -sa, ca
    def P(r, o):
        return (cx + ca * r + px * o, cy + sa * r + py * o)
    for layer, (col_, wm, off) in enumerate(((INK, 1.25, 0.0), (col, 1.0, 0.0), (LILAC, 0.1, 0.62))):
        w = width * wm
        o1 = curve * (r1 - r0)
        outer = bez(P(r0, w * 0.5 + off * width), P(lerp(r0, r1, 0.35), w * 0.9 + o1 * 0.5 + off * width),
                    P(lerp(r0, r1, 0.75), o1 + w * 0.35), P(r1, o1 * 1.1), 30)
        inner = bez(P(r1, o1 * 1.1), P(lerp(r0, r1, 0.7), o1 * 0.9 - w * 0.2), P(lerp(r0, r1, 0.3), o1 * 0.3 - w * 0.5 + off * width * 0.4),
                    P(r0 + rng.uniform(0, 0.05) * (r1 - r0), -w * 0.5 + off * width * 0.6), 30)
        poly = outer + inner
        if cut is not None and layer < 2:
            # рваный обрыв: выкусываем зубец у основания
            poly = poly[: 30] + [P(lerp(r0, r1, cut), o1 * 0.4)] + poly[30:]
        if layer == 2 and rng.random() < 0.45:
            continue  # светлый надрез не на каждой лопасти: минимум белого
        d.polygon(poly, fill=col_ + ((240,) if layer == 0 else (255,) if layer == 1 else (190,)))

def dark_core(d, cx, cy, r, rng, spikes=9, col=INK):
    pts = []
    for i in range(spikes * 2):
        a = i / (spikes * 2) * 2 * math.pi + rng.uniform(-0.12, 0.12)
        rr = r * (1.0 if i % 2 == 0 else rng.uniform(0.45, 0.7))
        if i % 2 == 0 and math.cos(a) > 0.3:
            rr *= rng.uniform(1.3, 1.8)    # шипы ядра длиннее по направлению удара
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    d.polygon(pts, fill=col + (250,))

# «персонажи» анимации: набор мазков-лучей со своими углами и характером (живут через кадры, но каждый кадр
# перерисовываются заново со своим силуэтом)
MASTER = random.Random(2610)
RAYS = []
for i in range(11):
    fwd = i < 8
    ang = (MASTER.uniform(-1.05, 1.05) if fwd else math.pi + MASTER.uniform(-0.7, 0.7))
    RAYS.append(dict(ang=ang, len=MASTER.uniform(0.55, 1.0) * (1 if fwd else 0.45), bend=MASTER.uniform(-0.35, 0.35),
                     w=MASTER.uniform(0.6, 1.0), col=[VIOLET, MAGENTA, INDIGO][i % 3], delay=MASTER.uniform(0, 1.2), fwd=fwd))

def frame(fi):
    rng = random.Random(fi * 7919 + 13)
    img = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx, cy = CONTACT
    U = W * 0.6  # единица длины

    if fi <= 3:  # ---- ANTICIPATION: тонкие серпы стягиваются к точке контакта
        k = fi / 3
        for j in range(4 + fi):
            a0 = rng.uniform(0, 2 * math.pi)
            r0 = U * lerp(0.95, 0.35, k) * rng.uniform(0.8, 1.1)
            sweep = rng.uniform(0.6, 1.1) * (1 if j % 2 else -1)
            p0 = (cx + math.cos(a0) * r0, cy + math.sin(a0) * r0)
            p3 = (cx + math.cos(a0 + sweep) * r0 * 0.35, cy + math.sin(a0 + sweep) * r0 * 0.35)
            m1 = (cx + math.cos(a0 + sweep * 0.4) * r0 * 0.95, cy + math.sin(a0 + sweep * 0.4) * r0 * 0.95)
            m2 = (cx + math.cos(a0 + sweep * 0.8) * r0 * 0.6, cy + math.sin(a0 + sweep * 0.8) * r0 * 0.6)
            brush(d, bez(p0, m1, m2, p3), SS * lerp(2.5, 5.5, k) * rng.uniform(0.7, 1.2), rng,
                  VIOLET if j % 2 else MAGENTA, hi=False, head=0.15, tail=1.2)
        dark_core(d, cx, cy, U * lerp(0.03, 0.09, k), rng, spikes=6)
        for j in range(2 + fi):
            shard(d, cx + rng.uniform(-1, 1) * U * 0.25, cy + rng.uniform(-1, 1) * U * 0.25, rng.uniform(0, 6.28), U * 0.06, SS * 2, MAGENTA, rng)

    elif fi <= 7:  # ---- CONTACT: яростный рваный взрыв, тёмное ядро, лучи-мазки вперёд, осколки
        k = (fi - 4) / 3          # 0..1
        peak = 1 - abs(fi - 5) / 2.5
        # тёмный промежуток (отрицательное пространство) — клин позади ядра
        core_r = U * lerp(0.16, 0.22, peak)
        for ray in RAYS:
            grow = min(1, max(0, (fi - 3.6 - ray["delay"] * 0.5) / 1.6))
            if grow <= 0:
                continue
            ln = U * ray["len"] * lerp(0.55, 1.05, grow) * (1.05 if ray["fwd"] else 0.8)
            a = ray["ang"] + rng.uniform(-0.08, 0.08)
            bend = ray["bend"] * (0.6 + 0.6 * k)
            p0 = (cx + math.cos(a) * core_r * 0.6, cy + math.sin(a) * core_r * 0.6)
            p3 = (cx + math.cos(a + bend) * ln, cy + math.sin(a + bend) * ln)
            m1 = (cx + math.cos(a - bend * 0.3) * ln * 0.4, cy + math.sin(a - bend * 0.3) * ln * 0.4)
            m2 = (cx + math.cos(a + bend * 0.7) * ln * 0.75, cy + math.sin(a + bend * 0.7) * ln * 0.75)
            pts = bez(p0, m1, m2, p3)
            # обрыв мазка: на поздних кадрах кусок из середины вырван
            if fi >= 6 and rng.random() < 0.5:
                cut = rng.randint(14, 26)
                brush(d, pts[:cut], SS * 14 * ray["w"] * lerp(1.1, 0.8, k), rng, ray["col"], head=0.12, tail=0.9)
                brush(d, pts[cut + 5:], SS * 9 * ray["w"], rng, ray["col"], head=0.05, tail=1.8)
            else:
                brush(d, pts, SS * 15 * ray["w"] * lerp(1.15, 0.85, k), rng, ray["col"], head=0.12, tail=1.4, bias=rng.uniform(-0.3, 0.3))
        # угловатые «пластины» вокруг ядра — силуэт меняется каждый кадр
        for j in range(5 + fi):
            a = rng.uniform(-1.3, 1.3) if rng.random() < 0.75 else rng.uniform(1.8, 4.4)
            r = core_r * rng.uniform(1.2, 2.6)
            shard(d, cx + math.cos(a) * r, cy + math.sin(a) * r, a + rng.uniform(-0.3, 0.3), U * rng.uniform(0.08, 0.22) * (1 + peak),
                  SS * rng.uniform(3, 7), [MAGENTA, VIOLET, LILAC if fi == 5 and j % 4 == 0 else MAGENTA][j % 3], rng)
        # веер из 3 широких серповидных лопастей по направлению удара (у каждого кадра свои углы/длина/изгиб)
        for bi, (ba, bc) in enumerate(((-0.55, MAGENTA), (0.06, VIOLET), (0.6, MAGENTA))):
            g = min(1, max(0, (fi - 3.5 - bi * 0.35) / 1.5))
            if g <= 0:
                continue
            blade(d, cx, cy, ba + rng.uniform(-0.12, 0.12) + 0.08 * (fi - 5), core_r * 0.7,
                  U * lerp(0.5, 0.95, g) * rng.uniform(0.85, 1.0), SS * lerp(30, 20, k) * (1.2 if bi == 1 else 1),
                  rng.uniform(-0.28, 0.28), bc, rng, cut=(rng.uniform(0.3, 0.6) if fi >= 6 else None))
        dark_core(d, cx, cy, core_r, rng, spikes=8 + fi)
        # кольцевой надрез вокруг ядра (не круг — разорванная дуга)
        a0 = rng.uniform(0, 6.28)
        arc = [(cx + math.cos(a0 + t * 4.2) * core_r * 1.25, cy + math.sin(a0 + t * 4.2) * core_r * 1.25) for t in np.linspace(0, 1, 40)]
        brush(d, arc, SS * lerp(5, 3, k), rng, MAGENTA, dark=False, hi=False, head=0.05, tail=1.5)
        if fi in (4, 5):  # минимальный светлый пик — маленький, внутри ядра, со смещением вперёд
            r2 = core_r * (0.35 if fi == 5 else 0.22)
            dark_core(d, cx + core_r * 0.25, cy, r2, rng, spikes=7, col=LILAC)
            dark_core(d, cx + core_r * 0.2, cy, r2 * 0.5, rng, spikes=5, col=MAGENTA)

    elif fi <= 10:  # ---- RUPTURE / LAUNCH: мазки вытягиваются вперёд и рвутся, серпы раскрываются по вылету
        k = (fi - 8) / 2
        shift = U * lerp(0.08, 0.32, k)  # всё уносит по вектору вылета
        for i, ray in enumerate(RAYS):
            if not ray["fwd"] and fi >= 9:
                continue
            a = ray["ang"] * lerp(0.75, 0.5, k) + rng.uniform(-0.1, 0.1)   # конус сужается к направлению удара
            r0 = U * lerp(0.25, 0.5, k) * ray["len"]
            ln = U * ray["len"] * lerp(0.45, 0.3, k)
            sx, sy = cx + shift + math.cos(a) * r0, cy + math.sin(a) * r0
            p3 = (sx + math.cos(a) * ln, sy + math.sin(a) * ln)
            m1 = (sx + math.cos(a + ray["bend"]) * ln * 0.3, sy + math.sin(a + ray["bend"]) * ln * 0.3)
            m2 = (sx + math.cos(a - ray["bend"]) * ln * 0.7, sy + math.sin(a - ray["bend"]) * ln * 0.7)
            brush(d, bez((sx, sy), m1, m2, p3), SS * 10 * ray["w"] * lerp(0.9, 0.55, k), rng, ray["col"], head=0.3, tail=2.0)
        # раскрывающиеся серпы (crescent) по направлению вылета — 2 штуки, асимметрично
        for j, sgn in enumerate((1, -1)):
            rr = U * lerp(0.28, 0.5, k) * (1 if j == 0 else 0.8)
            ccx = cx + shift * 0.6
            a_s, a_e = sgn * lerp(0.25, 0.15, k), sgn * lerp(1.5, 1.2, k)
            arc = [(ccx + math.cos(lerp(a_s, a_e, t)) * rr, cy + math.sin(lerp(a_s, a_e, t)) * rr) for t in np.linspace(0, 1, 36)]
            brush(d, arc, SS * lerp(9, 5, k), rng, MAGENTA if j == 0 else VIOLET, head=0.08, tail=1.6)
        # лопасти веера вытягиваются вперёд и отрываются от центра
        for bi, (ba, bc) in enumerate(((-0.4, MAGENTA), (0.0, VIOLET), (0.42, INDIGO))):
            if fi == 10 and bi == 2:
                continue
            r0 = U * lerp(0.2, 0.55, k) + shift * 0.5
            blade(d, cx, cy, ba * lerp(0.8, 0.5, k) + rng.uniform(-0.1, 0.1), r0, r0 + U * lerp(0.75, 0.45, k),
                  SS * lerp(18, 9, k), rng.uniform(-0.3, 0.3), bc, rng, cut=rng.uniform(0.35, 0.6))
        # ядро сжимается и уходит
        dark_core(d, cx + shift * 0.5, cy, U * lerp(0.1, 0.04, k), rng, spikes=7)
        for j in range(9 - fi // 2):
            a = rng.uniform(-0.9, 0.9)
            r = U * rng.uniform(0.3, 0.85)
            shard(d, cx + shift + math.cos(a) * r, cy + math.sin(a) * r, a, U * rng.uniform(0.05, 0.12), SS * rng.uniform(2, 4),
                  [VIOLET, MAGENTA, INDIGO][j % 3], rng)

    else:  # ---- FADE: обрывки и тонкие нити тают
        k = (fi - 11) / 2
        shift = U * lerp(0.4, 0.55, k)
        for j in range(int(lerp(7, 3, k))):
            a = rng.uniform(-0.8, 0.8)
            r = U * rng.uniform(0.35, 0.9)
            sx, sy = cx + shift * 0.6 + math.cos(a) * r * 0.6, cy + math.sin(a) * r * 0.6
            ln = U * rng.uniform(0.08, 0.2) * (1 - 0.5 * k)
            pts = bez((sx, sy), (sx + ln * 0.3, sy + rng.uniform(-1, 1) * ln * 0.3), (sx + ln * 0.7, sy + rng.uniform(-1, 1) * ln * 0.3),
                      (sx + math.cos(a) * ln, sy + math.sin(a) * ln))
            brush(d, pts, SS * lerp(5, 2.5, k), rng, [VIOLET, MAGENTA, INDIGO][j % 3], dark=(j % 2 == 0), hi=False, head=0.3, tail=1.8)
        for j in range(int(lerp(5, 2, k))):
            a = rng.uniform(-0.7, 0.7)
            r = U * rng.uniform(0.5, 0.95)
            shard(d, cx + math.cos(a) * r, cy + math.sin(a) * r, a, U * rng.uniform(0.03, 0.07), SS * 1.6, MAGENTA, rng)

    img = img.resize((S, S), Image.LANCZOS)
    img = finish(img, fi)
    if 11 <= fi:
        a = np.array(img)
        a[..., 3] = (a[..., 3] * (1 - 0.3 * (fi - 10))).clip(0, 255).astype(np.uint8)
        img = Image.fromarray(a)
    return img

def finish(img, fi):
    """Рисованная фактура: сухая кисть (штрихи вдоль оси удара в альфе), градиент цвета от ядра к кончикам,
    мягкое затухание к краям кадра (спрайт никогда не обрезается жёстко)."""
    a = np.asarray(img).astype(np.float32) / 255.0
    h, w = a.shape[:2]
    rs = np.random.RandomState(100 + fi)
    streak = rs.rand(h, w // 8 + 1)
    streak = np.repeat(streak, 8, axis=1)[:, :w]
    streak = np.asarray(Image.fromarray((streak * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2))).astype(np.float32) / 255
    a[..., 3] *= 0.82 + 0.18 * streak
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    cx, cy = CONTACT[0] / SS, CONTACT[1] / SS
    dist = np.clip(np.hypot(xx - cx, yy - cy) / (0.6 * w), 0, 1)[..., None]
    rgb = a[..., :3]
    sat = (rgb.max(-1) - rgb.min(-1))[..., None]
    grad = np.where(dist < 0.5, np.array(MAGENTA) / 255 * (1 - dist * 2)[..., :1] + np.array(VIOLET) / 255 * (dist * 2),
                    np.array(VIOLET) / 255 * (2 - dist * 2) + np.array(INDIGO) / 255 * (dist * 2 - 1))
    a[..., :3] = rgb * (1 - 0.3 * sat) + grad * 0.3 * sat
    m = 0.07
    edge = np.minimum.reduce([xx / (m * w), (w - 1 - xx) / (m * w), yy / (m * h), (h - 1 - yy) / (m * h)])
    a[..., 3] *= np.clip(edge, 0, 1)
    return Image.fromarray((a.clip(0, 1) * 255).astype(np.uint8), "RGBA")

def main():
    fdir = os.path.join(OUT, "frames")
    os.makedirs(fdir, exist_ok=True)
    frames = []
    for fi in range(N):
        im = frame(fi)
        im.save(os.path.join(fdir, f"EH_KickContact_2D_{fi + 1:02d}.png"))
        frames.append(im)
    atlas = Image.new("RGBA", (S * 4, S * 4), (0, 0, 0, 0))
    for i, im in enumerate(frames):
        atlas.paste(im, ((i % 4) * S, (i // 4) * S))
    atlas.save(os.path.join(OUT, "EH_KickContact_2D_atlas_4x4.png"))
    # контактный лист на тёмном и светлом фоне
    sheet = Image.new("RGB", (S * 7, S * 4), (0, 0, 0))
    for i, im in enumerate(frames):
        for row, bg in ((0, (18, 16, 30)), (2, (96, 140, 90))):
            tile = Image.new("RGB", (S, S), bg)
            tile.paste(im, (0, 0), im)
            sheet.paste(tile, ((i % 7) * S, (row + i // 7) * S))
    sheet.save(os.path.join(OUT, "EH_KickContact_2D_contact_sheet.png"))
    print("ok", N, "frames")

if __name__ == "__main__":
    main()
