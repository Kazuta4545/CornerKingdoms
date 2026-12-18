extends "res://tests/test_base.gd"
## Checks for the "Catch-up + tech tree chat" fixes to ChatGPT's wall + north
## raid work (PROGRESS.md, Part 1). Every group was seen failing on the old
## code first. Uses its own settings file (never Jamie's).
##   godot --headless --path . -s res://tests/test_finish_walls.gd

const PATH := "user://test_finish_walls.cfg"
const PALETTE_PATH := "res://assets/palette/corner_kingdoms.gpl"
const BUILDING_DIR := "res://assets/sprites/buildings/"
const ICON_DIR := "res://assets/sprites/icons/"

var _made: Array[Node] = []


func _initialize() -> void:
	SettingsStore.default_path = PATH
	_test_wall_art()
	await _test_wall_toolbar()
	await _test_raid_clock()
	_test_touch_setting()
	_test_texts()
	for n in _made:
		n.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("finish-walls tests")


func prep(map_id: String) -> Node:
	MapCatalog.pending_new = map_id
	var main: Node = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.research.set_process(false)
	main.dungeons.set_process(false)
	_made.append(main)
	return main


func palette() -> Dictionary:
	var out := {}
	for line in FileAccess.get_file_as_string(PALETTE_PATH).split("\n"):
		var parts := line.strip_edges().split("\t")
		if parts.size() == 2 and parts[0].split(" ", false).size() == 3:
			var rgb := parts[0].split(" ", false)
			out[Color8(int(rgb[0]), int(rgb[1]), int(rgb[2]))] = parts[1]
	return out


# --- gap 3: the wall has palette art and a toolbar icon -----------------------

func _test_wall_art() -> void:
	print("gap 3: wall sprites + icon use the palette")
	var pal := palette()
	check(pal.size() == 64, "palette read: %d colours (the Dusk palette, 64)" % pal.size())
	var all_ok := true
	var missing := 0
	var paths: Array[String] = [ICON_DIR + "wall.png"]
	for mask in 16:
		paths.append(BUILDING_DIR + "wall_%d.png" % mask)
	for p in paths:
		if not ResourceLoader.exists(p):
			missing += 1
			continue
		var img: Image = (load(p) as Texture2D).get_image()
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				if c.a > 0.0 and (c.a < 1.0 or not pal.has(Color8(c.r8, c.g8, c.b8))):
					all_ok = false
	check(missing == 0, "wall_0..15.png and icons/wall.png exist (%d missing)" % missing)
	check(all_ok and missing == 0, "every wall pixel is a palette colour, fully opaque")
	var f := FileAccess.get_file_as_string("res://scripts/grid_view.gd")
	check(not f.contains('Color("927957")') and not f.contains('Color("453c39")'),
		"grid_view.gd no longer paints the wall with off-palette hex colours")


func _test_wall_toolbar() -> void:
	print("gap 3: toolbar shows the wall icon")
	var main: Node = await prep("meadow")
	var tb = main.toolbar
	var idx: int = tb.type_ids().find("wall")
	check(idx >= 0, "Wall is on the toolbar")
	var want: Texture2D = load(ICON_DIR + "wall.png") if ResourceLoader.exists(ICON_DIR + "wall.png") else null
	check(want != null and idx >= 0 and tb._buttons[idx].icon == want, "the Wall button uses icons/wall.png, not the plain box")
	var info: String = main.catalog.get_type("wall").info
	check(info.length() <= 60, "Wall info text is short enough for the hover box (%d chars)" % info.length())


# --- gap 6b: the north raid clock starts with the Keep ------------------------

func _test_raid_clock() -> void:
	print("gap 6b: Ironjaw raids start after the Keep")
	var main: Node = await prep("meadow")
	var h: Dictionary = main.raids.hostile
	check(float(h.get("first_raid", 0)) == 300.0 and float(h.get("interval", 0)) == 150.0,
		"data: first raid 300 s, then every 150 s")
	for i in 3000:   # 300 s of town time with no Keep
		main.raids.tick(0.1)
	check(main.raids.faction_state.sent == 0 and float(main.raids.faction_state.elapsed) == 0.0,
		"no Keep: no raid and the clock hasn't moved")
	check(main.economy.try_place(main.catalog.get_type("keep"), Vector2i(23, 39)) == "", "Keep placed")
	for i in 2900:   # 290 s
		main.raids.tick(0.1)
	check(main.raids.faction_state.sent == 0, "290 s after the Keep: still no raid")
	for i in 150:    # 305 s
		main.raids.tick(0.1)
	check(main.raids.faction_state.sent == 1, "305 s after the Keep: the first raid left (sent %d)" % main.raids.faction_state.sent)


# --- gap 2: taps still become clicks ------------------------------------------

func _test_touch_setting() -> void:
	print("gap 2: emulate_mouse_from_touch")
	check(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch") == true,
		"first finger acts as a left mouse button (touch_input.gd relies on it)")


# --- training texts: one soldier at a time ------------------------------------

func _test_texts() -> void:
	print("one-soldier training: texts say soldiers, not parties")
	var hints := FileAccess.get_file_as_string("res://data/hints.json")
	var ach := FileAccess.get_file_as_string("res://data/achievements.json")
	check(not hints.contains("train a party"), "hint: no 'train a party'")
	check(not ach.contains("first party"), "achievement: no 'first party'")
	var b := FileAccess.get_file_as_string("res://data/buildings.json")
	check(not b.contains("parties of 3"), "Barracks info no longer says 'parties of 3'")
