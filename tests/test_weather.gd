extends "res://tests/test_base.gd"
## Dusk A-weather: the weather RULES (scripts/weather.gd, data/weather.json).
## Run: godot --headless --path . -s res://tests/test_weather.gd
## Covers: off in a -s script unless forced (no layer, no icon, no clock), the
## schedule (a pure function of the map id: every gap 2-6 day/night cycles, every
## spell half a cycle, the same schedule twice, snow only on the ice map and
## never rain there), the game-time clock (follows the game speed and the pause),
## the heads-up half a cycle before a spell and the end line when it ends (seeded
## picks from data/weather.json), the effects on real units (speed, tower range,
## archer range; villagers and carriers unchanged; dungeon fights unchanged),
## the placeholder tint and its HUD icon (layout on desktop and phone portrait,
## Look.effects off = no tint but the rules still run), forced = 0 (no weather at
## all), save / load (a save mid-spell keeps the spell and its time left) and a
## real version-21 save (tests/fixtures/v21/weather.json) upgraded to game_time =
## play_time, getting the same weather on a second load.

const Village := preload("res://scripts/village.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const DATA := "res://data/weather.json"
const NIGHT := "res://data/day_night.json"
const MAPS_DIR := "res://data/maps"
const PATH := "user://test_weather.cfg"
const FILE := "user://test_weather_save.json"
const FIX := "res://tests/fixtures/v21/weather.json"   ## a real version-21 save (before game_time)
const TILE := 16.0

var main: Node
var cfg: Dictionary = {}


func _initialize() -> void:
	SettingsStore.default_path = PATH
	_cleanup()
	var raw = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	check(raw is Dictionary, "data/weather.json reads")
	cfg = raw if raw is Dictionary else {}
	_test_data()
	_test_schedule()

	# --- Off in a -s script unless forced -----------------------------------
	print("a -s script: off")
	check(Weather.forced == -1 and not Weather.on(), "forced -1 in a -s script: off")
	check(Weather.kind() == "" and is_equal_approx(Weather.speed_mult(), 1.0)
		and is_equal_approx(Weather.range_drop_px(), 0.0) and is_equal_approx(Weather.intensity(), 0.0),
		"off: no kind, speed x1, no range drop, no intensity")
	main = await new_main()
	var off_node: Node = main.get_node_or_null("Weather")
	check(off_node != null, "main builds the Weather node")
	check(off_node != null and not off_node.enabled and off_node.layer == null and off_node.hud == null,
		"off: no tint layer and no icon are made at all")
	check(off_node != null and is_equal_approx(off_node.seconds_to_next(), -1.0), "off: seconds_to_next is -1")
	check(not main.collect_state().has("game_time"), "off: nothing about the weather goes into a save")
	if off_node != null:
		off_node.tick(5.0)
		off_node.load_time(12.0)
		check(is_equal_approx(off_node.time, 0.0) and Weather.kind() == "", "off: the clock does not move")
	main.queue_free()
	await frames(2)

	# --- forced = 0: no weather at all --------------------------------------
	print("forced = 0: no weather at all")
	Weather.forced = 0
	main = await new_main()
	off_node = main.get_node("Weather")
	check(not off_node.enabled and off_node.layer == null and off_node.hud == null, "forced 0: nothing is built")
	main.set_process(false)
	for i in 40:
		main.get_node("Weather").tick(1.0)
	check(is_equal_approx(off_node.time, 0.0), "forced 0: the clock stays at 0 (%.1f)" % off_node.time)
	check(Weather.kind() == "" and is_equal_approx(Weather.speed_mult(), 1.0) and is_equal_approx(Weather.range_drop_px(), 0.0),
		"forced 0: no kind and no effect")
	check(not main.collect_state().has("game_time"), "forced 0: no game_time in a save")
	main.queue_free()
	await frames(2)

	# --- Forced on (the real game) ------------------------------------------
	Weather.forced = 1
	main = await new_main()
	await _test_clock()
	_prep(main)
	_test_enabled(main)
	_test_events(main)
	_test_effects(main)
	_test_dungeon_fights(main)
	_test_look(main)
	await _test_dungeon_view(main)
	await _test_save(main)
	main.queue_free()
	await frames(2)

	# --- Villagers / carriers, the version 21 save and the phone layout -----
	await _test_village_and_v21()
	Weather.forced = -1
	Weather.pinned = ""
	Village.forced = -1
	Engine.time_scale = 1.0
	_cleanup()
	finish("weather tests")


func _cleanup() -> void:
	for p in [PATH, FILE]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	for slot in [SaveGame.MANUAL, SaveGame.AUTO]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path_for(slot)))


## The headless main keeps its own clock off the test's timings.
func _prep(city: Node) -> void:
	city.set_process(false)
	city.army.animate = false
	city.caves.set_process(false)
	city.raids.set_process(false)
	city.research.set_process(false)
	city.dungeons.set_process(false)


## The spell running at game time `t` on `map_id` ({} when clear).
func _spell_at(map_id: String, biome: String, t: float) -> Dictionary:
	for sp in Weather.schedule(map_id, biome, cfg, t + 1.0):
		if float(sp.start) <= t and t < float(sp.end):
			return sp
	return {}


# --- The data ----------------------------------------------------------------

