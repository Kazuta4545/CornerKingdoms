class_name SettingsStore
extends RefCounted
## Player settings saved to user://settings.cfg (a plain INI-style ConfigFile):
##   [audio]   sfx = 0..100, bgm = 0..100   (percent; 0 mutes the bus)
##   [display] scale = 1..4                 (window = 256 x scale pixels)
##             mode = "corner"/"window"/"full"  (full screen stage 4: the window
##                                          mode; missing or unknown = "corner",
##                                          so an old file keeps today's game)
##             pixel = 0..PIXEL_MAX         (Window / Full screen: 0 = auto, else
##                                          device px per game px; Corner keeps its
##                                          own scale above and ignores this)
##             window_rect = Rect2i(x, y, w, h)  (Window mode's last position and
##                                          size; missing = 1280 x 720 centred)
##             shake = true/false           (1 px screen shake on deaths / cave clears)
##             on_top = true/false          (window stays above other windows; desktop only)
##             window_pos = Vector2i(x, y)  (where the player dragged the window; missing =
##                                          bottom-right corner; desktop only)
##             phone_layout = "auto"/"off"  (the portrait phone layout; missing = "auto",
##                                          so old settings files keep working)
##             day_night = true/false       (the day / night look, stage D1; missing =
##                                          true, so the game starts with it on)
##             ambience = true/false        (the breeze, swaying trees, the living
##                                          floor: ALIVE stage 4; missing = true)
##             shadows / effects / reduce_motion = true/false
##                                          (Settings > Graphics, the polish pass;
##                                          copied into the static Look, look.gd)
##   [look]    lights = "auto"/"full"/"simple"/"off"  (the Lights row, Dusk
##                                          B-lights K15; an old [display] lights =
##                                          true reads as auto, false as off)
##             lights_cap = "simple"/"off"  (what Auto stepped down to; the next
##                                          launch starts there; missing = none)
##   [game]    difficulty = 50..200         (percent, steps of 25: enemy HP and damage)
##             bot = none / beginner / intermediate / expert
##                                         (the enemy bot's skill, chosen on the start
##                                          screen; see scripts/bots.gd, missing =
##                                          "intermediate", which is today's raids)
##             speed = 1..3                 (game speed x1 / x2 / x3; 1 = real time)
##             zoom = 0.25..4               (the camera's zoom step: data/camera.json
##                                          holds 0.5 / 1 / 2; missing = 1. Not in
##                                          the save file: a view setting)
##   [tutorial] started = true              (the first-run tutorial start was
##                                          used: missing = false)
##             done = ["keep", ...]        (village mode: hints already learnt;
##                                          only written once there is one)
## On Windows the file is %APPDATA%\Godot\app_userdata\Corner Kingdoms\settings.cfg.
## Missing or broken values fall back to the defaults below.
## Tests set `SettingsStore.default_path` to a different file first, so they
## never change Jamie's real settings.

const SFX_BUS := "SFX"
const BGM_BUS := "BGM"
const DEFAULT_VOLUME := 80
const DEFAULT_SCALE := 1
## Full screen stage 4: the window mode ("corner" = today's game), the pixel size
## in Window / Full screen (0 = auto) and the Window mode's last rect.
const DEFAULT_MODE := "corner"
const DEFAULT_PIXEL := 0
## The largest pixel size a player can pick; the switch clamps it to what the
## page allows (WindowMode.max_pixel) when it is applied.
const PIXEL_MAX := 16
const DEFAULT_SHAKE := true
const DEFAULT_ON_TOP := true
const DEFAULT_DIFFICULTY := 100
const DEFAULT_BOT := "intermediate"
const DIFFICULTY_MIN := 50
const DIFFICULTY_MAX := 200
const DIFFICULTY_STEP := 25
const DEFAULT_SPEED := 1
const SPEED_MIN := 1
const SPEED_MAX := 3
const DEFAULT_ZOOM := 1.0
const ZOOM_MIN := 0.25
const ZOOM_MAX := 4.0
## Portrait phone layout (Settings > Phone layout): "auto" = the screen decides
## (phone_layout.gd), "off" = today's 256 x 256 square on every screen.
const DEFAULT_PHONE_LAYOUT := "auto"
const PHONE_LAYOUTS := ["auto", "off"]
## Day and night (stage D1): the 10-minute look. ON by default.
const DEFAULT_DAY_NIGHT := true
const DEFAULT_AMBIENCE := true
## Settings > Graphics (the polish pass; copied into the static Look, look.gd).
## Dusk B-lights (K15): the Lights row is a level, not a bool. Old files wrote
## [display] lights = true/false: true reads as Auto, false as Off.
const DEFAULT_LIGHTS := "auto"
const DEFAULT_SHADOWS := true
const DEFAULT_EFFECTS := true
const DEFAULT_REDUCE_MOTION := false

