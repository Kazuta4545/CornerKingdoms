"""Dusk pass step 4: candidate palettes for the gloomy look (checkpoint 1).

Builds 3 original candidate palettes (the 32 current colour names with darker,
greyer values + new named ramps: cold shadow blues, moss greens, fog greys,
night purples, torch embers), then for each real day screenshot writes a
comparison strip [current | A | B | C] by day and at night (night = every
colour remapped to a darker, colder palette colour, the S5 idea, with three
stepped torch pools), a palette sheet, and a readability report (the
brightness gap between each unit's main colours and each biome's ground, day
and night). Original colours only: built from our own palette by rules below.

    python -I tools/palette_candidates.py <shots dir> <out dir>

Shots dir: day screenshots (PNG) of the real game. Nothing in the game changes.
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SPR = ROOT / "assets" / "sprites"
OUTLINE = (26, 20, 32)


# --- colour maths (OKLab / OKLCH) -------------------------------------------

def _lin(c):
    c = c / 255.0
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def _gam(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055) * 255.0


def rgb_to_lab(rgb):
    rgb = np.asarray(rgb, dtype=np.float64)
    r, g, b = _lin(rgb[..., 0]), _lin(rgb[..., 1]), _lin(rgb[..., 2])
    l = np.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
    m = np.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
    s = np.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
    return np.stack([0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                     1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                     0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s], axis=-1)


def lab_to_rgb(lab):
    lab = np.asarray(lab, dtype=np.float64)
    L, a, b = lab[..., 0], lab[..., 1], lab[..., 2]
    l = (L + 0.3963377774 * a + 0.2158037573 * b) ** 3
    m = (L - 0.1055613458 * a - 0.0638541728 * b) ** 3
    s = (L - 0.0894841775 * a - 1.2914855480 * b) ** 3
    r = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
    g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
    bb = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
    return np.stack([_gam(r), _gam(g), _gam(bb)], axis=-1)


def lch(rgb):
    L, a, b = rgb_to_lab(rgb)
    return float(L), float(math.hypot(a, b)), math.degrees(math.atan2(b, a)) % 360


def from_lch(L, C, h):
    a = C * math.cos(math.radians(h))
    b = C * math.sin(math.radians(h))
    rgb = lab_to_rgb(np.array([L, a, b]))
    return tuple(int(round(v)) for v in rgb)


def hue_toward(h, target, k):
    d = ((target - h + 180) % 360) - 180
    return (h + d * k) % 360


# --- the current palette ----------------------------------------------------

def read_gpl(path: Path):
    out = []
    for line in path.read_text(encoding="utf-8").splitlines():
        parts = line.split()
        if len(parts) >= 4 and parts[0].isdigit():
            out.append((parts[3], (int(parts[0]), int(parts[1]), int(parts[2]))))
    return out


# The old 32-colour palette is kept as corner_kingdoms_old.gpl for the
# readability check (CURRENT = the old values; build() makes the Dusk rows).
_OLD = ROOT / "assets" / "palette" / "corner_kingdoms_old.gpl"
_CUR = _OLD if _OLD.exists() else (ROOT / "assets" / "palette" / "corner_kingdoms.gpl")
CURRENT = read_gpl(_CUR)


# --- candidates -------------------------------------------------------------
# Each: a rule for the 32 kept names (darker, less chroma, shadows hue-shifted
# toward a cold target) and the new ramps as OKLCH steps. Warm colours that
# carry meaning (reds = enemies / damage, golds = coins / UI) keep more chroma.

CANDIDATES = {
    "A": {"title": "A  Moss Dusk", "note": "olive-moss greens, blue-grey shadows; the mildest",
          "gamma": 1.12, "Ls": 0.97, "C": 0.72, "C_keep": 0.9, "shadow_hue": 250, "shadow_k": 0.35,
          "green_hue": 128, "green_k": 0.35, "green_shadow": 0.15,
          "cold_h": 245, "moss_h": 128, "fog_h": 230, "night_h": 285, "ember_h0": 38},
    "B": {"title": "B  Grey Hollow", "note": "cold grey-teal, fog-heavy; the gloomiest",
          "gamma": 1.28, "Ls": 0.95, "C": 0.42, "C_keep": 0.8, "shadow_hue": 235, "shadow_k": 0.55,
          "green_hue": 152, "green_k": 0.35, "green_shadow": 0.5,
          "cold_h": 238, "moss_h": 150, "fog_h": 225, "night_h": 268, "ember_h0": 35,
          "lift": {"grey1": 0.045}},
    "C": {"title": "C  Bruised Twilight", "note": "purple-bruise shadows, olive greens; darkest nights",
          "gamma": 1.2, "Ls": 0.96, "C": 0.6, "C_keep": 0.9, "shadow_hue": 312, "shadow_k": 0.7,
          "green_hue": 122, "green_k": 0.3, "green_shadow": 0.25,
          "cold_h": 268, "moss_h": 120, "fog_h": 290, "night_h": 312, "ember_h0": 32,
          "lift": {"grey1": 0.035}},
    # D: Jamie's answer (cold blue-grey, contrasting reds, forest greens) plus
    # the four mood ramps (cyan ice glow, sickly green-blue curse light, ash and
    # bone, deep red carpet). Muddy base, strong colour only where it means
    # something: reds = danger / damage / the ruins' carpets, gold = reward,
    # ember = torch (the only warm light), ice = frost, curse = enemy light.
    "D": {"title": "D  Cold Hollow", "note": "blue-grey, forest greens, meaning reds + ice/curse/ash/carpet",
          "gamma": 1.22, "Ls": 0.95, "C": 0.5, "C_keep": 0.95, "shadow_hue": 245, "shadow_k": 0.55,
          "green_hue": 150, "green_k": 0.4, "green_shadow": 0.35,
          "night_h": 255, "lift": {"grey1": 0.04},
          "ramps": {
              "ember": [(0.34, 0.09, 40), (0.48, 0.13, 50), (0.62, 0.155, 62), (0.75, 0.145, 74), (0.88, 0.09, 88)],
              "cold": [(0.25, 0.03, 245), (0.34, 0.035, 243), (0.44, 0.035, 238), (0.55, 0.03, 232)],
              "forest": [(0.24, 0.045, 160), (0.32, 0.06, 155), (0.41, 0.075, 150), (0.50, 0.08, 145)],
              "fog": [(0.66, 0.015, 235), (0.77, 0.012, 235), (0.88, 0.008, 235)],
              "night": [(0.13, 0.025, 258), (0.19, 0.035, 256), (0.26, 0.045, 252)],
              "ice": [(0.62, 0.09, 205), (0.76, 0.11, 200), (0.90, 0.07, 198)],
              "curse": [(0.42, 0.08, 182), (0.58, 0.11, 180), (0.74, 0.12, 176)],
              "ash": [(0.40, 0.018, 75), (0.53, 0.022, 78), (0.67, 0.026, 82), (0.81, 0.03, 88)],
              "carpet": [(0.26, 0.085, 20), (0.35, 0.12, 22), (0.45, 0.14, 25)],
          }},
}

KEEP_CHROMA = ("red", "gold")


def build(cfg):
    cols = []
    for name, rgb in CURRENT:
        if name == "outline":
            cols.append((name, rgb))
            continue
        L, C, h = lch(rgb)
        L2 = (L ** cfg["gamma"]) * cfg["Ls"] + cfg.get("lift", {}).get(name, 0.0)   # lift: keeps the Night Pelt readable
        C2 = C * (cfg["C_keep"] if name.startswith(KEEP_CHROMA) else cfg["C"])
        h2 = h
        if name.startswith("green"):
            h2 = hue_toward(h2, cfg["green_hue"], cfg["green_k"])
        if not name.startswith(KEEP_CHROMA):
            k = cfg["shadow_k"] * max(0.0, 1.0 - L) * (cfg["green_shadow"] if name.startswith("green") else 1.0)
            h2 = hue_toward(h2, cfg["shadow_hue"], k)
        cols.append((name, from_lch(L2, C2, h2)))
    ramps = cfg.get("ramps") or {
        "ember": [(0.32, 0.085, cfg["ember_h0"]), (0.45, 0.13, cfg["ember_h0"] + 10),
                  (0.58, 0.16, cfg["ember_h0"] + 20), (0.70, 0.16, cfg["ember_h0"] + 30),
                  (0.81, 0.13, cfg["ember_h0"] + 42), (0.91, 0.08, cfg["ember_h0"] + 55)],
        "cold": [(0.24, 0.035, cfg["cold_h"]), (0.32, 0.04, cfg["cold_h"]), (0.40, 0.045, cfg["cold_h"] - 5),
                 (0.49, 0.045, cfg["cold_h"] - 10), (0.58, 0.04, cfg["cold_h"] - 15)],
        "moss": [(0.27, 0.045, cfg["moss_h"] + 10), (0.35, 0.055, cfg["moss_h"] + 5), (0.43, 0.065, cfg["moss_h"]),
                 (0.52, 0.07, cfg["moss_h"] - 8), (0.61, 0.07, cfg["moss_h"] - 15)],
        "fog": [(0.64, 0.018, cfg["fog_h"]), (0.73, 0.015, cfg["fog_h"]), (0.82, 0.012, cfg["fog_h"]),
                (0.90, 0.008, cfg["fog_h"])],
        "night": [(0.14, 0.03, cfg["night_h"]), (0.19, 0.045, cfg["night_h"]), (0.25, 0.055, cfg["night_h"] - 5),
                  (0.32, 0.06, cfg["night_h"] - 10)],
    }
    for ramp, steps in ramps.items():
        for i, (L, C, h) in enumerate(steps):
            cols.append((f"{ramp}{i}", from_lch(L, C, h)))
    return _make_unique(cols)


def _make_unique(cols):
    """No two colours closer than dE 0.018 (OKLab), and nothing within 0.03 of
    the outline: nudge lightness until they part."""
    out = []
    for name, rgb in cols:
        rgb = tuple(rgb)
        for _ in range(40):
            lab = rgb_to_lab(rgb)
            near = [n for n, c in out if np.linalg.norm(rgb_to_lab(c) - lab) < 0.018]
            close_outline = name != "outline" and np.linalg.norm(rgb_to_lab(OUTLINE) - lab) < 0.03
            if not near and not close_outline and (name == "outline" or rgb != OUTLINE):
                break
            L, C, h = lch(rgb)
            rgb = from_lch(L + 0.012, C, h)
        out.append((name, rgb))
    return out


# --- mapping ----------------------------------------------------------------

class Mapper:
    def __init__(self, cols, cfg):
        self.cols = cols
        self.cfg = cfg
        self.rgb = np.array([c for _, c in cols], dtype=np.float64)
        self.lab = rgb_to_lab(self.rgb)
        self.by_name = dict(cols)
        cur_rgb = np.array([c for _, c in CURRENT], dtype=np.float64)
        self.cur_lab = rgb_to_lab(cur_rgb)
        self.cur_to_new = np.array([self.by_name[n] for n, _ in CURRENT], dtype=np.float64)
        self.night_h = cfg["night_h"]

    def snap(self, lab):
        flat = lab.reshape(-1, 3)
        idx = np.argmin(((flat[:, None, :] - self.lab[None, :, :]) ** 2).sum(-1), axis=1)
        return self.rgb[idx].reshape(lab.shape), idx.reshape(lab.shape[:-1])

    def day(self, img):
        """Each pixel: exact old palette colour -> its new value; anything else
        (shadow blends) -> the candidate's rule, snapped into the palette."""
        a = img.astype(np.float64)
        lab = rgb_to_lab(a)
        flat = lab.reshape(-1, 3)
        d = ((flat[:, None, :] - self.cur_lab[None, :, :]) ** 2).sum(-1)
        idx = np.argmin(d, axis=1)
        exact = d[np.arange(len(idx)), idx] < 1e-6
        out = self.cur_to_new[idx].reshape(a.shape)
        if (~exact).any():
            # off-palette pixels: darken/desaturate like the names, then snap
            L, A, B = flat[~exact, 0], flat[~exact, 1], flat[~exact, 2]
            C = np.hypot(A, B) * self.cfg["C"]
            h = np.arctan2(B, A)
            lab2 = np.stack([(np.clip(L, 0, 1) ** self.cfg["gamma"]) * self.cfg["Ls"], C * np.cos(h), C * np.sin(h)], -1)
            snapped, _ = self.snap(lab2)
            o = out.reshape(-1, 3)
            o[~exact] = snapped
            out = o.reshape(a.shape)
        return out

    def dim(self, day_rgb, keep_rows=()):
        """Dim day (Jamie: a grey overcast afternoon): the palette plus the
        overcast grade, snapped back into the palette."""
        lab = rgb_to_lab(day_rgb)
        L, A, B = lab[..., 0], lab[..., 1], lab[..., 2]
        C = np.hypot(A, B) * 0.78
        h = np.arctan2(B, A)
        out, _ = self.snap(np.stack([L * 0.88, C * np.cos(h), C * np.sin(h)], -1))
        for (y0, y1) in keep_rows:
            out[y0:y1] = day_rgb[y0:y1]
        return out

    def night(self, day_rgb, keep_rows=(), torches=()):
        """S5: every colour to a darker, colder palette colour; inside a torch
        pool, three stepped bands of warm light instead."""
        lab = rgb_to_lab(day_rgb)
        L, A, B = lab[..., 0], lab[..., 1], lab[..., 2]
        C = np.hypot(A, B)
        h = np.degrees(np.arctan2(B, A))
        # blend toward the night colour (no hue rotation: grass and purple are
        # nearly opposite, a rotation would swing through red)
        nh = math.radians(self.night_h)
        L2 = L * 0.56 + 0.01
        night = np.stack([L2, A * 0.42 + math.cos(nh) * 0.028, B * 0.42 + math.sin(nh) * 0.028], -1)
        H, W = L.shape
        yy, xx = np.mgrid[0:H, 0:W]
        for (tx, ty, r) in torches:
            dist = np.hypot(xx - tx, yy - ty)
            for band, (rr, keepL, warm, hk) in enumerate([(1.0, 0.68, 0.025, 0.3), (0.62, 0.84, 0.05, 0.45),
                                                          (0.32, 0.98, 0.08, 0.6)]):
                m = dist <= r * rr
                hw = np.radians(h + (((60 - h + 180) % 360) - 180) * hk)
                Cw = C * 0.85 + warm
                warm_lab = np.stack([L * keepL + 0.02, Cw * np.cos(hw), Cw * np.sin(hw)], -1)
                night[m] = warm_lab[m]
        out, _ = self.snap(night)
        for (y0, y1) in keep_rows:
            out[y0:y1] = day_rgb[y0:y1]
        return out


