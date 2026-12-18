extends Node2D
## The town's BUILDERS (construction stage C2, a crew since ALIVE stage 2;
## village mode only): the villagers of the builder job (jobs.gd
## ensure_builder) that carry the building sites' materials and build them.
##
## How many: the player sets the count (construction.gd `wanted`, 0..
## builders_max, default `builders` = 1, saved). While any site waits the job
## has that many slots; idle villagers fill them at once, and only the FIRST
## builder may be taken from another job (jobs.gd). Each villager of the job is
## one member of `crew`, with its own trip; the crew grows and shrinks with the
## job's count (a member that leaves with a load gives it back to the stock).
##
## A trip (numbers in data/construction.json): walk to the nearest depot by
## walking cost (carriers.gd route_for -- the same path code, roads cheaper;
## the Keep when no depot can be reached), take one load (builder_load, less
## when the site needs less or the stock has less) of the site's most-missing
## resource the stock has, walk to the site with the item over its head, deliver
## it and build while it stands there. The stock drops as the load LEAVES the
## depot; construction.gd advance() only lets a site get as far as what it has
## delivered, so a builder delivers, builds up to that, and fetches again.
##
## Several builders: a member picks the site it can help with the FEWEST crew
## members on it (a tie goes to the oldest site, lowest building id), so two
## builders split two sites and share one when only one waits. What another
## member already carries (or set out to fetch) for a site counts as on its way,
## so nobody fetches the same Wood twice. The first member at a site keeps
## working while the others fetch the rest; a site gains `delta` for every
## member working at it (construction.gd advance), never past what arrived.
## With one builder all of this is the C2 builder exactly.
##
## A member serves the sites in that order and skips a site whose missing
## materials are all out of stock (that site says "Waiting for Wood"); it then
## stands at the site and sets out as soon as stock arrives. With no site it is
## idle. The logic is stepped by town.tick (not by _process), so sims and tests
## that never run frames see the same trips; _process only redraws. Raiders do
## not target the builders (they are not units), like the carriers.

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
## One Member per villager of the builder job, in the order they joined.
var crew: Array = []
## The wolf on Help build (wolf.gd on_the_way): (site id, resource) -> what it
## brings or went to fetch, so nobody fetches the same load twice. Unset = none.
var extra_on_the_way: Callable = Callable()
var _items := {}                 ## sprite name -> Texture2D


