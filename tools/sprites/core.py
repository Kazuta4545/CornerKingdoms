"""Sprite maker core: palette, Canvas, PNG writer, hash / hand-edit logic and
helpers shared by every tools/sprites module.

Where things live (the whole sprite maker):
    tools/make_sprites.py      entry point: CLI, output order, printed report
    tools/sprites/core.py      this file: PALETTE, Canvas, write_png, finish,
                               finish_unit, rows_to, _halve, _noise16, _mottle,
                               _flecks, _blob, N/E/S/W mask bits, write_palette,
                               check_palette, _HASH_DB, SKIPPED, FORCE
    tools/sprites/ground.py    terrain, grass, water, pond shores, roads, caves,
                               biomes (ground / liquid / shore / rocks / decor)
    tools/sprites/buildings.py farm, house, storehouse, watchtower, woodcutter,
                               quarry, market, manor, keep, barracks, archery
                               range, research, monument, storehouse yard and
                               piles, camp hall
    tools/sprites/walls.py     wall styles, wall arms, wall post, make_walls
    tools/sprites/sites.py     building sites (scaffolds, foundations)
    tools/sprites/units.py     villagers, town units, camp guards, people icons,
                               unit hit flashes, the wolf and its Den
    tools/sprites/trees.py     trees, objects (rock, crate, barrel, door)
    tools/sprites/fx.py        smoke, impacts, arrows, bolts, flashes, carry
                               items, banner, ambience, building loops
    tools/sprites/ui.py        icons, UI chrome, digits, toolbar / tech / village
                               / army / train icons, shop frame, flag, demolish,
                               selection marker, minimap frame, make_rts,
                               make_village
    tools/sprites/dungeon.py   cave dungeon tiles, props, units, boss, icons,
                               make_dungeon
    tools/sprites/ruins.py     the Dusk C-ruins' ruin sprites and night glow,
                               make_ruins

The palette, the PNG encoder and the draw order never changed in the split:
tools/check_sprites_identical.py compares every PNG byte for byte.
"""
from __future__ import annotations

import hashlib
import io
import json
import random
import sys
from pathlib import Path

from PIL import Image


TOOLS = Path(__file__).resolve().parent.parent
ROOT = TOOLS.parent


SPR = ROOT / "assets" / "sprites"


PAL_DIR = ROOT / "assets" / "palette"


HAND_EDITED = TOOLS / "hand_edited.txt"


HASHES = TOOLS / "sprite_hashes.json"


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


def _band(cv: "Canvas", src, depth: int) -> set:
    """The bottom `depth` opaque pixels of every column: the underside band."""
    band = set()
    for x in range(cv.w):
        ys = [y for y in range(cv.h) if src[x, y][3]]
        for y in ys[-depth:]:
            band.add((x, y))
    return band


def _weigh(cv: "Canvas", depth: int = 2, steps: int = 1):
    """Dusk C-gothic heavy silhouettes (buildings, objects): the underside
    band (the lowest `depth` opaque pixels of every column) drops `steps`
    more ramp steps, on top of light()'s own shade, so a building sits heavy
    on the ground."""
    src = cv.img.copy().load()
    for (x, y) in _band(cv, src, depth):
        n = NAME_OF.get(src[x, y])
        if n is None or n == "outline":
            continue
        c = n
        for _ in range(steps):
            c = DARKER.get(c, c)
        cv.px(x, y, c)


def _weigh_unit(cv: "Canvas", depth: int = 3):
    """Dusk C-gothic heavy silhouettes on units: in the underside band every
    pixel that is not one of the sprite's three main colours (the same three
    tools/check_readability.py measures) drops to outline, so the unit sits
    heavier while its readability colours stay exactly as they were."""
    src = cv.img.copy().load()
    counts: dict = {}
    order: dict = {}
    idx = 0
    for y in range(cv.h):
        for x in range(cv.w):
            if not src[x, y][3]:
                continue
            n = NAME_OF.get(src[x, y])
            if n is None or n == "outline":
                continue
            idx += 1
            if n not in counts:
                counts[n] = 0
                order[n] = idx
            counts[n] += 1
    keep = set(sorted(counts, key=lambda k: (-counts[k], order[k]))[:3])
    for (x, y) in _band(cv, src, depth):
        n = NAME_OF.get(src[x, y])
        if n is None or n == "outline" or n in keep:
            continue
        cv.px(x, y, "outline")


