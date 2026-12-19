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
##                       opens a Barracks. A first click on a Barracks /
##                       Archery Range also arms its roof flag (lifted); a
##                       second press on it grabs the flag and the drag sets the
##                       count: the release plants it, paid for and queued at
##                       that building. Dragging a placed flag onto its own
##                       military building disbands it and refunds its queue.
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
const LOOP_ATLAS := "res://assets/sprites/loops/atlas.png"   ## every loop frame (make_sprites.py)
const LOOP_ATLAS_MAP := "res://assets/sprites/loops/atlas.json" ## art -> [[x, y, w, h] a frame]
const WATER_FPS := 1.5
const CLICK_SLOP := 3.0     ## a left drag shorter than this (game px) is a click
## The same for a finger (the press came from "emulate mouse from touch"): a
## thumb wanders several css px between touching and lifting, which is 3+ game
## px at phone scales, so a tap on a building would turn into an empty box
## select and the building would not open.
const CLICK_SLOP_TOUCH := 8.0
const WalkersScript := preload("res://scripts/walkers.gd")
const CarriersScript := preload("res://scripts/carriers.gd")
const BuildersScript := preload("res://scripts/builders.gd")
const TerrainScript := preload("res://scripts/terrain_view.gd")
const WallAnchor := preload("res://scripts/wall_anchor.gd")
const COLOR_ANCHOR := Color(DuskColours.GOLD2, 0.7)   ## palette gold2, faint: anchor marks

const COLOR_VALID := Color(DuskColours.GREEN5, 0.45)
const COLOR_INVALID := Color(DuskColours.RED3, 0.45)
const COLOR_HOVER_EMPTY := Color(1, 1, 1, 0.18)
const COLOR_REMOVE := Color(DuskColours.RED3, 0.9)
## Dusk C-life (U4): the hovered tile is marked by four 2 px corner brackets
## that blink (palette white / gold2), never a filled square.
const COLOR_BRACKET := DuskColours.WHITE
const COLOR_BRACKET_GOLD := DuskColours.GOLD2
const BRACKET_LEN := 2.0
const COLOR_RING := DuskColours.WHITE       ## palette white: ring while building
const COLOR_RING_IDLE := DuskColours.GOLD1  ## palette gold1: ring otherwise
const COLOR_RING_SHADE := DuskColours.OUTLINE ## palette outline: 1 px outside the ring
const COLOR_BAR_BG := DuskColours.OUTLINE     ## building HP bar: frame
const COLOR_BAR_EMPTY := DuskColours.RED0  ## lost HP
const COLOR_BAR_FILL := DuskColours.GREEN4   ## HP left (same green as soldiers)
## A building site (stage C1), palette colours only until C4's sprites: the
## ground pad, its frame, the corner posts and the build-progress bar.
const COLOR_SITE_DIRT := DuskColours.BROWN2     ## palette brown2
const COLOR_SITE_FRAME := DuskColours.BROWN1    ## palette brown1
const COLOR_SITE_POST := DuskColours.BROWN3     ## palette brown3
const COLOR_SITE_BAR := DuskColours.GOLD2      ## palette gold2
const COLOR_SITE_BAR_BG := DuskColours.OUTLINE   ## palette outline

enum Drag { NONE, PLACE, REMOVE, FLAG_PULL, FLAG_MOVE }

## Why the last place/remove attempt failed ("Need 5W", "Outside influence"...).
signal action_blocked(reason: String)
## Something happened that is worth saying (an army disbanded, a hint).
signal action_done(text: String)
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
var wolf = null                     ## optional: wolf.gd, picked by a click and ordered by a right click
## Optional: armies.gd (the flags). With it, the world flag is the only way to
## select soldiers; without it nothing about selection changes (bare test rigs).
var armies: Armies
## Optional: barracks.gd, the queues and the pull's cap (free slots, stock,
## House room).
var barracks: Barracks
## The military building whose roof flag is lifted and waiting for the second
## press that grabs it (NO_BUILDING = none).
var armed_building: int = GridModel.NO_BUILDING
## Optional: flags_view.gd, drawn above the units.
var flags: Node2D
## Optional: func(building id) -> String, the flag kind a Barracks pulls
## ("melee" / "ranged"). Unset = Shieldmen.
var flag_kind_for: Callable = Callable()
## Optional: func(flag id), a left press on a world flag whose army is already
## selected (the second click: main brings the camera to it).
var flag_pressed: Callable = Callable()
## Optional: building_hp.gd. Hurt buildings get an HP bar along their top
## edge; a hit shows the white flash sprite buildings/<id>_w.png for 2 frames.
var building_hp: RefCounted
## Optional: construction.gd (stage C1). A building site is drawn as a dirt pad
## with a progress bar instead of a sprite (`draw_site`), flat on the ground.
var construction = null
var selected_type: Dictionary = {}  ## empty = no building tool
## Optional: func(cell) -> bool, asked on a right click / long press with no
## tool in hand, BEFORE the click becomes a move/attack order. True = it
## handled the click (a cleared cave sends the selected soldiers into its
## dungeon: dungeons.gd). The selection is never touched here.
var cave_handler: Callable = Callable()
var demolish := false               ## Demolish tool active
var ui_blockers: Array[Control] = []  ## mouse over any of these hides the highlight
## Screen row where the map ends when something sits under it (the portrait phone deck);
## orders stop there. INF = the whole window (desktop: unchanged).
var map_bottom := INF
## Village mode: func() -> {building id: {cap, share}} of THIS city (main.yard_shares),
## the piles in the yard of every 4x4 Storehouse. Unset = no piles.
var yard_shares: Callable = Callable()

