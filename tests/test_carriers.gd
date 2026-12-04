extends "res://tests/test_base.gd"
## Villagers carrying a log, stone, sack or coin from a Farm, Woodcutter, Quarry
## or Market to the nearest reachable Storehouse and back (village mode). Looks
## only: production and the stock never change. Capped (MAX_CARRIERS), gone with
## the producer or the Storehouse, absent in the plain game.
##   godot --headless --path . -s res://tests/test_carriers.gd

const Village := preload("res://scripts/village.gd")
const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const EconomyScript := preload("res://scripts/economy.gd")
const WalkersScript := preload("res://scripts/walkers.gd")
const CarriersScript := preload("res://scripts/carriers.gd")

## One city: model + economy (with jobs) + walkers + carriers, wired as town.gd does.
class Rig:
	extends RefCounted
	var model: GridModel
	var economy: Economy
	var walkers: Node2D
	var carriers: Node2D

var cat: BuildingCatalog


func near(a: float, b: float, tol := 0.01) -> bool:
	return absf(a - b) <= tol


func rig(pool := 30) -> Rig:
	var r := Rig.new()
	r.model = GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	r.economy = EconomyScript.new(r.model, cat)
	r.economy.base_population = 60
	r.economy.jobs = Jobs.new(r.model, cat)
	r.economy.jobs.welcome = false
	r.economy.jobs.founded = true
	r.economy.jobs.pool = pool
	for res in r.economy.resources.ids:
		r.economy.resources.caps.erase(res)
		r.economy.resources.stock[res] = 100.0
	r.walkers = WalkersScript.new()
	r.walkers.setup(r.model, cat)
	r.walkers.jobs = r.economy.jobs
	r.economy.jobs.changed.connect(r.walkers.replan)
	r.carriers = CarriersScript.new()
	r.carriers.setup(r.walkers, r.model, cat)
	r.carriers.economy = r.economy
	return r


func put(r: Rig, type: String, at: Vector2i) -> int:
	return r.model.place(type, at, cat.get_type(type).size)


func staff(r: Rig, job: String, n: int) -> void:
	r.economy.jobs.set_count(job, n)


func cell_of(c: Dictionary) -> Vector2i:
	return Vector2i((c.pos / 16.0).floor())


func touches(r: Rig, cell: Vector2i, id: int) -> bool:
	for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		if r.model.building_at(cell + d) == id:
			return true
	return false


func _initialize() -> void:
	Village.forced = 1
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	test_data()
	test_one_carrier_each()
	test_nearest_reachable()
	test_cap()
	test_removal()
	test_needs_a_worker()
	test_trip()
	test_speed_on_roads()
	test_not_working_waits()
	test_production_unchanged()
	test_cost()
	await test_scene()
	Village.forced = 0
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	await test_plain()
	Village.forced = -1
	finish("carrier tests")


func test_data() -> void:
	print("data: what each producer carries, who receives")
	check(str(cat.get_type("farm").get("carries", "")) == "sack", "Farm carries a sack")
	check(str(cat.get_type("woodcutter").get("carries", "")) == "log", "Woodcutter carries a log")
	check(str(cat.get_type("quarry").get("carries", "")) == "stone", "Quarry carries a stone")
	check(str(cat.get_type("market").get("carries", "")) == "coin", "Market carries a coin")
	check(bool(cat.get_type("storehouse").get("depot", false)), "the 4x4 Storehouse is a depot")
	check(bool(cat.get_type("small_storehouse").get("depot", false)), "the legacy Small storehouse is a depot")
	check(not bool(cat.get_type("outpost").get("depot", false)) and not bool(cat.get_type("house").get("depot", false)), "an Outpost or a House is not")
	for n in ["log", "stone", "sack", "coin"]:
		check(ResourceLoader.exists("res://assets/sprites/fx/carry_%s.png" % n), "item art carry_%s.png" % n)


