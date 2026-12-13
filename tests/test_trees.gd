extends "res://tests/test_base.gd"
## Trees (village mode): the chop cycle and the Woodcutters' forest. A
## Woodcutter near a Storehouse with a villager at work chops the nearest GROWN
## tree within tree_radius: one hit per hit_seconds, 3 hits, each flashing white
## and hopping the tree; the third FELLS it (it vanishes, its tile is free grass
## again) and the Woodcutter rests. Staffed Woodcutters whose Storehouse rule is
## met plant saplings every plant_seconds on free tiles in their radius (up to
## max_trees_near); a sapling grows to young at half grow_seconds and grown at
## grow_seconds. Only grown trees are chopped or count as a source.
##   godot --headless --path . -s res://tests/test_trees.gd

const Village := preload("res://scripts/village.gd")
const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const EconomyScript := preload("res://scripts/economy.gd")
const JobsScript := preload("res://scripts/jobs.gd")
const TreesScript := preload("res://scripts/trees.gd")
const TreeGen := preload("res://scripts/tree_gen.gd")
const WalkersScript := preload("res://scripts/walkers.gd")
const CarriersScript := preload("res://scripts/carriers.gd")

var cat: BuildingCatalog
var model: GridModel
var eco: Economy
var trees
var trees_cfg: Dictionary = {}
var wc: int


func _initialize() -> void:
	Village.forced = 1
	TreesScript.forced = 1
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	trees_cfg = JSON.parse_string(FileAccess.get_file_as_string("res://data/trees.json"))
	test_place()
	test_source_gate()
	test_chop_cycle()
	test_planting()
	test_planting_rules()
	test_saplings_never_block()
	test_planting_keeps_clear()
	test_stages()
	test_sustainable()
	test_no_worker()
	test_no_population()
	test_save_roundtrip()
	test_save_hits()
	test_need_text()
	test_tree_gen()
	test_perf_paths()
	await test_scene_generation()
	await test_army_grid()
	await test_minimap_tree()
	Village.forced = -1
	TreesScript.forced = -1
	finish("tree tests")


func near(a: float, b: float, tol := 0.001) -> bool:
	return absf(a - b) <= tol


func make_harness() -> void:
	model = GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	eco = EconomyScript.new(model, cat)
	eco.jobs = JobsScript.new(model, cat)
	eco.jobs.pool = 2   # two start villagers, no Keep needed
	trees = TreesScript.new()
	trees.setup(model, cat)
	trees.economy = eco
	trees.jobs = eco.jobs
	trees.map_id = "meadow"
	eco.source_check = trees.has_source
	eco.source_need_text = trees.need_text
	eco.source_revision = trees.get_revision
	model.place("storehouse", Vector2i(21, 22), cat.get_type("storehouse").size)
	wc = model.place("woodcutter", Vector2i(25, 22), Vector2i(1, 1))
	eco.jobs.set_count("woodcutter", 1)


func info_at(tile: Vector2i) -> Dictionary:
	return {"origin": tile, "size": Vector2i(1, 1), "type": "woodcutter"}


func test_place() -> void:
	print("place + terrain")
	make_harness()
	check(trees.add_tree(Vector2i(26, 22)), "tree added on free grass")
	check(model.terrain_at(Vector2i(26, 22)) == "object", "tree tile is solid object terrain")
	check(not trees.add_tree(Vector2i(26, 22)), "same tile refused")
	check(trees.add_tree(Vector2i(10, 10)), "a second tree elsewhere")
	check(trees.tree_at(Vector2i(26, 22)).state == "grown", "a wild tree is grown at first")
	check(not trees.add_tree(Vector2i(21, 22)), "a tree on the Storehouse is refused")
	check(trees.add_sapling(Vector2i(27, 23)), "a sapling on free grass")
	check(trees.tree_at(Vector2i(27, 23)).state == "sapling" and model.terrain_at(Vector2i(27, 23)) == "object",
		"a sapling is solid object terrain too")


