class_name Weather
extends Node
## Dusk A-weather: the weather RULES (data/weather.json). Rain, Fog,
## Thunderstorm and Snow come and go on a schedule that is a pure function of
## the map id (hash("<map_id>:weather:<k>"), like camps.gd / trees.gd / wolf.gd):
## spell k starts 2-6 day/night cycles after the one before and lasts half a
## cycle, and its gap and kind are drawn from a RandomNumberGenerator seeded
## with that hash. Nothing about the schedule is saved: the save holds only the
## game-time clock (`game_time`, version 22 in scripts/save_game.gd), so a load
## lands in the very same spell with the same time left. Snow replaces rain on
## a biome in snow_biomes (the ice map's tundra); it never falls elsewhere.
##
## Effects (small, every number in the JSON; full for the whole spell):
##   rain / storm: army unit speed x0.90   snow: x0.85
##   fog: watchtower reach and ranged attack range -2 tiles (32 px), never
##        below the melee reach + 1 tile
## Only the surface map's army (the town's: soldiers, raiders, the wolf, both
## sides alike) reads them, through the statics below; villagers, carriers and
## dungeon fights are untouched (army.gd multiplies at the point of use and
## only when `walls_enabled`).
##
## On / off: the `forced` switch every new system gets (TreesScript.forced):
## -1 = the real rule (on only in the real game, never in a -s script), 0 = off,
## 1 = on. `pinned` holds one kind for a whole run (the sims' --weather=rain):
## "" = the schedule. Suites and sims leave both at their defaults.
##
## The node is added by main._ready() right after day_night.setup() and ticked
## by main._process() with the game-speed `delta` (so the clock follows Settings
## > Game speed and stops while paused, like day and night). It fires
## `warned(kind)` half a cycle before a spell (in the real game: a toast
## through main.show_message() with one of lines[kind]), `started(kind)` and
## `ended(kind)` (with end_lines[kind]). The placeholder look is a full-canvas
## ColorRect at low alpha on its own CanvasLayer just under the UI layer (the
## UI layer's own number, moved before it in the tree), faded with intensity()
## and off with Look.effects; the small HUD icon is scripts/weather_hud.gd.

signal warned(kind: String)
signal started(kind: String)
signal ended(kind: String)

const DATA_PATH := "res://data/weather.json"
const DAY_NIGHT_PATH := "res://data/day_night.json"
const WeatherHudScript := preload("res://scripts/weather_hud.gd")
const WeatherFxScript := preload("res://scripts/weather_fx.gd")
const TILE := 16
## How long a weather line holds the status line (a toast, normal priority).
const TOAST_SECONDS := 4.0
## The tint's CanvasLayer: the UI layer's number (main.UI_LAYER), placed just
## below main.ui_layer in the tree so it tints the world and never the HUD.
const LAYER := 3
## Cycles of schedule kept planned ahead of the clock (a gap is at most 6).
const SCHEDULE_AHEAD := 8.0

## -1 = the real rule (on only in the real game), 0 = off, 1 = on.
static var forced := -1
## A kind held for the whole run (tests / sims: --weather=rain, fog, storm,
## snow); "" = the schedule. Only reads while on().
static var pinned := ""
## The spell the node has on right now ("" = clear) and its visual ramp 0..1.
static var _kind := ""
static var _intensity := 0.0
static var _cfg: Dictionary = {}
static var _cfg_loaded := false


## -1 = automatic (on only in the real game: no -s script), 0 = off, 1 = on.
static func on() -> bool:
	if forced >= 0:
		return forced == 1
	var loop := Engine.get_main_loop()
	return loop == null or loop.get_script() == null


## data/weather.json, with "cycle" filled in from data/day_night.json.
static func cfg() -> Dictionary:
	if not _cfg_loaded:
		_cfg_loaded = true
		var d = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if d is Dictionary:
			_cfg = d
		else:
			push_error("weather: could not read %s" % DATA_PATH)
			_cfg = {}
		_cfg["cycle"] = _day_cycle()
	return _cfg


