extends Node2D
## One dungeon under a cleared cave: its own 24 x 20 tile map (GridModel),
## its own army (army.gd: path-finding, combat, HP bars), view, darkness with
## light pools, overlay and hit effects. Made by dungeons.gd the first time
## soldiers go down, then kept. It keeps running while the town is viewed
## (and the town keeps running while it is viewed); pause stops both.
##
## Layout and numbers: data/dungeons.json. Tiles: walls ("wall" terrain), the
## door ("door" terrain until broken), floor. The door is ALSO a still enemy
## "unit" with HP on its tile, so soldiers can right click it and its HP bar
## works like any other; when it dies the terrain opens and paths are rebuilt.
##
## A run starts when the first soldier enters an empty dungeon (enemies for the
## current level appear) and ends when no soldier is left inside. Boss dead =
## cleared: the reward is paid once (storage cap respected) and the level goes
## up. A run that ends with the boss alive (everyone died or left) resets the
## dungeon and pays nothing.

signal run_cleared(d: Node2D, paid: Dictionary, reward: Dictionary)
## The run is over (no soldier inside). `wiped` = they all died.
signal run_ended(d: Node2D, wiped: bool, was_cleared: bool)
signal soldier_left(d: Node2D, u: Dictionary)
signal door_broken(d: Node2D)

const TILE := 16
const DEFAULT_PATH := "res://data/dungeons.json"
const ArmyScript := preload("res://scripts/army.gd")
const ViewScript := preload("res://scripts/dungeon_view.gd")
const LightScript := preload("res://scripts/dungeon_light.gd")
const OverlayScript := preload("res://scripts/dungeon_overlay.gd")
const ImpactsScript := preload("res://scripts/impacts.gd")
const FLICKER_HZ := 5.0
const FLICKER := [0, 1, 0, -1, 1, 0, -1, 0]   ## torch radius change in whole pixels
const UID_BLOCK := 1000000
## Soldiers given the Leave order go up once they stop this close (tiles) to
## the stair (a big group can't all stand next to it).
const LEAVE_RANGE := 3
const C_WALL := DuskColours.OUTLINE
const C_FLOOR := DuskColours.GREY1
const C_STAIR := DuskColours.GOLD2
const C_DOOR := DuskColours.BROWN3

var data: Dictionary = {}       ## whole dungeons.json
var def: Dictionary = {}        ## this dungeon's entry
var cave_id := ""
var title := ""
var index := 0
var level := 1
var economy: Economy
var sfx: Node
var model: GridModel
var army: Node2D                ## army.gd
var view: Node2D                ## dungeon_view.gd
var light: Node2D               ## dungeon_light.gd
var overlay: Node2D             ## dungeon_overlay.gd
var impacts: Node2D             ## impacts.gd (combat only)
## The town's Armies (flags) and this world's flags view (dungeons.gd sets
## them): soldiers keep their flag id when they come down, so a flag can be
## selected and drawn here too.
var armies: Armies
var flags: Node2D
var stair := Vector2i.ZERO
var door_tile := Vector2i(-1, -1)
var boss_tile := Vector2i.ZERO
var boss_room := Rect2i()
var torches: Array[Vector2i] = []
var spawns := {"s": [], "m": [], "+": []}
var decals: Array = []          ## [tile, variant]
var run_active := false
## Delving tech: dungeon clear rewards x (research.gd).
var reward_mult := 1.0
var boss_dead := false
var door_open := false
var door_uid := 0
var boss_uid := 0
var runs := 0
var clears := 0
var viewed := false             ## on screen (sounds/shake only then)
var animate := true             ## false = torch flicker frozen (tests)
var time := 0.0
var _door_state := ""


