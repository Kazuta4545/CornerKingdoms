"""Cave dungeon sprites for the sprite maker.

Lives here: dungeon floor tiles, props, dungeon units (DUNGEON_ROWS), the
boss, dungeon icons, bolts are in tools/sprites/fx.py, and make_dungeon
which assembles the whole set.
Shared palette, Canvas and helpers come from tools/sprites/core.py; the
entry point is tools/make_sprites.py (see tools/sprites/README.md).
"""
from __future__ import annotations

import hashlib
import io
import json
import random
import sys
from pathlib import Path

from PIL import Image
from .core import Canvas, finish_unit, grit, rows_to
from .fx import flash_frames, flash_of, make_bolts


# --------------------------------------------------------------------------
# Cave dungeons (dungeon chat): stone floor, walls, stair, door, blood, torch,
# skeleton, skeleton mage, boss, bolt, toolbar/HUD icons. All original.
# --------------------------------------------------------------------------
def _floor_tile(variant: int) -> Canvas:
    """16 x 16 flagstones: flat grey1 slabs with thin grey0 joints and a little
    grit, kept low-contrast so the brick walls stand out against the floor."""
    rnd = random.Random(500 + variant)
    cv = Canvas(16, 16)
    cv.rect(0, 0, 15, 15, "grey1")
    joints = [
        [("h", 0, 0, 15), ("v", 0, 0, 15), ("h", 8, 0, 15), ("v", 10, 1, 7), ("v", 5, 9, 15)],
        [("h", 0, 0, 15), ("v", 0, 0, 15), ("v", 8, 1, 15), ("h", 9, 1, 7)],
        [("h", 0, 0, 15), ("v", 0, 0, 15), ("h", 10, 1, 15), ("v", 11, 11, 15)],
        [("h", 0, 0, 15), ("v", 0, 0, 15), ("h", 6, 1, 15), ("v", 6, 1, 5), ("v", 12, 7, 15)],
    ]
    for kind, at, a0, a1 in joints[variant]:
        if kind == "h":
            cv.hline(a0, a1, at, "grey0")
        else:
            cv.vline(at, a0, a1, "grey0")
    for _ in range(5):                         # grit
        cv.px(rnd.randint(2, 14), rnd.randint(2, 14), rnd.choice(["grey0", "shadow"]))
    grit(cv, 700 + variant, "grey1", share=0.24, cracks=1, dark="grey0")   # C-gothic: dither + crack
    for _ in range(2):
        cv.px(rnd.randint(2, 14), rnd.randint(2, 14), "grey2")
    if variant == 2:                           # a crack
        x, y = 4, 2
        for _ in range(6):
            cv.px(x, y, "grey0")
            x += rnd.choice([0, 1])
            y += 1
    return cv


def make_dungeon_tiles():
    files = []
    for v in range(4):
        files.append(_floor_tile(v).save(f"dungeon/floor_{v}.png"))
    # wall top: dark rock seen from above
    rnd = random.Random(611)
    cv = Canvas(16, 16)
    cv.rect(0, 0, 15, 15, "shadow")
    for _ in range(26):
        cv.px(rnd.randint(0, 15), rnd.randint(0, 15), rnd.choice(["grey0", "grey0", "outline"]))
    files.append(cv.save("dungeon/wall_top.png"))
    # wall face: dark cap, light bricks with grey1 mortar, dark line at the foot
    cv = Canvas(16, 16)
    cv.rect(0, 0, 15, 15, "grey2")
    cv.rect(0, 0, 15, 2, "shadow")
    cv.hline(0, 15, 3, "outline")
    rows = [(4, 6, 0), (8, 10, 4), (12, 13, 2)]
    for (y0, y1, off) in rows:
        cv.hline(0, 15, y1 + 1, "grey1")
        for x in range(off, 16, 8):
            cv.vline(x, y0, y1, "grey1")
            cv.hline(x + 1, min(x + 6, 15), y0, "grey3")
    cv.hline(0, 15, 15, "outline")
    for (x, y) in ((3, 9), (12, 5), (9, 13)):
        cv.px(x, y, "grey1")
    files.append(cv.save("dungeon/wall_face.png"))
    # stair going up: lighter steps, with the top step brightest
    cv = Canvas(16, 16)
    cv.rect(0, 0, 15, 15, "grey0")
    steps = [("grey4", "grey3"), ("grey3", "grey2"), ("grey2", "grey1"), ("grey1", "grey0")]
    for i, (top, face) in enumerate(steps):
        y = 1 + i * 4
        cv.hline(2, 13, y, top)
        cv.rect(2, y + 1, 13, y + 2, face)
        cv.hline(2, 13, y + 3, "outline")
    cv.vline(1, 0, 15, "outline")
    cv.vline(14, 0, 15, "outline")
    cv.px(8, 2, "gold3")    # a little worn-gold edge so the exit reads
    cv.px(7, 2, "gold2")
    files.append(cv.save("dungeon/stairs.png"))
    return files


