extends "res://tests/test_base.gd"
## The 4x4 Storehouse and the Woodcutter rule, headless, with the real data.
## Village mode (the 4x4, cost 10W, +200 storage; a Woodcutter needs only a tree,
## no Storehouse distance) and the plain catalog every old suite and sim sees
## (1x1, 10W, +50, a Woodcutter must touch it). The optional trees hook:
## Economy.source_check(info) -> bool, asked only by buildings with a
## "needs_source" key (the Woodcutter: "tree"); unset = always true.
##   godot --headless --path . -s res://tests/test_storehouse.gd

const Village := preload("res://scripts/village.gd")
const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const EconomyScript := preload("res://scripts/economy.gd")

var cat: BuildingCatalog


func near(a: float, b: float, tol := 0.01) -> bool:
	return absf(a - b) <= tol


func t(id: String) -> Dictionary:
	return cat.get_type(id)


func fresh(jobs := false, pool := 0) -> Economy:
	var m := GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	var e: Economy = EconomyScript.new(m, cat)
	e.base_population = 40
	if jobs:
		e.jobs = Jobs.new(m, cat)
		e.jobs.welcome = false
		e.jobs.founded = true
		e.jobs.pool = pool
	for r in e.resources.ids:
		e.resources.stock[r] = 90.0
	return e


func place(e: Economy, id: String, at: Vector2i) -> String:
	var why := e.try_place(t(id), at)
	if why != "":
		print("  place %s at %s: %s" % [id, at, why])
	return why


func _initialize() -> void:
	Village.forced = 1
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	await test_quest_counts_legacy()
	test_place_and_storage()
	test_remove_and_refund()
	test_woodcutter_near()
	test_legacy_counts()
	test_hook()
	test_texts()
	Village.forced = 0
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	test_plain_catalog()
	test_hook_plain()
	Village.forced = -1
	finish("storehouse tests")


func test_place_and_storage() -> void:
	print("the 4x4 Storehouse: placing and the storage cap")
	var e := fresh()
	for r in e.resources.ids:
		e.resources.stock[r] = 60.0
	var s := t("storehouse")
	check(s.size == Vector2i(2, 2) and s.cost == {"wood": 10} and int(s.storage) == 200 and int(s.hp) == 80, "data: 2x2, 10W, +200, HP 80")
	check(near(float(s.impress), 1.0) and s.get("sprite", "") == "storehouse_yard", "impress 1.0, art storehouse_yard")
	check(place(e, "storehouse", Vector2i(10, 10)) == "", "placed")
	check(near(e.resources.get_amount("wood"), 50.0), "paid 10 Wood")
	var id := e.model.building_at(Vector2i(10, 10))
	var info := e.model.get_building(id)
	check(info.size == Vector2i(2, 2) and e.model.building_at(Vector2i(11, 11)) == id and e.model.building_at(Vector2i(12, 10)) == GridModel.NO_BUILDING, "it covers exactly 10..11 x 10..11")
	check(e.check_place(s, Vector2i(11, 11)) == "Tiles blocked", "no overlap with itself")
	check(e.check_place(s, Vector2i(9, 9)) == "Tiles blocked", "no partial overlap at the corner")
	check(e.check_place(s, Vector2i(14, 10)) == "", "right next to it is fine")
	check(e.check_place(s, Vector2i(47, 39)) == "Tiles blocked", "not over the map edge")
	e.resources.stock["wood"] = 9.0
	check(e.check_place(s, Vector2i(20, 20)) == "Need 1W", "9 Wood is not enough (%s)" % e.check_place(s, Vector2i(20, 20)))
	check(near(e.storage_capacity(), 300.0), "cap 100 + 200")
	check(near(e.resources.get_cap("gold"), 300.0), "for every resource")
	e.resources.stock["wood"] = 60.0
	check(place(e, "storehouse", Vector2i(20, 10)) == "", "a second one")
	check(near(e.storage_capacity(), 500.0), "cap 100 + 2 x 200")
	e.storage_mult = 1.5   # Granary
	check(near(e.storage_capacity(), 100.0 + 2 * 300.0), "Granary: x1.5 on the Storehouses only (700)")
	e.storage_mult = 1.0
	e.resources.add("wood", 5000.0)
	check(near(e.resources.get_amount("wood"), 500.0), "gains stop at 500")


