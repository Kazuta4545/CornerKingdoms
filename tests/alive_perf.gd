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
## --town=N: N finished buildings of every kind round the Keep (no sites), a road
## and a wall line, every job filled (stage 5's building loops); --loops=0 keeps
## the ambience on but takes the loops away (grid_view.ambience = null).
## --tool=wall: hold that building's tool (stage 6's anchor marks draw while a wall
## tool is held); --cam=x,y: the view's top-left tile (default 16,33).
## --den=1: a Wolf Den dug in the view (before the town fills it), its wolf brought
## straight to the Den and then left to its own will (stage 7).
## --trees=1: the map's trees on, as in the real game (data/trees.json decides how
## many: Jamie's 1/3 density, 2026-12-13); --cam=0,0 with it shows the most trees.
## --form=grey|frost|night (with --den=1): the wolf in that form (its spirit set on
## the line); --power=1 with it: the Frost Warden's watered Farm (its drops) or the
## Night Pelt's Dread (its motes) on for the whole run (wolf_fx.gd turned on).
## --canvas=WxH (full screen stage 3): the real window exactly W x H pixels and the
## game's canvas W x H at pixel size 1 (main.apply_canvas), so the GPU draws W x H
## game px - the big canvas's frame time. The canvas is printed on the ALIVE_PERF
## line; without the flag the probe is exactly as before.
## --zoom=0.5: the camera at that zoom (stage 3: 0.5x at 256 x 256 is the most land
## today's game shows), printed on the ALIVE_PERF line too.

const ConstructionScript := preload("res://scripts/construction.gd")
const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const WolfFxScript := preload("res://scripts/wolf_fx.gd")
const KEEP_AT := Vector2i(22, 37)
const CAM := Vector2i(16, 33)

