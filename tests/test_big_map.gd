extends "res://tests/test_base.gd"
## The fully grown map (growing map chat, step 6): size 5 = 168 x 164 tiles
## from (-60, -50), reached like in a real game (village mode, the Keep at
## (22, 24), every cave of the land cleared, the land grows by itself, five
## times). Checked at that size:
##   - camera limits (set_cam, held keys, the last row just above the toolbar)
##   - the minimap: the same box (44 x 36 + 1 px border, Dusk B-uiclear), 164 / 36
##     tiles per pixel, every tile in exactly
##     one pixel, priority colours, a partial refresh equal to a full one, the
##     view rectangle, clicks and drags (real mouse events)
##   - villager, carrier and soldier paths over negative tiles
##   - the terrain chunks cover the land exactly once and the water layers
##     hold exactly the water tiles
##   - every incremental path grid (walkers.astar, army.astar,
##     army.foe_astar, every leash) equals a full rebuild: after the growths
##     (whose camps now only set their hall tiles), and after placements,
##     removals, a broken map object and a won camp
##   - raids: a revenge raid from a new-land cave carries its multiplier and
##     reaches its target over negative tiles; an Ironjaw party crosses
##     the big map
##   - 4x4 Storehouse piles on negative tiles
##   - Auto jobs (the People panel button) with every workplace on the new land
##   godot --headless --path . -s res://tests/test_big_map.gd

const PATH := "user://test_big_map.cfg"
const ACH_PATH := "user://test_big_map_achievements.json"   ## own file: test_achievements expects a fresh shared one
const Village := preload("res://scripts/village.gd")
const AchievementsScript := preload("res://scripts/achievements.gd")
const StoreYardsScript := preload("res://scripts/store_yards.gd")
const ArmyScript := preload("res://scripts/army.gd")
const LAND := Rect2i(-60, -50, 168, 164)
const DIRS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var main: Node
var cam_kept := true            ## the camera stayed where it was through every growth
var grow_msgs: Array = []       ## status line right after each growth
var base_storage := 0.0         ## the game's own base storage (the piles need real caps)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	AchievementsScript.file_override = ACH_PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ACH_PATH))
	Village.forced = 1
	main = await grown_main()
	_test_size()
	await _test_camera()
	await _test_minimap()
	_test_chunks()
	_test_grids_after_growth()
	await _test_paths()
	await _test_grids_after_changes()
	await _test_piles()
	await _test_auto_jobs()
	await _test_raids()
	main.free()
	Village.forced = -1
	AchievementsScript.file_override = ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ACH_PATH))
	finish("big map tests")


## A fresh village game grown 5 times like a real one: the Keep at (22, 24),
## then every cave of the land cleared, and the land grows by itself at the
## end of that frame (the real trigger), five times.
func grown_main() -> Node:
	var m: Node = await new_main()
	m.army.animate = false
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.research.set_process(false)
	# No storage caps (every placement calls update_caps(); a negative base
	# means no cap, as in tools/web_perf), and plenty of everything.
	base_storage = m.economy.base_storage
	m.economy.base_storage = -1.0
	m.economy.update_caps()
	for r in ["food", "wood", "stone", "gold"]:
		m.economy.resources.stock[r] = 5000.0
	m.economy.try_place(m.catalog.get_type("keep"), Vector2i(22, 24))
	m.camera.set_cam(Vector2i(232, 192))
	for k in 5:
		var before: Vector2i = m.camera.cam
		for id in m.caves.caves.filter(func(c): return not c.cleared).map(func(c): return str(c.id)):
			clear_cave(m, id)
		await frames(2)
		grow_msgs.append(str(m.toolbar._status.text))
		if m.camera.cam != before:
			cam_kept = false
	return m


func _test_size() -> void:
	print("five growths by the real trigger")
	check(main.growth.level == 5 and main.model.bounds == LAND, "level 5, the land is 168 x 164 from (-60, -50): %s" % main.model.bounds)
	check(main.caves.caves.size() == 24, "3 + 3 + 4 + 4 + 5 + 5 = 24 caves (%d)" % main.caves.caves.size())
	check(grow_msgs.size() == 5 and grow_msgs[4].contains("The land grows! (5/5)"), "the last growth said (5/5): '%s'" % (grow_msgs[4] if grow_msgs.size() == 5 else ""))
	check(cam_kept, "the camera stayed where it was through every growth")
	var land_camps: Array = main.town.camps.camps.filter(func(c): return c.has("mult"))
	check(land_camps.size() == 5, "one camp on each new land (%d)" % land_camps.size())


# --- Camera -----------------------------------------------------------------------

func _test_camera() -> void:
	print("camera limits at 168 x 164")
	var c: Camera2D = main.camera
	check(c.map_origin == LAND.position * 16 and c.map_size == LAND.size * 16, "map origin %s and size %s in world pixels" % [c.map_origin, c.map_size])
	check(c.min_cam() == Vector2i(-960, -800), "min cam = the land's top-left corner (%s)" % c.min_cam())
	check(c.max_cam() == Vector2i(1472, 1616), "max cam (%s)" % c.max_cam())
	check(c.max_cam().x + 256 == LAND.end.x * 16 and c.max_cam().y + 208 == LAND.end.y * 16,
		"at max cam the last column ends at the window's right edge and the last row just above the toolbar")
	c.set_cam(Vector2i(-100000, -100000))
	check(c.cam == c.min_cam(), "set_cam far up-left stops at the corner")
	c.set_cam(Vector2i(100000, 100000))
	check(c.cam == c.max_cam(), "set_cam far down-right stops at the corner")
	# Held keys scroll to the corners and stop there.
	c.set_cam(Vector2i(232, 192))
	key_event(KEY_LEFT, true)
	key_event(KEY_UP, true)
	await frames(1)
	c.step(40.0)
	check(c.cam == c.min_cam(), "Left + Up held: the camera reaches the top-left corner and stops (%s)" % c.cam)
	key_event(KEY_LEFT, false)
	key_event(KEY_UP, false)
	key_event(KEY_D, true)
	key_event(KEY_S, true)
	await frames(1)
	c.step(40.0)
	check(c.cam == c.max_cam(), "D + S held: the bottom-right corner (%s)" % c.cam)
	key_event(KEY_D, false)
	key_event(KEY_S, false)
	await frames(1)
	c.step(1.0)
	check(c.cam == c.max_cam(), "keys let go: it stays")
	c.set_cam(Vector2i(232, 192))


