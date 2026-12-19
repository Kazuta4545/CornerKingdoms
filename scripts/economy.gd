class_name Economy
extends RefCounted
## Economy rules on top of GridModel: building costs, population (houses give
## capacity, buildings use workers) and timed production. No drawing here.
## Every number comes from data/buildings.json:
##   economy.resources / starting_stockpile / base_population
##   per building: cost, population, workers, produces {id: per second},
##   needs_adjacent (type id that must touch it edge to edge to produce),
##   needs_near {"types": [ids], "tiles": n} (a building of one of those types
##   within n tiles: the gap from this tile to its nearest tile is at most n, any
##   direction, diagonals included; no building type carries the rule today, the
##   data key and the rules stay so a future type can), needs_source
##   (a name for the optional `source_check` hook below).
## Optional (all default to "off" when missing, so older data still works):
##   economy.base_storage       cap for every resource (missing = no cap)
##   per building "storage"     adds to every resource cap (Storehouse)
##   economy.upkeep_per_worker  {food: 0.05}: eaten per worker per second. When
##                              that resource runs out, every building that
##                              doesn't produce it pauses ("hungry").
##   economy.refund_fraction    share of the cost given back on removal (0.5)
##   per building "removable": false   can never be removed (the Keep)
##   per building "unique": true       only one per town (Research)
##   rate_mult {resource: x}           tech bonus on production (Better Farms);
##                                     empty = untouched numbers
## Villager jobs (village mode; jobs.gd): `jobs` is null in plain economy tests
## and every old suite, which keep the fixed "workers" of each building. With a
## Jobs object the people are a pool the player assigns: a building makes
## produces x filled slots / slots, upkeep is eaten by the whole pool, and
## placing a building needs no free population.
## Army hooks (set by main.gd / barracks.gd; 0 in plain economy tests):
##   soldiers   living soldiers: count as population and eat like workers
##   reserved   population held for parties waiting in a Barracks queue
##   territory  Territory (Keep + influence rules), checked before the cost
##   unit_blocker  func(cells) -> "" or a reason (units standing there)

const ResourceManagerScript := preload("res://scripts/resource_manager.gd")

var model: GridModel
var catalog: BuildingCatalog
var resources: ResourceManager
var short_names: Dictionary = {}  ## resource id -> "F"
var base_population := 0
var base_storage := -1.0           ## < 0 = no storage cap
var upkeep_per_worker: Dictionary = {}  ## resource id -> amount per worker per second
var refund_fraction := 0.0
var soldiers := 0
var reserved := 0
var territory: Territory
var unit_blocker: Callable
var rate_mult: Dictionary = {}     ## resource id -> production multiplier (techs)
var boost: Dictionary = {}         ## building id -> production multiplier (the wolf's watered Farms, wolf.gd)
## Granary tech: Storehouse storage x; Bulk Orders tech: building cost x.
var storage_mult := 1.0
var cost_mult := 1.0
## func(type) -> "" or why the building is locked by a tech (research.gd).
var tech_lock: Callable
## Village mode: func(type) -> "" or why the building needs more impressiveness.
var impress_lock: Callable
## Optional hook for "a building needs a source" (trees for a Woodcutter, later):
## func(info) -> bool, `info` = the building's model info ({type, origin, size}).
## Asked only for buildings whose type has a "needs_source" key; unset (every
## game today) = always true.
var source_check: Callable = Callable()
## Optional hook for that source's own wording: func(type) -> String, e.g.
## "a tree within 3 tiles" (trees.gd need_text). need_text() appends it after
## the needs_near / needs_adjacent text whenever the type has a needs_source.
var source_need_text: Callable = Callable()
## Optional hook: func() -> int that moves whenever source_check's answers may
## change (trees.gd: its `revision`, bumped when tree tiles come or go). Set, it
## lets is_active() keep its cache with a source check too (tree performance:
## without it every building's rules were worked out again every frame).
## Unset with a source check = no cache, as before.
var source_revision: Callable = Callable()
## Optional hook: func(cell) -> "" or why this building may not be demolished.
## Unset (plain economy tests, older games, and today every game: nothing sets
## it since 2026-12-19) = only the rules below apply.
var remove_guard: Callable = Callable()
## Optional hook: func(cell) -> bool, true while the building on `cell` is a
## piece a living neutral camp built (camps.gd wall_at, wired by camps.setup()).
## Demolish takes such a piece down too (Jamie, 2026-12-19) but pays nothing
## back for it: it is not the player's, and the camp builds it again.
var camp_wall: Callable = Callable()
## Optional hook: func(cell), called after a living camp's piece on `cell` was
## demolished so the camp drops it from its `built` list at once (camps.gd
## forget_piece, wired by camps.setup()).
var camp_forget: Callable = Callable()
## Optional tree-layer hooks (village mode; trees.gd sets both when town.gd
## hands it the economy). `tree_at` is func(cell) -> Dictionary, the tree
## standing on that tile ({} = none); `tree_remove` is func(tile) -> bool,
## removing it at once (its tile open ground again). Set, Demolish clears a tree
## or a sapling on its own tile: no refund, no Impress change.
var tree_at: Callable = Callable()
var tree_remove: Callable = Callable()
## Optional: construction.gd. Set (the real game, and suites that force it on)
## a placement pays as before but puts down a BUILDING SITE instead of the
## building; the site becomes the building when its time is up, and demolishing
## a site gives back everything paid for it. null = every placement is at once
## (every older suite and sim).
var construction = null

