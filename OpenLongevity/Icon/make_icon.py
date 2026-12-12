"""Draws the app icon: the glass lens of the Today scene, resting on last night.

Behind it the band of light (your usual range) over dark water; through it the trail of the last nights, ending in
last night's dot. Writes the iPhone icon (light, dark and tinted) and the watch icon into the asset catalogs:

    python3 Icon/make_icon.py

Needs Pillow and NumPy.
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

N = 1024
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

NIGHT_TOP = np.array([10.0, 20.0, 22.0])     # the sky over the band
NIGHT_FOOT = np.array([5.0, 9.0, 12.0])      # the water's far edge
LIGHT = np.array([82.0, 214.0, 149.0])       # Theme.usual
BAND = np.array([66.0, 128.0, 102.0])        # the band's light as the scene shows it: the same green, hazier
MINT = np.array([196.0, 255.0, 226.0])       # the light gathered in the glass
BAND_Y, BAND_HALF = 0.475, 0.135             # the band's middle and half its height, in icon heights
LENS = (0.5, 0.505, 0.318)                   # the lens: centre and radius
DOT = (0.5, 0.515)                           # last night's dot, inside the lens


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def backdrop(u, v, base=True):
    """The scene without the lens at the points (u, v): sky, the band of light, water with the lens's light on it."""
    shape = np.broadcast(u, v).shape
    night = NIGHT_TOP + (NIGHT_FOOT - NIGHT_TOP) * np.clip(v, 0, 1)[..., None]
    out = night if base else np.zeros(shape + (3,))
    away = np.abs(v - BAND_Y)
    core = np.exp(-(away / (BAND_HALF * 1.02)) ** 4)                 # the band itself, soft at its edges
    haze = np.exp(-(away / (BAND_HALF * 2.6)) ** 2)                  # the light it throws on the sky and the water
    middle = 0.80 + 0.20 * np.exp(-((u - 0.5) / 0.40) ** 2)          # a little brighter where the lens rests
    out = out + BAND * ((0.86 * core + 0.20 * haze) * middle)[..., None]
    # Water under the band: the lens's light lies on it in ripples that thin out with depth.
    edge = BAND_Y + BAND_HALF * 0.92
    depth = np.clip(v - edge, 0, 1)
    column = np.exp(-((u - 0.5) / (0.13 + depth * 0.50)) ** 2)
    ripple = 0.5 + 0.5 * np.sin((depth * 74.0) ** 1.05 + np.sin(u * 17.0) * 0.45)
    ripple = smooth(0.50, 0.95, ripple)
    lit = column * ripple * np.exp(-depth / 0.22) * smooth(0.0, 0.03, depth)
    return out + BAND * lit[..., None] * 0.80


def stroke(points, width, scale=4):
    """A white line through the points, as coverage 0…1: a round pen set down all along it."""
    big = Image.new("L", (N * scale, N * scale), 0)
    draw = ImageDraw.Draw(big)
    r = width * N * scale / 2
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        n = max(int(math.hypot(x1 - x0, y1 - y0) * N * scale / (r * 0.25)), 1)
        for i in range(n + 1):
            x, y = (x0 + (x1 - x0) * i / n) * N * scale, (y0 + (y1 - y0) * i / n) * N * scale
            draw.ellipse([x - r, y - r, x + r, y + r], fill=255)
    return np.asarray(big.resize((N, N), Image.LANCZOS), dtype=np.float64) / 255.0


def curve(knots, steps=40):
    """A smooth line through the knots (Catmull-Rom)."""
    pts = [knots[0]] + list(knots) + [knots[-1]]
    out = []
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = (np.array(p, dtype=float) for p in pts[i - 1:i + 3])
        for s in range(steps):
            t = s / steps
            out.append(tuple(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                                    + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3)))
    out.append(tuple(knots[-1]))
    return out


def disc(u, v, x, y, r, soft):
    return smooth(r + soft, r - soft, np.hypot(u - x, v - y))


def blur(a, radius):
    img = Image.fromarray(np.uint8(np.clip(a, 0, 1) * 255), "L").filter(ImageFilter.GaussianBlur(radius * N))
    return np.asarray(img, dtype=np.float64) / 255.0


