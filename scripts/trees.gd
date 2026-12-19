extends Node2D
## Trees (village mode only): solid "object" terrain tiles a Woodcutter chops.
## A Woodcutter (its type has "needs_source": "tree") is active while a GROWN
## tree is within tree_radius of its footprint (Chebyshev gap): that tree is its
## source and nothing else, so its wood rate stays the flat 0.3/s while it
## works. Each working Woodcutter hits the nearest grown tree in that radius
## once per hit_seconds; each hit flashes the tree white and hops it; after
## `hits` hits the tree is FELLED: it vanishes, its tile becomes free grass
## again (walkable, buildable) and the Woodcutter rests `rest_seconds` (hauling
## the logs) before the next tree.
##
## Woodcutters plant a forest. Every staffed Woodcutter whose needs_near rule
## (no type carries one today) is met plants a sapling every plant_seconds on a free tile
## within tree_radius (deterministic: map id + building id + a counter) while
## fewer than max_trees_near trees of any stage stand in that radius. A sapling
## becomes young at half grow_seconds and grown at grow_seconds. Saplings and
## young trees are solid (nobody walks or builds on them) but cannot be chopped
## and are not a wood source. Wild trees from the map generation are grown, and
## nothing grows back unless a Woodcutter plants it. Numbers in data/trees.json.
##
## Saplings never block a carrier (2026-12-06). A sapling is solid, so a careless
## one wedges a route (a Farm's walk to the Storehouse grew from 9 to 19 tiles in
## impress_sim) or walls a building in. _plant_one therefore skips: every tile of a
## carrier route or a villager's walk, the door tile of every building with a door
## (walkers.door_of towards the depots, and a depot's towards each producer) and the
## tiles right next to it, and the ring of depot_ring tiles around every depot. The
## tile it picks must also leave every carrying producer within route_check_tiles a
## walkable route to a depot with that tile solid (tried on the walkers' path grid);
## a pick that fails is dropped and the RNG picks again among the rest. If no tile
## is left it plants nothing this time.

signal chopped(tile: Vector2i)   ## a grown tree was felled (its tile is free now)

const TILE := 16
const DEFAULT_PATH := "res://data/trees.json"
const ART_DIR := "res://assets/sprites/objects/"   ## tree_standing/_sapling/_young.png (+ _w flash)
const Tex := preload("res://scripts/tex_cache.gd")
const TreeGenScript := preload("res://scripts/tree_gen.gd")

var model: GridModel
var catalog: BuildingCatalog
## is_working() for the Woodcutters; giving it an economy also hands that
## economy this layer's tree hooks (tree_at / remove_tree), so Demolish
## (economy.try_remove) clears a tree or a sapling on its own tile.
var economy: Economy = null:
	set(v):
		economy = v
		if v != null:
			v.tree_at = Callable(self, "tree_at")
			v.tree_remove = Callable(self, "remove_tree")
var jobs = null                  ## jobs.gd: filled(id) -> who really works
var army = null                  ## army.gd: update_cells() so soldiers path around trees
var town = null                  ## town.gd (tree_gen's cave/camp/raid keep-out), may be null
var walkers = null               ## walkers.gd: the path grid and the villagers' walks (saplings keep clear of them), may be null
var carriers = null              ## carriers.gd: the carrier routes (a sapling never blocks one), may be null
var map_id := ""                 ## planting RNG seed part (town.map_id)
var cfg: Dictionary = {}

## [{"tile": Vector2i, "state": "sapling" | "young" | "grown", "grow": float,
##   "hits": int, "chop": float, "flash": float, "hop": float}]
var trees: Array = []
var _by_tile: Dictionary = {}    ## Vector2i -> tree entry
var _index: Dictionary = {}      ## Vector2i -> its place in `trees` (nearest-tree ties go to the first)
var _dirty := false
var _busy: Dictionary = {}       ## Vector2i -> tree entry with a timer running (flash, hop, growth)

## Planting state per Woodcutter building id: seconds since its last sapling,
## how many it has planted (the RNG counter), and its rest after a fell.
var _plant_t: Dictionary = {}
var _plant_n: Dictionary = {}
var _rest: Dictionary = {}

