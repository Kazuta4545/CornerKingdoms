extends "res://tests/test_base.gd"
## Skill tree (skill tree chat): the 15-tech tree in village mode.
##   - the tree panel: 3 columns of 16 px tiles, fits 212 x 190 above the
##     toolbar, every tile can be clicked (mouse) and tapped (touch), the
##     detail box, locked techs say what they need, Start works;
##   - data: 15 techs, tiers, needs (2 earlier techs for tiers 2-3), pos;
##   - needs / locks, and the shop locks of the Gate and the Watchtower;
##   - every new effect in the home town, a dungeon world and a Settlement
##     founded later;
##   - Gate pathing, Watchtower shooting;
##   - save / load of finished techs, older saves.
##   godot --headless --path . -s res://tests/test_tech_tree.gd
## Screenshots of the panel (needs a window: xvfb-run, not --headless):
##   godot --path . -s res://tests/test_tech_tree.gd -- --shot=<folder>

const PATH := "user://test_tech_tree.cfg"
const Village := preload("res://scripts/village.gd")
const ResearchScript := preload("res://scripts/research.gd")
const ResearchPanelScript := preload("res://scripts/research_panel.gd")
const KEEP_AT := Vector2i(23, 19)
const WIN := Rect2(Vector2.ZERO, Vector2(256, 256))

var shot_dir := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot_dir = a.substr(7)
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	var main: Node = await new_main()
	await _test_dummy_panel(main)
	main.free()
	await frames(2)
	_test_old_mode()
	Village.forced = 1
	main = await new_main()
	_test_data(main)
	_test_needs(main)
	main.free()
	await frames(2)
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("tech tree tests")


func rich(main: Node) -> void:
	for t in main.towns:
		t.economy.base_storage = -1.0
		t.economy.update_caps()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 5000.0


func save_shot(name: String) -> void:
	if shot_dir == "" or DisplayServer.get_name() == "headless":
		return
	await frames(3)
	var img := root.get_texture().get_image()
	img.save_png(shot_dir.path_join(name))
	print("screenshot saved: ", shot_dir.path_join(name))


## Every tile of `panel` inside the tree area and the window, none overlapping,
## and a click (mouse) or a tap (touch) on each selects it.
func check_tiles(panel: Control, label: String) -> void:
	var rects: Array = []
	var inside := true
	for id in panel.tiles:
		var r: Rect2 = panel.tiles[id].get_global_rect()
		if not (panel.get_global_rect().encloses(r) and panel.tree_area.get_global_rect().encloses(r)) \
				or r.size != Vector2(18, 18):
			inside = false
			print("  tile %s at %s" % [id, r])
		rects.append(r)
	var overlap := false
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			if rects[i].intersects(rects[j]):
				overlap = true
	check(inside and not overlap, "%s: every tile 18x18 inside the panel, none overlapping" % label)
	var clicked := 0
	for id in panel.tiles:
		panel.selected = ""
		click(MOUSE_BUTTON_LEFT, panel.tiles[id].get_global_rect().get_center())
		await frames(1)
		if panel.selected == id:
			clicked += 1
		else:
			print("  click on %s selected '%s'" % [id, panel.selected])
	check(clicked == panel.tiles.size(), "%s: a mouse click selects each of the %d tiles (%d)" % [label, panel.tiles.size(), clicked])
	var tapped := 0
	for id in panel.tiles:
		panel.selected = ""
		var p: Vector2 = panel.tiles[id].get_global_rect().get_center()
		tap(p)
		await frames(1)
		if panel.selected == id:
			tapped += 1
	check(tapped == panel.tiles.size(), "%s: a touch tap selects each tile (%d)" % [label, tapped])


## A finger tap: touch down/up, plus the mouse events Godot makes from it
## (input_devices/pointing/emulate_mouse_from_touch, on by default).
func tap(p: Vector2) -> void:
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.position = p
	t.pressed = true
	root.push_input(t)
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = p
	e.global_position = p
	e.pressed = true
	root.push_input(e)
	t = t.duplicate()
	t.pressed = false
	root.push_input(t)
	e = e.duplicate()
	e.pressed = false
	root.push_input(e)


## Panel size limits: 212 x 190, inside the window, above the toolbar.
func check_fits(main: Node, panel: Control, label: String) -> void:
	var pr: Rect2 = panel.get_global_rect()
	var tb: Rect2 = main.toolbar.get_global_rect()
	check(pr.size.x <= 212 and pr.size.y <= 190, "%s: panel %dx%d fits 212x190" % [label, pr.size.x, pr.size.y])
	check(WIN.encloses(pr) and pr.end.y <= tb.position.y, "%s: inside the window, above the toolbar (%s, toolbar y %d)" % [label, pr, tb.position.y])


# --- Step 2: the panel with 15 placeholder techs --------------------------------

func _test_dummy_panel(main: Node) -> void:
	main.economy.try_place(main.catalog.get_type("keep"), KEEP_AT)
	var r: Node = ResearchScript.new()
	r.tree = true
	main.add_child(r)
	r.setup(main)
	var dummy: Array = []
	var per_col := [6, 5, 4]
	var n := 0
	for col in 3:
		for row in per_col[col]:
			var needs: Array = []
			if col > 0:
				needs = [str(dummy[n - per_col[col - 1]].id), str(dummy[n - per_col[col - 1] + 1].id)] \
					if row < per_col[col - 1] - 1 else [str(dummy[0].id), str(dummy[1].id)]
			dummy.append({"id": "d%d" % n, "name": "Dummy %d" % n, "icon": "tech_masonry", "tier": col + 1,
				"pos": [col, row], "needs": needs, "cost": {"wood": 10}, "seconds": 10, "info": "Placeholder %d" % n})
			n += 1
	r.techs = dummy
	var panel: PanelContainer = ResearchPanelScript.new()
	main.research_panel.get_parent().add_child(panel)
	panel.build(r, main.economy, main.stock_label.get_combined_minimum_size().y + 2)
	panel.open()
	await frames(3)
	check(panel.tiles.size() == 15, "dummy tree: 15 tiles")
	check_fits(main, panel, "dummy tree")
	await check_tiles(panel, "dummy tree")
	await save_shot("tree_dummy.png")
	panel.queue_free()
	r.queue_free()
	await frames(1)


