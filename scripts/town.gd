extends RefCounted
## The city: its map, buildings, economy, army, caves, map objects, Barracks,
## dungeons and raids. main.gd makes one (index 0; Settlements are gone, the
## map grows instead: map_growth.gd calls apply_land()). main.gd keeps aliases
## (main.model, main.army, ...) that point at it; dungeons.gd and raids.gd use
## their own `town`.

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
const TreesScript := preload("res://scripts/trees.gd")
const TreeGen := preload("res://scripts/tree_gen.gd")
const VillageScript := preload("res://scripts/village.gd")
const ArmiesScript := preload("res://scripts/armies.gd")
const FlagsViewScript := preload("res://scripts/flags_view.gd")
const ConstructionScript := preload("res://scripts/construction.gd")
const WolfScript := preload("res://scripts/wolf.gd")

var main: Node                   ## main.gd
var parent: Node                 ## the node this city's nodes are children of
var index := 0                   ## always 0 (the one city)
var map_id := MapCatalog.DEFAULT_ID
var map_data: Dictionary = {}
var biome: Dictionary = {}
## Village mode: shop buildings this city has unlocked (shop.gd), id -> true.
var shop_unlocked: Dictionary = {}
var viewed := true               ## always: the one city is the one on screen

var catalog: BuildingCatalog
var model: GridModel
var economy: Economy
var territory: Territory
var building_hp: RefCounted      ## building_hp.gd
var army: Node2D                 ## army.gd
var armies: Armies               ## armies.gd: the flags (save version 13)
var caves: Node2D                ## caves.gd
var map_objects: Node2D          ## map_objects.gd
var trees: Node2D = null         ## trees.gd (village mode only)
var barracks: Barracks
var view: Node2D                 ## grid_view.gd
var impacts: Node2D              ## impacts.gd
var flags_view: Node2D           ## flags_view.gd: the world flags (armies.gd)
var dungeons: Node               ## dungeons.gd
var raids: Node                  ## raids.gd
var camps: Node2D = null         ## camps.gd (village mode only)
var impress: Impress = null      ## impress.gd (village mode only)
var desires: Desires = null      ## desires.gd (village mode only)
var banner: Node2D = null        ## desire_banner.gd: the flag beside the Keep (village mode only)
## construction.gd (stage C1): placements become building sites (null when
## construction is off, which is every older suite and sim).
var construction: RefCounted = null
var wolf: RefCounted = null        ## wolf.gd: the Wolf Den's wolf (ALIVE stage 7)


## Builds the city on map `p_map_id` (unknown = Meadow). Nodes go under
## `p_parent` in the order main.gd always used: view (caves, objects), army,
## impacts.
func build(p_main: Node, p_parent: Node, p_index: int, p_map_id: String, p_catalog: BuildingCatalog,
		enemy_scale := 1.0) -> void:
	main = p_main
	parent = p_parent
	index = p_index
	catalog = p_catalog
	model = GridModelScript.new(catalog.grid_size.x, catalog.grid_size.y)
	load_map(p_map_id)
	economy = EconomyScript.new(model, catalog)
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
	if impress != null:
		impress.foreign = territory.is_foreign   # camp land is not the player's
	building_hp = BuildingHpScript.new(model, catalog)
	if ConstructionScript.on():   # stage C1: a placement first stands as a site
		construction = ConstructionScript.new()
		construction.setup(model, catalog)
		economy.construction = construction
		building_hp.max_hook = construction.max_hp_for   # a site's HP is its target's, scaled
		if economy.jobs != null:   # stage C2: the builder job's slots come from construction
			economy.jobs.builder_slots_fn = construction.builder_slots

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
	armies = ArmiesScript.new()
	armies.setup(army, model)
	map_objects.spawn_units(army, economy)
	caves.register_leashes()
	territory.caves = caves.keep_rules()
	territory.keep_clearance = caves.keep_clearance
	economy.unit_blocker = army.blocks_cells
	army.building_hp = building_hp
	barracks = Barracks.new(model, catalog, economy, army)
	barracks.armies = armies

	view = GridViewScript.new()
	view.setup(model, catalog, str(biome.get("ground", "")))
	view.economy = economy
	view.territory = territory
	view.army = army
	view.armies = armies
	view.barracks = barracks
	armies.changed.connect(view.queue_redraw)   # the roof flags follow the flags
	view.building_hp = building_hp
	view.construction = construction   # stage C1: sites draw as dirt pads + a bar
	view.yard_shares = main.yard_shares.bind(index)   # piles in the 4x4 Storehouse yards (village mode)
	view.add_child(caves)
	view.add_child(map_objects)
	if VillageScript.on() and TreesScript.on():
		trees = TreesScript.new()
		view.add_child(trees)
		trees.setup(model, catalog)
		trees.economy = economy
		trees.jobs = economy.jobs
		trees.army = army
		trees.town = self                    # tree_gen's cave / camp / raid keep-out for planted saplings
		trees.map_id = map_id                # the planting RNG seed
		trees.walkers = view.walkers         # saplings keep clear of the villagers' walks (path grid)
		trees.carriers = view.carriers       # ...and never block a carrier's way to a Storehouse (null in the plain game)
		economy.source_check = trees.has_source   # a Woodcutter needs a tree within tree_radius
		economy.source_need_text = trees.need_text
		economy.source_revision = trees.get_revision   # is_active() keeps its cache until tree tiles change
		if SaveGame.pending.is_empty():   # a new game: trees now; a load: the migration adds them after the buildings
			trees.generate(TreeGen.base_tiles(self, trees.cfg))
	if economy.jobs:   # one walker per filled slot, re-planned when the jobs change
		view.walkers.jobs = economy.jobs
		view.walkers.replan()
		economy.jobs.changed.connect(view.walkers.replan)
	if view.carriers:   # village mode: items on the way to the Storehouse
		view.carriers.economy = economy
	if view.builders != null:   # stage C2: the builder carries the sites' materials
		view.builders.economy = economy
		view.builders.construction = construction   # null when construction is off
		if construction != null:
			construction.builder = view.builders
	parent.add_child(view)
	parent.add_child(army)
	# The flags draw above the soldiers (the count above a flag must stay
	# readable), so they live under the army node.
	flags_view = FlagsViewScript.new()
	army.add_child(flags_view)
	flags_view.setup(armies, army)
	view.flags = flags_view
	view.flag_kind_for = main._flag_kind
	view.flag_pressed = main.press_world_flag
	impacts = ImpactsScript.new()
	parent.add_child(impacts)     # drawn above the units
	impacts.setup(main.sfx, army, caves, model, barracks, view)
	view.impacts = impacts   # a site's block lands with dust and a tok
	if view.builders != null:
		view.builders.impacts = impacts   # the builder's build dust
		view.builders.delivered.connect(_on_load_delivered)   # ALIVE stage 3: a puff per load
	building_hp.damaged.connect(impacts.on_building_hit)
	building_hp.damaged.connect(view.queue_redraw.unbind(3))
	wolf = WolfScript.new()   # ALIVE stage 7: a Wolf Den calls the wolf
	wolf.setup(self)
	view.wolf = wolf   # a click picks it, a right click orders it (grid_view.gd)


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
	notify("A villager left: %s" % why.get(reason, reason), main.NEWS_SECONDS, main.PRIO_URGENT)


