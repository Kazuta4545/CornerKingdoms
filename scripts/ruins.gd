extends Node2D
## Dusk C-ruins (K17): 2 gothic ruins per map, placed at random per new game
## from the saved `ruin_seed`. Each is a 3 x 3 footprint on open ground above
## the build band (y < 36 on the 48 x 64 maps), more than 17 tiles from the
## player's start, at least 6 tiles from every cave, camp, camp hall, other
## ruin, water and the map edge, clear of the bandits' / caves' leashes and out
## of the build area. Positions come from hash("%s:ruins:%d:%d" %
## [map_id, ruin_seed, k]) so a load rebuilds the very same ruins; only the
## seed and each ruin's guards left go in the save (save version 23).
##
## Guards: 3 dungeon skeletons (data/dungeons.json "skeleton", level 1, the
## same "skeleton@1" def raids.gd registers in a town army) standing on the
## carpet tiles of the middle column. They are side "enemy", leashed to the
## ruin (radius 7 tiles, `cave` = "ruin:<id>") with aggro 4 tiles: they fight
## player units close by, walk back home when pulled away and heal there.
## They never raid, never join a camp, give no reward / XP, no Camp Hall, no
## Impress, and are not needed to win.
##
## Look: assets/sprites/ruins/ruin_a.png and ruin_b.png (broken grey stone
## walls, a pointed arch, ash/bone rubble, the deep red carpet down the middle)
## drawn from this one node, one texture per variant; at night a faint
## curse-ramp glow (ruins/ruin_glow.png) is added over the darkness by a small
## Glow node on day_night's overlay layer, fading in with the night and off
## with Look.lights / Day and night off; Reduce motion stops its pulse.
##
## Switch: `Ruins.forced` -1 (real rule: on only in the real game), 0 off,
## 1 on; every -s suite and sim runs without ruins unless it sets forced = 1.

const TILE := 16
const ART_DIR := "res://assets/sprites/ruins/"
const DUNGEONS_PATH := "res://data/dungeons.json"
const RUINS_PER_MAP := 2
const FOOTPRINT := Vector2i(3, 3)
const GUARDS := 3
const GUARD_KIND := "skeleton@1"
const LEASH := 7.0            ## tiles from the ruin centre a guard may go
const AGGRO := 4.0            ## tiles: a player unit closer than this is attacked
const MIN_FROM_START := 17.0  ## strictly more than this from the start tile
const MIN_GAP := 6.0          ## tiles from caves, camps, camps' halls, ruins, water
const EDGE := 6               ## tiles from the map edge
## The additive night glow's strength (its modulate alpha at full night).
const GLOW_ALPHA := 0.42
## B-lights hook: this is the cheap additive curse glow the ruins draw
## themselves (on day_night's overlay layer, above the darkness, under the lit
## windows). If B-lights' light cap allows a real light later, lights.gd can
## replace or join this Glow using glow_points() below; keep Ruins.on() and
## Look.lights as the gates.
const GLOW_RADIUS := 5.0      ## tiles: the reach of a glow point (for B-lights)
const GLOW_COLOR := Color("008f7d")   ## palette curse1

const Tex := preload("res://scripts/tex_cache.gd")

## -1 = automatic (on in the real game only), 0 = off, 1 = on.
static var forced := -1

## Seed for the next new game (set by main.new_game; tests set it too).
static var pending_seed := 0
static var pending_seed_set := false


static func on() -> bool:
	if forced >= 0:
		return forced == 1
	var loop := Engine.get_main_loop()
	return loop == null or loop.get_script() == null


## The seed the next new game's ruins use (main.new_game draws a random int;
## tests pin one so two games can be compared).
static func set_next_seed(s: int) -> void:
	pending_seed = s
	pending_seed_set = true


static func take_seed() -> int:
	var s := pending_seed if pending_seed_set else randi()
	pending_seed = 0
	pending_seed_set = false
	return s


var main: Node
var town: RefCounted
var seed := 0
var ruins: Array = []          ## [{id, origin (Vector2i top-left), center (Vector2 tiles), variant}]
var _tex: Dictionary = {}      ## variant int -> Texture2D
var _glow_tex: Texture2D
var _glow: Node2D = null       ## Glow (inner class), on day_night's overlay layer
var _t := 0.0


