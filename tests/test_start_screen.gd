extends "res://tests/test_base.gd"
## Start screen (launch): the title + Start game / Load / Settings / Exit page
## that comes up when the engine starts main.tscn, before any map is played.
## Run:
##   godot --headless --path . -s res://tests/test_start_screen.gd
## Uses user://test_settings.cfg, never the real user://settings.cfg (and so the
## test save slots, see SaveGame.path_for).
##
## The launch itself is the engine's own path: change_scene_to_file(main.tscn)
## (what Godot does for the first scene, and what new_game / load_game use), so
## get_tree().current_scene is main during _ready. A suite's own new_main()
## (current_scene null) must get no screen at all.

const PATH := "user://test_settings.cfg"
const StartScript := preload("res://scripts/start_screen.gd")
const Layout := preload("res://scripts/phone_layout.gd")

var launch_main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	_clean_saves()
	# Jamie, 2026-12-14: the very first start (no tutorial record, no save) now
	# goes straight into the meadow tutorial (tests/test_first_start.gd). This
	# suite is about the start screen, so it starts on the second-start path.
	_seed_tutorial_record()
	await _test_no_screen_in_a_suite()
	await _test_launch()
	await _test_start_game()
	await _test_loads()
	await _test_settings()
	await _test_exit()
	await _test_deck_blocked()
	await _test_portrait()
	await _test_web()
	await _test_reload_keeps_the_screen_away()
	_clean_saves()
	finish("start screen tests")


