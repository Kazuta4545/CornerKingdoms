extends Control
## Pause menu: a centred panel over a dimmed game.
##   Menu page:     Resume, Save game, Load game, Load autosave, Settings, Exit
##                  + a message line ("Saved 14:03", "No save yet"...). Load
##                  asks for a second click first (the game in progress is
##                  replaced). Load buttons are greyed out while there is no
##                  such file.
##   Settings page: SFX slider, BGM slider (0-100 %, step 5), Screen shake
##                  on/off, Always on top on/off (desktop, Corner only), Window
##                  [Corner / Window / Full screen] (full screen stage 4; Normal /
##                  Full screen in a browser) with [Reset] beside it in Corner
##                  (back to the bottom-right corner), Difficulty slider (50-200 %, step 25, takes effect
##                  at once, name under it), Game speed button (x1 / x2 / x3,
##                  each click goes up one and wraps, takes effect at once), Phone
##                  layout button (Auto / Off: the portrait deck on a phone, or
##                  today's square; web build only, takes effect at once), Size dropdown
##                  (256 / 512 / 768 / 1024; sizes that don't fit the screen
##                  are greyed out), Back
## Opening pauses the whole game (get_tree().paused); this node keeps running
## (PROCESS_MODE_ALWAYS). The full-window background takes every mouse click,
## so nothing behind the menu can be clicked.
## Esc: on the Graphics page -> back to Settings; on the Settings page -> back to
## the menu; on the menu -> close.

signal opened
signal closed
## A volume slider moved ("sfx" or "bgm"): main plays the slider tick.
signal slider_moved(which: String)

const UI_DIR := "res://assets/sprites/ui/"
const UiKit := preload("res://scripts/ui_kit.gd")
const UiAnim := preload("res://scripts/ui_anim.gd")
const TransitionScript := preload("res://scripts/transition.gd")
const FONT_SIZE := UiKit.FONT_SIZE
const TEXT_COLOR := DuskColours.WHITE   # palette white
const DIM_TEXT := DuskColours.GREY2     # palette grey2 (disabled)
const TITLE_COLOR := DuskColours.GOLD2  # palette gold2
const DIM := Color(DuskColours.OUTLINE, 0.55)
## 84 holds the widest button text in Pixelify Sans 10 ("Click to confirm" 78 px plus
## the 2 px margins); it was 72 for the old 8 px font. The start screen matches it.
const BUTTON_W := 84
const SLIDER_STEP := 5

var settings: SettingsStore
## func(scale: int) -> int: resize the window, return the scale really used.
var on_scale_changed: Callable
## func() -> Rect2i: the usable screen area (tests pass a fake screen).
var usable_provider: Callable = WindowSizer.current_usable
## Called by Exit. Default saves and quits; tests replace it.
var on_exit: Callable
## func() -> String: save the game ("" = saved, else the reason).
var on_save: Callable
## func(slot: String) -> String: load slot "manual"/"auto" ("" = loading).
var on_load: Callable
## func(slot: String) -> bool: does that save file exist?
var has_save: Callable
## func(pct: int): the Difficulty slider moved.
var on_difficulty_changed: Callable
## func(speed: int): the Game speed button was clicked (1, 2 or 3).
var on_speed_changed: Callable
## func(mode: String): the Phone layout button was clicked ("auto" or "off").
var on_phone_layout_changed: Callable
## func(on: bool): the Day and night button was clicked (main hides / shows the look).
var on_day_night_changed: Callable
var on_ambience_changed: Callable   ## ALIVE stage 4: Settings > Ambience
## Settings > Graphics (the polish pass): called with the key that changed
## ("lights" / "shadows" / "effects" / "reduce_motion") after Look.apply().
var on_look_changed: Callable
## func(on: bool): the Always on top button was clicked (main pins the window).
var on_top_changed: Callable
## func(): the Window [Reset] button (main puts the window back in the corner).
var on_window_reset: Callable
## Full screen stage 4 (docs/FULLSCREEN_PLAN.md).
## func(mode: String): the Window row was set to "corner" / "window" / "full"
## (main's switch changes the window and the canvas).
var on_mode_changed: Callable
## func(pixel: int): the Size row in Window / Full screen (0 = auto).
var on_pixel_changed: Callable
## func() -> Array: the modes this build offers (main's switch: Corner / Window /
## Full screen, or Normal / Full screen in a browser).
var modes_provider: Callable
## func() -> Vector2i: the page the pixel sizes are planned on (main's switch:
## the window's size, or the screen in Full screen).
var page_provider: Callable
## func(map_id: String): start a new game ("" = same map).
var on_new_game: Callable
## Set by open_settings_from_start(): the start screen to go back to. Back and
## Esc on the Settings page then return there instead of to the menu page (the
## menu stays out of the way; the game is still paused by the start screen).
var start_back: Callable = Callable()
## New game page (map picker): map name, biome, caves, preview, < > and Start.
var new_page: VBoxContainer
var new_button: Button            ## "New game" on the menu page
var new_preview: TextureRect
var new_name: Label
var new_info: Label
var new_count: Label
var new_prev: Button
var new_next: Button
var new_bot: Button                     ## "Bot: Intermediate" - cycles the bot levels
var new_start: Button
var new_back: Button
var new_index := 0
var _new_armed := false

