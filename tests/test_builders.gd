extends "res://tests/test_base.gd"
## Builders (construction stage C2): the job, the always-one-builder rule, the
## trips and the paid-as-delivered stock. Same set-up as test_construction but
## with Village mode ON (the builder is a villager). Run:
##   godot --headless --path . -s res://tests/test_builders.gd

const ConstructionScript := preload("res://scripts/construction.gd")
const Village := preload("res://scripts/village.gd")
const CatalogScript := preload("res://scripts/building_catalog.gd")

const PATH := "user://test_builders.cfg"
const KEEP_AT := Vector2i(22, 38)

## The main the helpers work on.
var m: Node
var cat: BuildingCatalog


func _initialize() -> void:
	SettingsStore.default_path = PATH
	_cleanup()
	Village.forced = 1
	ConstructionScript.forced = 1
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	m = await new_main()
	_prep(m)
	_test_job()
	await _test_always_one()
	_test_refuse_remove()
	_test_back_to_idle()
	m.queue_free()
	await frames(2)
	ConstructionScript.forced = -1
	Village.forced = -1
	finish("builder tests")


func _cleanup() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	for slot in [SaveGame.MANUAL, SaveGame.AUTO]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path_for(slot)))


## Money to burn, room for everyone, and this suite moves every clock by hand.
func _prep(city: Node) -> void:
	city.set_process(false)
	city.army.animate = false
	city.caves.set_process(false)
	city.raids.set_process(false)
	city.research.set_process(false)
	city.dungeons.set_process(false)
	city.territory.bonus = 60.0
	for r in city.economy.resources.ids:
		city.economy.resources.caps.erase(r)
		city.economy.resources.stock[r] = 5000.0
	city.economy.base_population = 200


## Advance the town by `seconds` of GAME time in 1/60 s steps.
func run(seconds: float, dt := 1.0 / 60.0) -> void:
	var t := 0.0
	while t < seconds - 0.000001:
		var d := minf(dt, seconds - t)
		m.town.tick(d)
		t += d


func jobs() -> Jobs:
	return m.economy.jobs


func construction():
	return m.town.construction


## A free spot of `size` near `near` (no building, no terrain).
func spot(size: Vector2i, near := KEEP_AT) -> Vector2i:
	for ring in 24:
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var at := near + Vector2i(dx, dy)
				if m.model.can_place(at, size):
					return at
	return Vector2i(-1, -1)


func place(type_id: String, at: Vector2i) -> String:
	var why: String = m.economy.try_place(m.catalog.get_type(type_id), at)
	if why != "":
		print("  place %s at %s: %s" % [type_id, at, why])
	return why


## A finished building of `type_id` at `at` (setup only: straight onto the grid,
## the way apply_save does), its id.
func build(type_id: String, at: Vector2i) -> int:
	var t: Dictionary = m.catalog.get_type(type_id)
	return m.model.place(type_id, at, t.size)


func is_site(cell: Vector2i) -> bool:
	var id: int = m.model.building_at(cell)
	return id != 0 and str(m.model.get_building(id).type) == "site"


# --- Part 1: the job (design 1) ----------------------------------------------

func _test_job() -> void:
	print("the builder job")
	var j := jobs()
	check(j != null, "(village mode: there is a villager pool)")
	check(j.ids().has("builder"), "data/jobs.json has the builder job: %s" % str(j.ids()))
	check(j.job_name("builder") == "Builder", "it is called Builder")
	check(j.slots("builder") == 0, "no site: 0 builder slots")
	check(place("keep", KEEP_AT) == "", "Keep placed")
	j.pool = 2
	check(j.idle() == 2, "2 idle villagers")
	var at := spot(Vector2i(2, 2))
	check(place("house", at) == "" and is_site(at), "a House site goes down")
	check(construction().builder_slots() == 1, "a waiting site offers 1 builder slot")
	check(j.slots("builder") == 1, "jobs.slots(\"builder\") follows it")
	check(j.count("builder") == 1, "one villager became the builder at once (%d)" % j.count("builder"))
	check(j.idle() == 1, "the idle one went first (idle %d)" % j.idle())
	check(m.economy.try_remove(at) == "", "(clean up) the site is demolished")
	run(0.05)
	check(j.count("builder") == 0 and j.idle() == 2, "(clean up) the builder is back to idle")


