extends "res://tests/ui_audit.gd"
## Dusk B-uiclear (K21): the UI never blocks the map, and is slimmer.
##   godot --headless --path . -s res://tests/test_ui_clear.gd
## Rule 1: every tile of the three played maps (meadow, glacier_teeth,
##         ashfall_caldera) is scrolled clear of every click-catching panel and
##         clicked (the click reaches grid_view), on desktop and the 4 phone
##         layouts, in every popup state, at zoom 1 and (desktop) 0.5 / 2.
## Rule 2: the empty parts of panels let clicks through: only buttons, the
##         minimap, the impress meter and the quest header row catch; a click on
##         an empty pixel of each HUD panel reaches the map; a click on the empty
##         background of the 3 big popups closes the popup and is eaten.
## Rule 3: HudFade steps a panel aside (35%, clicks through) while a selected /
##         inspected unit, the armed tool's hover cell or an active drag is under
##         or within 12 px of it; the cursor alone never hides a panel (hovering
##         shows it full); back in 0.15 s; reduce motion snaps to the same states.
## Rule 4: slimmer panels (quest, People, Research, Den, desire, stock bar,
##         minimap), the hint banner hides while a popup is open, the HUD column
##         lets clicks through while faded, Esc menu plays only menu_throw.
## Re-uses tests/ui_audit.gd: its town, layout and state helpers, rect walk and
## camera clamp arithmetic (camera.min_cam()..max_cam(), screen = world - cam).

const MAPS := ["meadow", "glacier_teeth", "ashfall_caldera"]
const SWEEP_STATES := ["normal", "research_panel", "den_panel", "people_panel",
	"desire_panel", "quest_collapsed", "busy_all"]
const SAVE_TITLE := "Place your Keep"
const PROBE_HINT_TEXT := "Every building grows your ring of land"

var _maps_done := 0


## A real hint of data/hints.json (the one a real game shows in the test town),
## used where reset_normal's toolbar state leaves no hint current.
func _probe_hint() -> Dictionary:
	for h in main.village.tutorial.hints:
		if str(h.get("text", "")) == PROBE_HINT_TEXT:
			return h.duplicate()
	return {"id": "uiclear", "text": PROBE_HINT_TEXT}


func _initialize() -> void:
	SettingsStore.default_path = CFG
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG))
	Village.forced = 1
	WeatherScript.forced = 1
	WeatherScript.pinned = ""
	DayNightScript.forced = 0
	TreesScript.forced = 0
	WolfScript.forced = 0
	SaveIconScript.forced = 1
	TransitionScript.forced = 0
	# --- meadow: the panel rules (2, 3, 4) ---
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	await setup_town()
	main.hud_fade.test_mouse = Vector2(-1, -1)
	main.hud_fade.tick(0.5)
	await apply_desktop()
	await _test_rule2_structure()
	await _test_rule2_clicks()
	await _test_rule3_step_aside()
	await _test_rule4_slimmer()
	await _test_rule4_misc()
	main.free()
	await frames(2)
	# --- rule 1: every tile of every played map, every layout, state, zoom ---
	for map_id in MAPS:
		MapCatalog.pending_new = map_id
		main = await new_main()
		await setup_town()
		main.hud_fade.test_mouse = Vector2(-1, -1)
		main.hud_fade.tick(0.5)
		await _sweep_map(map_id)
		main.free()
		await frames(2)
		_maps_done += 1
	check(_maps_done == MAPS.size(), "all %d played maps swept (%d)" % [MAPS.size(), _maps_done])
	Village.forced = -1
	WeatherScript.reset()
	DayNightScript.forced = -1
	TreesScript.forced = -1
	WolfScript.forced = -1
	SaveIconScript.forced = -1
	TransitionScript.forced = -1
	Look.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG))
	finish("ui clear tests")


# --- shared helpers --------------------------------------------------------------

## Put the town in one of the 7 measured states (after a clean reset).
func _set_state(key: String) -> void:
	await reset_normal()
	match key:
		"research_panel":
			main.research_panel.open()
		"den_panel":
			main.den_panel.open(main.town.wolf, den_id)
		"people_panel":
			main.village.toggle_people()
		"desire_panel":
			open_desire_panel()
		"quest_collapsed":
			main.village.quest_panel.toggle()
		"busy_all":
			main.village.toggle_people()
			main.view.inspect.pick_building(house_id)
			open_desire_panel()
			set_transients()
	await frames(2)


## Put back whatever a map click changed (a building opened its panel or armed,
## a flag got selected, the inspection moved), so the sweep keeps its state.
func _quiet_state(key: String) -> void:
	var rp = main.research_panel
	var want_r: bool = key == "research_panel"
	if rp.is_open() != want_r:
		if want_r:
			rp.open()
		else:
			rp.close()
	var dp = main.den_panel
	var want_d: bool = key == "den_panel"
	if dp.is_open() != want_d:
		if want_d:
			dp.open(main.town.wolf, den_id)
		else:
			dp.close()
	var pp = main.village.people_panel
	var want_p: bool = key == "people_panel" or key == "busy_all"
	if pp.is_open() != want_p:
		main.village.toggle_people()
	var b = main.town.get("banner")
	var want_b: bool = key == "desire_panel" or key == "busy_all"
	if b != null and b.is_open() != want_b:
		if want_b:
			b.open()
		else:
			b.close()
	var qp = main.village.quest_panel
	var want_c: bool = key == "quest_collapsed"
	if qp.collapsed != want_c:
		qp.collapsed = want_c
		qp.refresh()
	var ins = main.view.inspect
	if ins != null:
		if key == "busy_all":
			if ins.kind != "building" or int(ins.building) != house_id:
				ins.pick_building(house_id)
		elif ins.is_active():
			ins.clear()
	if main.armies.selected_id != 0:
		main.armies.clear_selection()
	if main.open_barracks != GridModel.NO_BUILDING or main.view.armed_building != GridModel.NO_BUILDING:
		main.close_barracks()
	if main.town.wolf != null and main.town.wolf.selected:
		main.town.wolf.select(false)
	if main.view._drag != 0:
		main.view.cancel_drag()


