extends Node2D
## Dusk B-lights (K15): the night's light sources. Two ways to draw them:
##
## 1. The cheap 2D glow (Stage L of the polish pass, unchanged for the Off
##    Lights level): this node, on day_night's overlay layer (2, follows the
##    camera) under the lit windows, ADDS a warm round glow on top: Keep and
##    camp fires, torches at gates, watchtowers, the Barracks, the Archery
##    Range and the Wolf Den, window light at Houses and the Manor, and the
##    lava pools of a volcanic map's water tiles at night (by the map's biome,
##    capped, through the same atlas). ONE CanvasItem, every glow a region of
##    ONE small atlas made here at start (a stepped disc per radius in the
##    data), so Godot batches them into a draw call or two. Only buildings near
##    the camera glow. The layer's strength is its modulate (day_night's
##    "glow" value: 0 by day, full at night), so fading needs no redraw; it
##    redraws at the flicker's pace (data "flicker_hz", game time: it stops
##    while paused) or when the camera moves on. Fires step through the
##    "flicker" levels; Reduce motion (Look) holds them at 1.
##
## 2. What the level is: Off = only the glows (today's pools, the shader's and
##    the glows'). Full (server: 16) and Simple (6) = the nearest sources to
##    the camera centre become REAL PointLight2D lights (scripts/
##    night_lights.gd); the rest stay glow sprites. Windows are glow only
##    (real_ok false). The wolf's forms (wolf.gd) add a source of their own at
##    the wolf: ice glow for the Frost Warden, curse glow for the Night Pelt
##    (data day_night.json "lights_pass": colors by Dusk palette name,
##    wolf_radius). Any future light-giving kind (a forge, a brazier, a torch
##    map object) is a row in data/day_night.json "lights" with
##    {"radius", "down", "fire", "kind"}.
##
## Which building types glow, how far, and whether they are fires is
## data/day_night.json "lights" (the same entries as the pools); a neutral
## camp's fire is "camp_fire"; the colour, strength and flicker are "glow".
##
## Settings > Graphics > Lights off (Look.lights) hides it. Fire flicker stops
## under Reduce motion.

const TILE := 16
const LifeFxScript := preload("res://scripts/life_fx.gd")
## Alpha of the disc's rings, centre outwards (a stepped, pixel-art glow).
const RINGS := [[0.30, 1.0], [0.55, 0.62], [0.80, 0.34], [1.0, 0.14]]
## The camera may move this far (world px) before the glows are gathered again;
## the gather looks this much past the view, so nothing pops in at the edge.
const MARGIN := 48.0

var day_night: Node
var atlas: ImageTexture
var regions := {}             ## radius (int) -> Rect2 in the atlas
## [{pos: Vector2 (world px, centre), r: int, fire: bool, k: float, seed: int,
##   kind: String, light_color: Color, glow_color: Color or null, real_ok: bool,
##   real: bool, shadow: bool}] being drawn
var sources: Array = []
var color := DuskColours.EMBER3   # fire glow (Dusk ember3)
var alpha := 0.34
var flicker: Array = [1.0]
var flicker_hz := 7.0
var _tick := -1
var _view := Rect2()
var _count := -1             ## the model's buildings_revision last gathered
var _look_rev := -1
## The volcanic map's lava pools (Jamie, 2026-12-14): warm pools on the lava
## (water) tiles on screen, drawn through the same atlas, capped. Data
## day_night.json "lava_pool": {biome, radius, max, alpha, color}.
var lava_r := 0
var lava_max := 0
var lava_alpha := 0.5
var lava_color := DuskColours.EMBER2   # lava, deeper (Dusk ember2)
var lava_biome := "volcanic"
var _lava_tiles: Array[Vector2i] = []
var _lava_bounds := Rect2i()
## Dusk B-lights: the light colours of the kinds, by Dusk palette name
## (data "lights_pass" "colors"), and the wolf form radius.
var light_colors: Dictionary = {}   ## kind -> Color
var wolf_radius := 0
var hand_r := 0                     ## Dusk C-life: the villager hand-torch glow radius (data/life.json)
var _last_plan: Array = []           ## choose_real's pick for this frame


