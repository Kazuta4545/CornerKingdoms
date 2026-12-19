extends Node2D
## Villagers walking between their House and their workplace. Visual only:
## walking never changes production.
##
## Path-finding: AStarGrid2D over the grid, 4 directions. Grass costs 1 per
## tile; a building with "walk_cost" in the data (Road: 0.3) costs that much
## and can be walked on; every other building is solid. So villagers take a
## road even when it's a few tiles longer than cutting across grass.
## Speed: WALK_SPEED px/s, times the tile's "walk_speed" (Road: 2.0).
##
## One villager per worker slot (Farm 1, Quarry 2, ...), up to MAX_WALKERS.
## Each one walks home -> work, stays inside WORK_SECONDS, walks back, stays
## inside HOME_SECONDS, and repeats.
##
## Idle looks (polish D1, looks only): while it waits at a door the villager is
## drawn standing there, and it looks about and now and then sits (idle_pose).
## Settings > Graphics > Reduce motion: a waiting villager is inside and not
## drawn, exactly as on polish.

signal replanned                 ## the villager list was rebuilt (carriers.gd plans after it)

const TILE := 16
const WALK_SPEED := 12.0     ## px per second on grass
const WORK_SECONDS := 3.0
const HOME_SECONDS := 2.0
const MAX_WALKERS := 16
## Dusk C-life (D4): one footstep (a dust puff or a print) per this many px.
const STEP_EVERY_PX := 5.0
const FX_DIR := "res://assets/sprites/fx/"
const Tex := preload("res://scripts/tex_cache.gd")
const VARIANTS := 3
## Dusk C-units (A1): four walk frames per villager (was two).
const WALK_FRAMES := 4
## door_of() found no walkable tile ((-1, -1) is real land once the map grew).
const NO_DOOR := GridModel.NO_TILE
var _cheapest := 1.0   ## the cheapest walk_cost (every tile weight is scaled by it)

var model: GridModel
var catalog: BuildingCatalog
var animate := true          ## false = freeze (screenshots / pixel tests)
var time := 0.0              ## the idle clock (polish D1): a villager's fidgeting
## Dusk C-life (D4): the action-effects layer (vfx.gd) for footstep dust and
## prints (null in sims / bare rigs: nothing is emitted).
var vfx: Node2D = null
var walkers: Array[Dictionary] = []
var _old: Dictionary = {}   ## during _plan(): the villagers of the last plan, by Vector2i(home, work)
var jobs: Jobs = null        ## village mode: villagers = filled job slots
var astar := AStarGrid2D.new()
var _frames: Array = []      ## [variant][frame] -> Texture2D


func setup(p_model: GridModel, p_catalog: BuildingCatalog) -> void:
	model = p_model
	catalog = p_catalog
	for v in VARIANTS:
		var pair: Array[Texture2D] = []
		for f in WALK_FRAMES:
			var path := FX_DIR + "villager_%d_%d.png" % [v, f]
			pair.append(load(path) if ResourceLoader.exists(path) else null)
		_frames.append(pair)
	model.building_placed.connect(_on_building_placed)
	model.building_removed.connect(_on_building_removed)
	model.terrain_changed.connect(_on_terrain_changed)
	model.terrain_changed_many.connect(_on_terrain_changed_many)
	model.bounds_changed.connect(func(_o, _n): rebuild())   # map growth
	rebuild()


## Growing map chat (step 6): a building or a map object only changes its own
## tiles, so only those are set again (the whole grid was rebuilt each time:
## ~9 ms at 168 x 140); then the villagers' routes are planned again.
func _on_building_placed(id: int) -> void:
	var info: Dictionary = model.buildings_view().get(id, {})
	if info.is_empty():
		rebuild()
		return
	for c in model.footprint(info.origin, info.size):
		_cell(c)
	replan()


func _on_building_removed(_id: int, info: Dictionary) -> void:
	for c in model.footprint(info.origin, info.size):
		_cell(c)
	replan()


## A map object broke (its "object" terrain cleared): paths may open up.
func _on_terrain_changed(cell: Vector2i) -> void:
	_cell(cell)
	replan()


## Many tiles at once (a batch of trees): every tile set, then one re-plan.
func _on_terrain_changed_many(cells: Array) -> void:
	for c in cells:
		_cell(c)
	replan()


