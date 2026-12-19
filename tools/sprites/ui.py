"""Icons and UI sprites for the sprite maker.

Lives here: 16 x 16 icons, UI chrome, digits, toolbar icons, tech / village /
army / train icons, the shop frame, flag and demolish icons, the selection
marker, the minimap frame, and the make_rts / make_village bundles.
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
from .core import C, CLEAR, Canvas, E, N, S, SPR, W, _halve, finish_unit, rows_to, write_png
from .ground import make_caves
from .fx import flash_frames, flash_of, make_arrows, make_impacts
from .buildings import _camp_hall, _camp_hall_gothic, make_archery_range, make_barracks, make_keep
from .walls import WALL_STYLES
from .units import UNIT_ROWS, make_camp_units, make_unit_flash, make_units


# --------------------------------------------------------------------------
# Resource icons (8 x 8)
# --------------------------------------------------------------------------
def icon(rows: list[str], key: dict[str, str], name: str):
    cv = Canvas(8, 8)
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != ".":
                cv.px(x, y, key[ch])
    return cv.save(f"ui/icon_{name}.png")


def make_icons():
    files = []
    # Food: red apple with a leaf
    files.append(icon([
        "....ol..",
        "..oobo..",
        ".oHrrro.",
        "oHrrrrdo",
        "orrrrrdo",
        "orrrrddo",
        ".orddo..",
        "..ooo..."], {"o": "outline", "l": "green4", "b": "brown1", "H": "red3",
                      "r": "red2", "d": "red1"}, "food"))
    # Wood: log, light end grain on the left, dark bark
    files.append(icon([
        "........",
        ".oooooo.",
        "oRrRbBbo",
        "orGrbbbo",
        "oRrRdddo",
        ".oooooo.",
        "........",
        "........"], {"o": "outline", "R": "brown4", "r": "brown5", "G": "brown3",
                      "b": "brown2", "B": "brown3", "d": "brown1"}, "wood"))
    # Stone: rock
    files.append(icon([
        "........",
        "...ooo..",
        "..oHsso.",
        ".oHssdso",
        "oHssdddo",
        "osddddko",
        ".oooooo.",
        "........"], {"o": "outline", "H": "grey4", "s": "grey3", "d": "grey2", "k": "grey1"}, "stone"))
    # Gold: coin
    files.append(icon([
        "..oooo..",
        ".oHggdo.",
        "oHgDDgdo",
        "ogDggDdo",
        "ogDggDdo",
        "odgDDdko",
        ".odddko.",
        "..oooo.."], {"o": "outline", "H": "gold3", "g": "gold2", "D": "gold1", "d": "gold1",
                      "k": "gold0"}, "gold"))
    return files


# --------------------------------------------------------------------------
# UI: 9-slice frame and buttons
# --------------------------------------------------------------------------
def make_ui():
    files = []
    # Panel frame 16x16, 4 px border (Dusk C-gothic: carved stone and
    # blackened iron, tiny rivets, worn chips in the corners; same 9-slice
    # geometry as before, never bigger).
    cv = Canvas(16, 16)
    cv.rect(0, 0, 15, 15, "outline")
    cv.rect(1, 1, 14, 14, "grey1")     # worn stone / blackened iron body
    cv.hline(1, 14, 1, "grey2")        # dim steel top / left edge
    cv.vline(1, 1, 14, "grey2")
    cv.hline(1, 14,14, "grey0")        # dark bottom / right edge
    cv.vline(14, 1, 14, "grey0")
    cv.rect(3, 3, 12, 12, "outline")   # inner line
    cv.rect(4, 4, 11, 11, "shadow")    # fill
    for (x, y) in ((2, 2), (13, 2), (2, 13), (13, 13)):
        cv.px(x, y, "ash2")            # tiny corner rivets
        cv.px(x + 1 if x < 8 else x - 1, y + 1 if y < 8 else y - 1, "grey0")   # their shadow
    cv.px(2, 1, "grey1")               # a few worn chips in the iron edge
    cv.px(1, 2, "cold1")
    cv.px(13, 1, "grey0")
    cv.px(14, 13, "cold1")
    files.append(cv.save("ui/frame.png"))

    # Thin bar for the stockpile line: 6x6, 2 px border, dark iron
    cv = Canvas(6, 6)
    cv.rect(0, 0, 5, 5, "outline")
    cv.rect(1, 1, 4, 4, "shadow")
    cv.hline(1, 4, 4, "grey1")         # iron bottom bevel
    cv.px(1, 1, "grey2")               # tiny rivets
    cv.px(4, 1, "grey2")
    cv.px(2, 1, "cold1")               # wear
    files.append(cv.save("ui/bar.png"))

    # Buttons 8x8, 3 px border: riveted stone / dark iron plates
    def button(name, face, light, dark, edge):
        b = Canvas(8, 8)
        b.rect(0, 0, 7, 7, edge)
        b.rect(1, 1, 6, 6, face)
        b.hline(1, 6, 1, light)
        b.vline(1, 1, 6, light)
        b.hline(1, 6, 6, dark)
        b.vline(6, 1, 6, dark)
        b.px(1, 1, "ash2")             # tiny corner rivets (fixed 3 x 3 corners)
        b.px(6, 1, "ash2")
        b.px(1, 6, "ash2")
        b.px(6, 6, "ash2")
        files.append(b.save(f"ui/{name}.png"))

    button("button", "grey1", "grey2", "grey0", "outline")
    button("button_hover", "grey2", "grey3", "grey1", "outline")
    button("button_pressed", "cold1", "cold2", "cold0", "gold2")

    # Pause-menu button for the top bar: 8x7 "three bars" icon (normal /
    # hover / pressed), drawn on the dark bar so no background of its own.
    def menu_icon(name, bar, shade):
        m = Canvas(8, 7)
        for y in (0, 3, 6):
            m.hline(0, 6, y, bar)
            m.px(7, y, shade)
        files.append(m.save(f"ui/{name}.png"))

    menu_icon("menu_icon", "grey4", "grey2")
    menu_icon("menu_icon_hover", "gold3", "gold1")
    menu_icon("menu_icon_pressed", "gold2", "gold0")

    # Always-on-top button next to it: a 7x8 push pin, gold while the window
    # stays on top ("pin_on"), grey while it doesn't ("pin_off"); brighter on hover.
    def pin_icon(name, head, light, needle):
        p = Canvas(7, 8)
        for y, (x0, x1) in enumerate(((1, 5), (2, 4), (2, 4), (1, 5))):
            p.hline(x0, x1, y, head)
            p.px(x0, y, light)
        p.vline(3, 4, 7, needle)
        files.append(p.save(f"ui/{name}.png"))

    pin_icon("pin_on", "gold2", "gold3", "grey4")
    pin_icon("pin_on_hover", "gold3", "white", "white")
    pin_icon("pin_off", "grey2", "grey3", "grey1")
    pin_icon("pin_off_hover", "grey4", "white", "grey3")

    # Window grip (raids + biomes chat): 8x9, two columns of three raised dots;
    # press + drag on it moves the window. Gold on hover.
    def grip_icon(name, dot, light):
        g = Canvas(8, 9)
        for gx in (1, 5):
            for gy in (0, 3, 6):
                g.rect(gx, gy, gx + 1, gy + 1, dot)
                g.px(gx, gy, light)
                g.px(gx + 2, gy + 2, "outline")
                g.px(gx + 1, gy + 2, "outline")
                g.px(gx + 2, gy + 1, "outline")
        files.append(g.save(f"ui/{name}.png"))

    grip_icon("grip", "grey2", "grey4")
    grip_icon("grip_hover", "gold2", "gold3")

    # Volume slider: 5x9 knob (normal / hover) and 4x4 track pieces (9-slice,
    # 1 px border): empty part dark, filled part gold.
    def knob(name, face, light, dark):
        k = Canvas(5, 9)
        k.rect(0, 0, 4, 8, "outline")
        k.rect(1, 1, 3, 7, face)
        k.vline(1, 1, 7, light)
        k.hline(1, 3, 1, light)
        k.vline(3, 2, 7, dark)
        files.append(k.save(f"ui/{name}.png"))

    knob("knob", "grey1", "grey2", "grey0")
    knob("knob_hover", "gold2", "gold3", "gold1")
    for name, fill in (("slider_track", "grey0"), ("slider_fill", "gold1")):
        t = Canvas(4, 4)
        t.rect(0, 0, 3, 3, "outline")
        t.rect(1, 1, 2, 2, fill)
        files.append(t.save(f"ui/{name}.png"))

    # Dropdown arrow 5x3 (Size picker) and a 5x5 tick for the chosen size.
    a = Canvas(5, 3)
    a.hline(0, 4, 0, "grey4")
    a.hline(1, 3, 1, "grey4")
    a.px(2, 2, "grey4")
    files.append(a.save("ui/arrow_down.png"))
    t = Canvas(5, 5)
    for (x, y) in ((4, 0), (3, 1), (0, 2), (2, 2), (1, 3)):
        t.px(x, y, "gold2")
    files.append(t.save("ui/tick.png"))
    return files


def make_train_icons():
    """icons/train_melee.png, train_ranged.png 16 x 16: two soldiers, one behind."""
    files = []
    for name, kind in (("train_melee", "melee"), ("train_ranged", "archer")):
        spec = UNIT_ROWS[kind]
        cv = Canvas(16, 16)
        for (ox, oy) in ((6, 1), (2, 4)):
            layer = Canvas(11, 12)
            rows_to(layer, spec["body"] + spec["legs"][0], spec["key"], 1, 1)
            finish_unit(layer)
            cv.img.alpha_composite(layer.img, (ox - 1, oy - 1))
        files.append(cv.save(f"icons/{name}.png"))
    return files


def make_selection_marker():
    """fx/select.png (gold) and fx/target.png (red), 12 x 5 ellipse rings drawn under feet."""
    files = []
    rows = ["...xxxxxx...",
            ".xx......xx.",
            "x..........x",
            ".yy......yy.",
            "...yyyyyy..."]
    for name, top, bottom in (("select", "gold3", "gold2"), ("target", "red3", "red2")):
        cv = Canvas(12, 5)
        rows_to(cv, rows, {"x": top, "y": bottom})
        files.append(cv.save(f"fx/{name}.png"))
    return files


def make_demolish_icon():
    """icons/demolish.png 16 x 16: hammer over rubble."""
    cv = Canvas(16, 16)
    rows_to(cv, [
        "................",
        ".......HHHHHH...",
        ".......hhhhhhh..",
        ".......dddddd...",
        "..........b.....",
        ".........b......",
        "........b.......",
        ".......B........",
        "......B.........",
        ".....B.....rR...",
        "....B.....rrrR..",
        "...B.....RrrRrr.",
        "..........rrrrr.",
        "................",
        "................",
        "................"],
        {"H": "grey4", "h": "grey3", "d": "grey1", "b": "brown3", "B": "brown2",
         "r": "grey1", "R": "grey2"})
    cv.outline()
    return cv.save("icons/demolish.png")


def make_army_icons():
    """ui/army_melee.png (sword) and ui/army_ranged.png (bow), 8 x 8."""
    files = []
    cv = Canvas(8, 8)
    rows_to(cv, ["........",
                 "....W...",
                 "....W...",
                 "....w...",
                 "....w...",
                 "...ggg..",
                 "....b...",
                 "........"], {"W": "grey4", "w": "grey3", "g": "gold2", "b": "brown2"})
    cv.outline()
    files.append(cv.save("ui/army_melee.png"))
    cv = Canvas(8, 8)
    rows_to(cv, ["........",
                 "...Ls...",
                 "..L.s...",
                 ".L..s...",
                 ".l..s...",
                 "..l.s...",
                 "...ls...",
                 "........"], {"L": "brown4", "l": "brown3", "s": "white"})
    cv.outline()
    files.append(cv.save("ui/army_ranged.png"))
    return files


def make_flag_icon():
    """ui/flag_icon.png, 10 x 12: one white army flag (a waving cloth on a pole)
    that hud.gd tints with each army's colour - the corner flags of step 5."""
    cv = Canvas(10, 12)
    rows_to(cv, [".wwwwwww..",
                 ".wwwwwwww.",
                 ".wwww.www.",
                 ".wwwwwwww.",
                 ".wwwwwww..",
                 ".ww.......",
                 "..w.......",
                 "..w.......",
                 "..w.......",
                 "..w.......",
                 "..w.......",
                 ".www......"],
                {"w": "white"})
    cv.outline()
    return [cv.save("ui/flag_icon.png")]