## Real carrying (village mode, data/carry.json; carriers.gd sets `hauler` when
## it gets its economy). null = the old flat rule: production goes straight to
## the stock. With a hauler a producer (a type with "carries") fills its own
## BUFFER instead (cap buffer_loads x load); a carrier takes one load out, walks
## it to a depot and only then does the stock gain it.
const CARRY_PATH := "res://data/carry.json"
var buffers: Dictionary = {}      ## building id -> amount waiting in its buffer
var carry_cfg: Dictionary = {}    ## data/carry.json (tests may replace it)
var hauler: Node = null:
	set(v):
		hauler = v
		if v != null and carry_cfg.is_empty():
			var d = JSON.parse_string(FileAccess.get_file_as_string(CARRY_PATH))
			carry_cfg = d if d is Dictionary else {}


## Village mode: the villager pool (jobs.gd). null = old fixed workers.
var jobs: Jobs = null:
	set(v):
		jobs = v
		if jobs:
			jobs.active_fn = is_active
			jobs.source_rev_fn = _source_rev


## source_revision() or 0 when the hook is unset (jobs.gd asks it to notice a
## Woodcutter's tree source changing without any building changing).
func _source_rev() -> int:
	return int(source_revision.call()) if source_revision.is_valid() else 0


func _init(p_model: GridModel, p_catalog: BuildingCatalog) -> void:
	model = p_model
	catalog = p_catalog
	var eco: Dictionary = catalog.raw.get("economy", {}) if catalog.raw is Dictionary else {}
	var ids: Array = []
	for r in eco.get("resources", []):
		ids.append(str(r.id))
		short_names[str(r.id)] = str(r.get("short", str(r.id).left(1).to_upper()))
	resources = ResourceManagerScript.new(ids, eco.get("starting_stockpile", {}))
	base_population = int(eco.get("base_population", 0))
	base_storage = float(eco.get("base_storage", -1))
	upkeep_per_worker = eco.get("upkeep_per_worker", {})
	refund_fraction = clampf(float(eco.get("refund_fraction", 0.0)), 0.0, 1.0)
	# Method callables (not lambdas): a lambda would keep this RefCounted alive
	# through the model's signal and leak it.
	model.building_placed.connect(_on_building_placed)
	model.building_removed.connect(_on_building_removed)
	update_caps()


func _on_building_placed(_id: int) -> void:
	update_caps()


