extends "res://tests/test_base.gd"
## HUD fade: panels over the map sit at FADED (50%) until the mouse is over
## them (full), and a touch holds them full for TOUCH_HOLD seconds. The toolbar
## and opened menus stay fully opaque, and a faded panel still takes its click.

const Village := preload("res://scripts/village.gd")
const FADED := 0.5

var main: Node
var fade: Node


func _initialize() -> void:
	# Own settings file with a clean start: never read or overwrite the player's
	# user://settings.cfg (their tutorial hints, zoom and game speed live there).
	SettingsStore.default_path = "user://test_hud_fade.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	Village.forced = 1
	main = await new_main()
	check(main.settings.path != "user://settings.cfg",
		"the suite runs on its own settings file, not the player's (%s)" % main.settings.path)
	fade = main.hud_fade
	fade.set_process(false)   # tick by hand, so the checks are exact
	fade.test_mouse = Vector2(150, 100)   # off every panel
	await frames(8)           # let the HUD lay out (global rects are real)
	_tick(0.5)                # settle every panel to FADED (the headless mouse
	                          # starts at 0,0, which is over the stock bar)

	var quest: Control = main.village.quest_panel
	var pieces := {
		"stock bar": main.stock_label,
		"quest panel": quest,
		"minimap cluster": main.hud,
		"hint banner": main.village.tutorial.banner,
		"toast": main.village.achievements.toast,
	}

	# 1. every panel over the map is registered and faded at rest
	for nm in pieces:
		var c: Control = pieces[nm]
		check(fade.has(c), "%s is registered to fade" % nm)
		check(absf(c.modulate.a - FADED) < 0.001, "%s starts faded (%.2f)" % [nm, c.modulate.a])

	# 2. the toolbar (a bar below the map) is never faded
	check(not fade.has(main.toolbar), "toolbar is not faded")
	check(absf(main.toolbar.modulate.a - 1.0) < 0.001, "toolbar stays opaque")

	# 3. hover the quest panel: it lifts; the stock bar stays faded
	fade.test_mouse = quest.get_global_rect().get_center()
	_tick(0.5)
	check(absf(quest.modulate.a - 1.0) < 0.02, "hovered quest panel: full (%.2f)" % quest.modulate.a)
	check(absf(main.stock_label.modulate.a - FADED) < 0.02,
		"stock bar stays faded while the quest panel is hovered (%.2f)" % main.stock_label.modulate.a)

	# 4. mouse off every panel: back to faded
	fade.test_mouse = Vector2(150, 100)
	_tick(0.5)
	check(absf(quest.modulate.a - FADED) < 0.02, "quest panel fades again when the mouse leaves (%.2f)" % quest.modulate.a)

	# 5. hover the minimap cluster: the whole cluster lifts
	fade.test_mouse = main.hud.get_global_rect().get_center()
	_tick(0.5)
	check(absf(main.hud.modulate.a - 1.0) < 0.02, "hovered minimap cluster: full (%.2f)" % main.hud.modulate.a)

	# 6. touch: full while the finger is down, then 3 s of full after it lifts
	fade.test_mouse = Vector2(150, 100)
	fade.touch_down(quest.get_global_rect().get_center())
	check(absf(fade.want(quest) - 1.0) < 0.001, "finger down: the panel wants full")
	_tick(0.5)
	check(absf(quest.modulate.a - 1.0) < 0.02, "finger down: full (%.2f)" % quest.modulate.a)
	fade.touch_up()   # the finger lifts
	_tick(2.0)        # 2 s after the lift, still under the 3 s hold
	check(quest.modulate.a > 0.98, "still full 2 s after the finger lifts")
	_tick(1.5)        # past 3 s after the lift
	check(quest.modulate.a < FADED + 0.06, "faded again after the 3 s hold (%.2f)" % quest.modulate.a)

	# 7. a faded panel's catching part still takes its click (the quest header folds the box)
	var before: bool = quest.collapsed
	click_control(quest.header)
	await frames(3)
	check(quest.collapsed != before, "a faded quest panel still takes the click")
	click_control(quest.header)
	await frames(3)
	check(quest.collapsed == before, "the second click toggles it back")

	# 8. an opened menu is fully opaque and never faded
	main.open_menu()
	await frames(4)
	check(not fade.has(main.menu.panel), "the pause menu is not registered to fade")
	check(absf(main.menu.panel.modulate.a - 1.0) < 0.001, "pause menu stays opaque while open")
	main.menu.close()
	await frames(2)

	finish("hud fade tests")


## Advance the fade by `seconds` in 0.05 s steps (the node's _process is off).
func _tick(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		var d: float = minf(left, 0.05)
		fade.tick(d)
		left -= d
