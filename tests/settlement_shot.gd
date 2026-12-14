extends "res://tests/test_base.gd"
## Shots of a settlement growing its own base (docs/SETTLEMENTS_PLAN.md stage 6a):
## the first camp on ashfall_caldera at Intermediate, camera at 2x, three stages:
## fresh (nothing built), half its cap, and walled at its cap.
##   godot --path . -s res://tests/settlement_shot.gd -- --out=screenshots
## A real window (no --headless): a few frames per shot, then it closes.

const Village := preload("res://scripts/village.gd")
const MAP := "ashfall_caldera"


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func _initialize() -> void:
	var dir := "screenshots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			dir = a.substr(6)
	SettingsStore.default_path = "user://test_settlement_shot.cfg"
	Village.forced = 1
	MapCatalog.pending_new = MAP
	var main: Node = await new_main()
	Bots.level = "intermediate"          # 150 s per build, cap 12
	main.army.animate = false
	main.caves.set_process(false)
	main.dungeons.set_process(false)
	main.raids.set_process(false)
	main.show_message("", 0.0)
	var camps = main.towns[0].camps
	var c: Dictionary = camps.camps[0]
	c.built.clear()
	c.build_at = Bots.build_every()
	main.camera.set_zoom_index(main.camera.index_of(2.0))
	main.camera.jump_to(c.center * 16.0)
	var cap: int = Bots.max_buildings()
	var every: float = Bots.build_every()
	await frames(20)
	main.show_message("", 0.0)
	_shot(dir.path_join("settlement_s6_fresh.png"), c, cap)
	for k in int(cap / 2):
		camps.tick(every + 1.0)
	await frames(8)
	main.show_message("", 0.0)
	_shot(dir.path_join("settlement_s6_half.png"), c, cap)
	while c.built.size() < cap:
		camps.tick(every + 1.0)
	await frames(8)
	main.show_message("", 0.0)
	_shot(dir.path_join("settlement_s6_full.png"), c, cap)
	main.free()
	Village.forced = -1
	Bots.level = "intermediate"
	finish("settlement shot")


## Saves the window's frame and says what stands in the camp at that moment.
func _shot(path: String, c: Dictionary, cap: int) -> void:
	var img := root.get_texture().get_image()
	img.save_png(path)
	var walls := 0
	for p in c.get("built", []):
		if str(p.get("type", "")) == "wall":
			walls += 1
	print("SHOT %s %s built %d of %d (%d walls), centre %s"
		% [path, str(img.get_size()), c.get("built", []).size(), cap, walls, str(c.center)])
