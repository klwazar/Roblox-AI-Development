"""Наложение внешнего RGBA-кадра (EH_KickContact_HERO_ext_src.png) на настоящий стоп-кадр Roblox Play (3/4, касание).
Ядро вспышки рисунка (383,720) ставится в точку касания носка и мяча (858,350) кадра 1730×619.
Ось луча в рисунке (ядро → завиток) ≈ −16°, вектор вылета мяча на экране ≈ −14° → поворот не нужен.
Варианты масштаба; «мяч поверх» повторяет то, как это работает в игре (копия мяча поверх рисунка)."""
import sys, os
import numpy as np
from PIL import Image, ImageDraw, ImageFont
OUT = os.path.dirname(os.path.abspath(__file__))
clean = Image.open(sys.argv[1]).convert("RGBA")
before = Image.open(sys.argv[2]).convert("RGB")
src = Image.open(os.path.join(OUT, "EH_KickContact_HERO_ext_src.png")).convert("RGBA")
CORE = np.array([383, 720]); CONTACT = np.array([858, 350]); BALL = (908, 345); BR = 52
F = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 20)
mask = Image.new("L", clean.size, 0)
ImageDraw.Draw(mask).ellipse([BALL[0] - BR, BALL[1] - BR, BALL[0] + BR, BALL[1] + BR], fill=255)
ball_only = Image.new("RGBA", clean.size, (0, 0, 0, 0)); ball_only.paste(clean, (0, 0), mask)
tiles = []
for s in (0.22, 0.30, 0.38):
    fx = src.resize((int(src.width * s), int(src.height * s)), Image.LANCZOS)
    off = tuple((CONTACT - CORE * s).astype(int))
    for ball_on_top in (False, True):
        im = clean.copy()
        im.alpha_composite(fx, off)
        if ball_on_top:
            im.alpha_composite(ball_only)
        name = f"ext_overlay_s{int(s*100):02d}{'_ball' if ball_on_top else ''}"
        im.convert("RGB").save(os.path.join(OUT, name + "_full.png"))
        c = im.convert("RGB").crop((560, 40, 1300, 560))
        c.save(os.path.join(OUT, name + "_crop.png"))
        if ball_on_top:
            t = c.resize((640, int(640 * c.height / c.width)))
            d = ImageDraw.Draw(t); d.rectangle([0, 0, 640, 28], fill=(0, 0, 0))
            d.text((8, 3), f"внешний кадр, масштаб {s:.2f} ({fx.width}px), мяч поверх", fill=(255, 255, 255), font=F)
            tiles.append(t)
b = before.resize((640, int(640 * before.height / before.width)))
d = ImageDraw.Draw(b); d.rectangle([0, 0, 640, 28], fill=(0, 0, 0)); d.text((8, 3), "РАНЬШЕ: Art Pass 1 (Play)", fill=(255, 255, 255), font=F)
h = max(t.height for t in tiles + [b])
sheet = Image.new("RGB", (1280, h * 2), (10, 10, 20))
for i, t in enumerate([b] + tiles):
    sheet.paste(t, ((i % 2) * 640, (i // 2) * h))
sheet.save(os.path.join(OUT, "ext_before_after_34.png"))
print("ok")