var hover_cell: Vector2i = NO_CELL
## Dusk A-select: scripts/inspect.gd — what a plain click inspects (ring, panel,
## HP digits). null = no inspection (bare test rigs).
var inspect = null
## Optional: func(building id) -> bool, true for a building that opens a panel
## or arms its roof flag on a click today (main sets it: Den, Research,
## Barracks / Archery Range). Such a building keeps its own click; a unit under
## the point only wins over a building that does nothing on a click today.
var opens_on_click: Callable = Callable()
var terrain: Node2D                 ## terrain_view.gd
var walkers: Node2D                 ## walkers.gd, drawn above the buildings
var carriers: Node2D                ## carriers.gd (village mode only: items to the Storehouse)
var builders: Node2D                ## builders.gd (village mode only: the site builder, stage C2)
var animate := true:                ## false = freeze smoke, crops, water, walkers
	set(v):
		animate = v
		if walkers:
			walkers.animate = v
		if carriers:
			carriers.animate = v
			carriers.set_process(v and not carriers.carriers.is_empty())
		if builders:
			builders.animate = v
		if terrain:
			terrain.animate = v
var anim_time := 0.0
## Building site id -> the blocks the last draw showed (ALIVE stage 3 counted
## pixel rows; since the chunked build it is blocks, site_chunks.gd). Tests read
## it: the drawn build must equal the construction progress.
var drawn_reveal: Dictionary = {}
## impacts.gd (the town's): the dust where a block lands and its "tok". Optional.
var impacts: Node = null
## Chunked build (2026-12-14): site id -> blocks laid when last looked at, and
## site id -> {block index: seconds since it started to drop}.
var _site_seen: Dictionary = {}
var _site_drops: Dictionary = {}
var _site_order: Dictionary = {}   ## site id -> [origin, its blocks in laying order]
const DROP_PX := 3              ## a new block starts this many px above its place
const DROP_SECONDS := 0.2       ## and lands after this long (real seconds)
const PILE_PER_ITEM := 5.0      ## one item in a site's pile per this much material
const SITE_DIR := "res://assets/sprites/buildings/site_"
## ALIVE stage 5: ambience.gd while the ambience is built (the real game), else
## null. Its "loops" (data/ambience.json) give every building a small loop.
var ambience: Node = null
var drawn_loops: Dictionary = {}    ## building id -> loop frame the last draw showed (tests)
var drawn_fx := 0                   ## the old "fx" overlays (House smoke) the last draw showed
var _loop_view := Rect2()           ## the camera's view this draw (no area = draw all)
var _loop_ground: Array = []        ## [position, atlas region]: loops on flat pieces (roads, ponds)
var _loop_standing: Array = []      ## [position, atlas region]: every other loop
var _loop_atlas: Texture2D = null
## ALIVE stage 6: the wall tiles laid by the drag in hand (carried on to rock or
## water on release) and how many anchor marks the last draw showed (tests).
var _run: Array[Vector2i] = []
var drawn_anchor_marks := 0
var _loop_regions: Dictionary = {}  ## art -> [Rect2 a frame] in the atlas

var _drag: Drag = Drag.NONE
var _press_world := Vector2.ZERO     ## world px of the last left press
var _press_screen := Vector2.ZERO    ## ... and its window px (click vs drag)
var _press_slop := CLICK_SLOP        ## CLICK_SLOP_TOUCH when a finger pressed
var _press_on_map := false           ## the last left press was on the map (not the HUD)
var _pull_kind := ""                 ## the kind of the flag being pulled off a building
var _pull_building: int = GridModel.NO_BUILDING
var _pull_cap := 0                   ## most orders the building accepts now
var _pull_origin := Vector2.ZERO     ## its centre (the drag distance starts here)
var _cap_said := false               ## the "why it stopped" line was said once
var _flag_drag_id := 0               ## the placed flag being dragged (to disband)
var _flag_jump := false              ## this press jumped the camera: its release is not a click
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
		builders = BuildersScript.new()
		builders.setup(walkers, model, catalog, carriers)   # carriers: its depots() and route_for()
		add_child(builders)   # above the carriers


func _process(delta: float) -> void:
	_update_sites(GameSpeed.real_delta(delta), animate)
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
	if catalog.get_type(info.type).get("wall", false):
		mask |= WallAnchor.sides(model, info.origin)   # stage 6: a wall joins rock and water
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


## True while a left-button drag is in hand (a tool drag, a flag drag / pull).
func active_drag() -> bool:
	return _drag != Drag.NONE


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


## Stop any drag (the pause menu opening mid-drag) and put the roof flag down.
func cancel_drag() -> void:
	_drag = Drag.NONE
	_run.clear()
	_press_on_map = false
	_pull_building = GridModel.NO_BUILDING
	_pull_kind = ""
	_pull_cap = 0
	_cap_said = false
	_flag_drag_id = 0
	if flags:
		flags.pull_kind = ""
		flags.pull_count = 0
	if armed_building != GridModel.NO_BUILDING:
		armed_building = GridModel.NO_BUILDING
		queue_redraw()
	clear_hover()


## Put the armed roof flag down (the training panel closed, or a click landed
## elsewhere). An active pull is left alone: it owns its own state.
func disarm() -> void:
	if armed_building == GridModel.NO_BUILDING:
		return
	armed_building = GridModel.NO_BUILDING
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		if army:
			army.hover_uid = 0
		_press_on_map = false
		if _drag != Drag.FLAG_MOVE and _drag != Drag.FLAG_PULL:
			_drag = Drag.NONE
		clear_hover()


# --- Input ------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	# Hover and releases are tracked here (before the GUI eats them) so the
	# highlight hides over the toolbar and a drag never gets stuck on.
	if event is InputEventMouseMotion:
		var world: Vector2 = make_input_local(event).position
		if _drag == Drag.FLAG_PULL:
			_update_pull(world)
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
		if event.button_index == MOUSE_BUTTON_LEFT and _drag == Drag.PLACE:
			_finish_run()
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
			_run.clear()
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
	elif wolf != null and wolf.selected and (army == null or army.selected_units().is_empty()):
		var r: Dictionary = wolf.order_at(world)   # gather, attack, wreck, build or move (wolf.gd)
		if str(r.kind) == "":
			action_blocked.emit(str(r.text))
		else:
			action_done.emit(str(r.text))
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


