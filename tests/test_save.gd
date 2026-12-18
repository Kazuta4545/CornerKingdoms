extends "res://tests/test_base.gd"
## Save / Load through the real main scene. Run:
##   godot --headless --path . -s res://tests/test_save.gd
## Covers: test runs use their own save files, a busy game (buildings, stock,
## Barracks queue, hurt + selected + walking soldiers, cave waves, a dungeon
## run in progress with a broken door, dungeon view + cameras) saves and loads
## back into a fresh Main exactly the same, the loaded game keeps running,
## missing / broken / foreign / newer saves are refused without touching the
## game, the pause menu Save + Load buttons (Load asks twice, then the scene
## reloads with the save), and autosave (only once the Keep exists).

const TILE := 16


func new_main() -> Node:
	var main: Node = await super()
	freeze(main)
	return main


## Stop every clock: the tests move time by hand.
func freeze(main: Node) -> void:
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.dungeons.set_process(false)
	for w in main.dungeons.worlds.values():
		w.army.animate = false
		w.set_process(false)


func sim(main: Node, seconds: float, done: Callable = Callable()) -> void:
	var t := 0.0
	var dt := 1.0 / 30.0
	while t < seconds:
		freeze(main)
		main.army.step(dt)
		for w in main.dungeons.worlds.values():
			w.army.step(dt)
			w.tick(dt)
		main.dungeons.tick()
		t += dt
		if done.is_valid() and done.call():
			break


func remove_saves() -> void:
	for slot in [SaveGame.MANUAL, SaveGame.AUTO]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path_for(slot)))


