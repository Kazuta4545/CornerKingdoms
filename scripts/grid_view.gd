extends Node2D
## Draws the buildings, the influence ring and the hover highlight, and turns
## mouse input into GridModel / Economy / army calls. The ground is drawn by
## terrain_view.gd (a child drawn behind this node). Positions here are WORLD
## pixels: the camera (camera_rig.gd) moves the canvas, and make_input_local()
## turns window pixels into world pixels, so clicks land right at any camera
## position and window size.
##
## Mouse, by tool:
##   building selected   left click / drag places (top-left tile at the cursor)
##   Demolish tool       left click / drag removes (refund: see Economy)
##   no tool             left click selects a FLAG (an army, armies.gd), or
##                       opens a Barracks; a soldier click does nothing.
##                       Dragging a flag drags its ring: the number follows the
##                       pointer and the army is sized (0 = disband). Dragging
##                       off a Barracks pulls a new flag out of it.
##   right click         with a tool: drops the tool; Shift appends a ground
##                       waypoint; on a cleared cave: sends
##                       the selected soldiers into its dungeon; else orders
##                       the selected soldiers (attack the enemy under the
##                       cursor, or move)
##
## Art (all optional; a building with no art falls back to its data colour +
## name): buildings/<id>.png (+ <id>_1.png... frames, "anim_fps"), "autotile"
## (<id>_<mask>.png, N=1 E=2 S=4 W=8), "underlay": "water", "fx" overlays.
## `animate = false` freezes every animation (pixel-exact screenshot tests).

const Tex := preload("res://scripts/tex_cache.gd")
const UiKit := preload("res://scripts/ui_kit.gd")
const TILE := 16
const NO_CELL := GridModel.NO_TILE   ## no hover ((-1, -1) is real land once the map grew)
const BUILDING_DIR := "res://assets/sprites/buildings/"
const TERRAIN_DIR := "res://assets/sprites/terrain/"
const FX_DIR := "res://assets/sprites/fx/"
const WATER_FPS := 1.5
const CLICK_SLOP := 3.0     ## a left drag shorter than this (game px) is a click
## The same for a finger (the press came from "emulate mouse from touch"): a
## thumb wanders several css px between touching and lifting, which is 3+ game
## px at phone scales, so a tap on a building turned into an empty box select
## (Jamie's iPhone, 2026-12-06: the Barracks did not open).
const CLICK_SLOP_TOUCH := 8.0
const WalkersScript := preload("res://scripts/walkers.gd")
const CarriersScript := preload("res://scripts/carriers.gd")
const TerrainScript := preload("res://scripts/terrain_view.gd")

const COLOR_VALID := Color(0.2, 1.0, 0.3, 0.45)
const COLOR_INVALID := Color(1.0, 0.15, 0.15, 0.45)
const COLOR_HOVER_EMPTY := Color(1, 1, 1, 0.18)
const COLOR_REMOVE := Color(1.0, 0.15, 0.15, 0.9)
const COLOR_RING := Color("f4efe2")       ## palette white: ring while building
const COLOR_RING_IDLE := Color("b98c26")  ## palette gold1: ring otherwise
const COLOR_RING_SHADE := Color("1a1420") ## palette outline: 1 px outside the ring
const COLOR_BAR_BG := Color("1a1420")     ## building HP bar: frame
const COLOR_BAR_EMPTY := Color("5c1f2a")  ## lost HP
const COLOR_BAR_FILL := Color("7fa645")   ## HP left (same green as soldiers)

enum Drag { NONE, PLACE, REMOVE, FLAG_RING, FLAG_PULL }

## Why the last place/remove attempt failed ("Need 5W", "Outside influence"...).
signal action_blocked(reason: String)
## Left click on a building with no tool (main opens the Barracks panel).
signal building_clicked(id: int)
## Right click while a tool is selected: main drops the tool.
signal tool_cancel_requested
## Left click on empty ground with no tool.
signal ground_clicked

