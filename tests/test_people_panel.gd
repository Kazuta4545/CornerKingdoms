extends "res://tests/test_base.gd"
## People panel + HUD button (village mode): the villager pool on screen.
##   godot --headless --path . -s res://tests/test_people_panel.gd
## Fits the 256 px window above the toolbar, + / - per job (click, hold),
## disabled states, idle count, Esc / x / V / People button, the map ignores
## clicks on it, and nothing exists without village mode.

const PATH := "user://test_people_panel.cfg"
const Village := preload("res://scripts/village.gd")

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	await _test_off()
	Village.forced = 1
	main = await new_main()
	await _test_pool_and_button()
	await _test_panel_fit()
	await _test_plus_minus()
	await _test_hold()
	await _test_close_and_exclusive()
	await _test_map_ignores_panel()
	await _test_hint()
	main.free()
	await _test_builder_control()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("people panel tests")


func place(type: String, at: Vector2i) -> int:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	if why != "":
		print("  place %s at %s: %s" % [type, at, why])
	return main.model.building_at(at)


## ALIVE stage 2: the builder count lives on the status row (no new row: the
## panel keeps its 190 px), with - / + of the job rows' size.
func _test_builder_control() -> void:
	var CS := preload("res://scripts/construction.gd")
	CS.forced = 1
	main = await new_main()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 5000.0
	place("keep", Vector2i(22, 38))
	var panel = main.village.people_panel
	var c = main.town.construction
	key(KEY_V)
	await frames(2)
	check(panel.is_open(), "(construction on) V opens the People panel")
	check(panel.builders_label != null and panel.builders_minus != null and panel.builders_plus != null,
		"the panel has a builder count with - and +")
	var win := Rect2(Vector2.ZERO, Vector2(256, 256))
	var pr: Rect2 = panel.get_global_rect()
	check(pr.size.y <= 190.0, "still at most 190 px tall (%d)" % int(pr.size.y))
	check(win.encloses(pr) and pr.end.y <= main.toolbar.get_global_rect().position.y, "still above the toolbar %s" % str(pr))
	check(not panel.rows.has(Jobs.BUILDER), "still no builder row")
	for b in [panel.builders_minus, panel.builders_plus]:
		var r: Rect2 = b.get_global_rect()
		check(win.encloses(r) and r.size.x >= 12 and r.size.y >= 10, "a builder button inside the window, at least 12 x 10 (%s)" % str(r))
	check(panel.builders_label.get_global_rect().position.y < panel.rows["farmer"].row.get_global_rect().position.y,
		"the count sits above the job rows (on the status row)")
	check(panel.builders_label.text == "Builders 1", "it says 'Builders 1' (%s)" % panel.builders_label.text)
	click_control(panel.builders_plus)
	await frames(2)
	check(c.wanted == 2 and panel.builders_label.text == "Builders 2", "+ asks for 2 builders (%d, %s)" % [c.wanted, panel.builders_label.text])
	click_control(panel.builders_minus)
	click_control(panel.builders_minus)
	await frames(2)
	check(c.wanted == 0 and panel.builders_label.text == "Builders 0", "- twice: 0 (%d)" % c.wanted)
	check(panel.builders_minus.disabled, "- is disabled at 0")
	main.town.set_builders_wanted(c.builders_max())
	panel.refresh()
	check(panel.builders_plus.disabled, "+ is disabled at the most (%d)" % c.builders_max())
	main.town.set_builders_wanted(1)
	panel.refresh()
	panel.builders_plus.mouse_entered.emit()
	await frames(1)
	check(panel.info.text.to_lower().contains("builder"), "hovering it explains the count: '%s'" % panel.info.text)
	main.free()
	CS.forced = -1


func _test_off() -> void:
	Village.forced = 0
	var m: Node = await new_main()
	check(m.economy.jobs == null and m.village == null, "village mode off: no job pool, no village node")
	check(m.hud.people_button == null, "village mode off: no People button")
	key(KEY_V)
	await frames(1)
	check(not m.menu.is_open(), "V does nothing without village mode")
	m.free()
	Village.forced = -1


