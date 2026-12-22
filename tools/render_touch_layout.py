#!/usr/bin/env python3
"""Draws a flat preview of the HOTZONE touch controls (the same constants as
game/touch_controls.gd) at phone size 1600x720 (20:9). Pure Python, no
libraries: it is a layout diagram for review, not a game screenshot.
Usage: python3 tools/render_touch_layout.py [out.png]
"""
import math
import sys
import zlib
import struct

W, H = 1600, 720
# Copied from game/touch_controls.gd (DEFAULT_BUTTONS, STICK_HINT, radii).
JOYSTICK_RADIUS_H = 0.17
KNOB_RADIUS_H = 0.050
STICK_HINT = (0.30, 0.70)
DEFAULT_BUTTONS = [
    {"id": "fire", "icon": "fire", "pos": (0.30, 0.30), "radius": 0.090, "tint": (0.86, 0.25, 0.18), "fire": True},
    {"id": "aim", "icon": "aim", "pos": (0.505, 0.255), "radius": 0.063, "tint": (0.22, 0.46, 0.78)},
    {"id": "jump", "icon": "jump", "pos": (0.095, 0.115), "radius": 0.068, "tint": (0.30, 0.34, 0.40)},
    {"id": "crouch", "icon": "crouch", "pos": (0.285, 0.105), "radius": 0.055, "tint": (0.30, 0.34, 0.40)},
    {"id": "reload", "icon": "reload", "pos": (0.115, 0.335), "radius": 0.052, "tint": (0.30, 0.34, 0.40)},
    {"id": "swap", "icon": "swap", "pos": (0.385, 0.520), "radius": 0.052, "tint": (0.30, 0.34, 0.40)},
    {"id": "grenade", "icon": "grenade", "pos": (0.115, 0.560), "radius": 0.052, "tint": (0.34, 0.36, 0.24)},
    {"id": "knife", "icon": "knife", "pos": (0.545, 0.475), "radius": 0.050, "tint": (0.30, 0.34, 0.40)},
    {"id": "fire_l", "icon": "fire", "pos": (1.58, 0.55), "radius": 0.070, "tint": (0.86, 0.25, 0.18), "fire": True},
]

buf = bytearray(W * H * 3)


def clamp(v, lo=0.0, hi=1.0):
    return lo if v < lo else hi if v > hi else v


def put(x, y, rgb, a):
    if a <= 0.0 or x < 0 or y < 0 or x >= W or y >= H:
        return
    a = min(a, 1.0)
    i = (y * W + x) * 3
    for k in range(3):
        buf[i + k] = int(buf[i + k] * (1.0 - a) + rgb[k] * 255.0 * a + 0.5)


def bbox(x0, y0, x1, y1):
    return (max(0, int(math.floor(x0))), max(0, int(math.floor(y0))),
            min(W - 1, int(math.ceil(x1))), min(H - 1, int(math.ceil(y1))))


def rect_fill(x0, y0, x1, y1, col, a, radius=0.0):
    for y in range(int(y0), int(math.ceil(y1))):
        for x in range(int(x0), int(math.ceil(x1))):
            px, py = x + 0.5, y + 0.5
            if radius > 0.0:
                dx = max(x0 + radius - px, 0.0, px - (x1 - radius))
                dy = max(y0 + radius - py, 0.0, py - (y1 - radius))
                if dx * dx + dy * dy > radius * radius:
                    continue
            put(x, y, col, a)


def disc(cx, cy, r, col, a):
    for y in range(*[bbox(cx - r - 1, cy - r - 1, cx + r + 1, cy + r + 1)[i] for i in (1, 3)]):
        for x in range(*[bbox(cx - r - 1, cy - r - 1, cx + r + 1, cy + r + 1)[i] for i in (0, 2)]):
            d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
            cov = clamp(r - d + 0.5)
            if cov > 0.0:
                put(x, y, col, a * cov)


