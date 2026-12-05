extends "res://tests/test_base.gd"
## Building HP: numbers from the data, hits, the hit flash, the HP bar state,
## regen out of combat, destruction (no refund, paths re-open, sounds,
## message), indestructible Road/Pond, pause, and the "Your Keep fell" page.
##   godot --headless --path . -s res://tests/test_building_hp.gd

const PATH := "user://test_building_hp.cfg"

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	# The suite loop shares user://, and another suite's save would leave this
	# one's "Your Keep fell" page with something to load (it greys the Load
	# buttons only when neither slot exists), so start from no saves.
	for slot in [SaveGame.MANUAL, SaveGame.AUTO]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path_for(slot)))
	main = await new_main()
	main.territory.bonus = 60.0
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.add(r, 5000)
	main.economy.base_population = 200
	_test_data()
	_place("keep", Vector2i(22, 18))
	await _test_hit_and_regen()
	await _test_destroy()
	_test_indestructible()
	_test_mult()
	await _test_pause()
	await _test_keep_fell()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("building hp tests")


func _place(type: String, at: Vector2i) -> int:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	if why != "":
		print("  place %s at %s: %s" % [type, at, why])
	return main.model.building_at(at)


func _test_data() -> void:
	var want := {"house": 40, "farm": 30, "storehouse": 30, "woodcutter": 20, "quarry": 50, "market": 50,
		"manor": 70, "keep": 150, "barracks": 60}
	var bad := []
	for id in want:
		if main.building_hp.max_for(id) != want[id]:
			bad.append(id)
	check(bad.is_empty(), "max HP from buildings.json %s" % str(bad))
	check(main.building_hp.max_for("road") == 0 and main.building_hp.max_for("pond") == 0,
		"Road and Pond have no HP (indestructible)")
	check(main.building_hp.regen_after == 8.0 and main.building_hp.regen_every == 2.0
		and main.building_hp.regen_amount == 1, "regen numbers from the data: +1 every 2 s after 8 s")


func _test_hit_and_regen() -> void:
	var bh = main.building_hp
	var id := _place("house", Vector2i(18, 18))
	check(id != 0 and bh.hp_of(id) == 40 and bh.max_of(id) == 40, "new House 40/40")
	check(not bh.is_damaged(id), "full HP: no bar")
	main.sfx.requests.clear()
	var destroyed: bool = bh.damage(id, 10)
	check(not destroyed and bh.hp_of(id) == 30, "hit for 10: 30/40")
	check(bh.is_damaged(id), "hurt: HP bar shows")
	check(bh.state[id].flash == 2, "hit flash on for 2 frames")
	check(main.sfx.requests.has("building_hit"), "hit sound asked for")
	check(main.model.building_at(Vector2i(18, 18)) == id, "still standing")
	bh.tick(0.016)
	bh.tick(0.016)
	check(bh.state[id].flash == 0, "flash gone after 2 frames")
	check(ResourceLoader.exists("res://assets/sprites/buildings/house_w.png"), "flash sprite exists")
	for i in 78:
		bh.tick(0.1)   # 7.8 s + the two frames: still under 8 s since the hit
	check(bh.hp_of(id) == 30, "no regen before 8 s out of combat (%d)" % bh.hp_of(id))
	for i in 25:
		bh.tick(0.1)   # past 8 s, then 2 s of regen
	check(bh.hp_of(id) == 31, "+1 HP after 8 s + 2 s (%d)" % bh.hp_of(id))
	bh.damage(id, 1)
	for i in 90:
		bh.tick(0.1)
	check(bh.hp_of(id) == 30, "a new hit restarts the 8 s wait (%d)" % bh.hp_of(id))
	for i in 1000:
		bh.tick(0.1)
	check(bh.hp_of(id) == 40 and not bh.is_damaged(id), "regen stops at full HP")
	main.view.queue_redraw()
	await frames(2)