## One day/night cycle in seconds of game time: data/day_night.json "cycle".
static func _day_cycle() -> float:
	var d = JSON.parse_string(FileAccess.get_file_as_string(DAY_NIGHT_PATH))
	if d is Dictionary:
		return float(d.get("cycle", 600))
	return 600.0


## The cycle length the weather schedule runs on (data/day_night.json "cycle").
static func cycle() -> float:
	var d = cfg()
	if d.has("cycle"):
		return float(d.cycle)
	return _day_cycle()


## The kinds that can fall on `biome`: rain, fog, storm, with snow in place of
## rain on a biome in snow_biomes; snow never elsewhere.
static func kinds_for(biome: String, c: Dictionary) -> Array:
	var snow: bool = (c.get("snow_biomes", []) as Array).has(biome)
	var out: Array = []
	for k in c.get("kinds", ["rain", "fog", "storm", "snow"]):
		var kind := str(k)
		if kind == "rain" and snow:
			continue
		if kind == "snow" and not snow:
			continue
		out.append(kind)
	return out


## Every spell that starts before `until_seconds` of game time, in order:
## [{index, kind, start, end}]. A pure function of the map id, the biome and
## the data: spell k's gap (gap_cycles, in day/night cycles) and kind come from
## RandomNumberGenerator seeded with hash("<map_id>:weather:<k>") (gap first,
## then kind), and its end is start + duration_cycles of a cycle.
static func schedule(map_id: String, biome: String, c: Dictionary, until_seconds: float) -> Array:
	var out: Array = []
	var span: Array = c.get("gap_cycles", [2, 6])
	if span.size() < 2:
		return out
	var lo := int(span[0])
	var hi := int(span[1])
	var cyc: float = float(c.get("cycle", 0.0))
	if cyc <= 0.0:
		cyc = _day_cycle()
	if hi < lo or cyc <= 0.0 or until_seconds <= 0.0:
		return out
	var dur: float = float(c.get("duration_cycles", 0.5)) * cyc
	var kinds := kinds_for(biome, c)
	if kinds.is_empty():
		return out
	var at := 0.0
	var k := 0
	while true:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%s:weather:%d" % [map_id, k])
		var start: float = at + float(rng.randi_range(lo, hi)) * cyc
		if start >= until_seconds:
			break
		var kind: String = str(kinds[rng.randi_range(0, kinds.size() - 1)])
		out.append({"index": k, "kind": kind, "start": start, "end": start + dur})
		at = start
		k += 1
	return out


## "rain" / "fog" / "storm" / "snow" while a spell is on, "" when clear.
static func kind() -> String:
	if not on():
		return ""
	if pinned != "":
		return pinned
	return _kind


## Army unit speed multiplier (1.0 when clear): rain / storm / snow only.
static func speed_mult() -> float:
	var k := kind()
	if k == "":
		return 1.0
	return float(_effect(k).get("speed", 1.0))


## Pixels taken off a watchtower's reach and a ranged attack range (0.0 when
## clear): fog only.
static func range_drop_px() -> float:
	var k := kind()
	if k == "":
		return 0.0
	return float(_effect(k).get("range_drop_px", 0.0))


## 0..1 for the visuals: ramps up over the first 10% of the spell and down
## over the last 10% (0.0 when clear; 1.0 for a pinned kind). The gameplay
## effects do not look at this: they are full for the whole spell.
static func intensity() -> float:
	var k := kind()
	if k == "":
		return 0.0
	if pinned != "":
		return 1.0
	return _intensity


