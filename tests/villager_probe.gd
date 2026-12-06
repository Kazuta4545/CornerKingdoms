extends SceneTree
## Villager probe (not a pass/fail suite): plays a real village-mode game with
## trees ON in simulated time (0.1 s steps, real rules, own seed) for 12+
## minutes and checks every simulated second that the walkers, the carriers
## and the job pool agree with the map. It also pokes the village on purpose:
## a tree on a walker's path, a building on a path, a demolished workplace,
## map growth, a save + load while villagers are walking, and a random
## fuzz of placements / demolitions / trees / job changes.
##   godot --headless --path . -s res://tests/villager_probe.gd [-- --seed=7 --quick]
## Prints a table: check name -> number of seconds it was violated + the first
## examples. Exit code 0 always (it is an investigation tool); `PROBE: N
## violation kinds` is the last line.

const DT := 0.1
const TILE := 16
const KEEP := Vector2i(22, 18)

var main: Node
var t := 0.0
var seed_n := 1
var quick := false
var rng := RandomNumberGenerator.new()
var viol: Dictionary = {}          ## name -> {"n": checks failed, "ex": [first examples]}
var checks := 0
var _track: Dictionary = {}        ## walker/carrier instance id -> {"pos", "since"}
var replans := 0
var arrived := 0
var left := 0
var _secs := 0.0
var log_lines: PackedStringArray = []
var _hooked: Node = null


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	quick = args.has("--quick")
	for a in args:
		if a.begins_with("--seed="):
			seed_n = int(a.substr(7))
	rng.seed = seed_n
	load("res://scripts/village.gd").forced = 1
	load("res://scripts/trees.gd").forced = 1
	_run.call_deferred()


func note(text: String) -> void:
	var line := "%5d s  %s" % [int(t), text]
	log_lines.append(line)
	print(line)


func bad(name: String, msg: String) -> void:
	var v: Dictionary = viol.get(name, {"n": 0, "ex": []})
	v.n += 1
	if v.ex.size() < 3 and not v.ex.has(msg):
		v.ex.append("t=%d %s" % [int(t), msg])
	viol[name] = v


# --- the village ------------------------------------------------------------

func fresh_main(state := {}) -> Node:
	SettingsStore.default_path = "user://probe_settings.cfg"
	if not state.is_empty():
		SaveGame.pending = {"state": state, "label": "probe load", "scale": 1}
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	await process_frame
	m.set_process(false)
	m.army.animate = false
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.research.set_process(false)
	m.dungeons.set_process(false)
	m.view.animate = false          # walkers + carriers: this script steps them
	_hook(m)
	return m


func _hook(m: Node) -> void:
	_track.clear()
	m.view.walkers.replanned.connect(func(): replans += 1)
	m.economy.jobs.arrived.connect(func(): arrived += 1)
	m.economy.jobs.left.connect(func(_r): left += 1)


func rich() -> void:
	var r: ResourceManager = main.economy.resources
	for id in ["food", "wood", "stone", "gold"]:
		r.caps.erase(id)
		r.stock[id] = 3000.0


func place(type: String, at: Vector2i) -> bool:
	return main.economy.try_place(main.catalog.get_type(type), at) == ""


func tick() -> void:
	main.town.tick(DT)
	var w = main.view.walkers
	for wk in w.walkers:
		w.step(wk, DT)
	var c = main.view.carriers
	for ck in c.carriers:
		c.step(ck, DT)
	main.army.step(DT)
	t += DT
	_secs += DT
	if _secs >= 1.0:
		_secs -= 1.0
		check_all()


func run_for(sec: float) -> void:
	var end := t + sec
	while t < end:
		tick()


# --- invariants -------------------------------------------------------------

func solid_by_model(c: Vector2i) -> String:
	var m: GridModel = main.model
	if not m.in_bounds(c):
		return "out of the map"
	var tr := m.terrain_at(c)
	if tr != "":
		return "terrain " + tr
	var id := m.building_at(c)
	if id != GridModel.NO_BUILDING:
		var ty: Dictionary = main.catalog.get_type(m.get_building(id).type)
		if not ty.has("walk_cost"):
			return "building " + str(ty.id)
	return ""


