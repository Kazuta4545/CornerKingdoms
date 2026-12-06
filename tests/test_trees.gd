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
const TreeGen := preload("res://scripts/tree_gen.gd")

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
	eco.source_check = trees.has_source
	eco.source_need_text = trees.need_text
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


## Chop progress is part of the save: a tree chopped once is still chopped once
## after a load (it used to come back fresh, hits = 0).
func test_save_hits() -> void:
	print("save + load keeps chop progress")
	make_harness()
	trees.add_tree(Vector2i(26, 22))
	var t: Dictionary = trees.tree_at(Vector2i(26, 22))
	trees.tick(float(trees.cfg.hit_seconds))
	check(int(t.hits) == 1 and t.state == "standing", "chopped once")
	var s: Array = trees.save_state()
	var t2 = TreesScript.new()
	t2.setup(model, cat)
	t2.load_state(s)
	check(int(t2.tree_at(Vector2i(26, 22)).hits) == 1, "hits restored after load (%d)" % int(t2.tree_at(Vector2i(26, 22)).hits))
	# A standing tree never loads at `hits` — that is the stump state.
	t2.load_state([{"tile": [26, 22], "state": "standing", "regrow": 0.0, "hits": 99}])
	check(int(t2.tree_at(Vector2i(26, 22)).hits) == int(t2.cfg.hits) - 1,
		"a standing tree clamps to hits - 1 (%d)" % int(t2.tree_at(Vector2i(26, 22)).hits))
	# A stump loads as a full stump, whatever the stored count.
	t2.load_state([{"tile": [26, 22], "state": "stump", "regrow": 12.0, "hits": 0}])
	check(t2.tree_at(Vector2i(26, 22)).state == "stump" and int(t2.tree_at(Vector2i(26, 22)).hits) == int(t2.cfg.hits),
		"a stump loads as a stump with hits = %d" % int(t2.tree_at(Vector2i(26, 22)).hits))
	# An old save (no hits key) still loads: a fresh standing tree.
	t2.load_state([{"tile": [26, 22], "state": "standing", "regrow": 0.0}])
	check(int(t2.tree_at(Vector2i(26, 22)).hits) == 0, "an old save without the key loads at 0")


## The Auto panel's reason for an idle Woodcutter names BOTH rules.
func test_need_text() -> void:
	print("the reason text names the tree")
	make_harness()
	var why: String = eco.need_text(cat.get_type("woodcutter"))
	check(why == "a Storehouse within 6 tiles and a tree within 3 tiles", "Woodcutter reason: '%s'" % why)
	check(why.find("tree") >= 0, "the reason names the tree")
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
	t.model = GridModelScript.new(48, 40)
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
	check(a.size() >= 30, "about 48 trees on 48x40 (got %d)" % a.size())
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
	t1.model.grow_to(Rect2i(-12, -10, 72, 60))
	var band: Array = TreeGen.band_tiles(t1, 1, trees_cfg)
	check(band.size() >= 20, "band 1 has trees (%d)" % band.size())
	var band_ok := true
	for c in band:
		if not Rect2i(-12, -10, 72, 60).has_point(c):
			band_ok = false
			break
		if Rect2i(0, 0, 48, 40).grow(3).has_point(c):
			band_ok = false
			break
	check(band_ok, "band trees inside the new ring, off the clear strip")


## Tree performance (2026-12-06): the fast paths give the old answers.
func test_perf_paths() -> void:
	print("fast paths = old answers")
	make_harness()
	# A forest big enough that has_source / nearest_standing look at tiles, not the list.
	var n := 0
	for y in range(0, 36, 2):
		for x in range(0, 40, 3):
			if trees.add_tree(Vector2i(x, y)):
				n += 1
	check(n > 100, "a big forest (%d trees)" % n)
	check(trees.chunk_count() >= 4, "drawn in chunks (%d)" % trees.chunk_count())
	trees.tree_at(Vector2i(3, 4)).state = "stump"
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
						brute = true
						if t.state == "standing":
							var d := Vector2(t.tile).distance_to(centre)
							if d < best_d:
								best_d = d
								best = t
				if trees.has_source(info) != brute:
					same_src = false
				if trees.nearest_standing(info, trees.radius()) != best:
					same_near = false
	check(same_src, "has_source = walking every tree, everywhere")
	check(same_near, "nearest_standing = walking every tree (ties to the first)")
	# economy.is_active keeps its cache with the source_revision hook, and a new
	# or removed tree still turns a Woodcutter on and off.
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
	# a loaded stump regrows (its timer runs without walking every tree)
	trees.load_state([{"tile": [34, 30], "state": "stump", "regrow": 1.0, "hits": 3}])
	trees.tick(1.1)
	check(trees.tree_at(Vector2i(34, 30)).state == "standing", "a loaded stump regrows")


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
	check(ok, "every tree on object terrain")
	main.free()


func test_army_grid() -> void:
	print("trees block soldiers")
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
	print("minimap tree colour")
	var main: Node = await new_main()
	var t = main.towns[0]
	t.trees.clear()
	var tile := Vector2i(30, 10)
	t.trees.add_tree(tile)
	var col: Color = main.hud.minimap.tile_color(tile)
	check(col.to_html(false) == "2c5534", "a tree is dark green on the minimap (%s)" % col.to_html(false))
	main.free()
