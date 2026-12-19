extends Control
## Start screen: the page that comes up when the game launches, before any map
## is played (the Windows exe and the web build; a phone gets it too).
##   Corner Kingdoms
##   Map: Green Meadow     tap to cycle the three maps (Jamie's pick, 2026-12-07:
##                         Green Meadow, Glacier Teeth, Ashfall Caldera)
##   Bot: Intermediate     tap to cycle No bot / Beginner / Intermediate / Expert
##                         (scripts/bots.gd: how hard the enemy clan pushes)
##   Start game    a NEW game on the chosen map with the chosen bot level
##                 (main.new_game -> MapCatalog.pending_new, as the pause
##                 menu's New game page does)
##   Load game / Load autosave   greyed out while there is no such file
##   Settings      the pause menu's Settings page; its Back returns here
##   Map editor    desktop only (never in a browser): opens scenes/map_editor.tscn
##                 to make and play your own maps (Dusk C-editor)
##   Exit          desktop only (no window to quit in a browser)
## The world behind it is paused (get_tree().paused) and the whole canvas takes
## every tap, so nothing of the game can be played until the game starts.
##
## It is built only when the engine started this scene (main._ready checks
## get_tree().current_scene == self), so tests and sims that add main.tscn
## themselves get a running game. `started_session` remembers that a game was
## entered: new_game() / load_game() reload the scene, and the reloaded Main
## must not show this page again.
##
## Look: the pause menu's frame, fonts and buttons (pause_menu.make_button,
## UiKit), so the two pages match. In the portrait phone layout the buttons
## grow to the deck's size (PhoneLayout.plan: at least 48 css px) and the text
## is PORTRAIT_FONT game px.

const UiKit := preload("res://scripts/ui_kit.gd")
const Layout := preload("res://scripts/phone_layout.gd")
const TransitionScript := preload("res://scripts/transition.gd")
const FONT_SIZE := UiKit.FONT_SIZE
const TITLE_COLOR := DuskColours.GOLD2   # palette gold2
const DIM := Color(DuskColours.OUTLINE, 0.85)
const BUTTON_W := 84               ## the pause menu's width (see pause_menu.gd)
const BUTTON_H := 13
const PORTRAIT_W := 152               ## content width in the portrait layout
## game px (readable on the 4 test phones). Pixelify Sans: 11 is its exact 1:1 pixel
## size (10 and 11 land on whole pixels; 12 does not), one step up from the desktop 10.
const PORTRAIT_FONT := 11
## True once a game has been started or loaded this run: the Main that the
## reload makes must not show the start screen again.
static var started_session := false

var menu: Control                     ## pause_menu.gd: its button style + Settings page
## func(map_id: String): start a new game on that map (main.new_game).
var on_new_game: Callable
## func(slot: String) -> String: load slot "manual"/"auto" ("" = loading).
var on_load: Callable
## func(slot: String) -> bool: does that save file exist?
var has_save: Callable
## func(): the Exit button (main.exit_game; tests replace it).
var on_exit: Callable
## func(): open the pause menu's Settings page (main.open_menu_settings).
var on_settings: Callable
## func(): open the map editor (Dusk C-editor). Wired in main.show_start_screen;
## with no hook the button changes to scenes/map_editor.tscn itself.
var on_editor: Callable
## Dusk A-ui: main's screen transition (set in main.show_start_screen). Start,
## Load and Exit play a closing dissolve on it before they hand over; the
## opening iris runs in the new scene.
var transition: CanvasLayer
var _leaving := false
var phone_plan: Dictionary = {}       ## the last PhoneLayout.plan ({} = desktop)

var panel: PanelContainer
var page: VBoxContainer
var title: Label
var map_button: Button               ## "Map: Green Meadow" - cycles the three maps
var bot_button: Button               ## "Bot: Intermediate" - cycles the bot levels
var start_button: Button
var load_button: Button
var load_auto_button: Button
var map_editor_button: Button         ## desktop only: opens the map editor
var settings_button: Button
var exit_button: Button
var message: Label
## Dusk C-editor: one line naming any broken file in user://maps/ (hidden when
## none were skipped); it sits under the Map button.
var skipped_note: Label
## Every button on the page, in order (tests measure them).
var buttons: Array[Button] = []
## The map and bot level the buttons show; "" = pick a starting default.
var map_id := ""
var bot_id := ""


