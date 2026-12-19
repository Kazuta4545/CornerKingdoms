extends Node
## Day and night (stage D1): the town's 10-minute day. Only the LOOK changes:
## no rule, timer or number anywhere reads the clock.
##
## Dusk S5/P5 (the palette pass): the screen shader also looks every world
## pixel up in 32-step 3D tables of the 64-colour Dusk palette
## (assets/palette/dusk_lut_*.png, built from data/day_night.json
## "palette_pass" by tools/make_day_night_luts.py): the day is the grey
## overcast afternoon (dim day), dusk and dawn are warm dim grades, night is
## the dark palette-mapped night, pools are three stepped warm bands, the
## corners fall one palette step darker at night through a Bayer edge, and
## each biome gets a colour grade before the table. Two phase tables are
## blended with a Bayer threshold, so the look always stays in the palette.
##
## A screen shader over the world canvas (assets/shaders/day_night.gdshader)
## pushes every world pixel cooler, dimmer and less saturated at night, keeps
## two stepped warm light pools around the buildings that carry one in
## data/day_night.json, and warm house windows are drawn AFTER it on a second
## layer. The HUD and every panel have their own CanvasLayers above both, so
## they are never tinted, and the town's HP bars move above the layer
## (army.bars_in_draw = false, like the dungeon's overlay) so they stay
## readable while the units around them are tinted.
##
## The clock (600 s of game time: day 360, dusk 60, night 120, dawn 60) follows
## Engine.time_scale and stops while paused. Each phase's values are reached at
## the middle of its span and blend linearly into the next phase's middle, so
## the look never jumps.
##
## On / off: ON in the real game (the `on()` pattern of village.gd and
## trees.gd: OFF in every `-s` script unless `forced = 1`) times the player's
## Settings > Day and night switch (settings.cfg, ON by default). Off = no
## layer: the world looks exactly as it did before this stage.
##
## While a dungeon is on screen (`main.dungeons.viewing != ""`) both layers are
## hidden: the dungeon has its own darkness.
##
## Stage L of the polish pass adds, on the overlay layer under the windows, the
## soft added glows of lights.gd (fires, torches, windows, and the lava pools
## of a volcanic map; Settings > Graphics > Lights hides them with the pools and
## the lit windows) and the biome's night motes of night_fx.gd (fireflies on
## meadow, frost motes on tundra; Jamie, 2026-12-14), and fades the ground
## shadows with the sun (tex_cache.gd shadow_k: 1 by day, 0.5 at dusk and dawn,
## 0 at night; the cached world is redrawn once per step).
##
## Dusk B-lights (K15): the Lights level hands the night's pools to real 2D
## lights (night_lights.gd, Full / Simple) or leaves them with this screen
## pass (Off, the look above). While real lights are on the shader's own pools
## go off, the night phase is looked up in the lighter night_lit table (a cold
## palette map) and the world canvas is darkened by night_lights' CanvasModulate
## instead; the lights.gd glows stay for the sources that are not real lights
## (windows, distant sources, ice / curse forms). The Auto fallback ticks here
## each frame with real seconds (_auto_tick): a step saves the cap and shows one
## message line.

const DATA_PATH := "res://data/day_night.json"
const SHADER := preload("res://assets/shaders/day_night.gdshader")
const LightsScript := preload("res://scripts/lights.gd")
const NightLightsScript := preload("res://scripts/night_lights.gd")
const NightFxScript := preload("res://scripts/night_fx.gd")
const Tex := preload("res://scripts/tex_cache.gd")
const TILE := 16
## Above the world canvas (layer 0), under every UI layer (main.UI_LAYER = 3).
const LAYER := 1
## Window glows and the town's HP bars: over the darkness, still under the UI.
const OVERLAY_LAYER := 2
## The shader's light array (uniform vec4 lights[64] in day_night.gdshader): the
## data's max_lights is clamped to it, so a bigger number can never mismatch.
const MAX_LIGHTS := 64
## Dusk B-lights: use the lighter night_lit screen table while real lights are
## on (true) or the same night table as Off over the light pass's darkness (false).
const USE_LIT_LUT := true

## -1 = automatic (see on()), 0 = off, 1 = on.
static var forced := -1