var main_page: VBoxContainer
var save_button: Button
var load_button: Button
var load_auto_button: Button
var message: Label               ## result of Save / Load on the menu page
var difficulty_slider: HSlider
var difficulty_value: Label
var difficulty_name: Label
var speed_button: Button         ## "Game speed" row: x1 -> x2 -> x3 -> x1
var phone_button: Button         ## "Phone layout" row: Auto <-> Off (web build)
var phone_row: HBoxContainer
var _armed := ""                 ## slot whose Load was clicked once (asks again)
var settings_page: VBoxContainer
var resume_button: Button
var settings_button: Button
var exit_button: Button
var back_button: Button
var sfx_slider: HSlider
var bgm_slider: HSlider
var sfx_value: Label
var bgm_value: Label
var shake_button: Button
## Day and night (stage D1): the look's Settings switch (ON by default).
var day_night_button: Button
var ambience_button: Button
## Settings > Graphics: its own page (the Settings page is full at 256 px).
var graphics_button: Button
var graphics_page: VBoxContainer
var graphics_back: Button
var lights_button: Button
var shadows_button: Button
var effects_button: Button
var reduce_motion_button: Button
var on_top_button: Button
var on_top_row: HBoxContainer
var window_button: Button         ## "Reset": window back to the corner (Corner only)
var window_row: HBoxContainer     ## the Reset part of the Window row (hidden in a browser)
## Full screen stage 4: "Window [Corner]" - the window mode picker (and Reset
## beside it in the corner), and the Size row's corner / pixel sizes.
var mode_picker: OptionButton
var mode_row: HBoxContainer
var phone_on := false             ## the portrait phone layout owns the canvas: no Window row
var size_picker: OptionButton
var panel: PanelContainer
## "Your Keep fell" page (raids): Load game, Load autosave, New game, Exit.
## While it shows, Esc and Resume can't close the menu.
var fallen_page: VBoxContainer
var fallen_load: Button
var fallen_load_auto: Button
var fallen_new: Button
var fallen_exit: Button
var fallen := false
var _pages: VBoxContainer
## Pages added by add_page() (village mode: Achievements). None in old games.
var extra_pages: Array[Control] = []
## Dusk A-ui: main's screen transition and sound player (set in main._ready).
var transition: CanvasLayer
var sfx: Node
var _closing := false            ## the panel is dropping away (close already took effect)
var _ignored: Array = []         ## [control, its mouse_filter] while it drops away


