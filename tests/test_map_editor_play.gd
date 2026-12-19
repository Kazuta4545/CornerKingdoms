extends "res://tests/test_base.gd"
## Map editor stage 5: ship it to the game. A new map made through the editor
## (New, a lake, 2 caves, the start), saved into a user:// folder the catalog
## then reads, added to that folder's New game list, and played: Play changes
## the scene to the real game (scenes/main.tscn) and Main runs on the map the
## editor wrote. Its own file, because the scene change would disturb the UI
## suite. Run:
##   godot --headless --path . -s res://tests/test_map_editor_play.gd
## Nothing here writes res://data/maps (the md5 snapshot at the end proves it).

const SCENE := "res://scenes/map_editor.tscn"
const MAPS := "user://test_map_editor_play/"
const INDEX := MAPS + "maps.json"
const SHIPPED := "res://data/maps/maps.json"
const StartScreenScript := preload("res://scripts/start_screen.gd")

var app: Node


func _initialize() -> void:
	# Own settings file with a clean start: Play boots the real game
	# (scenes/main.tscn), which otherwise reads the player's user://settings.cfg
	# (speed, zoom, window mode - and saves it back when the mode is Window /
	# Full screen), and saves would go to the player's savegame.json /
	# autosave.json.
	SettingsStore.default_path = "user://test_map_editor_play.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	check(SaveGame.path_for(SaveGame.MANUAL) != "user://savegame.json"
		and SaveGame.path_for(SaveGame.AUTO) != "user://autosave.json",
		"saves go to test files, not the player's (%s, %s)" % [SaveGame.path_for(SaveGame.MANUAL), SaveGame.path_for(SaveGame.AUTO)])
	_clean()
	var maps_before := _snapshot_maps()
	var real := FileAccess.get_file_as_string(SHIPPED)
	# The editor's Play reads what the editor saved: a user:// folder and list.
	DirAccess.make_dir_recursive_absolute(MAPS)
	_write(INDEX, real)
	MapCatalog.dir = MAPS
	MapCatalog.index = INDEX
	MapCatalog.forget()
	check(current_scene == null, "the suite starts with no scene of its own")
	app = load(SCENE).instantiate()
	root.add_child(app)
	current_scene = app           # Play replaces it, as in the real editor
	await frames(2)
	app.save_dir = MAPS

	# The stage 4 lesson: a missing member raises inside the coroutine and the
	# suite then never finishes. Report it as a failure instead.
	var missing: Array = []
	for prop in ["play_button", "add_list_button"]:
		if app.get(prop) == null:
			missing.append(prop)
	if not missing.is_empty():
		check(false, "the editor bar has no %s" % str(missing))
		await _end(maps_before)
		return

	print("--- a. the two buttons ---")
	check(app.play_button is Button and app.play_button.text == "Play",
		"the bar has a Play button (%s)" % str(app.play_button.text if app.play_button != null else "none"))
	check(app.add_list_button is Button and app.add_list_button.text == "Add to New game list",
		"the bar has an Add to New game list button (%s)" %
		str(app.add_list_button.text if app.add_list_button != null else "none"))
	check(app.play_button.focus_mode == Control.FOCUS_NONE
		and app.add_list_button.focus_mode == Control.FOCUS_NONE,
		"neither button takes the keyboard focus")
	check(app.bar.is_ancestor_of(app.play_button) and app.bar.is_ancestor_of(app.add_list_button),
		"both are on the bar")

	print("--- b. refused: the map was never saved in the game's map folder ---")
	check(app.doc.id() == "meadow" and not app.doc.dirty and app.doc.problems().is_empty(),
		"the editor opened meadow, clean and with no problems")
	check(not FileAccess.file_exists(MAPS + "meadow.json"), "meadow is not in the play folder")
	await _press(app.play_button)
	check(app.status.text.contains("save it in the map folder first"),
		"Play says the map is not saved in the game's folder (%s)" % app.status.text)
	await _press(app.add_list_button)
	check(app.status.text.contains("save it in the map folder first"),
		"Add says the same (%s)" % app.status.text)
	check(current_scene == app, "a refused Play stays in the editor")
	check(MapCatalog.pending_new == "", "a refused Play sets no pending map")
	check(FileAccess.get_file_as_string(INDEX) == real, "and the list was not written")

	print("--- c. refused: the map has problems (a New map has no cave) ---")
	app.new_button.pressed.emit()
	await frames(2)
	check(app.doc.id() == "new_map" and app.doc.problems().size() == 1,
		"a New map has its one problem (%d: %s)" % [app.doc.problems().size(), str(app.doc.problems())])
	await _press(app.play_button)
	check(app.status.text.contains("fix 1 problem first"),
		"Play says fix 1 problem first (%s)" % app.status.text)
	await _press(app.add_list_button)
	check(app.status.text.contains("fix 1 problem first"),
		"Add says the same (%s)" % app.status.text)
	check(not FileAccess.file_exists(MAPS + "new_map.json"), "nothing was saved by the refused presses")
	check(FileAccess.get_file_as_string(INDEX) == real, "and the list was not written")

	print("--- d. a map made through the editor ---")
	app._on_paint_requested("water", Rect2i(6, 50, 4, 3))
	await frames(1)
	check(app.doc.is_water(Vector2i(6, 50)) and app.doc.is_water(Vector2i(9, 52)),
		"the lake is painted where it was dragged")
	app._on_place_requested("cave", Vector2i(8, 44))
	app._on_place_requested("cave", Vector2i(40, 44))
	await frames(1)
	check(app.doc.caves().size() == 2, "two caves are placed (%d)" % app.doc.caves().size())
	app._on_place_requested("start", Vector2i(24, 40))
	await frames(1)
	check(app.doc.start_tile() == Vector2i(24, 40), "the start is set (%s)" % str(app.doc.start_tile()))
	check(app.doc.problems().is_empty(), "the new map has no problems (%s)" % str(app.doc.problems()))
	check(app.doc.dirty, "and it has unsaved changes")

	print("--- e. refused: unsaved changes ---")
	await _press(app.play_button)
	check(app.status.text.contains("save first"), "Play says save first (%s)" % app.status.text)
	await _press(app.add_list_button)
	check(app.status.text.contains("save first"), "Add says the same (%s)" % app.status.text)
	check(current_scene == app, "and nothing changed scenes")

	print("--- f. Save as into the play folder ---")
	app.save_as_button.pressed.emit()
	check(app.save_as_box.visible, "Save as asks for an id")
	app.save_as_input.text = "test_isle"
	app.save_as_input.text_submitted.emit("test_isle")
	await frames(2)
	check(FileAccess.file_exists(MAPS + "test_isle.json"), "Save as wrote the map into the play folder")
	check(not app.doc.dirty and app.doc.id() == "test_isle", "the doc is saved as test_isle")

	print("--- g. Add to New game list ---")
	var before := FileAccess.get_file_as_string(INDEX)
	check(not app.add_list_button.disabled, "Add is enabled: test_isle is not on the list")
	await _press(app.add_list_button)
	check(app.status.text.contains("added to the New game list"),
		"Add says it added it (%s)" % app.status.text)
	check(MapDoc.list_ids(INDEX) == ["meadow", "glacier_teeth", "ashfall_caldera", "test_isle"],
		"the list names it last (%s)" % str(MapDoc.list_ids(INDEX)))
	check(FileAccess.get_file_as_string(INDEX) ==
		before.replace('"ashfall_caldera"\n', '"ashfall_caldera",\n    "test_isle"\n'),
		"only the list's last line changed (byte for byte)")
	check(app.add_list_button.disabled, "Add is disabled while the map is already listed")
	var added := FileAccess.get_file_as_string(INDEX)
	await _press(app.add_list_button)
	check(app.status.text.contains("already on the list"), "a second Add says it is already there (%s)" % app.status.text)
	check(FileAccess.get_file_as_string(INDEX) == added, "and wrote nothing")

	print("--- h. the window goes back to the game's own ---")
	var w: Dictionary = app.project_window()
	check(int(w.get("content_scale_mode", -1)) == Window.CONTENT_SCALE_MODE_VIEWPORT
		and str(ProjectSettings.get_setting("display/window/stretch/mode")) == "viewport",
		"the project's content scale mode comes back (viewport, got %s)" % str(w.get("content_scale_mode")))
	var sz: Vector2i = w.get("size", Vector2i.ZERO)
	check(sz.x == int(ProjectSettings.get_setting("display/window/size/viewport_width"))
		and sz.y == int(ProjectSettings.get_setting("display/window/size/viewport_height")),
		"the project's window size comes back (%s)" % str(sz))
	check(bool(w.get("borderless", false)) == bool(ProjectSettings.get_setting("display/window/size/borderless"))
		and bool(w.get("borderless", false)),
		"borderless comes back")
	check(bool(w.get("always_on_top", false)) == bool(ProjectSettings.get_setting("display/window/size/always_on_top"))
		and bool(w.get("always_on_top", false)),
		"always-on-top comes back")

	print("--- i. Play: the real game on the map the editor wrote ---")
	# Something read the map before Play (so a missing forget() would play the
	# cached copy) and then the doc's first cave moved and was saved again.
	MapCatalog.forget()
	check(not MapCatalog.load_map("test_isle").is_empty(), "the map is cached before Play")
	check(app.doc.set_cave(0, "tile", Vector2i(10, 44)), "the doc's first cave moves to 10,44")
	app.on_doc_edited()
	app.save_button.pressed.emit()
	await frames(2)
	check(not app.doc.dirty, "the moved cave is saved")
	check(MapDoc.open("test_isle", MAPS).caves()[0]["tile"] == [10, 44], "the file has the moved cave")
	app.play_button.pressed.emit()
	await frames(4)
	var main = current_scene
	check(main != null and main != app, "Play left the editor")
	var where := str(main.scene_file_path) if main != null else "no scene"
	check(main != null and where.ends_with("scenes/main.tscn"),
		"and started the real game (%s)" % where)
	if main == null or main == app:
		await _end(maps_before)
		return
	check(main.settings.path != "user://settings.cfg",
		"Play boots the game on a test settings file, not the player's (%s)" % main.settings.path)
	check(str(main.map_id) == "test_isle", "the game runs on the map the editor wrote (%s)" % str(main.map_id))
	check(main.caves != null and main.caves.caves.size() == 2,
		"it has the doc's 2 caves (%d)" % (main.caves.caves.size() if main.caves != null else -1))
	var tiles: Array = []
	for c in main.caves.caves:
		tiles.append([c.tile.x, c.tile.y])
	tiles.sort()
	check(tiles == [[10, 44], [40, 44]], "at the doc's tiles (%s)" % str(tiles))
	var st: Array = main.map_data.get("start_camera_tile", [])
	check(st.size() == 2 and int(st[0]) == 24 and int(st[1]) == 40,
		"the start is the doc's start (%s)" % str(st))
	check(MapCatalog.pending_new == "", "the pending map was taken (it is empty again)")
	main.queue_free()
	current_scene = null
	await frames(2)

	print("--- j. the plan's Done when, end to end ---")
	await test_done_when()

	print("--- k. every shipped map still round-trips byte for byte ---")
	test_round_trip()

	await _end(maps_before)


