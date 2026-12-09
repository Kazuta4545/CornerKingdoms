extends "res://tests/test_base.gd"
## The "Phone layout: Auto / Off" switch (portrait job, part A). Run:
##   godot --headless --path . -s res://tests/test_phone_switch.gd
## Covers: [display] phone_layout in settings.cfg (default and junk = "auto",
## round trip, written under display), the Settings row under Game speed (Auto
## <-> Off, saved, hidden on anything that is not the web build), and the live
## switch on a phone page through phone_canvas: Auto -> Off gives the 256 x 256
## square and the toolbar back at once, Off -> Auto brings the deck back, and
## the picked tool and the open People panel survive both.
## Uses its own settings file so no other suite sees a changed layout.

const Layout := preload("res://scripts/phone_layout.gd")
const PauseMenuScript := preload("res://scripts/pause_menu.gd")
const Village := preload("res://scripts/village.gd")

const SETTINGS := "user://test_phone_switch_settings.cfg"

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = SETTINGS
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	Village.forced = 1   # the People panel exists
	test_store()
	WindowSizer.pretend_web = true
	main = await new_main()
	await test_menu_row()
	await test_live_switch()
	main.queue_free()
	await frames(2)
	WindowSizer.pretend_web = false
	test_desktop_row_hidden()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	finish("phone layout switch tests")


## [display] phone_layout: "auto" | "off", junk = "auto", saved with the settings.
func test_store() -> void:
	print("settings: [display] phone_layout auto / off, junk = auto")
	var s := SettingsStore.new(SETTINGS)
	check(not s.load_file() and s.phone_layout == "auto", "no file yet: auto")
	check(SettingsStore.clean_phone_layout("auto") == "auto"
		and SettingsStore.clean_phone_layout("off") == "off", "auto and off stay")
	check(SettingsStore.clean_phone_layout("OFF") == "auto"
		and SettingsStore.clean_phone_layout(" Off") == "auto", "only the exact word 'off' counts")
	check(SettingsStore.clean_phone_layout("square") == "auto"
		and SettingsStore.clean_phone_layout(7) == "auto"
		and SettingsStore.clean_phone_layout(null) == "auto", "junk falls back to auto")
	for mode in ["off", "auto"]:
		s.phone_layout = mode
		check(s.save() == OK, "saved %s" % mode)
		var r := SettingsStore.new(SETTINGS)
		check(r.load_file() and r.phone_layout == mode, "%s read back" % mode)
	var cfg := ConfigFile.new()
	check(cfg.load(SETTINGS) == OK and str(cfg.get_value("display", "phone_layout", "")) == "auto",
		"written as [display] phone_layout")
	cfg.set_value("display", "phone_layout", "sideways")
	cfg.save(SETTINGS)
	var j := SettingsStore.new(SETTINGS)
	check(j.load_file() and j.phone_layout == "auto", "junk in the file falls back to auto")
	# an older settings file has no line at all: still auto, everything else as before
	cfg = ConfigFile.new()
	cfg.set_value("game", "speed", 2)
	cfg.save(SETTINGS)
	var old := SettingsStore.new(SETTINGS)
	check(old.load_file() and old.phone_layout == "auto" and old.speed == 2,
		"an old settings file: auto, the rest as it was")
	var fresh := SettingsStore.new()
	check(fresh.phone_layout == "auto", "a new store starts on auto")


## Settings page: the row sits right under Game speed, cycles Auto <-> Off and saves.
func test_menu_row() -> void:
	print("Settings page: Phone layout under Game speed, Auto <-> Off, saved")
	var menu: Control = main.menu
	main.open_menu()
	menu.show_settings()
	await frames(2)
	check(menu.phone_row.visible and menu.phone_button != null, "the row shows in the web build")
	check(menu.phone_row.get_index() == menu.speed_button.get_parent().get_index() + 1,
		"the row is right under Game speed (%d, speed %d)" % [menu.phone_row.get_index(),
			menu.speed_button.get_parent().get_index()])
	check(menu.phone_button.text == "Auto", "starts on Auto (%s)" % menu.phone_button.text)
	menu.press_phone_layout()
	await frames(1)
	check(main.settings.phone_layout == "off" and menu.phone_button.text == "Off",
		"one click: Off (%s)" % menu.phone_button.text)
	var cfg := ConfigFile.new()
	check(cfg.load(SETTINGS) == OK and str(cfg.get_value("display", "phone_layout", "")) == "off",
		"Off saved to settings.cfg")
	menu.press_phone_layout()
	await frames(1)
	check(main.settings.phone_layout == "auto" and menu.phone_button.text == "Auto",
		"two clicks: back to Auto (%s)" % menu.phone_button.text)
	var pr: Rect2 = menu.panel.get_global_rect()
	check(Rect2(0, 0, 256, 256).encloses(pr), "Settings page still fits 256 px with the row (%s)" % pr)
	menu.show_main()
	await frames(1)
	menu.close()


