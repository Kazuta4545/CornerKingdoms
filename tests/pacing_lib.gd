extends RefCounted
## The pacing bot (docs/SETTLEMENTS_PLAN.md stage 6, the pacing half): plays a REAL New game the
## way a player does - every action goes through the game's own functions (try_place, enqueue,
## research.start, order_move / order_attack, the jobs / Always switch) and nothing is spawned,
## added or edited directly. Simulated time in 0.1 s steps with the real rules, as the other sims.
##
## A real New game: village mode (Village.forced = 1), trees (Trees.forced = 1), construction
## (Construction.forced = 1: a placement stands as a site and the builders build it), the wolf
## (Wolf.forced = 1, on its default job Free - the Den's panel is the player's, the bot leaves it
## alone), the Always switch starting ON as in a new game (AutoJobs.forced_start = 1), camps
## (camps.gd, placed by village mode) and the Ironjaw Clan's raids running (raids.gd), and the
## enemy level chosen at boot (Bots.set_level). The looks-only systems (day_night.gd,
## ambience.gd, wolf_fx.gd) stay off: a `-s` script turns them off by themselves.
##
## THE BOT'S PLAY RULES (good style; the cautious style's extra rules are 14-16):
##  1. Keep at the map's start tile (the nearest spot around it the rules allow, as a player drags
##     it to a valid tile). Then build in this order, one placement at a time, at most SITES_MAX
##     sites on the go: House, Farm, Storehouse, 2 Woodcutters, House, Farm, Quarry, Barracks,
##     House, Archery Range, then the economy ring in BUILD_ORDER (a Woodcutter goes where a grown
##     tree is in reach - one with no tree near makes nothing).
##  2. Nothing is built that the shop has not unlocked or the stock cannot pay for: the bot walks
##     BUILD_ORDER and takes the first step it can afford (a player building what they can). Once
##     the ring stands the town keeps growing with the land: a House whenever the population nears
##     its cap, and the economy buildings up to 3 + the land step.
##  2b. It answers the villagers' banner (desires.gd): a Pond when they want rest, a Market when a
##     Trader wants one, a House when someone wants a home - an unhappy town works at half speed
##     and its people leave.
##  3. Jobs: the Always switch (Auto, data/auto_jobs.json) hands every idle villager a job; the bot
##     only sets the builder crew - 1 builder with up to 4 villagers, 2 up to 8, 3 above that, and
##     a single one while Food is under FOOD_LOW or Wood under 10 (those villagers go back to work).
##  4. Non-stop training: every military building keeps one order queued (max 2) while the Food
##     stock is at least TRAIN_FOOD and Food is not falling, Shieldmen and Archers alternating as
##     the buildings allow - a player feeds the village first.
##  5. Research, in this order, one at a time, only what the stock pays for: Drill Yard (train
##     speed), Longbows, Better Farms, Masonry, Repair Crews, Veterans, Field Medics, Watchtowers,
##     Granary, Lookouts, then Stone Walls, Delving, Bulk Orders, Wide Banners.
##  6. The cave to fight: the LEFTMOST uncleared cave (caves get harder left to right on every
##     map), then the next; the army marches to 5 tiles in front of it and fights.
##  6b. A cave the army has stood at for CAVE_PATIENCE (5) minutes without clearing it is left for
##     another one (a choke of rock, water or the cave's own ground can refuse every route: a
##     player tries the other cave), and tried again CAVE_RETRY (15) minutes later.
##  7. The army attacks when it has ATTACK_BASE + ATTACK_PER_LAND x the land's growth step soldiers
##     (8, 10, 12 ...) and their average HP is at least HEAL_MIN_GOOD: a player who heals first.
##  8. It comes home at RETREAT_AT soldiers (3) if the cave is not cleared, and goes again when it
##     is strong enough; the soldiers trained while the army is away hold the town (a player rallies
##     at home instead of sending men one at a time). Nobody is spawned: the army is only what the
##     barracks trained.
##  9. Defence: from the first raid on, a garrison of a third of the army (4 to 10 soldiers) stands
##     at the Keep and fights with the game's own auto-defence (defend_radius); it never marches,
##     and it is never so big that the army left to attack falls short of rule 7's count.
##     The army only comes home when no soldier at all is left by the Keep and raiders are in the
##     town - a player leaving a holding party, and calling the field army back only when it fails.
## 10. Camps: the bot never attacks a camp on purpose - the army is for the caves, and a camp's
##     guards pay nothing toward the 5th expansion but cost soldiers. A camp that turns hostile is
##     fought by the home guard if its guards come at the town. Each camp's fate is reported.
## 11. A new land is taken on as it grows: the bot keeps clearing the leftmost uncleared cave of
##     whatever land stands, so growth is the trigger and the clock is the measure.
## 12. Stuck: 20 minutes of game time with no placement, no cave and no growth prints STUCK and
##     ends the run with exit code 1.
## 13. The report: a line every 5 minutes (time, land, villagers, soldiers, stock, buildings), one
##     per event (cave, land, raid, building lost, camp), a table per land, and the PACING line.
## Cautious style only:
## 14. The garrison is never smaller than GUARD_SIZE (3) soldiers, and it stands at the Keep from
##     the start (the good style raises it at the first raid).
## 15. Walls: from spare wood (stock over WALL_SPARE) once the Barracks stands, a 12-section ring
##     goes up 2 tiles round the Keep, one section per think.
## 16. No cave is attacked unless the attacking army is full (rule 7's count) AND every soldier of
##     it is healed (average HP 100%).

const VillageScript := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const ConstructionScript := preload("res://scripts/construction.gd")
const WolfScript := preload("res://scripts/wolf.gd")
const AutoJobsScript := preload("res://scripts/auto_jobs.gd")

