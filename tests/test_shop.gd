extends "res://tests/test_base.gd"
## Village mode, part 1 (Villages chat): the per-city shop (B opens/closes the
## build menu, locked buildings and their goals, per-city unlocks, quest
## unlocks for one or every city), the village switch itself, and influence
## from every building.
##   godot --headless --path . -s res://tests/test_shop.gd

const PATH := "user://test_shop.cfg"
const Village := preload("res://scripts/village.gd")
const KEEP_AT := Vector2i(23, 19)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	await _test_switch_off()
	Village.forced = 1
	var main: Node = await new_main()
	await _test_shop_basics(main)
	await _test_locks(main)
	await _test_escape_and_keys(main)
	await _test_cities(main)
	main.free()
	await _test_influence()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("shop tests")


func rich(main: Node) -> void:
	for t in main.towns:
		t.economy.base_storage = -1.0
	for t in main.towns:
		t.economy.update_caps()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 5000.0


## First free spot for `type` (nearest the Keep), placed and paid. "" = ok.
func build(main: Node, type: String) -> String:
	var bt: Dictionary = main.catalog.get_type(type)
	var kc := Vector2(main.towns[0].map_data.get("start_camera_tile", [24, 20])[0], 20)
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in main.model.height:
		for x in main.model.width:
			var o := Vector2i(x, y)
			if main.economy.check_place(bt, o) == "":
				var d := Vector2(o).distance_to(kc)
				if d < best_d:
					best_d = d
					best = o
	if best.x < 0:
		return "no spot"
	return main.economy.try_place(bt, best)


func index_of(main: Node, id: String) -> int:
	return main.toolbar.type_ids().find(id)


func _test_switch_off() -> void:
	check(not Village.on(), "village mode is off under a test script (old suites and sims)")
	var m: Node = await new_main()
	check(m.village == null and not m.toolbar.shop_mode, "old-suite game: no village node, no shop mode")
	check(m.toolbar._row.visible and m.toolbar._closed_row == null, "old-suite game: building row shows as before")
	key(KEY_B)
	await frames(1)
	check(m.toolbar._row.visible, "B does nothing without village mode")
	check(m.territory.default_radius.is_empty(), "no influence by size without village mode")
	m.free()
	Village.forced = 1
	check(Village.on(), "forced = 1 turns it on")
	Village.forced = 0
	check(not Village.on(), "forced = 0 turns it off")
	Village.forced = -1


func _test_shop_basics(main: Node) -> void:
	var tb = main.toolbar
	check(main.village != null and tb.shop_mode, "village game: shop mode on")
	check(tb.shop_open and tb._row.visible and not tb._closed_row.visible, "before the Keep the shop is open on the Keep")
	check(tb.has_selection() and main._selected.get("id", "") == "keep", "Keep tool selected")
	rich(main)
	check(main.economy.try_place(main.catalog.get_type("keep"), KEEP_AT) == "", "Keep placed")
	await frames(1)
	check(not tb.shop_open and not tb._row.visible and tb._closed_row.visible, "the Keep closes the shop")
	var r: Rect2 = tb.shop_button.get_global_rect()
	var win := Rect2(Vector2.ZERO, main.get_viewport().get_visible_rect().size)
	check(tb.shop_button.is_visible_in_tree() and win.encloses(r) and r.position.y >= win.size.y - main.STRIP,
		"Shop [B] button inside the window, in the toolbar strip")
	check(tb.shop_toggle != null and tb.shop_toggle.is_visible_in_tree() and win.encloses(tb.shop_toggle.get_global_rect()),
		"shop toggle in the status line")
	check(int(tb.get_combined_minimum_size().y) <= main.STRIP, "toolbar still fits the 48 px strip (closed)")
	key(KEY_B)
	await frames(1)
	check(tb.shop_open and tb._row.visible and not tb._closed_row.visible, "B opens the shop")
	check(int(tb.get_combined_minimum_size().y) <= main.STRIP, "toolbar still fits the 48 px strip (open)")
	key(KEY_B)
	await frames(1)
	check(not tb.shop_open, "B closes it")
	click_control(tb.shop_button)
	await frames(1)
	check(tb.shop_open, "clicking Shop [B] opens it")
	click_control(tb.shop_toggle)
	await frames(1)
	check(not tb.shop_open, "the status-line toggle closes it")


