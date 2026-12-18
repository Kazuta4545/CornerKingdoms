class_name Look
extends RefCounted
## The player's look switches (Settings > Graphics, the polish pass), in one
## static place every drawing script can read without a path to main:
##   Look.lights         the night's light look shows: pools, glow sprites, lit
##                       windows, night motes (the S5 look; on in every Lights
##                       level, Off included — it is the master switch the
##                       polish pass had, kept for the drawing code and tests)
##   Look.shadows        ground shadows under buildings and trees (and units)
##   Look.effects        action effects: sparks, puffs, debris, trails
##   Look.reduce_motion  stops idle animations, light flicker, camera easing,
##                       panel slides, number pops and screen shake
## main.gd copies them from settings.cfg at start; the Graphics page copies them
## again on every press. A script that caches a drawing (a canvas that is not
## redrawn every frame) compares `revision` with the one it drew at and
## redraws when it moved. In -s scripts they keep the defaults below unless a
## test sets them, and tests call reset() when they are done.
##
## Dusk B-lights (K15): the Lights row is a four-way choice, settings.cfg
## [look] lights = "auto" / "full" / "simple" / "off" (default Auto):
##   Auto     Full on a desktop and the web on a non-touch device, Simple on a
##            touch device; the auto fallback (night_lights.gd, 8 s warm-up,
##            mean frame time over 4 s above 25 ms) steps the session down one
##            level at most once per 10 s and never back up, and remembers the
##            reached cap in settings.cfg [look] lights_cap for the next launch.
##   Full     at most 16 real PointLight2D nearest the camera, at most 4 with
##            shadows, normal maps, the stepped 4-band light() shader.
##   Simple   at most 6 real lights, no shadows, no normal maps, stepped bands.
##   Off      no Light2D: the night grade plus the glow sprites (the S5 look).
## `lights_level` is the setting; `lights_now` the level in force this session
## (what the drawing code reads).

static var lights := true
static var shadows := true
static var effects := true
static var reduce_motion := false
## The Lights setting: "auto" / "full" / "simple" / "off".
static var lights_level := "auto"
## What Auto stepped down to on this device ("" / "simple" / "off"), kept for
## the next launch (settings.cfg [look] lights_cap).
static var lights_cap := ""
## The level in force this session: "full" / "simple" / "off".
static var lights_now := "full"
## -1 = the device decides whether Auto starts Simple; 0 desktop, 1 touch (tests).
static var touch_override := -1
## Bumped by every apply()/reset()/step_down(): a cached drawing redraws when it changed.
static var revision := 0

const LEVELS := ["auto", "full", "simple", "off"]
const REAL_LEVELS := ["full", "simple", "off"]


## Copy the switches from a SettingsStore.
static func apply(s) -> void:
	shadows = bool(s.shadows)
	effects = bool(s.effects)
	reduce_motion = bool(s.reduce_motion)
	var lv = s.get("lights_level")
	var cap = s.get("lights_cap")
	lights_level = clean_level(lv if lv != null else "auto")
	lights_cap = clean_cap(cap if cap != null else "")
	lights_now = start_level(lights_level, lights_cap, is_touch())
	lights = true
	revision += 1


## Back to the defaults (tests).
static func reset() -> void:
	lights_level = "auto"
	lights_cap = ""
	touch_override = -1
	lights = true
	shadows = true
	effects = true
	reduce_motion = false
	lights_now = start_level(lights_level, lights_cap, is_touch())
	revision += 1


## Any value -> a legal Lights setting ("auto" for junk; a bool is the old switch).
static func clean_level(v) -> String:
	if v is String and LEVELS.has(v):
		return str(v)
	if v is bool:
		return "auto" if v else "off"
	return "auto"


## Any value -> a legal saved Auto cap ("" when there is none).
static func clean_cap(v) -> String:
	if v is String and (v == "simple" or v == "off"):
		return str(v)
	return ""


## True on a touch device (phones, tablets; the web build on a phone).
## `touch_override` lets a test pick: -1 = device, 0 desktop, 1 touch.
static func is_touch() -> bool:
	if touch_override >= 0:
		return touch_override == 1
	return DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") \
		or OS.has_feature("web_android") or OS.has_feature("web_ios")


## The level the session starts at for `level` (the setting), `cap` (Auto's
## reached cap) and `touch` (a touch device starts Auto at Simple).
static func start_level(level: String, cap: String, touch: bool) -> String:
	if level != "auto":
		return level if REAL_LEVELS.has(level) else "full"
	var base := "simple" if touch else "full"
	if cap == "off":
		return "off"
	if cap == "simple":
		return "simple"
	return base


## The Auto fallback stepped the session down one level (Full -> Simple -> Off).
## The reached cap is remembered for the next launch. Returns the new level,
## or "" when nothing changed (not Auto, or already Off): never steps back up.
static func step_down() -> String:
	if lights_level != "auto" or lights_now == "off":
		return ""
	lights_now = "simple" if lights_now == "full" else "off"
	if lights_now == "off" or lights_cap == "":
		lights_cap = lights_now
	revision += 1
	return lights_now


## "Auto", "Full", "Simple" or "Off" for a setting / level key.
static func level_name(key: String) -> String:
	match key:
		"full":
			return "Full"
		"simple":
			return "Simple"
		"off":
			return "Off"
	return "Auto"


## True when real PointLight2D lights are on (Full or Simple).
static func real_lights() -> bool:
	return lights_now == "full" or lights_now == "simple"


## True when things may move for looks only (idle animations, flicker, easing).
static func motion() -> bool:
	return not reduce_motion
