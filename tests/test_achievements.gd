extends "res://tests/test_base.gd"
## Village mode, part 3 (Villages chat): achievements. Data, unlock checks,
## the toast, the pause menu page (fits 212 x 190), and keeping them across
## games in user://test_achievements.json.
##   godot --headless --path . -s res://tests/test_achievements.gd

const PATH := "user://test_achievements.cfg"
const Village := preload("res://scripts/village.gd")
const KEEP_AT := Vector2i(23, 19)

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	var AchScript = load("res://scripts/achievements.gd")
	# Isolate: many suites touch user://test_achievements.json (remove or save it),
	# and two runs at once would race on it. A unique file keeps this test honest.
	AchScript.file_override = "user://test_achievements_isolated.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(AchScript.file_path()))
	check(AchScript.file_path() == "user://test_achievements_isolated.json", "the test uses its own isolated achievements file")
	main = await new_main()
	_test_data()
	await _test_unlocks()
	await _test_page()
	main.free()
	await _test_kept()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(AchScript.file_path()))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("achievement tests")


func ach() -> Node:
	return main.village.achievements


func build(type: String) -> String:
	var bt: Dictionary = main.catalog.get_type(type)
	for y in main.model.height:
		for x in main.model.width:
			if main.economy.check_place(bt, Vector2i(x, y)) == "":
				return main.economy.try_place(bt, Vector2i(x, y))
	return "no spot"


func _test_data() -> void:
	var a = ach()
	check(a.list.size() >= 15, "at least 15 achievements")
	var ids := {}
	var ok := true
	for e in a.list:
		if ids.has(e.id) or str(e.name).length() > 16 or str(e.info).length() > 30:
			ok = false
			print("  bad entry: ", e)
		ids[e.id] = true
	check(ok, "unique ids, names ≤16 and info ≤30 characters")
	check(a.count() == 0 and a.unlocked.is_empty(), "nothing unlocked in a fresh profile")


func _test_unlocks() -> void:
	var a = ach()
	var got: Array = []
	a.unlocked_one.connect(func(e): got.append(str(e.id)))
	for t in main.towns:
		t.economy.base_storage = -1.0
		t.economy.update_caps()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 900.0
	check(main.economy.try_place(main.catalog.get_type("keep"), KEEP_AT) == "", "Keep placed")
	a.check()
	check(got == ["first_stone"] and a.is_unlocked("first_stone"), "First Stone unlocks with the Keep")
	a._process(0.0)
	check(a.toast_text() == "Achievement: First Stone", "toast shows it")
	var r: Rect2 = a.toast.get_global_rect()
	var win := Rect2(Vector2.ZERO, main.get_viewport().get_visible_rect().size)
	check(win.encloses(r) and r.end.y < win.size.y - main.STRIP, "toast inside the window, above the toolbar")
	a._process(a.TOAST_SECONDS + 0.1)
	check(a.toast_text() == "", "toast goes after 3 s")
	main.territory.bonus = 99.0
	for i in 5:
		build("house")
	a.check()
	check(a.is_unlocked("homestead"), "Homestead: 5 Houses")
	check(main.territory.cells().size() >= 400 and a.is_unlocked("wide_lands"), "Wide Lands: 400 tiles of land")
	check(a.is_unlocked("full_stores") == false, "no cap yet: Full Stores still locked")
	main.economy.base_storage = 100.0
	main.economy.update_caps()
	for res in ["food", "wood", "stone"]:
		main.economy.resources.stock[res] = 0.0
		main.economy.resources.add(res, 9999.0)
	main.economy.resources.stock["gold"] = 0.0
	a.check()
	check(not a.is_unlocked("full_stores"), "three full stores aren't enough")
	main.economy.resources.add("gold", 9999.0)
	a.check()
	check(a.is_unlocked("full_stores"), "Full Stores: every resource at its cap")
	clear_cave(main, main.caves.caves[0].id)
	a.check()
	check(a.is_unlocked("cave_breaker") and not a.is_unlocked("clean_sweep"), "Cave Breaker after one cave")
	main.research.complete("masonry")
	a.check()
	check(a.is_unlocked("scholar"), "Scholar after a tech")
	var t: RefCounted = main.towns[0]
	for id in ["quarry", "barracks", "market", "manor", "research"]:
		main.village.shop.unlock(t, id)
	a.check()
	check(a.is_unlocked("shopkeeper"), "Shopkeeper: a whole shop unlocked")
	check(a.count() == got.size() and a._queue.size() == got.size() - 1, "every unlock queued for its own toast")
	var data = JSON.parse_string(FileAccess.get_file_as_string(a.file_path()))
	check(data is Dictionary and data.unlocked.has("homestead"), "saved to the achievements file")


func _test_page() -> void:
	var a = ach()
	main.open_menu()
	await frames(1)
	var btn: Button = null
	for c in main.menu.main_page.get_children():
		if c is Button and c.text == "Achievements":
			btn = c
	check(btn != null and btn.get_index() == main.menu.exit_button.get_index() - 1, "Achievements button above Exit")
	click_control(btn)
	await frames(2)
	check(a.page.visible and not main.menu.main_page.visible, "the page opens")
	check(a.page_title.text == "Achievements %d/%d" % [a.count(), a.list.size()], "title counts them")
	check(a.page_rows.get_child_count() == a.list.size(), "one row per achievement")
	var pr: Rect2 = main.menu.panel.get_global_rect()
	check(pr.size.x <= 212 and pr.size.y <= 190, "page fits 212 x 190 (is %s)" % pr.size)
	var win := Rect2(Vector2.ZERO, main.get_viewport().get_visible_rect().size)
	check(win.encloses(pr), "inside the window")
	var mr: Rect2
	main.menu.show_main()
	await frames(1)
	check(not a.page.visible and main.menu.main_page.visible, "Back/menu page hides it")
	mr = main.menu.panel.get_global_rect()
	check(win.encloses(mr), "menu page with the extra button still fits the window")
	main.menu.close()
	await frames(1)


func _test_kept() -> void:
	main = await new_main()
	check(ach().is_unlocked("homestead") and ach().is_unlocked("first_stone"), "a new game keeps the achievements")
	check(not ach().is_unlocked("questor"), "locked ones stay locked")
	ach().check()
	check(ach()._queue.is_empty(), "no toast again for old ones")
	main.free()
