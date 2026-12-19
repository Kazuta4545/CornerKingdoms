extends Node2D
## Sound + "punch" for game events. Each handler asks Sfx for the sound and
## starts its visual effect in the same call, so both begin on the same frame.
##
##   arrow fired      arrow_fire
##   melee hit        melee_hit   + hit flash, spark, 1 px knockback
##   arrow hit        arrow_hit   + hit flash, dust, 1 px knockback
##   unit died        soldier_death / enemy_death + death puff, 1 px shake (on screen)
##                    Dusk C-gothic: a fallen enemy also leaves a dark stain and
##                    its body for a moment, gone within 3 s (see "Death mark")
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
## Dusk C-life (D2) trauma-decay shake: `trauma` 0..1, hits add to it (unit
## death 0.25, cave cleared 0.4, building fall 0.6) and it drains steadily
## (TRAUMA_DRAIN a second). The shake is trauma^2 * TRAUMA_PX whole pixels
## (a small hit a single 1 px nudge), picked every SHAKE_STEP from the pattern.
const TRAUMA_DEATH := 0.25
const TRAUMA_CLEAR := 0.4
const TRAUMA_FALL := 0.6
const TRAUMA_DRAIN := 2.0    ## per second
const TRAUMA_PX := 3.0
const SHAKE_STEP := 1.0 / 30.0
const SHAKE_PATTERN: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
## Dusk C-gothic: death leaves a mark. A fallen enemy keeps its own sprite as a
## body for BODY_TIME s and leaves a dark stain that fades through STAIN_FRAMES
## frames (fx/stain_0..2.png) over STAIN_TIME s. Reduce motion: no fade pass,
## the stain shows frame 0 and goes. Never on the player's own soldiers, off
## with Effects off and with the stain switch (forced: -1 real rule, 0 off,
## 1 on; off in every -s script unless a suite turns it on).
const STAIN_TIME := 2.6
const STAIN_FRAMES := 3
const BODY_TIME := 0.6
## Dusk C-units P3: the fallen body vanishes pixel by pixel (fixed 4 x 4 Bayer
## order) over its last 0.3 s of BODY_TIME; with Reduce motion it is removed
## plainly (no dissolve). The player's own units, which leave no stain body, get
## the same dissolve from army.gd's draw-only corpse list.
const DISSOLVE_TIME := 0.3
const UNIT_DIR := "res://assets/sprites/units/"

## -1 = automatic (on in the real game), 0 = off, 1 = on (tests, sims).
static var forced := -1

var stains: Array[Dictionary] = []   ## {at (Vector2i), age, body (res path), face}


## The death mark's own switch (the on() pattern of day_night.gd).
static func stain_on() -> bool:
	if forced >= 0:
		return forced == 1
	var loop := Engine.get_main_loop()
	return loop == null or loop.get_script() == null


## Fade frame of stain `s`: 0..STAIN_FRAMES-1; always 0 with Reduce motion.
static func stain_frame(s: Dictionary) -> int:
	if not Look.motion():
		return 0
	var f := floori(float(s.age) / STAIN_TIME * STAIN_FRAMES)
	return clampi(f, 0, STAIN_FRAMES - 1)


## True while the fallen body still shows (for a moment after the death).
static func stain_shows_body(s: Dictionary) -> bool:
	return float(s.age) < BODY_TIME


## P3: the dissolve phase of the fallen body at the end of its moment: 0 while
## whole, 0..1 over the last DISSOLVE_TIME s of BODY_TIME (1 when gone). With
## Reduce motion the body does not dissolve: plain removal.
static func body_dissolve(s: Dictionary) -> float:
	if not Look.motion():
		return 0.0
	var start := BODY_TIME - DISSOLVE_TIME
	return clampf((float(s.age) - start) / DISSOLVE_TIME, 0.0, 1.0)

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
## true while a save game is being loaded: rebuilt buildings make no build
## sound or dust.
var loading := false
var trauma := 0.0            ## D2: 0..1, drained steadily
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
	var hit_dmg := 1
	if army != null and army.has_method("damage_of") and not src.is_empty():
		hit_dmg = maxi(1, int(army.damage_of(src)))
	t.flash = FLASH_FRAMES
	t.kick = Vector2i(roundi(n.x), roundi(n.y))
	t.kick_t = KICK_TIME
	# Dusk C-units A4/A5: picture-only hit-stop on the attacker and the target,
	# scaled by the damage and capped; the struck unit squashes for a tick.
	# Never a rule, a timer, a position, a cooldown or damage (army.gd holds only
	# the drawn pose of these two units, counted down on real time).
	if army != null and army.has_method("begin_hitstop"):
		army.begin_hitstop(t, hit_dmg, -1.0, true)
		if not src.is_empty():
			army.begin_hitstop(src, hit_dmg)
	spawn("hitdust" if ranged else "spark", t.pos + Vector2(0, -3) - n * 2.0)


