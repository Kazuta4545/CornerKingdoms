extends "res://tests/test_base.gd"
## Stage L of the polish pass (cheap 2D light) and Dusk B-lights (K15: the real
## 2D lights, Auto / Full / Simple / Off). Run:
##   godot --headless --path . -s res://tests/test_lights.gd
## Covers: the glow layer (scripts/lights.gd: one CanvasItem, one atlas, added
## blend) follows the darkness (nothing by day, full at night); glows sit on the
## buildings the data lists (fires, torches, windows), never on a site or a farm,
## and only near the camera; fire flickers (glow sprites and real lights) and
## stands still under Reduce motion; Look.lights off = no glow, no pools, no lit
## windows; the Manor has lit windows; shadows fade with the night and go with
## Shadows off; nothing of it reaches the save.
## Dusk B-lights: the lights_pass data (16 / 6 / 0 real lights, 4 / 0 shadows,
## Dusk ramp colour names, the auto clock numbers); every light-giving building
## kind gives a source; the cap holds with 100 sources; shadows only on the
## nearest 4 fires at Full (never windows); Full real lights replace the shader
## pools, Simple has no shadows / occluders / normal maps, Off none of it; the
## stepped material on the world items and the unit rim (army) at night;
## normal maps wrapped at Full only; the Auto fallback on a fake clock (warm-up,
## 4 s window, > 25 ms, once per 10 s, never up, cap saved, one message line);
## a hand-picked level never auto-steps.
## The pixel compare (Off == the pre-lights look, day Full == Simple == Off,
## night Full/Simple differ) needs a window: tests/dusk_lights_shot.gd.

const DayNightScript := preload("res://scripts/day_night.gd")
const LightsScript := preload("res://scripts/lights.gd")
const Tex := preload("res://scripts/tex_cache.gd")
const Village := preload("res://scripts/village.gd")
const PATH := "user://test_lights.cfg"
const DATA := "res://data/day_night.json"

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Look.reset()
	var data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	_test_data(data)
	DayNightScript.forced = 1
	Village.forced = 1
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
	for n in ["caves", "raids", "research", "dungeons"]:
		main.get(n).set_process(false)
	await _test_layer()
	_test_sources()
	_test_flicker()
	_test_switch()
	_test_shadows()
	_test_save()
	_test_pass_data(data)
	_test_every_kind()
	_test_caps()
	_test_levels()
	_test_normals_and_rim()
	await _test_auto()
	DayNightScript.forced = -1
	Village.forced = -1
	Look.reset()
	Tex.normal_maps = false
	Tex.shadow_k = 1.0
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("lights tests")


func _test_data(d) -> void:
	check(d is Dictionary, "data/day_night.json reads")
	var lights: Dictionary = d.get("lights", {})
	for id in ["keep", "gate", "watchtower", "wolf_den", "camp_hall"]:
		check(lights.get(id) is Dictionary and bool(lights[id].get("fire", false)),
			"%s carries a fire light" % id)
	for id in ["house", "manor"]:
		check(lights.get(id) is Dictionary and not bool(lights[id].get("fire", false)),
			"%s carries a steady window light" % id)
	check((d.get("windows", {}) as Dictionary).get("manor") is Array, "the Manor has lit windows")
	check(d.get("camp_fire") is Dictionary, "neutral camps have a camp fire light")


## The world pixels the camera sees.
func _view() -> Rect2:
	return main.day_night.world_view()


## Place `type_id` near the start tile, inside the camera's view.
func _place(type_id: String) -> Vector2i:
	var t: Dictionary = main.catalog.get_type(type_id)
	var sz := Vector2i(t.size)
	var c: Array = main.map_data.start_camera_tile
	var centre := Vector2i(int(c[0]), int(c[1]))
	for ring in range(2, 9):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var at := centre + Vector2i(dx, dy)
				if main.model.place(type_id, at, sz) != GridModel.NO_BUILDING:
					return at
	return Vector2i(-1, -1)


func _at(t: float) -> void:
	main.day_night.load_time(t)
	main.day_night._update_look()


