extends Node2D
## Wires the map, economy, army, caves, camera and UI together, and places the
## borderless window in the bottom-right screen corner.
##
## Controls:
##   camera     arrow keys / WASD, mouse on the window edge, middle-drag,
##              click or drag on the minimap
##   building   1-9 or toolbar = pick a building, left click/drag = place
##   X          Demolish tool (left click/drag removes, half refund)
##   soldiers   left click = select a party, left drag = box select,
##              right click = move / attack, Q = Melee Army, E = Ranged Army
##   Barracks   left click it (no tool) to show its train buttons
##   M          hide/show the minimap
##   pin button (toolbar, desktop only): window always on top on/off
##   grip button (left of the pin, desktop only): press + drag moves the window
##   caves      right click (long press) a CLEARED cave with soldiers selected:
##              they go down into its dungeon (dungeons.gd)
##   T          Town / Dungeon view (also the HUD button under the army buttons)
##   L          in a dungeon: selected soldiers walk to the stair and leave
##   Tab        hide/show the toolbar
##   Esc        drop the tool / close the Barracks row / clear the soldier
##              selection, else open/close the pause menu
## Quitting only happens through the menu's Exit button.

const GridModelScript := preload("res://scripts/grid_model.gd")
const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridViewScript := preload("res://scripts/grid_view.gd")
const ToolbarScript := preload("res://scripts/toolbar.gd")
const EconomyScript := preload("res://scripts/economy.gd")
const StockBarScript := preload("res://scripts/stock_bar.gd")
const PauseMenuScript := preload("res://scripts/pause_menu.gd")
const CameraScript := preload("res://scripts/camera_rig.gd")
const ArmyScript := preload("res://scripts/army.gd")
const CavesScript := preload("res://scripts/caves.gd")
const HudScript := preload("res://scripts/hud.gd")
const ImpactsScript := preload("res://scripts/impacts.gd")
const SfxScript := preload("res://scripts/sfx.gd")
const TouchScript := preload("res://scripts/touch_input.gd")
const DungeonsScript := preload("res://scripts/dungeons.gd")
const WindowDragScript := preload("res://scripts/window_drag.gd")
const BuildingHpScript := preload("res://scripts/building_hp.gd")
const RaidsScript := preload("res://scripts/raids.gd")
const MapObjectsScript := preload("res://scripts/map_objects.gd")
const ResearchScript := preload("res://scripts/research.gd")
const ResearchPanelScript := preload("res://scripts/research_panel.gd")
const ICON_DIR := "res://assets/sprites/icons/"

const MESSAGE_SECONDS := 2.0  ## how long a "Need 5W" style message stays
const NEWS_SECONDS := 5.0     ## cave cleared / Keep placed messages
const STRIP := 48             ## toolbar strip at the bottom; the map ends above it

var model: GridModel
var catalog: BuildingCatalog
var view: Node2D
var toolbar: PanelContainer
var economy: Economy
var territory: Territory
var army: Node2D                 ## army.gd
var caves: Node2D                ## caves.gd
var barracks: Barracks
var camera: Camera2D             ## camera_rig.gd
var touch: Node                  ## touch_input.gd (long press, two-finger pan)
## True on phones/tablets/touch screens: the status line shows touch hints.
var touch_mode := false
var hud: VBoxContainer           ## hud.gd (minimap + army buttons)
var stock_label: PanelContainer  ## stock_bar.gd; `.text` = economy.stock_text()
var _selected: Dictionary = {}
var open_barracks := GridModel.NO_BUILDING   ## Barracks whose train row is shown
## "" when the toolbar fits its strip; otherwise the startup warning.
var layout_problem := ""
var _message_left := 0.0
var settings: SettingsStore
var menu: Control                ## pause_menu.gd
var window_scale := 1            ## 1-4: window = 256 x window_scale pixels
var sfx: Node                    ## sfx.gd: sound player (SFX bus)
var impacts: Node2D              ## impacts.gd: sounds + hit/death/build effects
var dungeons: Node               ## dungeons.gd: cave dungeons + Town/Dungeon view
var window_drag: Node            ## window_drag.gd: the toolbar grip moves the window
var building_hp: RefCounted      ## building_hp.gd: building HP, regen, destruction
var raids: Node                  ## raids.gd: failed dungeon runs send raiders
var map_objects: Node2D          ## map_objects.gd: rocks, crates, barrels, doors
var research: Node               ## research.gd: techs, one at a time
var research_panel: PanelContainer  ## research_panel.gd: opens on the Research building
var _hint_shown := false         ## status line shows a cleared-cave hover hint
var play_time := 0.0             ## seconds of unpaused play (kept in saves)
var _autosave_left := SaveGame.AUTOSAVE_SECONDS
var map_id := MapCatalog.DEFAULT_ID   ## data/maps/<id>.json being played
var map_data: Dictionary = {}         ## that whole file
var biome: Dictionary = {}            ## data/biomes.json entry of the map's biome


