"""Solves the crate puzzle of every room in prototype/rooms.json.

For each room that has plates, searches all push sequences from the room's spawn point and reports:
  - whether the room can be solved at all,
  - the length of the shortest solution (moves, counting pushes as moves),
  - how many pushes that solution needs, and which mechanics it used,
  - how many states were expanded by the search.

Tile rules (zone.gd implements the same rules in _move, _floor and _beam_cells):
  '#' wall, 'b' crate, 'p' plate, 'i' ice (a pushed crate keeps sliding until blocked),
  'h' pit: a crate pushed onto it fills it (the pit becomes floor, the crate is gone); nobody walks in,
  'D' deep gap: a single crate pushed onto it is lost; a fused crate covering both its cells wedges into a bridge,
  'L' rolling log: a crate pushing it east or west rolls it one tile; pushed north or south it stands
      still and the crate is blocked,
  'T' two-cell log piece (rows mark both cells; the room's "pieces" list gives each piece's anchor and
      orientation 'H' or 'V'). A crate pushing it across its length rolls it one cell (both cells move).
      A crate pushing its end shoves it one cell along its length. If both moved cells are pits it
      falls in: both pits become floor and the piece is gone. Only one of its cells over a pit is blocked,
  'z' laser on a wall side: it fires away from its single wall side. A crate may not enter a beam cell
      while the laser is on. The laser is on unless a crate sits on a switch,
  's' switch: a crate on it turns every laser off,
  any other letter is a solid object (chests, bench, gates, blockers).

Run from the project root:  python prototype/tools/crate_solver.py
"""
import heapq
import json
import sys
from collections import Counter
from pathlib import Path

ROOMS_FILE = Path(__file__).resolve().parents[1] / "rooms.json"
COLS, ROWS = 16, 9
DIRS = {"N": (0, -1), "S": (0, 1), "W": (-1, 0), "E": (1, 0)}
OPEN = set(".pibs@")  # static tiles a crate or the player can stand on ('b' and '@' are placeholders)


def interior(p):
    return 1 <= p[0] <= COLS - 2 and 1 <= p[1] <= ROWS - 2


def add(p, d):
    return (p[0] + d[0], p[1] + d[1])


def bit(p):
    return 1 << (p[1] * COLS + p[0])


def mask_of(cells):
    m = 0
    for c in cells:
        m |= bit(c)
    return m


