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

const BAD_MOOD := 40.0          ## a group below this puts a "!" on the People button
const ShopScript := preload("res://scripts/shop.gd")
const QuestsScript := preload("res://scripts/quests.gd")
const QuestPanelScript := preload("res://scripts/quest_panel.gd")
const TutorialScript := preload("res://scripts/tutorial.gd")
const AchievementsScript := preload("res://scripts/achievements.gd")
const CampsScript := preload("res://scripts/camps.gd")
const PeoplePanelScript := preload("res://scripts/people_panel.gd")
const DesireBannerScript := preload("res://scripts/desire_banner.gd")
const ImpressMeterScript := preload("res://scripts/impress_meter.gd")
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
var people_panel: PanelContainer ## people_panel.gd: jobs of the city on screen (V)
var people_opened := false       ## opened at least once (tutorial hint)
var meter: HBoxContainer         ## impress_meter.gd: star + bar + number in the stock bar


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
	meter = ImpressMeterScript.new()
	meter.build()
	main.stock_label.add_meter(meter)
	meter.pressed.connect(toggle_people)
	meter.hovered.connect(_show_impress)
	main.add_ui_blocker(meter)
	people_panel = PeoplePanelScript.new()
	main.stock_label.get_parent().add_child(people_panel)
	people_panel.build(main, main.stock_label.get_combined_minimum_size().y + 2)
	main.add_ui_blocker(people_panel)
	main.add_ui_blocker(main.hud.add_people_button(toggle_people))
	tutorial = TutorialScript.new()
	add_child(tutorial)
	tutorial.setup(main, self)
	main.toolbar.set_shop_mode(true)
	main.toolbar.add_shop_toggle(toggle_shop)
	for t in main.towns:
		wire_town(t)
	shop.refresh()


## Signals of city `t` (main._wire_town calls this).
func wire_town(t: RefCounted) -> void:
	var i: int = t.index
	t.territory.default_radius = Dictionary(data.get("influence_by_size", {})).duplicate()
	t.territory._dirty = true
	t.model.building_placed.connect(_on_building_placed.bind(i))
	if t.economy.jobs:
		t.economy.jobs.changed.connect(main._refresh_stock)   # Pop on the stock bar
		t.economy.jobs.auto_assigned.connect(_on_auto_assigned.bind(i))
		t.economy.jobs.auto.goal_filter = _goal_allowed.bind(i)   # (the city index, not the town: no reference cycle)
	t.caves.cave_cleared.connect(_on_cave_cleared.bind(i))
	t.army.unit_died.connect(_on_unit_died.bind(i))
	t.barracks.trained.connect(_on_trained.bind(i))
	if t.camps == null:
		t.camps = CampsScript.new()
		t.view.add_child(t.camps)
		t.camps.setup(t, data.get("camps", {}), false, not main.applying_save and SaveGame.pending.is_empty())
		t.camps.camp_won.connect(_on_camp_won.bind(i))
	if t.camps:   # the settlement's own wall is not the player's to demolish (D2)
		t.economy.remove_guard = func(cell: Vector2i) -> String:
			return "The camp's wall" if t.camps.wall_at(cell) else ""
	if t.banner == null and t.desires:   # the flag beside the Keep that shows what the villagers want
		t.banner = DesireBannerScript.new()
		t.view.add_child(t.banner)
		t.banner.setup(main, t)
	shop.evaluate(t, true)


## Auto's goal filter for city `i`: only buildings this city's shop offers.
func _goal_allowed(type: Dictionary, i: int) -> bool:
	return i < main.towns.size() and shop.is_unlocked(main.towns[i], str(type.get("id", "")))


## The Always switch gave idle villagers jobs in city `i`: "Auto: 2 Farmer"
## ("Auto: 5 got jobs" when the whole list does not fit the status line).
func _on_auto_assigned(res: Dictionary, i: int) -> void:
	var text := str(res.text)
	main.towns[i].notify(main.toolbar.fit_status(text, str(res.get("short", text))), main.MESSAGE_SECONDS)


func emit_event(n: String, data: Dictionary = {}) -> void:
	event.emit(n, data)


