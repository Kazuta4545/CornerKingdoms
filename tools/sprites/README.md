# tools/sprites - the Corner Kingdoms sprite maker, by module

`tools/make_sprites.py` is the entry point (same command line, call order and
printed report as before the split). The drawing code lives here, one module
per area of art, so art jobs can work in parallel without touching one file.
Everything is drawn with the shared 32-colour palette (`core.py`) in the same
pixel-by-pixel code as before; `tools/check_sprites_identical.py` proves every
PNG stays byte-identical.

Modules: `core.py` (palette, Canvas, PNG writer, shared helpers, hash and
hand-edit logic), `ground.py` (terrain, water, shores, roads, caves, biomes),
`buildings.py` (buildings, yard and piles, camp hall), `walls.py` (wall styles
and `make_walls`), `sites.py` (building sites and scaffolds), `units.py`
(villagers, town and camp units, people icons, hit flashes, wolf and Den),
`trees.py` (trees, objects), `fx.py` (smoke, impacts, arrows, bolts, flashes,
carry items, banner, ambience, loops), `ui.py` (icons, UI, toolbar / tech /
village / army / train icons, shop frame, selection marker, `make_rts`,
`make_village`), `dungeon.py` (cave dungeon art), `ruins.py` (the Dusk
C-ruins' 3 x 3 ruin sprites and their night glow, `make_ruins`).

## Where each sprite is drawn

| Output (under `assets/sprites/` unless noted) | Module | Functions |
| --- | --- | --- |
| `assets/palette/corner_kingdoms.gpl`, `.png` | core | `write_palette` |
| `terrain/grass_*.png`, `terrain/grass_base` | ground | `make_terrain` (`grass_base`, `tuft`) |
| `terrain/water_*.png` | ground | `make_water` |
| `buildings/pond_*.png` | ground | `make_pond_shores` |
| `buildings/road_*.png` | ground | `make_roads` |
| `buildings/cave.png`, `buildings/cave_cleared.png` | ground | `make_caves` |
| `terrain/<biome>/ground_*.png`, `liquid_*.png`, `shore_*.png`, `rock_1..3.png`, `decor_1..6.png` | ground | `make_biomes` (`make_biome_ground`, `make_biome_liquid`, `make_biome_shores`, `make_biome_rocks`, `make_biome_decor`) |
| `terrain/<biome>/dither_1..14.png`, `seam_1..14.png`, `hollow_1..2.png`, `bones_1..2.png` (volcanic only) | ground | `make_biome_edges` (`_band`, `_hollow`, `_bones`) — Dusk C-ground seam dither bands, hollow fog, ash-land bones |
| `terrain/decor_1..6.png`, `terrain/seam_1..14.png`, `terrain/hollow_1..2.png` (meadow; its rock dither is `terrain/mountain/dither_*`) | ground | `make_meadow_extras` (called by `make_biomes`) |
| `buildings/farm*.png` | buildings | `make_farm` |
| `buildings/house.png` | buildings | `make_house` |
| `buildings/storehouse.png` | buildings | `make_storehouse` |
| `buildings/watchtower.png` | buildings | `make_watchtower` |
| `buildings/woodcutter.png` | buildings | `make_woodcutter` |
| `buildings/quarry.png` | buildings | `make_quarry` |
| `buildings/market.png` | buildings | `make_market` |
| `buildings/manor.png` | buildings | `make_manor` |
| `buildings/keep.png` | buildings | `make_keep` |
| `buildings/barracks.png` | buildings | `make_barracks` |
| `buildings/archery_range.png` | buildings | `make_archery_range` |
| `buildings/<wall style>_<mask>.png` | walls | `make_walls` |
| `buildings/research*.png` | buildings | `make_research` |
| `buildings/monument*.png` | buildings | `make_monument` |
| `buildings/storehouse_yard.png` | buildings | `make_storehouse_yard` |
| `piles/<res>_<n>.png` | buildings | `make_store_piles` |
| `buildings/site_*.png` | sites | `make_sites` |
| `fx/villager_*.png` (walkers) | units | `make_villagers` |
| `units/<town unit>_*.png` | units | `make_units` |
| `units/<camp guard>_*.png` | units | `make_camp_units` |
| `units/<unit>_*_w.png` (hit flashes) | units | `make_unit_flash` |
| `ui/person_*.png` (people icons) | units | `make_people` |
| `units/wolf_*.png`, `units/wolf_{frost,night}_*.png` | units | `make_wolf` (`wolf_frame`) |
| `buildings/wolf_den*.png` | units | `make_wolf` (`_wolf_den`) |
| `objects/tree_*.png` (standing, young, sapling, stump; Dusk C-ground: `tree_twisted`, `tree_bare`, `tree_pine_snow`, each with its `_w`) | trees | `make_trees` (`_tree_twisted`, `_tree_bare`, `_tree_pine_snow`) |
| `objects/{rock,crate,barrel,door}_*.png` | trees | `make_objects` |
| `fx/smoke_*.png` | fx | `make_smoke` |
| `fx/arrow_*.png` | fx | `make_arrows` |
| `fx/bolt_*.png` | fx | `make_bolts` |
| `fx/spark_*.png`, `hit_dust_*`, `puff_*`, `build_dust_*` | fx | `make_impacts` |
| `buildings/<id>_w.png` (hit flashes) | fx | `make_building_flash` and `make_research` / `make_monument` / `make_wolf` |
| `fx/carry_*.png` | fx | `make_carry_items` |
| `fx/banner_*.png` | fx | `make_banner` |
| `fx/leaf_*`, `snow_*`, `ember_*`, `glint_*`, `terrain/tuft_*` | fx | `make_ambience` |
| `loops/*.png`, `loops/atlas.json` | fx | `make_loops` |
| `ui/icon_*.png`, `icons/*.png` (base icons) | ui | `make_icons` (`icon`) |
| `ui/*.png` (chrome, minimap frame, digits, army icons, flag, shop frame) | ui | `make_ui`, `make_minimap_frame`, `make_digits`, `make_army_icons`, `make_flag_icon`, `make_shop_frame` |
| `icons/{building}.png` (toolbar icons) | ui | `make_toolbar_icons` |
| `icons/{tech}.png` | ui | `make_tech_icons` |
| `ui/village_*.png` | ui | `make_village_icons` |
| `icons/{village}.png`, `fx/camp_hall*`, `ui/village_*` (bundle) | ui | `make_village` |
| `fx/select.png`, `fx/target.png` | ui | `make_selection_marker` |
| `icons/demolish.png` | ui | `make_demolish_icon` |
| `icons/{unit}.png` (train icons) | ui | `make_train_icons` |
| the RTS bundle (`make_rts`) | ui | `make_rts` |
| `dungeon/floor_*`, `stairs`, `wall_*` | dungeon | `make_dungeon_tiles` |
| `dungeon/door_*`, `torch_*`, `blood_*` | dungeon | `make_dungeon_props` |
| `units/<dungeon unit>_*.png` | dungeon | `make_dungeon_units` |
| `units/boss_*.png` | dungeon | `make_boss` |
| `icons/leave.png`, `icons/town_view.png`, `ui/view_toggle.png` | dungeon | `make_dungeon_icons` |
| the dungeon bundle (`make_dungeon`) | dungeon | `make_dungeon` |
| `ruins/ruin_a.png`, `ruins/ruin_b.png`, `ruins/ruin_glow.png` | ruins | `make_ruins` |
| `buildings/camp_hall*.png` | buildings + ui | `_camp_hall`, written by `make_village` |

## Shared state (do not duplicate)

`core.py` owns `PALETTE` / `C`, `Canvas`, `write_png`, `finish`, `finish_unit`,
`rows_to`, `_halve`, `_noise16`, `_mottle`, `_flecks`, `_blob`, the neighbour
mask bits `N, E, S, W`, `write_palette`, `check_palette`, and the hand-edit
guards `FORCE`, `SKIPPED`, `_HASH_DB`, `HAND_EDITED`, `HASHES`, `ROOT`, `SPR`,
`PAL_DIR`. Every random generator is created inside the function that uses it
(`random.Random(seed)`), so there is no shared RNG; the only state carried
between calls is `_HASH_DB` / `SKIPPED` in `core.py`.

## Checking a change

    python tools/check_sprites_identical.py

runs `tools/make_sprites.py` into the real folders and compares the sha256 of
every file under `assets/sprites/`, `assets/palette/` and
`tools/sprite_hashes.json` with `tools/sprite_hashes_before.txt`.

## Normal maps (Dusk B-lights)

`normals.py` makes the `*_n.png` normal maps the Full Lights level reads
(`scripts/tex_cache.gd` wraps each building / tree / rock / unit sprite in a
CanvasTexture with its normal map). They are written under
`assets/sprites_n/<same path>_n.png` (NOT under `assets/sprites`, which the
palette check keeps palette-only; normal maps are not palette art and are not
in `sprite_hashes.json`). One bevel from the silhouette alpha, plus a gable
roof slope over the top half of every building sprite.

    python tools/make_sprites.py normals     (also runs last in "all")
    python tools/make_sprites.py normals --list
