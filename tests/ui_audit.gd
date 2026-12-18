extends "res://tests/test_base.gd"
## Dusk B-uiaudit: a MEASURING script, not a suite. It asserts nothing: it
## opens every panel that can be on screen during play in each layout (desktop
## 256 x 256 and the four portrait phones of tests/test_phone_deck.gd), maps
## every Control whose mouse_filter is STOP, checks which map tiles can still
## be clicked (camera scroll within its real clamp), computes what part of each
## panel is empty (no button / text / icon under the pixel) and writes
## screenshots with the click-catching regions outlined (red = catches clicks
## over empty space, gold = only over a button / text / icon) plus a JSON of
## every number.
##
##   godot --path . --rendering-driver opengl3 -s res://tests/ui_audit.gd
##   godot --headless --path . -s res://tests/ui_audit.gd -- --no-shots
##
## Writes into C:/Users/jamie/prompts/ck-dusk/shots/uiaudit/ (outside the repo):
##   ui_audit.json, <layout>_<state>.png (clean) and <layout>_<state>_outlined.png.

const Village := preload("res://scripts/village.gd")
const WeatherScript := preload("res://scripts/weather.gd")
const DayNightScript := preload("res://scripts/day_night.gd")
const TreesScript := preload("res://scripts/trees.gd")
const WolfScript := preload("res://scripts/wolf.gd")
const SaveIconScript := preload("res://scripts/save_icon.gd")
const TransitionScript := preload("res://scripts/transition.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")

const OUT := "C:/Users/jamie/prompts/ck-dusk/shots/uiaudit/"
const CFG := "user://test_ui_audit.cfg"
const NORMAL_MSG := "Farm built! Build inside the ring."
const PHONE_KEYS := ["iphone13", "promax", "iphonese", "pixel7"]
const PHONES := {
	"iphone13": {"name": "iPhone 13", "win": Vector2i(1170, 1992), "dpr": 3.0},
	"promax": {"name": "iPhone 13 Pro Max", "win": Vector2i(1290, 2220), "dpr": 3.0},
	"iphonese": {"name": "iPhone SE", "win": Vector2i(750, 1100), "dpr": 2.0},
	"pixel7": {"name": "Pixel 7", "win": Vector2i(1081, 2205), "dpr": 2.625},
}
const MAP_IDS := ["meadow", "glacier_teeth"]

var main: Node
var results := {"layouts": {}, "states": []}
var shots_on := true
var start := Vector2i(24, 40)
var keep_tile := Vector2i(23, 39)
var house_id := 0
var barracks_id := 0
var den_id := 0
var flag_id := 0
var hint := {}
var build_msgs := []

## The masks of the last collect(): used by the screenshot outline.
var cur_W := 256
var cur_H := 256
var cur_mapb := 208
var cur_owner := PackedInt32Array()
var cur_stops: Array = []
var cur_live := PackedByteArray()


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--no-shots":
			shots_on = false
	DirAccess.make_dir_recursive_absolute(OUT)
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
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	await setup_town()
	main.hud_fade.test_mouse = Vector2(-1, -1)

	await apply_desktop()
	await run_desktop()
	# Self-check of the reachability arithmetic (asserts nothing; printed only):
	# a fully blocked map area must make all 3,072 tiles unreachable, an empty one none.
	var fake_blocked := PackedInt32Array()
	fake_blocked.resize(256 * 208)
	fake_blocked.fill(0)
	var fake_free := PackedInt32Array()
	fake_free.resize(256 * 208)
	fake_free.fill(-1)
	var sc1: Dictionary = _reach(256, 208, fake_blocked, [])
	var sc2: Dictionary = _reach(256, 208, fake_free, [])
	print("reach self-check (desktop clamp): full-block %d (expect 3072), empty %d (expect 0)" % [
		int(sc1.total_unreachable), int(sc2.total_unreachable)])
	await apply_landscape()
	await run_landscape()
	for key in PHONE_KEYS:
		await apply_phone(key)
		await run_phone(key)

	var f := FileAccess.open(OUT + "ui_audit.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(results, "  "))
		f.close()
	print("ui_audit: wrote %sui_audit.json (%d states, %d layouts)" % [OUT, results.states.size(), results.layouts.size()])
	main.free()
	Village.forced = -1
	WeatherScript.reset()
	DayNightScript.forced = -1
	TreesScript.forced = -1
	WolfScript.forced = -1
	SaveIconScript.forced = -1
	TransitionScript.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG))
	quit(0)


# --- The town on screen -------------------------------------------------------------

func _place(type_id: String, at: Vector2i) -> int:
	var why: String = main.economy.try_place(main.catalog.get_type(type_id), at)
	if why != "":
		build_msgs.append("%s at %s: %s" % [type_id, str(at), why])
		return 0
	return int(main.model.building_at(at))