## A left press with no tool in hand: a flag starts its drag (selects; dropped
## on its own military building it disbands), a military building is armed on
## the first press (its panel opens on release) and grabbed on the second, and
## anything else waits for the release (a click) and a drag on open ground does
## nothing.
func _press_begin(world: Vector2, event: InputEvent) -> void:
	_press_world = world
	_press_screen = event.position
	_press_slop = CLICK_SLOP_TOUCH if event.device == InputEvent.DEVICE_ID_EMULATION else CLICK_SLOP
	_press_on_map = true
	var f: Dictionary = armies.flag_at(world) if armies else {}
	if not f.is_empty():
		_drag = Drag.FLAG_MOVE
		_flag_drag_id = int(f.id)
		# Pressing the flag already selected: its release (no drag) moves the camera,
		# the same as the corner flag. A drag still disbands it, so this is decided
		# on the release (see _finish_left).
		_flag_jump = int(f.id) == armies.selected_id and flag_pressed.is_valid()
		armies.select(int(f.id))
		if inspect != null:
			inspect.clear()   # a flag selection replaces any inspection
		return
	var cell := _cell_at(world)
	if cell != NO_CELL and armies:
		var id := model.building_at(cell)
		if id != GridModel.NO_BUILDING and catalog.get_type(str(model.get_building(id).type)).has("trains"):
			if id == armed_building:
				_begin_pull(id, world)
			else:
				armed_building = id
				queue_redraw()
				action_done.emit(("Tap" if event.device == InputEvent.DEVICE_ID_EMULATION else "Press")
					+ " it again and drag the flag off its roof to recruit")
				_drag = Drag.NONE
			return
	if armed_building != GridModel.NO_BUILDING:
		armed_building = GridModel.NO_BUILDING
		queue_redraw()
	_drag = Drag.NONE


## The second press: grab the armed building's roof flag. The count follows the
## pointer's distance from the building's centre, capped at what it accepts now.
func _begin_pull(id: int, world: Vector2) -> void:
	_drag = Drag.FLAG_PULL
	_pull_building = id
	_pull_kind = str(flag_kind_for.call(id)) if flag_kind_for.is_valid() else "melee"
	_pull_origin = building_center(id)
	_pull_cap = barracks.accept_cap(id, _pull_kind) if barracks != null else 0
	_cap_said = false
	if flags:
		flags.pull_origin = _pull_origin
		flags.pull_kind = _pull_kind if _pull_cap > 0 else ""
		flags.pull_count = 0
	_update_pull(world)


func _update_pull(world: Vector2) -> void:
	if flags == null:
		return
	flags.pull_pos = world
	if _pull_cap <= 0:
		flags.pull_kind = ""
		flags.pull_count = 0
		return
	var want: int = armies.size_for_distance(world.distance_to(_pull_origin))
	var n := clampi(want, 1, mini(_pull_cap, Armies.MAX_ARMY))
	flags.pull_kind = _pull_kind
	flags.pull_count = n
	if want > _pull_cap and not _cap_said:
		_cap_said = true
		if barracks != null:
			action_blocked.emit(barracks.cap_reason(_pull_building, _pull_kind))


## The centre of building `id` in world pixels (a 2x2 building's middle).
func building_center(id: int) -> Vector2:
	var info := model.get_building(id)
	return Vector2(info.origin * TILE) + Vector2(info.size * TILE) / 2.0


## The left button went up: a drag plants the pulled flag / disbands a dragged
## one; a click on a flag selects it (already done on the press), on a building
## opens it, on open ground clears the selection.
func _finish_left(world: Vector2, screen: Vector2, additive: bool) -> void:
	world = _above_map_bottom(world)
	var was := _drag
	_drag = Drag.NONE
	var dragged := screen.distance_to(_press_screen) > _press_slop
	if was == Drag.FLAG_PULL:
		_finish_pull(world, dragged)
		return
	if was == Drag.FLAG_MOVE:
		var jump := _flag_jump and not dragged
		_flag_jump = false
		if jump:   # a click on the flag already selected: the camera goes to it
			var jid := _flag_drag_id
			_flag_drag_id = 0
			flag_pressed.call(jid)
			return
		_finish_flag_drag(world, dragged)
		return
	if dragged:
		return   # a drag on open ground: nothing (there is no box select any more)
	if additive:
		return
	if wolf != null and wolf.is_at(world):
		wolf.select(true)   # main lets the flag go and says how to order it
		return
	_open_building_at(world)


## The release of a pull: plant the flag, pay for and queue its orders at the
## building. A tap (no drag) keeps the roof flag armed and says what to do.
func _finish_pull(world: Vector2, dragged: bool) -> void:
	var bid := _pull_building
	var kind := _pull_kind
	var cap := _pull_cap
	var origin := _pull_origin
	_pull_building = GridModel.NO_BUILDING
	_pull_kind = ""
	_pull_cap = 0
	_cap_said = false
	if flags:
		flags.pull_kind = ""
		flags.pull_count = 0
	if not dragged:
		action_done.emit("Drag the flag to set the army's size")
		return
	armed_building = GridModel.NO_BUILDING
	queue_redraw()
	if barracks == null:
		action_blocked.emit("This building cannot train")
		return
	if cap <= 0:
		action_blocked.emit(barracks.cap_reason(bid, kind))
		return
	var tile := _cell_at(world)
	if tile == NO_CELL or not army.walkable(tile):
		action_blocked.emit("Drop the flag on open ground")
		return
	var n := clampi(armies.size_for_distance(world.distance_to(origin)), 1, mini(cap, Armies.MAX_ARMY))
	var f: Dictionary = armies.create_pending(kind, tile, n)
	if f.is_empty():
		action_blocked.emit("At most %d armies" % armies.max_armies)
		return
	var queued: int = barracks.enqueue_pull(bid, kind, n, int(f.id))
	if queued <= 0:
		armies.disband(int(f.id))
		action_blocked.emit(barracks.cap_reason(bid, kind))
		return
	if queued < n:
		armies.set_pending(int(f.id), queued)
		action_blocked.emit(barracks.cap_reason(bid, kind))
	armies.select(int(f.id))


