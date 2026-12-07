extends SceneTree
## Screenshots of the army flags (needs a REAL window, not --headless):
##   godot --path . -s res://tests/flags_shot.gd -- --out=C:/path/prefix
## Writes <prefix>_town.png (world flag + corner flags + counts), _pull.png
## (a pull in progress: the ring and the number) and _dungeon.png (the army's
## flag and corner flag inside a dungeon).

var out := "screenshots/flags"
var main: Node


func _initialize() -> void:
	_run.call_deferred()


func shot(name: String) -> void:
	for _i in 3:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s_%s.png" % [out, name])
	print("saved %s_%s.png" % [out, name])


func screen_of(c: Vector2i) -> Vector2:
	return Vector2(c * 16) + Vector2(8, 8) - Vector2(main.camera.cam)


func motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	root.push_input(e)


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	SettingsStore.default_path = "user://test_flags_shot.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(2)
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	main.view.animate = false
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.set_process(false)
	main.toolbar.deselect()
	main.camera.set_cam(Vector2i(256, 216))

	e.try_place(cat.get_type("keep"), Vector2i(22, 18))
	for id in e.resources.ids:
		e.resources.stock[id] = 300.0
	for s in [["house", Vector2i(19, 17)], ["barracks", Vector2i(26, 18)], ["farm", Vector2i(17, 21)]]:
		var why := e.try_place(cat.get_type(s[0]), s[1])
		if why != "":
			print("could not place %s: %s" % [s[0], why])
	# 6 Shieldmen and 4 Archers waiting by the Barracks, free.
	var tiles: Array = main.army.free_tiles_near(Vector2i(27, 22), 12, [], null, 900, true)
	for i in tiles.size():
		if i < 6:
			main.army.spawn("melee", tiles[i])
		elif i < 10:
			main.army.spawn("ranged", tiles[i])
	var a: Armies = main.armies
	var fm: Dictionary = a.create("melee", Vector2i(23, 24), 5)
	var fr: Dictionary = a.create("ranged", Vector2i(20, 25), 4)
	a.select(int(fr.id))
	main._on_soldiers_changed(0)
	await frames(4)
	motion(Vector2(128, 120))
	await frames(2)
	await shot("town")

	# A pull in progress: the sizing ring around the Barracks, the ghost flag
	# under the pointer and the number it will hold.
	var centre := Vector2(27, 20) * 16.0
	main.view.flags.pull_kind = "melee"
	main.view.flags.pull_origin = centre
	main.view.flags.pull_pos = centre + Vector2(a.ring_radius(6) + 2, 0)
	main.view.flags.pull_count = 6
	main.view.flags.queue_redraw()
	await frames(3)
	await shot("pull")
	main.view.flags.pull_kind = ""
	main.view.flags.pull_count = 0
	main.view.flags.queue_redraw()

	# The same army down a cleared cave: its flag and corner icon in the dungeon.
	var cave: Dictionary = main.caves.get_cave("hollow")
	for _w in 6:
		for u in main.army.enemies().filter(func(x): return x.cave == "hollow"):
			main.army.kill(u)
		main.caves.tick(10.0)
	cave = main.caves.get_cave("hollow")
	print("hollow cleared=", cave.cleared)
	a.select(int(fm.id))
	var sel: Array = a.soldiers_of(int(fm.id))
	main.dungeons.send(sel, cave)
	for _i in 900:
		main.army.step(1.0 / 30.0)
		main.dungeons.tick()
		if main.dungeons.soldiers_inside() >= sel.size():
			break
	print("soldiers inside=", main.dungeons.soldiers_inside(), " viewing=", main.dungeons.viewing)
	if main.dungeons.viewing == "":
		main.dungeons.show_view("hollow")
	await frames(6)
	motion(Vector2(128, 120))
	await frames(2)
	await shot("dungeon")
	quit(0)
