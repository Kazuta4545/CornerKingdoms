extends "res://tests/test_base.gd"
## Dusk C-weather-fx (passover step 14): the PICTURE and SOUND of each weather
## kind on top of A-weather's rules (scripts/weather_fx.gd, data/weather.json
## "fx", sounds in assets/sfx made by tools/make_sfx.py, played by scripts/sfx.gd).
## Run: godot --headless --path . -s res://tests/test_dusk_weatherfx.gd
## Covers: off in a -s script (no fx node, no smoke lean); with Weather forced
## and each kind pinned the right effect draws (rain streaks + splashes + wind,
## fog banks, storm rain + lightning flash, snow flakes + roof caps on
## glacier_teeth only); every pool is capped; fog is thinner near a torch/light
## than far from it; the flash follows the Lights level (a PointLight2D flash at
## Full/Simple, a screen flash at Off), never more often than min_gap_s; Reduce
## motion stops the moving parts, the lightning and the flash but the overlays
## stay; Look.effects off draws no weather but the rules still run; the ground
## darkens in rain and returns to its old modulate afterwards; chimney, torch
## and smoker smoke lean only while the wind blows (rain / storm / snow); the
## three new sounds exist and play through Sfx (rain and wind loops follow the
## kind, thunder comes with the lightning).
## Uses user://test_dusk_weatherfx.cfg, never the real settings.

const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const TorchesScript := preload("res://scripts/torches.gd")
const IdleFxScript := preload("res://scripts/idle_fx.gd")
const SfxScript := preload("res://scripts/sfx.gd")
const DATA := "res://data/weather.json"
const FX_PATH := "res://scripts/weather_fx.gd"
const PATH := "user://test_dusk_weatherfx.cfg"
const TILE := 16.0

var cfg: Dictionary = {}
var fx_script: GDScript = null
var main: Node
var w: Node
var fx: Node
var ground_old := Color(DuskColours.WHITE)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	_cleanup()
	Look.reset()
	Look.touch_override = 0
	var raw = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	cfg = raw if raw is Dictionary else {}
	check(ResourceLoader.exists(FX_PATH), "scripts/weather_fx.gd exists")
	if ResourceLoader.exists(FX_PATH):
		fx_script = load(FX_PATH)
		check(fx_script != null, "weather_fx.gd loads")
	_test_data()
	if fx_script == null:
		finish("dusk weather fx tests")
		return

	# --- Off in a -s script unless forced -----------------------------------
	print("a -s script: off")
	check(Weather.forced == -1 and not Weather.on(), "weather off in a -s script")
	check(is_zero_approx(fx_script.wind_lean_px(0.5)), "off: the wind leans no smoke")
	main = await new_main()
	var off_w: Node = main.get_node_or_null("Weather")
	check(off_w != null and off_w.get("fx") == null, "weather off: no fx node is built")
	main.queue_free()
	await frames(2)

	# --- Forced on (the real game): meadow -----------------------------------
	Weather.forced = 1
	TorchesScript.forced = 1
	IdleFxScript.forced = 1
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	_prep(main)
	w = main.get_node("Weather")
	fx = w.get("fx")
	check(fx != null and bool(fx.enabled), "forced 1: Weather builds the weather fx node")
	if fx == null:
		_finish()
		return
	check(fx.layer != null and fx.view_node != null, "the fx canvas is built (one CanvasItem over the camera)")
	check(main.get("sfx") != null, "main has its Sfx")
	_town(main)
	_test_off()
	_test_rain()
	_test_fog()
	await _test_storm()
	await _test_look_off()
	await _test_sounds()
	_test_smoke()
	_test_meadow_snow()
	main.queue_free()
	await frames(2)

	# --- Snow on glacier_teeth (the ice map) ---------------------------------
	await _test_glacier()

	_finish()


func _finish() -> void:
	if main != null and is_instance_valid(main):
		main.queue_free()
		await frames(2)
	Weather.reset()
	TorchesScript.forced = -1
	IdleFxScript.forced = -1
	Village.forced = -1
	DayNight.forced = -1
	MapCatalog.pending_new = ""
	Look.reset()
	_cleanup()
	finish("dusk weather fx tests")


func _cleanup() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


## The headless main keeps its own clocks off the test's timings.
func _prep(m: Node) -> void:
	m.set_process(false)
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.research.set_process(false)
	m.dungeons.set_process(false)
	m.army.animate = false
	if m.get("day_night") != null:
		m.day_night.set_process(false)
	if m.get("ambience") != null:
		m.ambience.set_process(false)
	if m.get("idle_fx") != null:
		m.idle_fx.set_process(false)
	if m.get("torches") != null:
		m.torches.set_process(false)
	if m.get("life_fx") != null:
		m.life_fx.set_process(false)
	var wn = m.get_node_or_null("Weather")
	if wn != null and wn.get("fx") != null:
		wn.fx.set_process(false)


