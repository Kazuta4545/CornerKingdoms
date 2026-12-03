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
	main = await new_main()
	await _test_effects(main)
	main.free()
	await frames(2)
	main = await new_main()
	await _test_gate_and_tower(main)
	main.free()
	await frames(2)
	main = await new_main()
	await _test_real_panel(main)
	main.free()
	await frames(2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path_for(SaveGame.MANUAL)))
	main = await new_main()
	await _test_save(main)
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


# --- Step 4: every effect in the town, a dungeon world and a later Settlement -------

## First free spot for `type` in city `t` (nearest `near`), placed and paid. Returns the id (0 = none).
func build_in(t: RefCounted, type: String, near: Vector2i) -> int:
	var bt: Dictionary = t.catalog.get_type(type)
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in t.model.height:
		for x in t.model.width:
			var o := Vector2i(x, y)
			if t.economy.check_place(bt, o) == "":
				var d := Vector2(o).distance_to(Vector2(near))
				if d < best_d:
					best_d = d
					best = o
	if best.x < 0:
		print("  no spot for %s" % type)
		return 0
	var why: String = t.economy.try_place(bt, best)
	if why != "":
		print("  %s: %s" % [type, why])
		return 0
	return t.model.building_at(best)


## Soldier `kind` hurt by 3 and out of combat: HP after `secs` of regen.
func regen_after(army: Node, kind: String, secs: float) -> int:
	var u: Dictionary = army.spawn(kind, Vector2i(2, 2))
	u.hp = u.max_hp - 3
	u.last_combat = army.time - 99.0
	army._regen(u, secs)
	var hp: int = u.hp - (u.max_hp - 3)
	army.kill(u)
	return hp


