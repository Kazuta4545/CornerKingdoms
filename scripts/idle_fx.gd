extends Node2D
## Idle looks (polish D1): the town moves a little while nothing happens.
## Looks only: no rule, timer or saved number reads any of it. Numbers in
## data/idle_fx.json.
##
## ONE node with ONE _draw(): chimney smoke over Houses and the Manor (a room
## warmed), drawn in whole pixels with plain rects (no texture), so the whole
## lot is one draw batch. Only what the camera shows is drawn, and every count
## has a cap. A building whose ALIVE stage 5 loop already smokes it (the House,
## data/ambience.json "loops") is not smoked a second time.
##
## Its clock runs in _process only while the picture runs: it stops while
## paused, follows Engine.time_scale, freezes with grid_view.animate = false
## and stops dead with Settings > Graphics > Reduce motion (the world then
## looks exactly as on polish).
##
## On / off: ON in the real game (the `forced` / on() pattern of day_night.gd:
## OFF in every `-s` script unless forced = 1); there is no separate switch.

const DATA_PATH := "res://data/idle_fx.json"
const TILE := 16

## -1 = automatic (see on()), 0 = off, 1 = on.
static var forced := -1


static func on() -> bool:
	if forced >= 0:
		return forced == 1
	var loop := Engine.get_main_loop()
	return loop == null or loop.get_script() == null


var main: Node
var cfg: Dictionary = {}
var enabled := false
var time := 0.0      ## seconds the idle looks have run (the puffs' clock)
var _drawn_rev := -1
var _was_live := false


## Made by main._ready() right after the ambience.
func setup(p_main: Node) -> void:
	main = p_main
	name = "IdleFx"
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not (d is Dictionary):
		push_error("idle_fx: could not read %s" % DATA_PATH)
		return
	cfg = d
	enabled = on()


## Puts the puff clock at `t` seconds (tests, the shot script).
func set_time(t: float) -> void:
	time = t
	queue_redraw()


func _process(delta: float) -> void:
	if not enabled:
		return
	if main.view != null and not main.view.animate:
		return   # frozen: tests and shots
	var live := Look.motion()
	if live:
		time += delta
	if live or _was_live or _drawn_rev != Look.revision:
		_was_live = live
		_drawn_rev = Look.revision
		queue_redraw()


## The world the camera shows, in world pixels.
func view_rect() -> Rect2:
	var cam = main.camera
	return Rect2(Vector2(cam.cam), cam.visible_world())


func _draw() -> void:
	if not enabled or not Look.motion():
		return
	_draw_smoke()


# --- Chimney smoke -----------------------------------------------------------------

## A fixed random number in 0..1 for building `id`, puff `k`.
static func _phase(id: int, k: int) -> float:
	return float(absi(hash(Vector2i(id * 13 + 5, k * 71 + 3))) % 1000) / 1000.0


## True when ALIVE stage 5's building loop already draws this type's smoke
## (the House, data/ambience.json "loops"): one plume a chimney, not two.
func loop_smokes(type_id: String) -> bool:
	var amb = main.get("ambience") if main != null else null
	if amb == null or not amb.enabled:
		return false
	var art := str(main.catalog.sprite_of(type_id)) if main.get("catalog") != null else type_id
	return str(amb.cfg.get("loops", {}).get(art, {}).get("art", "")) == "smoke"


## The grey puffs in the air now: [{at: Vector2, col: Color}], whole pixels, at
## most `cap`; [] while off or with Reduce motion.
func smoke_now() -> Array:
	var out: Array = []
	if not enabled or not Look.motion():
		return out
	var s: Dictionary = cfg.get("smoke", {})
	var at: Dictionary = s.get("at", {})
	var cap := int(s.get("cap", 40))
	var puffs := maxi(int(s.get("puffs", 3)), 1)
	var life := maxf(float(s.get("life_s", 3.0)), 0.2)
	var rise := float(s.get("rise_px", 8))
	var drift := float(s.get("drift_px", 2))
	var cols: Array = s.get("colours", ["cfcfcf"])
	var view := view_rect()
	var all: Dictionary = main.model.buildings_view()
	for id in all:
		var info: Dictionary = all[id]
		var type := str(info.type)
		if not at.has(type) or loop_smokes(type):
			continue   # not a House or the Manor, or its loop already smokes it
		var rect := Rect2(Vector2(info.origin * TILE), Vector2(info.size * TILE))
		if not view.intersects(rect):
			continue   # off the screen
		for c in at[type]:
			var chimney: Vector2 = rect.position + Vector2(int(c[0]), int(c[1]))
			for k in puffs:
				var age := fposmod(time + _phase(id, k) * life + float(k) * life / float(puffs), life)
				var f := age / life
				var col := Color(str(cols[mini(int(f * float(cols.size())), cols.size() - 1)]))
				col.a = 0.85 * (1.0 - f)
				out.append({"at": chimney + Vector2(roundf(drift * f), -roundf(rise * f)), "col": col})
				if out.size() >= cap:
					return out
	return out


func _draw_smoke() -> void:
	var px := maxi(int(cfg.get("smoke", {}).get("px", 2)), 1)
	for p in smoke_now():
		draw_rect(Rect2(p.at, Vector2(px, px)), p.col)
