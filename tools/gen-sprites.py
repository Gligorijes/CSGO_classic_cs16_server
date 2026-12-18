#!/usr/bin/env python3
"""
Generator for CS:GO Classic 1.6 sprites (GoldSrc SPR v2).

Outputs:
  - hlds/cstrike/sprites/csgo_xh/s01_white.spr ... s20_orange.spr
      20 pro-inspired crosshair styles x 8 colors, 128x128, ALPHATEST (fmt 3)
      palette[0] = crosshair color, palette[1] = black outline, index 255 = transparent
  - hlds/cstrike/sprites/csgo_smoke.spr
      128x128, 8 looping frames, INDEXALPHA (fmt 2): color = palette[255],
      pixel index = per-pixel alpha (0..255)
  - hlds/cstrike/sprites/smoke_hole.spr
      64x64, 1 frame, INDEXALPHA soft wisp (bullet holes in smoke)

Also removes legacy broken csgo_crosshair_*.spr + stale .ztmp caches.

Usage:
  python tools/gen-sprites.py [--preview DIR]

GoldSrc SPR v2 layout (little endian):
  header: "IDSP", i32 version=2, i32 type, i32 texFormat, f32 radius,
          i32 width, i32 height, i32 numFrames, f32 beamLength, i32 syncType,
          i16 paletteCount=256
  palette: 256 * 3 bytes RGB
  frames: i32 frameType=0, i32 originX, i32 originY, i32 width, i32 height,
          width*height palette indices
"""
import argparse
import glob
import math
import os
import random
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SPRITES = os.path.join(ROOT, "hlds", "cstrike", "sprites")
XH_DIR = os.path.join(SPRITES, "csgo_xh")
HUD_DIR = os.path.join(SPRITES, "csgo_hud")

# GoldSrc texFormat
FMT_ADDITIVE = 1
FMT_INDEXALPHA = 2
FMT_ALPHATEST = 3

# ---------------------------------------------------------------------------
# Palette / crosshair styles
# ---------------------------------------------------------------------------
COLORS = ["white", "red", "green", "blue", "yellow", "cyan", "sky", "orange"]
COLOR_RGB = {
    "white":  (255, 255, 255),
    "red":    (255,  64,  64),
    "green":  ( 70, 255,  70),
    "blue":   ( 80, 140, 255),
    "yellow": (255, 255,  70),
    "cyan":   ( 60, 255, 255),
    "sky":    (130, 210, 255),
    "orange": (255, 155,  50),
}

# name, default color, thickness(px, even), gap(px), arm length(px), dot diameter (0 = none)
# HUD zoom-sprite cell is 48x48 px (drawn 1:1 in HUD pixels; Covert-style).
# Values are in cell pixels (comparable to CS2 1080p pixel sizes).
STYLES = [
    ("ZywOo",    "white",  2,  3,  6, 0),
    ("donk",     "green",  4,  2,  5, 4),
    ("ropz",     "green",  2,  5,  7, 0),
    ("m0NESY",   "cyan",   2,  3,  4, 0),
    ("sh1ro",    "green",  2,  4,  6, 0),
    ("molodoy",  "white",  2,  3,  4, 0),
    ("flameZ",   "cyan",   2,  6,  5, 0),
    ("frozen",   "green",  4,  3,  4, 4),
    ("KSCERATO", "cyan",   4,  2,  4, 4),
    ("Spinx",    "green",  2,  6,  7, 0),
    ("Twistzz",  "green",  4,  3,  5, 0),
    ("mezii",    "cyan",   4,  3,  4, 4),
    ("Senzu",    "green",  4,  2,  5, 4),
    ("XANTARES", "green",  4,  9, 11, 0),
    ("YEKINDAR", "green",  4,  2,  5, 4),
    ("xertioN",  "blue",   4,  4,  6, 4),
    ("torzsi",   "green",  2,  5,  8, 0),
    ("NiKo",     "green",  4,  3,  5, 0),
    ("iM",       "cyan",   2,  6,  6, 0),
    ("b1t",      "green",  4,  2,  4, 4),
]

CELL = 48
SHEET_COLS = 5
SHEET_W = 256                        # power-of-two: GoldSrc HUD sprite loader
SHEET_H = 256                        # trazi 2^n dimenzije (240x192 nije se ucitavao)

