extends "res://tests/test_base.gd"
## Balance check for every map (simulated time, real rules), like
## balance_sim.gd but with an automatic builder so it works on any layout:
## Keep at the map's start tile, then House, Storehouse, 2 Woodcutters
## (touching it), Farm, Quarry, House, Barracks, House at the nearest free
## spots (one empty tile kept around each building so paths stay open), a
## Melee + a Ranged party, then march to the leftmost (easiest) cave and fight.
## PASS = on every map the first cave is cleared within LIMIT seconds with
## the starting resources.
##   godot --headless --path . -s res://tests/map_sim.gd [-- --map=<id>]
##   --weather=off|natural|rain|fog|storm|snow (Dusk A-weather; off = today)

const DT := 0.1
const LIMIT := 480.0
const ORDER := ["house", "storehouse", "woodcutter", "farm", "woodcutter", "quarry", "house", "barracks", "archery_range", "house"]

var main: Node
var t := 0.0
var weather_mode := "off"   ## --weather=off|natural|rain|fog|storm|snow (Dusk A-weather)


func tick() -> void:
	main.economy.tick(DT)
	main.barracks.tick(DT)
	main.caves.tick(DT)
	main.army.step(DT)
	main.raids.tick(DT)
	main.building_hp.tick(DT)
	_weather_tick(DT)
	t += DT


## True when nothing but grass/roads is within 1 tile around the footprint
## (and the footprint itself is buildable).
func roomy(origin: Vector2i, size: Vector2i, allow_touch: int = 0) -> bool:
	for y in range(origin.y - 1, origin.y + size.y + 1):
		for x in range(origin.x - 1, origin.x + size.x + 1):
			var c := Vector2i(x, y)
			var inside := x >= origin.x and y >= origin.y and x < origin.x + size.x and y < origin.y + size.y
			if inside:
				if not main.model.is_free(c):
					return false
			elif main.model.in_bounds(c):
				var id: int = main.model.building_at(c)
				if id != 0 and id != allow_touch:
					return false
	return true


## Best spot for `type` near the Keep ("" = none).
func spot_for(type_id: String) -> Vector2i:
	var type: Dictionary = main.catalog.get_type(type_id)
	var keep_id: int = main.territory.keep_id()
	var k: Dictionary = main.model.get_building(keep_id)
	var kc := Vector2(k.origin) + Vector2(1.5, 1.5)
	var best := Vector2i(-1, -1)
	var best_d := INF
	var store := 0
	if type_id == "woodcutter":
		for id in main.model.get_all_buildings():
			if main.model.get_building(id).type == "storehouse":
				store = id
	for y in range(main.model.height):
		for x in range(main.model.width):
			var o := Vector2i(x, y)
			if main.territory.check(type, o) != "":
				continue
			if store != 0:
				var s: Dictionary = main.model.get_building(store)
				var touch := false
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if o + d == s.origin:
						touch = true
				if not touch or not roomy(o, type.size, store):
					continue
			elif not roomy(o, type.size):
				continue
			var d := (Vector2(o) + Vector2(type.size) / 2.0).distance_to(kc)
			if d < 3.0:
				continue
			if d < best_d:
				best_d = d
				best = o
	return best


## The cave the first army fights: the LEFTMOST one (smallest x; ties go to the
## nearer). Caves get harder left to right on every map (test_maps checks it), so
## this is the easy first fight the game means. Jamie, 2026-12-13: "Yes, leftmost
## cave" (it was the nearest, a 3-wave cave on meadow and ashfall).
func first_cave(keep_c: Vector2) -> Dictionary:
	var best: Dictionary = main.caves.caves[0]
	for c in main.caves.caves:
		if c.center.x < best.center.x or (is_equal_approx(c.center.x, best.center.x) \
				and c.center.distance_to(keep_c) < best.center.distance_to(keep_c)):
			best = c
	return best


func run_map(id: String) -> Dictionary:
	MapCatalog.pending_new = id
	# The rules may only move through tick(): Main's processing is off before
	# it enters the tree, so its first frames can't run on real frame times
	# and every run gives the same table (review U3).
	main = load("res://scenes/main.tscn").instantiate()
	main.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(main)
	await frames(2)
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.dungeons.set_process(false)
	t = 0.0
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	var st: Array = main.map_data.get("start_camera_tile", [24, 20])
	var res := {"id": id, "biome": main.map_data.biome, "ok": false, "note": ""}
	if e.try_place(cat.get_type("keep"), Vector2i(int(st[0]) - 1, int(st[1]) - 1)) != "":
		res.note = "Keep didn't fit"
		return res
	var barracks := 0
	var archery := 0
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
				if type_id == "archery_range":
					archery = main.model.building_at(at)
			elif why.begins_with("Need") or why == "Units in the way":
				for i in 10:
					tick()
			else:
				res.note = "%s: %s" % [type_id, why]
				break
		if not placed:
			res.note = res.note if res.note != "" else "no spot for " + type_id
			return res
	for p in ["melee", "melee", "melee", "ranged", "ranged", "ranged"]:   # one soldier per training
		while main.barracks.enqueue(archery if p == "ranged" else barracks, p) != "" and t < LIMIT:
			tick()
	while main.army.soldier_count() < 6 and t < LIMIT:
		tick()
	res["army"] = t
	var kc := Vector2(st[0], st[1]) + Vector2(0.5, 0.5)
	var best: Dictionary = first_cave(kc)
	res["cave"] = best.name
	res["waves"] = best.waves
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


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			only = a.substr(6)
		if a.begins_with("--weather="):
			weather_mode = a.substr(10)
	_apply_weather()
	var ids: Array = [only] if only != "" else MapCatalog.ids()
	print("| Map | Biome | First cave (waves) | Army of 6 | Cave cleared | Lost of 6 | Result |")
	print("|---|---|---|---|---|---|---|")
	var all_ok := true
	for id in ids:
		var r: Dictionary = await run_map(id)
		all_ok = all_ok and r.ok
		var fmt := func(s): return "%d:%02d" % [int(s) / 60, int(s) % 60] if s != null else "-"
		print("| %s | %s | %s %s | %s | %s | %s | %s |" % [id, r.biome, r.get("cave", "-"), str(r.get("waves", "")),
			fmt.call(r.get("army")), fmt.call(r.get("cleared")), str(r.get("lost", "-")),
			"PASS" if r.ok else "FAIL " + r.note])
	print("map balance: %s" % ("PASS" if all_ok else "FAIL"))
	Weather.reset()
	quit(0 if all_ok else 1)


## Dusk A-weather: the --weather= switch. off = today's behaviour, natural = the
## real schedule on the game clock, rain / fog / storm / snow = that kind held
## for the whole run.
func _apply_weather() -> void:
	Weather.pinned = ""
	Weather.forced = -1
	if weather_mode == "natural":
		Weather.forced = 1
	elif ["rain", "fog", "storm", "snow"].has(weather_mode):
		Weather.forced = 1
		Weather.pinned = weather_mode
	elif weather_mode != "off":
		push_error("unknown --weather=%s" % weather_mode)
	print("weather: %s" % weather_mode)


## The game clock's weather step for --weather=natural (off and a pinned kind
## need none: the statics read the pinned kind).
func _weather_tick(dt: float) -> void:
	if weather_mode == "natural" and main != null:
		var wn = main.get_node_or_null("Weather")
		if wn != null:
			wn.tick(dt)
