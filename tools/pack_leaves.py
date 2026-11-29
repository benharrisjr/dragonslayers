#!/usr/bin/env python3
"""Pack the "50 dry leaf textures" set into the two atlases the fallen leaves are drawn from.

The set is 50 photographed leaves, each as three PNGs: dry_leafNN_DIFF (colour, with the leaf
cut out in alpha), dry_leafNN_NRM (normal map) and dry_leafNN_RGH (roughness). Loading 150
images to draw leaf litter would be silly, so this packs them into

    art/leaves/leaves_albedo.png   colour, alpha the outline to cut each leaf to
    art/leaves/leaves_detail.png   red and green the normal's x and y, blue the roughness

The leaves come in two widths: square images (broad leaves) and ones half as wide (narrow
leaves). The atlas is rows of slots, each CELL tall and CELL / 2 wide. Broad leaves come first
and take two slots each, narrow ones follow and take one -- so leaves.gdshader finds a leaf's
slot from its number and the count of broad leaves alone. This prints that count and the
order, for LeafField.BROAD and LeafField.LEAVES.

Dependency-free, like convert_dragon.py: PNGs are read and written with zlib.

    python3 tools/pack_leaves.py path/to/50_dry_leaf_textures
"""

import glob
import math
import os
import struct
import sys
import zlib

CELL = 256            # height of a slot in the colour atlas; a slot is half as wide
SLOTS_ACROSS = 16
DETAIL_SHRINK = 2     # the detail atlas is this many times smaller each way
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "leaves")


def read_png(path):
    """Returns (width, height, rows) with each row a list of (r, g, b, a) tuples, 0-255."""
    with open(path, "rb") as handle:
        data = handle.read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(path + " is not a PNG")
    at = 8
    packed = b""
    palette = None
    clear = None
    while at < len(data):
        length, kind = struct.unpack(">I4s", data[at:at + 8])
        body = data[at + 8:at + 8 + length]
        at += 12 + length
        if kind == b"IHDR":
            width, height, depth, colour, _, _, interlace = struct.unpack(">IIBBBBB", body)
            if depth != 8 or interlace != 0:
                raise ValueError(path + ": only 8-bit, non-interlaced PNGs are handled")
        elif kind == b"PLTE":
            palette = [tuple(body[i:i + 3]) for i in range(0, len(body), 3)]
        elif kind == b"tRNS":
            clear = body
        elif kind == b"IDAT":
            packed += body
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[colour]
    raw = zlib.decompress(packed)
    stride = width * channels
    rows = []
    before = bytearray(stride)
    at = 0
    for _ in range(height):
        kind = raw[at]
        line = bytearray(raw[at + 1:at + 1 + stride])
        at += 1 + stride
        if kind == 1:
            for i in range(channels, stride):
                line[i] = (line[i] + line[i - channels]) & 255
        elif kind == 2:
            for i in range(stride):
                line[i] = (line[i] + before[i]) & 255
        elif kind == 3:
            for i in range(stride):
                left = line[i - channels] if i >= channels else 0
                line[i] = (line[i] + ((left + before[i]) >> 1)) & 255
        elif kind == 4:
            for i in range(stride):
                left = line[i - channels] if i >= channels else 0
                up = before[i]
                corner = before[i - channels] if i >= channels else 0
                guess = left + up - corner
                by_left, by_up, by_corner = abs(guess - left), abs(guess - up), abs(guess - corner)
                if by_left <= by_up and by_left <= by_corner:
                    nearest = left
                elif by_up <= by_corner:
                    nearest = up
                else:
                    nearest = corner
                line[i] = (line[i] + nearest) & 255
        before = line
        if colour == 6:
            row = [tuple(line[i:i + 4]) for i in range(0, stride, 4)]
        elif colour == 2:
            row = [(line[i], line[i + 1], line[i + 2], 255) for i in range(0, stride, 3)]
        elif colour == 0:
            row = [(v, v, v, 255) for v in line]
        elif colour == 4:
            row = [(line[i], line[i], line[i], line[i + 1]) for i in range(0, stride, 2)]
        else:
            row = [palette[v] + ((clear[v] if clear and v < len(clear) else 255),) for v in line]
        rows.append(row)
    return width, height, rows


def write_png(path, width, height, pixels, channels):
    """`pixels` is a bytearray of width * height * channels bytes."""
    stride = width * channels
    raw = bytearray()
    for y in range(height):
        raw.append(0)
        raw += pixels[y * stride:(y + 1) * stride]

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body \
                + struct.pack(">I", zlib.crc32(kind + body) & 0xFFFFFFFF)

    with open(path, "wb") as handle:
        handle.write(b"\x89PNG\r\n\x1a\n")
        handle.write(chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8,
                6 if channels == 4 else 2, 0, 0, 0)))
        handle.write(chunk(b"IDAT", zlib.compress(bytes(raw), 9)))
        handle.write(chunk(b"IEND", b""))


def fit(image, wide, tall):
    """The image centred on a clear canvas `wide` x `tall` (cropped evenly if it is larger)."""
    width, height, rows = image
    if width == wide and height == tall:
        return rows
    out = [[(0, 0, 0, 0)] * wide for _ in range(tall)]
    left = (wide - width) // 2
    top = (tall - height) // 2
    for y in range(height):
        if not 0 <= y + top < tall:
            continue
        for x in range(width):
            if 0 <= x + left < wide:
                out[y + top][x + left] = rows[y][x]
    return out


