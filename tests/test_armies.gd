extends "res://tests/test_base.gd"
## The army model with no UI (HERMES_BRIEF step 3): flags of one kind of
## soldier, sized between 1 and every free soldier of that kind (capped at
## Armies.MAX_ARMY: 10, with at most 8 armies per town), deaths lowering the
## count and an empty army going, selection through a flag only, and saving
## (version 13) with a version 12 save loading every soldier free.
##   godot --headless --path . -s res://tests/test_armies.gd

const PATH := "user://test_armies.cfg"
const FILE := "user://test_armies_save.json"

var main: Node


func _cleanup() -> void:
	for p in [PATH, FILE]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _initialize() -> void:
	SettingsStore.default_path = PATH
	_cleanup()
	check(SaveGame.VERSION == 23, "save version is 23 (15 the construction sites; 16 the builder's load; 17 the builder count + crew, 18 the wolf, 19 its jobs and forms, 20 its orders, 21 its levels, 22 the weather's game_time, 23 the ruins)")
	await _test_first_flags()
	await _test_resize_and_limits()
	await _test_deaths_and_selection()
	await _test_orders_go_to_the_whole_army()
	await _test_colours()
	await _test_save_and_load()
	_cleanup()
	finish("army tests")


func prep() -> Node:
	var m: Node = await new_main()
	m.set_process(false)
	m.army.animate = false
	m.caves.set_process(false)
	m.raids.set_process(false)
	return m


## Somewhere free to stand: the middle of the land if it is walkable.
func spot(offset := 0) -> Vector2i:
	var b: Rect2i = main.model.bounds
	var c := Vector2i(b.position.x + b.size.x / 2 + offset, b.position.y + b.size.y / 2)
	if not main.army.walkable(c):
		for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
			if main.army.walkable(c + d):
				return c + d
	return c


func spawn_n(kind: String, n: int) -> Array:
	var out: Array = []
	var tiles: Array = main.army.free_tiles_near(spot(), n, [], null, 600, true)
	for t in tiles:
		out.append(main.army.spawn(kind, t))
	return out


# --- 1. making flags --------------------------------------------------------------
func _test_first_flags() -> void:
	main = await prep()
	var a: Armies = main.armies
	var arm = main.army
	spawn_n("melee", 10)
	spawn_n("ranged", 6)
	check(a.flags.is_empty(), "a new town has no armies")
	check(a.free_count("melee") == 10 and a.free_count("ranged") == 6, "all 16 soldiers are free (%d / %d)" % [a.free_count("melee"), a.free_count("ranged")])
	check(a.can_create("melee") == "", "a first Shieldman army can be made")
	var f1: Dictionary = a.create("melee", spot(), 4)
	check(not f1.is_empty(), "the flag is made")
	check(a.count_of(int(f1.id)) == 4, "it took 4 soldiers (%d)" % a.count_of(int(f1.id)))
	check(a.free_count("melee") == 6, "6 Shieldmen are still free")
	check(a.soldiers_of(int(f1.id)).all(func(u): return int(u.army) == int(f1.id)), "each member carries the flag's id")
	check(a.soldiers_of(int(f1.id)).all(func(u): return u.kind == "melee"), "one flag is one kind only")
	check(a.free_count("ranged") == 6, "the Archers are untouched")
	var f2: Dictionary = a.create("ranged", spot(3), 2)
	check(not f2.is_empty() and a.count_of(int(f2.id)) == 2, "an Archer flag takes Archers (%d)" % a.count_of(int(f2.id)))
	check(str(f1.colour) != str(f2.colour), "each flag has its own colour (%s / %s)" % [f1.colour, f2.colour])
	check(not a.flag_of(int(f1.id)).is_empty() and a.flag_of(int(f1.id)).tile == spot(), "the flag remembers where it was dropped")
	main.queue_free()
	await frames(2)


