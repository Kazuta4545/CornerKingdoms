"""Buildings for the sprite maker.

Lives here: farm, house, storehouse, watchtower, woodcutter, quarry, market,
manor, keep, barracks, archery range, research, monument, the storehouse
yard and resource piles and the village camp hall. Walls are in
tools/sprites/walls.py, building sites in tools/sprites/sites.py and the
wolf Den in tools/sprites/units.py.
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
from .core import C, CLEAR, Canvas, _blob, finish, grit, rows_to
from .fx import flash_of


# --------------------------------------------------------------------------
# Buildings (3/4 top-down view, roofs seen from above, front walls below)
# --------------------------------------------------------------------------
def make_farm(frame: int = 0):
    """frame 0 = farm.png, frame 1 = farm_1.png (crops lean one pixel: sway)."""
    cv = Canvas(32, 32)
    # field: crop rows inside a wooden fence
    cv.rect(1, 1, 29, 29, "brown2")
    for y in range(3, 28):
        row = (y - 3) % 3
        for x in range(3, 28):
            if row == 0:
                cv.px(x, y, "gold1" if (x + y + frame) % 4 else "gold0")
            elif row == 1:
                cv.px(x, y, "gold2" if (x * 3 + y + frame * 3) % 5 else "gold3")
            else:
                cv.px(x, y, "brown1" if x % 2 else "brown2")
    # wheat ear tips sticking up on the light rows (lean right on frame 1)
    for x in range(4 + frame, 27 + frame, 3):
        for y in range(4, 28, 3):
            cv.px(x, y - 1, "gold3")
    # path into the field
    cv.rect(14, 21, 16, 29, "brown3")
    cv.vline(14, 21, 29, "brown2")
    cv.px(16, 24, "brown4")
    cv.px(15, 27, "brown4")
    # fence (posts every 4 px, rails between)
    for i in range(1, 30):
        for (x, y) in ((i, 1), (i, 29), (1, i), (29, i)):
            cv.px(x, y, "brown3")
    for i in range(1, 30, 4):
        for (x, y) in ((i, 1), (i, 29), (1, i), (29, i)):
            cv.px(x, y, "brown4")
    for x in range(14, 17):  # gate gap
        cv.px(x, 29, "brown3")
    # barn in the top-left corner
    bx, by = 2, 2
    cv.rect(bx, by, bx + 12, by + 6, "red1")          # roof
    cv.hline(bx, bx + 12, by, "red3")                  # roof highlight
    for x in range(bx, bx + 13, 2):
        cv.vline(x, by + 1, by + 6, "red2")            # roof planks
    cv.hline(bx, bx + 12, by + 6, "red0")              # roof eave
    cv.rect(bx, by + 7, bx + 12, by + 11, "brown3")    # front wall
    for x in range(bx, bx + 13, 3):
        cv.vline(x, by + 7, by + 11, "brown2")
    cv.rect(bx + 5, by + 8, bx + 7, by + 11, "brown0")  # door
    cv.px(bx + 6, by + 8, "brown1")
    cv.px(bx + 2, by + 8, "gold2")                     # little window glow
    cv.px(bx + 10, by + 8, "gold2")
    # scarecrow (red shirt and dark hat so it stands out from the wheat)
    cv.vline(23, 13, 17, "brown0")
    cv.hline(21, 25, 13, "brown1")
    cv.rect(22, 12, 24, 14, "red2")
    cv.px(22, 12, "red3")
    cv.px(23, 11, "brown5")
    cv.hline(22, 24, 10, "brown0")
    cv.px(23, 9, "brown0")
    finish(cv)
    return cv.save("buildings/farm.png" if frame == 0 else f"buildings/farm_{frame}.png")


def make_house():
    cv = Canvas(32, 32)
    # roof (gable seen from above): rows 3..17
    x0, x1 = 3, 27
    # Two slopes meet at the ridge (row 10): the far slope faces the light
    # (red3 tiles, red2 lines), the near (front) slope is one step darker but
    # still bright: red2 tiles with red1 lines and red3 sunlit tile edges.
    # Each tile course is 3 rows: a thin shadow line, then tile faces with one
    # gap pixel every 4 px, staggered per course so it doesn't form stripes.
    for y in range(3, 18):
        near = y > 10
        course = (y - 3) // 3 if not near else (y - 11) // 3
        row = (y - 3) % 3 if not near else (y - 11) % 3
        for x in range(x0, x1 + 1):
            if near:
                c = "red2"
                if row == 2:
                    c = "red1"                                # course shadow
                elif row == 0 and (x + course * 2) % 4 == 0:
                    c = "red1"                                # tile gap
                elif row == 0 and (x + course * 2) % 4 == 1:
                    c = "red3"                                # tile edge catching light
            else:
                c = "red3"
                if row == 0:
                    c = "red2"                                # course shadow
                elif row == 1 and (x + course * 2) % 4 == 0:
                    c = "red2"                                # tile gap
                elif row == 1 and (x + course * 2) % 4 == 1:
                    c = "brown5"                              # sunlit tile edge
            cv.px(x, y, c)
    cv.hline(x0, x1, 10, "red3")      # ridge cap
    cv.hline(x0, x1, 11, "red1")      # thin shadow under the ridge
    cv.hline(x0, x1, 3, "red2")
    cv.hline(x0, x1, 17, "red0")      # eave
    # chimney
    cv.rect(21, 1, 24, 7, "grey2")
    cv.hline(21, 24, 1, "grey3")
    cv.vline(24, 2, 7, "grey1")
    cv.px(22, 4, "grey1")
    cv.px(23, 6, "grey1")
    cv.hline(20, 25, 0, "grey0")
    # front wall: plaster with timber frame, rows 18..28
    cv.rect(x0, 18, x1, 28, "brown5")
    cv.hline(x0, x1, 18, "brown1")    # eave shadow
    cv.hline(x0, x1, 28, "brown1")    # sill beam
    for x in (x0, 9, 21, x1):
        cv.vline(x, 18, 28, "brown2")
    for y in range(19, 28):            # diagonal braces
        cv.px(x0 + (y - 19) * 6 // 9, y, "brown2")
        cv.px(x1 - (y - 19) * 6 // 9, y, "brown2")
    for y in range(20, 27):            # plaster shading
        cv.px(x0 + 1 + (y % 2), y, "brown4")
    # door
    cv.rect(13, 21, 17, 28, "brown1")
    cv.hline(14, 16, 20, "brown1")
    cv.vline(15, 21, 28, "brown0")
    cv.px(16, 25, "gold2")
    cv.hline(12, 18, 28, "grey2")      # step
    # windows with shutters
    for wx in (5, 23):
        cv.rect(wx, 21, wx + 2, 24, "blue1")
        cv.px(wx, 21, "blue2")
        cv.px(wx + 1, 21, "blue2")
        cv.px(wx + 2, 24, "blue0")
        cv.vline(wx - 1, 21, 24, "green2")
        cv.vline(wx + 3, 21, 24, "green2")
        cv.hline(wx - 1, wx + 3, 25, "brown3")
    # flower box under left window
    cv.px(5, 26, "red3")
    cv.px(7, 26, "white")
    finish(cv)
    return cv.save("buildings/house.png")


def make_storehouse():
    cv = Canvas(16, 16)
    # plank roof rows 1..7
    cv.rect(1, 1, 13, 7, "brown3")
    for x in range(1, 14, 2):
        cv.vline(x, 1, 7, "brown2")
    cv.hline(1, 13, 1, "brown4")
    cv.hline(1, 13, 7, "brown1")
    cv.hline(1, 13, 4, "brown4")
    # stone walls rows 8..13
    cv.rect(1, 8, 13, 13, "grey2")
    for y in range(8, 14):
        off = 0 if y % 2 else 2
        for x in range(1 + off, 14, 4):
            cv.px(x, y, "grey1")
    cv.hline(1, 13, 8, "grey3")
    # big double door
    cv.rect(5, 9, 9, 13, "brown1")
    cv.vline(7, 9, 13, "brown0")
    cv.px(6, 10, "brown2")
    cv.px(8, 10, "brown2")
    # crate outside
    cv.rect(11, 11, 13, 13, "brown4")
    cv.px(11, 11, "brown5")
    cv.px(13, 13, "brown2")
    cv.px(12, 12, "brown2")
    grit(cv, 101, ("grey1", "grey2"), share=0.16, cracks=1)   # C-gothic stone grit
    finish(cv)
    return cv.save("buildings/storehouse.png")


def make_watchtower():
    cv = Canvas(16, 16)
    rows_to(cv, [
        "................",
        "..b.b.bb.b.b....",
        "..bbbbbbbbbb....",
        "..aaaaaaaaaa....",
        "...gggggggg.....",
        "...gGgggGggg....",
        "...gggddgggg....",
        "...gGgggGggg....",
        "...gggggggg.....",
        "...ggGggggg.....",
        "...gggBBgggg....",
        "...gGgBBgGgg....",
        "...ggg..gggg....",
        "..hhhhhhhhhh....",
        "................",
        "................"], {"b": "brown3", "a": "brown1", "g": "grey2", "G": "grey1", "d": "outline", "B": "brown1", "h": "grey1"})
    grit(cv, 102, ("grey1", "grey2"), share=0.16, cracks=1)   # C-gothic stone grit
    finish(cv)
    return cv.save("buildings/watchtower.png")


def make_woodcutter():
    cv = Canvas(16, 16)
    # pine tree on the right
    # pine tree (narrower bottom row and shifted left so its outline and
    # shadow stay inside the 16 px tile)
    tree = [(9, 1, 1), (8, 2, 3), (8, 3, 3), (7, 4, 5), (7, 5, 5),
            (6, 6, 7), (6, 7, 7), (6, 8, 7)]
    for (x, y, w) in tree:
        for i in range(w):
            c = "green3" if i < w // 2 else "green1"
            if i == 0:
                c = "green4"
            cv.px(x + i, y, c)
    cv.vline(9, 9, 10, "brown1")
    # log pile bottom-left (end grain circles)
    for (lx, ly) in ((1, 11), (4, 11), (7, 11), (2, 8), (5, 8)):
        cv.rect(lx, ly, lx + 2, ly + 2, "brown4")
        cv.px(lx + 1, ly + 1, "brown3")
        cv.px(lx + 2, ly + 2, "brown2")
        cv.px(lx, ly, "brown5")
    # stump with axe
    cv.rect(11, 12, 13, 13, "brown2")
    cv.hline(11, 13, 11, "brown4")
    cv.vline(12, 8, 10, "brown3")       # axe handle
    cv.rect(13, 8, 14, 9, "grey3")      # axe head
    cv.px(14, 9, "grey2")
    finish(cv)
    return cv.save("buildings/woodcutter.png")


def make_quarry():
    cv = Canvas(32, 32)
    rnd = random.Random(7)
    # rocky ground
    cv.rect(1, 1, 29, 29, "grey2")
    for y in range(1, 30):
        for x in range(1, 30):
            r = rnd.random()
            if r < 0.12:
                cv.px(x, y, "grey3")
            elif r < 0.2:
                cv.px(x, y, "grey1")
    # stepped pit (terraces get darker going down)
    for (inset, c, lip) in ((5, "grey1", "grey3"), (8, "grey0", "grey2"), (11, "shadow", "grey1")):
        cv.rect(inset + 2, inset, 27 - inset, 25 - inset, c)
        cv.hline(inset + 2, 27 - inset, inset, lip)
    cv.px(15, 15, "blue0")                # puddle at the bottom
    cv.px(16, 15, "blue1")
    # cut blocks stacked bottom-right
    for (bx, by) in ((20, 23), (24, 23), (22, 20)):
        cv.rect(bx, by, bx + 3, by + 2, "grey4")
        cv.hline(bx, bx + 3, by + 2, "grey2")
        cv.vline(bx + 3, by, by + 2, "grey2")
    # wooden crane top-left
    cv.vline(3, 3, 12, "brown2")
    cv.vline(4, 3, 12, "brown1")
    cv.hline(3, 11, 3, "brown3")
    cv.vline(11, 4, 8, "grey0")          # rope
    cv.rect(10, 9, 12, 10, "grey3")      # hanging stone
    # cart bottom-left
    cv.rect(3, 22, 8, 24, "brown3")
    cv.hline(3, 8, 22, "brown4")
    cv.rect(4, 21, 7, 21, "grey3")       # rocks in cart
    cv.px(4, 25, "outline")
    cv.px(7, 25, "outline")
    grit(cv, 103, ("grey1", "grey2"), share=0.16, cracks=1)   # C-gothic stone grit
    finish(cv)
    return cv.save("buildings/quarry.png")


def make_market():
    cv = Canvas(32, 32)
    # cobblestone plaza
    cv.rect(1, 1, 29, 29, "grey3")
    for y in range(1, 30):
        for x in range(1, 30):
            if (y % 3 == 0) or ((x + (y // 3) * 2) % 4 == 0):
                cv.px(x, y, "grey2")
    # two stalls with striped awnings
    for (sx, sy, stripe, goods) in ((3, 4, "red2", "red3"), (16, 4, "blue1", "green4")):
        for x in range(sx, sx + 11):
            c = stripe if ((x - sx) // 2) % 2 == 0 else "white"
            cv.vline(x, sy, sy + 5, c)
        cv.hline(sx, sx + 10, sy, "white")
        cv.hline(sx, sx + 10, sy + 5, "outline")
        for x in range(sx, sx + 11, 2):   # scalloped edge
            cv.px(x, sy + 6, stripe)
        cv.rect(sx, sy + 7, sx + 10, sy + 10, "brown3")   # counter
        cv.hline(sx, sx + 10, sy + 7, "brown4")
        for x in range(sx + 1, sx + 10, 2):               # goods on counter
            cv.px(x, sy + 8, goods)
        cv.vline(sx, sy + 7, sy + 12, "brown1")
        cv.vline(sx + 10, sy + 7, sy + 12, "brown1")
    # banner pole with purple flag in the middle
    cv.vline(15, 15, 27, "brown1")
    cv.px(15, 14, "gold2")
    cv.rect(16, 15, 20, 18, "purple")
    cv.px(18, 16, "gold2")
    cv.px(20, 18, "shadow")
    # sacks and coin chest
    cv.rect(4, 20, 7, 23, "brown5")
    cv.px(5, 19, "brown4")
    cv.hline(4, 7, 23, "brown3")
    cv.rect(22, 21, 26, 24, "brown2")
    cv.hline(22, 26, 21, "gold1")
    cv.px(23, 20, "gold3")
    cv.px(25, 20, "gold2")
    cv.px(24, 22, "gold2")
    finish(cv)
    return cv.save("buildings/market.png")


# --------------------------------------------------------------------------
# Manor (2x2): stone hall with a slate roof (the Gold/Stone building)
# --------------------------------------------------------------------------
def make_manor():
    cv = Canvas(32, 32)
    x0, x1 = 2, 28
    # hipped slate roof rows 2..14, lit far half, darker near half
    for y in range(2, 15):
        inset = max(0, 4 - (y - 2)) if y < 6 else 0
        for x in range(x0 + inset, x1 - inset + 1):
            near = y > 8
            c = "blue1" if near else "blue2"
            if (y - 2) % 3 == 0:
                c = "blue0" if near else "blue1"              # course line
            elif (x + (y // 3) * 2) % 5 == 0:
                c = "blue0" if near else "blue1"              # slate gap
            cv.px(x, y, c)
    cv.hline(x0 + 4, x1 - 4, 2, "grey4")    # ridge
    cv.px(15, 1, "gold2")                    # finial
    cv.px(15, 0, "gold3")
    cv.hline(x0, x1, 14, "blue0")           # eave
    # front wall rows 15..28: cut stone blocks
    cv.rect(x0, 15, x1, 28, "grey3")
    for y in range(15, 29):
        if (y - 15) % 3 == 2:
            cv.hline(x0, x1, y, "grey2")     # mortar course
        else:
            off = 0 if ((y - 15) // 3) % 2 else 2
            for x in range(x0 + off, x1 + 1, 4):
                cv.px(x, y, "grey2")
    cv.hline(x0, x1, 15, "grey1")           # shadow under the eave
    cv.vline(x1, 16, 28, "grey2")           # shaded right edge
    cv.vline(x0, 16, 28, "grey4")           # lit left edge
    # arched door with gold handle
    cv.rect(13, 21, 17, 28, "brown1")
    cv.hline(14, 16, 20, "brown1")
    cv.vline(15, 21, 28, "brown0")
    cv.px(16, 25, "gold2")
    cv.hline(12, 18, 28, "grey4")           # step
    # lit windows
    for wx in (5, 9, 20, 24):
        cv.rect(wx, 18, wx + 1, 21, "gold2")
        cv.px(wx, 18, "gold3")
        cv.hline(wx, wx + 1, 22, "grey1")
    # purple banners beside the door
    for bx in (11, 19):
        cv.rect(bx, 17, bx, 23, "purple")
        cv.px(bx, 20, "gold2")
    finish(cv)
    return cv.save("buildings/manor.png")


def make_keep():
    """buildings/keep.png, 48 x 48 (3x3 tiles): stone keep, two corner towers,
    central tower with a red banner, wooden gate."""
    rnd = random.Random(48)
    cv = Canvas(48, 48)

    def stone(x0, y0, x1, y1, base="grey2"):
        cv.rect(x0, y0, x1, y1, base)
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                if (y - y0) % 4 == 3:
                    cv.px(x, y, "grey1")                       # mortar rows
                elif (x + (4 if ((y - y0) // 4) % 2 else 0)) % 8 == 0:
                    cv.px(x, y, "grey1")                       # staggered joints
                elif rnd.random() < 0.06:
                    cv.px(x, y, "grey3")
        cv.vline(x0, y0, y1, "grey3")                          # lit left edge
        cv.vline(x1, y0, y1, "grey1")                          # shaded right edge

    def crenels(x0, x1, y):
        for x in range(x0, x1 + 1):
            if (x - x0) % 3 != 2:
                cv.rect(x, y, x, y + 1, "grey3" if (x - x0) % 3 == 0 else "grey2")

    stone(6, 20, 41, 44)                    # curtain wall
    crenels(6, 41, 18)
    stone(1, 12, 12, 45, "grey2")           # left tower
    crenels(1, 12, 10)
    stone(35, 12, 46, 45, "grey2")          # right tower
    crenels(35, 46, 10)
    stone(16, 9, 31, 34, "grey3")           # central tower (lighter, closer)
    crenels(16, 31, 7)
    # windows
    for (x, y) in ((5, 20), (39, 20), (22, 15), (24, 15)):
        cv.rect(x, y, x + 1, y + 2, "outline")
    cv.rect(20, 22, 21, 24, "outline")
    cv.rect(26, 22, 27, 24, "outline")
    # gate
    cv.rect(19, 33, 28, 44, "brown1")
    cv.hline(20, 27, 32, "brown1")
    cv.hline(21, 26, 31, "brown1")
    for x in (21, 24, 27):
        cv.vline(x, 33, 44, "brown0")
    cv.hline(19, 28, 38, "brown0")
    cv.px(20, 33, "grey1")
    cv.px(27, 33, "grey1")
    # banner on the central tower
    cv.vline(24, 0, 7, "brown1")
    cv.rect(25, 1, 29, 4, "red2")
    cv.hline(25, 29, 1, "red3")
    cv.px(27, 2, "gold2")
    cv.px(27, 3, "gold2")
    cv.px(29, 4, CLEAR)
    grit(cv, 104, ("grey1", "grey2"), share=0.16, cracks=1)   # C-gothic stone grit
    finish(cv)
    return cv.save("buildings/keep.png")


def make_barracks():
    """buildings/barracks.png, 32 x 32: timber hall, shingle roof with
    crossed swords, sword rack by the door."""
    cv = Canvas(32, 32)
    # walls
    cv.rect(4, 15, 27, 29, "brown3")
    for x in range(4, 28, 4):
        cv.vline(x, 15, 29, "brown2")
    cv.vline(4, 15, 29, "brown4")
    cv.hline(4, 27, 29, "brown1")
    # roof (gable seen from the front, slight overhang)
    for y in range(5, 15):
        inset = max(0, 5 - (y - 5))
        cv.hline(2 + inset, 29 - inset, y, "brown1" if (y - 5) % 3 == 2 else "brown2")
    cv.hline(7, 24, 5, "brown3")
    for x in range(3, 29, 5):
        cv.px(x, 13, "brown0")
    # door + windows
    cv.rect(13, 20, 18, 29, "brown0")
    cv.vline(15, 21, 29, "brown1")
    cv.hline(13, 18, 19, "brown1")
    for x0 in (7, 22):
        cv.rect(x0, 19, x0 + 2, 21, "outline")
        cv.px(x0, 19, "gold1")
    # crossed swords on the gable (no banner: the roof flag means free soldiers)
    for i in range(4):
        cv.px(14 + i, 8 + i, "gold2")
        cv.px(17 - i, 8 + i, "gold2")
    # sword rack
    cv.hline(20, 26, 27, "brown1")
    for x in (21, 23, 25):
        cv.vline(x, 23, 26, "grey4")
        cv.px(x, 26, "gold1")
    finish(cv)
    return cv.save("buildings/barracks.png")


def make_archery_range():
    """buildings/archery_range.png, 32 x 32: the Barracks' ranged twin - same
    timber hall, but a green shingle roof, a white arrow on the gable, straw
    targets against the walls and a quiver of arrows by the door."""
    cv = Canvas(32, 32)
    # walls
    cv.rect(4, 15, 27, 29, "brown3")
    for x in range(4, 28, 5):
        cv.vline(x, 15, 29, "brown2")
    cv.vline(4, 15, 29, "brown4")
    cv.hline(4, 27, 29, "brown1")
    # roof: green gable, the Barracks' roof is brown
    for y in range(5, 15):
        inset = max(0, 5 - (y - 5))
        cv.hline(2 + inset, 29 - inset, y, "green2" if (y - 5) % 3 == 2 else "green3")
    cv.hline(7, 24, 5, "green1")
    for x in range(3, 29, 5):
        cv.px(x, 13, "green0")
    # door
    cv.rect(13, 20, 18, 29, "brown0")
    cv.vline(15, 21, 29, "brown1")
    cv.hline(13, 18, 19, "brown1")
    # straw targets leaning on the walls
    for ox in (5, 21):
        cv.rect(ox, 20, ox + 4, 24, "gold2")
        cv.rect(ox + 1, 21, ox + 3, 23, "gold3")
        cv.px(ox + 2, 22, "red2")
    # quiver of arrows by the door
    cv.rect(9, 26, 12, 29, "brown2")
    cv.hline(9, 12, 26, "brown1")
    for x in (10, 12):
        cv.vline(x, 23, 25, "grey3")
        cv.px(x, 22, "white")
    # a white arrow on the gable (no banner: the roof flag means free soldiers)
    for x, y in ((14, 11), (15, 10), (16, 9), (17, 8), (16, 8), (17, 9), (13, 11), (14, 12)):
        cv.px(x, y, "white")
    finish(cv)
    return cv.save("buildings/archery_range.png")


def make_research():
    cv = Canvas(32, 32)
    # stone hall with a blue dome (a scholars' tower), lit windows, door, banner
    cv.rect(4, 14, 27, 29, "grey2")
    for y in (17, 21, 25):
        for x in range(4, 28):
            if (x + (y // 4) * 3) % 6 == 0:
                cv.px(x, y, "grey1")
        cv.hline(4, 27, y, "grey1") if y == 29 else None
    cv.hline(4, 27, 14, "grey3")
    cv.vline(4, 14, 29, "grey3")
    cv.vline(27, 14, 29, "grey1")
    # dome
    _blob(cv, 15.5, 13.0, 9.5, 9.0, "blue1")
    cv.rect(4, 14, 27, 14, "grey3")
    _blob(cv, 12.5, 9.0, 4.0, 3.5, "blue2")
    for x in range(7, 25):
        if cv.get(x, 13)[3] and cv.get(x, 13) != C["grey3"]:
            cv.px(x, 13, "blue0")
    cv.rect(6, 13, 25, 14, "grey3")
    cv.vline(15, 1, 4, "gold1")
    cv.px(15, 1, "gold3")
    cv.px(16, 2, "gold2")
    # windows and door
    for x in (7, 22):
        cv.rect(x, 18, x + 2, 21, "gold2")
        cv.px(x, 18, "gold3")
        cv.hline(x, x + 2, 22, "grey3")
    cv.rect(13, 22, 18, 29, "brown2")
    cv.vline(15, 22, 29, "brown1")
    cv.vline(13, 22, 29, "brown3")
    cv.hline(13, 18, 22, "brown3")
    cv.px(17, 26, "gold2")
    # banner with a scroll mark
    cv.rect(10, 16, 11, 21, "purple")
    cv.px(10, 22, "purple")
    cv.px(11, 18, "white")
    cv.rect(4, 30, 27, 30, "grey1")
    grit(cv, 105, ("grey1", "grey2"), share=0.14, cracks=1)   # C-gothic stone grit
    finish(cv)
    files = [cv.save("buildings/research.png")]
    files.append(flash_of(32, 32, cv.get).save("buildings/research_w.png"))
    return files


def make_monument():
    """buildings/monument.png, 48 x 48 (3x3 tiles): the Wonder. A white marble
    obelisk with a golden tip on a three-step stone plinth, a lit brazier on
    each side (villager jobs chat)."""
    cv = Canvas(48, 48)
    # plinth: three steps
    cv.rect(3, 40, 44, 44, "grey1")
    cv.rect(3, 40, 44, 40, "grey3")
    cv.rect(7, 35, 40, 39, "grey2")
    cv.rect(7, 35, 40, 35, "grey4")
    cv.rect(12, 31, 35, 34, "grey3")
    cv.rect(12, 31, 35, 31, "white")
    for x in range(4, 44, 6):
        cv.px(x, 42, "grey0")
    for x in range(9, 40, 6):
        cv.px(x, 37, "grey1")
    # obelisk: tapering marble shaft, light left, shade right
    for y in range(9, 31):
        half = 4 if y > 18 else 3
        cx = 23
        cv.rect(cx - half, y, cx + half, y, "white")
        cv.px(cx + half, y, "grey3")
        cv.px(cx + half - 1, y, "grey4")
        if y % 5 == 0:
            cv.hline(cx - half, cx + half, y, "grey4")
    # carved band
    cv.hline(19, 27, 24, "gold1")
    cv.hline(19, 27, 25, "gold2")
    # pyramid tip in gold
    for i, y in enumerate(range(3, 9)):
        h = min(i, 3)
        cv.hline(23 - h, 23 + h, y, "gold2")
        cv.px(23 - h, y, "gold3")
        cv.px(23 + h, y, "gold1")
    cv.px(23, 2, "gold3")
    # braziers left and right of the plinth top
    for bx in (9, 38):
        cv.rect(bx, 29, bx + 3, 30, "brown2")
        cv.rect(bx + 1, 31, bx + 2, 34, "brown1")
        cv.rect(bx, 26, bx + 3, 28, "red3")
        cv.rect(bx + 1, 24, bx + 2, 26, "gold2")
        cv.px(bx + 1, 23, "gold3")
    grit(cv, 106, ("grey1", "grey2", "grey3"), share=0.12, cracks=1)   # C-gothic stone grit
    finish(cv)
    files = [cv.save("buildings/monument.png")]
    files.append(flash_of(48, 48, cv.get).save("buildings/monument_w.png"))
    return files


# --------------------------------------------------------------------------
# 4x4 Storehouse (4x4 Storehouse chat): the hall with a cobbled yard in front
# of it, four resource piles that grow in 5 steps, and the small things the
# carriers hold. buildings/storehouse_yard.png (64 x 64; its _w flash and its
# toolbar icon come from the generic loops below), piles/<resource>_<1-5>.png
# (15 x 17, drawn over the yard pads by scripts/store_yards.gd) and
# fx/carry_<log|stone|sack|coin>.png (carried above a villager's head).
# The old 16 x 16 buildings/storehouse.png stays (the Small storehouse of an
# old save and the plain game use it).
# --------------------------------------------------------------------------
# The 4 pads sit in the 4 corners of the yard: food bottom-left, wood bottom-right,
# stone top-left, gold top-right. Left edge and top row of each pad.
YARD_PAD_X = {"food": 2, "wood": 49, "stone": 2, "gold": 49}


YARD_PAD_Y = {"food": 55, "wood": 55, "stone": 47, "gold": 47}


YARD_RESOURCES = ["food", "wood", "stone", "gold"]


def make_storehouse_yard():
    """The 2x2 Storehouse: a central hall, four red-capped arms each ending in a
    lit tip, and one pen in every corner exactly a heap wide. Heaps
    (piles/<res>_<1-5>.png, 9 x 9) are drawn over the pens by scripts/store_yards.gd. 32 x 32."""
    rnd = random.Random(64)
    cv = Canvas(32, 32)

    # packed-earth pen floors (the heaps and the arms sit on this)
    for y in range(2, 30):
        for x in range(2, 30):
            r = rnd.random()
            cv.px(x, y, "brown0" if r < 0.10 else ("brown2" if r < 0.16 else "brown1"))

    # outer wall: a red tile cap over a shadowed stone face (2 px, all round)
    for x in range(32):
        cv.px(x, 0, "red2"); cv.px(x, 1, "grey1")
        cv.px(x, 31, "red2"); cv.px(x, 30, "grey1")
    for y in range(32):
        cv.px(0, y, "red2"); cv.px(1, y, "grey1")
        cv.px(31, y, "red2"); cv.px(30, y, "grey1")
    for k in range(4, 30, 5):                        # tile joints
        cv.px(k, 1, "red1"); cv.px(k, 30, "red1")
        cv.px(1, k, "red1"); cv.px(30, k, "red1")

    # the four arms dividing the pens: red cap + grey face
    for k in (15, 16):
        cv.vline(k, 2, 29, "red2" if k == 15 else "grey1")
        cv.hline(2, 29, k, "red2" if k == 15 else "grey1")

    # a lit brazier at the end of each arm: gold with a white flame
    for (x, y) in ((15, 0), (15, 30), (0, 15), (30, 15)):
        cv.rect(x, y, x + 1, y + 1, "gold2")
        cv.px(x, y, "white")
        cv.px(x + 1, y, "gold3")
        cv.px(x, y + 1, "gold1")

    # the hall: an octagon drum (stone wall, red eave, plank roof, gold crest)
    def octa(x, y, r, cut):
        dx, dy = abs(x - 15.5), abs(y - 15.5)
        return dx <= r and dy <= r and dx + dy <= cut
    for y in range(32):
        for x in range(32):
            if not octa(x, y, 4.5, 6.2):
                continue
            if octa(x, y, 3.2, 4.6):
                c = "brown3"
                if y % 3 == 0:
                    c = "brown2"
                elif x < 15 and y < 15:
                    c = "brown4" if rnd.random() < 0.35 else "brown3"
                elif rnd.random() < 0.08:
                    c = "brown4"
            elif octa(x, y, 4.0, 5.4):
                c = "red3" if x + y < 27 else ("red2" if x + y < 36 else "red1")
            else:
                c = "grey3" if x + y < 27 else ("grey2" if x + y < 36 else "grey1")
            cv.px(x, y, c)
    cv.rect(14, 14, 17, 17, "gold1")
    cv.rect(15, 15, 16, 16, "gold2")
    cv.px(15, 15, "gold3"); cv.px(16, 15, "gold3")
    cv.rect(15, 17, 16, 19, "brown0")                 # a door on the south
    cv.vline(15, 17, 19, "brown2")

    finish(cv)
    return cv.save("buildings/storehouse_yard.png")


def _mound(cv, cx, cy, r, ramp, rnd, kind):
    """One round heap seen from above, lit from the top left (no cone point)."""
    light, mid, dark, deep = ramp
    for y in range(cv.h):
        for x in range(cv.w):
            u, v = (x - cx) / r, (y - cy) / r
            d = u * u + v * v
            if d > 1.0:
                continue
            shade = (u + v) * 0.55 + d * 0.35
            c = light if shade < -0.35 else (mid if shade < 0.25 else (dark if shade < 0.75 else deep))
            if d > 0.74 and u + v > -0.2:
                c = deep                                   # rim separates heaps
            if kind == "stone" and rnd.random() < 0.20:
                c = rnd.choice((light, mid, dark))
            elif kind == "food" and rnd.random() < 0.09:
                c = rnd.choice((light, dark))
            cv.px(x, y, c)
    if kind == "gold":
        cv.px(int(cx - r * 0.45), int(cy - r * 0.45), "white")
    elif kind == "stone":
        cv.px(int(cx - r * 0.4), int(cy - r * 0.4), "white")


def _log(cv, y0, x0, x1):
    """A 3 px horizontal log: a round pale sawn end at x0 and a cylindrical body
    (lit top, mid bark, dark underside) out to x1. Used for the wood heap."""
    for x in range(x0 + 2, x1 + 1):
        cv.px(x, y0, "brown4")
        cv.px(x, y0 + 1, "brown3")
        cv.px(x, y0 + 2, "brown1")
    for (dx, dy, c) in [(1, 0, "brown1"), (0, 1, "brown1"), (1, 1, "brown5"), (2, 1, "brown1"),
                        (0, 2, "brown1"), (1, 2, "brown5"), (2, 2, "brown4"), (1, 3, "brown1")]:
        cv.px(x0 + dx, y0 + dy, c)


def make_store_piles():
    """Four heaps (one per resource), empty plus 5 fill steps, drawn in the four
    corner pens of the 2x2 Storehouse by scripts/store_yards.gd. 9 x 9.
    Wood is a stack of sawn logs (so it never reads as a brown blob); stone, gold
    and food are rounded mounds. Steps grow in length then in number of logs."""
    files = []
    mounds = [
        [(4.5, 4.5, 2.4)],
        [(3.8, 4.0, 2.9), (6.0, 6.0, 2.0)],
        [(3.8, 3.8, 3.3), (6.2, 5.8, 2.5), (2.4, 6.4, 2.0)],
        [(3.8, 3.8, 3.6), (6.4, 5.8, 2.7), (2.4, 6.4, 2.3), (6.4, 2.4, 2.0)],
        [(6.4, 2.4, 2.4), (2.4, 2.4, 2.3), (4.5, 4.2, 3.9), (6.4, 6.4, 2.7), (2.4, 6.4, 2.5), (4.5, 7.0, 2.0)],
    ]
    wood_logs = [
        [(6, 2, 8)],
        [(6, 0, 8)],
        [(3, 0, 8), (6, 0, 8)],
        [(0, 2, 8), (3, 0, 8), (6, 0, 8)],
        [(0, 0, 8), (3, 0, 8), (6, 0, 8)],
    ]
    palettes = {
        "stone": ("grey3", "grey2", "blue1", "grey0"),
        "gold": ("gold3", "gold2", "gold1", "gold0"),
        "food": ("white", "brown5", "brown4", "brown2"),
    }
    seeds = {"stone": 100, "gold": 200, "food": 150}
    for n in range(1, 6):
        for res in YARD_RESOURCES:
            rnd = random.Random(seeds.get(res, 0) + n)
            cv = Canvas(9, 9)
            if res == "wood":
                for (y0, x0, x1) in wood_logs[n - 1]:
                    _log(cv, y0, x0, x1)
            else:
                for (cx, cy, r) in mounds[n - 1]:
                    _mound(cv, cx, cy, r, palettes[res], rnd, res)
            cv.outline()
            files.append(cv.save(f"piles/{res}_{n}.png"))
    return files


# --------------------------------------------------------------------------
# Village mode (villages chat): neutral camp hall + your Camp Hall, camp
# guards, shop / lock / quest / trophy icons, the gold shop frame.
# --------------------------------------------------------------------------
def _camp_hall(banner: str) -> Canvas:
    """32 x 32 (2x2 tiles): a timber longhall with a thatched roof behind a
    low stake fence, a pennant on the roof ridge in `banner` colours."""
    rnd = random.Random(77)
    cv = Canvas(32, 32)
    # stake fence along the back
    for x in range(1, 31, 3):
        cv.rect(x, 12, x + 1, 19, "brown2")
        cv.px(x, 11, "brown3")
    # walls: planks
    cv.rect(5, 17, 26, 30, "brown2")
    for x in range(5, 27):
        if x % 3 == 0:
            cv.vline(x, 17, 30, "brown1")
    cv.vline(5, 17, 30, "brown3")
    cv.vline(26, 17, 30, "brown1")
    # thatched roof (gold), shaded right half
    for y in range(7, 18):
        half = (y - 7) + 4
        for x in range(16 - half, 16 + half):
            if 2 <= x <= 29:
                c = "gold2" if x < 16 else "gold1"
                if rnd.random() < 0.12:
                    c = "gold3" if x < 16 else "gold0"
                cv.px(x, y, c)
    cv.hline(3, 28, 17, "gold0")             # eaves line
    cv.rect(14, 6, 17, 7, "brown3")          # ridge beam
    # door + window
    cv.rect(14, 23, 17, 30, "brown0")
    cv.px(17, 27, "gold2")
    cv.rect(8, 21, 10, 23, "outline")
    cv.px(8, 21, "gold3")
    cv.rect(21, 21, 23, 23, "outline")
    cv.px(21, 21, "gold3")
    # pennant
    cv.vline(15, 0, 6, "brown1")
    cv.rect(16, 1, 20, 3, banner[0])
    cv.hline(16, 20, 1, banner[1])
    cv.px(20, 3, CLEAR)
    cv.rect(4, 31, 27, 31, "brown1")
    finish(cv)
    return cv


def _camp_hall_gothic(banner: str) -> Canvas:
    """32 x 32 (2x2 tiles), Dusk C-gothic: the enemy camp's hall, a squat
    stone crypt-hall behind a blackened iron spear fence: steep dark slate
    roof, ash block walls, a pointed-arch crypt door banded in iron, narrow
    lancet windows with a sickly curse glow, two leaning grave markers in
    front, the pennant on the ridge in `banner` colours."""
    cv = Canvas(32, 32)
    # back: blackened iron spear fence
    for x in range(1, 31, 3):
        cv.vline(x, 11, 19, "grey1")
        cv.px(x, 10, "grey2")
        cv.px(x, 11, "grey2")
        cv.px(x + 1, 12, "grey0")
    cv.hline(1, 30, 15, "cold1")
    cv.hline(1, 30, 16, "grey0")
    # steep slate roof, pointed gable: rows 4..17
    for y in range(4, 18):
        half = y - 4
        for x in range(15 - half, 17 + half):
            if 2 <= x <= 29:
                c = "cold1" if x < 16 else "cold0"
                if y % 2 == 0 and x % 2 == 0:
                    c = "cold2" if x < 16 else "cold1"
                cv.px(x, y, c)
    cv.px(15, 4, "cold3")              # lit ridge tip
    cv.px(16, 4, "cold2")
    cv.hline(2, 29, 17, "outline")     # eaves
    # ash block walls: rows 18..30, coursed with dark mortar
    for y in range(18, 31):
        for x in range(4, 28):
            c = "ash1"
            if y in (18, 21, 24, 27, 30):
                c = "ash0"
            elif (x + (y // 3) * 5) % 6 == 0:
                c = "ash0"
            elif y in (19, 22, 25, 28) and x % 2 == 0:
                c = "ash2"
            if x in (4, 27):
                c = "grey1"             # corner quoins
            cv.px(x, y, c)
    # narrow lancet windows with a sickly curse glow (pointed tops)
    for wx in (7, 22):
        cv.px(wx + 1, 19, "curse2")
        cv.px(wx, 20, "outline")
        cv.px(wx + 1, 20, "curse1")
        cv.px(wx + 2, 20, "outline")
        for y in range(21, 26):
            cv.px(wx, y, "outline")
            cv.px(wx + 1, y, "curse1" if y < 24 else "curse0")
            cv.px(wx + 2, y, "outline")
    # pointed-arch crypt door: interior half-width by row from the point
    dhw = [0, 1, 1, 2, 2, 3, 3, 3, 3, 3, 3]     # rows 20..30
    for y in range(20, 31):
        hw = dhw[y - 20]
        for x in range(16 - (hw + 1), 16 + (hw + 1)):
            d = abs(x - 15.5)
            if d <= hw:
                c = "brown0"
                if x == 15 or x == 16:
                    c = "brown1"        # two heavy door leaves
                if y in (25, 28):
                    c = "grey1"         # iron bands
                if y in (25, 28) and (x == 13 or x == 18):
                    c = "grey2"         # rivets
                cv.px(x, y, c)
            else:
                cv.px(x, y, "ash2" if y % 2 == 0 else "grey2")   # arch stones
    cv.px(15, 19, "ash2")              # the arch's point
    cv.px(16, 19, "ash2")
    # two leaning grave markers in front of the walls
    for (x0, lean, y0) in ((1, 1, 23), (27, -1, 24)):
        for i in range(7):
            y = y0 + i
            cx = x0 + (i // 3) * lean
            for k in range(3):
                if i == 0 and k != 1:
                    continue
                c = "ash2" if k == 0 else "ash1"
                if i == 3 and k == 1:
                    c = "grey0"
                cv.px(cx + k, y, c)
    # pennant on the ridge
    cv.vline(15, 0, 4, "brown1")
    cv.rect(16, 1, 20, 3, banner[0])
    cv.hline(16, 20, 1, banner[1])
    cv.px(20, 3, CLEAR)
    cv.rect(4, 31, 27, 31, "ash0")
    grit(cv, 107, "ash1", share=0.16, cracks=1, dark="ash0")   # C-gothic stone grit
    finish(cv)
    return cv