## A Keep, a Manor and Houses around the player's start, the camera on them:
## chimneys to smoke and roofs to cap.
func _town(m: Node) -> void:
	for r in ["wood", "stone", "food", "gold"]:
		m.economy.resources.stock[r] = 9999.0
	m.territory.bonus = 60.0
	var st: Array = m.map_data.start_camera_tile
	var k := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	m.economy.try_place(m.catalog.get_type("keep"), k)
	var want := ["house", "manor", "house"]
	var placed := 0
	for ring in range(3, 9):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if placed >= want.size() or maxi(absi(dx), absi(dy)) != ring:
					continue
				if m.economy.try_place(m.catalog.get_type(want[placed]), k + Vector2i(dx, dy)) == "":
					placed += 1
	m.camera.jump_to(Vector2(k) * TILE + Vector2(16, 16))
	check(placed >= 2, "town buildings for the smoke and cap checks (%d)" % placed)


func _sfx_level(sfx: Node, key: String) -> float:
	return float(sfx.loop_levels.get(key, 0.0))


# --- The data ----------------------------------------------------------------

func _test_data() -> void:
	print("data/weather.json fx")
	var f = cfg.get("fx", {})
	check(f is Dictionary, "fx is a section of data/weather.json")
	if not (f is Dictionary):
		return
	for sec in ["rain", "fog", "storm", "snow", "wind"]:
		check(f.get(sec) is Dictionary, "fx.%s is a section" % sec)
	if not (f.get("storm") is Dictionary and f.get("snow") is Dictionary and f.get("wind") is Dictionary
			and f.get("rain") is Dictionary and f.get("fog") is Dictionary):
		return
	check(int(f.rain.far_count) + int(f.rain.near_count) <= int(f.rain.cap), "the rain pool fits its cap")
	check(int(f.rain.far_count) > 0 and int(f.rain.near_count) > 0, "rain streaks at two depths")
	check(float(f.rain.ground_darken) > 0.0 and float(f.rain.ground_darken) < 0.5,
		"the ground darkens a little in rain (%.2f)" % float(f.rain.ground_darken))
	check(int(f.fog.banks) <= int(f.fog.cap), "the fog banks fit their cap")
	check(float(f.fog.alpha) > 0.0 and float(f.fog.alpha) < 0.5, "the fog bank alpha is soft (%.2f)" % float(f.fog.alpha))
	check(float(f.fog.thin_floor) > 0.0 and float(f.fog.thin_floor) < 1.0, "fog thins near a light but never vanishes")
	check(float(f.storm.min_gap_s) >= 3.0, "lightning never more than once every few seconds (%.1f s)" % float(f.storm.min_gap_s))
	check(float(f.storm.max_gap_s) >= float(f.storm.min_gap_s), "the storm flash gap is a span")
	check(float(f.storm.flash_s) > 0.0 and float(f.storm.flash_s) < 0.5, "a flash is brief (%.2f s)" % float(f.storm.flash_s))
	check(int(f.snow.flakes) <= int(f.snow.cap), "the snow flakes fit their cap")
	check(float(f.snow.cap_fade_s) >= 2.0, "snow caps grow in over seconds (%.1f s)" % float(f.snow.cap_fade_s))
	check(int(f.wind.streaks) + int(f.wind.specks) <= int(f.wind.cap), "the wind pool fits its cap")
	check(float(f.wind.lean_px) >= 2.0, "the wind leans smoke by a few px (%.1f)" % float(f.wind.lean_px))
	check(f.has("info"), "the fx section says what its numbers mean")


# --- Clear -------------------------------------------------------------------

func _test_off() -> void:
	print("clear: no weather drawn")
	Weather.pinned = ""
	w.load_time(0.0)
	fx.advance(0.016)
	check(fx.active_kind() == "", "clear: no kind")
	check(fx.rain_now().is_empty() and fx.splashes_now().is_empty() and fx.fog_now().is_empty()
		and fx.snow_now().is_empty() and fx.wind_now().is_empty() and fx.caps_now().is_empty(),
		"clear: nothing weather is drawn")
	check(is_zero_approx(fx.flash_strength()) and fx.flash_count == 0, "clear: no lightning")
	var terrain = main.view.get("terrain")
	check(terrain != null, "the view has its terrain node")
	if terrain != null:
		ground_old = terrain.modulate
	check(terrain != null and terrain.modulate == ground_old, "clear: the ground is as it was")


# --- Rain --------------------------------------------------------------------