func _on_building_placed(id: int, i: int) -> void:
	var t: RefCounted = main.towns[i]
	var info: Dictionary = t.model.get_building(id)
	var type: Dictionary = main.catalog.get_type(str(info.get("type", "")))
	if type.get("keep", false) and t == main.town:
		main.toolbar.close_shop()   # the first hint teaches B
	shop.evaluate(t)
	if float(type.get("impress", 0.0)) >= 10.0 and not main.applying_save:
		impress_event(i, "wonder")
	emit_event("build", {"town": i, "type": str(info.get("type", "")), "id": id})


## An impressive thing happened in city `i` (impress.gd events).
func impress_event(i: int, what: String) -> void:
	var t: RefCounted = main.towns[i]
	if t.impress and t.economy.jobs:
		t.impress.event(what, t.economy.jobs.pool)


func _on_unit_died(u: Dictionary, i: int) -> void:
	if u.side == "enemy" and u.has("raid_state"):
		impress_event(i, "raider")


func _on_cave_cleared(cave: Dictionary, _paid: Dictionary, i: int) -> void:
	shop.evaluate(main.towns[i])
	impress_event(i, "cave")
	emit_event("cave", {"town": i, "cave": str(cave.id)})


func _on_camp_won(camp: Dictionary, paid: Dictionary, i: int) -> void:
	var t: RefCounted = main.towns[i]
	var got: String = main.economy.amounts_text(paid)
	t.notify("%s joins you!%s" % [camp.name, "" if got == "free" else " +" + got], main.NEWS_SECONDS)
	impress_event(i, "camp")
	shop.evaluate(t)
	emit_event("camp", {"town": i, "camp": str(camp.id)})


func _on_trained(_id: int, units: Array, i: int) -> void:
	emit_event("train", {"town": i, "count": units.size()})


## B key / shop buttons.
func toggle_shop() -> void:
	if main.dungeons and main.dungeons.viewing != "":
		main.show_message("Building is in the town: " + main.town_view_hint())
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
	for t in main.towns:
		var st: Dictionary = s
		if st.has("shop"):
			shop.load_town(t, st.shop)
		shop.evaluate(t, true)
		if t.camps:
			t.camps.load_state(st.get("camps", null))
		t.load_village(st)
	quests.load_state(s.get("quests", {}))
	shop.refresh()
	if main.territory.has_keep():
		main.toolbar.close_shop()


## J key / a click on the panel.
func toggle_quests() -> void:
	quest_panel.toggle()


## V key / HUD People button.
func toggle_people() -> void:
	if people_panel.is_open():
		people_panel.close()
		return
	if main.dungeons and main.dungeons.viewing != "":
		main.show_message("Villagers live in the town: " + main.town_view_hint())
		return
	main.research_panel.close()
	people_panel.open()
	people_opened = true


## G key / the Auto button: every idle villager of this city gets a job now.
## In the dungeon view the villagers are not on screen: say so, exactly as V.
func give_jobs() -> void:
	if main.dungeons and main.dungeons.viewing != "":
		main.show_message("Villagers live in the town: " + main.town_view_hint())
		return
	people_panel.give_jobs()


func _show_impress() -> void:
	var t: RefCounted = main.town
	if t.impress:
		main.show_message(t.impress.text(), 3.0)


func close_people() -> void:
	if people_panel:
		people_panel.close()


func _process(_delta: float) -> void:
	if quest_panel:
		quest_panel.visible = not main.research_panel.is_open() and not people_panel.is_open()
	if meter and main.town.impress:
		var im: Impress = main.town.impress
		var lo := float(im.level_data().get("at", 0))
		var hi := im.next_at()
		meter.set_state(im.value(), clampf((im.value() - lo) / (hi - lo), 0.0, 1.0) if hi > lo else 1.0,
			im.level, hi <= 0.0)
	if people_panel and main.economy.jobs:
		if people_panel.is_open() and main.dungeons and main.dungeons.viewing != "":
			people_panel.close()
		var j: Jobs = main.economy.jobs
		var can_work := false
		for id in j.ids():
			if j.can_add(id) == "":
				can_work = true
		var ds: Desires = main.town.desires
		var bad := ds != null and ds.worst_mood(j) < BAD_MOOD
		main.hud.set_people_button("%d idle" % j.idle() if j.idle() > 0 else "People", can_work, bad)