## Auto -> Off on an upright phone at once (no restart), and Off -> Auto back.
func test_live_switch() -> void:
	print("live switch on an iPhone 13 page: the square and the toolbar, and back")
	var canvas: Node = main.phone_canvas
	check(canvas != null, "the web build has the phone canvas node")
	if canvas == null:
		return
	canvas.test_dpr = 3.0
	canvas.test_touch = 1
	root.size = Vector2i(1170, 1992)
	canvas.refresh()
	await frames(3)
	var deck = main.phone_deck
	check(canvas.active and deck.visible and not main.toolbar.visible,
		"upright phone: the deck is on, the toolbar is not")
	check(not canvas._band.visible,
		"the step 1 coloured band is not drawn over the deck")
	# a tool in hand and the People panel open
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 900.0
	main.toolbar.set_locked({})
	check(main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 38)) == "",
		"the Keep is down (so the shop has more than the Keep)")
	await frames(2)
	var house := type_index("house")
	main.pick_building(house)
	await frames(1)
	check(house >= 0 and main.toolbar.selected_index() == house, "the House tool is in hand")
	main.village.toggle_people()
	await frames(1)
	check(main.village.people_panel.is_open(), "the People panel is open")
	# --- Off
	main.menu.set_phone_layout("off")
	await frames(3)
	check(not canvas.active, "Off: the canvas plan is off")
	check(not deck.visible and main.toolbar.visible, "Off: the deck is gone, the toolbar is back")
	check(main.camera.view_size == Vector2i(256, 256) and main.map_bottom() == 208,
		"Off: a 256 x 256 map above the 48 px strip (%s, %d)" % [main.camera.view_size, main.map_bottom()])
	check(main.toolbar.selected_index() == house and not main.view.selected_type.is_empty()
		and main.view.selected_type.id == "house", "Off: the House tool is still in hand")
	check(main.village.people_panel.is_open(), "Off: the People panel is still open")
	# --- Auto again
	main.menu.set_phone_layout("auto")
	await frames(3)
	check(canvas.active and deck.visible and not main.toolbar.visible,
		"Auto: the deck is back, the toolbar is not")
	check(deck.size == Vector2(256, 241), "Auto: the deck is 256 x 241 again (%s)" % deck.size)
	check(main.toolbar.selected_index() == house and deck.selected_building() == "house",
		"Auto: the House tool is still in hand, the deck shows it picked (%s)" % deck.selected_building())
	check(main.village.people_panel.is_open(), "Auto: the People panel is still open")
	check(main.map_bottom() == 256, "Auto: the map ends at 256 again (%d)" % main.map_bottom())
	await test_switch_keeps_the_page()


## Auto -> Off -> Auto on the iPhone SE (a paged shop): the page comes back.
func test_switch_keeps_the_page() -> void:
	print("iPhone SE: the shop page survives Auto -> Off -> Auto")
	var canvas: Node = main.phone_canvas
	var deck: Control = main.phone_deck
	canvas.test_dpr = 1.0
	root.size = Vector2i(256, 550)          # the page 1:1 with the canvas (a click lands where it is pushed)
	canvas.refresh()
	await frames(3)
	check(deck.visible and deck.next_button.is_visible_in_tree(), "SE upright: the shop pages")
	var row: Dictionary = main.phone_plan
	check(row.columns == 4 and row.grid_rows == 2, "SE: 4 columns, 2 grid rows, so 6 slots a page (%s)" % [row])
	main.toolbar.deselect()
	deck.page = 0
	click(MOUSE_BUTTON_LEFT, deck.next_button.get_global_rect().get_center())
	await frames(2)
	check(deck.page == 1, "SE: page 2 of the shop (%d)" % (deck.page + 1))
	var shown: Array[int] = main.toolbar.shown_indices()
	var on_page_2: String = str(main.catalog.types[shown[5]].id)
	main.menu.set_phone_layout("off")
	await frames(3)
	check(not deck.visible, "SE Off: the deck is gone")
	main.menu.set_phone_layout("auto")
	await frames(3)
	check(deck.visible and deck.page == 1, "SE Auto: still page 2 (%d)" % (deck.page + 1))
	check(deck.building_button(on_page_2).is_visible_in_tree(), "SE Auto: %s still shows" % on_page_2)


## Index of a building type in the catalog (the number main.pick_building takes).
func type_index(id: String) -> int:
	for i in main.catalog.types.size():
		if main.catalog.types[i].id == id:
			return i
	return -1


## The Windows exe (and any non-web build) hides the row: the layout can never be on there.
func test_desktop_row_hidden() -> void:
	print("desktop exe: the Phone layout row is hidden")
	var m: Control = PauseMenuScript.new()
	root.add_child(m)
	m.build(SettingsStore.new(SETTINGS))
	m.show_settings()
	check(not m.phone_row.visible, "the row is hidden on a non-web build")
	# the rest of the settings page is as before
	check(m.speed_button.get_parent().visible and m.shake_button.get_parent().visible,
		"the other rows still show")
	m.queue_free()
	await frames(1)