def scene(base=True):
    """The whole icon as light, 0…255 per channel, and the lens's coverage."""
    y, x = np.mgrid[0:N, 0:N]
    u, v = (x + 0.5) / N, (y + 0.5) / N
    cx, cy, R = LENS
    dx, dy = u - cx, v - cy
    d = np.hypot(dx, dy) / R
    inside = smooth(1.0, 0.988, d)
    img = backdrop(u, v, base)

    # The trail outside the lens: the nights before last night, over a rise and down to the lens's upper left.
    enter = (cx - 0.745 * R, cy - 0.640 * R)
    outer = curve([(-0.07, 0.360), (0.030, 0.262), (0.105, 0.226), (0.185, 0.246), enter])
    line = stroke(outer, 0.0135)
    for px, py in ((0.030, 0.262), (0.150, 0.230)):
        line = np.maximum(line, disc(u, v, px, py, 0.0155, 0.003))
    line *= 1 - inside
    img = img + (MINT * 0.35 + 255 * 0.65) * line[..., None] * 0.92 + LIGHT * blur(line, 0.012)[..., None] * 0.50

    # A soft shadow where the lens stands, falling to the lower right.
    shade = np.exp(-((np.hypot(dx - 0.010, dy - 0.026) / R - 1.0) / 0.085) ** 2) * (1 - inside) * 0.30
    img = img * (1 - shade)[..., None]

    # Through the glass: the scene behind it, drawn larger towards the middle, with the light it gathers.
    k = 0.70 + 0.24 * np.clip(d, 0, 1) ** 2
    glass = backdrop(cx + dx * k, cy + dy * k, True) * 1.24
    veil = 1 - np.clip(d, 0, 1) ** 2
    glass = glass * (1 - 0.30 * veil)[..., None] + (MINT * 0.66) * (0.46 * veil)[..., None]
    # Last night's dot and the trail's last stretch, bent by the glass: down from the rim, then across to the dot.
    inner = curve([enter, (cx - 0.665 * R, cy - 0.27 * R), (cx - 0.585 * R, cy + 0.075 * R),
                   (cx - 0.43 * R, cy + 0.165 * R), (cx - 0.21 * R, cy + 0.105 * R), (DOT[0], DOT[1])])
    bent = stroke(inner, 0.0175) * inside
    dot = disc(u, v, DOT[0], DOT[1], 0.052, 0.004)
    spark = disc(u, v, cx - 0.38 * R, cy - 0.50 * R, 0.021, 0.004) * 0.95
    glow = blur(np.maximum(dot, bent * 0.5), 0.030) * 0.80 + blur(dot, 0.080) * 0.50
    glass = glass + (MINT * 0.6 + LIGHT * 0.4) * glow[..., None]
    white = np.maximum(np.maximum(bent * 0.96, dot), spark)
    glass = glass * (1 - white)[..., None] + 255.0 * white[..., None]
    # The rim: a fine bright edge, strongest at the upper left and the lower right, and a darker ring just inside it.
    angle = np.arctan2(dy, dx)
    lobes = 0.30 + 0.70 * (0.5 + 0.5 * np.cos(2 * (angle + math.radians(135)))) ** 1.5
    rim = np.exp(-((d - 0.974) / 0.014) ** 2) * lobes
    ring = np.exp(-((d - 0.90) / 0.05) ** 2) * 0.16
    glass = glass * (1 - ring)[..., None] + 255.0 * (rim * 0.78)[..., None]

    img = img * (1 - inside)[..., None] + glass * inside[..., None]
    return np.clip(img, 0, 255), inside


def save(array, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    mode = "RGBA" if array.shape[-1] == 4 else "RGB"
    Image.fromarray(np.uint8(np.round(array)), mode).save(path)


def light():
    return scene()[0]


def dark():
    """For the system's dark icon: the same light on a clear ground, so the system's own dark shows behind it."""
    lit, inside = scene(base=False)
    full = scene()[0]
    strength = np.clip(lit.max(axis=-1) / 150.0, 0, 1)
    alpha = np.maximum(inside, strength)
    colour = np.where(inside[..., None] > 0.5, full, lit / np.maximum(strength, 1e-3)[..., None])
    return np.dstack([np.clip(colour, 0, 255), alpha * 255.0])


def tinted():
    """For a tinted Home Screen: the picture in greys on black; the system lays its colour over it."""
    lit, inside = scene(base=False)
    grey = lit @ np.array([0.30, 0.50, 0.20])
    grey = np.clip(grey * 0.95, 0, 255)
    return np.dstack([grey, grey, grey])


phone = os.path.join(ROOT, "App", "Assets.xcassets", "AppIcon.appiconset")
watch = os.path.join(ROOT, "Watch", "Assets.xcassets", "AppIcon.appiconset")
picture = light()
save(picture, os.path.join(phone, "icon.png"))
save(dark(), os.path.join(phone, "icon-dark.png"))
save(tinted(), os.path.join(phone, "icon-tinted.png"))
save(picture, os.path.join(watch, "icon.png"))
print("written")
