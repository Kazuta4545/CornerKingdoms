extends "res://tests/test_base.gd"
## Obstacles and anchored walls (ALIVE stage 6).
##  - The maps (data/maps/*.json): Glacier Teeth and Ashfall Caldera have a
##    ridge line between the caves and the town with a few narrow passes (every
##    pass at least 2 tiles wide, so trees, kept 2 tiles apart, never close one);
##    Meadow stays open with a few outcrops.
##  - A wall run dragged with an end within 2 tiles of rock or water (straight
##    on from that end) is carried on to it on release: the gap fills with the
##    same wall, paid as usual, and the line seals (A* finds no path). Further
##    than 2, a building in the gap, a Gate or a short purse: no change.
##  - A wall section beside rock or water joins it in the art (its mask has
##    that side), and faint anchor marks show on the tiles beside rock and
##    water while a wall tool is in hand.
##   godot --headless --path . -s res://tests/test_wall_anchor.gd

const Village := preload("res://scripts/village.gd")
const Anchor := preload("res://scripts/wall_anchor.gd")
const W := 48
const H := 64
const PATH := "user://test_wall_anchor.cfg"

var m: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	_test_map_shapes()
	Village.forced = 1
	MapCatalog.pending_new = "glacier_teeth"
	m = await new_main()
	_prep()
	await _test_seal()
	await _test_no_extension()
	_test_art()
	await _test_marks()
	m.queue_free()
	await frames(2)
	MapCatalog.pending_new = ""
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("wall anchor tests")


func _prep() -> void:
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.research.set_process(false)
	m.dungeons.set_process(false)
	m.territory.bonus = 60.0
	m.economy.base_storage = -1.0
	for r in m.economy.resources.ids:
		m.economy.resources.caps.erase(r)
		m.economy.resources.stock[r] = 5000.0
	for id in ["stone_walls"]:
		for n in m.research.tech(id).get("needs", []):
			m.research.complete(str(n))
		m.research.complete(id)
	var st: Array = m.map_data.get("start_camera_tile", [24, 40])
	var keep_at := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	check(m.economy.try_place(m.catalog.get_type("keep"), keep_at) == "", "the Keep at the start %s" % keep_at)


# --- The maps ---------------------------------------------------------------------

## Open tiles of row `y` from the map's lakes and obstacles (caves are further north).
func _row(d: Dictionary, y: int) -> Array:
	var open := []
	for x in W:
		var solid := false
		for key in ["water", "obstacles"]:
			for r in d.get(key, []):
				if x >= int(r[0]) and x < int(r[0]) + int(r[2]) and y >= int(r[1]) and y < int(r[1]) + int(r[3]):
					solid = true
		open.append(not solid)
	return open


## [start, width] of each run of open tiles in a row.
func _runs(open: Array) -> Array:
	var out := []
	var x := 0
	while x < open.size():
		if open[x]:
			var s := x
			while x < open.size() and open[x]:
				x += 1
			out.append([s, x - s])
		else:
			x += 1
	return out


func _test_map_shapes() -> void:
	print("the maps: ridges with narrow passes on the ice and the ash; meadow stays open")
	for id in ["glacier_teeth", "ashfall_caldera"]:
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/%s.json" % id))
		var best_y := -1
		var best := 99
		for y in range(24, 36):
			var n := _row(d, y).count(true)
			if n < best:
				best = n
				best_y = y
		var runs := _runs(_row(d, best_y))
		var narrow := runs.filter(func(r): return int(r[1]) < 2)
		check(best <= 14, "%s: the ridge line (row %d) leaves %d open tiles of 48" % [id, best_y, best])
		check(runs.size() >= 2 and runs.size() <= 4, "%s: %d passes through it %s" % [id, runs.size(), str(runs)])
		check(narrow.is_empty(), "%s: every pass at least 2 tiles wide %s" % [id, str(runs)])
	var md = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/meadow.json"))
	check(md.obstacles.size() >= 3, "meadow: a few outcrops (%d)" % md.obstacles.size())
	var tight := []
	for y in range(7, 37):
		var n := _row(md, y).count(true)
		if n < 30:
			tight.append("%d: %d" % [y, n])
	check(tight.is_empty(), "meadow stays open: every row keeps 30+ open tiles %s" % str(tight))


# --- Anchoring --------------------------------------------------------------------

## The window point over the middle of tile `c`.
func _screen(c: Vector2i) -> Vector2:
	return m.view.get_global_transform_with_canvas() * (Vector2(c * 16) + Vector2(8, 8))


## A real drag with the wall tool across `cells` (press, moves, release).
func _drag(type_id: String, cells: Array) -> void:
	m.view.select_type(m.catalog.get_type(type_id))
	motion(_screen(cells[0]))
	button(MOUSE_BUTTON_LEFT, _screen(cells[0]), true)
	for c in cells.slice(1):
		motion(_screen(c))
	button(MOUSE_BUTTON_LEFT, _screen(cells[-1]), false)
	await frames(2)
	m.view.select_type({})