func _test_layer() -> void:
	print("the glow layer")
	var dn = main.day_night
	var gl = dn.get("glows")
	check(gl != null and gl.get_script() == LightsScript, "day_night owns a lights.gd glow layer")
	if gl == null:
		return
	check(gl.get_child_count() == 0, "one CanvasItem for every glow (no node per light)")
	check(gl.material is CanvasItemMaterial and gl.material.blend_mode == CanvasItemMaterial.BLEND_MODE_ADD,
		"the glows are ADDED over the darkness")
	check(gl.get_parent() == dn.overlay_layer and gl.get_index() < dn.overlay.get_index(),
		"on the overlay layer, under the lit windows")
	check(gl.atlas is Texture2D and gl.atlas.get_width() <= 256 and gl.atlas.get_height() <= 64,
		"one small atlas texture (%s)" % [gl.atlas.get_size() if gl.atlas else "none"])
	_place("keep")
	await process_frame
	_at(180.0)   # the middle of the day
	check(not gl.visible, "no glow by day")
	_at(480.0)   # the middle of the night
	check(gl.visible and is_equal_approx(gl.modulate.a, 1.0), "full glow at night (%.2f)" % gl.modulate.a)
	_at(390.0)   # the middle of dusk
	check(gl.visible and gl.modulate.a > 0.2 and gl.modulate.a < 0.9,
		"fading in at dusk (%.2f)" % gl.modulate.a)


func _test_sources() -> void:
	print("which buildings glow")
	var gl = main.day_night.glows
	if gl == null:
		return
	_at(480.0)
	var n0: int = gl.sources.size()
	check(n0 == 1, "the Keep's fire is the only glow so far (%d)" % n0)
	for id in ["farm", "woodcutter", "site"]:
		_place(id)
	_at(480.0)
	check(gl.sources.size() == n0, "a Farm, a Woodcutter and a site give no glow (%d)" % gl.sources.size())
	for id in ["house", "manor", "gate"]:
		check(_place(id).x >= 0, "a %s placed" % id)
	_at(480.0)
	check(gl.sources.size() == n0 + 3, "House, Manor and Gate add a glow each (%d)" % gl.sources.size())
	var whole := 0
	for s in gl.sources:
		if s.pos == s.pos.round():
			whole += 1
	check(whole == gl.sources.size(), "every glow sits on a whole pixel")
	for s in gl.sources:
		check(gl.regions.has(int(s.r)), "glow radius %d is in the atlas" % int(s.r))
	# Only near the camera: a building far outside the view gives none.
	var far := {"x": {"type": "keep", "origin": Vector2i(-400, -400), "size": Vector2i(4, 4)}}
	check(gl.collect(_view(), far).is_empty(), "a Keep far off screen gives no glow")
	var near := {"x": {"type": "keep", "origin": Vector2i(_view().get_center() / 16.0), "size": Vector2i(4, 4)}}
	check(gl.collect(_view(), near).size() == 1, "a Keep in view glows")
	# A neutral camp's fire, from camps.gd's own list.
	var camp := [{"origin": Vector2i(_view().get_center() / 16.0), "won": false}]
	check(gl.collect(_view(), {}, camp).size() == 1, "a neutral camp in view has its camp fire")
	camp[0]["won"] = true
	check(gl.collect(_view(), {}, camp).is_empty(), "a won camp's fire is out")


func _test_flicker() -> void:
	print("flicker")
	var gl = main.day_night.glows
	if gl == null:
		return
	var seen := {}
	var steady := {}
	for i in 12:
		_at(480.0 + i * 0.15)
		for s in gl.sources:
			var key := str(s.pos)
			if s.fire:
				seen[key] = seen.get(key, {})
				seen[key][snappedf(s.k, 0.01)] = true
			else:
				steady[snappedf(s.k, 0.01)] = true
	var flick := 0
	for k in seen:
		if seen[k].size() > 1:
			flick += 1
	check(flick >= 1, "fires flicker over 2 s (%d of %d)" % [flick, seen.size()])
	check(steady.keys() == [1.0], "windows glow steady (%s)" % [steady.keys()])
	Look.reduce_motion = true
	var under := {}
	for i in 12:
		_at(480.0 + i * 0.15)
		for s in gl.sources:
			under[snappedf(s.k, 0.01)] = true
	check(under.keys() == [1.0], "Reduce motion: nothing flickers (%s)" % [under.keys()])
	Look.reduce_motion = false