func _on_building_removed(_id: int, _info: Dictionary) -> void:
	buffers.erase(_id)   # whatever waited in its buffer goes with it
	update_caps()


# --- Population -------------------------------------------------------------

func population_capacity() -> int:
	var cap := base_population
	for info in model.buildings_view().values():
		cap += int(catalog.get_type(info.type).get("population", 0))
	return cap


func workers_used() -> int:
	if jobs:
		return jobs.employed()
	var used := 0
	for info in model.buildings_view().values():
		used += int(catalog.get_type(info.type).get("workers", 0))
	return used


## Workers + soldiers + places held for parties in training.
func pop_used() -> int:
	if jobs:
		return jobs.pool + soldiers + reserved
	return workers_used() + soldiers + reserved


## Mouths to feed: workers and soldiers.
func eaters() -> int:
	if jobs:
		return jobs.pool + soldiers   # idle villagers eat too
	return workers_used() + soldiers


# --- Storage ----------------------------------------------------------------

## Cap shared by every resource: base_storage + each building's "storage".
## Returns INF when the data has no base_storage.
func storage_capacity() -> float:
	if base_storage < 0.0:
		return INF
	var cap := base_storage
	for info in model.buildings_view().values():
		cap += float(catalog.get_type(info.type).get("storage", 0)) * storage_mult
	return cap


func update_caps() -> void:
	var cap: float = storage_capacity()
	for id in resources.ids:
		if is_inf(cap):
			resources.caps.erase(id)
		else:
			resources.caps[id] = cap


# --- Placing and removing ---------------------------------------------------

## "" when `type` can be placed at `origin` right now, else a short reason.
func check_place(type: Dictionary, origin: Vector2i) -> String:
	if not model.can_place(origin, type.size):
		return "Tiles blocked"
	if tech_lock.is_valid():
		var locked: String = tech_lock.call(type)
		if locked != "":
			return locked
	if impress_lock.is_valid():
		var wow: String = impress_lock.call(type)
		if wow != "":
			return wow
	if type.get("unique", false) and (model.count_by_type(type.id) > 0
			or (construction != null and construction.count_target(str(type.id)) > 0)):
		return "Only one %s" % type.name   # a site going up counts too
	if territory:
		var why := territory.check(type, origin)
		if why != "":
			return why
	if unit_blocker.is_valid():
		var why: String = unit_blocker.call(model.footprint(origin, type.size))
		if why != "":
			return why
	# Kept, not removed: this old (non-village) rule only runs in tests and sims
	# with Village.forced = 0 — in the real game Village.on() is true (the main
	# loop has no script), so a building never asks for House population there.
	# The "old rules" suites (test_jobs, test_economy) still assert it, and it
	# costs one integer compare when it does run.
	var w := int(type.get("workers", 0))
	if w > 0 and jobs == null and pop_used() + w > population_capacity():
		return "Need a House (pop %d/%d)" % [pop_used(), population_capacity()]
	var cost := cost_of(type)
	if not resources.can_afford(cost):
		return "Need " + amounts_text(resources.missing(cost))
	return ""


## What building `type` costs now (Bulk Orders: x cost_mult, rounded up, at
## least 1 of each resource it costs). Exactly type.cost with no discount.
func cost_of(type: Dictionary) -> Dictionary:
	if cost_mult == 1.0:
		return type.get("cost", {})
	var out := {}
	for r in type.get("cost", {}):
		out[r] = maxi(1, ceili(float(type.cost[r]) * cost_mult - 0.0001))
	return out


## Cost parts as the UI shows them: [{id, text, ok}] in the same order as
## amounts_text(cost). `ok` = the stock can pay that part now (read-only; the
## three cost surfaces colour the parts that are not).
func cost_parts(cost: Dictionary) -> Array:
	var out: Array = []
	for id in resources.ids:
		if cost.has(id):
			out.append({"id": id, "text": "%d%s" % [int(cost[id]), short_names[id]],
				"ok": resources.get_amount(id) >= float(cost[id])})
	return out