func _is_wall(c: Vector2i, type_id := "wall") -> bool:
	var id: int = m.model.building_at(c)
	return id != GridModel.NO_BUILDING and str(m.model.get_building(id).type) == type_id


## Opens of the ridge row: the runs of free tiles.
func _ridge_row() -> int:
	var best_y := -1
	var best := 99
	for y in range(24, 36):
		var n := 0
		for x in W:
			if m.model.terrain_at(Vector2i(x, y)) == "":
				n += 1
		if n < best:
			best = n
			best_y = y
	return best_y


func _path(a: Vector2i, b: Vector2i) -> bool:
	return not m.army.foe_astar.get_id_path(a, b).is_empty()


func _test_seal() -> void:
	print("a wall run one tile short of the rock is carried on to it and seals")
	var y := _ridge_row()
	var runs := []
	var x := 0
	while x < W:
		if m.model.terrain_at(Vector2i(x, y)) == "":
			var s := x
			while x < W and m.model.terrain_at(Vector2i(x, y)) == "":
				x += 1
			runs.append([s, x - s])
		else:
			x += 1
	check(runs.size() >= 2, "row %d has its passes %s" % [y, str(runs)])
	var pass_run: Array = []   # the widest pass: dragged by hand, one tile short
	for r in runs:
		if pass_run.is_empty() or int(r[1]) > int(pass_run[1]):
			pass_run = r
	check(int(pass_run[1]) >= 3, "a pass at least 3 wide to drag across (%s)" % str(pass_run))
	m.camera.jump_to(Vector2(int(pass_run[0]) * 16 + 32, y * 16))
	await frames(2)
	for r in runs:   # the other passes walled shut first
		if r == pass_run:
			continue
		for i in int(r[1]):
			var why: String = m.economy.try_place(m.catalog.get_type("wall"), Vector2i(int(r[0]) + i, y))
			check(why == "", "wall the other pass at %d (%s)" % [int(r[0]) + i, why])
	var north := Vector2i(int(pass_run[0]) + 1, y - 3)
	var south := Vector2i(int(pass_run[0]) + 1, y + 4)
	while m.model.terrain_at(north) != "":
		north.y -= 1
	while m.model.terrain_at(south) != "":
		south.y += 1
	check(_path(north, south), "before: raiders have a way through the pass")
	# Drag from the pass's far end toward the rock at its start, stopping one tile short.
	var start := int(pass_run[0])
	var cells := []
	for i in range(int(pass_run[1]) - 1, 0, -1):
		cells.append(Vector2i(start + i, y))
	var wood: float = m.economy.resources.get_amount("wood")
	await _drag("wall", cells)
	var gap := Vector2i(start, y)
	check(m.model.terrain_at(gap + Vector2i.LEFT) == "rock" or m.model.terrain_at(gap + Vector2i.LEFT) == "water",
		"the tile beyond the gap is rock or water (%s)" % m.model.terrain_at(gap + Vector2i.LEFT))
	check(_is_wall(gap), "the gap at %s is walled on release" % gap)
	check(is_equal_approx(m.economy.resources.get_amount("wood"), wood - 5.0 * float(cells.size() + 1)),
		"every section paid, the carried-on one too")
	check(not _path(north, south), "after: A* finds no path through the line")
	m.army.rebuild_nav()
	check(not _path(north, south), "after a full nav rebuild: still sealed")


