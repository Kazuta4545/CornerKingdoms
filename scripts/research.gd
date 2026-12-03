extends Node
## Research (raids + biomes chat): the first part of the tech tree. Techs in
## data/techs.json; the Research building (buildings.json "research") is
## where they are studied.
##
## Rules: one research at a time; its cost is paid when it starts; it takes
## `seconds` of game time (this node is pausable, so pause stops it). It only
## counts down while a Research building stands: if it is destroyed or
## demolished the research PAUSES and keeps its progress, and continues when a
## new one is built. A tech may need others first ("needs").
## Effects (all at once, on every existing and future building/unit, in the
## town and every dungeon world):
##   building_hp_mult  building max HP x (Masonry)
##   regen_mult        building regen speed x (Repair Crews)
##   lookouts          raid warning + minimap countdown marker (Lookouts)
##   food_mult         food production x (Better Farms)
##   train_speed       Barracks training speed x (Drill Yard)
##   range_bonus       {unit type: extra tiles} (Longbows)
## Skill tree (tiers 2-3, data/techs.json "info" lists every key):
##   wall_hp_mult, storage_bonus, heal_mult, unit_hp_bonus,
##   dungeon_reward_mult, cost_mult, influence_bonus, camp_buyout
## and buildings with "needs_tech" (Gate, Watchtower) stay locked until done.
## With nothing done every multiplier is exactly 1 and the old code paths run.

signal started(tech: Dictionary)
signal finished(tech: Dictionary)

const DEFAULT_PATH := "res://data/techs.json"
const VillageScript := preload("res://scripts/village.gd")

var main: Node
var techs: Array = []            ## data/techs.json "techs", in panel order
var done: Array = []             ## tech ids finished
var current := ""                ## tech being researched ("" = none)
var left := 0.0                  ## seconds still to go on `current`
var building_type := "research"
## Skill tree chat: true = the whole tree (tiers 1-3) and the tree panel. On
## in village mode (the real game); off under a test script, where only the
## tier-1 techs load and the panel is the old list (keeps test_research and
## every sim exactly as before). Set before setup() to choose by hand.
var tree := VillageScript.on()


func setup(p_main: Node, path := DEFAULT_PATH) -> void:
	main = p_main
	name = "Research"
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary:
		techs = d.get("techs", [])
		if not tree:
			techs = techs.filter(func(t): return int(t.get("tier", 1)) <= 1)
		building_type = str(d.get("building", building_type))
	else:
		push_error("research: could not read %s" % path)


func tech(id: String) -> Dictionary:
	for t in techs:
		if str(t.id) == id:
			return t
	return {}


## A Research building in any city (Settlements) keeps research going.
func has_building() -> bool:
	for t in (main.get("towns") if main.get("towns") else []):
		if t.model.count_by_type(building_type) > 0:
			return true
	return main.model.count_by_type(building_type) > 0


func is_done(id: String) -> bool:
	return done.has(id)


## Tech ids still missing before `id` can start.
func missing_needs(id: String) -> Array:
	return tech(id).get("needs", []).filter(func(n): return not done.has(str(n)))


## "" if tech `id` can start now, else why not (shown on the panel).
func can_start(id: String) -> String:
	var t := tech(id)
	if t.is_empty():
		return "Unknown"
	if done.has(id):
		return "Done"
	if current != "":
		return "Busy" if current != id else "Researching"
	if not has_building():
		return "Build a Research first"
	var miss := missing_needs(id)
	if not miss.is_empty():
		return "Needs " + str(tech(str(miss[0])).get("name", miss[0]))
	if not main.economy.resources.can_afford(t.cost):
		return "Need " + main.economy.amounts_text(main.economy.resources.missing(t.cost))
	return ""


## Start tech `id`: pays its cost. Returns "" or the reason it can't.
func start(id: String) -> String:
	var why := can_start(id)
	if why != "":
		return why
	var t := tech(id)
	main.economy.resources.spend(t.cost)
	current = id
	left = float(t.get("seconds", 30))
	started.emit(t)
	return ""


## Share of the current research done (0..1).
func progress() -> float:
	if current == "":
		return 0.0
	var total := float(tech(current).get("seconds", 30))
	return clampf(1.0 - left / maxf(total, 0.001), 0.0, 1.0)


## True when the current research is waiting for a Research building.
func is_stalled() -> bool:
	return current != "" and not has_building()


func _process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	if current == "" or not has_building():
		return
	left -= delta
	if left <= 0.0:
		complete(current)


