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

    print("readability check:", "FAIL" if fails else "PASS")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