## cost_parts for building type `type` at today's price (cost_of).
func type_cost_parts(type: Dictionary) -> Array:
	return cost_parts(cost_of(type))


## Pays and places, or changes nothing. Returns "" on success, else the reason.
## With construction on, the cost only has to BE in stock (check_place) and a
## site of the target's size goes down instead of the building: stage C2 takes
## nothing yet, the builder takes each load out of the stock as it leaves the
## depot (construction.gd).
func try_place(type: Dictionary, origin: Vector2i) -> String:
	var reason := check_place(type, origin)
	if reason != "":
		return reason
	var cost := cost_of(type)
	if construction != null and construction.builds(type):
		if construction.start(type, origin, cost) == GridModel.NO_BUILDING:
			return "Tiles blocked"   # the tiles went under us between the two checks
	else:
		resources.spend(cost)
		model.place(type.id, origin, type.size)
	if jobs != null:
		jobs.ensure_builder()   # stage C2: a new site takes its builder at once
	return ""


## True when a tree (any stage) of the trees layer stands on `cell`.
func has_tree(cell: Vector2i) -> bool:
	if not tree_at.is_valid():
		return false
	var t = tree_at.call(cell)
	return t is Dictionary and not t.is_empty()


## A House can't be removed while its people work. A tree on its own tile is
## the tree layer's to give up (Demolish clears it, no refund). A living neutral
## camp's piece may be demolished too (try_remove pays nothing back for it).
func check_remove(cell: Vector2i) -> String:
	var id := model.building_at(cell)
	if id == GridModel.NO_BUILDING:
		if has_tree(cell):
			return ""
		return "Nothing here"
	if remove_guard.is_valid():
		var guarded := str(remove_guard.call(cell))
		if guarded != "":
			return guarded
	var type := catalog.get_type(model.get_building(id).type)
	if not type.get("removable", true):
		return "Can't demolish the %s" % type.get("name", "building")
	var pop := int(type.get("population", 0))
	if pop > 0 and jobs == null and population_capacity() - pop < pop_used():
		return "House in use: remove workers first"
	return ""


## Removes the building under `cell` and refunds refund_fraction of its cost
## (rounded down, up to the storage cap). A building SITE gives back everything
## that was delivered to it (stage C2: nothing was paid at placement; the load
## the builder holds for it is returned by builders.gd). A tree or sapling on
## open ground is removed by the trees layer instead: no refund, no Impress
## change. A living neutral camp's piece is removed with no refund, and the
## camp forgets it (camp_forget). "" on success, else the reason.
func try_remove(cell: Vector2i) -> String:
	var reason := check_remove(cell)
	if reason != "":
		return reason
	var id := model.building_at(cell)
	if id == GridModel.NO_BUILDING:
		tree_remove.call(cell)   # a tree (check_remove said so): gone, nothing paid back
		return ""
	var type := catalog.get_type(model.get_building(id).type)
	if camp_wall.is_valid() and bool(camp_wall.call(cell)):
		model.remove_at(cell)   # a living camp's piece: gone, nothing paid back
		if camp_forget.is_valid():
			camp_forget.call(cell)
		return ""
	var refund := {}
	if construction != null:
		var rec: Dictionary = construction.record_of(id)
		if not rec.is_empty():
			refund = rec.delivered.duplicate()   # read before the removal forgets it
	model.remove_at(cell)   # caps drop first (Storehouse), then the refund lands
	if refund.is_empty():
		refund = refund_for(type)
	for res in refund:
		resources.add(res, refund[res])
	return ""


## {wood: 7} = what removing a building of `type` gives back.
func refund_for(type: Dictionary) -> Dictionary:
	var out := {}
	var cost := cost_of(type)
	for id in cost:
		var amount := floori(float(cost[id]) * refund_fraction)
		if amount > 0:
			out[id] = amount
	return out


# --- Production -------------------------------------------------------------