## The release of a placed flag dragged somewhere: onto a military building
## that trains its kind it disbands, cancelling and refunding its queued orders.
func _finish_flag_drag(world: Vector2, dragged: bool) -> void:
	var id := _flag_drag_id
	_flag_drag_id = 0
	if not dragged or id == 0 or armies == null:
		return
	var f: Dictionary = armies.flag_of(id)
	if f.is_empty():
		return
	var cell := _cell_at(world)
	var bid := model.building_at(cell) if cell != NO_CELL else GridModel.NO_BUILDING
	var trains: Array = []
	if bid != GridModel.NO_BUILDING:
		trains = catalog.get_type(str(model.get_building(bid).type)).get("trains", [])
	if trains.has(str(f.kind)) and barracks != null:
		var refunded: int = barracks.cancel_army(id)
		var nm: String = armies.label(str(f.kind))
		armies.disband(id)
		action_done.emit("%s disbanded%s" % [nm, "" if refunded <= 0 else ": %d orders refunded" % refunded])
	else:
		action_done.emit("Drop the flag on %s to disband it" % armies.trained_at(str(f.kind)))


## A click with no tool in hand, after flags and the wolf: a building that
## opens a panel / arms its roof flag keeps doing that; else a unit under the
## point is inspected (red ring for enemies, gold for own: soldiers, villagers,
## the wolf — units win over a building that does nothing on a click today);
## else a building that does nothing today, a camp or a cave is inspected; else
## open ground clears the inspection and does the ground click of today.
func _open_building_at(world: Vector2) -> void:
	if wolf != null:
		wolf.select(false)
	var cell := _cell_at(world)
	var id := model.building_at(cell) if cell != NO_CELL else GridModel.NO_BUILDING
	if id != GridModel.NO_BUILDING and opens_on_click.is_valid() and bool(opens_on_click.call(id)):
		if inspect != null:
			inspect.pick_building(id, true)   # opened one: ring + HP digits while up
		building_clicked.emit(id)
		return
	if inspect != null and inspect.pick_unit(world):
		if armies:
			armies.clear_selection()
		ground_clicked.emit()
		return
	if id != GridModel.NO_BUILDING:
		if inspect != null:
			inspect.pick_building(id, false)
		building_clicked.emit(id)
		return
	if inspect != null and inspect.pick_place(world, cell):
		if armies:
			armies.clear_selection()
		ground_clicked.emit()
		return
	if inspect != null:
		inspect.clear()
	if armies:
		armies.clear_selection()
	ground_clicked.emit()


func _try_place() -> void:
	if hover_cell == NO_CELL or selected_type.is_empty():
		return
	var placed := false
	if economy:
		var reason := economy.try_place(selected_type, hover_cell)
		if reason != "":
			action_blocked.emit(reason)
		placed = reason == ""
	elif hover_is_valid():
		placed = model.place(selected_type.id, hover_cell, selected_type.size) != GridModel.NO_BUILDING
	if placed and _drag == Drag.PLACE and carries_on(selected_type):
		_run.append(hover_cell)


## True for a tool whose drag is carried on to rock or water (a Wall, a Stone
## Wall; not a Gate: that one goes where it is put).
func carries_on(type: Dictionary) -> bool:
	return bool(type.get("wall", false)) and not bool(type.get("gate", false)) \
		and Vector2i(type.get("size", Vector2i.ONE)) == Vector2i.ONE


## The drag ended: a run end with rock or water straight on, at most 2 free
## tiles away, is carried on to it (wall_anchor.gd). Each gap is all or
## nothing: every tile placeable and the whole gap paid for, else it stays open.
func _finish_run() -> void:
	var run: Array = _run.duplicate()
	_run.clear()
	var type := selected_type
	if run.is_empty() or not carries_on(type):
		return
	var free := func(c: Vector2i) -> bool:
		if economy:
			return economy.check_place(type, c) == ""
		return model.can_place(c, Vector2i.ONE)
	for gap in WallAnchor.extension(model, run, free):
		if economy:
			var cost: Dictionary = economy.cost_of(type)
			var total := {}
			for r in cost:
				total[r] = float(cost[r]) * gap.size()
			if not economy.resources.can_afford(total):
				action_blocked.emit("Need %s to reach the rock" % economy.amounts_text(economy.resources.missing(total)))
				continue
			for c in gap:
				economy.try_place(type, c)
		else:
			for c in gap:
				model.place(type.id, c, type.size)


func _try_remove() -> void:
	if hover_cell == NO_CELL:
		return
	if economy:
		var reason := economy.try_remove(hover_cell)
		if reason != "" and reason != "Nothing here":
			action_blocked.emit(reason)
	else:
		model.remove_at(hover_cell)


## What the Demolish hover box marks under hover_cell: "building", "tree" (Dusk
## B-fixes: trees can be demolished) or "none" (the red "nothing here" square).
## "none" too while Demolish is off or the hover is off the map.
func demolish_hover() -> String:
	if not demolish or hover_cell == NO_CELL:
		return "none"
	if model.building_at(hover_cell) != GridModel.NO_BUILDING:
		return "building"
	if economy != null and economy.has_tree(hover_cell):
		return "tree"
	return "none"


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

## Dusk C-life (U4): the eight 2 px bars of the four corner brackets around `r`
## (two per corner: one 2 x 1, one 1 x 2).
func bracket_rects(r: Rect2) -> Array:
	var l := BRACKET_LEN
	var x0 := roundf(r.position.x)
	var y0 := roundf(r.position.y)
	var x1 := roundf(r.end.x)
	var y1 := roundf(r.end.y)
	return [
		Rect2(x0, y0, l, 1), Rect2(x0, y0, 1, l),
		Rect2(x1 - l, y0, l, 1), Rect2(x1 - 1, y0, 1, l),
		Rect2(x0, y1 - 1, l, 1), Rect2(x0, y1 - l, 1, l),
		Rect2(x1 - l, y1 - 1, l, 1), Rect2(x1 - 1, y1 - l, 1, l),
	]


func _draw_brackets(r: Rect2, col: Color) -> void:
	for b in bracket_rects(r):
		draw_rect(b, col)


