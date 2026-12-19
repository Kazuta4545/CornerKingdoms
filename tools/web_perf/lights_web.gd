extends Node
## Dusk B-lights web check (K15 / the job's budget): the real game at night on
## meadow, zoom 1, in a headless Chrome (software WebGL) export, the "no lights"
## (Lights = Off) row and the Simple row measured in the SAME run (after a Full
## row for information): frame gap mean in ms over FRAMES frames after SETTLE
## frames. Simple must be at most 1.6x the no-lights row.
## Not part of the game (tools/web_perf/ is .gdignore'd): copied into a scratch
## copy of the project as perf/lights_web.gd + perf/lights_web.tscn with the
## copy's run/main_scene pointed at it, exported "Web", opened in headless
## Chrome (tools/web_perf/lights_chrome.js). Prints "WEBPERF {json}" lines.
##   godot --path . -s res://tests/lights_web.gd (native run for a smoke test)

const Village := preload("res://scripts/village.gd")
const DayNightScript := preload("res://scripts/day_night.gd")
const TreesScript := preload("res://scripts/trees.gd")
const FRAMES := 300
const SETTLE := 90
const ROWS := ["off", "simple", "full"]

var main: Node
var _gap: Array = []
var _on := false
var _last := 0
var _calls := 0.0


func _ready() -> void:
	process_priority = -100000
	SettingsStore.default_path = "user://lights_web.cfg"
	Village.forced = 1
	DayNightScript.forced = 1
	TreesScript.forced = 1
	Look.reset()
	Look.touch_override = 0
	Engine.max_fps = 0
	if not OS.has_feature("web"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_run.call_deferred()


func _run() -> void:
	MapCatalog.pending_new = "meadow"
	main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	for i in 3:
		await get_tree().process_frame
	main.economy.base_storage = -1.0
	main.economy.update_caps()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 99999.0
	var keep_at := Vector2i(24, 40)
	for c in [Vector2i(24, 40), Vector2i(24, 46), Vector2i(18, 48), Vector2i(30, 48), Vector2i(24, 52), Vector2i(14, 54), Vector2i(34, 54)]:
		if main.economy.try_place(main.catalog.get_type("keep"), c) == "":
			keep_at = c
			break
	var placed := build_city(120, keep_at + Vector2i(1, 1))
	main.camera.set_zoom_index(1)
	main.camera.set_cam(Vector2i(keep_at * 16) - Vector2i(128 - 16, 104 - 16))
	if main.day_night != null and main.day_night.enabled:
		main.day_night.load_time(480.0)
		main.day_night.set_process(false)   # frozen night: _process drives the look at t = 480
	for i in 60:
		await get_tree().process_frame
	var info := {"map": "meadow", "zoom": 1, "buildings": placed, "web": OS.has_feature("web"),
		"renderer": RenderingServer.get_video_adapter_name(), "frames": FRAMES}
	var rows: Array = []
	for row in ROWS:
		Look.lights_level = str(row)
		Look.lights_cap = ""
		Look.lights_now = str(row)
		Look.revision += 1
		main.day_night.time = 480.0
		main.day_night._update_look()
		for i in SETTLE:
			await get_tree().process_frame
		_gap.clear()
		_calls = 0.0
		_last = 0
		_on = true
		while _gap.size() < FRAMES:
			await get_tree().process_frame
		_on = false
		var s := _gap.duplicate()
		s.sort()
		var sum := 0.0
		for g in s:
			sum += g
		var nl = main.day_night.get("night_lights")
		rows.append({"row": str(row), "gap_mean": snappedf(sum / s.size(), 0.01),
			"gap_p95": snappedf(s[int(s.size() * 0.95)], 0.01), "calls": snappedf(_calls / FRAMES, 0.1),
			"real": nl.shown_real if nl != null else -1})
	_report({"info": info, "rows": rows})
	if not OS.has_feature("web"):
		get_tree().quit()


func _process(_delta: float) -> void:
	if main != null and main.day_night != null and main.day_night.enabled and main.day_night.layer != null:
		main.day_night.time = 480.0
		main.day_night._update_look()
	if not _on:
		return
	var now := Time.get_ticks_usec()
	if _last > 0:
		_gap.append((now - _last) / 1000.0)
		_calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	_last = now


func _report(d: Dictionary) -> void:
	var line := "WEBPERF " + JSON.stringify(d)
	print(line)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("console.log(%s)" % JSON.stringify(line), true)


func build_city(n: int, center: Vector2i) -> int:
	main.territory.bonus = 999.0
	main.territory._dirty = true
	var l: Rect2i = main.model.bounds if main.model.get("bounds") != null else Rect2i(0, 0, main.model.width, main.model.height)
	var types := ["house", "farm", "house", "woodcutter", "road", "house", "barracks", "manor"]
	var placed := 0
	for r in range(3, 200, 3):
		for y in range(center.y - r, center.y + r + 1, 3):
			for x in range(center.x - r, center.x + r + 1, 3):
				if placed >= n:
					break
				if maxi(absi(x - center.x), absi(y - center.y)) != r:
					continue
				var c := Vector2i(x, y)
				if not l.has_point(c):
					continue
				var tp: String = types[placed % types.size()]
				if main.catalog.get_type(tp).is_empty():
					tp = "house"
				if main.economy.try_place(main.catalog.get_type(tp), c) == "":
					placed += 1
	main.territory.bonus = 0.0
	main.territory._dirty = true
	return placed
