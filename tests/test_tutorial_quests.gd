extends "res://tests/test_base.gd"
## Village mode, part 2 (Villages chat): the quest chain + its top-left panel
## and the mini tutorial hints. Plays a new player from placing the Keep to
## clearing every cave and growing the land twice (growing map chat; it used
## to found a Settlement), checking the hint and the quest at each step.
##   godot --headless --path . -s res://tests/test_tutorial_quests.gd

const PATH := "user://test_tutorial_quests.cfg"
const Village := preload("res://scripts/village.gd")
const KEEP_AT := Vector2i(23, 39)

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	main = await new_main()
	_test_data()
	await _test_new_player()
	_test_panel()
	_test_catch_up()
	await _test_save_grown()
	main.free()
	await _test_hints_saved()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("tutorial + quest tests")


func rich() -> void:
	for t in main.towns:
		t.economy.base_storage = -1.0
		t.economy.update_caps()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 500.0


func build(type: String) -> String:
	var bt: Dictionary = main.catalog.get_type(type)
	var kc := Vector2(24, 40)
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
	return main.economy.try_place(bt, best) if best.x >= 0 else "no spot"


## Let the hint and quest checks run (they poll every 0.25 s).
func settle() -> void:
	main.village.quests.check()
	main.village.tutorial.check()
	main.village.quest_panel.refresh()
	await frames(1)


func hint() -> String:
	return main.village.tutorial.text()


func quest_id() -> String:
	return str(main.village.quests.current().get("id", ""))


func amount(r: String) -> float:
	return main.economy.resources.get_amount(r)


