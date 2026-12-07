extends "res://tests/test_base.gd"
## Research: the building (one per town, its toolbar button still fits),
## the panel (fits 256 px, opens/closes), costs, one at a time, needs, the
## timer, pause, building destroyed mid-research, every one of the 6 effects
## and save/load mid-research. With nothing researched nothing changes.
##   godot --headless --path . -s res://tests/test_research.gd

const PATH := "user://test_research.cfg"

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	main = await new_main()
	_test_data()
	_test_untouched()
	main.territory.bonus = 60.0
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.add(r, 5000)
	main.economy.base_population = 200
	await _test_toolbar_and_panel()
	await _test_rules_and_timer()
	await _test_destroyed()
	await _test_effects()
	await _test_save()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("research tests")


func place(type: String, at: Vector2i) -> int:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	if why != "":
		print("  place %s at %s: %s" % [type, at, why])
	return main.model.building_at(at)


func _test_data() -> void:
	var r = main.research
	var ids: Array = r.techs.map(func(t): return t.id)
	check(ids.slice(0, 6) == ["masonry", "repair_crews", "lookouts", "better_farms", "drill_yard", "longbows"], "6 tier-1 techs come first %s" % str(ids))
	check(r.tech("repair_crews").needs == ["masonry"] and r.tech("longbows").needs == ["drill_yard"],
		"Repair Crews needs Masonry, Longbows needs Drill Yard")
	var ok := true
	for t in r.techs:
		if t.cost.is_empty() or int(t.seconds) <= 0 or str(t.info) == "" or not ResourceLoader.exists("res://assets/sprites/icons/%s.png" % t.icon):
			ok = false
	check(ok, "every tech has a cost, a time, an info line and an icon")
	var b: Dictionary = main.catalog.get_type("research")
	check(b.size == Vector2i(2, 2) and b.cost == {"wood": 40, "stone": 20} and int(b.hp) == 50 and b.get("unique", false),
		"Research building: 2x2, 40W 20S, 50 HP, one per town")
	check(main.catalog.types.find(b) >= 9, "Research has no number key (1-9 are taken)")
	check(ResourceLoader.exists("res://assets/sprites/buildings/research.png")
		and ResourceLoader.exists("res://assets/sprites/icons/research.png"), "Research building art + toolbar icon")


func _test_untouched() -> void:
	check(main.building_hp.hp_mult == 1.0 and main.building_hp.regen_mult == 1.0 and main.economy.rate_mult.is_empty()
		and main.barracks.speed == 1.0 and not main.raids.lookouts and main.army.range_bonus.is_empty(),
		"nothing researched: every multiplier is exactly the old number")


func _test_toolbar_and_panel() -> void:
	var tb = main.toolbar
	check(not tb.compact, "before the Keep: normal toolbar")
	place("keep", Vector2i(22, 18))
	await frames(2)
	var win := Rect2(Vector2.ZERO, Vector2(256, 256))
	check(tb.shown_indices().size() == 16 and not tb.compact and tb.page_count() == 2, "16 buttons (Archery Range, Wall, Stone Wall, Gate, Watchtower added): paged toolbar, no compact mode")
	var all_in := true
	for i in tb.shown_indices():
		if tb.page_of(i) == tb.page and not (tb._buttons[i].is_visible_in_tree() and win.encloses(tb._buttons[i].get_global_rect())):
			all_in = false
	check(all_in and win.encloses(tb.demolish_button.get_global_rect()), "every button of this page visible inside the window")
	var rid := place("research", Vector2i(26, 18))
	check(rid != 0 and main.building_hp.max_of(rid) == 50, "Research built, 50 HP")
	check(main.economy.check_place(main.catalog.get_type("research"), Vector2i(18, 22)) == "Only one Research", "only one Research")
	var panel = main.research_panel
	check(not panel.is_open(), "panel closed at first")
	click(MOUSE_BUTTON_LEFT, tile(27, 19))
	await frames(2)
	check(panel.is_open(), "clicking the Research building opens the panel")
	var pr: Rect2 = panel.get_global_rect()
	check(win.encloses(pr) and pr.end.y <= tb.get_global_rect().position.y, "panel fits 256 px above the toolbar %s" % str(pr))
	check(panel.rows.size() == 14, "a row per tech (tier tabs show 6 + 5 + 3)")
	var r0: Dictionary = panel.rows["masonry"]
	check(r0.start.visible and not r0.start.disabled, "Masonry: Start button")
	check(panel.rows["repair_crews"].state.text == "Locked", "Repair Crews: Locked (needs Masonry)")
	check(panel.rows["masonry"].cost.text == "30W 30S  45s", "cost + time shown: %s" % panel.rows["masonry"].cost.text)
	key(KEY_ESCAPE)
	await frames(1)
	check(not panel.is_open() and not main.menu.is_open(), "Esc closes the panel (not the menu)")
	panel.open()
	click_control(panel.close_button)
	await frames(1)
	check(not panel.is_open(), "x closes the panel")