func _test_rain() -> void:
	print("rain: streaks, splashes, wet ground, wind")
	Weather.pinned = "rain"
	fx.advance(0.016)
	var terrain = main.view.get("terrain")
	var r: Dictionary = cfg.fx.rain
	var streaks: Array = fx.rain_now()
	check(streaks.size() > 0, "rain: streaks draw (%d)" % streaks.size())
	check(streaks.size() <= int(r.cap), "rain: streaks capped (%d <= %d)" % [streaks.size(), int(r.cap)])
	check(streaks.size() == mini(int(r.far_count) + int(r.near_count), int(r.cap)),
		"rain: the pool is drawn whole (%d)" % streaks.size())
	var far := 0
	var near := 0
	var on_view := true
	var lens_ok := true
	var cols_ok := true
	var view: Rect2 = fx.view_rect().grow(float(r.margin_px) + 1.0)
	for s in streaks:
		if bool(s.near):
			near += 1
		else:
			far += 1
		if not view.has_point(s.at):
			on_view = false
		if int(s.len) != (int(r.near_len) if bool(s.near) else int(r.far_len)):
			lens_ok = false
		if not (s.col is Color) or (s.col as Color).a <= 0.0:
			cols_ok = false
	check(far > 0 and near > 0, "rain: streaks at two depths (far %d, near %d)" % [far, near])
	check(on_view, "rain: every streak is on the camera's view")
	check(lens_ok, "rain: far and near streaks have their own lengths")
	check(cols_ok, "rain: every streak has a colour and an alpha")
	var splashes: Array = fx.splashes_now()
	check(splashes.size() > 0 and splashes.size() <= int(r.cap), "rain: splashes draw, capped (%d)" % splashes.size())
	check(fx.fog_now().is_empty() and fx.snow_now().is_empty() and fx.caps_now().is_empty(),
		"rain: no fog banks and no snow")
	var wind: Array = fx.wind_now()
	check(wind.size() > 0 and wind.size() <= int(cfg.fx.wind.cap),
		"rain: the wind shows (%d, capped at %d)" % [wind.size(), int(cfg.fx.wind.cap)])
	# The streaks fall
	var first_at: Vector2 = streaks[0].at
	fx.advance(0.1)
	var later: Array = fx.rain_now()
	check(not later.is_empty() and (later[0].at as Vector2) != first_at, "rain: the streaks fall (they moved over 0.1 s)")
	# The ground is a little darker while it rains
	check(terrain != null and terrain.modulate.v < ground_old.v,
		"rain: the ground darkens (%.2f < %.2f)" % [terrain.modulate.v if terrain != null else 1.0, ground_old.v])
	check(terrain != null and terrain.modulate.r == terrain.modulate.g and terrain.modulate.a == ground_old.a,
		"rain: only the terrain's brightness changes")
	check(is_equal_approx(terrain.modulate.v, ground_old.v * (1.0 - float(r.ground_darken)))
		if terrain != null else false, "rain: darkened by ground_darken")
	# Clear again: the ground returns to its old value
	Weather.pinned = ""
	fx.advance(0.016)
	check(terrain != null and terrain.modulate == ground_old, "clear again: the ground is back to its old value")
	check(fx.rain_now().is_empty() and fx.wind_now().is_empty(), "clear again: no streaks and no wind")


# --- Fog ---------------------------------------------------------------------

func _test_fog() -> void:
	print("fog: drifting banks that thin near torches and lights")
	Weather.pinned = "fog"
	fx.advance(0.016)
	var f: Dictionary = cfg.fx.fog
	var banks: Array = fx.fog_now()
	check(banks.size() > 0, "fog: banks draw (%d)" % banks.size())
	check(banks.size() <= int(f.cap), "fog: banks capped (%d <= %d)" % [banks.size(), int(f.cap)])
	check(fx.rain_now().is_empty() and fx.splashes_now().is_empty() and fx.snow_now().is_empty()
		and fx.wind_now().is_empty(), "fog: no rain, no wind streaks, no snow")
	var terrain = main.view.get("terrain")
	check(terrain != null and terrain.modulate == ground_old, "fog: the ground stays dry")
	var at0: Vector2 = banks[0].at
	fx.advance(0.5)
	var banks2: Array = fx.fog_now()
	check(not banks2.is_empty() and (banks2[0].at as Vector2) != at0, "fog: the banks drift")
	# Thinner near a torch than far from it
	var pts: Array = fx.light_points()
	check(pts.size() > 0, "fog: torch and light positions are read (%d)" % pts.size())
	var torch_pos := Vector2.ZERO
	var tor = main.get("torches")
	if tor != null and tor.get("active") != null and not (tor.active as Array).is_empty():
		torch_pos = tor.active[0].pos
	elif not pts.is_empty():
		torch_pos = pts[0]
	var far_pos := Vector2(torch_pos.x + 4000.0, torch_pos.y + 4000.0)
	var near_f: float = fx.fog_thin(torch_pos)
	var far_f: float = fx.fog_thin(far_pos)
	check(near_f < far_f, "fog: thinner near a torch than far from it (%.2f < %.2f)" % [near_f, far_f])
	check(near_f <= float(f.thin_floor) + 0.01, "fog: at the torch it thins to the floor (%.2f)" % near_f)
	check(is_equal_approx(far_f, 1.0), "fog: away from every light it is full (%.2f)" % far_f)
	# Every bank's alpha is its base alpha thinned by the lights around its centre
	var base_a := float(f.alpha) * Weather.intensity()
	var thin_ok := true
	var under_base := true
	for b in banks2:
		if float(b.alpha) > base_a + 0.0001:
			under_base = false
		if absf(float(b.alpha) - base_a * fx.fog_thin(b.at)) > 0.001:
			thin_ok = false
	check(under_base and thin_ok, "fog: a bank's alpha is its base alpha thinned by the lights near its centre")
	Weather.pinned = ""
	fx.advance(0.016)


