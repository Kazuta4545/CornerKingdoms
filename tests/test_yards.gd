extends "res://tests/test_base.gd"
## The yard of the 4x4 Storehouse (village mode): four piles (Food, Wood, Stone,
## Gold), each following THAT Storehouse's own share of the stock. Looks only.
## Share rule: the stock fills base_storage first, then every building with
## storage in build order (home city by id, then Settlements). Steps: empty and
## 5 fill levels. Also the art files the yard needs.
##   godot --headless --path . -s res://tests/test_yards.gd

const Village := preload("res://scripts/village.gd")
const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const EconomyScript := preload("res://scripts/economy.gd")
const ResourceManagerScript := preload("res://scripts/resource_manager.gd")

## What StoreYards.shares needs of a city.
class FakeTown:
	extends RefCounted
	var index := 0
	var economy: Economy
	var model: GridModel
	var catalog: BuildingCatalog

var cat: BuildingCatalog


func near(a: float, b: float, tol := 0.001) -> bool:
	return absf(a - b) <= tol


func town(index := 0, shared: ResourceManager = null) -> FakeTown:
	var t := FakeTown.new()
	t.index = index
	t.catalog = cat
	t.model = GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	t.economy = EconomyScript.new(t.model, cat, shared)
	for r in t.economy.resources.ids:
		t.economy.resources.caps.erase(r)   # the tests set any stock they like
	return t


func put(t: FakeTown, type: String, at: Vector2i) -> int:
	return t.model.place(type, at, cat.get_type(type).size)


func stock(t: FakeTown, res: String, v: float) -> void:
	t.economy.resources.stock[res] = v


func share_of(all: Dictionary, idx: int, id: int, res: String) -> float:
	return float(all[idx][id].share[res])


func _initialize() -> void:
	Village.forced = 1
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	test_steps()
	test_one_storehouse()
	test_two_storehouses()
	test_order_changes()
	test_granary_and_legacy()
	test_settlements()
	test_piles_list()
	test_art_files()
	await test_scene()
	Village.forced = 0
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	test_plain()
	Village.forced = -1
	finish("yard tests")


func test_steps() -> void:
	print("fill steps")
	var table := {0.0: 0, 0.5: 0, 0.99: 0, 1.0: 1, 40.0: 1, 40.1: 2, 80.0: 2, 80.1: 3, 100.0: 3, 120.0: 3, 120.1: 4, 160.0: 4, 160.1: 5, 200.0: 5, 999.0: 5}
	for share in table:
		check(StoreYards.step_of(share, 200.0) == table[share], "share %s of 200 -> step %d (got %d)" % [share, table[share], StoreYards.step_of(share, 200.0)])
	check(StoreYards.step_of(10.0, 0.0) == 0, "no capacity: empty")
	check(StoreYards.step_of(1.0, 50.0) == 1 and StoreYards.step_of(50.0, 50.0) == 5, "other capacities: one unit shows, full is 5")


func test_one_storehouse() -> void:
	print("one Storehouse: the base fills first")
	var t := town()
	var a := put(t, "storehouse", Vector2i(10, 10))
	for r in ["food", "wood", "stone", "gold"]:
		stock(t, r, 0.0)
	var all := StoreYards.shares([t])
	check(all[0].has(a) and near(float(all[0][a].cap), 200.0), "its capacity is 200")
	var cases := [[0.0, 0.0], [50.0, 0.0], [100.0, 0.0], [101.0, 1.0], [140.0, 40.0], [250.0, 150.0], [300.0, 200.0], [380.0, 200.0]]
	for c in cases:
		stock(t, "wood", c[0])
		all = StoreYards.shares([t])
		check(near(share_of(all, 0, a, "wood"), c[1]), "Wood %s: share %s (got %s)" % [c[0], c[1], share_of(all, 0, a, "wood")])
	stock(t, "wood", 250.0)
	stock(t, "food", 120.0)
	stock(t, "stone", 0.0)
	stock(t, "gold", 300.0)
	all = StoreYards.shares([t])
	check(near(share_of(all, 0, a, "food"), 20.0) and near(share_of(all, 0, a, "wood"), 150.0) and near(share_of(all, 0, a, "stone"), 0.0) and near(share_of(all, 0, a, "gold"), 200.0), "each resource has its own share")
	var empty := town()
	check(StoreYards.shares([empty])[0].is_empty(), "no Storehouse, no shares")


