extends Node2D
## Draws a dungeon's stone floor, walls, blood stains, stair and door, and
## turns mouse input into selection and orders for that dungeon's army (the
## same rules as the town, without building):
##   left click soldier     select his party
##   left drag              selection box
##   right click            move / attack (the door too) with soldiers selected
## Input is only on while this dungeon is the one being viewed (dungeons.gd
## switches it). Positions are world pixels, like grid_view.gd.
## Walls: a wall tile with floor (or the door) below it shows its brick face,
## other wall tiles show the dark rock top.

const TILE := 16
const DIR := "res://assets/sprites/dungeon/"
const Tex := preload("res://scripts/tex_cache.gd")
const UiKit := preload("res://scripts/ui_kit.gd")
const CLICK_SLOP := 3.0
const CLICK_SLOP_TOUCH := 8.0   ## a finger's tap wanders more (grid_view.gd)
const NO_CELL := Vector2i(-1, -1)

var dungeon: Node2D             ## dungeon.gd
var ui_blockers: Array[Control] = []
var map_bottom := INF           ## screen row where the map ends (portrait deck below); see grid_view.gd
var animate := true             ## impacts.gd reads this (false = frozen)
var hover_cell := NO_CELL
var _boxing := false
var _box_start := Vector2.ZERO
var _box_start_screen := Vector2.ZERO
var _box_slop := CLICK_SLOP


func setup(p_dungeon: Node2D) -> void:
	dungeon = p_dungeon
	set_active(false)


## Input on/off (only the viewed world listens).
func set_active(on: bool) -> void:
	set_process_input(on)
	set_process_unhandled_input(on)
	if not on:
		cancel_drag()


func _tex(file: String) -> Texture2D:
	return Tex.tex(DIR + file)


# --- Input --------------------------------------------------------------------

func cancel_drag() -> void:
	_boxing = false
	if dungeon and dungeon.army:
		dungeon.army.box_rect = Rect2()
	clear_hover()


func clear_hover() -> void:
	hover_cell = NO_CELL
	if dungeon and dungeon.army:
		dungeon.army.hover_uid = 0


func over_ui(screen_pos: Vector2) -> bool:
	return UiKit.over_any(ui_blockers, screen_pos)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		clear_hover()


func _input(event: InputEvent) -> void:
	var army: Node2D = dungeon.army
	if event is InputEventMouseMotion:
		var world: Vector2 = make_input_local(event).position
		if _boxing:
			army.box_rect = Rect2(_box_start, Vector2.ZERO).expand(_above_map_bottom(world))
		if over_ui(event.position):
			clear_hover()
		else:
			army.hover_uid = int(army.unit_at(world).get("uid", 0))
			hover_cell = Vector2i(floori(world.x / TILE), floori(world.y / TILE))
	elif event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and _boxing:
			_finish_box(make_input_local(event).position, event.position, event.shift_pressed)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed):
		return
	var world: Vector2 = make_input_local(event).position
	if event.button_index == MOUSE_BUTTON_LEFT:
		_boxing = true
		_box_start = world
		_box_start_screen = event.position
		_box_slop = CLICK_SLOP_TOUCH if event.device == InputEvent.DEVICE_ID_EMULATION else CLICK_SLOP
		get_viewport().set_input_as_handled()
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		_secondary(world)
		get_viewport().set_input_as_handled()


## Right click / long press at window pixel `screen` (touch_input.gd).
func secondary_click(screen: Vector2) -> void:
	_secondary(get_global_transform_with_canvas().affine_inverse() * screen)


func _secondary(world: Vector2) -> void:
	var army: Node2D = dungeon.army
	if not army.selected_units().is_empty():
		army.order_at(world)


## `world` kept above the map's bottom edge (`map_bottom`, a screen row).
func _above_map_bottom(world: Vector2) -> Vector2:
	if map_bottom == INF:
		return world
	var limit := (get_global_transform_with_canvas().affine_inverse() * Vector2(0, map_bottom)).y
	return Vector2(world.x, minf(world.y, limit))


func _finish_box(world: Vector2, screen: Vector2, additive: bool) -> void:
	world = _above_map_bottom(world)
	var army: Node2D = dungeon.army
	_boxing = false
	army.box_rect = Rect2()
	if screen.distance_to(_box_start_screen) > _box_slop:
		army.box_select(Rect2(_box_start, Vector2.ZERO).expand(world), additive)
	else:
		army.click_select(world, additive)


# --- Drawing ---------------------------------------------------------------------

func floor_variant(c: Vector2i) -> int:
	return absi(hash(Vector2i(c.x * 7 + dungeon.index, c.y * 13))) % 4


func _draw() -> void:
	if dungeon == null:
		return
	var m: GridModel = dungeon.model
	for y in m.height:
		for x in m.width:
			var c := Vector2i(x, y)
			var at := Vector2(c * TILE)
			var k := m.terrain_at(c)
			var tex: Texture2D = null
			if k == "wall":
				var below := m.terrain_at(c + Vector2i.DOWN)
				tex = _tex("wall_face.png" if below != "wall" and m.in_bounds(c + Vector2i.DOWN) else "wall_top.png")
			else:
				tex = _tex("floor_%d.png" % floor_variant(c))
			if tex:
				draw_texture(tex, at)
			else:
				draw_rect(Rect2(at, Vector2(TILE, TILE)), Color("393a48") if k == "wall" else Color("81838c"))
	for d in dungeon.decals:
		var b := _tex("blood_%d.png" % int(d[1]))
		if b:
			draw_texture(b, Vector2(d[0] * TILE))
	var st := _tex("stairs.png")
	if st:
		draw_texture(st, Vector2(dungeon.stair * TILE))
	if dungeon.door_tile.x >= 0:
		var at := Vector2(dungeon.door_tile * TILE)
		if dungeon.door_open:
			var br := _tex("door_broken.png")
			if br:
				draw_texture(br, at)
		else:
			var door: Dictionary = dungeon.army.get_unit(dungeon.door_uid) if dungeon.army else {}
			var cracked: bool = not door.is_empty() and door.hp * 2 <= door.max_hp
			var dt := _tex("door_1.png" if cracked else "door_0.png")
			if door.get("flash", 0) > 0:
				dt = _tex("door_w.png")
			if dt:
				draw_texture(dt, at + Vector2(door.get("kick", Vector2i.ZERO) if door.get("kick_t", 0.0) > 0.0 else Vector2i.ZERO))