def _contact(cv: "Canvas", c: str = "shadow", slop: int = 1):
    """Dusk C-gothic contact shadow: where the sprite still has an empty row
    under its base (a column whose lowest pixel is within `slop` rows of the
    sprite's lowest pixel), a 1 px dark line. Nothing where the art already
    fills the canvas to the last row."""
    src = cv.img.copy().load()
    ymax = -1
    for y in range(cv.h):
        for x in range(cv.w):
            if src[x, y][3]:
                ymax = y
    if ymax < 0:
        return
    for x in range(cv.w):
        y_last = -1
        for y in range(cv.h):
            if src[x, y][3]:
                y_last = y
        if ymax - slop <= y_last < cv.h - 1 and src[x, y_last + 1][3] == 0:
            cv.px(x, y_last + 1, c)


def finish(cv: "Canvas"):
    """A building's last step: rim light, a heavy dark underside, then an
    outline lit on the top-left, then its contact shadow in the free row
    under the base (see tex_cache.gd draw_shadow for the runtime shadow)."""
    cv.light()
    _weigh(cv, depth=2, steps=1)
    cv.outline(lit=True)
    _contact(cv)


def finish_unit(cv: "Canvas"):
    """A unit's last step: light from straight above (top edges one step up,
    bottom edges one step down), a heavy dark underside on the detail pixels
    of the lowest rows (its 3 main colours stay, for readability), then a
    black outline and a contact shadow under the feet where the sprite still
    has a free row. Units flip to face left, so their light must not lean to
    one side. Their big contact shadow is drawn by the game (army.gd, walkers.gd)."""
    cv.light(top_only=True)
    _weigh_unit(cv, depth=3)
    cv.outline()
    _contact(cv, "outline")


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
# Palette: 64 colours (Dusk pass: candidate D "Cold Hollow"). The 32 old names
# are re-valued (darker, muddier, cold blue-grey shadows, forest greens;
# reds and golds keep their meaning) plus nine new ramps for later art:
# ember (torch, the only warm light), cold shadow blues, forest greens, fog,
# night, ice (cyan glow), curse (enemy light), ash/bone and carpet (ruins).
# Light comes from the top-left.
# --------------------------------------------------------------------------
PALETTE = [
    ("outline", "1a1420"), ("shadow", "1d1e25"), ("green0", "15231d"), ("green1", "22392c"),
    ("green2", "31503c"), ("green3", "476a4e"), ("green4", "658763"), ("green5", "8fad82"),
    ("brown0", "291f25"), ("brown1", "37252c"), ("brown2", "573c40"), ("brown3", "7c5856"),
    ("brown4", "938d69"), ("brown5", "bcb395"), ("red0", "410916"), ("red1", "6a141a"),
    ("red2", "932f21"), ("red3", "b85934"), ("grey0", "23262c"), ("grey1", "4b4e54"),
    ("grey2", "67696d"), ("grey3", "959596"), ("grey4", "c0c0bb"), ("gold0", "5e4100"),
    ("gold1", "9c7202"), ("gold2", "cca82b"), ("gold3", "e0d08a"), ("blue0", "19273a"),
    ("blue1", "394e6a"), ("blue2", "758c9f"), ("white", "dedcd6"), ("purple", "3d3551"),
    ("ember0", "5d240e"), ("ember1", "954200"), ("ember2", "c66c00"), ("ember3", "e49e2d"),
    ("ember4", "f0d592"), ("cold0", "15232f"), ("cold1", "283a49"), ("cold2", "405664"),
    ("cold3", "607580"), ("forest0", "072618"), ("forest1", "153c25"), ("forest2", "295634"),
    ("forest3", "456f46"), ("fog0", "929ca2"), ("fog1", "adb6bb"), ("fog2", "d3d8dc"),
    ("night0", "030711"), ("night1", "091423"), ("night2", "1c2e42"), ("ice0", "3396a0"),
    ("ice1", "46c6cd"), ("ice2", "a6edef"), ("curse0", "005b50"), ("curse1", "008f7d"),
    ("curse2", "40c3a8"), ("ash0", "4e463d"), ("ash1", "736a5e"), ("ash2", "9d9484"),
    ("ash3", "c9c0ab"), ("carpet0", "481015"), ("carpet1", "741d22"), ("carpet2", "9b3330"),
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
# Dusk pass: the new ramps for later art. The seven ramps above come first and
# keep every colour they share, so the existing sprites light exactly as before.
RAMPS += [
    ["outline", "ember0", "ember1", "ember2", "ember3", "ember4", "white"],
    ["outline", "shadow", "cold0", "cold1", "cold2", "cold3", "fog1"],
    ["outline", "forest0", "forest1", "forest2", "forest3", "green4"],
    ["outline", "grey0", "grey1", "cold3", "fog0", "fog1", "fog2", "white"],
    ["outline", "night0", "night1", "night2", "cold2"],
    ["outline", "blue0", "cold1", "ice0", "ice1", "ice2", "white"],
    ["outline", "curse0", "curse1", "curse2", "ice2"],
    ["outline", "ash0", "ash1", "ash2", "ash3", "white"],
    ["outline", "carpet0", "carpet1", "carpet2", "red3"],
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


# Dusk C-ground S1: selective outlines. On the lit (top, left) edge an outline
# pixel takes a dark shade of the fill it touches instead of the near-black
# outline: green -> green1, brown -> brown1, grey -> grey1, red -> red1, gold ->
# brown1 ... The bottom and right edges keep `outline`, so sprites still read
# against every ground. Used by Canvas.outline(lit=True) (finish()).
SELOUT = {}


def _selout_table() -> dict:
    out = {}
    head = {"green": "green1", "forest": "forest1", "brown": "brown1", "grey": "grey1",
            "white": "grey1", "red": "red1", "carpet": "carpet0", "gold": "brown1",
            "ember": "ember0", "cold": "cold0", "blue": "blue0", "purple": "purple",
            "ice": "cold1", "curse": "curse0", "ash": "ash0", "fog": "grey1",
            "night": "night1", "shadow": "shadow"}
    for name, _h in PALETTE:
        for prefix, shade in head.items():
            if name.startswith(prefix):
                out[name] = shade
                break
    return out


SELOUT = _selout_table()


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
                        edge = SELOUT.get(n)
                        if edge is None:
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


def grit(cv: "Canvas", seed: int, base, share: float = 0.25, cracks: int = 0, dark=None):
    """Dusk C-gothic grit: a fine 4 x 4 ordered dither of one ramp step darker
    over `share` of the tile's `base` pixels (`base` = a palette name or a
    tuple of names; wrapped, so a ground tile still tiles), then `cracks`
    hairline cracks (a dark wandering line, two ramp steps down) through it."""
    rnd = random.Random(seed)
    bases = (base,) if isinstance(base, str) else tuple(base)
    baseset = set(bases)
    thr = int(round(share * 16))
    for y in range(cv.h):
        for x in range(cv.w):
            n = NAME_OF.get(cv.get(x, y))
            if n in baseset and BAYER4[y % 4][x % 4] < thr:
                cv.px(x, y, dark if dark else DARKER.get(n, n))
    for _ in range(cracks):
        x, y = rnd.randrange(cv.w), rnd.randrange(cv.h)
        dx = rnd.choice((1, -1))
        for _i in range(rnd.randint(4, 7)):
            n = NAME_OF.get(cv.get(x % cv.w, y % cv.h))
            if n is None:
                n = bases[0]
            c = DARKER.get(DARKER.get(n, n), n)
            cv.px(x, y, c, wrap=True)
            r = rnd.random()
            if r < 0.55:
                x += dx
            elif r < 0.8:
                y += 1
            else:
                x += dx
                y += 1


# Neighbour mask bits: N=1, E=2, S=4, W=8 (set = the same kind of tile is on that side)
N, E, S, W = 1, 2, 4, 8


# --------------------------------------------------------------------------
# RTS pieces: Keep, Barracks, caves, soldiers, enemy, arrows, markers, UI
# --------------------------------------------------------------------------
def rows_to(cv: Canvas, rows: list[str], key: dict[str, str], ox: int = 0, oy: int = 0):
    """Paint a list of strings ('.' = empty) at (ox, oy) using key char -> palette name."""
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != ".":
                cv.px(ox + x, oy + y, key[ch])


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


def _blob(cv: Canvas, cx, cy, rx, ry, c):
    for y in range(16):
        for x in range(16):
            if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0:
                cv.px(x, y, c)


# --------------------------------------------------------------------------
# Palette files + checks
# --------------------------------------------------------------------------
def write_palette():
    PAL_DIR.mkdir(parents=True, exist_ok=True)
    lines = ["GIMP Palette", "Name: Corner Kingdoms Dusk", "Columns: 8",
             "# 64 colours: the Dusk palette (Cold Hollow)."]
    for name, h in PALETTE:
        r, g, b = (int(h[i:i + 2], 16) for i in (0, 2, 4))
        lines.append(f"{r:3d} {g:3d} {b:3d}\t{name}")
    (PAL_DIR / "corner_kingdoms.gpl").write_text("\n".join(lines) + "\n", encoding="utf-8",
                                                 newline="\n")
    cols = 8
    rows = (len(PALETTE) + cols - 1) // cols
    sw = Image.new("RGBA", (cols, rows))
    for i, (name, _h) in enumerate(PALETTE):
        sw.putpixel((i % cols, i // cols), C[name])
    sw.save(PAL_DIR / "corner_kingdoms.png")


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
