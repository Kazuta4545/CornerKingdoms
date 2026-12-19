extends Node
## Mini tutorial (village mode): one short hint (10 words or fewer) at a
## time in a banner just above the toolbar, telling the player the next step.
## Data: data/hints.json (order = priority). A hint shows while its "show"
## condition holds and it isn't done; it is done for good once its "done"
## condition holds ("seen": after "seconds" on screen). Done hint ids are
## saved in settings.cfg [tutorial] done, so they never come back, not even
## in a new game (Esc > Achievements > Reset hints brings them back).

const DEFAULT_PATH := "res://data/hints.json"
const UiKit := preload("res://scripts/ui_kit.gd")
const UI_DIR := "res://assets/sprites/ui/"
const CHECK_EVERY := 0.25
const MAX_WORDS := 10

var main: Node
var village: Node
var hints: Array = []
var current := {}                ## hint on screen ({} = none)
var banner: PanelContainer
var label: Label
var _seen := 0.0                 ## seconds the current hint has been shown
var _left := 0.0
var _shop_opened := false


func setup(p_main: Node, p_village: Node, path := DEFAULT_PATH) -> void:
	main = p_main
	village = p_village
	name = "Tutorial"
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary and d.get("hints") is Array:
		hints = d.hints.filter(func(h): return h is Dictionary and h.has("id") and h.has("text"))
	else:
		push_error("tutorial: could not read %s" % path)
	main.toolbar.shop_toggled.connect(func(open): if open and main.towns[0].territory.has_keep(): _shop_opened = true)
	banner = PanelContainer.new()
	banner.name = "HintBanner"
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(UI_DIR + "bar.png"):
		banner.add_theme_stylebox_override("panel", UiKit.tex_box("bar.png", 2, 3, 1))
	label = UiKit.label("")
	label.add_theme_color_override("font_color", DuskColours.GOLD3)
	banner.add_child(label)
	banner.visible = false
	main.stock_label.get_parent().add_child(banner)
	main.canvas_changed.connect(func(_s: Vector2i): refresh_banner())   # stage 2: centred on the real width


static func word_count(text: String) -> int:
	return text.split(" ", false).size()


func is_done(id: String) -> bool:
	return main.settings.hints_done.has(id)


func mark_done(id: String) -> void:
	if is_done(id):
		return
	main.settings.hints_done.append(id)
	main.settings.save()


## Esc > Achievements > Reset hints.
func reset() -> void:
	main.settings.hints_done.clear()
	main.settings.save()
	_shop_opened = false
	current = {}
	check()


func _process(delta: float) -> void:
	delta = GameSpeed.real_delta(delta)   # hints appear and stay in real seconds
	if not current.is_empty():
		_seen += delta
	_left -= delta
	if _left <= 0.0:
		_left = CHECK_EVERY
		check()


## Mark finished hints done, then show the first that applies.
func check() -> void:
	for h in hints:
		var id := str(h.id)
		if is_done(id):
			continue
		var dn := str(h.get("done", ""))
		if dn == "seen":
			if current.get("id", "") == id and _seen >= float(h.get("seconds", 5)):
				mark_done(id)
		elif dn != "" and cond(dn):
			mark_done(id)
	var pick := {}
	if main.dungeons == null or main.dungeons.viewing == "":
		for h in hints:
			if not is_done(str(h.id)) and cond(str(h.get("show", ""))):
				pick = h
				break
	if pick.get("id", "") != current.get("id", ""):
		_seen = 0.0
	current = pick
	_show()


## Portrait phone layout: the deck's info lines say the hint, the banner stays away.
func _in_deck() -> bool:
	var d = main.get("phone_deck")
	return d != null and d.active


## The layout changed (phone_deck.apply_plan): put the banner away or back.
func refresh_banner() -> void:
	_show()


