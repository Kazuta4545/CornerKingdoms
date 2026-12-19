extends Node2D
## Villagers who really carry the goods (village mode only). A Farm, Woodcutter,
## Quarry or Market never adds to the stock itself: while it works it fills its
## own buffer (economy.gd, data/carry.json), and its carrier takes one load out,
## walks it to a depot and only on arrival does the stock gain it. So distance,
## roads and a full Storehouse change the income.
##
## A producer's village data says what it carries ("carries": "sack"); a
## building type with "depot": true receives it. Routes use the walkers' path
## grid (roads are cheaper and faster, solid buildings are walls): the depot
## with the CHEAPEST walkable path wins, not the closest as the crow flies, and
## the path may leave and enter by any door of either building (walkers.doors_of:
## a nearest door that is a walled pocket is not the only way out); a producer
## with no walkable path to any depot gets no carrier, its buffer fills and it
## pauses ("No path to a Storehouse", economy.carry_note).
##
## One carrier per producer that has a villager working in it (no cap on the
## logic; every carrier moves and delivers). Cycle: waits inside the producer
## until the buffer holds a load, takes it, walks to the depot with the item
## over its head, the stock gains the load on arrival (a full stock: it waits at
## the depot and tries again), drops it inside, walks back empty. Nothing is
## drawn while inside. A producer demolished while its carrier walks with a
## load: the carrier keeps the goods in its hands, delivers them and then goes
## (nothing to go home to); an idle carrier goes with the building.
##
## The logic is stepped by town.tick (tick below), not by _process, so sims and
## tests that never run frames see the same income; _process only redraws.

const TILE := 16
const WALK_SPEED := 18.0         ## px per second on grass (carriers hurry: tuned with the loads in data/carry.json so the sims keep their pace)
const LOAD_SECONDS := 1.5
const DROP_SECONDS := 1.0
const EPS := 0.0001
const FX_DIR := "res://assets/sprites/fx/"
const Tex := preload("res://scripts/tex_cache.gd")
const ITEMS := ["log", "stone", "sack", "coin"]

var walkers: Node2D              ## walkers.gd: the path grid, door_of, speed_at
var model: GridModel
var catalog: BuildingCatalog
## The economy whose buffers and stock this carries for (setting it makes this
## node its `hauler`: real carrying is on). Unset = looks only.
var economy: Economy = null:
	set(v):
		economy = v
		if economy != null:
			economy.hauler = self
var animate := true              ## false = not drawn moving (screenshots); the logic never stops
var carriers: Array[Dictionary] = []
## Dusk C-life (D4): the action-effects layer (vfx.gd) for footstep dust and
## prints (null in sims: nothing is emitted).
var vfx: Node2D = null
const STEP_EVERY_PX := 5.0
var _items := {}                 ## item name -> Texture2D
var _no_route := {}              ## producer id -> true: its worker has no walkable way to a depot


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
## The nearest doors are tried first (door_of, as before). A door is not the
## only way out, though — the nearest one can be a walled pocket — so when that
## walk finds no way the walkers' ladder goes next (the best 3 doors of each
## side, walkers.doors_of) and then every pair before the depot is given up.
## The shortest walk wins. Depots are tried closest first; one whose
## straight-line gap already exceeds the best path found cannot win, so it is
## skipped without a search, and so is a door pair farther apart than the best
## walk so far.
func route_for(src: int, depot_ids: Array[int]) -> Dictionary:
	var order: Array = depot_ids.duplicate()
	var here := _center(src)
	order.sort_custom(func(a, b): return _center(a).distance_to(here) < _center(b).distance_to(here))
	var best := {}
	var best_len := INF
	for d in order:
		if _center(d).distance_to(here) > best_len + 8.0:   # + the two buildings' half sizes
			continue
		var out_doors: Array[Vector2i] = walkers.doors_of(src, _center(d))
		var in_doors: Array[Vector2i] = walkers.doors_of(d, here)
		if out_doors.is_empty() or in_doors.is_empty():
			continue
		var got := {}
		var path: Array[Vector2i] = walkers.path_between(out_doors[0], in_doors[0])
		if not path.is_empty():
			got = {"path": path, "len": float(path.size())}
		else:
			got = _door_route(out_doors, in_doors, best_len, false)
			if got.is_empty():
				got = _door_route(out_doors, in_doors, best_len, true)
		if not got.is_empty() and float(got.len) < best_len:
			best_len = float(got.len)
			best = {"depot": d, "path": got.path}
	return best