func _draw() -> void:
	if model == null:
		return
	var buildings := model.buildings_view()
	drawn_reveal.clear()
	drawn_loops.clear()
	drawn_fx = 0
	_loop_ground.clear()
	_loop_standing.clear()
	_loop_view = Rect2()
	if loops_on() and ambience.main != null and ambience.main.get("camera") != null:
		_loop_view = ambience.view_rect().grow(TILE)
	var overlays: Array = []   # [texture, position] drawn after every building
	# Ground-level pieces first (roads, ponds), then every shadow, then the
	# standing buildings: a shadow falls across a road but never over a roof
	# (buildings are drawn in id order, not top to bottom).
	for id in buildings:
		if is_flat(buildings[id]):
			_draw_building(id, buildings[id], overlays)
	_draw_loop_batch(_loop_ground)
	for id in buildings:
		_draw_building_shadow(id, buildings[id])
	for id in buildings:
		if not is_flat(buildings[id]):
			_draw_building(id, buildings[id], overlays)
	for o in overlays:
		draw_texture(o[0], o[1])
	_draw_loop_batch(_loop_standing)
	for p in yard_piles():
		var pt := Tex.tex(StoreYards.DIR + "%s_%d.png" % [p.res, p.step])
		if pt:
			draw_texture(pt, p.at)
	if building_hp:
		_draw_building_bars(buildings)
	_draw_anchor_marks()

	_draw_ring()

	# Hover highlight
	if hover_cell == NO_CELL:
		return
	if selected_type.is_empty():
		var under := model.building_at(hover_cell)
		var kind := demolish_hover()
		if kind == "building":
			var info := model.get_building(under)
			var r := Rect2(Vector2(info.origin * TILE), Vector2(info.size * TILE))
			draw_rect(r.grow(-0.5), COLOR_REMOVE, false, 1.0)
		elif kind == "tree":   # Dusk B-fixes: a tree can be demolished, so it gets the remove outline
			draw_rect(Rect2(Vector2(hover_cell * TILE), Vector2(TILE, TILE)).grow(-0.5), COLOR_REMOVE, false, 1.0)
		elif demolish:
			draw_rect(Rect2(Vector2(hover_cell * TILE), Vector2(TILE, TILE)), COLOR_INVALID)
		elif under == GridModel.NO_BUILDING:
			# U4: four 2 px corner brackets that blink instead of a filled square.
			var bc := COLOR_BRACKET
			if Look.motion() and animate:
				bc.a = 0.6 + 0.4 * (0.5 + 0.5 * sin(anim_time * TAU * 1.6))
			_draw_brackets(Rect2(Vector2(hover_cell * TILE), Vector2(TILE, TILE)), bc)
		return
	var base_tint := COLOR_VALID if hover_is_valid() else COLOR_INVALID
	# D3: the fill breathes at the redraw clock above (8 a second) so the spot
	# under the cursor reads as live; the outline stays solid. Frozen with the
	# rest of the animation (animate = false) and off under Reduce motion.
	var tint := base_tint
	if Look.motion() and animate:
		tint.a = base_tint.a * (0.68 + 0.32 * (0.5 + 0.5 * sin(anim_time * TAU * 1.6)))
	for cell in model.footprint(hover_cell, selected_type.size):
		if model.in_bounds(cell):
			draw_rect(Rect2(Vector2(cell * TILE), Vector2(TILE, TILE)), tint)
	var outline := Rect2(Vector2(hover_cell * TILE), Vector2(selected_type.size * TILE))
	outline = outline.intersection(Rect2(Vector2(model.origin * TILE), Vector2(model.width, model.height) * TILE))
	draw_rect(outline.grow(-0.5), Color(base_tint, 1.0), false, 1.0)
	# U4: corner brackets on the hovered tile (gold when it may go there, red when not).
	var bcol := COLOR_BRACKET_GOLD if hover_is_valid() else COLOR_REMOVE
	if Look.motion() and animate:
		bcol.a = (0.6 + 0.4 * (0.5 + 0.5 * sin(anim_time * TAU * 1.6))) * (1.0 if hover_is_valid() else 0.9)
	_draw_brackets(Rect2(Vector2(hover_cell * TILE), Vector2(TILE, TILE)), bcol)


## A piece that lies on the ground (road, pond: autotiled, not a wall; a
## building site). It casts no shadow, and shadows of the buildings beside it
## fall across it.
func is_flat(info: Dictionary) -> bool:
	if construction != null and construction.is_site_type(str(info.type)):
		return true
	var type := catalog.get_type(info.type)
	return type.get("autotile", false) and not type.get("wall", false)


## The sprite building `id` shows this frame (animation frame, autotile piece or
## its white hit flash); null when the art is missing.
func building_texture(id: int, info: Dictionary, working := true) -> Texture2D:
	var type := catalog.get_type(info.type)
	var tex: Texture2D = null
	if type.get("autotile", false):
		tex = Tex.tex(BUILDING_DIR + "%s_%d.png" % [info.type, neighbour_mask(info)])
	else:
		var frames := _frames_for(str(info.type))
		if not frames.is_empty():
			var f := _frame(frames.size(), float(type.get("anim_fps", 0)) if working else 0.0, id * 0.37)
			tex = frames[f]
	if building_hp and building_hp.state.has(id) and building_hp.state[id].flash > 0:
		var w := Tex.tex(BUILDING_DIR + "%s_w.png" % catalog.sprite_of(str(info.type)))
		if w:
			tex = w
	return tex


## The see-through shadow of a standing building (walls keep their own baked
## shade; flat pieces cast none).
func _draw_building_shadow(id: int, info: Dictionary) -> void:
	if is_flat(info) or catalog.get_type(info.type).get("wall", false):
		return
	var working: bool = economy == null or economy.is_working(id)
	var tex := building_texture(id, info, working)
	if tex:
		Tex.draw_shadow(self, tex, Rect2(Vector2(info.origin * TILE), Vector2(info.size * TILE)))


