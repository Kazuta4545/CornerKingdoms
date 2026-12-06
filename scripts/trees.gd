extends Node2D
## Trees (village mode only): solid "object" terrain tiles a Woodcutter chops.
## A Woodcutter (its type has "needs_source": "tree") is active while a tree tile
## (standing OR stump) is within tree_radius tiles of its footprint (Chebyshev
## gap), so a Woodcutter placed near a tree keeps working: the source gate is
## static and its wood rate stays the flat 0.3/s. The chop is visual: each
## working Woodcutter hits the nearest standing tree in that radius once per
## hit_seconds; each hit flashes the tree white and hops it; after `hits` hits
## it falls to a stump, which regrows to standing after regrow_seconds. Trees
## are solid the whole time (standing and stump), so nobody walks or builds on
## them. Numbers in data/trees.json.

signal chopped(tile: Vector2i)
signal regrown(tile: Vector2i)

const TILE := 16
const DEFAULT_PATH := "res://data/trees.json"
const ART_DIR := "res://assets/sprites/objects/"   ## tree_standing.png, tree_stump.png (+ _w)
const Tex := preload("res://scripts/tex_cache.gd")

var model: GridModel
var catalog: BuildingCatalog
var economy: Economy = null      ## is_working() for the Woodcutters
var jobs = null                  ## jobs.gd: filled(id) -> who really works
var army = null                  ## army.gd: update_cells() so soldiers path around trees
var cfg: Dictionary = {}

## [{"tile": Vector2i, "state": "standing" | "stump", "hits": int,
##   "regrow": float, "chop": float, "flash": float, "hop": float}]
var trees: Array = []
var _by_tile: Dictionary = {}    ## Vector2i -> tree entry
var _index: Dictionary = {}      ## Vector2i -> its place in `trees` (nearest-tree ties go to the first)
var _dirty := false
var _busy: Dictionary = {}       ## Vector2i -> tree entry with a timer running (flash, hop, regrow)

## Tree performance (2026-12-06): the cost of ~600 trees on a grown map.
## `revision` moves whenever the SET of tree tiles changes (add, clear, load),
## never on a chop (a stump still counts as a source), so economy.is_active()
## can keep its cache (economy.source_revision) and each Woodcutter's list of
## trees in reach is found once, not every frame.
var revision := 0
var _wc_ids: Array = []          ## Woodcutter building ids, in id order
var _wc_rev := -1                ## model.buildings_revision _wc_ids was made for
var _reach: Dictionary = {}      ## Woodcutter id -> [tree entries within radius, in `trees` order]
var _reach_key := Vector2i(-1, -1)   ## (buildings_revision, revision) _reach was made for
## Trees are drawn in chunks of CHUNK x CHUNK tiles, each its own CanvasItem:
## a hit redraws one chunk (not all 600 trees), and the renderer skips the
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


## The source wording economy.need_text() adds for a needs_source building.
func need_text(_type: Dictionary = {}) -> String:
	return "a tree within %d tiles" % radius()


## Add a standing tree on `tile` (must be free): marks it solid "object" terrain.
func add_tree(tile: Vector2i) -> bool:
	if not _add(tile):
		return false
	model.set_terrain(tile, "object")
	if army != null:
		army.update_cells([tile])
	return true


## The tree entry for `tile`, without telling the terrain listeners (callers do,
## once for a whole batch). False when the tile is taken.
func _add(tile: Vector2i) -> bool:
	if _by_tile.has(tile) or not model.is_free(tile):
		return false
	var t := {"tile": tile, "state": "standing", "hits": 0, "regrow": 0.0,
		"chop": 0.0, "flash": 0.0, "hop": 0.0}
	_put(t)
	return true


func _put(t: Dictionary) -> void:
	_index[t.tile] = trees.size()
	trees.append(t)
	_by_tile[t.tile] = t
	_chunk_for(t.tile, true).list.append(t)
	_mark(t.tile)
	revision += 1


