"""Units and creatures for the sprite maker.

Lives here: villagers, town units (UNIT_ROWS, make_units) and their hit
flashes, camp guards, people icons, the great wolf (all three looks) and its
Den. Cave dungeon units live in tools/sprites/dungeon.py.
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
from .core import C, Canvas, finish, finish_unit, rows_to
from .fx import flash_frames, make_building_flash


def make_villagers():
    """fx/villager_<v>_<f>.png, 5 x 8: three tunic colours x two walk frames."""
    files = []
    for v, tunic in enumerate(("red2", "blue1", "green4")):
        for f in (0, 1):
            cv = Canvas(5, 8)
            cv.px(2, 1, "brown1")                 # hair
            cv.px(2, 2, "brown5")                 # face
            cv.rect(1, 3, 3, 4, tunic)            # tunic + arms
            cv.px(1, 3, "brown5" if f else tunic)  # arm swing
            cv.px(3, 4, "brown5" if not f else tunic)
            if f == 0:
                cv.px(1, 5, "brown0")
                cv.px(3, 5, "brown0")
            else:
                cv.px(2, 5, "brown0")
            finish_unit(cv)
            files.append(cv.save(f"fx/villager_{v}_{f}.png"))
    return files


UNIT_ROWS = {
    # Shieldman (melee): grey helmet, blue tunic, round shield, sword. Faces right.
    "melee": {
        "key": {"h": "grey3", "H": "grey4", "f": "brown5", "b": "blue1", "B": "blue2",
                "s": "brown3", "S": "gold2", "w": "grey4", "g": "gold1", "l": "brown0"},
        "body": ["...hHh...",
                 "...hhh...",
                 "...fff..w",
                 "..sbBb..w",
                 ".sSsbb..w",
                 ".sssbbbgg",
                 "..sbbb..."],
        "legs": [["...b.b...", "...l.l...", "...l.l..."],
                 ["...b.b...", "..l...l..", "..l...l.."]],
        "attack": ["...hHh...",
                   "...hhh...",
                   "...fff...",
                   "..sbBb...",
                   ".sSsbbgww",
                   ".sssbb...",
                   "..sbbb..."],
    },
    # Archer: green hood and tunic, bow. Faces right.
    "archer": {
        "key": {"g": "green3", "G": "green4", "f": "brown5", "c": "green2", "C": "green3",
                "b": "brown3", "w": "white", "l": "brown0", "a": "brown4", "t": "grey4"},
        "body": ["...gGg...",
                 "..gggg...",
                 "...fff.b.",
                 "..cCcc.wb",
                 "..cccf.wb",
                 "..cccc.b.",
                 "...cc...."],
        "legs": [["...c.c...", "...l.l...", "...l.l..."],
                 ["...c.c...", "..l...l..", "..l...l.."]],
        "attack": ["...gGg...",
                   "...ggg...",
                   "...fff..b",
                   "..cCccfwb",
                   "..cccaaat",
                   "..cccc.wb",
                   "...cc...b"],
    },
    # Burrowling (cave enemy): purple, red belly, gold eyes, grey claws.
    "enemy": {
        "key": {"p": "purple", "r": "red2", "Y": "gold3", "k": "grey4", "d": "red0"},
        "body": [".........",
                 "..pp.pp..",
                 ".ppppppp.",
                 ".pYpppYp.",
                 ".ppppppp.",
                 "pprrrrrpp",
                 ".prrrrrp."],
        "legs": [[".pp...pp.", ".kk...kk.", "........."],
                 ["..pp.pp..", "..kk.kk..", "........."]],
        "attack": [".........",
                   "..pp.pp..",
                   ".ppppppp.",
                   ".pYpppYp.",
                   "kppppppp.",
                   "kprrrrrpk",
                   ".prrrrrpk"],
    },
    # Orc warrior (Ironjaw Clan raider): olive skin, white tusks, red eye, dark iron
    # shoulders over a red war cloth, a big axe. Faces right.
    "orc": {
        "key": {"s": "green3", "S": "green4", "t": "white", "e": "red3", "a": "grey1",
                "A": "grey2", "r": "red1", "h": "brown2", "x": "grey3", "X": "grey4",
                "b": "brown1", "l": "brown0"},
        "body": ["...sSs.Xx",
                 "..ssSe.hX",
                 "...tst.h.",
                 ".aAaaA.h.",
                 "sarrrasS.",
                 ".arrra.h.",
                 "..bbbb..."],
        "legs": [["..b..b...", "..l..l...", "..l..l..."],
                 ["..b..b...", ".l....l..", ".l....l.."]],
        "attack": ["...sSs...",
                   "..ssSe...",
                   "...tst...",
                   ".aAaaA..X",
                   "sarrrashX",
                   ".arrra..x",
                   "..bbbb..."],
    },
    # Orc archer: red bandana, olive skin and bare arms, tusks, leather vest, short
    # bow. Faces right.
    "orc_archer": {
        "key": {"s": "green3", "S": "green4", "t": "white", "e": "red3", "r": "red1",
                "R": "red2", "c": "brown2", "C": "brown3", "b": "brown3", "w": "white",
                "a": "brown4", "q": "grey4", "p": "brown1", "l": "brown0"},
        "body": ["...rRr...",
                 "..sSSe...",
                 "...tst.b.",
                 ".sCccs.wb",
                 ".scccS.wb",
                 "..ccc..b.",
                 "..pppp..."],
        "legs": [["...p.p...", "...l.l...", "...l.l..."],
                 ["...p.p...", "..l...l..", "..l...l.."]],
        "attack": ["...rRr...",
                   "..sSSe...",
                   "...tst..b",
                   ".sCcssSwb",
                   ".scccaaaq",
                   "..ccc..wb",
                   "..pppp..b"],
    },
    # Zombie (cave guard): pale grey skin with green rot, red eye, arms held out in
    # front, torn blue rags, bare feet. Pale so it never reads as an orc. Faces right.
    "zombie": {
        "key": {"z": "grey3", "Z": "green4", "h": "brown1", "E": "red3", "r": "blue1",
                "R": "blue0", "p": "brown2"},
        "body": ["...hzZ...",
                 "...zZE...",
                 "....z....",
                 "..rRrzZzz",
                 "..rrrZzzZ",
                 "..rRr.r..",
                 "..pppp..."],
        "legs": [["...p.p...", "...z.z...", "...z.z..."],
                 ["...p.p...", "...z..z..", "..z...z.."]],
        "attack": ["...hzZ...",
                   "...zZE.zz",
                   "....z.zz.",
                   "..rRrzz..",
                   "..rrrr...",
                   "..rRr.r..",
                   "..pppp..."],
    },
}


def make_units():
    """units/<kind>_0.png, _1.png (walk) and _2.png (attack), 11 x 12 each."""
    files = []
    for kind, spec in UNIT_ROWS.items():
        frames = [spec["body"] + spec["legs"][0], spec["body"] + spec["legs"][1],
                  spec["attack"] + spec["legs"][0]]
        for f, rows in enumerate(frames):
            cv = Canvas(11, 12)
            rows_to(cv, rows, spec["key"], 1, 1)
            finish_unit(cv)
            files.append(cv.save(f"units/{kind}_{f}.png"))
    return files


def make_unit_flash():
    """Hit-flash copies of the town units (3 frames each)."""
    return flash_frames([(kind, 3) for kind in UNIT_ROWS])


CAMP_UNIT_KEYS = {
    # Camp Spear: leather cap, brown tunic, green shield (from the Shieldman rows)
    "camp_melee": ("melee", {"h": "brown4", "H": "brown5", "b": "brown2", "B": "brown3",
                             "s": "green2", "S": "gold1"}),
    # Camp Slinger: red hood, brown tunic (from the Archer rows)
    "camp_ranged": ("archer", {"g": "red1", "G": "red2", "c": "brown2", "C": "brown3"}),
}


def make_camp_units():
    files = []
    for kind, (base, recolour) in CAMP_UNIT_KEYS.items():
        spec = UNIT_ROWS[base]
        key = dict(spec["key"])
        key.update(recolour)
        frames = [spec["body"] + spec["legs"][0], spec["body"] + spec["legs"][1],
                  spec["attack"] + spec["legs"][0]]
        for f, rows in enumerate(frames):
            cv = Canvas(11, 12)
            rows_to(cv, rows, key, 1, 1)
            finish_unit(cv)
            files.append(cv.save(f"units/{kind}_{f}.png"))
    return files


# --------------------------------------------------------------------------
# People (villager jobs chat): job icons for the People panel (16 x 16),
# the HUD People button, the impressiveness star and the desire icons (8 x 8,
# drawn in the top-left 7 x 7, the outline fills the rest).
# --------------------------------------------------------------------------
PEOPLE_ICONS = {
    "ui/people": ([".hh.hh.", ".hh.hh.", "rrr.bbb", "rrr.bbb", "rrr.bbb", "kk..kk.", "......."],
                  {"h": "brown5", "r": "red2", "b": "blue1", "k": "brown1"}),
    "ui/icon_star": (["...Y...", "..yyy..", "yyyyyyy", ".yyyyy.", "..yyy..", ".yy.yy.", ".y...y."],
                     {"y": "gold2", "Y": "gold3"}),
    "ui/want_shelter": (["...r...", "..rrr..", ".rrrrr.", "rrrrrrr", ".bbwbb.", ".bbwbb.", ".bbbbb."],
                        {"r": "red2", "b": "brown4", "w": "brown1"}),
    "ui/want_safety": (["ggggggg", "gggcggg", "gggcggg", "gcccccg", ".gggcg.", ".ggcgg.", "..ggg.."],
                       {"g": "grey3", "c": "blue1"}),
    "ui/want_rest": (["..yyy..", ".yy....", "yy.....", "yy.....", "yy.....", ".yy..y.", "..yyy.."],
                     {"y": "gold2"}),
    "icons/job_farmer": ([
        "................", "..g...g...g.....", "..g...g...g.....", "..g...g...g.....",
        "..ggggggggg.....", "......b.........", "......b.........", "......b.........",
        "......b.........", "......b.........", "......b.........", "......b.........",
        "......b.........", "................", "................", "................"],
        {"g": "grey3", "b": "brown3"}),
    "icons/job_woodcutter": ([
        "................", "......GGG.......", ".....bGggg......", ".....bgggggg....",
        ".....bGgggg.....", ".....b.GGG......", ".....b..........", ".....b..........",
        ".....b..........", ".....b..........", ".....b..........", ".....b..........",
        ".....b..........", "................", "................", "................"],
        {"g": "grey3", "G": "grey4", "b": "brown3"}),
    "icons/job_miner": ([
        "................", "...gggggggggg...", "..gGGggggggGgg..", ".gg....b.....gg.",
        ".g.....b......g.", "g......b.......g", "g......b.......g", ".......b........",
        ".......b........", ".......b........", ".......b........", ".......b........",
        ".......b........", "................", "................", "................"],
        {"g": "grey3", "G": "grey4", "b": "brown3"}),
    "icons/job_trader": ([
        "................", "......rr........", ".....rrrr.......", "......rr........",
        "....bbbbbbbb....", "...bbbbbbbbbb...", "..bbbbbyyybbbb..", "..bbbbyYYybbbb..",
        "..bbbbbyyybbbb..", "..bbbbbbbbbbbb..", "...bbbbbbbbbb...", "....bbbbbbbb....",
        "................", "................", "................", "................"],
        {"r": "red2", "b": "brown4", "y": "gold2", "Y": "gold3"}),
    "icons/job_idle": ([
        "................", "................", "....bbbbbbbb....", "....wwwwwwww....",
        ".....wwwwww.....", "......wwww......", ".......ww.......", ".......yy.......",
        "......wyyw......", ".....wyyyyw.....", "....wyyyyyyw....", "....bbbbbbbb....",
        "................", "................", "................", "................"],
        {"b": "brown3", "w": "blue2", "y": "gold2"}),
}


def make_people():
    files = []
    for rel, (rows, key) in PEOPLE_ICONS.items():
        size = 16 if rel.startswith("icons/") else 8
        cv = Canvas(size, size)
        rows_to(cv, rows, key)
        cv.outline()
        files.append(cv.save(rel + ".png"))
    return files


# --------------------------------------------------------------------------
# The great wolf (ALIVE stage 7): units/wolf_0..3.png (walk a, walk b, bite,
# crouch before a sweep or stomp) + their flash frames, and the Wolf Den
# (buildings/wolf_den.png, its flash, its toolbar icon). Three original looks
# were drawn for Jamie (screenshots/alive_s7_wolf_looks.png); WOLF_LOOK picks
# the one the game uses. 24 x 14 grid on a 26 x 16 canvas (a 1 px margin for
# the outline), so the wolf stands well above an 11 x 12 soldier.
# Keys: D saddle, M coat, L light coat, P pale chest, R ruff, E eye, N nose,
#       K paw, T tail, S stripe, F fang.
# --------------------------------------------------------------------------
WOLF_LOOK = "A"


_WOLF_LEAN = {
    "body": [
        "..................DD....",
        ".................DMMD...",
        "................DMMMMM..",
        "...............RMMMMEMM.",
        ".....DDDDDDDDDRRMMMMMMMN",
        "..TDDMMMMMMMMMMRRMMLLPP.",
        ".TT.MMMMMMMMMMMMRRLPP...",
        "TTT.MMMMMMMMMMMMMRLP....",
        "TT..MMMLLPPPPPLMMMLP....",
        "T...MMM.......MMMLP.....",
    ],
    "bite": [
        "...................DD...",
        "..................DMMD..",
        ".................DMMMMM.",
        "................RMMMMEMM",
        ".....DDDDDDDDDRRRMMMMMMN",
        "..TDDMMMMMMMMMMRRRMMLF.F",
        ".TT.MMMMMMMMMMMMRRLPP...",
        "TTT.MMMMMMMMMMMMMRLP....",
        "TT..MMMLLPPPPPLMMMLP....",
        "T...MMM.......MMMLP.....",
    ],
    "crouch": [
        "........................",
        "........................",
        "........................",
        "...................DD...",
        "....DDDDDDDDDD....DMMD..",
        "..TDMMMMMMMMMMRRRDMMMMM.",
        ".TT.MMMMMMMMMMMRRRMMMEMM",
        "TTT.MMMMMMMMMMMMRRMMMMMN",
        "TT..MMMLLPPPPPLMMRLLPP..",
        "T...MMM.......MMMLP.....",
    ],
}


_WOLF_HEAVY = {
    "body": [
        "..................DD....",
        ".........D.D.D.D.DMMD...",
        "......D.DDDDDDDDDMMMMM..",
        "....DDDDDDDDDDDRRMMMEMM.",
        "...DDMMMMMMMMMMRRMMMMMMN",
        "..DMMMMMMMMMMMMMRRMMLLPP",
        ".DMMMMMMMMMMMMMMMRRLPP..",
        "TDMMMMMMMMMMMMMMMMRLP...",
        "TTMMMMMLLLLLLLLMMMMLP...",
        "TT.MMMMM......MMMMLP....",
    ],
    "bite": [
        "...................DD...",
        ".........D.D.D.D.DDMMD..",
        "......D.DDDDDDDDDDMMMMM.",
        "....DDDDDDDDDDDRRRMMMEMM",
        "...DDMMMMMMMMMMRRRMMMMMN",
        "..DMMMMMMMMMMMMMRRMMLF.F",
        ".DMMMMMMMMMMMMMMMRRLPP..",
        "TDMMMMMMMMMMMMMMMMRLP...",
        "TTMMMMMLLLLLLLLMMMMLP...",
        "TT.MMMMM......MMMMLP....",
    ],
    "crouch": [
        "........................",
        "........................",
        "...................DD...",
        ".........D.D.D.D..DMMD..",
        "......D.DDDDDDDDDDMMMMM.",
        "....DDDDDDDDDDDRRMMMMEMM",
        "...DMMMMMMMMMMMMRRMMMMMN",
        ".TDMMMMMMMMMMMMMMRRMLLPP",
        "TTMMMMMLLLLLLLLMMMMLP...",
        "TT.MMMMM......MMMMLP....",
    ],
}


_WOLF_CURL = {(1, 0), (2, 0), (3, 0), (4, 0), (0, 1), (1, 1), (4, 1), (5, 1), (0, 2), (5, 2), (6, 2), (5, 3),
              (6, 3), (6, 4)}


_WOLF_CURL_TIP = {(2, 1), (3, 1), (0, 3)}


_WOLF_STRIPES = [(6, 5), (5, 6), (9, 5), (8, 6), (7, 7), (12, 5), (11, 6), (10, 7)]


def _wolf_spirit(rows, dy=0):
    """Look C: the lean wolf with its tail curled over the back, stripes and dark ear tips."""
    g = [list(r) for r in rows]
    for row in g:
        for x, ch in enumerate(row):
            if ch == "T":
                row[x] = "."
    for (x, y) in _WOLF_CURL:
        if 0 <= y + dy < len(g):
            g[y + dy][x] = "T"
    for (x, y) in _WOLF_CURL_TIP:
        if 0 <= y + dy < len(g):
            g[y + dy][x] = "L"
    for (x, y) in _WOLF_STRIPES:
        if g[y + dy][x] == "M":
            g[y + dy][x] = "S"
    for y in range(4 + dy):
        for x in range(14, 24):
            if g[y][x] == "D":
                g[y][x] = "S"
                break
    return ["".join(r) for r in g]


_WOLF_LEGS = {
    "a": ["...MM..MM.....MM..MM....",
          "...MK...MK....MK...MK...",
          "...MK...MK....MK...MK...",
          "...KK...KK....KK...KK..."],
    "b": ["...MMMM........MMMM.....",
          "...MK.MK......MK..MK....",
          "..MK...MK....MK....MK...",
          "..KK...KK....KK....KK..."],
    "c": ["...MM..MM....MM..MM.....",
          "..MK...MK...MK...MK.....",
          "..MK...MK...MK....MK....",
          "..KK...KK..KK.....KK...."],
}


WOLF_LOOKS = {
    # A  Grey Elder: a lean timber wolf, gold eyes
    "A": (_WOLF_LEAN, {"D": "grey1", "M": "grey2", "L": "grey3", "P": "grey4", "R": "grey3", "E": "gold2",
                       "N": "outline", "K": "grey0", "T": "grey3", "S": "grey1", "F": "white"}),
    # B  Night Pelt: a heavy black wolf, hackles up, gold eyes
    "B": (_WOLF_HEAVY, {"D": "outline", "M": "grey0", "L": "grey1", "P": "grey2", "R": "grey1", "E": "gold2",
                        "N": "outline", "K": "shadow", "T": "grey0", "S": "grey1", "F": "white"}),
    # C  Frost Warden: pale, blue stripes, tail curled over its back
    "C": ({"body": _wolf_spirit(_WOLF_LEAN["body"]), "bite": _wolf_spirit(_WOLF_LEAN["bite"]),
           "crouch": _wolf_spirit(_WOLF_LEAN["crouch"], 1)},
          {"D": "grey3", "M": "grey4", "L": "white", "P": "white", "R": "white", "E": "blue2",
           "N": "outline", "K": "grey2", "T": "white", "S": "blue1", "F": "white"}),
}


def wolf_frame(look: str, f: int) -> Canvas:
    shape, key = WOLF_LOOKS[look]
    rows = {0: shape["body"] + _WOLF_LEGS["a"], 1: shape["body"] + _WOLF_LEGS["b"],
            2: shape["bite"] + _WOLF_LEGS["a"], 3: shape["crouch"] + _WOLF_LEGS["c"]}[f]
    assert len(rows) == 14 and all(len(r) == 24 for r in rows), (look, f)
    cv = Canvas(26, 16)
    rows_to(cv, rows, key, 1, 1)
    finish_unit(cv)
    return cv


def _wolf_den() -> Canvas:
    """buildings/wolf_den.png, 32 x 32 (2x2 tiles): a grassy earth mound with a
    dark burrow mouth under a fallen log, stones either side, a bone by the door."""
    cv = Canvas(32, 32)
    # the mound: a wide half-dome of earth
    for y in range(32):
        for x in range(32):
            d = ((x - 15.5) / 14.5) ** 2 + ((y - 23.0) / 15.0) ** 2
            if d <= 1.0 and y <= 29:
                c = "brown2"
                if d > 0.72 and y > 22:
                    c = "brown1"
                elif (x - 11) ** 2 + (y - 14) ** 2 < 30:
                    c = "brown3"
                cv.px(x, y, c)
    # a grass cap with a ragged lower edge
    rnd = random.Random(4545)
    for x in range(3, 29):
        top = next((y for y in range(32) if cv.get(x, y)[3]), 32)
        depth = 3 + rnd.randint(0, 3) - (2 if x < 6 or x > 25 else 0)
        for y in range(top, top + max(depth, 1)):
            cv.px(x, y, "green2" if y > top else "green3")
    for x in range(5, 27, 3):
        top = next((y for y in range(32) if cv.get(x, y)[3]), 32)
        cv.px(x, top - 1, "green3")
    # earth streaks and pebbles in the bank
    for _ in range(14):
        x, y = rnd.randint(4, 27), rnd.randint(17, 28)
        if cv.get(x, y)[:3] == C["brown2"][:3]:
            cv.px(x, y, rnd.choice(["brown1", "brown3", "grey2"]))
    # the burrow mouth: a dark arch
    for y in range(17, 30):
        for x in range(10, 22):
            if ((x - 15.5) / 5.5) ** 2 + ((y - 29.5) / 12.0) ** 2 <= 1.0:
                cv.px(x, y, "shadow" if y < 21 or abs(x - 15.5) > 3 else "outline")
    # a fallen log laid across the top of the mouth
    cv.rect(8, 17, 23, 18, "brown3")
    cv.hline(8, 23, 17, "brown4")
    cv.px(8, 17, "brown5")
    cv.px(8, 18, "brown5")
    cv.px(23, 18, "brown1")
    # stones either side of the door
    for (x0, y0, w, h) in ((5, 25, 4, 3), (22, 26, 4, 2), (8, 28, 2, 1)):
        cv.rect(x0, y0, x0 + w - 1, y0 + h - 1, "grey2")
        cv.hline(x0, x0 + w - 1, y0, "grey3")
    # a bone by the door
    cv.hline(19, 22, 29, "grey4")
    cv.px(18, 29, "white")
    cv.px(23, 29, "white")
    finish(cv)
    return cv


# The forms the wolf grows into (WOLF_CREATURE_PLAN.md section 10): the light
# Frost Warden is look C, the black Night Pelt look B; the Grey Elder is WOLF_LOOK.
WOLF_FORMS = {"wolf_frost": "C", "wolf_night": "B"}


def make_wolf():
    files = [wolf_frame(WOLF_LOOK, f).save(f"units/wolf_{f}.png") for f in range(4)]
    for name, look in WOLF_FORMS.items():
        files += [wolf_frame(look, f).save(f"units/{name}_{f}.png") for f in range(4)]
    files += flash_frames([("wolf", 4)] + [(name, 4) for name in WOLF_FORMS])
    files.append(_wolf_den().save("buildings/wolf_den.png"))
    files += make_building_flash(["wolf_den"])   # (no toolbar icon: the Den has no build button)
    return files