static func on() -> bool:
	if forced >= 0:
		return forced == 1
	var loop := Engine.get_main_loop()
	return loop == null or loop.get_script() == null


## Warm window panes (data/day_night.json "windows") and, while the layer is
## on, the town army's HP bars, all at world pixels on a layer that follows the
## camera.
class Overlay extends Node2D:
	var spots: Array = []      ## [Rect2] window panes in world pixels
	var inside: Array = []     ## parallel to spots: the pane is inside the player's walls
	var refuge_extra := 0.0    ## Dusk C-life: extra window glow inside the walls (data/life.json "refuge")
	var strength := 0.0        ## phase glow (0 = day)
	var army: Node2D = null    ## the town's army.gd
	var bars := false          ## draw its HP bars (above the darkness)

	func _draw() -> void:
		if strength > 0.0:
			var boost_ok := Look.effects and refuge_extra > 0.0
			for i in spots.size():
				var r: Rect2 = spots[i]
				# Dusk C-life, "The town is the refuge": windows inside the
				# player's walls glow warmer and wider at night (glow sprites
				# only, never real lights); outside stays as it was.
				var warm := 1.0
				if boost_ok and i < inside.size() and bool(inside[i]):
					warm = 1.0 + refuge_extra
					draw_rect(r.grow(3), Color(DuskColours.EMBER3, 0.10 * strength * refuge_extra / 0.35))
				draw_rect(r.grow(2), Color(DuskColours.EMBER3, 0.12 * strength * warm))
				draw_rect(r.grow(1), Color(DuskColours.EMBER3, 0.22 * strength * warm))
				draw_rect(r, Color(DuskColours.EMBER4, minf(0.85 * strength * warm, 0.96)))
		if bars and army != null and is_instance_valid(army):
			army.draw_bars(self, which_bars)

	## The army's own rule (a still thing shows its bar only while hurt).
	func which_bars(u: Dictionary) -> bool:
		return army._bar_shown(u)


var main: Node
var cfg: Dictionary = {}
var time := 0.0                 ## seconds into the cycle
var enabled := false
var layer: CanvasLayer = null   ## the darkness (null while off)
var overlay_layer: CanvasLayer = null
var rect: ColorRect = null
var mat: ShaderMaterial = null
var overlay: Overlay = null
var glows: Node2D = null        ## lights.gd: the added night glows (Stage L)
## Dusk B-lights (K15): night_lights.gd, the real PointLight2D pool, occluders,
## the world canvas darkness (CanvasModulate), the stepped light() material and
## the unit rim. Born off; in use at the Full and Simple Lights levels.
var night_lights: Node2D = null
var night_fx: Node2D = null      ## night_fx.gd: the biome's night motes (Jamie, 2026-12-14)
## Times the cached world was redrawn for a new shadow strength or Look switch.
var shadow_redraws := 0
var _look_rev := -1
## Dusk S5/P5 palette pass: the phase lookup tables (id -> Texture2D), the
## three pool band tables (outer, mid, inner), the night-dark table for the
## vignette, and the map biome's colour bias before the table.
var luts: Dictionary = {}
var pool_luts: Array = []
var dark_lut: Texture2D = null
var grade := Vector3(1.0, 1.0, 1.0)
## Dusk C-life ("The town is the refuge"): data/life.json "refuge".
var _refuge: Dictionary = {}


## Made by main._ready() once the town, the army and the HUD exist.
func setup(p_main: Node) -> void:
	main = p_main
	name = "DayNight"
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not (d is Dictionary and d.get("phases") is Array and not d.phases.is_empty()):
		push_error("day_night: could not read %s" % DATA_PATH)
		return
	cfg = d
	if not on():
		return   # a -s script: off, nothing is drawn and nothing is added
	_load_palette_pass()
	_build()
	var want := true
	if "settings" in main and main.settings != null:
		want = bool(main.settings.day_night)
	time = 0.0
	set_enabled(want)


