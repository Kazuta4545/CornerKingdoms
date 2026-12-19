extends Node2D
## Wires the map, economy, army, caves, camera and UI together, and places the
## borderless window in the bottom-right screen corner.
##
## Controls:
##   camera     arrow keys / WASD, mouse on the window edge, middle-drag,
##              click or drag on the minimap
##   building   1-9 or toolbar = pick a building, left click/drag = place
##   X          Demolish tool (left click/drag removes, half refund)
##   armies     left click a flag = select its army; pull a roof flag off a
##              military building = train soldiers; right click = move / attack,
##              Shift + right click = queue ground waypoint; Q = Shieldmen,
##              E = Archers
##   Barracks   left click it (no tool) to show its train buttons
##   M          hide/show the minimap
##   pin button (toolbar, desktop only): window always on top on/off
##   grip button (left of the pin, desktop only): press + drag moves the window
##   caves      right click (long press) a CLEARED cave with soldiers selected:
##              they go down into its dungeon (dungeons.gd)
##   T          Town / Dungeon view (also the HUD button under the army buttons)
##   L          in a dungeon: selected soldiers walk to the stair and leave
##   Tab        hide/show the toolbar
##   B          village mode: open/close the city's shop (build menu)
##   J          village mode: fold/unfold the quest panel (top left)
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
const HudScript := preload("res://scripts/hud.gd")
const HudFadeScript := preload("res://scripts/hud_fade.gd")
const ImpactsScript := preload("res://scripts/impacts.gd")
const VfxScript := preload("res://scripts/vfx.gd")
const SfxScript := preload("res://scripts/sfx.gd")
const TouchScript := preload("res://scripts/touch_input.gd")
const WindowDragScript := preload("res://scripts/window_drag.gd")
const BuildingHpScript := preload("res://scripts/building_hp.gd")
const ResearchScript := preload("res://scripts/research.gd")
const ResearchPanelScript := preload("res://scripts/research_panel.gd")
const DenPanelScript := preload("res://scripts/den_panel.gd")
const TownScript := preload("res://scripts/town.gd")
const VillageScript := preload("res://scripts/village.gd")
const FloatTextScript := preload("res://scripts/float_text.gd")
const WorldFxScript := preload("res://scripts/world_fx.gd")
const MapGrowthScript := preload("res://scripts/map_growth.gd")
const PhoneCanvasScript := preload("res://scripts/phone_canvas.gd")
const PhoneLayoutScript := preload("res://scripts/phone_layout.gd")
const PhoneDeckScript := preload("res://scripts/phone_deck.gd")
const StartScreenScript := preload("res://scripts/start_screen.gd")
const TransitionScript := preload("res://scripts/transition.gd")
const SaveIconScript := preload("res://scripts/save_icon.gd")
const DayNightScript := preload("res://scripts/day_night.gd")
const AmbienceScript := preload("res://scripts/ambience.gd")
const IdleFxScript := preload("res://scripts/idle_fx.gd")
const LifeFxScript := preload("res://scripts/life_fx.gd")
const TapRingScript := preload("res://scripts/tap_ring.gd")
const RuinsScript := preload("res://scripts/ruins.gd")
const TorchesScript := preload("res://scripts/torches.gd")

const MESSAGE_SECONDS := 2.0  ## how long a "Need 5W" style message stays
const NO_ORIGIN := Vector2i(-1000000, 0)  ## "no free origin" from _free_origin_near
const NEWS_SECONDS := 5.0     ## cave cleared / Keep placed messages
## Status-line priorities (polish D4b). Important news (raid parties, a building
## destroyed, a villager leaving) holds the status line for its full time; a
## chatty "N soldiers ready" waits behind it (only the latest count shows when
## the news ends). Anything else behaves exactly as before: equal or higher
## replaces, and the quiet messages replace each other.
const PRIO_CHATTER := 0
const PRIO_NORMAL := 1
const PRIO_URGENT := 2
const STRIP := 48             ## toolbar strip at the bottom of a desktop / landscape canvas; the map ends above it
## Every UI Control lives on CanvasLayer UI_LAYER: above the day/night layer
## (scripts/day_night.gd LAYER = 1 and OVERLAY_LAYER = 2), never tinted.
const UI_LAYER := 3

## Full screen stage 2: the game's canvas changed (main.apply_canvas). Every UI
## piece that places itself by number listens and re-places itself; the bars and
## the pause menu / start screen are anchored to the viewport and follow alone.
signal canvas_changed(size: Vector2i)

var model: GridModel
var catalog: BuildingCatalog
var view: Node2D
var toolbar: PanelContainer
var economy: Economy
var territory: Territory
var army: Node2D                 ## army.gd
var armies: Armies               ## armies.gd: the flags of the town on screen
var caves: Node2D                ## caves.gd
var barracks: Barracks
var camera: Camera2D             ## camera_rig.gd
var world_fx: Node2D             ## world_fx.gd: the "+5 wood" floats and the placement squash (D3)
var touch: Node                  ## touch_input.gd (long press, queued touch orders, pan)
## True on phones/tablets/touch screens: the status line shows touch hints.
var touch_mode := false
var hud: VBoxContainer           ## hud.gd (minimap + army buttons)
var hud_fade: Node               ## hud_fade.gd: panels over the map fade to 50%
var stock_label: PanelContainer  ## stock_bar.gd; `.text` = economy.stock_text()
var _selected: Dictionary = {}
var open_barracks := GridModel.NO_BUILDING   ## military building opened (its roof flag armed)
## "" when the toolbar fits its strip; otherwise the startup warning.
var layout_problem := ""
var _message_left := 0.0
var _message_urgent := false   ## an important message is holding the status line
var _held_ready := ""          ## the latest "N soldiers ready" waiting behind it
var _stock_alert_left := 0.0   ## seconds until the low-Food colour is checked again
## Stage C2: the building site the player just tapped (0 = none). The phone
## layout's info box shows its lines while the message is up (phone_deck.gd).
var peek_site := 0
var settings: SettingsStore
var menu: Control                ## pause_menu.gd
## Dusk A-ui: the screen transitions (transition.gd) and the save badge
## (save_icon.gd); built in _ready right after the pause menu.
var transition: CanvasLayer
var save_icon: CanvasLayer
## exit_game closes the window through this; a suite replaces it (a suite must
## never quit itself).
var quit_now: Callable = func(): get_tree().quit()
var _exiting := false
## Full screen stage 4: the one place a window mode changes (window_switch.gd).
var window_switch: Node
var window_scale := 1            ## 1-4: window = 256 x window_scale pixels
var sfx: Node                    ## sfx.gd: sound player (SFX bus)
var impacts: Node2D              ## impacts.gd: sounds + hit/death/build effects
var vfx: Node2D                  ## vfx.gd: the pooled action effects (polish D2)
var dungeons: Node               ## dungeons.gd: cave dungeons + Town/Dungeon view
var window_drag: Node            ## window_drag.gd: the toolbar grip moves the window
var building_hp: RefCounted      ## building_hp.gd: building HP, regen, destruction
var raids: Node                  ## raids.gd: failed dungeon runs send raiders
var map_objects: Node2D          ## map_objects.gd: rocks, crates, barrels, doors
var research: Node               ## research.gd: techs, one at a time
var research_panel: PanelContainer  ## research_panel.gd: opens on the Research building
var den_panel: PanelContainer       ## den_panel.gd: opens on the Wolf Den, sets the wolf's job
var _hint_shown := false         ## status line shows a cleared-cave hover hint
var play_time := 0.0             ## seconds of unpaused play (kept in saves)
var _autosave_left := SaveGame.AUTOSAVE_SECONDS
var map_id := MapCatalog.DEFAULT_ID   ## data/maps/<id>.json being played
var map_data: Dictionary = {}         ## that whole file
var biome: Dictionary = {}            ## data/biomes.json entry of the map's biome
## The city (town.gd), as a one-city list: [0] (Settlements are gone; the
## home map grows instead, map_growth.gd). The fields above from `model` to
## `raids` (and map objects, impacts, dungeons) point at it; only _bind_town()
## sets them.
var towns: Array = []
var town: RefCounted                  ## town.gd
## village.gd (shop, quests, hints, achievements, camps); null when village
## mode is off (every old test suite and sim), so they run as before.
var village: Node
## ruins.gd (Dusk C-ruins): 2 gothic ruins per map with 3 skeleton guards
## each, placed from a saved seed; null when Ruins.on() is false (every -s
## script unless forced = 1) so old suites and sims run as before.
var ruins: Node2D
## torches.gd (Dusk C-torches): random torches, camp braziers and the editor's
## torches; null when Torches.on() is false (every -s script unless forced = 1).
var torches: Node2D
var applying_save := false            ## true while apply_save() runs
var growth: Node                      ## map_growth.gd: the home map grows when its caves are cleared
## day_night.gd (stage D1): the 10-minute look; `layer` is null while it is off.
var day_night: Node
## ambience.gd (ALIVE stage 4): the breeze, swaying trees and a living floor;
## built in every game, drawing nothing while off (every -s script).
var ambience: Node
## idle_fx.gd (polish D1): chimney smoke, roof pennants and water glints, one
## node with one _draw(); the same forced / on() rule as the ambience.
var idle_fx: Node
## life_fx.gd (Dusk C-life): villager torches and smokers, crows, pond life,
## leaves, moths (one world node and one overlay node); off in -s scripts.
var life_fx: Node2D
## tap_ring.gd (Dusk C-life U4): the tiny ring a tap answers with (layer 2).
var tap_ring: Node2D
var ui_layer: CanvasLayer             ## every UI Control (UI_LAYER): never tinted
## Canvas rows under the map: STRIP (the toolbar) normally, the deck in the portrait phone layout.
## The map is the rest of the canvas: 256 x 208 on a desktop, 256 x 256 in portrait.
var map_margin := STRIP
## The game's canvas (main.apply_canvas): 256 x 256 - today's corner game - until
## a landscape canvas is applied. `canvas_size()` reads it.
var _canvas := Vector2i(WindowMode.BASE, WindowMode.BASE)
var phone_view := Vector2i.ZERO       ## portrait plan's canvas (256 x N); ZERO = the viewport's size
var deck_shield: Control              ## covers the deck in portrait: taps there never reach the map
var phone_deck: Control                 ## phone_deck.gd: the portrait deck (hidden unless the layout is on)
var phone_canvas: Node                  ## phone_canvas.gd: web build only; plans the canvas from the page
var start_screen: Control                ## start_screen.gd: the launch page (null in tests/sims, and after Start)
var phone_plan: Dictionary = {}       ## the last PhoneLayout.plan ({} = never planned: desktop)
## Tab / the save: does the player want the toolbar? The portrait deck replaces the toolbar
## without touching this, so a save made on a phone keeps the PC's toolbar setting.
var toolbar_shown := true