## A ranged attacker's reach (px) under the weather now: `base_px` less
## range_drop_px(), never below the melee reach + fog's range_floor_tiles
## tiles (1.0 = one tile). Unchanged when clear.
static func shrink_ranged_range(base_px: float, melee_reach_px: float) -> float:
	var drop := range_drop_px()
	if drop <= 0.0:
		return base_px
	var floor_tiles := float(_effect("fog").get("range_floor_tiles", 1.0))
	return maxf(base_px - drop, melee_reach_px + floor_tiles * TILE)


static func _effect(k: String) -> Dictionary:
	var e = cfg().get("effects", {}).get(k, {})
	return e if e is Dictionary else {}


## Back to the defaults (tests): forced -1, nothing pinned, clear.
static func reset() -> void:
	forced = -1
	pinned = ""
	_kind = ""
	_intensity = 0.0


# --- The node ------------------------------------------------------------------

var main: Node = null
var enabled := false
var map_id := ""
var biome := ""
var cfg_data: Dictionary = {}
var time := 0.0            ## game seconds since the game began (the weather clock)
var layer: CanvasLayer = null
var rect: ColorRect = null
var hud: Control = null
var fx: Node = null        ## Dusk C-weather-fx: the picture and sound (scripts/weather_fx.gd)
var _spells: Array = []
var _planned_until := -1.0


## Called by main._ready() right after day_night.setup(): off = nothing is
## built at all (no layer, no icon, no clock).
func setup(p_main: Node) -> void:
	main = p_main
	cfg_data = cfg()
	map_id = str(main.get("map_id"))
	var md = main.get("map_data")
	biome = str(md.get("biome", "")) if md is Dictionary else ""
	_kind = ""
	_intensity = 0.0
	enabled = Weather.on()
	if not enabled:
		return
	_build()
	_sync()


## The placeholder tint (own CanvasLayer under the UI layer) and the HUD icon.
func _build() -> void:
	layer = CanvasLayer.new()
	layer.name = "WeatherLayer"
	layer.layer = LAYER
	rect = ColorRect.new()
	rect.name = "WeatherTint"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color(1, 1, 1, 0)
	rect.visible = false
	layer.add_child(rect)
	main.add_child(layer)
	var ui = main.get("ui_layer")
	if ui is CanvasLayer:
		main.move_child(layer, ui.get_index())   # same layer number, drawn just under the UI
	hud = WeatherHudScript.new()
	hud.name = "WeatherHud"
	if ui is CanvasLayer:
		ui.add_child(hud)
		hud.setup(self, _hud_y())
	# Dusk C-weather-fx: the real rain, fog, lightning, snow and wind and the
	# weather sounds, on top of these rules (scripts/weather_fx.gd).
	fx = WeatherFxScript.new()
	main.add_child(fx)
	fx.setup(self)


## Where the icon sits: the left edge under the stock bar, or under the
## village quest panel when that is there (top-left quadrant, never over the
## stock bar, the minimap or the phone deck).
func _hud_y() -> float:
	var top := 0.0
	var stock = main.get("stock_label")
	if stock is Control:
		top = float(stock.get_combined_minimum_size().y)
	var y := top + 2.0
	var v = main.get("village")
	if v != null:
		var qp = v.get("quest_panel")
		if qp is Control:
			var qh := float(qp.size.y)
			if qh <= 0.0:
				qh = float(qp.get_combined_minimum_size().y)
			y = maxf(y, float(qp.position.y) + qh + 2.0)
	return y


func cycle_s() -> float:
	return float(cfg_data.get("cycle", 600.0))


## Advance the weather clock by `delta` seconds of game time. main._process()
## calls it right after the towns tick; the sims call it in their own tick.
## Fires warned / started / ended and their toasts as the clock crosses them.
func tick(delta: float) -> void:
	if not enabled or delta <= 0.0:
		return
	var t0 := time
	time += delta
	_plan(time + SCHEDULE_AHEAD * cycle_s())
	var lead := float(cfg_data.get("warn_cycles", 0.5)) * cycle_s()
	for sp in _spells:
		var k: String = str(sp.kind)
		var warn_at: float = float(sp.start) - lead
		if warn_at > time:
			break
		if _crossed(t0, warn_at, time):
			warned.emit(k)
			_toast(_pick(cfg_data.get("lines", {}).get(k, []), int(sp.index), "warn"))
		if _crossed(t0, float(sp.start), time):
			started.emit(k)
		if _crossed(t0, float(sp.end), time):
			ended.emit(k)
			_toast(_pick(cfg_data.get("end_lines", {}).get(k, []), int(sp.index), "end"))
	_sync()