func _clean_saves() -> void:
	for slot in [SaveGame.MANUAL, SaveGame.AUTO]:
		for p in [SaveGame.path_for(slot), SaveGame.path_for(slot) + ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


## A settings.cfg that already records the tutorial run: the start screen shows.
func _seed_tutorial_record() -> void:
	var s := SettingsStore.new()
	s.tutorial_started = true
	s.save()


## The engine's launch: main.tscn becomes the current scene.
func _launch() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await frames(3)
	launch_main = current_scene


## A fresh Main added by a test (current_scene is null or another scene): no
## start screen, so every existing suite and sim keeps running as before.
func _test_no_screen_in_a_suite() -> void:
	StartScript.started_session = false
	var m := await new_main()
	check(m.start_screen == null, "a suite's Main (not the engine's scene) gets no start screen")
	check(not paused, "a suite's Main is not paused")
	check(not m.menu.start_back.is_valid(), "the pause menu's Back is normal")
	m.queue_free()
	await frames(2)


## Launch: the screen comes up and the world behind it is paused.
func _test_launch() -> void:
	StartScript.started_session = false
	await _launch()
	var m := launch_main
	var s = m.start_screen
	check(s != null and s.visible, "main as the engine's scene shows the start screen")
	check(paused, "the world is paused behind the start screen")
	check(s == m.find_child("StartScreen", true, false), "the screen is the Main's own StartScreen node")
	check(s.title.text == "Corner Kingdoms", "title says Corner Kingdoms (%s)" % s.title.text)
	check(s.start_button.text == "Start game", "Start game button")
	check(s.load_button.text == "Load game" and s.load_auto_button.text == "Load autosave",
		"Load game / Load autosave buttons")
	check(s.settings_button.text == "Settings" and s.exit_button.text == "Exit", "Settings / Exit buttons")
	check(s.load_button.disabled and s.load_auto_button.disabled, "no save files: both Load buttons greyed out")
	check(s.exit_button.visible, "Exit is shown on the desktop")
	# Nothing of the game moves behind it.
	var t0: float = m.play_time
	var wood0: float = m.economy.resources.get_amount("wood")
	await frames(30)
	check(m.play_time == t0, "play time does not run behind the start screen")
	check(m.economy.resources.get_amount("wood") == wood0, "the economy does not run behind it")
	check(s.visible and paused, "the screen is still there after 30 frames")


## Start game: a new game on a random map out of the catalog's 3 maps.
func _test_start_game() -> void:
	var s = launch_main.start_screen
	check(s.on_new_game.get_object() == launch_main and s.on_new_game.get_method() == "new_game",
		"Start game goes through main.new_game (the pause menu's New game path)")
	var ids: Array = MapCatalog.ids()
	check(ids.size() == 3, "the catalog lists 3 maps (%d)" % ids.size())
	var seen := {}
	for _i in 50:
		seen[s.random_map()] = true
	check(seen.size() == 3, "50 random map picks cover all %d maps" % seen.size())
	check(seen.keys().all(func(id): return ids.has(id)), "every pick is a catalog id")
	var got := []
	s.on_new_game = func(id: String): got.append(id)
	click_control(s.start_button)
	check(got.size() == 1 and ids.has(got[0]), "Start game starts a new game on %s" % [got])
	check(StartScript.started_session, "Start game marks this run as started")


## The Load buttons follow the save files.
func _test_loads() -> void:
	var s = launch_main.start_screen
	_clean_saves()
	s.refresh_saves()
	check(s.load_button.disabled and s.load_auto_button.disabled, "still no saves: both Load buttons greyed out")
	var state: Dictionary = launch_main.collect_state()
	check(SaveGame.write(SaveGame.path_for(SaveGame.MANUAL), state) == "", "a manual save is written")
	s.refresh_saves()
	check(not s.load_button.disabled, "Load game is clickable once a save exists")
	check(s.load_auto_button.disabled, "Load autosave stays greyed out without an autosave")
	var slots := []
	s.on_load = func(slot: String): slots.append(slot); return ""
	s.open()   # (the button tests above left it hidden)
	click_control(s.load_button)
	check(slots == [SaveGame.MANUAL], "Load game loads the manual slot (%s)" % [slots])
	check(SaveGame.write(SaveGame.path_for(SaveGame.AUTO), state) == "", "an autosave is written")
	s.refresh_saves()
	check(not s.load_auto_button.disabled, "Load autosave is clickable once an autosave exists")
	slots.clear()
	s.open()
	click_control(s.load_auto_button)
	check(slots == [SaveGame.AUTO], "Load autosave loads the auto slot (%s)" % [slots])
	# A broken load stays on the screen and says why.
	s.on_load = func(_slot: String): return "Save file is broken"
	s.open()
	click_control(s.load_button)
	check(s.visible and s.message.visible and s.message.text == "Save file is broken",
		"a failed load stays on the start screen and says why")
	s.set_message("")
	s.on_load = func(_slot: String): return ""


## Settings is the pause menu's Settings page; Back returns to the start screen.
func _test_settings() -> void:
	var s = launch_main.start_screen
	click_control(s.settings_button)
	await frames(1)
	check(not s.visible and launch_main.menu.is_open() and launch_main.menu.settings_page.visible,
		"Settings opens the pause menu's Settings page")
	check(paused, "still paused on the Settings page")
	click_control(launch_main.menu.back_button)
	await frames(1)
	check(s.visible and not launch_main.menu.is_open() and paused,
		"Back returns to the start screen, still paused")
	click_control(s.settings_button)
	await frames(1)
	key(KEY_ESCAPE)
	await frames(1)
	check(s.visible and not launch_main.menu.is_open() and paused, "Esc on Settings returns to the start screen")
	check(not launch_main.menu.start_back.is_valid(), "the Back-to-start hook is used up")


## Exit: on the desktop it exits (main.exit_game).
func _test_exit() -> void:
	var s = launch_main.start_screen
	var exits := [0]
	s.on_exit = func(): exits[0] += 1
	check(s.exit_button.visible, "Exit is on the start screen on the desktop")
	click_control(s.exit_button)
	check(exits[0] == 1, "Exit exits (%d)" % exits[0])


## The deck / toolbar / map behind the screen get no clicks.
func _test_deck_blocked() -> void:
	var m := launch_main
	check(m.toolbar.visible, "the toolbar is behind the start screen")
	var occupied: int = m.model.occupied_count()
	var sel: bool = m.toolbar.has_selection()
	click(MOUSE_BUTTON_LEFT, Vector2(100, 232))   # on the toolbar strip
	click(MOUSE_BUTTON_LEFT, Vector2(128, 128))   # on the map
	await frames(2)
	check(m.model.occupied_count() == occupied, "a click on the map builds nothing behind the start screen")
	check(m.toolbar.has_selection() == sel, "a click on the toolbar changes nothing behind it")


## Portrait phones: buttons at least 48 css px, the panel inside 256 x N.
func _test_portrait() -> void:
	var s = launch_main.start_screen
	var phones := [[390, 664, 3.0], [430, 740, 3.0], [375, 550, 2.0], [412, 840, 2.625]]
	for ph in phones:
		var tag := "%dx%d x%s" % [ph[0], ph[1], ph[2]]
		var plan: Dictionary = Layout.plan(Vector2i(roundi(ph[0] * ph[2]), roundi(ph[1] * ph[2])), ph[2], true)
		check(plan.on, tag + ": the portrait layout is on")
		s.apply_plan(plan)
		s.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)   # the 256 x N canvas
		s.size = Vector2(Layout.BASE, int(plan.height))
		await frames(1)
		var cpg: float = float(plan.scale) / ph[2]   # css px per game px
		for b in s.buttons:
			check(b.custom_minimum_size.y * cpg >= Layout.MIN_BUTTON_CSS - 0.001,
				"%s: '%s' is %.1f css px tall (>= 48)" % [tag, b.text, b.custom_minimum_size.y * cpg])
			var f: Font = b.get_theme_font("font")
			var need: float = f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				b.get_theme_font_size("font_size")).x
			check(need <= b.size.x + 0.5, "%s: '%s' fits its button (%.0f of %.0f px)" % [tag, b.text, need, b.size.x])
			check(b.get_theme_font_size("font_size") * cpg >= 10.0,
				"%s: '%s' text is %.1f css px (>= 10)" % [tag, b.text, b.get_theme_font_size("font_size") * cpg])
		var title_need: float = s.title.get_theme_font("font").get_string_size(s.title.text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, s.title.get_theme_font_size("font_size")).x
		check(title_need <= Layout.BASE - 12, tag + ": the title fits 256 px (%.0f)" % title_need)
		var pr: Rect2 = s.panel.get_global_rect()
		check(Rect2(0, 0, Layout.BASE, plan.height).encloses(pr),
			"%s: the panel %s is inside 256 x %d" % [tag, pr, plan.height])
		check(pr.size.y < plan.height - 8, "%s: the panel is the middle of the whole screen" % tag)
	# The desktop look again (the pause menu's sizes).
	s.apply_plan({})
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await frames(1)
	# 72 -> 84 wide with the Pixelify Sans font (the pause menu's buttons grew to fit their words).
	check(s.start_button.custom_minimum_size == Vector2(84, 13) and
		s.start_button.get_theme_font_size("font_size") == preload("res://scripts/ui_kit.gd").FONT_SIZE,
		"the desktop buttons keep the pause menu's 84 x 13 look (and its text size: 8 before Pixelify Sans, UiKit.FONT_SIZE now)")