func _ready() -> void:
	# Dusk C-editor: `CornerKingdoms.exe -- --editor` (Map Editor.bat) opens the
	# map editor straight away; the editor scene does every change itself.
	if OS.get_cmdline_user_args().has("--editor"):
		get_tree().change_scene_to_file.call_deferred("res://scenes/map_editor.tscn")
		return
	settings = SettingsStore.new()
	settings.load_file()
	Look.apply(settings)   # Settings > Graphics, read by every drawing script
	Bots.set_level(settings.bot)   # the enemy bot's skill, picked on the start screen
	settings.apply_audio()
	Engine.time_scale = float(settings.speed)   # game speed x1 / x2 / x3
	var loading := not SaveGame.pending.is_empty()
	if loading:
		window_scale = int(SaveGame.pending.get("scale", settings.scale))   # window stays put
	elif settings.mode == "corner":
		window_scale = set_window_scale(settings.scale)
	else:
		# Window / Full screen (stage 4): the switch sizes the window after the
		# first frame; a corner size here would only flash.
		window_scale = clampi(settings.scale, 1, WindowSizer.MAX_SCALE)
	WindowSizer.set_on_top(get_window(), settings.on_top)
	if WindowSizer.is_web():   # (portrait step 1): 256 x N canvas on an upright phone
		phone_canvas = PhoneCanvasScript.new()
		add_child(phone_canvas)
	sfx = SfxScript.new()
	add_child(sfx)

	catalog = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	print("catalog: loaded %d building types from %s: %s" % [catalog.types.size(),
		CatalogScript.DEFAULT_PATH, ", ".join(catalog.types.map(func(t): return t.id))])
	map_id = str(SaveGame.pending.state.get("map", MapCatalog.DEFAULT_ID)) if loading else MapCatalog.take_pending()
	var home: RefCounted = TownScript.new()
	home.build(self, self, 0, map_id, catalog, difficulty_scale())
	towns = [home]
	_bind_town(home)
	# Dusk A-select: the click inspector and its info panel (scripts/inspect.gd,
	# scripts/inspect_panel.gd), wired right after the army is created.
	var ck_inspect: Node2D = preload("res://scripts/inspect.gd").new()
	ck_inspect.setup(self)
	view.add_child(ck_inspect)
	view.inspect = ck_inspect
	view.opens_on_click = func(id: int) -> bool:
		var t := str(model.get_building(id).type)
		if town.wolf != null and t == str(town.wolf.cfg.get("den", "wolf_den")):
			return true
		if research != null and t == str(research.building_type):
			return true
		return catalog.get_type(t).has("trains")
	var ck_layer := CanvasLayer.new()
	ck_layer.name = "InspectLayer"
	ck_layer.layer = UI_LAYER
	add_child(ck_layer)
	var ck_panel: PanelContainer = preload("res://scripts/inspect_panel.gd").new()
	ck_layer.add_child(ck_panel)
	ck_panel.build(ck_inspect)
	ck_inspect.panel = ck_panel
	ck_panel.place(Vector2i(256, 256))
	canvas_changed.connect(func(s: Vector2i): ck_panel.place(s))
	map_id = home.map_id
	map_data = home.map_data
	biome = home.biome
	growth = MapGrowthScript.new()
	add_child(growth)
	growth.setup(self)

	var view_size := phone_view if phone_view != Vector2i.ZERO else Vector2i(get_viewport().get_visible_rect().size)
	camera = CameraScript.new()
	add_child(camera)
	camera.setup(Vector2i(model.width, model.height) * GridViewScript.TILE, view_size, map_margin)
	camera.ui_guard = _over_ui_for_zoom
	camera.set_zoom_index(camera.index_of(settings.zoom))
	camera.zoom_changed.connect(_on_zoom_changed)
	model.bounds_changed.connect(_on_land_grown)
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
	ui.layer = UI_LAYER          # above the day/night look, never tinted
	add_child(ui)
	ui_layer = ui
	var view_h := view_size.y
	deck_shield = Control.new()   # before the toolbar: the toolbar stays on top of it
	deck_shield.name = "DeckShield"
	deck_shield.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(deck_shield)
	toolbar = ToolbarScript.new()
	ui.add_child(toolbar)
	toolbar.build(catalog, STRIP, economy.type_details, economy.type_cost_parts)
	phone_deck = PhoneDeckScript.new()   # above the toolbar's place, below the HUD; hidden unless portrait
	ui.add_child(phone_deck)
	phone_deck.build(self)
	phone_deck.apply_plan(phone_plan)
	sync_toolbar()
	if touch_mode:
		toolbar.enable_phone_status_wrap()   # the long touch hint wraps, not clipped
	layout_problem = check_layout(view_h, view_h - map_margin, int(toolbar.get_combined_minimum_size().y))
	if layout_problem != "":
		push_warning(layout_problem)
	toolbar.type_selected.connect(_on_type_selected)
	toolbar.demolish_toggled.connect(_on_demolish_toggled)
	view.ui_blockers.append(toolbar)
	view.ui_blockers.append(deck_shield)
	_place_deck_shield()

	# Stockpile line across the top (icons + amounts). Ignores the mouse so the
	# map under it works. Its `text` mirrors economy.stock_text().
	stock_label = StockBarScript.new()
	ui.add_child(stock_label)
	stock_label.build(economy)
	stock_label.set_speed(settings.speed)
	economy.resources.changed.connect(_refresh_stock)
	_wire_town(home)
	_refresh_stock()
	window_drag = WindowDragScript.new()
	window_drag.setup(get_window())
	add_child(window_drag)
	window_drag.moved.connect(_on_window_moved)
	toolbar.add_grip_button(window_drag.begin)
	toolbar.add_pin_button(func(): set_on_top(not settings.on_top))
	toolbar.show_pin(settings.on_top)
	toolbar.add_menu_button(open_menu).set_meta("sfx_click", false)   # plays menu_throw instead

	# Minimap + army buttons, top-right under the stock bar.
	hud = HudScript.new()
	ui.add_child(hud)
	hud.build(stock_label.get_combined_minimum_size().y, press_flag)
	hud.setup_minimap(model, catalog, territory, army, caves, camera, towns[0].armies)
	hud.minimap.trees = towns[0].trees
	hud.minimap.set_biome(biome.get("minimap", {}))
	for c in hud.blockers():
		view.ui_blockers.append(c)
	hud.set_phone(bool(phone_plan.get("on", false)))   # a phone that starts upright (phone_canvas ran before the HUD existed)
	canvas_changed.connect(func(s: Vector2i): hud.place(s))   # full screen stage 2: flush with the canvas's right edge
	phone_deck.refresh()
	if phone_canvas != null:
		phone_canvas.refresh()   # the deck is here now: the spike's coloured band is not needed
	home.setup_late()
	_bind_town(home)
	hud.minimap.raids = raids
	# Action effects (polish D2): one pooled particle layer over the world, and the
	# minimap's raid-edge flash. Looks only: Look.effects turns the lot off.
	vfx = VfxScript.new()
	add_child(vfx)
	vfx.setup(self)
	_bind_vfx_view()   # Dusk C-life D4: the walkers' and carriers' footstep dust and prints
	# Fade the panels that sit over the map (menus/popups/toolbar are not added).
	# Dusk B-uiclear: they also step aside (35%, clicks through) for a selected /
	# inspected unit, the armed tool's hover cell or an active drag; the HUD
	# column catches clicks only while it is full (hovered / touched).
	hud_fade = HudFadeScript.new()
	add_child(hud_fade)
	hud_fade.add(stock_label, func(on): if village != null and village.meter != null: village.meter.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE)   # top bar across the map's first rows
	hud_fade.add(hud, func(on): hud.set_catching(on), true)           # minimap + army / People / view buttons
	hud_fade.avoid_provider = _hud_avoid_rects
	research = ResearchScript.new()
	add_child(research)
	research.setup(self)
	research.apply_effects()   # per-city hooks (tech locks etc.), nothing done yet
	research.started.connect(func(t): show_message("Studying %s (%ds)" % [t.name, int(t.get("seconds", 30))]))
	research.finished.connect(_on_research_finished)
	research_panel = ResearchPanelScript.new()
	ui.add_child(research_panel)
	research_panel.build(research, economy, stock_label.get_combined_minimum_size().y + 2)
	research_panel.start_pressed.connect(_on_research_start)
	view.ui_blockers.append(research_panel)
	canvas_changed.connect(func(s: Vector2i): research_panel.place(s))   # full screen stage 2: centred
	den_panel = DenPanelScript.new()   # the Wolf Den's jobs (WOLF_CREATURE_PLAN.md section 10.6)
	ui.add_child(den_panel)
	den_panel.build(stock_label.get_combined_minimum_size().y + 2, sfx)
	add_ui_blocker(den_panel)
	canvas_changed.connect(func(s: Vector2i): den_panel.place(s))   # full screen stage 2: centred
	if VillageScript.on():
		village = VillageScript.new()
		add_child(village)
		village.setup(self)
		canvas_changed.connect(func(s: Vector2i): village.people_panel.place(s))   # full screen stage 2: centred
		hud_fade.add(village.quest_panel, func(on): village.quest_panel.set_catching(on))   # top-left overlay (its header row catches)
		hud_fade.add(village.tutorial.banner)      # hint above the toolbar
		# The hint banner hides at once while Research or the Den panel opens.
		research_panel.on_visibility = func(): if village.tutorial != null: village.tutorial.check()
		den_panel.on_visibility = func(): if village.tutorial != null: village.tutorial.check()
		_on_soldiers_changed(0)

	# Dusk C-ruins: the map's 2 random ruins (scripts/ruins.gd), built next to
	# the camps (village.setup placed those above). Off in every -s script
	# unless Ruins.forced = 1; a load fills them in from apply_save().
	if RuinsScript.on():
		ruins = RuinsScript.new()
		ruins.setup(self, home)
		view.add_child(ruins)
	# Dusk C-torches (K4): random torches, camp braziers and the map's editor
	# torches, built after the ruins (their seed mixes in). Off in every -s
	# script unless Torches.forced = 1; a load syncs them after apply_save().
	if TorchesScript.on():
		torches = TorchesScript.new()
		view.add_child(torches)
		torches.setup(self, home)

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
	menu.on_speed_changed = set_speed
	menu.on_phone_layout_changed = set_phone_layout
	menu.on_day_night_changed = set_day_night
	menu.on_ambience_changed = set_ambience
	menu.on_top_changed = set_on_top
	menu.on_window_reset = reset_window_position
	menu.on_new_game = new_game
	menu_layer.add_child(menu)
	menu.current_map = map_id
	menu.build(settings)

	# Dusk A-ui: the screen transitions (layer 20, above every UI layer), the
	# save badge (layer 11) and the menu's throw-up hooks. A New game / Load
	# that asked for an opening iris gets it from the first frame.
	transition = TransitionScript.new()
	transition.name = "Transition"
	transition.sfx = sfx
	add_child(transition)
	save_icon = SaveIconScript.new()
	save_icon.name = "SaveIcon"
	save_icon.sfx = sfx
	save_icon.main = self
	add_child(save_icon)
	menu.transition = transition
	menu.sfx = sfx
	if TransitionScript.pending_in.get("kind", "") != "":
		transition.resume_pending(self)

	# Full screen stage 4: the window mode switch. It owns every mode change
	# (Corner / Window / Full screen, F11, the Settings Window row) and asks
	# apply_canvas for the canvas WindowMode.plan gives.
	window_switch = WindowSwitch.new()
	window_switch.name = "WindowSwitch"
	add_child(window_switch)
	var adapter = WindowSwitch.test_adapter
	if adapter == null:
		adapter = WindowSwitch.Real.new(get_window())
	window_switch.setup(settings, adapter, apply_canvas)
	window_switch.phone_on = bool(phone_plan.get("on", false))
	menu.on_mode_changed = set_window_mode
	menu.on_pixel_changed = set_pixel_size
	menu.modes_provider = window_switch.modes
	menu.page_provider = window_switch.page_size
	menu.set_phone(window_switch.phone_on)
	menu.show_mode()
	if village:
		village.setup_late()   # pages in the pause menu
		hud_fade.add(village.achievements.toast)   # achievement toast (built here)
	menu.resume_button.set_meta("sfx_click", false)   # plays menu_close instead
	menu.closed.connect(func(): sfx.play("menu_close"))   # (opened: the menu's own menu_throw, Dusk A-ui; old menu_open dropped by B-uiclear)
	menu.slider_moved.connect(func(_which): sfx.play("slider_tick"))
	sfx.watch_tree(self)

	_update_keep_buttons()
	if not territory.has_keep():
		toolbar.select_id(territory.keep_type().get("id", "keep"))
	else:
		_on_type_selected({})

	# Day and night (stage D1): the look only. Built before apply_save() so a
	# load can put its time of day back; off (no layer) in every -s script.
	day_night = DayNightScript.new()
	add_child(day_night)
	day_night.setup(self)
	# Dusk A-weather: the weather rules (scripts/weather.gd); off (no layer, no
	# icon) in every -s script. Built before apply_save() so a load can put its
	# game-time clock back.
	var weather := Weather.new()
	weather.name = "Weather"
	add_child(weather)
	weather.setup(self)
	ambience = AmbienceScript.new()
	add_child(ambience)
	ambience.setup(self)
	# Idle looks (polish D1): chimney smoke, roof pennants and water glints, one
	# node with one _draw() (scripts/idle_fx.gd).
	idle_fx = IdleFxScript.new()
	add_child(idle_fx)
	idle_fx.setup(self)
	# Dusk C-life (K19 + step 15): the town's small living details.
	life_fx = LifeFxScript.new()
	add_child(life_fx)
	life_fx.setup(self)
	# Dusk C-life U4: the tap ripple. It lives on day_night's overlay layer (2:
	# over the world and the palette pass, under the UI layer 3; the layer
	# follows the camera, so the ring draws in world pixels). Never takes input.
	if day_night != null and day_night.get("overlay_layer") != null and day_night.overlay_layer != null:
		tap_ring = TapRingScript.new()
		tap_ring.name = "TapRing"
		day_night.overlay_layer.add_child(tap_ring)
	else:
		tap_ring = TapRingScript.new()
		tap_ring.name = "TapRing"
		add_child(tap_ring)
	if touch != null:
		touch.ring = tap_ring
	_apply_cursor()

	if loading:
		var p: Dictionary = SaveGame.pending
		SaveGame.pending = {}
		apply_save(p.state)
		var note := storehouse_note()
		show_message(note if note != "" else str(p.get("label", "Game loaded")), NEWS_SECONDS)

	# Launch: nothing is played until Start game / Load. Only when the engine
	# started this scene (tests and sims add main.tscn themselves) and no game
	# has been started or loaded this run (those reload the scene).
	if get_tree().current_scene == self and not StartScreenScript.started_session:
		if first_run():
			start_first_run()
		else:
			show_start_screen()
	# Full screen stage 4: settings.cfg's mode (Window / Full screen) is applied
	# after the first frame, once every UI piece exists.
	if settings.mode != "corner":
		_boot_mode.call_deferred()