# --- Minimap ----------------------------------------------------------------------

func _test_minimap() -> void:
	print("minimap at 168 x 164")
	var mm: Control = main.hud.minimap
	await frames(2)
	check(mm.custom_minimum_size == Vector2(46, 38) and mm.size == Vector2(46, 38), "the minimap keeps its 46 x 38 box (44 x 36 + 1 px border, Dusk B-uiclear)")
	check(is_equal_approx(mm.tiles_per_px, 164.0 / 36.0), "164 / 36 tiles per pixel (%s)" % mm.tiles_per_px)
	check(mm._img.get_width() == 37 and mm._img.get_height() == 36 and mm._img_off == Vector2i(3, 0), "a 37 x 36 picture, 3 px in from the left of the box")
	var pw: int = mm._img.get_width()
	var ph: int = mm._img.get_height()
	var per_px := {}
	var ok := true
	for y in range(LAND.position.y, LAND.end.y):
		for x in range(LAND.position.x, LAND.end.x):
			var t := Vector2i(x, y)
			var p: Vector2i = mm.tile_px(t)
			if p.x < 0 or p.y < 0 or p.x >= pw or p.y >= ph or not mm._block(p).has_point(t):
				ok = false
			per_px[p] = int(per_px.get(p, 0)) + 1
	check(ok, "every tile maps to a pixel of the picture whose block holds it")
	var area := 0
	for py in ph:
		for px in pw:
			var b: Rect2i = mm._block(Vector2i(px, py))
			area += b.get_area()
			if not LAND.encloses(b):
				ok = false
	check(ok and per_px.size() == pw * ph and area == LAND.get_area(), "the %d pixel blocks tile the land exactly once (%d of %d tiles)" % [pw * ph, area, LAND.get_area()])
	check(mm.tile_px(LAND.position) == Vector2i.ZERO and mm.tile_px(LAND.end - Vector2i.ONE) == Vector2i(36, 35), "the land's corners are the picture's corners")
	check(mm.tile_px(Vector2i(22, 24)) == Vector2i(18, 16), "the Keep's tile is pixel (18, 16)")
	var round_trip := true
	var off := Vector2(mm.BORDER + mm._img_off.x, mm.BORDER + mm._img_off.y)
	for py in ph:
		for px in pw:
			var w: Vector2 = mm.local_to_world(Vector2(px, py) + off + Vector2(0.5, 0.5))
			if mm.tile_px(Vector2i((w / 16.0).floor())) != Vector2i(px, py):
				round_trip = false
	check(round_trip, "every pixel -> world point -> back to the same pixel")
	# Priority colours: the Keep, a building on negative tiles, a new-land cave.
	check(mm._pixel_color(mm.tile_px(Vector2i(22, 24))) == mm.C_KEEP, "the Keep's pixel shows the Keep")
	var far_cave: Dictionary = main.caves.caves[-1]
	var cave_col: Color = mm._pixel_color(mm.tile_px(far_cave.tile))
	check(cave_col == mm.C_CAVE or cave_col == mm.C_CAVE_CLEAR, "a cave of the 5th land shows in its pixel (%s at %s)" % [far_cave.id, far_cave.tile])
	var same := true
	for py in ph:
		for px in pw:
			if not mm._img.get_pixel(px, py).is_equal_approx(mm._pixel_color(Vector2i(px, py))):
				same = false
	check(same, "the picture holds those colours")
	# A House on negative tiles (straight into the model: no land bonus, so
	# the influence colours change only around it): only the part around it
	# is redrawn, and the result equals a whole new picture.
	var hs := free_spot(Vector2i(2, 2), Vector2i(-48, -40))
	check(main.model.place("house", hs, Vector2i(2, 2)) != GridModel.NO_BUILDING, "a House on negative tiles (%s)" % hs)
	check(mm._part.size != Vector2i.ZERO and not mm._dirty, "only part of the minimap is marked out of date (%s)" % mm._part)
	mm._process(0.0)
	var part_img: PackedByteArray = mm._img.get_data()
	check(mm._img.get_pixelv(mm.tile_px(hs)).is_equal_approx(mm.C_BUILDING), "its pixel shows a building")
	mm.mark_dirty()
	mm._process(0.0)
	check(mm._img.get_data() == part_img, "the partial refresh equals a full refresh")
	# The view rectangle.
	var c: Camera2D = main.camera
	c.set_cam(c.min_cam())
	check(mm.view_rect() == Rect2i(4, 1, 4, 3), "camera at the top-left: view rect %s" % mm.view_rect())
	c.set_cam(c.max_cam())
	var v: Rect2i = mm.view_rect()
	check(v == Rect2i(37, 34, 4, 3) and Rect2i(4, 1, pw, ph).encloses(v), "camera at the bottom-right: %s, inside the picture" % v)
	# Clicks and a drag with real mouse events.
	var at: Vector2 = mm.get_global_rect().position
	click(MOUSE_BUTTON_LEFT, at + off + Vector2(0.5, 0.5))
	await frames(1)
	c.ease_tick(1.0)   # D3: a minimap click eases over 0.25 s; let it land
	check(c.cam == c.min_cam(), "click on the top-left pixel: the camera goes to the land's corner (%s)" % c.cam)
	click(MOUSE_BUTTON_LEFT, at + off + Vector2(18.5, 16.5))
	await frames(1)
	c.ease_tick(1.0)   # D3: let the ease land
	check(c.cam == Vector2i(24 * 16 + 8 - 128, 25 * 16 + 8 - 104), "click on the Keep's pixel: the view is centred on the Keep (%s)" % c.cam)
	click(MOUSE_BUTTON_LEFT, at + off + Vector2(36.5, 35.5))
	await frames(1)
	c.ease_tick(1.0)   # D3: let the ease land
	check(c.cam == c.max_cam(), "click on the bottom-right pixel: the far corner (%s)" % c.cam)
	button(MOUSE_BUTTON_LEFT, at + off + Vector2(10.5, 10.5), true)
	drag_to(at + off + Vector2(30.5, 20.5))
	button(MOUSE_BUTTON_LEFT, at + off + Vector2(30.5, 20.5), false)
	await frames(1)
	var want: Vector2 = mm.local_to_world(off + Vector2(30.5, 20.5)) - Vector2(128, 104)
	check(c.cam == c.clamp_cam(Vector2i(want.round())), "a drag on the minimap takes the camera with it (%s)" % c.cam)
	check(mm._mark_at(LAND.position) == Vector2(4, 1) and mm._mark_at(LAND.end - Vector2i.ONE) == Vector2(40, 36), "unit marks at the land's corners stay inside the box")
	motion(Vector2(128, 120))   # away from the edges (no edge scrolling)
	c.set_cam(Vector2i(232, 192))