const DT := 0.1                ## one step of the rules, as the other sims
const SETTINGS_PATH := "user://pacing_bot_settings.cfg"

## The bot's play rules' numbers (rules 1-16 above).
const THINK := 2.0             ## a decision this often (game seconds)
const SITES_MAX := 2           ## placements standing as sites at once
const TRAIN_FOOD := 20.0       ## no training below this Food stock (nor while Food falls)
const FOOD_LOW := 20.0         ## below this the builder crew drops to one and Farms come first
const ATTACK_BASE := 8         ## soldiers for the first cave ...
const ATTACK_PER_LAND := 2     ## ... and +2 per land the map grew
const HEAL_MIN_GOOD := 0.6     ## average HP the good style sets off with
const HEAL_MIN_MAN := 0.9      ## the cautious style waits for a healed army (90% of its HP)
const RETREAT_AT := 3          ## come home with this few soldiers (cave not cleared)
const GUARD_SIZE := 3          ## cautious: at least this many soldiers hold the Keep
const GUARD_SHARE := 3         ## good: a garrison of a third of the army ...
const GUARD_MIN := 4           ## ... at least this many ...
const GUARD_MAX := 10          ## ... and at most this many
const WALL_SPARE := 45.0       ## cautious: walls are built from Wood above this
const WALL_SECTIONS := 12
const CAVE_PATIENCE := 300.0   ## rule 6b: leave a cave the army cannot get into after this
const CAVE_RETRY := 900.0      ## ... and try it again this much later
const STUCK_AFTER := 1200.0    ## no progress for this long = STUCK
const LOG_EVERY := 300.0       ## a status line every 5 minutes
const BUILDER_MAX := 3

## The economy ring (rule 1): a step is wanted once per entry, in this order.
const BUILD_ORDER := ["keep", "house", "farm", "storehouse", "woodcutter", "woodcutter",
	"house", "farm", "quarry", "barracks", "house", "archery_range",
	"woodcutter", "house", "farm", "market", "quarry", "storehouse", "research",
	"house", "farm", "woodcutter", "house", "quarry", "farm", "house", "woodcutter",
	"house", "farm", "quarry", "house", "farm", "house", "woodcutter", "house",
	"farm", "quarry", "house", "house", "farm"]
## Rule 5: what is studied, in order.
const RESEARCH_ORDER := ["drill_yard", "longbows", "better_farms", "masonry", "repair_crews",
	"veterans", "field_medics", "watchtowers", "granary", "lookouts", "stone_walls",
	"delving", "bulk_orders", "wide_banners"]

var host                       ## the SceneTree (frames are awaited through it; no type: it is a MainLoop)
var main: Node
var style := "good"
var map_id := "ashfall_caldera"
var level := "intermediate"
var seed_value := 7
var cap := 10800.0             ## game seconds the run may take
var t := 0.0
var real_start := 0

## The log: one string per event, in order (the smoke suite compares two runs' lists).
var events: Array = []
var status: Array = []         ## the 5-minute lines
## Per land (growth step 0..5): when it was reached, when its caves were done, its caves, its
## terrain, soldiers trained and lost, raids sent and how many got into the town, buildings lost,
## the lowest Keep HP.
var rows: Dictionary = {}
## The army's standing order (rules 6-9, 16).
var phase := "build"           ## build | march | fight | defend | retreat
var cave: Dictionary = {}      ## the cave being fought
var stuck := false
var stuck_why := ""

var _land := 0                 ## growth.level of the row in hand
var _cleared: Dictionary = {}  ## cave id -> true
var _alive: Dictionary = {}    ## soldier uid -> true (to count the dead and the trained)
var _btypes: Dictionary = {}   ## building id -> type (to spot a lost building)
var _camps: Dictionary = {}    ## camp id -> "won" / "lost" / ""
var _camp_cells: Dictionary = {} ## cell -> true: a camp's piece (kept after an overrun)
var _reached_raid := false     ## the raid in the town has been announced
var _raiders_were := 0
var _sent := 0                 ## raids the clan has sent (faction_state.sent)
var _just_cleared := false     ## a cave just fell: let the growth trigger run on frames
var _next_think := 0.0
var _next_log := 0.0
var _last_progress := 0.0
var _guard: Dictionary = {}    ## soldier uid -> true (the garrison, rules 9 and 14)
var _marchers: Dictionary = {} ## soldier uid -> true (the soldiers that marched on the cave)
var _cave_since := 0.0         ## when the current cave was ordered
var _blocked: Dictionary = {}  ## cave id -> game time until which the bot tries another cave
var _wall_count := 0
var _train_side := 0           ## which kind of order the next training is
var _built_by_builders := false
var _cand: Array = []          ## free-first tile candidates near the Keep (_candidates)
var _cand_rev := -1           ## the map state _cand was made for


# --- Starting a game -------------------------------------------------------------