## The palette pass's lookup tables and the map's biome grade, from
## data/day_night.json "palette_pass" (built by tools/make_day_night_luts.py).
func _load_palette_pass() -> void:
	luts.clear()
	pool_luts.clear()
	dark_lut = null
	grade = Vector3(1.0, 1.0, 1.0)
	var pp: Dictionary = cfg.get("palette_pass", {})
	for id in pp.get("luts", {}):
		var p := str(pp.luts[id])
		if ResourceLoader.exists(p):
			var t = load(p)
			if t is Texture2D:
				luts[str(id)] = t
	for p in pp.get("pool_luts", []):
		var ps := str(p)
		var t = load(ps) if ResourceLoader.exists(ps) else null
		pool_luts.append(t if t is Texture2D else null)
	var dp := str(pp.get("dark_lut", ""))
	if dp != "" and ResourceLoader.exists(dp):
		var dt = load(dp)
		if dt is Texture2D:
			dark_lut = dt
	var g = pp.get("grades", {}).get(_biome(), [1.0, 1.0, 1.0])
	if g is Array and g.size() >= 3:
		grade = Vector3(float(g[0]), float(g[1]), float(g[2]))
	if luts.is_empty():
		push_error("day_night: no palette lookup tables (data/day_night.json palette_pass)")


## The map's biome key (data/biomes.json name), "meadow" when there is none.
func _biome() -> String:
	var md = main.get("map_data") if main != null else null
	if md is Dictionary:
		return str(md.get("biome", "meadow"))
	return "meadow"


func _build() -> void:
	layer = CanvasLayer.new()
	layer.name = "DayNightLayer"
	layer.layer = LAYER
	main.add_child(layer)
	rect = ColorRect.new()
	rect.name = "DayNightRect"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = Color.WHITE
	mat = ShaderMaterial.new()
	mat.shader = SHADER
	rect.material = mat
	layer.add_child(rect)
	overlay_layer = CanvasLayer.new()
	overlay_layer.name = "DayNightOverlay"
	overlay_layer.layer = OVERLAY_LAYER
	overlay_layer.follow_viewport_enabled = true
	main.add_child(overlay_layer)
	glows = LightsScript.new()
	glows.setup(self)
	overlay_layer.add_child(glows)   # under the lit windows
	night_fx = NightFxScript.new()
	night_fx.setup(self)
	overlay_layer.add_child(night_fx)   # the biome's motes, over the glows, under the windows
	overlay = Overlay.new()
	overlay.name = "Glow"
	var army_node = main.get("army")
	overlay.army = army_node if army_node is Node2D else null
	_load_refuge()
	overlay.refuge_extra = float(_refuge.get("window_alpha_extra", 0.0))
	overlay_layer.add_child(overlay)
	# Dusk B-lights: the real lights in the world canvas (a plain Node2D child
	# of this node: day_night sits under main, so it is in the world's canvas,
	# layer 0, not on a CanvasLayer).
	night_lights = NightLightsScript.new()
	add_child(night_lights)
	night_lights.setup(self)


## The Settings switch and the real game's start: show or hide the look. Off
## puts the town's HP bars back in the army's own draw (the world exactly as
## it was before this stage); on takes them above the darkness.
func set_enabled(on_now: bool) -> void:
	enabled = on_now and layer != null
	if layer != null:
		layer.visible = enabled
		overlay_layer.visible = enabled
		overlay.bars = enabled
	if overlay != null and overlay.army != null and is_instance_valid(overlay.army):
		overlay.army.bars_in_draw = not enabled
		overlay.army.queue_redraw()
	if enabled:
		_update_look()
	else:
		_set_shadow_k(1.0)   # shadows exactly as before the pass
		if night_lights != null:
			night_lights.set_level("off")
			night_lights.apply({}, {}, Rect2())


func _process(delta: float) -> void:
	if not enabled:
		if Look.revision != _look_rev:
			_set_shadow_k(1.0)   # Settings > Graphics > Shadows still redraws
		return
	advance(delta)
	_update_look()
	_auto_tick(GameSpeed.real_delta(delta))


## Dusk B-lights Auto fallback (K15): night_lights.auto_tick decides (fake-able
## in tests); a step saves the reached cap to settings.cfg and shows the one
## message line ("Lights: Simple, to keep the game smooth").
func _auto_tick(real: float) -> void:
	if night_lights == null:
		return
	var stepped: String = night_lights.auto_tick(real)
	if stepped == "":
		return
	var st = main.get("settings") if main != null else null
	if st != null:
		st.lights_cap = Look.lights_cap
		st.save()
	if main != null and main.has_method("show_message"):
		main.show_message("Lights: %s, to keep the game smooth" % Look.level_name(stepped), 5.0)


