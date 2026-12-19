extends Node2D
## Soldiers, cave enemies and arrows: selection, orders, path-finding,
## combat, HP bars. All numbers come from data/units.json.
##
## Path-finding: AStarGrid2D over the tile grid, 8 directions (no corner
## cutting). Buildings, water and caves are solid; Roads can be walked on.
## Enemies use their own grid per cave, where every tile further than the
## cave's leash radius is also solid, so an enemy can never path out of its
## cave area (and its position is clamped to the leash circle as well).
##
## No stacking: every unit "claims" one tile (where it stands or where it is
## heading). Group moves give each unit its own free tile near the target
## (breadth-first search from the clicked tile); melee attackers take free
## tiles next to the enemy; archers take the nearest free tile in range.
##
## Combat: an attacker in range hits every `cooldown` seconds. Melee damage
## lands at once; ranged attacks fire an arrow that flies at
## projectile_speed and hits when it arrives. HP are whole numbers; a unit
## dies at 0. Out of combat for regen_after s, units heal 1 HP every
## regen_every s (enemies only while idle at home).
## HP display: every unit has an HP bar; the "cur/max" text shows only on
## selected units, the unit under the mouse, and hurt units (Jamie's choice,
## so a fight at 1x isn't a wall of overlapping numbers).
##
## Optional unit-data keys (only the dungeon uses them; town units have none,
## so nothing changes for them):
##   static      never thinks, moves or heals, body not drawn, never picked
##               as an automatic target (the dungeon door: right click it)
##   body        size in tiles around its own tile: it claims that square, and
##               attackers reach it from that much further away (the boss)
##   min_range   keeps at least this far (tiles) from its target (mage)
##   windup      instead of a normal hit: stands still `windup` s (signal
##               windup_started), then hits EVERY foe within `reach` tiles and
##               `arc` degrees in front of it (signal cleaved)
##   bar_y, bar_w  HP bar height above the tile centre and width (big sprites)
##   regen_every   its own seconds per healed HP out of combat (the wolf)
##   hide          every hit on it is multiplied by this, rounded, at least 1 (the wolf: 0.25)
## The wolf (ALIVE stage 7, scripts/wolf.gd): a player-side unit with
## "wolf": true. `wolf_brain.think(u, delta)` runs instead of the soldier
## logic; it is not a soldier (soldiers(), clicks, boxes, flags, XP) and its
## swings only touch enemies. A windup may carry its own "swing" ({kind,
## reach, arc, damage, stun}) instead of the unit type's reach / arc / damage;
## a unit with "stun" > 0 does nothing (no thinking, no moving) until it ends.
## Leashes can also be rectangles (register_leash_rect): the boss room.
##
## Raiders (raids.gd; only units with a "raid" field, so nothing else changes):
##   raid        id of the building they march on (0 = none: they go home)
##   raid_home   tile next to their cave they walk back to and leave from
##   raid_state  "march" (to the building and hit it) or "leave"
## They hit buildings through `building_hp` (building_hp.gd), fight a soldier
## who hits them or comes within raid_notice tiles, go for the next nearest
## player building when their target falls (raids.gd pick_target_from_tile) and
## leave (raider_left, removed without a death) when nothing is left. They only
## fight the player: never a neutral camp's guards (Jamie, 2026-12-14).
##
## Camp guards (village mode, camps.gd; only units with a "camp" field, so
## nothing else changes): side "neutral", leashed like cave enemies (their
## "cave" is "camp:<id>"). While their camp is calm (`camp_hostile` says
## so) they walk the `patrol` waypoints round its ring and nobody targets
## them automatically; hit one (signal camp_hit) or walk in, and the camp
## turns hostile: they fight player units inside the leash, and soldiers
## fight them back. Difficulty scales them like enemies.

signal unit_died(unit: Dictionary)
signal soldiers_changed(count: int)
## A player soldier (or several in one kill, one combined line) reached a new
## rank: "Archer reached Veteran!" (data/levels.json).
signal rank_up(text: String)
signal selection_changed
## An archer let an arrow go (sound: arrow fire).
signal shot(unit: Dictionary, target: Dictionary)
## `target` is about to take a hit (melee swing or arrow arrival). `dir` points
## from the attacker to the target. Emitted before the damage, so a lethal hit
## sends struck first, then unit_died. Sound + impact effects hang off this.
signal struck(target: Dictionary, src: Dictionary, ranged: bool, dir: Vector2)
## A "windup" unit started its big swing (it hits when windup reaches 0).
signal windup_started(unit: Dictionary)
## The big swing landed on `hits` (may be empty: everyone dodged).
signal cleaved(unit: Dictionary, hits: Array)
## A raider hit building `id` (melee swing or bolt arrival), before the damage.
signal building_struck(id: int, src: Dictionary)
## A raider walked back into its cave (taken out of the army, no death).
signal raider_left(unit: Dictionary)
## A camp guard was hit by a player unit (camps.gd turns the camp hostile).
signal camp_hit(camp_id: String, src: Dictionary)
## A move or attack order could not be carried out: `text` says why, in words
## for the player ("No way through: a door or wall is in the way").
signal order_blocked(text: String)

const Tex := preload("res://scripts/tex_cache.gd")
const TILE := 16
const WALL_HEIGHT := 8
const WALL_RANGE_BONUS := 1.0
const NONE := GridModel.NO_TILE   ## "no tile" ((-1, -1) is real land once the map grew)
const UNIT_DIR := "res://assets/sprites/units/"
const FX_DIR := "res://assets/sprites/fx/"
const UI_DIR := "res://assets/sprites/ui/"
const DEFAULT_PATH := "res://data/units.json"
const LEVELS_PATH := "res://data/levels.json"
const REPATH := 0.4       ## seconds between re-plans while chasing
## A route that failed outright waits this long before it is searched again,
## so an unreachable enemy can never re-plan every tick (the glacier_teeth
## freeze: 13 soldiers x a failed search a tick took 383 ms).
const REPATH_FAILED := 2.0
var path_searches := 0    ## A* searches run so far (perf tests count these)
var route_expanded := 0   ## states the wall-climb search (_hybrid_route) expanded so far (perf tests)
## Goes up whenever a tile of any nav grid is set (rebuild_nav, _nav_cell,
## _build_leash): with the model's revisions it dates the "no route" memory.
var nav_revision := 0
const BREACH_AFTER := 1.2 ## s a walled-in raider waits before it breaks a wall
const SCAN := 0.25        ## seconds between looks for a new enemy
const DIRS8 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
## HP display: bar width and the tiny 3x5 digit font (ui/digits.png:
## "0123456789/" at 4 px steps).
const BAR_W := 10
const GLYPH_W := 3
const GLYPH_STEP := 4
const GLYPH_H := 5
const COL_TEXT_BG := DuskColours.OUTLINE
const COL_BAR_BG := DuskColours.OUTLINE
const COL_BAR_EMPTY := DuskColours.RED0
const COL_HP_PLAYER := DuskColours.GREEN4
const COL_HP_ENEMY := DuskColours.RED3
const COL_CHEVRON := DuskColours.GREY4       ## rank pips, palette grey4
const COL_CHEVRON_GOLD := DuskColours.GOLD2  ## Champion's pips, palette gold2
const COL_BOX := DuskColours.WHITE
const GHOST_SECONDS := 0.4         ## U5: how long the lost part of a bar lingers
const GHOST_LIGHT := 0.35          ## ... and how much lighter it is than the fill
## The wolf's tail flick (polish D1): palette grey4 fur, palette outline above.
const COL_WOLF_TAIL := DuskColours.GREY4
const COL_WOLF_OUTLINE := DuskColours.OUTLINE

var model: GridModel
var catalog: BuildingCatalog
var defs: Dictionary = {}          ## unit id -> definition (units.json "units")
var parties: Array = []            ## units.json "parties"
var queue_max := 3
var regen_after := 4.0
## Idle player soldiers fight a raider that comes within this many tiles of their
## post, or that is marching on a building that close (0 = off). units.json.
var defend_radius := 10.0
var regen_every := 2.0
var units: Array[Dictionary] = []
var projectiles: Array[Dictionary] = []
var time := 0.0
var animate := true                ## false = freeze (pixel tests)
var show_hp_text := true
## false = _draw skips the HP bars; another node draws them with draw_bars()
## (the dungeon draws them above its darkness).
var bars_in_draw := true
var hover_uid := 0                 ## unit under the mouse (set by grid_view.gd)
## Dusk A-select (U5): the inspected unit (scripts/inspect.gd sets it). The
## 3 x 5 "cur/max" digits show only on it and on selected units; the HP bar
## stays on everyone as before.
var inspect_uid := 0
## uid -> {"frac": old fill fraction, "age": real seconds}. Draw-only ghost
## chip of the HP a unit with digits just lost (never saved); dropped when the
## unit stops showing digits or dies.
var ghosts := {}
var _ghost_prev := {}              ## uid -> fill fraction at the last cosmetic tick
var wolf_brain = null              ## wolf.gd: think(u, delta) for the unit with "wolf" (ALIVE stage 7)
## The action-effects layer (vfx.gd): set by its setup(), one line is emitted
## when a soldier ranks up. null in a test that never bound it.
var vfx: Node = null
var box_rect := Rect2()            ## selection box being dragged (world px)
var astar := AStarGrid2D.new()
## Same map for enemy-side units (raiders): identical to `astar` except that
## Gates are solid here. Soldiers, villagers walk through a Gate, raiders don't.
var foe_astar := AStarGrid2D.new()
var leash: Dictionary = {}         ## cave id -> {astar, center (px), radius (px)}
## Enabled only for a town/settlement army. Dungeon armies share this script but
## keep their original ground-only navigation.
var walls_enabled := false
## Difficulty (Settings page, main.gd): enemy max HP and enemy damage are
## multiplied by this. 1.0 = the numbers from the data, untouched. Every enemy
## remembers its unscaled max HP in "base_hp", so the slider can be moved
## while enemies are alive (set_enemy_scale).
var enemy_scale := 1.0
## Raiders (see the top): building_hp.gd that takes their hits, and how close
## (tiles) a soldier must come before they turn on him.
var building_hp: RefCounted
var raid_notice := 2.0
## func(from_tile: Vector2i) -> int: the next player building raiders go for
## (raids.gd pick_target_from_tile; unset = they leave when their target falls).
var raid_target: Callable = Callable()
## Longbows tech: extra range (tiles) per unit type, e.g. {"ranged": 1.0}.
var range_bonus: Dictionary = {}
## Veterans / Field Medics techs: extra max HP per unit type for player soldiers
## (each unit remembers what it already got in "hp_bonus", so setting it again
## is safe, also after a load) and the soldiers' regen speed multiplier.
var hp_bonus: Dictionary = {}
var soldier_regen_mult := 1.0
## Soldier levels (data/levels.json): the rank table, the rank bonus per rank
## (x base HP and damage) and the flash length. Empty = no levels (a test that
## never calls setup still runs).
var levels: Dictionary = {}
var ranks: Array = []
## Rank-up messages collected during one XP award: emitted as one line.
var _rank_parts: Array = []
## Watchtowers (buildings with a "tower" entry): id -> seconds until the next shot.
var tower_cd: Dictionary = {}
## func(camp_id) -> bool: is that camp hostile? (camps.gd; unset = never)
var camp_hostile: Callable = Callable()
## func(cell: Vector2i) -> bool: does a living neutral camp own this tile's
## building piece? (camps.gd wall_at; unset = no camps) Raiders never break
## those.
var camp_owns_cell: Callable = Callable()
var _by_uid: Dictionary = {}
var _next_uid := 1
var _next_party := 1


func setup(p_model: GridModel, p_catalog: BuildingCatalog, path := DEFAULT_PATH) -> void:
	model = p_model
	catalog = p_catalog
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary:
		defs = data.get("units", {})
		parties = data.get("parties", [])
		queue_max = int(data.get("queue_max", 3))
		regen_after = float(data.get("regen_after", 4.0))
		defend_radius = float(data.get("defend_radius", 10.0))
		regen_every = float(data.get("regen_every", 2.0))
	else:
		push_error("army: could not read %s" % path)
	var lv = JSON.parse_string(FileAccess.get_file_as_string(LEVELS_PATH))
	if lv is Dictionary:
		levels = lv
		ranks = lv.get("ranks", [])
	else:
		push_error("army: could not read %s" % LEVELS_PATH)
	model.building_placed.connect(_on_building_changed)
	model.building_removed.connect(_on_building_removed)
	model.bounds_changed.connect(_on_bounds_changed)
	rebuild_nav()


## Veterans + Field Medics (and now a soldier's rank) set the max HP bonus and
## bring every living soldier up to it (gaining max HP also gives that much
## current HP; losing it never kills). One path for both, so the tech-tree
## bonus and the rank bonus add up instead of overwriting each other.
func set_soldier_bonuses(p_hp_bonus: Dictionary, regen_mult: float) -> void:
	hp_bonus = p_hp_bonus.duplicate()
	soldier_regen_mult = regen_mult
	for u in units:
		if u.side == "player":
			_apply_hp_bonus(u)
	queue_redraw()


func _apply_hp_bonus(u: Dictionary) -> void:
	var want := int(hp_bonus.get(str(u.kind), 0)) + max_hp_bonus(u)
	var have := int(u.get("hp_bonus", 0))
	if want == have:
		return
	u.max_hp += want - have
	u.hp = clampi(u.hp + maxi(want - have, 0), 1, u.max_hp)
	u["hp_bonus"] = want


func party_def(id: String) -> Dictionary:
	for p in parties:
		if p.id == id:
			return p
	return {}


## A building was placed: only its own tiles can turn solid, so mark just
## those (same result as rebuild_nav(), which rescans the whole map and every
## leash: too slow for each tile of a Road drag; review #5).
func _on_building_changed(id: int) -> void:
	var info := model.get_building(id)
	if info.is_empty():
		rebuild_nav()
		return
	if not catalog.get_type(str(info.type)).get("tower", {}).is_empty():
		tower_cd[id] = 0.0
	# Growing map chat (step 6): each tile by the rules of rebuild_nav() and
	# _build_leash(). (The old code skipped every walkable tile after the foe
	# grid, so a Gate inside a cave's leash stayed open there until the next
	# full rebuild; tests/test_big_map.gd caught it. Any other tile ends as before.)
	for c in model.footprint(info.origin, info.size):
		_nav_cell(c)


## The land grew (map growth): every grid gets the new region once (changing
## an AStarGrid2D region resets all its points, so this is a full rebuild).
func _on_bounds_changed(_old: Rect2i, _new: Rect2i) -> void:
	rebuild_nav_full()


## A removed building's tiles must open up again. Growing map chat (step 6):
## only its own tiles are set again, by the rules of rebuild_nav() (the full
## rebuild of every tile and every leash took ~36 ms at 168 x 140).
func _on_building_removed(_id: int, _info: Dictionary) -> void:
	tower_cd.erase(_id)
	for c in model.footprint(_info.origin, _info.size):
		_nav_cell(c)
	if not walls_enabled or not catalog.get_type(str(_info.get("type", ""))).get("wall", false):
		return
	var broken_cells := model.footprint(_info.origin, _info.size)
	for u in units:
		var cell := tile_of(u)
		if u.get("elevated", false) and broken_cells.has(cell):
			_drop_from_wall(u, cell)
		elif _can_use_walls(u) and not u.path.is_empty():
			# Paths can cross this section even when the unit has not climbed yet.
			# Rebuild the hybrid route around the gap (or walk to a demolished tile).
			_set_goal(u, u.goal, bool(u.get("goal_elevated", false)) and wall_at(u.goal))
	queue_redraw()


# --- Navigation ---------------------------------------------------------------

## Static walkability: inside the map, no lake/cave, no building (Roads are ok).
func walkable(c: Vector2i) -> bool:
	if not model.in_bounds(c) or model.terrain_at(c) != "":
		return false
	var id := model.building_at(c)
	if id == GridModel.NO_BUILDING:
		return true
	return catalog.get_type(model.get_building(id).type).has("walk_cost")


func wall_at(c: Vector2i) -> bool:
	if not walls_enabled or not model.in_bounds(c):
		return false
	var id := model.building_at(c)
	return id != GridModel.NO_BUILDING and bool(catalog.get_type(model.get_building(id).type).get("wall", false))


## The standing wall or gate section a player unit is standing on (a building
## id; GridModel.NO_BUILDING = it is on open ground). While the section stands
## the unit on it can't be hit: an enemy hit goes to the section instead and
## enemies pick the section as their target. (Jamie, 2026-12-06: "make it so
## that enemies have to hit walls before killing archers".) Any unit standing
## on a wall tile counts, not just an archer holding the wall.
func shelter_of(u: Dictionary) -> int:
	if not walls_enabled or str(u.get("side", "")) != "player":
		return GridModel.NO_BUILDING
	var c := tile_of(u)
	if not wall_at(c):
		return GridModel.NO_BUILDING
	return model.building_at(c)


## True when tile `c` holds a Gate (walkable for the player, solid for raiders).
func gate_at(c: Vector2i) -> bool:
	if not model.in_bounds(c):
		return false
	var id := model.building_at(c)
	return id != GridModel.NO_BUILDING and bool(catalog.get_type(model.get_building(id).type).get("gate", false))


func _can_use_walls(u: Dictionary) -> bool:
	return walls_enabled and u.side == "player" and (u.kind == "melee" or u.kind == "ranged")


