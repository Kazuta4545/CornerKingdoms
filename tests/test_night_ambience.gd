extends "res://tests/test_base.gd"
## Night ambience per biome (Jamie, 2026-12-14; looks only):
##   meadow   fireflies: slow green dots, each a tiny green light (<= 24 on screen)
##   tundra   frost fairy essence: pale blue-white drifting, twinkling motes,
##            each a tiny cool light (<= 24)
##   volcanic lava pools glow at night through lights.gd's atlas (warm pools on
##            the map's lava tiles, capped, following the darkness)
## Chosen by the map's biome in data/biomes.json, never by map id. Nothing by
## day; off with Look.lights; motes stand still under Look.reduce_motion; one
## CanvasItem for the motes (scripts/night_fx.gd).
##   godot --headless --path . -s res://tests/test_night_ambience.gd

const DayNightScript := preload("res://scripts/day_night.gd")
const NightFxScript := preload("res://scripts/night_fx.gd")
const Village := preload("res://scripts/village.gd")
const PATH := "user://test_night_ambience.cfg"
const TILE := 16

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Look.reset()
	DayNightScript.forced = 1
	Village.forced = 1
	await _test_meadow()
	await _test_tundra()
	await _test_volcanic()
	await _test_biome_choice()
	DayNightScript.forced = -1
	Village.forced = -1
	Look.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("night ambience tests")


func make_main(map_id: String) -> Node:
	MapCatalog.pending_new = map_id
	var m: Node = await new_main()
	m.set_process(false)
	m.army.animate = false
	for n in ["caves", "raids", "research", "dungeons"]:
		m.get(n).set_process(false)
	return m


func _at(t: float) -> void:
	main.day_night.time = t
	main.day_night._update_look()


func _drop() -> void:
	if main != null:
		main.queue_free()
		main = null
		await frames(2)


func _test_meadow() -> void:
	print("meadow: fireflies at night (green dots, tiny lights, <= 24)")
	main = await make_main("meadow")
	var dn = main.day_night
	var fx = dn.get("night_fx")
	check(fx != null and fx.get_script() == NightFxScript, "day_night owns a night_fx.gd CanvasItem")
	if fx == null:
		await _drop()
		return
	check(fx.get_child_count() == 0, "one CanvasItem for all the motes (no node per mote)")
	check(fx.get_parent() == dn.overlay_layer, "on the overlay layer with the glows")
	check(str(main.map_data.biome) == "meadow" and fx.kind == "firefly", "biome meadow -> fireflies (%s)" % fx.kind)
	_at(180.0)
	check(not fx.visible, "nothing by day")
	_at(480.0)
	check(fx.visible and is_equal_approx(fx.modulate.a, 1.0), "fireflies at night, full strength")
	check(fx.motes.size() >= 1 and fx.motes.size() <= NightFxScript.MAX_MOTES,
		"%d fireflies on screen (<= %d)" % [fx.motes.size(), NightFxScript.MAX_MOTES])
	var cap: Array = fx.collect(Rect2(-4000, -4000, 8000, 8000))
	check(cap.size() <= NightFxScript.MAX_MOTES, "a view of the whole map is still capped at %d (%d)" % [NightFxScript.MAX_MOTES, cap.size()])
	# Colour: a green dot with a green halo (green above blue).
	var core: Color = NightFxScript.CORE.firefly
	var halo: Color = NightFxScript.HALO.firefly
	check(core.g > core.b and halo.g > halo.b, "firefly colours are green (core %s, halo %s)" % [core.to_html(false), halo.to_html(false)])
	_at(390.0)
	check(fx.visible and fx.modulate.a > 0.2 and fx.modulate.a < 0.9, "fading in at dusk (%.2f)" % fx.modulate.a)
	# Off with Look.lights.
	Look.lights = false
	_at(480.0)
	check(not fx.visible, "Look.lights off: no fireflies")
	Look.lights = true
	_at(480.0)
	check(fx.visible, "on again")
	# Reduce motion: they stand still (no drift, no glow pulse).
	Look.reduce_motion = true
	_at(480.0)
	var m0: Dictionary = fx.motes[0]
	var p0: Vector2 = fx.mote_pos(m0)
	var a0: float = fx.mote_alpha(m0)
	_at(483.0)
	check(fx.mote_pos(m0) == p0 and is_equal_approx(fx.mote_alpha(m0), a0), "under Reduce motion the fireflies stand still")
	Look.reduce_motion = false
	var moved := false
	for t in [480.0, 481.5, 483.0]:
		_at(t)
		if fx.mote_pos(m0) != p0 or absf(fx.mote_alpha(m0) - a0) > 0.001:
			moved = true
	check(moved, "with motion they drift and glow slowly")
	Look.reset()
	await _drop()


