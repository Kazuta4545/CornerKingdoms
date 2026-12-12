extends Node
## Wind and a living floor (ALIVE stage 4). Looks only: no rule, timer or number
## anywhere reads it. Numbers in data/ambience.json.
##
## - The morning breeze. The day phase of the day / night cycle (0-360 s) is
##   7 a.m. to 7 p.m. at 30 s an hour, so 8 a.m. is 30 s into the day. For
##   `breeze.seconds` from then, about ten leaves (snow on the tundra, embers
##   on the volcanic map) drift across the view from one side, in whole
##   pixels, under the units (the Air node sits right before the army). The
##   breeze reads the day / night clock while that look runs, else its own
##   timer (Settings > Day and night off still has mornings).
## - Trees sway all the time, a little more in the breeze: a vertex shader on
##   every tree chunk (assets/shaders/tree_sway.gdshader) moves each sprite's
##   top by whole pixels, the trunk base fixed, a phase per tree.
## - A floor per biome. Meadow: grass tufts on about 1 tile in 12 that bend as
##   the breeze's waves cross the map. Tundra: one ice tile glints at a time.
##   Volcanic: the lava and the glowing cracks pulse one palette step
##   (assets/shaders/lava_pulse.gdshader on the ground chunks and lava layers).
##   Tufts and glints are drawn by 16 x 16-tile chunks under terrain_view (so
##   under every building and culled off screen like the ground).
##
## Its time moves only in _process with the scaled delta, so it stops while
## paused, follows Engine.time_scale and freezes with grid_view.animate = false
## (`shown`, the clock the picture shows, freezes with it).
##
## On / off: ON in the real game (the `forced` / on() pattern of day_night.gd:
## OFF in every `-s` script unless forced = 1) times Settings > Ambience
## (display/ambience, ON by default). Off = no material, no particle, no floor:
## the world exactly as before this stage.

const DATA_PATH := "res://data/ambience.json"
const SWAY_SHADER := preload("res://assets/shaders/tree_sway.gdshader")
const PULSE_SHADER := preload("res://assets/shaders/lava_pulse.gdshader")
const Tex := preload("res://scripts/tex_cache.gd")
const FX_DIR := "res://assets/sprites/fx/"
const TERRAIN_DIR := "res://assets/sprites/terrain/"
const TILE := 16
const CHUNK := 16      ## floor chunk side in tiles (the ground's own chunk size)

## -1 = automatic (see on()), 0 = off, 1 = on.
static var forced := -1


static func on() -> bool:
	if forced >= 0:
		return forced == 1
	var loop := Engine.get_main_loop()
	return loop == null or loop.get_script() == null


## The breeze's particles, in world pixels inside the view.
class Air extends Node2D:
	var amb: Node

	func _draw() -> void:
		amb.draw_air(self)


## The tufts and ice glints of one 16 x 16-tile piece of the map.
class FloorChunk extends Node2D:
	var amb: Node
	var rect := Rect2i()
	var tufts: Array[Vector2i] = []
	var ice: Array[Vector2i] = []

	func _draw() -> void:
		amb.draw_floor(self)


var main: Node
var cfg: Dictionary = {}
var enabled := false
var built := false
var time := 0.0          ## seconds the ambience has run (sway, pulse, glints)
var own_clock := 0.0     ## its own day clock while the day / night look is off
var shown := 0.0         ## the clock the picture shows (frozen with animate = false)
var biome := ""          ## "" = meadow
var air: Air = null
var floor_root: Node2D = null
var floor_chunks := {}   ## Vector2i key -> FloorChunk
var sway_material: ShaderMaterial = null
var pulse_material: ShaderMaterial = null
var _tufts: Array[Vector2i] = []
var _ice: Array[Vector2i] = []
var _floor_step := -1
var _air_live := false
var _glint_key := ""


## Made by main._ready() after the day / night node.
func setup(p_main: Node) -> void:
	main = p_main
	name = "Ambience"
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not (d is Dictionary):
		push_error("ambience: could not read %s" % DATA_PATH)
		return
	cfg = d
	var terrain = main.view.terrain if main.get("view") != null else null
	biome = str(terrain.biome) if terrain != null else ""
	if not on():
		return   # a -s script: off, nothing is added
	_build()
	var want := true
	if main.get("settings") != null:
		want = bool(main.settings.ambience)
	set_enabled(want)


