extends "res://tests/test_base.gd"
## Full screen stage 1: WindowMode.plan(), the pure rule that picks the canvas
## (game pixels) and the pixel size (device px per game px) for a window mode
## and a screen, and main.apply_canvas() that makes the map area - the camera,
## map clicks and the selection-box limit - follow any landscape canvas, with a
## map smaller than the view centred. Corner mode is today's game.
## Numbers from docs/FULLSCREEN_PLAN.md (Jamie's answers 2026-12-13).
##   godot --headless --path . -s res://tests/test_window_mode.gd

const WindowMode := preload("res://scripts/window_mode.gd")
const STRIP := 48            ## the toolbar strip at the bottom of a landscape canvas

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	await test_the_numbers()
	await test_pixel_bounds()
	await test_corner()
	await test_modes()
	main = await new_main()
	cam = main.camera
	main.army.animate = false
	main.caves.set_process(false)
	main.dungeons.set_process(false)
	await test_today()
	await test_canvases()
	await test_tall_canvas()
	await test_selection_limit()
	await test_growth()
	await test_back_to_today()
	finish("window mode tests")


## Every screen Jamie's plan names: S and the canvas it gives.
func test_the_numbers() -> void:
	var cases := [
		[Vector2i(1920, 1080), 3, Vector2i(640, 360)],
		[Vector2i(2560, 1440), 4, Vector2i(640, 360)],
		[Vector2i(3840, 2160), 6, Vector2i(640, 360)],
		[Vector2i(1366, 768), 2, Vector2i(683, 384)],
		[Vector2i(1280, 720), 2, Vector2i(640, 360)],
		[Vector2i(800, 600), 1, Vector2i(800, 600)],
		[Vector2i(300, 200), 1, Vector2i(300, 256)],
	]
	var ok := true
	for c in cases:
		var p: Dictionary = WindowMode.plan("window", c[0])
		if int(p.pixel) != c[1] or p.canvas != c[2] or str(p.mode) != "window":
			ok = false
			print("  %s -> %s, want S %d canvas %s" % [c[0], p, c[1], c[2]])
		var f: Dictionary = WindowMode.plan("full", c[0])
		if f.pixel != p.pixel or f.canvas != p.canvas or str(f.mode) != "full":
			ok = false
			print("  full %s -> %s, want the same canvas as window" % [c[0], f])
	check(ok, "auto pixel: 1080p -> 640 x 360 at S 3, 1440p -> S 4, 4K -> S 6, 768p laptop -> 683 x 384 at S 2")


## The wanted pixel size is honoured when the canvas stays at least 256 x 256.
func test_pixel_bounds() -> void:
	var p: Dictionary = WindowMode.plan("window", Vector2i(1920, 1080), 2)
	check(p.pixel == 2 and p.canvas == Vector2i(960, 540), "wanted S 2 at 1920 x 1080 -> 960 x 540 (%s)" % [p])
	p = WindowMode.plan("window", Vector2i(1920, 1080), 9)
	check(p.pixel == 4 and p.canvas == Vector2i(480, 270), "wanted S 9 at 1920 x 1080 clamps to max 4 -> 480 x 270 (%s)" % [p])
	p = WindowMode.plan("window", Vector2i(1920, 1080), -3)
	check(p.pixel == 3 and p.canvas == Vector2i(640, 360), "a junk wanted size (<= 0) uses the auto rule (%s)" % [p])
	check(WindowMode.max_pixel(Vector2i(1920, 1080)) == 4, "max_pixel at 1920 x 1080 is 4 (%d)" % WindowMode.max_pixel(Vector2i(1920, 1080)))
	check(WindowMode.max_pixel(Vector2i(3840, 2160)) == 8, "max_pixel at 3840 x 2160 is 8 (%d)" % WindowMode.max_pixel(Vector2i(3840, 2160)))
	check(WindowMode.max_pixel(Vector2i(2560, 1440)) == 5, "max_pixel at 2560 x 1440 is 5 (%d)" % WindowMode.max_pixel(Vector2i(2560, 1440)))
	check(WindowMode.max_pixel(Vector2i(300, 200)) == 1, "max_pixel never goes below 1 (%d)" % WindowMode.max_pixel(Vector2i(300, 200)))
	# 256 is the floor on both sides, however small the screen.
	check(WindowMode.auto_pixel(Vector2i(300, 200)) == 1, "auto pixel on a tiny screen is 1 (%d)" % WindowMode.auto_pixel(Vector2i(300, 200)))
	p = WindowMode.plan("window", Vector2i(100, 100))
	check(p.pixel == 1 and p.canvas == Vector2i(256, 256), "a 100 x 100 page still gives the 256 x 256 floor (%s)" % [p])
	p = WindowMode.plan("full", Vector2i(2048, 320))
	check(p.pixel == 1 and p.canvas == Vector2i(2048, 320), "a very wide, short screen: S 1 and the page's canvas (%s)" % [p])


