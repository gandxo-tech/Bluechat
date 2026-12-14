#!/usr/bin/env python3
"""Dessine l'icone Bluechat (PNG) sans dependance externe.

Reproduit la maison : fond noir, grille fine, double losange bleu, pastille rouge.
Sort les icones Android dans android/app/src/main/res/mipmap-*.

Usage : python3 tool/make_icons.py
"""

import math
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "android", "app", "src", "main", "res")

BASE = (7, 12, 23)
WHITE = (244, 247, 251)
BLUE = (31, 85, 242)
BLUE_SOFT = (124, 163, 255)
RED = (222, 51, 36)


def write_png(path, width, height, rgba):
    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)
        raw += rgba[y * stride : (y + 1) * stride]

    def chunk(tag, data):
        out = struct.pack(">I", len(data)) + tag + data
        return out + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as handle:
        handle.write(png)


def cov(d):
    """Couverture douce a partir d'une distance signee en pixels."""
    if d <= -0.5:
        return 1.0
    if d >= 0.5:
        return 0.0
    return 0.5 - d


def sdf_rrect(px, py, cx, cy, hw, hh, r):
    dx = abs(px - cx) - (hw - r)
    dy = abs(py - cy) - (hh - r)
    outside = math.hypot(max(dx, 0.0), max(dy, 0.0))
    inside = min(max(dx, dy), 0.0)
    return outside + inside - r


def sdf_segment(px, py, ax, ay, bx, by, width):
    vx, vy = bx - ax, by - ay
    wx, wy = px - ax, py - ay
    length2 = vx * vx + vy * vy
    t = 0.0 if length2 == 0 else max(0.0, min(1.0, (wx * vx + wy * vy) / length2))
    return math.hypot(px - (ax + t * vx), py - (ay + t * vy)) - width / 2


def sdf_diamond(px, py, cx, cy, hw, hh):
    # Distance approchee au losange |x|/hw + |y|/hh = 1.
    return (abs(px - cx) * hh + abs(py - cy) * hw - hw * hh) / math.hypot(hw, hh)


def sdf_circle(px, py, cx, cy, r):
    return math.hypot(px - cx, py - cy) - r


class Canvas:
    def __init__(self, size):
        self.size = size
        self.data = [0.0] * (size * size * 4)

    def blend(self, index, color, alpha):
        if alpha <= 0.0:
            return
        if alpha > 1.0:
            alpha = 1.0
        data = self.data
        da = data[index + 3]
        out_a = alpha + da * (1.0 - alpha)
        if out_a <= 0.0:
            return
        for channel in range(3):
            sc = color[channel] / 255.0
            dc = data[index + channel]
            data[index + channel] = (sc * alpha + dc * da * (1.0 - alpha)) / out_a
        data[index + 3] = out_a

    def rgba(self):
        out = bytearray(self.size * self.size * 4)
        for i in range(self.size * self.size):
            out[i * 4 + 0] = int(round(min(1.0, max(0.0, self.data[i * 4])) * 255))
            out[i * 4 + 1] = int(round(min(1.0, max(0.0, self.data[i * 4 + 1])) * 255))
            out[i * 4 + 2] = int(round(min(1.0, max(0.0, self.data[i * 4 + 2])) * 255))
            out[i * 4 + 3] = int(round(min(1.0, max(0.0, self.data[i * 4 + 3])) * 255))
        return out


