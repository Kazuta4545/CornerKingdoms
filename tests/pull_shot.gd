extends SceneTree
## One screenshot of a flag pull in progress, for checking the ring, the ghost
## flag and the lifted roof flag by eye. Needs a REAL window, not --headless:
##   godot --path . -s res://tests/pull_shot.gd -- --out=C:/path/prefix [--portrait]
## Writes <prefix>_pull.png (desktop) or <prefix>_pull_portrait.png.

const PhoneLayout := preload("res://scripts/phone_layout.gd")
const IPHONE_13 := [Vector2i(1170, 1992), 3.0]

var out := "screenshots/pull"
var portrait := false
var main: Node


func _initialize() -> void:
	_run.call_deferred()


func shot(name: String) -> void:
	for _i in 3:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s_%s.png" % [out, name])
	print("saved %s_%s.png" % [out, name])


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		elif arg == "--portrait":
			portrait = true
	SettingsStore.default_path = "user://test_pull_shot.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(2)
	main.toolbar.deselect()
	main.army.animate = false
	main.view.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.set_process(false)
	if portrait:
		var plan: Dictionary = PhoneLayout.plan(IPHONE_13[0], IPHONE_13[1], true)
		root.size = Vector2i(256, plan.height)
		root.content_scale_size = Vector2i(256, plan.height)
		main.apply_phone_layout(plan)
		await frames(3)
	for r in main.economy.resources.ids:
		main.economy.resources.caps[r] = 1.0e9
		main.economy.resources.stock[r] = 300.0
	main.economy.base_population = 40
	# A Barracks on clear ground near the camera, and the view on it.
	var mid := Vector2i(main.camera.cam / 16.0)
	var spot := Vector2i(-1, -1)
	for y in range(maxi(1, mid.y - 6), mini(main.model.height - 3, mid.y + 8)):
		for x in range(maxi(1, mid.x - 6), mini(main.model.width - 3, mid.x + 8)):
			var ok := true
			for dy in 2:
				for dx in 2:
					var c := Vector2i(x + dx, y + dy)
					if not main.model.is_free(c) or not main.army.walkable(c):
						ok = false
						break
				if not ok:
					break
			if ok and spot == Vector2i(-1, -1):
				spot = Vector2i(x, y)
	if spot == Vector2i(-1, -1):
		print("no clear block for the shot")
		quit(1)
		return
	main.model.place("barracks", spot, Vector2i(2, 2))
	var bid: int = main.model.building_at(spot)
	var centre := Vector2(spot) * 16.0 + Vector2(16, 16)
	main.camera.jump_to(centre)
	await frames(4)
	main.view.armed_building = bid
	main.view.flags.pull_kind = "melee"
	main.view.flags.pull_origin = centre
	main.view.flags.pull_pos = centre + Vector2(40, 0)
	main.view.flags.pull_count = 6
	main.view.queue_redraw()
	main.view.flags.queue_redraw()
	await frames(4)
	await shot("pull_portrait" if portrait else "pull")
	quit(0)
