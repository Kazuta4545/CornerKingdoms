extends SceneTree
## Economy rules, headless, with the real data file. Run:
##   godot --headless --path . -s res://tests/test_economy.gd
## Expected numbers are read from data/buildings.json, so retuning the data
## does not break these tests (except where a comment says a number is assumed).

const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const EconomyScript := preload("res://scripts/economy.gd")
const ResourceManagerScript := preload("res://scripts/resource_manager.gd")

var _fails := 0
var _passes := 0
var cat: BuildingCatalog


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("  ok   ", label)
	else:
		_fails += 1
		print("  FAIL ", label)


func near(a: float, b: float, tol := 0.01) -> bool:
	return absf(a - b) <= tol


func fresh() -> Economy:
	var m := GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	return EconomyScript.new(m, cat)


func t(id: String) -> Dictionary:
	return cat.get_type(id)


func _initialize() -> void:
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	test_resource_manager()
	test_starting_stockpile()
	test_failed_purchase_changes_nothing()
	test_cost_deducted_once()
	test_production_60s()
	test_population()
	test_rates_come_from_data()
	test_storage_cap()
	test_upkeep_and_hunger()
	test_refund()
	test_manor_uses_gold_and_stone()
	print("economy tests: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)


func test_resource_manager() -> void:
	print("Step 1: resource manager")
	var rm := ResourceManagerScript.new(["food", "wood"], {"food": 10, "wood": 5})
	print("  stock: ", rm.stock)
	check(rm.can_afford({"wood": 5}), "can afford exactly what it has")
	check(not rm.can_afford({"wood": 6}), "cannot afford one more")
	check(not rm.spend({"food": 3, "wood": 6}), "spend fails when one resource is short")
	check(rm.stock == {"food": 10.0, "wood": 5.0}, "failed spend takes nothing (all or nothing)")
	check(rm.missing({"food": 3, "wood": 8}) == {"wood": 3}, "missing() lists only the shortfall")
	check(rm.spend({"food": 3, "wood": 5}), "spend succeeds when affordable")
	check(rm.stock == {"food": 7.0, "wood": 0.0}, "spend deducts each resource")
	rm.add("food", 2.5)
	check(near(rm.get_amount("food"), 9.5), "add works with fractions")
	rm.add("gems", 5)
	check(not rm.stock.has("gems"), "unknown resources are ignored")


func test_starting_stockpile() -> void:
	print("Step 1b: starting stockpile builds the first few buildings")
	var e := fresh()
	var start: Dictionary = cat.raw.economy.starting_stockpile
	for id in start:
		check(near(e.resources.get_amount(id), float(start[id])), "start %s = %s" % [id, start[id]])
	# Opening: House, Storehouse, Woodcutter next to it, Farm.
	check(e.try_place(t("house"), Vector2i(0, 0)) == "", "opening: House")
	check(e.try_place(t("storehouse"), Vector2i(4, 0)) == "", "opening: Storehouse")
	check(e.try_place(t("woodcutter"), Vector2i(5, 0)) == "", "opening: Woodcutter next to Storehouse")
	check(e.try_place(t("farm"), Vector2i(0, 3)) == "", "opening: Farm")
	print("  after opening: ", e.stock_text())


func test_failed_purchase_changes_nothing() -> void:
	print("Step 2: failed purchase changes nothing")
	var e := fresh()
	e.try_place(t("house"), Vector2i(0, 0))
	# Too poor: set wood just below the Farm's cost.
	e.resources.stock["wood"] = float(t("farm").cost.wood) - 1.0
	var stock_before := e.resources.snapshot()
	var tiles_before := e.model.occupied_count()
	var reason := e.try_place(t("farm"), Vector2i(4, 4))
	print("  reason: ", reason)
	check(reason.begins_with("Need"), "too poor: refused with a 'Need ...' reason")
	check(e.resources.snapshot() == stock_before, "too poor: no resources spent")
	check(e.model.occupied_count() == tiles_before, "too poor: no tiles used")
	# Blocked tiles while rich: still nothing spent.
	e.resources.stock["wood"] = 1000.0
	stock_before = e.resources.snapshot()
	reason = e.try_place(t("farm"), Vector2i(1, 1))  # overlaps the House
	check(reason == "Tiles blocked", "overlap refused")
	check(e.resources.snapshot() == stock_before, "overlap: no resources spent")
	reason = e.try_place(t("farm"), Vector2i(e.model.width - 1, 0))  # off the edge
	check(reason == "Tiles blocked" and e.resources.snapshot() == stock_before, "off-grid: refused, nothing spent")


func test_cost_deducted_once() -> void:
	print("Step 2b: cost deducted exactly once")
	var e := fresh()
	var wood0 := e.resources.get_amount("wood")
	e.try_place(t("house"), Vector2i(0, 0))
	check(near(e.resources.get_amount("wood"), wood0 - t("house").cost.wood), "House cost taken once")
	var wood1 := e.resources.get_amount("wood")
	for i in 120:
		e.tick(1.0 / 60.0)  # houses produce nothing, so wood must not move
	check(near(e.resources.get_amount("wood"), wood1), "no further deduction over time")


func test_production_60s() -> void:
	print("Step 3: production over a simulated 60 seconds")
	var e := fresh()
	for r in e.resources.ids:
		e.resources.stock[r] = 1000.0
	e.try_place(t("house"), Vector2i(0, 0))
	e.try_place(t("house"), Vector2i(2, 0))
	e.try_place(t("farm"), Vector2i(0, 2))
	e.try_place(t("storehouse"), Vector2i(6, 0))
	var wc_on := Vector2i(7, 0)
	e.try_place(t("woodcutter"), wc_on)            # touches the storehouse
	e.try_place(t("woodcutter"), Vector2i(10, 6))  # alone: idle
	e.try_place(t("quarry"), Vector2i(4, 4))
	e.try_place(t("market"), Vector2i(8, 8))
	check(e.model.get_all_buildings().size() == 8, "8 buildings placed (got %d)" % e.model.get_all_buildings().size())
	check(e.is_active(e.model.building_at(wc_on)), "woodcutter next to storehouse is active")
	check(not e.is_active(e.model.building_at(Vector2i(10, 6))), "lone woodcutter is idle")

	# Start low so the 60 s of gains stay under the storage cap.
	for r in e.resources.ids:
		e.resources.stock[r] = 20.0
	var before := e.resources.snapshot()
	for i in 3600:
		e.tick(1.0 / 60.0)  # 60 frames per second for 60 seconds
	var eaten := float(e.upkeep_per_worker.get("food", 0.0)) * e.workers_used()
	print("  workers %d eat %.2f food/s" % [e.workers_used(), eaten])
	var expect := {
		"food": (float(t("farm").produces.food) - eaten) * 60.0,
		"wood": float(t("woodcutter").produces.wood) * 60.0,  # only the active one
		"stone": float(t("quarry").produces.stone) * 60.0,
		"gold": float(t("market").produces.gold) * 60.0,
	}
	for r in expect:
		var got: float = e.resources.get_amount(r) - before[r]
		print("  %s: +%.3f in 60 s (expected +%.3f)" % [r, got, expect[r]])
		check(near(got, expect[r]), "%s rate over 60 s" % r)

	# Remove the storehouse: the woodcutter stops.
	e.try_remove(Vector2i(6, 0))
	check(e.production_rates().wood == 0.0, "woodcutter stops when its storehouse is removed")


func test_population() -> void:
	print("Step 4: house capacity")
	var e := fresh()
	for r in e.resources.ids:
		e.resources.stock[r] = 1000.0
	var cap_per_house := int(t("house").get("population", 0))
	var farm_workers := int(t("farm").get("workers", 0))
	check(e.population_capacity() == e.base_population, "capacity starts at base_population (%d)" % e.base_population)
	if e.base_population == 0:
		var stock_before := e.resources.snapshot()
		var r := e.try_place(t("farm"), Vector2i(0, 0))
		check(r.begins_with("Need a House"), "no house: farm refused (%s)" % r)
		check(e.resources.snapshot() == stock_before and e.model.occupied_count() == 0, "refused farm changed nothing")
	e.try_place(t("house"), Vector2i(0, 0))
	check(e.population_capacity() == e.base_population + cap_per_house, "one house adds %d capacity" % cap_per_house)
	# Fill the capacity with farms (assumes farm workers >= 1).
	var placed := 0
	var x := 2
	while e.workers_used() + farm_workers <= e.population_capacity():
		check(e.try_place(t("farm"), Vector2i(x, 0)) == "", "farm %d fits" % (placed + 1))
		placed += 1
		x += 2
	print("  at limit: ", e.stock_text())
	var stock_before := e.resources.snapshot()
	var tiles := e.model.occupied_count()
	var reason := e.try_place(t("farm"), Vector2i(0, 6))
	check(reason.begins_with("Need a House"), "placement blocked at the limit (%s)" % reason)
	check(e.resources.snapshot() == stock_before and e.model.occupied_count() == tiles, "blocked placement changed nothing")
	# Removing the house while its people work is refused.
	reason = e.try_remove(Vector2i(0, 0))
	check(reason.begins_with("House in use"), "can't remove a house in use")
	# A second house raises the limit; removing it again (unused) lowers it.
	e.try_place(t("house"), Vector2i(0, 8))
	check(e.population_capacity() == e.base_population + 2 * cap_per_house, "second house raises capacity")
	check(e.try_remove(Vector2i(0, 8)) == "", "unused house can be removed")
	check(e.population_capacity() == e.base_population + cap_per_house, "removing a house lowers capacity")
	# Remove one farm: then the first house is still in use if any farm remains.
	e.try_remove(Vector2i(2, 0))
	check(e.workers_used() == (placed - 1) * farm_workers, "removing a farm frees its workers")


func test_rates_come_from_data() -> void:
	print("Step 6: numbers come from the data file")
	var e := fresh()
	e.resources.stock["wood"] = 1000.0
	e.base_population = 10
	var farm := t("farm")
	var old_rate = farm.produces.food
	farm.produces.food = 2.0   # same Dictionary the catalog hands out
	e.try_place(farm, Vector2i(0, 0))
	check(near(e.production_rates().food, 2.0), "changing produces in data changes the rate")
	farm.produces.food = old_rate


func test_storage_cap() -> void:
	print("Step 7: storage cap")
	var e := fresh()
	var base := float(cat.raw.economy.get("base_storage", -1))
	var per := float(t("storehouse").get("storage", 0))
	check(base > 0.0, "data has base_storage (%s)" % base)
	check(near(e.storage_capacity(), base), "cap starts at base_storage")
	e.resources.stock["wood"] = base - 1.0
	e.resources.add("wood", 5.0)
	check(near(e.resources.get_amount("wood"), base), "gains stop at the cap")
	e.resources.add("wood", 5.0)
	check(near(e.resources.get_amount("wood"), base), "no gain while full")
	check(e.resources.is_full("wood"), "is_full at the cap")
	e.try_place(t("storehouse"), Vector2i(0, 0))
	check(near(e.storage_capacity(), base + per), "a Storehouse adds %s to the cap" % per)
	check(near(e.resources.get_cap("gold"), base + per), "the cap applies to every resource")
	e.resources.add("wood", 1000.0)
	check(near(e.resources.get_amount("wood"), base + per), "new cap respected")
	e.resources.stock["food"] = 0.0
	e.try_remove(Vector2i(0, 0))
	check(near(e.storage_capacity(), base), "removing the Storehouse lowers the cap")
	check(e.resources.get_amount("wood") > base, "stock above a lowered cap is kept (not destroyed)")
	e.resources.add("wood", 5.0)
	check(e.resources.get_amount("wood") <= base + per + 0.01, "but it can't grow past the cap")


func test_upkeep_and_hunger() -> void:
	print("Step 8: food upkeep and hunger")
	var e := fresh()
	var per_worker := float(cat.raw.economy.upkeep_per_worker.food)
	for r in e.resources.ids:
		e.resources.stock[r] = 90.0
	e.try_place(t("house"), Vector2i(0, 0))
	e.try_place(t("house"), Vector2i(2, 0))
	e.try_place(t("quarry"), Vector2i(0, 4))
	e.try_place(t("farm"), Vector2i(4, 4))
	var w := e.workers_used()
	check(near(e.upkeep_rates().food, per_worker * w), "upkeep = %s per worker x %d" % [per_worker, w])
	e.resources.stock["food"] = 10.0
	var stone0 := e.resources.get_amount("stone")
	e.tick(1.0)
	check(near(e.resources.get_amount("food"), 10.0 + float(t("farm").produces.food) - per_worker * w),
		"food changes by farm output minus upkeep")
	check(not e.is_hungry(), "not hungry while food > 0")
	check(e.resources.get_amount("stone") > stone0, "quarry works while fed")
	# Run out of food: everything except the farm pauses.
	e.resources.stock["food"] = 0.0
	check(e.is_hungry(), "hungry at 0 food")
	check(not e.is_working(e.model.building_at(Vector2i(0, 4))), "quarry pauses when hungry")
	check(e.is_working(e.model.building_at(Vector2i(4, 4))), "farm keeps working when hungry")
	check(e.production_rates().stone == 0.0, "no stone while hungry")
	# Food never goes negative.
	e.try_remove(Vector2i(4, 4))  # no farm: food can't come back
	stone0 = e.resources.get_amount("stone")
	for i in 60:
		e.tick(1.0 / 60.0)
	check(e.resources.get_amount("food") >= 0.0, "food never goes below 0")
	check(near(e.resources.get_amount("stone"), stone0), "nothing produced while starving")
	# Food comes back: work resumes.
	e.resources.add("food", 5.0)
	check(not e.is_hungry() and e.is_working(e.model.building_at(Vector2i(0, 4))), "work resumes when food returns")


func test_refund() -> void:
	print("Step 9: refund on removal")
	var e := fresh()
	var frac := float(cat.raw.economy.refund_fraction)
	e.base_population = 10
	e.resources.stock["wood"] = 50.0
	e.resources.stock["food"] = 20.0
	e.try_place(t("woodcutter"), Vector2i(0, 0))
	var wood := e.resources.get_amount("wood")
	var food := e.resources.get_amount("food")
	check(e.try_remove(Vector2i(0, 0)) == "", "removed")
	check(near(e.resources.get_amount("wood"), wood + floorf(t("woodcutter").cost.wood * frac)), "wood refund = floor(cost x %s)" % frac)
	check(near(e.resources.get_amount("food"), food + floorf(t("woodcutter").cost.food * frac)), "food refund = floor(cost x %s)" % frac)
	if cat.get_type("road").size() > 0:
		e.try_place(t("road"), Vector2i(3, 3))
		wood = e.resources.get_amount("wood")
		e.try_remove(Vector2i(3, 3))
		check(near(e.resources.get_amount("wood"), wood + floorf(t("road").cost.wood * frac)), "1-wood road refunds floor(0.5) = 0")
	var blocked := e.try_remove(Vector2i(9, 9))
	check(blocked == "Nothing here", "removing empty ground refunds nothing")


func test_manor_uses_gold_and_stone() -> void:
	print("Step 10: Manor gives Gold and Stone a use")
	var m := t("manor")
	check(m.size() > 0, "Manor exists in the data")
	check(int(m.cost.get("gold", 0)) > 0 and int(m.cost.get("stone", 0)) > 0, "Manor costs Gold and Stone")
	var e := fresh()
	e.resources.stock["wood"] = 100.0
	e.resources.stock["stone"] = 100.0
	e.resources.stock["gold"] = float(m.cost.gold) - 1.0
	check(e.try_place(m, Vector2i(0, 0)).begins_with("Need"), "Manor refused without enough Gold")
	e.resources.stock["gold"] = float(m.cost.gold)
	check(e.try_place(m, Vector2i(0, 0)) == "", "Manor placed with enough Gold")
	check(e.population_capacity() == e.base_population + int(m.population), "Manor adds %d population" % int(m.population))
