extends "res://tests/test_base.gd"
## Full screen stage 1: WindowMode.plan(), the pure rule that picks the canvas
## (game pixels) and the pixel size (device px per game px) for a window mode
## and a screen, and main.apply_canvas() that makes the map area follow it.
## Numbers from docs/FULLSCREEN_PLAN.md (Jamie's answers 2026-12-13).
##   godot --headless --path . -s res://tests/test_window_mode.gd

const WindowMode := preload("res://scripts/window_mode.gd")


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	await test_the_numbers()
	await test_pixel_bounds()
	await test_corner()
	await test_modes()
	finish("window mode tests")


## Every screen Jamie's plan names: S and the canvas it gives.
func test_the_numbers() -> void:
	var cases := [
		[Vector2i(1920, 1080), 3, Vector2i(640, 360)],
		[Vector2i(2560, 1440), 4, Vector2i(640, 360)],
		[Vector2i(3840, 2160), 6, Vector2i(640, 360)],
		[Vector2i(1366, 768), 2, Vector2i(683, 384)],
		[Vector2i(1280, 720), 2, Vector2i(640, 360)],
		[Vector2i(800, 600), 1, Vector2i(800, 600)],
		[Vector2i(300, 200), 1, Vector2i(300, 256)],
	]
	var ok := true
	for c in cases:
		var p: Dictionary = WindowMode.plan("window", c[0])
		if int(p.pixel) != c[1] or p.canvas != c[2] or str(p.mode) != "window":
			ok = false
			print("  %s -> %s, want S %d canvas %s" % [c[0], p, c[1], c[2]])
		var f: Dictionary = WindowMode.plan("full", c[0])
		if f.pixel != p.pixel or f.canvas != p.canvas or str(f.mode) != "full":
			ok = false
			print("  full %s -> %s, want the same canvas as window" % [c[0], f])
	check(ok, "auto pixel: 1080p -> 640 x 360 at S 3, 1440p -> S 4, 4K -> S 6, 768p laptop -> 683 x 384 at S 2")


## The wanted pixel size is honoured when the canvas stays at least 256 x 256.
func test_pixel_bounds() -> void:
	var p: Dictionary = WindowMode.plan("window", Vector2i(1920, 1080), 2)
	check(p.pixel == 2 and p.canvas == Vector2i(960, 540), "wanted S 2 at 1920 x 1080 -> 960 x 540 (%s)" % [p])
	p = WindowMode.plan("window", Vector2i(1920, 1080), 9)
	check(p.pixel == 4 and p.canvas == Vector2i(480, 270), "wanted S 9 at 1920 x 1080 clamps to max 4 -> 480 x 270 (%s)" % [p])
	p = WindowMode.plan("window", Vector2i(1920, 1080), -3)
	check(p.pixel == 3 and p.canvas == Vector2i(640, 360), "a junk wanted size (<= 0) uses the auto rule (%s)" % [p])
	check(WindowMode.max_pixel(Vector2i(1920, 1080)) == 4, "max_pixel at 1920 x 1080 is 4 (%d)" % WindowMode.max_pixel(Vector2i(1920, 1080)))
	check(WindowMode.max_pixel(Vector2i(3840, 2160)) == 8, "max_pixel at 3840 x 2160 is 8 (%d)" % WindowMode.max_pixel(Vector2i(3840, 2160)))
	check(WindowMode.max_pixel(Vector2i(2560, 1440)) == 5, "max_pixel at 2560 x 1440 is 5 (%d)" % WindowMode.max_pixel(Vector2i(2560, 1440)))
	check(WindowMode.max_pixel(Vector2i(300, 200)) == 1, "max_pixel never goes below 1 (%d)" % WindowMode.max_pixel(Vector2i(300, 200)))
	# 256 is the floor on both sides, however small the screen.
	check(WindowMode.auto_pixel(Vector2i(300, 200)) == 1, "auto pixel on a tiny screen is 1 (%d)" % WindowMode.auto_pixel(Vector2i(300, 200)))
	p = WindowMode.plan("window", Vector2i(100, 100))
	check(p.pixel == 1 and p.canvas == Vector2i(256, 256), "a 100 x 100 page still gives the 256 x 256 floor (%s)" % [p])
	p = WindowMode.plan("full", Vector2i(2048, 320))
	check(p.pixel == 1 and p.canvas == Vector2i(2048, 320), "a very wide, short screen: S 1 and the page's canvas (%s)" % [p])


## Corner mode is today's window: 256 x 256 at the corner scale (1..4), whatever the screen.
func test_corner() -> void:
	var ok := true
	for c in [[Vector2i(1920, 1080), 3], [Vector2i(800, 600), 1], [Vector2i(3840, 2160), 4]]:
		var p: Dictionary = WindowMode.plan("corner", c[0], c[1])
		if p.pixel != c[1] or p.canvas != Vector2i(256, 256) or str(p.mode) != "corner":
			ok = false
			print("  corner %s S %d -> %s" % [c[0], c[1], p])
	check(ok, "corner: 256 x 256 at the window's own scale, whatever the screen")
	check(WindowMode.plan("corner", Vector2i(1920, 1080), 9).pixel == 4, "corner clamps the scale to 4 (%d)" % WindowMode.plan("corner", Vector2i(1920, 1080), 9).pixel)
	check(WindowMode.plan("corner", Vector2i(1920, 1080), 0).pixel == 1, "and to at least 1 (%d)" % WindowMode.plan("corner", Vector2i(1920, 1080), 0).pixel)
	check(WindowMode.plan("corner", Vector2i(1920, 1080), 2).canvas == Vector2i(256, 256), "corner's canvas is 256 x 256 (%s)" % [WindowMode.plan("corner", Vector2i(1920, 1080), 2).canvas])


func test_modes() -> void:
	var p: Dictionary = WindowMode.plan("nonsense", Vector2i(1920, 1080), 2)
	check(str(p.mode) == "corner" and p.canvas == Vector2i(256, 256) and p.pixel == 2,
		"an unknown mode plans as corner (%s)" % [p])
	check(WindowMode.BASE == 256 and WindowMode.MIN_TALL == 320,
		"BASE 256 and MIN_TALL 320 (%d / %d)" % [WindowMode.BASE, WindowMode.MIN_TALL])
