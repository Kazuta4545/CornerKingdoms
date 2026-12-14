extends "res://tests/test_base.gd"
## Screen shots of the idle looks (polish D1: scripts/idle_fx.gd and the idle
## poses in walkers.gd, army.gd, flags_view.gd). Needs a REAL window:
##   godot --path . -s res://tests/d1_idle_shot.gd [-- --out=C:/dir/]
## PNGs: d1i_desktop_day.png, d1i_desktop_night.png (256 x 256) and
## d1i_iphone_day.png, d1i_iphone_night.png (iPhone 13 portrait, 256 x 497),
## each with a 3x nearest-neighbour copy (_3x.png) to look at the pixels.
## A meadow town on the lower band, with the lake just north of it (water
## glints), a Keep, Houses, a Manor and a Barracks (smoke and pennants), a
## standing soldier and the wolf (idle poses, the wolf's tail mid-flick).
## Uses user://test_d1_idle_shot.cfg, never the real settings.

const PATH := "user://test_d1_idle_shot.cfg"
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const IdleFx := preload("res://scripts/idle_fx.gd")
const OUT := "C:/Users/jamie/prompts/ck-polish/shots/d1/"

var out := OUT
var main: Node
var wolf: Dictionary = {}
var idle := 0.0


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
	IdleFx.forced = 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	main = await town()
	# The desktop size, by day and by night.
	await frames(30)
	await look(180.0)
	await shot("d1i_desktop_day.png")
	await look(480.0)
	await shot("d1i_desktop_night.png")
	# iPhone 13 portrait (256 x 497), by day and by night.
	var p: Dictionary = PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	root.size = Vector2i(256, int(p.height))
	root.content_scale_size = Vector2i(256, int(p.height))
	main.apply_phone_layout(p)
	main.camera.jump_to(Vector2(24 * 16, 39 * 16))
	await frames(10)
	await look(180.0)
	await shot("d1i_iphone_day.png")
	await look(480.0)
	await shot("d1i_iphone_night.png")
	main.queue_free()
	await frames(2)
	Village.forced = -1
	DayNight.forced = -1
	IdleFx.forced = -1
	MapCatalog.pending_new = ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	quit()


## A meadow town on the lower band, the lake just north of it, every idle look
## caught in the act.
func town() -> Node:
	MapCatalog.pending_new = "meadow"
	var m: Node = await new_main()
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.research.set_process(false)
	m.dungeons.set_process(false)
	for r in ["food", "wood", "stone", "gold"]:
		m.economy.resources.caps.erase(r)
		m.economy.resources.stock[r] = 900.0
	m.economy.base_population = 60
	m.territory.bonus = 60.0
	if m.economy.jobs != null:
		m.economy.jobs.pool = 12
		m.economy.jobs.auto.set_latch(true)
	var steps := [["keep", Vector2i(22, 37)], ["house", Vector2i(19, 37)], ["house", Vector2i(26, 37)],
		["manor", Vector2i(18, 39)], ["barracks", Vector2i(26, 39)], ["woodcutter", Vector2i(28, 37)],
		["farm", Vector2i(30, 39)], ["house", Vector2i(30, 37)]]
	for step in steps:
		var why: String = m.economy.try_place(m.catalog.get_type(str(step[0])), step[1])
		if why != "":
			print("place %s at %s: %s" % [str(step[0]), str(step[1]), why])
	await frames(3)
	if m.economy.jobs != null:
		m.economy.jobs.fill_all()
	m.town.view.walkers.replan()
	# Walk the town on 3.4 s by hand so its villagers stand at their doors (the
	# idle pose) instead of being caught on the way.
	for i in 204:
		m.town.tick(1.0 / 60.0)
	m.show_message("", 0.0)
	if m.village != null and m.village.get("tutorial") != null:
		for h in m.village.tutorial.hints:
			m.village.tutorial.mark_done(str(h.get("id", "")))
		m.village.tutorial.check()
		m.village.tutorial.refresh_banner()
	print("town: pool %d, walkers %d" % [m.economy.jobs.pool if m.economy.jobs != null else -1,
		m.town.view.walkers.walkers.size()])
	# A soldier on guard and the wolf sitting by the Keep: both idle.
	var s: Dictionary = m.army.spawn("melee", Vector2i(24, 40))
	s.guard = Vector2i(24, 40)
	s.goal = Vector2i(24, 40)
	s.path.clear()
	s.order = "idle"
	wolf = m.army.spawn("wolf", Vector2i(22, 41), {"wolf": true, "look": "wolf", "wtask": "sit", "wt": 999.0})
	wolf.guard = Vector2i(22, 41)
	wolf.goal = Vector2i(22, 41)
	wolf.path.clear()
	wolf.order = "idle"
	m.camera.jump_to(Vector2(24 * 16, 36 * 16))
	await frames(20)
	idle = _flick_time(m.army, wolf)
	m.army.time = idle
	return m


## Down the town's clock onto a moment the wolf's tail is mid-flick.
func _flick_time(army, w: Dictionary) -> float:
	for i in 100:
		var t := 0.05 * float(i)
		if army.wolf_flick_at(w, t):
			return t
	return 0.0


## Put the day / night clock at `t` seconds and pose the idle clocks on a
## moment that shows every look: puffs part way up, the cloths mid-wave.
func look(t: float) -> void:
	main.day_night.load_time(t)
	main.day_night._update_look()
	main.army.time = idle
	main.idle_fx.set_time(1.1)
	main.camera.jump_to(Vector2(24 * 16, 36 * 16))
	await frames(3)


func shot(file: String) -> void:
	motion(Vector2(250, 20))
	await frames(4)
	main.army.time = idle
	main.idle_fx.set_time(1.1)
	main.army.queue_redraw()
	main.idle_fx.queue_redraw()
	await frames(2)
	var img: Image = root.get_texture().get_image()
	img.save_png(out + file)
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png(out + file.replace(".png", "_3x.png"))
	print("SHOT %s %dx%d  smoke %d  glints %d  pennants %d  walkers %d  done" % [out + file, img.get_width(), img.get_height(),
		main.idle_fx.smoke_now().size(), main.idle_fx.glints_now().size(), main.idle_fx.pennants_now().size(),
		main.town.view.walkers.walkers.size()])