## One builder of the crew: its trip and where it stands.
class Member:
	extends RefCounted
	var c: Node2D                    ## the crew (builders.gd)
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

	func _init(p_crew: Node2D, p_variant: int) -> void:
		c = p_crew
		variant = p_variant

	## True while it holds a load on its way to the site.
	func carrying() -> bool:
		return load > EPS and state == "to_site"

	## What it brings (or set out to fetch) for site `id` of resource `r`.
	func on_the_way(id: int, r: String) -> float:
		if site != id or res != r:
			return 0.0
		if state == "to_depot":
			return float(want)
		if state == "to_site":
			return load
		return 0.0

	func tick(delta: float) -> void:
		if site != 0 and not c.construction.is_site(site):
			if load > EPS:
				c._give_back(res, load)   # the site fell: the load never arrived
			reset()
		if state == "idle":
			if not _choose():
				return
		if state == "to_site" or state == "to_depot":
			if _walk(delta):
				_arrive()
		elif state == "at_site":
			_work(delta)

	## The site worth serving with the fewest other members on it (a tie: the
	## oldest); with none worth it, the oldest of the least-served sites (it
	## stands there, so the site can say why it waits). False with no site.
	func _choose() -> bool:
		var ids: Array = c.construction.sites.keys()
		ids.sort()
		var best := 0
		var best_n := 1 << 30
		for id in ids:
			if c.wants(int(id), self):
				var n: int = c.members_on(int(id), self)
				if n < best_n:
					best = int(id)
					best_n = n
		if best == 0:
			for id in ids:
				var n: int = c.members_on(int(id), self)
				if n < best_n:
					best = int(id)
					best_n = n
		if best == 0:
			return false
		return _go_to(best)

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

	## At the site: a build dust puff about once a second while it builds (the
	## first worker of the site only), then the work (construction.gd advance
	## moves it) or the next trip. A second worker fetches what is still to come
	## while the first keeps building.
	func _work(delta: float) -> void:
		if not c.construction.is_site(site):
			reset()
			return
		if c.construction.can_build(site):
			var first: bool = c.first_worker_at(site) == self
			if not first and c.fetchable(site, self) and _fetch():
				return
			dust += delta
			var every: float = float(c.construction.cfg.get("builder_dust_seconds", 1.0))
			if first and every > 0.0 and dust >= every:
				dust = 0.0
				if c.impacts != null and c.impacts.has_method("spawn"):
					c.impacts.spawn("builddust", pos)
			return
		dust = 0.0
		if _fetch():
			return
		# Nothing to fetch and another site could be served: go to that one (this
		# site stays where it is and says why it waits).
		if c.other_wanted(site, self):
			reset()

	## Sets out for the next load: the most-missing resource the stock has,
	## counting what the rest of the crew already brings. False when the stock
	## cannot pay for any of it.
	func _fetch() -> bool:
		var miss: Dictionary = c.uncommitted(site, self)
		var pick := ""
		var best := 0
		for r in miss:   # the cost's order: a tie keeps the earlier resource
			var left := int(miss[r])
			if left > best and c.stock_of(str(r)) >= 1.0:
				pick = str(r)
				best = left
		if pick == "":
			return false
		res = pick
		want = mini(c.construction.builder_load(), best)
		if not _start_depot_trip():
			res = ""
			want = 0
			return false
		state = "to_depot"
		return true

	## Walks to a depot's door: the nearest by walking cost (carriers.route_for),
	## the Keep when no depot can be reached. When its own door is walled off in a
	## pocket (a site can seal a way in), it takes the walk the carriers' route
	## gives, from the site's other door. False when neither can be reached.
	func _start_depot_trip() -> bool:
		var depot: int = c.depot_for(site)
		if depot == 0:
			return false
		var from := cell()
		var door: Vector2i = c.door_of(depot, from)
		if door != GridModel.NO_TILE:
			var p: Array[Vector2i] = c.walkers.path_between(from, door)
			if not p.is_empty():
				_set_path(p)
				return true
		for one_id in [depot, c.keep_id()]:
			if int(one_id) == 0 or c.routers == null:
				continue
			var one: Array[int] = [int(one_id)]
			var route: Dictionary = c.routers.route_for(site, one)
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
		pos = c.walkers._foot(path[0])

	## One step of the walk; true on arrival.
	func _walk(delta: float) -> bool:
		var budget := delta
		while budget > 0.0:
			if idx >= path.size() - 1:
				return true
			var cur := Vector2i((pos / TILE).floor())
			var speed: float = WALK_SPEED * c.walkers.speed_at(cur)
			var target: Vector2 = c.walkers._foot(path[idx + 1])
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

	## The end of a leg: at the depot take the load and turn back; at the site
	## hand it over and start (or wait for) the work.
	func _arrive() -> void:
		if state == "to_depot":
			_take_load()
			path.reverse()   # the way it came, now carrying (or empty: the stock was out)
			idx = 0
			if not path.is_empty():
				pos = c.walkers._foot(path[0])
			state = "to_site"
			return
		if load > EPS and c.construction != null and c.construction.is_site(site):
			c.construction.deliver(site, res, load)
			c.delivered.emit(site, res, load)
		load = 0.0
		res = ""
		want = 0
		dust = 0.0
		state = "at_site"

	## The stock drops as the load LEAVES the depot (the caller has already paid:
	## what happens between the site and back is the town's problem, as Jamie asked).
	func _take_load() -> void:
		load = 0.0
		if c.economy == null or res == "" or want <= 0:
			return
		var n := minf(float(want), floorf(c.stock_of(res)))
		if n <= 0.0:
			return
		c.economy.resources.add(res, -n)
		load = n

	func cell() -> Vector2i:
		return Vector2i((pos / TILE).floor())

	## The first time it is needed, the builder steps out of the Keep.
	func _ensure_place(id: int) -> void:
		if pos != Vector2.ZERO:
			return
		var keep: int = c.keep_id()
		var door := GridModel.NO_TILE
		if keep != 0:
			door = c.door_of(keep, c.center_of(id))
		if door == GridModel.NO_TILE:
			door = c.door_of(id, c.center_of(id))
		if door != GridModel.NO_TILE:
			pos = c.walkers._foot(door)

	## The walk from where it stands to its site's door.
	func _path_to_site() -> bool:
		if c.construction == null or not c.construction.is_site(site):
			return false
		var door: Vector2i = c.door_of(site, cell())
		if door == GridModel.NO_TILE:
			return false
		var p: Array[Vector2i] = c.walkers.path_between(cell(), door)
		if p.is_empty():
			return false
		path = p
		idx = 0
		pos = c.walkers._foot(path[0])
		return true

	## The road from a depot's door to the site (carriers.route_for works the
	## site to the depot way; this walks it backwards).
	func path_from_depot(depot: int) -> bool:
		if c.routers == null:
			return false
		var one: Array[int] = [depot]
		var route: Dictionary = c.routers.route_for(site, one)
		if route.is_empty():
			return false
		var p: Array[Vector2i] = route.path
		p.reverse()
		path = p
		idx = 0
		pos = c.walkers._foot(path[0])
		return true

	## {"site": [x, y], "res": "wood", "load": 10} while it carries a load ({}
	## when it does not).
	func save_state() -> Dictionary:
		if load <= EPS or c.construction == null or not c.construction.is_site(site):
			return {}
		var at: Vector2i = c.construction.record_of(site).origin
		return {"site": [at.x, at.y], "res": res, "load": load}

	## Back from a save: a carried load goes back into its hands at its site, the
	## last leg (the depot's door to the site) walked again, so the trip finishes.
	## Site gone, or no way to it: the load goes back to the stock.
	func load_state(d: Dictionary) -> void:
		reset()
		if d.is_empty() or c.construction == null or c.walkers == null:
			return
		var at := Vector2i(int(d.get("site", [0, 0])[0]), int(d.get("site", [0, 0])[1]))
		var id: int = c.site_at(at)
		if id == 0:
			c._give_back(str(d.get("res", "")), float(d.get("load", 0.0)))
			return
		site = id
		res = str(d.get("res", ""))
		load = float(d.get("load", 0.0))
		want = int(load)
		_ensure_place(id)
		var depot: int = c.depot_for(id)
		if depot == 0 or not path_from_depot(depot):
			c._give_back(res, load)
			reset()
			return
		state = "to_site"

	func reset() -> void:
		state = "idle"
		site = 0
		res = ""
		want = 0
		load = 0.0
		path = []
		idx = 0
		dust = 0.0