func build(p_settings: SettingsStore) -> void:
	settings = p_settings
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP   # eats clicks meant for the game
	visible = false
	if not on_exit.is_valid():
		on_exit = func():
			settings.save()
			get_tree().quit()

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
	var pages := VBoxContainer.new()
	panel.add_child(pages)
	_pages = pages

	# --- Menu page
	main_page = _page("Paused")
	pages.add_child(main_page)
	resume_button = _button("Resume", close)
	save_button = _button("Save game", press_save)
	load_button = _button("Load game", func(): press_load(SaveGame.MANUAL))
	load_auto_button = _button("Load autosave", func(): press_load(SaveGame.AUTO))
	settings_button = _button("Settings", show_settings)
	new_button = _button("New game", show_new_game)
	exit_button = _button("Exit", func(): on_exit.call())
	for b in [resume_button, save_button, load_button, load_auto_button, new_button, settings_button, exit_button]:
		main_page.add_child(b)
	message = UiKit.label("")
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.custom_minimum_size = Vector2(BUTTON_W, 0)
	message.add_theme_color_override("font_color", TITLE_COLOR)
	# Always room for 2 lines, so the panel (centred) never changes height and
	# the buttons never jump away from the mouse between the two Load clicks.
	main_page.add_child(message)
	message.custom_minimum_size.y = message.get_line_height() * 2   # after add_child: 8 px font

	# --- Settings page
	settings_page = _page("Settings")
	pages.add_child(settings_page)
	var sfx_row := _slider_row("SFX")
	sfx_slider = sfx_row[0]
	sfx_value = sfx_row[1]
	var bgm_row := _slider_row("BGM")
	bgm_slider = bgm_row[0]
	bgm_value = bgm_row[1]
	sfx_slider.value = settings.sfx
	bgm_slider.value = settings.bgm
	_show_percent(sfx_value, settings.sfx)
	_show_percent(bgm_value, settings.bgm)
	sfx_slider.value_changed.connect(_on_sfx)
	bgm_slider.value_changed.connect(_on_bgm)

	shake_button = _toggle_row("Screen shake", func(): set_shake(not settings.screen_shake))
	_show_shake()
	on_top_button = _toggle_row("Always on top", press_on_top)
	on_top_row = on_top_button.get_parent()
	show_on_top()
	# Full screen stage 4: the Window row is the mode picker, with Reset beside
	# it. Reset keeps `window_button` / `window_row` (and so a browser, which
	# has no corner window, still hides that part of the row); the picker is
	# there wherever a mode can be picked.
	mode_row = HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 3)
	mode_row.add_child(UiKit.label("Window", 0))
	mode_picker = _picker()
	_build_mode_items()
	mode_row.add_child(mode_picker)
	settings_page.add_child(mode_row)
	window_button = _button("Reset", func(): if on_window_reset.is_valid(): on_window_reset.call())
	window_button.custom_minimum_size = Vector2(28, 13)
	window_row = HBoxContainer.new()
	window_row.add_theme_constant_override("separation", 3)
	window_row.add_child(window_button)
	mode_row.add_child(window_row)
	show_mode()

	var diff_row := _slider_row("Foes")
	difficulty_slider = diff_row[0]
	difficulty_value = diff_row[1]
	difficulty_slider.min_value = SettingsStore.DIFFICULTY_MIN
	difficulty_slider.max_value = SettingsStore.DIFFICULTY_MAX
	difficulty_slider.step = SettingsStore.DIFFICULTY_STEP
	difficulty_slider.value = settings.difficulty
	difficulty_name = UiKit.label("")
	difficulty_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	settings_page.add_child(difficulty_name)
	_show_difficulty()
	difficulty_slider.value_changed.connect(_on_difficulty)

	speed_button = _toggle_row("Game speed", press_speed)
	_show_speed()

	# The portrait layout only exists in a browser (the Windows exe is always the
	# 256 x 256 square), so the row is hidden on everything else.
	phone_button = _toggle_row("Phone layout", press_phone_layout)
	phone_row = phone_button.get_parent()
	_show_phone_layout()
	phone_row.visible = WindowSizer.is_web()

	day_night_button = _toggle_row("Day and night", press_day_night)
	_show_day_night()

	ambience_button = _toggle_row("Ambience", press_ambience)
	_show_ambience()

	graphics_button = _toggle_row("Graphics", show_graphics)
	graphics_button.text = "Open"

	var size_row := HBoxContainer.new()
	size_row.add_theme_constant_override("separation", 3)
	size_row.add_child(UiKit.label("Size", 22))
	size_picker = _picker()
	size_picker.item_selected.connect(_on_size_picked)
	size_row.add_child(size_picker)
	settings_page.add_child(size_row)

	# In a web browser there is no window to resize and nothing to quit. (Reset
	# and Always on top are hidden there by show_mode(); the Window row's mode
	# picker still offers Normal / Full screen.)
	if WindowSizer.is_web():
		exit_button.visible = false
		size_row.visible = false

	back_button = _button("Back", _settings_back)
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	settings_page.add_child(back_button)

	# --- Graphics page (Settings > Graphics: the polish pass's look switches)
	graphics_page = _page("Graphics")
	graphics_page.visible = false
	pages.add_child(graphics_page)
	lights_button = _toggle_row("Lights", press_lights, graphics_page)
	shadows_button = _toggle_row("Shadows", press_look.bind("shadows"), graphics_page)
	effects_button = _toggle_row("Effects", press_look.bind("effects"), graphics_page)
	reduce_motion_button = _toggle_row("Reduce motion", press_look.bind("reduce_motion"), graphics_page)
	_show_look()
	graphics_back = _button("Back", show_settings)
	graphics_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	graphics_page.add_child(graphics_back)

	# --- New game page (map picker)
	new_page = _page("New game")
	new_page.add_theme_constant_override("separation", 1)   # the taller preview must still fit 256 px
	pages.add_child(new_page)
	new_preview = TextureRect.new()
	new_preview.custom_minimum_size = Vector2(96, 128)
	new_preview.stretch_mode = TextureRect.STRETCH_SCALE
	new_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	new_preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	new_preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	new_page.add_child(new_preview)
	new_name = UiKit.label("")
	new_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	new_name.add_theme_color_override("font_color", TITLE_COLOR)
	new_page.add_child(new_name)
	new_info = UiKit.label("")
	new_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	new_page.add_child(new_info)
	var pick_row := HBoxContainer.new()
	pick_row.add_theme_constant_override("separation", 3)
	pick_row.alignment = BoxContainer.ALIGNMENT_CENTER
	new_prev = _button("<", func(): pick_map(new_index - 1))
	new_prev.custom_minimum_size = Vector2(16, 13)
	new_count = UiKit.label("", 34)
	new_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	new_next = _button(">", func(): pick_map(new_index + 1))
	new_next.custom_minimum_size = Vector2(16, 13)
	for c in [new_prev, new_count, new_next]:
		pick_row.add_child(c)
	new_page.add_child(pick_row)
	new_bot = _button("Bot", press_new_bot)
	new_bot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	new_page.add_child(new_bot)
	new_start = _button("Start", press_new_start)
	new_start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	new_page.add_child(new_start)
	new_back = _button("Back", _new_back)
	new_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	new_page.add_child(new_back)
	new_page.visible = false

	# --- "Your Keep fell" page
	fallen_page = _page("Your Keep fell")
	pages.add_child(fallen_page)
	var why := UiKit.label("The town is lost.")
	why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fallen_page.add_child(why)
	fallen_load = _button("Load game", func(): _fallen_load(SaveGame.MANUAL))
	fallen_load_auto = _button("Load autosave", func(): _fallen_load(SaveGame.AUTO))
	fallen_new = _button("New game", show_new_game)
	fallen_exit = _button("Exit", func(): on_exit.call())
	for b in [fallen_load, fallen_load_auto, fallen_new, fallen_exit]:
		fallen_page.add_child(b)
	if WindowSizer.is_web():
		fallen_exit.visible = false
	fallen_page.visible = false
	show_main()


