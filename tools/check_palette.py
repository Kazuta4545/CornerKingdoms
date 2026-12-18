"""Dusk pass B-palette: the 64-colour Dusk ("Cold Hollow") palette check.

The game's palette file (assets/palette/corner_kingdoms.gpl) must hold exactly
the 64 Dusk colours: the 32 old names re-valued plus the new ramps (ember,
cold, forest, fog, night, ice, curse, ash, carpet). The old 32-colour palette
is kept as assets/palette/corner_kingdoms_old.gpl for the readability check.
Every sprite under assets/sprites and the palette swatch must use only those
64 colours, fully opaque (or fully transparent).

    python tools/check_palette.py

Prints one line per section and "palette check: PASS" / "FAIL"; exit 0 only
when everything holds. Also run by tests/test_palette.gd (the gate).
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
PAL = ROOT / "assets" / "palette"
GPL = PAL / "corner_kingdoms.gpl"
DUSK = PAL / "corner_kingdoms_dusk.gpl"
OLD = PAL / "corner_kingdoms_old.gpl"
SWATCH = PAL / "corner_kingdoms.png"
SPR = ROOT / "assets" / "sprites"
OUTLINE = (26, 20, 32)
COUNT = 64
OLD_COUNT = 32
NEW_RAMPS = {"ember": 5, "cold": 4, "forest": 4, "fog": 3, "night": 3, "ice": 3,
             "curse": 3, "ash": 4, "carpet": 3}


def read_gpl(path: Path) -> list[tuple[str, tuple[int, int, int]]]:
    out = []
    for line in path.read_text(encoding="utf-8").splitlines():
        parts = line.split()
        if len(parts) >= 4 and parts[0].isdigit():
            out.append((parts[3], (int(parts[0]), int(parts[1]), int(parts[2]))))
    return out


def fail(msgs: list[str], text: str) -> None:
    msgs.append(text)


def main() -> int:
    fails: list[str] = []

    def check(cond: bool, msg: str) -> None:
        print(("  ok   " if cond else "  FAIL ") + msg)
        if not cond:
            fails.append(msg)

    # --- the palette files ---------------------------------------------------
    if not DUSK.exists():
        fail(fails, "assets/palette/corner_kingdoms_dusk.gpl is missing")
        print("palette check: FAIL")
        return 1
    dusk = read_gpl(DUSK)
    print(f"Dusk palette file: {DUSK.relative_to(ROOT).as_posix()}")
    check(len(dusk) == COUNT, "the Dusk palette has %d colours (%d)" % (COUNT, len(dusk)))
    check(len({n for n, _ in dusk}) == len(dusk), "every palette name is unique")
    check(len({c for _, c in dusk}) == len(dusk), "every palette colour is unique")
    names = {n for n, _ in dusk}
    check(dict(dusk).get("outline") == OUTLINE, "the outline is (26, 20, 32)")
    bad_ramps = []
    for ramp, n in NEW_RAMPS.items():
        for i in range(n):
            if f"{ramp}{i}" not in names:
                bad_ramps.append(f"{ramp}{i}")
    check(not bad_ramps, "the new ramps exist by name (%s)" % (bad_ramps[:6] or "all there"))

    if not GPL.exists():
        fail(fails, "assets/palette/corner_kingdoms.gpl is missing")
        cur = []
    else:
        cur = read_gpl(GPL)
    check(cur == dusk, "assets/palette/corner_kingdoms.gpl is the Dusk palette (%d colours)" % len(cur))

    old = read_gpl(OLD) if OLD.exists() else []
    check(OLD.exists() and len(old) == OLD_COUNT,
          "corner_kingdoms_old.gpl keeps the %d-colour old palette (%d)" % (OLD_COUNT, len(old)))
    if old:
        check(dict(old).get("outline") == OUTLINE, "the old palette's outline is unchanged")
        check(dict(old).get("green0") != dict(dusk).get("green0"),
              "the old palette really is the old values")

    # --- core.py PALETTE matches the gpl ------------------------------------
    sys.path.insert(0, str(ROOT / "tools"))
    try:
        from sprites import core
        pal = [(n, tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))) for n, h in core.PALETTE]
        check(pal == dusk, "tools/sprites/core.py PALETTE is the 64 Dusk colours (%d)" % len(pal))
    except Exception as e:  # noqa: BLE001
        check(False, "tools/sprites/core.py PALETTE could not be read: %s" % e)

    # --- the swatch image ----------------------------------------------------
    if SWATCH.exists():
        im = Image.open(SWATCH).convert("RGBA")
        check(im.size == (8, 8), "the swatch is 8 x 8 (%dx%d)" % im.size)
        ok = im.size == (8, 8) and len(cur) == COUNT
        if ok:
            for i, (_n, rgb) in enumerate(cur):
                px = im.getpixel((i % 8, i // 8))
                if px != (rgb[0], rgb[1], rgb[2], 255):
                    ok = False
                    break
        check(ok, "the swatch holds the 64 palette colours in order")
    else:
        check(False, "assets/palette/corner_kingdoms.png is missing")

    # --- every PNG uses only the 64 colours, fully opaque -------------------
    allowed = np.array([c for _, c in dusk], dtype=np.uint8)
    if len(allowed) == COUNT:
        files = sorted(SPR.rglob("*.png")) + ([SWATCH] if SWATCH.exists() else [])
        bad = []
        for p in files:
            a = np.array(Image.open(p).convert("RGBA"))
            alpha = a[..., 3]
            semis = int(np.count_nonzero((alpha > 0) & (alpha < 255)))
            rgb = a[alpha > 0][:, :3]
            if len(rgb) == 0:
                continue
            # pack RGB into one int and compare against the palette's packed set
            packed = (rgb[:, 0].astype(np.int32) << 16) | (rgb[:, 1].astype(np.int32) << 8) | rgb[:, 2]
            ok_set = set(((allowed[:, 0].astype(np.int32) << 16)
                          | (allowed[:, 1].astype(np.int32) << 8) | allowed[:, 2]).tolist())
            uniq = np.unique(packed)
            off = [int(v) for v in uniq if int(v) not in ok_set]
            if off or semis:
                ex = ", ".join("#%06x" % v for v in off[:3])
                bad.append((p.relative_to(ROOT).as_posix(), len(off), semis, ex))
        print("sprites checked: %d" % len(files))
        check(not bad, "every sprite pixel is one of the 64 Dusk colours, fully opaque (%d bad files)" % len(bad))
        for (rel, n_off, n_semi, ex) in bad[:8]:
            print("      %s: %d off-palette (%s), %d semi-transparent" % (rel, n_off, ex, n_semi))
        if len(bad) > 8:
            print("      ... %d more" % (len(bad) - 8))

    print("palette check:", "FAIL" if fails else "PASS")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
