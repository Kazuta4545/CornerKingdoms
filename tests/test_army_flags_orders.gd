extends "res://tests/test_base.gd"
## Armies (flags) doing the four jobs that used to be soldier jobs (HERMES_BRIEF
## step 6): manning a wall, going down a dungeon as a whole army, breaking the
## sealed door, and fighting a raid. Everything is selected through a flag and
## ordered with a real right click - no soldier is ever clicked.
##   godot --headless --path . -s res://tests/test_army_flags_orders.gd

const PATH := "user://test_army_flags_orders.cfg"

var main: Node
var a: Armies
var melee_flag := 0
var ranged_flag := 0


func place(type: String, at: Vector2i) -> int:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	check(why == "", "place %s at %s (%s)" % [type, at, why])
	return main.model.building_at(at)


func walk(seconds: float) -> void:
	for _i in int(seconds * 20):
		main.army.step(0.05)
		for w in main.dungeons.worlds.values():
			w.army.step(0.05)
			w.tick(0.05)
		main.dungeons.tick()


## Click the corner button of flag `id`.
func press_corner(id: int) -> void:
	for e in main.hud.flag_buttons:
		if e.button.visible and int(e.id) == id:
			click(MOUSE_BUTTON_LEFT, e.button.get_global_rect().get_center())
			return
	check(false, "no corner flag for army %d" % id)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.toolbar.deselect()
	var e: Economy = main.economy
	a = main.armies
	for r in ["food", "wood", "stone", "gold"]:
		e.resources.caps.erase(r)
		e.resources.stock[r] = 900.0
	e.base_population = 60
	e.try_place(main.catalog.get_type("keep"), Vector2i(22, 38))
	e.try_place(main.catalog.get_type("barracks"), Vector2i(26, 38))
	# 4 Shieldmen and 4 Archers waiting by the Barracks.
	var tiles: Array = main.army.free_tiles_near(Vector2i(24, 45), 10, [], null, 900, true)
	for i in tiles.size():
		if i < 4 or i >= 8:
			main.army.spawn("melee", tiles[i])
		else:
			main.army.spawn("ranged", tiles[i])
	melee_flag = int(a.create("melee", Vector2i(20, 44), 4).id)
	ranged_flag = int(a.create("ranged", Vector2i(18, 44), 4).id)
	check(melee_flag != 0 and ranged_flag != 0, "two armies ready (4 Shieldmen, 4 Archers)")
	main.camera.set_cam(Vector2i(200, 520))
	await frames(1)

	await _wall()
	await _dungeon_and_door()
	await _raid()
	main.queue_free()
	finish("army flag order tests")


# --- A: man a wall ----------------------------------------------------------------
func _wall() -> void:
	# Three connected wall sections inside the influence ring, open around them.
	var start := Vector2i(-1, -1)
	for y in range(10, main.model.height - 8):
		for x in range(8, main.model.width - 8):
			var ok := true
			for dx in 3:
				var c := Vector2i(x + dx, y)
				if not main.territory.cells().has(c) or not main.model.is_free(c) or not main.army.walkable(c):
					ok = false
					break
			if ok and main.army.walkable(Vector2i(x + 1, y - 1)) and main.army.walkable(Vector2i(x + 1, y + 1)) \
					and main.territory.cells().has(Vector2i(x + 1, y - 1)):
				start = Vector2i(x, y)
				break
		if start != Vector2i(-1, -1):
			break
	check(start != Vector2i(-1, -1), "found a free line for a wall")
	if start == Vector2i(-1, -1):
		return
	for dx in 3:
		place("wall", start + Vector2i(dx, 0))
	main.camera.jump_to(Vector2(start * 16))
	await frames(1)
	press_corner(ranged_flag)
	check(a.selected_id == ranged_flag and main.army.selected_units().size() == 4, "the Archer flag selects all 4 Archers")
	click(MOUSE_BUTTON_RIGHT, tile(start.x + 1, start.y))
	var archers: Array = a.units_in(main.army, ranged_flag)
	var ordered: int = archers.filter(func(u): return u.order != "idle").size()
	check(ordered >= 3, "right click on the wall orders the whole army (%d of 4: %s)" %
		[ordered, archers.map(func(u): return u.order)])
	check(a.units_in(main.army, melee_flag).all(func(u): return u.order == "idle"), "the Shieldman army is not ordered")
	walk(14.0)
	check(archers.any(func(u): return u.elevated and main.army.wall_at(main.army.tile_of(u))),
		"Archers climb the wall and stand on it")