# --- 2. sizing: the ring -----------------------------------------------------------
func _test_resize_and_limits() -> void:
	main = await prep()
	var a: Armies = main.armies
	spawn_n("melee", 12)
	spawn_n("ranged", 5)
	var f: Dictionary = a.create("melee", spot(), 2)
	var id := int(f.id)
	check(a.MAX_ARMY == 10, "one army holds 10 soldiers")
	check(a.max_size_of(id) == 10, "the flag is capped at one army's 10, not at the 12 free Shieldmen (%d)" % a.max_size_of(id))
	check(a.resize(id, 7) == 7, "dragging out to 7 takes 5 more (now %d)" % a.count_of(id))
	check(a.resize(id, 99) == 10, "dragging past the cap stops at one army's 10 (%d)" % a.count_of(id))
	check(a.count_of(id) == 10 and a.free_count("melee") == 2, "10 in the army, 2 still free")
	check(a.free_count("ranged") == 5, "a Shieldman army can never take an Archer")
	var released_selected_zero := true
	for u in a.soldiers_of(id):
		if u.selected:
			released_selected_zero = false
	a.resize(id, 4)
	check(a.count_of(id) == 4 and a.free_count("melee") == 8, "dragging in to 4 lets 6 go (%d in, %d free)" % [a.count_of(id), a.free_count("melee")])
	check(a.free_units("melee").all(func(u): return int(u.army) == 0 and u.order == "idle"), "released soldiers are free and idle (they defend the town on their own)")
	# A kind with nobody free cannot make an army.
	check(a.can_create("ranged") == "", "an Archer army can still be made (5 free)")
	var fa: Dictionary = a.create("ranged", spot(6), 5)
	check(not fa.is_empty() and a.free_count("ranged") == 0, "it took every Archer")
	check(a.can_create("ranged") != "", "with every Archer taken no other can be made: %s" % a.can_create("ranged"))
	a.resize(int(fa.id), 0)
	check(a.flags.size() == 1 and a.free_count("ranged") == 5, "disbanded, the Archers are free again")
	# At most eight.
	for k in 7:
		var more: Dictionary = a.create("melee", spot(2 + k * 2), 1)
		check(not more.is_empty(), "army %d of eight is made" % (a.flags.size()))
	check(a.flags.size() == 8, "eight armies exist (%d)" % a.flags.size())
	check(a.can_create("melee") == "At most 8 armies",
		"the cap says so in its own words: %s" % a.can_create("melee"))
	check(a.create("melee", spot(20), 1).is_empty(), "a ninth army is refused")
	check(a.can_create("ranged") == "At most 8 armies", "the cap is the same for Archer armies")
	# 0 disbands.
	var before: int = a.flags.size()
	check(a.resize(id, 0) == 0 and a.flags.size() == before - 1, "dragging to 0 disbands the army (%d -> %d flags)" % [before, a.flags.size()])
	check(a.flag_of(id).is_empty() and a.free_count("melee") == 5, "its 4 soldiers are free again (%d free)" % a.free_count("melee"))
	main.queue_free()
	await frames(2)


# --- 3. deaths, empty armies, selection --------------------------------------------
func _test_deaths_and_selection() -> void:
	main = await prep()
	var a: Armies = main.armies
	var arm = main.army
	spawn_n("melee", 8)
	var f: Dictionary = a.create("melee", spot(), 3)
	var id := int(f.id)
	a.select(id)
	check(a.selected_id == id, "selecting the flag selects the army")
	check(a.selected_units().size() == 3 and arm.selected_units().size() == 3, "three soldiers are selected (%d)" % arm.selected_units().size())
	check(arm.selected_units().all(func(u): return int(u.army) == id), "only the flag's soldiers are selected")
	var victim: Dictionary = a.soldiers_of(id)[0]
	arm.kill(victim)
	await frames(1)
	check(a.count_of(id) == 2, "a death lowers the count (2 now)")
	check(not a.flag_of(id).is_empty(), "the flag stays while soldiers live")
	var rest: Array = a.soldiers_of(id)
	for u in rest:
		arm.kill(u)
	await frames(1)
	check(a.flag_of(id).is_empty(), "the last death removes the flag")
	check(arm.selected_units().is_empty(), "and the selection with it")
	# Selection never reaches a free soldier.
	var f2: Dictionary = a.create("melee", spot(2), 1)
	a.select(int(f2.id))
	var free: Array = a.free_units("melee")
	check(not free.is_empty(), "there are free soldiers (%d)" % free.size())
	check(free.all(func(u): return not u.selected), "a free soldier is never selected by an army")
	a.clear_selection()
	check(a.selected_id == 0 and arm.selected_units().is_empty(), "clearing the flag clears the selection")
	main.queue_free()
	await frames(2)


# --- 4. orders go to the whole army ------------------------------------------------
func _test_orders_go_to_the_whole_army() -> void:
	main = await prep()
	var a: Armies = main.armies
	var arm = main.army
	spawn_n("melee", 6)
	spawn_n("ranged", 4)
	var f: Dictionary = a.create("melee", spot(), 5)
	var id := int(f.id)
	a.select(id)
	var b: Rect2i = main.model.bounds
	var dest := Vector2i(b.position.x + 3, b.position.y + 3)
	var what: String = arm.order_at(center_of(dest))
	check(what == "move", "right click on the ground is a move order (%s)" % what)
	check(a.soldiers_of(id).all(func(u): return u.order == "move" or not u.path.is_empty()), "all 5 soldiers of the army got the order")
	check(a.free_units("melee").all(func(u): return u.order == "idle"), "the free Shieldman did not")
	check(a.free_units("ranged").all(func(u): return u.order == "idle"), "and neither did the Archers")
	a.clear_selection()
	check(arm.selected_units().is_empty(), "no selection, so order_at does nothing")
	check(arm.order_at(center_of(dest)) == "", "an order with no army selected is ignored")
	main.queue_free()
	await frames(2)


