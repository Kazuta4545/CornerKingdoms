extends Node2D
## Sound + "punch" for game events. Each handler asks Sfx for the sound and
## starts its visual effect in the same call, so both begin on the same frame.
##
##   arrow fired      arrow_fire
##   melee hit        melee_hit   + hit flash, spark, 1 px knockback
##   arrow hit        arrow_hit   + hit flash, dust, 1 px knockback
##   unit died        soldier_death / enemy_death + death puff, 1 px shake (on screen)
##   wave appears     wave_start
##   cave cleared     cave_cleared (+ coins if a reward was paid) + longer 1 px shake
##   building placed  build       + dust along its base
##   demolished       demolish    + dust over its footprint
##   party trained    trained
##   action blocked   blocked
##
## Everything here is cosmetic. Hit flash and knockback are per-unit draw
## fields (army.gd "flash", "kick", "kick_t"); the shake moves Camera2D.offset
## by whole pixels, never the camera's `cam`/position, and CanvasLayer UI never
## moves. Effects freeze while the game is paused (this node is pausable) and
## while `view.animate` or `army.animate` is false (tests); a frozen game never
## starts a shake. Screen shake can be turned off in Settings.

const Tex := preload("res://scripts/tex_cache.gd")
const TILE := 16
const FX_DIR := "res://assets/sprites/fx/"
## name -> frames, frames per second (sprites from tools/make_sprites.py)
const EFFECTS := {
	"spark": {"frames": 3, "fps": 24.0},
	"hitdust": {"frames": 3, "fps": 20.0},
	"puff": {"frames": 4, "fps": 12.0},
	"builddust": {"frames": 4, "fps": 10.0},
}
const FLASH_FRAMES := 2      ## target drawn white for this many frames
const KICK_TIME := 0.1       ## 1 px knockback lasts this long
const SHAKE_DEATH := 0.1     ## seconds
const SHAKE_CLEAR := 0.3
const SHAKE_STEP := 1.0 / 30.0
const SHAKE_PATTERN: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

var sfx: Node              ## sfx.gd
var army: Node2D           ## army.gd
var model: GridModel
var view: Node2D           ## grid_view.gd (for `animate`)
var camera: Camera2D       ## camera_rig.gd (shake target)
var settings: SettingsStore
var effects: Array[Dictionary] = []   ## {name, at (Vector2i centre), age, fresh}
## true = this world isn't on screen (the other map is being viewed): its
## combat sounds and death shakes are skipped; effects still run (unseen).
var muted := false
## A city off screen (Settlements): no sounds and no shake at all; effects
## still play out (hidden). Separate from `muted` (dungeon view).
var silent := false
## true while a save game is being loaded: rebuilt buildings make no build
## sound or dust.
var loading := false
var shake_left := 0.0
var _shake_age := 0.0


func setup(p_sfx: Node, p_army: Node2D, caves: Node2D, p_model: GridModel, barracks: Barracks,
		p_view: Node2D) -> void:
	model = p_model
	setup_combat(p_sfx, p_army, p_view)
	caves.wave_started.connect(_on_wave_started)
	caves.cave_cleared.connect(_on_cave_cleared)
	model.building_placed.connect(_on_building_placed)
	model.building_removed.connect(_on_building_removed)
	barracks.trained.connect(_on_trained)
	view.action_blocked.connect(_on_blocked)


## Only the combat events (shots, hits, deaths): used by each dungeon world.
func setup_combat(p_sfx: Node, p_army: Node2D, p_view: Node2D) -> void:
	sfx = p_sfx
	army = p_army
	view = p_view
	army.shot.connect(_on_shot)
	army.struck.connect(_on_struck)
	army.unit_died.connect(_on_unit_died)


# --- Events -------------------------------------------------------------------

## Sound for a unit event: its data may name its own ("shot_sound",
## "hit_sound", "death_sound"; dungeon units), else the town default.
func _sound_of(u: Dictionary, field: String, fallback: String) -> String:
	if u.is_empty() or army == null:
		return fallback
	return str(army.def_of(u).get(field, fallback))


func _on_shot(u: Dictionary, _t: Dictionary) -> void:
	if not muted:
		_play(_sound_of(u, "shot_sound", "arrow_fire"), u.pos)


func _on_struck(t: Dictionary, src: Dictionary, ranged: bool, dir: Vector2) -> void:
	var key := "arrow_hit" if ranged else "melee_hit"
	if ranged:
		key = _sound_of(src, "hit_sound", key)
	key = _sound_of(t, "hit_sound", key)
	if not muted:
		_play(key, t.pos)
	var n := dir.normalized()
	t.flash = FLASH_FRAMES
	t.kick = Vector2i(roundi(n.x), roundi(n.y))
	t.kick_t = KICK_TIME
	spawn("hitdust" if ranged else "spark", t.pos + Vector2(0, -3) - n * 2.0)


