extends SceneTree
## How long one carrier's round trip takes (game seconds) in the test_carriers
## rig: a Farm at (26,20) with one farmer, a Storehouse at a set distance, the
## economy and the carrier stepped at 60 Hz as town.tick does. Prints the first
## delivery, every gap between deliveries, the walk each trip covers and the
## route length. Read-only: nothing is saved.
##   godot --headless --path . -s res://tests/probe_carry_pace.gd

const Village := preload("res://scripts/village.gd")
const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const EconomyScript := preload("res://scripts/economy.gd")
const WalkersScript := preload("res://scripts/walkers.gd")
const CarriersScript := preload("res://scripts/carriers.gd")


func _initialize() -> void:
	SettingsStore.default_path = "user://probe_carry.cfg"
	Village.forced = 1
	var cat := CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	for depot_at in [Vector2i(20, 20), Vector2i(12, 20), Vector2i(2, 20)]:
		measure(cat, depot_at)
	Village.forced = -1
	quit()


func measure(cat: BuildingCatalog, depot_at: Vector2i) -> void:
	var model := GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	var econ := EconomyScript.new(model, cat)
	econ.base_population = 60
	econ.jobs = Jobs.new(model, cat)
	econ.jobs.welcome = false
	econ.jobs.founded = true
	econ.jobs.pool = 30
	for res in econ.resources.ids:
		econ.resources.caps.erase(res)
		econ.resources.stock[res] = 100.0
	var walkers := WalkersScript.new()
	walkers.setup(model, cat)
	walkers.jobs = econ.jobs
	econ.jobs.changed.connect(walkers.replan)
	var carriers := CarriersScript.new()
	carriers.setup(walkers, model, cat)
	carriers.economy = econ
	econ.carry_cfg = {"load": 5, "buffer_loads": 2, "types": {}}
	econ.upkeep_per_worker = {}
	var depot := model.place("storehouse", depot_at, cat.get_type("storehouse").size)
	var farm := model.place("farm", Vector2i(26, 20), cat.get_type("farm").size)
	econ.jobs.set_count("farmer", 1)
	var c: Dictionary = carriers.carriers[0]
	var path: Array = c.path
	print("depot %s -> farm (26,20): route %d tiles, carrier %d" % [str(depot_at), path.size(), carriers.carriers.size()])
	var t := 0.0
	var step := 1.0 / 60.0
	var last := -1.0
	var times: Array = []
	var walked_at: Array = []
	var food0: float = econ.resources.get_amount("food")
	var first_depart := -1.0
	var idle_t := 0.0
	while t < 300.0:
		var was_idle: bool = c.idle
		econ.tick(step)
		carriers.step(c, step)
		t += step
		var f: float = econ.resources.get_amount("food")
		if f > food0 + 0.00001:
			food0 = f
			times.append(t)
			walked_at.append(float(c.walked))
			if first_depart < 0.0:
				first_depart = t
		if was_idle and not c.idle:
			idle_t += 0.0
	var gaps: Array = []
	for i in range(1, times.size()):
		gaps.append(float(times[i]) - float(times[i - 1]))
	var mean := 0.0
	for g in gaps:
		mean += float(g)
	if not gaps.is_empty():
		mean /= float(gaps.size())
	print("  first drop %.2f s, %d drops, gaps %s" % [first_depart, times.size(), str(gaps.slice(0, 6))])
	print("  mean gap %.2f s, walked at drops %s" % [mean, str(walked_at.slice(0, 4))])
	print("  LOAD %.1f DROP %.1f, one way %d tiles, end walked %.1f" % [CarriersScript.LOAD_SECONDS, CarriersScript.DROP_SECONDS, path.size(), float(c.walked)])
	carriers.free()
	walkers.free()