func _ready() -> void:
	settings = SettingsStore.new()
	settings.load_file()
	settings.apply_audio()
	var loading := not SaveGame.pending.is_empty()
	if loading:
		window_scale = int(SaveGame.pending.get("scale", settings.scale))   # window stays put
	else:
		window_scale = set_window_scale(settings.scale)
	WindowSizer.set_on_top(get_window(), settings.on_top)
	sfx = SfxScript.new()
	add_child(sfx)

	catalog = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	print("catalog: loaded %d building types from %s: %s" % [catalog.types.size(),
		CatalogScript.DEFAULT_PATH, ", ".join(catalog.types.map(func(t): return t.id))])
	model = GridModelScript.new(catalog.grid_size.x, catalog.grid_size.y)
	map_id = str(SaveGame.pending.state.get("map", MapCatalog.DEFAULT_ID)) if loading else MapCatalog.take_pending()
	_load_map(map_id)
	economy = EconomyScript.new(model, catalog)
	territory = Territory.new(model, catalog)
	economy.territory = territory
	building_hp = BuildingHpScript.new(model, catalog)

	# Terrain first (lakes, caves), then everything that path-finds over it.
	army = ArmyScript.new()
	army.enemy_scale = difficulty_scale()
	caves = CavesScript.new()
	caves.setup(model, army, economy, CavesScript.DEFAULT_PATH, map_data.get("caves", []))
	map_objects = MapObjectsScript.new()
	map_objects.place_terrain(model, map_data.get("objects", []))
	army.setup(model, catalog)
	map_objects.spawn_units(army, economy)
	caves.register_leashes()
	territory.caves = caves.keep_rules()
	territory.keep_clearance = caves.keep_clearance
	economy.unit_blocker = army.blocks_cells
	army.building_hp = building_hp
	barracks = Barracks.new(model, catalog, economy, army)

	view = GridViewScript.new()
	view.setup(model, catalog, str(biome.get("ground", "")))
	view.economy = economy
	view.territory = territory
	view.army = army
	view.building_hp = building_hp
	view.add_child(caves)
	view.add_child(map_objects)
	add_child(view)
	add_child(army)
	impacts = ImpactsScript.new()
	add_child(impacts)     # drawn above the units
	impacts.setup(sfx, army, caves, model, barracks, view)
	building_hp.damaged.connect(impacts.on_building_hit)
	building_hp.damaged.connect(func(_id, _hp, _m): view.queue_redraw())
	building_hp.destroyed.connect(_on_building_destroyed)
	building_hp.keep_fell.connect(_on_keep_fell)

	var view_size := Vector2i(get_viewport().get_visible_rect().size)
	camera = CameraScript.new()
	add_child(camera)
	camera.setup(Vector2i(model.width, model.height) * GridViewScript.TILE, view_size, STRIP)
	touch = TouchScript.new()
	touch.setup(view, camera)
	add_child(touch)
	touch_mode = DisplayServer.is_touchscreen_available()
	var start: Array = map_data.get("start_camera_tile", [model.width / 2, model.height / 2])
	camera.jump_to(Vector2(int(start[0]), int(start[1])) * GridViewScript.TILE)
	sfx.camera = camera
	impacts.camera = camera
	impacts.settings = settings

	var ui := CanvasLayer.new()
	add_child(ui)
	var view_h := view_size.y
	toolbar = ToolbarScript.new()
	ui.add_child(toolbar)
	toolbar.build(catalog, STRIP, economy.type_details)
	layout_problem = check_layout(view_h, view_h - STRIP, int(toolbar.get_combined_minimum_size().y))
	if layout_problem != "":
		push_warning(layout_problem)
	toolbar.type_selected.connect(_on_type_selected)
	toolbar.demolish_toggled.connect(_on_demolish_toggled)
	view.ui_blockers.append(toolbar)
	view.action_blocked.connect(_on_action_blocked)
	view.tool_cancel_requested.connect(func(): toolbar.deselect())
	view.building_clicked.connect(_on_building_clicked)
	view.ground_clicked.connect(close_barracks)

	# Stockpile line across the top (icons + amounts). Ignores the mouse so the
	# map under it works. Its `text` mirrors economy.stock_text().
	stock_label = StockBarScript.new()
	ui.add_child(stock_label)
	stock_label.build(economy)
	economy.resources.changed.connect(_refresh_stock)
	model.building_placed.connect(_on_building_placed)
	model.building_removed.connect(_on_building_removed)
	army.soldiers_changed.connect(_on_soldiers_changed)
	army.selection_changed.connect(_show_selection_status)
	caves.cave_cleared.connect(_on_cave_cleared)
	map_objects.broken.connect(_on_object_broken)
	barracks.trained.connect(func(_id, units): show_message("%d soldiers ready" % units.size(), MESSAGE_SECONDS))
	_refresh_stock()
	window_drag = WindowDragScript.new()
	window_drag.setup(get_window())
	add_child(window_drag)
	window_drag.moved.connect(_on_window_moved)
	toolbar.add_grip_button(window_drag.begin)
	toolbar.add_pin_button(func(): set_on_top(not settings.on_top))
	toolbar.show_pin(settings.on_top)
	toolbar.add_menu_button(open_menu).set_meta("sfx_click", false)   # plays menu_open instead

	# Minimap + army buttons, top-right under the stock bar.
	hud = HudScript.new()
	ui.add_child(hud)
	hud.build(stock_label.get_combined_minimum_size().y, select_army)
	hud.setup_minimap(model, catalog, territory, army, caves, camera)
	hud.minimap.set_biome(biome.get("minimap", {}))
	for c in hud.blockers():
		view.ui_blockers.append(c)
	dungeons = DungeonsScript.new()
	add_child(dungeons)
	dungeons.setup(self)
	raids = RaidsScript.new()
	add_child(raids)
	raids.setup(self)
	hud.minimap.raids = raids
	research = ResearchScript.new()
	add_child(research)
	research.setup(self)
	research.started.connect(func(t): show_message("Studying %s (%ds)" % [t.name, int(t.get("seconds", 30))]))
	research.finished.connect(_on_research_finished)
	research_panel = ResearchPanelScript.new()
	ui.add_child(research_panel)
	research_panel.build(research, economy, stock_label.get_combined_minimum_size().y + 2)
	research_panel.start_pressed.connect(_on_research_start)
	view.ui_blockers.append(research_panel)
	_on_soldiers_changed(0)

	# Pause menu on its own layer above everything. It keeps running while the
	# rest of the game is paused.
	var menu_layer := CanvasLayer.new()
	menu_layer.layer = 10
	menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(menu_layer)
	menu = PauseMenuScript.new()
	menu.on_scale_changed = set_window_scale
	menu.on_exit = exit_game
	menu.on_save = func(): return save_game(SaveGame.MANUAL)
	menu.on_load = load_game
	menu.has_save = SaveGame.exists
	menu.on_difficulty_changed = set_difficulty
	menu.on_top_changed = set_on_top
	menu.on_window_reset = reset_window_position
	menu.on_new_game = new_game
	menu_layer.add_child(menu)
	menu.current_map = map_id
	menu.build(settings)
	menu.resume_button.set_meta("sfx_click", false)   # plays menu_close instead
	menu.opened.connect(func(): sfx.play("menu_open"))
	menu.closed.connect(func(): sfx.play("menu_close"))
	menu.slider_moved.connect(func(_which): sfx.play("slider_tick"))
	sfx.watch_tree(self)

	_update_keep_buttons()
	if not territory.has_keep():
		toolbar.select_id(territory.keep_type().get("id", "keep"))
	else:
		_on_type_selected({})

	if loading:
		var p: Dictionary = SaveGame.pending
		SaveGame.pending = {}
		apply_save(p.state)
		show_message(str(p.get("label", "Game loaded")), NEWS_SECONDS)