func _place_any(type_id: String, offsets: Array) -> int:
	var got := 0
	for off in offsets:
		got = _place(type_id, keep_tile + off)
		if got != 0:
			return got
	return 0


func setup_town() -> void:
	main.set_process(false)
	main.caves.set_process(false)
	main.raids.set_process(false)
	if main.research != null:
		main.research.set_process(false)
	if main.dungeons != null:
		main.dungeons.set_process(false)
	main.army.animate = false
	main.camera.set_zoom_index(main.camera.index_of(1.0))
	main.economy.base_storage = -1.0
	if main.territory != null:
		main.territory.bonus = 60.0
	for r in main.economy.resources.ids:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 5000.0
	var st: Array = main.map_data.get("start_camera_tile", [24, 40])
	start = Vector2i(int(st[0]), int(st[1]))
	keep_tile = start - Vector2i(1, 1)
	_place("keep", keep_tile)
	house_id = _place("house", keep_tile + Vector2i(-3, -1))
	_place("house", keep_tile + Vector2i(-3, 2))
	_place("farm", keep_tile + Vector2i(3, -3))
	_place("storehouse", keep_tile + Vector2i(3, 3))
	_place_any("road", [Vector2i(-1, 3), Vector2i(1, 4), Vector2i(-2, -3)])
	_place("woodcutter", keep_tile + Vector2i(-4, 1))
	_place("quarry", keep_tile + Vector2i(-1, 4))
	_place_any("market", [Vector2i(1, 4), Vector2i(-4, 4), Vector2i(3, 1)])
	barracks_id = _place("barracks", keep_tile + Vector2i(4, -1))
	_place("research", keep_tile + Vector2i(-4, 4))
	# One army flag, as in a real game once a Barracks stands.
	var tiles: Array = main.army.free_tiles_near(start, 10, [], null, 900, true)
	if tiles.size() >= 2:
		var u: Dictionary = main.army.spawn("melee", tiles[0])
		var f: Dictionary = main.armies.create("melee", tiles[1], 1)
		if not f.is_empty():
			flag_id = int(f.id)
		elif not u.is_empty():
			main.army.kill(u)
	main.armies.clear_selection()
	# The Wolf Den (needed for the Den panel) by hand: WolfScript is off in a -s script.
	var w = main.town.wolf
	if w != null:
		var spot: Vector2i = w.dig_spot()
		if spot == w.NONE:
			spot = start + Vector2i(4, 2)
		if w.dig_den(spot):
			den_id = w.den_id()
		else:
			build_msgs.append("den: could not dig at %s" % str(spot))
	# The tutorial hint a real game shows in this town, frozen.
	var tut = main.village.tutorial
	tut.set_process(false)
	tut.check()
	hint = tut.current.duplicate() if tut.current is Dictionary else {}
	if hint.is_empty():
		hint = {"id": "house", "text": "Build a House to grow"}
		tut.current = hint
	await frames(4)
	main.camera.jump_to(Vector2(keep_tile) * 16.0 + Vector2(40, 40))
	main.camera.set_process(false)   # no edge scrolling from the real mouse while measuring
	main.view.animate = false
	await frames(2)
	print("town: keep %s, house id %d, barracks id %d, den %d, flag %d, towers %d; failed: %s; hint: %s" % [
		str(keep_tile), house_id, barracks_id, den_id, flag_id, main.town.model.count_by_type("watchtower"),
		str(build_msgs), str(hint.get("id", ""))])


func apply_desktop() -> void:
	root.size = Vector2i(256, 256)
	root.content_scale_size = Vector2i(256, 256)
	main.apply_phone_layout(PhoneLayout.plan(Vector2i(256, 256), 1.0, false))
	await frames(4)


func apply_phone(key: String) -> void:
	var ph: Dictionary = PHONES[key]
	var p: Dictionary = PhoneLayout.plan(ph.win, ph.dpr, true)
	root.size = Vector2i(256, int(p.height))
	root.content_scale_size = Vector2i(256, int(p.height))
	main.apply_phone_layout(p)
	await frames(5)


## A phone turned sideways: PhoneLayout.plan() is off, so the 256 x 256
## desktop canvas with the 48 px toolbar strip is the landscape layout.
func apply_landscape() -> void:
	var p: Dictionary = PhoneLayout.plan(Vector2i(2532, 1020), 3.0, true)
	root.size = Vector2i(256, 256)
	root.content_scale_size = Vector2i(256, 256)
	main.apply_phone_layout(p)
	await frames(5)


func run_landscape() -> void:
	results.layouts["landscape"] = {"name": "Phone sideways / landscape (plan off)", "plan": main.phone_deck.plan.duplicate()}
	await reset_normal()
	await make_state("landscape", "normal", "landscape_normal", true)
	await reset_normal()


