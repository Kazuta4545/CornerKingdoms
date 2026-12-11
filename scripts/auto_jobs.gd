class_name AutoJobs
extends RefCounted
## Auto job assignment (village mode): sends the IDLE villagers of a city to
## jobs with a simple scoring system you can read and tune in
## data/auto_jobs.json. Pure logic: no UI, no node, and nothing is kept about
## the city (every call gets the Economy; `e.jobs` is the villager pool), so it
## runs in a headless test or a sim.
##
## One press (`run`): one idle villager at a time goes to the job with the
## highest score, and the state is read again after every pick (so the second
## villager sees the first one's work). It only ever ADDS people to jobs: it
## never takes anyone off a job, never goes above the slots or the idle count,
## and gives the same answer for the same state (ties: order of jobs.json).
##
## Scores (numbers in the json, see its "info"):
##   1. FOOD FIRST   net Food below one mouth's upkeep + a small surplus, or
##                   Food in `lookahead` seconds under a low line: a free Farmer
##                   slot scores `top_score`.
##   2. NEED         Wood, Stone, Gold: weight x need / (stock + lookahead x net
##                   + k). Low stock = high score; `need` counts the resource
##                   the cheapest not-yet-affordable building is waiting for.
##   3. NOTHING WASTED  a resource at its storage cap scores 0; a job with no
##                   free slot in a WORKING building is not a candidate.
##   4. MOOD         need scores x (1 - mood_weight x (1 - output multiplier)).
## `explain(e)` gives the numbers behind every pick.
##
## Latch (`latch`, the "Always" switch): `tick()` does the same fill for
## newcomers and newly opened slots, at most once every `latch_seconds`. Saved by
## jobs.gd (key "auto" in the city's jobs data). A new city starts with it ON in
## the real game (Jamie, 2026-12-11; data "latch_on_new_game"); `-s` scripts start
## it OFF unless they set `forced_start`, so the suites keep today's start.

const DEFAULT_PATH := "res://data/auto_jobs.json"

var lookahead := 60.0
var food_surplus := 0.05
var food_low := 15.0
var food_top := 100.0
var food_base := 0.004
var weight: Dictionary = {"wood": 1.0, "stone": 0.8, "gold": 0.6}
var k := 20.0
var goal_bonus := 1.0
var goal_buildings: Array = []
var full_fraction := 0.98
var mood_weight := 0.5
var latch_seconds := 3.0
## "hold_back_when_food_short" (ON by default since Jamie approved it 2026-12-04;
## data/auto_jobs.json): while Food is short and no Farmer slot is free, keep one
## Farm's worth of idle villagers back so the next Farm gets them (see
## hold_count).
var hold_back := false

var latch := false              ## the "Always" switch
## -1 = automatic (the real game: ON when the data says so; `-s` scripts: OFF),
## 0 = a new city starts OFF, 1 = it starts ON (as the data says).
static var forced_start := -1
## Optional: func(building type: Dictionary) -> bool, false = not a goal. The
## game sets it from the shop's unlocks (village.gd), so a building the shop
## does not offer yet is not saved up for. Unset = every building may be one.
var goal_filter: Callable
var _cool := 0.0                ## seconds until the latch may run again


func _init(path := DEFAULT_PATH) -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary:
		push_error("auto_jobs: could not read %s" % path)
		return
	lookahead = float(d.get("lookahead_seconds", lookahead))
	var f: Dictionary = d.get("food", {})
	food_surplus = float(f.get("surplus", food_surplus))
	food_low = float(f.get("low_stock", food_low))
	food_top = float(f.get("top_score", food_top))
	food_base = float(f.get("base_score", food_base))
	weight = d.get("weight", weight)
	k = float(d.get("k", k))
	goal_bonus = float(d.get("goal_bonus", goal_bonus))
	goal_buildings = d.get("goal_buildings", goal_buildings)
	full_fraction = float(d.get("full_fraction", full_fraction))
	mood_weight = float(d.get("mood_weight", mood_weight))
	latch_seconds = float(d.get("latch_seconds", latch_seconds))
	latch = bool(d.get("latch_on_new_game", false)) and starts_on()
	hold_back = bool(d.get("hold_back_when_food_short", hold_back))


