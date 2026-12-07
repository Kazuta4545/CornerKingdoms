extends "res://tests/test_base.gd"
## How long one order takes when a wall is involved (the slow route search).
const Village := preload("res://scripts/village.gd")


func timed(label: String, f: Callable) -> void:
	var t := Time.get_ticks_usec()
	f.call()
	print("W   %-52s %8.1f ms" % [label, (Time.get_ticks_usec() - t) / 1000.0])


func _initialize() -> void:
	SettingsStore.default_path = "user://test_probe_wall.cfg"
	Village.forced = 1
	for level in [0, 5]:
		MapCatalog.pending_new = "meadow"
		var main = load("res://scenes/main.tscn").instantiate()
		main.process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(main)
		await frames(2)
		for i in level:
			main.growth.grow_next(false)
			await frames(2)
		if main.town.trees != null:
			main.town.trees.clear()
		var e = main.economy
		for id in e.resources.ids:
			e.resources.stock[id] = 100000.0
		e.try_place(main.catalog.get_type("keep"), Vector2i(22, 18))
		var walls := 0
		for x in range(18, 29):
			if e.try_place(main.catalog.get_type("wall"), Vector2i(x, 23)) == "":
				walls += 1
		var a = main.army
		print("W map level %d (%dx%d), %d wall sections" % [level, main.model.bounds.size.x, main.model.bounds.size.y, walls])
		for count in [6, 20]:
			var tiles: Array = a.free_tiles_near(Vector2i(23, 27), count, [], null, 900, true)
			var mine: Array = []
			for i in tiles.size():
				mine.append(a.spawn("ranged", tiles[i]))
			timed("%d soldiers, move to the far side of the wall" % count, func(): a.order_move(mine, Vector2i(23, 15)))
			timed("%d soldiers, same order, nothing in the way" % count, func(): a.order_move(mine, Vector2i(23, 30)))
			timed("%d archers, order onto the wall" % count, func(): a.order_wall(mine, Vector2i(23, 23)) if a.has_method("order_wall") else a.order_move(mine, Vector2i(23, 23)))
			for u in mine:
				a.remove_unit(u)
		main.queue_free()
		await frames(2)
	quit(0)
