extends "res://tests/test_base.gd"
## Checks for the fixes from the "Review + cleanup chat" (PROGRESS.md). Each
## part names the review item it guards. Uses its own settings and save files
## (never Jamie's).
##   godot --headless --path . -s res://tests/test_review.gd

const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const WalkersScript := preload("res://scripts/walkers.gd")
const PATH := "user://test_review.cfg"

var cat: BuildingCatalog
var _made: Array[Node] = []


func _initialize() -> void:
	SettingsStore.default_path = PATH
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	_test_walkers_reopen()
	await _test_object_reopens_villager_path()
	_test_save_keeps_old_file()
	await _test_deep_save_checks()
	await _test_toolbar_paging()
	await _test_small_cleanups()
	_test_window_placement()
	await _test_speedups_same_results()
	for n in _made:
		n.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("review tests")


## A fresh Main on map `map_id` with processing off and plenty of everything.
func prep(map_id: String) -> Node:
	MapCatalog.pending_new = map_id
	var main: Node = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.research.set_process(false)
	main.dungeons.set_process(false)
	return main


func done_with(main: Node) -> void:
	main.queue_free()
	await frames(2)


# --- #1: villagers walk over a demolished / destroyed building's tiles --------

func _test_walkers_reopen() -> void:
	print("#1 walkers: removed buildings open up again")
	var m := GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	var w = WalkersScript.new()
	w.setup(m, cat)
	_made.append(w)
	var at := Vector2i(10, 10)
	m.place("house", at, cat.get_type("house").size)
	check(not w.is_walkable(at), "#1 a House's tile is solid for villagers")
	m.remove_at(at)
	check(w.is_walkable(at), "#1 after demolishing it, the tile is walkable again")
	var p: Array[Vector2i] = w.path_between(Vector2i(8, 10), Vector2i(13, 10))
	check(p.size() == 6, "#1 the path goes straight across the old House (%d tiles)" % p.size())
	m.set_terrain(Vector2i(20, 20), "object")
	w.rebuild()
	check(not w.is_walkable(Vector2i(20, 20)), "N1 object terrain is solid for villagers")
	m.set_terrain(Vector2i(20, 20), "")
	check(w.is_walkable(Vector2i(20, 20)), "N1 cleared terrain opens up without a building change")


## N1 in the real game: breaking the Greycrag Pass door opens it for villagers.
func _test_object_reopens_villager_path() -> void:
	print("N1 map objects: a broken door opens the villagers' path")
	var main: Node = await prep("greycrag_pass")
	var door: Dictionary = main.map_objects.object_at(Vector2i(31, 19))
	check(not door.is_empty() and not main.view.walkers.is_walkable(door.tile), "N1 the door tile is solid for villagers")
	main.army.kill(main.army.get_unit(door.uid))
	check(main.view.walkers.is_walkable(Vector2i(31, 19)), "N1 after breaking it, villagers can walk through")
	await done_with(main)


# --- #3: a failed save never loses the old one ---------------------------------

func _saved_n(path: String) -> int:
	var doc = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not doc is Dictionary:
		return -1
	return int(JSON.to_native(doc.get("state", {})).get("n", -1))