## Made by main._ready() next to the camps (scripts/main.gd). A new game picks
## its seed here (or takes main.new_game's pending one) and places the ruins;
## a load (SaveGame.pending non-empty) waits for load_state() from apply_save.
func setup(p_main: Node, p_town: RefCounted) -> void:
	main = p_main
	town = p_town
	name = "Ruins"
	for i in 2:
		var p := ART_DIR + ("ruin_a.png" if i == 0 else "ruin_b.png")
		_tex[i] = load(p) if ResourceLoader.exists(p) else null
	var gp := ART_DIR + "ruin_glow.png"
	_glow_tex = load(gp) if ResourceLoader.exists(gp) else null
	_register_def()
	if SaveGame.pending.is_empty():
		seed = take_seed()
		_place_all([])
	else:
		pending_seed_set = false   # a load takes its seed from the save


func _process(delta: float) -> void:
	tick(delta)


## Per-frame bookkeeping: the glow's slow pulse clock and attaching the glow
## once day_night exists (it is built after the camps, ruins included).
func tick(delta: float) -> void:
	_t += delta
	_ensure_glow()


# --- Guards' unit type -------------------------------------------------------------

## Level-1 dungeon skeleton stats (data/dungeons.json), registered in the town
## army as "skeleton@1" the way raids.gd kind_for() does, with aggro 4 tiles.
func _register_def() -> void:
	var army: Node2D = town.army
	var d = JSON.parse_string(FileAccess.get_file_as_string(DUNGEONS_PATH))
	if not d is Dictionary:
		push_error("ruins: could not read %s" % DUNGEONS_PATH)
		return
	var base: Dictionary = Dictionary(Dictionary(d.get("units", {})).get("skeleton", {})).duplicate(true)
	if base.is_empty():
		push_error("ruins: no skeleton in %s" % DUNGEONS_PATH)
		return
	var s: Dictionary = d.get("scaling", {})
	var lvl := 1   # the level-1 dungeon skeleton: its base stats, no scaling
	var k_hp := 1.0 + float(s.get("hp_per_level", 0.0)) * (lvl - 1)
	var k_dmg := 1.0 + float(s.get("damage_per_level", 0.0)) * (lvl - 1)
	base.hp = maxi(1, roundi(float(base.get("hp", 10)) * k_hp))
	if int(base.get("damage", 0)) > 0:
		base.damage = maxi(1, roundi(float(base.damage) * k_dmg))
	base.erase("cave")
	base["aggro"] = AGGRO
	army.defs[GUARD_KIND] = base


# --- Placement ------------------------------------------------------------------

## The lower band (build area) starts at row `build_band_y()`. A ruin's whole
## footprint and its guards' leash stay above it. Maps may declare
## "build_band_y"; the 48 x 64 maps do not, and the band is the bottom 28 of
## the 64 rows (y = 36, CLAUDE.md).
func build_band_y() -> int:
	var v = town.map_data.get("build_band_y", null)
	if v is int or v is float:
		return int(v)
	var h: int = int(town.catalog.grid_size.y)
	if h <= 0:
		h = town.model.height
	return int(floor(float(h) * 36.0 / 64.0))