func _test_switch() -> void:
	print("Lights off")
	var dn = main.day_night
	var gl = dn.glows
	if gl == null:
		return
	# The S5 pools (the screen shader's) and the lit windows are the Off
	# level's look, exactly as before Dusk B-lights (K15: Off = the night
	# grade plus glow sprites, today's pools).
	Look.lights_now = "off"
	Look.revision += 1
	_at(480.0)
	check(int(dn.mat.get_shader_parameter("light_count")) > 0 and not dn.overlay.spots.is_empty(),
		"Off at night: pools and lit windows")
	Look.lights = false
	_at(480.0)
	check(not gl.visible, "Lights off: no glow")
	check(int(dn.mat.get_shader_parameter("light_count")) == 0, "Lights off: no warm pools")
	check(dn.overlay.spots.is_empty(), "Lights off: no lit windows")
	check(dn.layer.visible, "Lights off: the night itself stays")
	Look.lights = true
	_at(480.0)
	check(gl.visible, "Lights on again: the glow is back")
	# Full (Auto's desktop start): the real lights take over the pools from the
	# screen shader; the glow sprites of the chosen sources are skipped.
	Look.reset()
	_at(480.0)
	var nl = dn.get("night_lights")
	check(nl != null and int(dn.mat.get_shader_parameter("light_count")) == 0 and nl.shown_real > 0,
		"Full at night: real lights replace the shader pools (%d real)" % (nl.shown_real if nl != null else -1))
	Look.reset()
	# The Manor's four panes are among the lit windows.
	var manor := {"m": {"type": "manor", "origin": Vector2i(2, 2), "size": Vector2i(2, 2)}}
	check(dn.windows_of(manor).size() == 4, "the Manor lights 4 windows (%d)" % dn.windows_of(manor).size())


func _test_shadows() -> void:
	print("shadows")
	var dn = main.day_night
	_at(180.0)
	check(is_equal_approx(Tex.shadow_k, 1.0), "full shadows by day (%.2f)" % Tex.shadow_k)
	_at(480.0)
	check(is_equal_approx(Tex.shadow_k, 0.0), "no building shadows at night (%.2f)" % Tex.shadow_k)
	check(Tex.shadow_alpha() == 0.0 and Tex.contact_alpha() > 0.0,
		"at night a unit keeps a faint contact shadow (%.2f)" % Tex.contact_alpha())
	_at(390.0)
	check(Tex.shadow_k > 0.0 and Tex.shadow_k < 1.0, "half shadows at dusk (%.2f)" % Tex.shadow_k)
	var steps := {}
	for i in 600:
		_at(float(i))
		steps[Tex.shadow_k] = true
	check(steps.size() <= 3, "the shadow strength takes at most 3 steps (%s): few redraws" % [steps.keys()])
	_at(180.0)
	var before: int = dn.shadow_redraws
	_at(480.0)
	check(dn.shadow_redraws == before + 1, "a step redraws the cached world once")
	Look.shadows = false
	Look.revision += 1
	_at(180.0)
	check(Tex.shadow_alpha() == 0.0 and Tex.contact_alpha() == 0.0, "Shadows off: none at all")
	Look.shadows = true
	Look.revision += 1
	dn.set_enabled(false)
	check(is_equal_approx(Tex.shadow_k, 1.0) and is_equal_approx(Tex.shadow_alpha(), Tex.SHADOW_COLOR.a),
		"Day and night off: shadows exactly as before the pass")
	dn.set_enabled(true)


func _test_save() -> void:
	print("the save")
	_at(480.0)
	var on: Dictionary = main.collect_state()
	Look.lights = false
	Look.shadows = false
	_at(480.0)
	var off: Dictionary = main.collect_state()
	Look.lights = true
	Look.shadows = true
	check(JSON.stringify(on) == JSON.stringify(off), "the lights and shadows leave the save unchanged")
	check(not JSON.stringify(on).contains("glow"), "no glow key in the save")


