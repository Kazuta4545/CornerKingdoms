extends RefCounted
## Construction (stage C1): a building the player places first stands as a
## BUILDING SITE and becomes the building when its build time has passed.
## One per city (town.gd). Numbers in data/construction.json:
##   base_seconds, per_resource: seconds = base + per x the sum of the cost
##   instant: the type ids that place at once (and any type with no cost)
##   site_hp_fraction, site_hp_min: a site's max HP
##   wall_batch: stage C3 (walls in one go); nothing reads it yet
## A site is a building of type "site" (data/buildings.json, a non-menu group
## like "camps") covering the target's footprint. It counts as NOTHING: every
## rule in the game reads the TYPE of a building, and "site" carries no
## population, storage, workers, produces, influence or impress, so the caps,
## production, needs_near / needs_adjacent, quests, achievements, techs and the
## influence ring keep seeing only finished buildings (each pinned in
## tests/test_construction.gd).
## Site HP is not the type's (the site type has none): the target's hp x
## site_hp_fraction, at least site_hp_min, handed to building_hp as max_hp_for.
## Raiders pick a target by "has HP", so a site is fair game; a destroyed site
## is gone with what was paid (no refund), a demolished one gives it all back.
##
## Stage C2 adds "materials still missing" and "needs a builder": both go into
## advance(), the one place that decides how far a site gets each tick.
##
## The switch: ON in the real game, OFF when a script runs as the main loop
## (`godot -s res://tests/...`), like Village / Trees / PhoneDeck. A suite sets
## `Construction.forced = 1` before making a Main; every other suite and sim
## places buildings at once, exactly as before.

const DEFAULT_PATH := "res://data/construction.json"
## The building type a site is (data/buildings.json "construction" group).
const SITE_TYPE := "site"

## -1 = automatic (see above), 0 = off, 1 = on.
static var forced := -1


static func on() -> bool:
	if forced >= 0:
		return forced == 1
	var loop := Engine.get_main_loop()
	return loop == null or loop.get_script() == null


var model: GridModel
var catalog: BuildingCatalog
var cfg: Dictionary = {}
## site building id -> {"target": String, "origin": Vector2i, "size": Vector2i,
##   "done": float (game seconds), "need": float, "paid": Dictionary}
var sites: Dictionary = {}


func setup(p_model: GridModel, p_catalog: BuildingCatalog) -> void:
	model = p_model
	catalog = p_catalog
	var d = JSON.parse_string(FileAccess.get_file_as_string(DEFAULT_PATH))
	cfg = d if d is Dictionary else {}
	# A method callable, not a lambda: the model must not hold this object
	# alive (the same rule economy.gd follows).
	model.building_removed.connect(_on_removed)


# --- Numbers ----------------------------------------------------------------

## Seconds every site takes, whatever it costs.
func base_seconds() -> float:
	return float(cfg.get("base_seconds", 4.0))


## Seconds per point of cost (a house costs 15: 4 + 7.5 = 11.5 s).
func per_resource() -> float:
	return float(cfg.get("per_resource", 0.5))


## {wood: 15, stone: 20} -> 35.
static func amount_sum(cost: Dictionary) -> int:
	var n := 0
	for r in cost:
		n += int(cost[r])
	return n


## Types that go up at once (data "instant": Keep, Road, Pond, the walls and
## the Gate). A type with no cost never becomes a site either.
func is_instant(type: Dictionary) -> bool:
	var cost = type.get("cost", {})
	if not cost is Dictionary or cost.is_empty():
		return true
	return (cfg.get("instant", []) as Array).has(str(type.get("id", "")))


## Build time of a type in game seconds (0 when it is placed at once).
func seconds_for(type: Dictionary) -> float:
	if is_instant(type):
		return 0.0
	return base_seconds() + per_resource() * float(amount_sum(type.get("cost", {})))


## True while a placement of `type` has to become a site first.
func builds(type: Dictionary) -> bool:
	return on() and not type.is_empty() and not is_instant(type)


## Stage C2: how many villagers the builder job takes while a site waits
## (data "builders": one for now).
func builder_count() -> int:
	return maxi(int(cfg.get("builders", 1)), 0)


