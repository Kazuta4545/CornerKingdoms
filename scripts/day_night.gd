extends Node
## Day and night (stage D1): the town's 10-minute day. Only the LOOK changes:
## no rule, timer or number anywhere reads the clock.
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

const DATA_PATH := "res://data/day_night.json"
const SHADER := preload("res://assets/shaders/day_night.gdshader")
const LightsScript := preload("res://scripts/lights.gd")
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
	var strength := 0.0        ## phase glow (0 = day)
	var army: Node2D = null    ## the town's army.gd
	var bars := false          ## draw its HP bars (above the darkness)

	func _draw() -> void:
		if strength > 0.0:
			for s in spots:
				var r: Rect2 = s
				draw_rect(r.grow(2), Color(1.0, 0.70, 0.30, 0.12 * strength))
				draw_rect(r.grow(1), Color(1.0, 0.74, 0.34, 0.22 * strength))
				draw_rect(r, Color(1.0, 0.82, 0.45, 0.85 * strength))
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
var night_fx: Node2D = null      ## night_fx.gd: the biome's night motes (Jamie, 2026-12-14)
## Times the cached world was redrawn for a new shadow strength or Look switch.
var shadow_redraws := 0
var _look_rev := -1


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
	_build()
	var want := true
	if "settings" in main and main.settings != null:
		want = bool(main.settings.day_night)
	time = 0.0
	set_enabled(want)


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
	overlay_layer.add_child(overlay)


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


func _process(delta: float) -> void:
	if not enabled:
		if Look.revision != _look_rev:
			_set_shadow_k(1.0)   # Settings > Graphics > Shadows still redraws
		return
	advance(delta)
	_update_look()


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
			return _mix(a.values, b.values, off / span)
	return spans[0].values


## The phases in cycle order: [{id, start, length, values}].
func _spans() -> Array:
	var out: Array = []
	var at := 0.0
	for p in cfg.get("phases", []):
		var pd: Dictionary = p
		var length := float(pd.get("seconds", 0.0))
		out.append({"id": str(pd.get("id", "day")), "start": at, "length": length,
			"values": _values_of(pd)})
		at += length
	return out


static func _values_of(pd: Dictionary) -> Dictionary:
	var t: Array = pd.get("tint", [1.0, 1.0, 1.0])
	return {
		"tint": Color(float(t[0]), float(t[1]), float(t[2])),
		"sat": float(pd.get("sat", 1.0)),
		"glow": float(pd.get("glow", 0.0)),
		"cap": float(pd.get("cap", 1.0)),
		"pool": float(pd.get("pool", 0.0)),
	}


static func _mix(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var ta: Color = a.tint
	var tb: Color = b.tint
	return {
		"tint": ta.lerp(tb, k),
		"sat": lerpf(float(a.sat), float(b.sat), k),
		"glow": lerpf(float(a.glow), float(b.glow), k),
		"cap": lerpf(float(a.cap), float(b.cap), k),
		"pool": lerpf(float(a.pool), float(b.pool), k),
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
	mat.set_shader_parameter("tint", v.tint)
	mat.set_shader_parameter("sat", v.sat)
	mat.set_shader_parameter("lift", v.cap)
	mat.set_shader_parameter("pool", v.pool)
	mat.set_shader_parameter("screen_px", screen)
	var lights := lights_on_screen(get_viewport().get_canvas_transform(), Rect2(Vector2.ZERO, screen))
	var packed := PackedVector4Array()
	packed.resize(MAX_LIGHTS)
	for i in lights.size():
		packed[i] = lights[i]
	mat.set_shader_parameter("lights", packed)
	var lit := Look.lights    # Settings > Graphics > Lights: pools, windows, glows
	mat.set_shader_parameter("light_count", lights.size() if lit else 0)
	overlay.strength = v.glow
	overlay.spots = windows_of() if v.glow > 0.0 and lit else []
	overlay.queue_redraw()   # the HP bars move every frame
	if glows != null:
		glows.refresh(v.glow, world_view())
	if night_fx != null:
		night_fx.refresh(v.glow, world_view())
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