# --- Facts about the city ------------------------------------------------------

## The resource job `job` makes ("" = none): the first `produces` key of its building.
func resource_of(e: Economy, job: String) -> String:
	for t in e.catalog.types:
		if e.jobs.job_of(t) == job:
			for r in t.get("produces", {}):
				return str(r)
	return ""


## Name of the first building type that offers `job` ("Farm"), for hints.
func building_name(e: Economy, job: String) -> String:
	for t in e.catalog.types:
		if e.jobs.job_of(t) == job:
			return str(t.name)
	return "workplace"


## The upkeep resource ("food").
func food_id(e: Economy) -> String:
	for r in e.upkeep_per_worker:
		return str(r)
	return "food"


## Slots of job `job` in buildings that really work (needs_adjacent / needs_near met).
func active_slots(e: Economy, job: String) -> int:
	var n := 0
	var all := e.model.buildings_view()
	for id in all:
		var t := e.catalog.get_type(all[id].type)
		if e.jobs.job_of(t) == job and e.is_active(id):
			n += int(t.workers)
	return n


## Slots a new villager could really work in right now.
func free_slots(e: Economy, job: String) -> int:
	return maxi(mini(e.jobs.slots(job), active_slots(e, job)) - e.jobs.count(job), 0)


## Rule 1: is Food short (net below one mouth + surplus, or low in `lookahead` s)?
func food_short(e: Economy, net := {}) -> bool:
	if net.is_empty():
		net = e.net_rates()
	var f := food_id(e)
	var n := float(net.get(f, 0.0))
	var one := float(e.upkeep_per_worker.get(f, 0.0))
	return n < one + food_surplus or e.resources.get_amount(f) + lookahead * n < food_low


func is_full(e: Economy, r: String) -> bool:
	return e.resources.caps.has(r) and e.resources.get_amount(r) >= float(e.resources.caps[r]) * full_fraction


## What the player is waiting for: the cheapest building of `goal_buildings`
## that cannot be paid yet (and is not locked by a tech, impressiveness or
## `goal_filter` (the shop), nor unique and already built).
## {"id", "missing": {resource: amount}} or {} when everything is affordable.
func goal_of(e: Economy) -> Dictionary:
	var best := {}
	var best_cost := INF
	for id in goal_buildings:
		var t := e.catalog.get_type(str(id))
		if t.is_empty():
			continue
		if e.tech_lock.is_valid() and str(e.tech_lock.call(t)) != "":
			continue
		if e.impress_lock.is_valid() and str(e.impress_lock.call(t)) != "":
			continue
		if goal_filter.is_valid() and not bool(goal_filter.call(t)):
			continue
		if t.get("unique", false) and _built(e, str(id)):
			continue
		var cost := e.cost_of(t)
		if cost.is_empty() or e.resources.can_afford(cost):
			continue
		var total := 0.0
		for r in cost:
			total += float(cost[r])
		if total < best_cost:   # strict: ties keep the earlier entry of the list
			best_cost = total
			best = {"id": str(id), "missing": e.resources.missing(cost)}
	return best


func _built(e: Economy, type_id: String) -> bool:
	for info in e.model.buildings_view().values():
		if str(info.type) == type_id:
			return true
	return false


## A hint for the panel when Food is short and Auto alone cannot fix it (Auto
## never takes anybody off a job): "Food short: put someone on the Farm" (a
## Farmer slot is free), "Food short: build a Farm". "" when Food is fine or
## nobody lives here yet.
func food_warning(e: Economy) -> String:
	if e.jobs == null or e.jobs.pool <= 0 or not food_short(e):
		return ""
	for job in e.jobs.ids():
		if resource_of(e, job) == food_id(e):
			if free_slots(e, job) > 0:
				return "Food short: put someone on the %s" % building_name(e, job)
			return "Food short: build a %s" % building_name(e, job)
	return ""


