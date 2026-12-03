extends Node
## Village mode (Villages chat): the god-game layer on top of the RTS town.
## The per-city shop (B), influence from every building, quests, tutorial
## hints, achievements and neutral camps all hang off this node, and only
## exist while `on()` is true.
##
## The switch: ON in the real game (exe, web build, F5 in the editor); OFF
## when a script runs as the main loop (`godot -s res://tests/...`), which is
## how every old test suite and sim runs. That keeps their counts and the sim
## tables exact. New suites set `forced = 1` before making a Main.
##
## Events: game signals of every city are turned into `event(name, data)`
## (data always has "town": city index) for quests, hints and achievements.

signal event(name: String, data: Dictionary)

const ShopScript := preload("res://scripts/shop.gd")
const QuestsScript := preload("res://scripts/quests.gd")
const QuestPanelScript := preload("res://scripts/quest_panel.gd")
const TutorialScript := preload("res://scripts/tutorial.gd")
const AchievementsScript := preload("res://scripts/achievements.gd")
const CampsScript := preload("res://scripts/camps.gd")
const DATA_PATH := "res://data/village.json"

## -1 = automatic (see above), 0 = off, 1 = on.
static var forced := -1

var main: Node                   ## main.gd
var shop: Node                   ## shop.gd: per-city unlocks
var data: Dictionary = {}        ## data/village.json
var quests: Node                 ## quests.gd: the quest chain
var quest_panel: PanelContainer  ## quest_panel.gd: top left
var tutorial: Node               ## tutorial.gd: one-line hints above the toolbar
var achievements: Node           ## achievements.gd: toast + pause menu page
const OFFER_SECONDS := 4.0
var _offer := ""                 ## "<city>:<camp id>" waiting for the second click (Camp Diplomacy)
var _offer_at := 0


static func on() -> bool:
	if forced >= 0:
		return forced == 1
	var loop := Engine.get_main_loop()
	return loop == null or loop.get_script() == null


func setup(p_main: Node) -> void:
	main = p_main
	name = "Village"
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if d is Dictionary:
		data = d
	else:
		push_error("village: could not read %s" % DATA_PATH)
	shop = ShopScript.new()
	add_child(shop)
	shop.setup(main, self)
	quests = QuestsScript.new()
	add_child(quests)
	quests.setup(main, self)
	quest_panel = QuestPanelScript.new()
	main.stock_label.get_parent().add_child(quest_panel)
	quest_panel.build(quests, main.stock_label.get_combined_minimum_size().y + 1)
	main.add_ui_blocker(quest_panel)
	tutorial = TutorialScript.new()
	add_child(tutorial)
	tutorial.setup(main, self)
	main.toolbar.set_shop_mode(true)
	main.toolbar.add_shop_toggle(toggle_shop)
	# Skill tree: buildings that need a tech (Gate, Watchtower) get shop
	# buttons, locked until it is researched ("Research Stone Walls").
	for bt in main.catalog.extra_types:
		if str(bt.get("needs_tech", "")) != "":
			main.toolbar.add_type(bt)
	main.research.finished.connect(func(_t): shop.refresh())
	for t in main.towns:
		wire_town(t)
	shop.refresh()


## Signals of city `t` (main._wire_town calls this for every Settlement).
func wire_town(t: RefCounted) -> void:
	var i: int = t.index
	t.territory.default_radius = Dictionary(data.get("influence_by_size", {})).duplicate()
	t.territory._dirty = true
	t.model.building_placed.connect(_on_building_placed.bind(i))
	t.caves.cave_cleared.connect(_on_cave_cleared.bind(i))
	t.barracks.trained.connect(_on_trained.bind(i))
	if t.camps == null:
		t.camps = CampsScript.new()
		t.view.add_child(t.camps)
		t.camps.setup(t, data.get("camps", {}), false, not main.applying_save and SaveGame.pending.is_empty())
		t.camps.camp_won.connect(_on_camp_won.bind(i))
		t.view.ground_cell_clicked.connect(_on_ground_cell.bind(i))
	shop.evaluate(t, true)