## Corner mode is today's window: 256 x 256 at the corner scale (1..4), whatever the screen.
func test_corner() -> void:
	var ok := true
	for c in [[Vector2i(1920, 1080), 3], [Vector2i(800, 600), 1], [Vector2i(3840, 2160), 4]]:
		var p: Dictionary = WindowMode.plan("corner", c[0], c[1])
		if p.pixel != c[1] or p.canvas != Vector2i(256, 256) or str(p.mode) != "corner":
			ok = false
			print("  corner %s S %d -> %s" % [c[0], c[1], p])
	check(ok, "corner: 256 x 256 at the window's own scale, whatever the screen")
	check(WindowMode.plan("corner", Vector2i(1920, 1080), 9).pixel == 4, "corner clamps the scale to 4 (%d)" % WindowMode.plan("corner", Vector2i(1920, 1080), 9).pixel)
	check(WindowMode.plan("corner", Vector2i(1920, 1080), 0).pixel == 1, "and to at least 1 (%d)" % WindowMode.plan("corner", Vector2i(1920, 1080), 0).pixel)
	check(WindowMode.plan("corner", Vector2i(1920, 1080), 2).canvas == Vector2i(256, 256), "corner's canvas is 256 x 256 (%s)" % [WindowMode.plan("corner", Vector2i(1920, 1080), 2).canvas])


func test_modes() -> void:
	var p: Dictionary = WindowMode.plan("nonsense", Vector2i(1920, 1080), 2)
	check(str(p.mode) == "corner" and p.canvas == Vector2i(256, 256) and p.pixel == 2,
		"an unknown mode plans as corner (%s)" % [p])
	check(WindowMode.BASE == 256 and WindowMode.MIN_TALL == 320,
		"BASE 256 and MIN_TALL 320 (%d / %d)" % [WindowMode.BASE, WindowMode.MIN_TALL])


# --- Part 2: a booted Main on each canvas ------------------------------------------

## The camera's own rule for canvas `c` at zoom `z`: on an axis the map does not
## fill, the map is centred and the camera is pinned there; otherwise the map's
## edge is the limit. Returns [min_cam, max_cam].
func want_limits(c: Vector2i, z: float) -> Array:
	var origin: Vector2i = main.model.origin * 16
	var map := Vector2i(main.model.width, main.model.height) * 16
	var vis := Vector2(c.x, c.y - STRIP) / z
	var lo := origin
	var hi := origin
	if vis.x > map.x:
		lo.x = origin.x + roundi((map.x - vis.x) / 2.0)
		hi.x = lo.x
	else:
		hi.x = origin.x + maxi(roundi(map.x - vis.x), 0)
	if vis.y > map.y:
		lo.y = origin.y + roundi((map.y - vis.y) / 2.0)
		hi.y = lo.y
	else:
		hi.y = origin.y + maxi(roundi(map.y - vis.y), 0)
	return [lo, hi]


## The map tile a window point is on (what the camera and the view's rule say),
## or NO_CELL where it is outside the land.
func cell_under(p: Vector2, z: float) -> Vector2i:
	var world := Vector2(cam.cam) + p / z
	var cell := Vector2i(floori(world.x / 16.0), floori(world.y / 16.0))
	return cell if main.model.in_bounds(cell) else main.view.NO_CELL


## World pixel -> window pixel at the current zoom.
func screen_of(world: Vector2) -> Vector2:
	return (world - Vector2(cam.cam)) * cam.zoom_factor()


## Apply canvas `c` the way WindowMode.plan's answer would be applied, at zoom `z`.
func set_canvas(c: Vector2i, z := 1.0) -> void:
	main.apply_canvas(c)
	await frames(2)
	cam.set_zoom_index(cam.index_of(z))
	await frames(1)


