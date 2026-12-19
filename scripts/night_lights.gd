extends Node2D
## Dusk B-lights (K15): the real 2D lights of the Full and Simple Lights levels.
## Born off; day_night.gd hands it the level in force and, each frame while the
## look shows, the glow plan from lights.gd (which sources became real lights
## and which of them cast shadows).
##
##   Full     up to 16 pooled PointLight2D (the sources lights.gd picked nearest
##            the camera centre), up to 4 of them fires casting shadows from
##            pooled LightOccluder2D footprints (buildings, grown trees, rocks),
##            the *_n.png normal maps (Tex.normal_maps), the stepped 4-band
##            light() material on the world CanvasItems and the 1 px cold unit
##            rim light (unit_rim.gdshader) at night.
##   Simple   up to 6 real lights, no shadows, no normal maps; the stepped
##            material and the rim stay.
##   Off      nothing: no light, no CanvasModulate, no material, plain textures
##            (the night grade, the shader's pools and the glow sprites only).
##
## The world canvas is darkened by this node's CanvasModulate (data
## day_night.json "lights_pass" "modulate": a colour per phase, blended like
## the phase values) so the lights have something to light; the screen pass
## keeps the palette mapping with the lighter night_lit table while they are on
## (day_night.gd). The light texture is a smooth radial disc; the stepped
## shader turns every light into four brightness bands.
##
## Auto fallback (K15, auto_tick): 8 s warm-up, then if the mean frame time over
## 4 s is above 25 ms the session steps down one level (Look.step_down), at
## most once per 10 s and never back up; day_night.gd saves the cap and shows
## the one message line. All numbers: "lights_pass" "auto".

const POOL_MAX := 16
const STEP_SHADER := preload("res://assets/shaders/stepped_light.gdshader")
const RIM_SHADER := preload("res://assets/shaders/unit_rim.gdshader")
const Tex := preload("res://scripts/tex_cache.gd")
const PALETTE := "res://assets/palette/corner_kingdoms.gpl"

var day_night: Node
var main: Node
var cfg: Dictionary = {}      ## data/day_night.json "lights_pass"
var level := "off"            ## the level in force: "full" / "simple" / "off"
var world_modulate: CanvasModulate
var light_tex: ImageTexture
var pool: Array = []          ## PointLight2D pool (POOL_MAX)
var occ_root: Node2D
var occluders: Array = []     ## LightOccluder2D pool
var step_mat: ShaderMaterial
var rim_mat: ShaderMaterial
var step_items: Array = []    ## world CanvasItems given the stepped light()
var rim_items: Array = []     ## unit CanvasItems given the rim shader
var rim_color := Color(0.275, 0.776, 0.804)
var rim_strength := 0.9
## What was last applied (tests read these).
var shown_real := 0
var shown_shadows := 0
var shown_occluders := 0
var normals_on := false
var modulate_now := Color.WHITE
## Dusk C-weather-fx: true while weather_fx.gd shows its lightning flash light,
## which takes one of the Full/Simple real-light slots so the pool never goes
## over its cap (one small switch, set by weather_fx.gd; the flash itself is
## weather_fx.gd's own short-lived PointLight2D).
var lightning := false
## Auto fallback clock (seconds).
var auto_t := 0.0
var _win_t := 0.0
var _win_n := 0
var _since_step := 1e9
var _item_scan_t := -10.0
var _occ_key := ""
var _occ_view := Rect2()
var _item_canvas := RID()


func setup(p_day_night: Node) -> void:
	day_night = p_day_night
	main = day_night.main
	name = "NightLights"
	cfg = day_night.cfg.get("lights_pass", {})
	# CanvasModulate must sit straight on the world (main / the viewport): nested
	# under a Node2D it is not picked up by the canvas (CanvasModulate parent check).
	world_modulate = CanvasModulate.new()
	world_modulate.name = "LightModulate"
	world_modulate.color = Color.WHITE
	main.add_child(world_modulate)
	light_tex = _make_light_tex(64)
	for i in POOL_MAX:
		var l := PointLight2D.new()
		l.name = "Light%d" % i
		l.texture = light_tex
		l.color = Color(0.894, 0.62, 0.176)
		l.energy = 0.0
		l.height = 24.0
		l.visible = false
		l.enabled = false
		l.shadow_enabled = false
		l.shadow_filter = Light2D.SHADOW_FILTER_NONE
		l.shadow_color = Color(0, 0, 0, 0.6)
		add_child(l)
		pool.append(l)
	occ_root = Node2D.new()
	occ_root.name = "Occluders"
	add_child(occ_root)
	var omax := int((cfg.get("occluders", {}) as Dictionary).get("max", 96))
	for i in omax:
		var lo := LightOccluder2D.new()
		var op := OccluderPolygon2D.new()
		lo.occluder = op
		lo.sdf_collision = false
		lo.visible = false
		occ_root.add_child(lo)
		occluders.append(lo)
	step_mat = ShaderMaterial.new()
	step_mat.shader = STEP_SHADER
	rim_mat = ShaderMaterial.new()
	rim_mat.shader = RIM_SHADER
	var rc: Dictionary = cfg.get("rim", {})
	rim_strength = float(rc.get("strength", rim_strength))
	var pal := _read_palette(PALETTE)
	if pal.has(str(rc.get("color", ""))):
		# The rim is drawn before the light pass's CanvasModulate darkens the
		# world, so the palette colour is brightened ("boost") to still read as
		# a pale cold rim after it and the night_lit table.
		var c0: Color = pal[str(rc.get("color", ""))]
		var boost := float(rc.get("boost", 1.0))
		rim_color = Color(minf(c0.r * boost, 1.0), minf(c0.g * boost, 1.0), minf(c0.b * boost, 1.0))
	rim_mat.set_shader_parameter("rim_color", rim_color)
	rim_mat.set_shader_parameter("rim", 0.0)
	# Keep this node visible: an invisible CanvasItem hides its PointLight2D
	# children (they would not light anything). The lights hide themselves.
	visible = true