## Idle villagers to keep back right now (flag `hold_back`, ON in the data):
## while Food is short and no Farmer slot is free, the slots of one Farm (1),
## so the next Farm finds somebody (Auto never takes anybody off a job, so
## without this a village whose villagers all work elsewhere can starve when
## its next Farm opens). 0 when the flag is off, Food is fine or a Farmer slot
## is free (Food first fills that one anyway).
func hold_count(e: Economy) -> int:
	if not hold_back or e.jobs == null or not food_short(e):
		return 0
	var fid := food_id(e)
	for job in e.jobs.ids():
		if resource_of(e, job) != fid:
			continue
		if free_slots(e, job) > 0:
			return 0
		for t in e.catalog.types:
			if e.jobs.job_of(t) == job:
				return int(t.get("workers", 1))
	return 0


# --- Scoring -------------------------------------------------------------------

## job id -> {"score": float, "free": free slots, "why": short text}, in jobs
## order. With `ignore_slots` a job without a free slot is scored as if it had
## one (used to say what to build).
func scores(e: Economy, ignore_slots := false) -> Dictionary:
	var out := {}
	var j: Jobs = e.jobs
	if j == null:
		return out
	var net := e.net_rates()
	var goal := goal_of(e)
	var fid := food_id(e)
	var short := food_short(e, net)
	for job in j.ids():
		var free := free_slots(e, job)
		var s := {"score": 0.0, "free": free, "why": ""}
		var r := resource_of(e, job)
		if free <= 0 and not ignore_slots:
			s.why = "no free slot"
		elif r == "":
			s.why = "makes nothing"
		elif is_full(e, r):
			s.why = "%s storage full" % r
		elif r == fid:
			if short:
				s.score = food_top
				s.why = "food first"
			else:
				s.score = food_base
				s.why = "food fine"
		elif weight.has(r):
			var stock := e.resources.get_amount(r) + lookahead * float(net.get(r, 0.0))
			var need := 1.0 + (goal_bonus if goal.get("missing", {}).has(r) else 0.0)
			s.score = float(weight[r]) * need / (maxf(stock, 0.0) + k) * _mood_factor(j, job)
			s.why = "need %.3f" % s.score
		else:
			s.why = "no rule for %s" % r
		out[job] = s
	return out


func _mood_factor(j: Jobs, job: String) -> float:
	return 1.0 - mood_weight * (1.0 - clampf(float(j.mult.get(job, 1.0)), 0.0, 1.0))


## Best job for the next idle villager ("" = none worth it). Strict ">": ties
## keep the earlier job of jobs.json.
func pick(e: Economy) -> String:
	var best := ""
	var best_score := 0.0
	var sc := scores(e)
	for job in sc:
		if float(sc[job].score) > best_score:
			best_score = float(sc[job].score)
			best = job
	return best


## One line per job with its score and the reason, for logs, tests and tuning.
func explain(e: Economy) -> String:
	var parts: PackedStringArray = []
	var sc := scores(e)
	for job in sc:
		parts.append("%s %.3f (%s)" % [job, float(sc[job].score), sc[job].why])
	return ", ".join(parts)


# --- One press -----------------------------------------------------------------

