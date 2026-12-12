extends "res://tests/test_base.gd"
## Shots of the great wolf (ALIVE stage 7) on Green Meadow at 1x, trees on:
##  1. den   - the Den beside the town, the wolf sitting by it after its arrival
##  2. haul  - the wolf trotting back with a load in its jaws
##  3. fight - three raiders at the Den, the wolf crouched for a sweep or stomp
## Not a suite. Needs a window (not --headless):
##   xvfb-run -s "-screen 0 1024x1024x24" godot --path . -s res://tests/wolf_shot.gd -- --out=/abs/dir
## Writes <out>/alive_s7_wolf_<den|haul|fight>.png, 256 x 256 each.

const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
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
	main.show_message("", 0.0)
	main.army.queue_redraw()
	await frames(4)
	root.get_texture().get_image().save_png("%s/alive_s7_wolf_%s.png" % [out, name])
	print("SHOT %s" % name)


func _initialize() -> void:
	var out := "res://screenshots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	SettingsStore.default_path = "user://wolf_shot.cfg"
	Village.forced = 1
	TreesScript.forced = 1
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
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
	for r in ["wood", "stone"]:
		e.resources.stock[r] = 20.0   # room in the store: a full store sends the wolf to rest
	var den_at := start + Vector2i(4, -4)
	check(main.town.wolf.dig_den(den_at), "the Den")
	var wolf = main.town.wolf
	check(advance(60.0, func(): return str(wolf.unit().get("wtask", "")) == "sit"), "the wolf arrived")
	var den_px := Vector2(den_at * 16) + Vector2(16, 16)
	await snap(out, "den", den_px + Vector2(0, 8))
	# 2. a load in its jaws on the way back
	check(advance(240.0, func(): return str(wolf.unit().get("wtask", "")) == "carry" and wolf.unit().path.size() > 3),
		"the wolf carries a load")
	advance(1.0)
	print("  haul: %s x%d, task %s" % [str(wolf.unit().get("carry", "")), int(wolf.unit().get("carry_n", 0)), str(wolf.unit().get("wtask", ""))])
	await snap(out, "haul", wolf.unit().pos)
	# 3. raiders at the Den: wait for a crouch (a sweep or stomp windup)
	var cave := str(main.caves.caves[0].id)
	var den_id: int = main.model.building_at(den_at)
	advance(30.0, func(): return str(wolf.unit().get("wtask", "")) == "sit")
	for i in 3:
		var at := den_at + Vector2i(i, -2)   # bunched, so a sweep or stomp has two in reach
		main.army.spawn("orc", at, {"raid": den_id, "raid_home": Vector2i(at.x, 20), "raid_cave": cave,
			"raid_state": "march", "raid_stuck": 0.0, "order": "raid"})
	var crouched := advance(30.0, func(): return float(wolf.unit().get("windup", 0.0)) > 0.15)
	check(crouched, "a crouch before a sweep or stomp")
	for o in main.army.units:
		if o.side == "enemy" and o.has("raid"):
			print("  raider %s at %s hp %s" % [str(o.kind), main.army.tile_of(o), str(o.hp)])
	print("  wolf at %s windup %.2f" % [main.army.tile_of(wolf.unit()), float(wolf.unit().get("windup", 0.0))])
	await snap(out, "fight", wolf.unit().pos)
	MapCatalog.pending_new = ""
	Village.forced = -1
	TreesScript.forced = -1
	finish("wolf shots")
