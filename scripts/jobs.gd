class_name Jobs
extends RefCounted
## The villager pool of one city (village mode). Villagers are people living in
## the Houses; the player decides how many do each job. Buildings only offer
## SLOTS: a building with "job" and "workers" in data/buildings.json has that
## many slots of that job (Farm 1 farmer, Quarry 2 miners, ...).
##
##   pool        villagers living here (soldiers are not in it)
##   assigned    {job id: n} people doing each job, always <= the job's slots
##   idle()      pool - sum(assigned)
## Production (economy.gd): the people of a job fill that job's working
## buildings in id order; a building makes produces x filled/slots x mood.
## With every slot filled and mood 1.0 that is exactly the old fixed-worker
## number.
## Growth and shrink (tick): a villager arrives every `immigration.seconds`
## (/ speed) while there is House room, Food for one more mouth and the
## impressiveness gate (`welcome`, `cap`, `speed`, set by impress.gd) allows
## it; people leave one at a time when Houses are short, when Food is out, or
## when a group's mood (set by desires.gd) stays very low. Never all at once.
## Nothing here holds the Economy (no reference cycle): tick() gets it.

signal changed                      ## pool or assignment changed
signal arrived
signal left(reason: String)         ## "homeless", "hungry", "unhappy"
signal auto_assigned(result: Dictionary)   ## the Always switch gave idle villagers jobs (auto_jobs.gd)

const DEFAULT_PATH := "res://data/jobs.json"
const IDLE := "idle"
## Stage C2: the one job no building offers (construction.gd gives its slots).
const BUILDER := "builder"

var model: GridModel
var catalog: BuildingCatalog
var defs: Array = []                ## [{id, name, icon}]
var start_villagers := 2
var arrive_seconds := 20.0
var min_food := 10.0
var overcrowd_seconds := 20.0
var starve_after := 10.0
var starve_seconds := 15.0
var unhappy_below := 15.0
var unhappy_after := 60.0
var unhappy_seconds := 30.0

var active_fn: Callable             ## func(building id) -> bool (economy.is_active)
## func() -> int (economy._source_rev): moves when a building's source (the
## trees of a Woodcutter) may have changed, which changes who really works.
var source_rev_fn: Callable
## Stage C2: func() -> int, the builder slots going right now (construction.gd
## builder_slots: data/construction.json "builders" while a building site
## waits, else 0). A method Callable, not a reference, so the pool holds
## nothing back. Unset (Construction off): the builder job has no slots.
var builder_slots_fn: Callable
var pool := 0
var assigned: Dictionary = {}
var founded := false                ## the start villagers came already
var arrive := 0.0                   ## immigration progress 0..1
var overcrowd := 0.0
var starve := 0.0
var _unhappy: Dictionary = {}       ## group -> seconds below unhappy_below (timer)
## Set by impress.gd (the impressiveness level) and desires.gd (moods):
var speed := 1.0                    ## immigration speed
var cap := 1000000                  ## most villagers the level allows
var welcome := true                 ## impressiveness is enough to attract people
var mood: Dictionary = {}           ## group (job id or "idle") -> 0..100
var mult: Dictionary = {}           ## job id -> output multiplier from mood

## Auto job assignment of this city: its Always switch (latch) ticks with the
## pool and is saved with it. Pure logic, holds no reference back.
var auto := AutoJobs.new()

var _filled: Dictionary = {}
var _dirty := true
var _src_rev := 0                   ## source_rev_fn() when _filled was worked out
var _food_left := 0.0
var _food_ok := true


func _init(p_model: GridModel, p_catalog: BuildingCatalog, path := DEFAULT_PATH) -> void:
	model = p_model
	catalog = p_catalog
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary:
		defs = d.get("jobs", [])
		start_villagers = int(d.get("start_villagers", start_villagers))
		var im: Dictionary = d.get("immigration", {})
		arrive_seconds = float(im.get("seconds", arrive_seconds))
		min_food = float(im.get("min_food", min_food))
		var lv: Dictionary = d.get("leaving", {})
		overcrowd_seconds = float(lv.get("overcrowd_seconds", overcrowd_seconds))
		starve_after = float(lv.get("starve_after", starve_after))
		starve_seconds = float(lv.get("starve_seconds", starve_seconds))
		unhappy_below = float(lv.get("unhappy_below", unhappy_below))
		unhappy_after = float(lv.get("unhappy_after", unhappy_after))
		unhappy_seconds = float(lv.get("unhappy_seconds", unhappy_seconds))
	else:
		push_error("jobs: could not read %s" % path)
	for j in defs:
		assigned[str(j.id)] = 0
	model.building_placed.connect(_on_placed)
	model.building_removed.connect(_on_removed)