## Add a tree at every free tile in `tiles` (Vector2i list); returns how many.
## The tiles turn "object" in one batch (set_terrain_many: the terrain, walker
## and minimap listeners each update once, not once per tree).
func generate(tiles: Array) -> int:
	var added: Array = []
	for t in tiles:
		if _add(t):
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
	for ch in _chunks.values():
		ch.queue_free()
	_chunks.clear()
	_reach.clear()
	revision += 1


func tree_at(tile: Vector2i) -> Dictionary:
	return _by_tile.get(tile, {})


func standing() -> Array:
	return trees.filter(func(t): return t.state == "standing")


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


## A Woodcutter's source: any tree (standing or stump) within tree_radius.
func has_source(info: Dictionary) -> bool:
	var r := radius()
	var o: Vector2i = info.origin
	var sz: Vector2i = info.size
	if _by_tile.size() <= (sz.x + 2 * r) * (sz.y + 2 * r):
		for t in trees:
			if gap(info, t.tile) <= r:
				return true
		return false
	for y in range(o.y - r, o.y + sz.y + r):
		for x in range(o.x - r, o.x + sz.x + r):
			if _by_tile.has(Vector2i(x, y)):
				return true
	return false


## Nearest standing tree within `r` of a footprint, {} if none.
func nearest_standing(info: Dictionary, r: int) -> Dictionary:
	return _nearest_of(info, _within(info, r))


## Nearest standing tree in `list` (in `trees` order: a tie goes to the first),
## measured from the footprint's centre.
static func _nearest_of(info: Dictionary, list: Array) -> Dictionary:
	var best := {}
	var best_d := INF
	var centre := Vector2(info.origin) + Vector2(info.size) / 2.0
	for t in list:
		if t.state != "standing":
			continue
		var d := Vector2(t.tile).distance_to(centre)
		if d < best_d:
			best_d = d
			best = t
	return best


## Woodcutters with a villager at work, in building id order.
func _woodcutters() -> Array:
	var all := model.buildings_view()
	return _working_ids().map(func(id): return all[id])


## Ids of the Woodcutters with a villager at work, in id order. The list of
## Woodcutter ids is found again only when the buildings change.
func _working_ids() -> Array:
	var all := model.buildings_view()
	if _wc_rev != model.buildings_revision:
		_wc_rev = model.buildings_revision
		_wc_ids.clear()
		var ids: Array = all.keys()
		ids.sort()
		for id in ids:
			var type: Dictionary = catalog.get_type(all[id].type)
			if str(type.get("needs_source", "")) == "tree":
				_wc_ids.append(id)
	var out: Array = []
	for id in _wc_ids:
		if jobs != null and int(jobs.filled(id)) <= 0:
			continue
		if economy != null and not economy.is_working(id):
			continue
		out.append(id)
	return out


## The trees in reach of Woodcutter `info` (cached until a building or a tree
## tile comes or goes).
func _reach_of(id: int, info: Dictionary) -> Array:
	var key := Vector2i(model.buildings_revision, revision)
	if key != _reach_key:
		_reach_key = key
		_reach.clear()
	if not _reach.has(id):
		_reach[id] = _within(info, radius())
	return _reach[id]


## Advance regrow timers and chop hits by `delta` seconds. Only the trees in
## `_busy` (flashing, hopping or a stump) have timers to run, so a still forest
## costs nothing per frame.
func tick(delta: float) -> void:
	_dirty = false
	var regrew: Array = []
	for tile in _busy.keys():
		var t: Dictionary = _busy[tile]
		var changed := false
		if t.flash > 0.0:
			t.flash = maxf(t.flash - delta, 0.0)
			changed = true
		if t.hop > 0.0:
			t.hop = maxf(t.hop - delta, 0.0)
			changed = true
		if t.state == "stump":
			t.regrow -= delta
			if t.regrow <= 0.0:
				t.state = "standing"
				t.hits = 0
				t.regrow = 0.0
				changed = true
				regrew.append(t)
		if changed:
			_mark(t.tile)
		if t.state != "stump" and t.flash <= 0.0 and t.hop <= 0.0:
			_busy.erase(tile)
	if regrew.size() > 1:   # signals in `trees` order, as when every tree was walked
		regrew.sort_custom(func(a, b): return _index[a.tile] < _index[b.tile])
	for t in regrew:
		regrown.emit(t.tile)
	var all := model.buildings_view()
	for id in _working_ids():
		var info: Dictionary = all[id]
		var t := _nearest_of(info, _reach_of(id, info))
		if t.is_empty():
			continue
		t.chop += delta
		if t.chop >= float(cfg.get("hit_seconds", 4.0)):
			t.chop = 0.0
			_hit(t)


