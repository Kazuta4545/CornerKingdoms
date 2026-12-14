class_name Look
extends RefCounted
## The player's look switches (Settings > Graphics, the polish pass), in one
## static place every drawing script can read without a path to main:
##   Look.lights         night light pools, glows and lit windows (lights.gd)
##   Look.shadows        ground shadows under buildings, trees and units
##   Look.effects        action effects: sparks, puffs, debris, trails
##   Look.reduce_motion  stops idle animations, light flicker, camera easing,
##                       panel slides, number pops and screen shake
## main.gd copies them from settings.cfg at start; the Graphics page copies them
## again on every press. A script that caches a drawing (a canvas that is not
## redrawn every frame) compares `revision` with the one it drew at and
## redraws when it moved. In -s scripts they keep the defaults below unless a
## test sets them, and tests call reset() when they are done.

static var lights := true
static var shadows := true
static var effects := true
static var reduce_motion := false
## Bumped by every apply()/reset(): a cached drawing redraws when it changes.
static var revision := 0


## Copy the four switches from a SettingsStore.
static func apply(s) -> void:
	lights = bool(s.lights)
	shadows = bool(s.shadows)
	effects = bool(s.effects)
	reduce_motion = bool(s.reduce_motion)
	revision += 1


## Back to the defaults (tests).
static func reset() -> void:
	lights = true
	shadows = true
	effects = true
	reduce_motion = false
	revision += 1


## True when things may move for looks only (idle animations, flicker, easing).
static func motion() -> bool:
	return not reduce_motion
