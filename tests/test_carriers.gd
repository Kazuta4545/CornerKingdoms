extends "res://tests/test_base.gd"
## Villagers who really carry a log, stone, sack or coin from a Farm, Woodcutter,
## Quarry or Market to the nearest reachable Storehouse and back (village mode):
## goods reach the stock only by carrier (buffer -> load -> walk -> stock), so
## distance, roads and a full Storehouse change the income. One carrier per
## working producer (no cap), gone with the producer or the Storehouse, absent
## and flat production in the plain game, saved and restored mid-trip.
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
	r.economy.carry_cfg = {"load": 5, "buffer_loads": 2, "types": {}}   # fixed numbers: these checks do not follow the tuning in data/carry.json
	r.economy.upkeep_per_worker = {}                                     # nobody eats: stock changes come from deliveries only
	return r


## Economy and carriers for `seconds` of game time (what town.tick does).
func sim(r: Rig, seconds: float) -> void:
	for i in roundi(seconds * 10.0):
		r.economy.tick(0.1)
		r.carriers.tick(0.1)


func food(r: Rig) -> float:
	return r.economy.resources.get_amount("food")


func free_rig(r: Rig) -> void:
	r.carriers.free()
	r.walkers.free()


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
	test_other_doors()
	test_no_cap()
	test_removal()
	test_producer_removed_mid_walk()
	test_replan_keeps_load()
	test_needs_a_worker()
	test_trip()
	test_speed_on_roads()
	test_not_working_waits()
	test_carrying()
	test_cost()
	test_pace()
	await test_scene()
	await test_scene_save()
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
	check(not bool(cat.get_type("house").get("depot", false)), "a House is not")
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


## A Farm's nearest door and a Storehouse's nearest door are each a walled
## pocket: the walkers' rule (doors_of) lets the carrier out of another door.
func test_other_doors() -> void:
	print("best doors walled in as pockets: the carrier uses the next doors")
	var r := rig()
	var depot := put(r, "storehouse", Vector2i(20, 20))
	var farm := put(r, "farm", Vector2i(26, 20))
	# The Farm's west side is its nearest way out; walls make it a dead pocket.
	for p in [Vector2i(24, 19), Vector2i(25, 19), Vector2i(24, 20), Vector2i(24, 21), Vector2i(25, 22), Vector2i(24, 22)]:
		put(r, "wall", p)
	# Same for the Storehouse's east side, toward the Farm.
	for p in [Vector2i(22, 19), Vector2i(23, 19), Vector2i(23, 20), Vector2i(23, 21), Vector2i(22, 22), Vector2i(23, 22)]:
		put(r, "wall", p)
	staff(r, "farmer", 1)
	var why := "no carrier"
	if r.carriers.carriers.size() == 1:
		var c: Dictionary = r.carriers.carriers[0]
		why = "depot %d, from %s" % [c.depot, c.path[0]]
	check(r.carriers.carriers.size() == 1 and r.carriers.carriers[0].depot == depot, "a carrier (%s)" % why)
	check(r.carriers.has_route(farm) and r.economy.carry_note(farm) == "", "the Farm has a route (note \"%s\")" % r.economy.carry_note(farm))
	if r.carriers.carriers.size() == 1:
		var c2: Dictionary = r.carriers.carriers[0]
		var ok := touches(r, c2.path[0], farm) and touches(r, c2.path[c2.path.size() - 1], depot)
		for cell in c2.path:
			ok = ok and r.walkers.is_walkable(cell)
		check(ok, "the route is still door to door, over walkable tiles only (%s .. %s)" % [c2.path[0], c2.path[c2.path.size() - 1]])
		check(c2.path[0] not in [Vector2i(25, 20), Vector2i(25, 21)], "it leaves by a door that is not the dead pocket (%s)" % c2.path[0])
	sim(r, 150.0)
	check(food(r) > 100.0, "it delivers through the open door (%.1f food after 150 s)" % food(r))
	free_rig(r)