# --- Part 2: which villager (design 2) ---------------------------------------

func _test_always_one() -> void:
	print("always one builder, from the biggest job, farmers last")
	var city: Node = await new_main()
	_prep(city)
	var keep_main := m
	m = city
	var j := jobs()
	check(place("keep", KEEP_AT) == "", "Keep placed on the clean map")
	# Two Farms (1 Farmer each) and two Woodcutters (1 Woodcutter each).
	for i in 2:
		build("farm", spot(Vector2i(2, 2)))
		build("woodcutter", spot(Vector2i(2, 2)))
	check(j.slots("farmer") == 2 and j.slots("woodcutter") == 2,
		"two Farms and two Woodcutters offer their slots (%d/%d)" % [j.slots("farmer"), j.slots("woodcutter")])
	j.pool = 4
	j.set_count("farmer", 2)
	j.set_count("woodcutter", 2)
	check(j.idle() == 0 and j.count("farmer") == 2 and j.count("woodcutter") == 2,
		"4 villagers at work, nobody idle (%s)" % str(j.assigned))
	var at := spot(Vector2i(2, 2))
	check(place("house", at) == "" and is_site(at), "a House site goes down")
	check(j.count("builder") == 1, "somebody became the builder")
	check(j.count("woodcutter") == 1 and j.count("farmer") == 2,
		"a tie goes to the job listed last: woodcutter %d, farmer %d" % [j.count("woodcutter"), j.count("farmer")])
	# A clear biggest job wins, even over the order.
	check(m.economy.try_remove(at) == "", "(clean up) the site is demolished")
	run(0.05)
	check(j.count("builder") == 0, "(set-up) no builder again")
	j.pool = 3
	j.set_count("woodcutter", 1)
	check(j.idle() == 0 and j.count("farmer") == 2 and j.count("woodcutter") == 1,
		"(set-up) 2 Farmers, 1 Woodcutter, nobody idle (%s)" % str(j.assigned))
	var at2 := spot(Vector2i(2, 2))
	check(place("house", at2) == "" and is_site(at2), "another House site goes down")
	check(j.count("builder") == 1 and j.count("farmer") == 1,
		"the biggest job gave one up: farmer %d, builder %d" % [j.count("farmer"), j.count("builder")])
	m.queue_free()
	await frames(2)
	m = keep_main


# --- Part 3: the minus does nothing (design 2) -------------------------------

func _test_refuse_remove() -> void:
	print("the last builder cannot be taken off")
	var j := jobs()
	var at := spot(Vector2i(2, 2))
	check(place("house", at) == "" and is_site(at), "a House site waits")
	check(j.count("builder") >= 1, "there is a builder")
	check(j.can_remove("builder") != "", "can_remove says why: '%s'" % j.can_remove("builder"))
	check(not j.remove("builder"), "the minus does nothing")
	check(j.count("builder") >= 1, "the builder is still there")
	check(m.economy.try_remove(at) == "", "(clean up) the site is demolished")


# --- Part 4: back to idle with no site (design 1) ----------------------------

func _test_back_to_idle() -> void:
	print("no site: the builder goes back to idle")
	var j := jobs()
	var idle_before: int = j.idle()
	var at := spot(Vector2i(2, 2))
	check(place("house", at) == "" and is_site(at), "a House site waits")
	check(j.count("builder") == 1, "(set-up) one builder")
	check(m.economy.try_remove(at) == "", "the site is demolished")
	check(construction().builder_slots() == 0, "no site: 0 slots")
	run(0.05)
	check(j.count("builder") == 0, "the builder is off the job")
	check(j.idle() == idle_before + 1, "it went back to idle (idle %d, was %d)" % [j.idle(), idle_before])