## Building id -> is_active() (growing map chat, step 6: production_rates()
## asks every frame for every building, and a needs_near rule walks every
## building, so a big city paid that squared each frame). Without a source
## check it only depends on which buildings stand where, so it is thrown away
## whenever model.buildings_revision moves.
var _active := {}
var _active_rev := -1
var _active_src := -1


## False when the building's needs_adjacent / needs_near rule or the optional
## source check is not met (it produces nothing).
func is_active(id: int) -> bool:
	var src := -1
	if source_check.is_valid():   # a source check may look at more than the buildings
		if not source_revision.is_valid():
			return _compute_active(id)
		src = int(source_revision.call())
	if _active_rev != model.buildings_revision or _active_src != src:
		_active.clear()
		_active_rev = model.buildings_revision
		_active_src = src
	if not _active.has(id):
		_active[id] = _compute_active(id)
	return _active[id]


func _compute_active(id: int) -> bool:
	var info: Dictionary = model.buildings_view().get(id, {})
	if info.is_empty():
		return false
	var type := catalog.get_type(info.type)
	var need := str(type.get("needs_adjacent", ""))
	if need != "" and not _touches_type(info, need):
		return false
	var near = type.get("needs_near", null)
	if near is Dictionary and not _near_type(info, near):
		return false
	if source_check.is_valid() and str(type.get("needs_source", "")) != "" and not source_check.call(info):
		return false
	return true


## "a Storehouse next to it" / "a tree within 3 tiles" / "" (the rules a building
## waits on; the source half comes from the source_need_text hook, so a
## Woodcutter with no tree says so).
func need_text(type: Dictionary) -> String:
	var parts: Array = []
	if type.has("needs_adjacent"):
		parts.append("a %s next to it" % catalog.get_type(str(type.needs_adjacent)).get("name", type.needs_adjacent))
	var near = type.get("needs_near", null)
	if near is Dictionary:
		parts.append("a %s within %d tiles" % [_near_name(near), int(near.get("tiles", 0))])
	if str(type.get("needs_source", "")) != "" and source_need_text.is_valid():
		var src := str(source_need_text.call(type))
		if src != "":
			parts.append(src)
	return " and ".join(parts)


func _near_name(near: Dictionary) -> String:
	var ids: Array = near.get("types", [])
	return str(catalog.get_type(str(ids[0])).get("name", ids[0])) if ids.size() > 0 else "building"


## True while an upkeep resource (Food) is at 0: only its producers work.
func is_hungry() -> bool:
	if eaters() == 0:
		return false
	for r in upkeep_per_worker:
		if float(upkeep_per_worker[r]) > 0.0 and resources.get_amount(r) <= 0.0:
			return true
	return false


## Producing right now (ALIVE stage 5: its loop runs): working, someone in
## it (village jobs), and with carriers its buffer not full.
func is_busy(id: int) -> bool:
	if not is_working(id) or _factor(id) <= 0.0:
		return false
	return hauler == null or not buffer_full(id)


## Active and not paused by hunger.
func is_working(id: int) -> bool:
	if not is_active(id):
		return false
	if not is_hungry():
		return true
	var produces: Dictionary = catalog.get_type(model.get_building(id).type).get("produces", {})
	for r in upkeep_per_worker:
		if produces.has(r):
			return true   # Farms keep working so the town can recover
	return false


## Resource id -> amount eaten per second by all workers.
func upkeep_rates() -> Dictionary:
	var out := {}
	var w := eaters()
	for r in upkeep_per_worker:
		out[r] = float(upkeep_per_worker[r]) * w
	return out


## Production minus upkeep, per second (what the stockpile really does, ignoring caps).
func net_rates() -> Dictionary:
	var rates := production_rates()
	var upkeep := upkeep_rates()
	for r in upkeep:
		if rates.has(r):
			rates[r] -= upkeep[r]
	return rates