# --- Dusk B-lights (K15) ------------------------------------------------------

func _test_pass_data(d: Dictionary) -> void:
	print("lights_pass data")
	var lp = d.get("lights_pass")
	check(lp is Dictionary, "data/day_night.json has lights_pass")
	if not (lp is Dictionary):
		return
	var mr: Dictionary = lp.get("max_real", {})
	var ms: Dictionary = lp.get("max_shadows", {})
	check(int(mr.get("full", 0)) == 16 and int(mr.get("simple", 0)) == 6,
		"K15: Full 16 real lights, Simple 6 (%s / %s)" % [mr.get("full"), mr.get("simple")])
	check(int(ms.get("full", 0)) == 4 and int(ms.get("simple", 0)) == 0,
		"K15: Full 4 shadow casters, Simple none (%s / %s)" % [ms.get("full"), ms.get("simple")])
	# Colours are Dusk ramp names: ember for fire, ice for the Frost Warden,
	# curse for the Night Pelt (K15/K16).
	var pal := LightsScript._read_palette("res://assets/palette/corner_kingdoms.gpl")
	check(pal.size() == 64, "the Dusk palette reads (%d colours)" % pal.size())
	var cols: Dictionary = lp.get("colors", {})
	for want in [["fire", "ember"], ["window", "ember"], ["ice", "ice"], ["curse", "curse"], ["lava", "ember"]]:
		var nm := str(cols.get(want[0], ""))
		check(nm.begins_with(want[1]) and pal.has(nm),
			"%s light is a Dusk %s ramp colour (%s)" % [want[0], want[1], nm])
	var au: Dictionary = lp.get("auto", {})
	check(is_equal_approx(float(au.get("warmup", 0.0)), 8.0) and is_equal_approx(float(au.get("window", 0.0)), 4.0)
		and is_equal_approx(float(au.get("threshold_ms", 0.0)), 25.0) and is_equal_approx(float(au.get("min_interval", 0.0)), 10.0),
		"K15 auto fallback: 8 s warm-up, 4 s window, 25 ms, at most once per 10 s")
	var mod: Dictionary = lp.get("modulate", {})
	var day_v: Array = mod.get("day", [1, 1, 1])
	var night_v: Array = mod.get("night", [1, 1, 1])
	check(float(day_v[0]) == 1.0 and float(night_v[0]) < 0.8 and float(night_v[2]) < 0.8,
		"the light pass darkens the world at night (day %s, night %s)" % [day_v, night_v])
	var gl0 = main.day_night.glows
	check(int(lp.get("wolf_radius", 0)) > 0 and gl0 != null and gl0.regions.has(int(lp.get("wolf_radius", 0))),
		"the wolf's glow radius %d is in the glow atlas" % int(lp.get("wolf_radius", 0)))
	var pp: Dictionary = d.get("palette_pass", {})
	check((pp.get("luts", {}) as Dictionary).has("night_lit") and FileAccess.file_exists(str(pp.luts.night_lit)),
		"the night_lit screen table exists (the palette pass while real lights are on)")