## A real New game on `cfg.map`, booted with the flags, a settings file (the enemy level) and a
## Main whose processing is off (like map_sim: only tick() moves the rules, so every run gives the
## same table). A coroutine: it waits two frames for the game to build itself.
func start(p_host, cfg: Dictionary) -> void:
	host = p_host
	map_id = str(cfg.get("map", map_id))
	style = str(cfg.get("style", style))
	level = str(cfg.get("level", level))
	seed_value = int(cfg.get("seed", seed_value))
	cap = float(cfg.get("cap", cap))
	# The settings file a new game boots with: the game's defaults, this run's enemy level.
	var s := SettingsStore.new(SETTINGS_PATH)
	s.bot = level
	s.window_rect = Rect2i(0, 0, 640, 360)   # so load_file finds the key (no missing-default error)
	s.save()
	SettingsStore.default_path = SETTINGS_PATH
	VillageScript.forced = 1
	TreesScript.forced = 1
	ConstructionScript.forced = 1
	WolfScript.forced = 1
	AutoJobsScript.forced_start = 1
	real_start = Time.get_ticks_msec()
	t = 0.0
	events.clear()
	status.clear()
	rows.clear()
	_cleared.clear()
	_alive.clear()
	_btypes.clear()
	_camps.clear()
	_camp_cells.clear()
	_guard.clear()
	_marchers.clear()
	_blocked.clear()
	stuck = false
	phase = "build"
	cave = {}
	MapCatalog.pending_new = map_id
	main = load("res://scenes/main.tscn").instantiate()
	main.process_mode = Node.PROCESS_MODE_DISABLED
	host.root.add_child(main)
	await host.process_frame
	await host.process_frame
	main.set_process(false)
	main.army.animate = false
	Bots.set_level(level)   # main._ready read the settings file; this is the same answer
	_open_row(0)
	_event("new game: %s (%s), %s style, seed %d" % [str(main.map_data.get("name", map_id)), level,
		style, seed_value])
	_keep()
	_watch()


func stop() -> void:
	if main != null and is_instance_valid(main):
		main.queue_free()
	main = null


## Hand the switches back to their automatic rule, so a suite that runs after this one sees the
## game it expects.
func restore_flags() -> void:
	VillageScript.forced = -1
	TreesScript.forced = -1
	ConstructionScript.forced = -1
	WolfScript.forced = -1
	AutoJobsScript.forced_start = -1


# --- The rules, one step at a time ----------------------------------------------

## One 0.1 s step of every real rule a played game runs (town.tick is main's own frame order;
## caves, army, raids, camps and research are the Nodes main lets process).
func tick() -> void:
	main.town.tick(DT)
	main.caves.tick(DT)
	main.army.step(DT)
	main.raids.tick(DT)
	if main.town.camps != null:
		main.town.camps.tick(DT)
	if main.research != null:
		main.research.tick(DT)
	t += DT


## Play until game time `until` (a coroutine: it waits frames when the growth trigger is pending).
func run_to(until: float) -> void:
	while t < until - 0.0001 and main != null:
		if main.town == null:
			stuck = true
			stuck_why = "the game did not build its town"
			return
		if t + DT > _next_think:
			_think()
			_next_think = t + THINK
		tick()
		_watch()
		if _just_cleared:
			_just_cleared = false
			await host.process_frame   # the growth trigger is a deferred call (map_growth.gd)
			await host.process_frame
			_watch()
		if _is_stuck():
			stuck = true
			return


func _is_stuck() -> bool:
	if t - _last_progress <= STUCK_AFTER:
		return false
	stuck_why = "nothing placed, no cave cleared and no growth for %d minutes at land %d (%d villagers, %d soldiers, %s)" % [
		int(STUCK_AFTER / 60.0), _land, _villagers(), _soldiers(), main.economy.stock_text()]
	return true


# --- The Keep -------------------------------------------------------------------

## The Keep at the map's start tile, or the nearest spot round it the rules allow ("Too close to a
## cave" / "Too close to a camp": a player drags the Keep to a valid tile).
func _keep() -> void:
	var st: Array = main.map_data.get("start_camera_tile", [main.model.width / 2, main.model.height / 2])
	var c := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	var type: Dictionary = main.territory.keep_type()
	for r in 10:
		for o in _ring(c, r):
			if main.economy.try_place(type, o) == "":
				_event("Keep at %s (the start tile is %s)" % [str(o), str(c)])
				_last_progress = t
				return
	_event("Keep could NOT be placed round the start tile %s" % str(c))


## Origins `r` tiles (Chebyshev) round `c`, nearest first.
func _ring(c: Vector2i, r: int) -> Array:
	var out: Array = []
	for y in range(c.y - r, c.y + r + 1):
		for x in range(c.x - r, c.x + r + 1):
			if maxi(absi(x - c.x), absi(y - c.y)) == r and main.model.in_bounds(Vector2i(x, y)):
				out.append(Vector2i(x, y))
	out.sort_custom(func(a, b): return Vector2(a).distance_to(Vector2(c)) < Vector2(b).distance_to(Vector2(c)))
	return out


# --- Thinking -------------------------------------------------------------------

func _think() -> void:
	_builders()
	_build()
	_train()
	_research()
	if style == "cautious":
		_walls()
	_army()
	_scan_buildings()
	_camps_report()
	_keep_hp()
	if t >= _next_log:
		_next_log = t + LOG_EVERY
		_status_line()


## Rule 3: the builder crew follows the villager pool - and shrinks to one while the town is
## hungry or out of Wood (a player does not leave four villagers holding a trowel when the larder
## is empty; those villagers go back to the Farms).
func _builders() -> void:
	if main.town.construction == null or main.economy.jobs == null:
		return
	var pool := int(main.economy.jobs.pool)
	var want := clampi(1 + pool / 4, 1, BUILDER_MAX)
	if float(main.economy.resources.get_amount("food")) < FOOD_LOW \
			or float(main.economy.resources.get_amount("wood")) < 10.0:
		want = 1
	if int(main.town.construction.wanted) != want:
		main.town.set_builders_wanted(want)


## Rules 1-2: the first step of BUILD_ORDER short of its count that the stock pays for.
func _build() -> void:
	if main.town.construction == null or main.town.construction.count() >= SITES_MAX:
		return
	for step in _next_steps():
		var type_id := str(step.type)
		var type: Dictionary = main.catalog.get_type(type_id)
		if type.is_empty() or not _unlocked(type_id):
			continue
		if not main.economy.resources.can_afford(main.economy.cost_of(type)):
			continue   # the stock cannot pay for it yet: a player waits for it
		var at := _spot_for(type)
		if at.x < 0:
			continue
		if main.economy.try_place(type, at) == "":
			_event("place %s at %s (%d of %d)" % [type_id, str(at), int(step.have) + 1, int(step.want)])
			_last_progress = t
			return


