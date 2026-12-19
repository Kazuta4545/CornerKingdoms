extends Node2D
## Dusk C-weather-fx (passover step 14): the PICTURE and SOUND of each weather
## kind on top of A-weather's rules (scripts/weather.gd, which stay exactly as
## they are: the schedule, the kinds, the effects on speed and range, the save
## key game_time, the toasts and the HUD icon). Looks and sound only: no rule,
## timer or saved number reads any of it. Every number lives in data/weather.json
## "fx".
##
## Made by Weather._build() (the `Weather` node builds this one when it is on).
## One drawing node: an inner `View` CanvasItem on a follow-viewport CanvasLayer
## at Weather.LAYER, just under the tint and the HUD, drawn in world pixels over
## the day/night screen pass so the weather stays visible at night. Everything
## is plain rects (one white texture: one batch) apart from the fog banks (one
## small radial soft texture, one batch), so the heaviest kind adds a couple of
## draw calls, never a node per drop.
##
##   rain    streaks (D6): far 1 x 3 px slow and faint, near 1 x 4 px fast and
##           brighter, from a fixed pool wrapping round the camera; 3-frame
##           splashes where they land; the ground is a little darker while it
##           rains (the terrain node's modulate, its old value saved at setup
##           and put back after; terrain_view.gd itself is not touched).
##   fog     soft drifting banks in the Dusk fog colours; their alpha thins
##           near torches and lights (fog_thin: the torch positions from
##           torches.active, the real lights in night_lights.pool and the glow
##           sources of lights.gd are READ, never edited).
##   storm   rain plus lightning: every min_gap_s..max_gap_s a flash for
##           flash_s. Lights = Full/Simple: a short-lived PointLight2D (this
##           node's own, in the world canvas) lights the whole view; Lights =
##           Off: a full-screen flash rect instead. Reduce motion: no flash (A-
##           weather's darker sky only). The thunder sounds thunder_delay_s
##           after the flash.
##   snow    glacier_teeth only (a biome in A-weather's snow_biomes): drifting
##           flakes (D7) and 1 px snow caps along the roofs of the buildings on
##           screen, drawn from the sprite's own skyline (top_runs, cached once
##           per building type; no new sprite per building), growing in and
##           melting over cap_fade_s.
##   wind    (W6) thin pale streaks and blown specks during rain, storm and
##           snow; the same wind leans the smoke (static wind_lean_px: the
##           chimney smoke in idle_fx.gd, the torch wisps in torches.gd and the
##           smoker's puff in life_fx.gd add it to the puff position only).
##   sounds  data/make_sfx.py's "rain" and "wind" loops and "thunder", quiet,
##           on the SFX bus (Sfx.set_loop / Sfx.play).
##
## Switches: Look.effects off = no weather is drawn (no streaks, banks, flakes,
## caps, wind, no ground darkening, no smoke lean, no lightning); Reduce motion
## = the overlays still draw but stand still, no flash and no thunder. The
## whole node exists only while Weather is on (Weather.forced -1 / 0 / 1 and
## Weather.pinned, like every other system).

const DATA_PATH := "res://data/weather.json"
const LAYER := 3            ## Weather.LAYER: the tint and the HUD's layer number
const TILE := 16
const RAIN_FAR := DuskColours.BLUE1
const RAIN_NEAR := DuskColours.BLUE2
const RAIN_SPLASH := DuskColours.WHITE
const FOG_COLS := [DuskColours.FOG0, DuskColours.FOG1, DuskColours.FOG2]
const SNOW_A := DuskColours.FOG2
const SNOW_B := DuskColours.WHITE
const CAP_COL := DuskColours.FOG2
const WIND_STREAK := DuskColours.FOG1
const WIND_SPECK := DuskColours.FOG0
const FLASH_COL := DuskColours.FOG2
const BUILDING_DIR := "res://assets/sprites/buildings/"

static var _fx_cached: Dictionary = {}
static var _fx_loaded := false


## The "fx" section of data/weather.json ({} if it cannot be read), cached once.
static func fx_cfg() -> Dictionary:
	if not _fx_loaded:
		_fx_loaded = true
		var d = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if d is Dictionary and d.get("fx") is Dictionary:
			_fx_cached = d.fx
		else:
			_fx_cached = {}
	return _fx_cached


static func part(name: String) -> Dictionary:
	var v = fx_cfg().get(name, {})
	return v if v is Dictionary else {}


## True while the wind blows for the weather now: rain, storm or snow, with the
## weather drawing on (Look.effects).
static func wind_on() -> bool:
	if not Look.effects:
		return false
	var k := Weather.kind()
	return k == "rain" or k == "storm" or k == "snow"


## How far a smoke puff aged `f` (0 = just puffed, 1 = fading out) leans
## downwind, in whole pixels: 0 when the wind is not blowing (the smoke scripts
## add this to the puff's x only).
static func wind_lean_px(f: float) -> float:
	if f <= 0.0 or not wind_on():
		return 0.0
	var lean := float(part("wind").get("lean_px", 6.0))
	return roundf(lean * clampf(Weather.intensity(), 0.0, 1.0) * clampf(f, 0.0, 1.0))


