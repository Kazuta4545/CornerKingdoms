extends "res://tests/test_base.gd"
## Screenshots for Dusk A-select (needs a REAL window, not --headless):
##   godot --path . -s res://tests/dusk_select_shot.gd [-- --out=C:/dir/]
## PNGs: select_desktop_day_enemy.png (red ring, digits, info panel; a second,
## hurt raider beside it keeps its digits off), select_desktop_day_ghost.png
## (the inspected raider just hit: the lighter ghost chip over its bar),
## select_desktop_day_farm.png (gold ring round the Farm's footprint, digits
## above it, workers / output line), select_desktop_night_enemy.png, and the
## iPhone 13 portrait layout by day and by night (select_phone_day_enemy.png,
## select_phone_night_enemy.png: the panel in the map area above the deck).
## Uses user://test_dusk_select_shot.cfg, never the real settings.

const PATH := "user://test_dusk_select_shot.cfg"
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const OUT := "C:/Users/jamie/prompts/ck-dusk/shots/select/"
const KEEP_AT := Vector2i(22, 40)
const IPHONE_13 := [Vector2i(1170, 1992), 3.0]

var out := OUT
var main: Node
var ins
var enemy: Dictionary
var hurt: Dictionary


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
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.research.set_process(false)
	main.dungeons.set_process(false)
	main.toolbar.deselect()
	main.territory.bonus = 60.0
	main.economy.base_storage = -1.0
	for r in main.economy.resources.ids:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 5000.0
	main.economy.try_place(main.catalog.get_type("keep"), KEEP_AT)
	if main.economy.jobs != null:
		main.economy.jobs.pool = 20
	var house := place_near("house", Vector2i(27, 40))
	var farm := place_near("farm", Vector2i(27, 45))
	if main.economy.jobs != null:
		main.economy.jobs.set_count("farmer", 1)
	main.view.walkers.replan()
	main.view.walkers.animate = false
	ins = main.view.get("inspect")
	# Two raiders side by side: one inspected, one hurt but not inspected.
	var tiles: Array = main.army.free_tiles_near(Vector2i(30, 41), 2, [], null, 400, true)
	if tiles.size() >= 2:
		enemy = main.army.spawn("orc", tiles[0])
		hurt = main.army.spawn("orc", tiles[1])
		hurt.hp = hurt.max_hp - 4
	await frames(3)
	main.day_night.time = 180.0
	main.day_night._update_look()
	# --- desktop day: enemy inspected ---
	await look_at(enemy.pos)
	click(MOUSE_BUTTON_LEFT, scr(enemy.pos))
	await frames(4)
	await shot("select_desktop_day_enemy.png")
	# --- ghost chip: hit the inspected raider, hold the chip mid-fade ---
	main.army._fx_tick(0.0)
	main.army.damage(enemy, 4)
	main.army._fx_tick(0.0)
	if main.army.ghosts.has(int(enemy.uid)):
		main.army.ghosts[int(enemy.uid)]["age"] = 0.12
	main.army.queue_redraw()
	await frames(3)
	await shot("select_desktop_day_ghost.png")
	# --- desktop day: the Farm inspected (gold ring, digits, workers / output) ---
	var fo: Vector2i = main.model.get_building(farm).origin
	var fp: Vector2 = Vector2(fo * 16) + Vector2(16, 16)
	await look_at(fp)
	click(MOUSE_BUTTON_LEFT, scr(fp))
	await frames(4)
	await shot("select_desktop_day_farm.png")
	# --- desktop night: enemy inspected again ---
	main.day_night.time = 480.0
	main.day_night._update_look()
	await look_at(enemy.pos)
	click(MOUSE_BUTTON_LEFT, scr(enemy.pos))
	await frames(4)
	await shot("select_desktop_night_enemy.png")
	# --- iPhone 13 portrait: day and night ---
	var plan: Dictionary = PhoneLayout.plan(IPHONE_13[0], IPHONE_13[1], true)
	root.size = Vector2i(256, int(plan.height))
	root.content_scale_size = Vector2i(256, int(plan.height))
	main.apply_phone_layout(plan)
	await frames(3)
	main.day_night.time = 180.0
	main.day_night._update_look()
	await look_at(enemy.pos)
	click(MOUSE_BUTTON_LEFT, scr(enemy.pos))
	await frames(4)
	await shot("select_phone_day_enemy.png")
	main.day_night.time = 480.0
	main.day_night._update_look()
	await frames(3)
	await shot("select_phone_night_enemy.png")
	print("SHOT house=%d farm=%d inspector=%s" % [house, farm, str(ins.kind if ins != null else "-")])
	main.queue_free()
	await frames(2)
	Village.forced = -1
	DayNight.forced = -1
	MapCatalog.pending_new = ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	quit()


func place_near(type_id: String, near: Vector2i) -> int:
	var t: Dictionary = main.catalog.get_type(type_id)
	for r in range(0, 14):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var at := near + Vector2i(dx, dy)
				if at.y < 38 or at.y > 58:
					continue
				if main.economy.try_place(t, at) == "":
					return main.model.building_at(at)
	return GridModel.NO_BUILDING


func look_at(p: Vector2) -> void:
	cam.set_cam(Vector2i((p - Vector2(128, 100)).round()))
	await frames(1)


func shot(file: String) -> void:
	motion(Vector2(240, 120))
	await frames(4)
	root.get_texture().get_image().save_png(out + file)
	print("SHOT ", out + file)