func _test_data() -> void:
	print("data/weather.json")
	var cycle_s = JSON.parse_string(FileAccess.get_file_as_string(NIGHT))
	check(cycle_s is Dictionary and float(cycle_s.get("cycle", 0)) == 600.0, "the cycle is data/day_night.json's 600 s")
	check(is_equal_approx(Weather.cycle(), float(cycle_s.cycle)), "Weather reads the cycle from data/day_night.json (%.0f)" % Weather.cycle())
	check(float(cfg.get("duration_cycles", 0.0)) == 0.5, "a spell lasts half a cycle")
	check(float(cfg.get("warn_cycles", 0.0)) == 0.5, "the heads-up comes half a cycle before")
	var gap: Array = cfg.get("gap_cycles", [])
	check(gap.size() == 2 and int(gap[0]) == 2 and int(gap[1]) == 6, "a spell starts every 2 to 6 cycles %s" % [gap])
	check(is_equal_approx(float(cfg.get("ramp_fraction", 0.0)), 0.1), "the intensity ramps over the first and last 10%")
	for k in ["rain", "fog", "storm", "snow"]:
		check(cfg.get("effects", {}).has(k), "%s has an effect entry" % k)
		check(cfg.get("lines", {}).get(k, []) is Array and not cfg.lines[k].is_empty(), "%s has heads-up lines" % k)
		check(cfg.get("end_lines", {}).get(k, []) is Array and not cfg.end_lines[k].is_empty(), "%s has an end line" % k)
		check(cfg.get("tint", {}).get(k, {}) is Dictionary, "%s has a placeholder tint" % k)
	# Small effects: the starting numbers (rain and storm 0.90, snow 0.85, fog -32 px and never below melee + 1 tile).
	var fx: Dictionary = cfg.effects
	check(is_equal_approx(float(fx.rain.get("speed", 1.0)), 0.90) and is_equal_approx(float(fx.storm.get("speed", 1.0)), 0.90)
		and is_equal_approx(float(fx.snow.get("speed", 1.0)), 0.85),
		"speed multipliers: rain x%.2f, storm x%.2f, snow x%.2f" % [float(fx.rain.speed), float(fx.storm.speed), float(fx.snow.speed)])
	check(is_equal_approx(float(fx.rain.get("speed", 1.0)) * 600.0, 0.90 * 600.0), "one fixed speed multiplier per kind in the JSON")
	check(is_equal_approx(float(fx.fog.get("range_drop_px", 0.0)), 32.0), "fog: towers and archers lose 2 tiles (32 px)")
	check(is_equal_approx(float(fx.fog.get("range_floor_tiles", 0.0)), 1.0), "never below melee reach + 1 tile")
	check(not fx.fog.has("speed") and not fx.rain.has("range_drop_px") and not fx.snow.has("range_drop_px"),
		"fog only shortens range; rain / storm / snow only slow")
	check(cfg.get("snow_biomes", []) == ["tundra"], "snow_biomes is the ice map's tundra biome %s" % [cfg.get("snow_biomes", [])])
	check(cfg.lines.rain.size() == 4 and cfg.lines.fog.size() == 4 and cfg.lines.storm.size() == 4 and cfg.lines.snow.size() == 4,
		"four lines per kind (rain %d, fog %d, storm %d, snow %d)" % [cfg.lines.rain.size(), cfg.lines.fog.size(),
			cfg.lines.storm.size(), cfg.lines.snow.size()])
	check(cfg.lines.rain.has("Clouds gather in the north.") and cfg.lines.fog.has("Mist creeps along the paths.")
		and cfg.lines.storm.has("Thunder rumbles in the distance.") and cfg.lines.snow.has("First flakes drift on the wind."),
		"the lines are Jamie's")
	check(cfg.end_lines.rain.has("The rain eases off.") and cfg.end_lines.rain.has("The sky opens above the trees.")
		and cfg.end_lines.fog.has("The mist pulls back to the woods.") and cfg.end_lines.storm.has("The storm moves on.")
		and cfg.end_lines.snow == ["The snow stops falling."], "the end lines are per kind, the snow one its own")


# --- The schedule (pure: map id + biome + data) --------------------------------

func _test_schedule() -> void:
	print("the schedule")
	var cycle: float = Weather.cycle()
	var files: Array = []
	var d := DirAccess.open(MAPS_DIR)
	if d != null:
		for f in d.get_files():
			if f.ends_with(".json") and f != "maps.json":
				files.append(f)
	files.sort()
	check(files.size() == 4, "the four map files are read (%d)" % files.size())
	for f in files:
		var id: String = str(f).get_basename()
		var m = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [MAPS_DIR, f]))
		check(m is Dictionary and m.get("biome") is String, "%s: map file has a biome" % id)
		var biome := str(m.get("biome", ""))
		var spans: Array = Weather.schedule(id, biome, cfg, 100.0 * cycle)
		check(spans.size() >= 16, "%s: at least 16 spells in 100 cycles (%d)" % [id, spans.size()])
		var bad_gap := 0
		var bad_dur := 0
		var bad_kind := 0
		var seen := {}
		var prev := 0.0
		for sp in spans:
			var start: float = sp.start
			var gap: float = (start - prev) / cycle
			if gap < 2.0 - 0.000001 or gap > 6.0 + 0.000001 or absf(gap - roundf(gap)) > 0.000001:
				bad_gap += 1
			if absf((float(sp.end) - start) - 0.5 * cycle) > 0.001:
				bad_dur += 1
			if not ["rain", "fog", "storm", "snow"].has(sp.kind):
				bad_kind += 1
			seen[str(sp.kind)] = true
			prev = start
		check(bad_gap == 0, "%s: every gap is a whole 2-6 cycles (%d bad)" % [id, bad_gap])
		check(bad_dur == 0, "%s: every spell lasts half a cycle (%d bad)" % [id, bad_dur])
		check(bad_kind == 0, "%s: every kind is one of the four (%d bad)" % [id, bad_kind])
		check(spans == Weather.schedule(id, biome, cfg, 100.0 * cycle), "%s: the same map gives the same schedule twice" % id)
		# A schedule asked for less time is a prefix of the longer one.
		check(Weather.schedule(id, biome, cfg, 40.0 * cycle) == spans.filter(func(sp): return float(sp.start) < 40.0 * cycle),
			"%s: a shorter schedule is a prefix of the longer one" % id)
		if id == "glacier_teeth":
			check(seen.has("snow") and not seen.has("rain"), "%s (tundra): snow, never rain %s" % [id, seen.keys()])
		else:
			check(not seen.has("snow") and seen.has("rain"), "%s (%s): no snow, rain comes %s" % [id, biome, seen.keys()])
	# Kinds by biome, straight from the JSON.
	check(Weather.kinds_for("tundra", cfg) == ["fog", "storm", "snow"], "tundra: snow replaces rain %s" % [Weather.kinds_for("tundra", cfg)])
	for b in ["meadow", "volcanic", "mountain"]:
		check(Weather.kinds_for(b, cfg) == ["rain", "fog", "storm"], "%s: rain, fog, storm, no snow" % b)
	# The glacier map file's biome is the one in snow_biomes (not the map id).
	var g = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/glacier_teeth.json"))
	check(cfg.snow_biomes.has(str(g.biome)), "glacier_teeth's biome (%s) is in snow_biomes" % str(g.biome))
	for id in ["meadow", "ashfall_caldera", "greycrag_pass"]:
		var m = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/%s.json" % id))
		check(not cfg.snow_biomes.has(str(m.biome)), "%s's biome (%s) is not a snow biome" % [id, str(m.biome)])