## The shortest walk between two door lists as {path, len}, or {}. `full` false:
## the walkers' ladder (doors 0..2 of each side, six pairs); true: every other
## pair. A pair farther apart as the crow flies than `limit` cannot beat it.
func _door_route(a_doors: Array[Vector2i], b_doors: Array[Vector2i], limit: float, full: bool) -> Dictionary:
	var got := {}
	for i in a_doors.size():
		for j in b_doors.size():
			if full == (i < 3 and j < 3 and i + j <= 2):
				continue
			var a := a_doors[i]
			var b := b_doors[j]
			if Vector2(b - a).length() >= minf(limit, float(got.get("len", INF))):
				continue
			var path: Array[Vector2i] = walkers.path_between(a, b)
			if path.is_empty():
				continue
			if float(path.size()) < float(got.get("len", INF)):
				got = {"path": path, "len": float(path.size())}
	return got


## True unless the producer has a worker but no walkable way to any depot.
func has_route(src: int) -> bool:
	return not _no_route.has(src)


func _new_carrier(src: int, route: Dictionary, item: String, n: int) -> Dictionary:
	var path: Array[Vector2i] = route.path
	return {
		"src": src, "depot": route.depot, "item": item, "path": path,
		"res": Economy.carry_res(catalog.get_type(model.get_building(src).type)),
		"idx": 0, "pos": walkers._foot(path[0]), "back": false,
		"wait": 0.0, "idle": true,    # inside the producer, waiting for a full load
		"halt": false,                # standing at the depot, the stock is full
		"load": 0.0, "walked": 0.0, "variant": n % 3,
		"orphan": false,              # true: its producer is gone, it finishes this delivery then goes
	}


## Plan again (after a building or a job changed): one carrier per producer with
## a worker. A carrier keeps its trip when it is on its way and the depot and the
## rest of the road still stand; one inside its producer takes the cheapest route
## again; one whose trip broke up goes home and its load goes back to the buffer.
func replan() -> void:
	var old := {}
	for c in carriers:
		old[c.src] = c
	carriers.clear()
	_no_route.clear()
	var depot_ids := depots()
	var all := model.get_all_buildings()
	var ids: Array = all.keys()
	ids.sort()
	for id in ids:
		var item := str(catalog.get_type(all[id].type).get("carries", ""))
		if item == "":
			continue
		var prev: Dictionary = old.get(id, {})
		if not _has_worker(id):
			_give_back(prev)
			continue
		var at_home: bool = not prev.is_empty() and (prev.idle or (prev.wait > 0.0 and not prev.back))
		if not prev.is_empty() and not at_home and _trip_ok(prev, depot_ids):
			carriers.append(prev)
			continue
		var route := route_for(id, depot_ids)
		if route.is_empty():
			_give_back(prev)
			_no_route[id] = true
			continue
		if at_home:
			var path: Array[Vector2i] = route.path
			prev.depot = route.depot
			prev.path = path
			prev.idx = 0
			prev.pos = walkers._foot(path[0])
			carriers.append(prev)
			continue
		_give_back(prev)
		carriers.append(_new_carrier(id, route, item, carriers.size()))
	for id in old:
		if not all.has(id):
			_keep_orphan(old[id], depot_ids)
	set_process(animate and not carriers.is_empty())
	queue_redraw()


## The depot is still a depot and every tile left of the walk is still walkable.
func _trip_ok(c: Dictionary, depot_ids: Array[int]) -> bool:
	if not depot_ids.has(c.depot):
		return false
	var path: Array[Vector2i] = c.path
	for i in range(int(c.idx), path.size()):
		if not walkers.is_walkable(path[i]):
			return false
	return true


## The producer is gone (demolished while its carrier walked): a carrier that
## holds a load on its way to a depot still delivers it (the goods are in its
## hands, not in the building's buffer) and then goes. An idle carrier, one
## walking back empty, or one whose route broke up goes with the building (its
## load, if any, is lost like the buffer).
func _keep_orphan(c: Dictionary, depot_ids: Array[int]) -> void:
	if c.is_empty() or c.get("done", false):
		return
	if c.get("idle", false) or c.get("back", false) or float(c.get("load", 0.0)) <= EPS:
		return
	if not _trip_ok(c, depot_ids):
		return
	c["orphan"] = true
	carriers.append(c)


