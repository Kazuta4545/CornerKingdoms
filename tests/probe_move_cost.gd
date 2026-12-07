extends "res://tests/test_base.gd"
const Village := preload("res://scripts/village.gd")

func run(a, label: String, n := 40) -> void:
	var total := 0.0
	var worst := 0.0
	for i in n:
		var t := Time.get_ticks_usec()
		a.step(1.0 / 60.0 * 3.0)
		var ms := (Time.get_ticks_usec() - t) / 1000.0
		total += ms
		worst = maxf(worst, ms)
	print("B   %-34s avg %6.1f ms, worst %7.1f ms per step" % [label, total / n, worst])

func _initialize() -> void:
	SettingsStore.default_path = "user://test_probe_settings.cfg"
	Village.forced = 1
	for level in [0, 2, 5]:
		MapCatalog.pending_new = "meadow"
		var main = load("res://scenes/main.tscn").instantiate()
		main.process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(main)
		await frames(2)
		for i in level:
			main.growth.grow_next(false)
			await frames(2)
		var a = main.army
		var b: Rect2i = main.model.bounds
		print("B map level %d (%dx%d), %d units on it" % [level, b.size.x, b.size.y, a.units.size()])
		run(a, "nobody ordered")
		for count in [6, 20]:
			var tiles: Array = a.free_tiles_near(Vector2i(8, 30), count, [], null, 900, true)
			var mine: Array = []
			for i in tiles.size():
				mine.append(a.spawn("melee" if i % 2 == 0 else "ranged", tiles[i]))
			var t := Time.get_ticks_usec()
			a.order_move(mine, Vector2i(40, 8))
			print("B   one move order, %d soldiers: %.1f ms" % [count, (Time.get_ticks_usec() - t) / 1000.0])
			run(a, "%d soldiers walking" % count)
			var foes: Array = a.enemies()
			if not foes.is_empty():
				a.order_attack(mine, foes[0])
				run(a, "%d soldiers chasing an enemy" % count)
			for u in mine:
				a.remove_unit(u)
		main.queue_free()
		await frames(2)
	quit(0)
