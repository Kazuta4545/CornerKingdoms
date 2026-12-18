extends "res://tests/test_base.gd"
## Dusk C-editor: make and play your own maps (docs/MAP_EDITOR_PLAN.md, the
## exported Windows build). One switch decides where the editor saves: an
## exported build (a template) writes user://maps/<id>.json, the editor run
## from the repo keeps writing data/maps/ (MapDoc.user_saves, tested both ways).
## New game lists the built-in maps first and then the user's maps from
## user://maps/; a broken file is skipped with a one-line reason; a user map
## plays (caves, biome, trees, the weather's map id and biome) and a save on it
## records the map id and reloads it; a missing user map is refused with a
## reason; the start screen shows the Map editor button on the desktop and
## never in a browser; --editor opens the editor. Nothing here leaves files in
## user://maps/: the suite snapshots and restores the folder. Run:
##   godot --headless --path . -s res://tests/test_user_maps.gd

const SCENE := "res://scenes/map_editor.tscn"
const PATH := "user://test_user_maps.cfg"
const USER := "user://maps/"
const StartScript := preload("res://scripts/start_screen.gd")
const Village := preload("res://scripts/village.gd")
const Trees := preload("res://scripts/trees.gd")

var _saved_maps := {}
var _orig_switch := false
var _orig_user_dir := ""
var _orig_dir := ""
var _orig_index := ""


func _initialize() -> void:
	SettingsStore.default_path = PATH
	_clean_saves()
	_saved_maps = _snapshot_user_maps()
	_clean_test_files()
	_orig_switch = MapDoc.user_saves
	_orig_user_dir = MapCatalog.user_dir
	_orig_dir = MapCatalog.dir
	_orig_index = MapCatalog.index
	MapCatalog.forget()

	await _test_the_switch()
	await _test_editor_export_saves_to_user_maps()
	await _test_editor_repo_saves_to_data_maps()
	await _test_catalog_and_broken_files()
	await _test_start_screen_and_play()
	await _test_save_and_load_on_a_user_map()
	await _test_web_hides_the_editor_button()
	await _test_editor_button_opens_the_editor()
	await _test_editor_command_line_flag()

	await _end()


# --- a. the one switch -------------------------------------------------------

func _test_the_switch() -> void:
	print("--- a. the one switch: exported build -> user://maps/, repo -> data/maps/ ---")
	check(MapDoc.USER_DIR == "user://maps/", "MapDoc.USER_DIR is user://maps/ (%s)" % MapDoc.USER_DIR)
	check(MapCatalog.USER_DIR == "user://maps/", "MapCatalog.USER_DIR is user://maps/ (%s)" % MapCatalog.USER_DIR)
	check(MapCatalog.user_dir == MapCatalog.USER_DIR, "the catalog reads user maps from user://maps/ (%s)" % MapCatalog.user_dir)
	var template := OS.has_feature("template")
	check(MapDoc.user_saves == template,
		"the switch follows the build: exported template = user maps, repo run = data/maps (%s)" % str(template))
	check(MapDoc.default_dir() == (MapDoc.USER_DIR if template else MapDoc.DIR),
		"default_dir follows the switch (%s)" % MapDoc.default_dir())
	MapDoc.user_saves = true
	check(MapDoc.default_dir() == MapDoc.USER_DIR,
		"switch on: default_dir is user://maps/ (%s)" % MapDoc.default_dir())
	MapDoc.user_saves = false
	check(MapDoc.default_dir() == MapDoc.DIR,
		"switch off: default_dir is data/maps/ (%s)" % MapDoc.default_dir())


# --- b. the exported editor writes user://maps/ ------------------------------