## The clock: `delta` is already scaled by Engine.time_scale and is not handed
## to a paused node, so the day follows the game speed and stops when paused.
func advance(delta: float) -> void:
	var c := cycle()
	time = fposmod(time + delta, c) if c > 0.0 else 0.0


func cycle() -> float:
	return float(cfg.get("cycle", 600))


## Seconds into the cycle the save holds (optional "day_time" key).
func load_time(t) -> void:
	var c := cycle()
	time = fposmod(float(t), c) if (t is int or t is float) and c > 0.0 else 0.0
	if enabled:
		_update_look()


## "day" / "dusk" / "night" / "dawn" at `t` seconds into the cycle.
func phase_at(t: float) -> String:
	var spans := _spans()
	if spans.is_empty():
		return "day"
	var x := fposmod(t, cycle())
	for s in spans:
		if x >= float(s.start) and x < float(s.start) + float(s.length):
			return str(s.id)
	return str(spans[0].id)


## The look at `t`: each phase's values are reached at the middle of its span
## and blend linearly into the next phase's middle (so there is no jump).
func values_at(t: float) -> Dictionary:
	var spans := _spans()
	if spans.is_empty():
		return _values_of({})
	var c := cycle()
	var x := fposmod(t, c)
	for i in spans.size():
		var a: Dictionary = spans[i]
		var b: Dictionary = spans[(i + 1) % spans.size()]
		var m0 := fposmod(float(a.start) + float(a.length) * 0.5, c)
		var m1 := fposmod(float(b.start) + float(b.length) * 0.5, c)
		var span := fposmod(m1 - m0, c)      # seconds from this middle to the next
		var off := fposmod(x - m0, c)        # how far past this middle we are
		if off < span:
			return _mix(a.values, b.values, off / span, str(a.id), str(b.id))
	var v0: Dictionary = spans[0].values.duplicate()
	return v0


## The phases in cycle order: [{id, start, length, values}].
func _spans() -> Array:
	var out: Array = []
	var at := 0.0
	for p in cfg.get("phases", []):
		var pd: Dictionary = p
		var length := float(pd.get("seconds", 0.0))
		out.append({"id": str(pd.get("id", "day")), "start": at, "length": length,
			"values": _values_of(pd, str(pd.get("id", "day")))})
		at += length
	return out


static func _values_of(pd: Dictionary, id := "day") -> Dictionary:
	var t: Array = pd.get("tint", [1.0, 1.0, 1.0])
	return {
		"tint": Color(float(t[0]), float(t[1]), float(t[2])),
		"sat": float(pd.get("sat", 1.0)),
		"glow": float(pd.get("glow", 0.0)),
		"cap": float(pd.get("cap", 1.0)),
		"pool": float(pd.get("pool", 0.0)),
		"phase_a": id,
		"phase_b": id,
		"mix": 0.0,
	}


static func _mix(a: Dictionary, b: Dictionary, k: float, id_a := "day", id_b := "day") -> Dictionary:
	var ta: Color = a.tint
	var tb: Color = b.tint
	return {
		"tint": ta.lerp(tb, k),
		"sat": lerpf(float(a.sat), float(b.sat), k),
		"glow": lerpf(float(a.glow), float(b.glow), k),
		"cap": lerpf(float(a.cap), float(b.cap), k),
		"pool": lerpf(float(a.pool), float(b.pool), k),
		"phase_a": id_a,
		"phase_b": id_b,
		"mix": k,
	}


# --- Lights ---------------------------------------------------------------------