func tile_of(p: Vector2) -> Vector2i:
	return Vector2i((p / TILE).floor())


func check_path(who: String, key: int, e: Dictionary, label: String) -> void:
	var path: Array = e.path
	# 1. every tile of the stored route is still walkable
	for c in path:
		var why := solid_by_model(c)
		if why != "":
			bad(who + "_path_through_solid", "%s %s route tile %s is %s" % [label, who, c, why])
			break
	# 2. the position is inside the map and on a route tile
	var tl := tile_of(e.pos)
	if not main.model.in_bounds(tl):
		bad(who + "_out_of_bounds", "%s at %s (tile %s)" % [label, e.pos, tl])
	var here_ok := false
	for i in [e.idx, e.idx + 1]:
		if i >= 0 and i < path.size() and path[i] == tl:
			here_ok = true
	if not here_ok:
		bad(who + "_off_route", "%s tile %s idx %d route %s..%s" % [label, tl, e.idx, path[0], path[path.size() - 1]])
	var why := solid_by_model(tl)
	if why != "":
		bad(who + "_standing_in_solid", "%s tile %s is %s" % [label, tl, why])
	if path.size() < 2:
		bad(who + "_zero_length_route", "%s: home and work share the door tile %s (it pops in and out in place)" % [label, path[0]])
		return
	# 3. stuck: same spot for 20 s
	var tr: Dictionary = _track.get(key, {})
	if tr.is_empty() or tr.pos != e.pos:
		_track[key] = {"pos": e.pos, "since": t}
	elif t - float(tr.since) > 20.0 and not (who == "carrier" and not main.economy.is_working(e.src)):
		bad(who + "_stuck_20s", "%s at %s since t=%d (wait %.1f, route len %d)" % [label, e.pos, int(tr.since), float(e.wait), path.size()])
		_track[key] = {"pos": e.pos, "since": t}


func expected_walkers() -> Dictionary:
	var jobs: Jobs = main.economy.jobs
	var all: Dictionary = main.model.get_all_buildings()
	var want := 0
	var beds := 0
	for id in all:
		var ty: Dictionary = main.catalog.get_type(all[id].type)
		beds += int(ty.get("population", 0))
		want += mini(int(ty.get("workers", 0)), jobs.filled(id))
	return {"want": want, "beds": beds}