def render(size, with_background, unit_ratio):
    canvas = Canvas(size)
    s = float(size)
    cx = cy = s / 2.0

    for y in range(size):
        for x in range(size):
            px = x + 0.5
            py = y + 0.5
            index = (y * size + x) * 4

            if with_background:
                a = cov(sdf_rrect(px, py, cx, cy, s / 2.0, s / 2.0, s * 0.225))
                canvas.blend(index, BASE, a)
                if a > 0.0:
                    # Grille fine.
                    step = s * 0.072
                    gx = min(px % step, step - (px % step))
                    gy = min(py % step, step - (py % step))
                    grid = max(0.0, 1.0 - gx) * 0.055 + max(0.0, 1.0 - gy) * 0.055
                    if grid > 0.0:
                        canvas.blend(index, WHITE, min(0.09, grid) * a)

            unit = s * unit_ratio
            # Ligne verticale qui traverse les deux losanges.
            a = cov(sdf_segment(px, py, cx, cy - unit, cx, cy + unit, unit * 0.14))
            canvas.blend(index, BLUE, a * 0.55)

            # Losange haut : contour clair.
            d = sdf_diamond(px, py, cx, cy - unit * 0.5, unit * 0.62, unit * 0.5)
            canvas.blend(index, BLUE_SOFT, cov(abs(d) - unit * 0.045))

            # Losange bas : contour bleu + remplissage.
            a = cov(sdf_diamond(px, py, cx, cy + unit * 0.5, unit * 0.62, unit * 0.5))
            canvas.blend(index, BLUE, a * 0.30)
            canvas.blend(index, BLUE, cov(abs(d) - unit * 0.045) * 0.0)
            d = sdf_diamond(px, py, cx, cy + unit * 0.5, unit * 0.62, unit * 0.5)
            canvas.blend(index, BLUE_SOFT, cov(abs(d) - unit * 0.045))

            # Deux points aux extremites.
            canvas.blend(index, BLUE_SOFT, cov(sdf_circle(px, py, cx, cy - unit, unit * 0.1)))
            canvas.blend(index, BLUE_SOFT, cov(sdf_circle(px, py, cx, cy + unit, unit * 0.1)))

            # Pastille rouge, signature de la maison.
            canvas.blend(
                index,
                RED,
                cov(sdf_circle(px, py, cx + unit * 0.92, cy - unit * 0.92, unit * 0.125)),
            )

    return canvas.rgba()


def downsample(rgba, src, dst):
    if src == dst:
        return rgba
    scale = src / dst
    out = bytearray(dst * dst * 4)
    for y in range(dst):
        y0 = int(y * scale)
        y1 = max(y0 + 1, int((y + 1) * scale))
        for x in range(dst):
            x0 = int(x * scale)
            x1 = max(x0 + 1, int((x + 1) * scale))
            r = g = b = a = 0.0
            count = 0
            for sy in range(y0, min(y1, src)):
                base = (sy * src) * 4
                for sx in range(x0, min(x1, src)):
                    i = base + sx * 4
                    sa = rgba[i + 3] / 255.0
                    r += rgba[i] * sa
                    g += rgba[i + 1] * sa
                    b += rgba[i + 2] * sa
                    a += sa
                    count += 1
            index = (y * dst + x) * 4
            if a > 0.0:
                out[index] = int(round(min(255, r / a)))
                out[index + 1] = int(round(min(255, g / a)))
                out[index + 2] = int(round(min(255, b / a)))
                out[index + 3] = int(round(min(255, a / count * 255)))
            else:
                out[index + 3] = 0
    return bytes(out)


def main():
    master = 512

    icon_master = render(master, True, 0.32)
    front_master = render(master, False, 0.235)

    densities = {
        "mdpi": (48, 108),
        "hdpi": (72, 162),
        "xhdpi": (96, 216),
        "xxhdpi": (144, 324),
        "xxxhdpi": (192, 432),
    }

    for folder, (icon_size, front_size) in densities.items():
        target = os.path.join(RES, "mipmap-" + folder)
        write_png(
            os.path.join(target, "ic_launcher.png"),
            icon_size,
            icon_size,
            downsample(icon_master, master, icon_size),
        )
        write_png(
            os.path.join(target, "ic_launcher_foreground.png"),
            front_size,
            front_size,
            downsample(front_master, master, front_size),
        )

    big = os.path.join(ROOT, "assets", "icon", "bluechat-1024.png")
    write_png(big, 1024, 1024, downsample(icon_master, master, 1024))
    print("icones ecrites :", big)


if __name__ == "__main__":
    main()