## Tree performance (2026-12-06): the cost of ~600 trees on a grown map.
## `revision` moves whenever the GROWN trees change (a tree planted, a sapling
## grown, a grown tree felled, clear, load), so economy.is_active() can keep
## its cache (economy.source_revision) and each Woodcutter's list of trees in
## reach is found once, not every frame.
var revision := 0
var _wc_ids: Array = []          ## Woodcutter building ids, in id order
var _wc_rev := -1                ## model.buildings_revision _wc_ids was made for
var _reach: Dictionary = {}      ## Woodcutter id -> [tree entries within radius, in `trees` order]
var _reach_key := Vector2i(-1, -1)   ## (buildings_revision, revision) _reach was made for
var _near: Dictionary = {}       ## Woodcutter id -> its needs_near rule met (no tree half)
var _near_rev := -1
## Trees are drawn in chunks of CHUNK x CHUNK tiles, each its own CanvasItem:
## a change redraws one chunk (not all 600 trees), and the renderer skips the
## chunks off screen.
const CHUNK := 16
var _chunks: Dictionary = {}     ## chunk key -> TreeChunk


## The trees of one chunk, drawn by the trees node.
class TreeChunk:
	extends Node2D
	var owner_trees: Node2D
	var list: Array = []         ## tree entries in `trees` order

	func _draw() -> void:
		owner_trees.draw_chunk(self)

## -1 = automatic (the real game: the main loop has no script), 0 = off, 1 = on.
## Tests that need trees set forced = 1; every other suite runs without them,
## so their fixed building tiles stay clear.
static var forced := -1


static func on() -> bool:
	if forced >= 0:
		return forced == 1
	return Engine.get_main_loop().get_script() == null


func _init() -> void:
	name = "Trees"
	var d = JSON.parse_string(FileAccess.get_file_as_string(DEFAULT_PATH))
	cfg = d if d is Dictionary else {}


func setup(p_model: GridModel, p_catalog: BuildingCatalog) -> void:
	model = p_model
	catalog = p_catalog
	redraw_all()


## economy.source_revision: has_source() answers change only when this moves.
func get_revision() -> int:
	return revision


func radius() -> int:
	return int(cfg.get("tree_radius", 3))


func grow_seconds() -> float:
	return maxf(float(cfg.get("grow_seconds", 60.0)), 0.001)


## The source wording economy.need_text() adds for a needs_source building.
func need_text(_type: Dictionary = {}) -> String:
	return "a grown tree within %d tiles" % radius()


## Add a grown (wild) tree on `tile` (must be free): marks it solid "object".
func add_tree(tile: Vector2i) -> bool:
	return _add_stage(tile, "grown")


## Plant a sapling on `tile` (must be free): solid, not choppable yet.
func add_sapling(tile: Vector2i) -> bool:
	return _add_stage(tile, "sapling")


## A new tree entry on `tile`; its tile turns "object" in one batch.
func _add_stage(tile: Vector2i, state: String) -> bool:
	if not _add_entry(tile, state):
		return false
	_terrain_batch([tile], "object")
	return true


## `_add_stage` without its own terrain call (generate batches it).
func _add_entry(tile: Vector2i, state: String) -> bool:
	if _by_tile.has(tile) or not model.is_free(tile):
		return false
	var grown := state == "grown"
	var t := {"tile": tile, "state": state,
		"grow": grow_seconds() if grown else 0.0,
		"hits": 0,   # a fresh tree has no chop progress (grown or not)
		"chop": 0.0, "flash": 0.0, "hop": 0.0}
	_put(t)
	_wake(t)
	return true


func _put(t: Dictionary) -> void:
	_index[t.tile] = trees.size()
	trees.append(t)
	_by_tile[t.tile] = t
	_chunk_for(t.tile, true).list.append(t)
	_mark(t.tile)
	revision += 1


## Add a grown tree at every free tile in `tiles` (Vector2i list); returns how
## many. The tiles turn "object" in one batch (set_terrain_many: the terrain,
## walker and minimap listeners each update once, not once per tree).
func generate(tiles: Array) -> int:
	var added: Array = []
	for t in tiles:
		if _add_entry(t, "grown"):
			added.append(t)
	_terrain_batch(added, "object")
	return added.size()


