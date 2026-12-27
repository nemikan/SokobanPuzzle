"""Generates the prototype's pixel art: a 16x16 tileset, item icons and a player sprite sheet.

All art is drawn here, pixel by pixel, in original colours. Output (in prototype/art/):
  tiles/*.png  one 16x16 image per tile; items/*.png one per item icon
  assets.json  the map from each name to its file (see art/README.md)
  player.png   80x64 sheet: 5 columns (idle, walk A, walk B, push A, push B) x 4 rows (S, W, E, N)

Pure Python, no image library needed. Run from the project root:  python prototype/tools/gen_art.py
"""
import hashlib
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


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3)) + (255,)


class Img:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.px = [[(0, 0, 0, 0)] * w for _ in range(h)]

    def set(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[y][x] = c

    def get(self, x, y):
        return self.px[y][x] if 0 <= x < self.w and 0 <= y < self.h else (0, 0, 0, 0)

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
        # 1px outline on transparent pixels that touch an opaque one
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
FLOOR_BASE = [hexc("#d9c89c"), hexc("#d2be8f"), hexc("#dccd9f"), hexc("#cbb787"), hexc("#d6c393"), hexc("#d0bb8a")]
SPECK = hexc("#bfa872")
SPECK_L = hexc("#e9dcb4")
WALL_CAP = hexc("#a5b1c9")
WALL_TOP = hexc("#8793ae")
WALL_FACE = hexc("#4b5470")
WALL_EDGE = hexc("#6d7898")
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
GOLD = hexc("#d9a03a")
GOLD_L = hexc("#f2cb62")
GOLD_D = hexc("#7a4e14")
SILVER = hexc("#c9ced8")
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
GRASS = hexc("#7fae5a")
GRASS_D = hexc("#557a3c")
PETAL = hexc("#f2e27a")
PETAL_R = hexc("#e6707a")
PEBBLE = hexc("#9a9488")
PEBBLE_L = hexc("#c7c1b3")
PEBBLE_D = hexc("#5f5a52")
STEEL = hexc("#b0b6c4")
STEEL_D = hexc("#6f7787")
HANDLE = hexc("#6a4220")
PYRE = hexc("#f77f26")
PYRE_L = hexc("#fff3a0")
BLADE = hexc("#d5dbe6")
# player: a dark-haired traveller in a blue coat with an orange scarf
HAIR = hexc("#3b2416")
HAIR_L = hexc("#6b4428")
SKIN = hexc("#f2c9a0")
SKIN_D = hexc("#d9a77c")
EYE = hexc("#1a1420")
COAT = hexc("#3f5f8f")
COAT_L = hexc("#6f8fbf")
COAT_D = hexc("#2a4166")
SCARF = hexc("#e0792a")
PANTS = hexc("#2d2f3f")
BOOT = hexc("#4a3320")
BELT = hexc("#2b1d12")


def floor_tile(variant):
    t = Img(S, S)
    base = FLOOR_BASE[variant % len(FLOOR_BASE)]
    t.fill(0, 0, S, S, base)
    # soft seams: a slightly darker edge that blends into the floor instead of a hard grid line
    seam = mix(base, (80, 60, 40), 0.18)
    t.fill(S - 1, 0, 1, S, seam)
    t.fill(0, S - 1, S, 1, seam)
    # a little light on the top-left of each tile
    t.fill(0, 0, S, 1, mix(base, (255, 255, 255), 0.18))
    # varied speckles and patches per variant
    spots = [(3, 4), (11, 9), (6, 12), (13, 3), (9, 6), (2, 13), (12, 12), (5, 2)]
    for i, (x, y) in enumerate(spots):
        if (i * 3 + variant) % 4 == 0:
            t.set(x, y, SPECK)
        elif (i + variant) % 5 == 0:
            t.set(x, y, SPECK_L)
    if variant % 3 == 2:
        t.fill(6, 6, 3, 2, mix(base, (120, 100, 70), 0.12))
    return t


def wall_face_tile(west_floor=False, east_floor=False):
    """A wall with floor in front of it. Floor to the west or east shows an edge highlight, so walls join up."""
    t = Img(S, S)
    t.fill(0, 0, S, S, WALL_FACE)
    t.fill(0, 0, S, 3, WALL_TOP)
    t.fill(0, 3, S, 1, MORTAR)
    for y in (8, 13):
        t.fill(0, y, S, 1, MORTAR)
    for y, offset in ((4, 0), (9, 8), (14, 4)):
        for x in range(offset, S, 8):
            t.fill(x, y, 1, 4 if y == 4 else 4, MORTAR)
    if west_floor:
        t.fill(0, 0, 1, S, WALL_EDGE)
    if east_floor:
        t.fill(S - 1, 0, 1, S, WALL_EDGE)
    t.fill(0, S - 1, S, 1, OUTLINE)
    return t


def wall_block_tile():
    t = Img(S, S)
    t.fill(0, 0, S, S, WALL_DARK)
    for y in (4, 9, 14):
        t.fill(0, y, S, 1, MORTAR)
    for y, offset in ((0, 4), (5, 0), (10, 8)):
        for x in range(offset, S, 8):
            t.fill(x, y, 1, 4, MORTAR)
    return t


def wall_cap_tile():
    """A wall with floor above it: a lit top edge, so the block reads as solid."""
    t = Img(S, S)
    t.fill(0, 0, S, S, WALL_FACE)
    t.fill(0, 0, S, 2, WALL_CAP)
    t.fill(0, 2, S, 1, WALL_TOP)
    t.fill(0, 9, S, 1, MORTAR)
    t.fill(0, S - 2, S, 2, WALL_DARK)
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
    # a square pressure pad: blue frame, light centre, corner rivets. Square reads apart from the round switch.
    t = Img(S, S)
    t.fill(2, 2, 12, 12, OUTLINE)
    t.fill(3, 3, 10, 10, PLATE_RING)
    t.fill(5, 5, 6, 6, PLATE_IN)
    for x, y in ((3, 3), (12, 3), (3, 12), (12, 12)):
        t.set(x, y, GOLD_L)
    return t


def exit_tile():
    t = floor_tile(2)
    t.circle(8, 8, 6, EXIT_D)
    t.circle(8, 8, 4, EXIT)
    t.circle(7, 7, 1, (255, 255, 255, 255))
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
    """A treasure chest: domed lid, metal band, lock. The item icon is drawn above it by the game."""
    t = Img(S, S)
    body = STONE_D if opened else GOLD
    lid = STONE if opened else GOLD_L
    # shadow on the floor
    t.fill(2, 13, 12, 2, mix((216, 200, 156, 255), (0, 0, 0, 255), 0.25))
    # body
    t.fill(2, 8, 12, 6, body)
    t.fill(2, 13, 12, 1, GOLD_D if not opened else STONE_D)
    # domed lid
    t.fill(3, 5, 10, 3, lid)
    t.fill(2, 7, 12, 1, lid)
    t.fill(4, 4, 8, 1, lid)
    # metal band and lock
    t.fill(2, 8, 12, 1, GOLD_D if not opened else STONE_D)
    t.fill(7, 8, 2, 3, SILVER)
    t.set(7, 10, GOLD_D)
    t.outline(OUTLINE)
    return t


def decor_pebble():
    t = Img(S, S)
    t.circle(5, 10, 2, PEBBLE)
    t.set(4, 9, PEBBLE_L)
    t.circle(10, 6, 1, PEBBLE)
    t.set(9, 5, PEBBLE_L)
    t.set(6, 12, PEBBLE_D)
    return t


def decor_grass():
    t = Img(S, S)
    for x, h in ((5, 4), (7, 6), (9, 4)):
        t.line(x, 13, x + (1 if x == 7 else 0), 13 - h, GRASS, 1)
        t.set(x, 13 - h, GRASS_D)
    return t


def decor_flower():
    t = Img(S, S)
    t.line(8, 13, 8, 9, GRASS_D, 1)
    t.circle(8, 8, 2, PETAL)
    t.set(7, 7, PETAL_R)
    t.set(8, 8, GOLD)
    return t


def floor_with(prop):
    # only the prop: zone.gd paints the floor under every overlay tile
    t = Img(S, S)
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
    # a workbench with a hammer and a saw lying on top, so it reads as a place to craft
    p = Img(S, S)
    p.fill(1, 6, 14, 3, BENCH_T)
    p.fill(2, 9, 2, 5, BENCH)
    p.fill(12, 9, 2, 5, BENCH)
    p.fill(3, 2, 5, 3, STEEL)       # hammer head
    p.fill(6, 4, 1, 2, BENCH)       # hammer handle
    p.fill(10, 2, 4, 3, STEEL_D)    # saw blade
    p.fill(10, 5, 2, 1, BENCH)      # saw handle
    p.outline(OUTLINE)
    return floor_with(p)


def bagboard_tile():
    # a violet board with three cut-out slots, each with a bright edge, so it reads as a board of spaces
    p = Img(S, S)
    p.fill(1, 2, 14, 12, BOARD)
    p.rect_outline(1, 2, 14, 12, BOARD_EDGE)
    p.rect_outline(0, 1, 16, 14, OUTLINE)
    for x in (3, 7, 11):
        p.fill(x, 6, 3, 4, SLOT)
        p.rect_outline(x, 6, 3, 4, BOARD_EDGE)
    return floor_with(p)


def ice_tile():
    t = floor_tile(0)
    t.fill(0, 0, S, S, hexc("#bfe6f2"))
    t.fill(0, 0, S, 1, hexc("#e8fbff"))
    t.fill(0, S - 1, S, 1, hexc("#7fb8c9"))
    t.line(3, 11, 6, 8, hexc("#ffffff"), 1)
    t.line(9, 13, 12, 10, hexc("#ffffff"), 1)
    return t
















# ---- player sprite ----

def player_frame(direction, step, pushing):
    """direction: S, W, E or N. step: -1, 0 or 1 (leg offset). pushing: arms forward."""
    p = Img(S, S)
    # boots and legs
    p.fill(5 + step, 13, 2, 2, BOOT)
    p.fill(9 - step, 13, 2, 2, BOOT)
    # trousers
    p.fill(5, 11, 6, 3, PANTS)
    # coat
    p.fill(4, 7, 8, 5, COAT)
    p.fill(4, 7, 2, 5, COAT_L)
    p.fill(10, 7, 2, 5, COAT_D)
    p.fill(4, 11, 8, 1, COAT_D)
    p.fill(5, 12, 6, 1, BELT)
    # scarf
    p.fill(5, 6, 6, 2, SCARF)
    # arms
    if pushing:
        if direction == "W":
            p.fill(1, 9, 3, 2, SKIN)
        elif direction == "E":
            p.fill(12, 9, 3, 2, SKIN)
        else:
            p.fill(4, 9, 8, 2, COAT_D)
    else:
        p.fill(3, 8, 1, 4, COAT_D)
        p.fill(12, 8, 1, 4, COAT_D)
        p.set(3, 11, SKIN)
        p.set(12, 11, SKIN)
    # head and hair
    p.circle(8, 4, 4, SKIN)
    p.fill(4, 0, 8, 3, HAIR)
    p.fill(3, 2, 1, 3, HAIR)
    p.fill(12, 2, 1, 3, HAIR)
    p.set(6, 1, HAIR_L)
    if direction == "N":
        # back of the head: all hair
        p.fill(4, 2, 8, 4, HAIR)
    else:
        p.fill(4, 2, 1, 2, HAIR)
        p.fill(11, 2, 1, 2, HAIR)
        if direction == "S":
            p.fill(6, 4, 2, 2, EYE)
            p.fill(9, 4, 2, 2, EYE)
            p.set(6, 4, (255, 255, 255, 255))
            p.set(9, 4, (255, 255, 255, 255))
            p.set(8, 6, SKIN_D)
        elif direction == "W":
            p.fill(5, 4, 2, 2, EYE)
            p.set(5, 4, (255, 255, 255, 255))
        elif direction == "E":
            p.fill(9, 4, 2, 2, EYE)
            p.set(9, 4, (255, 255, 255, 255))
    # scarf drawn after the head so it shows at the neck
    p.fill(5, 8, 6, 2, SCARF)
    p.fill(5, 8, 6, 1, mix((224, 121, 42, 255), (255, 255, 255, 255), 0.25))
    p.outline(OUTLINE)
    return p












def build_player():
    sheet = Img(S * 5, S * 4)
    dirs = ["S", "W", "E", "N"]
    for row, d in enumerate(dirs):
        frames = [
            (0, False),
            (-1, False),
            (1, False),
            (0, True),
            (0, True),
        ]
        for col, (step, pushing) in enumerate(frames):
            sheet.paste(player_frame(d, step, pushing), col * S, row * S)
    return sheet


def pit_tile():
    # a hole: dark centre inside a stone rim, drawn over the floor
    t = Img(S, S)
    t.circle(8, 8, 7, STONE_D)
    t.circle(8, 8, 5, hexc("#0d0b12"))
    t.circle(7, 6, 1, hexc("#2d2839"))
    return t


def roll_log_tile():
    # a log that a crate can roll east or west: the log plus two rolling marks above it
    t = log_tile()
    t.line(3, 3, 1, 5, STONE_L, 1)
    t.line(3, 3, 5, 5, STONE_L, 1)
    t.line(12, 3, 14, 5, STONE_L, 1)
    t.line(12, 3, 10, 5, STONE_L, 1)
    return t


def laser_tile():
    # a laser emitter set into a wall side: grey housing with a red lens
    p = Img(S, S)
    p.fill(2, 3, 12, 11, STONE_D)
    p.fill(2, 3, 12, 1, STONE_L)
    p.fill(5, 6, 6, 6, hexc("#ff4d4d"))
    p.fill(6, 7, 4, 4, hexc("#ffb3b3"))
    p.outline(OUTLINE)
    return floor_with(p)


LAMP_OFF = hexc("#d9483b")
LAMP_OFF_D = hexc("#6e1f1a")


def _pedestal(t):
    # the steel base shared by the Waterworks controls: a squat block with a dark seam and four bolts
    t.fill(2, 12, 12, 3, OUTLINE)
    t.fill(3, 12, 10, 2, STEEL_D)
    t.set(4, 12, STEEL)
    t.set(11, 12, STEEL)


def switch_tile():
    # a floor lever switch: a steel plate with four bolts, a dark slot and a lever standing up in it, and a red lamp.
    # Lever up and lamp red means off. A crate on it presses the lever down (the crate frame is green).
    t = Img(S, S)
    t.fill(1, 1, 14, 14, OUTLINE)
    t.fill(2, 2, 12, 12, STEEL_D)
    t.fill(3, 3, 10, 10, STEEL)
    for x, y in ((3, 3), (12, 3), (3, 12), (12, 12)):
        t.set(x, y, STEEL_D)
    t.fill(6, 7, 4, 6, OUTLINE)  # the slot the lever moves in
    t.line(8, 10, 8, 5, hexc("#f4f1ea"), 2)  # the lever, bright so it stands out of the slot
    t.circle(8, 4, 2, GOLD)  # the gold knob
    t.set(7, 3, GOLD_L)
    t.fill(11, 4, 2, 2, LAMP_OFF)  # the lamp
    t.set(11, 4, (255, 255, 255, 255))
    return t


def spindle_tile():
    # a valve stem with its wheel taken off: a square flange on a steel column, a notch in the top
    t = Img(S, S)
    _pedestal(t)
    t.fill(6, 6, 4, 6, OUTLINE)
    t.fill(7, 6, 2, 6, STEEL)
    t.fill(4, 4, 8, 2, OUTLINE)
    t.fill(5, 4, 6, 1, STEEL)
    t.fill(7, 2, 2, 2, STEEL_D)  # the stub where the wheel sat
    return t


def _wheel(spoke_diag):
    # a brass valve wheel on a pedestal: a gold rim, four spokes and a steel hub. The turning frame turns the spokes 45 degrees.
    t = Img(S, S)
    t.circle(8, 6, 5, OUTLINE)
    t.circle(8, 6, 4, GOLD)
    t.circle(8, 6, 2, GOLD_D)
    if spoke_diag:
        for dx, dy in ((-3, -3), (3, 3), (-3, 3), (3, -3)):
            t.line(8, 6, 8 + dx, 6 + dy, GOLD_L, 1)
    else:
        for dx, dy in ((0, -4), (0, 4), (-4, 0), (4, 0)):
            t.line(8, 6, 8 + dx, 6 + dy, GOLD_L, 1)
    t.circle(8, 6, 1, STEEL)
    _pedestal(t)
    return t


def wheel_tile():
    return _wheel(False)


def wheel_turn_tile():
    return _wheel(True)


# ---------- item icons: one silhouette per part, shaded (light top-left, shadow bottom-right) and outlined ----------
# Each icon is drawn as masks: a mask is a shape in any colour, and each material gets its own base colour.
# The shading and outline are added by the code, so every icon has the same light, shadow and dark edge.

MASK = (255, 255, 255, 255)
ICON_OUT = hexc("#150f14")


def _opaque(img, x, y):
    return 0 <= x < img.w and 0 <= y < img.h and img.px[y][x][3] > 0


def shade_mask(mask, base):
    """A mask filled with base colour, a light edge on its top and left, and a shadow edge on its bottom and right."""
    light = mix(base, (255, 255, 255), 0.4)[:3] + (255,)
    dark = mix(base, (20, 14, 24), 0.4)[:3] + (255,)
    out = Img(S, S)
    for y in range(S):
        for x in range(S):
            if not _opaque(mask, x, y):
                continue
            if not _opaque(mask, x, y - 1) or not _opaque(mask, x - 1, y):
                out.set(x, y, light)
            elif not _opaque(mask, x, y + 1) or not _opaque(mask, x + 1, y):
                out.set(x, y, dark)
            else:
                out.set(x, y, base[:3] + (255,))
    return out


def finish_icon(parts):
    """parts: list of (mask, base colour). Composites the shaded parts, then adds a one-pixel dark outline."""
    out = Img(S, S)
    for mask, base in parts:
        shaded = shade_mask(mask, base)
        for y in range(S):
            for x in range(S):
                if shaded.px[y][x][3]:
                    out.set(x, y, shaded.px[y][x])
    edge = Img(S, S)
    for y in range(S):
        for x in range(S):
            if not _opaque(out, x, y) and any(_opaque(out, x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                edge.set(x, y, ICON_OUT)
    for y in range(S):
        for x in range(S):
            if edge.px[y][x][3]:
                out.set(x, y, edge.px[y][x])
    return out


def _mask():
    return Img(S, S)


WOOD = hexc("#b07a3e")
STEEL_M = hexc("#aeb6c6")
ROPE_C = hexc("#d8b46a")
CRYSTAL = hexc("#f0633a")
STONE_B = hexc("#5f6f9a")
MAG_BLUE = hexc("#4f6fe0")
PURPLE_C = hexc("#9a5ccc")


def icon_shaft():
    m = _mask(); m.line(3, 13, 12, 4, WOOD, 2)
    return finish_icon([(m, WOOD)])


def icon_head():
    # a hammer head: a large steel block with a vertical shaft slot through it, and a bevelled striking face on the right
    m = _mask(); m.fill(1, 4, 13, 8, MASK); m.fill(14, 6, 1, 4, MASK)
    m.fill(6, 3, 2, 10, (0, 0, 0, 0))  # the shaft slot stays see-through; the outline shows it
    return finish_icon([(m, STEEL_M)])


def icon_rope():
    m = _mask(); m.ring(8, 8, 5, MASK); m.ring(8, 8, 2, MASK)
    return finish_icon([(m, ROPE_C)])


def icon_pyre():
    m = _mask()
    for y in range(2, 14):
        half = 6 - abs(y - 8) if y != 2 else 1
        m.fill(8 - half, y, 2 * half, 1, MASK)
    return finish_icon([(m, CRYSTAL)])


def icon_hammer():
    # the Tiny Dungeon hammer (copied in by tools/pack_import.py); this is a placeholder for gen_art runs
    m = _mask(); m.fill(3, 3, 10, 5, MASK); m.fill(7, 8, 2, 6, MASK)
    return finish_icon([(m, STEEL_M)])


def icon_saw():
    # an axe: a long handle on the diagonal and a broad curved blade at its top
    handle = _mask(); handle.line(3, 14, 11, 3, MASK, 2)
    blade = _mask(); blade.poly([(8, 1), (15, 3), (15, 10), (12, 8), (9, 7), (7, 4)], MASK)
    return finish_icon([(handle, WOOD), (blade, STEEL_M)])


def icon_cutter():
    # a sickle: most of a ring of steel, open at the lower left, on a short handle
    blade = _mask(); blade.ring(8, 6, 5, MASK); blade.ring(8, 6, 4, MASK)
    blade.fill(0, 6, 7, 6, (0, 0, 0, 0))
    grip = _mask(); grip.line(8, 11, 4, 15, MASK, 2)
    return finish_icon([(blade, STEEL_M), (grip, WOOD)])


def icon_lodestone():
    m = _mask(); m.circle(8, 8, 5, MASK)
    return finish_icon([(m, STONE_B)])


def icon_tether():
    # a tether hook: a cord running down into a J-shaped steel hook, so it is not a coil of rope
    cord = _mask(); cord.line(8, 1, 8, 6, MASK, 2)
    hook = _mask(); hook.ring(8, 10, 4, MASK)
    hook.fill(0, 0, 8, 10, (0, 0, 0, 0))
    hook.fill(8, 0, 8, 6, (0, 0, 0, 0))
    return finish_icon([(cord, ROPE_C), (hook, STEEL_M)])


def icon_ladder():
    rails = _mask(); rails.fill(3, 1, 2, 14, MASK); rails.fill(11, 1, 2, 14, MASK)
    rungs = _mask(); [rungs.fill(5, y, 6, 1, MASK) for y in (3, 7, 11)]
    return finish_icon([(rails, WOOD), (rungs, ROPE_C)])


def icon_magnet():
    m = _mask(); m.fill(2, 2, 4, 11, MASK); m.fill(10, 2, 4, 11, MASK); m.fill(2, 10, 12, 4, MASK)
    tips = _mask(); tips.fill(2, 2, 4, 3, MASK); tips.fill(10, 2, 4, 3, MASK)
    return finish_icon([(m, MAG_BLUE), (tips, STEEL_M)])


def icon_repulsor():
    # a repulsor badge: a shield with a white chevron pointing away, so it is not a round stone
    m = _mask()
    for y in range(2, 15):
        half = 6 if y < 9 else max(0, 6 - (y - 8))
        m.fill(8 - half, y, 2 * half, 1, MASK)
    chev = _mask(); chev.line(4, 8, 8, 5, MASK, 1); chev.line(8, 5, 12, 8, MASK, 1)
    return finish_icon([(m, PURPLE_C), (chev, hexc("#f2e6ff"))])


# ---------- UI frames: 12x12 textures cut as nine-patch pieces (3-texel margins), drawn at 4x ----------
def _frame(fill, light, dark, speck, grain=None):
    t = Img(12, 12)
    for y in range(12):
        for x in range(12):
            edge = x in (0, 11) or y in (0, 11)
            if edge:
                t.set(x, y, ICON_OUT)
                continue
            if x == 1 or y == 1:
                c = light
            elif x == 10 or y == 10:
                c = dark
            else:
                # plain centre: it is stretched over the whole panel, so any speckle would show as blotches
                c = grain if (grain and y in (4, 7) and 2 < x < 9) else fill
            t.set(x, y, c)
    return t


def ui_stone():
    return _frame(hexc("#3a3346"), hexc("#8a7f9a"), hexc("#25202e"), hexc("#48405a"))


def ui_wood():
    return _frame(hexc("#6b4a2b"), hexc("#a77b4b"), hexc("#3d2814"), hexc("#7d5734"), hexc("#55381f"))


def icon_gale():
    # a feather fan: three feathers spread from one short handle
    left = _mask(); left.poly([(7, 11), (1, 6), (2, 2), (5, 3)], MASK)
    right = _mask(); right.poly([(9, 11), (15, 6), (14, 2), (11, 3)], MASK)
    mid = _mask(); mid.poly([(6, 10), (6, 2), (8, 0), (10, 2), (10, 10)], MASK)
    grip = _mask(); grip.fill(7, 10, 2, 6, MASK)
    return finish_icon([(left, hexc("#5fb0c4")), (right, hexc("#5fb0c4")), (mid, hexc("#dfe8ea")), (grip, WOOD)])


def icon_blade():
    # a bare axe blade: a wide curved edge narrowing to the socket
    m = _mask(); m.poly([(3, 6), (9, 4), (14, 1), (14, 14), (9, 11), (3, 9)], MASK)
    edge = _mask(); edge.fill(13, 2, 2, 12, MASK)
    return finish_icon([(m, STEEL_M), (edge, hexc("#e8f0f6"))])


def icon_hook():
    eye = _mask(); eye.ring(8, 3, 2, MASK)
    shank = _mask(); shank.fill(7, 5, 2, 6, MASK); shank.line(8, 11, 6, 13, MASK, 2); shank.line(6, 13, 3, 11, MASK, 2); shank.line(3, 11, 3, 8, MASK, 2)
    return finish_icon([(eye, STEEL_M), (shank, STEEL_M)])


def icon_feather():
    vane = _mask(); vane.poly([(5, 12), (4, 7), (8, 2), (14, 1), (13, 7), (9, 11)], MASK)
    quill = _mask(); quill.line(2, 15, 11, 4, MASK)
    return finish_icon([(vane, hexc("#dfe8ea")), (quill, hexc("#5fb0c4"))])


def icon_glove():
    hand = _mask(); hand.fill(4, 5, 8, 6, MASK)
    for x in (4, 7, 10):
        hand.fill(x, 1, 2, 5, MASK)
    hand.line(12, 9, 14, 6, MASK, 2)
    cuff = _mask(); cuff.fill(4, 11, 8, 4, MASK)
    return finish_icon([(hand, hexc("#b07a45")), (cuff, hexc("#6f4524"))])


def icon_shield():
    rim = _mask(); rim.circle(8, 8, 7, MASK)
    face = _mask(); face.circle(8, 8, 5, MASK)
    boss = _mask(); boss.circle(8, 8, 2, MASK)
    return finish_icon([(rim, STEEL_M), (face, hexc("#7a4a3a")), (boss, STEEL_M)])


def icon_jar():
    glass = _mask(); glass.fill(3, 5, 10, 10, MASK)
    lid = _mask(); lid.fill(4, 2, 8, 3, MASK)
    shine = _mask(); shine.fill(5, 7, 1, 5, MASK)
    return finish_icon([(glass, hexc("#8fc0ca")), (lid, WOOD), (shine, hexc("#f0fbff"))])


def icon_oilnut():
    a = _mask(); a.circle(5, 10, 3, MASK)
    b = _mask(); b.circle(11, 10, 3, MASK)
    c = _mask(); c.circle(8, 5, 3, MASK)
    drop = _mask(); drop.set(7, 4, MASK); drop.set(4, 9, MASK); drop.set(10, 9, MASK)
    return finish_icon([(a, hexc("#6d7f2f")), (b, hexc("#6d7f2f")), (c, hexc("#8aa03c")), (drop, hexc("#f4f6c8"))])


def icon_torch():
    handle = _mask(); handle.line(3, 15, 8, 8, MASK, 2)
    flame = _mask(); flame.poly([(6, 8), (6, 4), (9, 0), (11, 3), (13, 4), (12, 8), (9, 10)], MASK)
    core = _mask(); core.circle(9, 6, 1, MASK)
    return finish_icon([(handle, WOOD), (flame, hexc("#f0812c")), (core, hexc("#ffe58a"))])


TILES = [
    ("floor0", lambda: floor_tile(0)),
    ("floor1", lambda: floor_tile(1)),
    ("floor2", lambda: floor_tile(2)),
    ("floor3", lambda: floor_tile(3)),
    ("floor4", lambda: floor_tile(4)),
    ("floor5", lambda: floor_tile(5)),
    ("wall_face", lambda: wall_face_tile(False, False)),
    ("wall_face_w", lambda: wall_face_tile(True, False)),
    ("wall_face_e", lambda: wall_face_tile(False, True)),
    ("wall_face_we", lambda: wall_face_tile(True, True)),
    ("wall_block", wall_block_tile),
    ("wall_cap", wall_cap_tile),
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
    ("decor_pebble", decor_pebble),
    ("decor_grass", decor_grass),
    ("decor_flower", decor_flower),
    ("icon_shaft", icon_shaft),
    ("icon_head", icon_head),
    ("icon_rope", icon_rope),
    ("icon_pyre", icon_pyre),
    ("icon_hammer", icon_hammer),
    ("icon_saw", icon_saw),
    ("icon_cutter", icon_cutter),
    ("ice", ice_tile),
    ("icon_lodestone", icon_lodestone),
    ("icon_tether", icon_tether),
    ("icon_ladder", icon_ladder),
    ("icon_magnet", icon_magnet),
    ("icon_repulsor", icon_repulsor),
    ("icon_gale", icon_gale),
    ("icon_blade", icon_blade),
    ("icon_hook", icon_hook),
    ("icon_feather", icon_feather),
    ("icon_glove", icon_glove),
    ("icon_shield", icon_shield),
    ("icon_jar", icon_jar),
    ("icon_oilnut", icon_oilnut),
    ("icon_torch", icon_torch),
    ("pit", pit_tile),
    ("roll_log", roll_log_tile),
    ("laser", laser_tile),
    ("switch", switch_tile),
    ("spindle", spindle_tile),
    ("wheel", wheel_tile),
    ("wheel_turn", wheel_turn_tile),
    ("ui_stone", ui_stone),
    ("ui_wood", ui_wood),
]


# Tiles that come from another pack (see tools/pack_import.py). gen_art leaves their files alone.
PACK_OWNED = {"wall_face", "wall_face_w", "wall_face_e", "wall_face_we", "wall_block", "wall_cap", "chest", "hammer"}
ASSETS = OUT / "assets.json"
MANIFEST = OUT / "generated.json"


def main():
    """Writes one PNG per tile and per item, and assets.json (the map from names to files).

    Files that someone replaced by hand are kept: generated.json records the hash of each file as
    generated, and a file whose hash differs is skipped. assets.json keeps any path already set.
    """
    (OUT / "tiles").mkdir(parents=True, exist_ok=True)
    (OUT / "items").mkdir(parents=True, exist_ok=True)
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8")) if MANIFEST.exists() else {}
    assets = json.loads(ASSETS.read_text(encoding="utf-8")) if ASSETS.exists() else {}
    assets.setdefault("tiles", {})
    assets.setdefault("items", {})
    assets.setdefault("player", "player.png")
    kept = []
    for name, make in TILES:
        if name.startswith("icon_"):
            key, section, rel = name[5:], "items", f"items/{name[5:]}.png"
        else:
            key, section, rel = name, "tiles", f"tiles/{name}.png"
        assets[section].setdefault(key, rel)
        if key in PACK_OWNED:
            continue
        path = OUT / rel
        current = path.read_bytes() if path.exists() else None
        if current is not None and hashlib.sha256(current).hexdigest() != manifest.get(rel):
            kept.append(rel)  # replaced by hand: do not overwrite
            continue
        make().to_png(path)
        manifest[rel] = hashlib.sha256(path.read_bytes()).hexdigest()
    # player.png is made by tools/pack_import.py from the Tiny Dungeon hero (gen_art no longer draws the hero)
    MANIFEST.write_text(json.dumps(manifest, indent=1), encoding="utf-8")
    ASSETS.write_text(json.dumps(assets, indent=1), encoding="utf-8")
    print(f"wrote {len(TILES)} images under {OUT}, and assets.json")
    if kept:
        print("kept these files, which were replaced by hand: " + ", ".join(kept))


if __name__ == "__main__":
    main()