# --- Slots and assignment ---------------------------------------------------

func ids() -> Array:
	return defs.map(func(j): return str(j.id))


func job_def(job: String) -> Dictionary:
	for j in defs:
		if str(j.id) == job:
			return j
	return {}


func job_name(job: String) -> String:
	return str(job_def(job).get("name", job.capitalize()))


## Job of building type `type` ("" = none).
func job_of(type: Dictionary) -> String:
	return str(type.get("job", "")) if int(type.get("workers", 0)) > 0 else ""


func slots(job: String) -> int:
	if job == BUILDER and builder_slots_fn.is_valid():
		return int(builder_slots_fn.call())   # stage C2: construction's own count
	var n := 0
	for info in model.buildings_view().values():
		var t := catalog.get_type(info.type)
		if job_of(t) == job:
			n += int(t.workers)
	return n


func total_slots() -> int:
	var n := 0
	for j in ids():
		n += slots(j)
	return n


func count(job: String) -> int:
	return int(assigned.get(job, 0))


func employed() -> int:
	var n := 0
	for j in assigned:
		n += int(assigned[j])
	return n


func idle() -> int:
	return maxi(pool - employed(), 0)


## "" when one more villager can take a `job` slot, else why not.
func can_add(job: String) -> String:
	if job_def(job).is_empty():
		return "Unknown job"
	if idle() <= 0:
		return "No idle villagers"
	if count(job) >= slots(job):
		return "No free %s slot" % job_name(job).to_lower()
	return ""


func can_remove(job: String) -> String:
	if count(job) <= 0:
		return "Nobody is a %s" % job_name(job).to_lower()
	if job == BUILDER and slots(BUILDER) > 0:
		return "The builder is needed at the site"   # stage C2: one stays while a site waits
	return ""


func add(job: String) -> bool:
	if can_add(job) != "":
		return false
	assigned[job] = count(job) + 1
	_touch()
	return true


func remove(job: String) -> bool:
	if can_remove(job) != "":
		return false
	assigned[job] = count(job) - 1
	_touch()
	return true


## Set job `job` to `n` people (clamped to its slots and to the idle people).
func set_count(job: String, n: int) -> void:
	var cur := count(job)
	var most := mini(slots(job), cur + idle())
	assigned[job] = clampi(n, 0, most)
	_touch()


## Fill every slot as far as the pool allows (old saves, tests, auto policies).
func fill_all() -> void:
	for j in ids():
		assigned[j] = 0
	for j in ids():
		assigned[j] = mini(slots(j), pool - employed())
	_touch()


# --- The builder (stage C2) --------------------------------------------------

## Fills the builder job as far as its slots go, at once and whatever the
## Always switch says (Jamie: like the farms, one villager is always ready
## while a building waits). Idle villagers go first, every one of them up to the
## slots (ALIVE stage 2: the player's count); with nobody idle only the FIRST
## builder is taken from a job: the job with the most people gives one up, a tie
## going to the job listed LAST in data/jobs.json (so the farmers are the last
## to be taken from). More builders wait for idle villagers. When the slots drop
## (no site waits, or the player lowers the count) the extra builders go back to
## idle, where the Always filler may hand them a job as it does for anyone.
## True when anybody moved.
func ensure_builder() -> bool:
	var want := slots(BUILDER)
	var moved := false
	if count(BUILDER) > want:
		assigned[BUILDER] = want
		moved = true
	while count(BUILDER) < want:
		if idle() > 0:
			assigned[BUILDER] = count(BUILDER) + 1
		elif count(BUILDER) > 0:
			break   # the first builder is enough to take from a job
		else:
			var from := _biggest_job()
			if from == "":
				break   # nobody at all: the site says "Needs a builder"
			assigned[from] = count(from) - 1
			assigned[BUILDER] = count(BUILDER) + 1
		moved = true
	if moved:
		_touch()
	return moved


## The job with the most people (the builder itself aside), a tie going to the
## LAST listed job (data/jobs.json). "" when nobody works.
func _biggest_job() -> String:
	var best := ""
	var most := 0
	for j in ids():
		if j == BUILDER:
			continue
		if count(j) > 0 and count(j) >= most:
			most = count(j)
			best = j
	return best