## Re-planning (a building elsewhere, a job change, a lost depot) must not lose
## a carried load: the carrier keeps it and its place, or the buffer gets it back.
func test_replan_keeps_load() -> void:
	print("a re-plan keeps the load and the place of a carrier on its way")
	var r := farm_rig(Vector2i(8, 20))
	var farm := r.model.building_at(Vector2i(26, 20))
	var c: Dictionary = r.carriers.carriers[0]
	var guard := 0
	while guard < 2000 and not (c.idx > 6 and r.carriers.has_item(c)):
		sim(r, 0.1)
		guard += 1
	check(c.idx > 6 and c.load > 0.0, "fixture: carrying, %d tiles along (load %.1f)" % [c.idx, c.load])
	var pos: Vector2 = c.pos
	var idx: int = c.idx
	var load: float = c.load
	var was: String = str(c.path)
	put(r, "wall", Vector2i(34, 34))   # a building elsewhere entirely: re-plans
	check(r.carriers.carriers.size() == 1 and r.carriers.carriers[0].src == farm, "still one carrier for the Farm")
	var c1: Dictionary = r.carriers.carriers[0]
	check(c1.pos == pos and c1.idx == idx and near(c1.load, load) and not c1.back and str(c1.path) == was,
		"the same spot (%s -> %s), index %d, load %.1f, same route" % [pos, c1.pos, c1.idx, c1.load])
	sim(r, 0.1)
	check(r.carriers.has_item(c1), "still carrying")
	# A job change takes the farmer away: the load goes back to the Farm's buffer.
	var buf: float = r.economy.buffer_of(farm)
	staff(r, "farmer", 0)
	check(r.carriers.carriers.is_empty(), "no farmer: no carrier")
	check(near(r.economy.buffer_of(farm), buf + c1.load, 0.0001), "the load went back to the Farm's buffer (%.2f -> %.2f)" % [buf, r.economy.buffer_of(farm)])
	staff(r, "farmer", 1)
	check(r.carriers.carriers.size() == 1 and r.carriers.carriers[0].idle and near(r.carriers.carriers[0].load, 0.0), "the farmer is back: a fresh carrier waits inside")
	# On the road again, then its only Storehouse is removed: still nothing lost.
	var c2: Dictionary = r.carriers.carriers[0]
	guard = 0
	while guard < 2000 and not r.carriers.has_item(c2):
		sim(r, 0.1)
		guard += 1
	check(r.carriers.has_item(c2) and c2.load > 0.0, "fixture: out again with a load")
	buf = r.economy.buffer_of(farm)
	r.model.remove_at(Vector2i(8, 20))   # the only depot: the route is truly gone
	check(r.carriers.carriers.is_empty() and not r.carriers.has_route(farm), "no Storehouse: no route, no carrier")
	check(near(r.economy.buffer_of(farm), buf + c2.load, 0.0001), "the load is back in the buffer (%.2f -> %.2f)" % [buf, r.economy.buffer_of(farm)])
	check(r.economy.carry_note(farm) == "No path to a Storehouse", "and the Farm says why")
	put(r, "storehouse", Vector2i(8, 20))
	check(r.carriers.has_route(farm) and r.carriers.carriers.size() == 1, "a Storehouse again: a carrier again")
	sim(r, 200.0)
	check(food(r) > 100.0, "the goods that waited in the buffer are delivered (%.1f food)" % food(r))
	free_rig(r)


func test_no_cap() -> void:
	print("no cap on the logic: every staffed producer has its carrier")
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
	check(r.carriers.carriers.size() == n, "%d staffed farms -> %d carriers (got %d)" % [n, n, r.carriers.carriers.size()])
	free_rig(r)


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


