extends SceneTree
## Screenshots of sites that rise (ALIVE stage 3), on the meadow map: a
## Woodcutter (1 x 1), a House (2 x 2), the Monument (3 x 3, the biggest) and the
## village Storehouse yard (2 x 2) as building sites with everything delivered, shot at 0, 25,
## 50, 75 and 100 % built (100 % = the finished buildings). Needs a window, not
## --headless (the crew_shot.gd pattern; xvfb-run in the cloud).
##   godot --path . -s res://tests/site_rise_shot.gd -- --dir=/abs/dir
## Writes <dir>/alive_s3_rise_<pct>.png (the 256 px canvas).

const ConstructionScript := preload("res://scripts/construction.gd")
const Village := preload("res://scripts/village.gd")

const CAM := Vector2i(11, 35)          ## top-left tile of the 16 x 16 window
const TILE := 16
const KEEP_AT := Vector2i(22, 37)
const SITES := [["woodcutter", Vector2i(12, 44)], ["house", Vector2i(14, 43)],
	["monument", Vector2i(17, 42)], ["storehouse", Vector2i(21, 41)]]
const POINTS := [0, 25, 50, 75, 100]

var main: Node
var dir := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dir="):
			dir = a.substr(6)
	SettingsStore.default_path = "user://site_rise_shot.cfg"
	ConstructionScript.forced = 1
	Village.forced = 1
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.set_process(false)
	main.caves.set_process(false)
	main.raids.set_process(false)
	var e: Economy = main.economy
	e.base_storage = -1.0
	for id in e.resources.ids:
		e.resources.caps.erase(id)
		e.resources.stock[id] = 5000.0
	e.base_population = 200
	e.impress_lock = Callable()
	main.territory.bonus = 99.0
	main.territory._dirty = true
	main.camera.set_cam(CAM * TILE)
	var keep: Dictionary = main.catalog.get_type("keep")
	print("keep: '%s'" % e.try_place(keep, KEEP_AT))
	var c = main.town.construction
	var ids := []
	for s in SITES:
		var t: Dictionary = main.catalog.get_type(str(s[0]))
		var why: String = e.try_place(t, s[1])
		print("%s at %s: '%s'" % [s[0], s[1], why])
		var id: int = main.model.building_at(s[1])
		if c.is_site(id):
			c.record_of(id).delivered = c.record_of(id).cost.duplicate()
			ids.append(id)
	for pct in POINTS:
		for id in ids:
			if not c.is_site(id):
				continue
			var rec: Dictionary = c.record_of(id)
			if pct >= 100:
				c._finish(id)
			else:
				rec.done = float(rec.need) * pct / 100.0
		main.toolbar.set_status("Sites at %d%%" % pct)
		await shot("alive_s3_rise_%03d.png" % pct)
	ConstructionScript.forced = -1
	Village.forced = -1
	quit()


func shot(name: String) -> void:
	if dir == "":
		return
	main.view.queue_redraw()
	await create_timer(0.3, true, false, true).timeout
	for _i in 4:
		await RenderingServer.frame_post_draw
		main.view.queue_redraw()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir + "/" + name)
	print("saved ", dir, "/", name)
