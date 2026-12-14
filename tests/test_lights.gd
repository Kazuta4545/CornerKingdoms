extends "res://tests/test_base.gd"
## Stage L of the polish pass: cheap 2D light. Run:
##   godot --headless --path . -s res://tests/test_lights.gd
## Covers: the glow layer (scripts/lights.gd: one CanvasItem, one atlas, added
## blend) follows the darkness (nothing by day, full at night); glows sit on the
## buildings the data lists (fires, torches, windows), never on a site or a farm,
## and only near the camera; fire flickers and stands still under Reduce motion;
## Settings > Graphics > Lights off = no glow, no pools, no lit windows; the Manor
## has lit windows; shadows fade with the night and go with Shadows off; nothing
## of it reaches the save.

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
	DayNightScript.forced = -1
	Village.forced = -1
	Look.reset()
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
	_at(480.0)
	check(int(dn.mat.get_shader_parameter("light_count")) > 0 and not dn.overlay.spots.is_empty(),
		"at night: pools and lit windows")
	Look.lights = false
	_at(480.0)
	check(not gl.visible, "Lights off: no glow")
	check(int(dn.mat.get_shader_parameter("light_count")) == 0, "Lights off: no warm pools")
	check(dn.overlay.spots.is_empty(), "Lights off: no lit windows")
	check(dn.layer.visible, "Lights off: the night itself stays")
	Look.lights = true
	_at(480.0)
	check(gl.visible, "Lights on again: the glow is back")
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
