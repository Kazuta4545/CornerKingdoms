"""Corner Kingdoms sprite generator - entry point.

Draws every sprite pixel by pixel from ONE shared 32-colour palette, so all art
stays consistent and crisp. All art here is original.

The drawing code lives in tools/sprites/ (core, ground, buildings, units,
trees, fx, ui, dungeon); see tools/sprites/README.md for where each sprite is
drawn. This file keeps the command line, the call order and the printed report.

Run from the project folder:
    python tools/make_sprites.py            (safe: never overwrites hand edits)
    python tools/make_sprites.py --force    (overwrite everything, hand edits too)
Writes:
    assets/palette/corner_kingdoms.gpl   (GIMP palette)
    assets/palette/corner_kingdoms.png   (swatch image, 8 x 4 colours, 1 px each)
    assets/sprites/...                   (see PROGRESS.md for the list)
Then checks that every PNG uses only palette colours.

Hand-edit protection (a sprite is SKIPPED, with a message, when either is true):
  1. Its path (relative to assets/sprites, e.g. buildings/house.png) is listed in
     tools/hand_edited.txt. Use this for sprites you paint in GIMP.
  2. The file on disk changed since this script last wrote it (it keeps a
     fingerprint of every file it writes in tools/sprite_hashes.json). This
     catches a GIMP edit you forgot to list.
--force ignores both and rewrites every sprite.
"""
from __future__ import annotations

import hashlib
import io
import json
import random
import sys
from pathlib import Path

from PIL import Image

from sprites.core import (
    BAYER4, C, CLEAR, Canvas, DARKER, E, FORCE, HAND_EDITED, HASHES, LIGHTER, LIT_EDGE_MAX, N,
    NAME_OF, PALETTE, PAL_DIR, RAMPS, RAMP_STEP, ROOT, S, SKIPPED, SPR, W, _HASH_DB, _blob,
    _flecks, _halve, _hand_edited, _mottle, _noise16, _sha1, check_palette, finish,
    finish_unit, rows_to, write_palette, write_png,
)
from sprites.ground import (
    BIOMES, DECOR, RICH_GROUND, _bevel_cells, _cell_map, _crack, _ground, _ground_detail,
    _obstacle, _put, _rich_ground, _rich_obstacle, _ripple, grass_base, make_biome_decor,
    make_biome_ground, make_biome_liquid, make_biome_rocks, make_biome_shores, make_biomes,
    make_caves, make_pond_shores, make_roads, make_terrain, make_water, tuft,
)
from sprites.fx import (
    BANNER_DATA, BANNER_ICONS, BUILD_DUST, DESTRUCTIBLE, EMBER, GLINT, HIT_DUST, LEAF, LOOPS,
    LOOP_KEY, PUFF, SNOW, SPARK, TUFT_BASE, TUFT_BLADES, _banner_cfg, _banner_cloth,
    flash_frames, flash_of, make_ambience, make_arrows, make_banner, make_bolts,
    make_building_flash, make_carry_items, make_impacts, make_loops, make_smoke,
)
from sprites.trees import (
    OBJECTS, _obj_barrel, _obj_crate, _obj_door, _obj_rock, make_objects, make_trees,
)
from sprites.buildings import (
    YARD_PAD_X, YARD_PAD_Y, YARD_RESOURCES, _camp_hall, _log, _mound, make_archery_range,
    make_barracks, make_farm, make_house, make_keep, make_manor, make_market, make_monument,
    make_quarry, make_research, make_store_piles, make_storehouse, make_storehouse_yard,
    make_watchtower, make_woodcutter,
)
from sprites.walls import WALL_STYLES, _wall_arm_ew, _wall_arm_ns, _wall_post, make_walls
from sprites.sites import _brace, _dirt, _ladder, _plank, _pole, _scaffold, _slab, make_sites
from sprites.units import (
    CAMP_UNIT_KEYS, PEOPLE_ICONS, UNIT_ROWS, WOLF_FORMS, WOLF_LOOK, WOLF_LOOKS, _WOLF_CURL,
    _WOLF_CURL_TIP, _WOLF_HEAVY, _WOLF_LEAN, _WOLF_LEGS, _WOLF_STRIPES, _wolf_den,
    _wolf_spirit, make_camp_units, make_people, make_unit_flash, make_units, make_villagers,
    make_wolf, wolf_frame,
)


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
    # Panel frame 16x16, 4 px border: dark outline, wooden frame, gold rivets,
    # dark inner fill.
    cv = Canvas(16, 16)
    cv.rect(0, 0, 15, 15, "outline")
    cv.rect(1, 1, 14, 14, "brown2")
    cv.hline(1, 14, 1, "brown3")       # light top / left edge
    cv.vline(1, 1, 14, "brown3")
    cv.hline(1, 14, 14, "brown1")      # dark bottom / right edge
    cv.vline(14, 1, 14, "brown1")
    cv.rect(3, 3, 12, 12, "outline")   # inner line
    cv.rect(4, 4, 11, 11, "shadow")    # fill
    for (x, y) in ((2, 2), (13, 2), (2, 13), (13, 13)):
        cv.px(x, y, "gold2")           # corner rivets
    files.append(cv.save("ui/frame.png"))

    # Thin bar for the stockpile line: 6x6, 2 px border
    cv = Canvas(6, 6)
    cv.rect(0, 0, 5, 5, "outline")
    cv.rect(1, 1, 4, 4, "shadow")
    cv.hline(1, 4, 4, "brown2")
    files.append(cv.save("ui/bar.png"))

    # Buttons 8x8, 3 px border
    def button(name, face, light, dark, edge):
        b = Canvas(8, 8)
        b.rect(0, 0, 7, 7, edge)
        b.rect(1, 1, 6, 6, face)
        b.hline(1, 6, 1, light)
        b.vline(1, 1, 6, light)
        b.hline(1, 6, 6, dark)
        b.vline(6, 1, 6, dark)
        files.append(b.save(f"ui/{name}.png"))

    button("button", "grey1", "grey2", "grey0", "outline")
    button("button_hover", "grey2", "grey3", "grey1", "outline")
    button("button_pressed", "brown2", "brown1", "brown3", "gold2")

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

    knob("knob", "brown3", "brown4", "brown2")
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
    """ui/minimap_frame.png 6 x 6, a 9-slice with 2 px corners: dark edge, gold rim."""
    cv = Canvas(6, 6)
    cv.rect(0, 0, 5, 5, "outline")
    cv.rect(1, 1, 4, 4, "gold1")
    cv.hline(1, 4, 1, "gold2")
    cv.vline(1, 1, 4, "gold2")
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
    swap = {C["brown3"]: C["gold2"], C["brown2"]: C["gold1"], C["brown1"]: C["gold0"], C["gold2"]: C["gold3"]}
    cv = Canvas(src.width, src.height)
    for y in range(src.height):
        for x in range(src.width):
            c = src.getpixel((x, y))
            cv.px(x, y, swap.get(c, c))
    return [cv.save("ui/shop_frame.png")]