## Dusk C-life (U4): a small palette cursor on the desktop only (never on a
## touch device, never headless, never with Effects off).
var cursor_set := false


func _apply_cursor() -> void:
	if DisplayServer.get_name() == "headless" or touch_mode or not LifeFxScript.on() or not Look.effects:
		return
	var tex: Texture2D = LifeFxScript.cursor_texture()
	if tex != null:
		Input.set_custom_mouse_cursor(tex, Input.CURSOR_ARROW, Vector2(0, 0))
		cursor_set = true


## The very first start (Jamie, 2026-12-14): no tutorial record in settings.cfg
## and no save file (manual or autosave). That start skips the start screen's
## choices and goes straight into the grassland map with the tutorial.
func first_run() -> bool:
	return not settings.has_tutorial_record() \
		and not SaveGame.exists(SaveGame.MANUAL) and not SaveGame.exists(SaveGame.AUTO)


## First run: a New game on the grassland map (meadow) at the default
## difficulty and bot level, tutorial / opening quests running - exactly what
## Start game on the start screen would give. The tutorial record is saved so
## the second start shows the normal start screen.
func start_first_run() -> void:
	settings.tutorial_started = true
	settings.difficulty = SettingsStore.DEFAULT_DIFFICULTY
	settings.bot = SettingsStore.DEFAULT_BOT
	settings.save()
	Bots.set_level(settings.bot)
	new_game("meadow")


## The start screen (see start_screen.gd): pauses the world until Start / Load.
func show_start_screen() -> void:
	var layer := CanvasLayer.new()
	layer.name = "StartLayer"
	layer.layer = 9                     # under the pause menu (layer 10)
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	start_screen = StartScreenScript.new()
	start_screen.name = "StartScreen"
	start_screen.menu = menu
	start_screen.transition = transition
	start_screen.on_new_game = new_game
	start_screen.on_load = func(slot): return load_game(slot)
	start_screen.has_save = SaveGame.exists
	start_screen.on_exit = exit_game
	start_screen.on_settings = open_menu_settings
	start_screen.on_editor = func(): get_tree().change_scene_to_file("res://scenes/map_editor.tscn")
	start_screen.phone_plan = phone_plan
	layer.add_child(start_screen)
	start_screen.build()
	start_screen.open()
	if phone_canvas != null:
		# The tree is paused: a phone page that turns while the start screen is
		# up must still get its 256 x N canvas.
		phone_canvas.process_mode = Node.PROCESS_MODE_ALWAYS


## Start screen > Settings: the pause menu's Settings page; Back returns here.
func open_menu_settings() -> void:
	if start_screen == null:
		return
	start_screen.visible = false
	menu.start_back = func():
		if start_screen != null:
			start_screen.open()
	menu.open_settings_from_start()


## D3: the one shared drawer for "+5 wood" floats and the placement squash
## (world_fx.gd). It sits on the city on screen and follows the town alias, so
## a second city gets the same effects.
func _bind_world_fx() -> void:
	if view == null:
		return
	if world_fx == null:
		world_fx = WorldFxScript.new()
		world_fx.name = "WorldFx"
	elif world_fx.get_parent() != view:
		if world_fx.get_parent() != null:
			world_fx.get_parent().remove_child(world_fx)
		view.add_child(world_fx)
	world_fx.setup(economy, model, catalog, view, camera)


