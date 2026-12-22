# -*- coding: utf-8 -*-
# Ikon Chiisa Path Array: jalur melengkung + 3 kotak objek di atasnya.
import os
from PIL import Image, ImageDraw

OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "chiisa_patharray", "icons"))

ROAD = (45, 125, 224)
BLOCK = (34, 181, 115)
DOT = (255, 122, 0)

# titik jalur pada kanvas 0..1 (busur mulus)
PATH = [(0.08, 0.86), (0.28, 0.62), (0.52, 0.50), (0.74, 0.52), (0.92, 0.76)]
# posisi objek di sepanjang jalur (t, ukuran, rotasi derajat)
BLOCKS = [(0.00, 0.19, -38.0), (0.50, 0.19, 0.0), (1.00, 0.19, 38.0)]


def bezier(points, steps=200):
    pts = list(points)
    out = []
    for i in range(steps + 1):
        t = i / float(steps)
        curve = list(pts)
        while len(curve) > 1:
            nxt = []
            for k in range(len(curve) - 1):
                nxt.append((
                    curve[k][0] + (curve[k + 1][0] - curve[k][0]) * t,
                    curve[k][1] + (curve[k + 1][1] - curve[k][1]) * t,
                ))
            curve = nxt
        out.append(curve[0])
    return out


def point_on(curve, t):
    idx = min(int(t * (len(curve) - 1)), len(curve) - 1)
    return curve[idx]


def tangent_on(curve, t):
    idx = min(int(t * (len(curve) - 1)), len(curve) - 2)
    a = curve[idx]
    b = curve[idx + 1]
    dx = b[0] - a[0]
    dy = b[1] - a[1]
    length = (dx * dx + dy * dy) ** 0.5
    if length == 0:
        return 0.0
    return dx / length


def draw_icon(size, scale=8):
    big = size * scale
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    curve = bezier(PATH)
    pts = [(x * big, y * big) for (x, y) in curve]
    width = max(2, int(round(big * 0.085)))
    draw.line(pts, fill=ROAD, width=width, joint="curve")
    for (t, rel, rot) in BLOCKS:
        cx, cy = point_on(curve, t)
        half = big * rel / 2.0
        angle = rot
        # kotak diputar manual
        import math
        rad = math.radians(angle)
        corners = []
        for (sx, sy) in [(-1, -1), (1, -1), (1, 1), (-1, 1)]:
            px = sx * half
            py = sy * half
            rx = px * math.cos(rad) - py * math.sin(rad)
            ry = px * math.sin(rad) + py * math.cos(rad)
            corners.append((cx * big + rx, cy * big + ry))
        draw.polygon(corners, fill=BLOCK, outline=(255, 255, 255, 230), width=max(1, int(big * 0.012)))
    # titik awal jalur
    cx, cy = point_on(curve, 0.0)
    r = big * 0.055
    draw.ellipse([cx * big - r, cy * big - r, cx * big + r, cy * big + r], fill=DOT)
    return img.resize((size, size), Image.LANCZOS)


os.makedirs(OUT, exist_ok=True)
for size, name in [(24, "patharray24.png"), (32, "patharray32.png")]:
    icon = draw_icon(size)
    path = os.path.join(OUT, name)
    icon.save(path, "PNG")
    print(name, os.path.getsize(path), "bytes", icon.size)
