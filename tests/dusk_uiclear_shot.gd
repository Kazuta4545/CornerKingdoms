extends "res://tests/ui_audit.gd"
## Dusk B-uiclear shots (needs a REAL window, not --headless):
##   godot --path . --rendering-driver opengl3 -s res://tests/dusk_uiclear_shot.gd -- --tag=after
## Writes C:/Users/jamie/prompts/ck-dusk/shots/uiclear/<tag>_<layout>_<phase>_<state>.png
## Desktop 256 x 256 and iPhone 13 portrait (256 x 497), day and night:
## normal, People, Research, Den, desire banner panel and busy_all (People +
## inspect + desire panel + transients), with the same town as tests/ui_audit.gd.
## The layout and state helpers are inherited from tests/ui_audit.gd.

const SHOT_OUT := "C:/Users/jamie/prompts/ck-dusk/shots/uiclear/"
const TIMES := [["day", 180.0], ["night", 480.0]]
const STATES := ["normal", "people", "research", "den", "desire", "busy"]

var tag := "after"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.substr(6)
	DirAccess.make_dir_recursive_absolute(SHOT_OUT)
	SettingsStore.default_path = "user://dusk_uiclear_shot.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	Village.forced = 1
	WeatherScript.forced = 0
	DayNightScript.forced = 1
	TreesScript.forced = 0
	WolfScript.forced = 0
	SaveIconScript.forced = 0
	TransitionScript.forced = 0
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	await setup_town()
	main.day_night.set_process(false)
	main.hud_fade.test_mouse = Vector2(-1, -1)

	var layouts := ["desktop", "iphone13"]
	for lay in layouts:
		if lay == "desktop":
			await apply_desktop()
		else:
			await apply_phone(lay)
		for phase in TIMES:
			for st in STATES:
				await _open_state(st)
				await create_timer(0.3).timeout
				await frames(2)
				main.day_night.time = float(phase[1])
				main.day_night._update_look()
				await frames(2)
				_save("%s_%s_%s_%s" % [tag, lay, phase[0], st])
				await reset_normal()
	print("dusk_uiclear_shot: done tag=%s" % tag)
	main.free()
	Village.forced = -1
	WeatherScript.reset()
	DayNightScript.forced = -1
	TreesScript.forced = -1
	WolfScript.forced = -1
	SaveIconScript.forced = -1
	TransitionScript.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	quit(0)


func _open_state(st: String) -> void:
	await reset_normal()
	match st:
		"people":
			main.village.toggle_people()
		"research":
			main.research_panel.open()
		"den":
			main.den_panel.open(main.town.wolf, den_id)
		"desire":
			open_desire_panel()
		"busy":
			main.village.toggle_people()
			main.view.inspect.pick_building(house_id)
			open_desire_panel()
			set_transients()
	await frames(2)


func _save(shot_name: String) -> void:
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("  no image (headless?) for ", shot_name)
		return
	var want := Vector2i(int(root.get_visible_rect().size.x), int(root.get_visible_rect().size.y))
	if img.get_width() != want.x or img.get_height() != want.y:
		img.resize(want.x, want.y, Image.INTERPOLATE_NEAREST)
	img.save_png(SHOT_OUT + shot_name + ".png")
	print("  SHOT %s (%dx%d)" % [shot_name, img.get_width(), img.get_height()])