## A producer demolished while its carrier walks with a load in hand: the goods
## are the carrier's, not the building's, so it still delivers them and then
## goes (nothing to go home to). An idle carrier goes with the building; a save
## taken while the orphan walks brings it back with its load; an orphan whose
## depot goes too is dropped.
func test_producer_removed_mid_walk() -> void:
	print("a producer removed mid-walk: the carrier finishes the delivery, then goes")
	var r := farm_rig(Vector2i(8, 20))
	var farm := r.model.building_at(Vector2i(26, 20))
	var c: Dictionary = r.carriers.carriers[0]
	var guard := 0
	while guard < 2000 and not (c.idx > 6 and r.carriers.has_item(c)):
		sim(r, 0.1)
		guard += 1
	check(c.idx > 6 and c.load > 0.0, "fixture: carrying, %d tiles along (load %.1f)" % [c.idx, c.load])
	var load: float = c.load
	var before := food(r)
	r.model.remove_at(Vector2i(26, 20))
	check(r.model.building_at(Vector2i(26, 20)) == GridModelScript.NO_BUILDING, "(fixture) the Farm is gone")
	check(r.carriers.carriers.size() == 1 and bool(r.carriers.carriers[0].get("orphan", false)),
		"the carrier with a load in hand keeps walking (%d)" % r.carriers.carriers.size())
	var st: Dictionary = roundtrip(r.carriers.save_state())
	check(SaveGame._carry_ok(st), "a save taken while the orphan walks passes the save check")
	guard = 0
	while guard < 600 and not r.carriers.carriers.is_empty():
		sim(r, 0.1)
		guard += 1
	check(r.carriers.carriers.is_empty(), "once delivered it is gone (no producer to go home to)")
	check(near(food(r) - before, load, 0.001), "the stock gained the whole load (+%.2f of %.2f)" % [food(r) - before, load])
	# an idle carrier (nothing in hand) simply goes with the building
	var q := farm_rig(Vector2i(8, 20))
	check(q.carriers.carriers.size() == 1 and bool(q.carriers.carriers[0].idle), "fixture: a fresh carrier waits inside")
	q.model.remove_at(Vector2i(26, 20))
	check(q.carriers.carriers.is_empty(), "an idle carrier goes with its producer")
	free_rig(q)
	# removing the depot too: the orphan has nowhere to go and is dropped
	var p := farm_rig(Vector2i(8, 20))
	var pc: Dictionary = p.carriers.carriers[0]
	guard = 0
	while guard < 2000 and not (pc.idx > 6 and p.carriers.has_item(pc)):
		sim(p, 0.1)
		guard += 1
	check(p.carriers.has_item(pc) and pc.load > 0.0, "fixture: carrying")
	p.model.remove_at(Vector2i(26, 20))
	check(p.carriers.carriers.size() == 1, "fixture: the orphan walks on")
	p.model.remove_at(Vector2i(8, 20))
	check(p.carriers.carriers.is_empty(), "depot gone too: the orphan is dropped")
	free_rig(p)
	# saved while orphaned: a fresh rig with only the Storehouse restores it
	var b := rig()
	put(b, "storehouse", Vector2i(8, 20))
	check(b.carriers.carriers.is_empty(), "(fixture) no producer, no carrier before loading")
	b.carriers.load_state(st)
	var bc: Dictionary = b.carriers.carriers[0] if b.carriers.carriers.size() == 1 else {}
	check(not bc.is_empty() and bool(bc.get("orphan", false)) and near(bc.load, load, 0.001) and bc.item == "sack" and bc.res == "food",
		"loaded: the orphan is back on its way with its load (%.1f)" % float(bc.get("load", 0.0)))
	var b_before := food(b)
	guard = 0
	while guard < 600 and not b.carriers.carriers.is_empty():
		sim(b, 0.1)
		guard += 1
	check(b.carriers.carriers.is_empty() and near(food(b) - b_before, load, 0.001),
		"the loaded orphan delivers the whole load too (+%.2f of %.2f)" % [food(b) - b_before, load])
	free_rig(r)
	free_rig(b)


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
		r.economy.tick(0.1)   # the farm fills its buffer, the carrier waits for a full load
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
	d.idle = false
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
	var far := put(r, "woodcutter", Vector2i(24, 10))   # far from the Storehouse: no rule stops it any more
	staff(r, "woodcutter", 1)
	check(r.economy.is_working(far) and r.economy.jobs.filled(far) == 1, "fixture: a Woodcutter far from the Storehouse works")
	check(r.carriers.carriers.size() == 1 and int(r.carriers.carriers[0].src) == far,
		"so it gets a carrier of its own (the walk is just longer)")
	# The trees hook is the only rule left: no tree -> not working -> no carrier.
	r.economy.source_check = func(_info): return false
	staff(r, "woodcutter", 2)
	check(not r.economy.is_working(far) and r.economy.jobs.filled(far) == 0, "fixture: source_check says no tree: not working")
	check(r.carriers.carriers.is_empty(), "and it loses its carrier")
	var near_cutter := put(r, "woodcutter", Vector2i(16, 10))
	r.economy.source_check = Callable()
	staff(r, "woodcutter", 2)
	check(r.economy.is_working(near_cutter), "fixture: the new Woodcutter works (a tree within 3)")
	check(r.carriers.carriers.size() == 2, "both Woodcutters carry a log (%d)" % r.carriers.carriers.size())
	var c: Dictionary = {}
	for k in r.carriers.carriers:
		if int(k.src) == near_cutter:
			c = k
	check(not c.is_empty() and c.item == "log", "one of them is the new one, carrying a log")
	if c.is_empty():
		r.carriers.free()
		r.walkers.free()
		return
	# No tree again: the carrier stays inside.
	r.economy.source_check = func(_info): return false
	check(not r.economy.is_working(near_cutter), "fixture: source_check says no tree: not working")
	c.wait = 0.05
	var left := false
	for i in 400:
		r.economy.tick(0.1)   # not working: its buffer stays empty, so there is nothing to carry
		r.carriers.step(c, 0.1)
		left = left or r.carriers.is_outside(c)
	check(not left and c.idx == 0, "40 s later it never left the Woodcutter")
	r.economy.source_check = Callable()
	c.wait = 0.05
	var out := false
	for i in 400:
		r.economy.tick(0.1)
		r.carriers.step(c, 0.1)
		out = out or r.carriers.is_outside(c)
	check(out, "trees are back (hook cleared): the buffer fills and it walks out")
	r.carriers.free()
	r.walkers.free()