## Map `id` (data/maps/<id>.json): lakes ("water") and obstacles ("rock")
## become terrain; caves are added by caves.gd. Unknown id = Meadow.
func _load_map(id: String) -> void:
	if not MapCatalog.exists(id):
		push_warning("map: unknown map %s, playing %s" % [id, MapCatalog.DEFAULT_ID])
		id = MapCatalog.DEFAULT_ID
	map_id = id
	map_data = MapCatalog.load_map(id)
	biome = MapCatalog.biome(str(map_data.get("biome", "meadow")))
	for key in [["water", "water"], ["obstacles", "rock"]]:
		for r in map_data.get(key[0], []):
			for y in range(int(r[1]), int(r[1]) + int(r[3])):
				for x in range(int(r[0]), int(r[0]) + int(r[2])):
					model.set_terrain(Vector2i(x, y), key[1])
	print("map: %s (%s, %d caves)" % [map_data.get("name", id), biome.get("name", "?"),
		map_data.get("caves", []).size()])


func _process(delta: float) -> void:
	play_time += delta
	if territory.has_keep():
		_autosave_left -= delta
		if _autosave_left <= 0.0:
			_autosave_left = SaveGame.AUTOSAVE_SECONDS
			var why := save_game(SaveGame.AUTO)
			if why != "" or _message_left <= 0.0:
				show_message(why if why != "" else "Autosaved", 1.0 if why == "" else MESSAGE_SECONDS)
	economy.tick(delta)
	barracks.tick(delta)
	building_hp.tick(delta)
	if research_panel.is_open() and dungeons.viewing != "":
		research_panel.close()
	if open_barracks != GridModel.NO_BUILDING:
		toolbar.set_queue_text(_queue_text(open_barracks))
	if _message_left > 0.0:
		_message_left -= delta
		if _message_left <= 0.0:
			_show_selection_status()
	elif not _selected.is_empty() and view.hover_cell != view.NO_CELL:
		var why: String = view.hover_reason()
		toolbar.set_status(economy.type_summary(_selected) if why == "" else why)
	elif dungeons and dungeons.viewing == "" and not view.has_tool():
		var hint: String = dungeons.hover_hint(view.hover_cell) if view.hover_cell != view.NO_CELL else ""
		if hint != "":
			toolbar.set_status(hint)
			_hint_shown = true
		elif _hint_shown:
			_hint_shown = false
			_show_selection_status()