func build() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # the game behind is paused
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP   # every tap is ours: nothing gets through
	visible = false
	if menu == null:
		push_error("start_screen: built without a pause menu (no button style)")
		return

	var dim := ColorRect.new()
	dim.color = DIM
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.tex_box("frame.png", 4, 6, 5))
	center.add_child(panel)
	page = VBoxContainer.new()
	page.add_theme_constant_override("separation", 3)
	panel.add_child(page)

	title = UiKit.label("Corner Kingdoms")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", TITLE_COLOR)
	page.add_child(title)

	map_button = _button("Map", press_map)
	bot_button = _button("Bot", press_bot)
	skipped_note = UiKit.label("")
	skipped_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	skipped_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	skipped_note.visible = false
	page.add_child(skipped_note)
	start_button = _button("Start game", press_start)
	load_button = _button("Load game", func(): press_load(SaveGame.MANUAL))
	load_auto_button = _button("Load autosave", func(): press_load(SaveGame.AUTO))
	map_editor_button = _button("Map editor", press_map_editor)
	settings_button = _button("Settings", press_settings)
	exit_button = _button("Exit", press_exit)
	for b in [map_button, bot_button, start_button, load_button, load_auto_button,
			map_editor_button, settings_button, exit_button]:
		page.add_child(b)
		buttons.append(b)
	exit_button.visible = not WindowSizer.is_web()
	map_editor_button.visible = not WindowSizer.is_web()
	sync_picks()

	message = UiKit.label("")
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.add_theme_color_override("font_color", TITLE_COLOR)
	page.add_child(message)
	message.visible = false

	apply_plan(phone_plan)
	refresh_saves()


func is_open() -> bool:
	return visible


## Show the page and stop the world behind it.
func open() -> void:
	visible = true
	get_tree().paused = true
	set_message("")
	MapCatalog.forget()       # a map just saved in the editor shows up in the picker
	sync_picks()
	refresh_saves()
	apply_plan(phone_plan)
	panel.reset_size()
	_report.call_deferred()


## The phone runs (tests/phone_grow.js, tests/phone_yard.js) tap "Start game" at
## the spot the page says (canvas pixels). One line per open; the debug deck's
## own dump covers the portrait run.
func _report() -> void:
	if not visible or start_button == null:
		return
	var r: Rect2 = start_button.get_global_rect()
	print("start_screen: start %d %d %d %d" % [int(r.position.x), int(r.position.y), int(r.size.x), int(r.size.y)])


## Grey out the Load buttons whose file is missing (as the pause menu does).
func refresh_saves() -> void:
	for pair in [[load_button, SaveGame.MANUAL], [load_auto_button, SaveGame.AUTO]]:
		var b: Button = pair[0]
		b.disabled = has_save.is_valid() and not has_save.call(pair[1])


func set_message(text: String) -> void:
	message.text = text
	message.visible = text != ""
	panel.reset_size()


## A random map id out of the catalog (the default pick on a fresh launch, so no
## map is favoured; the Map button changes it).
func random_map() -> String:
	var ids: Array = MapCatalog.ids()
	return str(ids[randi() % ids.size()])


## The two picker buttons show the real map name and bot level.
func sync_picks() -> void:
	if map_id == "" or not MapCatalog.ids().has(map_id):
		map_id = random_map()
	if bot_id == "" or not Bots.exists(bot_id):
		bot_id = Bots.current()
	if map_button != null:
		map_button.text = "Map: " + str(MapCatalog.load_map(map_id).get("name", map_id))
	if bot_button != null:
		bot_button.text = "Bot: " + Bots.name_of(bot_id)
	refresh_skipped()


## Dusk C-editor: the compact note under the Map button for broken user maps:
## the first skipped file and why (cut short), and how many more ("" hides it).
## The full reasons stay in MapCatalog.user_skipped().
func refresh_skipped() -> void:
	if skipped_note == null:
		return
	var skipped := MapCatalog.user_skipped()
	var text := ""
	if not skipped.is_empty():
		var first: Dictionary = skipped[0]
		var why := str(first.get("why", ""))
		if why.length() > 28:
			why = why.substr(0, 27) + "..."
		text = "Skipped %s: %s" % [str(first.get("file", "")), why]
		if skipped.size() > 1:
			text += " (+%d more)" % (skipped.size() - 1)
	skipped_note.text = text
	skipped_note.visible = text != ""