## All 3 x 3 origins that obey every placement rule (and are clear of the
## ruins already placed), in scan order. The rules read the BASE MAP only
## (its water, rock, objects and caves rects, the base-map camps' halls, the
## base rectangle), never the live terrain or trees, so a load (also after
## the map grew, a camp was won or a tree chopped) rebuilds the same
## candidates. A cell a tree stands on is free ground here: _clear_trees()
## fells it once the ruin is placed.
func candidates() -> Array:
	var grid: Vector2i = town.catalog.grid_size
	if grid.x <= 0 or grid.y <= 0:
		grid = Vector2i(48, 64)
	var base := Rect2i(Vector2i.ZERO, grid)
	var band := build_band_y()
	var st: Array = town.map_data.get("start_camera_tile", [grid.x / 2, grid.y / 2])
	var start := Vector2(int(st[0]), int(st[1])) + Vector2(0.5, 0.5)
	var md: Dictionary = town.map_data
	var blocked := {}
	var water_c: Array = []
	for rect in md.get("water", []):
		for yy in range(int(rect[1]), int(rect[1]) + int(rect[3])):
			for xx in range(int(rect[0]), int(rect[0]) + int(rect[2])):
				var wc := Vector2i(xx, yy)
				if base.has_point(wc):
					blocked[wc] = true
					water_c.append(Vector2(xx, yy) + Vector2(0.5, 0.5))
	for rect in md.get("obstacles", []):
		for yy in range(int(rect[1]), int(rect[1]) + int(rect[3])):
			for xx in range(int(rect[0]), int(rect[0]) + int(rect[2])):
				var rc := Vector2i(xx, yy)
				if base.has_point(rc):
					blocked[rc] = true
	for o in md.get("objects", []):
		var oc := Vector2i(int(o.tile[0]), int(o.tile[1]))
		if base.has_point(oc):
			blocked[oc] = true
	var cave_c: Array = []
	for c in md.get("caves", []):
		var ct := Vector2i(int(c.tile[0]), int(c.tile[1]))
		cave_c.append(Vector2(ct) + Vector2.ONE)
		for dy in 2:
			for dx in 2:
				blocked[ct + Vector2i(dx, dy)] = true
	var rs: Dictionary = town.caves.raid_source if town.caves != null else {}
	if not rs.is_empty():
		cave_c.append(Vector2(rs.get("center", Vector2(rs.tile) + Vector2.ONE)))
	var camp_c: Array = []
	if town.camps != null:
		for c in town.camps.camps:
			var cc: Vector2 = Vector2(c.center)
			if not base.has_point(Vector2i(floori(cc.x), floori(cc.y))):
				continue   # a grown map's newer land: not on the base map
			camp_c.append(cc)
			for cell in town.model.footprint(Vector2i(c.origin), Vector2i(2, 2)):
				if base.has_point(cell):
					blocked[cell] = true   # the camp's 2x2 hall / Camp Hall spot
	var ruin_c: Array = []
	for r in ruins:
		ruin_c.append(Vector2(r.center))
	var out: Array = []
	for oy in range(base.position.y + EDGE, base.end.y - EDGE):
		for ox in range(base.position.x + EDGE, base.end.x - EDGE):
			if ox + FOOTPRINT.x > base.end.x - EDGE or oy + FOOTPRINT.y > base.end.y - EDGE:
				continue
			if oy + FOOTPRINT.y > band:
				continue   # every footprint tile is above the build band
			var c := Vector2(ox, oy) + Vector2(FOOTPRINT) / 2.0
			if c.y + LEASH > float(band) - 0.5:
				continue   # the guards' leash never reaches the build area
			if c.distance_to(start) <= MIN_FROM_START:
				continue
			if _too_close(c, cave_c) or _too_close(c, camp_c) or _too_close(c, ruin_c):
				continue
			if _too_close(c, water_c):
				continue
			var open := true
			for cell in town.model.footprint(Vector2i(ox, oy), FOOTPRINT):
				if blocked.has(cell):
					open = false
					break
			if open:
				out.append(Vector2i(ox, oy))
	return out


static func _too_close(c: Vector2, points: Array) -> bool:
	for p in points:
		if c.distance_to(p) < MIN_GAP:
			return true
	return false


## Seeded picks for this map + seed (see `seed`). `guards_left`: per ruin, how
## many of its 3 guards stand (empty = all 3, a new game; the v22 upgrade).
func _place_all(guards_left: Array) -> void:
	var want_guards := GUARDS
	for k in RUINS_PER_MAP:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%s:ruins:%d:%d" % [town.map_id, seed, k])
		var cands := candidates()
		for i in range(cands.size() - 1, 0, -1):   # seeded shuffle
			var j := rng.randi_range(0, i)
			var tmp = cands[i]
			cands[i] = cands[j]
			cands[j] = tmp
		if cands.is_empty():
			print("ruins: %s seed %d: only %d of %d ruins placed (ruin %d has no 3x3 spot clear of the start, caves, camps, water, the map edge and the build band)" % [town.map_id, seed, ruins.size(), RUINS_PER_MAP, k])
			break
		var o: Vector2i = cands[0]
		var r := {"id": "r%d" % k, "origin": o, "center": Vector2(o) + Vector2(FOOTPRINT) / 2.0,
			"variant": rng.randi_range(0, 1)}
		ruins.append(r)
		_clear_trees(r)
		town.army.register_leash(leash_id(r), r.center, LEASH)
		var n := want_guards
		if k < guards_left.size() and (guards_left[k] is int or guards_left[k] is float):
			n = clampi(int(guards_left[k]), 0, GUARDS)
		_spawn_guards(r, n)
	queue_redraw()
	_redraw_glow()


## No tree may stand under a ruin (rock, water and objects were excluded by
## the open-ground rule): fell whatever is there, quietly.
func _clear_trees(r: Dictionary) -> void:
	if town.trees == null:
		return
	for cell in town.model.footprint(Vector2i(r.origin), FOOTPRINT):
		town.trees.remove_tree(cell)


static func leash_id(r: Dictionary) -> String:
	return "ruin:" + str(r.id)


## The 3 carpet tiles of ruin `r` (the middle column of its 3 x 3 footprint),
## where its guards stand.
static func carpet_tiles(r: Dictionary) -> Array:
	var o := Vector2i(r.origin)
	return [Vector2i(o.x + 1, o.y), Vector2i(o.x + 1, o.y + 1), Vector2i(o.x + 1, o.y + 2)]


