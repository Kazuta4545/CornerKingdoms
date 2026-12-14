extends Control
## The portrait phone deck (build plan step 4, mockup A): the toolbar's job in big
## buttons under the 256 x 256 map. Top to bottom: the status line (2 lines), the
## building grid (Demolish + every building, paged only when the rows do not fit:
## the iPhone SE), the info lines (cost / size / what it gives, or why it is locked),
## free space, and the action row (Melee, Ranged, People, Quests, Cancel, Menu).
## Step 5 adds the other states: with a Barracks picked, or a dungeon on screen, the
## grid shows the toolbar's train row instead (the building's own unit buttons and the queue box; Town and
## Leave), and when nothing is picked the info lines carry the tutorial hint.
##
## It drives the toolbar's own functions (main.pick_building, toolbar.select_index,
## locks, hidden buttons, Demolish, the status text) and copies none of them; the
## toolbar is hidden while the deck shows (main.sync_toolbar). Sizes come from
## PhoneLayout.plan: every button is plan.button game px square (48 css px or more),
## everything sits on whole game pixels. Hidden and 0 px high unless the layout is on.
## tests/test_phone_deck.gd covers it.

const PhoneLayout := preload("res://scripts/phone_layout.gd")
const UiKit := preload("res://scripts/ui_kit.gd")

const BASE := PhoneLayout.BASE
const GAP := PhoneLayout.GAP
const PAD := PhoneLayout.MARGIN            ## side margin of the status and info lines
## The font is 12 px tall, so two lines need 24 px: the status box is 24 px under a
## 1 px frame, the info box 24. One budget, kept in phone_layout.gd with plan.grid_rows.
const STATUS_H := PhoneLayout.STATUS_H
const INFO_H := PhoneLayout.INFO_H
## The info lines wrap this many px inside the side margin, so a word never
## touches the deck's edge (step 7: the hint did).
const INFO_INSET := 2
## Console lines for the phone run (tests/phone_portrait.js): where every deck
## button is, what each tap reached, and every text the player can read. Off for
## players: only the web page's ?phone_debug=1 or a --phone-debug command-line
## argument turns it on (see wants_debug / _debug_wanted).
## The action row's fixed half. The row starts with one button per army flag
## (0 to Armies.MAX_ARMIES of them, each with its living count); these four
## follow. The old Melee / Ranged buttons are gone: soldiers are only ever
## ordered as an army, selected from its flag.
const ACTIONS := ["people", "quests", "cancel", "menu"]
const MAX_FLAGS := 8                       ## Armies.MAX_ARMIES: one deck button each
const FLAG_ICON := "flag_icon.png"
const UI_DIR := "res://assets/sprites/ui/"
const GOLD := Color8(230, 191, 62)         # palette gold2
const SHADOW := Color8(43, 36, 51)         # palette shadow
const GREY := Color(0.5, 0.5, 0.55)
const HINT_COLOR := Color("f6e49a")        ## the tutorial banner's text colour
const COST_RED := Color("d9714a")          ## palette red3: a cost part the stock can't pay

var main: Node
var toolbar: PanelContainer
var plan: Dictionary = {}
var active := false
var page := 0
var status_label: Label
var info_label: Label
var demolish_button: Button
var prev_button: Button
var next_button: Button
var train_mode := false                   ## the grid shows the toolbar's train row (Barracks, dungeon)
var queue_label: Label                    ## the Barracks queue, the rest of the train buttons' row

var _back: Control
var _type_buttons: Array[Button] = []     ## one per catalog type, same order as the toolbar's
var _actions: Dictionary = {}             ## name -> Button (the four fixed ones)
var _flag_buttons: Array[Button] = []     ## one per army flag, in flag order
var _acts := -1                           ## action buttons the row was laid out for
var _box_n: StyleBox
var _box_h: StyleBox
var _box_p: StyleBox
var _icon_scale := 2
var _font_h := 10
var _sig := ""                            ## what the grid was laid out for
var _last_sel := -2                       ## picked building / Demolish (-1) of the last refresh
var _peek := ""                           ## a locked building the player tapped: the info lines tell why
var _entry_buttons: Array[Button] = []    ## the toolbar's train entries, as deck buttons
var _entry_serial := -1                   ## toolbar.train_serial the entry buttons were made for
var _focus := 0                           ## the train entry the info lines talk about (the last one tapped)
var _hinting := false                     ## the info lines show the tutorial hint (gold, wrapped)
var _dbg_ui_sig := ""                     ## the panel/button dump the last console line was for
var _dbg_left := 0.0                      ## seconds until the next dump
var _dbg_acts := {}                       ## action text last printed (melee / ranged / ...)
var _told := {}                           ## what the console was last told (status / info / queue)
var _ever_active := false                 ## the phone layout has been on: keep the console dump going
var debug := false                        ## the console dump is on (phone run only)
var debug_lines := 0                      ## console lines written (tests: stays 0 for a player)


