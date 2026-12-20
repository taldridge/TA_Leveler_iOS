#!/usr/bin/env python3
"""Generate the TA Leveler app icon (1024x1024 PNG, no alpha).

The board's 19-LED display on black: 12 outer + 6 inner red
radial LEDs plus centre, top LED amber as the north pointer.
Pure stdlib so CI can regenerate it; the PNG itself is not
committed (binary pushes are not available to the agent).
"""
import math, os, struct, zlib

S = 1024
BG = (5, 5, 8)
RED = (255, 45, 35)
AMBER = (255, 176, 0)
leds = []  # (x, y, r, color)
cx = cy = S / 2
for i in range(12):
    a = -math.pi / 2 + i * math.pi / 6
    leds.append((cx + 360 * math.cos(a), cy + 360 * math.sin(a), 62,
                 AMBER if i == 0 else RED))
for i in range(6):
    a = -math.pi / 2 + i * math.pi / 3
    leds.append((cx + 185 * math.cos(a), cy + 185 * math.sin(a), 54, RED))
leds.append((cx, cy, 58, RED))

rows = []
for y in range(S):
    row = bytearray()
    for x in range(S):
        r, g, b = BG
        for lx, ly, lr, col in leds:
            d2 = (x - lx) ** 2 + (y - ly) ** 2
            if d2 < lr * lr:
                # radial falloff: bright core, softer rim
                t = 1 - 0.45 * (d2 / (lr * lr))
                r = min(255, int(col[0] * t) + 40)
                g = min(255, int(col[1] * t) + 12)
                b = min(255, int(col[2] * t) + 12)
                break
            glow = lr * 1.9
            if d2 < glow * glow:
                t = 0.16 * (1 - math.sqrt(d2) / glow)
                r = min(255, r + int(col[0] * t))
                g = min(255, g + int(col[1] * t))
                b = min(255, b + int(col[2] * t))
        row += bytes((r, g, b))
    rows.append(b"\x00" + bytes(row))
raw = b"".join(rows)

def chunk(tag, data):
    c = struct.pack(">I", len(data)) + tag + data
    return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

png = (b"\x89PNG\r\n\x1a\n"
       + chunk(b"IHDR", struct.pack(">IIBBBBB", S, S, 8, 2, 0, 0, 0))
       + chunk(b"IDAT", zlib.compress(raw, 6))
       + chunk(b"IEND", b""))
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..",
                   "TALeveler", "Assets.xcassets",
                   "AppIcon.appiconset", "Icon-1024.png")
os.makedirs(os.path.dirname(out), exist_ok=True)
with open(out, "wb") as f:
    f.write(png)
print("wrote", out, len(png), "bytes")
