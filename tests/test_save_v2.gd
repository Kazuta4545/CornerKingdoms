extends "res://tests/test_base.gd"
## Save version 2 (raids + biomes chat): the map, building HP, live raiders
## and raid countdowns, broken map objects and research are saved and come
## back; a version 1 file loads as Meadow with full HP, no raid and no
## research; a save for an unknown map is refused. Also the New game page
## (map picker). Uses user://test_savegame.json (never Jamie's saves).
##   godot --headless --path . -s res://tests/test_save_v2.gd

const PATH := "user://test_save_v2.cfg"


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path_for(SaveGame.MANUAL)))
	await _test_round_trip()
	await _test_v1_upgrade()
	await _test_unknown_map()
	await _test_picker()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path_for(SaveGame.MANUAL)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("save v2 tests")


func prep(map_id: String) -> Node:
	MapCatalog.pending_new = map_id
	var main: Node = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.research.set_process(false)
	main.dungeons.set_process(false)
	main.territory.bonus = 60.0
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.add(r, 2000)
	main.economy.base_population = 200
	return main


func place(main: Node, type: String, at: Vector2i) -> int:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	if why != "":
		print("  place %s at %s: %s" % [type, at, why])
	return main.model.building_at(at)


## Load the manual save into a fresh Main the way a Load does.
func load_fresh() -> Node:
	var r: Dictionary = SaveGame.read(SaveGame.path_for(SaveGame.MANUAL))
	if not r.ok:
		print("  read failed: ", r.error)
		return null
	SaveGame.pending = {"state": r.state, "label": "Loaded save (test)", "scale": 1}
	var m: Node = await new_main()
	m.set_process(false)
	m.army.animate = false
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.research.set_process(false)
	m.dungeons.set_process(false)
	return m


func _test_round_trip() -> void:
	var main: Node = await prep("greycrag_pass")
	place(main, "keep", Vector2i(13, 19))
	var house := place(main, "house", Vector2i(18, 22))
	var rid := place(main, "research", Vector2i(10, 23))
	main.building_hp.damage(house, 15)
	main.research.complete("masonry")
	main.research.start("lookouts")
	main.research.tick(12.0)
	var door: Dictionary = main.map_objects.object_at(Vector2i(31, 19))
	main.army.kill(main.army.get_unit(door.uid))
	clear_cave(main, "scree")
	var cave: Dictionary = main.caves.get_cave("scree")
	var u: Dictionary = main.army.spawn("melee", main.dungeons.mouth_of(cave) + Vector2i(0, 1))
	main.dungeons._go_down(u, cave)
	var w: Node2D = main.dungeons.worlds["scree"]
	w.army.kill(w.army.get_unit(u.uid))
	main.raids.tick(9.0)
	for i in 30:
		main.army.step(0.1)
	var u2: Dictionary = main.army.spawn("melee", main.dungeons.mouth_of(cave) + Vector2i(1, 1))
	main.dungeons._go_down(u2, cave)
	w.army.kill(w.army.get_unit(u2.uid))
	main.raids.tick(2.0)
	var st: Dictionary = main.collect_state()
	check(st.map == "greycrag_pass", "state has the map")
	check(st.building_hp.has(house) and int(st.building_hp[house][0]) == 35, "state has the hurt House (35/50)")
	check(st.research.done == ["masonry"] and st.research.current == "lookouts", "state has research")
	check(st.objects == [0], "state has the broken door")
	check(st.raids.pending.size() == 1 and main.raids.raiders().size() == 3, "mid-raid: 3 raiders out + one countdown")
	check(main.save_game(SaveGame.MANUAL) == "", "saved")
	var doc = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.path_for(SaveGame.MANUAL)))
	check(int(doc.version) == SaveGame.VERSION, "file says the current save version")
	var raider_hp: Array = main.raids.raiders().map(func(r): return [r.uid, r.hp, r.raid])
	var left: float = main.research.left
	main.queue_free()
	await frames(2)
	var m: Node = await load_fresh()
	check(m != null and m.map_id == "greycrag_pass" and m.biome.get("name") == "Mountain pass", "loads on Greycrag Pass")
	check(m.building_hp.hp_of(house) == 35 and m.building_hp.max_of(house) == 50, "House 35/50 (Masonry max HP)")
	check(m.building_hp.max_of(rid) == 63, "Research 50 -> 63 with Masonry")
	check(m.research.is_done("masonry") and m.research.current == "lookouts" and absf(m.research.left - left) < 0.2,
		"research: Masonry done, Lookouts in progress")
	check(m.raids.lookouts == false, "Lookouts not done yet")
	check(m.map_objects.objects[0].broken and m.model.terrain_at(Vector2i(31, 19)) == "", "the door stays broken")
	var back: Array = m.raids.raiders().map(func(r): return [r.uid, r.hp, r.raid])
	check(back == raider_hp, "the same 3 raiders, same HP and target")
	check(m.raids.pending.size() == 1, "the raid countdown is back")
	m.raids.tick(7.0)
	check(m.raids.raiders().size() == 6, "and climbs out on time")
	check(collect_equal(m.collect_state().building_hp, st.building_hp), "building HP round trip")
	m.queue_free()
	await frames(2)