func _test_effects(main: Node) -> void:
	var r = main.research
	var home: RefCounted = main.towns[0]
	main.economy.try_place(main.catalog.get_type("keep"), KEEP_AT)
	rich(main)
	home.territory.bonus = 60.0
	build_in(home, "research", KEEP_AT)
	var w1: Node2D = main.dungeons.world("hollow")   # a dungeon world made BEFORE the techs
	# Nothing researched: the old numbers everywhere.
	check(home.economy.cost_mult == 1.0 and home.economy.storage_bonus.is_empty() and home.territory.influence_bonus == 0.0
		and home.army.unit_hp_bonus.is_empty() and home.army.heal_mult == 1.0 and home.camps.buyout.is_empty()
		and w1.reward_mult == 1.0 and home.building_hp.type_mult.is_empty(), "nothing researched: every new effect is off")
	var gate: Dictionary = main.catalog.get_type("gate")
	var tower: Dictionary = main.catalog.get_type("watchtower")
	check(not gate.is_empty() and not tower.is_empty() and main.catalog.types.find(gate) < 0,
		"Gate + Watchtower exist (tech_buildings list, not in catalog.types)")
	check(home.economy.check_place(gate, KEEP_AT + Vector2i(-4, 0)) == "Research Stone Walls"
		and home.economy.check_place(tower, KEEP_AT + Vector2i(-4, 0)) == "Research Watchtowers", "locked: economy refuses them")
	var tb = main.toolbar
	var gi: int = tb.type_ids().find("gate")
	var ti: int = tb.type_ids().find("watchtower")
	check(gi >= 0 and ti >= 0 and tb.is_locked(gi) and tb.lock_reason("gate") == "Research Stone Walls"
		and tb.lock_reason("watchtower") == "Research Watchtowers", "shop buttons locked: 'Research Stone Walls' / 'Research Watchtowers'")
	# Masonry + Repair Crews first (Stone Walls needs them); Masonry also x1.25.
	for id in ["masonry", "repair_crews", "lookouts", "better_farms", "drill_yard", "longbows"]:
		r.complete(id)
	var wall_a := build_in(home, "wall", KEEP_AT + Vector2i(-3, -3))
	check(home.building_hp.max_of(wall_a) == 44, "Masonry alone: Wall 35 -> 44 HP (%d)" % home.building_hp.max_of(wall_a))
	var melee_before: Dictionary = home.army.spawn("melee", Vector2i(3, 3))

	# --- Stone Walls
	r.complete("stone_walls")
	check(home.building_hp.max_of(wall_a) == 88, "Stone Walls: a standing Wall 44 -> 88 HP (%d)" % home.building_hp.max_of(wall_a))
	var wall_b := build_in(home, "wall", KEEP_AT + Vector2i(-3, -4))
	check(home.building_hp.max_of(wall_b) == 88, "Stone Walls: a new Wall has 88 HP")
	var house := build_in(home, "house", KEEP_AT + Vector2i(4, 4))
	check(home.building_hp.max_of(house) == 50, "Stone Walls: a House is unchanged (50 with Masonry)")
	check(home.economy.check_place(gate, KEEP_AT + Vector2i(-6, 0)) != "Research Stone Walls" and not tb.is_locked(gi)
		and tb.is_locked(ti), "Stone Walls: the Gate unlocks (shop + economy), the Watchtower stays locked")
	# --- Granary: +50 Food storage per Storehouse (real caps for this check)
	home.economy.base_storage = 100.0
	home.economy.update_caps()
	var caps_before: Dictionary = main.economy.resources.caps.duplicate()
	build_in(home, "storehouse", KEEP_AT + Vector2i(5, -3))
	build_in(home, "storehouse", KEEP_AT + Vector2i(6, -3))
	var n_store: int = home.economy.storage_buildings()
	r.complete("granary")
	var caps: Dictionary = main.economy.resources.caps
	check(n_store == 2 and caps.food == caps.wood + 100.0 and caps.wood == 200.0,
		"Granary: 2 Storehouses -> Food cap %d, Wood cap %d (before %s)" % [caps.get("food", -1), caps.get("wood", -1), str(caps_before)])
	# --- Field Medics: soldier regen x2 (town + dungeon)
	var every: float = home.army.regen_every
	check(regen_after(home.army, "melee", every * 0.6) == 0, "before Field Medics: 0.6 x regen_every heals nothing")
	r.complete("field_medics")
	check(regen_after(home.army, "melee", every * 0.6) == 1 and regen_after(w1.army, "ranged", every * 0.6) == 1,
		"Field Medics: soldiers heal twice as fast (town + dungeon)")
	var foe: Dictionary = home.army.spawn("burrowling", Vector2i(40, 3))
	foe.hp = foe.max_hp - 3
	foe.last_combat = home.army.time - 99.0
	home.army._regen(foe, every * 0.6)
	check(foe.hp == foe.max_hp - 3, "Field Medics: enemies don't heal faster")
	home.army.kill(foe)
	# --- Watchtowers
	r.complete("watchtowers")
	check(not tb.is_locked(ti) and home.economy.check_place(tower, KEEP_AT + Vector2i(-6, 2)) != "Research Watchtowers",
		"Watchtowers: the Watchtower unlocks")
	# --- Veterans: newly trained soldiers +2 max HP (town + dungeon)
	var base_hp := int(home.army.defs.melee.hp)
	r.complete("veterans")
	var m: Dictionary = home.army.spawn("melee", Vector2i(3, 4))
	var a: Dictionary = w1.army.spawn("ranged", Vector2i(3, 3))
	check(m.max_hp == base_hp + 2 and m.hp == m.max_hp and a.max_hp == int(home.army.defs.ranged.hp) + 2,
		"Veterans: new soldiers +2 max HP (town %d, dungeon %d)" % [m.max_hp, a.max_hp])
	check(melee_before.max_hp == base_hp, "Veterans: soldiers trained before keep their HP")
	var bar := build_in(home, "barracks", KEEP_AT + Vector2i(0, 5))
	main.barracks.enqueue(bar, "melee")
	var got: Array = []
	main.barracks.trained.connect(func(_id, units): got.append_array(units), CONNECT_ONE_SHOT)
	main.barracks.tick(30.0)
	check(got.size() > 0 and got.all(func(u): return u.max_hp == base_hp + 2), "Veterans: a party from the Barracks has +2 HP")
	var e1: Dictionary = home.army.spawn("burrowling", Vector2i(40, 4))
	check(e1.max_hp == home.army.scaled(int(home.army.defs.burrowling.hp), home.army.enemy_scale), "Veterans: enemies unchanged")
	home.army.kill(e1)
	# --- Delving: dungeon rewards +25%
	var plain: Dictionary = w1.reward_for()
	r.complete("delving")
	var more: Dictionary = w1.reward_for()
	var ok := not plain.is_empty()
	for k in plain:
		if int(more[k]) != roundi(float(plain[k]) * 1.25):
			ok = false
	check(ok, "Delving: dungeon reward %s -> %s" % [str(plain), str(more)])
	var w2: Node2D = main.dungeons.world("den")   # made AFTER the techs
	check(w2.reward_mult == 1.25 and w2.army.unit_hp_bonus.get("melee", 0) == 2 and w2.army.heal_mult == 2.0,
		"a dungeon opened later gets Delving, Veterans and Field Medics")
	# --- Wide Banners: +1 influence for every building with influence
	home.territory.bonus = 0.0
	var src_before: Array = home.territory.sources()
	var cells_before: int = home.territory.cells().size()
	r.complete("wide_banners")
	var src_after: Array = home.territory.sources()
	var plus_one := src_before.size() == src_after.size() and src_before.size() > 3
	for i in src_before.size():
		if not is_equal_approx(float(src_after[i][1]), float(src_before[i][1]) + 1.0):
			plus_one = false
	check(plus_one and home.territory.cells().size() > cells_before,
		"Wide Banners: every influence source +1 tile (%d sources, %d -> %d tiles)" % [src_after.size(), cells_before, home.territory.cells().size()])
	home.territory.bonus = 60.0
	# --- Shop Discounts: buildings cost 15% less
	var house_t: Dictionary = main.catalog.get_type("house")
	var before_w: float = main.economy.resources.stock.wood
	r.complete("shop_discounts")
	check(home.economy.cost_of(house_t) == {"wood": 13} and home.economy.cost_of(main.catalog.get_type("road")) == {"wood": 1}
		and home.economy.cost_of(main.catalog.get_type("research")) == {"wood": 34, "stone": 17},
		"Shop Discounts: House 15W -> 13W, Road stays 1W, Research 40W 20S -> 34W 17S")
	before_w = main.economy.resources.stock.wood
	build_in(home, "house", KEEP_AT + Vector2i(8, 4))
	check(is_equal_approx(main.economy.resources.stock.wood, before_w - 13), "Shop Discounts: a House really costs 13W")
	check(home.economy.type_summary(house_t).begins_with("House 13W"), "Shop Discounts: the shop shows the new price")
	check(home.economy.refund_for(house_t) == {"wood": 6}, "Shop Discounts: refund is half the price paid (6W)")
	# --- Camp Diplomacy
	check(r.can_start("camp_diplomacy") == "", "Camp Diplomacy can start now")
	r.complete("camp_diplomacy")
	check(home.camps.buyout.size() == 1 and int(home.camps.buyout.get("gold", 0)) == 60, "Camp Diplomacy: the home camps take 60G")
	rich(main)
	await _test_buyout(main, home, "home")

	# --- A Settlement founded AFTER every tech: it gets them all.
	var t1: RefCounted = main.found_settlement(false)
	check(t1 != null, "Settlement founded")
	t1.territory.bonus = 60.0
	check(t1.economy.try_place(main.catalog.get_type("outpost"), Vector2i(23, 19)) == "", "Outpost placed")
	check(t1.economy.cost_mult == 0.85 and t1.economy.cost_of(house_t) == {"wood": 13}, "Settlement: Shop Discounts")
	var w_s: int = build_in(t1, "wall", Vector2i(20, 19))
	check(t1.building_hp.max_of(w_s) == 88, "Settlement: Stone Walls (Wall 88 HP)")
	check(t1.economy.check_place(gate, Vector2i(27, 23)) != "Research Stone Walls", "Settlement: the Gate is unlocked")
	check(t1.territory.influence_bonus == 1.0, "Settlement: Wide Banners")
	var sm: Dictionary = t1.army.spawn("melee", Vector2i(3, 3))
	check(sm.max_hp == base_hp + 2, "Settlement: Veterans")
	check(regen_after(t1.army, "melee", every * 0.6) == 1, "Settlement: Field Medics")
	check(int(t1.camps.buyout.get("gold", 0)) == 60, "Settlement: Camp Diplomacy")
	var cave_id: String = str(t1.caves.caves[0].id)
	var ws: Node2D = t1.dungeons.world(cave_id)
	check(ws != null and ws.reward_mult == 1.25 and ws.army.unit_hp_bonus.get("ranged", 0) == 2, "Settlement dungeon: Delving + Veterans")
	main.economy.base_storage = 100.0
	for c in main.towns:
		c.economy.base_storage = 100.0
	for c in main.towns:
		c.economy.update_caps()
	var food_cap: float = main.economy.resources.caps.food
	build_in(t1, "storehouse", Vector2i(26, 19))
	check(is_equal_approx(main.economy.resources.caps.food, food_cap + 100.0),
		"Settlement: a Storehouse there adds 50 + 50 (Granary) to the realm's Food cap (%d -> %d)" % [food_cap, main.economy.resources.caps.food])
	rich(main)
	await _test_buyout(main, t1, "Settlement")
	rich(main)


