extends "res://tests/test_base.gd"
## Full screen stage 4 (docs/FULLSCREEN_PLAN.md): the switch.
## scripts/window_switch.gd owns every mode change; all its calls to the real
## window go through ONE adapter, so this suite passes a recording fake
## (FakeWindow) and checks the exact calls, the saved settings, the canvas the
## rule gives and the way back to the corner. Then F11 in a booted Main, the
## web build (Normal / Full screen only), the portrait phone rule, the Settings
## rows and a boot in Full screen mode with every stage 2 UI check at it.
##   godot --headless --path . -s res://tests/test_window_switch.gd
## Uses user://test_window_switch.cfg, never the real settings.cfg.

const SETTINGS := "user://test_window_switch.cfg"
const STRIP := 48
const WindowSwitchScript := preload("res://scripts/window_switch.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")

## The real window, recorded: every setter appends to `calls`, and `resized` /
## `exit_fullscreen` play the events the switch listens to.
class FakeWindow:
	extends RefCounted
	var calls: Array = []
	var win_size := Vector2i(256, 256)
	var win_pos := Vector2i(0, 0)
	var full := false
	var screen_i := 0
	var screen_px := Vector2i(1920, 1080)
	var usable := Rect2i(0, 0, 1920, 1040)
	var usables := [Rect2i(0, 0, 1920, 1040)]
	var on_resize: Callable = Callable()

	func set_borderless(on: bool) -> void: calls.append(["borderless", on])
	func set_resizable(on: bool) -> void: calls.append(["resizable", on])
	func set_always_on_top(on: bool) -> void: calls.append(["on_top", on])
	func set_fullscreen(on: bool, screen: int) -> void:
		full = on
		calls.append(["fullscreen", on, screen])
	func set_size(s: Vector2i) -> void:
		win_size = s
		calls.append(["size", s])
	func set_position(p: Vector2i) -> void:
		win_pos = p
		calls.append(["position", p])
	func set_content_scale(c: Vector2i) -> void: calls.append(["canvas", c])
	func size() -> Vector2i: return win_size
	func position() -> Vector2i: return win_pos
	func is_fullscreen() -> bool: return full
	func screen() -> int: return screen_i
	func screen_size() -> Vector2i: return screen_px
	func current_usable() -> Rect2i: return usable
	func usable_rects() -> Array: return usables

	## The player dragged / resized the window: size_changed fires.
	func resized(to: Vector2i, at = null) -> void:
		win_size = to
		if at is Vector2i:
			win_pos = at
		if on_resize.is_valid():
			on_resize.call()

	## Left full screen some other way (the browser's Esc, the title bar).
	func exit_fullscreen() -> void:
		full = false
		if on_resize.is_valid():
			on_resize.call()

	func forget() -> void: calls.clear()

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = SETTINGS
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	_test_rule_calls()
	_test_full_exit()
	_test_web()
	await _test_phone()
	await _test_main_f11()
	await _test_boot_full()
	_test_old_file()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	WindowSwitch.test_adapter = null
	finish("window switch tests")


# --- Part 1: the calls each mode makes ----------------------------------------

func _make_switch(fake: FakeWindow, settings: SettingsStore) -> Node:
	var s = WindowSwitchScript.new()
	root.add_child(s)
	s.setup(settings, fake, func(_c): pass)
	return s