func is_open() -> bool:
	return visible and not _closing


func open() -> void:
	if _closing:
		_finish_close()   # opening again during the drop-away: take it back at once
	if visible:
		return
	UiAnim.open_panel(self)   # D3: the whole menu fades in
	get_tree().paused = true
	set_message("")
	show_main()
	# Dusk A-ui (U1): the panel throws up from below with a 2 px overshoot.
	# Esc still pauses on this very frame (above); the throw is looks only,
	# and a click on a button during it lands on that button.
	if transition != null and TransitionScript.on():
		if Look.motion():
			UiAnim.throw_up(panel)
		if sfx != null:
			sfx.play("menu_throw")
	opened.emit()


func close() -> void:
	if not visible or _closing or fallen:
		return
	start_back = Callable()
	size_picker.get_popup().hide()
	_armed = ""
	get_tree().paused = false
	settings.save()
	# Dusk A-ui: the panel drops away over DROP_SECONDS while the game runs
	# again at once; the menu stops taking clicks on its buttons meanwhile.
	if panel != null and transition != null and TransitionScript.on() and Look.motion():
		_closing = true
		_block_input()
		closed.emit()
		UiAnim.throw_down(panel)
		return
	visible = false
	closed.emit()


## While the panel drops away its buttons must not be clicked: the menu itself
## keeps eating clicks (nothing reaches the world), the page ignores them.
func _block_input() -> void:
	_restore_input()
	_ignored.clear()
	_collect_ignore(panel)


func _collect_ignore(n: Node) -> void:
	if n is Control and n != panel:
		_ignored.append([n, (n as Control).mouse_filter])
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for ch in n.get_children():
		_collect_ignore(ch)


func _restore_input() -> void:
	for pair in _ignored:
		var c = pair[0]
		if c != null and is_instance_valid(c):
			c.mouse_filter = pair[1]
	_ignored.clear()


## The drop-away finished: the menu is gone, ready for the next open.
func _finish_close() -> void:
	_restore_input()
	if panel != null:
		UiAnim.stop_throw(panel)
	_closing = false
	visible = false


func toggle() -> void:
	if visible:
		close()
	else:
		open()


## The open fade (D3) and the throw-up. The menu keeps running while the game
## is paused, and the animations keep real seconds whatever the game speed.
func _process(delta: float) -> void:
	var real := GameSpeed.real_delta(delta)
	if UiAnim.animating(self):
		UiAnim.step(self, real)
	if panel != null and UiAnim.animating(panel):
		UiAnim.step(panel, real)
	if _closing and panel != null and not UiAnim.animating(panel):
		_finish_close()


func show_main() -> void:
	UiAnim.stop_throw(panel)   # a page change cancels a running throw-up
	_hide_extra()
	main_page.visible = true
	settings_page.visible = false
	fallen_page.visible = false
	new_page.visible = false
	_armed = ""
	refresh_saves()
	panel.reset_size()


## Grey out Load buttons whose file doesn't exist; reset their text.
func refresh_saves() -> void:
	for pair in [[load_button, SaveGame.MANUAL, "Load game"], [load_auto_button, SaveGame.AUTO, "Load autosave"]]:
		var b: Button = pair[0]
		b.text = pair[2]
		b.disabled = has_save.is_valid() and not has_save.call(pair[1])


## Message under the buttons ("" = blank; its space is always kept).
func set_message(text: String) -> void:
	message.text = text


## Save game button.
func press_save() -> void:
	_armed = ""
	refresh_saves()
	if not on_save.is_valid():
		return
	var why: String = on_save.call()
	set_message(why if why != "" else "Saved " + Time.get_time_string_from_system().left(5))
	refresh_saves()


## Load buttons: the first click asks, the second loads.
func press_load(slot: String) -> void:
	if _armed != slot:
		refresh_saves()
		_armed = slot
		(load_auto_button if slot == SaveGame.AUTO else load_button).text = "Click to confirm"
		set_message("Click again: this game is lost")   # two lines in Pixelify Sans 10
		return
	_armed = ""
	refresh_saves()
	if not on_load.is_valid():
		return
	var why: String = on_load.call(slot)
	set_message(why if why != "" else "Loading...")


func show_settings() -> void:
	UiAnim.stop_throw(panel)   # a page change cancels a running throw-up
	_hide_extra()
	main_page.visible = false
	settings_page.visible = true
	fallen_page.visible = false
	new_page.visible = false
	show_mode()
	refresh_sizes()
	panel.reset_size()