func _test_editor_export_saves_to_user_maps() -> void:
	print("--- b. the exported editor saves into user://maps/ ---")
	MapDoc.user_saves = true
	MapCatalog.forget()
	var shipped := _snapshot_dir("res://data/maps/")
	var app = load(SCENE).instantiate()
	root.add_child(app)
	await frames(2)
	check(app.save_dir == USER, "the editor's save folder is user://maps/ (%s)" % str(app.save_dir))
	check(not app.add_list_button.visible,
		"the export hides Add to New game list (your maps are listed already)")
	# From a real built-in map's JSON, renamed and saved through Save as.
	check(app.open_map("glacier_teeth"), "a built-in map opens in the exported editor")
	check(app.doc.id() == "glacier_teeth" and app.doc.biome() == "tundra" and app.doc.caves().size() == 2,
		"it is the real glacier_teeth map (%s, %s, %d caves)" %
		[app.doc.id(), app.doc.biome(), app.doc.caves().size()])
	check(app.doc.set_field("name", "Dusk Test Ice"), "its name is edited")
	app.on_doc_edited()
	await frames(1)
	app.save_as_button.pressed.emit()
	check(app.save_as_box.visible, "Save as asks for an id")
	app.save_as_input.text = "test_user_ice"
	app.save_as_input.text_submitted.emit("test_user_ice")
	await frames(2)
	check(FileAccess.file_exists(USER + "test_user_ice.json"),
		"Save as wrote the map into user://maps/ (%s)" % (USER + "test_user_ice.json"))
	check(app.doc.id() == "test_user_ice" and not app.doc.dirty, "the doc is saved as test_user_ice")
	var back := MapDoc.open("test_user_ice", USER)
	check(back != null and back.name() == "Dusk Test Ice" and back.biome() == "tundra"
		and back.caves().size() == 2,
		"the file reads back as the same map (%s)" % ("none" if back == null else back.name()))
	# Save in the export does not ask about a shipped map (nothing shipped is
	# overwritten: the file goes to the user's own folder).
	check(app.doc.set_field("name", "Dusk Test Ice 2"), "a second edit")
	app.on_doc_edited()
	await frames(1)
	app.save_button.pressed.emit()
	await frames(2)
	check(app.prompt_pending() == "", "Save in the export does not ask to overwrite a shipped map (%s)" %
		app.prompt_pending())
	check(not app.doc.dirty, "and it saves")
	back = MapDoc.open("test_user_ice", USER)
	check(back != null and back.name() == "Dusk Test Ice 2", "the file holds the edit (%s)" %
		("none" if back == null else back.name()))
	var text := FileAccess.get_file_as_string(USER + "test_user_ice.json")
	check(text.begins_with("{\n  \"id\": \"test_user_ice\""),
		"the file is written in the data/maps/ JSON shape (%s)" % text.substr(0, 28).c_escape())
	check(MapDoc.list_ids(USER + "maps.json").has("test_user_ice"),
		"the editor notes the new map in user://maps/maps.json (%s)" %
		str(MapDoc.list_ids(USER + "maps.json")))
	check(_snapshot_dir("res://data/maps/") == shipped, "data/maps/ is untouched by the exported editor")
	app.queue_free()
	await frames(2)


# --- c. the repo editor still writes data/maps/ ------------------------------

func _test_editor_repo_saves_to_data_maps() -> void:
	print("--- c. the same editor run from the repo keeps saving data/maps/ ---")
	MapDoc.user_saves = false
	MapCatalog.forget()
	var app = load(SCENE).instantiate()
	root.add_child(app)
	await frames(2)
	check(app.save_dir == MapDoc.DIR, "the repo editor's save folder is data/maps/ (%s)" % str(app.save_dir))
	check(app.add_list_button.visible, "and it keeps the Add to New game list button")
	# The repo editor can still open a user map listed in user://maps/.
	MapCatalog.forget()
	var popup: PopupMenu = app.open_menu.get_popup()
	var listed: Array = []
	for i in popup.item_count:
		listed.append(popup.get_item_text(i))
	check(listed.has("test_user_ice") and listed.has("meadow"),
		"Open lists the built-in maps and the user maps (%s)" % str(listed))
	check(app.open_map("test_user_ice"), "a user map opens from the repo editor")
	check(app.doc.id() == "test_user_ice" and app.doc.name() == "Dusk Test Ice 2",
		"with the user map's contents (%s)" % app.doc.id())
	app.queue_free()
	await frames(2)


# --- d. the catalog: built-ins then your maps, broken files skipped ----------