## Tile centre in world pixels (same as army.gd's).
func center_of(c: Vector2i) -> Vector2:
	return Vector2(c * 16) + Vector2(8, 8)


# --- 5. colours: one each, and a new flag takes the first free one -----------------

func _test_colours() -> void:
	main = await prep()
	var a: Armies = main.armies
	spawn_n("melee", 12)
	check(a.COLOURS.size() == 8, "eight flag colours (%d)" % a.COLOURS.size())
	var made: Array = []
	for k in 8:
		var f: Dictionary = a.create("melee", spot(2 + k * 2), 1)
		made.append(str(f.get("colour", "")))
	check(made.size() == 8 and made.all(func(c): return c != ""), "eight armies were made (%d)" % made.size())
	var uniq := {}
	for c in made:
		uniq[c] = true
	check(uniq.size() == 8, "no two living armies share a colour (%d of 8)" % uniq.size())
	check(made.slice(0, 4) == a.COLOURS.slice(0, 4),
		"armies 1-4 keep today's colours (%s)" % str(made))
	# Disband the third: the next flag takes the first colour no living flag uses.
	var third: String = made[2]
	a.resize(int(a.flags[2].id), 0)
	var again: Dictionary = a.create("melee", spot(30), 1)
	check(str(again.get("colour", "")) == third,
		"a new flag takes the freed colour (%s)" % again.get("colour", ""))
	check(str(a.flag_of(int(a.flags[0].id)).colour) == str(made[0]),
		"and the other armies keep theirs (%s)" % a.flag_of(int(a.flags[0].id)).colour)
	main.queue_free()
	await frames(2)


# --- 6. saving ---------------------------------------------------------------------
func _test_save_and_load() -> void:
	main = await prep()
	var a: Armies = main.armies
	spawn_n("melee", 7)
	spawn_n("ranged", 4)
	var f1: Dictionary = a.create("melee", spot(), 4)
	var f2: Dictionary = a.create("ranged", spot(2), 2)
	a.select(int(f1.id))
	var state: Dictionary = main.collect_state()
	check(state.has("flags") and state.flags.flags.size() == 2, "the save carries the two flags")
	check(state.army.units.filter(func(u): return int(u.get("army", 0)) == int(f1.id)).size() == 4, "and which soldier is in which")
	var why := SaveGame.write(FILE, state)
	check(why == "", "the save is written (%s)" % why)
	var read := SaveGame.read(FILE)
	check(read.ok and int(read.version) == SaveGame.VERSION, "it reads back as today's version (%d)" % int(read.version))
	var m2: Node = await new_main()
	m2.set_process(false)
	m2.army.animate = false
	m2.apply_save(read.state)
	var a2: Armies = m2.armies
	check(a2.flags.size() == 2, "both flags come back (%d)" % a2.flags.size())
	check(a2.count_of(int(f1.id)) == 4 and a2.count_of(int(f2.id)) == 2, "with their sizes (4 / 2)")
	check(a2.flag_of(int(f1.id)).tile == f1.tile, "and where they stood")
	check(a2.flag_of(int(f1.id)).colour == str(f1.colour), "and their colours")
	check(a2.selected_id == 0, "nothing is selected after a load")
	# Version 12: no "flags" and no per-soldier "army" -> every soldier free.
	var old: Dictionary = read.state.duplicate(true)
	old.erase("flags")
	for u in old.army.units:
		u.erase("army")
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	f.store_string(JSON.stringify({"game": "Corner Kingdoms", "version": 12, "saved_at": "2026-12-06 12:00:00",
		"play_time": 9.0, "state": JSON.from_native(old)}))
	f.close()
	var r12 := SaveGame.read(FILE)
	check(r12.ok and int(r12.version) == 12, "a version 12 file still reads (%s)" % str(r12.get("error", "")))
	var m3: Node = await new_main()
	m3.set_process(false)
	m3.army.animate = false
	m3.apply_save(r12.state)
	var a3: Armies = m3.armies
	check(a3.flags.is_empty(), "a version 12 save loads with no armies")
	check(a3.free_count("melee") == 7 and a3.free_count("ranged") == 4, "all 11 soldiers are free (%d / %d)" % [a3.free_count("melee"), a3.free_count("ranged")])
	a2.select(int(f1.id))
	var units_a2: Array = a2.selected_units()
	check(units_a2.size() == 4, "the loaded army can be selected again (%d)" % units_a2.size())
	m2.queue_free()
	m3.queue_free()
	main.queue_free()
	await frames(2)
