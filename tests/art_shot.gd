extends SceneTree
## Screenshot of the real game with every building type placed, a selected
## building and a hover highlight, at 1x (256 px viewport) and 2x (512 px
## window read back from the screen). Needs a window, not --headless.
##   godot --path . -s res://tests/art_shot.gd -- --out=C:/path/prefix
## Writes <prefix>_1x.png and <prefix>_2x.png.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var e: Economy = main.economy
	for id in e.resources.ids:
		e.resources.stock[id] = 999.0  # set directly: add() stops at the storage cap
	# Keep first (free), whole map buildable, camera on the top-left screen.
	e.try_place(main.catalog.get_type("keep"), Vector2i(12, 9))
	main.territory.bonus = 99.0
	main.territory._dirty = true
	main.camera.set_cam(Vector2i.ZERO)
	var spots := [
		["house", Vector2i(1, 2)], ["house", Vector2i(4, 2)], ["farm", Vector2i(8, 2)],
		["farm", Vector2i(11, 2)], ["storehouse", Vector2i(2, 6)], ["woodcutter", Vector2i(3, 6)],
		["woodcutter", Vector2i(2, 7)], ["quarry", Vector2i(6, 7)], ["market", Vector2i(10, 7)],
		["manor", Vector2i(14, 2)],
		["woodcutter", Vector2i(14, 10)],  # idle: no storehouse next to it (red dot)
		["pond", Vector2i(0, 10)], ["pond", Vector2i(1, 10)], ["pond", Vector2i(0, 11)],
		["pond", Vector2i(1, 11)], ["pond", Vector2i(3, 11)],
	]
	for x in range(1, 14):
		spots.append(["road", Vector2i(x, 4)])      # straight road under the houses
	for y in range(5, 7):
		spots.append(["road", Vector2i(13, y)])     # corner, then down
	for s in spots:
		var reason := e.try_place(main.catalog.get_type(s[0]), s[1])
		print("place %s at %s: %s" % [s[0], s[1], "ok" if reason == "" else reason])

	main.toolbar.select_index(0)  # House selected
	var hover := Vector2i(5, 10)  # free spot -> green
	for a in OS.get_cmdline_user_args():
		if a == "--invalid":
			hover = Vector2i(5, 7)  # overlaps the Quarry -> red
	var e2 := InputEventMouseMotion.new()
	e2.position = Vector2(hover * 16) + Vector2(8, 8)
	e2.global_position = e2.position
	root.push_input(e2)
	await create_timer(3.0).timeout   # let smoke, crops and villagers move
	for _i in 4:
		await RenderingServer.frame_post_draw
	print("villagers: %d planned, %d outside" % [main.view.walkers.walkers.size(),
		main.view.walkers.walkers.filter(func(w): return main.view.walkers.is_outside(w)).size()])
	print("hover cell ", main.view.hover_cell, " valid=", main.view.hover_is_valid())
	if out != "":
		root.get_texture().get_image().save_png(out + "_1x.png")
		root.size = Vector2i(512, 512)
		root.position = DisplayServer.screen_get_usable_rect().end - root.size
		for _i in 10:
			await RenderingServer.frame_post_draw
		var grab := DisplayServer.screen_get_image_rect(Rect2i(root.position, root.size))
		if grab:
			grab.save_png(out + "_2x.png")
		print("saved ", out, "_1x.png / _2x.png")
	quit()