static var default_path := "user://settings.cfg"

var path: String
var sfx := DEFAULT_VOLUME
var bgm := DEFAULT_VOLUME
var scale := DEFAULT_SCALE
## Full screen stage 4 (docs/FULLSCREEN_PLAN.md): the window mode, the pixel size
## and the Window mode's rect. `window_rect` is empty (Rect2i()) until the mode
## has one: then the switch uses 1280 x 720 centred on the screen.
var mode := DEFAULT_MODE
var pixel := DEFAULT_PIXEL
var window_rect := Rect2i()
var screen_shake := DEFAULT_SHAKE
var on_top := DEFAULT_ON_TOP
var difficulty := DEFAULT_DIFFICULTY
var bot := DEFAULT_BOT                   ## none / beginner / intermediate / expert
var speed := DEFAULT_SPEED               ## 1..3: game speed (Engine.time_scale)
var zoom := DEFAULT_ZOOM                 ## the camera zoom step (data/camera.json)
var phone_layout := DEFAULT_PHONE_LAYOUT  ## "auto" / "off": the portrait phone layout
var day_night := DEFAULT_DAY_NIGHT        ## the day / night look (stage D1)
var ambience := DEFAULT_AMBIENCE          ## wind and a living floor (ALIVE stage 4)
var lights_level := DEFAULT_LIGHTS        ## Settings > Graphics > Lights: auto / full / simple / off
var lights_cap := ""                      ## what Auto stepped down to: "" / "simple" / "off"
var shadows := DEFAULT_SHADOWS            ## ground shadows
var effects := DEFAULT_EFFECTS            ## action effects (sparks, puffs, debris)
var reduce_motion := DEFAULT_REDUCE_MOTION  ## no idle animation, flicker, easing or shake
var window_pos := WindowSizer.NO_POS   ## NO_POS = bottom-right corner
var hints_done: Array = []             ## tutorial hint ids (village mode)
## True once the very first start ran the tutorial new game (main.first_run);
## missing = false. Written to settings.cfg [tutorial] started.
var tutorial_started := false


func _init(p_path: String = "") -> void:
	path = p_path if p_path != "" else default_path