func test_source_gate() -> void:
	print("source gate")
	make_harness()
	check(not trees.has_source(info_at(Vector2i(25, 22))), "no tree: no source")
	trees.add_tree(Vector2i(26, 22))
	check(trees.has_source(info_at(Vector2i(25, 22))), "grown tree at gap 1: source")
	check(not trees.has_source(info_at(Vector2i(30, 22))), "tree at gap 4: no source (radius 3)")
	trees.clear()
	trees.add_sapling(Vector2i(26, 22))
	check(not trees.has_source(info_at(Vector2i(25, 22))), "a sapling is not a source")
	trees.load_state([{"tile": [26, 22], "state": "young", "grow": float(trees.cfg.grow_seconds) * 0.6, "hits": 0}])
	check(not trees.has_source(info_at(Vector2i(25, 22))), "a young tree is not a source")
	trees.tick(float(trees.cfg.grow_seconds))
	check(trees.tree_at(Vector2i(26, 22)).state == "grown", "young grows to grown")
	check(trees.has_source(info_at(Vector2i(25, 22))), "and then it is a source")


func test_chop_cycle() -> void:
	print("chop cycle: hits, felled, rest, tile free")
	make_harness()
	trees.add_tree(Vector2i(26, 22))
	var t: Dictionary = trees.tree_at(Vector2i(26, 22))
	var hs := float(trees.cfg.hit_seconds)
	check(eco.is_working(wc), "Woodcutter works (Storehouse near + grown tree source)")
	var rev: int = trees.get_revision()
	trees.tick(hs)
	check(int(t.hits) == 1 and t.state == "grown", "1 hit, still standing")
	check(t.flash > 0.0 and t.hop > 0.0, "flash + hop on the hit")
	trees.tick(hs)
	check(int(t.hits) == 2, "2 hits")
	trees.tick(hs)
	check(trees.tree_at(Vector2i(26, 22)).is_empty(), "3 hits: the tree vanished")
	check(trees.trees.filter(func(e): return e.tile == Vector2i(26, 22)).is_empty(), "no entry left in the list")
	check(model.terrain_at(Vector2i(26, 22)) == "" and model.is_free(Vector2i(26, 22)),
		"its tile is free grass again (walkable, buildable)")
	check(trees.get_revision() > rev, "revision moved (economy re-reads the source)")
	check(not eco.is_active(wc), "no grown tree left: the Woodcutter is inactive")
	check(int(trees.cfg.rest_seconds) > 0, "there is a rest after a fell")


func test_planting() -> void:
	print("a Woodcutter plants saplings")
	make_harness()
	trees.clear()
	var every := float(trees.cfg.plant_seconds)
	trees.tick(every * 0.5)
	check(trees.trees.is_empty(), "no sapling before plant_seconds")
	trees.tick(every * 0.6)
	check(trees.trees.size() == 1, "one sapling after plant_seconds (%d)" % trees.trees.size())
	var t: Dictionary = trees.trees[0]
	check(t.state == "sapling", "it is a sapling")
	check(TreesScript.gap(info_at(Vector2i(25, 22)), t.tile) <= trees.radius(), "within tree_radius")
	check(model.terrain_at(t.tile) == "object", "a sapling is solid")
	check(not trees.has_source(info_at(Vector2i(25, 22))), "a sapling is not a source")
	# planting goes on up to the cap, then stops
	trees.tick(every * float(trees.cfg.max_trees_near + 3))
	var n := 0
	for e in trees.trees:
		if TreesScript.gap(info_at(Vector2i(25, 22)), e.tile) <= trees.radius():
			n += 1
	check(n == int(trees.cfg.max_trees_near), "stops at max_trees_near (%d)" % n)


func test_planting_rules() -> void:
	print("planting: radius, exclusions, Storehouse rule, deterministic")
	make_harness()
	trees.clear()
	trees.tick(float(trees.cfg.plant_seconds) * float(trees.cfg.max_trees_near + 2))
	var ok := true
	for e in trees.trees:
		if TreesScript.gap(info_at(Vector2i(25, 22)), e.tile) > trees.radius():
			ok = false
		if model.building_at(e.tile) != GridModel.NO_BUILDING or model.terrain_at(e.tile) != "object":
			ok = false
	check(trees.trees.size() > 0 and ok, "every sapling within radius, off buildings/roads (%d)" % trees.trees.size())
	# same map, same building, same counter: the same forest
	make_harness()
	trees.clear()
	trees.tick(float(trees.cfg.plant_seconds) * float(trees.cfg.max_trees_near + 2))
	var a: Array = trees.trees.map(func(e): return e.tile)
	make_harness()
	trees.clear()
	trees.tick(float(trees.cfg.plant_seconds) * float(trees.cfg.max_trees_near + 2))
	var b: Array = trees.trees.map(func(e): return e.tile)
	check(a == b, "deterministic: same tiles on every run")
	# a Woodcutter plants wherever it stands: the Storehouse distance rule is gone
	make_harness()
	trees.clear()
	var far: int = model.place("woodcutter", Vector2i(2, 2), Vector2i(1, 1))
	eco.jobs.set_count("woodcutter", 2)
	trees.tick(float(trees.cfg.plant_seconds) * 3.0)
	var near_far: Array = trees.trees.filter(func(e): return TreesScript.gap(info_at(Vector2i(2, 2)), e.tile) <= trees.radius())
	check(near_far.size() > 0, "a Woodcutter far from the Storehouse plants around itself (%d saplings)" % near_far.size())
	var near_near: Array = trees.trees.filter(func(e): return TreesScript.gap(info_at(Vector2i(25, 22)), e.tile) <= trees.radius())
	check(near_near.size() > 0, "...and so does the one beside the Storehouse (%d)" % near_near.size())
	check(far > 0, "a second Woodcutter exists")