## The plan's "Done when", all through the app: New, a biome, a lake and a rock
## line, three caves with their own waves and rewards, the start, no problems,
## Save as a new name, Add to the New game list, Play — and the running game has
## those three caves with those waves on those tiles.
func test_done_when() -> void:
	var a = load(SCENE).instantiate()
	root.add_child(a)
	current_scene = a
	await frames(2)
	a.save_dir = MAPS
	click_control(a.new_button)
	await frames(2)
	check(a.doc.id() == "new_map" and not a.doc.dirty, "New gives a blank map (%s)" % a.doc.id())
	# A biome, picked in the inspector.
	var p = a.panel
	var bi: int = MapDoc.biome_ids().find("tundra")
	p.biome_option.select(bi)
	p.biome_option.item_selected.emit(bi)
	await frames(2)
	check(a.doc.biome() == "tundra", "the biome is picked (%s)" % a.doc.biome())
	# A lake and a rock line, through the canvas' own requests.
	a._on_paint_requested("water", Rect2i(6, 50, 4, 3))
	a._on_paint_requested("rock", Rect2i(6, 46, 10, 1))
	await frames(1)
	check(a.doc.is_water(Vector2i(6, 50)) and a.doc.is_water(Vector2i(9, 52)),
		"the lake is painted")
	check(a.doc.is_obstacle(Vector2i(6, 46)) and a.doc.is_obstacle(Vector2i(15, 46)),
		"and the rock line")
	# Three caves, each given its own waves and rewards in the inspector.
	var tiles := [Vector2i(8, 44), Vector2i(24, 44), Vector2i(40, 44)]
	for t in tiles:
		a._on_place_requested("cave", t)
	await frames(2)
	check(a.doc.caves().size() == 3, "three caves are placed (%d)" % a.doc.caves().size())
	var waves := ["3, 4", "5, 6, 7", "8"]
	var golds := [20, 35, 50]
	for i in 3:
		a.select_cave(i)
		await frames(1)
		await commit_line(p.waves_input, waves[i])
		p.reward_spins["gold"].value = golds[i]
		await frames(2)
		check(a.doc.caves()[i]["waves"] == Array(waves[i].split(", ")).map(func(s: String) -> int: return int(s)),
			"cave %d's own waves are in the document (%s)" % [i, str(a.doc.caves()[i]["waves"])])
		check(int(a.doc.caves()[i]["reward"].get("gold", -1)) == golds[i],
			"and its own gold reward (%d)" % int(a.doc.caves()[i]["reward"].get("gold", -1)))
	# The start, no problems, Save as a new name.
	a._on_place_requested("start", Vector2i(24, 40))
	await frames(1)
	check(a.doc.start_tile() == Vector2i(24, 40), "the start is set (%s)" % str(a.doc.start_tile()))
	check(a.doc.problems().is_empty(), "no problems in the list (%s)" % str(a.doc.problems()))
	check("problems: 0" in a.status.text, "and the status line says 0 (%s)" % a.status.text)
	click_control(a.save_as_button)
	await frames(2)
	check(a.save_as_box.visible, "Save as asks for the id")
	a.save_as_input.text = "test_three"
	a.save_as_input.text_submitted.emit("test_three")
	await frames(2)
	check(FileAccess.file_exists(MAPS + "test_three.json"), "Save as writes it into the map folder")
	check(a.doc.id() == "test_three" and not a.doc.dirty, "and the document is that map, saved")
	# Add to the New game list.
	await _press(a.add_list_button)
	check(a.status.text.contains("added to the New game list"),
		"Add puts it on the list (%s)" % a.status.text)
	check(MapDoc.list_ids(INDEX).has("test_three"), "the list names it (%s)" % str(MapDoc.list_ids(INDEX)))
	# Play it: the real game, on those caves with those waves.
	await _press(a.play_button)
	await frames(4)
	var main = current_scene
	check(main != null and main != a, "Play leaves the editor")
	var where := str(main.scene_file_path) if main != null else "no scene"
	check(main != null and where.ends_with("scenes/main.tscn"),
		"and starts the real game (%s)" % where)
	if main == null or main == a:
		return
	check(main.settings.path != "user://settings.cfg",
		"Done when: Play boots the game on a test settings file, not the player's (%s)" % main.settings.path)
	check(str(main.map_id) == "test_three", "on the map the editor wrote (%s)" % str(main.map_id))
	check(main.caves != null and main.caves.caves.size() == 3,
		"with the three caves (%d)" % (main.caves.caves.size() if main.caves != null else -1))
	var at := []
	for c in main.caves.caves:
		at.append([c.tile.x, c.tile.y])
	var want_at := []
	for t in tiles:
		want_at.append([t.x, t.y])
	var sorted_at: Array = at.duplicate()
	sorted_at.sort()
	var sorted_want: Array = want_at.duplicate()
	sorted_want.sort()
	check(sorted_at == sorted_want, "at the doc's three tiles (%s)" % str(sorted_at))
	var by_tile := {}
	for i in main.caves.caves.size():
		by_tile[str(at[i])] = [main.caves.caves[i].waves, int(main.caves.caves[i].reward.get("gold", 0))]
	for i in tiles.size():
		var key := str([tiles[i].x, tiles[i].y])
		var want_w: Array = Array(waves[i].split(", ")).map(func(s: String) -> int: return int(s))
		check(by_tile.has(key) and by_tile[key][0] == want_w and by_tile[key][1] == golds[i],
			"the cave at %s has its own waves %s and %d gold (got %s)" %
			[key, str(want_w), golds[i], str(by_tile.get(key, "no cave"))])
	check(str(main.map_data.get("biome", "")) == "tundra",
		"and the map is the tundra one (%s)" % str(main.map_data.get("biome", "")))
	main.queue_free()
	current_scene = null
	await frames(2)