## A raw left click (no motion before it, so the real cursor is not moved).
func _click_at(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = p
	e.global_position = p
	root.push_input(e)
	var e2 := InputEventMouseButton.new()
	e2.button_index = MOUSE_BUTTON_LEFT
	e2.pressed = false
	e2.position = p
	e2.global_position = p
	root.push_input(e2)


## True when a click at screen `p` reaches grid_view: it sets hover_cell to the
## map tile under `p` at the current camera (zoom included).
func _click_reaches_map(p: Vector2) -> bool:
	var cam: Camera2D = main.camera
	var z: float = cam.zoom_factor()
	var world: Vector2 = p / z + Vector2(cam.cam)
	var cell := Vector2i(floori(world.x / 16.0), floori(world.y / 16.0))
	main.view.hover_cell = GridModel.NO_TILE
	_click_at(p)
	var ok: bool = main.model.in_bounds(cell) and main.view.hover_cell == cell
	main.view.hover_cell = GridModel.NO_TILE
	return ok


## Visible Labels with text, buttons, icons and painted surfaces inside `root`:
## the "content" rects of a panel (what an empty pixel is not).
func _content_rects(root: Node) -> Array:
	var out: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
			if not (c is Control):
				continue
			var cc: Control = c
			if not cc.is_visible_in_tree():
				continue
			var live := false
			if cc is BaseButton:
				live = true
			elif cc is Label and str((cc as Label).text) != "":
				live = true
			elif cc is TextureRect and (cc as TextureRect).texture != null:
				live = true
			elif _live_cat(cc) != 0:
				live = true
			if live:
				out.append(cc.get_global_rect())
	return out


## A point inside `panel` that is empty by the audit's definition (not on any
## Label with text, button, icon or painted surface; nor in `skip`, a rect that
## is content even though it is not drawn — the quest header row).
func _empty_point(panel: Control, skip: Rect2 = Rect2()) -> Vector2:
	var pr: Rect2 = panel.get_global_rect()
	var content := _content_rects(panel)
	if skip.size.x > 0.0:
		content.append(skip)
	var y := pr.end.y - 1.0
	while y > pr.position.y:
		var x := pr.position.x + 1.0
		while x < pr.end.x - 1.0:
			var p := Vector2(x + 0.5, y + 0.5)
			var hit := false
			for r in content:
				if (r as Rect2).has_point(p):
					hit = true
					break
			if not hit:
				return p
			x += 1.0
		y -= 1.0
	return pr.get_center()


func _fresh_main() -> void:
	await apply_desktop()
	main.hud_fade.test_mouse = Vector2(-1, -1)
	main.hud_fade.tick(0.5)
	main.hud_fade.set_process(false)
	main.camera.set_cam(Vector2i(256, 536))
	await frames(2)


# --- Rule 2: who catches clicks ---------------------------------------------------

func _potential_catcher(c: Control) -> bool:
	if c.mouse_filter == Control.MOUSE_FILTER_STOP:
		return true
	var qp = main.village.quest_panel
	if c is BaseButton:
		return true
	if c == main.hud.minimap or c == main.village.meter:
		return true
	if qp.header != null and c == qp.header.get_parent():
		return true
	return false


func _allowed_catcher(c: Control) -> bool:
	if c is BaseButton:
		return true
	if c == main.hud.minimap or c == main.village.meter:
		return true
	if c == main.research_panel or c == main.den_panel or c == main.village.people_panel:
		return true
	var qp = main.village.quest_panel
	if qp.header != null and c == qp.header.get_parent():
		return true
	return false


func _test_rule2_structure() -> void:
	await _fresh_main()
	var W: int = int(root.get_visible_rect().size.x)
	var mapb: int = int(main.map_bottom())
	var map_area := Rect2(0, 0, W, mapb)
	var bad: Array = []
	var checked := 0
	for layout_key in ["desktop", "iphone13"]:
		if layout_key == "desktop":
			await apply_desktop()
		else:
			await apply_phone(layout_key)
		for st in SWEEP_STATES:
			await _set_state(st)
			main.hud_fade.test_mouse = Vector2(-1, -1)
			main.hud_fade.tick(0.2)
			var ctrls: Array = []
			_walk(main, ctrls)
			# cursor on the HUD: its catchers catch (a hovered HUD shows full)
			var hud_rect: Rect2 = main.hud.get_global_rect()
			var hud_ctrls: Array = []
			_walk(main.hud, hud_ctrls)
			var cand: Array = []
			for c in ctrls:
				if c is Control and c.is_visible_in_tree() and _potential_catcher(c):
					var r: Rect2 = c.get_global_rect()
					if r.size.x > 0.0 and r.size.y > 0.0 and r.intersects(map_area):
						cand.append(c)
			for c in cand:
				checked += 1
				if not _allowed_catcher(c):
					var tag := "%s/%s %s [%s] %s" % [layout_key, st, c.get_path(), c.get_class(), str(c.get_global_rect())]
					if not bad.has(tag):
						bad.append(tag)
			# and the HUD's own catchers are buttons / the minimap
			for c in hud_ctrls:
				if c is Control and c.is_visible_in_tree():
					var r2: Rect2 = c.get_global_rect()
					if r2.intersects(map_area) and (c is BaseButton or c == main.hud.minimap):
						checked += 1
	check(bad.is_empty(), "rule 2: over the map only buttons, the minimap, the impress meter, the quest header and the 3 popup panels may catch clicks (%d checked; bad: %s)" % [checked, str(bad)])
	await reset_normal()
	main.hud_fade.test_mouse = Vector2(-1, -1)
	main.hud_fade.tick(0.2)


func _test_rule2_clicks() -> void:
	await apply_desktop()
	await reset_normal()
	main.hud_fade.set_process(false)
	main.camera.set_cam(Vector2i(256, 536))
	await frames(2)
	main.hud_fade.test_mouse = Vector2(-1, -1)
	main.hud_fade.tick(0.2)

	# --- quest box: the background passes, the header row toggles it ---
	var qp = main.village.quest_panel
	check(qp.mouse_filter == Control.MOUSE_FILTER_IGNORE, "quest box background is MOUSE_FILTER_IGNORE (%d)" % qp.mouse_filter)
	var qp_empty := _empty_point(qp, qp.header.get_parent().get_global_rect())
	var qp_empty_ok := _click_reaches_map(qp_empty)
	check(qp_empty_ok, "rule 2: a click on the quest box empty background reaches the map (%s)" % str(qp_empty))
	await frames(1)
	check(not qp.collapsed, "rule 2: that empty click did not fold the quest box")
	var hdr: Vector2 = qp.header.get_global_rect().get_center()
	main.view.hover_cell = GridModel.NO_TILE
	_click_at(hdr)
	await frames(1)
	check(qp.collapsed, "rule 2: a click on the quest header row folds the box")
	check(main.view.hover_cell == GridModel.NO_TILE, "rule 2: the header row eats its click (map does not get it)")
	qp.collapsed = false
	qp.refresh()
	_quiet_state("normal")

	# --- stock bar: only the impress meter catches ---
	var sb: Control = main.stock_label
	var sb_stops: Array = []
	var sb_ctrls: Array = []
	_walk(sb, sb_ctrls)
	for c in sb_ctrls:
		if c is Control and c.is_visible_in_tree() and c.mouse_filter == Control.MOUSE_FILTER_STOP:
			sb_stops.append(c)
	check(sb_stops.size() == 1 and sb_stops[0] == main.village.meter,
		"rule 2: the impress meter is the stock bar's only click target (%d STOP)" % sb_stops.size())
	var sb_p := Vector2(sb.get_global_rect().position.x + 40.0, 5.0)
	check(_click_reaches_map(sb_p), "rule 2: a click on the stock bar background reaches the map")
	_quiet_state("normal")

	# --- hint banner ---
	var tut = main.village.tutorial
	tut.current = _probe_hint()
	tut._show()
	await frames(2)
	check(tut.banner.visible, "(the hint banner is showing for the empty-click check)")
	var hb_center: Vector2 = tut.banner.get_global_rect().get_center()
	check(_click_reaches_map(hb_center), "rule 2: a click on the hint banner reaches the map")

	# --- inspect panel (A-select) ---
	main.view.inspect.pick_building(house_id)
	await frames(2)
	var ins: Control = main.view.inspect.panel
	var ins_p: Vector2 = ins.get_global_rect().get_center()
	check(_click_reaches_map(ins_p), "rule 2: a click on the inspect panel reaches the map")
	main.view.inspect.clear()
	_quiet_state("normal")

	# --- desire banner panel: its whole box passes clicks ---
	open_desire_panel()
	await frames(2)
	var b = main.town.banner
	check(b.panel.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"rule 2: the desire panel does not catch clicks (filter %d)" % b.panel.mouse_filter)
	var dp_p: Vector2 = b.panel.get_global_rect().get_center()
	var dp_reached := _click_reaches_map(dp_p)
	await frames(2)
	check(dp_reached, "rule 2: a click on the desire panel reaches the map")
	check(not b.is_open(), "rule 2: that click also closes the desire banner panel")
	_quiet_state("normal")

	# --- the 3 big popups: an empty click closes the popup and is eaten ---
	var popups := [["People", main.village.people_panel, "people_panel"],
		["Research", main.research_panel, "research_panel"], ["Den", main.den_panel, "den_panel"]]
	for entry in popups:
		var pn: String = entry[0]
		var panel: Control = entry[1]
		await _set_state(str(entry[2]))
		check(panel.is_open(), "(%s popup is open for the empty-click check)" % pn)
		var ep := _empty_point(panel)
		var before_b: int = main.model.get_all_buildings().size()
		main.view.hover_cell = GridModel.NO_TILE
		_click_at(ep)
		await frames(2)
		check(not panel.is_open(), "rule 2: a click on the %s empty background closes the popup (%s)" % [pn, str(ep)])
		check(main.view.hover_cell == GridModel.NO_TILE and main.model.get_all_buildings().size() == before_b,
			"rule 2: the %s empty click was eaten (no map action)" % pn)
		_quiet_state("normal")

	# --- HUD column: faded -> clicks pass; cursor over it -> it catches ---
	main.hud_fade.test_mouse = Vector2(-1, -1)
	main.hud_fade.tick(0.2)
	var mm_rect: Rect2 = main.hud.minimap.get_global_rect()
	var mm_p: Vector2 = mm_rect.get_center()
	var cam_before: Vector2i = main.camera.cam
	main.view.hover_cell = GridModel.NO_TILE
	_click_at(mm_p)
	await frames(1)
	main.camera.ease_tick(1.0)
	check(main.view.hover_cell != GridModel.NO_TILE, "rule 4: a faded HUD column lets the click through to the map")
	check(main.camera.cam == cam_before, "rule 4: that click did not jump the camera from the minimap")
	_quiet_state("normal")
	# cursor over it: full and catching the click again
	main.hud_fade.test_mouse = mm_p
	main.hud_fade.tick(0.3)
	check(absf(main.hud.modulate.a - 1.0) < 0.02, "rule 4: hovered HUD is full opaque (%.2f)" % main.hud.modulate.a)
	main.view.hover_cell = GridModel.NO_TILE
	_click_at(mm_p)
	await frames(1)
	var was_easing: bool = main.camera.easing()
	main.camera.ease_tick(1.0)
	var moved: bool = main.camera.cam != cam_before
	check(was_easing or moved, "rule 4: a hovered HUD catches the minimap click again (easing %s, cam %s)" % [str(was_easing), str(main.camera.cam)])
	main.camera.set_cam(cam_before)
	main.hud_fade.test_mouse = Vector2(-1, -1)
	main.hud_fade.tick(0.3)
	_quiet_state("normal")


# --- Rule 3: step aside -----------------------------------------------------------

func _test_rule3_step_aside() -> void:
	await reset_normal()
	await _fresh_main()
	main.hud_fade.test_mouse = Vector2(-1, -1)
	main.hud_fade.tick(0.5)
	var qp = main.village.quest_panel
	var qr: Rect2 = qp.get_global_rect()
	var FADED: float = main.hud_fade.FADED

	# 1. the cursor alone never hides a panel: near it = rest fade, over it = full
	main.hud_fade.test_mouse = Vector2(qr.end.x + 6.0, qr.position.y + 5.0)
	main.hud_fade.tick(0.5)
	check(absf(qp.modulate.a - FADED) < 0.02, "rule 3: cursor just beside a panel: it stays at the rest fade (%.2f)" % qp.modulate.a)
	main.hud_fade.test_mouse = qr.get_center()
	main.hud_fade.tick(0.5)
	check(absf(qp.modulate.a - 1.0) < 0.02, "rule 3: cursor over the panel: it shows full (%.2f)" % qp.modulate.a)
	main.hud_fade.test_mouse = Vector2(-1, -1)
	main.hud_fade.tick(0.5)

	# 2. a selected / inspected unit under the HUD column
	var tiles: Array = main.army.free_tiles_near(start, 5, [], null, 900, true)
	check(tiles.size() > 0, "(a free tile for the step-aside unit)")
	var u: Dictionary = main.army.spawn("melee", tiles[0])
	var upos: Vector2 = u.pos
	main.camera.set_cam(Vector2i(roundi(upos.x - 230.0), roundi(upos.y - 60.0)))
	await frames(2)
	main.hud_fade.test_mouse = Vector2(60, 180)
	main.hud_fade.tick(0.5)
	check(absf(main.hud.modulate.a - FADED) < 0.03, "rule 3: HUD at rest is 50%% (%.2f)" % main.hud.modulate.a)
	u.selected = true
	main.hud_fade.tick(0.5)
	check(absf(main.hud.modulate.a - 0.35) < 0.02, "rule 3: selected unit under the HUD: it fades to 35%% (%.2f)" % main.hud.modulate.a)
	var mm_p: Vector2 = main.hud.minimap.get_global_rect().get_center()
	var cam_b: Vector2i = main.camera.cam
	check(_click_reaches_map(mm_p), "rule 3: the stepped-aside HUD lets the click through to the map")
	main.camera.ease_tick(1.0)
	check(main.camera.cam == cam_b, "rule 3: the click through the HUD did not jump the camera")
	u.selected = false
	main.hud_fade.tick(0.15)
	check(main.hud.modulate.a >= FADED - 0.001, "rule 3: back to rest within 0.15 s (%.2f)" % main.hud.modulate.a)
	main.army.kill(u)
	_quiet_state("normal")

	# 2b. an inspected unit (inspect.pick_unit) also steps it aside
	var tiles2: Array = main.army.free_tiles_near(start, 5, [], null, 900, true)
	var u2: Dictionary = main.army.spawn("melee", tiles2[0])
	var upos2: Vector2 = u2.pos
	main.camera.set_cam(Vector2i(roundi(upos2.x - 236.0), roundi(upos2.y - 26.0)))
	await frames(2)
	main.hud_fade.test_mouse = Vector2(60, 180)
	main.hud_fade.tick(0.5)
	check(absf(main.hud.modulate.a - FADED) < 0.03, "(HUD at rest before the inspected unit)")
	main.view.inspect.pick_unit(upos2)
	main.hud_fade.tick(0.5)
	check(absf(main.hud.modulate.a - 0.35) < 0.02, "rule 3: inspected unit under the HUD: 35%% (%.2f)" % main.hud.modulate.a)
	main.view.inspect.clear()
	main.hud_fade.tick(0.15)
	check(main.hud.modulate.a >= FADED - 0.001, "rule 3: inspected unit gone: back within 0.15 s (%.2f)" % main.hud.modulate.a)
	main.army.kill(u2)
	_quiet_state("normal")

	# 3. the armed building tool's hover cell within 12 px of the quest box
	main.camera.set_cam(Vector2i(256, 536))
	main.hud_fade.test_mouse = Vector2.INF
	main.hud_fade._real_mouse = Vector2(-1, -1)
	main.toolbar.select_id("house")
	await frames(1)
	var qr2: Rect2 = qp.get_global_rect()
	# the map tile just below the quest box (its cell overlaps the panel's edge)
	var probe := Vector2(24, qr2.end.y + 4.0)
	motion(probe)
	await frames(1)
	check(main.view.hover_cell != GridModel.NO_TILE, "(armed tool: hover cell set at %s, %s)" % [str(probe), str(main.view.hover_cell)])
	main.hud_fade.tick(0.5)
	check(absf(qp.modulate.a - 0.35) < 0.02, "rule 3: armed tool's hover cell at the quest box: it steps aside to 35%% (%.2f)" % qp.modulate.a)
	motion(Vector2(240, 120))
	main.hud_fade.tick(0.15)
	check(absf(qp.modulate.a - FADED) < 0.03, "rule 3: tool hover cell away: back to rest in 0.15 s (%.2f)" % qp.modulate.a)
	main.toolbar.deselect()
	main.view.clear_hover()
	motion(Vector2(-1, -1))
	main.hud_fade.tick(0.5)

	# 4. an active drag (pan of the map, then a tool drag) steps panels aside
	main.hud_fade.test_mouse = Vector2(-1, -1)
	main.hud_fade.tick(0.5)
	var drag_p := Vector2(230, main.hud.get_global_rect().end.y + 8.0)
	var mid := InputEventMouseButton.new()
	mid.button_index = MOUSE_BUTTON_MIDDLE
	mid.pressed = true
	mid.position = drag_p
	mid.global_position = drag_p
	root.push_input(mid)
	main.hud_fade.tick(0.5)
	check(absf(main.hud.modulate.a - 0.35) < 0.02, "rule 3: middle-mouse pan near the HUD: it steps aside (%.2f)" % main.hud.modulate.a)
	mid = InputEventMouseButton.new()
	mid.button_index = MOUSE_BUTTON_MIDDLE
	mid.pressed = false
	mid.position = drag_p
	mid.global_position = drag_p
	root.push_input(mid)
	main.hud_fade.tick(0.15)
	check(main.hud.modulate.a >= FADED - 0.001, "rule 3: pan released: back within 0.15 s (%.2f)" % main.hud.modulate.a)
	main.camera.set_cam(Vector2i(256, 536))
	# tool drag (Demolish over an empty grass tile: removes nothing)
	var safe := Vector2i(-1, -1)
	for sy in range(40, 60):
		for sx in range(14, 36):
			var cc := Vector2i(sx, sy)
			if main.model.is_free(cc) and str(main.model.terrain_at(cc)) == "":
				safe = cc
				break
		if safe.x >= 0:
			break
	check(safe.x >= 0, "(an empty grass tile for the tool-drag check: %s)" % str(safe))
	var tool_p := Vector2(230, main.hud.get_global_rect().end.y + 8.0)
	main.camera.set_cam(Vector2i(int(safe.x * 16 + 8 - tool_p.x), int(safe.y * 16 + 8 - tool_p.y)))
	await frames(1)
	main.view.set_demolish(true)
	main.view.hover_cell = GridModel.NO_TILE
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = tool_p
	e.global_position = tool_p
	root.push_input(e)
	main.hud_fade.tick(0.5)
	check(main.view._drag != 0, "(tool drag is active: %d)" % main.view._drag)
	check(absf(main.hud.modulate.a - 0.35) < 0.02, "rule 3: tool drag near the HUD: it steps aside (%.2f)" % main.hud.modulate.a)
	var e2 := InputEventMouseButton.new()
	e2.button_index = MOUSE_BUTTON_LEFT
	e2.pressed = false
	e2.position = tool_p
	e2.global_position = tool_p
	root.push_input(e2)
	main.view.set_demolish(false)
	main.view.cancel_drag()
	main.camera.set_cam(Vector2i(256, 536))
	_quiet_state("normal")
	main.hud_fade.test_mouse = Vector2(-1, -1)
	main.hud_fade.tick(0.5)

	# 5. reduce motion: no animation, the same states at once
	Look.reduce_motion = true
	main.hud_fade.test_mouse = Vector2(60, 180)
	main.hud_fade.tick(5.0)
	var tiles3: Array = main.army.free_tiles_near(start, 5, [], null, 900, true)
	var u3: Dictionary = main.army.spawn("melee", tiles3[0])
	var upos3: Vector2 = u3.pos
	main.camera.set_cam(Vector2i(roundi(upos3.x - 230.0), roundi(upos3.y - 60.0)))
	await frames(1)
	main.hud_fade.tick(0.0)
	check(absf(main.hud.modulate.a - FADED) < 0.001, "rule 3 reduce motion: rest opacity at once (%.2f)" % main.hud.modulate.a)
	u3.selected = true
	main.hud_fade.tick(0.0)
	check(absf(main.hud.modulate.a - 0.35) < 0.001, "rule 3 reduce motion: aside opacity at once, no easing (%.2f)" % main.hud.modulate.a)
	u3.selected = false
	main.hud_fade.tick(0.0)
	check(absf(main.hud.modulate.a - FADED) < 0.001, "rule 3 reduce motion: back at once (%.2f)" % main.hud.modulate.a)
	main.army.kill(u3)
	Look.reset()
	_quiet_state("normal")
	main.camera.set_cam(Vector2i(256, 536))


# --- Rule 4: slimmer, hint banner, menu sound -------------------------------------

func _test_rule4_slimmer() -> void:
	await reset_normal()
	await _fresh_main()

	# --- quest box: sized to its widest row, two rows, reward on the header ---
	var qp = main.village.quest_panel
	var qidx: int = main.village.quests.index
	main.village.quests.index = 0
	qp.refresh()
	await frames(1)
	check(qp.title.text == SAVE_TITLE, "(quest 1 is '%s')" % SAVE_TITLE)
	check(qp.reward.text == "+10W", "(quest 1 reward +10W)")
	check(qp.size.x < 120.0, "rule 4: the quest box sizes to its widest row (%.0f px, was 140)" % qp.size.x)
	check(qp.size.x <= 140.5 and qp.size.x <= qp.get_combined_minimum_size().x + 0.5,
		"rule 4: quest box width is its content's minimum (%.0f vs %.0f)" % [qp.size.x, qp.get_combined_minimum_size().x])
	check(qp.size.y <= 33.0, "rule 4: quest box is two 12 px rows, no empty third row (%.0f px, was 40)" % qp.size.y)
	var rw_rect: Rect2 = qp.reward.get_global_rect()
	var hd_rect: Rect2 = qp.header.get_global_rect()
	check(qp.reward.visible and absf(rw_rect.position.y - hd_rect.position.y) <= 1.0 and rw_rect.position.x >= hd_rect.end.x,
		"rule 4: the reward sits on the header row (reward %s, header %s)" % [str(rw_rect), str(hd_rect)])
	var head_rect: Rect2 = qp.header.get_parent().get_global_rect()
	check(head_rect.has_point(qp.header.get_global_rect().get_center()) and absf(head_rect.position.y - hd_rect.position.y) <= 1.0,
		"rule 4: the header row is the catching header (head %s)" % str(head_rect))
	check(head_rect.size.y <= 13.0, "rule 4: only the header row (12 px) catches, not the title row (%.0f)" % head_rect.size.y)
	main.village.quests.index = qidx
	qp.refresh()
	await frames(1)
	check(qp.size.x <= 140.5, "rule 4: the quest box never grows past WIDTH (%.0f)" % qp.size.x)
	# collapsed still folds and fits
	qp.toggle()
	qp.refresh()
	await frames(1)
	check(qp.collapsed and qp.size.x <= 70.0 and qp.size.y <= 18.0, "rule 4: collapsed quest box stays tiny (%.0fx%.0f)" % [qp.size.x, qp.size.y])
	qp.toggle()
	qp.refresh()
	_quiet_state("normal")

	# --- People: no Idle row, rate on the hovered row, ~1/4 less height ---
	await _set_state("people_panel")
	var pp = main.village.people_panel
	var pr: Rect2 = pp.get_global_rect()
	check(pr.size.y <= 150.0, "rule 4: People panel at most 150 px tall (%.0f, was 189)" % pr.size.y)
	check(pr.size.y <= 189.0 - 40.0, "rule 4: People panel at least 40 px shorter than 189 (%.0f)" % pr.size.y)
	check(not pp.rows.has("idle"), "rule 4: People merges the Idle row into the status line (no idle row)")
	check(pp.status.text.begins_with("Pop ") and pp.status.text.find("Idle") > 0, "rule 4: status line has the Idle count ('%s')" % pp.status.text)
	var all_hidden := true
	for g in pp.rows:
		if pp.rows[g].makes.is_visible_in_tree():
			all_hidden = false
	check(all_hidden, "rule 4: job rates are hidden at rest")
	var farmer: Dictionary = pp.rows["farmer"]
	motion(farmer.row.get_global_rect().get_center())
	await frames(3)
	check(farmer.makes.is_visible_in_tree(), "rule 4: the hovered job row shows its rate ('%s')" % farmer.makes.text)
	check(farmer.makes.text.find("F/s") >= 0 or farmer.makes.text.begins_with("no slots"), "(the farmer rate text is there: '%s')" % farmer.makes.text)
	motion(Vector2(250, 150))
	await frames(3)
	check(not farmer.makes.is_visible_in_tree(), "rule 4: the rate hides again when the pointer leaves the row")
	# the + button still works
	var j: Jobs = main.economy.jobs
	var before_c: int = j.count("farmer")
	click_control(farmer.plus)
	await frames(2)
	check(j.count("farmer") == before_c + 1, "rule 4: People + still assigns a farmer (%d -> %d)" % [before_c, j.count("farmer")])
	j.set_count("farmer", 0)
	pp.refresh()
	_quiet_state("normal")

	# --- Research: one line per tech, one status/hover line, ~55-90 px less ---
	await _set_state("research_panel")
	var rp = main.research_panel
	var rr: Rect2 = rp.get_global_rect()
	check(rr.size.y <= 140.0, "rule 4: Research panel at most 140 px tall (%.0f, was 188)" % rr.size.y)
	check(rr.size.x <= 236.5, "rule 4: Research panel keeps its 236 px width (%.0f)" % rr.size.x)
	var one_line := true
	for id in rp.rows:
		var row: Dictionary = rp.rows[id]
		if not row.row.visible:
			continue
		# name and cost on the same line
		if absf(row.name.get_global_rect().position.y - row.cost.get_global_rect().position.y) > 1.0:
			one_line = false
	check(one_line, "rule 4: Research shows one line per tech (name and cost side by side)")
	check(rp.status.is_visible_in_tree() and not rp.info.is_visible_in_tree(),
		"rule 4: Research shows one status line at rest")
	motion(rp.rows["masonry"].row.get_global_rect().get_center())
	await frames(3)
	check(rp.info.is_visible_in_tree() and not rp.status.is_visible_in_tree(),
		"rule 4: Research's hover line replaces the status line while hovering a tech")
	check(rp.info.text == str(main.research.tech("masonry").info), "rule 4: the hover line shows the tech info ('%s')" % rp.info.text)
	motion(Vector2(250, 150))
	await frames(3)
	check(rp.status.is_visible_in_tree() and not rp.info.is_visible_in_tree(), "rule 4: the status line returns when the hover ends")
	# tab 2 is shorter still
	main.research_panel.show_tier(2)
	await frames(2)
	check(rp.get_global_rect().size.y <= rr.size.y, "rule 4: tier 2 panel no taller than tier 1 (%.0f)" % rp.get_global_rect().size.y)
	main.research_panel.show_tier(1)
	_quiet_state("normal")

	# --- Den: job buttons 40 px wide ---
	await _set_state("den_panel")
	var dp = main.den_panel
	var widest := 0.0
	for jn in ["free", "gather", "build", "hunt"]:
		var jb: Button = dp.job_button(jn)
		widest = maxf(widest, jb.get_global_rect().size.x)
		check(jb != null and jb.get_global_rect().size.x <= 40.5, "rule 4: Den %s button 40 px wide (%.0f)" % [jn, jb.get_global_rect().size.x])
	check(widest <= 40.5, "rule 4: Den job buttons 40 px wide (was 47): %.0f" % widest)
	check(dp.get_global_rect().size.x <= 208.5, "rule 4: Den panel keeps its 208 px width (%.0f)" % dp.get_global_rect().size.x)
	_quiet_state("normal")

	# --- desire panel: sized to its text, never drawn over the popups ---
	var b = main.town.banner
	var ds: Desires = main.town.desires
	for d in ds.defs:
		ds.met[str(d.id)] = true
	b.refresh()
	open_desire_panel()
	await frames(2)
	var dpr: Rect2 = b.panel.get_global_rect()
	check(dpr.size.x <= 130.0 and dpr.size.x >= 80.0, "rule 4: the content desire panel is sized to its text (~110 px, was 224): %.0f" % dpr.size.x)
	check(dpr.size.y <= 40.0, "rule 4: the content desire panel stays two short rows (%.0f)" % dpr.size.y)
	b.close()
	for d in ds.defs:
		ds.met[str(d.id)] = false
	b.refresh()
	# never over People / Research / Den: the desire panel draws below them
	main.village.toggle_people()
	b.open()
	await frames(2)
	check(not _draws_above(b.panel, main.village.people_panel), "rule 4: the desire panel never draws over the People panel")
	main.village.people_panel.close()
	main.research_panel.open()
	b.open()
	await frames(2)
	check(not _draws_above(b.panel, main.research_panel), "rule 4: the desire panel never draws over the Research panel")
	main.research_panel.close()
	main.den_panel.open(main.town.wolf, den_id)
	b.open()
	await frames(2)
	check(not _draws_above(b.panel, main.den_panel), "rule 4: the desire panel never draws over the Den panel")
	main.den_panel.close()
	b.close()
	_quiet_state("normal")

	# --- stock bar: 14 px tall, numbers 18 px min, meter its only catch ---
	check(absf(main.stock_label.get_global_rect().size.y - 14.0) < 0.5, "rule 4: stock bar stays 14 px tall (%.0f)" % main.stock_label.get_global_rect().size.y)
	check(int(main.stock_label.amount_label("wood").custom_minimum_size.x) == 18, "rule 4: stock number min width 18 px (was 22): %d" % int(main.stock_label.amount_label("wood").custom_minimum_size.x))

	# --- minimap: 44 x 36 box with a 1 px border ---
	var mm: Control = main.hud.minimap
	check(mm.BOX == Vector2i(44, 36) and mm.BORDER == 1, "rule 4: minimap box 44 x 36 with a 1 px border (was 48 x 40, 2 px): %s / %d" % [str(mm.BOX), mm.BORDER])
	check(mm.get_global_rect().size == Vector2(46, 38), "rule 4: minimap rect is 46 x 38 incl. border (%s)" % str(mm.get_global_rect().size))
	check(mm.custom_minimum_size == Vector2(46, 38), "rule 4: minimap custom minimum is 46 x 38 (%s)" % str(mm.custom_minimum_size))


## True when `top` is drawn over `bottom` (later in draw order): higher canvas
## layer, then higher z, then later in the tree.
func _draws_above(top: Control, bottom: Control) -> bool:
	var lt := _canvas_layer_of(top)
	var lb := _canvas_layer_of(bottom)
	if lt != lb:
		return lt > lb
	var zt := _z_eff(top)
	var zb := _z_eff(bottom)
	if zt != zb:
		return zt > zb
	var ot := _tree_order(top)
	var ob := _tree_order(bottom)
	return ot > ob


func _tree_order(c: Node) -> int:
	var path: Array = []
	var p: Node = c
	while p != null:
		path.append(p.get_index())
		p = p.get_parent()
	path.reverse()
	var h := 0
	for i in path:
		h = h * 97 + int(i)
	return h


func _test_rule4_misc() -> void:
	await reset_normal()
	await _fresh_main()
	var tut = main.village.tutorial
	check(_probe_hint().size() > 0, "(a real hint is in data/hints.json)")
	# --- the hint banner hides while a popup is open ---
	tut.current = _probe_hint()
	tut._show()
	await frames(1)
	check(tut.banner.visible, "(the hint banner shows in normal play)")
	var pops := [
		["People", func(): main.village.people_panel.open(), func(): main.village.people_panel.close()],
		["Research", func(): main.research_panel.open(), func(): main.research_panel.close()],
		["Den", func(): main.den_panel.open(main.town.wolf, den_id), func(): main.den_panel.close()],
		["Desire", func(): open_desire_panel(), func(): main.town.banner.close()],
	]
	for pair in pops:
		check(tut.banner.visible, "(%s closed: the hint banner is back)" % pair[0])
		(pair[1] as Callable).call()
		tut._show()
		await frames(1)
		check(not tut.banner.visible, "rule 4: the hint banner hides while the %s panel is open" % pair[0])
		(pair[2] as Callable).call()
		tut._show()
		await frames(1)
	check(tut.banner.visible, "rule 4: the hint banner returns once every popup is closed")
	_quiet_state("normal")

	# --- Esc menu plays only menu_throw (old menu_open connection dropped) ---
	var sfx = main.sfx
	TransitionScript.forced = 1   # (the throw sound is part of the transition layer)
	var n: int = sfx.requests.size()
	main.open_menu()
	await frames(3)
	var heard: Array = sfx.requests.slice(n)
	check(not heard.has("menu_open"), "rule 4: opening the menu no longer plays menu_open (%s)" % str(heard))
	check(heard.has("menu_throw"), "rule 4: opening the menu plays menu_throw (%s)" % str(heard))
	main.menu.close()
	await frames(2)
	TransitionScript.forced = 0
	_quiet_state("normal")


# --- Rule 1: every tile, every map, layout, state and zoom ------------------------

## Every rect that can catch a click over the map: STOP controls plus the HUD's
## buttons/minimap and the impress meter (which catch while hovered / full).
func _catcher_rects() -> Array:
	var out: Array = []
	var ctrls: Array = []
	_walk(main, ctrls)
	var qp = main.village.quest_panel
	for c in ctrls:
		if not (c is Control) or not c.is_visible_in_tree():
			continue
		var cc: Control = c
		var potential: bool = cc.mouse_filter == Control.MOUSE_FILTER_STOP
		if not potential and (cc is BaseButton or cc == main.hud.minimap or cc == main.village.meter):
			potential = true
		if not potential and qp != null and qp.header != null and cc == qp.header.get_parent():
			potential = true
		if not potential:
			continue
		var r: Rect2 = cc.get_global_rect()
		if r.size.x > 0.0 and r.size.y > 0.0:
			out.append(r)
	return out


## A whole-pixel camera inside the real clamp (min_cam..max_cam) whose screen
## point for world tile centre (wx, wy) at zoom z is inside the map area and
## clear of every rect in `rects`. Same clamp arithmetic as ui_audit.gd _reach.
func _find_point(wx: float, wy: float, z: float, rects: Array, W: int, mapb: int,
		lo: Vector2i, hi: Vector2i, tried: Array = []) -> Variant:
	# Fast path: the preferred screen point (middle, just above the bottom edge),
	# clamped to the real camera clamp. Every interior tile lands here first.
	var cxf0: float = wx - (W * 0.5) / z
	var cyf0: float = wy - (float(mapb) - 0.5) / z
	var cxi: int = roundi(cxf0)
	var cyi: int = roundi(cyf0)
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			var cxf: int = clampi(cxi + dx, lo.x, hi.x)
			var cyf: int = clampi(cyi + dy, lo.y, hi.y)
			var sxf: float = (wx - float(cxf)) * z
			var syf: float = (wy - float(cyf)) * z
			if sxf < 0.0 or sxf >= float(W) or syf < 0.0 or syf >= float(mapb):
				continue
			var skip0 := false
			for q in tried:
				var qq0: Vector2 = q
				if absf(qq0.x - sxf) < 1.0 and absf(qq0.y - syf) < 1.0:
					skip0 = true
					break
			if skip0:
				continue
			var hit0 := false
			for r in rects:
				var rr0: Rect2 = r
				if sxf >= rr0.position.x and sxf < rr0.end.x and syf >= rr0.position.y and syf < rr0.end.y:
					hit0 = true
					break
			if not hit0:
				return Vector2(cxf, cyf)
	# Slow path: any screen point clear of every rect, on the camera clamp.
	var eps := 0.01
	var x_t: Array = [W * 0.5, W - eps, eps]
	for r in rects:
		var rr: Rect2 = r
		x_t.append(rr.position.x - eps)
		x_t.append(rr.end.x + eps)
	var y_t: Array = [float(mapb) - eps, eps]
	for r in rects:
		var rr: Rect2 = r
		y_t.append(rr.position.y - eps)
		y_t.append(rr.end.y + eps)
	for sx_t in x_t:
		var cxf: float = wx - float(sx_t) / z
		for bx in [floori(cxf), ceili(cxf)]:
			for dx in [-1, 0, 1]:
				var cx: int = clampi(int(bx) + dx, lo.x, hi.x)
				var sx: float = (wx - float(cx)) * z
				if sx < 0.0 or sx >= float(W):
					continue
				for sy_t in y_t:
					var cyf: float = wy - float(sy_t) / z
					for by in [floori(cyf), ceili(cyf)]:
						for dy in [-1, 0, 1]:
							var cy: int = clampi(int(by) + dy, lo.y, hi.y)
							var sy: float = (wy - float(cy)) * z
							if sy < 0.0 or sy >= float(mapb):
								continue
							var skip := false
							for q in tried:
								var qq: Vector2 = q
								if absf(qq.x - sx) < 1.0 and absf(qq.y - sy) < 1.0:
									skip = true
									break
							if skip:
								continue
							var hit := false
							for r in rects:
								var rr2: Rect2 = r
								if sx >= rr2.position.x and sx < rr2.end.x and sy >= rr2.position.y and sy < rr2.end.y:
									hit = true
									break
							if not hit:
								return Vector2(cx, cy)
	return null


## The tiles whose click changes UI state that matters to the sweep: the
## Research building and the Wolf Den (panels open / close), a Barracks or
## Archery Range (the roof flag arms), and the tiles the desire banner sprite
## covers (its click opens / closes the banner panel). Everything else (grass,
## ordinary buildings, units, flags) only sets a hover, a message or an
## inspection, which never moves a catching rect.
func _volatile_cells() -> Dictionary:
	var d := {}
	var den_type := "wolf_den"
	if main.town != null and main.town.get("wolf") != null:
		den_type = str(main.town.wolf.cfg.get("den", "wolf_den"))
	for id in main.model.get_all_buildings():
		var info: Dictionary = main.model.get_building(id)
		var tp := str(info.get("type", ""))
		if tp == "research" or tp == den_type or main.barracks.is_barracks(id):
			for c in main.model.footprint(info.origin, info.size):
				d[c] = true
	var b = main.town.get("banner")
	if b != null and b.is_visible_in_tree():
		var hr: Rect2 = b.hit_rect()
		for cy in range(floori(hr.position.y / 16.0), ceili(hr.end.y / 16.0)):
			for cx in range(floori(hr.position.x / 16.0), ceili(hr.end.x / 16.0)):
				d[Vector2i(cx, cy)] = true
	return d


func _sweep(layout_key: String, zoom: float, state_key: String) -> void:
	await _set_state(state_key)
	main.hud_fade.test_mouse = Vector2(-1, -1)
	main.hud_fade.tick(0.2)
	main.camera.set_zoom_index(main.camera.index_of(zoom))
	var z: float = main.camera.zoom_factor()
	var rects := _catcher_rects()
	var volatile := _volatile_cells()
	var W: int = int(root.get_visible_rect().size.x)
	var mapb: int = int(main.map_bottom())
	var lo: Vector2i = main.camera.min_cam()
	var hi: Vector2i = main.camera.max_cam()
	var mw: int = main.model.width
	var mh: int = main.model.height
	var o: Vector2i = main.model.origin
	var bad := 0
	var clicked := 0
	var t0 := Time.get_ticks_msec()
	for ty in range(o.y, o.y + mh):
		for tx in range(o.x, o.x + mw):
			# the tile centre first, then its four corner pixels: a clickable map
			# object standing on the tile (the desire banner sprite) takes the
			# centre, the tile itself is still reached at its edge pixel
			var pts: Array = [Vector2(tx * 16 + 8.0, ty * 16 + 8.0),
				Vector2(tx * 16 + 0.5, ty * 16 + 0.5), Vector2(tx * 16 + 15.5, ty * 16 + 0.5),
				Vector2(tx * 16 + 0.5, ty * 16 + 15.5), Vector2(tx * 16 + 15.5, ty * 16 + 15.5)]
			var ok := false
			var is_volatile: bool = volatile.has(Vector2i(tx, ty))
			for tp in pts:
				if ok:
					break
				var wp: Vector2 = tp
				var tried: Array = []
				for attempt in 8:
					var got: Variant = _find_point(wp.x, wp.y, z, rects, W, mapb, lo, hi, tried)
					if got == null:
						break
					var cpt: Vector2 = got
					var cx: int = roundi(cpt.x)
					var cy: int = roundi(cpt.y)
					main.camera.set_cam(Vector2i(cx, cy))
					var p := Vector2((wp.x - float(cx)) * z, (wp.y - float(cy)) * z)
					tried.append(p)
					main.view.hover_cell = GridModel.NO_TILE
					_click_at(p)
					clicked += 1
					if main.view.hover_cell == Vector2i(tx, ty):
						ok = true
					if is_volatile:
						_quiet_state(state_key)
					if ok:
						break
			if not ok:
				if is_volatile:
					_quiet_state(state_key)
				bad += 1
				if bad <= 6:
					print("  MISS %s %s zoom %.1f tile (%d,%d)" % [layout_key, state_key, z, tx, ty])
	check(bad == 0, "rule 1: %s %s zoom %.1f: all %d tiles clicked through to grid_view (%d clicks, %d bad) [%d ms]" % [
		layout_key, state_key, z, mw * mh, clicked, bad, Time.get_ticks_msec() - t0])
	main.camera.set_zoom_index(main.camera.index_of(1.0))


func _sweep_map(map_id: String) -> void:
	print("  sweeping map ", map_id)
	await apply_desktop()
	for st in SWEEP_STATES:
		await _sweep("desktop", 1.0, st)
	# zoom 0.5 and 2 (the camera allows both: steps in data/camera.json)
	for zm in [0.5, 2.0]:
		if main.camera.index_of(zm) >= 0 and is_equal_approx(main.camera.steps[main.camera.index_of(zm)], zm):
			for st in SWEEP_STATES:
				await _sweep("desktop", zm, st)
		else:
			print("  zoom %.1f not in the camera steps: skipped for desktop" % zm)
	for key in PHONE_KEYS:
		await apply_phone(key)
		for st in SWEEP_STATES:
			await _sweep(key, 1.0, st)
	await apply_desktop()
	await reset_normal()