## The rules of real carrying (j: Jamie's "distance matters").
func test_carrying() -> void:
	test_no_gain_before_delivery()
	test_distance_and_roads()
	test_no_path()
	test_waiting_and_full_stock()
	test_save_mid_trip()
	test_old_mode()


func farm_rig(depot_at: Vector2i) -> Rig:
	var r := rig()
	put(r, "storehouse", depot_at)
	put(r, "farm", Vector2i(26, 20))
	staff(r, "farmer", 1)
	return r


func test_no_gain_before_delivery() -> void:
	print("no stock gain before the first delivery; a delivery adds exactly one load")
	var r := farm_rig(Vector2i(20, 20))
	var farm := r.model.building_at(Vector2i(26, 20))
	var gains: Array = []
	var t := 0.0
	var first := -1.0
	while t < 120.0:
		var before := food(r)
		sim(r, 0.1)
		t += 0.1
		if food(r) - before > 0.00001:
			gains.append(food(r) - before)
			if first < 0.0:
				first = t
	check(first > 10.0 + CarriersScript.LOAD_SECONDS, "first gain only after the buffer filled (10 s) and the load was taken: %.1f s" % first)
	check(gains.size() >= 3, "then a load every trip: %d deliveries in 2 minutes" % gains.size())
	var exact := not gains.is_empty()
	for g in gains:
		exact = exact and near(g, 5.0, 0.001)
	check(exact, "every delivery is exactly one load (5): %s" % str(gains.slice(0, 4)))
	check(r.economy.buffers.get(farm, 0.0) <= 10.0001, "the buffer never passes buffer_loads x load (10)")
	var z := rig()
	var f2 := put(z, "farm", Vector2i(26, 20))
	staff(z, "farmer", 1)
	check(z.economy.production_rates().get("food", 0.0) > 0.0 and f2 >= 0, "(with no Storehouse the farm still counts as working)")
	free_rig(z)
	free_rig(r)


func test_distance_and_roads() -> void:
	print("a farther Storehouse gives less per minute; a road speeds it up")
	var near_r := farm_rig(Vector2i(20, 20))
	var far_r := farm_rig(Vector2i(2, 20))
	sim(near_r, 300.0)
	sim(far_r, 300.0)
	var gain_near := food(near_r) - 100.0
	var gain_far := food(far_r) - 100.0
	print("  near %.0f, far %.0f food in 5 minutes" % [gain_near, gain_far])
	check(gain_far > 0.0 and gain_near > gain_far * 1.5, "near Storehouse %.0f vs far %.0f in 5 minutes" % [gain_near, gain_far])
	var grass := farm_rig(Vector2i(8, 20))
	var road := farm_rig(Vector2i(8, 20))
	for x in range(12, 28):
		put(road, "road", Vector2i(x, 22))
	road.walkers.replan()
	sim(grass, 300.0)
	sim(road, 300.0)
	var gain_grass := food(grass) - 100.0
	var gain_road := food(road) - 100.0
	print("  grass %.0f, road %.0f food in 5 minutes" % [gain_grass, gain_road])
	check(gain_grass > 0.0 and gain_road > gain_grass * 1.3, "a road on the way: %.0f vs %.0f on grass" % [gain_road, gain_grass])
	for r in [near_r, far_r, grass, road]:
		free_rig(r)


func test_no_path() -> void:
	print("no way to a Storehouse: the buffer fills, the producer pauses, the status says so")
	var r := farm_rig(Vector2i(20, 20))
	var farm := r.model.building_at(Vector2i(26, 20))
	var walls: Array[int] = []
	for y in range(19, 23):
		for x in range(25, 29):
			if not (x in [26, 27] and y in [20, 21]):
				walls.append(put(r, "wall", Vector2i(x, y)))
	check(r.carriers.carriers.is_empty() and not r.carriers.has_route(farm), "walled in: no carrier, no route")
	check(r.economy.carry_note(farm) == "No path to a Storehouse", "the problem is shown at once, before the buffer is even full")
	sim(r, 60.0)
	check(near(food(r), 100.0, 0.0001), "60 s later the stock never moved")
	check(near(r.economy.buffer_of(farm), 10.0, 0.0001), "the buffer is full (10)")
	check(r.economy.production_rates().get("food", 0.0) == 0.0, "the full farm is paused: it makes nothing")
	check(r.economy.carry_note(farm) == "No path to a Storehouse", "the message: \"%s\"" % r.economy.carry_note(farm))
	check(r.economy.building_status(farm).contains("No path to a Storehouse"), "the building's status line says it too")
	r.model.remove_at(Vector2i(25, 21))   # a gap
	check(r.carriers.has_route(farm) and r.carriers.carriers.size() == 1, "a gap in the wall: a carrier is back")
	sim(r, 60.0)
	check(food(r) > 100.0 and r.economy.carry_note(farm) == "", "it delivers again and the message is gone")
	free_rig(r)