func _show() -> void:
	banner.visible = not current.is_empty() and not _covered() and not _in_deck()
	if not banner.visible:
		return
	label.text = text()
	banner.reset_size()
	var sz := banner.get_combined_minimum_size()
	var view := main.get_viewport().get_visible_rect().size
	banner.size = sz
	banner.position = Vector2(roundf((view.x - sz.x) / 2.0), main.map_bottom() - sz.y - 1)


## A hint's words: "text" on a desktop, "touch" on the phone layout (a hint with
## no "touch" reads the same both ways). "Press B" means nothing to a finger.
static func hint_text(h: Dictionary, touch: bool) -> String:
	var t := str(h.get("touch", "")) if touch else ""
	return t if t != "" else str(h.get("text", ""))


## The words of the hint on screen, as the player sees them (the deck's info
## lines on a phone).
func text() -> String:
	return hint_text(current, _in_deck())


## The People, Research, Den and desire-banner panels reach lower than the hint's
## place just above the toolbar (and the hint banner must not draw across a
## popup's last line), so the hint waits out of the way while a popup is open (it
## comes back on the next check, within 0.25 s).
func _covered() -> bool:
	var pp = village.people_panel if village else null
	if pp != null and pp.is_open():
		return true
	if main.get("research_panel") != null and main.research_panel.is_open():
		return true
	if main.get("den_panel") != null and main.den_panel.is_open():
		return true
	var t = main.get("town")
	if t != null and t.get("banner") != null and t.banner.is_open():
		return true
	return false


# --- Conditions (names used in data/hints.json) ------------------------------------

func _count(type: String) -> int:
	return main.model.count_by_type(type)


func _soldiers() -> int:
	var n := 0
	for t in main.towns:
		n += t.all_soldiers().size()
	return n


func _cleared() -> int:
	var n := 0
	for t in main.towns:
		n += t.caves.cleared_count()
	return n


func cond(n: String) -> bool:
	var keep: bool = main.territory.has_keep()
	match n:
		"no_keep": return not keep
		"keep": return main.towns[0].territory.has_keep()
		"shop_closed": return keep and not main.toolbar.shop_open and not _in_deck()   # the deck's shop is always open
		"shop_opened": return _shop_opened and main.towns[0].territory.has_keep()
		"no_house": return keep and _count("house") == 0
		"house": return _count("house") > 0
		"has_house": return keep and _count("house") > 0
		# The Houses are full: no room for the next villager (the People panel
		# says the same in words, Jobs.arrival_status).
		"villager_room_short":
			var ev: Economy = main.economy
			return keep and ev != null and _count("house") > 0 and ev.population_capacity() - ev.pop_used() < 1
		"no_farm": return keep and _count("farm") == 0
		"farm": return _count("farm") > 0
		"idle_slots":
			var j: Jobs = main.economy.jobs
			if not keep or j == null or j.idle() <= 0:
				return false
			for id in j.ids():
				if j.can_add(id) == "":
					return true
			return false
		"no_woodcutter": return keep and _count("woodcutter") == 0 and _count("farm") > 0
		"woodcutter": return _count("woodcutter") > 0
		"shop_has_locks": return keep and main.toolbar.shop_open and not village.shop.locked_ids(main.town).is_empty()
		"no_barracks": return keep and village.shop.is_unlocked(main.town, "barracks") and _count("barracks") == 0 and _soldiers() == 0
		"barracks": return _count("barracks") > 0 or _soldiers() > 0
		"no_soldiers": return _count("barracks") > 0 and _soldiers() == 0
		"soldiers": return _soldiers() > 0
		"first_cave": return _soldiers() > 0 and _cleared() == 0
		"cave": return _cleared() > 0
		"more_caves": return _cleared() > 0 and main.growth.level == 0
		"grown": return main.growth.level > 0
		"camp_near":
			var c = main.town.get("camps")
			return c != null and c.has_unwon() and _soldiers() >= 3
		"camp_won":
			for t in main.towns:
				if t.get("camps") and t.camps.won_count() > 0:
					return true
			return false
	return false