## A load arrived at site `id` (stage 3 puts a dust puff on it).
signal delivered(site_id: int, res: String, amount: float)


func setup(p_walkers: Node2D, p_model: GridModel, p_catalog: BuildingCatalog, p_routers: Node2D) -> void:
	walkers = p_walkers
	model = p_model
	catalog = p_catalog
	routers = p_routers
	for n in ITEMS:
		var f: String = FX_DIR + "carry_%s.png" % n
		_items[n] = load(f) if ResourceLoader.exists(f) else null


# --- The crew as one (what construction.gd and the tests ask) ----------------

## True while a villager is a builder (jobs.gd ensure_builder): with nobody the
## site says "Needs a builder".
func assigned() -> bool:
	return job_count() > 0


## How many villagers the builder job has now.
func job_count() -> int:
	if walkers == null:
		return 0
	var jobs: Jobs = walkers.jobs
	return jobs.count(Jobs.BUILDER) if jobs != null else 0


## True while any member stands at site `id` working (construction.advance asks).
func working_at(id: int) -> bool:
	return workers_at(id) > 0


## How many members stand at site `id` working: the site gains delta for each.
func workers_at(id: int) -> int:
	var n := 0
	for b in crew:
		if b.state == "at_site" and b.site == id:
			n += 1
	return n