# --- Storm -------------------------------------------------------------------

func _test_storm() -> void:
	print("storm: rain, lightning at Full/Simple/Off, gap, reduce motion, thunder")
	Weather.pinned = "storm"
	Look.lights = true
	Look.lights_level = "full"
	Look.lights_now = "full"
	fx.flash_count = 0
	fx.flash_times.clear()
	fx.advance(0.0)
	check(not fx.rain_now().is_empty() and not fx.splashes_now().is_empty() and not fx.wind_now().is_empty(),
		"storm: rain, splashes and wind draw with it")
	check(fx.fog_now().is_empty() and fx.snow_now().is_empty(), "storm: no fog and no snow")
	var min_gap := float(cfg.fx.storm.min_gap_s)
	var max_gap := float(cfg.fx.storm.max_gap_s)
	var fl = fx.flash_light
	check(fl is PointLight2D, "the storm has its flash light (a PointLight2D)")
	# Full: the first flash within max_gap, a light flash
	var stepped := 0.0
	var guard := 0
	while fx.flash_count < 1 and guard < 4000:
		fx.advance(0.02)
		stepped += 0.02
		guard += 1
	check(fx.flash_count >= 1, "storm: lightning flashes")
	check(stepped <= max_gap + 0.05, "storm: the first flash came within max_gap (%.2f s of %.1f)" % [stepped, max_gap])
	var saw_light := false
	var saw_screen := false
	var max_e := 0.0
	for i in 40:
		if fx.flash_strength() > 0.0:
			if fl != null and fl.visible and fl.enabled and fl.energy > 0.0:
				saw_light = true
			if fl != null:
				max_e = maxf(max_e, fl.energy)
			if fx.flash_rect != null and fx.flash_rect.visible and fx.flash_rect.color.a > 0.0:
				saw_screen = true
		fx.advance(0.01)
	check(fx.flash_uses_light(), "Full: the flash is a light")
	check(saw_light and not saw_screen, "Full: the lightning is a PointLight2D flash, not a screen flash")
	check(max_e > 0.0, "Full: the flash light carries energy (%.2f)" % max_e)
	check(is_zero_approx(fx.flash_strength()) and (fl == null or not fl.visible), "Full: the flash ends within a moment")
	# Simple: a light flash too
	Look.lights_level = "simple"
	Look.lights_now = "simple"
	check(fx.flash_uses_light(), "Simple: the flash is a light too")
	var before: int = int(fx.flash_count)
	guard = 0
	while fx.flash_count == before and guard < 2000:
		fx.advance(0.02)
		guard += 1
	check(fx.flash_count > before, "Simple: the next flash comes")
	var simple_light := false
	for i in 30:
		if fx.flash_strength() > 0.0 and fl != null and fl.visible and fl.energy > 0.0:
			simple_light = true
		fx.advance(0.01)
	check(simple_light, "Simple: the flash light shows")
	# Off: a screen flash instead
	Look.lights_level = "off"
	Look.lights_now = "off"
	check(not fx.flash_uses_light(), "Off: the flash is a screen flash")
	before = fx.flash_count
	guard = 0
	while fx.flash_count == before and guard < 2000:
		fx.advance(0.02)
		guard += 1
	check(fx.flash_count > before, "Off: another flash comes")
	check(fx.flash_rect is ColorRect, "Off: the storm has its screen flash rect")
	var screen_a := 0.0
	var light_on := false
	for i in 40:
		if fx.flash_strength() > 0.0:
			if fx.flash_rect != null and fx.flash_rect.visible:
				screen_a = maxf(screen_a, fx.flash_rect.color.a)
			if fl != null and (fl.visible or fl.energy > 0.0):
				light_on = true
		fx.advance(0.01)
	check(screen_a > 0.0 and screen_a <= float(cfg.fx.storm.screen_alpha) + 0.001,
		"Off: a short screen flash shows (alpha %.2f)" % screen_a)
	check(not light_on, "Off: no PointLight2D flash at Lights = Off")
	check(fx.flash_rect != null and not fx.flash_rect.visible, "Off: the screen flash ends")
	# Never more often than min_gap_s
	Look.lights_level = "full"
	Look.lights_now = "full"
	guard = 0
	while fx.flash_count < 6 and guard < 40000:
		fx.advance(0.02)
		guard += 1
	check(fx.flash_count >= 6, "storm: it keeps flashing (%d flashes)" % fx.flash_count)
	var gap_ok := true
	for i in range(1, fx.flash_times.size()):
		if float(fx.flash_times[i]) - float(fx.flash_times[i - 1]) < min_gap - 0.001:
			gap_ok = false
	check(gap_ok, "storm: never more than once every min_gap (%.1f s)" % min_gap)
	# Thunder comes with the flash, through Sfx
	await frames(1)   # a fresh frame: Sfx's per-frame start limit resets
	var sfx = main.get("sfx")
	sfx.stop_all()   # the earlier (simulated) thunders: let the voices be free again
	sfx.clear_log()
	before = fx.flash_count
	guard = 0
	while fx.flash_count == before and guard < 2000:
		fx.advance(0.02)
		guard += 1
	for i in 60:
		fx.advance(0.02)
	check(sfx.count("thunder") >= 1, "storm: the lightning brings thunder through Sfx (%d)" % sfx.count("thunder"))
	check(sfx.played.has("thunder"), "storm: the thunder really starts")
	# Reduce motion: no flash (a darker sky only), the overlays stay still
	Look.reduce_motion = true
	before = fx.flash_count
	for i in 600:
		fx.advance(0.05)
	check(fx.flash_count == before, "Reduce motion: no lightning in 30 s of storm")
	check(is_zero_approx(fx.flash_strength()) and (fl == null or not fl.visible),
		"Reduce motion: no light flash at all")
	check(fx.flash_rect == null or not fx.flash_rect.visible, "Reduce motion: no screen flash either")
	check(Weather.kind() == "storm" and Weather.intensity() > 0.0, "Reduce motion: the storm (the darker sky) is still on")
	var s1: Array = fx.rain_now()
	check(not s1.is_empty(), "Reduce motion: the rain overlay still draws (%d streaks)" % s1.size())
	fx.advance(0.5)
	check(not fx.rain_now().is_empty() and (fx.rain_now()[0].at as Vector2) == (s1[0].at as Vector2),
		"Reduce motion: the streaks stand still")
	Look.reduce_motion = false
	Weather.pinned = ""
	fx.advance(0.016)


