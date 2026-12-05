extends "res://tests/test_base.gd"
## Screenshots for the growing map chat (step 9; needs a real window, NOT headless):
##   screenshots/grow_1_before.png      the first map (48 x 40): a small town, every cave
##                                      but one cleared, the minimap at 1 tile per pixel
##   screenshots/grow_2_after.png       right after that cave fell: the status line says
##                                      the land grows, the minimap zooms out (72 x 60), the
##                                      camera stays where it was
##   screenshots/grow_2b_new_land.png   then scrolled onto the new land: its camp and caves
##   screenshots/grow_3_size5_city.png  the 5th size (168 x 140) with a big city (300
##                                      buildings), the minimap showing the whole land
##   each also as *_3x.png (nearest neighbour, 768 x 768) for viewing.
## In every shot it also checks that every UI piece outside the toolbar strip
## (labels, buttons, panels, pictures) ends above y = 208 and inside the window,
## and that the status line's text fits, and prints where the phone check taps
## (menu button, Resume, Save / Load game, shop, House). Last, it saves the
## size-5 game (user://test_savegame.json) for the phone check to load.
##   xvfb-run -a godot --path . --rendering-driver opengl3 -s res://tests/grow_shot.gd
## Uses user://test_grow_shot.cfg, never the real files.

const PATH := "user://test_grow_shot.cfg"
const Village := preload("res://scripts/village.gd")

var main: Node


func shot(file: String) -> void:
	motion(Vector2(128, 120))   # the pointer in the middle, off the UI
	await frames(6)
	quiet_toast()
	await frames(2)
	ui_check(file)
	var img := root.get_texture().get_image()
	img.save_png("res://screenshots/" + file + ".png")
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png("res://screenshots/" + file + "_3x.png")
	print("SHOT ", file, " status: '", main.toolbar._status.text, "'")


## The achievement toast (it would cover the map in every shot) is put away.
func quiet_toast() -> void:
	var a = main.village.achievements
	a._queue.clear()
	a._toast_left = 0.0
	a.toast.visible = false


## Every visible label, button, panel and picture that is not part of the
## toolbar strip ends above y = 208 and inside the 256 x 256 window; the
## status line's text is not cut off.
func ui_check(when: String) -> void:
	var bad: Array = []
	var n := [0]
	_walk(main, bad, n)
	check(n[0] > 10 and bad.is_empty(), "%s: %d UI pieces, all above y = 208 and inside the window %s" % [when, n[0], str(bad)])
	var st: Label = main.toolbar._status
	var w: float = st.get_theme_font("font").get_string_size(st.text, HORIZONTAL_ALIGNMENT_LEFT, -1, st.get_theme_font_size("font_size")).x
	check(w <= st.size.x + 0.5, "%s: the status line's text fits (%.0f of %.0f px: '%s')" % [when, w, st.size.x, st.text])
	print("UI %s: %d pieces outside the toolbar strip, %d end below y = 208 or outside the window; status text %.0f of %.0f px" % [when, n[0], bad.size(), w, st.size.x])