def blocks(rows, step):
    """Yields (x, y, [pixels]) for each step x step block of `rows`."""
    for y in range(0, len(rows), step):
        for x in range(0, len(rows[0]), step):
            yield x // step, y // step, [rows[y + j][x + i] for j in range(step) for i in range(step)]


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    source = sys.argv[1]
    leaves = []
    for diffuse in sorted(glob.glob(os.path.join(source, "dry_leaf*_DIFF.png"))):
        stem = diffuse[:-len("_DIFF.png")]
        # One of the set's normal maps is named _NRM2.
        normal = (glob.glob(stem + "_NRM*.png") or [None])[0]
        rough = stem + "_RGH.png"
        if normal is None or not os.path.exists(rough):
            sys.exit("no normal or roughness map beside " + diffuse)
        leaves.append((os.path.basename(stem), diffuse, normal, rough))

    sized = []
    for name, diffuse, normal, rough in leaves:
        image = read_png(diffuse)
        # Anything wider than three quarters of its height is a broad leaf, on a square.
        sized.append((image[0] * 4 <= image[1] * 3, name, image, normal, rough))
    # Broad first; within each, in the set's own order.
    sized.sort(key=lambda leaf: (leaf[0], leaf[1]))
    broad = sum(1 for leaf in sized if not leaf[0])
    slots = broad * 2 + (len(sized) - broad)
    rows_needed = math.ceil(slots / SLOTS_ACROSS)
    half = CELL // 2
    width, height = SLOTS_ACROSS * half, rows_needed * CELL
    small = DETAIL_SHRINK
    albedo = bytearray(width * height * 4)
    detail = bytearray((width // small) * (height // small) * 3)
    # Flat and middling wherever there is no leaf.
    for i in range(0, len(detail), 3):
        detail[i], detail[i + 1], detail[i + 2] = 128, 128, 160

    slot = 0
    for narrow, name, image, normal_path, rough_path in sized:
        source_tall = image[1]
        source_wide = source_tall // 2 if narrow else source_tall
        shrink = source_tall // CELL
        if source_tall % CELL != 0:
            sys.exit(name + ": height is not a multiple of %d" % CELL)
        colour = fit(image, source_wide, source_tall)
        normal = fit(read_png(normal_path), source_wide, source_tall)
        rough = fit(read_png(rough_path), source_wide, source_tall)
        left = (slot % SLOTS_ACROSS) * half
        top = (slot // SLOTS_ACROSS) * CELL
        slot += 1 if narrow else 2

        # Colour: averaged by how much leaf is in each pixel, so no white fringe from the
        # photograph's background; pixels with no leaf at all take the leaf's mean colour, so
        # none bleeds in when the atlas is seen small either.
        total = [0.0, 0.0, 0.0, 0.0]
        cells = []
        for x, y, block in blocks(colour, shrink):
            weight = sum(p[3] for p in block)
            if weight > 0:
                rgb = [sum(p[c] * p[3] for p in block) / weight for c in range(3)]
                for c in range(3):
                    total[c] += rgb[c] * weight
                total[3] += weight
            else:
                rgb = None
            cells.append((x, y, rgb, weight / len(block)))
        mean = [total[c] / max(total[3], 1.0) for c in range(3)]
        for x, y, rgb, alpha in cells:
            at = ((top + y) * width + left + x) * 4
            rgb = rgb or mean
            albedo[at], albedo[at + 1], albedo[at + 2] = (int(round(v)) for v in rgb)
            albedo[at + 3] = int(round(alpha))

        # Normal and roughness, only where there is leaf: the maps hold junk round the edges.
        step = shrink * small
        cover = {}
        for x, y, block in blocks(colour, step):
            cover[(x, y)] = sum(p[3] for p in block) / len(block)
        rough_cells = {(x, y): sum(p[0] for p in block) / len(block) for x, y, block in blocks(rough, step)}
        for x, y, block in blocks(normal, step):
            if cover[(x, y)] < 24:
                continue
            nx = sum(p[0] for p in block) / len(block) / 127.5 - 1.0
            ny = sum(p[1] for p in block) / len(block) / 127.5 - 1.0
            nz = sum(p[2] for p in block) / len(block) / 127.5 - 1.0
            length = math.sqrt(nx * nx + ny * ny + nz * nz) or 1.0
            at = ((top // small + y) * (width // small) + left // small + x) * 3
            detail[at] = int(round((nx / length * 0.5 + 0.5) * 255))
            detail[at + 1] = int(round((ny / length * 0.5 + 0.5) * 255))
            detail[at + 2] = int(round(rough_cells[(x, y)]))
        print("%-12s %s" % (name, "narrow" if narrow else "broad"))

    os.makedirs(OUT, exist_ok=True)
    write_png(os.path.join(OUT, "leaves_albedo.png"), width, height, albedo, 4)
    write_png(os.path.join(OUT, "leaves_detail.png"), width // small, height // small, detail, 3)
    print("%d leaves, %d broad; atlas %d x %d, %d slots across" % (len(sized), broad, width,
            height, SLOTS_ACROSS))


if __name__ == "__main__":
    main()