## The one CanvasItem everything weather is drawn with.
class View extends Node2D:
	var owner_fx = null

	func _draw() -> void:
		if owner_fx != null:
			owner_fx.draw_view(self)


var weather: Node = null
var main: Node = null
var data: Dictionary = {}
var enabled := false
var biome := ""
var layer: CanvasLayer = null
var view_node: Node2D = null
var flash_light: PointLight2D = null
var flash_tex: ImageTexture = null
var screen_layer: CanvasLayer = null
var flash_rect: ColorRect = null
var fog_tex: ImageTexture = null
## The particle clock: real seconds, frozen under Reduce motion (the overlays
## then stand still). `t` is what the tests and the shot script set directly.
var t := 0.0
## The snow caps' weight 0..1 (grows over cap_fade_s while it snows, melts after).
var snow_w := 0.0
## Lightning: flashes so far and the particle clock at each one (tests).
var flash_count := 0
var flash_times: Array = []
var flash_left := 0.0
var flash_cd := 0.0
var _flash_rng := RandomNumberGenerator.new()
var _thunder_left := -1.0
var _terrain: CanvasItem = null
var _terrain_old = null
var _terrain_saved := false
var _was_kind := ""
var _look_rev := -1
## What the flash is showing now (0 none, 1 the light, 2 the screen rect) and
## the strength shown last: the light / rect are only touched when that changes.
var _flash_shown := 0
var _flash_last := -1.0
## The loop levels last sent to Sfx (only a changed level touches Sfx).
var _loop_rain := -1.0
var _loop_wind := -1.0
## Skyline of building sprites for the snow caps: type_id -> {w, h, spans}.
var _runs_cache: Dictionary = {}
## Draw counters of the last draw_view (shots, tests).
var drawn_streaks := 0
var drawn_splashes := 0
var drawn_fog := 0
var drawn_flakes := 0
var drawn_caps := 0
var drawn_wind := 0


## Made by Weather._build(): `p_weather` is the Weather node (already in the
## tree under main). Adds its own follow-viewport drawing layer and its flash.
func setup(p_weather: Node) -> void:
	weather = p_weather
	main = weather.main
	name = "WeatherFx"
	data = fx_cfg()
	var md = main.get("map_data")
	biome = str(md.get("biome", "")) if md is Dictionary else ""
	_flash_rng.seed = hash("%s:weatherfx:flash" % str(main.get("map_id")))
	var s := part("storm")
	var min_gap := maxf(float(s.get("min_gap_s", 4.0)), 1.0)
	var max_gap := maxf(float(s.get("max_gap_s", 9.0)), min_gap)
	flash_cd = _flash_rng.randf_range(min_gap, max_gap)
	flash_left = 0.0
	# The drawing node: one CanvasItem over the camera, under the tint and HUD.
	layer = CanvasLayer.new()
	layer.name = "WeatherFxLayer"
	layer.layer = LAYER
	layer.follow_viewport_enabled = true
	main.add_child(layer)
	var v := View.new()
	v.name = "WeatherFxView"
	v.owner_fx = self
	view_node = v
	layer.add_child(view_node)
	var ui = main.get("ui_layer")
	if ui is CanvasLayer:
		main.move_child(layer, ui.get_index())
	# The Lights = Off screen flash: its own full-screen rect under the HUD.
	screen_layer = CanvasLayer.new()
	screen_layer.name = "WeatherFlashLayer"
	screen_layer.layer = LAYER
	main.add_child(screen_layer)
	flash_rect = ColorRect.new()
	flash_rect.name = "WeatherFlash"
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_rect.color = Color(FLASH_COL, 0.0)
	flash_rect.visible = false
	screen_layer.add_child(flash_rect)
	if ui is CanvasLayer:
		main.move_child(screen_layer, ui.get_index())
	# The lightning's real light: in the world canvas (this node's canvas), so
	# it lights the whole world through night_lights' CanvasModulate and the
	# stepped light shader. Born off.
	flash_tex = _make_light_tex(64)
	flash_light = PointLight2D.new()
	flash_light.name = "WeatherFlashLight"
	flash_light.texture = flash_tex
	flash_light.color = FLASH_COL
	flash_light.energy = 0.0
	# A high light (height) so the normal dot product stays near 1 across the
	# whole view: the flash lights the WHOLE scene, not just a pool under it.
	flash_light.height = maxf(float(part("storm").get("light_height", 520.0)), 1.0)
	flash_light.visible = false
	flash_light.enabled = false
	flash_light.shadow_enabled = false
	add_child(flash_light)
	fog_tex = _make_soft_tex(48)
	_terrain_old = null
	_terrain_saved = false
	_terrain = null
	_terrain_node()   # remember the terrain's own modulate before any rain
	_flash_shown = 0
	_flash_last = -1.0
	_loop_rain = -1.0
	_loop_wind = -1.0
	enabled = true