## Every light-giving building kind has a light: each kind in the data table
## that is a real building type is placed and gives a source at its centre.
func _test_every_kind() -> void:
	print("every light-giving building kind has a light")
	var dn = main.day_night
	var gl = dn.glows
	if gl == null:
		return
	var raw = JSON.parse_string(FileAccess.get_file_as_string("res://data/buildings.json"))
	var known := {}
	_collect_ids(raw, known)
	var defs: Dictionary = dn.cfg.get("lights", {})
	var placed_n := 0
	for id in defs:
		if not known.has(str(id)):
			check(false, "lights table names '%s' but no building type has that id" % id)
			continue
		var at := _place(str(id))
		check(at.x >= 0, "a %s placed at %s" % [id, at])
		if at.x < 0:
			continue
		placed_n += 1
		_at(480.0)
		var def: Dictionary = defs[id]
		var want := ((Vector2(at) + Vector2(main.catalog.get_type(str(id)).size) / 2.0) * 16.0
			+ Vector2(0, float(def.get("down", 0.0)))).round()
		var found := false
		for s in gl.sources:
			if s.pos.distance_to(want) < 0.5:
				found = true
				check(int(s.r) == int(def.get("radius", 0)), "%s light radius %d" % [id, int(s.r)])
				check(bool(s.fire) == bool(def.get("fire", false)), "%s fire=%s" % [id, str(s.fire)])
				if bool(def.get("fire", false)):
					check(s.light_color == gl.light_colors.get("fire"), "%s lights in ember" % id)
				else:
					check(s.light_color == gl.light_colors.get("window") and not bool(s.real_ok),
						"%s is a glow-only window light" % id)
				break
		check(found, "%s has a light source in the glow layer" % id)
	check(placed_n >= 5, "%d light-giving kinds placed from data/buildings.json" % placed_n)


func _collect_ids(v, out: Dictionary) -> void:
	if v is Dictionary:
		if v.has("id") and v.has("name"):
			out[str(v.id)] = true
		for k in v:
			_collect_ids(v[k], out)
	elif v is Array:
		for x in v:
			_collect_ids(x, out)


## The cap of 16 / 6 / 0 holds with 100 sources; the nearest win; shadows fall
## only on the nearest 4 fires at Full and never on windows.
func _test_caps() -> void:
	print("the caps with 100 sources")
	var lp: Dictionary = main.day_night.cfg.get("lights_pass", {})
	var srcs: Array = []
	for i in 100:
		var fire := i % 3 == 0
		var window := i % 5 == 0 and not fire
		srcs.append({"pos": Vector2(float(i * 10), float((i % 7) * 9)), "r": 16, "fire": fire,
			"kind": "window" if window else ("fire" if fire else "lamp"),
			"light_color": Color.WHITE, "real_ok": not window, "seed": i, "real": false, "shadow": false})
	var centre := Vector2(500, 30)
	var full := LightsScript.choose_real(srcs, centre, LightsScript.real_cap("full", lp), LightsScript.shadow_cap("full", lp))
	var simple := LightsScript.choose_real(srcs, centre, LightsScript.real_cap("simple", lp), LightsScript.shadow_cap("simple", lp))
	var off := LightsScript.choose_real(srcs, centre, LightsScript.real_cap("off", lp), LightsScript.shadow_cap("off", lp))
	check(full.size() == 16, "Full: 16 real lights out of 100 (%d)" % full.size())
	check(simple.size() == 6, "Simple: 6 real lights out of 100 (%d)" % simple.size())
	check(off.is_empty(), "Off: 0 real lights (%d)" % off.size())
	check(LightsScript.real_cap("full", lp) == 16 and LightsScript.real_cap("simple", lp) == 6 and LightsScript.real_cap("off", lp) == 0,
		"the caps are 16 / 6 / 0")
	# Nearest to the centre win.
	var dists: Array = []
	for p in full:
		dists.append((srcs[p.i].pos as Vector2).distance_to(centre))
	var sorted_ok := true
	for i in range(1, dists.size()):
		if dists[i] < dists[i - 1] - 0.001:
			sorted_ok = false
	check(sorted_ok, "the 16 nearest sources win (in distance order)")
	var best_other := 1e9
	for i in srcs.size():
		if not bool(srcs[i].real_ok):
			continue
		var in_full := false
		for p in full:
			if int(p.i) == i:
				in_full = true
		if not in_full:
			best_other = minf(best_other, (srcs[i].pos as Vector2).distance_to(centre))
	check(dists[-1] <= best_other + 0.001, "no closer source was left out (%.1f vs %.1f)" % [dists[-1], best_other])
	# Shadows: at most 4 at Full, only fires, and the nearest fires of the pick.
	var sh := 0
	var last_shadow_d := -1.0
	var only_fire := true
	for p in full:
		if not bool(p.shadow):
			continue
		sh += 1
		var s: Dictionary = srcs[p.i]
		if not bool(s.fire) or str(s.kind) == "window":
			only_fire = false
		var d := (s.pos as Vector2).distance_to(centre)
		if d < last_shadow_d - 0.001:
			check(false, "a farther fire casts a shadow than a nearer one")
		last_shadow_d = d
	check(sh == 4, "Full: exactly 4 fires cast shadows (%d)" % sh)
	check(only_fire, "only fire / torch sources cast shadows, never windows")
	var sh_simple := 0
	for p in simple:
		if bool(p.shadow):
			sh_simple += 1
	check(sh_simple == 0, "Simple: no shadows (%d)" % sh_simple)