def _door(cracked: bool) -> Canvas:
    cv = Canvas(16, 16)
    cv.rect(0, 0, 15, 15, "outline")
    cv.rect(1, 1, 14, 15, "brown2")
    for x in (4, 8, 12):                       # planks
        cv.vline(x, 1, 15, "brown1")
    for x in (2, 6, 10):
        cv.vline(x, 1, 15, "brown3")
    for y in (3, 11):                          # iron bands + rivets
        cv.hline(1, 14, y, "grey1")
        cv.hline(1, 14, y + 1, "grey0")
        for x in (2, 7, 13):
            cv.px(x, y, "grey3")
    cv.rect(10, 7, 11, 8, "gold1")             # ring handle
    cv.px(10, 8, "gold0")
    if cracked:
        for (x, y) in ((5, 1), (5, 2), (6, 5), (6, 6), (5, 7), (4, 9), (5, 12), (6, 13), (6, 14),
                       (11, 2), (12, 5), (12, 6), (11, 13)):
            cv.px(x, y, "outline")
        for (x, y) in ((7, 6), (4, 8), (13, 6), (7, 14)):
            cv.px(x, y, "brown4")
    return cv


def make_dungeon_props():
    files = []
    d0 = _door(False)
    files.append(d0.save("dungeon/door_0.png"))
    files.append(_door(True).save("dungeon/door_1.png"))
    files.append(flash_of(16, 16, d0.get).save("dungeon/door_w.png"))   # hit flash
    cv = Canvas(16, 16)                        # broken door: splinters on the floor
    rows_to(cv, [
        "................",
        "o..............o",
        "oBb..........bBo",
        "obB..........Bbo",
        "o..............o",
        "................",
        "....bB...b......",
        "...BbbB..Bb.....",
        "......gg...bB...",
        "..b...gg..BbbB..",
        ".Bbb........b...",
        "......bBb.......",
        "..g..BbbbB...g..",
        ".......b........",
        "................",
        "................"], {"o": "outline", "B": "brown1", "b": "brown3", "g": "grey1"})
    files.append(cv.save("dungeon/door_broken.png"))
    blood = [
        ["................",
         "................",
         "......r.........",
         "....rRRr..r.....",
         "...rRRRRr.......",
         "...rRRRRRr......",
         "....rRRRr.......",
         ".....rr.........",
         "..........r.....",
         "................",
         ".r..............",
         "................",
         "................",
         "................",
         "................",
         "................"],
        ["................",
         "................",
         "................",
         "................",
         "................",
         ".........r......",
         "..r....rRRr.....",
         "......rRRRRr..r.",
         ".....rRRRRRRr...",
         "......rRRRRr....",
         ".......rrRr.....",
         "...........r....",
         "....r...........",
         "................",
         "................",
         "................"],
        ["................",
         "................",
         "................",
         "................",
         "................",
         "................",
         "................",
         "..r.............",
         "...rr...........",
         "...rRr.r........",
         "....rRRRr.......",
         ".....rRRr...r...",
         "......rr........",
         "........r.......",
         "................",
         "................"],
    ]
    for i, rows in enumerate(blood):
        cv = Canvas(16, 16)
        rows_to(cv, rows, {"r": "red0", "R": "red1"})
        files.append(cv.save(f"dungeon/blood_{i}.png"))
    flames = [
        ["...w....",
         "..wyw...",
         "..yYy...",
         ".rYWYr..",
         ".rYWYr..",
         "..rYr...",
         "...h....",
         "...h....",
         "...h....",
         "..iii...",
         "...i....",
         "........"],
        ["....w...",
         "...wy...",
         "..yYyr..",
         ".rYWYr..",
         "..YWYr..",
         "..rYr...",
         "...h....",
         "...h....",
         "...h....",
         "..iii...",
         "...i....",
         "........"],
        ["..w.....",
         "..yw....",
         ".ryYy...",
         ".rYWY...",
         ".rYWYr..",
         "..rYr...",
         "...h....",
         "...h....",
         "...h....",
         "..iii...",
         "...i....",
         "........"],
    ]
    for i, rows in enumerate(flames):
        cv = Canvas(8, 12)
        rows_to(cv, rows, {"w": "gold3", "y": "gold2", "Y": "gold2", "W": "white", "r": "red3",
                           "h": "brown2", "i": "grey2"})
        files.append(cv.save(f"dungeon/torch_{i}.png"))
    return files