# --- The clock: game time, the game speed and the pause ------------------------

## Game seconds the weather clock moved in `scale` x real seconds (measured).
func _measure(scale: float) -> Vector2:
	Engine.time_scale = scale
	var w: Node = main.get_node("Weather")
	await frames(3)
	w.load_time(0.0)
	var t0 := Time.get_ticks_usec()
	var elapsed := 0.0
	while elapsed < 0.4:
		await process_frame
		elapsed = float(Time.get_ticks_usec() - t0) / 1000000.0
	return Vector2(w.time, elapsed)


func _test_clock() -> void:
	print("the clock is game time: the game speed and the pause")
	var w: Node = main.get_node("Weather")
	var one: Vector2 = await _measure(1.0)
	var twice: Vector2 = await _measure(2.0)
	Engine.time_scale = 1.0
	check(one.x > 0.2, "the weather clock ran (%.2f game s)" % one.x)
	check(absf(one.x / one.y - 1.0) < 0.15, "x1: as much game time as real time (%.2f / %.2f)" % [one.x, one.y])
	check(absf(twice.x / twice.y - 2.0) < 0.2, "x2: twice as fast in real time (%.2f game s in %.2f s)" % [twice.x, twice.y])
	w.load_time(10.0)
	main.get_tree().paused = true
	await frames(10)
	check(is_equal_approx(w.time, 10.0), "paused: the clock does not move (%.3f)" % w.time)
	main.get_tree().paused = false
	await frames(5)
	check(w.time > 10.0, "unpaused: it runs again (%.3f)" % w.time)
	w.load_time(0.0)


# --- Forced on: the node, the tint layer and the HUD icon ---------------------

func _test_enabled(m: Node) -> void:
	print("forced on: the node, the tint and the icon")
	var w: Node = m.get_node("Weather")
	check(w.enabled, "the weather is enabled")
	check(w.layer != null and w.rect != null, "the placeholder tint is built")
	check(w.hud != null, "the HUD icon is built")
	check(w.layer.layer == m.ui_layer.layer, "the tint is on the UI layer's number (%d)" % w.layer.layer)
	check(w.layer.get_index() < m.ui_layer.get_index(), "and sits just below the UI layer in the tree (under the HUD)")
	check(w.hud.get_parent() == m.ui_layer, "the icon is on the UI layer (never tinted)")
	check(not w.layer.visible, "clear: no tint shows")
	check(not w.hud.visible, "clear: the icon is hidden")
	check(Weather.kind() == "", "clear: kind() is \"\"")
	check(w.seconds_to_next() > 0.0, "seconds_to_next is positive when clear (%.1f)" % w.seconds_to_next())
	# Layout: top-left quadrant, never over the stock bar, the minimap or the deck.
	var r: Rect2 = w.hud.get_global_rect()
	var canvas: Vector2i = m.canvas_size()
	check(r.size.x > 0.0 and r.size.y > 0.0 and r.size.x <= 16.0 and r.size.y <= 16.0, "the icon is small (%s)" % r.size)
	check(r.position.x >= 0.0 and r.position.x + r.size.x <= float(canvas.x) / 2.0
		and r.position.y >= 0.0 and r.position.y + r.size.y <= float(canvas.y) / 2.0,
		"the icon is in the top-left quadrant (%s of %s)" % [r, canvas])
	check(not r.intersects(m.stock_label.get_global_rect()), "the icon never covers the stock bar")
	check(not r.intersects(m.hud.minimap.get_global_rect()), "the icon never covers the minimap")
	check(not r.intersects(m.phone_deck.get_global_rect()), "the icon never covers the phone deck")
	# Mid-spell: the icon shows the kind and the tint fades in.
	var spans: Array = Weather.schedule(str(m.map_id), str(m.map_data.biome), cfg, 12.0 * Weather.cycle())
	var sp: Dictionary = spans[0]
	w.load_time(float(sp.start) + 0.5 * (float(sp.end) - float(sp.start)))
	check(w.hud.visible and w.hud.kind == str(sp.kind), "mid-spell: the icon shows %s" % str(sp.kind))
	check(w.layer.visible, "mid-spell: the tint shows")
	check(w.rect.color.a > 0.01, "the tint has a low alpha (%.2f)" % w.rect.color.a)
	var tint: Array = cfg.tint[str(sp.kind)].color
	check(absf(w.rect.color.r - float(tint[0])) < 0.01 and absf(w.rect.color.g - float(tint[1])) < 0.01
		and absf(w.rect.color.b - float(tint[2])) < 0.01, "the tint is the kind's colour %s" % [tint])
	w.load_time(0.0)
	check(not w.hud.visible and not w.layer.visible, "back to clear: the icon and the tint hide")