## The steps of BUILD_ORDER still short of their count: [{type, want, have}]. Once the whole ring
## stands, the town keeps growing with the land (rule 1's tail): a House whenever the population is
## close to its cap, and the economy buildings up to 3 + the land step.
func _next_steps() -> Array:
	var out: Array = []
	var want := {}
	for type_id in BUILD_ORDER:
		want[type_id] = int(want.get(type_id, 0)) + 1
		var have := _count(str(type_id))
		if have < int(want[type_id]):
			out.append({"type": str(type_id), "want": int(want[type_id]), "have": have})
	# The villagers' banner (desires.gd): a Pond when they want rest, a Market when a Trader wants
	# one, a House when someone wants a home. A player answers it - an unhappy town works at half
	# speed and its people leave (data/desires.json, jobs.gd).
	if main.town.desires != null:
		var wishes: Array = []
		for g in main.town.desires.group_ids:
			for id in main.town.desires.unmet(str(g)):
				match str(id):
					"rest":
						if not wishes.has("pond"):
							wishes.append("pond")
					"market":
						if not wishes.has("market"):
							wishes.append("market")
					"shelter":
						if not wishes.has("house"):
							wishes.append("house")
		for type_id in wishes:
			out.append({"type": str(type_id), "want": _count(str(type_id)) + 1, "have": _count(str(type_id))})
	if out.is_empty():
		var room := int(main.economy.population_capacity()) - int(main.economy.pop_used())
		var tail: Array = []
		var food := float(main.economy.resources.get_amount("food"))
		if food < FOOD_LOW * 3.0 and float(main.economy.net_rates().get("food", 0.0)) < 1.0:
			tail.append("farm")   # the larder comes before anything else
		if room < 4:
			tail.append("house")
		if _count("barracks") < 1 + _land / 2:
			tail.append("barracks")
		if _count("archery_range") < 1 + _land / 2:
			tail.append("archery_range")
		if _count("farm") < 3 + _land:
			tail.append("farm")
		if _count("woodcutter") < 3 + _land / 2:
			tail.append("woodcutter")
		if _count("quarry") < 2 + _land / 2:
			tail.append("quarry")
		if _count("storehouse") < 2 + _land / 3:
			tail.append("storehouse")
		for type_id in tail:
			out.append({"type": str(type_id), "want": _count(str(type_id)) + 1, "have": _count(str(type_id))})
	return out


## `type_id` standing or going up as a site.
func _count(type_id: String) -> int:
	var n := int(main.catalog.count_built(main.model, type_id))
	if main.town.construction != null:
		n += int(main.town.construction.count_target(type_id))
	return n


func _unlocked(type_id: String) -> bool:
	if main.village == null:
		return true
	return bool(main.village.shop.is_unlocked(main.town, type_id))


## Best spot for `type` near the Keep (Vector2i(-1,-1) = none): inside the influence rules, nothing
## but grass within one tile round the footprint (paths stay open), and for a Woodcutter a grown
## tree in reach. The nearest free tile to the Keep that fits wins (a player building next to what
## they have). The candidate list is kept until the map's buildings change.
func _spot_for(type: Dictionary) -> Vector2i:
	var keep_id: int = main.territory.keep_id()
	if keep_id == GridModel.NO_BUILDING:
		return Vector2i(-1, -1)
	var k: Dictionary = main.model.get_building(keep_id)
	var kc := Vector2(k.origin) + Vector2(k.size) / 2.0
	var size: Vector2i = type.size
	var seen := 0
	for o in _candidates(kc):
		seen += 1
		if seen > 900:   # the town is compact: past the first 900 free tiles nothing fits
			break
		if (Vector2(o) + Vector2(size) / 2.0).distance_to(kc) < 3.0:
			continue
		if not _roomy(o, size):
			continue
		if str(type.get("needs_source", "")) == "tree" and main.town.trees != null \
				and not main.town.trees.has_source({"origin": o, "size": size}):
			continue
		if main.territory.check(type, o) != "":
			continue
		return o
	return Vector2i(-1, -1)


## Every tile of the land, nearest to `kc` first (rebuilt when the buildings change).
func _candidates(kc: Vector2) -> Array:
	var rev: int = int(main.model.occupied_count()) + int(main.model.bounds.size.x) * 1000
	if rev == _cand_rev and not _cand.is_empty():
		return _cand
	_cand_rev = rev
	_cand = []
	var b: Rect2i = main.model.bounds
	for y in range(b.position.y, b.end.y):
		for x in range(b.position.x, b.end.x):
			_cand.append(Vector2i(x, y))
	_cand.sort_custom(func(a, b2): return Vector2(a).distance_to(kc) < Vector2(b2).distance_to(kc))
	return _cand


## Nothing but free grass within one tile round the footprint (its own tiles free too).
func _roomy(origin: Vector2i, size: Vector2i) -> bool:
	for y in range(origin.y - 1, origin.y + size.y + 1):
		for x in range(origin.x - 1, origin.x + size.x + 1):
			var c := Vector2i(x, y)
			if x >= origin.x and y >= origin.y and x < origin.x + size.x and y < origin.y + size.y:
				if not main.model.is_free(c):
					return false
			elif main.model.in_bounds(c) and main.model.building_at(c) != GridModel.NO_BUILDING:
				return false
	return true