func _build() -> void:
	sway_material = ShaderMaterial.new()
	sway_material.shader = SWAY_SHADER
	if biome == "volcanic":
		pulse_material = ShaderMaterial.new()
		pulse_material.shader = PULSE_SHADER
	air = Air.new()
	air.name = "AmbienceAir"
	air.amb = self
	var army: Node = main.army
	army.get_parent().add_child(air)
	army.get_parent().move_child(air, army.get_index())   # under the units
	floor_root = Node2D.new()
	floor_root.name = "AmbienceFloor"
	main.view.terrain.add_child(floor_root)   # over the ground, under the buildings
	main.view.ambience = self   # stage 5: the building loops read cfg.loops and enabled
	_make_floor()
	main.model.bounds_changed.connect(_on_grown)
	main.model.terrain_changed.connect(_recheck)
	main.model.terrain_changed_many.connect(func(cells: Array):
		for c in cells:
			_recheck(c))
	built = true


## Settings > Ambience and the real game's start.
func set_enabled(on_now: bool) -> void:
	enabled = on_now and built
	if not built:
		return
	air.visible = enabled
	floor_root.visible = enabled
	var trees = main.town.trees if main.get("town") != null else null
	if trees != null:
		trees.set_chunk_material(sway_material if enabled else null)
	if pulse_material != null:
		main.view.terrain.set_chunk_material(pulse_material if enabled else null)
	main.view.queue_redraw()   # the building loops come or go
	if enabled:
		shown = clock()
		_refresh(true)


func _process(delta: float) -> void:
	if not enabled:
		return
	if main.view != null and not main.view.animate:
		return   # frozen: tests and shots
	time += delta
	if not _dn_on():
		own_clock = fposmod(own_clock + delta, cycle())
	shown = clock()
	_refresh(false)


# --- The clock ------------------------------------------------------------------

func cycle() -> float:
	return float(cfg.get("clock", {}).get("cycle", 600))


func _dn_on() -> bool:
	var dn = main.get("day_night") if main != null else null
	return dn != null and dn.enabled


## The day clock the breeze follows: the day / night look's while it runs, else
## the ambience's own.
func clock() -> float:
	return float(main.day_night.time) if _dn_on() else own_clock


## Puts the clock at `c` seconds into the cycle (tests, shots, the perf probe):
## the day / night clock while that look runs, else the ambience's own.
func set_clock(c: float) -> void:
	c = fposmod(c, cycle())
	if _dn_on():
		main.day_night.load_time(c)
	else:
		own_clock = c
	shown = c
	_refresh(true)


## Seconds into the cycle the breeze starts: (8 - 7) x 30 = 30.
func breeze_start() -> float:
	var c: Dictionary = cfg.get("clock", {})
	var b: Dictionary = cfg.get("breeze", {})
	return (float(b.get("hour", 8)) - float(c.get("day_start_hour", 7))) * float(c.get("seconds_per_hour", 30))


func breeze_seconds() -> float:
	return float(cfg.get("breeze", {}).get("seconds", 24))


## Seconds into the breeze at the shown clock; -1 outside it.
func breeze_t() -> float:
	var x := fposmod(shown - breeze_start(), cycle())
	return x if x < breeze_seconds() else -1.0


func in_breeze() -> bool:
	return enabled and breeze_t() >= 0.0


## 0..1: the breeze rising over its first ramp_s seconds and falling over its last.
func breeze_strength(bt: float) -> float:
	if bt < 0.0:
		return 0.0
	var ramp := maxf(float(cfg.get("breeze", {}).get("ramp_s", 3)), 0.01)
	return clampf(bt / ramp, 0.0, 1.0) * clampf((breeze_seconds() - bt) / ramp, 0.0, 1.0)


# --- The breeze's particles -------------------------------------------------------

## "leaf", "snow" or "ember", by the map's biome.
func biome_kind() -> String:
	var p: Dictionary = cfg.get("particles", {})
	return str(p.get(biome if biome != "" else "meadow", "leaf"))


## The world the camera shows (above the toolbar), in world pixels.
func view_rect() -> Rect2:
	var cam = main.camera
	return Rect2(Vector2(cam.cam), cam.visible_world())


## A fixed random number in 0..1 for particle `i`, slot `k`.
static func _rand(i: int, k: int) -> float:
	return float(absi(hash(Vector2i(i * 131 + 17, k * 71 + 5))) % 10007) / 10007.0