func _test_rules_and_timer() -> void:
	var r = main.research
	var panel = main.research_panel
	panel.open()
	var stock: Dictionary = main.economy.resources.stock.duplicate()
	var start: Button = panel.rows["masonry"].start
	var start_rect := start.get_global_rect()
	var start_point := start_rect.get_center()
	check(start.is_visible_in_tree() and start_rect.size.x > 0 and start_rect.size.y > 0
		and start_rect.has_point(start_point), "Start has a visible, hittable GUI rectangle %s" % str(start_rect))
	motion(start_point)
	button(MOUSE_BUTTON_LEFT, start_point, true)
	await frames(1)
	button(MOUSE_BUTTON_LEFT, start_point, false)
	await frames(2)
	check(r.current == "masonry" and r.left > 44.5 and r.left <= 45.0, "Start: Masonry under way, 45 s (%.2f left)" % r.left)
	check(is_equal_approx(main.economy.resources.stock.wood, stock.wood - 30) and is_equal_approx(main.economy.resources.stock.stone, stock.stone - 30),
		"cost paid up front (30W 30S)")
	check(r.start("lookouts") == "Busy", "one at a time")
	await frames(1)
	check(panel.rows["masonry"].bar.visible and panel.status.text.begins_with("Studying Masonry"), "progress bar + status line")
	r.set_process(false)
	r.tick(44.0)
	check(not r.is_done("masonry") and absf(r.progress() - 44.0 / 45.0) < 0.001, "44 s in: not done yet")
	# Pause stops the clock.
	r.set_process(true)
	var before: float = r.left
	paused = true
	await create_timer(0.4, true).timeout
	check(r.left == before, "paused: research time frozen")
	paused = false
	r.set_process(false)
	r.tick(1.1)
	check(r.is_done("masonry") and r.current == "", "45 s: Masonry done")
	await frames(2)
	check(panel.rows["masonry"].state.text == "Done", "row says Done ('%s', open %s)" % [panel.rows["masonry"].state.text, panel.is_open()])
	check(r.can_start("masonry") == "Done", "can't research it twice")
	var poor := {"wood": 0.0}
	main.economy.resources.stock.gold = 0.0
	check(r.can_start("repair_crews").begins_with("Need"), "not enough Gold: '%s'" % r.can_start("repair_crews"))
	panel.refresh()
	var unaffordable: Button = panel.rows["repair_crews"].start
	check(unaffordable.visible and unaffordable.disabled, "unaffordable Start is visible and disabled")
	motion(unaffordable.get_global_rect().get_center())
	await frames(1)
	check(panel.info.text.contains("Need 10G"),
		"hover explains why the unaffordable tech is disabled: '%s'" % panel.info.text)
	main.economy.resources.add("gold", 500)
	check(poor.size() == 1, "(setup)")
	panel.close()


