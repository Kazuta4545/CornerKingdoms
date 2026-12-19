"""Dusk pass B-palette: remap the PNGs the sprite maker does not write.

tools/make_sprites.py writes its sprites into the Dusk palette itself; a few
PNGs under assets/sprites are not in tools/sprite_hashes.json (not written by
the maker): the three storehouse size mockups (tools/make_storehouse_sizes.py).
This script maps them from the old 32-colour palette to the Dusk palette with
the same Mapper the candidates used (tools/palette_candidates.py, candidate D
"Cold Hollow": an exact old palette colour goes to its Dusk value by name, any
off-palette blend is graded and snapped into the Dusk palette).

    python tools/remap_to_dusk.py           (dry run: changes nothing)
    python tools/remap_to_dusk.py --write   (writes the remapped PNGs)

Hand-edited sprites (tools/hand_edited.txt) are listed and left alone: the
orchestrator maps those by hand with palette_candidates.Mapper.day.
"""
from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import palette_candidates as pc  # noqa: E402

SPR = ROOT / "assets" / "sprites"
HASH_DB = ROOT / "tools" / "sprite_hashes.json"
HAND_LIST = ROOT / "tools" / "hand_edited.txt"


def hand_edited() -> set[str]:
    out: set[str] = set()
    if HAND_LIST.exists():
        for line in HAND_LIST.read_text(encoding="utf-8").splitlines():
            line = line.split("#", 1)[0].strip().replace("\\", "/")
            if line:
                out.add(line)
    return out


def unmade_pngs() -> list[Path]:
    import json
    db = json.loads(HASH_DB.read_text(encoding="utf-8")) if HASH_DB.exists() else {}
    out = []
    for p in sorted(SPR.rglob("*.png")):
        rel = p.relative_to(SPR).as_posix()
        if rel not in db:
            out.append(p)
    return out


def main(argv: list[str]) -> int:
    write = "--write" in argv
    cfg = pc.CANDIDATES["D"]
    cols = pc.build(cfg)
    mapper = pc.Mapper(cols, cfg)
    allowed = {tuple(c) for _n, c in cols}
    hand = hand_edited()
    files = unmade_pngs()
    print("PNGs under assets/sprites that are NOT in tools/sprite_hashes.json:", len(files))
    bad = 0
    for p in files:
        rel = p.relative_to(SPR).as_posix()
        if rel in hand:
            print(f"  {rel}: listed in tools/hand_edited.txt, left for the orchestrator")
            continue
        im = Image.open(p).convert("RGBA")
        a = np.array(im)
        rgb = a[..., :3]
        alpha = a[..., 3]
        flat = rgb.reshape(-1, 1, 3)
        mapped = mapper.day(flat).reshape(rgb.shape).astype(np.uint8)
        changed = int(np.count_nonzero(np.any(mapped != rgb, axis=-1)))
        out_cols = {tuple(int(v) for v in c) for c in mapped.reshape(-1, 3)[alpha.reshape(-1) > 0]}
        off = out_cols - allowed
        semi = int(np.count_nonzero((alpha > 0) & (alpha < 255)))
        print(f"  {rel}: {im.width}x{im.height}, {len(np.unique(rgb.reshape(-1, 3), axis=0))} colours, "
              f"{changed} pixels change, {len(out_cols)} colours after, "
              f"{'off-palette ' + str(len(off)) if off else 'all Dusk palette'}, "
              f"{'semi-transparent ' + str(semi) if semi else 'opaque'}")
        if off or semi:
            bad += 1
            continue
        if write:
            Image.fromarray(np.dstack([mapped, alpha]).astype(np.uint8), "RGBA").save(p)
            print(f"    wrote {p.relative_to(ROOT).as_posix()}")
    if bad:
        print("remap_to_dusk: FAIL (%d files would not be in the Dusk palette)" % bad)
        return 1
    if not write:
        print("dry run: nothing written (add --write to remap)")
    else:
        print("remap_to_dusk: wrote %d files" % sum(1 for p in files if p.relative_to(SPR).as_posix() not in hand))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
