extends "res://tests/test_base.gd"
## Shot for the vertical-wall archer report (needs a REAL window):
##   godot --path . -s res://tests/wall_shot_v.gd -- --out=<dir>
## A 6-tile VERTICAL wall run with 2 archers on it, and a 6-tile HORIZONTAL run
## with 1 archer, at 2x zoom, so the two can be compared in one image.

const Village := preload("res://scripts/village.gd")


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func _initialize() -> void:
	var dir := "."
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			dir = a.substr(6)
	SettingsStore.default_path = "user://test_wall_shot_v.cfg"
	Village.forced = 0
	var main: Node = await new_main()
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 900.0
	main.territory.bonus = 99.0
	main.territory._dirty = true
	main.economy.try_place(main.catalog.get_type("keep"), Vector2i(20, 14))
	var wall: Dictionary = main.catalog.get_type("wall")
	# place through the model so the run is guaranteed (no cost/influence rules)
	for y in range(10, 16):
		main.model.place("wall", Vector2i(22, y), Vector2i(1, 1))
	for x in range(20, 26):
		main.model.place("wall", Vector2i(x, 18), Vector2i(1, 1))
	main.army.rebuild_nav()
	var squad := []
	for y in [12, 14]:
		var u: Dictionary = main.army.spawn("ranged", Vector2i(22, y), {"elevated": true})
		u.pos = main.army.position_at(Vector2i(22, y), true)
		u.goal = Vector2i(22, y)
		u.guard = Vector2i(22, y)
		u.guard_elevated = true
		squad.append(u)
	var h: Dictionary = main.army.spawn("ranged", Vector2i(22, 15))
	h.pos = main.army.position_at(Vector2i(22, 18), true)
	h.goal = Vector2i(22, 18)
	h.guard = Vector2i(22, 18)
	h.guard_elevated = true
	main.army.queue_redraw()
	main.camera.set_zoom_index(main.camera.index_of(2.0))
	main.camera.jump_to(Vector2(22 * 16 + 8, 15 * 16 + 8))
	main.show_message("", 0.0)
	await frames(25)
	var img := root.get_texture().get_image()
	img.save_png(dir.path_join("wall_v.png"))
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png(dir.path_join("wall_v_3x.png"))
	print("SHOT ", dir.path_join("wall_v.png"), " size ", img.get_size())
	print("vertical archers tiles=", main.army.tile_of(squad[0]), main.army.tile_of(squad[1]))
	main.free()
	Village.forced = -1
	finish("vertical wall shot")
