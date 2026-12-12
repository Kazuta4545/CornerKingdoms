extends "res://tests/test_base.gd"
## Shots of wind and a living floor (ALIVE stage 4): each played map in the
## morning breeze, HUD on, the camera on the lower band where the trees are
## thickest. A sequence of frames 0.25 s apart (the clock and the ambience's
## time set by hand, the picture frozen in between) so the sway, the leaves and
## the tufts can be put together as an animation. Not a suite.
## Needs a window (not --headless):
##   xvfb-run -s "-screen 0 1024x1024x24" godot --path . -s res://tests/ambience_shot.gd -- --out=/abs/dir [--frames=20]
## Writes <out>/alive_s4_<map>_<nn>.png, 256 x 256 each.

const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const DayNightScript := preload("res://scripts/day_night.gd")
const AmbienceScript := preload("res://scripts/ambience.gd")
const MAPS := ["meadow", "glacier_teeth", "ashfall_caldera"]
const STEP := 0.25
const FROM_BT := 4.0     ## seconds into the breeze of the first frame


func _initialize() -> void:
	var out := "res://screenshots"
	var n := 20
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--frames="):
			n = int(a.substr(9))
	SettingsStore.default_path = "user://ambience_shot.cfg"
	Village.forced = 1
	TreesScript.forced = 1
	DayNightScript.forced = 1
	AmbienceScript.forced = 1
	for map_id in MAPS:
		MapCatalog.pending_new = map_id
		var main: Node = await new_main()
		main.caves.set_process(false)
		main.raids.set_process(false)
		var amb = main.ambience
		var spot := _busiest(main)
		main.camera.jump_to(Vector2(spot * 16) + Vector2(8, 8))
		main.show_message("", 0.0)
		motion(Vector2(128, 250))
		await frames(6)
		main.view.animate = false     # the picture moves only when set below
		for i in n:
			amb.time = 100.0 + float(i) * STEP
			amb.set_clock(amb.breeze_start() + FROM_BT + float(i) * STEP)
			await frames(3)
			var path := "%s/alive_s4_%s_%02d.png" % [out, map_id, i]
			root.get_texture().get_image().save_png(path)
		print("SHOT %s x%d at tile %s, %d particles at the first frame" % [map_id, n, spot, amb.particles_now().size()])
		main.view.animate = true
		main.free()
		await frames(2)
	MapCatalog.pending_new = ""
	Village.forced = -1
	TreesScript.forced = -1
	DayNightScript.forced = -1
	AmbienceScript.forced = -1
	finish("ambience shots")


## The camera centre (rows 14-54) with the most grown trees in the 16 x 11-tile
## view above the toolbar, an ice / lava tile counting three.
func _busiest(main: Node) -> Vector2i:
	var best := Vector2i(24, 44)
	var most := -1
	for cy in range(14, 55, 2):
		for cx in range(9, 40, 2):
			var c := 0
			for y in range(cy - 5, cy + 6):
				for x in range(cx - 8, cx + 8):
					var terr: String = main.model.terrain_at(Vector2i(x, y))
					if terr == "object":
						c += 1
					elif terr == "water":
						c += 3
			if c > most:
				most = c
				best = Vector2i(cx, cy)
	return best