## Mark `cells` as `kind` terrain in one go and tell the soldiers' grids.
func _terrain_batch(cells: Array, kind: String) -> void:
	if cells.is_empty():
		return
	model.set_terrain_many(cells, kind)
	if army != null:
		army.update_cells(cells)


## Remove every tree and free its tiles (sims/tests start from a clean map).
func clear() -> void:
	var cells: Array = []
	for t in trees:
		cells.append(t.tile)
	_reset()
	_terrain_batch(cells, "")


func _reset() -> void:
	trees.clear()
	_by_tile.clear()
	_index.clear()
	_busy.clear()
	_plant_t.clear()
	_plant_n.clear()
	_rest.clear()
	for ch in _chunks.values():
		ch.queue_free()
	_chunks.clear()
	_reach.clear()
	_near.clear()
	revision += 1


func tree_at(tile: Vector2i) -> Dictionary:
	return _by_tile.get(tile, {})


## Grown trees (the only choppable, wood-giving stage).
func grown() -> Array:
	return trees.filter(func(t): return t.state == "grown")


## Chebyshev gap (>= 0) between a footprint and a tile; 1 = touching.
static func gap(info: Dictionary, tile: Vector2i) -> int:
	var a := Rect2i(info.origin, info.size)
	return maxi(maxi(tile.x - (a.position.x + a.size.x - 1), a.position.x - tile.x),
		maxi(tile.y - (a.position.y + a.size.y - 1), a.position.y - tile.y))


## Tree entries within gap `r` of a footprint, in `trees` order: only the tiles
## of the footprint grown by `r` are looked at, not every tree on the map.
func _within(info: Dictionary, r: int) -> Array:
	var out: Array = []
	var o: Vector2i = info.origin
	var sz: Vector2i = info.size
	if _by_tile.size() <= (sz.x + 2 * r) * (sz.y + 2 * r):
		for t in trees:   # few trees: walking the list is cheaper
			if gap(info, t.tile) <= r:
				out.append(t)
		return out
	var idx: Array = []
	for y in range(o.y - r, o.y + sz.y + r):
		for x in range(o.x - r, o.x + sz.x + r):
			var c := Vector2i(x, y)
			if _by_tile.has(c):
				idx.append(_index[c])
	idx.sort()
	for i in idx:
		out.append(trees[i])
	return out


## A Woodcutter's source: a GROWN tree within tree_radius (saplings and young
## trees do not count).
func has_source(info: Dictionary) -> bool:
	var r := radius()
	var o: Vector2i = info.origin
	var sz: Vector2i = info.size
	if _by_tile.size() <= (sz.x + 2 * r) * (sz.y + 2 * r):
		for t in trees:
			if t.state == "grown" and gap(info, t.tile) <= r:
				return true
		return false
	for y in range(o.y - r, o.y + sz.y + r):
		for x in range(o.x - r, o.x + sz.x + r):
			var t: Dictionary = _by_tile.get(Vector2i(x, y), {})
			if not t.is_empty() and t.state == "grown":
				return true
	return false


## Nearest grown tree within `r` of a footprint, {} if none.
func nearest_grown(info: Dictionary, r: int) -> Dictionary:
	return _nearest_of(info, _within(info, r))


## Nearest grown tree in `list` (in `trees` order: a tie goes to the first),
## measured from the footprint's centre.
static func _nearest_of(info: Dictionary, list: Array) -> Dictionary:
	var best := {}
	var best_d := INF
	var centre := Vector2(info.origin) + Vector2(info.size) / 2.0
	for t in list:
		if t.state != "grown":
			continue
		var d := Vector2(t.tile).distance_to(centre)
		if d < best_d:
			best_d = d
			best = t
	return best


## Ids of the Woodcutters with a villager at work, in id order. The list of
## Woodcutter ids is found again only when the buildings change.
func _working_ids() -> Array:
	var all := model.buildings_view()
	if _wc_rev != model.buildings_revision:
		_scan_woodcutters()
	var out: Array = []
	for id in _wc_ids:
		if jobs != null and int(jobs.filled(id)) <= 0:
			continue
		if economy != null and not economy.is_working(id):
			continue
		out.append(id)
	return out


