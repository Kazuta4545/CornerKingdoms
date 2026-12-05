extends Node
## Web frame time (growing map chat, step 6): the tests/grow_perf.gd scenario
## inside a web export. Not part of the game (tools/web_perf/ has a .gdignore):
##   1. copy the project (git worktree or tar, without .git/build) to a scratch folder
##   2. put web_perf.gd + web_perf.tscn in its perf/ folder (tests/ and tools/
##      are excluded from the web export) and set run/main_scene to
##      "res://perf/web_perf.tscn" in the copy's project.godot
##   3. godot --headless --path <copy> --export-release "Web" <out>/index.html
##      (official 4.7.2 web templates, SHA-512 checked)
##   4. python3 tools/web_perf/run.py <dir above out> "<out>/index.html?level=5&city=150" ...
## URL: index.html?level=5&city=150.
## Work per frame = from the first _process of the frame to
## RenderingServer.frame_post_draw (scripts, _draw calls and the WebGL calls
## of the frame). Prints one line "WEBPERF {json}" to the browser console.

const Village := preload("res://scripts/village.gd")
const FRAMES := 600

var main: Node
var level := 0
var city := 150
var _start := 0
var _work: Array = []
var _gap: Array = []
var _last := 0
var _on := false
var _pan := false
var _i := 0
var _a := Vector2.ZERO
var _b := Vector2.ZERO


func _ready() -> void:
	process_priority = -100000
	if OS.has_feature("web"):
		var q := str(JavaScriptBridge.eval("location.search", true))
		for part in q.trim_prefix("?").split("&"):
			var kv := part.split("=")
			if kv.size() == 2 and kv[0] == "level":
				level = int(kv[1])
			elif kv.size() == 2 and kv[0] == "city":
				city = int(kv[1])
	SettingsStore.default_path = "user://web_perf.cfg"
	Village.forced = 1
	RenderingServer.frame_post_draw.connect(_post_draw)
	_run.call_deferred()


func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	for i in 3:
		await get_tree().process_frame
	main.economy.base_storage = -1.0
	main.economy.update_caps()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 99999.0
	main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18))
	var grown := 0
	if main.get("growth") != null:
		for k in level:
			for c in main.caves.caves.map(func(x): return str(x.id)):
				clear_cave(c)
			main.growth.grow_next(false)
			grown += 1
			await get_tree().process_frame
	var placed := build_city(city)
	for i in 60:
		await get_tree().process_frame
	var land := land_rect()
	_a = Vector2(land.position * 16)
	_b = Vector2(land.end * 16) - Vector2(256, 208)
	var still := await measure(false)
	var pan := await measure(true)
	var out := {"level": level, "grown": grown, "land": [land.size.x, land.size.y], "buildings": placed,
		"units": main.army.units.size(), "still": still[0], "still_gap": still[1], "pan": pan[0], "pan_gap": pan[1]}
	print("WEBPERF ", JSON.stringify(out))


func land_rect() -> Rect2i:
	return main.model.bounds if main.model.get("bounds") != null else Rect2i(0, 0, main.model.width, main.model.height)


## [work stats, frame-gap stats], each [mean, p95, max] in ms over FRAMES frames.
func measure(panning: bool) -> Array:
	_work.clear()
	_gap.clear()
	_pan = panning
	_i = 0
	_last = 0
	_on = true
	while _work.size() < FRAMES:
		await get_tree().process_frame
	_on = false
	return [stats(_work), stats(_gap)]


func _process(_delta: float) -> void:
	if not _on:
		return
	var now := Time.get_ticks_usec()
	if _last > 0:
		_gap.append((now - _last) / 1000.0)
	_last = now
	if _pan and main:
		main.camera.set_cam(Vector2i(_a.lerp(_b, float(_i) / FRAMES)))
	_i += 1
	_start = now


func _post_draw() -> void:
	if _on and _start > 0:
		_work.append((Time.get_ticks_usec() - _start) / 1000.0)
		_start = 0


static func stats(a: Array) -> Array:
	if a.is_empty():
		return [0, 0, 0]
	var s := a.duplicate()
	s.sort()
	var sum := 0.0
	for x in s:
		sum += x
	return [snappedf(sum / s.size(), 0.01), snappedf(s[int(s.size() * 0.95)], 0.01), snappedf(s[-1], 0.01)]


func clear_cave(id: String) -> void:
	var c: Dictionary = main.caves.get_cave(id)
	var guard := 0
	while not c.cleared and guard < 20:
		for u in main.army.enemies().filter(func(x): return x.cave == id):
			main.army.kill(u)
		main.caves.tick(10.0)
		guard += 1


## The same city as tests/grow_perf.gd: Houses, Farms, Woodcutters and Roads
## ring by ring from the Keep (the land bonus lets them stand anywhere).
func build_city(n: int) -> int:
	main.territory.bonus = 999.0
	main.territory._dirty = true
	var land := land_rect()
	var types := ["house", "farm", "house", "woodcutter", "road", "house"]
	var placed := 0
	var center := Vector2i(23, 19)
	for r in range(3, 200, 3):
		for y in range(center.y - r, center.y + r + 1, 3):
			for x in range(center.x - r, center.x + r + 1, 3):
				if placed >= n:
					break
				if maxi(absi(x - center.x), absi(y - center.y)) != r:
					continue
				var c := Vector2i(x, y)
				if not land.has_point(c):
					continue
				var tp: String = types[placed % types.size()]
				if main.economy.try_place(main.catalog.get_type(tp), c) == "":
					placed += 1
	main.territory.bonus = 0.0
	main.territory._dirty = true
	return placed