## Stage C2: how much one trip carries at most (data "builder_load": 10).
func builder_load() -> int:
	return maxi(int(cfg.get("builder_load", 10)), 1)


## Stage C2: the builder job's slots right now: `builders` while any site
## waits, else 0 (jobs.gd asks this for the job it does not get from a
## building; with no site the builder goes back to idle).
func builder_slots() -> int:
	return builder_count() if not sites.is_empty() else 0


## A site's max HP for a target of `target_id`: the target's hp x
## site_hp_fraction, at least site_hp_min (House 40 -> 10, Market 50 -> 13).
func site_max_hp(target_id: String) -> int:
	var hp := int(catalog.get_type(target_id).get("hp", 0))
	return maxi(int(cfg.get("site_hp_min", 10)),
		roundi(float(hp) * float(cfg.get("site_hp_fraction", 0.25))))


## building_hp.max_hook: the max HP of building `id` when it is a site, else 0
## ("no override": the type's own hp).
func max_hp_for(id: int) -> int:
	var rec = sites.get(id, null)
	if not rec is Dictionary:
		return 0
	return site_max_hp(str(rec.target))


# --- Placing ----------------------------------------------------------------

## Puts the site down over the target's footprint and starts its clock (the
## caller has already paid: economy.try_place). Returns the site's building id,
## GridModel.NO_BUILDING when the tiles were taken. `paid` is what was spent:
## demolishing the site gives all of it back.
func start(type: Dictionary, origin: Vector2i, paid: Dictionary) -> int:
	if type.is_empty():
		return GridModel.NO_BUILDING
	var id := model.next_id()
	# Registered before the placement: model.place fires building_placed, and
	# building_hp asks max_hp_for(id) from its handler.
	sites[id] = {"target": str(type.id), "origin": origin, "size": type.size,
		"done": 0.0, "need": seconds_for(type), "paid": paid.duplicate()}
	if model.place(SITE_TYPE, origin, type.size) == GridModel.NO_BUILDING:
		sites.erase(id)
		return GridModel.NO_BUILDING
	return id


func is_site(id: int) -> bool:
	return sites.has(id)


## True for the site's own type id ("site").
func is_site_type(type_id: String) -> bool:
	return type_id == SITE_TYPE


func record_of(id: int) -> Dictionary:
	return sites.get(id, {})


func count() -> int:
	return sites.size()


## Sites going up that will become `target_id` (a unique type counts them).
func count_target(target_id: String) -> int:
	var n := 0
	for id in sites:
		if str(sites[id].target) == target_id:
			n += 1
	return n


## The type a site is going to become ({} when `id` is not a site).
func target_type(id: int) -> Dictionary:
	var rec: Dictionary = sites.get(id, {})
	return catalog.get_type(str(rec.target)) if not rec.is_empty() else {}


func target_name(id: int) -> String:
	var t := target_type(id)
	return str(t.get("name", ""))


## 0..1 of the way there.
func fraction(id: int) -> float:
	var rec: Dictionary = sites.get(id, {})
	if rec.is_empty() or float(rec.need) <= 0.0:
		return 0.0
	return clampf(float(rec.done) / float(rec.need), 0.0, 1.0)


## 0..100, rounded down (what the info line says).
func percent(id: int) -> int:
	return floori(fraction(id) * 100.0)


## "<Target name>: building 60%" ("" for anything that is not a site).
func status_text(id: int) -> String:
	if not sites.has(id):
		return ""
	return "%s: building %d%%" % [target_name(id), percent(id)]


# --- Every tick -------------------------------------------------------------

## Each game tick: every site gains `delta` game seconds (already scaled by
## Engine.time_scale; a paused tree does not call this). Returns the sites that
## finished as [{id, target, origin, size}]: the target now stands there as a
## normal building of the model.
func tick(delta: float) -> Array:
	var out: Array = []
	if sites.is_empty() or delta <= 0.0:
		return out
	for id in sites.keys():   # a copy: advance() may finish (erase) one
		if not sites.has(id):
			continue
		var done := advance(id, delta)
		if not done.is_empty():
			out.append(done)
	return out