func test_waiting_and_full_stock() -> void:
	print("a busy carrier: \"Waiting for a carrier\"; a full stock makes it wait at the depot")
	var r := farm_rig(Vector2i(2, 20))   # far: the farm out-produces its carrier
	var farm := r.model.building_at(Vector2i(26, 20))
	var seen := false
	var over := false
	for i in 600:
		sim(r, 0.5)
		seen = seen or r.economy.carry_note(farm) == "Waiting for a carrier"
		over = over or r.economy.buffer_of(farm) > 10.0001
	check(seen, "a full buffer with a carrier on the road says \"Waiting for a carrier\"")
	check(not over, "the buffer never goes over its cap")
	free_rig(r)
	var q := farm_rig(Vector2i(20, 20))
	q.economy.resources.caps["food"] = 100.0   # the stock is 100: full
	sim(q, 80.0)
	var c: Dictionary = q.carriers.carriers[0]
	check(c.halt and q.carriers.has_item(c) and near(c.load, 5.0, 0.001), "the stock is full: the carrier stands at the depot with its load")
	check(near(food(q), 100.0, 0.0001), "and the stock did not move")
	q.economy.resources.caps["food"] = 1000.0
	sim(q, 0.2)
	check(not c.halt and near(food(q), 105.0, 0.001), "room again: it delivers at once (%.2f)" % food(q))
	free_rig(q)
	var p := farm_rig(Vector2i(20, 20))
	p.economy.resources.caps["food"] = 102.0   # room for 2 of the 5
	sim(p, 60.0)
	var pc: Dictionary = p.carriers.carriers[0]
	check(near(food(p), 102.0, 0.0001) and near(pc.load, 3.0, 0.001) and pc.halt, "room for 2: it delivers 2 and keeps 3 (nothing is lost)")
	free_rig(p)


func roundtrip(st: Dictionary) -> Dictionary:
	return JSON.to_native(JSON.parse_string(JSON.stringify(JSON.from_native(st))))


func test_save_mid_trip() -> void:
	print("save round-trip in the middle of a trip")
	var a := farm_rig(Vector2i(8, 20))
	var farm := a.model.building_at(Vector2i(26, 20))
	var t := 0.0
	while t < 60.0 and not (a.carriers.carriers[0].idx > 4 and a.carriers.has_item(a.carriers.carriers[0])):
		sim(a, 0.1)
		t += 0.1
	var ca: Dictionary = a.carriers.carriers[0]
	check(a.carriers.has_item(ca) and ca.idx > 4 and ca.load > 0.0, "fixture: carrying, well on the way (idx %d, load %.1f)" % [ca.idx, ca.load])
	var st: Dictionary = roundtrip(a.carriers.save_state())
	check(SaveGame._carry_ok(st), "the saved shape passes the save check")
	check(not SaveGame._carry_ok({"buffers": {1: "x"}, "carriers": []}) and not SaveGame._carry_ok({"carriers": [{"src": 1}]}), "a broken one does not")
	var b := farm_rig(Vector2i(8, 20))
	b.economy.resources.stock = a.economy.resources.stock.duplicate()
	b.carriers.load_state(st)
	var cb: Dictionary = b.carriers.carriers[0]
	check(cb.idx == ca.idx and cb.pos.distance_to(ca.pos) < 0.01 and cb.back == ca.back and near(cb.load, ca.load) and near(cb.wait, ca.wait) and cb.idle == ca.idle,
		"the carrier comes back where it was (idx %d, load %.1f)" % [cb.idx, cb.load])
	check(near(b.economy.buffer_of(farm), a.economy.buffer_of(farm), 0.0001), "and so does the buffer")
	sim(a, 90.0)
	sim(b, 90.0)
	check(near(food(a), food(b), 0.001) and food(a) > 100.0, "90 s later both have the same stock (%.2f / %.2f)" % [food(a), food(b)])
	# an older save has no \"carry\": empty buffers and a carrier at its producer
	b.carriers.load_state({})
	check(b.economy.buffers.is_empty() and b.carriers.carriers.size() == 1 and b.carriers.carriers[0].idle and b.carriers.carriers[0].load == 0.0,
		"no carry key (an older save): empty buffers, a fresh carrier at the producer")
	free_rig(a)
	free_rig(b)