func _refresh_stock() -> void:
	if stock_label.text != economy.stock_text():
		stock_label.refresh(economy)
		view.queue_redraw()  # affordability may have changed the highlight colour


func show_message(text: String, seconds := MESSAGE_SECONDS) -> void:
	toolbar.set_status(text)
	_message_left = seconds


func _on_action_blocked(reason: String) -> void:
	show_message(reason)


func _on_building_placed(id: int) -> void:
	_refresh_stock()
	if catalog.get_type(model.get_building(id).type).get("keep", false):
		_update_keep_buttons()
		toolbar.deselect()
		show_message("Keep built! Build inside the ring.", NEWS_SECONDS)


func _on_building_removed(id: int, _info: Dictionary) -> void:
	_refresh_stock()
	if id == open_barracks:
		close_barracks()


## A raid knocked building `id` down (building_hp.gd): no refund.
func _on_building_destroyed(_id: int, info: Dictionary) -> void:
	var t := catalog.get_type(str(info.type))
	show_message("%s destroyed!" % t.get("name", info.type), NEWS_SECONDS)


## The Keep fell: the game stops on the "Your Keep fell" page (Load / New game).
func _on_keep_fell() -> void:
	toolbar.deselect()
	close_barracks()
	view.cancel_drag()
	if camera:
		camera.release_all()
	menu.show_fallen()