## A walled pocket with ONE way between a Farm and a Storehouse: a 1-wide
## corridor (y = 21, x = 17..21). A Woodcutter in the Storehouse pocket plants
## within 3 tiles of itself, which includes the corridor and the Storehouse's
## door tiles. Walls everywhere else, so a sapling on a route tile would leave
## the Farm with no way to the Storehouse.
class Pocket:
	extends RefCounted
	var model: GridModel
	var eco: Economy
	var walkers: Node2D
	var carriers: Node2D
	var trees: Node2D
	var farm := -1
	var cutter := -1
	var depot := -1


func pocket() -> Pocket:
	var p := Pocket.new()
	p.model = GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	p.eco = EconomyScript.new(p.model, cat)
	p.eco.base_population = 60
	p.eco.jobs = JobsScript.new(p.model, cat)
	p.eco.jobs.welcome = false
	p.eco.jobs.founded = true
	p.eco.jobs.pool = 30
	for res in p.eco.resources.ids:
		p.eco.resources.caps.erase(res)
		p.eco.resources.stock[res] = 0.0
	p.eco.upkeep_per_worker = {}
	p.walkers = WalkersScript.new()
	p.walkers.setup(p.model, cat)
	p.walkers.jobs = p.eco.jobs
	p.eco.jobs.changed.connect(p.walkers.replan)
	p.carriers = CarriersScript.new()
	p.carriers.setup(p.walkers, p.model, cat)
	p.carriers.economy = p.eco
	p.trees = TreesScript.new()
	p.trees.setup(p.model, cat)
	p.trees.economy = p.eco
	p.trees.jobs = p.eco.jobs
	p.trees.walkers = p.walkers
	p.trees.carriers = p.carriers
	p.trees.map_id = "pocket"
	p.eco.source_check = p.trees.has_source
	p.eco.source_need_text = p.trees.need_text
	p.eco.source_revision = p.trees.get_revision
	var free: Array = []
	for x in range(12, 17):
		for y in range(20, 23):
			free.append(Vector2i(x, y))
	free.append_array([Vector2i(13, 23), Vector2i(14, 23), Vector2i(15, 23)])
	for x in range(17, 22):
		free.append(Vector2i(x, 21))
	for x in range(9, 25):
		for y in range(19, 28):   # walls to y = 27: the Woodcutter's radius (to y = 26) holds no open grass outside the pocket
			var c := Vector2i(x, y)
			var in_box := x >= 10 and x <= 23 and y >= 20 and y <= 23
			var sh := x >= 10 and x <= 11 and y >= 20 and y <= 21
			var fm := x >= 22 and x <= 23 and y >= 20 and y <= 21
			var wc := c == Vector2i(16, 23)
			if in_box and (sh or fm or wc or free.has(c)):
				continue
			p.model.place("wall", c, Vector2i(1, 1))
	p.depot = p.model.place("storehouse", Vector2i(10, 20), cat.get_type("storehouse").size)
	p.farm = p.model.place("farm", Vector2i(22, 20), cat.get_type("farm").size)
	p.cutter = p.model.place("woodcutter", Vector2i(16, 23), Vector2i(1, 1))
	p.eco.jobs.set_count("farmer", 1)
	p.eco.jobs.set_count("woodcutter", 1)
	return p


func pocket_free(p: Pocket) -> void:
	p.trees.free()
	p.carriers.free()
	p.walkers.free()


