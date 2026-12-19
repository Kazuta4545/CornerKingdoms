extends Node2D
## Dusk C-life (K19 + the passover's step 15): the town's small living details.
## Looks only: no rule, timer, income or save number reads anything here, and
## `collect_state()` is unchanged.
##
## Part 1 (K19):
##   hand torches  at night (fades in over dusk, out over dawn) every walking
##                 villager and carrier carries a 2-3 frame code-drawn flame
##                 (ember ramp) at the hand; a cheap additive glow comes from
##                 lights.gd's atlas (and at Lights = Full the 2 nearest the
##                 camera centre may become real PointLight2D lights inside
##                 B-lights' pool; Simple/Off never). Off with Lights = Off or
##                 Effects off. Idle villagers indoors carry none.
##   the smoker    1 in 20 villagers (absi(hash(hash(villager id))) % 20 == 0:
##                 see is_smoker(); no save field) has a 1 px ember at the mouth that brightens every
##                 few seconds and a thin 2 px puff that rises and fades.
##                 Reduce motion stops the puffs (the ember stays).
## Part 2 (step 15, W1/W3/W9/moths):
##   crows         a loose line of 3-5 small birds crosses the view every
##                 25-45 s by day (never at night, in rain, storm or snow).
##   pond life     every few seconds one water tile shows a ripple ring or a
##                 dark fish back arcing over the surface (never on ice).
##   falling leaves each grown tree in view drops a 2 x 2 leaf every 8-20 s,
##                 swaying and flipping (snowflakes on tundra trees).
##   moths         pale 1-2 px moths flit around torches and fires at night.
##
## On / off: the `forced` switch every new system gets (-1 = the real game,
## 0 = off, 1 = on; every -s suite sees it off unless it sets forced = 1).
## Look.effects off: nothing is drawn. Reduce motion: no crows, leaves, puffs,
## fish or fluttering (ripples, embers and a still frame stay).
##
## Drawn from ONE world node (`_draw`, layer 0: smoker, crows, pond, leaves)
## and ONE overlay node on day_night's overlay layer above the screen pass
## (torch flames and moths, in true Dusk palette colours).

const DATA_PATH := "res://data/life.json"
const BIOMES_PATH := "res://data/biomes.json"
const TILE := 16
const OVERLAY_LAYER := 1
## Dusk C-weather-fx: the smoker's puff lean downwind while the weather wind blows.
const WeatherFxScript := preload("res://scripts/weather_fx.gd")

## Dusk palette colours used here (assets/palette/corner_kingdoms.gpl).
const COL := {
	"outline": "1a1420", "grey1": "4b4e54", "grey2": "67696d", "grey3": "959596",
	"white": "dedcd6", "ember1": "954200", "ember2": "c66c00", "ember3": "e49e2d",
	"ember4": "f0d592", "blue1": "394e6a", "blue2": "758c9f", "fog1": "adb6bb",
	"fog2": "d3d8dc", "ash2": "9d9484", "ash3": "c9c0ab", "green3": "476a4e",
	"green4": "658763", "brown4": "938d69", "forest2": "295634",
}

## -1 = automatic (real game only, see on()), 0 = off, 1 = on.
static var forced := -1


static func on() -> bool:
	if forced >= 0:
		return forced == 1
	var loop := Engine.get_main_loop()
	return loop == null or loop.get_script() == null


## The numbers in data/life.json ({} when unreadable).
static func load_cfg() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	return d if d is Dictionary else {}


static func col_of(name: String) -> Color:
	return Color(str(COL.get(name, "dedcd6")))


## K19: 1 in 20 villagers smokes. The same id always gives the same answer;
## nothing is saved. (hash() of the id mixed once first: hash(id) over small
## consecutive ints is biased mod 20, the mixed hash lands at 49-51 per 1000.)
static func is_smoker(id: int) -> bool:
	return absi(hash(hash(id))) % 20 == 0


