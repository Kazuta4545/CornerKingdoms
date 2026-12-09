extends "res://tests/test_base.gd"
## Portrait phone layout, build-plan step 3: the map area. In portrait the canvas
## is 256 x N and only its top 256 x 256 is the map; the rest is the deck, which
## the camera, map clicks and the selection box must treat as "not the map".
## Desktop numbers (256 x 208 map above the 48 px toolbar strip) must not move.
##   godot --headless --path . -s res://tests/test_phone_map_area.gd

const PhoneLayout := preload("res://scripts/phone_layout.gd")
const Village := preload("res://scripts/village.gd")

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	Village.forced = 1   # village mode: the toast and the hint banner exist
	main = await new_main()
	await test_desktop_numbers()
	await test_portrait_camera()
	await test_map_clicks()
	await test_deck_clicks()
	await test_selection_box()
	await test_toast_and_banner()
	await test_back_to_desktop()
	Village.forced = -1
	finish("phone map area tests")


## What phone_canvas.gd does on a page change: the canvas size, then the game's map area.
func set_canvas(p: Dictionary) -> void:
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)


func portrait() -> Dictionary:
	# iPhone 13 page: 390 x 664 css px at 3 device px per css px -> canvas 256 x 497
	return PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)


func test_desktop_numbers() -> void:
	check(main.map_bottom() == 208, "desktop: the map ends at y 208 (%d)" % main.map_bottom())
	check(cam.view_size == Vector2i(256, 256) and cam.bottom_margin == 48, "desktop: view 256 x 256, 48 px strip")
	check(cam.max_cam() == Vector2i(48 * 16 - 256, 64 * 16 - 208), "desktop: camera range unchanged (%s)" % cam.max_cam())


func test_portrait_camera() -> void:
	var p := portrait()
	check(p.on and p.height == 497, "the plan under test: iPhone 13 is on, canvas 497 (%s)" % [p])
	set_canvas(p)
	await frames(2)
	check(root.get_visible_rect().size == Vector2(256, 497), "the test canvas really is 256 x 497 (%s)" % root.get_visible_rect().size)
	check(cam.view_size == Vector2i(256, 497), "portrait: camera view is the whole canvas (%s)" % cam.view_size)
	check(cam.bottom_margin == 241, "portrait: the deck (241) is the camera's bottom margin (%d)" % cam.bottom_margin)
	check(main.map_bottom() == 256, "portrait: the map ends at y 256 (%d)" % main.map_bottom())
	var biggest := Vector2i(48 * 16 - 256, 64 * 16 - 256)
	check(cam.max_cam() == biggest, "portrait: camera range = map minus a 256 x 256 view %s (%s)" % [biggest, cam.max_cam()])
	cam.set_cam(Vector2i(5000, 5000))
	check(cam.cam == biggest, "portrait: the camera stops at the land's bottom-right edge (%s)" % cam.cam)
	cam.set_cam(Vector2i(-50, -50))
	check(cam.cam == Vector2i.ZERO, "portrait: and at the top-left edge (%s)" % cam.cam)
	cam.jump_to(Vector2(400, 300))
	check(cam.cam == Vector2i(272, 172), "portrait: the minimap jump centres a 256 x 256 map (%s)" % cam.cam)
	# The bottom tile row (y 63) is fully visible with the camera at its lowest, above the deck.
	cam.set_cam(Vector2i(5000, 5000))
	var bottom_row_end: int = 64 * 16 - cam.cam.y
	check(bottom_row_end == 256, "portrait: the last land row ends exactly at the map's bottom edge (%d)" % bottom_row_end)
	main.set_camera_to_town()
	check(cam.bottom_margin == 241 and cam.view_size == Vector2i(256, 497),
		"portrait: set_camera_to_town keeps the margin (%d)" % cam.bottom_margin)


## First tile column where `type` may be placed with its origin on tile row `row`.
func free_column(type_id: String, row: int) -> int:
	var t: Dictionary = main.catalog.get_type(type_id)
	for x in range(0, main.model.width):
		if main.economy.check_place(t, Vector2i(x, row)) == "":
			return x
	return -1


func test_map_clicks() -> void:
	# Camera scrolled onto the map's start row (the Keep rule refuses the old top rows).
	cam.set_cam(Vector2i(24 * 16 - 100, 40 * 16 - 144))
	await frames(1)
	var v = main.view
	check(not v.selected_type.is_empty() and v.selected_type.id == "keep", "the Keep tool is in hand")
	var col := free_column("keep", 40)
	check(col >= 0, "a free spot for the Keep on tile row 40 (column %d)" % col)
	var p := scr(Vector2(col * 16 + 8, 40 * 16 + 8))
	motion(p)
	check(v.hover_cell == Vector2i(col, 40), "portrait: hover at %s is tile (%d, 40) (%s)" % [p, col, v.hover_cell])
	click(MOUSE_BUTTON_LEFT, p)
	await frames(1)
	var id: int = main.model.building_at(Vector2i(col, 40))
	check(id != 0 and main.model.get_building(id).type == "keep",
		"portrait: a click at %s builds the Keep on tile (%d, 40)" % [p, col])


