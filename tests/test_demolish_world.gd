extends "res://tests/test_base.gd"
## Dusk B-fixes (K18): the Demolish tool on trees and on the walls a neutral
## camp built (the only walls that "came with the map": nothing in data/maps/*
## places a wall). From the real maps and real data (data/trees.json,
## data/buildings.json, data/settlements_build.json, data/bots.json):
##   - a grown tree or a sapling under Demolish is removed: its tile is open
##     ground, no resource change, no Impress change; a Woodcutter that loses
##     its last tree in reach goes inactive; a drag over 3 trees removes 3;
##   - a living camp's wall / piece is removed too (Jamie, 2026-12-19: "allow
##     it"), with NO refund (it is not the player's wall, and the camp builds
##     it again), and the camp forgets the piece at once; the camp still lives
##     and its hall is still refused; once the camp is won a wall is removed
##     with the player's own wall refund;
##   - the player's own wall keeps its refund; caves, the camp hall, map
##     objects (door, rock, crate, barrel), rocks (obstacles) and water are
##     refused;
##   - a removed tree and a removed wall stay gone through save and load, twice;
##   - a finger tap on a phone with Demolish armed does the same.
##   godot --headless --path . -s res://tests/test_demolish_world.gd

const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const Bots := preload("res://scripts/bots.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")

const TILE := 16
const MAPS := ["meadow", "greycrag_pass", "ashfall_caldera", "glacier_teeth"]
const CFG := "user://test_demolish_world.cfg"
const SAVE := "user://test_demolish_world.json"
const PHONE_PX := Vector2i(1170, 1992)   ## iPhone 13 portrait, as test_phone_touch_taps
const OLD_CAMP_REASONS := ["Win the camp first", "The camp's wall"]   ## the refusals before 2026-12-19

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = CFG
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	Village.forced = 1
	TreesScript.forced = 1
	for id in MAPS:
		await test_map(id)
	await test_woodcutter()
	await test_drag()
	await test_player_wall()
	await test_refusals()
	await test_save_load()
	await test_living_save_load()
	await test_phone()
	root.size = Vector2i(256, 256)
	root.content_scale_size = Vector2i(256, 256)
	Village.forced = -1
	TreesScript.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(CFG))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	finish("demolish world tests")


## A fresh game on `id`, stepped by hand: no town, cave, dungeon or raid clock
## and no camp clock, so every change comes from a check.
func fresh(id: String) -> Node:
	MapCatalog.pending_new = id
	var m: Node = await new_main()
	m.set_process(false)
	m.army.animate = false
	m.caves.set_process(false)
	m.dungeons.set_process(false)
	m.raids.set_process(false)
	if m.town != null and m.town.camps != null:
		m.town.camps.set_process(false)
	return m


func demolish_at(m: Node, cell: Vector2i) -> String:
	# the Demolish tool's click on `cell`, through the view the mouse uses
	m.toolbar.deselect()
	m.view.set_demolish(true)
	m.view.hover_cell = cell
	m.view._try_remove()
	return m.toolbar._status.text