## For every workplace with fewer walkers than filled slots: why.
func why_missing() -> String:
	var wk = main.view.walkers
	var jobs: Jobs = main.economy.jobs
	var out: Array = []
	var have: Dictionary = {}
	for w in wk.walkers:
		have[w.work] = int(have.get(w.work, 0)) + 1
	var all: Dictionary = main.model.get_all_buildings()
	for id in all:
		var ty: Dictionary = main.catalog.get_type(all[id].type)
		var f := mini(int(ty.get("workers", 0)), jobs.filled(id))
		if f > int(have.get(id, 0)):
			var any_home := false
			for hid in all:
				if int(main.catalog.get_type(all[hid].type).get("population", 0)) > 0 and connected_by_any_door(id, hid):
					any_home = true
					break
			if any_home:
				bad("walker_missing_but_a_home_is_reachable", "#%d %s at %s: %d filled, %d walkers, the preferred door is cut off but another door reaches a House" % [id, ty.id, all[id].origin, f, int(have.get(id, 0))])
			var door: Vector2i = wk.door_of(id, Vector2(all[id].origin))
			out.append("#%d %s at %s: %d filled, %d walkers, door %s, door walkable %s" % [id, ty.id, all[id].origin, f, int(have.get(id, 0)), door, wk.is_walkable(door) if door != wk.NO_DOOR else "-"])
			var reach := 0
			var nearest := -1
			var nd := INF
			for hid in all:
				if int(main.catalog.get_type(all[hid].type).get("population", 0)) <= 0:
					continue
				var d := Vector2(all[hid].origin).distance_to(Vector2(all[id].origin))
				var hd: Vector2i = wk.door_of(hid, Vector2(all[id].origin))
				var ok: bool = hd != wk.NO_DOOR and door != wk.NO_DOOR and not wk.path_between(door, hd).is_empty()
				if ok:
					reach += 1
				if d < nd:
					nd = d
					nearest = hid
			if not _ascii_done:
				_ascii_done = true
				var marks := {wk.door_of(id, wk._center(nearest)): "a", wk.door_of(nearest, wk._center(id)): "b", Vector2i(all[id].origin): "*"}
				print("MAP around #%d (%s at %s), a = its door, b = nearest home #%d door, * = origin, T tree, ~ water, = road, letters = buildings:
%s" % [id, ty.id, all[id].origin, nearest, ascii_map(all[id].origin, marks, 8)])
			var da: Vector2i = wk.door_of(nearest, wk._center(id))
			var db: Vector2i = wk.door_of(id, wk._center(nearest))
			out.append("  route to nearest home: door %s -> %s path %d" % [da, db, wk.path_between(da, db).size()])
			out.append("  reachable homes %d; nearest home #%d at %s door %s" % [reach, nearest, all[nearest].origin, wk.door_of(nearest, Vector2(all[id].origin))])
	return "; ".join(out)


var _ascii_done := false


## Every walkable tile touching building `id` (any side, not only the best one).
func all_doors(id: int) -> Array:
	var info: Dictionary = main.model.get_building(id)
	var out: Array = []
	for cell in main.model.footprint(info.origin, info.size):
		for dir in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP]:
			var n: Vector2i = cell + dir
			if main.model.building_at(n) != id and main.view.walkers.is_walkable(n) and not out.has(n):
				out.append(n)
	return out


## Is there ANY route between a door of `a` and a door of `b`?
func connected_by_any_door(a: int, b: int) -> bool:
	var wk = main.view.walkers
	for da in all_doors(a):
		for db in all_doors(b):
			if not wk.path_between(da, db).is_empty():
				return true
	return false


func ascii_map(c: Vector2i, marks: Dictionary, r := 7) -> String:
	var rows: Array = []
	for y in range(c.y - r, c.y + r + 1):
		var row := ""
		for x in range(c.x - r, c.x + r + 1):
			var cell := Vector2i(x, y)
			var ch := "."
			if marks.has(cell):
				ch = marks[cell]
			elif not main.model.in_bounds(cell):
				ch = " "
			elif main.model.terrain_at(cell) == "object":
				ch = "T"
			elif main.model.terrain_at(cell) != "":
				ch = "~"
			elif main.model.building_at(cell) != 0:
				var ty: Dictionary = main.catalog.get_type(main.model.get_building(main.model.building_at(cell)).type)
				ch = "=" if ty.has("walk_cost") else str(ty.id).left(1).to_upper()
			row += ch
		rows.append(row)
	return "
".join(rows)