func _spawn_guards(r: Dictionary, n: int) -> void:
	var army: Node2D = town.army
	var tiles: Array = carpet_tiles(r)
	for i in mini(n, tiles.size()):
		var t: Vector2i = tiles[i]
		army.spawn(GUARD_KIND, t, {"ruin": str(r.id), "cave": leash_id(r), "home": t})


# --- Read-only lookups (the click inspector, tests) ------------------------------

func get_ruin(id: String) -> Dictionary:
	for r in ruins:
		if str(r.id) == id:
			return r
	return {}


## The ruin whose 3 x 3 footprint holds `cell` ({} = none).
func ruin_at_cell(cell: Vector2i) -> Dictionary:
	for r in ruins:
		if Rect2i(Vector2i(r.origin), FOOTPRINT).has_point(cell):
			return r
	return {}


func guards(r: Dictionary) -> Array:
	return town.army.units.filter(func(u): return str(u.get("ruin", "")) == str(r.id))


## Glow points for a later real-light pass (B-lights hook):
## [{pos: Vector2 (world px, ruin centre), radius: tiles, color: Color}].
func glow_points() -> Array:
	var out: Array = []
	for r in ruins:
		out.append({"pos": Vector2(r.center) * TILE, "radius": GLOW_RADIUS, "color": GLOW_COLOR})
	return out


# --- Save games ------------------------------------------------------------------

## {seed, guards: [guards left per ruin]} (save version 23).
func save_state() -> Dictionary:
	var g: Array = []
	for r in ruins:
		g.append(guards(r).size())
	return {"seed": seed, "guards": g}


## Put the saved seed and guard counts back (or a v22 upgrade's).
func load_state(seed_val, guards_val) -> void:
	for u in town.army.units.filter(func(x): return x.has("ruin")):
		town.army.remove_unit(u)
	for r in ruins:
		town.army.leash.erase(leash_id(r))
	ruins.clear()
	seed = int(seed_val) if (seed_val is int or seed_val is float) else hash(town.map_id)
	_register_def()   # a saved skeleton raider def may have been loaded over it (raids.load_state)
	var g: Array = guards_val if guards_val is Array else []
	_place_all(g)


# --- Night glow ------------------------------------------------------------------

func _ensure_glow() -> void:
	if _glow != null or main == null:
		return
	var dn = main.get("day_night")
	if dn == null or dn.get("overlay_layer") == null or _glow_tex == null:
		return
	_glow = Glow.new()
	_glow.ruins = self
	_glow.tex = _glow_tex
	_glow.day_night = dn
	dn.overlay_layer.add_child(_glow)
	_glow.visible = false


func _redraw_glow() -> void:
	if _glow != null and is_instance_valid(_glow):
		_glow.queue_redraw()


## Additive curse-ramp glow over the night darkness (cheap: one texture per
## ruin, no light node). Strength follows day_night's phase glow (0 by day);
## off with Look.lights; Reduce motion holds the pulse still.
class Glow extends Node2D:
	var ruins: Node2D
	var tex: Texture2D
	var day_night: Node

	func _ready() -> void:
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = mat
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _process(_delta: float) -> void:
		if ruins == null or day_night == null or ruins.ruins.is_empty():
			visible = false
			return
		var ov = day_night.get("overlay")
		var dark := float(ov.strength) if ov != null else 0.0
		var lit := bool(day_night.get("enabled")) and Look.lights and dark > 0.01
		visible = lit and day_night.get("layer") != null and day_night.layer.visible
		if not visible:
			return
		var a := clampf(dark, 0.0, 1.0) * float(ruins.GLOW_ALPHA)
		if Look.motion():
			a *= 0.86 + 0.14 * sin(float(ruins._t) * 1.7)
		modulate = Color(1.0, 1.0, 1.0, a)

	func _draw() -> void:
		if ruins == null or tex == null:
			return
		var half := Vector2(tex.get_width(), tex.get_height()) / 2.0
		for r in ruins.ruins:
			var c: Vector2 = Vector2(r.center) * 16.0
			draw_texture(tex, (c - half).round())


# --- Drawing ---------------------------------------------------------------------

func _draw() -> void:
	for r in ruins:
		var t: Texture2D = _tex.get(int(r.variant))
		var at := Vector2(Vector2i(r.origin) * TILE)
		var rect := Rect2(at, Vector2(FOOTPRINT * TILE))
		if t != null:
			Tex.draw_shadow(self, t, rect)
			draw_texture(t, at)
		else:
			draw_rect(rect, Color("67696d"))                       # palette grey2
			draw_rect(Rect2(at + Vector2(20, 0), Vector2(8, 48)), Color("741d22"))   # carpet1
