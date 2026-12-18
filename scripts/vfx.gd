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
##   melee hit      4 light sparks thrown along the hit       (army.struck)
##   arrow hit      2 dust pixels where it stuck             (army.struck, ranged)
##   unit died      6 dust / dark-red pixels                 (army.unit_died)
##   ranked up      a ring of 10 light pixels around it      (army.gd, emit_level)
##   building fell  8 colour chunks + 8 dust pixels          (model.building_removed)
##   a producer     2 wood / stone / grain chips             (this layer's clock)
##   cave cleared   a ring of 16 gold sparks at the cave     (caves.cave_cleared)
##   a raid arrives a red flash on the minimap's edge        (raids.raid_started)
##   every arrow    a 3 px fading trail behind it            (army.projectiles)
##
## Sounds and their timing stay in impacts.gd. Screen shake obeys both
## `settings.screen_shake` and `Look.reduce_motion` (impacts.gd). With
## Look.effects false nothing is emitted and nothing is drawn: the world looks
## exactly as it did before this layer, sounds and all, and the layer costs
## nothing. Nothing here is saved.

const MAX_PARTS := 120           ## the pool: at most this many live particles
const TILE := 16
## Seconds between two passes of the producer clock (one pass = up to
## HARVEST_PER_TICK puffs, so a big city never floods the pool).
const HARVEST_EVERY := 0.8
const HARVEST_PER_TICK := 6
## The arrow's trail: TRAIL_DOTS 2 px dots, one per TRAIL_STEP pixels behind it.
const TRAIL_DOTS := 3
const TRAIL_STEP := 3.0
const TRAIL_COL := DuskColours.WHITE     ## palette white
const TRAIL_ALPHA := [0.55, 0.32, 0.16]
const C_SPARK := DuskColours.GOLD3       ## gold3
const C_SPARK_HOT := DuskColours.WHITE   ## white
const C_GOLD := DuskColours.GOLD2        ## gold2
const C_DUST := DuskColours.BROWN4        ## brown4
const C_BLOOD := DuskColours.RED1       ## red1 (a few dark pixels, never gore)
const C_WOOD := DuskColours.BROWN3        ## brown3
const C_STONE := DuskColours.GREY3       ## grey3
const C_FOOD := DuskColours.GOLD2        ## gold2: grain

var main: Node
var model: GridModel
var army: Node2D
var economy: Economy
var catalog: BuildingCatalog
var camera: Camera2D
var minimap: Control = null      ## minimap.gd: the raid edge flash goes there

## The fixed pool. A slot with `life` 0 is free. `box` is the rect it draws.
var parts: Array[Dictionary] = []
var head := 0                    ## the slot the next particle takes
var live := 0                    ## slots with age < life
## Particles the last _draw() put on screen (tests: the cull).
var drawn := 0
var _harvest_t := 0.0
var _harvest_i := 0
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
	if p_main.hud != null:
		minimap = p_main.hud.minimap
	_rng.randomize()
	parts.clear()
	for i in MAX_PARTS:
		parts.append(_blank())
	if army != null:
		army.vfx = self          # the rank-up glow (army.gd _grant_xp)
		army.struck.connect(_on_struck)
		army.unit_died.connect(_on_unit_died)
	if model != null:
		model.building_removed.connect(_on_building_removed)
	if p_main.caves != null:
		p_main.caves.cave_cleared.connect(_on_cave_cleared)
	if p_main.raids != null:
		p_main.raids.raid_started.connect(_on_raid_started)


func _blank() -> Dictionary:
	return {"age": 0.0, "life": 0.0, "pos": Vector2.ZERO, "vel": Vector2.ZERO,
		"grav": 0.0, "box": Vector2.ONE, "col": DuskColours.WHITE, "chunk": false}


# --- Emitters -------------------------------------------------------------------

## A melee hit (army.struck): four 1-2 px sparks thrown along `dir`, the brightest
## first. Bigger than impacts.gd's 3-frame spark sprite on purpose (D2).
func emit_hit(at: Vector2, dir: Vector2, ranged := false) -> void:
	if not Look.effects:
		return
	var n := dir.normalized() if dir != Vector2.ZERO else Vector2(1, 0)
	if ranged:
		for i in 2:
			_spawn(at, n * -6.0 + Vector2(_rng.randf_range(-10, 10), _rng.randf_range(-14, -4)),
				40.0, Vector2.ONE, C_DUST, 0.28)
		return
	for i in 4:
		var v := (n * _rng.randf_range(20.0, 46.0)).rotated(_rng.randf_range(-0.7, 0.7))
		var box := Vector2.ONE if i % 2 == 1 else Vector2(2, 2)
		_spawn(at, v, 60.0, box, C_SPARK_HOT if i == 0 else C_SPARK, _rng.randf_range(0.16, 0.3))


