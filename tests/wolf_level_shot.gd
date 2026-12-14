extends "res://tests/test_base.gd"
## Screenshot of the wolf's level-up burst and level aura (Jamie, 2026-12-14):
## the wolf beside its Den, reaching a new level (gold burst + bigger aura).
## Needs a window:
##   godot --path . -s res://tests/wolf_level_shot.gd -- --out=C:/path/prefix
## Writes <prefix>_desktop.png (256 x 256) and <prefix>_portrait.png (256 x 497).

const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const WolfScript := preload("res://scripts/wolf.gd")
const WolfFxScript := preload("res://scripts/wolf_fx.gd")
const Layout := preload("res://scripts/phone_layout.gd")
const DT := 0.1

var main: Node


func advance(secs: float, stop: Callable = Callable()) -> bool:
	for _i in roundi(secs / DT):
		main.town.tick(DT)
		main.army.step(DT)
		if stop.is_valid() and stop.call():
			return true
	return false


func snap(out: String, name: String, at: Vector2) -> void:
	main.camera.jump_to(at)
	main.army.queue_redraw()
	await frames(3)
	var img := root.get_texture().get_image()
	img.save_png("%s_%s.png" % [out, name])
	print("saved %s_%s.png %s" % [out, name, img.get_size()])


func _initialize() -> void:
	var out := "res://screenshots/wolf_level"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	SettingsStore.default_path = "user://wolf_level_shot.cfg"
	Village.forced = 1
	TreesScript.forced = 1
	WolfScript.forced = 1
	WolfFxScript.forced = 1
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	main.set_process(false)
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.camera.set_zoom_index(main.camera.index_of(1.0))
	motion(Vector2(250, 250))
	var e: Economy = main.economy
	for r in e.resources.ids:
		e.resources.stock[r] = maxf(float(e.resources.stock[r]), 300.0)
	var st: Array = main.map_data.get("start_camera_tile", [24, 40])
	var start := Vector2i(int(st[0]), int(st[1]))
	check(e.try_place(main.catalog.get_type("keep"), start - Vector2i(1, 1)) == "", "the Keep")
	check(e.try_place(main.catalog.get_type("storehouse"), start + Vector2i(-2, 4)) == "", "a Storehouse")
	var den_at := start + Vector2i(4, -4)
	check(main.town.wolf.dig_den(den_at), "the Den")
	var wolf = main.town.wolf
	check(advance(60.0, func(): return str(wolf.unit().get("wtask", "")) == "sit"), "the wolf arrived")
	var u: Dictionary = wolf.unit()
	check(not u.is_empty(), "the wolf is on the map")
	# Level 2 first (no burst needed), then the level-up to 3 with its burst.
	wolf.level = 2
	wolf.xp = float(wolf.level_cfg(2).get("xp", 30))
	wolf._apply_level_stats(u, true)
	var vfx = main.vfx
	Look.effects = true
	Look.reduce_motion = false
	Look.reset()
	vfx.clear()
	wolf.add_xp(float(wolf.level_cfg(3).get("xp", 90)) - wolf.xp)
	check(int(wolf.level) == 3, "level 3 reached")
	await snap(out, "desktop", u.pos)
	# Portrait: one more level (bigger aura) and a fresh burst.
	root.content_scale_size = Vector2i(Layout.BASE, 497)
	root.size = Vector2i(Layout.BASE * 2, 497 * 2)
	main.apply_phone_layout(Layout.plan(Vector2i(1170, 1992), 3.0, true))
	await frames(2)
	vfx.clear()
	wolf.add_xp(float(wolf.level_cfg(4).get("xp", 200)) - wolf.xp)
	await snap(out, "portrait", wolf.unit().pos)
	Look.reset()
	MapCatalog.pending_new = ""
	Village.forced = -1
	TreesScript.forced = -1
	WolfScript.forced = -1
	WolfFxScript.forced = -1
	finish("wolf level shot")
