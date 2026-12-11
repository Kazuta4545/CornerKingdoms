extends SceneTree
## Screenshot of building sites (construction stage C1): a finished House, a
## House site at 60% and one at 0%, on the meadow map. Needs a window, not
## --headless (art_shot.gd's pattern; the run pops the window up for a second).
##   godot --path . -s res://tests/construction_shot.gd -- --out=C:/path/site
## Writes <out>_1x.png (the 256 px canvas) and <out>_2x.png (the window).

const ConstructionScript := preload("res://scripts/construction.gd")
const Village := preload("res://scripts/village.gd")

const KEEP_AT := Vector2i(12, 9)
const FINISHED := Vector2i(2, 2)   ## a House that is already there
const AT_60 := Vector2i(5, 2)      ## a site 60% of the way
const AT_0 := Vector2i(8, 2)       ## a site just placed


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	SettingsStore.default_path = "user://construction_shot.cfg"
	ConstructionScript.forced = 1
	Village.forced = 0   # the plain town: nothing else on the ground
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.set_process(false)   # the sites stay at the progress this script sets
	var e: Economy = main.economy
	for id in e.resources.ids:
		e.resources.caps.erase(id)
		e.resources.stock[id] = 999.0
	e.base_population = 200
	var keep: Dictionary = main.catalog.get_type("keep")
	for at in [KEEP_AT, Vector2i(20, 9), Vector2i(28, 20), Vector2i(10, 22), Vector2i(24, 30)]:
		var why: String = e.try_place(keep, at)
		print("keep at %s: %s" % [at, "ok" if why == "" else why])
		if why == "":
			break
	main.territory.bonus = 99.0
	main.territory._dirty = true
	main.camera.set_cam(Vector2i.ZERO)
	var c = main.town.construction
	var house: Dictionary = main.catalog.get_type("house")
	# 1. A House that finished (its site is gone, the House stands).
	print("house: ", e.try_place(house, FINISHED))
	c.tick(20.0)
	# 2. A site 60% of the way (6.9 of 11.5 s).
	print("site 60%: ", e.try_place(house, AT_60))
	c.tick(6.9)
	# 3. A site just placed (0%).
	print("site 0%: ", e.try_place(house, AT_0))
	for cell in [FINISHED, AT_60, AT_0]:
		var id: int = main.model.building_at(cell)
		if id == 0:
			print("  %s: nothing there" % cell)
			continue
		print("  %s: %s %s" % [cell, main.model.get_building(id).type, e.building_status(id)])
	main.view.queue_redraw()
	await create_timer(0.6, true, false, true).timeout   # let the window settle
	for _i in 4:
		await RenderingServer.frame_post_draw
	main.view.queue_redraw()
	await RenderingServer.frame_post_draw
	if out != "":
		root.get_texture().get_image().save_png(out + "_1x.png")
		root.size = Vector2i(512, 512)
		root.position = DisplayServer.screen_get_usable_rect().end - root.size
		for _i in 10:
			await RenderingServer.frame_post_draw
		var grab := DisplayServer.screen_get_image_rect(Rect2i(root.position, root.size))
		if grab:
			grab.save_png(out + "_2x.png")
		print("saved ", out, "_1x.png / ", out, "_2x.png")
	ConstructionScript.forced = -1
	Village.forced = -1
	quit()
