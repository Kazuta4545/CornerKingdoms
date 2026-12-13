extends SceneTree
## Full screen stage 2 and 4 screenshots (docs/FULLSCREEN_PLAN.md): the game in
## a real window. Stage 2: the window's pixels ARE the canvas (pixel size 1:
## window 640 x 360, canvas 640 x 360). Stage 4: the switch's own Window mode
## (1280 x 720, Auto = 640 x 360) with the Settings page open on "Window", then
## the way back to the corner after a Window / Full round trip.
## Run from the repo root (no --headless):
##   godot --path . -s res://tests/window_shot.gd
## Writes screenshots/fullscreen_s2_640.png (640 x 360, the Research panel open),
## screenshots/fullscreen_s2_960.png (960 x 540, the pause menu open),
## screenshots/fullscreen_s4_window.png (Window mode, Settings, "Window") and
## screenshots/fullscreen_s4_corner_after.png (the corner after the round trip).
## No real full screen frame is shown or captured: Window -> Full -> Corner runs
## inside one frame, so Jamie's desktop never displays full screen.

const SHOT_640 := "screenshots/fullscreen_s2_640.png"
const SHOT_960 := "screenshots/fullscreen_s2_960.png"
const SHOT_WINDOW := "screenshots/fullscreen_s4_window.png"
const SHOT_CORNER := "screenshots/fullscreen_s4_corner_after.png"

var main: Node


func _initialize() -> void:
	# A clean settings file: this run is the only thing that shapes the window.
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://settings.cfg"))
	_run.call_deferred()


func shot(path: String) -> void:
	for _i in 3:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("saved %s (%d x %d)" % [path, img.get_width(), img.get_height()])


## A window of exactly `c` pixels, the canvas at 1:1 (borderless: no title bar
## eats 9 px of the height).
func size_to(c: Vector2i) -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(c)
	main.apply_canvas(c)
	for _i in 4:
		await process_frame
	print("window %s canvas %s viewport %s" % [str(DisplayServer.window_get_size()),
		str(main.canvas_size()), str(main.get_viewport().get_visible_rect().size)])


func corner_rect() -> Rect2i:
	return Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size())


func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for _i in 4:
		await process_frame
	# A Keep in the lower band, so the shot has a town on it.
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 900.0
	main.territory.bonus = 99.0
	main.territory._dirty = true
	var t: Dictionary = main.catalog.get_type("keep")
	for x in range(0, main.model.width):
		if main.economy.try_place(t, Vector2i(x, 40)) == "":
			break
	for _i in 3:
		await process_frame

	await size_to(Vector2i(640, 360))
	main.research_panel.open()
	for _i in 3:
		await process_frame
	await shot(SHOT_640)
	main.research_panel.close()

	await size_to(Vector2i(960, 540))
	main.menu.open()
	for _i in 3:
		await process_frame
	await shot(SHOT_960)
	main.menu.close()

	# --- Stage 4: Window mode through the switch, then back to the corner -----
	var sw = main.window_switch
	if sw == null:
		print("no window switch: stage 4 shots skipped")
		quit(1)
		return
	sw.set_mode("window")
	for _i in 3:
		await process_frame
	sw.set_mode("corner")        # a real corner window, in its corner
	for _i in 3:
		await process_frame
	var before := corner_rect()
	print("corner before: %s canvas %s" % [before, main.canvas_size()])

	sw.set_mode("window")        # 1280 x 720 (the default rect), Auto = 640 x 360
	for _i in 4:
		await process_frame
	print("Window mode: window %s canvas %s mode %s pixel %d" % [corner_rect(),
		main.canvas_size(), sw.mode, main.settings.pixel])
	main.menu.open()
	main.menu.show_settings()
	for _i in 3:
		await process_frame
	await shot(SHOT_WINDOW)
	main.menu.close()
	for _i in 2:
		await process_frame

	# The round trip, inside one frame: Full screen is requested and left again
	# before a frame is drawn, so nothing takes over the desktop.
	sw.set_mode("window")
	sw.set_mode("full")
	sw.set_mode("corner")
	for _i in 4:
		await process_frame
	var after := corner_rect()
	print("corner after:  %s canvas %s mode %s (same as before: %s, %s)" % [after,
		main.canvas_size(), sw.mode, after == before, main.settings.mode])
	await shot(SHOT_CORNER)
	print("ends in mode %s (Corner = the desktop is left as it was)" % sw.mode)
	quit(0)
