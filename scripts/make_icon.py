"""Tekent het app-icoon. Gebruik: make_icon.py <uitvoer.png>"""
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageChops

S = 1536
WHITE = (255, 255, 255)

def gradient(top, bottom, diag=0.35):
    small = Image.new("RGB", (64, 64)); px = small.load()
    for y in range(64):
        for x in range(64):
            t = min(1, max(0, (x * diag + y * (1 - diag)) / 64))
            px[x, y] = tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
    return small.resize((S, S), Image.BICUBIC)

def blank(): return Image.new("L", (S, S), 0)

def line(mask, a, b, width):
    d = ImageDraw.Draw(mask)
    d.line([a, b], fill=255, width=round(width))
    for (x, y) in (a, b):
        d.ellipse([x - width / 2, y - width / 2, x + width / 2, y + width / 2], fill=255)

def bezier(mask, p0, p1, p2, p3, width, steps=400):
    d = ImageDraw.Draw(mask)
    for i in range(steps + 1):
        t = i / steps; u = 1 - t
        x = u**3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t**3 * p3[0]
        y = u**3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t**3 * p3[1]
        d.ellipse([x - width / 2, y - width / 2, x + width / 2, y + width / 2], fill=255)

def grow(mask, amount):
    return mask.filter(ImageFilter.GaussianBlur(amount)).point(lambda v: 255 if v > 18 else 0).filter(ImageFilter.GaussianBlur(2))

def smooth(mask): return mask.filter(ImageFilter.GaussianBlur(1.5))

def compose(bg, layers, shadow_color=(0, 0, 0), strength=0.3):
    union = blank()
    for mask, _ in layers: union = ImageChops.lighter(union, mask)
    shadow = ImageChops.offset(union.filter(ImageFilter.GaussianBlur(S * 0.02)), 0, round(S * 0.018))
    img = Image.composite(Image.new("RGB", (S, S), shadow_color), bg, shadow.point(lambda v: v * strength))
    for mask, color in layers:
        if isinstance(color, Image.Image): img = Image.composite(color, img, smooth(mask))
        else: img = Image.composite(Image.new("RGB", (S, S), color), img, smooth(mask))
    return img

def route():
    """Het app-icoon: een slingerende route van stip naar speld, op groen."""
    w = S * 0.085
    path = blank()
    bezier(path, (S * 0.27, S * 0.76), (S * 0.84, S * 0.80), (S * 0.14, S * 0.575), (S * 0.69, S * 0.575), w)
    start = blank(); d = ImageDraw.Draw(start)
    r = S * 0.075
    d.ellipse([S * 0.27 - r, S * 0.76 - r, S * 0.27 + r, S * 0.76 + r], fill=255)
    # Speld: cirkel met punt naar beneden en een gat.
    pin = blank(); d = ImageDraw.Draw(pin)
    cx, cy, pr = S * 0.69, S * 0.27, S * 0.115
    d.ellipse([cx - pr, cy - pr, cx + pr, cy + pr], fill=255)
    d.polygon([(cx - pr * 0.86, cy + pr * 0.5), (cx + pr * 0.86, cy + pr * 0.5), (cx, cy + pr * 2.0)], fill=255)
    hole = blank(); ImageDraw.Draw(hole).ellipse([cx - pr * 0.42, cy - pr * 0.42, cx + pr * 0.42, cy + pr * 0.42], fill=255)
    pin = ImageChops.subtract(pin, hole)
    bg = gradient((32, 201, 151), (8, 110, 130))
    return compose(bg, [(path, WHITE), (start, (255, 221, 87)), (pin, WHITE)], shadow_color=(0, 50, 60))

route().resize((1024, 1024), Image.LANCZOS).save(sys.argv[1])