func _test_pool_and_button() -> void:
	check(main.economy.jobs != null, "village mode on: the city has a job pool")
	check(main.village.people_panel != null and not main.village.people_panel.is_open(), "People panel exists, closed")
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 5000.0
	check(main.economy.jobs.pool == 0, "no villagers before the Keep")
	place("keep", Vector2i(22, 38))
	place("house", Vector2i(19, 37))
	await frames(2)
	var j: Jobs = main.economy.jobs
	check(j.pool == j.start_villagers and j.idle() == j.pool, "Keep: %d idle villagers" % j.pool)
	var b: Button = main.hud.people_button
	var win := Rect2(Vector2.ZERO, Vector2(256, 256))
	check(b != null and b.is_visible_in_tree() and win.encloses(b.get_global_rect()), "People button inside the window %s" % str(b.get_global_rect()))
	check(b.get_global_rect().end.y <= main.toolbar.get_global_rect().position.y, "People button above the toolbar")
	check(main.hud.get_global_rect().end.y <= main.toolbar.get_global_rect().position.y, "the whole HUD column still ends above the toolbar")
	# Playtest 2026-12-19: the desktop button read "Peopl" (clip_text cut the word).
	var font: Font = b.get_theme_font("font")
	var need: float = font.get_string_size("People", HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
	var sb: StyleBox = b.get_theme_stylebox("normal")
	var room: float = b.size.x - sb.get_margin(SIDE_LEFT) - sb.get_margin(SIDE_RIGHT) \
		- (float(b.icon.get_width()) + b.get_theme_constant("h_separation") if b.icon else 0.0)
	check(need <= room, "the word 'People' fits the button (needs %.1f px, room %.1f px)" % [need, room])
	place("farm", Vector2i(26, 35))
	place("quarry", Vector2i(18, 41))
	await frames(3)
	check(b.text == "%d idle" % j.idle(), "button shows the idle count: '%s'" % b.text)


func _test_panel_fit() -> void:
	var panel = main.village.people_panel
	key(KEY_V)
	await frames(2)
	check(panel.is_open(), "V opens the People panel")
	var win := Rect2(Vector2.ZERO, Vector2(256, 256))
	var pr: Rect2 = panel.get_global_rect()
	check(win.encloses(pr) and pr.end.y <= main.toolbar.get_global_rect().position.y, "panel fits 256 px above the toolbar %s" % str(pr))
	check(pr.size.y <= 190.0, "panel at most 190 px tall (%d)" % int(pr.size.y))
	check(pr.size.x <= 212.0 and pr.position.x >= 0.0, "panel 212 px wide, centred")
	# A row per job (Dusk B-uiclear: the Idle count lives on the status line, no
	# Idle row of its own). The builder (stage C2) has none on purpose: the town
	# fills the job itself (no player to press + or -) and the status line counts it.
	var job_rows: int = main.economy.jobs.ids().size() - (1 if main.economy.jobs.ids().has(Jobs.BUILDER) else 0)
	check(panel.rows.size() == job_rows and not panel.rows.has("idle"), "a row per job, no Idle row (the status line says Idle)")
	check(not panel.rows.has(Jobs.BUILDER), "no builder row")
	var all_in := true
	for g in panel.rows:
		var r: Dictionary = panel.rows[g]
		if not win.encloses(r.row.get_global_rect()):
			all_in = false
		if r.plus and not (win.encloses(r.plus.get_global_rect()) and r.plus.get_global_rect().size.x >= 12 and r.plus.get_global_rect().size.y >= 10):
			all_in = false
	check(all_in, "every row and button inside the window, buttons at least 12 x 10 px")
	check(panel.status.text.begins_with("Pop ") and panel.status.text.find("Idle") > 0, "status line: %s" % panel.status.text)
	check(panel.rows["farmer"].name.text == "Farmer  0/1", "Farmer 0/1: %s" % panel.rows["farmer"].name.text)
	check(panel.rows["miner"].name.text == "Miner  0/2", "Miner 0/2: %s" % panel.rows["miner"].name.text)
	check(panel.rows["trader"].makes.text.begins_with("no slots"), "Trader: no slots, tells you what to build (%s)" % panel.rows["trader"].makes.text)


func _test_plus_minus() -> void:
	var panel = main.village.people_panel
	var j: Jobs = main.economy.jobs
	var farmer: Dictionary = panel.rows["farmer"]
	check(not farmer.plus.disabled and farmer.minus.disabled, "Farmer: + enabled, - disabled at 0")
	check(panel.rows["trader"].plus.disabled, "Trader: + disabled (no slot)")
	check(is_equal_approx(main.economy.production_rates().food, 0.0), "no farmer: the Farm makes nothing")
	click_control(farmer.plus)
	await frames(2)
	check(j.count("farmer") == 1 and j.idle() == j.pool - 1, "click + : one farmer, one fewer idle")
	check(main.economy.production_rates().food > 0.0, "the Farm now makes Food")
	check(farmer.plus.disabled and not farmer.minus.disabled, "Farmer: + disabled (slot full), - enabled")
	check(panel.status.text.find("Idle %d" % j.idle()) >= 0, "the status line's Idle count follows (%s)" % panel.status.text)
	check(farmer.makes.text.find("F/s") > 0, "Farmer row shows what it makes: %s" % farmer.makes.text)
	motion(farmer.plus.get_global_rect().get_center())
	await frames(2)
	check(panel.info.text.find("slot") >= 0, "hovering + on a full job explains why: %s" % panel.info.text)
	click_control(farmer.minus)
	await frames(2)
	check(j.count("farmer") == 0 and is_equal_approx(main.economy.production_rates().food, 0.0), "click - : back to idle, Food stops")
	# Clicking a disabled button does nothing.
	var idle_before := j.idle()
	click_control(farmer.minus)
	click_control(panel.rows["trader"].plus)
	await frames(1)
	check(j.idle() == idle_before, "clicking a disabled button changes nothing")
	# No idle villager left: + is disabled everywhere.
	j.pool = 1
	click_control(farmer.plus)
	await frames(2)
	check(j.idle() == 0 and panel.rows["miner"].plus.disabled, "nobody idle: every + disabled")
	j.pool = 6
	j.set_count("farmer", 0)
	await frames(2)


func _test_hold() -> void:
	var panel = main.village.people_panel
	var j: Jobs = main.economy.jobs
	var plus: Button = panel.rows["miner"].plus
	var c := plus.get_global_rect().get_center()
	motion(c)
	button(MOUSE_BUTTON_LEFT, c, true)
	await frames(2)
	check(j.count("miner") == 1, "press: one miner at once")
	await create_timer(1.2).timeout
	check(j.count("miner") == 2, "holding repeats up to the slots (%d)" % j.count("miner"))
	button(MOUSE_BUTTON_LEFT, c, false)
	await frames(1)
	check(panel._hold.is_empty(), "release stops the repeat")
	var m: Button = panel.rows["miner"].minus
	var c2 := m.get_global_rect().get_center()
	motion(c2)
	button(MOUSE_BUTTON_LEFT, c2, true)
	await create_timer(1.2).timeout
	button(MOUSE_BUTTON_LEFT, c2, false)
	check(j.count("miner") == 0, "holding - empties the job")


func _test_close_and_exclusive() -> void:
	var panel = main.village.people_panel
	key(KEY_ESCAPE)
	await frames(1)
	check(not panel.is_open() and not main.menu.is_open(), "Esc closes the panel, not the menu")
	click_control(main.hud.people_button)
	await frames(2)
	check(panel.is_open(), "the People button opens it")
	click_control(panel.close_button)
	await frames(1)
	check(not panel.is_open(), "x closes it")
	key(KEY_V)
	await frames(1)
	key(KEY_V)
	await frames(1)
	check(not panel.is_open(), "V toggles")
	# One panel at a time with the research panel.
	check(place("research", Vector2i(26, 39)) != 0, "Research built")
	await frames(2)
	main.research_panel.close()
	key(KEY_V)
	await frames(1)
	check(panel.is_open(), "V opens People again")
	main._on_building_clicked(main.model.building_at(Vector2i(27, 40)))   # (the panel covers the building on screen)
	await frames(2)
	check(not panel.is_open() and main.research_panel.is_open(), "opening Research closes People")
	key(KEY_V)
	await frames(1)
	check(panel.is_open() and not main.research_panel.is_open(), "opening People closes Research")
	check(not main.village.quest_panel.visible, "the quest panel hides under the People panel")
	panel.close()


func _test_map_ignores_panel() -> void:
	var panel = main.village.people_panel
	panel.open()
	await frames(2)
	main.toolbar.select_id("house")
	await frames(1)
	var before: int = main.model.get_all_buildings().size()
	var c: Vector2 = panel.rows["farmer"].row.get_global_rect().get_center()
	click(MOUSE_BUTTON_LEFT, c)
	await frames(2)
	check(main.model.get_all_buildings().size() == before, "a click on the panel does not place a building under it")
	main.toolbar.deselect()
	panel.close()


func _test_hint() -> void:
	var j: Jobs = main.economy.jobs
	j.pool = 4
	j.set_count("farmer", 0)
	check(main.village.tutorial.cond("idle_slots"), "hint condition: idle villagers and a free slot")
	var found := false
	for h in main.village.tutorial.hints:
		if str(h.id) == "people":
			found = true
			check(Tutorial_words(str(h.text)) <= 10, "hint text is 10 words or fewer")
	check(found, "a 'people' hint exists")
	j.fill_all()
	check(not main.village.tutorial.cond("idle_slots") or j.idle() > 0, "no hint once everybody works")


func Tutorial_words(t: String) -> int:
	return t.split(" ", false).size()