## The start screen's Settings button: this page alone, before a game is
## running. Back (or Esc) goes to `start_back` instead of the menu page, and the
## game stays paused. main.open_menu_settings() sets start_back and calls this.
func open_settings_from_start() -> void:
	UiAnim.stop_throw(panel)   # a page change cancels a running throw-up
	visible = true
	get_tree().paused = true
	set_message("")
	_hide_extra()
	main_page.visible = false
	fallen_page.visible = false
	new_page.visible = false
	settings_page.visible = true
	show_mode()
	refresh_sizes()
	panel.reset_size()
	opened.emit()


## Settings page Back (and Esc): the start screen when it was opened from
## there, else the menu page.
func _settings_back() -> void:
	if start_back.is_valid():
		var c := start_back
		start_back = Callable()
		visible = false
		settings.save()
		c.call()
		return
	show_main()


## The Keep fell: pause and show only the fallen page (it can't be closed;
## the way on is Load or New game).
func show_fallen() -> void:
	UiAnim.stop_throw(panel)   # a page change cancels a running throw-up
	fallen = true
	visible = true
	get_tree().paused = true
	_hide_extra()
	main_page.visible = false
	settings_page.visible = false
	new_page.visible = false
	fallen_page.visible = true
	fallen_load.disabled = has_save.is_valid() and not has_save.call(SaveGame.MANUAL)
	fallen_load_auto.disabled = has_save.is_valid() and not has_save.call(SaveGame.AUTO)
	panel.reset_size()
	opened.emit()


func _fallen_load(slot: String) -> void:
	if on_load.is_valid():
		on_load.call(slot)


## Map picker page. Starts on the map being played (`current_map`).
var current_map := MapCatalog.DEFAULT_ID


func show_new_game() -> void:
	UiAnim.stop_throw(panel)   # a page change cancels a running throw-up
	_hide_extra()
	MapCatalog.forget()        # a user map saved while playing shows up in the picker
	main_page.visible = false
	settings_page.visible = false
	fallen_page.visible = false
	new_page.visible = true
	new_index = maxi(0, MapCatalog.ids().find(current_map))
	pick_map(new_index)
	sync_new_bot()
	panel.reset_size()


## Show map number `i` (wraps around) on the New game page.
func pick_map(i: int) -> void:
	var ids: Array = MapCatalog.ids()
	new_index = posmod(i, ids.size())
	var id: String = ids[new_index]
	var m := MapCatalog.load_map(id)
	var b := MapCatalog.biome(str(m.get("biome", "meadow")))
	new_preview.texture = ImageTexture.create_from_image(MapCatalog.preview_image(id))
	new_name.text = str(m.get("name", id))
	new_info.text = "%s, %d caves" % [b.get("name", "?"), m.get("caves", []).size()]
	new_count.text = "%d/%d" % [new_index + 1, ids.size()]
	_new_armed = false
	new_start.text = "Start"


## The Bot button label: the level that is in force (the one Start will use).
func sync_new_bot() -> void:
	if new_bot != null:
		new_bot.text = "Bot: " + Bots.name_of(Bots.current())


## Tap the Bot button on the New game page: the next level, wrapping round
## No bot / Beginner / Intermediate / Expert. The level is put in force at once
## (main.new_game saves it), so the new game starts with what the button shows.
func press_new_bot() -> void:
	var ids: Array = Bots.ids()
	if ids.is_empty():
		return
	var at: int = ids.find(Bots.current())
	Bots.set_level(str(ids[(maxi(0, at) + 1) % ids.size()]))
	sync_new_bot()
	_new_armed = false
	new_start.text = "Start"


func _new_back() -> void:
	if fallen:
		show_fallen()
	else:
		show_main()


func selected_map() -> String:
	return MapCatalog.ids()[new_index]


## Start: the first click asks (the game in progress is lost), the second starts.
func press_new_start() -> void:
	if not _new_armed and not fallen:
		_new_armed = true
		new_start.text = "Click to confirm"
		return
	_new_armed = false
	if on_new_game.is_valid():
		on_new_game.call(selected_map())


func on_settings_page() -> bool:
	return visible and settings_page.visible


## Grey out sizes that don't fit the usable screen area; tick the current one.
## In Corner this is today's row (256 x N); in Window / Full screen it is the
## pixel size: Auto, then each whole size with the canvas it gives.
func refresh_sizes() -> void:
	if _mode() != "corner":
		_refresh_pixels()
		return
	size_picker.clear()
	for n in range(1, WindowSizer.MAX_SCALE + 1):
		size_picker.add_item(_size_text(n, true), n)
	var usable: Rect2i = usable_provider.call()
	var headless := DisplayServer.get_name() == "headless" and usable.size == Vector2i.ZERO
	for i in size_picker.item_count:
		var n := i + 1
		var ok := headless or WindowSizer.fits(usable, n)
		size_picker.set_item_disabled(i, not ok and n != 1)
		size_picker.set_item_text(i, _size_text(n, ok or n == 1))
	size_picker.select(clampi(settings.scale, 1, WindowSizer.MAX_SCALE) - 1)


