extends Node2D
## The town's BUILDER (construction stage C2; village mode only): the one
## villager of the builder job (jobs.gd ensure_builder) that carries a building
## site's materials and builds it.
##
## A trip (numbers in data/construction.json): walk to the nearest depot by
## walking cost (carriers.gd route_for -- the same path code, roads cheaper;
## the Keep when no depot can be reached), take one load (builder_load, less
## when the site needs less or the stock has less) of the site's most-missing
## resource the stock has, walk to the site with the item over its head, deliver
## it and build while it stands there. The stock drops as the load LEAVES the
## depot; construction.gd advance() only lets a site get as far as what it has
## delivered, so the builder delivers, builds up to that, and fetches again.
##
## It serves the sites in placement order (lowest building id first) and skips a
## site whose missing materials are all out of stock (that site says "Waiting
## for Wood"); it then stands at the site and sets out as soon as stock arrives.
## With no site it is idle. The logic is stepped by town.tick (not by _process),
## so sims and tests that never run frames see the same trips; _process only
## redraws. Raiders do not target it (it is not a unit), like the carriers.

const TILE := 16
const WALK_SPEED := 18.0         ## px per second on grass (carriers hurry the same)
const EPS := 0.0001
const FX_DIR := "res://assets/sprites/fx/"
const ITEMS := ["log", "stone", "sack", "coin"]
const Tex := preload("res://scripts/tex_cache.gd")

var walkers: Node2D              ## walkers.gd: the path grid and door_of
var model: GridModel
var catalog: BuildingCatalog
var construction = null          ## construction.gd (the sites and their materials)
var routers: Node2D = null       ## carriers.gd: depots() and route_for() (its path code)
var economy: Economy = null      ## the stock
var impacts: Node = null         ## impacts.gd: the build dust
var animate := true              ## false = not redrawn (screenshots); the logic never stops

## "idle" (no site worth serving), "to_site" (walking there, maybe carrying),
## "at_site" (building or waiting for stock), "to_depot" (after a load).
var state := "idle"
var site := 0                    ## the site it serves (0 = none)
var res := ""                    ## the resource of the trip
var want := 0                    ## what it means to take (the depot may have less)
var load := 0.0                  ## what it carries now
var path: Array[Vector2i] = []
var idx := 0
var pos := Vector2.ZERO          ## its feet, px (Vector2.ZERO = not placed yet)
var walked := 0.0
var variant := 0
var dust := 0.0                  ## seconds since the last build dust puff
var _items := {}                 ## sprite name -> Texture2D


func setup(p_walkers: Node2D, p_model: GridModel, p_catalog: BuildingCatalog, p_routers: Node2D) -> void:
	walkers = p_walkers
	model = p_model
	catalog = p_catalog
	routers = p_routers
	for n in ITEMS:
		var f: String = FX_DIR + "carry_%s.png" % n
		_items[n] = load(f) if ResourceLoader.exists(f) else null


# --- What it is doing ---------------------------------------------------------

## True while a villager is the builder (jobs.gd ensure_builder): with nobody
## the site says "Needs a builder".
func assigned() -> bool:
	if walkers == null:
		return false
	var jobs: Jobs = walkers.jobs
	return jobs != null and jobs.count(Jobs.BUILDER) > 0


## True while it stands at site `id` working (construction.advance asks this).
func working_at(id: int) -> bool:
	return state == "at_site" and site == id


## True while it holds a load on its way to the site.
func carrying() -> bool:
	return load > EPS and state == "to_site"


## How much of `r` the store holds (0 with no economy: a look-only rig).
func stock_of(r: String) -> float:
	return economy.resources.get_amount(r) if economy != null else 0.0


# --- Every tick ---------------------------------------------------------------