## The stable id of walking villager `w`: its route (home, work) and variant
## (the same villager keeps its id across a re-plan, walkers.gd keeps it).
static func walker_id(w: Dictionary) -> int:
	return hash(Vector2i(int(w.get("home", 0)) * 31 + int(w.get("variant", 0)), int(w.get("work", 0)) * 17 + 5))


## The stable id of carrier `c` (its producer building).
static func carrier_id(c: Dictionary) -> int:
	return hash("carrier:%d" % int(c.get("src", 0)))


## The 5 x 5 desktop cursor arrow in palette colours (outline, white): U4.
static func cursor_texture() -> Texture2D:
	var rows := [
		"o....",
		"oo...",
		"owo..",
		"owwo.",
		"owwwo",
		"owo..",
		"o.wo.",
	]
	var img := Image.create(5, 7, false, Image.FORMAT_RGBA8)
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var ch := row[x]
			if ch == "o":
				img.set_pixel(x, y, col_of("outline"))
			elif ch == "w":
				img.set_pixel(x, y, col_of("white"))
	return ImageTexture.create_from_image(img)


## Torch flame frames: [dx, dy, palette name] from the hand, 3 frames of sway.
const FLAME := [
	[[0, 0, "ember2"], [0, -1, "ember3"], [0, -2, "ember4"], [-1, -1, "ember1"], [1, 0, "ember1"]],
	[[0, 0, "ember2"], [0, -1, "ember3"], [-1, -2, "ember4"], [1, -1, "ember1"], [0, -2, "ember2"]],
	[[0, 0, "ember2"], [0, -1, "ember3"], [1, -2, "ember4"], [-1, -1, "ember1"], [0, -2, "ember2"]],
]


## The overlay CanvasItem on day_night's overlay layer: flame pixels and moths
## drawn in true palette colours over the screen pass.
class Overlay extends Node2D:
	var lf: Node

	func _draw() -> void:
		if lf != null:
			lf.draw_overlay(self)


var main: Node
var cfg: Dictionary = {}
var enabled := false
var time := 0.0
var overlay: Node2D = null
var _water: Array[Vector2i] = []
var _ice_map := false
var _ice_biome := ""
var _leaf_trees: Array = []
var _leaf_view := Rect2()
var _leaf_count := -1
var _leaf_look := -1
var _crow_events: Array = []
var _crow_map := ""


func setup(p_main: Node) -> void:
	main = p_main
	name = "LifeFx"
	cfg = load_cfg()
	enabled = on()
	z_index = 3
	if not enabled:
		return
	_read_biomes()
	if main.get("model") != null:
		_scan_water()
		main.model.terrain_changed.connect(_on_terrain_changed)
		main.model.terrain_changed_many.connect(_on_terrain_changed_many)
		main.model.bounds_changed.connect(_on_bounds_changed)
	var dn = main.get("day_night")
	if dn != null and dn.get("overlay_layer") != null and dn.overlay_layer != null:
		overlay = Overlay.new()
		overlay.name = "LifeOverlay"
		overlay.lf = self
		dn.overlay_layer.add_child(overlay)
		if dn.get("overlay") != null:
			dn.overlay_layer.move_child(overlay, dn.overlay.get_index())


func _read_biomes() -> void:
	_ice_map = false
	_ice_biome = ""
	var md = main.get("map_data") if main != null else null
	var biome := str(md.get("biome", "meadow")) if md is Dictionary else "meadow"
	var d = JSON.parse_string(FileAccess.get_file_as_string(BIOMES_PATH))
	if d is Dictionary:
		var b: Dictionary = d.get("biomes", {}).get(biome, {})
		if str(b.get("liquid", "")) == "Ice":
			_ice_map = true
			_ice_biome = biome


func is_ice_map() -> bool:
	return _ice_map


func pond_allowed() -> bool:
	return enabled and not _ice_map and Look.effects


