extends "res://tests/test_base.gd"
## Villager pool and jobs (scripts/jobs.gd + the economy hooks), headless:
##   godot --headless --path . -s res://tests/test_jobs.gd
## Plain Economy objects with a Jobs attached (no main scene), real data.
## The equal-to-legacy check is the main one: the same buildings with every
## slot filled must give exactly the stock the old fixed-worker economy gives.

const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const EconomyScript := preload("res://scripts/economy.gd")

var cat: BuildingCatalog


func t(id: String) -> Dictionary:
	return cat.get_type(id)


## A city with base population 40 (no Houses needed) and optionally a pool.
func fresh(with_jobs: bool, pool := 0) -> Economy:
	var m := GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	var e: Economy = EconomyScript.new(m, cat)
	e.base_population = 40
	e.resources.add("wood", 500.0)
	e.resources.add("stone", 500.0)
	e.resources.add("food", 80.0)
	e.resources.add("gold", 80.0)
	if with_jobs:
		e.jobs = Jobs.new(m, cat)
		e.jobs.welcome = false     # no arrivals unless a test wants them
		e.jobs.pool = pool
		e.jobs.founded = true
	return e


func place(e: Economy, id: String, at: Vector2i) -> void:
	var why := e.try_place(t(id), at)
	check(why == "", "place %s at %s (%s)" % [id, at, why])


func near(a: float, b: float, tol := 0.0001) -> bool:
	return absf(a - b) <= tol


func _initialize() -> void:
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	test_data()
	test_slots_and_assignment()
	test_clamp_on_remove()
	test_partial_production()
	test_equal_to_legacy()
	test_accounting()
	test_start_villagers()
	test_old_save_defaults()
	finish("jobs tests")


func test_data() -> void:
	print("data")
	var j := Jobs.new(GridModelScript.new(8, 8), cat)
	check(j.ids().size() >= 4, "at least four jobs")
	for need in ["farmer", "woodcutter", "miner", "trader"]:
		check(j.ids().has(need), "job %s exists" % need)
	# Every producer with workers names a job that exists, so no slot is orphaned.
	for type in cat.types:
		if int(type.get("workers", 0)) > 0:
			check(j.ids().has(str(type.get("job", ""))), "%s has a valid job" % type.id)
	check(j.job_of(t("farm")) == "farmer" and j.job_of(t("quarry")) == "miner", "farm = farmer, quarry = miner")
	check(j.job_of(t("market")) == "trader", "market = trader")
	check(j.job_of(t("house")) == "", "a House has no job")


func test_slots_and_assignment() -> void:
	print("slots and assignment")
	var e := fresh(true, 3)
	var jobs := e.jobs
	check(jobs.slots("farmer") == 0, "no farm, no farmer slot")
	check(jobs.idle() == 3, "3 villagers, all idle")
	check(jobs.can_add("farmer") != "", "+ is refused without a slot")
	place(e, "farm", Vector2i(2, 2))
	place(e, "quarry", Vector2i(6, 2))
	check(jobs.slots("farmer") == int(t("farm").workers), "a Farm gives its slots")
	check(jobs.slots("miner") == int(t("quarry").workers), "a Quarry gives its slots")
	check(jobs.can_add("farmer") == "", "+ works with an idle villager and a slot")
	check(jobs.add("farmer"), "assign a farmer")
	check(jobs.count("farmer") == 1 and jobs.idle() == 2, "1 farmer, 2 idle")
	check(not jobs.add("farmer") and jobs.can_add("farmer") != "", "no second farmer slot")
	check(jobs.add("miner") and jobs.add("miner"), "two miners")
	check(jobs.idle() == 0, "nobody idle")
	check(jobs.can_add("miner") != "", "no idle villager left for a third slot")
	check(jobs.remove("miner") and jobs.idle() == 1, "- sends a miner back to idle")
	check(not jobs.remove("trader") and jobs.can_remove("trader") != "", "- refused with nobody on the job")
	jobs.set_count("miner", 99)
	check(jobs.count("miner") == 2, "set_count is clamped by slots (and idle people)")
	jobs.set_count("farmer", 0)
	check(jobs.count("farmer") == 0 and jobs.idle() == 1, "set_count 0 frees the slot's villager")
	check(jobs.pool == 3, "assignment never changes the pool")