## One tile of the grid, by the same rules as _rebuild_grid().
func _cell(c: Vector2i) -> void:
	if not astar.is_in_boundsv(c):
		return
	if model.terrain_at(c) != "":
		astar.set_point_solid(c, true)   # lakes and caves
		return
	var id := model.building_at(c)
	if id == GridModel.NO_BUILDING:
		astar.set_point_solid(c, false)
		astar.set_point_weight_scale(c, 1.0 / _cheapest)
		return
	var type := catalog.get_type(model.buildings_view()[id].type)
	if type.has("walk_cost"):
		astar.set_point_solid(c, false)
		astar.set_point_weight_scale(c, maxf(float(type.walk_cost), 0.01) / _cheapest)
	else:
		astar.set_point_solid(c, true)


# --- Path-finding -----------------------------------------------------------

func _rebuild_grid() -> void:
	var land := model.bounds   # the land may start left of / above (0, 0) once it grew
	astar.region = land
	astar.cell_size = Vector2(TILE, TILE)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.update()
	# update() does nothing when the region is unchanged, so old solid points
	# would stay (a demolished building's tiles). Open every tile first; the
	# loop below makes the solid ones solid again.
	astar.fill_solid_region(astar.region, false)
	# A* needs every step to cost at least the heuristic (1 per tile), or it may
	# return a path that isn't the cheapest. So scale all costs so the cheapest
	# tile costs 1: grass = 1 / 0.3 = 3.33, road = 1.
	var cheapest := 1.0
	for t in catalog.types:
		if t.has("walk_cost"):
			cheapest = minf(cheapest, maxf(float(t.walk_cost), 0.01))
	_cheapest = cheapest
	for y in range(land.position.y, land.end.y):
		for x in range(land.position.x, land.end.x):
			var c := Vector2i(x, y)
			if model.terrain_at(c) != "":
				astar.set_point_solid(c, true)   # lakes and caves
				continue
			var id := model.building_at(c)
			if id == GridModel.NO_BUILDING:
				astar.set_point_weight_scale(c, 1.0 / cheapest)
				continue
			var type := catalog.get_type(model.get_building(id).type)
			if type.has("walk_cost"):
				astar.set_point_weight_scale(c, maxf(float(type.walk_cost), 0.01) / cheapest)
			else:
				astar.set_point_solid(c, true)


func is_walkable(cell: Vector2i) -> bool:
	return model.in_bounds(cell) and not astar.is_point_solid(cell)


## Cheapest walkable path from `a` to `b` (both included), or [] if none.
func path_between(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not is_walkable(a) or not is_walkable(b):
		return out
	for p in astar.get_id_path(a, b):
		out.append(p)
	return out


## Speed multiplier on `cell`: the building's walk_speed (Road 2.0), else 1.
func speed_at(cell: Vector2i) -> float:
	var id := model.building_at(cell)
	if id == GridModel.NO_BUILDING:
		return 1.0
	return float(catalog.get_type(model.get_building(id).type).get("walk_speed", 1.0))


## Walkable tile next to building `id`, closest to `toward` (front tiles first).
func door_of(id: int, toward: Vector2) -> Vector2i:
	var info := model.get_building(id)
	var best := NO_DOOR
	var best_d := INF
	for cell in model.footprint(info.origin, info.size):
		for dir in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP]:
			var n: Vector2i = cell + dir
			if model.building_at(n) == id or not is_walkable(n):
				continue
			var d := Vector2(n).distance_to(toward) + (0.0 if dir == Vector2i.DOWN else 0.5)
			if d < best_d:
				best_d = d
				best = n
	return best


## Every walkable tile next to building `id`, best first (door_of() is the
## first one): a front tile that is a cut-off pocket is not the only way in.
func doors_of(id: int, toward: Vector2) -> Array[Vector2i]:
	var info := model.get_building(id)
	var found: Dictionary = {}   # tile -> [score, order]
	var order := 0
	for cell in model.footprint(info.origin, info.size):
		for dir in [Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP]:
			var n: Vector2i = cell + dir
			order += 1
			if model.building_at(n) == id or not is_walkable(n):
				continue
			var d := Vector2(n).distance_to(toward) + (0.0 if dir == Vector2i.DOWN else 0.5)
			if not found.has(n) or d < found[n][0]:
				found[n] = [d, order]
	var tiles: Array = found.keys()
	tiles.sort_custom(func(a, b):
		var fa: Array = found[a]
		var fb: Array = found[b]
		return fa[0] < fb[0] or (fa[0] == fb[0] and fa[1] < fb[1]))
	var out: Array[Vector2i] = []
	for t in tiles:
		out.append(t)
	return out


# --- Villagers ----------------------------------------------------------------