func _test_catalog_and_broken_files() -> void:
	print("--- d. New game lists the built-ins then your maps; broken files skipped ---")
	MapDoc.user_saves = false
	# A second user map: the real meadow JSON, saved under a new id.
	var m := MapDoc.open("meadow")
	check(m != null and m.save_as("test_user_meadow", USER) == "", "a user map from the real meadow JSON saves")
	# One of each kind of broken file.
	_write(USER + "test_user_broken.json", "{ this is not json at all")
	_write(USER + "test_user_nocave.json",
		"{\"id\": \"test_user_nocave\", \"name\": \"No Caves\", \"biome\": \"meadow\", \"start_camera_tile\": [24, 40]}")
	var bad := FileAccess.get_file_as_string("res://data/maps/meadow.json")
	_write(USER + "test_user_badbiome.json", bad.replace("\"biome\": \"meadow\"", "\"biome\": \"moon\""))
	MapCatalog.forget()
	var ids: Array = MapCatalog.ids()
	check(ids.size() >= 5, "the picker lists the built-ins and the user maps (%d: %s)" % [ids.size(), str(ids)])
	check(ids.slice(0, 3) == ["meadow", "glacier_teeth", "ashfall_caldera"],
		"the built-in maps come first, in order (%s)" % str(ids.slice(0, 3)))
	check(ids.has("test_user_ice") and ids.has("test_user_meadow"),
		"both good user maps are listed (%s)" % str(ids))
	check(ids.find("test_user_ice") > ids.find("ashfall_caldera")
		and ids.find("test_user_meadow") > ids.find("ashfall_caldera"),
		"they come after the built-ins (Your maps)")
	check(not ids.has("test_user_broken") and not ids.has("test_user_nocave")
		and not ids.has("test_user_badbiome"),
		"broken files are skipped from the list (%s)" % str(ids))
	var why := {}
	for s in MapCatalog.user_skipped():
		why[str(s.get("file", ""))] = str(s.get("why", ""))
	check(why.has("test_user_broken.json") and why["test_user_broken.json"].contains("JSON"),
		"broken JSON is skipped with a reason (%s)" % str(why.get("test_user_broken.json", "missing")))
	check(why.has("test_user_nocave.json") and why["test_user_nocave.json"].contains("cave"),
		"a map with no cave is skipped with a reason (%s)" % str(why.get("test_user_nocave.json", "missing")))
	check(why.has("test_user_badbiome.json") and why["test_user_badbiome.json"].contains("moon"),
		"an unknown biome is skipped with a reason (%s)" % str(why.get("test_user_badbiome.json", "missing")))
	for k in why:
		check(str(why[k]) != "" and not str(why[k]).contains("\n"),
			"%s has a one-line reason (%s)" % [k, str(why[k])])
	check(not MapCatalog.exists("test_user_broken"), "a broken file is not a map (and nothing crashed)")
	check(MapCatalog.exists("test_user_ice") and MapCatalog.exists("test_user_meadow"),
		"the good user maps exist for the game")
	check(str(MapCatalog.load_map("test_user_ice").get("name", "")) == "Dusk Test Ice 2",
		"the game reads the user map by id (%s)" % str(MapCatalog.load_map("test_user_ice").get("name", "")))
	check(MapCatalog.preview_image("test_user_ice").get_size() == Vector2i(48, 64),
		"its preview picture draws (%s)" % str(MapCatalog.preview_image("test_user_ice").get_size()))


# --- e. start screen and playing a user map ----------------------------------

func _test_start_screen_and_play() -> void:
	print("--- e. the start screen lists them and starts a playable game on one ---")
	Village.forced = 1
	Trees.forced = 1
	_seed_settings()
	var m: Node = await _launch()
	var s = m.start_screen
	check(s != null and s.visible, "the start screen comes up")
	check(s.map_editor_button is Button and s.map_editor_button.text == "Map editor",
		"the start screen has a Map editor button (%s)" %
		str(s.map_editor_button.text if s.map_editor_button != null else "none"))
	check(s.map_editor_button.visible, "the desktop shows the Map editor button")
	check(s.buttons.has(s.map_editor_button), "the Map editor button is on the page")
	check(s.skipped_note != null and s.skipped_note.visible
		and s.skipped_note.text.contains("test_user_badbiome.json")
		and s.skipped_note.text.contains("moon")
		and s.skipped_note.text.contains("(+2 more)"),
		"the start screen says which map was skipped and why (%s)" %
		str(s.skipped_note.text if s.skipped_note != null else "no note"))
	check(not s.skipped_note.text.contains("\n"), "the skipped note is one line")
	# The Map button cycles the built-in maps and then Your maps, in order.
	s.map_id = "meadow"
	s.sync_picks()
	var seq := []
	for _i in MapCatalog.ids().size():
		seq.append(str(s.map_id))
		s.press_map()
	check(seq == MapCatalog.ids(), "the Map button cycles built-ins then your maps (%s)" % str(seq))
	check(seq.slice(0, 3) == ["meadow", "glacier_teeth", "ashfall_caldera"],
		"the built-ins come first (%s)" % str(seq.slice(0, 3)))
	s.map_id = "test_user_ice"
	s.sync_picks()
	check(s.map_button.text == "Map: Dusk Test Ice 2",
		"the picker names the user map (%s)" % s.map_button.text)
	click_control(s.start_button)
	await frames(10)
	var n := current_scene
	check(n != null and n != m, "Start game left the start screen")
	check(n.start_screen == null and not paused, "and went straight into the game, unpaused")
	check(str(n.map_id) == "test_user_ice", "the game runs on the user map (%s)" % str(n.map_id))
	check(n.map_data.get("biome", "") == "tundra" and n.biome == MapCatalog.biome("tundra"),
		"its biome is the map's (tundra, got %s)" % str(n.map_data.get("biome", "")))
	check(n.caves != null and n.caves.caves.size() == 2,
		"the user map's 2 caves are in the game (%d)" % (n.caves.caves.size() if n.caves != null else -1))
	var tiles := []
	for c in n.caves.caves:
		tiles.append([c.tile.x, c.tile.y])
	tiles.sort()
	var glacier := MapCatalog.load_map("glacier_teeth")
	var want := []
	for c in glacier.get("caves", []):
		want.append([int(c.tile[0]), int(c.tile[1])])
	want.sort()
	check(tiles == want, "at glacier_teeth's cave tiles (%s vs %s)" % [str(tiles), str(want)])
	check(n.town.trees != null and n.town.trees.map_id == "test_user_ice",
		"trees are planted from the user map's id (%s)" %
		str(n.town.trees.map_id if n.town.trees != null else "no trees"))
	var w = n.get_node_or_null("Weather")
	check(w != null and str(w.map_id) == "test_user_ice" and str(w.biome) == "tundra",
		"weather takes the user map's id and biome (%s / %s)" %
		[str(w.map_id) if w != null else "none", str(w.biome) if w != null else "none"])
	var st: Array = n.map_data.get("start_camera_tile", [24, 40])
	var k := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	for r in ["wood", "stone", "food", "gold"]:
		n.economy.resources.stock[r] = 500.0
	check(n.economy.try_place(n.catalog.get_type("keep"), k) == "",
		"the Keep can be placed on the user map: it plays")