func _touch() -> void:
	_dirty = true
	changed.emit()


func _clamp_to_slots() -> void:
	for j in ids():
		assigned[j] = mini(count(j), slots(j))


func _on_placed(id: int) -> void:
	var t := catalog.get_type(model.get_building(id).type)
	if t.get("keep", false) and not founded:
		founded = true
		pool += start_villagers
	_touch()


func _on_removed(_id: int, _info: Dictionary) -> void:
	_clamp_to_slots()
	_touch()


# --- Who works where --------------------------------------------------------

## People working in building `id` (its filled slots).
func filled(id: int) -> int:
	if _dirty or _source_moved():
		_allocate()
	return int(_filled.get(id, 0))


## 1.0 for a building without a job; else filled slots / slots.
func fraction(id: int) -> float:
	var t := catalog.get_type(model.get_building(id).type)
	var job := job_of(t)
	if job == "":
		return 1.0
	return float(filled(id)) / float(t.workers)


## Mood multiplier of the building's job group (1.0 = untouched).
func mood_mult(id: int) -> float:
	var job := job_of(catalog.get_type(model.get_building(id).type))
	return float(mult.get(job, 1.0)) if job != "" else 1.0


## A building's source (trees) came or went since _filled was worked out: who
## really works changed although no building and no job did.
func _source_moved() -> bool:
	return source_rev_fn.is_valid() and int(source_rev_fn.call()) != _src_rev


func _allocate() -> void:
	_dirty = false
	_src_rev = int(source_rev_fn.call()) if source_rev_fn.is_valid() else 0
	_filled = {}
	var all := model.buildings_view()
	for j in ids():
		var left := count(j)
		var list: Array = []
		for id in all:
			var t := catalog.get_type(all[id].type)
			if job_of(t) == j and (not active_fn.is_valid() or active_fn.call(id)):
				list.append(id)
		list.sort()
		for id in list:
			var take := mini(left, int(catalog.get_type(all[id].type).workers))
			_filled[id] = take
			left -= take


## People of `job` that really work (their building is active).
func working(job: String) -> int:
	if _dirty or _source_moved():
		_allocate()
	var n := 0
	for id in _filled:
		if job_of(catalog.get_type(model.get_building(id).type)) == job:
			n += int(_filled[id])
	return n


## Mean mood of all villagers (100 when there are none or no moods yet).
func mean_mood() -> float:
	if pool <= 0 or mood.is_empty():
		return 100.0
	var sum := 0.0
	for g in groups():
		sum += float(mood.get(g, 100.0)) * group_count(g)
	return sum / float(pool)


## People of `group` ("idle" or a job id).
func group_count(group: String) -> int:
	return idle() if group == IDLE else count(group)


func groups() -> Array:
	return ids() + [IDLE]


# --- Growth and shrink --------------------------------------------------------

## Seconds of game time. `e` = this city's Economy.
func tick(e: Economy, delta: float) -> void:
	if not _dirty and _source_moved():
		_touch()   # people start / stop working: walkers and carriers plan again
	_tick_food(e, delta)
	_tick_arrive(e, delta)
	_tick_leave(e, delta)
	ensure_builder()   # stage C2: a waiting site always keeps its one builder
	var res := auto.tick(e, delta)
	if not res.is_empty():
		auto_assigned.emit(res)


## Food surplus for one more mouth, re-checked twice a second.
func _tick_food(e: Economy, delta: float) -> void:
	_food_left -= delta
	if _food_left > 0.0:
		return
	_food_left = 0.5
	var net := e.net_rates()
	var ok := true
	for r in e.upkeep_per_worker:
		if e.resources.get_amount(r) < min_food or float(net.get(r, 0.0)) < float(e.upkeep_per_worker[r]) - 0.00001:
			ok = false
	_food_ok = ok


func can_arrive(e: Economy) -> bool:
	return bool(arrival_status(e).ok)