## Point main's aliases (model, army, ...) at city `t`.
func _bind_town(t: RefCounted) -> void:
	town = t
	model = t.model
	economy = t.economy
	territory = t.territory
	building_hp = t.building_hp
	army = t.army
	armies = t.armies
	caves = t.caves
	map_objects = t.map_objects
	barracks = t.barracks
	view = t.view
	_bind_world_fx()
	_bind_vfx_view()
	impacts = t.impacts
	dungeons = t.dungeons
	raids = t.raids


## Dusk C-life (D4): the action-effects layer on the town on screen, so its
## walkers and carriers kick footstep dust and leave prints (vfx.gd).
func _bind_vfx_view() -> void:
	if vfx == null or view == null:
		return
	if view.get("walkers") != null:
		view.walkers.vfx = vfx
	if view.get("carriers") != null:
		view.carriers.vfx = vfx


## Signals of city `t` that main reacts to.
## They carry the city's index, not the town object: a RefCounted signal
## source (model, barracks, building HP) holding its own town would leak it.
func _wire_town(t: RefCounted) -> void:
	var i: int = t.index
	t.building_hp.destroyed.connect(_on_building_destroyed.bind(i))
	t.building_hp.keep_fell.connect(_on_keep_fell.bind(i))
	t.view.action_blocked.connect(_on_action_blocked)
	t.view.tool_cancel_requested.connect(func(): toolbar.deselect())
	t.view.building_clicked.connect(_on_building_clicked)
	t.view.ground_clicked.connect(close_barracks)
	t.view.action_done.connect(func(text): _town_at(i).notify(text, MESSAGE_SECONDS))
	t.model.building_placed.connect(_on_building_placed.bind(i))
	t.model.building_removed.connect(_on_building_removed.bind(i))
	t.army.soldiers_changed.connect(_on_soldiers_changed.bind(i))
	t.army.selection_changed.connect(_on_town_selection.bind(i))
	t.army.rank_up.connect(func(text): _town_at(i).notify(text, MESSAGE_SECONDS))
	t.army.order_blocked.connect(func(text): _town_at(i).notify(text, MESSAGE_SECONDS))
	if t.wolf != null:   # wolf orders: a click picks it (grid_view.gd), never with a flag
		t.wolf.selection_changed.connect(_on_wolf_selection.bind(i))
		t.armies.changed.connect(func():
			var tw: RefCounted = _town_at(i)
			if tw.armies.selected_id != 0 and tw.wolf.selected:
				tw.wolf.select(false))
	t.caves.cave_cleared.connect(_on_cave_cleared.bind(i))
	t.map_objects.broken.connect(_on_object_broken.bind(i))
	t.barracks.trained.connect(_on_trained.bind(i))
	if village:
		village.wire_town(t)


## City number `i` (-1 or out of range = the city on screen).
func _town_at(i) -> RefCounted:
	if i is int and i >= 0 and i < towns.size():
		return towns[i]
	if i is RefCounted:
		return i
	return town


func _on_trained(_id: int, units: Array, i: int) -> void:
	_town_at(i).armies.joined(units)   # the men join the flag that ordered them
	var n := units.size()
	_town_at(i).notify("%d %s ready" % [n, "soldier" if n == 1 else "soldiers"], MESSAGE_SECONDS, PRIO_CHATTER)


func _on_town_selection(i: int) -> void:
	var t: RefCounted = _town_at(i)
	if t == town:
		if view.inspect != null and t.armies != null and int(t.armies.selected_id) != 0:
			view.inspect.clear()   # a flag selection replaces any inspection
		_show_selection_status()


## The wolf was picked (a click, the Den panel's Command) or let go: a picked wolf
## drops the flag, and the status line says how to order it.
func _on_wolf_selection(i: int) -> void:
	var t: RefCounted = _town_at(i)
	if t.wolf.selected:
		t.armies.clear_selection()
		den_panel.close()
	if t == town and view.inspect != null:
		if t.wolf.selected:
			view.inspect.set_wolf(t.wolf)   # the picked wolf is the inspected one
		elif str(view.inspect.kind) == "wolf":
			view.inspect.clear()
	if t == town:
		_message_left = 0.0
		_message_urgent = false
		_held_ready = ""
		_show_selection_status()


func _process(delta: float) -> void:
	# `delta` is already multiplied by the game speed (Engine.time_scale): only
	# the game rules below use it. The status line, the autosave clock and the
	# recorded play time stay in real seconds.
	var real := GameSpeed.real_delta(delta)
	play_time += real
	# QoL: the stock bar's Food turns amber when under a minute is left at the
	# current net rate; the net rate can change with no stock-text change, so
	# check it a few times a second.
	_stock_alert_left -= real
	if _stock_alert_left <= 0.0 and stock_label != null and economy != null:
		_stock_alert_left = 0.25
		if stock_label.food_low(economy) != stock_label.low_food:
			stock_label.refresh(economy)
	if territory.has_keep():
		_autosave_left -= real
		if _autosave_left <= 0.0:
			_autosave_left = SaveGame.AUTOSAVE_SECONDS
			var why := save_game(SaveGame.AUTO)
			# Dusk A-ui: a good autosave shows the save badge (and its chime),
			# no "Autosaved" text; a failed one still says why.
			if why != "":
				show_message(why, MESSAGE_SECONDS)
	for t in towns:
		t.tick(delta)
	$Weather.tick(delta)   # Dusk A-weather: the weather clock (game time, like the towns)
	if research_panel.is_open() and dungeons.viewing != "":
		research_panel.close()
	if den_panel.is_open() and dungeons.viewing != "":
		den_panel.close()
	if _message_left > 0.0:
		_message_left -= real
		if _message_left <= 0.0:
			_message_urgent = false
			if _held_ready != "":
				# the important news is over: only the latest soldiers-ready count shows
				var ready_text := _held_ready
				_held_ready = ""
				show_message(ready_text, MESSAGE_SECONDS, PRIO_CHATTER)
			else:
				_show_selection_status()
	elif not _selected.is_empty() and view.hover_cell != view.NO_CELL and touch.finger_count() == 0:
		# (not while a finger is down: the status line would describe the
		# building the tap just put there and could stay after the finger lifts)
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


## The one status-line slot. An important message (`prio` PRIO_URGENT) holds it
## for its whole `seconds` against the chatty "N soldiers ready" line
## (PRIO_CHATTER): that one is kept as the latest count and shows when the news
## ends, instead of cutting it off. A new important message replaces an older
## one, and every other message replaces/behaves exactly as it always did.
func show_message(text: String, seconds := MESSAGE_SECONDS, prio := PRIO_NORMAL) -> void:
	if _message_left > 0.0 and _message_urgent and prio == PRIO_CHATTER:
		_held_ready = text
		return
	_message_urgent = prio >= PRIO_URGENT
	if prio == PRIO_CHATTER:
		_held_ready = ""
	toolbar.set_status(text)
	_message_left = seconds
	peek_site = 0   # a tapped site sets it again after this (stage C2)


func _on_action_blocked(reason: String) -> void:
	show_message(reason)


func _on_building_placed(id: int, i = -1) -> void:
	_refresh_stock()
	var placed_town := _town_at(i)
	if placed_town != town:
		if placed_town.raids and not applying_save:
			placed_town.raids.on_building_placed(id)
		return
	if world_fx != null and not applying_save:
		world_fx.thunk(id)   # D3: a 2 px squash under the new building
	var type := catalog.get_type(model.get_building(id).type)
	var info0 := model.get_building(id)
	var mid := Vector2i(floori(float(info0.origin.x) + float(info0.size.x) / 2.0),
		floori(float(info0.origin.y) + float(info0.size.y) / 2.0))
	if town.territory != null and town.territory.is_foreign(mid):
		return   # a settlement building its own base: not the player's news or Imp
	if type.get("keep", false):
		_update_keep_buttons()
		toolbar.deselect()
		show_message("%s built! Build inside the ring." % type.get("name", "Keep"), NEWS_SECONDS)
	var imp := float(type.get("impress", 0.0))
	if imp > 0.0 and town.impress and not applying_save:
		_float_impress(id, imp)
	if placed_town.raids and not applying_save:
		placed_town.raids.on_building_placed(id)


## A "+0.8 Imp" rises from the new building for a second (float_text.gd).
func _float_impress(id: int, imp: float) -> void:
	var info := model.get_building(id)
	var tile := float(GridViewScript.TILE)
	var top := Vector2((float(info.origin.x) + float(info.size.x) * 0.5) * tile,
		float(info.origin.y) * tile - 2.0)
	var ft := FloatTextScript.new()
	view.add_child(ft)
	ft.setup("+%s Imp" % Economy.num_text(imp), top)
	# A float text is UI, not land: the same 8 px letters at every zoom.
	ft.scale = Vector2.ONE / camera.zoom_factor()


func _on_building_removed(id: int, _info: Dictionary, i = -1) -> void:
	_refresh_stock()
	if _town_at(i) == town and id == open_barracks:
		close_barracks()


## A raid knocked building `id` down (building_hp.gd): no refund.
func _on_building_destroyed(_id: int, info: Dictionary, i = -1) -> void:
	var bt := catalog.get_type(str(info.type))
	var t := _town_at(i)
	var camps = t.get("camps")
	var camp: Dictionary = camps.camp_of_cell(Vector2i(info.get("origin", Vector2i(-1, -1)))) if camps != null else {}
	if not camp.is_empty():   # a camp's piece (the wolf's Hunt, a raider): not the player's loss
		t.notify("%s's %s wrecked" % [str(camp.get("name", "The camp")), bt.get("name", info.type)], NEWS_SECONDS)
		return
	t.notify("%s destroyed!" % bt.get("name", info.type), NEWS_SECONDS, PRIO_URGENT)


