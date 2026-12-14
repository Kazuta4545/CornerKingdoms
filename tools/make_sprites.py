"""Corner Kingdoms sprite generator.

Draws every sprite pixel by pixel from ONE shared 32-colour palette, so all art
stays consistent and crisp. All art here is original.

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

ROOT = Path(__file__).resolve().parent.parent
SPR = ROOT / "assets" / "sprites"
PAL_DIR = ROOT / "assets" / "palette"
HAND_EDITED = Path(__file__).resolve().parent / "hand_edited.txt"
HASHES = Path(__file__).resolve().parent / "sprite_hashes.json"
FORCE = "--force" in sys.argv
SKIPPED: list[str] = []


def _sha1(data: bytes) -> str:
    return hashlib.sha1(data).hexdigest()


def _hand_edited() -> set[str]:
    if not HAND_EDITED.exists():
        return set()
    out = set()
    for line in HAND_EDITED.read_text(encoding="utf-8").splitlines():
        line = line.split("#", 1)[0].strip().replace("\\", "/")
        if line:
            out.add(line)
    return out


_HASH_DB: dict[str, str] = json.loads(HASHES.read_text(encoding="utf-8")) if HASHES.exists() else {}


def finish(cv: "Canvas"):
    """A building's last step: rim light, then an outline lit on the top-left.
    No baked ground shadow: the game draws it (see tex_cache.gd draw_shadow)."""
    cv.light()
    cv.outline(lit=True)


def finish_unit(cv: "Canvas"):
    """A unit's last step: light from straight above (top edges one step up,
    bottom edges one step down), then a black outline. Units flip to face left,
    so their light must not lean to one side. Their contact shadow is drawn by
    the game (army.gd, walkers.gd)."""
    cv.light(top_only=True)
    cv.outline()


def write_png(img: Image.Image, rel: str) -> Path:
    """Save a sprite unless that would wipe a hand edit (see the module notes)."""
    out = SPR / rel
    buf = io.BytesIO()
    img.save(buf, format="PNG")
    new = buf.getvalue()
    if out.exists() and not FORCE:
        disk = out.read_bytes()
        if rel in _hand_edited():
            SKIPPED.append(f"{rel} (listed in tools/hand_edited.txt)")
            return out
        if disk != new and _HASH_DB.get(rel) != _sha1(disk):
            SKIPPED.append(f"{rel} (changed outside this script; list it in hand_edited.txt, or use --force)")
            return out
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_bytes(new)
    _HASH_DB[rel] = _sha1(new)
    return out

# --------------------------------------------------------------------------
# Palette: 32 colours. Light comes from the top-left.
# --------------------------------------------------------------------------
PALETTE = [
    ("outline", "1a1420"), ("shadow", "2b2433"),
    ("green0", "1e3b2c"), ("green1", "2c5534"), ("green2", "3e6f38"),
    ("green3", "5a8a3c"), ("green4", "7fa645"), ("green5", "b0c85a"),
    ("brown0", "3a2318"), ("brown1", "5b3822"), ("brown2", "7e522d"),
    ("brown3", "a5703c"), ("brown4", "cc9b5a"), ("brown5", "e8c48a"),
    ("red0", "5c1f2a"), ("red1", "8a2e30"), ("red2", "b54838"), ("red3", "d9714a"),
    ("grey0", "393a48"), ("grey1", "595b68"), ("grey2", "81838c"),
    ("grey3", "aeaeb0"), ("grey4", "d8d6cc"),
    ("gold0", "7a5a1a"), ("gold1", "b98c26"), ("gold2", "e6bf3e"), ("gold3", "f6e49a"),
    ("blue0", "263a66"), ("blue1", "3f66a3"), ("blue2", "78a8d0"),
    ("white", "f4efe2"), ("purple", "6a3f74"),
]
C = {n: tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,) for n, h in PALETTE}
CLEAR = (0, 0, 0, 0)

# Light ramps, darkest first: one step up a ramp is "lit", one step down "shaded".
# Used by Canvas.light() and the lit-side outline (light comes from the top-left).
# A colour on several ramps takes its steps from the first one listed: grey comes
# before brown so white shades to cool grey4, not tan.
RAMPS = [
    ["outline", "shadow", "green0", "green1", "green2", "green3", "green4", "green5"],
    ["outline", "grey0", "grey1", "grey2", "grey3", "grey4", "white"],
    ["outline", "brown0", "brown1", "brown2", "brown3", "brown4", "brown5", "white"],
    ["outline", "red0", "red1", "red2", "red3", "brown5"],
    ["brown0", "gold0", "gold1", "gold2", "gold3", "white"],
    ["outline", "blue0", "blue1", "blue2", "white"],
    ["outline", "shadow", "purple"],
]
LIGHTER: dict = {}
DARKER: dict = {}
RAMP_STEP: dict = {}     # a colour's place on its (first) ramp
for _r in RAMPS:
    for _i, _n in enumerate(_r):
        LIGHTER.setdefault(_n, _r[min(_i + 1, len(_r) - 1)])
        DARKER.setdefault(_n, _r[max(_i - 1, 0)])
        RAMP_STEP.setdefault(_n, _i)
# The sunlit outline is never lighter than this step of its ramp, so a pale edge
# (a white stone lip) still has a mid-dark rim against dark ground.
LIT_EDGE_MAX = 2
NAME_OF = {v: k for k, v in C.items()}


# --------------------------------------------------------------------------
# Tiny drawing helpers (all coordinates inclusive)
# --------------------------------------------------------------------------
class Canvas:
    def __init__(self, w: int, h: int):
        self.w, self.h = w, h
        self.img = Image.new("RGBA", (w, h), CLEAR)
        self.p = self.img.load()

    def px(self, x, y, c, wrap=False):
        if wrap:
            x, y = x % self.w, y % self.h
        if 0 <= x < self.w and 0 <= y < self.h:
            self.p[x, y] = C[c] if isinstance(c, str) else c

    def get(self, x, y):
        if 0 <= x < self.w and 0 <= y < self.h:
            return self.p[x, y]
        return CLEAR

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.px(x, y, c)

    def hline(self, x0, x1, y, c):
        self.rect(x0, y, x1, y, c)

    def vline(self, x, y0, y1, c):
        self.rect(x, y0, x, y1, c)

    def box(self, x0, y0, x1, y1, fill, edge="outline"):
        self.rect(x0, y0, x1, y1, edge)
        self.rect(x0 + 1, y0 + 1, x1 - 1, y1 - 1, fill)

    def outline(self, c="outline", lit=False):
        """Add a 1 px outline around every opaque shape (4-neighbour).

        lit=True: where the outline faces the light (the shape is to its right or
        below it, nothing on its other side), it takes a dark shade of the colour
        it borders instead of black, so the top-left edges read as sunlit."""
        src = self.img.copy().load()
        for y in range(self.h):
            for x in range(self.w):
                if src[x, y][3]:
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < self.w and 0 <= ny < self.h and src[nx, ny][3]:
                        self.p[x, y] = C[c]
                        break
        if not lit:
            return
        src = self.img.copy().load()
        for y in range(self.h):
            for x in range(self.w):
                if src[x, y] != C[c]:
                    continue
                for dx, dy in ((1, 0), (0, 1)):
                    nx, ny, ox, oy = x + dx, y + dy, x - dx, y - dy
                    inner = 0 <= nx < self.w and 0 <= ny < self.h and src[nx, ny][3] and src[nx, ny] != C[c]
                    open_side = not (0 <= ox < self.w and 0 <= oy < self.h) or src[ox, oy][3] == 0
                    if inner and open_side:
                        n = NAME_OF.get(src[nx, ny])
                        edge = DARKER.get(DARKER.get(n, c), c)
                        while RAMP_STEP.get(edge, 0) > LIT_EDGE_MAX:
                            edge = DARKER[edge]
                        self.p[x, y] = C[edge]
                        break

    def light(self, top_only=False):
        """Rim light and shade from the silhouette: every edge pixel facing the
        top or the left goes one step up its ramp, every edge pixel facing the
        bottom or the right one step down. top_only: only the top (up) and
        bottom (down) edges, the same either way round. Run before outline()."""
        src = self.img.copy().load()

        def solid(x, y):
            return 0 <= x < self.w and 0 <= y < self.h and src[x, y][3] > 0

        for y in range(self.h):
            for x in range(self.w):
                if not solid(x, y):
                    continue
                n = NAME_OF.get(src[x, y])
                if n is None or n == "outline":
                    continue
                if not solid(x, y - 1) or (not top_only and not solid(x - 1, y)):
                    self.p[x, y] = C[LIGHTER.get(n, n)]
                elif not solid(x, y + 1) or (not top_only and not solid(x + 1, y)):
                    self.p[x, y] = C[DARKER.get(n, n)]

    def shadow(self, dx=1, dy=1, c="green1"):
        """Ground shadow down-right of the sprite, baked in `c`. Buildings and trees
        no longer use it: their shadow is drawn at runtime (grid_view.gd, trees.gd)
        as a see-through silhouette, which works on every ground."""
        src = self.img.copy().load()
        for y in range(self.h):
            for x in range(self.w):
                sx, sy = x - dx, y - dy
                if src[x, y][3] == 0 and 0 <= sx < self.w and 0 <= sy < self.h and src[sx, sy][3]:
                    self.p[x, y] = C[c]

    def save(self, rel: str):
        return write_png(self.img, rel)


# --------------------------------------------------------------------------
# Ground texture helpers: soft clumps instead of per-pixel speckle. The noise
# repeats every 16 px, so a tile wraps onto itself, and its clumps are small
# enough that any tile can sit next to any other without a visible seam.
# --------------------------------------------------------------------------
BAYER4 = ((0, 8, 2, 10), (12, 4, 14, 6), (3, 11, 1, 9), (15, 7, 13, 5))


def _noise16(rnd: random.Random, period: int) -> list:
    """Tileable value noise on 16 x 16: a random lattice every `period` px,
    wrapped, smoothly interpolated between lattice points."""
    n = 16 // period
    lat = [[rnd.random() for _ in range(n)] for _ in range(n)]
    out = [[0.0] * 16 for _ in range(16)]
    for y in range(16):
        for x in range(16):
            gx, gy = x / period, y / period
            ix, iy = int(gx), int(gy)
            fx, fy = gx - ix, gy - iy
            sx, sy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
            x0, y0, x1, y1 = ix % n, iy % n, (ix + 1) % n, (iy + 1) % n
            top = lat[y0][x0] + (lat[y0][x1] - lat[y0][x0]) * sx
            bot = lat[y1][x0] + (lat[y1][x1] - lat[y1][x0]) * sx
            out[y][x] = top + (bot - top) * sy
    return out


def _mottle(cv: Canvas, seed: int, ramp: tuple, shares: tuple, dither: float = 0.12,
            weights: tuple = (0.2, 0.45, 0.35)):
    """Fill the whole tile from `ramp` (dark -> light) in soft clumps; colour i
    covers about shares[i] of the 256 pixels (the last takes the rest). A light
    ordered dither breaks up the edge between two shades. `weights` mixes noise
    of 8, 4 and 2 px clumps: the more weight on the small ones, the less a
    tile's own shape shows when it repeats across the map with its grid line."""
    rnd = random.Random(seed)
    a, b, c = _noise16(rnd, 8), _noise16(rnd, 4), _noise16(rnd, 2)
    wa, wb, wc = weights
    val = {}
    for y in range(16):
        for x in range(16):
            v = a[y][x] * wa + b[y][x] * wb + c[y][x] * wc
            val[(x, y)] = v + (BAYER4[y % 4][x % 4] / 15.0 - 0.5) * dither
    order = sorted(val, key=val.get)
    i = 0
    for col, share in zip(ramp, shares):
        k = round(share * 256)
        for (x, y) in order[i:i + k]:
            cv.px(x, y, col)
        i += k
    for (x, y) in order[i:]:
        cv.px(x, y, ramp[-1])