func tick(delta: float) -> void:
	if construction == null or walkers == null or delta <= 0.0:
		return
	if not assigned():
		if load > EPS:
			_give_back(res, load)   # off the job with a load: it never arrived
		_reset()
		return
	if site != 0 and not construction.is_site(site):
		if load > EPS:
			_give_back(res, load)   # the site fell: the load never arrived
		_reset()
	if state == "idle":
		if not _choose():
			return
	if state == "to_site" or state == "to_depot":
		if _walk(delta):
			_arrive()
	elif state == "at_site":
		_work(delta)


## The next site worth serving: the lowest id that needs materials the stock
## can pay for, or that needs building with what it has. With none of those, the
## oldest site at all (the builder stands there, so it can say why it waits:
## "Waiting for Wood"). False when there is no site.
func _choose() -> bool:
	var ids: Array = construction.sites.keys()
	ids.sort()
	for id in ids:
		if _wants(int(id)):
			return _go_to(int(id))
	if not ids.is_empty():
		return _go_to(int(ids[0]))
	return false


## Stands at site `id` (walks there when it is not already at it).
func _go_to(id: int) -> bool:
	site = id
	res = ""
	want = 0
	load = 0.0
	_ensure_place(site)
	if _path_to_site():
		state = "to_site"
	else:
		state = "at_site"   # no walkable way: it stands at the site anyway
	return true


## True for a site it can help now: something is still missing and the stock
## has it, or everything has arrived and the work is not done.
func _wants(id: int) -> bool:
	if not construction.is_site(id):
		return false
	var miss: Dictionary = construction.missing(id)
	if miss.is_empty():
		return true   # everything has arrived: it needs the work
	for r in miss:
		if stock_of(str(r)) >= 1.0:
			return true
	return false


## At the site: a build dust puff about once a second WHILE it builds, then
## either the work (construction.gd advance moves it) or the next trip.
func _work(delta: float) -> void:
	if not construction.is_site(site):
		_reset()
		return
	if construction.can_build(site):
		dust += delta
		var every: float = float(construction.cfg.get("builder_dust_seconds", 1.0))
		if every > 0.0 and dust >= every:
			dust = 0.0
			if impacts != null and impacts.has_method("spawn"):
				impacts.spawn("builddust", pos)
		return
	dust = 0.0
	if _fetch():
		return
	# Nothing to fetch and another site could be served: go to that one (this
	# site stays where it is and says why it waits).
	if _other_wanted():
		_reset()


## Sets out for the next load: the most-missing resource the stock has. False
## when the stock cannot pay for any of it.
func _fetch() -> bool:
	var miss: Dictionary = construction.missing(site)
	var pick := ""
	var best := 0
	for r in miss:   # the cost's order: a tie keeps the earlier resource
		var left := int(miss[r])
		if left > best and stock_of(str(r)) >= 1.0:
			pick = str(r)
			best = left
	if pick == "":
		return false
	res = pick
	want = mini(construction.builder_load(), best)
	if not _start_depot_trip():
		res = ""
		want = 0
		return false
	state = "to_depot"
	return true


## True when a site other than this one is worth serving now.
func _other_wanted() -> bool:
	for id in construction.sites:
		if int(id) != site and _wants(int(id)):
			return true
	return false


## Walks to a depot's door: the nearest by walking cost (carriers.route_for),
## the Keep when no depot can be reached. When its own door is walled off in a
## pocket (a site can seal a way in), it takes the walk the carriers' route
## gives, from the site's other door. False when neither can be reached.
func _start_depot_trip() -> bool:
	var depot := _depot_for(site)
	if depot == 0:
		return false
	var from := _cell()
	var door := _door_of(depot, from)
	if door != GridModel.NO_TILE:
		var p: Array[Vector2i] = walkers.path_between(from, door)
		if not p.is_empty():
			_set_path(p)
			return true
	for one_id in [depot, _keep_id()]:
		if int(one_id) == 0 or routers == null:
			continue
		var one: Array[int] = [int(one_id)]
		var route: Dictionary = routers.route_for(site, one)
		if route.is_empty():
			continue
		var p2: Array[Vector2i] = route.path
		if not p2.is_empty():
			_set_path(p2)
			return true
	return false


