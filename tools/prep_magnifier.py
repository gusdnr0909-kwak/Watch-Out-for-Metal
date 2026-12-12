#!/usr/bin/env python3
"""Turn the user's magnifier picture into the in-game tool image.

The glass in the source picture is opaque blue. In the game the glass must let
the patient show through, so pixels inside the glass circle become a faint
tint (highlights stay brighter). The picture is then cropped and scaled so the
glass radius matches the in-game lens radius, and the lens centre and radius
in the output image are printed for scripts/work/magnifier.gd.

usage: prep_magnifier.py source.png out.png [lens_radius_px]
"""
import sys

from PIL import Image


def main():
    src, out = sys.argv[1], sys.argv[2]
    lens_r = float(sys.argv[3]) if len(sys.argv) > 3 else 92.0
    im = Image.open(src).convert("RGBA")
    px = im.load()
    w, h = im.size
    # glass = bright blue pixels
    blue = [(x, y) for y in range(0, h, 2) for x in range(0, w, 2)
            if px[x, y][3] > 128 and px[x, y][2] > 200 and px[x, y][2] - px[x, y][0] > 60]
    x0, x1 = min(p[0] for p in blue), max(p[0] for p in blue)
    y0, y1 = min(p[1] for p in blue), max(p[1] for p in blue)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    gr = max(x1 - x0, y1 - y0) / 2
    for y in range(h):
        for x in range(w):
            if (x - cx) ** 2 + (y - cy) ** 2 > (gr + 2) ** 2:
                continue
            r, g, b, a = px[x, y]
            if a < 128:
                continue
            if min(r, g, b) > 215:          # white highlight streaks
                px[x, y] = (255, 255, 255, 120)
            elif b > 130 and b - r > 40:    # blue glass
                px[x, y] = (150, 210, 250, 34)
    box = im.getchannel("A").point(lambda v: 255 if v > 20 else 0).getbbox()
    im = im.crop(box)
    sc = lens_r / gr
    im = im.resize((round(im.width * sc), round(im.height * sc)), Image.BOX)
    im.save(out)
    print("size %dx%d lens_center (%.1f, %.1f) lens_r %.1f" % (
        im.width, im.height, (cx - box[0]) * sc, (cy - box[1]) * sc, lens_r))
    dock_mark(im, out.replace(".png", "_dock.png"))


DOCK_PAD = 14


def dock_mark(im, out):
    """Board mark where the magnifier rests: the tool's own outline (glass filled in),
    slightly larger than the tool, with a darker rim. White pixels, alpha only; the board tints it.
    The image is DOCK_PAD px larger than the tool on every side (scripts/work/board.gd)."""
    from PIL import ImageChops, ImageFilter
    a = im.getchannel("A").point(lambda v: 255 if v > 20 else 0)
    big = Image.new("L", (im.width + DOCK_PAD * 2, im.height + DOCK_PAD * 2), 0)
    big.paste(a, (DOCK_PAD, DOCK_PAD))
    shape = big.filter(ImageFilter.MaxFilter(17))                 # grow 8 px
    inner = shape.filter(ImageFilter.MinFilter(13))               # rim = 6 px
    rim = ImageChops.subtract(shape, inner)
    alpha = ImageChops.add(shape.point(lambda v: 110 if v else 0), rim.point(lambda v: 145 if v else 0))
    mark = Image.new("RGBA", big.size, (255, 255, 255, 0))
    mark.putalpha(alpha)
    mark.save(out)
    print("dock mark", out, mark.size)


if __name__ == "__main__":
    main()
