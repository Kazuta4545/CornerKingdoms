extends "res://tests/test_base.gd"
const Village := preload("res://scripts/village.gd")

func ms_per_step(a, n := 10) -> float:
	var t := Time.get_ticks_usec()
	for i in n:
		a.step(0.1)
	return (Time.get_ticks_usec() - t) / 1000.0 / n

func _initialize() -> void:
	SettingsStore.default_path = "user://test_probe_settings.cfg"
	Village.forced = 1
	for id in ["glacier_teeth", "meadow"]:
		MapCatalog.pending_new = id
		var main = load("res://scenes/main.tscn").instantiate()
		main.process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(main)
		await frames(2)
		var a = main.army
		var caves: Array = main.caves.caves
		var spot := Vector2i(6, 33)
		var tiles: Array = a.free_tiles_near(spot, 13, [], null, 600, true)
		var mine: Array = []
		for i in tiles.size():
			mine.append(a.spawn("melee" if i % 2 == 0 else "ranged", tiles[i]))
		for c in caves:
			var foes: Array = a.enemies().filter(func(o): return o.cave == c.id)
			if foes.is_empty():
				main.caves.spawn_wave(c)
				foes = a.enemies().filter(func(o): return o.cave == c.id)
			if foes.is_empty():
				continue
			for u in mine:
				u.path.clear(); u.path_modes.clear(); u.pos = a.center_of(tiles[mine.find(u)]); u.goal = tiles[mine.find(u)]
			var before := ms_per_step(a)
			a.order_attack(mine, foes[0])
			var during := ms_per_step(a, 20)
			var moving: int = mine.filter(func(u): return not u.path.is_empty()).size()
			var doors: Array = a.units.filter(func(u): return str(u.kind).begins_with("obj_door")).map(func(u): return Vector2i(u.pos / 16.0))
			print("R %s cave %s: enemy at %s, idle %.1f ms/step, after attack order %.1f ms/step, %d of %d soldiers moving, doors %s" % [id, c.id, Vector2i(foes[0].pos / 16.0), before, during, moving, mine.size(), doors])
			for u in mine:
				u.order = "idle"
		main.queue_free()
		await frames(2)
	quit(0)
