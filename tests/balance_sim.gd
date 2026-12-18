extends SceneTree
## Balance check: plays a simple opening from a fresh game in simulated time
## (0.1 s steps, all real game rules) and prints when each step happened:
## Keep -> town -> Barracks -> parties -> walk to the leftmost cave -> cleared.
##   godot --headless --path . -s res://tests/balance_sim.gd
## Fails if the first cave isn't cleared within LIMIT simulated seconds.
## With `-- --village` the same opening is played in village mode (villager
## pool, immigration, impressiveness, a policy that sends every idle villager
## to the first free slot), to compare with the old table:
##   godot --headless --path . -s res://tests/balance_sim.gd -- --village
##   -- --hold   (with any of the above) turns on Auto's hold_back_when_food_short
##               for this run only (data/auto_jobs.json keeps it OFF)
##   -- --weather=off|natural|rain|fog|storm|snow (Dusk A-weather: off = today, natural = the real
##               schedule on the game clock, or one kind held for the whole run)

const DT := 0.1
const LIMIT := 900.0

var main: Node
var t := 0.0
var log_lines: PackedStringArray = []
var village := false
var policy := "auto"        ## "auto", "latch" or "hand" (village mode only)
var hold := false           ## -- --hold: Auto keeps villagers back while Food is short (flag test)
var weather_mode := "off"   ## --weather=off|natural|rain|fog|storm|snow (Dusk A-weather)


func note(text: String) -> void:
	var extra := ""
	if village:
		var j: Jobs = main.economy.jobs
		extra = "  Imp %d (%s)  idle %d  jobs %s" % [floori(main.town.impress.value()), main.town.impress.level_name(), j.idle(),
			" ".join(j.ids().map(func(id): return "%s%d" % [id.left(1).to_upper(), j.count(id)]))]
	var line := "%4d s  (%d:%02d)  %s   [%s%s]" % [int(t), int(t) / 60, int(t) % 60, text, main.economy.stock_text(), extra]
	log_lines.append(line)
	print(line)


func tick() -> void:
	if village:
		main.town.tick(DT)        # economy + barracks + impressiveness
		_auto_jobs()
	else:
		main.economy.tick(DT)
		main.barracks.tick(DT)
	main.caves.tick(DT)
	main.army.step(DT)
	_weather_tick(DT)
	t += DT


## Village mode policy: the real Auto (auto_jobs.gd), or the old hand policy
## (every idle villager takes the first free slot). "latch": the Always switch
## runs inside town.tick, nothing to do here.
func _auto_jobs() -> void:
	var j: Jobs = main.economy.jobs
	if j.idle() <= 0 or policy == "latch":
		return
	if policy == "auto":
		j.auto.run(main.economy)
		return
	for id in j.ids():
		while j.can_add(id) == "":
			j.add(id)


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
	village = args.has("--village")
	hold = args.has("--hold")
	policy = "hand" if args.has("--hand") else ("latch" if args.has("--latch") else "auto")
	for a in args:
		if a.begins_with("--weather="):
			weather_mode = a.substr(10)
	_apply_weather()
	if village:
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
	if village:
		main.town.trees.clear()   # a clean map for the fixed building tiles
		main.town.trees.add_tree(Vector2i(25, 41))   # beside the first Woodcutter (25, 42)
		main.town.trees.add_tree(Vector2i(20, 43))   # beside the second Woodcutter (20, 42)
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	if village and policy == "latch":
		e.jobs.auto.set_latch(true)
	if hold and e.jobs:
		e.jobs.auto.hold_back = true
	# Village mode: the Storehouse is 4x4 (x 21-24, y 42-45), so the first Woodcutter moves beside it.
	var cutter1 := Vector2i(25, 42) if village else Vector2i(22, 42)
	var build := [["keep", Vector2i(22, 38)], ["house", Vector2i(19, 37)], ["storehouse", Vector2i(21, 42)],
		["woodcutter", cutter1], ["farm", Vector2i(26, 35)], ["woodcutter", Vector2i(20, 42)],
		["quarry", Vector2i(18, 41)], ["house", Vector2i(19, 34)], ["barracks", Vector2i(26, 41)], ["archery_range", Vector2i(26, 38)],
		["house", Vector2i(28, 37)]]
	for step in build:
		while e.try_place(cat.get_type(step[0]), step[1]) != "":
			tick()
			if t > LIMIT:
				break
		note("built %s" % step[0])
	var bid: int = main.model.building_at(Vector2i(26, 41))
	var rid: int = main.model.building_at(Vector2i(26, 38))   # Archers train here
	# One soldier per training (wall + raids update): 3 Shieldmen + 3 Archers = the old two parties.
	var parties := ["melee", "melee", "melee", "ranged", "ranged", "ranged"]
	for p in parties:
		while main.barracks.enqueue(rid if p == "ranged" else bid, p) != "":
			tick()
			if t > LIMIT:
				break
		note("queued %s" % p)
	while main.army.soldier_count() < 6 and t < LIMIT:
		tick()
	note("army ready: %d soldiers" % main.army.soldier_count())
	# March to the leftmost (easiest) cave and fight (soldiers attack anything in range).
	var keep_c := Vector2(23.5, 39.5)
	var best: Dictionary = first_cave(keep_c)
	var army = main.army
	var dest := Vector2i((best.center + (keep_c - best.center).normalized() * 5.0).round())
	army.order_move(army.soldiers(), dest)
	while army.soldiers().any(func(u): return army.is_moving(u)) and t < LIMIT:
		tick()
	note("arrived at %s (%.0f tiles from the Keep)" % [best.name, best.center.distance_to(keep_c)])
	var lost := [0]   # an Array, so the lambda below can change it
	army.unit_died.connect(func(u): if u.side == "player": lost[0] += 1)
	while not best.cleared and army.soldier_count() > 0 and t < LIMIT:
		# Idle soldiers walk into the cave area to look for the next wave.
		for u in army.soldiers():
			if u.order == "idle" and not army.enemies().filter(func(o): return o.cave == best.id).is_empty():
				army.order_attack([u], army.enemies().filter(func(o): return o.cave == best.id)[0])
		tick()
	if best.cleared:
		note("%s CLEARED, paid %s, soldiers lost %d of 6" % [best.name, e.amounts_text(best.paid), lost[0]])
	else:
		note("NOT cleared (soldiers left %d)" % army.soldier_count())
	var hp: Array = army.soldiers().map(func(u): return army.hp_text(u))
	print("survivors HP: ", hp)
	if village:
		print("policy: %s%s" % [policy, " + hold" if hold else ""])
	print("balance: %s" % ("PASS" if best.cleared and t <= LIMIT else "FAIL"))
	Weather.reset()
	quit(0 if best.cleared else 1)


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