var model: GridModel
var economy: Economy                ## optional: costs, population, influence
var catalog: BuildingCatalog
var territory: Territory            ## optional: draws the influence ring
var army: Node2D                    ## optional: army.gd (selection + orders)
## Optional: armies.gd (the flags). With it, the world flag is the only way to
## select soldiers; without it nothing about selection changes (bare test rigs).
var armies: Armies
## Optional: flags_view.gd, drawn above the units.
var flags: Node2D
## Optional: func(building id) -> String, the flag kind a Barracks pulls
## ("melee" / "ranged"). Unset = Shieldmen.
var flag_kind_for: Callable = Callable()
## Optional: building_hp.gd. Hurt buildings get an HP bar along their top
## edge; a hit shows the white flash sprite buildings/<id>_w.png for 2 frames.
var building_hp: RefCounted
var selected_type: Dictionary = {}  ## empty = no building tool
## Optional: func(cell) -> bool, asked on a right click / long press with no
## tool in hand, BEFORE the click becomes a move/attack order. True = it
## handled the click (a cleared cave sends the selected soldiers into its
## dungeon: dungeons.gd). The selection is never touched here.
var cave_handler: Callable = Callable()
var demolish := false               ## Demolish tool active
var ui_blockers: Array[Control] = []  ## mouse over any of these hides the highlight
## Screen row where the map ends when something sits under it (the portrait phone deck);
## a selection box stops there. INF = the whole window (desktop: unchanged).
var map_bottom := INF
## Village mode: func() -> {building id: {cap, share}} of THIS city (main.yard_shares),
## the piles in the yard of every 4x4 Storehouse. Unset = no piles.
var yard_shares: Callable = Callable()

var hover_cell: Vector2i = NO_CELL
var terrain: Node2D                 ## terrain_view.gd
var walkers: Node2D                 ## walkers.gd, drawn above the buildings
var carriers: Node2D                ## carriers.gd (village mode only: items to the Storehouse)
var animate := true:                ## false = freeze smoke, crops, water, walkers
	set(v):
		animate = v
		if walkers:
			walkers.animate = v
		if carriers:
			carriers.animate = v
			carriers.set_process(v and not carriers.carriers.is_empty())
		if terrain:
			terrain.animate = v
var anim_time := 0.0

var _drag: Drag = Drag.NONE
var _press_world := Vector2.ZERO     ## world px of the last left press
var _press_screen := Vector2.ZERO    ## ... and its window px (click vs drag)
var _press_slop := CLICK_SLOP        ## CLICK_SLOP_TOUCH when a finger pressed
var _press_on_map := false           ## the last left press was on the map (not the HUD)
var _pull_kind := ""                 ## the kind of the flag being pulled off a building
var _frame_lists: Dictionary = {}   ## "frames:<type>" -> every animation frame


func setup(p_model: GridModel, p_catalog: BuildingCatalog, biome := "") -> void:
	model = p_model
	catalog = p_catalog
	model.building_placed.connect(func(_id): queue_redraw())
	model.building_removed.connect(func(_id, _info): queue_redraw())
	terrain = TerrainScript.new()
	add_child(terrain)
	terrain.setup(model, biome)
	walkers = WalkersScript.new()
	walkers.setup(model, catalog)
	add_child(walkers)
	if preload("res://scripts/village.gd").on():
		carriers = CarriersScript.new()
		carriers.setup(walkers, model, catalog)
		add_child(carriers)   # above the walkers


func _process(delta: float) -> void:
	if not animate:
		return
	var tick_before := floori(anim_time * 8.0)
	anim_time += GameSpeed.real_delta(delta)   # water / sway animation keeps real seconds
	if floori(anim_time * 8.0) != tick_before:
		queue_redraw()   # 8 redraws a second is enough for every animation here


func _frame(count: int, fps: float, phase := 0.0) -> int:
	if count <= 1 or fps <= 0.0:
		return 0
	return floori(anim_time * fps + phase) % count


