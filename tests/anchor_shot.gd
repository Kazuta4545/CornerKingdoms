extends "res://tests/test_base.gd"
## Shots of the obstacles and the anchored walls (ALIVE stage 6): each played
## map at the 0.5x zoom step over its middle band (the ridges and outcrops; the
## minimap in the corner shows the whole map), then Glacier Teeth at 1x with a
## pass walled by a drag that stopped one tile short of the ridge (carried on
## to it on release) and the wall tool still in hand (the faint anchor marks).
## Not a suite. Needs a window (not --headless):
##   xvfb-run -s "-screen 0 1024x1024x24" godot --path . -s res://tests/anchor_shot.gd -- --out=/abs/dir
## Writes <out>/alive_s6_<map>.png and alive_s6_wall.png, 256 x 256 each.

const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const MAPS := ["meadow", "glacier_teeth", "ashfall_caldera"]
const MARKS_AT := {"meadow": Vector2i(30, 27), "glacier_teeth": Vector2i(16, 32), "ashfall_caldera": Vector2i(14, 31)}


func _initialize() -> void:
	var out := "res://screenshots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	SettingsStore.default_path = "user://anchor_shot.cfg"
	Village.forced = 1
	TreesScript.forced = 1
	for map_id in MAPS:
		MapCatalog.pending_new = map_id
		var main: Node = await new_main()
		main.caves.set_process(false)
		main.raids.set_process(false)
		main.camera.set_zoom_index(main.camera.index_of(0.5))
		main.camera.jump_to(Vector2(24 * 16 + 8, 30 * 16 + 8))
		main.show_message("", 0.0)
		motion(Vector2(250, 250))
		await frames(12)
		root.get_texture().get_image().save_png("%s/alive_s6_%s.png" % [out, map_id])
		print("SHOT %s" % map_id)
		# 1x over a ridge / outcrop with the wall tool in hand: the anchor marks.
		main.camera.set_zoom_index(main.camera.index_of(1.0))
		main.camera.jump_to(Vector2(MARKS_AT[map_id] * 16))
		main.view.select_type(main.catalog.get_type("wall"))
		motion(Vector2(250, 250))
		await frames(6)
		root.get_texture().get_image().save_png("%s/alive_s6_%s_marks.png" % [out, map_id])
		print("SHOT %s marks: %d" % [map_id, main.view.drawn_anchor_marks])
		main.view.select_type({})
		if map_id == "glacier_teeth":
			await _wall_shot(main, out)
		main.free()
		await frames(2)
	MapCatalog.pending_new = ""
	Village.forced = -1
	TreesScript.forced = -1
	finish("anchor shots")


func _wall_shot(main: Node, out: String) -> void:
	main.camera.set_zoom_index(main.camera.index_of(1.0))
	var e: Economy = main.economy
	e.base_storage = -1.0
	for r in e.resources.ids:
		e.resources.caps.erase(r)
		e.resources.stock[r] = 5000.0
	main.territory.bonus = 60.0
	e.try_place(main.catalog.get_type("keep"), Vector2i(23, 39))
	# The east pass of row 32 (x 34-41): drag 41 -> 35, one tile short of the ridge at 33.
	main.camera.jump_to(Vector2(36 * 16, 31 * 16))
	await frames(4)
	main.view.select_type(main.catalog.get_type("wall"))
	var at := func(c: Vector2i) -> Vector2:
		return main.view.get_global_transform_with_canvas() * (Vector2(c * 16) + Vector2(8, 8))
	motion(at.call(Vector2i(41, 32)))
	button(MOUSE_BUTTON_LEFT, at.call(Vector2i(41, 32)), true)
	for x in range(40, 34, -1):
		motion(at.call(Vector2i(x, 32)))
	button(MOUSE_BUTTON_LEFT, at.call(Vector2i(35, 32)), false)
	await frames(4)
	motion(at.call(Vector2i(31, 34)))   # the hover off the line: the marks show
	main.show_message("", 0.0)
	await frames(240)   # the "+Imp" texts rise and fade first (construction is off here: walls, not sites)
	root.get_texture().get_image().save_png("%s/alive_s6_wall.png" % out)
	print("SHOT wall: (34, 32) is %s" % ("walled" if main.model.building_at(Vector2i(34, 32)) != GridModel.NO_BUILDING else "open"))
