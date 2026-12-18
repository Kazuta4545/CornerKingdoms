"""Dusk pass B-palette: unit-versus-ground readability on the real sprites.

Same rule as tools/palette_candidates.readability for candidate D ("Cold
Hollow"): for every (unit, biome) pair the largest OKLab lightness gap between
one of the unit's three main colours and the mean of the biome's ground tiles
must be at least

    day:   max(0.11, min(today, 0.20) - 0.02)   (today = the old palette's gap)
    night: 0.05

Day colours are the sprites' own colours in the Dusk palette (assets/palette/
corner_kingdoms_dusk.gpl); the old day is the same pixel, by colour name, at
its old value in corner_kingdoms_old.gpl; night is the palette-mapped night of
tools/palette_candidates.py (Mapper D), the same table the day/night pass uses.

    python tools/check_readability.py

Everything comes from the real sprites under assets/sprites and the palette
files. Prints "readability check: PASS" / "FAIL"; exit 0 only when every pair
meets its bar. Also run by tests/test_readability.gd (the gate).
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import palette_candidates as pc  # noqa: E402

PAL = ROOT / "assets" / "palette"
DUSK_PATH = PAL / "corner_kingdoms_dusk.gpl"
OLD_PATH = PAL / "corner_kingdoms_old.gpl"
GPL_PATH = PAL / "corner_kingdoms.gpl"
DAY_MIN = 0.11
DAY_LOSS = 0.02
NIGHT_MIN = 0.05


def read_gpl(path: Path):
    out = []
    for line in path.read_text(encoding="utf-8").splitlines():
        parts = line.split()
        if len(parts) >= 4 and parts[0].isdigit():
            out.append((parts[3], (int(parts[0]), int(parts[1]), int(parts[2]))))
    return out


def main() -> int:
    fails: list[str] = []

    def check(cond: bool, msg: str) -> None:
        print(("  ok   " if cond else "  FAIL ") + msg)
        if not cond:
            fails.append(msg)

    dusk = read_gpl(DUSK_PATH)
    if GPL_PATH.exists():
        cur = read_gpl(GPL_PATH)
    else:
        cur = []
    old = read_gpl(OLD_PATH) if OLD_PATH.exists() else read_gpl(GPL_PATH)

    check(len(dusk) == 64, "the Dusk palette has 64 colours (%d)" % len(dusk))
    check(cur == dusk, "corner_kingdoms.gpl is the Dusk palette")
    old_by_name = dict(old)
    dusk_by_name = dict(dusk)
    name_of = {c: n for n, c in dusk}
    check(len(old_by_name) == 32 and len(dusk_by_name) == 64,
          "old (32) and Dusk (64) palettes read")

    cfg = pc.CANDIDATES["D"]
    cols = pc.build(cfg)
    mapper = pc.Mapper(cols, cfg)

    # Scan the real sprites once: every opaque pixel must be a Dusk colour.
    off_palette = []
    cache: dict[Path, list[tuple[int, int, int, int, int]]] = {}

    def pixels(path: Path):
        """[(r, g, b, name-index, old-rgb)] for opaque pixels (alpha > 200)."""
        if path in cache:
            return cache[path]
        from PIL import Image
        a = np.array(Image.open(path).convert("RGBA"))
        px = a[a[..., 3] > 200][:, :3]
        out = []
        for p in px:
            key = (int(p[0]), int(p[1]), int(p[2]))
            n = name_of.get(key)
            if n is None:
                off_palette.append((path.relative_to(ROOT).as_posix(), key))
                continue
            oc = old_by_name.get(n)
            out.append((key[0], key[1], key[2], n, oc))
        cache[path] = out
        return out

    rows = []
    for biome, pattern in pc.BIOMES.items():
        files = pc._ground_files(pattern)
        if not files:
            continue
        g_new = []
        g_old = []
        for f in files:
            for (r, g, b, n, oc) in pixels(f):
                g_new.append((r, g, b))
                g_old.append(oc if oc is not None else (127, 127, 127))
        if not g_new:
            check(False, "no %s ground pixel is a Dusk palette colour" % biome)
            continue
        g_new_a = np.array(g_new, dtype=np.float64)
        g_old_a = np.array(g_old, dtype=np.float64)
        gL = float(pc.rgb_to_lab(g_new_a)[..., 0].mean())
        g_night = mapper.night(g_new_a.reshape(-1, 1, 3)).reshape(-1, 3)
        gLn = float(pc.rgb_to_lab(g_night)[..., 0].mean())
        gL_today = float(pc.rgb_to_lab(g_old_a)[..., 0].mean())
        for u in pc.UNITS:
            p = pc.SPR / "units" / f"{u}_0.png"
            if not p.exists():
                continue
            counts: dict[tuple[int, int, int, int, object], int] = {}
            for item in pixels(p):
                if item[3] == "outline":
                    continue
                counts[item] = counts.get(item, 0) + 1
            main = sorted(counts, key=lambda c: -counts[c])[:3]
            if not main:
                continue
            u_new = np.array([(m[0], m[1], m[2]) for m in main], dtype=np.float64)
            u_old = np.array([m[4] if m[4] is not None else (127, 127, 127) for m in main], dtype=np.float64)
            uL = pc.rgb_to_lab(u_new)[..., 0]
            day_gap = float(np.max(np.abs(uL - gL)))
            today_gap = float(np.max(np.abs(pc.rgb_to_lab(u_old)[..., 0] - gL_today)))
            u_n = mapper.night(u_new.reshape(-1, 1, 3)).reshape(-1, 3)
            night_gap = float(np.max(np.abs(pc.rgb_to_lab(u_n)[..., 0] - gLn)))
            rows.append({"biome": biome, "unit": u, "day": day_gap, "today": today_gap,
                         "night": night_gap,
                         "bar": max(DAY_MIN, min(today_gap, 0.20) - DAY_LOSS)})

    check(not off_palette,
          "every unit and ground pixel is a Dusk palette colour (%d off-palette)" % len(off_palette))
    for item in off_palette[:6]:
        print("      %s: #%02x%02x%02x" % (item[0], item[1][0], item[1][1], item[1][2]))
    check(len(rows) >= 40, "enough (biome, unit) pairs measured (%d)" % len(rows))

    bad = [r for r in rows if r["day"] < r["bar"] - 1e-9 or r["night"] < NIGHT_MIN - 1e-9]
    if rows:
        day_min = min(r["day"] for r in rows)
        night_min = min(r["night"] for r in rows)
        print("  measured %d pairs: day min %.3f, night min %.3f" % (len(rows), day_min, night_min))
    else:
        day_min = night_min = 0.0
    check(not bad, "every unit reads on every biome ground: day bar and night >= %.2f (%d under)"
          % (NIGHT_MIN, len(bad)))
    for r in bad[:10]:
        print("      %-9s %-12s day %.3f (bar %.3f, today %.3f) night %.3f" %
              (r["biome"], r["unit"], r["day"], r["bar"], r["today"], r["night"]))

    read_fails = len(fails)
    print("readability on the Dusk sprites:", "FAIL" if read_fails else "PASS")
    _check_day_night_luts(fails)
    print("day/night lookup tables:", "FAIL" if len(fails) > read_fails else "PASS")
    print("readability check:", "FAIL" if fails else "PASS")
    return 1 if fails else 0


def _check_day_night_luts(fails: list[str]) -> None:
    """Section 2: S5/P5 lookup tables (assets/palette/dusk_lut_*.png) exist,
    hold only Dusk palette colours, and these 64 colours map through them by
    the data/day_night.json rules (day = dim day, night = the readability
    night table, pools warm, night_dark one step darker)."""
    import json
    from PIL import Image

    print("the S5/P5 lookup tables (data/day_night.json palette_pass)")
    data = json.loads((ROOT / "data" / "day_night.json").read_text(encoding="utf-8"))
    pp = data.get("palette_pass", {})
    cols = pc.build(pc.CANDIDATES["D"])
    cols_rgb = np.array([c for _, c in cols], dtype=np.float64)
    allowed = {tuple(int(v) for v in c) for c in cols_rgb}

    def bad(msg: str) -> None:
        print("  FAIL " + msg)
        fails.append(msg)

    def ok(msg: str) -> None:
        print("  ok   " + msg)

    # biome grades cover every biome of data/biomes.json
    biomes = json.loads((ROOT / "data" / "biomes.json").read_text(encoding="utf-8"))["biomes"]
    grades = pp.get("grades", {})
    missing = [b for b in biomes if b not in grades]
    if missing:
        bad("every biome has a grade in day_night.json (%s missing)" % missing[:4])
    else:
        ok("every biome (data/biomes.json) has a grade")
    for b, g in grades.items():
        if not (isinstance(g, list) and len(g) == 3 and all(isinstance(v, (int, float)) and v > 0 for v in g)):
            bad("grade %s is three positive numbers" % b)

    def res(p: str) -> Path:
        return ROOT / p[len("res://"):] if p.startswith("res://") else ROOT / p

    paths = dict(pp.get("luts", {}))
    paths["night_dark"] = pp.get("dark_lut", "")
    for i, p in enumerate(pp.get("pool_luts", [])):
        paths["pool%d" % i] = p
    imgs = {}
    for name, p in paths.items():
        path = res(p) if p else None
        if path is None or not path.exists():
            bad("lut %s exists (%s)" % (name, p))
            continue
        im = np.array(Image.open(path).convert("RGB"))
        if im.shape[:2] != (128, 256):
            bad("lut %s is 256 x 128 (%dx%d)" % (name, im.shape[1], im.shape[0]))
        uniq = {tuple(int(v) for v in row) for row in np.unique(im.reshape(-1, 3), axis=0)}
        off = uniq - allowed
        if off:
            bad("lut %s uses only the 64 Dusk colours (%d off)" % (name, len(off)))
        else:
            ok("lut %s: 256 x 128, %d Dusk colours" % (name, len(uniq)))
        imgs[name] = im.reshape(128 * 256, 3)

    N = int(pp.get("size", 32))
    if N != 32:
        bad("the lookup grid is 32 steps (got %d)" % N)
    if not pp.get("luts") or any(k not in imgs for k in ("day", "night")):
        bad("the day and night tables are present")
        return
    if not imgs:
        return

    def sample(name: str, rgb) -> np.ndarray:
        out = []
        for c in np.asarray(rgb, dtype=np.float64).reshape(-1, 3):
            cx, cy, cz = (min(N - 1, int(v) * N // 256) for v in c)
            idx = cx + cy * N + cz * N * N
            out.append(imgs[name][idx])
        return np.array(out, dtype=np.float64)

    b = pp["build"]
    # day: L x lum, chroma x chroma (the dim-day preview: 0.88 / 0.78)
    day_rgb = np.clip(cols_rgb * np.asarray(b["day"].get("tint", [1, 1, 1])), 0, 255)
    mapper = pc.Mapper(cols, pc.CANDIDATES["D"])
    lab = pc.rgb_to_lab(day_rgb)
    lab2 = np.stack([lab[..., 0] * b["day"]["lum"], lab[..., 1] * b["day"]["chroma"],
                     lab[..., 2] * b["day"]["chroma"]], -1)
    snapped, _idx = mapper.snap(lab2)
    exp_day = np.clip(np.rint(snapped), 0, 255)
    got_day = sample("day", cols_rgb)
    if not np.allclose(exp_day, got_day, atol=0.5):
        bad("the day table is the dim day (L x %.2f, chroma x %.2f)" % (b["day"]["lum"], b["day"]["chroma"]))
    else:
        ok("the day table is the dim day (L x %.2f, chroma x %.2f)" % (b["day"]["lum"], b["day"]["chroma"]))
    night_rgb = np.asarray(cols_rgb)
    exp_night = mapper.night(night_rgb.reshape(-1, 1, 3)).reshape(-1, 3)
    got_night = sample("night", cols_rgb)
    if not np.allclose(exp_night, got_night, atol=0.5):
        bad("the night table is the readability night rule (palette_candidates.Mapper.night)")
    else:
        ok("the night table is the readability night rule")
    # the night is darker than the day on average
    day_l = float(pc.rgb_to_lab(got_day)[..., 0].mean())
    night_l = float(pc.rgb_to_lab(got_night)[..., 0].mean())
    if not (night_l < day_l):
        bad("night (mean L %.3f) is darker than day (%.3f)" % (night_l, day_l))
    else:
        ok("night (mean L %.3f) is darker than day (mean L %.3f)" % (night_l, day_l))
    # night_dark: darker, one palette step
    if "night_dark" in imgs:
        got_dark = sample("night_dark", cols_rgb)
        dark_l = pc.rgb_to_lab(got_dark)[..., 0]
        if float((dark_l - pc.rgb_to_lab(got_night)[..., 0]).max()) > 1e-6 or float(dark_l.mean()) >= night_l:
            bad("the vignette table is darker than the night table")
        else:
            ok("the vignette table is one palette step darker than night")
    # pools: outer < mid < inner brightness on average
    if all(("pool%d" % i) in imgs for i in range(3)):
        means = [float(pc.rgb_to_lab(sample("pool%d" % i, cols_rgb))[..., 0].mean()) for i in range(3)]
        if not (means[0] < means[1] < means[2]):
            bad("the pool bands brighten outward to inward (%s)" % [round(m, 3) for m in means])
        else:
            ok("three pool bands, brighter toward the centre (%s)" % [round(m, 3) for m in means])


if __name__ == "__main__":
    sys.exit(main())