T_BG = 255  # transparent index for ALPHATEST
T_OUTLINE = 1
T_COLOR = 0


def write_spr(path, width, height, frames, fmt, palette, spr_type=2):
    """Write a GoldSrc SPR v2 file. frames = list of (origin_x, origin_y, w, h, pixels bytes)."""
    radius = math.hypot(width / 2.0, height / 2.0)
    hdr = struct.pack("<4siiifiiifih",
                      b"IDSP", 2, spr_type, fmt, radius,
                      width, height, len(frames), 0.0, 1, 256)
    assert len(hdr) == 42, len(hdr)
    pal = bytearray(256 * 3)
    for i, (r, g, b) in enumerate(palette):
        pal[i * 3:i * 3 + 3] = bytes((r & 255, g & 255, b & 255))
    out = bytearray(hdr)
    out += pal
    for (ox, oy, fw, fh, pixels) in frames:
        assert len(pixels) == fw * fh, (len(pixels), fw, fh)
        out += struct.pack("<iiiii", 0, ox, oy, fw, fh)
        out += pixels
    with open(path, "wb") as f:
        f.write(out)


# ---------------------------------------------------------------------------
# Crosshair rasterizer (ALPHATEST: 255 transparent, 1 black outline, 0 color)
# ---------------------------------------------------------------------------
def build_crosshair_pixels(thickness, gap, length, dot, size=CELL):
    c = size // 2
    px = bytearray([T_BG]) * (size * size)
    half = thickness // 2

    def rect(x0, y0, x1, y1, val):
        x0 = max(0, int(x0)); y0 = max(0, int(y0))
        x1 = min(size, int(x1)); y1 = min(size, int(y1))
        for y in range(y0, y1):
            row = y * size
            for x in range(x0, x1):
                px[row + x] = val

    def circle(cx, cy, r, val):
        r2 = r * r
        for y in range(int(cy - r - 1), int(cy + r + 2)):
            for x in range(int(cx - r - 1), int(cx + r + 2)):
                if 0 <= x < size and 0 <= y < size:
                    dx = (x + 0.5) - cx
                    dy = (y + 0.5) - cy
                    if dx * dx + dy * dy <= r2:
                        px[y * size + x] = val

    def arms(outline):
        o = 1 if outline else 0
        # top arm
        rect(c - half - o, c - gap - length - o, c + half + o, c - gap + o, T_OUTLINE if outline else -1)
        rect(c - half - o, c + gap - o, c + half + o, c + gap + length + o, T_OUTLINE if outline else -1)
        rect(c - gap - length - o, c - half - o, c - gap + o, c + half + o, T_OUTLINE if outline else -1)
        rect(c + gap - o, c - half - o, c + gap + length + o, c + half + o, T_OUTLINE if outline else -1)

    # 1) outline pass (expanded rects + outline dot)
    arms(True)
    if dot:
        circle(c, c, dot / 2.0 + 1.0, T_OUTLINE)
    # 2) color pass
    rect(c - half, c - gap - length, c + half, c - gap, T_COLOR)
    rect(c - half, c + gap, c + half, c + gap + length, T_COLOR)
    rect(c - gap - length, c - half, c - gap, c + half, T_COLOR)
    rect(c + gap, c - half, c + gap + length, c + half, T_COLOR)
    if dot:
        circle(c, c, dot / 2.0, T_COLOR)
    return px


HUD_MANIFEST_TEMPLATE = """\
14
weapon\t\t\t320 320hud1\t0\t208\t80\t20
weapon_s\t\t320 320hud1\t0\t228\t80\t20
ammo\t\t\t320 640hud7\t120\t72\t24\t24
crosshair\t\t320 {spr}\t{x}\t{y}\t{w}\t{h}
autoaim\t\t\t320 {spr}\t{x}\t{y}\t{w}\t{h}
zoom\t\t\t320 {spr}\t{x}\t{y}\t{w}\t{h}
zoom_autoaim\t\t320 {spr}\t{x}\t{y}\t{w}\t{h}
weapon\t\t\t640 640hud2\t0\t90  170\t45
weapon_s\t\t\t640 640hud5\t0\t90  170\t45
ammo\t\t\t640 640hud7\t120\t72\t24\t24
crosshair\t\t640 {spr}\t{x}\t{y}\t{w}\t{h}
autoaim\t\t\t640 {spr}\t{x}\t{y}\t{w}\t{h}
zoom\t\t\t640 {spr}\t{x}\t{y}\t{w}\t{h}
zoom_autoaim\t\t640 {spr}\t{x}\t{y}\t{w}\t{h}
"""


