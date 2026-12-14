extends "res://tests/test_base.gd"
## Mandatory first-run tutorial (Jamie, 2026-12-14): the very first start
## (no settings.cfg tutorial record and no save) skips the start screen and
## starts a New game on the grassland map (meadow) at the default difficulty
## and bot level with the tutorial / opening quests running. From the second
## start on (or once the tutorial is finished, or the player has a save) the
## normal start screen comes up. Web build: same code.
##   godot --headless --path . -s res://tests/test_first_start.gd

const PATH := "user://test_first_start.cfg"
const StartScript := preload("res://scripts/start_screen.gd")
const Village := preload("res://scripts/village.gd")


func _initialize() -> void:
	SettingsStore.default_path = PATH
	_clean()
	Village.forced = 1
	await _test_first_start()
	await _test_second_start()
	await _test_save_shows_screen()
	await _test_tutorial_finished_shows_screen()
	await _test_web_first_start()
	_clean()
	Village.forced = -1
	StartScript.started_session = false
	current_scene = null
	await frames(2)
	finish("first start tests")


func _clean() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	for slot in [SaveGame.MANUAL, SaveGame.AUTO]:
		for p in [SaveGame.path_for(slot), SaveGame.path_for(slot) + ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _launch() -> Node:
	StartScript.started_session = false
	change_scene_to_file("res://scenes/main.tscn")
	await frames(6)
	return current_scene


func _test_first_start() -> void:
	print("first start: fresh settings, no save -> meadow with the tutorial, no start screen")
	var cfg := ConfigFile.new()
	check(cfg.load(PATH) != OK, "(no settings.cfg yet)")
	check(not SaveGame.exists(SaveGame.MANUAL) and not SaveGame.exists(SaveGame.AUTO), "(no save yet)")
	var m := await _launch()
	check(m != null, "the game launched")
	check(m.start_screen == null, "first start: no start screen")
	check(not paused, "first start: the world is not paused behind a screen")
	check(m.map_id == "meadow", "first start: on the grassland map (%s)" % str(m.map_id))
	check(m.settings.difficulty == SettingsStore.DEFAULT_DIFFICULTY,
		"first start: default difficulty (%d)" % m.settings.difficulty)
	check(m.settings.bot == SettingsStore.DEFAULT_BOT and Bots.current() == SettingsStore.DEFAULT_BOT,
		"first start: default bot level (%s)" % str(Bots.current()))
	check(m.village != null, "first start: village layer (tutorial + quests) is on")
	if m.village != null:
		m.village.tutorial.check()
		m.village.quests.check()
		check(m.village.tutorial.text() == "Place your Keep on open grass",
			"first start: tutorial hint shows (%s)" % m.village.tutorial.text())
		check(str(m.village.quests.current().get("id", "")) == "keep",
			"first start: opening quest is running (%s)" % str(m.village.quests.current().get("id", "")))
	check(SaveGame.pending.is_empty(), "first start: no load pending")
	var c2 := ConfigFile.new()
	check(c2.load(PATH) == OK and bool(c2.get_value("tutorial", "started", false)),
		"first start: the tutorial start is recorded in settings.cfg")


func _test_second_start() -> void:
	print("second start: the tutorial record exists -> normal start screen")
	var m := await _launch()
	check(m.start_screen != null and m.start_screen.visible, "second start: the start screen comes up")
	check(paused, "second start: the world is paused behind it")


func _test_save_shows_screen() -> void:
	print("a save with no settings record -> normal start screen")
	var m := current_scene
	var state: Dictionary = m.collect_state()
	paused = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	check(not SaveGame.exists(SaveGame.MANUAL), "(no save yet)")
	check(SaveGame.write(SaveGame.path_for(SaveGame.MANUAL), state) == "", "a manual save exists")
	var n := await _launch()
	check(n.start_screen != null and n.start_screen.visible, "with a save: the start screen comes up")
	check(paused, "with a save: paused behind the start screen")
	paused = false
	_clean()


func _test_tutorial_finished_shows_screen() -> void:
	print("a settings.cfg tutorial record (done hints) -> normal start screen")
	var s := SettingsStore.new()
	s.load_file()
	s.hints_done = ["keep"]
	s.save()
	var m := await _launch()
	check(m.start_screen != null and m.start_screen.visible,
		"tutorial record present: the start screen comes up")
	check(paused, "paused behind the start screen")
	paused = false
	_clean()


func _test_web_first_start() -> void:
	print("web build: fresh settings + no save -> meadow with tutorial; next start -> start screen")
	WindowSizer.pretend_web = true
	var m := await _launch()
	check(m.start_screen == null and not paused, "web first start: no start screen, not paused")
	check(m.map_id == "meadow", "web first start: grassland map (%s)" % str(m.map_id))
	check(m.village != null, "web first start: tutorial + quests layer running")
	if m.village != null:
		m.village.tutorial.check()
		check(m.village.tutorial.text() == "Place your Keep on open grass",
			"web first start: tutorial hint shows (%s)" % m.village.tutorial.text())
	check(m.settings.difficulty == SettingsStore.DEFAULT_DIFFICULTY, "web first start: default difficulty")
	var n := await _launch()
	check(n.start_screen != null and n.start_screen.visible, "web second start: the start screen comes up")
	check(not n.start_screen.exit_button.visible, "web start screen: no Exit button")
	paused = false
	WindowSizer.pretend_web = false