func test_one_carrier_each() -> void:
	print("one carrier per working producer, with the right item")
	var r := rig()
	var depot := put(r, "storehouse", Vector2i(20, 20))
	check(r.carriers.carriers.is_empty(), "a Storehouse alone: nobody carries")
	var farm := put(r, "farm", Vector2i(26, 20))
	var cutter := put(r, "woodcutter", Vector2i(18, 25))
	var quarry := put(r, "quarry", Vector2i(26, 24))
	var market := put(r, "market", Vector2i(14, 20))
	check(r.carriers.carriers.is_empty(), "no villager works anywhere yet: nobody carries")
	staff(r, "farmer", 1)
	staff(r, "woodcutter", 1)
	staff(r, "miner", 2)
	staff(r, "trader", 2)
	var by_src := {}
	for c in r.carriers.carriers:
		by_src[c.src] = c
	check(r.carriers.carriers.size() == 4, "4 producers -> 4 carriers (got %d)" % r.carriers.carriers.size())
	check(by_src.has(farm) and by_src[farm].item == "sack", "Farm: sack")
	check(by_src.has(cutter) and by_src[cutter].item == "log", "Woodcutter: log")
	check(by_src.has(quarry) and by_src[quarry].item == "stone", "Quarry: stone (one carrier although it has 2 workers)")
	check(by_src.has(market) and by_src[market].item == "coin", "Market: coin")
	var ok := true
	for c in r.carriers.carriers:
		ok = ok and c.depot == depot and touches(r, c.path[0], c.src) and touches(r, c.path[c.path.size() - 1], depot)
		for cell in c.path:
			ok = ok and r.walkers.is_walkable(cell)
	check(ok, "every route goes door to door, over walkable tiles only")
	r.carriers.free()
	r.walkers.free()


func test_nearest_reachable() -> void:
	print("nearest REACHABLE Storehouse (by walking, not by the crow)")
	var r := rig()
	var farm := put(r, "farm", Vector2i(24, 20))
	var near_d := put(r, "storehouse", Vector2i(28, 20))   # 2 tiles away
	var far_d := put(r, "storehouse", Vector2i(10, 20))    # 12 tiles away
	staff(r, "farmer", 1)
	check(r.carriers.carriers.size() == 1 and r.carriers.carriers[0].depot == near_d, "two Storehouses: the nearer one")
	# Wall the near one in completely: the far one wins.
	var walls: Array[int] = []
	for x in range(27, 33):
		walls.append(put(r, "wall", Vector2i(x, 19)))
		walls.append(put(r, "wall", Vector2i(x, 24)))
	for y in range(20, 24):
		walls.append(put(r, "wall", Vector2i(27, y)))
		walls.append(put(r, "wall", Vector2i(32, y)))
	check(r.carriers.carriers.size() == 1 and r.carriers.carriers[0].depot == far_d, "the near one walled in (unreachable): the far one")
	# Wall the far one in as well: nobody can reach anything.
	for x in range(9, 15):
		put(r, "wall", Vector2i(x, 19))
		put(r, "wall", Vector2i(x, 24))
	for y in range(20, 24):
		put(r, "wall", Vector2i(9, y))
		put(r, "wall", Vector2i(14, y))
	check(r.carriers.carriers.is_empty(), "both walled in: no carrier (never a path through buildings)")
	# Open a gap again: back.
	r.model.remove_at(Vector2i(27, 21))
	check(r.carriers.carriers.size() == 1 and r.carriers.carriers[0].depot == near_d, "a gap in the wall: the near one again")
	check(farm >= 0 and walls.size() > 0, "(fixture)")
	r.carriers.free()
	r.walkers.free()
	# A long way round beats nothing, and a shorter walk beats a shorter distance:
	var q := rig()
	var f2 := put(q, "farm", Vector2i(20, 10))
	var d_close := put(q, "storehouse", Vector2i(24, 10))   # close, but behind a long wall with a far gap
	var d_open := put(q, "storehouse", Vector2i(20, 16))    # a bit farther in a straight line, open ground
	for y in range(6, 15):
		put(q, "wall", Vector2i(23, y))      # wall east of the farm, y 6..14
	put(q, "wall", Vector2i(24, 14))
	put(q, "wall", Vector2i(25, 14))
	put(q, "wall", Vector2i(26, 14))
	put(q, "wall", Vector2i(27, 14))
	put(q, "wall", Vector2i(28, 14))
	for x in range(24, 29):
		put(q, "wall", Vector2i(x, 5))
	staff(q, "farmer", 1)
	check(q.carriers.carriers.size() == 1 and q.carriers.carriers[0].depot == d_open, "a close Storehouse behind a long wall loses to a farther one on open ground")
	check(f2 >= 0 and d_close >= 0, "(fixture)")
	q.carriers.free()
	q.walkers.free()