# --- readability ------------------------------------------------------------

UNITS = ["melee", "archer", "enemy", "orc", "orc_archer", "camp_melee", "camp_ranged", "skeleton",
         "zombie", "wolf", "wolf_frost", "wolf_night"]
BIOMES = {"meadow": "terrain/grass_%d.png", "mountain": "terrain/mountain/ground_%d.png",
          "volcanic": "terrain/volcanic/ground_%d.png", "tundra": "terrain/tundra/ground_%d.png"}


def _opaque_colours(path):
    im = Image.open(path).convert("RGBA")
    a = np.array(im)
    px = a[a[..., 3] > 200][:, :3]
    return [tuple(int(v) for v in p) for p in px]


def _ground_files(pattern):
    files = []
    for i in range(0, 8):
        p = SPR / (pattern % i)
        if p.exists():
            files.append(p)
    return files


def readability(mapper: Mapper | None):
    """Per (unit, biome): the largest lightness gap (OKLab L) between one of
    the unit's three main colours and the ground's mean, day and night."""
    def to_new(rgbs):
        if mapper is None:
            return np.array(rgbs, dtype=np.float64)
        return mapper.day(np.array(rgbs, dtype=np.uint8).reshape(-1, 1, 3)).reshape(-1, 3)

    def to_night(rgbs):
        if mapper is None:
            return None
        return mapper.night(np.array(rgbs, dtype=np.float64).reshape(-1, 1, 3)).reshape(-1, 3)

    rows = []
    for biome, pattern in BIOMES.items():
        files = _ground_files(pattern)
        if not files:
            continue
        gpx = []
        for f in files:
            gpx += _opaque_colours(f)
        g_day = to_new(gpx)
        gL = float(rgb_to_lab(g_day)[..., 0].mean())
        g_night = to_night(g_day)
        gLn = float(rgb_to_lab(g_night)[..., 0].mean()) if g_night is not None else None
        for u in UNITS:
            p = SPR / "units" / f"{u}_0.png"
            if not p.exists():
                continue
            px = [c for c in _opaque_colours(p) if c != OUTLINE]
            counts = {}
            for c in px:
                counts[c] = counts.get(c, 0) + 1
            main = sorted(counts, key=lambda c: -counts[c])[:3]
            u_day = to_new(main)
            uL = rgb_to_lab(u_day)[..., 0]
            day_gap = float(np.max(np.abs(uL - gL)))
            night_gap = None
            if gLn is not None:
                u_n = to_night(u_day)
                night_gap = float(np.max(np.abs(rgb_to_lab(u_n)[..., 0] - gLn)))
            rows.append({"biome": biome, "unit": u, "day": round(day_gap, 3),
                         "night": None if night_gap is None else round(night_gap, 3)})
    return rows