func _exit_tree() -> void:
	_set_nl_lightning(false)
	if _terrain != null and is_instance_valid(_terrain) and _terrain_saved and _terrain_old != null:
		_terrain.modulate = _terrain_old
	if main != null and is_instance_valid(main):
		var sfx = main.get("sfx")
		if sfx != null and is_instance_valid(sfx) and sfx.has_method("set_loop"):
			sfx.set_loop("rain", 0.0)
			sfx.set_loop("wind", 0.0)


func _process(delta: float) -> void:
	if not enabled:
		return
	if main != null and main.get("view") != null and not bool(main.view.animate):
		return   # frozen: tests and shots drive advance() themselves
	advance(delta)


# --- The state for this frame --------------------------------------------------

## The kind that draws now: "" while the weather is off, clear, or a dungeon is
## on screen (the dungeon has its own darkness, like A-weather's tint).
func active_kind() -> String:
	if not enabled or main == null:
		return ""
	var k := Weather.kind()
	if k == "":
		return ""
	var d = main.get("dungeons")
	if d != null and str(d.viewing) != "":
		return ""
	return k


func intensity() -> float:
	return clampf(Weather.intensity(), 0.0, 1.0) if Weather.kind() != "" else 0.0


## True when this map's biome takes snow (A-weather's snow_biomes: the ice map).
func snow_allowed() -> bool:
	var sb: Array = ["tundra"]
	if weather != null and weather.get("cfg_data") is Dictionary:
		var v = weather.cfg_data.get("snow_biomes", sb)
		if v is Array:
			sb = v
	return sb.has(biome)


## Advance everything by `dt` real seconds: the particle clock (frozen under
## Reduce motion), the snow weight, the wet ground, the lightning and the
## looping sounds. The weather's own clock is Weather.tick's.
func advance(dt: float) -> void:
	if not enabled:
		return
	var k := active_kind()
	var inten := intensity() if k != "" else 0.0
	var motion := Look.motion()
	if motion and dt > 0.0:
		t += dt
	_advance_snow(k, inten, dt, motion)
	_apply_ground(k, inten)
	_advance_flash(k, inten, dt, motion)
	_apply_sounds(k, inten)
	if view_node != null and is_instance_valid(view_node):
		if k != "" or _was_kind != "" or Look.revision != _look_rev:
			view_node.queue_redraw()
	_look_rev = Look.revision
	_was_kind = k


# --- Rain: streaks and splashes (D6) --------------------------------------------

## The rain streaks now: [{at: Vector2 (whole px), len: int, near: bool,
## col: Color}], far first then near, capped; [] when it is not raining. Wraps
## round the camera view from a fixed pool; frozen under Reduce motion.
func rain_now() -> Array:
	var out: Array = []
	if not Look.effects or main == null:
		return out
	var k := active_kind()
	if k != "rain" and k != "storm":
		return out
	var inten := intensity()
	if inten <= 0.0:
		return out
	var r := part("rain")
	var view := view_rect()
	var area := view.grow(maxf(float(r.get("margin_px", 16.0)), 0.0))
	var far_n := maxi(int(r.get("far_count", 32)), 0)
	var near_n := maxi(int(r.get("near_count", 24)), 0)
	var total := mini(far_n + near_n, maxi(int(r.get("cap", 64)), 0))
	for i in total:
		var near := i >= far_n
		var ln := int(r.get("near_len", 4)) if near else int(r.get("far_len", 3))
		var speed := float(r.get("near_speed", 230.0)) if near else float(r.get("far_speed", 150.0))
		var a := float(r.get("near_alpha", 0.68)) if near else float(r.get("far_alpha", 0.42))
		var h1 := _r01(i * 37 + 11)
		var h2 := _r01(i * 53 + 29)
		var x := area.position.x + fposmod(h1 * area.size.x + t * (26.0 if near else 15.0), maxf(area.size.x, 1.0))
		var y := area.position.y + fposmod(h2 * area.size.y + t * speed, maxf(area.size.y, 1.0))
		var col: Color = RAIN_NEAR if near else RAIN_FAR
		out.append({"at": Vector2(floorf(x), floorf(y)), "len": maxi(ln, 1), "near": near,
			"col": Color(col, a * inten)})
	return out


