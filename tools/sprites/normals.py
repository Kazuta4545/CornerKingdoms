"""Dusk B-lights: normal maps for the real 2D lights ("*_n.png").

The Full Lights level gives the world real PointLight2D lights and swaps the
cached sprite textures for CanvasTexture pairs (diffuse + normal, scripts/
tex_cache.gd). The normal maps are made here, from the sprite's own pixels:
a bevel from the silhouette (the alpha edge, the same idea the light probe
measured) plus roof-slope hints on the buildings (the upper half of a
building's opaque box tilts like a gable: away from the ridge in the middle
and up along the top).

They are written next to nothing the palette check reads: output goes to
assets/sprites_n/<same path>_n.png (normal maps are not palette art, so
assets/sprites stays palette-checked only). Values are OpenGL convention
(R = +x right, G = +y up, B = +z out), packed 0..255.

    python tools/make_sprites.py normals      (or "all", which runs it last)
    python tools/make_sprites.py normals --list   (print the files only)
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageOps

from . import core

SPR = core.SPR
OUT = core.ROOT / "assets" / "sprites_n"
# Which sprites get a normal map: the world sprites the lights shine on.
DIRS = ("buildings", "objects", "units")
# Building sprites get the gable roof hint on the top share of their box.
ROOF_DIRS = ("buildings",)
ROOF_SHARE = 0.5
ROOF_BLEND = 0.6


def bevel_alpha(alpha: np.ndarray) -> np.ndarray:
    """Normal xyz (float, z out) from the silhouette: the alpha gradient."""
    a = alpha.astype(np.float32) / 255.0
    dx = np.zeros_like(a)
    dy = np.zeros_like(a)
    dx[:, 1:-1] = a[:, 2:] - a[:, :-2]
    dy[1:-1, :] = a[2:, :] - a[:-2, :]
    # Normal x = -dh/dx, normal y (up) = +dh/dy_img, z = 1; stronger on hard edges.
    nx = -dx * 4.0
    ny = dy * 4.0
    nz = np.ones_like(a)
    n = np.stack([nx, ny, nz], axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n


def roof_hint(shape, alpha: np.ndarray) -> np.ndarray:
    """A gable over the top share of the sprite's opaque box: the ridge runs
    down the middle column, the two slopes face away from it and up."""
    h, w = shape
    ys, xs = np.nonzero(alpha > 0)
    n = np.zeros((h, w, 3), dtype=np.float32)
    n[..., 2] = 1.0
    if len(xs) == 0:
        return n
    y0, y1 = int(ys.min()), int(ys.max())
    x0, x1 = int(xs.min()), int(xs.max())
    cx = (x0 + x1) / 2.0
    half = max((x1 - x0) / 2.0, 1.0)
    span = max((y1 - y0) * ROOF_SHARE, 1.0)
    gy = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    gx = (np.arange(w, dtype=np.float32)[None, :] - cx) / half
    slope = np.clip(gx * 0.9, -1.0, 1.0)
    in_roof = ((np.arange(h, dtype=np.float32)[:, None] - y0) < span)
    n[..., 0] = np.where(in_roof, slope, 0.0)
    n[..., 1] = np.where(in_roof, -0.45, 0.0)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n


def normal_of(img: Image.Image, roof: bool) -> Image.Image:
    rgba = img.convert("RGBA")
    arr = np.array(rgba)
    alpha = arr[..., 3]
    n = bevel_alpha(alpha)
    if roof:
        r = roof_hint(alpha.shape, alpha)
        masks = (alpha > 0)[..., None].astype(np.float32)
        blend = n * (1.0 - ROOF_BLEND) + r * ROOF_BLEND
        blend /= np.linalg.norm(blend, axis=-1, keepdims=True)
        n = np.where(masks > 0.5, blend, n)
    out = np.empty_like(arr)
    out[..., 0] = np.clip(np.rint((n[..., 0] * 0.5 + 0.5) * 255.0), 0, 255).astype(np.uint8)
    out[..., 1] = np.clip(np.rint((n[..., 1] * 0.5 + 0.5) * 255.0), 0, 255).astype(np.uint8)
    out[..., 2] = np.clip(np.rint((n[..., 2] * 0.5 + 0.5) * 255.0), 0, 255).astype(np.uint8)
    out[..., 3] = 255
    return Image.fromarray(out, "RGBA")


def normal_rel(rel: str) -> str:
    """The normal map's path under assets/sprites_n for a sprite path under assets/sprites."""
    p = Path(rel)
    return p.with_name(p.stem + "_n.png").as_posix()


def write_normals(only_list: bool = False) -> list[Path]:
    out: list[Path] = []
    for d in DIRS:
        base = SPR / d
        if not base.is_dir():
            continue
        for p in sorted(base.rglob("*.png")):
            rel = p.relative_to(SPR).as_posix()
            dst = OUT / normal_rel(rel)
            out.append(dst)
            if only_list:
                continue
            img = Image.open(p)
            nm = normal_of(img, d in ROOF_DIRS)
            dst.parent.mkdir(parents=True, exist_ok=True)
            buf = __import__("io").BytesIO()
            nm.save(buf, format="PNG")
            dst.write_bytes(buf.getvalue())
    return out


def main(argv: list[str]) -> int:
    only_list = "--list" in argv
    files = write_normals(only_list)
    for f in files:
        print("  %s %s" % ("would write" if only_list else "wrote",
                           f.relative_to(core.ROOT).as_posix()))
    print("normals:", len(files), "files")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