## Camp Diplomacy in city `t`: a hostile camp can't be bought; a calm one is
## won by two clicks on its hall (60G paid, guards gone, Camp Hall placed).
func _test_buyout(main: Node, t: RefCounted, label: String) -> void:
	var camps: Node = t.camps
	var c: Dictionary = {}
	for x in camps.camps:
		if not x.won and not x.get("lost", false):
			c = x
			break
	check(not c.is_empty(), "%s: a camp to buy" % label)
	if c.is_empty():
		return
	camps._set_hostile(c, true)
	check(camps.can_buy(c).contains("hostile"), "%s: a hostile camp can't be bought" % label)
	camps._set_hostile(c, false)
	var gold: float = main.economy.resources.stock.gold
	var guards: int = camps.guards(c).size()
	main.village._on_ground_cell(c.origin, t.index)
	check(not c.won and main.economy.resources.stock.gold == gold, "%s: first click on the hall only names the price" % label)
	main.village._on_ground_cell(c.origin + Vector2i(1, 1), t.index)
	check(c.won and guards == 6 and camps.guards(c).is_empty(), "%s: second click: camp won, its 6 guards gone" % label)
	var reward: float = float(camps.cfg.get("reward", {}).get("gold", 0))
	check(is_equal_approx(main.economy.resources.stock.gold, gold - 60.0 + reward), "%s: paid 60G (got the camp's %dG reward back)" % [label, reward])
	var hall: int = t.model.building_at(c.origin)
	check(hall != 0 and t.model.get_building(hall).type == "camp_hall", "%s: the Camp Hall is yours" % label)