# --- States -------------------------------------------------------------------------

func reset_normal() -> void:
	main.research_panel.close()
	main.den_panel.close()
	main.village.people_panel.close()
	main.close_barracks()
	main.toolbar.deselect()
	main.toolbar.hide_info()
	main.toolbar.show_page(0)
	main.toolbar.open_shop()
	main.view.inspect.clear()
	var b = main.town.get("banner")
	if b != null:
		b.close()
	var ach = main.village.achievements
	ach._queue.clear()
	ach._toast_left = 0.0
	ach.toast.visible = false
	main.save_icon.stop()
	main.save_icon.set_process(true)
	var w = main.get_node_or_null("Weather")
	if w != null and w.hud != null:
		w.hud.set_kind("")
	main.village.quest_panel.collapsed = false
	main.village.quest_panel.refresh()
	main.phone_deck.page = 0
	main.phone_deck._sig = ""
	main.phone_deck.refresh()
	main.village.tutorial.current = hint.duplicate()
	main.village.tutorial.check()
	hint = main.village.tutorial.current.duplicate() if main.village.tutorial.current is Dictionary else {}
	main.village.tutorial._show()
	main.camera.jump_to(Vector2(keep_tile) * 16.0 + Vector2(40, 40))
	main.show_message(NORMAL_MSG, 9999.0)
	await frames(2)


func set_transients() -> void:
	var w = main.get_node_or_null("Weather")
	if w != null and w.hud != null:
		w.hud.set_kind("rain")
	main.save_icon.show_saved()
	main.save_icon.tick(0.35)
	main.village.achievements._show_toast({"id": "first_stone", "name": "First Stone"})


func open_desire_panel() -> void:
	var b = main.town.get("banner")
	if b != null:
		b.refresh()
		b.open()


func run_desktop() -> void:
	results.layouts["desktop"] = {"name": "Desktop 256 x 256", "plan": "off (256 x 256, 48 px strip)"}
	await reset_normal()
	await make_state("desktop", "normal", "desktop_normal", true)
	if main.toolbar.page_count() > 1:
		main.toolbar.show_page(main.toolbar.page_count() - 1)
		await make_state("desktop", "toolbar_page_last", "desktop_toolbar_page_last", true)
		await reset_normal()
	main.toolbar.close_shop()
	await make_state("desktop", "shop_closed", "desktop_shop_closed", false)
	await reset_normal()
	main.open_barracks_row(barracks_id)
	await make_state("desktop", "barracks_opened", "desktop_barracks", true)
	await reset_normal()
	main.research_panel.open()
	await make_state("desktop", "research_panel", "desktop_research", true)
	await reset_normal()
	main.den_panel.open(main.town.wolf, den_id)
	await make_state("desktop", "den_panel", "desktop_den", true)
	await reset_normal()
	main.village.toggle_people()
	await make_state("desktop", "people_panel", "desktop_people", true)
	await reset_normal()
	main.view.inspect.pick_building(house_id)
	await make_state("desktop", "inspect_panel", "desktop_inspect", true)
	await reset_normal()
	open_desire_panel()
	await make_state("desktop", "desire_panel", "desktop_desire", true)
	await reset_normal()
	main.village.quest_panel.toggle()
	await make_state("desktop", "quest_collapsed", "desktop_quest_collapsed", true)
	await reset_normal()
	set_transients()
	await make_state("desktop", "transients", "desktop_transients", true)
	await reset_normal()
	main.village.toggle_people()
	main.view.inspect.pick_building(house_id)
	open_desire_panel()
	set_transients()
	await make_state("desktop", "busy_all", "desktop_busy", true)
	await reset_normal()


func run_phone(key: String) -> void:
	results.layouts[key] = {
		"name": PHONES[key].name,
		"plan": main.phone_deck.plan.duplicate(),
	}
	await reset_normal()
	await make_state(key, "normal", key + "_normal", true)
	var p: Dictionary = main.phone_deck.plan
	var slots: int = 1 + main.toolbar.shown_indices().size()
	var L: Dictionary = main.phone_deck.compute(p, slots, main.phone_deck._action_count())
	if bool(L.paged):
		main.phone_deck.page = int(L.pages) - 1
		main.phone_deck._sig = ""
		main.phone_deck.refresh()
		await make_state(key, "deck_last_page", key + "_last_page", true)
		await reset_normal()
	main.open_barracks_row(barracks_id)
	await make_state(key, "barracks_opened", key + "_barracks", false)
	await reset_normal()
	main.research_panel.open()
	await make_state(key, "research_panel", key + "_research", key == "iphone13")
	await reset_normal()
	main.den_panel.open(main.town.wolf, den_id)
	await make_state(key, "den_panel", key + "_den", key == "iphone13")
	await reset_normal()
	main.village.toggle_people()
	await make_state(key, "people_panel", key + "_people", key == "iphone13")
	await reset_normal()
	main.view.inspect.pick_building(house_id)
	await make_state(key, "inspect_panel", key + "_inspect", false)
	await reset_normal()
	open_desire_panel()
	await make_state(key, "desire_panel", key + "_desire", false)
	await reset_normal()
	main.village.quest_panel.toggle()
	await make_state(key, "quest_collapsed", key + "_quest_collapsed", false)
	await reset_normal()
	set_transients()
	await make_state(key, "transients", key + "_transients", false)
	await reset_normal()
	main.village.toggle_people()
	main.view.inspect.pick_building(house_id)
	open_desire_panel()
	set_transients()
	await make_state(key, "busy_all", key + "_busy", key == "iphone13")
	await reset_normal()


