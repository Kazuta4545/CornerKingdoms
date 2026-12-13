class_name WindowMode
extends RefCounted
## Full screen stage 1: the pure rule that picks the game's canvas (W x H game
## px) and the pixel size S (device px per game px) for a window mode and a
## screen. No scene, no window, like PhoneLayout (scripts/phone_layout.gd).
## docs/FULLSCREEN_PLAN.md; tests/test_window_mode.gd covers it.
##
## Modes (desktop): "corner" is today's window - a 256 x 256 canvas in a
## 256 x N corner window at the player's scale (1..4, WindowSizer's rule).
## "window" and "full" fill their size: the largest whole S whose canvas is
## still at least MIN_TALL game px tall and BASE wide (1080p -> S 3, 640 x 360),
## or a wanted S clamped so the canvas stays at least BASE x BASE. The canvas
## never goes below BASE on either side: a smaller screen gets a canvas that is
## mostly the screen, never less than today's.
## An unknown mode plans as "corner" (nothing new is ever the default).

const MODES := ["corner", "window", "full"]
const BASE := 256               ## canvas never below this, either side (game px)
const MIN_TALL := 320           ## the auto pixel size keeps the canvas this tall
const CORNER_SCALE_MAX := 4     ## WindowSizer.MAX_SCALE: the corner window's scale


## The largest whole S >= 1 with floori(px.y / S) >= MIN_TALL and
## floori(px.x / S) >= BASE; 1 when none does (a page too small for the rule).
static func auto_pixel(px: Vector2i) -> int:
	var best := 0
	var s := 1
	while s <= maxi(px.x, 1) and s <= maxi(px.y, 1):
		var w := floori(float(px.x) / s)
		var h := floori(float(px.y) / s)
		if h >= MIN_TALL and w >= BASE:
			best = s
		elif best > 0:
			break                   # taller S only shrinks the canvas: stop
		s += 1
	return best if best > 0 else 1


## The largest whole S whose canvas is still at least BASE x BASE (at least 1).
static func max_pixel(px: Vector2i) -> int:
	var s := mini(floori(float(px.x) / BASE), floori(float(px.y) / BASE))
	return maxi(s, 1)


## {mode, pixel, canvas: Vector2i} for `mode` on a `px` page (device / window
## px) and an optional `wanted_pixel` (0 = let the rule pick).
static func plan(mode: String, px: Vector2i, wanted_pixel := 0) -> Dictionary:
	var m := mode if mode in MODES else "corner"
	if m == "corner":
		return {"mode": "corner", "pixel": clampi(wanted_pixel, 1, CORNER_SCALE_MAX),
			"canvas": Vector2i(BASE, BASE)}
	var s := auto_pixel(px)
	if wanted_pixel > 0:
		s = clampi(wanted_pixel, 1, max_pixel(px))
	var canvas := Vector2i(maxi(floori(float(px.x) / s), BASE),
		maxi(floori(float(px.y) / s), BASE))
	return {"mode": m, "pixel": s, "canvas": canvas}