## The wolf reached a new level: a golden ring of `8 + 2 x level` sparks.
func emit_wolf_level(at: Vector2, level: int) -> void:
	if not Look.effects:
		return
	var n := 8 + 2 * clampi(level, 1, 8)
	for i in n:
		var a := TAU * float(i) / float(n)
		var d := Vector2(cos(a), sin(a) * 0.6)
		_spawn(at + Vector2(0, -4) + d * 5.0, d * (30.0 + 4.0 * float(level)), 0.0,
			Vector2(2, 2) if i % 2 == 0 else Vector2.ONE, C_GOLD if i % 3 else C_SPARK_HOT,
			0.5 + 0.05 * float(level))


## The wolf's bite landed (wolf.gd on_dealt): a sharp flash of fang sparks at the
## wound, thrown along `dir`.
func emit_bite(at: Vector2, dir: Vector2) -> void:
	if not Look.effects:
		return
	var n := dir.normalized() if dir != Vector2.ZERO else Vector2(1, 0)
	for i in 5:
		var v := (n * _rng.randf_range(26.0, 58.0)).rotated(_rng.randf_range(-1.0, 1.0))
		_spawn(at + Vector2(_rng.randf_range(-2, 2), _rng.randf_range(-2, 2)), v, 70.0,
			Vector2(2, 2) if i < 2 else Vector2.ONE, C_SPARK_HOT if i < 2 else C_SPARK,
			_rng.randf_range(0.18, 0.32))


## A unit died: a few dust pixels (player) or dark-red ones (enemy), rising and
## falling apart. Small on purpose: this is information, not gore.
func emit_death(at: Vector2, side := "player") -> void:
	if not Look.effects:
		return
	var col := C_DUST if side == "player" else C_BLOOD
	for i in 6:
		_spawn(at + Vector2(_rng.randf_range(-3, 3), _rng.randf_range(-2, 2)),
			Vector2(_rng.randf_range(-18, 18), _rng.randf_range(-26, -6)), 90.0,
			Vector2.ONE if i % 3 == 2 else Vector2(2, 2), col, _rng.randf_range(0.35, 0.6))


## A soldier ranked up: a brief ring of light pixels spreading out around it.
func emit_level(u: Dictionary) -> void:
	if not Look.effects or u.is_empty():
		return
	var at: Vector2 = Vector2(u.pos) - Vector2(0, 5)
	var n := 10
	for i in n:
		var a := TAU * float(i) / float(n)
		var d := Vector2(cos(a), sin(a) * 0.6)   # a flatter ring on the ground plane
		_spawn(at + d * 4.0, d * 26.0, 0.0, Vector2(2, 2) if i % 2 == 0 else Vector2.ONE,
			C_SPARK, 0.45)


## A building fell (destroyed, not demolished): debris in its own colours, falling
## with a little gravity, under a small dust cloud.
func emit_debris(r: Rect2, type_id := "") -> void:
	if not Look.effects or r.size == Vector2.ZERO:
		return
	var base := _building_color(type_id)
	var dark := base.darkened(0.35)
	for i in 8:
		var at := Vector2(r.position.x + _rng.randf_range(2.0, maxf(r.size.x - 2.0, 3.0)),
			r.position.y + _rng.randf_range(2.0, maxf(r.size.y * 0.7, 3.0)))
		_spawn(at, Vector2(_rng.randf_range(-26, 26), _rng.randf_range(-40, -14)), 150.0,
			Vector2(_rng.randi_range(3, 4), _rng.randi_range(2, 3)), dark if i % 2 == 0 else base,
			_rng.randf_range(0.5, 0.9), true)
	for i in 8:
		var at := Vector2(r.get_center().x + _rng.randf_range(-r.size.x / 2.0, r.size.x / 2.0),
			r.end.y - _rng.randf_range(2.0, maxf(r.size.y, 3.0)))
		_spawn(at, Vector2(_rng.randf_range(-12, 12), _rng.randf_range(-16, -4)), 30.0,
			Vector2(2, 2), C_DUST, _rng.randf_range(0.5, 0.9))