func _test_rule_calls() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	var settings := SettingsStore.new(SETTINGS)
	settings.scale = 2
	settings.window_pos = Vector2i(100, 200)   # the corner the player dragged the window to
	var fake := FakeWindow.new()
	var sw = _make_switch(fake, settings)
	check(sw.mode == "corner", "a fresh store starts in Corner (%s)" % sw.mode)

	# Corner -> Window: a normal window with a title bar, resizable, not on top,
	# at the default 1280 x 720 centred on the 1920 x 1040 screen, Auto = 640 x 360.
	fake.forget()
	sw.set_mode("window")
	var want := [
		["fullscreen", false, 0], ["borderless", false], ["resizable", true], ["on_top", false],
		["size", Vector2i(1280, 720)], ["position", Vector2i(320, 160)],
		["canvas", Vector2i(640, 360)],
	]
	check(fake.calls == want, "Corner -> Window: exactly the calls %s (got %s)" % [want, fake.calls])
	check(settings.mode == "window", "Corner -> Window saves mode=window (%s)" % settings.mode)
	check(_saved("mode") == "window", "Corner -> Window: settings.cfg says window (%s)" % _saved("mode"))
	check(fake.win_size == Vector2i(1280, 720), "Corner -> Window: the window is 1280 x 720 (fake %s)" % fake.win_size)

	# Window -> Full: the screen, Auto on 1920 x 1080 = 640 x 360.
	fake.forget()
	sw.set_mode("full")
	want = [["fullscreen", true, 0], ["canvas", Vector2i(640, 360)]]
	check(fake.calls == want, "Window -> Full: exactly the calls %s (got %s)" % [want, fake.calls])
	check(settings.mode == "full" and _saved("mode") == "full", "Window -> Full saves mode=full")
	check(settings.has_window_rect() and settings.window_rect == Rect2i(320, 160, 1280, 720),
		"leaving Window remembers its rect (%s)" % settings.window_rect)

	# Full -> Corner: the corner's scale and dragged position come back exactly.
	fake.forget()
	sw.set_mode("corner")
	want = [
		["fullscreen", false, 0], ["borderless", true], ["resizable", false],
		["on_top", settings.on_top], ["size", Vector2i(512, 512)], ["position", Vector2i(100, 200)],
		["canvas", Vector2i(256, 256)],
	]
	check(fake.calls == want, "Full -> Corner: exactly the calls %s (got %s)" % [want, fake.calls])
	check(settings.mode == "corner" and _saved("mode") == "corner", "Full -> Corner saves mode=corner")

	# Corner -> Window again: the remembered rect, not the default one.
	fake.forget()
	sw.set_mode("window")
	check(fake.win_size == Vector2i(1280, 720) and fake.win_pos == Vector2i(320, 160),
		"back in Window: the saved rect (%s at %s)" % [fake.win_size, fake.win_pos])
	check(fake.calls.has(["size", Vector2i(1280, 720)]) and fake.calls.has(["position", Vector2i(320, 160)]),
		"back in Window: set from the saved rect (%s)" % [fake.calls])

	# A hand resize in Window re-plans the canvas from the new size.
	settings.window_rect = Rect2i(60, 70, 1280, 720)
	fake.forget()
	fake.resized(Vector2i(1600, 900))
	var planned: Dictionary = WindowMode.plan("window", Vector2i(1600, 900), settings.pixel)
	check(fake.calls.size() == 1 and fake.calls[0][0] == "canvas" and fake.calls[0][1] == planned.canvas,
		"a resize in Window re-plans the canvas: %s (got %s)" % [planned.canvas, fake.calls])
	check((planned.canvas as Vector2i) == Vector2i(800, 450),
		"1600 x 900 Auto is 800 x 450 (%s)" % planned.canvas)

	# The pixel size the player picked is used, and saved.
	settings.pixel = 4
	fake.forget()
	fake.resized(Vector2i(1920, 1040))
	var p4: Dictionary = WindowMode.plan("window", Vector2i(1920, 1040), 4)
	check(fake.calls[0][1] == p4.canvas, "a picked pixel size 4 gives %s (got %s)" % [p4.canvas, fake.calls])
	settings.pixel = 0

	# Corner ignores the pixel size and the window rect: still 512 x 512 at (100, 200).
	sw.set_mode("corner")
	sw.set_mode("window")
	sw.set_mode("corner")
	check(fake.win_size == Vector2i(512, 512) and fake.win_pos == Vector2i(100, 200),
		"the corner survives a Window round trip (%s at %s)" % [fake.win_size, fake.win_pos])

	# Leaving Window in a hand move keeps the rect that was actually used.
	sw.set_mode("window")
	fake.resized(Vector2i(1024, 768), Vector2i(11, 12))
	sw.set_mode("corner")
	check(settings.window_rect == Rect2i(11, 12, 1024, 768),
		"leaving Window saves the rect it had (%s)" % settings.window_rect)
	root.remove_child(sw)
	sw.free()