func _on_unit_died(u: Dictionary) -> void:
	if not muted:
		_play(_sound_of(u, "death_sound", "soldier_death" if u.side == "player" else "enemy_death"), u.pos)
	spawn("puff", u.pos + Vector2(0, -2))
	if not muted and sfx.offscreen_distance(u.pos) <= 0.0:
		shake(SHAKE_DEATH)


func _on_wave_started(c: Dictionary, _wave: int) -> void:
	if not muted:
		_play("wave_start", cave_center(c))


func _on_cave_cleared(c: Dictionary, paid: Dictionary) -> void:
	_play("cave_cleared")
	var got := 0
	for r in paid:
		got += int(paid[r])
	if got > 0:
		_play("coins")
	shake(SHAKE_CLEAR)
	spawn("builddust", cave_center(c) + Vector2(0, 10))


func _on_building_placed(id: int) -> void:
	if loading:
		return
	var r := footprint_rect(model.get_building(id))
	_play("build", r.get_center())
	for x in _dust_columns(r):
		spawn("builddust", Vector2(x, r.end.y - 3))


func _on_building_removed(_id: int, info: Dictionary) -> void:
	var r := footprint_rect(info)
	if info.get("destroyed", false):
		_play("building_collapse", r.get_center())
		shake(SHAKE_CLEAR)
	else:
		_play("demolish", r.get_center())
	for x in _dust_columns(r):
		spawn("builddust", Vector2(x, r.end.y - 3))
		if r.size.y > TILE:
			spawn("builddust", Vector2(x, r.position.y + r.size.y / 2.0))


## A raider hit building `id` (building_hp.gd damaged): thud + a puff of dust.
func on_building_hit(id: int, _hp: int, _max_hp: int) -> void:
	var r := footprint_rect(model.get_building(id))
	if r.size == Vector2.ZERO:
		return
	_play("building_hit", r.get_center())
	spawn("builddust", r.get_center() + Vector2(0, r.size.y / 2.0 - 3))


func _on_trained(id: int, _units: Array) -> void:
	_play("trained", footprint_rect(model.get_building(id)).get_center())


func _on_blocked(_reason: String) -> void:
	_play("blocked")


# --- Effects --------------------------------------------------------------------

func animating() -> bool:
	return (view == null or view.animate) and (army == null or army.animate)


## Start effect `name` centred on world pixel `at` (snapped to whole pixels).
func spawn(effect: String, at: Vector2) -> void:
	effects.append({"name": effect, "at": Vector2i(at.round()), "age": 0.0, "fresh": true})
	queue_redraw()


func _play(key: String, at: Vector2 = Vector2.INF) -> void:
	if not silent:
		sfx.play(key, at)


## 1 px shake for `seconds` (no-op when turned off in Settings, paused or frozen).
func shake(seconds: float) -> void:
	if silent or camera == null or not animating() or (settings and not settings.screen_shake):
		return
	if is_inside_tree() and get_tree().paused:
		return
	if shake_left <= 0.0:
		_shake_age = 0.0
	shake_left = maxf(shake_left, seconds)
	camera.offset = Vector2(SHAKE_PATTERN[int(_shake_age / SHAKE_STEP) % SHAKE_PATTERN.size()])


func frame_of(e: Dictionary) -> int:
	return floori(e.age * float(EFFECTS[e.name].fps))


func _process(delta: float) -> void:
	if animating():
		step(delta)


## Advance effects and the shake by `delta` seconds (tests call this directly).
func step(delta: float) -> void:
	if not effects.is_empty():
		for e in effects.duplicate():
			if e.fresh:
				e.fresh = false   # show frame 0 for the whole frame it started on
				continue
			e.age += delta
			if frame_of(e) >= int(EFFECTS[e.name].frames):
				effects.erase(e)
		queue_redraw()
	if shake_left > 0.0:
		shake_left -= delta
		_shake_age += delta
		if shake_left <= 0.0 or (settings and not settings.screen_shake):
			shake_left = 0.0
			if camera:
				camera.offset = Vector2.ZERO
		elif camera:
			camera.offset = Vector2(SHAKE_PATTERN[int(_shake_age / SHAKE_STEP) % SHAKE_PATTERN.size()])


func _draw() -> void:
	for e in effects:
		var tex := Tex.tex(FX_DIR + "%s_%d.png" % [e.name, mini(frame_of(e), int(EFFECTS[e.name].frames) - 1)])
		if tex:
			draw_texture(tex, Vector2(e.at) - Vector2(floori(tex.get_width() / 2.0), floori(tex.get_height() / 2.0)))


# --- Helpers ----------------------------------------------------------------------

static func cave_center(c: Dictionary) -> Vector2:
	return c.center * TILE


static func footprint_rect(info: Dictionary) -> Rect2:
	if info.is_empty():
		return Rect2()
	return Rect2(Vector2(info.origin * TILE), Vector2(info.size * TILE))


## x positions for dust puffs: one near each bottom corner (+ the middle if wide).
static func _dust_columns(r: Rect2) -> Array[float]:
	var out: Array[float] = [r.position.x + 3.0, r.end.x - 3.0]
	if r.size.x > TILE * 2:
		out.insert(1, r.get_center().x)
	return out