## name -> Color from the Dusk GIMP palette (64 colours).
static func _read_palette(path: String) -> Dictionary:
	var out := {}
	if not FileAccess.file_exists(path):
		return out
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var p := line.strip_edges().replace("\t", " ").split(" ", false)
		if p.size() >= 4 and p[0].is_valid_int() and p[1].is_valid_int() and p[2].is_valid_int():
			out[p[3].strip_edges()] = Color8(int(p[0]), int(p[1]), int(p[2]))
	return out


## A smooth radial light disc, `size` x `size` (white, alpha 1 at the centre to 0 at the rim).
static func _make_light_tex(size: int) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := size / 2.0
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - half, y + 0.5 - half).length() / half
			var a := clampf(1.0 - d, 0.0, 1.0)
			if a > 0.0:
				img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


## The level in force changes ("full" / "simple" / "off"): swap the normal maps
## and the world materials, clear the lights when it goes off. Called every
## frame by day_night (cheap when nothing changed).
func set_level(lv: String, redraw: Callable = Callable()) -> void:
	if lv != "full" and lv != "simple":
		lv = "off"
	if lv == level:
		return
	level = lv
	var want_normals := level == "full" and Look.lights
	if want_normals != normals_on:
		normals_on = want_normals
		Tex.normal_maps = normals_on
		if redraw.is_valid():
			redraw.call()   # cached drawings hold the old textures
		if normals_on and is_inside_tree():
			_scan_items()
	if level == "off":
		_clear_lights()
		_clear_materials()
		_set_rim(0.0)
		_set_modulate(Color.WHITE)
		_occ_key = ""
	else:
		if is_inside_tree():
			_scan_items()


## Each frame while real lights are on: place the chosen lights and occluders
## and set the darkness. `plan` is lights.gd.refresh's result.
func apply(plan: Dictionary, v: Dictionary, view: Rect2) -> void:
	if level == "off" or not Look.lights:
		_set_modulate(Color.WHITE)
		_clear_lights()
		_set_rim(0.0)
		return
	var glow := clampf(float(v.get("glow", 0.0)), 0.0, 1.0)
	_set_modulate(modulate_for(v))
	_set_rim(rim_strength * glow)
	if glow <= 0.0:
		_clear_lights()
		return
	var t: float = float(day_night.time) if day_night != null else 0.0
	if absf(t - _item_scan_t) > 0.5:
		_scan_items()
	var list: Array = plan.get("real", [])
	var n := mini(list.size(), POOL_MAX)
	if lightning:
		n = maxi(n - 1, 0)   # Dusk C-weather-fx: one slot for the flash light (any Lights level)
	var tick := int(plan.get("tick", 0))
	var flick: Array = cfg.get("flicker", [1.0])
	var motion := Look.motion()
	var r_scale := float(cfg.get("real_radius", 1.5))
	var base_energy := float(cfg.get("real_energy", 1.25))
	var half := light_tex.get_width() * 0.5
	var shadows := 0
	for i in POOL_MAX:
		var l: PointLight2D = pool[i]
		if i >= n:
			l.visible = false
			l.enabled = false
			l.shadow_enabled = false
			continue
		var item: Dictionary = list[i]
		var src: Dictionary = item.get("source", {})
		var pos: Vector2 = src.get("pos", Vector2.ZERO)
		l.position = pos
		l.color = src.get("light_color", DuskColours.EMBER3)
		l.texture_scale = maxf(float(src.get("r", 12)) * r_scale, 1.0) / half
		var e := base_energy
		if bool(src.get("fire", false)) and motion and not flick.is_empty():
			e *= float(flick[absi(hash(int(src.get("seed", 0)) + tick * 7919)) % flick.size()])
		l.energy = e * glow
		var sh := bool(item.get("shadow", false)) and level == "full" and shadow_cap(level) > 0
		l.shadow_enabled = sh
		if sh:
			shadows += 1
		l.visible = true
		l.enabled = true
	shown_real = n
	shown_shadows = shadows
	if shadows > 0:
		_rebuild_occluders(view)
	else:
		_disable_occluders()