## Seconds of Food left at the current net rate (production minus eating):
## INFINITY while the net rate is >= 0 (it is not running out). Read-only: the
## stock bar's amber warning asks this.
func food_seconds_left() -> float:
	if not resources.ids.has("food"):
		return INF
	var net := float(net_rates().get("food", 0.0))
	if net >= 0.0:
		return INF
	return resources.get_amount("food") / -net


## Resource id -> total amount per second from all working buildings. With a
## hauler a carrying producer whose buffer is full is paused (it makes nothing);
## `direct_only` leaves the carrying producers out altogether (their goods
## reach the stock only by carrier, see tick).
func production_rates(direct_only := false) -> Dictionary:
	var rates := {}
	for id in resources.ids:
		rates[id] = 0.0
	var haul := hauling()
	var all := model.buildings_view()
	for id in all:
		if not is_working(id):
			continue
		var type := catalog.get_type(all[id].type)
		var produces: Dictionary = type.get("produces", {})
		if haul and str(type.get("carries", "")) != "" and (direct_only or buffer_full(id)):
			continue
		var f := float(boost.get(id, 1.0))
		if jobs:
			f *= jobs.fraction(id) * jobs.mood_mult(id)   # filled slots, mood
			if f <= 0.0:
				continue
		for r in produces:
			if rates.has(r):
				rates[r] += float(produces[r]) * f
	for r in rate_mult:
		if rates.has(r):
			rates[r] *= float(rate_mult[r])
	return rates


## Village mode: resource id -> amount per second made by job `job` right now
## (filled slots, mood, hunger pause, tech multipliers). For the People panel.
func job_rates(job: String) -> Dictionary:
	var out := {}
	if jobs == null:
		return out
	var all := model.buildings_view()
	for id in all:
		var type := catalog.get_type(all[id].type)
		if jobs.job_of(type) != job or not is_working(id):
			continue
		var f := jobs.fraction(id) * jobs.mood_mult(id) * float(boost.get(id, 1.0))
		var produces: Dictionary = type.get("produces", {})
		for r in produces:
			out[r] = float(out.get(r, 0.0)) + float(produces[r]) * f * float(rate_mult.get(r, 1.0))
	return out


## Call every frame with the frame time.
func tick(delta: float) -> void:
	var haul := hauling()
	var rates := production_rates(haul)
	var upkeep := upkeep_rates()
	for id in rates:
		var net: float = rates[id] - float(upkeep.get(id, 0.0))
		resources.add(id, net * delta)   # never below 0, gains stop at the cap
	if haul:
		_fill_buffers(delta)
	if jobs:
		jobs.tick(self, delta)


# --- Real carrying ----------------------------------------------------------

func hauling() -> bool:
	return hauler != null and is_instance_valid(hauler)


## The one resource a carrying producer makes (the first key of "produces").
static func carry_res(type: Dictionary) -> String:
	var produces: Dictionary = type.get("produces", {})
	return str(produces.keys()[0]) if not produces.is_empty() else ""


## Amount one carrier takes in one trip (data/carry.json, "types" may override).
func load_of(type: Dictionary) -> float:
	var own: Dictionary = carry_cfg.get("types", {}).get(str(type.get("id", "")), {})
	return maxf(float(own.get("load", carry_cfg.get("load", 5))), 0.01)


func buffer_cap(type: Dictionary) -> float:
	var own: Dictionary = carry_cfg.get("types", {}).get(str(type.get("id", "")), {})
	return load_of(type) * maxf(float(own.get("buffer_loads", carry_cfg.get("buffer_loads", 2))), 1.0)


func buffer_of(id: int) -> float:
	return float(buffers.get(id, 0.0))


func buffer_full(id: int) -> bool:
	var info: Dictionary = model.buildings_view().get(id, {})
	return not info.is_empty() and buffer_of(id) >= buffer_cap(catalog.get_type(info.type)) - 0.0001


## Filled slots x mood of a building (1 without a villager pool).
func _factor(id: int) -> float:
	return jobs.fraction(id) * jobs.mood_mult(id) if jobs else 1.0