func make_state(layout: String, state_key: String, shot_name: String, do_shot: bool) -> void:
	await frames(2)
	if shots_on and do_shot:
		await create_timer(0.3).timeout   # let UiAnim's 0.12 s panel fade finish
		await frames(2)
	var row: Dictionary = await collect(layout, state_key)
	if do_shot and shots_on:
		await frames(1)
		_save_shots(shot_name)
	results.states.append(row)
	print("%s / %s: map blocked %d px (%.1f%%), panels %d, unreachable tiles %d" % [
		layout, state_key, int(row.blocked_map_px), float(row.blocked_map_pct),
		row.panels.size(), int(row.reach_tiles_blocked)])


func _save_shots(shot_name: String) -> void:
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("  no image (headless?) for ", shot_name)
		return
	if img.get_width() != cur_W or img.get_height() != cur_H:
		img.resize(cur_W, cur_H, Image.INTERPOLATE_NEAREST)
	img.save_png(OUT + shot_name + ".png")
	var out := img.duplicate()
	annotate(out)
	out.save_png(OUT + shot_name + "_outlined.png")
	print("  SHOT %s (%dx%d)" % [shot_name, cur_W, cur_H])


## Red = the Control catches clicks over empty pixels, gold = only over a
## button / text / icon; boundaries of the top-most click-catching region.
func annotate(img: Image) -> void:
	var W := cur_W
	var H := cur_H
	var n := cur_stops.size()
	var has_empty := PackedByteArray()
	has_empty.resize(n)
	has_empty.fill(0)
	for i in W * H:
		var idx := cur_owner[i]
		if idx >= 0 and cur_live[i] == 0:
			has_empty[idx] = 1
	var red := Color(1.0, 0.16, 0.12)
	var gold := Color(1.0, 0.84, 0.15)
	for y in H:
		for x in W:
			var a := cur_owner[y * W + x]
			if a < 0:
				continue
			var edge := false
			if x == 0 or cur_owner[y * W + x - 1] != a:
				edge = true
			elif x == W - 1 or cur_owner[y * W + x + 1] != a:
				edge = true
			elif y == 0 or cur_owner[(y - 1) * W + x] != a:
				edge = true
			elif y == H - 1 or cur_owner[(y + 1) * W + x] != a:
				edge = true
			if edge:
				img.set_pixel(x, y, red if has_empty[a] == 1 else gold)


# --- Collecting the numbers ---------------------------------------------------------