func _frames_for(type_id: String) -> Array[Texture2D]:
	var key := "frames:" + type_id
	if not _frame_lists.has(key):
		var list: Array[Texture2D] = []
		var first := _texture_for(type_id)
		if first:
			list.append(first)
			var art := catalog.sprite_of(type_id)
			var n := 1
			while ResourceLoader.exists(BUILDING_DIR + "%s_%d.png" % [art, n]):
				list.append(load(BUILDING_DIR + "%s_%d.png" % [art, n]))
				n += 1
		_frame_lists[key] = list
	return _frame_lists[key]


## N=1 E=2 S=4 W=8 for each side that has the same building type.
func neighbour_mask(info: Dictionary) -> int:
	var mask := 0
	var bits := [[Vector2i.UP, 1], [Vector2i.RIGHT, 2], [Vector2i.DOWN, 4], [Vector2i.LEFT, 8]]
	for b in bits:
		var other := model.building_at(info.origin + b[0])
		if other != GridModel.NO_BUILDING and model.get_building(other).type == info.type:
			mask |= b[1]
	return mask


## The piles standing in the yards right now (store_yards.gd): [{id, res, step, at}].
func yard_piles() -> Array:
	if not yard_shares.is_valid() or economy == null:
		return []
	var any := false
	for info in model.buildings_view().values():
		if catalog.get_type(str(info.type)).get("yard", false):
			any = true
			break
	if not any:
		return []
	return StoreYards.piles(model, catalog, economy.resources.ids, yard_shares.call())


func _texture_for(type_id: String) -> Texture2D:
	return Tex.tex(BUILDING_DIR + catalog.sprite_of(type_id) + ".png")


# --- Tools ------------------------------------------------------------------

func select_type(type: Dictionary) -> void:
	selected_type = type
	if not type.is_empty():
		demolish = false
	queue_redraw()


func set_demolish(on: bool) -> void:
	demolish = on
	if on:
		selected_type = {}
	queue_redraw()


func has_tool() -> bool:
	return demolish or not selected_type.is_empty()


## "" when the selected building may go at the hovered spot, else the reason.
func hover_reason() -> String:
	if hover_cell == NO_CELL or selected_type.is_empty():
		return "Nothing selected"
	if economy:
		return economy.check_place(selected_type, hover_cell)
	return "" if model.can_place(hover_cell, selected_type.size) else "Tiles blocked"


func hover_is_valid() -> bool:
	return hover_reason() == ""


func clear_hover() -> void:
	_set_hover(NO_CELL)


## Stop any drag (the pause menu opening mid-drag).
func cancel_drag() -> void:
	_drag = Drag.NONE
	_press_on_map = false
	if flags:
		flags.drag_id = 0
		flags.pull_kind = ""
	_pull_kind = ""
	clear_hover()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		if army:
			army.hover_uid = 0
		_press_on_map = false
		if _drag != Drag.FLAG_RING and _drag != Drag.FLAG_PULL:
			_drag = Drag.NONE
		clear_hover()


# --- Input ------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	# Hover and releases are tracked here (before the GUI eats them) so the
	# highlight hides over the toolbar and a drag never gets stuck on.
	if event is InputEventMouseMotion:
		var world: Vector2 = make_input_local(event).position
		if _drag == Drag.FLAG_RING and flags:
			flags.drag_pos = world
		elif _drag == Drag.FLAG_PULL and flags:
			flags.pull_pos = world
		if army:
			army.hover_uid = 0 if over_ui(event.position) else int(army.unit_at(world).get("uid", 0))
		if over_ui(event.position):
			clear_hover()
		else:
			_set_hover(_cell_at(world))
			if _drag == Drag.PLACE:
				_try_place()
			elif _drag == Drag.REMOVE:
				_try_remove()
	elif event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and _press_on_map:
			_press_on_map = false
			if _drag != Drag.PLACE and _drag != Drag.REMOVE:
				_finish_left(make_input_local(event).position, event.position, event.shift_pressed)
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_drag = Drag.NONE