func _scan_water() -> void:
	_water.clear()
	if main == null or main.get("model") == null:
		return
	var b: Rect2i = main.model.bounds
	for y in range(b.position.y, b.end.y):
		for x in range(b.position.x, b.end.x):
			var c := Vector2i(x, y)
			if main.model.terrain_at(c) == "water":
				_water.append(c)


func _on_terrain_changed(c: Vector2i) -> void:
	var wet: bool = main.model.terrain_at(c) == "water"
	if wet and not _water.has(c):
		_water.append(c)
	elif not wet:
		_water.erase(c)


func _on_terrain_changed_many(cells: Array) -> void:
	for c in cells:
		_on_terrain_changed(c)


func _on_bounds_changed(_old: Rect2i, _new: Rect2i) -> void:
	_scan_water()


func set_time(t: float) -> void:
	time = t
	queue_redraw()
	if overlay != null:
		overlay.queue_redraw()


func _process(delta: float) -> void:
	if not enabled:
		return
	if main != null and main.get("view") != null and not main.view.animate:
		return
	time += delta
	queue_redraw()
	if overlay != null:
		overlay.queue_redraw()


## The world pixels the camera shows now.
func view_rect() -> Rect2:
	var cam = main.get("camera") if main != null else null
	if cam == null:
		return Rect2(0, 0, 256, 256)
	return Rect2(Vector2(cam.cam), cam.visible_world())


## The day/night glow (0 by day .. 1 at night); 0 while day and night is off.
func night_glow() -> float:
	if main == null:
		return 0.0
	var dn = main.get("day_night")
	if dn == null or not bool(dn.get("enabled")) or not dn.has_method("values_at"):
		return 0.0
	var v: Dictionary = dn.values_at(dn.time)
	return clampf(float(v.get("glow", 0.0)), 0.0, 1.0)


## K19: how strongly the hand torches show now: 0 by day, the phase glow at
## dusk/dawn (faded in / out) and 1 at night. Off with Lights = Off, Effects
## off or the Lights master switch off.
func torch_k() -> float:
	if not enabled or not Look.effects or not Look.lights:
		return 0.0
	if Look.lights_now == "off":
		return 0.0
	return night_glow()


## Every walking villager and carrier carries a torch: its hand and mouth
## positions in world pixels, whole pixels, plus its stable id.
func torch_holders() -> Array:
	var out: Array = []
	if not enabled or main == null:
		return out
	var tc: Dictionary = cfg.get("torch", {})
	var hand: Array = tc.get("hand", [3, -4])
	var mouth: Array = tc.get("mouth", [2, -5])
	var ho := Vector2(float(hand[0]), float(hand[1]))
	var mo := Vector2(float(mouth[0]), float(mouth[1]))
	var view = main.get("view")
	if view == null:
		return out
	var walkers = view.get("walkers")
	if walkers != null:
		for w in walkers.walkers:
			if not walkers.is_outside(w):
				continue   # waiting at the door / indoors: no torch
			var p: Vector2 = (Vector2(w.pos) + Vector2(0, 0)).round()
			var id := walker_id(w)
			out.append({"pos": p + ho, "head": p + mo, "id": id, "seed": id, "kind": "walker"})
	var carriers = view.get("carriers")
	if carriers != null:
		for c in carriers.carriers:
			if not carriers.is_outside(c):
				continue
			var p: Vector2 = Vector2(c.pos).round()
			var id := carrier_id(c)
			out.append({"pos": p + ho, "head": p + mo, "id": id, "seed": id, "kind": "carrier"})
	return out


## The torches drawn right now ([] when they are off: day, Lights = Off ...).
func torch_now() -> Array:
	var k := torch_k()
	if k <= 0.0:
		return []
	var out: Array = []
	for t in torch_holders():
		t["k"] = k
		out.append(t)
	return out