func _test_destroyed() -> void:
	var r = main.research
	check(r.start("lookouts") == "", "start Lookouts")
	r.tick(10.0)
	var rid: int = main.model.building_at(Vector2i(26, 18))
	main.building_hp.damage(rid, 999)
	check(not r.has_building() and r.current == "lookouts", "Research destroyed: Lookouts still the current tech")
	var left: float = r.left
	r.tick(30.0)
	check(r.left == left and r.is_stalled(), "no Research building: paused, progress kept (%.0f s left)" % r.left)
	main.research_panel.refresh()
	check(main.research_panel.status.text == "Lookouts paused: no Research building", "panel says paused")
	place("research", Vector2i(26, 18))
	r.tick(20.5)
	check(r.is_done("lookouts"), "rebuilt: it carries on and finishes")


func _test_effects() -> void:
	var r = main.research
	var bh = main.building_hp
	# Masonry (done above): existing and new buildings.
	var house := place("house", Vector2i(18, 14))
	check(bh.max_of(house) == 50, "Masonry: a new House has 50 HP")
	check(bh.max_of(main.territory.keep_id()) == 188, "Masonry: the Keep went 150 -> 188")
	# Repair Crews.
	r.complete("repair_crews")
	check(bh.regen_interval() == 1.0, "Repair Crews: +1 HP every 1 s instead of 2")
	bh.damage(house, 10)
	for i in 95:
		bh.tick(0.1)
	check(bh.hp_of(house) == 41, "Repair Crews: 1.5 s of regen after the 8 s wait = +1 (%d)" % bh.hp_of(house))
	# Lookouts (done above).
	check(main.raids.lookouts, "Lookouts: early raid warning on")
	# Better Farms.
	var farm := place("farm", Vector2i(30, 14))
	var before: float = main.economy.production_rates().food
	r.complete("better_farms")
	var after: float = main.economy.production_rates().food
	check(farm != 0 and is_equal_approx(after, before * 1.2), "Better Farms: food %.2f -> %.2f /s" % [before, after])
	# Drill Yard.
	var bar := place("barracks", Vector2i(16, 24))
	r.complete("drill_yard")
	main.barracks.enqueue(bar, "melee")
	main.barracks.tick(3.1)
	check(main.barracks.queue_of(bar).size() == 1, "Drill Yard: not trained after 3.1 s")
	main.barracks.tick(0.2)
	check(main.barracks.queue_of(bar).is_empty(), "Drill Yard: a 4 s soldier trains in 3.2 s")
	# Longbows: town archers and dungeon archers.
	var w: Node2D = main.dungeons.world("hollow")
	var archer: Dictionary = main.army.spawn("ranged", Vector2i(30, 30))
	var foe: Dictionary = main.army.spawn("burrowling", Vector2i(36, 30))
	var before_r: float = main.army.attack_range(archer, foe)
	r.complete("longbows")
	check(is_equal_approx(before_r, 4.5 * 16) and is_equal_approx(main.army.attack_range(archer, foe), 5.5 * 16),
		"Longbows: archer range 4.5 -> 5.5 tiles")
	check(w.army.range_bonus.get("ranged", 0.0) == 1.0, "Longbows: archers in an existing dungeon too")
	var w2: Node2D = main.dungeons.world("den")
	check(w2.army.range_bonus.get("ranged", 0.0) == 1.0, "Longbows: and in a dungeon opened later")
	var melee: Dictionary = main.army.spawn("melee", Vector2i(30, 32))
	check(is_equal_approx(main.army.attack_range(melee, foe), 1.5 * 16), "Longbows: Shieldmen unchanged")
	main.army.kill(foe)


func _test_save() -> void:
	var r = main.research
	var s: Dictionary = {"done": ["masonry", "drill_yard"], "current": "longbows", "left": 12.5}
	var m2: Node = await new_main()
	m2.research.load_state(JSON.to_native(JSON.from_native(s)))
	check(m2.research.current == "longbows" and is_equal_approx(m2.research.left, 12.5), "load: research in progress comes back")
	check(m2.research.is_done("masonry") and m2.building_hp.hp_mult == 1.25 and m2.barracks.speed == 1.25,
		"load: finished techs' effects are back")
	check(m2.army.range_bonus.is_empty(), "load: Longbows not done yet, so no range bonus")
	var round_trip: Dictionary = r.save_state()
	check(round_trip.done.size() == 6 and round_trip.current == "", "save: all 6 done, nothing running")
	m2.queue_free()
	await frames(2)