func _unhandled_input(event: InputEvent) -> void:
	# Presses only arrive here if no UI control took them.
	if not (event is InputEventMouseButton and event.pressed):
		return
	var world: Vector2 = make_input_local(event).position
	_set_hover(_cell_at(world))
	if event.button_index == MOUSE_BUTTON_LEFT:
		if not selected_type.is_empty():
			_drag = Drag.PLACE
			_try_place()
		elif demolish:
			_drag = Drag.REMOVE
			_try_remove()
		else:
			_press_begin(world, event)
			get_viewport().set_input_as_handled()
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		_secondary(world, event.shift_pressed)
		get_viewport().set_input_as_handled()


## Right click (or a long press on a touch screen, see touch_input.gd) at
## window pixel `screen`.
func secondary_click(screen: Vector2, append_waypoint := false) -> void:
	_secondary(get_global_transform_with_canvas().affine_inverse() * screen, append_waypoint)


func _secondary(world: Vector2, append_waypoint := false) -> void:
	if has_tool():
		tool_cancel_requested.emit()
	elif cave_handler.is_valid() and cave_handler.call(_cell_at(world)):
		return   # a cleared cave took it (soldiers go down / "Select soldiers first")
	elif army and not army.selected_units().is_empty():
		var result: String = army.order_at(world, append_waypoint)
		match result:
			"wall_full":
				action_blocked.emit("Wall full: one soldier per section")
			"wall_partial":
				action_blocked.emit("Some soldiers could not reach a free wall section")
			"wall_no_access":
				action_blocked.emit("No clear ground access to that wall")


## `world` kept above the map's bottom edge (`map_bottom`, a screen row).
func _above_map_bottom(world: Vector2) -> Vector2:
	if map_bottom == INF:
		return world
	var limit := (get_global_transform_with_canvas().affine_inverse() * Vector2(0, map_bottom)).y
	return Vector2(world.x, minf(world.y, limit))


## A left press with no tool in hand: a flag starts its ring drag (and is
## selected), a Barracks starts pulling a flag, anything else waits for the
## release (a click) and a drag on open ground does nothing.
func _press_begin(world: Vector2, event: InputEvent) -> void:
	_press_world = world
	_press_screen = event.position
	_press_slop = CLICK_SLOP_TOUCH if event.device == InputEvent.DEVICE_ID_EMULATION else CLICK_SLOP
	_press_on_map = true
	var f: Dictionary = armies.flag_at(world) if armies else {}
	if not f.is_empty():
		_drag = Drag.FLAG_RING
		armies.select(int(f.id))
		if flags:
			flags.drag_id = int(f.id)
			flags.drag_pos = world
		return
	var cell := _cell_at(world)
	if cell != NO_CELL and armies:
		var id := model.building_at(cell)
		if id != GridModel.NO_BUILDING and catalog.get_type(str(model.get_building(id).type)).has("trains"):
			_drag = Drag.FLAG_PULL
			_pull_kind = str(flag_kind_for.call(id)) if flag_kind_for.is_valid() else "melee"
			# No free soldiers of that kind: there is no flag on the roof, and the
			# drag shows none. Letting go says why (armies.can_create).
			if flags and armies.free_count(_pull_kind) > 0:
				flags.pull_kind = _pull_kind
				flags.pull_pos = world
			return
	_drag = Drag.NONE


