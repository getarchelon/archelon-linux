#!/usr/bin/env python3
"""Draw Archelon's own wallpapers: black, precise, one line of signal red, and the plates
of a turtle's shell where a pattern is wanted.

    python3 branding/wallpapers/make-archelon.py      (needs python-pillow and python-numpy)

Writes archelon-*.png at 2560x1600 next to this script, then run make-index.py so
archelon-theme can match them to themes. Everything is drawn from code: no source art.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "logo"))
import generate as mark  # noqa: E402  the logo's pixel grid and palette
W, H = 2560, 1600
RED = np.array([210, 20, 44], float)
INK = np.array([12, 12, 14], float)
rng = np.random.default_rng(47)


def base(top=(18, 18, 21), bottom=(8, 8, 10), vignette=0.55):
    """Vertical gradient, soft vignette and fine film grain (stops banding)."""
    y = np.linspace(0, 1, H)[:, None, None]
    img = np.array(top, float) * (1 - y) + np.array(bottom, float) * y
    img = np.broadcast_to(img, (H, W, 3)).copy()
    yy, xx = np.mgrid[0:H, 0:W]
    d = np.sqrt(((xx - W / 2) / (W / 2)) ** 2 + ((yy - H / 2) / (H / 2)) ** 2)
    img *= (1 - vignette * np.clip(d - 0.35, 0, 1) ** 1.6)[..., None]
    return img


def grain(img, amount=2.2):
    img += rng.normal(0, amount, (H, W, 1))
    return img


def plates(img, x0, x1, y0, y1, size, colour, alpha, fade=None, red=None, width=2):
    """A honeycomb of shell plates (hexagon outlines) over x0..x1, y0..y1, optionally
    faded by a per-row or per-pixel mask; `red` = (col, row) of one plate drawn in red."""
    layer = Image.new("L", (W, H), 0)
    red_layer = Image.new("L", (W, H), 0)
    d, dr = ImageDraw.Draw(layer), ImageDraw.Draw(red_layer)
    w = np.sqrt(3) * size                       # pointy-top hexagons
    for row in range(int((y1 - y0) / (1.5 * size)) + 2):
        cy = y0 + row * 1.5 * size
        off = w / 2 if row % 2 else 0
        for col in range(int((x1 - x0) / w) + 2):
            cx = x0 + off + col * w
            pts = [(cx + size * np.cos(np.radians(60 * k - 30)) * 0.94,
                    cy + size * np.sin(np.radians(60 * k - 30)) * 0.94) for k in range(7)]
            (dr if red == (col, row) else d).line(pts, fill=255, width=width, joint="curve")
    m = np.zeros((H, W))
    m[int(y0):int(y1), int(x0):int(x1)] = 1
    for lay, c, k in ((layer, colour, 1), (red_layer, RED, 4)):
        a = np.clip(np.array(lay, float) / 255 * alpha * k, 0, 1) * m
        if fade is not None:
            a *= fade if fade.ndim == 2 else fade[:, None]
        img = img * (1 - a[..., None]) + c * a[..., None]
    return img


def save(img, name):
    im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    im.save(HERE / name, optimize=True)
    print("wrote", name)


def red_line(img, y, x0, x1, thickness=3, glow=26):
    """A thin red rule with a soft glow."""
    layer = Image.new("L", (W, H), 0)
    ImageDraw.Draw(layer).rectangle([x0, y - thickness // 2, x1, y + thickness // 2], fill=255)
    halo = np.array(layer.filter(ImageFilter.GaussianBlur(glow)), float) / 255 * 0.55
    core = np.array(layer, float) / 255
    a = np.clip(core + halo, 0, 1)[..., None]
    return img * (1 - a) + RED * a


def logo(img, cx, cy, px, alpha=1.0):
    """Paint the pixel logo (the grid in branding/logo/generate.py) centred at cx, cy,
    `px` screen pixels per logo pixel, so every pixel is the same size."""
    g, pal = mark.draw(), mark.PAL
    x0, y0 = int(cx - len(g[0]) * px / 2), int(cy - len(g) * px / 2)
    for y, row in enumerate(g):
        for x, c in enumerate(row):
            if c in pal:
                sl = img[y0 + y * px:y0 + (y + 1) * px, x0 + x * px:x0 + (x + 1) * px]
                sl[:] = sl * (1 - alpha) + np.array(pal[c], float) * alpha
    return img


# 1. Signature: the default. A wide, faint field of shell plates, one red plate, a red
# rule, the turtle.
img = base()
fade = np.clip(1 - np.abs(np.linspace(-1, 1, H)) * 1.15, 0, 1) ** 1.5
xfade = np.clip(1 - np.abs(np.linspace(-1, 1, W)) * 1.25, 0, 1) ** 1.2
img = plates(img, 0, W, 0, H, 92, np.array([70, 70, 78], float), 0.5, fade=fade[:, None] * xfade[None, :])
img = red_line(img, int(H * 0.66), int(W * 0.5 - 180), int(W * 0.5 + 180), 3, 22)
img = logo(img, W / 2, H * 0.5, 14)
save(grain(img), "archelon-signature.png")

# 2. Carapace: near black, shell plates rising at the right edge, one of them red.
img = base((14, 14, 16), (6, 6, 8), 0.4)
xs = np.clip((np.linspace(0, 1, W) - 0.5) / 0.45, 0, 1) ** 1.4
ys = np.clip(1.1 - np.linspace(0, 1, H), 0, 1) ** 0.8
img = plates(img, 0, W, 0, H, 150, np.array([210, 210, 214], float), 0.16, fade=ys[:, None] * xs[None, :],
             red=(8, 2), width=3)
img = red_line(img, int(H * 0.82), int(W * 0.08), int(W * 0.34), 2, 18)
save(grain(img), "archelon-carapace.png")

# 3. Pinstripe: dark charcoal with fine suit pinstripes and one red seam.
img = base((22, 22, 26), (10, 10, 12), 0.5)
xs = np.arange(W)
stripe = ((xs % 38) < 2).astype(float)[None, :, None] * 0.05
img = img * (1 - stripe) + 200 * stripe
seam = int(W * 0.618)
layer = Image.new("L", (W, H), 0)
ImageDraw.Draw(layer).rectangle([seam - 1, 0, seam + 1, H], fill=255)
a = np.clip(np.array(layer, float) / 255 + np.array(layer.filter(ImageFilter.GaussianBlur(30)), float) / 255 * 0.5, 0, 1)
a *= np.clip(1 - np.abs(np.linspace(-1, 1, H)) ** 2, 0, 1)[:, None]
img = img * (1 - a[..., None]) + RED * a[..., None]
save(grain(img), "archelon-pinstripe.png")

# 4. Tide: deep red dusk over a dark sea, long swells rolling in toward the bottom.
img = base((10, 8, 10), (10, 8, 10), 0.35)
y = np.linspace(0, 1, H)[:, None, None]
glow = np.clip((y - 0.3) / 0.35, 0, 1) ** 1.6 * np.clip((0.62 - y) / 0.04, 0, 1)
img = img * (1 - glow * 0.85) + np.array([120, 12, 28], float) * glow * 0.85
horizon = int(H * 0.62)
img[horizon:] = INK
xx = np.linspace(0, 1, W)
for i in range(14):                                      # swells, closer and taller lower down
    t = i / 13
    yb = horizon + (H - horizon) * t ** 1.5
    amp = 3 + 26 * t
    wave = yb + amp * np.sin(xx * (5 + 3 * rng.random()) * 2 * np.pi + rng.random() * 6.3)
    layer = Image.new("L", (W, H), 0)
    ImageDraw.Draw(layer).line([(x, wave[x]) for x in range(0, W, 4)], fill=255, width=2 + int(3 * t))
    a = np.array(layer.filter(ImageFilter.GaussianBlur(1 + 2 * t)), float) / 255 * (0.5 - 0.3 * t)
    img = img * (1 - a[..., None]) + np.array([150, 20, 38], float) * a[..., None]
save(grain(img), "archelon-tide.png")

# 5. Mono: the signature in greys only (for the mono theme).
img = base((20, 20, 22), (9, 9, 10))
fade = np.clip(1 - np.abs(np.linspace(-1, 1, H)) * 1.15, 0, 1) ** 1.5
img = plates(img, 0, W, 0, H, 92, np.array([80, 80, 84], float), 0.5, fade=fade[:, None] * xfade[None, :])
img = logo(img, W / 2, H * 0.5, 14)
g = img.mean(axis=2, keepdims=True)
img = np.repeat(g, 3, axis=2)
save(grain(img), "archelon-mono-signature.png")