def make_village():
    files = []
    camp = _camp_hall(("brown4", "brown5"))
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


def main(argv):
    args = [a for a in argv[1:] if not a.startswith("--")]
    only = args[0] if args else "all"
    write_palette()
    files = []
    if only in ("all", "farm"):
        files += [make_farm(0), make_farm(1)]
    if only == "all":
        files += make_terrain()
        files += make_water()
        files += [make_house(), make_storehouse(), make_woodcutter(), make_quarry(), make_market(),
                  make_manor(), make_watchtower()]
        files += [make_storehouse_yard()] + make_store_piles() + make_carry_items()
        files += make_pond_shores()
        files += make_roads()
        files += make_smoke()
        files += make_villagers()
        files += make_icons()
        files += make_ui()
        files += make_rts()
        files += make_dungeon()
        files += make_research()
        files += make_walls()
        files += make_toolbar_icons(["house", "farm", "storehouse", "storehouse_yard", "woodcutter", "quarry",
                                     "market", "manor", "road", "pond", "keep", "barracks", "archery_range", "research",
                                     "wall", "stone_wall", "gate", "watchtower", "monument"])
        files += make_building_flash(DESTRUCTIBLE)
        files += make_biomes()
        files += make_objects()
        files += make_trees()
        files += make_tech_icons()
        files += make_people()
        files += make_monument()
    if only in ("all", "banner"):
        files += make_banner()
    if only in ("all", "village"):
        files += make_village()
    if only in ("all", "ambience"):
        files += make_ambience()
        files += make_loops()
    if only in ("all", "wolf"):
        files += make_wolf()
    if only in ("all", "sites"):
        files += make_sites()
    HASHES.write_text(json.dumps(_HASH_DB, indent=1, sort_keys=True) + "\n", encoding="utf-8")
    print(f"palette: {len(PALETTE)} colours -> assets/palette/corner_kingdoms.gpl")
    ok = check_palette(files)
    for s in SKIPPED:
        print("  SKIPPED (kept your version):", s)
    print("palette check:", "PASS" if ok else "FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