## The Woodcutter building ids (the list is cached until the buildings change).
func _scan_woodcutters() -> void:
	_wc_rev = model.buildings_revision
	_wc_ids.clear()
	var all := model.buildings_view()
	var ids: Array = all.keys()
	ids.sort()
	for id in ids:
		var type: Dictionary = catalog.get_type(all[id].type)
		if str(type.get("needs_source", "")) == "tree":
			_wc_ids.append(id)
	_reach_key = Vector2i(-1, -1)
	_near_rev = -1


## The trees in reach of Woodcutter `info` (cached until a building or a grown
## tree comes or goes).
func _reach_of(id: int, info: Dictionary) -> Array:
	var key := Vector2i(model.buildings_revision, revision)
	if key != _reach_key:
		_reach_key = key
		_reach.clear()
	if not _reach.has(id):
		_reach[id] = _within(info, radius())
	return _reach[id]


## The needs_near half of a building's gate (no type carries one today), WITHOUT
## the tree half, so a Woodcutter can replant a bare spot (economy.is_active also
## asks for a tree). Same rule as economy._near_type: Chebyshev gap in tiles.
func _near_ok(id: int, info: Dictionary) -> bool:
	if _near_rev != model.buildings_revision:
		_near_rev = model.buildings_revision
		_near.clear()
	if not _near.has(id):
		_near[id] = _check_near(info)
	return _near[id]


func _check_near(info: Dictionary) -> bool:
	var near = catalog.get_type(str(info.type)).get("needs_near", null)
	if not near is Dictionary:
		return true
	var types: Array = near.get("types", [])
	var reach := int(near.get("tiles", 0))
	var a := Rect2i(info.origin, info.size)
	var all := model.buildings_view()
	for other in all.values():
		if not types.has(other.type):
			continue
		var b := Rect2i(other.origin, other.size)
		var g := maxi(maxi(b.position.x - a.end.x, a.position.x - b.end.x),
			maxi(b.position.y - a.end.y, a.position.y - b.end.y))
		if maxi(g, 0) <= reach:
			return true
	return false


## Advance growth, rest and chop timers by `delta` seconds. Only the trees in
## `_busy` (growing, flashing or hopping) have timers to run, so a still forest
## costs nothing per frame. Woodcutters then chop, or plant when they have no
## grown tree to chop.
func tick(delta: float) -> void:
	_dirty = false
	for tile in _busy.keys():
		var t: Dictionary = _busy[tile]
		var changed := false
		if t.flash > 0.0:
			t.flash = maxf(t.flash - delta, 0.0)
			changed = true
		if t.hop > 0.0:
			t.hop = maxf(t.hop - delta, 0.0)
			changed = true
		if t.state != "grown":
			t.grow += delta
			var total := grow_seconds()
			if t.state == "sapling" and t.grow >= total * 0.5:
				t.state = "young"
				changed = true
			if t.grow >= total:
				t.state = "grown"
				t.grow = total
				t.hits = 0
				changed = true
				revision += 1   # a new wood source: economy.is_active() re-reads
		if changed:
			_mark(tile)
		if t.state == "grown" and t.flash <= 0.0 and t.hop <= 0.0:
			_busy.erase(tile)
	for id in _rest.keys():
		if float(_rest[id]) > 0.0:
			_rest[id] = maxf(float(_rest[id]) - delta, 0.0)
	var all := model.buildings_view()
	for id in _working_ids():
		var info: Dictionary = all[id]
		if float(_rest.get(id, 0.0)) > 0.0:
			continue   # hauling the last tree's logs
		var t := _nearest_of(info, _reach_of(id, info))
		if t.is_empty():
			continue
		t.chop += delta
		if t.chop >= float(cfg.get("hit_seconds", 4.0)):
			t.chop = 0.0
			if _hit(t):
				_rest[id] = float(cfg.get("rest_seconds", 24.0))
	_plant(delta, all)


