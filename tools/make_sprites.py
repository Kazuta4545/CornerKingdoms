"""Corner Kingdoms sprite generator - entry point.

Draws every sprite pixel by pixel from ONE shared 32-colour palette, so all art
stays consistent and crisp. All art here is original.

The drawing code lives in tools/sprites/ (core, ground, buildings, units,
trees, fx, ui, dungeon); see tools/sprites/README.md for where each sprite is
drawn. This file keeps the command line, the call order and the printed report.

Run from the project folder:
    python tools/make_sprites.py            (safe: never overwrites hand edits)
    python tools/make_sprites.py --force    (overwrite everything, hand edits too)
Writes:
    assets/palette/corner_kingdoms.gpl   (GIMP palette)
    assets/palette/corner_kingdoms.png   (swatch image, 8 x 8 colours, 1 px each)
    assets/sprites/...                   (see PROGRESS.md for the list)
Then checks that every PNG uses only palette colours.

Hand-edit protection (a sprite is SKIPPED, with a message, when either is true):
  1. Its path (relative to assets/sprites, e.g. buildings/house.png) is listed in
     tools/hand_edited.txt. Use this for sprites you paint in GIMP.
  2. The file on disk changed since this script last wrote it (it keeps a
     fingerprint of every file it writes in tools/sprite_hashes.json). This
     catches a GIMP edit you forgot to list.
--force ignores both and rewrites every sprite.
"""
from __future__ import annotations

import hashlib
import io
import json
import random
import sys
from pathlib import Path

from PIL import Image

from sprites.core import (
    BAYER4, C, CLEAR, Canvas, DARKER, E, FORCE, HAND_EDITED, HASHES, LIGHTER, LIT_EDGE_MAX, N,
    NAME_OF, PALETTE, PAL_DIR, RAMPS, RAMP_STEP, ROOT, S, SKIPPED, SPR, W, _HASH_DB, _blob,
    _flecks, _halve, _hand_edited, _mottle, _noise16, _sha1, check_palette, finish,
    finish_unit, rows_to, write_palette, write_png,
)
from sprites.ground import (
    BIOMES, DECOR, RICH_GROUND, _bevel_cells, _cell_map, _crack, _ground, _ground_detail,
    _obstacle, _put, _rich_ground, _rich_obstacle, _ripple, grass_base, make_biome_decor,
    make_biome_ground, make_biome_liquid, make_biome_rocks, make_biome_shores, make_biomes,
    make_caves, make_pond_shores, make_roads, make_terrain, make_water, tuft,
)
from sprites.fx import (
    BANNER_DATA, BANNER_ICONS, BUILD_DUST, DESTRUCTIBLE, EMBER, GLINT, HIT_DUST, LEAF, LOOPS,
    LOOP_KEY, PUFF, SNOW, SPARK, TUFT_BASE, TUFT_BLADES, _banner_cfg, _banner_cloth,
    flash_frames, flash_of, make_ambience, make_arrows, make_banner, make_bolts,
    make_building_flash, make_carry_items, make_impacts, make_loops, make_smoke,
)
from sprites.trees import (
    OBJECTS, _obj_barrel, _obj_crate, _obj_door, _obj_rock, make_objects, make_trees,
)
from sprites.buildings import (
    YARD_PAD_X, YARD_PAD_Y, YARD_RESOURCES, _camp_hall, _log, _mound, make_archery_range,
    make_barracks, make_farm, make_house, make_keep, make_manor, make_market, make_monument,
    make_quarry, make_research, make_store_piles, make_storehouse, make_storehouse_yard,
    make_watchtower, make_woodcutter,
)
from sprites.walls import WALL_STYLES, _wall_arm_ew, _wall_arm_ns, _wall_post, make_walls
from sprites.sites import _brace, _dirt, _ladder, _plank, _pole, _scaffold, _slab, make_sites
from sprites.units import (
    CAMP_UNIT_KEYS, PEOPLE_ICONS, UNIT_ROWS, WOLF_FORMS, WOLF_LOOK, WOLF_LOOKS, _WOLF_CURL,
    _WOLF_CURL_TIP, _WOLF_HEAVY, _WOLF_LEAN, _WOLF_LEGS, _WOLF_STRIPES, _wolf_den,
    _wolf_spirit, make_camp_units, make_people, make_unit_flash, make_units, make_villagers,
    make_wolf, wolf_frame,
)
from sprites.ui import (
    DIGITS, TECH_ICONS, VILLAGE_ICONS, icon, make_army_icons, make_demolish_icon, make_digits,
    make_flag_icon, make_icons, make_minimap_frame, make_rts, make_selection_marker,
    make_shop_frame, make_tech_icons, make_toolbar_icons, make_train_icons, make_ui,
    make_village, make_village_icons,
)
from sprites.dungeon import (
    DUNGEON_ROWS, _boss, _door, _floor_tile, _line, make_boss, make_dungeon,
    make_dungeon_flash, make_dungeon_icons, make_dungeon_props, make_dungeon_tiles,
    make_dungeon_units,
)
from sprites.ruins import make_ruins


def main(argv):
    args = [a for a in argv[1:] if not a.startswith("--")]
    only = args[0] if args else "all"
    write_palette()
    files = []
    if only in ("all", "farm"):
        files += [make_farm(0), make_farm(1)]
    if only == "all":
        files += make_terrain()
        files += make_water()
        files += [make_house(), make_storehouse(), make_woodcutter(), make_quarry(), make_market(),
                  make_manor(), make_watchtower()]
        files += [make_storehouse_yard()] + make_store_piles() + make_carry_items()
        files += make_pond_shores()
        files += make_roads()
        files += make_smoke()
        files += make_villagers()
        files += make_icons()
        files += make_ui()
        files += make_rts()
        files += make_dungeon()
        files += make_research()
        files += make_walls()
        files += make_toolbar_icons(["house", "farm", "storehouse", "storehouse_yard", "woodcutter", "quarry",
                                     "market", "manor", "road", "pond", "keep", "barracks", "archery_range", "research",
                                     "wall", "stone_wall", "gate", "watchtower", "monument"])
        files += make_building_flash(DESTRUCTIBLE)
        files += make_biomes()
        files += make_objects()
        files += make_trees()
        files += make_tech_icons()
        files += make_people()
        files += make_monument()
    if only in ("all", "banner"):
        files += make_banner()
    if only in ("all", "village"):
        files += make_village()
    if only in ("all", "ambience"):
        files += make_ambience()
        files += make_loops()
    if only in ("all", "wolf"):
        files += make_wolf()
    if only in ("all", "sites"):
        files += make_sites()
    if only in ("all", "ruins"):
        files += make_ruins()

    if only in ("all", "normals"):
        # Dusk B-lights: the *_n.png normal maps under assets/sprites_n, read
        # only by the Full Lights level (tools/sprites/normals.py). They are
        # not palette art and not in the hash DB.
        from sprites.normals import write_normals
        written = write_normals()
        print(f"normals: {len(written)} normal maps -> assets/sprites_n/")
    HASHES.write_text(json.dumps(_HASH_DB, indent=1, sort_keys=True) + "\n", encoding="utf-8",
                      newline="\n")
    print(f"palette: {len(PALETTE)} colours -> assets/palette/corner_kingdoms.gpl")
    ok = check_palette(files)
    for s in SKIPPED:
        print("  SKIPPED (kept your version):", s)
    print("palette check:", "PASS" if ok else "FAIL")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