## Reads the file. Returns false (and keeps the defaults) if it doesn't exist.
func load_file() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	sfx = _percent(cfg.get_value("audio", "sfx", DEFAULT_VOLUME))
	bgm = _percent(cfg.get_value("audio", "bgm", DEFAULT_VOLUME))
	var s = cfg.get_value("display", "scale", DEFAULT_SCALE)
	scale = clampi(int(s), 1, WindowSizer.MAX_SCALE) if (s is int or s is float) else DEFAULT_SCALE
	mode = clean_mode(cfg.get_value("display", "mode", DEFAULT_MODE))
	pixel = clean_pixel(cfg.get_value("display", "pixel", DEFAULT_PIXEL))
	# A null default makes Godot log "no default was given" when the key is
	# missing (every web load: the web build never saves a window rect).
	window_rect = clean_window_rect(cfg.get_value("display", "window_rect")) if cfg.has_section_key("display", "window_rect") else Rect2i()
	var sh = cfg.get_value("display", "shake", DEFAULT_SHAKE)
	screen_shake = sh if sh is bool else DEFAULT_SHAKE
	var top = cfg.get_value("display", "on_top", DEFAULT_ON_TOP)
	on_top = top if top is bool else DEFAULT_ON_TOP
	difficulty = clean_difficulty(cfg.get_value("game", "difficulty", DEFAULT_DIFFICULTY))
	bot = clean_bot(cfg.get_value("game", "bot", DEFAULT_BOT))
	speed = clean_speed(cfg.get_value("game", "speed", DEFAULT_SPEED))
	zoom = clean_zoom(cfg.get_value("game", "zoom", DEFAULT_ZOOM))
	phone_layout = clean_phone_layout(cfg.get_value("display", "phone_layout", DEFAULT_PHONE_LAYOUT))
	var dn = cfg.get_value("display", "day_night", DEFAULT_DAY_NIGHT)
	day_night = dn if dn is bool else DEFAULT_DAY_NIGHT
	var am = cfg.get_value("display", "ambience", DEFAULT_AMBIENCE)
	ambience = am if am is bool else DEFAULT_AMBIENCE
	# Dusk B-lights: [look] lights (a level string; a bool is the old switch),
	# else the old [display] lights = true/false (true -> Auto, false -> Off).
	lights_level = DEFAULT_LIGHTS
	lights_cap = ""
	if cfg.has_section_key("look", "lights"):
		lights_level = Look.clean_level(cfg.get_value("look", "lights"))
	elif cfg.has_section_key("display", "lights"):
		var old_lights = cfg.get_value("display", "lights")
		if old_lights is bool:
			lights_level = "auto" if old_lights else "off"
	if cfg.has_section_key("look", "lights_cap"):
		lights_cap = Look.clean_cap(cfg.get_value("look", "lights_cap"))
	shadows = _bool(cfg, "shadows", DEFAULT_SHADOWS)
	effects = _bool(cfg, "effects", DEFAULT_EFFECTS)
	reduce_motion = _bool(cfg, "reduce_motion", DEFAULT_REDUCE_MOTION)
	var wp = cfg.get_value("display", "window_pos") if cfg.has_section_key("display", "window_pos") else null
	window_pos = wp if WindowSizer.valid_pos(wp) else WindowSizer.NO_POS
	var hd = cfg.get_value("tutorial", "done", [])
	hints_done = Array(hd).filter(func(x): return x is String) if hd is Array else []
	var ts = cfg.get_value("tutorial", "started", false)
	tutorial_started = ts if ts is bool else false
	return true


## True when settings.cfg already records the tutorial run (the first-run
## start was used, or a hint is done: the tutorial was played). Missing record
## and no save = the very first start (Jamie, 2026-12-14).
func has_tutorial_record() -> bool:
	return tutorial_started or not hints_done.is_empty()


func save() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "sfx", sfx)
	cfg.set_value("audio", "bgm", bgm)
	cfg.set_value("display", "scale", scale)
	cfg.set_value("display", "mode", mode)
	cfg.set_value("display", "pixel", pixel)
	if has_window_rect():
		cfg.set_value("display", "window_rect", window_rect)
	cfg.set_value("display", "shake", screen_shake)
	cfg.set_value("display", "on_top", on_top)
	if WindowSizer.valid_pos(window_pos):
		cfg.set_value("display", "window_pos", window_pos)
	cfg.set_value("game", "difficulty", difficulty)
	cfg.set_value("game", "bot", bot)
	cfg.set_value("game", "speed", speed)
	cfg.set_value("game", "zoom", zoom)
	cfg.set_value("display", "phone_layout", phone_layout)
	cfg.set_value("display", "day_night", day_night)
	cfg.set_value("look", "lights", lights_level)
	if lights_cap != "":
		cfg.set_value("look", "lights_cap", lights_cap)
	cfg.set_value("display", "shadows", shadows)
	cfg.set_value("display", "effects", effects)
	cfg.set_value("display", "reduce_motion", reduce_motion)
	cfg.set_value("display", "ambience", ambience)
	if not hints_done.is_empty():
		cfg.set_value("tutorial", "done", hints_done)
	if tutorial_started:
		cfg.set_value("tutorial", "started", true)
	return cfg.save(path)


