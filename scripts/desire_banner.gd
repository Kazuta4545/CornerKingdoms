extends Node2D
## Desire banner (village mode, one per city): a flag on a pole just outside
## the Keep that shows the town's top wants, like the desire flag in Black &
## White 2. A map object (a child of the city's map view, drawn above terrain,
## trees and buildings, below the UI), pure decoration: it never blocks
## building or walking and changes no terrain. If something gets built on its
## tile it steps to another free tile next to the Keep.
##
## Which wants: the unmet, active desires of desires.gd, ranked by the sum over
## the job groups that miss them of  desire weight x people in the group
## (groups with nobody do not count), at most `max_icons` (3). Equal scores
## keep the order of data/desires.json. Nothing unmet: one "content" icon on a
## green cloth. The icons only change when the ranking changes.
##
## Click / tap the banner (a hit area of at least `hit_min` px, 16): a small
## panel lists every shown want (icon, desires.want_text(), the groups that
## want it). Click the banner again, Esc, or tap anywhere else to close it.
## Hovering shows the top want on the status line. Nothing is saved: it is all
## derived. Hidden without a Keep and in the dungeon view (its map view is
## hidden), and its panel closes there. Numbers: data/desire_banner.json (the
## same file tools/make_sprites.py draws the cloth frames from).

const UiKit := preload("res://scripts/ui_kit.gd")
const Tex := preload("res://scripts/tex_cache.gd")
const DATA_PATH := "res://data/desire_banner.json"
const FX_DIR := "res://assets/sprites/fx/"
const UI_DIR := "res://assets/sprites/ui/"
const TILE := 16
const CONTENT := "content"
const COL_TITLE := DuskColours.GOLD2
const COL_DIM := DuskColours.GREY2

var main: Node
var town: RefCounted             ## the city whose Keep and Desires this shows
var cfg: Dictionary = {}
var cell: Vector2i = GridModel.NO_TILE   ## the tile the pole stands on (NO_TILE = no room)
var shown: Array = []            ## desire ids on the cloth, or ["content"]
var rows: Array = []             ## rank() rows behind `shown`
var changes := 0                 ## how often `shown` changed (tests)
var panel: PanelContainer
var title: Label
var list: VBoxContainer
var _refresh_left := 0.0
var _frame := -1
var _hover := false
var _rows_ui: Array = []         ## [{text, groups, icon}] of the panel now


## Wants of `ds` ranked: [{id, score, groups: [group ids]}], best first, at most
## `max_icons`. `counts`: group id -> people in it. Pure: tests call it directly.
static func rank(ds: Desires, counts: Dictionary, max_icons: int) -> Array:
	var out: Array = []
	for d in ds.defs:
		var id := str(d.id)
		var score := 0.0
		var groups: Array = []
		for g in ds.group_ids:
			var n := int(counts.get(g, 0))
			if n > 0 and ds.unmet(g).has(id):
				score += ds.weight(g, id) * n
				groups.append(g)
		if not groups.is_empty():
			out.append({"id": id, "score": score, "groups": groups})
	# Stable: the sort keeps desires.json order for equal scores.
	var indexed: Array = []
	for i in out.size():
		indexed.append([i, out[i]])
	indexed.sort_custom(func(a, b): return a[1].score > b[1].score or (is_equal_approx(a[1].score, b[1].score) and a[0] < b[0]))
	out = indexed.map(func(e): return e[1])
	if out.size() > max_icons:
		out.resize(max_icons)
	return out


func setup(p_main: Node, p_town: RefCounted) -> void:
	main = p_main
	town = p_town
	name = "DesireBanner"
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if d is Dictionary:
		cfg = d
	else:
		push_error("desire_banner: could not read %s" % DATA_PATH)
	visible = false
	_build_panel()
	main.add_ui_blocker(panel)
	main.canvas_changed.connect(func(_s: Vector2i): if panel.visible: _place_panel())   # stage 2


func is_content() -> bool:
	return shown == [CONTENT]


func is_open() -> bool:
	return panel != null and panel.visible