def ring(cx, cy, r, w, col, a, a0=None, a1=None):
    x0, y0, x1, y1 = bbox(cx - r - w, cy - r - w, cx + r + w, cy + r + w)
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            d = math.hypot(dx, dy)
            cov = clamp(w * 0.5 - abs(d - r) + 0.5)
            if cov <= 0.0:
                continue
            if a0 is not None:
                ang = math.atan2(dy, dx)
                rel = (ang - a0) % (2.0 * math.pi)
                span = (a1 - a0) % (2.0 * math.pi)
                if rel > span:
                    continue
            put(x, y, col, a * cov)


def line(p0, p1, w, col, a):
    x0, y0 = p0
    x1, y1 = p1
    xa, ya, xb, yb = bbox(min(x0, x1) - w - 1, min(y0, y1) - w - 1, max(x0, x1) + w + 1, max(y0, y1) + w + 1)
    dx, dy = x1 - x0, y1 - y0
    ll = dx * dx + dy * dy
    for y in range(ya, yb + 1):
        for x in range(xa, xb + 1):
            px, py = x + 0.5 - x0, y + 0.5 - y0
            t = 0.0 if ll == 0.0 else clamp((px * dx + py * dy) / ll)
            d = math.hypot(px - dx * t, py - dy * t)
            cov = clamp(w * 0.5 - d + 0.5)
            if cov > 0.0:
                put(x, y, col, a * cov)


def poly(points, col, a):
    ys = [p[1] for p in points]
    xs = [p[0] for p in points]
    y0, y1 = int(math.floor(min(ys))), int(math.ceil(max(ys)))
    for y in range(y0, y1):
        for sub in range(3):
            sy = y + (sub + 0.5) / 3.0
            hits = []
            n = len(points)
            for i in range(n):
                ax, ay = points[i]
                bx, by = points[(i + 1) % n]
                if (ay <= sy < by) or (by <= sy < ay):
                    hits.append(ax + (sy - ay) / (by - ay) * (bx - ax))
            hits.sort()
            for i in range(0, len(hits) - 1, 2):
                for x in range(int(math.floor(hits[i])), int(math.ceil(hits[i + 1]))):
                    cx = x + 0.5
                    cov = clamp(min(cx - hits[i], hits[i + 1] - cx) + 0.5)
                    if cov > 0.0:
                        put(x, y, col, a * cov / 3.0 * 3.0 / 3.0)


def P(c, s, pts):
    return [(c[0] + p[0] * s, c[1] + p[1] * s) for p in pts]


def polyline(c, s, pts, w, col, a):
    pp = P(c, s, pts)
    for i in range(len(pp) - 1):
        line(pp[i], pp[i + 1], w, col, a)


