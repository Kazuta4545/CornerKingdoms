extends "res://tests/test_base.gd"
## Where the enemy camps stand on each played map, as in the real game (village
## mode, trees on): the whole 48 x 64 map at 1x in a 768 x 1024 view with the UI
## hidden, plus one CAMP line per camp (name, centre tile, land radius) and one
## CAVE line per cave, so a sheet can ring and name them (tools: PIL, scratch).
## Not a suite. Needs a window (not --headless):
##   xvfb-run -s "-screen 0 1024x1100x24" godot --path . -s res://tests/camp_shot.gd -- --out=/abs/dir [--tag=now]
## Writes <out>/camps_<tag>_<map>.png, 768 x 1024 each.

const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const MAPS := ["meadow", "glacier_teeth", "ashfall_caldera"]


func _initialize() -> void:
	var out := "res://screenshots"
	var tag := "now"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--tag="):
			tag = a.substr(6)
	SettingsStore.default_path = "user://camp_shot.cfg"
	Village.forced = 1
	TreesScript.forced = 1
	root.content_scale_size = Vector2i(768, 1024)
	DisplayServer.window_set_size(Vector2i(768, 1024))
	for map_id in MAPS:
		MapCatalog.pending_new = map_id
		var main: Node = await new_main()
		main.set_process(false)
		main.caves.set_process(false)
		main.raids.set_process(false)
		main.army.animate = false
		main.camera.set_zoom_index(main.camera.index_of(1.0))
		main.camera.set_cam(Vector2i(0, 0))
		main.ui_layer.visible = false
		var t = main.towns[0]
		for c in t.camps.camps:
			print("CAMP %s|%s|%d,%d|%.1f" % [map_id, str(c.name), roundi(c.center.x), roundi(c.center.y), t.camps.ring()])
		for cave in main.caves.caves:
			print("CAVE %s|%s|%d,%d" % [map_id, str(cave.get("name", cave.id)), roundi(cave.center.x), roundi(cave.center.y)])
		print("TREES %s|%d" % [map_id, t.trees.trees.size() if t.trees else 0])
		await frames(8)
		root.get_texture().get_image().save_png("%s/camps_%s_%s.png" % [out, tag, map_id])
		print("SHOT %s" % map_id)
		main.free()
		await frames(2)
	MapCatalog.pending_new = ""
	Village.forced = -1
	TreesScript.forced = -1
	finish("camp shots")
