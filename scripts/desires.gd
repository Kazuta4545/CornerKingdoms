class_name Desires
extends RefCounted
## Villager desires (village mode, one per city), per JOB GROUP (Farmer,
## Woodcutter, Miner, Trader and Idle): each group has one mood, 0..100.
## Desires (data/desires.json): a home (not overcrowded), food, firewood,
## safety (only after a raid: soldiers, a Watchtower or walls), a Market and
## rest (Ponds). Each has a weight and may be weighted differently per group.
##   target mood = 100 - weights of the group's unmet, active desires
## The mood walks toward its target (never jumps), and the output of a job is
## 1.0 while mood >= 60, falling to 0.5 at mood 0 (jobs.mult, read by the
## economy). Very low mood makes a group leave (jobs.gd). A desire that stayed
## unmet for a while and gets fulfilled cheers the city (impressiveness).
## Nothing here holds the town: tick() gets it.

signal fulfilled(id: String)

const DEFAULT_PATH := "res://data/desires.json"

var cfg: Dictionary = {}
var defs: Array = []
var group_ids: Array = []
var mood: Dictionary = {}          ## group -> 0..100
var met: Dictionary = {}           ## desire id -> true when met (or not active)
var active: Dictionary = {}        ## desire id -> true when it applies right now
var raid_left := 0.0               ## seconds the "safety" desire stays active after a raid
var _unmet_for: Dictionary = {}
var _eval_left := 0.0


func _init(groups: Array, path := DEFAULT_PATH) -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary:
		cfg = d
		defs = d.get("desires", [])
	else:
		push_error("desires: could not read %s" % path)
	group_ids = groups.duplicate()
	for g in group_ids:
		mood[g] = 100.0
	for df in defs:
		met[str(df.id)] = true
		active[str(df.id)] = false


func def_of(id: String) -> Dictionary:
	for d in defs:
		if str(d.id) == id:
			return d
	return {}


## Weight of desire `id` for `group` (0 = this group does not care).
func weight(group: String, id: String) -> float:
	var mult := float(Dictionary(cfg.get("groups", {})).get(group, {}).get(id, 1.0))
	return float(def_of(id).get("weight", 0.0)) * mult


## Desire ids of `group` that are active and unmet right now.
func unmet(group: String) -> Array:
	var out: Array = []
	for d in defs:
		var id := str(d.id)
		if active.get(id, false) and not met.get(id, true) and weight(group, id) > 0.0:
			out.append(id)
	return out


func target(group: String) -> float:
	var t := 100.0
	for id in unmet(group):
		t -= weight(group, id)
	return clampf(t, 0.0, 100.0)


## The lowest mood of any group that has people (empty groups do not count).
func worst_mood(jobs: Jobs = null) -> float:
	var w := 100.0
	for g in group_ids:
		if jobs and jobs.group_count(g) <= 0:
			continue
		w = minf(w, float(mood.get(g, 100.0)))
	return w


## Output multiplier of mood `m`.
func output_mult(m: float) -> float:
	var o: Dictionary = cfg.get("output", {})
	var full := maxf(float(o.get("full_at", 60)), 1.0)
	if m >= full:
		return 1.0
	return float(o.get("min", 0.5)) + (1.0 - float(o.get("min", 0.5))) * clampf(m, 0.0, full) / full


## "a Market: build a Market"
func want_text(id: String) -> String:
	var d := def_of(id)
	return "%s: %s" % [d.get("name", id), d.get("hint", "")]


# --- Time ------------------------------------------------------------------------

## Seconds of play. `t` = the Town (economy, army, raids).
func tick(t: RefCounted, delta: float) -> void:
	var j: Jobs = t.economy.jobs
	if j == null:
		return
	raid_left = maxf(raid_left - delta, 0.0)
	_eval_left -= delta
	if _eval_left <= 0.0:
		_eval_left = 0.5
		evaluate(t)
	var speed := float(cfg.get("mood_speed", 1.5)) * delta
	for g in group_ids:
		mood[g] = move_toward(float(mood.get(g, 100.0)), target(g), speed)
	j.mood = mood
	for job in j.ids():
		j.mult[job] = output_mult(float(mood.get(job, 100.0)))


## Work out which desires are active and met (twice a second).
func evaluate(t: RefCounted) -> void:
	var tests: Dictionary = cfg.get("tests", {})
	if t.raids and not t.raids.raiders().is_empty():
		raid_left = float(tests.get("raid_calm", 90))
	var pool: int = t.economy.jobs.pool
	for d in defs:
		var id := str(d.id)
		var on := true
		if str(d.get("active", "")) == "raided":
			on = raid_left > 0.0
		if pool < int(d.get("min_pool", 0)):
			on = false
		active[id] = on
		var ok := (not on) or _test(str(d.get("test", "")), t, tests)
		if on and not ok:
			_unmet_for[id] = float(_unmet_for.get(id, 0.0)) + 0.5
		else:
			if ok and on and float(_unmet_for.get(id, 0.0)) >= float(tests.get("cheer_after", 20)):
				fulfilled.emit(id)
			_unmet_for[id] = 0.0
		met[id] = ok


func _test(name: String, t: RefCounted, tests: Dictionary) -> bool:
	var e: Economy = t.economy
	match name:
		"housed":
			return e.pop_used() <= e.population_capacity()
		"fed":
			return not e.is_hungry() and e.resources.get_amount("food") >= float(tests.get("food_min", 5))
		"wood":
			return e.resources.get_amount("wood") >= float(tests.get("wood_min", 5))
		"safe":
			var walls: int = t.model.count_by_type("wall") + t.model.count_by_type("stone_wall") + t.model.count_by_type("gate")
			return t.army.soldier_count() >= int(tests.get("safe_soldiers", 2)) \
				or t.model.count_by_type("watchtower") > 0 or walls >= int(tests.get("safe_walls", 8))
		"market":
			return t.model.count_by_type("market") > 0
		"rest":
			return t.model.count_by_type("pond") * int(tests.get("pond_per", 8)) >= e.jobs.pool
	return true


# --- Save games --------------------------------------------------------------------

func save_state() -> Dictionary:
	return {"mood": mood.duplicate(), "raid_left": raid_left}


func load_state(s: Dictionary) -> void:
	var m: Dictionary = s.get("mood", {})
	for g in group_ids:
		mood[g] = clampf(float(m.get(g, 100.0)), 0.0, 100.0)
	raid_left = maxf(float(s.get("raid_left", 0.0)), 0.0)
	_unmet_for.clear()
	_eval_left = 0.0
