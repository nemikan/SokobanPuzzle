"""Hand-drawn hero frames for the side and back views, in the Tiny Dungeon hero's palette (16x16, pixel by pixel).

Each view is 16 rows of 16 characters. Palette:
  . transparent   a outline   b hair (dark)   c hair/pants (mid brown)   d skin
  e eye           f skin shadow   g shirt   h shirt shade
Front (S) is the pack's own sprite. W is E mirrored. Walk and push frames are built from the idle frame in pack_import.py.
"""

PALETTE = {
    ".": None,
    "a": (48, 24, 48, 255),
    "b": (96, 48, 48, 255),
    "c": (168, 96, 72, 255),
    "d": (240, 192, 120, 255),
    "e": (24, 24, 48, 255),
    "f": (216, 144, 96, 255),
    "g": (192, 192, 216, 255),
    "h": (120, 144, 168, 255),
}

# facing east: hair at the back (left), one eye, nose on the right, one arm forward, legs apart
EAST = [
    "................",
    "......aaaaa.....",
    ".....abbbbbba...",
    ".....abbbcccaa..",
    ".....abbccdcdaa.",
    ".....abccdedda..",
    "......aaffffa...",
    "......aaddda....",
    ".....aaggggaa...",
    "....aagghhggaa..",
    "...aaggggggghaa.",
    "...aahhggggaa...",
    "....aacaacaa....",
    "....accaacca....",
    "....aaaaaaaa....",
    "................",
]

# facing south (away from the viewer): hair covers the head, no eyes, the back of the shirt
BACK = [
    "................",
    "......aaaaa.....",
    ".....abbbbbba...",
    "....abbbbbbbba..",
    "....abbbbbbbba..",
    "....abbbbbbbba..",
    "....aabbbbbbaa..",
    "....aaggggggaa..",
    "...aaggggggggaa.",
    "..aahggggggggha.",
    "..aahgggggggghaa",
    "..aahhggggggaa..",
    "...aacaaaacaa...",
    "...accaaaaccaa..",
    "...aaaaaaaaaa...",
    "................",
]


def to_rows(rows):
    for r in rows:
        assert len(r) == 16, (len(r), r)
    return rows