## Re-plan everyone (called whenever a building is placed or removed).
func rebuild() -> void:
	_rebuild_grid()
	replan()


## The villager list only (the paths stay): after the assignment changed.
## Village mode: one walker per FILLED slot (jobs.gd), not per slot.
func replan() -> void:
	_plan()
	_old = {}   # (the villagers of the last plan were only kept for _add_walker)
	replanned.emit()


func _plan() -> void:
	# Villagers whose route did not change keep walking (see _add_walker).
	_old = {}
	for w in walkers:
		var key := Vector2i(int(w.home), int(w.work))
		if not _old.has(key):
			_old[key] = []
		_old[key].append(w)
	walkers.clear()
	var all := model.get_all_buildings()
	var homes: Array = []   # [id, free beds]
	for id in all:
		var pop := int(catalog.get_type(all[id].type).get("population", 0))
		if pop > 0:
			homes.append([id, pop])
	for id in all:
		var workers := int(catalog.get_type(all[id].type).get("workers", 0))
		if jobs:
			workers = mini(workers, jobs.filled(id))
		for k in workers:
			if walkers.size() >= MAX_WALKERS:
				return
			# The nearest House first; a sealed-in one is skipped for the next.
			var order := _homes_by_distance(homes, all[id])
			for h in order.slice(0, 3):
				if _add_walker(homes[h][0], id):
					homes[h][1] -= 1
					break


## Indexes into `homes` of the Houses with a free bed, nearest first (a tie
## goes to the earlier House).
func _homes_by_distance(homes: Array, work_info: Dictionary) -> Array:
	var order: Array = []
	for i in homes.size():
		if homes[i][1] > 0:
			var hi := model.get_building(homes[i][0])
			order.append([Vector2(hi.origin).distance_to(Vector2(work_info.origin)), i])
	order.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return order.map(func(p): return p[1])


func _center(id: int) -> Vector2:
	var info := model.get_building(id)
	return Vector2(info.origin) + Vector2(info.size) / 2.0


## Adds the villager of `work` living in `home`; false when there is no route.
## The best doors first; if they are cut off, the next ones (3 per side).
func _add_walker(home: int, work: int) -> bool:
	var doors_a := doors_of(home, _center(work))
	var doors_b := doors_of(work, _center(home))
	if doors_a.is_empty() or doors_b.is_empty():
		return false
	var path: Array[Vector2i] = []
	for total in range(0, 5):
		for i in range(mini(total, 2) + 1):
			var j := total - i
			if i > 2 or j > 2 or i >= doors_a.size() or j >= doors_b.size():
				continue
			path = path_between(doors_a[i], doors_b[j])
			if not path.is_empty():
				break
		if not path.is_empty():
			break
	if path.is_empty():
		return false
	var key := Vector2i(home, work)
	if _old.has(key) and not _old[key].is_empty():
		var kept: Dictionary = _old[key].pop_front()
		var was: Array[Vector2i] = kept.path.duplicate()
		if kept.back:
			was.reverse()   # a villager on the way home walks the route backwards
		if was == path:
			walkers.append(kept)   # same route: it keeps walking where it is
			return true
	var n := walkers.size()
	walkers.append({
		"home": home, "work": work, "path": path, "back": false,
		"idx": 0, "pos": _foot(path[0]), "wait": float(n) * 0.7,  # stagger starts
		"walked": 0.0, "variant": n % VARIANTS,
	})
	return true


func _foot(cell: Vector2i) -> Vector2:
	return Vector2(cell * TILE) + Vector2(TILE / 2.0, TILE - 3.0)


func _process(delta: float) -> void:
	if not animate or walkers.is_empty():
		return
	time += delta
	for w in walkers:
		step(w, delta)
	queue_redraw()


## Advance one villager by `delta` seconds.
func step(w: Dictionary, delta: float) -> void:
	if w.wait > 0.0:
		w.wait -= delta
		return
	var walked0: float = float(w.get("walked", 0.0))
	var path: Array[Vector2i] = w.path
	var budget := delta
	while budget > 0.0:
		if w.idx >= path.size() - 1:
			# Arrived: go inside, then turn around.
			w.wait = HOME_SECONDS if w.back else WORK_SECONDS
			w.back = not w.back
			path.reverse()
			w.idx = 0
			w.pos = _foot(path[0])
			_footsteps(w, walked0)
			return
		var cur := Vector2i((w.pos / TILE).floor())
		var speed := WALK_SPEED * speed_at(cur)
		var target := _foot(path[w.idx + 1])
		var dist: float = w.pos.distance_to(target)
		var can := speed * budget
		if can >= dist:
			w.pos = target
			w.idx += 1
			w.walked += dist
			budget -= dist / speed
		else:
			w.pos += (target - w.pos).normalized() * can
			w.walked += can
			budget = 0.0
	_footsteps(w, walked0)


