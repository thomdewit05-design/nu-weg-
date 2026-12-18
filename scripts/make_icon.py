import math, sys
from PIL import Image, ImageDraw, ImageFilter, ImageChops

S = 2048  # werkmaat; daarna verkleind naar 1024
out = sys.argv[1]

def lerp(a, b, t): return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))

# Achtergrond: diagonaal verloop van helder naar diep blauw.
top, bottom = (58, 130, 255), (22, 52, 190)
bg = Image.new("RGB", (S, S))
px = bg.load()
for y in range(S):
    for x in range(0, S):
        t = (x * 0.35 + y * 0.65) / S
        px[x, y] = lerp(top, bottom, min(1, max(0, t)))
# Zachte lichtvlek linksboven.
glow = Image.new("L", (S, S), 0)
ImageDraw.Draw(glow).ellipse([-S * 0.35, -S * 0.45, S * 0.75, S * 0.55], fill=38)
glow = glow.filter(ImageFilter.GaussianBlur(S * 0.12))
bg = Image.composite(Image.new("RGB", (S, S), (255, 255, 255)), bg, glow)

cx, cy, r, w = S * 0.46, S * 0.5, S * 0.29, S * 0.068

# Gele pijl: de grote wijzer die de klok uit schiet.
arrow = Image.new("L", (S, S), 0)
d = ImageDraw.Draw(arrow)
shaft = S * 0.074
x_end = S * 0.86
d.line([(cx, cy), (x_end - shaft * 0.6, cy)], fill=255, width=round(shaft))
d.ellipse([cx - shaft / 2, cy - shaft / 2, cx + shaft / 2, cy + shaft / 2], fill=255)
head = S * 0.135
for sign in (-1, 1):
    d.line([(x_end, cy), (x_end - head, cy + sign * head)], fill=255, width=round(shaft))
    ex, ey = x_end - head, cy + sign * head
    d.ellipse([ex - shaft / 2, ey - shaft / 2, ex + shaft / 2, ey + shaft / 2], fill=255)
d.ellipse([x_end - shaft / 2, cy - shaft / 2, x_end + shaft / 2, cy + shaft / 2], fill=255)

# Witte klok: ring en kleine wijzer.
clock = Image.new("L", (S, S), 0)
d = ImageDraw.Draw(clock)
d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=255, width=round(w))
hx, hy = cx, cy - r * 0.54
d.line([(cx, cy), (hx, hy)], fill=255, width=round(shaft))
d.ellipse([hx - shaft / 2, hy - shaft / 2, hx + shaft / 2, hy + shaft / 2], fill=255)
# Ruimte rond de pijl uitsparen, zodat hij los van de ring staat.
cut = arrow.filter(ImageFilter.GaussianBlur(S * 0.022)).point(lambda v: 255 if v > 18 else 0).filter(ImageFilter.GaussianBlur(2))
clock = ImageChops.subtract(clock, cut)

shadow = ImageChops.lighter(clock, arrow).filter(ImageFilter.GaussianBlur(S * 0.018))
shadow = ImageChops.offset(shadow, 0, round(S * 0.016))
img = Image.composite(Image.new("RGB", (S, S), (10, 26, 110)), bg, shadow.point(lambda v: v * 0.45))
img = Image.composite(Image.new("RGB", (S, S), (255, 255, 255)), img, clock)
img = Image.composite(Image.new("RGB", (S, S), (255, 210, 40)), img, arrow)
img.resize((1024, 1024), Image.LANCZOS).save(out)
