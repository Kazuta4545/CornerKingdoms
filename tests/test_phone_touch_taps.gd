extends "res://tests/test_base.gd"
## Portrait phone layout with REAL fingers (InputEventScreenTouch / ScreenDrag
## through Input, so Godot's "emulate mouse from touch" makes the mouse events,
## exactly as in a phone browser). The other phone suites click with a mouse,
## which hid two bugs Jamie found on the iPhone (2026-12-06):
##   1. Demolish: the deck's Demolish button, then a tap on a building, removed nothing.
##   2. A tap on the Barracks did not open its train row.
## A real finger also wanders a little between touching and lifting, so the taps
## here move a few css px like a thumb does.
##   godot --headless --path . -s res://tests/test_phone_touch_taps.gd

const PhoneLayout := preload("res://scripts/phone_layout.gd")
const Village := preload("res://scripts/village.gd")

const IPHONE_13 := [Vector2i(1170, 1992), 3.0]

var main: Node
var deck: Control


func touch(i: int, p: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = pressed
	Input.parse_input_event(e)
	await frames(1)


func drag(i: int, p: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = p
	e.relative = rel
	Input.parse_input_event(e)
	await frames(1)


## A thumb tap: down at `p`, wander `drift` game px (in two steps), lift there.
func finger_tap(p: Vector2, drift := Vector2.ZERO) -> void:
	await touch(0, p, true)
	if drift != Vector2.ZERO:
		await drag(0, p + drift * 0.5, drift * 0.5)
		await drag(0, p + drift, drift * 0.5)
	await touch(0, p + drift, false)
	await frames(2)


func set_canvas(p: Dictionary) -> void:
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)


func _initialize() -> void:
	SettingsStore.default_path = "user://test_phone_touch.cfg"
	Village.forced = 1
	main = await new_main()
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	deck = main.phone_deck
	set_canvas(PhoneLayout.plan(IPHONE_13[0], IPHONE_13[1], true))
	await frames(3)
	check(deck.active, "the portrait deck is on")
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 5000.0
	main.toolbar.set_locked({})
	check(main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18)) == "", "a Keep")
	for step in [["house", Vector2i(19, 17)], ["house", Vector2i(19, 21)], ["barracks", Vector2i(26, 18)]]:
		var why: String = main.economy.try_place(main.catalog.get_type(step[0]), step[1])
		check(why == "", "place %s (%s)" % [step[0], why])
	main.camera.jump_to(Vector2(24 * 16, 20 * 16))
	main.toolbar.deselect()
	await frames(3)
	await test_barracks()
	await test_demolish()
	Village.forced = -1
	finish("phone touch tap tests")


func test_barracks() -> void:
	var bid: int = main.model.building_at(Vector2i(26, 18))
	for drift in [Vector2.ZERO, Vector2(1, 1), Vector2(2, -1), Vector2(3, 2), Vector2(4, 0)]:
		main.close_barracks()
		main.army.clear_selection()
		await frames(2)
		await finger_tap(tile(27, 19), drift)
		check(main.open_barracks == bid and not deck.train_mode,
			"a finger tap on the Barracks (thumb moves %s game px) opens it, no train row (open %d, deck train %s, status '%s')" % [
				drift, main.open_barracks, deck.train_mode, main.toolbar._status.text])
	# a 10 game px finger drag is still a box (a real drag), not a tap
	main.close_barracks()
	main.army.clear_selection()
	await frames(2)
	await finger_tap(tile(27, 19), Vector2(10, 0))
	check(main.open_barracks != bid, "a 10 game px finger drag is a box select, not a tap on the Barracks")
	# a MOUSE keeps the old 3 px rule: a 4 px mouse drag is a box, as before
	main.close_barracks()
	main.army.clear_selection()
	await frames(2)
	var p := tile(27, 19)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = p
	down.global_position = p
	Input.parse_input_event(down)
	await frames(1)
	var mv := InputEventMouseMotion.new()
	mv.position = p + Vector2(4, 0)
	mv.global_position = mv.position
	mv.relative = Vector2(4, 0)
	Input.parse_input_event(mv)
	await frames(1)
	var up := down.duplicate()
	up.pressed = false
	up.position = p + Vector2(4, 0)
	up.global_position = up.position
	Input.parse_input_event(up)
	await frames(2)
	check(main.open_barracks != bid, "desktop unchanged: a 4 px MOUSE drag is still a box select, not a click")
	main.close_barracks()
	await frames(2)


func test_demolish() -> void:
	var house: int = main.model.building_at(Vector2i(19, 21))
	check(house != GridModel.NO_BUILDING, "a House to demolish")
	await finger_tap(deck.demolish_button.get_global_rect().get_center())
	check(main.toolbar.is_demolish() and main.view.demolish, "a finger tap on the deck's Demolish picks the Demolish tool (toolbar %s, view %s)" % [
		main.toolbar.is_demolish(), main.view.demolish])
	await finger_tap(tile(20, 22), Vector2(1, 1))
	check(main.model.building_at(Vector2i(19, 21)) == GridModel.NO_BUILDING,
		"then a finger tap on the House removes it (status '%s')" % main.toolbar._status.text)
	check(main.toolbar.is_demolish(), "the Demolish tool stays picked for the next building")
