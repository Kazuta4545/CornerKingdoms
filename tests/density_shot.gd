extends "res://tests/test_base.gd"
## Tree density mockups (ALIVE_PLAN stage 1): each of the three played maps at
## the start camera, HUD on, the same seed, at three densities:
##   3/3 = tiles_per_tree 30 (the first), 2/3 = 45, 1/3 = 90 (Jamie's pick, live since 2026-12-13).
## Not a suite and it changes nothing in data/: the trees are generated again
## with a copy of data/trees.json whose tiles_per_tree is swapped.
## Needs a window (not --headless):
##   xvfb-run -s "-screen 0 1024x1024x24" godot --path . -s res://tests/density_shot.gd -- --out=/abs/dir
## Writes <out>/density_<map>_<n>of3_z1.png (the start camera) and _z0.png (the
## same spot at the 0.5x zoom step), 256 x 256 each.

const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const TreeGen := preload("res://scripts/tree_gen.gd")
const MAPS := ["meadow", "glacier_teeth", "ashfall_caldera"]
const DENSITIES := [[3, 30], [2, 45], [1, 90]]


func _initialize() -> void:
	var out := "res://screenshots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	SettingsStore.default_path = "user://density_shot.cfg"
	Village.forced = 1
	TreesScript.forced = 1
	for map_id in MAPS:
		MapCatalog.pending_new = map_id
		var main: Node = await new_main()
		main.caves.set_process(false)
		main.raids.set_process(false)
		var tr = main.town.trees
		for d in DENSITIES:
			var cfg: Dictionary = tr.cfg.duplicate()
			cfg["tiles_per_tree"] = d[1]
			tr.clear()
			var n: int = tr.generate(TreeGen.base_tiles(main.town, cfg))
			# The start camera (1x), then the farthest zoom a player has (0.5x:
			# twice the land each way) on the same spot, so the spread shows.
			for z in [[1, 1.0], [0, 0.5]]:
				main.camera.set_zoom_index(main.camera.index_of(z[1]))
				main.camera.jump_to(Vector2(24 * 16 + 8, 40 * 16 + 8))
				main.show_message("", 0.0)
				motion(Vector2(128, 250))
				await frames(12)
				var img := root.get_texture().get_image()
				var path := "%s/density_%s_%dof3_z%d.png" % [out, map_id, d[0], z[0]]
				img.save_png(path)
				print("SHOT %s  trees %d (tiles_per_tree %d)" % [path, n, d[1]])
			main.camera.set_zoom_index(main.camera.index_of(1.0))
		main.free()
		await frames(2)
	Village.forced = -1
	TreesScript.forced = -1
	finish("density shots")