## K19: the up-to-`cap` torch holders nearest `centre` that may become real
## PointLight2D lights (lights.gd asks this at Lights = Full only).
func torch_lights(centre: Vector2, cap: int) -> Array:
	if torch_k() <= 0.0 or cap <= 0:
		return []
	var tc: Dictionary = cfg.get("torch", {})
	var r := int(tc.get("radius", 9))
	var all: Array = torch_holders()
	all.sort_custom(func(a, b):
		var da: float = (a.pos as Vector2).distance_squared_to(centre)
		var db: float = (b.pos as Vector2).distance_squared_to(centre)
		if da == db:
			return int(a.id) < int(b.id)
		return da < db)
	var out: Array = []
	for t in all.slice(0, mini(cap, all.size())):
		out.append({"pos": t.pos, "seed": int(t.seed), "r": r, "id": int(t.id)})
	return out


## The smokers drawn now: [{pos: mouth, id, ember: alpha 0..1, puff_at, puff_f}].
## Walking villagers (and standing-at-the-door ones when motion is on) and
## walking carriers. Day and night.
func smokers_now() -> Array:
	var out: Array = []
	if not enabled or not Look.effects or main == null:
		return out
	var sc: Dictionary = cfg.get("smoker", {})
	var period := maxf(float(sc.get("ember_period_s", 3.0)), 0.5)
	var bright_s := float(sc.get("ember_bright_s", 0.65))
	var dim := float(sc.get("ember_dim", 0.35))
	var puff_life := maxf(float(sc.get("puff_life_s", 1.1)), 0.2)
	var rise := float(sc.get("puff_rise_px", 7))
	var live := Look.motion()
	var view = main.get("view")
	if view == null:
		return out
	var tc: Dictionary = cfg.get("torch", {})
	var mouth: Array = tc.get("mouth", [2, -5])
	var mo := Vector2(float(mouth[0]), float(mouth[1]))
	var walkers = view.get("walkers")
	if walkers != null:
		for w in walkers.walkers:
			var standing: bool = not walkers.is_outside(w)
			if standing and not live:
				continue   # inside and not drawn
			var id := walker_id(w)
			if not is_smoker(id):
				continue
			out.append(_smoker_of(Vector2(w.pos).round() + mo, id, period, bright_s, dim, puff_life, rise, live))
	var carriers = view.get("carriers")
	if carriers != null:
		for c in carriers.carriers:
			if not carriers.is_outside(c):
				continue
			var id := carrier_id(c)
			if not is_smoker(id):
				continue
			out.append(_smoker_of(Vector2(c.pos).round() + mo, id, period, bright_s, dim, puff_life, rise, live))
	return out


func _smoker_of(mouth: Vector2, id: int, period: float, bright_s: float, dim: float,
		puff_life: float, rise: float, live: bool) -> Dictionary:
	var phase := float(absi(hash(id + 977)) % 1000) / 1000.0
	var age := fposmod(time + phase * period, period)
	var ember := 1.0 if age < bright_s else dim
	var puff_at := Vector2.ZERO
	var puff_f := -1.0
	if live and age < puff_life:
		puff_f = age / puff_life
		# D5: the wind leans the puff downwind as it rises (position only).
		var lean := WeatherFxScript.wind_lean_px(puff_f)
		puff_at = mouth + Vector2(roundf(sin(puff_f * 4.0) * 1.0) + roundf(lean), -roundf(2.0 + puff_f * rise))
	return {"pos": mouth, "id": id, "ember": ember, "puff_at": puff_at, "puff_f": puff_f}


# --- W1 crows ---------------------------------------------------------------------

func _map_id() -> String:
	var md = main.get("map_data") if main != null else null
	return str(md.get("id", "map")) if md is Dictionary else "map"


