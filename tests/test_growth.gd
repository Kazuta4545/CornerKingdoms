extends "res://tests/test_base.gd"
## Population growth and shrink (jobs.gd tick), headless:
##   godot --headless --path . -s res://tests/test_growth.gd
## New villagers arrive over time (House room + Food surplus + the
## impressiveness gate) and start idle. People leave one at a time when Houses
## are short, when Food is out, or when a job group stays very unhappy.

const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const EconomyScript := preload("res://scripts/economy.gd")

var cat: BuildingCatalog
var arrivals := 0
var leavers: Array = []


func t(id: String) -> Dictionary:
	return cat.get_type(id)


## A city with `room` free places, a Farm and `pool` villagers, one farming.
func city(pool: int, room: int, farmer := true) -> Economy:
	var m := GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	var e: Economy = EconomyScript.new(m, cat)
	e.base_population = pool + room
	e.resources.add("food", 80.0)
	e.resources.add("wood", 200.0)
	e.jobs = Jobs.new(m, cat)
	e.jobs.founded = true
	e.jobs.pool = pool
	if e.try_place(t("farm"), Vector2i(2, 2)) != "":
		check(false, "city(): farm placed")
	if farmer and pool > 0:
		e.jobs.set_count("farmer", 1)
	arrivals = 0
	leavers = []
	e.jobs.arrived.connect(func(): arrivals += 1)
	e.jobs.left.connect(func(why): leavers.append(why))
	return e


func run(e: Economy, seconds: float) -> void:
	for i in int(seconds * 10.0):
		e.tick(0.1)


func _initialize() -> void:
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	test_arrival()
	test_arrival_gates()
	test_overcrowd()
	test_hunger()
	test_unhappy()
	test_never_instant()
	finish("growth tests")


func test_arrival() -> void:
	print("arrival")
	var e := city(1, 10)
	check(e.jobs.arrive_seconds == 20.0, "data: one villager per 20 s at speed 1")
	run(e, 19.0)
	check(e.jobs.pool == 1 and arrivals == 0, "nobody before 20 s")
	run(e, 2.0)
	check(e.jobs.pool == 2 and arrivals == 1, "one villager after 20 s")
	check(e.jobs.idle() == 1, "the newcomer is idle")
	run(e, 40.0)
	check(e.jobs.pool == 4 and arrivals == 3, "then one every 20 s (pool %d)" % e.jobs.pool)
	var f := city(1, 10)
	f.jobs.speed = 2.0
	run(f, 21.0)
	check(f.jobs.pool == 3, "speed 2 (impressiveness) = twice as fast (pool %d)" % f.jobs.pool)


func test_arrival_gates() -> void:
	print("what stops arrivals")
	var e := city(1, 0)
	run(e, 45.0)
	check(e.jobs.pool == 1, "no free House room: nobody comes")
	e = city(1, 10)
	e.jobs.welcome = false
	run(e, 45.0)
	check(e.jobs.pool == 1, "not impressive enough (welcome false): nobody comes")
	e = city(1, 10)
	e.jobs.cap = 1
	run(e, 45.0)
	check(e.jobs.pool == 1, "the level's villager cap reached: nobody comes")
	e = city(1, 10, false)
	run(e, 45.0)
	check(e.jobs.pool == 1, "no Food income (nobody farming): nobody comes")
	e = city(1, 10)
	e.resources.stock["food"] = 5.0
	e.jobs.set_count("farmer", 0)
	run(e, 45.0)
	check(e.jobs.pool == 1, "Food below the minimum and no surplus: nobody comes")
	e = city(1, 10)
	e.soldiers = 10   # soldiers fill the Houses too
	run(e, 45.0)
	check(e.jobs.pool == 1, "soldiers use up the House room")
	e = city(1, 10)
	e.reserved = 10
	run(e, 45.0)
	check(e.jobs.pool == 1, "so does room held for the Barracks queue")
	# Progress is kept while a gate is shut and not lost.
	e = city(1, 10)
	run(e, 15.0)
	e.jobs.welcome = false
	run(e, 30.0)
	check(e.jobs.pool == 1, "gate closed for 30 s")
	e.jobs.welcome = true
	run(e, 6.0)
	check(e.jobs.pool == 2, "progress was kept: arrives 5 s after the gate opens (pool %d)" % e.jobs.pool)


