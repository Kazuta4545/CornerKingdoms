# The map editor — a FinalAlert-style tool for Corner Kingdoms

Jamie (2026-12-09): "can you make a map building tool similar to FinalAlert 2 YR but
for corner kingdoms". FinalAlert 2 is a separate Windows program that edits RA2/YR
map files: a big tile canvas, a palette of terrain and objects, an inspector, and
save-load-new. This plan is the same idea, scoped to what a Corner Kingdoms map
actually is.

## What a map is (checked, not guessed)

One JSON file in `data/maps/<id>.json`, listed in `data/maps/maps.json`, read by
`scripts/map_catalog.gd`:

- `id`, `name`, `biome` (one of the 12 in `data/biomes.json`), `info`
- `start_camera_tile` — where the Keep goes (it needs a clear 3 x 3)
- `water` / `obstacles` — rectangles `[x, y, w, h]` in tiles (48 x 64 map since 2026-12-09)
- `caves` — `{id, name, tile, waves, spawn_radius, leash_radius, reward, dungeon, dungeon_name}`;
  `dungeon` is one of the 3 layouts in `data/dungeons.json` (hollow, den, pit)
- `objects` — `{type, tile}`; the 4 types in `data/objects.json` (rock, crate, barrel, door)

So the editor's job is small and exact: paint two kinds of terrain, place caves with
their numbers, place objects, set the start, pick a biome, and write a file the game
already knows how to load. No new runtime format, no converter.

## Shape of the tool

A Godot scene **in the same project**, so it draws with the game's own tile art and
validates against the game's own data files:

- `scenes/map_editor.tscn` + `scripts/map_editor/*` — launched by `tools/edit_maps.sh`
  (`godot --path . res://scenes/map_editor.tscn`), never by the player's start screen.
- Canvas: the real biome ground, water and rock art at 1x/2x/3x, a grid, caves and
  objects drawn with the game's own sprites, the Keep footprint outlined at the start.
- Palette (left): Water, Rock, Erase, Cave, Object ▸ rock/crate/barrel/door, Start.
- Inspector (right): map (id, name, biome, info), the selected cave's numbers, the
  objects list, and the live `problems()` list — clicking a problem scrolls to its tile.
- Bar: New, Open ▸ the map files in data/maps (3 played maps + the `greycrag_pass` test fixture), Save, Save as, Undo, Redo, Play, and
  "Add to New game list" (writes `maps.json`).
- `Play` sets `MapCatalog.pending_new` and reloads into `main.tscn`: testing a map is
  the real game, not a preview approximation.

## Stages (one session each)

| # | Stage | Files | Test |
|---|---|---|---|
| 1 | **The document** (done 2026-12-09): load/save/edit/undo/validate in memory, no window | `scripts/map_editor/map_doc.gd` | `tests/test_map_doc.gd` |
| 2 | The window opens: scene, canvas at 1x-3x, pan, grid, real tiles, the bar, Open/Save wired | `scenes/map_editor.tscn`, `scripts/map_editor/editor_app.gd`, `editor_view.gd` | `tests/test_map_editor_ui.gd` — **done 2026-12-13** (104 checks) |
| 3 | Painting: drag a rect of water/rock, erase, cave/object/start placement via the palette | `editor_app.gd`, `editor_view.gd` | same file, paint section — **done 2026-12-13** (267 checks; MapDoc `paint_terrain`, `erase_rect`) |
| 4 | The inspector: cave numbers, objects list, map meta, the problems list jumps to its tile | `editor_panel.gd` | same file, inspector section — **done 2026-12-13** (496 checks; MapDoc `problem_list`; window 1268 x 1064) |
| 5 | Ship it to the game: Play, Add to New game list, `tools/edit_maps.sh`, README | `editor_app.gd`, `tools/edit_maps.sh`, `README.md` | same file, play section — **done 2026-12-13** (`test_map_editor_play` 52 checks; `tools/edit_maps.bat` too; MapCatalog `dir` / `index` / `forget()`) |
| 6 | Polish + proof: shortcuts, undo depth, minimap, screenshots, PROGRESS, docs | — | all of the above + `test_map_doc` — **done 2026-12-13** (resizable window, save/discard prompts, the plan's Done when end to end; every map file round-trips byte for byte). **The editor is complete.** |

## Rules every stage follows

- **`MapDoc` is the only way the data changes.** The scene draws it and forwards input;
  no second copy of the map in a node. Every new editing op gets a method and a check.
- **Test first, see it red.** The suite runs headless (`--headless`); the UI suite drives
  the real nodes through input events with a fixed canvas size, like the phone suites do.
- **Never write outside `data/maps/`**, and never overwrite a shipped map without the
  player's Save/Save as: Save as offers the id, and a shipped id asks once.
- **The player's game does not change.** No new button in the start screen, no new key
  in the game, no change to `data/buildings.json` or any balance number.
- **A map the editor writes must load**: `MapDoc.problems()` empty AND `MapCatalog`
  reads it AND (stage 5) `main.tscn` starts on it in a headless boot smoke test.
- Run `tests/test_map_doc.gd` plus the suites a stage touches, and report exact counts.

## Done when

Jamie can open the tool, pick a biome, paint a lake and a rock line, drop three caves
with their own waves and rewards, set the start, see no red in the problems list, save
it under a new name, add it to the New game list, press Play and play the map — and the
5 shipped map files still round-trip byte for byte through the editor's save.
