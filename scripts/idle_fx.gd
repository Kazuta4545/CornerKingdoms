extends Node2D
## Idle looks (polish D1): the town moves a little while nothing happens.
## Looks only: no rule, timer or saved number reads any of it. Numbers in
## data/idle_fx.json.
##
## ONE node with ONE _draw(): chimney smoke over Houses and the Manor (a room
## warmed), a small pennant waved on the Keep's roof flag and on the Barracks'
## ridge (the army's colours), and a few light pixels blinking on the map's
## water tiles (the grid model's own water, followed as the map grows), drawn in
## whole pixels with plain rects (no texture), so the whole lot is one draw
## batch. Only what the camera shows is drawn, and every count has a cap. A
## building whose ALIVE stage 5 loop already smokes it (the House,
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
## Dusk C-weather-fx: the puff's lean downwind while the weather wind blows.
const WeatherFxScript := preload("res://scripts/weather_fx.gd")
const COL_POLE := DuskColours.OUTLINE
const COL_GOLD := DuskColours.GOLD2
const COL_OUTLINE := DuskColours.OUTLINE
## The cloth's last column, frame by frame: straight, one pixel up, one down.
const WAVE := [0, -1, 1]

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
var time := 0.0      ## seconds the idle looks have run (puffs, pennants, glints)
var _water: Array[Vector2i] = []   ## the map's water tiles (the glints' floor)
var _drawn_rev := -1
var _was_live := false
## Dusk C-life ("The town is the refuge"): data/life.json "refuge".
var _refuge: Dictionary = {}


## Made by main._ready() right after the ambience.
func setup(p_main: Node) -> void:
	main = p_main
	name = "IdleFx"
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not (d is Dictionary):
		push_error("idle_fx: could not read %s" % DATA_PATH)
		return
	cfg = d
	_load_refuge()
	enabled = on()
	if not enabled:
		return   # a -s script: off, nothing is listed
	main.model.terrain_changed.connect(_on_terrain_changed)
	main.model.terrain_changed_many.connect(func(cells: Array):
		for c in cells:
			_on_terrain_changed(c))
	main.model.bounds_changed.connect(func(_o, _n): _scan())
	_scan()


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
	_draw_pennants()
	_draw_glints()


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


## Dusk C-life, "The town is the refuge": the extra chimney smoke inside the
## player's walls at night (data/life.json "refuge").
func _load_refuge() -> void:
	_refuge = {}
	if not FileAccess.file_exists("res://data/life.json"):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/life.json"))
	if d is Dictionary and d.get("refuge") is Dictionary:
		_refuge = d.refuge


## The day/night glow now (0 by day .. 1 at night); 0 while day and night is off.
func night_glow() -> float:
	if main == null:
		return 0.0
	var dn = main.get("day_night")
	if dn == null or not bool(dn.get("enabled")) or not dn.has_method("values_at"):
		return 0.0
	return clampf(float(dn.values_at(dn.time).get("glow", 0.0)), 0.0, 1.0)


## Dusk C-life, "The town is the refuge": the puffs a chimney on `cell` smokes
## with the building inside the player's walls (true) or outside (false): the
## data's `puffs` outside (and by day), that plus `smoke_puffs_extra` inside at
## night. With Effects off it is the plain base count.
func smoke_weight(_cell: Vector2i, is_inside: bool) -> int:
	var base := maxi(int(cfg.get("smoke", {}).get("puffs", 3)), 1)
	var extra := int(_refuge.get("smoke_puffs_extra", 0))
	var night := night_glow() >= float(_refuge.get("smoke_night_glow", 0.5))
	if is_inside and Look.effects and night:
		return base + extra
	return base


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
	var cols: Array = s.get("colours", ["adb6bb"])
	var view := view_rect()
	var all: Dictionary = main.model.buildings_view()
	var terr = main.get("territory") if main != null else null
	for id in all:
		var info: Dictionary = all[id]
		var type := str(info.type)
		if not at.has(type) or loop_smokes(type):
			continue   # not a House or the Manor, or its loop already smokes it
		var rect := Rect2(Vector2(info.origin * TILE), Vector2(info.size * TILE))
		if not view.intersects(rect):
			continue   # off the screen
		var mid := Vector2i(int(info.origin.x) + int(info.size.x) / 2, int(info.origin.y) + int(info.size.y) / 2)
		var inside: bool = terr != null and terr.inside_of_others(int(id))
		var n_puffs: int = smoke_weight(mid, inside)
		for c in at[type]:
			var chimney: Vector2 = rect.position + Vector2(int(c[0]), int(c[1]))
			for k in n_puffs:
				var age := fposmod(time + _phase(id, k) * life + float(k) * life / float(puffs), life)
				var f := age / life
				var col := Color(str(cols[mini(int(f * float(cols.size())), cols.size() - 1)]))
				col.a = 0.85 * (1.0 - f)
				# D5: the wind leans a puff downwind as it ages (position only).
				var lean := WeatherFxScript.wind_lean_px(f)
				out.append({"at": chimney + Vector2(roundf(drift * f) + roundf(lean), -roundf(rise * f)), "col": col})
				if out.size() >= cap:
					return out
	return out


func _draw_smoke() -> void:
	var px := maxi(int(cfg.get("smoke", {}).get("px", 2)), 1)
	for p in smoke_now():
		var at: Vector2 = p.at
		var col: Color = p.col
		draw_rect(Rect2(at, Vector2(px, px)), col)