func test_clamp_on_remove() -> void:
	print("removing a building")
	var e := fresh(true, 4)
	place(e, "quarry", Vector2i(2, 2))
	place(e, "quarry", Vector2i(6, 2))
	e.jobs.set_count("miner", 4)
	check(e.jobs.count("miner") == 4, "4 miners on 2 quarries")
	check(e.try_remove(Vector2i(2, 2)) == "", "demolish a Quarry")
	check(e.jobs.count("miner") == 2, "assigned drops to the remaining slots")
	check(e.jobs.idle() == 2 and e.jobs.pool == 4, "the extra people are idle, still in the pool")


func test_partial_production() -> void:
	print("production follows the filled slots")
	var e := fresh(true, 3)
	place(e, "quarry", Vector2i(2, 2))
	var full := float(t("quarry").produces.stone)
	check(near(e.production_rates().stone, 0.0), "quarry with nobody: no stone")
	e.jobs.set_count("miner", 1)
	check(near(e.production_rates().stone, full / 2.0), "1 of 2 miners: half the stone")
	e.jobs.set_count("miner", 2)
	check(near(e.production_rates().stone, full), "2 of 2 miners: all the stone")
	# Two farms, one farmer: the farm built first (lowest id) works.
	place(e, "farm", Vector2i(6, 2))
	place(e, "farm", Vector2i(10, 2))
	var farm := float(t("farm").produces.food)
	e.jobs.set_count("farmer", 1)
	check(near(e.production_rates().food, farm), "1 farmer on 2 farms: one farm's food")
	var first: int = e.model.building_at(Vector2i(6, 2))
	var second: int = e.model.building_at(Vector2i(10, 2))
	check(e.jobs.filled(first) == 1 and e.jobs.filled(second) == 0, "the older farm gets the farmer")
	# A Woodcutter that does not touch a Storehouse is idle: its worker does nothing.
	place(e, "woodcutter", Vector2i(2, 8))
	e.jobs.pool = 5
	e.jobs.set_count("woodcutter", 1)
	check(near(e.production_rates().wood, 0.0), "woodcutter without a Storehouse makes nothing")
	place(e, "storehouse", Vector2i(3, 8))
	check(near(e.production_rates().wood, float(t("woodcutter").produces.wood)), "next to a Storehouse it works")
	# The mood multiplier scales it (desires.gd sets it).
	e.jobs.mult["woodcutter"] = 0.5
	check(near(e.production_rates().wood, float(t("woodcutter").produces.wood) * 0.5), "mood multiplier halves the wood")
	e.jobs.mult.clear()
	# Hunger: only Food producers work, as before.
	e.resources.stock["food"] = 0.0
	check(e.is_hungry(), "no food: hungry")
	check(near(e.production_rates().wood, 0.0) and e.production_rates().food > 0.0, "hungry: only the farm works")


func test_equal_to_legacy() -> void:
	print("same stock after 60 s as the old fixed workers")
	var old := fresh(false)
	var jobs_e := fresh(true, 7)   # 1 + 1 + 1 + 2 + 2 slots below
	for e in [old, jobs_e]:
		place(e, "farm", Vector2i(2, 2))
		place(e, "storehouse", Vector2i(8, 8))
		place(e, "woodcutter", Vector2i(9, 8))
		place(e, "woodcutter", Vector2i(7, 8))
		place(e, "quarry", Vector2i(12, 2))
		place(e, "market", Vector2i(16, 2))
	jobs_e.jobs.fill_all()
	check(jobs_e.jobs.idle() == 0, "every slot filled, nobody idle")
	check(jobs_e.workers_used() == old.workers_used(), "same workers used (%d)" % old.workers_used())
	check(jobs_e.eaters() == old.eaters(), "same mouths to feed")
	check(jobs_e.pop_used() == old.pop_used(), "same Pop number")
	for i in 600:
		old.tick(0.1)
		jobs_e.tick(0.1)
	var same := true
	for r in old.resources.ids:
		if not near(old.resources.get_amount(r), jobs_e.resources.get_amount(r), 0.000001):
			same = false
			print("  differs: %s %f vs %f" % [r, old.resources.get_amount(r), jobs_e.resources.get_amount(r)])
	check(same, "stock after 60 s is identical (%s)" % jobs_e.stock_text())
	check(jobs_e.jobs.pool == 7, "nobody arrived or left in those 60 s")