# --- The heads-up, the start and the end line ---------------------------------

func _test_events(m: Node) -> void:
	print("the heads-up half a cycle before, the lines, the end")
	var w: Node = m.get_node("Weather")
	var cycle: float = Weather.cycle()
	var lead: float = float(cfg.warn_cycles) * cycle
	var spans: Array = Weather.schedule(str(m.map_id), str(m.map_data.biome), cfg, 14.0 * cycle)
	check(spans.size() >= 2, "at least two spells planned in 14 cycles (%d)" % spans.size())
	var ev: Array = []
	w.warned.connect(func(k): ev.append("warned:" + str(k)))
	w.started.connect(func(k): ev.append("started:" + str(k)))
	w.ended.connect(func(k): ev.append("ended:" + str(k)))
	for i in mini(2, spans.size()):
		var sp: Dictionary = spans[i]
		var k: String = str(sp.kind)
		var start: float = float(sp.start)
		var end_t: float = float(sp.end)
		var dur: float = end_t - start
		# More than half a cycle before: quiet, and seconds_to_next says how long.
		ev.clear()
		m.show_message("", 0.0)
		w.load_time(start - lead - 0.5)
		check(is_equal_approx(w.seconds_to_next(), lead + 0.5), "%s #%d: seconds_to_next counts to the start (%.1f)" % [k, i, w.seconds_to_next()])
		w.tick(0.4)
		check(ev.is_empty() and Weather.kind() == "" and m.toolbar.status_text() == "",
			"%s #%d: quiet before the heads-up" % [k, i])
		# Crossing half a cycle before: warned and a line from the kind's list.
		w.tick(0.2)
		check(ev == ["warned:" + k], "%s #%d: warned fires half a cycle before (%s)" % [k, i, ev])
		var text: String = m.toolbar.status_text()
		check(cfg.lines[k].has(text), "%s #%d: the heads-up is one of the kind's lines (%s)" % [k, i, text])
		check(Weather.kind() == "" and is_equal_approx(Weather.speed_mult(), 1.0),
			"%s #%d: the heads-up itself changes nothing" % [k, i])
		# Seeded: the same state gives the same line.
		ev.clear()
		m.show_message("", 0.0)
		w.load_time(start - lead - 0.1)
		w.tick(0.2)
		check(m.toolbar.status_text() == text, "%s #%d: the line is a seeded pick (same line twice)" % [k, i])
		# Loading inside the spell is silent (no toast) and the spell is on.
		ev.clear()
		m.show_message("", 0.0)
		w.load_time(start + 12.0)
		check(ev.is_empty() and m.toolbar.status_text() == "", "%s #%d: a load mid-spell is silent" % [k, i])
		check(Weather.kind() == k, "%s #%d: the loaded spell is on (%s)" % [k, i, Weather.kind()])
		check(w.seconds_to_next() > end_t - w.time, "%s #%d: seconds_to_next counts to the next spell, past this one" % [k, i])
		# The gameplay effects are full for the whole spell, the intensity ramps.
		check(is_equal_approx(Weather.speed_mult(), float(cfg.effects[k].get("speed", 1.0)))
			and is_equal_approx(Weather.range_drop_px(), float(cfg.effects[k].get("range_drop_px", 0.0))),
			"%s #%d: the effect is the data's (%s)" % [k, i, cfg.effects[k]])
		w.load_time(start + 0.5 * dur)
		check(is_equal_approx(Weather.intensity(), 1.0), "%s #%d: intensity is 1 in the middle" % [k, i])
		# The start itself.
		ev.clear()
		w.load_time(start - 0.5)
		w.tick(1.0)
		check(ev == ["started:" + k], "%s #%d: started fires at the start (%s)" % [k, i, ev])
		# The ramp: up over the first 10%, down over the last 10%, effects full all along.
		w.load_time(start + 0.02 * dur)
		check(absf(Weather.intensity() - 0.2) < 0.01, "%s #%d: intensity ramps up over the first 10%% (%.2f)" % [k, i, Weather.intensity()])
		check(is_equal_approx(Weather.speed_mult(), float(cfg.effects[k].get("speed", 1.0))), "%s #%d: full effect while fading in" % [k, i])
		w.load_time(end_t - 0.02 * dur)
		check(absf(Weather.intensity() - 0.2) < 0.01, "%s #%d: intensity fades out over the last 10%% (%.2f)" % [k, i, Weather.intensity()])
		# The end: ended and its line, then clear.
		ev.clear()
		m.show_message("", 0.0)
		w.load_time(end_t - 0.5)
		w.tick(1.0)
		check(ev == ["ended:" + k], "%s #%d: ended fires at the end (%s)" % [k, i, ev])
		var et: String = m.toolbar.status_text()
		check(cfg.end_lines[k].has(et), "%s #%d: the end line is the kind's (%s)" % [k, i, et])
		check(Weather.kind() == "" and is_equal_approx(Weather.speed_mult(), 1.0) and is_equal_approx(Weather.range_drop_px(), 0.0)
			and is_equal_approx(Weather.intensity(), 0.0), "%s #%d: clear after the end" % [k, i])
		if i == 0:
			# The end line is a seeded pick too: replaying the end gives the same words.
			ev.clear()
			m.show_message("", 0.0)
			w.load_time(end_t - 0.5)
			w.tick(1.0)
			check(m.toolbar.status_text() == et, "%s #%d: the end line is a seeded pick (same line twice)" % [k, i])


# --- The effects on real units -------------------------------------------------