## New game on map `id` ("" = the map being played): the scene reloads and
## the new Main starts on that map with a fresh town.
func new_game(id := "") -> void:
	MapCatalog.pending_new = id if id != "" else map_id
	sfx.stop_all()
	get_tree().paused = false
	get_tree().reload_current_scene.call_deferred()


## Before the Keep: only the Keep button. After: every button but the Keep.
func _update_keep_buttons() -> void:
	var keep_id: String = territory.keep_type().get("id", "")
	if territory.has_keep():
		toolbar.set_hidden([keep_id] if keep_id != "" else [])
	else:
		toolbar.set_hidden(catalog.types.map(func(t): return t.id).filter(func(i): return i != keep_id))


## Soldiers in the town AND in the dungeons count for population and food.
func _on_soldiers_changed(_count: int) -> void:
	var all: Array = army.soldiers()
	if dungeons:
		all += dungeons.all_soldiers()
	economy.soldiers = all.size()
	var m: int = all.filter(func(u): return u.kind == "melee").size()
	hud.set_counts(m, all.size() - m)
	_refresh_stock()


## The army of the map on screen (the town, or the dungeon being viewed).
func active_army() -> Node2D:
	return dungeons.active_army() if dungeons else army


## Research panel Start button.
func _on_research_start(id: String) -> void:
	var why: String = research.start(id)
	if why != "":
		sfx.play("blocked")
		show_message(why)


func _on_research_finished(t: Dictionary) -> void:
	sfx.play("research_done")
	show_message("%s researched! %s" % [t.name, t.get("info", "")], NEWS_SECONDS)


## A rock / crate / barrel / door was broken (map_objects.gd).
func _on_object_broken(obj: Dictionary, paid: Dictionary) -> void:
	var nm: String = map_objects.defs.get(obj.type, {}).get("name", obj.type)
	var got := economy.amounts_text(paid) if not paid.is_empty() else ""
	show_message("%s broken!%s" % [nm, "" if got == "" or got == "free" else " +" + got])


func _on_cave_cleared(cave: Dictionary, paid: Dictionary) -> void:
	var got := economy.amounts_text(paid)
	var all_paid := true
	for r in cave.reward:
		if int(paid.get(r, 0)) < int(cave.reward[r]):
			all_paid = false
	show_message("%s cleared! +%s%s" % [cave.name, got, "" if all_paid else " (store full)"], NEWS_SECONDS)


## Army button / Q / E: select every soldier of that type.
func select_army(kind: String) -> void:
	if dungeons and dungeons.viewing != "":
		var k: int = active_army().select_kind(kind)
		if k == 0:
			show_message("No %s soldiers in this dungeon" % kind)
		return
	toolbar.deselect()
	close_barracks()
	var n: int = army.select_kind(kind)
	if n == 0:
		show_message("No %s soldiers yet: train them at a Barracks" % kind)


func _on_building_clicked(id: int) -> void:
	army.clear_selection()
	if model.get_building(id).type == research.building_type:
		close_barracks()
		if research_panel.is_open():
			research_panel.close()
		else:
			research_panel.open()
		return
	if barracks.is_barracks(id):
		open_barracks_row(id)
	else:
		close_barracks()
		show_message(economy.type_summary(catalog.get_type(model.get_building(id).type)))