func _test_locks(main: Node) -> void:
	var tb = main.toolbar
	tb.open_shop()
	for id in ["quarry", "barracks", "market", "manor", "research"]:
		check(tb.is_locked(index_of(main, id)) and tb._buttons[index_of(main, id)].disabled, "%s starts locked" % id)
	for id in ["house", "farm", "storehouse", "woodcutter", "road", "pond"]:
		check(not tb.is_locked(index_of(main, id)), "%s starts open" % id)
	var qi := index_of(main, "quarry")
	check(not tb.select_index(qi), "a locked button can't be picked")
	key(KEY_1 + qi)
	await frames(1)
	check(tb._status.text == "Locked: Build a House and a Farm here", "its number key says the goal")
	tb._on_hover(qi)
	var lines: Array = tb.info_lines().map(func(l): return l.text)
	check(lines.has("Locked: Build a House and a Farm here"), "hover info shows the goal")
	tb.hide_info()
	main.territory.bonus = 99.0
	var got: Array = []
	main.village.shop.unlocked.connect(func(ti, id): got.append([ti, id]))
	check(build(main, "house") == "", "House built")
	check(tb.is_locked(qi), "Quarry still locked with only a House")
	check(build(main, "farm") == "", "Farm built")
	await frames(1)
	check(not tb.is_locked(qi) and not tb._buttons[qi].disabled, "House + Farm unlock the Quarry")
	check(got.has([0, "quarry"]), "the unlock is announced (home city, quarry)")
	check(main.town.shop_unlocked.has("quarry"), "kept on the city")
	var farm: Dictionary = main.model.get_all_buildings().values().filter(func(b): return b.type == "farm")[0]
	main.economy.try_remove(farm.origin)
	check(main.model.count_by_type("farm") == 0 and not tb.is_locked(qi), "demolishing the Farm doesn't lock it again")
	check(build(main, "farm") == "" and build(main, "farm") == "", "2 Farms built")
	check(not tb.is_locked(index_of(main, "market")), "2 Farms unlock the Market")
	check(build(main, "house") == "", "second House")
	check(not tb.is_locked(index_of(main, "barracks")), "2 Houses unlock the Barracks")
	check(tb.is_locked(index_of(main, "manor")) and tb.is_locked(index_of(main, "research")), "Manor and Research still locked")


func _test_escape_and_keys(main: Node) -> void:
	var tb = main.toolbar
	tb.deselect()
	tb.open_shop()
	key(KEY_ESCAPE)
	await frames(1)
	check(not tb.shop_open and not main.menu.visible, "Esc closes the open shop first")
	key(KEY_1)
	await frames(1)
	check(tb.shop_open and main._selected.get("id", "") == "house", "key 1 opens the shop and picks the House")
	key(KEY_ESCAPE)
	await frames(1)
	check(tb.shop_open and not tb.has_selection(), "Esc drops the tool, shop stays open")
	key(KEY_ESCAPE)
	await frames(1)
	check(not tb.shop_open, "next Esc closes the shop")
	key(KEY_ESCAPE)
	await frames(1)
	check(main.menu.visible, "then Esc opens the menu")
	main.menu.close()
	await frames(1)
	tb.select_id("house")
	key(KEY_B)
	await frames(1)
	check(not tb.shop_open and not tb.has_selection(), "closing the shop drops the tool")