func _walk(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is Control:
			out.append(c)
		_walk(c, out)


func _canvas_layer_of(c: Node) -> int:
	var p: Node = c
	while p != null:
		if p is CanvasLayer:
			return int((p as CanvasLayer).layer)
		p = p.get_parent()
	return 0


func _z_eff(c: Control) -> int:
	var z := int(c.z_index)
	var p: Node = c.get_parent()
	while p is CanvasItem:
		z += int((p as CanvasItem).z_index)
		p = p.get_parent()
	return z


func _panel_roots() -> Dictionary:
	var d := {}
	var roots := [
		[main.get("toolbar"), "toolbar"],
		[main.get("phone_deck"), "phone deck"],
		[main.get("deck_shield"), "deck shield"],
		[main.get("stock_label"), "stock bar"],
		[main.get("hud"), "HUD"],
		[main.get("research_panel"), "research panel"],
		[main.get("den_panel"), "den panel"],
		[main.get("save_icon"), "save badge"],
		[main.get("menu"), "pause menu"],
		[main.get("start_screen"), "start screen"],
		[main.get("view"), "map view"],
	]
	var v = main.get("village")
	if v != null:
		roots.append([v.get("quest_panel"), "quest box"])
		roots.append([v.get("people_panel"), "people panel"])
		roots.append([v.get("meter"), "impress meter"])
		var tut = v.get("tutorial")
		if tut != null:
			roots.append([tut.get("banner"), "hint banner"])
		var ach = v.get("achievements")
		if ach != null:
			roots.append([ach.get("toast"), "achievement toast"])
	var view = main.get("view")
	if view != null:
		var ins = view.get("inspect")
		if ins != null:
			roots.append([ins.get("panel"), "inspect panel"])
	var town = main.get("town")
	if town != null:
		var b = town.get("banner")
		if b != null:
			roots.append([b.get("panel"), "desire panel"])
	var w = main.get_node_or_null("Weather")
	if w != null:
		roots.append([w.get("hud"), "weather icon"])
	var hud = main.get("hud")
	if hud != null:
		roots.append([hud.get("minimap"), "minimap"])
	for r in roots:
		if r[0] != null and r[0] is Node:
			d[r[0]] = r[1]
	return d


func _panel_of(c: Node, roots: Dictionary) -> String:
	var p: Node = c
	while p != null and p != main:
		if roots.has(p):
			return str(roots[p])
		p = p.get_parent()
	return "other " + c.get_class()


func _node_path(c: Node) -> String:
	var parts: Array = []
	var p: Node = c
	while p != null and p != main:
		var nm := str(p.name)
		if nm == "" or nm.begins_with("@"):
			nm = p.get_class()
		parts.append(nm)
		p = p.get_parent()
	parts.reverse()
	return "main/" + "/".join(parts)


func _live_cat(c: Control) -> int:
	# 1 button, 2 text, 3 icon, 4 painted interactive surface, 0 = empty
	if c is BaseButton:
		return 1
	if c is Label:
		return 2 if str((c as Label).text) != "" else 0
	if c is TextureRect:
		return 3 if (c as TextureRect).texture != null else 0
	var hud = main.get("hud")
	if hud != null and hud.get("minimap") == c:
		return 4
	var v = main.get("village")
	if v != null and v.get("meter") == c:
		return 4
	var w = main.get_node_or_null("Weather")
	if w != null and w.get("hud") == c:
		return 4
	var dp = main.get("den_panel")
	if dp != null and dp.get("bar") == c:
		return 4
	if v != null and v.get("people_panel") != null and v.people_panel.get("impress_bar") == c:
		return 4
	return 0


func _fill_live(live: PackedByteArray, r: Rect2, cat: int, W: int, H: int) -> void:
	var x0 := maxi(0, ceili(r.position.x))
	var y0 := maxi(0, ceili(r.position.y))
	var x1 := mini(W, ceili(r.end.x))
	var y1 := mini(H, ceili(r.end.y))
	for y in range(y0, y1):
		var row := y * W
		for x in range(x0, x1):
			live[row + x] = cat


func _cfg_int(v: Variant, def := 0) -> int:
	return int(v) if (v is int or v is float) else def


func collect(layout_key: String, state_key: String) -> Dictionary:
	var vis: Vector2 = root.get_visible_rect().size
	var W := int(vis.x)
	var H := int(vis.y)
	var mapb: int = int(main.map_bottom())
	var roots := _panel_roots()
	var ctrls: Array = []
	_walk(main, ctrls)
	var recs: Array = []
	for i in ctrls.size():
		var c: Control = ctrls[i]
		if not c.is_visible_in_tree():
			continue
		var r: Rect2 = c.get_global_rect()
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		var rec := {
			"obj": c,
			"order": i,
			"layer": _canvas_layer_of(c),
			"z": _z_eff(c),
			"rect": r,
			"mf": int(c.mouse_filter),
			"panel": _panel_of(c, roots),
			"class": c.get_class(),
			"path": _node_path(c),
			"script": str(c.get_script().resource_path) if c.get_script() != null else "",
		}
		if rec.mf == Control.MOUSE_FILTER_STOP and _rect_hits_canvas(r, W, H):
			recs.append(rec)
	# live mask (buttons / text / icons / painted surfaces), painted in draw
	# order: a PanelContainer's background clears it, its children paint their
	# own buttons / text / icons on top, and an upper panel hides what is under it.
	var all_recs: Array = []
	var save_ic = main.get("save_icon")
	for i in ctrls.size():
		var c2: Control = ctrls[i]
		if not c2.is_visible_in_tree():
			continue
		if save_ic != null and c2.get_parent() == save_ic:
			continue   # the save badge's full-canvas sketch (IGNORE) draws only a badge
		var r2: Rect2 = c2.get_global_rect()
		if r2.size.x <= 0.0 or r2.size.y <= 0.0 or not _rect_hits_canvas(r2, W, H):
			continue
		all_recs.append({"obj": c2, "order": i, "layer": _canvas_layer_of(c2),
			"z": _z_eff(c2), "rect": r2})
	all_recs.sort_custom(_cmp_rec)
	var live := PackedByteArray()
	live.resize(W * H)
	for rec in all_recs:
		var c3: Control = rec.obj
		if c3 is PanelContainer:
			_fill_live(live, rec.rect, 0, W, H)
		var cat := _live_cat(c3)
		if cat != 0:
			_fill_live(live, rec.rect, cat, W, H)
	# paint STOP controls in draw order (layer, z, tree order): the last one is the top-most
	var stops: Array = recs.duplicate()
	stops.sort_custom(_cmp_rec)
	var owner := PackedInt32Array()
	owner.resize(W * H)
	owner.fill(-1)
	for idx in stops.size():
		var s: Dictionary = stops[idx]
		var r: Rect2 = s.rect
		var x0 := maxi(0, ceili(r.position.x))
		var y0 := maxi(0, ceili(r.position.y))
		var x1 := mini(W, ceili(r.end.x))
		var y1 := mini(H, ceili(r.end.y))
		for y in range(y0, y1):
			var row := y * W
			for x in range(x0, x1):
				owner[row + x] = idx
	# per stop and per panel
	for s in stops:
		s["map_px"] = 0
		s["map_empty"] = 0
		s["canvas_px"] = 0
		s["canvas_empty"] = 0
	var panels := {}
	for y in H:
		for x in W:
			var idx := owner[y * W + x]
			if idx < 0:
				continue
			var s: Dictionary = stops[idx]
			s.canvas_px += 1
			var lv := live[y * W + x]
			if lv == 0:
				s.canvas_empty += 1
			var pn: String = s.panel
			if not panels.has(pn):
				panels[pn] = {
					"panel": pn, "map_px": 0, "map_empty": 0, "canvas_px": 0, "canvas_empty": 0,
					"stops": 0, "rmin": Vector2(1e9, 1e9), "rmax": Vector2(-1e9, -1e9),
				}
			var pst: Dictionary = panels[pn]
			pst.canvas_px += 1
			if lv == 0:
				pst.canvas_empty += 1
			if y < mapb:
				s.map_px += 1
				pst.map_px += 1
				if lv == 0:
					s.map_empty += 1
					pst.map_empty += 1
	for s in stops:
		var pn2: String = s.panel
		if panels.has(pn2):
			var p2: Dictionary = panels[pn2]
			p2.stops = int(p2.stops) + 1
			var r: Rect2 = s.rect
			p2.rmin = Vector2(minf(p2.rmin.x, r.position.x), minf(p2.rmin.y, r.position.y))
			p2.rmax = Vector2(maxf(p2.rmax.x, r.end.x), maxf(p2.rmax.y, r.end.y))
	var pout: Array = []
	var blocked_map := 0
	for pn in panels:
		var p: Dictionary = panels[pn]
		blocked_map += int(p.map_px)
		p["pct_map"] = snappedf(100.0 * float(p.map_px) / float(maxi(1, W * mapb)), 0.01)
		p["rect"] = _rect_arr(Rect2(p.rmin, p.rmax - p.rmin))
		p.erase("rmin")
		p.erase("rmax")
		p["empty_pct_of_panel"] = snappedf(100.0 * float(p.map_empty) / float(maxi(1, int(p.map_px))), 0.1)
		pout.append(p)
	pout.sort_custom(func(a, b): return int(a.map_px) > int(b.map_px))
	# stop rows
	var stop_rows: Array = []
	for s in stops:
		var r: Rect2 = s.rect
		var mr := Rect2(maxf(r.position.x, 0.0), maxf(r.position.y, 0.0),
			maxf(minf(r.end.x, float(W)) - maxf(r.position.x, 0.0), 0.0),
			maxf(minf(r.end.y, float(mapb)) - maxf(r.position.y, 0.0), 0.0))
		stop_rows.append({
			"panel": s.panel,
			"path": s.path,
			"class": s.class,
			"script": s.script,
			"rect": _rect_arr(r),
			"map_rect": _rect_arr(mr),
			"map_px": int(s.map_px),
			"map_empty_px": int(s.map_empty),
			"canvas_px": int(s.canvas_px),
			"canvas_empty_px": int(s.canvas_empty),
			"all_live": int(s.canvas_empty) == 0,
			"layer": int(s.layer),
			"z": int(s.z),
		})
	stop_rows.sort_custom(func(a, b): return int(a.map_px) > int(b.map_px))
	# visual coverage (curated panel roots), clipped to the map area
	var visual: Array = []
	var part_panels := ["quest box", "people panel", "research panel", "den panel", "desire panel",
		"HUD", "minimap", "stock bar", "hint banner", "inspect panel", "phone deck", "impress meter",
		"achievement toast", "weather icon"]
	for vr in _visual_roots():
		var node = vr[0]
		var vname: String = vr[1]
		if vname == "save badge":
			var si = main.get("save_icon")
			if si == null or not si.showing():
				continue
			var br: Rect2 = si.badge_rect()
			var bclip := br.intersection(Rect2(0, 0, W, mapb))
			var bpx := int(bclip.size.x) * int(bclip.size.y)
			visual.append({"panel": vname, "rect": _rect_arr(br), "map_px": bpx,
				"pct_map": snappedf(100.0 * float(bpx) / float(maxi(1, W * mapb)), 0.01), "nested": false})
			continue
		if node == null or not (node is Control):
			continue
		if not node.is_visible_in_tree():
			continue
		var r: Rect2 = node.get_global_rect()
		var clip := Rect2(r.position, r.size).intersection(Rect2(0, 0, W, mapb))
		var px := int(clip.size.x) * int(clip.size.y)
		var rowv := {
			"panel": vname, "rect": _rect_arr(r), "map_px": px,
			"pct_map": snappedf(100.0 * float(px) / float(maxi(1, W * mapb)), 0.01),
			"nested": bool(vr[2]),
		}
		if part_panels.has(vname):
			rowv["parts"] = _parts_of(node, vname == "phone deck")
		visual.append(rowv)
	visual.sort_custom(func(a, b): return int(a.map_px) > int(b.map_px))
	# reachability (zoom 1, every tile of the 48 x 64 grid, camera clamp)
	var reach := _reach(W, mapb, owner, stops)
	# remember for the screenshot outline
	cur_W = W
	cur_H = H
	cur_mapb = mapb
	cur_owner = owner
	cur_stops = stops
	cur_live = live
	var cam: Camera2D = main.camera
	var row := {
		"layout": layout_key,
		"state": state_key,
		"canvas": [W, H],
		"map_area": [0, 0, W, mapb],
		"map_area_px": W * mapb,
		"camera": {
			"zoom": cam.zoom_factor(), "view": [cam.view_size.x, cam.view_size.y],
			"bottom_margin": cam.bottom_margin,
			"min_cam": [cam.min_cam().x, cam.min_cam().y],
			"max_cam": [cam.max_cam().x, cam.max_cam().y],
		},
		"panels": pout,
		"stop_controls": stop_rows,
		"visual": visual,
		"blocked_map_px": blocked_map,
		"blocked_map_pct": snappedf(100.0 * float(blocked_map) / float(maxi(1, W * mapb)), 0.01),
		"reach": reach,
		"reach_tiles_blocked": int(reach.total_unreachable),
	}
	return row


func _rect_arr(r: Rect2) -> Array:
	return [snappedf(r.position.x, 0.01), snappedf(r.position.y, 0.01), snappedf(r.size.x, 0.01), snappedf(r.size.y, 0.01)]


func _rect_hits_canvas(r: Rect2, W: int, H: int) -> bool:
	return r.end.x > 0.0 and r.end.y > 0.0 and r.position.x < float(W) and r.position.y < float(H)


func _cmp_rec(a: Dictionary, b: Dictionary) -> bool:
	if int(a.layer) != int(b.layer):
		return int(a.layer) < int(b.layer)
	if int(a.z) != int(b.z):
		return int(a.z) < int(b.z)
	return int(a.order) < int(b.order)


func _visual_roots() -> Array:
	var out: Array = []
	out.append([main.get("toolbar"), "toolbar", false])
	out.append([main.get("phone_deck"), "phone deck", false])
	out.append([main.get("stock_label"), "stock bar", false])
	out.append([main.get("hud"), "HUD (minimap + buttons)", false])
	var hud = main.get("hud")
	if hud != null:
		out.append([hud.get("minimap"), "minimap", true])
	var v = main.get("village")
	if v != null:
		out.append([v.get("quest_panel"), "quest box", false])
		out.append([v.get("meter"), "impress meter", true])
		out.append([v.get("people_panel"), "people panel", false])
		var tut = v.get("tutorial")
		if tut != null:
			out.append([tut.get("banner"), "hint banner", false])
		var ach = v.get("achievements")
		if ach != null:
			out.append([ach.get("toast"), "achievement toast", false])
	out.append([main.get("research_panel"), "research panel", false])
	out.append([main.get("den_panel"), "den panel", false])
	var view = main.get("view")
	if view != null:
		var ins = view.get("inspect")
		if ins != null:
			out.append([ins.get("panel"), "inspect panel", false])
	var town = main.get("town")
	if town != null:
		var b = town.get("banner")
		if b != null:
			out.append([b.get("panel"), "desire panel", false])
	var w = main.get_node_or_null("Weather")
	if w != null:
		out.append([w.get("hud"), "weather icon", false])
	out.append([main.get("save_icon"), "save badge", false])
	return out


## Visible Label / Button / TextureRect rectangles inside a panel (what takes
## the space and what could shrink).
func _parts_of(root: Node, labels_only: bool) -> Array:
	var out: Array = []
	_collect_parts(root, root, out, labels_only)
	if out.size() > 40:
		out.resize(40)
	return out


func _collect_parts(n: Node, root: Node, out: Array, labels_only: bool) -> void:
	for c in n.get_children():
		if c is Control:
			var cc: Control = c
			if cc.is_visible_in_tree():
				var is_text := cc is Label
				if not labels_only or is_text:
					if is_text or cc is BaseButton or cc is TextureRect:
						var r: Rect2 = cc.get_global_rect()
						var txt := ""
						if cc is Label:
							txt = str((cc as Label).text)
						elif cc is Button:
							txt = str((cc as Button).text)
						var pth := ""
						if cc.get_parent() == root:
							pth = str(cc.name)
						out.append({"class": cc.get_class(), "rect": _rect_arr(r), "text": txt.left(40), "name": pth})
				if not labels_only:
					_collect_parts(cc, root, out, labels_only)


# --- Reachability -------------------------------------------------------------------

## Can the camera be scrolled (within min_cam..max_cam) so that tile T's centre
## (a whole world pixel at zoom 1) lands inside the map area and not under any
## STOP Control? The possible screen points of T form a rectangle P; T is
## reachable iff P holds at least one unblocked pixel. Both played maps are
## 48 x 64 (data/buildings.json grid) so the answer is the same for each id.
func _reach(W: int, mapb: int, owner: PackedInt32Array, stops: Array) -> Dictionary:
	var cam: Camera2D = main.camera
	var z: float = cam.zoom_factor()
	var lo: Vector2i = cam.min_cam()
	var hi: Vector2i = cam.max_cam()
	var mw: int = main.model.width
	var mh: int = main.model.height
	var o: Vector2i = main.model.origin
	var out := {"zoom": z, "min_cam": [lo.x, lo.y], "max_cam": [hi.x, hi.y],
		"grid": [mw, mh], "total_tiles": mw * mh, "total_unreachable": 0, "maps": {}}
	if not is_equal_approx(z, 1.0):
		out["error"] = "reachability is computed at zoom 1 only (zoom is %s)" % str(z)
		return out
	# prefix sums of the blocked mask over the map area
	var pw := W + 1
	var pref := PackedInt32Array()
	pref.resize(pw * (mapb + 1))
	pref.fill(0)
	for y in mapb:
		var run := 0
		var row := y * W
		for x in W:
			if owner[row + x] >= 0:
				run += 1
			pref[(y + 1) * pw + x + 1] = pref[y * pw + x + 1] + run
	var tiles: Array = []
	var by_panel := {}
	var total := 0
	for ty in range(o.y, o.y + mh):
		var wy := ty * 16 + 8
		var py0 := maxi(0, wy - hi.y)
		var py1 := mini(mapb - 1, wy - lo.y)
		for tx in range(o.x, o.x + mw):
			var wx := tx * 16 + 8
			var px0 := maxi(0, wx - hi.x)
			var px1 := mini(W - 1, wx - lo.x)
			var unreachable := true
			if px0 <= px1 and py0 <= py1:
				var area := (px1 - px0 + 1) * (py1 - py0 + 1)
				var blocked: int = pref[(py1 + 1) * pw + px1 + 1] - pref[py0 * pw + px1 + 1] \
					- pref[(py1 + 1) * pw + px0] + pref[py0 * pw + px0]
				unreachable = blocked >= area
			if not unreachable:
				continue
			total += 1
			var inway := {}
			for s in stops:
				var r: Rect2 = s.rect
				var sx0 := maxi(0, ceili(r.position.x))
				var sy0 := maxi(0, ceili(r.position.y))
				var sx1 := mini(W, ceili(r.end.x)) - 1
				var sy1 := mini(mapb, ceili(r.end.y)) - 1
				if sx1 < px0 or sx0 > px1 or sy1 < py0 or sy0 > py1:
					continue
				var ov := maxi(0, mini(sx1, px1) - maxi(sx0, px0) + 1) * maxi(0, mini(sy1, py1) - maxi(sy0, py0) + 1)
				if ov > 0:
					inway[s.panel] = int(inway.get(s.panel, 0)) + ov
			var plist: Array = inway.keys()
			plist.sort_custom(func(a, b): return int(inway[a]) > int(inway[b]))
			for pn in plist:
				by_panel[pn] = int(by_panel.get(pn, 0)) + 1
			if tiles.size() < 600:
				tiles.append({"tile": [tx, ty], "panels": plist,
					"px_range": [[px0, px1], [py0, py1]]})
	out["total_unreachable"] = total
	out["by_panel"] = by_panel
	out["tiles"] = tiles
	for mid in MAP_IDS:
		out.maps[mid] = {"unreachable": total, "by_panel": by_panel, "tiles": tiles}
	return out