func open_barracks_row(id: int) -> void:
	open_barracks = id
	var entries := []
	for p in barracks.trainable(id):
		var icon_path: String = ICON_DIR + str(p.get("icon", p.id)) + ".png"
		var unit: Dictionary = army.defs.get(p.unit, {})
		var n := int(p.get("count", 3))
		entries.append({
			"icon": load(icon_path) if ResourceLoader.exists(icon_path) else null,
			"lines": PackedStringArray([
				"%s: %d x %s" % [p.name, n, unit.get("name", p.unit)],
				"Cost: " + economy.amounts_text(p.cost),
				"Trains in %ds, +%d pop" % [int(p.train_seconds), n],
				"HP %d  Dmg %d  Range %s" % [int(unit.get("hp", 0)), int(unit.get("damage", 0)), str(unit.get("range", 1))],
			]),
			"on_press": func(): _train(id, str(p.id)),
		})
	toolbar.show_train(entries)
	toolbar.set_queue_text(_queue_text(id))
	show_message(barracks.status_text(id), MESSAGE_SECONDS)


func _train(id: int, party_id: String) -> void:
	var why := barracks.enqueue(id, party_id)
	if why != "":
		sfx.play("blocked")
	show_message(why if why != "" else barracks.status_text(id))


func _queue_text(id: int) -> String:
	var q := barracks.queue_of(id)
	if q.is_empty():
		return "Queue empty"
	return "%ds  %d/%d" % [ceili(q[0].left), q.size(), army.queue_max]


func close_barracks() -> void:
	if open_barracks == GridModel.NO_BUILDING and not toolbar.train_open():
		return
	open_barracks = GridModel.NO_BUILDING
	toolbar.hide_train()
	_show_selection_status()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var k: int = event.keycode
	var in_dungeon: bool = dungeons and dungeons.viewing != ""
	if k >= KEY_1 and k <= KEY_9:
		if in_dungeon:
			show_message("Building is in the town: T for town view")
		elif not toolbar.select_index(k - KEY_1) and not territory.has_keep():
			show_message("Place your Keep first")
		return
	match k:
		KEY_TAB:
			toolbar.visible = not toolbar.visible
			if not in_dungeon:
				view.clear_hover()
		KEY_X:
			if in_dungeon:
				show_message("Building is in the town: T for town view")
			elif territory.has_keep():
				toolbar.toggle_demolish()
		KEY_Q:
			select_army("melee")
		KEY_E:
			select_army("ranged")
		KEY_M:
			hud.toggle_minimap()
		KEY_T:
			dungeons.toggle_view()
		KEY_L:
			if in_dungeon:
				dungeons.leave_selected()
		KEY_ESCAPE:
			_on_escape(in_dungeon)
			get_viewport().set_input_as_handled()


## Esc drops one thing at a time: the Research panel, the building tool, the
## Barracks row, the soldier selection (in a dungeon only the selection); with
## nothing left it opens the pause menu.
func _on_escape(in_dungeon: bool) -> void:
	if research_panel and research_panel.is_open():
		research_panel.close()
	elif in_dungeon:
		if not active_army().selected_units().is_empty():
			active_army().clear_selection()
		else:
			open_menu()
	elif toolbar.has_selection():
		toolbar.deselect()
	elif toolbar.train_open():
		close_barracks()
	elif not army.selected_units().is_empty():
		army.clear_selection()
	else:
		open_menu()


## Opens the pause menu (Esc with nothing selected, or the menu button).
func open_menu() -> void:
	view.cancel_drag()
	if dungeons and dungeons.viewed_world():
		dungeons.viewed_world().view.cancel_drag()
	toolbar.hide_info()
	if camera:
		camera.release_all()
	menu.open()


## Menu Exit: save, stop every sound, give the audio thread a moment to let go
## of them (keeps the log clean), then quit.
func exit_game() -> void:
	settings.save()
	sfx.stop_all()
	await get_tree().create_timer(0.15).timeout
	get_tree().quit()


# --- Difficulty -----------------------------------------------------------------

## Enemy HP/damage multiplier from the Settings page (1.0 = Normal).
func difficulty_scale() -> float:
	return settings.difficulty / 100.0