func _test_tundra() -> void:
	print("tundra: frost fairy essence at night (pale blue-white drifting twinkling motes, <= 24)")
	main = await make_main("glacier_teeth")
	var dn = main.day_night
	var fx = dn.get("night_fx")
	if fx == null:
		check(false, "night_fx exists on glacier_teeth")
		await _drop()
		return
	check(str(main.map_data.biome) == "tundra" and fx.kind == "frost", "biome tundra -> frost motes (%s)" % fx.kind)
	_at(180.0)
	check(not fx.visible, "nothing by day")
	_at(480.0)
	check(fx.visible and fx.motes.size() >= 1 and fx.motes.size() <= NightFxScript.MAX_MOTES,
		"%d frost motes on screen (<= %d)" % [fx.motes.size(), NightFxScript.MAX_MOTES])
	var core: Color = NightFxScript.CORE.frost
	var halo: Color = NightFxScript.HALO.frost
	check(core.b >= core.r and halo.b > halo.r and halo.g > halo.r, "frost motes are a pale cool blue-white (core %s, halo %s)" % [core.to_html(false), halo.to_html(false)])
	# They twinkle (alpha changes with time) and drift.
	var m0: Dictionary = fx.motes[0]
	_at(480.0)
	var p0: Vector2 = fx.mote_pos(m0)
	var a0: float = fx.mote_alpha(m0)
	var seen_twinkle := false
	var seen_drift := false
	for t in [480.5, 481.0, 481.5, 482.0]:
		_at(t)
		if absf(fx.mote_alpha(m0) - a0) > 0.01:
			seen_twinkle = true
		if fx.mote_pos(m0) != p0:
			seen_drift = true
	check(seen_twinkle, "the frost motes twinkle")
	check(seen_drift, "and drift slowly")
	Look.reduce_motion = true
	_at(480.0)
	p0 = fx.mote_pos(m0)
	a0 = fx.mote_alpha(m0)
	_at(484.0)
	check(fx.mote_pos(m0) == p0 and is_equal_approx(fx.mote_alpha(m0), a0), "under Reduce motion they stand still")
	Look.reset()
	await _drop()


func _test_volcanic() -> void:
	print("volcanic: lava tiles glow at night through lights.gd's atlas (warm pools, capped)")
	main = await make_main("ashfall_caldera")
	var dn = main.day_night
	var gl = dn.get("glows")
	var fx = dn.get("night_fx")
	check(gl != null, "the glow layer exists")
	if fx != null:
		check(str(main.map_data.biome) == "volcanic" and fx.kind == "", "volcanic -> no motes (%s)" % fx.kind)
	var water := 0
	for cell in main.model.footprint(Vector2i.ZERO, Vector2i(main.model.bounds.size)):
		if main.model.terrain_at(cell) == "water":
			water += 1
	check(water > 0, "the map has lava tiles (%d water tiles on volcanic)" % water)
	if gl == null:
		await _drop()
		return
	# The lava radius is in the one atlas, next to the building glow radii.
	var lr := int(dn.cfg.get("lava_pool", {}).get("radius", 0))
	check(lr > 0 and gl.regions.has(lr), "the atlas has a lava pool region (radius %d, regions %s)" % [lr, str(gl.regions.keys())])
	# Look at a lava pool (the map's first water rect is lava on this biome).
	var wr: Array = main.map_data.water[0]
	main.camera.jump_to(Vector2(float(wr[0]) + float(wr[2]) * 0.5, float(wr[1]) + float(wr[3]) * 0.5) * TILE)
	await frames(2)
	_at(180.0)
	check(not gl.visible, "no glow by day")
	_at(480.0)
	check(gl.visible and is_equal_approx(gl.modulate.a, 1.0), "glows at night")
	var lava: Array = gl.sources.filter(func(s): return bool(s.get("lava", false)))
	check(lava.size() >= 1, "lava tiles are glowing sources (%d of %d sources)" % [lava.size(), gl.sources.size()])
	check(lava.size() <= int(dn.cfg.get("lava_pool", {}).get("max", 24)), "capped (%d)" % lava.size())
	var on_lava := true
	for s in lava:
		var t := Vector2i(floori(Vector2(s.pos).x / TILE), floori(Vector2(s.pos).y / TILE))
		if main.model.terrain_at(t) != "water":
			on_lava = false
	check(on_lava, "every lava pool sits on a lava (water) tile")
	var cap: Array = gl.collect(Rect2(-4000, -4000, 8000, 8000))
	var cap_lava: int = cap.filter(func(s): return bool(s.get("lava", false))).size()
	check(cap_lava <= int(dn.cfg.get("lava_pool", {}).get("max", 24)), "a view of the whole map is capped (%d)" % cap_lava)
	_at(390.0)
	check(gl.visible and gl.modulate.a > 0.2 and gl.modulate.a < 0.9, "the lava pools fade in at dusk like the other glows (%.2f)" % gl.modulate.a)
	Look.lights = false
	_at(480.0)
	check(not gl.visible, "Look.lights off: no lava glow")
	Look.lights = true
	_at(480.0)
	var col: Array = dn.cfg.get("lava_pool", {}).get("color", [1.0, 0.5, 0.2])
	check(float(col[0]) > float(col[1]) and float(col[0]) > float(col[2]), "warm colour (%s)" % str(col))
	Look.reset()
	await _drop()


func _test_biome_choice() -> void:
	print("biome, not map id: the kind comes from the map's biome in data/biomes.json")
	var biomes = JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json"))
	check(biomes is Dictionary and biomes.get("biomes", {}).has("meadow") and biomes.biomes.has("tundra") and biomes.biomes.has("volcanic"),
		"data/biomes.json lists meadow, tundra and volcanic")
	check(NightFxScript.kind_for("meadow") == "firefly" and NightFxScript.kind_for("tundra") == "frost"
		and NightFxScript.kind_for("volcanic") == "" and NightFxScript.kind_for("desert") == "",
		"fireflies for meadow, frost motes for tundra, none for volcanic / other biomes")
	# A meadow map has no lava pools; a volcanic map has no motes.
	main = await make_main("meadow")
	_at(480.0)
	var lv: int = main.day_night.glows.sources.filter(func(s): return bool(s.get("lava", false))).size()
	check(lv == 0, "a meadow map gets no lava pools (%d)" % lv)
	await _drop()