DUNGEON_ROWS = {
    # Skeleton: bare skull, rib cage, rusty short sword. Faces right.
    "skeleton": {
        "key": {"k": "white", "K": "grey4", "e": "outline", "r": "grey3", "R": "grey4",
                "w": "grey2", "W": "grey3", "h": "brown2", "l": "grey3"},
        "body": ["...KkK...",
                 "...eke...",
                 "....K...W",
                 "..RrRr..W",
                 "..rRrR..W",
                 "...rr..hh",
                 "...RR...."],
        "legs": [["...l.l...", "...l.l...", "...l.l..."],
                 ["...l.l...", "..l...l..", "..l...l.."]],
        "attack": ["...KkK...",
                   "...eke...",
                   "....K....",
                   "..RrRr...",
                   "..rRrRhWW",
                   "...rr....",
                   "...RR...."],
    },
    # Skeleton mage ("Bone Caller"): purple hood, skull face, staff with a glowing orb.
    "skelmage": {
        "key": {"p": "purple", "P": "red0", "k": "grey4", "e": "outline", "s": "brown3",
                "o": "white", "O": "blue2", "l": "purple", "f": "grey3"},
        "body": ["...pPp.o.",
                 "..pppp.O.",
                 "..pkek.s.",
                 "..pppp.s.",
                 "..pPpp.s.",
                 "..pppp.s.",
                 "...pp..s."],
        "legs": [["...p.p...", "...f.f...", "...f.f..."],
                 ["...p.p...", "..f...f..", "..f...f.."]],
        "attack": ["...pPp...",
                   "..pppp..o",
                   "..pkek.oO",
                   "..pppfs..",
                   "..pPpp...",
                   "..pppp...",
                   "...pp...."],
    },
}


def make_dungeon_units():
    """units/skeleton_*, skelmage_* (11 x 12, frames 0-2) like the town units."""
    files = []
    for kind, spec in DUNGEON_ROWS.items():
        frames = [spec["body"] + spec["legs"][0], spec["body"] + spec["legs"][1],
                  spec["attack"] + spec["legs"][0]]
        for f, rows in enumerate(frames):
            cv = Canvas(11, 12)
            rows_to(cv, rows, spec["key"], 1, 1)
            finish_unit(cv)
            files.append(cv.save(f"units/{kind}_{f}.png"))
    return files


def _line(cv: Canvas, x0, y0, x1, y1, c, thick=1):
    n = max(abs(x1 - x0), abs(y1 - y0), 1)
    for i in range(n + 1):
        x = round(x0 + (x1 - x0) * i / n)
        y = round(y0 + (y1 - y0) * i / n)
        for t in range(thick):
            cv.px(x + (t if abs(y1 - y0) > abs(x1 - x0) else 0), y + (0 if abs(y1 - y0) > abs(x1 - x0) else t), c)