def make_minimap_frame():
    """ui/minimap_frame.png 6 x 6, a 9-slice with 2 px corners: dark outline,
    Dusk C-gothic blackened iron rim with a worn steel lip (same size)."""
    cv = Canvas(6, 6)
    cv.rect(0, 0, 5, 5, "outline")
    cv.rect(1, 1, 4, 4, "grey1")
    cv.hline(1, 4, 1, "grey2")
    cv.vline(1, 1, 4, "grey2")
    cv.px(4, 4, "grey0")
    cv.rect(2, 2, 3, 3, "outline")
    return cv.save("ui/minimap_frame.png")


DIGITS = {
    "0": ["###", "#.#", "#.#", "#.#", "###"], "1": [".#.", "##.", ".#.", ".#.", "###"],
    "2": ["###", "..#", "###", "#..", "###"], "3": ["###", "..#", ".##", "..#", "###"],
    "4": ["#.#", "#.#", "###", "..#", "..#"], "5": ["###", "#..", "###", "..#", "###"],
    "6": ["###", "#..", "###", "#.#", "###"], "7": ["###", "..#", ".#.", ".#.", ".#."],
    "8": ["###", "#.#", "###", "#.#", "###"], "9": ["###", "#.#", "###", "..#", "###"],
    "/": ["..#", "..#", ".#.", "#..", "#.."],
}