func _test_save_keeps_old_file() -> void:
	print("#3 saving: the old save survives a failed swap")
	var path := "user://test_review_save.json"
	for f in [path, path + ".tmp", path + ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	check(SaveGame.write(path, {"n": 1}) == "" and _saved_n(path) == 1, "#3 first save written")
	SaveGame.fail_next_rename = true
	var why := SaveGame.write(path, {"n": 2})
	check(why != "", "#3 a failed rename is reported (%s)" % why)
	check(_saved_n(path) == 1, "#3 ...and the old save is still there, unchanged")
	check(not FileAccess.file_exists(path + ".tmp") and not FileAccess.file_exists(path + ".bak"),
		"#3 ...with no .tmp or .bak left behind")
	check(SaveGame.write(path, {"n": 3}) == "" and _saved_n(path) == 3, "#3 the next save works")
	check(not FileAccess.file_exists(path + ".bak"), "#3 no .bak left after a good save")
	# A crash between the two renames leaves only <save>.bak: it still counts.
	var slot_path := SaveGame.path_for(SaveGame.MANUAL)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(slot_path))
	SaveGame.write(slot_path, {"n": 4})
	DirAccess.rename_absolute(ProjectSettings.globalize_path(slot_path), ProjectSettings.globalize_path(slot_path + ".bak"))
	check(SaveGame.exists(SaveGame.MANUAL), "#3 a save left as .bak (crash mid-swap) still counts as a save")
	check(SaveGame.read(slot_path).get("error", "") != "No save yet", "#3 ...and read() finds it")
	for f in [path, slot_path, slot_path + ".bak"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))


# --- #14 + N2 + #12: broken save data is refused before loading -----------------

func _test_deep_save_checks() -> void:
	print("#14/N2/#12 save checks: bad inner data is refused")
	var main: Node = await prep("greycrag_pass")
	main.territory.bonus = 60.0
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.add(r, 2000)
	main.economy.base_population = 200
	main.economy.try_place(main.catalog.get_type("keep"), Vector2i(13, 19))
	main.economy.try_place(main.catalog.get_type("house"), Vector2i(18, 22))
	main.economy.try_place(main.catalog.get_type("barracks"), Vector2i(10, 23))
	var house: int = main.model.building_at(Vector2i(18, 22))
	var bar: int = main.model.building_at(Vector2i(10, 23))
	main.building_hp.damage(house, 5)
	main.barracks.enqueue(bar, "melee")
	main.research.complete("masonry")
	var door: Dictionary = main.map_objects.object_at(Vector2i(31, 19))
	main.army.kill(main.army.get_unit(door.uid))
	main.raids.pending.append({"cave": "scree", "left": 5.0, "level": 1, "kinds": ["skeleton"],
		"name": "Scree", "noun": "skeletons"})
	# Through the file format, as a real Load would see it.
	var good: Dictionary = JSON.to_native(JSON.from_native(main.collect_state()), false)
	check(SaveGame.check_state(good) == "", "a good state passes (%s)" % SaveGame.check_state(good))
	var bad := {
		"#14 Barracks queue that is not a list": func(s): s.queues[s.queues.keys()[0]] = "melee",
		"#14 queue entry without a party": func(s): s.queues[s.queues.keys()[0]] = [{"left": 3.0}],
		"#14 stock amount that is not a number": func(s): s.stock["wood"] = [1],
		"N2 building HP that is not a list": func(s): s.building_hp[s.building_hp.keys()[0]] = 7,
		"N2 building HP list too short": func(s): s.building_hp[s.building_hp.keys()[0]] = [7],
		"N2 raid countdown that is not a dictionary": func(s): s.raids["pending"] = ["soon"],
		"N2 raid countdown without kinds": func(s): s.raids.pending[0].erase("kinds"),
		"N2 raider stats that are not a dictionary": func(s): s.raids["defs"] = {"skeleton@1": 3},
		"N2 research done that is not a list": func(s): s.research["done"] = "masonry",
		"N2 research left that is not a number": func(s): s.research["left"] = "soon",
		"N2 broken object index that is not a number": func(s): s.objects = ["door"],
		"#14 projectile that is not a dictionary": func(s): s.army.projectiles = [5],
	}
	for label in bad:
		var s: Dictionary = good.duplicate(true)
		bad[label].call(s)
		check(SaveGame.check_state(s) != "", label)
	# #12: a unit whose type the army doesn't know is left out, not loaded with default stats.
	var st: Dictionary = main.army.save_state()
	var odd: Dictionary = st.units[0].duplicate(true)
	odd.uid = 999999
	odd.kind = "dragon"
	st.units.append(odd)
	main.army.load_state(st)
	check(not main.army.is_alive(999999), "#12 a unit of an unknown type is not loaded")
	check(main.army.units.size() == st.units.size() - 1, "#12 every known unit still loads")
	await done_with(main)