# --- B + C: the whole army goes down; the door -------------------------------------------------
func _dungeon_and_door() -> void:
	var cave: Dictionary = clear_cave(main, "hollow")
	check(cave.cleared, "Hollow Crypt cleared")
	main.camera.jump_to(Vector2(cave.tile * 16))
	press_corner(melee_flag)
	check(a.selected_id == melee_flag, "the Shieldman flag is selected")
	click(MOUSE_BUTTON_RIGHT, tile(cave.tile.x + 1, cave.tile.y + 1))
	check(main.dungeons.entering.size() == 4, "right click a cleared cave: all 4 head for it (%d)" % main.dungeons.entering.size())
	check(a.units_in(main.army, melee_flag).all(func(u): return u.order == "move"), "every soldier of the army walks in")
	for _i in 1800:
		main.army.step(1.0 / 30.0)
		main.dungeons.tick()
		if main.dungeons.soldiers_inside() >= 4:
			break
	check(main.dungeons.soldiers_inside() == 4, "all 4 are in the dungeon (%d)" % main.dungeons.soldiers_inside())
	check(main.dungeons.viewing == "hollow", "the view follows them down")
	var w: Node2D = main.dungeons.worlds["hollow"]
	check(w.army.selected_units().size() == 4, "the army is still selected down there (%d)" % w.army.selected_units().size())
	check(a.units_in(main.army, melee_flag).is_empty(), "and no Shieldman is left in the town")

	# The sealed door: right click it and the whole army attacks it.
	var door: Dictionary = w.army.get_unit(w.door_uid)
	check(not door.is_empty(), "the door is there")
	main.camera.jump_to(door.pos)
	await frames(1)
	click(MOUSE_BUTTON_RIGHT, scr(door.pos))
	var sel: Array = w.army.selected_units()
	check(sel.size() == 4 and sel.all(func(u): return u.order == "attack" and u.target == w.door_uid),
		"right click the door: the whole army targets it (%d)" % sel.size())
	w.army.damage(door, 999)
	await frames(1)
	check(w.door_open, "the door breaks: %s" % w.door_open)
	# The boss would kill them at the open door; it dies so the army can walk back.
	w.army.kill(w.army.get_unit(w.boss_uid))

	# L / Leave: the whole army comes back together.
	key(KEY_L)
	check(w.army.selected_units().all(func(u): return u.leaving), "L sends the whole army to the stair")
	for _i in 900:
		walk(0.1)
		if main.dungeons.soldiers_inside() == 0:
			break
	check(main.dungeons.soldiers_inside() == 0 and a.units_in(main.army, melee_flag).size() == 4,
		"all 4 come back to the town (%d)" % a.units_in(main.army, melee_flag).size())
	check(main.dungeons.viewing == "" and main.hud.flag_source == null, "back in the town view")


# --- D: a raid ---------------------------------------------------------------
func _raid() -> void:
	# A failed run puts raiders on the way (a different cave: Hollow is cleared).
	var w2: Node2D = main.dungeons.world("pit")
	check(w2 != null, "Ember Pit's dungeon layout loads")
	main.raids.on_run_failed(w2)
	check(main.raids.pending.size() > 0, "a failed run sends a raid")
	main.raids.tick(30.0)
	var rs: Array = main.raids.raiders()
	check(not rs.is_empty(), "raiders are out (%d)" % rs.size())
	if rs.is_empty():
		return
	main.camera.set_cam(Vector2i(512, 400))
	await frames(1)
	press_corner(melee_flag)
	check(a.selected_id == melee_flag, "the flag selects the army to defend")
	# A mouse right click on the town: a dungeon world created for a raid but
	# never shown used to swallow every press meant for the town.
	main.camera.set_cam(Vector2i(0, 0))
	await frames(1)
	click(MOUSE_BUTTON_RIGHT, tile(10, 10))
	var moved: Array = a.units_in(main.army, melee_flag)
	check(moved.all(func(x): return x.order == "move"), "a town right click orders the whole selected army (%d of 4)"
		% moved.filter(func(x): return x.order == "move").size())
	# Then the touch / long-press entry point (grid_view.secondary_click): the
	# same _secondary() the mouse path uses.
	main.view.secondary_click(scr(rs[0].pos))
	var army: Array = a.units_in(main.army, melee_flag)
	check(army.all(func(x): return x.order == "attack" and x.target == rs[0].uid),
		"right click a raider: the whole army attacks it (%d)" % army.filter(func(x): return x.order == "attack").size())
	check(a.free_count("melee") == 2 and not a.free_units("melee").any(func(x): return x.order == "attack"),
		"the 2 free Shieldmen are not ordered (they defend on their own)")