## Every staffed Woodcutter with its Storehouse rule met plants a sapling every
## plant_seconds while fewer than max_trees_near trees stand in its radius.
func _plant(delta: float, all: Dictionary) -> void:
	var cap := int(cfg.get("max_trees_near", 6))
	var every := maxf(float(cfg.get("plant_seconds", 15.0)), 0.001)
	for id in _wc_ids:
		if not all.has(id):
			continue
		if not _staffed(id, all[id]):
			continue
		var info: Dictionary = all[id]
		if not _near_ok(id, info):
			continue
		if _reach_of(id, info).size() >= cap:
			continue   # a full stand: keep the timer so the next fell replants at once
		_plant_t[id] = float(_plant_t.get(id, 0.0)) + delta
		while float(_plant_t[id]) >= every and _reach_of(id, info).size() < cap:
			_plant_t[id] = float(_plant_t[id]) - every
			if not _plant_one(id, info):
				_plant_t[id] = 0.0
				break
			_plant_n[id] = int(_plant_n.get(id, 0)) + 1


## True when a villager is assigned to this Woodcutter's job and its turn came.
## jobs.filled() counts only ACTIVE buildings (economy.is_active, which wants a
## tree), so a Woodcutter waiting on a bare spot would look unstaffed and could
## never replant: villagers are dealt to the job's buildings in id order here
## instead, the same order jobs.gd uses.
func _staffed(id: int, info: Dictionary) -> bool:
	if jobs == null:
		return true
	var job := str(catalog.get_type(str(info.type)).get("job", ""))
	if job == "":
		return true
	return _wc_ids.find(id) < int(jobs.count(job))


## One sapling on a free tile within tree_radius of Woodcutter `id`: the tile is
## picked by a seeded RNG (map id + building id + plant counter), so the same
## map plants the same forest on every run. The RNG picks among the tiles that
## keep clear of doors, depot rings and walking routes; a pick that would cut a
## carrier's only route is dropped and the RNG picks again among the rest.
func _plant_one(id: int, info: Dictionary) -> bool:
	var r := radius()
	var o: Vector2i = info.origin
	var sz: Vector2i = info.size
	var avoid := _keep_clear(info, r + 2)
	var cells: Array = []
	for y in range(o.y - r, o.y + sz.y + r):
		for x in range(o.x - r, o.x + sz.x + r):
			var c := Vector2i(x, y)
			if _cell_free(c) and not avoid.has(c):
				cells.append(c)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:%d:%d" % [map_id, id, int(_plant_n.get(id, 0))])
	while not cells.is_empty():
		var i := rng.randi_range(0, cells.size() - 1)
		var tile: Vector2i = cells[i]
		if _routes_survive(tile):
			return add_sapling(tile)
		cells.remove_at(i)
	return false


## Tiles no sapling may take: every tile of a carrier route, every tile of a
## villager's walk, the ring of depot_ring tiles around each depot, and the doors
## (see _door_tiles) of the buildings within `near` tiles of Woodcutter `info`.
func _keep_clear(info: Dictionary, near: int) -> Dictionary:
	var out := {}
	if carriers != null:
		for c in carriers.carriers:
			for t in c.path:
				out[t] = true
	if walkers != null:
		for w in walkers.walkers:
			for t in w.path:
				out[t] = true
	var ring := int(cfg.get("depot_ring", 1))
	var all := model.buildings_view()
	var depot_ids: Array = []
	for id in all:
		var b: Dictionary = all[id]
		if not bool(catalog.get_type(str(b.type)).get("depot", false)):
			continue
		depot_ids.append(id)
		var o: Vector2i = b.origin
		var sz: Vector2i = b.size
		for y in range(o.y - ring, o.y + sz.y + ring):
			for x in range(o.x - ring, o.x + sz.x + ring):
				out[Vector2i(x, y)] = true
	if walkers != null:
		for id in all:
			if gap(info, all[id].origin) <= near or gap(all[id], info.origin) <= near:
				_door_tiles(id, depot_ids, out)
	return out


