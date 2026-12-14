extends "res://tests/test_base.gd"
## Polish D4b QoL screenshots (a REAL window, not --headless):
##   godot --path . -s res://tests/d4_qol_shot.gd [-- --out=C:/dir/]
## Desktop 256 x 256 and iPhone 13 portrait (256 x 497), by day and by night:
##   d4_redframe_*      the minimap's red frame while raiders are in the town
##   d4_amberfood_*     the Food number amber under a minute left
##   d4_costhover_*     the hover box with an unaffordable cost part in red (desktop)
##   d4_costphone_*     the phone info line with an unaffordable part in red
##   d4_flag310_*       an army flag saying 3/10 (3 ready, 7 training)
## Uses user://test_d4_qol_shot.cfg, never the real settings.

const PATH := "user://test_d4_qol_shot.cfg"
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const OUT := "C:/Users/jamie/prompts/ck-polish/shots/d4/"

var out := OUT
var main: Node
var farm_id := 0
var flag_tile := Vector2i(24, 44)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	if not out.ends_with("/"):
		out += "/"
	DirAccess.make_dir_recursive_absolute(out)
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	DayNight.forced = 1
	main = await new_main()
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.army.animate = false
	main.view.animate = false
	main.toolbar.deselect()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 900.0
	for step in [["keep", Vector2i(22, 38)], ["house", Vector2i(19, 37)], ["house", Vector2i(19, 40)],
			["farm", Vector2i(26, 37)], ["storehouse", Vector2i(26, 43)], ["woodcutter", Vector2i(26, 40)],
			["barracks", Vector2i(27, 40)], ["house", Vector2i(20, 43)]]:
		_place(step[0], step[1])
	await frames(10)
	farm_id = main.model.building_at(Vector2i(26, 37))
	main.camera.jump_to(Vector2(23 * 16, 39 * 16))
	main.show_message("", 0.0)
	main.set_process(false)           # freeze the town: each shot is set by hand
	main.stock_label.set_process(false)
	main.day_night.load_time(180.0)
	main.day_night._update_look()

	# --- desktop 256 x 256
	root.size = Vector2i(256, 256)
	root.content_scale_size = Vector2i(256, 256)
	await frames(4)
	await desktop_shots()

	# --- iPhone 13 portrait (256 x 497), the phone deck
	var p: Dictionary = PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)
	await frames(8)
	await phone_shots(canvas_size())

	main.free()
	Village.forced = -1
	DayNight.forced = -1
	Look.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	print("D4 QoL shots written to ", out)
	quit()


func canvas_size() -> Vector2i:
	var p: Dictionary = PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	return Vector2i(256, int(p.height))


func _place(type: String, at: Vector2i) -> void:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	if why != "":
		print("place %s at %s: %s" % [type, at, why])


func _set_time(t: float) -> void:
	main.day_night.load_time(t)
	main.day_night._update_look()
	await frames(3)


func _spawn_raider() -> bool:
	var rs: Array = main.raids.spawn({"cave": "hollow", "left": 0.0, "level": 1, "kinds": ["skeleton"],
		"name": "Hollow Crypt", "noun": "skeletons"})
	return not rs.is_empty() and not main.raids.raiders().is_empty()


func _kill_raiders() -> void:
	for u in main.raids.raiders().duplicate():
		main.army.kill(u)
	main.hud.minimap.raid_flash = 0.0
	main.hud.minimap.raid_sides = []
	if main.vfx != null:
		main.vfx.clear()


func _set_amber_food() -> void:
	var eco: Economy = main.economy
	if eco.jobs != null:
		eco.jobs.pool = 25       # 25 eaters at 0.05 Food/s = -1.25/s with the Farm's yield off
	if farm_id != 0:
		eco.boost[farm_id] = 0.0
	eco.resources.stock["food"] = 30.0
	var secs: float = eco.food_seconds_left()
	main.stock_label.refresh(eco)
	main.stock_label._process(0.5)   # let any D3 pop settle: the amber resting colour
	print("amber food: seconds left %.1f, low_food=%s colour #%s" % [secs, str(main.stock_label.low_food),
		main.stock_label.amount_label("food").get_theme_color("font_color").to_html(false)])


