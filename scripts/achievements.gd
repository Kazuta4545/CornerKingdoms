extends Node
## Achievements (village mode): data/achievements.json, a toast when one
## unlocks, and a list page in the pause menu (Esc > Achievements). Unlocks
## are kept across games in user://achievements.json (tests:
## user://test_achievements.json, like the save files).
## Conditions use the quest goal format (quests.gd) plus:
##   {"type": "influence", "tiles": n}   n tiles of land in one city
##   {"type": "full_store"}              every resource at its storage cap
##   {"type": "boss"}                    a dungeon boss slain
##   {"type": "shopkeeper"}              every shop lock of a city opened
##   {"type": "questor"}                 the whole quest chain done

signal unlocked_one(a: Dictionary)

const DEFAULT_PATH := "res://data/achievements.json"
const UiKit := preload("res://scripts/ui_kit.gd")
const UI_DIR := "res://assets/sprites/ui/"
const CHECK_EVERY := 0.5
const TOAST_SECONDS := 3.0
const GOLD := DuskColours.GOLD3
const DIM := DuskColours.GREY2

var main: Node
var village: Node
var list: Array = []
var unlocked: Dictionary = {}    ## id -> "YYYY-MM-DD"
var toast: PanelContainer
var toast_label: Label
var page: VBoxContainer          ## pause menu page
var page_title: Label
var page_rows: VBoxContainer
var _toast_left := 0.0
var _queue: Array = []           ## achievements waiting for the toast
var _left := 0.0


## Test hook: a suite that must not share user://test_achievements.json with
## suites running at the same time sets its own file here ("" = the rule below).
static var file_override := ""


static func file_path() -> String:
	if file_override != "":
		return file_override
	var test := SettingsStore.default_path != "user://settings.cfg"
	return "user://%sachievements.json" % ("test_" if test else "")


func setup(p_main: Node, p_village: Node, path := DEFAULT_PATH) -> void:
	main = p_main
	village = p_village
	name = "Achievements"
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary and d.get("achievements") is Array:
		list = d.achievements.filter(func(a): return a is Dictionary and a.has("id") and a.has("when"))
	else:
		push_error("achievements: could not read %s" % path)
	load_file()
	_build_toast()
	_build_page()
	village.event.connect(func(_n, _d): check())
	main.canvas_changed.connect(func(_s: Vector2i): place_toast())   # stage 2


func load_file() -> void:
	unlocked = {}
	if not FileAccess.file_exists(file_path()):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(file_path()))
	if d is Dictionary and d.get("unlocked") is Dictionary:
		for id in d.unlocked:
			unlocked[str(id)] = str(d.unlocked[id])


func save_file() -> void:
	var f := FileAccess.open(file_path(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"unlocked": unlocked}, "  "))


func is_unlocked(id: String) -> bool:
	return unlocked.has(id)


func count() -> int:
	return list.filter(func(a): return unlocked.has(str(a.id))).size()


func _process(delta: float) -> void:
	delta = GameSpeed.real_delta(delta)   # the toast lasts real seconds
	_left -= delta
	if _left <= 0.0:
		_left = CHECK_EVERY
		check()
	# The toast sits where the People / Research panel's bottom lines are: while
	# one of them is open it waits (hidden, its time standing still) and shows
	# when the panel closes.
	var covered := _panel_open()
	if _toast_left > 0.0:
		toast.visible = not covered
		if not covered:
			_toast_left -= delta
			if _toast_left <= 0.0:
				toast.visible = false
	if _toast_left <= 0.0 and not covered and not _queue.is_empty():
		_show_toast(_queue.pop_front())


## A centre panel (People, Research) is open: the toast would cover its bottom.
func _panel_open() -> bool:
	if village and village.get("people_panel") and village.people_panel.is_open():
		return true
	return main.get("research_panel") != null and main.research_panel.is_open()


func check() -> void:
	var any := false
	for a in list:
		var id := str(a.id)
		if unlocked.has(id) or not met(a.when):
			continue
		unlocked[id] = Time.get_date_string_from_system()
		any = true
		_queue.append(a)
		unlocked_one.emit(a)
	if any:
		save_file()
		_refresh_page()


