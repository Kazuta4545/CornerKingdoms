extends "res://tests/test_base.gd"
## Screenshots for the wall fix (needs a REAL window, not --headless):
##   godot --path . --rendering-driver opengl3 -s res://tests/wall_shot.gd -- --out=<dir>
## Writes <dir>/wall_1_before.png and <dir>/wall_2_after.png (+ _3x copies):
## three archers standing on a wall, then the same three ordered along it —
## they walk past each other and stop on three different sections.

const LEN := 6
const Village := preload("res://scripts/village.gd")


func find_line(main: Node) -> Vector2i:
	for y in range(6, main.model.height - 8):
		for x in range(8, main.model.width - 12):
			var s := Vector2i(x, y)
			var ok := true
			for dx in range(-1, LEN + 1):
				for dy in range(-2, 3):
					var c := s + Vector2i(dx, dy)
					if not main.territory.cells().has(c) or not main.model.is_free(c) or not main.army.walkable(c):
						ok = false
						break
				if not ok:
					break
			if ok:
				return s
	return Vector2i(-1, -1)


func walk(army, seconds: float) -> void:
	for _i in int(seconds * 20):
		army.step(0.05)
	army.queue_redraw()


func shot(main: Node, dir: String, name: String) -> void:
	motion(Vector2(128, 120))
	await frames(6)
	var img := root.get_texture().get_image()
	img.save_png(dir.path_join(name + ".png"))
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png(dir.path_join(name + "_3x.png"))
	print("SHOT ", dir.path_join(name + ".png"))


func _initialize() -> void:
	var dir := "."
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			dir = a.substr(6)
	SettingsStore.default_path = "user://test_wall_shot.cfg"
	Village.forced = 1
	var main: Node = await new_main()
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 900.0
	main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18))
	var s := find_line(main)
	print("wall line at ", s)
	var wall: Dictionary = main.catalog.get_type("wall")
	for dx in LEN:
		main.economy.try_place(wall, s + Vector2i(dx, 0))
	var squad := []
	for i in 3:
		var u: Dictionary = main.army.spawn("ranged", s + Vector2i(i, 0), {"elevated": true})
		u.pos = main.army.position_at(s + Vector2i(i, 0), true)
		u.goal = s + Vector2i(i, 0)
		u.guard = s + Vector2i(i, 0)
		u.guard_elevated = true
		squad.append(u)
	main.camera.jump_to(Vector2(float(s.x + 3) * 16.0 + 8.0, float(s.y) * 16.0 + 24.0))
	main.show_message("", 0.0)
	await frames(20)
	await shot(main, dir, "wall_1_before")
	for u in squad:
		print("  before: tile=", main.army.tile_of(u), " elevated=", u.elevated)
	var res: String = main.army._order_wall_move(squad, s + Vector2i(5, 0))
	print("order result: ", res)
	walk(main.army, 8.0)
	await frames(10)
	await shot(main, dir, "wall_2_after")
	for u in squad:
		print("  after: tile=", main.army.tile_of(u), " elevated=", u.elevated)
	main.free()
	Village.forced = -1
	finish("wall shots")