func _give_back(c: Dictionary) -> void:
	if not c.is_empty() and economy != null and float(c.get("load", 0.0)) > 0.0:
		economy.give_back(c.src, float(c.load))


func _has_worker(id: int) -> bool:
	var jobs: Jobs = walkers.jobs
	if jobs:
		return jobs.filled(id) > 0
	return int(catalog.get_type(model.get_building(id).type).get("workers", 0)) > 0


func _process(_delta: float) -> void:
	if animate and not carriers.is_empty() and is_visible_in_tree():
		queue_redraw()


## One step of every carrier (town.tick calls this after the economy's tick, so
## a buffer filled this frame can be taken the same frame).
func tick(delta: float) -> void:
	for c in carriers:
		step(c, delta)
	var i := carriers.size() - 1
	var gone := false
	while i >= 0:
		if carriers[i].get("done", false):
			carriers.remove_at(i)
			gone = true
		i -= 1
	if gone:
		set_process(animate and not carriers.is_empty())
		queue_redraw()


## Takes a load out of the producer's buffer. Without an economy (looks only) a
## carrier needs no load.
func _take(c: Dictionary) -> bool:
	if economy == null:
		c.load = 0.0
		return true
	var l := economy.take_load(c.src)
	if l <= 0.0:
		return false
	c.load = l
	return true


## The stock takes what it has room for; true once the carrier holds nothing.
func _deliver(c: Dictionary) -> bool:
	if economy == null or float(c.get("load", 0.0)) <= EPS:
		c.load = 0.0
		return true
	c.load -= economy.resources.add(c.res, c.load)
	if c.load <= EPS:
		c.load = 0.0
		return true
	return false


## Inside the depot: drop the item, then walk back the way it came.
func _turn_around(c: Dictionary) -> void:
	if c.get("orphan", false):
		c.load = 0.0
		c["done"] = true
		return
	var path: Array[Vector2i] = c.path
	c.wait = DROP_SECONDS
	c.back = true
	c.halt = false
	path.reverse()
	c.idx = 0
	c.pos = walkers._foot(path[0])


## Advance one carrier by `delta` seconds.
func step(c: Dictionary, delta: float) -> void:
	if c.get("idle", false):
		if _take(c):
			c.idle = false
			c.wait = LOAD_SECONDS
		return
	if c.wait > 0.0:
		c.wait -= delta
		return
	if c.get("halt", false):
		if _deliver(c):
			_turn_around(c)
		return
	var walked0: float = float(c.get("walked", 0.0))
	var path: Array[Vector2i] = c.path
	var budget := delta
	while budget > 0.0:
		if c.idx >= path.size() - 1:
			if c.back:
				# Home: wait inside for the next full load.
				path.reverse()
				c.idx = 0
				c.pos = walkers._foot(path[0])
				c.back = false
				c.idle = true
			elif _deliver(c):
				_turn_around(c)
			else:
				c.halt = true   # the stock is full: wait at the depot door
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
	if vfx != null and Look.effects and Look.motion():
		var s0 := int(walked0 / STEP_EVERY_PX)
		var s1 := int(float(c.walked) / STEP_EVERY_PX)
		if s1 > s0:
			var col: Color = vfx.ground_col()
			var foot: Vector2 = Vector2(c.pos).round() + Vector2(0, 1)
			for s in range(s0, mini(s1, s0 + 4)):
				vfx.emit_print(Vector2(foot.x - 1.0, foot.y), col)
				if s % 2 == 0:
					vfx.emit_step(foot + Vector2(0, -1), col)


func is_outside(c: Dictionary) -> bool:
	return c.wait <= 0.0 and not c.get("idle", false)


## True while the carrier holds its item (on the way to the depot).
func has_item(c: Dictionary) -> bool:
	return is_outside(c) and not c.back


# --- Save games (save version 10) --------------------------------------------