func test_two_storehouses() -> void:
	print("two Storehouses: the second fills after the first")
	var t := town()
	var a := put(t, "storehouse", Vector2i(10, 10))
	var b := put(t, "storehouse", Vector2i(20, 10))
	for r in ["food", "wood", "stone", "gold"]:
		stock(t, r, 0.0)
	var cases := [[100.0, 0.0, 0.0], [250.0, 150.0, 0.0], [300.0, 200.0, 0.0], [301.0, 200.0, 1.0], [400.0, 200.0, 100.0], [500.0, 200.0, 200.0], [900.0, 200.0, 200.0]]
	for c in cases:
		stock(t, "wood", c[0])
		var all := StoreYards.shares([t])
		check(near(share_of(all, 0, a, "wood"), c[1]) and near(share_of(all, 0, b, "wood"), c[2]),
			"Wood %s: first %s, second %s (got %s, %s)" % [c[0], c[1], c[2], share_of(all, 0, a, "wood"), share_of(all, 0, b, "wood")])
	stock(t, "wood", 400.0)
	var all2 := StoreYards.shares([t])
	var total := share_of(all2, 0, a, "wood") + share_of(all2, 0, b, "wood") + 100.0
	check(near(total, 400.0), "base + the shares add up to the stock (%s)" % total)
	check(StoreYards.step_of(share_of(all2, 0, a, "wood"), 200.0) == 5 and StoreYards.step_of(share_of(all2, 0, b, "wood"), 200.0) == 3, "first full (5), second half (3)")


func test_order_changes() -> void:
	print("the order follows the building ids: remove the first, the second moves up; a new one goes last")
	var t := town()
	var a := put(t, "storehouse", Vector2i(10, 10))
	var b := put(t, "storehouse", Vector2i(20, 10))
	stock(t, "wood", 350.0)
	var all := StoreYards.shares([t])
	check(near(share_of(all, 0, a, "wood"), 200.0) and near(share_of(all, 0, b, "wood"), 50.0), "before: 200 and 50")
	t.model.remove_at(Vector2i(10, 10))
	all = StoreYards.shares([t])
	check(not all[0].has(a) and near(share_of(all, 0, b, "wood"), 200.0), "first removed: the second holds up to its 200")
	var c := put(t, "storehouse", Vector2i(10, 10))   # built last: the highest id
	all = StoreYards.shares([t])
	check(c > b and near(share_of(all, 0, b, "wood"), 200.0) and near(share_of(all, 0, c, "wood"), 50.0), "rebuilt on the same tiles: it is the LAST one (50)")


func test_granary_and_legacy() -> void:
	print("Granary and the buildings without a yard")
	var t := town()
	var a := put(t, "storehouse", Vector2i(10, 10))
	stock(t, "wood", 250.0)
	t.economy.storage_mult = 1.5
	var all := StoreYards.shares([t])
	check(near(float(all[0][a].cap), 300.0) and near(share_of(all, 0, a, "wood"), 150.0), "Granary: capacity 300, share 150")
	t.economy.storage_mult = 1.0
	var small := put(t, "small_storehouse", Vector2i(30, 10))
	var big := put(t, "storehouse", Vector2i(20, 20))
	stock(t, "wood", 160.0)
	all = StoreYards.shares([t])
	check(near(share_of(all, 0, a, "wood"), 60.0) and near(share_of(all, 0, small, "wood"), 0.0) and near(share_of(all, 0, big, "wood"), 0.0), "build order: 4x4 (60), then the small one, then the new 4x4")
	stock(t, "wood", 330.0)
	all = StoreYards.shares([t])
	check(near(share_of(all, 0, a, "wood"), 200.0) and near(share_of(all, 0, small, "wood"), 30.0) and near(share_of(all, 0, big, "wood"), 0.0), "the small one (+50) fills between: 200, 30, 0")
	var piles := StoreYards.piles(t.model, cat, t.economy.resources.ids, all[0])
	check(piles.all(func(p): return p.id == a or p.id == big), "the legacy Small storehouse draws no piles")
	var op := town()
	var keep := op.model.place("outpost", Vector2i(10, 10), cat.get_type("outpost").size)
	stock(op, "wood", 130.0)
	check(near(share_of(StoreYards.shares([op]), 0, keep, "wood"), 30.0) and StoreYards.piles(op.model, cat, op.economy.resources.ids, StoreYards.shares([op])[0]).is_empty(), "an Outpost holds its +50 too but has no yard")


