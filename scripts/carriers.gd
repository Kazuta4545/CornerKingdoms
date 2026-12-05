extends Node2D
## Villagers carrying a small item (log, stone, sack, coin) from a Farm,
## Woodcutter, Quarry or Market to the nearest Storehouse and back (village
## mode only). Visual only: it never changes production or the stock.
##
## A producer's village data says what it carries ("carries": "sack"); a
## building type with "depot": true receives it. Routes use the walkers' path
## grid (roads are cheaper and faster, solid buildings are walls): the depot
## with the CHEAPEST walkable path wins, not the closest as the crow flies; a
## producer with no walkable path to any depot gets no carrier.
##
## One carrier per producer that has a villager working in it and is working
## (economy.is_working), at most MAX_CARRIERS in all (separate from MAX_WALKERS).
## Cycle: loads inside the producer, walks to the depot with the item over its
## head, drops it inside, walks back empty. Nothing is drawn while inside.

const TILE := 16
const WALK_SPEED := 12.0         ## px per second on grass (same as the walkers)
const LOAD_SECONDS := 1.5
const DROP_SECONDS := 1.0
const MAX_CARRIERS := 8
const FX_DIR := "res://assets/sprites/fx/"
const ITEMS := ["log", "stone", "sack", "coin"]

var walkers: Node2D              ## walkers.gd: the path grid, door_of, speed_at
var model: GridModel
var catalog: BuildingCatalog
var economy: Economy = null      ## is_working() (hunger, Woodcutter rule, source_check)
var animate := true
var carriers: Array[Dictionary] = []
var _items := {}                 ## item name -> Texture2D


func setup(p_walkers: Node2D, p_model: GridModel, p_catalog: BuildingCatalog) -> void:
	walkers = p_walkers
	model = p_model
	catalog = p_catalog
	for n in ITEMS:
		var path: String = FX_DIR + "carry_%s.png" % n
		_items[n] = load(path) if ResourceLoader.exists(path) else null
	walkers.replanned.connect(replan)
	replan()


## Building ids whose type is a depot (a Storehouse, the old Small storehouse).
func depots() -> Array[int]:
	var out: Array[int] = []
	var all := model.get_all_buildings()
	var ids: Array = all.keys()
	ids.sort()
	for id in ids:
		if catalog.get_type(all[id].type).get("depot", false):
			out.append(id)
	return out


func _center(id: int) -> Vector2:
	var info := model.get_building(id)
	return Vector2(info.origin) + Vector2(info.size) / 2.0


## Cheapest route from producer `src` to a depot as {depot, path}, or {} if none.
## Depots are tried closest first; one whose straight-line gap already exceeds
## the best path found cannot win, so it is skipped without a path search.
func route_for(src: int, depot_ids: Array[int]) -> Dictionary:
	var order: Array = depot_ids.duplicate()
	var here := _center(src)
	order.sort_custom(func(a, b): return _center(a).distance_to(here) < _center(b).distance_to(here))
	var best := {}
	var best_len := INF
	for d in order:
		if _center(d).distance_to(here) > best_len + 8.0:   # + the two buildings' half sizes
			continue
		var a: Vector2i = walkers.door_of(src, _center(d))
		var b: Vector2i = walkers.door_of(d, here)
		if a == walkers.NO_DOOR or b == walkers.NO_DOOR:
			continue
		var path: Array[Vector2i] = walkers.path_between(a, b)
		if path.is_empty():
			continue
		if float(path.size()) < best_len:
			best_len = float(path.size())
			best = {"depot": d, "path": path}
	return best


## Plan again (after a building or a job changed): one carrier per producer.
func replan() -> void:
	carriers.clear()
	var depot_ids := depots()
	if not depot_ids.is_empty():
		var all := model.get_all_buildings()
		var ids: Array = all.keys()
		ids.sort()
		for id in ids:
			if carriers.size() >= MAX_CARRIERS:
				break
			var item := str(catalog.get_type(all[id].type).get("carries", ""))
			if item == "" or not _has_worker(id):
				continue
			var route := route_for(id, depot_ids)
			if route.is_empty():
				continue
			var n := carriers.size()
			var path: Array[Vector2i] = route.path
			carriers.append({
				"src": id, "depot": route.depot, "item": item, "path": path,
				"idx": 0, "pos": walkers._foot(path[0]), "back": false,
				"wait": 0.4 + float(n) * 0.9,   # stagger the starts
				"walked": 0.0, "variant": n % 3,
			})
	set_process(animate and not carriers.is_empty())
	queue_redraw()


func _has_worker(id: int) -> bool:
	var jobs: Jobs = walkers.jobs
	if jobs:
		return jobs.filled(id) > 0
	return int(catalog.get_type(model.get_building(id).type).get("workers", 0)) > 0


func _process(delta: float) -> void:
	if not animate or carriers.is_empty() or not is_visible_in_tree():
		return
	for c in carriers:
		step(c, delta)
	queue_redraw()


## Advance one carrier by `delta` seconds.
func step(c: Dictionary, delta: float) -> void:
	if c.wait > 0.0:
		c.wait -= delta
		if c.wait > 0.0:
			return
		# Leaving the producer: only when it is working, else look again soon.
		if not c.back and economy and not economy.is_working(c.src):
			c.wait = 1.0
		return
	var path: Array[Vector2i] = c.path
	var budget := delta
	while budget > 0.0:
		if c.idx >= path.size() - 1:
			# Arrived: go inside (drop the item / get the next one), then turn around.
			c.wait = LOAD_SECONDS if c.back else DROP_SECONDS
			c.back = not c.back
			path.reverse()
			c.idx = 0
			c.pos = walkers._foot(path[0])
			return
		var cur := Vector2i((c.pos / TILE).floor())
		var speed: float = WALK_SPEED * walkers.speed_at(cur)
		var target: Vector2 = walkers._foot(path[c.idx + 1])
		var dist: float = c.pos.distance_to(target)
		var can := speed * budget
		if can >= dist:
			c.pos = target
			c.idx += 1
			c.walked += dist
			budget -= dist / speed
		else:
			c.pos += (target - c.pos).normalized() * can
			c.walked += can
			budget = 0.0


func is_outside(c: Dictionary) -> bool:
	return c.wait <= 0.0


## True while the carrier holds its item (on the way to the depot).
func has_item(c: Dictionary) -> bool:
	return is_outside(c) and not c.back


func _draw() -> void:
	for c in carriers:
		if not is_outside(c):
			continue
		var tex: Texture2D = walkers._frames[c.variant][int(c.walked / 3.0) % 2]
		var p: Vector2 = c.pos.round()
		if tex:
			draw_texture(tex, p - Vector2(2, 7))
		else:
			draw_rect(Rect2(p - Vector2(1, 4), Vector2(3, 5)), Color.WHITE)
		if has_item(c):
			var item: Texture2D = _items.get(c.item)
			if item:
				draw_texture(item, p - Vector2(floorf(item.get_width() / 2.0), 7 + item.get_height()))
