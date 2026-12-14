extends "res://tests/test_base.gd"
## Screenshots of the night ambience per biome (Jamie, 2026-12-14): each played
## map at night (day_night.load_time(480.0)), desktop 256 x 256 and iPhone 13
## portrait (256 x 497). Needs a window:
##   godot --path . -s res://tests/night_ambience_shot.gd -- --out=C:/path/prefix
## meadow: fireflies; glacier_teeth: frost motes; ashfall_caldera: lava pools.

const Village := preload("res://scripts/village.gd")
const DayNightScript := preload("res://scripts/day_night.gd")
const Layout := preload("res://scripts/phone_layout.gd")
const TILE := 16
const MAPS := ["meadow", "glacier_teeth", "ashfall_caldera"]


func _initialize() -> void:
	var out := "res://screenshots/night_ambience"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	SettingsStore.default_path = "user://night_ambience_shot.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	Village.forced = 1
	DayNightScript.forced = 1
	Look.reset()
	for id in MAPS:
		MapCatalog.pending_new = id
		var main: Node = await new_main()
		main.set_process(false)
		main.army.animate = false
		for n in ["caves", "raids", "research", "dungeons"]:
			main.get(n).set_process(false)
		main.day_night.set_process(false)
		for r in main.economy.resources.ids:
			main.economy.resources.stock[r] = 9999.0
		var st: Array = main.map_data.get("start_camera_tile", [24, 40])
		var start := Vector2i(int(st[0]), int(st[1]))
		main.economy.try_place(main.catalog.get_type("keep"), start - Vector2i(1, 1))
		for p in [["house", Vector2i(-4, -1)], ["house", Vector2i(3, -1)], ["farm", Vector2i(-4, 4)], ["house", Vector2i(3, 4)]]:
			main.economy.try_place(main.catalog.get_type(str(p[0])), start + Vector2i(p[1]))
		var focus := Vector2(start) * TILE + Vector2(8, 8)
		if id == "ashfall_caldera":
			var wr: Array = main.map_data.water[0]
			focus = Vector2(float(wr[0]) + float(wr[2]) * 0.5, float(wr[1]) + float(wr[3]) * 0.5) * TILE
		main.camera.jump_to(focus)
		main.day_night.load_time(480.0)
		main.day_night._update_look()
		await frames(6)
		_save(out + "_" + id + "_desktop.png")
		# iPhone 13 portrait: 390 x 664 css at dpr 3 -> a 256 x 497 canvas.
		root.content_scale_size = Vector2i(Layout.BASE, 497)
		root.size = Vector2i(Layout.BASE * 2, 497 * 2)
		main.apply_phone_layout(Layout.plan(Vector2i(1170, 1992), 3.0, true))
		main.camera.jump_to(focus)
		main.day_night._update_look()
		await frames(6)
		_save(out + "_" + id + "_portrait.png")
		root.content_scale_size = Vector2i(256, 256)
		root.size = Vector2i(256, 256)
		main.queue_free()
		await frames(3)
	MapCatalog.pending_new = ""
	Village.forced = -1
	DayNightScript.forced = -1
	Look.reset()
	finish("night ambience shots")


func _save(path: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("saved %s %s" % [path, img.get_size()])