## Tests: -1 = decide from the page / command line, 1 = on, 0 = off.
static var forced := -1


## The rule, pure: the page's query string has ?phone_debug=1, or the command
## line has --phone-debug (a phone run: tests/phone_portrait.js).
static func wants_debug(search: String, args: PackedStringArray) -> bool:
	if args.has("--phone-debug"):
		return true
	return search.contains("phone_debug=1")


## The browser's query string is read once per deck (JavaScriptBridge is web only).
func _debug_wanted() -> bool:
	if forced >= 0:
		return forced == 1
	var search := ""
	if OS.has_feature("web"):
		search = str(JavaScriptBridge.eval("location.search"))
	return wants_debug(search, OS.get_cmdline_user_args())


## True while the deck is walking the tree for panel buttons (never for a player).
func walking_ui() -> bool:
	return debug and _ever_active


## The console dump keeps going while the game is paused (the pause menu's own
## buttons are what the phone run taps next: Resume, Save game, Settings).
class DebugDump extends Node:
	var deck: Node

	func _process(delta: float) -> void:
		deck._dbg_tick(delta)


func _dbg(s: String) -> void:
	if debug:
		debug_lines += 1
		print("phone_deck: " + s)


## A tap that reached a button (any button, the deck's own or a panel's).
func _dbg_press(b: Button) -> void:
	_dbg("press %s|%s" % [b.name, b.text])