## How far a fresh unit of `kind` walks from near `from` toward `to` in `seconds`.
func _walk(army: Node, kind: String, from: Vector2i, toward: Vector2i, seconds: float) -> float:
	var tiles: Array = army.free_tiles_near(from, 1, [], null, 600, true)
	if tiles.is_empty():
		return -1.0
	var u: Dictionary = army.spawn(kind, tiles[0])
	army.order_move([u], toward)
	var p0: Vector2 = u.pos
	var t := 0.0
	while t < seconds:
		army.step(0.1)
		t += 0.1
	var d: float = p0.distance_to(u.pos)
	army.remove_unit(u)
	return d


func _test_effects(m: Node) -> void:
	print("the effects on real units")
	Weather.pinned = ""
	var army = m.army
	check(army.walls_enabled, "the town's army is the surface map's")
	# (a) The statics by pinned kind: every kind's numbers come from the JSON.
	for k in ["rain", "fog", "storm", "snow"]:
		Weather.pinned = k
		var e: Dictionary = cfg.effects[k]
		check(Weather.kind() == k, "%s: kind() is the pinned kind" % k)
		check(is_equal_approx(Weather.speed_mult(), float(e.get("speed", 1.0))), "%s: unit speed x%.2f" % [k, Weather.speed_mult()])
		check(is_equal_approx(Weather.range_drop_px(), float(e.get("range_drop_px", 0.0))), "%s: range drop %.0f px" % [k, Weather.range_drop_px()])
		check(is_equal_approx(Weather.intensity(), 1.0), "%s: a pinned kind is shown at full intensity" % k)
	Weather.pinned = ""
	check(Weather.kind() == "" and is_equal_approx(Weather.speed_mult(), 1.0), "nothing pinned: clear again")
	# (b) Unit speed: soldier and orc walk the same path clear and in snow (x0.85).
	var d_clear: float = _walk(army, "melee", Vector2i(20, 47), Vector2i(28, 47), 0.6)
	Weather.pinned = "snow"
	var d_snow: float = _walk(army, "melee", Vector2i(20, 47), Vector2i(28, 47), 0.6)
	Weather.pinned = ""
	check(d_clear > 10.0, "a Shieldman walks (%.1f px in 0.6 s clear)" % d_clear)
	check(absf(d_snow / d_clear - float(cfg.effects.snow.speed)) < 0.03,
		"snow slows a Shieldman to x%.2f (%.1f / %.1f px)" % [float(cfg.effects.snow.speed), d_snow, d_clear])
	# Both sides alike: an orc raider is slowed the same.
	var o_clear: float = _walk(army, "orc", Vector2i(20, 49), Vector2i(28, 49), 0.6)
	Weather.pinned = "rain"
	var o_rain: float = _walk(army, "orc", Vector2i(20, 49), Vector2i(28, 49), 0.6)
	Weather.pinned = ""
	check(o_clear > 8.0, "an Orc Warrior walks (%.1f px clear)" % o_clear)
	check(absf(o_rain / o_clear - float(cfg.effects.rain.speed)) < 0.03,
		"rain slows a raider to x%.2f (%.1f / %.1f px)" % [float(cfg.effects.rain.speed), o_rain, o_clear])
	# (c) Archer range: 4.5 tiles clear, 32 px less in fog, never below melee + 1 tile.
	var archer := {"kind": "ranged"}
	var melee := {"kind": "melee"}
	var o_archer := {"kind": "orc_archer"}
	var foe := {}
	var r_clear: float = army.attack_range(archer, foe)
	Weather.pinned = "fog"
	var r_fog: float = army.attack_range(archer, foe)
	var m_fog: float = army.attack_range(melee, foe)
	var oe_fog: float = army.attack_range(o_archer, foe)
	Weather.pinned = ""
	check(is_equal_approx(r_clear, 4.5 * TILE), "an Archer's clear reach is 4.5 tiles (%.1f px)" % r_clear)
	check(is_equal_approx(r_clear - r_fog, 32.0), "fog takes 2 tiles off an Archer (%.1f -> %.1f px)" % [r_clear, r_fog])
	check(r_fog >= (1.5 + 1.0) * TILE - 0.001, "and never below melee reach + 1 tile (%.1f px)" % r_fog)
	check(is_equal_approx(m_fog, 1.5 * TILE), "a Shieldman's reach is unchanged by fog (%.1f px)" % m_fog)
	check(is_equal_approx(r_clear - oe_fog, 32.0), "an Orc Archer loses the same 32 px (both sides alike)")
	# (d) Tower range: a Watchtower reaches 5 tiles (80 px) clear, 3 tiles (48 px) in fog.
	var t_at := Vector2i(20, 44)
	var tid: int = m.model.place("watchtower", t_at, Vector2i(1, 1))
	check(tid != GridModel.NO_BUILDING, "a Watchtower placed at %s" % t_at)
	check(army.tower_cd.has(tid), "the Watchtower has its cooldown slot")
	var info: Dictionary = m.model.get_building(tid)
	var centre: Vector2 = Vector2(info.origin * TILE) + Vector2(info.size * TILE) / 2.0
	var far_tile := _free_tile_at(army, t_at + Vector2i(4, 0))
	check(far_tile != Vector2i(-1, -1), "a free tile 4 tiles (64 px) from the tower (%s)" % far_tile)
	if far_tile != Vector2i(-1, -1):
		var orc: Dictionary = army.spawn("orc", far_tile, {"raid": 1})
		check(absf(centre.distance_to(orc.pos) - 64.0) < 0.01, "the raider stands 64 px away (%.1f)" % centre.distance_to(orc.pos))
		Weather.pinned = ""
		army.tower_cd[tid] = 0.0
		army._tick_towers(0.1)
		check(float(army.tower_cd[tid]) > 1.0, "clear: the Watchtower shoots a raider 64 px away (cd %.2f)" % float(army.tower_cd[tid]))
		Weather.pinned = "fog"
		army.tower_cd[tid] = 0.0
		army._tick_towers(0.1)
		check(float(army.tower_cd[tid]) <= 0.0, "fog: the same raider is out of reach (cd %.2f)" % float(army.tower_cd[tid]))
		# In reach of the shorter tower: 3 tiles = 48 px (the floor).
		var near_tile := _free_tile_at(army, t_at + Vector2i(3, 0))
		if near_tile != Vector2i(-1, -1):
			var close_orc: Dictionary = army.spawn("orc", near_tile, {"raid": 1})
			check(centre.distance_to(close_orc.pos) <= float(m.catalog.get_type("watchtower").tower.range) * TILE - 32.0 + 0.01,
				"the close raider stands inside the fog'd reach (%.1f px)" % centre.distance_to(close_orc.pos))
			army.tower_cd[tid] = 0.0
			army._tick_towers(0.1)
			check(float(army.tower_cd[tid]) > 1.0, "fog: the Watchtower still shoots inside 48 px (cd %.2f)" % float(army.tower_cd[tid]))
			army.remove_unit(close_orc)
		army.remove_unit(orc)
	Weather.pinned = ""
	# A spell from the real schedule: the effect goes up with it and stops at the end.
	var spans: Array = Weather.schedule(str(m.map_id), str(m.map_data.biome), cfg, 12.0 * Weather.cycle())
	var sp: Dictionary = spans[0]
	var w: Node = m.get_node("Weather")
	w.load_time(float(sp.start) + 5.0)
	check(Weather.kind() == str(sp.kind) and is_equal_approx(Weather.speed_mult(), float(cfg.effects[str(sp.kind)].get("speed", 1.0))),
		"the real schedule's %s spell slows the army (x%.2f)" % [str(sp.kind), Weather.speed_mult()])
	w.load_time(float(sp.end) + 0.5)
	check(Weather.kind() == "" and is_equal_approx(Weather.speed_mult(), 1.0) and is_equal_approx(Weather.range_drop_px(), 0.0),
		"and the effect stops when the spell ends")
	w.load_time(0.0)