## The Keep fell: the game stops on the "Your Keep fell" page (Load / New game).
func _on_keep_fell(_i = -1) -> void:
	toolbar.deselect()
	close_barracks()
	view.cancel_drag()
	if camera:
		camera.release_all()
	menu.show_fallen()


## New game on map `id` ("" = the map being played): the scene reloads and
## the new Main starts on that map with a fresh town. Dusk A-ui: a closing
## dissolve first (unless the start screen already closed the screen), then the
## reloaded game opens with an iris on its Keep / camera centre.
func new_game(id := "") -> void:
	var finish := func():
		MapCatalog.pending_new = id if id != "" else map_id
		RuinsScript.set_next_seed(randi())      # Dusk C-ruins: a new game draws ruin_seed
		StartScreenScript.started_session = true   # a New game (menu or start screen): never the launch page
		settings.bot = Bots.current()              # the level picked on the start screen sticks
		settings.save()
		if transition != null and TransitionScript.on():
			TransitionScript.pending_in = {"kind": "iris", "seconds": TransitionScript.IRIS_SECONDS}
		if start_screen != null:
			start_screen.visible = false
		sfx.stop_all()
		get_tree().paused = false
		get_tree().reload_current_scene.call_deferred()
	if transition != null and TransitionScript.on() and not transition.is_covering():
		transition.close_then("dissolve", TransitionScript.NO_AT, TransitionScript.DISSOLVE_SECONDS, finish)
		return
	finish.call()


## Before the keep: only the Keep button. After: every button but the keeps.
func _update_keep_buttons() -> void:
	var keep_id: String = territory.keep_type().get("id", "")
	var ids: Array = toolbar.type_ids()
	if territory.has_keep():
		toolbar.set_hidden(ids.filter(func(i): return catalog.get_type(i).get("keep", false)))
	else:
		toolbar.set_hidden(ids.filter(func(i): return i != keep_id))


## Soldiers in the city AND in its dungeons count for population and food.
func _on_soldiers_changed(_count: int, i = -1) -> void:
	var t := _town_at(i)
	var all: Array = t.all_soldiers()
	t.economy.soldiers = all.size()
	if t != town:
		return
	hud.refresh_flags()
	_refresh_stock()


## HUD Dungeon/Town button: the dungeons of the city on screen.
func toggle_dungeon_view() -> void:
	dungeons.toggle_view()


# --- Map growth -------------------------------------------------------------------

## The home land grew (map_growth.gd): the camera may scroll over all of it.
## (In a dungeon view the camera follows the dungeon; dungeons.gd sets the
## town's limits again on the way back.)
func _on_land_grown(_old: Rect2i, _new: Rect2i) -> void:
	if dungeons == null or dungeons.viewing == "":
		set_camera_to_town()


## Camera limits = the home land (it may start left of / above (0, 0) once grown).
func set_camera_to_town() -> void:
	camera.setup(Vector2i(model.width, model.height) * GridViewScript.TILE, camera.view_size, map_margin,
		model.origin * GridViewScript.TILE)


## Screen row where the map ends: 208 on a desktop (the toolbar strip is below),
## 256 in the portrait phone layout (the deck is below). Everything that used to
## say "view height - STRIP" asks this instead.
func map_bottom() -> int:
	return camera.view_size.y - camera.bottom_margin


## Wheel / pinch zoom must not fire over UI (camera_rig.gd asks this): the
## toolbar, the stock bar and HUD, the panels, the deck, the pause menu.
func _over_ui_for_zoom(p: Vector2) -> bool:
	if is_instance_valid(menu) and menu.is_open():
		return true
	if dungeons and dungeons.viewing != "":
		var w = dungeons.worlds.get(dungeons.viewing)
		return w != null and w.view.over_ui(p)
	return view != null and view.over_ui(p)


## Dusk B-uiclear: the screen rects the map wants to keep clear of the HUD panels:
## every selected / inspected unit, the armed building tool's hover cell, and the
## pointer of an active drag (flag drag, tool drag, pan). HudFade steps a panel
## aside (35%, clicks through) while one of these is under or within 12 px of it.
func _hud_avoid_rects() -> Array:
	var out: Array = []
	if view == null or camera == null or army == null:
		return out
	var z: float = camera.zoom_factor()
	var cam_px := Vector2(camera.cam)
	var unit_rect := func(world_center: Vector2) -> Rect2:
		var s: Vector2 = (world_center - cam_px) * z
		return Rect2(s - Vector2(8, 8) * z, Vector2(16, 16) * z)
	for u in army.selected_units():
		if u.has("pos"):
			out.append(unit_rect.call(u.pos))
	if town != null and town.get("wolf") != null and town.wolf.selected:
		var wu: Dictionary = town.wolf.unit()
		if not wu.is_empty() and wu.has("pos"):
			out.append(unit_rect.call(wu.pos))
	var ins = view.inspect
	if ins != null and ins.is_active():
		match str(ins.kind):
			"unit", "wolf":
				var iu: Dictionary = army.get_unit(int(ins.uid))
				if not iu.is_empty() and iu.has("pos"):
					out.append(unit_rect.call(iu.pos))
			"villager":
				var wk = ins.get("_walker")
				if wk is Dictionary and wk.has("pos"):
					out.append(unit_rect.call(wk.pos))
				var car = ins.get("_carrier")
				if car is Dictionary and car.has("pos"):
					out.append(unit_rect.call(car.pos))
	# the armed building tool's hover cell (a demolish box, a building ghost)
	if view.has_tool() and view.hover_cell != GridModel.NO_TILE:
		var sz := Vector2i(1, 1)
		if not view.selected_type.is_empty():
			var s = view.selected_type.get("size", Vector2i(1, 1))
			if s is Vector2i:
				sz = s
		var a: Vector2 = (Vector2(view.hover_cell * 16) - cam_px) * z
		out.append(Rect2(a, Vector2(sz * 16) * z))
	# an active drag: its pointer (flag drag, tool drag, pan; mouse or two fingers)
	var dragging: bool = view.active_drag() or camera.is_dragging() or (touch != null and touch.is_panning())
	if dragging:
		var mp: Vector2 = Vector2.INF
		if touch != null and touch.is_panning():
			mp = touch._centroid() if touch.has_method("_centroid") else Vector2.INF
		if mp == Vector2.INF and hud_fade != null:
			mp = hud_fade.event_mouse()
			if mp == Vector2.INF:
				mp = hud_fade.mouse_pos()
		if mp != Vector2.INF:
			out.append(Rect2(mp, Vector2.ONE))
	return out


## The camera zoomed (wheel / pinch): it is a view setting, so it goes in
## settings.cfg, never in the save file.
func _on_zoom_changed(z: float) -> void:
	settings.zoom = z
	settings.save()


## The portrait phone layout changed (phone_canvas.gd; `plan` is a PhoneLayout.plan
## result): the canvas is 256 x plan.height and the rows under the map are the deck.
## Off (a desktop, a tablet, a phone turned sideways): the old 256 x 256 canvas with
## the 48 px toolbar strip. The camera, the clicks and the map's bottom edge follow.
func apply_phone_layout(plan: Dictionary) -> void:
	phone_view = Vector2i(PhoneLayoutScript.BASE, int(plan.height))
	map_margin = int(plan.deck) if plan.on else STRIP
	phone_plan = plan
	if window_switch != null:
		window_switch.phone_on = bool(plan.on)   # stage 4: the phone keeps its own rule
	if menu != null:
		menu.set_phone(bool(plan.on))
	if camera == null:
		return   # _ready has not built the camera yet: it starts from these values
	camera.set_view(phone_view, map_margin)
	_place_deck_shield()
	if hud != null:
		hud.set_phone(bool(plan.on))
	phone_deck.apply_plan(plan)
	if start_screen != null:
		start_screen.apply_plan(plan)   # the page's buttons follow the phone layout
	sync_toolbar()
	_show_selection_status()   # the words follow the layout ("Tap a building" / "1-9 build")


## Full screen stage 1 (docs/FULLSCREEN_PLAN.md): the game's canvas is `canvas`
## game px - a landscape canvas from WindowMode.plan - and the map area follows:
## the window's content scale, the camera's view (the 48 px toolbar strip stays at
## the bottom) and the map's bottom edge (`map_bottom`). apply_canvas(Vector2i(256, 256)) is
## today's game, number for number. The portrait phone layout keeps its own rule
## (apply_phone_layout); nothing calls this yet (stage 4 adds the switch).
func apply_canvas(canvas: Vector2i) -> void:
	var c := Vector2i(maxi(canvas.x, WindowMode.BASE), maxi(canvas.y, WindowMode.BASE))
	_canvas = c
	get_window().content_scale_size = c
	map_margin = STRIP
	if camera == null:
		return   # _ready has not built the camera yet: it starts from these values
	camera.set_view(c, map_margin)
	_place_deck_shield()
	canvas_changed.emit(c)


## The game's canvas in game pixels: what apply_canvas() set, or today's corner
## game (256 x 256) when none was (anything a player can reach: stage 4).
func canvas_size() -> Vector2i:
	return _canvas


## The toolbar shows when the player wants it and the portrait deck is not there instead.
func sync_toolbar() -> void:
	toolbar.visible = toolbar_shown and not phone_deck.visible


