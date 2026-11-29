extends SceneTree
## Screenshots of the RTS features at 1x (needs a window, not --headless):
##   godot --path . -s res://tests/rts_shot.gd -- --out=C:/path/prefix
## Writes <prefix>_start.png (camera + minimap, Keep tool), _ring.png (ring +
## green highlight), _ring_red.png ("Outside influence"), _party.png (selected
## party), _combat.png (fight with HP bars), _cleared.png (cleared cave).

var out := ""
var main: Node


func _initialize() -> void:
	_run.call_deferred()


func motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	root.push_input(e)


func shot(name: String) -> void:
	for _i in 3:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s_%s.png" % [out, name])
	print("saved %s_%s.png" % [out, name])


## Screen pixel of the middle of tile `c` with the current camera.
func screen_of(c: Vector2i) -> Vector2:
	return Vector2(c * 16) + Vector2(8, 8) - Vector2(main.camera.cam)


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	SettingsStore.default_path = "user://test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	main.view.animate = false
	main.army.animate = false
	main.caves.set_process(false)
	motion(screen_of(Vector2i(25, 21)))
	await process_frame
	await process_frame
	await shot("start")

	# Keep + a small town, ring visible, green highlight on a free spot.
	e.try_place(cat.get_type("keep"), Vector2i(22, 18))
	for id in e.resources.ids:
		e.resources.stock[id] = 200.0
	for s in [["house", Vector2i(19, 17)], ["farm", Vector2i(26, 18)], ["storehouse", Vector2i(21, 22)],
			["woodcutter", Vector2i(22, 22)], ["barracks", Vector2i(26, 21)], ["house", Vector2i(18, 21)]]:
		var why := e.try_place(cat.get_type(s[0]), s[1])
		if why != "":
			print("could not place %s: %s" % [s[0], why])
	main.toolbar.select_index(1)   # Farm
	motion(screen_of(Vector2i(24, 24)))
	await process_frame
	await shot("ring")
	motion(screen_of(Vector2i(30, 24)))
	await process_frame
	await shot("ring_red")
	main.toolbar.deselect()

	# A selected party next to the Barracks.
	var party: Array = main.army.spawn_party("melee", 3, Vector2i(26, 23))
	main.army.spawn_party("ranged", 3, Vector2i(23, 25))
	main.army.click_select(party[0].pos)
	main.army.queue_redraw()
	main._on_soldiers_changed(0)
	motion(Vector2(128, 120))
	await shot("party")

	# Combat at Mossy Hollow: move the camera there, put soldiers next to the wave.
	var cave: Dictionary = main.caves.get_cave("hollow")
	main.caves.tick(0.0)
	main.camera.jump_to(cave.center * 16)
	var foes: Array = main.army.enemies().filter(func(u): return u.cave == "hollow")
	var near: Vector2i = main.army.tile_of(foes[0]) + Vector2i(-2, 2)
	var squad: Array = main.army.spawn_party("melee", 3, near)
	var archers: Array = main.army.spawn_party("ranged", 3, near + Vector2i(-3, 1))
	main.army.order_attack(squad, foes[0])
	main.army.order_attack(archers, foes[0])
	for _i in 70:
		main.army.step(1.0 / 30.0)
	main.army.queue_redraw()
	main._on_soldiers_changed(0)
	await shot("combat")

	# Cleared cave (stock below the cap so the reward shows).
	for id in e.resources.ids:
		e.resources.stock[id] = 40.0
	for u in main.army.enemies().filter(func(u): return u.cave == "hollow"):
		main.army.kill(u)
	for _w in 4:
		main.caves.tick(10.0)
		for u in main.army.enemies().filter(func(u): return u.cave == "hollow"):
			main.army.kill(u)
	main.caves.tick(0.1)
	main.army.queue_redraw()
	await shot("cleared")
	quit(0)