HUD_MANIFEST_MOLO_TEMPLATE = """\
14
weapon\t\t\t320 csgo_hud/molo_w\t0\t0\t80\t20
weapon_s\t\t320 csgo_hud/molo_w\t0\t0\t80\t20
ammo\t\t\t320 640hud7\t72\t96\t24\t24
crosshair\t\t320 {spr}\t{x}\t{y}\t{w}\t{h}
autoaim\t\t\t320 {spr}\t{x}\t{y}\t{w}\t{h}
zoom\t\t\t320 {spr}\t{x}\t{y}\t{w}\t{h}
zoom_autoaim\t\t320 {spr}\t{x}\t{y}\t{w}\t{h}
weapon\t\t\t640 csgo_hud/molo_w_hd\t0\t0\t170\t45
weapon_s\t\t640 csgo_hud/molo_w_hd\t0\t0\t170\t45
ammo\t\t\t640 640hud7\t72\t96\t24\t24
crosshair\t\t640 {spr}\t{x}\t{y}\t{w}\t{h}
autoaim\t\t\t640 {spr}\t{x}\t{y}\t{w}\t{h}
zoom\t\t\t640 {spr}\t{x}\t{y}\t{w}\t{h}
zoom_autoaim\t\t640 {spr}\t{x}\t{y}\t{w}\t{h}
"""


HUD_MANIFEST_HE_TEMPLATE = """\
14
weapon\t\t\t320 320hud1\t80\t200\t80\t20
weapon_s\t\t320 320hud1\t80\t220\t80\t20
ammo\t\t\t320 640hud7\t72\t96\t24\t24
crosshair\t\t320 {spr}\t{x}\t{y}\t{w}\t{h}
autoaim\t\t\t320 {spr}\t{x}\t{y}\t{w}\t{h}
zoom\t\t\t320 {spr}\t{x}\t{y}\t{w}\t{h}
zoom_autoaim\t\t320 {spr}\t{x}\t{y}\t{w}\t{h}
weapon\t\t\t640 640hud3\t0\t45\t170\t45
weapon_s\t\t640 640hud6\t0\t45\t170\t45
ammo\t\t\t640 640hud7\t72\t96\t24\t24
crosshair\t\t640 {spr}\t{x}\t{y}\t{w}\t{h}
autoaim\t\t\t640 {spr}\t{x}\t{y}\t{w}\t{h}
zoom\t\t\t640 {spr}\t{x}\t{y}\t{w}\t{h}
zoom_autoaim\t\t640 {spr}\t{x}\t{y}\t{w}\t{h}
"""