func test_cap() -> void:
	print("capped like MAX_WALKERS")
	var r := rig(100)
	put(r, "storehouse", Vector2i(20, 20))
	var n := 0
	for y in range(2, 40, 3):
		for x in [2, 5, 8, 11, 33, 36, 39]:
			if n < 14 and r.model.can_place(Vector2i(x, y), Vector2i(2, 2)):
				put(r, "farm", Vector2i(x, y))
				n += 1
	staff(r, "farmer", n)
	check(n >= 12, "fixture: %d farms" % n)
	check(r.carriers.carriers.size() == CarriersScript.MAX_CARRIERS, "%d staffed farms -> exactly MAX_CARRIERS (%d) carriers" % [n, CarriersScript.MAX_CARRIERS])
	check(CarriersScript.MAX_CARRIERS <= WalkersScript.MAX_WALKERS, "the cap is not above the walkers' cap")
	r.carriers.free()
	r.walkers.free()


func test_removal() -> void:
	print("carriers vanish with the producer or the Storehouse")
	var r := rig()
	var d1 := put(r, "storehouse", Vector2i(20, 20))
	var farm := put(r, "farm", Vector2i(26, 20))
	var farm2 := put(r, "farm", Vector2i(26, 24))
	staff(r, "farmer", 2)
	check(r.carriers.carriers.size() == 2, "2 farms -> 2 carriers")
	r.model.remove_at(Vector2i(26, 20))
	check(r.carriers.carriers.size() == 1 and r.carriers.carriers[0].src == farm2, "Farm 1 removed: only its carrier is gone")
	var d2 := put(r, "storehouse", Vector2i(10, 20))
	r.model.remove_at(Vector2i(20, 20))
	check(r.carriers.carriers.size() == 1 and r.carriers.carriers[0].depot == d2, "Storehouse 1 removed: the carrier uses Storehouse 2")
	r.model.remove_at(Vector2i(10, 20))
	check(r.carriers.carriers.is_empty(), "the last Storehouse removed: no carriers")
	var d3 := put(r, "storehouse", Vector2i(20, 20))
	check(r.carriers.carriers.size() == 1 and r.carriers.carriers[0].depot == d3, "a new Storehouse: the carrier is back")
	# a carrier in mid-walk when its depot is removed leaves no stale reference
	var c: Dictionary = r.carriers.carriers[0]
	r.carriers.step(c, 4.0)
	r.model.remove_at(Vector2i(20, 20))
	check(r.carriers.carriers.is_empty(), "removed mid-walk: gone")
	check(farm >= 0 and d1 >= 0, "(fixture)")
	r.carriers.free()
	r.walkers.free()


func test_needs_a_worker() -> void:
	print("a producer without a villager has no carrier")
	var r := rig()
	put(r, "storehouse", Vector2i(20, 20))
	put(r, "farm", Vector2i(26, 20))
	check(r.carriers.carriers.is_empty(), "built, nobody works there: none")
	staff(r, "farmer", 1)
	check(r.carriers.carriers.size() == 1, "a farmer is assigned: one")
	staff(r, "farmer", 0)
	check(r.carriers.carriers.is_empty(), "the farmer is taken away: none")
	r.carriers.free()
	r.walkers.free()


func test_trip() -> void:
	print("one full trip: load, carry, drop, walk back")
	var r := rig()
	var depot := put(r, "storehouse", Vector2i(20, 20))
	var farm := put(r, "farm", Vector2i(26, 20))
	staff(r, "farmer", 1)
	var c: Dictionary = r.carriers.carriers[0]
	check(not r.carriers.is_outside(c), "starts inside the Farm (nothing drawn)")
	var t := 0.0
	var seen_item := false
	var seen_empty := false
	var drops := 0
	var was_back: bool = c.back
	var at_depot := false
	var on_solid := false
	while t < 90.0:
		r.carriers.step(c, 0.1)
		t += 0.1
		if r.carriers.is_outside(c):
			if r.carriers.has_item(c):
				seen_item = true
			else:
				seen_empty = true
			if not r.walkers.is_walkable(cell_of(c)):
				on_solid = true
		if c.back and not was_back:
			drops += 1
			at_depot = at_depot or touches(r, c.path[0], depot)   # path was reversed: starts at the depot door
		was_back = c.back
	check(seen_item, "it is seen carrying the item")
	check(seen_empty, "it is seen walking back empty")
	check(drops >= 2, "it delivered at least twice in 90 s (%d)" % drops)
	check(at_depot, "it turned around at the Storehouse door")
	check(not on_solid, "never stood on a solid tile")
	# the item is shown only on the way out
	var d: Dictionary = r.carriers.carriers[0]
	d.wait = 0.0
	d.back = true
	check(not r.carriers.has_item(d), "walking back: no item")
	d.back = false
	check(r.carriers.has_item(d), "walking out: item")
	check(farm >= 0, "(fixture)")
	r.carriers.free()
	r.walkers.free()


