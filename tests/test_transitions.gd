extends "res://tests/test_base.gd"
## Dusk A-ui: the screen transitions (a 4 x 4 ordered dissolve and an iris),
## the Esc menu's throw-up, the save badge, the new UI sounds, and the grid
## layer that shows only while a building tool is armed. Through the real main
## scene. Run:
##   godot --headless --path . -s res://tests/test_transitions.gd
## Uses user://test_transitions.cfg, never the real user://settings.cfg.

const TransitionScript := preload("res://scripts/transition.gd")
const SaveIconScript := preload("res://scripts/save_icon.gd")
const SfxScript := preload("res://scripts/sfx.gd")
const UiAnim := preload("res://scripts/ui_anim.gd")
const PhoneLayoutScript := preload("res://scripts/phone_layout.gd")
const TerrainViewScript := preload("res://scripts/terrain_view.gd")
const EditorViewScript := preload("res://scripts/map_editor/editor_view.gd")
const PATH := "user://test_transitions.cfg"


func _clean_saves() -> void:
	for slot in [SaveGame.MANUAL, SaveGame.AUTO]:
		for p in [SaveGame.path_for(slot), SaveGame.path_for(slot) + ".bak", SaveGame.path_for(slot) + ".tmp"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	_clean_saves()
	Look.reset()
	TransitionScript.forced = -1
	SaveIconScript.forced = -1
	_test_sounds()
	TransitionScript.forced = 1
	SaveIconScript.forced = 1
	var main: Node = await new_main()
	main.set_process(false)                 # tick the game by hand where it matters
	main.save_icon.set_process(false)       # the badge is stepped by hand too
	await frames(6)                         # let every panel lay out
	await _test_grid(main)
	await _test_transition_looks(main)
	await _test_esc_menu(main)
	await _test_save_icon(main)
	await _test_exit(main)
	await _test_icon_layout(main)
	main.queue_free()
	await frames(2)
	await _test_handover()
	await _test_reduce_motion()
	_clean_saves()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	TransitionScript.forced = -1
	SaveIconScript.forced = -1
	TransitionScript.pending_in = {}
	Look.reset()
	finish("transition tests")


# --- 1. sounds ---------------------------------------------------------------

## Peak of a 16-bit mono WAV as written by tools/make_sfx.py (0..1).
func _wav_peak(path: String) -> float:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return -1.0
	var bytes := f.get_buffer(f.get_length())
	var peak := 0
	var i := 44
	while i + 1 < bytes.size():
		var v := bytes.decode_s16(i)
		peak = maxi(peak, absi(v))
		i += 2
	return float(peak) / 32767.0


func _test_sounds() -> void:
	print("--- sounds ---")
	var want := {"transition_whoosh": 0.30, "menu_throw": 0.18, "exit_close": 0.34, "save_chime": 0.48}
	for k in want:
		check(SfxScript.DUSK_SOUNDS.has(k), "DUSK_SOUNDS registers %s" % k)
		var path := "res://assets/sfx/%s.wav" % k
		check(ResourceLoader.exists(path), "%s.wav exists" % k)
		var s = load(path) if ResourceLoader.exists(path) else null
		check(s is AudioStreamWAV, "%s loads as AudioStreamWAV" % k)
		if s is AudioStreamWAV:
			check(not s.stereo and s.mix_rate == 44100, "%s is mono 44100 Hz" % k)
			check(s.get_length() > 0.1 and s.get_length() < 0.8, "%s is short (%.2f s)" % [k, s.get_length()])
			check(absf(s.get_length() - float(want[k])) < 0.06,
				"%s is %.2f s long (%.2f)" % [k, want[k], s.get_length()])
		check(bool(SfxScript.DUSK_SOUNDS[k].get("ui", false)), "%s is a UI sound (plays while paused)" % k)
	check(SfxScript.SOUNDS.size() == 17, "SOUNDS stays the original 17")
	var open_peak := _wav_peak("res://assets/sfx/menu_open.wav")
	for k in want:
		var pk := _wav_peak("res://assets/sfx/%s.wav" % k)
		check(pk > 0.0 and pk <= open_peak + 0.0001,
			"%s is no louder than menu_open (%.3f vs %.3f)" % [k, pk, open_peak])


# --- 2. the transition looks -------------------------------------------------

## The transition looks, driven by hand (tick(dt)), with a real UI button under
## the layer: the pause menu's Settings button (the menu is layer 10, the
## transition layer 20), so "a click lands on the button under it" is the real
## thing and not a test-only control.
func _test_transition_looks(main: Node) -> void:
	print("--- the transition looks ---")
	var tr: CanvasLayer = main.transition
	check(tr != null, "main builds the transition layer")
	if tr == null:
		return
	check(tr.layer > 10, "the transition layer sits above the menu layer (layer %d)" % tr.layer)
	check(not tr.is_animating() and not tr.catches_input() and not tr.cover.visible,
		"idle: nothing drawn, nothing catching input")

	var menu: Control = main.menu
	main.view.cancel_drag()
	menu.open()
	await frames(1)
	menu.show_main()
	menu._process(0.4)   # the throw-up settled: the buttons are at rest
	var target: Button = menu.settings_button
	var hits := [0]
	target.pressed.connect(func(): hits[0] += 1)

	# Dissolve closing: 0.35 s, fills, takes the mouse while it runs.
	main.sfx.clear_log()
	var ok: bool = tr.close("dissolve", Vector2.ZERO, 0.35)
	check(ok and tr.is_animating(), "the dissolve starts")
	check(tr.cover.visible and tr.catches_input(), "the closing dissolve covers the screen and takes input")
	check(not main.sfx.requests.has("transition_whoosh"), "(the whoosh is played by close_then, not close)")
	tr.tick(0.1)
	check(tr.is_animating() and tr.progress > 0.1 and tr.progress < 0.9,
		"the dissolve is part way at 0.1 s (%.2f)" % tr.progress)
	var before: int = hits[0]
	click_control(target)
	check(hits[0] == before and not menu.on_settings_page(),
		"a click while covered lands on nothing (the cover took it)")
	tr.tick(0.24)
	check(tr.is_animating(), "still filling at 0.34 s")
	tr.tick(0.02)
	check(not tr.is_animating(), "the dissolve is done at 0.36 s (its 0.35 s)")
	check(is_equal_approx(tr.progress, 1.0) and tr.is_covering() and tr.catches_input(),
		"the closed screen is covered and keeps taking input")

	# Iris opening from a point: 0.35 s, then nothing covers or catches input.
	var ok2: bool = tr.open("iris", Vector2(100, 80), 0.35)
	check(ok2 and tr.mode == "iris" and tr.is_animating(), "the iris opening starts")
	check(tr.centre == Vector2(100, 80), "the iris opens from the point it was given")
	tr.tick(0.17)
	check(tr.is_animating() and tr.progress > 0.1 and tr.progress < 0.9, "the iris is half open (%.2f)" % tr.progress)
	tr.tick(0.02)
	check(tr.is_animating(), "still opening at 0.19 s")
	tr.tick(0.18)
	check(not tr.is_animating(), "the iris is done within 0.4 s")
	check(not tr.is_covering() and not tr.cover.visible and not tr.catches_input(),
		"after the iris nothing covers the screen and nothing catches input")
	check(tr.cover.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the cover ignores the mouse when idle")
	before = hits[0]
	click_control(target)
	check(hits[0] == before + 1, "a click right after the end lands on the button under it")
	menu.show_main()

	# Dissolve opening is the same: ends clear.
	tr.close("dissolve", Vector2.ZERO, 0.35)
	tr.tick(0.35)
	tr.open("dissolve", Vector2.ZERO, 0.35)
	tr.tick(0.35)
	check(not tr.catches_input() and not tr.is_covering(), "the dissolve opening leaves the screen clear too")
	# Iris closing from a point.
	tr.close("iris", Vector2(128, 128), 0.35)
	check(tr.is_animating() and tr.is_covering(), "the iris closing starts")
	tr.tick(0.2)
	click_control(target)
	check(hits[0] == before + 1, "a click during the closing iris lands on nothing")
	tr.tick(0.15)
	check(not tr.is_animating() and is_equal_approx(tr.progress, 1.0), "the closing iris is done in 0.35 s")
	tr.cut_short()
	menu.show_main()

	# Cut short: playable on that very frame, nothing left behind.
	var ran := [false]
	tr.open("iris", Vector2.ZERO, 0.35)
	tr.tick(0.05)
	tr.close_then("dissolve", Vector2.ZERO, 0.35, func(): ran[0] = true)
	tr.tick(0.1)
	check(tr.catches_input(), "(mid close_then: covered)")
	tr.cut_short()
	check(not tr.is_animating() and not tr.is_covering() and not tr.catches_input()
		and not tr.cover.visible, "cut short: hidden and clear on that frame")
	check(not ran[0], "cut short drops the waiting swap instead of running it behind a clear screen")
	click_control(target)
	check(hits[0] == before + 2, "after a cut the very next click lands on the button under it")
	menu.show_main()

	# close_then: the sound, the wait, then the swap.
	main.sfx.clear_log()
	var swapped := [0]
	tr.close_then("dissolve", Vector2.ZERO, 0.35, func(): swapped[0] += 1)
	check(main.sfx.requests.has("transition_whoosh"), "close_then plays the transition_whoosh")
	check(swapped[0] == 0, "close_then does not swap before the dissolve ends")
	tr.tick(0.2)
	check(swapped[0] == 0, "not yet at 0.2 s")
	tr.tick(0.16)
	check(swapped[0] == 1, "the swap runs when the dissolve ends (0.36 s)")
	check(tr.is_covering(), "the screen stays covered for the swap")
	tr.cut_short()
	menu.show_main()
	menu.close()
	menu._process(0.13)
	await frames(1)
	paused = false


# --- 3. the Esc menu throws up ----------------------------------------------

func _visual_center(c: Control) -> Vector2:
	return c.get_global_transform() * (c.size * 0.5)


func _test_esc_menu(main: Node) -> void:
	print("--- the Esc menu throw-up ---")
	main.toolbar.deselect()
	main.view.cancel_drag()
	main.camera.release_all()
	await frames(1)
	var menu: Control = main.menu
	var panel: Control = menu.panel
	check(not menu.is_open() and not paused, "(start) menu closed, game running")

	# Esc pauses on the same frame as before; the panel throws up at once.
	var frame0 := Engine.get_process_frames()
	key(KEY_ESCAPE)
	check(paused and menu.is_open(), "Esc opens the menu and pauses the game")
	check(Engine.get_process_frames() == frame0, "the pause flips on the same frame as the Esc key")
	check(menu.visible, "the menu is visible from the first frame")
	check(UiAnim.animating(panel) and panel.has_meta("ui_throw"), "the panel is throwing up")
	check(main.sfx.requests.has("menu_throw"), "opening the menu plays menu_throw")
	# settle to learn the rest place
	menu._process(0.4)
	check(not UiAnim.animating(panel), "no throw left after 0.4 s")
	var rest := panel.position
	check(panel.scale.is_equal_approx(Vector2.ONE), "the panel ends at its own size (scale %s)" % str(panel.scale))

	# Closing: the game restores at once; the panel drops away over 0.12 s.
	menu.close()
	check(not paused and not menu.is_open(), "closing unpauses at once and the menu reads closed")
	check(menu.visible and UiAnim.animating(panel), "the panel is still dropping away")
	menu._process(0.06)
	check(panel.position.y > rest.y, "it drops below its rest place while it goes (%s, rest %s)" % [panel.position, rest])
	# a click on a menu button during the drop-away does nothing
	var page_before: bool = menu.on_settings_page()
	click(MOUSE_BUTTON_LEFT, _visual_center(menu.settings_button))
	await frames(1)
	check(menu.on_settings_page() == page_before, "a click on a menu button while it drops away does nothing")
	menu._process(0.13)
	check(not menu.visible and not UiAnim.animating(panel), "hidden again within 0.13 s of closing")
	check(panel.position == rest and panel.scale.is_equal_approx(Vector2.ONE),
		"the panel is back on its rest place for the next open")

	# A click on a menu button DURING the throw-up still lands: the settings page opens.
	await frames(1)
	menu.open()
	check(UiAnim.animating(panel), "(second open: the panel throws up)")
	var spin := _visual_center(menu.settings_button)
	click(MOUSE_BUTTON_LEFT, spin)
	await frames(1)
	check(menu.on_settings_page(), "a click on a menu button during the throw-up still works")
	menu.show_main()
	menu.close()
	menu._process(0.13)

	# The rise: starts below and small, 2 px past rest, back, at rest within 0.25 s.
	await frames(1)
	menu.open()
	var start_pos := panel.position
	var start_scale := panel.scale.x
	check(start_pos.y == rest.y + UiAnim.THROW_DROP,
		"the panel starts %d px below its rest place (%s, rest %s)" % [UiAnim.THROW_DROP, start_pos, rest])
	check(start_scale < 1.0 and start_scale >= 0.9, "and slightly small (%.2f)" % start_scale)
	var peak := start_pos.y
	var t := 0.0
	while t < UiAnim.THROW_SECONDS - 0.001:
		menu._process(0.01)
		t += 0.01
		peak = minf(peak, panel.position.y)
		if panel.position.y == rest.y - 2:
			break
	check(peak <= rest.y - 1.0, "it rises past its rest place (overshoot to y %.0f, rest %.0f)" % [peak, rest.y])
	menu._process(0.25)
	check(panel.position == rest, "at rest by 0.25 s (%s, rest %s)" % [panel.position, rest])
	check(panel.scale.is_equal_approx(Vector2.ONE) and not UiAnim.animating(panel), "and back at its own size")
	menu.close()
	menu._process(0.13)
	await frames(1)
	check(not menu.visible and not paused, "(settled: menu closed, game running)")


# --- 4. the grid layer -------------------------------------------------------

func _chunk_ids(terrain: Node) -> Array:
	var out := []
	for ch in terrain.get_children():
		out.append(ch.get_instance_id())
	return out


func _test_grid(main: Node) -> void:
	print("--- grid lines only while placing ---")
	var view: Node2D = main.view
	var terr: Node = view.terrain
	var grid: Node2D = terr.grid_lines
	check(grid != null, "terrain_view makes a separate grid layer node")
	if grid == null:
		return
	check(grid.get_parent() == view, "the grid layer is its own node in the view, not part of the ground chunks")
	check(not terr.get_children().has(grid), "it is not one of the terrain's ground chunks")
	check(grid.show_behind_parent, "it is drawn behind the view's own paint (under the buildings)")
	var ids0 := _chunk_ids(terr)
	var n0: int = terr.chunk_count()
	check(ids0.size() == n0 and n0 > 0, "(%d ground chunks)" % n0)

	# A fresh game starts with the Keep tool armed: the grid shows.
	await frames(1)
	check(view.has_tool(), "(setup) the Keep tool is armed")
	check(grid.visible, "the grid shows while a building tool is armed")
	var ids1 := _chunk_ids(terr)
	check(ids1 == ids0, "showing the grid did not rebuild a single ground chunk")

	# Placing the Keep disarms the tool: the grid goes, chunks untouched.
	var e: Economy = main.economy
	for r in e.resources.ids:
		e.resources.caps.erase(r)
		e.resources.stock[r] = 900.0
	check(e.try_place(main.catalog.get_type("keep"), Vector2i(22, 38)) == "", "Keep placed")
	await frames(1)
	check(not view.has_tool(), "placing the Keep disarms the tool")
	check(not grid.visible, "the grid hides after placing")
	check(_chunk_ids(terr) == ids0, "hiding it rebuilt no chunk")

	# Arming another tool brings it back; cancelling hides it again.
	check(main.toolbar.select_id("house"), "house tool armed")
	await frames(1)
	check(view.has_tool() and grid.visible, "the grid shows again while the house tool is armed")
	check(_chunk_ids(terr) == ids0, "and still no chunk was rebuilt")
	main.toolbar.deselect()
	terr._process(0.016)   # the view's own tick, even with animate = false
	check(not view.has_tool() and not grid.visible, "cancelling the tool hides the grid")
	# The demolition tool counts as a tool too (has_tool()).
	check(main.view.demolish == false, "(setup) no demolish armed")
	view.set_demolish(true)
	await frames(1)
	check(grid.visible, "the demolish tool shows the grid")
	view.set_demolish(false)
	await frames(1)
	check(not grid.visible, "demolish off: the grid hides")

	# The grid is the same colour it always was (palette-free 10% black overlay).
	var gc: Color = TerrainViewScript.COLOR_GRID_LINE
	check(gc.a > 0.0 and gc.a < 0.2, "(grid line colour is still a faint overlay)")

	# The map editor keeps its own grid overlay (draw_grid in editor_view.gd).
	var ev = EditorViewScript.new()
	check(ev.has_method("draw_grid"), "editor_view.gd still draws its grid (draw_grid)")
	ev.free()
	# A view whose parent has no has_tool() (the map editor) keeps the layer on.
	var stub := Node2D.new()
	root.add_child(stub)
	var terr2: Node2D = TerrainViewScript.new()
	stub.add_child(terr2)
	check(not stub.has_method("has_tool"), "(stub: no has_tool like the editor view)")
	check(terr2._grid_wanted() == true, "without has_tool (the map editor) the grid layer stays shown as before")
	stub.queue_free()


# --- 5. the save badge -------------------------------------------------------

func _test_save_icon(main: Node) -> void:
	print("--- the save badge ---")
	var icon: CanvasLayer = main.save_icon
	check(icon != null, "main builds the save badge")
	if icon == null:
		return
	check(icon.layer == 11, "the save badge sits above the menu layer (layer %d)" % icon.layer)
	check(not icon.showing(), "(start) the badge is hidden")
	main.menu.open()
	await frames(1)
	main.menu.show_main()

	# Manual save: the badge shows, fills, ticks, fades; save_chime plays.
	main.sfx.clear_log()
	main.menu.press_save()
	check(main.menu.message.text.begins_with("Saved"), "manual save: the menu still says Saved (%s)" % main.menu.message.text)
	check(icon.showing() and icon.phase == "bar", "manual save: the badge appears on its progress bar")
	check(icon.alpha == 1.0 and icon.progress == 0.0, "it starts solid with the bar empty")
	check(main.sfx.requests.count("save_chime") == 1, "manual save plays save_chime once (%s)" % str(main.sfx.requests))
	check(not icon.tick_on, "no tick yet")
	icon.tick(0.35)
	check(icon.showing() and icon.progress > 0.4 and icon.progress < 0.6, "bar half full at 0.35 s (%.2f)" % icon.progress)
	icon.tick(0.35)
	check(icon.phase == "tick" and icon.tick_on and is_equal_approx(icon.progress, 1.0),
		"the bar is full at 0.7 s (within 0.6-1.0 s) and the tick shows")
	icon.tick(0.35)
	check(icon.phase == "fade" and icon.alpha > 0.0, "the tick holds, then it fades")
	icon.tick(0.13)
	check(icon.showing() and icon.alpha < 0.6, "half faded (%.2f)" % icon.alpha)
	icon.tick(0.12)
	check(not icon.showing() and not icon.visible, "gone after the fade (%0.2f s in all)" % (0.7 + 0.35 + 0.25))
	icon.stop()
	main.menu.close()
	await frames(2)

	# Autosave (drive _autosave_left down): badge + chime, no "Autosaved" text.
	main.sfx.clear_log()
	main._message_left = 0.0
	main.toolbar.set_status("")
	main._autosave_left = 0.05
	main._process(0.1)
	check(SaveGame.exists(SaveGame.AUTO), "autosave written once the timer runs out")
	check(main._autosave_left > 119.0, "the autosave timer restarts at 120 s")
	check(icon.showing() and icon.phase == "bar", "autosave shows the badge")
	check(main.sfx.requests.count("save_chime") == 1, "autosave plays save_chime")
	check(main.toolbar._status.text != "Autosaved", "the word 'Autosaved' no longer appears (%s)" % main.toolbar._status.text)
	icon.stop()

	# Failed manual save: error text as before, no badge, no chime, no tick.
	main.sfx.clear_log()
	SaveGame.fail_next_rename = true
	main.menu.press_save()
	var why: String = main.menu.message.text
	check(why.begins_with("Save failed"), "failed save: the menu still says why (%s)" % why)
	check(not icon.showing() and not icon.tick_on, "failed save: no badge and no tick")
	check(not main.sfx.requests.has("save_chime"), "failed save: no save_chime")

	# Failed autosave: the status line says why, no badge, no chime.
	main.sfx.clear_log()
	main.toolbar.set_status("")
	main._autosave_left = 0.01
	SaveGame.fail_next_rename = true
	main._process(0.05)
	check(main.toolbar._status.text.begins_with("Save failed"),
		"failed autosave: the status line says why (%s)" % main.toolbar._status.text)
	check(not icon.showing() and not icon.tick_on, "failed autosave: no badge and no tick")
	check(not main.sfx.requests.has("save_chime"), "failed autosave: no save_chime")
	SaveGame.fail_next_rename = false
	main._message_left = 0.0


# --- 6. exit -----------------------------------------------------------------

func _test_exit(main: Node) -> void:
	print("--- exit ---")
	var tr: CanvasLayer = main.transition
	var quit_called := [0]
	main.quit_now = func(): quit_called[0] += 1
	main._exiting = false
	main.save_icon.stop()
	main.sfx.clear_log()
	main.menu.open()
	await frames(1)
	main.menu.show_main()
	# the Exit button (the same path: menu.on_exit = main.exit_game)
	click_control(main.menu.exit_button)
	check(tr.is_animating() and tr.catches_input(), "Exit plays a closing dissolve first")
	check(main.sfx.requests.has("exit_close"), "Exit plays exit_close")
	check(quit_called[0] == 0 and not main.save_icon.showing(), "nothing acts before the dissolve ends")
	tr.tick(0.31)
	check(not tr.is_animating() and tr.is_covering(), "the closing dissolve is 0.3 s")
	check(main.save_icon.showing(), "the save on quit shows the badge")
	check(main.sfx.requests.has("save_chime"), "the save on quit plays save_chime")
	check(quit_called[0] == 0, "the window is not closed before the save-on-quit moment")
	await create_timer(0.25).timeout
	check(quit_called[0] == 1, "after the dissolve and the quit delay the window closes once (%d)" % quit_called[0])
	check(main.settings.path != "user://settings.cfg" and FileAccess.file_exists(ProjectSettings.globalize_path(PATH)),
		"settings were saved before the close")
	main.save_icon.stop()
	tr.cut_short()
	main.toolbar.deselect()
	main.menu.close()
	main.menu._process(0.13)
	main._exiting = false
	await frames(2)
	main.menu._process(0.13)
	paused = false


# --- 7. where the badge sits -------------------------------------------------

func _test_icon_layout(main: Node) -> void:
	print("--- badge placement (desktop + phone portrait) ---")
	var icon: CanvasLayer = main.save_icon
	var bar: Rect2 = main.stock_label.get_global_rect()
	var tb: Rect2 = main.toolbar.get_global_rect()
	var r: Rect2 = icon.badge_rect()
	check(main.map_bottom() == 208, "(desktop: map ends at 208)")
	check(r.end.y <= main.map_bottom(), "desktop: the badge is above the toolbar strip (%s)" % r)
	check(not r.intersects(bar), "desktop: the badge does not cover the stock bar (%s vs %s)" % [r, bar])
	check(not r.intersects(tb), "desktop: the badge does not cover the toolbar (%s vs %s)" % [r, tb])
	check(r.position.x >= 0 and r.end.x <= 256, "desktop: inside the 256 px canvas (%s)" % r)
	check(r.size.x >= 9 and r.size.y >= 12, "the badge is a small 9 x 9 icon with a bar (%s)" % r.size)

	# iPhone 13 portrait: 256 x 497, the deck from y = 256 down.
	var plan: Dictionary = PhoneLayoutScript.plan(Vector2i(1170, 1992), 3.0, true)
	main.apply_phone_layout(plan)
	await frames(3)
	var r2: Rect2 = icon.badge_rect()
	var deck: Rect2 = main.phone_deck.get_global_rect()
	check(main.map_bottom() == 256, "portrait: the map area ends at 256")
	check(r2.end.y <= main.map_bottom(), "portrait: the badge is above the deck (%s, map bottom %d)" % [r2, main.map_bottom()])
	check(not r2.intersects(deck), "portrait: the badge does not cover the phone deck (%s vs %s)" % [r2, deck])
	check(not r2.intersects(main.stock_label.get_global_rect()), "portrait: and not the stock bar")
	check(r2.end.x <= 256 and r2.position.y >= 0, "portrait: inside the 256 wide canvas (%s)" % r2)
	main.apply_phone_layout(PhoneLayoutScript.plan(Vector2i(1170, 1992), 3.0, true, false))
	await frames(2)


# --- 8. hand-over: start screen dissolve, opening iris in the new scene -----

func _test_handover() -> void:
	print("--- start screen hand-over and the opening iris ---")
	var main: Node = await new_main()
	main.set_process(false)
	await frames(4)
	main.show_start_screen()
	await frames(2)
	var s: Control = main.start_screen
	check(s != null and s.visible, "(start screen is up)")
	var tr: CanvasLayer = main.transition
	check(s.transition == tr, "the start screen uses main's transition")
	var asked := []
	s.on_new_game = func(id: String): asked.append(id)
	main.sfx.clear_log()
	click_control(s.start_button)
	check(asked.is_empty(), "Start game waits for the closing dissolve")
	check(tr.is_animating() and tr.catches_input(), "Start game plays the closing dissolve")
	check(main.sfx.requests.has("transition_whoosh"), "with the transition_whoosh")
	check(s.visible, "the start screen stays up until the screen is covered")
	tr.tick(0.36)
	check(asked.size() == 1, "then the hand-over runs (new game on %s)" % str(asked))
	check(not s.visible, "and the start screen is hidden for the swap")
	tr.cut_short()
	paused = false
	main.queue_free()
	await frames(2)

	# The opening half runs in the reloaded scene: pending_in in the new Main.
	TransitionScript.pending_in = {"kind": "iris", "seconds": 0.35}
	var m2: Node = await new_main()
	m2.set_process(false)
	var tr2: CanvasLayer = m2.transition
	check(TransitionScript.pending_in.is_empty(), "the new Main consumes the pending opening")
	check(tr2 != null and tr2.is_covering(), "the new Main holds the screen covered from its first frame")
	check(tr2.is_animating() or tr2.is_covering(), "and opens straight away")
	tr2.tick(0.5)
	check(not tr2.is_animating() and not tr2.is_covering() and not tr2.catches_input(),
		"the opening iris finishes and leaves the game playable")
	# Focus: the middle of the map when there is no Keep, the Keep when it is on screen.
	var mid := Vector2(128, m2.map_bottom() / 2.0)
	var fp: Vector2 = tr2.focus_point(m2)
	check(fp.is_equal_approx(mid), "no Keep: the iris opens on the camera centre (%s, want %s)" % [fp, mid])
	var e: Economy = m2.economy
	for r in e.resources.ids:
		e.resources.caps.erase(r)
		e.resources.stock[r] = 900.0
	check(e.try_place(m2.catalog.get_type("keep"), Vector2i(22, 38)) == "", "Keep placed for the focus check")
	m2.camera.jump_to(Vector2(22, 38) * 16.0 + Vector2(24, 24))
	var fp2: Vector2 = tr2.focus_point(m2)
	check(fp2.distance_to(mid) < 2.0, "Keep centred on screen: the iris opens on the Keep (%s, mid %s)" % [fp2, mid])
	m2.queue_free()
	await frames(2)
	paused = false


# --- 9. Reduce motion: cuts, sounds still play ------------------------------

func _test_reduce_motion() -> void:
	print("--- Reduce motion ---")
	var main: Node = await new_main()
	main.set_process(false)
	await frames(6)
	Look.reduce_motion = true
	var tr: CanvasLayer = main.transition
	check(not Look.motion(), "(Reduce motion on)")
	# transitions: a cut, 0 frames
	main.sfx.clear_log()
	check(not tr.close("dissolve", Vector2.ZERO, 0.35), "Reduce motion: the dissolve is a cut (nothing to animate)")
	check(not tr.is_animating() and not tr.is_covering() and not tr.catches_input(),
		"Reduce motion: nothing covers the screen and nothing catches input")
	check(not tr.open("iris", Vector2.ZERO, 0.35), "Reduce motion: the iris is a cut too")
	var swapped := [0]
	tr.close_then("dissolve", Vector2.ZERO, 0.35, func(): swapped[0] += 1)
	check(swapped[0] == 1, "Reduce motion: close_then swaps on the same frame (0 frames of animation)")
	check(main.sfx.requests.has("transition_whoosh"), "Reduce motion: the transition_whoosh still plays")
	# the Esc menu: no overshoot or slide, paused on the same frame
	main.toolbar.deselect()
	main.view.cancel_drag()
	await frames(1)
	var menu: Control = main.menu
	var rest_y: float = 0.0
	main.sfx.clear_log()
	key(KEY_ESCAPE)
	check(paused and menu.is_open(), "Reduce motion: Esc still pauses at once")
	check(not UiAnim.animating(menu.panel), "Reduce motion: no throw-up animation")
	check(menu.panel.scale.is_equal_approx(Vector2.ONE), "Reduce motion: the panel is its normal size at once")
	check(main.sfx.requests.has("menu_throw"), "Reduce motion: menu_throw still plays")
	rest_y = menu.panel.position.y
	menu.close()
	check(not paused and not menu.visible and not menu.is_open(), "Reduce motion: closing is instant (no drop-away)")
	check(menu.panel.position.y == rest_y and menu.panel.scale.is_equal_approx(Vector2.ONE),
		"Reduce motion: the panel is at rest straight away")
	await frames(1)
	# the start screen hand-over is a cut too, sound and all
	main.show_start_screen()
	await frames(2)
	var asked := []
	main.start_screen.on_new_game = func(id: String): asked.append(id)
	main.sfx.clear_log()
	click_control(main.start_screen.start_button)
	check(asked.size() == 1 and not main.start_screen.visible,
		"Reduce motion: Start game hands over on the same frame")
	check(not tr.is_animating() and not tr.catches_input(), "Reduce motion: no dissolve drawn")
	check(main.sfx.requests.has("transition_whoosh"), "Reduce motion: its whoosh still plays")
	paused = false
	# exit: a cut, the tone still plays, the badge still shows
	var quit_called := [0]
	main.quit_now = func(): quit_called[0] += 1
	main._exiting = false
	main.save_icon.stop()
	main.sfx.clear_log()
	main.set_process(false)
	main.exit_game()
	check(main.sfx.requests.has("exit_close"), "Reduce motion: exit_close still plays")
	check(main.save_icon.showing() and main.save_icon.phase == "bar", "Reduce motion: the save-on-quit badge shows")
	check(main.save_icon.alpha == 1.0, "Reduce motion: the badge shows solid, without a fade")
	await create_timer(0.25).timeout
	check(quit_called[0] == 1, "Reduce motion: the quit still waits for its save and runs")
	# the badge: no fade, same time on screen
	var icon: CanvasLayer = main.save_icon
	icon.set_process(false)
	icon.stop()
	icon.show_saved()
	var total := 0.0
	var faded := false
	while icon.showing() and total < 3.0:
		icon.tick(0.05)
		total += 0.05
		if icon.phase == "fade" or icon.alpha < 1.0:
			faded = true
	check(not faded, "Reduce motion: the badge never fades (alpha stays 1)")
	check(absf(total - (SaveIconScript.BAR_SECONDS + SaveIconScript.TICK_SECONDS + SaveIconScript.FADE_SECONDS)) <= 0.06,
		"Reduce motion: it still shows for the same %.2f s (%0.2f s)" % [SaveIconScript.BAR_SECONDS + SaveIconScript.TICK_SECONDS + SaveIconScript.FADE_SECONDS, total])
	# with motion on the badge is on screen for the same time too
	Look.reduce_motion = false
	icon.stop()
	icon.show_saved()
	var total2 := 0.0
	var saw_fade := false
	while icon.showing() and total2 < 3.0:
		icon.tick(0.05)
		total2 += 0.05
		if icon.phase == "fade":
			saw_fade = true
	check(saw_fade, "with motion on the badge fades out")
	check(absf(total2 - total) <= 0.06, "and it is on screen for the same time (%0.2f vs %0.2f s)" % [total2, total])
	main.queue_free()
	await frames(2)
	paused = false