## The shield over the deck and the views' selection-box limit follow the layout.
func _place_deck_shield() -> void:
	var portrait := phone_view.y > PhoneLayoutScript.BASE
	deck_shield.visible = portrait
	deck_shield.position = Vector2(0, PhoneLayoutScript.BASE)
	deck_shield.size = Vector2(PhoneLayoutScript.BASE, maxi(phone_view.y - PhoneLayoutScript.BASE, 0))
	var limit := float(map_bottom()) if portrait else INF
	for t in towns:
		t.view.map_bottom = limit
		if t.dungeons:
			for w in t.dungeons.worlds.values():
				w.view.map_bottom = limit


## Village UI that must stop map clicks: every city's view and dungeon worlds
## (their blocker lists are copies, made when the city/world was made).
func add_ui_blocker(c: Control) -> void:
	for t in towns:
		if not t.view.ui_blockers.has(c):
			t.view.ui_blockers.append(c)
		if t.dungeons:
			for w in t.dungeons.worlds.values():
				if not w.view.ui_blockers.has(c):
					w.view.ui_blockers.append(c)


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
	if village:
		village.shop.refresh()   # Stone Walls unlocks its walls and gate
		for i in towns.size():
			village.impress_event(i, "tech")


## A rock / crate / barrel / door was broken (map_objects.gd).
func _on_object_broken(obj: Dictionary, paid: Dictionary, i = -1) -> void:
	var t := _town_at(i)
	var nm: String = t.map_objects.defs.get(obj.type, {}).get("name", obj.type)
	var got := economy.amounts_text(paid) if not paid.is_empty() else ""
	t.notify("%s broken!%s" % [nm, "" if got == "" or got == "free" else " +" + got], MESSAGE_SECONDS)


func _on_cave_cleared(cave: Dictionary, paid: Dictionary, i = -1) -> void:
	var t := _town_at(i)
	var got := economy.amounts_text(paid)
	var all_paid := true
	for r in cave.reward:
		if int(paid.get(r, 0)) < int(cave.reward[r]):
			all_paid = false
	var text := "%s cleared! +%s%s" % [cave.name, got, "" if all_paid else " (store full)"]
	t.notify(text, NEWS_SECONDS)
	if growth and t == towns[0]:
		growth.on_cave_cleared("%s cleared!" % cave.name)   # the last one: the land grows (village mode)


## The kind of flag a pull out of building `id` makes: the one kind its type
## trains (Barracks -> Shieldmen, Archery Range -> Archers). The building decides,
## never the last order given there.
func _flag_kind(id: int) -> String:
	var info := model.get_building(id)
	if info.is_empty():
		return "melee"
	var trains: Array = catalog.get_type(str(info.type)).get("trains", [])
	return str(trains[0]) if trains.size() > 0 else "melee"


## A corner flag pressed: the first click selects that army, a second click on
## the flag already selected moves the camera to it (Black & White 2 style).
func press_flag(id: int) -> void:
	if id == 0 or armies.flag_of(id).is_empty():
		return
	# A second click on the flag whose army is selected and marked on screen
	# moves the camera; anything else selects it (and re-marks it, e.g. after
	# its soldiers were re-adopted coming out of a dungeon).
	var view_army: Node2D = active_army()
	var here: Array = armies.units_in(view_army, id)
	if armies.selected_id == id and not here.is_empty() and view_army.selected_units().size() == here.size():
		jump_to_flag(id)
		return
	armies.select(id)
	if armies.selected_id == id:
		armies.refresh_selection()
	toolbar.deselect()
	close_barracks()


## A second left press on a WORLD flag (grid_view.flag_pressed): the camera goes
## to its army, like the corner flag. The flag's soldiers must be on the army view
## (inside a dungeon the town flag has nothing to show), otherwise it only stays
## selected.
func press_world_flag(id: int) -> void:
	if id == 0 or armies.flag_of(id).is_empty():
		return
	armies.select(id)
	if not armies.units_in(active_army(), id).is_empty():
		jump_to_flag(id)


## Bring the view to flag `id`: the town flag, or its army inside the dungeon
## on screen.
func jump_to_flag(id: int) -> void:
	var f: Dictionary = armies.flag_of(id)
	if f.is_empty():
		return
	if dungeons and dungeons.viewing != "":
		var list: Array = armies.units_in(dungeons.active_army(), id)
		if not list.is_empty():
			var sum := Vector2.ZERO
			for u in list:
				sum += u.pos
			camera.ease_to(sum / float(list.size()))   # D3: eases over 0.25 s
		return
	camera.ease_to(armies.center_of(f.tile))   # D3: eases over 0.25 s


## Q / E (and the old corner buttons): the next ARMY of that kind.
func select_army(kind: String) -> void:
	if dungeons and dungeons.viewing != "":
		var k: int = active_army().select_kind(kind)
		if k == 0:
			show_message("No %s soldiers in this dungeon" % kind)
		return
	toolbar.deselect()
	close_barracks()
	var id: int = armies.cycle(kind)
	if id == 0:
		show_message("No %s army yet: pull a flag out of %s" % [armies.label(kind), armies.trained_at(kind)])


func _on_building_clicked(id: int) -> void:
	armies.clear_selection()
	if town.wolf != null and str(model.get_building(id).type) == str(town.wolf.cfg.get("den", "wolf_den")):
		close_barracks()
		research_panel.close()
		if den_panel.is_open() and den_panel.den == id:
			den_panel.close()
		else:
			if village:
				village.close_people()
			den_panel.open(town.wolf, id)
		return
	den_panel.close()
	if model.get_building(id).type == research.building_type:
		close_barracks()
		if research_panel.is_open():
			research_panel.close()
		else:
			if village:
				village.close_people()
			research_panel.open()
		return
	if barracks.is_barracks(id):
		open_barracks_row(id)
	else:
		close_barracks()
		show_message(economy.building_status(id))
		# Stage C2: the phone layout's info box shows a tapped site's lines
		# (the status line has them joined on one line).
		peek_site = id if town.construction != null and town.construction.is_site(id) else 0


## A military building has no train row and no queue panel: the roof flag is the
## one way to get soldiers. Opening the building arms that flag and says how
## many it can hand over right now; dragging the flag off the roof orders them
## (up to Armies.MAX_ARMY in one army).
func open_barracks_row(id: int) -> void:
	open_barracks = id
	toolbar.hide_train()
	toolbar.set_queue_text("")
	var kind := "melee"
	var trains: Array = catalog.get_type(str(model.get_building(id).type)).get("trains", [])
	if not trains.is_empty():
		kind = str(trains[0])
	var cap: int = barracks.accept_cap(id, kind)
	if view:
		view.armed_building = id
		view.queue_redraw()
	if sfx != null:
		sfx.play("click" if cap > 0 else "blocked")
	# The click's answer: with a queue the building says what it is training;
	# when nothing more can be pulled the limit's reason comes first (and the
	# queue after it). An empty queue keeps today's recruit hint word for word.
	var msg := ""
	if not barracks.queue_of(id).is_empty():
		msg = barracks.status_text(id)
		if cap <= 0:
			msg = barracks.cap_reason(id, kind) + "  " + msg
	else:
		msg = flag_hint(id, kind, cap)
	show_message(msg, MESSAGE_SECONDS)


## "<Name>: drag its roof flag to recruit up to N" (or the cap's own reason).
func flag_hint(id: int, kind: String, cap: int) -> String:
	if cap <= 0:
		return barracks.cap_reason(id, kind)
	var nm: String = str(catalog.get_type(str(model.get_building(id).type)).get("name", "Barracks"))
	var unit := "Shieldman" if kind == "melee" else "Archer"
	if cap != 1:
		unit = "Shieldmen" if kind == "melee" else "Archers"
	return "%s: drag its roof flag to recruit up to %d %s" % [nm, cap, unit]


func close_barracks() -> void:
	if view:
		view.disarm()   # the next click on the building arms it again (opens the panel)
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
		pick_building(k - KEY_1)
		return
	match k:
		KEY_TAB:
			toolbar_shown = not toolbar_shown
			sync_toolbar()
			if not in_dungeon:
				view.clear_hover()
		KEY_X:
			pick_demolish()
		KEY_Q:
			select_army("melee")
		KEY_E:
			select_army("ranged")
		KEY_M:
			hud.toggle_minimap()
		KEY_T:
			dungeons.toggle_view()
		KEY_B:
			if village:
				village.toggle_shop()
		KEY_J:
			if village:
				village.toggle_quests()
		KEY_V:
			if village:
				village.toggle_people()
		KEY_G:
			if village:
				village.give_jobs()
		KEY_L:
			if in_dungeon:
				dungeons.leave_selected()
		KEY_ESCAPE:
			_on_escape(in_dungeon)
			get_viewport().set_input_as_handled()
		KEY_F11:
			if window_switch != null:
				window_switch.toggle_full()   # Corner / Window <-> Full screen


## Building button `i` (keys 1-9, the portrait deck's grid): pick it, or say why not.
func pick_building(i: int) -> void:
	if view:
		view.disarm()   # a build tool is not an armed roof flag
	var in_dungeon: bool = dungeons and dungeons.viewing != ""
	if in_dungeon:
		show_message("Building is in the town: " + town_view_hint())
	elif village and toolbar.is_locked(i) and not toolbar.is_hidden(i):
		sfx.play("blocked")
		show_message("Locked: " + toolbar.lock_reason(toolbar.type_ids()[i]))
	elif not toolbar.select_index(i) and not territory.has_keep():
		show_message("Place your %s first" % territory.keep_type().get("name", "Keep"))


## X / the deck's Demolish button.
func pick_demolish() -> void:
	if view:
		view.disarm()
	if dungeons and dungeons.viewing != "":
		show_message("Building is in the town: " + town_view_hint())
	elif territory.has_keep():
		toolbar.toggle_demolish()


