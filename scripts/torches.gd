extends Node2D
## Dusk C-torches (K4): random torches with rich code-drawn flames, 2 braziers
## at every enemy camp, hand-placed editor torches and the quiet crackle.
##
## Placement: seeded from hash("<map_id>:torches") mixed with the saved
## ruin_seed (C-ruins' key, save v23; no new save key), from the BASE MAP only
## (map data, the seeded forest of tree_gen, caves, camps, ruins, the start
## Keep), above the build band (y < build_band_y, the lower band y >= 36 on
## the 48 x 64 maps), on free ground only: never on water, rock, an object, a
## cave, camp land or hall, a tree, a ruin, the start Keep or a building.
## Along forest edges (8-adjacent to a tree), cave mouths (within cave_max
## tiles of a cave), and near the camps (2 each, seeded). Braziers: 2 per
## enemy camp (brazier_offsets around the 2x2 hall). Editor torches come from
## the map JSON "torches": [[x, y], ...] (optional; old maps without it load)
## and are added to the random ones.
## A building placed over a torch removes it: the live list is the seeded list
## minus every tile a building covers, so a save/load keeps it gone with no new
## key (derive it from the buildings). A won or overrun camp's braziers go out.
##
## The flame (tools-free, code-drawn at setup into one small atlas texture):
## frames (6-8, data "frames") drawn from the Dusk palette's ember ramp with
## palette cycling (S6): pixel colour index = (brightness band + frame) % 5, so
## the ramp rotates inside the flame each frame; rising 1 px embers (D8:
## gold3 -> gold2 -> red3 -> red1, capped), a thin smoke wisp (D5: grey2,
## drifting, fading), heat haze close up (P6: a few 1 px warm shimmer rows
## above the flame when the torch is near the view centre, shifted one whole
## pixel), and a stepped 3-level flicker on its light (B-lights' fire flicker,
## data day_night.json lights_pass flicker).
##
## One CanvasItem on its own follow-viewport CanvasLayer (layer 2, above the
## world and the day/night screen pass so the flames stay warm at night, under
## the HUD): every frame is a region of ONE atlas texture, so the lot batches.
## Culled to the camera view, embers capped. Reduce motion (Look) holds frame
## 0 and stops embers, smoke and haze. Lights = Off: the flames still show,
## no PointLight2D (B-lights' pool picks the nearest as real lights and draws
## the rest as glow sprites through data/day_night.json "torch" / "brazier").
## By day the flame shows and the light is off (the night glow is 0).
##
## Crackle: tools/make_sfx.py's "crackle" (quiet, under menu_open's peak),
## played by Sfx near the camera at night only (day_night glow >= crackle_glow)
## and only while a torch stands within crackle_near_px of the view.
##
## Switch: Torches.forced -1 (real rule: on in the real game only), 0 off,
## 1 on; every -s suite and sim runs without torches unless it sets forced = 1.

const TILE := 16
const DATA_PATH := "res://data/torches.json"
const TREES_DATA := "res://data/trees.json"
const PALETTE := "res://assets/palette/corner_kingdoms.gpl"
const TreeGenScript := preload("res://scripts/tree_gen.gd")
## Dusk C-weather-fx: the wisp's lean downwind while the weather wind blows.
const WeatherFxScript := preload("res://scripts/weather_fx.gd")
const CELL_W := 16
const CELL_H := 20
const LAYER := 2

## -1 = automatic (on in the real game only), 0 = off, 1 = on.
static var forced := -1


static func on() -> bool:
	if forced >= 0:
		return forced == 1
	var loop := Engine.get_main_loop()
	return loop == null or loop.get_script() == null


## The torch flames (one CanvasItem; every flame, ember and wisp is a region of
## the single atlas texture).
class View extends Node2D:
	var owner_torches = null

	func _draw() -> void:
		if owner_torches != null:
			owner_torches.draw_view(self)


## The base map as tree_gen saw it when it seeded the forest at a new game:
## water, rock, objects and caves only (no live buildings, no trees, no camps).
class TBaseTown extends RefCounted:
	var model: GridModel
	var caves = null
	var camps = null
	var map_data: Dictionary = {}
	var map_id := ""


class TCavesShim extends RefCounted:
	var caves: Array = []
	var raid_source: Dictionary = {}


static func _read_palette(path: String) -> Dictionary:
	var out := {}
	if not FileAccess.file_exists(path):
		return out
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var p := line.strip_edges().replace("\t", " ").split(" ", false)
		if p.size() >= 4 and p[0].is_valid_int() and p[1].is_valid_int() and p[2].is_valid_int():
			out[p[3].strip_edges()] = Color8(int(p[0]), int(p[1]), int(p[2]))
	return out


