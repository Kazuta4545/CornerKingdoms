extends SceneTree
## Shared helpers for the headless test suites: counted checks, fake mouse and
## keyboard input, waiting frames and a fresh main scene. A suite starts with
##   extends "res://tests/test_base.gd"
## and ends with `finish("army tests")`. A suite that needs a different helper
## (extra setup in new_main, a louder check...) just defines its own version.

var _fails := 0
var _passes := 0
## Camera of the last main from new_main() (scr/tile turn world -> screen).
var cam: Camera2D


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		print("FAIL: ", label)


## "<title>: N passed, M failed", then quit with 1 if anything failed.
func finish(title: String) -> void:
	print("%s: %d passed, %d failed" % [title, _passes, _fails])
	quit(1 if _fails > 0 else 0)


func motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	root.push_input(e)


func button(idx: MouseButton, p: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = idx
	e.position = p
	e.global_position = p
	e.pressed = pressed
	root.push_input(e)


func click(idx: MouseButton, p: Vector2) -> void:
	motion(p)
	button(idx, p, true)
	button(idx, p, false)


func click_control(c: Control) -> void:
	click(MOUSE_BUTTON_LEFT, c.get_global_rect().get_center())


func key_event(k: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = pressed
	root.push_input(e)


func key(k: Key) -> void:
	key_event(k, true)
	key_event(k, false)


## World position -> screen position for the current camera.
func scr(world: Vector2) -> Vector2:
	return world - Vector2(cam.cam)


## Screen position of the centre of map tile (x, y).
func tile(x: int, y: int) -> Vector2:
	return scr(Vector2(x * 16 + 8, y * 16 + 8))


func frames(n: int) -> void:
	for _i in n:
		await process_frame


## Kill cave `id`'s enemies wave after wave until it counts as cleared.
func clear_cave(main: Node, id: String) -> Dictionary:
	var c: Dictionary = main.caves.get_cave(id)
	var guard := 0
	while not c.cleared and guard < 20:
		for u in main.army.enemies().filter(func(x): return x.cave == id):
			main.army.kill(u)
		main.caves.tick(10.0)
		guard += 1
	return c


func new_main() -> Node:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(2)
	cam = main.camera
	return main