## Dusk C-life (D4): every STEP_EVERY_PX walked: a 2 x 1 px print of the
## ground's colour, and every other step a 2 px dust puff (vfx.gd). Never in
## sims (vfx is null), with Effects off or with Reduce motion.
func _footsteps(w: Dictionary, walked0: float) -> void:
	if vfx == null or not Look.effects or not Look.motion():
		return
	var s0 := int(walked0 / STEP_EVERY_PX)
	var s1 := int(float(w.walked) / STEP_EVERY_PX)
	if s1 <= s0:
		return
	var col: Color = vfx.ground_col()
	var foot: Vector2 = Vector2(w.pos).round() + Vector2(0, 1)
	for s in range(s0, s1):
		vfx.emit_print(Vector2(foot.x - 1.0, foot.y), col)
		if s % 2 == 0:
			vfx.emit_step(foot + Vector2(0, -1), col)


func is_outside(w: Dictionary) -> bool:
	return w.wait <= 0.0


## The villager whose body covers world point `p` ({} = none). Read-only lookup
## for the click inspector (Dusk A-select, scripts/inspect.gd).
func walker_at(p: Vector2) -> Dictionary:
	for w in walkers:
		if Rect2(w.pos - Vector2(4, 9), Vector2(8, 11)).has_point(p):
			return w
	return {}


## The idle pose of a villager standing at its door (polish D1): it looks about
## (one pixel either way, half a second at a time) and now and then sits (one
## pixel lower for three seconds). A phase from its own route, so no two
## villagers move together. `t` < 0 = the idle clock now. Zero (exactly as on
## polish) with Settings > Graphics > Reduce motion.
func idle_pose(w: Dictionary, i: int, t := -1.0) -> Vector2:
	if not Look.motion():
		return Vector2.ZERO
	var x := (time if t < 0.0 else t) + _phase(w, i)
	var off := Vector2.ZERO
	var glance := fposmod(x, 5.0)
	if glance < 0.5:
		off.x = 1.0        # a look one way
	elif glance < 1.0:
		off.x = -1.0       # then the other
	if fposmod(x + 4.7, 13.0) < 3.0:
		off.y = 1.0        # sits a while
	return off


## 0 .. 11 s of head start for villager `i` of route w: from its id (its two
## buildings and its variant), so neighbours never fidget in step.
static func _phase(w: Dictionary, i: int) -> float:
	var key := Vector2i(int(w.get("home", 0)) * 31 + int(w.get("variant", 0)),
		int(w.get("work", 0)) * 17 + i)
	return float(absi(hash(key)) % 1000) / 1000.0 * 11.0


func _draw() -> void:
	# Who is drawn: a villager on its way, and (polish D1) one standing at its
	# door while it waits, when idle motion is on. With Reduce motion a waiting
	# villager is inside and not drawn, exactly as on polish.
	var live := Look.motion()
	var shown: Array = []   # [villager, sprite key, idle offset, standing]
	for i in walkers.size():
		var w: Dictionary = walkers[i]
		var standing := not is_outside(w)
		if not standing and not live:
			continue
		var frame := 0 if standing else int(w.walked / 3.0) % WALK_FRAMES
		var off: Vector2 = idle_pose(w, i) if standing else Vector2.ZERO
		shown.append([w, int(w.variant) * WALK_FRAMES + frame, off, standing])
	# By sprite, so neighbours sharing a sprite go in one draw batch (polish D1
	# draws more villagers: the ones waiting at a door).
	shown.sort_custom(func(a, b): return a[1] < b[1])
	for s in shown:   # contact shadows first, under every villager
		var w: Dictionary = s[0]
		Tex.draw_contact_shadow(self, w.pos.round().x, w.pos.round().y, 5)
	for s in shown:
		var w: Dictionary = s[0]
		var key: int = s[1]
		var tex: Texture2D = _frames[key / WALK_FRAMES][key % WALK_FRAMES]
		var p: Vector2 = w.pos.round() + (s[2] as Vector2)
		if tex:
			draw_texture(tex, p - Vector2(2, 7))
		else:
			draw_rect(Rect2(p - Vector2(1, 4), Vector2(3, 5)), DuskColours.WHITE)