## The levels on the real town: Full real lights replace the shader pools,
## Simple keeps no shadows / occluders / normal maps, Off none of it.
func _test_levels() -> void:
	print("the Full / Simple / Off levels")
	var dn = main.day_night
	var nl = dn.get("night_lights")
	check(nl != null and nl.get_parent() == dn, "day_night owns a night_lights.gd node")
	if nl == null:
		return
	check(nl.pool.size() == 16, "a pool of 16 PointLight2D (%d)" % nl.pool.size())
	Look.lights_level = "off"
	Look.lights_now = "off"
	Look.revision += 1
	_at(480.0)
	check(nl.shown_real == 0 and nl.shown_shadows == 0 and nl.shown_occluders == 0 and not nl.normals_on,
		"Off: no real light, shadow, occluder or normal map")
	check(int(dn.mat.get_shader_parameter("light_count")) > 0, "Off: the screen shader's pools are on")
	check(is_equal_approx(nl.modulate_now.r, 1.0) and is_equal_approx(nl.modulate_now.g, 1.0),
		"Off: no world darkening from the light pass")
	Look.lights_level = "simple"
	Look.lights_now = "simple"
	Look.revision += 1
	_at(480.0)
	check(nl.shown_real > 0 and nl.shown_real <= 6, "Simple: 1..6 real lights (%d)" % nl.shown_real)
	check(nl.shown_shadows == 0 and nl.shown_occluders == 0 and not nl.normals_on,
		"Simple: no shadows, no occluders, no normal maps")
	check(int(dn.mat.get_shader_parameter("light_count")) == 0, "Simple: the shader pools are off (real lights)")
	check(nl.modulate_now.r < 0.8, "Simple: the world is darkened at night (%.2f)" % nl.modulate_now.r)
	check(nl.step_items.size() > 0 and nl.rim_items.size() > 0,
		"Simple: the stepped light() material and the unit rim are applied (%d / %d)" % [nl.step_items.size(), nl.rim_items.size()])
	Look.lights_level = "full"
	Look.lights_now = "full"
	Look.revision += 1
	_at(480.0)
	check(nl.shown_real > 0 and nl.shown_real <= 16, "Full: 1..16 real lights (%d)" % nl.shown_real)
	check(nl.shown_shadows > 0 and nl.shown_shadows <= 4, "Full: 1..4 shadow casters (%d)" % nl.shown_shadows)
	check(nl.shown_occluders > 0, "Full: occluders from the footprints (%d)" % nl.shown_occluders)
	check(nl.normals_on, "Full: normal maps are on")
	check(Look.lights and Look.real_lights(), "Full: real lights flag")
	# At day the real lights are off (energy 0 / hidden) and the world is not darkened.
	_at(180.0)
	check(nl.shown_real == 0 and is_equal_approx(nl.modulate_now.r, 1.0),
		"day at Full: no real lights shown and no darkening")
	Look.reset()
	_at(480.0)