## World rectangle that takes clicks: the whole sprite box, never under hit_min.
func hit_rect() -> Rect2:
	var box := Vector2(float(cfg.box[0]), float(cfg.box[1]))
	var r := Rect2(_origin(), box)
	var hm := float(cfg.get("hit_min", 16))
	if r.size.x < hm or r.size.y < hm:
		var c := r.get_center()
		r = Rect2(c - Vector2(maxf(r.size.x, hm), maxf(r.size.y, hm)) / 2.0, Vector2(maxf(r.size.x, hm), maxf(r.size.y, hm)))
	return r


## Top-left of the sprite box in world px: the pole foot sits on the bottom of the tile.
func _origin() -> Vector2:
	if cell == GridModel.NO_TILE:
		return Vector2.ZERO
	return Vector2(cell.x * TILE + int(cfg.get("box_dx", 1)), (cell.y + 1) * TILE - int(cfg.box[1]))


func frame_index() -> int:
	var seq: Array = cfg.sway.sequence
	var view: Node2D = get_parent()
	var t: float = view.anim_time if view and "anim_time" in view else 0.0
	return int(seq[int(floor(t * float(cfg.sway.fps))) % seq.size()])


# --- Where and what ----------------------------------------------------------------

## Tiles around the Keep in the order the banner likes them: the east side from
## the bottom up, then south, west, north.
func _candidates(info: Dictionary) -> Array:
	var o: Vector2i = info.origin
	var s: Vector2i = info.size
	var out: Array = []
	for y in range(o.y + s.y - 1, o.y - 1, -1):
		out.append(Vector2i(o.x + s.x, y))
	for x in range(o.x + s.x, o.x - 2, -1):
		out.append(Vector2i(x, o.y + s.y))
	for y in range(o.y + s.y - 1, o.y - 2, -1):
		out.append(Vector2i(o.x - 1, y))
	for x in range(o.x - 1, o.x + s.x + 1):
		out.append(Vector2i(x, o.y - 1))
	# Second ring on the east side as a last resort.
	for y in range(o.y + s.y, o.y - 1, -1):
		out.append(Vector2i(o.x + s.x + 1, y))
	return out


func _spot_ok(c: Vector2i) -> bool:
	return c != GridModel.NO_TILE and town.model.is_free(c)


## Keep the tile while it is free; else look for another one.
func _pick_spot(keep: int) -> void:
	if _spot_ok(cell):
		return
	var info: Dictionary = town.model.get_building(keep)
	cell = GridModel.NO_TILE
	for c in _candidates(info):
		if _spot_ok(c):
			cell = c
			break
	queue_redraw()


func _counts() -> Dictionary:
	var out := {}
	var j: Jobs = town.economy.jobs
	for g in town.desires.group_ids:
		out[g] = j.group_count(g)
	return out


## Work out where the banner stands and which icons it shows. Called every
## `refresh` seconds; tests call it by hand.
func refresh() -> void:
	var keep: int = town.territory.keep_id()
	if keep == GridModel.NO_BUILDING or town.desires == null or town.economy.jobs == null:
		_set_visible(false)
		return
	_pick_spot(keep)
	if cell == GridModel.NO_TILE:
		_set_visible(false)
		return
	_set_visible(true)
	rows = rank(town.desires, _counts(), int(cfg.get("max_icons", 3)))
	var ids: Array = rows.map(func(r): return r.id)
	if ids.is_empty():
		ids = [CONTENT]
	if ids != shown:
		shown = ids
		changes += 1
		queue_redraw()
		_fill_panel()


func _set_visible(on: bool) -> void:
	if visible != on:
		visible = on
		queue_redraw()
	if not on:
		close()


func _process(delta: float) -> void:
	delta = GameSpeed.real_delta(delta)   # the flag's animation keeps real seconds
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = float(cfg.get("refresh", 0.25))
		refresh()
	if not is_visible_in_tree():
		close()
		return
	var f := frame_index()
	if f != _frame:
		_frame = f
		queue_redraw()
	if is_open():
		_place_panel()


# --- Drawing -------------------------------------------------------------------------

func _icon_tex(id: String) -> Texture2D:
	if id == CONTENT:
		return Tex.tex(FX_DIR + "banner_icon_content.png")
	var art := str(cfg.icons.get(id, ""))
	var t: Texture2D = Tex.tex(FX_DIR + "banner_icon_%s.png" % art) if art != "" else null
	if t == null and town.desires:   # a desire with no banner art: the People panel icon
		t = Tex.tex(UI_DIR + str(town.desires.def_of(id).get("icon", "")) + ".png")
	return t