## The door tiles of the pocket's buildings (walkers.door_of towards the depot, and the
## depot's own towards each producer) plus the tiles right next to each.
func pocket_doors(p: Pocket) -> Dictionary:
	var out := {}
	var d: Dictionary = p.model.get_building(p.depot)
	var d_mid := Vector2(d.origin) + Vector2(d.size) / 2.0
	var doors: Array = [p.walkers.door_of(p.farm, d_mid), p.walkers.door_of(p.cutter, d_mid)]
	for b in [p.farm, p.cutter]:
		var bi: Dictionary = p.model.get_building(b)
		doors.append(p.walkers.door_of(p.depot, Vector2(bi.origin) + Vector2(bi.size) / 2.0))
	for door in doors:
		out[door] = true
		for dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			out[door + dir] = true
	return out


func test_saplings_never_block() -> void:
	print("saplings never block a carrier (one corridor between Farm and Storehouse)")
	var p := pocket()
	check(cat.get_type("storehouse").size == Vector2i(2, 2), "fixture: the village Storehouse is 2x2")
	check(p.depot >= 0 and p.farm >= 0 and p.cutter >= 0, "fixture: buildings placed")
	p.trees.clear()
	p.trees.add_tree(Vector2i(15, 22))   # a first grown tree, so the Woodcutter works
	p.eco.jobs.set_count("woodcutter", 0)   # (jobs.filled is only worked out again when a count changes)
	p.eco.jobs.set_count("woodcutter", 1)
	check(p.carriers.has_route(p.farm) and p.carriers.has_route(p.cutter), "fixture: both producers have a route")
	var wood0 := p.eco.resources.get_amount("wood")
	var food0 := p.eco.resources.get_amount("food")
	var depot_info: Dictionary = p.model.get_building(p.depot)
	var doors := pocket_doors(p)
	var broke := 0
	var on_route: Array = []
	var planted := 0
	var seen: Dictionary = {}
	for e in p.trees.trees:
		seen[e.tile] = true   # the wild tree was there from the start (map generation is not changed)
	for i in 6000:   # 10 simulated minutes
		# The routes as they stand before this step: nothing may be planted on them.
		var routes: Dictionary = {}
		for c in p.carriers.carriers:
			for t in c.path:
				routes[t] = true
		p.eco.tick(0.1)
		p.carriers.tick(0.1)
		p.trees.tick(0.1)
		for e in p.trees.trees:
			if seen.has(e.tile):
				continue
			seen[e.tile] = true
			planted += 1
			if routes.has(e.tile) or doors.has(e.tile) or TreesScript.gap(depot_info, e.tile) <= 1:
				on_route.append(e.tile)
		if i % 10 == 0 and not (p.carriers.has_route(p.farm) and p.carriers.has_route(p.cutter)):
			broke += 1
	check(broke == 0, "the Farm and the Woodcutter always had a way to the Storehouse (%d seconds without)" % broke)
	check(on_route.is_empty(), "no sapling ever went on a route, a door tile or the depot ring (%s did)" % str(on_route))
	check(planted > 6, "...while the Woodcutter still planted a forest (%d trees stood over the run)" % planted)
	check(p.eco.resources.get_amount("food") > food0 + 20.0, "the Farm delivered (%.0f food)" % (p.eco.resources.get_amount("food") - food0))
	check(p.eco.resources.get_amount("wood") > wood0 + 10.0, "the Woodcutter delivered (%.0f wood)" % (p.eco.resources.get_amount("wood") - wood0))
	pocket_free(p)


func test_planting_keeps_clear() -> void:
	print("planting: never on a door tile, a carrier route, a walk, or the depot ring")
	var p := pocket()
	p.trees.clear()
	var info: Dictionary = p.model.get_building(p.cutter)
	var bad: Array = []
	var depot_info: Dictionary = p.model.get_building(p.depot)
	var doors := pocket_doors(p)
	var placed := 0
	for n in 40:
		p.trees._plant_n[p.cutter] = n
		var before: int = p.trees.trees.size()
		p.trees._plant_one(p.cutter, info)
		if p.trees.trees.size() > before:
			placed += 1
			var t: Vector2i = p.trees.trees[p.trees.trees.size() - 1].tile
			if TreesScript.gap(depot_info, t) <= 1:
				bad.append(["depot ring", t])
			for c in p.carriers.carriers:
				if c.path.has(t):
					bad.append(["route", t])
			for w in p.walkers.walkers:
				if w.path.has(t):
					bad.append(["walk", t])
			if doors.has(t):
				bad.append(["door or next to a door", t])
			p.trees.clear()
	check(placed > 0, "something was planted (%d of 40)" % placed)
	check(bad.is_empty(), "40 plants: none on a forbidden tile %s" % str(bad.slice(0, 4)))
	pocket_free(p)


