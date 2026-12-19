extends "res://tests/test_base.gd"
## Northbarrow Clan raids on a defended town (simulated time, real rules): the
## raid_sim opening (Keep, houses, farm, woodcutters, quarry, Barracks) with
## 3 Shieldmen + 3 Archers standing by the Keep with NO orders: since the
## "soldiers defend" change idle soldiers fight raiders near their post on their
## own (army.gd `defend_radius`). `--orders` also sends them at the nearest raider
## once one is within DEFEND tiles of the Keep, like a player would. Runs 700 s from the Keep and prints every raid. PASS = every
## building survived and at least 4 raids were sent.
##   godot --headless --path . -s res://tests/north_raid_sim.gd [-- --soldiers=0] [--orders]
## --weather=off|natural|rain|fog|storm|snow (Dusk A-weather; off = today)

const DT := 0.1
const LIMIT := 760.0   ## first 4 raids (300, 450, 600, 750 s after the Keep); 6 never-replaced soldiers lose the Keep around 900 s
const DEFEND := 14.0

var main: Node
var t := 0.0
var weather_mode := "off"   ## --weather=off|natural|rain|fog|storm|snow (Dusk A-weather)


func tick() -> void:
	main.economy.tick(DT)
	main.barracks.tick(DT)
	main.caves.tick(DT)
	main.raids.tick(DT)
	main.army.step(DT)
	main.building_hp.tick(DT)
	_weather_tick(DT)
	t += DT


func note(s: String) -> void:
	print("%5.1f s  %s" % [t, s])


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	var n_soldiers := 6
	var defend := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--soldiers="):
			n_soldiers = int(a.substr(11))
		if a == "--orders":
			defend = true
		if a.begins_with("--weather="):
			weather_mode = a.substr(10)
	_apply_weather()
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.dungeons.set_process(false)
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	for r in ["food", "wood", "stone", "gold"]:
		e.resources.add(r, 100)
	var build := [["keep", Vector2i(22, 38)], ["house", Vector2i(19, 37)], ["storehouse", Vector2i(21, 42)],
		["woodcutter", Vector2i(22, 42)], ["farm", Vector2i(26, 35)], ["woodcutter", Vector2i(20, 42)],
		["quarry", Vector2i(18, 41)], ["house", Vector2i(19, 34)], ["barracks", Vector2i(26, 41)],
		["house", Vector2i(28, 37)]]
	for step in build:
		var guard := 0
		while e.try_place(cat.get_type(step[0]), step[1]) != "" and guard < 6000:
			tick()
			guard += 1
	var keep_c := Vector2(23.5, 19.5)
	var n_buildings: int = main.model.get_all_buildings().size()
	note("town ready: %d buildings, Northbarrow clock at %.0f s" % [n_buildings, float(main.raids.faction_state.elapsed)])
	var soldiers: Array = []
	for i in n_soldiers:
		soldiers.append(main.army.spawn("melee" if i % 2 == 0 else "ranged", Vector2i(24 + i % 3, 45 + i / 3)))
	var keep: int = main.territory.keep_id()
	var lost := [0, 0]
	main.army.unit_died.connect(func(u): lost[0 if u.side == "player" else 1] += 1)
	var sent := 0
	var keep_low: int = main.building_hp.hp_of(keep)
	var t0 := t
	while t - t0 < LIMIT:
		tick()
		if main.raids.faction_state.sent != sent:
			sent = main.raids.faction_state.sent
			note("raid #%d sent (%d raiders); killed so far %d, soldiers lost %d, Keep %d HP" % [sent,
				main.army.enemies().filter(func(u): return u.has("raid_state")).size(), lost[1], lost[0], main.building_hp.hp_of(keep)])
		if defend and int(t * 10.0) % 10 == 0:
			var raiders: Array = main.army.enemies().filter(func(u): return u.has("raid_state") and u.pos.distance_to(keep_c * 16.0) <= DEFEND * 16.0)
			if not raiders.is_empty():
				for s in soldiers:
					if main.army.is_alive(s.uid) and s.order == "idle":
						main.army.order_attack([s], raiders[0])
		if main.model.get_building(keep).is_empty():
			break
		keep_low = mini(keep_low, main.building_hp.hp_of(keep))
	var left: int = main.model.get_all_buildings().size()
	note("raids sent %d, raiders killed %d, soldiers lost %d of %d, buildings %d -> %d, lowest Keep HP %d" % [
		sent, lost[1], lost[0], n_soldiers, n_buildings, left, keep_low])
	var ok := left == n_buildings and sent >= 4
	print("north raid sim: %s" % ("PASS" if ok else "FAIL"))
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
