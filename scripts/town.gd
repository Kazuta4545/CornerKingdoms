extends RefCounted
## One city: its map, buildings, economy, army, caves, map objects, Barracks,
## dungeons and raids. main.gd makes one for the home town (index 0) and one
## per Settlement (settlements.gd). Every city keeps running; only the one on
## screen ("viewed") gets input, draws, and plays sounds.
##
## main.gd keeps aliases (main.model, main.army, ...) that point at the city
## on screen, so the code that reads them stays the same. Code that runs for
## a city that may be off screen (dungeons.gd, raids.gd) uses its own
## `town` instead.
##
## The stockpile is shared: a Settlement's Economy uses the home town's
## ResourceManager. Population, workers and influence stay per city.

const GridModelScript := preload("res://scripts/grid_model.gd")
const GridViewScript := preload("res://scripts/grid_view.gd")
const EconomyScript := preload("res://scripts/economy.gd")
const ArmyScript := preload("res://scripts/army.gd")
const CavesScript := preload("res://scripts/caves.gd")
const ImpactsScript := preload("res://scripts/impacts.gd")
const DungeonsScript := preload("res://scripts/dungeons.gd")
const BuildingHpScript := preload("res://scripts/building_hp.gd")
const RaidsScript := preload("res://scripts/raids.gd")
const MapObjectsScript := preload("res://scripts/map_objects.gd")
const VillageScript := preload("res://scripts/village.gd")

var main: Node                   ## main.gd
var parent: Node                 ## the node this city's nodes are children of
var index := 0                   ## 0 = home, 1.. = Settlement number
var map_id := MapCatalog.DEFAULT_ID
var map_data: Dictionary = {}
var biome: Dictionary = {}
var short_name := "Home"         ## prefix for news from a city off screen
var enemy_mult := 1.0            ## Settlement N: 1 + step x N (home 1.0)
## Village mode: shop buildings this city has unlocked (shop.gd), id -> true.
var shop_unlocked: Dictionary = {}
var viewed := true
var cam := Vector2i.ZERO         ## camera position remembered while off screen
var cam_known := false

var catalog: BuildingCatalog
var model: GridModel
var economy: Economy
var territory: Territory
var building_hp: RefCounted      ## building_hp.gd
var army: Node2D                 ## army.gd
var caves: Node2D                ## caves.gd
var map_objects: Node2D          ## map_objects.gd
var barracks: Barracks
var view: Node2D                 ## grid_view.gd
var impacts: Node2D              ## impacts.gd
var dungeons: Node               ## dungeons.gd
var raids: Node                  ## raids.gd
var camps: Node2D = null         ## camps.gd (village mode only)
var impress: Impress = null      ## impress.gd (village mode only)
var desires: Desires = null      ## desires.gd (village mode only)


## Builds the city on map `p_map_id` (unknown = Meadow). Nodes go under
## `p_parent` in the order main.gd always used: view (caves, objects), army,
## impacts. `shared` = the home town's ResourceManager (null for home).
func build(p_main: Node, p_parent: Node, p_index: int, p_map_id: String, p_catalog: BuildingCatalog,
		enemy_scale := 1.0, shared: ResourceManager = null) -> void:
	main = p_main
	parent = p_parent
	index = p_index
	catalog = p_catalog
	model = GridModelScript.new(catalog.grid_size.x, catalog.grid_size.y)
	load_map(p_map_id)
	economy = EconomyScript.new(model, catalog, shared)
	if VillageScript.on():   # village mode: a villager pool with jobs (jobs.gd)
		economy.jobs = Jobs.new(model, catalog)
		economy.jobs.arrived.connect(_on_villager_arrived)
		economy.jobs.left.connect(_on_villager_left)
		impress = Impress.new(model, catalog)
		economy.impress_lock = impress.building_lock
		impress.level_changed.connect(_on_impress_level)
		desires = Desires.new(economy.jobs.groups())
		desires.fulfilled.connect(_on_desire_fulfilled)
	territory = Territory.new(model, catalog)
	economy.territory = territory
	building_hp = BuildingHpScript.new(model, catalog)

	# Terrain first (lakes, caves), then everything that path-finds over it.
	army = ArmyScript.new()
	army.walls_enabled = true
	army.enemy_scale = enemy_scale
	map_objects = MapObjectsScript.new()
	map_objects.place_terrain(model, map_data.get("objects", []))
	caves = CavesScript.new()
	var start_camera: Array = map_data.get("start_camera_tile", [-1, -1])
	var start_tile := Vector2i(int(start_camera[0]), int(start_camera[1]))
	var keep_influence := float(territory.keep_type().get("influence", 8.0))
	caves.setup(model, army, economy, CavesScript.DEFAULT_PATH, map_data.get("caves", []),
		start_tile, keep_influence)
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
	view.yard_shares = main.yard_shares.bind(index)   # piles in the 4x4 Storehouse yards (village mode)
	view.add_child(caves)
	view.add_child(map_objects)
	if economy.jobs:   # one walker per filled slot, re-planned when the jobs change
		view.walkers.jobs = economy.jobs
		view.walkers.replan()
		economy.jobs.changed.connect(view.walkers.replan)
	if view.carriers:   # village mode: items on the way to the Storehouse
		view.carriers.economy = economy
	parent.add_child(view)
	parent.add_child(army)
	impacts = ImpactsScript.new()
	parent.add_child(impacts)     # drawn above the units
	impacts.setup(main.sfx, army, caves, model, barracks, view)
	building_hp.damaged.connect(impacts.on_building_hit)
	building_hp.damaged.connect(view.queue_redraw.unbind(3))