## Dusk C-weather-fx: the lightning flash light takes one real-light slot while
## it shows (weather_fx.gd calls this and owns the flash light itself).
func set_lightning(on: bool) -> void:
	lightning = on


## The world darkening at a phase (data "modulate": one [r, g, b] per phase,
## blended by the phase values' phase_a / phase_b / mix like the tint).
func modulate_for(v: Dictionary) -> Color:
	var m: Dictionary = cfg.get("modulate", {})
	var pa := str(v.get("phase_a", "day"))
	var pb := str(v.get("phase_b", pa))
	var a: Array = m.get(pa, [1.0, 1.0, 1.0])
	var b: Array = m.get(pb, a)
	var k := float(v.get("mix", 0.0))
	return Color(lerpf(float(a[0]), float(b[0]), k), lerpf(float(a[1]), float(b[1]), k),
		lerpf(float(a[2]), float(b[2]), k))


func shadow_cap(lv: String) -> int:
	if lv != "full" and lv != "simple":
		return 0
	return int((cfg.get("max_shadows", {}) as Dictionary).get(lv, 0))


func _set_modulate(c: Color) -> void:
	if modulate_now == c and world_modulate != null and world_modulate.color == c:
		return
	modulate_now = c
	if world_modulate != null:
		world_modulate.color = c


func _set_rim(v: float) -> void:
	if rim_mat != null and not is_equal_approx(float(rim_mat.get_shader_parameter("rim")), v):
		rim_mat.set_shader_parameter("rim", v)


func _clear_lights() -> void:
	if shown_real == 0 and shown_shadows == 0 and shown_occluders == 0:
		return
	for l in pool:
		if l.visible or l.enabled:
			l.visible = false
			l.enabled = false
		l.shadow_enabled = false
	shown_real = 0
	shown_shadows = 0
	_disable_occluders()


func _disable_occluders() -> void:
	if shown_occluders == 0:
		return
	for o in occluders:
		if o.visible:
			o.visible = false
	shown_occluders = 0


func _clear_materials() -> void:
	for ci in step_items:
		if is_instance_valid(ci) and ci.material == step_mat:
			ci.material = null
	for ci in rim_items:
		if is_instance_valid(ci) and ci.material == rim_mat:
			ci.material = null
	step_items.clear()
	rim_items.clear()


## Find the world canvas CanvasItems: the stepped light() material on the ones
## with no material of their own, the rim shader on the unit drawers. Run when
## the level changes and at most twice a second at night (tree chunks appear
## lazily as the camera moves).
func _scan_items() -> void:
	_item_scan_t = float(day_night.time) if day_night != null else 0.0
	if main == null or not is_instance_valid(main) or not is_inside_tree():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var world_canvas: RID = vp.find_world_2d().canvas
	var rim_nodes := _rim_nodes()
	# The ambience's own canvases (the tree chunks and the terrain chunks) keep
	# their materials to themselves (ambience.gd sets / clears them; Ambience
	# off must leave them with no material at all): not touched here. The engine's
	# default 2D light still lights them.
	var skip: Array = []
	var town = main.get("town")
	if town != null and town.get("trees") != null:
		skip.append(town.trees)
	var v0 = main.get("view")
	if v0 != null and v0.get("terrain") != null:
		skip.append(v0.terrain)
	var stack: Array = [main]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Control or skip.has(n):
			continue
		if n is CanvasItem:
			var ci := n as CanvasItem
			if ci == self or is_ancestor_of(ci) or ci is Light2D or ci is LightOccluder2D:
				stack.append_array(n.get_children())
				continue
			if ci.get_canvas() == world_canvas:
				if rim_nodes.has(ci):
					if ci.material != rim_mat:
						ci.material = rim_mat
						if not rim_items.has(ci):
							rim_items.append(ci)
				elif ci.material == null and not step_items.has(ci):
					ci.material = step_mat
					step_items.append(ci)
		stack.append_array(n.get_children())


## The CanvasItems that draw units (they get the 1 px rim at night): the
## town's army and the village's walkers and carriers.
func _rim_nodes() -> Array:
	var out: Array = []
	if main == null:
		return out
	var a = main.get("army")
	if a is CanvasItem:
		out.append(a)
	var v = main.get("view")
	if v is CanvasItem:
		for k in ["walkers", "carriers"]:
			var w = v.get(k)
			if w is CanvasItem:
				out.append(w)
	return out