func _test_full_exit() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	var settings := SettingsStore.new(SETTINGS)
	var fake := FakeWindow.new()
	var sw = _make_switch(fake, settings)
	fake.forget()
	sw.set_mode("window")
	sw.set_mode("full")
	check(sw.mode == "full", "in Full screen")
	# The browser's Esc / the title bar: the window leaves full screen on its own.
	fake.exit_fullscreen()
	check(sw.mode == "window", "leaving Full screen by itself goes back to Window (%s)" % sw.mode)
	check(fake.calls.has(["canvas", Vector2i(640, 360)]), "and re-plans the Window canvas (%s)" % [fake.calls])
	check(settings.mode == "window" and _saved("mode") == "window", "and saves Window (%s)" % _saved("mode"))
	root.remove_child(sw)
	sw.free()


func _test_web() -> void:
	WindowSizer.pretend_web = true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	var settings := SettingsStore.new(SETTINGS)
	var fake := FakeWindow.new()
	var sw = _make_switch(fake, settings)
	check(sw.modes() == ["corner", "full"], "web: only Normal / Full screen are offered (%s)" % [sw.modes()])
	fake.forget()
	sw.set_mode("window")
	check(sw.mode == "corner" and fake.calls.is_empty(),
		"web: Window is not offered and does nothing (%s, %s)" % [sw.mode, fake.calls])
	# The full screen request is made inside this call, not deferred: a browser
	# only allows it from the key press / the click.
	fake.forget()
	sw.set_mode("full")
	check(fake.calls.has(["fullscreen", true, 0]) and fake.calls.has(["canvas", Vector2i(640, 360)]),
		"web: Full screen is requested in the same call (%s)" % [fake.calls])
	check(settings.mode == "full", "web: mode=full is saved (%s)" % settings.mode)
	# The browser's Esc leaves full screen: back to Normal.
	fake.exit_fullscreen()
	check(sw.mode == "corner", "web: the browser's exit returns to Normal (%s)" % sw.mode)
	check(settings.mode == "corner", "web: and Normal is saved (%s)" % _saved("mode"))
	root.remove_child(sw)
	sw.free()
	WindowSizer.pretend_web = false


# --- Part 2: the phone rule, F11 and the menu in a booted Main ----------------

func _test_phone() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	var fake := FakeWindow.new()
	WindowSwitch.test_adapter = fake
	main = await new_main()
	var sw = main.window_switch
	check(sw != null and sw.adapter == fake, "the suite's fake is the Main's adapter")
	var plan: Dictionary = PhoneLayout.plan(Vector2i(1170, 2532), 3.0, true)
	check(plan.on, "a portrait phone page plans the deck (%s)" % plan)
	root.size = Vector2i(256, plan.height)
	root.content_scale_size = Vector2i(256, plan.height)
	main.apply_phone_layout(plan)
	await frames(2)
	check(sw.phone_on, "the portrait phone layout switches the switch off (%s)" % sw.phone_on)
	fake.forget()
	key(KEY_F11)
	await frames(1)
	check(fake.calls.is_empty() and sw.mode == "corner",
		"phone portrait: F11 does nothing (%s, %s)" % [sw.mode, fake.calls])
	main.open_menu()
	main.menu.show_settings()
	await frames(1)
	check(not main.menu.mode_row.is_visible_in_tree(),
		"phone portrait: the Window mode row is hidden (%s)" % main.menu.mode_row.visible)
	main.menu.close()
	root.size = Vector2i(256, 256)
	root.content_scale_size = Vector2i(256, 256)
	main.apply_phone_layout(PhoneLayout.plan(Vector2i(256, 256), 1.0, false))
	await frames(2)
	check(not sw.phone_on, "the wide screen gives the switch back")
	main.free()
	await frames(2)
	WindowSwitch.test_adapter = null