func test_stages() -> void:
	print("stages: sapling -> young (half) -> grown")
	make_harness()
	trees.clear()
	trees.add_sapling(Vector2i(26, 22))
	var t: Dictionary = trees.tree_at(Vector2i(26, 22))
	var total := float(trees.cfg.grow_seconds)
	trees.tick(total * 0.4)
	check(t.state == "sapling", "still a sapling before half")
	trees.tick(total * 0.15)
	check(t.state == "young", "young at half grow_seconds")
	check(model.terrain_at(Vector2i(26, 22)) == "object", "a young tree is solid")
	trees.tick(total * 0.4)
	check(t.state == "young", "still young before grow_seconds")
	trees.tick(total * 0.1)
	check(t.state == "grown", "grown at grow_seconds")
	# not choppable before grown: the Woodcutter waits
	make_harness()
	trees.clear()
	trees.add_sapling(Vector2i(26, 22))
	trees.tick(float(trees.cfg.hit_seconds) * 2.0)
	check(int(trees.tree_at(Vector2i(26, 22)).hits) == 0, "a sapling is never chopped")


## Rule 5: one Woodcutter with one starting grown tree keeps producing. Over
## five minutes it must be without a grown tree for less than 10% of the time
## after the first two minutes (measured in 0.1 s steps).
func test_sustainable() -> void:
	print("pacing: a one-tree Woodcutter keeps producing")
	make_harness()
	trees.clear()
	trees.add_tree(Vector2i(26, 22))
	var info := info_at(Vector2i(25, 22))
	var idle := 0
	var total := 0
	var t := 0.0
	while t < 300.0:
		trees.tick(0.1)
		t += 0.1
		if t > 120.0:
			total += 1
			if not trees.has_source(info):
				idle += 1
	var out := float(idle) / float(maxi(total, 1)) * 100.0
	print("  out of grown trees after 2 min: %.1f%% (%d trees standing)" % [out, trees.trees.size()])
	check(out < 10.0, "out of grown trees %.1f%% of the time after 2 minutes (wanted under 10%%)" % out)
	check(trees.grown().size() > 0, "the Woodcutter's forest stands (%d trees)" % trees.trees.size())


func test_no_worker() -> void:
	print("no worker, no chop and no planting")
	make_harness()
	trees.clear()
	trees.add_tree(Vector2i(26, 22))
	var t: Dictionary = trees.tree_at(Vector2i(26, 22))
	eco.jobs.set_count("woodcutter", 0)
	trees.tick(float(trees.cfg.hit_seconds) * 4.0)
	check(int(t.hits) == 0 and t.state == "grown", "unchopped without a worker")
	check(trees.trees.size() == 1, "and nothing planted")
	check(int(eco.jobs.filled(wc)) == 0, "no worker at the Woodcutter")


func test_no_population() -> void:
	print("no population gate in village mode")
	make_harness()
	eco.jobs.pool = 0
	var farm: Dictionary = cat.get_type("farm")
	var why: String = eco.check_place(farm, Vector2i(30, 10))
	check(why == "", "a Farm places with no population (%s)" % why)
	check(why.find("pop") == -1, "the reason is not a population error")
	check(eco.try_place(farm, Vector2i(30, 10)) == "", "Farm placed")
	check(eco.try_place(cat.get_type("woodcutter"), Vector2i(33, 10)) == "", "Woodcutter placed with no population")
	check(eco.try_place(cat.get_type("quarry"), Vector2i(36, 10)) == "", "Quarry placed with no population")