# --- N3 / #10: the toolbar pages when 12 buttons show --------------------------

func _test_toolbar_paging() -> void:
	print("N3 toolbar: 12 buttons page with the arrows")
	var main: Node = await prep("meadow")
	var tb = main.toolbar
	tb.set_hidden([])   # all 17 building buttons (the Archery Range, the Keep, the walls and the tower too)
	await process_frame
	check(tb.shown_indices().size() == 17 and not tb.compact, "N3 17 buttons: no compact mode")
	check(tb.page_count() == 2 and tb._next.visible and tb._prev.visible, "N3 two pages with < > arrows (per page %d)" % tb.per_page)
	var first2: Button = tb._buttons[tb.shown_indices()[tb.per_page]]
	var first1: Button = tb._buttons[tb.shown_indices()[0]]
	check(first1.is_visible_in_tree() and not first2.is_visible_in_tree(), "N3 page 1 shows its buttons only")
	click(MOUSE_BUTTON_LEFT, tb._next.get_global_rect().get_center())
	await process_frame
	check(tb.page == 1 and first2.is_visible_in_tree() and not first1.is_visible_in_tree(), "N3 > shows page 2")
	var win := Rect2(Vector2.ZERO, Vector2(256, 256))
	check(win.encloses(first2.get_global_rect()) and win.encloses(tb._prev.get_global_rect()), "N3 page 2 fits the window")
	click(MOUSE_BUTTON_LEFT, tb._prev.get_global_rect().get_center())
	await process_frame
	check(tb.page == 0 and first1.is_visible_in_tree(), "N3 < goes back to page 1")
	await done_with(main)


# --- #7, #15, N6, N9: small cleanups --------------------------------------------

