"""SubWatch's icon: a white rupee sign inside a watch ring on deep teal.

The art is laid out on Android's 108-unit adaptive-icon grid (the visible
area is the central 72, the safe zone a 66 circle). Writes the Android
launcher icons (legacy, adaptive, themed), the web icons and a 512 px
store icon into the project given as argv[1].
"""
import os
import sys

from PIL import Image, ImageDraw

ROOT = sys.argv[1]
BG_TOP = (0, 137, 123)      # #00897B
BG_BOTTOM = (0, 77, 64)     # #004D40
BG_FLAT = '#00695C'
WHITE = (255, 255, 255, 255)
RING_DIM = (255, 255, 255, 80)
MARIGOLD = (255, 201, 74, 255)  # the "renewing soon" accent

BIG = 2048  # drawn large, then scaled down


def cubic(p0, p1, p2, p3, n=48):
    out = []
    for i in range(n + 1):
        t = i / n
        a = (1 - t) ** 3
        b = 3 * (1 - t) ** 2 * t
        c = 3 * (1 - t) * t ** 2
        d = t ** 3
        out.append((a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0], a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1]))
    return out


def stroke(draw, pts, width, fill):
    """A round-capped, round-jointed stroke: discs stamped close together,
    so curves have no seams."""
    r = width / 2
    step = max(1.0, width / 10)
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        n = max(1, int(((x1 - x0) ** 2 + (y1 - y0) ** 2) ** 0.5 / step))
        for i in range(n + 1):
            x = x0 + (x1 - x0) * i / n
            y = y0 + (y1 - y0) * i / n
            draw.ellipse((x - r, y - r, x + r, y + r), fill=fill)


def foreground(size, scale, offset, mono=False):
    """The ring and the rupee on a transparent square. [scale] maps grid
    units to pixels; [offset] is the grid point drawn at the top-left."""
    img = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    def p(x, y):
        return ((x - offset) * scale, (y - offset) * scale)

    # The watch ring: a faint full circle and a 270-degree arc from 12 o'clock.
    cx, cy = p(54, 54)
    r = 25 * scale
    w = 4.6 * scale
    box = (cx - r, cy - r, cx + r, cy + r)
    accent = WHITE if mono else MARIGOLD
    if not mono:
        d.arc(box, 0, 360, fill=RING_DIM, width=int(w))
    d.arc(box, -90, 180, fill=accent, width=int(w))
    for ang_pt in ((cx, cy - r + w / 2), (cx - r + w / 2, cy)):
        x, y = ang_pt
        d.ellipse((x - w / 2, y - w / 2, x + w / 2, y + w / 2), fill=accent)

    # The rupee sign.
    gw = 3.7 * scale
    stroke(d, [p(45, 43), p(63, 43)], gw, WHITE)
    stroke(d, [p(45, 48.5), p(63, 48.5)], gw, WHITE)
    bowl = cubic(p(49.5, 43), p(59.5, 43), p(59.5, 54), p(49.5, 54))
    stroke(d, bowl + [p(45.5, 54), p(60, 66.5)], gw, WHITE)
    return img


def background(size, rounded):
    img = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    grad = Image.new('RGBA', (size, size))
    gd = ImageDraw.Draw(grad)
    for y in range(size):
        t = y / (size - 1)
        c = tuple(int(BG_TOP[i] * (1 - t) + BG_BOTTOM[i] * t) for i in range(3)) + (255,)
        gd.line([(0, y), (size, y)], fill=c)
    mask = Image.new('L', (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size - 1, size - 1), radius=int(size * (0.22 if rounded else 0)), fill=255)
    img.paste(grad, (0, 0), mask)
    return img


def full_icon(px, rounded=True, visible=72.0):
    """Background plus art, the central [visible] grid units filling it."""
    scale = BIG / visible
    offset = 54 - visible / 2
    art = background(BIG, rounded)
    art.alpha_composite(foreground(BIG, scale, offset))
    return art.resize((px, px), Image.LANCZOS)


def save(img, *parts):
    path = os.path.join(ROOT, *parts)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)
    print(path, img.size)


res = ('android', 'app', 'src', 'main', 'res')
densities = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}
fg_big = foreground(BIG, BIG / 108, 0)
mono_big = foreground(BIG, BIG / 108, 0, mono=True)
for name, k in densities.items():
    save(full_icon(int(48 * k)), *res, f'mipmap-{name}', 'ic_launcher.png')
    save(fg_big.resize((int(108 * k), int(108 * k)), Image.LANCZOS), *res, f'mipmap-{name}', 'ic_launcher_foreground.png')
    save(mono_big.resize((int(108 * k), int(108 * k)), Image.LANCZOS), *res, f'mipmap-{name}', 'ic_launcher_monochrome.png')

adaptive = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>
</adaptive-icon>
'''
os.makedirs(os.path.join(ROOT, *res, 'mipmap-anydpi-v26'), exist_ok=True)
with open(os.path.join(ROOT, *res, 'mipmap-anydpi-v26', 'ic_launcher.xml'), 'w', encoding='utf-8', newline='\n') as f:
    f.write(adaptive)
with open(os.path.join(ROOT, *res, 'values', 'ic_launcher_background.xml'), 'w', encoding='utf-8', newline='\n') as f:
    f.write(f'<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="ic_launcher_background">{BG_FLAT}</color>\n</resources>\n')

save(full_icon(64), 'web', 'favicon.png')
save(full_icon(192), 'web', 'icons', 'Icon-192.png')
save(full_icon(512), 'web', 'icons', 'Icon-512.png')
save(full_icon(192, rounded=False, visible=108 * 0.8), 'web', 'icons', 'Icon-maskable-192.png')
save(full_icon(512, rounded=False, visible=108 * 0.8), 'web', 'icons', 'Icon-maskable-512.png')
# Google Play wants a square 512 px icon; it rounds the corners itself.
save(full_icon(512, rounded=False), 'store', 'play-icon-512.png')
