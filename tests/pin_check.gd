extends "res://tests/test_base.gd"
## Windowed check of the always-on-top pin (needs a real window, NOT headless;
## keep the mouse off the game window while it runs). Run:
##   godot --path . -s res://tests/pin_check.gd
## Clicks the pin and the Settings row and reads the window's always-on-top
## flag back after each click. Each state is held for 2 s and announced as
## "PINCHECK state=on|off", so an outside script can read the real Windows
## window style (WS_EX_TOPMOST) at the same time.
## Writes screenshots/pin_on.png and screenshots/pin_off.png (1x).
## Uses user://test_pin_check.cfg, never the real user://settings.cfg.

const PATH := "user://test_pin_check.cfg"


func check(cond: bool, label: String) -> void:
	print("  ok   " if cond else "FAIL: ", label)
	super(cond, label)


func flag() -> bool:
	return DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP,
		root.get_window_id())


func hold(state: String) -> void:
	print("PINCHECK state=", state)
	await create_timer(2.0).timeout


func shot(file: String) -> void:
	motion(Vector2(40, 120))   # mouse off the pin, so it isn't drawn hovered
	await frames(3)
	root.get_texture().get_image().save_png("res://screenshots/" + file)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var main: Node = await new_main()
	await frames(10)
	var pin: TextureButton = main.toolbar.pin_button
	check(DisplayServer.get_name() != "headless", "running with a real window")
	check(pin.visible, "pin shown")
	check(flag(), "starts always on top (default)")
	await shot("pin_on.png")
	await hold("on")

	click_control(pin)
	await frames(3)
	check(not main.settings.on_top and not flag(), "pin click: window no longer on top")
	await shot("pin_off.png")
	await hold("off")

	click_control(pin)
	await frames(3)
	check(main.settings.on_top and flag(), "pin click again: on top again")
	await hold("on")

	main.open_menu()
	main.menu.show_settings()
	await frames(3)
	click_control(main.menu.on_top_button)
	await frames(3)
	check(not flag() and main.menu.on_top_button.text == "Off", "Settings row: off")
	await hold("off")
	click_control(main.menu.on_top_button)
	await frames(3)
	check(flag() and main.toolbar.pin_button.get_meta("pinned"), "Settings row: on again")
	await hold("on")
	main.menu.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("pin check")
