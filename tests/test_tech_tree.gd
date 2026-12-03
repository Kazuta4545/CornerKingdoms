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