func _test_main_f11() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	var fake := FakeWindow.new()
	WindowSwitch.test_adapter = fake
	main = await new_main()
	var sw = main.window_switch
	check(main.canvas_size() == Vector2i(256, 256), "corner boot: the canvas is 256 x 256 (%s)" % main.canvas_size())
	key(KEY_F11)
	await frames(2)
	check(sw.mode == "full" and fake.full, "F11 from Corner: Full screen (%s / %s)" % [sw.mode, fake.full])
	check(main.canvas_size() == Vector2i(640, 360),
		"F11 from Corner: a 640 x 360 canvas on the 1920 x 1080 screen (%s)" % main.canvas_size())
	key(KEY_F11)
	await frames(2)
	check(sw.mode == "corner" and not fake.full, "F11 again: back in the corner (%s)" % sw.mode)
	check(main.canvas_size() == Vector2i(256, 256), "F11 again: the 256 x 256 canvas (%s)" % main.canvas_size())

	# F11 from Window -> Full -> Window (the mode before it).
	main.set_window_mode("window")
	await frames(2)
	check(sw.mode == "window", "Settings > Window mode puts Window in force (%s)" % sw.mode)
	key(KEY_F11)
	await frames(2)
	check(sw.mode == "full", "F11 from Window: Full screen (%s)" % sw.mode)
	key(KEY_F11)
	await frames(2)
	check(sw.mode == "window", "F11 from Full: back to Window, not Corner (%s)" % sw.mode)
	main.set_window_mode("corner")
	await frames(1)

	# The Settings rows follow the mode.
	main.open_menu()
	main.menu.show_settings()
	await frames(1)
	var menu = main.menu
	var items := []
	for i in menu.mode_picker.item_count:
		items.append(menu.mode_picker.get_item_text(i))
	check(items == ["Corner", "Window", "Full screen"], "desktop: the modes picker offers %s" % [items])
	check(menu.mode_picker.get_item_text(menu.mode_picker.selected) == "Corner",
		"Corner: the picker shows Corner (%s)" % menu.mode_picker.get_item_text(menu.mode_picker.selected))
	check(menu.window_row.is_visible_in_tree() and menu.on_top_row.is_visible_in_tree(),
		"Corner: Reset and Always on top are shown")
	menu._on_mode_picked(1)   # Window
	await frames(2)
	check(sw.mode == "window" and menu.mode_picker.get_item_text(menu.mode_picker.selected) == "Window",
		"picking Window switches, and the picker shows it (%s)" % sw.mode)
	check(not menu.window_row.is_visible_in_tree() and not menu.on_top_row.is_visible_in_tree(),
		"Window: Reset and Always on top are hidden")
	check(menu.size_picker.get_item_text(0) == "Auto (640 x 360)",
		"Window: the Size row says Auto (640 x 360) (%s)" % menu.size_picker.get_item_text(0))
	menu._on_mode_picked(0)   # Corner
	await frames(2)
	check(sw.mode == "corner" and menu.window_row.is_visible_in_tree(),
		"back in Corner: Reset shows again (%s)" % sw.mode)
	check(menu.size_picker.get_item_text(0) == "256 x 256" and menu.size_picker.item_count == 4,
		"Corner: the Size row is today's (%s, %d items)" % [menu.size_picker.get_item_text(0), menu.size_picker.item_count])
	menu.close()
	main.free()
	await frames(2)
	WindowSwitch.test_adapter = null


