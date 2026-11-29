extends SceneTree
## Dungeon light crispness check. Needs a window (not --headless):
##   godot --path . -s res://tests/light_check.gd -- --out=C:/path/prefix [--spike]
## --spike: a plain dark test room with one torch and one glowing soldier
##          (step 1 of the dungeon chat, before the dungeon existed).
## default: the real game, a party inside the first dungeon, camera on them.
## For each window size 1x-4x that fits the screen it moves the window to the
## top-left of the usable area, grabs those pixels from the screen and checks:
##   - every NxN block is one colour (no blur, no sub-pixel light edges)
##   - each block matches the game's own 256x256 frame
##   - the light really works: the torch centre is lit, far away is dark, and
##     along a line through the torch over plain floor there are exactly the
##     4 darkness levels (3 hard ring edges each side, no gradient)
## Writes <prefix>_<mode>_<N>x.png when --out is given. Keep the real mouse
## away from the top-left of the screen while it runs.

const BASE := 256
const TOLERANCE := 3.0 / 255.0
const LightScript := preload("res://scripts/dungeon_light.gd")
const FLOOR := Color("81838c")    ## palette grey2

var _fails := 0
var _passes := 0


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("  ok   ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := ""
	var spike := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--spike":
			spike = true
	SettingsStore.default_path = "user://test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	var probe := {}   # torch centre / line to test, in SCREEN (game) pixels
	if spike:
		probe = _build_spike()
	else:
		probe = await _build_game()
	if probe.is_empty():
		check(false, "scene built")
		_finish()
		return
	var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	for n in [1, 2, 3, 4]:
		if not WindowSizer.fits(usable, n):
			print("skip %dx: doesn't fit the usable area %s" % [n, usable.size])
			continue
		var size := Vector2i(BASE * n, BASE * n)
		var pos := usable.position + Vector2i(8, 8)
		root.size = size
		root.position = pos
		for _i in 12:
			await RenderingServer.frame_post_draw
		check(root.size == size, "%dx: window is %s" % [n, root.size])
		var frame := root.get_texture().get_image()
		frame.convert(Image.FORMAT_RGBA8)
		check(frame.get_size() == Vector2i(BASE, BASE), "%dx: game renders 256x256 (%s)" % [n, frame.get_size()])
		var grab := DisplayServer.screen_get_image_rect(Rect2i(root.position, root.size))
		if grab == null:
			check(false, "%dx: screen grab" % n)
			continue
		grab.convert(Image.FORMAT_RGBA8)
		if out != "":
			grab.save_png("%s_%s_%dx.png" % [out, "spike" if spike else "game", n])
		var blurred := 0
		var mismatched := 0
		for by in BASE:
			for bx in BASE:
				var c := grab.get_pixel(bx * n, by * n)
				for dy in n:
					for dx in n:
						if grab.get_pixel(bx * n + dx, by * n + dy) != c:
							blurred += 1
							break
				var f := frame.get_pixel(bx, by)
				if absf(c.r - f.r) > TOLERANCE or absf(c.g - f.g) > TOLERANCE or absf(c.b - f.b) > TOLERANCE:
					mismatched += 1
		check(blurred == 0, "%dx: every %dx%d block is one colour (%d blurred blocks)" % [n, n, n, blurred])
		check(mismatched == 0, "%dx: screen matches the 256x256 frame (%d blocks differ)" % [n, mismatched])
		if probe.has("game"):
			_check_game_light(frame, probe.game, n)
		else:
			_check_bands(frame, probe, n)
	_finish()


func _finish() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	print("light check: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)


## The light is on and stepped: torch centre = floor colour (no darkness),
## far corner = darkest level, and a row through the torch over plain floor
## goes through exactly 4 distinct colours in hard steps.
func _check_bands(frame: Image, probe: Dictionary, n: int) -> void:
	var c: Vector2i = probe.center
	var lit := frame.get_pixelv(c)
	var floor_col: Color = probe.floor
	check(_near(lit, floor_col), "%dx: torch centre %s is full light %s (floor %s)" % [n, c, lit.to_html(false), floor_col.to_html(false)])
	var dark := frame.get_pixelv(probe.dark_at)
	var want := floor_col.lerp(Color("1a1420"), LightScript.LEVEL_ALPHA[0])
	check(_near(dark, want, 4.0 / 255.0), "%dx: unlit floor %s is the darkest level (%s, want %s)" % [n, probe.dark_at, dark.to_html(false), want.to_html(false)])
	var seen: Array[Color] = []
	var steps := 0
	var prev := Color(-1, -1, -1)
	for x in range(probe.row_from, probe.row_to + 1):
		var col := frame.get_pixel(x, c.y)
		if col != prev:
			steps += 1
			prev = col
		var known := false
		for s in seen:
			if s == col:
				known = true
		if not known:
			seen.append(col)
	check(seen.size() == 4, "%dx: row through the torch has exactly 4 light levels (%d)" % [n, seen.size()])
	check(steps == 7, "%dx: and 6 hard ring edges, no gradient (%d runs)" % [n, steps])


func _near(a: Color, b: Color, tol := TOLERANCE) -> bool:
	return absf(a.r - b.r) <= tol and absf(a.g - b.g) <= tol and absf(a.b - b.b) <= tol


## Plain grey floor, one torch light at (64, 72), one soldier with a glow.
func _build_spike() -> Dictionary:
	var room := Node2D.new()
	root.add_child(room)
	var floor_rect := ColorRect.new()
	floor_rect.color = FLOOR
	floor_rect.size = Vector2(BASE, BASE)
	floor_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.add_child(floor_rect)
	var soldier := Sprite2D.new()
	soldier.texture = load("res://assets/sprites/units/melee_0.png")
	soldier.centered = false
	soldier.position = Vector2(170, 150)
	room.add_child(soldier)
	var light: Node2D = LightScript.new()
	light.setup(Vector2i(BASE, BASE))
	room.add_child(light)
	light.set_lights([Vector4(64, 72, 44, 3), Vector4(175, 154, 22, 3)])
	return {"center": Vector2i(64, 72), "floor": FLOOR, "dark_at": Vector2i(240, 20),
		"row_from": 64 - 50, "row_to": 64 + 50}


## The real game: a party inside the Hollow Crypt, camera on the entry
## room, everything frozen so the frame stays the same.
var _game: Node
func _build_game() -> Dictionary:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_game = main
	for _i in 3:
		await process_frame
	var e: Economy = main.economy
	for id in e.resources.ids:
		e.resources.stock[id] = 50.0
	e.try_place(main.catalog.get_type("keep"), Vector2i(22, 18))
	var cave: Dictionary = main.caves.get_cave("hollow")
	while not cave.cleared:
		for u in main.army.enemies().filter(func(x): return x.cave == "hollow"):
			main.army.kill(u)
		main.caves.tick(10.0)
	var party: Array = main.army.spawn_party("melee", 3, cave.tile + Vector2i(-1, 4))
	main.army._select(party, false)
	main.dungeons.on_cave_click(cave.tile)
	var w: Node2D = null
	for _i in 900:
		await process_frame
		w = main.dungeons.worlds.get("hollow")
		if w and w.soldier_count() == 3 and main.dungeons.viewing == "hollow":
			break
	if w == null or w.soldier_count() != 3:
		return {}
	for _i in 30:
		await process_frame
	main.set_process(false)
	main.army.animate = false
	w.army.animate = false
	w.animate = false
	w.army.clear_selection()
	main.camera.set_cam(Vector2i(0, 0))
	for _i in 4:
		await process_frame
	return {"game": w}


## Real dungeon frame: whatever the textures, pixels the light maths puts in a
## brighter level must be brighter on screen, and there are at most 4 levels.
func _check_game_light(frame: Image, w: Node2D, n: int) -> void:
	var sum := [0.0, 0.0, 0.0, 0.0]
	var cnt := [0, 0, 0, 0]
	var cam: Vector2i = _game.camera.cam
	for y in range(16, 200):        # below the stock bar, above the toolbar
		for x in range(0, 190):     # left of the minimap
			var lv: int = w.light_at(Vector2(x + cam.x, y + cam.y) + Vector2(0.5, 0.5))
			sum[lv] += frame.get_pixel(x, y).get_luminance()
			cnt[lv] += 1
	var avg := []
	for i in 4:
		if cnt[i] > 0:
			avg.append(sum[i] / cnt[i])
	var rising := true
	for i in range(1, avg.size()):
		if avg[i] <= avg[i - 1]:
			rising = false
	check(avg.size() >= 3, "%dx: the dungeon view shows %d light levels" % [n, avg.size()])
	check(rising, "%dx: brighter level = brighter pixels on screen %s" % [n, avg.map(func(v): return snappedf(v, 0.01))])
