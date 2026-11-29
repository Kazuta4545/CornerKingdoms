extends SceneTree
## Keep, influence ring and Demolish tool, through the real main scene. Run:
##   godot --headless --path . -s res://tests/test_influence.gd

var _fails := 0
var _passes := 0
var cam: Camera2D


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		print("FAIL: ", label)


func motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	root.push_input(e)


func button(idx: MouseButton, p: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = idx
	e.position = p
	e.global_position = p
	e.pressed = pressed
	root.push_input(e)


func click(idx: MouseButton, p: Vector2) -> void:
	motion(p)
	button(idx, p, true)
	button(idx, p, false)


func key(k: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.pressed = pressed
		root.push_input(e)


## Window position of tile (x, y) with the camera where it is.
func tile(x: int, y: int) -> Vector2:
	return Vector2(x * 16 + 8, y * 16 + 8) - Vector2(cam.cam)


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func new_main() -> Node:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(2)
	cam = main.camera
	return main


func free_main(main: Node) -> void:
	main.queue_free()
	await frames(2)


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	var main := await new_main()
	await test_keep_first(main)
	await test_keep_free_and_unique(main)
	await test_keep_not_removable(main)
	await test_inside_outside(main)
	await test_house_grows(main)
	await test_highlight_red_outside(main)
	await test_demolish_tool(main)
	await test_economy_still_works(main)
	await free_main(main)
	main = await new_main()
	await test_keep_far_from_caves(main)
	print("influence tests: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)


func test_keep_first(main: Node) -> void:
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	var tb = main.toolbar
	check(main.view.selected_type.get("id") == "keep", "a new game starts with the Keep tool selected")
	check(tb.shown_indices() == [cat.types.find(cat.get_type("keep"))], "before the Keep only its button is shown")
	check(main.territory.cells().is_empty(), "no influence before the Keep")
	for id in ["house", "farm", "storehouse", "road", "barracks"]:
		check(e.check_place(cat.get_type(id), Vector2i(20, 20)) == "Place your Keep first",
			"%s can't be built before the Keep" % id)
	key(KEY_ESCAPE)
	key(KEY_1)
	check(not tb.has_selection() and tb._status.text == "Place your Keep first",
		"key 1 before the Keep says so (%s)" % tb._status.text)
	key(KEY_X)
	check(not main.view.demolish, "Demolish is off until there is a Keep")
	tb.select_id("keep")
	check(main.view.selected_type.get("id") == "keep", "the Keep button picks the Keep again")


func test_keep_free_and_unique(main: Node) -> void:
	var e: Economy = main.economy
	var before := e.resources.snapshot()
	cam.set_cam(Vector2i(256, 216))
	click(MOUSE_BUTTON_LEFT, tile(22, 18))
	check(main.territory.has_keep() and main.model.get_building(main.model.building_at(Vector2i(22, 18))).type == "keep",
		"a click places the Keep")
	check(e.resources.snapshot() == before, "the Keep is free")
	check(not main.toolbar.has_selection(), "the Keep tool is dropped after placing it")
	check(main.toolbar.is_hidden(main.catalog.types.find(main.catalog.get_type("keep"))),
		"the Keep button hides once it is built")
	check(main.toolbar.shown_indices().size() == main.catalog.types.size() - 1, "every other button shows now")
	check(e.try_place(main.catalog.get_type("keep"), Vector2i(26, 24)) == "Only one Keep", "only one Keep")
	check(main.model.count_by_type("keep") == 1, "still one Keep")


func test_keep_not_removable(main: Node) -> void:
	var e: Economy = main.economy
	check(e.try_remove(Vector2i(23, 19)) == "Can't demolish the Keep", "economy refuses to remove the Keep")
	key(KEY_X)
	click(MOUSE_BUTTON_LEFT, tile(24, 20))
	check(main.model.count_by_type("keep") == 1, "the Demolish tool can't remove the Keep")
	check(main.toolbar._status.text == "Can't demolish the Keep", "and says why (%s)" % main.toolbar._status.text)
	key(KEY_ESCAPE)


func test_inside_outside(main: Node) -> void:
	var e: Economy = main.economy
	var t: Territory = main.territory
	var house: Dictionary = main.catalog.get_type("house")
	var r := float(main.catalog.get_type("keep").influence)
	var center := Vector2(22, 18) + Vector2(1.5, 1.5)
	var ok := true
	for y in main.model.height:
		for x in main.model.width:
			var inside := Vector2(x + 0.5, y + 0.5).distance_to(center) <= r
			if t.is_inside(Vector2i(x, y)) != inside:
				ok = false
	check(ok, "influence = every tile whose centre is within %d tiles of the Keep's centre" % r)
	# The ring's last tile to the right on the Keep's row is x = 23.5 + 8 - 0.5 = 31.
	check(t.is_inside(Vector2i(31, 19)) and not t.is_inside(Vector2i(32, 19)), "edge of the ring at x 31/32")
	var before := e.resources.snapshot()
	check(e.check_place(house, Vector2i(31, 19)) == "Outside influence", "a House half outside is refused")
	check(e.try_place(house, Vector2i(31, 19)) == "Outside influence" and e.resources.snapshot() == before,
		"and nothing is paid")
	check(e.check_place(house, Vector2i(29, 19)) == "", "fully inside is fine")
	check(e.check_place(house, Vector2i(40, 30)) == "Outside influence", "far outside is refused")


func test_house_grows(main: Node) -> void:
	var e: Economy = main.economy
	var t: Territory = main.territory
	var n_before := t.cells().size()
	check(not t.is_inside(Vector2i(33, 19)), "(33, 19) starts outside")
	check(e.try_place(main.catalog.get_type("house"), Vector2i(29, 18)) == "", "House at the ring's edge")
	check(t.cells().size() > n_before and t.is_inside(Vector2i(33, 19)),
		"the House widens the influence (%d -> %d tiles, now reaches (33, 19))" % [n_before, t.cells().size()])
	check(e.check_place(main.catalog.get_type("storehouse"), Vector2i(33, 19)) == "", "and you can build there")


func test_highlight_red_outside(main: Node) -> void:
	var v = main.view
	main.toolbar.select_index(2)   # Storehouse 1x1
	cam.set_cam(Vector2i(256, 216))
	motion(tile(25, 24))
	check(v.hover_is_valid(), "green highlight inside the ring")
	motion(tile(30, 24))
	check(not v.hover_is_valid() and v.hover_reason() == "Outside influence", "red highlight outside the ring")
	await frames(1)
	check(main.toolbar._status.text == "Outside influence", "status line says \"Outside influence\" (%s)" %
		main.toolbar._status.text)
	click(MOUSE_BUTTON_LEFT, tile(30, 24))
	check(main.model.building_at(Vector2i(30, 24)) == 0, "a click outside builds nothing")
	key(KEY_ESCAPE)


func test_demolish_tool(main: Node) -> void:
	var e: Economy = main.economy
	var m: GridModel = main.model
	check(e.try_place(main.catalog.get_type("house"), Vector2i(19, 22)) == "", "House to demolish")
	var wood := e.resources.get_amount("wood")
	click(MOUSE_BUTTON_RIGHT, tile(19, 22))
	check(m.building_at(Vector2i(19, 22)) != 0, "right click no longer removes buildings")
	key(KEY_X)
	check(main.view.demolish and main.toolbar.is_demolish(), "X picks Demolish (its button is pressed)")
	click(MOUSE_BUTTON_LEFT, tile(20, 23))
	check(m.building_at(Vector2i(19, 22)) == 0, "Demolish + left click removes it")
	check(e.resources.get_amount("wood") == wood + 7, "refund: half of 15 Wood, rounded down")
	click(MOUSE_BUTTON_RIGHT, tile(20, 23))
	check(not main.view.demolish and not main.toolbar.has_selection(), "right click drops the Demolish tool")
	click(MOUSE_BUTTON_LEFT, main.toolbar.demolish_button.get_global_rect().get_center())
	check(main.view.demolish, "the toolbar's Demolish button works too")
	key(KEY_ESCAPE)


func test_economy_still_works(main: Node) -> void:
	var e: Economy = main.economy
	for id in e.resources.ids:
		e.resources.stock[id] = 90.0
	check(e.try_place(main.catalog.get_type("farm"), Vector2i(26, 15)) == "", "Farm inside the ring")
	await frames(3)
	check(main.view.walkers.walkers.size() > 0, "villagers still walk to work")
	var food := e.resources.get_amount("food")
	await frames(10)
	check(e.resources.get_amount("food") != food, "production still runs")


func test_keep_far_from_caves(main: Node) -> void:
	var e: Economy = main.economy
	var keep: Dictionary = main.catalog.get_type("keep")
	var cave: Dictionary = main.caves.caves[0]
	var near := Vector2i(cave.tile) + Vector2i(-6, 6)
	check(e.check_place(keep, near) == "Too close to a cave", "a Keep next to a cave is refused")
	# Wherever the Keep is allowed, every cave starts outside its ring.
	var all_out := true
	var tried := 0
	for y in range(0, main.model.height - 2, 3):
		for x in range(0, main.model.width - 2, 3):
			if e.check_place(keep, Vector2i(x, y)) != "":
				continue
			tried += 1
			var c := Vector2(x, y) + Vector2(1.5, 1.5)
			for cv in main.caves.caves:
				for dy in 2:
					for dx in 2:
						if (Vector2(cv.tile) + Vector2(dx + 0.5, dy + 0.5)).distance_to(c) <= float(keep.influence):
							all_out = false
	check(tried > 50 and all_out, "for all %d allowed Keep spots, every cave is outside the first ring" % tried)
	check(e.check_place(keep, Vector2i(22, 18)) == "", "the middle of the map is allowed")