func drag_to(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e)


# --- Terrain chunks ---------------------------------------------------------------

func _test_chunks() -> void:
	print("terrain chunks and water layers at 168 x 164")
	var tv: Node2D = main.view.terrain
	var cover := {}
	var fits := true
	for key in tv._chunks:
		var ch = tv._chunks[key]
		if ch.rect != Rect2i(key * 16, Vector2i(16, 16)).intersection(LAND) or ch.rect.size == Vector2i.ZERO:
			fits = false
		for y in range(ch.rect.position.y, ch.rect.end.y):
			for x in range(ch.rect.position.x, ch.rect.end.x):
				cover[Vector2i(x, y)] = int(cover.get(Vector2i(x, y), 0)) + 1
	check(fits, "every chunk is its 16 x 16 cell of the chunk grid, cut to the land")
	check(tv.chunk_count() == 132, "11 x 12 = 132 chunks (%d)" % tv.chunk_count())
	check(cover.size() == LAND.get_area() and cover.values().all(func(n): return n == 1)
		and cover.keys().all(func(t): return LAND.has_point(t)), "the chunks cover the 27,552 tiles exactly once")
	check_water(tv, "after five growths")
	# A tile of the new land turns to water and back: its chunk's layer follows.
	var t := Vector2i(-58, -48)
	for y in range(-48, -30):
		if main.model.is_free(Vector2i(-58, y)) and main.model.terrain_at(Vector2i(-58, y)) == "":
			t = Vector2i(-58, y)
			break
	var ch = tv._chunks[tv.chunk_key(t)]
	main.model.set_terrain(t, "water")
	check(ch.water != null and ch.water.cells.has(t), "a new water tile at %s joins its chunk's water layer" % t)
	check_water(tv, "with that tile")
	main.model.set_terrain(t, "")
	check(ch.water == null or not ch.water.cells.has(t), "dry again: it leaves the layer")
	check_water(tv, "dry again")


## The water layers hold exactly the land's water tiles, each once, each in
## the layer of the chunk it lies in; chunks without water have no layer.
func check_water(tv: Node2D, when: String) -> void:
	var water := {}
	for y in range(LAND.position.y, LAND.end.y):
		for x in range(LAND.position.x, LAND.end.x):
			if main.model.terrain_at(Vector2i(x, y)) == "water":
				water[Vector2i(x, y)] = true
	var seen := {}
	var good := true
	var wet_chunks := 0
	for key in tv._chunks:
		var ch = tv._chunks[key]
		var has_water := false
		for y in range(ch.rect.position.y, ch.rect.end.y):
			for x in range(ch.rect.position.x, ch.rect.end.x):
				if water.has(Vector2i(x, y)):
					has_water = true
		if has_water != (ch.water != null):
			good = false
		if ch.water == null:
			continue
		wet_chunks += 1
		for c in ch.water.cells:
			if seen.has(c) or not ch.rect.has_point(c) or not water.has(c):
				good = false
			seen[c] = true
	check(water.size() > 0 and good and seen.size() == water.size(),
		"%s: the water layers hold exactly the %d water tiles, each once, in its own chunk" % [when, water.size()])
	check(tv.water_tile_count() == water.size() and tv.water_chunk_count() == wet_chunks,
		"%s: %d water chunks redraw on a water frame (of %d)" % [when, wet_chunks, tv.chunk_count()])


# --- Path grids: incremental == full rebuild ---------------------------------------

## Every tile of grid `g`'s region: solid or not (and, with `weights`, the
## weight of every open tile; a solid tile's weight is never used).
static func snap(g: AStarGrid2D, weights := false) -> Dictionary:
	var solid := PackedByteArray()
	var w := PackedFloat32Array()
	for y in range(g.region.position.y, g.region.end.y):
		for x in range(g.region.position.x, g.region.end.x):
			var c := Vector2i(x, y)
			var s := g.is_point_solid(c)
			solid.append(1 if s else 0)
			if weights:
				w.append(-1.0 if s else g.get_point_weight_scale(c))
	return {"region": g.region, "solid": solid, "w": w}