func collect_equal(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for k in a:
		if not b.has(k) or int(a[k][0]) != int(b[k][0]):
			return false
	return true


func _test_v1_upgrade() -> void:
	var main: Node = await prep("meadow")
	place(main, "keep", Vector2i(22, 24))
	place(main, "house", Vector2i(18, 24))
	var st: Dictionary = main.collect_state()
	for k in ["map", "building_hp", "raids", "objects", "research"]:
		st.erase(k)
	var f := FileAccess.open(SaveGame.path_for(SaveGame.MANUAL), FileAccess.WRITE)
	f.store_string(JSON.stringify({"game": "Corner Kingdoms", "version": 1, "saved_at": "2026-11-29 12:00:00",
		"play_time": 10.0, "state": JSON.from_native(st)}, "", true, true))
	f.close()
	main.queue_free()
	await frames(2)
	var r: Dictionary = SaveGame.read(SaveGame.path_for(SaveGame.MANUAL))
	check(r.ok and r.version == 1, "a version 1 save still reads")
	check(r.state.map == "meadow" and r.state.building_hp.is_empty() and r.state.raids.is_empty()
		and r.state.objects.is_empty() and r.state.research.is_empty(), "upgrade 1 -> 2: Meadow, full HP, no raid, no objects, no research")
	var m: Node = await load_fresh()
	check(m.map_id == "meadow" and m.model.get_all_buildings().size() == 2, "v1 save loads on Meadow with its buildings")
	var full := true
	for id in m.model.get_all_buildings():
		if m.building_hp.has_hp(id) and m.building_hp.is_damaged(id):
			full = false
	check(full and m.raids.pending.is_empty() and m.raids.raiders().is_empty() and m.research.done.is_empty(),
		"full HP, no raid, no research")
	check(m.raids.faction_state.stage == 0 and m.raids.faction_state.next_in > 295.0
		and m.raids.faction_state.next_in <= 300.0,
		"a version 1 save receives a safe northern faction countdown")
	m.queue_free()
	await frames(2)


func _test_unknown_map() -> void:
	var main: Node = await prep("meadow")
	place(main, "keep", Vector2i(22, 24))
	var st: Dictionary = main.collect_state()
	st.map = "no_such_map"
	SaveGame.write(SaveGame.path_for(SaveGame.MANUAL), st)
	check(main.load_game(SaveGame.MANUAL) == "Save is for an unknown map", "a save for an unknown map is refused")
	check(main.is_inside_tree() and main.territory.has_keep(), "the game in progress is untouched")
	main.queue_free()
	await frames(2)


func _test_picker() -> void:
	var main: Node = await prep("glacier_teeth")
	var menu = main.menu
	var asked := [""]
	menu.on_new_game = func(id): asked[0] = id
	main.open_menu()
	await frames(2)
	check(menu.new_button.visible, "menu page has New game")
	var vp := Rect2(Vector2.ZERO, Vector2(256, 256))
	check(vp.encloses(menu.panel.get_global_rect()), "menu page still fits 256 px")
	click_control(menu.new_button)
	await frames(2)
	check(menu.new_page.visible and not menu.main_page.visible, "New game page opens")
	check(menu.new_name.text == "Glacier Teeth" and menu.new_count.text == "2/3", "starts on the map being played (%s %s)" % [menu.new_name.text, menu.new_count.text])
	check(menu.new_info.text == "Tundra, 2 caves", "biome + caves: %s" % menu.new_info.text)
	check(menu.new_preview.texture != null and menu.new_preview.texture.get_size() == Vector2(48, 64)
		and menu.new_preview.get_global_rect().size == Vector2(96, 128), "preview 48x64 shown at exactly 2x")
	check(vp.encloses(menu.panel.get_global_rect()), "New game page fits 256 px (%s)" % str(menu.panel.get_global_rect()))
	var ids: Array = MapCatalog.ids()
	var at: int = ids.find(str(menu.selected_map()))
	click_control(menu.new_next)
	await frames(1)
	check(at == 1 and menu.selected_map() == ids[(at + 1) % ids.size()],
		"> goes to the next map (%d/%d)" % [(at + 1) % ids.size() + 1, ids.size()])
	for i in at + 2:
		click_control(menu.new_prev)
	await frames(1)
	check(menu.selected_map() == ids[ids.size() - 1] and menu.new_count.text == "%d/%d" % [ids.size(), ids.size()],
		"< wraps round to the last map (%d/%d)" % [ids.size(), ids.size()])
	click_control(menu.new_start)
	await frames(1)
	check(asked[0] == "" and menu.new_start.text == "Click to confirm", "first Start click asks")
	click_control(menu.new_start)
	await frames(1)
	check(asked[0] == ids[ids.size() - 1], "second click starts that map (%s)" % asked[0])
	key(KEY_ESCAPE)
	await frames(1)
	check(menu.main_page.visible, "Esc goes back to the menu page")
	menu.close()
	# From the "Your Keep fell" page: New game -> picker -> Back returns there.
	menu.show_fallen()
	await frames(1)
	click_control(menu.fallen_new)
	await frames(1)
	check(menu.new_page.visible, "Keep fell page: New game opens the picker")
	click_control(menu.new_start)
	await frames(1)
	check(asked[0] == "glacier_teeth", "from the fallen page Start needs one click (game already lost): %s" % asked[0])
	click_control(menu.new_back)
	await frames(1)
	check(menu.fallen_page.visible, "Back returns to the Keep fell page")
	paused = false
	# A real new game on a picked map: the scene reloads on it.
	main.queue_free()
	await frames(2)
	MapCatalog.pending_new = "ashfall_caldera"
	var m2: Node = await new_main()
	check(m2.map_id == "ashfall_caldera" and m2.view.terrain.biome == "volcanic", "a New game starts on the picked map")
	check(MapCatalog.pending_new == "", "the pick is used once")
	m2.queue_free()
	await frames(2)
	var m3: Node = await new_main()
	check(m3.map_id == "meadow", "a plain start is Meadow again")
	m3.queue_free()
	await frames(2)