## `tile` if the town army can walk on it and nobody claims it, else Vector2i(-1,-1).
func _free_tile_at(army: Node, tile: Vector2i) -> Vector2i:
	if army.walkable(tile) and army.claimed_by(tile, 0) == 0:
		return tile
	var tiles: Array = army.free_tiles_near(tile, 1, [], null, 40, false)
	return tiles[0] if not tiles.is_empty() else Vector2i(-1, -1)


# --- Look.effects off: no tint, the rules still run -----------------------------

func _test_look(m: Node) -> void:
	print("Look.effects off: no tint, the rules still run")
	var w: Node = m.get_node("Weather")
	Weather.pinned = "rain"
	w.load_time(30.0)
	check(w.layer.visible and w.rect.color.a > 0.01, "effects on: the rain tint shows (a %.2f)" % w.rect.color.a)
	check(is_equal_approx(Weather.speed_mult(), float(cfg.effects.rain.speed)), "and the rain slows the army")
	Look.effects = false
	w.load_time(30.0)
	check(not w.layer.visible, "Look.effects off: no tint")
	check(Weather.kind() == "rain" and is_equal_approx(Weather.speed_mult(), float(cfg.effects.rain.speed)),
		"but the rules still run (rain, x%.2f)" % Weather.speed_mult())
	check(w.hud.visible and w.hud.kind == "rain", "the HUD icon still shows the weather")
	w.load_time(30.0)
	Look.reset()
	w.load_time(30.0)
	check(w.layer.visible and w.rect.color.a > 0.01, "effects back on: the tint shows again")
	Weather.pinned = ""
	w.load_time(0.0)
	check(not w.layer.visible, "clear: no tint")


# --- A dungeon on screen -------------------------------------------------------

func _test_dungeon_view(m: Node) -> void:
	print("a dungeon view hides the tint")
	var w: Node = m.get_node("Weather")
	Weather.pinned = "rain"
	w.load_time(30.0)
	check(w.layer.visible, "in the town: the tint shows")
	m.dungeons.world("hollow")
	m.dungeons.show_view("hollow")
	await frames(2)
	w.load_time(30.0)
	check(m.dungeons.viewing == "hollow", "viewing the dungeon")
	check(not w.layer.visible, "the dungeon hides the weather tint (its own darkness)")
	check(is_equal_approx(Weather.speed_mult(), float(cfg.effects.rain.speed)), "the weather itself is still on the surface map")
	m.dungeons.show_view("")
	await frames(2)
	w.load_time(30.0)
	check(w.layer.visible, "back in the town: the tint shows again")
	Weather.pinned = ""
	w.load_time(0.0)


# --- Save and load -------------------------------------------------------------