## The particles in the air now: [{id, kind, frame, at}], at most max_particles,
## each crossing the view once from the breeze's side, `at` in whole pixels.
## Empty outside the breeze and while off.
func particles_now() -> Array:
	var out: Array = []
	if not enabled:
		return out
	var bt := breeze_t()
	if bt < 0.0:
		return out
	var kind := biome_kind()
	var k: Dictionary = cfg.get("particles", {}).get(kind, {})
	var b: Dictionary = cfg.get("breeze", {})
	var n := int(b.get("max_particles", 10))
	var enter := float(b.get("enter_s", 7))
	var west := str(b.get("from", "west")) == "west"
	var cross: Array = k.get("cross_s", [12, 16])
	var drift := float(k.get("drift_px_s", 0.0))
	var wob := float(k.get("wobble_px", 0.0))
	var wob_s := maxf(float(k.get("wobble_s", 2.0)), 0.1)
	var frames := maxi(int(k.get("frames", 1)), 1)
	var frame_s := maxf(float(k.get("frame_s", 0.5)), 0.05)
	var r := view_rect()
	for i in n:
		var delay := enter * (float(i) + _rand(i, 1)) / float(n)
		var dur := lerpf(float(cross[0]), float(cross[1]), _rand(i, 2))
		var age := bt - delay
		var p := age / dur
		if p < 0.0 or p > 1.0:
			continue
		var fx := p if west else 1.0 - p
		var x := r.position.x - 4.0 + (r.size.x + 8.0) * fx
		# Start where the whole drift stays inside the view.
		var fall := drift * dur
		var lo := 6.0 + maxf(-fall, 0.0) + wob
		var hi := r.size.y - 6.0 - maxf(fall, 0.0) - wob
		var y0 := lerpf(lo, maxf(hi, lo), _rand(i, 3))
		var y := y0 + drift * age + wob * sin(TAU * age / wob_s + _rand(i, 4) * TAU)
		y = r.position.y + clampf(y, 2.0, r.size.y - 4.0)
		var f := int(floor((age + _rand(i, 5) * 2.0) / frame_s)) % frames
		out.append({"id": i, "kind": kind, "frame": f, "at": Vector2(x, y).round()})
	return out


## Frame by frame, so each frame's texture is one draw batch (a texture switch
## per particle would cost a draw call each).
func draw_air(ci: CanvasItem) -> void:
	var now := particles_now()
	if now.is_empty():
		return
	var frames := maxi(int(cfg.get("particles", {}).get(str(now[0].kind), {}).get("frames", 1)), 1)
	for f in frames:
		var tex := Tex.tex(FX_DIR + "%s_%d.png" % [now[0].kind, f])
		if tex == null:
			continue
		for p in now:
			if int(p.frame) == f:
				ci.draw_texture(tex, p.at)


# --- The floor --------------------------------------------------------------------

## Meadow tiles with a grass tuft (tests).
func tuft_tiles() -> Array[Vector2i]:
	return _tufts.duplicate()


func _has_tuft(c: Vector2i) -> bool:
	var every := maxi(int(cfg.get("tufts", {}).get("every", 12)), 1)
	return biome == "" and main.model.terrain_at(c) == "" and absi(hash(Vector2i(c.x * 31 + 7, c.y * 17 + 3))) % every == 0


func _has_ice(c: Vector2i) -> bool:
	return biome == "tundra" and main.model.terrain_at(c) == "water"


static func _key(c: Vector2i) -> Vector2i:
	return Vector2i(floori(float(c.x) / CHUNK), floori(float(c.y) / CHUNK))


func _chunk(c: Vector2i, make: bool) -> FloorChunk:
	var key := _key(c)
	var ch: FloorChunk = floor_chunks.get(key)
	if ch == null and make:
		ch = FloorChunk.new()
		ch.amb = self
		ch.rect = Rect2i(key * CHUNK, Vector2i(CHUNK, CHUNK))
		floor_chunks[key] = ch
		floor_root.add_child(ch)
	return ch


## Every tuft and ice tile of the map, chunk by chunk (setup and map growth).
func _make_floor() -> void:
	for ch in floor_chunks.values():
		floor_root.remove_child(ch)
		ch.free()
	floor_chunks.clear()
	_tufts.clear()
	_ice.clear()
	var b: Rect2i = main.model.bounds
	for y in range(b.position.y, b.end.y):
		for x in range(b.position.x, b.end.x):
			_recheck(Vector2i(x, y))


## One tile again (the ground under it changed: a tree planted or felled).
func _recheck(c: Vector2i) -> void:
	if floor_root == null:
		return
	var tuft := _has_tuft(c)
	var ice := _has_ice(c)
	var ch := _chunk(c, tuft or ice)
	if ch == null:
		return
	var changed := false
	if tuft != ch.tufts.has(c):
		changed = true
		if tuft:
			ch.tufts.append(c)
			_tufts.append(c)
		else:
			ch.tufts.erase(c)
			_tufts.erase(c)
	if ice != ch.ice.has(c):
		changed = true
		if ice:
			ch.ice.append(c)
			_ice.append(c)
		else:
			ch.ice.erase(c)
			_ice.erase(c)
	if changed:
		ch.queue_redraw()


func _on_grown(_old: Rect2i, _new: Rect2i) -> void:
	_make_floor()
	main.view.terrain.move_child(floor_root, -1)   # new ground chunks came after it