func test_save_roundtrip() -> void:
	print("save + load: stages, growth, planting timer")
	make_harness()
	var total := float(trees.cfg.grow_seconds)
	trees.load_state([
		{"tile": [26, 22], "state": "sapling", "grow": total * 0.4, "hits": 0},
		{"tile": [27, 22], "state": "young", "grow": total * 0.75, "hits": 0},
		{"tile": [28, 22], "state": "grown", "grow": total, "hits": 1}])
	var s: Array = trees.save_state()
	var t2 = TreesScript.new()
	t2.setup(model, cat)
	t2.map_id = "meadow"
	t2.load_state(s)
	check(t2.trees.size() == 3, "three trees back")
	check(t2.tree_at(Vector2i(26, 22)).state == "sapling", "sapling restored")
	check(near(float(t2.tree_at(Vector2i(26, 22)).grow), total * 0.4), "sapling growth restored")
	check(t2.tree_at(Vector2i(27, 22)).state == "young", "young restored")
	check(near(float(t2.tree_at(Vector2i(27, 22)).grow), total * 0.75), "young growth restored")
	check(int(t2.tree_at(Vector2i(28, 22)).hits) == 1, "chop progress restored")
	check(model.terrain_at(Vector2i(26, 22)) == "object", "terrain restored on load")
	# the planting timer: half way through plant_seconds after that much ticking
	make_harness()
	trees.clear()
	trees.tick(float(trees.cfg.plant_seconds) * 0.5)
	var p: Dictionary = trees.save_planting()
	check(not p.is_empty() and p.has(str(wc)), "each Woodcutter's planting timer saved (%s)" % str(p))
	check(near(float(p[str(wc)].t), float(trees.cfg.plant_seconds) * 0.5), "half way (%.1f)" % float(p[str(wc)].t))
	var t3 = TreesScript.new()
	t3.setup(model, cat)
	t3.load_planting(p)
	check(near(float(t3.save_planting().get(str(wc), {}).get("t", -1.0)), float(trees.cfg.plant_seconds) * 0.5),
		"and restored")


## A version 9 save (standing/stump + regrow) still loads: nothing vanishes.
func test_save_hits() -> void:
	print("save + load keeps chop progress, migrates a v9 stump")
	make_harness()
	trees.clear()
	trees.add_tree(Vector2i(26, 22))
	var t: Dictionary = trees.tree_at(Vector2i(26, 22))
	trees.tick(float(trees.cfg.hit_seconds))
	check(int(t.hits) == 1 and t.state == "grown", "chopped once")
	var s: Array = trees.save_state()
	var t2 = TreesScript.new()
	t2.setup(model, cat)
	t2.load_state(s)
	check(int(t2.tree_at(Vector2i(26, 22)).hits) == 1, "hits restored after load (%d)" % int(t2.tree_at(Vector2i(26, 22)).hits))
	# A grown tree never loads at `hits` — that would be felled.
	t2.load_state([{"tile": [26, 22], "state": "grown", "grow": 60.0, "hits": 99}])
	check(int(t2.tree_at(Vector2i(26, 22)).hits) == int(t2.cfg.hits) - 1,
		"a grown tree clamps to hits - 1 (%d)" % int(t2.tree_at(Vector2i(26, 22)).hits))
	# A version 9 "standing" tree is grown, a "stump" is a sapling at progress 0.
	t2.load_state([{"tile": [26, 22], "state": "standing", "regrow": 0.0},
		{"tile": [27, 22], "state": "stump", "regrow": 12.0, "hits": 3}])
	check(t2.tree_at(Vector2i(26, 22)).state == "grown", "a v9 standing tree loads grown")
	var st: Dictionary = t2.tree_at(Vector2i(27, 22))
	check(st.state == "sapling", "a v9 stump loads as a sapling (nothing vanishes)")
	check(near(float(st.grow), 0.0), "at growth progress 0")
	check(model.terrain_at(Vector2i(27, 22)) == "object", "and its tile is solid again")
	check(t2.trees.size() == 2, "both trees back (%d)" % t2.trees.size())


## The Auto panel's reason for an idle Woodcutter names the tree (the Storehouse
## distance rule is gone).
func test_need_text() -> void:
	print("the reason text names the tree")
	make_harness()
	var why: String = eco.need_text(cat.get_type("woodcutter"))
	check(why == "a grown tree within 3 tiles", "Woodcutter reason: '%s'" % why)
	check(why.find("tree") >= 0, "the reason names the tree")
	var lines: Array = Array(eco.type_details(cat.get_type("woodcutter")))
	check(lines.has("Must have a grown tree within 3 tiles"), "the hover details say what it waits on: '%s'" % str(lines))
	check(eco.need_text(cat.get_type("quarry")).find("tree") == -1, "a Quarry's reason does not mention a tree")


## What tree_gen needs of a city.
class GenTown:
	extends RefCounted
	var model: GridModel
	var map_id := "meadow"
	var map_data := {"start_camera_tile": [22, 18]}
	var caves: GenCaves
	var camps = null


class GenCaves:
	extends RefCounted
	var caves: Array = []
	var raid_source: Dictionary = {}


