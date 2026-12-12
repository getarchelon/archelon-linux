#!/usr/bin/env python3
"""Draws the Archelon logo (a pixel-art sea turtle swimming side on: a solid shell with
its rim in signal red, the same as archelon.sh's logo) and writes every format the
system uses. Run it after changing the design; the outputs are committed.

  logo.svg          crisp vector (README, icons)
  logo-<n>.png      square raster icons, the turtle centred (About page, wallpapers)
  logo.png          the boot splash's logo (plymouth/archelon/), 8 px per pixel
  logo.ansi         true-colour half-block art (installer banner, fastfetch)
  dot.png           one pixel of the splash's loading dots
"""
import struct
import zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
# B shell, S skin (head, flippers), R signal red (the shell's rim), D dark red (its shadow)
PAL = {"B": (232, 232, 230), "S": (150, 150, 152), "R": (210, 20, 44), "D": (120, 10, 26)}
# Archelon, the giant sea turtle, side on and swimming right: the domed shell, the red rim
# under it, the head reaching forward, a front flipper sweeping back below and a back one
# trailing behind. The website draws the same grid (archelon-website public/logo.svg).
ART = (
    "........BBBBBB........",
    "......BBBBBBBBBB......",
    ".....BBBBBBBBBBBB.....",
    "....BBBBBBBBBBBBBB.SS.",
    "...BBBBBBBBBBBBBBBSSSS",
    "...RRRRRRRRRRRRRRRSSS.",
    ".SS.DDDDDDDDDDDDDSS...",
    "SSS......SSSSSSSS.....",
    "SS......SSSSSS........",
    ".......SSSS...........",
)
W, H = len(ART[0]), len(ART)


def draw():
    return [list(row) for row in ART]


def png(g, path, scale, square=None, bg=None):
    """The logo at `scale` px per pixel; with `square`, centred on a square canvas that size
    (an icon: the turtle is wide, and icon slots and the About page expect a square)."""
    w, h = (square, square) if square else (W * scale, H * scale)
    ox, oy = (w - W * scale) // 2, (h - H * scale) // 2
    rows = []
    for py in range(h):
        r = bytearray([0])
        for px in range(w):
            gy, gx = (py - oy) // scale if py >= oy else -1, (px - ox) // scale if px >= ox else -1
            c = g[gy][gx] if 0 <= gy < H and 0 <= gx < W else "."
            col = PAL.get(c)
            r += bytes(col) + b"\xff" if col else (bytes(bg) + b"\xff" if bg else b"\0\0\0\0")
        rows.append(bytes(r))

    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(b"".join(rows), 9)) + chunk(b"IEND", b""))


def dot_png(path, size):
    """One square 'pixel' of the splash's loading dots."""
    row = b"\0" + (bytes(PAL["R"]) + b"\xff") * size
    raw = row * size

    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def svg(g):
    rects = []
    for y in range(H):
        x = 0
        while x < W:                                     # merge runs of one colour
            c = g[y][x]
            if c not in PAL:
                x += 1
                continue
            run = 1
            while x + run < W and g[y][x + run] == c:
                run += 1
            r, gg, b = PAL[c]
            rects.append(f'<rect x="{x}" y="{y}" width="{run}" height="1" fill="#{r:02x}{gg:02x}{b:02x}"/>')
            x += run
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" shape-rendering="crispEdges">'
            f'<title>Archelon</title>{"".join(rects)}</svg>\n')


def ansi(g, scale=2):
    """Half blocks: two pixel rows per text row (upper half = the top one). Each pixel is
    drawn `scale` times across and down; 2 makes it fastfetch-sized (44 x 10)."""
    big = [[c for c in row for _ in range(scale)] for row in g for _ in range(scale)]
    lines = []
    for y in range(0, len(big), 2):
        s = ""
        for x in range(len(big[0])):
            top = PAL.get(big[y][x])
            bot = PAL.get(big[y + 1][x]) if y + 1 < len(big) else None
            if top and bot:
                s += f"\x1b[38;2;{top[0]};{top[1]};{top[2]}m\x1b[48;2;{bot[0]};{bot[1]};{bot[2]}m▀\x1b[0m"
            elif top:
                s += f"\x1b[38;2;{top[0]};{top[1]};{top[2]}m▀\x1b[0m"
            elif bot:
                s += f"\x1b[38;2;{bot[0]};{bot[1]};{bot[2]}m▄\x1b[0m"
            else:
                s += " "
        lines.append(s)
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    g = draw()
    (HERE / "logo.svg").write_text(svg(g))
    (HERE / "logo.ansi").write_text(ansi(g))
    for size in (64, 256, 512):                         # square icons, whole pixels
        png(g, HERE / f"logo-{size}.png", size // W, square=size)
    splash = HERE.parent / "plymouth" / "archelon"
    png(g, splash / "logo.png", 8)
    dot_png(splash / "dot.png", 6)
    print("\n".join("".join(r) for r in g))
