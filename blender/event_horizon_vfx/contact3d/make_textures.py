"""Текстуры для 3D-мешей Contact3D (RGBA, кладутся НА пространственные меши; не billboard).
T_EH_SweepBrush: мазок вдоль U (u=1 — передняя кромка у стопы, u=0 — хвост), поперёк V (v=1 — внешняя горячая кромка).
T_EH_ShockTorn: рваное кольцо/конус (U — по окружности, V — от внутренней кромки к внешней).
T_EH_Ink: тёмная чернильная подложка мазка."""
import numpy as np
from PIL import Image, ImageFilter
import os, sys
OUT = sys.argv[1] if len(sys.argv) > 1 else "."
rs = np.random.RandomState(7)

def streaks(h, w, n, rs, blur=1.0):
    a = np.zeros((h, w), np.float32)
    for _ in range(n):
        y = rs.randint(0, h)
        th = rs.randint(1, 4)
        u0 = rs.uniform(0, 0.5)
        u1 = rs.uniform(0.6, 1.0)
        x0, x1 = int(u0 * w), int(u1 * w)
        val = rs.uniform(0.5, 1.0)
        prof = np.linspace(0, 1, x1 - x0) ** rs.uniform(0.5, 2.0)
        a[y:y + th, x0:x1] = np.maximum(a[y:y + th, x0:x1], val * prof)
    return np.asarray(Image.fromarray((a * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(blur))).astype(np.float32) / 255

def sweep(w=1024, h=256):
    u = np.linspace(0, 1, w)[None, :]
    v = np.linspace(0, 1, h)[:, None]
    hair = streaks(h, w, 1400, rs, 0.6)
    # плотность краски: у внешней кромки плотнее, к внутренней — сухие волоски; хвост рвётся
    body = np.clip((v - 0.15) / 0.6, 0, 1) ** 0.8
    dry = np.clip(hair * 1.6 * (0.35 + 0.65 * u) + body * (u ** 1.2) * 0.45 * (0.5 + 0.5 * hair), 0, 1)
    # рваные пропуски: несколько горизонтальных разрывов
    gaps = np.ones((h, w), np.float32)
    for _ in range(30):
        y = rs.randint(0, h); x = rs.randint(0, w); L = rs.randint(40, 260); T = rs.randint(2, 9)
        gaps[y:y + T, max(0, x - L):x] *= rs.uniform(0.0, 0.3)
    gaps = np.asarray(Image.fromarray((gaps * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5))).astype(np.float32) / 255
    # передняя кромка — острая, хвост — растрёпан
    head = np.clip((1.0 - u) / 0.03, 0, 1)
    tail = np.clip(u / 0.35, 0, 1) ** 1.5
    edge_cut = np.clip((v - 0.02) / 0.08, 0, 1) * np.clip((0.995 - v) / 0.02, 0, 1)
    alpha = np.clip(dry * gaps * head * tail * edge_cut, 0, 1)
    # цвет: внешняя кромка — горячая (почти белая тонкая линия у передней части), дальше magenta → violet → тёмно-синий к хвосту/внутрь
    hot = np.exp(-((v - 0.93) / 0.035) ** 2) * (u ** 2.5)
    mag = np.array([1.0, 0.18, 0.72]); vio = np.array([0.46, 0.14, 1.0]); nav = np.array([0.08, 0.06, 0.38]); wht = np.array([1.0, 0.86, 1.0])
    k1 = np.clip(v * 1.2 - 0.1, 0, 1)[..., None]
    k2 = np.clip(u * 1.3 - 0.1, 0, 1)[..., None]
    col = nav * (1 - k1) + (vio * (1 - k2) + mag * k2) * k1
    col = col * (1 - hot[..., None]) + wht * hot[..., None]
    img = np.dstack([col, alpha[..., None] if alpha.ndim == 2 else alpha])
    return img

def ink(w=1024, h=256):
    u = np.linspace(0, 1, w)[None, :]
    v = np.linspace(0, 1, h)[:, None]
    hair = streaks(h, w, 600, rs, 1.2)
    a = np.clip(hair * 1.2 + np.clip((v - 0.3) / 0.5, 0, 1) * 0.7, 0, 1) * np.clip(u / 0.5, 0, 1) * np.clip((1 - u) / 0.05, 0, 1)
    a *= np.clip((v - 0.05) / 0.1, 0, 1) * np.clip((0.98 - v) / 0.05, 0, 1)
    col = np.zeros((h, w, 3)) + np.array([0.02, 0.012, 0.07])
    return np.dstack([col, a[..., None]])

def shock(w=1024, h=128):
    u = np.linspace(0, 1, w)[None, :]
    v = np.linspace(0, 1, h)[:, None]
    # по окружности: рваные «перья» разной длины; по радиусу — тонкая горячая внешняя кромка
    tears = np.ones((1, w), np.float32)
    x = 0
    while x < w:
        L = rs.randint(20, 120)
        if rs.rand() < 0.3:
            tears[0, x:x + L] = rs.uniform(0.0, 0.2)
        x += L + rs.randint(10, 80)
    reach = np.clip(np.convolve(rs.uniform(0.4, 1.0, w), np.ones(15) / 15, 'same'), 0, 1)[None, :]
    a = np.clip((reach - v) / 0.12, 0, 1) * np.clip(v / 0.25, 0, 1) * tears
    a *= 0.6 + 0.4 * streaks(h, w, 300, rs, 0.6).T[:h, :w] if False else 1
    hair = streaks(w, h, 500, rs, 0.6).T  # волоски по радиусу
    a = np.clip(a * (0.55 + 0.6 * hair), 0, 1)
    hotline = np.exp(-((v - reach + 0.06) / 0.03) ** 2)
    mag = np.array([1.0, 0.2, 0.75]); vio = np.array([0.45, 0.14, 1.0]); nav = np.array([0.05, 0.03, 0.2]); wht = np.array([1, 0.9, 1])
    col = nav * (1 - v[..., None]) + vio * v[..., None]
    col = col * (1 - hotline[..., None]) + (mag * 0.6 + wht * 0.4) * hotline[..., None]
    return np.dstack([col, a[..., None]])

for name, im in (("T_EH_SweepBrush", sweep()), ("T_EH_Ink", ink()), ("T_EH_ShockTorn", shock())):
    Image.fromarray((np.clip(im, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, name + ".png"))
print("ok")