func test_overcrowd() -> void:
	print("lost Houses")
	var e := city(6, 0)   # 6 people, room for 6
	e.jobs.welcome = false
	run(e, 30.0)
	check(e.jobs.pool == 6 and leavers.is_empty(), "exactly full: nobody leaves")
	e.base_population = 3   # three places lost
	run(e, 19.0)
	check(e.jobs.pool == 6, "nobody leaves at once")
	run(e, 2.0)
	check(e.jobs.pool == 5 and leavers == ["homeless"], "one leaves after 20 s")
	check(e.jobs.idle() == 4 and e.jobs.count("farmer") == 1, "idle people go first")
	run(e, 40.0)
	check(e.jobs.pool == 3, "one more every 20 s until the Houses fit (pool %d)" % e.jobs.pool)
	run(e, 60.0)
	check(e.jobs.pool == 3, "then it stops")
	# With nobody idle, the biggest group loses people.
	var f := city(3, 0)
	f.jobs.welcome = false
	place_quarry(f)
	f.jobs.set_count("miner", 2)
	check(f.jobs.idle() == 0 and f.jobs.count("miner") == 2, "setup: 1 farmer, 2 miners, none idle")
	f.base_population = 2
	run(f, 21.0)
	check(f.jobs.count("miner") == 1 and f.jobs.count("farmer") == 1, "the biggest job group loses the person")
	# Soldiers never leave, even when they are the reason for the crowding.
	var g := city(2, 0)
	g.jobs.welcome = false
	g.soldiers = 5
	run(g, 100.0)
	check(g.soldiers == 5 and g.jobs.pool == 0, "villagers go, soldiers stay (pool %d)" % g.jobs.pool)


func place_quarry(e: Economy) -> void:
	check(e.try_place(t("quarry"), Vector2i(8, 2)) == "", "quarry placed")


func test_hunger() -> void:
	print("starvation")
	var e := city(5, 10, false)
	e.jobs.welcome = false
	e.resources.stock["food"] = 0.0
	run(e, 9.0)
	check(e.jobs.pool == 5, "no deaths in the first 9 s")
	run(e, 2.0)
	check(e.jobs.pool == 4 and leavers == ["hungry"], "one leaves after 10 s without food")
	run(e, 14.0)
	check(e.jobs.pool == 4, "the next one not before 15 s later")
	run(e, 2.0)
	check(e.jobs.pool == 3, "then one per 15 s (pool %d)" % e.jobs.pool)
	# A farmer stops it: Food comes back, the timer resets.
	e.jobs.set_count("farmer", 1)
	run(e, 30.0)
	check(e.jobs.pool == 3 and e.resources.get_amount("food") > 0.0, "a working farm stops the dying (pool %d)" % e.jobs.pool)
	# Hungry but a farm is already feeding everybody: no one dies.
	var f := city(5, 10)
	f.jobs.welcome = false
	f.resources.stock["food"] = 0.0
	run(f, 40.0)
	check(f.jobs.pool == 5, "food coming in: nobody dies")


func test_unhappy() -> void:
	print("unhappy groups")
	var e := city(4, 10)
	e.jobs.welcome = false
	e.jobs.mood = {"farmer": 100.0, "idle": 10.0}
	run(e, 59.0)
	check(e.jobs.pool == 4, "no one leaves before a minute")
	run(e, 2.0)
	check(e.jobs.pool == 3 and leavers == ["unhappy"], "after 60 s one of the unhappy group leaves")
	check(e.jobs.count("farmer") == 1 and e.jobs.idle() == 2, "from the unhappy group (idle), not the farmer")
	run(e, 28.0)
	check(e.jobs.pool == 3, "next one 30 s after the first, not sooner")
	run(e, 3.0)
	check(e.jobs.pool == 2, "then one every 30 s (pool %d)" % e.jobs.pool)
	e.jobs.mood["idle"] = 40.0
	run(e, 120.0)
	check(e.jobs.pool == 2, "mood back above the line: nobody else leaves")
	var f := city(3, 10)
	f.jobs.welcome = false
	f.jobs.mood = {"idle": 10.0}
	run(f, 50.0)
	f.jobs.mood = {"idle": 50.0}
	run(f, 20.0)
	f.jobs.mood = {"idle": 10.0}
	run(f, 50.0)
	check(f.jobs.pool == 3, "the timer restarts when the mood recovers in between")


func test_never_instant() -> void:
	print("never all at once")
	var e := city(20, 0, false)
	e.jobs.welcome = false
	e.base_population = 0
	e.resources.stock["food"] = 0.0
	e.jobs.mood = {"idle": 0.0}
	e.tick(0.1)
	check(e.jobs.pool == 20, "20 people, no Houses, no Food, mood 0: still 20 after one frame")
	run(e, 30.0)
	check(e.jobs.pool >= 14, "after 30 s most are still there (pool %d)" % e.jobs.pool)
	check(e.jobs.pool < 20, "but they do start to leave (pool %d)" % e.jobs.pool)
