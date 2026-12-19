extends "res://tests/test_base.gd"
## Map growth, the core (growing map chat; scripts/map_growth.gd). One map per
## game: clearing every cave of the current land (village mode) grows it by
## one step on all four sides, at most 5 times. Checked here: every existing
## coordinate stays (buildings, the Keep, influence, caves, camps, a cleared
## dungeon, map objects, units), the sizes, the 5th growth is the last,
## nothing happens twice, the new land is walkable and buildable only where
## influence reaches, the trigger, and that nothing of the Settlement flow is
## left (no unlock line, no C prompt, no second city, and no data or UI text
## that speaks of Settlements, Outposts or several cities).
##   godot --headless --path . -s res://tests/test_map_grow.gd

const PATH := "user://test_map_grow.cfg"
const Village := preload("res://scripts/village.gd")
const SIZES := [Vector2i(48, 64), Vector2i(72, 84), Vector2i(96, 104), Vector2i(120, 124), Vector2i(144, 144), Vector2i(168, 164)]


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	Village.forced = 1
	await _test_keeps_everything()
	await _test_sizes_and_last()
	await _test_trigger()
	await _test_once()
	await _test_new_land_rules()
	await _test_replayed_step()
	await _test_no_settlements()
	Village.forced = 0
	await _test_no_village()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("map grow tests")


func prep() -> Node:
	var main: Node = await new_main()
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.research.set_process(false)
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 5000.0
	return main


func place(main: Node, type: String, at: Vector2i) -> int:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	if why != "":
		print("  place %s at %s: %s" % [type, at, why])
	return main.model.building_at(at)


static func building_list(model: GridModel) -> Array:
	var out: Array = []
	var all := model.get_all_buildings()
	for id in all:
		out.append([int(id), str(all[id].type), Vector2i(all[id].origin), Vector2i(all[id].size)])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out


## A small town: Keep, Houses, a Farm, a Barracks, a Road; and a House at the
## old north-west corner (the land bonus lets it stand there).
func small_town(main: Node) -> void:
	place(main, "keep", Vector2i(22, 38))
	place(main, "house", Vector2i(19, 37))
	place(main, "farm", Vector2i(26, 35))
	place(main, "barracks", Vector2i(26, 41))
	for x in range(19, 23):
		place(main, "road", Vector2i(x, 42))
	main.territory.bonus = 60.0
	main.territory._dirty = true
	place(main, "house", Vector2i(0, 0))
	main.territory.bonus = 0.0
	main.territory._dirty = true