func _test_no_extension() -> void:
	print("no carrying on: 3 tiles short, a building in the gap, a Gate, no wood")
	# A rock or water tile on the town side with 6 free tiles east of it (the
	# map's own edge is not an anchor).
	var rock := Vector2i(-1, -1)
	for yy in range(_ridge_row() + 1, H - 2):
		for xx in range(0, W - 7):
			var c := Vector2i(xx, yy)
			var t: String = m.model.terrain_at(c)
			if (t == "rock" or t == "water") and _free_run(c + Vector2i.RIGHT, 6):
				rock = c
				break
		if rock.x >= 0:
			break
	check(rock.x >= 0, "a rock or water tile with 6 free tiles east of it (%s)" % rock)
	if rock.x < 0:
		return
	var r0 := rock + Vector2i.RIGHT
	# 3 tiles short: no change.
	await _drag("wall", [r0 + Vector2i(5, 0), r0 + Vector2i(4, 0), r0 + Vector2i(3, 0)])
	check(not _is_wall(r0) and not _is_wall(r0 + Vector2i(1, 0)) and not _is_wall(r0 + Vector2i(2, 0)),
		"3 tiles short: the gap stays open")
	for i in range(3, 6):
		m.economy.try_remove(r0 + Vector2i(i, 0))
	# 2 tiles short: both carried on.
	await _drag("wall", [r0 + Vector2i(4, 0), r0 + Vector2i(3, 0), r0 + Vector2i(2, 0)])
	check(_is_wall(r0) and _is_wall(r0 + Vector2i(1, 0)), "2 tiles short: both gap tiles walled")
	for i in range(0, 5):
		m.economy.try_remove(r0 + Vector2i(i, 0))
	# A building in the gap: no change.
	check(m.economy.try_place(m.catalog.get_type("road"), r0) == "", "a road in the gap")
	await _drag("wall", [r0 + Vector2i(3, 0), r0 + Vector2i(2, 0), r0 + Vector2i(1, 0)])
	check(not _is_wall(r0), "a building in the gap: no wall over it")
	for i in range(0, 4):
		m.economy.try_remove(r0 + Vector2i(i, 0))
	# A Gate run: a gate is placed by hand, never carried on.
	await _drag("gate", [r0 + Vector2i(2, 0), r0 + Vector2i(1, 0)])
	check(_is_wall(r0 + Vector2i(1, 0), "gate") and not _is_wall(r0, "gate"), "a Gate run is not carried on")
	for i in range(0, 3):
		m.economy.try_remove(r0 + Vector2i(i, 0))
	# Stone walls carry on like wooden ones.
	await _drag("stone_wall", [r0 + Vector2i(3, 0), r0 + Vector2i(2, 0), r0 + Vector2i(1, 0)])
	check(_is_wall(r0, "stone_wall"), "a Stone Wall run is carried on with stone walls")
	for i in range(0, 4):
		m.economy.try_remove(r0 + Vector2i(i, 0))
	# Not enough wood for the gap: no change, nothing half built.
	m.economy.resources.stock.wood = 10.0   # two sections
	await _drag("wall", [r0 + Vector2i(3, 0), r0 + Vector2i(2, 0)])
	check(_is_wall(r0 + Vector2i(2, 0)) and _is_wall(r0 + Vector2i(3, 0)), "two sections paid")
	check(not _is_wall(r0 + Vector2i(1, 0)) and not _is_wall(r0), "no wood for the gap: it stays open")
	m.economy.resources.stock.wood = 5000.0
	for i in range(0, 4):
		m.economy.try_remove(r0 + Vector2i(i, 0))


func _free_run(c: Vector2i, n: int) -> bool:
	for i in n:
		var t := c + Vector2i(i, 0)
		if m.model.terrain_at(t) != "" or m.model.building_at(t) != GridModel.NO_BUILDING:
			return false
	return true


func _test_art() -> void:
	print("a wall beside rock or water joins it in the art")
	var y := _ridge_row()
	var bad := []
	var seen := 0
	for x in W:
		var c := Vector2i(x, y)
		if not _is_wall(c):
			continue
		var info: Dictionary = m.model.get_building(m.model.building_at(c))
		var mask: int = m.view.neighbour_mask(info)
		var want := 0
		var sides := [[Vector2i.UP, 1], [Vector2i.RIGHT, 2], [Vector2i.DOWN, 4], [Vector2i.LEFT, 8]]
		for s in sides:
			var n: Vector2i = c + s[0]
			var t: String = m.model.terrain_at(n)
			if t == "rock" or t == "water" or _is_wall(n):
				want |= int(s[1])
		seen += 1
		if mask != want:
			bad.append("%s: %d want %d" % [c, mask, want])
	check(seen >= 3, "walls on the ridge row (%d)" % seen)
	check(bad.is_empty(), "each joins its rock, water and walls %s" % str(bad))
	check(Anchor.sides(m.model, Vector2i(24, 50)) == 0, "open ground: no anchor side")


func _test_marks() -> void:
	print("faint anchor marks while a wall tool is in hand")
	var y := _ridge_row()
	m.camera.jump_to(Vector2(24 * 16, y * 16))
	m.view.select_type(m.catalog.get_type("house"))
	m.view.queue_redraw()
	await frames(2)
	check(m.view.drawn_anchor_marks == 0, "a House in hand: no marks")
	m.view.select_type(m.catalog.get_type("wall"))
	m.view.queue_redraw()
	await frames(2)
	check(m.view.drawn_anchor_marks > 0, "a Wall in hand: marks drawn (%d)" % m.view.drawn_anchor_marks)
	var marks: Array = Anchor.marks(m.model, Rect2i(0, 0, W, H))
	var bad := []
	for mk in marks:
		var c: Vector2i = mk[0]
		if m.model.terrain_at(c) != "" or Anchor.sides(m.model, c) == 0 or Anchor.sides(m.model, c) != int(mk[1]):
			bad.append(c)
	check(not marks.is_empty() and bad.is_empty(), "each mark is a free tile beside rock or water (%d marks) %s" % [marks.size(), str(bad.slice(0, 5))])
	m.view.select_type(m.catalog.get_type("stone_wall"))
	m.view.queue_redraw()
	await frames(2)
	check(m.view.drawn_anchor_marks > 0, "a Stone Wall in hand: marks drawn")
	m.view.select_type({})
	m.view.queue_redraw()
	await frames(2)
	check(m.view.drawn_anchor_marks == 0, "nothing in hand: no marks")