func _walk(n: Node, bad: Array, count: Array) -> void:
	if n == main.toolbar or n == main.menu:
		return   # the toolbar strip itself sits from y = 208; the pause menu is closed in the shots
	if n is CanvasItem and not n.is_visible_in_tree():
		return
	if n is Control and n.size.x > 0.0 and n.size.y > 0.0 and \
			(n is Label or n is BaseButton or n is Panel or n is PanelContainer or n is TextureRect or n is NinePatchRect):
		count[0] += 1
		var r: Rect2 = n.get_global_rect()
		if r.end.y > 208.0 + 0.01 or r.position.x < -0.01 or r.position.y < -0.01 or r.end.x > 256.01:
			bad.append("%s %s" % [n.name, r])
	for c in n.get_children():
		_walk(c, bad, count)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	Village.forced = 1
	main = await new_main()
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.research.set_process(false)
	main.economy.base_storage = -1.0
	main.economy.update_caps()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 900.0
	# A small town round the Keep.
	for step in [["keep", Vector2i(22, 18)], ["house", Vector2i(19, 17)], ["house", Vector2i(19, 20)], ["storehouse", Vector2i(26, 21)],
			["woodcutter", Vector2i(25, 21)], ["farm", Vector2i(26, 15)], ["quarry", Vector2i(18, 23)], ["road", Vector2i(23, 21)],
			["road", Vector2i(23, 22)], ["road", Vector2i(23, 23)], ["barracks", Vector2i(20, 25)]]:
		var why: String = main.economy.try_place(main.catalog.get_type(step[0]), step[1])
		if why != "":
			print("place %s: %s" % [step[0], why])
	main.toolbar.close_shop()
	# Every cave but the one nearest the Keep is cleared; the view shows the town and that cave.
	var kc := Vector2(23.5, 19.5)
	var caves: Array = main.caves.caves.duplicate()
	caves.sort_custom(func(a, b): return a.center.distance_to(kc) < b.center.distance_to(kc))
	for c in caves.slice(1):
		clear_cave(main, c.id)
	await frames(2)
	var last: Dictionary = caves[0]
	main.camera.jump_to(Vector2(23 * 16 + 8, 21 * 16))   # the town
	main.show_message("", 0.0)
	await frames(120)   # quests and hints catch up (they look every second or so)
	await shot("grow_1_before")
	print("phone: menu button ", main.toolbar.menu_button.get_global_rect(), " shop button ", main.toolbar.shop_button.get_global_rect(),
		" minimap ", main.hud.minimap.get_global_rect())
	main.open_menu()
	await frames(2)
	print("phone: Resume ", main.menu.resume_button.get_global_rect(), " Save game ", main.menu.save_button.get_global_rect(), " Load game ", main.menu.load_button.get_global_rect())
	# A web build has no Exit button, grip or pin (pause_menu.gd, toolbar.gd:
	# WindowSizer.is_web()): the same layout here, for the phone check's taps.
	var web_hidden: Array = [main.menu.exit_button, main.toolbar.grip_button, main.toolbar.pin_button].filter(func(c): return c != null and c.visible)
	for c in web_hidden:
		c.visible = false
	await frames(2)
	print("phone (web layout): Resume ", main.menu.resume_button.get_global_rect(), " Save game ", main.menu.save_button.get_global_rect(),
		" Load game ", main.menu.load_button.get_global_rect(), " shop icon ", main.toolbar.shop_toggle.get_global_rect(),
		" menu button ", main.toolbar.menu_button.get_global_rect())
	for c in web_hidden:
		c.visible = true
	main.menu.close()
	await frames(2)
	# The last cave falls: the land grows at the end of that frame.
	clear_cave(main, last.id)
	await frames(3)
	check(main.growth.level == 1 and main.model.bounds.size == Vector2i(72, 60), "the land grew to 72 x 60")
	await shot("grow_2_after")
	var camp: Dictionary = main.town.camps.camps.filter(func(c): return c.has("mult"))[0]
	main.camera.jump_to(Vector2(camp.center) * 16.0 + Vector2(0, 24))
	await shot("grow_2b_new_land")
	# Four more growths, then a big city (the land bonus lets it reach out).
	for k in 4:
		for c in main.caves.caves.filter(func(x): return not x.cleared):
			clear_cave(main, c.id)
		await frames(3)
	check(main.growth.level == 5 and main.model.bounds.size == Vector2i(168, 140), "the 5th size, 168 x 140")
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 99999.0   # the city is paid like any other (as in grow_perf)
	var placed := build_city(300)
	check(placed >= 280, "a big city: %d buildings" % placed)
	main.camera.jump_to(Vector2(23 * 16 + 8, 19 * 16 + 8))
	main.show_message("", 0.0)
	await frames(120)
	await shot("grow_3_size5_city")
	main.toolbar.open_shop()
	await frames(2)
	var hi: int = main.toolbar.type_ids().find("house")
	var house_btn: Control = main.toolbar._buttons[hi] if hi >= 0 else null
	print("phone: House button ", house_btn.get_global_rect() if house_btn and house_btn.is_visible_in_tree() else "(not shown)")
	main.toolbar.close_shop()
	# The phone check loads this game (the 5th size, the big city) from its save.
	var err: String = main.save_game("manual")
	print("phone: size-5 save ", "written" if err == "" else err, " at ", ProjectSettings.globalize_path(SaveGame.path_for("manual")))
	main.free()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("grow shots")


## Houses, Farms, Woodcutters and Roads ring by ring from the Keep, as in
## tests/grow_perf.gd.
func build_city(n: int) -> int:
	main.territory.bonus = 999.0
	main.territory._dirty = true
	var land: Rect2i = main.model.bounds
	var types := ["house", "farm", "house", "woodcutter", "road", "house"]
	var placed := 0
	var center := Vector2i(23, 19)
	for r in range(3, 200, 3):
		for y in range(center.y - r, center.y + r + 1, 3):
			for x in range(center.x - r, center.x + r + 1, 3):
				if placed >= n:
					break
				if maxi(absi(x - center.x), absi(y - center.y)) != r:
					continue
				var c := Vector2i(x, y)
				if not land.has_point(c):
					continue
				var tp: String = types[placed % types.size()]
				if main.economy.try_place(main.catalog.get_type(tp), c) == "":
					placed += 1
	main.territory.bonus = 0.0
	main.territory._dirty = true
	return placed