## [Vector4(screen x, screen y, radius in screen px, 0)] for every finished
## building whose type carries a light in the data and whose pool touches
## `screen`, at most max_lights, settled in whole screen pixels (no shimmer
## while the camera moves). A building site has type "site" and no light.
## `buildings` defaults to the town's own table.
func lights_on_screen(ct: Transform2D, screen: Rect2, buildings: Dictionary = {}) -> Array:
	var out: Array = []
	var defs: Dictionary = cfg.get("lights", {})
	var limit := mini(int(cfg.get("max_lights", MAX_LIGHTS)), MAX_LIGHTS)
	var all: Dictionary = buildings
	if all.is_empty() and main != null and "model" in main:
		all = main.model.buildings_view()
	var scale := ct.get_scale()
	for id in all:
		var b: Dictionary = all[id]
		var def = defs.get(str(b.get("type", "")))
		if not (def is Dictionary):
			continue
		var centre := (Vector2(b.origin) + Vector2(b.size) / 2.0) * TILE
		var sp: Vector2 = ct * Vector2(centre.x, centre.y + float(def.get("down", 0.0)))
		var r := maxf(float(def.get("radius", 0.0)) * scale.x, 1.0)
		if not Rect2(screen.position - Vector2(r, r), screen.size + Vector2(2.0, 2.0) * r).has_point(sp):
			continue   # its pool cannot touch the screen
		out.append(Vector4(roundf(sp.x), roundf(sp.y), roundf(r), 0.0))
		if out.size() >= limit:
			break
	return out


## Dusk C-life, "The town is the refuge": data/life.json "refuge" (the extra
## window glow and chimney smoke inside the player's walls at night).
func _load_refuge() -> void:
	_refuge = {}
	if not FileAccess.file_exists("res://data/life.json"):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/life.json"))
	if d is Dictionary and d.get("refuge") is Dictionary:
		_refuge = d.refuge


## The window glow factor for a pane inside the walls (true) or outside (false):
## 1 outside, 1 + window_alpha_extra inside (more warm glow at night).
func refuge_glow_boost(is_inside: bool) -> float:
	return 1.0 + float(_refuge.get("window_alpha_extra", 0.0)) if is_inside else 1.0


## Dusk C-life, "The town is the refuge": parallel to windows_of(), true for
## each pane whose building stands inside the player's walls (territory.cells).
func windows_inside(buildings: Dictionary = {}) -> Array:
	var out: Array = []
	var defs: Dictionary = cfg.get("windows", {})
	var all: Dictionary = buildings
	if all.is_empty() and main != null and "model" in main:
		all = main.model.buildings_view()
	var terr = main.get("territory") if main != null else null
	for id in all:
		var b: Dictionary = all[id]
		var panes = defs.get(str(b.get("type", "")))
		if not (panes is Array):
			continue
		var cell := Vector2i(int(b.origin.x) + int(b.size.x) / 2, int(b.origin.y) + int(b.size.y) / 2)
		var ins: bool = terr != null and terr.inside_of_others(int(id))
		for p in panes:
			out.append(ins)
	return out


## The house window panes in world pixels (data/day_night.json "windows").
func windows_of(buildings: Dictionary = {}) -> Array:
	var out: Array = []
	var defs: Dictionary = cfg.get("windows", {})
	var all: Dictionary = buildings
	if all.is_empty() and main != null and "model" in main:
		all = main.model.buildings_view()
	for id in all:
		var b: Dictionary = all[id]
		var panes = defs.get(str(b.get("type", "")))
		if not (panes is Array):
			continue
		var o := Vector2(b.origin) * TILE
		for p in panes:
			out.append(Rect2(o + Vector2(float(p[0]), float(p[1])), Vector2(float(p[2]), float(p[3]))))
	return out


# --- Per frame ------------------------------------------------------------------