# --- Look.effects off --------------------------------------------------------

func _test_look_off() -> void:
	print("Look.effects off: no weather drawing, A-weather's rules still run")
	Weather.pinned = "rain"
	fx.advance(0.016)
	check(not fx.rain_now().is_empty(), "Effects on: the rain draws")
	Look.effects = false
	fx.advance(0.016)
	check(fx.rain_now().is_empty() and fx.splashes_now().is_empty() and fx.wind_now().is_empty(),
		"Effects off: no rain streaks, splashes or wind")
	var terrain = main.view.get("terrain")
	check(terrain != null and terrain.modulate == ground_old, "Effects off: the ground is not darkened")
	Weather.pinned = "fog"
	fx.advance(0.016)
	check(fx.fog_now().is_empty(), "Effects off: no fog banks")
	var before_flash: int = int(fx.flash_count)
	Weather.pinned = "storm"
	for i in 400:
		fx.advance(0.05)
	check(fx.flash_count == before_flash, "Effects off: no lightning flash")
	check(fx.rain_now().is_empty() and fx.wind_now().is_empty(), "Effects off: the storm draws no rain or wind")
	check(is_zero_approx(fx_script.wind_lean_px(0.5)), "Effects off: the wind does not lean smoke")
	var lf = main.get("life_fx")
	if lf != null:
		Weather.pinned = ""
		var calm_p := Vector2.INF
		var off_p := Vector2.INF
		for tt in 40:
			lf.set_time(0.05 * float(tt))
			var a0: Dictionary = lf._smoker_of(Vector2(120, 120), 7, 3.0, 0.65, 0.35, 1.1, 7.0, true)
			if float(a0.get("puff_f", -1.0)) >= 0.0:
				calm_p = a0.puff_at
				Weather.pinned = "rain"
				var a1: Dictionary = lf._smoker_of(Vector2(120, 120), 7, 3.0, 0.65, 0.35, 1.1, 7.0, true)
				off_p = a1.puff_at
				break
		check(calm_p != Vector2.INF and off_p == calm_p, "Effects off: the smoker's puff does not lean")
	Weather.pinned = "snow"
	fx.advance(0.016)
	check(fx.snow_now().is_empty() and fx.caps_now().is_empty(), "Effects off: no flakes and no caps")
	check(Weather.kind() == "snow" and is_equal_approx(Weather.intensity(), 1.0),
		"Effects off: A-weather's rules still run (kind snow, intensity 1)")
	Look.effects = true
	Weather.pinned = ""
	fx.advance(0.016)


# --- Sounds ------------------------------------------------------------------