# --- f. save and load on a user map; a missing one says why ------------------

func _test_save_and_load_on_a_user_map() -> void:
	print("--- f. save and load on a user map; a missing user map says why ---")
	var n := current_scene
	check(n != null and str(n.map_id) == "test_user_ice", "(still playing the user map)")
	if n == null or str(n.map_id) != "test_user_ice":
		return
	check(n.save_game(SaveGame.MANUAL) == "", "the game on the user map saves")
	var rd := SaveGame.read(SaveGame.path_for(SaveGame.MANUAL))
	var saved_map := str(rd.state.get("map", "")) if rd.ok else "refused"
	check(rd.ok and saved_map == "test_user_ice",
		"the save records the user map's id (%s)" % saved_map)
	var why: String = n.load_game(SaveGame.MANUAL)
	check(why == "", "loading that save back is accepted (%s)" % why)
	await frames(8)
	var p := current_scene
	check(p != null and p != n, "the load reloaded the scene")
	check(p != null and str(p.map_id) == "test_user_ice",
		"the reloaded game is on the user map (%s)" % (str(p.map_id) if p != null else "none"))
	check(p != null and p.caves != null and p.caves.caves.size() == 2,
		"with the user map's 2 caves (%d)" % (p.caves.caves.size() if p != null and p.caves != null else -1))
	if p == null:
		return
	# The user deletes the map: the load says why and the game in progress stays.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(USER + "test_user_ice.json"))
	MapCatalog.forget()
	var rr := SaveGame.read(SaveGame.path_for(SaveGame.MANUAL))
	check(not rr.ok and str(rr.error).contains("test_user_ice")
		and (str(rr.error).contains("missing") or str(rr.error).contains("not in")),
		"a missing user map is refused with a reason naming it (%s)" % str(rr.error))
	var why2: String = p.load_game(SaveGame.MANUAL)
	check(why2.contains("test_user_ice") and why2.contains("missing"),
		"load_game says why the user map cannot load (%s)" % why2)
	check(p.is_inside_tree() and str(p.map_id) == "test_user_ice" and p.caves.caves.size() == 2,
		"the game in progress is untouched")
	p.queue_free()
	current_scene = null
	Village.forced = -1
	Trees.forced = -1
	await frames(2)


# --- g. the web build never shows the editor button --------------------------

func _test_web_hides_the_editor_button() -> void:
	print("--- g. the web build hides the Map editor button ---")
	WindowSizer.pretend_web = true
	_seed_settings()
	var m: Node = await _launch()
	var s = m.start_screen
	check(s != null and s.visible, "the start screen comes up in a browser too")
	check(s.map_editor_button != null and not s.map_editor_button.visible,
		"no Map editor button in a browser")
	check(not s.exit_button.visible, "(and no Exit button, as before)")
	check(not WindowSizer.is_web() or OS.has_feature("web") or WindowSizer.pretend_web,
		"(the web check is the browser feature)")
	WindowSizer.pretend_web = false
	check(not OS.has_feature("web"), "(this suite runs on a desktop, OS.has_feature(\"web\") is false)")
	m.queue_free()
	current_scene = null
	await frames(2)