## Every path grid of the town as it is now.
func grids() -> Dictionary:
	var leashes := {}
	for id in main.army.leash:
		leashes[id] = snap(main.army.leash[id].astar)
	return {"walkers": snap(main.view.walkers.astar, true), "army": snap(main.army.astar),
		"foes": snap(main.army.foe_astar), "leash": leashes}


## Tiles that differ between two snaps of one grid (-1: other region).
static func diff(a: Dictionary, b: Dictionary) -> int:
	if a.region != b.region or a.solid.size() != b.solid.size():
		return -1
	var n := 0
	for i in a.solid.size():
		if a.solid[i] != b.solid[i] or (a.w.size() > i and not is_equal_approx(a.w[i], b.w[i])):
			n += 1
	return n


## The first tile that differs between two snaps of one grid (NO_TILE: none).
static func first_diff(a: Dictionary, b: Dictionary) -> Vector2i:
	var r: Rect2i = a.region
	for i in mini(a.solid.size(), b.solid.size()):
		if a.solid[i] != b.solid[i]:
			return r.position + Vector2i(i % r.size.x, i / r.size.x)
	return GridModel.NO_TILE


## The grids as they are equal the grids after a full rebuild of each.
func check_grids(when: String) -> void:
	var inc := grids()
	main.view.walkers._rebuild_grid()
	main.army.rebuild_nav_full()
	var full := grids()
	var land: Rect2i = main.model.bounds
	check(inc.walkers.region == land and inc.army.region == land and inc.foes.region == land, "%s: the villagers', soldiers' and foes' grids cover the land" % when)
	check(diff(inc.walkers, full.walkers) == 0, "%s: walkers.astar equals a full rebuild (%d tiles differ)" % [when, diff(inc.walkers, full.walkers)])
	check(diff(inc.army, full.army) == 0, "%s: army.astar equals a full rebuild (%d tiles differ)" % [when, diff(inc.army, full.army)])
	check(diff(inc.foes, full.foes) == 0, "%s: army.foe_astar equals a full rebuild (%d tiles differ)" % [when, diff(inc.foes, full.foes)])
	var bad: Array = []
	for id in full.leash:
		if not inc.leash.has(id) or diff(inc.leash[id], full.leash[id]) != 0:
			var t := first_diff(inc.leash[id], full.leash[id]) if inc.leash.has(id) else GridModel.NO_TILE
			var b: int = main.model.building_at(t) if t != GridModel.NO_TILE else GridModel.NO_BUILDING
			bad.append("%s at %s (%s)" % [id, t, main.model.get_building(b).get("type", "-") if b != GridModel.NO_BUILDING else "-"])
	check(inc.leash.size() == full.leash.size() and bad.is_empty(),
		"%s: all %d leash grids equal a full rebuild (differ: %s)" % [when, full.leash.size(), str(bad)])


func _test_grids_after_growth() -> void:
	print("path grids after five growths (camp halls set only their tiles)")
	check(main.army.leash.size() >= 24 + 5, "a leash for every uncleared cave and every camp (%d)" % main.army.leash.size())
	check_grids("after the growths")


func _test_grids_after_changes() -> void:
	print("path grids after places, removals, a broken object and a won camp")
	main.territory.bonus = 120.0
	main.territory._dirty = true
	var placed := {}
	for p in [["house", Vector2i(-30, -20)], ["road", Vector2i(-30, -16)], ["wall", Vector2i(-26, -16)],
			["storehouse", Vector2i(-20, -30)], ["house", Vector2i(-2, 12)], ["road", Vector2i(-1, 20)], ["farm", Vector2i(70, 60)]]:
		var at := spot(p[0], p[1])
		var why: String = main.economy.try_place(main.catalog.get_type(p[0]), at)
		check(why == "", "placed a %s at %s (%s)" % [p[0], at, why])
		placed[p[0] + str(at)] = at
	main.territory.bonus = 0.0
	main.territory._dirty = true
	# A Gate (walkable for soldiers, solid for raiders) on negative tiles; the
	# tech is not studied here, so straight into the model.
	var gate_at := spot("road", Vector2i(-24, -16))
	var gate_id: int = main.model.place("gate", gate_at, Vector2i.ONE)
	check(gate_id != GridModel.NO_BUILDING, "a Gate at %s" % gate_at)
	check(main.army.walkable(gate_at) and main.army.grid_ok(main.army.astar, gate_at) and not main.army.grid_ok(main.army.foe_astar, gate_at),
		"the Gate: open for soldiers, solid for raiders")
	# Buildings inside a leash of the 5th land (the rules keep players out; the grids must follow anyway).
	var cave: Dictionary = main.caves.caves[-1]
	var in_leash := Vector2i(cave.tile) + Vector2i(3, 0)
	for d in range(0, 6):
		if main.model.is_free(Vector2i(cave.tile) + Vector2i(3, d)):
			in_leash = Vector2i(cave.tile) + Vector2i(3, d)
			break
	var leash_house: int = main.model.place("road", in_leash, Vector2i.ONE)
	var leash_wall: int = main.model.place("wall", in_leash + Vector2i(0, 1), Vector2i.ONE)
	check(leash_house != GridModel.NO_BUILDING or leash_wall != GridModel.NO_BUILDING, "a Road and a Wall inside %s's leash" % cave.id)
	check_grids("after placements")
	# Removals: the House, the Road, the Gate, the Wall in the leash.
	var gone := 0
	for key in placed:
		if key.begins_with("house") or key.begins_with("road"):
			if main.economy.try_remove(placed[key]) == "":
				gone += 1
	main.model.remove_at(gate_at)
	main.model.remove_at(in_leash + Vector2i(0, 1))
	check(gone == 4 and main.model.building_at(gate_at) == GridModel.NO_BUILDING, "4 buildings removed by the player, the Gate and the leash Wall taken out")
	check_grids("after removals")
	# A map object of the new land broken by soldiers.
	var objs: Array = main.map_objects.objects.filter(func(o): return not o.broken and (o.tile.x < 0 or o.tile.y < 0))
	check(not objs.is_empty(), "the new land has map objects (%d unbroken on negative tiles)" % objs.size())
	if not objs.is_empty():
		var o: Dictionary = objs[0]
		main.army.kill(main.army.get_unit(o.uid))
		check(o.broken and main.model.terrain_at(o.tile) == "" and main.army.walkable(o.tile), "the object at %s broke: its tile is open" % o.tile)
	check_grids("after a broken map object")
	# A camp of the new land won: every guard dead, the hall becomes yours.
	var camps: Array = main.town.camps.camps.filter(func(c): return c.has("mult") and not c.won)
	check(not camps.is_empty(), "an unwon camp of the new land")
	if not camps.is_empty():
		var camp: Dictionary = camps[0]
		for g in main.town.camps.guards(camp).duplicate():
			main.army.kill(g)
		check(camp.won and main.model.building_at(camp.origin) != GridModel.NO_BUILDING, "camp %s won: its hall is a building at %s" % [camp.id, camp.origin])
		check(not main.army.leash.has(main.town.camps.leash_id(camp)), "its leash is gone")
	check_grids("after a won camp")