## Settings slider: store it and rescale every enemy on every map right away.
func set_difficulty(pct: int) -> void:
	settings.difficulty = SettingsStore.clean_difficulty(pct)
	army.set_enemy_scale(difficulty_scale())
	if dungeons:
		for w in dungeons.worlds.values():
			w.army.set_enemy_scale(difficulty_scale())


# --- Save / Load ----------------------------------------------------------------

## Everything needed to continue this game (see save_game.gd for the file).
func collect_state() -> Dictionary:
	var buildings := []
	var all := model.get_all_buildings()
	var ids := all.keys()
	ids.sort()
	for id in ids:
		buildings.append({"id": id, "type": all[id].type, "origin": all[id].origin})
	var queues := {}
	for id in barracks.queues:
		queues[id] = barracks.queues[id].duplicate(true)
	return {
		"buildings": buildings, "next_building": model.next_id(),
		"stock": economy.resources.stock.duplicate(), "reserved": economy.reserved,
		"queues": queues, "army": army.save_state(), "caves": caves.save_state(),
		"dungeons": dungeons.save_state(), "camera": dungeons.town_cam(),
		"hud_visible": hud.visible, "toolbar_visible": toolbar.visible,
		"play_time": play_time,
		"map": map_id, "building_hp": building_hp.save_state(), "raids": raids.save_state(),
		"objects": map_objects.save_state(), "research": research.save_state(),
	}


## Rebuild a saved game into this (fresh) Main. Called at the end of _ready()
## after a Load reloaded the scene; tests call it the same way.
func apply_save(s: Dictionary) -> void:
	impacts.loading = true
	for b in s.buildings:
		var t := catalog.get_type(str(b.type))
		if t.is_empty():
			push_warning("save: unknown building type %s skipped" % b.type)
			continue
		model.place_with_id(int(b.id), str(b.type), b.origin, t.size)
	model.set_next_id(int(s.next_building))
	impacts.loading = false
	research.load_state(s.get("research", {}))      # tech effects first (building max HP)
	building_hp.load_state(s.get("building_hp", {}))
	for id in s.stock:
		if economy.resources.stock.has(id):
			economy.resources.stock[id] = float(s.stock[id])
	economy.reserved = int(s.reserved)
	barracks.queues.clear()
	for id in s.queues:
		if barracks.is_barracks(int(id)):
			barracks.queues[int(id)] = Array(s.queues[id]).duplicate(true)
	raids.load_state(s.get("raids", {}))   # raider stats before the army loads raiders
	army.load_state(s.army)
	map_objects.load_state(s.get("objects", []))
	caves.load_state(s.caves)
	camera.set_cam(s.camera)
	dungeons.load_state(s.dungeons)
	set_difficulty(settings.difficulty)   # saved enemies follow today's slider
	hud.visible = bool(s.get("hud_visible", true))
	toolbar.visible = bool(s.get("toolbar_visible", true))
	play_time = float(s.get("play_time", 0.0))
	_autosave_left = SaveGame.AUTOSAVE_SECONDS
	toolbar.deselect()
	_update_keep_buttons()
	if not territory.has_keep():
		toolbar.select_id(territory.keep_type().get("id", "keep"))
	hud.minimap.mark_dirty()
	view.queue_redraw()
	economy.resources.changed.emit()
	_on_soldiers_changed(0)
	_message_left = 0.0
	_show_selection_status()


## Save to slot MANUAL or AUTO. Returns "" on success, else the reason.
func save_game(slot: String) -> String:
	return SaveGame.write(SaveGame.path_for(slot), collect_state(), play_time)


## Load slot MANUAL or AUTO: the file is checked first (a bad file leaves this
## game untouched and returns the reason); then the scene reloads and the new
## Main applies it. Returns "" when the load is under way.
func load_game(slot: String) -> String:
	var r: Dictionary = SaveGame.read(SaveGame.path_for(slot))
	if not r.ok:
		return r.error
	if get_tree().current_scene != self:
		return "Can't load here"
	SaveGame.pending = {"state": r.state, "scale": window_scale,
		"label": "Loaded %s (%s)" % ["autosave" if slot == SaveGame.AUTO else "save", _short_time(r.saved_at)]}
	sfx.stop_all()
	get_tree().paused = false
	get_tree().reload_current_scene.call_deferred()
	return ""