func _fill_buffers(delta: float) -> void:
	var all := model.buildings_view()
	for id in all:
		var type := catalog.get_type(all[id].type)
		if str(type.get("carries", "")) == "" or not is_working(id):
			continue
		var f := _factor(id) * float(boost.get(id, 1.0))
		var r := carry_res(type)
		if f <= 0.0 or r == "":
			continue
		var rate: float = float(type.produces[r]) * f * float(rate_mult.get(r, 1.0))
		buffers[id] = minf(buffer_of(id) + rate * delta, buffer_cap(type))


## A carrier at producer `id` takes one load: returns it, or 0 if the buffer
## holds less than a load.
func take_load(id: int) -> float:
	var info: Dictionary = model.buildings_view().get(id, {})
	if info.is_empty():
		return 0.0
	var l := load_of(catalog.get_type(info.type))
	if buffer_of(id) < l - 0.0001:
		return 0.0
	buffers[id] = maxf(buffer_of(id) - l, 0.0)
	return l


## A carrier that gave up its trip puts what it carried back.
func give_back(id: int, amount: float) -> void:
	if amount > 0.0 and model.buildings_view().has(id):
		buffers[id] = buffer_of(id) + amount


## "" or why a working carrying producer waits: its buffer is full and a
## carrier is busy ("Waiting for a carrier"), or no walkable way leads to a
## Storehouse ("No path to a Storehouse").
func carry_note(id: int) -> String:
	var info: Dictionary = model.buildings_view().get(id, {})
	if not hauling() or info.is_empty() or str(catalog.get_type(info.type).get("carries", "")) == "":
		return ""
	if not is_working(id) or _factor(id) <= 0.0:
		return ""
	if not hauler.has_route(id):
		return "No path to a Storehouse"
	return "Waiting for a carrier" if buffer_full(id) else ""


## What clicking a placed building says: the carry problem if it has one, else
## its summary. A building site says "<Target name>: building 60%".
func building_status(id: int) -> String:
	var type := catalog.get_type(model.get_building(id).type)
	if construction != null:
		var site: String = construction.status_text(id)
		if site != "":
			return site
	var note := carry_note(id)
	return "%s: %s" % [type.name, note] if note != "" else type_summary(type)


func _touches_type(info: Dictionary, type_id: String) -> bool:
	for cell in model.footprint(info.origin, info.size):
		for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var other := model.building_at(cell + dir)
			if other != GridModel.NO_BUILDING and model.building_at(cell) != other \
					and model.get_building(other).type == type_id:
				return true
	return false


## True when a building of one of `near.types` is within `near.tiles` tiles of
## `info`: the gap (tiles, Chebyshev) between the two footprints is at most that.
func _near_type(info: Dictionary, near: Dictionary) -> bool:
	var types: Array = near.get("types", [])
	var reach := int(near.get("tiles", 0))
	var a := Rect2i(info.origin, info.size)
	for other in model.buildings_view().values():
		if not types.has(other.type):
			continue
		var gap := maxi(maxi(other.origin.x - (a.position.x + a.size.x - 1), a.position.x - (other.origin.x + other.size.x - 1)),
				maxi(other.origin.y - (a.position.y + a.size.y - 1), a.position.y - (other.origin.y + other.size.y - 1)))
		if maxi(gap, 0) <= reach:
			return true
	return false


# --- Text -------------------------------------------------------------------

## "F20 W50 S0 G0  Pop 0/0"
func stock_text() -> String:
	var parts: PackedStringArray = []
	for id in resources.ids:
		parts.append("%s%d" % [short_names[id], floori(resources.get_amount(id))])
	return " ".join(parts) + "  Pop %d/%d" % [pop_used(), population_capacity()]


## {wood: 10, food: 5} -> "10W 5F"
func amounts_text(amounts: Dictionary) -> String:
	var parts: PackedStringArray = []
	for id in resources.ids:
		if amounts.has(id):
			parts.append("%d%s" % [int(amounts[id]), short_names[id]])
	return " ".join(parts) if parts.size() > 0 else "free"


