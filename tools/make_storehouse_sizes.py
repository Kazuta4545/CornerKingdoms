"""Mockup branch only: the Storehouse at 1x1, 2x2 and 3x3 tiles.

Four-arm design taken from the 4x4 reference: a central hall, four walls
dividing four corner pens, one resource heap in each corner (stone top-left,
gold top-right, food bottom-left, wood bottom-right). Each size is drawn to
suit its own pixels instead of being a scaled-down copy. 32-colour palette only.

    python tools/make_storehouse_sizes.py

Writes assets/sprites/buildings/storehouse_{1x1,2x2,3x3}.png
"""
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import make_sprites as M

HEAP_RAMP = {
    "stone": ("grey3", "grey2", "blue1", "grey0"),
    "gold": ("gold3", "gold2", "gold1", "gold0"),
    "food": ("white", "brown5", "brown4", "brown2"),
    "wood": ("brown3", "brown2", "brown2", "brown1"),
}


def mound(cv, cx, cy, r, ramp, rnd, kind):
    """One round heap seen from above, lit from the top left (from the 4x4 design)."""
    light, mid, dark, deep = ramp
    cx, cy = float(cx), float(cy)
    for y in range(cv.h):
        for x in range(cv.w):
            u, v = (x - cx) / r, (y - cy) / r
            d = u * u + v * v
            if d > 1.0:
                continue
            shade = (u + v) * 0.55 + d * 0.35
            c = light if shade < -0.35 else (mid if shade < 0.25 else (dark if shade < 0.75 else deep))
            if d > 0.74 and u + v > -0.2:
                c = deep
            if kind == "stone" and rnd.random() < 0.20:
                c = rnd.choice((light, mid, dark))
            elif kind == "food" and rnd.random() < 0.09:
                c = rnd.choice((light, dark))
            cv.px(x, y, c)
    if kind == "wood":                       # a sawn log end: face and rings
        for y in range(cv.h):
            for x in range(cv.w):
                d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5 / r
                if d <= 0.72:
                    cv.px(x, y, "brown3" if 0.30 < d <= 0.50 else ("brown5" if x + y < cx + cy else "brown4"))
        cv.px(int(cx), int(cy), "brown1")
    elif kind == "gold":
        cv.px(int(cx - r * 0.45), int(cy - r * 0.45), "white")
    elif kind == "stone":
        cv.px(int(cx - r * 0.4), int(cy - r * 0.4), "white")


def draw(size: int):
    cv = M.Canvas(size, size)
    rnd = random.Random(900 + size)
    n = size - 1
    cx = cy = n / 2.0
    mid = size // 2

    # packed earth floor
    for y in range(1, n):
        for x in range(1, n):
            r = rnd.random()
            cv.px(x, y, "brown0" if r < 0.10 else ("brown2" if r < 0.16 else "brown1"))

    # stone wall ring
    for x in range(size):
        cv.px(x, 0, "grey2")
        cv.px(x, n, "grey1")
    for y in range(size):
        cv.px(0, y, "grey2")
        cv.px(n, y, "grey1")

    # four arms (a cross), then the hall is drawn over the centre
    arm = 2 if size >= 40 else 1
    a0 = mid - arm // 2
    for dx in range(arm):
        cv.vline(a0 + dx, 1, n - 1, "grey1")
    for dy in range(arm):
        cv.hline(1, n - 1, a0 + dy, "grey1")

    # hall: an octagon drum (red eave, plank roof, gold crest), drawn last
    hr = {16: 2, 32: 5, 48: 8}[size]
    roof = {16: 1, 32: 3, 48: 5}[size]
    for y in range(size):
        for x in range(size):
            ddx, ddy = abs(x - cx), abs(y - cy)
            if ddx <= hr and ddy <= hr and ddx + ddy <= hr * 1.45:
                if ddx <= roof and ddy <= roof and ddx + ddy <= roof * 1.45:
                    if ddx <= 1 and ddy <= 1:
                        cv.px(x, y, "gold2")
                    else:
                        c = "brown3"
                        if int(y) % 3 == 0:
                            c = "brown2"
                        elif x < cx and y < cy and rnd.random() < 0.30:
                            c = "brown4"
                        cv.px(x, y, c)
                else:
                    cv.px(x, y, "red2" if x + y < cx + cy else "red1")

    # door on the south side of the hall
    dw = 2 if size >= 32 else 1
    for x in range(mid - dw, mid + dw):
        cv.vline(x, int(cy + hr * 0.55), int(cy + hr), "brown0")

    # one heap per corner, on a small wooden pallet once there is room
    frac = {16: 0.22, 32: 0.27, 48: 0.28}[size]
    for (fx, fy, kind) in ((frac, frac, "stone"), (1 - frac, frac, "gold"),
                           (frac, 1 - frac, "food"), (1 - frac, 1 - frac, "wood")):
        hx, hy = int(size * fx), int(size * fy)
        r = {16: 1.7, 32: 3.4, 48: 5.2}[size]
        if size >= 32:
            cv.rect(hx - 4, hy + 2, hx + 4, hy + 3, "brown3")
            cv.hline(hx - 4, hx + 4, hy + 3, "brown2")
        mound(cv, hx, hy, r, HEAP_RAMP[kind], rnd, kind)
    cv.outline()
    return cv


def main() -> None:
    out = M.SPR / "buildings"
    out.mkdir(parents=True, exist_ok=True)
    for size in (16, 32, 48):
        cv = draw(size)
        p = out / ("storehouse_%dx%d.png" % (size // 16, size // 16))
        cv.img.save(p)
        print("WROTE", p.relative_to(M.ROOT).as_posix(), cv.img.size)


if __name__ == "__main__":
    main()