DAY_MIN = 0.11     # OKLab lightness gap a unit needs against the ground by day (today's worst pair: 0.119)
DAY_LOSS = 0.02    # and no pair may lose more than this against today's palette
NIGHT_MIN = 0.05   # at night with no torch near (the HP bar and outline help too)


# --- pictures ---------------------------------------------------------------

def label(img: Image.Image, text: str) -> Image.Image:
    out = Image.new("RGB", (img.width, img.height + 12), (26, 20, 32))
    out.paste(img, (0, 12))
    ImageDraw.Draw(out).text((3, 1), text, fill=(240, 232, 210))
    return out


def strip(panels, scale=2):
    ims = [p.resize((p.width * scale, p.height * scale), Image.NEAREST) for p in panels]
    w = sum(i.width for i in ims) + 6 * (len(ims) - 1)
    h = max(i.height for i in ims)
    out = Image.new("RGB", (w, h), (12, 10, 16))
    x = 0
    for i in ims:
        out.paste(i, (x, 0))
        x += i.width + 6
    return out


def palette_sheet(sets):
    sw = 14
    rows = []
    for key, (cfg, cols) in sets.items():
        groups = {}
        for n, c in cols:
            g = "".join(ch for ch in n if not ch.isdigit())
            groups.setdefault(g, []).append((n, c))
        h = 16 + len(groups) * (sw + 2)
        im = Image.new("RGB", (16 * (sw + 1) + 90, h), (20, 16, 24))
        d = ImageDraw.Draw(im)
        d.text((4, 2), f"{cfg['title']} ({len(cols)} colours): {cfg['note']}" if cfg else f"current ({len(cols)})",
               fill=(240, 232, 210))
        y = 16
        for g, items in groups.items():
            d.text((4, y + 2), g, fill=(200, 196, 186))
            for i, (n, c) in enumerate(items):
                d.rectangle([90 + i * (sw + 1), y, 90 + i * (sw + 1) + sw - 1, y + sw - 1], fill=c)
            y += sw + 2
        rows.append(im)
    w = max(r.width for r in rows)
    out = Image.new("RGB", (w, sum(r.height + 4 for r in rows)), (12, 10, 16))
    y = 0
    for r in rows:
        out.paste(r, (0, y))
        y += r.height + 4
    return out


