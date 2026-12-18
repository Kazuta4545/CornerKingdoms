"""Ruins for the sprite maker (Dusk C-ruins).

Lives here: make_ruins - the two 3 x 3 tile ruin sprites
(ruins/ruin_a.png, ruins/ruin_b.png: broken grey stone walls, a pointed gothic
arch, ash/bone rubble and a deep red carpet down the middle) and the night
glow (ruins/ruin_glow.png: a stepped, dithered curse-ramp disc the game adds
over the darkness with an additive blend).

Our own gothic design, Dusk palette only (core.py): grey0-4 stone, ash0-3 and
white for rubble and bone, carpet0-2 for the one strong colour, curse0-2 for
the glow, outline/shadow for the dark lines. Light comes from the top-left,
like every building sprite; finish() adds the lit rim and outline.
"""
from __future__ import annotations

from .core import BAYER4, Canvas, finish, write_png


# --------------------------------------------------------------------------
# Shared bits
# --------------------------------------------------------------------------
def _blocks_h(cv: Canvas, x0: int, x1: int, y0: int, y1: int, seed: int = 0):
    """A horizontal run of stone wall: cap stones on top, courses below."""
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            k = (x + seed) % 4
            if y == y0:                      # top cap, sunlit
                c = "grey3" if k != 3 else "grey2"
            elif k == 3:                     # vertical joint
                c = "grey1"
            elif y == y1:                    # foot in shade
                c = "grey1" if k != 1 else "grey2"
            else:
                c = "grey2" if (y + k) % 2 == 0 else "grey1"
            cv.px(x, y, c)
    # cracks
    for dx in range(0, max(1, x1 - x0 - 3), 7):
        x = x0 + 1 + dx
        cv.px(x, y0 + 2, "grey0")
        cv.px(x + 1, y0 + 3, "grey0")
    # a lighter cap speck
    for x in range(x0, x1 + 1, 6):
        cv.px(x, y0, "grey4")


def _blocks_v(cv: Canvas, x0: int, x1: int, y0: int, y1: int, seed: int = 0):
    """A vertical run of stone wall: lit west edge, shaded east side."""
    for y in range(y0, y1 + 1):
        k = (y + seed) % 4
        for x in range(x0, x1 + 1):
            if x == x0:
                c = "grey3"
            elif x == x1:
                c = "grey1"
            elif k == 3:
                c = "grey0"
            else:
                c = "grey2" if ((x + k) % 2 == 0) else "grey1"
            cv.px(x, y, c)
    for dy in range(0, max(1, y1 - y0 - 3), 8):
        y = y0 + 2 + dy
        cv.px(x0 + 2, y, "grey0")
        cv.px(x0 + 3, y + 1, "grey0")


def _rubble(cv: Canvas, cx: int, cy: int, spread: int, seed: int, bone: bool = True):
    """Ash and bone rubble: a low pile of ash shades with a few bright bone chips."""
    for i in range(spread * 3):
        a = (seed * 7 + i * 13) % 97
        b = (seed * 11 + i * 5) % 89
        dx = (a % (spread * 2 + 1)) - spread
        dy = (b % 3) - 1
        col = ("ash0", "ash1", "ash2", "ash1")[i % 4]
        cv.px(cx + dx, cy + dy, col)
    if bone:
        cv.px(cx - 1, cy, "ash3")
        cv.px(cx + 2, cy - 1, "white")
        cv.px(cx, cy + 1, "ash2")
        cv.px(cx + 1, cy + 1, "ash1")


def _carpet(cv: Canvas, y_top: int, y_bot: int, seed: int, ragged_top: bool = True):
    """The deep red carpet down the middle column (x 20..27)."""
    for y in range(y_top, y_bot + 1):
        for x in range(20, 28):
            if x == 20 or x == 27:
                c = "carpet0"
            else:
                c = "carpet1"
            cv.px(x, y, c)
        # woven pattern: a pale thread row every 6 px, diamonds between
        if (y + seed) % 6 == 0:
            cv.px(23, y, "carpet2")
            cv.px(24, y, "carpet2")
        elif (y + seed) % 6 == 3:
            cv.px(21, y, "carpet0")
            cv.px(26, y, "carpet0")
            cv.px(23, y, "carpet2")
            cv.px(24, y, "carpet2")
    # darker shade where the carpet meets the arch foot
    for x in range(20, 28):
        cv.px(x, y_bot, "carpet0")
    if ragged_top:
        # tattered end: torn pixels and a rolled edge
        for x in range(20, 28):
            if (x + seed) % 3 == 0:
                cv.px(x, y_top, "carpet0")
            if (x + seed) % 4 == 1:
                cv.px(x, y_top + 1, "carpet0")
        cv.px(21, y_top - 1, "carpet0")
        cv.px(26, y_top - 1, "carpet0")