## Why no newcomer is on the way, or how long until the next one:
## {"ok": bool, "seconds": float (time to the next villager when ok), "reason":
## plain words ("" when ok)}. Same test as can_arrive, checked in the order a
## player meets the blockers: Houses (the usual one), then Food, then the
## city's impressiveness cap, then the welcome gate (impress.gd). The People
## panel shows this line (people_panel.gd).
func arrival_status(e: Economy) -> Dictionary:
	if e.population_capacity() - e.pop_used() < 1:
		return {"ok": false, "seconds": 0.0, "reason": "Build a House for a new villager"}
	if not _food_ok:
		return {"ok": false, "seconds": 0.0, "reason": "New villagers need more Food"}
	if pool >= cap:
		return {"ok": false, "seconds": 0.0, "reason": "The town is full: grow the map"}
	if not welcome:
		return {"ok": false, "seconds": 0.0, "reason": "Make the village more impressive for newcomers"}
	var left := (1.0 - arrive) * maxf(arrive_seconds, 0.01) / maxf(speed, 0.01)
	return {"ok": true, "seconds": left, "reason": ""}


func _tick_arrive(e: Economy, delta: float) -> void:
	if not can_arrive(e):
		return
	arrive += delta * speed / maxf(arrive_seconds, 0.01)
	if arrive >= 1.0:
		arrive = 0.0
		pool += 1
		_touch()
		arrived.emit()


func _tick_leave(e: Economy, delta: float) -> void:
	# Homeless: Houses are short.
	if pool > 0 and e.pop_used() > e.population_capacity():
		overcrowd += delta
		if overcrowd >= overcrowd_seconds:
			overcrowd = 0.0
			_remove_one("", "homeless")
	else:
		overcrowd = 0.0
	# Hungry: Food at 0 and nothing coming in.
	if pool > 0 and e.is_hungry() and float(e.net_rates().get(_food_id(e), 0.0)) <= 0.0:
		starve += delta
		if starve >= starve_after:
			starve = starve_after - starve_seconds
			_remove_one("", "hungry")
	else:
		starve = 0.0
	# Unhappy groups.
	for g in groups():
		if group_count(g) > 0 and float(mood.get(g, 100.0)) < unhappy_below:
			_unhappy[g] = float(_unhappy.get(g, 0.0)) + delta
			if _unhappy[g] >= unhappy_after:
				_unhappy[g] = unhappy_after - unhappy_seconds
				_remove_one(g, "unhappy")
		else:
			_unhappy[g] = 0.0


func _food_id(e: Economy) -> String:
	for r in e.upkeep_per_worker:
		return str(r)
	return "food"


## One villager leaves: from `group` if given, else idle first, then the job
## with the most people.
func _remove_one(group: String, reason: String) -> void:
	if pool <= 0:
		return
	var from := group
	if from == "":
		if idle() > 0:
			from = IDLE
		else:
			var most := -1
			for j in ids():
				if count(j) > most:
					most = count(j)
					from = j
	if from != IDLE:
		if count(from) <= 0:
			return
		assigned[from] = count(from) - 1
	elif idle() <= 0:
		return
	pool -= 1
	_touch()
	left.emit(reason)


# --- Save games ---------------------------------------------------------------

func save_state() -> Dictionary:
	return {"pool": pool, "assigned": assigned.duplicate(), "arrive": arrive,
		"overcrowd": overcrowd, "starve": starve, "founded": founded, "auto": auto.latch}


func load_state(s: Dictionary) -> void:
	pool = maxi(int(s.get("pool", 0)), 0)
	var a: Dictionary = s.get("assigned", {})
	for j in ids():
		assigned[j] = maxi(int(a.get(j, 0)), 0)
	_clamp_to_slots()
	# Never more working people than people.
	var over := employed() - pool
	for j in ids():
		if over <= 0:
			break
		var cut := mini(count(j), over)
		assigned[j] = count(j) - cut
		over -= cut
	arrive = clampf(float(s.get("arrive", 0.0)), 0.0, 1.0)
	overcrowd = maxf(float(s.get("overcrowd", 0.0)), 0.0)
	starve = float(s.get("starve", 0.0))
	founded = bool(s.get("founded", true))
	auto.set_latch(bool(s.get("auto", false)))   # a save without the key: OFF
	_unhappy.clear()
	_touch()


## An older save (no "jobs"): as many villagers as the old fixed workers and
## every slot filled, which is what the old economy did (at least the two start
## villagers once a Keep stands, so a village with no workplace yet can still
## staff its first Farm).
func load_default() -> void:
	pool = maxi(total_slots(), start_villagers if founded else 0)   # (founded: the Keep stands)
	arrive = 0.0
	overcrowd = 0.0
	starve = 0.0
	auto.set_latch(false)
	_unhappy.clear()
	fill_all()
