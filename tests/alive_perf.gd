extends SceneTree
## Frame time for the ALIVE stages, the D1 way: the meadow map in a window (vsync
## off), the real game loop, 600 frames, the mean gap between frames. Not a
## suite: a probe. Run it twice (before / after, or with a look on / off) and
## compare. In the cloud it runs under xvfb on Mesa's software GL, so the numbers
## are only comparable with each other, not with Jamie's GTX 1050 Ti.
##   godot --path . -s res://tests/alive_perf.gd -- [--sites=6] [--ambience=1] [--breeze=1] [--frames=600] [--map=meadow]
## --sites: building sites at 50 % around the Keep (stage 3's drawing).
## --ambience / --breeze: stage 4 on or off, and the clock set inside the breeze.
## --pulse=0: stage 4 on but the volcanic pulse shader taken off the ground.

const ConstructionScript := preload("res://scripts/construction.gd")
const Village := preload("res://scripts/village.gd")
const KEEP_AT := Vector2i(22, 37)
const CAM := Vector2i(16, 33)

var main: Node
var sites := 6
var ambience := -1
var breeze := 0
var frames_n := 600
var map_id := "meadow"
var pulse := 1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=")
		if kv.size() == 2:
			match kv[0]:
				"sites": sites = int(kv[1])
				"ambience": ambience = int(kv[1])
				"breeze": breeze = int(kv[1])
				"frames": frames_n = int(kv[1])
				"map": map_id = kv[1]
				"pulse": pulse = int(kv[1])
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	SettingsStore.default_path = "user://alive_perf.cfg"
	ConstructionScript.forced = 1
	Village.forced = 1
	var amb = load("res://scripts/ambience.gd") if ResourceLoader.exists("res://scripts/ambience.gd") else null
	if amb != null and ambience >= 0:
		amb.forced = ambience
	MapCatalog.pending_new = map_id
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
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
	main.camera.set_cam(CAM * 16)
	e.try_place(main.catalog.get_type("keep"), KEEP_AT)
	var c = main.town.construction
	var placed := 0
	var order := ["house", "farm", "market", "quarry", "barracks", "manor", "research", "monument"]
	for y in range(KEEP_AT.y + 4, KEEP_AT.y + 12, 3):
		for x in range(KEEP_AT.x - 8, KEEP_AT.x + 10, 3):
			if placed >= sites:
				break
			var t: Dictionary = main.catalog.get_type(order[placed % order.size()])
			if e.try_place(t, Vector2i(x, y)) == "":
				var id: int = main.model.building_at(Vector2i(x, y))
				if c.is_site(id):
					var rec: Dictionary = c.record_of(id)
					rec.delivered = rec.cost.duplicate()
					rec.done = float(rec.need) * 0.5
					placed += 1
	if breeze == 1 and main.get("ambience") != null and main.ambience.has_method("set_clock"):
		main.ambience.set_clock(main.ambience.breeze_start() + 2.0)
	if pulse == 0 and main.get("ambience") != null:
		main.view.terrain.set_chunk_material(null)
	for _i in 30:
		await process_frame
	var t0 := Time.get_ticks_usec()
	for _i in frames_n:
		await process_frame
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / frames_n
	var amb_on: bool = main.get("ambience") != null and main.ambience.enabled
	print("ALIVE_PERF map=%s sites=%d ambience=%s breeze=%d pulse=%d frames=%d ms_per_frame=%.3f" % [map_id, placed, amb_on, breeze, pulse, frames_n, ms])
	ConstructionScript.forced = -1
	Village.forced = -1
	quit()