func met(w: Dictionary) -> bool:
	match str(w.get("type", "")):
		"influence":
			for t in main.towns:
				if t.territory.has_keep() and t.territory.cells().size() >= int(w.get("tiles", 400)):
					return true
			return false
		"full_store":
			var r: ResourceManager = main.economy.resources
			for id in r.ids:
				if not r.caps.has(id) or r.get_amount(id) < float(r.caps[id]) - 0.001:
					return false
			return not r.ids.is_empty()
		"boss":
			for t in main.towns:
				if t.dungeons:
					for wd in t.dungeons.worlds.values():
						if wd.boss_dead:
							return true
			return false
		"shopkeeper":
			for t in main.towns:
				if t.territory.has_keep() and village.shop.all_unlocked(t):
					return true
			return false
		"questor":
			return village.quests.all_done()
	return village.quests.goal_met(w)


# --- Toast ------------------------------------------------------------------------

func _build_toast() -> void:
	toast = PanelContainer.new()
	toast.name = "AchievementToast"
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.z_index = 5
	if ResourceLoader.exists(UI_DIR + "frame.png"):
		toast.add_theme_stylebox_override("panel", UiKit.tex_box("frame.png", 4, 4, 3))
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 3)
	toast.add_child(h)
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	if ResourceLoader.exists(UI_DIR + "trophy.png"):
		icon.texture = load(UI_DIR + "trophy.png")
	h.add_child(icon)
	toast_label = UiKit.label("")
	toast_label.add_theme_color_override("font_color", GOLD)
	h.add_child(toast_label)
	toast.visible = false
	main.stock_label.get_parent().add_child(toast)


func _show_toast(a: Dictionary) -> void:
	toast_label.text = "Achievement: %s" % a.get("name", a.id)
	toast.visible = true
	place_toast()
	_toast_left = TOAST_SECONDS
	main.sfx.play("research_done")


## Full screen stage 2: centred on the canvas's real width, just above the hint
## banner, clear of the quest panel and the minimap. Called again when the
## canvas changes while the toast is up.
func place_toast() -> void:
	if not toast.visible:
		return
	toast.reset_size()
	var sz := toast.get_combined_minimum_size()
	toast.size = sz
	var view: Vector2 = main.get_viewport().get_visible_rect().size
	toast.position = Vector2(roundf((view.x - sz.x) / 2.0), main.map_bottom() - sz.y - 14)


func toast_text() -> String:
	return toast_label.text if toast.visible else ""


# --- Pause menu page --------------------------------------------------------------

func _build_page() -> void:
	page = main.menu.add_page("Achievements", "Achievements", _refresh_page)
	page_title = page.get_child(0)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(196, 112)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	page_rows = VBoxContainer.new()
	page_rows.add_theme_constant_override("separation", 1)
	page_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(page_rows)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 3)
	var reset: Button = main.menu.make_button("Reset hints", Callable())
	reset.pressed.connect(func():
		village.tutorial.reset()
		reset.text = "Hints reset")
	row.add_child(reset)
	row.add_child(main.menu.make_button("Back", main.menu.show_main))
	page.add_child(row)
	_refresh_page()


func _refresh_page() -> void:
	if page == null:
		return
	page_title.text = "Achievements %d/%d" % [count(), list.size()]
	for c in page_rows.get_children():
		page_rows.remove_child(c)
		c.queue_free()
	for a in list:
		var on := unlocked.has(str(a.id))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 2)
		var icon := TextureRect.new()
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		icon.custom_minimum_size = Vector2(8, 8)
		var tex := UI_DIR + ("trophy.png" if on else "lock.png")
		if ResourceLoader.exists(tex):
			icon.texture = load(tex)
		h.add_child(icon)
		var l := UiKit.label("%s: %s" % [a.get("name", a.id), a.get("info", "")])
		l.add_theme_color_override("font_color", GOLD if on else DIM)
		l.clip_text = true
		l.custom_minimum_size.x = 180
		h.add_child(l)
		page_rows.add_child(h)