func test_old_mode() -> void:
	print("old (non-village) mode: production goes straight to the stock")
	var model := GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	var e := EconomyScript.new(model, cat)
	e.upkeep_per_worker = {}
	for res in e.resources.ids:
		e.resources.caps.erase(res)
	check(not e.hauling() and e.hauler == null, "no hauler: not hauling")
	model.place("farm", Vector2i(26, 20), cat.get_type("farm").size)
	var before := e.resources.get_amount("food")
	e.tick(10.0)
	check(near(e.resources.get_amount("food") - before, 5.0, 0.0001), "a Farm adds 0.5/s straight to the stock (+%.2f in 10 s)" % (e.resources.get_amount("food") - before))
	check(e.buffers.is_empty() and e.carry_note(model.building_at(Vector2i(26, 20))) == "", "no buffers, no carry message")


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
	check(main.settings.path != "user://settings.cfg",
		"the real scene runs on a test settings file, not the player's (%s)" % main.settings.path)
	var v = main.view
	check(v.carriers != null, "village mode: the view has a carriers node")
	check(v.carriers.economy == main.economy, "wired to the economy")
	check(v.carriers.get_parent() == v and v.carriers.get_index() > v.walkers.get_index(), "drawn above the walkers")
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 100.0
	check(main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 38)) == "", "Keep placed")
	main.economy.jobs.pool = 10
	main.economy.jobs.welcome = false
	var why: String = main.economy.try_place(main.catalog.get_type("storehouse"), Vector2i(21, 42))
	check(why == "", "Storehouse built (%s)" % why)
	main.economy.resources.stock["wood"] = 100.0
	main.economy.resources.stock["food"] = 100.0
	why = main.economy.try_place(main.catalog.get_type("farm"), Vector2i(27, 42))
	check(why == "", "Farm built (%s)" % why)
	main.economy.jobs.set_count("farmer", 1)
	check(v.carriers.carriers.size() == 1 and v.carriers.carriers[0].item == "sack", "a staffed Farm: one carrier with a sack")
	check(main.economy.hauler == v.carriers and main.economy.hauling(), "the economy hauls through it")
	v.animate = true
	var out := false
	for i in 700:
		main.town.tick(0.1)   # town.tick steps the economy and then the carriers
		out = out or v.carriers.is_outside(v.carriers.carriers[0])
	check(out, "it leaves the Farm in the running scene (the town's tick moves it)")
	v.carriers._process(0.1)
	v.carriers.queue_redraw()
	await frames(3)
	v.animate = false
	check(not v.carriers.animate, "freezing the view (screenshots) freezes the carriers too")
	v.animate = true
	main.free()


const SAVE_FILE := "user://test_carriers_save.json"


## Write `st` as a save file of `version` and read it back like a Load does.
func save_roundtrip(st: Dictionary, version: int) -> Dictionary:
	var f := FileAccess.open(SAVE_FILE, FileAccess.WRITE)
	f.store_string(JSON.stringify({"game": "Corner Kingdoms", "version": version, "saved_at": "2026-12-06 12:00:00",
		"play_time": 5.0, "state": JSON.from_native(st)}))
	f.close()
	return SaveGame.read(SAVE_FILE)


func carry_main() -> Node:
	var main: Node = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	return main