# --- Paths over negative tiles -------------------------------------------------------

## A path is a chain of neighbouring tiles (4 directions), every tile walkable
## in grid `g`, from `a` to `b`.
func chain_ok(path: Array, a: Vector2i, b: Vector2i, g: AStarGrid2D) -> bool:
	if path.is_empty() or path[0] != a or path[-1] != b:
		return false
	for i in path.size():
		if not g.is_in_boundsv(path[i]) or g.is_point_solid(path[i]):
			return false
		if i > 0 and not DIRS.has(path[i] - path[i - 1]):
			return false
	return true


static func negative(path: Array) -> int:
	return path.filter(func(t): return t.x < 0 or t.y < 0).size()


func _test_paths() -> void:
	print("villager, carrier and soldier paths over negative tiles")
	var wk: Node2D = main.view.walkers
	main.territory.bonus = 120.0
	main.territory._dirty = true
	var home_at := spot("house", Vector2i(-44, -36))
	main.economy.try_place(main.catalog.get_type("house"), home_at)
	var farm_at := spot("farm", home_at + Vector2i(6, 0))
	main.economy.try_place(main.catalog.get_type("farm"), farm_at)
	var store_at := spot("storehouse", Vector2i(-40, -24))
	main.economy.try_place(main.catalog.get_type("storehouse"), store_at)
	var cutter_at := spot("woodcutter", store_at + Vector2i(6, 1))
	main.economy.try_place(main.catalog.get_type("woodcutter"), cutter_at)
	main.territory.bonus = 0.0
	main.territory._dirty = true
	var home: int = main.model.building_at(home_at)
	var farm: int = main.model.building_at(farm_at)
	var store: int = main.model.building_at(store_at)
	var cutter: int = main.model.building_at(cutter_at)
	check(home > 0 and farm > 0 and store > 0 and cutter > 0, "House %s, Farm %s, 4x4 Storehouse %s, Woodcutter %s on the new land" % [home_at, farm_at, store_at, cutter_at])
	var e: Economy = main.economy
	e.jobs.pool = maxi(e.jobs.pool, e.jobs.employed() + 4)
	check(e.jobs.add("farmer") and e.jobs.add("woodcutter"), "a Farmer and a Woodcutter go to work")
	await frames(1)
	# Villagers
	var ws: Array = wk.walkers.filter(func(w): return w.work == farm)
	check(ws.size() == 1, "one villager walks to the Farm")
	if ws.size() == 1:
		var p: Array = ws[0].path
		check(chain_ok(p, p[0], p[-1], wk.astar) and negative(p) == p.size(), "the villager's path: %d neighbouring open tiles, all negative" % p.size())
		check(main.model.get_building(ws[0].home).origin.x < 0, "from a House on the new land")
	var a := open_tile(Vector2i(24, 25))
	var b := open_tile(Vector2i(-55, -45))
	var long: Array = wk.path_between(a, b)
	check(chain_ok(long, a, b, wk.astar) and negative(long) > 60, "a villager path from the old town to the far corner: %d tiles, %d of them negative" % [long.size(), negative(long)])
	# Carriers
	var cr: Node2D = main.view.carriers
	var cs: Array = cr.carriers.filter(func(c): return c.src == cutter)
	check(cs.size() == 1 and cs[0].depot == store, "a carrier brings logs from the Woodcutter to the 4x4 Storehouse")
	if cs.size() == 1:
		var p2: Array = cs[0].path
		check(chain_ok(p2, wk.door_of(cutter, Vector2(store_at) + Vector2(2, 2)), wk.door_of(store, Vector2(cutter_at) + Vector2(0.5, 0.5)), wk.astar) and negative(p2) == p2.size(),
			"its route: door to door, %d neighbouring open tiles, all negative" % p2.size())
		var c: Dictionary = cs[0]
		e.buffers[cutter] = 100.0   # real carrying: the carrier leaves only with a load from the buffer
		var outside := true
		var back := false
		for i in 3000:
			cr.step(c, 0.05)
			if c.back:
				back = true
			if cr.is_outside(c) and not wk.is_walkable(Vector2i((c.pos / 16.0).floor())):
				outside = false
			if back and not c.back:
				break
		check(back and outside, "it walks there, drops the log and turns back, never on a solid tile")
	# Soldiers (the camps don't check for intruders meanwhile: a guard fight
	# on the way is not what this checks)
	var ar: Node2D = main.army
	main.town.camps.set_process(false)
	var u: Dictionary = ar.spawn("melee", a)
	var goal := b
	var path: Array = ar.path_for(u, goal)
	check(not path.is_empty() and path[-1] == goal and path.all(func(t): return ar.grid_ok(ar.astar, t)), "a soldier's path from %s to %s: %d open tiles" % [a, goal, path.size()])
	# (any path to b crosses the |b.x| columns west of x = 0 and the |b.y| rows north of y = 0)
	check(negative(path) >= maxi(-b.x, -b.y), "%d of them on negative tiles (at least %d)" % [negative(path), maxi(-b.x, -b.y)])
	ar.order_move([u], goal)
	var solid_step := false
	for i in 6000:
		ar.step(0.05)
		if not ar.grid_ok(ar.astar, ar.tile_of(u)):
			solid_step = true
		if ar.tile_of(u) == goal and not ar.is_moving(u):
			break
	check(ar.tile_of(u) == goal and not solid_step, "the soldier walks there, never on a solid tile (%s)" % ar.tile_of(u))
	var foe_path: Array = ar.foe_astar.get_id_path(goal, a)
	check(not foe_path.is_empty() and foe_path[-1] == a and foe_path.all(func(t): return ar.grid_ok(ar.foe_astar, t)) and negative(foe_path) >= maxi(-b.x, -b.y),
		"raiders' grid: a path back from the corner too (%d open tiles, %d negative)" % [foe_path.size(), negative(foe_path)])
	ar.remove_unit(u)
	main.town.camps.set_process(true)