## A Main whose settings.cfg says Full screen, with a fake 1920 x 1080 screen:
## the boot applies it after the first frame and lands on a 640 x 360 canvas,
## and the stage 2 UI rules hold at it.
func _test_boot_full() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	var s := SettingsStore.new(SETTINGS)
	s.mode = "full"
	s.save()
	var fake := FakeWindow.new()
	WindowSwitch.test_adapter = fake
	main = await new_main()
	await frames(3)
	var sw = main.window_switch
	check(sw.mode == "full" and fake.full, "boot: mode=full is applied after the first frame (%s / %s)" % [sw.mode, fake.full])
	check(main.canvas_size() == Vector2i(640, 360),
		"boot in Full screen on 1920 x 1080: a 640 x 360 canvas (%s)" % main.canvas_size())
	check(root.get_visible_rect().size == Vector2(640, 360),
		"boot in Full screen: the window's content scale follows (%s)" % root.get_visible_rect().size)
	# The stage 2 rules at the canvas the switch gave.
	check(absf(main.hud.get_global_rect().end.x - 640.0) <= 0.5,
		"640 x 360: the HUD is flush with the right edge (%s)" % main.hud.get_global_rect())
	check(absf(main.toolbar.get_global_rect().position.y - (360 - STRIP)) <= 0.5
		and absf(main.toolbar.get_global_rect().end.y - 360.0) <= 0.5,
		"640 x 360: the toolbar is the bottom 48 px strip (%s)" % main.toolbar.get_global_rect())
	check(main.map_bottom() == 360 - STRIP, "640 x 360: the map ends at the toolbar (%d)" % main.map_bottom())
	main.research_panel.open()
	await frames(2)
	var r: Rect2 = main.research_panel.get_global_rect()
	check(r.position.x >= -0.5 and r.end.x <= 640.5 and absf(r.get_center().x - 320.0) <= 1.0,
		"640 x 360: the Research panel is centred and inside (%s)" % r)
	main.research_panel.close()
	await frames(1)
	var list: Array = []
	_collect(main.ui_layer, list)
	_collect(main.menu.get_parent(), list)
	var bad: Array = []
	for ctl in list:
		var b: Rect2 = ctl.get_global_rect()
		if b.position.x < -0.5 or b.position.y < -0.5 or b.end.x > 640.5 or b.end.y > 360.5:
			bad.append("%s %s" % [ctl.get_path(), b])
	check(bad.is_empty(), "640 x 360: every visible Control is inside the canvas%s" % ["" if bad.is_empty() else " :: " + ", ".join(bad)])
	main.free()
	await frames(2)
	WindowSwitch.test_adapter = null


## An old file (no mode, no pixel, no rect) and an unknown mode are today's game.
func _test_old_file() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "scale", 2)
	cfg.save(SETTINGS)
	var settings := SettingsStore.new(SETTINGS)
	settings.load_file()
	check(settings.mode == "corner" and settings.pixel == 0 and not settings.has_window_rect(),
		"an old file: Corner, auto, no rect (%s %d)" % [settings.mode, settings.pixel])
	var fake := FakeWindow.new()
	var sw = _make_switch(fake, settings)
	check(sw.mode == "corner" and fake.calls.is_empty(), "an old file: no window call at all (%s)" % [fake.calls])
	sw.set_mode("window")
	check(fake.win_size == Vector2i(1280, 720) and fake.win_pos == Vector2i(320, 160),
		"an old file: Window gets the default 1280 x 720 centred (%s at %s)" % [fake.win_size, fake.win_pos])
	root.remove_child(sw)
	sw.free()
	cfg = ConfigFile.new()
	cfg.set_value("display", "mode", "sideways")
	cfg.save(SETTINGS)
	var bad := SettingsStore.new(SETTINGS)
	bad.load_file()
	var sw2 = _make_switch(fake, bad)
	check(sw2.mode == "corner", "an unknown mode in the file is Corner (%s)" % sw2.mode)
	root.remove_child(sw2)
	sw2.free()


# --- Helpers ------------------------------------------------------------------

func _saved(key: String):
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) != OK:
		return null
	return cfg.get_value("display", key, null)


## Every visible Control under `node` (test_window_ui's walk).
func _collect(node: Node, out: Array) -> void:
	for child in node.get_children():
		if child is CanvasItem and not child.visible:
			continue
		if child is Control and child.is_visible_in_tree() and child.size != Vector2.ZERO:
			out.append(child)
		_collect(child, out)