## The member that came first to site `id` and works it (null when none).
func first_worker_at(id: int) -> Member:
	for b in crew:
		if b.state == "at_site" and b.site == id:
			return b
	return null


## The first member (the C2 builder): `site`, `state`, `load`, `pos` and
## `carrying()` below read it, so a one-builder town reads as before.
func lead() -> Member:
	return crew[0] if not crew.is_empty() else null


var state: String:
	get:
		return lead().state if lead() != null else "idle"
var site: int:
	get:
		return lead().site if lead() != null else 0
var load: float:
	get:
		return lead().load if lead() != null else 0.0
var res: String:
	get:
		return lead().res if lead() != null else ""
var pos: Vector2:
	get:
		return lead().pos if lead() != null else Vector2.ZERO


## True while the lead builder holds a load on its way to the site.
func carrying() -> bool:
	return lead() != null and lead().carrying()


## How much of `r` the store holds (0 with no economy: a look-only rig).
func stock_of(r: String) -> float:
	return economy.resources.get_amount(r) if economy != null else 0.0


## Members other than `me` serving site `id`.
func members_on(id: int, me: Member = null) -> int:
	var n := 0
	for b in crew:
		if b != me and b.site == id:
			n += 1
	return n


## What site `id` still needs that nobody of the crew but `me` brings or went
## to fetch: {wood: 5} (the cost minus what arrived minus what is on its way).
func uncommitted(id: int, me: Member = null) -> Dictionary:
	var out := {}
	var miss: Dictionary = construction.missing(id)
	for r in miss:
		var left := float(miss[r])
		for b in crew:
			if b != me:
				left -= b.on_the_way(id, str(r))
		if extra_on_the_way.is_valid():
			left -= float(extra_on_the_way.call(id, str(r)))
		if left >= 1.0 - EPS:
			out[r] = int(floorf(left + EPS))
	return out


## True when `me` could set out for a load for site `id` now.
func fetchable(id: int, me: Member = null) -> bool:
	var miss := uncommitted(id, me)
	for r in miss:
		if stock_of(str(r)) >= 1.0:
			return true
	return false


## True for a site `me` can help now: something still to fetch that the stock
## has, or materials there to build with, or everything arrived and the work is
## not done.
func wants(id: int, me: Member = null) -> bool:
	if not construction.is_site(id):
		return false
	if fetchable(id, me):
		return true
	if construction.can_build(id):
		return true
	return construction.missing(id).is_empty()


## True when a site other than `id` is worth serving for `me` now.
func other_wanted(id: int, me: Member = null) -> bool:
	for s in construction.sites:
		if int(s) != id and wants(int(s), me):
			return true
	return false


# --- Every tick ---------------------------------------------------------------

func tick(delta: float) -> void:
	if construction == null or walkers == null or delta <= 0.0:
		return
	sync_crew()
	for b in crew:
		b.tick(delta)


## The crew follows the job's count: a newcomer joins (it steps out of the Keep
## when it first has a site), the last to join leaves first, giving back a load
## it holds (it never arrived).
func sync_crew() -> void:
	var want := job_count()
	while crew.size() > want:
		var b: Member = crew.pop_back()
		if b.load > EPS:
			_give_back(b.res, b.load)
	while crew.size() < want:
		crew.append(Member.new(self, crew.size() % maxi(walkers._frames.size(), 1)))


# --- Places and paths ----------------------------------------------------------

## The depot a trip goes to: the cheapest walkable one (the nearest
## Storehouse), else the Keep (Jamie: the Keep when there is no depot).
func depot_for(id: int) -> int:
	if routers != null:
		var route: Dictionary = routers.route_for(id, routers.depots())
		if not route.is_empty():
			return int(route.depot)
	return keep_id()


func center_of(id: int) -> Vector2:
	var info: Dictionary = model.get_building(id)
	return Vector2(info.origin) + Vector2(info.size) / 2.0