## The crow spells planned so far: [{start, end, dir, lane, n}], a pure
## function of the map id and spell index (never saved).
func _crow_schedule(until: float) -> Array:
	var mid := _map_id()
	if mid != _crow_map:
		_crow_map = mid
		_crow_events.clear()
	var cc: Dictionary = cfg.get("crows", {})
	var gap: Array = cc.get("every_s", [25, 45])
	var flock: Array = cc.get("flock", [3, 5])
	var lane: Array = cc.get("lane", [0.16, 0.5])
	var span := float(cc.get("span_s", 7.0))
	var at := 0.0
	while true:
		var k := _crow_events.size()
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%s:crows:%d" % [mid, k])
		var g := float(rng.randi_range(int(gap[0]), maxi(int(gap[1]), int(gap[0]))))
		var start := at + g
		if start > until + span:
			break
		var dir := 1 if rng.randi_range(0, 1) == 0 else -1
		var fl := rng.randi_range(int(flock[0]), maxi(int(flock[1]), int(flock[0])))
		var ln := float(rng.randi_range(int(float(lane[0]) * 100.0), maxi(int(float(lane[1]) * 100.0), int(float(lane[0]) * 100.0)))) / 100.0
		_crow_events.append({"start": start, "end": start + span, "dir": dir, "lane": ln, "n": fl})
		at = start
	return _crow_events


## W1: the crows crossing the view now: [{at: Vector2, wing: 0/1, dir}], [] by
## night, in rain / storm / snow, with Effects off or with Reduce motion.
func crows_now() -> Array:
	var out: Array = []
	if not enabled or not Look.effects or not Look.motion():
		return out
	if night_glow() > 0.08:
		return out
	var wk := Weather.kind()
	if wk == "rain" or wk == "storm" or wk == "snow":
		return out
	var events := _crow_schedule(time)
	var view := view_rect()
	var step_px := int((cfg.get("crows", {}) as Dictionary).get("step_px", 5))
	for e in events:
		if time < float(e.start) or time > float(e.end):
			continue
		var f: float = (time - float(e.start)) / maxf(float(e.end) - float(e.start), 0.01)
		var dir: int = int(e.dir)
		var span_x: float = view.size.x + 24.0
		var x: float = view.position.x - 12.0 + f * span_x
		if dir < 0:
			x = view.end.x + 12.0 - f * span_x
		var y: float = view.position.y + view.size.y * float(e.lane)
		for i in int(e.n):
			var bx: float = x - float(dir) * float(i * step_px)
			var by: float = y + float(i) * 2.0 + roundf(sin(time * 7.0 + float(i) * 1.3))
			var wing := 0 if not Look.motion() else int(floor(time * 8.0 + float(i))) % 2
			out.append({"at": Vector2(roundf(bx), roundf(by)), "wing": wing, "dir": dir})
	return out


# --- W3 pond life -------------------------------------------------------------------

## W3: the one pond event playing now: [{at, kind, f}], [] when none is due
## (or on an ice map, with Effects off). One water tile by a time hash.
func pond_now() -> Array:
	var out: Array = []
	if not pond_allowed():
		return out
	var pc: Dictionary = cfg.get("pond", {})
	var every := maxf(float(pc.get("every_s", 3.2)), 0.5)
	var life := clampf(float(pc.get("life_s", 0.9)), 0.05, every)
	var slot := floori(time / every)
	var age: float = time - float(slot) * every
	if age < 0.0 or age >= life:
		return out
	var vis: Array = []
	var view := view_rect()
	for c in _water:
		if view.has_point(Vector2(c * TILE) + Vector2(TILE / 2.0, TILE / 2.0)):
			vis.append(c)
	if vis.is_empty():
		return out
	var h := absi(hash(slot * 7919 + 17))
	var tile: Vector2i = vis[h % vis.size()]
	var kind := "ripple"
	if Look.motion() and (h / 7) % 3 != 0:
		kind = "fish"
	var at := Vector2(tile * TILE) + Vector2(TILE / 2.0, TILE / 2.0) + Vector2(float((h / 11) % 5) - 2.0, float((h / 23) % 5) - 2.0)
	out.append({"at": at.round(), "tile": tile, "kind": kind, "f": age / life})
	return out