func test_scene_save() -> void:
	print("the real game saves buffers and carriers (version 10) and an older save still loads")
	check(SaveGame.VERSION >= 10, "save version 10 or later (10 brought carrying)")
	var main: Node = await carry_main()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 100.0
	main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 38))
	main.economy.jobs.pool = 10
	main.economy.jobs.welcome = false
	check(main.economy.try_place(main.catalog.get_type("storehouse"), Vector2i(21, 42)) == "", "Storehouse built")
	main.economy.resources.stock["wood"] = 100.0
	check(main.economy.try_place(main.catalog.get_type("farm"), Vector2i(27, 42)) == "", "Farm built")
	main.economy.jobs.set_count("farmer", 1)
	var farm: int = main.model.building_at(Vector2i(27, 42))
	var guard := 0
	while guard < 3000 and not (main.view.carriers.carriers[0].idx >= 1 and main.view.carriers.has_item(main.view.carriers.carriers[0])):
		main.town.tick(0.1)
		guard += 1
	var st: Dictionary = main.collect_state()
	check(st.has("carry") and st.carry.carriers.size() == 1, "the state has a carry key with the Farm's carrier")
	var buf: float = main.economy.buffer_of(farm)
	var cs: Dictionary = main.view.carriers.carriers[0]
	check(main.view.carriers.has_item(cs) and cs.idx >= 1 and cs.load > 0.0, "fixture: saved in the middle of a trip (idx %d, load %.1f, buffer %.2f)" % [cs.idx, cs.load, buf])
	var want := [cs.back, cs.idle, snappedf(cs.load, 0.001)]
	var r1 := save_roundtrip(st, SaveGame.VERSION)
	check(r1.ok and r1.version == SaveGame.VERSION, "reads back as the current version (%s)" % r1.get("error", ""))
	main.free()
	SaveGame.pending = {"state": r1.state, "label": "Loaded save (test)", "scale": 1}
	var m2: Node = await carry_main()
	await frames(2)
	var farm2: int = m2.model.building_at(Vector2i(27, 42))
	var c2: Dictionary = m2.view.carriers.carriers[0] if m2.view.carriers.carriers.size() == 1 else {}
	# (new_main lets the scene run 2 real frames before a test can stop it, so a little time has passed: allow 0.5 s of farming)
	var grown: float = m2.economy.buffer_of(farm2) - buf
	check(not c2.is_empty() and farm2 == farm and grown >= -0.001 and grown <= 0.25, "loaded: same Farm, buffer %.2f (saved %.2f)" % [m2.economy.buffer_of(farm2), buf])
	check(not c2.is_empty() and [c2.back, c2.idle, snappedf(c2.load, 0.001)] == want and c2.idx >= cs.idx and c2.idx <= cs.idx + 3, "loaded: the carrier is on the way with its load %s (idx %d, saved at %d)" % [str(want), c2.get("idx", -1), cs.idx])
	var old: Dictionary = st.duplicate(true)
	old.erase("carry")
	m2.free()
	var r9 := save_roundtrip(old, 9)
	check(r9.ok and r9.version == 9, "a version 9 file (no carry key) is accepted (%s)" % r9.get("error", ""))
	SaveGame.pending = {"state": r9.state, "label": "Loaded save (test)", "scale": 1}
	var m3: Node = await carry_main()
	await frames(2)
	check(m3.economy.buffer_of(farm) < 0.25 and m3.view.carriers.carriers.size() == 1 and m3.view.carriers.carriers[0].idle and m3.view.carriers.carriers[0].load == 0.0,
		"old save: empty buffer (%.2f: only the 2 start-up frames), the carrier waits idle at its Farm" % m3.economy.buffer_of(farm))
	m3.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


func test_plain() -> void:
	print("plain game: no carriers, no data")
	check(not cat.get_type("farm").has("carries") and not cat.get_type("woodcutter").has("carries"), "the plain catalog has no carries keys")
	check(not bool(cat.get_type("storehouse").get("depot", false)), "no depot key on the plain Storehouse")
	var main: Node = await new_main()
	main.set_process(false)
	check(main.view.carriers == null, "no carriers node outside village mode")
	check(not main.economy.hauling() and main.economy.hauler == null, "and the economy is not hauling (flat production)")
	main.free()


# --- the pace: one carrier's round trip --------------------------------------

## What one carrier's round trip takes (game seconds) in THIS rig: a Farm at
## (26,20) with one farmer, a load of 5, plenty of stock, the economy and the
## carrier stepped at 60 Hz as town.tick does, a Storehouse whose route is 4,
## 12 or 22 tiles long. Measured 2026-12-14; the numbers are deterministic (a
## manual clock, no frames). tests/probe_carry_pace.gd printed the same shape:
## 12 tiles a drop every 22.1 s (13 drops in 5 minutes), 22 tiles every 39.9 s
## (7 drops), and at 4 tiles the farm's fill (10 s for one load) sets the pace,
## so the carrier keeps up (29 drops).
## Nothing else here pins a carrier's pace: the other checks are comparative
## (near beats far, a road beats grass) or read CarriersScript.WALK_SPEED itself,
## so a slower walk, a longer load or drop, or a different route would pass them
## all. A deliberate pacing change updates the table; an accident fails here.
const CARRY_PACE := {
	4: {"gap": 10.0, "drops": 29},    # the buffer's fill: the carrier is never the limit
	12: {"gap": 22.1, "drops": 13},
	22: {"gap": 39.9, "drops": 7},
}
## Every gap above may move by this share before the pace has really changed.
const CARRY_PACE_TOLERANCE := 0.03
## carriers.gd WALK_SPEED (px per second on grass): the walking half of the pace.
const CARRY_WALK_SPEED := 18.0


func test_pace() -> void:
	print("the pace: one carrier's round trip stays where it was measured")
	check(near(CarriersScript.WALK_SPEED, CARRY_WALK_SPEED, 0.001),
		"the carrier still walks at %.0f px/s on grass (%.1f)" % [CARRY_WALK_SPEED, CarriersScript.WALK_SPEED])
	for tiles in [4, 12, 22]:
		_measure_carry(int(tiles))