# --- Step 5: Gate pathing, Watchtower shooting, toolbar paging --------------------

## Origin of a free n x n square (every tile buildable now) near `near`.
func free_square(t: RefCounted, n: int, near: Vector2i) -> Vector2i:
	var wall: Dictionary = t.catalog.get_type("wall")
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in range(1, t.model.height - n - 1):
		for x in range(1, t.model.width - n - 1):
			var ok := true
			for dy in range(-1, n + 1):
				for dx in range(-1, n + 1):
					var c := Vector2i(x + dx, y + dy)
					if not t.army.walkable(c) or t.economy.check_place(wall, c) != "":
						ok = false
						break
				if not ok:
					break
			if ok:
				var d := Vector2(x, y).distance_to(Vector2(near))
				if d < best_d:
					best_d = d
					best = Vector2i(x, y)
	return best


func _test_gate_and_tower(main: Node) -> void:
	var r = main.research
	var home: RefCounted = main.towns[0]
	var army: Node = home.army
	main.economy.try_place(main.catalog.get_type("keep"), KEEP_AT)
	rich(main)
	home.territory.bonus = 60.0
	for id in ["masonry", "repair_crews", "lookouts", "drill_yard", "longbows", "stone_walls", "watchtowers"]:
		r.complete(id)
	# A 7x7 ring of Walls with one Gate (south side), a House inside.
	var o: Vector2i = free_square(home, 7, KEEP_AT + Vector2i(8, 0))
	check(o.x >= 0, "(a free 7x7 spot for the ring %s)" % o)
	var gate_cell := o + Vector2i(3, 6)
	var placed := true
	for y in 7:
		for x in 7:
			if x != 0 and x != 6 and y != 0 and y != 6:
				continue
			var c := o + Vector2i(x, y)
			var type := "gate" if c == gate_cell else "wall"
			if home.economy.try_place(main.catalog.get_type(type), c) != "":
				placed = false
	check(placed, "a ring of Walls with a Gate placed")
	var house: String = home.economy.try_place(main.catalog.get_type("house"), o + Vector2i(2, 2))
	check(house == "", "a House inside the ring")
	var inside := o + Vector2i(3, 4)
	var outside := gate_cell + Vector2i(0, 1)
	check(army.walkable(gate_cell) and not army.walkable_foe(gate_cell) and army.gate_at(gate_cell),
		"the Gate tile: walkable for soldiers, shut for enemies")
	var s: Dictionary = army.spawn("melee", outside)
	var p: Array = army.path_for(s, inside)
	check(not p.is_empty() and p.has(gate_cell) and p[-1] == inside, "a soldier's path goes in through the Gate (%d steps)" % p.size())
	var foe: Dictionary = army.spawn("burrowling", outside)
	check(army.grid_ok(army.foe_astar, outside) and army.path_for(foe, inside).is_empty(),
		"an enemy has no path in (the Gate is shut for it)")
	var wk: Node = home.view.walkers
	var walk_path: Array = wk.path_between(outside, inside)
	check(wk.is_walkable(gate_cell) and walk_path.has(gate_cell), "villagers walk through the Gate too")
	army.kill(foe)
	# A raider marching on the House: it never gets inside, gives up and leaves.
	var hid: int = home.model.building_at(o + Vector2i(2, 2))
	var raider: Dictionary = army.spawn("burrowling", outside,
		{"raid": hid, "raid_state": "march", "raid_home": outside, "order": "raid"})
	var got_in := false
	for i in 150:
		army.step(0.1)
		var tc: Vector2i = army.tile_of(raider)
		if tc.x > o.x and tc.x < o.x + 6 and tc.y > o.y and tc.y < o.y + 6:
			got_in = true
	check(not got_in and home.model.get_building(hid).size() > 0 and (not army.is_alive(raider.uid) or str(raider.get("raid_state", "")) == "leave"),
		"a raider can't get through the Gate to the House: it gives up and leaves (%s)" % str(raider.get("raid_state", "gone")))
	army.kill(raider)
	# The soldier really walks in.
	army.order_move([s], inside)
	for i in 120:
		army.step(0.1)
	check(army.tile_of(s) == inside, "a soldier ordered inside walks through the Gate (at %s)" % army.tile_of(s))
	army.kill(s)
	# Gate demolished: enemies can path in again.
	home.model.remove_at(gate_cell)
	var foe2: Dictionary = army.spawn("burrowling", outside)
	check(not army.path_for(foe2, inside).is_empty(), "Gate gone: the gap is open for enemies too")
	army.kill(foe2)

	# --- Watchtower
	var tw: Vector2i = free_square(home, 1, KEEP_AT + Vector2i(-8, 6))
	check(home.economy.try_place(main.catalog.get_type("watchtower"), tw) == "", "Watchtower placed")
	var tid: int = home.model.building_at(tw)
	check(home.building_hp.max_of(tid) == 56, "Watchtower 45 HP x1.25 Masonry = 56")
	var near_t := tw + Vector2i(4, 0)
	var far_t := tw + Vector2i(0, 7)
	for c in [near_t, far_t]:
		if not army.walkable(c):
			print("  (tile %s not walkable)" % c)
	var e_near: Dictionary = army.spawn("burrowling", near_t)
	var e_far: Dictionary = army.spawn("burrowling", far_t)
	var hp_near: int = e_near.hp
	var hp_far: int = e_far.hp
	for i in 20:
		army.step(0.1)
	check(e_near.hp < hp_near or not army.is_alive(e_near.uid), "Watchtower: an enemy 4 tiles away is shot (%d -> %d)" % [hp_near, e_near.hp])
	check(e_far.hp == hp_far, "Watchtower: an enemy 7 tiles away is not")
	var shots := 0
	for pr in army.projectiles:
		if pr.has("tower"):
			shots += 1
	var g: Dictionary = army.spawn("burrowling", tw + Vector2i(-3, 0), {"side": "neutral"})
	var hp_g: int = g.hp
	army.kill(e_near)
	army.kill(e_far)
	for i in 30:
		army.step(0.1)
	check(g.hp == hp_g, "Watchtower: neutral (camp) units are never shot")
	army.kill(g)
	# Pausing the game stops it: army is a normal pausable node, the tower ticks in army.step.
	check(army.process_mode != Node.PROCESS_MODE_ALWAYS, "the tower stops with the game when paused")
	home.model.remove_at(tw)
	army.step(0.1)
	check(not army.tower_cd.has(tid), "a removed tower is forgotten")

	# --- Toolbar paging with the 2 new shop buttons
	var tb = main.toolbar
	tb.open_shop()
	await frames(2)
	var reach := true
	for i in tb.shown_indices():
		tb.show_page(tb.page_of(i))
		await frames(1)
		var b: Control = tb._buttons[i]
		if not (b.is_visible_in_tree() and WIN.encloses(b.get_global_rect())):
			reach = false
			print("  button %s not reachable" % tb.type_ids()[i])
	check(reach and tb.type_ids().has("gate") and tb.type_ids().has("watchtower"),
		"every shop button (Gate + Watchtower included, %d buttons, %d pages) is reachable by paging" % [tb.shown_indices().size(), tb.page_count()])
	check(int(tb.get_combined_minimum_size().y) <= main.STRIP, "toolbar still fits its strip")
	tb.show_page(tb.page_of(tb.type_ids().find("gate")))
	await frames(1)
	check(tb.select_id("gate") and main._selected.get("id", "") == "gate", "the Gate can be picked from the shop")
	tb.deselect()
	tb.close_shop()