func _on_unit_died(u: Dictionary) -> void:
	if not muted:
		_play(_sound_of(u, "death_sound", "soldier_death" if u.side == "player" else "enemy_death"), u.pos)
	spawn("puff", u.pos + Vector2(0, -2))
	if str(u.get("side", "")) == "player":
		# Dusk C-units P3: no stain body for the player's own: a draw-only
		# corpse that dissolves pixel by pixel in army.gd (never in `units`).
		if Look.effects and army != null and army.has_method("add_corpse"):
			army.add_corpse(u)
	elif Look.effects and stain_on():
		var spr := ""
		if army != null and army.has_method("sprite_of"):
			spr = str(army.sprite_of(u))
		stains.append({"at": Vector2i((u.pos + Vector2(0, 4)).round()), "age": 0.0,
			"body": (UNIT_DIR + spr + "_0.png") if spr != "" else "", "face": int(u.get("face", 1))})
		queue_redraw()
	if not muted and sfx.offscreen_distance(u.pos) <= 0.0:
		add_trauma(TRAUMA_DEATH)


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
	add_trauma(TRAUMA_CLEAR)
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
		add_trauma(TRAUMA_FALL)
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
	sfx.play(key, at)


## D2: add `amount` trauma (0..1). No-op when turned off in Settings, while
## Reduce motion is on, paused or frozen.
func add_trauma(amount: float) -> void:
	if camera == null or not animating() or Look.reduce_motion or (settings and not settings.screen_shake):
		return
	if is_inside_tree() and get_tree().paused:
		return
	if trauma <= 0.0:
		_shake_age = 0.0
	trauma = clampf(trauma + amount, 0.0, 1.0)
	camera.offset = Vector2(_shake_offset(trauma))


## The old seconds-based shake (dungeon.gd, older suites): mapped to trauma.
func shake(seconds: float) -> void:
	add_trauma(clampf(seconds * 2.0, 0.0, 1.0))


## The whole-pixel offset for `t` trauma: round(t^2 * TRAUMA_PX), at least
## 1 px while any trauma is left ("a single 1 px nudge").
func _shake_offset(t: float) -> Vector2i:
	if t <= 0.0:
		return Vector2i.ZERO
	var amp := roundi(t * t * TRAUMA_PX)
	if amp < 1:
		amp = 1
	return SHAKE_PATTERN[int(_shake_age / SHAKE_STEP) % SHAKE_PATTERN.size()] * amp


func frame_of(e: Dictionary) -> int:
	return floori(e.age * float(EFFECTS[e.name].fps))


func _process(delta: float) -> void:
	if animating():
		step(GameSpeed.real_delta(delta))   # hit / death effects keep real seconds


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
	if not stains.is_empty():
		for s in stains.duplicate():
			s.age += delta
			if float(s.age) >= STAIN_TIME:
				stains.erase(s)
		queue_redraw()
	if trauma > 0.0:
		trauma = maxf(trauma - delta * TRAUMA_DRAIN, 0.0)
		_shake_age += delta
		if trauma <= 0.0 or (settings and not settings.screen_shake):
			trauma = 0.0
			if camera:
				camera.offset = Vector2.ZERO
		elif camera:
			camera.offset = Vector2(_shake_offset(trauma))


func _draw() -> void:
	for e in effects:
		var tex := Tex.tex(FX_DIR + "%s_%d.png" % [e.name, mini(frame_of(e), int(EFFECTS[e.name].frames) - 1)])
		if tex:
			draw_texture(tex, Vector2(e.at) - Vector2(floori(tex.get_width() / 2.0), floori(tex.get_height() / 2.0)))
	# Dusk C-gothic: the stain lies on the ground, the fallen body over it for a
	# moment. Both are drawn in this one _draw() from the shared sprite cache,
	# so every stain of the same frame batches into one draw call.
	for s in stains:
		var st := Tex.tex(FX_DIR + "stain_%d.png" % stain_frame(s))
		var base := Vector2(s.at)
		if st:
			draw_texture(st, base - Vector2(floori(st.get_width() / 2.0), floori(st.get_height() / 2.0)))
		if stain_shows_body(s) and str(s.body) != "":
			var bt := Tex.tex(str(s.body))
			if bt:
				var w := bt.get_width()
				var h := bt.get_height()
				var tl := base + Vector2(-floori(w / 2.0), 5 - h)
				# Dusk C-units P3: the body dissolves over its last 0.3 s.
				if army != null and army.has_method("draw_sprite_dissolve"):
					army.draw_sprite_dissolve(self, bt, str(s.body), tl, body_dissolve(s), int(s.face))
				elif int(s.face) < 0:
					draw_texture_rect(bt, Rect2(tl.x, tl.y, -w, h), false)
				else:
					draw_texture(bt, tl)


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