## Tree entry `t` has a timer to run from now on (a hit, a stump). Entries
## changed by hand (tests, shots) call this too, or refresh() for all.
func _wake(t: Dictionary) -> void:
	if t.state == "stump" or t.flash > 0.0 or t.hop > 0.0:
		_busy[t.tile] = t


## Picks up tree entries changed by hand (tests, shots): their timers run and
## every tree is drawn again.
func refresh() -> void:
	for t in trees:
		_wake(t)
	redraw_all()


func _hit(t: Dictionary) -> void:
	t.hits += 1
	t.flash = float(cfg.get("flash_seconds", 0.15))
	t.hop = float(cfg.get("hop_seconds", 0.15))
	if int(t.hits) >= int(cfg.get("hits", 3)):
		t.state = "stump"
		t.regrow = float(cfg.get("regrow_seconds", 60.0))
		chopped.emit(t.tile)
	_busy[t.tile] = t
	_mark(t.tile)


# --- Save games -------------------------------------------------------------

## [{tile: [x, y], state: "standing" | "stump", regrow: float, hits: int}]
## `hits` is the chop progress: a tree chopped twice comes back chopped twice.
func save_state() -> Array:
	var out := []
	for t in trees:
		out.append({"tile": [t.tile.x, t.tile.y], "state": t.state, "regrow": t.regrow,
			"hits": int(t.hits)})
	return out


func load_state(list: Array) -> void:
	_reset()
	var max_hits := int(cfg.get("hits", 3))
	var cells: Array = []
	for e in list:
		if not e is Dictionary or not e.has("tile"):
			continue
		var tile := Vector2i(int(e.tile[0]), int(e.tile[1]))
		var t := {"tile": tile, "state": "standing", "hits": 0, "regrow": 0.0,
			"chop": 0.0, "flash": 0.0, "hop": 0.0}
		t.state = str(e.get("state", "standing"))
		t.regrow = maxf(float(e.get("regrow", 0.0)), 0.0)
		# A standing tree can be 0..hits-1 chopped (hits would have felled it);
		# a stump is a full `hits`. Old saves have no key: 0, i.e. a fresh tree.
		var hits := clampi(int(e.get("hits", 0)), 0, max_hits)
		t.hits = max_hits if t.state == "stump" else mini(hits, maxi(max_hits - 1, 0))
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


## The sprite for a tree: its stump, its white hit-flash frame, or its normal frame.
func _art(t: Dictionary) -> String:
	if t.state == "stump":
		return "tree_stump.png"
	return "tree_standing_w.png" if t.flash > 0.0 else "tree_standing.png"


static func chunk_key(c: Vector2i) -> Vector2i:
	return Vector2i(floori(float(c.x) / CHUNK), floori(float(c.y) / CHUNK))


func _chunk_for(tile: Vector2i, make := false) -> TreeChunk:
	var key := chunk_key(tile)
	var ch: TreeChunk = _chunks.get(key)
	if ch == null and make:
		ch = TreeChunk.new()
		ch.owner_trees = self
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
func draw_chunk(ch: CanvasItem) -> void:
	var hop_sec := maxf(float(cfg.get("hop_seconds", 0.15)), 0.001)
	var hop_px := float(cfg.get("hop_px", 2))
	for t in ch.list:
		var at := Vector2(t.tile * TILE)
		if t.hop > 0.0:
			at.y -= hop_px * (t.hop / hop_sec)
		at = at.round()
		var tex: Texture2D = Tex.tex(ART_DIR + _art(t))
		if tex != null:
			ch.draw_texture(tex, at)
		else:
			var c := Color("5b3822") if t.state == "stump" else Color("2c5534")
			ch.draw_rect(Rect2(at + Vector2(3, 3), Vector2(10, 10)), c)
