extends "res://tests/test_base.gd"
## Stage 1 of docs/FLAGS_REMOVAL_PLAN.md: a soldier is selected by tapping it.
##   godot --headless --path . -s res://tests/test_soldier_select.gd

const Village := preload("res://scripts/village.gd")


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func _initialize() -> void:
	SettingsStore.default_path = "user://test_soldier_select.cfg"
	Village.forced = 0
	var main: Node = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	var army = main.army
	var view = main.view
	var a: Dictionary = army.spawn("melee", Vector2i(18, 30))
	var b: Dictionary = army.spawn("melee", Vector2i(20, 30))
	await frames(1)
	check(not a.is_empty() and not b.is_empty(), "two soldiers are on the map")
	army.clear_selection()
	check(army.selected_units().is_empty(), "nothing is selected to start")
	_press(view, army.position_at(army.tile_of(a), false), false)
	check(army.selected_units().size() == 1 and army.selected_units()[0].uid == a.uid,
		"tapping a soldier selects it (selected %d)" % army.selected_units().size())
	_press(view, army.position_at(army.tile_of(b), false), true)
	check(army.selected_units().size() == 2, "shift-tapping a second adds it (selected %d)" % army.selected_units().size())
	_press(view, army.position_at(Vector2i(24, 34), false), false)
	check(army.selected_units().is_empty(), "tapping open ground clears the selection (selected %d)" % army.selected_units().size())
	_press(view, army.position_at(army.tile_of(a), false), false)
	_press(view, army.position_at(army.tile_of(a), false), false)
	check(army.selected_units().is_empty(), "tapping the selected soldier again clears it (selected %d)" % army.selected_units().size())
	main.free()
	Village.forced = -1
	finish("soldier select")


func _press(view, world: Vector2, shift: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = view.get_global_transform_with_canvas() * world
	e.shift_pressed = shift
	e.device = InputEvent.DEVICE_ID_EMULATION
	view._press_begin(world, e)
