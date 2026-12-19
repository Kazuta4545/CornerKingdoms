extends "res://tests/test_base.gd"
## Drives the real main scene with simulated mouse/keyboard events. Run:
##   godot --headless --path . -s res://tests/test_scene.gd
## Screenshot (needs a window, not --headless):
##   godot --path . -s res://tests/test_scene.gd -- --shot=C:/path/shot.png


## Window position of the middle of tile (x, y) with the camera where it is.


func over_ui(main, p: Vector2) -> bool:
	for c in main.view.ui_blockers:
		if c.is_visible_in_tree() and c.get_global_rect().has_point(p):
			return true
	return false


func _initialize() -> void:
	# Own settings file with a clean start: never read or overwrite the player's
	# user://settings.cfg (their tutorial hints, zoom and game speed live there),
	# and saves go to the test files (SaveGame.path_for keys off this path).
	SettingsStore.default_path = "user://test_scene.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	check(main.settings.path != "user://settings.cfg",
		"the real scene runs on a test settings file, not the player's (%s)" % main.settings.path)
	check(SaveGame.path_for(SaveGame.MANUAL) != "user://savegame.json"
		and SaveGame.path_for(SaveGame.AUTO) != "user://autosave.json",
		"saves go to test files, not the player's (%s, %s)" % [SaveGame.path_for(SaveGame.MANUAL), SaveGame.path_for(SaveGame.AUTO)])
	var m: GridModel = main.model
	var v = main.view
	var tb = main.toolbar
	var cat: BuildingCatalog = main.catalog
	cam = main.camera
	# This test checks grid input, not the economy: give plenty of resources and
	# population so costs never block it (economy rules: tests/test_economy.gd).
	for r in main.economy.resources.ids:
		main.economy.resources.stock[r] = 99999.0
	main.economy.base_population = 999
	# Same idea for the Keep and influence (their rules: tests/test_influence.gd):
	# a Keep away from the tiles used below, and influence over the whole map.
	check(main.economy.try_place(cat.get_type("keep"), Vector2i(20, 40)) == "", "Keep placed first")
	main.territory.bonus = 99.0
	main.territory._dirty = true
	await process_frame
	var keep_cells := m.occupied_count()
	cam.set_cam(Vector2i.ZERO)
	var W := m.width
	var H := m.height
	print("grid %dx%d, %d building types" % [W, H, cat.types.size()])

	# Toolbar is generated from data
	check(tb._buttons.size() == cat.types.size(), "one toolbar button per building type")
	var map_view_h: int = 256 - main.STRIP
	check(tb.get_global_rect().position.y >= map_view_h - 0.5,
		"toolbar sits below the map view (top=%s)" % tb.get_global_rect().position.y)

	# Hover follows the mouse across every tile: the camera visits the map
	# screen by screen; tiles under the minimap / toolbar are checked from the
	# next screen instead.
	var seen := {}
	var follows := true
	var cx := 0
	while true:
		var cy := 0
		while true:
			cam.set_cam(Vector2i(cx, cy))
			for y in H:
				for x in W:
					var p := tile(x, y)
					if p.x < 0 or p.y < 0 or p.x >= 256 or p.y >= map_view_h or over_ui(main, p):
						continue
					motion(p)
					if v.hover_cell != Vector2i(x, y):
						follows = false
					seen[Vector2i(x, y)] = true
			if cy >= cam.max_cam().y:
				break
			cy = mini(cy + 112, cam.max_cam().y)
		if cx >= cam.max_cam().x:
			break
		cx = mini(cx + 160, cam.max_cam().x)
	# The top-right corner of the map hides under the minimap at the last
	# screen: hide the minimap (M) and check those tiles too.
	key(KEY_M)
	cam.set_cam(Vector2i(cam.max_cam().x, 0))
	await process_frame
	for y in H:
		for x in W:
			var p := tile(x, y)
			if seen.has(Vector2i(x, y)) or p.x < 0 or p.y < 0 or p.x >= 256 or p.y >= map_view_h or over_ui(main, p):
				continue
			motion(p)
			if v.hover_cell != Vector2i(x, y):
				follows = false
			seen[Vector2i(x, y)] = true
	key(KEY_M)
	var unseen := []
	for y in H:
		for x in W:
			if not seen.has(Vector2i(x, y)):
				unseen.append(Vector2i(x, y))
	if not unseen.is_empty():
		print("  unseen tiles: ", unseen)
	check(follows and seen.size() == W * H, "hover follows mouse over all %d tiles (%d checked)" % [W * H, seen.size()])
	cam.set_cam(Vector2i(37, 53))   # not a whole tile: clicks must still land right
	motion(tile(5, 5))
	check(v.hover_cell == Vector2i(5, 5), "hover right with the camera at (37, 53)")
	cam.set_cam(Vector2i.ZERO)
	motion(tb.get_global_rect().get_center())
	check(v.hover_cell == v.NO_CELL, "hover cleared over toolbar")

	# Toolbar capacity, paging and the hover info box (no cut-off tooltips)
	var win := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var grid_bottom := H * 16
	check(tb.per_page >= 9, "toolbar shows at least 9 buttons per page (%d)" % tb.per_page)
	check(main.layout_problem == "", "layout guard: grid and toolbar fit (%s)" % main.layout_problem)
	check(main.check_layout(256, 16 * 16, int(tb.get_combined_minimum_size().y)) != "",
		"layout guard flags a 16x16 grid under the toolbar")
	var all_ok := true
	var info_ok := true
	var info_worst := ""
	check(tb.is_hidden(cat.types.find(cat.get_type("keep"))), "Keep button hidden once the Keep exists")
	for i in tb.shown_indices():
		tb.show_page(tb.page_of(i))
		await process_frame
		var r: Rect2 = tb._buttons[i].get_global_rect()
		if not (tb._buttons[i].is_visible_in_tree() and win.encloses(r) and r.position.y >= map_view_h):
			all_ok = false
			print("  button %d rect %s visible=%s" % [i, r, tb._buttons[i].is_visible_in_tree()])
		motion(r.get_center())
		await process_frame
		var box: Control = tb.info_box()
		if box == null:
			info_ok = false
			info_worst = "no info box for button %d" % i
			continue
		var br := box.get_global_rect()
		if not win.encloses(br) or br.end.y > tb.get_global_rect().position.y + 0.5:
			info_ok = false
			info_worst = "button %d box %s" % [i, br]
		for l in tb.info_lines():
			var need: float = l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				l.get_theme_font_size("font_size")).x
			if need > l.size.x + 0.5 or not win.encloses(l.get_global_rect()):
				info_ok = false
				info_worst = "line '%s' needs %.0f px, has %.0f" % [l.text, need, l.size.x]
		if i == 0:
			print("  info box for %s: %s at %s" % [cat.types[i].id,
				" | ".join(tb.info_lines().map(func(l): return l.text)), br])
	check(all_ok, "every toolbar button is reachable, inside the window and below the grid")
	check(info_ok, "hover info box is inside the window, above the toolbar, no text cut off %s" % info_worst)
	if tb.page_count() > 1:
		tb.show_page(0)
		await process_frame
		click(MOUSE_BUTTON_LEFT, tb._next.get_global_rect().get_center())
		# First button of page 2 = the per_page-th SHOWN button (a raw index
		# would land on the hidden Keep: review #10).
		check(tb.page == 1 and tb._buttons[tb.shown_indices()[tb.per_page]].is_visible_in_tree(), "> arrow shows the next page")
	tb.show_page(0)
	motion(tile(3, 3))
	await process_frame
	check(tb.info_box() == null, "info box hides when the mouse leaves the toolbar")

	# Nothing selected: left click does nothing
	click(MOUSE_BUTTON_LEFT, tile(3, 3))
	check(m.occupied_count() == keep_cells, "no placement without a selection")

	# Pick first 2x2 type with key 1 (farm/house in current data)
	key(KEY_1)
	var t0: Dictionary = cat.types[0]
	check(v.selected_type.get("id") == t0.id, "key 1 selects %s" % t0.id)
	var s: Vector2i = t0.size

	# Valid / invalid highlight
	motion(tile(0, 0))
	check(v.hover_is_valid(), "highlight valid at 0,0")
	motion(tile(W - s.x + 1, 0))
	check(not v.hover_is_valid() or s.x == 1, "highlight invalid hanging off right edge")
	motion(tile(0, H - s.y + 1))
	check(not v.hover_is_valid() or s.y == 1, "highlight invalid hanging off bottom edge")

	# Place, then overlap
	click(MOUSE_BUTTON_LEFT, tile(0, 0))
	check(m.count_by_type(t0.id) == 1, "left click places %s" % t0.id)
	motion(tile(s.x - 1, s.y - 1))
	check(not v.hover_is_valid(), "highlight invalid over existing building")
	click(MOUSE_BUTTON_LEFT, tile(s.x - 1, s.y - 1))
	check(m.count_by_type(t0.id) == 1, "overlap click places nothing")

	# Edge placement (bottom-right corner of the whole map: camera there first)
	cam.set_cam(cam.max_cam())
	click(MOUSE_BUTTON_LEFT, tile(W - s.x, H - s.y))
	check(m.building_at(Vector2i(W - 1, H - 1)) != 0, "placed flush in bottom-right corner")
	cam.set_cam(Vector2i(cam.max_cam().x, 0))
	click(MOUSE_BUTTON_LEFT, tile(W - 1, 6))
	check(m.building_at(Vector2i(W - 1, 6)) == 0 or s.x == 1, "off-grid click places nothing")
	cam.set_cam(Vector2i.ZERO)

	# Drag-place along row 25 (row 5 is the cave band now, with its cave
	# enemies wandering the rows below it): occupied tiles are skipped,
	# no overlaps. The camera moved down with the row.
	cam.set_cam(Vector2i(0, 320))
	var before := m.occupied_count()
	motion(tile(2, 25))
	button(MOUSE_BUTTON_LEFT, tile(2, 25), true)
	for x in range(2, 12):
		motion(tile(x, 25))
	button(MOUSE_BUTTON_LEFT, tile(11, 25), false)
	var dragged := (m.occupied_count() - before) / (s.x * s.y)
	check(dragged == 10 / s.x, "drag placed %d buildings side by side (got %d)" % [10 / s.x, dragged])
	# Drag again over the same occupied row: nothing new
	before = m.occupied_count()
	button(MOUSE_BUTTON_LEFT, tile(2, 25), true)
	for x in range(2, 12):
		motion(tile(x, 25))
	button(MOUSE_BUTTON_LEFT, tile(11, 25), false)
	check(m.occupied_count() == before, "drag over occupied tiles places nothing")
	# After release, moving does not keep placing
	motion(tile(2, 29))
	motion(tile(8, 29))
	check(m.occupied_count() == before, "no placing after button released")
	cam.set_cam(Vector2i.ZERO)

	# Click a toolbar button: selects it, places nothing under it
	if tb._buttons.size() >= 3:
		before = m.occupied_count()
		click(MOUSE_BUTTON_LEFT, tb._buttons[2].get_global_rect().get_center())
		check(v.selected_type.get("id") == cat.types[2].id, "toolbar click selects %s" % cat.types[2].id)
		check(m.occupied_count() == before, "toolbar click places nothing on the grid")
		click(MOUSE_BUTTON_LEFT, tile(11, 2))
		check(m.building_at(Vector2i(11, 2)) != 0, "places the toolbar-selected type")

	# Right click with a tool drops the tool and removes nothing.
	var n_before: int = m.get_all_buildings().size()
	click(MOUSE_BUTTON_RIGHT, tile(s.x - 1, s.y - 1))
	check(m.get_all_buildings().size() == n_before and v.selected_type.is_empty() and not tb.has_selection(),
		"right click drops the tool and removes nothing")
	click(MOUSE_BUTTON_RIGHT, tile(s.x - 1, s.y - 1))
	check(m.get_all_buildings().size() == n_before, "right click with no tool removes nothing")

	# Demolish tool (X): a click removes the whole building via any of its
	# tiles; a drag removes a row.
	key(KEY_X)
	check(v.demolish and tb.is_demolish(), "X picks the Demolish tool")
	click(MOUSE_BUTTON_LEFT, tile(s.x - 1, s.y - 1))
	check(m.building_at(Vector2i(0, 0)) == 0, "Demolish click on a non-origin tile removes the building")
	check(m.get_all_buildings().size() == n_before - 1, "exactly one building removed")
	cam.set_cam(Vector2i(0, 320))
	motion(tile(2, 25))
	button(MOUSE_BUTTON_LEFT, tile(2, 25), true)
	for x in range(2, 12):
		motion(tile(x, 25))
	button(MOUSE_BUTTON_LEFT, tile(11, 25), false)
	var row_clear := true
	for x in range(2, 12):
		if m.building_at(Vector2i(x, 25)) != 0:
			row_clear = false
	check(row_clear, "Demolish drag removes the whole row")

	# Esc deselects (does not open the menu while something is selected)
	key(KEY_ESCAPE)
	check(not v.demolish and not tb.has_selection() and not main.menu.is_open(), "Esc deselects")
	key(KEY_1)
	key(KEY_ESCAPE)
	check(v.selected_type.is_empty() and not main.menu.is_open(), "Esc deselects a building")

	# Optional screenshot with a selection + hover visible
	var shot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
	if shot != "" and DisplayServer.get_name() != "headless":
		click(MOUSE_BUTTON_LEFT, tile(0, 0)) # nothing selected: no-op
		key(KEY_2)
		click(MOUSE_BUTTON_LEFT, tile(0, 0))
		key(KEY_3)
		click(MOUSE_BUTTON_LEFT, tile(3, 0))
		key(KEY_1)
		click(MOUSE_BUTTON_LEFT, tile(6, 2))
		motion(tile(7, 3)) # overlaps -> red highlight
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shot)
		print("screenshot saved: ", shot)

	finish("scene tests")