# --- W9 falling leaves ----------------------------------------------------------------

## W9: the leaves falling now: [{at, frame, col, snow}], at most `cap` (6).
func leaves_now() -> Array:
	var out: Array = []
	if not enabled or not Look.effects or not Look.motion():
		return out
	var lc: Dictionary = cfg.get("leaves", {})
	var cap := int(lc.get("cap", 6))
	var fall_s := maxf(float(lc.get("fall_s", 2.2)), 0.2)
	var fall_px := float(lc.get("fall_px", 13))
	var span: Array = lc.get("every_s", [8, 20])
	var lo := int(span[0])
	var hi := maxi(int(span[1]), lo)
	var trees = _trees_in_view()
	if trees.is_empty():
		return out
	var cols: Dictionary = lc.get("colours", {})
	var md = main.get("map_data") if main != null else null
	var biome := str(md.get("biome", "meadow")) if md is Dictionary else "meadow"
	var snowy := _ice_map
	var col: Color = col_of(str(cols.get(biome, cols.get("default", "green4"))))
	if snowy:
		col = col_of(str(lc.get("snow", "fog2")))
	for t in trees:
		var cell: Vector2i = t.tile
		var h := absi(hash(cell.x * 31 + cell.y * 17 + 7))
		var period := float(lo + h % maxi(1, hi - lo + 1))
		var phase := float((h / 7) % 1000) / 1000.0 * period
		var age := fposmod(time + phase, period)
		if age >= fall_s:
			continue
		var f := age / fall_s
		var sway := roundf(sin(age * 4.5 + float(h % 17)) * 1.5)
		var at := Vector2(float(cell.x * TILE) + 8.0 + sway, float(cell.y * TILE) + 2.0 + roundf(f * fall_px))
		out.append({"at": at, "frame": int(age * 5.0) % 2, "col": col, "snow": snowy})
		if out.size() >= cap:
			break
	return out


func _trees_in_view() -> Array:
	var town = main.get("town") if main != null else null
	var trees = town.get("trees") if town != null else null
	if trees == null or not ("trees" in trees):
		return []
	var view := view_rect()
	var rev: int = Look.revision
	var count: int = trees.trees.size()
	if rev == _leaf_look and count == _leaf_count \
			and absf(view.position.x - _leaf_view.position.x) <= 8.0 \
			and absf(view.position.y - _leaf_view.position.y) <= 8.0 and view.size == _leaf_view.size:
		return _leaf_trees
	_leaf_look = rev
	_leaf_count = count
	_leaf_view = view
	_leaf_trees = []
	var reach := view.grow(8.0)
	for t in trees.trees:
		if str(t.get("state", "")) != "grown":
			continue
		if reach.has_point(Vector2(t.tile * TILE) + Vector2(8, 8)):
			_leaf_trees.append(t)
	return _leaf_trees


# --- Moths near torches at night ---------------------------------------------------------

