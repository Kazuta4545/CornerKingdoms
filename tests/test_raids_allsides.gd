extends "res://tests/test_base.gd"
## Raids after the first land expansion (map_growth level 1): a party spawns on
## a random side of the town instead of the northern cave, and the pacing curve
## in the data (data/hostile_settlements.json + data/bots.json per level) eases
## you in and overwhelms late.
##   godot --headless --path . -s res://tests/test_raids_allsides.gd

const BotsScript := preload("res://scripts/bots.gd")
const PATH := "user://test_raids_allsides.cfg"


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	await _test_growth_0_is_today()
	await _test_growth_1_random_side()
	await _test_consecutive_raids_differ()
	await _test_curve()
	await _test_split_fills_every_side()
	BotsScript.set_level("intermediate")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("all-sides raid tests")


## A town with a Keep, the raid clock stopped, and the chosen bot level in
## force both in the settings and in Bots (Main._ready applies the first one).
func prep(level := "intermediate") -> Node:
	var main: Node = await new_main()
	main.army.animate = false
	main.set_process(false)
	main.caves.set_process(false)
	main.dungeons.set_process(false)
	main.raids.set_process(false)
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.add(r, 5000)
	main.economy.base_population = 200
	main.settings.bot = level
	BotsScript.set_level(level)
	main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 36))
	main.raids.faction_state.next_in = 1.0e9
	main.raids.faction_state.elapsed = 0.0
	main.raids.faction_state.stage = 0
	return main


## Tiles the clan's own raiders stand on (cave-turned ones are left out).
func raid_tiles(main: Node) -> Array:
	return main.raids.raiders().filter(func(u): return not u.has("raid_from_cave")) \
		.map(func(u): return main.army.tile_of(u))


## Chebyshev tiles from `t` to rectangle `r` (0 = inside).
func dist_to_rect(t: Vector2i, r: Rect2i) -> int:
	var dx := 0
	if t.x < r.position.x:
		dx = r.position.x - t.x
	elif t.x >= r.end.x:
		dx = t.x - r.end.x + 1
	var dy := 0
	if t.y < r.position.y:
		dy = r.position.y - t.y
	elif t.y >= r.end.y:
		dy = t.y - r.end.y + 1
	return maxi(dx, dy)


## (a) Before the first expansion nothing changes: out of the northern cave.
func _test_growth_0_is_today() -> void:
	var main: Node = await prep()
	var source: Dictionary = main.caves.raid_source
	check(main.growth.level == 0 and main.raids._growth_level() == 0,
		"growth level 0: the land as it is")
	check(main.raids._faction_sides() == 1, "before the first expansion: one side only")
	check(main.raids.send_faction_party(), "the clan sends its first party")
	var tiles: Array = raid_tiles(main)
	check(tiles.size() == 2, "2 raiders, the original party (%d)" % tiles.size())
	check(tiles.all(func(t): return t.distance_to(Vector2i(source.tile)) <= 3.0),
		"growth 0: they climb out next to the northern cave as today %s" % str(tiles))
	check(not main.raids.faction_state.has("last_sides"), "growth 0: no side is picked or remembered")
	check(main.raids.raiders().all(func(u): return not u.has("raid_side")), "growth 0: units carry no side")
	main.queue_free()
	await frames(2)


## (b) At growth 1 the party spawns on a random side of the built area, on
## open walkable ground and never inside a building.
func _test_growth_1_random_side() -> void:
	var main: Node = await prep()
	check(main.growth.grow_next(false), "the land grows once (the first expansion)")
	check(main.growth.level == 1 and main.raids._growth_level() == 1, "growth level 1")
	var built: Rect2i = main.raids._built_bounds()
	check(built.size.x >= 3 and built.size.y >= 3, "the built area is the Keep (%s)" % str(built))
	var dist := int(BotsScript.tune(main.raids.hostile, "intermediate").get("raid_side_distance", 6))
	check(main.raids.send_faction_party(), "a raid is sent after the expansion")
	var sides: Array = main.raids.faction_state.get("last_sides", [])
	check(sides.size() == 1, "growth 1, stage 0: one side (%s)" % str(sides))
	var raiders: Array = main.raids.raiders().filter(func(u): return not u.has("raid_from_cave"))
	check(raiders.size() == 2, "2 raiders (%d)" % raiders.size())
	var side := int(sides[0]) if not sides.is_empty() else -99
	check(side >= 0 and side <= 3, "the side is one of N/E/S/W (%d)" % side)
	var ok_walk := true
	var ok_free := true
	var ok_band := true
	var ok_memo := true
	for u in raiders:
		var t: Vector2i = main.army.tile_of(u)
		ok_walk = ok_walk and main.army.walkable(t) and main.model.terrain_at(t) == ""
		ok_free = ok_free and main.model.building_at(t) == GridModel.NO_BUILDING
		ok_band = ok_band and main.raids._on_side(t, side, built)
		ok_memo = ok_memo and int(u.get("raid_side", -99)) == side and Vector2i(u.raid_home) == t
	check(ok_walk, "the party stands on walkable ground, never on water")
	check(ok_free, "never inside a player building")
	check(ok_band, "the party is off the %s side of the built area" % main.raids.SIDE_NAMES[side])
	check(ok_memo, "every raider remembers the side and tile it walks in from")
	var around := true
	for t in raid_tiles(main):
		around = around and dist_to_rect(t, built) >= 1 and dist_to_rect(t, built) <= dist + 4
	check(around, "spawn points sit around the town, not on it")
	main.queue_free()
	await frames(2)


