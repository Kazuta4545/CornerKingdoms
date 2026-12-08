extends "res://tests/test_base.gd"
## Shot of a settlement that has built its own base (stage 2):
##   godot --path . -s res://tests/settlement_shot.gd -- --out=<dir>
## Village mode, camera on the first camp at 2x, one PNG per stage of growth.

const Village := preload("res://scripts/village.gd")


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func _initialize() -> void:
	var dir := "."
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			dir = a.substr(6)
	SettingsStore.default_path = "user://test_settlement_shot.cfg"
	Village.forced = 1
	var main: Node = await new_main()
	Bots.level = "expert"                # 90 s per build, cap 20 (after the load resets it)
	main.army.animate = false
	main.caves.set_process(false)
	main.dungeons.set_process(false)
	main.raids.set_process(false)
	main.show_message("", 0.0)
	var camps = main.towns[0].camps
	var c: Dictionary = camps.camps[0]
	main.camera.set_zoom_index(main.camera.index_of(2.0))
	main.camera.jump_to(c.center * 16.0)
	var every: float = Bots.build_every()
	await frames(20)
	root.get_texture().get_image().save_png(dir.path_join("settlement_0.png"))
	for step in 5:
		for k in step + 1:
			camps.tick(every + 1.0)
		await frames(6)
		root.get_texture().get_image().save_png(dir.path_join("settlement_%d.png" % (step + 1)))
	print("built=", c.built.size(), " cap=", Bots.max_buildings(), " centre=", c.center)
	var img := root.get_texture().get_image()
	var big := img.duplicate()
	big.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
	big.save_png(dir.path_join("settlement_2x.png"))
	print("SHOT ", dir.path_join("settlement_2x.png"), " size ", img.get_size())
	main.free()
	Village.forced = -1
	Bots.level = "intermediate"
	finish("settlement shot")