func check_all() -> void:
	checks += 1
	var jobs: Jobs = main.economy.jobs
	var wk = main.view.walkers
	var cr = main.view.carriers
	var model: GridModel = main.model
	# --- pool and jobs
	if jobs.pool < 0:
		bad("pool_negative", str(jobs.pool))
	if jobs.idle() < 0 or jobs.pool - jobs.employed() < 0:
		bad("idle_negative", "pool %d employed %d" % [jobs.pool, jobs.employed()])
	for j in jobs.ids():
		if jobs.count(j) < 0:
			bad("assigned_negative", "%s %d" % [j, jobs.count(j)])
		if jobs.count(j) > jobs.slots(j):
			bad("assigned_over_slots", "%s %d > %d" % [j, jobs.count(j), jobs.slots(j)])
	# cached allocation equals a fresh one (is_active can change without a _touch)
	var cached: Dictionary = jobs._filled.duplicate()
	var was_dirty: bool = jobs._dirty
	if not was_dirty:
		jobs._allocate()
		var fresh_filled: Dictionary = jobs._filled
		if fresh_filled != cached:
			bad("jobs_filled_cache_stale", "cached %s fresh %s" % [cached, fresh_filled])
		jobs._filled = cached
		jobs._dirty = false
	# --- walkers vs the pool
	var ex := expected_walkers()
	var cap := mini(int(ex.want), wk.MAX_WALKERS)
	if wk.walkers.size() > cap:
		bad("walkers_more_than_filled_slots", "%d walkers, %d filled slots" % [wk.walkers.size(), ex.want])
	elif wk.walkers.size() < mini(cap, int(ex.beds)):
		bad("walkers_fewer_than_filled_slots", "%d walkers, %d filled slots, %d beds, cap %d; %s" % [wk.walkers.size(), ex.want, ex.beds, wk.MAX_WALKERS, why_missing()])
	var per_work: Dictionary = {}
	for i in wk.walkers.size():
		var w: Dictionary = wk.walkers[i]
		if not model.buildings_view().has(w.home) or not model.buildings_view().has(w.work):
			bad("walker_for_removed_building", "home %d work %d" % [w.home, w.work])
			continue
		per_work[w.work] = int(per_work.get(w.work, 0)) + 1
		check_path("walker", i * 1000 + int(w.work), w, "walker#%d %s->%s" % [i, w.home, w.work])
	for id in per_work:
		if per_work[id] > jobs.filled(id):
			bad("workplace_has_more_walkers_than_workers", "building %d: %d walkers, %d filled" % [id, per_work[id], jobs.filled(id)])
	# --- carriers vs producers
	var depots: Array[int] = cr.depots()
	var want_c := 0
	if not depots.is_empty():
		var ids: Array = model.get_all_buildings().keys()
		ids.sort()
		for id in ids:
			var item := str(main.catalog.get_type(model.get_building(id).type).get("carries", ""))
			if item != "" and jobs.filled(id) > 0 and not cr.route_for(id, depots).is_empty():
				want_c += 1
	want_c = mini(want_c, cr.MAX_CARRIERS)
	if cr.carriers.size() < cr.MAX_CARRIERS and not depots.is_empty():
		var have_src: Dictionary = {}
		for c in cr.carriers:
			have_src[c.src] = true
		var ids2: Array = model.get_all_buildings().keys()
		for id in ids2:
			var item2 := str(main.catalog.get_type(model.get_building(id).type).get("carries", ""))
			if item2 != "" and jobs.filled(id) > 0 and not have_src.has(id):
				for d in depots:
					if connected_by_any_door(id, d):
						bad("carrier_missing_but_a_depot_is_reachable", "producer #%d at %s has a worker and no carrier; another door reaches Storehouse #%d" % [id, model.get_building(id).origin, d])
						break
	if cr.carriers.size() != want_c:
		bad("carriers_count_mismatch", "%d carriers, expected %d" % [cr.carriers.size(), want_c])
	for i in cr.carriers.size():
		var c: Dictionary = cr.carriers[i]
		if not model.buildings_view().has(c.src) or not model.buildings_view().has(c.depot):
			bad("carrier_for_removed_building", "src %d depot %d" % [c.src, c.depot])
			continue
		if jobs.filled(c.src) <= 0:
			bad("carrier_without_worker", "src %d" % c.src)
		check_path("carrier", 500000 + i * 1000 + int(c.src), c, "carrier#%d %s->%s" % [i, c.src, c.depot])
	# --- no wild positions at all: the picture of a walker must be on land
	if wk.walkers.size() > 0 and int(jobs.pool) < wk.walkers.size():
		bad("more_walkers_than_pool", "%d walkers, pool %d" % [wk.walkers.size(), jobs.pool])
	# --- astar vs a full rebuild: the incremental grid equals a fresh one
	if int(t) % 15 == 0:
		check_astar()


func check_astar() -> void:
	var wk = main.view.walkers
	var land: Rect2i = main.model.bounds
	var diff := 0
	var first := ""
	for y in range(land.position.y, land.end.y):
		for x in range(land.position.x, land.end.x):
			var c := Vector2i(x, y)
			var solid := solid_by_model(c) != ""
			if wk.astar.is_point_solid(c) != solid:
				diff += 1
				if first == "":
					first = "%s astar_solid=%s model=%s" % [c, wk.astar.is_point_solid(c), solid_by_model(c)]
	if diff > 0:
		bad("astar_differs_from_map", "%d tiles, first %s" % [diff, first])