## A word on screen changed (status / info / queue / an action button's count).
func _dbg_text(kind: String, text: String) -> void:
	if not debug or str(_told.get(kind, "")) == text:
		return
	_told[kind] = text
	_dbg("%s %s" % [kind, text.replace("
", " / ")])


## Where every button on screen now is, in canvas coordinates (the phone run taps
## plan.button - 2 px inside each corner of each one).
func _dbg_layout(L: Dictionary) -> void:
	if not debug:
		return
	_dbg("layout rows=%d cols=%d page=%d per_page=%d pages=%d grid=%d,%d" % [
		int(L.rows), int(L.cols), page, int(L.per_page), int(L.pages), int(L.grid_x), int(L.grid_y)])
	for n in ([demolish_button] as Array) + _type_buttons + _entry_buttons + ([prev_button, next_button] as Array):
		var bb: Button = n
		if bb != null and bb.is_visible_in_tree():
			var r: Rect2 = bb.get_global_rect()
			_dbg("btn %s %d %d %d %d%s" % [bb.name, int(r.position.x), int(r.position.y), int(r.size.x), int(r.size.y),
				" disabled" if bb.disabled else ""])
	for ab in _flag_buttons + ACTIONS.map(func(a): return _actions[a]):
		if not ab.is_visible_in_tree():
			continue
		var ar: Rect2 = ab.get_global_rect()
		_dbg("btn %s %d %d %d %d" % [ab.name, int(ar.position.x), int(ar.position.y), int(ar.size.x), int(ar.size.y)])
	if queue_label.is_visible_in_tree():
		var qr: Rect2 = queue_label.get_global_rect()
		_dbg("box Queue %d %d %d %d" % [int(qr.position.x), int(qr.position.y), int(qr.size.x), int(qr.size.y)])


## Panels and their buttons (the pause menu, the People panel, the Quests panel):
## printed when the set on screen changes, so the phone run can tap them.
## Returns true when it walked the tree (false: nothing to do for a player).
func _dbg_ui() -> bool:
	if not debug:
		return false
	var rows := PackedStringArray()
	for n in get_tree().root.find_children("*", "Control", true, false):
		if n == self or is_ancestor_of(n) or not n.is_visible_in_tree():
			continue
		if n is Button:
			var b: Button = n
			if not b.has_meta("dbg_press"):
				b.set_meta("dbg_press", true)
				b.pressed.connect(_dbg_press.bind(b))
			var r := b.get_global_rect()
			rows.append("uib %s|%s|%s|%d,%d,%d,%d" % [b.name, b.text, _near_label(b),
				int(r.position.x), int(r.position.y), int(r.size.x), int(r.size.y)])
		elif n is PanelContainer:
			var p: PanelContainer = n
			var pr := p.get_global_rect()
			rows.append("uip %s|%d,%d,%d,%d" % [p.name, int(pr.position.x), int(pr.position.y), int(pr.size.x), int(pr.size.y)])
	var sig := "
".join(rows)
	if sig == _dbg_ui_sig:
		return true
	_dbg_ui_sig = sig
	for r in rows:
		_dbg(r)
	return true


## The word beside a button whose own text is empty (the Settings rows: "Phone layout").
func _near_label(b: Button) -> String:
	var par := b.get_parent()
	if par == null:
		return ""
	for c in par.get_children():
		if c is Label and str(c.text) != "":
			return str(c.text)
	return ""


## Where everything goes, in canvas coordinates, for `plan` and `slots` grid slots
## (Demolish + shown buildings). Pure: no scene. Keys: cols, rows, paged, per_page,
## pages, grid_x, grid_y, status, info (Rect2i), action_rects (Array[Rect2i]).
## `actions` = how many buttons the action row holds (the flags showing + the
## four fixed ones); phone_layout.plan budgets for six, so a fuller row takes a
## grid row back rather than pushing the info lines out of the deck.
static func compute(p: Dictionary, slots: int, actions := 6) -> Dictionary:
	var b: int = p.button
	var cols: int = maxi(1, int(p.columns))
	var height: int = p.height
	var grid_w := cols * b + (cols - 1) * GAP
	var x0 := (BASE - grid_w) / 2
	# the actions: one row when they fit the columns, else as many rows as needed
	var act_rows := ceili(float(actions) / cols)
	var per_row := ceili(float(actions) / act_rows)
	var act_h := act_rows * b + (act_rows - 1) * GAP
	var act_y := height - 1 - act_h               # 1 px of frame under the row
	# grid rows: what the plan says fits between the status line and the info
	# lines, less any extra action rows one full flag row needs
	var rows_max := maxi(1, int(p.grid_rows) - maxi(0, act_rows - ceili(6.0 / cols)))
	var needed := maxi(1, ceili(float(slots) / cols))
	var paged := needed > rows_max
	var rows := rows_max if paged else needed
	var per_page := maxi(1, rows * cols - (2 if paged else 0))   # paged: the last two slots are < >
	var pages := ceili(float(slots) / per_page) if paged else 1
	var grid_y := BASE + STATUS_H + GAP
	var out: Array[Rect2i] = []
	for i in actions:
		var row := i / per_row
		var n_row := mini(per_row, actions - row * per_row)
		var k := i % per_row
		var x := x0 + (roundi(float(k) * (grid_w - b) / (n_row - 1)) if n_row > 1 else 0)
		out.append(Rect2i(x, act_y + row * (b + GAP), b, b))
	return {
		"cols": cols, "rows": rows, "paged": paged, "per_page": per_page, "pages": pages,
		"grid_x": x0, "grid_y": grid_y,
		"status": Rect2i(PAD, BASE + 1, BASE - 2 * PAD, STATUS_H - 1),
		"info": Rect2i(PAD + INFO_INSET, grid_y + rows * (b + GAP), BASE - 2 * PAD - 2 * INFO_INSET, INFO_H),
		"action_rects": out,
	}


func build(p_main: Node) -> void:
	main = p_main
	toolbar = main.toolbar
	name = "PhoneDeck"
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_process(false)
	_back = Control.new()
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.draw.connect(_draw_back)
	add_child(_back)
	_box_n = UiKit.tex_box("button.png", 3, 2, 2)
	_box_h = UiKit.tex_box("button_hover.png", 3, 2, 2)
	_box_p = UiKit.tex_box("button_pressed.png", 3, 2, 2)

	status_label = UiKit.label()
	status_label.name = "Status"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.clip_text = true
	status_label.max_lines_visible = 2
	add_child(status_label)
	info_label = UiKit.label()
	info_label.name = "Info"
	info_label.clip_text = true
	info_label.max_lines_visible = 2
	add_child(info_label)
	_font_h = int(status_label.get_theme_font("font").get_height(UiKit.FONT_SIZE))
	queue_label = UiKit.label()
	queue_label.name = "Queue"
	queue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	queue_label.clip_text = true
	queue_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	queue_label.add_theme_stylebox_override("normal", UiKit.tex_box("bar.png", 2, 3, 2))
	queue_label.visible = false
	add_child(queue_label)
	debug = _debug_wanted()   # before any button: _make_button hooks the press log
	if debug:
		var dump := DebugDump.new()
		dump.name = "DebugDump"
		dump.process_mode = Node.PROCESS_MODE_ALWAYS
		dump.deck = self
		add_child(dump)

	demolish_button = _make_button(toolbar.demolish_button.icon, "", "Demolish")
	demolish_button.pressed.connect(_on_demolish)
	for i in main.catalog.types.size():
		var t: Dictionary = main.catalog.types[i]
		var b := _make_button(toolbar.icon_of(i), "", "Type_" + str(t.id))
		b.pressed.connect(_on_type.bind(i))
		_type_buttons.append(b)
	prev_button = _make_button(null, "<", "Prev")
	prev_button.pressed.connect(func(): _turn_page(-1))
	next_button = _make_button(null, ">", "Next")
	next_button.pressed.connect(func(): _turn_page(1))
	var icons := {
		"people": _ui_icon("people.png"), "quests": _ui_icon("quest.png"),
		"cancel": _cross_icon(), "menu": _ui_icon("menu_icon.png"),
	}
	var texts := {"people": "People", "quests": "Quests", "cancel": "Cancel", "menu": "Menu"}
	# The flags come first in the row, one button each, and only exist while the
	# army does (see _refresh_actions).
	for i in MAX_FLAGS:
		var fb := _make_button(_ui_icon(FLAG_ICON), "0", "Act_flag%d" % i)
		fb.pressed.connect(_on_flag.bind(i))
		fb.visible = false
		_flag_buttons.append(fb)
	for a in ACTIONS:
		var b := _make_button(icons[a], str(texts[a]), "Act_" + a)
		b.pressed.connect(_on_action.bind(a))
		_actions[a] = b
	_actions["menu"].set_meta("sfx_click", false)   # plays menu_open instead, like the toolbar's menu button


func _ui_icon(file: String) -> Texture2D:
	return load(UI_DIR + file) if ResourceLoader.exists(UI_DIR + file) else null


## 8 x 8 palette-white cross (no art file for Cancel).
func _cross_icon() -> Texture2D:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	for i in range(1, 7):
		img.set_pixel(i, i, UiKit.TEXT_COLOR)
		img.set_pixel(7 - i, i, UiKit.TEXT_COLOR)
	return ImageTexture.create_from_image(img)


## A square button: sprite (Icon), an optional one-line text under it (Text).
func _make_button(icon: Texture2D, text: String, node_name: String) -> Button:
	var b := Button.new()
	b.name = node_name
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _box_n)
	b.add_theme_stylebox_override("hover", _box_h)
	b.add_theme_stylebox_override("pressed", _box_p)
	b.add_theme_stylebox_override("hover_pressed", _box_p)
	b.add_theme_stylebox_override("disabled", _box_n)
	if icon != null:
		var r := TextureRect.new()
		r.name = "Icon"
		r.texture = icon
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_SCALE
		b.add_child(r)
	if text != "":
		var l := UiKit.label(text)
		l.name = "Text"
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		b.add_child(l)
	b.set_meta("sel", false)
	if debug:
		b.pressed.connect(_dbg_press.bind(b))
	add_child(b)
	return b


## Size the button and place its sprite and text on whole pixels. `scale`: sprite zoom.
func _fit_button(b: Button, size_px: int, icon_scale: int) -> void:
	b.custom_minimum_size = Vector2(size_px, size_px)
	b.size = Vector2(size_px, size_px)
	var icon: TextureRect = b.get_node_or_null("Icon")
	var text: Label = b.get_node_or_null("Text")
	var ih := 0
	if icon != null:
		var sz := Vector2i(icon.texture.get_size()) * icon_scale
		icon.size = Vector2(sz)
		ih = sz.y
	var block := ih + (1 + _font_h if text != null and icon != null else (_font_h if text != null else 0))
	var y := maxi(1, (size_px - block) / 2)
	if icon != null:
		icon.position = Vector2((size_px - int(icon.size.x)) / 2, y)
		y += ih + 1
	if text != null:
		text.size = Vector2(size_px, _font_h)
		text.position = Vector2(0, y if icon != null else (size_px - _font_h) / 2)
	var lock: TextureRect = b.get_node_or_null("Lock")
	if lock != null:
		lock.position = Vector2(size_px - 8, size_px - 9)


## The layout changed (phone_canvas.gd via main.apply_phone_layout): `p` is a
## PhoneLayout.plan. Off: hidden, the toolbar is back, the status line measures itself.
func apply_plan(p: Dictionary) -> void:
	plan = p
	active = bool(p.get("on", false))
	visible = active
	set_process(active)
	toolbar.status_width_override = float(BASE - 2 * PAD) if active else 0.0
	_refresh_hint_banner()
	if not active:
		train_mode = false
		if _ever_active:
			_dbg("mode off canvas=256x256")
		return
	_ever_active = true
	_dbg("mode on canvas=256x%d deck=%d button=%d" % [int(p.height), int(p.deck), int(p.button)])
	position = Vector2(0, BASE)
	size = Vector2(BASE, int(p.deck))
	_back.size = size
	_back.queue_redraw()
	var b: int = p.button
	_icon_scale = 2 if b >= 36 else 1
	_fit_button(demolish_button, b, _icon_scale)
	for tb in _type_buttons:
		_fit_button(tb, b, _icon_scale)
	_fit_button(prev_button, b, 1)
	_fit_button(next_button, b, 1)
	var L := compute(p, 1 + toolbar.shown_indices().size(), _action_count())
	_place_actions(L)
	_place(status_label, L.status)
	_place(info_label, L.info)
	_sig = ""
	_last_sel = -2
	_entry_serial = -1   # (the train buttons are made again at the new size)
	refresh()


## One deck button per entry of the toolbar's train row (see toolbar.show_train).
func _sync_entries() -> void:
	for b in _entry_buttons:
		remove_child(b)
		b.queue_free()
	_entry_buttons.clear()
	var entries: Array = toolbar.train_entries()
	for k in entries.size():
		var e: Dictionary = entries[k]
		var b := _make_button(e.get("icon"), str(e.get("label", "")), "Train_%d" % k)
		_fit_button(b, int(plan.button), 1)    # a 1x sprite: the word fits under it
		b.pressed.connect(_on_entry.bind(k))
		_entry_buttons.append(b)
	_entry_serial = toolbar.train_serial
	_focus = 0


## The hint banner floats over the map only when the deck is not there to say it.
func _refresh_hint_banner() -> void:
	var village: Node = main.village if main != null else null
	if village != null and village.tutorial != null:
		village.tutorial.refresh_banner()


## The flags whose buttons show in the action row: the same list the corner
## flags use (the town's flags, or the ones with soldiers down the dungeon on screen).
func flags_shown() -> Array:
	if main == null or main.hud == null or main.hud.armies == null:
		return []
	return main.hud.shown_flags()


## Buttons in the action row: one per flag, then People / Quests / Cancel / Menu.
func _action_count() -> int:
	return flags_shown().size() + ACTIONS.size()


## Places the action row for `L` (which was computed for this many buttons). Only
## done when that count changes: the row moves a row down, and the info lines with it.
func _place_actions(L: Dictionary) -> void:
	var b: int = int(plan.button)
	var flags: int = mini(flags_shown().size(), _flag_buttons.size())
	for i in mini(flags, L.action_rects.size()):
		var fb: Button = _flag_buttons[i]
		_fit_button(fb, b, 2)
		fb.position = _local(L.action_rects[i].position)
	for k in ACTIONS.size():
		var at := flags + k
		if at >= L.action_rects.size():
			break      # (a full row of four flags already fills the deck's budget)
		var ab: Button = _actions[ACTIONS[k]]
		_fit_button(ab, b, 2)
		ab.position = _local(L.action_rects[at].position)


func _local(canvas_pos: Vector2i) -> Vector2:
	return Vector2(canvas_pos.x, canvas_pos.y - BASE)


func _place(c: Control, r: Rect2i) -> void:
	c.position = _local(r.position)
	c.size = Vector2(r.size)


func _draw_back() -> void:
	var w := int(_back.size.x)
	var h := int(_back.size.y)
	_back.draw_rect(Rect2(0, 0, w, h), SHADOW)
	_back.draw_rect(Rect2(0, 0, w, 1), GOLD)
	_back.draw_rect(Rect2(0, h - 1, w, 1), GOLD)
	_back.draw_rect(Rect2(0, 0, 1, h), GOLD)
	_back.draw_rect(Rect2(w - 1, 0, 1, h), GOLD)


func _process(_delta: float) -> void:
	refresh()


## Called by the DebugDump child every frame, paused or not.
func _dbg_tick(delta: float) -> void:
	if not debug or not _ever_active:
		return
	_dbg_left -= delta
	if _dbg_left <= 0.0:
		_dbg_left = 0.4
		_dbg_ui()


## Keeps the deck in step with the game: the toolbar's status text, which buttons
## show, which one is picked or locked, the info lines, the army counts. Only changes
## are written.
func refresh() -> void:
	if not active or main == null or main.hud == null:   # (hud: not built yet when a phone starts upright)
		return
	var st: String = toolbar.status_text()
	if status_label.text != st:
		status_label.text = st
		_dbg_text("status", st)
	var shown: Array[int] = toolbar.shown_indices()
	var slots := 1 + shown.size()
	var sel: int = toolbar.selected_index()
	var cur := -1 if toolbar.is_demolish() else (sel if sel >= 0 else -2)
	if sel >= 0 or toolbar.is_demolish():
		_peek = ""
	var acts := _action_count()
	if acts != _acts:   # a flag was made or disbanded: the row moves, and the info lines with it
		_acts = acts
		_sig = ""
		_place_actions(compute(plan, slots, acts))
	var L := compute(plan, slots, acts)
	var training: bool = toolbar.train_open()
	if training != train_mode or (training and toolbar.train_serial != _entry_serial):
		train_mode = training
		_sig = ""
		if training:
			_sync_entries()
	if cur != _last_sel:
		_last_sel = cur
		if L.paged and cur != -2:    # follow a pick made by key or by the toolbar to its page
			var slot := 0 if cur == -1 else shown.find(cur) + 1
			if slot >= 0:
				page = slot / int(L.per_page)
	page = clampi(page, 0, int(L.pages) - 1)
	var sig := "%s|%d|%s" % [",".join(shown.map(func(i): return str(i))), page, "train" if train_mode else ""]
	if sig != _sig:
		_sig = sig
		_layout_grid(L, shown)
	# looks of every shown grid button
	_set_selected(demolish_button, toolbar.is_demolish())
	for i in _type_buttons.size():
		var b := _type_buttons[i]
		_set_selected(b, i == sel)   # (hidden ones too: a stale pressed look must not linger)
		if b.visible:
			_set_locked(b, toolbar.is_locked(i))
	prev_button.disabled = page <= 0
	next_button.disabled = page >= int(L.pages) - 1
	var no_keep: bool = not main.territory.has_keep()   # before the Keep Demolish does nothing
	demolish_button.modulate = GREY if no_keep else Color.WHITE
	_refresh_info(sel)
	if train_mode and queue_label.visible:
		var qt: String = toolbar.queue_text()
		if queue_label.text != qt:
			queue_label.text = qt
			_dbg_text("queue", qt)
	_refresh_actions()


func _layout_grid(L: Dictionary, shown: Array[int]) -> void:
	demolish_button.visible = false
	for b in _type_buttons:
		b.visible = false
	var per_page: int = L.per_page
	var cols: int = L.cols
	var step: int = int(plan.button) + GAP
	var slots := 1 + shown.size()
	for b in _entry_buttons:
		b.visible = false
	queue_label.visible = false
	if train_mode:   # the toolbar's train row: its buttons, then the queue box in the rest of the row
		prev_button.visible = false
		next_button.visible = false
		for k in _entry_buttons.size():
			_entry_buttons[k].position = _local(Vector2i(L.grid_x + (k % cols) * step, L.grid_y + (k / cols) * step))
			_entry_buttons[k].visible = true
		var n := _entry_buttons.size()
		var in_dungeon: bool = main.dungeons != null and main.dungeons.viewing != ""
		if not in_dungeon and n % cols != 0:    # (a dungeon has no queue: Town and Leave only)
			var span := cols - n % cols
			_place(queue_label, Rect2i(L.grid_x + (n % cols) * step, L.grid_y + (n / cols) * step, span * int(plan.button) + (span - 1) * GAP, int(plan.button)))
			queue_label.visible = true
		_place(info_label, L.info)
		_dbg_layout(L)
		return
	for k in range(per_page):
		var slot: int = page * per_page + k
		if slot >= slots:
			break
		var b: Button = demolish_button if slot == 0 else _type_buttons[shown[slot - 1]]
		b.position = _local(Vector2i(L.grid_x + (k % cols) * step, L.grid_y + (k / cols) * step))
		b.visible = true
	prev_button.visible = L.paged
	next_button.visible = L.paged
	if L.paged:
		var total: int = int(L.rows) * cols
		prev_button.position = _local(Vector2i(L.grid_x + ((total - 2) % cols) * step, L.grid_y + ((total - 2) / cols) * step))
		next_button.position = _local(Vector2i(L.grid_x + ((total - 1) % cols) * step, L.grid_y + ((total - 1) / cols) * step))
	_place(info_label, L.info)
	_dbg_layout(L)


func _set_selected(b: Button, on: bool) -> void:
	if bool(b.get_meta("sel")) == on:
		return
	b.set_meta("sel", on)
	b.add_theme_stylebox_override("normal", _box_p if on else _box_n)
	b.add_theme_stylebox_override("hover", _box_p if on else _box_h)


func _set_locked(b: Button, locked: bool) -> void:
	var want := GREY if locked else Color.WHITE
	if b.modulate != want:
		b.modulate = want
	var mark: TextureRect = b.get_node_or_null("Lock")
	if locked and mark == null and ResourceLoader.exists(UI_DIR + "lock.png"):
		mark = TextureRect.new()
		mark.name = "Lock"
		mark.texture = load(UI_DIR + "lock.png")
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.position = Vector2(int(b.size.x) - 8, int(b.size.y) - 9)
		b.add_child(mark)
	if mark != null and mark.visible != locked:
		mark.visible = locked


## Info lines: a building site the player just tapped (stage C2: what it
## builds, why it waits, what has arrived), else the picked building (name,
## size, cost / what it gives), or the locked one the player tapped (and why),
## or Demolish. Two lines.
func _refresh_info(sel: int) -> void:
	var text := ""
	var cost_line := ""
	var cost_start := -1
	var cost_parts: Array = []
	var site_text := _peek_site_text()   # a tapped site wins (stage C2)
	if train_mode:
		text = _train_info()
	elif site_text != "":
		text = site_text
	elif toolbar.is_demolish():
		text = "Demolish  Tap buildings to remove them\nRefund: half the cost"
	else:
		var i := sel
		if i < 0 and _peek != "":
			i = toolbar.type_ids().find(_peek)
		if i >= 0:
			var type: Dictionary = main.catalog.types[i]
			var lines: PackedStringArray = main.economy.type_details(type)
			var first: String = lines[0] + ("  " + lines[1] if lines.size() > 1 else "")
			var second := ""
			if toolbar.is_locked(i):
				second = "Locked: " + toolbar.lock_reason(str(type.id))
			else:
				# what it gives, as many of the detail lines as fit the box (in order)
				for part in lines.slice(2):
					var more: String = second + ("  " if second != "" else "") + part
					if second != "" and not _info_fits(more):
						break
					second = more
			text = first + "\n" + second
			var at := first.find("Cost: ")
			if at >= 0:
				cost_line = first
				cost_start = at + "Cost: ".length()
				cost_parts = main.economy.type_cost_parts(type)
	# nothing to tell about: the tutorial hint (it floats over the map on a desktop)
	var hint := _hint_text() if text == "" else ""
	if hint != "":
		text = hint
	if (hint != "") != _hinting:
		_hinting = hint != ""
		info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if _hinting else TextServer.AUTOWRAP_OFF
		info_label.add_theme_color_override("font_color", HINT_COLOR if _hinting else UiKit.TEXT_COLOR)
	if info_label.text != text:
		info_label.text = text
		_dbg_text("info", text)
	_sync_cost_marks(info_label, cost_line, cost_start, cost_parts)


## Red child Labels over the unaffordable cost parts of the info line; colour
## only, the info Label's text and size stay exactly as before. Skips the rebuild
## while the line and the stock's answers are unchanged (called every frame).
func _sync_cost_marks(label: Label, line: String, line_start: int, parts: Array) -> void:
	var sig := "%s|%d" % [line, line_start]
	for p in parts:
		sig += "|%s:%s" % [str(p.id), "1" if bool(p.ok) else "0"]
	if str(label.get_meta("cost_sig", "")) == sig:
		return
	label.set_meta("cost_sig", sig)
	for c in label.get_children():
		if c is Label and c.has_meta("cost_bad"):
			label.remove_child(c)
			c.queue_free()
	if line_start < 0 or parts.is_empty():
		return
	var font: Font = label.get_theme_font("font")
	var fs: int = label.get_theme_font_size("font_size")
	var off := line_start
	for p in parts:
		var part_text := str(p.text)
		if not bool(p.ok):
			var mark := UiKit.label(part_text)
			mark.name = "CostBad_" + str(p.id)
			mark.set_meta("cost_bad", str(p.id))
			mark.add_theme_color_override("font_color", COST_RED)
			mark.add_theme_font_override("font", font)
			mark.add_theme_font_size_override("font_size", fs)
			label.add_child(mark)
			mark.size = mark.get_minimum_size()
			mark.position = Vector2(font.get_string_size(line.substr(0, off),
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, 0.0)
		off += part_text.length() + 1


func _hint_text() -> String:
	var village: Node = main.village
	if village == null or village.tutorial == null:
		return ""
	return village.tutorial.text()


## A building site the player just tapped, one line each (stage C2: what it
## builds, why it waits, what has arrived), packed into the box's two lines.
## "" = no site tapped.
func _peek_site_text() -> String:
	if main == null or main.town == null or main.town.construction == null or int(main.peek_site) == 0:
		return ""
	var lines: Array = main.town.construction.status_lines(int(main.peek_site))
	if lines.is_empty():
		return ""
	var second := ""
	for i in range(1, lines.size()):
		var more: String = second + ("  " if second != "" else "") + str(lines[i])
		if second != "" and not _info_fits(more):
			break
		second = more
	return str(lines[0]) + ("\n" + second if second != "" else "")


## The train entry the info lines talk about: its lines packed into two (name and cost,
## then the rest as far as it fits). "[T] " key letters mean nothing on a phone.
func _train_info() -> String:
	var entries: Array = toolbar.train_entries()
	if entries.is_empty():
		return ""
	var e: Dictionary = entries[clampi(_focus, 0, entries.size() - 1)]
	var rx := RegEx.create_from_string("^\\[\\w\\]\\s*")
	var parts := PackedStringArray()
	for line in e.lines:
		parts.append(rx.sub(str(line), "") if parts.is_empty() else str(line))
	var first := ""
	var i := 0
	while i < parts.size():
		var more: String = first + ("  " if first != "" else "") + parts[i]
		if first != "" and not _info_fits(more):
			break
		first = more
		i += 1
	var second := ""
	while i < parts.size():
		var more2: String = second + ("  " if second != "" else "") + parts[i]
		if second != "" and not _info_fits(more2):
			break
		second = more2
		i += 1
	return first + "\n" + second


func _info_fits(text: String) -> bool:
	var font := info_label.get_theme_font("font")
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.FONT_SIZE).x <= info_label.size.x


func _refresh_actions() -> void:
	var flags := flags_shown()
	for i in _flag_buttons.size():
		var fb: Button = _flag_buttons[i]
		if i >= flags.size():
			fb.visible = false
			fb.set_meta("id", 0)
			continue
		var f: Dictionary = flags[i]
		fb.visible = true
		fb.set_meta("id", int(f.id))
		_set_text_on(fb, str(main.hud.flag_count(f)))
		var icon: TextureRect = fb.get_node_or_null("Icon")
		if icon != null:
			icon.modulate = Color(str(f.colour))
		var sel: bool = int(main.armies.selected_id) == int(f.id)
		fb.modulate = Color.WHITE if sel else Color(0.82, 0.82, 0.82)
		_set_selected(fb, sel)
	var village: Node = main.village
	var people: Button = _actions.people
	var quests: Button = _actions.quests
	for b in [people, quests]:
		b.disabled = village == null
		b.modulate = GREY if village == null else Color.WHITE
	if village != null:
		if main.hud.people_button != null:
			_set_text("people", main.hud.people_button.text.trim_prefix("! "))
			var tint: Color = main.hud.people_button.modulate
			if people.modulate != tint:
				people.modulate = tint
		var q: Node = village.quests
		_set_text("quests", "Quests" if q.chain.is_empty() else "%d/%d" % [mini(q.index, q.chain.size()), q.chain.size()])


func _set_text(action: String, text: String) -> void:
	_set_text_on(_actions[action], text)


## Writes `text` on a deck button, only when it changed.
func _set_text_on(b: Button, text: String) -> void:
	var l: Label = b.get_node("Text")
	if l.text != text:
		l.text = text
		_dbg_text("act " + b.name.trim_prefix("Act_"), text)


# --- Taps ---------------------------------------------------------------------

func _on_type(i: int) -> void:
	_peek = str(main.catalog.types[i].id) if toolbar.is_locked(i) else ""
	main.pick_building(i)


func _on_demolish() -> void:
	_peek = ""
	main.pick_demolish()


## A train button (Melee / Ranged, Town / Leave): the toolbar's own action for it.
func _on_entry(k: int) -> void:
	var entries: Array = toolbar.train_entries()
	if k >= entries.size():
		return
	_focus = k
	entries[k].on_press.call()


func _turn_page(step: int) -> void:
	page += step
	_sig = ""   # (laid out again on the next refresh)
	refresh()


## A flag button: the first tap selects the army, a second tap moves the view to
## its flag (main.press_flag does both, the same as a corner or world flag).
func _on_flag(i: int) -> void:
	if i >= _flag_buttons.size():
		return
	var id: int = int(_flag_buttons[i].get_meta("id"))
	if id != 0:
		main.press_flag(id)


func _on_action(a: String) -> void:
	match a:
		"people":
			if main.village != null:
				main.village.toggle_people()
		"quests":
			if main.village != null:
				main.village.toggle_quests()
		"cancel":
			_peek = ""
			main.drop_one(main.dungeons != null and main.dungeons.viewing != "", false)
		"menu":
			main.open_menu()


# --- Lookups (tests) ---------------------------------------------------------------

func building_button(id: String) -> Button:
	var i: int = toolbar.type_ids().find(id)
	return _type_buttons[i] if i >= 0 else null


## The train buttons showing now (Barracks / dungeon state), in order.
func train_buttons() -> Array[Button]:
	var out: Array[Button] = []
	if train_mode:
		for b in _entry_buttons:
			if b.visible:
				out.append(b)
	return out


## "flag0".."flag3" (the flags showing) or one of ACTIONS.
func action_button(a: String) -> Button:
	if a.begins_with("flag"):
		var i := int(a.trim_prefix("flag"))
		return _flag_buttons[i] if i >= 0 and i < _flag_buttons.size() else null
	return _actions.get(a)


## Id of the building whose button looks pressed ("" none).
func selected_building() -> String:
	for i in _type_buttons.size():
		if bool(_type_buttons[i].get_meta("sel")):
			return str(main.catalog.types[i].id)
	return ""


func demolish_selected() -> bool:
	return bool(demolish_button.get_meta("sel"))