func test_accounting() -> void:
	print("population accounting")
	var old := fresh(false)
	old.base_population = 0
	var why := old.check_place(t("farm"), Vector2i(2, 2))
	check(why.begins_with("Need a House"), "old rules: a Farm needs free population (%s)" % why)
	var e := fresh(true, 0)
	e.base_population = 0
	check(e.check_place(t("farm"), Vector2i(2, 2)) == "", "village rules: a Farm needs no population")
	e.base_population = 6
	e.jobs.pool = 4
	e.soldiers = 1
	e.reserved = 1
	check(e.pop_used() == 6, "pop_used = villagers + soldiers + reserved")
	check(e.eaters() == 5, "eaters = villagers + soldiers (idle villagers eat)")
	var rates := e.upkeep_rates()
	check(near(rates.food, float(e.upkeep_per_worker.food) * 5.0), "upkeep is eaten by the whole pool")
	# A House can be demolished even with people in it: they leave slowly later.
	place(e, "house", Vector2i(2, 2))
	e.base_population = 0
	e.jobs.pool = 3
	check(e.check_remove(Vector2i(2, 2)) == "", "village rules: a House can be demolished")
	check(old.check_remove(Vector2i(0, 0)) == "Nothing here", "old rules unchanged")
	var summary := e.type_summary(t("quarry"))
	check(summary.find("miner") >= 0, "toolbar line names the job (%s)" % summary)
	var lines := e.type_details(t("farm"))
	check(" ".join(lines).find("farmer") >= 0, "hover details name the job")


func test_start_villagers() -> void:
	print("the Keep brings the first villagers")
	var m := GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	var e: Economy = EconomyScript.new(m, cat)
	e.jobs = Jobs.new(m, cat)
	check(e.jobs.pool == 0, "nobody before the Keep")
	check(e.try_place(t("keep"), Vector2i(10, 10)) == "", "place the Keep")
	check(e.jobs.pool == e.jobs.start_villagers and e.jobs.pool > 0, "the Keep brings %d villagers" % e.jobs.pool)
	check(e.jobs.idle() == e.jobs.pool, "they start idle")
	var before := e.jobs.pool
	e.jobs.founded = true
	m.place("keep", Vector2i(20, 20), t("keep").size)   # a second keep-like building (an Outpost in a Settlement)
	check(e.jobs.pool == before, "only the first Keep brings people")


func test_old_save_defaults() -> void:
	print("defaults for a game without job data")
	var e := fresh(true, 0)
	place(e, "farm", Vector2i(2, 2))
	place(e, "quarry", Vector2i(6, 2))
	place(e, "market", Vector2i(10, 2))
	var old_workers := int(t("farm").workers) + int(t("quarry").workers) + int(t("market").workers)
	e.jobs.load_default()
	check(e.jobs.pool == old_workers, "pool = the workers the old rules counted (%d)" % old_workers)
	check(e.jobs.idle() == 0 and e.jobs.count("miner") == int(t("quarry").workers), "every slot is filled")
	# save_state / load_state round trip
	var s := e.jobs.save_state()
	var e2 := fresh(true, 0)
	place(e2, "farm", Vector2i(2, 2))
	place(e2, "quarry", Vector2i(6, 2))
	place(e2, "market", Vector2i(10, 2))
	e2.jobs.load_state(s)
	check(e2.jobs.pool == e.jobs.pool and e2.jobs.assigned == e.jobs.assigned, "state round trip")
	# A save that says more workers than people is cut down.
	e2.jobs.load_state({"pool": 1, "assigned": {"farmer": 1, "miner": 2, "trader": 2}})
	check(e2.jobs.employed() <= 1, "never more working people than people")