## A fresh rig, a Farm at (26,20) and a Storehouse whose route is `tiles` long,
## one farmer; 5 minutes at 60 Hz. Checks the route, the drops, the gap between
## them, that a round trip walks the ground of two ways, and that the walking
## half is that ground at the pinned speed; where the trip is longer than the
## farm's fill, that the gap is that walk plus the load and the drop.
func _measure_carry(tiles: int) -> void:
	var r := rig()
	put(r, "storehouse", Vector2i(26 - tiles - 2, 20))
	put(r, "farm", Vector2i(26, 20))
	staff(r, "farmer", 1)
	if r.carriers.carriers.size() != 1:
		check(false, "(fixture) %d tiles: one carrier (got %d)" % [tiles, r.carriers.carriers.size()])
		free_rig(r)
		return
	var c: Dictionary = r.carriers.carriers[0]
	check(c.path.size() == tiles, "%d tiles: a %d-tile route (got %d)" % [tiles, tiles, c.path.size()])
	var step := 1.0 / 60.0
	var t := 0.0
	var was_food := food(r)
	var outside := 0.0
	var snaps: Array = []   # {t, walked, outside} at every delivery
	while t < 300.0:
		var out_before: bool = r.carriers.is_outside(c)
		r.economy.tick(step)
		r.carriers.step(c, step)
		t += step
		if out_before:
			outside += step
		if food(r) > was_food + 0.00001:
			was_food = food(r)
			snaps.append({"t": t, "walked": float(c.walked), "outside": outside})
	var want: Dictionary = CARRY_PACE[tiles]
	check(snaps.size() == int(want.drops), "%d tiles: %d drops in 5 minutes (%d)" % [tiles, int(want.drops), snaps.size()])
	var gap_sum := 0.0
	var walked_ok := true
	var walked_last := -1.0
	var walk_time_ok := true
	var walk_time_last := 0.0
	for i in range(1, snaps.size()):
		var w: float = float(snaps[i].walked) - float(snaps[i - 1].walked)
		var o: float = float(snaps[i].outside) - float(snaps[i - 1].outside)
		gap_sum += float(snaps[i].t) - float(snaps[i - 1].t)
		# float32 positions: a way is 16 px to within ~1e-4 over a 5-minute walk
		walked_ok = walked_ok and near(w, 2.0 * float(tiles - 1) * 16.0, 0.05)
		if walked_last < 0.0 or absf(w - 2.0 * float(tiles - 1) * 16.0) > absf(walked_last - 2.0 * float(tiles - 1) * 16.0):
			walked_last = w   # the trip that is furthest off, for the message
		# A tick's remainder can be lost at each arrival of the trip (the way out, the way back).
		walk_time_ok = walk_time_ok and absf(o - w / CARRY_WALK_SPEED) <= 2.0 / 60.0 + 0.01
		if absf(o - w / CARRY_WALK_SPEED) > absf(walk_time_last):
			walk_time_last = o - w / CARRY_WALK_SPEED
	var mean := gap_sum / maxf(1.0, float(snaps.size() - 1))
	var base: float = float(want.gap)
	print("  %d tiles: a drop every %.2f s, %d in 5 minutes" % [tiles, mean, snaps.size()])
	check(absf(mean - base) <= base * CARRY_PACE_TOLERANCE,
		"%d tiles: a drop every %.1f s, as measured, within %d%% (%.2f s)" % [tiles, base, int(CARRY_PACE_TOLERANCE * 100.0), mean])
	check(walked_ok, "%d tiles: a round trip walks two ways of %d tiles (%.0f px, got %.1f)" % [tiles, tiles - 1, 2.0 * float(tiles - 1) * 16.0, walked_last])
	check(walk_time_ok, "%d tiles: the walking half is that ground at %.0f px/s (%.1f px, off by %.3f s)" % [tiles, CARRY_WALK_SPEED, walked_last, walk_time_last])
	var trip_s := 2.0 * float(tiles - 1) * 16.0 / CARRY_WALK_SPEED
	var ready := trip_s + CarriersScript.LOAD_SECONDS + CarriersScript.DROP_SECONDS
	if ready > base:   # the trip, not the farm's fill, sets the gap
		check(absf(mean - ready) <= 0.1,
			"%d tiles: the gap is the walk %.2f s plus the load %.1f s and the drop %.1f s (%.2f s)" % [tiles, trip_s, CarriersScript.LOAD_SECONDS, CarriersScript.DROP_SECONDS, mean])
	free_rig(r)
