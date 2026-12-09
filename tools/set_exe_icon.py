#!/usr/bin/env python3
"""Replace the icon images inside a Windows .exe in place (no rcedit or wine needed).

Godot 4.3 can only change the .exe file icon with rcedit on Windows. This script
walks the PE resource table itself, finds every RT_ICON image, and overwrites it
with the same size picture drawn from our brand icon. Each new image must fit in
the space of the old one, so PNG entries are re-encoded as small as possible and
BMP entries keep their exact byte size. Offsets in the file never move, so the
game data packed at the end of the .exe stays valid.

usage: set_exe_icon.py game.exe icon_source.png
"""
import io
import struct
import sys

from PIL import Image

RT_ICON = 3
RT_GROUP_ICON = 14


def u16(b, o):
    return struct.unpack_from("<H", b, o)[0]


def u32(b, o):
    return struct.unpack_from("<I", b, o)[0]


def sections(b):
    pe = u32(b, 0x3C)
    assert b[pe:pe + 4] == b"PE\0\0", "not a PE file"
    nsec = u16(b, pe + 6)
    opt_size = u16(b, pe + 20)
    opt = pe + 24
    magic = u16(b, opt)
    dd = opt + (96 if magic == 0x10B else 112)
    rsrc_rva = u32(b, dd + 2 * 8)
    secs = []
    so = opt + opt_size
    for i in range(nsec):
        s = so + i * 40
        vsize, va, rawsize, rawptr = struct.unpack_from("<IIII", b, s + 8)
        secs.append((va, max(vsize, rawsize), rawptr))
    return rsrc_rva, secs


def rva_to_off(secs, rva):
    # The embedded game data ("pck" section) has a tiny virtual size but a huge raw size,
    # so its raw range can overlap later sections. Pick the section that starts closest below the address.
    best = None
    for va, size, raw in secs:
        if va <= rva < va + size and (best is None or va > best[0]):
            best = (va, raw)
    if best is None:
        raise ValueError("rva %x outside sections" % rva)
    return best[1] + rva - best[0]


def walk(b, base, off, depth, path, out):
    """Collect (type, id, data_entry_offset) for every leaf."""
    named, ids = u16(b, off + 12), u16(b, off + 14)
    for i in range(named + ids):
        e = off + 16 + i * 8
        name, target = u32(b, e), u32(b, e + 4)
        key = name & 0x7FFFFFFF if name & 0x80000000 else name
        if target & 0x80000000:
            walk(b, base, base + (target & 0x7FFFFFFF), depth + 1, path + [key], out)
        else:
            out.append((path + [key], base + target))


def main():
    exe, src = sys.argv[1], sys.argv[2]
    b = bytearray(open(exe, "rb").read())
    rsrc_rva, secs = sections(b)
    base = rva_to_off(secs, rsrc_rva)
    leaves = []
    walk(b, base, base, 0, [], leaves)
    art = Image.open(src).convert("RGBA")
    sizes = {}
    done = 0
    for path, de in leaves:
        if path[0] != RT_ICON:
            continue
        data_rva, size = u32(b, de), u32(b, de + 4)
        off = rva_to_off(secs, data_rva)
        old = bytes(b[off:off + size])
        if old[:8] == b"\x89PNG\r\n\x1a\n":
            w, h = struct.unpack(">II", old[16:24])
            new = None
            img = art.resize((w, h), Image.LANCZOS)
            for colors in (None, 256, 128, 64, 32):
                buf = io.BytesIO()
                im = img if colors is None else img.quantize(colors, method=Image.FASTOCTREE)
                im.save(buf, "PNG", optimize=True)
                if len(buf.getvalue()) <= size:
                    new = buf.getvalue()
                    break
            if new is None:
                print("skip png %dx%d: too big" % (w, h))
                continue
        else:
            hdr, w, h2, planes, bpp = struct.unpack_from("<IiiHH", old, 0)
            h = h2 // 2
            if bpp != 32:
                print("skip bmp %dx%d %dbpp" % (w, h, bpp))
                continue
            img = art.resize((w, h), Image.LANCZOS)
            px = img.load()
            body = bytearray()
            for y in range(h - 1, -1, -1):
                for x in range(w):
                    r, g, bl, a = px[x, y]
                    body += bytes((bl, g, r, a))
            mask_row = ((w + 31) // 32) * 4
            body += bytes(mask_row * h)
            new = old[:hdr] + bytes(body)
            if len(new) != size:
                print("skip bmp %dx%d: size mismatch" % (w, h))
                continue
        b[off:off + len(new)] = new
        b[off + len(new):off + size] = bytes(size - len(new))
        struct.pack_into("<I", b, de + 4, len(new))
        sizes[path[1]] = len(new)
        done += 1
        print("icon %dx%d replaced (%d -> %d bytes)" % (w, h, size, len(new)))
    # group icon directory keeps each image's byte size too
    for path, de in leaves:
        if path[0] != RT_GROUP_ICON:
            continue
        off = rva_to_off(secs, u32(b, de))
        count = u16(b, off + 4)
        for i in range(count):
            e = off + 6 + i * 14
            icon_id = u16(b, e + 12)
            if icon_id in sizes:
                struct.pack_into("<I", b, e + 8, sizes[icon_id])
    open(exe, "wb").write(b)
    print("replaced", done, "icon images")
    if done == 0:
        sys.exit(1)


if __name__ == "__main__":
    main()