## Map `id` (data/maps/<id>.json): lakes ("water") and obstacles ("rock")
## become terrain; caves are added by caves.gd. Unknown id = Meadow.
func load_map(id: String) -> void:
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


## Map growth (map_growth.gd): put one step of new land down. `step`:
## {bounds: [x, y, w, h], water / rock: [[x, y, w, h]...], objects: [{type,
## tile}], caves: [map cave entries + "mult"]}. The land grows, its terrain,
## objects and caves go down quietly, then every grid hears the new bounds once
## (army, walkers, influence, terrain, minimap, camera). `loading`: a save is
## being rebuilt. Returns {"old": the land before, "caves": the new caves}.
func apply_land(step: Dictionary, _loading := false) -> Dictionary:
	var b: Array = step.bounds
	var old := model.grow_to(Rect2i(int(b[0]), int(b[1]), int(b[2]), int(b[3])))
	for key in [["water", "water"], ["rock", "rock"]]:
		for r in step.get(key[0], []):
			for y in range(int(r[1]), int(r[1]) + int(r[3])):
				for x in range(int(r[0]), int(r[0]) + int(r[2])):
					var c := Vector2i(x, y)
					if model.building_at(c) == GridModel.NO_BUILDING:   # never under a building
						model.set_terrain(c, key[1], true)
	map_objects.add_objects(step.get("objects", []))
	var added: Array = caves.add_caves(step.get("caves", []))
	model.finish_growth(old)
	caves.register_new_leashes(added)
	territory.caves = caves.keep_rules()
	view.queue_redraw()
	return {"old": old, "caves": added}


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
	if view.builders != null:   # stage C2: the builder walks, delivers and works
		view.builders.tick(delta)
	if construction != null:   # stage C1: sites build up (one place: advance())
		for built in construction.tick(delta):
			_on_site_finished(built)
	if view.carriers:   # real carrying: after the economy filled the buffers
		view.carriers.tick(delta)
	if desires:
		desires.tick(self, delta)
	if impress:
		impress.tick(delta, economy.jobs.pool, economy.jobs.mean_mood())
		impress.apply(economy.jobs, territory)
	if armies:
		armies.follow()
	barracks.tick(delta)
	building_hp.tick(delta)
	if trees:
		trees.tick(delta)
	if wolf:
		wolf.tick(delta)


## Status-line news from this city. `prio` is main.gd's message priority
## (1 = normal, as every caller before D4b).
func notify(text: String, seconds: float, prio: int = 1) -> void:
	main.show_message(text, seconds, prio)


## ALIVE stage 3: a builder delivered a load to site `id`: a small dust puff
## on the site's bottom edge (the materials landing).
func _on_load_delivered(id: int, _res: String, _amount: float) -> void:
	var info := model.get_building(id)
	if info.is_empty() or impacts == null:
		return
	var tile := float(GridViewScript.TILE)
	var r := Rect2(Vector2(info.origin) * tile, Vector2(info.size) * tile)
	impacts.spawn("puff", Vector2(r.get_center().x, r.end.y - 3))


