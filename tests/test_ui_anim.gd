extends "res://tests/test_base.gd"
## The polish pass's QoL animations (scripts/ui_anim.gd, world_fx.gd,
## camera_rig.gd's ease): a press offsets a button and the release puts it back,
## a panel fades / slides in within 0.2 s and still takes a click mid-fade, a
## big stock change pops the number (and a small one does not) while
## `stock_bar.text` stays exactly what it was, the camera eases and ends on the
## exact whole-pixel target, the shared float-text drawer caps how many are
## alive, and Look.reduce_motion makes every one of them instant.
##   godot --headless --path . -s res://tests/test_ui_anim.gd

const UiAnim := preload("res://scripts/ui_anim.gd")
const Village := preload("res://scripts/village.gd")

var main: Node


func _initialize() -> void:
	# Own settings file with a clean start: the player's user://settings.cfg (game
	# speed x2/x3 is Engine.time_scale) must never change this suite's timings.
	SettingsStore.default_path = "user://test_ui_anim.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	Look.reset()
	_test_press()
	Village.forced = 1
	main = await new_main()
	check(main.settings.path != "user://settings.cfg",
		"the suite runs on its own settings file, not the player's (%s)" % main.settings.path)
	check(is_equal_approx(Engine.time_scale, 1.0),
		"game speed is x1 whatever the player's settings.cfg says (%.2f)" % Engine.time_scale)
	main.set_process(false)          # tick everything by hand: exact checks
	await frames(6)                  # let the panels lay out (rects are real)
	_test_wiring()
	_test_tooltip()
	_test_panel()
	_test_menu()
	_test_stock_pop()
	_test_camera()
	_test_float_cap()
	_test_thunk()
	_test_reduce_motion()
	Look.reset()
	Village.forced = -1
	main.queue_free()
	finish("ui animation tests")


## 1. A press moves a button down PRESS_PX and the release puts it back.
func _test_press() -> void:
	var b := Button.new()
	b.text = "x"
	b.custom_minimum_size = Vector2(48, 16)
	b.position = Vector2(40, 60)
	root.add_child(b)
	await frames(2)
	var rest := b.position
	UiAnim.wire(b)
	b.button_down.emit()
	check(absf(UiAnim.offset(b) - UiAnim.PRESS_PX) < 0.001,
		"a press offsets the button by %s px (%.2f)" % [UiAnim.PRESS_PX, UiAnim.offset(b)])
	check(absf(b.position.y - (rest.y + UiAnim.PRESS_PX)) < 0.001,
		"the button really moved down (%s -> %s)" % [rest, b.position])
	b.button_up.emit()
	check(UiAnim.offset(b) == 0.0 and b.position == rest, "the release restores the button")


## 2. The buttons the game builds are wired: the pause menu, the toolbar and the
##    people panel each had their own factory (they all go through UiAnim.wire).
func _test_wiring() -> void:
	var pairs := {
		"pause menu Resume": main.menu.resume_button,
		"toolbar Demolish": main.toolbar.demolish_button,
		"people panel close": main.village.people_panel.close_button,
	}
	for nm in pairs:
		var b: Button = pairs[nm]
		var rest := b.position
		b.button_down.emit()
		check(absf(UiAnim.offset(b) - UiAnim.PRESS_PX) < 0.001, "%s presses down" % nm)
		b.button_up.emit()
		check(UiAnim.offset(b) == 0.0 and b.position == rest, "%s comes back up" % nm)


## 2b. The toolbar's tooltip (its hover info box) fades in over 0.1 s.
func _test_tooltip() -> void:
	var tb = main.toolbar
	tb._show_lines(tb.demolish_button, PackedStringArray(["[X] Demolish", "Click or drag on buildings"]))
	check(tb._info.visible, "hovering a toolbar button shows its tooltip")
	check(tb._info.modulate.a < 0.5, "the tooltip starts see-through (%.2f)" % tb._info.modulate.a)
	tb._process(0.05)
	check(tb._info.modulate.a > 0.3 and tb._info.modulate.a < 1.0,
		"half way in at 0.05 s (%.2f)" % tb._info.modulate.a)
	tb._process(0.06)
	check(absf(tb._info.modulate.a - 1.0) < 0.001, "solid within 0.12 s (%.2f)" % tb._info.modulate.a)
	tb._hide_info()