## The splashes where drops land now: [{at: Vector2, frame: 0..2, col: Color}]
## from a fixed pool (each lands once a splash_period_s for splash_life_s).
func splashes_now() -> Array:
	var out: Array = []
	if not Look.effects or main == null:
		return out
	var k := active_kind()
	if k != "rain" and k != "storm":
		return out
	var inten := intensity()
	if inten <= 0.0:
		return out
	var r := part("rain")
	var view := view_rect()
	var area := view.grow(maxf(float(r.get("margin_px", 16.0)), 0.0) * 0.5)
	var life := maxf(float(r.get("splash_life_s", 0.18)), 0.02)
	var period := maxf(float(r.get("splash_period_s", 0.5)), life)
	var n := mini(maxi(int(r.get("splash_count", 22)), 0), maxi(int(r.get("cap", 64)), 0))
	for i in n:
		var h1 := _r01(i * 71 + 3)
		var h2 := _r01(i * 97 + 5)
		var h3 := _r01(i * 113 + 7)
		var age := fposmod(t + h3 * period, period)
		if age >= life:
			continue
		var f := age / life
		var frame := clampi(int(f * 3.0), 0, 2)
		var at := Vector2(floorf(area.position.x + h1 * area.size.x), floorf(area.position.y + h2 * area.size.y))
		out.append({"at": at, "frame": frame, "col": Color(RAIN_SPLASH, (0.75 - 0.2 * f) * inten)})
	return out


# --- The wet ground -------------------------------------------------------------

func _terrain_node() -> CanvasItem:
	if _terrain != null and is_instance_valid(_terrain):
		return _terrain
	if main == null:
		return null
	var v = main.get("view")
	if v == null:
		return null
	var tn = v.get("terrain")
	if not (tn is CanvasItem):
		return null
	_terrain = tn
	if not _terrain_saved:
		_terrain_old = _terrain.modulate
		_terrain_saved = true
	return _terrain


## The terrain is a little darker while it rains or storms (and Effects is on);
## its own old modulate is put back the rest of the time.
func _apply_ground(k: String, inten: float) -> void:
	var tn := _terrain_node()
	if tn == null or _terrain_old == null:
		return
	var old: Color = _terrain_old
	var wet := Look.effects and inten > 0.0 and (k == "rain" or k == "storm")
	var c := old
	if wet:
		var amt := clampf(float(part("rain").get("ground_darken", 0.16)), 0.0, 0.9) * inten
		c = old.darkened(amt)
	if tn.modulate != c:
		tn.modulate = c


# --- Fog banks -------------------------------------------------------------------

## The fog banks now: [{at: Vector2, r: float, alpha: float, thin: float,
## col: Color}], capped; [] when it is not fog. They drift with the clock and
## each one's alpha is the base alpha thinned by the torches and lights near it.
func fog_now() -> Array:
	var out: Array = []
	if not Look.effects or main == null:
		return out
	if active_kind() != "fog":
		return out
	var inten := intensity()
	if inten <= 0.0:
		return out
	var f := part("fog")
	var view := view_rect()
	var area := view.grow(maxf(float(f.get("margin_px", 32.0)), 0.0))
	var base_a := float(f.get("alpha", 0.20)) * inten
	var rmin := maxf(float(f.get("radius_min", 40.0)), 2.0)
	var rmax := maxf(float(f.get("radius_max", 84.0)), rmin)
	var drift := float(f.get("drift_px_s", 6.0))
	var sway := float(f.get("sway_px", 6.0))
	var sway_s := maxf(float(f.get("sway_s", 7.0)), 0.1)
	var n := mini(maxi(int(f.get("banks", 14)), 0), maxi(int(f.get("cap", 16)), 0))
	for i in n:
		var h1 := _r01(i * 41 + 13)
		var h2 := _r01(i * 67 + 17)
		var h3 := _r01(i * 83 + 19)
		var x := area.position.x + fposmod(h1 * area.size.x + t * drift, maxf(area.size.x, 1.0))
		var y := area.position.y + fposmod(h2 * area.size.y + sin(t * TAU / sway_s + h3 * TAU) * sway, maxf(area.size.y, 1.0))
		var pos := Vector2(roundf(x), roundf(y))
		var thin := fog_thin(pos)
		out.append({"at": pos, "r": lerpf(rmin, rmax, h3), "thin": thin, "alpha": base_a * thin,
			"col": FOG_COLS[i % FOG_COLS.size()]})
	return out


## The torches and lights around the fog: the live torches (torches.gd
## `active`), the real lights shown by night_lights (its pool), and the light
## sources of lights.gd (torches, windows, forges...). Read only.
func light_points() -> Array:
	var out: Array = []
	if main == null:
		return out
	var tor = main.get("torches")
	if tor != null and tor.get("active") != null:
		for e in tor.active:
			if e is Dictionary and e.get("pos") is Vector2:
				out.append(e.pos)
	var dn = main.get("day_night")
	if dn != null:
		var nl = dn.get("night_lights")
		if nl != null and nl.get("pool") != null:
			for l in nl.pool:
				if l is PointLight2D and l.visible:
					out.append(l.position)
		var gl = dn.get("glows")
		if gl != null and gl.get("sources") != null:
			for s in gl.sources:
				if s is Dictionary and s.get("pos") is Vector2:
					out.append(s.pos)
	return out