def _flecks(cv: Canvas, rnd: random.Random, n: int, c, on=None):
    """`n` single pixels of colour c, only on pixels of colour `on` if given."""
    tries = 0
    while n > 0 and tries < 400:
        tries += 1
        x, y = rnd.randrange(16), rnd.randrange(16)
        if on is None or cv.get(x, y) == C[on]:
            cv.px(x, y, c)
            n -= 1


# --------------------------------------------------------------------------
# Terrain: 16 x 16 grass variants, tileable in any mix
# --------------------------------------------------------------------------
def grass_base(seed: int) -> Canvas:
    rnd = random.Random(seed)
    cv = Canvas(16, 16)
    # soft light and dark clumps of grass, a sunlit blade tip or two on the
    # light clumps and dark roots in the dark ones. Kept sparse: the same tile
    # repeats all over the map, so bright marks would line up into a lattice.
    _mottle(cv, seed, ("green2", "green3", "green4"), (0.10, 0.82, 0.08), dither=0.2,
            weights=(0.0, 0.3, 0.7))
    _flecks(cv, rnd, 2, "green5", on="green4")
    _flecks(cv, rnd, 3, "green1", on="green2")
    return cv


def tuft(cv: Canvas, x, y):
    """Small grass tuft: light tips, dark root. Wraps across tile edges."""
    cv.px(x, y, "green4", True)
    cv.px(x - 1, y + 1, "green4", True)
    cv.px(x + 1, y + 1, "green5", True)
    cv.px(x, y + 1, "green2", True)
    cv.px(x - 1, y + 2, "green2", True)
    cv.px(x + 1, y + 2, "green2", True)


def make_terrain():
    files = []
    # 1: plain grass with two tufts
    cv = grass_base(11)
    tuft(cv, 4, 3)
    tuft(cv, 11, 10)
    files.append(cv.save("terrain/grass_1.png"))

    # 2: grass with tiny flowers
    cv = grass_base(22)
    tuft(cv, 12, 2)
    for (x, y, c) in ((3, 5, "white"), (9, 12, "gold2"), (13, 8, "white"), (5, 13, "gold3")):
        cv.px(x, y, c)
        cv.px(x, y + 1, "green1")
    files.append(cv.save("terrain/grass_2.png"))

    # 3: grass with a pebble
    cv = grass_base(33)
    tuft(cv, 3, 10)
    cv.rect(9, 5, 11, 6, "grey2")
    cv.px(9, 5, "grey3")
    cv.px(10, 5, "grey3")
    cv.hline(9, 11, 7, "green1")
    cv.px(12, 6, "green1")
    cv.px(4, 3, "grey2")
    files.append(cv.save("terrain/grass_3.png"))

    # 4: darker clover patch
    cv = grass_base(44)
    for (x, y) in ((5, 6), (7, 5), (6, 8), (8, 7), (10, 9), (4, 9)):
        cv.px(x, y, "green2")
        cv.px(x + 1, y, "green2")
        cv.px(x, y + 1, "green1")
    cv.px(7, 6, "green4")
    tuft(cv, 13, 12)
    files.append(cv.save("terrain/grass_4.png"))

    # 5: worn dirt patch (used sparingly for variety)
    cv = grass_base(55)
    for (x0, x1, y) in ((5, 9, 5), (4, 11, 6), (4, 11, 7), (5, 10, 8), (6, 9, 9)):
        cv.hline(x0, x1, y, "brown3")
    for (x, y) in ((6, 6), (9, 7), (7, 8)):
        cv.px(x, y, "brown2")
    cv.px(5, 6, "brown4")
    cv.px(7, 5, "brown4")
    cv.hline(6, 9, 10, "green2")
    files.append(cv.save("terrain/grass_5.png"))
    return files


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


# --------------------------------------------------------------------------
# Water, pond shore and road tiles (auto-joining by neighbour mask)
# Mask bits: N=1, E=2, S=4, W=8 (set = the same kind of tile is on that side)
# --------------------------------------------------------------------------
N, E, S, W = 1, 2, 4, 8


def make_water():
    """terrain/water_0.png and water_1.png: tileable water, ripples move on frame 1."""
    files = []
    for frame in (0, 1):
        cv = Canvas(16, 16)
        cv.rect(0, 0, 15, 15, "blue1")
        rnd = random.Random(77)
        for _ in range(10):
            x, y = rnd.randrange(16), rnd.randrange(16)
            cv.px(x, y, "blue0", True)
        for (x, y) in ((2, 3), (9, 6), (4, 11), (12, 13)):
            x += frame                      # ripples drift one pixel
            cv.px(x, y, "blue2", True)
            cv.px(x + 1, y, "blue2", True)
            cv.px(x + 2, y + 1, "blue2", True)
            cv.px(x - 1, y + 1, "blue0", True)
        cv.px((13 + frame * 2) % 16, 2, "white")   # glint
        files.append(cv.save(f"terrain/water_{frame}.png"))
    return files