# --- poking the village --------------------------------------------------------

func outside_walker() -> Dictionary:
	for w in main.view.walkers.walkers:
		if main.view.walkers.is_outside(w) and w.path.size() > 5 and w.idx + 2 < w.path.size() - 1:
			return w
	return {}


func positions_snapshot() -> Array:
	var out: Array = []
	for w in main.view.walkers.walkers:
		out.append([w.home, w.work, w.pos, main.view.walkers.is_outside(w)])
	return out


func outside_count() -> int:
	var n := 0
	for w in main.view.walkers.walkers:
		if main.view.walkers.is_outside(w):
			n += 1
	return n


func poke_tree_on_path() -> void:
	var w := outside_walker()
	if w.is_empty():
		note("poke tree on path: no walker outside with a long route, skipped")
		return
	var before := outside_count()
	var total: int = main.view.walkers.walkers.size()
	var tile: Vector2i = w.path[w.idx + 2]
	var ok := false
	for i in range(w.idx + 1, w.path.size() - 1):
		tile = w.path[i]
		if main.town.trees.add_tree(tile):
			ok = true
			break
	check_all()
	note("tree on walker's path tile %s (added %s): walkers outside %d -> %d of %d; walker count %d -> %d" % [tile, ok, before, outside_count(), total, total, main.view.walkers.walkers.size()])
	run_for(2.0)


func poke_tree_far_away() -> void:
	var before := outside_count()
	var total: int = main.view.walkers.walkers.size()
	var tile := Vector2i(KEEP.x + 18, KEEP.y + 14)
	var n := 0
	while n < 20 and not main.town.trees.add_tree(tile + Vector2i(n % 5, n / 5)):
		n += 1
	check_all()
	note("tree planted far from every route: walkers outside %d -> %d of %d (replans so far %d)" % [before, outside_count(), total, replans])
	run_for(2.0)


func poke_building_on_path() -> void:
	var w := outside_walker()
	if w.is_empty():
		note("poke building on path: no walker outside, skipped")
		return
	var tile: Vector2i = w.path[w.idx + 2]
	var placed := false
	if main.model.building_at(tile) == GridModel.NO_BUILDING:
		rich()
		placed = place("house", tile)
	check_all()
	note("house placed on a route tile %s: %s; walkers %d" % [tile, placed, main.view.walkers.walkers.size()])
	run_for(2.0)


func poke_remove_workplace() -> void:
	var all: Dictionary = main.model.get_all_buildings()
	var ids := all.keys()
	ids.sort()
	for id in ids:
		var ty: Dictionary = main.catalog.get_type(all[id].type)
		if int(ty.get("workers", 0)) > 0 and ty.get("removable", true):
			var info: Dictionary = all[id]
			var j: Jobs = main.economy.jobs
			var before := [j.pool, j.employed(), main.view.walkers.walkers.size(), main.view.carriers.carriers.size()]
			var why: String = main.economy.try_remove(info.origin)
			check_all()
			note("removed %s #%d: '%s'; pool/employed/walkers/carriers %s -> %s" % [info.type, id, why, before, [j.pool, j.employed(), main.view.walkers.walkers.size(), main.view.carriers.carriers.size()]])
			run_for(2.0)
			return


func poke_growth() -> void:
	var before: Rect2i = main.model.bounds
	var n: int = main.view.walkers.walkers.size()
	var wsn := outside_count()
	main.growth.grow_next(false)
	await process_frame
	check_all()
	note("map growth %s -> %s: walkers %d -> %d (outside %d -> %d)" % [before, main.model.bounds, n, main.view.walkers.walkers.size(), wsn, outside_count()])
	run_for(3.0)