## Rule 4: every military building keeps up to two orders queued while Food allows - and not at
## all while the town is eating into its stock (a player feeds the village first).
func _train() -> void:
	if float(main.economy.resources.get_amount("food")) < TRAIN_FOOD:
		return
	if float(main.economy.net_rates().get("food", 0.0)) < 0.0:
		return
	var all: Dictionary = main.model.get_all_buildings()
	var ids: Array = all.keys()
	ids.sort()
	for id in ids:
		var type: Dictionary = main.catalog.get_type(str(all[id].type))
		var trains: Array = type.get("trains", [])
		if trains.is_empty() or main.barracks.queue_of(int(id)).size() >= 2:
			continue
		var party := str(trains[_train_side % trains.size()])
		if main.barracks.can_train(int(id), party) != "":
			continue
		if main.barracks.enqueue(int(id), party) == "":
			_train_side += 1


## Rule 5: the next tech from RESEARCH_ORDER the stock pays for.
func _research() -> void:
	if main.research == null or not main.research.has_building():
		return
	if str(main.research.current) != "":
		return
	for id in RESEARCH_ORDER:
		if main.research.done.has(str(id)):
			continue
		if main.research.start(str(id)) == "":
			_event("study %s" % str(main.research.tech(str(id)).get("name", id)))
			return


## Rule 15: the cautious style's wall ring, one section per think, from spare Wood.
func _walls() -> void:
	if _wall_count >= WALL_SECTIONS:
		return
	var keep_id: int = main.territory.keep_id()
	if keep_id == GridModel.NO_BUILDING:
		return
	if int(main.catalog.count_built(main.model, "barracks")) < 1:
		return
	if float(main.economy.resources.get_amount("wood")) < WALL_SPARE:
		return
	var k: Dictionary = main.model.get_building(keep_id)
	var origin: Vector2i = k.origin
	var size: Vector2i = k.size
	var ring: Array = []
	for dx in range(-2, size.x + 2):   # the rows 2 above and 2 below
		ring.append(Vector2i(origin.x + dx, origin.y - 2))
		ring.append(Vector2i(origin.x + dx, origin.y + size.y + 1))
	for dy in range(-1, size.y + 1):  # the columns 2 left and 2 right
		ring.append(Vector2i(origin.x - 2, origin.y + dy))
		ring.append(Vector2i(origin.x + size.x + 1, origin.y + dy))
	var type: Dictionary = main.catalog.get_type("wall")
	for c in ring:
		if main.economy.try_place(type, c) == "":
			_wall_count += 1
			_event("wall %d/%d at %s" % [_wall_count, WALL_SECTIONS, str(c)])
			_last_progress = t
			return


# --- The army (rules 6-9, 14, 16) ------------------------------------------------

func _army() -> void:
	_pick_guard()
	_post_guard()
	var army = main.army
	var raiders: Array = main.raids.raiders()
	var keep_c := _keep_centre()
	# Rule 9: nobody is left at the Keep and raiders are in the town - then the army comes home.
	# (The garrison is refilled from whoever is nearest, so its size alone never shows it fell:
	# what counts is that no soldier at all stands by the Keep.)
	if not raiders.is_empty() and phase != "defend" and _away(keep_c) \
			and _defenders(keep_c) <= 1 and _raiders_near(raiders, keep_c):
		phase = "defend"
		_event("the garrison is down: the army comes home")
		army.order_move(army.soldiers(), _post())
		return
	if phase == "defend":
		if not raiders.is_empty():
			return
		phase = "build"
		cave = {}
		_marchers.clear()
	if not cave.is_empty() and bool(cave.cleared):
		cave = {}
		phase = "build"
		_marchers.clear()
	# Rule 6b: a cave the army has stood at for CAVE_PATIENCE minutes without clearing it is
	# left for another one (rock, water and a one-tile choke refused every route there: a player
	# tries the other cave instead of waiting for ever), and tried again CAVE_RETRY later.
	if phase in ["march", "fight"] and t - _cave_since > CAVE_PATIENCE and _next_cave() != {}:
		_blocked[str(cave.id)] = t + CAVE_RETRY
		_event("no way in to %s after %d minutes: leaving it for now" % [str(cave.name),
			int(CAVE_PATIENCE / 60.0)])
		phase = "retreat"
		army.order_move(main.army.soldiers().filter(func(u): return _marchers.has(int(u.uid))), _post())
	match phase:
		"build":
			var next := _next_cave()
			if next.is_empty() or not _ready():
				return
			cave = next
			_cave_since = t
			phase = "march"
			_marchers = {}
			for u in _force():
				_marchers[int(u.uid)] = true
			_event("march on %s with %d soldiers (%d waves, enemies x%.1f)" % [str(cave.name),
				_marchers.size(), cave.waves.size(), float(cave.get("mult", 1.0))])
			army.order_move(_force(), _approach(cave, keep_c))
		"march":
			if not _marching():
				phase = "fight"
		"fight":
			# Only the soldiers that marched fight; a soldier trained meanwhile holds the town
			# until the next march (a player rallies at home, they do not send men one by one).
			var foes: Array = army.enemies().filter(func(o): return str(o.get("cave", "")) == str(cave.id))
			var left := 0
			for u in army.soldiers():
				if not _marchers.has(int(u.uid)):
					continue
				left += 1
				if str(u.order) == "idle":
					var near := _nearest(foes, u)
					if not near.is_empty():
						army.order_attack([u], near)
			if left <= RETREAT_AT:
				phase = "retreat"
				_event("retreat from %s (%d soldiers left)" % [str(cave.name), left])
				army.order_move(main.army.soldiers().filter(func(u): return _marchers.has(int(u.uid))), _post())
		"retreat":
			if not _marching():
				phase = "build"
				cave = {}
				_marchers.clear()