# --- The real panel (15 techs): fits, every tile clickable/tappable, Start --------

func _test_real_panel(main: Node) -> void:
	var r = main.research
	main.economy.try_place(main.catalog.get_type("keep"), KEEP_AT)
	rich(main)
	main.territory.bonus = 60.0
	var rid: int = build_in(main.towns[0], "research", KEEP_AT + Vector2i(5, 0))
	var panel = main.research_panel
	check(panel.tree_area != null and panel.tiles.size() == 15 and panel.rows.is_empty(), "village game: the tree panel, 15 tiles")
	var info: Dictionary = main.model.get_building(rid)
	click(MOUSE_BUTTON_LEFT, tile(info.origin.x, info.origin.y))
	await frames(2)
	check(panel.is_open(), "clicking the Research building opens the tree")
	check(not main.village.quest_panel.visible, "the quest panel hides while it is open")
	check_fits(main, panel, "tree")
	await check_tiles(panel, "tree")
	var icons := true
	for id in panel.tiles:
		if panel.tiles[id].icon == null:
			icons = false
	check(icons, "every tile has its icon")
	# Detail box of a locked tech says what it still needs.
	click_control(panel.tiles["camp_diplomacy"])
	await frames(1)
	check(panel.detail_name.text.begins_with("Camp Diplomacy") and panel.detail_cost.text == "60F 50G  100s"
		and panel.detail_info.text == "Pay 60G to win a calm camp", "detail: name, cost + time, effect ('%s' / '%s')" % [panel.detail_name.text, panel.detail_cost.text])
	check(panel.detail_why.text == "Needs Veterans, Wide Banners" and panel.detail_state.visible and panel.detail_state.text == "Locked"
		and not panel.detail_start.visible, "a locked tech says what it needs: '%s'" % panel.detail_why.text)
	var fits_text := true
	var font: Font = panel.detail_info.get_theme_font("font")
	for t in r.techs:
		var w: float = font.get_string_size(str(t.info), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		if w > panel.detail_info.size.x:
			fits_text = false
			print("  info too wide: %s (%d > %d)" % [t.info, w, panel.detail_info.size.x])
	check(fits_text, "every effect text fits the detail box (%d px)" % panel.detail_info.size.x)
	var why_w: float = font.get_string_size("Needs Granary, Watchtowers", HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
	check(why_w <= panel.detail_why.size.x, "the longest needs line fits")
	await save_shot("tree_start.png")
	# Start Masonry with a real press/release on the Start button.
	click_control(panel.tiles["masonry"])
	await frames(1)
	var sb: Button = panel.detail_start
	check(sb.is_visible_in_tree() and not sb.disabled and panel.detail_why.text == "Ready: press Start", "an open tech: Start is ready")
	var pt := sb.get_global_rect().get_center()
	motion(pt)
	button(MOUSE_BUTTON_LEFT, pt, true)
	await frames(1)
	button(MOUSE_BUTTON_LEFT, pt, false)
	await frames(2)
	check(r.current == "masonry", "Start (press, then release a frame later) studies Masonry")
	check(panel.detail_bar.visible and panel.status.text.begins_with("Studying Masonry"), "progress bar + status line")
	r.set_process(false)
	r.tick(20.0)
	await frames(1)
	await save_shot("tree_studying.png")
	r.tick(30.0)
	await frames(1)
	check(r.is_done("masonry") and panel.detail_state.text == "Done" and panel.tile_state("masonry") == "done", "done: the tile and the detail say so")
	for id in ["repair_crews", "lookouts", "better_farms", "drill_yard", "longbows", "stone_walls", "granary", "field_medics"]:
		r.complete(id)
	r.start("watchtowers")
	r.tick(30.0)
	click_control(panel.tiles["shop_discounts"])
	await frames(2)
	check(panel.detail_why.text == "Needs Watchtowers", "Shop Discounts: still needs Watchtowers")
	await save_shot("tree_midgame.png")
	# Touch: tap a tile, then tap Start.
	r.tick(60.0)
	tap(panel.tiles["veterans"].get_global_rect().get_center())
	await frames(1)
	tap(panel.detail_start.get_global_rect().get_center())
	await frames(2)
	check(r.current == "veterans", "touch: tap Veterans, tap Start")
	key(KEY_ESCAPE)
	await frames(1)
	check(not panel.is_open(), "Esc closes it")
	r.set_process(true)


# --- Step 7: save / load ------------------------------------------------------

func load_saved() -> Node:
	var rd: Dictionary = SaveGame.read(SaveGame.path_for(SaveGame.MANUAL))
	if not rd.ok:
		print("  read failed: ", rd.error)
		return null
	SaveGame.pending = {"state": rd.state, "label": "Loaded save (test)", "scale": 1}
	var m: Node = await new_main()
	m.research.set_process(false)
	return m


## Write `state` as the manual save, marked as save version 4 (before this chat).
func write_v4(state: Dictionary) -> void:
	var path := SaveGame.path_for(SaveGame.MANUAL)
	SaveGame.write(path, state)
	var text := FileAccess.get_file_as_string(path)
	var re := RegEx.create_from_string("\"version\":\\s*%d" % SaveGame.VERSION)
	text = re.sub(text, "\"version\": 4")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	check(int(JSON.parse_string(text).version) == 4, "(file marked version 4)")


func _test_save(main: Node) -> void:
	var r = main.research
	var home: RefCounted = main.towns[0]
	main.economy.try_place(main.catalog.get_type("keep"), KEEP_AT)
	for k in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[k] = 90.0
	home.territory.bonus = 60.0
	build_in(home, "research", KEEP_AT + Vector2i(5, 0))
	var all_but: Array = r.techs.map(func(t): return str(t.id)).filter(func(i): return i != "delving")
	for id in all_but:
		r.complete(id)
	check(r.start("delving") == "", "start Delving (the last tech)")
	r.set_process(false)
	r.tick(40.0)
	var wall: int = build_in(home, "wall", KEEP_AT + Vector2i(-3, -3))
	var gate: int = build_in(home, "gate", KEEP_AT + Vector2i(-3, -4))
	build_in(home, "storehouse", KEEP_AT + Vector2i(5, -3))
	var t1: RefCounted = main.found_settlement(false)
	t1.territory.bonus = 60.0
	t1.economy.try_place(main.catalog.get_type("outpost"), Vector2i(23, 19))
	build_in(t1, "storehouse", Vector2i(26, 19))
	var c: Dictionary = home.camps.camps[0]
	main.economy.resources.stock.gold = 90.0
	check(home.camps.buy(c) == "" and c.won, "a camp bought before saving")
	check(main.save_game(SaveGame.MANUAL) == "", "saved (14 techs done, Delving half way, 2 cities)")
	var doc = JSON.parse_string(FileAccess.get_file_as_string(SaveGame.path_for(SaveGame.MANUAL)))
	var saved: Dictionary = SaveGame.read(SaveGame.path_for(SaveGame.MANUAL)).state
	check(int(doc.version) == SaveGame.VERSION and Array(saved.research.done).size() == 14, "file: current version, 14 done ids")
	var left: float = r.left
	main.queue_free()
	await frames(2)
	var m: Node = await load_saved()
	check(m != null and m.towns.size() == 2, "loads with both cities")
	var rr = m.research
	check(rr.done.size() == 14 and rr.current == "delving" and absf(rr.left - left) < 0.2, "every finished tech back, Delving in progress")
	var h: RefCounted = m.towns[0]
	var s1: RefCounted = m.towns[1]
	check(h.building_hp.max_of(wall) == 88 and m.catalog.get_type(h.model.get_building(gate).type).id == "gate", "Stone Walls after load: Wall 88 HP, the Gate stands")
	check(h.economy.cost_mult == 0.85 and s1.economy.cost_mult == 0.85, "Shop Discounts in both cities")
	check(h.territory.influence_bonus == 1.0 and s1.territory.influence_bonus == 1.0, "Wide Banners in both cities")
	check(h.army.unit_hp_bonus.get("melee", 0) == 2 and s1.army.heal_mult == 2.0, "Veterans + Field Medics")
	check(int(h.camps.buyout.get("gold", 0)) == 60 and int(s1.camps.buyout.get("gold", 0)) == 60, "Camp Diplomacy in both cities")
	check(h.camps.camps[0].won, "the bought camp is still yours")
	var caps: Dictionary = m.economy.resources.caps
	var stores: int = h.economy.storage_buildings() + s1.economy.storage_buildings()
	check(stores == 2 and is_equal_approx(float(caps.food) - float(caps.wood), 100.0), "Granary after load: Food cap = Wood cap + 50 x 2 Storehouses (%s)" % str(caps))
	check(not m.toolbar.is_locked(m.toolbar.type_ids().find("gate")) and not m.toolbar.is_locked(m.toolbar.type_ids().find("watchtower")),
		"Gate + Watchtower unlocked in the shop after load")
	m.dungeons.world("hollow")
	check(m.dungeons.worlds["hollow"].reward_mult == 1.0, "Delving not done yet: dungeon rewards unchanged")
	rr.tick(60.0)
	check(rr.is_done("delving") and m.dungeons.worlds["hollow"].reward_mult == 1.25, "Delving finishes after load: rewards x1.25")
	m.queue_free()
	await frames(2)

	# An older save: version 4, only tier-1 ids (or an unknown id): tier 2-3 not done.
	var old: Dictionary = saved.duplicate(true)
	old.research = {"done": ["masonry", "dragon_taming"], "current": "", "left": 0.0}
	write_v4(old)
	var m2: Node = await load_saved()
	check(m2 != null, "a version 4 save from before the tree loads")
	if m2 == null:
		return
	check(m2.research.done == ["masonry"], "only Masonry done (unknown id dropped): %s" % str(m2.research.done))
	check(m2.towns[0].economy.cost_mult == 1.0 and m2.towns[0].territory.influence_bonus == 0.0
		and m2.towns[0].army.unit_hp_bonus.is_empty() and m2.towns[0].camps.buyout.is_empty(), "no tier-2/3 effects")
	check(m2.toolbar.lock_reason("gate") == "Research Stone Walls", "the Gate is locked again: 'Research Stone Walls'")
	check(m2.research.can_start("stone_walls") == "Needs Repair Crews" or m2.research.can_start("stone_walls").begins_with("Need"),
		"Stone Walls waits for its needs ('%s')" % m2.research.can_start("stone_walls"))
	m2.queue_free()
	await frames(2)
	# No "research" fields at all inside it: nothing done.
	old.research = {}
	write_v4(old)
	var m3: Node = await load_saved()
	check(m3 != null and m3.research.done.is_empty() and m3.research.current == "", "empty research fields: nothing done")
	if m3:
		m3.queue_free()
	await frames(2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path_for(SaveGame.MANUAL)))
