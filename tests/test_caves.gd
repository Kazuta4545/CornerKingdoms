extends SceneTree
## Caves: wave sizes, spread-out spawns, next wave, reward once, cleared
## state, and enemies never leaving the cave area. Run:
##   godot --headless --path . -s res://tests/test_caves.gd

var _fails := 0
var _passes := 0


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		print("FAIL: ", label)


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func new_main() -> Node:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(2)
	main.army.animate = false       # tests drive army.step() and caves.tick()
	main.caves.set_process(false)
	return main


func foes_of(main: Node, cave: Dictionary) -> Array:
	return main.army.enemies().filter(func(u): return u.cave == cave.id)


func kill_all(main: Node, cave: Dictionary) -> void:
	for u in foes_of(main, cave):
		main.army.kill(u)


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	var main := await new_main()
	var layout := await test_wave_sizes(main)
	await test_sparse_spawn(main)
	await test_next_wave(main)
	await test_reward_once(main)
	await test_never_leave(main)
	main.queue_free()
	await frames(2)
	var again := await new_main()
	var layout2: Array = again.army.enemies().map(func(u): return [u.cave, again.army.tile_of(u)])
	check(layout == layout2, "the same enemies appear on the same tiles every run")
	print("caves tests: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)


func test_wave_sizes(main: Node) -> Array:
	var caves = main.caves
	check(caves.caves.size() >= 2 and caves.caves.size() <= 3, "%d caves (2-3)" % caves.caves.size())
	var sizes_ok := true
	for c in caves.caves:
		if c.waves.size() < 2 or c.waves.size() > 3:
			sizes_ok = false
		for n in c.waves:
			if n < 3 or n > 5:
				sizes_ok = false
	check(sizes_ok, "every cave has 2-3 waves of 3-5 enemies (data)")
	var first_ok := true
	for c in caves.caves:
		var f := foes_of(main, c)
		if f.size() != c.waves[0] or c.wave != 1:
			first_ok = false
		for u in f:
			if (Vector2(main.army.tile_of(u)) + Vector2(0.5, 0.5)).distance_to(c.center) > c.spawn_radius + 0.6:
				first_ok = false
	check(first_ok, "the first wave of each cave is out at the start, near its cave")
	for c in caves.caves:
		for dy in 2:
			for dx in 2:
				if main.model.terrain_at(c.tile + Vector2i(dx, dy)) != "cave":
					first_ok = false
	check(first_ok, "each cave blocks its 2x2 tiles")
	return main.army.enemies().map(func(u): return [u.cave, main.army.tile_of(u)])


func _sparse(main: Node, list: Array) -> bool:
	for a in list:
		for b in list:
			if a.uid != b.uid:
				var ta: Vector2i = main.army.tile_of(a)
				var tb: Vector2i = main.army.tile_of(b)
				if maxi(absi(ta.x - tb.x), absi(ta.y - tb.y)) < 2:
					return false
	return true


func test_sparse_spawn(main: Node) -> void:
	var ok := true
	for c in main.caves.caves:
		if not _sparse(main, foes_of(main, c)):
			ok = false
	check(ok, "no two enemies of a wave stand on touching tiles")


func test_next_wave(main: Node) -> void:
	var caves = main.caves
	var c: Dictionary = caves.caves[1]
	var waves: Array = c.waves
	for w in range(1, waves.size()):
		kill_all(main, c)
		caves.tick(0.0)
		check(foes_of(main, c).is_empty() and c.wave == w, "wave %d dead: nothing new at once" % w)
		caves.tick(caves.wave_delay - 0.5)
		check(foes_of(main, c).is_empty(), "still nothing before %.0f s" % caves.wave_delay)
		caves.tick(0.6)
		var f := foes_of(main, c)
		check(f.size() == waves[w] and c.wave == w + 1, "wave %d starts after the delay with %d enemies (got %d)" % [w + 1, waves[w], f.size()])
		check(_sparse(main, f), "wave %d is spread out too" % (w + 1))
	check(not c.cleared, "not cleared while the last wave lives")


func test_reward_once(main: Node) -> void:
	var caves = main.caves
	var e: Economy = main.economy
	var c: Dictionary = caves.caves[1]
	for id in e.resources.ids:
		e.resources.stock[id] = 10.0
	var cap := e.resources.get_cap("stone")
	e.resources.stock["stone"] = cap - 5.0       # stone nearly full: only 5 fit
	var before := e.resources.snapshot()
	var news := []
	caves.cave_cleared.connect(func(cv, paid): news.append([cv.id, paid]))
	kill_all(main, c)
	caves.tick(0.0)
	check(c.cleared and news.size() == 1, "after the last wave the cave is cleared")
	var reward: Dictionary = c.reward
	var right := true
	for r in reward:
		var want := minf(float(reward[r]), e.resources.get_cap(r) - before[r])
		if absf(e.resources.get_amount(r) - before[r] - want) > 0.01:
			right = false
	check(right, "reward %s is paid, each resource stops at the storage cap" % e.amounts_text(reward))
	check(e.resources.get_amount("stone") == cap and int(news[0][1].stone) == 5, "stone: only the 5 that fit")
	await frames(1)
	var status: String = main.toolbar._status.text
	check(status.begins_with(c.name + " cleared!") and status.contains("store full"),
		"status line says what you got: \"%s\"" % status)
	var after := e.resources.snapshot()
	for _i in 5:
		caves.tick(10.0)
	check(e.resources.snapshot() == after and news.size() == 1, "the reward is paid only once")
	check(foes_of(main, c).is_empty(), "a cleared cave sends no more waves")
	# Cleared state: sprite + minimap.
	check(caves._tex.get("cave_cleared") != null, "cleared cave sprite exists")
	check(main.hud.minimap.tile_color(c.tile) == main.hud.minimap.C_CAVE_CLEAR, "the minimap shows it cleared")
	check(caves.cleared_count() == 1, "one cave cleared")


func test_never_leave(main: Node) -> void:
	var army = main.army
	var c: Dictionary = main.caves.caves[0]
	var L: Dictionary = army.leash[c.id]
	var buildings_before: int = main.model.get_all_buildings().size()
	# A tough melee soldier walks into the cave area, lets them chase him, then
	# runs far away, again and again (kiting). Enemies must stay within the leash.
	var hero: Dictionary = army.spawn("melee", Vector2i(c.tile) + Vector2i(-3, 4))
	var max_off := 0.0
	var chased := false
	var returned := false
	var far: Vector2i = Vector2i(c.tile) + Vector2i(-14, 10)
	var near: Vector2i = Vector2i(c.tile) + Vector2i(-2, 3)
	for round in 4:
		hero.hp = hero.max_hp
		army.order_move([hero], near)
		for _i in 300:
			army.step(1.0 / 30.0)
			hero.hp = hero.max_hp   # never dies in this test
			for u in foes_of(main, c):
				max_off = maxf(max_off, u.pos.distance_to(L.center))
				if u.order == "attack":
					chased = true
		army.order_move([hero], far)
		for _i in 600:
			army.step(1.0 / 30.0)
			hero.hp = hero.max_hp
			for u in foes_of(main, c):
				max_off = maxf(max_off, u.pos.distance_to(L.center))
		if foes_of(main, c).all(func(u): return u.order != "attack"):
			returned = true
	check(chased, "enemies attack a soldier who comes near")
	check(max_off <= L.radius + 0.01, "enemies never leave the cave area (furthest %.1f px, leash %.0f px)" % [max_off, L.radius])
	check(returned, "when he runs away they give up and go back to the cave")
	var home := true
	for _i in 600:
		army.step(1.0 / 30.0)
	for u in foes_of(main, c):
		if army.tile_of(u) != u.home:
			home = false
	check(home, "and stand on their spawn tiles again")
	check(main.model.get_all_buildings().size() == buildings_before, "no building was touched")
	army.kill(hero)