## Rule 7 (and 16): the attacking army, by its count and its health.
func _ready() -> bool:
	var force: Array = _force()
	var need := ATTACK_BASE + ATTACK_PER_LAND * _land
	if force.size() < need:
		return false
	var heal := HEAL_MIN_MAN if style == "cautious" else HEAL_MIN_GOOD
	return _health(force) >= heal - 0.0001


## Average HP share of `list`.
func _health(list: Array) -> float:
	if list.is_empty():
		return 0.0
	var hp := 0.0
	var max_hp := 0.0
	for u in list:
		hp += float(u.hp)
		max_hp += float(u.max_hp)
	return hp / maxf(max_hp, 1.0)


## The soldiers that may leave the town (rule 14: the cautious style's home guard stays).
func _force() -> Array:
	return main.army.soldiers().filter(func(u): return not _guard.has(int(u.uid)))


## Rules 9 and 14: how many soldiers hold the Keep, and who they are (the ones nearest it),
## replaced as they die. The good style raises the garrison at the first raid; the cautious style
## holds the Keep from the start and never fewer than GUARD_SIZE.
func _pick_guard() -> void:
	var want := 0
	if style == "cautious":
		want = GUARD_SIZE
	if int(main.raids.faction_state.get("sent", 0)) > 0:
		want = maxi(want, clampi(_soldiers() / GUARD_SHARE, GUARD_MIN, GUARD_MAX))
	# Never hold back the men the next cave needs: with the garrison counted the army would sit
	# at home for ever, too small to attack and too proud to leave (a player takes the garrison
	# with them). A garrison of GUARD_SIZE always stays.
	var need := ATTACK_BASE + ATTACK_PER_LAND * _land
	want = mini(want, maxi(GUARD_SIZE if style == "cautious" else 0, _soldiers() - need))
	var alive: Dictionary = {}
	for u in main.army.soldiers():
		if _guard.has(int(u.uid)):
			alive[int(u.uid)] = true
	var kept: Dictionary = {}
	for uid in alive:
		if kept.size() >= want:
			break
		kept[uid] = true
	_guard = kept
	if _guard.size() >= want:
		return
	var kc := _keep_centre()
	var pool: Array = main.army.soldiers().filter(func(u): return not _guard.has(int(u.uid)))
	pool.sort_custom(func(a, b): return Vector2(a.pos / 16.0).distance_to(kc) < Vector2(b.pos / 16.0).distance_to(kc))
	for u in pool.slice(0, want - _guard.size()):
		_guard[int(u.uid)] = true


## Rules 9 and 14: the garrison stands at its post (a soldier newly given the job walks there).
func _post_guard() -> void:
	if _guard.is_empty():
		return
	var post := Vector2(_post())
	var to_move: Array = []
	for u in main.army.soldiers():
		if _guard.has(int(u.uid)) and str(u.order) == "idle" and Vector2(u.pos / 16.0).distance_to(post) > 5.0:
			to_move.append(u)
	if not to_move.is_empty():
		main.army.order_move(to_move, _post())


## Rule 6: the leftmost uncleared cave (the easiest; then the next), skipping the ones rule 6b
## has given up on - unless every one left is skipped, then the nearest to try again.
func _next_cave() -> Dictionary:
	var best: Dictionary = {}
	var fallback: Dictionary = {}
	var fallback_until := INF
	for c in main.caves.caves:
		if bool(c.cleared):
			continue
		var until := float(_blocked.get(str(c.id), -1.0))
		if until > t:
			if until < fallback_until:
				fallback_until = until
				fallback = c
			continue
		if best.is_empty() or float(c.center.x) < float(best.center.x):
			best = c
	return best if not best.is_empty() else fallback


## A tile in front of cave `c` the army can really walk to (rock, water and the cave itself
## refuse routes; a player walks round, and a soldier ordered to an unreachable tile re-plans
## every tick). Tries the town's side first, then a ring round the cave.
func _approach(c: Dictionary, from_c: Vector2) -> Vector2i:
	var force: Array = _force()
	var tries: Array = [_in_front(c, from_c)]
	for radius in [5, 7, 9]:
		for k in 8:
			var a := TAU * k / 8.0
			tries.append(Vector2i((c.center + Vector2(cos(a), sin(a)) * radius).round()))
	if force.is_empty():
		return _in_front(c, from_c)
	for dest in tries:
		if main.model.in_bounds(dest) and main.army.can_reach(force[0], dest):
			return dest
	_event("no reachable way to %s: marching at the front tile anyway" % str(c.name))
	return _in_front(c, from_c)


## A marching tile 5 tiles in front of cave `c`, on the town's side of it.
func _in_front(c: Dictionary, from_c: Vector2) -> Vector2i:
	var dir: Vector2 = (from_c - c.center).normalized() if from_c.distance_to(c.center) > 0.1 else Vector2.DOWN
	return Vector2i((c.center + dir * 5.0).round())


## The tile the army gathers on: below the Keep (a player's mustering ground).
func _post() -> Vector2i:
	var keep_id: int = main.territory.keep_id()
	if keep_id == GridModel.NO_BUILDING:
		return main.model.bounds.get_center()
	var k: Dictionary = main.model.get_building(keep_id)
	return Vector2i(int(k.origin.x) + 1, int(k.origin.y) + int(k.size.y) + 2)


func _keep_centre() -> Vector2:
	var keep_id: int = main.territory.keep_id()
	if keep_id == GridModel.NO_BUILDING:
		return Vector2(main.model.bounds.get_center())
	var k: Dictionary = main.model.get_building(keep_id)
	return Vector2(k.origin) + Vector2(k.size) / 2.0


## Soldiers of the town standing within 14 tiles of the Keep (the garrison, in practice).
func _defenders(keep_c: Vector2) -> int:
	var n := 0
	for u in main.army.soldiers():
		if Vector2(u.pos / 16.0).distance_to(keep_c) <= 14.0:
			n += 1
	return n