# --- 4x4 Storehouse piles ---------------------------------------------------------------

func _test_piles() -> void:
	print("4x4 Storehouse piles on negative tiles")
	for id in main.model.get_all_buildings().keys():
		var info: Dictionary = main.model.get_building(id)
		if main.catalog.get_type(str(info.type)).has("storage"):   # the Storehouses (one yard for this check)
			main.model.remove_at(info.origin)
	main.territory.bonus = 120.0
	main.territory._dirty = true
	var at := spot("storehouse", Vector2i(-52, -10))
	check(main.economy.try_place(main.catalog.get_type("storehouse"), at) == "", "a 4x4 Storehouse at %s" % at)
	main.territory.bonus = 0.0
	main.territory._dirty = true
	var id: int = main.model.building_at(at)
	main.economy.base_storage = base_storage
	main.economy.update_caps()
	main.economy.resources.stock["food"] = 300.0
	main.economy.resources.stock["wood"] = 250.0
	main.economy.resources.stock["stone"] = 100.0
	main.economy.resources.stock["gold"] = 101.0
	var piles: Array = main.view.yard_piles()
	var by_res := {}
	for p in piles:
		by_res[p.res] = p
	check(piles.size() == 3 and piles.all(func(p): return p.id == id), "three piles, all in that yard (%s)" % str(piles.map(func(p): return [p.res, p.step])))
	check(by_res.has("food") and by_res.food.step == 5 and by_res.has("wood") and by_res.wood.step == 4 and by_res.has("gold") and by_res.gold.step == 1 and not by_res.has("stone"),
		"Food full (5), Wood 150 of 200 (4), Gold 1 unit (1), Stone at the base: no pile")
	var yard := Rect2(Vector2(at * 16), Vector2(64, 64))
	var placed_ok := true
	for p in piles:
		var k: int = ["food", "wood", "stone", "gold"].find(p.res)
		if p.at != Vector2(at * 16) + Vector2(StoreYardsScript.PAD_X[k] + StoreYardsScript.PILE_DX, StoreYardsScript.PILE_Y[k]) or not yard.encloses(Rect2(p.at, Vector2(15, 17))):
			placed_ok = false
	check(placed_ok and piles.all(func(p): return p.at.x < 0), "each pile on its pallet at negative world pixels, inside the 64 x 64 yard")
	main.view.queue_redraw()
	await frames(2)
	# The redraw itself is the check: a bad pile rect or a missing sprite
	# raises a SCRIPT ERROR and the suite fails. Headless has no pixels to read.
	main.economy.base_storage = -1.0
	main.economy.update_caps()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 5000.0


# --- Auto jobs ----------------------------------------------------------------------

func _test_auto_jobs() -> void:
	print("Auto jobs with every workplace on the new land")
	var e: Economy = main.economy
	for job in e.jobs.ids():
		e.jobs.set_count(job, 0)
	main.territory.bonus = 120.0
	main.territory._dirty = true
	var at := spot("quarry", Vector2i(-50, 20))
	main.economy.try_place(main.catalog.get_type("quarry"), at)
	var cutter_at := spot("woodcutter", Vector2i(-48, -10) + Vector2i(5, 0))
	main.economy.try_place(main.catalog.get_type("woodcutter"), cutter_at)
	main.territory.bonus = 0.0
	main.territory._dirty = true
	var producers: Array = []
	for id in main.model.get_all_buildings().keys():
		if int(main.catalog.get_type(str(main.model.get_building(id).type)).get("workers", 0)) > 0:
			producers.append(id)
	check(producers.size() >= 4 and producers.all(func(id): return new_land(id)), "every workplace stands on the new land (%d)" % producers.size())
	e.jobs.pool = 6
	await frames(1)
	var idle_before: int = e.jobs.idle()
	var panel = main.village.people_panel
	panel.open()
	await frames(3)
	click_control(panel.auto_button)
	await frames(3)
	var gave: bool = idle_before == 6 and e.jobs.employed() > 0 and e.jobs.idle() < idle_before
	check(gave, "the Auto button gave jobs: %d employed, %d idle (\"%s\")" % [e.jobs.employed(), e.jobs.idle(), panel._flash])
	if not gave:
		print(e.jobs.auto.explain(e))
		for id in producers:
			print("  ", main.model.get_building(id).type, " at ", main.model.get_building(id).origin, " active ", e.is_active(id))
	var filled: Array = producers.filter(func(id): return e.jobs.filled(id) > 0)
	check(not filled.is_empty(), "%d workplaces on the new land got workers" % filled.size())
	var wk: Node2D = main.view.walkers
	var ws: Array = wk.walkers
	check(not ws.is_empty() and ws.all(func(w): return new_land(w.work) and chain_ok(w.path, w.path[0], w.path[-1], wk.astar)),
		"%d villagers walk to them over open tiles" % ws.size())
	panel.close()
	await frames(1)


