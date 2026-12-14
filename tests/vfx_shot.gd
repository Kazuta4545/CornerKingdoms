extends "res://tests/test_base.gd"
## Screenshots of the action effects (polish D2, scripts/vfx.gd). Needs a REAL
## window (not --headless):
##   godot --path . -s res://tests/vfx_shot.gd [-- --out=C:/dir/]
## PNGs (256 x 256 desktop, 256 x 497 iPhone 13 portrait, day and night):
##   d2_fight_day.png / d2_fight_night.png      a fight: hit sparks, arrow trails, death puffs
##   d2_fight_phone_day.png / _night.png        the same fight on the portrait phone canvas
##   d2_events_day.png                          harvest chips, a fallen building's debris, a rank-up ring
##   d2_cave_night.png                          a cave's gold burst and the minimap's red raid edge
## Every PNG is saved at 1x and again at 3x (nearest neighbour) to read the pixels.
## The vfx layer's own clock is stopped and stepped by hand, so each frame
## catches its particles mid-flight.

const PATH := "user://test_vfx_shot.cfg"
const DayNight := preload("res://scripts/day_night.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const VfxScript := preload("res://scripts/vfx.gd")
const OUT := "C:/Users/jamie/prompts/ck-polish/shots/d2/"

var main: Node
var out := OUT
var keep_at := Vector2i.ZERO


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	if not out.ends_with("/"):
		out += "/"
	DirAccess.make_dir_recursive_absolute(out)
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DayNight.forced = 1
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.vfx.set_process(false)
	main.day_night.load_time(150.0)
	var st: Array = main.map_data.get("start_camera_tile", [24, 40])
	keep_at = Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	for r in main.economy.resources.ids:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 900.0
	main.economy.base_population = 40   # the shot's shops are not blocked by houses
	main.economy.try_place(main.catalog.get_type("keep"), keep_at)
	main.camera.set_zoom_index(main.camera.index_of(1.0))
	main.camera.jump_to(Vector2(keep_at) * 16.0 + Vector2(16, 24))

	await desktop()
	await phone()
	main.queue_free()
	await frames(3)
	DayNight.forced = -1
	Look.reset()
	quit()


func set_canvas(win: Vector2i, dpr: float, touch: bool) -> void:
	var p := PhoneLayout.plan(win, dpr, touch)
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)
	await frames(4)


func canvas_desktop() -> void:
	root.size = Vector2i(256, 256)
	root.content_scale_size = Vector2i(256, 256)
	await frames(4)


## Clear the field (the cave enemies and any leftover fighters).
func clear_units() -> void:
	for u in main.army.units.duplicate():
		if main.army.is_alive(u.uid):
			main.army.kill(u)
	main.army.projectiles.clear()
	main.vfx.clear()


## Save the frame after giving the frozen particles a small age (mid-flight).
func shot(file: String, age := 0.06) -> void:
	main.vfx.step(age)
	motion(Vector2(-100, -100))
	await frames(4)
	var img: Image = root.get_texture().get_image()
	img.save_png(out + file)
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png(out + file.replace(".png", "_3x.png"))
	print("SHOT %s %dx%d  live=%d visible=%d trails=%d" % [file, img.get_width(), img.get_height(),
		main.vfx.live, main.vfx.visible_count(), main.vfx.trail_count()])


func desktop() -> void:
	await canvas_desktop()
	await fight_shot("d2_fight_day.png", 150.0)
	await fight_shot("d2_fight_night.png", 480.0)
	await events_shot()
	await cave_shot("d2_cave_day.png", 150.0)