## In a browser there is no window to quit: no Exit button (the page still
## opens the same way).
func _test_web() -> void:
	WindowSizer.pretend_web = true
	StartScript.started_session = false
	await _launch()
	var m := launch_main
	check(m.start_screen != null and m.start_screen.visible, "the start screen comes up in a browser too")
	check(not m.start_screen.exit_button.visible, "no Exit button in a browser")
	WindowSizer.pretend_web = false


## New game and Load reload the scene: the reloaded Main must go straight into
## the game (never the start screen again).
func _test_reload_keeps_the_screen_away() -> void:
	launch_main.new_game("meadow")
	check(StartScript.started_session, "main.new_game marks the run as started")
	check(MapCatalog.pending_new == "meadow", "new_game passes the map through MapCatalog.pending_new")
	await frames(3)
	var m := current_scene
	check(m != null and m != launch_main and is_instance_valid(m), "the scene reloaded")
	check(m.start_screen == null and not paused, "the reloaded New game starts straight into the map, unpaused")
	check(m.map_id == "meadow", "on the map new_game asked for (%s)" % (m.map_id if m != null else "?"))
	# Load: the same (a save exists from _test_loads).
	check(SaveGame.exists(SaveGame.MANUAL), "a save to load exists")
	var why: String = m.load_game(SaveGame.MANUAL)
	check(why == "", "load_game accepted the save (%s)" % why)
	await frames(4)
	var n := current_scene
	check(n != null and n != m and n.start_screen == null and not paused,
		"the reloaded Load starts straight into the saved game, unpaused")
