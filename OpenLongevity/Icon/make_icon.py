"""Draws the app icon: the Recovery arc on the app's dark background.

The green band is the usual range (±1 spread), the faint band ±2, the white dot a night inside the usual range.
Writes the iPhone icon (light, dark and tinted) and the watch icon into the asset catalogs:

    python3 Icon/make_icon.py
"""
import math
import os

from PIL import Image, ImageDraw, ImageFilter

S = 2048  # drawn at twice the size, then halved for smooth edges
ACCENT = 0x0C9D49  # Theme.accent
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)


def hex_rgb(h, a=255):
    return ((h >> 16) & 255, (h >> 8) & 255, h & 255, a)


def angle(p):
    """Degrees on the arc for a position in spreads (−3 left, +3 right), as in the app."""
    return 180 + (min(max(p, -3), 3) + 3) / 6 * 180


def arc(draw, c, r, a, b, color, width):
    box = [c[0] - r, c[1] - r, c[0] + r, c[1] + r]
    draw.arc(box, a, b, fill=color, width=width)


def cap(draw, c, r, deg, color, width):
    x, y = c[0] + r * math.cos(math.radians(deg)), c[1] + r * math.sin(math.radians(deg))
    h = width / 2
    draw.ellipse([x - h, y - h, x + h, y + h], fill=color)


def icon(center_y, radius, width, background=True, gray=False):
    img = Image.new("RGBA", (S, S), (0, 0, 0, 255) if gray else (0, 0, 0, 0))
    if background and not gray:
        # The app's background: a dark vertical gradient with a soft green glow behind the arc.
        top, bottom = hex_rgb(0x161A27), hex_rgb(0x07080C)
        grad = Image.new("RGBA", (1, S))
        for y in range(S):
            t = y / (S - 1)
            grad.putpixel((0, y), tuple(int(top[k] + (bottom[k] - top[k]) * t) for k in range(4)))
        img = grad.resize((S, S))
        glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        g = ImageDraw.Draw(glow)
        g.ellipse([S * 0.22, center_y - radius * 1.1, S * 0.78, center_y + radius * 0.25], fill=hex_rgb(ACCENT, 46))
        img = Image.alpha_composite(img, glow.filter(ImageFilter.GaussianBlur(S * 0.08)))
    c = (S / 2, center_y)
    track = (70, 70, 70, 255) if gray else hex_rgb(0x252936)
    near = (130, 130, 130, 255) if gray else hex_rgb(ACCENT, 95)
    usual = (230, 230, 230, 255) if gray else hex_rgb(ACCENT)
    d = ImageDraw.Draw(img)
    arc(d, c, radius, 180, 360, track, width)
    cap(d, c, radius - width / 2, 180, track, width)
    cap(d, c, radius - width / 2, 360, track, width)
    # ImageDraw writes colours as they are; a faint band goes on its own layer to blend with the track.
    faint = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    arc(ImageDraw.Draw(faint), c, radius, angle(-2), angle(2), near, width)
    img = Image.alpha_composite(img, faint)
    # The usual range glows.
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    arc(ImageDraw.Draw(layer), c, radius, angle(-1), angle(1), usual, width)
    if not gray:
        halo = layer.filter(ImageFilter.GaussianBlur(S * 0.022))
        img = Image.alpha_composite(img, halo)
        img = Image.alpha_composite(img, halo)
    img = Image.alpha_composite(img, layer)
    # Tonight: a white dot inside the usual range, ringed in the card colour.
    d = ImageDraw.Draw(img)
    a = math.radians(angle(0.45))
    rr = radius - width / 2
    x, y = c[0] + rr * math.cos(a), c[1] + rr * math.sin(a)
    if not gray:
        shine = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        ImageDraw.Draw(shine).ellipse([x - width * 0.75, y - width * 0.75, x + width * 0.75, y + width * 0.75],
                                      fill=(255, 255, 255, 120))
        img = Image.alpha_composite(img, shine.filter(ImageFilter.GaussianBlur(S * 0.02)))
        d = ImageDraw.Draw(img)
    ring = width * 0.78
    d.ellipse([x - ring, y - ring, x + ring, y + ring], fill=(0, 0, 0, 255) if gray else hex_rgb(0x12141B))
    dot = width * 0.56
    d.ellipse([x - dot, y - dot, x + dot, y + dot], fill=(255, 255, 255, 255))
    return img.resize((S // 2, S // 2), Image.LANCZOS)


def save(img, path, alpha=False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    (img if alpha else img.convert("RGB")).save(path)


phone = os.path.join(ROOT, "App", "Assets.xcassets", "AppIcon.appiconset")
watch = os.path.join(ROOT, "Watch", "Assets.xcassets", "AppIcon.appiconset")
save(icon(S * 0.65, S * 0.34, int(S * 0.088)), os.path.join(phone, "icon.png"))
save(icon(S * 0.65, S * 0.34, int(S * 0.088), background=False), os.path.join(phone, "icon-dark.png"), alpha=True)
save(icon(S * 0.65, S * 0.34, int(S * 0.088), gray=True), os.path.join(phone, "icon-tinted.png"))
save(icon(S * 0.64, S * 0.31, int(S * 0.082)), os.path.join(watch, "icon.png"))
print("written")