func _test_small_cleanups() -> void:
	print("#7 #15 N6 N9 small cleanups")
	var main: Node = await prep("greycrag_pass")
	var army: Node2D = main.army
	# #7: a killed unit no longer stays the hovered one.
	var s: Dictionary = army.spawn("melee", Vector2i(5, 30))
	army.hover_uid = s.uid
	army.kill(s)
	check(army.hover_uid == 0, "#7 kill() clears the hover like remove_unit()")
	# #15: the "is the mouse over the UI" check is public on both views.
	var tb_mid: Vector2 = main.toolbar.get_global_rect().get_center()
	check(main.view.has_method("over_ui") and main.view.over_ui(tb_mid) and not main.view.over_ui(Vector2(128, 100)),
		"#15 grid_view.over_ui() is public and works")
	# N6: a raider passing through a tile another raider stands on doesn't stop there.
	main.territory.bonus = 60.0
	for r in ["food", "wood", "stone"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.add(r, 2000)
	main.economy.try_place(main.catalog.get_type("keep"), Vector2i(13, 19))
	main.economy.try_place(main.catalog.get_type("house"), Vector2i(18, 22))
	var house: int = main.model.building_at(Vector2i(18, 22))
	var t := Vector2i(20, 22)
	var raid := {"raid": house, "raid_home": Vector2i(5, 5), "order": "raid", "raid_state": "march", "scan": 99.0}
	var kind: String = main.caves.enemy_kind
	var a: Dictionary = army.spawn(kind, t, raid.duplicate())
	var b: Dictionary = army.spawn(kind, t, raid.duplicate())
	var path: Array[Vector2i] = [Vector2i(20, 23)]
	b.path = path
	b.goal = Vector2i(20, 23)
	army._think_raider(b, 0.1)
	check(a.goal == t and b.goal != t, "N6 the second raider doesn't stop on the first one's tile (goal %s)" % b.goal)
	# N9: map objects find their units by the unit's "object" field after a load.
	var st: Dictionary = army.save_state()
	for u in st.units:
		if u.has("object"):
			u.uid += 5000
	army.load_state(st)
	main.map_objects.load_state([])
	var door: Dictionary = main.map_objects.objects[0]
	check(not army.get_unit(door.uid).is_empty() and int(army.get_unit(door.uid).object) == 0,
		"N9 after a load with new uids, the door still finds its unit")
	await done_with(main)


# --- N4: a dragged window gets a size that fits the screen it lands on ----------

func _test_window_placement() -> void:
	print("N4 window placement on a smaller second monitor")
	var main_scr := Rect2i(0, 0, 1920, 1032)
	var laptop := Rect2i(1920, 0, 1366, 728)
	var p: Dictionary = WindowSizer.placement(4, Vector2i(2000, 100), main_scr, [main_scr, laptop])
	var r := Rect2i(p.pos, WindowSizer.size_for(p.scale))
	check(p.scale == 2 and laptop.encloses(r), "N4 4x wanted, saved on a 728 px laptop screen: 2x, wholly on it (%s)" % r)
	p = WindowSizer.placement(4, WindowSizer.NO_POS, main_scr, [main_scr, laptop])
	check(p.scale == 4 and p.pos == Vector2i(896, 8), "N4 no saved position: biggest fit, bottom-right corner (%s)" % p.pos)
	p = WindowSizer.placement(3, Vector2i(100, 100), main_scr, [main_scr, laptop])
	check(p.scale == 3 and p.pos == Vector2i(100, 100), "N4 a spot on the main screen is kept")


# --- #4, #5, #8: faster paths give exactly the old results -----------------------

func _solid_map(g: AStarGrid2D) -> Array:
	var out := []
	for y in range(g.region.position.y, g.region.end.y):
		for x in range(g.region.position.x, g.region.end.x):
			if g.is_point_solid(Vector2i(x, y)):
				out.append(Vector2i(x, y))
	return out


func _test_speedups_same_results() -> void:
	print("#4 #5 #8 speed-ups: same results as the slow way")
	var main: Node = await prep("meadow")
	var army: Node2D = main.army
	main.territory.bonus = 60.0
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.add(r, 2000)
	main.economy.base_population = 200
	var e: Economy = main.economy
	e.try_place(main.catalog.get_type("keep"), Vector2i(22, 18))
	for x in range(10, 30):
		e.try_place(main.catalog.get_type("road"), Vector2i(x, 25))
	for at in [Vector2i(19, 17), Vector2i(26, 15), Vector2i(26, 21), Vector2i(12, 22), Vector2i(30, 8)]:
		e.try_place(main.catalog.get_type("house"), at)
	e.try_place(main.catalog.get_type("pond"), Vector2i(16, 27))
	# #5: tile-by-tile marking after each placement == a full rescan.
	var quick := [_solid_map(army.astar)]
	for id in army.leash:
		quick.append(_solid_map(army.leash[id].astar))
	army.rebuild_nav_full()
	var full := [_solid_map(army.astar)]
	for id in army.leash:
		full.append(_solid_map(army.leash[id].astar))
	check(quick == full and army.leash.size() > 0, "#5 nav after %d placements = full rebuild (town + %d leash grids)" % [
		main.model.get_all_buildings().size(), army.leash.size()])
	# #4: the claimed-tile set agrees with claimed_by() on every tile.
	for i in 6:
		army.spawn("melee", Vector2i(20 + i, 23))
	var same := true
	var me: Dictionary = army.units[0]
	var claims: Dictionary = army.claims_except(me.uid)
	for y in main.model.height:
		for x in main.model.width:
			var c := Vector2i(x, y)
			if claims.has(c) != (army.claimed_by(c, me.uid) != 0):
				same = false
	check(same and claims.size() > 6, "#4 claims_except() = claimed_by() on all tiles (%d claimed, incl. cave bodies)" % claims.size())
	# #8: the no-copy view has the same buildings as the copy.
	check(main.model.buildings_view() == main.model.get_all_buildings(), "#8 buildings_view() = get_all_buildings()")
	await done_with(main)
