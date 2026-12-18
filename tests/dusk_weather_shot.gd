extends "res://tests/test_base.gd"
## Dusk A-weather placeholder shots (needs a REAL window, not --headless):
##   godot --path . -s res://tests/dusk_weather_shot.gd [-- --out=C:/dir/]
## The placeholder tint and HUD icon of each kind (rain, fog, storm, snow) on
## Meadow, by day and by night, at 256 x 256 and on the iPhone 13 portrait
## canvas (village mode: the quest panel, stock bar, minimap and phone deck
## stay clear of the icon). PNGs: weather_256_<kind>_<day|night>.png and
## weather_phone_<kind>_<day|night>.png. Uses user://test_dusk_weather_shot.cfg.

const PATH := "user://test_dusk_weather_shot.cfg"
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const Out := "C:/Users/jamie/prompts/ck-dusk/shots/weather/"
const KINDS := ["rain", "fog", "storm", "snow"]
## Middle of day and middle of night in data/day_night.json.
const TIMES := [["day", 180.0], ["night", 480.0]]

var out := Out


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	if not out.ends_with("/"):
		out += "/"
	DirAccess.make_dir_recursive_absolute(out)
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	DayNight.forced = 1
	Weather.forced = 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var main: Node = await town("meadow")
	await frames(40)   # the placement floaters are gone
	var w: Node = main.get_node("Weather")
	for k in KINDS:
		Weather.pinned = k
		for t in TIMES:
			await light(main, w, float(t[1]))
			await shot("weather_256_%s_%s.png" % [k, t[0]])
	# The iPhone 13 portrait canvas (village mode: the quest panel is up).
	var plan: Dictionary = PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	root.size = Vector2i(256, int(plan.height))
	root.content_scale_size = Vector2i(256, int(plan.height))
	main.apply_phone_layout(plan)
	await frames(6)
	main.camera.jump_to(Vector2(23 * 16 + 8, 40 * 16 + 8))
	await frames(4)
	for k in KINDS:
		Weather.pinned = k
		for t in TIMES:
			await light(main, w, float(t[1]))
			await shot("weather_phone_%s_%s.png" % [k, t[0]])
	main.queue_free()
	await frames(3)
	Weather.reset()
	Village.forced = -1
	DayNight.forced = -1
	quit()


## Day or night, then the weather tint at its newest state; a few frames so the
## icon and the tint are drawn.
func light(main: Node, w: Node, t: float) -> void:
	main.day_night.time = t
	main.day_night._update_look()
	w.load_time(maxf(w.time, 1.0))
	await frames(5)


func shot(file: String) -> void:
	motion(Vector2(250, 120))   # the mouse away from any hover UI
	await frames(4)
	root.get_texture().get_image().save_png(out + file)
	print("SHOT ", out + file)


## A town to look at: a Keep and a few Houses, a Farm, a Storehouse and a
## Woodcutter, with village mode on so the quest panel sits under the stock bar.
func town(map_id: String) -> Node:
	MapCatalog.pending_new = map_id
	var main: Node = await new_main()
	for r in ["wood", "stone", "food", "gold"]:
		main.economy.resources.stock[r] = 999.0
	var st: Array = main.map_data.start_camera_tile
	var k := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	main.economy.try_place(main.catalog.get_type("keep"), k)
	var want := ["house", "house", "farm", "house", "storehouse", "house", "woodcutter", "house"]
	var placed := 0
	for ring in range(3, 9):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if placed >= want.size() or maxi(absi(dx), absi(dy)) != ring:
					continue
				var at := k + Vector2i(dx, dy)
				if main.economy.try_place(main.catalog.get_type(want[placed]), at) == "":
					placed += 1
	main.camera.jump_to(Vector2(k) * 16.0 + Vector2(16, 16))
	check(placed >= 7, "%s: %d buildings placed" % [map_id, placed])
	return main
