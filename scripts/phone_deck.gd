extends Control
## The portrait phone deck (build plan step 4, mockup A): the toolbar's job in big
## buttons under the 256 x 256 map. Top to bottom: the status line (2 lines), the
## building grid (Demolish + every building, paged only when the rows do not fit:
## the iPhone SE), the info lines (cost / size / what it gives, or why it is locked),
## free space, and the action row (Melee, Ranged, People, Quests, Cancel, Menu).
## Step 5 adds the other states: with a Barracks picked, or a dungeon on screen, the
## grid shows the toolbar's train row instead (Melee / Ranged and the queue box; Town and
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
const ACTIONS := ["melee", "ranged", "people", "quests", "cancel", "menu"]
const UI_DIR := "res://assets/sprites/ui/"
const GOLD := Color8(230, 191, 62)         # palette gold2
const SHADOW := Color8(43, 36, 51)         # palette shadow
const GREY := Color(0.5, 0.5, 0.55)
const HINT_COLOR := Color("f6e49a")        ## the tutorial banner's text colour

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
var _actions: Dictionary = {}             ## name -> Button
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


## Where everything goes, in canvas coordinates, for `plan` and `slots` grid slots
## (Demolish + shown buildings). Pure: no scene. Keys: cols, rows, paged, per_page,
## pages, grid_x, grid_y, status, info (Rect2i), action_rects (Array[Rect2i]).
static func compute(p: Dictionary, slots: int) -> Dictionary:
	var b: int = p.button
	var cols: int = maxi(1, int(p.columns))
	var height: int = p.height
	var grid_w := cols * b + (cols - 1) * GAP
	var x0 := (BASE - grid_w) / 2
	# the six actions: one row when they fit the columns, else as many rows as needed
	var act_rows := ceili(float(ACTIONS.size()) / cols)
	var per_row := ceili(float(ACTIONS.size()) / act_rows)
	var act_h := act_rows * b + (act_rows - 1) * GAP
	var act_y := height - 1 - act_h               # 1 px of frame under the row
	# grid rows: what the plan says fits between the status line and the info lines
	var rows_max := maxi(1, int(p.grid_rows))
	var needed := maxi(1, ceili(float(slots) / cols))
	var paged := needed > rows_max
	var rows := rows_max if paged else needed
	var per_page := maxi(1, rows * cols - (2 if paged else 0))   # paged: the last two slots are < >
	var pages := ceili(float(slots) / per_page) if paged else 1
	var grid_y := BASE + STATUS_H + GAP
	var actions: Array[Rect2i] = []
	for i in ACTIONS.size():
		var row := i / per_row
		var n_row := mini(per_row, ACTIONS.size() - row * per_row)
		var k := i % per_row
		var x := x0 + (roundi(float(k) * (grid_w - b) / (n_row - 1)) if n_row > 1 else 0)
		actions.append(Rect2i(x, act_y + row * (b + GAP), b, b))
	return {
		"cols": cols, "rows": rows, "paged": paged, "per_page": per_page, "pages": pages,
		"grid_x": x0, "grid_y": grid_y,
		"status": Rect2i(PAD, BASE + 1, BASE - 2 * PAD, STATUS_H - 1),
		"info": Rect2i(PAD, grid_y + rows * (b + GAP), BASE - 2 * PAD, INFO_H),
		"action_rects": actions,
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
		"melee": _ui_icon("army_melee.png"), "ranged": _ui_icon("army_ranged.png"),
		"people": _ui_icon("people.png"), "quests": _ui_icon("quest.png"),
		"cancel": _cross_icon(), "menu": _ui_icon("menu_icon.png"),
	}
	var texts := {"melee": "0", "ranged": "0", "people": "People", "quests": "Quests", "cancel": "Cancel", "menu": "Menu"}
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
		return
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
	var L := compute(p, 1 + toolbar.shown_indices().size())
	for i in ACTIONS.size():
		var ab: Button = _actions[ACTIONS[i]]
		_fit_button(ab, b, 2)
		ab.position = _local(L.action_rects[i].position)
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


## Keeps the deck in step with the game: the toolbar's status text, which buttons
## show, which one is picked or locked, the info lines, the army counts. Only changes
## are written.
func refresh() -> void:
	if not active or main == null or main.hud == null:   # (hud: not built yet when a phone starts upright)
		return
	var st: String = toolbar.status_text()
	if status_label.text != st:
		status_label.text = st
	var shown: Array[int] = toolbar.shown_indices()
	var slots := 1 + shown.size()
	var sel: int = toolbar.selected_index()
	var cur := -1 if toolbar.is_demolish() else (sel if sel >= 0 else -2)
	if sel >= 0 or toolbar.is_demolish():
		_peek = ""
	var L := compute(plan, slots)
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


## Info lines: the picked building (name, size, cost / what it gives), or the locked one
## the player tapped (and why), or Demolish. Two lines.
func _refresh_info(sel: int) -> void:
	var text := ""
	if train_mode:
		text = _train_info()
	elif toolbar.is_demolish():
		text = "Demolish  Tap buildings to remove them\nRefund: half the cost"
	else:
		var i := sel
		if i < 0 and _peek != "":
			i = toolbar.type_ids().find(_peek)
		if i >= 0:
			var lines: PackedStringArray = main.economy.type_details(main.catalog.types[i])
			var first: String = lines[0] + ("  " + lines[1] if lines.size() > 1 else "")
			var second := ""
			if toolbar.is_locked(i):
				second = "Locked: " + toolbar.lock_reason(str(main.catalog.types[i].id))
			else:
				# what it gives, as many of the detail lines as fit the box (in order)
				for part in lines.slice(2):
					var more: String = second + ("  " if second != "" else "") + part
					if second != "" and not _info_fits(more):
						break
					second = more
			text = first + "\n" + second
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


func _hint_text() -> String:
	var village: Node = main.village
	if village == null or village.tutorial == null:
		return ""
	return village.tutorial.text()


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
	var hud: Node = main.hud
	_set_text("melee", hud.melee_button.text)
	_set_text("ranged", hud.ranged_button.text)
	var village: Node = main.village
	var people: Button = _actions.people
	var quests: Button = _actions.quests
	for b in [people, quests]:
		b.disabled = village == null
		b.modulate = GREY if village == null else Color.WHITE
	if village != null:
		if hud.people_button != null:
			_set_text("people", hud.people_button.text.trim_prefix("! "))
			var tint: Color = hud.people_button.modulate
			if people.modulate != tint:
				people.modulate = tint
		var q: Node = village.quests
		_set_text("quests", "Quests" if q.chain.is_empty() else "%d/%d" % [mini(q.index, q.chain.size()), q.chain.size()])


func _set_text(action: String, text: String) -> void:
	var l: Label = _actions[action].get_node("Text")
	if l.text != text:
		l.text = text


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


func _on_action(a: String) -> void:
	match a:
		"melee":
			main.select_army("melee")
		"ranged":
			main.select_army("ranged")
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


func action_button(a: String) -> Button:
	return _actions.get(a)


## Id of the building whose button looks pressed ("" none).
func selected_building() -> String:
	for i in _type_buttons.size():
		if bool(_type_buttons[i].get_meta("sel")):
			return str(main.catalog.types[i].id)
	return ""


func demolish_selected() -> bool:
	return bool(demolish_button.get_meta("sel"))