## The left button went up: a drag sizes the army / drops the pulled flag; a
## click selects the flag under it (already done on the press), opens a
## building, or clears the selection on open ground.
func _finish_left(world: Vector2, screen: Vector2, additive: bool) -> void:
	world = _above_map_bottom(world)
	var was := _drag
	_drag = Drag.NONE
	var dragged := screen.distance_to(_press_screen) > _press_slop
	if was == Drag.FLAG_RING:
		var id: int = flags.drag_id if flags else 0
		if flags:
			flags.drag_id = 0
		if dragged and armies and id != 0:
			var f: Dictionary = armies.flag_of(id)
			if not f.is_empty():
				var n: int = armies.size_for_distance(world.distance_to(armies.center_of(f.tile)))
				armies.resize(id, n)
		return
	if was == Drag.FLAG_PULL:
		var kind := _pull_kind
		_pull_kind = ""
		if flags:
			flags.pull_kind = ""
		if not dragged:
			_open_building_at(world)      # a tap on the Barracks is still "open it"
			return
		if armies:
			var tile := _cell_at(world)
			if tile == NO_CELL or not army.walkable(tile):
				action_blocked.emit("Drop the flag on open ground")
				return
			var why := armies.can_create(kind)
			if why != "":
				action_blocked.emit(why)
				return
			var f: Dictionary = armies.create(kind, tile, 1)
			if not f.is_empty():
				armies.select(int(f.id))
		return
	if dragged:
		return   # a drag on open ground: nothing (there is no box select any more)
	if additive:
		return
	_open_building_at(world)


## A click on a building opens it (main decides what), anywhere else is ground.
func _open_building_at(world: Vector2) -> void:
	var cell := _cell_at(world)
	var id := model.building_at(cell) if cell != NO_CELL else GridModel.NO_BUILDING
	if id != GridModel.NO_BUILDING:
		building_clicked.emit(id)
	else:
		if armies:
			armies.clear_selection()
		ground_clicked.emit()


func _try_place() -> void:
	if hover_cell == NO_CELL or selected_type.is_empty():
		return
	if economy:
		var reason := economy.try_place(selected_type, hover_cell)
		if reason != "":
			action_blocked.emit(reason)
	elif hover_is_valid():
		model.place(selected_type.id, hover_cell, selected_type.size)


func _try_remove() -> void:
	if hover_cell == NO_CELL:
		return
	if economy:
		var reason := economy.try_remove(hover_cell)
		if reason != "" and reason != "Nothing here":
			action_blocked.emit(reason)
	else:
		model.remove_at(hover_cell)


func over_ui(screen_pos: Vector2) -> bool:
	return UiKit.over_any(ui_blockers, screen_pos)


func _cell_at(local_pos: Vector2) -> Vector2i:
	var cell := Vector2i(floori(local_pos.x / TILE), floori(local_pos.y / TILE))
	return cell if model.in_bounds(cell) else NO_CELL


func _set_hover(cell: Vector2i) -> void:
	if cell != hover_cell:
		hover_cell = cell
		queue_redraw()


# --- Drawing ----------------------------------------------------------------