func setup(p_day_night: Node) -> void:
	day_night = p_day_night
	name = "Glows"
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var g: Dictionary = day_night.cfg.get("glow", {})
	var c: Array = g.get("color", [color.r, color.g, color.b])
	color = Color(float(c[0]), float(c[1]), float(c[2]))
	alpha = float(g.get("alpha", alpha))
	flicker = g.get("flicker", flicker)
	flicker_hz = float(g.get("flicker_hz", flicker_hz))
	_load_light_colors()
	var radii := {}
	for def in (day_night.cfg.get("lights", {}) as Dictionary).values():
		radii[int(def.get("radius", 0))] = true
	var cf = day_night.cfg.get("camp_fire")
	if cf is Dictionary:
		radii[int(cf.get("radius", 0))] = true
	# Dusk C-torches (K4): the torch and camp brazier fire lights.
	for tkey in ["torch", "brazier"]:
		var tdef = day_night.cfg.get(tkey)
		if tdef is Dictionary and int(tdef.get("radius", 0)) > 0:
			radii[int(tdef.get("radius", 0))] = true
	var lp: Dictionary = day_night.cfg.get("lava_pool", {})
	if not lp.is_empty():
		lava_r = int(lp.get("radius", 0))
		lava_max = int(lp.get("max", 24))
		lava_alpha = float(lp.get("alpha", lava_alpha))
		var lc: Array = lp.get("color", [lava_color.r, lava_color.g, lava_color.b])
		lava_color = Color(float(lc[0]), float(lc[1]), float(lc[2]))
		lava_biome = str(lp.get("biome", "volcanic"))
		if lava_r > 0:
			radii[lava_r] = true
	if wolf_radius > 0:
		radii[wolf_radius] = true
	# Dusk C-life (K19): the villager hand-torch glow (its own row in data/life.json).
	hand_r = int((LifeFxScript.load_cfg().get("torch", {}) as Dictionary).get("radius", 0))
	if hand_r > 0:
		radii[hand_r] = true
	radii.erase(0)
	_build_atlas(radii.keys())
	visible = false


## The real lights' colours: kind -> Color, from Dusk palette names in data
## "lights_pass" "colors" (e.g. fire = "ember3", ice = "ice2", curse = "curse2").
func _load_light_colors() -> void:
	light_colors.clear()
	var lp: Dictionary = day_night.cfg.get("lights_pass", {})
	wolf_radius = int(lp.get("wolf_radius", 0))
	var names: Dictionary = lp.get("colors", {})
	if names.is_empty():
		return
	var pal := _read_palette("res://assets/palette/corner_kingdoms.gpl")
	for k in names:
		if pal.has(str(names[k])):
			light_colors[str(k)] = pal[str(names[k])]


## name -> Color from a GIMP palette file (the Dusk palette, 64 colours).
static func _read_palette(path: String) -> Dictionary:
	var out := {}
	if not FileAccess.file_exists(path):
		return out
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var p := line.strip_edges().replace("\t", " ").split(" ", false)
		if p.size() >= 4 and p[0].is_valid_int() and p[1].is_valid_int() and p[2].is_valid_int():
			out[p[3].strip_edges()] = Color8(int(p[0]), int(p[1]), int(p[2]))
	return out


## The colour a source kind lights in (fire / window / ice / curse / lava).
func color_of_kind(kind: String) -> Color:
	return light_colors.get(kind, color)


## One row of stepped discs, one per radius, 1 px apart.
func _build_atlas(radii: Array) -> void:
	radii.sort()
	var w := 0
	var h := 1
	for r in radii:
		w += r * 2 + 1
		h = maxi(h, r * 2)
	var img := Image.create(maxi(w, 1), h, false, Image.FORMAT_RGBA8)
	var x0 := 0
	for r in radii:
		for y in r * 2:
			for x in r * 2:
				var d := Vector2(x + 0.5 - r, y + 0.5 - r).length() / float(r)
				for ring in RINGS:
					if d <= ring[0]:
						img.set_pixel(x0 + x, y, Color(1, 1, 1, ring[1]))
						break
		regions[r] = Rect2(x0, 0, r * 2, r * 2)
		x0 += r * 2 + 1
	atlas = ImageTexture.create_from_image(img)


