"""Mockup branch only: build compare.png from the three size shots (each shows
the Storehouse beside a Keep and a House). Run after run_size_shots.py.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

OUT = Path(r"C:\Users\jamie\AppData\Local\Temp\claude\s\641594124976\scratchpad\hermes_sizes")
# crop each 768x768 shot to the buildings (House, Keep, Storehouse)
CROP = (150, 108, 478, 470)
SCALE = 1.5
GAP = 22
LABELS = [("size_1x1.png", "1x1 tile"), ("size_2x2.png", "2x2 tiles"), ("size_3x3.png", "3x3 tiles")]


def font(size):
    for name in ("arialbd.ttf", "arial.ttf", "segoeuib.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


panels = []
for fn, label in LABELS:
    im = Image.open(OUT / fn).convert("RGB").crop(CROP)
    im = im.resize((int(im.width * SCALE), int(im.height * SCALE)), Image.NEAREST)
    panels.append((im, label))

pw, ph = panels[0][0].size
pad_top, pad_bot = 54, 84          # title band, label band
W = GAP + len(panels) * (pw + GAP)
H = pad_top + ph + pad_bot
sheet = Image.new("RGB", (W, H), (26, 20, 32))
d = ImageDraw.Draw(sheet)
d.text((GAP, 16), "Corner Kingdoms - Storehouse size options (beside the Keep and a House)",
       font=font(24), fill=(246, 228, 154))
x = GAP
for im, label in panels:
    sheet.paste(im, (x, pad_top))
    d.rectangle([x - 1, pad_top - 1, x + pw, pad_top + ph], outline=(120, 112, 60), width=2)
    lw = d.textlength(label, font=font(26))
    d.text((x + (pw - lw) / 2, pad_top + ph + 18), label, font=font(26), fill=(244, 239, 226))
    x += pw + GAP
out = OUT / "compare.png"
sheet.save(out)
print("WROTE", out, sheet.size)