func wall_component(start: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not wall_at(start):
		return out
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		out.append(c)
		for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next: Vector2i = c + d
			if wall_at(next) and not seen.has(next):
				seen[next] = true
				queue.append(next)
	return out


func _setup_grid(g: AStarGrid2D, region: Rect2i) -> void:
	g.region = region
	g.cell_size = Vector2(TILE, TILE)
	g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	g.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	g.update()


func rebuild_nav() -> void:
	nav_revision += 1
	var land := model.bounds
	_setup_grid(astar, land)
	_setup_grid(foe_astar, land)
	for y in range(land.position.y, land.end.y):
		for x in range(land.position.x, land.end.x):
			var c := Vector2i(x, y)
			if not walkable(c):
				astar.set_point_solid(c, true)
				foe_astar.set_point_solid(c, true)
			elif gate_at(c):
				foe_astar.set_point_solid(c, true)
	for id in leash:
		_build_leash(id)


## Tiles whose walkability changed (a map object broke, a camp hall went):
## only those are set again in every grid (a full rebuild is ~36 ms at 168 x 140).
func update_cells(cells: Array) -> void:
	for c in cells:
		_nav_cell(c)


## One tile of every grid (soldiers, foes, each leash), by the rules of
## rebuild_nav() and _build_leash().
func _nav_cell(c: Vector2i) -> void:
	nav_revision += 1
	var walk := walkable(c)
	var gate := walk and gate_at(c)
	if astar.is_in_boundsv(c):
		astar.set_point_solid(c, not walk)
		foe_astar.set_point_solid(c, not walk or gate)
	for lid in leash:
		var L: Dictionary = leash[lid]
		var g: AStarGrid2D = L.astar
		if g.is_in_boundsv(c):
			g.set_point_solid(c, not walk or gate or not _in_leash_area(L, center_of(c)))


## Like rebuild_nav(), but first clears every solid point, so tiles that
## became walkable (the dungeon door) really open up. (AStarGrid2D.update()
## keeps old solid points when the region is unchanged.) Used when a building
## is removed and by dungeons (broken door).
func rebuild_nav_full() -> void:
	astar.fill_solid_region(astar.region, false)
	foe_astar.fill_solid_region(foe_astar.region, false)
	for id in leash:
		leash[id].astar.fill_solid_region(leash[id].astar.region, false)
	rebuild_nav()


## Enemies of cave `id` stay within `radius_tiles` of `center_tile` (a Vector2
## in tiles, e.g. the middle of a 2x2 cave).
func register_leash(id: String, center_tile: Vector2, radius_tiles: float) -> void:
	leash[id] = {"astar": AStarGrid2D.new(), "center": center_tile * TILE, "radius": radius_tiles * TILE}
	_build_leash(id)


## Enemies of leash `id` stay inside the tile rectangle `rect` (boss room).
func register_leash_rect(id: String, rect: Rect2i) -> void:
	var px := Rect2(Vector2(rect.position * TILE), Vector2(rect.size * TILE))
	leash[id] = {"astar": AStarGrid2D.new(), "center": px.get_center(),
		"radius": px.size.length() / 2.0, "rect": px}
	_build_leash(id)


## Start numbering new units at `n` (each world has its own range, so a unit
## keeps its id when it moves between worlds).
func set_uid_base(n: int) -> void:
	_next_uid = maxi(_next_uid, n)


func _build_leash(id: String) -> void:
	nav_revision += 1
	var L: Dictionary = leash[id]
	var c: Vector2 = L.center / TILE
	var r: float = L.radius / TILE
	var region := Rect2i(Vector2i(floori(c.x - r) - 1, floori(c.y - r) - 1),
		Vector2i(ceili(r * 2) + 3, ceili(r * 2) + 3)).intersection(model.bounds)
	_setup_grid(L.astar, region)
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var cell := Vector2i(x, y)
			if not walkable(cell) or gate_at(cell) or not _in_leash_area(L, center_of(cell)):
				L.astar.set_point_solid(cell, true)


static func _in_leash_area(L: Dictionary, p: Vector2) -> bool:
	if L.has("rect"):
		return L.rect.has_point(p)
	return p.distance_to(L.center) <= L.radius


func _grid_for(u: Dictionary) -> AStarGrid2D:
	if u.cave != "" and not u.has("raid") and leash.has(u.cave):
		return leash[u.cave].astar
	if u.side == "enemy" and walls_enabled:
		return foe_astar
	return astar


func grid_ok(g: AStarGrid2D, c: Vector2i) -> bool:
	return g.is_in_boundsv(c) and not g.is_point_solid(c)


static func center_of(c: Vector2i) -> Vector2:
	return Vector2(c * TILE) + Vector2(TILE / 2.0, TILE / 2.0)


static func tile_at(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(p.y / TILE))


func tile_of(u: Dictionary) -> Vector2i:
	return tile_at(u.pos)


func elevated_pos(u: Dictionary) -> Vector2:
	return u.pos + Vector2(0, -WALL_HEIGHT) if u.get("elevated", false) else u.pos


func position_at(cell: Vector2i, elevated: bool) -> Vector2:
	return center_of(cell) + (Vector2(0, -WALL_HEIGHT) if elevated else Vector2.ZERO)


func _drop_from_wall(u: Dictionary, cell: Vector2i) -> void:
	u.elevated = false
	u.path.clear()
	u.path_modes.clear()
	u.goal_elevated = false
	u.guard_elevated = false
	u.target = 0
	u.auto = false
	u.order = "idle"
	var landing := NONE
	if walkable(cell) and claimed_by(cell, u.uid) == 0:
		landing = cell
	else:
		var nearby := free_tiles_near(cell, 1, [u.uid])
		if not nearby.is_empty():
			landing = nearby[0]
	if landing == NONE:
		landing = cell
	u.pos = center_of(landing)
	u.goal = landing
	u.guard = landing
	queue_redraw()


## Another soldier is resting on this section: step to a free section of the
## same wall, else down to the free ground beside it, else stay put (there is
## nowhere to go, and staying is no worse than a jump).
func _yield_wall(u: Dictionary, cell: Vector2i) -> void:
	var best := Vector2i(-1, -1)
	var best_len := 1 << 30
	for c in wall_component(cell):
		if c == cell or claimed_by(c, u.uid) != 0:
			continue
		var route := _hybrid_route(u, c, true)
		if route.found and route.path.size() < best_len:
			best_len = route.path.size()
			best = c
	if best != Vector2i(-1, -1) and _set_goal(u, best, true):
		u.order = "move"
		u.guard = best
		u.guard_elevated = true
		return
	var down := free_tiles_near(cell, 1, [u.uid])
	if not down.is_empty() and _set_goal(u, down[0], false):
		u.order = "move"
		u.guard = down[0]
		u.guard_elevated = false
		return
	u.order = "idle"
	u.goal = cell
	u.goal_elevated = true


## Every tile claimed by a unit other than `except` (same rule as
## claimed_by), built once so a search over many tiles doesn't loop over
## every unit for each tile (review #4).
func claims_except(except := 0) -> Dictionary:
	var out := {}
	for u in units:
		if u.uid == except:
			continue
		var b := int(u.get("body", 0))
		for dy in range(-b, b + 1):
			for dx in range(-b, b + 1):
				out[u.goal + Vector2i(dx, dy)] = true
		if u.get("elevated", false):
			out[tile_of(u)] = true
		for order in u.get("waypoints", []):
			if bool(order.get("elevated", false)):
				out[order.tile] = true
	return out


## uid of the unit (other than `except`) that claims tile `c`, else 0.
func claimed_by(c: Vector2i, except := 0) -> int:
	for u in units:
		if u.uid == except:
			continue
		if claims_tile(u, c):
			return u.uid
		for order in u.get("waypoints", []):
			if bool(order.get("elevated", false)) and order.tile == c:
				return u.uid
	return 0


## True if `u` claims tile `c` (its goal tile, or the square around it for a
## unit with a "body").
static func claims_tile(u: Dictionary, c: Vector2i) -> bool:
	if u.get("elevated", false) and tile_at(u.pos) == c:
		return true
	var b := int(u.get("body", 0))
	if b == 0:
		return u.goal == c
	return maxi(absi(c.x - u.goal.x), absi(c.y - u.goal.y)) <= b


## Up to `n` free tiles near `start` (breadth-first, 8 directions, nearest
## first). Tiles claimed by units in `ignore` (uids) count as free.
## `spread`: prefer a checkerboard (no two side by side), so a group stands
## loosely and the HP labels of neighbours don't overlap.
func free_tiles_near(start: Vector2i, n: int, ignore: Array = [], g: AStarGrid2D = null,
		max_steps := 600, spread := false) -> Array[Vector2i]:
	if g == null:
		g = astar
	var claims := {}
	for u in units:
		if not ignore.has(u.uid):
			var b := int(u.get("body", 0))
			for dy in range(-b, b + 1):
				for dx in range(-b, b + 1):
					claims[u.goal + Vector2i(dx, dy)] = true
			if u.get("elevated", false):
				claims[tile_of(u)] = true
			for order in u.get("waypoints", []):
				if bool(order.get("elevated", false)):
					claims[order.tile] = true
	var out: Array[Vector2i] = []
	var other: Array[Vector2i] = []   # off-checkerboard tiles, used only if needed
	var parity := posmod(start.x + start.y, 2)
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var steps := 0
	while not queue.is_empty() and out.size() < n and steps < max_steps:
		var c: Vector2i = queue.pop_front()
		steps += 1
		if grid_ok(g, c) and not claims.has(c):
			if spread and posmod(c.x + c.y, 2) != parity:
				other.append(c)
			else:
				out.append(c)
		for d in DIRS8:
			var nc: Vector2i = c + d
			if not seen.has(nc) and g.is_in_boundsv(nc):
				seen[nc] = true
				queue.append(nc)
	while out.size() < n and not other.is_empty():
		out.append(other.pop_front())
	return out


## Tiles from `u`'s tile to `goal` (start not included). Partial paths are
## allowed: an unreachable goal gets as close as possible.
func path_for(u: Dictionary, goal: Vector2i) -> Array[Vector2i]:
	path_searches += 1
	var g := _grid_for(u)
	var out: Array[Vector2i] = []
	var start := tile_of(u)
	if not grid_ok(g, goal):
		return out
	if not grid_ok(g, start):
		out.append(goal)   # standing somewhere odd: walk straight there
		return out
	for p in g.get_id_path(start, goal, true):
		if p != start:
			out.append(p)
	return out


func _route_id(c: Vector2i, elevated: bool) -> int:
	var o := model.origin   # the land may start left of / above (0, 0) once it grew
	return (((c.y - o.y) * model.width + (c.x - o.x)) << 1) | int(elevated)


func _route_cell(id: int) -> Vector2i:
	var flat := id >> 1
	return model.origin + Vector2i(flat % model.width, floori(float(flat) / model.width))


func _route_elevated(id: int) -> bool:
	return (id & 1) == 1


## Chebyshev distance from a search state to the goal tile: the most one step
## can close, so A* with it still returns the shortest route.
func _route_heuristic(id: int, goal: Vector2i) -> int:
	var c := _route_cell(id)
	return maxi(absi(c.x - goal.x), absi(c.y - goal.y))


## Binary min-heap of search states keyed by `f` (cost so far + heuristic).
static func _heap_push(f: Array[int], ids: Array[int], cost: int, id: int) -> void:
	f.append(cost)
	ids.append(id)
	var i := f.size() - 1
	while i > 0:
		var parent := (i - 1) / 2
		if f[parent] <= f[i]:
			break
		var tf: int = f[parent]
		var ti: int = ids[parent]
		f[parent] = f[i]
		ids[parent] = ids[i]
		f[i] = tf
		ids[i] = ti
		i = parent


static func _heap_pop(f: Array[int], ids: Array[int]) -> int:
	var top: int = ids[0]
	var last_f: int = f.pop_back()
	var last_id: int = ids.pop_back()
	var n := f.size()
	if n > 0:
		f[0] = last_f
		ids[0] = last_id
		var i := 0
		while true:
			var l := i * 2 + 1
			if l >= n:
				break
			var r := l + 1
			var m := l
			if r < n and f[r] < f[l]:
				m = r
			if f[i] <= f[m]:
				break
			var tf: int = f[i]
			var ti: int = ids[i]
			f[i] = f[m]
			ids[i] = ids[m]
			f[m] = tf
			ids[m] = ti
			i = m
	return top


## One search's constant context: the ground grid, the claims map, the climb
## flag and the per-tile walkable/wall memos (a tile is asked about up to eight
## times, once per neighbour, and each answer costs several lookups).
func _search_ctx(u: Dictionary) -> Dictionary:
	return {"grid": _grid_for(u), "claims": claims_except(u.uid), "climb": _can_use_walls(u),
		"walk": {}, "wall": {}, "ok": {}}


func _ctx_walkable(ctx: Dictionary, c: Vector2i) -> bool:
	var m: Dictionary = ctx.walk
	if m.has(c):
		return bool(m[c])
	var v := walkable(c)
	m[c] = v
	return v


func _ctx_wall(ctx: Dictionary, c: Vector2i) -> bool:
	var m: Dictionary = ctx.wall
	if m.has(c):
		return bool(m[c])
	var v := wall_at(c)
	m[c] = v
	return v


func _ctx_grid_ok(ctx: Dictionary, c: Vector2i) -> bool:
	var m: Dictionary = ctx.ok
	if m.has(c):
		return bool(m[c])
	var v := grid_ok(ctx.grid, c)
	m[c] = v
	return v


func _route_neighbours(u: Dictionary, id: int, ctx: Dictionary) -> Array[int]:
	var out: Array[int] = []
	var c := _route_cell(id)
	var elevated := _route_elevated(id)
	var claims: Dictionary = ctx.claims
	if elevated:
		if not _ctx_wall(ctx, c):
			return out
		for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next: Vector2i = c + d
			if _ctx_wall(ctx, next):
				# A section another soldier stands on may be walked OVER: only
				# stopping there is forbidden (the goal check in _hybrid_route),
				# so a soldier can pass a comrade along the top.
				out.append(_route_id(next, true))
			elif _ctx_walkable(ctx, next) and _ctx_grid_ok(ctx, next):
				out.append(_route_id(next, false))
		return out
	for d in DIRS8:
		var next: Vector2i = c + d
		if not _ctx_walkable(ctx, next) or not _ctx_grid_ok(ctx, next):
			continue
		if d.x != 0 and d.y != 0:
			var side_x := c + Vector2i(d.x, 0)
			var side_y := c + Vector2i(0, d.y)
			if not _ctx_walkable(ctx, side_x) or not _ctx_walkable(ctx, side_y) or not _ctx_grid_ok(ctx, side_x) or not _ctx_grid_ok(ctx, side_y):
				continue
		out.append(_route_id(next, false))
	if bool(ctx.climb):
		for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next: Vector2i = c + d
			if _ctx_wall(ctx, next) and not claims.has(next):
				out.append(_route_id(next, true))
	return out


## A small state-space search with separate ground and wall-top nodes. Player
## soldiers use it for ordinary routes too, so they can climb and descend as
## part of one movement order.
## `claims` (a claims_except() map) is built once per search instead of asking
## claimed_by() for every tile, which scans EVERY unit: with 20 soldiers ordered
## past a wall that scan was the whole cost (273 ms for the order, 0.5 ms
## without a wall in the way). Same answer either way.
func _hybrid_route(u: Dictionary, goal: Vector2i, goal_elevated: bool, claims := {}) -> Dictionary:
	path_searches += 1
	var ctx := _search_ctx(u)
	if not claims.is_empty():
		ctx.claims = claims
	var taken: Dictionary = ctx.claims
	var start := tile_of(u)
	var ground_grid := _grid_for(u)
	# The TILE under the soldier decides where it is, not the stored flag. The
	# flag only flips when a step ARRIVES while tile_of() changes half-way, so
	# mid-step (and in a save made then) the two disagree. Routing from the tile
	# and finishing that step first (`settle`, below) is what keeps an order
	# given on a half-climb from failing for ever.
	var start_elevated := wall_at(start)
	var settle := start_elevated != bool(u.get("elevated", false))
	if not start_elevated and not grid_ok(ground_grid, start):
		return {"found": false, "path": [] as Array[Vector2i], "modes": [] as Array[bool]}
	if (goal_elevated and not wall_at(goal)) or (not goal_elevated and not grid_ok(ground_grid, goal)):
		return {"found": false, "path": [] as Array[Vector2i], "modes": [] as Array[bool]}
	if goal_elevated and taken.has(goal):
		return {"found": false, "path": [] as Array[Vector2i], "modes": [] as Array[bool]}
	var start_id := _route_id(start, start_elevated)
	var goal_id := _route_id(goal, goal_elevated)
	var stamp := _no_route_stamp(ctx)
	if _no_route_known(stamp, start_id, goal_id, taken):
		return {"found": false, "path": [] as Array[Vector2i], "modes": [] as Array[bool]}
	# A* ordered by Chebyshev distance to the goal (one step always closes that
	# distance by at most 1, so the first route found is still the shortest).
	# Plain breadth-first explored the WHOLE map before reaching a goal 25 tiles
	# away: that was the 273 ms for 20 soldiers ordered past a wall.
	var previous := {start_id: -1}
	var best := {start_id: 0}
	var expanded := {}
	var heap_f: Array[int] = []
	var heap_id: Array[int] = []
	_heap_push(heap_f, heap_id, _route_heuristic(start_id, goal), start_id)
	var found := false
	while not heap_id.is_empty():
		var id: int = _heap_pop(heap_f, heap_id)
		if expanded.has(id):
			continue
		expanded[id] = true
		route_expanded += 1
		if id == goal_id:
			found = true
			break
		var depth: int = int(best[id]) + 1
		for next_id in _route_neighbours(u, id, ctx):
			if best.has(next_id) and int(best[next_id]) <= depth:
				continue
			best[next_id] = depth
			previous[next_id] = id
			_heap_push(heap_f, heap_id, depth + _route_heuristic(next_id, goal), next_id)
	if not found:
		_no_route_remember(stamp, expanded, taken)
		return {"found": false, "path": [] as Array[Vector2i], "modes": [] as Array[bool]}
	var states: Array[int] = []
	var at := goal_id
	while at != start_id:
		states.push_front(at)
		at = int(previous[at])
	var route: Array[Vector2i] = []
	var modes: Array[bool] = []
	for state in states:
		route.append(_route_cell(state))
		modes.append(_route_elevated(state))
	if settle:
		# Finish the step the soldier is in the middle of (walk to the centre of
		# the tile it already half-occupies, and set the flag there) before the
		# rest of the route: no jump, no teleport, and the state is consistent.
		route.push_front(start)
		modes.push_front(start_elevated)
	return {"found": true, "path": route, "modes": modes}


## --- The "no route" memory (pacing bot, 2026-12-14, glacier_teeth) ----------
## A climb search that fails has expanded EVERY state its start can reach: the
## whole land on a sealed cave (~2600 states, ~36 ms at 48 x 64). Soldiers
## chasing a sealed enemy asked again every REPATH, each one, so a dozen of them
## made minutes 10-20 of a game take 347 s of wall clock. A failed search is now
## kept as a bitmap of the states it reached: while nothing the search reads has
## changed, a start inside that set and a goal outside it is the same "no"
## without searching. It is exact, never a guess: everything reachable from such
## a start was already in the set (reachability is transitive), and the only
## other input, a comrade's claim on a wall section, can only take steps away
## (a claimed section cannot be climbed onto), so the memory is used only while
## every section claimed then is still claimed. A found route is never kept.
const NO_ROUTE_KEEP := 4   ## failed searches kept (newest first); each is 2 bytes a tile

var _no_route: Array = []   ## [{stamp, reach: PackedByteArray, claimed: Array[Vector2i]}]


## Everything a climb search reads besides the claims: the land (buildings,
## map features, its size and place), the nav grids, the walls switch, the
## climb flag and which ground grid the unit walks on.
func _no_route_stamp(ctx: Dictionary) -> Array:
	return [model.buildings_revision, model.terrain_revision, nav_revision, walls_enabled,
		model.origin, model.width, model.height, bool(ctx.climb), (ctx.grid as AStarGrid2D).get_instance_id()]


func _no_route_known(stamp: Array, start_id: int, goal_id: int, taken: Dictionary) -> bool:
	for i in range(_no_route.size() - 1, -1, -1):
		var memo: Dictionary = _no_route[i]
		if memo.stamp != stamp:
			_no_route.remove_at(i)   # the land changed since: that answer is gone
			continue
		var reach: PackedByteArray = memo.reach
		if start_id < 0 or start_id >= reach.size() or goal_id < 0 or goal_id >= reach.size():
			continue
		if reach[start_id] == 0 or reach[goal_id] != 0:
			continue
		var same := true
		for c in memo.claimed:
			if not taken.has(c):
				same = false   # a section came free: it may open a way
				break
		if same:
			return true
	return false


func _no_route_remember(stamp: Array, expanded: Dictionary, taken: Dictionary) -> void:
	var reach := PackedByteArray()
	reach.resize(model.width * model.height * 2)
	for id in expanded:
		if id >= 0 and id < reach.size():
			reach[id] = 1
	var claimed: Array[Vector2i] = []
	for c in taken:
		if wall_at(c):
			claimed.append(c)
	_no_route.push_front({"stamp": stamp, "reach": reach, "claimed": claimed})
	if _no_route.size() > NO_ROUTE_KEEP:
		_no_route.resize(NO_ROUTE_KEEP)


## True while any standing wall or gate section exists on the land. The hybrid
## (wall-climbing) route costs ~25 ms per soldier, the ground AStarGrid2D
## 0.02 ms, so a town without walls never pays for it. Recomputed only when the
## building table changes.
var _wall_rev := -1
var _wall_any := false


func walls_present() -> bool:
	if not walls_enabled:
		return false
	if _wall_rev != model.buildings_revision:
		_wall_rev = model.buildings_revision
		_wall_any = false
		for info in model.buildings_view().values():
			if bool(catalog.get_type(str(info.type)).get("wall", false)):
				_wall_any = true
				break
	return _wall_any


## Route `u` to `goal`. Ordinary ground goals go through the ground
## AStarGrid2D (fast, and a partial path walks as close as possible); the
## wall-climbing search is kept for goals on a wall and for ground goals the
## ground grid cannot reach or reaches only by a long detour (a wall is then
## the shortcut it always was). Returns true when the goal itself is reached.
func _set_goal(u: Dictionary, goal: Vector2i, elevated := false) -> bool:
	var start := tile_of(u)
	var climb := _can_use_walls(u) and walls_present()
	if climb and elevated:
		var up := _hybrid_route(u, goal, true)
		if not up.found:
			_goal_failed(u)
			return false
		apply_route(u, up.path, up.modes, true)
		return true
	var path := path_for(u, goal)
	var reached := (path.is_empty() and goal == start) or (not path.is_empty() and path[-1] == goal)
	if climb:
		# Only pay for the (slow) climb search when a wall really can help: the
		# ground cannot get there at all, or a wall section stands between the
		# soldier and the goal. And only take the climb route when it is the
		# shorter one, so a lake's detour is never made longer.
		if not reached or _wall_on_line(start, goal):
			var over := _hybrid_route(u, goal, false)
			if over.found and (not reached or over.path.size() < path.size()):
				apply_route(u, over.path, over.modes, false)
				return true
			# No climb either: keep the ground path (as close as it gets).
	u.path = path
	u.path_modes.clear()
	for _i in u.path.size():
		u.path_modes.append(false)
	u.goal = u.path[-1] if not u.path.is_empty() else start
	u.goal_elevated = false
	if u.path.is_empty() and grid_ok(_grid_for(u), goal) and goal == start:
		u.goal = goal
	return reached


## True when a standing wall section stands on (or within a tile of) the
## straight line between two tiles: the only case where climbing it can be a
## shortcut. Walks the line in tile steps; a handful of wall_at() calls.
func _wall_on_line(a: Vector2i, b: Vector2i) -> bool:
	var steps := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var c := Vector2i(roundi(lerpf(a.x, b.x, t)), roundi(lerpf(a.y, b.y, t)))
		if wall_at(c):
			return true
	return false


func apply_route(u: Dictionary, path: Array[Vector2i], modes: Array[bool], elevated: bool) -> void:
	u.path = path
	u.path_modes = modes
	u.goal = u.path[-1] if not u.path.is_empty() else tile_of(u)
	u.goal_elevated = elevated


func _goal_failed(u: Dictionary) -> void:
	u.path.clear()
	u.path_modes.clear()
	u.goal = tile_of(u)
	u.goal_elevated = bool(u.get("elevated", false))


# --- Units ------------------------------------------------------------------------

## Adds a unit of type `kind` standing on `tile`. `extra` overrides fields
## (party, cave, home...). Returns the unit Dictionary.
func spawn(kind: String, tile: Vector2i, extra := {}) -> Dictionary:
	var d: Dictionary = defs.get(kind, {})
	var u := {
		"uid": _next_uid, "kind": kind, "side": str(d.get("side", "player")),
		"hp": int(d.get("hp", 10)), "max_hp": int(d.get("hp", 10)),
		"pos": center_of(tile), "goal": tile, "path": [] as Array[Vector2i],
		"path_modes": [] as Array[bool], "waypoints": [] as Array[Dictionary],
		"elevated": false, "goal_elevated": false,
		"order": "idle", "target": 0, "auto": false, "guard": tile, "guard_elevated": false,
		"cooldown": 0.0, "party": 0, "selected": false, "last_combat": -999.0,
		"army": 0,
		"regen_t": 0.0, "walked": 0.0, "face": 1, "cave": "", "home": tile,
		"repath": 0.0, "scan": fmod(_next_uid * 0.07, SCAN),
		# Cosmetic only (impacts.gd): never read by the rules.
		"flash": 0, "kick": Vector2i.ZERO, "kick_t": 0.0,
	}
	if d.get("static", false):
		u["static"] = true
	if d.has("body"):
		u["body"] = int(d.body)
	u.merge(extra, true)
	if u.side == "player":
		u["rank"] = int(u.get("rank", 0))
		u["xp"] = float(u.get("xp", 0.0))
		u["rank_flash"] = 0.0
		if not hp_bonus.is_empty():
			_apply_hp_bonus(u)
	if u.side == "enemy":
		u["base_hp"] = u.max_hp
		u.max_hp = scaled(u.base_hp, enemy_scale * float(u.get("mult", 1.0)))
		u.hp = u.max_hp
	_next_uid += 1
	units.append(u)
	_by_uid[u.uid] = u
	if u.side == "player":
		soldiers_changed.emit(soldier_count())
	return u


## Spawns `count` units of `kind` on free tiles near `near` as one party.
## Returns [] (and spawns nothing) if there isn't room.
func spawn_party(kind: String, count: int, near: Vector2i) -> Array:
	var tiles := free_tiles_near(near, count, [], null, 600, true)
	if tiles.size() < count:
		return []
	var pid := _next_party
	_next_party += 1
	var out := []
	for t in tiles:
		out.append(spawn(kind, t, {"party": pid}))
	return out


## `base` x `k` as a whole number, at least 1 (k == 1.0 gives `base` exactly).
static func scaled(base: int, k: float) -> int:
	if k == 1.0:
		return base
	return maxi(1, roundi(float(base) * k))


## Difficulty changed: every living enemy gets its new max HP and keeps its
## share of HP (rounded, at least 1, never above max). New enemies and every
## hit from now on use `k` too.
func set_enemy_scale(k: float) -> void:
	enemy_scale = k
	for u in units:
		if u.side != "enemy" and not u.has("camp"):
			continue
		var base := int(u.get("base_hp", u.max_hp))
		u["base_hp"] = base
		var new_max := scaled(base, k * float(u.get("mult", 1.0)))
		if new_max == u.max_hp:
			continue
		u.hp = clampi(roundi(float(u.hp) / maxf(u.max_hp, 1) * new_max), 1, new_max)
		u.max_hp = new_max
	queue_redraw()


## Damage one hit of `u` does (enemies: scaled by the difficulty, and by the
## unit's own "mult" when it has one: enemies of a grown map's newer land;
## soldiers: +10% per rank above Recruit).
func damage_of(u: Dictionary) -> int:
	var base := int(def_of(u).get("damage", 1))
	if u.side == "enemy" or u.has("camp"):
		return scaled(base, enemy_scale * float(u.get("mult", 1.0)))
	var rank := int(u.get("rank", 0))
	var k := float(u.get("dmg_mult", 1.0))   # the Night Pelt's bite (wolf.gd)
	return scaled(base, k * (1.0 + rank_per() * rank)) if rank > 0 or k != 1.0 else base


# --- Soldier levels (data/levels.json) -------------------------------------------

## +10% per rank (data), the same for max HP and damage.
func rank_per() -> float:
	return float(levels.get("hp_damage_per_rank", 0.1))


## The rank an XP total has reached (0 = Recruit).
func rank_index(xp: float) -> int:
	var out := 0
	for i in ranks.size():
		if xp + 0.0001 >= float(ranks[i]["xp"]):
			out = i
	return out


func rank_name(u: Dictionary) -> String:
	if ranks.is_empty():
		return ""
	return str(ranks[clampi(int(u.get("rank", 0)), 0, ranks.size() - 1)].get("name", ""))


## Chevrons to draw above the head: 0 (Recruit) to 4 (Champion).
func rank_chevrons(u: Dictionary) -> int:
	if ranks.is_empty():
		return 0
	return clampi(int(u.get("rank", 0)), 0, maxi(0, ranks.size() - 1))


## XP still needed for the next rank, -1 at the top rank.
func xp_next(u: Dictionary) -> float:
	var r := int(u.get("rank", 0))
	if ranks.is_empty() or r >= ranks.size() - 1:
		return -1.0
	return maxf(0.0, float(ranks[r + 1]["xp"]) - float(u.get("xp", 0.0)))


## Max HP the rank alone adds (the tech-tree bonus is added on top).
func max_hp_bonus(u: Dictionary) -> int:
	var rank := int(u.get("rank", 0))
	if rank <= 0:
		return 0
	return roundi(float(def_of(u).get("hp", 10)) * rank_per() * rank)


## XP a kill of `u` is worth: an explicit per-kind value (bosses 60), else
## base_xp scaled by its max HP against a basic raider.
func xp_value(u: Dictionary) -> float:
	var per: Dictionary = levels.get("per_kind", {})
	if per.has(str(u.kind)):
		return float(per[str(u.kind)])
	var base_hp := maxf(float(levels.get("base_hp", 10)), 1.0)
	return float(roundi(float(levels.get("base_xp", 10)) * float(u.max_hp) / base_hp))


## Enemy units that are worth XP: raiders, cave/dungeon enemies, bosses and the
## guards of a HOSTILE camp. Doors/rocks (static), neutral objects and Dusk
## C-ruins' skeleton guards (killing a ruin's guards gives nothing) are not.
func _xp_worthy(u: Dictionary) -> bool:
	if u.get("static", false) or u.has("ruin"):
		return false
	if str(u.get("side", "")) == "enemy":
		return true
	if u.has("camp"):
		return camp_hostile.is_valid() and bool(camp_hostile.call(str(u.camp)))
	return false


func _is_soldier(src: Dictionary) -> bool:
	return not src.is_empty() and str(src.get("side", "")) == "player" \
		and not src.has("wolf") and _by_uid.has(int(src.get("uid", 0)))


## Pay out `enemy`'s XP to the living soldiers that damaged it, by damage dealt
## (rounded to 0.1; a solo killer gets all of it). Dead soldiers get nothing.
func _award_xp(enemy: Dictionary) -> void:
	var total := xp_value(enemy)
	var srcs: Dictionary = enemy.get("xp_src", {})
	if total <= 0.0 or srcs.is_empty():
		return
	var alive := {}
	var sum := 0.0
	for key in srcs:
		var uid := int(key)
		if is_alive(uid):
			alive[uid] = float(srcs[key])
			sum += float(srcs[key])
	if sum <= 0.0:
		return
	_rank_parts.clear()
	for uid in alive:
		var share: float = total if alive.size() == 1 else snapped(total * float(alive[uid]) / sum, 0.1)
		_grant_xp(get_unit(int(uid)), share)
	_flush_ranks()


## Add XP to one soldier (tests and the kill payout); a new rank applies its
## max HP/damage at once, heals by the HP gained, flashes and says so.
func add_xp(u: Dictionary, amount: float) -> void:
	if u.is_empty() or not is_alive(u.uid) or amount <= 0.0:
		return
	_rank_parts.clear()
	_grant_xp(u, amount)
	_flush_ranks()


func _grant_xp(u: Dictionary, amount: float) -> void:
	if u.is_empty() or amount <= 0.0:
		return
	var old := int(u.get("rank", 0))
	u["xp"] = float(u.get("xp", 0.0)) + amount
	var new := rank_index(float(u["xp"]))
	if new <= old:
		return
	u["rank"] = new
	_apply_hp_bonus(u)   # +its HP share, and the soldier heals by that much
	u["rank_flash"] = float(levels.get("flash_seconds", 0.35))
	if vfx != null:
		vfx.emit_level(u)   # the ring of light pixels (vfx.gd; nothing with Effects off)
	_rank_parts.append("%s reached %s!" % [str(def_of(u).get("name", u.kind)), rank_name(u)])
	queue_redraw()


## One message line for every rank-up in this payout ("if several in the same
## tick, one combined line").
func _flush_ranks() -> void:
	if _rank_parts.is_empty():
		return
	var text := " ".join(_rank_parts)
	_rank_parts.clear()
	rank_up.emit(text)


## "Archer  Veteran (60/140 XP)" for the selected-unit info line.
func rank_line(u: Dictionary) -> String:
	var nm := str(def_of(u).get("name", u.kind))
	if ranks.is_empty():
		return nm
	var r := clampi(int(u.get("rank", 0)), 0, ranks.size() - 1)
	var xp := int(float(u.get("xp", 0.0)))
	if r >= ranks.size() - 1:
		return "%s  %s (max, %d XP)" % [nm, rank_name(u), xp]
	return "%s  %s (%d/%d XP)" % [nm, rank_name(u), xp, int(ranks[r + 1]["xp"])]


## Everything needed to rebuild this army exactly (save games).
func save_state() -> Dictionary:
	var list := []
	for u in units:
		list.append(u.duplicate(true))
	return {"units": list, "projectiles": projectiles.duplicate(true),
		"next_uid": _next_uid, "next_party": _next_party, "time": time}


## Old saves: before stage E2 of the enemy overhaul every cave guard and every
## raider was the same `burrowling`. That kind is no longer spawned, so a saved
## one comes back as the unit that does its job now: the Zombie when it guards a
## cave (`cave` set), the Orc Warrior otherwise.
const LEGACY_KINDS := {"burrowling": ["zombie", "orc"]}


## Replace a saved unit's old kind with the one that stands in for it today,
## keeping its place, its share of HP and every order it carries.
func _migrate_legacy_unit(d: Dictionary) -> void:
	var rule: Array = LEGACY_KINDS.get(str(d.get("kind", "")), [])
	if rule.is_empty():
		return
	var new_kind := str(rule[0]) if str(d.get("cave", "")) != "" else str(rule[1])
	if not defs.has(new_kind):
		return
	var hp_def := int(defs[new_kind].get("hp", 10))
	var old_max := maxf(float(d.get("max_hp", hp_def)), 1.0)
	var ratio := clampf(float(d.get("hp", hp_def)) / old_max, 0.0, 1.0)
	var new_max := scaled(hp_def, enemy_scale * float(d.get("mult", 1.0)))
	d["kind"] = new_kind
	d["base_hp"] = hp_def
	d["max_hp"] = new_max
	d["hp"] = clampi(roundi(ratio * new_max), 1, new_max)


## Replace every unit and projectile with the ones in `s` (from save_state).
func load_state(s: Dictionary) -> void:
	units.clear()
	_by_uid.clear()
	projectiles.clear()
	hover_uid = 0
	for u in s.get("units", []):
		var d: Dictionary = u
		_migrate_legacy_unit(d)
		if not defs.has(str(d.kind)):
			# Unknown type (edited file, a unit type that no longer exists): leave
			# it out rather than run it with made-up default stats.
			push_warning("army: skipped saved unit %s of unknown type '%s'" % [d.uid, d.kind])
			continue
		if str(d.get("side", "")) == "player":
			# Version 10: soldiers had no rank or XP. Old files load as Recruit
			# with 0 XP (their max HP already has nothing to remove).
			d["rank"] = clampi(int(d.get("rank", 0)), 0, maxi(0, ranks.size() - 1))
			d["xp"] = float(d.get("xp", 0.0))
			d["rank_flash"] = 0.0
		var path: Array[Vector2i] = []
		path.assign(d.get("path", []))
		d.path = path
		var queued: Array[Dictionary] = []
		for order in d.get("waypoints", []):
			if order is Dictionary and order.get("tile") is Vector2i:
				queued.append(order.duplicate(true))
		d.waypoints = queued
		var modes: Array[bool] = []
		var saved_modes: Array = d.get("path_modes", [])
		for i in path.size():
			modes.append(bool(saved_modes[i]) if i < saved_modes.size() else false)
		d.path_modes = modes
		var was_elevated: bool = bool(d.get("elevated", false))
		# The TILE wins over the stored flag: a save made half-way through a
		# climb carries the flag of the tile the soldier had not reached yet.
		# When they disagree the rest of that old route is dropped, so the
		# soldier stands still and every new order works (no stuck soldiers
		# from saves made before this rule).
		d.elevated = _can_use_walls(d) and wall_at(tile_at(d.pos))
		d.goal_elevated = bool(d.get("goal_elevated", false)) and _can_use_walls(d)
		d.guard_elevated = bool(d.get("guard_elevated", false)) and _can_use_walls(d)
		if d.elevated != was_elevated:
			var no_path: Array[Vector2i] = []
			var no_modes: Array[bool] = []
			d.path = no_path
			d.path_modes = no_modes
			d.goal = tile_at(d.pos)
			d.goal_elevated = d.elevated
		units.append(d)
		_by_uid[d.uid] = d
	for p in s.get("projectiles", []):
		projectiles.append(p)
	_next_uid = maxi(_next_uid, int(s.get("next_uid", 1)))
	_next_party = maxi(_next_party, int(s.get("next_party", 1)))
	time = float(s.get("time", 0.0))
	soldiers_changed.emit(soldier_count())
	selection_changed.emit()
	queue_redraw()


func get_unit(uid: int) -> Dictionary:
	return _by_uid.get(uid, {})


func is_alive(uid: int) -> bool:
	return _by_uid.has(uid)


func soldiers() -> Array:
	return units.filter(func(u): return u.side == "player" and not u.has("wolf"))


func enemies() -> Array:
	return units.filter(func(u): return u.side == "enemy")


func soldier_count() -> int:
	return soldiers().size()


func def_of(u: Dictionary) -> Dictionary:
	return defs.get(u.kind, {})


func hp_text(u: Dictionary) -> String:
	return "%d/%d" % [u.hp, u.max_hp]


## True when the "cur/max" text is drawn above `u` (the bar always is).
## U5 (Dusk A-select): only the inspected unit or a selected one; selected
## soldiers (a flag selection) count as selected.
func shows_hp_text(u: Dictionary) -> bool:
	return show_hp_text and (u.selected or int(u.uid) == inspect_uid)


## The ghost chip of unit `uid` ({} = none): {"frac": old fill, "age": seconds}.
func ghost_of(uid: int) -> Dictionary:
	return ghosts.get(uid, {})


## Reason ("" = fine) for building on `cells`: no building on top of a unit.
func blocks_cells(cells: Array) -> String:
	for u in units:
		if cells.has(tile_of(u)) or cells.has(u.goal):
			return "Units in the way"
	return ""


func damage(t: Dictionary, amount: int, src: Dictionary = {}) -> void:
	if not is_alive(t.uid):
		return
	# A soldier on a standing wall section: every enemy hit (melee, arrow,
	# cleave) lands on the section under it instead. The soldier only becomes
	# a target again once that section is gone and it is on the ground.
	if not src.is_empty() and str(src.get("side", "")) != "player":
		var shelter := shelter_of(t)
		if shelter != GridModel.NO_BUILDING:
			_hit_building(shelter, amount, src)
			return
	if not src.is_empty():
		t["last_hit_side"] = str(src.get("side", ""))
		t["last_hit_uid"] = int(src.get("uid", 0))
	var hide := float(def_of(t).get("hide", 1.0))
	if hide < 1.0 and amount > 0:
		amount = maxi(1, roundi(amount * hide))   # a thick hide (the wolf): HP stays a small whole number
	var before := int(t.hp)
	t.hp = maxi(0, before - amount)
	if before > t.hp and wolf_brain != null and src.has("wolf"):
		wolf_brain.on_dealt(src, t, before - int(t.hp))   # the wolf's spirit (and its life steal)
	# Soldier levels: remember who did the damage (unit id -> HP dealt) so the
	# kill can share the XP out by it. A camp guard counts from the FIRST hit:
	# this same call makes a neutral camp hostile a few lines down.
	if before > t.hp and _is_soldier(src) and not t.get("static", false) \
			and (str(t.get("side", "")) == "enemy" or t.has("camp")):
		var srcs: Dictionary = t.get("xp_src", {})
		var key := str(src.uid)
		srcs[key] = float(srcs.get(key, 0.0)) + float(before - t.hp)
		t["xp_src"] = srcs
	t.last_combat = time
	if t.hp <= 0:
		kill(t)
		return
	# Fight back if standing around.
	if t.order == "idle" and not src.is_empty() and is_alive(src.uid) and not t.get("static", false):
		if t.side == "enemy":
			if inside_leash(t, src.pos):
				t.order = "attack"
				t.target = src.uid
		else:
			t.order = "attack"
			t.target = src.uid
			t.auto = true
	# Camp guards: the whole camp turns hostile and this one hits back.
	if t.has("camp") and not src.is_empty() and is_alive(src.uid) and src.side == "player":
		camp_hit.emit(str(t.camp), src)
		if t.order != "attack":
			t.order = "attack"
			t.target = src.uid
			t.repath = 0.0
	# Raiders (order "raid", never "idle") turn on the soldier who hit them.
	if t.has("raid") and t.order != "attack" and not src.is_empty() and is_alive(src.uid) \
			and src.side == "player":
		t.order = "attack"
		t.target = src.uid
		t.repath = 0.0


func kill(u: Dictionary) -> void:
	if not is_alive(u.uid):
		return
	if _xp_worthy(u):
		_award_xp(u)
	units.erase(u)
	_by_uid.erase(u.uid)
	if hover_uid == u.uid:
		hover_uid = 0
	# Arrows already flying at it keep going to where it stood and vanish
	# there without damage (get_unit fails), so they are left alone.
	unit_died.emit(u)
	if u.side == "player":
		soldiers_changed.emit(soldier_count())
		if u.selected:
			selection_changed.emit()


## Take `u` out of this army WITHOUT a death (it moves to another world).
func remove_unit(u: Dictionary) -> void:
	if not is_alive(u.uid):
		return
	units.erase(u)
	_by_uid.erase(u.uid)
	if hover_uid == u.uid:
		hover_uid = 0
	for p in projectiles.duplicate():
		if p.target == u.uid:
			projectiles.erase(p)
	if u.side == "player":
		soldiers_changed.emit(soldier_count())
		if u.selected:
			selection_changed.emit()


## Bring unit `u` (from another world) in, standing idle on `tile`.
func adopt(u: Dictionary, tile: Vector2i) -> void:
	u.pos = center_of(tile)
	u.goal = tile
	u.guard = tile
	u.home = tile
	u.path = [] as Array[Vector2i]
	u.path_modes = [] as Array[bool]
	u.elevated = false
	u.goal_elevated = false
	u.guard_elevated = false
	u.order = "idle"
	u.target = 0
	u.auto = false
	u.cave = ""
	u.repath = 0.0
	u.flash = 0
	u.kick_t = 0.0
	units.append(u)
	_by_uid[u.uid] = u
	if u.side == "player":
		soldiers_changed.emit(soldier_count())
		if u.selected:
			selection_changed.emit()


func inside_leash(u: Dictionary, p: Vector2) -> bool:
	if u.cave == "" or not leash.has(u.cave):
		return true
	return _in_leash_area(leash[u.cave], p)


# --- Selection and orders --------------------------------------------------------

func selected_units() -> Array:
	return units.filter(func(u): return u.selected)


func clear_selection() -> void:
	var any := false
	for u in units:
		if u.selected:
			u.selected = false
			any = true
	if any:
		selection_changed.emit()


func _select(list: Array, additive: bool) -> void:
	if not additive:
		for u in units:
			u.selected = false
	for u in list:
		u.selected = true
	selection_changed.emit()


## The unit whose body covers world point `p` (side "player"/"enemy"/"" any).
func unit_at(p: Vector2, side := "") -> Dictionary:
	var best := {}
	var best_d := INF
	for u in units:
		if side != "" and u.side != side:
			continue
		if side == "player" and u.has("wolf"):
			continue   # the wolf answers to no one: never picked as a player's unit
		var at := elevated_pos(u)
		var r := Rect2(at - Vector2(6, 11), Vector2(12, 15))
		if r.has_point(p) or tile_of(u) == tile_at(p):
			var d: float = at.distance_to(p)
			if d < best_d:
				best_d = d
				best = u
	return best


## Click selects only the soldier under `p`; otherwise it clears the selection
## (unless additive).
func click_select(p: Vector2, additive := false) -> bool:
	var u := unit_at(p, "player")
	if u.is_empty():
		if not additive:
			clear_selection()
		return false
	_select([u], additive)
	return true


func box_select(rect: Rect2, additive := false) -> void:
	var r := rect.abs()
	_select(soldiers().filter(func(u): return r.grow(2).has_point(elevated_pos(u))), additive)


## Selects every soldier of unit type `kind` ("melee" / "ranged").
func select_kind(kind: String) -> int:
	var list := soldiers().filter(func(u): return u.kind == kind)
	_select(list, false)
	return list.size()


## Right click with soldiers selected: attack the enemy under `p`, else move
## there. Returns "attack", "move" or "".
func order_at(p: Vector2, append_waypoint := false) -> String:
	var sel := selected_units()
	if sel.is_empty():
		return ""
	var e := unit_at(p, "enemy")
	if e.is_empty():
		e = unit_at(p, "neutral")   # map objects (rocks, crates...): break them
	if not e.is_empty():
		order_attack(sel, e)
		return "attack"
	var target := tile_at(p)
	if wall_at(target):
		return _order_wall_move(sel, target, append_waypoint)
	order_move(sel, target, append_waypoint)
	return "move"


func order_attack(list: Array, e: Dictionary) -> void:
	for u in list:
		u.waypoints.clear()
		u.order = "attack"
		u.target = e.uid
		u.auto = false
		u.repath = 0.0
	# Reachability once per order, not every tick: if no soldier in the order
	# can get to (or into range of) the target, say so now and let the ones
	# that are near enough still walk as close as they can.
	if not list.is_empty() and not _any_can_reach(list, e):
		_route_blocked(list[0], e)


## True when at least one of `list` can stand next to / in range of `e`.
func _any_can_reach(list: Array, e: Dictionary) -> bool:
	for u in list:
		var dest := _approach_tile(u, e)
		if dest == NONE:
			continue
		if can_reach(u, dest):
			return true
	return false


## Each unit gets its own free tile near `target` (closest tiles go to the
## closest units), then paths there.
func order_move(list: Array, target: Vector2i, append_waypoint := false) -> void:
	var active: Array = []
	for u in list:
		var busy: bool = u.order != "idle" or is_moving(u) or not u.waypoints.is_empty()
		if append_waypoint and busy:
			u.waypoints.append({"tile": target, "elevated": false})
		else:
			u.waypoints.clear()
			active.append(u)
	if active.is_empty():
		return
	var ids := active.map(func(u): return u.uid)
	var goals := free_tiles_near(target, active.size(), ids, null, 600, true)
	var left := active.duplicate()
	for g in goals:
		var best: Dictionary = left[0]
		for u in left:
			if u.pos.distance_to(center_of(g)) < best.pos.distance_to(center_of(g)):
				best = u
		left.erase(best)
		best.order = "move"
		best.target = 0
		best.auto = false
		_set_goal(best, g)
		best.guard = best.goal
	for u in left:   # no room at all: stay put
		u.order = "idle"
		u.waypoints.clear()
		u.path.clear()
		u.path_modes.clear()
		u.goal = tile_of(u)
		u.goal_elevated = bool(u.get("elevated", false))


## Right-clicking a connected wall component gives each player soldier one
## unique section. A queued wall click reserves its section until it is used.
func _order_wall_move(list: Array, target: Vector2i, append_waypoint := false) -> String:
	var climbers := list.filter(func(u): return _can_use_walls(u))
	var ground_units := list.filter(func(u): return not _can_use_walls(u))
	if not ground_units.is_empty():
		order_move(ground_units, target, append_waypoint)
	if climbers.is_empty():
		return "move"
	var selected_ids: Array = list.map(func(u): return u.uid)
	var component := wall_component(target)
	var candidates: Array[Vector2i] = []
	for cell in component:
		var claimed := claimed_by(cell)
		if claimed == 0 or (not append_waypoint and selected_ids.has(claimed)):
			candidates.append(cell)
	candidates.sort_custom(func(a, b):
		return absi(a.x - target.x) + absi(a.y - target.y) < absi(b.x - target.x) + absi(b.y - target.y))
	var assigned := 0
	for u in climbers:
		var busy: bool = u.order != "idle" or is_moving(u) or not u.waypoints.is_empty()
		var queue_order := append_waypoint and busy
		var best_index := -1
		var best_cost := 2147483647
		for i in candidates.size():
			if claimed_by(candidates[i], u.uid) != 0:
				continue
			var route := _hybrid_route(u, candidates[i], true)
			var click_distance := absi(candidates[i].x - target.x) + absi(candidates[i].y - target.y)
			var cost: int = click_distance * 100 + route.path.size()
			if route.found and cost < best_cost:
				best_cost = cost
				best_index = i
		if best_index < 0:
			if queue_order:
				continue
			u.path.clear()
			u.path_modes.clear()
			u.order = "idle"
			u.target = 0
			u.goal = tile_of(u)
			u.goal_elevated = bool(u.get("elevated", false))
			continue
		var goal: Vector2i = candidates[best_index]
		candidates.remove_at(best_index)
		if queue_order:
			u.waypoints.append({"tile": goal, "elevated": true})
			assigned += 1
			continue
		u.waypoints.clear()
		u.order = "move"
		u.target = 0
		u.auto = false
		_set_goal(u, goal, true)
		u.guard = u.goal
		u.guard_elevated = true
		assigned += 1
	if assigned == 0:
		return "wall_full" if candidates.is_empty() else "wall_no_access"
	return "wall_partial" if assigned < climbers.size() else "wall"


# --- Simulation -----------------------------------------------------------------

func _process(delta: float) -> void:
	if not animate:
		return
	_fx_tick(delta)
	step(delta)
	queue_redraw()


## Count down the cosmetic hit flash (frames) and knockback (seconds) that
## impacts.gd sets on struck units. Never touches positions or rules.
func _fx_tick(delta: float) -> void:
	for u in units:
		if u.get("flash", 0) > 0:
			u.flash -= 1
		if u.get("kick_t", 0.0) > 0.0:
			u.kick_t = maxf(0.0, u.kick_t - delta)
	# U5 ghost chip (cosmetic, never read by the rules): a unit showing HP
	# digits that loses HP keeps the lost part of its bar, lighter, for
	# GHOST_SECONDS. Reduce motion: no chip, the bar just drops.
	var prev := {}
	for u in units:
		if not shows_hp_text(u):
			continue
		var frac := float(u.hp) / maxf(float(u.max_hp), 1.0)
		var was = _ghost_prev.get(int(u.uid), -1.0)
		if was >= 0.0 and frac < float(was) - 0.0001 and u.hp > 0:
			if Look.motion():
				ghosts[int(u.uid)] = {"frac": float(was), "age": 0.0}
			else:
				ghosts.erase(int(u.uid))
		prev[int(u.uid)] = frac
	_ghost_prev = prev
	for id in ghosts.keys():
		if not prev.has(id):
			ghosts.erase(id)
			continue
		ghosts[id]["age"] = float(ghosts[id].get("age", 0.0)) + delta
		if float(ghosts[id]["age"]) >= GHOST_SECONDS:
			ghosts.erase(id)


## Draw offset of the 1 px knockback (zero when none).
static func kick_offset(u: Dictionary) -> Vector2:
	return Vector2(u.get("kick", Vector2i.ZERO)) if u.get("kick_t", 0.0) > 0.0 else Vector2.ZERO


## Camp id -> true: that camp's guards skip their turn (camps.gd puts a camp
## of a grown map's newer land to sleep while nobody is near it and it is off
## screen; growing map chat, step 6: patrolling guards were the biggest
## per-frame cost of a big land).
var asleep := {}


## Set once per step: true when at least one player unit stands on a standing
## wall section. Enemies skip the wall-siege search while it is false, so a
## town with nobody on the walls pays nothing for the sheltered rule.
var _shelter_any := false


## Advance everything by `delta` seconds (tests call this directly).
func step(delta: float) -> void:
	time += delta
	_shelter_any = false
	for v in units:
		if shelter_of(v) != GridModel.NO_BUILDING:
			_shelter_any = true
			break
	for u in units.duplicate():
		if not is_alive(u.uid):
			continue
		u.cooldown = maxf(0.0, u.cooldown - delta)
		if u.get("rank_flash", 0.0) > 0.0:
			u.rank_flash = maxf(0.0, u.rank_flash - delta)
		if u.get("static", false):
			continue
		if not asleep.is_empty() and u.has("camp") and asleep.has(u.camp):
			continue
		if u.get("windup", 0.0) > 0.0:
			u.windup -= delta
			if u.windup <= 0.0:
				u.windup = 0.0
				_release_swing(u)
			continue
		if u.get("stun", 0.0) > 0.0:
			u.stun = maxf(0.0, u.stun - delta)   # stunned (the wolf's stomp): no turn at all
			continue
		if u.has("wolf") and wolf_brain != null:
			wolf_brain.think(u, delta)
		elif u.side == "player":
			_think_soldier(u, delta)
		elif u.has("camp"):
			_think_camp(u, delta)
		elif u.has("raid"):
			_think_raider(u, delta)
		else:
			_think_enemy(u, delta)
		if is_alive(u.uid):
			_move(u, delta)
			_regen(u, delta)
	_tick_towers(delta)
	_step_projectiles(delta)


## Watchtowers shoot the nearest raider inside their range (never cave
## monsters or camp guards), one arrow per cooldown.
func _tick_towers(delta: float) -> void:
	if tower_cd.is_empty():
		return
	for id in tower_cd.keys():
		var info := model.get_building(int(id))
		var tw: Dictionary = catalog.get_type(str(info.get("type", ""))).get("tower", {})
		if tw.is_empty():
			tower_cd.erase(id)
			continue
		var cd := float(tower_cd[id]) - delta
		if cd > 0.0:
			tower_cd[id] = cd
			continue
		var from := Vector2(info.origin * TILE) + Vector2(info.size * TILE) / 2.0
		var reach := float(tw.get("range", 5)) * TILE
		if walls_enabled:
			reach = Weather.shrink_ranged_range(reach, float(defs.get("melee", {}).get("range", 1.5)) * TILE)   # Dusk A-weather: fog
		var best := {}
		var best_d := reach
		for o in units:
			if o.side != "enemy" or not o.has("raid") or o.get("raid_state", "") == "leave":
				continue
			var dd: float = from.distance_to(o.pos)
			if dd <= best_d:
				best_d = dd
				best = o
		if best.is_empty():
			tower_cd[id] = 0.0
			continue
		tower_cd[id] = float(tw.get("cooldown", 1.4))
		var start := from + Vector2(0, -5)
		projectiles.append({"pos": start, "start": start, "target": best.uid,
			"aim": best.pos + Vector2(0, -4), "dmg": int(tw.get("damage", 2)),
			"speed": float(tw.get("projectile_speed", 110)), "from": 0,
			"dir": (best.pos - from).normalized(), "sprite": "arrow"})
		shot.emit({"kind": "ranged", "pos": from}, best)   # a stand-in shooter for the sound


func _nearest_foe(u: Dictionary, radius_px: float, filter: Callable = Callable()) -> Dictionary:
	var best := {}
	var best_d := radius_px
	for o in units:
		if o.side == u.side or o.get("static", false):
			continue
		# A soldier on a standing wall section is not a target: the section
		# under it is (see _nearest_sheltered / _siege_wall).
		if _shelter_any and u.side != "player" and shelter_of(o) != GridModel.NO_BUILDING:
			continue
		if o.side == "neutral" and not (u.side == "player" and _camp_is_hostile(o)):
			continue   # calm camp guards (map objects are static anyway)
		# Raiders never fight a neutral camp's guards or an enemy camp's: they
		# only go for the player (Jamie, 2026-12-14).
		if u.has("raid") and o.has("camp"):
			continue
		if filter.is_valid() and not filter.call(o):
			continue
		var d: float = u.pos.distance_to(o.pos)
		if d <= best_d:
			best_d = d
			best = o
	return best


func _camp_is_hostile(u: Dictionary) -> bool:
	return u.has("camp") and camp_hostile.is_valid() and bool(camp_hostile.call(str(u.camp)))


## Camp guard: patrol the ring; when the camp is hostile, fight player units
## inside the leash. A guard never fights raiders (Jamie, 2026-12-14).
func _think_camp(u: Dictionary, delta: float) -> void:
	var hostile := _camp_is_hostile(u)
	if u.order == "attack":
		var t := get_unit(u.target)
		if t.is_empty() or not hostile or not inside_leash(u, t.pos):
			u.order = "patrol"
			u.target = 0
			u.path.clear()
			u.goal = tile_of(u)
		else:
			_engage(u, t, delta)
			return
	if hostile:
		u.scan -= delta
		if u.scan <= 0.0:
			u.scan = SCAN
			var t := _nearest_foe(u, float(def_of(u).get("aggro", 4)) * TILE,
				func(o): return inside_leash(u, o.pos) and o.side == "player")
			if not t.is_empty():
				u.order = "attack"
				u.target = t.uid
				u.repath = 0.0
				return
		# A player soldier on a wall section in reach: break the section.
		if _siege_wall(u, delta, float(def_of(u).get("aggro", 4)) * TILE,
				func(o): return inside_leash(u, o.pos) and o.side == "player"):
			return
	_patrol(u)


## Next waypoint of `u.patrol` once the last one is reached (skips taken or
## unreachable ones).
func _patrol(u: Dictionary) -> void:
	u.order = "patrol"
	var pts: Array = u.get("patrol", [])
	if pts.is_empty() or is_moving(u):
		return
	for _i in pts.size():
		u.wp = (int(u.get("wp", 0)) + 1) % pts.size()
		var g: Vector2i = pts[u.wp]
		if g == tile_of(u) or claimed_by(g, u.uid) != 0:
			continue
		var path := path_for(u, g)
		if path.is_empty():
			continue
		_set_goal(u, g)
		return


func _think_soldier(u: Dictionary, delta: float) -> void:
	var d := def_of(u)
	match u.order:
		"move":
			if u.path.is_empty() and u.pos.distance_to(center_of(u.goal)) < 0.5:
				if not _advance_queued_move(u):
					u.order = "idle"
					u.guard = u.goal
					u.guard_elevated = bool(u.get("goal_elevated", false))
		"attack":
			var t := get_unit(u.target)
			if u.auto and holds_wall(u):
				_hold_wall(u, t)      # an archer on the wall does not chase
				return
			var defending: bool = u.auto and bool(u.get("defending", false))
			if t.is_empty():
				if defending:
					# Next raider in reach, else back to the post.
					var next := _raider_to_defend(u)
					if not next.is_empty():
						u.target = next.uid
						u.repath = 0.0
						return
					u.defending = false
					_return_to_guard(u)
					return
				_go_idle(u)
				return
			var leash := (defend_radius + 3.0) if defending else (float(d.get("aggro", 4)) + 3.0)
			if u.auto and t.pos.distance_to(center_of(u.guard)) > leash * TILE:
				u.defending = false
				_return_to_guard(u)   # don't chase forever
				return
			_engage(u, t, delta)
		_:
			u.scan -= delta
			if u.scan <= 0.0:
				u.scan = SCAN
				if holds_wall(u):
					# On the wall: only what it can hit from where it stands.
					var w := _foe_in_reach(u)
					if not w.is_empty():
						u.order = "attack"
						u.target = w.uid
						u.auto = true
						u.defending = false
						u.repath = 0.0
					return
				var t := _nearest_foe(u, float(d.get("aggro", 4)) * TILE)
				var defending := false
				if t.is_empty() and defend_radius > 0.0:
					t = _raider_to_defend(u)
					defending = not t.is_empty()
				if not t.is_empty():
					u.order = "attack"
					u.target = t.uid
					u.auto = true
					u.defending = defending
					u.repath = 0.0


## The nearest raider (not one that is leaving) that is within defend_radius of
## this idle soldier's post, or marching on a building that close to it.
func _raider_to_defend(u: Dictionary) -> Dictionary:
	if defend_radius <= 0.0:
		return {}
	var post := center_of(u.guard)
	var reach := defend_radius * TILE
	var best := {}
	var best_d := INF
	for o in units:
		if o.side != "enemy" or not o.has("raid_state") or o.raid_state == "leave":
			continue
		var d: float = o.pos.distance_to(post)
		var near := d <= reach
		if not near and int(o.get("raid", -1)) > 0 and model != null:
			var b: Dictionary = model.get_building(int(o.raid))
			if not b.is_empty():
				near = ((Vector2(b.origin) + Vector2(b.size) / 2.0) * TILE).distance_to(post) <= reach
		if near and d < best_d:
			best_d = d
			best = o
	return best


func _go_idle(u: Dictionary) -> void:
	if not u.waypoints.is_empty() and _advance_queued_move(u):
		return
	u.order = "idle"
	u.target = 0
	u.auto = false
	if u.path.is_empty():
		u.guard = u.goal
		u.guard_elevated = bool(u.get("goal_elevated", false))


## Start the next saved/queued movement destination after the current order.
## Unreachable destinations are discarded so later waypoints remain usable.
func _advance_queued_move(u: Dictionary) -> bool:
	while not u.waypoints.is_empty():
		var item: Dictionary = u.waypoints.pop_front()
		var target: Vector2i = item.tile
		var elevated := bool(item.get("elevated", false)) and wall_at(target)
		var candidates: Array[Vector2i] = []
		if elevated:
			for cell in wall_component(target):
				if claimed_by(cell, u.uid) == 0:
					candidates.append(cell)
			candidates.sort_custom(func(a, b):
				return absi(a.x - target.x) + absi(a.y - target.y) < absi(b.x - target.x) + absi(b.y - target.y))
		else:
			candidates = free_tiles_near(target, 1, [u.uid], null, 600, true)
		for goal in candidates:
			var route_ok := false
			if _can_use_walls(u):
				route_ok = bool(_hybrid_route(u, goal, elevated).found)
			else:
				var path := path_for(u, goal)
				route_ok = (goal == tile_of(u) and path.is_empty()) or (not path.is_empty() and path[-1] == goal)
			if not route_ok:
				continue
			u.order = "move"
			u.target = 0
			u.auto = false
			if not _set_goal(u, goal, elevated):
				continue
			u.guard = u.goal
			u.guard_elevated = elevated
			return true
	return false


func _return_to_guard(u: Dictionary) -> void:
	var g: Vector2i = u.guard
	var guard_elevated: bool = bool(u.get("guard_elevated", false)) and wall_at(g)
	if guard_elevated and claimed_by(g, u.uid) != 0:
		var best := NONE
		var best_d := INF
		for c in wall_component(g):
			if claimed_by(c, u.uid) != 0:
				continue
			var d := center_of(c).distance_to(u.pos)
			if d < best_d:
				best_d = d
				best = c
		if best == NONE:
			_go_idle(u)
			return
		g = best
	elif not guard_elevated and claimed_by(g, u.uid) != 0:
		var free := free_tiles_near(g, 1, [u.uid], _grid_for(u))
		if free.is_empty():
			_go_idle(u)
			return
		g = free[0]
	u.order = "move" if u.side == "player" else "return"
	u.target = 0
	u.auto = false
	_set_goal(u, g, guard_elevated)


func _think_enemy(u: Dictionary, delta: float) -> void:
	var d := def_of(u)
	match u.order:
		"attack":
			var t := get_unit(u.target)
			if t.is_empty() or not inside_leash(u, t.pos):
				_go_home(u)
				return
			if shelter_of(t) != GridModel.NO_BUILDING:
				# It climbed onto a standing wall: drop it and break the
				# section instead (the scan below picks the wall).
				u.order = "idle"
				u.target = 0
				u.path.clear()
				u.path_modes.clear()
				u.goal = tile_of(u)
				u.repath = 0.0
				return
			_engage(u, t, delta)
		"return":
			if u.path.is_empty() and u.pos.distance_to(center_of(u.goal)) < 0.5:
				u.order = "idle"
		_:
			u.scan -= delta
			if u.scan <= 0.0:
				u.scan = SCAN
				var t := _nearest_foe(u, float(d.get("aggro", 4)) * TILE,
					func(o): return inside_leash(u, o.pos))
				if not t.is_empty():
					u.order = "attack"
					u.target = t.uid
					u.repath = 0.0
					return
			# No soldier on the ground in reach: break the wall under one on
			# top (false when that section cannot be reached -> stay home).
			_siege_wall(u, delta, float(d.get("aggro", 4)) * TILE,
				func(o): return inside_leash(u, o.pos))


# --- Raiders ------------------------------------------------------------------

func _think_raider(u: Dictionary, delta: float) -> void:
	var d := def_of(u)
	if u.order == "attack":
		var t := get_unit(u.target)
		if t.is_empty() or shelter_of(t) != GridModel.NO_BUILDING \
				or t.pos.distance_to(u.pos) > (float(d.get("aggro", 4)) + 3.0) * TILE:
			# The soldier climbed onto a standing wall: back to raiding, and the
			# scan below turns the section under it into the target.
			u.order = "raid"
			u.target = 0
			u.repath = 0.0
			u.path.clear()
			u.goal = tile_of(u)
		else:
			_engage(u, t, delta)
			return
	u.scan -= delta
	if u.scan <= 0.0:
		u.scan = SCAN
		var t := _nearest_foe(u, raid_notice * TILE)
		if not t.is_empty():
			u.order = "attack"
			u.target = t.uid
			u.repath = 0.0
			return
	if u.raid_state == "leave":
		_retreat_raider(u, delta)
		return
	# Someone on a standing wall section is shooting from above: break that
	# section (the building raid below takes over from here).
	var sh := _nearest_sheltered(u, (raid_notice + float(d.get("aggro", 4))) * TILE)
	if not sh.is_empty() and int(sh.wall) != int(u.raid):
		if not u.has("raid_main"):
			u.raid_main = u.raid
		u.raid = int(sh.wall)
		u.raid_stuck = 0.0
		u.path.clear()
		u.repath = 0.0
		return
	var info: Dictionary = model.get_building(int(u.raid))
	if info.is_empty() and u.has("raid_main") and not model.get_building(int(u.raid_main)).is_empty():
		# The wall or gate this raider was breaking is gone: back to its real target.
		u.raid = u.raid_main
		u.erase("raid_main")
		u.path.clear()
		u.repath = 0.0
		u.raid_stuck = 0.0
		info = model.get_building(int(u.raid))
	if info.is_empty():
		# Target fell: the next nearest player building to where this raider
		# entered (Jamie, 2026-12-14); none left -> walk home.
		var next := GridModel.NO_BUILDING
		if raid_target.is_valid():
			next = int(raid_target.call(Vector2i(u.raid_home)))
		if next != GridModel.NO_BUILDING:
			u.raid = next
			u.erase("raid_main")
			u.path.clear()
			u.repath = 0.0
			u.raid_stuck = 0.0
			info = model.get_building(next)
		if info.is_empty():
			u.raid_state = "leave"
			u.repath = 0.0
			return
	var rng := building_range_of(u) * TILE
	if building_distance(u.pos, info) <= rng:
		if not u.path.is_empty():
			# In range mid-path: stop here only if no one else claims this
			# tile (like _engage), else walk on to the free tile picked.
			var cur := tile_of(u)
			if grid_ok(_grid_for(u), cur) and claimed_by(cur, u.uid) == 0 \
					and building_distance(center_of(cur), info) <= rng:
				u.path.clear()
				u.goal = cur
		if u.path.is_empty() and u.cooldown <= 0.0 and not is_moving(u):
			_attack_building(u, int(u.raid), info)
		return
	u.repath -= delta
	if u.path.is_empty() or u.repath <= 0.0:
		u.repath = REPATH
		var dest := building_approach_tile(u, info)
		# No reachable tile to stand on at all (an archer's building range is
		# short, so a house inside a wall ring gives none) counts as sealed:
		# a walled-in raider breaks a wall rather than walking away.
		var sealed := walls_enabled and (dest == NONE or _sealed_off(u, dest))
		if sealed and not u.has("raid_main"):
			# Walled in: no way to its building. After a moment it picks the
			# nearest wall or gate it can reach and breaks that first.
			u.raid_stuck = float(u.get("raid_stuck", 0.0)) + REPATH
			if u.raid_stuck >= BREACH_AFTER:
				var wall_id := _breach_target(u)
				if wall_id != 0:
					u.raid_main = u.raid
					u.raid = wall_id
					u.raid_stuck = 0.0
					u.path.clear()
					u.repath = 0.0
					return
		if dest == NONE or (dest != tile_of(u) and path_for(u, dest).is_empty()):
			u.raid_stuck = float(u.get("raid_stuck", 0.0)) + REPATH
			if u.raid_stuck >= 10.0:
				u.raid_state = "leave"
				u.repath = 0.0
			return
		if not sealed:
			u.raid_stuck = 0.0
		if dest != u.goal or u.path.is_empty():
			_set_goal(u, dest)


## True when raider `u` has no way to the free tile `dest` (walls and gates are
## solid for it): the path found only gets part of the way.
func _sealed_off(u: Dictionary, dest: Vector2i) -> bool:
	if dest == NONE:
		return false
	if dest == tile_of(u):
		return false
	var p := path_for(u, dest)
	return p.is_empty() or p[-1] != dest


## The nearest unit of the other side that is standing on a standing wall
## section: {"unit": u, "wall": building id}, {} when there is none.
func _nearest_sheltered(u: Dictionary, radius_px: float, filter: Callable = Callable()) -> Dictionary:
	var best := {}
	if not _shelter_any:
		return best
	var best_d := radius_px
	for o in units:
		if o.side == u.side or o.get("static", false):
			continue
		var wall_id := shelter_of(o)
		if wall_id == GridModel.NO_BUILDING:
			continue
		if filter.is_valid() and not filter.call(o):
			continue
		var d: float = u.pos.distance_to(o.pos)
		if d <= best_d:
			best_d = d
			best = {"unit": o, "wall": wall_id}
	return best


## Enemy `u` wants a soldier standing on a standing wall section: walk up to
## that section and hit it (melee closes in, ranged shoots from its range).
## Returns true while it is doing that, false when it cannot get there (then
## the caller picks another target as before, so nobody waits forever).
func _siege_wall(u: Dictionary, delta: float, radius_px: float, filter: Callable = Callable()) -> bool:
	var sh := _nearest_sheltered(u, radius_px, filter)
	if sh.is_empty():
		return false
	var id := int(sh.wall)
	var info := model.get_building(id)
	if info.is_empty():
		return false
	var rng := building_range_of(u) * TILE
	if building_distance(u.pos, info) <= rng:
		if not u.path.is_empty():
			# In range mid-path: stop here only on a free tile (like _engage).
			var cur := tile_of(u)
			if grid_ok(_grid_for(u), cur) and claimed_by(cur, u.uid) == 0 \
					and building_distance(center_of(cur), info) <= rng:
				u.path.clear()
				u.path_modes.clear()
				u.goal = cur
		if u.path.is_empty() and u.cooldown <= 0.0 and not is_moving(u):
			_attack_building(u, id, info)
		return true
	u.repath -= delta
	if u.path.is_empty() or u.repath <= 0.0:
		u.repath = REPATH
		var dest := building_approach_tile(u, info)
		if dest == NONE or (dest != tile_of(u) and path_for(u, dest).is_empty()):
			return false
		if dest != u.goal or u.path.is_empty():
			_set_goal(u, dest)
	return true


## True when a living neutral camp built (owns) any tile of building `info`.
func camp_owns_building(_id: int, info: Dictionary) -> bool:
	if not camp_owns_cell.is_valid():
		return false
	for cell in model.footprint(info.origin, info.size):
		if bool(camp_owns_cell.call(cell)):
			return true
	return false


## Id of the wall or gate nearest to raider `u` that it can walk up to (0 = none).
func _breach_target(u: Dictionary) -> int:
	var all := model.buildings_view()
	var walls: Array = []
	for id in all:
		if catalog.get_type(all[id].type).get("wall", false):
			walls.append(id)
	walls.sort_custom(func(a, b):
		var da: float = building_distance(u.pos, all[a])
		var db: float = building_distance(u.pos, all[b])
		return da < db if da != db else int(a) < int(b))
	for id in walls.slice(0, 12):
		if camp_owns_building(id, all[id]):
			continue   # a camp's wall is never the raiders' to break
		var tile := building_approach_tile(u, all[id])
		if tile == NONE:
			continue
		if tile == tile_of(u):
			return int(id)
		var p := path_for(u, tile)
		if not p.is_empty() and p[-1] == tile:
			return int(id)
	return 0


func _retreat_raider(u: Dictionary, delta: float) -> void:
	var home: Vector2i = u.raid_home
	if maxi(absi(tile_of(u).x - home.x), absi(tile_of(u).y - home.y)) <= 1 and not is_moving(u):
		if u.get("raid_from_cave", false):
			for key in ["raid", "raid_home", "raid_cave", "raid_from_cave", "raid_state", "raid_stuck", "raid_main"]:
				u.erase(key)
			u.order = "idle"
			u.target = 0
			u.path.clear()
			u.path_modes.clear()
			u.goal = tile_of(u)
			return
		remove_unit(u)
		raider_left.emit(u)
		return
	u.repath = float(u.get("repath", 0.0)) - delta
	if not u.path.is_empty() and u.repath > 0.0:
		return
	if u.repath > 0.0:
		return
	u.repath = REPATH * 2.0
	var candidates := free_tiles_near(home, 1, [u.uid], null, 600, true)
	if walkable(home) and claimed_by(home, u.uid) == 0:
		candidates.push_front(home)
	for goal in candidates:
		if goal != tile_of(u) and path_for(u, goal).is_empty():
			continue
		_set_goal(u, goal)
		return
	u.raid_stuck = float(u.get("raid_stuck", 0.0)) + REPATH * 2.0
	if u.raid_stuck >= 20.0:
		remove_unit(u)
		raider_left.emit(u)


## The range (tiles) `u` hits a building or a wall section from: its own
## `building_range` when its data has one, else its normal `range` (so every
## other unit is unchanged). A soldier is still fought at `range`: an orc archer
## shoots a man 4.5 tiles away but has to walk up to a wall, so a wall keeps the
## houses behind it safe.
func building_range_of(u: Dictionary) -> float:
	var d := def_of(u)
	return float(d.get("building_range", d.get("range", 1.5)))


## Distance (px) from world point `p` to the nearest edge of a building.
static func building_distance(p: Vector2, info: Dictionary) -> float:
	if info.is_empty():
		return INF
	var r := Rect2(Vector2(info.origin * TILE), Vector2(info.size * TILE))
	return p.distance_to(p.clamp(r.position, r.end))


## Free tile from which `u` can hit building `info`, nearest to `u`: the tiles
## its building range covers (`building_range_of`), so an archer raider walks up
## to a wall instead of stopping out of reach of the house behind it.
func building_approach_tile(u: Dictionary, info: Dictionary) -> Vector2i:
	var g := _grid_for(u)
	var rng := building_range_of(u) * TILE
	var reach := ceili(rng / TILE)
	var best := NONE
	var best_d := INF
	var claims := claims_except(u.uid)
	for y in range(info.origin.y - reach, info.origin.y + info.size.y + reach):
		for x in range(info.origin.x - reach, info.origin.x + info.size.x + reach):
			var c := Vector2i(x, y)
			if not grid_ok(g, c) or building_distance(center_of(c), info) > rng - 1.0:
				continue
			if claims.has(c):
				continue
			var dist: float = center_of(c).distance_to(u.pos)
			if dist < best_d:
				best_d = dist
				best = c
	return best


func _attack_building(u: Dictionary, id: int, info: Dictionary) -> void:
	var d := def_of(u)
	u.cooldown = float(d.get("cooldown", 1.0))
	u.last_combat = time
	var r := Rect2(Vector2(info.origin * TILE), Vector2(info.size * TILE))
	var aim: Vector2 = u.pos.clamp(r.position, r.end)
	if aim.x != u.pos.x:
		u.face = 1 if aim.x > u.pos.x else -1
	if d.has("projectile"):
		var start: Vector2 = u.pos + Vector2(0, -5)
		projectiles.append({"pos": start, "start": start, "target": 0, "bld": id,
			"aim": aim, "dmg": damage_of(u), "speed": float(d.get("projectile_speed", 100)),
			"from": u.uid, "dir": (aim - u.pos).normalized(), "sprite": str(d.projectile)})
		shot.emit(u, {})
	else:
		_hit_building(id, damage_of(u), u)


func _hit_building(id: int, dmg: int, src: Dictionary) -> void:
	if model.get_building(id).is_empty():
		return
	building_struck.emit(id, src)
	if building_hp:
		building_hp.damage(id, dmg)


func _go_home(u: Dictionary) -> void:
	u.guard = u.home
	_return_to_guard(u)


## An archer standing on a wall section (Stone Wall, Gate: anything `wall_at`)
## holds it: it shoots what is in range and never walks off on its own to
## chase, auto-defend or follow a target out of range. Melee units and archers
## on the ground are unchanged. (Jamie, 2026-12-06: "archers leave the wall to
## attack enemies, I want them to sit there and attack and not jump down and
## die.") A player order still moves it: `order_move` and `order_attack` both
## clear `u.auto`, which is what gates this.
func holds_wall(u: Dictionary) -> bool:
	return u.side == "player" and u.kind == "ranged" and bool(u.get("elevated", false)) \
		and u.path.is_empty() and wall_at(tile_of(u))


## The nearest foe this wall-holding archer can hit without moving (its own
## attack range from the wall top, bonus included: no invented extra range).
func _foe_in_reach(u: Dictionary) -> Dictionary:
	var best := {}
	var best_d := INF
	var from := elevated_pos(u)
	for o in units:
		if o.side == u.side or o.get("static", false):
			continue
		if o.side == "neutral" and not _camp_is_hostile(o):
			continue   # calm camp guards, as _nearest_foe
		var d: float = from.distance_to(elevated_pos(o))
		if d <= attack_range(u, o) and d < best_d:
			best_d = d
			best = o
	return best


## Keep a wall-holding archer on its section: shoot if the target is in reach,
## otherwise wait. Never takes a step.
func _hold_wall(u: Dictionary, t: Dictionary) -> void:
	if not u.path.is_empty():
		u.path.clear()
		u.path_modes.clear()
		u.goal = tile_of(u)
		u.goal_elevated = true
	var in_reach := not t.is_empty() \
		and elevated_pos(u).distance_to(elevated_pos(t)) <= attack_range(u, t)
	if in_reach:
		if u.cooldown <= 0.0:
			_attack(u, t)
		return
	u.order = "idle"
	u.target = 0
	u.auto = false
	u.defending = false
	u.guard = tile_of(u)
	u.guard_elevated = true


## Get in range of `t` and hit it.
func _engage(u: Dictionary, t: Dictionary, delta: float) -> void:
	var d := def_of(u)
	var rng := attack_range(u, t)
	var min_r := float(d.get("min_range", 0.0)) * TILE
	var g := _grid_for(u)
	var dist: float = elevated_pos(u).distance_to(elevated_pos(t))
	if min_r > 0.0 and dist < min_r:
		# Too close (mage): step back to a tile in range but far enough away;
		# with nowhere to go, fight from here.
		u.repath -= delta
		if u.path.is_empty() or u.repath <= 0.0:
			u.repath = REPATH
			var away := _approach_tile(u, t)
			if away != NONE and away != tile_of(u):
				_set_goal(u, away)
			elif u.path.is_empty() and u.cooldown <= 0.0 and dist <= rng:
				_attack(u, t)
		return
	if dist <= rng:
		if not u.path.is_empty():
			var cur := tile_of(u)
			var cd := position_at(cur, bool(u.get("elevated", false))).distance_to(elevated_pos(t))
			var current_ok := wall_at(cur) if u.get("elevated", false) else grid_ok(g, cur)
			if current_ok and claimed_by(cur, u.uid) == 0 and cd <= rng and cd >= min_r:
				u.path.clear()
				u.path_modes.clear()
				u.goal = cur
				u.goal_elevated = bool(u.get("elevated", false))
		if u.path.is_empty() and u.cooldown <= 0.0:
			_attack(u, t)
		return
	u.repath -= delta
	if not u.path.is_empty() and u.repath > 0.0:
		return                       # still walking: plan again on arrival or at REPATH
	if u.repath > 0.0 and bool(u.get("plan_failed", false)):
		# The last plan found nowhere to go. Standing still the path is empty,
		# so the wait above never held and the plan ran again EVERY tick
		# (pacing bot, 2026-12-14: 42 soldiers at a sealed glacier_teeth cave,
		# 25,200 failed plans a game minute). A new order sets repath to 0.
		return
	var dest := _approach_tile(u, t)
	if dest == NONE or (dest == u.goal and not u.path.is_empty()):
		u.repath = REPATH
		u["plan_failed"] = dest == NONE
		return
	u.repath = REPATH
	u["plan_failed"] = false
	if not _set_goal(u, dest, wall_at(dest)) and u.path.is_empty():
		# Nowhere closer to stand: wait before searching again, and tell the
		# player why (once, not every retry).
		u.repath = REPATH_FAILED
		u["plan_failed"] = true
		_route_blocked(u, t)


## True when `u` can reach `goal` at all: a complete ground path, or a
## wall-climb route when `goal` is a wall section. (A partial ground path does
## NOT count: the soldier would only get nearer.)
func can_reach(u: Dictionary, goal: Vector2i) -> bool:
	if wall_at(goal):
		if not _can_use_walls(u):
			return false
		return _hybrid_route(u, goal, true).found
	var path := path_for(u, goal)
	if path.is_empty():
		return goal == tile_of(u)
	return path[-1] == goal


## How often (seconds of game time) one soldier may report the same blocked
## route, so a stuck chase does not fill the status line.
const BLOCKED_SAY := 6.0

var _blocked_at: Dictionary = {}


## Says once (per BLOCKED_SAY) that `u` cannot get to `t`.
func _route_blocked(u: Dictionary, t: Dictionary) -> void:
	if u.side != "player" or u.get("auto", false):
		return                   # idle defenders are not the player's order
	var last := float(_blocked_at.get(u.uid, -1e9))
	if time - last < BLOCKED_SAY:
		return
	_blocked_at[u.uid] = time
	var who := str(def_of(t).get("name", "them"))
	order_blocked.emit("No way through to the %s: break the door or wall first" % who.to_lower())


## Free tile within attack range of `t`, nearest to `u` (melee: next to it).
func _approach_tile(u: Dictionary, t: Dictionary) -> Vector2i:
	var g := _grid_for(u)
	var rng := attack_range(u, t)
	var min_r := float(def_of(u).get("min_range", 0.0)) * TILE
	var body := int(t.get("body", 0))
	var tt := tile_of(t)
	var reach := ceili(rng / TILE)
	var best := NONE
	var best_d := INF
	var claims := claims_except(u.uid)
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var c := tt + Vector2i(dx, dy)
			var on_wall: bool = walls_enabled and u.side == "player" and u.kind == "ranged" and wall_at(c)
			if maxi(absi(dx), absi(dy)) <= body or (not on_wall and not grid_ok(g, c)):
				continue
			var candidate_pos := position_at(c, on_wall)
			var to_t := candidate_pos.distance_to(elevated_pos(t))
			if to_t > rng - 1.0 or (min_r > 0.0 and to_t < min_r + 1.0):
				continue
			if claims.has(c):
				continue
			var dist: float = candidate_pos.distance_to(elevated_pos(u))
			if dist < best_d:
				best_d = dist
				best = c
	return best


## How close `u` must be (px) to hit `t`: its range, plus the target's body.
func attack_range(u: Dictionary, t: Dictionary) -> float:
	var bonus: float = range_bonus.get(u.kind, 0.0) if not range_bonus.is_empty() else 0.0
	if u.get("elevated", false) and u.kind == "ranged":
		bonus += WALL_RANGE_BONUS
	var reach: float = (float(def_of(u).get("range", 1.5)) + bonus + float(t.get("body", 0))) * TILE
	if walls_enabled and def_of(u).has("projectile"):
		reach = Weather.shrink_ranged_range(reach, float(defs.get("melee", {}).get("range", 1.5)) * TILE)   # Dusk A-weather: fog
	return reach


func _attack(u: Dictionary, t: Dictionary) -> void:
	var d := def_of(u)
	u.cooldown = float(d.get("cooldown", 1.0))
	u.last_combat = time
	t.last_combat = time
	var src_pos := elevated_pos(u)
	var target_pos := elevated_pos(t)
	if target_pos.x != src_pos.x:
		u.face = 1 if target_pos.x > src_pos.x else -1
	if d.has("windup"):
		u.windup = float(d.windup)
		u.wind_dir = (target_pos - src_pos).normalized() if target_pos != src_pos else Vector2(u.face, 0)
		u.path.clear()
		u.path_modes.clear()
		u.goal = tile_of(u)
		windup_started.emit(u)
		return
	if d.has("projectile"):
		var start: Vector2 = src_pos + Vector2(0, -5)
		projectiles.append({"pos": start, "start": start, "target": t.uid,
			"aim": target_pos + Vector2(0, -4), "dmg": damage_of(u),
			"speed": float(d.get("projectile_speed", 100)), "from": u.uid,
			"dir": (target_pos - src_pos).normalized(), "sprite": str(d.projectile)})
		shot.emit(u, t)
	else:
		struck.emit(t, u, false, target_pos - src_pos)
		damage(t, damage_of(u), u)


## True if world point `p` is inside the area a winding-up unit `u` will hit:
## within `reach` tiles of it, inside the `arc` in front of it, and inside its
## leash area (the boss never hits through the boss-room walls).
func in_swing(u: Dictionary, p: Vector2) -> bool:
	var d := def_of(u)
	var sw: Dictionary = u.get("swing", {})
	var off: Vector2 = p - u.pos
	if off.length() > float(sw.get("reach", d.get("reach", 2.0))) * TILE:
		return false
	if off.length() < 1.0:
		return true
	var half := deg_to_rad(float(sw.get("arc", d.get("arc", 120.0)))) / 2.0
	return absf(Vector2(u.get("wind_dir", Vector2.RIGHT)).angle_to(off)) <= half + 0.001 and inside_leash(u, p)


## Tiles whose centre lies in the swing area (the red warning).
func swing_tiles(u: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var r := ceili(float(u.get("swing", {}).get("reach", def_of(u).get("reach", 2.0))))
	var t := tile_of(u)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := t + Vector2i(dx, dy)
			if (dx != 0 or dy != 0) and walkable(c) and in_swing(u, center_of(c)):
				out.append(c)
	return out


func _release_swing(u: Dictionary) -> void:
	var sw: Dictionary = u.get("swing", {})
	var dmg := int(sw.get("damage", damage_of(u)))
	var stun := float(sw.get("stun", 0.0))
	u.last_combat = time
	var hits := []
	for o in units:
		if o.side != u.side and not o.get("static", false) and in_swing(u, o.pos):
			if u.has("wolf") and wolf_brain != null and not wolf_brain.may_hit(o):
				continue   # the wolf's swings: enemies, and a camp's guards only on its Hunt
			hits.append(o)
	for o in hits:
		if is_alive(o.uid):
			struck.emit(o, u, false, o.pos - u.pos)
			damage(o, dmg, u)
			if stun > 0.0 and is_alive(o.uid):
				o["stun"] = maxf(float(o.get("stun", 0.0)), stun)
				if float(o.get("windup", 0.0)) > 0.0:
					o.windup = 0.0   # a stunned brute loses its own swing
	u["last_swing"] = str(sw.get("kind", ""))
	u.erase("swing")
	cleaved.emit(u, hits)


func _step_projectiles(delta: float) -> void:
	for p in projectiles.duplicate():
		var t := get_unit(p.target)
		if not t.is_empty():
			p.aim = elevated_pos(t) + Vector2(0, -4)
		var to: Vector2 = p.aim - p.pos
		var dist := to.length()
		var travel: float = p.speed * delta
		if dist > 0.0:
			p.dir = to / dist
		if travel >= dist:
			projectiles.erase(p)
			if p.has("bld"):
				_hit_building(int(p.bld), int(p.dmg), get_unit(p.from))
			elif not t.is_empty():
				var src := get_unit(p.from)
				struck.emit(t, src, true, p.dir)
				damage(t, p.dmg, src)
		else:
			p.pos += to / dist * travel


func _move(u: Dictionary, delta: float) -> void:
	var speed := float(def_of(u).get("speed", 20))
	if walls_enabled:
		speed *= Weather.speed_mult()   # Dusk A-weather: rain / storm / snow slow the surface map's units
	var budget := speed * delta
	var start: Vector2 = u.pos
	while budget > 0.0:
		var next_elevated := bool(u.path_modes[0]) if not u.path.is_empty() and not u.path_modes.is_empty() else bool(u.get("elevated", false))
		if not u.path.is_empty() and next_elevated and claimed_by(u.path[0], u.uid) != 0:
			if not _can_use_walls(u):
				break
			if u.path.size() > 1:
				pass   # a comrade stands there: walk over the section, do not stop on it
			else:
				var route := _hybrid_route(u, u.goal, bool(u.get("goal_elevated", false)))
				if route.found:
					u.path = route.path
					u.path_modes = route.modes
					if not u.path.is_empty() and claimed_by(u.path[0], u.uid) == 0:
						continue
				else:
					u.path.clear()
					u.path_modes.clear()
					u.goal = tile_of(u)
					u.goal_elevated = bool(u.get("elevated", false))
					u.order = "idle"
					u.target = 0
					u.auto = false
					if not _advance_queued_move(u):
						u.guard = u.goal
						u.guard_elevated = bool(u.get("goal_elevated", false))
					return
				break
		var target := center_of(u.path[0]) if not u.path.is_empty() else center_of(u.goal)
		var dist: float = u.pos.distance_to(target)
		if dist <= budget:
			u.pos = target
			budget -= dist
			if u.path.is_empty():
				break
			u.path.pop_front()
			if not u.path_modes.is_empty():
				u.elevated = u.path_modes.pop_front()
			if u.path.is_empty() and u.get("elevated", false) and claimed_by(tile_of(u), u.uid) != 0:
				_yield_wall(u, tile_of(u))   # never two soldiers resting on one section
		else:
			u.pos += (target - u.pos) / dist * budget
			budget = 0.0
	if u.cave != "" and leash.has(u.cave):
		var L: Dictionary = leash[u.cave]
		if L.has("rect"):
			var r: Rect2 = L.rect.grow(-TILE / 2.0)
			u.pos = u.pos.clamp(r.position, r.end)
		else:
			var off: Vector2 = u.pos - L.center
			if off.length() > L.radius:
				u.pos = L.center + off.limit_length(L.radius)
	var moved: float = u.pos.distance_to(start)
	u.walked += moved
	if absf(u.pos.x - start.x) > 0.01:
		u.face = 1 if u.pos.x > start.x else -1


func _regen(u: Dictionary, delta: float) -> void:
	var resting: bool = time - u.last_combat >= regen_after
	if u.side == "enemy":
		resting = resting and u.order == "idle"
	if u.hp >= u.max_hp or not resting:
		u.regen_t = 0.0
		return
	u.regen_t += delta
	var every := regen_every / soldier_regen_mult if u.side == "player" else regen_every
	if def_of(u).has("regen_every"):
		every = float(def_of(u).regen_every)   # the wolf heals at its own pace
	if u.regen_t >= every:
		u.regen_t -= every
		u.hp = mini(u.max_hp, u.hp + 1)


# --- Drawing ----------------------------------------------------------------------

func is_moving(u: Dictionary) -> bool:
	return not u.path.is_empty() or u.pos.distance_to(center_of(u.goal)) > 0.5


## 8-way arrow sprite index (0 = east, clockwise, screen y down).
static func dir8(v: Vector2) -> int:
	return posmod(roundi(v.angle() / (PI / 4.0)), 8)


func text_width(s: String) -> int:
	return s.length() * GLYPH_STEP - 1


func _draw_text(s: String, top_left: Vector2, ci: CanvasItem = null) -> void:
	if ci == null:
		ci = self
	var font := Tex.tex(UI_DIR + "digits.png")
	ci.draw_rect(Rect2(top_left - Vector2(1, 1), Vector2(text_width(s) + 2, GLYPH_H + 2)), COL_TEXT_BG)
	for i in s.length():
		var idx := "0123456789/".find(s[i])
		if idx < 0:
			continue
		var at := top_left + Vector2(i * GLYPH_STEP, 0)
		if font:
			ci.draw_texture_rect_region(font, Rect2(at, Vector2(GLYPH_W, GLYPH_H)),
				Rect2(idx * GLYPH_STEP, 0, GLYPH_W, GLYPH_H))
		else:
			ci.draw_rect(Rect2(at, Vector2(GLYPH_W, GLYPH_H)), DuskColours.WHITE)


## HP bars + "cur/max" text, drawn on canvas item `ci` (call it from that
## item's _draw). `show` (optional) picks which units get one.
## `sorted`: the units already sorted by y (from _draw), else sorted here.
func draw_bars(ci: CanvasItem, show: Callable = Callable(), sorted: Array = []) -> void:
	if sorted.is_empty():
		sorted = units.duplicate()
		sorted.sort_custom(func(a, b): return elevated_pos(a).y < elevated_pos(b).y)
	for u in sorted:
		if show.is_valid() and not show.call(u):
			continue
		var d := def_of(u)
		var bw := int(d.get("bar_w", BAR_W))
		var by := float(d.get("bar_y", -12))
		var p: Vector2 = elevated_pos(u).round() + kick_offset(u)
		var bar := Rect2(p + Vector2(-bw / 2.0, by), Vector2(bw, 2))
		ci.draw_rect(bar.grow(1), COL_BAR_BG)
		ci.draw_rect(bar, COL_BAR_EMPTY)
		var fill := roundi(float(bw) * u.hp / maxf(u.max_hp, 1))
		var fill_col: Color = COL_HP_PLAYER if u.side == "player" else COL_HP_ENEMY
		if fill > 0:
			ci.draw_rect(Rect2(bar.position, Vector2(fill, 2)), fill_col)
		# U5: the lost part of the bar of a unit with digits lingers, lighter.
		if Look.motion() and ghosts.has(int(u.uid)) and shows_hp_text(u):
			var g: Dictionary = ghosts[int(u.uid)]
			var f0 := roundi(float(bw) * float(g.get("frac", 0.0)))
			if f0 > fill:
				var gc: Color = fill_col.lightened(GHOST_LIGHT)
				gc.a = clampf(1.0 - float(g.get("age", GHOST_SECONDS)) / GHOST_SECONDS, 0.0, 1.0)
				ci.draw_rect(Rect2(bar.position + Vector2(fill, 0), Vector2(f0 - fill, 2)), gc)
		if shows_hp_text(u):
			var s := hp_text(u)
			var lift := 4.0 if (u.side == "player" and rank_chevrons(u) > 0) else 0.0
			_draw_text(s, p + Vector2(-floori(text_width(s) / 2.0), by - 2 - GLYPH_H - lift), ci)
		# Rank chevrons above the bar: 1 Soldier ... 4 Champion (gold).
		var chev := rank_chevrons(u) if u.side == "player" else 0
		if chev > 0:
			var col := COL_CHEVRON_GOLD if chev >= maxi(1, ranks.size() - 1) else COL_CHEVRON
			var total_w := chev * 3 + (chev - 1)
			var x0 := p.x - floori(total_w / 2.0)
			var y0: float = bar.position.y - 4
			for i in chev:
				var cx: float = x0 + i * 4
				ci.draw_rect(Rect2(cx + 1, y0, 1, 1), col)
				ci.draw_rect(Rect2(cx, y0 + 1, 1, 1), col)
				ci.draw_rect(Rect2(cx + 2, y0 + 1, 1, 1), col)


## Town HP bars: every unit, but still things (map objects) only while hurt.
static func _bar_shown(u: Dictionary) -> bool:
	return not u.get("static", false) or u.hp < u.max_hp


## The sprite set a unit is drawn with: its own "look" (the wolf's form, wolf.gd),
## else its kind's.
func sprite_of(u: Dictionary) -> String:
	return str(u.get("look", def_of(u).get("sprite", u.kind)))


## The contact shadow under unit `u`, row by row ([Rect2]), or [] where it has
## none: still things (map objects, the dungeon's door), and every unit while
## Settings > Graphics > Shadows is off (Look.shadows). The wolf casts the same
## pill as every soldier. The pixels are Tex.draw_contact_shadow's.
func unit_shadow(u: Dictionary) -> Array:
	if not Look.shadows or u.get("static", false):
		return []
	var st := Tex.tex(UNIT_DIR + "%s_0.png" % sprite_of(u))
	if st == null:
		return []
	var sp: Vector2 = elevated_pos(u).round() + kick_offset(u)
	var foot: float = sp.y + (1 if u.get("elevated", false) else 5) - 1
	var half := maxi(2, int(st.get_width() * 0.3))
	return [Rect2(sp.x - half, foot, half * 2 + 1, 1), Rect2(sp.x - half + 1, foot + 1, half * 2 - 1, 1)]


## The idle pose of a standing unit at idle time `t` (polish D1, looks only):
## whole pixels it shifts from its own phase, so no two move together. A
## soldier shifts its weight (1 px one way, then the other, every few seconds);
## the wolf breathes (1 px up for a third of every 1.5 s). Zero while it walks,
## for still things, and with Settings > Graphics > Reduce motion (the world
## then looks exactly as on polish).
func idle_shift_at(u: Dictionary, t: float) -> Vector2:
	if not Look.motion() or u.get("static", false) or is_moving(u):
		return Vector2.ZERO
	var ph := float(absi(int(u.get("uid", 0)) * 37 + 11) % 97) / 97.0 * 6.0
	if u.has("wolf"):
		return Vector2(0, -1) if fposmod(t + ph, 1.5) < 0.5 else Vector2.ZERO
	# Soldiers shift their weight: one pixel one way, then the other.
	var g := fposmod(t + ph, 5.0)
	if g < 1.2:
		return Vector2(-1, 0)
	if g < 2.4:
		return Vector2(1, 0)
	return Vector2.ZERO


## The idle pose now (the army's own clock, which stops with animate = false).
func idle_shift(u: Dictionary) -> Vector2:
	return idle_shift_at(u, time)


## True while the wolf's tail flicks: a short flick every 4.2 s from its own
## phase, while it stands still and not with Reduce motion.
func wolf_flick_at(u: Dictionary, t: float) -> bool:
	if not Look.motion() or not u.has("wolf") or is_moving(u):
		return false
	var ph := float(absi(int(u.get("uid", 0)) * 53 + 7) % 89) / 89.0 * 4.2
	return fposmod(t + ph, 4.2) < 0.3


# --- Dusk C-units: picture-only animation (draw-only, never saved) ----------------
# A1 four-frame walk, A2 wind-up, A3 smear, A4 picture-only hit-stop, A5 squash,
# A6 follow-through, A7 breathing idle, D3 afterimages on fast movers, P3 pixel
# dissolve. None of it is read by the rules: the transient state lives in the
# dictionaries below (keyed by unit uid), never in a unit dictionary (save_state
# duplicates every unit dictionary) and never in `units`. The simulation numbers
# are identical with the whole set on or off (tests/test_dusk_units.gd).
const EXTENDED_SPRITES: Array[String] = ["melee", "archer", "enemy", "orc", "orc_archer",
	"zombie", "camp_melee", "camp_ranged"]
## The extended sprite frame roles (tools/sprites/units.py, 10 frames).
const F_WALK := 4          ## walk frames 0 .. 3
const F_ATTACK := 4
const F_WINDUP := 5
const F_SMEAR := 6
const F_SQUASH := 7
const F_FOLLOW := 8
const F_BREATH := 9
const WALK_STEP_PX := 4.0  ## walked px per walk frame (A1)
const ATTACK_HOLD := 0.25  ## the strike pose holds this long after each hit
const WINDUP_TIME := 0.15  ## A2: the wind-up shows in the last 0.15 s before the blow
const SMEAR_TIME := 0.05   ## A3: the smear frame is the last tick before a melee blow
const FOLLOW_TIME := 0.08  ## A6: the follow-through settle after the strike pose
const SQUASH_TIME := 0.08  ## A5: the 1 px squash after being struck
const BREATH_PERIOD := 3.7 ## A7: seconds between idle breaths
const BREATH_TIME := 0.6   ## A7: how long a breath shows
const HITSTOP_FRAME := 1.0 / 60.0  ## A4: one frame at 60 fps
const HITSTOP_PER_DMG := 0.004     ## A4: seconds of hit-stop per point of damage
const HITSTOP_MIN_FRAMES := 2.0
const HITSTOP_MAX_FRAMES := 4.0
const AFTERIMAGE_TIME := 0.1       ## D3: an afterimage is gone in about 0.1 s
const AFTERIMAGE_MAX := 24         ## D3: cap of live afterimage copies
const AFTERIMAGE_SPEED := 28.0     ## D3: px/s that counts as a fast mover (the wolf is 30)
const DISSOLVE_TIME := 0.3         ## P3: a dying unit dissolves over about 0.3 s
const CORPSE_MAX := 16             ## P3: cap of draw-only dissolving corpses
## P3: the fixed 4 x 4 Bayer order (low values vanish first).
const BAYER4 := [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]

var holds: Dictionary = {}          ## uid -> {until, pose} (A4 hit-stop)
var squash_until: Dictionary = {}   ## uid -> real time the squash ends (A5)
var afterimages: Array[Dictionary] = []   ## D3 {uid, sprite, frame, pos, face, t0, alpha}
var _trail_prev: Dictionary = {}    ## D3 uid -> {pos, t}
var corpses: Array[Dictionary] = [] ## P3 {sprite, pos, face, elevated, t0}
static var _opaque_cache: Dictionary = {}   ## P3 sprite path -> Array[Vector2i]
var _draw_sprite_ids: Dictionary = {}       ## Dusk C-units: sprite name -> draw group id


## Real seconds (A4, A5, D3 and P3 are counted on real time, never the game clock).
static func now_s() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


## A4: seconds of picture-only hit-stop for `dmg` damage: 2 to 4 frames at 60 fps,
## longer for bigger hits and capped. Off with Reduce motion or Effects off.
static func hitstop_for(dmg: int) -> float:
	if not Look.motion() or not Look.effects:
		return 0.0
	var f := clampf(float(dmg) * HITSTOP_PER_DMG / HITSTOP_FRAME, HITSTOP_MIN_FRAMES, HITSTOP_MAX_FRAMES)
	return f * HITSTOP_FRAME


## A1: the walk frame (0 .. 3) for `walked` px walked.
static func walk_frame(walked: float) -> int:
	return int(walked / WALK_STEP_PX) % F_WALK


## True for the sprite sets with the Dusk C-units frame layout.
static func is_extended(sprite: String) -> bool:
	return EXTENDED_SPRITES.has(sprite)


## A4: start (or extend) the picture-only hit-stop on `u`; `squashed` also starts
## the A5 squash tick (the struck unit). Never touches a rule, timer or delta.
func begin_hitstop(u: Dictionary, dmg: int, now: float = -1.0, squashed := false) -> void:
	var dur := hitstop_for(dmg)
	if dur <= 0.0 or u.is_empty() or u.get("static", false):
		return
	var t := now_s() if now < 0.0 else now
	var uid := int(u.get("uid", 0))
	var entry = holds.get(uid)
	if entry != null and float(entry.until) >= t and is_same(entry.get("u"), u):
		entry.until = maxf(float(entry.until), t + dur)
	else:
		holds[uid] = {"until": t + dur, "pose": {}, "u": u}
	if squashed:
		squash_until[uid] = {"until": t + SQUASH_TIME, "u": u}


## The real-time deadline of `uid`'s hit-stop (0 when none).
func hold_until(uid: int) -> float:
	return float(holds[uid].until) if holds.has(uid) else 0.0


## A5: true while `u` is in its squash tick.
func squash_at(u: Dictionary, now: float = -1.0) -> bool:
	var uid := int(u.get("uid", 0))
	if not squash_until.has(uid) or not Look.motion() or not Look.effects:
		return false
	var e: Dictionary = squash_until[uid]
	if not is_same(e.get("u"), u):
		squash_until.erase(uid)   # a loaded game's unit reusing the uid is not this unit
		return false
	var t := now_s() if now < 0.0 else now
	return t < float(e.until)


## A7: true while `u` is breathing at idle time `t`: a 1 px chest breath every
## BREATH_PERIOD s, phase from its uid so no two breathe together. Standing
## only, off with Reduce motion / Effects off.
func breath_at(u: Dictionary, t: float) -> bool:
	if not Look.motion() or not Look.effects or u.get("static", false) or is_moving(u):
		return false
	if not is_extended(sprite_of(u)):
		return false
	var ph := float(absi(int(u.get("uid", 0)) * 29 + 5) % 113) / 113.0 * BREATH_PERIOD
	return fposmod(t + ph, BREATH_PERIOD) < BREATH_TIME


## A7: player soldiers breathe with the baked sub-pixel chest frame (frame 9:
## the chest mid-tone slides one row, no silhouette move); every other unit
## breathes with the same 1 px rise as an offset, so a busy night scene keeps
## its draw calls (the baked frame is one more texture per sprite).
static func has_breath_frame(sprite: String) -> bool:
	return sprite == "melee" or sprite == "archer"


## The A7 1 px breath offset for `u` at idle time `t` (zero when it is not
## breathing or when it draws the baked breath frame instead).
func breath_shift(u: Dictionary, t: float) -> Vector2:
	if not breath_at(u, t) or has_breath_frame(sprite_of(u)):
		return Vector2.ZERO
	return Vector2(0, -1)


## True while `u` has a living target inside its reach and its cooldown is
## running down to the next blow (a read-only look at the rules' own fields).
func _about_to_strike(u: Dictionary) -> bool:
	if u.get("static", false) or float(u.get("cooldown", 0.0)) <= 0.0:
		return false
	var t := get_unit(int(u.get("target", 0)))
	if t.is_empty() or not is_alive(int(t.uid)):
		return false
	return elevated_pos(u).distance_to(elevated_pos(t)) <= attack_range(u, t)


## The sprite frame `u` is drawn with right now (without the A4 hold): the
## extended sets use 0-3 walk, 4 attack, 5 wind-up, 6 smear, 7 squash,
## 8 follow-through, 9 breathing; every other sprite keeps the old layout
## (0/1 walk, 2 attack, 3 wind-up).
func live_frame(u: Dictionary, now: float = -1.0) -> int:
	var sprite := sprite_of(u)
	var ext := is_extended(sprite)
	var fx := Look.motion() and Look.effects
	var cd := float(u.get("cooldown", 0.0))
	var max_cd := float(def_of(u).get("cooldown", 1.0))
	if float(u.get("windup", 0.0)) > 0.0:
		return F_WINDUP if ext else 3
	if not ext:
		if cd > max_cd - ATTACK_HOLD:
			return 2
		if is_moving(u):
			return int(u.walked / 4.0) % 2
		return 0
	if fx and squash_at(u, now):
		return F_SQUASH
	var after := max_cd - cd
	if cd > max_cd - ATTACK_HOLD:
		return F_ATTACK   # the strike pose holds after each hit
	if fx and after > ATTACK_HOLD and after <= ATTACK_HOLD + FOLLOW_TIME:
		return F_FOLLOW   # A6: the weapon settles a frame late
	if is_moving(u):
		return walk_frame(float(u.walked))
	if fx and _about_to_strike(u):
		if cd <= SMEAR_TIME and not def_of(u).has("projectile"):
			return F_SMEAR   # A3: the last tick before a melee blow
		if cd <= WINDUP_TIME:
			return F_WINDUP  # A2: the wind-up before a swing or shot
	if fx and breath_at(u, time) and has_breath_frame(sprite):
		return F_BREATH
	return 0


## The drawn pose of `u` at real time `now`: frame, sprite, position, knockback,
## idle shift, face, flash and whether it is held by the A4 hit-stop. While a
## hit-stop runs the first pose seen is kept and redrawn unchanged until its
## deadline (never a rule, timer, position or cooldown is touched).
func pose_of(u: Dictionary, now: float = -1.0) -> Dictionary:
	var t := now_s() if now < 0.0 else now
	var uid := int(u.get("uid", 0))
	if holds.has(uid):
		var h: Dictionary = holds[uid]
		if not is_same(h.get("u"), u):
			holds.erase(uid)   # a loaded game's unit reusing the uid: never hold a stranger
		elif t < float(h.until):
			if (h.pose as Dictionary).is_empty():
				h.pose = _live_pose(u, t)
			var held: Dictionary = (h.pose as Dictionary).duplicate()
			held["held"] = true
			return held
		else:
			holds.erase(uid)
	var live := _live_pose(u, t)
	live["held"] = false
	return live


func _live_pose(u: Dictionary, now: float) -> Dictionary:
	return {"frame": live_frame(u, now), "sprite": sprite_of(u),
		"pos": elevated_pos(u).round(), "kick": kick_offset(u),
		"shift": idle_shift(u) + breath_shift(u, time),
		"face": int(u.get("face", 1)),
		"flash": u.get("flash", 0) > 0 or u.get("rank_flash", 0.0) > 0.0,
		"elevated": bool(u.get("elevated", false))}


## The unit sprite texture for `sprite` frame `f`, with its baked flash copy
## when `flash` is on (the plain frame when there is no flash copy).
func _unit_tex(sprite: String, f: int, flash: bool) -> Texture2D:
	var tex: Texture2D = null
	if flash:
		tex = Tex.tex(UNIT_DIR + "%s_%d_w.png" % [sprite, f])   # hit / rank-up flash
	if tex == null:
		tex = Tex.tex(UNIT_DIR + "%s_%d.png" % [sprite, f])
	if tex == null:
		tex = Tex.tex(UNIT_DIR + "%s_0.png" % sprite)
	return tex


## D3: record a fast mover's drawn position and leave a fading copy a step
## behind (at most two per unit, AFTERIMAGE_MAX in all, gone in
## AFTERIMAGE_TIME). A unit at rest leaves none; off with Reduce motion or
## Effects off.
func track_afterimage(u: Dictionary, pos: Vector2, sprite: String, frame: int, face: int, now: float) -> void:
	if not Look.motion() or not Look.effects or u.get("static", false):
		return
	var uid := int(u.get("uid", 0))
	var prev = _trail_prev.get(uid)
	_trail_prev[uid] = {"pos": pos, "t": now}
	if prev == null:
		return
	var dt := now - float(prev.t)
	if dt <= 0.0:
		return
	if pos.distance_to(prev.pos) / dt < AFTERIMAGE_SPEED:
		return
	var idxs: Array[int] = []
	for i in afterimages.size():
		if int(afterimages[i].uid) == uid:
			idxs.append(i)
	if idxs.size() >= 2:
		afterimages.remove_at(idxs[0])
	elif idxs.size() == 1:
		afterimages[idxs[0]]["alpha"] = 0.18
	afterimages.append({"uid": uid, "sprite": sprite, "frame": frame, "pos": pos,
		"face": face, "t0": now, "alpha": 0.35})
	while afterimages.size() > AFTERIMAGE_MAX:
		afterimages.remove_at(0)


func prune_afterimages(now: float) -> void:
	for i in range(afterimages.size() - 1, -1, -1):
		if now - float(afterimages[i].t0) >= AFTERIMAGE_TIME:
			afterimages.remove_at(i)


## P3: start the draw-only pixel dissolve of a fallen unit's body (the units
## whose death leaves no stain body: the player's own). Never in `units`, never
## saved; off with Reduce motion / Effects off (plain removal).
func add_corpse(u: Dictionary) -> void:
	if not Look.motion() or not Look.effects or u.is_empty() or u.get("static", false):
		return
	var sprite := sprite_of(u)
	if Tex.tex(UNIT_DIR + "%s_0.png" % sprite) == null:
		return
	corpses.append({"sprite": sprite, "pos": elevated_pos(u).round(),
		"face": int(u.get("face", 1)), "elevated": bool(u.get("elevated", false)),
		"t0": now_s()})
	while corpses.size() > CORPSE_MAX:
		corpses.remove_at(0)


## P3: the dissolve phase of a corpse at real time `now`: 0 whole .. 1 gone.
func corpse_phase(c: Dictionary, now: float) -> float:
	return clampf((now - float(c.t0)) / DISSOLVE_TIME, 0.0, 1.0)


func prune_corpses(now: float) -> void:
	for i in range(corpses.size() - 1, -1, -1):
		if now - float(corpses[i].t0) >= DISSOLVE_TIME:
			corpses.remove_at(i)


## P3: forget every transient drawing state (tests; a loaded game).
func clears_dusk_draw_state() -> void:
	holds.clear()
	squash_until.clear()
	afterimages.clear()
	_trail_prev.clear()
	corpses.clear()


## P3: the fixed 4 x 4 Bayer value at (x, y).
static func bayer4(x: int, y: int) -> int:
	return int(BAYER4[posmod(y, 4)][posmod(x, 4)])


## P3: true when pixel (x, y) of the sprite is still shown at dissolve `phase`.
static func dissolve_visible(x: int, y: int, phase: float) -> bool:
	if phase <= 0.0:
		return true
	if phase >= 1.0:
		return false
	return float(bayer4(x, y)) / 16.0 >= phase


## P3: the opaque texels of the sprite at `path`, cached (read from the plain
## sprite texture, not the night CanvasTexture).
static func opaque_pixels(path: String) -> Array:
	if _opaque_cache.has(path):
		return _opaque_cache[path]
	var out: Array = []
	if ResourceLoader.exists(path):
		var t: Texture2D = load(path)
		var img: Image = t.get_image() if t != null else null
		if img != null:
			for y in img.get_height():
				for x in img.get_width():
					if img.get_pixel(x, y).a > 0.5:
						out.append(Vector2i(x, y))
	_opaque_cache[path] = out
	return out


## P3: draw `tex` (the sprite at `path`) at `tl` with its pixels vanishing in
## the fixed 4 x 4 Bayer order at dissolve `phase` (0 = whole sprite, 1 = gone).
func draw_sprite_dissolve(ci: CanvasItem, tex: Texture2D, path: String, tl: Vector2, phase: float, face: int = 1) -> void:
	if tex == null:
		return
	var w := tex.get_width()
	var h := tex.get_height()
	if phase <= 0.0:
		if face < 0:
			ci.draw_texture_rect(tex, Rect2(tl.x, tl.y, -w, h), false)
		else:
			ci.draw_texture(tex, tl)
		return
	if phase >= 1.0:
		return
	var px: Array = opaque_pixels(path)
	if px.is_empty():
		return   # nothing readable: gone (plain removal)
	for p in px:
		if not dissolve_visible(p.x, p.y, phase):
			continue
		var dx: float = tl.x + (float(p.x) if face >= 0 else float(w - 1 - p.x))
		ci.draw_texture_rect_region(tex, Rect2(dx, tl.y + p.y, 1, 1), Rect2(p.x, p.y, 1, 1))


func _draw_corpse(c: Dictionary, now: float) -> void:
	var phase := corpse_phase(c, now)
	if phase >= 1.0:
		return
	var sprite := str(c.sprite)
	var path := UNIT_DIR + "%s_0.png" % sprite
	var tex := Tex.tex(path)
	if tex == null:
		return
	var w := tex.get_width()
	var h := tex.get_height()
	var foot := 1 if bool(c.get("elevated", false)) else 5
	var tl: Vector2 = (c.pos as Vector2) + Vector2(-floori(w / 2.0), foot - h)
	draw_sprite_dissolve(self, tex, path, tl, phase, int(c.face))


## Dusk C-units: the draw group key of one unit sprite (sprite, frame, flash,
## face): sprites are drawn in this order so every copy of one texture batches.
func _draw_group_key(sprite: String, f: int, flash: bool, face: int) -> int:
	if not _draw_sprite_ids.has(sprite):
		_draw_sprite_ids[sprite] = _draw_sprite_ids.size()
	return (((int(_draw_sprite_ids[sprite]) * 16 + f) * 2 + (1 if flash else 0)) * 2 + (0 if face >= 0 else 1))


func _draw() -> void:
	var sorted := units.duplicate()
	sorted.sort_custom(func(a, b): return elevated_pos(a).y < elevated_pos(b).y)
	var marked := {}
	for u in units:
		if u.selected and u.order == "attack":
			marked[u.target] = true
	var wolf_on: bool = wolf_brain != null and wolf_brain.selected   # the wolf picked by a click (wolf.gd)
	if wolf_on and str(wolf_brain.order.get("kind", "")) == "attack":
		marked[int(wolf_brain.order.uid)] = true
	var now := now_s()
	# Forget transient drawing state of units that are gone (a loaded game, a
	# killed unit): it is keyed by uid and never saved.
	for k in holds.keys():
		if not _by_uid.has(k):
			holds.erase(k)
	for k in squash_until.keys():
		if not _by_uid.has(k):
			squash_until.erase(k)
	# Contact shadows first, so one never falls across the unit standing behind.
	# They follow Settings > Graphics > Shadows (Look.shadows), the wolf's too.
	for u in sorted:
		for r in unit_shadow(u):
			draw_rect(r, Tex.SHADOW_COLOR)
	# Dusk C-units: afterimages (D3) and dissolving corpses (P3) under the units.
	prune_afterimages(now)
	for g in afterimages:
		var gtex := _unit_tex(str(g.sprite), int(g.frame), false)
		if gtex != null:
			var gw := gtex.get_width()
			var gh := gtex.get_height()
			var gtl: Vector2 = (g.pos as Vector2) + Vector2(-floori(gw / 2.0), 5 - gh)
			var gc := Color(1, 1, 1, float(g.alpha))
			if int(g.face) < 0:
				draw_texture_rect(gtex, Rect2(gtl.x, gtl.y, -gw, gh), false, gc)
			else:
				draw_texture(gtex, gtl, gc)
	prune_corpses(now)
	for c in corpses:
		_draw_corpse(c, now)
	# The selection / target rings under the units, drawn together (one ring
	# texture batches once instead of splitting every unit sprite batch).
	for u in sorted:
		if u.get("static", false):
			continue   # the dungeon draws its door itself
		var rp: Vector2 = elevated_pos(u).round()
		var sel0: bool = u.selected or (wolf_on and u.has("wolf"))
		if sel0 or marked.has(u.uid):
			var m := Tex.tex(FX_DIR + ("select.png" if sel0 else "target.png"))
			if m:
				draw_texture(m, rp + Vector2(-6, 2))
	# Dusk C-units: every unit's pose is worked out first, then the sprites are
	# drawn grouped by texture (same sprite frame in a row) so one CanvasItem
	# batches every copy (the draw-call budget: 4 walk frames a kind). Units
	# stand on their own tiles (no stacking), so grouping breaks no depth.
	var groups := {}
	for u in sorted:
		if u.get("static", false):
			continue   # the dungeon draws its door itself
		var pose := pose_of(u, now)
		var sprite := str(pose.sprite)
		var f := int(pose.frame)
		var face := int(pose.face)
		var tex := _unit_tex(sprite, f, bool(pose.flash))
		var p: Vector2 = (pose.pos as Vector2) + (pose.kick as Vector2) + (pose.shift as Vector2)
		var gk := _draw_group_key(sprite, f, bool(pose.flash), face)
		if not groups.has(gk):
			groups[gk] = []
		(groups[gk] as Array).append([u, pose, p, tex, face, f, sprite])
	var gorder: Array = groups.keys()
	gorder.sort()
	for gk in gorder:
		for it in groups[gk]:
			var u: Dictionary = it[0]
			var pose2: Dictionary = it[1]
			var p: Vector2 = it[2]
			var tex: Texture2D = it[3]
			var face := int(it[4])
			var f := int(it[5])
			var sprite := str(it[6])
			if tex:
				var w := tex.get_width()
				var h := tex.get_height()
				# On a wall the feet sit on the section's top cap (4 px higher than the
				# ground offset): on a vertical run the palisade posts stacked above and
				# below otherwise read as the archer standing inside the wall.
				var foot := 1 if bool(pose2.elevated) else 5
				var tl := p + Vector2(-floori(w / 2.0), foot - h)
				if face < 0:
					# Godot 4: a negative width mirrors the sprite in place (the rect
					# keeps its position). `tl.x + w` here drew every left-facing unit
					# one sprite-width right of where it stands.
					draw_texture_rect(tex, Rect2(tl.x, tl.y, -w, h), false)
				else:
					draw_texture(tex, tl)
				track_afterimage(u, p, sprite, f, face, now)
				if u.has("wolf") and wolf_flick_at(u, time):
					# The wolf's tail tips up now and then (polish D1): a 2 px nub of
					# fur one row above the sprite's own tail, outlined like the art.
					var rear := tl.x if face >= 0 else tl.x + w - 2
					draw_rect(Rect2(rear, tl.y + 6, 2, 2), COL_WOLF_OUTLINE)
					draw_rect(Rect2(rear, tl.y + 7, 2, 1), COL_WOLF_TAIL)
				if int(u.get("carry_n", 0)) > 0:
					# The wolf's load (wolf.gd): a log or a stone held in its jaws, hung
					# under the tip of the snout (x = the sprite's front edge, 3 rows
					# below the snout) so the grey stone reads against grass, not fur.
					var item := Tex.tex(FX_DIR + "carry_%s.png" % ("log" if str(u.get("carry", "")) == "wood" else "stone"))
					if item:
						var jaw := p + Vector2(face * floori(w / 2.0), foot - h + 8)
						draw_texture(item, jaw - Vector2(item.get_width() / 2.0, item.get_height() / 2.0).floor())
			else:
				draw_rect(Rect2(p - Vector2(3, 8), Vector2(7, 11)),
					DuskColours.BLUE2 if u.side == "player" else DuskColours.RED2)
	for p in projectiles:
		var at: Vector2 = p.pos.round()
		var a := Tex.tex(FX_DIR + "%s_%d.png" % [p.sprite, dir8(p.dir)])
		if a:
			draw_texture(a, at - Vector2(3, 3))
		else:
			draw_rect(Rect2(at - Vector2(1, 1), Vector2(2, 2)), DuskColours.WHITE)
	# HP bars + "cur/max" on top of everything.
	if bars_in_draw:
		draw_bars(self, _bar_shown, sorted)
	if box_rect.size != Vector2.ZERO:
		var r := Rect2(box_rect.position.round(), box_rect.size.round()).abs()
		# One SCREEN pixel wide at any zoom (2 world px at 0.5x, else 1).
		var th := 1.0
		var vcam := get_viewport().get_camera_2d() if is_inside_tree() else null
		if vcam != null and vcam.zoom.x < 1.0:
			th = 1.0 / vcam.zoom.x
		draw_rect(Rect2(r.position, Vector2(r.size.x, th)), COL_BOX)
		draw_rect(Rect2(r.position + Vector2(0, r.size.y), Vector2(r.size.x + th, th)), COL_BOX)
		draw_rect(Rect2(r.position, Vector2(th, r.size.y)), COL_BOX)
		draw_rect(Rect2(r.position + Vector2(r.size.x, 0), Vector2(th, r.size.y)), COL_BOX)