## True when a raider stands within 12 tiles of the Keep.
func _raiders_near(raiders: Array, keep_c: Vector2) -> bool:
	for r in raiders:
		if Vector2(r.pos / 16.0).distance_to(keep_c) <= 12.0:
			return true
	return false


## True while a soldier of the force stands more than 14 tiles from the Keep.
func _away(keep_c: Vector2) -> bool:
	for u in _force():
		if Vector2(u.pos / 16.0).distance_to(keep_c) > 14.0:
			return true
	return false


## True while a soldier of the march is still walking.
func _marching() -> bool:
	var army = main.army
	for u in army.soldiers():
		if _marchers.has(int(u.uid)) and army.is_moving(u):
			return true
	return false


func _nearest(list: Array, u: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	for o in list:
		var d: float = o.pos.distance_to(u.pos)
		if d < best_d:
			best_d = d
			best = o
	return best


func _soldiers() -> int:
	return main.army.soldier_count()


func _villagers() -> int:
	return int(main.economy.jobs.pool) if main.economy.jobs != null else 0


# --- Watching what happened ------------------------------------------------------

## Every tick: caves cleared, the land growing, soldiers trained and lost, raids. Cheap (the lists
## are small) and signal-free, so the log is in the game's own order and two runs can be compared.
func _watch() -> void:
	if main == null:
		return
	for c in main.caves.caves:
		if bool(c.cleared) and not _cleared.has(str(c.id)):
			_cleared[str(c.id)] = true
			_just_cleared = true
			_last_progress = t
			_row().caves = int(_row().caves) + 1
			_event("cave cleared: %s (+%s)" % [str(c.name), main.economy.amounts_text(c.paid)])
	if int(main.growth.level) != _land:
		var was: int = _land
		_row().cleared = t
		_land = int(main.growth.level)
		_open_row(_land)
		_last_progress = t
		_event("land grown %d -> %d: %dx%d (enemies x%.1f)" % [was, _land,
			main.model.bounds.size.x, main.model.bounds.size.y, main.growth.mult_for(_land)])
	# The army: a uid that was not there is one the barracks trained, one that is gone is lost.
	var now: Dictionary = {}
	for u in main.army.soldiers():
		now[int(u.uid)] = true
		if not _alive.has(int(u.uid)):
			_row().trained = int(_row().trained) + 1
	for uid in _alive:
		if not now.has(int(uid)):
			_row().lost = int(_row().lost) + 1
	_alive = now
	# Raids: the clan sends, and the raiders being gone.
	if int(main.raids.faction_state.get("sent", 0)) != _sent:
		_sent = int(main.raids.faction_state.get("sent", 0))
		_row().raids = int(_row().raids) + 1
		_event("raid arrived: %d raiders from the %s" % [int(main.raids._faction_party_size_sent),
			str(main.raids.faction_state.get("name", "Ironjaw Clan"))])
	var raiders: Array = main.raids.raiders()
	if _raiders_were > 0 and raiders.is_empty():
		_event("raid beaten (no raiders left)")
		_reached_raid = false
	_raiders_were = raiders.size()
	if not raiders.is_empty() and not _reached_raid:
		var kc := _keep_centre()
		for r in raiders:
			if Vector2(r.pos / 16.0).distance_to(kc) <= 10.0:
				_reached_raid = true
				_row().into = int(_row().into) + 1
				_event("raid reached the town (%d raiders by the Keep)" % raiders.size())
				break


## Every think: a building of the town that vanished (a site becoming its building is not a loss,
## and neither is a camp's piece going with an overrun camp - that is not the player's).
func _scan_buildings() -> void:
	var now: Dictionary = main.model.get_all_buildings()
	# The camps' pieces, by cell. A camp erases its own `built` list when it is overrun, so the
	# cells are kept here once seen (nothing else is ever built on camp land).
	if main.town.camps != null:
		for c in main.town.camps.camps:
			for p in c.get("built", []):
				_camp_cells[Vector2i(p.get("cell", Vector2i(-9999, -9999)))] = true
	for id in _btypes:
		if now.has(int(id)):
			continue
		var was: Dictionary = _btypes[id]
		if str(was.type) == ConstructionScript.SITE_TYPE or bool(was.camp):
			continue
		_row().lost_buildings = int(_row().lost_buildings) + 1
		_event("building lost: %s at %s" % [str(main.catalog.get_type(str(was.type)).get("name", was.type)),
			str(was.origin)])
	_btypes.clear()
	for id in now:
		var origin: Vector2i = now[id].origin
		_btypes[int(id)] = {"type": str(now[id].type), "origin": origin,
			"camp": bool(_camp_cells.get(origin, false))}
	if not _built_by_builders:
		for id in _btypes:   # construction is on: a House standing is a House the builders built
			var type := str(_btypes[id].type)
			if type != ConstructionScript.SITE_TYPE and type != "keep" and type != "road" \
					and type != "wall" and type != "stone_wall" and type != "gate" \
					and not bool(_btypes[id].camp):
				_built_by_builders = true
				break


## The town's own buildings (not the camps' pieces).
func _town_count() -> int:
	var n := 0
	for id in main.model.get_all_buildings():
		if not _camp_cells.has(Vector2i(main.model.get_all_buildings()[id].origin)):
			n += 1
	return n


## Every think: a camp won or overrun (the report names each one's fate).
func _camps_report() -> void:
	if main.town.camps == null:
		return
	for c in main.town.camps.camps:
		var state := "won" if bool(c.won) else ("lost" if bool(c.get("lost", false)) else "")
		if state != str(_camps.get(str(c.id), "")):
			_camps[str(c.id)] = state
			if state == "won":
				_event("camp won: %s" % str(c.name))
			elif state == "lost":
				_event("camp overrun: %s" % str(c.name))


func _keep_hp() -> void:
	var keep_id: int = main.territory.keep_id()
	if keep_id == GridModel.NO_BUILDING:
		return
	var hp := int(main.building_hp.hp_of(keep_id))
	if int(_row().keep_low) < 0 or hp < int(_row().keep_low):
		_row().keep_low = hp


func _row() -> Dictionary:
	return rows[_land] if rows.has(_land) else _open_row(_land)


func _open_row(land: int) -> Dictionary:
	var size := Vector2i(48, 64)
	if main != null and is_instance_valid(main):
		size = main.model.bounds.size
	var r := {"land": land, "reached": t, "cleared": -1.0, "caves": 0, "trained": 0, "lost": 0,
		"raids": 0, "into": 0, "lost_buildings": 0, "keep_low": -1, "size": size}
	rows[land] = r
	return r


func _event(text: String) -> void:
	events.append("%s  %s" % [_clock(), text])


func _status_line() -> void:
	status.append("%s  land %d  %dx%d  villagers %d  soldiers %d  buildings %d  impress %d  %s" % [
		_clock(), _land, main.model.bounds.size.x, main.model.bounds.size.y, _villagers(), _soldiers(),
		_town_count(),
		floori(main.town.impress.value()) if main.town.impress != null else 0,
		main.economy.stock_text()])


func _clock() -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]