func poke_save_load() -> void:
	var j: Jobs = main.economy.jobs
	var snap := {"pool": j.pool, "assigned": j.assigned.duplicate(), "walkers": main.view.walkers.walkers.size(),
		"carriers": main.view.carriers.carriers.size(), "buildings": main.model.get_all_buildings().size(),
		"trees": main.town.trees.trees.size(), "bounds": main.model.bounds}
	var state: Dictionary = main.collect_state()
	state = JSON.parse_string(JSON.stringify(JSON.from_native(state)))
	state = JSON.to_native(state)
	main.queue_free()
	main = null
	await process_frame
	main = await fresh_main(state)
	await process_frame
	var j2: Jobs = main.economy.jobs
	var after := {"pool": j2.pool, "assigned": j2.assigned.duplicate(), "walkers": main.view.walkers.walkers.size(),
		"carriers": main.view.carriers.carriers.size(), "buildings": main.model.get_all_buildings().size(),
		"trees": main.town.trees.trees.size(), "bounds": main.model.bounds}
	check_all()
	for k in snap:
		if snap[k] != after[k]:
			bad("save_load_changed_" + k, "%s -> %s" % [snap[k], after[k]])
	note("save + load mid-walk: before %s | after %s" % [snap, after])
	run_for(3.0)


func poke_leave(kind: String) -> void:
	var j: Jobs = main.economy.jobs
	var p0 := j.pool
	var l0 := left
	var a0 := arrived
	if kind == "hungry":
		for id in main.model.get_all_buildings().keys():
			var info: Dictionary = main.model.get_building(id)
			if not info.is_empty() and info.type == "farm":
				main.economy.try_remove(info.origin)
		main.economy.resources.stock["food"] = 0.0
	else:
		for id in main.model.get_all_buildings().keys():
			var info: Dictionary = main.model.get_building(id)
			if not info.is_empty() and info.type == "house":
				main.economy.try_remove(info.origin)
	note("%s: pool %d, walkers %d, carriers %d" % [kind, j.pool, main.view.walkers.walkers.size(), main.view.carriers.carriers.size()])
	for i in 12:
		run_for(20.0)
		if kind == "homeless":
			rich()
	var fresh_left := left - l0
	var fresh_arr := arrived - a0
	note("%s after 240 s: pool %d -> %d, left events %d, arrived events %d, employed %d, walkers %d, carriers %d" % [kind, p0, j.pool, fresh_left, fresh_arr, j.employed(), main.view.walkers.walkers.size(), main.view.carriers.carriers.size()])
	if p0 - j.pool + fresh_arr != fresh_left:
		bad("pool_vs_left_signals", "%s: pool %d -> %d, arrived %d, left %d" % [kind, p0, j.pool, fresh_arr, fresh_left])


# --- fuzz --------------------------------------------------------------------

func fuzz_step() -> void:
	var r := rng.randi() % 100
	var near := KEEP + Vector2i(rng.randi_range(-14, 14), rng.randi_range(-12, 12))
	var types := ["house", "farm", "woodcutter", "quarry", "market", "road", "road", "road", "wall", "pond"]
	var ids: Array = main.model.get_all_buildings().keys()
	rich()
	if r < 35:
		place(types[rng.randi() % types.size()], near)
	elif r < 50 and not ids.is_empty():
		var id: int = ids[rng.randi() % ids.size()]
		var info: Dictionary = main.model.get_building(id)
		if not info.is_empty():
			main.economy.try_remove(info.origin)
	elif r < 70:
		main.town.trees.add_tree(near)
	elif r < 85:
		var j: Jobs = main.economy.jobs
		var job: String = j.ids()[rng.randi() % j.ids().size()]
		if rng.randf() < 0.6:
			j.add(job)
		else:
			j.remove(job)
	else:
		main.economy.jobs.auto.run(main.economy)


## Place one random building on a free tile near the Keep (real rules).
func expand() -> void:
	var types := ["house", "house", "farm", "woodcutter", "quarry", "market", "road", "road", "road", "pond"]
	var type: String = types[rng.randi() % types.size()]
	rich()
	for i in 60:
		var at := KEEP + Vector2i(rng.randi_range(-16, 16), rng.randi_range(-13, 13))
		if main.economy.check_place(main.catalog.get_type(type), at) == "":
			place(type, at)
			return


