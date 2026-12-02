extends "res://tests/test_base.gd"
## Wall building, elevated movement/combat, capacity, destruction, and saves.
## Run: godot --headless --path . -s res://tests/test_walls.gd

const PATH := "user://test_settings.cfg"


func new_main() -> Node:
	var main: Node = await super()
	main.army.animate = false
	main.caves.set_process(false)
	return main


func find_wall_line(main: Node) -> Vector2i:
	for y in range(6, main.model.height - 8):
		for x in range(8, main.model.width - 8):
			var start := Vector2i(x, y)
			var free_line := true
			for dx in 3:
				var c := start + Vector2i(dx, 0)
				if not main.territory.cells().has(c) or not main.model.is_free(c) or not main.army.walkable(c):
					free_line = false
					break
			if free_line and main.territory.cells().has(start + Vector2i(-1, 0)) \
					and main.army.walkable(start + Vector2i(-1, 0)) \
					and main.army.walkable(start + Vector2i(3, 0)) \
					and main.army.walkable(start + Vector2i(1, -2)) \
					and main.army.walkable(start + Vector2i(1, -1)) \
					and main.army.walkable(start + Vector2i(1, 1)) \
					and main.territory.cells().has(start + Vector2i(1, -1)) \
					and main.territory.cells().has(start + Vector2i(1, 1)) \
					and main.army.walkable(start + Vector2i(7, 0)) \
					and main.model.is_free(start + Vector2i(7, 0)):
				return start
	return Vector2i(-1, -1)


func walk(army, seconds: float) -> void:
	for _i in int(seconds * 20):
		army.step(0.05)


func walk_and_saw_wall(army, unit: Dictionary, seconds: float) -> bool:
	var saw_wall := false
	for _i in int(seconds * 20):
		army.step(0.05)
		if unit.elevated and army.wall_at(army.tile_of(unit)):
			saw_wall = true
	return saw_wall