var main: Node
var town: RefCounted
var cfg: Dictionary = {}
var enabled := false
var layer: CanvasLayer = null
var view_node: Node2D = null
var atlas: ImageTexture = null
var frames := 8
var frame_fps := 8.0
var torch_frames: Array = []       ## Rect2 in the atlas per frame (row 0)
var brazier_frames: Array = []     ## Rect2 in the atlas per frame (row 1)
var px_region := Rect2()           ## the 1 px white cell (embers, smoke, haze)
## Every seeded / editor torch: [{tile: Vector2i, pos: Vector2, seed: int,
##   kind: "torch", editor: bool}]
var torches: Array = []
## The camp braziers: [{tile, pos, seed, kind: "brazier", camp: String}]
var camp_braziers: Array = []
## The live ones (not covered by a building; braziers of a living camp), in
## draw order: torches then braziers. Tests read this.
var active: Array = []

var _pal: Dictionary = {}
var _ramp_names: Array = []
var _ramp: Array = []
var _emb_cols: Array = []
var _col_smoke: Color = DuskColours.GREY2
var _col_haze: Color = DuskColours.EMBER3
var _flame_used: Array = []
var _key_used := ""
var _active_sig := ""
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _crackle_t := 0.8
var _at_dungeon := false
## Draw counters of the last _draw (tests, shots).
var drawn_frames := 0
var drawn_embers := 0
var drawn_smoke := 0
var drawn_haze := 0


## Made by main._ready() next to the ruins (after them, so the new game's ruin
## seed and ruins are known). The CanvasLayer with the flames is added to main
## (it follows the camera, above the day/night screen pass and under the UI).
func setup(p_main: Node, p_town: RefCounted) -> void:
	main = p_main
	town = p_town
	name = "Torches"
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	cfg = d if d is Dictionary else {}
	_pal = _read_palette(PALETTE)
	frames = clampi(int(cfg.get("frames", 8)), 6, 8)
	frame_fps = maxf(float(cfg.get("frame_fps", 8.0)), 0.1)
	_ramp_names = cfg.get("ember_ramp", ["ember0", "ember1", "ember2", "ember3", "ember4"])
	_ramp.clear()
	for n in _ramp_names:
		if _pal.has(str(n)):
			_ramp.append(_pal[str(n)])
	if _ramp.is_empty():
		_ramp = [DuskColours.EMBER3]
	_emb_cols = [_pal.get("gold3", DuskColours.GOLD3), _pal.get("gold2", DuskColours.GOLD2),
		_pal.get("red3", DuskColours.RED3), _pal.get("red1", DuskColours.RED1)]
	_col_smoke = _pal.get("grey2", DuskColours.GREY2)
	_col_haze = _pal.get("ember3", DuskColours.EMBER3)
	_build_atlas()
	_rng.seed = hash("torches:crackle")
	_crackle_t = 0.8
	layer = CanvasLayer.new()
	layer.name = "TorchLayer"
	layer.layer = LAYER
	layer.follow_viewport_enabled = true
	main.add_child(layer)
	var v := View.new()
	v.name = "Flames"
	v.owner_torches = self
	view_node = v
	layer.add_child(view_node)
	enabled = true
	sync(true)


func _process(delta: float) -> void:
	tick(delta)


func _col(n: String) -> Color:
	return _pal.get(n, DuskColours.GREY2)


# --- The flame atlas (code-drawn, Dusk palette only) ---------------------------

func _build_atlas() -> void:
	var w := CELL_W * frames
	var h := CELL_H * 2 + 1
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	_flame_used.clear()
	for f in frames:
		_paint_torch_frame(img, f * CELL_W, 0, f)
	for f in frames:
		_paint_brazier_frame(img, f * CELL_W, CELL_H, f)
	# The 1 px white cell every ember, smoke pixel and haze row is drawn with
	# (modulated to its palette colour).
	img.set_pixel(0, CELL_H * 2, Color(1, 1, 1, 1))
	torch_frames.clear()
	brazier_frames.clear()
	for f in frames:
		torch_frames.append(Rect2(f * CELL_W, 0, CELL_W, CELL_H))
		brazier_frames.append(Rect2(f * CELL_W, CELL_H, CELL_W, CELL_H))
	px_region = Rect2(0, CELL_H * 2, 1, 1)
	atlas = ImageTexture.create_from_image(img)