## Pooled LightOccluder2D footprints from buildings, grown trees and rocks
## near the view, nearest the centre first, capped (data "occluders" max).
func _rebuild_occluders(view: Rect2) -> void:
	if main == null or not is_instance_valid(main):
		return
	var model = main.get("model")
	if model == null:
		return
	var margin := float((cfg.get("occluders", {}) as Dictionary).get("margin", 24))
	var town = main.get("town")
	var trees = town.get("trees") if town != null else null
	var trev: int = trees.revision if trees != null else -1
	var rev: int = model.buildings_revision if model.get("buildings_revision") != null else 0
	var key := "%d|%d" % [rev, trev]
	if key == _occ_key and absf(view.position.x - _occ_view.position.x) <= 8.0 \
			and absf(view.position.y - _occ_view.position.y) <= 8.0 and view.size == _occ_view.size:
		return
	var reach := view.grow(margin)
	var centre := view.get_center()
	var found: Array = []
	var all: Dictionary = model.buildings_view()
	for id in all:
		var b: Dictionary = all[id]
		if str(b.get("type", "")) == "site":
			continue
		var o := Vector2(b.origin) * 16.0
		var s := Vector2(b.size) * 16.0
		if not reach.intersects(Rect2(o, s)):
			continue
		found.append([o + s * 0.65, PackedVector2Array([o + Vector2(2, s.y * 0.4), o + Vector2(s.x - 2, s.y * 0.4),
			o + Vector2(s.x - 2, s.y - 1), o + Vector2(2, s.y - 1)])])
	if trees != null:
		for t in trees.trees:
			if str(t.get("state", "")) != "grown":
				continue
			var o := Vector2(t.tile) * 16.0
			var c := o + Vector2(8, 12)
			if not reach.has_point(c):
				continue
			found.append([c, PackedVector2Array([o + Vector2(6, 10), o + Vector2(10, 10),
				o + Vector2(10, 15), o + Vector2(6, 15)])])
	var mo = town.get("map_objects") if town != null else null
	if mo != null and mo.get("objects") != null:
		for ob in mo.objects:
			if ob.get("broken", false) or str(ob.get("type", "")) != "rock":
				continue
			var o := Vector2(ob.tile) * 16.0
			var c := o + Vector2(8, 11)
			if not reach.has_point(c):
				continue
			found.append([c, PackedVector2Array([o + Vector2(3, 7), o + Vector2(13, 7),
				o + Vector2(13, 15), o + Vector2(3, 15)])])
	found.sort_custom(func(a, b): return (a[0] as Vector2).distance_squared_to(centre) < (b[0] as Vector2).distance_squared_to(centre))
	_occ_key = key
	_occ_view = view
	var n := mini(found.size(), occluders.size())
	for i in occluders.size():
		var lo: LightOccluder2D = occluders[i]
		if i >= n:
			lo.visible = false
			continue
		var op: OccluderPolygon2D = lo.occluder
		op.polygon = found[i][1]
		lo.visible = true
	shown_occluders = n


# --- Auto fallback (K15) -------------------------------------------------------

## Forget the auto clock (tests, a changed setting).
func reset_auto() -> void:
	auto_t = 0.0
	_win_t = 0.0
	_win_n = 0
	_since_step = 1e9


## Feed one frame's real time (`dt` seconds). While the setting is Auto and
## the level is not Off: 8 s warm-up, then the mean frame time of every 4 s
## window; above 25 ms step the session down one level, at most once per 10 s.
## Returns the new level when it stepped ("" otherwise). Never steps up.
func auto_tick(dt: float) -> String:
	if day_night != null and not day_night.enabled:
		return ""
	if Look.lights_level != "auto" or Look.lights_now == "off":
		return ""
	var a: Dictionary = cfg.get("auto", {})
	var warmup := float(a.get("warmup", 8.0))
	var window := float(a.get("window", 4.0))
	var thresh := float(a.get("threshold_ms", 25.0))
	var gap := float(a.get("min_interval", 10.0))
	if dt <= 0.0:
		return ""
	auto_t += dt
	_since_step += dt
	if auto_t < warmup:
		return ""
	_win_t += dt
	_win_n += 1
	if _win_t < window:
		return ""
	var mean_ms := _win_t / maxf(float(_win_n), 1.0) * 1000.0
	_win_t = 0.0
	_win_n = 0
	if mean_ms > thresh and _since_step >= gap:
		var lv := Look.step_down()
		if lv != "":
			_since_step = 0.0
			auto_t = 0.0   # a fresh warm-up before the next window
			return lv
	return ""