def gen_molotov_icon_pixels(w, h):
    """Pixel-art Molotov bottle (tilted horizontal bottle + rag + flame) for HUD."""
    # colors are palette indices; 255 = transparent (ALPHATEST)
    OUTLINE = 1
    BOTTLE = 2
    BOTTLE_HI = 3
    BOTTLE_DK = 10
    LABEL = 4
    LABEL_RED = 5
    RAG = 6
    RAG_DK = 11
    FLAME_OUT = 7
    FLAME_MID = 8
    FLAME_CORE = 9

    def in_rrect(lx, ly, x0, y0, x1, y1, r, grow=0.0):
        x0 -= grow; y0 -= grow; x1 += grow; y1 += grow; r += grow
        if r < 0.01:
            r = 0.01
        cx = (x0 + x1) * 0.5; cy = (y0 + y1) * 0.5
        hx = (x1 - x0) * 0.5 - r; hy = (y1 - y0) * 0.5 - r
        if hx < 0.0: hx = 0.0
        if hy < 0.0: hy = 0.0
        dx = abs(lx - cx) - hx
        dy = abs(ly - cy) - hy
        if dx < 0.0: dx = 0.0
        if dy < 0.0: dy = 0.0
        return dx * dx + dy * dy <= r * r

    def in_circle(lx, ly, cx, cy, r, grow=0.0):
        rr = r + grow
        dx = lx - cx; dy = ly - cy
        return dx * dx + dy * dy <= rr * rr

    flame_out = ((64.0, 10.0, 4.4), (67.5, 7.6, 3.5), (69.0, 12.1, 3.4),
                 (72.0, 9.6, 2.8), (66.0, 5.2, 2.2), (73.2, 13.0, 2.1))
    flame_mid = ((64.2, 10.1, 2.9), (67.8, 8.0, 2.3), (69.0, 11.8, 2.1),
                 (71.6, 9.8, 1.6))
    flame_core = ((64.2, 10.1, 1.5), (66.4, 8.7, 1.0))

    def shape(lx, ly, grow=0.0):
        if in_rrect(lx, ly, 11.0, 4.6, 47.5, 15.4, 2.6, grow):
            return "body"
        if in_rrect(lx, ly, 46.5, 7.2, 55.5, 12.8, 1.3, grow):
            return "neck"
        if in_rrect(lx, ly, 53.8, 5.0, 61.0, 15.0, 1.6, grow):
            return "rag"
        for (cx, cy, r) in flame_out:
            if in_circle(lx, ly, cx, cy, r, grow):
                return "flame"
        return None

    px = bytearray([255]) * (w * h)
    for y in range(h):
        for x in range(w):
            lx = (x + 0.5) * 80.0 / w
            ly = (y + 0.5) * 20.0 / h
            kind = shape(lx, ly, 0.0)
            if kind is None:
                if shape(lx, ly, 0.85) is not None:
                    px[y * w + x] = OUTLINE
                continue

            col = None
            # flame layers (drawn on top of rag/neck)
            if any(in_circle(lx, ly, cx, cy, r) for (cx, cy, r) in flame_core):
                col = FLAME_CORE
            elif any(in_circle(lx, ly, cx, cy, r) for (cx, cy, r) in flame_mid):
                col = FLAME_MID
            elif kind == "flame":
                col = FLAME_OUT

            if col is None and kind == "rag":
                col = RAG_DK if (int(ly * 2) % 2 == 0 or lx > 59.4) else RAG
            elif col is None and kind == "neck":
                col = BOTTLE_DK if ly < 8.6 or ly > 11.6 else BOTTLE
            elif col is None and kind == "body":
                # label + red stripe on bottle
                if in_rrect(lx, ly, 19.5, 6.8, 35.5, 13.8, 1.1):
                    if 26.0 <= lx <= 29.2:
                        col = LABEL_RED
                    elif 30.4 <= lx <= 33.8 and 9.0 <= ly <= 11.4:
                        col = LABEL_RED
                    else:
                        col = LABEL
                elif ly <= 6.8 and lx <= 43.5:
                    col = BOTTLE_HI
                elif ly >= 13.8:
                    col = BOTTLE_DK
                else:
                    col = BOTTLE

            if col is None:
                col = FLAME_OUT
            px[y * w + x] = col
    return bytes(px)