func setup(p_data: Dictionary, p_def: Dictionary, p_index: int, catalog: BuildingCatalog,
		p_economy: Economy, p_sfx: Node, p_cave_id := "") -> void:
	data = p_data
	def = p_def
	index = p_index
	economy = p_economy
	sfx = p_sfx
	cave_id = p_cave_id if p_cave_id != "" else str(def.get("cave", ""))
	title = str(def.get("name", cave_id))
	name = "Dungeon_" + cave_id
	var size: Array = data.get("map_size", [24, 20])
	model = GridModel.new(int(size[0]), int(size[1]))
	_load_layout(def.get("layout", []))
	var r: Array = def.get("boss_room", [0, 0, 1, 1])
	boss_room = Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3]))

	view = ViewScript.new()
	view.setup(self)
	add_child(view)
	army = ArmyScript.new()
	army.setup(model, catalog)          # soldier types come from units.json
	army.set_uid_base(UID_BLOCK * (index + 1))
	army.bars_in_draw = false           # drawn above the darkness by the overlay
	army.register_leash_rect("boss", boss_room)
	_apply_level_defs()
	add_child(army)
	light = LightScript.new()
	light.setup(Vector2i(model.width, model.height) * TILE)
	add_child(light)
	overlay = OverlayScript.new()
	overlay.dungeon = self
	add_child(overlay)
	impacts = ImpactsScript.new()
	add_child(impacts)
	impacts.setup_combat(sfx, army, view)
	army.unit_died.connect(_on_unit_died)
	army.windup_started.connect(func(u): _play("cleave_windup", u.pos))
	army.cleaved.connect(_on_cleaved)
	_update_lights()


## Layout rows -> terrain, stair, door, boss, spawn spots, torches, decals.
func _load_layout(rows: Array) -> void:
	for y in rows.size():
		var row := str(rows[y])
		for x in row.length():
			var c := Vector2i(x, y)
			match row[x]:
				"#":
					model.set_terrain(c, "wall")
				"T":
					model.set_terrain(c, "wall")
					torches.append(c)
				"D":
					model.set_terrain(c, "door")
					door_tile = c
				"S":
					stair = c
				"B":
					boss_tile = c
				"s", "m", "+":
					spawns[row[x]].append(c)
	# Blood stains: same tiles every run (fixed seed per dungeon).
	var rng := RandomNumberGenerator.new()
	rng.seed = int(def.get("seed", 1))
	var floor_tiles: Array[Vector2i] = []
	for y in model.height:
		for x in model.width:
			var c := Vector2i(x, y)
			if model.terrain_at(c) == "" and c != stair and c != boss_tile:
				floor_tiles.append(c)
	for i in mini(int(data.get("blood_decals", 12)), floor_tiles.size()):
		var j := rng.randi_range(i, floor_tiles.size() - 1)
		var tmp := floor_tiles[i]
		floor_tiles[i] = floor_tiles[j]
		floor_tiles[j] = tmp
		decals.append([floor_tiles[i], rng.randi_range(0, 2)])


func map_size_px() -> Vector2i:
	return Vector2i(model.width, model.height) * TILE


# --- Level numbers ------------------------------------------------------------

## Stats of enemy type `id` at level `lvl` (whole numbers).
func scaled_def(id: String, lvl := -1) -> Dictionary:
	if lvl < 0:
		lvl = level
	var base: Dictionary = data.get("units", {}).get(id, {})
	var out := base.duplicate(true)
	var s: Dictionary = data.get("scaling", {})
	var k_hp := 1.0 + float(s.get("hp_per_level", 0.0)) * (lvl - 1)
	var k_dmg := 1.0 + float(s.get("damage_per_level", 0.0)) * (lvl - 1)
	out.hp = maxi(1, roundi(float(base.get("hp", 10)) * k_hp))
	if int(base.get("damage", 0)) > 0:
		out.damage = maxi(1, roundi(float(base.damage) * k_dmg))
	return out


## Reward for clearing at level `lvl`.
func reward_for(lvl := -1) -> Dictionary:
	if lvl < 0:
		lvl = level
	var k := 1.0 + float(data.get("scaling", {}).get("reward_per_level", 0.0)) * (lvl - 1)
	var out := {}
	var base: Dictionary = def.get("reward", {})
	for r in base:
		out[str(r)] = roundi(float(base[r]) * k * reward_mult)
	return out