## A building site became its building (construction.gd): dust where it went
## up and the news (the placement signals themselves have already fired).
func _on_site_finished(built: Dictionary) -> void:
	var info := model.get_building(int(built.get("id", 0)))
	if info.is_empty():
		return
	var tile := float(GridViewScript.TILE)
	var r := Rect2(Vector2(info.origin) * tile, Vector2(info.size) * tile)
	if impacts != null:
		impacts.spawn("builddust", r.get_center() + Vector2(0, r.size.y / 2.0 - 3))
	var nm := str(catalog.get_type(str(built.get("target", ""))).get("name", built.get("target", "")))
	notify("%s built!" % nm, main.MESSAGE_SECONDS)


## Enemy HP/damage multiplier for this city's army and every dungeon under it
## (a dungeon under a grown map's newer land: x that land's multiplier too).
func set_enemy_scale(k: float) -> void:
	army.set_enemy_scale(k)
	if dungeons:
		for id in dungeons.worlds:
			dungeons.worlds[id].army.set_enemy_scale(k * dungeons.cave_mult(str(id)))


## Soldiers in the city and in its dungeons.
func all_soldiers() -> Array:
	var all: Array = army.soldiers()
	if dungeons:
		all += dungeons.all_soldiers()
	return all


func all_caves_cleared() -> bool:
	return not caves.caves.is_empty() and caves.cleared_count() == caves.caves.size()


# --- Save games (the city's keys at the top level of the save) ---------------------

func save_state() -> Dictionary:
	var buildings := []
	var all := model.get_all_buildings()
	var ids := all.keys()
	ids.sort()
	for id in ids:
		if construction != null and construction.is_site_type(str(all[id].type)):
			continue   # a site is saved with its progress under "construction", not as a building
		buildings.append({"id": id, "type": all[id].type, "origin": all[id].origin})
	var queues := {}
	for id in barracks.queues:
		queues[id] = barracks.queues[id].duplicate(true)
	var out := {
		"map": map_id, "buildings": buildings, "next_building": model.next_id(),
		"reserved": economy.reserved, "queues": queues, "army": army.save_state(),
		"caves": caves.save_state(), "dungeons": dungeons.save_state(),
		"camera": dungeons.town_cam(),
		"building_hp": building_hp.save_state(), "raids": raids.save_state(),
		"objects": map_objects.save_state(),
		"flags": armies.save_state(),
		"wolf": wolf.save_state(),   # save version 18: the wolf's return wait (the wolf rides in "army")
	}.merged(_village_state())
	if construction != null:   # save version 15: the sites, with how far each got
		out["construction"] = construction.save_state(building_hp.state)
		out["builders_wanted"] = construction.wanted   # save version 17: the player's builder count
	return out


## ALIVE stage 2: the player's builder count (0..builders_max). The builder job's
## slots follow it at once: idle villagers become builders straight away (only
## the first may come from another job), extra builders go back to idle.
## Returns the count now in force (0 with construction off).
func set_builders_wanted(n: int) -> int:
	if construction == null:
		return 0
	var got: int = construction.set_wanted(n)
	if economy.jobs != null:
		economy.jobs.ensure_builder()
	if view.builders != null:
		view.builders.sync_crew()
	return got


## Village mode keys of this city (save version 4); {} without village mode.
func _village_state() -> Dictionary:
	var out := {}
	if camps != null and main.village != null:
		out = {"shop": main.village.shop.save_state(self), "camps": camps.save_state()}
	if economy.jobs != null:   # save version 6
		out["jobs"] = economy.jobs.save_state()
		out["impress"] = impress.save_state()
		out["desires"] = desires.save_state()
	if trees != null:   # save version 9
		out["trees"] = trees.save_state()
		out["tree_plant"] = trees.save_planting()   # version 11: the planting timers
	if view.carriers != null:   # save version 10: producer buffers and the carriers on their way
		out["carry"] = view.carriers.save_state()
	if view.builders != null:   # save version 16: a load the builder holds
		out["builder"] = view.builders.save_state()
		var rest: Array = view.builders.save_crew()
		if not rest.is_empty():   # save version 17: the other builders' loads
			out["builder_crew"] = rest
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
	if trees != null:
		if s.has("trees"):
			trees.load_state(s.trees)
			trees.load_planting(s.get("tree_plant", {}))
		else:
			trees.generate(TreeGen.all_tiles(self, trees.cfg, int((model.bounds.size.x - 48) / 24)))
	if view.carriers != null:   # last: its routes need the trees' blocked tiles; no "carry" (a version 9 save) = empty buffers
		view.carriers.load_state(s.get("carry", {}))
	if view.builders != null:   # save version 16: a load in the builder's hands (17: the crew's too)
		var rest = s.get("builder_crew", [])
		view.builders.load_state(s.get("builder", {}), rest if rest is Array else [])