def _boss(frame: int) -> Canvas:
    """32 x 32 big skeleton warden with a crown and a huge sword. Faces right.
    frame 0/1 walk, 2 swing landed (sword low in front), 3 wind-up (sword high)."""
    cv = Canvas(32, 32)
    # legs
    if frame == 1:
        legs = [((12, 22), (10, 29)), ((17, 22), (19, 29))]
    else:
        legs = [((12, 22), (12, 29)), ((17, 22), (17, 29))]
    for (a, b) in legs:
        _line(cv, a[0], a[1], b[0], b[1], "grey3", 2)
        cv.rect(b[0] - 1, b[1], b[0] + 2, b[1] + 1, "grey1")      # iron boots
    # pelvis + spine
    cv.rect(11, 20, 19, 22, "grey3")
    cv.hline(12, 18, 21, "grey2")
    cv.vline(15, 12, 20, "grey4")
    # dark armour plates over the ribs
    cv.rect(10, 11, 20, 18, "grey0")
    cv.rect(11, 12, 19, 17, "grey1")
    for y in (13, 15, 17):
        cv.hline(11, 19, y, "grey3")
    cv.vline(15, 12, 17, "grey4")
    cv.rect(8, 10, 11, 12, "grey2")     # shoulder plates
    cv.rect(19, 10, 22, 12, "grey2")
    cv.hline(8, 11, 10, "grey3")
    cv.hline(19, 22, 10, "grey3")
    # skull
    cv.rect(12, 3, 18, 9, "grey4")
    cv.rect(13, 2, 17, 2, "white")
    cv.rect(13, 5, 14, 6, "outline")     # eye sockets
    cv.rect(16, 5, 17, 6, "outline")
    cv.px(14, 6, "red3")                 # embers in the eyes
    cv.px(17, 6, "red3")
    cv.hline(13, 17, 8, "grey2")
    for x in (13, 15, 17):
        cv.px(x, 9, "outline")           # teeth gaps
    # crown
    cv.hline(12, 18, 1, "gold1")
    for x in (12, 15, 18):
        cv.px(x, 0, "gold2")
    cv.px(15, 1, "red2")
    # back arm (left)
    _line(cv, 9, 12, 8, 18, "grey3", 1)
    # sword arm + sword
    if frame == 3:      # raised high behind the head
        hand = (21, 5)
        _line(cv, 21, 12, hand[0], hand[1], "grey3", 1)
        _line(cv, hand[0], hand[1], 9, 0, "grey4", 2)       # blade up-left
        _line(cv, hand[0] - 1, hand[1] + 1, 10, 1, "grey2", 1)
        cv.rect(hand[0] - 1, hand[1] - 1, hand[0] + 1, hand[1] + 1, "gold2")
    elif frame == 2:    # swung down in front
        hand = (23, 17)
        _line(cv, 21, 12, hand[0], hand[1], "grey3", 1)
        _line(cv, hand[0], hand[1], 31, 27, "grey4", 2)
        _line(cv, hand[0] + 1, hand[1] - 1, 31, 25, "grey2", 1)
        cv.rect(hand[0] - 1, hand[1] - 1, hand[0] + 1, hand[1] + 1, "gold2")
    else:               # held up in front
        hand = (23, 15)
        _line(cv, 21, 12, hand[0], hand[1], "grey3", 1)
        _line(cv, hand[0], hand[1] - 1, 26, 1, "grey4", 2)
        _line(cv, hand[0] + 2, hand[1] - 2, 28, 2, "grey2", 1)
        cv.rect(hand[0] - 2, hand[1], hand[0] + 2, hand[1], "gold1")   # cross guard
        cv.px(hand[0], hand[1] + 1, "gold2")
    finish_unit(cv)
    return cv


def make_boss():
    files = []
    for f in range(4):
        files.append(_boss(f).save(f"units/boss_{f}.png"))
    return files


def make_dungeon_flash():
    """White hit-flash copies of the dungeon unit frames on disk."""
    return flash_frames((("skeleton", 3), ("skelmage", 3), ("boss", 4)))


def make_dungeon_icons():
    files = []
    cv = Canvas(16, 16)                 # town view: a little house
    rows_to(cv, [
        "................",
        "................",
        ".......RR.......",
        "......RrrR......",
        ".....RrrrrR.....",
        "....RrrrrrrR....",
        "...RrrrrrrrrR...",
        "....wwwwwwww....",
        "....wwddwwww....",
        "....wwddwwgw....",
        "....wwddwwww....",
        "....wwddwwww....",
        "...GGGGGGGGGG...",
        "................",
        "................",
        "................"], {"R": "red2", "r": "red1", "w": "brown5", "d": "brown1", "g": "blue2",
                              "G": "green3"})
    cv.outline()
    files.append(cv.save("icons/town_view.png"))
    cv = Canvas(16, 16)                 # leave: steps going up + arrow
    rows_to(cv, [
        "................",
        "..........W.....",
        ".........WWW....",
        "........WWWWW...",
        "..........W.....",
        "..........W.....",
        "..........aaaa..",
        "..........bbbb..",
        ".......aaaaaaa..",
        ".......bbbbbbb..",
        "....aaaaaaaaaa..",
        "....bbbbbbbbbb..",
        ".aaaaaaaaaaaaa..",
        ".bbbbbbbbbbbbb..",
        "................",
        "................"], {"W": "gold2", "a": "grey3", "b": "grey1"})
    cv.outline()
    files.append(cv.save("icons/leave.png"))
    cv = Canvas(8, 8)                   # HUD view button: stairs
    rows_to(cv, [
        "........",
        ".....aa.",
        ".....bb.",
        "...aaaa.",
        "...bbbb.",
        ".aaaaaa.",
        ".bbbbbb.",
        "........"], {"a": "grey3", "b": "grey1"})
    cv.outline()
    files.append(cv.save("ui/view_toggle.png"))
    return files


def make_dungeon():
    files = make_dungeon_tiles()
    files += make_dungeon_props()
    files += make_dungeon_units()
    files += make_boss()
    files += make_dungeon_flash()
    files += make_bolts()
    files += make_dungeon_icons()
    return files