## Any value -> a legal difficulty (50..200, nearest step of 25; junk = 100).
## A [display] true/false switch; anything else is the default.
static func _bool(cfg: ConfigFile, key: String, fallback: bool) -> bool:
	var v = cfg.get_value("display", key, fallback)
	return v if v is bool else fallback


static func clean_difficulty(v) -> int:
	if not (v is int or v is float):
		return DEFAULT_DIFFICULTY
	var n := clampi(roundi(float(v) / DIFFICULTY_STEP) * DIFFICULTY_STEP, DIFFICULTY_MIN, DIFFICULTY_MAX)
	return n


## Any value -> a legal bot level ("intermediate" for junk and for old files).
static func clean_bot(v) -> String:
	if v is String and Bots.exists(v):
		return v
	return DEFAULT_BOT


## Any value -> a legal game speed (1..3, rounded; junk = 1).
static func clean_speed(v) -> int:
	if not (v is int or v is float):
		return DEFAULT_SPEED
	return clampi(roundi(float(v)), SPEED_MIN, SPEED_MAX)


## Any value -> a legal camera zoom (0.25..4; junk = 1). The camera snaps it to
## the nearest step of data/camera.json when it is applied.
static func clean_zoom(v) -> float:
	if not (v is int or v is float) or float(v) <= 0.0:
		return DEFAULT_ZOOM
	return clampf(float(v), ZOOM_MIN, ZOOM_MAX)


## Any value -> a legal phone layout ("auto" / "off"; anything else = "auto").
static func clean_phone_layout(v) -> String:
	if v is String and PHONE_LAYOUTS.has(v):
		return v
	return DEFAULT_PHONE_LAYOUT


## Any value -> a legal window mode ("corner" / "window" / "full"; anything
## else, including an old file with no key, = "corner").
static func clean_mode(v) -> String:
	if v is String and WindowMode.MODES.has(v):
		return v
	return DEFAULT_MODE


## Any value -> a legal pixel size (0 = auto .. PIXEL_MAX; junk = 0).
static func clean_pixel(v) -> int:
	if not (v is int or v is float):
		return DEFAULT_PIXEL
	return clampi(int(v), 0, PIXEL_MAX)


## Any value -> a usable Window mode rect (a Rect2i with a positive size on a
## real desktop), else the empty rect = "no saved rect, use the default".
static func clean_window_rect(v) -> Rect2i:
	if not (v is Rect2i):
		return Rect2i()
	var r: Rect2i = v
	if r.size.x <= 0 or r.size.y <= 0:
		return Rect2i()
	if absi(r.position.x) >= 60000 or absi(r.position.y) >= 60000 or r.size.x > 16384 or r.size.y > 16384:
		return Rect2i()
	return r


## True when the file (or a run) gave Window mode a rect of its own.
func has_window_rect() -> bool:
	return window_rect.size.x > 0 and window_rect.size.y > 0


## "Normal", "Hard"... for a difficulty percent.
static func difficulty_name(pct: int) -> String:
	match clean_difficulty(pct):
		50: return "Very easy"
		75: return "Easy"
		100: return "Normal"
		125: return "Hard"
		150: return "Harder"
		175: return "Brutal"
	return "Brutal+"


## Push both volumes to the audio buses.
func apply_audio() -> void:
	set_bus_percent(SFX_BUS, sfx)
	set_bus_percent(BGM_BUS, bgm)


## 100% = 0 dB, 50% = about -6 dB, 0% = muted.
static func set_bus_percent(bus: String, percent: int) -> void:
	var idx := ensure_bus(bus)
	AudioServer.set_bus_mute(idx, percent <= 0)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(percent, 0.01) / 100.0))


## Index of the bus, creating it (sending to Master) if the layout lacks it.
static func ensure_bus(bus: String) -> int:
	var idx := AudioServer.get_bus_index(bus)
	if idx == -1:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus)
		AudioServer.set_bus_send(idx, "Master")
	return idx


static func _percent(v) -> int:
	if v is int or v is float:
		return clampi(int(v), 0, 100)
	return DEFAULT_VOLUME
