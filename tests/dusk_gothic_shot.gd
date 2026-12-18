extends "res://tests/test_base.gd"
## Dusk C-gothic shots (needs a REAL window, not --headless):
##   godot --path . --rendering-driver opengl3 -s res://tests/dusk_gothic_shot.gd
## Writes C:/Users/jamie/prompts/ck-dusk/shots/gothic/<layout>_<phase>_<subject>.png:
##   camp   the gothic enemy camp hall and its guards (day / night)
##   cave   a cave mouth: pointed arch, iron gate bars (day / night)
##   stain  a fallen enemy: dark stain + body mid-fade, town with UI (day / night)
##   panel  the People panel: stone and dark iron frames (day)
## Desktop 256 x 256 and iPhone 13 portrait (256 x 497), day and night.

const OUT := "C:/Users/jamie/prompts/ck-dusk/shots/gothic/"
const PATH := "user://dusk_gothic_shot.cfg"
const ImpactsScript := preload("res://scripts/impacts.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const WeatherScript := preload("res://scripts/weather.gd")
const TreesScript := preload("res://scripts/trees.gd")
const WolfScript := preload("res://scripts/wolf.gd")
const SaveIconScript := preload("res://scripts/save_icon.gd")
const TransitionScript := preload("res://scripts/transition.gd")
const TIMES := [["day", 180.0], ["night", 480.0]]

var main: Node
var foe_tile := Vector2i(28, 45)


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	DayNight.forced = 1
	WeatherScript.forced = 0
	TreesScript.forced = 0
	WolfScript.forced = 0
	SaveIconScript.forced = 0
	TransitionScript.forced = 0
	ImpactsScript.forced = 1
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.day_night.set_process(false)
	main.hud_fade.test_mouse = Vector2(-1, -1)
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 900.0
	# A small town (Keep + Houses + a Farm) around the start for the town shot.
	var st: Array = main.map_data.start_camera_tile
	var k := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	main.economy.try_place(main.catalog.get_type("keep"), k)
	var want := ["house", "house", "farm", "house", "storehouse"]
	var placed := 0
	for ring in range(3, 9):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if placed >= want.size() or maxi(absi(dx), absi(dy)) != ring:
					continue
				if main.economy.try_place(main.catalog.get_type(want[placed]), k + Vector2i(dx, dy)) == "":
					placed += 1
	await frames(40)
	main.show_message("", 0.0)

	for lay in ["desktop", "iphone13"]:
		if lay == "desktop":
			root.size = Vector2i(256, 256)
			root.content_scale_size = Vector2i(256, 256)
			main.apply_phone_layout(PhoneLayout.plan(Vector2i(256, 256), 1.0, false))
			await frames(4)
		else:
			var p: Dictionary = PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
			root.size = Vector2i(256, p.height)
			root.content_scale_size = Vector2i(256, p.height)
			main.apply_phone_layout(p)
		await frames(4)
		await _shoot_layout(lay)
	print("dusk_gothic_shot: done")
	main.free()
	Village.forced = -1
	DayNight.forced = -1
	WeatherScript.reset()
	TreesScript.forced = -1
	WolfScript.forced = -1
	SaveIconScript.forced = -1
	TransitionScript.forced = -1
	ImpactsScript.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	quit(0)


func _set_phase(t: float) -> void:
	main.day_night.time = t
	main.day_night._update_look()
	await frames(3)


func _shoot_layout(lay: String) -> void:
	# 1. The enemy camp (camp hall gothic sprite + guards) — day.
	var cs: Array = main.town.camps.camps
	if not cs.is_empty():
		main.camera.jump_to(cs[0].center * 16.0)
		await frames(10)
		for phase in TIMES:
			await _set_phase(float(phase[1]))
			await _save("%s_%s_camp" % [lay, phase[0]])
	# 2. A cave mouth (pointed arch, iron gate bars) — day and night.
	var caves: Array = main.caves.caves
	if not caves.is_empty():
		main.camera.jump_to(caves[0].center * 16.0)
		await frames(10)
		for phase in TIMES:
			await _set_phase(float(phase[1]))
			await _save("%s_%s_cave" % [lay, phase[0]])
	# 3. The People panel (stone and iron frames) — day.
	await _set_phase(180.0)
	main.village.toggle_people()
	await frames(6)
	await _save("%s_day_panel" % lay)
	main.village.toggle_people()
	await frames(3)
	# 4. A fallen enemy: dark stain and body mid-fade, town and UI — day/night.
	main.camera.jump_to(Vector2(foe_tile) * 16.0 + Vector2(8, -24))
	await frames(6)
	for phase in TIMES:
		await _set_phase(float(phase[1]))
		main.impacts.stains.clear()
		var foe: Dictionary = main.army.spawn("orc", foe_tile)
		var mate: Dictionary = main.army.spawn("melee", foe_tile + Vector2i(-2, 1))
		foe["face"] = -1
		mate["face"] = 1
		for _i in 4:
			await frames(1)
		main.army.kill(foe)
		await create_timer(0.15).timeout   # stain fading, body still showing
		await _save("%s_%s_stain" % [lay, phase[0]])
		main.army.kill(mate)
		main.impacts.stains.clear()
		await frames(2)


func _save(shot_name: String) -> void:
	motion(Vector2(250, 120))
	await frames(2)
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("  no image (headless?) for ", shot_name)
		return
	img.save_png(OUT + shot_name + ".png")
	print("  SHOT %s (%dx%d)" % [shot_name, img.get_width(), img.get_height()])