func _draw_building(id: int, info: Dictionary, overlays: Array) -> void:
	var type := catalog.get_type(info.type)
	var rect := Rect2(Vector2(info.origin * TILE), Vector2(info.size * TILE))
	if construction != null and construction.is_site(id):
		_draw_site(id, rect)   # stage C1: a dirt pad with a build-progress bar
		return
	if type.get("wall", false):
		_draw_wall_section(info)
		_add_loop(id, info, rect)
		if building_hp and building_hp.state.has(id) and building_hp.state[id].flash > 0:
			draw_rect(rect.grow(-1), DuskColours.WHITE, false, 1.0)
		return
	var working: bool = economy == null or economy.is_working(id)
	if type.has("underlay"):
		var u := Tex.tex(TERRAIN_DIR + "%s_%d.png" % [type.underlay, _frame(2, WATER_FPS)])
		if u:
			draw_texture_rect(u, rect, true)
	var tex := building_texture(id, info, working)
	if type.has("fx") and type.fx is Dictionary and loop_spec(id).is_empty():
		var fx: Dictionary = type.fx   # the old House smoke: its loop takes over while loops run
		var n := int(fx.get("frames", 1))
		var ftex := Tex.tex(FX_DIR + "%s_%d.png" % [fx.get("sprite", ""), _frame(n, float(fx.get("fps", 4)), id * 0.5)])
		var off: Array = fx.get("offset", [0, 0])
		if ftex:
			overlays.append([ftex, rect.position + Vector2(off[0], off[1])])
			drawn_fx += 1
	if tex:
		draw_texture_rect(tex, rect, false)
		_add_loop(id, info, rect)
	else:
		var color: Color = type.get("color", DuskColours.PURPLE)
		draw_rect(rect.grow(-1), color)
		draw_rect(rect.grow(-1.5), color.darkened(0.55), false, 1.0)
		_draw_label(rect, str(type.get("name", info.type)), color)
	if armies != null:
		var roof := roof_flag_kind(id)
		if roof != "":
			var avail := 0
			if barracks != null and roof != "":
				avail = mini(barracks.accept_cap(id, roof), Armies.MAX_ARMY)
			_draw_roof_flag(rect, roof, id == armed_building, avail)
	if economy and not working and (type.has("produces") or int(type.get("workers", 0)) > 0):
		var dot := DuskColours.RED3 if not economy.is_active(id) else DuskColours.GOLD2
		draw_rect(Rect2(rect.position + Vector2(rect.size.x - 5, 2), Vector2(3, 3)), dot)


## The kind of flag building `id` shows on its roof ("" = none: it is not a
## training building). The flag means "an army can be pulled out of here"; the
## pull's cap is what the building accepts now, said on the status line.
func roof_flag_kind(id: int) -> String:
	if armies == null or id == GridModel.NO_BUILDING:
		return ""
	var trains: Array = catalog.get_type(str(model.get_building(id).type)).get("trains", [])
	return str(trains[0]) if not trains.is_empty() else ""


## A small flag on a training building's roof: press the building twice and drag
## to pull it. While the building is armed the flag stands lifted (ready).
## The roof flag over a military building, with the number of soldiers it can
## hand over right now (`avail`: the pull's cap), so the flag alone says what
## the building has. No panel, no queue.
func _draw_roof_flag(rect: Rect2, kind: String, armed := false, avail := 0) -> void:
	var base := rect.position + Vector2(rect.size.x - 14, 10)
	if armed:
		base += Vector2(0, -3)
	draw_rect(Rect2(base + Vector2(0, -9), Vector2(1, 10)), DuskColours.WHITE)
	draw_rect(Rect2(base + Vector2(1, -9), Vector2(1, 10)), DuskColours.OUTLINE)
	draw_rect(Rect2(base + Vector2(2, -9), Vector2(7, 6)), DuskColours.OUTLINE)
	draw_rect(Rect2(base + Vector2(3, -8), Vector2(5, 4)), Color(Armies.kind_colour(kind)))
	if armed:
		draw_rect(Rect2(base + Vector2(-2, 0), Vector2(5, 1)), Color(1, 1, 1, 0.9))
		draw_rect(Rect2(base + Vector2(-1, -10), Vector2(1, 10)), Color(1, 1, 1, 0.5))
	if avail > 0 and army != null:
		var text := str(avail)
		var w: int = army.text_width(text)
		army._draw_text(text, base + Vector2(-w - 3, -3), self)


## While a wall tool is in hand: a faint gold 6 px line, 2 px in from each side
## of a free tile that touches rock or water (a wall there joins it; gold shows
## on grass, snow and ash alike), the visible tiles only.
func _draw_anchor_marks() -> void:
	drawn_anchor_marks = 0
	if not bool(selected_type.get("wall", false)):
		return
	var vr: Rect2 = get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	var r := Rect2i(Vector2i(floori(vr.position.x / TILE) - 1, floori(vr.position.y / TILE) - 1),
		Vector2i(ceili(vr.size.x / TILE) + 3, ceili(vr.size.y / TILE) + 3))
	for mk in WallAnchor.marks(model, r):
		var at := Vector2(Vector2i(mk[0]) * TILE)
		var s := int(mk[1])
		if s & 1:
			draw_rect(Rect2(at + Vector2(5, 2), Vector2(6, 1)), COLOR_ANCHOR)
		if s & 2:
			draw_rect(Rect2(at + Vector2(13, 5), Vector2(1, 6)), COLOR_ANCHOR)
		if s & 4:
			draw_rect(Rect2(at + Vector2(5, 13), Vector2(6, 1)), COLOR_ANCHOR)
		if s & 8:
			draw_rect(Rect2(at + Vector2(2, 5), Vector2(1, 6)), COLOR_ANCHOR)
		drawn_anchor_marks += 1


# --- ALIVE stage 5: building loops -------------------------------------------------

## True while the ambience runs (Settings > Ambience; never in a -s script).
func loops_on() -> bool:
	return ambience != null and ambience.enabled


## Building `id`'s loop in data/ambience.json "loops" (by the sprite its type
## shows), or {} when loops are off or it has none.
func loop_spec(id: int) -> Dictionary:
	if not loops_on():
		return {}
	var info: Dictionary = model.buildings_view().get(id, {})
	if info.is_empty():
		return {}
	var loops: Dictionary = ambience.cfg.get("loops", {})
	return loops.get(catalog.sprite_of(str(info.type)), {})