## Extra enemies on the '+' spots at level `lvl`.
func extra_count(lvl := -1) -> int:
	if lvl < 0:
		lvl = level
	var per := int(data.get("scaling", {}).get("extra_per_level", 1))
	return mini((lvl - 1) * per, spawns["+"].size())


func _apply_level_defs() -> void:
	for id in data.get("units", {}):
		army.defs[id] = scaled_def(str(id))


# --- Runs -----------------------------------------------------------------------

func soldier_count() -> int:
	return army.soldier_count()


func enemy_count() -> int:
	return army.enemies().filter(func(u): return not u.get("static", false)).size()


## Fresh enemies for the current level, door shut.
func start_run() -> void:
	_clear_world()
	_apply_level_defs()
	for t in spawns.s:
		army.spawn("skeleton", t, {"home": t})
	for t in spawns.m:
		army.spawn("skeleton_mage", t, {"home": t})
	for i in extra_count():
		var t: Vector2i = spawns["+"][i]
		army.spawn("skeleton" if i % 2 == 0 else "skeleton_mage", t, {"home": t})
	boss_uid = army.spawn("boss", boss_tile, {"home": boss_tile, "cave": "boss"}).uid
	door_uid = army.spawn("door", door_tile, {"home": door_tile}).uid
	boss_dead = false
	run_active = true
	runs += 1


func _clear_world() -> void:
	for u in army.units.duplicate():
		if u.side != "player":
			army.remove_unit(u)
	army.projectiles.clear()
	if door_tile.x >= 0:
		model.set_terrain(door_tile, "door")
	door_open = false
	army.rebuild_nav_full()
	view.queue_redraw()


## Soldier `u` (already taken out of the town army) arrives on a free tile
## next to the stair. Starts a run if none is going.
func enter(u: Dictionary) -> void:
	if not run_active:
		start_run()
	var tile := stair + Vector2i(1, 0)
	for t in army.free_tiles_near(stair, 12):
		if t != stair:
			tile = t
			break
	u.erase("leaving")
	army.adopt(u, tile)
	_play("stairs", u.pos)


## Leave order: walk to the stair and go up (L key / Leave button).
func order_leave(list: Array) -> void:
	army.order_move(list, stair)
	for u in list:
		u.leaving = true


func leave(u: Dictionary) -> void:
	if not army.is_alive(u.uid):
		return
	army.remove_unit(u)
	u.erase("leaving")
	_play("stairs", army.center_of(stair))
	soldier_left.emit(self, u)
	if run_active and army.soldier_count() == 0:
		_end_run(false)


func _end_run(wiped: bool) -> void:
	var was_cleared := boss_dead
	run_active = false
	_clear_world()
	_apply_level_defs()
	run_ended.emit(self, wiped, was_cleared)


func _on_unit_died(u: Dictionary) -> void:
	if u.uid == door_uid:
		_open_door()
	elif u.uid == boss_uid:
		_boss_killed()
	elif u.side == "player" and run_active and army.soldier_count() == 0:
		_end_run(true)


func _open_door() -> void:
	door_open = true
	model.set_terrain(door_tile, "")
	army.rebuild_nav_full()
	view.queue_redraw()
	_play("door_break", army.center_of(door_tile))
	impacts.spawn("builddust", army.center_of(door_tile) + Vector2(-4, 4))
	impacts.spawn("builddust", army.center_of(door_tile) + Vector2(4, 4))
	if viewed:
		impacts.shake(0.2)
	door_broken.emit(self)


func _boss_killed() -> void:
	boss_dead = true
	var reward := reward_for()
	var paid := {}
	for r in reward:
		var got := 0.0
		if economy:
			got = economy.resources.add(str(r), float(reward[r]))
		paid[str(r)] = floori(got)
	level += 1
	clears += 1
	if viewed:
		impacts.shake(0.3)
	run_cleared.emit(self, paid, reward)


func _on_cleaved(u: Dictionary, hits: Array) -> void:
	_play("cleave", u.pos)
	if viewed and not hits.is_empty():
		impacts.shake(0.15)


func _play(key: String, at: Vector2) -> void:
	if viewed and sfx:
		sfx.play(key, at)