# --- Raids ---------------------------------------------------------------------------

func _test_raids() -> void:
	print("raids at 168 x 164")
	main.set_process(false)
	main.dungeons.set_process(false)
	# A cave of the 5th land (x2.0): cleared, a run into its dungeon fails.
	var caves5: Array = main.caves.caves.filter(func(c): return is_equal_approx(float(c.get("mult", 1.0)), 2.0))
	var cave: Dictionary = caves5[0]
	clear_cave(main, str(cave.id))
	await frames(2)
	check(main.growth.level == 5, "clearing a cave of the 5th land grows nothing more")
	var mouth: Vector2i = main.dungeons.mouth_of(cave)
	main.territory.bonus = 120.0
	main.territory._dirty = true
	var near := spot("house", mouth + (Vector2i(6, 0) if cave.tile.x < 22 else Vector2i(-7, 0)))
	check(main.economy.try_place(main.catalog.get_type("house"), near) == "", "a House near %s's mouth at %s" % [cave.id, near])
	main.territory.bonus = 0.0
	main.territory._dirty = true
	var house: int = main.model.building_at(near)
	check(main.raids.pick_target(cave) == house, "raiders from %s would go for that House" % cave.id)
	var start: Vector2i = main.army.free_tiles_near(mouth, 1, [], null, 600, true)[0]
	var soldier: Dictionary = main.army.spawn("melee", start, {"party": 77})
	main.dungeons._go_down(soldier, cave)
	var w: Node2D = main.dungeons.worlds.get(str(cave.id))
	check(w != null and w.run_active, "a soldier goes down into %s's dungeon" % cave.id)
	if w == null:
		return
	check(is_equal_approx(w.army.enemy_scale, main.army.enemy_scale * 2.0), "its dungeon is x2.0 (%s)" % w.army.enemy_scale)
	w.army.kill(w.army.get_unit(soldier.uid))
	check(main.raids.pending.size() == 1, "the run failed: a raid counts down")
	main.raids.tick(main.raids.delay + 0.1)
	var rs: Array = main.raids.raiders().filter(func(u): return str(u.raid_cave) == str(cave.id))
	check(rs.size() == main.raids.count, "%d raiders climb out of %s" % [rs.size(), cave.id])
	var scaled_ok := true
	for u in rs:
		var def: Dictionary = main.army.defs[u.kind]
		if not is_equal_approx(float(u.get("mult", 1.0)), 2.0) or u.max_hp != main.army.scaled(int(def.hp), main.army.enemy_scale * 2.0) \
				or main.army.damage_of(u) != main.army.scaled(int(def.damage), main.army.enemy_scale * 2.0):
			scaled_ok = false
	check(scaled_ok, "each carries the cave's x2.0: HP and damage x2.0 on top of the difficulty (%s)" % str(rs.map(func(u): return [u.kind, u.max_hp])))
	check(rs.all(func(u): return int(u.raid) == house), "all go for the House")
	var hit := false
	var on_solid := false
	var hp0: int = main.building_hp.hp_of(house)
	for i in 1200:
		main.raids.tick(0.05)
		main.army.step(0.05)
		main.building_hp.tick(0.05)
		for u in main.raids.raiders():
			if not main.army.grid_ok(main.army.foe_astar, main.army.tile_of(u)):
				on_solid = true
		if main.model.building_at(near) != house or main.building_hp.hp_of(house) < hp0:
			hit = true
			break
	check(hit, "they reach the House over the new land and hit it")
	check(not on_solid, "no raider ever stood on a solid tile")
	# The Ironjaw Clan (the Black Crag on the first map) sends a party across the big map.
	if main.raids.hostile.is_empty():
		check(false, "the Ironjaw data is loaded")
		return
	var sent: bool = main.raids.send_faction_party()
	var party: Array = main.raids.raiders().filter(func(u): return str(u.raid_cave) == str(main.caves.raid_source.id))
	check(sent and not party.is_empty(), "an Ironjaw party climbs out of the Black Crag (%d)" % party.size())
	if party.is_empty():
		return
	# (it may win or lose its fight at the end: the closest any of it came counts)
	# Closeness is to the building's footprint (Army.building_distance), not its
	# origin corner: the side band is 6 tiles out, so a party can climb out two
	# tiles from a House at the edge of the built land, walk to its wall and be
	# in reach (1.5 tiles = 24 px) having closed under 32 px on the corner (a
	# 2x2 House's nearest tile centre is 11 px from its corner: 41 -> 11 px).
	# Being in reach IS reaching the target; otherwise it must close 32 px.
	var p0: Dictionary = party[0]
	var b_id := int(p0.raid)
	var tinfo: Dictionary = main.model.get_building(b_id)
	var reach: float = main.army.building_range_of(p0) * 16.0
	var d0: float = ArmyScript.building_distance(p0.pos, tinfo)
	var best := d0
	var fell := false
	for i in 400:
		main.army.step(0.05)
		tinfo = main.model.get_building(b_id)
		if tinfo.is_empty():
			fell = true
			break
		for u in party:
			if main.army.is_alive(u.uid):
				best = minf(best, ArmyScript.building_distance(u.pos, tinfo))
	check(fell or best <= reach or best < d0 - 32.0,
		"it marches on its target (%s %d: %.0f px from its edge, came within %.0f px; reach %.0f px%s)" % [str(tinfo.get("type", "?")), b_id, d0, best, reach, ", it fell" if fell else ""])

	# Close-spawn fixture: a fresh 2x2 House, an orc set down 2-3 tiles from
	# its top-left corner with the House as its target (the gate's flake: the
	# side band put a raider's target 41 px from its origin corner). It walks to
	# the wall and hits it, and the march measure above passes this close spawn.
	main.territory.bonus = 120.0
	main.territory._dirty = true
	var c_at := spot("house", Vector2i(-46, -34))
	var placed_ok: bool = c_at != GridModel.NO_TILE and main.economy.try_place(main.catalog.get_type("house"), c_at) == ""
	main.territory.bonus = 0.0
	main.territory._dirty = true
	var c_house: int = main.model.building_at(c_at) if placed_ok else GridModel.NO_BUILDING
	var c_info: Dictionary = main.model.get_building(c_house) if c_house != GridModel.NO_BUILDING else {}
	var c_start := GridModel.NO_TILE
	if c_house != GridModel.NO_BUILDING:
		for t in main.army.free_tiles_near(c_at - Vector2i(2, 2), 1, [], null, 600, true):
			if ArmyScript.building_distance((Vector2(t) + Vector2(0.5, 0.5)) * 16.0, c_info) >= 32.0:
				c_start = t
				break
	check(c_house != GridModel.NO_BUILDING and c_start != GridModel.NO_TILE,
		"fixture: a House at %s with an orc set down 2-3 tiles from its corner (%s)" % [c_at, c_start])
	if c_house != GridModel.NO_BUILDING and c_start != GridModel.NO_TILE:
		var hp_c: int = main.building_hp.hp_of(c_house)
		var co: Dictionary = main.army.spawn("orc", c_start, {"raid": c_house, "raid_home": c_start,
			"raid_cave": str(main.caves.raid_source.id), "raid_state": "march", "raid_stuck": 0.0, "order": "raid"})
		var c_reach: float = main.army.building_range_of(co) * 16.0
		var corner0: float = co.pos.distance_to(Vector2(c_at) * 16.0)
		var corner_best := corner0
		var edge_best: float = ArmyScript.building_distance(co.pos, c_info)
		for i in 400:
			main.army.step(0.05)
			if not main.army.is_alive(co.uid) or main.model.get_building(c_house).is_empty():
				break
			corner_best = minf(corner_best, co.pos.distance_to(Vector2(c_at) * 16.0))
			edge_best = minf(edge_best, ArmyScript.building_distance(co.pos, c_info))
			if main.building_hp.hp_of(c_house) < hp_c:
				break
		check(main.building_hp.hp_of(c_house) < hp_c or edge_best <= c_reach,
			"a party raider set down 2-3 tiles from its House walks to it and hits it (corner %.0f -> %.0f px, edge %.0f px)" % [corner0, corner_best, edge_best])
		check(edge_best <= c_reach or corner_best <= corner0 - 32.0,
			"the march measure passes this close spawn (corner closed %.0f px, edge %.0f px, reach %.0f px)" % [corner0 - corner_best, edge_best, c_reach])