## A cave was cleared: a ring of gold sparks bursting out of it.
func emit_cave_burst(at: Vector2) -> void:
	if not Look.effects:
		return
	for i in 16:
		var a := TAU * float(i) / 16.0
		var d := Vector2(cos(a), sin(a) * 0.6)
		_spawn(at + Vector2(0, -6), d * _rng.randf_range(60, 110), 30.0, Vector2(2, 2),
			C_GOLD if i % 3 != 0 else C_SPARK, _rng.randf_range(0.45, 0.75))


## A producer worked: wood chips at a woodcutter, stone chips at a quarry, grain
## at a farm. Returns how many particles it made (tests).
func emit_harvest(at: Vector2, res: String) -> int:
	if not Look.effects:
		return 0
	var col := _chip_color(res)
	for i in 2:
		_spawn(at, Vector2(_rng.randf_range(-8, 8), _rng.randf_range(-26, -14)), 70.0,
			Vector2.ONE if i == 1 else Vector2(2, 2), col, _rng.randf_range(0.3, 0.45))
	return 2


# --- The producer clock ------------------------------------------------------------

## One pass of the harvest clock: every HARVEST_EVERY seconds, up to
## HARVEST_PER_TICK working producers make their chips, rotating so every one of
## them gets a turn however big the city is. Read-only: the economy's rules do
## not change. Returns the number of particles made.
func harvest(delta: float) -> int:
	if not Look.effects or economy == null or model == null or catalog == null:
		return 0
	_harvest_t += delta
	if _harvest_t < HARVEST_EVERY:
		return 0
	_harvest_t = 0.0
	var out := 0
	var all: Dictionary = model.buildings_view()
	var working: Array = []
	for id in all:
		var info: Dictionary = all[id]
		var type: Dictionary = catalog.get_type(str(info.get("type", "")))
		var produces: Dictionary = type.get("produces", {})
		if produces.is_empty() or not economy.is_working(int(id)):
			continue
		working.append([info, str(produces.keys()[0])])
	if working.is_empty():
		return 0
	for k in mini(HARVEST_PER_TICK, working.size()):
		var w: Array = working[(_harvest_i + k) % working.size()]
		var info: Dictionary = w[0]
		var r := Rect2(Vector2(info.origin * TILE), Vector2(info.size * TILE))
		var at := Vector2(r.get_center().x + _rng.randf_range(-r.size.x * 0.35, r.size.x * 0.35),
			r.end.y - 9.0)
		out += emit_harvest(at, str(w[1]))
	_harvest_i = (_harvest_i + HARVEST_PER_TICK) % working.size()
	return out


# --- Events -----------------------------------------------------------------------

func _on_struck(t: Dictionary, _src: Dictionary, ranged: bool, dir: Vector2) -> void:
	if t.is_empty():
		return
	emit_hit(Vector2(t.pos) + Vector2(0, -4), dir, ranged)


func _on_unit_died(u: Dictionary) -> void:
	emit_death(Vector2(u.pos) + Vector2(0, -4), str(u.side))


func _on_building_removed(_id: int, info: Dictionary) -> void:
	if not info.get("destroyed", false):
		return   # a demolish keeps impacts.gd's dust; debris is for a fall
	emit_debris(Rect2(Vector2(info.origin * TILE), Vector2(info.size * TILE)),
		str(info.get("type", "")))


func _on_cave_cleared(c: Dictionary, _paid: Dictionary) -> void:
	if not c.is_empty():
		emit_cave_burst(Vector2(c.center) * TILE)


## A raid party arrived: the minimap flashes a red edge on the side it came from
## (raids.gd writes each raider's "raid_side": 0 N, 1 E, 2 S, 3 W).
func _on_raid_started(_cave: Dictionary, units: Array) -> void:
	if not Look.effects or minimap == null:
		return
	var sides := {}
	for u in units:
		if u.has("raid_side"):
			sides[int(u.raid_side)] = true
	if not sides.is_empty():
		minimap.flash_raid(sides.keys())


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


## Particle count of a resource's chips (palette colours, never test-only).
func _chip_color(res: String) -> Color:
	match res:
		"wood":
			return C_WOOD
		"stone":
			return C_STONE
		"food":
			return C_FOOD
		"gold":
			return C_GOLD
	return C_DUST


func _building_color(type_id: String) -> Color:
	var t: Dictionary = catalog.get_type(type_id) if catalog != null else {}
	var c = t.get("color", null)
	if c is Color:
		return c
	var h := str(c) if c != null else ""
	return Color(h) if h != "" else C_DUST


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
	if Look.effects:
		harvest(dt)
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
