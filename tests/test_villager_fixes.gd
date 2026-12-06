extends "res://tests/test_base.gd"
## Villager bug hunt (2026-12-06): the bugs tests/villager_probe.gd found.
##   1. Jobs kept a stale "who works where" answer when a Woodcutter's tree
##      source changed (trees added or loaded after the Woodcutter was staffed).
##   2. A villager got no walker when the best side of its House / workplace
##      was a cut-off pocket, or the nearest House was sealed in, although
##      another side / another House was reachable.
##   3. Every re-plan (any building, any job change, a tree) sent every
##      villager back indoors: they vanished mid-walk even when nothing on
##      their route had changed.
##   godot --headless --path . -s res://tests/test_villager_fixes.gd

const Village := preload("res://scripts/village.gd")
const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const EconomyScript := preload("res://scripts/economy.gd")
const JobsScript := preload("res://scripts/jobs.gd")
const TreesScript := preload("res://scripts/trees.gd")
const WalkersScript := preload("res://scripts/walkers.gd")

var cat: BuildingCatalog
var _made: Array[Node] = []


func _initialize() -> void:
	Village.forced = 1
	TreesScript.forced = 1
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	test_jobs_follow_the_tree_source()
	test_door_in_a_pocket()
	test_sealed_nearest_house()
	test_replan_keeps_walkers()
	test_doors_agree()
	for n in _made:
		n.free()
	Village.forced = -1
	TreesScript.forced = -1
	finish("villager fix tests")


func fresh() -> Array:
	var m := GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	var w = WalkersScript.new()
	w.setup(m, cat)
	_made.append(w)
	return [m, w]


func place(m: GridModel, id: String, at: Vector2i) -> int:
	return m.place(id, at, cat.get_type(id).size)


# --- 1. jobs follow the tree source ------------------------------------------------

func test_jobs_follow_the_tree_source() -> void:
	print("jobs: a Woodcutter whose tree source appears later gets its villager")
	var m := GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	var eco: Economy = EconomyScript.new(m, cat)
	eco.jobs = JobsScript.new(m, cat)
	eco.jobs.pool = 2
	var trees = TreesScript.new()
	_made.append(trees)
	trees.setup(m, cat)
	trees.economy = eco
	trees.jobs = eco.jobs
	eco.source_check = trees.has_source
	eco.source_need_text = trees.need_text
	eco.source_revision = trees.get_revision
	place(m, "storehouse", Vector2i(21, 22))
	place(m, "house", Vector2i(21, 18))
	var wc := place(m, "woodcutter", Vector2i(25, 22))
	var w = WalkersScript.new()
	_made.append(w)
	w.setup(m, cat)
	w.jobs = eco.jobs
	eco.jobs.changed.connect(w.replan)
	eco.jobs.set_count("woodcutter", 1)
	check(not eco.is_active(wc), "no tree yet: the Woodcutter is not active")
	check(eco.jobs.filled(wc) == 0, "no tree yet: nobody works there")
	check(w.walkers.is_empty(), "no tree yet: no walker")
	trees.add_tree(Vector2i(26, 22))   # the source appears
	check(eco.is_active(wc), "tree planted: the Woodcutter is active")
	check(eco.jobs.filled(wc) == 1, "tree planted: its villager works there at once (filled %d)" % eco.jobs.filled(wc))
	check(float(eco.production_rates().get("wood", 0.0)) > 0.0, "tree planted: it makes Wood")
	eco.tick(0.1)   # the pool tells the walkers
	check(w.walkers.size() == 1 and int(w.walkers[0].work) == wc, "tree planted: a walker walks to it (walkers %d)" % w.walkers.size())
	# and the other way round: the tree set goes away
	trees.clear()
	check(eco.jobs.filled(wc) == 0, "trees cleared: nobody works there (filled %d)" % eco.jobs.filled(wc))
	eco.tick(0.1)
	check(w.walkers.is_empty(), "trees cleared: the walker is gone (walkers %d)" % w.walkers.size())


# --- 2. doors and houses ---------------------------------------------------------------

## Houses with their right-hand doors sealed into a 1x2 pocket by ponds; the
## Farm is to the right, so the best door is in the pocket. The other sides are open.
func test_door_in_a_pocket() -> void:
	print("walkers: the best door is a cut-off pocket, another side is open")
	var mw := fresh()
	var m: GridModel = mw[0]
	var w = mw[1]
	var house := place(m, "house", Vector2i(4, 4))
	for p in [Vector2i(6, 3), Vector2i(7, 4), Vector2i(7, 5), Vector2i(6, 6)]:
		place(m, "pond", p)
	var farm := place(m, "farm", Vector2i(14, 4))
	w.rebuild()
	check(w.walkers.size() == 1, "one villager for the Farm even though the House's best door is cut off (walkers %d)" % w.walkers.size())
	if w.walkers.size() == 1:
		var v: Dictionary = w.walkers[0]
		check(int(v.home) == house and int(v.work) == farm, "it lives in the House and works at the Farm")
		check(not w.path_between(v.path[0], v.path[v.path.size() - 1]).is_empty(), "its route is walkable")