def cells_of(mask):
    out = set()
    i = 0
    while mask >> i:
        if (mask >> i) & 1:
            out.add((i % COLS, i // COLS))
        i += 1
    return frozenset(out)


OFF = {letter: d[1] * COLS + d[0] for letter, d in DIRS.items()}  # cell index step for each move


class Layout:
    """The static parts of a room (as cell sets and as bitmasks), plus the start positions of the moving parts."""

    def __init__(self, room):
        self.spawn = tuple(room["spawn"])
        self.walls = set()     # '#' cells only, used for the laser's wall side
        self.solid = set()     # everything the player and crates cannot enter (static)
        self.boxes = set()
        self.plates = set()
        self.switches = set()
        self.ice = set()
        self.pits = set()
        self.logs = set()
        self.emitters = []
        self.pieces = []  # (anchor index, orientation 0 for H, 1 for V) of each two-cell log piece
        self.arch = set()  # low arches: crates pass under them, the player cannot stand on them
        self.deep = set()  # deep gaps ('d'): a single crate is lost in one; a fused crate wedges across two
        self.glue = int(room.get("glue", 0))  # glue charges in the room (a Glue Pot use each)
        self.gale = int(room.get("gale", 0))  # gust charges in the room (a Gale Rune use each)
        for y, row in enumerate(room["rows"]):
            for x, ch in enumerate(row):
                p = (x, y)
                if ch == "#":
                    self.walls.add(p)
                if ch == "b":
                    self.boxes.add(p)
                elif ch == "m":
                    self.solid.add(p)  # metal crates are too heavy to push by hand: only a lodestone tool moves them
                elif ch == "p":
                    self.plates.add(p)
                elif ch == "s":
                    self.switches.add(p)
                elif ch == "i":
                    self.ice.add(p)
                elif ch == "h":
                    self.pits.add(p)
                elif ch == "L":
                    self.logs.add(p)
                elif ch == "T":
                    pass  # a piece cell; the piece itself is in room["pieces"]
                elif ch == "D":
                    self.deep.add(p)
                elif ch == "a":
                    self.arch.add(p)
                    self.boxes.add(p)  # a crate starts on the arch
                elif ch == "z":
                    self.emitters.append(p)
                    self.solid.add(p)
                elif ch in OPEN:
                    pass
                else:
                    self.solid.add(p)
        for x, y, o in room.get("pieces", []):
            if o not in ("H", "V"):
                raise ValueError(f"piece at {(x, y)} needs orientation H or V")
            cells = [(x, y), (x + 1, y)] if o == "H" else [(x, y), (x, y + 1)]
            for c in cells:
                if room["rows"][c[1]][c[0]] != "T":
                    raise ValueError(f"piece cell {c} is not marked T in the rows")
            self.pieces.append((y * COLS + x, 0 if o == "H" else 1))
        self.pieces.sort()
        self.beam = set()
        for e in self.emitters:
            d = beam_dir(e, self.walls)
            c = add(e, d)
            while interior(c) and c not in self.solid:
                self.beam.add(c)
                c = add(c, d)
        # bitmasks for the search
        self.m_interior = mask_of(c for c in ((x, y) for y in range(ROWS) for x in range(COLS)) if interior(c))
        self.m_solid = mask_of(self.solid)
        self.m_arch = mask_of(self.arch)
        self.m_deep = mask_of(self.deep)
        self.m_plates = mask_of(self.plates)
        self.m_switches = mask_of(self.switches)
        self.m_ice = mask_of(self.ice)
        self.m_beam = mask_of(self.beam)
        self.h_cache = {}
        self.plate_idx = sorted(p[1] * COLS + p[0] for p in self.plates)


def beam_dir(e, walls):
    """A laser fires away from its one wall side. An edge of the room counts as a wall side."""
    sides = [name for name, d in DIRS.items() if not interior(add(e, d)) or add(e, d) in walls]
    if len(sides) != 1:
        raise ValueError(f"laser at {e} needs exactly one wall side, has {sides}")
    d = DIRS[sides[0]]
    return (-d[0], -d[1])


def piece_cells(piece):
    """The two cell indices of a log piece (anchor, orientation)."""
    a, o = piece
    return (a, a + (1 if o == 0 else COLS))


def piece_mask(pieces):
    m = 0
    for p in pieces:
        for c in piece_cells(p):
            m |= 1 << c
    return m


def start_state(lay):
    """(player, crate mask, log mask, pit mask, pieces, fused, deep mask, glue charges, gust charges). Masks use bit(cell)."""
    return (lay.spawn[1] * COLS + lay.spawn[0], mask_of(lay.boxes), mask_of(lay.logs), mask_of(lay.pits),
            tuple(lay.pieces), (), mask_of(lay.deep), lay.glue, lay.gale)


def fused_cells(f):
    """The two cell indices of a fused crate (anchor, orientation 0 for H or 1 for V)."""
    a, o = f
    return (a, a + (1 if o == 0 else COLS))


def imask(indices):
    """Bitmask of cell indices (not coordinates)."""
    m = 0
    for c in indices:
        m |= 1 << c
    return m


def fused_mask(fused):
    m = 0
    for f in fused:
        for c in fused_cells(f):
            m |= 1 << c
    return m


def piece_cells(piece):
    """The two cell indices of a log piece (anchor, orientation)."""
    a, o = piece
    return (a, a + (1 if o == 0 else COLS))


def piece_mask(pieces):
    m = 0
    for p in pieces:
        for c in piece_cells(p):
            m |= 1 << c
    return m


def step(lay, state, letter):
    """Apply one action. Returns (new_state, events) or None when it is blocked.
    Moves are N, S, W, E. A glue action is n, s, w or e: it fuses the crate in that direction with the
    crate directly behind it (costs one glue charge; the player does not move).
    Events: 'push', 'fill' (a crate filling a pit), 'roll' (a rolled log or piece), 'fall' (a crate lost in a
    deep gap), 'bridge' (a fused crate wedged across a deep gap), 'glue', 'beam_pass'."""
    if letter in "nsew":
        return glue_step(lay, state, letter.upper())
    if letter in GUST:
        return gust_step(lay, state, letter)
    player, boxes, logs, pits, pieces, fused, deep, glue, gale = state
    pm = piece_mask(pieces)
    fm = fused_mask(fused)
    off = OFF[letter]
    dx = DIRS[letter][0]
    n = player + off
    nb = 1 << n
    if not (lay.m_interior & nb) or (lay.m_solid & nb) or (pits & nb) or (logs & nb) or (deep & nb):
        return None
    stay = False
    if lay.m_arch & nb:
        if not (boxes & nb):
            return None  # the player cannot step under an arch
        stay = True  # a crate under the arch is shoved through; the player does not move
    if pm & nb:
        # the player pushes a log piece one step, like a block, and takes the cell it leaves
        return push_piece(lay, state, n, boxes, nb, off, [], crate=False)
    if not (boxes & nb):
        return (n, boxes, logs, pits, pieces, fused, deep, glue, gale), ()
    if fm & nb:
        return push_fused(lay, state, n, off, stay)
    beyond = n + off
    bb = 1 << beyond
    if not (lay.m_interior & bb) or (lay.m_solid & bb) or (boxes & bb):
        return None
    lit = not (lay.m_switches & boxes)
    in_beam = bool(lay.m_beam & bb)
    if lit and in_beam:
        return None
    events = ["push"]
    if not lit and in_beam:
        events.append("beam_pass")
    boxes_after = boxes & ~nb
    newp = player if stay else n
    if deep & bb:
        # a single crate dropped into a deep gap is lost; the gap stays
        return (newp, boxes_after, logs, pits, pieces, fused, deep, glue, gale), tuple(events + ["fall"])
    if pits & bb:
        return (newp, boxes_after, logs, pits & ~bb, pieces, fused, deep, glue, gale), tuple(events + ["fill"])
    if pm & bb:
        return push_piece(lay, state, n, boxes_after, bb, off, events)
    if logs & bb:
        if dx == 0:
            return None  # a log pushed across its length stands still
        far = beyond + off
        fb = 1 << far
        if (not (lay.m_interior & fb) or (lay.m_solid & fb) or (pits & fb) or (logs & fb) or (boxes & fb)
                or (pm & fb) or (fm & fb) or (deep & fb) or (lay.m_plates & fb) or (lay.m_ice & fb) or (lay.m_switches & fb)):
            return None
        logs = (logs & ~bb) | fb
        events.append("roll")
        landing = beyond
    else:
        landing = slide_end(lay, beyond, off, boxes_after, logs | pm | fm, pits | deep)
    return (newp, boxes_after | (1 << landing), logs, pits, pieces, fused, deep, glue, gale), tuple(events)


# Gale Rune: a gust in one of four directions. The gust letters are U (north), D (south), L (west) and R (east).
# It looks along the line from the player: the first wooden crate or log at a distance of two or more cells moves
# one cell away from the player, by the normal push rules (the player is placed behind it for the push, then put back).
# Walls, solid cells (boulders, metal crates, gates), fused crates and closed doors stop the gust. A gust that moves
# nothing costs no charge. A rolling log moves by hand onto plain floor only (it rolls for a crate, not a player);
# two-cell log pieces are not moved by a gust yet.
GUST = {"U": "N", "D": "S", "L": "W", "R": "E"}


def gust_step(lay, state, letter):
    player, boxes, logs, pits, pieces, fused, deep, glue, gale = state
    if gale < 1:
        return None
    move = GUST[letter]
    dx, dy = DIRS[move]
    px, py = player % COLS, player // COLS
    fm = fused_mask(fused)
    k = 1
    target = None
    while True:
        cx, cy = px + k * dx, py + k * dy
        if not (0 <= cx < COLS and 0 <= cy < ROWS):
            return None
        idx = cy * COLS + cx
        b = 1 << idx
        if not (lay.m_interior & b) or (lay.m_solid & b):
            return None
        if (boxes | logs) & b:
            if k >= 2 and not (fm & b) and not (boxes & b and logs & b):
                target = idx
            break
        if fm & b:
            return None
        k += 1
    if target is None:
        return None
    if (logs >> target) & 1:
        # a rolling log only rolls for a crate pushing it, so the gust moves it by hand: onto plain floor only
        dest = target + OFF[move]
        db = 1 << dest
        if not (lay.m_interior & db) or (lay.m_solid & db) or (boxes & db) or (logs & db) or (pits & db) \
                or (deep & db) or (lay.m_plates & db) or (lay.m_ice & db) or (lay.m_switches & db) or (fm & db):
            return None
        logs = (logs & ~(1 << target)) | db
        return (player, boxes, logs, pits, pieces, fused, deep, glue, gale - 1), ("gust", "roll")
    behind = target - OFF[move]
    res = step(lay, (behind, boxes, logs, pits, pieces, fused, deep, glue, gale), move)
    if res is None:
        return None
    moved, events = res
    return (player, moved[1], moved[2], moved[3], moved[4], moved[5], moved[6], glue, gale - 1), ("gust",) + tuple(events)

def glue_step(lay, state, letter):
    """Fuse the single crate in direction `letter` with the crate directly behind it. One glue charge."""
    player, boxes, logs, pits, pieces, fused, deep, glue, gale = state
    if glue < 1:
        return None
    off = OFF[letter]
    c1 = player + off
    c2 = c1 + off
    if not (lay.m_interior & (1 << c1)) or not (lay.m_interior & (1 << c2)):
        return None
    fm = fused_mask(fused)
    for c in (c1, c2):
        if not (boxes & (1 << c)) or (fm & (1 << c)) or (lay.m_arch & (1 << c)):
            return None
    orient = 0 if abs(off) == 1 else 1
    anchor = min(c1, c2)
    new_fused = tuple(sorted(fused + ((anchor, orient),)))
    return (player, boxes, logs, pits, pieces, new_fused, deep, glue - 1, gale), ("glue",)


def push_fused(lay, state, n, off, stay):
    """The player on the far side of a fused crate pushes it. `n` is the fused cell in front of the player."""
    player, boxes, logs, pits, pieces, fused, deep, glue, gale = state
    f = next(x for x in fused if n in fused_cells(x))
    old = set(fused_cells(f))
    new = [c + off for c in old]
    pm = piece_mask(pieces)
    fm_others = fused_mask(x for x in fused if x != f)
    fresh = []
    for c in new:
        if c in old:
            continue
        bit = 1 << c
        if not (lay.m_interior & bit) or (lay.m_solid & bit) or (logs & bit) or (pm & bit) or (fm_others & bit) \
                or (boxes & bit & ~imask(old)):
            return None
        fresh.append(c)
    # a fused crate's cells are both boxes; the single crates around it stay as they are
    lit = not (lay.m_switches & boxes)
    if lit and any((lay.m_beam >> c) & 1 for c in fresh):
        return None
    events = ["push"]
    newp = player if stay else n
    base_boxes = boxes & ~imask(old)
    if all(((pits | deep) >> c) & 1 for c in new):
        # both cells over pits or deep gaps: a deep gap wedges the crate into a bridge, pits are filled
        bridge = any((deep >> c) & 1 for c in new)
        pits_after = pits & ~imask(new)
        deep_after = deep & ~imask(new)
        fused_after = tuple(x for x in fused if x != f)
        return (newp, base_boxes, logs, pits_after, pieces, fused_after, deep_after, glue, gale), \
            tuple(events + (["bridge"] if bridge else ["fill"]))
    # otherwise the crate moves; a cell over a pit or a deep gap keeps it up (it still moves on)
    moved = [c for c in new]
    moved_fused = (min(moved), f[1])
    fused_after = tuple(sorted([x for x in fused if x != f] + [moved_fused]))
    boxes_after = base_boxes | imask(moved)
    # ice: a fused crate that lands on ice keeps sliding as one piece while the way is clear
    lead_ice = any((lay.m_ice >> c) & 1 for c in moved)
    while lead_ice:
        nxt = [c + off for c in moved]
        nxt_ok = True
        nxt_mask = 0
        for c in nxt:
            bit = 1 << c
            if not (lay.m_interior & bit) or (lay.m_solid & bit) or (logs & bit) or (pm & bit) \
                    or (fm_others & bit) or (boxes_after & bit & ~imask(moved)) or (pits & bit) or (deep & bit):
                nxt_ok = False
                break
            nxt_mask |= bit
        if not nxt_ok:
            break
        boxes_after = (boxes_after & ~imask(moved)) | nxt_mask
        moved = nxt
        moved_fused = (min(moved), f[1])
        fused_after = tuple(sorted([x for x in fused if x != f] + [moved_fused]))
        events.append("slide")
        lead_ice = any((lay.m_ice >> c) & 1 for c in moved)
    return (newp, boxes_after, logs, pits, pieces, fused_after, deep, glue, gale), tuple(events)


def push_piece(lay, state, n, boxes_after, bb, off, events, crate=True):
    """Something on cell n pushes the log piece that covers cell bb one step in direction off. The player
    (crate=False) takes cell bb, or a crate (crate=True) takes it. The piece moves both of its cells one step;
    if both land on pits it falls in."""
    player, boxes, logs, pits, pieces, fused, deep, glue, gale = state
    cell = bb.bit_length() - 1
    piece = next(p for p in pieces if cell in piece_cells(p))
    old = set(piece_cells(piece))
    moved = [c + off for c in old]
    others = piece_mask(p for p in pieces if p != piece)
    for c in moved:
        if c in old:
            continue  # a cell the piece already covers
        bit = 1 << c
        if not lay.m_interior & bit or (lay.m_solid & bit) or (logs & bit) or (boxes_after & bit) or (others & bit) \
                or (fused_mask(fused) & bit) or (deep & bit):
            return None
    moved_mask = sum(1 << c for c in moved)
    if all((pits >> c) & 1 for c in moved):
        pits_after = pits & ~moved_mask
        pieces_after = tuple(p for p in pieces if p != piece)
        return (n, boxes_after | bb if crate else boxes_after, logs, pits_after, pieces_after, fused, deep, glue, gale), \
            tuple(events + ["fall"])
    for c in moved:
        if c in old:
            continue
        bit = 1 << c
        if (pits & bit) or (lay.m_plates & bit) or (lay.m_ice & bit) or (lay.m_switches & bit):
            return None
    new_piece = (piece[0] + off, piece[1])
    pieces_after = tuple(sorted([p for p in pieces if p != piece] + [new_piece]))
    return (n, boxes_after | bb if crate else boxes_after, logs, pits, pieces_after, fused, deep, glue, gale), \
        tuple(events + ["roll"])


def slide_end(lay, beyond, off, boxes, logs, pits):
    """Where a crate that was pushed onto index `beyond` finally stops. Only ice makes it keep moving."""
    dest = beyond
    while (lay.m_ice >> dest) & 1:
        nxt = dest + off
        nb = 1 << nxt
        if not (lay.m_interior & nb) or (lay.m_solid & nb) or (pits & nb) or (logs & nb) or (boxes & nb):
            break
        dest = nxt
    return dest


def solved(lay, state):
    return (lay.m_plates & state[1]) == lay.m_plates


def state_cells(state):
    """(player, crates, logs, pits) as cell coordinates, for callers outside the search."""
    player, boxes, logs, pits, pieces, fused, deep, glue, gale = state
    return ((player % COLS, player // COLS), cells_of(boxes), cells_of(logs), cells_of(pits),
            [piece_cells(p) for p in pieces], [fused_cells(f) for f in fused], cells_of(deep), glue, gale)


def replay(lay, path):
    """Play a move string from the spawn. Returns (final state in cells, Counter of events)."""
    state = start_state(lay)
    events = Counter()
    for letter in path:
        res = step(lay, state, letter)
        assert res is not None, f"move {letter} is blocked"
        state, ev = res
        events.update(ev)
    return state_cells(state), events


def heuristic(lay, boxes):
    if boxes in lay.h_cache:
        return lay.h_cache[boxes]
    h = _heuristic(lay, boxes)
    lay.h_cache[boxes] = h
    return h


def _heuristic(lay, boxes):
    """Lower bound on the moves still needed: every uncovered plate needs a crate that walks to it,
    and each push moves a crate one cell. Ice can slide a crate several cells in one move, so the
    bound is switched off on rooms with ice."""
    if lay.ice:
        return 0
    crates = []
    m = boxes
    while m:
        low = m & -m
        crates.append(low.bit_length() - 1)
        m ^= low
    total = 0
    for pi in lay.plate_idx:
        if (boxes >> pi) & 1:
            continue
        px, py = pi % COLS, pi // COLS
        total += min(abs(c % COLS - px) + abs(c // COLS - py) for c in crates)
    return total


def solve(room, max_expanded=None):
    """Solve a room of any size: COLS and ROWS are taken from the room's rows for the search, then restored."""
    global COLS, ROWS, OFF
    saved = (COLS, ROWS, OFF)
    COLS, ROWS = len(room["rows"][0]), len(room["rows"])
    OFF = {letter: d[1] * COLS + d[0] for letter, d in DIRS.items()}  # cell index step for each move
    try:
        return _solve(room, max_expanded)
    finally:
        COLS, ROWS, OFF = saved


def _solve(room, max_expanded=None):
    """A* over the push states. The heuristic never overestimates, so the first solved state is a shortest one.
    With max_expanded, the search gives up after that many expansions and reports steps None with limit True."""
    lay = Layout(room)
    if not lay.plates:
        return None
    start = start_state(lay)
    best = {start: 0}
    parent = {start: None}
    heap = [(heuristic(lay, start[1]), 0, start)]
    expanded = 0
    while heap:
        _, g, state = heapq.heappop(heap)
        if g > best[state]:
            continue
        if solved(lay, state):
            moves = []
            cur = state
            while parent[cur] is not None:
                prev, letter = parent[cur]
                moves.append(letter)
                cur = prev
            path = "".join(reversed(moves))
            final, events = replay(lay, path)
            return {
                "steps": len(path),
                "pushes": events["push"],
                "explored": expanded,
                "path": path,
                "events": events,
                "final": final,
            }
        expanded += 1
        if max_expanded is not None and expanded > max_expanded:
            break
        for letter in list(DIRS) + (["n", "s", "w", "e"] if lay.glue else []) + (list(GUST) if lay.gale else []):
            res = step(lay, state, letter)
            if res is None:
                continue
            new, _ = res
            if bin(new[1]).count("1") < len(lay.plates):
                continue  # a crate fell into a pit: too few crates left to cover the plates
            ng = g + 1
            if new not in best or ng < best[new]:
                best[new] = ng
                parent[new] = (state, letter)
                heapq.heappush(heap, (ng + heuristic(lay, new[1]), ng, new))
    return {"steps": None, "pushes": None, "explored": expanded, "path": None, "events": Counter(), "final": None,
            "limit": bool(heap)}


def parse(room):
    """(cells the player cannot enter before solving, plates, crate cells)."""
    lay = Layout(room)
    pieces = set(c for p in lay.pieces for c in piece_cells(p))
    return lay.solid | lay.pits | lay.logs | pieces | lay.deep, lay.plates, lay.boxes


def describe(events):
    names = ["push", "fill", "roll", "beam_pass"]
    return ", ".join(f"{n} {events.get(n, 0)}" for n in names)


def main():
    data = json.loads(ROOMS_FILE.read_text(encoding="utf-8"))
    failed = False
    for rid in sorted(data):
        room = data[rid]
        result = solve({"spawn": room["spawn"], "rows": room["rows"]})
        if result is None:
            print(f"{rid}: no crate puzzle")
            continue
        if result["steps"] is None:
            failed = True
            print(f"{rid}: UNSOLVABLE (explored {result['explored']} states)")
        else:
            print(f"{rid}: solvable, shortest {result['steps']} moves, {result['pushes']} pushes, "
                  f"explored {result['explored']} states, events: {describe(result['events'])}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
