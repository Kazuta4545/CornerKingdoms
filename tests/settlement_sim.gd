extends "res://tests/map_sim.gd"
## Settlement balance + speed check (settlements chat), simulated time, real
## rules. Reuses map_sim's automatic builder.
## 1. Home = Meadow with its Keep; every home cave is cleared at once (the
##    rewards go into the shared stock), which unlocks Whispering Woods.
## 2. Settlement 1 is founded; the builder places the Outpost at the start
##    tile and the map_sim town (House, Storehouse, 2 Woodcutters, Farm,
##    Quarry, House, Barracks, House) from the SHARED stock, every city
##    ticking. A Melee + a Ranged party march on the nearest cave.
##    Row "x1.2" = the real Settlement rule; row "x1.0" = the same run with
##    enemy_step 0 (compare with map_sim's whispering_woods row).
## 3. Speed: 1 city vs 6 cities (5 Settlements forced), 600 ticks of every
##    city's rules, microseconds per tick.
## PASS = the x1.2 cave is cleared within LIMIT.
##   godot --headless --path . -s res://tests/settlement_sim.gd

const SPEED_TICKS := 600


## Every city's rules for one step (the town on screen is main.town).
func tick() -> void:
	for c in main.towns:
		c.economy.tick(DT)
		c.barracks.tick(DT)
		c.caves.tick(DT)
		c.army.step(DT)
		c.raids.tick(DT)
		c.building_hp.tick(DT)
	t += DT


func new_game() -> void:
	MapCatalog.pending_new = "meadow"
	main = load("res://scenes/main.tscn").instantiate()
	main.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(main)
	await frames(2)
	t = 0.0


func freeze(c) -> void:
	c.army.animate = false
	c.caves.set_process(false)
	c.raids.set_process(false)
	c.dungeons.set_process(false)


## Found Settlement 1 and run the map_sim opening there. Returns the row.
func run_settlement(step: float) -> Dictionary:
	await new_game()
	freeze(main.towns[0])
	main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18))
	for c in main.caves.caves:
		clear_cave(main, c.id)
	main.settlements.step = step
	var res := {"ok": false, "note": "", "unlocked": main.settlements.unlocked}
	var s = main.found_settlement()
	freeze(s)
	res["scale"] = s.army.enemy_scale
	res["stock"] = main.economy.stock_text()
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	var st: Array = s.map_data.get("start_camera_tile", [24, 20])
	if e.try_place(cat.get_type("outpost"), Vector2i(int(st[0]) - 1, int(st[1]) - 1)) != "":
		res.note = "Outpost didn't fit"
		return res
	var barracks := 0
	for type_id in ORDER:
		var placed := false
		while not placed and t < LIMIT:
			var at := spot_for(type_id)
			if at.x < 0:
				break
			var why := e.try_place(cat.get_type(type_id), at)
			if why == "":
				placed = true
				if type_id == "barracks":
					barracks = main.model.building_at(at)
			elif why.begins_with("Need") or why == "Units in the way":
				for i in 10:
					tick()
			else:
				res.note = "%s: %s" % [type_id, why]
				break
		if not placed:
			res.note = res.note if res.note != "" else "no spot for " + type_id
			return res
	res["town"] = t
	for p in ["melee", "melee", "melee", "ranged", "ranged", "ranged"]:   # one soldier per training
		while main.barracks.enqueue(barracks, p) != "" and t < LIMIT:
			tick()
	while main.army.soldier_count() < 6 and t < LIMIT:
		tick()
	res["army"] = t
	var kc := Vector2(st[0], st[1]) + Vector2(0.5, 0.5)
	var best: Dictionary = main.caves.caves[0]
	for c in main.caves.caves:
		if c.center.distance_to(kc) < best.center.distance_to(kc):
			best = c
	res["cave"] = "%s %s" % [best.name, str(best.waves)]
	var army = main.army
	var dest := Vector2i((best.center + (kc - best.center).normalized() * 5.0).round())
	army.order_move(army.soldiers(), dest)
	var guard := 0.0
	while army.soldiers().any(func(u): return army.is_moving(u)) and t < LIMIT and guard < 200.0:
		tick()
		guard += DT
	var lost := [0]
	army.unit_died.connect(func(u): if u.side == "player": lost[0] += 1)
	while not best.cleared and army.soldier_count() > 0 and t < LIMIT:
		var foes: Array = army.enemies().filter(func(o): return o.cave == best.id)
		for u in army.soldiers():
			if u.order == "idle" and not foes.is_empty():
				army.order_attack([u], foes[0])
		tick()
	res["cleared"] = t
	res["lost"] = lost[0]
	res.ok = best.cleared and t <= LIMIT
	if not best.cleared:
		res.note = "not cleared (%d soldiers left)" % army.soldier_count()
	main.queue_free()
	await frames(2)
	return res


## Microseconds per tick of every city's rules with `cities` cities.
func speed(cities: int) -> float:
	await new_game()
	freeze(main.towns[0])
	main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18))
	for i in cities - 1:
		main.settlements.unlocked = i + 1
		freeze(main.found_settlement(false))
	for i in 20:
		tick()
	var t0 := Time.get_ticks_usec()
	for i in SPEED_TICKS:
		tick()
	var us := float(Time.get_ticks_usec() - t0) / SPEED_TICKS
	main.queue_free()
	await frames(2)
	return us


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	var fmt := func(s): return "%d:%02d" % [int(s) / 60, int(s) % 60] if s != null else "-"
	print("| Run | Enemies | Stock at founding | Town built | Army of 6 | First cave | Cleared | Lost of 6 | Result |")
	print("|---|---|---|---|---|---|---|---|---|")
	var all_ok := true
	for step in [0.2, 0.0]:
		var r: Dictionary = await run_settlement(step)
		if step > 0.0:
			all_ok = r.ok and int(r.unlocked) == 1
		print("| Whispering Woods | x%.1f | %s | %s | %s | %s | %s | %s | %s |" % [float(r.get("scale", 0.0)), r.get("stock", "-"),
			fmt.call(r.get("town")), fmt.call(r.get("army")), r.get("cave", "-"), fmt.call(r.get("cleared")),
			str(r.get("lost", "-")), "PASS" if r.ok else "FAIL " + r.note])
	var one: float = await speed(1)
	var six: float = await speed(6)
	print("speed: 1 city %.0f us/tick, 6 cities %.0f us/tick (%.1fx)" % [one, six, six / maxf(one, 1.0)])
	print("settlement sim: %s" % ("PASS" if all_ok else "FAIL"))
	quit(0 if all_ok else 1)