def make_pond_shores():
    """buildings/pond_<mask>.png: shore overlay drawn on top of animated water.
    Sides with no pond neighbour get a mud bank; outer corners are rounded
    with grass so separate ponds look round and joined ponds merge."""
    files = []
    for mask in range(16):
        cv = Canvas(16, 16)
        sides = {N: [(x, 0) for x in range(16)], S: [(x, 15) for x in range(16)],
                 W: [(0, y) for y in range(16)], E: [(15, y) for y in range(16)]}
        inner = {N: [(x, 1) for x in range(1, 15)], S: [(x, 14) for x in range(1, 15)],
                 W: [(1, y) for y in range(1, 15)], E: [(14, y) for y in range(1, 15)]}
        for bit in (N, E, S, W):
            if not mask & bit:
                for (x, y) in sides[bit]:
                    cv.px(x, y, "brown2")
                for (x, y) in inner[bit]:
                    cv.px(x, y, "blue2")
        for (bx, by, cx, cy) in ((N, W, 0, 0), (N, E, 15, 0), (S, W, 0, 15), (S, E, 15, 15)):
            if not mask & bx and not mask & by:
                dx = 1 if cx == 0 else -1
                dy = 1 if cy == 0 else -1
                cv.px(cx, cy, "green3")
                cv.px(cx + dx, cy, "green2")
                cv.px(cx, cy + dy, "green2")
                cv.px(cx + dx, cy + dy, "brown2")
        files.append(cv.save(f"buildings/pond_{mask}.png"))
    return files