## Normal maps (Full only, via Tex.tex) and the 1 px unit rim at night.
func _test_normals_and_rim() -> void:
	print("normal maps and the unit rim")
	var dn = main.day_night
	var nl = dn.get("night_lights")
	if nl == null:
		return
	Look.lights_level = "full"
	Look.lights_now = "full"
	Look.revision += 1
	_at(480.0)
	check(Tex.normal_maps, "Full: Tex.normal_maps on")
	var plain = Tex._cache.get("res://assets/sprites/buildings/keep.png")
	var t := Tex.tex("res://assets/sprites/buildings/keep.png")
	check(t is CanvasTexture and t.normal_texture != null and t.diffuse_texture == plain,
		"Full: a building texture is a CanvasTexture with its normal map")
	var tn := Tex.tex("res://assets/sprites/objects/tree_standing.png")
	check(tn is CanvasTexture and tn.normal_texture != null, "Full: a tree texture has its normal map")
	# The normal map files exist for every building / tree / rock / unit sprite.
	var missing := 0
	for d in ["buildings", "objects", "units"]:
		var dir := DirAccess.open("res://assets/sprites/" + d)
		if dir == null:
			continue
		for f in dir.get_files():
			if f.ends_with(".png") and not FileAccess.file_exists("res://assets/sprites_n/%s/%s" % [d, f.get_basename() + "_n.png"]):
				missing += 1
	check(missing == 0, "every building / tree / rock / unit sprite has its *_n.png (%d missing)" % missing)
	var nm_img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/sprites_n/buildings/keep_n.png"))
	var keep_sp := Image.load_from_file(ProjectSettings.globalize_path("res://assets/sprites/buildings/keep.png"))
	check(nm_img != null and keep_sp != null and nm_img.get_size() == keep_sp.get_size(),
		"keep_n.png has the sprite's size")
	if nm_img != null:
		var c0 := nm_img.get_pixel(2, 2)
		var c1 := nm_img.get_pixel(nm_img.get_width() / 2, nm_img.get_height() / 4)
		check(c0 != c1 and nm_img.get_pixel(1, 1).a == 1.0, "the normal map has a roof slope (not one flat colour)")
	# The unit rim: the army CanvasItem has the rim shader at night, rim 0 by day.
	var army = main.army
	check(army.material == nl.rim_mat, "the army has the unit rim material at Full night")
	var rim_v := float(nl.rim_mat.get_shader_parameter("rim"))
	check(rim_v > 0.5, "the rim is strong at night (%.2f)" % rim_v)
	_at(180.0)
	check(is_equal_approx(float(nl.rim_mat.get_shader_parameter("rim")), 0.0), "the rim is 0 by day")
	# Simple: rim stays, normals go.
	Look.lights_level = "simple"
	Look.lights_now = "simple"
	Look.revision += 1
	_at(480.0)
	check(not Tex.normal_maps, "Simple: normal maps off")
	var tp := Tex.tex("res://assets/sprites/buildings/keep.png")
	check(not (tp is CanvasTexture) and tp == plain, "Simple: plain sprite textures")
	check(army.material == nl.rim_mat and float(nl.rim_mat.get_shader_parameter("rim")) > 0.5,
		"Simple: the unit rim stays")
	Look.lights_level = "off"
	Look.lights_now = "off"
	Look.revision += 1
	_at(480.0)
	check(army.material == null, "Off: the army draws with its plain material again")
	check(Tex.tex("res://assets/sprites/buildings/keep.png") == plain, "Off: plain sprite textures")
	Look.reset()
	_at(480.0)