func _on_impress_level(level: int, up: bool) -> void:
	if not up:
		return
	var extra := ""
	var d := impress.level_data()
	if int(d.get("radius", 0)) > 0:
		extra = " +%d influence" % int(d.radius)
	notify("%s! Impressiveness %d%s" % [impress.level_name(), floori(impress.value()), extra], main.NEWS_SECONDS)
	if main.village:
		main.village.shop.refresh()


func _on_desire_fulfilled(id: String) -> void:
	impress.event("desire", economy.jobs.pool)
	notify("Villagers are glad: %s" % desires.def_of(id).get("name", id), main.MESSAGE_SECONDS)


func _on_villager_arrived() -> void:
	notify("A villager arrives (%d)" % economy.jobs.pool, main.MESSAGE_SECONDS)


func _on_villager_left(reason: String) -> void:
	var why := {"homeless": "no House room", "hungry": "no Food", "unhappy": "unhappy"}
	notify("A villager left: %s" % why.get(reason, reason), main.NEWS_SECONDS)


## Map `id` (data/maps/<id>.json): lakes ("water") and obstacles ("rock")
## become terrain; caves are added by caves.gd. Unknown id = Meadow.
func load_map(id: String) -> void:
	if not MapCatalog.exists(id):
		push_warning("map: unknown map %s, playing %s" % [id, MapCatalog.DEFAULT_ID])
		id = MapCatalog.DEFAULT_ID
	map_id = id
	map_data = MapCatalog.load_map(id)
	biome = MapCatalog.biome(str(map_data.get("biome", "meadow")))
	if index > 0:
		short_name = str(map_data.get("name", id)).split(" ")[0]
	for key in [["water", "water"], ["obstacles", "rock"]]:
		for r in map_data.get(key[0], []):
			for y in range(int(r[1]), int(r[1]) + int(r[3])):
				for x in range(int(r[0]), int(r[0]) + int(r[2])):
					model.set_terrain(Vector2i(x, y), key[1])
	print("map: %s (%s, %d caves)" % [map_data.get("name", id), biome.get("name", "?"),
		map_data.get("caves", []).size()])


## Dungeons and raids need main's HUD, so main calls this once the HUD exists.
func setup_late() -> void:
	dungeons = DungeonsScript.new()
	dungeons.town = self
	parent.add_child(dungeons)
	dungeons.setup(main)
	raids = RaidsScript.new()
	raids.town = self
	parent.add_child(raids)
	raids.setup(main)


## Economy, training and building HP for one frame (main._process calls this
## for every city, in the same order the single town always used).
func tick(delta: float) -> void:
	economy.tick(delta)
	if desires:
		desires.tick(self, delta)
	if impress:
		impress.tick(delta, economy.jobs.pool, economy.jobs.mean_mood())
		impress.apply(economy.jobs, territory)
	barracks.tick(delta)
	building_hp.tick(delta)


## Status-line news from this city: prefixed with its name when off screen.
func notify(text: String, seconds: float) -> void:
	main.show_message(text if viewed else "%s: %s" % [short_name, text], seconds)