# --- Save games ---------------------------------------------------------------------

## Level, counters and the run in progress (every unit, door, boss).
func save_state() -> Dictionary:
	return {"level": level, "runs": runs, "clears": clears, "run_active": run_active,
		"boss_dead": boss_dead, "door_open": door_open, "door_uid": door_uid,
		"boss_uid": boss_uid, "army": army.save_state()}


func load_state(s: Dictionary) -> void:
	level = maxi(1, int(s.get("level", 1)))
	runs = int(s.get("runs", 0))
	clears = int(s.get("clears", 0))
	run_active = bool(s.get("run_active", false))
	boss_dead = bool(s.get("boss_dead", false))
	door_open = bool(s.get("door_open", false))
	door_uid = int(s.get("door_uid", 0))
	boss_uid = int(s.get("boss_uid", 0))
	_apply_level_defs()
	if door_tile.x >= 0:
		model.set_terrain(door_tile, "" if door_open else "door")
	army.load_state(s.get("army", {}))
	army.rebuild_nav_full()
	_door_state = ""
	view.queue_redraw()
	_update_lights()


# --- Every frame -------------------------------------------------------------------

func _process(delta: float) -> void:
	tick(delta)


## Stair check + lights (tests call this directly).
func tick(delta: float) -> void:
	if animate:
		time += delta
	for u in army.soldiers():
		var t: Vector2i = army.tile_of(u)
		if u.get("leaving", false):
			if u.order == "attack" or maxi(absi(u.goal.x - stair.x), absi(u.goal.y - stair.y)) > LEAVE_RANGE:
				u.erase("leaving")   # given another order
			elif not army.is_moving(u) and maxi(absi(t.x - stair.x), absi(t.y - stair.y)) <= LEAVE_RANGE:
				leave(u)
				continue
		if t == stair and not army.is_moving(u) and u.order != "attack":
			leave(u)
	# The view draws the door: redraw it when its HP, flash or knock changes.
	var door: Dictionary = army.get_unit(door_uid)
	var ds := "" if door.is_empty() else "%d:%d:%d" % [door.hp, door.get("flash", 0), int(door.get("kick_t", 0.0) > 0.0)]
	if ds != _door_state:
		_door_state = ds
		view.queue_redraw()
	_update_lights()


## Torch position (light centre, world px): just in front of the wall face.
func torch_light_pos(t: Vector2i) -> Vector2:
	return Vector2(t.x * TILE + 8, t.y * TILE + 18)


func torch_radius(i: int) -> int:
	var step := floori(time * FLICKER_HZ) + i * 3
	return int(data.get("torch_radius", 46)) + int(FLICKER[posmod(step, FLICKER.size())])


func gather_lights() -> Array:
	var out := []
	for i in torches.size():
		var p := torch_light_pos(torches[i])
		out.append(Vector4(p.x, p.y, torch_radius(i), 3))
	var glow := float(data.get("glow_radius", 24))
	for u in army.soldiers():
		out.append(Vector4(u.pos.x, u.pos.y - 3, glow, 3))
	var bolt := float(data.get("bolt_radius", 14))
	for p in army.projectiles:
		out.append(Vector4(p.pos.x, p.pos.y, bolt, 2))
	return out


func _update_lights() -> void:
	if light:
		light.set_lights(gather_lights())
	if overlay and is_visible_in_tree():
		overlay.queue_redraw()


## Light level 0-3 at world point `p`.
func light_at(p: Vector2) -> int:
	return light.level_at(p)


## Minimap colour of tile `c`.
func minimap_color(c: Vector2i) -> Color:
	var k := model.terrain_at(c)
	if k == "wall":
		return C_WALL
	if k == "door":
		return C_DOOR
	if c == stair:
		return C_STAIR
	return C_FLOOR


func status_text() -> String:
	if not run_active:
		return "%s Lv%d" % [title, level]
	if boss_dead:
		return "%s cleared! Walk to the stair or L" % title
	return "%s Lv%d  %d foes  %s" % [title, level, enemy_count(),
		"door broken" if door_open else "door sealed"]