## Where in its loop building `id` starts (0..1, from its id): no two neighbours
## puff or wave together.
func loop_phase(id: int) -> float:
	return fposmod(float(id) * 0.618034, 1.0)


## True when building `id`'s tile carries its loop: "every": N picks about one
## tile in N (roads, ponds, wall lines) from the tile, so it stays put.
func has_loop_tile(id: int) -> bool:
	var every := int(loop_spec(id).get("every", 1))
	if every <= 1:
		return true
	var o: Vector2i = model.buildings_view().get(id, {}).get("origin", Vector2i.ZERO)
	return absi(hash(Vector2i(o.x * 131 + 17, o.y * 71 + 5))) % every == 0


## The frame building `id`'s loop shows at time `t` (anim_time seconds), -1 for
## none: loops off, a site, a producer that is not busy, a tile without one.
func loop_frame_at(id: int, t: float) -> int:
	var spec := loop_spec(id)
	if spec.is_empty():
		return -1
	if construction != null and construction.is_site(id):
		return -1
	var type := catalog.get_type(str(model.buildings_view()[id].type))
	if (type.has("produces") or int(type.get("workers", 0)) > 0) and economy != null and not economy.is_busy(id):
		return -1
	if not has_loop_tile(id):
		return -1
	var n := maxi(int(spec.get("frames", 1)), 1)
	var s := maxf(float(spec.get("frame_s", 0.5)), 0.05)
	return posmod(floori(t / s + loop_phase(id) * n), n)


## The frame building `id`'s loop shows now (-1 = none).
func loop_frame(id: int) -> int:
	return loop_frame_at(id, anim_time)


## Frame `f` of loop art `art` in the atlas (no area = missing).
func loop_region(art: String, f: int) -> Rect2:
	if _loop_atlas == null:
		_loop_atlas = Tex.tex(LOOP_ATLAS)
		var d = JSON.parse_string(FileAccess.get_file_as_string(LOOP_ATLAS_MAP))
		if d is Dictionary:
			for a in d:
				var list: Array = []
				for r in d[a]:
					list.append(Rect2(r[0], r[1], r[2], r[3]))
				_loop_regions[a] = list
	var frames: Array = _loop_regions.get(art, [])
	return frames[f] if f >= 0 and f < frames.size() else Rect2()


## Queues building `id`'s loop frame at each of its places (skipped off the
## screen). Every loop comes from one atlas texture: one draw call for them all.
func _add_loop(id: int, info: Dictionary, rect: Rect2) -> void:
	if not loops_on():
		return
	if _loop_view.has_area() and not _loop_view.intersects(rect):
		return
	var f := loop_frame(id)
	if f < 0:
		return
	var spec := loop_spec(id)
	var region := loop_region(str(spec.get("art", "")), f)
	if _loop_atlas == null or not region.has_area():
		return
	var batch := _loop_ground if is_flat(info) else _loop_standing
	for at in spec.get("at", []):
		batch.append([rect.position + Vector2(int(at[0]), int(at[1])), region])
	drawn_loops[id] = f


func _draw_loop_batch(batch: Array) -> void:
	for b in batch:
		draw_texture_rect_region(_loop_atlas, Rect2(b[0], b[1].size), b[1])


## A pixel palisade section: buildings/<id>_<mask>.png from the connected
## section mask (made by tools/make_sprites.py `make_walls`, palette colours
## only). It stays within its tile, leaving a raised silhouette for archers.
func _draw_wall_section(info: Dictionary) -> void:
	var tex := Tex.tex(BUILDING_DIR + "%s_%d.png" % [info.type, neighbour_mask(info)])
	var at := Vector2(info.origin * TILE)
	if tex:
		draw_texture(tex, at)
	else:
		draw_rect(Rect2(at + Vector2(3, 3), Vector2(10, 11)), DuskColours.BROWN3)


## A building site built in chunks (Jamie, 2026-12-14; ALIVE stage 3 revealed
## pixel rows, stage C1 drew a plain dirt pad). From the ground up: the
## foundation (the target's own site_<id>_base.png, else a dirt pad with a
## frame), a faint outline of the finished building, the scaffold (the target's
## own site_<id>_scaffold.png, else the one of its size) in every block not yet
## laid, the laid blocks of the target's sprite (a new one drops DROP_PX into
## place), the pile of delivered material waiting to be laid, and the 2 px
## progress bar. Whole pixels, flat on the ground (no shadow).
func _draw_site(id: int, rect: Rect2) -> void:
	var tex := site_texture(id)
	var target := str(construction.record_of(id).get("target", ""))
	var base := Tex.tex(SITE_DIR + target + "_base.png") if ResourceLoader.exists(SITE_DIR + target + "_base.png") else null
	if base:
		draw_texture_rect(base, rect, false)
	else:
		draw_rect(rect, COLOR_SITE_DIRT)
		draw_rect(rect, COLOR_SITE_FRAME, false, 1.0)
	var blocks := site_blocks(id)
	var laid := site_laid(id)
	drawn_reveal[id] = laid
	if tex:
		draw_texture_rect(tex, rect, false, Color(1, 1, 1, 0.3))   # what it will be
	var scaffold := _scaffold_for(target, rect.size)
	var drops: Dictionary = _site_drops.get(id, {})
	var scale := rect.size / (tex.get_size() if tex else rect.size)
	for i in blocks.size():
		var b: Rect2i = blocks[i]
		var dst := Rect2(rect.position + Vector2(b.position) * scale, Vector2(b.size) * scale)
		if i >= laid:
			if scaffold:
				draw_texture_rect_region(scaffold, dst, Rect2(b))
			continue
		if tex:
			dst.position.y -= drop_offset(float(drops.get(i, DROP_SECONDS)))
			draw_texture_rect_region(tex, dst, Rect2(b))
		else:
			draw_rect(dst, COLOR_SITE_POST)
	_draw_site_pile(id, rect)
	var x0 := int(rect.position.x)
	var x1 := int(rect.end.x) - 1
	var y1 := int(rect.end.y) - 1
	var bar := Rect2(Vector2(x0 + 2, y1 - 2), Vector2(x1 - x0 - 3, 2))
	draw_rect(bar, COLOR_SITE_BAR_BG)
	var fill := floori(bar.size.x * construction.fraction(id))
	if fill > 0:
		draw_rect(Rect2(bar.position, Vector2(fill, 2)), COLOR_SITE_BAR)
	if building_hp and building_hp.state.has(id) and building_hp.state[id].flash > 0:
		draw_rect(rect.grow(-1), DuskColours.WHITE, false, 1.0)