func _run() -> void:
	main = await fresh_main()
	note("probe start: seed %d, map %s, trees %d, bounds %s" % [seed_n, main.town.map_id, main.town.trees.trees.size(), main.model.bounds])
	main.town.trees.clear()
	main.town.trees.add_tree(Vector2i(25, 21))
	main.town.trees.add_tree(Vector2i(20, 23))
	main.economy.jobs.auto.set_latch(true)
	var build := [["keep", Vector2i(22, 18)], ["house", Vector2i(19, 17)], ["storehouse", Vector2i(21, 22)],
		["woodcutter", Vector2i(24, 22)], ["farm", Vector2i(27, 15)], ["woodcutter", Vector2i(20, 22)],
		["quarry", Vector2i(17, 21)], ["house", Vector2i(19, 14)], ["house", Vector2i(28, 18)],
		["farm", Vector2i(30, 14)], ["market", Vector2i(26, 22)], ["house", Vector2i(16, 16)],
		["house", Vector2i(30, 19)], ["farm", Vector2i(13, 19)], ["quarry", Vector2i(30, 23)]]
	for x in range(25, 31):   # a road east from the Keep
		build.append(["road", Vector2i(x, 21)])
	for step in build:
		rich()
		var why: String = main.economy.check_place(main.catalog.get_type(step[0]), step[1])
		if why != "":
			note("could not place %s at %s (%s)" % [step[0], step[1], why])
		else:
			place(step[0], step[1])
		run_for(4.0)
	note("village built: %d buildings, pool %d, walkers %d, carriers %d" % [main.model.get_all_buildings().size(), main.economy.jobs.pool, main.view.walkers.walkers.size(), main.view.carriers.carriers.size()])
	for i in (20 if quick else 70):
		expand()
		run_for(5.0)
	note("expanded: %d buildings, pool %d, walkers %d, carriers %d" % [main.model.get_all_buildings().size(), main.economy.jobs.pool, main.view.walkers.walkers.size(), main.view.carriers.carriers.size()])
	rich()
	var r0 := replans
	var a0 := arrived
	run_for(120.0)
	note("calm 120 s (no pokes): %d walker re-plans, %d villagers arrived, pool %d, walkers %d" % [replans - r0, arrived - a0, main.economy.jobs.pool, main.view.walkers.walkers.size()])
	# --- the pokes
	poke_tree_far_away()
	run_for(20.0)
	poke_tree_on_path()
	run_for(20.0)
	poke_building_on_path()
	run_for(20.0)
	poke_remove_workplace()
	run_for(20.0)
	await poke_save_load()
	run_for(30.0)
	await poke_growth()
	run_for(30.0)
	await poke_growth()
	poke_leave("homeless")
	poke_leave("hungry")
	# --- the fuzz: one random action every 3 s for the rest of the 12 minutes
	var end := 720.0 if not quick else 300.0
	var last := -1
	while t < end:
		run_for(3.0)
		fuzz_step()
		if int(t) / 150 != last:
			last = int(t) / 150
			var j: Jobs = main.economy.jobs
			note("fuzz: buildings %d trees %d pool %d employed %d walkers %d carriers %d replans %d arrived %d left %d" % [
				main.model.get_all_buildings().size(), main.town.trees.trees.size(), j.pool, j.employed(),
				main.view.walkers.walkers.size(), main.view.carriers.carriers.size(), replans, arrived, left])
	await poke_save_load()
	await poke_growth()
	run_for(30.0)
	print("")
	print("=== villager probe: %d checks over %.0f simulated seconds, seed %d ===" % [checks, t, seed_n])
	print("replans %d, villagers arrived %d, left %d" % [replans, arrived, left])
	var names := viol.keys()
	names.sort()
	for n in names:
		print("VIOLATION %-44s x%-5d e.g. %s" % [n, viol[n].n, " || ".join(viol[n].ex)])
	print("PROBE: %d violation kinds" % names.size())
	quit(0)