## The Size row in Window / Full screen: "Auto (W x H)" then "xS W x H".
func _refresh_pixels() -> void:
	var page: Vector2i = page_provider.call() if page_provider.is_valid() else Vector2i(WindowSizer.BASE, WindowSizer.BASE)
	page = Vector2i(maxi(page.x, 1), maxi(page.y, 1))
	var auto: Dictionary = WindowMode.plan(_mode(), page, 0)
	var top: int = WindowMode.max_pixel(page)
	size_picker.clear()
	size_picker.add_item("Auto (%d x %d)" % [auto.canvas.x, auto.canvas.y], 0)
	for s in range(1, top + 1):
		var c: Vector2i = WindowMode.plan(_mode(), page, s).canvas
		size_picker.add_item("x%d %d x %d" % [s, c.x, c.y], s)
	size_picker.select(clampi(int(settings.pixel), 0, top))


## Pick a size by scale (1-4) the same way a click in the dropdown does.
func choose_scale(n: int) -> void:
	var i := n - 1
	if i < 0 or i >= size_picker.item_count or size_picker.is_item_disabled(i):
		return
	size_picker.select(i)
	_on_size_picked(i)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if fallen:
			get_viewport().set_input_as_handled()
			return
		if new_page.visible:
			new_back.pressed.emit()
		elif graphics_page != null and graphics_page.visible:
			show_settings()
		elif settings_page.visible:
			_settings_back()
		else:
			close()
		get_viewport().set_input_as_handled()


func _on_sfx(v: float) -> void:
	settings.sfx = int(v)
	SettingsStore.set_bus_percent(SettingsStore.SFX_BUS, settings.sfx)
	_show_percent(sfx_value, settings.sfx)
	settings.save()
	slider_moved.emit("sfx")


func _on_bgm(v: float) -> void:
	settings.bgm = int(v)
	SettingsStore.set_bus_percent(SettingsStore.BGM_BUS, settings.bgm)
	_show_percent(bgm_value, settings.bgm)
	settings.save()
	slider_moved.emit("bgm")


func _on_difficulty(v: float) -> void:
	var pct := SettingsStore.clean_difficulty(v)
	settings.difficulty = pct
	_show_difficulty()
	if on_difficulty_changed.is_valid():
		on_difficulty_changed.call(pct)
	settings.save()
	slider_moved.emit("difficulty")


func _show_difficulty() -> void:
	_show_percent(difficulty_value, settings.difficulty)
	difficulty_name.text = "Difficulty: " + SettingsStore.difficulty_name(settings.difficulty)


## Game speed button: each click goes x1 -> x2 -> x3 -> x1.
func press_speed() -> void:
	set_speed(settings.speed % SettingsStore.SPEED_MAX + 1)


## Store speed `n` (cleaned to 1..3), tell main at once and save.
func set_speed(n: int) -> void:
	settings.speed = SettingsStore.clean_speed(n)
	_show_speed()
	if on_speed_changed.is_valid():
		on_speed_changed.call(settings.speed)
	settings.save()


func _show_speed() -> void:
	speed_button.text = "x%d" % settings.speed


## Phone layout button: each click goes Auto -> Off -> Auto.
func press_phone_layout() -> void:
	set_phone_layout("off" if settings.phone_layout != "off" else "auto")


## Store the phone layout ("auto" = the screen decides, "off" = the square), tell
## main at once (phone_canvas plans again) and save.
func set_phone_layout(mode: String) -> void:
	settings.phone_layout = SettingsStore.clean_phone_layout(mode)
	_show_phone_layout()
	if on_phone_layout_changed.is_valid():
		on_phone_layout_changed.call(settings.phone_layout)
	settings.save()


func _show_phone_layout() -> void:
	phone_button.text = "Off" if settings.phone_layout == "off" else "Auto"


## Turn the 1 px screen shake on or off (saved at once).
func set_shake(on: bool) -> void:
	settings.screen_shake = on
	_show_shake()
	settings.save()


func _show_shake() -> void:
	shake_button.text = "On" if settings.screen_shake else "Off"


## Day and night button: main hides / shows the look, both sides save.
func press_day_night() -> void:
	set_day_night(not settings.day_night)


func set_day_night(on: bool) -> void:
	settings.day_night = on
	_show_day_night()
	if on_day_night_changed.is_valid():
		on_day_night_changed.call(on)
	settings.save()


func _show_day_night() -> void:
	day_night_button.text = "On" if settings.day_night else "Off"


## Ambience button (ALIVE stage 4): main turns the breeze, the sway and the
## living floor on or off, both sides save.
func press_ambience() -> void:
	set_ambience(not settings.ambience)


func set_ambience(on: bool) -> void:
	settings.ambience = on
	_show_ambience()
	if on_ambience_changed.is_valid():
		on_ambience_changed.call(on)
	settings.save()


func _show_ambience() -> void:
	ambience_button.text = "On" if settings.ambience else "Off"


## Settings > Graphics: the polish pass's four look switches on their own page.
func show_graphics() -> void:
	UiAnim.stop_throw(panel)   # a page change cancels a running throw-up
	_hide_extra()
	main_page.visible = false
	settings_page.visible = false
	fallen_page.visible = false
	new_page.visible = false
	graphics_page.visible = true
	_show_look()
	panel.reset_size()