def torches_for(w, h):
    """Three torch pools at fixed spots of the map area (the preview only)."""
    return [(int(w * 0.32), int(h * 0.42), 26), (int(w * 0.68), int(h * 0.55), 22), (int(w * 0.5), int(h * 0.2), 18)]


def main(argv):
    shots = Path(argv[1])
    out = Path(argv[2])
    out.mkdir(parents=True, exist_ok=True)
    sets = {"current": (None, CURRENT)}
    mappers = {}
    for k, cfg in CANDIDATES.items():
        cols = build(cfg)
        sets[k] = (cfg, cols)
        mappers[k] = Mapper(cols, cfg)
        gpl = ["GIMP Palette", f"Name: Corner Kingdoms Dusk {k}", "Columns: 8",
               f"# Candidate {cfg['title']}: {cfg['note']}"]
        gpl += [f"{c[0]:3d} {c[1]:3d} {c[2]:3d}\t{n}" for n, c in cols]
        (out / f"candidate_{k}.gpl").write_text("\n".join(gpl) + "\n", encoding="utf-8", newline="\n")
    palette_sheet(sets).save(out / "palette_sheet.png")
    for shot in sorted(shots.glob("*.png")):
        img = np.array(Image.open(shot).convert("RGB"))
        H, W = img.shape[:2]
        keep = [(0, 11), (208, H)] if H == 256 else [(0, 11), (256, H)]
        map_h = 208 if H == 256 else min(256, H)
        torch = torches_for(W, map_h)
        day = [label(Image.fromarray(img), "current")]
        dim = [label(Image.fromarray(img), "current")]
        night = []
        cur_m = Mapper(CURRENT, dict(CANDIDATES["A"], night_h=275))
        night.append(label(Image.fromarray(cur_m.night(img.astype(np.float64), keep, torch).astype(np.uint8)),
                           "current, S5 night"))
        for k, m in mappers.items():
            d_rgb = m.day(img)
            day.append(label(Image.fromarray(d_rgb.astype(np.uint8)), CANDIDATES[k]["title"]))
            dim.append(label(Image.fromarray(m.dim(d_rgb, keep).astype(np.uint8)), CANDIDATES[k]["title"] + " dim day"))
            night.append(label(Image.fromarray(m.night(d_rgb, keep, torch).astype(np.uint8)),
                               CANDIDATES[k]["title"] + " night"))
        strip(day).save(out / f"{shot.stem}_day.png")
        strip(night).save(out / f"{shot.stem}_night.png")
        strip(dim).save(out / f"{shot.stem}_dimday.png")
        print("wrote", shot.stem)
    report = {"thresholds": {"day": DAY_MIN, "day_loss": DAY_LOSS, "night": NIGHT_MIN}, "candidates": {}}
    cur = readability(None)
    report["current_day_min"] = min(r["day"] for r in cur)
    for k, m in mappers.items():
        rows = readability(m)
        cur_by = {(r["biome"], r["unit"]): r["day"] for r in cur}
        for r in rows:
            r["current_day"] = cur_by.get((r["biome"], r["unit"]))
        # a pair far above the bar today may lose a little; near the bar it may not
        fails = [r for r in rows if r["day"] < max(DAY_MIN, min(r["current_day"], 0.20) - DAY_LOSS)
                 or (r["night"] is not None and r["night"] < NIGHT_MIN)]
        report["candidates"][k] = {"colours": len(sets[k][1]), "day_min": min(r["day"] for r in rows),
                                   "night_min": min(r["night"] for r in rows), "fails": fails,
                                   "pass": not fails}
        print(f"{CANDIDATES[k]['title']}: {len(sets[k][1])} colours, day min {report['candidates'][k]['day_min']}, "
              f"night min {report['candidates'][k]['night_min']}, {'PASS' if not fails else 'FAIL'} "
              f"({len(fails)} pairs under)")
        for f in fails[:8]:
            print("   under:", f)
    print(f"current palette: day min {report['current_day_min']}")
    (out / "readability.json").write_text(json.dumps(report, indent=1), encoding="utf-8")
    return 0 if all(c["pass"] for c in report["candidates"].values()) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
