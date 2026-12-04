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
##   unlock            [building ids] shown unlocked in the shop (Stone Walls,
##                     Watchtowers); those buildings carry "needs_tech"
##   storage_mult      Storehouse storage x (Granary)
##   unit_hp_bonus     {unit type: max HP} for every soldier (Veterans)
##   soldier_regen_mult  soldier regen speed x (Field Medics)
##   dungeon_reward_mult  dungeon clear reward x (Delving)
##   cost_mult         building cost x (Bulk Orders), rounded up, min 1
##   influence_bonus   tiles added to every influence radius (Wide Banners)
## Tiers: "tier" 1..3 and "pos" [column, row] place a tech in the tree screen
## (research_panel.gd); tier 2 and 3 techs need two earlier techs.
## With nothing done every multiplier is exactly 1 and the old code paths run.

signal started(tech: Dictionary)
signal finished(tech: Dictionary)

const DEFAULT_PATH := "res://data/techs.json"

var main: Node
var techs: Array = []            ## data/techs.json "techs", in panel order
var done: Array = []             ## tech ids finished
var current := ""                ## tech being researched ("" = none)
var left := 0.0                  ## seconds still to go on `current`
var building_type := "research"


func setup(p_main: Node, path := DEFAULT_PATH) -> void:
	main = p_main
	name = "Research"
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary:
		techs = d.get("techs", [])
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


## Dungeon reward multiplier from the finished techs (Delving).
func dungeon_reward_mult() -> float:
	var m := 1.0
	for id in done:
		m *= float(tech(str(id)).get("effect", {}).get("dungeon_reward_mult", 1.0))
	return m


## "" when building type `type` is usable, else why not ("Research Stone Walls").
func building_lock(type: Dictionary) -> String:
	var need := str(type.get("needs_tech", ""))
	if need == "" or done.has(need):
		return ""
	return "Research " + str(tech(need).get("name", need))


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


## Recompute every effect from the finished techs (safe to call any time).
func apply_effects() -> void:
	var hp := 1.0
	var regen := 1.0
	var food := 1.0
	var train := 1.0
	var look := false
	var ranges := {}
	var storage := 1.0
	var cost := 1.0
	var reward := 1.0
	var soldier_regen := 1.0
	var influence := 0.0
	var hp_bonus := {}
	for id in done:
		var e: Dictionary = tech(str(id)).get("effect", {})
		hp *= float(e.get("building_hp_mult", 1.0))
		regen *= float(e.get("regen_mult", 1.0))
		food *= float(e.get("food_mult", 1.0))
		train *= float(e.get("train_speed", 1.0))
		look = look or bool(e.get("lookouts", false))
		var rb: Dictionary = e.get("range_bonus", {})
		for k in rb:
			ranges[str(k)] = float(ranges.get(str(k), 0.0)) + float(rb[k])
		storage *= float(e.get("storage_mult", 1.0))
		cost *= float(e.get("cost_mult", 1.0))
		reward *= float(e.get("dungeon_reward_mult", 1.0))
		soldier_regen *= float(e.get("soldier_regen_mult", 1.0))
		influence += float(e.get("influence_bonus", 0.0))
		var hb: Dictionary = e.get("unit_hp_bonus", {})
		for k in hb:
			hp_bonus[str(k)] = int(hp_bonus.get(str(k), 0)) + int(hb[k])
	var cities: Array = main.get("towns") if main.get("towns") else []
	if cities.is_empty():
		cities = [main]
	for c in cities:   # every city and its dungeons (Settlements)
		c.economy.tech_lock = building_lock
		if c.building_hp.hp_mult != hp:
			c.building_hp.set_hp_mult(hp)
		c.building_hp.set_regen_mult(regen)
		c.economy.rate_mult = {} if food == 1.0 else {"food": food}
		c.barracks.speed = train
		if c.raids:
			c.raids.lookouts = look
		c.army.range_bonus = ranges.duplicate()
		c.army.set_soldier_bonuses(hp_bonus, soldier_regen)
		if c.economy.storage_mult != storage:
			c.economy.storage_mult = storage
			c.economy.update_caps()
		c.economy.cost_mult = cost
		if c.territory and c.territory.radius_bonus != influence:
			c.territory.set_radius_bonus(influence)
		if c.dungeons:
			for w in c.dungeons.worlds.values():
				w.army.range_bonus = ranges.duplicate()
				w.army.set_soldier_bonuses(hp_bonus, soldier_regen)
				w.reward_mult = reward


func save_state() -> Dictionary:
	return {"done": done.duplicate(), "current": current, "left": left}


func load_state(s: Dictionary) -> void:
	done = Array(s.get("done", [])).filter(func(i): return not tech(str(i)).is_empty()).map(func(i): return str(i))
	current = str(s.get("current", ""))
	if tech(current).is_empty():
		current = ""
	left = float(s.get("left", 0.0)) if current != "" else 0.0
	apply_effects()