func _test_keeps_everything() -> void:
	print("one growth keeps every coordinate")
	var main: Node = await prep()
	small_town(main)
	clear_cave(main, "hollow")
	# Two soldiers go down into the cleared Mossy Hollow and the dungeon world exists.
	var w: Node2D = main.dungeons.world("hollow")
	check(w != null, "the Mossy Hollow dungeon exists")
	w.boss_dead = true   # as if its boss was slain
	var soldier: Dictionary = main.army.spawn("melee", Vector2i(24, 25))
	var before := building_list(main.model)
	var keep_id: int = main.territory.keep_id()
	var inside_before: Dictionary = main.territory.cells().duplicate()
	var caves_before: Array = main.caves.caves.map(func(c): return [str(c.id), Vector2i(c.tile), bool(c.cleared), int(c.wave)])
	var camps_before: Array = main.town.camps.camps.map(func(c): return [str(c.id), c.origin, c.center, bool(c.won)])
	var guards_before: Array = main.army.units.filter(func(u): return u.has("camp")).map(func(u): return [int(u.uid), u.pos])
	var objects_before: Array = main.map_objects.objects.map(func(o): return [o.index, o.tile, o.broken])
	var cam_before: Vector2i = main.camera.cam
	check(main.growth.grow_next(), "grow once")
	check(main.model.bounds == Rect2i(-12, -10, 72, 84), "the land is 72 x 84 from (-12, -10)")
	check(building_list(main.model) == before, "every building keeps its id, type, tile and size")
	check(main.territory.keep_id() == keep_id and main.model.get_building(keep_id).origin == Vector2i(22, 38), "the Keep stays at (22, 38)")
	var inside_after: Dictionary = main.territory.cells()
	check(inside_before.keys().all(func(c): return inside_after.has(c)), "every tile of the land stays inside the influence")
	check(inside_after.keys().any(func(c): return c.x < 0 or c.y < 0), "the corner House's ring now reaches past the old edge")
	check(main.caves.caves.slice(0, 3).map(func(c): return [str(c.id), Vector2i(c.tile), bool(c.cleared), int(c.wave)]) == caves_before,
		"the old caves keep their tile and progress")
	check(main.town.camps.camps.slice(0, camps_before.size()).map(func(c): return [str(c.id), c.origin, c.center, bool(c.won)]) == camps_before,
		"the old camps keep their place")
	check(guards_before.all(func(g): return main.army.get_unit(g[0]).get("pos") == g[1]), "their guards stand where they stood")
	check(main.map_objects.objects.slice(0, objects_before.size()).map(func(o): return [o.index, o.tile, o.broken]) == objects_before,
		"the old map objects keep their index and tile")
	check(main.dungeons.worlds.has("hollow") and main.dungeons.worlds.hollow == w and w.boss_dead, "the cleared dungeon is the same world, boss still dead")
	check(main.army.get_unit(soldier.uid).get("pos") == soldier.pos, "a soldier stands where he stood")
	check(main.camera.cam == cam_before, "the camera stays where it was")
	check(main.camera.min_cam() == Vector2i(-12, -10) * 16 and main.camera.max_cam() == Vector2i(-12, -10) * 16
		+ Vector2i(72 * 16 - 256, 84 * 16 - (256 - 48)), "the camera can scroll over the whole land (%s .. %s)" % [main.camera.min_cam(), main.camera.max_cam()])
	check(main.hud.minimap.custom_minimum_size == Vector2(46, 38) and is_equal_approx(main.hud.minimap.tiles_per_px, 84.0 / 36.0),
		"the minimap keeps its box (44 x 36 + 1 px border, Dusk B-uiclear) and shows 84 / 36 tiles per pixel")
	main.free()


func _test_sizes_and_last() -> void:
	print("five sizes, then no more")
	var main: Node = await prep()
	place(main, "keep", Vector2i(22, 38))
	var caves_at := [main.caves.caves.size()]
	for k in range(1, 6):
		check(main.growth.grow_next(false), "growth %d" % k)
		caves_at.append(main.caves.caves.size())
		check(main.growth.level == k and main.model.bounds.size == SIZES[k] and main.model.bounds.position == -Vector2i(12, 10) * k,
			"level %d: %s" % [k, main.model.bounds])
	check(caves_at == [3, 6, 10, 14, 19, 24], "caves: 3 on the map, then +3, +4, +4, +5, +5 (%s)" % str(caves_at))
	var n: int = main.caves.caves.size()
	check(not main.growth.grow_next(false) and main.growth.level == 5 and main.model.bounds.size == SIZES[5] and main.caves.caves.size() == n,
		"a 6th growth does nothing")
	for c in main.caves.caves:
		c.cleared = true
	main.growth.on_cave_cleared()
	await frames(2)
	check(main.growth.level == 5 and main.caves.caves.size() == n, "clearing the last land's caves grows nothing more")
	check(is_equal_approx(main.hud.minimap.tiles_per_px, 164.0 / 36.0), "the minimap shows 164 / 36 tiles per pixel at 168 x 164")
	main.free()


func _test_trigger() -> void:
	print("the trigger: every cave of the current land cleared")
	var main: Node = await prep()
	small_town(main)
	clear_cave(main, "hollow")
	clear_cave(main, "den")
	await frames(2)
	check(main.growth.level == 0, "two caves of three: no growth")
	clear_cave(main, "pit")
	check(main.growth.level == 0, "not in the middle of the frame (the cave list is being walked)")
	await frames(2)
	check(main.growth.level == 1, "the last cave: the land grows at the end of the frame")
	check(main.toolbar._status.text.contains("The land grows! (1/5)"), "one short line: '%s'" % main.toolbar._status.text)
	check(not main.toolbar._status.text.contains("Settle") and not main.toolbar._status.text.contains("press C"), "no Settlement line")
	var new_ids: Array = main.caves.caves.slice(3).map(func(c): return str(c.id))
	for i in new_ids.size() - 1:
		clear_cave(main, new_ids[i])
	await frames(2)
	check(main.growth.level == 1, "all but one new cave cleared: no growth")
	clear_cave(main, new_ids[-1])
	await frames(2)
	check(main.growth.level == 2 and main.toolbar._status.text.contains("(2/5)"), "the new land cleared: the land grows again (2/5)")
	main.free()