## Every file in data/maps/ opened and saved through MapDoc is the shipped file,
## byte for byte (the plan's "Done when"). `greycrag_pass`, the hand-laid-out
## fixture, was re-saved once through MapDoc's own writer (2026-12-13: same values,
## same key order, checked) so that it round-trips like the played maps.
func test_round_trip() -> void:
	var dir := "res://data/maps/"
	var played := ["ashfall_caldera", "glacier_teeth", "meadow"]
	var checked := 0
	var files := 0
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".json") or f == "maps.json":
			continue
		files += 1
		var id := f.trim_suffix(".json")
		var doc := MapDoc.open(id)
		check(doc != null, "%s opens" % id)
		if doc == null:
			continue
		var err := doc.save(MAPS + "round_trip/")
		check(err == "", "%s saves into user:// (%s)" % [id, err])
		var shipped := FileAccess.get_file_as_string(dir + f)
		var ours := FileAccess.get_file_as_string(MAPS + "round_trip/" + f)
		check(ours == shipped, "%s is the shipped file byte for byte (%d vs %d bytes)" %
			[id, ours.length(), shipped.length()])
		var a = JSON.parse_string(shipped)
		var b = JSON.parse_string(ours)
		check(b is Dictionary and a is Dictionary and b == a
			and str(b.keys()) == str(a.keys()),
			"%s keeps every value in the file's key order" % id)
		if ours == shipped:
			checked += 1
	for id in played:
		check(FileAccess.file_exists(dir + id + ".json"), "the played map %s is in data/maps" % id)
	check(files >= 4 and checked == files,
		"every map file round-trips byte for byte (%d of %d)" % [checked, files])