func _draw() -> void:
	if model == null:
		return
	var buildings := model.buildings_view()
	var overlays: Array = []   # [texture, position] drawn after every building
	for id in buildings:
		var info: Dictionary = buildings[id]
		var type := catalog.get_type(info.type)
		var rect := Rect2(Vector2(info.origin * TILE), Vector2(info.size * TILE))
		if type.get("wall", false):
			_draw_wall_section(info)
			if building_hp and building_hp.state.has(id) and building_hp.state[id].flash > 0:
				draw_rect(rect.grow(-1), Color.WHITE, false, 1.0)
			continue
		var working: bool = economy == null or economy.is_working(id)
		if type.has("underlay"):
			var u := Tex.tex(TERRAIN_DIR + "%s_%d.png" % [type.underlay, _frame(2, WATER_FPS)])
			if u:
				draw_texture_rect(u, rect, true)
		var tex: Texture2D = null
		if type.get("autotile", false):
			tex = Tex.tex(BUILDING_DIR + "%s_%d.png" % [info.type, neighbour_mask(info)])
		else:
			var frames := _frames_for(str(info.type))
			if not frames.is_empty():
				var f := _frame(frames.size(), float(type.get("anim_fps", 0)) if working else 0.0, id * 0.37)
				tex = frames[f]
		if type.has("fx") and type.fx is Dictionary:
			var fx: Dictionary = type.fx
			var n := int(fx.get("frames", 1))
			var ftex := Tex.tex(FX_DIR + "%s_%d.png" % [fx.get("sprite", ""), _frame(n, float(fx.get("fps", 4)), id * 0.5)])
			var off: Array = fx.get("offset", [0, 0])
			if ftex:
				overlays.append([ftex, rect.position + Vector2(off[0], off[1])])
		if building_hp and building_hp.state.has(id) and building_hp.state[id].flash > 0:
			var w := Tex.tex(BUILDING_DIR + "%s_w.png" % catalog.sprite_of(str(info.type)))
			if w:
				tex = w
		if tex:
			draw_texture_rect(tex, rect, false)
		else:
			var color: Color = type.get("color", Color.MAGENTA)
			draw_rect(rect.grow(-1), color)
			draw_rect(rect.grow(-1.5), color.darkened(0.55), false, 1.0)
			_draw_label(rect, str(type.get("name", info.type)), color)
		if armies != null:
			var roof := roof_flag_kind(id)
			if roof != "":
				_draw_roof_flag(rect, roof)
		if economy and not working and (type.has("produces") or int(type.get("workers", 0)) > 0):
			var dot := Color.RED if not economy.is_active(id) else Color("e6bf3e")
			draw_rect(Rect2(rect.position + Vector2(rect.size.x - 5, 2), Vector2(3, 3)), dot)
	for o in overlays:
		draw_texture(o[0], o[1])
	for p in yard_piles():
		var pt := Tex.tex(StoreYards.DIR + "%s_%d.png" % [p.res, p.step])
		if pt:
			draw_texture(pt, p.at)
	if building_hp:
		_draw_building_bars(buildings)

	_draw_ring()

	# Hover highlight
	if hover_cell == NO_CELL:
		return
	if selected_type.is_empty():
		var under := model.building_at(hover_cell)
		if demolish and under != GridModel.NO_BUILDING:
			var info := model.get_building(under)
			var r := Rect2(Vector2(info.origin * TILE), Vector2(info.size * TILE))
			draw_rect(r.grow(-0.5), COLOR_REMOVE, false, 1.0)
		elif demolish:
			draw_rect(Rect2(Vector2(hover_cell * TILE), Vector2(TILE, TILE)), COLOR_INVALID)
		elif under == GridModel.NO_BUILDING:
			draw_rect(Rect2(Vector2(hover_cell * TILE), Vector2(TILE, TILE)), COLOR_HOVER_EMPTY)
		return
	var tint := COLOR_VALID if hover_is_valid() else COLOR_INVALID
	for cell in model.footprint(hover_cell, selected_type.size):
		if model.in_bounds(cell):
			draw_rect(Rect2(Vector2(cell * TILE), Vector2(TILE, TILE)), tint)
	var outline := Rect2(Vector2(hover_cell * TILE), Vector2(selected_type.size * TILE))
	outline = outline.intersection(Rect2(Vector2(model.origin * TILE), Vector2(model.width, model.height) * TILE))
	draw_rect(outline.grow(-0.5), Color(tint, 1.0), false, 1.0)


## The kind of flag building `id` shows on its roof right now ("" = none: it
## has no free soldiers of the kind it trains, so there is nothing to pull).
func roof_flag_kind(id: int) -> String:
	if armies == null or id == GridModel.NO_BUILDING:
		return ""
	var trains: Array = catalog.get_type(str(model.get_building(id).type)).get("trains", [])
	if trains.is_empty():
		return ""
	return str(trains[0]) if armies.free_count(str(trains[0])) > 0 else ""