func _desktop_redframe() -> void:
	if not _spawn_raider():
		print("red frame desktop: no raider spawned")
		return
	Look.reduce_motion = true   # steady red: a still catches the frame on
	main.camera.jump_to(Vector2(23 * 16, 39 * 16))
	await frames(4)
	await _phase_pair("d4_redframe_desktop")
	_kill_raiders()
	Look.reset()
	main._message_left = 0.0
	main._show_selection_status()
	await frames(3)


func _desktop_flag() -> void:
	var tiles: Array = main.army.free_tiles_near(Vector2i(24, 44), 10, [], null, 400, true)
	var spot := Vector2i(24, 44)
	for t in tiles:
		if main.model.is_free(t) and main.army.walkable(t):
			spot = t
			break
	flag_tile = spot
	var f: Dictionary = main.armies.create_pending("melee", flag_tile, 10)
	if f.is_empty():
		print("flag: could not create a pending flag")
		return
	var fid := int(f.id)
	var n := 0
	for t in tiles:
		if t == flag_tile or not main.army.walkable(t):
			continue
		main.army.spawn("melee", t, {"army": fid})
		n += 1
		if n >= 3:
			break
	main.armies.set_pending(fid, 7)
	main.camera.jump_to(Vector2(flag_tile) * 16.0 + Vector2(8, 8))
	main.town.flags_view.queue_redraw()
	print("flag 3/10: %s ready, %d spawned, says '%s'" % [str(main.armies.count_of(fid)), n,
		main.town.flags_view.flag_text(main.armies.flag_of(fid))])
	await frames(4)


func desktop_shots() -> void:
	print("desktop shots")
	# 1. the minimap's red frame
	await _desktop_redframe()
	# 2. amber Food
	_set_amber_food()
	await frames(3)
	await _phase_pair("d4_amberfood_desktop")
	# 3. red cost parts in the hover box (wood 90, stone 0: only 10S is short)
	main.economy.resources.stock["wood"] = 90.0
	main.economy.resources.stock["stone"] = 0.0
	main.economy.resources.stock["gold"] = 0.0
	var bi: int = main.toolbar.type_ids().find("barracks")
	main.toolbar.set_locked({})
	motion(Vector2(250, 120))
	main.toolbar._on_hover(bi)
	print("hover cost: %s" % str(main.toolbar.info_lines().map(func(l): return l.text)))
	await frames(4)
	await _phase_pair("d4_costhover_desktop")
	main.toolbar.hide_info()
	# 4. the 3/10 flag
	await _desktop_flag()
	await _phase_pair("d4_flag310_desktop")


func phone_shots(canvas: Vector2i) -> void:
	print("phone shots")
	main.toolbar.deselect()
	await frames(3)
	# 1. the minimap's red frame
	if _spawn_raider():
		Look.reduce_motion = true
		main.camera.jump_to(Vector2(23 * 16, 39 * 16))
		await frames(5)
		await _phase_pair("d4_redframe_phone")
		_kill_raiders()
		Look.reset()
		main._message_left = 0.0
		main._show_selection_status()
		await frames(3)
	else:
		print("red frame phone: no raider spawned")
	# 2. amber Food
	_set_amber_food()
	await frames(4)
	await _phase_pair("d4_amberfood_phone")
	# 3. red cost parts on the phone info line
	main.economy.resources.stock["wood"] = 90.0
	main.economy.resources.stock["stone"] = 0.0
	main.toolbar.set_locked({})
	main.toolbar.select_id("barracks")
	motion(Vector2(128, 300))   # over the deck, not the map: no placement ghost in the shot
	await frames(6)
	print("phone info: %s" % str(main.phone_deck.info_label.text).replace("\n", " | "))
	await _phase_pair("d4_costphone_phone")
	main.toolbar.deselect()
	await frames(3)
	# 4. the 3/10 flag
	main.camera.jump_to(Vector2(flag_tile) * 16.0 + Vector2(8, 8))
	main.town.flags_view.queue_redraw()
	await frames(5)
	await _phase_pair("d4_flag310_phone")


## Day and night shots of whatever is on screen now: tag_day.png / tag_night.png.
func _phase_pair(tag: String) -> void:
	for phase in [["day", 180.0], ["night", 480.0]]:
		await _set_time(float(phase[1]))
		_save("%s_%s.png" % [tag, str(phase[0])])


func _save(file: String) -> void:
	var img: Image = root.get_texture().get_image()
	img.save_png(out + file)
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png(out + "3x_" + file)
	print("SHOT ", out + file)