## A fresh boot with apply_canvas(256 x 256) is today's game, number for number.
func test_today() -> void:
	await set_canvas(Vector2i(256, 256))
	check(root.get_visible_rect().size == Vector2(256, 256), "apply_canvas set the canvas to 256 x 256 (%s)" % root.get_visible_rect().size)
	check(cam.view_size == Vector2i(256, 256) and cam.bottom_margin == STRIP, "today: view 256 x 256, 48 px strip (%s / %d)" % [cam.view_size, cam.bottom_margin])
	check(main.map_bottom() == 208, "today: the map ends at y 208 (%d)" % main.map_bottom())
	check(cam.min_cam() == Vector2i.ZERO and cam.max_cam() == Vector2i(48 * 16 - 256, 64 * 16 - 208),
		"today: camera range unchanged 0..%s (%s)" % [Vector2i(48 * 16 - 256, 64 * 16 - 208), cam.max_cam()])
	var p := Vector2(128, 100)
	motion(p)
	check(main.view.hover_cell == cell_under(p, 1.0), "today: a hover at %s is tile %s (%s)" % [p, cell_under(p, 1.0), main.view.hover_cell])


## Every canvas in the plan, at 1x and at 0.5x: the window's canvas, the camera's
## view and limits, and a hover in each corner of the map area.
func test_canvases() -> void:
	var hud_on: bool = main.hud.visible
	main.hud.visible = false   # the minimap is a Control at the top-right (stage 2 keeps it inside the canvas)
	var ok_vis := true
	var ok_lim := true
	var ok_hover := true
	var fails: Array = []
	for c in [Vector2i(256, 256), Vector2i(480, 270), Vector2i(640, 360), Vector2i(683, 384), Vector2i(960, 540)]:
		for z in [1.0, 0.5]:
			await set_canvas(c, z)
			var want: Array = want_limits(c, z)
			if root.get_visible_rect().size != Vector2(c):
				ok_vis = false
				fails.append("%s/%sx: canvas is %s" % [c, z, root.get_visible_rect().size])
			if cam.view_size != c or cam.bottom_margin != STRIP or main.map_bottom() != c.y - STRIP:
				ok_vis = false
				fails.append("%s/%sx: view %s margin %d map bottom %d" % [c, z, cam.view_size, cam.bottom_margin, main.map_bottom()])
			if cam.min_cam() != want[0] or cam.max_cam() != want[1]:
				ok_lim = false
				fails.append("%s/%sx: limits %s..%s, want %s..%s" % [c, z, cam.min_cam(), cam.max_cam(), want[0], want[1]])
			cam.set_cam(Vector2i(5000, 5000))
			if cam.cam != want[1]:
				ok_lim = false
				fails.append("%s/%sx: clamped to %s, want %s" % [c, z, cam.cam, want[1]])
			cam.set_cam(Vector2i(-5000, -5000))
			if cam.cam != want[0]:
				ok_lim = false
				fails.append("%s/%sx: top-left clamp %s, want %s" % [c, z, cam.cam, want[0]])
			# the four corners of the map area (one px inside the strip's top edge)
			cam.set_cam(want[0])
			for p in [Vector2(2, 2), Vector2(c.x - 3, 2), Vector2(2, c.y - STRIP - 1), Vector2(c.x - 3, c.y - STRIP - 1)]:
				motion(p)
				if main.view.hover_cell != cell_under(p, z):
					ok_hover = false
					fails.append("%s/%sx: hover at %s is %s, want %s (over_ui=%s toolbar=%s)" % [c, z, p,
						main.view.hover_cell, cell_under(p, z), main.view.over_ui(p),
						main.toolbar.get_global_rect()])
	check(ok_vis, "every canvas: the window's canvas, the camera's view and map_bottom follow it%s" % ["" if ok_vis else " :: " + ", ".join(fails)])
	check(ok_lim, "every canvas: the camera's limits are the land minus the view, or the map centred%s" % ["" if ok_lim else " :: " + ", ".join(fails)])
	check(ok_hover, "every canvas at 1x and 0.5x: a hover in each corner of the map area is the tile the camera says%s" % ["" if ok_hover else " :: " + ", ".join(fails)])
	main.hud.visible = hud_on
	await test_placement()
	await test_centred()