## Push the look at `time` onto the shader and the overlay, and follow the
## camera (the lights are in screen pixels) and the dungeon view.
func _update_look() -> void:
	if layer == null:
		return
	var screen := get_viewport().get_visible_rect().size
	var dungeon = main.get("dungeons")
	var at_dungeon: bool = dungeon != null and dungeon.viewing != ""
	layer.visible = enabled and not at_dungeon
	overlay_layer.visible = enabled and not at_dungeon
	if not layer.visible:
		return
	if rect.size != screen:
		rect.position = Vector2.ZERO
		rect.size = screen
	var v := values_at(time)
	# Dusk B-lights (K15): the level in force. Full / Simple hand the night's
	# pools to the real PointLight2D lights (night_lights.gd): the screen
	# pass's own pools go off, the night table is the lighter night_lit table
	# (the world canvas darkness is the light pass's CanvasModulate), and the
	# world's items get the stepped light() material. Off: today's look.
	var real_mode: bool = Look.real_lights() and Look.lights
	if night_lights != null:
		night_lights.set_level(Look.lights_now if real_mode else "off", redraw_world)
	# S5/P5 palette pass: the two phase tables to blend (Bayer), the biome's
	# grade, the pool bands and the night vignette.
	var pa := str(v.get("phase_a", "day"))
	var pb := str(v.get("phase_b", pa))
	var ta: Texture2D = luts.get(pa)
	var tb: Texture2D = luts.get(pb)
	if real_mode and USE_LIT_LUT:
		if pa == "night" and luts.has("night_lit"):
			ta = luts["night_lit"]
		if pb == "night" and luts.has("night_lit"):
			tb = luts["night_lit"]
	if ta != null:
		mat.set_shader_parameter("lut_a", ta)
	if tb != null:
		mat.set_shader_parameter("lut_b", tb)
	mat.set_shader_parameter("lut_mix", float(v.get("mix", 0.0)))
	if dark_lut != null:
		mat.set_shader_parameter("lut_dark", dark_lut)
	for i in mini(3, pool_luts.size()):
		if pool_luts[i] != null:
			mat.set_shader_parameter("lut_pool%d" % i, pool_luts[i])
	mat.set_shader_parameter("grade", grade)
	mat.set_shader_parameter("vignette", clampf((float(v.glow) - 0.75) * 4.0, 0.0, 1.0))
	mat.set_shader_parameter("pool", 0.0 if real_mode else v.pool)
	mat.set_shader_parameter("screen_px", screen)
	var lit := Look.lights    # the night's light look (pools, windows, glows)
	var n_lights := 0
	if lit and not real_mode:
		var lights := lights_on_screen(get_viewport().get_canvas_transform(), Rect2(Vector2.ZERO, screen))
		n_lights = lights.size()
		var packed := PackedVector4Array()
		packed.resize(MAX_LIGHTS)
		for i in lights.size():
			packed[i] = lights[i]
		mat.set_shader_parameter("lights", packed)
	mat.set_shader_parameter("light_count", n_lights)
	overlay.strength = v.glow
	overlay.spots = windows_of() if v.glow > 0.0 and lit else []
	overlay.inside = windows_inside() if overlay.spots.size() > 0 else []
	overlay.queue_redraw()   # the HP bars move every frame
	var world := world_view()
	var plan := {}
	if glows != null:
		plan = glows.refresh(v.glow, world)
	if night_lights != null:
		night_lights.apply(plan, v, world)
	if night_fx != null:
		night_fx.refresh(v.glow, world)
	_set_shadow_k(shadow_step(v.glow))


## The world pixels the camera sees now.
func world_view() -> Rect2:
	var vp := get_viewport()
	return vp.get_canvas_transform().affine_inverse() * Rect2(Vector2.ZERO, vp.get_visible_rect().size)


## The sun's share of the shadows for a phase glow (0 day .. 1 night), in three
## steps (1, 0.5, 0) so the cached world is redrawn only a few times a cycle.
static func shadow_step(glow: float) -> float:
	var k := 1.0 - glow
	if k >= 0.75:
		return 1.0
	return 0.5 if k >= 0.25 else 0.0


## Set tex_cache's shadow strength; on a change (or a Look switch) redraw every
## world drawing once: the town view, the tree chunks and the camps cache theirs.
func _set_shadow_k(k: float) -> void:
	if is_equal_approx(k, Tex.shadow_k) and Look.revision == _look_rev:
		return
	Tex.shadow_k = k
	_look_rev = Look.revision
	shadow_redraws += 1
	redraw_world()


## Redraw every Node2D drawing in the world (the town view, the tree chunks,
## the army ...): the cached drawings that hold a shadow strength or a texture
## (Tex.normal_maps).
func redraw_world() -> void:
	if main == null:
		return
	var stack: Array = [main]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control:
			continue
		if n is Node2D:
			(n as Node2D).queue_redraw()
		stack.append_array(n.get_children())
