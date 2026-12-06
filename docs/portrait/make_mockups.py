"""Portrait phone layout mockups for docs/portrait_proposal.md (design only).

Builds three phone screens of an iPhone 13 class phone (390 x 844 css px,
3 device px per css px) with the browser's own bars drawn as plain grey:

  docs/portrait/today.png        what the phone shows today (game square + bands)
  docs/portrait_mockup_a.png     mockup A: the toolbar moves down, big buttons
  docs/portrait_mockup_b.png     mockup B: everything moves down, a clean map

Each is saved at 390 x 844 (css px, what the proposal talks about) and as
`*_3x.png` at 1170 x 2532 (the phone's real device pixels: every game pixel
is an exact 4 x 4 block, so this one is crisp).

The map parts are real in-game screenshots (docs/portrait/src_*.png, taken
with docs/portrait/portrait_shot.gd.txt from a small test town). The deck
(the new area under the game) is drawn here from the game's own UI sprites
(assets/sprites/ui, assets/sprites/icons) and the 32-colour palette; the
text uses a Windows font without smoothing, so it only stands in for the
game's font.

    python docs/portrait/make_mockups.py
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
UI = ROOT / "assets/sprites/ui"
ICONS = ROOT / "assets/sprites/icons"

# The phone: iPhone 13 class, Firefox's bars measured as Playwright's preset does
# (screen 390 x 844 css, page 390 x 664 css), 3 device px per css px.
DPR = 3
SCREEN = (390, 844)            # css px
TOP_BAR = 96                   # css px of browser bar above the page
BOTTOM_BAR = 84                # css px of browser toolbar under the page
PAGE_H = SCREEN[1] - TOP_BAR - BOTTOM_BAR          # 664 css
DEV_W, DEV_PAGE_H = SCREEN[0] * DPR, PAGE_H * DPR  # 1170 x 1992 device px
SCALE = min(DEV_W // 256, DEV_PAGE_H // (256 + 160))  # whole device px per game px = 4
LOGICAL_H = DEV_PAGE_H // SCALE                        # 498 game px tall
DECK_H = LOGICAL_H - 256                               # 242 game px for the deck
X0 = (DEV_W - 256 * SCALE) // 2                        # 73 device px side band

# Palette (assets/palette/corner_kingdoms.gpl).
P = {
    "outline": (26, 20, 32), "shadow": (43, 36, 51), "grey0": (57, 58, 72),
    "grey1": (89, 91, 104), "grey2": (129, 131, 140), "grey3": (174, 174, 176),
    "grey4": (216, 214, 204), "gold1": (185, 140, 38), "gold2": (230, 191, 62),
    "gold3": (246, 228, 154), "white": (244, 239, 226), "brown2": (126, 82, 45),
    "red2": (181, 72, 56),
}

FONT = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 9)
FONT_B = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 9)


def load(path: Path) -> Image.Image:
    return Image.open(path).convert("RGBA")


def nine(src: Image.Image, w: int, h: int, m: int) -> Image.Image:
    """9-slice `src` (margin m on every side) to w x h, nearest neighbour."""
    out = Image.new("RGBA", (w, h))
    sw, sh = src.size
    xs = [(0, m, 0, m), (m, sw - m, m, w - m), (sw - m, sw, w - m, w)]
    ys = [(0, m, 0, m), (m, sh - m, m, h - m), (sh - m, sh, h - m, h)]
    for sx0, sx1, dx0, dx1 in xs:
        for sy0, sy1, dy0, dy1 in ys:
            if dx1 > dx0 and dy1 > dy0:
                part = src.crop((sx0, sy0, sx1, sy1)).resize((dx1 - dx0, dy1 - dy0), Image.NEAREST)
                out.paste(part, (dx0, dy0))
    return out


def text(img: Image.Image, xy, s: str, color, bold=False, center_w: int = 0) -> int:
    """Draw unsmoothed text in game pixels; returns its width."""
    d = ImageDraw.Draw(img)
    d.fontmode = "1"
    f = FONT_B if bold else FONT
    w = int(d.textlength(s, font=f))
    x, y = xy
    if center_w:
        x += (center_w - w) // 2
    d.text((x, y - 2), s, fill=color, font=f)
    return w


def x2(im: Image.Image) -> Image.Image:
    return im.resize((im.width * 2, im.height * 2), Image.NEAREST)


BUTTON = load(UI / "button.png")
BUTTON_ON = load(UI / "button_pressed.png")
FRAME = load(UI / "frame.png")
LOCK = load(UI / "lock.png")


def button(w: int, h: int, on=False) -> Image.Image:
    return nine(BUTTON_ON if on else BUTTON, w, h, 2)


def building_button(icon: str, size: int, on=False, locked=False) -> Image.Image:
    b = button(size, size, on)
    ic = x2(load(ICONS / f"{icon}.png"))
    if size < 36:
        ic = load(ICONS / f"{icon}.png").resize((size - 6, size - 6), Image.NEAREST) if size >= 22 else load(ICONS / f"{icon}.png")
    if locked:
        grey = Image.new("RGBA", ic.size, P["grey1"] + (255,))
        ic = Image.composite(Image.blend(ic, grey, 0.55), Image.new("RGBA", ic.size), ic.split()[3])
    b.alpha_composite(ic, ((size - ic.width) // 2, (size - ic.height) // 2))
    if locked:
        b.alpha_composite(x2(LOCK) if size >= 36 else LOCK, (size - (x2(LOCK).width if size >= 36 else LOCK.width) - 2,
                                                            size - (x2(LOCK).height if size >= 36 else LOCK.height) - 2))
    return b


def action_button(w: int, h: int, icon: Image.Image, label: str, on=False) -> Image.Image:
    b = button(w, h, on)
    ic = x2(icon)
    b.alpha_composite(ic, ((w - ic.width) // 2, 5))
    text(b, (0, h - 13), label, P["white"], center_w=w)
    return b


# The shop's buildings in data/buildings.json order (the Keep is built, so hidden).
# Which ones are locked is only illustrative.
SHOP = [("demolish", False), ("house", False), ("farm", False), ("storehouse", False),
        ("woodcutter", False), ("quarry", False), ("market", True), ("manor", True),
        ("road", False), ("wall", False), ("stone_wall", True), ("gate", False),
        ("watchtower", True), ("pond", True), ("barracks", False), ("research", True),
        ("monument", True)]
SELECTED = "farm"


def menu_icon() -> Image.Image:
    return load(UI / "menu_icon.png")


def cancel_icon() -> Image.Image:
    im = Image.new("RGBA", (8, 8))
    d = ImageDraw.Draw(im)
    d.line((1, 1, 6, 6), fill=P["white"])
    d.line((1, 6, 6, 1), fill=P["white"])
    return im


def deck_a(top_map: Image.Image) -> Image.Image:
    """Mockup A: toolbar + hint + HUD buttons move into the deck."""
    g = Image.new("RGBA", (256, LOGICAL_H), P["outline"] + (255,))
    g.paste(top_map, (0, 0))
    deck = nine(FRAME, 256, DECK_H, 4)
    # Status line (2 lines: the message, then the hint that sat over the map).
    text(deck, (6, 6), "Farm: tap a free spot on the map", P["white"])
    text(deck, (6, 17), "Grey buildings unlock when you meet their goal", P["gold2"])
    # Every building at once: 6 per row, 38 x 38 (51 css px), no paging.
    size, gap = 38, 3
    x0 = (256 - (6 * size + 5 * gap)) // 2
    y0 = 30
    for i, (icon, locked) in enumerate(SHOP):
        r, c = divmod(i, 6)
        deck.alpha_composite(building_button(icon, size, on=(icon == SELECTED), locked=locked),
                             (x0 + c * (size + gap), y0 + r * (size + gap)))
    # Info for the picked building (a phone has no hover, so it stays shown).
    yi = y0 + 3 * (size + gap) + 2
    text(deck, (x0, yi), "Farm  2x2   Cost 10 Wood", P["gold3"], bold=True)
    text(deck, (x0, yi + 11), "1 Farmer job: +0.5 Food/s", P["grey4"])
    # Action row at the bottom edge (thumb side).
    acts = [(load(UI / "army_melee.png"), "0"), (load(UI / "army_ranged.png"), "0"),
            (load(UI / "people.png"), "2 idle"), (load(UI / "quest.png"), "8/13"),
            (cancel_icon(), "Cancel"), (menu_icon(), "Menu")]
    ya = DECK_H - 5 - size
    for i, (ic, label) in enumerate(acts):
        deck.alpha_composite(action_button(size, size, ic, label), (x0 + i * (size + gap), ya))
    g.alpha_composite(deck, (0, 256))
    return g


def deck_b(top_map: Image.Image, opaque: Image.Image) -> Image.Image:
    """Mockup B: stock bar, minimap, HUD buttons, toolbar all in the deck."""
    g = Image.new("RGBA", (256, LOGICAL_H), P["outline"] + (255,))
    g.paste(top_map, (0, 0))
    deck = nine(FRAME, 256, DECK_H - 14, 4)
    # Stock bar (the game's own, opaque) on top of the deck.
    g.paste(opaque.crop((0, 0, 256, 14)), (0, 256))
    # Minimap at 2x (the real one, opaque), left.
    mm = x2(opaque.crop((204, 14, 256, 58)))
    deck.alpha_composite(mm, (5, 5))
    # 2 rows x 3 buttons right of it.
    bx0, bw, gap = 5 + mm.width + 4, 0, 3
    bw = (256 - 5 - bx0 - 2 * gap) // 3
    bh = (mm.height - gap) // 2
    acts = [(load(UI / "army_melee.png"), "Melee 0"), (load(UI / "army_ranged.png"), "Ranged 0"),
            (load(UI / "people.png"), "2 idle"), (load(UI / "quest.png"), "Quests"),
            (cancel_icon(), "Cancel"), (menu_icon(), "Menu")]
    for i, (ic, label) in enumerate(acts):
        r, c = divmod(i, 3)
        deck.alpha_composite(action_button(bw, bh, ic, label), (bx0 + c * (bw + gap), 5 + r * (bh + gap)))
    ys = 5 + mm.height + 3
    text(deck, (6, ys), "Farm (10 Wood): tap a free spot on the map", P["white"])
    text(deck, (6, ys + 10), "Grey buildings unlock when you meet their goal", P["gold2"])
    # Buildings: 7 per row, 34 x 34 (45 css px).
    size, gap = 34, 2
    x0 = (256 - (7 * size + 6 * gap)) // 2
    y0 = ys + 22
    for i, (icon, locked) in enumerate(SHOP):
        r, c = divmod(i, 7)
        deck.alpha_composite(building_button(icon, size, on=(icon == SELECTED), locked=locked),
                             (x0 + c * (size + gap), y0 + r * (size + gap)))
    end = y0 + 3 * (size + gap) - gap
    assert end <= deck.height - 3, f"mockup B deck overflows: {end} > {deck.height - 3}"
    g.alpha_composite(deck, (0, 256 + 14))
    return g


def today(shot: Image.Image) -> Image.Image:
    """Today: the 256 x 256 game, centred in the page (stretch "viewport", keep)."""
    g = Image.new("RGBA", (DEV_W, DEV_PAGE_H), P["outline"] + (255,))
    big = shot.resize((256 * SCALE, 256 * SCALE), Image.NEAREST)
    g.paste(big, (X0, (DEV_PAGE_H - big.height) // 2))
    return g


def page(logical: Image.Image) -> Image.Image:
    """A 256 x LOGICAL_H game canvas at SCALE, on the page background."""
    g = Image.new("RGBA", (DEV_W, DEV_PAGE_H), P["outline"] + (255,))
    g.paste(logical.resize((256 * SCALE, LOGICAL_H * SCALE), Image.NEAREST), (X0, 0))
    return g


def phone(page_img: Image.Image) -> Image.Image:
    """Put a page between plain browser bars (device px)."""
    W, H = SCREEN[0] * DPR, SCREEN[1] * DPR
    s = Image.new("RGBA", (W, H), P["shadow"] + (255,))
    s.paste(page_img, (0, TOP_BAR * DPR))
    d = ImageDraw.Draw(s)
    f = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 42)
    fs = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 36)
    d.text((80, 40), "9:41", fill=P["white"], font=f)
    d.rounded_rectangle((40, 150, W - 40, 262), radius=36, fill=P["grey0"])
    d.text((W // 2, 206), "browser address bar (not the game)", fill=P["grey2"], font=fs, anchor="mm")
    yb = (SCREEN[1] - BOTTOM_BAR) * DPR
    d.rectangle((0, yb, W, H), fill=P["shadow"])
    for i in range(5):
        cx = int(W * (i + 0.5) / 5)
        d.rounded_rectangle((cx - 30, yb + 40, cx + 30, yb + 100), radius=12, outline=P["grey2"], width=6)
    d.text((W // 2, yb + 140), "browser toolbar (not the game)", fill=P["grey2"], font=fs, anchor="mm")
    d.rounded_rectangle((W // 2 - 200, H - 30, W // 2 + 200, H - 18), radius=6, fill=P["grey3"])
    return s


def save(img: Image.Image, small: Path, big: Path) -> None:
    img = img.convert("RGB")
    img.save(big)
    img.resize(SCREEN, Image.BOX).save(small)
    print("wrote", small.relative_to(ROOT), small.stat().st_size, "and", big.relative_to(ROOT))


def main() -> None:
    full = load(HERE / "src_a_full.png")
    no_tb = load(HERE / "src_b_no_toolbar.png")
    clean = load(HERE / "src_c_map_only.png")
    opaque = load(HERE / "src_e_opaque.png")
    print(f"phone page {SCREEN[0]} x {PAGE_H} css = {DEV_W} x {DEV_PAGE_H} device px; "
          f"scale {SCALE} device px per game px ({SCALE / DPR:.3f} css); canvas 256 x {LOGICAL_H}; deck {DECK_H} game px "
          f"({DECK_H * SCALE / DPR:.0f} css); side bands {X0 / DPR:.1f} css")
    # A: the map keeps the stock bar, minimap and quest box as today (faded, from
    # the same frame without the toolbar); the strip under it is now map.
    # The hint banner moved into the deck: take that strip from the frame shot
    # without it (same camera, same frame family).
    clean = clean.copy()
    clean.paste(no_tb.crop((40, 186, 220, 212)), (40, 186))
    top_a = clean.copy()
    top_a.paste(no_tb.crop((0, 0, 256, 14)), (0, 0))
    top_a.paste(no_tb.crop((204, 14, 256, 58)), (204, 14))
    top_a.paste(no_tb.crop((0, 14, 142, 56)), (0, 14))
    save(phone(today(full)), HERE / "today.png", HERE / "today_3x.png")
    save(phone(page(deck_a(top_a))), ROOT / "docs/portrait_mockup_a.png", HERE / "portrait_mockup_a_3x.png")
    save(phone(page(deck_b(clean, opaque))), ROOT / "docs/portrait_mockup_b.png", HERE / "portrait_mockup_b_3x.png")


if __name__ == "__main__":
    main()