func gen_town() -> GenTown:
	var t := GenTown.new()
	t.model = GridModelScript.new(48, 64)
	t.caves = GenCaves.new()
	t.caves.caves = [{"center": Vector2(10.0, 10.0), "leash_radius": 7.0, "spawn_radius": 3.0}]
	return t


func test_tree_gen() -> void:
	print("tree generation")
	var t1 := gen_town()
	var t2 := gen_town()
	var a: Array = TreeGen.base_tiles(t1, trees_cfg)
	var b: Array = TreeGen.base_tiles(t2, trees_cfg)
	check(a == b, "deterministic (same map, same seed)")
	check(a.size() >= 30, "about 48 trees on 48x64 (got %d)" % a.size())
	# Jamie's pick (2026-12-13, from the stage 1 sheet): a third of the trees, one per 90
	# tiles instead of 30, and the base map still gets its whole count.
	check(int(trees_cfg.get("tiles_per_tree", 0)) == 90, "a third of the trees: one per 90 tiles (%s)" % trees_cfg.get("tiles_per_tree"))
	check(a.size() == TreeGen.count_for(Rect2i(0, 0, 48, 64), trees_cfg),
		"the base map gets its whole count (%d of %d)" % [a.size(), TreeGen.count_for(Rect2i(0, 0, 48, 64), trees_cfg)])
	var ok := true
	for c in a:
		if t1.model.terrain_at(c) != "":
			ok = false
			break
		if (Vector2(c) + Vector2(0.5, 0.5)).distance_to(Vector2(10.5, 10.5)) <= 7.0 + 3.0 + 2.0:
			ok = false
			break
		if (Vector2(c) + Vector2(0.5, 0.5)).distance_to(Vector2(22.5, 18.5)) <= 5.5:
			ok = false
			break
	check(ok, "every tree on free grass, clear of the cave and the start tile")
	# The band for growth step 1: the model grows first, then the ring gets trees.
	t1.model.grow_to(Rect2i(-12, -10, 72, 84))
	var band: Array = TreeGen.band_tiles(t1, 1, trees_cfg)
	check(band.size() >= 20, "band 1 has trees (%d)" % band.size())
	var band_ok := true
	for c in band:
		if not Rect2i(-12, -10, 72, 84).has_point(c):
			band_ok = false
			break
		if Rect2i(0, 0, 48, 64).grow(3).has_point(c):
			band_ok = false
			break
	check(band_ok, "band trees inside the new ring, off the clear strip")


## Tree performance (2026-12-06): the fast paths give the old answers.
func test_perf_paths() -> void:
	print("fast paths = old answers")
	make_harness()
	# A forest big enough that has_source / nearest_grown look at tiles, not the list.
	var n := 0
	for y in range(0, 36, 2):
		for x in range(0, 40, 3):
			if trees.add_tree(Vector2i(x, y)):
				n += 1
	check(n > 100, "a big forest (%d trees)" % n)
	check(trees.chunk_count() >= 4, "drawn in chunks (%d)" % trees.chunk_count())
	trees.tree_at(Vector2i(3, 4)).state = "young"
	var same_src := true
	var same_near := true
	for y in range(-2, 38):
		for x in range(-2, 42):
			for sz in [Vector2i(1, 1), Vector2i(2, 2)]:
				var info := {"origin": Vector2i(x, y), "size": sz, "type": "woodcutter"}
				var brute := false
				var best := {}
				var best_d := INF
				var centre := Vector2(info.origin) + Vector2(info.size) / 2.0
				for t in trees.trees:
					if TreesScript.gap(info, t.tile) <= trees.radius():
						if t.state == "grown":
							brute = true
							var d := Vector2(t.tile).distance_to(centre)
							if d < best_d:
								best_d = d
								best = t
				if trees.has_source(info) != brute:
					same_src = false
				if trees.nearest_grown(info, trees.radius()) != best:
					same_near = false
	check(same_src, "has_source = walking every tree, everywhere")
	check(same_near, "nearest_grown = walking every tree (ties to the first)")
	# economy.is_active keeps its cache with the source_revision hook, and a new
	# or felled tree still turns a Woodcutter on and off.
	make_harness()
	eco.source_revision = trees.get_revision
	check(not eco.is_active(wc), "no tree: Woodcutter inactive (cached)")
	trees.add_tree(Vector2i(26, 22))
	check(eco.is_active(wc), "a tree added: active again (revision moved)")
	trees.clear()
	check(not eco.is_active(wc), "trees cleared: inactive")
	# one terrain_changed_many for a batch, only the tiles that changed
	var got: Array = []
	var singles := [0]
	model.terrain_changed_many.connect(func(cells): got.append(cells.size()))
	model.terrain_changed.connect(func(_c): singles[0] += 1)
	trees.generate([Vector2i(30, 30), Vector2i(32, 30), Vector2i(30, 30), Vector2i(21, 22)])
	check(got == [2] and singles[0] == 0, "one batch signal with the 2 new tiles (%s, %d singles)" % [str(got), singles[0]])
	# a loaded sapling grows (its timer runs without walking every tree)
	trees.load_state([{"tile": [34, 30], "state": "sapling", "grow": 0.0, "hits": 0}])
	trees.tick(float(trees.cfg.grow_seconds) + 0.1)
	check(trees.tree_at(Vector2i(34, 30)).state == "grown", "a loaded sapling grows")