## A small flag on a training building's roof while it has free soldiers of its
## kind: drag from the building to pull it. No freemen, no flag.
func _draw_roof_flag(rect: Rect2, kind: String) -> void:
	var base := rect.position + Vector2(rect.size.x - 14, 10)
	draw_rect(Rect2(base + Vector2(0, -9), Vector2(1, 10)), Color("f4efe2"))
	draw_rect(Rect2(base + Vector2(1, -9), Vector2(1, 10)), Color("1a1420"))
	draw_rect(Rect2(base + Vector2(2, -9), Vector2(7, 6)), Color("1a1420"))
	draw_rect(Rect2(base + Vector2(3, -8), Vector2(5, 4)), Color(Armies.kind_colour(kind)))


## A pixel palisade section: buildings/<id>_<mask>.png from the connected
## section mask (made by tools/make_sprites.py `make_walls`, palette colours
## only). It stays within its tile, leaving a raised silhouette for archers.
func _draw_wall_section(info: Dictionary) -> void:
	var tex := Tex.tex(BUILDING_DIR + "%s_%d.png" % [info.type, neighbour_mask(info)])
	var at := Vector2(info.origin * TILE)
	if tex:
		draw_texture(tex, at)
	else:
		draw_rect(Rect2(at + Vector2(3, 3), Vector2(10, 11)), Color("a5703c"))


## HP bar (2 px, 1 px frame) along the top of every hurt building.
func _draw_building_bars(buildings: Dictionary) -> void:
	for id in building_hp.state:
		var s: Dictionary = building_hp.state[id]
		if s.hp >= s.max or not buildings.has(id):
			continue
		var info: Dictionary = buildings[id]
		var w := maxi(10, info.size.x * TILE - 6)
		var at := Vector2(info.origin * TILE) + Vector2(roundi((info.size.x * TILE - w) / 2.0), 2)
		var bar := Rect2(at, Vector2(w, 2))
		draw_rect(bar.grow(1), COLOR_BAR_BG)
		draw_rect(bar, COLOR_BAR_EMPTY)
		var fill := roundi(float(w) * s.hp / maxf(s.max, 1))
		if fill > 0:
			draw_rect(Rect2(at, Vector2(fill, 2)), COLOR_BAR_FILL)


## Influence ring: a 1 px line along every edge between an inside tile and an
## outside tile (drawn just inside the buildable area), with a dark 1 px line
## just outside it so it reads on any ground. Whole pixels only.
func _draw_ring() -> void:
	if territory == null:
		return
	var cells := territory.cells()
	if cells.is_empty():
		return
	var col := COLOR_RING if not selected_type.is_empty() else COLOR_RING_IDLE
	for cell in cells:
		var p := Vector2(cell * TILE)
		if not cells.has(cell + Vector2i.UP):
			draw_rect(Rect2(p.x, p.y - 1, TILE, 1), COLOR_RING_SHADE)
			draw_rect(Rect2(p.x, p.y, TILE, 1), col)
		if not cells.has(cell + Vector2i.DOWN):
			draw_rect(Rect2(p.x, p.y + TILE, TILE, 1), COLOR_RING_SHADE)
			draw_rect(Rect2(p.x, p.y + TILE - 1, TILE, 1), col)
		if not cells.has(cell + Vector2i.LEFT):
			draw_rect(Rect2(p.x - 1, p.y, 1, TILE), COLOR_RING_SHADE)
			draw_rect(Rect2(p.x, p.y, 1, TILE), col)
		if not cells.has(cell + Vector2i.RIGHT):
			draw_rect(Rect2(p.x + TILE, p.y, 1, TILE), COLOR_RING_SHADE)
			draw_rect(Rect2(p.x + TILE - 1, p.y, 1, TILE), col)


func _draw_label(rect: Rect2, text: String, bg: Color) -> void:
	var font := ThemeDB.fallback_font
	var font_size := 8
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > rect.size.x - 4:
		text = text.substr(0, 1)
	var fg := Color.BLACK if bg.get_luminance() > 0.5 else Color.WHITE
	var baseline := rect.position.y + rect.size.y * 0.5 + font_size * 0.35
	draw_string(font, Vector2(rect.position.x, baseline), text,
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, fg)