## The glows of `buildings` (default: the town's) and `camps` (default:
## camps.gd's) whose disc reaches `view` (world px).
func collect(view: Rect2, buildings: Dictionary = {}, camps = null) -> Array:
	var out: Array = []
	var defs: Dictionary = day_night.cfg.get("lights", {})
	var main = day_night.main
	var all: Dictionary = buildings
	if all.is_empty() and camps == null and main != null and "model" in main:
		all = main.model.buildings_view()
	var reach := view.grow(MARGIN)
	for id in all:
		var b: Dictionary = all[id]
		var def = defs.get(str(b.get("type", "")))
		if not (def is Dictionary):
			continue
		var r := int(def.get("radius", 0))
		var at := ((Vector2(b.origin) + Vector2(b.size) / 2.0) * TILE + Vector2(0, float(def.get("down", 0.0)))).round()
		if r > 0 and reach.grow(r).has_point(at):
			var fire := bool(def.get("fire", false))
			var kind := str(def.get("kind", "fire" if fire else "window"))
			out.append({"pos": at, "r": r, "fire": fire, "k": 1.0, "seed": hash(id),
				"kind": kind, "light_color": color_of_kind(kind), "glow_color": null,
				"real_ok": kind != "window", "real": false, "shadow": false})
	var cf = day_night.cfg.get("camp_fire")
	if camps == null:
		camps = []
		if buildings.is_empty() and main != null and main.get("camps") != null:
			camps = main.camps.camps
	if cf is Dictionary:
		var r := int(cf.get("radius", 0))
		for c in camps:
			if c.get("won", false) or c.get("lost", false):
				continue
			var at := (Vector2(c.origin) * TILE + Vector2(float(cf.get("x", 16)), float(cf.get("y", 16)))).round()
			if r > 0 and reach.grow(r).has_point(at):
				out.append({"pos": at, "r": r, "fire": true, "k": 1.0, "seed": hash(c.origin),
					"kind": "fire", "light_color": color_of_kind("fire"), "glow_color": null,
					"real_ok": true, "real": false, "shadow": false})
	# Dusk C-torches (K4): every torch and camp brazier near the view is a fire
	# source (data day_night.json "torch" / "brazier": radius, down, fire);
	# B-lights' pool picks the nearest as real lights, the rest stay glows.
	var tnode = main.get("torches") if main != null else null
	if buildings.is_empty() and tnode != null:
		for tkey in ["torch", "brazier"]:
			var tdef = day_night.cfg.get(tkey)
			if not (tdef is Dictionary):
				continue
			var tr := int(tdef.get("radius", 0))
			if tr <= 0:
				continue
			var tdown := float(tdef.get("down", 0.0))
			for lp in tnode.light_points(view):
				if str(lp.get("kind", "")) != tkey:
					continue
				var tat: Vector2 = ((lp.pos as Vector2) + Vector2(0, tdown)).round()
				if reach.grow(tr).has_point(tat):
					out.append({"pos": tat, "r": tr, "fire": true, "k": 1.0,
						"seed": int(lp.get("seed", 0)), "kind": "fire",
						"light_color": color_of_kind("fire"), "glow_color": null,
						"real_ok": true, "real": false, "shadow": false})
	# The volcanic map's lava pools (by the map's biome, not its id).
	var md = main.get("map_data") if main != null else null
	if lava_r > 0 and md is Dictionary and str(md.get("biome", "")) == lava_biome:
		_scan_lava()
		var n := 0
		for cell in _lava_tiles:
			if n >= lava_max:
				break
			var at := ((Vector2(cell) + Vector2(0.5, 0.5)) * TILE).round()
			if reach.grow(lava_r).has_point(at):
				out.append({"pos": at, "r": lava_r, "fire": false, "k": 1.0, "seed": hash(cell), "lava": true,
					"kind": "lava", "light_color": color_of_kind("lava"), "glow_color": null,
					"real_ok": true, "real": false, "shadow": false})
				n += 1
	# Dusk B-lights: the wolf's forms glow at the wolf: ice for the Frost Warden,
	# curse for the Night Pelt (K15).
	if wolf_radius > 0 and buildings.is_empty() and main != null and main.get("town") != null:
		var town = main.town
		var wolf = town.get("wolf") if town != null else null
		if wolf != null:
			var form := str(wolf.get("form"))
			var kind := "ice" if form == "frost" else ("curse" if form == "night" else "")
			if kind != "":
				var u: Dictionary = wolf.unit()
				if not u.is_empty():
					var at: Vector2 = (Vector2(u.get("pos", Vector2.ZERO)) + Vector2(0, -4)).round()
					if reach.grow(wolf_radius).has_point(at):
						out.append({"pos": at, "r": wolf_radius, "fire": false, "k": 1.0, "seed": hash("wolf:" + kind),
							"kind": kind, "light_color": color_of_kind(kind), "glow_color": color_of_kind(kind),
							"real_ok": true, "real": false, "shadow": false})
	return out