func test_remove_and_refund() -> void:
	print("removing a 4x4 Storehouse")
	var e := fresh()
	e.resources.stock["wood"] = 60.0
	place(e, "storehouse", Vector2i(10, 10))
	e.resources.add("wood", 100.0)
	var before := e.resources.get_amount("wood")
	check(e.check_remove(Vector2i(11, 10)) == "", "any of its tiles selects it")
	check(e.try_remove(Vector2i(11, 11)) == "", "removed through a corner tile")
	check(e.model.count_by_type("storehouse") == 0 and e.model.building_at(Vector2i(10, 10)) == GridModel.NO_BUILDING, "all its tiles are free again")
	check(near(e.storage_capacity(), 100.0), "cap back to 100")
	check(near(e.resources.get_amount("wood"), before), "stock above the lower cap is kept (the refund does not grow it)")
	e.resources.stock["wood"] = 5.0
	check(place(e, "storehouse", Vector2i(10, 10)) == "Need 5W" and near(e.resources.get_amount("wood"), 5.0), "5 Wood is not enough: refused, nothing paid")
	e.resources.stock["wood"] = 30.0
	place(e, "storehouse", Vector2i(10, 10))
	check(near(e.resources.get_amount("wood"), 20.0), "paid 10")
	e.try_remove(Vector2i(10, 10))
	check(near(e.resources.get_amount("wood"), 25.0), "refund 5 Wood (half of 10)")


func test_woodcutter_near() -> void:
	print("Woodcutter rule: a tree, and no Storehouse distance any more (village)")
	var w := t("woodcutter")
	check(not w.has("needs_adjacent") and not w.has("needs_near"), "data: no Storehouse rule at all, neither next to it nor within 6")
	check(w.get("needs_source", "") == "tree", "data: needs_source tree (the tree is the only rule left)")
	for at in [Vector2i(12, 10), Vector2i(18, 10), Vector2i(10, 3), Vector2i(40, 30)]:
		var e := fresh()
		place(e, "storehouse", Vector2i(10, 10))
		var why := place(e, "woodcutter", at)
		check(why == "" and e.is_active(e.model.building_at(at)),
			"a Woodcutter at %s works, however far the Storehouse is" % str(at))
	var e := fresh(true, 3)
	place(e, "woodcutter", Vector2i(18, 10))
	e.jobs.set_count("woodcutter", 1)
	check(near(e.production_rates().wood, float(w.produces.wood)), "no Storehouse at all: a staffed Woodcutter still makes wood")
	# Walls and roads around it change nothing (the tree rule looks at tiles, not walking).
	var walled := fresh()
	for y in range(8, 17):
		place(walled, "wall", Vector2i(16, y))
	place(walled, "woodcutter", Vector2i(17, 10))
	check(walled.is_active(walled.model.building_at(Vector2i(17, 10))), "a wall between it and the rest of the town does not stop it")


func test_legacy_counts() -> void:
	print("the legacy Small storehouse: +50 storage, and no rule left to meet")
	var e := fresh()
	place(e, "small_storehouse", Vector2i(30, 10))
	check(near(e.storage_capacity(), 150.0), "+50 storage")
	place(e, "woodcutter", Vector2i(31, 10))
	place(e, "woodcutter", Vector2i(36, 10))
	place(e, "woodcutter", Vector2i(37, 10))
	check(e.is_active(e.model.building_at(Vector2i(31, 10))), "touching it: works")
	check(e.is_active(e.model.building_at(Vector2i(36, 10))), "6 tiles from it: works")
	check(e.is_active(e.model.building_at(Vector2i(37, 10))), "7 tiles from it: works too (no distance rule)")


func test_hook() -> void:
	print("trees hook: source_check (village)")
	var e := fresh(true, 4)
	place(e, "storehouse", Vector2i(10, 10))
	place(e, "woodcutter", Vector2i(14, 10))
	place(e, "farm", Vector2i(20, 20))
	e.jobs.set_count("woodcutter", 1)
	e.jobs.set_count("farmer", 1)
	var wc := e.model.building_at(Vector2i(14, 10))
	var wood := float(t("woodcutter").produces.wood)
	check(not e.source_check.is_valid(), "unset by default")
	check(e.is_active(wc) and near(e.production_rates().wood, wood), "unset: the Woodcutter works as before")
	var asked: Array = []
	e.source_check = func(info: Dictionary) -> bool:
		asked.append(str(info.type))
		return false
	check(not e.is_active(wc), "a check returning false: the Woodcutter is idle")
	check(near(e.production_rates().wood, 0.0), "and makes no wood")
	check(near(e.production_rates().food, float(t("farm").produces.food)), "the Farm has no needs_source: not affected")
	check(asked.size() > 0 and asked.all(func(s): return s == "woodcutter"), "only Woodcutters were asked (%s)" % str(asked))
	var flag := [true]
	e.source_check = func(_info: Dictionary) -> bool: return flag[0]
	check(e.is_active(wc) and near(e.production_rates().wood, wood), "a check returning true: it works")
	flag[0] = false
	check(not e.is_active(wc), "the same hook flips with its answer")
	e.source_check = Callable()
	check(e.is_active(wc), "unset again: it works")
	# With the Storehouse rule gone, a hook that says yes is the only thing a
	# Woodcutter at the far end of the map needs.
	e.source_check = func(_info: Dictionary) -> bool: return true
	place(e, "woodcutter", Vector2i(30, 30))
	check(e.is_active(e.model.building_at(Vector2i(30, 30))), "the source hook alone keeps a Woodcutter working, however far from the town")