## The fog's alpha factor at `pos`: thin_floor right at a torch / light, rising
## back to 1.0 at thin_radius_px away from the nearest of them.
func fog_thin(pos: Vector2) -> float:
	var f := part("fog")
	var rad := maxf(float(f.get("thin_radius_px", 48.0)), 1.0)
	var lo := clampf(float(f.get("thin_floor", 0.3)), 0.0, 1.0)
	var best := rad
	for p in light_points():
		var d: float = pos.distance_to(p)
		if d < best:
			best = d
	return lerpf(lo, 1.0, clampf(best / rad, 0.0, 1.0))


# --- Snow: flakes and roof caps (D7) ----------------------------------------------

func _advance_snow(k: String, inten: float, dt: float, motion: bool) -> void:
	var fade := maxf(float(part("snow").get("cap_fade_s", 10.0)), 0.1)
	var snowy := k == "snow" and inten > 0.0 and snow_allowed()
	if not motion:
		snow_w = 1.0 if snowy else 0.0
		return
	if snowy:
		snow_w = clampf(snow_w + dt / fade, 0.0, 1.0)
	else:
		snow_w = clampf(snow_w - dt / fade, 0.0, 1.0)


## The snow flakes now: [{at: Vector2, px: 1|2, col: Color}], capped; [] unless
## it is snowing on a snow map. They fall, sway and blow sideways with the wind.
func snow_now() -> Array:
	var out: Array = []
	if not Look.effects or main == null:
		return out
	if active_kind() != "snow" or not snow_allowed():
		return out
	var inten := intensity()
	if inten <= 0.0:
		return out
	var s := part("snow")
	var view := view_rect()
	var area := view.grow(maxf(float(s.get("margin_px", 16.0)), 0.0))
	var fmin := float(s.get("fall_min", 14.0))
	var fmax := maxf(float(s.get("fall_max", 30.0)), fmin)
	var sway := float(s.get("sway_px", 3.0))
	var sway_s := maxf(float(s.get("sway_s", 1.8)), 0.1)
	var blow := float(s.get("wind_px_s", 10.0))
	var a := float(s.get("alpha", 0.85)) * inten
	var n := mini(maxi(int(s.get("flakes", 56)), 0), maxi(int(s.get("cap", 64)), 0))
	for i in n:
		var h1 := _r01(i * 43 + 23)
		var h2 := _r01(i * 59 + 31)
		var h3 := _r01(i * 89 + 7)
		var fall := lerpf(fmin, fmax, h3)
		var x := area.position.x + fposmod(h1 * area.size.x + t * (blow + 6.0 * h3), maxf(area.size.x, 1.0))
		var y := area.position.y + fposmod(h2 * area.size.y + t * fall, maxf(area.size.y, 1.0))
		var sx := x + sin(t * TAU / sway_s + h3 * TAU * 3.0) * sway
		var col: Color = SNOW_A if h3 > 0.3 else SNOW_B
		out.append({"at": Vector2(floorf(sx), floorf(y)), "px": 2 if h3 > 0.72 else 1,
			"col": Color(col, a)})
	return out


## How much snow lies on the roofs now (0..1; tests).
func snow_weight() -> float:
	if not Look.motion():
		return 1.0 if (active_kind() == "snow" and intensity() > 0.0 and snow_allowed()) else 0.0
	return snow_w


## The snow caps on the roofs of the buildings on screen now: [{rect: Rect2
## world px, col: Color}], capped; [] unless it is snowing on a snow map and
## snow has settled. The caps follow each building sprite's own skyline (the
## topmost opaque pixel of every column, read once and cached per type).
func caps_now() -> Array:
	var out: Array = []
	if not Look.effects or main == null:
		return out
	if active_kind() != "snow" or not snow_allowed():
		return out
	var w := snow_weight()
	if w <= 0.02:
		return out
	if main.get("model") == null:
		return out
	var s := part("snow")
	var alpha := float(s.get("cap_alpha", 0.9)) * w
	var view := view_rect().grow(maxf(float(s.get("cap_margin_px", 8.0)), 0.0))
	var max_b := maxi(int(s.get("cap_max_buildings", 48)), 0)
	var cap_rects := maxi(int(s.get("cap_rects", 600)), 0)
	var cat = main.get("catalog")
	var all: Dictionary = main.model.buildings_view()
	var roofs := 0
	for id in all:
		if roofs >= max_b or out.size() >= cap_rects:
			break
		var info: Dictionary = all[id]
		var type_id := str(info.get("type", ""))
		if type_id == "" or type_id == "site":
			continue
		if cat != null:
			var ty: Dictionary = cat.get_type(type_id)
			if bool(ty.get("wall", false)) or bool(ty.get("autotile", false)):
				continue   # walls and flat pieces (roads, ponds) have no roof
		var rect := Rect2(Vector2(info.origin * TILE), Vector2(info.size) * TILE)
		if not view.intersects(rect):
			continue
		roofs += 1
		var tr := _top_runs(type_id)
		var spans: Array = tr.get("spans", [])
		var iw := int(tr.get("w", 0))
		var ih := int(tr.get("h", 0))
		if spans.is_empty() or iw <= 0 or ih <= 0:
			# No sprite pixels to read (a type without art): a band on the top edge.
			out.append({"rect": Rect2(rect.position + Vector2(2, 0), Vector2(maxf(rect.size.x - 4.0, 2.0), 1)),
				"col": Color(CAP_COL, alpha * 0.8)})
			continue
		var sx: float = rect.size.x / float(iw)
		var sy: float = rect.size.y / float(ih)
		for sp in spans:
			if out.size() >= cap_rects:
				break
			var x0: float = rect.position.x + floorf(float(sp[0]) * sx)
			var x1: float = rect.position.x + ceilf(float(sp[1]) * sx)
			var y: float = rect.position.y + floorf(float(sp[2]) * sy)
			var h: float = maxf(roundf(sy), 1.0)
			out.append({"rect": Rect2(x0, y, maxf(x1 - x0, 1.0), h), "col": Color(CAP_COL, alpha)})
			if bool(sp[3]) and out.size() < cap_rects:
				out.append({"rect": Rect2(x0, y + h, maxf(x1 - x0, 1.0), h),
					"col": Color(CAP_COL, alpha * 0.45)})
	return out