## Finish tech `id` now (also used by tests and sims).
func complete(id: String) -> void:
	if done.has(id) or tech(id).is_empty():
		return
	done.append(id)
	if current == id:
		current = ""
		left = 0.0
	apply_effects()
	finished.emit(tech(id))


## Recompute every effect from the finished techs (safe to call any time):
## every city, its dungeon worlds and its camps. The ONE place effects are
## applied (main also calls it once at start, dungeons.world() for a new
## dungeon world through apply_world()).
func apply_effects() -> void:
	var e := totals()
	var cities: Array = main.get("towns") if main.get("towns") else []
	if cities.is_empty():
		cities = [main]
	for c in cities:   # every city and its dungeons (Settlements)
		var types: Dictionary = {} if e.wall == 1.0 else {"wall": e.wall}
		if c.building_hp.hp_mult != e.hp or c.building_hp.type_mult != types:
			c.building_hp.set_hp_mult(e.hp, types)
		c.building_hp.set_regen_mult(e.regen)
		c.economy.rate_mult = {} if e.food == 1.0 else {"food": e.food}
		c.economy.cost_mult = e.cost
		c.economy.tech_lock = lock_reason
		if c.economy.storage_bonus != e.storage:
			c.economy.storage_bonus = e.storage.duplicate()
			c.economy.update_caps()
		if c.territory.influence_bonus != e.influence:
			c.territory.influence_bonus = e.influence
			c.territory._dirty = true
		c.barracks.speed = e.train
		if c.raids:
			c.raids.lookouts = e.look
		_apply_army(c.army, e)
		if c.get("camps"):
			c.camps.buyout = e.buyout.duplicate()
		if c.dungeons:
			for w in c.dungeons.worlds.values():
				_apply_world(w, e)


## Effects for one dungeon world (dungeons.world() calls this for a new one).
func apply_world(w: Node) -> void:
	_apply_world(w, totals())


func _apply_world(w: Node, e: Dictionary) -> void:
	_apply_army(w.army, e)
	w.reward_mult = e.reward


func _apply_army(a: Node, e: Dictionary) -> void:
	a.range_bonus = e.ranges.duplicate()
	a.unit_hp_bonus = e.unit_hp.duplicate()
	a.heal_mult = e.heal


## Every effect of the finished techs combined (multipliers multiply, bonuses
## add). With nothing done every value is the "no change" one.
func totals() -> Dictionary:
	var e := {"hp": 1.0, "regen": 1.0, "food": 1.0, "train": 1.0, "look": false, "ranges": {},
		"wall": 1.0, "storage": {}, "heal": 1.0, "unit_hp": {}, "reward": 1.0, "cost": 1.0,
		"influence": 0.0, "buyout": {}}
	for id in done:
		var d: Dictionary = tech(str(id)).get("effect", {})
		e.hp *= float(d.get("building_hp_mult", 1.0))
		e.regen *= float(d.get("regen_mult", 1.0))
		e.food *= float(d.get("food_mult", 1.0))
		e.train *= float(d.get("train_speed", 1.0))
		e.look = e.look or bool(d.get("lookouts", false))
		e.wall *= float(d.get("wall_hp_mult", 1.0))
		e.heal *= float(d.get("heal_mult", 1.0))
		e.reward *= float(d.get("dungeon_reward_mult", 1.0))
		e.cost *= float(d.get("cost_mult", 1.0))
		e.influence += float(d.get("influence_bonus", 0.0))
		for key in ["range_bonus:ranges", "storage_bonus:storage", "unit_hp_bonus:unit_hp", "camp_buyout:buyout"]:
			var parts: PackedStringArray = key.split(":")
			var add: Dictionary = d.get(parts[0], {})
			var into: Dictionary = e[parts[1]]
			for k in add:
				into[str(k)] = into.get(str(k), 0) + add[k]
	return e


## "" when building `type` may be built, else "Research <tech>" (its
## "needs_tech" is not done yet: Gate, Watchtower).
func lock_reason(type: Dictionary) -> String:
	var need := str(type.get("needs_tech", ""))
	if need == "" or done.has(need):
		return ""
	return "Research " + str(tech(need).get("name", need.capitalize()))


func save_state() -> Dictionary:
	return {"done": done.duplicate(), "current": current, "left": left}


func load_state(s: Dictionary) -> void:
	done = Array(s.get("done", [])).filter(func(i): return not tech(str(i)).is_empty()).map(func(i): return str(i))
	current = str(s.get("current", ""))
	if tech(current).is_empty():
		current = ""
	left = float(s.get("left", 0.0)) if current != "" else 0.0
	apply_effects()