func _test_once() -> void:
	print("nothing happens twice")
	var main: Node = await prep()
	place(main, "keep", Vector2i(22, 38))
	for c in main.caves.caves:
		c.cleared = true
	main.growth.on_cave_cleared()
	main.growth.on_cave_cleared()
	main.growth.on_cave_cleared()
	await frames(2)
	check(main.growth.level == 1, "three calls in one frame: one growth")
	main.growth.on_cave_cleared()
	await frames(2)
	check(main.growth.level == 1, "the new caves are not cleared: no second growth")
	var ids := {}
	for c in main.caves.caves:
		ids[str(c.id)] = int(ids.get(str(c.id), 0)) + 1
	check(ids.values().all(func(v): return v == 1), "every cave id once")
	var ocount := {}
	for o in main.map_objects.objects:
		ocount[o.tile] = int(ocount.get(o.tile, 0)) + 1
	check(ocount.values().all(func(v): return v == 1), "every map object once")
	main.free()


func _test_new_land_rules() -> void:
	print("the new land: walkable, buildable only inside influence")
	var main: Node = await prep()
	small_town(main)
	main.growth.grow_next(false)
	var g: AStarGrid2D = main.army.astar
	check(g.region == main.model.bounds and main.view.walkers.astar.region == main.model.bounds, "the army's and the villagers' grids cover the land")
	var free_new := Vector2i(-6, 10)
	for d in range(0, 20):
		var c := Vector2i(-6, 10 + d)
		if main.model.is_free(c):
			free_new = c
			break
	check(main.army.grid_ok(g, free_new), "a free tile of the new land is walkable (%s)" % free_new)
	var path: PackedVector2Array = g.get_point_path(Vector2i(24, 25), free_new)
	check(path.size() > 0 and Vector2i(path[path.size() - 1] / 16.0) == free_new, "soldiers can walk from the town to the new land")
	var vpath: Array = main.view.walkers.path_between(Vector2i(24, 25), free_new)
	check(not vpath.is_empty() and vpath[-1] == free_new, "villagers too")
	check(main.economy.try_place(main.catalog.get_type("house"), Vector2i(-9, 30)) == "Outside influence", "far from every ring: Outside influence")
	check(main.economy.try_place(main.catalog.get_type("road"), Vector2i(-2, 2)) == "", "inside the corner House's ring, on the new land: a Road fits")
	check(main.model.building_at(Vector2i(-2, 2)) != GridModel.NO_BUILDING and main.army.walkable(Vector2i(-2, 2)), "and it is walkable (a Road)")
	check(not main.territory.is_inside(Vector2i(-5, 1)), "(-5, 1) is outside the land so far")
	var hid := place(main, "house", Vector2i(-2, 0))
	check(hid != GridModel.NO_BUILDING and not main.army.walkable(Vector2i(-2, 0)), "a House on negative tiles stands and blocks walking")
	check(main.territory.is_inside(Vector2i(-5, 1)), "its ring spreads the land further out")
	main.free()


## A saved step put back (the load path: no camps are placed, so nothing else
## rebuilds the grids): the army's and the villagers' grids still follow.
func _test_replayed_step() -> void:
	print("a replayed step (load path) updates every grid by itself")
	var main: Node = await prep()
	place(main, "keep", Vector2i(22, 38))
	var step := {"bounds": [-12, -10, 72, 84], "water": [[-10, 20, 3, 2]], "rock": [], "objects": [], "caves": []}
	main.town.apply_land(step, true)
	check(main.army.astar.region == main.model.bounds and main.army.foe_astar.region == main.model.bounds,
		"the army's grids cover the new land")
	check(main.view.walkers.astar.region == main.model.bounds, "the villagers' grid too")
	check(main.army.grid_ok(main.army.astar, Vector2i(-5, -5)) and not main.army.grid_ok(main.army.astar, Vector2i(-9, 20)),
		"open new land is walkable, the new lake is not")
	check(main.territory.cells().keys().all(func(c): return main.model.in_bounds(c)), "influence stays inside the land")
	main.free()