## The skyline of building type `type_id`'s base sprite: spans of columns that
## share the topmost opaque pixel row: [[x0, x1, y, deep], ...] in sprite
## pixels (x1 exclusive, deep = the pixel under the top one is opaque too),
## plus the sprite's w and h. Cached once per type.
func _top_runs(type_id: String) -> Dictionary:
	if _runs_cache.has(type_id):
		return _runs_cache[type_id]
	var res := {"w": 0, "h": 0, "spans": []}
	_runs_cache[type_id] = res
	var cat = main.get("catalog") if main != null else null
	if cat == null:
		return res
	var art := str(cat.sprite_of(type_id))
	if art == "" or not ResourceLoader.exists(BUILDING_DIR + art + ".png"):
		return res
	var tex = load(BUILDING_DIR + art + ".png")
	if not (tex is Texture2D):
		return res
	var img: Image = tex.get_image()
	if img == null:
		return res
	if img.is_compressed():
		img.decompress()
	var iw := img.get_width()
	var ih := img.get_height()
	if iw <= 0 or ih <= 0:
		return res
	var spans: Array = []
	var cur: Array = []
	for x in iw:
		var top := -1
		for y in ih:
			if img.get_pixel(x, y).a > 0.35:
				top = y
				break
		if top < 0:
			if not cur.is_empty():
				spans.append(cur)
				cur = []
			continue
		var deep: bool = top + 1 < ih and img.get_pixel(x, top + 1).a > 0.35
		if not cur.is_empty() and int(cur[2]) == top and bool(cur[3]) == deep and int(cur[1]) == x:
			cur[1] = x + 1
		else:
			if not cur.is_empty():
				spans.append(cur)
			cur = [x, x + 1, top, deep]
	if not cur.is_empty():
		spans.append(cur)
	res["w"] = iw
	res["h"] = ih
	res["spans"] = spans
	return res


# --- Wind you can see (W6) ---------------------------------------------------

## The visible wind now: [{at: Vector2, len: int, speck: bool, col: Color}],
## capped; [] unless it blows (rain, storm, snow). Thin pale streaks racing
## across the view with the blown specks between them.
func wind_now() -> Array:
	var out: Array = []
	if not Look.effects or main == null:
		return out
	if not wind_on():
		return out
	var inten := intensity()
	if inten <= 0.0:
		return out
	var wi := part("wind")
	var view := view_rect()
	var area := view.grow(maxf(float(wi.get("margin_px", 24.0)), 0.0))
	var streaks := maxi(int(wi.get("streaks", 7)), 0)
	var specks := maxi(int(wi.get("specks", 9)), 0)
	var total := mini(streaks + specks, maxi(int(wi.get("cap", 16)), 0))
	var lens: Array = wi.get("streak_len", [4, 9])
	var l0 := float(lens[0]) if lens.size() > 0 else 4.0
	var l1 := maxf(float(lens[1]) if lens.size() > 1 else 9.0, l0)
	var smin := float(wi.get("speed_min", 120.0))
	var smax := maxf(float(wi.get("speed_max", 200.0)), smin)
	for i in total:
		var h1 := _r01(i * 47 + 3)
		var h2 := _r01(i * 61 + 9)
		var h3 := _r01(i * 73 + 5)
		if i >= streaks:
			var sx := area.position.x + fposmod(h1 * area.size.x + t * smax * (0.8 + 0.4 * h3), maxf(area.size.x, 1.0))
			var sy := area.position.y + fposmod(h2 * area.size.y + t * (6.0 + 8.0 * h3), maxf(area.size.y, 1.0))
			out.append({"at": Vector2(floorf(sx), floorf(sy)), "len": 1, "speck": true,
				"col": Color(WIND_SPECK, float(wi.get("speck_alpha", 0.45)) * inten)})
		else:
			var spd := lerpf(smin, smax, h3)
			var ln := maxi(int(lerpf(l0, l1, h2)), 2)
			var x := area.position.x + fposmod(h1 * area.size.x + t * spd, maxf(area.size.x, 1.0))
			var y := area.position.y + fposmod(h2 * area.size.y + t * 4.0, maxf(area.size.y, 1.0))
			out.append({"at": Vector2(floorf(x), floorf(y)), "len": ln, "speck": false,
				"col": Color(WIND_STREAK, float(wi.get("streak_alpha", 0.32)) * inten)})
	return out