func _test_sounds() -> void:
	print("sounds: rain, thunder and wind through Sfx")
	check(SfxScript.WEATHER_SOUNDS is Dictionary, "Sfx registers a WEATHER_SOUNDS list")
	if not (SfxScript.WEATHER_SOUNDS is Dictionary):
		return
	var keys: Dictionary = SfxScript.WEATHER_SOUNDS
	for k in ["rain", "thunder", "wind"]:
		check(keys.has(k), "WEATHER_SOUNDS has %s" % k)
		if not keys.has(k):
			continue
		check(not SfxScript.SOUNDS.has(k), "%s is not in the original 17 SOUNDS" % k)
		var path := "res://assets/sfx/%s.wav" % k
		var s = load(path) if ResourceLoader.exists(path) else null
		check(s is AudioStreamWAV, "%s.wav exists and loads" % k)
		if s is AudioStreamWAV:
			check(not s.stereo and s.mix_rate == 44100, "%s is mono 44100 Hz" % k)
		check(main.sfx.streams.get(k) != null, "Sfx has %s loaded" % k)
	check(not bool(keys.thunder.get("loop", false)), "thunder is a one-shot")
	check(bool(keys.rain.get("loop", false)) and bool(keys.wind.get("loop", false)), "rain and wind are loops")
	check(float(keys.thunder.db) <= -3.0, "thunder is quiet (%s dB)" % str(keys.thunder.db))
	check(float(keys.rain.db) <= -6.0 and float(keys.wind.db) <= -6.0,
		"the loops are quiet too (%s / %s dB)" % [str(keys.rain.db), str(keys.wind.db)])
	await frames(1)   # a fresh frame: Sfx's per-frame start limit resets
	var sfx = main.sfx
	sfx.stop_all()
	sfx.clear_log()
	check(sfx.play("thunder"), "thunder plays through Sfx")
	check(sfx.requests.has("thunder"), "thunder is logged by Sfx")
	# The loops follow the kind, on the SFX bus (the Sound slider)
	Weather.pinned = "rain"
	fx.advance(0.016)
	check(_sfx_level(sfx, "rain") > 0.0 and _sfx_level(sfx, "wind") > 0.0, "rain: the rain and wind loops play through Sfx")
	check(sfx.loop_playing("rain") and sfx.loop_playing("wind"), "rain: the loop players are running")
	check(sfx.loop_players.get("rain") != null and sfx.loop_players["rain"].bus == "SFX",
		"the rain loop is on the SFX bus (behind the Sound slider)")
	check(sfx.loop_players.get("wind") != null and sfx.loop_players["wind"].bus == "SFX",
		"the wind loop is on the SFX bus")
	# A world sound, like Sfx's other world sounds: silent while the game is
	# paused (the pause menu), back where it was on resume.
	paused = true
	await frames(1)
	var rp: AudioStreamPlayer = sfx.loop_players.get("rain")
	var wp: AudioStreamPlayer = sfx.loop_players.get("wind")
	check(rp != null and rp.stream_paused and wp != null and wp.stream_paused,
		"paused: the rain and wind loops are paused")
	paused = false
	await frames(1)
	check(rp != null and not rp.stream_paused and wp != null and not wp.stream_paused,
		"resumed: the rain and wind loops play again")
	check(sfx.loop_playing("rain") and sfx.loop_playing("wind"), "resumed: the loop players are still running")
	Weather.pinned = "storm"
	fx.advance(0.016)
	check(_sfx_level(sfx, "rain") > 0.0 and _sfx_level(sfx, "wind") > 0.0, "storm: rain and wind loops play")
	Weather.pinned = "snow"
	fx.advance(0.016)
	check(is_zero_approx(_sfx_level(sfx, "rain")) and _sfx_level(sfx, "wind") > 0.0, "snow: only the wind loop plays")
	check(not sfx.loop_playing("rain") and sfx.loop_playing("wind"), "snow: the rain loop stopped, the wind loop runs")
	Weather.pinned = "fog"
	fx.advance(0.016)
	check(is_zero_approx(_sfx_level(sfx, "rain")) and is_zero_approx(_sfx_level(sfx, "wind")),
		"fog: no rain or wind loop")
	Weather.pinned = ""
	fx.advance(0.016)
	check(not sfx.loop_playing("rain") and not sfx.loop_playing("wind"), "clear: the loops stop")
	check(sfx.voices.size() == SfxScript.WORLD_VOICES + SfxScript.UI_VOICES,
		"the loops live outside the 16 one-shot voices (%d)" % sfx.voices.size())


# --- Leaning smoke -----------------------------------------------------------