def _arch_left(cv: Canvas, broken: bool = False):
    """West half of the pointed doorway arch (mirror for the east half)."""
    # pillar: x 16..19, y 30..45
    for y in range(30, 46):
        for x in range(16, 20):
            k = y % 4
            if x == 16:
                c = "grey3"
            elif x == 19:
                c = "grey1"
            elif k == 3:
                c = "grey0"
            else:
                c = "grey2" if (x + k) % 2 == 0 else "grey1"
            cv.px(x, y, c)
    # pointed curve rising to the keystone at (23, 22): x 19..23
    curve = [(19, 29, 30), (19, 27, 28), (20, 25, 26), (20, 24, 24), (21, 23, 23), (22, 22, 22)]
    for x, ya, yb in curve:
        for y in range(ya, yb + 1):
            cv.px(x, y, "grey3" if y == ya else "grey2")
    # inner dark edge of the opening
    for x, ya, yb in [(19, 29, 30), (19, 27, 28), (20, 25, 26), (20, 24, 24), (21, 23, 23)]:
        cv.px(x + 1, yb + 1 if yb + 1 <= 31 else yb, "grey1")
    if broken:
        cv.px(20, 25, "grey0")
        cv.px(20, 26, "grey0")
        cv.px(19, 28, "outline")


def _mirror_x(cv: Canvas, x0: int, x1: int, y0: int, y1: int):
    """Copy the block x0..x1 (inclusive) mirrored about the sprite centre (x 23.5)."""
    snap = {}
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            snap[(x, y)] = cv.get(x, y)
    for (x, y), col in snap.items():
        if col[3]:
            cv.p[47 - x, y] = col


def _ruin(style: int) -> Canvas:
    """One 48 x 48 ruin. style 0 = arch standing, 1 = the east wall fallen in.

    The carpet runs the whole middle column (x 20..27, the 3 x 3 footprint's
    centre tiles), so the three guards stand on it; the walls and the arch are
    painted over its edges."""
    cv = Canvas(48, 48)
    # the deep red carpet first: full height of the middle column, edge to edge
    _carpet(cv, 0, 47, style, ragged_top=False)
    if style == 0:
        # back (north) wall either side of the carpet's gap
        _blocks_h(cv, 4, 18, 5, 12, 1)
        _blocks_h(cv, 28, 43, 5, 12, 2)
        # west and east walls
        _blocks_v(cv, 4, 9, 10, 37, 0)
        _blocks_v(cv, 38, 43, 10, 37, 1)
        # front (south) wall arms either side of the arch
        _blocks_h(cv, 4, 15, 38, 45, 3)
        _blocks_h(cv, 32, 43, 38, 45, 4)
        # the pointed arch, mirrored round the centre
        _arch_left(cv, False)
        _mirror_x(cv, 16, 23, 21, 45)
        # keystone and its point
        cv.px(23, 21, "grey4")
        cv.px(24, 21, "grey4")
        cv.px(23, 22, "grey3")
        cv.px(24, 22, "grey3")
        # rubble at the broken wall ends and the inside corners
        _rubble(cv, 30, 14, 3, 1)
        _rubble(cv, 11, 35, 2, 2)
        _rubble(cv, 36, 34, 2, 3)
        cv.px(29, 11, "ash2")   # loose chips from the north wall gap
        cv.px(31, 12, "ash1")
    else:
        # broken north wall: right half collapsed, a lone piece stands
        _blocks_h(cv, 4, 18, 5, 12, 2)
        _blocks_h(cv, 34, 43, 6, 12, 3)
        # west wall stands, east wall half gone
        _blocks_v(cv, 4, 9, 12, 32, 2)
        _blocks_v(cv, 38, 43, 12, 26, 3)
        # front arms: the west one broken short
        _blocks_h(cv, 4, 14, 38, 45, 1)
        _blocks_h(cv, 32, 43, 38, 45, 5)
        _arch_left(cv, True)
        _mirror_x(cv, 16, 23, 21, 45)
        # the cracked keystone is gone: only its left stone survives
        cv.px(23, 22, "grey2")
        cv.px(23, 23, "grey1")
        # a heap of ash and bone where the walls fell
        _rubble(cv, 31, 14, 3, 6)
        _rubble(cv, 38, 31, 4, 4)
        _rubble(cv, 33, 34, 2, 5)
        _rubble(cv, 11, 34, 2, 7)
        cv.px(29, 20, "ash2")
        cv.px(39, 35, "white")
    finish(cv)
    return cv


def _glow() -> Canvas:
    """64 x 64 additive night glow: a stepped, dithered curse-ramp disc."""
    cv = Canvas(64, 64)
    c = 31.5
    for y in range(64):
        for x in range(64):
            d = ((x - c) ** 2 + (y - c) ** 2) ** 0.5
            if d > 30.0:
                continue
            # dither density falls off with distance: soft, pixel-art edge
            fall = 1.0 - d / 30.0
            thr = (BAYER4[y % 4][x % 4] + 0.5) / 16.0
            if d > 7.0 and fall < thr:
                continue
            if d <= 5.0:
                col = "curse2"
            elif d <= 12.0:
                col = "curse1" if d <= 7.0 or fall >= 0.35 else "curse0"
            else:
                col = "curse0"
            cv.px(x, y, col)
    return cv


def make_ruins():
    """Writes ruins/ruin_a.png, ruins/ruin_b.png and ruins/ruin_glow.png."""
    files = [
        write_png(_ruin(0).img, "ruins/ruin_a.png"),
        write_png(_ruin(1).img, "ruins/ruin_b.png"),
        write_png(_glow().img, "ruins/ruin_glow.png"),
    ]
    return files