## The ONE place that decides how far site `id` gets this tick. Stage C1: it
## always gains the whole delta. C2 makes it stand still while materials are
## missing or no builder is free (and takes what the carriers delivered),
## leaving this call as the only place a site can advance. Returns {} while the
## site goes on, else what _finish() built.
func advance(id: int, delta: float) -> Dictionary:
	if not sites.has(id):
		return {}
	var rec: Dictionary = sites[id]
	rec.done = minf(float(rec.done) + delta, float(rec.need))
	if float(rec.done) < float(rec.need) - 0.0001:
		return {}
	return _finish(id)


## The site becomes its building: it leaves the grid (its own building_removed
## fires, like any other building's) and the target is placed at the same
## origin with every normal placement signal, so caps, jobs, walkers,
## influence, impress and the drawing all follow as if it had always been there.
func _finish(id: int) -> Dictionary:
	var rec: Dictionary = sites[id]
	sites.erase(id)   # first: nothing may see a site whose tiles are about to go
	var at: Vector2i = rec.origin
	var size: Vector2i = rec.size
	model.remove_at(at)
	var new_id := model.place(str(rec.target), at, size)
	if new_id == GridModel.NO_BUILDING:
		push_warning("construction: %s could not go up at %s (its tiles were taken)" % [rec.target, at])
		return {}
	return {"id": new_id, "target": str(rec.target), "origin": at, "size": size}


func _on_removed(id: int, _info: Dictionary) -> void:
	sites.erase(id)


# --- Saves ------------------------------------------------------------------

## Save version 15: [{"target", "origin", "size", "done", "need", "paid"}].
## Sites are not in the saved buildings list (town.save_state leaves them out),
## so a load gives them new building ids: nothing outside this file refers to a
## site's id, and a mid-build save keeps its progress.
## `hp_state`: building_hp.gd's state, so a hurt site keeps its HP across a load.
func save_state(hp_state: Dictionary = {}) -> Array:
	var out: Array = []
	var ids := sites.keys()
	ids.sort()
	for id in ids:
		var r: Dictionary = sites[id]
		var e := {"target": str(r.target), "origin": r.origin, "size": r.size,
			"done": float(r.done), "need": float(r.need), "paid": r.paid.duplicate()}
		if hp_state.has(id):
			e["hp"] = int(hp_state[id].hp)
		out.append(e)
	return out


## After building_hp.load_state: a saved site's HP back on its new id (a site is
## placed again on load with a new id, so building_hp's own save can't find it).
func restore_hp(hp: RefCounted) -> void:
	for id in sites:
		var r: Dictionary = sites[id]
		if r.has("hp") and hp.state.has(id):
			hp.state[id].hp = clampi(int(r.hp), 1, int(hp.state[id].max))



## Puts the saved sites back (apply_save calls it once the buildings stand). A
## version 14 save has none: it loads with every building complete.
func load_state(list: Array) -> void:
	sites.clear()
	for e in list:
		if not (e is Dictionary and e.get("target") is String):
			push_warning("save: a building site entry is broken, skipped")
			continue
		var target := str(e.target)
		var size := Vector2i.ONE
		var s = e.get("size", null)
		if s is Vector2i:
			size = s
		elif s is Array and s.size() == 2:
			size = Vector2i(int(s[0]), int(s[1]))
		var origin: Vector2i = e.get("origin", Vector2i.ZERO)
		var paid = e.get("paid", {})
		var rec := {"target": target, "origin": origin, "size": size,
			"done": float(e.get("done", 0.0)),
			"need": float(e.get("need", seconds_for(catalog.get_type(target)))),
			"paid": paid.duplicate() if paid is Dictionary else {}}
		if e.has("hp"):
			rec["hp"] = int(e.hp)
		var id := model.next_id()
		sites[id] = rec   # before the place (building_hp's max_hp_for)
		if model.place(SITE_TYPE, origin, size) == GridModel.NO_BUILDING:
			sites.erase(id)
			push_warning("save: the building site of %s at %s could not be placed" % [target, origin])