func _test_cities(main: Node) -> void:
	var tb = main.toolbar
	var t1: RefCounted = main.found_settlement(true)
	await frames(1)
	check(t1 != null and main.town == t1, "Settlement founded and on screen")
	check(tb.shop_open and main._selected.get("id", "") == "outpost", "no Outpost yet: shop open on the Outpost")
	check(t1.shop_unlocked.is_empty() and tb.is_locked(index_of(main, "quarry")), "the Settlement has its own locks")
	t1.territory.bonus = 99.0
	check(main.economy.try_place(main.catalog.get_type("outpost"), Vector2i(23, 19)) == "", "Outpost placed")
	await frames(1)
	check(not tb.shop_open, "the Outpost closes the shop too")
	main.village.shop.unlock(main.towns[0], "manor", true)
	check(not tb.is_locked(index_of(main, "manor")), "a realm unlock reaches the Settlement on screen")
	main.village.shop.unlock(t1, "research")
	check(not tb.is_locked(index_of(main, "research")) and t1.shop_unlocked.has("research"), "a city unlock opens it here")
	check(tb._status.text == "Research unlocked in Whispering Woods", "named after the city")
	main.show_town(0)
	await frames(1)
	check(not tb.is_locked(index_of(main, "quarry")) and tb.is_locked(index_of(main, "research")),
		"back home: home's own unlocks, not the Settlement's")
	check(not tb.is_locked(index_of(main, "manor")), "the realm unlock counts at home too")
	check(main.village.shop.save_state(t1) == ["research"], "unlock list for the save")
	var tb_rows: bool = tb._closed_row.visible or tb._row.visible
	main.toolbar.show_train([])
	check(not tb._row.visible and not tb._closed_row.visible and tb.train_open(), "train row hides both shop rows")
	main.toolbar.hide_train()
	check((tb._closed_row.visible or tb._row.visible) == tb_rows, "hiding it brings the right row back")


func _test_influence() -> void:
	var main: Node = await new_main()
	var tr = main.territory
	var cat = main.catalog
	check(not tr.default_radius.is_empty(), "village game: influence by size is on")
	check(tr.radius_of(cat.get_type("keep")) == 8.0 and tr.radius_of(cat.get_type("house")) == 4.0
		and tr.radius_of(cat.get_type("manor")) == 6.0, "Keep 8, House 4, Manor 6 unchanged")
	check(tr.radius_of(cat.get_type("farm")) == 3.0 and tr.radius_of(cat.get_type("barracks")) == 3.0, "2x2 buildings: 3")
	check(tr.radius_of(cat.get_type("small_storehouse")) == 2.0 and tr.radius_of(cat.get_type("woodcutter")) == 2.0, "1x1 buildings: 2 (the Storehouse is 4x4 now)")
	check(tr.radius_of(cat.get_type("storehouse")) == 5.0, "the 4x4 Storehouse: 5")
	check(tr.radius_of(cat.get_type("road")) == 0.0 and tr.radius_of(cat.get_type("pond")) == 0.0, "Road and Pond: none")
	check(tr.radius_of(cat.get_type("outpost")) == 6.0, "Outpost 6 unchanged")
	rich(main)
	main.economy.try_place(cat.get_type("keep"), KEEP_AT)
	var before: int = tr.cells().size()
	var far := Vector2i(-1, -1)
	for x in range(KEEP_AT.x + 12, KEEP_AT.x - 1, -1):   # farthest Farm spot still inside, east of the Keep
		if main.economy.check_place(cat.get_type("farm"), Vector2i(x, KEEP_AT.y)) == "":
			far = Vector2i(x, KEEP_AT.y)
			break
	check(far.x > 0 and main.economy.try_place(cat.get_type("farm"), far) == "", "Farm at the ring's edge")
	check(tr.cells().size() > before, "the Farm grows the ring")
	var r: Array = tr.sources().filter(func(s): return is_equal_approx(s[1], 3.0))
	check(r.size() == 1, "one source of radius 3 (the Farm)")
	var lines: PackedStringArray = main.economy.type_details(cat.get_type("farm"))
	check(Array(lines).has("Influence: 3 tiles"), "Farm info box shows its influence")
	main.free()