## Gives idle villagers to jobs, one at a time, re-reading the state after each.
## Returns {"assigned": {job: n}, "total": n, "idle_left": n, "held": n, "reason": "", "text": "...",
## "short": "..."}; `short` is `text` with the job list cut to a count ("Auto: 5 got
## jobs (2 idle)") for a line too narrow for the whole of it (N8).
## reason: "" (ok), "nobody_idle", "no_slot", "inactive", "full", "off", "hold"
## (`held` villagers kept idle for the next Farm: flag hold_back only).
func run(e: Economy) -> Dictionary:
	var res := {"assigned": {}, "total": 0, "idle_left": 0, "held": 0, "reason": "", "text": "", "short": ""}
	var j: Jobs = e.jobs
	if j == null:
		res.reason = "off"
		return res
	if j.idle() <= 0:
		res.reason = "nobody_idle"
		res.text = "Nobody idle"
		res.short = res.text
		return res
	while j.idle() > 0:
		var keep := hold_count(e)
		if keep > 0 and j.idle() <= keep:
			res.held = j.idle()
			break
		var job := pick(e)
		if job == "" or not j.add(job):
			break
		res.assigned[job] = int(res.assigned.get(job, 0)) + 1
		res.total += 1
	res.idle_left = j.idle()
	var farm := building_name(e, _food_job(e))
	if res.total > 0:
		var parts: PackedStringArray = []
		for job in j.ids():
			if res.assigned.has(job):
				parts.append("%d %s" % [res.assigned[job], j.job_name(job)])
		var tail := ""
		if res.held > 0:
			tail = " (%d kept for a %s)" % [res.held, farm]
		elif res.idle_left > 0:
			tail = " (%d idle)" % res.idle_left
		res.text = "Auto: " + ", ".join(parts) + tail
		res.short = ("Auto: 1 got a job" if res.total == 1 else "Auto: %d got jobs" % res.total) + tail
	if res.held > 0:
		res.reason = "hold"
		if res.total == 0:
			res.text = "Food short: %d kept idle for a new %s" % [res.held, farm]
	elif res.idle_left > 0:
		var why := _stuck(e)
		res.reason = why.reason
		if res.total == 0:
			res.text = why.text
	if res.short == "":
		res.short = res.text
	return res


## The job that makes Food ("farmer"; "" if none).
func _food_job(e: Economy) -> String:
	for job in e.jobs.ids():
		if resource_of(e, job) == food_id(e):
			return job
	return ""


## Why idle people are still idle: {"reason", "text"} (the text says what to build).
func _stuck(e: Economy) -> Dictionary:
	var j: Jobs = e.jobs
	for job in j.ids():
		if free_slots(e, job) > 0:   # a slot is open, so every open job scored 0: storage full
			return {"reason": "full", "text": "Storage full: build a %s" % _storage_name(e)}
	var sc := scores(e, true)
	var best := ""
	var best_score := 0.0
	for job in sc:
		if float(sc[job].score) > best_score:
			best_score = float(sc[job].score)
			best = job
	if best == "":
		best = j.ids()[0]
	if j.slots(best) > j.count(best):   # slots exist but their building does not work
		for t in e.catalog.types:
			if j.job_of(t) == best and e.need_text(t) != "":
				return {"reason": "inactive", "text": "%s needs %s" % [j.job_name(best), e.need_text(t)]}
	return {"reason": "no_slot", "text": "No free slot: build a %s" % building_name(e, best)}


func _storage_name(e: Economy) -> String:
	for t in e.catalog.types:
		if float(t.get("storage", 0)) > 0.0:
			return str(t.name)
	return "Storehouse"


# --- Latch ---------------------------------------------------------------------

## Whether a new city may start with the Always switch ON (see `forced_start`).
static func starts_on() -> bool:
	if forced_start >= 0:
		return forced_start == 1
	return Engine.get_main_loop().get_script() == null


func set_latch(on: bool) -> void:
	latch = on
	_cool = 0.0


## Seconds of game time. With the latch on and somebody idle, fills as `run`
## does at most once every `latch_seconds` (the first time right away). Returns
## the result when it assigned anybody, else {}.
func tick(e: Economy, delta: float) -> Dictionary:
	_cool = maxf(_cool - delta, 0.0)
	if not latch or _cool > 0.0 or e.jobs == null or e.jobs.idle() <= 0:
		return {}
	_cool = latch_seconds
	var res := run(e)
	return res if int(res.total) > 0 else {}