## The door tile of building `id` (walkers.door_of, towards each depot; a depot's
## door towards the building itself) and the free tiles right next to it go into
## `out`. A building with no villager slot, residents, carried good or depot (a
## wall, a tower, a pond) has no door.
func _door_tiles(id: int, depot_ids: Array, out: Dictionary) -> void:
	var info: Dictionary = model.buildings_view()[id]
	var type: Dictionary = catalog.get_type(str(info.type))
	var is_depot := bool(type.get("depot", false))
	var is_producer := str(type.get("carries", "")) != ""
	if not (is_depot or is_producer or int(type.get("workers", 0)) > 0 or int(type.get("population", 0)) > 0):
		return
	var here := Vector2(info.origin) + Vector2(info.size) / 2.0
	var doors: Array = []
	for d in depot_ids:
		if d == id:
			continue
		var di: Dictionary = model.buildings_view()[d]
		doors.append(walkers.door_of(id, Vector2(di.origin) + Vector2(di.size) / 2.0))
		if is_producer:
			doors.append(walkers.door_of(d, here))
	for door in doors:
		if door == walkers.NO_DOOR:
			continue
		out[door] = true
		for dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			out[door + dir] = true


## With `tile` solid, every working carrying producer near it still has a
## walkable route to a depot (the walkers' path grid is tried; the tile goes
## back to how it was). Without walkers and carriers there is nothing to cut.
func _routes_survive(tile: Vector2i) -> bool:
	if walkers == null or carriers == null or carriers.carriers.is_empty():
		return true
	var astar: AStarGrid2D = walkers.astar
	if not astar.is_in_boundsv(tile):
		return true
	var reach := int(cfg.get("route_check_tiles", 6))
	var depot_ids: Array[int] = carriers.depots()
	var was := astar.is_point_solid(tile)
	astar.set_point_solid(tile, true)
	var ok := true
	for c in carriers.carriers:
		var info: Dictionary = model.get_building(c.src)
		if info.is_empty() or gap(info, tile) > reach:
			continue
		if carriers.route_for(c.src, depot_ids).is_empty():
			ok = false
			break
	astar.set_point_solid(tile, was)
	return ok


## A tile a sapling may stand on: free grass, off roads / building footprints
## (is_free), and clear of caves / the raid source / camps (tree_gen's rules).
func _cell_free(c: Vector2i) -> bool:
	if not model.is_free(c):
		return false
	if town != null:
		return TreeGenScript._free(town, c)
	return true


## Tree entry `t` has a timer to run from now on (a hit, growth). Entries
## changed by hand (tests, shots) call this too, or refresh() for all.
func _wake(t: Dictionary) -> void:
	if t.state != "grown" or t.flash > 0.0 or t.hop > 0.0:
		_busy[t.tile] = t


## Picks up tree entries changed by hand (tests, shots): their timers run and
## every tree is drawn again.
func refresh() -> void:
	for t in trees:
		_wake(t)
	redraw_all()


## One hit on `t`; true when that felled it (the caller rests).
func _hit(t: Dictionary) -> bool:
	t.hits += 1
	t.flash = float(cfg.get("flash_seconds", 0.15))
	t.hop = float(cfg.get("hop_seconds", 0.15))
	if int(t.hits) >= int(cfg.get("hits", 3)):
		chopped.emit(t.tile)
		_fell(t)
		return true
	_busy[t.tile] = t
	_mark(t.tile)
	return false


## The wolf (wolf.gd): fell the grown tree at `tile` in one go - the whole tree
## disappears at once, the way a Woodcutter's last chop leaves it. True when a
## grown tree stood there.
func fell_at(tile: Vector2i) -> bool:
	var tr: Dictionary = tree_at(tile)
	if tr.is_empty() or str(tr.get("state", "")) != "grown":
		return false
	chopped.emit(tile)
	_fell(tr)
	return true


## Demolish tool (economy.try_remove calls this through its tree hooks): the
## tree on `tile` - grown, young or sapling - is gone at once and its tile is
## open ground again, the same end state a Woodcutter's last chop leaves
## (soldiers, walkers, the minimap and builders see it; a Woodcutter that had
## it as its last source goes inactive through `revision`). Not a chop: no
## `chopped` signal, no rest, no planting timer touched. True when a tree stood
## there.
func remove_tree(tile: Vector2i) -> bool:
	var tr: Dictionary = tree_at(tile)
	if tr.is_empty():
		return false
	_fell(tr)
	return true