## {buffers: {producer id: amount}, carriers: [{src, depot, path, idx, pos, back,
## wait, idle, halt, load, walked, variant}]}.
func save_state() -> Dictionary:
	var list := []
	for c in carriers:
		if c.get("done", false):
			continue
		list.append({"src": c.src, "depot": c.depot, "path": c.path.duplicate(), "idx": c.idx, "pos": c.pos,
			"back": c.back, "wait": c.wait, "idle": c.idle, "halt": c.halt, "load": c.load,
			"walked": c.walked, "variant": c.variant,
			"orphan": bool(c.get("orphan", false)), "item": c.item, "res": c.res})
	var buf := {}
	if economy != null:
		for id in economy.buffers:
			buf[id] = economy.buffers[id]
	return {"buffers": buf, "carriers": list}


## Back to a saved state. `d` = {} (a save from before version 10): empty
## buffers and a fresh carrier at every producer with a worker.
func load_state(d: Dictionary) -> void:
	var all := model.get_all_buildings()
	carriers.clear()   # nothing kept from before: carriers come from the save, or fresh
	if economy != null:
		economy.buffers.clear()
		var buf: Dictionary = d.get("buffers", {})
		for id in buf:
			if all.has(int(id)) and str(catalog.get_type(all[int(id)].type).get("carries", "")) != "":
				economy.buffers[int(id)] = float(buf[id])
	replan()
	var depot_ids := depots()
	for s in d.get("carriers", []):
		var c := {}
		for k in carriers:
			if k.src == int(s.src):
				c = k
		var restored := false
		if c.is_empty():
			c = _restore_orphan(s)
			if c.is_empty():
				if economy != null:
					economy.give_back(int(s.src), float(s.get("load", 0.0)))
				continue
			restored = true
		var path: Array[Vector2i] = []
		for p in s.path:
			path.append(Vector2i(p))
		var ok := depot_ids.has(int(s.depot)) and not path.is_empty() and int(s.idx) >= 0 and int(s.idx) < path.size()
		for cell in path:
			ok = ok and walkers.is_walkable(cell)
		if not ok:
			if economy != null and not restored:
				economy.give_back(c.src, float(s.get("load", 0.0)))
			continue
		c.depot = int(s.depot)
		c.path = path
		c.idx = int(s.idx)
		c.pos = Vector2(s.pos)
		c.back = bool(s.back)
		c.wait = float(s.wait)
		c.idle = bool(s.idle)
		c.halt = bool(s.halt)
		c.load = float(s.load)
		c.walked = float(s.walked)
		c.variant = int(s.variant)
		if restored:
			carriers.append(c)
	queue_redraw()


## A saved carrier whose producer no longer stands: restore it only when the
## save says it is an orphan still holding a load (`orphan`, `item`, `res`).
func _restore_orphan(s: Dictionary) -> Dictionary:
	if not bool(s.get("orphan", false)):
		return {}
	if float(s.get("load", 0.0)) <= EPS or bool(s.get("idle", true)) or bool(s.get("back", false)):
		return {}
	var item := str(s.get("item", ""))
	var res := str(s.get("res", ""))
	if item == "" or res == "":
		return {}
	var empty: Array[Vector2i] = []
	return {"src": int(s.src), "depot": int(s.depot), "item": item, "res": res,
		"path": empty, "idx": int(s.idx), "pos": Vector2.ZERO, "back": false,
		"wait": float(s.wait), "idle": false, "halt": bool(s.halt), "load": float(s.load),
		"walked": float(s.walked), "variant": int(s.variant), "orphan": true}


func _draw() -> void:
	for c in carriers:   # contact shadows first, under every carrier
		if is_outside(c):
			Tex.draw_contact_shadow(self, c.pos.round().x, c.pos.round().y, 5)
	for c in carriers:
		if not is_outside(c):
			continue
		var tex: Texture2D = walkers._frames[c.variant][int(c.walked / 3.0) % walkers.WALK_FRAMES]
		var p: Vector2 = c.pos.round()
		if tex:
			draw_texture(tex, p - Vector2(2, 7))
		else:
			draw_rect(Rect2(p - Vector2(1, 4), Vector2(3, 5)), DuskColours.WHITE)
		if has_item(c):
			var item: Texture2D = _items.get(c.item)
			if item:
				draw_texture(item, p - Vector2(floorf(item.get_width() / 2.0), 7 + item.get_height()))
