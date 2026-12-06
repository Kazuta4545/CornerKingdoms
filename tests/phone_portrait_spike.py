"""Reads the shots of tests/phone_portrait_spike.js and measures them (device px).
  python tests/phone_portrait_spike.py <shot dir>
Upright: page 1170 x 1992 device px, canvas 256 x 497 at 4 device px per game px, centred.
The deck area starts at game y 256; its frame is gold, its test stripes white / blue.
Prints every measured number and PASS / FAIL (exit code too)."""
import sys, os
from PIL import Image
d = sys.argv[1]
GOLD = (230, 191, 62)
H_GAME = 497   # canvas height the game picks for 390 x 664 css at dpr 3 (scale 4, one device px spare)
OY = (1992 - H_GAME * 4) // 2   # canvas top in the shot (it is centred)
WHITE, BLUE = (244, 239, 226), (38, 58, 102)
ok = True
def check(name, cond, detail=""):
    global ok
    ok &= bool(cond)
    print(("ok   " if cond else "FAIL ") + name + (" : " + detail if detail else ""))
def runs(vals):
    out, last, n = [], None, 0
    for v in vals:
        if v == last: n += 1
        else:
            if last is not None: out.append((last, n))
            last, n = v, 1
    out.append((last, n)); return out
def near(a, b, t=6): return all(abs(x - y) <= t for x, y in zip(a, b))
def upright(path, label):
    im = Image.open(path).convert("RGB"); W, H = im.size
    check(label + " image size", (W, H) == (1170, 1992), f"{W}x{H}")
    # frame: gold pixels on the middle row of the deck
    y_mid = OY + 1024 + 100
    row = [im.getpixel((x, y_mid)) for x in range(W)]
    gold_x = [x for x, p in enumerate(row) if near(p, GOLD)]
    check(label + " deck frame left/right", gold_x and gold_x[0] == 73 and gold_x[-1] == 73 + 1024 - 1 and len(gold_x) == 8,
          f"gold columns {gold_x}")
    col = [im.getpixel((200, y)) for y in range(H)]
    gold_y = [y for y, p in enumerate(col) if near(p, GOLD)]
    check(label + " deck frame top 4 rows at canvas y=256", gold_y[:4] == [OY + 1024 + i for i in range(4)], f"first gold rows {gold_y[:6]}")
    check(label + " deck frame bottom 4 rows are the canvas's last 4 rows", gold_y[-4:] == [OY + H_GAME * 4 - 4 + i for i in range(4)], f"last gold rows {gold_y[-6:]}")
    # vertical 1-px stripes (game y 270..275 -> device y 1080..1103), x from game 8..247
    y_s = OY + 1024 + (14 + 3) * 4
    rr = runs([im.getpixel((x, y_s)) for x in range(73 + 8 * 4, 73 + 248 * 4)])
    lens = sorted({n for _, n in rr})
    check(label + " vertical stripes: every run 4 device px", lens == [4], f"{len(rr)} runs, lengths {lens}")
    # horizontal stripes (game x 8..19, y 286..): sample game x=12
    x_s = 73 + 12 * 4 + 1
    cc = runs([im.getpixel((x_s, y)) for y in range(OY + 1024 + 30 * 4, OY + H_GAME * 4 - 30 * 4)])
    lens = sorted({n for _, n in cc})
    check(label + " horizontal stripes: every run 4 device px", lens == [4], f"{len(cc)} runs, lengths {lens}")
    # map square above: starts at y=0? the canvas fills the top (y 0..1023 is the map)
    check(label + " game left edge (x=73): column left of it black", near(im.getpixel((70, 500)), (0, 0, 0), 10), str(im.getpixel((70, 500))))
def sideways(path, label):
    im = Image.open(path).convert("RGB"); W, H = im.size
    check(label + " image size", (W, H) == (2532, 1020), f"{W}x{H}")
    # today's layout: a 768 x 768 square (256 game px x 3), centred; nothing of the 256 x N deck
    col = [im.getpixel((1266, y)) for y in range(H)]
    nb = [y for y, p in enumerate(col) if not near(p, (0, 0, 0), 4)]
    check(label + " square is 768 device px tall (no deck below it)", nb[-1] - nb[0] + 1 == 768, f"y {nb[0]}..{nb[-1]} = {nb[-1]-nb[0]+1}")
    row = [im.getpixel((x, 500)) for x in range(W)]
    nonblack = [x for x, p in enumerate(row) if not near(p, (0, 0, 0), 4)]
    w = nonblack[-1] - nonblack[0] + 1
    check(label + " square is 768 device px wide (256 css px, 3 per game px)", w == 768, f"x {nonblack[0]}..{nonblack[-1]} = {w}")
for n in ("1_upright", "3_upright", "5_upright"): upright(os.path.join(d, n + ".png"), n)
for n in ("2_sideways", "4_sideways"): sideways(os.path.join(d, n + ".png"), n)
print("SPIKE MEASURE:", "PASS" if ok else "FAIL"); sys.exit(0 if ok else 1)