# --- The report ------------------------------------------------------------------

## What the smoke suite reads.
func summary() -> Dictionary:
	var count := func(id: String) -> int: return int(main.catalog.count_built(main.model, id))
	return {"keep": count.call("keep"), "house": count.call("house"), "storehouse": count.call("storehouse"),
		"construction_on": main.town.construction != null, "builders_built": _built_by_builders,
		"villagers": _villagers(), "soldiers": _soldiers(),
		"buildings": _town_count(),
		"unfinished": int(main.town.construction.count()) if main.town.construction != null else 0,
		"events": events, "t": t, "land": _land, "stuck": stuck}


## The whole log: the status lines and the events in game-time order, then the table per land,
## then the camps, the PACING line and the real time the run took.
func report() -> void:
	print("")
	print("PACING BOT  %s  (%s style, %s, seed %d)" % [str(main.map_data.get("name", map_id)), style,
		level, seed_value])
	print("")
	var keyed: Array = []
	for i in events.size():
		keyed.append({"t": _stamp(str(events[i])), "i": i, "s": str(events[i])})
	for i in status.size():
		keyed.append({"t": _stamp(str(status[i])), "i": -1, "s": "      " + str(status[i])})
	keyed.sort_custom(_line_before)
	for k in keyed:
		print(k.s)
	print("")
	print("| Land | Reached | Cleared in | Caves | Terrain | Soldiers trained | Lost | Raids | Into the town | Buildings lost | Lowest Keep HP |")
	print("|---|---|---|---|---|---|---|---|---|---|---|")
	var keys := rows.keys()
	keys.sort()
	for k in keys:
		var r: Dictionary = rows[k]
		var took := "-"
		if float(r.cleared) >= 0.0:
			var d := float(r.cleared) - float(r.reached)
			took = "%d:%02d" % [int(d) / 60, int(d) % 60]
		print("| %d | %s | %s | %d | %dx%d | %d | %d | %d | %d | %d | %s |" % [int(k), _fmt(r.reached),
			took, int(r.caves), r.size.x, r.size.y, int(r.trained), int(r.lost), int(r.raids), int(r.into),
			int(r.lost_buildings), "-" if int(r.keep_low) < 0 else str(int(r.keep_low))])
	if main.town.camps != null and not main.town.camps.camps.is_empty():
		var parts: Array = []
		for c in main.town.camps.camps:
			var st := "won" if bool(c.won) else ("overrun" if bool(c.get("lost", false)) else "untouched")
			parts.append("%s (%s)" % [str(c.name), st])
		print("camps: ", ", ".join(parts))
	print("soldiers trained %d, lost %d; villager pool %d; buildings %d; sites %d" % [_trained(), _lost(),
		_villagers(), _town_count(),
		int(main.town.construction.count()) if main.town.construction != null else 0])
	var real := (Time.get_ticks_msec() - real_start) / 1000.0
	if stuck:
		print("STUCK: %s" % stuck_why)
	if _land >= 5:
		print("PACING: 5th expansion at %s (%s, %s, %s)" % [_clock(), style, map_id, level])
	elif stuck:
		print("PACING: not reached by the cap; stuck at land %d, %s" % [_land, stuck_why])
	else:
		print("PACING: not reached by the cap; stuck at land %d, the cap (%d min)" % [_land, int(cap / 60.0)])
	print("real time: %.1f s of wall clock for %s of game time" % [real, _clock()])


## The report's order: by game time, then the events in the order they happened (a 5-minute line
## comes before the events of its own minute).
func _line_before(a: Dictionary, b: Dictionary) -> bool:
	if float(a.t) != float(b.t):
		return float(a.t) < float(b.t)
	return int(a.i) < int(b.i)


func _fmt(seconds) -> String:
	return "%d:%02d" % [int(seconds) / 60, int(seconds) % 60]


func _stamp(line: String) -> float:
	var head := line.strip_edges().split(" ")[0]
	var parts := head.split(":")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return 0.0
	return float(int(parts[0]) * 60 + int(parts[1]))


func _trained() -> int:
	var n := 0
	for k in rows:
		n += int(rows[k].trained)
	return n


func _lost() -> int:
	var n := 0
	for k in rows:
		n += int(rows[k].lost)
	return n