## 3. A panel fades (and slides) in over OPEN_SECONDS, is at full alpha and its
##    rest position well inside 0.2 s, and a click mid-fade still lands.
func _test_panel() -> void:
	var p: Control = main.village.people_panel
	p.place(Vector2i(256, 256))
	var rest := p.position
	p.close()
	p.open()
	check(p.visible, "the panel is visible from the first frame (a click can land)")
	check(p.modulate.a < 0.3, "the panel starts see-through (%.2f)" % p.modulate.a)
	p._process(0.05)
	check(p.modulate.a < 0.9, "it is still fading after 0.05 s (%.2f)" % p.modulate.a)
	p._process(0.05)
	p._process(0.05)
	check(absf(p.modulate.a - 1.0) < 0.001, "full alpha within 0.2 s (%.2f)" % p.modulate.a)
	check(p.position == rest, "and back on its rest position (%s, want %s)" % [p.position, rest])
	check(not UiAnim.animating(p), "the panel says it is done")
	# A click during the fade lands: the x button closes it.
	p.close()
	p.open()
	click_control(p.close_button)
	await frames(3)
	check(not p.visible, "a click during the fade is handled")


## 4. The pause menu fades too (it is a Control over the whole window).
func _test_menu() -> void:
	var m: Control = main.menu
	m.open()
	check(m.modulate.a < 0.3, "the pause menu starts see-through (%.2f)" % m.modulate.a)
	m._process(0.06)
	m._process(0.06)
	check(absf(m.modulate.a - 1.0) < 0.001, "the pause menu is solid within 0.2 s (%.2f)" % m.modulate.a)
	m.close()
	await frames(2)


## 5. The stock pop: a big step pops the number, a small one does not, and
##    `stock_bar.text` never changes because of it.
func _test_stock_pop() -> void:
	var eco: Economy = main.economy
	var bar = main.stock_label
	eco.resources.caps.erase("wood")
	eco.resources.stock["wood"] = 100.0
	bar.refresh(eco)
	bar._process(0.4)                # let the jump from the old amount settle
	var wood: Label = bar.amount_label("wood")
	check(wood != null, "the stock bar shows a wood amount")
	if wood == null:
		return
	check(not UiAnim.animating(wood), "a fresh stock number is still")
	eco.resources.stock["wood"] = 101.0
	bar.refresh(eco)
	check(not UiAnim.animating(wood), "a +1 step on 100 does not pop")
	eco.resources.stock["wood"] = 130.0
	bar.refresh(eco)
	check(UiAnim.animating(wood), "a +29 step pops")
	check(wood.scale.x > 1.0, "the popped number is bigger (%.2f)" % wood.scale.x)
	check(bar.text == eco.stock_text(), "stock_bar.text is unchanged by the pop")
	bar._process(0.4)
	check(not UiAnim.animating(wood) and wood.scale.is_equal_approx(Vector2.ONE),
		"the pop settles back to 1.0")
	# Down: a big loss flashes red, not green.
	eco.resources.stock["wood"] = 30.0
	bar.refresh(eco)
	var col: Color = wood.get_theme_color("font_color")
	check(UiAnim.animating(wood), "a big loss pops too")
	check(col.r > col.g, "a loss flashes red (%s)" % col)
	bar._process(0.4)


## 6. The camera eases to a jump target and lands on the exact whole-pixel one.
func _test_camera() -> void:
	var cam: Camera2D = main.camera
	cam.set_cam(Vector2i(96, 400))
	var world := Vector2(40 * 16 + 8, 52 * 16 + 8)
	var want: Vector2i = cam.clamp_cam(Vector2i((world - cam.visible_world() / 2.0).round()))
	cam.ease_to(world)
	check(cam.easing(), "the camera is easing, not jumping")
	check(cam.cam != want, "and it has not arrived yet (%s, want %s)" % [cam.cam, want])
	cam.ease_tick(0.1)
	check(cam.cam != want, "half way at 0.1 s (%s)" % cam.cam)
	check(cam.position == Vector2(cam.cam), "cam draws on whole pixels while easing")
	var guard := 0
	while cam.easing() and guard < 40:
		cam.ease_tick(0.05)
		guard += 1
	check(not cam.easing(), "the ease ends")
	check(cam.cam == want, "it ends exactly on the whole-pixel target (%s, want %s)" % [cam.cam, want])
	check(cam.position == Vector2(cam.cam), "and draws exactly on it")
	# The minimap click goes through the same ease (its drag stays instant).
	main.village.people_panel.close()   # the centred panel lies over the minimap in 256 px
	cam.set_cam(Vector2i(96, 400))
	var mm: Control = main.hud.minimap
	var mm_at: Vector2 = mm.get_global_rect().position + Vector2(mm.BORDER + 30, mm.BORDER + 20) + Vector2(0.5, 0.5)
	click(MOUSE_BUTTON_LEFT, mm_at)
	check(cam.easing(), "a minimap click eases the camera instead of jumping")
	cam.ease_tick(1.0)
	check(not cam.easing() and cam.cam == cam.jump_target(mm.local_to_world(mm_at - mm.get_global_rect().position)),
		"and lands exactly where the click asked for (%s)" % cam.cam)
	# Reduce motion: the same jump is instant.
	Look.reduce_motion = true
	cam.set_cam(Vector2i(96, 400))
	cam.ease_to(world)
	check(not cam.easing() and cam.cam == want, "Reduce motion: the jump is instant")
	Look.reset()