## 1 while one of the breeze's waves is passing tuft `c` (it bends), else 0.
## A wave starts at the map's west edge every gust_every seconds of the breeze
## and crosses it at gust_px_s; a tuft bends for gust_px behind its front.
func tuft_frame(c: Vector2i) -> int:
	if not enabled:
		return 0
	var bt := breeze_t()
	if bt < 0.0:
		return 0
	var t: Dictionary = cfg.get("tufts", {})
	var gap := maxf(float(t.get("gust_every", 6.0)), 0.5)
	var speed := float(t.get("gust_px_s", 70))
	var w := float(t.get("gust_px", 28))
	var x := float((c.x - main.model.bounds.position.x) * TILE + 8)
	for k in range(floori(bt / gap), -1, -1):
		var behind := (bt - float(k) * gap) * speed - x
		if behind >= w:
			break       # this wave and every older one are past
		if behind >= 0.0:
			return 1
	return 0


## Where tuft `c` stands: an 8 x 6 sprite inside its tile, placed by the tile's hash.
static func _tuft_at(c: Vector2i) -> Vector2:
	var h := absi(hash(c))
	return Vector2(c * TILE) + Vector2(h % 9, (h / 9) % 11)


## The glint showing now: [] or [{tile, frame}] (one ice tile at a time, every
## glint_s seconds of the ambience's time, for glint_life_s).
func glints_now() -> Array:
	if not enabled or _ice.is_empty():
		return []
	var g: Dictionary = cfg.get("glints", {})
	var every := maxf(float(g.get("glint_s", 2.5)), 0.1)
	var life := float(g.get("glint_life_s", 0.5))
	var k := floori(time / every)
	var into := time - float(k) * every
	if into >= life:
		return []
	var tile: Vector2i = _ice[absi(hash(k * 7919 + 13)) % _ice.size()]
	return [{"tile": tile, "frame": 0 if into < life * 0.5 else 1}]


func draw_floor(ch: FloorChunk) -> void:
	if not ch.tufts.is_empty():
		# The standing tufts first, then the bent ones: two draw batches a chunk.
		var bent: Array[Vector2i] = []
		var tex0 := Tex.tex(TERRAIN_DIR + "tuft_0.png")
		for c in ch.tufts:
			if tuft_frame(c) == 1:
				bent.append(c)
			elif tex0 != null:
				ch.draw_texture(tex0, _tuft_at(c))
		var tex1 := Tex.tex(TERRAIN_DIR + "tuft_1.png")
		if tex1 != null:
			for c in bent:
				ch.draw_texture(tex1, _tuft_at(c))
	if not ch.ice.is_empty():
		for g in glints_now():
			if ch.rect.has_point(g.tile):
				var h := absi(hash(g.tile))
				var tex := Tex.tex(FX_DIR + "glint_%d.png" % int(g.frame))
				if tex != null:
					ch.draw_texture(tex, Vector2(g.tile * TILE) + Vector2(3 + h % 9, 3 + (h / 9) % 9))


# --- Per frame ------------------------------------------------------------------

## Push the time onto the shaders, and redraw what the breeze or a glint moved.
func _refresh(force: bool) -> void:
	if not enabled:
		return
	var bt := breeze_t()
	var s: Dictionary = cfg.get("sway", {})
	var amp := float(s.get("amp_px", 1)) + roundf(float(s.get("breeze_px", 1)) * breeze_strength(bt))
	sway_material.set_shader_parameter("t", time)
	sway_material.set_shader_parameter("period", float(s.get("period_s", 4.4)))
	sway_material.set_shader_parameter("amp", amp)
	if pulse_material != null:
		var p: Dictionary = cfg.get("pulse", {})
		pulse_material.set_shader_parameter("t", time)
		pulse_material.set_shader_parameter("period", float(p.get("period_s", 9.0)))
		pulse_material.set_shader_parameter("lit", float(p.get("lit", 0.7)))
		pulse_material.set_shader_parameter("wave", float(p.get("wave", 0.08)))
	var live := bt >= 0.0
	if live or _air_live or force:
		air.queue_redraw()
	_air_live = live
	# Tufts: redrawn at redraw_hz while the waves run, once more when they stop.
	if not _tufts.is_empty():
		var hz := float(cfg.get("tufts", {}).get("redraw_hz", 8))
		var step := floori(bt * hz) if live else -1
		if step != _floor_step or force:
			_floor_step = step
			for ch in floor_chunks.values():
				if not ch.tufts.is_empty():
					ch.queue_redraw()
	# Glints: the chunks of the glint that went and the one that came.
	if not _ice.is_empty():
		var now := glints_now()
		var key := "" if now.is_empty() else "%s:%d" % [now[0].tile, now[0].frame]
		if key != _glint_key or force:
			for ch in floor_chunks.values():
				if not ch.ice.is_empty():
					ch.queue_redraw()
			_glint_key = key