## (c) Consecutive raids can come from different directions.
func _test_consecutive_raids_differ() -> void:
	var main: Node = await prep()
	main.growth.grow_next(false)
	var seen := {}
	var prev := -1
	var changed := 0
	for i in 8:
		main.raids.send_faction_party()
		var sides: Array = main.raids.faction_state.get("last_sides", [])
		if sides.size() != 1:
			check(false, "raid %d: one side recorded (%s)" % [i, str(sides)])
			break
		var s := int(sides[0])
		seen[s] = true
		if prev >= 0 and s != prev:
			changed += 1
		prev = s
		for u in main.raids.raiders():
			main.army.remove_unit(u)
	check(seen.size() >= 3, "8 raids used %d different sides %s" % [seen.size(), str(seen.keys())])
	check(changed >= 6, "consecutive raids do not repeat the last side (%d of 7)" % changed)
	main.queue_free()
	await frames(2)


## The curve at a late game time, for one difficulty level.
func curve_for(level: String) -> Dictionary:
	var main: Node = await prep(level)
	main.growth.grow_next(false)
	main.raids.faction_state.elapsed = 5000.0
	main.raids.tick(0.1)
	return {"main": main, "stage": int(main.raids.faction_state.stage),
		"size": main.raids._faction_party_size(), "interval": main.raids._faction_interval(),
		"sides": main.raids._faction_sides()}


## (d) The data knobs really change party size, interval and sides at a late
## game time, and a late raid arrives from more than one direction at once.
func _test_curve() -> void:
	var b: Dictionary = await curve_for("beginner")
	var i: Dictionary = await curve_for("intermediate")
	var e: Dictionary = await curve_for("expert")
	print("  curve at 5000 s: beginner %d raiders/%d s/%d side(s), intermediate %d/%d/%d, expert %d/%d/%d" % [
		b.size, int(b.interval), b.sides, i.size, int(i.interval), i.sides, e.size, int(e.interval), e.sides])
	check(int(i.stage) == 4 and int(i.size) == 6 and is_equal_approx(float(i.interval), 102.0),
		"intermediate at 5000 s: 6 raiders every 102 s")
	check(int(i.sides) == 3, "intermediate: the clan has learned to come from 3 sides")
	check(int(b.size) < int(i.size) and float(b.interval) > float(i.interval) and int(b.sides) < int(i.sides),
		"beginner stays gentler: %d raiders every %d s from %d side(s)" % [b.size, int(b.interval), b.sides])
	check(int(e.size) > int(i.size) and float(e.interval) < float(i.interval) and int(e.sides) > int(i.sides),
		"expert overwhelms: %d raiders every %d s from %d sides" % [e.size, int(e.interval), e.sides])
	var beg := BotsScript.tune(b.main.raids.hostile, "beginner")
	var exp := BotsScript.tune(e.main.raids.hostile, "expert")
	check(int(beg.maximum_party) < int(exp.maximum_party) and int(beg.sides_growth) > int(exp.sides_growth),
		"the ladder lives in data/bots.json (max party %s < %s)" % [beg.maximum_party, exp.maximum_party])
	var m: Node = i.main
	# The 0.1 s tick above may already have sent its own party: clear the field so
	# this check measures exactly the raid the next call creates.
	for old in m.raids.raiders().duplicate():
		m.army.units.erase(old)
	check(m.raids.send_faction_party(), "a late raid is sent")
	var sides: Array = m.raids.faction_state.get("last_sides", [])
	var uniq := {}
	for s in sides:
		uniq[s] = true
	var raiders: Array = m.raids.raiders().filter(func(u): return not u.has("raid_from_cave"))
	var want: int = m.raids._faction_party_size_sent
	check(sides.size() == 3 and uniq.size() == 3 and raiders.size() == want,
		"a late raid: %d raiders from %d distinct sides %s" % [raiders.size(), uniq.size(), str(sides)])
	m.queue_free()
	b.main.queue_free()
	e.main.queue_free()
	await frames(2)


## (e) A party that does not divide evenly still puts raiders on every side it
## names: 4 raiders over 3 sides is 2 + 1 + 1, never 2 + 2 + 0 with the empty
## side remembered in last_sides (intermediate, growth 2, stage 2).
func _test_split_fills_every_side() -> void:
	var main: Node = await prep()
	check(main.growth.grow_next(false) and main.growth.grow_next(false), "the land grows twice")
	main.raids.faction_state.stage = 2
	var n: int = main.raids._faction_party_size()
	var k: int = main.raids._faction_sides()
	check(n == 4 and k == 3, "intermediate, growth 2, stage 2: %d raiders from %d sides (want 4 from 3)" % [n, k])
	var filled := true
	var even := true
	var all_sent := true
	for i in 6:
		for old in main.raids.raiders().duplicate():
			main.army.remove_unit(old)
		if not main.raids.send_faction_party():
			all_sent = false
			break
		var sides: Array = main.raids.faction_state.get("last_sides", [])
		var per := {}
		for u in main.raids.raiders().filter(func(u): return not u.has("raid_from_cave")):
			per[int(u.get("raid_side", -1))] = int(per.get(int(u.get("raid_side", -1)), 0)) + 1
		var counts: Array = per.values()
		if not sides.all(func(s): return int(per.get(int(s), 0)) >= 1) or per.size() != sides.size():
			filled = false
			print("  raid %d: sides %s, raiders per side %s" % [i, str(sides), str(per)])
		if counts.is_empty() or counts.max() - counts.min() > 1:
			even = false
	check(all_sent, "six raids are sent")
	check(filled, "every side a raid records has at least one raider on it, and no raider is on an unrecorded side")
	check(even, "the party is split evenly: per-side counts differ by at most one")
	main.queue_free()
	await frames(2)