func emit_event(n: String, data: Dictionary = {}) -> void:
	event.emit(n, data)


func _on_building_placed(id: int, i: int) -> void:
	var t: RefCounted = main.towns[i]
	var info: Dictionary = t.model.get_building(id)
	var type: Dictionary = main.catalog.get_type(str(info.get("type", "")))
	if type.get("keep", false) and t == main.town:
		main.toolbar.close_shop()   # the first hint teaches B
	shop.evaluate(t)
	emit_event("build", {"town": i, "type": str(info.get("type", "")), "id": id})


func _on_cave_cleared(cave: Dictionary, _paid: Dictionary, i: int) -> void:
	shop.evaluate(main.towns[i])
	emit_event("cave", {"town": i, "cave": str(cave.id)})


func _on_camp_won(camp: Dictionary, paid: Dictionary, i: int) -> void:
	var t: RefCounted = main.towns[i]
	var got: String = main.economy.amounts_text(paid)
	t.notify("%s joins you!%s" % [camp.name, "" if got == "free" else " +" + got], main.NEWS_SECONDS)
	shop.evaluate(t)
	emit_event("camp", {"town": i, "camp": str(camp.id)})


## A click on open ground: a neutral camp's hall offers Camp Diplomacy. The
## first click names the price, a second click on the same hall within
## OFFER_SECONDS pays it (camps.buy).
func _on_ground_cell(cell: Vector2i, i: int) -> void:
	var t: RefCounted = main.towns[i]
	if t.camps == null:
		return
	var c: Dictionary = t.camps.camp_at(cell)
	if c.is_empty():
		_offer = ""
		return
	if t.camps.buyout.is_empty():
		main.show_message("%s: beat its guards, or research Camp Diplomacy" % c.name)
		return
	var why: String = t.camps.can_buy(c)
	var key := "%d:%s" % [i, c.id]
	if why == "" and _offer == key and Time.get_ticks_msec() - _offer_at <= OFFER_SECONDS * 1000:
		_offer = ""
		t.camps.buy(c)
		return
	_offer = key if why == "" else ""
	_offer_at = Time.get_ticks_msec()
	if why != "":
		main.show_message(why)
	else:
		main.show_message("Click again: pay %s to win %s" % [main.economy.amounts_text(t.camps.buyout), c.name])


func _on_trained(_id: int, units: Array, i: int) -> void:
	emit_event("train", {"town": i, "count": units.size()})


## B key / shop buttons.
func toggle_shop() -> void:
	if main.dungeons and main.dungeons.viewing != "":
		main.show_message("Building is in the town: T for town view")
		return
	main.toolbar.toggle_shop()


## After main has built the pause menu: achievements (toast + menu page).
func setup_late() -> void:
	achievements = AchievementsScript.new()
	add_child(achievements)
	achievements.setup(main, self)


## main.apply_save, before any building goes back: the fresh camps leave the
## map (a won camp's Camp Hall stands where its hall was).
func before_load() -> void:
	for t in main.towns:
		if t.camps:
			t.camps.clear_all()


## main.apply_save (after every city is back): camps, shop unlocks and quest
## progress of a saved game. Missing keys (an older save) are worked out:
## shop unlocks from the buildings, fresh camps clear of the buildings, the
## quest chain catching up quietly.
func after_load(s: Dictionary) -> void:
	var saved: Array = s.get("settlements", [])
	for t in main.towns:
		var st: Dictionary = s if t.index == 0 else (saved[t.index - 1] if t.index - 1 < saved.size() else {})
		if st.has("shop"):
			shop.load_town(t, st.shop)
		shop.evaluate(t, true)
		if t.camps:
			t.camps.load_state(st.get("camps", null))
	quests.load_state(s.get("quests", {}))
	shop.refresh()
	if main.territory.has_keep():
		main.toolbar.close_shop()


## J key / a click on the panel.
func toggle_quests() -> void:
	quest_panel.toggle()


func _process(_delta: float) -> void:
	if quest_panel:
		quest_panel.visible = not main.research_panel.is_open()


## main.show_town: the shop shows the new city's own unlocks.
func on_town_shown() -> void:
	shop.refresh()