## A walkable door of `id`, nearest to `toward` (then any other door: a front
## tile in a pocket is not the only way out).
func door_of(id: int, toward: Vector2i) -> Vector2i:
	var door: Vector2i = walkers.door_of(id, Vector2(toward))
	if door != GridModel.NO_TILE:
		return door
	var doors: Array[Vector2i] = walkers.doors_of(id, Vector2(toward))
	return doors[0] if not doors.is_empty() else GridModel.NO_TILE


func keep_id() -> int:
	var all := model.get_all_buildings()
	var ids: Array = all.keys()
	ids.sort()
	for id in ids:
		if catalog.get_type(all[id].type).get("keep", false):
			return int(id)
	return 0


## The site at `at` (0 = none): a site gets a new building id on load.
func site_at(at: Vector2i) -> int:
	for id in construction.sites:
		if construction.sites[id].origin == at:
			return int(id)
	return 0


# --- A site finished or fell ---------------------------------------------------

## A site is built: nobody carries for it any more.
func site_finished(id: int) -> void:
	for b in crew:
		if b.site == id:
			b.reset()


## A site was demolished or destroyed: a load in a member's hands goes back to
## the stock (it never arrived), then it picks the next site.
func site_gone(id: int) -> void:
	for b in crew:
		if b.site != id:
			continue
		if b.load > EPS:
			_give_back(b.res, b.load)
		b.reset()


func _give_back(r: String, amount: float) -> void:
	if economy != null and r != "" and amount > 0.0:
		economy.resources.add(r, amount)


# --- Save games (version 16 + ALIVE 2's version 17) -----------------------------

## The lead builder's load: {"site": [x, y], "res": "wood", "load": 10} while it
## carries one ({} when it does not). The stock already paid for that load, so it
## must neither be lost nor doubled. Everything else starts again. (Version 16.)
func save_state() -> Dictionary:
	return lead().save_state() if lead() != null else {}


## Version 17: the loads the other members carry, one entry per member after
## the lead ({} for a member with empty hands), so each comes back to its place.
func save_crew() -> Array:
	var out: Array = []
	for i in range(1, crew.size()):
		out.append(crew[i].save_state())
	while not out.is_empty() and (out.back() as Dictionary).is_empty():
		out.pop_back()
	return out


## Back from a save: the lead's load (`d`, version 16) and the others' (`rest`,
## version 17). A load with no member to carry it (the job has fewer people now)
## goes back to the stock.
func load_state(d: Dictionary, rest: Array = []) -> void:
	sync_crew()
	for b in crew:
		b.reset()
	var all: Array = [d] + rest
	for i in all.size():
		var e = all[i]
		if not (e is Dictionary) or (e as Dictionary).is_empty():
			continue
		if i < crew.size():
			crew[i].load_state(e)
		else:
			_give_back(str(e.get("res", "")), float(e.get("load", 0.0)))


# --- Drawing --------------------------------------------------------------------

func _process(_delta: float) -> void:
	if animate and is_visible_in_tree() and _any_outside():
		queue_redraw()


func _any_outside() -> bool:
	if not assigned():
		return false
	for b in crew:
		if b.state != "idle" and b.pos != Vector2.ZERO:
			return true
	return false


func is_outside() -> bool:
	return lead() != null and lead().pos != Vector2.ZERO and assigned()


func _draw() -> void:
	if not assigned():
		return
	for b in crew:
		if b.pos == Vector2.ZERO:
			continue
		Tex.draw_contact_shadow(self, b.pos.round().x, b.pos.round().y, 5)
		var tex: Texture2D = walkers._frames[b.variant][int(b.walked / 3.0) % 2] if b.variant < walkers._frames.size() else null
		var p: Vector2 = b.pos.round()
		if tex:
			draw_texture(tex, p - Vector2(2, 7))
		else:
			draw_rect(Rect2(p - Vector2(1, 4), Vector2(3, 5)), DuskColours.WHITE)
		if b.carrying():
			var item: Texture2D = _items.get(str(construction.cfg.get("builder_items", {}).get(b.res, "")))
			if item:
				draw_texture(item, p - Vector2(floorf(item.get_width() / 2.0), 7 + item.get_height()))