func test_deck_clicks() -> void:
	var v = main.view
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 900.0
	# A house on the map works (positive control), then the same taps in the deck do nothing.
	main.toolbar.type_selected.emit(main.catalog.get_type("house"))
	await frames(1)
	check(not v.selected_type.is_empty() and v.selected_type.id == "house", "the House tool is in hand")
	cam.set_cam(Vector2i(24 * 16 - 100, 40 * 16 - 144))
	await frames(1)
	var before: int = main.model.get_all_buildings().size()
	var hx := free_column("house", 40)
	var hp := scr(Vector2(hx * 16 + 8, 40 * 16 + 8))
	click(MOUSE_BUTTON_LEFT, hp)
	await frames(1)
	check(hx >= 0 and main.model.get_all_buildings().size() == before + 1,
		"portrait: a House click on the map (tile %d, 40 at %s) builds (control)" % [hx, hp])
	before = main.model.get_all_buildings().size()
	var ok := true
	for p in [Vector2(40, 256), Vector2(128, 300), Vector2(60, 400), Vector2(200, 496)]:
		motion(p)
		if v.hover_cell != v.NO_CELL:
			ok = false
			print("  hover at deck point %s = %s" % [p, v.hover_cell])
		click(MOUSE_BUTTON_LEFT, p)
		await frames(1)
		if main.model.get_all_buildings().size() != before:
			ok = false
			print("  a tool click at deck point %s placed a building" % p)
	check(ok, "portrait: clicks in the deck (y >= 256) never place anything and show no hover")
	# no tool: a press in the deck must not start a selection box
	main.toolbar.type_selected.emit({})
	await frames(1)
	cam.set_cam(Vector2i.ZERO)
	var u: Dictionary = main.army.spawn("melee", Vector2i(2, 3))
	main.army.clear_selection()
	# (x 3 = the deck's side margin: since step 4 the deck has buttons, and a press on one is a tap on it)
	button(MOUSE_BUTTON_LEFT, Vector2(3, 300), true)
	check(v._drag == v.Drag.NONE, "portrait: a press in the deck starts no drag")
	button(MOUSE_BUTTON_LEFT, Vector2(3, 300), false)
	check(main.army.box_rect == Rect2() and not u.selected, "portrait: no selection box, nothing selected")
	# ... while a click on a soldier inside the map selects nothing (only a flag does)
	click(MOUSE_BUTTON_LEFT, Vector2(2 * 16 + 8, 3 * 16 + 8))
	check(not u.selected and main.armies.selected_id == 0, "portrait: a click on a soldier inside the map selects nothing")
	main.army.kill(u)


func test_selection_box() -> void:
	cam.set_cam(Vector2i.ZERO)
	var army = main.army
	var inside: Dictionary = army.spawn("melee", Vector2i(8, 12))      # y 192-208: in the map
	var hidden: Dictionary = army.spawn("melee", Vector2i(9, 18))      # y 288: under the deck
	await frames(1)
	var v = main.view
	main.toolbar.type_selected.emit({})
	await frames(1)
	# a drag from the map into the deck selects nothing: there is no box any more
	button(MOUSE_BUTTON_LEFT, Vector2(100, 150), true)
	motion(Vector2(180, 150))
	motion(Vector2(180, 340))
	check(army.box_rect == Rect2(), "portrait: no selection box is drawn any more (%s)" % army.box_rect)
	button(MOUSE_BUTTON_LEFT, Vector2(180, 340), false)
	check(not inside.selected and not hidden.selected,
		"portrait: a drag into the deck selects nobody")
	army.kill(inside)
	army.kill(hidden)


func test_toast_and_banner() -> void:
	var a = main.village.achievements
	a._show_toast({"id": "first_stone", "name": "First Stone"})
	var r: Rect2 = a.toast.get_global_rect()
	check(r.end.y <= main.map_bottom() - 14 and r.position.y >= 0.0 and r.end.x <= 256.0,
		"portrait: the toast sits above the map's bottom edge (%s)" % r)
	var t = main.village.tutorial
	t.current = {"id": "probe", "text": "Place your Keep on open grass"}
	t._show()
	# Step 5 (on purpose): in portrait the deck's info lines say the hint, so no banner floats
	# over the map (it used to sit above the map's bottom edge; the desktop placement is
	# unchanged and still uses map_bottom(); test_phone_deck_states checks it back on the map when turned sideways).
	check(not t.banner.visible, "portrait: the hint is in the deck, no banner on the map (%s)" % t.banner.get_global_rect())


func test_back_to_desktop() -> void:
	set_canvas(PhoneLayout.plan(Vector2i(2532, 1020), 3.0, true))   # turned sideways: off
	await frames(2)
	check(main.map_bottom() == 208, "sideways: the map ends at y 208 again (%d)" % main.map_bottom())
	check(cam.view_size == Vector2i(256, 256) and cam.bottom_margin == 48, "sideways: 256 x 256 view, 48 px strip")
	check(cam.max_cam() == Vector2i(48 * 16 - 256, 64 * 16 - 208), "sideways: desktop camera range back (%s)" % cam.max_cam())
	# a click on the strip is not a map click (the toolbar is there), as before
	main.toolbar.type_selected.emit(main.catalog.get_type("keep"))
	var before: int = main.model.get_all_buildings().size()
	click(MOUSE_BUTTON_LEFT, Vector2(128, 250))
	check(main.model.get_all_buildings().size() == before, "sideways: the toolbar strip still takes the click")