## A real exchange: Shieldmen and Archers against Orcs, stepped by hand until
## the air is full of sparks, arrows and a body or two.
func fight_shot(file: String, time: float) -> void:
	main.day_night.load_time(time)
	main.day_night._update_look()
	clear_units()
	var centre := keep_at + Vector2i(2, 5)
	main.camera.jump_to(Vector2(centre) * 16.0 + Vector2(8, 8))
	await frames(2)
	var tiles: Array = main.army.free_tiles_near(centre, 16, [], null, 600, true)
	if tiles.size() < 12:
		print("FIGHT: no room (%d tiles)" % tiles.size())
		return
	var mine: Array = []
	var foes: Array = []
	for i in 6:
		mine.append(main.army.spawn("melee" if i % 3 != 2 else "ranged", tiles[i]))
	for i in 6:
		foes.append(main.army.spawn("orc" if i % 3 != 2 else "orc_archer", tiles[tiles.size() - 1 - i]))
	for i in mine.size():
		mine[i]["order"] = "attack"
		mine[i]["target"] = foes[mine.size() - 1 - i].uid
		foes[i]["order"] = "attack"
		foes[i]["target"] = mine[mine.size() - 1 - i].uid
	for i in 120:
		main.army.step(0.05)   # 6 s of fighting: arrows in the air, hits landing
		main.vfx.step(0.03)    # the effects keep pace on their own clock
		if i > 12 and main.army.projectiles.size() > 0 and main.vfx.live >= 24 and main.vfx.live < 110:
			break
	await shot(file, 0.04)


func events_shot() -> void:
	main.day_night.load_time(150.0)
	main.day_night._update_look()
	clear_units()
	var centre := keep_at + Vector2i(2, 5)
	main.camera.jump_to(Vector2(centre) * 16.0 + Vector2(8, 8))
	await frames(2)
	# A storehouse with a woodcutter beside it, a farm and a quarry: their chips,
	# a house falling, and a soldier ranking up, all in one frame.
	var placed: Array = []
	for item in [["storehouse", keep_at + Vector2i(3, 4)], ["woodcutter", keep_at + Vector2i(4, 4)],
			["farm", keep_at + Vector2i(1, 5)], ["quarry", keep_at + Vector2i(3, 7)],
			["house", keep_at + Vector2i(5, 6)]]:
		var why: String = main.economy.try_place(main.catalog.get_type(str(item[0])), item[1])
		if why != "":
			print("place %s at %s: %s" % [item[0], item[1], why])
		else:
			placed.append(item)
	main.vfx.harvest(VfxScript.HARVEST_EVERY)
	for item in placed:
		if str(item[0]) == "house":
			var id: int = main.model.building_at(item[1])
			main.building_hp.damage(id, 999)
	var tiles: Array = main.army.free_tiles_near(centre, 2, [], null, 600, true)
	if tiles.size() > 0:
		var u: Dictionary = main.army.spawn("melee", tiles[0])
		main.army.add_xp(u, 25.0)   # Recruit -> Soldier: the ring of light pixels
	main.vfx.step(0.08)
	await shot("d2_events_day.png", 0.05)


func phone() -> void:
	await set_canvas(Vector2i(1170, 1992), 3.0, true)   # iPhone 13 portrait: 256 x 497
	await fight_shot("d2_fight_phone_day.png", 150.0)
	await fight_shot("d2_fight_phone_night.png", 480.0)
	await cave_shot("d2_cave_night.png", 480.0)


## A cleared cave's gold burst with a raid's red edge blinking on the minimap.
func cave_shot(file: String, time: float) -> void:
	main.day_night.load_time(time)
	main.day_night._update_look()
	clear_units()
	var cave: Dictionary = main.caves.caves[0]
	var at: Vector2 = Vector2(cave.center) * 16.0
	main.camera.jump_to(at)
	await frames(2)
	main.caves.cave_cleared.emit(cave, {})
	main.raids.raid_started.emit(cave, [{"raid_side": 0}, {"raid_side": 2}])
	main.hud.minimap._process(0.0)
	main.vfx.step(0.24)
	await shot(file, 0.05)
	main.vfx.clear()
	main.hud.minimap.raid_flash = 0.0