## A felled tree vanishes: its tile is free grass again (one terrain batch, so
## soldiers, walkers, the minimap and builders see it) and the tree indexes go.
func _fell(t: Dictionary) -> void:
	var tile: Vector2i = t.tile
	_busy.erase(tile)
	_by_tile.erase(tile)
	var idx := int(_index.get(tile, -1))
	if idx >= 0 and idx < trees.size() and trees[idx].tile == tile:
		trees.remove_at(idx)
	_reindex()
	var ch := _chunk_for(tile)
	if ch != null:
		ch.list = ch.list.filter(func(e): return e.tile != tile)
		ch.queue_redraw()
	_dirty = true
	_reach.clear()
	revision += 1
	_terrain_batch([tile], "")


func _reindex() -> void:
	_index.clear()
	for i in range(trees.size()):
		_index[trees[i].tile] = i


# --- Save games -------------------------------------------------------------

## [{tile: [x, y], state: "sapling" | "young" | "grown", grow: float, hits: int}]
## `grow` is the growth progress in seconds (grow_seconds when grown); `hits`
## is the chop progress, so a tree chopped twice comes back chopped twice.
func save_state() -> Array:
	var out := []
	for t in trees:
		out.append({"tile": [t.tile.x, t.tile.y], "state": t.state,
			"grow": float(t.grow), "hits": int(t.hits)})
	return out


## Each Woodcutter's planting timer, its plant counter (the RNG) and its rest:
## {"<building id>": {t: seconds, n: count, r: seconds}}.
func save_planting() -> Dictionary:
	var out := {}
	if _wc_ids.is_empty():
		_scan_woodcutters()   # a load into a fresh node has not ticked yet
	for id in _wc_ids:
		out[str(id)] = {"t": float(_plant_t.get(id, 0.0)), "n": int(_plant_n.get(id, 0)),
			"r": float(_rest.get(id, 0.0))}
	return out


func load_planting(d: Dictionary) -> void:
	if not d is Dictionary:
		return
	_plant_t.clear()
	_plant_n.clear()
	_rest.clear()
	for k in d:
		var e = d[k]
		if not e is Dictionary:
			continue
		var id := int(str(k))
		_plant_t[id] = maxf(float(e.get("t", 0.0)), 0.0)
		_plant_n[id] = maxi(int(e.get("n", 0)), 0)
		_rest[id] = maxf(float(e.get("r", 0.0)), 0.0)


## Old saves: "standing" was a grown tree and a "stump" becomes a sapling at
## progress 0 (nothing vanishes on load). Version 10 adds the stages.
func load_state(list: Array) -> void:
	_reset()
	var max_hits := int(cfg.get("hits", 3))
	var total := grow_seconds()
	var cells: Array = []
	for e in list:
		if not e is Dictionary or not e.has("tile"):
			continue
		var tile := Vector2i(int(e.tile[0]), int(e.tile[1]))
		var state := str(e.get("state", "grown"))
		if state == "standing":
			state = "grown"
		elif state == "stump":
			state = "sapling"
		elif not ["sapling", "young", "grown"].has(state):
			state = "grown"
		var grow := float(e.get("grow", 0.0))
		if state == "grown":
			grow = total
		elif state == "young":
			grow = clampf(grow, total * 0.5, total)
		else:
			grow = clampf(grow, 0.0, total * 0.5)
		var t := {"tile": tile, "state": state, "grow": grow, "hits": 0,
			"chop": 0.0, "flash": 0.0, "hop": 0.0}
		# A grown tree can be 0..hits-1 chopped (hits would have felled it);
		# a sapling or young tree has no chop progress. Old saves have no
		# "hits" key: 0, i.e. a fresh tree.
		var hits := clampi(int(e.get("hits", 0)), 0, max_hits)
		if state == "grown":
			t.hits = mini(hits, maxi(max_hits - 1, 0))
		if _by_tile.has(tile):   # a doubled entry: the last one wins, as before
			var old: Dictionary = _by_tile[tile]
			for k in t:
				old[k] = t[k]
			_wake(old)
			continue
		_put(t)
		_wake(t)
		cells.append(tile)
	_terrain_batch(cells, "object")