func _test_smoke() -> void:
	print("leaning smoke: only while the wind blows")
	var idf = main.get("idle_fx")
	check(idf != null and bool(idf.enabled), "idle_fx is on for the smoke check")
	if idf == null:
		return
	Weather.pinned = ""
	idf.set_time(1.0)
	var calm: Array = idf.smoke_now()
	check(calm.size() > 0, "chimney smoke shows (%d puffs)" % calm.size())
	for kind in ["rain", "storm", "snow"]:
		Weather.pinned = kind
		idf.set_time(1.0)
		var windy: Array = idf.smoke_now()
		check(windy.size() == calm.size(), "%s: the same puffs are drawn (%d / %d)" % [kind, windy.size(), calm.size()])
		var leaned := 0
		var backwards := 0
		for i in mini(calm.size(), windy.size()):
			var dx: float = (windy[i].at as Vector2).x - (calm[i].at as Vector2).x
			if dx > 0.0:
				leaned += 1
			if dx < 0.0:
				backwards += 1
		check(leaned > 0 and backwards == 0, "%s: the chimney puffs lean downwind (%d lean, %d against)" % [kind, leaned, backwards])
	Weather.pinned = "fog"
	idf.set_time(1.0)
	var foggy: Array = idf.smoke_now()
	var same := foggy.size() == calm.size()
	for i in mini(calm.size(), foggy.size()):
		if (foggy[i].at as Vector2) != (calm[i].at as Vector2):
			same = false
	check(same, "fog: no wind, the smoke stands up straight")
	Weather.pinned = ""
	check(is_zero_approx(fx_script.wind_lean_px(0.0)), "no lean at the start of a puff")
	Weather.pinned = "rain"
	check(fx_script.wind_lean_px(1.0) > 0.0 and fx_script.wind_lean_px(1.0) <= float(cfg.fx.wind.lean_px),
		"rain: the wind leans a full-grown puff by up to lean_px (%.1f)" % fx_script.wind_lean_px(1.0))
	Weather.pinned = ""
	# Torch smoke wisps
	var tor = main.get("torches")
	check(tor != null and not (tor.active as Array).is_empty(), "torches are on for the smoke check")
	if tor != null and not (tor.active as Array).is_empty():
		var tp: Vector2 = tor.active[0].pos
		var v := Rect2(tp - Vector2(120, 120), Vector2(240, 240))
		var calm_t: Array = tor.smoke_now(v, 1.0)
		check(calm_t.size() > 0, "torch smoke shows (%d wisps)" % calm_t.size())
		for kind in ["rain", "storm", "snow"]:
			Weather.pinned = kind
			var windy_t: Array = tor.smoke_now(v, 1.0)
			check(windy_t.size() == calm_t.size(), "%s: the same torch wisps are drawn" % kind)
			var tl := 0
			var tb := 0
			for i in mini(calm_t.size(), windy_t.size()):
				var dx: float = (windy_t[i].pos as Vector2).x - (calm_t[i].pos as Vector2).x
				if dx > 0.0:
					tl += 1
				if dx < 0.0:
					tb += 1
			check(tl > 0 and tb == 0, "%s: the torch wisps lean downwind (%d lean, %d against)" % [kind, tl, tb])
		Weather.pinned = "fog"
		var fog_t: Array = tor.smoke_now(v, 1.0)
		var tsame := fog_t.size() == calm_t.size()
		for i in mini(calm_t.size(), fog_t.size()):
			if (fog_t[i].pos as Vector2) != (calm_t[i].pos as Vector2):
				tsame = false
		check(tsame, "fog: the torch smoke stands up straight")
		Weather.pinned = ""
	# The smoker's puffs
	var lf = main.get("life_fx")
	check(lf != null, "life_fx is built")
	if lf != null:
		Weather.pinned = ""
		var mouth := Vector2(120, 120)
		var calm_p := Vector2.INF
		var windy_p := Vector2.INF
		for tt in 70:
			lf.set_time(0.05 * float(tt))
			var a0: Dictionary = lf._smoker_of(mouth, 7, 3.0, 0.65, 0.35, 1.1, 7.0, true)
			if float(a0.get("puff_f", -1.0)) >= 0.5:
				calm_p = a0.puff_at
				Weather.pinned = "rain"
				var a1: Dictionary = lf._smoker_of(mouth, 7, 3.0, 0.65, 0.35, 1.1, 7.0, true)
				windy_p = a1.puff_at
				break
		check(calm_p != Vector2.INF and windy_p.x > calm_p.x,
			"rain: the smoker's puff leans downwind (x %.0f -> %.0f)" % [calm_p.x, windy_p.x])
		Weather.pinned = "fog"
		var c1: Dictionary = lf._smoker_of(mouth, 7, 3.0, 0.65, 0.35, 1.1, 7.0, true)
		check(calm_p != Vector2.INF and (c1.puff_at as Vector2) == calm_p, "fog: the smoker's puff stands up straight")
		Weather.pinned = ""
		lf.set_time(0.0)


func _test_meadow_snow() -> void:
	print("meadow: snow draws nothing (the ice map only)")
	Weather.pinned = "snow"
	fx.advance(0.016)
	for i in 30:
		fx.advance(0.25)
	check(fx.snow_now().is_empty(), "meadow: no snow flakes")
	check(fx.caps_now().is_empty(), "meadow: no snow caps")
	check(fx.rain_now().is_empty() and fx.splashes_now().is_empty(), "meadow: no rain either")
	Weather.pinned = ""
	fx.advance(0.016)


# --- Snow on glacier_teeth ---------------------------------------------------