## The most real PointLight2D lights at `level` ("full" 16, "simple" 6, "off" 0).
static func real_cap(level: String, cfg: Dictionary) -> int:
	if level != "full" and level != "simple":
		return 0
	return int((cfg.get("max_real", {}) as Dictionary).get(level, 0))


## The most of those that cast shadows at `level` (Full 4, Simple 0).
static func shadow_cap(level: String, cfg: Dictionary) -> int:
	if level != "full" and level != "simple":
		return 0
	return int((cfg.get("max_shadows", {}) as Dictionary).get(level, 0))


## The sources that become real lights: the `cap` nearest `centre` (world px)
## that may be real (windows stay glow only), nearest first. The nearest
## `shadow_cap` fires (torch / fire sources) among them cast shadows; windows
## and lava never do. Returns [{i: source index, shadow: bool}].
static func choose_real(sources: Array, centre: Vector2, cap: int, shadow_cap_n: int) -> Array:
	if cap <= 0 or sources.is_empty():
		return []
	var idx: Array = []
	for i in sources.size():
		if bool(sources[i].get("real_ok", true)):
			idx.append(i)
	idx.sort_custom(func(a, b):
		var da: float = (sources[a].pos as Vector2).distance_squared_to(centre)
		var db: float = (sources[b].pos as Vector2).distance_squared_to(centre)
		if da == db:
			return a < b
		return da < db)
	var out: Array = []
	var shadows := 0
	for k in mini(cap, idx.size()):
		var i: int = idx[k]
		var sh := false
		if shadows < shadow_cap_n and bool(sources[i].get("fire", false)) \
				and not bool(sources[i].get("hand", false)):
			sh = true
			shadows += 1
		out.append({"i": i, "shadow": sh})
	return out


## The map's lava (water) tiles, scanned once per map size.
func _scan_lava() -> void:
	var model = day_night.main.model
	if not _lava_tiles.is_empty() and model.bounds == _lava_bounds:
		return
	_lava_bounds = model.bounds
	_lava_tiles = []
	for y in range(model.bounds.position.y, model.bounds.end.y):
		for x in range(model.bounds.position.x, model.bounds.end.x):
			var c := Vector2i(x, y)
			if model.terrain_at(c) == "water":
				_lava_tiles.append(c)


## Called by day_night every frame while its look shows: `glow` is the
## phase's strength (0 by day), `view` the world pixels the camera sees.
## Returns the real-light plan for night_lights.gd:
## {real: [{i, shadow}], sources: [...], glow: float, tick: int, level: String}.
func refresh(glow: float, view: Rect2) -> Dictionary:
	visible = glow > 0.0 and Look.lights
	var lv: String = Look.lights_now if Look.lights else "off"
	if not visible:
		_tick = -1
		for s in sources:
			s["real"] = false
			s["shadow"] = false
		return {"real": [], "sources": sources, "glow": glow, "tick": _tick, "level": "off"}
	modulate.a = clampf(glow, 0.0, 1.0)
	var motion := Look.motion()
	# Gathered again at the flicker's pace (once a second under Reduce motion),
	# when a building comes or goes, the camera moves on, or a switch changes.
	var tick := int(day_night.time * (flicker_hz if motion else 1.0))
	var main = day_night.main
	var rev: int = main.model.buildings_revision if main != null and "model" in main else 0
	var moved := absf(view.position.x - _view.position.x) > MARGIN * 0.5 \
		or absf(view.position.y - _view.position.y) > MARGIN * 0.5 or view.size != _view.size
	var gathered := false
	if tick != _tick or moved or rev != _count or Look.revision != _look_rev:
		_tick = tick
		_count = rev
		_look_rev = Look.revision
		_view = view
		sources = collect(view)
		gathered = true
	# Dusk C-life (K19): the villager hand torches (Full: the 2 nearest the
	# camera may become real lights inside this pool's cap; Simple and Off
	# never). Synced every frame: the villagers walk.
	_sync_hand(view, lv)
	if gathered:
		for s in sources:
			s.k = _flicker_at(int(s.seed), tick) if s.fire and motion else 1.0
		queue_redraw()
	# The wolf's form or place can change without a building count; keep the
	# real-light pick fresh for the level in force every frame (it is cheap).
	_pick_real(view.get_center(), lv)
	return {"real": _real_plan(), "sources": sources, "glow": glow, "tick": _tick, "level": lv}