func _test_save(m: Node) -> void:
	print("a save mid-spell loads in the same spell")
	var w: Node = m.get_node("Weather")
	Weather.pinned = ""
	var spans: Array = Weather.schedule(str(m.map_id), str(m.map_data.biome), cfg, 12.0 * Weather.cycle())
	var sp: Dictionary = spans[0]
	var t_saved: float = float(sp.start) + 60.0
	w.load_time(t_saved)
	var kind: String = Weather.kind()
	var next_left: float = w.seconds_to_next()
	var remain: float = float(sp.end) - t_saved
	check(kind == str(sp.kind) and remain > 1.0, "saving %s %.1f s before its end" % [kind, remain])
	var why: String = m.save_game(SaveGame.MANUAL)
	check(why == "", "saved: %s" % why)
	var r: Dictionary = SaveGame.read(SaveGame.path_for(SaveGame.MANUAL))
	check(r.ok, "read back: %s" % r.get("error", ""))
	check(int(r.get("version", 0)) == 22 and SaveGame.VERSION == 22, "the save is version 22 (%d)" % int(r.get("version", 0)))
	check(absf(float(r.state.get("game_time", -1.0)) - t_saved) < 0.001,
		"the save holds game_time %.1f (%.2f)" % [t_saved, float(r.state.get("game_time", -1.0))])
	var broken: Dictionary = r.state.duplicate(true)
	broken["game_time"] = "soon"
	check(SaveGame.check_state(broken) == "Save file is broken", "a non-number game_time is refused")
	var fresh: Node = await new_main()
	_prep(fresh)
	fresh.apply_save(r.state)
	var fw: Node = fresh.get_node("Weather")
	check(absf(fw.time - t_saved) < 0.001, "the loaded clock is the saved one (%.2f)" % fw.time)
	check(Weather.kind() == kind, "the same spell is on after the load (%s)" % Weather.kind())
	check(absf((float(sp.end) - fw.time) - remain) < 0.001, "with the same time left (%.1f s)" % (float(sp.end) - fw.time))
	check(absf(fw.seconds_to_next() - next_left) < 0.001, "seconds_to_next is the same (%.1f)" % fw.seconds_to_next())
	check(fw.hud.visible and fw.hud.kind == kind, "the loaded game shows the spell's icon")
	fresh.queue_free()
	await frames(2)
	# A second load of the same state gives the same weather.
	var fresh2: Node = await new_main()
	_prep(fresh2)
	fresh2.apply_save(r.state)
	var fw2: Node = fresh2.get_node("Weather")
	check(Weather.kind() == kind and absf(fw2.seconds_to_next() - next_left) < 0.001,
		"a second load gets the same weather (%s) and the same time left" % Weather.kind())
	fresh2.queue_free()
	await frames(2)
	w.load_time(0.0)


# --- Villagers / carriers unchanged, the version 21 save, the phone layout -----

func _walk_carrier(carriers: Node, c: Dictionary, delta: float) -> Dictionary:
	var copy: Dictionary = c.duplicate(true)
	copy["wait"] = 0.0
	copy["idle"] = false
	carriers.step(copy, delta)
	return copy


func _test_village_and_v21() -> void:
	print("the real version-21 save (game_time = play_time) and the village at work")
	var r: Dictionary = SaveGame.read(FIX)
	check(r.ok, "the real version-21 save reads: %s" % r.get("error", ""))
	check(int(r.get("version", 0)) == 21, "it is a version 21 file (%d)" % int(r.get("version", 0)))
	var doc = JSON.parse_string(FileAccess.get_file_as_string(FIX))
	check(doc is Dictionary and doc.get("state") is Dictionary and not doc.state.has("game_time"),
		"the file itself has no game_time")
	var st: Dictionary = r.state
	check(st.has("game_time"), "the upgrade gives it a game_time")
	check(absf(float(st.get("game_time", -1.0)) - float(st.get("play_time", -2.0))) < 0.001,
		"game_time = play_time (%.2f)" % float(st.get("game_time", -1.0)))
	check(SaveGame.check_state(st) == "", "check_state takes the upgraded state")
	var t0: float = float(st.get("game_time", 0.0))
	var sp: Dictionary = _spell_at("meadow", "meadow", t0)
	check(not sp.is_empty(), "the save's play_time lands inside a spell (%s at %.0f s, %s..%s)" % [str(sp.get("kind", "")), t0,
		str(sp.get("start", "")), str(sp.get("end", ""))])
	var expected := str(sp.get("kind", ""))
	Village.forced = 1
	Weather.forced = 1
	Weather.pinned = ""
	var vm: Node = await new_main()
	_prep(vm)
	vm.apply_save(st)
	var vw: Node = vm.get_node("Weather")
	check(absf(vw.time - t0) < 0.001, "the loaded clock is the upgraded game_time (%.2f)" % vw.time)
	check(Weather.kind() == expected, "the upgraded save gets its weather (%s)" % Weather.kind())
	var left: float = float(sp.get("end", 0.0)) - t0
	check(absf((float(sp.get("end", 0.0)) - vw.time) - left) < 0.001, "with %.1f s left" % (float(sp.get("end", 0.0)) - vw.time))
	var next1: float = vw.seconds_to_next()
	vm.queue_free()
	await frames(2)
	var vm2: Node = await new_main()
	_prep(vm2)
	vm2.apply_save(st)
	var vw2: Node = vm2.get_node("Weather")
	check(Weather.kind() == expected and absf(vw2.seconds_to_next() - next1) < 0.001,
		"a second load of the version-21 save gets the same weather (%s) and the same time left" % Weather.kind())
	vm2.queue_free()
	await frames(2)

	# The village at work: carriers and villagers walk the very same in a spell.
	vm = await new_main()
	_prep(vm)
	vm.apply_save(st)
	vw = vm.get_node("Weather")
	# Two villagers are waiting (the real Auto fills the jobs); let them work a while.
	for i in 600:
		if not vm.view.walkers.walkers.is_empty() and not vm.view.carriers.carriers.is_empty():
			break
		vm.economy.jobs.auto.run(vm.economy)
		vm.town.tick(0.1)
	# The icon stays clear of the quest panel, the stock bar and the minimap.
	var ir: Rect2 = vw.hud.get_global_rect()
	check(vm.village != null and vm.village.quest_panel != null, "village mode has its quest panel")
	if vm.village != null and vm.village.quest_panel != null:
		check(not ir.intersects(vm.village.quest_panel.get_global_rect()), "the icon never covers the quest panel (%s vs %s)" % [ir, vm.village.quest_panel.get_global_rect()])
	check(not ir.intersects(vm.stock_label.get_global_rect()), "nor the stock bar (village mode)")
	check(not ir.intersects(vm.hud.minimap.get_global_rect()), "nor the minimap (village mode)")
	var cm = vm.view.carriers
	var c0: Dictionary = {}
	if cm != null:
		for c in cm.carriers:
			if cm.is_outside(c):
				c0 = c
				break
		if c0.is_empty() and not cm.carriers.is_empty():
			c0 = cm.carriers[0]
	check(not c0.is_empty(), "the loaded town has a carrier on the road (%d)" % (cm.carriers.size() if cm != null else -1))
	if not c0.is_empty():
		Weather.pinned = "snow"
		var ca: Dictionary = _walk_carrier(cm, c0, 0.5)
		Weather.pinned = ""
		var cb: Dictionary = _walk_carrier(cm, c0, 0.5)
		check(ca.pos.is_equal_approx(cb.pos), "a carrier walks the same in snow as in clear weather (%s vs %s)" % [ca.pos, cb.pos])
		check(not ca.pos.is_equal_approx(c0.pos), "and the carrier really walked (%.1f px)" % c0.pos.distance_to(ca.pos))
	var wk = vm.view.walkers
	if wk != null and wk.walkers.is_empty():
		wk.replan()
	check(wk != null and not wk.walkers.is_empty(), "the loaded town has villagers on their way (%d)" % (wk.walkers.size() if wk != null else -1))
	if wk != null and not wk.walkers.is_empty():
		var w0: Dictionary = wk.walkers[0]
		Weather.pinned = "snow"
		var wa: Dictionary = w0.duplicate(true)
		wa.wait = 0.0
		wk.step(wa, 0.5)
		Weather.pinned = ""
		var wb: Dictionary = w0.duplicate(true)
		wb.wait = 0.0
		wk.step(wb, 0.5)
		check(wa.pos.is_equal_approx(wb.pos), "a villager walks the same in snow as in clear weather (%s vs %s)" % [wa.pos, wb.pos])
		check(not wa.pos.is_equal_approx(w0.pos), "and the villager really walked (%.1f px)" % w0.pos.distance_to(wa.pos))
	Weather.pinned = ""
	# Phone portrait (iPhone 13): the icon is in the top-left quadrant still,
	# and never covers the deck, the stock bar or the minimap.
	var plan: Dictionary = PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	if plan.get("on", false):
		root.size = Vector2i(256, int(plan.height))
		root.content_scale_size = Vector2i(256, int(plan.height))
		vm.apply_phone_layout(plan)
		await frames(4)
		var pr: Rect2 = vw.hud.get_global_rect()
		check(pr.position.x >= 0.0 and pr.position.x + pr.size.x <= 128.0 and pr.position.y >= 0.0 and pr.position.y + pr.size.y <= float(plan.height) / 2.0,
			"phone portrait: the icon is in the top-left quadrant (%s of 256 x %d)" % [pr, int(plan.height)])
		check(not pr.intersects(vm.phone_deck.get_global_rect()), "phone portrait: the icon never covers the deck (%s vs %s)" % [pr, vm.phone_deck.get_global_rect()])
		check(not pr.intersects(vm.stock_label.get_global_rect()), "phone portrait: nor the stock bar")
		check(not pr.intersects(vm.hud.minimap.get_global_rect()), "phone portrait: nor the minimap")
		if vm.village != null and vm.village.quest_panel != null:
			check(not pr.intersects(vm.village.quest_panel.get_global_rect()), "phone portrait: nor the quest panel")
		root.size = Vector2i(256, 256)
		root.content_scale_size = Vector2i(256, 256)
		vm.apply_phone_layout(PhoneLayout.plan(Vector2i(256, 256), 1.0, false))
		await frames(2)
	vm.queue_free()
	await frames(2)
	Village.forced = -1