## Starts walking `p` from its first tile.
func _set_path(p: Array[Vector2i]) -> void:
	path = p
	idx = 0
	pos = walkers._foot(path[0])


## The depot a trip goes to: the cheapest walkable one (the nearest
## Storehouse), else the Keep (Jamie: the Keep when there is no depot).
func _depot_for(id: int) -> int:
	if routers != null:
		var route: Dictionary = routers.route_for(id, routers.depots())
		if not route.is_empty():
			return int(route.depot)
	return _keep_id()


# --- Walking -------------------------------------------------------------------

## One step of the walk; true on arrival.
func _walk(delta: float) -> bool:
	var budget := delta
	while budget > 0.0:
		if idx >= path.size() - 1:
			return true
		var cur := Vector2i((pos / TILE).floor())
		var speed: float = WALK_SPEED * walkers.speed_at(cur)
		var target: Vector2 = walkers._foot(path[idx + 1])
		var dist: float = pos.distance_to(target)
		var can := speed * budget
		if can >= dist:
			pos = target
			idx += 1
			walked += dist
			budget -= dist / maxf(speed, 0.01)
		else:
			pos += (target - pos).normalized() * can
			walked += can
			budget = 0.0
	return idx >= path.size() - 1


## The end of a leg: at the depot take the load and turn back; at the site hand
## it over and start (or wait for) the work.
func _arrive() -> void:
	if state == "to_depot":
		_take_load()
		path.reverse()   # the way it came, now carrying (or empty: the stock was out)
		idx = 0
		if not path.is_empty():
			pos = walkers._foot(path[0])
		state = "to_site"
		return
	if load > EPS and construction != null and construction.is_site(site):
		construction.deliver(site, res, load)
	load = 0.0
	res = ""
	want = 0
	dust = 0.0
	state = "at_site"


## The stock drops as the load leaves the depot (the caller has already paid:
## what happens between the site and back is the town's problem, as Jamie asked).
func _take_load() -> void:
	load = 0.0
	if economy == null or res == "" or want <= 0:
		return
	var n := minf(float(want), floorf(stock_of(res)))
	if n <= 0.0:
		return
	economy.resources.add(res, -n)
	load = n


# --- Places and paths ----------------------------------------------------------

func _cell() -> Vector2i:
	return Vector2i((pos / TILE).floor())


func _center_of(id: int) -> Vector2:
	var info: Dictionary = model.get_building(id)
	return Vector2(info.origin) + Vector2(info.size) / 2.0


## The first time it is needed, the builder steps out of the Keep.
func _ensure_place(id: int) -> void:
	if pos != Vector2.ZERO:
		return
	var keep := _keep_id()
	var door := GridModel.NO_TILE
	if keep != 0:
		door = _door_of(keep, _center_of(id))
	if door == GridModel.NO_TILE:
		door = _door_of(id, _center_of(id))
	if door != GridModel.NO_TILE:
		pos = walkers._foot(door)


## A walkable door of `id`, nearest to `toward` (then any other door: a front
## tile in a pocket is not the only way out).
func _door_of(id: int, toward: Vector2i) -> Vector2i:
	var door: Vector2i = walkers.door_of(id, Vector2(toward))
	if door != GridModel.NO_TILE:
		return door
	var doors: Array[Vector2i] = walkers.doors_of(id, Vector2(toward))
	return doors[0] if not doors.is_empty() else GridModel.NO_TILE


func _keep_id() -> int:
	var all := model.get_all_buildings()
	var ids: Array = all.keys()
	ids.sort()
	for id in ids:
		if catalog.get_type(all[id].type).get("keep", false):
			return int(id)
	return 0


## The walk from where it stands to its site's door.
func _path_to_site() -> bool:
	if construction == null or not construction.is_site(site):
		return false
	var door := _door_of(site, _cell())
	if door == GridModel.NO_TILE:
		return false
	var p: Array[Vector2i] = walkers.path_between(_cell(), door)
	if p.is_empty():
		return false
	path = p
	idx = 0
	pos = walkers._foot(path[0])
	return true