# --- Roof pennants -----------------------------------------------------------------

## The cloth's last column now: 0, -1 or +1 pixels; 0 with Reduce motion. `t` < 0
## = the idle clock now.
func pennant_wave(t := -1.0) -> int:
	if not Look.motion():
		return 0
	var p: Dictionary = cfg.get("pennants", {})
	var frames := maxi(int(p.get("frames", WAVE.size())), 1)
	var step := maxf(float(p.get("frame_s", 0.55)), 0.05)
	var f := int(floor((time if t < 0.0 else t) / step)) % frames
	return int(WAVE[f % WAVE.size()])


## The pennants drawn now: [{at: Vector2 (the cloth's top-left), w, h, dy, pole}],
## at most `cap`, only on the screen; [] while off or with Reduce motion.
func pennants_now() -> Array:
	var out: Array = []
	if not enabled or not Look.motion():
		return out
	var p: Dictionary = cfg.get("pennants", {})
	var at: Dictionary = p.get("at", {})
	var cap := int(p.get("cap", 20))
	var dy := pennant_wave()
	var view := view_rect()
	var all: Dictionary = main.model.buildings_view()
	for id in all:
		var info: Dictionary = all[id]
		var type := str(info.type)
		if not at.has(type):
			continue
		var rect := Rect2(Vector2(info.origin * TILE), Vector2(info.size * TILE))
		if not view.intersects(rect):
			continue   # off the screen
		for c in at[type]:
			out.append({"at": rect.position + Vector2(int(c.get("x", 0)), int(c.get("y", 0))),
				"w": int(c.get("w", 4)), "h": int(c.get("h", 3)), "dy": dy, "pole": int(c.get("pole", 0))})
			if out.size() >= cap:
				return out
	return out


func _draw_pennants() -> void:
	var col := Color(str(cfg.get("pennants", {}).get("colour", "932f21")))
	for p in pennants_now():
		var at: Vector2 = p.at
		var w: int = maxi(int(p.w), 2)
		var h: int = maxi(int(p.h), 2)
		var pole: int = int(p.pole)
		if pole > 0:
			draw_rect(Rect2(at + Vector2(-1, -pole), Vector2(1, pole + h)), COL_POLE)
		# The cloth: its last column steps with the wave, a shade darker. The
		# column's rest place is inked first, so a lifted column leaves outline
		# (not the sprite's own cloth showing through behind it).
		draw_rect(Rect2(at, Vector2(w - 1, h)), col)
		draw_rect(Rect2(at + Vector2(w - 1, 0), Vector2(1, h)), COL_OUTLINE)
		draw_rect(Rect2(at + Vector2(w - 1, int(p.dy)), Vector2(1, h)), col.darkened(0.25))
		# A gold glint at the hoist, like the Keep's own roof flag.
		draw_rect(Rect2(at + Vector2(1, 1), Vector2(1, 1)), COL_GOLD)


# --- Water glints -----------------------------------------------------------------

## Lists every water tile of the map (setup and map growth).
func _scan() -> void:
	_water.clear()
	if main == null or main.model == null:
		return
	var b: Rect2i = main.model.bounds
	for y in range(b.position.y, b.end.y):
		for x in range(b.position.x, b.end.x):
			var c := Vector2i(x, y)
			if main.model.terrain_at(c) == "water":
				_water.append(c)


## One tile changed (a lake dug or dried, a map object broken).
func _on_terrain_changed(c: Vector2i) -> void:
	var wet: bool = main.model.terrain_at(c) == "water"
	if wet and not _water.has(c):
		_water.append(c)
	elif not wet:
		_water.erase(c)


## The water glints blinking now: [{tile: Vector2i, at: Vector2, col: Color, px}],
## 1-2 px light pixels on water tiles the camera shows, at most `cap`; [] while
## off or with Reduce motion.
func glints_now() -> Array:
	var out: Array = []
	if not enabled or not Look.motion():
		return out
	var g: Dictionary = cfg.get("glints", {})
	var every := maxf(float(g.get("every_s", 2.8)), 0.2)
	var life := clampf(float(g.get("life_s", 0.4)), 0.05, every * 0.5)
	var cap := int(g.get("cap", 20))
	var cols: Array = g.get("colours", ["d3d8dc"])
	var pxs: Array = g.get("px", [1, 2])
	var view := view_rect()
	for c in _water:
		if not view.has_point(Vector2(c * TILE) + Vector2(TILE / 2.0, TILE / 2.0)):
			continue   # off the screen
		var h := absi(hash(c))
		var age := fposmod(time + float(h % 997) / 997.0 * every, every)
		if age >= life:
			continue
		var f := age / life
		var col := Color(str(cols[mini(int(f * float(cols.size())), cols.size() - 1)]))
		col.a = 1.0 - 0.65 * f
		out.append({
			"tile": c,
			"at": Vector2(c * TILE) + Vector2(2 + (h / 7) % (TILE - 5), 2 + (h / 53) % (TILE - 5)),
			"col": col, "px": mini(int(pxs[h % pxs.size()]), 2),
		})
		if out.size() >= cap:
			break
	return out


func _draw_glints() -> void:
	for p in glints_now():
		var at: Vector2 = p.at
		var col: Color = p.col
		draw_rect(Rect2(at, Vector2(int(p.px), 1)), col)