## Moths near torches and fires at night: [{at: Vector2, col: Color, phase}] (up
## to `cap` 12). Day, Effects off, Reduce motion? No: under Reduce motion they
## stay put (still drawn, not fluttering).
func moths_now() -> Array:
	var out: Array = []
	if not enabled or not Look.effects:
		return out
	if not Look.lights or Look.lights_now == "off":
		return out
	var mc: Dictionary = cfg.get("moths", {})
	if night_glow() < float(mc.get("night_glow", 0.5)):
		return out
	var view := view_rect().grow(16.0)
	var cap := int(mc.get("cap", 12))
	var per := int(mc.get("per_source", 2))
	var rspan: Array = mc.get("radius_px", [3, 5])
	var r0 := float(rspan[0])
	var r1 := float(rspan[1])
	var speed := float(mc.get("speed", 2.6))
	var cols: Array = mc.get("colours", ["fog2", "white", "ash3"])
	# Sources: the torch holders (when the torches show) and the fire lights.
	var sources: Array = []
	if torch_k() > 0.0:
		for t in torch_holders():
			if view.has_point(t.pos):
				sources.append({"pos": (t.pos as Vector2) + Vector2(0, -2), "seed": int(t.seed)})
	var dn = main.get("day_night") if main != null else null
	if dn != null and main.get("model") != null:
		var defs: Dictionary = dn.cfg.get("lights", {}) if dn.get("cfg") != null else {}
		var all: Dictionary = main.model.buildings_view()
		var tw := float(time) if Look.motion() else 0.0
		for id in all:
			var b: Dictionary = all[id]
			var def = defs.get(str(b.get("type", "")))
			if not (def is Dictionary) or not bool(def.get("fire", false)):
				continue
			var at := ((Vector2(b.origin) + Vector2(b.size) / 2.0) * TILE + Vector2(0, float(def.get("down", 0.0)))).round()
			if view.has_point(at):
				sources.append({"pos": at, "seed": hash(id)})
	for s in sources:
		for j in per:
			var h := absi(hash(int(s.seed) * 13 + j * 71 + 3))
			var phase := float(h % 628) / 100.0
			var r := r0 + float((h / 17) % maxi(1, int(r1 - r0) + 1))
			var ang := phase + (float(time) * speed if Look.motion() else 0.0) * (1.0 if j == 0 else -1.0)
			var at: Vector2 = (s.pos as Vector2) + Vector2(roundf(cos(ang) * r), roundf(sin(ang) * r * 0.6))
			out.append({"at": at, "col": col_of(str(cols[h % cols.size()])), "phase": phase})
			if out.size() >= cap:
				return out
	return out


# --- Drawing ----------------------------------------------------------------------------

func _draw() -> void:
	if not enabled or not Look.effects or main == null:
		return
	var view := view_rect().grow(8.0)
	_draw_smokers(view)
	_draw_crows(view)
	_draw_pond(view)
	_draw_leaves(view)


func _draw_smokers(view: Rect2) -> void:
	var sc: Dictionary = cfg.get("smoker", {})
	var cols: Array = sc.get("colours", ["grey2", "grey1"])
	for s in smokers_now():
		var pos: Vector2 = s.pos
		if view.has_point(pos):
			var e: float = float(s.ember)
			var ec: Color = col_of("ember4") if e >= 1.0 else col_of("ember2")
			draw_rect(Rect2(pos, Vector2.ONE), Color(ec.r, ec.g, ec.b, e))
		if float(s.puff_f) >= 0.0:
			var pf: float = float(s.puff_f)
			var at: Vector2 = s.puff_at
			if not view.has_point(at):
				continue
			var c: Color = col_of(str(cols[mini(int(pf * float(cols.size())), cols.size() - 1)]))
			var a: float = 0.75 * (1.0 - pf)
			draw_rect(Rect2(at, Vector2(2, 2)), Color(c.r, c.g, c.b, a))


func _draw_crows(view: Rect2) -> void:
	var cc: Dictionary = cfg.get("crows", {})
	var cols: Array = cc.get("colours", ["outline", "grey1", "grey2", "grey3"])
	var body: Color = col_of(str(cols[2]))
	var wing: Color = col_of(str(cols[1]))
	for cr in crows_now():
		if not view.has_point(cr.at):
			continue
		var at: Vector2 = cr.at
		draw_rect(Rect2(at + Vector2(0, 1), Vector2(3, 1)), body)
		if int(cr.wing) == 0:
			draw_rect(Rect2(at + Vector2(0, 0), Vector2(1, 1)), wing)
			draw_rect(Rect2(at + Vector2(2, 0), Vector2(1, 1)), wing)
		else:
			draw_rect(Rect2(at + Vector2(0, 2), Vector2(1, 1)), wing)
			draw_rect(Rect2(at + Vector2(2, 2), Vector2(1, 1)), wing)