# --- A site finished or fell ---------------------------------------------------

## The site it served is built: nothing to carry any more.
func site_finished(id: int) -> void:
	if site == id:
		_reset()


## The site it served was demolished or destroyed: a load in its hands goes
## back to the stock (it never arrived), then it picks the next site.
func site_gone(id: int) -> void:
	if site != id:
		return
	if load > EPS:
		_give_back(res, load)
	_reset()


func _give_back(r: String, amount: float) -> void:
	if economy != null and r != "" and amount > 0.0:
		economy.resources.add(r, amount)


func _reset() -> void:
	state = "idle"
	site = 0
	res = ""
	want = 0
	load = 0.0
	path = []
	idx = 0
	dust = 0.0


# --- Save games (version 16) ---------------------------------------------------

## {"site": [x, y], "res": "wood", "load": 10} while it carries a load ({} when
## it does not): the stock already paid for that load, so it must neither be
## lost nor doubled. Everything else (a walk out to a depot) starts again.
func save_state() -> Dictionary:
	if load <= EPS or construction == null or not construction.is_site(site):
		return {}
	var at: Vector2i = construction.record_of(site).origin
	return {"site": [at.x, at.y], "res": res, "load": load}


## Back from a save: a carried load goes back into the builder's hands at its
## site, the last leg (the depot's door to the site) walked again, so the trip
## finishes. Site gone, or no way to it: the load goes back to the stock.
func load_state(d: Dictionary) -> void:
	_reset()
	if d.is_empty() or construction == null or walkers == null:
		return
	var at := Vector2i(int(d.get("site", [0, 0])[0]), int(d.get("site", [0, 0])[1]))
	var id := _site_at(at)
	if id == 0:
		_give_back(str(d.get("res", "")), float(d.get("load", 0.0)))
		return
	site = id
	res = str(d.get("res", ""))
	load = float(d.get("load", 0.0))
	want = int(load)
	_ensure_place(id)
	var depot := _depot_for(id)
	if depot == 0 or not _path_from_depot(depot):
		_give_back(res, load)
		_reset()
		return
	state = "to_site"


## The site at `at` (0 = none): a site gets a new building id on load.
func _site_at(at: Vector2i) -> int:
	for id in construction.sites:
		if construction.sites[id].origin == at:
			return int(id)
	return 0


## The road from a depot's door to the site (carriers.route_for works the site
## to the depot way; this walks it backwards).
func _path_from_depot(depot: int) -> bool:
	if routers == null:
		return false
	var one: Array[int] = [depot]
	var route: Dictionary = routers.route_for(site, one)
	if route.is_empty():
		return false
	var p: Array[Vector2i] = route.path
	p.reverse()
	path = p
	idx = 0
	pos = walkers._foot(path[0])
	return true


# --- Drawing --------------------------------------------------------------------

func _process(_delta: float) -> void:
	if animate and assigned() and state != "idle" and is_visible_in_tree():
		queue_redraw()


func is_outside() -> bool:
	return pos != Vector2.ZERO and assigned()


func _draw() -> void:
	if not is_outside():
		return
	Tex.draw_contact_shadow(self, pos.round().x, pos.round().y, 5)
	var tex: Texture2D = walkers._frames[variant][int(walked / 3.0) % 2]
	var p: Vector2 = pos.round()
	if tex:
		draw_texture(tex, p - Vector2(2, 7))
	else:
		draw_rect(Rect2(p - Vector2(1, 4), Vector2(3, 5)), Color.WHITE)
	if carrying():
		var item: Texture2D = _items.get(str(construction.cfg.get("builder_items", {}).get(res, "")))
		if item:
			draw_texture(item, p - Vector2(floorf(item.get_width() / 2.0), 7 + item.get_height()))
