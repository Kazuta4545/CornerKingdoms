"""Palace / town walls for the sprite maker.

Lives here: the wall styles (WALL_STYLES), the east-west and north-south
wall arms, the wall post and make_walls (buildings/<style>_<mask>.png).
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
from .core import Canvas, E, N, S, W, grit, write_png


# --------------------------------------------------------------------------
# Walls (catch-up chat): buildings/wall_<mask>.png, a palisade section that
# joins its neighbours (N1 E2 S4 W8). grid_view.gd draws these; the toolbar
# icon is made from the E|W piece. Same pixel recipe as the old code-drawn wall,
# but every colour is now a palette colour.
# --------------------------------------------------------------------------
WALL_STYLES = {
    "wall": dict(edge="outline", shade="shadow", body="brown3", light="brown4", mid="brown2", dark="brown1"),
    # Stone Walls tech (tier 2): grey blocks, same connected shape.
    "stone_wall": dict(edge="outline", shade="shadow", body="grey2", light="grey3", mid="grey1", dark="grey0"),
    # Gate: wooden section with a dark doorway; soldiers and villagers walk through, raiders don't.
    "gate": dict(edge="outline", shade="shadow", body="brown3", light="gold1", mid="brown2", dark="brown1", door=True),
}


# Every repeating pattern below has a period of 4 px (16 / 4), so an arm lines
# up with the next tile's arm. Light comes from the top-left.
def _wall_arm_ew(cv: Canvas, st: dict, stone: bool):
    """East-west arm: rows 5..12 across the whole tile (front face below a top)."""
    cv.rect(0, 13, 15, 14, st["shade"])            # ground shadow under the arm
    cv.rect(0, 5, 15, 12, st["edge"])
    for x in range(16):
        k = x % 4
        if stone:
            cv.px(x, 6, st["body"] if k == 3 else st["light"])          # cap stones
            for y in (7, 8):                                             # upper course
                cv.px(x, y, st["mid"] if k == 0 else st["body"])
            cv.px(x, 9, st["mid"])                                       # mortar line
            cv.px(x, 10, st["mid"] if k == 2 else st["body"])            # lower course,
            cv.px(x, 11, st["mid"] if k == 2 else st["dark"])            # staggered, in shade
            if k == 1:
                cv.px(x, 7, st["light"])                                 # brick highlights
            if k == 3:
                cv.px(x, 10, st["light"])
        else:
            # sharpened logs, 3 px wide with a 1 px gap; every log's tip pokes up
            if k == 2:
                cv.px(x, 4, st["edge"])
                cv.px(x, 5, st["light"])
            cv.px(x, 6, st["mid"] if k == 0 else st["light"])
            for y in range(7, 11):
                cv.px(x, y, (st["mid"], st["light"], st["body"], st["body"])[k])
            cv.px(x, 11, st["mid"] if k == 0 else st["dark"])
    if stone:
        for x in (5, 13):                                                # weathering
            cv.px(x, 8, st["dark"])
        cv.px(11, 11, "green2")                                          # a speck of moss
    else:
        for x in (3, 11):                                                # wood grain
            cv.px(x, 9, st["mid"])


def _wall_arm_ns(cv: Canvas, st: dict, stone: bool):
    """North-south arm: columns 5..12 down the whole tile, seen from above."""
    cv.rect(13, 0, 13, 15, st["shade"])            # shadow on the east side
    cv.rect(5, 0, 12, 15, st["edge"])
    for y in range(16):
        k = y % 4
        if k == 0:
            cv.hline(6, 11, y, st["mid"])          # gap between logs / cap stones
            continue
        cv.hline(6, 11, y, st["body"])
        cv.px(6, y, st["light"])
        cv.px(11, y, st["dark"])
        if k == 1:
            cv.hline(7, 9 if stone else 8, y, st["light"])
        elif k == 3 and not stone:
            cv.hline(7, 10, y, st["dark"] if y % 8 == 3 else st["body"])
    if not stone:
        for y in (2, 10):                                                # log rings
            cv.px(9, y, st["mid"])


def _wall_post(cv: Canvas, st: dict, stone: bool):
    """The post or tower block every piece has in its middle."""
    cv.rect(4, 13, 13, 14, st["shade"])
    cv.rect(13, 4, 13, 14, st["shade"])
    cv.rect(3, 3, 12, 13, st["edge"])
    cv.rect(4, 4, 11, 12, st["body"])
    if stone:
        # crenellated top: merlons with gaps, then brick courses
        for x in range(4, 12):
            cv.px(x, 4, st["mid"] if x in (6, 9) else st["light"])
        cv.hline(4, 11, 5, st["mid"])
        # three courses (rows 6-7, 9, 11) split by mortar rows 8 and 10;
        # vertical joints every 4 px, staggered course to course
        for y in (8, 10):
            cv.hline(4, 11, y, st["mid"])
        for y, off in ((6, 0), (7, 0), (9, 2), (11, 0)):
            for x in range(4, 12):
                if (x + off) % 4 == 0:
                    cv.px(x, y, st["mid"])
        for y in (6, 7, 9, 11):
            cv.px(4, y, st["light"])
        cv.vline(11, 6, 12, st["dark"])
        cv.hline(5, 11, 12, st["dark"])
        cv.px(8, 7, st["light"])
        cv.px(6, 9, st["light"])
        cv.px(9, 11, "green2")
    else:
        # a thick corner log: a ringed top, then a grained front
        cv.hline(5, 10, 4, st["light"])
        cv.hline(4, 11, 5, st["light"])
        cv.px(4, 4, st["body"])
        cv.px(11, 4, st["body"])
        cv.hline(6, 9, 6, st["mid"])                                     # growth ring
        cv.px(7, 5, st["mid"])
        cv.px(8, 5, st["body"])
        for y in range(7, 12):
            for x in range(4, 12):
                cv.px(x, y, (st["mid"], st["light"], st["body"], st["body"])[x % 4])
        cv.vline(11, 7, 12, st["dark"])
        cv.hline(4, 11, 12, st["dark"])
        cv.px(6, 9, st["mid"])
        cv.px(9, 10, st["mid"])


def make_walls():
    files = []
    for style_id, st in WALL_STYLES.items():
        stone = style_id == "stone_wall"
        for mask in range(16):
            cv = Canvas(16, 16)
            if mask & (E | W):
                _wall_arm_ew(cv, st, stone)
            if mask & (N | S):
                _wall_arm_ns(cv, st, stone)
            _wall_post(cv, st, stone)
            if st.get("door"):
                # doorway: dark planks held by an iron band, gold handle
                cv.rect(6, 6, 9, 12, "outline")
                cv.rect(7, 7, 8, 12, "brown0")
                cv.hline(6, 9, 6, st["light"])
                cv.hline(7, 8, 9, "grey1")
                cv.px(8, 10, "gold2")
            if stone:
                # Dusk C-gothic grit: fine dither and a hairline crack in the stone
                grit(cv, 900 + mask, st["body"], share=0.18, cracks=1, dark=st["dark"])
            files.append(write_png(cv.img, f"buildings/{style_id}_{mask}.png"))
    return files