func test_settlements() -> void:
	print("home city first, then the Settlements")
	var home := town(0)
	var s1 := town(1, home.economy.resources)
	var s2 := town(2, home.economy.resources)
	var a := put(home, "storehouse", Vector2i(10, 10))
	var b := put(s1, "storehouse", Vector2i(10, 10))
	var c := put(s2, "storehouse", Vector2i(10, 10))
	var d := put(home, "storehouse", Vector2i(20, 10))   # built later at home, but home still comes first
	stock(home, "wood", 100.0 + 200.0 + 200.0 + 50.0)
	var all := StoreYards.shares([home, s1, s2])
	check(near(share_of(all, 0, a, "wood"), 200.0) and near(share_of(all, 0, d, "wood"), 200.0) and near(share_of(all, 1, b, "wood"), 50.0) and near(share_of(all, 2, c, "wood"), 0.0),
		"home 200 + 200, Settlement 1: 50, Settlement 2: 0")
	check(near(float(all[1][b].cap), 200.0), "capacity is per building")


func test_piles_list() -> void:
	print("the pile list: slots, steps and places")
	var t := town()
	var a := put(t, "storehouse", Vector2i(10, 10))
	for r in ["food", "wood", "stone", "gold"]:
		stock(t, r, 100.0)
	check(StoreYards.piles(t.model, cat, t.economy.resources.ids, StoreYards.shares([t])[0]).is_empty(), "empty yard: no piles")
	stock(t, "food", 300.0)
	stock(t, "wood", 200.0)
	stock(t, "stone", 101.0)
	var list := StoreYards.piles(t.model, cat, t.economy.resources.ids, StoreYards.shares([t])[0])
	var by_res := {}
	for p in list:
		by_res[p.res] = p
	check(list.size() == 3 and by_res.has("food") and by_res.has("wood") and by_res.has("stone") and not by_res.has("gold"), "3 piles: Food, Wood, Stone (Gold stays empty)")
	check(by_res.food.step == 5 and by_res.wood.step == 3 and by_res.stone.step == 1, "steps 5, 3, 1")
	check(by_res.food.at == Vector2(160 + 1, 160 + 42) and by_res.wood.at == Vector2(160 + 16, 160 + 42) and by_res.stone.at == Vector2(160 + 31, 160 + 42), "slots left to right: Food, Wood, Stone, Gold")
	stock(t, "gold", 300.0)
	list = StoreYards.piles(t.model, cat, t.economy.resources.ids, StoreYards.shares([t])[0])
	check(list.size() == 4 and list[3].res == "gold" and list[3].at == Vector2(160 + 46, 160 + 42), "Gold in the 4th slot")
	var inside := true
	for p in list:
		inside = inside and p.at.x >= 160 and p.at.x + 15 <= 160 + 64 and p.at.y >= 160 and p.at.y + 17 <= 160 + 64
	check(inside, "every pile sprite lies inside the 64 x 64 building")
	check(a != 0, "(fixture)")