## Put the clock at `t` game seconds (a load): silent, no toasts or signals.
func load_time(t) -> void:
	if not enabled:
		return
	time = maxf(0.0, float(t)) if (t is int or t is float) else 0.0
	_planned_until = -1.0
	_sync()


## Game seconds until the next spell starts (the one after the spell now, if
## any); -1 when the weather is off.
func seconds_to_next() -> float:
	if not enabled:
		return -1.0
	_plan(time + SCHEDULE_AHEAD * cycle_s())
	for sp in _spells:
		var start: float = float(sp.start)
		if start > time + 0.000001:
			return start - time
	return -1.0


func _crossed(t0: float, at: float, t1: float) -> bool:
	return t0 < at and at <= t1


func _plan(until: float) -> void:
	if until <= _planned_until:
		return
	_planned_until = until
	_spells = Weather.schedule(map_id, biome, cfg_data, until)


## The weather at `time` now: the statics the army reads, the icon and the
## tint. No signals, no toasts (tick() fires those as the clock crosses them).
func _sync() -> void:
	_plan(time + SCHEDULE_AHEAD * cycle_s())
	var k := ""
	var inten := 0.0
	if Weather.pinned != "":
		k = Weather.pinned
		inten = 1.0
	else:
		for sp in _spells:
			if float(sp.start) > time:
				break
			if time < float(sp.end):
				k = str(sp.kind)
				var dur: float = float(sp.end) - float(sp.start)
				var ramp: float = maxf(float(cfg_data.get("ramp_fraction", 0.1)) * dur, 0.001)
				inten = clampf(minf((time - float(sp.start)) / ramp, (float(sp.end) - time) / ramp), 0.0, 1.0)
				break
	Weather._kind = k
	Weather._intensity = inten
	if hud != null:
		hud.set_kind(k)
	_tint(k, inten)


## The placeholder tint: a low-alpha full-canvas colour, live only while a
## spell runs at some intensity, Look.effects is on and no dungeon is on screen.
func _tint(k: String, inten: float) -> void:
	if layer == null or rect == null:
		return
	var d = main.get("dungeons")
	var at_dungeon: bool = d != null and d.viewing != ""
	var t = cfg_data.get("tint", {}).get(k, {})
	var a := 0.0
	if k != "" and inten > 0.0 and Look.effects and not at_dungeon and t is Dictionary:
		a = float(t.get("alpha", 0.0)) * inten
		var c: Array = t.get("color", [1.0, 1.0, 1.0])
		rect.color = Color(float(c[0]), float(c[1]), float(c[2]), a)
	layer.visible = a > 0.0
	if layer.visible:
		var screen := get_viewport().get_visible_rect().size
		if rect.size != screen:
			rect.position = Vector2.ZERO
			rect.size = screen


## A weather line through main's one message slot, normal priority.
func _toast(text: String) -> void:
	if text == "" or main == null or not main.has_method("show_message"):
		return
	main.show_message(text, TOAST_SECONDS)


## One line of `pool`, picked by a seeded draw ("<map_id>:weather:<k>:<tag>").
func _pick(pool, k: int, tag: String) -> String:
	if not (pool is Array) or pool.is_empty():
		return ""
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:weather:%d:%s" % [map_id, k, tag])
	return str(pool[rng.randi_range(0, pool.size() - 1)])


func _exit_tree() -> void:
	Weather._kind = ""
	Weather._intensity = 0.0