## Esc drops one thing at a time: the Research panel, the building tool, the
## Barracks row, the soldier selection (in a dungeon only the selection); with
## nothing left it opens the pause menu.
func _on_escape(in_dungeon: bool) -> void:
	if not drop_one(in_dungeon):
		open_menu()


## Drops the one thing Esc would drop; false when there was nothing to drop. The
## portrait deck's Cancel button calls it without the shop step (the deck has no
## closed shop) and never opens the menu.
func drop_one(in_dungeon: bool, with_shop := true) -> bool:
	if village and village.people_panel.is_open():
		village.people_panel.close()
	elif research_panel and research_panel.is_open():
		research_panel.close()
	elif den_panel and den_panel.is_open():
		den_panel.close()
	elif in_dungeon:
		if active_army().selected_units().is_empty():
			return false
		active_army().clear_selection()
	elif toolbar.has_selection():
		toolbar.deselect()
	elif toolbar.train_open() or open_barracks != GridModel.NO_BUILDING:
		close_barracks()   # a military building has no train row, but it is still open
	elif with_shop and village and toolbar.shop_open and territory.has_keep():
		toolbar.close_shop()
	elif town.wolf != null and town.wolf.selected:
		town.wolf.select(false)
	elif not army.selected_units().is_empty():
		armies.clear_selection()
	else:
		return false
	return true


## Opens the pause menu (Esc with nothing selected, or the menu button).
func open_menu() -> void:
	view.cancel_drag()
	if dungeons and dungeons.viewed_world():
		dungeons.viewed_world().view.cancel_drag()
	toolbar.hide_info()
	if camera:
		camera.release_all()
	menu.open()


## Menu Exit: a closing dissolve (and its exit_close tone), then save the
## settings and the save-on-quit badge, stop every sound, give the audio thread
## a moment to let go of them (keeps the log clean), then quit.
func exit_game() -> void:
	if _exiting:
		return
	_exiting = true
	var finish := func():
		if window_switch != null:
			window_switch.before_quit()   # Window mode keeps where the player left it
		settings.save()
		sfx.stop_all()
		if save_icon != null:
			save_icon.show_saved()   # the save on quit: badge + save_chime as the window closes
		# The timer's seconds are multiplied by the game speed too: ask for 0.15 real.
		await get_tree().create_timer(0.15 * Engine.time_scale).timeout
		quit_now.call()
	if transition != null and TransitionScript.on():
		transition.close_then("dissolve", TransitionScript.NO_AT, TransitionScript.EXIT_SECONDS, finish, "exit_close")
		return
	finish.call()


# --- Difficulty -----------------------------------------------------------------

## Enemy HP/damage multiplier from the Settings page (1.0 = Normal).
func difficulty_scale() -> float:
	return settings.difficulty / 100.0


## Settings slider: store it and rescale every enemy on every map right away.
func set_difficulty(pct: int) -> void:
	settings.difficulty = SettingsStore.clean_difficulty(pct)
	for t in towns:
		t.set_enemy_scale(difficulty_scale())


# --- Game speed -----------------------------------------------------------------

## Settings > Game speed: every game rule (towns' economy, carriers, walkers,
## trees, army, raids, dungeons, build/research timers) ticks with delta x
## Engine.time_scale, so they all speed up together. UI keeps real time
## (GameSpeed.real_delta). Pausing still freezes everything (get_tree().paused).
func set_speed(n: int) -> void:
	settings.speed = SettingsStore.clean_speed(n)
	Engine.time_scale = float(settings.speed)
	if stock_label:
		stock_label.set_speed(settings.speed)


# --- Portrait phone layout -------------------------------------------------------

## Settings > Phone layout: "auto" (the screen's shape decides, phone_layout.gd) or
## "off" (today's 256 x 256 square even on an upright phone). Takes effect at once:
## phone_canvas.gd plans again with the same page size. Nothing is saved here (the
## menu does that) and nothing goes into a save file.
func set_phone_layout(mode: String) -> void:
	settings.phone_layout = SettingsStore.clean_phone_layout(mode)
	if phone_canvas != null:
		phone_canvas.refresh()


# --- Day and night ---------------------------------------------------------------

## Settings > Day and night: show or hide the look at once (day_night.gd hides
## its layer and puts the town's HP bars back). Nothing is saved here (the menu
## does that) and the clock is not part of the settings file (the save holds it).
func set_day_night(on: bool) -> void:
	settings.day_night = on
	var was: float = ambience.clock() if ambience != null and ambience.enabled else -1.0
	if day_night != null:
		day_night.set_enabled(on)
	if was >= 0.0:
		ambience.set_clock(was)   # one day goes on: the clock that runs now takes the time over


## Settings > Ambience (ALIVE stage 4): the breeze, the sway and the living
## floor on or off at once (ambience.gd; off = the world as before).
func set_ambience(on: bool) -> void:
	settings.ambience = on
	if ambience != null:
		ambience.set_enabled(on)


# --- Save / Load ----------------------------------------------------------------

## Everything needed to continue this game (see save_game.gd for the file).
func collect_state() -> Dictionary:
	var s: Dictionary = towns[0].save_state()   # the home town stays at the top level
	s.merge({
		"stock": economy.resources.stock.duplicate(),
		"hud_visible": hud.visible, "toolbar_visible": toolbar_shown,
		"play_time": play_time, "research": research.save_state(),
	})
	if growth.level > 0:
		s["growth"] = growth.save_state()   # save version 8
	if village:
		s["quests"] = village.quests.save_state()
	if day_night != null and day_night.enabled:
		s["day_time"] = day_night.time   # stage D1: seconds into the cycle (optional key)
	var weather := get_node_or_null("Weather")
	if weather != null and weather.enabled:
		s["game_time"] = weather.time   # Dusk A-weather, save version 22: game seconds since the game began (optional key)
	if ruins != null:   # Dusk C-ruins, save version 23: the seed and each ruin's guards left
		var rs: Dictionary = ruins.save_state()
		s["ruin_seed"] = int(rs.seed)
		s["ruin_guards"] = rs.guards
	return s


## Share of the realm stock held by each storage building of city `i` (store_yards.gd), for its yard piles.
func yard_shares(i: int) -> Dictionary:
	return StoreYards.shares(towns).get(i, {})


## What the last load did to old 1x1 Storehouses (storehouse_upgrade.gd), all cities.
var storehouse_report := {"upgraded": 0, "legacy": 0}


func add_storehouse_report(r: Dictionary) -> void:
	storehouse_report.upgraded += int(r.get("upgraded", 0))
	storehouse_report.legacy += int(r.get("legacy", 0))


## "Loaded: 2 Storehouses grew to 4x4" (or "Loaded: 3 Storehouses stay small",
## or both, or "" when the load touched none).
func storehouse_note() -> String:
	var up := int(storehouse_report.upgraded)
	var small := int(storehouse_report.legacy)
	if up == 0 and small == 0:
		return ""
	if small == 0:
		return "Loaded: %s grew to 4x4" % _plural(up, "Storehouse")
	if up == 0:
		return "Loaded: %s %s small" % [_plural(small, "Storehouse"), "stays" if small == 1 else "stay"]
	return "Loaded: %d grew to 4x4, %d stay%s small" % [up, small, "s" if small == 1 else ""]


## "1 Storehouse" / "2 Storehouses".
static func _plural(n: int, word: String) -> String:
	return "%d %s%s" % [n, word, "" if n == 1 else "s"]


## Nearest free top-left for a `size` footprint to sit at: rings of 1..3 tiles
## around `origin`, same orientation (a save has no rotation). NO_ORIGIN when
## nothing fits. Rings keep a moved building as close to where it was saved.
func _free_origin_near(origin: Vector2i, size: Vector2i) -> Vector2i:
	for ring in range(1, 4):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var at := origin + Vector2i(dx, dy)
				if model.can_place(at, size):
					return at
	return NO_ORIGIN