func test_speed_on_roads() -> void:
	print("roads are faster, like the walkers")
	var r := rig()
	for x in range(10, 20):
		put(r, "road", Vector2i(x, 30))
	var grass := {"path": [Vector2i(10, 32), Vector2i(11, 32), Vector2i(12, 32), Vector2i(13, 32), Vector2i(14, 32), Vector2i(15, 32)] as Array[Vector2i],
		"idx": 0, "pos": r.walkers._foot(Vector2i(10, 32)), "back": false, "wait": 0.0, "walked": 0.0, "src": 0, "depot": 0, "item": "sack", "variant": 0}
	var road := {"path": [Vector2i(10, 30), Vector2i(11, 30), Vector2i(12, 30), Vector2i(13, 30), Vector2i(14, 30), Vector2i(15, 30)] as Array[Vector2i],
		"idx": 0, "pos": r.walkers._foot(Vector2i(10, 30)), "back": false, "wait": 0.0, "walked": 0.0, "src": 0, "depot": 0, "item": "sack", "variant": 0}
	r.carriers.step(grass, 1.0)
	r.carriers.step(road, 1.0)
	check(near(grass.walked, CarriersScript.WALK_SPEED, 0.1), "on grass: %.1f px in 1 s (got %.1f)" % [CarriersScript.WALK_SPEED, grass.walked])
	check(near(road.walked, CarriersScript.WALK_SPEED * 2.0, 0.1), "on a road: twice that (got %.1f)" % road.walked)
	# and a road makes a longer route win
	put(r, "storehouse", Vector2i(30, 12))
	put(r, "farm", Vector2i(10, 10))
	staff(r, "farmer", 1)
	check(r.carriers.carriers.size() == 1, "(fixture) route exists")
	r.carriers.free()
	r.walkers.free()


func test_not_working_waits() -> void:
	print("only active producers get a carrier; one that stops working keeps it inside")
	var r := rig()
	put(r, "storehouse", Vector2i(10, 10))
	var far := put(r, "woodcutter", Vector2i(24, 10))   # 10 tiles from the Storehouse: outside the 6-tile rule
	staff(r, "woodcutter", 1)
	check(not r.economy.is_working(far) and r.economy.jobs.filled(far) == 0, "fixture: the far Woodcutter does not work and has no villager")
	check(r.carriers.carriers.is_empty(), "so it has no carrier")
	var near_cutter := put(r, "woodcutter", Vector2i(16, 10))   # inside the rule
	staff(r, "woodcutter", 2)
	check(r.economy.is_working(near_cutter), "fixture: the near Woodcutter works")
	check(r.carriers.carriers.size() == 1 and r.carriers.carriers[0].src == near_cutter and r.carriers.carriers[0].item == "log", "the near one carries a log")
	var c: Dictionary = r.carriers.carriers[0]
	# The trees hook (later feature): no tree -> not working -> the carrier stays inside.
	r.economy.source_check = func(_info): return false
	check(not r.economy.is_working(near_cutter), "fixture: source_check says no tree: not working")
	c.wait = 0.05
	var left := false
	for i in 400:
		r.carriers.step(c, 0.1)
		left = left or r.carriers.is_outside(c)
	check(not left and c.idx == 0, "40 s later it never left the Woodcutter")
	r.economy.source_check = Callable()
	c.wait = 0.05
	var out := false
	for i in 400:
		r.carriers.step(c, 0.1)
		out = out or r.carriers.is_outside(c)
	check(out, "trees are back (hook cleared): it walks out")
	r.carriers.free()
	r.walkers.free()