## One Graphics switch flips: saved at once, copied into Look (look.gd), and
## main is told which one (to redraw what it caches).
func press_look(key: String) -> void:
	settings.set(key, not bool(settings.get(key)))
	settings.save()
	Look.apply(settings)
	_show_look()
	if on_look_changed.is_valid():
		on_look_changed.call(key)


## Lights row (Dusk B-lights K15): Auto -> Full -> Simple -> Off -> Auto. A
## level picked by hand turns Auto off (the setting is no longer "auto").
func press_lights() -> void:
	var order := Look.LEVELS
	var i := order.find(settings.lights_level)
	settings.lights_level = order[(i + 1) % order.size()] if i >= 0 else "auto"
	settings.save()
	Look.apply(settings)
	_show_look()
	if on_look_changed.is_valid():
		on_look_changed.call("lights")


func _show_look() -> void:
	lights_button.text = Look.level_name(settings.lights_level)
	shadows_button.text = "On" if settings.shadows else "Off"
	effects_button.text = "On" if settings.effects else "Off"
	reduce_motion_button.text = "On" if settings.reduce_motion else "Off"


## Always on top button: main changes the window, the setting and both buttons.
func press_on_top() -> void:
	if on_top_changed.is_valid():
		on_top_changed.call(not settings.on_top)
	else:
		settings.on_top = not settings.on_top
		settings.save()
		show_on_top()


func show_on_top() -> void:
	on_top_button.text = "On" if settings.on_top else "Off"


# --- Window modes (full screen stage 4) ---------------------------------------

## The mode in force, cleaned: Corner / Window / Full screen.
func _mode() -> String:
	return SettingsStore.clean_mode(settings.mode)


## The modes this build offers (main's switch: two in a browser).
func _modes() -> Array:
	if modes_provider.is_valid():
		return modes_provider.call()
	return WindowSwitch.WEB_MODES if WindowSizer.is_web() else WindowSwitch.DESKTOP_MODES


## The mode names on this build (the picker's items, in _modes() order).
func _mode_names() -> Array:
	return ["Normal", "Full screen"] if WindowSizer.is_web() else ["Corner", "Window", "Full screen"]


## The picker's items: the mode names, id = the mode's place in _modes().
func _build_mode_items() -> void:
	mode_picker.clear()
	if mode_picker.item_selected.is_connected(_on_mode_picked):
		mode_picker.item_selected.disconnect(_on_mode_picked)
	var names := _mode_names()
	var ms := _modes()
	for i in ms.size():
		mode_picker.add_item(names[i] if i < names.size() else str(ms[i]), i)
	mode_picker.item_selected.connect(_on_mode_picked)


## The rows that follow the mode: the picker's tick, Reset and Always on top
## (Corner only, and never in a browser), and no Window row on a phone.
func show_mode() -> void:
	if mode_picker == null:
		return
	var ms := _modes()
	var names := _mode_names()
	var stale := mode_picker.item_count != names.size()
	for i in names.size():
		if not stale and mode_picker.get_item_text(i) != names[i]:
			stale = true
	if stale:
		_build_mode_items()
	mode_picker.select(maxi(0, ms.find(_mode())))
	var corner := _mode() == "corner" and not WindowSizer.is_web()
	window_row.visible = corner
	on_top_row.visible = corner
	mode_row.visible = not phone_on


## The player picked a mode in the Window row: main changes the window (its
## switch saves the mode; the picker and the rows follow).
func _on_mode_picked(i: int) -> void:
	var ms := _modes()
	if i < 0 or i >= ms.size():
		return
	settings.mode = SettingsStore.clean_mode(ms[i])
	if on_mode_changed.is_valid():
		on_mode_changed.call(settings.mode)
	show_mode()
	refresh_sizes()
	settings.save()
	if panel != null:
		panel.reset_size()


## The portrait phone layout owns the canvas (main.apply_phone_layout): the
## Window row goes away while it is on.
func set_phone(on: bool) -> void:
	phone_on = on
	if mode_row != null:
		mode_row.visible = not on


func _on_size_picked(i: int) -> void:
	if i < 0 or i >= size_picker.item_count:
		return
	if _mode() != "corner":
		# Window / Full screen: the pixel size (0 = auto).
		var pixel := SettingsStore.clean_pixel(int(size_picker.get_item_id(i)))
		settings.pixel = pixel
		if on_pixel_changed.is_valid():
			on_pixel_changed.call(pixel)
		settings.save()
		refresh_sizes()
		return
	var used := i + 1
	if on_scale_changed.is_valid():
		used = on_scale_changed.call(i + 1)
	settings.scale = used
	settings.save()
	size_picker.select(used - 1)


func _show_percent(l: Label, v: int) -> void:
	l.text = "%d%%" % v


static func _size_text(n: int, fits: bool) -> String:
	var px := WindowSizer.BASE * n
	return ("%d x %d" % [px, px]) if fits else ("%d too big" % px)


