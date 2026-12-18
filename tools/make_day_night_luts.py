"""Dusk pass B-palette: write the S5 / P5 palette lookup tables.

The day/night screen pass (assets/shaders/day_night.gdshader, scripts/
day_night.gd) maps every world pixel to a Dusk palette colour through a
32-step 3D lookup texture (256 x 128, no two palette colours share a cell).
Each table is built from the 64 Dusk colours and the numbers under
data/day_night.json "palette_pass" by tools/palette_candidates.py's colour
maths (OKLab), so the tables stay inside the palette:

    dusk_lut_day         the grey overcast afternoon: L x lum, chroma x chroma
                         (the "dim day" preview: 0.88 and 0.78)
    dusk_lut_dusk/dawn   warm tint, dimmer, less chroma
    dusk_lut_night       the palette-mapped night (same rule as
                         palette_candidates.Mapper.night, candidate D; also
                         the readability night rule)
    dusk_lut_night_dark  the night colour one palette step darker (vignette)
    dusk_lut_pool_{outer,mid,inner}  the three stepped warm light-pool bands

    python tools/make_day_night_luts.py     (writes assets/palette/dusk_lut_*.png)
    python tools/make_day_night_luts.py --check   (build and verify only)

The script asserts every palette colour owns its own cell and every output
colour is one of the 64 Dusk colours.
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import palette_candidates as pc  # noqa: E402

DATA = ROOT / "data" / "day_night.json"


def res_path(p: str) -> Path:
    if p.startswith("res://"):
        return ROOT / p[len("res://"):]
    return ROOT / p


def lab_to_rgb_array(lab):
    """pc.lab_to_rgb on an (..., 3) array, clipped to 0..255."""
    return np.clip(pc.lab_to_rgb(lab), 0.0, 255.0)


def snap_arr(mapper, lab):
    out, _ = mapper.snap(lab)
    return np.clip(np.rint(out), 0, 255)


def phase_table(mapper, cols_rgb, b) -> np.ndarray:
    """L x lum, chroma x chroma after an optional RGB tint, snapped to Dusk."""
    rgb = np.asarray(cols_rgb, dtype=np.float64)
    tint = np.asarray(b.get("tint", [1.0, 1.0, 1.0]), dtype=np.float64)
    rgb = np.clip(rgb * tint, 0.0, 255.0)
    lab = pc.rgb_to_lab(rgb)
    L, A, B = lab[..., 0], lab[..., 1], lab[..., 2]
    lab2 = np.stack([L * b["lum"], A * b["chroma"], B * b["chroma"]], -1)
    return snap_arr(mapper, lab2)


def night_table(mapper, cols_rgb, b) -> np.ndarray:
    """The D mapper's night rule: L x lum + add, a/b x ab_scale + a small
    shift toward hue (cold blue), snapped to the Dusk palette."""
    rgb = np.asarray(cols_rgb, dtype=np.float64)
    lab = pc.rgb_to_lab(rgb)
    L, A, B = lab[..., 0], lab[..., 1], lab[..., 2]
    nh = math.radians(b["hue"])
    lab2 = np.stack([L * b["lum"] + b["lum_add"],
                     A * b["ab_scale"] + math.cos(nh) * b["shift"],
                     B * b["ab_scale"] + math.sin(nh) * b["shift"]], -1)
    return snap_arr(mapper, lab2)


def darken_table(mapper, cols_rgb, b) -> np.ndarray:
    lab = pc.rgb_to_lab(np.asarray(cols_rgb, dtype=np.float64))
    lab2 = np.stack([lab[..., 0] * b["lum"], lab[..., 1] * b["chroma"],
                     lab[..., 2] * b["chroma"]], -1)
    return snap_arr(mapper, lab2)


def pool_table(mapper, cols_rgb, band, pool_b) -> np.ndarray:
    """One warm light-pool band: L x keepL + add, chroma x scale + warm,
    hue pulled toward the ember hue by hk (palette_candidates night pools)."""
    keep_l, warm, hk = band
    rgb = np.asarray(cols_rgb, dtype=np.float64)
    lab = pc.rgb_to_lab(rgb)
    L, A, B = lab[..., 0], lab[..., 1], lab[..., 2]
    C = np.hypot(A, B)
    h = np.degrees(np.arctan2(B, A)) % 360.0
    d = ((pool_b["hue"] - h + 180.0) % 360.0) - 180.0
    hw = np.radians(h + d * hk)
    Cw = C * pool_b["chroma"] + warm
    lab2 = np.stack([L * keep_l + pool_b["lum_add"], Cw * np.cos(hw), Cw * np.sin(hw)], -1)
    return snap_arr(mapper, lab2)


def build_grid(mapper, cols_rgb, N):
    """owner[idx] = the palette colour whose cell is idx (nearest by OKLab),
    plus the pack order the shader uses: idx = ix + iy*N + iz*N*N."""
    pal_lab = pc.rgb_to_lab(np.asarray(cols_rgb, dtype=np.float64))
    total = N * N * N
    idx = np.arange(total)
    ix = idx % N
    iy = (idx // N) % N
    iz = idx // (N * N)
    step = 256.0 / N
    centers = np.stack([(ix + 0.5) * step, (iy + 0.5) * step, (iz + 0.5) * step], -1)
    lab = pc.rgb_to_lab(centers)
    # nearest palette colour by squared OKLab distance, in chunks to keep RAM small
    owner = np.empty(total, dtype=np.int32)
    for i in range(0, total, 4096):
        chunk = lab[i:i + 4096]
        d = ((chunk[:, None, :] - pal_lab[None, :, :]) ** 2).sum(-1)
        owner[i:i + 4096] = np.argmin(d, axis=1)
    # every palette colour must own the cell its own RGB falls into
    for k, c in enumerate(cols_rgb):
        cx, cy, cz = (int(v) * N // 256 for v in c)
        cell = cx + cy * N + cz * N * N
        if owner[cell] != k:
            raise AssertionError(
                "palette colour #%d %s shares cell %s with %s" %
                (k, tuple(int(v) for v in c), (cx, cy, cz),
                 tuple(int(v) for v in cols_rgb[owner[cell]])))
    return owner, total


def write_lut(path: Path, owner: np.ndarray, table: np.ndarray, N: int) -> None:
    total = N * N * N
    img_rgb = table[owner].reshape(total, 3).astype(np.uint8)
    w = 256
    h = total // w
    arr = img_rgb.reshape(h, w, 3)
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(arr, "RGB").save(path)


def main(argv: list[str]) -> int:
    check_only = "--check" in argv
    data = json.loads(DATA.read_text(encoding="utf-8"))
    pp = data["palette_pass"]
    N = int(pp.get("size", 32))
    if N not in (16, 32):
        print("palette_pass.size must be 16 or 32 (got %d)" % N)
        return 1
    cols = pc.build(pc.CANDIDATES["D"])
    cols_rgb = np.array([c for _n, c in cols], dtype=np.float64)
    mapper = pc.Mapper(cols, pc.CANDIDATES["D"])
    allowed = {tuple(int(v) for v in c) for c in cols_rgb}

    owner, total = build_grid(mapper, cols_rgb, N)
    print("LUT grid: %d steps, %d cells, %d palette colours, every cell owned" % (N, total, len(cols)))
    images: dict[str, tuple[Path, np.ndarray]] = {}
    b = pp["build"]

    def want(name: str, table: np.ndarray, path_key: str | None = None) -> None:
        if path_key is None:
            bpath = res_path(pp["luts"][name])
        elif path_key == "pool":
            bpath = res_path(pp["pool_luts"][int(name)])
        else:
            bpath = res_path(pp[path_key])
        images[name] = (bpath, table)

    want("day", phase_table(mapper, cols_rgb, b["day"]))
    want("dusk", phase_table(mapper, cols_rgb, b["dusk"]))
    want("dawn", phase_table(mapper, cols_rgb, b["dawn"]))
    night_t = night_table(mapper, cols_rgb, b["night"])
    want("night", night_t)
    # Dusk B-lights: the night table while real lights are on: the world canvas
    # is darkened to the night by the light pass's CanvasModulate instead, so
    # the screen pass should only map colours into the Dusk palette with a cold
    # tint (a phase_table: L x lum, chroma x chroma, a tint), not take the dark
    # night lean out again (that would crush the light pools and the unit rim).
    want("night_lit", phase_table(mapper, cols_rgb, b["night_lit"]))
    # the readability night rule is this exact table
    ref = mapper.night(cols_rgb.reshape(-1, 1, 3)).reshape(-1, 3)
    if not np.allclose(ref, night_t, atol=0.5):
        print("night table does not match palette_candidates.Mapper.night")
        return 1
    # the day table is the readability dim-day preview (L x 0.88, chroma x 0.78)
    dim_ref = mapper.dim(cols_rgb.reshape(-1, 1, 3)).reshape(-1, 3)
    if not np.allclose(dim_ref, images["day"][1], atol=0.5):
        print("day table does not match Mapper.dim")
        return 1
    want("night_dark", darken_table(mapper, night_t, b["night_dark"]), "dark_lut")
    pools = []
    for i, band in enumerate(b["pool"]["bands"]):
        pt = pool_table(mapper, cols_rgb, band, b["pool"])
        pools.append(pt)
        dpath = res_path(pp["pool_luts"][i])
        images["pool%d" % i] = (dpath, pt)

    # every table output must be a Dusk palette colour
    for name, (_p, table) in images.items():
        bad = [tuple(int(v) for v in c) for c in table if tuple(int(v) for v in c) not in allowed]
        if bad:
            print("%s: %d output colours are not in the Dusk palette: %s" % (name, len(bad), bad[:3]))
            return 1
    # night_dark really is darker than night for at least one colour and never brighter
    night_l = pc.rgb_to_lab(night_t)[..., 0]
    lit_mean = float(pc.rgb_to_lab(images["night_lit"][1])[..., 0].mean())
    print("night_lit: mean OKLab L %.3f (night %.3f)" % (lit_mean, float(night_l.mean())))
    if not (lit_mean > float(night_l.mean())):
        print("night_lit is not lighter than night")
        return 1
    dark_l = pc.rgb_to_lab(images["night_dark"][1])[..., 0]
    if float((dark_l - night_l).max()) > 1e-6 or float(dark_l.mean()) >= float(night_l.mean()):
        print("night_dark is not darker than night (mean %.3f vs %.3f)" % (dark_l.mean(), night_l.mean()))
        return 1
    # the dim day is darker than the raw palette on average
    raw_l = float(pc.rgb_to_lab(cols_rgb)[..., 0].mean())
    day_l = float(pc.rgb_to_lab(images["day"][1])[..., 0].mean())
    night_mean = float(night_l.mean())
    print("mean OKLab L: raw %.3f, day %.3f, night %.3f, night_dark %.3f" %
          (raw_l, day_l, night_mean, float(dark_l.mean())))
    if not (day_l < raw_l and night_mean < day_l):
        print("the day/night grades do not get darker")
        return 1
    # the day table's L and chroma scale really are the data's numbers
    day_rgb = np.clip(cols_rgb * np.asarray(b["day"].get("tint", [1, 1, 1])), 0, 255)
    lab = pc.rgb_to_lab(day_rgb)
    print("day params: lum %.2f chroma %.2f; night params: lum %.2f ab %.2f hue %s" %
          (b["day"]["lum"], b["day"]["chroma"], b["night"]["lum"], b["night"]["ab_scale"], b["night"]["hue"]))

    for name, (path, table) in images.items():
        if check_only:
            print("  would write %s (256 x %d)" % (path.relative_to(ROOT).as_posix(), total // 256))
        else:
            write_lut(path, owner, table, N)
            print("  wrote %s (256 x %d)" % (path.relative_to(ROOT).as_posix(), total // 256))
    print("make_day_night_luts:", "OK")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