# --- Thunderstorm lightning ----------------------------------------------------

## True when the lightning is a real light (Lights = Full / Simple) rather than
## a screen flash (Lights = Off).
func flash_uses_light() -> bool:
	return Look.lights and Look.real_lights()


## How strong the flash is right now: 1 at the trigger, fading to 0 over
## flash_s; 0 when there is no flash.
func flash_strength() -> float:
	var fs := maxf(float(part("storm").get("flash_s", 0.14)), 0.02)
	return clampf(flash_left / fs, 0.0, 1.0)


func _advance_flash(k: String, inten: float, dt: float, motion: bool) -> void:
	var s := part("storm")
	var min_gap := maxf(float(s.get("min_gap_s", 4.0)), 1.0)
	var max_gap := maxf(float(s.get("max_gap_s", 9.0)), min_gap)
	var storm_on := k == "storm" and inten > 0.0 and motion and Look.effects
	if flash_left > 0.0 and dt > 0.0:
		flash_left = maxf(flash_left - dt, 0.0)
	if storm_on:
		if flash_cd > 0.0 and dt > 0.0:
			flash_cd = maxf(flash_cd - dt, 0.0)
		if flash_cd <= 0.0 and flash_left <= 0.0:
			_trigger_flash(min_gap, max_gap)
	else:
		# No storm, or Reduce motion: no flash and no pending thunder.
		flash_left = 0.0
		_thunder_left = -1.0
	if _thunder_left >= 0.0 and dt > 0.0:
		_thunder_left -= dt
		if _thunder_left <= 0.0:
			_thunder_left = -1.0
			_play_thunder()
	_show_flash(flash_strength())


func _trigger_flash(min_gap: float, max_gap: float) -> void:
	var s := part("storm")
	flash_left = maxf(float(s.get("flash_s", 0.14)), 0.02)
	flash_cd = _flash_rng.randf_range(min_gap, max_gap)
	flash_count += 1
	flash_times.append(t)
	var delay := maxf(float(s.get("thunder_delay_s", 0.25)), 0.0)
	if delay <= 0.0:
		_play_thunder()
	else:
		_thunder_left = delay


func _play_thunder() -> void:
	if main == null or not is_instance_valid(main):
		return
	var sfx = main.get("sfx")
	if sfx != null and sfx.has_method("play"):
		sfx.play("thunder")


## Show the flash at strength `s` (0 = none): the PointLight2D when the Lights
## level is Full or Simple, the screen rect when it is Off. Touches the light /
## the rect only when the mode or the strength changed (costs nothing between
## storms).
func _show_flash(s: float) -> void:
	var want := 0
	if s > 0.0:
		want = 1 if flash_uses_light() else 2
	if want == _flash_shown and (want == 0 or is_equal_approx(s, _flash_last)):
		return
	var was := _flash_shown
	_flash_shown = want
	_flash_last = s
	if want == 1:
		var sc := part("storm")
		var rad := maxf(float(sc.get("light_radius", 420.0)), 32.0)
		if flash_light != null:
			flash_light.position = view_rect().get_center().round()
			flash_light.texture_scale = rad / (float(flash_tex.get_width()) * 0.5)
			flash_light.energy = float(sc.get("light_energy", 1.6)) * s
			if not flash_light.visible:
				flash_light.visible = true
				flash_light.enabled = true
	else:
		if flash_light != null and (flash_light.visible or flash_light.enabled or flash_light.energy != 0.0):
			flash_light.energy = 0.0
			flash_light.visible = false
			flash_light.enabled = false
	if want == 2:
		var a := float(part("storm").get("screen_alpha", 0.42)) * s
		flash_rect.color = Color(FLASH_COL, a)
		flash_rect.visible = true
		var screen := get_viewport().get_visible_rect().size
		if flash_rect.size != screen:
			flash_rect.position = Vector2.ZERO
			flash_rect.size = screen
	elif flash_rect != null and flash_rect.visible:
		flash_rect.visible = false
		flash_rect.color = Color(FLASH_COL, 0.0)
	# While the light flash shows, night_lights leaves one of its real-light
	# slots free for it, so the Full / Simple pool stays within its cap.
	if want == 1 and was != 1:
		_set_nl_lightning(true)
	elif want != 1 and was == 1:
		_set_nl_lightning(false)