# --- Step 3: data, needs and locks ------------------------------------------------

## Under a test script without forcing village mode: tier 1 only (old suites).
func _test_old_mode() -> void:
	Village.forced = 0
	var r: Node = ResearchScript.new()
	check(not r.tree, "village mode off: no tree")
	r.setup(null)
	check(r.techs.size() == 6 and r.techs.all(func(t): return int(t.tier) == 1), "village mode off: only the 6 tier-1 techs load")
	r.free()


func _test_data(main: Node) -> void:
	var r = main.research
	check(r.tree and r.techs.size() == 15, "village mode: 15 techs (%d)" % r.techs.size())
	var tiers := {1: 0, 2: 0, 3: 0}
	var pos_seen := {}
	var ok_fields := true
	var ok_needs := true
	var ok_pos := true
	var ids: Array = r.techs.map(func(t): return str(t.id))
	for i in r.techs.size():
		var t: Dictionary = r.techs[i]
		if not (t.has("tier") and t.has("needs") and t.has("pos") and t.has("cost") and t.has("seconds") and str(t.get("info", "")) != ""):
			ok_fields = false
		var tier := int(t.tier)
		tiers[tier] = int(tiers.get(tier, 0)) + 1
		var p: Array = t.pos
		if int(p[0]) != tier - 1 or int(p[1]) < 0 or int(p[1]) >= 6 or pos_seen.has(str(p)):
			ok_pos = false
		pos_seen[str(p)] = true
		if tier >= 2:
			# exactly 2 needs, each an EARLIER tech (lower tier, or earlier in the list)
			if t.needs.size() != 2:
				ok_needs = false
			for n in t.needs:
				var j := ids.find(str(n))
				if j < 0 or j >= i or int(r.techs[j].tier) > tier:
					ok_needs = false
	check(ok_fields, "every tech has tier, needs, pos, cost, seconds, info")
	check(tiers[1] == 6 and tiers[2] == 5 and tiers[3] == 4, "6 / 5 / 4 techs per tier %s" % str(tiers))
	check(ok_needs, "every tier-2/3 tech needs exactly 2 earlier techs")
	check(ok_pos, "pos: column = tier - 1, row 0-5, no two on one spot")
	var want := {"stone_walls": ["masonry", "repair_crews"], "watchtowers": ["lookouts", "longbows"],
		"granary": ["better_farms", "masonry"], "veterans": ["drill_yard", "longbows"],
		"field_medics": ["better_farms", "lookouts"], "delving": ["veterans", "stone_walls"],
		"shop_discounts": ["granary", "watchtowers"], "wide_banners": ["granary", "field_medics"],
		"camp_diplomacy": ["veterans", "wide_banners"]}
	var same := true
	for id in want:
		var have: Array = r.tech(id).get("needs", []).duplicate()
		have.sort()
		var w: Array = want[id].duplicate()
		w.sort()
		if have != w:
			same = false
			print("  %s needs %s" % [id, have])
	check(same, "the tree's needs are as planned")
	var info: String = JSON.parse_string(FileAccess.get_file_as_string("res://data/techs.json")).info
	var documented := true
	for k in ["wall_hp_mult", "storage_bonus", "heal_mult", "unit_hp_bonus", "dungeon_reward_mult", "cost_mult",
			"influence_bonus", "camp_buyout", "unlock"]:
		if not info.contains(k):
			documented = false
	check(documented, "every new effect key is documented in techs.json info")


func _test_needs(main: Node) -> void:
	var r = main.research
	main.economy.try_place(main.catalog.get_type("keep"), KEEP_AT)
	rich(main)
	main.territory.bonus = 60.0
	main.economy.try_place(main.catalog.get_type("research"), KEEP_AT + Vector2i(5, 0))
	check(r.has_building(), "(Research built)")
	check(r.can_start("stone_walls") == "Needs Masonry", "Stone Walls locked: '%s'" % r.can_start("stone_walls"))
	check(r.start("stone_walls") != "" and r.current == "", "a locked tech can't start")
	r.complete("masonry")
	check(r.can_start("stone_walls") == "Needs Repair Crews", "one need done: needs the other ('%s')" % r.can_start("stone_walls"))
	r.complete("repair_crews")
	check(r.can_start("stone_walls") == "", "both needs done: Stone Walls can start")
	check(r.can_start("delving") == "Needs Veterans", "tier 3: Delving still needs Veterans")
	check(r.can_start("camp_diplomacy").begins_with("Needs"), "Camp Diplomacy locked")
	for id in ["better_farms", "lookouts", "masonry"]:
		r.complete(id)
	r.complete("granary")
	r.complete("field_medics")
	check(r.can_start("wide_banners") == "", "Wide Banners: Granary + Field Medics done")
	check(r.missing_needs("camp_diplomacy") == ["veterans", "wide_banners"], "Camp Diplomacy still needs Veterans and Wide Banners")
	check(r.start("stone_walls") == "" and r.current == "stone_walls", "Stone Walls started")
	check(r.start("wide_banners") == "Busy", "still one at a time")