def icon(name, c, s, col, a=0.95):
    w = max(2.0, s * 0.11)
    if name == "fire":
        poly(P(c, s, [(0.0, -0.92), (0.26, -0.52), (0.26, 0.62), (0.16, 0.82), (-0.16, 0.82), (-0.26, 0.62), (-0.26, -0.52)]), col, a)
        polyline(c, s, [(-0.26, 0.44), (0.26, 0.44)], w * 0.8, (0.0, 0.0, 0.0), 0.38)
        polyline(c, s, [(0.0, -0.62), (0.0, 0.30)], w * 0.7, (0.0, 0.0, 0.0), 0.25)
    elif name == "aim":
        ring(c[0], c[1], s * 0.60, w * 1.1, col, a)
        for d in [(1, 0), (-1, 0), (0, 1), (0, -1)]:
            polyline(c, s, [(d[0] * 0.62, d[1] * 0.62), (d[0] * 0.98, d[1] * 0.98)], w * 1.1, col, a)
        disc(c[0], c[1], s * 0.13, col, a)
    elif name == "jump":
        polyline(c, s, [(-0.55, 0.14), (0.0, -0.46), (0.55, 0.14)], w * 1.35, col, a)
        polyline(c, s, [(-0.60, 0.62), (0.60, 0.62)], w * 1.35, col, a)
    elif name == "sprint":
        polyline(c, s, [(-0.50, -0.14), (0.0, -0.64), (0.50, -0.14)], w * 1.3, col, a)
        polyline(c, s, [(-0.50, 0.36), (0.0, -0.14), (0.50, 0.36)], w * 1.3, col, a)
    elif name == "crouch":
        polyline(c, s, [(-0.55, -0.46), (0.0, 0.08), (0.55, -0.46)], w * 1.35, col, a)
        polyline(c, s, [(-0.60, 0.62), (0.60, 0.62)], w * 1.35, col, a)
    elif name == "reload":
        r = s * 0.56
        a0, a1 = -math.pi * 0.85, math.pi * 0.35
        ring(c[0], c[1], r, w * 1.15, col, a, a0, a1)
        nrm = (math.cos(a1), math.sin(a1))
        tng = (-math.sin(a1), math.cos(a1))
        pos = (c[0] + nrm[0] * r, c[1] + nrm[1] * r)
        poly([(pos[0] + tng[0] * s * 0.36, pos[1] + tng[1] * s * 0.36),
              (pos[0] - tng[0] * s * 0.06 + nrm[0] * s * 0.30, pos[1] - tng[1] * s * 0.06 + nrm[1] * s * 0.30),
              (pos[0] - tng[0] * s * 0.06 - nrm[0] * s * 0.30, pos[1] - tng[1] * s * 0.06 - nrm[1] * s * 0.30)], col, a)
    elif name == "swap":
        polyline(c, s, [(-0.62, -0.26), (0.52, -0.26)], w * 1.2, col, a)
        poly(P(c, s, [(0.84, -0.26), (0.44, -0.56), (0.44, 0.04)]), col, a)
        polyline(c, s, [(0.62, 0.30), (-0.52, 0.30)], w * 1.2, col, a)
        poly(P(c, s, [(-0.84, 0.30), (-0.44, 0.60), (-0.44, 0.0)]), col, a)
    elif name == "grenade":
        disc(c[0], c[1] + s * 0.22, s * 0.44, col, a)
        poly(P(c, s, [(-0.17, -0.22), (0.17, -0.22), (0.17, -0.42), (-0.17, -0.42)]), col, a)
        polyline(c, s, [(0.0, -0.42), (0.0, -0.62), (0.36, -0.62), (0.50, -0.40)], w * 1.1, col, a)
    elif name == "knife":
        poly(P(c, s, [(0.10, -0.20), (0.55, -0.17), (0.95, 0.04), (0.55, 0.24), (0.10, 0.24)]), col, a)
        polyline(c, s, [(-0.86, 0.06), (-0.02, 0.06)], w * 2.5, col, a)
        polyline(c, s, [(-0.02, -0.30), (-0.02, 0.36)], w * 1.5, col, a)


def mix(a, b, t):
    return tuple(a[i] * (1.0 - t) + b[i] * t for i in range(3))