## 7. The shared float-text drawer caps how many are alive and they expire.
func _test_float_cap() -> void:
	var fx = main.get("world_fx")
	check(fx != null, "the map has a float-text drawer")
	if fx == null:
		return
	for i in 20:
		fx.spawn("+1 wood", Vector2(200 + i * 3, 700))
	check(fx.active() > 0, "a spawned float text is alive")
	check(fx.active() <= fx.MAX_TEXT, "the cap holds (%d alive, cap %d)" % [fx.active(), fx.MAX_TEXT])
	fx.tick(2.0)
	check(fx.active() == 0, "they expire on their own (%d left)" % fx.active())


## 8. Placing a building kicks the squash, and it is over in 0.2 s.
func _test_thunk() -> void:
	var fx = main.get("world_fx")
	if fx == null:
		check(false, "no float-text drawer to squash on")
		return
	check(fx.thunk_left() == 0.0, "no squash before anything is placed")
	var e: Economy = main.economy
	for r in e.resources.ids:
		e.resources.caps.erase(r)
		e.resources.stock[r] = 900.0
	var why_k: String = e.try_place(main.catalog.get_type("keep"), Vector2i(22, 38))
	check(why_k == "", "a Keep goes down first (%s)" % why_k)
	fx.tick(0.2)                     # let the Keep's own squash finish
	check(fx.thunk_left() == 0.0, "the Keep's squash is over")
	var why: String = e.try_place(main.catalog.get_type("house"), Vector2i(24, 44))
	check(why == "", "a house goes down for the squash (%s)" % why)
	check(fx.thunk_left() > 0.0, "placing it starts the squash")
	fx.tick(0.2)
	check(fx.thunk_left() == 0.0, "the squash is over within 0.2 s")


## 9. Reduce motion: the same press, panel and pop are instant, and the stock
##    colour flash may stay (it is not motion).
func _test_reduce_motion() -> void:
	Look.reduce_motion = true
	var b := Button.new()
	b.text = "x"
	b.position = Vector2(10, 10)
	root.add_child(b)
	await frames(1)
	var rest := b.position
	UiAnim.wire(b)
	b.button_down.emit()
	check(UiAnim.offset(b) == 0.0 and b.position == rest, "Reduce motion: a press does not move the button")
	b.button_up.emit()
	var p: Control = main.village.people_panel
	p.place(Vector2i(256, 256))
	var prem := p.position
	p.close()
	p.open()
	check(absf(p.modulate.a - 1.0) < 0.001 and p.position == prem,
		"Reduce motion: the panel appears at once (%.2f, %s)" % [p.modulate.a, p.position])
	p.close()
	var eco: Economy = main.economy
	var bar = main.stock_label
	eco.resources.stock["wood"] = 40.0
	bar.refresh(eco)
	var wood: Label = bar.amount_label("wood")
	eco.resources.stock["wood"] = 90.0
	bar.refresh(eco)
	check(wood.scale.is_equal_approx(Vector2.ONE), "Reduce motion: the number does not scale")
	check(not UiAnim.animating(wood), "and there is nothing left to animate")
	var tb = main.toolbar
	tb._show_lines(tb.demolish_button, PackedStringArray(["[X] Demolish"]))
	check(absf(tb._info.modulate.a - 1.0) < 0.001, "Reduce motion: the tooltip is solid at once")
	tb._hide_info()
	var cam: Camera2D = main.camera
	var world := Vector2(30 * 16, 50 * 16)
	cam.ease_to(world)
	check(not cam.easing(), "Reduce motion: the camera jumps")
	b.queue_free()
	Look.reset()