## Dusk C-life (K19): replace the `hand` light sources (the villager torches).
## Full: up to 2 torch holders nearest the camera centre, as real-light
## candidates (shadow false: hand torches never take a shadow slot). Simple /
## Off / Effects off / Lights Off / day: none.
func _sync_hand(view: Rect2, lv: String) -> void:
	var removed := false
	var i := sources.size() - 1
	while i >= 0:
		if bool((sources[i] as Dictionary).get("hand", false)):
			sources.remove_at(i)
			removed = true
		i -= 1
	if lv != "full" or hand_r <= 0 or not Look.effects or not Look.lights or Look.lights_now == "off":
		if removed:
			queue_redraw()
		return
	var main = day_night.main if day_night != null else null
	var lf = main.get("life_fx") if main != null else null
	if lf == null or not bool(lf.get("enabled")):
		if removed:
			queue_redraw()
		return
	var picks: Array = lf.torch_lights(view.get_center(), 2)
	if picks.is_empty():
		if removed:
			queue_redraw()
		return
	for p in picks:
		sources.append({"pos": p.pos, "r": hand_r, "fire": true, "k": 1.0, "seed": int(p.get("seed", 0)),
			"kind": "fire", "light_color": color_of_kind("fire"), "glow_color": null,
			"real_ok": true, "real": false, "shadow": false, "hand": true})
	queue_redraw()


## Mark the sources that become real lights for level `lv` at `centre`.
func _pick_real(centre: Vector2, lv: String) -> void:
	for s in sources:
		s["real"] = false
		s["shadow"] = false
	if lv != "full" and lv != "simple":
		_last_plan = []
		return
	var cfg: Dictionary = day_night.cfg.get("lights_pass", {})
	_last_plan = choose_real(sources, centre, real_cap(lv, cfg), shadow_cap(lv, cfg))
	for p in _last_plan:
		var s: Dictionary = sources[int(p.i)]
		s["real"] = true
		s["shadow"] = bool(p.shadow)


func _real_plan() -> Array:
	var out: Array = []
	for p in _last_plan:
		if int(p.i) < sources.size():
			out.append({"source": sources[int(p.i)], "shadow": bool(p.shadow)})
	return out


## A fire's level at flicker step `tick`: each fire has its own sequence.
func _flicker_at(seed: int, tick: int) -> float:
	if flicker.is_empty():
		return 1.0
	var n := absi(hash(seed + tick * 7919)) % flicker.size()
	return float(flicker[n])


func _draw() -> void:
	if atlas == null:
		return
	for s in sources:
		if bool(s.get("real", false)):
			continue   # drawn by the real PointLight2D instead
		var reg: Rect2 = regions.get(int(s.r), Rect2())
		if reg.size == Vector2.ZERO:
			continue
		if bool(s.get("lava", false)):
			draw_texture_rect_region(atlas, Rect2(s.pos - reg.size / 2.0, reg.size), reg,
				Color(lava_color.r, lava_color.g, lava_color.b, lava_alpha * float(s.k)))
			continue
		var gc = s.get("glow_color")
		var c: Color = gc if gc is Color else color
		draw_texture_rect_region(atlas, Rect2(s.pos - reg.size / 2.0, reg.size), reg,
			Color(c.r, c.g, c.b, alpha * float(s.k)))