func _test_destroy() -> void:
	var bh = main.building_hp
	var id := _place("storehouse", Vector2i(26, 18))
	var tile := Vector2i(26, 18)
	check(not main.army.walkable(tile), "Storehouse tile solid for soldiers")
	var stock: Dictionary = main.economy.resources.stock.duplicate()
	var got := [0, {}]
	var cb := func(i, info): got[0] = i; got[1] = info
	bh.destroyed.connect(cb)
	main.sfx.requests.clear()
	check(bh.damage(id, 100), "big hit destroys it")
	bh.destroyed.disconnect(cb)
	check(main.model.building_at(tile) == 0, "gone from the grid")
	check(got[0] == id and got[1].get("type") == "storehouse", "destroyed signal with its info")
	check(main.economy.resources.stock == stock, "no refund")
	check(main.army.walkable(tile) and not main.army.astar.is_point_solid(tile), "path re-opens on its tile")
	check(main.sfx.requests.has("building_collapse") and not main.sfx.requests.has("demolish"),
		"collapse sound, not the demolish sound")
	check(main.toolbar._status.text == "Storehouse destroyed!", "status line: %s" % main.toolbar._status.text)
	check(not bh.state.has(id), "its HP record is gone")
	check(not bh.damage(id, 5), "hitting a gone building does nothing")


func _test_indestructible() -> void:
	var bh = main.building_hp
	var id := _place("road", Vector2i(20, 24))
	check(id != 0 and not bh.has_hp(id), "Road has no HP")
	check(not bh.damage(id, 999) and main.model.building_at(Vector2i(20, 24)) == id, "Road can't be destroyed")
	var pid := _place("pond", Vector2i(21, 24))
	check(pid != 0 and not bh.damage(pid, 999), "Pond can't be destroyed")


func _test_mult() -> void:
	var bh = main.building_hp
	var id := _place("farm", Vector2i(15, 22))
	bh.damage(id, 10)
	bh.set_hp_mult(1.25)
	check(bh.max_of(id) == 38 and bh.hp_of(id) == 28, "x1.25 max HP: Farm 30 -> 38, hurt 20 -> 28 (%d/%d)" % [bh.hp_of(id), bh.max_of(id)])
	var keep: int = main.territory.keep_id()
	check(bh.max_of(keep) == 188, "Keep 150 -> 188")
	bh.set_hp_mult(1.0)
	check(bh.max_of(id) == 30 and bh.hp_of(id) == 20, "back to x1: 20/30")
	bh.set_regen_mult(2.0)
	check(bh.regen_interval() == 1.0, "regen x2: every 1 s")
	bh.set_regen_mult(1.0)


func _test_pause() -> void:
	var bh = main.building_hp
	var id := _place("market", Vector2i(26, 22))
	bh.damage(id, 20)
	bh.regen_after = 0.0
	bh.regen_every = 0.05
	paused = true
	await frames(20)   # paused frames: the tree does not call the city's tick
	check(bh.hp_of(id) == 30, "paused: no regen (%d)" % bh.hp_of(id))
	paused = false
	# Deterministic on purpose: awaiting a real 0.4 s window flaked in the
	# full-suite loop (a 0.05 s regen tick can be missed under load), so tick
	# the same way every other check here does.
	bh.tick(0.25)
	check(bh.hp_of(id) > 30, "unpaused: regen runs again (%d)" % bh.hp_of(id))
	bh.regen_after = 8.0
	bh.regen_every = 2.0


func _test_keep_fell() -> void:
	var bh = main.building_hp
	var keep: int = main.territory.keep_id()
	var asked := [0]
	main.menu.on_new_game = func(_id): asked[0] += 1
	var fell := [false]
	bh.keep_fell.connect(func(): fell[0] = true)
	bh.damage(keep, 9999)
	await frames(2)
	check(fell[0] and not main.territory.has_keep(), "Keep destroyed: keep_fell")
	var m = main.menu
	check(m.is_open() and m.fallen and m.fallen_page.visible and not m.main_page.visible, "'Your Keep fell' page shows")
	check(paused, "game paused")
	check(m.fallen_load.disabled and m.fallen_load_auto.disabled, "Load buttons greyed out with no saves")
	var vp := Rect2(Vector2.ZERO, Vector2(256, 256))
	check(vp.encloses(m.panel.get_global_rect()), "fallen page fits 256 px")
	key(KEY_ESCAPE)
	await frames(2)
	check(m.is_open() and m.fallen_page.visible, "Esc can't close it")
	m.close()
	check(m.is_open(), "close() can't close it either")
	click_control(m.fallen_new)
	await frames(2)
	check(m.new_page.visible, "New game button opens the map picker")
	click_control(m.new_start)
	await frames(2)
	check(asked[0] == 1, "Start there asks for a new game")
	check(m.fallen_exit.visible, "Exit shown on desktop")
	paused = false