## "2026-11-29 14:03:11" -> "14:03".
static func _short_time(s: String) -> String:
	var parts := s.split(" ")
	return parts[-1].left(5) if parts.size() > 1 else s


## Pin button / Settings row: keep the window above other windows or not.
## Saved at once; the window only changes on desktop (not headless, not web).
func set_on_top(on: bool) -> void:
	settings.on_top = on
	settings.save()
	WindowSizer.set_on_top(get_window(), on)
	toolbar.show_pin(on)
	if menu:
		menu.show_on_top()
	show_message("Always on top: " + ("on" if on else "off"))


## Resize the window to 256 x scale (clamped to what fits the screen). It goes
## to the bottom-right corner, or, once the player has dragged it somewhere,
## keeps that top-left (moved back fully on screen). Returns the scale used.
func set_window_scale(scale: int) -> int:
	window_scale = WindowSizer.apply(get_window(), scale, settings.window_pos)
	if WindowSizer.valid_pos(settings.window_pos) and WindowDragScript.can_move():
		settings.window_pos = get_window().position   # clamped: remember where it really is
	return window_scale


## The grip drag ended at `pos` (already kept on screen): remember it.
func _on_window_moved(pos: Vector2i) -> void:
	settings.window_pos = pos
	settings.save()


## Esc > Settings > Window [Reset]: back to the bottom-right corner, forget
## the dragged position.
func reset_window_position() -> void:
	settings.window_pos = WindowSizer.NO_POS
	settings.save()
	WindowSizer.apply(get_window(), window_scale)
	show_message("Window back in the corner")


func _on_type_selected(type: Dictionary) -> void:
	view.select_type(type)
	if not type.is_empty():
		view.set_demolish(false)
	_selected = type
	_message_left = 0.0
	_show_selection_status()


func _on_demolish_toggled(on: bool) -> void:
	view.set_demolish(on)
	if on:
		_message_left = 0.0
	_show_selection_status()


func _show_selection_status() -> void:
	if toolbar == null or _message_left > 0.0:
		return
	if dungeons and dungeons.viewing != "":
		toolbar.set_status(dungeons.status_text())
		return
	if not territory.has_keep():
		toolbar.set_status("Place your Keep (free). 2 fingers scroll." if touch_mode
			else "Place your Keep (free). Arrows/WASD scroll.")
	elif view.demolish:
		toolbar.set_status("Demolish: click buildings (half refund)")
	elif not _selected.is_empty():
		toolbar.set_status(economy.type_summary(_selected))
	elif not army.selected_units().is_empty():
		toolbar.set_status(("%d selected: hold to move/attack" if touch_mode
			else "%d selected: right click moves/attacks") % army.selected_units().size())
	else:
		toolbar.set_status("Tap: build  Hold: order  2 fingers: scroll" if touch_mode
			else "1-9 build  X demolish  Q/E army  M map")


## Layout guard: the toolbar lives in the strip at the bottom of the window.
## If that strip is shorter than the toolbar, the toolbar would cover map rows
## the camera can never scroll out from under it. Returns "" if it fits.
static func check_layout(view_h: int, grid_h: int, toolbar_h: int) -> String:
	var strip := view_h - grid_h
	if strip >= toolbar_h:
		return ""
	var rows_covered := ceili(float(toolbar_h - strip) / GridViewScript.TILE)
	return ("Layout: the map view is %d px tall in a %d px window, leaving %d px for the toolbar, "
		+ "which needs %d px. The toolbar covers the bottom %d row(s). Make the toolbar strip "
		+ "taller or the map view %d px or less.") % [grid_h, view_h, strip, toolbar_h,
		rows_covered, (view_h - toolbar_h) / GridViewScript.TILE * GridViewScript.TILE]