def gen_molotov_hud():
    """Generate custom Molotov HUD weapon icons (320 + 640 resolution)."""
    os.makedirs(HUD_DIR, exist_ok=True)
    pal = [(0, 0, 0)] * 256
    pal[1] = (18, 14, 10)
    pal[2] = (112, 64, 28)
    pal[3] = (170, 118, 62)
    pal[4] = (232, 216, 178)
    pal[5] = (176, 46, 34)
    pal[6] = (154, 152, 162)
    pal[7] = (255, 118, 28)
    pal[8] = (255, 205, 62)
    pal[9] = (255, 247, 200)
    pal[10] = (74, 40, 18)
    pal[11] = (98, 96, 108)
    paths = []
    for (name, w, h) in (("molo_w.spr", 80, 20), ("molo_w_hd.spr", 170, 45)):
        px = gen_molotov_icon_pixels(w, h)
        path = os.path.join(HUD_DIR, name)
        write_spr(path, w, h, [(-w // 2, h // 2, w, h, px)], FMT_ALPHATEST, pal, spr_type=2)
        paths.append(path)
    return paths


def gen_crosshairs():
    """
    Covert-style HUD crosshairs (works on vanilla CS 1.6 clients, no client mod):
      - 8 color sprite sheets sprites/csgo_xh/sheet_<color>.spr (240x192, ALPHATEST):
        5x4 grid of 48x48 cells, one cell per pro style.
      - 160 HUD manifests sprites/csgo_xh/m<NN>_<color>.txt (weapon_*.txt layout)
        whose "zoom"/"zoom_autoaim" element points at the style's cell. The plugin
        sends WeaponList with the manifest name and keeps client FOV at 89 so the
        client draws the zoom sprite (our crosshair) at screen center.
    """
    os.makedirs(XH_DIR, exist_ok=True)
    # wipe previous crosshair files (c_*.spr env_sprite era, sNN_*.spr, old txt/ztmp)
    for pat in ("*.spr", "*.txt", "*.ztmp"):
        for p in glob.glob(os.path.join(XH_DIR, pat)):
            os.remove(p)

    style_cells = []
    for si, (name, color, thick, gap, length, dot) in enumerate(STYLES):
        cell = build_crosshair_pixels(thick, gap, length, dot, CELL)
        col_i = si % SHEET_COLS
        row_i = si // SHEET_COLS
        style_cells.append((col_i * CELL, row_i * CELL, cell))

    for col in COLORS:
        pal = [(0, 0, 0)] * 256
        pal[T_COLOR] = COLOR_RGB[col]
        pal[T_OUTLINE] = (0, 0, 0)
        pal[T_BG] = (64, 64, 64)
        sheet = bytearray([T_BG]) * (SHEET_W * SHEET_H)
        for (cx, cy, cell) in style_cells:
            for y in range(CELL):
                src = y * CELL
                dst = (cy + y) * SHEET_W + cx
                sheet[dst:dst + CELL] = cell[src:src + CELL]
        path = os.path.join(XH_DIR, "sheet_%s.spr" % col)
        write_spr(path, SHEET_W, SHEET_H,
                  [(-SHEET_W // 2, SHEET_H // 2, SHEET_W, SHEET_H, bytes(sheet))],
                  FMT_ALPHATEST, pal)
        # manifests for every style in this color
        for si, (cx, cy, _cell) in enumerate(style_cells):
            params = dict(spr="csgo_xh/sheet_%s" % col, x=cx, y=cy, w=CELL, h=CELL)
            # v7 sufiks forsira klijente da skinu novu (14-line, 320+640 zoom)
            # verziju manifesta umesto starog kesiranog fajla iz cstrike_downloads.
            mpath = os.path.join(XH_DIR, "m%02d_%s_v7.txt" % (si + 1, col))
            with open(mpath, "w", encoding="ascii", newline="\r\n") as f:
                f.write(HUD_MANIFEST_TEMPLATE.format(**params))
            # Molotov HUD manifest (isti crosshair + posebna slika Molotova)
            mpath_molo = os.path.join(XH_DIR, "m%02d_%s_v7_molo.txt" % (si + 1, col))
            with open(mpath_molo, "w", encoding="ascii", newline="\r\n") as f:
                f.write(HUD_MANIFEST_MOLO_TEMPLATE.format(**params))
            # HE manifest (stock HE GRENADE panel umesto generic PRIMARY)
            mpath_he = os.path.join(XH_DIR, "m%02d_%s_v7_he.txt" % (si + 1, col))
            with open(mpath_he, "w", encoding="ascii", newline="\r\n") as f:
                f.write(HUD_MANIFEST_HE_TEMPLATE.format(**params))
    return len(COLORS) * len(STYLES)


def gen_crosshair_manifest_files_count():
    return len(COLORS) * len(STYLES)


# ---------------------------------------------------------------------------
# Smoke sprites (INDEXALPHA: palette[255] = white, pixel index = alpha 0..255)
# ---------------------------------------------------------------------------
def smoothstep(a, b, x):
    if a == b:
        return 0.0 if x < a else 1.0
    t = (x - a) / (b - a)
    t = 0.0 if t < 0.0 else (1.0 if t > 1.0 else t)
    return t * t * (3.0 - 2.0 * t)


class ValueNoise:
    """Tileable-ish value noise on a small random lattice with smooth interpolation."""

    def __init__(self, grid, seed):
        rng = random.Random(seed)
        self.g = grid
        self.v = [[rng.random() for _ in range(grid)] for _ in range(grid)]

    def sample(self, u, v):
        # u, v in [0,1) -> maps to lattice
        g = self.g
        x = (u % 1.0) * g
        y = (v % 1.0) * g
        x0 = int(x) % g; y0 = int(y) % g
        x1 = (x0 + 1) % g; y1 = (y0 + 1) % g
        fx = x - int(x); fy = y - int(y)
        fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy)
        a = self.v[y0][x0] * (1 - fx) + self.v[y0][x1] * fx
        b = self.v[y1][x0] * (1 - fx) + self.v[y1][x1] * fx
        return a * (1 - fy) + b * fy


def gen_smoke_frame(size, t, seed, variant=0):
    """One frame of a cyclic (t in [0,1)) puffy cloud; returns bytes of alpha values."""
    cx = cy = size / 2.0
    rng = random.Random(seed * 7919 + variant * 104729)
    # 7 ring puffs (lumpy silhouette) + 3 inner puffs (dense core)
    puffs = []
    for i in range(10):
        if i < 7:
            ang = i * (2 * math.pi / 7.0) + rng.uniform(-0.32, 0.32)
            rad = rng.uniform(0.46, 0.68) * (size * 0.5)
            sigma = rng.uniform(0.14, 0.19) * size
            weight = rng.uniform(0.60, 0.78)
            spin = rng.choice([-1, 1]) * rng.uniform(0.05, 0.14)
        else:
            ang = rng.uniform(0, 2 * math.pi)
            rad = rng.uniform(0.05, 0.20) * (size * 0.5)
            sigma = rng.uniform(0.18, 0.24) * size
            weight = rng.uniform(0.45, 0.58)
            spin = rng.choice([-1, 1]) * rng.uniform(0.04, 0.10)
        breath = rng.uniform(0.05, 0.13)
        phase = rng.uniform(0, 2 * math.pi)
        puffs.append((ang, rad, sigma, weight, spin, breath, phase))
    w2 = 2 * math.pi * t
    placed = []
    for (ang, rad, sigma, weight, spin, breath, phase) in puffs:
        a = ang + spin * w2
        r = rad * (1.0 + breath * math.sin(w2 + phase))
        placed.append((cx + math.cos(a) * r, cy + math.sin(a) * r, sigma, weight))
    n1 = ValueNoise(5, seed + 11)
    n2 = ValueNoise(9, seed + 29)
    n3 = ValueNoise(4, seed + 53)
    n4 = ValueNoise(4, seed + 71)
    drift_u = 0.07 * math.sin(w2)
    drift_v = 0.07 * math.cos(w2)
    inv2s2 = [(px_, py_, 1.0 / (2.0 * s * s), w) for (px_, py_, s, w) in placed]
    out = bytearray(size * size)
    R = size * 0.5
    for y in range(size):
        for x in range(size):
            fx = x + 0.5; fy = y + 0.5
            dx = fx - cx; dy = fy - cy
            rn = math.hypot(dx, dy) / R
            if rn > 1.04:
                continue
            u = fx / size; v = fy / size
            n_a = n1.sample(u * 1.0 + drift_u * 0.5, v * 1.0 + drift_v * 0.5)
            n_b = n2.sample(u * 2.0 - drift_u, v * 2.0 - drift_v)
            n_c = n3.sample(u * 1.0 + 0.3 + drift_u * 0.3, v * 1.0 + 0.7 + drift_v * 0.3)
            n_d = n4.sample(u * 1.0 + 0.6 - drift_u * 0.3, v * 1.0 + 0.1 - drift_v * 0.3)
            # warped sample coordinates -> wispy, non-circular edges
            wfx = fx + (n_c - 0.5) * 9.0
            wfy = fy + (n_d - 0.5) * 9.0
            trans = 1.0
            for (px_, py_, k, w) in inv2s2:
                ddx = wfx - px_; ddy = wfy - py_
                trans *= (1.0 - min(0.92, w * math.exp(-(ddx * ddx + ddy * ddy) * k)))
            alpha = (1.0 - trans)
            # internal texture (soft billow, animated)
            billow = 1.0 - abs(2.0 * n_b - 1.0)
            alpha *= (0.74 + 0.40 * (billow - 0.5) + 0.22 * (n_a - 0.5))
            alpha *= smoothstep(1.0, 0.80, rn)
            out[y * size + x] = int(max(0.0, min(1.0, alpha)) * 240.0 + 0.5)
    return bytes(out)


def gen_smoke():
    pal = [(0, 0, 0)] * 256
    pal[255] = (255, 255, 255)  # tinted by pev_rendercolor on env_sprite
    size = 128
    frames = []
    nframes = 8
    for f in range(nframes):
        px = gen_smoke_frame(size, f / float(nframes), seed=1337)
        frames.append((-size // 2, size // 2, size, size, px))
    path = os.path.join(SPRITES, "csgo_smoke.spr")
    write_spr(path, size, size, frames, FMT_INDEXALPHA, pal, spr_type=2)
    return path


def gen_hole_frame(size=64):
    """Soft irregular wisp for bullet holes (alpha only)."""
    cx = cy = size / 2.0
    rng = random.Random(24601)
    puffs = []
    for i in range(5):
        ang = rng.uniform(0, 2 * math.pi)
        rad = rng.uniform(0.02, 0.24) * size
        sigma = rng.uniform(0.16, 0.24) * size
        w = rng.uniform(0.6, 1.0)
        puffs.append((cx + math.cos(ang) * rad, cy + math.sin(ang) * rad, 1.0 / (2.0 * sigma * sigma), w))
    n1 = ValueNoise(9, 777)
    out = bytearray(size * size)
    R = size * 0.5
    for y in range(size):
        for x in range(size):
            fx = x + 0.5; fy = y + 0.5
            rn = math.hypot(fx - cx, fy - cy) / R
            if rn > 1.0:
                continue
            dens = 0.0
            for (px_, py_, k, w) in puffs:
                ddx = fx - px_; ddy = fy - py_
                dens += w * math.exp(-(ddx * ddx + ddy * ddy) * k)
            tex = n1.sample(fx / size * 2.0, fy / size * 2.0)
            dens *= (0.65 + 0.6 * tex)
            dens *= smoothstep(0.98, 0.6, rn)
            out[y * size + x] = int(max(0.0, min(1.0, dens * 0.85)) * 255.0 + 0.5)
    return bytes(out)


def gen_hole():
    pal = [(0, 0, 0)] * 255 + [(255, 255, 255)]
    px = gen_hole_frame(64)
    path = os.path.join(SPRITES, "smoke_hole.spr")
    write_spr(path, 64, 64, [(-32, 32, 64, 64, px)], FMT_INDEXALPHA, pal, spr_type=2)
    return path


def gen_dot():
    """Soft white ADDITIVE glow dot (used by csgo_spray trainer as a guide dot)."""
    size = 32
    c = (size - 1) / 2.0
    px = bytearray(size * size)
    for y in range(size):
        for x in range(size):
            d = math.hypot(x - c, y - c) / (size / 2.0)
            v = max(0.0, 1.0 - d)
            v = v * v * (3 - 2 * v)          # smooth falloff
            px[y * size + x] = int(v * 255.0 + 0.5)
    pal = [(i, i, i) for i in range(256)]    # additive: grey = brightness
    path = os.path.join(SPRITES, "csgo_dot.spr")
    write_spr(path, size, size, [(-16, 16, size, size, bytes(px))], FMT_ADDITIVE, pal, spr_type=2)
    return path


# ---------------------------------------------------------------------------
# Cleanup of legacy broken assets
# ---------------------------------------------------------------------------
def cleanup_legacy():
    removed = 0
    patterns = [
        os.path.join(SPRITES, "csgo_crosshair_*.spr"),
        os.path.join(SPRITES, "csgo_crosshair_*.spr.ztmp"),
    ]
    for pat in patterns:
        for p in glob.glob(pat):
            try:
                os.remove(p)
                removed += 1
            except OSError as e:
                print("warn: could not remove %s: %s" % (p, e), file=sys.stderr)
    for p in glob.glob(os.path.join(XH_DIR, "*.ztmp")) + [os.path.join(SPRITES, "csgo_smoke.spr.ztmp"),
                                                          os.path.join(SPRITES, "smoke_hole.spr.ztmp")]:
        if os.path.exists(p):
            try:
                os.remove(p); removed += 1
            except OSError:
                pass
    return removed


# ---------------------------------------------------------------------------
# Optional PNG previews (stdlib only)
# ---------------------------------------------------------------------------
def write_png(path, w, h, rgba):
    import zlib

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw += rgba[y * w * 4:(y + 1) * w * 4]
    data = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + \
           chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(data)


def preview_crosshairs(outdir):
    os.makedirs(outdir, exist_ok=True)
    scale = 4
    tile_c = CELL * scale + 8
    cols = SHEET_COLS
    rows = (len(STYLES) + cols - 1) // cols
    W = cols * tile_c; H = rows * tile_c
    canvas = bytearray([32, 34, 38, 255] * (W * H))

    def blit(tile, tw, th, ox, oy):
        for y in range(th):
            for x in range(tw):
                di = ((oy + y) * W + (ox + x)) * 4
                si = (y * tw + x) * 4
                canvas[di:di + 4] = tile[si:si + 4]

    for si, (name, color, thick, gap, length, dot) in enumerate(STYLES):
        px = build_crosshair_pixels(thick, gap, length, dot)
        col = COLOR_RGB[color]
        tile = bytearray(CELL * scale * CELL * scale * 4)
        for y in range(CELL):
            for x in range(CELL):
                v = px[y * CELL + x]
                if v == T_BG:
                    rgb = (58, 62, 70)
                elif v == T_OUTLINE:
                    rgb = (0, 0, 0)
                else:
                    rgb = col
                for dy in range(scale):
                    for dx in range(scale):
                        ti = (((y * scale + dy) * CELL * scale) + (x * scale + dx)) * 4
                        tile[ti:ti + 4] = bytes((rgb[0], rgb[1], rgb[2], 255))
        ox = (si % cols) * tile_c + 4
        oy = (si // cols) * tile_c + 4
        blit(tile, CELL * scale, CELL * scale, ox, oy)
    write_png(os.path.join(outdir, "crosshairs_preview.png"), W, H, canvas)

    # smoke preview: 4 frames side by side composited on a checker-ish dark background
    nframes = 8
    size = 128
    Wp = nframes * size; Hp = size
    bg = bytearray()
    for y in range(Hp):
        for x in range(Wp):
            c = 70 if ((x // 16 + y // 16) % 2 == 0) else 54
            bg += bytes((c, c + 4, c + 8, 255))
    for f in range(nframes):
        px = gen_smoke_frame(size, f / float(nframes), seed=1337)
        for y in range(size):
            for x in range(size):
                a = px[y * size + x] / 255.0
                di = (y * Wp + f * size + x) * 4
                r, g, b = 190, 192, 198
                bg[di] = int(bg[di] * (1 - a) + r * a)
                bg[di + 1] = int(bg[di + 1] * (1 - a) + g * a)
                bg[di + 2] = int(bg[di + 2] * (1 - a) + b * a)
    write_png(os.path.join(outdir, "smoke_preview.png"), Wp, Hp, bg)

    # hole preview
    hp = gen_hole_frame(64)
    W2 = 64 * 2; H2 = 64 * 2
    bg2 = bytearray([40, 42, 46, 255] * (W2 * H2))
    for y in range(64):
        for x in range(64):
            a = hp[y * 64 + x] / 255.0
            for dy in range(2):
                for dx in range(2):
                    di = ((y * 2 + dy) * W2 + (x * 2 + dx)) * 4
                    bg2[di] = int(40 * (1 - a) + 200 * a)
                    bg2[di + 1] = int(42 * (1 - a) + 202 * a)
                    bg2[di + 2] = int(46 * (1 - a) + 208 * a)
    write_png(os.path.join(outdir, "smoke_hole_preview.png"), W2, H2, bg2)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--preview", default="", help="directory for PNG previews")
    args = ap.parse_args()

    removed = cleanup_legacy()
    n = gen_crosshairs()
    molo_icons = gen_molotov_hud()
    smoke_path = gen_smoke()
    hole_path = gen_hole()
    dot_path = gen_dot()
    # remove stale ztmp for regenerated files
    for p in [smoke_path + ".ztmp", hole_path + ".ztmp", dot_path + ".ztmp"]:
        if os.path.exists(p):
            os.remove(p)
    print("removed legacy files:", removed)
    print("HUD crosshair manifests written:", n, "(%d colors x %d styles) ->" % (len(COLORS), len(STYLES)), XH_DIR)
    print("HUD Molotov manifests written:", n, "(__molo variants)")
    print("Molotov HUD sprites:", ", ".join(molo_icons))
    print("smoke sprite:", smoke_path)
    print("hole sprite:", hole_path)
    if args.preview:
        preview_crosshairs(args.preview)
        print("previews ->", args.preview)


if __name__ == "__main__":
    main()
