#!/usr/bin/env python3
"""Generate CS:GO-style floating damage digit sprites (white INDEXALPHA, tinted in-game)."""
import math, os, struct

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "hlds", "cstrike", "sprites", "csgo_dmg")
FMT_INDEXALPHA = 2

FONT = {
 '0': ["01110","10001","10011","10101","11001","10001","01110"],
 '1': ["00100","01100","00100","00100","00100","00100","01110"],
 '2': ["01110","10001","00001","00010","00100","01000","11111"],
 '3': ["11110","00001","00001","01110","00001","00001","11110"],
 '4': ["00010","00110","01010","10010","11111","00010","00010"],
 '5': ["11111","10000","10000","11110","00001","00001","11110"],
 '6': ["01110","10000","10000","11110","10001","10001","01110"],
 '7': ["11111","00001","00010","00100","01000","01000","01000"],
 '8': ["01110","10001","10001","01110","10001","10001","01110"],
 '9': ["01110","10001","10001","01111","00001","00001","01110"],
 'H': ["10001","10001","10001","11111","10001","10001","10001"],
 'S': ["01111","10000","10000","01110","00001","00001","11110"],
}

def write_spr(path, width, height, pixels, palette):
    radius = math.hypot(width / 2.0, height / 2.0)
    hdr = struct.pack("<4siiifiiifih", b"IDSP", 2, 2, FMT_INDEXALPHA, radius, width, height, 1, 0.0, 1, 256)
    pal = bytearray(256 * 3)
    for i, (r, g, b) in enumerate(palette):
        pal[i * 3:i * 3 + 3] = bytes((r & 255, g & 255, b & 255))
    frame = struct.pack("<iiiii", 0, 0, 0, width, height) + bytes(pixels)
    with open(path, "wb") as f:
        f.write(hdr + pal + frame)

def draw_glyph(buf, w, h, ch, x0, y0, scale):
    rows = FONT[ch]
    for y, row in enumerate(rows):
        for x, c in enumerate(row):
            if c == '1':
                for dy in range(scale):
                    for dx in range(scale):
                        px = x0 + x * scale + dx
                        py = y0 + y * scale + dy
                        if 0 <= px < w and 0 <= py < h:
                            buf[py * w + px] = 255

def main():
    os.makedirs(OUT, exist_ok=True)
    palette = [(0, 0, 0)] * 256
    palette[255] = (255, 255, 255)
    # digits 32x32, 5x7 font scaled 4x = 20x28 centered
    for d in "0123456789":
        w = h = 32
        buf = bytearray(w * h)
        draw_glyph(buf, w, h, d, (w - 20) // 2, (h - 28) // 2, 4)
        write_spr(os.path.join(OUT, "d%s.spr" % d), w, h, buf, palette)
    # HS 64x32, 5x7 font scaled 3x (15x21 each, 3px gap = 33x21 centered)
    w, h, s, gap = 64, 32, 3, 3
    gw = 5 * s
    total = gw * 2 + gap
    x = (w - total) // 2
    y = (h - 7 * s) // 2
    buf = bytearray(w * h)
    draw_glyph(buf, w, h, 'H', x, y, s)
    draw_glyph(buf, w, h, 'S', x + gw + gap, y, s)
    write_spr(os.path.join(OUT, "hs.spr"), w, h, buf, palette)
    print("Generated damage sprites in", OUT)

if __name__ == "__main__":
    main()