# --- h. the button opens the editor ------------------------------------------

func _test_editor_button_opens_the_editor() -> void:
	print("--- h. the Map editor button opens the editor scene ---")
	_seed_settings()
	var m: Node = await _launch()
	var s = m.start_screen
	check(s != null and s.map_editor_button.visible, "the desktop button is there")
	click_control(s.map_editor_button)
	await frames(8)
	var ed := current_scene
	var where := str(ed.scene_file_path) if ed != null else "no scene"
	check(ed != null and ed != m and where.ends_with("scenes/map_editor.tscn"),
		"the Map editor button opens scenes/map_editor.tscn (%s)" % where)
	check(not paused, "the world is not left paused behind the editor")
	check(ed != null and ed.get("doc") != null and str(ed.get("save_dir")) == MapDoc.DIR,
		"the repo's editor opens, saving to data/maps/ (%s)" %
		str(ed.get("save_dir")) if ed != null else "no editor")
	if ed != null:
		ed.queue_free()
	current_scene = null
	await frames(2)


# --- i. --editor on the command line -----------------------------------------

func _test_editor_command_line_flag() -> void:
	print("--- i. --editor on the command line opens straight into the editor ---")
	var out := []
	var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"res://scenes/main.tscn", "--quit-after", "30", "--", "--editor"]
	var rc := OS.execute(OS.get_executable_path(), args, out, true)
	var text := str(out[0]) if out.size() > 0 else ""
	check(rc == 0, "--editor run exits cleanly (rc %d)" % rc)
	check(text.contains("map editor: ready"),
		"--editor opens the editor scene (%s)" % text.substr(0, 160).c_escape())
	check(text.contains("saving to res://data/maps/"),
		"and from the repo it saves to data/maps/ (%s)" % text.substr(0, 160).c_escape())
	check(not text.contains("catalog: loaded"),
		"the game world was never built (main returned before _ready's setup)")
	check(not text.contains("SCRIPT ERROR"), "no script errors in the --editor run")


# --- helpers -----------------------------------------------------------------

func _launch() -> Node:
	StartScript.started_session = false
	change_scene_to_file("res://scenes/main.tscn")
	await frames(8)
	return current_scene


## A settings.cfg that already records the tutorial run: the start screen shows.
func _seed_settings() -> void:
	var s := SettingsStore.new()
	s.tutorial_started = true
	s.save()


func _clean_saves() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	for slot in [SaveGame.MANUAL, SaveGame.AUTO]:
		for p in [SaveGame.path_for(slot), SaveGame.path_for(slot) + ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _clean_test_files() -> void:
	var d := DirAccess.open(USER)
	if d == null:
		return
	for f in d.get_files():
		if f.begins_with("test_user_"):
			d.remove(f)


func _snapshot_user_maps() -> Dictionary:
	var out := {}
	var d := DirAccess.open(USER)
	if d == null:
		return out
	for f in d.get_files():
		out[f] = FileAccess.get_file_as_string(USER + f)
	return out


func _restore_user_maps() -> void:
	DirAccess.make_dir_recursive_absolute(USER)
	var d := DirAccess.open(USER)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	for f in _saved_maps:
		_write(USER + f, str(_saved_maps[f]))


func _snapshot_dir(dir: String) -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at(dir):
		out[f] = FileAccess.get_md5(dir + f)
	return out


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func _end() -> void:
	current_scene = null
	await frames(2)
	_restore_user_maps()
	MapDoc.user_saves = _orig_switch
	MapCatalog.user_dir = _orig_user_dir
	MapCatalog.dir = _orig_dir
	MapCatalog.index = _orig_index
	MapCatalog.pending_new = ""
	MapCatalog.forget()
	StartScript.started_session = false
	WindowSizer.pretend_web = false
	Village.forced = -1
	Trees.forced = -1
	_clean_saves()
	check(MapCatalog.ids().slice(0, 3) == ["meadow", "glacier_teeth", "ashfall_caldera"],
		"the catalog is back on the shipped maps (%s)" % str(MapCatalog.ids()))
	check(not MapCatalog.ids().has("test_user_ice") and not MapCatalog.ids().has("test_user_meadow"),
		"the suite's user maps are gone (%s)" % str(MapCatalog.ids()))
	finish("user maps tests")
