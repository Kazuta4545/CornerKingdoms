"""Effects for the sprite maker: smoke, impacts, arrows, bolts, hit flashes,
carry items, the desire banner, ambience pieces and building loops.

Lives here: make_smoke, make_arrows, make_bolts, make_impacts, flash_of,
flash_frames, make_building_flash, make_carry_items, make_banner,
make_ambience, make_loops.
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
from .core import C, CLEAR, Canvas, ROOT, SPR, rows_to, write_png


# --------------------------------------------------------------------------
# Animation overlays: chimney smoke (4 frames), walking villagers (3 x 2)
# --------------------------------------------------------------------------
def make_smoke():
    """fx/smoke_0..3.png, 7 x 9: two puffs rising from the bottom (chimney)."""
    files = []
    for t in range(4):
        cv = Canvas(7, 9)
        for k in (0, 2):
            p = (t + k) % 4                      # age of this puff, 0 = newest
            y = 7 - p * 2
            x = 2 + (p % 2)
            if p == 0:
                cv.rect(x, y, x + 1, y + 1, "grey3")
            elif p == 1:
                cv.rect(x - 1, y, x + 1, y + 1, "grey3")
                cv.px(x - 1, y, "grey4")
            elif p == 2:
                cv.rect(x - 1, y - 1, x + 1, y + 1, "grey4")
                cv.px(x + 1, y + 1, "grey3")
                cv.px(x - 1, y - 1, "white")
            else:
                cv.rect(x - 1, y, x, y, "grey4")
                cv.px(x + 1, y, "white")
        files.append(cv.save(f"fx/smoke_{t}.png"))
    return files


def make_arrows():
    """fx/arrow_0..7.png, 7 x 7. Direction d: 0=E, then clockwise (screen y down).
    (First draft by Agentern, reviewed.)"""
    paths = []
    directions = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)]
    for d, (dx, dy) in enumerate(directions):
        cv = Canvas(7, 7)
        cv.px(3 - 3 * dx, 3 - 3 * dy, "red3")              # fletching
        for i in range(-2, 3):
            cv.px(3 + i * dx, 3 + i * dy, "brown4")        # shaft
        hx, hy = 3 + 3 * dx, 3 + 3 * dy
        cv.px(hx, hy, "white")                             # head
        for (px, py) in ((hx - dy, hy + dx), (hx + dy, hy - dx)):
            if 0 <= px < 7 and 0 <= py < 7:
                cv.px(px, py, "grey3")
        paths.append(cv.save(f"fx/arrow_{d}.png"))
    return paths


# --------------------------------------------------------------------------
# Impact effects (SFX + impact chat): drawn by scripts/impacts.gd and army.gd
# --------------------------------------------------------------------------
SPARK = [
    # 7 x 7, melee hit: a white-hot point, then gold rays flying out, then embers
    [".......",
     "...g...",
     "...w...",
     ".gwWwg.",
     "...w...",
     "...g...",
     "......."],
    [".y...y.",
     "..g.g..",
     ".......",
     "g..w..g",
     ".......",
     "..g.g..",
     ".y...y."],
    ["y.....y",
     ".......",
     ".......",
     "o.....o",
     ".......",
     ".......",
     "o.....y"],
]


HIT_DUST = [
    # 7 x 7, arrow hit: a small puff of dust and chips
    [".......",
     ".......",
     "...l...",
     "..lLl..",
     "...l...",
     ".......",
     "......."],
    [".......",
     "..l.l..",
     ".lL.Ll.",
     "...b...",
     ".lL.Ll.",
     "..l.l..",
     "......."],
    [".l...l.",
     ".......",
     "l.....l",
     ".......",
     "b.....b",
     ".......",
     ".b...l."],
]


PUFF = [
    # 11 x 11, death: a soft round puff that swells, thins and drifts apart
    ["...........",
     "...........",
     "...........",
     "....WWW....",
     "...WWWWw...",
     "...WWWww...",
     "...wWwws...",
     "....sss....",
     "...........",
     "...........",
     "..........."],
    ["...........",
     "...........",
     "...WWWW....",
     "..WWWwww...",
     "..WWwwwws..",
     ".WWwwwwss..",
     "..wwwwsss..",
     "..swwsss...",
     "...ssss....",
     "...........",
     "..........."],
    ["...........",
     "...ww.ww...",
     "..w.....w..",
     ".w..s.s..w.",
     ".s.......s.",
     "w.s.....s.w",
     ".s.......s.",
     ".s..s.s..s.",
     "..s.....s..",
     "...ss.ss...",
     "..........."],
    ["...s...s...",
     "...........",
     ".s.......s.",
     "...........",
     "...........",
     "s.........s",
     "...........",
     "...........",
     ".s.......s.",
     "...........",
     "...s...s..."],
]


BUILD_DUST = [
    # 9 x 6, building placed / demolished: dust rolling out along the ground
    [".........",
     ".........",
     ".........",
     "...LLL...",
     "..LLlLL..",
     "...lll...."],
    [".........",
     ".........",
     "..LLLLL..",
     ".LLlLLlL.",
     ".LlllllL.",
     "..ll.ll.."],
    [".........",
     ".L.LLL.L.",
     "L.l...l.L",
     "L.......L",
     ".l.....l.",
     "........."],
    ["L.......L",
     ".........",
     ".........",
     "l.......l",
     ".........",
     "........."],
]


STAIN = [
    # 13 x 7, Dusk C-gothic: a fallen enemy's dark stain on the ground, three
    # frames of fading (strong red-black, brown-black, then a thin shadow).
    [".............",
     "..r1r...rr...",
     ".rR1RRr.rRRr.",
     "rRRRRRRrRRRRr",
     ".rRRRRrRRRRr.",
     "..rrRRRRRrr..",
     ".....rrr....."],
    [".............",
     "....r.r.r....",
     "...r.RRR.r...",
     "..r.RRRRR.r..",
     "...rRRRrRr...",
     "....r.RRr....",
     ".....r.r....."],
    [".............",
     "....r...r....",
     "...r.r.r.r...",
     "....rr.rr....",
     "...r.rrr.r...",
     "....r...r....",
     "............."],
]


def make_impacts():
    """fx/spark_0..2, hitdust_0..2 (7 x 7), puff_0..3 (11 x 11), builddust_0..3 (9 x 6),
    stain_0..2 (13 x 7, Dusk C-gothic: the death mark fading away)."""
    files = []
    sets = (
        ("spark", SPARK, {"W": "white", "w": "gold3", "g": "gold2", "y": "gold1", "o": "brown3"}),
        ("hitdust", HIT_DUST, {"L": "brown5", "l": "grey4", "b": "brown3"}),
        ("puff", PUFF, {"W": "white", "w": "grey4", "s": "grey3"}),
        ("builddust", BUILD_DUST, {"L": "brown5", "l": "brown4"}),
    )
    for name, frames, key in sets:
        for f, rows in enumerate(frames):
            cv = Canvas(len(rows[0]), len(rows))
            rows_to(cv, [r[:cv.w] for r in rows], key)
            files.append(cv.save(f"fx/{name}_{f}.png"))
    for name, frames, keys in (
        ("stain", STAIN, (
            {"R": "red0", "r": "carpet0", "1": "red1"},
            {"R": "brown0", "r": "shadow"},
            {"R": "shadow", "r": "shadow"},
        )),
    ):
        for f, rows in enumerate(frames):
            cv = Canvas(len(rows[0]), len(rows))
            rows_to(cv, rows, keys[f])
            files.append(cv.save(f"fx/{name}_{f}.png"))
    return files


def flash_of(w, h, get) -> Canvas:
    """White hit-flash copy of a w x h picture (`get(x, y)` -> RGBA): every
    opaque pixel turns palette white except the dark outline, which stays, so
    the silhouette still reads on any ground."""
    cv = Canvas(w, h)
    for y in range(h):
        for x in range(w):
            c = get(x, y)
            if c[3]:
                cv.px(x, y, "outline" if c == C["outline"] else "white")
    return cv


def flash_frames(kinds) -> list:
    """units/<kind>_<f>_w.png for every (kind, frame count) in `kinds`, made
    from the unit PNGs ON DISK (so a hand-painted unit gets a matching flash)."""
    files = []
    for kind, n in kinds:
        for f in range(n):
            src = SPR / "units" / f"{kind}_{f}.png"
            if not src.exists():
                continue
            im = Image.open(src).convert("RGBA")
            cv = flash_of(im.width, im.height, lambda x, y: im.getpixel((x, y)))
            files.append(cv.save(f"units/{kind}_{f}_w.png"))
    return files


def make_bolts():
    """fx/bolt_0..7.png, 7 x 7: purple orb with a white core and a short tail
    behind it (direction d: 0 = E, clockwise)."""
    files = []
    directions = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)]
    for d, (dx, dy) in enumerate(directions):
        cv = Canvas(7, 7)
        cx, cy = 3 + dx, 3 + dy
        cv.px(3 - 2 * dx, 3 - 2 * dy, "blue0")      # tail
        cv.px(3 - dx, 3 - dy, "purple")
        for (ox, oy) in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            cv.px(cx + ox, cy + oy, "blue2")
        cv.px(cx, cy, "white")
        files.append(cv.save(f"fx/bolt_{d}.png"))
    return files


def make_carry_items():
    files = []
    cv = Canvas(9, 5)                                  # a log carried on the shoulder
    cv.rect(1, 1, 7, 3, "brown3")
    cv.hline(1, 7, 1, "brown4")
    cv.hline(1, 7, 3, "brown2")
    cv.vline(7, 1, 3, "brown5")
    cv.outline()
    files.append(cv.save("fx/carry_log.png"))
    cv = Canvas(6, 5)                                  # a stone
    cv.rect(1, 1, 4, 3, "grey3")
    cv.px(1, 1, "grey4")
    cv.px(2, 1, "grey4")
    cv.hline(2, 4, 3, "grey2")
    cv.px(4, 3, "grey1")
    cv.outline()
    files.append(cv.save("fx/carry_stone.png"))
    cv = Canvas(6, 6)                                  # a sack of grain
    cv.rect(1, 2, 4, 4, "brown5")
    cv.vline(4, 2, 4, "brown4")
    cv.hline(1, 4, 4, "brown4")
    cv.px(2, 1, "brown4")
    cv.px(3, 1, "brown4")
    cv.px(2, 2, "white")
    cv.outline()
    files.append(cv.save("fx/carry_sack.png"))
    cv = Canvas(5, 5)                                  # a coin
    cv.rect(1, 1, 3, 3, "gold2")
    cv.px(1, 1, "gold3")
    cv.px(3, 3, "gold1")
    cv.px(2, 2, "gold3")
    cv.outline()
    files.append(cv.save("fx/carry_coin.png"))
    return files


# --------------------------------------------------------------------------
# Building hit flashes (raids + biomes chat): buildings/<id>_w.png, made from
# the building PNG on disk (first frame), shown for 2 frames when hit.
# --------------------------------------------------------------------------
DESTRUCTIBLE = ["house", "farm", "storehouse", "storehouse_yard", "woodcutter", "quarry", "market", "manor", "keep",
                "barracks", "archery_range", "watchtower"]   # (research makes its own flash in make_research)


def make_building_flash(ids):
    files = []
    for bid in ids:
        src = SPR / "buildings" / f"{bid}.png"
        if not src.exists():
            continue
        im = Image.open(src).convert("RGBA")
        files.append(flash_of(im.width, im.height, lambda x, y: im.getpixel((x, y))).save(f"buildings/{bid}_w.png"))
    return files


# --------------------------------------------------------------------------
# Desire banner (scripts/desire_banner.gd): a flag on a pole beside the Keep
# that shows the town's top wants as 8 x 8 icons on its cloth. The sizes, the
# sway and the cloth rows come from data/desire_banner.json (one source for the
# script and the art). Files, all in fx/:
#   banner_pole.png                     pole, finial, crossbar and stone foot (box size)
#   banner_cloth_<f>.png                red cloth, one file per sway frame
#   banner_cloth_ok_<f>.png             green cloth (nothing unmet)
#   banner_icon_<id>.png                8 x 8: home food wood safety market rest content
# --------------------------------------------------------------------------
BANNER_DATA = ROOT / "data" / "desire_banner.json"


# 6 x 6 art, drawn at (1, 1) of the 8 x 8 icon; the outline fills the rest.
BANNER_ICONS = {
    "home": (["..hh..", ".hhhh.", "bbbbbb", ".wwww.", ".wkkw.", ".wkkw."],
             {"h": "brown4", "b": "brown2", "w": "white", "k": "brown1"}),
    "food": (["......", ".hhhh.", "mbmbmm", "mmmmmm", ".dddd.", "......"],
             {"h": "brown5", "m": "brown4", "b": "brown2", "d": "brown3"}),
    "wood": (["......", "hhhhss", "bbbbks", "bbbbsk", "ddddss", "......"],
             {"h": "brown4", "b": "brown3", "d": "brown2", "s": "brown5", "k": "brown2"}),
    "safety": (["gggggg", "gbbbbg", "gwwwwg", ".gbbg.", "..gg..", "......"],
               {"g": "grey3", "b": "blue1", "w": "white"}),
    "market": ([".gyyg.", "gyYYyg", "yYoyoy", "yyoyYy", "gyyyyg", ".gyyg."],
               {"y": "gold2", "Y": "gold3", "g": "gold1", "o": "gold0"}),
    "rest": (["..bb..", "..bb..", ".bwbb.", "bbwbbB", "bbbbBB", ".BBBB."],
             {"b": "blue2", "w": "white", "B": "blue1"}),
    "content": ([".yyyy.", "yyyyyy", "ykyyky", "kyyyyk", "ykkkky", ".yyyy."],
                {"y": "gold2", "k": "brown1"}),
}


def _banner_cfg():
    return json.loads(BANNER_DATA.read_text(encoding="utf-8"))


def _banner_cloth(cfg, frame, body, light, dark):
    bw, bh = cfg["box"]
    cl = cfg["cloth"]
    sway = cfg["sway"]
    shifts = sway["frames"][frame]
    band = sway["band_rows"]
    cv = Canvas(bw, bh)
    for r in range(cl["h"]):
        sh = shifts[min(r // band, len(shifts) - 1)]
        x0 = cl["x"] + sh
        y = cl["y"] + r
        for c in range(cl["w"]):
            col = body
            if c == 0:
                col = light
            elif c == cl["w"] - 1:
                col = dark
            if r == 0:
                col = "gold2"
            elif r == 1:
                col = dark
            cv.px(x0 + c, y, col)
        k = r - (cl["h"] - cl["notch"])
        if k >= 0:                      # swallow-tail notch, widening to the bottom
            mid = cl["w"] // 2
            for c in range(mid - 1 - k, mid + 1 + k):
                cv.px(x0 + c, y, CLEAR)
    cv.outline()
    return cv


def make_banner():
    cfg = _banner_cfg()
    bw, bh = cfg["box"]
    files = []
    # pole, finial, crossbar, stone foot
    cv = Canvas(bw, bh)
    cv.vline(2, 3, bh - 2, "brown3")
    cv.vline(3, 3, bh - 2, "brown2")
    cv.rect(2, 1, 3, 2, "gold2")
    cv.px(2, 1, "gold3")
    cv.px(3, 2, "gold1")
    cv.hline(4, 16, 3, "brown3")
    cv.hline(4, 16, 4, "brown2")
    cv.px(16, 3, "gold2")
    cv.px(16, 4, "gold1")
    cv.rect(0, bh - 3, 5, bh - 2, "grey3")
    cv.hline(0, 5, bh - 2, "grey2")
    cv.px(0, bh - 3, "grey4")
    cv.outline()
    files.append(cv.save("fx/banner_pole.png"))
    for f in range(len(cfg["sway"]["frames"])):
        files.append(_banner_cloth(cfg, f, "red2", "red3", "red1").save(f"fx/banner_cloth_{f}.png"))
        files.append(_banner_cloth(cfg, f, "green4", "green5", "green3").save(f"fx/banner_cloth_ok_{f}.png"))
    for name, (rows, key) in BANNER_ICONS.items():
        cv = Canvas(8, 8)
        rows_to(cv, rows, key, 1, 1)
        cv.outline()
        files.append(cv.save(f"fx/banner_icon_{name}.png"))
    return files


# --------------------------------------------------------------------------
# ALIVE stage 4: wind and a living floor (scripts/ambience.gd). Tiny, calm
# pieces: a leaf / snow flake / ember in two tumble frames (the breeze), a
# meadow grass tuft upright and bent (the breeze's waves) and an ice glint.
# --------------------------------------------------------------------------
LEAF = (["..LG", ".LG.", "s..."],
        ["....", "sGLL", ".GG."])


SNOW = (["W.", ".s"],
        [".W", "s."])


EMBER = (["g.", ".r"],
         [".g", "r."])


GLINT = ([".w.", "wWw", ".w."],
         ["...", ".W.", "..."])


# A tuft's blades above its base (y = 5): (x, y, colour key). Frame 1 bends
# them downwind (east) by round((5 - y) x 2 / 5) whole pixels: the tips 2 px,
# the roots not at all.
TUFT_BASE = [(2, 5, "g"), (3, 5, "g"), (4, 5, "g")]


TUFT_BLADES = [(2, 4, "l"), (1, 3, "l"), (1, 2, "t"),
               (3, 4, "l"), (3, 3, "l"), (3, 2, "l"), (3, 1, "l"), (3, 0, "t"),
               (4, 4, "l"), (5, 3, "l"), (5, 2, "t")]


def make_ambience():
    """fx/leaf_0..1 (4 x 3), fx/snow_0..1 (2 x 2), fx/ember_0..1 (2 x 2),
    fx/glint_0..1 (3 x 3) and terrain/tuft_0..1 (8 x 6). Leaves are gold and
    snow a darker blue shade pixel, so each shows on its own ground."""
    files = []
    sets = (
        ("leaf", LEAF, {"L": "gold2", "G": "gold1", "s": "brown3"}),
        ("snow", SNOW, {"W": "white", "s": "blue1"}),
        ("ember", EMBER, {"g": "gold2", "r": "red3"}),
        ("glint", GLINT, {"W": "white", "w": "grey4"}),
    )
    for name, frames, key in sets:
        for f, rows in enumerate(frames):
            cv = Canvas(len(rows[0]), len(rows))
            rows_to(cv, rows, key)
            files.append(cv.save(f"fx/{name}_{f}.png"))
    key = {"g": "green1", "l": "green5", "t": "green5"}
    for f in (0, 1):
        cv = Canvas(8, 6)
        for (x, y, c) in TUFT_BASE:
            cv.px(x, y, key[c])
        for (x, y, c) in TUFT_BLADES:
            shift = round((5 - y) * 2 / 5 + 0.01) if f else 0
            cv.px(x + shift, y, key[c])
        files.append(cv.save(f"terrain/tuft_{f}.png"))
    return files


# --------------------------------------------------------------------------
# ALIVE stage 5: one small loop per building type (data/ambience.json "loops"),
# drawn by grid_view.gd over the building at the given offsets. Each frame is a
# list of rows ('.' = clear); a frame that sits over the building's own pixels
# (the Monument's flames, the research rod's tip) covers every one of them.
# --------------------------------------------------------------------------
LOOP_KEY = {"W": "white", "u": "grey4", "t": "grey3", "s": "grey2", "r": "grey1", "#": "outline",
            "x": "gold2", "y": "gold3", "w": "gold1", "v": "gold0",
            "p": "red3", "o": "red2", "n": "red1",
            "h": "brown1", "i": "brown2", "j": "brown3", "k": "brown4", "l": "brown5",
            "d": "green3", "e": "green1", "f": "green4", "g": "green5", "B": "blue1", "C": "blue2"}


LOOPS = {
    # chimney smoke (House, Camp Hall): a puff leaves the chimney, rises, thins
    "smoke": (
        [".......", ".......", ".......", ".......", ".......", "...t...", "..uu...", "..Wu...", "...u..."],
        [".......", ".......", "....t..", "...tt..", "..uu...", "..uuu..", ".......", "...t...", "......."],
        ["..tt...", ".ttt...", ".......", "...uu..", "...uu..", ".......", ".......", "..u....", "..uu..."],
    ),
    # a pennant on a pole (Storehouse, its yard, Manor, Watchtower, Keep, Gate, walls)
    "pennant": (
        ["x....", "hppp.", "hoooo", "hnn..", "h....", "h....", "h...."],
        ["x...p", "hppo.", "hoo..", "hn...", "h....", "h....", "h...."],
        ["x....", "hppp.", "hoooo", "hnn..", "h....", "h....", "h...."],
        ["x....", "hpp..", "hooo.", "hnnoo", "h....", "h....", "h...."],
    ),
    # a torch on a bracket by the door (Barracks, Archery Range)
    "torch": (
        [".p.", "pxp", "xyx", ".x.", ".h.", ".h."],
        [".x.", "xyp", "xWx", ".y.", ".h.", ".h."],
        ["p..", "xp.", "xyx", ".x.", ".h.", ".h."],
    ),
    # the Monument's two flames (each frame covers the drawn flame)
    "flame": (
        [".p.", "pxp", "xyx", "xyx"],
        [".x.", "xyp", "xWx", "xyx"],
        ["px.", "pxx", "xyx", "xyx"],
    ),
    # the research rod's tip: a slow blue glow round the white orb
    "glow": (
        [".r.", "rWw"],
        [".B.", "BWB"],
        [".C.", "CWC"],
        [".B.", "BWB"],
    ),
    # a hen pecking in the Farm's tilled patch (only while it works)
    "hen": (
        ["p...", "Wx..", "WWWu"],
        ["....", ".WWu", "xWW."],
    ),
    # the Woodcutter's axe going up and down over the log pile, chips flying
    "chop": (
        ["us..", "uh..", ".h..", ".h..", "....", "...."],
        ["....", "....", "us..", "uh..", ".h..", "...."],
        ["l..l", "....", "....", "us..", "uh..", "...."],
    ),
    # the Quarry's pick in the pit, then a puff of dust
    "pick": (
        ["ss...", "..h..", "...h.", "....h", "....."],
        [".....", ".....", "....h", ".shh.", "s...."],
        [".....", ".....", ".u...", "utu..", ".tt.."],
    ),
    # the Market's coin sign swinging under the awnings
    "sign": (
        ["hhhhh", "..h..", ".xxx.", ".xyx.", ".vxv."],
        ["hhhhh", ".h...", "xxx..", "xyx..", "vxv.."],
        ["hhhhh", "..h..", ".xxx.", ".xyx.", ".vxv."],
        ["hhhhh", "...h.", "..xxx", "..xyx", "..vxv"],
    ),
    # a flower nodding beside a road (one road tile in ten)
    "flower": (
        [".W.", "WxW", ".d."],
        ["..W", ".Wx", ".d."],
    ),
    # a ripple on a pond (one pond tile in three)
    "ripple": (
        [".......", "...C...", "..C.C..", "...C...", "......."],
        [".......", "..CCC..", ".C...C.", "..CCC..", "......."],
        ["..BBB..", ".B...B.", "B.....B", ".B...B.", "..BBB.."],
    ),
    # a grass tuft on the Wolf Den's mound, leaning in a slow breeze (ALIVE stage 7)
    "tuft": (
        ["g.....", ".f..g.", ".ff.f.", "..fdf.", "..ed.."],
        ["..g.g.", "..f.f.", ".ff.f.", "..fdf.", "..ed.."],
        ["...g.g", "...f.f", ".ff.f.", "..fdf.", "..ed.."],
        ["..g.g.", "..f.f.", ".ff.f.", "..fdf.", "..ed.."],
    ),
}


def make_loops():
    """loops/<art>_<n>.png for every art in LOOPS (ALIVE stage 5), and
    loops/atlas.png with every frame in one texture (one art a row, its frames
    left to right, 1 px apart) plus loops/atlas.json {art: [[x, y, w, h], ...]}:
    grid_view draws every loop from the atlas, one draw call for them all."""
    files = []
    cells = []
    for name, frames in LOOPS.items():
        row = []
        for f, rows in enumerate(frames):
            assert len({len(r) for r in rows}) == 1, f"{name}_{f}: ragged rows"
            cv = Canvas(len(rows[0]), len(rows))
            rows_to(cv, rows, LOOP_KEY)
            files.append(cv.save(f"loops/{name}_{f}.png"))
            row.append(cv)
        cells.append((name, row))
    width = max(sum(c.w + 1 for c in row) for _, row in cells)
    height = sum(max(c.h for c in row) + 1 for _, row in cells)
    atlas = Image.new("RGBA", (width, height), CLEAR)
    regions = {}
    y = 0
    for name, row in cells:
        x = 0
        regions[name] = []
        for c in row:
            atlas.paste(c.img, (x, y))
            regions[name].append([x, y, c.w, c.h])
            x += c.w + 1
        y += max(c.h for c in row) + 1
    files.append(write_png(atlas, "loops/atlas.png"))
    lines = [f' "{k}": {json.dumps(regions[k])}' for k in sorted(regions)]
    (SPR / "loops" / "atlas.json").write_text("{\n" + ",\n".join(lines) + "\n}\n", encoding="utf-8")
    return files