def draw():
    # Background: dark stand-in for the first-person view.
    for y in range(H):
        t = y / (H - 1)
        top = (0.16, 0.22, 0.30) if y < H * 0.52 else (0.30, 0.26, 0.20)
        col = mix(top, (0.55, 0.48, 0.38), clamp((t - 0.52) * 1.6))
        for x in range(W):
            put(x, y, col, 1.0)
    # HUD: top score panel, health, ammo, weapon chips, kill feed, pause.
    rect_fill(W / 2 - 190, 10, W / 2 + 190, 70, (0.04, 0.05, 0.07), 0.72, 12)
    rect_fill(W / 2 - 60, 24, W / 2 + 60, 56, (0.96, 0.95, 0.9), 0.85, 6)
    rect_fill(W / 2 - 165, 28, W / 2 - 75, 52, (0.35, 0.62, 0.95), 0.9, 5)
    rect_fill(W / 2 + 75, 28, W / 2 + 165, 52, (0.95, 0.42, 0.38), 0.9, 5)
    # Health (moved up clear of the joystick).
    rect_fill(36, H - 436, 150, H - 398, (0.92, 0.96, 0.92), 0.85, 6)
    rect_fill(36, H - 396, 336, H - 374, (0.02, 0.03, 0.04), 0.6, 5)
    rect_fill(36, H - 396, 282, H - 374, (0.36, 0.8, 0.46), 0.95, 5)
    # Ammo + weapon name (right, above the button cluster).
    rect_fill(W - 190, H - 548, W - 24, H - 496, (0.96, 0.95, 0.9), 0.85, 6)
    rect_fill(W - 300, H - 492, W - 24, H - 466, (0.86, 0.86, 0.82), 0.75, 5)
    # Weapon chips (tap to switch).
    for i in range(2):
        x0 = W / 2 - 170 + i * 160
        rect_fill(x0, H - 62, x0 + 150, H - 14, (0.08, 0.09, 0.11), 0.62, 8)
        rect_fill(x0 + 14, H - 46, x0 + 136, H - 30, (1.0, 0.93, 0.7) if i == 0 else (0.8, 0.8, 0.8), 0.8, 5)
    # Kill feed: three short rows.
    for i in range(3):
        y = 96 + i * 28
        rect_fill(W - 430, y, W - 18, y + 16, (0.9, 0.9, 0.86), 0.5, 5)
    # Pause button.
    rect_fill(W - 96, 12, W - 18, 84, (0.08, 0.09, 0.11), 0.62, 8)
    for dx in (-9, 9):
        rect_fill(W - 57 + dx - 3, 33, W - 57 + dx + 3, 63, (0.9, 0.9, 0.88), 0.9, 2)
    # Crosshair.
    cx, cy = W / 2, H / 2
    for (x0, y0, x1, y1) in [(cx - 1.5, cy - 15, cx + 1.5, cy - 7), (cx - 1.5, cy + 7, cx + 1.5, cy + 15),
                             (cx - 15, cy - 1.5, cx - 7, cy + 1.5), (cx + 7, cy - 1.5, cx + 15, cy + 1.5),
                             (cx - 1.5, cy - 1.5, cx + 1.5, cy + 1.5)]:
        rect_fill(x0, y0, x1, y1, (1.0, 1.0, 1.0), 0.92)

    # Floating stick hint.
    hx, hy = STICK_HINT[0] * H, STICK_HINT[1] * H
    idle = JOYSTICK_RADIUS_H * H * 0.84
    disc(hx, hy, idle, (0.02, 0.03, 0.05), 0.22)
    ring(hx, hy, idle, 2.0, (1.0, 1.0, 1.0), 0.26)
    ring(hx, hy, idle + 0.012 * H, 3.5, (1.0, 0.74, 0.3), 0.55, -math.pi * 0.5 - 0.30, -math.pi * 0.5 + 0.30)
    icon("sprint", (hx, hy - idle + 0.040 * H), idle * 0.14, (1.0, 1.0, 1.0), 0.5)
    disc(hx, hy, KNOB_RADIUS_H * H * 0.9, (0.75, 0.80, 0.86), 0.28)
    ring(hx, hy, KNOB_RADIUS_H * H * 0.9, 2.0, (1.0, 1.0, 1.0), 0.40)

    # Buttons.
    for b in DEFAULT_BUTTONS:
        c = (W - b["pos"][0] * H, H - b["pos"][1] * H)
        r = b["radius"] * H
        tint = b["tint"]
        disc(c[0], c[1] + r * 0.05 + 2.0, r + 1.5, (0.0, 0.0, 0.0), 0.28)
        disc(c[0], c[1], r, mix(tint, (0.02, 0.03, 0.05), 0.45), 0.50)
        ring(c[0], c[1], r - 1.5, 3.0 if b.get("fire") else 2.2, (1.0, 1.0, 1.0), 0.42)
        if b.get("fire"):
            ring(c[0], c[1], r * 0.84, 1.6, (1.0, 1.0, 1.0), 0.16)
        icon(b["icon"], c, r * (0.50 if b.get("fire") else 0.60), (1.0, 1.0, 1.0), 0.86)


def write_png(path):
    raw = bytearray()
    for y in range(H):
        raw.append(0)
        raw.extend(buf[y * W * 3:(y + 1) * W * 3])

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else "docs/previews/touch_layout_1600x720.png"
    draw()
    write_png(out)
    print("wrote", out)