func _test_no_settlements() -> void:
	print("no Settlement flow is left")
	var main: Node = await prep()
	small_town(main)
	check(main.get("settlements") == null and main.hud.get("city_button") == null, "no settlements node, no city button")
	for c in main.caves.caves.map(func(x): return x.id):
		clear_cave(main, c)
	await frames(2)
	main.show_message("", 0.0)
	key(KEY_C)
	await frames(1)
	key(KEY_C)
	await frames(1)
	check(main.towns.size() == 1, "C, C: still one city")
	check(not main.toolbar._status.text.contains("Settle") and not main.toolbar._status.text.contains("settlement"), "and no Settlement line ('%s')" % main.toolbar._status.text)
	check(main.catalog.get_type("outpost").is_empty() and not main.toolbar.type_ids().has("outpost"), "no Outpost type, no Outpost button")
	check(main.village.quests.chain.all(func(q): return not str(q.goal).contains("found") and not str(q.goal).contains("outpost")), "no Settlement quest")
	check(main.village.tutorial.hints.all(func(h): return not str(h.text).contains("Settlement") and not str(h.text).contains("Outpost")), "no Settlement hint")
	# Step 7: no Settlement / several-cities wording anywhere a player can read it.
	var bad := RegEx.create_from_string("(?i)settle|outpost|every city|cities|in one city|press c\\b|city button")
	var hits: Array = []
	for f in DirAccess.get_files_at("res://data"):
		if f.ends_with(".json"):
			var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/" + f))
			if d is Dictionary:
				d.erase("info")   # the file's own note for developers (nested "info" texts are shown)
			_bad_strings(d, f, bad, hits)
	check(hits.is_empty(), "no data text speaks of Settlements, Outposts or several cities %s" % str(hits))
	# The live UI: every label, button and tooltip, with the shop, the People
	# panel, the pause menu and its Achievements page open.
	main.toolbar.open_shop()
	main.village.people_panel.open()
	main.toolbar.shop_button.mouse_entered.emit()
	await frames(1)
	var shop_tip: Array = main.toolbar._info_lines.get_children().map(func(l): return str(l.text))
	check(shop_tip.size() == 3 and not " ".join(shop_tip).to_lower().contains("city"), "the Shop button's tip: %s" % str(shop_tip))
	main.toolbar.shop_button.mouse_exited.emit()
	main.open_menu()
	main.village.achievements._refresh_page()
	await frames(1)
	var ui: Array = []
	_ui_text(main.get_tree().root, ui)
	var ui_hits: Array = ui.filter(func(t): return bad.search(t) != null)
	check(ui.size() > 100 and ui_hits.is_empty(), "%d UI texts, none of them about Settlements or several cities %s" % [ui.size(), str(ui_hits)])
	main.menu.close()
	main.village.people_panel.close()
	# A realm-wide quest unlock (quest 12) names the map, not "every city".
	main.show_message("", 0.0)
	main.village.shop.unlock(main.town, "manor", true)
	var line: String = main.toolbar._status.text
	check(line.begins_with("Manor unlocked in ") and not line.contains("city"), "the realm unlock line: '%s'" % line)
	main.free()


## Every string in `v` (a parsed json) that `bad` matches, as "file: text".
func _bad_strings(v, where: String, bad: RegEx, out: Array) -> void:
	if v is Dictionary:
		for k in v:
			_bad_strings(v[k], where, bad, out)
	elif v is Array:
		for x in v:
			_bad_strings(x, where, bad, out)
	elif v is String and bad.search(v) != null:
		out.append("%s: %s" % [where, v])


## The text of every Label, Button, LineEdit, RichTextLabel and tooltip under `n`.
func _ui_text(n: Node, out: Array) -> void:
	if n is Label or n is Button or n is LineEdit:
		if str(n.text) != "":
			out.append(str(n.text))
	elif n is RichTextLabel:
		out.append(n.get_parsed_text())
	if n is Control and n.tooltip_text != "":
		out.append(n.tooltip_text)
	for c in n.get_children():
		_ui_text(c, out)


func _test_no_village() -> void:
	print("without village mode nothing grows")
	var main: Node = await prep()
	place(main, "keep", Vector2i(22, 38))
	for c in main.caves.caves.map(func(x): return x.id):
		clear_cave(main, c)
	await frames(2)
	check(main.growth.level == 0 and main.model.bounds == Rect2i(0, 0, 48, 64), "every cave cleared, but the map stays 48 x 64")
	check(main.towns.size() == 1, "one city")
	main.free()