# --- The dungeon's own fights are untouched -----------------------------------

func _test_dungeon_fights(m: Node) -> void:
	print("dungeon fights are untouched")
	var w: Node2D = m.dungeons.world("hollow")
	check(not w.army.walls_enabled, "a dungeon army is not the surface map's")
	Weather.pinned = ""
	var d_clear: float = _dungeon_walk(w)
	Weather.pinned = "snow"
	var d_snow: float = _dungeon_walk(w)
	Weather.pinned = ""
	check(d_clear > 8.0, "a dungeon unit walks (%.1f px clear)" % d_clear)
	check(absf(d_snow - d_clear) < 0.01, "snow does not touch a dungeon fight (%.1f vs %.1f px)" % [d_snow, d_clear])
	# And fog does not shorten a dungeon archer's reach.
	Weather.pinned = "fog"
	var r_dungeon: float = w.army.attack_range({"kind": "ranged"}, {})
	Weather.pinned = ""
	check(is_equal_approx(r_dungeon, 4.5 * TILE), "fog does not reach into the dungeon: an Archer keeps 4.5 tiles (%.1f px)" % r_dungeon)


## How far one fresh dungeon unit walks in 0.6 s; the unit is removed after.
func _dungeon_walk(w: Node2D) -> float:
	for e in w.army.enemies():
		w.army.remove_unit(e)
	# Two walkable tiles well away from the stair (which leads out), far apart.
	var tiles: Array = []
	for y in range(w.model.height):
		for x in range(w.model.width):
			var c := Vector2i(x, y)
			if w.army.walkable(c) and w.army.claimed_by(c, 0) == 0 and absi(c.x - w.stair.x) + absi(c.y - w.stair.y) >= 4:
				tiles.append(c)
	if tiles.size() < 2:
		return -1.0
	var from: Vector2i = tiles[0]
	var best_d := -1
	var to: Vector2i = tiles[0]
	for c in tiles:
		var dd: int = absi(c.x - from.x) + absi(c.y - from.y)
		if dd > best_d:
			best_d = dd
			to = c
	var u: Dictionary = w.army.spawn("melee", from)
	w.army.order_move([u], to)
	var p0: Vector2 = u.pos
	for i in 6:
		w.army.step(0.1)
	var d: float = p0.distance_to(u.pos)
	w.army.remove_unit(u)
	return d