## The scaffold over a site's unbuilt blocks: the target's own, else its size's.
func _scaffold_for(target: String, px: Vector2) -> Texture2D:
	var own := SITE_DIR + target + "_scaffold.png"
	if ResourceLoader.exists(own):
		return Tex.tex(own)
	var size := SITE_DIR + "scaffold_%dx%d.png" % [roundi(px.x / TILE), roundi(px.y / TILE)]
	return Tex.tex(size) if ResourceLoader.exists(size) else null


## The material waiting on site `id` along its bottom-left, a few items per kind.
func _draw_site_pile(id: int, rect: Rect2) -> void:
	var pile := site_pile(id)
	if pile.is_empty() or builders == null:
		return
	var x := rect.position.x + 2.0
	var y := rect.end.y - 4.0
	for r in pile:
		var item: Texture2D = builders._items.get(str(construction.cfg.get("builder_items", {}).get(r, "")))
		if item == null:
			continue
		for k in int(pile[r]):
			var at := Vector2(x, y - item.get_height())
			if at.x + item.get_width() > rect.end.x - 2.0:
				x = rect.position.x + 2.0
				y -= 3.0
				at = Vector2(x, y - item.get_height())
			draw_texture(item, at.round())
			x += item.get_width() - 2.0


## Site `id`'s blocks in laying order (site_chunks.gd): [] for anything else.
func site_blocks(id: int) -> Array:
	if construction == null or not construction.is_site(id):
		return []
	var origin := Vector2i(construction.record_of(id).get("origin", Vector2i.ZERO))
	var hit: Array = _site_order.get(id, [])
	if hit.is_empty() or hit[0] != origin:
		hit = [origin, SiteChunks.order(SiteChunks.blocks_of(site_texture(id)), origin)]
		_site_order[id] = hit
	return hit[1]


## How many of site `id`'s blocks stand: floor(N x progress), never past what
## was delivered. 0 for anything not a site.
func site_laid(id: int) -> int:
	if construction == null or not construction.is_site(id):
		return 0
	return SiteChunks.laid(site_blocks(id).size(), construction.fraction(id), construction.delivered_fraction(id))


## Blocks of site `id` still dropping: {block index: seconds since it started}.
func site_drops(id: int) -> Dictionary:
	return _site_drops.get(id, {})


## How high (px) a block is `age` seconds after it started to drop.
func drop_offset(age: float) -> int:
	return clampi(ceili(DROP_PX * (1.0 - age / DROP_SECONDS)), 0, DROP_PX)


## Delivered material not yet laid into site `id`: {resource: items to draw},
## one item per PILE_PER_ITEM (rounded), at most 6 in all.
func site_pile(id: int) -> Dictionary:
	var out := {}
	if construction == null or not construction.is_site(id):
		return out
	var rec: Dictionary = construction.record_of(id)
	var n := site_blocks(id).size()
	var used := float(site_laid(id)) / float(n) if n > 0 else 0.0
	var left := 6
	for r in rec.get("delivered", {}):
		var waiting := float(rec.delivered[r]) - float(rec.cost.get(r, 0)) * used
		var items := mini(floori((waiting + PILE_PER_ITEM * 0.5) / PILE_PER_ITEM), left)
		if items > 0:
			out[r] = items
			left -= items
	return out


## Every frame: a site that gained blocks drops them in with a dust puff and a
## soft "tok" (sfx.gd limits it); a site seen for the first time (a load, a
## fresh site) takes its blocks as they are, without the show. `show` false
## (animation off): just keep count.
func _update_sites(delta: float, show: bool) -> void:
	if construction == null:
		return
	var dropping := false
	for id in _site_drops.keys():
		if not construction.is_site(id):
			_site_drops.erase(id)
			continue
		var d: Dictionary = _site_drops[id]
		for i in d.keys():
			d[i] = float(d[i]) + delta
			if float(d[i]) >= DROP_SECONDS:
				d.erase(i)
		if d.is_empty():
			_site_drops.erase(id)
		else:
			dropping = true
	for id in _site_seen.keys():
		if not construction.is_site(id):
			_site_seen.erase(id)
			_site_order.erase(id)
	for id in construction.sites:
		var now := site_laid(id)
		var was := int(_site_seen.get(id, -1))
		_site_seen[id] = now
		if was < 0 or now <= was or not show:
			continue
		var d: Dictionary = _site_drops.get(id, {})
		for i in range(was, now):
			d[i] = 0.0
		_site_drops[id] = d
		dropping = true
		var info := model.get_building(id)
		var blocks := site_blocks(id)
		if impacts and not info.is_empty() and now - 1 < blocks.size():
			var b: Rect2i = blocks[now - 1]
			var at := Vector2(info.origin * TILE) + Vector2(b.position) + Vector2(b.size.x * 0.5, b.size.y)
			impacts.spawn("builddust", at)
			if impacts.get("sfx"):
				impacts.sfx.play("tok", at)
	if dropping:
		queue_redraw()


## The sprite a site reveals: its target's first frame (null with no art).
func site_texture(id: int) -> Texture2D:
	if construction == null or not construction.is_site(id):
		return null
	var target: String = str(construction.record_of(id).get("target", ""))
	if target == "":
		return null
	var frames := _frames_for(target)
	return frames[0] if not frames.is_empty() else null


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
	var font_size := UiKit.FONT_SIZE
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > rect.size.x - 4:
		text = text.substr(0, 1)
	var fg := DuskColours.OUTLINE if bg.get_luminance() > 0.5 else DuskColours.WHITE
	var baseline := rect.position.y + rect.size.y * 0.5 + font_size * 0.35
	draw_string(font, Vector2(rect.position.x, baseline), text,
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, fg)