func _put(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() and c.a > 0.0:
		img.set_pixel(x, y, c)


## One flame pixel: palette cycling (S6) through the ember ramp. `band` 0 (outer,
## dim) .. 4 (core, bright); frame `f` rotates the colour inside the ramp.
func _flame_colour(band: int, f: int) -> Color:
	var idx := posmod(band + f, _ramp.size())
	var c: Color = _ramp[idx]
	if not _flame_used.has(c):
		_flame_used.append(c)
	return c


func _paint_torch_frame(img: Image, ox: int, oy: int, f: int) -> void:
	var outline := _col("outline")
	var brown1 := _col("brown1")
	var brown2 := _col("brown2")
	var grey1 := _col("grey1")
	var ember0 := _col("ember0")
	var ember1 := _col("ember1")
	# base plate, post, bowl
	for x in range(6, 10):
		_put(img, ox + x, oy + 18, outline)
	for y in range(11, 18):
		_put(img, ox + 7, oy + y, outline)
		_put(img, ox + 8, oy + y, brown2 if y % 3 != 0 else brown1)
	for x in range(6, 10):
		_put(img, ox + x, oy + 17, brown1)
	# bowl: rim with coals (y 9), body (y 10); the flame sits above (y 8 .. 2)
	for x in range(6, 10):
		_put(img, ox + x, oy + 9, ember0 if x % 2 == 0 else ember1)
		_put(img, ox + x, oy + 10, grey1)
	for y in [9, 10]:
		_put(img, ox + 5, oy + y, outline)
		_put(img, ox + 10, oy + y, outline)
	_put(img, ox + 5, oy + 10, _col("brown1"))
	_put(img, ox + 10, oy + 10, _col("brown1"))
	# flame: 7 rows (y 8 .. 2), width by row, wobbling sway and height per frame
	var widths := [6, 5, 5, 4, 3, 2, 1]
	var sway: int = [0, 0, 1, 0, -1, 0, 1, 0][f % 8]
	for r in 7:
		if r == 6 and (f == 2 or f == 5):
			continue   # a shorter tip on these frames
		var w: int = widths[r]
		if r == 1 and f % 2 == 1:
			w += 1
		if r == 3 and f % 3 == 0:
			w = maxi(1, w - 1)
		if r == 5 and f == 4:
			w = 1
		var s: int = sway if r >= 3 else 0
		var x0: int = 8 - w / 2 + s
		for i in w:
			var d := absf(float(i) - float(w - 1) / 2.0) / maxf(float(w) / 2.0, 1.0)
			var band := clampi(roundi((1.0 - d) * 2.0 + (1.0 - float(r) / 6.0) * 2.0), 0, 4)
			_put(img, ox + x0 + i, oy + 8 - r, _flame_colour(band, f))


func _paint_brazier_frame(img: Image, ox: int, oy: int, f: int) -> void:
	var outline := _col("outline")
	var grey0 := _col("grey0")
	var grey1 := _col("grey1")
	var ash1 := _col("ash1")
	var ember0 := _col("ember0")
	var ember1 := _col("ember1")
	# legs (y 14..19)
	for y in range(14, 19):
		_put(img, ox + 5, oy + y, outline)
		_put(img, ox + 6, oy + y, grey1)
		_put(img, ox + 9, oy + y, grey1)
		_put(img, ox + 10, oy + y, outline)
	for x in range(5, 11):
		_put(img, ox + x, oy + 19, outline)
	# bowl rim with coals (y 9), body (y 10..13); the flame sits above (y 8 .. 1)
	for x in range(4, 12):
		_put(img, ox + x, oy + 9, outline)
	for x in range(5, 11):
		_put(img, ox + x, oy + 9, ember0 if x % 2 == 0 else ember1)
	for y in range(10, 14):
		var half := 4 if y <= 11 else 3
		for x in range(8 - half, 8 + half):
			var c := grey1 if y == 10 else grey0
			if y == 10 and (x == 5 or x == 10):
				c = ash1
			_put(img, ox + x, oy + y, c)
	# flame: 8 rows (y 8 .. 1)
	var widths := [8, 8, 7, 6, 5, 4, 3, 2]
	var sway: int = [0, 0, 1, 0, -1, 0, 1, 0][f % 8]
	for r in 8:
		if r == 7 and (f == 1 or f == 6):
			continue
		var w: int = widths[r]
		if r == 2 and f % 2 == 0:
			w -= 1
		if r == 4 and f % 3 == 0:
			w = maxi(1, w - 1)
		var s: int = sway if r >= 4 else 0
		var x0: int = 8 - w / 2 + s
		for i in w:
			var d := absf(float(i) - float(w - 1) / 2.0) / maxf(float(w) / 2.0, 1.0)
			var band := clampi(roundi((1.0 - d) * 2.0 + (1.0 - float(r) / 7.0) * 2.0), 0, 4)
			_put(img, ox + x0 + i, oy + 8 - r, _flame_colour(band, f))


## The palette colours the flame frames use (tests: all in the Dusk ember ramp).
func flame_colours() -> Array:
	return _flame_used.duplicate()


# --- Placement -------------------------------------------------------------------

func _build_band() -> int:
	var v = town.map_data.get("build_band_y", null)
	if v is int or v is float:
		return int(v)
	var h := 0
	if town.catalog != null and town.catalog.get("grid_size") != null:
		h = int(town.catalog.grid_size.y)
	if h <= 0:
		h = town.model.height
	return int(floor(float(h) * 36.0 / 64.0))


func _ruin_seed() -> int:
	if main != null and main.get("ruins") != null:
		return int(main.ruins.seed)
	return 0


func _ruin_sig() -> String:
	if main == null or main.get("ruins") == null:
		return ""
	var out := ""
	for r in main.ruins.ruins:
		out += "%s:%d,%d;" % [str(r.id), int(r.origin.x), int(r.origin.y)]
	return out


func _editor_list() -> Array:
	if town == null or not (town.map_data is Dictionary):
		return []
	var raw = town.map_data.get("torches", [])
	return raw if raw is Array else []


func _key() -> String:
	return "%s|%d|%s|%s|%s" % [str(town.map_id), _ruin_seed(), _ruin_sig(), _camp_sig(), str(_editor_list())]


## The base-map camps (a grown map's newer camps never move the base torches).
func _camp_sig() -> String:
	if town.camps == null:
		return ""
	var base := Rect2i(0, 0, 48, 64)
	var out := ""
	for c in town.camps.camps:
		var cc := Vector2(c.center)
		if not base.has_point(Vector2i(floori(cc.x), floori(cc.y))):
			continue
		out += "%s:%d,%d;" % [str(c.id), int(c.origin.x), int(c.origin.y)]
	return out


## Rebuild the torch list if the map / ruin seed / editor torches changed (a
## load puts the saved ruin_seed in after _ready). `force`: always rebuild.
func sync(force := false) -> void:
	if not enabled:
		return
	var k := _key()
	if not force and k == _key_used:
		return
	_key_used = k
	_rebuild()


static func _seed_of(prefix: String, t: Vector2i) -> int:
	return hash("%s:%d:%d" % [prefix, t.x, t.y])


func _torch_entry(t: Vector2i, editor := false) -> Dictionary:
	return {"tile": t, "pos": Vector2(t) * TILE + Vector2(8, 2),
		"seed": _seed_of("torch", t), "kind": "torch", "editor": editor}


func _brazier_entry(t: Vector2i, camp_id: String) -> Dictionary:
	return {"tile": t, "pos": Vector2(t) * TILE + Vector2(8, 2),
		"seed": _seed_of("brazier", t), "kind": "brazier", "camp": camp_id}


func _free_ground(t: Vector2i, blocked: Dictionary, grid: Vector2i) -> bool:
	if blocked.has(t):
		return false
	return t.x >= 0 and t.y >= 0 and t.x < grid.x and t.y < grid.y


## The base-map forest tiles exactly as tree_gen.base_tiles() seeds them at a
## new game (before the camps exist and before any tree, ruin, building or
## grown land): water, rock, objects and the caves' 2x2 terrain only.
func _base_tree_tiles(md: Dictionary, grid: Vector2i, tree_cfg: Dictionary) -> Array:
	var model := GridModel.new(grid.x, grid.y)
	for r in md.get("water", []):
		if r is Array and r.size() >= 4:
			for y in range(int(r[1]), int(r[1]) + int(r[3])):
				for x in range(int(r[0]), int(r[0]) + int(r[2])):
					model.set_terrain(Vector2i(x, y), "water", true)
	for r in md.get("obstacles", []):
		if r is Array and r.size() >= 4:
			for y in range(int(r[1]), int(r[1]) + int(r[3])):
				for x in range(int(r[0]), int(r[0]) + int(r[2])):
					model.set_terrain(Vector2i(x, y), "rock", true)
	for o in md.get("objects", []):
		var ot = o.get("tile", []) if o is Dictionary else []
		if ot is Array and ot.size() >= 2:
			var t := Vector2i(int(ot[0]), int(ot[1]))
			if model.is_free(t):
				model.set_terrain(t, "object", true)
	var cave_dicts: Array = []
	for c in md.get("caves", []):
		if not (c is Dictionary) or not (c.get("tile") is Array) or c.tile.size() < 2:
			continue
		var ct := Vector2i(int(c.tile[0]), int(c.tile[1]))
		for dy in 2:
			for dx in 2:
				model.set_terrain(ct + Vector2i(dx, dy), "cave", true)
		cave_dicts.append({"center": Vector2(ct) + Vector2(1, 1),
			"leash_radius": float(c.get("leash_radius", 7)),
			"spawn_radius": float(c.get("spawn_radius", 3))})
	var raid: Dictionary = {}
	if town.caves != null and town.caves.raid_source is Dictionary:
		raid = town.caves.raid_source
		if raid.has("tile"):
			var rt := Vector2i(int(raid.tile[0]), int(raid.tile[1])) if raid.tile is Array else Vector2i(raid.tile)
			for dy in 2:
				for dx in 2:
					model.set_terrain(rt + Vector2i(dx, dy), "cave", true)
	var shim := TBaseTown.new()
	shim.model = model
	var cs := TCavesShim.new()
	cs.caves = cave_dicts
	cs.raid_source = raid
	shim.caves = cs
	shim.camps = null
	shim.map_data = md
	shim.map_id = str(town.map_id)
	return TreeGenScript.base_tiles(shim, tree_cfg)


func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _too_near(t: Vector2i, taken: Dictionary, gap: int) -> bool:
	if gap <= 1:
		return taken.has(t)
	for dy in range(-gap + 1, gap):
		for dx in range(-gap + 1, gap):
			if taken.has(t + Vector2i(dx, dy)):
				return true
	return false


func _rebuild() -> void:
	torches.clear()
	camp_braziers.clear()
	active.clear()
	_active_sig = ""
	var md: Dictionary = town.map_data if town.map_data is Dictionary else {}
	var band := _build_band()
	var grid := Vector2i(48, 64)
	if town.catalog != null and town.catalog.get("grid_size") != null and int(town.catalog.grid_size.x) > 0:
		grid = Vector2i(town.catalog.grid_size)
	var base := Rect2i(Vector2i.ZERO, grid)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:torches:%d" % [str(town.map_id), _ruin_seed()])
	# solid: ground neither a torch nor a brazier may stand on, from the BASE
	# MAP only (map data, base caves, base camps, ruins, start, the seeded
	# base forest), so a load and a grown map rebuild the very same list.
	var solid := {}
	for key in ["water", "obstacles"]:
		for r in md.get(key, []):
			if not (r is Array) or r.size() < 4:
				continue
			for y in range(int(r[1]), int(r[1]) + int(r[3])):
				for x in range(int(r[0]), int(r[0]) + int(r[2])):
					solid[Vector2i(x, y)] = true
	for o in md.get("objects", []):
		var ot = o.get("tile", []) if o is Dictionary else []
		if ot is Array and ot.size() >= 2:
			solid[Vector2i(int(ot[0]), int(ot[1]))] = true
	# caves (their 2x2 block, from the map file)
	var cave_list: Array = []
	for c in md.get("caves", []):
		if not (c is Dictionary) or not (c.get("tile") is Array) or c.tile.size() < 2:
			continue
		var ct := Vector2i(int(c.tile[0]), int(c.tile[1]))
		cave_list.append(ct)
		for dy in 2:
			for dx in 2:
				solid[ct + Vector2i(dx, dy)] = true
	# camps on the base map: their 2x2 hall is solid, their ring land blocks
	# torches (the braziers stand on it)
	var camp_list: Array = []
	var camp_land := {}
	if town.camps != null:
		for c in town.camps.camps:
			var cc := Vector2(c.center)
			if not base.has_point(Vector2i(floori(cc.x), floori(cc.y))):
				continue
			camp_list.append(c)
			for dy in 2:
				for dx in 2:
					solid[Vector2i(c.origin) + Vector2i(dx, dy)] = true
			for cell in town.camps.land_cells(cc):
				if base.has_point(cell):
					camp_land[cell] = true
	# the ruins' 3 x 3 footprints
	if main != null and main.get("ruins") != null:
		for r in main.ruins.ruins:
			for dy in 3:
				for dx in 3:
					solid[Vector2i(r.origin) + Vector2i(dx, dy)] = true
	# the start Keep's 3 x 3
	var st: Array = md.get("start_camera_tile", [24, 40])
	if st.size() >= 2:
		var sc := Vector2i(int(st[0]), int(st[1]))
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				solid[sc + Vector2i(dx, dy)] = true
	# the seeded base-map forest (tree_gen.base_tiles: map id only)
	var tree_cfg: Dictionary = {}
	var td = JSON.parse_string(FileAccess.get_file_as_string(TREES_DATA))
	if td is Dictionary:
		tree_cfg = td
	var tree_set := {}
	for t in _base_tree_tiles(md, grid, tree_cfg):
		tree_set[t] = true
		solid[t] = true
	var blocked := solid.duplicate()
	for cell in camp_land:
		blocked[cell] = true
	# every free tile above the build band
	var free_tiles: Array = []
	for y in range(0, mini(band, grid.y)):
		for x in grid.x:
			var t := Vector2i(x, y)
			if _free_ground(t, blocked, grid):
				free_tiles.append(t)
	var taken := {}
	# 1. a torch at every cave mouth
	var per_cave := int(cfg.get("cave_torches", 1))
	var cmin := float(cfg.get("cave_min", 1.5))
	var cmax := float(cfg.get("cave_max", 5.0))
	for ct in cave_list:
		for k in per_cave:
			var cands: Array = []
			for t in free_tiles:
				if taken.has(t):
					continue
				var d: float = Vector2(t).distance_to(Vector2(ct))
				if d >= cmin and d <= cmax:
					cands.append(t)
			_shuffle(cands, rng)
			for t in cands:
				torches.append(_torch_entry(t))
				taken[t] = true
				break
	# 2. camp torches and the two braziers at every enemy camp
	var per_camp := int(cfg.get("camp_torches", 2))
	var gap := int(cfg.get("min_gap_tiles", 2))
	var ring := float(town.camps.ring()) if town.camps != null else 5.0
	var offs: Array = cfg.get("brazier_offsets", [[-1, 0], [2, 1]])
	for c in camp_list:
		var center: Vector2 = Vector2(c.center)
		var ccands: Array = []
		for t in free_tiles:
			if taken.has(t):
				continue
			var d: float = Vector2(t).distance_to(center)
			if d >= ring + 0.5 and d <= ring + 2.5:
				ccands.append(t)
		_shuffle(ccands, rng)
		var got := 0
		for t in ccands:
			if got >= per_camp:
				break
			if _too_near(t, taken, gap):
				continue
			torches.append(_torch_entry(t))
			taken[t] = true
			got += 1
		for k in int(cfg.get("camp_braziers", 2)):
			var off: Array = offs[k % offs.size()] if offs.size() > 0 else [-1, 0]
			var want := Vector2i(c.origin) + Vector2i(int(off[0]), int(off[1]))
			var bt := want
			if not _free_ground(bt, solid, grid) or taken.has(bt):
				bt = _nearest_camp_spot(c, want, solid, taken, grid)
			if bt.x < 0:
				continue
			camp_braziers.append(_brazier_entry(bt, str(c.id)))
			taken[bt] = true
	# 3. torches along the forest edges
	var want_edges := int(cfg.get("forest_edges", 24))
	var edges: Array = []
	for t in free_tiles:
		if taken.has(t):
			continue
		var adj := false
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				if tree_set.has(t + Vector2i(dx, dy)):
					adj = true
					break
			if adj:
				break
		if adj:
			edges.append(t)
	_shuffle(edges, rng)
	var placed := 0
	for t in edges:
		if placed >= want_edges:
			break
		if _too_near(t, taken, gap):
			continue
		torches.append(_torch_entry(t))
		taken[t] = true
		placed += 1
	# 4. the editor's hand-placed torches (map JSON "torches")
	for p in _editor_list():
		if not (p is Array) or p.size() < 2:
			continue
		var t := Vector2i(int(p[0]), int(p[1]))
		if not base.has_point(t):
			continue
		var dup := false
		for e in torches:
			if e.tile == t:
				e["editor"] = true
				dup = true
				break
		if not dup:
			torches.append(_torch_entry(t, true))
	_refresh_active()
	_redraw()


## A free tile of the camp's own land nearest `want` (a blocked brazier spot).
func _nearest_camp_spot(c: Dictionary, want: Vector2i, solid: Dictionary, taken: Dictionary, grid: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 1e9
	if town.camps == null:
		return best
	var ring := float(town.camps.ring())
	for cell in town.camps.land_cells(c.center):
		if not _free_ground(cell, solid, grid) or taken.has(cell):
			continue
		var d: float = Vector2(cell).distance_to(Vector2(want))
		if d < best_d and Vector2(cell).distance_to(Vector2(c.center)) <= ring + 0.5:
			best_d = d
			best = cell
	return best


# --- Live state (buildings hide torches; a won camp's braziers go out) ----------

func _refresh_active() -> void:
	if town == null or town.model == null:
		return
	var list: Array = []
	var sig := ""
	for e in torches:
		if town.model.building_at(e.tile) != GridModel.NO_BUILDING:
			continue   # a building was placed over it: the torch goes
		list.append(e)
		sig += "t%d,%d," % [e.tile.x, e.tile.y]
	for b in camp_braziers:
		var c: Dictionary = town.camps.get_camp(str(b.camp)) if town.camps != null else {}
		if c.is_empty() or bool(c.get("won", false)) or bool(c.get("lost", false)):
			continue
		list.append(b)
		sig += "b%d,%d," % [b.tile.x, b.tile.y]
	if sig != _active_sig:
		_active_sig = sig
		active = list
		_redraw()


func _redraw() -> void:
	if view_node != null:
		view_node.queue_redraw()


# --- Per frame -------------------------------------------------------------------

func tick(delta: float) -> void:
	if not enabled:
		return
	sync()
	var live := true
	if main != null and main.get("view") != null and not main.view.animate:
		live = false
	if live:
		_t += delta
	if layer != null:
		var at_dungeon := false
		var dg = main.get("dungeons") if main != null else null
		if dg != null and str(dg.viewing) != "":
			at_dungeon = true
		_at_dungeon = at_dungeon
		layer.visible = not at_dungeon
	_refresh_active()
	_crackle(delta)
	if Look.motion():
		_redraw()   # frames, embers, smoke and haze move every frame


func _view_rect() -> Rect2:
	if main != null and main.get("camera") != null:
		var cam = main.camera
		return Rect2(Vector2(cam.cam), cam.visible_world())
	return Rect2(0, 0, 256, 256)


## The flame frame of active entry `i` at time `t` (0 under Reduce motion).
func frame_at(i: int, t: float) -> int:
	if not Look.motion() or frames <= 1 or i < 0 or i >= active.size():
		return 0
	var sd := absi(int(active[i].get("seed", 0)))
	return posmod(int(floor(t * frame_fps)) + sd, frames)


## The torches and braziers that draw a flame inside `view`.
func flames_in_view(view: Rect2) -> int:
	var n := 0
	for e in active:
		var rect := Rect2(Vector2(e.tile) * TILE + Vector2(0, -4), Vector2(CELL_W, CELL_H))
		if view.intersects(rect):
			n += 1
	return n


static func _rnd01(n: int) -> float:
	return float(absi(hash(n)) % 1000) / 1000.0


## The rising embers now: [{pos: Vector2, col: Color}], capped, [] under Reduce
## motion or with no fire.
func embers_now(view: Rect2, t: float) -> Array:
	var out: Array = []
	if not enabled or not Look.motion():
		return out
	var cap := int(cfg.get("ember_cap", 64))
	var per := maxi(int(cfg.get("embers_per_torch", 3)), 0)
	var life := maxf(float(cfg.get("ember_life", 1.3)), 0.1)
	var rise := float(cfg.get("ember_rise", 12.0))
	var reach := view.grow(8.0)
	for e in active:
		var anchor: Vector2 = e.pos
		if not reach.has_point(anchor):
			continue
		var sd := absi(int(e.get("seed", 0)))
		for k in per:
			var ph := fposmod(t / life + _rnd01(sd + k * 131), 1.0)
			var xo: int = [-1, 0, 1, 0][(sd + k) % 4]
			var pos := Vector2(roundf(anchor.x + float(xo)), roundf(anchor.y - 5.0 - ph * rise))
			var ci := clampi(int(ph * 4.0), 0, 3)
			out.append({"pos": pos, "col": _emb_cols[ci]})
			if out.size() >= cap:
				return out
	return out


## The thin smoke wisps now: [{pos: Vector2, col: Color}], [] under Reduce motion.
func smoke_now(view: Rect2, t: float) -> Array:
	var out: Array = []
	if not enabled or not Look.motion():
		return out
	var stages := maxi(int(cfg.get("smoke_stages", 3)), 0)
	var life := maxf(float(cfg.get("smoke_life", 2.8)), 0.1)
	var rise := float(cfg.get("smoke_rise", 12.0))
	var alpha := float(cfg.get("smoke_alpha", 0.55))
	var reach := view.grow(16.0)
	for e in active:
		var anchor: Vector2 = e.pos
		if not reach.has_point(anchor):
			continue
		var sd := absi(int(e.get("seed", 0)))
		for s in stages:
			var ph := fposmod(t / life + _rnd01(sd * 7 + s * 37) + float(s) / float(maxi(stages, 1)), 1.0)
			var drift := roundf(sin(ph * 3.0 + float(sd % 7)) * 2.0 * ph)
			# D5: the wind leans the wisp downwind as it rises (position only).
			var lean := WeatherFxScript.wind_lean_px(ph)
			var pos := Vector2(roundf(anchor.x + drift) + roundf(lean), roundf(anchor.y - 8.0 - ph * rise))
			var col := _col_smoke
			col.a = clampf(alpha * (1.0 - ph), 0.0, 1.0)
			out.append({"pos": pos, "col": col})
	return out


## The heat haze close up (P6): warm 1 px rows above the flame of the torches
## near the view centre, shifting one whole pixel: [{pos, col}], [] under
## Reduce motion.
func haze_now(view: Rect2, t: float) -> Array:
	var out: Array = []
	if not enabled or not Look.motion():
		return out
	var radius := float(cfg.get("haze_radius_px", 44.0))
	var rows := maxi(int(cfg.get("haze_rows", 3)), 0)
	var speed := float(cfg.get("haze_speed", 4.5))
	var alpha := float(cfg.get("haze_alpha", 0.35))
	var centre := view.get_center()
	for e in active:
		var anchor: Vector2 = e.pos
		if anchor.distance_to(centre) > radius:
			continue
		var sd := absi(int(e.get("seed", 0)))
		var shift := clampi(roundi(sin(t * speed + float(sd % 10)) * 1.5), -1, 1)
		for r in rows:
			var pos := Vector2(anchor.x + float(shift), anchor.y - 9.0 - float(r) * 3.0)
			var col := _col_haze
			col.a = alpha * (1.0 - float(r) / float(rows + 1))
			out.append({"pos": pos, "col": col})
	return out


## Fire light points for B-lights' lights.gd: [{pos, seed, kind}] where kind
## is "torch" or "brazier" (data day_night.json "torch" / "brazier" rows).
func light_points(_view := Rect2()) -> Array:
	var out: Array = []
	for e in active:
		out.append({"pos": e.pos, "seed": int(e.get("seed", 0)),
			"kind": "brazier" if str(e.kind) == "brazier" else "torch"})
	return out


# --- Crackle: a quiet crackle near the camera at night only ----------------------

func _rect_dist(r: Rect2, p: Vector2) -> float:
	var dx := maxf(r.position.x - p.x, p.x - r.end.x)
	var dy := maxf(r.position.y - p.y, p.y - r.end.y)
	return Vector2(maxf(dx, 0.0), maxf(dy, 0.0)).length()


func _crackle(delta: float) -> void:
	if main == null or main.get("sfx") == null or _at_dungeon:
		return
	_crackle_t -= delta
	if _crackle_t > 0.0:
		return
	_crackle_t = 0.25
	var dn = main.get("day_night")
	if dn == null or not bool(dn.get("enabled")):
		return   # no day and night look: never night
	var glow := float(dn.values_at(dn.time).get("glow", 0.0))
	if glow < float(cfg.get("crackle_glow", 0.7)):
		return
	var view := _view_rect()
	var reach := float(cfg.get("crackle_near_px", 64.0))
	var best := Vector2.INF
	var best_d := 1e9
	var c := view.get_center()
	for e in active:
		var p: Vector2 = e.pos
		if _rect_dist(view, p) > reach:
			continue
		var d := p.distance_to(c)
		if d < best_d:
			best_d = d
			best = p
	if best == Vector2.INF:
		return
	if main.sfx.play("crackle", best):
		_crackle_t = _rng.randf_range(float(cfg.get("crackle_min", 2.5)), float(cfg.get("crackle_max", 5.5)))


# --- Drawing (one CanvasItem, one atlas texture) --------------------------------

func draw_view(ci: CanvasItem) -> void:
	drawn_frames = 0
	drawn_embers = 0
	drawn_smoke = 0
	drawn_haze = 0
	if not enabled or atlas == null:
		return
	var view := _view_rect()
	var grow := view.grow(32.0)
	var t := _t
	var smoke: Array = smoke_now(view, t)
	var embers: Array = embers_now(view, t)
	var haze: Array = haze_now(view, t)
	for p in smoke:
		var col: Color = p.col
		if grow.has_point(p.pos):
			ci.draw_texture_rect_region(atlas, Rect2((p.pos as Vector2).round(), Vector2(1, 1)), px_region, col)
			drawn_smoke += 1
	for i in active.size():
		var e: Dictionary = active[i]
		var rect := Rect2(Vector2(e.tile) * TILE + Vector2(0, -4), Vector2(CELL_W, CELL_H))
		if not grow.intersects(rect):
			continue
		var regs: Array = brazier_frames if str(e.kind) == "brazier" else torch_frames
		var fr := frame_at(i, t)
		if fr < 0 or fr >= regs.size():
			fr = 0
		ci.draw_texture_rect_region(atlas, rect, regs[fr])
		drawn_frames += 1
	for p in embers:
		if grow.has_point(p.pos):
			ci.draw_texture_rect_region(atlas, Rect2((p.pos as Vector2).round(), Vector2(1, 1)), px_region, p.col)
			drawn_embers += 1
	for p in haze:
		if grow.has_point(p.pos):
			ci.draw_texture_rect_region(atlas, Rect2((p.pos as Vector2).round(), Vector2(1, 1)), px_region, p.col)
			drawn_haze += 1