## Tap the Map button: the next map, wrapping round the three.
func press_map() -> void:
	var ids: Array = MapCatalog.ids()
	if ids.is_empty():
		return
	map_id = str(ids[(maxi(0, ids.find(map_id)) + 1) % ids.size()])
	sync_picks()


## Tap the Bot button: the next level, wrapping round No bot / Beginner /
## Intermediate / Expert.
func press_bot() -> void:
	var ids: Array = Bots.ids()
	if ids.is_empty():
		return
	bot_id = str(ids[(maxi(0, ids.find(bot_id)) + 1) % ids.size()])
	sync_picks()


## Start game: a new game on the chosen map, with the chosen bot level in force
## (main.new_game: MapCatalog.pending_new + a scene reload; it saves the level).
## Dusk A-ui: the screen stays up through the closing dissolve, then the swap.
func press_start() -> void:
	started_session = true
	Bots.set_level(bot_id)
	var go := func():
		visible = false
		if on_new_game.is_valid():
			on_new_game.call(map_id)
	_leave(go)


## Load game / Load autosave. There is no game in progress to lose, so one click
## is enough (the pause menu asks twice there).
func press_load(slot: String) -> void:
	if has_save.is_valid() and not has_save.call(slot):
		return
	started_session = true
	if not on_load.is_valid():
		visible = false
		return
	var go := func():
		var why: String = on_load.call(slot)
		if why != "":   # a broken file: stay here and say why
			visible = true
			set_message(why)
			if transition != null:
				transition.cut_short()   # uncover at once: the page is back
		else:
			visible = false
	_leave(go)


func press_settings() -> void:
	if on_settings.is_valid():
		on_settings.call()


## Dusk C-editor: Map editor (desktop only). Closes the page the same way Start
## and Exit do, then opens scenes/map_editor.tscn (or main's own hook).
func press_map_editor() -> void:
	var go := func():
		visible = false
		get_tree().paused = false
		if on_editor.is_valid():
			on_editor.call()
			return
		get_tree().change_scene_to_file("res://scenes/map_editor.tscn")
	_leave(go)


func press_exit() -> void:
	var go := func():
		if on_exit.is_valid():
			on_exit.call()
			return
		# No exit hook (a test or a odd build): same as main.exit_game.
		get_tree().quit()
	_leave(go, TransitionScript.EXIT_SECONDS, "exit_close")


## Hand over through the closing dissolve (Dusk A-ui). Off / no transition:
## `done` runs at once, on this frame, exactly as before. Reduce motion: a
## cut, still with the sound.
func _leave(done: Callable, seconds := TransitionScript.DISSOLVE_SECONDS, sound := TransitionScript.WHOOSH) -> void:
	if _leaving:
		return
	if transition == null or not TransitionScript.on():
		done.call()
		return
	_leaving = true
	var after := func():
		_leaving = false
		done.call()
	transition.close_then("dissolve", TransitionScript.NO_AT, seconds, after, sound)


## The portrait phone layout changed (PhoneLayout.plan): the buttons grow to at
## least the deck's 48 css px and the text to PORTRAIT_FONT game px, so a phone can tap and
## read them. Off / {}: the pause menu's 72 x 13 look.
func apply_plan(plan: Dictionary) -> void:
	phone_plan = plan
	var on := bool(plan.get("on", false))
	var w := PORTRAIT_W if on else BUTTON_W
	var h: int = maxi(20, int(plan.get("button", 0))) if on else BUTTON_H
	var f := PORTRAIT_FONT if on else FONT_SIZE
	var tf := PORTRAIT_FONT if on else FONT_SIZE
	for b in buttons:
		b.custom_minimum_size = Vector2(w, h)
		b.add_theme_font_size_override("font_size", f)
	title.add_theme_font_size_override("font_size", tf)
	message.add_theme_font_size_override("font_size", f)
	if skipped_note != null:
		skipped_note.add_theme_font_size_override("font_size", f)
		skipped_note.custom_minimum_size.x = PORTRAIT_W if on else 176
	if panel != null:
		panel.reset_size()


func _button(text: String, action: Callable) -> Button:
	var b: Button = menu.make_button(text, action)
	b.custom_minimum_size = Vector2(BUTTON_W, BUTTON_H)
	return b