## Status-line summary for the toolbar: "Farm 10W  +0.5F/s  1 worker"
func type_summary(type: Dictionary) -> String:
	var s := "%s %s" % [type.name, amounts_text(cost_of(type))]
	var produces: Dictionary = type.get("produces", {})
	for r in produces:
		s += "  +%s%s/s" % [str(produces[r]), short_names.get(r, r)]
	if type.has("needs_adjacent"):
		s += " (by %s)" % catalog.get_type(type.needs_adjacent).get("name", type.needs_adjacent)
	elif type.get("needs_near") is Dictionary:
		s += " (near %s)" % _near_name(type.needs_near)
	if int(type.get("workers", 0)) > 0:
		if jobs and jobs.job_of(type) != "":
			s += "  %d %s" % [int(type.workers), jobs.job_name(jobs.job_of(type)).to_lower()]
		else:
			s += "  %dwk" % int(type.workers)
	if int(type.get("population", 0)) > 0:
		s += "  +%d pop" % int(type.population)
	if int(type.get("storage", 0)) > 0:
		s += "  +%d store" % int(type.storage)
	var imp := float(type.get("impress", 0.0))
	if imp > 0.0:
		s += "  Imp +%s" % num_text(imp)
	return s


## "25", "1.5", "0.05": an impressiveness value without trailing zeros.
static func num_text(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return str(roundi(v))
	return ("%.2f" % v).trim_suffix("0").trim_suffix(".")


## Lines for the toolbar's hover info box (full details, one fact per line).
func type_details(type: Dictionary) -> PackedStringArray:
	var lines: PackedStringArray = []
	lines.append("%s  %dx%d" % [type.name, type.size.x, type.size.y])
	lines.append("Cost: " + amounts_text(cost_of(type)))
	var produces: Dictionary = type.get("produces", {})
	for r in produces:
		lines.append("Makes %s%s/s" % [str(produces[r]), short_names.get(r, r)])
	if type.has("needs_adjacent"):
		lines.append("Must touch a %s" % catalog.get_type(type.needs_adjacent).get("name", type.needs_adjacent))
	elif type.get("needs_near") is Dictionary:
		lines.append("Must be within %d tiles of a %s" % [int(type.needs_near.get("tiles", 0)), _near_name(type.needs_near)])
	if str(type.get("needs_source", "")) != "" and source_need_text.is_valid():
		var src := str(source_need_text.call(type))
		if src != "":
			lines.append("Must have %s" % src)   # the last rule a building waits on (a tree for a Woodcutter)
	var w := int(type.get("workers", 0))
	if w > 0 and jobs and jobs.job_of(type) != "":
		lines.append("Jobs: %d %s slot%s" % [w, jobs.job_name(jobs.job_of(type)).to_lower(), "" if w == 1 else "s"])
	elif w > 0:
		var eat := ""
		for r in upkeep_per_worker:
			eat += " eats %s%s/s" % [str(float(upkeep_per_worker[r]) * w), short_names.get(r, r)]
		lines.append("Workers: %d%s" % [w, eat])
	if int(type.get("population", 0)) > 0:
		lines.append("Houses %d people" % int(type.population))
	if int(type.get("storage", 0)) > 0:
		lines.append("Storage +%d each" % int(type.storage))
	if type.has("info"):
		lines.append(str(type.info))
	var imp := float(type.get("impress", 0.0))
	if imp > 0.0:
		lines.append("+%s Impressiveness" % num_text(imp))
	var infl := territory.radius_of(type) if territory else float(type.get("influence", 0))
	if infl > 0.0:
		lines.append("Influence: %d tiles" % int(infl))
	if not type.get("removable", true):
		lines.append("Can't be demolished")
	elif refund_fraction > 0.0:
		var back := refund_for(type)
		lines.append(("Remove: refund " + amounts_text(back)) if back.size() > 0 else "Remove: no refund")
	return lines