## The nearest House is sealed in completely (no door at all); a second House is reachable.
func test_sealed_nearest_house() -> void:
	print("walkers: the nearest House is sealed in, the next one is not")
	var mw := fresh()
	var m: GridModel = mw[0]
	var w = mw[1]
	var near := place(m, "house", Vector2i(4, 4))
	for p in [Vector2i(4, 3), Vector2i(5, 3), Vector2i(4, 6), Vector2i(5, 6), Vector2i(3, 4), Vector2i(3, 5), Vector2i(6, 4), Vector2i(6, 5)]:
		place(m, "pond", p)
	var far := place(m, "house", Vector2i(4, 12))
	var farm := place(m, "farm", Vector2i(14, 4))
	w.rebuild()
	check(w.walkers.size() == 1, "the Farm's villager lives in the second House (walkers %d)" % w.walkers.size())
	if w.walkers.size() == 1:
		check(int(w.walkers[0].home) == far, "its home is the reachable House #%d, not the sealed #%d (home %d)" % [far, near, int(w.walkers[0].home)])
		check(int(w.walkers[0].work) == farm, "it works at the Farm")


# --- 3. a re-plan keeps villagers whose route did not change ----------------------------

func test_replan_keeps_walkers() -> void:
	print("walkers: an unrelated re-plan leaves walking villagers alone")
	var mw := fresh()
	var m: GridModel = mw[0]
	var w = mw[1]
	place(m, "house", Vector2i(2, 5))
	place(m, "farm", Vector2i(14, 5))
	w.rebuild()
	check(w.walkers.size() == 1, "one villager")
	var v: Dictionary = w.walkers[0]
	v.wait = 0.0
	for i in 300:   # 5 s: well on its way
		w.step(v, 1.0 / 60.0)
	var pos: Vector2 = v.pos
	var idx: int = v.idx
	check(idx > 2 and w.is_outside(v), "it is outside, %d tiles along" % idx)
	place(m, "pond", Vector2i(30, 30))   # far from its route: re-plans
	check(w.walkers.size() == 1, "still one villager after the re-plan")
	var v2: Dictionary = w.walkers[0]
	check(v2.pos == pos and v2.idx == idx and w.is_outside(v2), "it did not vanish: same spot %s (now %s, idx %d -> %d, outside %s)" % [pos, v2.pos, idx, v2.idx, w.is_outside(v2)])
	# walk a long way, turn round at the Farm, then re-plan on the way back
	for i in 60 * 40:
		w.step(v2, 1.0 / 60.0)
	var back_pos: Vector2 = v2.pos
	var back_flag: bool = v2.back
	m.remove_at(Vector2i(30, 30))
	var v3: Dictionary = w.walkers[0]
	check(v3.pos == back_pos and v3.back == back_flag, "after a turn-round the villager also keeps its place (back %s, pos %s -> %s)" % [back_flag, back_pos, v3.pos])
	# a building ON its route: it must be re-routed, not walk through it
	for i in 60 * 3:
		w.step(v3, 1.0 / 60.0)
	var ahead: Vector2i = Vector2i.ZERO
	for k in range(v3.idx + 1, v3.path.size() - 1):
		var c: Vector2i = v3.path[k]
		if m.building_at(c) == GridModel.NO_BUILDING:
			ahead = c
			break
	check(ahead != Vector2i.ZERO, "found a free route tile ahead")
	place(m, "pond", ahead)
	var v4: Dictionary = w.walkers[0]
	check(not v4.path.has(ahead), "a pond on its route: the new route avoids %s" % ahead)
	for tile in v4.path:
		check(w.is_walkable(tile), "route tile %s is walkable" % tile)
		if not w.is_walkable(tile):
			break
	# a new workplace: the old villager keeps walking, the new one starts indoors
	var before: Vector2 = w.walkers[0].pos
	var idx_before: int = w.walkers[0].idx
	place(m, "quarry", Vector2i(14, 12))
	check(w.walkers.size() >= 2, "a Quarry adds its villagers (walkers %d)" % w.walkers.size())
	check(w.walkers[0].pos == before and w.walkers[0].idx == idx_before, "the Farm villager did not restart when a Quarry appeared")
	check(not w.is_outside(w.walkers[w.walkers.size() - 1]), "the newcomer starts indoors")


# --- doors_of() is door_of() with the runners-up ----------------------------------------

func test_doors_agree() -> void:
	print("walkers: doors_of()[0] is door_of() everywhere")
	var mw := fresh()
	var m: GridModel = mw[0]
	var w = mw[1]
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var types := ["house", "farm", "quarry", "woodcutter", "road", "pond", "market", "wall"]
	for i in 120:
		place(m, types[rng.randi() % types.size()], Vector2i(rng.randi_range(2, 36), rng.randi_range(2, 30)))
	w.rebuild()
	var same := 0
	var diff := 0
	var all := m.get_all_buildings()
	for id in all:
		var toward := Vector2(rng.randi_range(0, 40), rng.randi_range(0, 30))
		var one: Vector2i = w.door_of(id, toward)
		var many: Array[Vector2i] = w.doors_of(id, toward)
		if (one == w.NO_DOOR and many.is_empty()) or (not many.is_empty() and many[0] == one):
			same += 1
		else:
			diff += 1
			print("  differs: #%d door_of %s doors_of %s" % [id, one, many])
	check(diff == 0 and same > 20, "doors_of()[0] equals door_of() for %d buildings (%d differ)" % [all.size(), diff])