## Every static this suite changed goes back, then the counts.
func _end(maps_before: Dictionary, main = null) -> void:
	if main != null:
		main.queue_free()
	current_scene = null
	await frames(2)
	MapCatalog.dir = MapCatalog.DIR
	MapCatalog.index = MapCatalog.INDEX
	MapCatalog.pending_new = ""
	MapCatalog.forget()
	StartScreenScript.started_session = false
	check(_snapshot_maps() == maps_before, "data/maps/ is exactly as it was when the suite started")
	check(MapCatalog.ids().size() == 3 and MapCatalog.ids()[0] == "meadow",
		"the catalog is back on the shipped list (%s)" % str(MapCatalog.ids()))
	finish("map editor play tests")


## Press a bar button the way a click does, then let the window catch up.
func _press(b: Button) -> void:
	b.pressed.emit()
	await frames(2)


## Commit `text` into a LineEdit the way Enter does.
func commit_line(le: LineEdit, text: String) -> void:
	le.text = text
	le.text_submitted.emit(text)
	await frames(2)


## File name -> md5 of every file in data/maps/, to prove the suite wrote nothing.
func _snapshot_maps() -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at("res://data/maps/"):
		out[f] = FileAccess.get_md5("res://data/maps/" + f)
	return out


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func _clean() -> void:
	var d := DirAccess.open(MAPS)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
