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
	check(main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 38)) == "", "a Keep")
	for step in [["house", Vector2i(19, 37)], ["house", Vector2i(19, 41)], ["barracks", Vector2i(26, 38)]]:
		var why: String = main.economy.try_place(main.catalog.get_type(step[0]), step[1])
		check(why == "", "place %s (%s)" % [step[0], why])
	main.camera.jump_to(Vector2(24 * 16, 40 * 16))
	main.toolbar.deselect()
	await frames(3)
	await test_barracks()
	await test_demolish()
	await test_inspect()
	Village.forced = -1
	finish("phone touch tap tests")


func test_barracks() -> void:
	var bid: int = main.model.building_at(Vector2i(26, 38))
	for drift in [Vector2.ZERO, Vector2(1, 1), Vector2(2, -1), Vector2(3, 2), Vector2(4, 0)]:
		main.close_barracks()
		main.army.clear_selection()
		await frames(2)
		await finger_tap(tile(27, 39), drift)
		check(main.open_barracks == bid and not deck.train_mode,
			"a finger tap on the Barracks (thumb moves %s game px) opens it, no train row (open %d, deck train %s, status '%s')" % [
				drift, main.open_barracks, deck.train_mode, main.toolbar._status.text])
	# a 10 game px finger drag is still a box (a real drag), not a tap
	main.close_barracks()
	main.army.clear_selection()
	await frames(2)
	await finger_tap(tile(27, 39), Vector2(10, 0))
	check(main.open_barracks != bid, "a 10 game px finger drag is a box select, not a tap on the Barracks")
	# a MOUSE keeps the old 3 px rule: a 4 px mouse drag is a box, as before
	main.close_barracks()
	main.army.clear_selection()
	await frames(2)
	var p := tile(27, 39)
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
	var house: int = main.model.building_at(Vector2i(19, 41))
	check(house != GridModel.NO_BUILDING, "a House to demolish")
	await finger_tap(deck.demolish_button.get_global_rect().get_center())
	check(main.toolbar.is_demolish() and main.view.demolish, "a finger tap on the deck's Demolish picks the Demolish tool (toolbar %s, view %s)" % [
		main.toolbar.is_demolish(), main.view.demolish])
	await finger_tap(tile(20, 42), Vector2(1, 1))
	check(main.model.building_at(Vector2i(19, 41)) == GridModel.NO_BUILDING,
		"then a finger tap on the House removes it (status '%s')" % main.toolbar._status.text)
	check(main.toolbar.is_demolish(), "the Demolish tool stays picked for the next building")


## Dusk A-select: a finger tap on an enemy inspects it (the info panel shows
## what it is); a long press and a two-finger pan keep their meaning with an
## inspection up.
func long_press(p: Vector2) -> void:
	await touch(0, p, true)
	await create_timer(0.6).timeout
	await frames(1)
	await touch(0, p, false)
	await frames(2)


func test_inspect() -> void:
	main.toolbar.deselect()
	main.army.clear_selection()
	var tile_at := Vector2i(30, 44)
	var e: Dictionary = main.army.spawn("orc", tile_at)
	main.camera.jump_to(Vector2(tile_at) * 16.0 + Vector2(8, 8))
	await frames(3)
	var ins = main.view.get("inspect")
	check(ins != null, "the view has the click inspector (scripts/inspect.gd)")
	if ins == null:
		main.army.kill(e)
		return
	await finger_tap(tile(tile_at.x, tile_at.y), Vector2(1, 1))
	check(ins.kind == "unit" and int(ins.uid) == int(e.uid), "a finger tap on an enemy inspects it (%s)" % str(ins.kind))
	check(ins.panel != null and ins.panel.visible and ins.panel.title_label.text == "Orc Warrior",
		"the info panel shows its name (%s)" % str(ins.panel.title_label.text if ins.panel != null else ""))
	check(main.army.selected_units().is_empty() and main.armies.selected_id == 0, "the tap selects nothing")
	# A long press on the inspected enemy with nothing selected does what a right
	# click with nothing selected does today: no order, no change to the enemy.
	var goal0: Vector2i = e.goal
	await long_press(tile(tile_at.x, tile_at.y))
	check(e.order == "idle" and e.goal == goal0 and main.army.selected_units().is_empty(),
		"a long press on the inspected enemy gives no order (%s, %d)" % [str(e.order), main.touch.long_presses])
	check(ins.kind == "unit" and int(ins.uid) == int(e.uid), "and the inspection stays up")
	# Two-finger pan still scrolls the map and leaves the inspection alone.
	var cam0: Vector2i = main.camera.cam
	var a := Vector2(110, 90)
	var b := Vector2(170, 110)
	await touch(0, a, true)
	await touch(1, b, true)
	check(main.touch.is_panning(), "a second finger starts a pan with an inspection up")
	for k in 6:
		a += Vector2(-4.0, -2.0)
		b += Vector2(-4.0, -2.0)
		await drag(0, a, Vector2(-4.0, -2.0))
		await drag(1, b, Vector2(-4.0, -2.0))
	await touch(1, b, false)
	await touch(0, a, false)
	await frames(1)
	check(main.camera.cam != cam0 and ins.kind == "unit", "a two-finger pan pans the map and keeps the inspection (%s -> %s)" % [str(cam0), str(main.camera.cam)])
	main.army.kill(e)
	await frames(2)
	check(not ins.is_active() and not ins.panel.visible, "the info panel closes when the enemy dies")