var main: Node
var sites := 6
var ambience := -1
var breeze := 0
var frames_n := 600
var map_id := "meadow"
var pulse := 1
var town := 0
var loops := 1
var tool := ""
var cam := CAM
var den := 0
var trees := 0
var form := ""
var power := 0
var canvas := Vector2i.ZERO
var zoom := 0.0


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
				"town": town = int(kv[1])
				"loops": loops = int(kv[1])
				"tool": tool = kv[1]
				"den": den = int(kv[1])
				"trees": trees = int(kv[1])
				"form": form = kv[1]
				"power": power = int(kv[1])
				"cam":
					var xy: PackedStringArray = kv[1].split(",")
					cam = Vector2i(int(xy[0]), int(xy[1]))
				"canvas":
					var wh: PackedStringArray = kv[1].split("x")
					canvas = Vector2i(int(wh[0]), int(wh[1]))
				"zoom":
					zoom = float(kv[1])
	if town > 0:
		sites = 0   # finished buildings only: no construction
	_run.call_deferred()


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	SettingsStore.default_path = "user://alive_perf.cfg"
	ConstructionScript.forced = 0 if town > 0 else 1
	Village.forced = 1
	WolfFxScript.forced = 1 if power == 1 else -1
	if trees == 1:
		TreesScript.forced = 1
	var amb = load("res://scripts/ambience.gd") if ResourceLoader.exists("res://scripts/ambience.gd") else null
	if amb != null and ambience >= 0:
		amb.forced = ambience
	MapCatalog.pending_new = map_id
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	if canvas != Vector2i.ZERO:
		# Full screen stage 3: the real window IS the canvas at pixel size 1, so the
		# GPU draws W x H game px (the big canvas's frame time, not a scaled picture).
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		DisplayServer.window_set_size(canvas)
		main.apply_canvas(canvas)
		await process_frame
		# Proof the GPU draws W x H game px: the window, the canvas and the viewport
		# agree (pixel size 1), as stage 2's shot printed it.
		print("ALIVE_PERF window=%s canvas=%s viewport=%s" % [str(DisplayServer.window_get_size()),
			str(main.canvas_size()), str(main.get_viewport().get_visible_rect().size)])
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
	if tool != "":
		main.view.select_type(main.catalog.get_type(tool))
	var den_at := Vector2i(-1, -1)
	if den == 1:
		for y in range(CAM.y, CAM.y + 9):
			for x in range(CAM.x + 6, CAM.x + 16):
				if den_at.x < 0 and main.town.wolf.dig_den(Vector2i(x, y)):
					den_at = Vector2i(x, y)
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
	if town > 0:
		placed = _town(e)
	if den_at.x >= 0:
		main.town.wolf.tick(0.1)   # the Den calls it: it appears on the map edge
		var w: Dictionary = main.town.wolf.unit()
		var spot: Vector2i = den_at + Vector2i(0, 2)
		w.pos = main.army.center_of(spot)
		w.goal = spot
		w.path.clear()
		w.path_modes.clear()
		w.wtask = "idle"
		w.wt = 0.0
		var wolf = main.town.wolf
		var sp: Dictionary = wolf.cfg.spirit
		if form == "frost":
			wolf.set_spirit(float(sp.frost_at) + 10.0)
		elif form == "night":
			wolf.set_spirit(float(sp.night_at) - 10.0)
		wolf.cfg.spirit.drift_per_minute = 0.0   # (the form holds for the whole run)
		if power == 1 and form == "frost":
			var farm_at := den_at + Vector2i(-4, 0)
			for dx in 6:
				if e.try_place(main.catalog.get_type("farm"), farm_at + Vector2i(-dx, 0)) == "":
					var farm: int = main.model.building_at(farm_at + Vector2i(-dx, 0))
					if c != null and c.is_site(farm):
						c._finish(farm)
						farm = main.model.building_at(farm_at + Vector2i(-dx, 0))
					wolf.water(farm)
					wolf.watered[farm] = 1e9
					break
		if power == 1 and form == "night":
			wolf.dread_left = 1e9
			wolf.dread_n = 1 << 30
			wolf.dread_tick = 1e9   # (no pulse: nothing to hit; the motes draw)
	if loops == 0:
		main.view.ambience = null
	if breeze == 1 and main.get("ambience") != null and main.ambience.has_method("set_clock"):
		main.ambience.set_clock(main.ambience.breeze_start() + 2.0)
	if pulse == 0 and main.get("ambience") != null:
		main.view.terrain.set_chunk_material(null)
	main.camera.set_cam(cam * 16)
	if zoom > 0.0:
		main.camera.set_zoom_index(main.camera.index_of(zoom))
	for _i in 30:
		await process_frame
	var t0 := Time.get_ticks_usec()
	for _i in frames_n:
		await process_frame
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / frames_n
	var amb_on: bool = main.get("ambience") != null and main.ambience.enabled
	var marks: int = main.view.get("drawn_anchor_marks") if main.view.get("drawn_anchor_marks") != null else -1
	print("ALIVE_PERF tool=%s cam=%s marks=%d" % [tool, cam, marks])
	var wu: Dictionary = main.town.wolf.unit() if main.town.get("wolf") != null else {}
	print("ALIVE_PERF den=%s wolf=%s" % [den_at, str(wu.get("wtask", "none")) + " at " + str(main.army.tile_of(wu)) if not wu.is_empty() else "none"])
	if main.town.get("wolf") != null and main.town.wolf.get("form") != null:
		var wf = main.town.wolf
		print("ALIVE_PERF form=%s look=%s power=%d dread_left=%.0f watered=%d fx=%s" % [wf.form, str(wu.get("look", "wolf")), power,
			float(wf.dread_left), wf.watered.size(), str(wf.fx.busy() and WolfFxScript.on())])
	if trees == 1:
		print("ALIVE_PERF trees=%d" % (main.towns[0].trees.trees.size() if main.towns[0].trees else 0))
	var line := "ALIVE_PERF map=%s sites=%d town=%d loops=%d drawn_loops=%d ambience=%s breeze=%d pulse=%d frames=%d ms_per_frame=%.3f" % [map_id, 0 if town > 0 else placed, placed if town > 0 else 0, loops, main.view.drawn_loops.size(), amb_on, breeze, pulse, frames_n, ms]
	if canvas != Vector2i.ZERO:
		line += " canvas=%dx%d" % [canvas.x, canvas.y]
	if zoom > 0.0:
		line += " zoom=%s" % str(main.camera.zoom_factor())
	print(line)
	if canvas != Vector2i.ZERO:
		# What the GPU actually drew on the last frame (stage 3: what grows with the
		# canvas, and by how much, against the frame time above).
		print("ALIVE_PERF draws=%d objects=%d primitives=%d" % [
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
	ConstructionScript.forced = -1
	Village.forced = -1
	TreesScript.forced = -1
	WolfFxScript.forced = -1
	quit()


## Stage 5: up to `town` finished buildings of every kind packed into the
## camera's view (16 x 11 tiles from CAM), a road and a wall line along its foot.
func _town(e: Economy) -> int:
	var order := ["house", "farm", "market", "quarry", "barracks", "manor", "research", "archery_range",
		"storehouse", "woodcutter", "watchtower", "house", "monument", "house"]
	var placed := 0
	var k := 0
	var misses := 0
	while placed < town and misses < order.size():
		var t: Dictionary = main.catalog.get_type(order[k % order.size()])
		k += 1
		var ok := false
		for y in range(CAM.y, CAM.y + 9):
			for x in range(CAM.x, CAM.x + 16):
				if not ok and e.try_place(t, Vector2i(x, y)) == "":
					ok = true
		if ok:
			placed += 1
			misses = 0
		else:
			misses += 1
	for x in range(CAM.x, CAM.x + 16):
		e.try_place(main.catalog.get_type("road"), Vector2i(x, CAM.y + 9))
		e.try_place(main.catalog.get_type("wall"), Vector2i(x, CAM.y + 10))
	if e.jobs != null:
		e.jobs.pool = 60
		e.jobs.fill_all()
	return placed
