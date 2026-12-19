extends SceneTree
## Dusk C-editor screenshots (needs a REAL window, not --headless):
##   godot --path . -s res://tests/dusk_editor_shot.gd [-- --out=DIR]
## Writes into C:/Users/jamie/prompts/ck-dusk/shots/editor/ by default:
##   editor_start_desktop.png   the start screen (256 x 256): Map editor button,
##                              the user's map picked ("Map: Dusk Demo Isle")
##   editor_start_skipped.png   a broken file in user://maps/ skipped with its
##                              one-line reason under the Map button
##   editor_start_portrait.png  iPhone 13 portrait (256 x 497) start screen
##   editor_map_day.png         playing the user map by day (village, trees)
##   editor_map_night.png       the same at night (weather/trees on the map)
##   editor_window.png          the map editor open on the user map (its own
##                              window, the status line showing the user path)
## Uses its own settings.cfg and leaves user://maps/ as it found it.

const OUT := "C:/Users/jamie/prompts/ck-dusk/shots/editor/"
const PATH := "user://test_dusk_editor_shot.cfg"
const USER := "user://maps/"
const DEMO_ID := "dusk_editor_demo"
const BROKEN := "dusk_editor_broken.json"
const Layout := preload("res://scripts/phone_layout.gd")
const Village := preload("res://scripts/village.gd")
const Trees := preload("res://scripts/trees.gd")
const DayNight := preload("res://scripts/day_night.gd")

var out := OUT
var main: Node


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	if not out.ends_with("/"):
		out += "/"
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func _shot(file: String) -> void:
	for _i in 6:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out + file)
	print("saved %s %s" % [out + file, img.get_size()])


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func _rm(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _run() -> void:
	SettingsStore.default_path = PATH
	_rm(PATH)
	for slot in [SaveGame.MANUAL, SaveGame.AUTO]:
		_rm(SaveGame.path_for(slot))
	_rm(USER + BROKEN)
	# The settings record says the tutorial was seen: the start screen shows.
	var st := SettingsStore.new()
	st.tutorial_started = true
	st.save()
	# A user map: the real glacier_teeth map, renamed and saved into user://maps/.
	var doc := MapDoc.open("glacier_teeth")
	doc.set_field("name", "Dusk Demo Isle")
	var err := doc.save_as(DEMO_ID, USER)
	print("demo map saved: '%s'" % err)
	MapCatalog.forget()

	Village.forced = 1
	Trees.forced = 1
	DayNight.forced = 1

	# --- the start screen (desktop) ---
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(3)
	if main.start_screen == null:
		main.show_start_screen()
	var s = main.start_screen
	MapCatalog.forget()
	s.map_id = DEMO_ID
	s.sync_picks()
	await frames(8)
	await _shot("editor_start_desktop.png")

	# --- a broken map file is skipped with its reason ---
	_write(USER + BROKEN, "{ this is not json")
	MapCatalog.forget()
	s.open()
	s.map_id = DEMO_ID
	s.sync_picks()
	await frames(8)
	await _shot("editor_start_skipped.png")
	_rm(USER + BROKEN)
	MapCatalog.forget()
	s.open()
	s.map_id = DEMO_ID
	s.sync_picks()
	await frames(4)

	# --- iPhone 13 portrait (256 x 497) ---
	root.content_scale_size = Vector2i(Layout.BASE, 497)
	root.size = Vector2i(Layout.BASE * 2, 497 * 2)
	main.apply_phone_layout(Layout.plan(Vector2i(1170, 1992), 3.0, true))
	s.map_id = DEMO_ID
	s.sync_picks()
	await frames(8)
	await _shot("editor_start_portrait.png")
	root.content_scale_size = Vector2i(256, 256)
	root.size = Vector2i(256, 256)
	paused = false
	main.queue_free()
	main = null
	await frames(3)

	# --- playing the user map by day and by night ---
	MapCatalog.forget()
	MapCatalog.pending_new = DEMO_ID
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(10)
	print("playing map: %s" % str(main.map_id))
	for r in ["wood", "stone", "food", "gold"]:
		main.economy.resources.stock[r] = 999.0
	var start: Array = main.map_data.get("start_camera_tile", [24, 40])
	var k := Vector2i(int(start[0]) - 1, int(start[1]) - 1)
	main.economy.try_place(main.catalog.get_type("keep"), k)
	var want := ["house", "house", "farm", "house", "storehouse", "house", "woodcutter", "house"]
	var placed := 0
	for ring in range(3, 9):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if placed >= want.size() or maxi(absi(dx), absi(dy)) != ring:
					continue
				if main.economy.try_place(main.catalog.get_type(want[placed]), k + Vector2i(dx, dy)) == "":
					placed += 1
	main.camera.jump_to(Vector2(k) * 16.0 + Vector2(16, 16))
	await frames(30)
	for phase in [["day", 180.0], ["night", 480.0]]:
		main.day_night.time = float(phase[1])
		main.day_night._update_look()
		await frames(10)
		await _shot("editor_map_%s.png" % phase[0])
	main.queue_free()
	main = null
	await frames(4)
	MapCatalog.pending_new = ""

	# --- the editor window open on the user map ---
	var app = load("res://scenes/map_editor.tscn").instantiate()
	root.add_child(app)
	await frames(4)
	print("editor opened the user map: %s" % str(app.open_map(DEMO_ID)))
	app.view.set_zoom(1.0)
	app.view.set_origin(Vector2.ZERO)
	app.view.set_hover(Vector2i(24, 40))
	await frames(6)
	await _shot("editor_window.png")
	app.queue_free()
	await frames(3)

	# --- clean up ---
	_rm(USER + DEMO_ID + ".json")
	_rm(USER + BROKEN)
	_rm(PATH)
	for slot in [SaveGame.MANUAL, SaveGame.AUTO]:
		_rm(SaveGame.path_for(slot))
	MapCatalog.forget()
	Village.forced = -1
	Trees.forced = -1
	DayNight.forced = -1
	print("done")
	quit()