func _test_data() -> void:
	var tut = main.village.tutorial
	var font: Font = tut.label.get_theme_font("font")
	var fs: int = tut.label.get_theme_font_size("font_size")
	var all_short := true
	var all_fit := true
	for h in tut.hints:
		if tut.word_count(str(h.text)) > tut.MAX_WORDS:
			all_short = false
			print("  too long: ", h.text)
		if font.get_string_size(str(h.text), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 8 > 256:
			all_fit = false
			print("  too wide: ", h.text)
	check(tut.hints.size() >= 12, "at least 12 hints in data/hints.json")
	check(all_short, "every hint is 10 words or fewer")
	check(all_fit, "every hint fits the 256 px window")
	var q = main.village.quests
	var panel = main.village.quest_panel
	var titles_fit := true
	for e in q.chain:
		var w := font.get_string_size(str(e.title) + "  10/10", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if w > panel.WIDTH - 6:
			titles_fit = false
			print("  title too wide: ", e.title)
		var rw := font.get_string_size(q.reward_text(e), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if rw > panel.WIDTH - 6:
			titles_fit = false
			print("  reward too wide: ", q.reward_text(e))
	check(q.chain.size() >= 13, "at least 13 quests in the chain (extra ones go after the camp)")
	check(titles_fit, "every quest title (with progress) and reward fits the panel")
	var ids: Array = q.chain.map(func(e): return str(e.id))
	check(ids.slice(0, 3) == ["keep", "house", "farm"] and ids.slice(10, 13) == ["grow2", "camp", "grow5"],
		"chain runs Keep → … → grow twice → camp → grow 5 times")


func _test_new_player() -> void:
	var tb = main.toolbar
	rich()
	await settle()
	check(hint() == "Place your Keep on open grass", "step 1 hint: place the Keep")
	check(quest_id() == "keep" and main.village.quest_panel.title.text == "Place your Keep", "quest 1: Place your Keep")
	check(main.village.quest_panel.reward.text == "+10W", "its reward shows: +10W")
	var w := amount("wood")
	check(main.economy.try_place(main.catalog.get_type("keep"), KEEP_AT) == "", "Keep placed")
	await settle()
	check(quest_id() == "house" and is_equal_approx(amount("wood"), w + 10.0), "quest done: +10 Wood, next: Build a House")
	check(tb._status.text.begins_with("Quest done: Place your Keep!"), "status line says the quest is done")
	check(hint() == "Press B to open the shop", "step 2 hint: press B")
	key(KEY_B)
	await settle()
	check(hint() == "Build a House to grow", "step 3 hint: build a House")
	main.territory.bonus = 99.0
	var f := amount("food")
	check(build("house") == "", "House built")
	await settle()
	check(quest_id() == "farm" and is_equal_approx(amount("food"), f + 10.0), "quest 2 done: +10 Food")
	check(hint() == "Every building grows your ring of land", "step 4 hint: the ring")
	main.village.tutorial._process(7.0)
	await settle()
	check(hint() == "Farms make food: build one", "step 5 hint: build a Farm (after the ring hint was seen)")
	check(build("farm") == "", "Farm built")
	await settle()
	# Villager jobs: the two start villagers are idle, so the People hint takes its turn
	# (8 s) before the woodcutter hint. (Changed with the job system, see PROGRESS.md.)
	check(hint() == "Press V: send idle villagers to work", "step 5b hint: press V to give the idle villagers jobs")
	main.village.tutorial._process(9.0)
	await settle()
	check(hint() == "Woodcutters chop trees, then plant new ones" and quest_id() == "wood", "step 6: woodcutter hint, quest 4")
	check(main.village.quest_panel.title.text == "Chop and store wood  0/2", "two-part quest shows 0/2 (renamed from \"Storehouse + Woodcutter\", too wide for the panel in Pixelify Sans)")
	check(build("storehouse") == "", "Storehouse built")
	await settle()
	check(main.village.quest_panel.title.text == "Chop and store wood  1/2", "then 1/2")
	check(build("woodcutter") == "", "Woodcutter built")
	await settle()
	check(quest_id() == "quarry", "quest 4 done")
	check(hint() == "Grey buildings unlock when you meet their goal", "locked-buildings hint while the shop is open")
	check(build("quarry") == "" and build("house") == "", "Quarry and a second House built")
	await settle()
	check(quest_id() == "barracks", "quests 5 and 6 done")
	main.village.tutorial._process(7.0)
	await settle()
	check(hint() == "Build a Barracks, then an Archery Range", "hint: build a Barracks")
	check(main.toolbar.is_locked(main.toolbar.type_ids().find("research")), "Research still locked")
	check(build("barracks") == "", "Barracks built")
	await settle()
	check(quest_id() == "train" and not main.toolbar.is_locked(main.toolbar.type_ids().find("research")),
		"Barracks quest done and its reward unlocks Research here")
	check(hint() == "Click a Barracks or Archery Range to train", "hint: train soldiers")
	var bid: int = main.model.get_all_buildings().keys().filter(
		func(i): return main.model.get_building(i).type == "barracks")[0]
	for k in 3:   # one soldier per training since the wall + raids update
		check(main.barracks.enqueue(bid, "melee") == "", "soldier %d queued" % (k + 1))
	for i in 30:
		main.barracks.tick(1.0)
	await settle()
	check(main.army.soldier_count() == 3 and quest_id() == "cave", "3 soldiers trained: quest 8 done")
	check(hint() == "Q picks an army; right click enemies to attack", "hint: attack")
	var techs: int = main.research.done.size()
	var first: Dictionary = main.caves.caves[0]
	clear_cave(main, first.id)
	await settle()
	check(quest_id() == "caves" and main.research.done.size() == techs + 1, "first cave: quest 9 done, a free tech")
	check(hint() == "Clear every cave to grow the land", "hint: clear every cave")
	for c in main.caves.caves:
		clear_cave(main, c.id)
	await frames(2)   # the land grows at the end of the frame of the last clear
	await settle()
	check(main.growth.level == 1 and quest_id() == "grow2", "every cave cleared: the land grew, quest 10 done")
	check(main.towns.size() == 1 and main.toolbar._status.text.contains("The land grows"), "one city, and the line says the land grows")
	check(hint() == "New caves wait at the edge", "hint: new caves at the edge")
	for c in main.caves.caves:
		clear_cave(main, c.id)
	await frames(2)
	await settle()
	check(main.growth.level == 2 and quest_id() == "camp", "the new caves cleared: the land grew again, quest 11 done")
	var n: int = main.village.quests.chain.size()
	check(main.village.quest_panel.header.text == "Quest 12/%d" % n and main.village.quest_panel.reward.text == "+30G, Manor",
		"panel: Quest 12/n, +30G, Manor")


func _test_panel() -> void:
	var p = main.village.quest_panel
	var win := Rect2(Vector2.ZERO, main.get_viewport().get_visible_rect().size)
	var r: Rect2 = p.get_global_rect()
	check(win.encloses(r) and r.size.x <= p.WIDTH + 1, "panel inside the window, at most 140 px wide")
	check(r.position.y >= main.stock_label.get_global_rect().end.y, "panel under the stock bar")
	check(not r.intersects(main.hud.get_global_rect()), "panel doesn't cover the minimap/HUD")
	check(main.towns[0].view.ui_blockers.has(p), "panel blocks map clicks")
	click_control(p.header)   # Dusk B-uiclear: the header row is the collapse button
	check(p.collapsed and not p._body.visible, "a click on the header row folds the panel")
	check(p.header.text == "12/%d" % main.village.quests.chain.size(), "folded: just 12/n")
	key(KEY_J)
	check(not p.collapsed and p._body.visible, "J unfolds it")
	main.research_panel.open()
	main.village._process(0.0)
	check(not p.visible, "hidden while the Research panel is open")
	main.research_panel.close()
	main.village._process(0.0)
	check(p.visible, "back afterwards")
	var hb: Rect2 = main.village.tutorial.banner.get_global_rect()
	if main.village.tutorial.banner.visible:
		check(hb.end.y <= win.size.y - main.STRIP and win.encloses(hb), "hint banner sits above the toolbar, inside the window")
	else:
		print("  note: no hint banner was showing, the banner box was not checked")


func _test_catch_up() -> void:
	var q = main.village.quests
	var st: Dictionary = q.save_state()
	check(st.index == 11 and st.trained == 3, "quest state for the save")
	var stock: Dictionary = main.economy.resources.stock.duplicate()
	q.load_state({})   # an older save: no quest data
	check(q.index == 11 and main.economy.resources.stock == stock, "an older save catches up quietly (no rewards)")


func _test_hints_saved() -> void:
	var s := SettingsStore.new()
	s.load_file()
	check(s.hints_done.has("keep") and s.hints_done.has("shop") and s.hints_done.has("caves"), "done hints saved in settings.cfg")
	main = await new_main()
	await settle()
	check(hint() != "Place your Keep on open grass", "a new game doesn't repeat a done hint")
	main.village.tutorial.reset()
	check(hint() == "Place your Keep on open grass", "Reset hints brings them back")
	var s2 := SettingsStore.new()
	s2.load_file()
	check(s2.hints_done.is_empty(), "reset saved")
	main.free()


func _test_save_grown() -> void:
	var st: Dictionary = main.collect_state()
	var path := "user://test_tq_save.json"
	SaveGame.write(path, st, 1.0)
	var r: Dictionary = SaveGame.read(path)
	check(r.ok and st.has("camps") and st.has("shop") and int(st.growth.level) == 2, "the grown game saves its camps, shop and land")
	var nm: Node = await new_main()
	nm.apply_save(r.state)
	await frames(1)
	check(nm.towns.size() == 1 and nm.growth.level == 2 and nm.village.quests.index == main.village.quests.index, "load: one city, the land grown twice, same quest")
	var a: Array = main.towns[0].camps.camps.map(func(c): return c.origin)
	var b: Array = nm.towns[0].camps.camps.map(func(c): return c.origin)
	check(a == b and not a.is_empty(), "the camps are back in place (%d)" % a.size())
	check(nm.towns[0].camps.camps.all(func(c): return c.won or nm.towns[0].camps.guards(c).size() == 6), "with their guards")
	check(nm.towns[0].shop_unlocked == main.towns[0].shop_unlocked, "the shop unlocks are back")
	nm.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