func _draw() -> void:
	if cell == GridModel.NO_TILE or shown.is_empty():
		return
	var o := _origin()
	var f := frame_index()
	var cloth := "banner_cloth_ok_%d.png" if is_content() else "banner_cloth_%d.png"
	var ct := Tex.tex(FX_DIR + cloth % f)
	if ct:
		draw_texture(ct, o)
	var size := int(cfg.icon_size)
	var pitch := int(cfg.icon_pitch)
	var area: Array = cfg.icon_area
	var total := size + pitch * (shown.size() - 1)
	var y0: int = int(area[0]) + (int(area[1]) - int(area[0]) + 1 - total) / 2
	var bands: Array = cfg.sway.frames[f]
	for i in shown.size():
		var y := y0 + pitch * i
		var row := y + size / 2 - int(cfg.cloth.y)
		var shift := int(bands[clampi(row / int(cfg.sway.band_rows), 0, bands.size() - 1)])
		var it := _icon_tex(str(shown[i]))
		if it:
			draw_texture(it, o + Vector2(int(cfg.cloth.x) + int(cfg.icon_x) + shift, y))
	var pt := Tex.tex(FX_DIR + "banner_pole.png")
	if pt:
		draw_texture(pt, o)


# --- Panel ---------------------------------------------------------------------------

func _build_panel() -> void:
	panel = PanelContainer.new()
	panel.name = "DesireBannerPanel"
	panel.visible = false
	# Dusk B-uiclear: it catches no clicks (only buttons/text that is a button do)
	# and is drawn below the People / Research / Den popups (z -1), not over them.
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.z_index = -1
	panel.add_theme_stylebox_override("panel", UiKit.tex_box("frame.png", 4, 4, 3))
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 2)
	panel.add_child(v)
	title = UiKit.label("")
	title.add_theme_color_override("font_color", COL_TITLE)
	v.add_child(title)
	list = VBoxContainer.new()
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_theme_constant_override("separation", 2)
	v.add_child(list)
	main.stock_label.get_parent().add_child(panel)