## A click really places on the tile the camera's rule names: the Keep first (a
## new game has none yet), then a House on each canvas.
func test_placement() -> void:
	main.territory.bonus = 99.0      # the land bonus lets a building stand anywhere (test_camera_zoom)
	main.territory._dirty = true
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 900.0
	var ok := true
	var first := true
	for c in [Vector2i(480, 270), Vector2i(640, 360), Vector2i(960, 540)]:
		await set_canvas(c)
		cam.set_cam(Vector2i(24 * 16 - c.x / 2, 40 * 16 - (c.y - STRIP) / 2))
		var type := "keep" if first else "house"
		main.toolbar.type_selected.emit(main.catalog.get_type(type))
		await frames(1)
		var cell := free_column(type, 40)
		if cell < 0:
			ok = false
			print("  %s: no free column for a %s on row 40" % [c, type])
			continue
		# the camera centred on that tile, so the click point is on screen
		cam.set_cam(Vector2i(cell * 16 + 8 - c.x / 2, 40 * 16 + 8 - (c.y - STRIP) / 2))
		await frames(1)
		var p := screen_of(Vector2(cell * 16 + 8, 40 * 16 + 8))
		var on_map: bool = p.x >= 0.0 and p.x < c.x and p.y >= 0.0 and p.y < c.y - STRIP
		var before: int = main.model.get_all_buildings().size()
		click(MOUSE_BUTTON_LEFT, p)
		await frames(1)
		var id: int = main.model.building_at(Vector2i(cell, 40))
		if not on_map or id == 0 or main.model.get_building(id).type != type or main.model.get_all_buildings().size() != before + 1:
			ok = false
			print("  %s: click at %s on tile (%d, 40): on_map=%s built=%s (%d -> %d)" % [c, p, cell, on_map, id,
				before, main.model.get_all_buildings().size()])
		first = false
	check(ok, "480 x 270, 640 x 360 and 960 x 540: a click builds on the tile under the cursor")


## First tile column where `type` may be placed with its origin on tile row `row`.
func free_column(type_id: String, row: int) -> int:
	var t: Dictionary = main.catalog.get_type(type_id)
	for x in range(0, main.model.width):
		if main.economy.check_place(t, Vector2i(x, row)) == "":
			return x
	return -1


## 960 x 540 is wider than the 768 px map at 1x: the map is centred with an equal
## dark border, a border click is no tile, and the minimap jump lands on the centre.
func test_centred() -> void:
	await set_canvas(Vector2i(960, 540))
	var map_w: int = main.model.width * 16
	check(cam.cam.x < 0 and -cam.cam.x == 960 - (map_w - cam.cam.x),
		"960 x 540 at 1x: the 768 px map is centred, %d px of border each side (%s)" % [-cam.cam.x, cam.cam])
	check(cam.min_cam().x == cam.max_cam().x, "and the camera cannot move sideways on it (%s..%s)" % [cam.min_cam(), cam.max_cam()])
	for p in [Vector2(40, 100), Vector2(920, 100), Vector2(20, 400)]:
		motion(p)
		check(main.view.hover_cell == main.view.NO_CELL, "a click in the border at %s is no tile (%s)" % [p, main.view.hover_cell])
	var before: int = main.model.get_all_buildings().size()
	main.toolbar.type_selected.emit(main.catalog.get_type("house"))
	await frames(1)
	click(MOUSE_BUTTON_LEFT, Vector2(40, 100))
	await frames(1)
	check(main.model.get_all_buildings().size() == before, "a click in the border builds nothing")
	main.toolbar.type_selected.emit({})
	await frames(1)
	var centre_y: int = roundi(main.model.height * 8.0 - (540 - STRIP) / 2.0)
	cam.jump_to(Vector2(map_w / 2.0, main.model.height * 8.0))
	check(cam.cam.x == -96 and cam.cam.y == centre_y,
		"the minimap jump to the map's centre on 960 x 540 leaves the top-left at %s (want (-96, %d))" % [cam.cam, centre_y])


## A map taller than the whole view is centred on that axis too (a 4K canvas at S 1).
func test_tall_canvas() -> void:
	cam.set_view(Vector2i(960, 1200), STRIP)
	var want: Array = want_limits(Vector2i(960, 1200), 1.0)
	check(cam.min_cam().y == cam.max_cam().y and cam.min_cam().y < 0 and cam.max_cam() == want[1],
		"960 x 1200 (taller than the 1024 px map): the map is centred, the camera pinned (%s..%s)" % [cam.min_cam(), cam.max_cam()])


# --- The selection-box limit and map growth ---------------------------------------

