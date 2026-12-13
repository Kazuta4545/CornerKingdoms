extends SceneTree
## Full screen stage 2 screenshots (docs/FULLSCREEN_PLAN.md): the game in a real
## window whose pixels ARE the canvas (pixel size 1: window 640 x 360, canvas
## 640 x 360), so the shot is what a player sees in Window / Full screen mode.
## Run from the repo root (no --headless):
##   godot --path . -s res://tests/window_shot.gd
## Writes screenshots/fullscreen_s2_640.png (640 x 360, the Research panel open)
## and screenshots/fullscreen_s2_960.png (960 x 540, the pause menu open).

const SHOT_640 := "screenshots/fullscreen_s2_640.png"
const SHOT_960 := "screenshots/fullscreen_s2_960.png"

var main: Node


func _initialize() -> void:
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
	quit(0)