func same_stock(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for k in a:
		if absf(float(a[k]) - float(b.get(k, -1e9))) > 1e-6:
			return false
	return true


## A free grass tile inside the build band, clear of every camp's land.
func free_grass(m: Node) -> Vector2i:
	for y in range(36, 60):
		for x in range(2, 46):
			var c := Vector2i(x, y)
			if m.model.terrain_at(c) != "" or not m.model.is_free(c):
				continue
			var bad := false
			for camp in m.town.camps.camps:
				if (Vector2(c) + Vector2(0.5, 0.5)).distance_to(camp.center) <= m.town.camps.ring() + 1.0:
					bad = true
			if not bad:
				return c
	return Vector2i(-1, -1)


## Grow camp `c` to `n` pieces on its own clock (real data/bots.json).
func grow_camp(m: Node, c: Dictionary, n: int) -> void:
	var every: float = Bots.build_every()
	var guard := 0
	while c.get("built", []).size() < n and guard < 3 * n + 10:
		m.town.camps.tick(every + 1.0)
		guard += 1


func win_camp(m: Node, c: Dictionary) -> void:
	for g in m.town.camps.guards(c).duplicate():
		m.army.kill(g)


## The first cell of the map whose terrain is `kind`.
func first_terrain(m: Node, kind: String) -> Vector2i:
	for y in m.model.height:
		for x in m.model.width:
			var c := Vector2i(x, y)
			if m.model.terrain_at(c) == kind:
				return c
	return Vector2i(-1, -1)


# --- Per played map: trees, camp walls, camp hall ---------------------------------

func test_map(id: String) -> void:
	var m: Node = await fresh(id)
	var trees = m.town.trees
	check(trees != null, "%s: the trees layer is on (village mode + trees)" % id)
	if trees == null:
		m.free()
		return
	await test_trees_on(m, id)
	await test_walls_on(m, id)
	m.free()


func test_trees_on(m: Node, id: String) -> void:
	var trees = m.town.trees
	# --- a grown tree ---
	var grown: Array = trees.grown()
	check(not grown.is_empty(), "%s: real grown trees stand on the map (%d)" % [id, grown.size()])
	if grown.is_empty():
		return
	var tile: Vector2i = grown[0].tile
	check(m.army.astar.is_point_solid(tile), "%s: (set-up) the tree at %s is solid for soldiers" % [id, str(tile)])
	var stock: Dictionary = m.economy.resources.stock.duplicate()
	var imp: float = m.town.impress.value()
	# The hover box under Demolish says a tree can go (the remove outline, not the red "invalid" square).
	m.view.set_demolish(true)
	m.view.hover_cell = tile
	check(m.view.has_method("demolish_hover") and m.view.demolish_hover() == "tree",
		"%s: with Demolish armed, the hover over the tree at %s marks it removable" % [id, str(tile)])
	var open_cell := free_grass(m)
	m.view.hover_cell = open_cell
	check(m.view.has_method("demolish_hover") and m.view.demolish_hover() == "none",
		"%s: and open grass at %s stays the red 'nothing here' square" % [id, str(open_cell)])
	var status := demolish_at(m, tile)
	check(trees.tree_at(tile).is_empty(), "%s: Demolish on the grown tree at %s removes it (status '%s')" % [id, str(tile), status])
	check(m.view.has_method("demolish_hover") and m.view.demolish_hover() == "none",
		"%s: after the tree goes, its tile is no longer marked removable" % id)
	check(m.model.building_at(tile) == GridModel.NO_BUILDING and m.model.terrain_at(tile) == ""
		and m.model.is_free(tile), "%s: the tree's tile is open ground (terrain '%s')" % [id, m.model.terrain_at(tile)])
	check(not m.army.astar.is_point_solid(tile), "%s: and soldiers can walk on it" % id)
	check(same_stock(stock, m.economy.resources.stock), "%s: no resource change for a demolished tree" % id)
	check(is_equal_approx(m.town.impress.value(), imp), "%s: no Impress change for a demolished tree" % id)
	check(m.view.demolish, "%s: the Demolish tool stays picked" % id)
	# --- a sapling (the Woodcutters' own add_sapling on real grass of this map) ---
	var sap: Vector2i = free_grass(m)
	check(sap != Vector2i(-1, -1), "%s: free grass for a sapling (%s)" % [id, str(sap)])
	check(trees.add_sapling(sap), "%s: (set-up) a sapling at %s" % [id, str(sap)])
	stock = m.economy.resources.stock.duplicate()
	imp = m.town.impress.value()
	status = demolish_at(m, sap)
	check(trees.tree_at(sap).is_empty(), "%s: Demolish on the sapling at %s removes it (status '%s')" % [id, str(sap), status])
	check(m.model.is_free(sap) and m.model.terrain_at(sap) == "", "%s: the sapling's tile is open ground" % id)
	check(same_stock(stock, m.economy.resources.stock), "%s: no resource change for a sapling" % id)
	check(is_equal_approx(m.town.impress.value(), imp), "%s: no Impress change for a sapling" % id)


func test_walls_on(m: Node, id: String) -> void:
	var camps: Node2D = m.town.camps
	check(camps != null and not camps.camps.is_empty(), "%s: a neutral camp stands on the map" % id)
	if camps == null or camps.camps.is_empty():
		return
	var c: Dictionary = camps.camps[0]
	grow_camp(m, c, 7)
	var walls: Array = c.get("built", []).filter(func(p): return str(p.get("type", "")) == "wall")
	check(walls.size() >= 2, "%s: the camp built its walls (%d walls of %d pieces)" % [id, walls.size(), c.get("built", []).size()])
	if walls.size() < 2:
		return
	var living_cell := Vector2i(walls[1].cell)
	var cell := Vector2i(walls[0].cell)
	check(m.model.building_at(living_cell) != GridModel.NO_BUILDING, "%s: (set-up) the camp's wall stands at %s" % [id, str(living_cell)])
	# While the camp lives: Demolish takes the camp's wall down, no refund, and
	# the camp forgets it at once.
	var stock: Dictionary = m.economy.resources.stock.duplicate()
	var why: String = m.economy.check_remove(living_cell)
	check(why == "", "%s: a living camp's wall may be demolished (was '%s')" % [id, why])
	var shown := demolish_at(m, living_cell)
	check(m.model.building_at(living_cell) == GridModel.NO_BUILDING and m.model.is_free(living_cell),
		"%s: Demolish removes the living camp's wall (status '%s')" % [id, shown])
	check(not OLD_CAMP_REASONS.any(func(r): return shown.contains(r)), "%s: no refusal line ('%s')" % [id, shown])
	check(same_stock(stock, m.economy.resources.stock), "%s: no refund for a living camp's wall" % id)
	check(not c.get("built", []).any(func(p): return Vector2i(p.get("cell", Vector2i(-1, -1))) == living_cell),
		"%s: the camp forgets the piece at once" % id)
	check(not camps.wall_at(living_cell) and camps.camp_of_cell(living_cell).is_empty(), "%s: no camp claims the cell" % id)
	check(not c.won and not bool(c.get("lost", false)) and not camps.guards(c).is_empty(), "%s: the camp still lives" % id)
	check(m.model.building_at(cell) != GridModel.NO_BUILDING, "%s: (set-up) its other wall at %s still stands" % [id, str(cell)])
	# The camp hall while the camp lives: refused too.
	var hall_cell := Vector2i(c.origin)
	check(m.economy.check_remove(hall_cell) != "", "%s: the living camp's hall is refused" % id)
	demolish_at(m, hall_cell)
	check(m.model.building_at(hall_cell) == GridModel.NO_BUILDING and m.model.terrain_at(hall_cell) == "camp",
		"%s: and the hall's ground is still the camp's" % id)
	# Once the camp is won: the wall is the player's to demolish, with the player refund.
	win_camp(m, c)
	check(c.won, "%s: all guards dead: the camp is won" % id)
	check(m.economy.check_remove(cell) == "", "%s: the won camp's wall may be demolished (was '%s')" % [id, m.economy.check_remove(cell)])
	m.economy.base_storage = -1.0
	for res in m.economy.resources.ids:
		m.economy.resources.caps.erase(res)
	var refund: Dictionary = m.economy.refund_for(m.catalog.get_type("wall"))
	var wood: float = m.economy.resources.get_amount("wood")
	shown = demolish_at(m, cell)
	check(m.model.building_at(cell) == GridModel.NO_BUILDING, "%s: after the win Demolish removes the wall (status '%s')" % [id, shown])
	check(m.model.is_free(cell), "%s: and its tile is open ground" % id)
	check(is_equal_approx(m.economy.resources.get_amount("wood"), wood + float(refund.get("wood", 0))),
		"%s: it refunds like a player wall (+%d wood, %.0f -> %.0f)" % [id, int(refund.get("wood", 0)), wood, m.economy.resources.get_amount("wood")])
	# The hall is a Camp Hall now: never removable.
	var hid: int = m.model.building_at(hall_cell)
	check(hid != GridModel.NO_BUILDING and str(m.model.get_building(hid).type) == "camp_hall",
		"%s: the won camp's hall is a Camp Hall" % id)
	var hall_why: String = m.economy.check_remove(hall_cell)
	check(hall_why == "Can't demolish the Camp Hall", "%s: the Camp Hall is refused ('%s')" % [id, hall_why])
	demolish_at(m, hall_cell)
	check(m.model.building_at(hall_cell) == hid, "%s: and the Camp Hall still stands" % id)


# --- A Woodcutter that loses its last tree --------------------------------------

func test_woodcutter() -> void:
	var m: Node = await fresh("meadow")
	var trees = m.town.trees
	var grown: Array = trees.grown()
	check(not grown.is_empty(), "woodcutter: real trees on Meadow")
	var t0: Dictionary = grown[0]
	var t0_tile: Vector2i = t0.tile
	# A free tile within 2 tiles of the tree for the Woodcutter.
	var spot := Vector2i(-1, -1)
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var c := t0_tile + Vector2i(dx, dy)
			if c != t0_tile and m.model.is_free(c) and m.model.terrain_at(c) == "":
				# clear of camp land
				var bad := false
				for camp in m.town.camps.camps:
					if (Vector2(c) + Vector2(0.5, 0.5)).distance_to(camp.center) <= m.town.camps.ring() + 1.0:
						bad = true
				if not bad and spot == Vector2i(-1, -1):
					spot = c
	check(spot != Vector2i(-1, -1), "woodcutter: a free tile beside the tree at %s (%s)" % [str(t0_tile), str(spot)])
	var wc: int = m.model.place("woodcutter", spot, Vector2i(1, 1))
	check(wc != GridModel.NO_BUILDING, "woodcutter: a Woodcutter stands at %s" % str(spot))
	var info: Dictionary = m.model.get_building(wc)
	# Demolish every OTHER grown tree in its reach, so one tree is left.
	var others := 0
	for t in trees.grown().duplicate():
		if t.tile != t0_tile and trees.gap(info, t.tile) <= trees.radius():
			demolish_at(m, t.tile)
			others += 1
	var in_reach := 0
	for t in trees.grown():
		if trees.gap(info, t.tile) <= trees.radius():
			in_reach += 1
	check(in_reach == 1, "woodcutter: only the one grown tree is left in reach (%d)" % in_reach)
	check(m.economy.is_active(wc), "woodcutter: active while its last tree stands (others demolished: %d)" % others)
	demolish_at(m, t0_tile)
	check(trees.tree_at(t0_tile).is_empty(), "woodcutter: Demolish removes that last tree")
	check(not trees.has_source(info), "woodcutter: no grown tree in reach any more")
	check(not m.economy.is_active(wc), "woodcutter: and the Woodcutter is inactive, as when its trees are chopped")
	m.free()


# --- A drag over 3 trees removes 3 ----------------------------------------------

func test_drag() -> void:
	var m: Node = await fresh("meadow")
	var trees = m.town.trees
	m.camera.jump_to(Vector2(0, 40 * TILE))
	await frames(2)
	m.toolbar.deselect()
	m.view.set_demolish(true)
	var cells: Array = []
	for t in trees.grown():
		var p := scr(Vector2(t.tile) * TILE + Vector2(8, 8))
		if p.x < 24.0 or p.x > 232.0 or p.y < 40.0 or p.y > 210.0:
			continue
		if m.view.over_ui(p):
			continue
		cells.append(t.tile)
		if cells.size() == 3:
			break
	check(cells.size() == 3, "drag: 3 real grown trees on one screen (%s)" % str(cells))
	if cells.size() == 3:
		var stock: Dictionary = m.economy.resources.stock.duplicate()
		var pts: Array = []
		for c in cells:
			pts.append(scr(Vector2(c) * TILE + Vector2(8, 8)))
		motion(pts[0])
		await frames(1)
		button(MOUSE_BUTTON_LEFT, pts[0], true)
		await frames(1)
		motion(pts[1])
		await frames(1)
		motion(pts[2])
		await frames(1)
		button(MOUSE_BUTTON_LEFT, pts[2], false)
		await frames(1)
		var left := 0
		for c in cells:
			if not trees.tree_at(c).is_empty():
				left += 1
		check(left == 0, "drag: a mouse drag over 3 trees with Demolish removes all 3 (%d left, status '%s')" % [left, m.toolbar._status.text])
		check(same_stock(stock, m.economy.resources.stock), "drag: no resource change from trees")
	m.free()


# --- A player's own wall keeps its refund ---------------------------------------

func test_player_wall() -> void:
	var m: Node = await fresh("meadow")
	m.territory.bonus = 99.0
	m.territory._dirty = true
	check(m.economy.try_place(m.catalog.get_type("keep"), Vector2i(22, 38)) == "", "player wall: (set-up) the Keep stands")
	var cell := Vector2i(-1, -1)
	for y in range(36, 48):
		for x in range(18, 30):
			if cell != Vector2i(-1, -1):
				continue
			var c := Vector2i(x, y)
			if not m.model.is_free(c) or m.model.terrain_at(c) != "" or m.territory.is_foreign(c):
				continue
			var why: String = m.economy.try_place(m.catalog.get_type("wall"), c)
			if why == "":
				cell = c
	check(cell != Vector2i(-1, -1), "player wall: placed on free grass near the Keep (%s)" % str(cell))
	if cell == Vector2i(-1, -1):
		m.free()
		return
	var wood: float = m.economy.resources.get_amount("wood")
	var refund: Dictionary = m.economy.refund_for(m.catalog.get_type("wall"))
	demolish_at(m, cell)
	check(m.model.building_at(cell) == GridModel.NO_BUILDING, "player wall: Demolish removes the player's own wall")
	check(is_equal_approx(m.economy.resources.get_amount("wood"), wood + float(refund.get("wood", 0))),
		"player wall: keeps its refund (+%d wood)" % int(refund.get("wood", 0)))
	m.free()


# --- Never: caves, map objects (door, rock, ...), rocks, water -------------------

func test_refusals() -> void:
	var m: Node = await fresh("meadow")
	var stock: Dictionary = m.economy.resources.stock.duplicate()
	for kind in ["cave", "rock", "water"]:
		var cell := first_terrain(m, kind)
		check(cell != Vector2i(-1, -1), "refused: (set-up) a '%s' tile on Meadow (%s)" % [kind, str(cell)])
		if cell == Vector2i(-1, -1):
			continue
		var why: String = m.economy.check_remove(cell)
		check(why != "", "refused: a %s tile cannot be demolished ('%s')" % [kind, why])
		demolish_at(m, cell)
		check(m.model.terrain_at(cell) == kind and m.model.building_at(cell) == GridModel.NO_BUILDING,
			"refused: the %s tile at %s is untouched" % [kind, str(cell)])
	check(same_stock(stock, m.economy.resources.stock), "refused: no stock change on Meadow")
	m.free()
	# Map objects: a door and a rock (greycrag_pass), a barrel (ashfall_caldera).
	var seen := 0
	for id in ["greycrag_pass", "ashfall_caldera", "glacier_teeth"]:
		var g: Node = await fresh(id)
		var objs: Array = g.town.map_objects.objects
		for o in objs:
			var cell := Vector2i(o.tile)
			var why: String = g.economy.check_remove(cell)
			check(why != "", "%s: the %s at %s cannot be demolished ('%s')" % [id, str(o.type), str(cell), why])
			demolish_at(g, cell)
			check(g.model.terrain_at(cell) == "object" and not g.town.map_objects.object_at(cell).is_empty(),
				"%s: the %s at %s is untouched" % [id, str(o.type), str(cell)])
			seen += 1
		g.free()
	check(seen >= 4, "refused: map objects seen on the real maps (%d)" % seen)


# --- Save and load: the removed tree and wall stay gone (twice) ------------------

func test_save_load() -> void:
	var first: Node = await fresh("meadow")
	var trees = first.town.trees
	var camps: Node2D = first.town.camps
	var c: Dictionary = camps.camps[0]
	grow_camp(first, c, 7)
	var walls: Array = c.get("built", []).filter(func(p): return str(p.get("type", "")) == "wall")
	check(walls.size() >= 1, "save: (set-up) the camp built walls")
	var wall_cell := Vector2i(walls[0].cell)
	var tree_tile: Vector2i = trees.grown()[0].tile
	var sap_tile := free_grass(first)
	check(trees.add_sapling(sap_tile), "save: (set-up) a sapling at %s" % str(sap_tile))
	win_camp(first, c)
	check(c.won, "save: (set-up) the camp is won")
	demolish_at(first, wall_cell)
	demolish_at(first, tree_tile)
	demolish_at(first, sap_tile)
	check(first.model.building_at(wall_cell) == GridModel.NO_BUILDING and trees.tree_at(tree_tile).is_empty()
		and trees.tree_at(sap_tile).is_empty(), "save: (set-up) the wall, a grown tree and a sapling are demolished")
	check(SaveGame.write(SAVE, first.collect_state(), 1.0) == "", "save: the game is written")
	var r: Dictionary = SaveGame.read(SAVE)
	check(r.ok, "save: it reads back (%s)" % str(r.get("error", "")))
	first.free()
	# Load 1 (from the first save), the way a Load does: a fresh Main that
	# applies the pending save in _ready (so the new game's own trees never grow).
	main = await load_save(r.state)
	check_after_load(1, tree_tile, sap_tile, wall_cell)
	check(SaveGame.write(SAVE, main.collect_state(), 1.0) == "", "save: written again after the first load")
	main.free()
	# Load 2 (from the save made after load 1).
	var r2: Dictionary = SaveGame.read(SAVE)
	check(r2.ok, "save: the second save reads back (%s)" % str(r2.get("error", "")))
	main = await load_save(r2.state)
	check_after_load(2, tree_tile, sap_tile, wall_cell)
	main.free()
	main = null


## A living camp's wall demolished and saved before the camp's clock runs
## again: it stays gone through two loads, the loaded camp does not list it,
## and the camp still lives.
func test_living_save_load() -> void:
	var first: Node = await fresh("meadow")
	var camps: Node2D = first.town.camps
	var c: Dictionary = camps.camps[0]
	var cid := str(c.id)
	grow_camp(first, c, 7)
	var walls: Array = c.get("built", []).filter(func(p): return str(p.get("type", "")) == "wall")
	check(walls.size() >= 1, "living save: (set-up) the camp built walls")
	if walls.is_empty():
		first.free()
		return
	var wall_cell := Vector2i(walls[0].cell)
	demolish_at(first, wall_cell)
	check(first.model.building_at(wall_cell) == GridModel.NO_BUILDING and not c.won,
		"living save: (set-up) the living camp's wall at %s is demolished" % str(wall_cell))
	check(SaveGame.write(SAVE, first.collect_state(), 1.0) == "", "living save: the game is written")
	var r: Dictionary = SaveGame.read(SAVE)
	check(r.ok, "living save: it reads back (%s)" % str(r.get("error", "")))
	first.free()
	for n in [1, 2]:
		main = await load_save(r.state)
		var lc: Dictionary = {}
		for k in main.town.camps.camps:
			if str(k.id) == cid:
				lc = k
		check(not lc.is_empty(), "living save, load %d: the camp is back" % n)
		check(main.model.building_at(wall_cell) == GridModel.NO_BUILDING and main.model.is_free(wall_cell),
			"living save, load %d: the demolished wall at %s stays gone" % [n, str(wall_cell)])
		check(not lc.get("built", []).any(func(p): return Vector2i(p.get("cell", Vector2i(-1, -1))) == wall_cell),
			"living save, load %d: the camp does not list it" % n)
		check(not bool(lc.get("won", false)) and not bool(lc.get("lost", false)), "living save, load %d: the camp still lives" % n)
		if n == 1:
			check(SaveGame.write(SAVE, main.collect_state(), 1.0) == "", "living save: written again after load 1")
			r = SaveGame.read(SAVE)
		main.free()
	main = null


## A fresh Main that loads `state` the real way (SaveGame.pending in _ready).
func load_save(state: Dictionary) -> Node:
	SaveGame.pending = {"state": state, "label": "Loaded save (test)", "scale": 1}
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	await frames(2)
	m.set_process(false)
	m.army.animate = false
	m.caves.set_process(false)
	m.dungeons.set_process(false)
	m.raids.set_process(false)
	if m.town != null and m.town.camps != null:
		m.town.camps.set_process(false)
	cam = m.camera
	return m


func check_after_load(n: int, tree_tile: Vector2i, sap_tile: Vector2i, wall_cell: Vector2i) -> void:
	var trees = main.town.trees
	check(trees != null, "load %d: trees back" % n)
	if trees == null:
		return
	check(trees.tree_at(tree_tile).is_empty(), "load %d: the demolished grown tree at %s stays gone" % [n, str(tree_tile)])
	check(trees.tree_at(sap_tile).is_empty(), "load %d: the demolished sapling at %s stays gone" % [n, str(sap_tile)])
	check(main.model.building_at(wall_cell) == GridModel.NO_BUILDING and main.model.is_free(wall_cell),
		"load %d: the demolished camp wall at %s stays gone" % [n, str(wall_cell)])
	check(main.model.terrain_at(tree_tile) == "" and main.model.is_free(tree_tile),
		"load %d: the old tree tile is open ground (terrain '%s', free %s)" % [n, main.model.terrain_at(tree_tile), str(main.model.is_free(tree_tile))])


# --- Phone: a finger tap with Demolish armed -------------------------------------

func touch(i: int, p: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = pressed
	Input.parse_input_event(e)
	await frames(1)


func finger_tap(p: Vector2, drift := Vector2.ZERO) -> void:
	await touch(0, p, true)
	if drift != Vector2.ZERO:
		var e := InputEventScreenDrag.new()
		e.index = 0
		e.position = p + drift
		e.relative = drift
		Input.parse_input_event(e)
		await frames(1)
	await touch(0, p + drift, false)
	await frames(2)


## Screen position of `world` once the map view is centred on it (portrait
## phone layout: the map is 256 x 256 game px above the deck).
func phone_center(m: Node, world: Vector2) -> Vector2:
	m.camera.jump_to(world)
	return world - Vector2(m.camera.cam)


func phone_spot_ok(m: Node, p: Vector2) -> bool:
	return p.x >= 20.0 and p.x <= 236.0 and p.y >= 36.0 and p.y <= 228.0 and not m.view.over_ui(p)


func test_phone() -> void:
	var m: Node = await fresh("meadow")
	var deck = m.phone_deck
	var plan: Dictionary = PhoneLayout.plan(PHONE_PX, 3.0, true)
	root.size = Vector2i(256, int(plan.height))
	root.content_scale_size = Vector2i(256, int(plan.height))
	m.apply_phone_layout(plan)
	await frames(3)
	check(deck.active, "phone: the portrait deck is on")
	# A Keep first (Demolish needs one: main.pick_demolish), the Keep tool put away.
	check(m.economy.try_place(m.catalog.get_type("keep"), Vector2i(22, 38)) == "", "phone: (set-up) the Keep stands")
	m.toolbar.deselect()
	await frames(2)
	# A grown tree, the camera centred on it so it sits in the middle of the map view.
	var trees = m.town.trees
	var tile_v := Vector2i(-1, -1)
	for t in trees.grown():
		var p := phone_center(m, Vector2(t.tile) * TILE + Vector2(8, 8))
		await frames(2)
		if phone_spot_ok(m, p):
			tile_v = t.tile
			break
	check(tile_v != Vector2i(-1, -1), "phone: a grown tree in view (%s, cam %s)" % [str(tile_v), str(m.camera.cam)])
	if tile_v != Vector2i(-1, -1):
		var stock: Dictionary = m.economy.resources.stock.duplicate()
		await finger_tap(deck.demolish_button.get_global_rect().get_center())
		check(m.toolbar.is_demolish() and m.view.demolish, "phone: a finger tap on the deck's Demolish picks the tool")
		await finger_tap(tile(tile_v.x, tile_v.y), Vector2(1, 1))
		check(trees.tree_at(tile_v).is_empty(), "phone: a finger tap on the tree removes it (status '%s')" % m.toolbar._status.text)
		check(m.model.is_free(tile_v) and m.model.terrain_at(tile_v) == "", "phone: the tree's tile is open ground")
		check(same_stock(stock, m.economy.resources.stock), "phone: no resource change from the tree")
	# A living camp's wall: a tap removes it, no refund; after the win a tap
	# removes its other wall.
	var camps: Node2D = m.town.camps
	var c: Dictionary = camps.camps[0]
	camps.tick(Bots.build_every() + 1.0)
	camps.tick(Bots.build_every() + 1.0)
	var walls: Array = c.get("built", []).filter(func(p): return str(p.get("type", "")) == "wall")
	check(walls.size() >= 2, "phone: (set-up) the camp built two walls (%d)" % walls.size())
	if walls.size() >= 2:
		var wall_cell := Vector2i(walls[0].cell)
		var wp := phone_center(m, Vector2(wall_cell) * TILE + Vector2(8, 8))
		await frames(2)
		check(phone_spot_ok(m, wp), "phone: the camp's wall at %s is in view (screen %s)" % [str(wall_cell), str(wp)])
		var stock: Dictionary = m.economy.resources.stock.duplicate()
		await finger_tap(wp, Vector2(1, 1))
		check(m.model.building_at(wall_cell) == GridModel.NO_BUILDING, "phone: a tap removes the living camp's wall (status '%s')" % m.toolbar._status.text)
		check(not OLD_CAMP_REASONS.any(func(r): return m.toolbar._status.text.contains(r)), "phone: no refusal line ('%s')" % m.toolbar._status.text)
		check(same_stock(stock, m.economy.resources.stock), "phone: no refund for the living camp's wall")
		win_camp(m, c)
		m.economy.base_storage = -1.0
		for res in m.economy.resources.ids:
			m.economy.resources.caps.erase(res)
		var won_cell := Vector2i(walls[1].cell)
		var wp2 := phone_center(m, Vector2(won_cell) * TILE + Vector2(8, 8))
		await frames(2)
		check(phone_spot_ok(m, wp2), "phone: the camp's other wall at %s is in view (screen %s)" % [str(won_cell), str(wp2)])
		await finger_tap(wp2, Vector2(1, 1))
		check(m.model.building_at(won_cell) == GridModel.NO_BUILDING, "phone: after the win a tap removes the camp's other wall (status '%s')" % m.toolbar._status.text)
	m.free()
