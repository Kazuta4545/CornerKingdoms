extends SceneTree
## Impressiveness over a normal opening, in village mode, in simulated time
## (0.1 s steps, all real game rules): the balance_sim opening (Keep, Houses,
## Storehouse, Woodcutters, Farm, Quarry, Barracks, six soldiers, the leftmost
## (easiest) cave cleared) followed by what a player does next (Research hall, Masonry,
## Market, more Houses, a second Farm), idle villagers being given jobs (see
## below). Prints a line every 30 s and when something happens:
##   godot --headless --path . -s res://tests/impress_sim.gd
## Fails unless the first level (Noticed) comes between 5:00 and 8:00 and the
## villager pool grows past the level-0 cap only after that.
## Who gives the idle villagers jobs (the real Auto, scripts/auto_jobs.gd):
##   (default)  Auto pressed every tick, and the player's hunger fix: when Food
##              is short, a Farmer slot is free and nobody is idle, the player
##              moves one villager to the Farm (Auto itself never takes anybody
##              off a job)
##   -- --pure   Auto only, no hunger fix (shows what "never removes" costs)
##   -- --latch  the Always switch (at most one fill per 3 s) + the hunger fix
##   -- --hand   the old policy (hunger fix, then every idle villager takes the first free slot)
##   -- --hold   (with any of the above) turns on Auto's hold_back_when_food_short
##               for this run only (data/auto_jobs.json keeps it OFF)
##   -- --weather=off|natural|rain|fog|storm|snow (Dusk A-weather; off = today)

const DT := 0.1
const LIMIT := 720.0
const FIRST_MIN := 300.0
const FIRST_MAX := 480.0

var policy := "auto"
var hold := false   ## -- --hold: Auto keeps villagers back while Food is short (flag test)
var weather_mode := "off"   ## --weather=off|natural|rain|fog|storm|snow (Dusk A-weather)

var main: Node
var t := 0.0
var next_line := 0.0
var level_at: Array = []     ## time each level was first reached
var last_level := 0
var over_cap_early := false   ## pool bigger than the level-0 cap before level 1


func line(text: String) -> void:
	var im: Impress = main.town.impress
	var j: Jobs = main.economy.jobs
	print("%4d s  (%d:%02d)  Imp %5.1f = standing %5.1f + bonus %5.1f  %-9s  villagers %2d (idle %d, cap %s)  mood %3d  food %+.2f/s  [%s]  %s" % [
		int(t), int(t) / 60, int(t) % 60, im.value(), im.standing(), im.bonus, im.level_name(), j.pool, j.idle(),
		str(j.cap) if j.cap < 1000000 else "-", int(j.mean_mood()), float(main.economy.net_rates().get("food", 0.0)), main.economy.stock_text(), text])


func tick() -> void:
	main.town.tick(DT)
	main.caves.tick(DT)
	main.army.step(DT)
	main.research.tick(DT)
	_weather_tick(DT)
	var j: Jobs = main.economy.jobs
	if policy != "pure":
		# The player's hunger fix (a player who sees "Food short" moves someone to a Farm).
		if float(main.economy.net_rates().get("food", 0.0)) < 0.0 and j.can_add("farmer") != "" and j.slots("farmer") > j.count("farmer"):
			for g in ["trader", "miner", "woodcutter"]:
				if j.remove(g):
					break
	if policy == "hand":
		if j.idle() > 0:
			for id in j.ids():
				while j.can_add(id) == "":
					j.add(id)
	elif policy != "latch" and j.idle() > 0:
		j.auto.run(main.economy)   # (policy "latch": the Always switch runs inside town.tick)
	t += DT
	var im: Impress = main.town.impress
	if level_at.is_empty() and j.pool > int(im.levels[0].villager_cap):
		over_cap_early = true
	if im.level != last_level:
		if im.level > last_level:
			level_at.append(t)
		last_level = im.level
		line("-> reached %s" % im.level_name())
	if t >= next_line:
		next_line += 30.0
		line("")


## The cave the first army fights: the LEFTMOST one (smallest x; ties go to the
## nearer). Caves get harder left to right on every map (test_maps checks it), so
## this is the easy first fight the game means. Jamie, 2026-12-13: "Yes, leftmost
## cave" (it was the nearest, a 3-wave cave on meadow and ashfall).
func first_cave(keep_c: Vector2) -> Dictionary:
	var best: Dictionary = main.caves.caves[0]
	for c in main.caves.caves:
		if c.center.x < best.center.x or (is_equal_approx(c.center.x, best.center.x) \
				and c.center.distance_to(keep_c) < best.center.distance_to(keep_c)):
			best = c
	return best


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	hold = args.has("--hold")
	policy = "hand" if args.has("--hand") else ("latch" if args.has("--latch") else ("pure" if args.has("--pure") else "auto"))
	for a in args:
		if a.begins_with("--weather="):
			weather_mode = a.substr(10)
	_apply_weather()
	load("res://scripts/village.gd").forced = 1
	load("res://scripts/trees.gd").forced = 1
	_run.call_deferred()