def make_roads():
    """buildings/road_<mask>.png: a 6 px dirt path joining to neighbouring roads."""
    files = []
    for mask in range(16):
        cv = Canvas(16, 16)
        fill = set()
        for y in range(5, 11):
            for x in range(5, 11):
                fill.add((x, y))
        if mask & N:
            fill |= {(x, y) for x in range(5, 11) for y in range(0, 5)}
        if mask & S:
            fill |= {(x, y) for x in range(5, 11) for y in range(11, 16)}
        if mask & W:
            fill |= {(x, y) for x in range(0, 5) for y in range(5, 11)}
        if mask & E:
            fill |= {(x, y) for x in range(11, 16) for y in range(5, 11)}
        for (x, y) in fill:
            edge = any(0 <= x + dx < 16 and 0 <= y + dy < 16 and (x + dx, y + dy) not in fill
                       for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if edge:
                c = "brown2"
            elif (x * 7 + y * 3) % 11 == 0:
                c = "brown4"
            elif (x * 5 + y * 9) % 23 == 0:
                c = "grey2"
            else:
                c = "brown3"
            cv.px(x, y, c)
        # soft grass shadow along the lower / right edges of the path
        src = cv.img.copy().load()
        for y in range(16):
            for x in range(16):
                if src[x, y][3] == 0 and ((x - 1 >= 0 and (x - 1, y) in fill) or (y - 1 >= 0 and (x, y - 1) in fill)):
                    cv.px(x, y, "green2")
        files.append(cv.save(f"buildings/road_{mask}.png"))
    return files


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


# --------------------------------------------------------------------------
# RTS pieces: Keep, Barracks, caves, soldiers, enemy, arrows, markers, UI
# --------------------------------------------------------------------------
def rows_to(cv: Canvas, rows: list[str], key: dict[str, str], ox: int = 0, oy: int = 0):
    """Paint a list of strings ('.' = empty) at (ox, oy) using key char -> palette name."""
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != ".":
                cv.px(ox + x, oy + y, key[ch])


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


def make_caves():
    """buildings/cave.png and cave_cleared.png, 32 x 32 (2x2 tiles): a mossy
    rock mound with a dark mouth. Cleared: rubble in the mouth, gold flag."""
    files = []
    for cleared in (False, True):
        rnd = random.Random(31)
        cv = Canvas(32, 32)
        for y in range(32):
            for x in range(32):
                if ((x - 15.5) / 15.0) ** 2 + ((y - 19.0) / 12.5) ** 2 <= 1.0 and y <= 30:
                    shade = (x - 15.5) / 15.0 + (y - 19.0) / 12.5
                    c = "grey3" if shade < -0.7 else "grey2" if shade < 0.5 else "grey1"
                    if rnd.random() < 0.05:
                        c = "grey0"
                    cv.px(x, y, c)
        for (x, y) in ((9, 8), (10, 8), (11, 7), (12, 7), (13, 7), (19, 8), (20, 8), (8, 9), (21, 9)):
            cv.px(x, y, "green3")
            cv.px(x, y + 1, "green2")
        for y in range(16, 31):
            for x in range(9, 23):
                if ((x - 15.5) / 6.0) ** 2 + ((y - 24.0) / 8.0) ** 2 <= 1.0:
                    cv.px(x, y, "outline" if ((x - 15.5) / 5.0) ** 2 + ((y - 25.0) / 7.0) ** 2 <= 1.0 else "shadow")
        if not cleared:
            cv.px(13, 23, "red3")
            cv.px(17, 23, "red3")
            for (x, y) in ((6, 29), (7, 28), (24, 29), (25, 29)):
                cv.px(x, y, "white")
        else:
            for (x, y, c) in ((10, 28, "grey3"), (11, 27, "grey2"), (12, 28, "grey3"), (14, 27, "grey3"),
                              (15, 28, "grey2"), (17, 27, "grey3"), (18, 28, "grey2"), (20, 28, "grey3"),
                              (13, 29, "grey2"), (16, 29, "grey3"), (19, 29, "grey2"), (12, 26, "grey2"),
                              (16, 26, "grey3"), (19, 26, "grey2")):
                cv.px(x, y, c)
            cv.vline(22, 1, 10, "brown1")
            cv.rect(23, 1, 27, 4, "gold2")
            cv.hline(23, 27, 1, "gold3")
            cv.px(27, 4, CLEAR)
        cv.outline()
        files.append(cv.save("buildings/cave_cleared.png" if cleared else "buildings/cave.png"))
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


def make_impacts():
    """fx/spark_0..2, hitdust_0..2 (7 x 7), puff_0..3 (11 x 11), builddust_0..3 (9 x 6)."""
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


def make_unit_flash():
    """Hit-flash copies of the town units (3 frames each)."""
    return flash_frames([(kind, 3) for kind in UNIT_ROWS])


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


# --------------------------------------------------------------------------
# Toolbar icons (16 x 16), made from the building sprites on disk
# --------------------------------------------------------------------------
def _halve(img: Image.Image) -> Image.Image:
    """2x2 -> 1 px: most common opaque colour of each block (darker wins ties);
    a block that is mostly transparent stays transparent. Keeps palette colours."""
    src = img.convert("RGBA").load()
    w, h = img.width // 2, img.height // 2
    out = Image.new("RGBA", (w, h), CLEAR)
    for y in range(h):
        for x in range(w):
            block = [src[x * 2 + dx, y * 2 + dy] for dy in (0, 1) for dx in (0, 1)]
            opaque = [c for c in block if c[3]]
            if len(opaque) < 2:
                continue
            best = max(set(opaque), key=lambda c: (opaque.count(c), -sum(c[:3])))
            out.putpixel((x, y), best)
    return out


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
            files.append(write_png(cv.img, f"buildings/{style_id}_{mask}.png"))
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


# --------------------------------------------------------------------------
# Biomes (raids + biomes chat): ground, liquid + shores, obstacles and
# decorations for every biome except meadow (meadow keeps the original
# grass_N / water_N / pond_N files). terrain/<biome>/...:
#   ground_1..5.png (5 = rare), liquid_0/1.png, shore_<mask>.png (N1 E2 S4 W8),
#   rock_1/2.png (obstacle terrain), decor_1..3.png (drawn on some ground tiles)
# --------------------------------------------------------------------------
BIOMES = {
    # base, speckles [(chance, colour)], liquid (base, dark, light, glint),
    # shore (bank, inner), corner ground
    "forest":   dict(base="green2", spk=[(0.12, "green1"), (0.05, "green3"), (0.02, "brown2")],
                     liquid=("blue1", "blue0", "blue2", "white"), shore=("brown1", "blue2")),
    "tundra":   dict(base="white", spk=[(0.10, "grey4"), (0.04, "blue2")],
                     liquid=("blue2", "grey3", "white", "white"), shore=("grey3", "grey4")),
    "desert":   dict(base="brown5", spk=[(0.10, "brown4"), (0.04, "gold3")],
                     liquid=("blue1", "blue0", "blue2", "white"), shore=("gold1", "green3")),
    "swamp":    dict(base="green1", spk=[(0.12, "green0"), (0.05, "brown1"), (0.03, "green2")],
                     liquid=("green0", "brown0", "green1", "purple"), shore=("brown0", "green2")),
    "volcanic": dict(base="grey0", spk=[(0.12, "shadow"), (0.06, "grey1"), (0.01, "red1")],
                     liquid=("red2", "red1", "red3", "gold2"), shore=("outline", "red0")),
    "mountain": dict(base="grey2", spk=[(0.12, "grey1"), (0.06, "grey3"), (0.03, "green2")],
                     liquid=("blue0", "outline", "blue1", "blue2"), shore=("grey1", "blue1")),
    "coast":    dict(base="brown5", spk=[(0.08, "brown4"), (0.05, "white"), (0.02, "gold3")],
                     liquid=("blue1", "blue0", "blue2", "white"), shore=("brown4", "white")),
    "badlands": dict(base="red3", spk=[(0.12, "red2"), (0.05, "brown3"), (0.02, "brown4")],
                     liquid=("brown2", "brown1", "brown3", "brown4"), shore=("red1", "brown3")),
    "autumn":   dict(base="green4", spk=[(0.10, "green3"), (0.05, "gold1"), (0.04, "red3")],
                     liquid=("blue1", "blue0", "blue2", "white"), shore=("brown2", "blue2")),
    "heath":    dict(base="green2", spk=[(0.12, "purple"), (0.06, "green1"), (0.03, "brown2")],
                     liquid=("blue0", "purple", "blue1", "blue2"), shore=("brown1", "green1")),
    "saltflat": dict(base="grey4", spk=[(0.08, "white"), (0.05, "grey3")],
                     liquid=("blue2", "blue1", "white", "white"), shore=("grey3", "white")),
}


def _ground(biome: str, seed: int) -> Canvas:
    b = BIOMES[biome]
    rnd = random.Random(seed)
    cv = Canvas(16, 16)
    cv.rect(0, 0, 15, 15, b["base"])
    for y in range(16):
        for x in range(16):
            r = rnd.random()
            acc = 0.0
            for chance, col in b["spk"]:
                acc += chance
                if r < acc:
                    cv.px(x, y, col)
                    break
    return cv


def _put(cv: Canvas, pts, c, wrap=True):
    for (x, y) in pts:
        cv.px(x, y, c, wrap)


# Small hand-placed details per biome and ground variant (2, 3, 4, 5).
def _ground_detail(biome: str, v: int, cv: Canvas):
    if biome in ("forest", "autumn"):
        leaf = "brown2" if biome == "forest" else "red2"
        leaf2 = "brown3" if biome == "forest" else "gold2"
        if v == 2:
            _put(cv, [(3, 4), (4, 4), (10, 11), (11, 12), (12, 11)], leaf)
            _put(cv, [(4, 5), (11, 11)], leaf2)
        elif v == 3:
            _put(cv, [(7, 7), (8, 7), (7, 8)], "green1" if biome == "forest" else "green3")
            _put(cv, [(8, 8)], "green4" if biome == "forest" else "gold1")
        elif v == 4:
            _put(cv, [(2, 9), (3, 9), (12, 3), (13, 4)], leaf2)
        elif v == 5:
            cv.rect(5, 6, 10, 9, "brown2")
            _put(cv, [(6, 6), (9, 8), (7, 9)], "brown3")
            cv.hline(5, 10, 10, "green1" if biome == "forest" else "green3")
    elif biome == "tundra":
        if v == 2:
            _put(cv, [(4, 5), (5, 4), (11, 10), (12, 11)], "blue2")
        elif v == 3:
            cv.rect(9, 6, 11, 7, "grey3")
            _put(cv, [(9, 6), (10, 6)], "white")
            cv.hline(9, 11, 8, "grey4")
        elif v == 4:
            _put(cv, [(3, 11), (4, 10), (5, 11), (12, 4), (13, 3)], "green1")
        elif v == 5:
            for (x0, x1, y) in ((5, 10, 6), (4, 11, 7), (5, 10, 8)):
                cv.hline(x0, x1, y, "blue2")
            _put(cv, [(6, 7), (9, 7)], "white")
    elif biome in ("desert", "coast"):
        dark = "brown4"
        if v == 2:
            for x in range(2, 14):
                cv.px(x, 5 + (x // 3) % 2, dark)
        elif v == 3:
            _put(cv, [(4, 10), (5, 10), (11, 4)], "brown3")
            _put(cv, [(4, 9)], "brown5")
        elif v == 4:
            if biome == "coast":
                _put(cv, [(6, 8), (7, 8), (7, 7)], "white")
                _put(cv, [(8, 8)], "red3")
            else:
                for x in range(3, 13):
                    cv.px(x, 11 - (x // 4) % 2, dark)
        elif v == 5:
            for (x0, x1, y) in ((5, 10, 6), (4, 11, 7), (5, 10, 8)):
                cv.hline(x0, x1, y, "gold3" if biome == "desert" else "brown4")
    elif biome == "swamp":
        if v == 2:
            for (x0, x1, y) in ((4, 8, 6), (3, 9, 7), (4, 8, 8)):
                cv.hline(x0, x1, y, "green0")
            _put(cv, [(5, 7)], "brown0")
        elif v == 3:
            _put(cv, [(10, 4), (10, 5), (11, 3), (11, 4), (12, 5)], "green3")
        elif v == 4:
            _put(cv, [(3, 11), (4, 11), (12, 9)], "brown1")
        elif v == 5:
            cv.rect(5, 5, 10, 9, "brown1")
            _put(cv, [(6, 6), (8, 8)], "brown0")
            _put(cv, [(9, 6)], "purple")
    elif biome == "volcanic":
        if v == 2:
            _put(cv, [(3, 7), (4, 8), (5, 8), (6, 9), (7, 9)], "red1")
            _put(cv, [(5, 8)], "red2")
        elif v == 3:
            cv.rect(9, 5, 11, 6, "grey1")
            _put(cv, [(9, 5)], "grey2")
        elif v == 4:
            _put(cv, [(11, 11), (12, 10), (12, 12), (4, 3)], "grey1")
        elif v == 5:
            for (x0, x1, y) in ((6, 9, 6), (5, 10, 7), (6, 9, 8)):
                cv.hline(x0, x1, y, "red1")
            _put(cv, [(7, 7), (8, 7)], "gold2")
    elif biome == "mountain":
        if v == 2:
            cv.rect(4, 4, 6, 5, "grey3")
            cv.hline(4, 6, 6, "grey1")
        elif v == 3:
            _put(cv, [(10, 9), (11, 9), (10, 10), (11, 10), (12, 10)], "green2")
            _put(cv, [(11, 9)], "green3")
        elif v == 4:
            _put(cv, [(3, 12), (4, 11), (5, 12)], "grey1")
            _put(cv, [(12, 4)], "purple")
        elif v == 5:
            for x in range(3, 13):
                cv.px(x, 7 + (x % 3 == 0), "grey1")
    elif biome == "badlands":
        if v == 2:
            for x in range(2, 14):
                cv.px(x, 6, "red2")
        elif v == 3:
            cv.rect(9, 9, 11, 10, "brown3")
            _put(cv, [(9, 9)], "brown4")
        elif v == 4:
            _put(cv, [(4, 4), (5, 3), (5, 5), (6, 4)], "brown2")
        elif v == 5:
            for (x0, x1, y) in ((4, 11, 6), (3, 12, 7), (4, 11, 8)):
                cv.hline(x0, x1, y, "red2")
            cv.hline(5, 10, 7, "red1")
    elif biome == "heath":
        if v == 2:
            _put(cv, [(3, 5), (4, 4), (5, 5), (4, 5), (11, 11), (12, 10), (12, 11)], "purple")
        elif v == 3:
            _put(cv, [(9, 4), (10, 4), (10, 3)], "gold2")
            _put(cv, [(9, 5), (10, 5)], "green1")
        elif v == 4:
            cv.rect(6, 9, 7, 10, "grey2")
            _put(cv, [(6, 9)], "grey3")
        elif v == 5:
            cv.rect(5, 6, 10, 9, "brown2")
            _put(cv, [(6, 7), (9, 8)], "brown1")
    elif biome == "saltflat":
        if v in (2, 4):
            # cracked salt crust: a few joined lines
            pts = [(2, 5), (3, 5), (4, 6), (5, 6), (6, 6), (7, 5), (6, 7), (6, 8), (11, 10), (12, 10), (12, 11), (13, 12)]
            if v == 4:
                pts = [(x, (y + 6) % 16) for (x, y) in pts]
            _put(cv, pts, "grey3")
        elif v == 3:
            _put(cv, [(9, 9), (10, 8), (10, 9)], "white")
        elif v == 5:
            for (x0, x1, y) in ((5, 10, 6), (4, 11, 7), (5, 10, 8)):
                cv.hline(x0, x1, y, "grey3")
            cv.hline(6, 9, 7, "white")


# The played maps' biomes get the richer ground (soft clumps + strokes); the
# others keep the speckle ground above.
RICH_GROUND = ("tundra", "volcanic")


def _ripple(cv: Canvas, x: int, y: int, n: int, shade="grey4", crest="white"):
    """A wind ripple in snow: a shallow arc of shadow, its ends one pixel lower,
    with a lit crest above the middle. Wraps across tile edges."""
    for i in range(n):
        end = i == 0 or i == n - 1
        cv.px(x + i, y + (1 if end else 0), shade, True)
        if not end:
            cv.px(x + i, y - 1, crest, True)


def _crack(cv: Canvas, rnd: random.Random, x: int, y: int, n: int, dark="outline", lip="grey1"):
    """A crack in rock: a wandering dark line; light from the top-left catches
    its far (lower) lip now and then."""
    dx = rnd.choice((1, -1))
    for _ in range(n):
        cv.px(x, y, dark, True)
        if rnd.random() < 0.45:
            cv.px(x, y + 1, lip, True)
        r = rnd.random()
        if r < 0.55:
            x += dx
        elif r < 0.8:
            y += 1
        else:
            x += dx
            y += 1


def _rich_ground(biome: str, v: int) -> Canvas:
    seed = 1000 + v * 37 + len(biome)
    rnd = random.Random(seed + 1)
    cv = Canvas(16, 16)
    if biome == "tundra":
        # snow: soft grey hollows, wind ripples, now and then a cold blue shadow
        # tiles 1-4 are each a quarter of the land, so their marks stay small;
        # the bold ones are for the rare tile 5 and the decor overlays
        _mottle(cv, seed, ("grey3", "grey4", "white"), (0.02, 0.17, 0.81), weights=(0.1, 0.4, 0.5))
        for _ in range(2):
            _ripple(cv, rnd.randrange(16), rnd.randrange(16), rnd.randint(4, 6))
        _flecks(cv, rnd, 1, "blue2", on="grey4")
        if v == 2:      # a glint of ice
            _put(cv, [(5, 9), (6, 9)], "blue2")
            _put(cv, [(5, 8)], "white")
            _put(cv, [(6, 10)], "grey4")
        elif v == 3:    # a pebble poking out, snow on its top
            _put(cv, [(10, 6)], "white")
            _put(cv, [(10, 7)], "grey2")
            _put(cv, [(11, 7)], "grey1")
            _put(cv, [(11, 8)], "grey4")
        elif v == 4:    # dry grass stalks through the snow
            for (x, y) in ((3, 10), (5, 10), (12, 4)):
                cv.px(x, y, "brown2")
                cv.px(x, y + 1, "green1")
                cv.px(x + 1, y + 2, "grey4")
        elif v == 5:    # a frozen pond (rare tile)
            for (x0, x1, y) in ((6, 9, 5), (4, 11, 6), (4, 11, 7), (5, 10, 8)):
                cv.hline(x0, x1, y, "blue2")
            _put(cv, [(6, 6), (7, 6), (5, 7), (9, 7)], "white")
            _put(cv, [(10, 8), (11, 7)], "blue1")
            cv.hline(5, 10, 9, "grey3")
    else:
        # volcanic basalt: dark and lighter patches, cracks with a lit lip,
        # a little pale ash
        _mottle(cv, seed, ("shadow", "grey0", "grey1"), (0.18, 0.67, 0.15), weights=(0.1, 0.4, 0.5))
        _crack(cv, rnd, rnd.randrange(16), rnd.randrange(16), rnd.randint(5, 7))
        _flecks(cv, rnd, 2, "grey2", on="grey1")
        if v == 2:      # a crack with one ember deep inside
            path = [(4, 7), (5, 7), (6, 8), (7, 8), (8, 9)]
            for (x, y) in path:
                cv.px(x, y, "outline")
            _put(cv, [(6, 8)], "red1")
            _put(cv, [(7, 9)], "grey1")
        elif v == 3:    # a loose basalt chunk
            cv.hline(10, 11, 6, "grey1")
            _put(cv, [(10, 6)], "grey2")
            cv.hline(10, 12, 7, "outline")
        elif v == 4:    # a thin ash drift
            cv.hline(3, 6, 11, "grey1")
            cv.hline(4, 7, 12, "grey1")
            _put(cv, [(4, 11)], "grey2")
        elif v == 5:    # a small lava vent (rare tile)
            for (x0, x1, y) in ((6, 9, 5), (5, 10, 6), (5, 10, 7), (6, 9, 8)):
                cv.hline(x0, x1, y, "outline")
            cv.hline(7, 8, 6, "red2")
            cv.hline(6, 9, 7, "red1")
            _put(cv, [(7, 6)], "gold2")
            _put(cv, [(8, 7)], "red3")
            cv.hline(6, 9, 9, "shadow")
    return cv


def make_biome_ground(biome: str):
    files = []
    for v in range(1, 6):
        if biome in RICH_GROUND:
            cv = _rich_ground(biome, v)
        else:
            cv = _ground(biome, 1000 + v * 37 + len(biome))
            if v > 1:
                _ground_detail(biome, v, cv)
        files.append(cv.save(f"terrain/{biome}/ground_{v}.png"))
    return files


def make_biome_liquid(biome: str):
    base, dark, light, glint = BIOMES[biome]["liquid"]
    files = []
    for frame in (0, 1):
        cv = Canvas(16, 16)
        cv.rect(0, 0, 15, 15, base)
        rnd = random.Random(500 + len(biome))
        for _ in range(12):
            cv.px(rnd.randrange(16), rnd.randrange(16), dark, True)
        if biome == "tundra":
            # ice: still cracks, the glint moves
            _put(cv, [(2, 4), (3, 5), (4, 5), (5, 6), (9, 10), (10, 10), (11, 11), (12, 12), (6, 13)], "white")
            _put(cv, [(3, 4), (10, 11)], "grey3")
            cv.px((11 + frame * 3) % 16, 3, glint)
        elif biome == "volcanic":
            # lava: bright crust lines that drift, a bubble that pops
            for (x, y) in ((2, 3), (9, 6), (4, 11), (12, 13)):
                x += frame
                _put(cv, [(x, y), (x + 1, y), (x + 2, y + 1)], light)
                cv.px(x - 1, y + 1, dark, True)
            cv.px(7, 9, glint if frame == 0 else light)
            cv.px(13, 4, light if frame == 0 else glint)
        else:
            for (x, y) in ((2, 3), (9, 6), (4, 11), (12, 13)):
                x += frame
                _put(cv, [(x, y), (x + 1, y), (x + 2, y + 1)], light)
                cv.px(x - 1, y + 1, dark, True)
            cv.px((13 + frame * 2) % 16, 2, glint)
        files.append(cv.save(f"terrain/{biome}/liquid_{frame}.png"))
    return files


def make_biome_shores(biome: str):
    bank, inner_c = BIOMES[biome]["shore"]
    ground = BIOMES[biome]["base"]
    spk = BIOMES[biome]["spk"][0][1]
    files = []
    for mask in range(16):
        cv = Canvas(16, 16)
        sides = {N: [(x, 0) for x in range(16)], S: [(x, 15) for x in range(16)],
                 W: [(0, y) for y in range(16)], E: [(15, y) for y in range(16)]}
        inner = {N: [(x, 1) for x in range(1, 15)], S: [(x, 14) for x in range(1, 15)],
                 W: [(1, y) for y in range(1, 15)], E: [(14, y) for y in range(1, 15)]}
        for bit in (N, E, S, W):
            if not mask & bit:
                _put(cv, sides[bit], bank, False)
                _put(cv, inner[bit], inner_c, False)
        for (bx, by, cx, cy) in ((N, W, 0, 0), (N, E, 15, 0), (S, W, 0, 15), (S, E, 15, 15)):
            if not mask & bx and not mask & by:
                dx = 1 if cx == 0 else -1
                dy = 1 if cy == 0 else -1
                cv.px(cx, cy, ground)
                cv.px(cx + dx, cy, spk)
                cv.px(cx, cy + dy, spk)
                cv.px(cx + dx, cy + dy, bank)
        files.append(cv.save(f"terrain/{biome}/shore_{mask}.png"))
    return files


def _blob(cv: Canvas, cx, cy, rx, ry, c):
    for y in range(16):
        for x in range(16):
            if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0:
                cv.px(x, y, c)


def _obstacle(biome: str, v: int) -> Canvas:
    """A 16x16 tile of impassable obstacle that tiles side by side (fills the
    whole tile, so a block of them reads as one cliff / thicket / dune)."""
    cv = _ground(biome, 2000 + v)
    rnd = random.Random(3000 + v * 7 + len(biome))
    if biome in ("forest", "autumn", "swamp"):
        # tree canopy clumps filling the tile
        dark, mid, light = {"forest": ("green0", "green1", "green3"),
                            "autumn": ("red1", "red2", "gold2"),
                            "swamp": ("brown0", "green0", "green2")}[biome]
        cv.rect(0, 0, 15, 15, dark)
        for (cx, cy) in ((4, 4), (12, 3), (8, 9), (3, 12), (13, 12)) if v == 1 else ((3, 3), (11, 5), (6, 11), (13, 13), (0, 8)):
            _blob(cv, cx, cy, 4.2, 3.6, mid)
            _blob(cv, cx - 1, cy - 1, 2.2, 1.8, light)
            cv.px(cx + 1, cy + 2, dark)
        if biome == "swamp":
            for _ in range(4):
                cv.px(rnd.randrange(16), rnd.randrange(16), "purple")
    elif biome in ("desert", "coast", "saltflat"):
        # dunes / salt banks / sea rocks: rounded humps
        hi, mid, lo = {"desert": ("brown5", "brown4", "brown3"),
                       "coast": ("grey3", "grey2", "grey1"),
                       "saltflat": ("white", "grey4", "grey3")}[biome]
        cv.rect(0, 0, 15, 15, mid)
        for y in range(16):
            for x in range(16):
                wave = (x + y * 2 + v * 5) % 9
                if wave == 0:
                    cv.px(x, y, lo)
                elif wave == 1:
                    cv.px(x, y, hi)
        if biome == "coast":
            for x in range(16):
                if (x + v) % 5 == 0:
                    cv.px(x, 15, "blue0")
    elif biome == "tundra":
        cv.rect(0, 0, 15, 15, "grey4")
        for y in range(16):
            for x in range(16):
                if (x * 3 + y + v * 4) % 11 == 0:
                    cv.px(x, y, "blue2")
                elif (x + y * 5 + v) % 13 == 0:
                    cv.px(x, y, "white")
        cv.hline(0, 15, 15, "grey3")
    else:
        # rock: volcanic basalt, mountain cliff, badlands mesa, heath stone
        hi, mid, lo, dk = {"volcanic": ("grey1", "grey0", "shadow", "outline"),
                           "mountain": ("grey4", "grey3", "grey2", "grey1"),
                           "badlands": ("red3", "red2", "red1", "red0"),
                           "heath": ("grey3", "grey2", "grey1", "grey0")}[biome]
        cv.rect(0, 0, 15, 15, mid)
        # layered strata / blocks
        for y in range(16):
            if (y + v * 2) % 5 == 0:
                cv.hline(0, 15, y, lo)
            elif (y + v * 2) % 5 == 1:
                cv.hline(0, 15, y, hi)
        for _ in range(6):
            x, y = rnd.randrange(16), rnd.randrange(16)
            cv.px(x, y, dk)
            cv.px(x + 1, y, lo)
        if biome == "volcanic":
            for _ in range(2):
                cv.px(rnd.randrange(16), rnd.randrange(16), "red2")
    return cv


def _cell_map(seed: int, n: int) -> list:
    """Tileable cells on 16 x 16 (nearest of `n` random points, distances
    wrapped): id[y][x] says which cell a pixel is in."""
    rnd = random.Random(seed)
    pts = [(rnd.uniform(0, 16), rnd.uniform(0, 16)) for _ in range(n)]
    ids = [[0] * 16 for _ in range(16)]
    for y in range(16):
        for x in range(16):
            best = None
            for i, (px, py) in enumerate(pts):
                dx = abs(x + 0.5 - px)
                dy = abs(y + 0.5 - py)
                d = min(dx, 16 - dx) ** 2 + min(dy, 16 - dy) ** 2
                if best is None or d < best[0]:
                    best = (d, i)
            ids[y][x] = best[1]
    return ids


def _bevel_cells(cv: Canvas, ids: list, border, light, body, dark, alt=None):
    """Draw cells as raised blocks lit from the top-left: a border line, a lit
    inner edge on the top and left, a shaded one on the bottom and right.
    `alt` (optional) is a second body colour for every other cell."""
    def at(x, y):
        return ids[y % 16][x % 16]
    for y in range(16):
        for x in range(16):
            i = at(x, y)
            if at(x + 1, y) != i or at(x, y + 1) != i:
                c = border
            elif at(x - 1, y) != i or at(x, y - 1) != i:
                c = light
            elif at(x + 2, y) != i or at(x, y + 2) != i:
                c = dark
            else:
                c = alt if (alt and i % 2) else body
            cv.px(x, y, c)


def _rich_obstacle(biome: str, v: int) -> Canvas:
    """Cliff tiles for the played maps. rock_1 and rock_2 share one cell layout
    (so any mix of them joins without a seam) and differ only inside."""
    cv = Canvas(16, 16)
    ids = _cell_map(4000 + len(biome), 5)
    if biome == "volcanic":
        # columnar basalt seen from above
        _bevel_cells(cv, ids, "outline", "grey2", "grey1", "shadow", alt="grey0")
        if v == 2:      # heat glowing up one joint, and a fleck of ash
            for (x, y) in ((6, 6), (7, 7), (8, 7), (9, 8)):
                if cv.get(x, y) == C["outline"]:
                    cv.px(x, y, "red1")
            cv.px(7, 7, "red2")
            cv.px(11, 4, "grey2")
        else:
            cv.px(5, 10, "grey2")
    else:
        # frost-covered rock: grey blocks, snow on their lit tops, ice in joints
        _bevel_cells(cv, ids, "grey1", "white", "grey3", "grey2", alt="grey4")
        if v == 2:
            for (x, y) in ((4, 9), (5, 9), (10, 3)):
                if cv.get(x, y) == C["grey1"]:
                    cv.px(x, y, "blue2")
            cv.px(9, 11, "white")
        else:
            cv.px(6, 4, "blue2")
    return cv


def make_biome_rocks(biome: str):
    if biome in RICH_GROUND:
        return [_rich_obstacle(biome, v).save(f"terrain/{biome}/rock_{v}.png") for v in (1, 2)]
    return [_obstacle(biome, v).save(f"terrain/{biome}/rock_{v}.png") for v in (1, 2)]


DECOR = {
    # three 16x16 transparent decorations per biome: rows + key
    "forest":   [(["..r..", ".rwr.", "rrrrr", "..b.."], {"r": "red2", "w": "white", "b": "brown4"}),
                 (["g...g", ".g.g.", "..g..", ".ggg."], {"g": "green3"}),
                 (["bbbbbb", "Bbbbbb"], {"b": "brown3", "B": "brown1"})],
    "tundra":   [(["..g..", ".g.g.", "g.g.g"], {"g": "green1"}),
                 ([".ww.", "wggw", "gggg"], {"w": "white", "g": "grey3"}),
                 (["b.b", ".b.", "b.b"], {"b": "brown1"})],
    "desert":   [((".g.", ".gg", "gg.", ".g.", ".g."), {"g": "green3"}),
                 (["w.w", "www", ".w."], {"w": "grey4"}),
                 (["bb.", ".bb"], {"b": "brown3"})],
    "swamp":    [(["g.g.g", "g.g.g", ".ggg."], {"g": "green3"}),
                 ([".p.", "pwp", ".b."], {"p": "purple", "w": "white", "b": "brown2"}),
                 ([".gg.", "gggg", ".gg."], {"g": "green4"})],
    "volcanic": [(["r..", ".rr", "..r"], {"r": "red2"}),
                 ([".g.", "ggg"], {"g": "grey1"}),
                 (["b.b", ".b.", ".b."], {"b": "outline"})],
    "mountain": [([".p.", "pgp", ".g."], {"p": "purple", "g": "green3"}),
                 ([".gg", "ggg"], {"g": "grey3"}),
                 (["gg.", "ggg"], {"g": "green2"})],
    "coast":    [(["w.w", ".w."], {"w": "white"}),
                 (["bbbb.", ".bbbb"], {"b": "brown3"}),
                 (["g.g", "ggg"], {"g": "green1"})],
    "badlands": [(["b.b.b", ".bbb.", "..b.."], {"b": "brown2"}),
                 ([".g.", "ggg"], {"g": "brown3"}),
                 (["w.w", "www"], {"w": "grey4"})],
    "autumn":   [((".rg", "grr", ".g."), {"r": "red3", "g": "gold2"}),
                 ((".gg.", "goog", ".gg."), {"g": "green3", "o": "gold1"}),
                 (["..r..", ".rwr.", "..b.."], {"r": "red2", "w": "white", "b": "brown4"})],
    "heath":    [(["p.p.p", ".ppp.", "..g.."], {"p": "purple", "g": "green1"}),
                 ((".y.", "yyy", ".g."), {"y": "gold2", "g": "green1"}),
                 ([".g.", "ggg"], {"g": "grey2"})],
    "saltflat": [((".w.", "www"), {"w": "white"}),
                 (["g..g", ".gg."], {"g": "grey3"}),
                 (["w.w", ".w."], {"w": "grey3"})],
}


def make_biome_decor(biome: str):
    files = []
    for i, (rows, key) in enumerate(DECOR[biome], start=1):
        cv = Canvas(16, 16)
        h = len(rows)
        w = len(rows[0])
        ox = 8 - w // 2 + (i - 2) * 2
        oy = 9 - h // 2
        rows_to(cv, list(rows), {**key, ".": None}, ox, oy)
        files.append(cv.save(f"terrain/{biome}/decor_{i}.png"))
    return files


def make_biomes():
    files = []
    for b in BIOMES:
        files += make_biome_ground(b)
        files += make_biome_liquid(b)
        files += make_biome_shores(b)
        files += make_biome_rocks(b)
        files += make_biome_decor(b)
    return files

# --------------------------------------------------------------------------
# Map objects (raids + biomes chat): objects/<type>_0.png (whole),
# objects/<type>_1.png (cracked, under half HP), objects/<type>_w.png (hit
# flash). 16x16, transparent, drawn on top of the ground of any biome.
# --------------------------------------------------------------------------
def _obj_rock(cracked: bool) -> Canvas:
    cv = Canvas(16, 16)
    _blob(cv, 7.5, 9.0, 6.0, 4.6, "grey2")
    _blob(cv, 6.5, 7.8, 4.2, 3.0, "grey3")
    _blob(cv, 5.5, 6.8, 1.8, 1.2, "grey4")
    for (x, y) in ((11, 11), (12, 10), (10, 12), (3, 11), (4, 12)):
        cv.px(x, y, "grey1")
    if cracked:
        for (x, y) in ((7, 5), (7, 6), (8, 7), (8, 8), (7, 9), (9, 9), (10, 10), (6, 10), (5, 11)):
            cv.px(x, y, "outline")
    cv.outline()
    return cv


def _obj_crate(cracked: bool) -> Canvas:
    cv = Canvas(16, 16)
    cv.rect(2, 3, 13, 14, "brown3")
    for y in (6, 10):
        cv.hline(3, 12, y, "brown2")
    cv.rect(2, 3, 13, 3, "brown4")
    cv.vline(2, 3, 14, "brown2")
    cv.vline(13, 3, 14, "brown1")
    cv.hline(2, 13, 14, "brown1")
    for i in range(10):   # diagonal brace
        cv.px(3 + i, 13 - i, "brown1")
        cv.px(4 + i, 13 - i, "brown2")
    if cracked:
        for (x, y) in ((6, 4), (7, 5), (7, 6), (6, 7), (10, 9), (11, 10), (10, 11), (11, 12)):
            cv.px(x, y, "outline")
        cv.px(12, 3, CLEAR)
        cv.px(13, 4, CLEAR)
    cv.outline()
    return cv


def _obj_barrel(cracked: bool) -> Canvas:
    cv = Canvas(16, 16)
    for y in range(3, 15):
        bulge = 1 if 5 <= y <= 12 else 0
        cv.hline(4 - bulge, 11 + bulge, y, "brown2")
        cv.px(5 - bulge, y, "brown3")
        cv.px(6 - bulge, y, "brown4")
        cv.px(10 + bulge, y, "brown1")
    cv.rect(5, 2, 10, 3, "brown3")
    cv.hline(6, 9, 2, "brown4")
    for y in (5, 11):
        cv.hline(3, 12, y, "grey1")
        cv.px(4, y, "grey3")
    if cracked:
        for (x, y) in ((8, 4), (8, 5), (7, 6), (8, 7), (9, 8), (8, 9), (6, 12), (5, 13)):
            cv.px(x, y, "outline")
    cv.outline()
    return cv


def _obj_door(cracked: bool) -> Canvas:
    cv = Canvas(16, 16)
    cv.rect(0, 0, 15, 15, "grey1")          # stone frame filling the gap
    cv.rect(0, 0, 15, 1, "grey2")
    cv.rect(2, 2, 13, 15, "brown2")
    for x in (5, 8, 11):
        cv.vline(x, 2, 15, "brown1")
    cv.vline(3, 2, 15, "brown3")
    for y in (5, 11):
        cv.hline(2, 13, y, "grey2")
        cv.px(3, y, "grey4")
    cv.px(11, 8, "gold2")
    cv.px(11, 9, "gold0")
    if cracked:
        for (x, y) in ((6, 3), (7, 4), (7, 5), (6, 6), (7, 7), (9, 9), (10, 10), (9, 12), (10, 13)):
            cv.px(x, y, "outline")
    return cv


OBJECTS = {"rock": _obj_rock, "crate": _obj_crate, "barrel": _obj_barrel, "door": _obj_door}


def make_objects():
    files = []
    for name, fn in OBJECTS.items():
        whole = fn(False)
        files.append(whole.save(f"objects/{name}_0.png"))
        files.append(fn(True).save(f"objects/{name}_1.png"))
        files.append(flash_of(16, 16, whole.get).save(f"objects/{name}_w.png"))
    return files


# --------------------------------------------------------------------------
# Trees (trees.gd): grown tree, young tree, sapling + hit-flash copies
# --------------------------------------------------------------------------
def make_trees():
    """objects/tree_standing.png (grown), tree_young.png, tree_sapling.png
    (16 x 16) + white hit-flash copies, drawn here because scripts/trees.gd
    used to paint hard-coded off-palette rects. A chunky round-canopy tree and
    its two younger stages, each inset from the tile edge so the outline and
    shadow stay inside. The old stump art stays for older saves' look and for
    nothing in the code (a felled tree now vanishes), so it is still drawn."""
    files = []
    # --- standing: round canopy over a short trunk ---------------------------
    cv = Canvas(16, 16)
    cx, cy, rx, ry = 7.5, 6.0, 6.4, 5.2
    for y in range(0, 16):
        for x in range(0, 16):
            u, v = (x - cx) / rx, (y - cy) / ry
            d = u * u + v * v
            if d > 1.0:
                continue
            light = (u + v) * 0.5 + d * 0.4      # light from the top-left
            c = "green4" if light < -0.45 else "green3" if light < -0.05 else \
                "green2" if light < 0.45 else "green1"
            if d > 0.78:
                c = "green1"                     # darker rim separates it from grass
            cv.px(x, y, c)
    # a few leaf clusters that still read at 3x
    for (lx, ly) in ((3, 4), (4, 3), (8, 3), (9, 4), (5, 7)):
        cv.px(lx, ly, "green5")
    for (lx, ly) in ((4, 4), (9, 3), (6, 6)):
        cv.px(lx, ly, "green4")
    # trunk below the canopy, with roots
    cv.rect(7, 10, 8, 13, "brown2")
    cv.vline(7, 10, 13, "brown3")
    cv.vline(8, 10, 13, "brown1")
    cv.px(6, 13, "brown2")
    cv.px(9, 13, "brown1")
    finish(cv)
    files.append(cv.save("objects/tree_standing.png"))
    files.append(flash_of(16, 16, cv.get).save("objects/tree_standing_w.png"))
    # --- young: the same tree at roughly half the canopy, a shorter trunk -----
    yg = Canvas(16, 16)
    cx, cy, rx, ry = 7.5, 8.0, 4.4, 3.6
    for y in range(0, 16):
        for x in range(0, 16):
            u, v = (x - cx) / rx, (y - cy) / ry
            d = u * u + v * v
            if d > 1.0:
                continue
            light = (u + v) * 0.5 + d * 0.4
            c = "green4" if light < -0.45 else "green3" if light < -0.05 else \
                "green2" if light < 0.45 else "green1"
            if d > 0.78:
                c = "green1"
            yg.px(x, y, c)
    for (lx, ly) in ((6, 6), (8, 6), (7, 8)):
        yg.px(lx, ly, "green5")
    yg.rect(7, 11, 8, 13, "brown2")
    yg.vline(7, 11, 13, "brown3")
    yg.vline(8, 11, 13, "brown1")
    yg.px(6, 13, "brown2")
    yg.px(9, 13, "brown1")
    finish(yg)
    files.append(yg.save("objects/tree_young.png"))
    files.append(flash_of(16, 16, yg.get).save("objects/tree_young_w.png"))
    # --- sapling: a two-leaf sprout on a thin stem ---------------------------
    sp = Canvas(16, 16)
    sp.rect(7, 10, 8, 13, "brown2")              # stem
    sp.vline(7, 10, 13, "brown3")
    sp.px(7, 9, "green3")                        # two small leaves
    sp.rect(5, 8, 7, 9, "green3")
    sp.px(5, 8, "green2")
    sp.px(6, 8, "green4")
    sp.rect(8, 7, 10, 8, "green3")
    sp.px(9, 7, "green4")
    sp.px(10, 8, "green2")
    sp.px(8, 9, "green5")
    finish(sp)
    files.append(sp.save("objects/tree_sapling.png"))
    files.append(flash_of(16, 16, sp.get).save("objects/tree_sapling_w.png"))
    # --- stump: a sawn trunk whose pale end-grain reads as a cut tree --------
    st = Canvas(16, 16)
    # bark body (a short, slightly tapering trunk)
    st.rect(4, 11, 11, 13, "brown2")
    st.vline(4, 11, 13, "brown3")
    st.vline(11, 11, 13, "brown1")
    for bx in (6, 9):                            # bark grooves
        st.vline(bx, 11, 13, "brown1")
    st.px(7, 12, "brown3")
    st.px(3, 13, "brown1")                       # root flares
    st.px(12, 13, "brown1")
    # oval sawn face, lighter than the bark, with rings
    for y in range(7, 13):
        for x in range(3, 13):
            u, v = (x - 7.5) / 4.3, (y - 9.6) / 2.2
            d = u * u + v * v
            if d > 1.0:
                continue
            light = (u + v) * 0.5 + d * 0.5
            st.px(x, y, "brown5" if light < -0.35 else "brown4" if light < 0.35 else "brown3")
    st.px(7, 9, "brown2")                        # pith
    st.px(8, 9, "brown3")
    st.px(6, 8, "brown2")
    finish(st)
    files.append(st.save("objects/tree_stump.png"))
    files.append(flash_of(16, 16, st.get).save("objects/tree_stump_w.png"))
    return files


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
    finish(cv)
    files = [cv.save("buildings/monument.png")]
    files.append(flash_of(48, 48, cv.get).save("buildings/monument_w.png"))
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
# Palette files + checks
# --------------------------------------------------------------------------
def write_palette():
    PAL_DIR.mkdir(parents=True, exist_ok=True)
    lines = ["GIMP Palette", "Name: Corner Kingdoms", "Columns: 8",
             "# 32 colours shared by every Corner Kingdoms sprite."]
    for name, h in PALETTE:
        r, g, b = (int(h[i:i + 2], 16) for i in (0, 2, 4))
        lines.append(f"{r:3d} {g:3d} {b:3d}\t{name}")
    (PAL_DIR / "corner_kingdoms.gpl").write_text("\n".join(lines) + "\n", encoding="utf-8")
    sw = Image.new("RGBA", (8, 4))
    for i, (name, _h) in enumerate(PALETTE):
        sw.putpixel((i % 8, i // 8), C[name])
    sw.save(PAL_DIR / "corner_kingdoms.png")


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


def check_palette(paths) -> bool:
    allowed = set(C.values())
    ok = True
    for p in paths:
        im = Image.open(p).convert("RGBA")
        data = [im.getpixel((x, y)) for y in range(im.height) for x in range(im.width)]
        bad = {c for c in data if c[3] != 0 and c not in allowed}
        partial = {c for c in data if 0 < c[3] < 255}
        used = {c for c in data if c[3]}
        status = "ok" if not bad and not partial else f"BAD {len(bad)} off-palette, {len(partial)} semi-transparent"
        if bad or partial:
            ok = False
        print(f"  {p.relative_to(ROOT).as_posix():40s} {im.width}x{im.height}  {len(used):2d} colours  {status}")
    return ok


# --------------------------------------------------------------------------
# Building sites built in chunks (2026-12-14). grid_view.gd draws a site from
# the ground up: the foundation (site_<id>_base.png, else a dirt pad), a faint
# outline of the finished building, this scaffold in every 8 x 8 block not yet
# laid, and the laid blocks. Planks sit on the 8 px block lines, so each block
# still to come shows one level of the scaffold.
# --------------------------------------------------------------------------
def _pole(cv: Canvas, x, y0, y1):
    """A 2 px timber pole, lit on the left, shaded on the right."""
    cv.vline(x, y0, y1, "brown3")
    cv.vline(x + 1, y0, y1, "brown1")


def _plank(cv: Canvas, x0, x1, y):
    """A 1 px plank (lit) with its shadow under it; y = the shadow row."""
    cv.hline(x0, x1, y - 1, "brown4")
    cv.hline(x0, x1, y, "brown1")


def _brace(cv: Canvas, x0, y0, x1, y1):
    n = max(abs(x1 - x0), abs(y1 - y0))
    for i in range(n + 1):
        cv.px(round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n), "brown2")


def _ladder(cv: Canvas, x, y0, y1):
    cv.vline(x, y0, y1, "brown3")
    cv.vline(x + 3, y0, y1, "brown3")
    for y in range(y0 + 1, y1 + 1, 3):
        cv.hline(x + 1, x + 2, y, "brown4")


def _scaffold(w, h, poles, ladder=None, braces=True):
    cv = Canvas(w, h)
    for bx in range(0, w, 8):
        for by in range(0, h, 8):
            if braces and (bx // 8 + by // 8) % 2 == 0:
                _brace(cv, bx + 1, by + 6, bx + 6, by + 1)
    for y in range(7, h, 8):
        _plank(cv, 1, w - 2, y)
    for x in poles:
        _pole(cv, x, 0, h - 1)
    if ladder is not None:
        _ladder(cv, ladder, 2, h - 2)
    return cv   # no outline: it stays light, so the building's outline shows through


def _slab(cv: Canvas, x0, y0, x1, y1, face, lit, dark):
    """A stone slab: face, lit top and left edge, dark bottom and right edge."""
    cv.rect(x0, y0, x1, y1, face)
    cv.hline(x0, x1, y0, lit)
    cv.vline(x0, y0, y1, lit)
    cv.hline(x0, x1, y1, dark)
    cv.vline(x1, y0, y1, dark)


def _dirt(cv: Canvas, seed: int):
    cv.rect(0, 0, cv.w - 1, cv.h - 1, "brown2")
    rnd = random.Random(seed)
    for _ in range(cv.w * cv.h // 12):
        cv.px(rnd.randrange(cv.w), rnd.randrange(cv.h), rnd.choice(["brown1", "brown3"]))


def make_sites():
    files = []
    # The scaffold of each size, for every site without its own.
    files.append(_scaffold(16, 16, [1, 13], braces=False).save("buildings/site_scaffold_1x1.png"))
    files.append(_scaffold(32, 32, [2, 28]).save("buildings/site_scaffold_2x2.png"))
    files.append(_scaffold(48, 48, [2, 22, 44]).save("buildings/site_scaffold_3x3.png"))

    # Market: a plank floor on four corner stones; the scaffold has a ladder.
    cv = Canvas(32, 32)
    _dirt(cv, 301)
    for y in range(6, 30, 3):
        cv.hline(3, 28, y, "brown3")
        cv.hline(3, 28, y + 1, "brown4")
        cv.hline(3, 28, y + 2, "brown1")
    for x, y in ((1, 4), (26, 4), (1, 26), (26, 26)):
        _slab(cv, x, y, x + 4, y + 4, "grey2", "grey3", "grey0")
    cv.outline()
    files.append(cv.save("buildings/site_market_base.png"))
    files.append(_scaffold(32, 32, [2, 15, 28], ladder=8).save("buildings/site_market_scaffold.png"))

    # Barracks: a ring of grey foundation stones round packed earth, stakes at
    # the corners; the scaffold is a heavy braced frame.
    cv = Canvas(32, 32)
    _dirt(cv, 302)
    for x in range(1, 31, 6):
        _slab(cv, x, 3, min(x + 5, 30), 6, "grey1", "grey2", "grey0")
        _slab(cv, x, 26, min(x + 5, 30), 29, "grey1", "grey2", "grey0")
    for y in range(7, 26, 6):
        _slab(cv, 1, y, 4, min(y + 5, 25), "grey1", "grey2", "grey0")
        _slab(cv, 27, y, 30, min(y + 5, 25), "grey1", "grey2", "grey0")
    for x, y in ((6, 9), (24, 9), (6, 22), (24, 22)):
        cv.vline(x, y - 3, y, "brown3")
        cv.px(x, y - 3, "brown4")
    cv.outline()
    files.append(cv.save("buildings/site_barracks_base.png"))
    sc = _scaffold(32, 32, [2, 10, 20, 28])
    for bx in range(0, 32, 8):
        for by in range(0, 32, 8):
            if (bx // 8 + by // 8) % 2 == 1:
                _brace(sc, bx + 1, by + 1, bx + 6, by + 6)
    files.append(sc.save("buildings/site_barracks_scaffold.png"))

    # Monument: two steps of pale marble slabs; the scaffold is three storeys of
    # poles with a ladder and a small crane holding a stone block at the top.
    cv = Canvas(48, 48)
    _dirt(cv, 303)
    for y in range(4, 44, 5):
        for x in range(2 + (y // 5) % 2 * 4, 44, 8):
            _slab(cv, x, y, min(x + 7, 45), y + 4, "grey3", "grey4", "grey1")
    for y in range(12, 36, 5):
        for x in range(10 + (y // 5) % 2 * 4, 36, 8):
            _slab(cv, x, y, min(x + 7, 37), y + 4, "grey4", "white", "grey2")
    cv.outline()
    files.append(cv.save("buildings/site_monument_base.png"))
    sc = _scaffold(48, 48, [2, 16, 30, 44], ladder=7)
    sc.hline(24, 46, 1, "brown3")              # the crane's beam on the top level
    sc.hline(24, 46, 2, "brown1")
    sc.vline(42, 3, 9, "outline")             # its rope
    _slab(sc, 39, 10, 45, 14, "grey3", "grey4", "grey1")   # the stone it lifts
    files.append(sc.save("buildings/site_monument_scaffold.png"))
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