func test_hook_plain() -> void:
	print("trees hook with the plain catalog (data decides, not the mode)")
	var e := fresh()
	place(e, "storehouse", Vector2i(10, 10))
	place(e, "woodcutter", Vector2i(11, 10))
	var wc := e.model.building_at(Vector2i(11, 10))
	check(t("woodcutter").get("needs_source", "") == "tree", "the Woodcutter has needs_source in the plain data too")
	check(e.is_active(wc), "unset: works")
	e.source_check = func(_info: Dictionary) -> bool: return false
	check(not e.is_active(wc), "false: idle")


func test_texts() -> void:
	print("texts (village)")
	var e := fresh(true, 1)
	var lines := Array(e.type_details(t("woodcutter")))
	check(not lines.has("Must be within 6 tiles of a Storehouse"), "Woodcutter details no longer name a Storehouse: '%s'" % str(lines))
	var sl := Array(e.type_details(t("storehouse")))
	check(sl.has("Storehouse  2x2") and sl.has("Storage +200 each") and sl.has("Cost: 10W"), "Storehouse details: %s" % str(sl))
	check(not e.type_summary(t("woodcutter")).contains("near Storehouse") and not e.type_summary(t("woodcutter")).contains("by Storehouse"), "summary: '%s'" % e.type_summary(t("woodcutter")))
	check(e.type_summary(t("storehouse")).contains("+200 store"), "Storehouse summary: '%s'" % e.type_summary(t("storehouse")))
	check(e.need_text(t("woodcutter")) == "" and e.need_text(t("farm")) == "", "need_text")
	# Auto now offers the Woodcutter's slot wherever it stands.
	var f := fresh(true, 2)
	place(f, "farm", Vector2i(2, 2))
	place(f, "woodcutter", Vector2i(30, 30))
	for r in f.resources.ids:
		f.resources.caps[r] = 100.0
	f.resources.stock["food"] = 80.0
	f.resources.stock["wood"] = 10.0
	f.resources.stock["stone"] = 80.0
	f.resources.stock["gold"] = 80.0
	f.jobs.set_count("farmer", 1)
	check(f.jobs.slots("woodcutter") == 1, "a Woodcutter far from any Storehouse offers its slot (%d)" % f.jobs.slots("woodcutter"))
	var res: Dictionary = f.jobs.auto.run(f)
	check(int(res.assigned.get("woodcutter", 0)) == 1, "Auto gives the idle villager the Woodcutter job ('%s')" % res.text)
	var hints = JSON.parse_string(FileAccess.get_file_as_string("res://data/hints.json"))
	var wood_hint := ""
	for h in hints.hints:
		if h.id == "wood":
			wood_hint = h.text
	check(wood_hint == "Woodcutters chop trees, then plant new ones" and wood_hint.split(" ").size() <= 10, "tutorial hint: '%s'" % wood_hint)


func test_plain_catalog() -> void:
	print("plain catalog (every old suite and sim): the old Storehouse and rule")
	var s := t("storehouse")
	check(s.size == Vector2i(1, 1) and s.cost == {"wood": 10} and int(s.storage) == 50 and int(s.hp) == 30 and near(float(s.impress), 0.5), "1x1, 10W, +50, HP 30, impress 0.5")
	check(not s.has("sprite") and not s.has("yard"), "no village keys leak in")
	var w := t("woodcutter")
	check(w.needs_adjacent == "storehouse" and not w.has("needs_near"), "the Woodcutter must touch it")
	var e := fresh()
	place(e, "storehouse", Vector2i(10, 10))
	place(e, "woodcutter", Vector2i(11, 10))
	place(e, "woodcutter", Vector2i(12, 10))
	check(e.is_active(e.model.building_at(Vector2i(11, 10))) and not e.is_active(e.model.building_at(Vector2i(12, 10))), "touching works, one tile away does not")
	check(near(e.storage_capacity(), 150.0), "cap 100 + 50")
	var lines := Array(e.type_details(w))
	check(lines.has("Must touch a Storehouse"), "details say 'Must touch a Storehouse'")


func test_quest_counts_legacy() -> void:
	print("quests and the shop count the legacy Small storehouse as a Storehouse")
	var main: Node = await new_main()
	main.set_process(false)
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 500.0
	check(main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 38)) == "", "Keep placed")
	var g := {"type": "build", "building": "storehouse", "count": 1}
	check(main.village.quests.goal_count(g) == 0, "no Storehouse yet: 0")
	check(main.economy.try_place(main.catalog.get_type("small_storehouse"), Vector2i(27, 42)) == "", "a legacy Small storehouse (as an old save can hold)")
	check(main.village.quests.goal_count(g) == 1 and main.village.quests.goal_met(g), "it counts: 1")
	check(main.village.shop.goal_count(main.towns[0], g) == 1, "and for the shop's goals")
	check(main.economy.try_place(main.catalog.get_type("storehouse"), Vector2i(21, 42)) == "", "a 2x2 as well")
	check(main.village.quests.goal_count(g) == 2, "both count: 2")
	check(main.catalog.count_built(main.model, "farm") == 0, "other types are not mixed in")
	main.free()