func _run() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.town.trees.clear()   # a clean map for the fixed building tiles
	main.town.trees.add_tree(Vector2i(25, 41))   # beside the first Woodcutter (25, 42)
	main.town.trees.add_tree(Vector2i(20, 43))   # beside the second Woodcutter (20, 42)
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	if policy == "latch":
		e.jobs.auto.set_latch(true)
	if hold and e.jobs:
		e.jobs.auto.hold_back = true
	# Always village mode here: the Storehouse is 4x4 (x 21-24, y 42-45), so the first Woodcutter moves beside it.
	var build := [["keep", Vector2i(22, 38)], ["house", Vector2i(19, 37)], ["storehouse", Vector2i(21, 42)],
		["woodcutter", Vector2i(25, 42)], ["farm", Vector2i(26, 35)], ["woodcutter", Vector2i(20, 42)],
		["quarry", Vector2i(18, 41)], ["house", Vector2i(19, 34)], ["barracks", Vector2i(26, 41)], ["archery_range", Vector2i(26, 38)],
		["house", Vector2i(28, 37)]]
	for step in build:
		while e.try_place(cat.get_type(step[0]), step[1]) != "" and t < LIMIT:
			tick()
	var bid: int = main.model.building_at(Vector2i(26, 41))
	var rid: int = main.model.building_at(Vector2i(26, 38))   # Archers train here
	for p in ["melee", "melee", "melee", "ranged", "ranged", "ranged"]:
		while main.barracks.enqueue(rid if p == "ranged" else bid, p) != "" and t < LIMIT:
			tick()
	while main.army.soldier_count() < 6 and t < LIMIT:
		tick()
	line("army ready")
	var keep_c := Vector2(23.5, 39.5)
	var best: Dictionary = first_cave(keep_c)
	var army = main.army
	army.order_move(army.soldiers(), Vector2i((best.center + (keep_c - best.center).normalized() * 5.0).round()))
	while army.soldiers().any(func(u): return army.is_moving(u)) and t < LIMIT:
		tick()
	while not best.cleared and army.soldier_count() > 0 and t < LIMIT:
		for u in army.soldiers():
			if u.order == "idle" and not army.enemies().filter(func(o): return o.cave == best.id).is_empty():
				army.order_attack([u], army.enemies().filter(func(o): return o.cave == best.id)[0])
		tick()
	line("cave cleared: %s" % best.cleared)
	# What a player does next.
	# (research, market and manor moved off the 4x4 Storehouse's tiles)
	# (48x64 map: the town moved down 20 rows but the south lake did not, so the
	# second Farm sits at y 36, one row under the lake's last row, not y 35)
	var later := [["research", Vector2i(25, 44)], ["house", Vector2i(30, 37)], ["market", Vector2i(24, 46)],
		["farm", Vector2i(24, 36)], ["house", Vector2i(28, 44)], ["manor", Vector2i(19, 45)]]
	var researched := false
	var step := 0
	while t < LIMIT:
		if step < later.size() and e.try_place(cat.get_type(later[step][0]), later[step][1]) == "":
			line("built %s" % later[step][0])
			step += 1
		if not researched and main.research.has_building() and main.research.start("masonry") == "":
			researched = true
			line("studying Masonry")
		tick()
	var first: float = level_at[0] if level_at.size() > 0 else -1.0
	print("policy: %s%s" % [policy, " + hold" if hold else ""])
	print("level times: %s" % str(level_at.map(func(x): return "%d:%02d" % [int(x) / 60, int(x) % 60])))
	var ok := first >= FIRST_MIN and first <= FIRST_MAX and not over_cap_early
	print("impress sim: %s (first level at %s, wanted 5:00 to 8:00; pool over the level-0 cap before that: %s)" % ["PASS" if ok else "FAIL", "never" if first < 0 else "%d:%02d" % [int(first) / 60, int(first) % 60], over_cap_early])
	Weather.reset()
	quit(0 if ok else 1)


## Dusk A-weather: the --weather= switch. off = today's behaviour, natural = the
## real schedule on the game clock, rain / fog / storm / snow = that kind held
## for the whole run.
func _apply_weather() -> void:
	Weather.pinned = ""
	Weather.forced = -1
	if weather_mode == "natural":
		Weather.forced = 1
	elif ["rain", "fog", "storm", "snow"].has(weather_mode):
		Weather.forced = 1
		Weather.pinned = weather_mode
	elif weather_mode != "off":
		push_error("unknown --weather=%s" % weather_mode)
	print("weather: %s" % weather_mode)


## The game clock's weather step for --weather=natural (off and a pinned kind
## need none: the statics read the pinned kind).
func _weather_tick(dt: float) -> void:
	if weather_mode == "natural" and main != null:
		var wn = main.get_node_or_null("Weather")
		if wn != null:
			wn.tick(dt)