## Tell night_lights (if it is there) that the flash light takes a slot now.
func _set_nl_lightning(on: bool) -> void:
	if main == null or not is_instance_valid(main):
		return
	var dn = main.get("day_night")
	if dn == null or not is_instance_valid(dn):
		return
	var nl = dn.get("night_lights")
	if nl != null and is_instance_valid(nl) and nl.has_method("set_lightning"):
		nl.set_lightning(on)


# --- Sounds: the rain and wind loops through Sfx -------------------------------

func _apply_sounds(k: String, inten: float) -> void:
	if main == null or not is_instance_valid(main):
		return
	var sfx = main.get("sfx")
	if sfx == null or not sfx.has_method("set_loop"):
		return
	var lv := clampf(inten, 0.0, 1.0) if k != "" else 0.0
	var rain_lv := lv if (k == "rain" or k == "storm") else 0.0
	var wind_lv := lv if (k == "rain" or k == "storm" or k == "snow") else 0.0
	if not is_equal_approx(rain_lv, _loop_rain):
		_loop_rain = rain_lv
		sfx.set_loop("rain", rain_lv)
	if not is_equal_approx(wind_lv, _loop_wind):
		_loop_wind = wind_lv
		sfx.set_loop("wind", wind_lv)


# --- Drawing (one CanvasItem, plain rects + one fog texture) -------------------

## The world pixels the camera shows (the same rect the night looks use).
func view_rect() -> Rect2:
	if main == null or main.get("camera") == null:
		return Rect2(0, 0, 256, 256)
	var cam = main.camera
	return Rect2(Vector2(cam.cam), cam.visible_world())


func draw_view(ci: CanvasItem) -> void:
	drawn_streaks = 0
	drawn_splashes = 0
	drawn_fog = 0
	drawn_flakes = 0
	drawn_caps = 0
	drawn_wind = 0
	if not Look.effects or not enabled:
		return
	# Fog: the soft banks behind everything (one texture, one batch).
	for b in fog_now():
		if fog_tex != null:
			var r: float = float(b.r)
			ci.draw_texture_rect(fog_tex, Rect2((b.at as Vector2) - Vector2(r, r), Vector2(r, r) * 2.0), false,
				Color(b.col, float(b.alpha)))
			drawn_fog += 1
	# Snow caps on the roofs, then the flakes falling over them.
	for c in caps_now():
		ci.draw_rect(c.rect, c.col)
		drawn_caps += 1
	for f in snow_now():
		var px := int(f.px)
		ci.draw_rect(Rect2(f.at, Vector2(px, px)), f.col)
		drawn_flakes += 1
	# Rain streaks (the bottom pixel one to the right: the wind's slant).
	for s in rain_now():
		var at: Vector2 = s.at
		var ln := int(s.len)
		ci.draw_rect(Rect2(at, Vector2(1, ln)), s.col)
		if ln >= 4:
			ci.draw_rect(Rect2(at + Vector2(1, ln - 1), Vector2(1, 1)), s.col)
		drawn_streaks += 1
	for p in splashes_now():
		var pat: Vector2 = p.at
		var col: Color = p.col
		match int(p.frame):
			0:
				ci.draw_rect(Rect2(pat, Vector2(1, 1)), col)
			1:
				ci.draw_rect(Rect2(pat + Vector2(-1, 0), Vector2(3, 1)), col)
				ci.draw_rect(Rect2(pat + Vector2(0, -1), Vector2(1, 1)), col)
			_:
				ci.draw_rect(Rect2(pat + Vector2(-1, 0), Vector2(1, 1)), col)
				ci.draw_rect(Rect2(pat + Vector2(1, 0), Vector2(1, 1)), col)
		drawn_splashes += 1
	# The wind's streaks and specks over it all.
	for wi in wind_now():
		var wat: Vector2 = wi.at
		if bool(wi.speck):
			ci.draw_rect(Rect2(wat, Vector2(1, 1)), wi.col)
		else:
			ci.draw_rect(Rect2(wat, Vector2(int(wi.len), 1)), wi.col)
		drawn_wind += 1


# --- Textures (code-drawn once) ------------------------------------------------

## A smooth radial white disc (white with alpha 1 at the centre to 0 at the
## rim), the lightning light's texture.
static func _make_light_tex(size: int) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := size / 2.0
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - half, y + 0.5 - half).length() / half
			var a := clampf(1.0 - d, 0.0, 1.0)
			if a > 0.0:
				img.set_pixel(x, y, Color(DuskColours.WHITE, a))
	return ImageTexture.create_from_image(img)


## A soft round fog bank: white with a smooth alpha falloff to the rim.
static func _make_soft_tex(size: int) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := size / 2.0
	for y in size:
		for x in size:
			var d := Vector2((x + 0.5 - half) / half, (y + 0.5 - half) / half).length()
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			if a > 0.0:
				img.set_pixel(x, y, Color(DuskColours.WHITE, a))
	return ImageTexture.create_from_image(img)


## A fixed random number in 0..1 for pool index `n` (deterministic per run).
static func _r01(n: int) -> float:
	return float(absi(hash(n)) % 1000) / 1000.0
