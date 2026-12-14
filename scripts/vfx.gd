extends Node2D
## Action effects (polish D2): ONE pooled particle layer drawn over the whole
## world. Every spark, chip, debris chunk and glow costs this one Node2D and its
## one `_draw()`, never a node per effect.
##
## The pool is fixed: MAX_PARTS slots in a ring. When it is full the slot that
## was written longest ago (the oldest particle) is reused, so the count never
## grows with the map size or with a big fight. A particle is a plain
## `draw_rect` of 1-2 px (a debris chunk is 3-4 px), all of them in this one
## canvas item, so they batch into a draw call or two. A particle off screen is
## still aged but never drawn: the layer culls to the camera's world rect.
##
## Events (all cosmetic; Settings > Graphics "Effects" = Look.effects):
##   every arrow    a 3 px fading trail behind it            (army.projectiles)
##
## Sounds and their timing stay in impacts.gd. Screen shake obeys both
## `settings.screen_shake` and `Look.reduce_motion` (impacts.gd). With
## Look.effects false nothing is emitted and nothing is drawn: the world looks
## exactly as it did before this layer, sounds and all, and the layer costs
## nothing. Nothing here is saved.

const MAX_PARTS := 120           ## the pool: at most this many live particles
const TILE := 16
## The arrow's trail: TRAIL_DOTS 2 px dots, one per TRAIL_STEP pixels behind it.
const TRAIL_DOTS := 3
const TRAIL_STEP := 3.0
const TRAIL_COL := Color("f4efe2")     ## palette white
const TRAIL_ALPHA := [0.55, 0.32, 0.16]
const C_SPARK := Color("f6e49a")       ## gold3
const C_SPARK_HOT := Color("f4efe2")   ## white
const C_GOLD := Color("e6bf3e")        ## gold2
const C_DUST := Color("cc9b5a")        ## brown4
const C_BLOOD := Color("8a2e30")       ## red1 (a few dark pixels, never gore)
const C_WOOD := Color("a5703c")        ## brown3
const C_STONE := Color("aeaeb0")       ## grey3
const C_FOOD := Color("e6bf3e")        ## gold2: grain

var main: Node
var model: GridModel
var army: Node2D
var economy: Economy
var catalog: BuildingCatalog
var camera: Camera2D

## The fixed pool. A slot with `life` 0 is free. `box` is the rect it draws.
var parts: Array[Dictionary] = []
var head := 0                    ## the slot the next particle takes
var live := 0                    ## slots with age < life
## Particles the last _draw() put on screen (tests: the cull).
var drawn := 0
var _rng := RandomNumberGenerator.new()


## Bind the layer to the city on screen. Called once from main.gd, right after
## the minimap exists (the raid warning needs it).
func setup(p_main: Node) -> void:
	main = p_main
	model = p_main.model
	army = p_main.army
	economy = p_main.economy
	catalog = p_main.catalog
	camera = p_main.camera
	_rng.randomize()
	parts.clear()
	for i in MAX_PARTS:
		parts.append(_blank())


func _blank() -> Dictionary:
	return {"age": 0.0, "life": 0.0, "pos": Vector2.ZERO, "vel": Vector2.ZERO,
		"grav": 0.0, "box": Vector2.ONE, "col": Color.WHITE, "chunk": false}


# --- Emitters -------------------------------------------------------------------

# --- Events -----------------------------------------------------------------------

# --- The pool ---------------------------------------------------------------------

## Take the oldest slot for a new particle (the ring's next one).
func _spawn(pos: Vector2, vel: Vector2, grav: float, box: Vector2, col: Color,
		life: float, chunk := false) -> void:
	var p: Dictionary = parts[head]
	head = (head + 1) % MAX_PARTS
	p.pos = pos
	p.vel = vel
	p.grav = grav
	p.box = box
	p.col = col
	p.life = maxf(life, 0.05)
	p.age = 0.0
	p.chunk = chunk


## Free every particle (tests, and the moment Effects is turned off).
func clear() -> void:
	for p in parts:
		p.life = 0.0
		p.age = 0.0
	live = 0
	drawn = 0


## The camera's world rect, grown by a few pixels so an effect on its very edge
## is not popped in and out.
func camera_rect() -> Rect2:
	if camera == null or not is_instance_valid(camera):
		return Rect2(-64, -64, 8192, 8192)
	var c: Vector2 = Vector2(camera.cam)
	return Rect2(c - Vector2(8, 8), camera.visible_world() + Vector2(16, 16))


## A particle's alpha: 1 when it starts, 0 when its life is over.
func fade_of(p: Dictionary) -> float:
	if float(p.life) <= 0.0:
		return 0.0
	return clampf(1.0 - float(p.age) / float(p.life), 0.0, 1.0)


## How many particles the next _draw() would put on screen (the camera cull).
func visible_count() -> int:
	var v := camera_rect()
	var n := 0
	for p in parts:
		if float(p.life) > 0.0 and v.has_point(Vector2(p.pos)):
			n += 1
	return n


## How many arrow trails the next _draw() would draw (army.projectiles on screen).
func trail_count() -> int:
	if not Look.effects or army == null:
		return 0
	var v := camera_rect()
	var n := 0
	for pr in army.projectiles:
		if v.has_point(Vector2(pr.pos)):
			n += 1
	return n


# --- Tick -------------------------------------------------------------------------

func _process(delta: float) -> void:
	var dt := GameSpeed.real_delta(delta)
	step(dt)


## Advance every particle by `dt` (tests call this directly). Dead slots stop
## costing anything; `live` is the count still on the clock.
func step(delta: float) -> void:
	if not Look.effects:
		if live > 0 or head > 0:
			clear()
		head = 0
		return
	live = 0
	for p in parts:
		if float(p.life) <= 0.0:
			continue
		var age := float(p.age) + delta
		if age >= float(p.life):
			p.life = 0.0
			p.age = 0.0
			continue
		p.age = age
		var v: Vector2 = p.vel
		p.pos = Vector2(p.pos) + v * delta
		if float(p.grav) != 0.0:
			p.vel = v + Vector2(0.0, float(p.grav) * delta)
		live += 1
	queue_redraw()


# --- Draw -------------------------------------------------------------------------

func _draw() -> void:
	drawn = 0
	if not Look.effects:
		return
	var view := camera_rect()
	# Arrow trails, under the sparks: a short fading line behind each arrow.
	if army != null:
		for pr in army.projectiles:
			var at: Vector2 = pr.pos
			if not view.has_point(at):
				continue
			var d: Vector2 = pr.dir
			for k in TRAIL_DOTS:
				var o := at - d * (TRAIL_STEP * float(k + 1))
				draw_rect(Rect2(o.floor(), Vector2(2, 2)),
					Color(TRAIL_COL.r, TRAIL_COL.g, TRAIL_COL.b, float(TRAIL_ALPHA[k])))
	# The pool: one rect per particle, all in this canvas item.
	for p in parts:
		if float(p.life) <= 0.0:
			continue
		var at: Vector2 = p.pos
		if not view.has_point(at):
			continue
		var a := fade_of(p)
		var c: Color = p.col
		draw_rect(Rect2(at.floor(), p.box), Color(c.r, c.g, c.b, a))
		drawn += 1