def make_digits():
    """ui/digits.png 44 x 5: '0123456789/' as 3 x 5 white glyphs, 4 px apart
    (HP text "7/10" above units)."""
    order = "0123456789/"
    cv = Canvas(len(order) * 4, 5)
    for i, ch in enumerate(order):
        rows_to(cv, [r.replace("#", "w") for r in DIGITS[ch]], {"w": "white"}, i * 4, 0)
    return cv.save("ui/digits.png")


def make_rts():
    files = [make_keep(), make_barracks(), make_archery_range()]
    files += make_caves()
    files += make_units()
    files += make_train_icons()
    files += make_arrows()
    files += make_selection_marker()
    files += [make_demolish_icon()]
    files += make_army_icons()
    files += make_flag_icon()
    files += [make_minimap_frame(), make_digits()]
    files += make_impacts()
    files += make_unit_flash()
    return files


def make_toolbar_icons(building_ids):
    files = []
    for bid in building_ids:
        src = SPR / "buildings" / f"{bid}.png"
        if bid == "road":
            src = SPR / "buildings" / f"road_{E | W}.png"
        if bid in WALL_STYLES:
            src = SPR / "buildings" / f"{bid}_{E | W}.png"
        if bid == "pond":
            img = Image.open(SPR / "terrain" / "water_0.png").convert("RGBA")
            img.alpha_composite(Image.open(SPR / "buildings" / "pond_0.png").convert("RGBA"))
        elif src.exists():
            img = Image.open(src).convert("RGBA")
            if bid == "storehouse_yard":
                pass   # 32 x 32: the generic halve below lands it on 16 x 16
        else:
            continue
        while img.width > 16 or img.height > 16:
            if img.width <= 32 or img.height <= 32:
                img = _halve(img)
            else:   # big sprites (3x3 Keep): halve once, then keep the middle
                img = _halve(img)
                cx, cy = img.width // 2, img.height // 2
                img = img.crop((cx - 8, cy - 9, cx + 8, cy + 7))
        canvas = Image.new("RGBA", (16, 16), CLEAR)
        canvas.alpha_composite(img, ((16 - img.width) // 2, (16 - img.height) // 2))
        files.append(write_png(canvas, f"icons/{bid}.png"))
    return files


TECH_ICONS = {
    "tech_masonry": (["................", "................", "..bbbbbb.bbbbb..", "..BBBBBB.BBBBB..",
                      "................", ".bbb.bbbbbb.bbb.", ".BBB.BBBBBB.BBB.", "................",
                      "..bbbbbb.bbbbb..", "..BBBBBB.BBBBB..", "................", ".bbb.bbbbbb.bbb.",
                      ".BBB.BBBBBB.BBB.", "................", "gggggggggggggggg", "................"],
                     {"b": "grey3", "B": "grey1", "g": "green2"}),
    "tech_repair":  (["................", "..GGGGG.........", "..GgggG.........", "..GGGGG.........",
                      "....h...........", "....h...........", "....h......pp...", "....h.....pPp...",
                      "....h....pPp....", "....h...pPp.....", "....h..pPp......", "......pPp.......",
                      ".....pPp........", "......p.........", "................", "................"],
                     {"G": "grey1", "g": "grey3", "h": "brown3", "p": "brown4", "P": "brown2"}),
    "tech_lookouts": (["................", ".......rr.......", "......rrrr......", ".....bbbbbb.....",
                       ".....b.bb.b.....", ".....bbbbbb.....", "......bbbb......", "......bwbb......",
                       "......bbbb......", "......bbbb......", "......bbbb......", ".....bbbbbb.....",
                       "....bbbbbbbb....", "gggggggggggggggg", "................", "................"],
                      {"r": "red2", "b": "brown3", "w": "gold2", "g": "green2"}),
    "tech_farms":   (["................", "....y..y..y.....", "...yYy.yYy.yYy..", "...yYy.yYy.yYy..",
                      "....y..y..y.....", ".....g.g.g......", "......ggg.......", "......ggg.......",
                      ".....rrrrr......", "......ggg.......", ".....g.g.g......", "....g..g..g.....",
                      "...g...g...g....", "................", "................", "................"],
                     {"y": "gold2", "Y": "gold3", "g": "gold1", "r": "red2"}),
    "tech_drill":   (["................", ".s...........s..", "..s.........s...", "...s.......s....",
                      "....s.....s.....", ".....s...s......", "......s.s.......", ".......s........",
                      "......s.s.......", ".....h...h......", "....h.....h.....", "...g.......g....",
                      "..g.........g...", "................", "................", "................"],
                     {"s": "grey4", "h": "brown3", "g": "gold2"}),
    "tech_longbows": (["................", ".......b........", "......b.s.......", ".....b..s.......",
                       "....b...s.......", "...b....s.......", "..b.....s.......", "aaaaaaaaaaaaaa>.",
                       "..b.....s.......", "...b....s.......", "....b...s.......", ".....b..s.......",
                       "......b.s.......", ".......b........", "................", "................"],
                      {"b": "brown3", "s": "white", "a": "brown4", ">": "grey3"}),
    "tech_stone_walls": ([
        "................", "................", ".bbb.bbb.bbb.bbb", ".bBb.bBb.bBb.bBb", ".bbbbbbbbbbbbbbb",
        ".bBbbbBbbbBbbbBb", ".bbbbbbbbbbbbbbb", ".bbBbbbBbbbBbbbb", ".bbbbbbbbbbbbbbb",
        ".bBbbbBbbbBbbbBb", ".bbbbbbbbbbbbbbb", "................", "gggggggggggggggg", "................",
        "................", "................"], {"b": "grey3", "B": "grey1", "g": "green2"}),
    "tech_granary": ([
        "................", ".......yy.......", "......yYyy......", ".....bttttb.....", "......bbbb......",
        ".....bbbbbb.....", "....bbBbbbbb....", "...bbbbbbbBbb...", "...bBbbbbbbbb...",
        "...bbbbBbbbbb...", "...bbbbbbbbBb...", "....bbbbbbbb....", ".....bbbbbb.....", "................",
        "................", "................"], {"b": "brown4", "B": "brown3", "t": "brown1", "y": "gold2", "Y": "gold3"}),
    "tech_watchtowers": ([
        "................", "...b.b.bb.b.b...", "...bbbbbbbbbb...", "...aaaaaaaaaa...", "....gggggggg....",
        "....gGgggGgg....", "....gggddggg....", "....gGgggGgg....", "....gggggggg....",
        "....ggGggggg....", "....gggBBggg....", "....gGgBBgGg....", "....ggg..ggg....", "...hhhhhhhhhh...",
        "................", "................"], {"b": "brown3", "a": "brown1", "g": "grey2", "G": "grey1", "d": "outline", "B": "brown1", "h": "grey1"}),
    "tech_veterans": ([
        "................", "..aaaaaaaaaaaa..", "..abbbbbbbbbba..", "..abbbbggbbbba..", "..abbbggggbbba..",
        "..abbbbggbbbba..", "..abbbbbbbbbba..", "...abbbbbbbba...", "...abbbbbbbba...", "....abbbbbba....",
        ".....abbbba.....", "......abba......", ".......aa.......", "................",
        "................", "................"], {"a": "grey3", "b": "blue1", "g": "gold2"}),
    "tech_medics": ([
        "................", "................", "......rRRr......", "......rrrr......", "......rrrr......",
        "..rRRRrrrRRRr...", "..rrrrrrrrrrrr..", "..rrrrrrrrrrrr..", "..rrrrrrrrrrrr..",
        "......rrrr......", "......rrrr......", "......rrrr......", "................", "................",
        "................", "................"], {"r": "red2", "R": "red3"}),
    "tech_delving": ([
        "................", "................", "....aaaaaaaa....", "...abbbccbbba...", "..abbbbccbbbba..",
        "..aaaaaaaaaaaa..", "...adbbbbbbda...", "....adbbbbda....", ".....adbbda.....", "......adda......",
        ".......aa.......", "................", "................", "................", "................",
        "................"], {"a": "blue0", "b": "blue2", "c": "white", "d": "blue1"}),
    "tech_discounts": ([
        "................", "................", "................", ".....aaaaaa.....", "....agGGGGga....",
        "....aggggggA....", ".....AAAAAA.....", "..aaaaaaaaaaaa..", ".agGGGGGGGGGGga.", ".agggggggggggga.",
        "..AAAAAAAAAAAA..", "....aaaaaaaa....", "...agGGGGGGga...", "...agggggggga...", "....AAAAAAAA....",
        "................"], {"a": "gold0", "A": "gold0", "g": "gold2", "G": "gold3"}),
    "tech_banners": ([
        "................", "...g............", "...h.bbbbbbbb...", "...h.bBBBBBBb...", "...h.bbbbbbbb...",
        "...h.bbggbbbb...", "...h.bbggbbbb...", "...h.bbbbbbbb...", "...h.bbbbbbb....", "...h.bbbbbb.....",
        "...h.bbbbb......", "...h.bbbb.......", "...h............", "...h............", "..hhh...........",
        "................"], {"g": "gold2", "h": "brown3", "b": "blue1", "B": "blue2"}),
}


def make_tech_icons():
    files = []
    for name, (rows, key) in TECH_ICONS.items():
        cv = Canvas(16, 16)
        rows_to(cv, rows, key)
        cv.outline()
        files.append(cv.save(f"icons/{name}.png"))
    return files


VILLAGE_ICONS = {
    # 8 x 8 status-line shop toggle: a stall with a striped awning
    "ui/shop": (["rwrwrwr.", "rwrwrwr.", ".b...b..", ".b...b..", ".bgggb..", ".bbbbb..",
                 ".b...b..", "........"], {"r": "red2", "w": "white", "b": "brown3", "g": "gold2"}),
    "ui/shop_hover": (["RwRwRwR.", "RwRwRwR.", ".b...b..", ".b...b..", ".bGGGb..", ".bbbbb..",
                       ".b...b..", "........"], {"R": "red3", "w": "white", "b": "brown4", "G": "gold3"}),
    # 6 x 7 padlock on locked shop buttons
    "ui/lock": ([".gg...", "g..g..", "g..g..", "yyyy..", "yooy..", "yyyy.."],
                {"g": "grey3", "y": "gold2", "o": "outline"}),
    # 8 x 8 quest scroll
    "ui/quest": (["........", ".wwwww..", "bwkkwb..", ".wwwww..", ".wkkkw..", "bwwwwwb.",
                  ".......", "........"], {"w": "brown5", "k": "brown1", "b": "brown3"}),
    # 8 x 8 trophy cup
    "ui/trophy": (["yyyyyy..", "yYyyyy..", ".yyyy...", "..yy....", "..yy....", ".yyyy...",
                   ".bbbb...", "........"], {"y": "gold2", "Y": "gold3", "b": "brown2"}),
    # 16 x 16 Shop [B] button icon: a market stall
    "icons/shop": (["................", "..rwrwrwrwrwr...", "..rwrwrwrwrwr...", "..RRRRRRRRRRR...",
                    "...b.......b....", "...b.......b....", "...b.ggg...b....", "...b.gGg.y.b....",
                    "...bbbbbbbbb....", "...b.......b....", "...b.......b....", "................",
                    "................", "................", "................", "................"],
                   {"r": "red2", "R": "red1", "w": "white", "b": "brown3", "g": "gold1", "G": "gold2", "y": "green4"}),
}


def make_village_icons():
    files = []
    for rel, (rows, key) in VILLAGE_ICONS.items():
        w = max(len(r) for r in rows)
        h = len(rows)
        if rel.startswith("icons/"):
            w, h = 16, 16
        elif rel != "ui/lock":
            w, h = 8, 8
        cv = Canvas(w, h)
        rows_to(cv, rows, key)
        if rel != "ui/lock":
            cv.outline()
        else:
            cv2 = Canvas(6, 7)
            rows_to(cv2, rows, key, 0, 1)
            cv = cv2
        files.append(cv.save(rel + ".png"))
    return files


def make_shop_frame():
    """ui/shop_frame.png: the toolbar frame (ui/frame.png on disk) in gold, for
    the open shop."""
    src = Image.open(SPR / "ui" / "frame.png").convert("RGBA")
    swap = {C["grey2"]: C["gold2"], C["grey1"]: C["gold1"], C["grey0"]: C["gold0"], C["ash2"]: C["gold3"]}
    # Dusk C-gothic: frame.png is stone / iron now; gold for the open shop
    swap[C["cold1"]] = C["gold0"]
    cv = Canvas(src.width, src.height)
    for y in range(src.height):
        for x in range(src.width):
            c = src.getpixel((x, y))
            cv.px(x, y, swap.get(c, c))
    return [cv.save("ui/shop_frame.png")]


def make_village():
    files = []
    camp = _camp_hall_gothic(("brown4", "brown5"))
    files.append(camp.save("buildings/camp_hall_camp.png"))
    mine = _camp_hall(("blue1", "blue2"))
    files.append(mine.save("buildings/camp_hall.png"))
    files.append(flash_of(32, 32, mine.get).save("buildings/camp_hall_w.png"))
    files += make_camp_units()
    files += flash_frames([("camp_melee", 3), ("camp_ranged", 3)])
    files += make_village_icons()
    files += make_shop_frame()
    files += make_toolbar_icons(["camp_hall"])
    return files
