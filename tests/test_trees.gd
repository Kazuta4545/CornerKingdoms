extends "res://tests/test_base.gd"
## Trees (village mode): the chop cycle. A Woodcutter near a Storehouse with a
## villager at work chops the nearest standing tree within tree_radius: one hit
## per hit_seconds, 3 hits, each flashing white and hopping the tree, then it
## falls to a stump and regrows after regrow_seconds. The source gate is static:
## a tree tile (standing or stump) within radius keeps the Woodcutter active.
##   godot --headless --path . -s res://tests/test_trees.gd

const Village := preload("res://scripts/village.gd")
const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const EconomyScript := preload("res://scripts/economy.gd")
const JobsScript := preload("res://scripts/jobs.gd")
const TreesScript := preload("res://scripts/trees.gd")

var cat: BuildingCatalog
var model: GridModel
var eco: Economy
var trees
var wc: int


func _initialize() -> void:
	Village.forced = 1
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	test_place()
	test_source_gate()
	test_chop_cycle()
	test_no_worker()
	test_save_roundtrip()
	Village.forced = -1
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
	eco.source_check = trees.has_source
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
	check(trees.tree_at(Vector2i(26, 22)).state == "standing", "standing at first")
	check(not trees.add_tree(Vector2i(21, 22)), "a tree on the Storehouse is refused")


func test_source_gate() -> void:
	print("source gate")
	make_harness()
	check(not trees.has_source(info_at(Vector2i(25, 22))), "no tree: no source")
	trees.add_tree(Vector2i(26, 22))
	check(trees.has_source(info_at(Vector2i(25, 22))), "tree at gap 1: source")
	check(not trees.has_source(info_at(Vector2i(30, 22))), "tree at gap 4: no source (radius 3)")
	trees.tree_at(Vector2i(26, 22)).state = "stump"
	check(trees.has_source(info_at(Vector2i(25, 22))), "a stump still counts (static gate)")


func test_chop_cycle() -> void:
	print("chop cycle")
	make_harness()
	trees.add_tree(Vector2i(26, 22))
	var t: Dictionary = trees.tree_at(Vector2i(26, 22))
	var hs := float(trees.cfg.hit_seconds)
	check(eco.is_working(wc), "Woodcutter works (Storehouse near + tree source)")
	trees.tick(hs)
	check(int(t.hits) == 1 and t.state == "standing", "1 hit, still standing")
	check(t.flash > 0.0 and t.hop > 0.0, "flash + hop on the hit")
	trees.tick(hs)
	check(int(t.hits) == 2, "2 hits")
	trees.tick(hs)
	check(t.state == "stump", "3 hits: falls to a stump")
	check(int(t.hits) == 3, "hit count 3")
	var rs := float(trees.cfg.regrow_seconds)
	trees.tick(rs - 0.1)
	check(t.state == "stump", "still a stump just before regrow")
	trees.tick(0.2)
	check(t.state == "standing" and int(t.hits) == 0, "regrown to standing, hits reset")


func test_no_worker() -> void:
	print("no worker, no chop")
	make_harness()
	trees.add_tree(Vector2i(26, 22))
	var t: Dictionary = trees.tree_at(Vector2i(26, 22))
	eco.jobs.set_count("woodcutter", 0)
	trees.tick(float(trees.cfg.hit_seconds) * 4.0)
	check(int(t.hits) == 0 and t.state == "standing", "unchopped without a worker")
	check(int(eco.jobs.filled(wc)) == 0, "no worker at the Woodcutter")


func test_save_roundtrip() -> void:
	print("save + load")
	make_harness()
	trees.add_tree(Vector2i(26, 22))
	var t: Dictionary = trees.tree_at(Vector2i(26, 22))
	t.state = "stump"
	t.regrow = 12.0
	var s: Array = trees.save_state()
	var t2 = TreesScript.new()
	t2.setup(model, cat)
	t2.load_state(s)
	check(t2.trees.size() == 1, "one tree back")
	check(t2.tree_at(Vector2i(26, 22)).state == "stump", "state restored")
	check(near(float(t2.tree_at(Vector2i(26, 22)).regrow), 12.0), "regrow timer restored")
	check(model.terrain_at(Vector2i(26, 22)) == "object", "terrain restored on load")