# --- Helpers ---------------------------------------------------------------------------

## True when building `id` stands wholly outside the first map (0..47, 0..63).
func new_land(id: int) -> bool:
	var info: Dictionary = main.model.get_building(id)
	return not info.is_empty() and not Rect2i(0, 0, 48, 64).intersects(Rect2i(info.origin, info.size))


## The open tile nearest `near` (walkable for villagers and soldiers).
func open_tile(near: Vector2i) -> Vector2i:
	for r in 30:
		for y in range(near.y - r, near.y + r + 1):
			for x in range(near.x - r, near.x + r + 1):
				var c := Vector2i(x, y)
				if maxi(absi(x - near.x), absi(y - near.y)) == r and main.view.walkers.is_walkable(c) \
						and main.army.grid_ok(main.army.astar, c) and main.army.claimed_by(c) == 0:
					return c
	return GridModel.NO_TILE


## Free model tiles for a building of `size` nearest `near`, with a free
## ring of 1 around it (no terrain, no building).
func free_spot(size: Vector2i, near: Vector2i) -> Vector2i:
	for r in 30:
		for y in range(near.y - r, near.y + r + 1):
			for x in range(near.x - r, near.x + r + 1):
				var c := Vector2i(x, y)
				if maxi(absi(x - near.x), absi(y - near.y)) != r:
					continue
				var ok := true
				for t in main.model.footprint(c - Vector2i.ONE, size + Vector2i(2, 2)):
					if not main.model.is_free(t):
						ok = false
						break
				if ok:
					return c
	return GridModel.NO_TILE


## The free origin for `type` nearest `near` (rings outward) that the economy
## allows (the test sets the land bonus while it builds).
func spot(type: String, near: Vector2i, max_r := 40) -> Vector2i:
	var t: Dictionary = main.catalog.get_type(type)
	for r in max_r:
		for y in range(near.y - r, near.y + r + 1):
			for x in range(near.x - r, near.x + r + 1):
				if maxi(absi(x - near.x), absi(y - near.y)) != r:
					continue
				if main.economy.check_place(t, Vector2i(x, y)) == "":
					return Vector2i(x, y)
	return GridModel.NO_TILE