func write_file(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## Deep compare; returns "" or the first difference found (floats to 1e-6).
func diff(a, b, where := "state") -> String:
	if typeof(a) != typeof(b):
		return "%s: type %s vs %s" % [where, type_string(typeof(a)), type_string(typeof(b))]
	match typeof(a):
		TYPE_DICTIONARY:
			if a.size() != b.size():
				return "%s: %d keys vs %d (%s / %s)" % [where, a.size(), b.size(), a.keys(), b.keys()]
			for k in a:
				if not b.has(k):
					return "%s: key %s missing" % [where, k]
				var d := diff(a[k], b[k], "%s.%s" % [where, k])
				if d != "":
					return d
		TYPE_ARRAY:
			if a.size() != b.size():
				return "%s: %d items vs %d" % [where, a.size(), b.size()]
			for i in a.size():
				var d := diff(a[i], b[i], "%s[%d]" % [where, i])
				if d != "":
					return d
		TYPE_FLOAT:
			if absf(a - b) > 1e-6:
				return "%s: %s vs %s" % [where, a, b]
		TYPE_VECTOR2:
			if a.distance_to(b) > 1e-6:
				return "%s: %s vs %s" % [where, a, b]
		_:
			if a != b:
				return "%s: %s vs %s" % [where, a, b]
	return ""


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	check(SaveGame.path_for(SaveGame.MANUAL) == "user://test_savegame.json"
		and SaveGame.path_for(SaveGame.AUTO) == "user://test_autosave.json",
		"tests save to their own files, never Jamie's savegame.json / autosave.json")
	remove_saves()
	var main := await new_main()
	await test_autosave_needs_keep(main)
	await build_busy_game(main)
	var state1: Dictionary = main.collect_state()
	await test_round_trip(main, state1)
	await test_bad_files(main)
	await test_menu_flow(main, state1)
	remove_saves()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	finish("save tests")


func test_autosave_needs_keep(main: Node) -> void:
	main._autosave_left = 0.01
	main._process(1.0)
	check(not SaveGame.exists(SaveGame.AUTO), "no autosave before the Keep exists")


## A game with something in every part of the save.
func build_busy_game(main: Node) -> void:
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	for id in e.resources.ids:
		e.resources.stock[id] = 140.0
	check(e.try_place(cat.get_type("keep"), Vector2i(22, 38)) == "", "Keep placed")
	main.territory.bonus = 99.0
	main.territory._dirty = true
	e.try_place(cat.get_type("house"), Vector2i(19, 37))
	e.try_place(cat.get_type("house"), Vector2i(19, 41))
	e.try_place(cat.get_type("farm"), Vector2i(26, 42))
	e.try_place(cat.get_type("road"), Vector2i(21, 42))
	e.try_place(cat.get_type("barracks"), Vector2i(26, 38))
	# A removed building leaves a gap in the ids (ids must survive the load).
	e.try_place(cat.get_type("house"), Vector2i(15, 37))
	e.try_remove(Vector2i(15, 37))
	var bid: int = main.model.building_at(Vector2i(26, 38))
	check(main.barracks.enqueue(bid, "melee") == "", "a party queued")
	main.barracks.tick(3.0)
	main.economy.tick(1.7)
	main.caves.tick(0.0)   # first waves out
	# Soldiers: two parties near Mossy Hollow.
	var hollow: Dictionary = main.caves.get_cave("hollow")
	var a: Array = main.army.spawn_party("melee", 3, hollow.tile + Vector2i(-2, 6))
	var b: Array = main.army.spawn_party("ranged", 3, hollow.tile + Vector2i(-6, 6))
	# Clear Mossy Hollow, hurt one enemy of Rootdeep (still has waves left).
	clear_cave(main, "hollow")
	var rd: Array = main.army.enemies().filter(func(x): return x.cave == "den")
	main.army.kill(rd[0])
	main.army.damage(rd[1], 3)
	# Party A into the Hollow dungeon; break the door; kill one skeleton.
	main.army._select(a, false)
	main.dungeons.send(a, hollow)
	await sim(main, 25.0, func(): return main.dungeons.worlds.has("hollow") and main.dungeons.worlds.hollow.soldier_count() == 3)
	var w: Node2D = main.dungeons.worlds.get("hollow")
	check(w != null and w.soldier_count() == 3 and w.run_active, "party A is in the dungeon, run going")
	w.army.damage(w.army.get_unit(w.door_uid), 999)   # the door breaks (no attacker)
	check(w.door_open, "door broken")
	var sk: Array = w.army.enemies().filter(func(u): return u.kind == "skeleton")
	w.army.kill(sk[0])
	w.army.damage(sk[1], 4)
	w.army.damage(w.army.get_unit(a[1].uid), 5)
	await sim(main, 0.5)
	# Party B: hurt, selected, walking.
	main.army.damage(b[0], 3)
	main.army._select(b, false)
	main.army.order_move(b, b[0].goal + Vector2i(0, 5))
	main.army.order_move([b[0]], b[0].goal + Vector2i(2, 3), true)
	await sim(main, 0.4)
	check(b.any(func(u): return main.army.is_moving(u)) and b[0].waypoints.size() == 1,
		"party B is mid-walk with a queued waypoint at save time")
	main.dungeons.show_view("hollow")
	main.camera.set_cam(Vector2i(16, 32))
	main.hud.toggle_minimap()
	main.play_time = 321.5
	freeze(main)


func test_round_trip(main: Node, state1: Dictionary) -> void:
	check(main.save_game(SaveGame.MANUAL) == "", "Save game writes the file")
	check(SaveGame.exists(SaveGame.MANUAL), "...user://test_savegame.json exists")
	var text := FileAccess.get_file_as_string(SaveGame.path_for(SaveGame.MANUAL))
	var doc = JSON.parse_string(text)
	check(doc is Dictionary and doc.get("game") == "Corner Kingdoms" and int(doc.get("version", 0)) == SaveGame.VERSION,
		"file is JSON with game name and the current version (%d)" % SaveGame.VERSION)
	check(not FileAccess.file_exists(SaveGame.path_for(SaveGame.MANUAL) + ".tmp"), "no temp file left behind")
	var r: Dictionary = SaveGame.read(SaveGame.path_for(SaveGame.MANUAL))
	check(r.ok, "the save reads back (%s)" % r.get("error", ""))
	check(diff(state1, r.state) == "", "file state == game state: %s" % diff(state1, r.state))
	# A fresh Main gets the save the way a Load does (pending, applied in _ready).
	main.process_mode = Node.PROCESS_MODE_DISABLED
	main.visible = false
	SaveGame.pending = {"state": r.state, "label": "Loaded save (test)", "scale": 1}
	var fresh: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(fresh)   # _ready applies it right here
	var state2: Dictionary = fresh.collect_state()
	check(SaveGame.pending.is_empty(), "pending save used up")
	check(diff(state1, state2) == "", "loaded game == saved game (everything): %s" % diff(state1, state2))
	check(fresh.model.get_all_buildings().keys() == main.model.get_all_buildings().keys(), "building ids kept")
	var bid: int = fresh.model.building_at(Vector2i(26, 38))
	check(fresh.barracks.queue_of(bid).size() == 1 and fresh.economy.reserved == 1, "one-soldier Barracks queue + held pop back")
	check(fresh.economy.stock_text() == main.economy.stock_text(), "stock bar text the same (%s)" % fresh.economy.stock_text())
	check(fresh.caves.get_cave("hollow").cleared and fresh.caves.cleared_count() == 1, "Mossy Hollow still cleared, no second reward")
	check(fresh.dungeons.viewing == "hollow" and fresh.dungeons.worlds.hollow.visible and not fresh.view.visible,
		"dungeon view restored")
	check(fresh.toolbar.train_open() and fresh.camera.map_size == fresh.dungeons.worlds.hollow.map_size_px() and fresh.hud.minimap.model == fresh.dungeons.worlds.hollow.model,
		"dungeon toolbar row, camera limits and minimap follow the loaded view")
	check(fresh.toolbar._status.text != "" and fresh.hud.view_button.text == "Town", "HUD button says Town")
	var fw: Node2D = fresh.dungeons.worlds.hollow
	check(fw.door_open and fw.model.terrain_at(fw.door_tile) == "" and fw.army.grid_ok(fw.army.astar, fw.door_tile),
		"broken door stays open (walkable)")
	check(fresh.camera.cam == Vector2i(16, 32), "dungeon camera position back (%s)" % fresh.camera.cam)
	check(not fresh.hud.visible, "minimap hidden as saved")
	check(fresh.economy.soldiers == 6, "population counts all 6 soldiers (%d)" % fresh.economy.soldiers)
	check(fresh.army.selected_units().size() == 3, "town selection back")
	var queued_state: Array = state1.army.units.filter(func(u): return not u.get("waypoints", []).is_empty())
	check(queued_state.size() == 1 and fresh.army.get_unit(queued_state[0].uid).waypoints.size() == 1,
		"the queued town waypoint comes back with its soldier")
	check(fresh.toolbar._status.text.begins_with("Loaded save"), "status line says loaded (%s)" % fresh.toolbar._status.text)
	# The loaded game keeps going: the walk finishes, the dungeon fight goes on.
	freeze(fresh)
	await sim(fresh, 12.0)
	var b2: Array = fresh.army.soldiers()
	check(b2.size() == 3 and b2.all(func(u): return not fresh.army.is_moving(u)), "party B finished its walk after loading")
	var foe: Dictionary = fw.army.enemies().filter(func(u): return u.kind == "skeleton")[0]
	var foe_hp: int = foe.hp
	fw.army.order_attack(fw.army.soldiers(), foe)
	await sim(fresh, 15.0, func(): return not fw.army.is_alive(foe.uid))
	check(not fw.army.is_alive(foe.uid) or foe.hp < foe_hp, "loaded dungeon soldiers can attack a skeleton (%d -> %d)" % [foe_hp, foe.hp])
	# Back to town view: the town camera is where it was saved.
	fresh.dungeons.show_view("")
	check(fresh.camera.cam == state1.camera, "town camera back (%s)" % fresh.camera.cam)
	fresh.queue_free()
	await frames(2)
	main.process_mode = Node.PROCESS_MODE_INHERIT
	main.visible = true
	freeze(main)


func test_bad_files(main: Node) -> void:
	var p := SaveGame.path_for(SaveGame.AUTO)
	current_scene = main
	var before: int = main.model.get_all_buildings().size()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	check(main.load_game(SaveGame.AUTO) == "No save yet", "missing save: 'No save yet'")
	write_file(p, "{ this is not json")
	check(main.load_game(SaveGame.AUTO) == "Save file is broken", "garbage: 'Save file is broken'")
	write_file(p, "")
	check(main.load_game(SaveGame.AUTO) == "Save file is broken", "empty file: broken")
	write_file(p, JSON.stringify({"game": "Other Game", "version": 1, "state": {}}))
	check(main.load_game(SaveGame.AUTO) == "Not a Corner Kingdoms save", "someone else's file refused")
	write_file(p, JSON.stringify({"game": "Corner Kingdoms", "version": 99, "state": {}}))
	check(main.load_game(SaveGame.AUTO) == "Save is from a newer version", "newer version refused")
	write_file(p, JSON.stringify({"game": "Corner Kingdoms", "version": 1, "state": JSON.from_native({"buildings": []})}))
	check(main.load_game(SaveGame.AUTO) == "Save file is broken", "cut-down state refused")
	# A real save with one unit's hp turned into text.
	var good := FileAccess.get_file_as_string(SaveGame.path_for(SaveGame.MANUAL))
	write_file(p, good.replace("\"s:hp\",\"i:", "\"s:hp\",\"s:"))
	check(main.load_game(SaveGame.AUTO) == "Save file is broken", "a unit with broken HP refused")
	await frames(3)
	check(current_scene == main and is_instance_valid(main) and main.model.get_all_buildings().size() == before,
		"after every refused load the game in progress is untouched")
	check(SaveGame.pending.is_empty(), "nothing left pending")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func test_menu_flow(main: Node, state1: Dictionary) -> void:
	current_scene = main
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path_for(SaveGame.MANUAL)))
	var menu: Control = main.menu
	main.open_menu()
	await frames(1)
	check(menu.is_open() and menu.load_button.disabled and menu.load_auto_button.disabled,
		"menu: Load buttons greyed out with no save files")
	check(menu.save_button.visible and menu.load_button.visible and menu.load_auto_button.visible,
		"menu has Save game / Load game / Load autosave")
	var mh: float = menu.message.size.y
	check(mh >= 2 * menu.message.get_line_height() and mh <= 2 * menu.message.get_line_height() + 4
		and Rect2(0, 0, 256, 256).encloses(menu.panel.get_global_rect()),
		"message space = 2 lines (%d px), menu inside the 256 px window (%s)" % [mh, menu.panel.get_global_rect()])
	menu.save_button.pressed.emit()
	check(SaveGame.exists(SaveGame.MANUAL) and menu.message.is_visible_in_tree() and menu.message.text.begins_with("Saved"),
		"Save game button saves and says so (%s)" % menu.message.text)
	check(not menu.load_button.disabled, "...and Load game is clickable now")
	check(paused and menu.is_open(), "the game stays paused, menu open")
	# Change the game after saving: the load must bring back the saved one.
	var saved_wood: float = main.economy.resources.get_amount("wood")
	main.economy.resources.stock["wood"] = 1.0
	var load_rect: Rect2 = menu.load_button.get_global_rect()
	menu.load_button.pressed.emit()
	await frames(2)
	check(menu.load_button.get_global_rect() == load_rect,
		"the Load button stays under the mouse for the second click (%s -> %s)" % [load_rect, menu.load_button.get_global_rect()])
	check(current_scene == main and menu.load_button.text == "Click to confirm",
		"first Load click only asks (%s)" % menu.load_button.text)
	menu.load_button.pressed.emit()
	await frames(4)
	var nm: Node = current_scene
	check(nm != null and nm != main and not is_instance_valid(main), "second click: the scene reloaded with the save")
	if nm == null or nm == main:
		return
	check(not paused and not nm.menu.is_open(), "loaded game is unpaused, menu closed")
	check(nm.model.get_all_buildings().size() == state1.buildings.size(), "loaded buildings (%d)" % nm.model.get_all_buildings().size())
	check(absf(nm.economy.resources.get_amount("wood") - saved_wood) < 1.0 and saved_wood > 2.0,
		"wood is the saved amount (%.1f), not the 1 set after saving (%.1f)" % [saved_wood, nm.economy.resources.get_amount("wood")])
	check(nm.dungeons.viewing == "hollow" and nm.dungeons.all_soldiers().size() == 3, "dungeon run back on screen")
	check(nm.toolbar._status.text.begins_with("Loaded save"), "status line: %s" % nm.toolbar._status.text)
	# Autosave: runs once the Keep exists, every 120 s of play. Dusk A-ui: a good
	# autosave shows the save badge and plays save_chime, and no "Autosaved" text.
	var SaveIcon = preload("res://scripts/save_icon.gd")
	SaveIcon.forced = 1
	nm.sfx.clear_log()
	freeze(nm)
	nm._autosave_left = 0.05
	nm._message_left = 0.0
	nm._process(0.1)
	check(SaveGame.exists(SaveGame.AUTO), "autosave written once the timer runs out")
	check(nm._autosave_left > 119.0, "...and the timer restarts at 120 s")
	check(nm.toolbar._status.text != "Autosaved", "no 'Autosaved' text on success (%s)" % nm.toolbar._status.text)
	check(nm.save_icon.showing(), "the save badge shows on the autosave")
	check(nm.sfx.requests.count("save_chime") == 1, "and save_chime plays (%s)" % str(nm.sfx.requests))
	SaveIcon.forced = -1
	nm.save_icon.stop()
	var ra: Dictionary = SaveGame.read(SaveGame.path_for(SaveGame.AUTO))
	check(ra.ok and ra.state.buildings.size() == state1.buildings.size(), "the autosave loads back")
	nm.open_menu()
	await frames(1)
	check(not nm.menu.load_auto_button.disabled, "Load autosave clickable now")
	nm.menu.close()
	nm.queue_free()
	await frames(2)