## Rebuild a saved game into this (fresh) Main. Called at the end of _ready()
## after a Load reloaded the scene; tests call it the same way.
func apply_save(s: Dictionary) -> void:
	applying_save = true
	storehouse_report = {"upgraded": 0, "legacy": 0}
	if village:
		village.before_load()
	impacts.loading = true
	growth.load_state(s.get("growth", {}))   # the grown land first: buildings on it must fit
	var upgrade := {}
	if village and s.get("storehouse_upgrade", false):   # a save older than version 7: 1x1 Storehouses
		upgrade = StorehouseUpgrade.run(s.buildings, model, catalog, s.get("building_hp", {}))
	var no_room: Array[String] = []
	for b in s.buildings:
		var t := catalog.get_type(str(b.type))
		if t.is_empty():
			push_warning("save: unknown building type %s skipped" % b.type)
			continue
		var placed := model.place_with_id(int(b.id), str(b.type), b.origin, t.size)
		if placed == GridModel.NO_BUILDING:
			# A type that grew since the save (the 2x2 Storehouse) no longer covers
			# its old tiles. Keep it anyway: the nearest free spot first, then the
			# legacy 1x1 Storehouse on its own tile. Never drop a building silently.
			var at := _free_origin_near(b.origin, t.size)
			if at != NO_ORIGIN:
				placed = model.place_with_id(int(b.id), str(b.type), at, t.size)
			if placed != GridModel.NO_BUILDING and at != b.origin:
				push_warning("save: %s moved from %s to %s (its old tiles were taken)" % [b.type, b.origin, at])
		if placed == GridModel.NO_BUILDING and str(b.type) == "storehouse":
			var small := catalog.get_type("small_storehouse")
			if not small.is_empty() and model.can_place(b.origin, small.size):
				placed = model.place_with_id(int(b.id), "small_storehouse", b.origin, small.size)
				push_warning("save: Storehouse at %s became the legacy 1x1" % b.origin)
		if placed == GridModel.NO_BUILDING:
			push_warning("save: could not place %s at %s" % [b.type, b.origin])
			no_room.append(str(t.get("name", b.type)))
	model.set_next_id(int(s.next_building))
	if town.construction != null:   # save version 15: the building sites (after the buildings)
		town.construction.load_state(s.get("construction", []))
		# Save version 17: the player's builder count, before the jobs load (they
		# clamp the builder job to its slots); a version 16 save keeps the data's.
		var bw = s.get("builders_wanted", town.construction.builder_count())
		town.construction.set_wanted(int(bw) if (bw is int or bw is float) else town.construction.builder_count())
	impacts.loading = false
	research.load_state(s.get("research", {}))      # tech effects first (building max HP)
	building_hp.load_state(s.get("building_hp", {}))
	if town.construction != null:   # a hurt site keeps its HP (it has a new id now)
		town.construction.restore_hp(building_hp)
	for id in s.stock:
		if economy.resources.stock.has(id):
			economy.resources.stock[id] = float(s.stock[id])
	add_storehouse_report(upgrade)
	for r in upgrade.get("refund", {}):
		economy.resources.add(r, float(upgrade.refund[r]))   # the refund of the replaced 1x1 Storehouses
	economy.reserved = int(s.reserved)
	barracks.queues.clear()
	for id in s.queues:
		if barracks.is_barracks(int(id)):
			barracks.queues[int(id)] = Array(s.queues[id]).duplicate(true)
	raids.load_state(s.get("raids", {}))   # raider stats before the army loads raiders
	army.load_state(s.army)
	town.wolf.load_state(s.get("wolf", {}))   # save version 18; older saves: no wolf, no wait
	armies.load_state(s.get("flags", {}))
	map_objects.load_state(s.get("objects", []))
	caves.load_state(s.caves)
	camera.set_cam(s.camera)
	dungeons.load_state(s.dungeons)
	armies.split_oversized()   # an old army of 20 becomes armies of 10 (soldiers in dungeons too)
	set_difficulty(settings.difficulty)   # saved enemies follow today's slider
	hud.visible = bool(s.get("hud_visible", true))
	toolbar_shown = bool(s.get("toolbar_visible", true))
	sync_toolbar()
	play_time = float(s.get("play_time", 0.0))
	if day_night != null:
		day_night.load_time(s.get("day_time", 0.0))   # stage D1: a save without it starts at the day's beginning
	var weather := get_node_or_null("Weather")
	if weather != null:
		weather.load_time(s.get("game_time", 0.0))   # Dusk A-weather, save version 22: a save without it starts at 0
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
	_message_urgent = false
	_held_ready = ""
	_show_selection_status()
	if village:
		village.after_load(s)
	if ruins != null:   # Dusk C-ruins, save version 23: after the camps' base map and the trees are back
		ruins.load_state(s.get("ruin_seed", null), s.get("ruin_guards", []))
	if torches != null:   # Dusk C-torches: after the ruin seed and the buildings are back
		torches.sync(true)
	# Settlements are gone (save version 8): an older save's are not loaded.
	var gone: int = s.get("settlements", []).size() if s.get("settlements", []) is Array else 0
	growth.after_load("Settlements are gone." if gone > 0 else "")   # grows now if every cave is cleared
	if not no_room.is_empty():
		show_message("%s could not be placed" % ", ".join(no_room))   # after the load: last message wins
	applying_save = false


## Save to slot MANUAL or AUTO. Returns "" on success, else the reason.
## Dusk A-ui: every successful save shows the save badge and plays save_chime.
func save_game(slot: String) -> String:
	var why := SaveGame.write(SaveGame.path_for(slot), collect_state(), play_time)
	if why == "" and save_icon != null:
		save_icon.show_saved()
	return why


## Load slot MANUAL or AUTO: the file is checked first (a bad file leaves this
## game untouched and returns the reason); then the scene reloads and the new
## Main applies it. Returns "" when the load is under way.
## Dusk A-ui: a good save plays a closing dissolve first, then the reloaded
## game opens with an iris on its Keep (or the camera centre).
func load_game(slot: String) -> String:
	var r: Dictionary = SaveGame.read(SaveGame.path_for(slot))
	if not r.ok:
		return r.error
	if get_tree().current_scene != self:
		return "Can't load here"
	var finish := func():
		StartScreenScript.started_session = true   # a Load never shows the launch page
		SaveGame.pending = {"state": r.state, "scale": window_scale,
			"label": "Loaded %s (%s)" % ["autosave" if slot == SaveGame.AUTO else "save", _short_time(r.saved_at)]}
		if transition != null and TransitionScript.on():
			TransitionScript.pending_in = {"kind": "iris", "seconds": TransitionScript.IRIS_SECONDS}
		if start_screen != null:
			start_screen.visible = false
		sfx.stop_all()
		get_tree().paused = false
		get_tree().reload_current_scene.call_deferred()
	if transition != null and TransitionScript.on() and not transition.is_covering():
		transition.close_then("dissolve", TransitionScript.NO_AT, TransitionScript.DISSOLVE_SECONDS, finish)
		return ""
	finish.call()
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


## Stage 4: a boot in Window / Full screen mode. One frame in, so the start
## screen, the menu and every bar exist; a Load keeps the mode the same way.
func _boot_mode() -> void:
	await get_tree().process_frame
	if window_switch != null and not phone_deck_owns_canvas():
		window_switch.set_mode(settings.mode)


## True while the portrait phone layout owns the canvas (the switch stays out).
func phone_deck_owns_canvas() -> bool:
	return bool(phone_plan.get("on", false))


## Esc > Settings > Window: Corner / Window / Full screen (Normal / Full screen
## in a browser). The switch changes the window and the canvas and saves it.
func set_window_mode(m: String) -> void:
	if window_switch == null:
		return
	window_switch.set_mode(m)
	if window_switch.mode == "corner":
		window_scale = window_switch.corner_scale
	if menu != null:
		menu.show_mode()
		menu.refresh_sizes()


## Esc > Settings > Size in Window / Full screen: 0 = auto, else the pixel size.
func set_pixel_size(pixel: int) -> void:
	settings.pixel = SettingsStore.clean_pixel(pixel)
	settings.save()
	if window_switch != null:
		window_switch.replan()


## Resize the window to 256 x scale (clamped to what fits the screen). It goes
## to the bottom-right corner, or, once the player has dragged it somewhere,
## keeps that top-left (moved back fully on screen). Returns the scale used.
func set_window_scale(scale: int) -> int:
	window_scale = WindowSizer.apply(get_window(), scale, settings.window_pos)
	if WindowSizer.valid_pos(settings.window_pos) and WindowDragScript.can_move():
		settings.window_pos = get_window().position   # clamped: remember where it really is
	return window_scale


## The grip drag ended at `pos` (already kept on screen): remember it. In Window
## mode the same grip moves the Window, whose own rect is kept instead (Corner's
## saved spot is left alone, so going back to it restores it exactly).
func _on_window_moved(pos: Vector2i) -> void:
	if window_switch != null and window_switch.mode == "window":
		window_switch.remember_rect()
		return
	settings.window_pos = pos
	settings.save()


## Esc > Settings > Window [Reset]: back to the bottom-right corner, forget
## the dragged position. Only shown (and only does anything) in Corner.
func reset_window_position() -> void:
	if window_switch != null and window_switch.mode != "corner":
		return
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
	_message_urgent = false
	_held_ready = ""
	_show_selection_status()


func _on_demolish_toggled(on: bool) -> void:
	view.set_demolish(on)
	if on:
		_message_left = 0.0
		_message_urgent = false
		_held_ready = ""
	_show_selection_status()


## A finger, not a mouse or a keyboard: the portrait deck is on screen, or the
## screen is a touch screen. Only the words follow this; the input rules stay.
func touch_ui() -> bool:
	return touch_mode or (phone_deck != null and phone_deck.active)


## "Town view" is the T key on a desktop and the deck's Town button on a phone.
func town_view_hint() -> String:
	return "tap Town" if touch_ui() else "T for town view"


func _show_selection_status() -> void:
	if toolbar == null or _message_left > 0.0:
		return
	peek_site = 0   # the tapped site's message is over
	if dungeons and dungeons.viewing != "":
		toolbar.set_status(dungeons.status_text())
		return
	if not territory.has_keep():
		var kn: String = territory.keep_type().get("name", "Keep")
		toolbar.set_status(("Place your %s (free). 2 fingers scroll." if touch_ui()
			else "Place your %s (free). Arrows/WASD scroll.") % kn)
	elif view.demolish:
		toolbar.set_status("Demolish: tap buildings (half refund)" if touch_ui()
			else "Demolish: click buildings (half refund)")
	elif not _selected.is_empty():
		toolbar.set_status(economy.type_summary(_selected))
	elif town.wolf != null and town.wolf.selected:
		toolbar.set_status("Wolf: hold a tree, rock, foe, site or ground" if touch_ui()
			else "Wolf: right click a target or the ground")
	elif armies.selected_id != 0:
		var f: Dictionary = armies.selected()
		var here: int = army.selected_units().size()
		if here == 0:
			toolbar.set_status("%s %d: in a dungeon, %s" % [armies.label(str(f.kind)), armies.count_of(armies.selected_id),
				"tap Town" if touch_ui() else "T to view"])
		else:
			var line := ("%s %d: hold to move; 2-finger hold queues waypoint" if touch_ui()
				else "%s %d: right click moves; Shift + right click queues waypoint") % [armies.label(str(f.kind)), here]
			toolbar.set_status(line)
	else:
		toolbar.set_status("Tap a building, then the map" if touch_ui()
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