func test_scene_generation() -> void:
	print("trees in the real scene")
	var main: Node = await new_main()
	var t = main.towns[0]
	check(t.trees != null, "trees node exists in village mode")
	var n: int = t.trees.trees.size()
	check(n > 0, "base trees generated (%d)" % n)
	var ok := true
	for tree in t.trees.trees:
		if t.model.terrain_at(tree.tile) != "object":
			ok = false
			break
		if tree.state != "grown":
			ok = false
			break
	check(ok, "every generated tree is a grown tree on object terrain")
	main.free()


func test_army_grid() -> void:
	print("trees block soldiers; a felled tile is free again")
	var main: Node = await new_main()
	var t = main.towns[0]
	t.trees.clear()
	var tile := Vector2i(-1, -1)
	for y in range(4, 30):
		for x in range(4, 44):
			var c := Vector2i(x, y)
			if main.model.is_free(c) and main.army.grid_ok(main.army.astar, c):
				tile = c
				break
		if tile.x >= 0:
			break
	check(tile.x >= 0, "a walkable free tile exists")
	check(t.trees.add_tree(tile), "tree placed on it")
	check(main.army.grid_ok(main.army.astar, tile) == false, "the tree tile is now solid for soldiers")
	check(main.view.walkers.astar.is_point_solid(tile), "and solid for villagers")
	# Fell it by hand: the tile must be walkable and buildable again.
	var e: Dictionary = t.trees.tree_at(tile)
	for i in range(int(t.trees.cfg.hits)):
		t.trees._hit(e)
	check(t.trees.tree_at(tile).is_empty(), "the tree is gone")
	check(t.model.terrain_at(tile) == "" and t.model.is_free(tile), "its tile is free grass again")
	check(main.army.grid_ok(main.army.astar, tile), "soldiers can walk on the felled tile")
	check(not main.view.walkers.astar.is_point_solid(tile), "villagers can walk on it too")
	# generate() puts a batch down in one go (set_terrain_many): soldiers and
	# villagers both see every tile of it as solid.
	var batch: Array = []
	for x in range(4, 44):
		var c := Vector2i(x, 32)
		if main.model.is_free(c) and batch.size() < 5:
			batch.append(c)
	check(t.trees.generate(batch) == batch.size() and batch.size() == 5, "a batch of 5 trees generated")
	var solid := true
	for c in batch:
		if main.army.grid_ok(main.army.astar, c) or not main.view.walkers.astar.is_point_solid(c) or main.model.terrain_at(c) != "object":
			solid = false
	check(solid, "every batch tile is object terrain, solid for soldiers and villagers")
	main.free()


func test_minimap_tree() -> void:
	print("minimap tree colour (every stage)")
	var main: Node = await new_main()
	var t = main.towns[0]
	t.trees.clear()
	var tile := Vector2i(30, 10)
	t.trees.add_tree(tile)
	var col: Color = main.hud.minimap.tile_color(tile)
	check(col.to_html(false) == "2c5534", "a grown tree is dark green on the minimap (%s)" % col.to_html(false))
	t.trees.add_sapling(Vector2i(31, 10))
	var col2: Color = main.hud.minimap.tile_color(Vector2i(31, 10))
	check(col2.to_html(false) == "2c5534", "a sapling uses the tree colour (%s)" % col2.to_html(false))
	t.trees.load_state([{"tile": [32, 10], "state": "young", "grow": 40.0, "hits": 0}])
	var col3: Color = main.hud.minimap.tile_color(Vector2i(32, 10))
	check(col3.to_html(false) == "2c5534", "a young tree uses the tree colour (%s)" % col3.to_html(false))
	main.free()
