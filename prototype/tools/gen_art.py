"""Generates the prototype's pixel art: a 16x16 tileset, item icons and a player sprite sheet.

All art is drawn here, pixel by pixel, in original colours. Output (in prototype/art/):
  tiles.png    the tileset (TILE_NAMES order, 8 columns of 16x16 tiles)
  atlas.json   tile name -> [column, row] in tiles.png
  player.png   80x64 sheet: 5 columns (idle, walk A, walk B, push A, push B) x 4 rows (down, left, right, up)

Pure Python, no image library needed. Run from the project root:  python prototype/tools/gen_art.py
"""
import json
import struct
import zlib
from pathlib import Path

OUT = Path(__file__).resolve().parents[1] / "art"
S = 16  # tile size in pixels
COLS = 8


def hexc(h, a=255):
    h = h.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


class Img:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.px = [[(0, 0, 0, 0)] * w for _ in range(h)]

    def set(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[y][x] = c

    def fill(self, x, y, w, h, c):
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                self.set(xx, yy, c)

    def rect_outline(self, x, y, w, h, c):
        for xx in range(x, x + w):
            self.set(xx, y, c)
            self.set(xx, y + h - 1, c)
        for yy in range(y, y + h):
            self.set(x, yy, c)
            self.set(x + w - 1, yy, c)

    def circle(self, cx, cy, r, c):
        for y in range(cy - r, cy + r + 1):
            for x in range(cx - r, cx + r + 1):
                if (x - cx) ** 2 + (y - cy) ** 2 <= r * r + r * 0.5:
                    self.set(x, y, c)

    def ring(self, cx, cy, r, c):
        for y in range(cy - r - 1, cy + r + 2):
            for x in range(cx - r - 1, cx + r + 2):
                d = (x - cx) ** 2 + (y - cy) ** 2
                if (r - 1) ** 2 <= d <= (r + 0.5) ** 2:
                    self.set(x, y, c)

    def line(self, x0, y0, x1, y1, c, width=1):
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
        err = dx + dy
        x, y = x0, y0
        while True:
            for ox in range(width):
                for oy in range(width):
                    self.set(x + ox, y + oy, c)
            if x == x1 and y == y1:
                break
            e2 = 2 * err
            if e2 >= dy:
                err += dy
                x += sx
            if e2 <= dx:
                err += dx
                y += sy

    def poly(self, pts, c):
        ys = [p[1] for p in pts]
        for y in range(min(ys), max(ys) + 1):
            xs = []
            n = len(pts)
            for i in range(n):
                x0, y0 = pts[i]
                x1, y1 = pts[(i + 1) % n]
                if (y0 <= y < y1) or (y1 <= y < y0):
                    xs.append(x0 + (y - y0) * (x1 - x0) / (y1 - y0))
            xs.sort()
            for i in range(0, len(xs) - 1, 2):
                for x in range(int(round(xs[i])), int(round(xs[i + 1])) + 1):
                    self.set(x, y, c)

    def outline(self, c):
        # draw a 1px outline on transparent pixels that touch an opaque one
        src = [row[:] for row in self.px]
        for y in range(self.h):
            for x in range(self.w):
                if src[y][x][3] == 0:
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < self.w and 0 <= ny < self.h and src[ny][nx][3] > 0:
                            self.px[y][x] = c
                            break

    def paste(self, other, ox, oy):
        for y in range(other.h):
            for x in range(other.w):
                c = other.px[y][x]
                if c[3] > 0:
                    self.set(ox + x, oy + y, c)

    def to_png(self, path):
        raw = bytearray()
        for row in self.px:
            raw.append(0)
            for c in row:
                raw.extend(c)

        def chunk(tag, data):
            body = tag + data
            return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

        png = b"\x89PNG\r\n\x1a\n"
        png += chunk(b"IHDR", struct.pack(">IIBBBBB", self.w, self.h, 8, 6, 0, 0, 0))
        png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
        png += chunk(b"IEND", b"")
        path.write_bytes(png)


# ---- palette (original colours) ----
FLOOR = [hexc("#d8c79a"), hexc("#cfbb8b"), hexc("#e2d4a8"), hexc("#c9b586")]
GROUT = hexc("#9c8456")
SPECK = hexc("#b59f6c")
LIGHT = hexc("#f1e6c4")
WALL_TOP = hexc("#9aa7c0")
WALL_FACE = hexc("#4b5470")
WALL_DARK = hexc("#343b52")
MORTAR = hexc("#262c40")
OUTLINE = hexc("#171217")
GATE_FRAME = hexc("#7a4a35")
GATE_BAR = hexc("#2a1c18")
PLATE_RING = hexc("#3d6fd0")
PLATE_IN = hexc("#8fc0ff")
EXIT = hexc("#fff27a")
EXIT_D = hexc("#f2c94c")
WOOD = hexc("#b87a3e")
WOOD_D = hexc("#6e4420")
WOOD_L = hexc("#d99a58")
NAIL = hexc("#3a2410")
GREEN_EDGE = hexc("#7ddc6a")
GOLD = hexc("#e8b23a")
GOLD_D = hexc("#8a5a1a")
GOLD_L = hexc("#ffd766")
LOCK = hexc("#f5f0d0")
STONE = hexc("#8a8f9c")
STONE_L = hexc("#b5bac6")
STONE_D = hexc("#555a66")
VINE = hexc("#3c9446")
VINE_D = hexc("#22602c")
VINE_L = hexc("#6cc26a")
LOG = hexc("#8b5a2b")
LOG_D = hexc("#553416")
LOG_R = hexc("#b98a52")
BENCH = hexc("#7a4f2a")
BENCH_T = hexc("#a8733f")
BOARD = hexc("#6b5aa8")
BOARD_EDGE = hexc("#c8c0ff")
SLOT = hexc("#3c3370")
TUNIC = hexc("#3f9e5a")
TUNIC_D = hexc("#256b3a")
SKIN = hexc("#f6d2aa")
HAT = hexc("#2a7a46")
HAT_D = hexc("#1d5530")
BOOT = hexc("#4a3320")
EYE = hexc("#1a1420")
STEEL = hexc("#b0b6c4")
STEEL_D = hexc("#6f7787")
HANDLE = hexc("#6a4220")
PYRE = hexc("#f77f26")
PYRE_L = hexc("#fff3a0")
BLADE = hexc("#d5dbe6")


def floor_tile(variant):
    t = Img(S, S)
    base = FLOOR[variant % len(FLOOR)]
    t.fill(0, 0, S, S, base)
    # soft top-left highlight and bottom-right shade
    t.fill(0, 0, S, 1, LIGHT)
    t.fill(0, S - 1, S, 1, GROUT)
    t.fill(S - 1, 0, 1, S, GROUT)
    # speckles that differ per variant
    seed = [(3, 4), (11, 9), (6, 12), (13, 3), (9, 6)]
    for i, (x, y) in enumerate(seed):
        if (i + variant) % 3 == 0:
            t.set(x, y, SPECK)
    if variant == 3:
        # hairline crack
        t.line(4, 5, 7, 8, GROUT)
        t.line(7, 8, 9, 8, GROUT)
    return t


def wall_face_tile(dark=False):
    t = Img(S, S)
    face = WALL_DARK if dark else WALL_FACE
    t.fill(0, 0, S, S, face)
    if not dark:
        t.fill(0, 0, S, 4, WALL_TOP)
        t.fill(0, 4, S, 1, MORTAR)
    # brick courses
    for y in (8, 13):
        t.fill(0, y, S, 1, MORTAR)
    for y, offset in ((5, 0), (9, 8), (14, 4)):
        for x in range(offset, S, 8):
            t.fill(x, y, 1, 4 if y == 5 else 4, MORTAR)
    t.fill(0, S - 1, S, 1, OUTLINE)
    return t


def gate_tile(bag=False):
    t = floor_tile(0)
    t.fill(1, 2, S - 2, S - 4, GATE_FRAME)
    t.fill(2, 3, S - 4, S - 6, GATE_BAR)
    for x in (5, 8, 11):
        t.fill(x, 3, 1, S - 6, GATE_FRAME)
    if bag:
        t.fill(6, 7, 4, 3, BOARD_EDGE)
    return t


def plate_tile():
    t = floor_tile(1)
    t.ring(8, 8, 5, PLATE_RING)
    t.circle(8, 8, 2, PLATE_IN)
    return t


def exit_tile():
    t = floor_tile(2)
    t.circle(8, 8, 6, EXIT_D)
    t.circle(8, 8, 4, EXIT)
    t.circle(7, 7, 1, LIGHT)
    return t


def crate_tile(on_plate=False):
    t = Img(S, S)
    t.fill(2, 2, 12, 12, WOOD)
    t.fill(2, 2, 12, 1, WOOD_L)
    t.fill(2, 5, 12, 1, WOOD_D)
    t.fill(2, 10, 12, 1, WOOD_D)
    t.fill(2, 13, 12, 1, WOOD_D)
    for x, y in ((3, 3), (12, 3), (3, 12), (12, 12)):
        t.set(x, y, NAIL)
    t.rect_outline(2, 2, 12, 12, OUTLINE if not on_plate else GREEN_EDGE)
    return t


def chest_tile(opened=False):
    t = Img(S, S)
    body = STONE_D if opened else GOLD
    lid = STONE if opened else GOLD_L
    t.fill(2, 6, 12, 8, body)
    t.fill(2, 3, 12, 4, lid)
    t.fill(2, 9, 12, 1, GOLD_D if not opened else STONE_D)
    t.fill(7, 7, 2, 3, LOCK)
    t.rect_outline(2, 3, 12, 11, OUTLINE)
    return t


def floor_with(prop):
    t = floor_tile(0)
    t.paste(prop, 0, 0)
    return t


def boulder_tile():
    p = Img(S, S)
    p.circle(8, 9, 6, STONE)
    p.circle(6, 7, 2, STONE_L)
    p.line(10, 12, 13, 9, STONE_D, 1)
    p.line(5, 11, 9, 9, STONE_D, 1)
    p.outline(OUTLINE)
    return floor_with(p)


def vine_tile():
    p = Img(S, S)
    p.circle(5, 9, 3, VINE)
    p.circle(10, 7, 3, VINE)
    p.circle(8, 11, 3, VINE)
    p.set(4, 8, VINE_L)
    p.set(9, 6, VINE_L)
    p.set(7, 10, VINE_D)
    p.set(11, 9, VINE_D)
    p.outline(VINE_D)
    return floor_with(p)


def log_tile():
    p = Img(S, S)
    p.fill(1, 6, 13, 6, LOG)
    p.fill(1, 11, 13, 1, LOG_D)
    p.fill(1, 6, 13, 1, LOG_R)
    p.circle(13, 9, 3, LOG_R)
    p.set(13, 9, LOG_D)
    p.outline(OUTLINE)
    return floor_with(p)


def bench_tile():
    p = Img(S, S)
    p.fill(1, 5, 14, 3, BENCH_T)
    p.fill(2, 8, 2, 6, BENCH)
    p.fill(12, 8, 2, 6, BENCH)
    p.fill(5, 2, 3, 2, STEEL)
    p.fill(10, 2, 2, 2, GOLD)
    p.outline(OUTLINE)
    return floor_with(p)


def bagboard_tile():
    p = Img(S, S)
    p.fill(1, 2, 14, 12, BOARD)
    p.rect_outline(1, 2, 14, 12, BOARD_EDGE)
    for x in (3, 7, 11):
        p.fill(x, 6, 3, 3, SLOT)
    p.set(4, 6, BOARD_EDGE)
    return floor_with(p)


def icon_shaft():
    t = Img(S, S)
    t.line(3, 13, 13, 3, HANDLE, 2)
    t.line(5, 10, 8, 7, LOG_R, 1)
    t.outline(OUTLINE)
    return t


def icon_head():
    t = Img(S, S)
    t.poly([(2, 8), (9, 4), (14, 8), (9, 12)], STEEL)
    t.line(4, 8, 12, 8, STEEL_D, 1)
    t.outline(OUTLINE)
    return t


def icon_rope():
    t = Img(S, S)
    t.ring(8, 8, 5, LOG_R)
    t.ring(8, 8, 2, LOG)
    t.outline(OUTLINE)
    return t


def icon_pyre():
    t = Img(S, S)
    t.poly([(8, 2), (13, 8), (8, 14), (3, 8)], PYRE)
    t.poly([(8, 5), (10, 8), (8, 11), (6, 8)], PYRE_L)
    t.outline(OUTLINE)
    return t


def icon_hammer():
    t = Img(S, S)
    t.line(7, 14, 7, 6, HANDLE, 2)
    t.fill(3, 2, 10, 5, STEEL)
    t.fill(3, 6, 10, 1, STEEL_D)
    t.outline(OUTLINE)
    return t


def icon_saw():
    t = Img(S, S)
    t.fill(1, 6, 13, 4, BLADE)
    for x in range(1, 13, 2):
        t.set(x, 10, BLADE)
    t.fill(12, 3, 3, 4, HANDLE)
    t.outline(OUTLINE)
    return t


def icon_cutter():
    t = Img(S, S)
    t.line(2, 2, 12, 12, BLADE, 2)
    t.line(14, 2, 4, 12, BLADE, 2)
    t.set(8, 8, OUTLINE)
    t.circle(4, 13, 2, VINE)
    t.circle(12, 13, 2, VINE)
    t.outline(OUTLINE)
    return t


# ---- player sprite ----

def player_frame(direction, step, pushing):
    """direction: down, left, right, up. step: -1, 0, 1 leg offset. pushing: arms forward."""
    p = Img(S, S)
    # boots and legs
    p.fill(5 + step, 13, 2, 2, BOOT)
    p.fill(9 - step, 13, 2, 2, BOOT)
    # tunic
    p.fill(4, 8, 8, 6, TUNIC)
    p.fill(4, 8, 8, 1, TUNIC_D)
    p.fill(4, 12, 8, 1, TUNIC_D)
    # arms
    if pushing:
        if direction == "left":
            p.fill(1, 9, 3, 2, SKIN)
        elif direction == "right":
            p.fill(12, 9, 3, 2, SKIN)
        else:
            p.fill(4, 9, 8, 2, TUNIC_D)
    else:
        p.fill(3, 9, 1, 3, TUNIC_D)
        p.fill(12, 9, 1, 3, TUNIC_D)
    # head
    p.circle(8, 5, 4, SKIN)
    # hat (covers the top of the head)
    p.fill(4, 1, 8, 3, HAT)
    p.fill(3, 3, 10, 1, HAT_D)
    if direction != "up":
        if direction == "down":
            p.set(6, 6, EYE)
            p.set(10, 6, EYE)
        elif direction == "left":
            p.set(5, 6, EYE)
        elif direction == "right":
            p.set(11, 6, EYE)
    else:
        p.fill(4, 3, 8, 3, HAT_D)
    p.outline(OUTLINE)
    return p


def build_player():
    sheet = Img(S * 5, S * 4)
    dirs = ["down", "left", "right", "up"]
    for row, d in enumerate(dirs):
        frames = [
            (0, False),
            (-1, False),
            (1, False),
            (0, True),
            (0, True),
        ]
        for col, (step, pushing) in enumerate(frames):
            f = player_frame(d, step, pushing)
            sheet.paste(f, col * S, row * S)
    return sheet


TILES = [
    ("floor0", lambda: floor_tile(0)),
    ("floor1", lambda: floor_tile(1)),
    ("floor2", lambda: floor_tile(2)),
    ("floor3", lambda: floor_tile(3)),
    ("wall_face", lambda: wall_face_tile(False)),
    ("wall_block", lambda: wall_face_tile(True)),
    ("gate", lambda: gate_tile(False)),
    ("bagdoor", lambda: gate_tile(True)),
    ("plate", plate_tile),
    ("exit", exit_tile),
    ("crate", lambda: crate_tile(False)),
    ("crate_on", lambda: crate_tile(True)),
    ("chest", lambda: chest_tile(False)),
    ("chest_open", lambda: chest_tile(True)),
    ("boulder", boulder_tile),
    ("vine", vine_tile),
    ("log", log_tile),
    ("bench", bench_tile),
    ("bagboard", bagboard_tile),
    ("icon_shaft", icon_shaft),
    ("icon_head", icon_head),
    ("icon_rope", icon_rope),
    ("icon_pyre", icon_pyre),
    ("icon_hammer", icon_hammer),
    ("icon_saw", icon_saw),
    ("icon_cutter", icon_cutter),
]


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    rows = (len(TILES) + COLS - 1) // COLS
    sheet = Img(COLS * S, rows * S)
    atlas = {}
    for i, (name, make) in enumerate(TILES):
        col, row = i % COLS, i // COLS
        sheet.paste(make(), col * S, row * S)
        atlas[name] = [col, row]
    sheet.to_png(OUT / "tiles.png")
    (OUT / "atlas.json").write_text(json.dumps(atlas, indent=1), encoding="utf-8")
    build_player().to_png(OUT / "player.png")
    print(f"wrote {len(TILES)} tiles to {OUT / 'tiles.png'}, and player.png")


if __name__ == "__main__":
    main()