## `text` cut into lines of at most `w` px in `label`'s font.
func _wrap(label: Label, text: String, w: float) -> String:
	var font := label.get_theme_font("font")
	var fs := label.get_theme_font_size("font_size")
	var lines: Array = []
	var cur := ""
	for word in text.split(" "):
		var tryit := word if cur == "" else cur + " " + word
		if cur != "" and font.get_string_size(tryit, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
			lines.append(cur)
			cur = word
		else:
			cur = tryit
	lines.append(cur)
	return "\n".join(lines)


func panel_rows() -> Array:
	return _rows_ui


func _fill_panel() -> void:
	if panel == null:
		return
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	_rows_ui.clear()
	var ds: Desires = town.desires
	var txt: Dictionary = cfg.text
	title.text = str(txt.title_content if is_content() else txt.title_wants)
	var font: Font = title.get_theme_font("font")
	var fs: int = title.get_theme_font_size("font_size")
	# Pass 1: the words of every row and the widest natural line. The panel is
	# sized to its text (Dusk B-uiclear: ~110 px for "Villagers are content",
	# capped at the old 224 px / text_width 202 when a want is long).
	var data: Array = []
	var natural := 0.0
	for i in shown.size():
		var id := str(shown[i])
		var line := ""
		var groups := ""
		if id == CONTENT:
			line = str(txt.content_line)
		else:
			line = ds.want_text(id)
			var names: Array = []
			for g in rows[i].groups:
				names.append(str(cfg.group_names.get(g, str(g).capitalize())))
			groups = ", ".join(names)
		data.append({"id": id, "line": line, "groups": groups})
		natural = maxf(natural, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		if groups != "":
			natural = maxf(natural, font.get_string_size(groups, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var tw := minf(float(cfg.panel.text_width), maxf(natural, 1.0))
	for entry in data:
		var r_id: String = str(entry.id)
		var line2: String = str(entry.line)
		var groups2: String = str(entry.groups)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 3)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon := TextureRect.new()
		icon.texture = _icon_tex(r_id)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		icon.custom_minimum_size = Vector2(int(cfg.icon_size), int(cfg.icon_size))
		icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(icon)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l1 := UiKit.label("")
		l1.text = _wrap(l1, line2, tw)
		l1.custom_minimum_size.x = roundi(tw)
		col.add_child(l1)
		if groups2 != "":
			var l2 := UiKit.label("")
			l2.add_theme_color_override("font_color", COL_DIM)
			l2.text = _wrap(l2, groups2, tw)
			col.add_child(l2)
		row.add_child(col)
		list.add_child(row)
		_rows_ui.append({"id": r_id, "text": line2, "groups": groups2, "icon": icon.texture})
	panel.reset_size()


func open() -> void:
	if not is_visible_in_tree() or cell == GridModel.NO_TILE:
		return
	refresh()
	_fill_panel()
	panel.visible = true
	_place_panel()
	_hint_check()


func close() -> void:
	if panel and panel.visible:
		panel.visible = false
		_hint_check()


## The tutorial banner sits above the toolbar: let it hide / return at once
## while this panel is open (the tutorial polls too, this is immediate).
func _hint_check() -> void:
	if main == null:
		return
	var v = main.get("village")
	if v != null and v.get("tutorial") != null:
		v.tutorial.check()


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


## Beside the banner, above or below it, always inside the window and above
## the toolbar (the deck, in portrait). Whichever side covers less of the banner wins (below on a tie);
## it covers at most a little of the pole's foot or crossbar, never its middle,
## so the banner stays clickable.
func _place_panel() -> void:
	var view: Node2D = get_parent()
	var r := hit_rect()
	var top_left: Vector2 = view.get_global_transform_with_canvas() * r.position
	var size := panel.get_combined_minimum_size()
	panel.size = size
	# Above the toolbar, and in the portrait layout above the deck: never below the map's bottom edge.
	var floor_y: float = minf(main.toolbar.get_global_rect().position.y, float(main.map_bottom()))
	var ceil_y: float = main.stock_label.get_combined_minimum_size().y + 2.0
	var win_w := get_viewport().get_visible_rect().size.x
	var x := clampf(top_left.x + r.size.x / 2.0 - size.x / 2.0, 2.0, maxf(2.0, win_w - 2.0 - size.x))
	var top := top_left.y
	var bottom := top_left.y + r.size.y
	var below := clampf(bottom + 2.0, ceil_y, maxf(ceil_y, floor_y - size.y))
	var above := clampf(top - size.y - 2.0, ceil_y, maxf(ceil_y, floor_y - size.y))
	var cover_below := maxf(0.0, minf(below + size.y, bottom) - maxf(below, top))
	var cover_above := maxf(0.0, minf(above + size.y, bottom) - maxf(above, top))
	panel.position = Vector2(x, below if cover_below <= cover_above else above)


# --- Input ---------------------------------------------------------------------------

func _over(event: InputEventMouse) -> bool:
	if not is_visible_in_tree() or cell == GridModel.NO_TILE:
		return false
	var view: Node2D = get_parent()
	if view.over_ui(event.position):
		return false
	return hit_rect().has_point(make_input_local(event).position)


## Hover (before the GUI sees the motion, like the map view does).
func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseMotion):
		return
	var on: bool = _over(event) and not get_parent().has_tool()
	if on and not _hover:
		_show_hover()
	_hover = on


func _show_hover() -> void:
	var text := str(cfg.text.hover_content)
	var short := text
	if not is_content() and not shown.is_empty():
		text = town.desires.want_text(str(shown[0]))
		short = str(town.desires.def_of(str(shown[0])).get("name", shown[0]))
	main.show_message(main.toolbar.fit_status(text, short), 2.5)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if is_open():
			close()
			get_viewport().set_input_as_handled()   # (this Esc is only for the panel)
		return
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if is_open():   # the banner again closes it and eats the click; any other tap closes it and still reaches the map
		close()
		if _over(event):
			get_viewport().set_input_as_handled()
	elif _over(event) and not get_parent().has_tool():
		open()
		get_viewport().set_input_as_handled()