## Show/hide this city: drawing, input, sounds, cosmetic animation. The
## simulation (army, caves, economy, raids, dungeons) keeps running.
func set_viewed(on: bool) -> void:
	viewed = on
	view.visible = on
	army.visible = on
	impacts.visible = on
	impacts.silent = not on
	if not on:
		impacts.shake_left = 0.0
	view.set_process_input(on)
	view.set_process_unhandled_input(on)
	view.set_process(on)
	if view.walkers:
		view.walkers.set_process(on)
	if view.carriers:
		view.carriers.set_process(on and not view.carriers.carriers.is_empty())
	if view.terrain:
		view.terrain.set_process(on)
	if dungeons:
		for w in dungeons.worlds.values():
			w.impacts.muted = true


## Enemy HP/damage multiplier for this city's army and every dungeon under it.
func set_enemy_scale(k: float) -> void:
	army.set_enemy_scale(k)
	if dungeons:
		for w in dungeons.worlds.values():
			w.army.set_enemy_scale(k)


## Soldiers in the city and in its dungeons.
func all_soldiers() -> Array:
	var all: Array = army.soldiers()
	if dungeons:
		all += dungeons.all_soldiers()
	return all


func all_caves_cleared() -> bool:
	return not caves.caves.is_empty() and caves.cleared_count() == caves.caves.size()


# --- Save games (one Settlement; the home town is saved at the top level) ----------

func save_state() -> Dictionary:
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
		"map": map_id, "buildings": buildings, "next_building": model.next_id(),
		"reserved": economy.reserved, "queues": queues, "army": army.save_state(),
		"caves": caves.save_state(), "dungeons": dungeons.save_state(),
		"camera": dungeons.town_cam() if viewed else cam,
		"building_hp": building_hp.save_state(), "raids": raids.save_state(),
		"objects": map_objects.save_state(),
	}.merged(_village_state())


## Village mode keys of this city (save version 4); {} without village mode.
func _village_state() -> Dictionary:
	var out := {}
	if camps != null and main.village != null:
		out = {"shop": main.village.shop.save_state(self), "camps": camps.save_state()}
	if economy.jobs != null:   # save version 6
		out["jobs"] = economy.jobs.save_state()
		out["impress"] = impress.save_state()
		out["desires"] = desires.save_state()
	return out


## Village mode (save version 6): the villager pool, impressiveness and moods
## of a saved city. `s` = that city's saved keys; without "jobs" (an older
## save) the pool is the old fixed workers and everything else starts neutral.
func load_village(s: Dictionary) -> void:
	if economy.jobs == null:
		return
	if s.has("jobs"):
		economy.jobs.load_state(s.jobs)
	else:
		economy.jobs.load_default()
	impress.load_state(s.get("impress", {}))
	desires.load_state(s.get("desires", {}))
	impress.apply(economy.jobs, territory)


## Rebuild a saved Settlement into this freshly built city (same order as
## main.apply_save for the home town). The dungeon view is not restored here.
func load_state(s: Dictionary) -> void:
	impacts.loading = true
	var upgrade := {}
	if main.village != null and s.get("storehouse_upgrade", false):   # older than save version 7
		upgrade = StorehouseUpgrade.run(s.buildings, model, catalog, s.get("building_hp", {}))
		main.add_storehouse_report(upgrade)
	for b in s.get("buildings", []):
		var t := catalog.get_type(str(b.type))
		if t.is_empty():
			push_warning("save: unknown building type %s skipped" % b.type)
			continue
		model.place_with_id(int(b.id), str(b.type), b.origin, t.size)
	model.set_next_id(int(s.get("next_building", model.next_id())))
	impacts.loading = false
	for r in upgrade.get("refund", {}):   # after the placing: the new 4x4s raise the realm cap
		economy.resources.add(r, float(upgrade.refund[r]))
	building_hp.load_state(s.get("building_hp", {}))
	economy.reserved = int(s.get("reserved", 0))
	barracks.queues.clear()
	var qs: Dictionary = s.get("queues", {})
	for id in qs:
		if barracks.is_barracks(int(id)):
			barracks.queues[int(id)] = Array(qs[id]).duplicate(true)
	raids.load_state(s.get("raids", {}))
	army.load_state(s.get("army", {}))
	map_objects.load_state(s.get("objects", []))
	caves.load_state(s.get("caves", []))
	var c = s.get("camera", null)
	if c is Vector2i:
		cam = c
		cam_known = true
	var d: Dictionary = Dictionary(s.get("dungeons", {})).duplicate(true)
	d.viewing = ""
	dungeons.load_state(d)