## The strip is not the map at any canvas, and a drag over the player's units
## selects nobody (there has been no box select since the flags).
func test_selection_limit() -> void:
	var ok := true
	for c in [Vector2i(480, 270), Vector2i(640, 360), Vector2i(960, 540)]:
		await set_canvas(c)
		main.toolbar.type_selected.emit({})
		await frames(1)
		cam.set_cam(Vector2i.ZERO)
		var u: Dictionary = main.army.spawn("melee", Vector2i(2, 3))
		var u2: Dictionary = main.army.spawn("melee", Vector2i(3, 3))
		main.army.clear_selection()
		await frames(1)
		# a press in the toolbar strip is the toolbar's, never the map's
		button(MOUSE_BUTTON_LEFT, Vector2(c.x / 2, c.y - STRIP / 2), true)
		motion(Vector2(c.x / 2 + 8, c.y - STRIP / 2))
		if main.view._drag != main.view.Drag.NONE or main.army.box_rect != Rect2():
			ok = false
			print("  %s: a press in the strip started a drag (%s)" % [c, main.view._drag])
		button(MOUSE_BUTTON_LEFT, Vector2(c.x / 2 + 8, c.y - STRIP / 2), false)
		main.toolbar.type_selected.emit({})   # the strip tap may have picked a tool
		await frames(1)
		# a drag over the two units draws no box and selects nobody
		button(MOUSE_BUTTON_LEFT, screen_of(Vector2(1 * 16 + 8, 2 * 16 + 8)), true)
		motion(screen_of(Vector2(5 * 16 + 8, 5 * 16 + 8)))
		if main.army.box_rect != Rect2():
			ok = false
			print("  %s: a drag drew a box %s" % [c, main.army.box_rect])
		button(MOUSE_BUTTON_LEFT, screen_of(Vector2(5 * 16 + 8, 5 * 16 + 8)), false)
		if u.selected or u2.selected:
			ok = false
			print("  %s: a drag over the units selected them" % c)
		# ... and a click on open ground selects nobody either
		click(MOUSE_BUTTON_LEFT, screen_of(Vector2(40 * 16 + 8, 50 * 16 + 8)))
		if u.selected or u2.selected:
			ok = false
			print("  %s: a click on open ground selected a unit" % c)
		main.army.kill(u)
		main.army.kill(u2)
	check(ok, "480 x 270, 640 x 360 and 960 x 540: the strip is not the map, and no drag selects a unit")


## The land grew (bounds_changed): the canvas stays and the camera keeps working on it.
func test_growth() -> void:
	await set_canvas(Vector2i(640, 360))
	var ok: bool = main.growth.grow_next(false)
	await frames(2)
	check(ok and main.model.width > 48, "the land grew (%d x %d from %s)" % [main.model.width, main.model.height, main.model.origin])
	check(cam.view_size == Vector2i(640, 360) and cam.bottom_margin == STRIP and main.map_bottom() == 312,
		"after growth the view is still the applied 640 x 360 canvas (%s / %d)" % [cam.view_size, cam.bottom_margin])
	var want: Array = want_limits(Vector2i(640, 360), 1.0)
	check(cam.min_cam() == want[0] and cam.max_cam() == want[1],
		"and the camera's limits are the grown land (%s..%s, want %s..%s)" % [cam.min_cam(), cam.max_cam(), want[0], want[1]])
	check(cam.min_cam() == main.model.origin * 16, "the grown land's top-left is the camera's smallest position (%s)" % cam.min_cam())
	cam.set_cam(Vector2i(5000, 5000))
	check(cam.cam == want[1], "scrolling to the edge stops at the new land's edge (%s)" % cam.cam)


## apply_canvas(256, 256) after all that: today's numbers again.
func test_back_to_today() -> void:
	await set_canvas(Vector2i(256, 256))
	check(root.get_visible_rect().size == Vector2(256, 256), "back to 256 x 256 (%s)" % root.get_visible_rect().size)
	check(cam.view_size == Vector2i(256, 256) and cam.bottom_margin == STRIP and main.map_bottom() == 208,
		"back to today: 256 x 256 view, 48 px strip, the map ends at 208 (%s / %d / %d)" % [cam.view_size, cam.bottom_margin, main.map_bottom()])
	var want: Array = want_limits(Vector2i(256, 256), 1.0)
	check(cam.min_cam() == want[0] and cam.max_cam() == want[1],
		"and the camera's limits are the (grown) land minus today's view (%s..%s)" % [cam.min_cam(), cam.max_cam()])
	cam.set_cam(Vector2i.ZERO)
	await frames(1)
	var p := Vector2(128, 100)
	motion(p)
	check(main.view.hover_cell == cell_under(p, 1.0), "a hover at %s is tile %s again (%s)" % [p, cell_under(p, 1.0), main.view.hover_cell])