func test_art_files() -> void:
	print("art files")
	var im: Image = load("res://assets/sprites/buildings/storehouse_yard.png").get_image()
	check(im.get_width() == 64 and im.get_height() == 64, "storehouse_yard.png is 64 x 64")
	var w: Image = load("res://assets/sprites/buildings/storehouse_yard_w.png").get_image()
	check(w.get_width() == 64 and w.get_height() == 64, "its flash storehouse_yard_w.png is 64 x 64")
	var ic: Image = load("res://assets/sprites/icons/storehouse_yard.png").get_image()
	check(ic.get_width() == 16 and ic.get_height() == 16, "toolbar icon 16 x 16")
	var ok := true
	for res in ["food", "wood", "stone", "gold"]:
		for n in range(1, StoreYards.STEPS + 1):
			var p := StoreYards.DIR + "%s_%d.png" % [res, n]
			if not ResourceLoader.exists(p):
				ok = false
				print("  missing ", p)
			else:
				var pi: Image = load(p).get_image()
				ok = ok and pi.get_width() == 15 and pi.get_height() == 17
	check(ok, "20 pile sprites, 15 x 17")
	var small: Image = load("res://assets/sprites/buildings/storehouse.png").get_image()
	check(small.get_width() == 16 and small.get_height() == 16, "the old 16 x 16 storehouse.png is untouched (legacy + plain game)")
	for n in ["log", "stone", "sack", "coin"]:
		check(ResourceLoader.exists("res://assets/sprites/fx/carry_%s.png" % n), "carry item %s" % n)
	check(cat.get_type("storehouse").sprite == "storehouse_yard" and cat.sprite_of("small_storehouse") == "storehouse", "sprite names: new art for the 4x4, old art for the legacy type")


func test_scene() -> void:
	print("in the real scene")
	var main: Node = await new_main()
	main.set_process(false)
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 100.0
	check(main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18)) == "", "Keep placed")
	check(main.view.yard_piles().is_empty(), "no Storehouse: no piles")
	check(main.economy.try_place(main.catalog.get_type("storehouse"), Vector2i(21, 22)) == "", "Storehouse built")
	main.economy.resources.stock["wood"] = 100.0   # caps are back after the placing
	check(main.view.yard_piles().is_empty(), "base cap not full: empty yard")
	main.economy.resources.stock["wood"] = 250.0
	var piles: Array = main.view.yard_piles()
	check(piles.size() == 1 and piles[0].res == "wood" and piles[0].step == 4, "Wood 250: one pile, step 4 (%s)" % str(piles))
	main.economy.resources.stock["food"] = 300.0
	piles = main.view.yard_piles()
	check(piles.size() == 2 and piles.any(func(p): return p.res == "food" and p.step == 5), "the stock changes: Food joins, full")
	main.economy.resources.stock["wood"] = 100.0
	piles = main.view.yard_piles()
	check(piles.size() == 1 and piles[0].res == "food", "Wood drops to the base: its pile is gone")
	# a second Storehouse: it fills after the first
	main.economy.resources.stock["wood"] = 400.0
	var why: String = main.economy.try_place(main.catalog.get_type("storehouse"), Vector2i(25, 22))
	check(why == "", "second Storehouse built (%s)" % why)
	piles = main.view.yard_piles()
	var first: int = main.model.building_at(Vector2i(21, 22))
	var second: int = main.model.building_at(Vector2i(25, 22))
	var wood1: Array = piles.filter(func(p): return p.res == "wood" and p.id == first)
	var wood2: Array = piles.filter(func(p): return p.res == "wood" and p.id == second)
	check(wood1.size() == 1 and wood1[0].step == 5 and wood2.size() == 1 and wood2[0].step == 3, "Wood 400: first 5, second 3 (%s)" % str(piles.filter(func(p): return p.res == "wood").map(func(p): return [p.id, p.step])))
	# removing the first one
	check(main.economy.try_remove(Vector2i(21, 22)) == "", "first Storehouse removed")
	piles = main.view.yard_piles()
	check(piles.all(func(p): return p.id == second) and piles.any(func(p): return p.res == "wood" and p.step == 5), "its piles are gone; the second now holds the Wood first (full)")
	# the view draws it all without errors, and a hit flash too
	main.view.queue_redraw()
	await frames(3)
	check(true, "drawn")
	main.free()


func test_plain() -> void:
	print("plain catalog: no yards, no piles")
	var t := town()
	put(t, "storehouse", Vector2i(10, 10))
	check(not cat.get_type("storehouse").get("yard", false), "the plain Storehouse has no yard")
	check(StoreYards.piles(t.model, cat, t.economy.resources.ids, StoreYards.shares([t])[0]).is_empty(), "no piles")