func _draw_pond(view: Rect2) -> void:
	var pc: Dictionary = cfg.get("pond", {})
	var cols: Array = pc.get("colours", ["blue1", "blue2", "white", "grey1"])
	var c_blue2: Color = col_of(str(cols[1]))
	var c_white: Color = col_of(str(cols[2]))
	var c_dark: Color = col_of(str(cols[3]))
	for ev in pond_now():
		var at: Vector2 = ev.at
		var f: float = float(ev.f)
		if not view.has_point(at):
			continue
		if str(ev.kind) == "ripple":
			var r := roundf(1.5 + f * 4.5)
			var a: float = 1.0 - 0.7 * f
			var c := Color(c_blue2.r, c_blue2.g, c_blue2.b, a)
			draw_rect(Rect2(at + Vector2(-r, -r), Vector2(1, 1)), c)
			draw_rect(Rect2(at + Vector2(r, -r), Vector2(1, 1)), c)
			draw_rect(Rect2(at + Vector2(-r, r), Vector2(1, 1)), c)
			draw_rect(Rect2(at + Vector2(r, r), Vector2(1, 1)), c)
			draw_rect(Rect2(at + Vector2(-r, 0), Vector2(1, 1)), Color(c_white.r, c_white.g, c_white.b, a * 0.8))
			draw_rect(Rect2(at + Vector2(r, 0), Vector2(1, 1)), Color(c_white.r, c_white.g, c_white.b, a * 0.8))
		else:
			# A dark fish back arcing over the surface, with a splash at both ends.
			var x := at.x + roundf((f - 0.5) * 10.0)
			var y := at.y - roundf(sin(f * PI) * 5.0)
			draw_rect(Rect2(Vector2(x, y), Vector2(2, 1)), c_dark)
			if f < 0.25 or f > 0.75:
				draw_rect(Rect2(at + Vector2(roundf((f - 0.5) * 6.0), 1), Vector2(1, 1)), c_white)


func _draw_leaves(view: Rect2) -> void:
	for lf in leaves_now():
		var at: Vector2 = lf.at
		if not view.has_point(at):
			continue
		var c: Color = lf.col
		if int(lf.frame) == 0:
			draw_rect(Rect2(at, Vector2(2, 2)), c)
		else:
			# Flipping: the top half is cut.
			draw_rect(Rect2(at + Vector2(0, 1), Vector2(2, 1)), c)


## The overlay layer's drawing (flame pixels and moths, true palette colours).
func draw_overlay(ci: CanvasItem) -> void:
	if not enabled or not Look.effects:
		return
	var view := view_rect().grow(8.0)
	var k := torch_k()
	if k > 0.0:
		var tc: Dictionary = cfg.get("torch", {})
		var frames := maxi(int(tc.get("frames", FLAME.size())), 1)
		var frame_s := maxf(float(tc.get("frame_s", 0.12)), 0.02)
		var fi := 0 if not Look.motion() else int(floor(time / frame_s)) % frames
		var shape: Array = FLAME[mini(fi, FLAME.size() - 1)]
		for t in torch_now():
			var at: Vector2 = t.pos
			if not view.has_point(at):
				continue
			for px in shape:
				var c: Color = col_of(str(px[2]))
				ci.draw_rect(Rect2(at + Vector2(int(px[0]), int(px[1])), Vector2.ONE),
					Color(c.r, c.g, c.b, k))
	for m in moths_now():
		var at: Vector2 = m.at
		if not view.has_point(at):
			continue
		var c: Color = m.col
		ci.draw_rect(Rect2(at, Vector2.ONE), c)
		if int(m.phase) % 2 == 0:
			ci.draw_rect(Rect2(at + Vector2(1, 0), Vector2.ONE), Color(c.r, c.g, c.b, 0.7))