## The sprite for a tree: its stage, or the white hit-flash frame of a grown one.
## Dusk C-ground S4: a grown tree's shape comes from a hash of its tile (round,
## twisted or bare; snow-heavy pines on Glacier Teeth). Look only: placement is
## tree_gen.gd's and never changes.
func _art(t: Dictionary) -> String:
	if t.state == "sapling":
		return "tree_sapling.png"
	if t.state == "young":
		return "tree_young.png"
	var v := variant_for(t.tile, map_id)
	if t.flash > 0.0:
		return v + "_w.png"
	return v + ".png"


## S4: the grown-tree sprite base name for `tile` on map `map` (by tile hash).
static func variant_for(tile: Vector2i, map: String) -> String:
	var h := absi(hash(tile))
	if map == "glacier_teeth":
		return ["tree_pine_snow", "tree_pine_snow", "tree_pine_snow", "tree_twisted",
			"tree_bare", "tree_pine_snow"][h % 6]
	return ["tree_standing", "tree_standing", "tree_twisted", "tree_bare",
		"tree_twisted", "tree_bare"][h % 6]


## The grown-tree sprite standing on `tile` ("" when no grown tree is there):
## the still shore reflections of terrain_view.gd (P7) read it.
func art_for_tile(tile: Vector2i) -> String:
	var t: Dictionary = _by_tile.get(tile, {})
	if t.is_empty() or t.state != "grown":
		return ""
	return _art(t)


static func chunk_key(c: Vector2i) -> Vector2i:
	return Vector2i(floori(float(c.x) / CHUNK), floori(float(c.y) / CHUNK))


## ALIVE stage 4: the sway shader of scripts/ambience.gd on every chunk (null =
## none: the trees exactly as before). A chunk made later gets it too.
var chunk_material: Material = null


func set_chunk_material(m: Material) -> void:
	chunk_material = m
	for ch in _chunks.values():
		ch.material = m


func _chunk_for(tile: Vector2i, make := false) -> TreeChunk:
	var key := chunk_key(tile)
	var ch: TreeChunk = _chunks.get(key)
	if ch == null and make:
		ch = TreeChunk.new()
		ch.owner_trees = self
		ch.material = chunk_material
		_chunks[key] = ch
		add_child(ch)
	return ch


## The chunk holding `tile` is drawn again next frame.
func _mark(tile: Vector2i) -> void:
	_dirty = true
	var ch := _chunk_for(tile)
	if ch != null:
		ch.queue_redraw()


## Every tree drawn again (after changing tree entries by hand: tests, shots).
func redraw_all() -> void:
	for ch in _chunks.values():
		ch.queue_redraw()


func chunk_count() -> int:
	return _chunks.size()


## Palette art from tools/make_sprites.py (make_trees), never drawn rects. The
## hop (a few pixels up, easing back) still applies; a missing texture (an
## unimported clone) falls back to a flat palette mark so trees stay visible.
## Called from each chunk's _draw, for that chunk's trees.
## Every shadow of the chunk goes down first (a tree's shadow falls on the
## ground, never on the tree below it); the shadow stays put while a tree hops.
func draw_chunk(ch: CanvasItem) -> void:
	var hop_sec := maxf(float(cfg.get("hop_seconds", 0.15)), 0.001)
	var hop_px := float(cfg.get("hop_px", 2))
	for t in ch.list:
		var st: Texture2D = Tex.tex(ART_DIR + _art(t))
		if st != null:
			Tex.draw_shadow(ch, st, Rect2(Vector2(t.tile * TILE), st.get_size()))
	for t in ch.list:
		var at := Vector2(t.tile * TILE)
		if t.hop > 0.0:
			at.y -= hop_px * (t.hop / hop_sec)
		at = at.round()
		var tex: Texture2D = Tex.tex(ART_DIR + _art(t))
		if tex != null:
			ch.draw_texture(tex, at)
		else:
			var c := DuskColours.GREEN4 if t.state != "grown" else DuskColours.GREEN1
			var sz := Vector2(6, 6) if t.state == "sapling" else (Vector2(9, 9) if t.state == "young" else Vector2(10, 10))
			ch.draw_rect(Rect2(at + (Vector2(16, 16) - sz) / 2.0, sz), c)