# --- Building blocks --------------------------------------------------------

## Extra page (village mode: Achievements): a button above Exit on the menu
## page opens it; `on_show` runs each time. The caller fills the page (its
## first child is the title label) and adds its own Back button.
func add_page(button_text: String, title: String, on_show: Callable) -> VBoxContainer:
	var page := _page(title)
	page.visible = false
	_pages.add_child(page)
	extra_pages.append(page)
	var b := _button(button_text, func(): _show_extra(page, on_show))
	main_page.add_child(b)
	main_page.move_child(b, exit_button.get_index())
	return page


## A menu-styled button (for add_page callers).
func make_button(text: String, action: Callable) -> Button:
	if action.is_valid():
		return _button(text, action)
	var b := _button(text, func(): pass)
	return b


func _show_extra(page: Control, on_show: Callable) -> void:
	UiAnim.stop_throw(panel)   # a page change cancels a running throw-up
	main_page.visible = false
	settings_page.visible = false
	fallen_page.visible = false
	new_page.visible = false
	_hide_extra()
	page.visible = true
	if on_show.is_valid():
		on_show.call()
	panel.reset_size()


func _hide_extra() -> void:
	for p in extra_pages:
		p.visible = false
	if graphics_page != null:
		graphics_page.visible = false


func _page(title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	var t := UiKit.label(title)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_color_override("font_color", TITLE_COLOR)
	v.add_child(t)
	return v


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(BUTTON_W, 13)
	_style_button(b)
	b.pressed.connect(action)
	return b


## "Label ...... [On]" row on the Settings page (or `parent`); returns the button.
func _toggle_row(text: String, action: Callable, parent: Control = null) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.add_child(UiKit.label(text, 0))
	var b := _button("", action)
	b.custom_minimum_size = Vector2(28, 13)
	b.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	row.add_child(b)
	(parent if parent != null else settings_page).add_child(row)
	return b


func _slider_row(name: String) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.add_child(UiKit.label(name, 22))
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = SLIDER_STEP
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size = Vector2(64, 9)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.add_theme_stylebox_override("slider", UiKit.tex_box("slider_track.png", 1, 0, 2))
	s.add_theme_stylebox_override("grabber_area", UiKit.tex_box("slider_fill.png", 1, 0, 2))
	s.add_theme_stylebox_override("grabber_area_highlight", UiKit.tex_box("slider_fill.png", 1, 0, 2))
	s.add_theme_icon_override("grabber", load(UI_DIR + "knob.png"))
	s.add_theme_icon_override("grabber_highlight", load(UI_DIR + "knob_hover.png"))
	s.add_theme_constant_override("center_grabber", 0)
	row.add_child(s)
	var value := UiKit.label("", 22)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	settings_page.add_child(row)
	return [s, value]


func _picker() -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.custom_minimum_size = Vector2(89, 13)
	o.fit_to_longest_item = false
	o.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_button(o)
	o.add_theme_icon_override("arrow", load(UI_DIR + "arrow_down.png"))
	o.add_theme_constant_override("arrow_margin", 3)
	var p := o.get_popup()
	p.add_theme_font_size_override("font_size", FONT_SIZE)
	p.add_theme_color_override("font_color", TEXT_COLOR)
	p.add_theme_color_override("font_hover_color", TITLE_COLOR)
	p.add_theme_color_override("font_disabled_color", DIM_TEXT)
	p.add_theme_stylebox_override("panel", UiKit.tex_box("bar.png", 2, 3, 2))
	p.add_theme_stylebox_override("hover", UiKit.tex_box("button_hover.png", 3, 2, 1))
	var tick: Texture2D = load(UI_DIR + "tick.png")
	var none := ImageTexture.create_from_image(Image.create(5, 5, false, Image.FORMAT_RGBA8))
	for k in ["radio_checked", "checked"]:
		p.add_theme_icon_override(k, tick)
	for k in ["radio_unchecked", "unchecked"]:
		p.add_theme_icon_override(k, none)
	p.add_theme_constant_override("v_separation", 2)
	p.add_theme_constant_override("h_separation", 3)
	p.add_theme_constant_override("item_start_padding", 2)
	p.add_theme_constant_override("item_end_padding", 2)
	return o




func _style_button(b: Button) -> void:
	b.add_theme_font_size_override("font_size", FONT_SIZE)
	for k in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color",
			"font_focus_color"]:
		b.add_theme_color_override(k, TEXT_COLOR)
	b.add_theme_color_override("font_disabled_color", DIM_TEXT)
	var normal := UiKit.tex_box("button.png", 3, 4, 2)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", UiKit.tex_box("button_hover.png", 3, 4, 2))
	b.add_theme_stylebox_override("pressed", UiKit.tex_box("button_pressed.png", 3, 4, 2))
	b.add_theme_stylebox_override("hover_pressed", UiKit.tex_box("button_pressed.png", 3, 4, 2))
	b.add_theme_stylebox_override("disabled", normal)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	UiAnim.wire(b)   # D3: a 2 px press-down on every button


## 9-slice box from a pixel-art texture (same look as the toolbar).