func _test_glacier() -> void:
	print("glacier_teeth: snow flakes, snow caps, wind")
	Weather.pinned = ""
	MapCatalog.pending_new = "glacier_teeth"
	main = await new_main()
	_prep(main)
	w = main.get_node("Weather")
	fx = w.get("fx")
	check(fx != null, "glacier: the weather fx node is built")
	if fx == null:
		return
	check(str(main.map_data.biome) == "tundra", "glacier_teeth is the tundra map (%s)" % str(main.map_data.biome))
	# A Keep and a House to carry the snow caps.
	var st: Array = main.map_data.start_camera_tile
	var k := Vector2i(int(st[0]) - 2, int(st[1]) - 2)
	main.model.place("house", k, Vector2i(main.catalog.get_type("house").size))
	main.model.place("keep", k + Vector2i(3, 0), Vector2i(main.catalog.get_type("keep").size))
	main.camera.jump_to(Vector2(k) * TILE + Vector2(32, 16))
	check(main.model.buildings_view().size() >= 2, "glacier: a Keep and a House stand for the cap check")
	Weather.pinned = "snow"
	w.load_time(1.0)
	fx.advance(0.016)
	var s: Dictionary = cfg.fx.snow
	var flakes: Array = fx.snow_now()
	check(flakes.size() > 0, "glacier snow: flakes fall (%d)" % flakes.size())
	check(flakes.size() <= int(s.cap), "glacier snow: flakes capped (%d <= %d)" % [flakes.size(), int(s.cap)])
	check(fx.rain_now().is_empty() and fx.splashes_now().is_empty(), "glacier snow: no rain streaks or splashes")
	check(fx.fog_now().is_empty(), "glacier snow: no fog")
	check(fx.wind_now().size() > 0 and fx.wind_now().size() <= int(cfg.fx.wind.cap), "glacier snow: the wind shows (%d)" % fx.wind_now().size())
	var at0: Vector2 = flakes[0].at
	fx.advance(0.4)
	check((fx.snow_now()[0].at as Vector2) != at0, "glacier snow: the flakes drift and fall")
	# The caps grow in over cap_fade_s on the roofs on screen.
	check(fx.snow_weight() > 0.0 and fx.snow_weight() < 1.0, "snow caps grow in (weight %.2f after a moment)" % fx.snow_weight())
	var guard := 0
	while fx.caps_now().is_empty() and guard < 400:
		fx.advance(0.05)
		guard += 1
	var caps: Array = fx.caps_now()
	check(caps.size() > 0, "glacier snow: snow caps draw on the building roofs (%d caps)" % caps.size())
	check(caps.size() <= int(s.cap_rects), "glacier snow: caps capped (%d <= %d)" % [caps.size(), int(s.cap_rects)])
	var buildings: Dictionary = main.model.buildings_view()
	var view: Rect2 = fx.view_rect().grow(float(s.cap_margin_px) + 2.0)
	var on_roof := true
	var cols_ok := true
	for c in caps:
		var rc: Rect2 = c.rect
		var inside := false
		for id in buildings:
			var info: Dictionary = buildings[id]
			var br := Rect2(Vector2(info.origin * TILE), Vector2(info.size) * TILE)
			if br.grow(1.0).encloses(rc) and view.intersects(br):
				inside = true
				break
		if not inside:
			on_roof = false
		if not (c.col is Color) or (c.col as Color).a <= 0.0:
			cols_ok = false
	check(on_roof, "glacier snow: every cap sits on a building roof on screen")
	check(cols_ok, "glacier snow: every cap has a colour and an alpha")
	guard = 0
	while fx.snow_weight() < 0.999 and guard < 1000:
		fx.advance(0.05)
		guard += 1
	check(is_equal_approx(fx.snow_weight(), 1.0), "glacier snow: the caps are full after cap_fade_s (weight %.2f)" % fx.snow_weight())
	var a_full := 0.0
	for c in fx.caps_now():
		a_full = maxf(a_full, (c.col as Color).a)
	check(a_full > 0.0 and a_full <= float(s.cap_alpha) + 0.001,
		"glacier snow: the cap alpha reaches cap_alpha (%.2f of %.2f)" % [a_full, float(s.cap_alpha)])
	# The snow stops: the caps melt away.
	Weather.pinned = ""
	w.load_time(1.0)   # the weather clock is clear again (Weather._kind = "")
	guard = 0
	while fx.snow_weight() > 0.0 and guard < 1000:
		fx.advance(0.05)
		guard += 1
	fx.advance(0.016)
	check(fx.caps_now().is_empty() and fx.snow_now().is_empty(), "glacier snow ends: no flakes, no caps")
	# Reduce motion: the overlays stay, still; the caps are there at once.
	Look.reduce_motion = true
	Weather.pinned = "snow"
	fx.advance(0.05)
	var fz: Array = fx.snow_now()
	check(fz.size() > 0, "Reduce motion: the snow overlay still draws (%d flakes)" % fz.size())
	var at_r: Vector2 = fz[0].at
	fx.advance(0.5)
	check(fx.snow_now().size() == fz.size() and (fx.snow_now()[0].at as Vector2) == at_r,
		"Reduce motion: the flakes stand still")
	check(is_equal_approx(fx.snow_weight(), 1.0), "Reduce motion: the caps are there at once")
	check(not fx.caps_now().is_empty(), "Reduce motion: the snow caps still draw")
	Look.reduce_motion = false
	Weather.pinned = ""
	fx.advance(0.016)