func test_production_unchanged() -> void:
	print("production and stock unchanged")
	var a := rig()
	var b := rig()
	for r in [a, b]:
		put(r, "storehouse", Vector2i(20, 20))
		put(r, "farm", Vector2i(26, 20))
		put(r, "woodcutter", Vector2i(18, 25))
		put(r, "quarry", Vector2i(26, 24))
		staff(r, "farmer", 1)
		staff(r, "woodcutter", 1)
		staff(r, "miner", 2)
	# b has its carriers stopped for good; a walks them for a minute
	b.carriers.carriers.clear()
	for i in 600:
		a.economy.tick(0.1)
		b.economy.tick(0.1)
		for c in a.carriers.carriers:
			a.carriers.step(c, 0.1)
	var same := true
	for res in a.economy.resources.ids:
		same = same and near(a.economy.resources.get_amount(res), b.economy.resources.get_amount(res), 0.0001)
	check(a.carriers.carriers.size() == 3, "fixture: 3 carriers walked")
	check(same, "after 60 s the stock is identical with and without carriers")
	check(a.economy.production_rates() == b.economy.production_rates(), "production_rates identical")
	for r in [a, b]:
		r.carriers.free()
		r.walkers.free()


func test_cost() -> void:
	print("frame cost of 8 carriers")
	var r := rig(100)
	put(r, "storehouse", Vector2i(20, 20))
	var n := 0
	for y in range(2, 40, 3):
		for x in [2, 5, 8, 11, 33, 36, 39]:
			if n < 8 and r.model.can_place(Vector2i(x, y), Vector2i(2, 2)):
				put(r, "farm", Vector2i(x, y))
				n += 1
	staff(r, "farmer", n)
	var us := Time.get_ticks_usec()
	var frames_n := 2000
	for i in frames_n:
		for c in r.carriers.carriers:
			r.carriers.step(c, 1.0 / 60.0)
	var per_frame := float(Time.get_ticks_usec() - us) / frames_n
	print("  %d carriers: %.1f us of logic per frame" % [r.carriers.carriers.size(), per_frame])
	check(r.carriers.carriers.size() == 8 and per_frame < 200.0, "8 carriers cost under 200 us of logic per frame (%.1f)" % per_frame)
	r.carriers.free()
	r.walkers.free()


func test_scene() -> void:
	print("in the real scene")
	var main: Node = await new_main()
	main.set_process(false)
	var v = main.view
	check(v.carriers != null, "village mode: the view has a carriers node")
	check(v.carriers.economy == main.economy, "wired to the economy")
	check(v.carriers.get_parent() == v and v.carriers.get_index() > v.walkers.get_index(), "drawn above the walkers")
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 100.0
	check(main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18)) == "", "Keep placed")
	main.economy.jobs.pool = 10
	main.economy.jobs.welcome = false
	var why: String = main.economy.try_place(main.catalog.get_type("storehouse"), Vector2i(21, 22))
	check(why == "", "Storehouse built (%s)" % why)
	main.economy.resources.stock["wood"] = 100.0
	main.economy.resources.stock["food"] = 100.0
	why = main.economy.try_place(main.catalog.get_type("farm"), Vector2i(27, 22))
	check(why == "", "Farm built (%s)" % why)
	main.economy.jobs.set_count("farmer", 1)
	check(v.carriers.carriers.size() == 1 and v.carriers.carriers[0].item == "sack", "a staffed Farm: one carrier with a sack")
	v.animate = true
	for i in 300:
		v.carriers._process(0.1)
	var out := false
	for i in 400:
		v.carriers._process(0.1)
		out = out or v.carriers.is_outside(v.carriers.carriers[0])
	check(out, "it leaves the Farm in the running scene")
	v.carriers.queue_redraw()
	await frames(3)
	v.animate = false
	check(not v.carriers.animate, "freezing the view (screenshots) freezes the carriers too")
	v.animate = true
	main.free()


func test_plain() -> void:
	print("plain game: no carriers, no data")
	check(not cat.get_type("farm").has("carries") and not cat.get_type("woodcutter").has("carries"), "the plain catalog has no carries keys")
	check(not bool(cat.get_type("storehouse").get("depot", false)), "no depot key on the plain Storehouse")
	var main: Node = await new_main()
	main.set_process(false)
	check(main.view.carriers == null, "no carriers node outside village mode")
	main.free()
