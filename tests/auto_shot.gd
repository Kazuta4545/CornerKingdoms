extends "res://tests/test_base.gd"
## Screenshots for the Auto job assignment chat (needs a real window, NOT headless):
##   screenshots/auto_panel_off.png       People panel: Auto + Always OFF, 5 idle villagers, hover on Auto
##   screenshots/auto_panel_pressed.png   after one click on Auto: jobs filled, "Auto: ..." on both lines
##   screenshots/auto_panel_latch_on.png  Always ON (gold, pressed), hover on the switch
##   screenshots/auto_panel_food_hint.png nobody idle, Food short: the hint on the info line
##   screenshots/auto_panel_hit_areas.png the touch hit areas (magenta, drawn by this script only)
##                                        around the buttons, which keep their old size
##   screenshots/auto_panel_tip_after_press.png  right after an Auto press the pointer moves to
##                                        Always: its tip shows at once (no 3 s result line)
##   xvfb-run -a godot --path . --rendering-driver opengl3 -s res://tests/auto_shot.gd
## Uses user://test_auto_shot.cfg, never the real files.

const PATH := "user://test_auto_shot.cfg"
const Village := preload("res://scripts/village.gd")


func shot(file: String, mouse: Vector2) -> void:
	motion(mouse)
	await frames(4)
	root.get_texture().get_image().save_png("res://screenshots/" + file)
	print("SHOT ", file)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	Village.forced = 1
	var main: Node = await new_main()
	main.camera.jump_to(Vector2(23 * 16 + 8, 19 * 16 + 8))
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 500.0
	for step in [["keep", Vector2i(22, 18)], ["house", Vector2i(19, 17)], ["storehouse", Vector2i(21, 22)],
			["woodcutter", Vector2i(22, 22)], ["farm", Vector2i(26, 15)], ["quarry", Vector2i(18, 21)],
			["market", Vector2i(26, 21)]]:
		var why: String = main.economy.try_place(main.catalog.get_type(step[0]), step[1])
		if why != "":
			print("place %s: %s" % [step[0], why])
	var j: Jobs = main.economy.jobs
	j.pool = 5
	for job in j.ids():
		j.assigned[job] = 0
	main.economy.resources.caps = {"food": 100.0, "wood": 100.0, "stone": 100.0, "gold": 100.0}
	main.economy.resources.stock["food"] = 12.0
	main.economy.resources.stock["wood"] = 40.0
	main.economy.resources.stock["stone"] = 20.0
	main.economy.resources.stock["gold"] = 60.0
	main.toolbar.close_shop()
	main.village.toggle_people()
	await frames(6)
	var panel = main.village.people_panel
	main.village.achievements._queue.clear()
	main.village.achievements.toast.visible = false
	await shot("auto_panel_off.png", panel.auto_button.get_global_rect().get_center())
	click_control(panel.auto_button)
	await frames(3)
	await shot("auto_panel_pressed.png", Vector2(250, 250))
	# Everybody works now: switch the latch ON and hover it.
	click_control(panel.latch_button)
	await frames(3)
	await shot("auto_panel_latch_on.png", panel.latch_button.get_global_rect().get_center())
	click_control(panel.latch_button)
	await frames(2)
	# The hit areas, outlined by an overlay that only this script adds.
	var overlay := Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.size = Vector2(256, 256)
	overlay.z_index = 50
	var rects := [panel.auto_button, panel.latch_button, panel.close_button]
	for g in panel.rows:
		if panel.rows[g].minus:
			rects.append(panel.rows[g].minus)
			rects.append(panel.rows[g].plus)
	overlay.draw.connect(func():
		for b in rects:
			overlay.draw_rect(b.get_global_rect(), Color(1, 0, 1, 0.9), false, 1.0))
	panel.add_sibling(overlay)
	await shot("auto_panel_hit_areas.png", Vector2(250, 250))
	overlay.queue_free()
	# Right after a press, the pointer moves to Always: its tip, not the result.
	for job in j.ids():
		j.assigned[job] = 0
	main.economy.resources.stock["food"] = 12.0
	await frames(2)
	click_control(panel.auto_button)
	await frames(2)
	await shot("auto_panel_tip_after_press.png", panel.latch_button.get_global_rect().get_center())
	# Nobody idle, Food short, a Farmer slot free: the hint.
	for job in j.ids():
		j.assigned[job] = 0
	j.pool = 3
	j.set_count("miner", 2)
	j.set_count("woodcutter", 1)
	await create_timer(3.2).timeout   # (the Auto result line goes away first)
	panel._hover = ""
	main.village.achievements._queue.clear()
	main.village.achievements.toast.visible = false
	await shot("auto_panel_food_hint.png", Vector2(250, 250))
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	quit(0)