func _initialize() -> void:
	SettingsStore.default_path = PATH
	var main: Node = await new_main()
	var economy: Economy = main.economy
	var army = main.army
	economy.resources.stock["wood"] = 500.0
	check(economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18)) == "", "place Keep to unlock town building")
	if not main.territory.has_keep():
		finish("wall tests")
		return
	var start := find_wall_line(main)
	check(start != Vector2i(-1, -1), "find three connected wall tiles inside the influence ring")
	if start == Vector2i(-1, -1):
		finish("wall tests")
		return
	var wall_type: Dictionary = main.catalog.get_type("wall")
	check(not wall_type.is_empty(), "wall type is loaded from building data")

	# The existing toolbar and placement path build the first section.
	check(main.toolbar.select_id("wall"), "wall is available in the existing toolbar")
	main.view.hover_cell = start
	main.view._try_place()
	check(main.model.building_at(start) != GridModel.NO_BUILDING, "toolbar places a wall section")
	for dx in [1, 2]:
		check(economy.try_place(wall_type, start + Vector2i(dx, 0)) == "", "place connected wall section %d" % dx)
	check(not army.walkable(start) and army.astar.is_point_solid(start), "wall stays solid to ground navigation")
	check(army.wall_component(start).size() == 3, "orthogonally connected sections form one wall route")

	# Ordinary ground routes avoid the wall, while the same tile is a valid
	# elevated destination for ranged soldiers.
	var melee_tile := start + Vector2i(1, -1)
	var melee: Dictionary = army.spawn("melee", melee_tile)
	check(economy.check_place(wall_type, melee_tile) == "Units in the way", "building placement respects a ground unit")
	var ground_goal := start + Vector2i(1, 1)
	var ground_path: Array[Vector2i] = army.path_for(melee, ground_goal)
	check(not ground_path.is_empty() and ground_path[-1] == ground_goal and not ground_path.has(start)
		and not ground_path.has(start + Vector2i(1, 0)) and not ground_path.has(start + Vector2i(2, 0))
		and ground_path.all(func(c): return army.walkable(c)),
		"ground-only navigation routes around a wall and never treats it as ground")
	army.order_move([melee], ground_goal)
	check(melee.path_modes.has(true), "Shieldman ordinary movement chooses a connected wall-top crossing")
	var melee_crossed := walk_and_saw_wall(army, melee, 15.0)
	check(melee_crossed and not melee.elevated and army.tile_of(melee) == ground_goal,
		"Shieldman automatically climbs, crosses the wall, and descends to its ground destination")
	army.kill(melee)
	var shield_probe: Dictionary = army.spawn("melee", melee_tile)
	var shield_ground_range: float = army.attack_range(shield_probe, {})
	army._select([shield_probe], false)
	check(army.order_at(army.center_of(start + Vector2i(1, 0))) == "wall",
		"Shieldman can still use an explicit wall order")
	walk(army, 10.0)
	check(shield_probe.elevated and is_equal_approx(army.attack_range(shield_probe, {}), shield_ground_range),
		"Shieldman traverses the platform without receiving the Archer wall range bonus")
	army.kill(shield_probe)

	# A queued ground waypoint is resolved through the same elevated route search.
	var queued_tile := start + Vector2i(1, -2)
	var queued_soldier: Dictionary = army.spawn("melee", queued_tile)
	var first_waypoint := start + Vector2i(1, -1)
	var queued_goal := start + Vector2i(1, 1)
	army.order_move([queued_soldier], first_waypoint)
	army.order_move([queued_soldier], queued_goal, true)
	check(queued_soldier.waypoints.size() == 1, "Shift-style move appends a ground waypoint")
	var queued_crossed := walk_and_saw_wall(army, queued_soldier, 30.0)
	check(queued_crossed and queued_soldier.waypoints.is_empty() and not queued_soldier.elevated
		and army.tile_of(queued_soldier) == queued_goal,
		"queued Shieldman waypoint crosses the wall and finishes on ground without getting stuck")
	army.kill(queued_soldier)

	var archer_auto: Dictionary = army.spawn("ranged", ground_goal)
	army.order_move([archer_auto], melee_tile)
	check(archer_auto.path_modes.has(true), "Archer ordinary movement chooses a connected wall-top crossing")
	var archer_crossed := walk_and_saw_wall(army, archer_auto, 15.0)
	check(archer_crossed and not archer_auto.elevated and army.tile_of(archer_auto) == melee_tile,
		"Archer automatically climbs, crosses the wall, and descends on an ordinary ground order")
	army.kill(archer_auto)

	var archer_tile: Vector2i = army.free_tiles_near(start + Vector2i(-2, 0), 1)[0]
	var archer: Dictionary = army.spawn("ranged", archer_tile)
	army._select([archer], false)
	check(army.order_at(army.center_of(start)) == "wall", "right click orders an archer onto a wall")
	check(archer.path_modes.has(true) and archer.goal_elevated, "wall route records its elevated section")
	walk(army, 10.0)
	check(archer.elevated and army.tile_of(archer) == start, "archer climbs up from adjacent clear ground")

	# A click on another connected section routes along the wall, then a ground
	# order takes the archer down and resumes normal ground movement.
	check(army.order_at(army.center_of(start + Vector2i(2, 0))) == "wall", "right click orders movement along connected wall")
	walk(army, 10.0)
	check(archer.elevated and army.tile_of(archer) == start + Vector2i(2, 0), "archer reaches the clicked section along the top")
	check(army.order_at(army.center_of(start + Vector2i(5, 1))) == "move", "right click on ground orders a descent")
	walk(army, 20.0)
	check(not archer.elevated and not army.wall_at(army.tile_of(archer)), "archer descends and continues on the ground")
	# Re-climb, remove one section, and restore it. A gap splits the elevated
	# graph without making any wall tile walkable to ground units.
	army._select([archer], false)
	army.order_at(army.center_of(start + Vector2i(2, 0)))
	walk(army, 10.0)
	main.toolbar.toggle_demolish()
	var gap := start + Vector2i(1, 0)
	main.view.hover_cell = gap
	main.view._try_remove()
	main.toolbar.toggle_demolish()
	check(main.model.building_at(gap) == GridModel.NO_BUILDING and not army.astar.is_point_solid(gap),
		"toolbar demolition opens the removed wall tile")
	check(army.wall_component(start).size() == 1 and army.wall_component(start + Vector2i(2, 0)).size() == 1,
		"a missing middle section splits the elevated route")
	army._select([archer], false)
	check(army.order_at(army.center_of(start)) == "wall", "an isolated archer can route off and re-enter across a gap")
	walk(army, 20.0)
	check(archer.elevated and army.tile_of(archer) == start, "archer travels around the broken connection on the ground")
	check(economy.try_place(wall_type, gap) == "" and army.astar.is_point_solid(gap), "rebuilding reconnects the wall and blocks ground navigation")

	# Elevated archers gain one tile of range and still use the existing arrow
	# projectile path, with the arrow originating at wall height.
	army._select([archer], false)
	army.order_at(army.center_of(start + Vector2i(2, 0)))
	walk(army, 10.0)
	var foe_cell := start + Vector2i(7, 0)
	var foe: Dictionary = army.spawn("burrowling", foe_cell, {"scan": 999.0})
	var hp_before: int = foe.hp
	army.order_attack([archer], foe)
	for _i in 10:
		army.step(0.05)
	var fired_from_wall: bool = not army.projectiles.is_empty() and archer.elevated \
		and army.projectiles[0].start.y < archer.pos.y - 10.0
	check(fired_from_wall, "archer fires a projectile from the elevated position")
	walk(army, 2.0)
	check(foe.hp < hp_before, "elevated archer can hit a target five tiles away")
	army.kill(foe)
	army._select([archer], false)
	army.order_at(army.center_of(start + Vector2i(0, 4)))
	walk(army, 10.0)
	check(not archer.elevated, "archer returns to clear ground before the capacity order")

	# Four selected archers cannot stack on three sections. The order fills
	# available capacity and reports a partial allocation.
	var group: Array = [archer]
	var extra_tiles: Array[Vector2i] = army.free_tiles_near(start + Vector2i(0, 4), 3)
	for c in extra_tiles:
		var extra: Dictionary = army.spawn("ranged", c)
		extra.scan = 999.0
		group.append(extra)
	check(group.size() == 4, "prepare four archers for a three-section wall")
	army._select(group, false)
	var capacity_result: String = army.order_at(army.center_of(start + Vector2i(1, 0)))
	var wall_goals: Array = group.filter(func(u): return army.wall_at(u.goal))
	var unique_goals := {}
	for u in wall_goals:
		unique_goals[u.goal] = true
	check(capacity_result == "wall_partial" and wall_goals.size() == 3 and unique_goals.size() == 3,
		"one soldier per section; a four-soldier order safely fills only three tiles")
	walk(army, 30.0)
	var held_cells: Array = group.filter(func(u): return u.elevated).map(func(u): return army.tile_of(u))
	var held_unique := {}
	for c in held_cells:
		held_unique[c] = true
	check(held_cells.size() == 3 and held_unique.size() == held_cells.size(), "all available sections are occupied without stacking")
	var outsider_tile: Vector2i = army.free_tiles_near(start + Vector2i(0, 5), 1)[0]
	var outsider: Dictionary = army.spawn("melee", outsider_tile)
	army._select([outsider], false)
	check(army.order_at(army.center_of(start + Vector2i(1, 0))) == "wall_full" and not outsider.elevated,
		"a Shieldman receives a safe full-capacity result without stacking on the wall")
	var occupied_wall_goal := start + Vector2i(1, -1)
	army.order_move([outsider], occupied_wall_goal)
	check(not outsider.path_modes.has(true), "a full wall does not admit another soldier onto an occupied section")
	walk(army, 30.0)
	check(not outsider.elevated and army.tile_of(outsider) == occupied_wall_goal,
		"a ground route stays usable around occupied wall sections")
	army.kill(outsider)
	army.order_move([group[0]], start + Vector2i(0, 5))
	walk(army, 15.0)
	var shield_saver_tile: Vector2i = army.free_tiles_near(start + Vector2i(0, 6), 1)[0]
	var shield_saver: Dictionary = army.spawn("melee", shield_saver_tile)
	army._select([shield_saver], false)
	check(army.order_at(army.center_of(start + Vector2i(1, 0))) == "wall", "Shieldman takes the newly freed wall section")
	walk(army, 15.0)
	check(shield_saver.elevated, "Shieldman can hold an elevated wall section")
	held_cells = group.filter(func(u): return u.elevated).map(func(u): return army.tile_of(u))

	# Full state round-trip preserves occupied wall positions. Older armies with
	# no elevation fields use safe ground defaults. Shieldmen also retain their
	# elevated state now that they can traverse walls.
	var saved: Dictionary = main.collect_state()
	var restored: Node = await new_main()
	restored.apply_save(saved)
	var restored_archers: Array = restored.army.soldiers().filter(func(u): return u.kind == "ranged")
	var restored_holders: Array = restored_archers.filter(func(u): return u.elevated)
	var restored_cells := {}
	for u in restored_holders:
		restored_cells[restored.army.tile_of(u)] = true
	check(restored_holders.size() == held_cells.size() and restored_cells.size() == restored_holders.size(),
		"save/load restores elevated archers without stacking")
	var restored_shield_holders: Array = restored.army.soldiers().filter(func(u): return u.kind == "melee" and u.elevated)
	check(restored_shield_holders.size() == 1 and restored.army.wall_at(restored.army.tile_of(restored_shield_holders[0])),
		"save/load restores an elevated Shieldman on a valid wall section")
	var legacy_tile: Vector2i = restored.army.free_tiles_near(start + Vector2i(0, 5), 1)[0]
	var legacy: Dictionary = restored.army.spawn("ranged", legacy_tile).duplicate(true)
	legacy.erase("elevated")
	legacy.erase("goal_elevated")
	legacy.erase("path_modes")
	restored.army.load_state({"units": [legacy]})
	var legacy_loaded: Dictionary = restored.army.soldiers()[0]
	check(not legacy_loaded.elevated and legacy_loaded.path_modes.is_empty(), "older save fields default to ordinary ground movement")

	# Breaking a section under an archer drops it safely and opens ground nav.
	var holder: Dictionary = group.filter(func(u): return u.elevated)[0]
	var broken_cell: Vector2i = army.tile_of(holder)
	var broken_id: int = main.model.building_at(broken_cell)
	main.building_hp.state[broken_id].hp = 1
	check(main.building_hp.damage(broken_id, 1), "lethal building damage destroys the occupied wall section")
	check(not holder.elevated and army.walkable(broken_cell) and not army.astar.is_point_solid(broken_cell),
		"destroyed section drops its archer and clears the ground tile")
	var occupied_tiles := {}
	var all_holders := group.duplicate()
	all_holders.append(shield_saver)
	for u in all_holders:
		var tile: Vector2i = army.tile_of(u)
		occupied_tiles[tile] = int(occupied_tiles.get(tile, 0)) + 1
	check(occupied_tiles.values().all(func(count): return count == 1), "destroying a wall section does not stack its occupants")

	main.queue_free()
	restored.queue_free()
	await frames(2)
	finish("wall tests")