## The Auto fallback on a fake slow clock: 8 s warm-up, the mean frame time over
## 4 s above 25 ms steps down one (Full -> Simple -> Off), at most once per
## 10 s, never back up; the cap is saved and one message line shows; a level
## picked by hand never auto-steps. Reduce motion stops the real lights' flicker.
func _test_auto() -> void:
	print("the Auto fallback")
	var dn = main.day_night
	var nl = dn.get("night_lights")
	if nl == null:
		return
	Look.reset()
	Look.touch_override = 0
	Look.apply(main.settings)   # Auto on the desktop start: Full
	check(Look.lights_level == "auto" and Look.lights_now == "full", "Auto starts at Full (desktop)")
	dn.set_process(false)   # the real _process would feed its own deltas
	nl.reset_auto()
	await frames(2)
	nl.reset_auto()
	# Fast frames through the warm-up (8 s) and a 4 s window: no step.
	var stepped := ""
	for i in 12 * 60:
		dn._auto_tick(1.0 / 60.0)
	check(Look.lights_now == "full", "12 s of fast frames: no step (full)")
	# Slow frames: the mean over a 4 s window is above 25 ms -> Simple.
	var steps: Array = []
	for i in 150:
		var before_lv: String = Look.lights_now
		dn._auto_tick(0.030)
		if Look.lights_now != before_lv:
			steps.append(Look.lights_now)
	check(steps == ["simple"], "mean over 4 s above 25 ms: Full steps down to Simple (%s)" % [steps])
	check(Look.lights_now == "simple" and Look.lights_cap == "simple", "the session is Simple; cap Simple")
	check(main.toolbar.status_text() == "Lights: Simple, to keep the game smooth",
		"one message line: '%s'" % main.toolbar.status_text())
	# Within 10 s of the step: no further step even with slow frames (the 8 s
	# warm-up starts over).
	steps = []
	for i in 300:   # 9 s at 30 ms
		var before_lv2: String = Look.lights_now
		dn._auto_tick(0.030)
		if Look.lights_now != before_lv2:
			steps.append(Look.lights_now)
	check(steps.is_empty() and Look.lights_now == "simple", "no second step within 10 s (%s)" % [steps])
	# Then a full warm-up and another slow window steps Simple -> Off, once.
	steps = []
	for i in 900:   # 27 s at 30 ms
		var before_lv3: String = Look.lights_now
		dn._auto_tick(0.030)
		if Look.lights_now != before_lv3:
			steps.append(Look.lights_now)
	check(steps == ["off"] and Look.lights_now == "off",
		"after 10 s and another slow window: Simple steps down to Off, once (%s)" % [steps])
	var saved_disk := SettingsStore.new(PATH)
	saved_disk.load_file()
	check(saved_disk.lights_cap == "off", "the reached cap is saved in settings.cfg (%s)" % saved_disk.lights_cap)
	# Never back up: fast frames for a long time change nothing.
	steps = []
	for i in 30 * 60:
		var before_lv4: String = Look.lights_now
		dn._auto_tick(1.0 / 60.0)
		if Look.lights_now != before_lv4:
			steps.append(Look.lights_now)
	check(steps.is_empty() and Look.lights_now == "off" and Look.lights_cap == "off", "never steps back up")
	check(nl.auto_tick(0.030) == "" and Look.lights_now == "off", "at Off there is nothing left to step to")
	# A level picked by hand turns Auto off: no stepping.
	Look.lights_level = "full"
	Look.lights_now = "full"
	Look.lights_cap = ""
	nl.reset_auto()
	steps = []
	for i in 20 * 60:
		var before_lv5: String = Look.lights_now
		dn._auto_tick(0.050)
		if Look.lights_now != before_lv5:
			steps.append(Look.lights_now)
	check(steps.is_empty() and Look.lights_now == "full", "a hand-picked Full never auto-steps")
	# A restart with a saved Simple cap starts Simple.
	check(Look.start_level("auto", "simple", false) == "simple" and Look.start_level("auto", "off", false) == "off",
		"Auto starts at the saved cap on the next launch")
	Look.reset()
	nl.reset_auto()
	# Reduce motion stops the real lights' 3-level flicker too.
	Look.lights_level = "full"
	Look.lights_now = "full"
	Look.revision += 1
	var seen := {}
	for i in 12:
		_at(480.0 + i * 0.15)
		if nl.shown_real > 0:
			seen[snappedf(nl.pool[0].energy / maxf(float(dn.values_at(dn.time).glow), 0.01), 0.01)] = true
	check(seen.size() > 1, "a fire light flickers over 2 s (%d levels)" % seen.size())
	Look.reduce_motion = true
	Look.revision += 1
	var under := {}
	for i in 12:
		_at(480.0 + i * 0.15)
		if nl.shown_real > 0:
			under[snappedf(nl.pool[0].energy / maxf(float(dn.values_at(dn.time).glow), 0.01), 0.01)] = true
	check(under.size() == 1, "Reduce motion: the real lights stop flickering (%d level)" % under.size())
	Look.reduce_motion = false
	Look.reset()
	_at(480.0)
	dn.set_process(true)
