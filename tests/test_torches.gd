extends "res://tests/test_base.gd"
## Dusk C-torches (K4): random torches with rich flames, braziers at the enemy
## camps, editor torches in the map JSON ("torches": [[x, y], ...]), the light
## sources through B-lights' pool, the crackle sound and the switches.
## Run:
##   godot --headless --path . -s res://tests/test_torches.gd
## Data comes from the real maps (data/maps/*.json), data/torches.json and
## data/day_night.json.

const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const RuinsScript := preload("res://scripts/ruins.gd")
const DayNightScript := preload("res://scripts/day_night.gd")
const LightsScript := preload("res://scripts/lights.gd")
const SfxScript := preload("res://scripts/sfx.gd")
const MapDocScript := preload("res://scripts/map_editor/map_doc.gd")
const PATH := "user://test_torches.cfg"
const SAVE_FILE := "user://test_torches_save.json"
const TMP_MAPS := "user://test_torches_maps/"
const SEED_A := 12345
const SEED_B := 67890
const TORCH_DATA := "res://data/torches.json"
const DAY_NIGHT := "res://data/day_night.json"
const PALETTE := "res://assets/palette/corner_kingdoms.gpl"

var Torches = null


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))
	Look.reset()
	Torches = load("res://scripts/torches.gd")
	check(Torches != null, "scripts/torches.gd exists")
	if Torches == null:
		finish("torches tests")
		return
	_test_data()
	await _test_off()
	Village.forced = 1
	TreesScript.forced = 1
	RuinsScript.forced = 1
	Torches.forced = 1
	await _test_all_maps()
	await _test_editor_and_old_maps()
	await _test_building_removal()
	await _test_lights()
	await _test_switch_and_motion()
	await _test_crackle()
	Torches.forced = -1
	Village.forced = -1
	TreesScript.forced = -1
	RuinsScript.forced = -1
	DayNightScript.forced = -1
	Look.reset()
	_clean_maps()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))
	finish("torches tests")


func _clean_maps() -> void:
	var d := DirAccess.open(TMP_MAPS)
	if d != null:
		for f in d.get_files():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_MAPS + f))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_MAPS))


## A new game on map `id` with the ruins' seed pinned (torches mix it in).
func fresh(id: String, seed_val: int) -> Node:
	RuinsScript.set_next_seed(seed_val)
	MapCatalog.pending_new = id
	return await new_main()


func quiet(m: Node) -> void:
	m.set_process(false)
	m.army.animate = false
	for n in ["caves", "raids", "research", "dungeons"]:
		var node = m.get(n)
		if node != null:
			node.set_process(false)


func _palette() -> Dictionary:
	return LightsScript._read_palette(PALETTE)


func _test_data() -> void:
	print("data")
	var d = JSON.parse_string(FileAccess.get_file_as_string(TORCH_DATA))
	check(d is Dictionary, "data/torches.json reads")
	if not (d is Dictionary):
		return
	var frames := int(d.get("frames", 0))
	check(frames >= 6 and frames <= 8, "6-8 flame frames (%d)" % frames)
	var pal := _palette()
	check(pal.size() == 64, "the Dusk palette reads")
	var ramp: Array = d.get("ember_ramp", [])
	check(ramp.size() == 5 and ramp[0] == "ember0" and ramp[4] == "ember4",
		"the palette cycle runs through the ember ramp (%s)" % str(ramp))
	for n in ramp:
		check(pal.has(str(n)), "ember colour %s is a Dusk palette colour" % str(n))
	var dn = JSON.parse_string(FileAccess.get_file_as_string(DAY_NIGHT))
	check(dn is Dictionary, "data/day_night.json reads")
	if dn is Dictionary:
		for k in ["torch", "brazier"]:
			var row = dn.get(k)
			check(row is Dictionary and bool(row.get("fire", false)) and int(row.get("radius", 0)) > 0,
				"day_night.json has a %s fire light row (%s)" % [k, str(row)])
	# The crackle sound: a new WAV, quieter than menu_open's peak (-10 dBFS).
	check(FileAccess.file_exists("res://assets/sfx/crackle.wav"), "assets/sfx/crackle.wav exists")
	var sfx_script = load("res://scripts/sfx.gd")
	var consts: Dictionary = sfx_script.get_script_constant_map()
	check(consts.has("TORCH_SOUNDS") and Dictionary(consts["TORCH_SOUNDS"]).has("crackle"),
		"Sfx registers a TORCH_SOUNDS list with crackle")
	var crackle_db := _wav_peak_db("res://assets/sfx/crackle.wav")
	var open_db := _wav_peak_db("res://assets/sfx/menu_open.wav")
	check(crackle_db < open_db - 2.0, "crackle (%.1f dBFS) is quieter than menu_open (%.1f dBFS)" % [crackle_db, open_db])


## Peak of a 16-bit mono WAV in dBFS (never positive).
func _wav_peak_db(path: String) -> float:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 99.0
	var bytes := f.get_buffer(f.get_length())
	f.close()
	if bytes.size() < 46:
		return 99.0
	var peak := 0
	# Find the "data" chunk.
	var i := 12
	var data_at := -1
	while i + 8 <= bytes.size():
		var tag := bytes.slice(i, i + 4).get_string_from_ascii()
		var sz := bytes[i + 4] | (bytes[i + 5] << 8) | (bytes[i + 6] << 16) | (bytes[i + 7] << 24)
		if tag == "data":
			data_at = i + 8
			break
		i += 8 + sz
	if data_at < 0:
		return 99.0
	var j := data_at
	while j + 1 < bytes.size():
		var v: int = bytes[j] | (bytes[j + 1] << 8)
		if v >= 32768:
			v -= 65536
		peak = maxi(peak, absi(v))
		j += 2
	if peak <= 0:
		return -999.0
	return linear_to_db(float(peak) / 32768.0)


func _test_off() -> void:
	var m: Node = await new_main()
	check(m.torches == null, "Torches.forced -1 in a -s script: no torches")
	m.free()
	Torches.forced = 0
	m = await new_main()
	check(m.torches == null, "Torches.forced = 0 places none")
	m.free()
	Torches.forced = -1


# --- Placement on the played maps ---------------------------------------------------

func _torch_sig(ts) -> Array:
	ts.tick(0.0)
	return ts.torches.map(func(e): return e.tile)


func _test_all_maps() -> void:
	print("placement on every played map")
	var counts := {}
	var rules_ok := true
	var same_ok := true
	var diff_ok := true
	var cave_ok := true
	var camp_ok := true
	var brazier_ok := true
	var forest_ok := true
	for id in MapCatalog.ids():
		var m: Node = await fresh(str(id), SEED_A)
		check(m.torches != null, "%s: main owns a torches node" % id)
		if m.torches == null:
			m.free()
			continue
		quiet(m)
		var ts = m.torches
		ts.tick(0.0)
		await frames(1)
		var grid := Vector2i(48, 64)
		var band := 36
		if m.ruins != null:
			band = m.ruins.build_band_y()
		var start: Array = m.map_data.get("start_camera_tile", [24, 40])
		var sc := Vector2i(int(start[0]), int(start[1]))
		var keep_cells := {}
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				keep_cells[sc + Vector2i(dx, dy)] = true
		var ruin_cells := {}
		if m.ruins != null:
			for r in m.ruins.ruins:
				for cell in m.model.footprint(Vector2i(r.origin), Vector2i(3, 3)):
					ruin_cells[cell] = true
		var cave_cells := {}
		for cv in m.caves.caves:
			var ct: Vector2i = cv.tile
			for dy in 2:
				for dx in 2:
					cave_cells[ct + Vector2i(dx, dy)] = true
		var seen := {}
		var torches: Array = ts.torches
		counts[id] = torches.size()
		for e in torches:
			var tile: Vector2i = e.tile
			if seen.has(tile):
				rules_ok = false
				print("  %s: two torches on %s" % [id, str(tile)])
			seen[tile] = true
			if not m.model.in_bounds(tile) or tile.x < 0 or tile.y < 0 or tile.x >= grid.x or tile.y >= grid.y:
				rules_ok = false
				print("  %s: torch out of bounds at %s" % [id, str(tile)])
				continue
			if bool(e.get("editor", false)):
				continue
			if tile.y >= band:
				rules_ok = false
				print("  %s: torch in the build area at %s" % [id, str(tile)])
			if m.model.terrain_at(tile) != "":
				rules_ok = false
				print("  %s: torch on terrain '%s' at %s" % [id, m.model.terrain_at(tile), str(tile)])
			if m.model.building_at(tile) != GridModel.NO_BUILDING:
				rules_ok = false
				print("  %s: torch on a building at %s" % [id, str(tile)])
			if m.town.trees.tree_at(tile) is Dictionary and not m.town.trees.tree_at(tile).is_empty():
				rules_ok = false
				print("  %s: torch on a tree at %s" % [id, str(tile)])
			if keep_cells.has(tile):
				rules_ok = false
				print("  %s: torch on the start Keep at %s" % [id, str(tile)])
			if ruin_cells.has(tile):
				rules_ok = false
				print("  %s: torch under a ruin at %s" % [id, str(tile)])
			if cave_cells.has(tile):
				rules_ok = false
				print("  %s: torch inside a cave block at %s" % [id, str(tile)])
			if _map_covers(m.map_data, tile):
				rules_ok = false
				print("  %s: torch on a map lake / rock / object at %s" % [id, str(tile)])
		# every cave mouth has a torch within 5 tiles
		for cv in m.caves.caves:
			var near := false
			for e in torches:
				if Vector2(e.tile).distance_to(Vector2(cv.tile)) <= 5.0 and Vector2(e.tile).distance_to(Vector2(cv.tile)) >= 1.0:
					near = true
			if not near:
				cave_ok = false
				print("  %s: no torch at cave %s (%s)" % [id, str(cv.id), str(cv.tile)])
		# the enemy camps: 2 torches near each (when the camp has ground above
		# the build band: meadow's camp sits inside the build band, where torches
		# never stand) and 2 braziers each
		var camps: Array = m.town.camps.camps if m.town.camps != null else []
		for c in camps:
			var can_torch: bool = float(c.center.y) - (m.town.camps.ring() + 2.5) < float(band)
			var near_camp := 0
			for e in torches:
				if Vector2(e.tile).distance_to(Vector2(c.center)) <= m.town.camps.ring() + 2.6:
					near_camp += 1
			if can_torch and near_camp < 2:
				camp_ok = false
				print("  %s: camp %s has %d torches near it" % [id, str(c.id), near_camp])
		var bz: Array = ts.camp_braziers
		for c in camps:
			var n := 0
			for b in bz:
				if str(b.camp) == str(c.id):
					n += 1
					if Vector2(b.tile).distance_to(Vector2(c.center)) > m.town.camps.ring() + 0.5:
						brazier_ok = false
						print("  %s: brazier of camp %s far from the camp at %s" % [id, str(c.id), str(b.tile)])
			if n != 2:
				brazier_ok = false
				print("  %s: camp %s has %d braziers, want 2" % [id, str(c.id), n])
		# forest edges: some torches stand next to a tree
		var tree_set := {}
		for t in m.town.trees.trees:
			if str(t.state) == "grown":
				tree_set[t.tile] = true
		var edge_n := 0
		for e in torches:
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					if tree_set.has(e.tile + Vector2i(dx, dy)):
						edge_n += 1
						break
		if edge_n < 4:
			forest_ok = false
			print("  %s: only %d torches on a forest edge" % [id, edge_n])
		var want_min: int = m.caves.caves.size() + 2 * camps.size() + 4
		if torches.size() < want_min:
			rules_ok = false
			print("  %s: only %d torches (want at least %d)" % [id, torches.size(), want_min])
		var sig := _torch_sig(ts)
		m.free()
		var m2: Node = await fresh(str(id), SEED_A)
		if _torch_sig(m2.torches) != sig:
			same_ok = false
		m2.free()
		var m3: Node = await fresh(str(id), SEED_B)
		if _torch_sig(m3.torches) == sig:
			diff_ok = false
		m3.free()
	print("  torches per map: ", counts)
	for id in counts:
		check(int(counts[id]) > 0, "%s: torches placed (%d)" % [id, int(counts[id])])
	check(rules_ok, "every torch obeys every placement rule on the played maps")
	check(cave_ok, "every cave mouth has a torch within 5 tiles")
	check(camp_ok, "every enemy camp has 2 torches near it")
	check(brazier_ok, "every enemy camp has 2 braziers")
	check(forest_ok, "torches stand along the forest edges")
	check(same_ok, "same map + seed = same torches")
	check(diff_ok, "another seed = other torches")


func _map_covers(md: Dictionary, t: Vector2i) -> bool:
	for key in ["water", "obstacles"]:
		for r in md.get(key, []):
			if t.x >= int(r[0]) and t.y >= int(r[1]) and t.x < int(r[0]) + int(r[2]) and t.y < int(r[1]) + int(r[3]):
				return true
	for o in md.get("objects", []):
		var ot: Array = o.get("tile", [])
		if ot.size() >= 2 and int(ot[0]) == t.x and int(ot[1]) == t.y:
			return true
	return false


# --- Editor torches, maps with and without the key --------------------------------

func _test_editor_and_old_maps() -> void:
	print("editor torches and old maps")
	_clean_maps()
	var old = MapDocScript.open("meadow")
	check(old != null and old.torches().is_empty(), "an old map without the key opens with no editor torches")
	check(not old.data.has("torches"), "an old map has no \"torches\" key")
	check(not MapCatalog.load_map("meadow").has("torches"), "the game reads an old map without the key")
	# Hand-placed torches go in the map JSON and come back.
	var doc = MapDocScript.open("meadow")
	var t1 := Vector2i(10, 28)
	var t2 := Vector2i(26, 30)
	check(doc.add_torch(t1) and doc.add_torch(t2), "MapDoc.add_torch places two torches")
	check(not doc.add_torch(t1), "the same tile twice is refused")
	check(doc.torches() == [t1, t2], "torches() lists them in order (%s)" % str(doc.torches()))
	check(doc.torch_at(t1) >= 0 and doc.torch_at(Vector2i(1, 1)) < 0, "torch_at finds one tile")
	check(doc.to_json().contains("\"torches\""), "the saved text has the \"torches\" key")
	check(doc.save_as("torched", TMP_MAPS) == "", "the map saves into the maps folder")
	var back = MapDocScript.open("torched", TMP_MAPS)
	check(back != null and back.torches() == [t1, t2], "the map reads back with its torches")
	# Remove and undo on a fresh copy (save_as added its own undo step above).
	var doc2 = MapDocScript.open("meadow")
	doc2.add_torch(t1)
	doc2.add_torch(t2)
	var before_json: String = doc2.to_json()
	check(doc2.remove_torch(t1), "MapDoc.remove_torch removes one")
	check(doc2.torches() == [t2], "only the one is gone")
	check(doc2.torch_at(t1) < 0 and doc2.torch_at(t2) >= 0, "torch_at follows the removal")
	check(doc2.undo() and doc2.to_json() == before_json, "undo puts it back")
	check(doc2.undo() and doc2.torches() == [t1], "a second undo takes the second torch back")
	check(doc2.undo() and doc2.torches().is_empty(), "a third undo takes both back")
	# The editor's Torch tool: place one, click it again to remove it.
	var editor = load("res://scenes/map_editor.tscn").instantiate()
	root.add_child(editor)
	await frames(2)
	editor.select_tool("torch")
	check(editor.tool == "torch" and editor.view.tool == "torch", "the editor has a Torch tool")
	var et := Vector2i(9, 29)
	editor._on_place_requested("torch", et)
	check(editor.doc.torch_at(et) >= 0, "the Torch tool places a torch on free land")
	editor._on_place_requested("torch", et)
	check(editor.doc.torch_at(et) < 0, "clicking it again removes the torch")
	editor._on_place_requested("torch", Vector2i(6, 4))
	check(editor.doc.torch_at(Vector2i(6, 4)) < 0 and editor.status.text.contains("tool: torch"),
		"a Torch tool click on a cave is refused on the status line (%s)" % editor.status.text)
	editor.queue_free()
	await frames(2)
	# The game plays that map: editor torches are added to the random ones.
	var old_dir: String = MapCatalog.user_dir
	MapCatalog.user_dir = TMP_MAPS
	MapCatalog.forget()
	MapCatalog.pending_new = "torched"
	var m: Node = await new_main()
	check(m.torches != null, "the game on the editor map has torches")
	if m.torches != null:
		quiet(m)
		m.torches.tick(0.0)
		var tiles: Array = m.torches.torches.map(func(e): return e.tile)
		check(tiles.has(t1) and tiles.has(t2), "both editor torches are there")
		check(tiles.size() > 2, "the random torches are added to the editor ones (%d)" % tiles.size())
	m.free()
	MapCatalog.user_dir = old_dir
	MapCatalog.forget()
	_clean_maps()


# --- A building placed over a torch removes it, and it stays gone ------------------

func _test_building_removal() -> void:
	print("a building over a torch removes it")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))
	var m: Node = await fresh("meadow", SEED_A)
	quiet(m)
	var ts = m.torches
	ts.tick(0.0)
	var target := Vector2i(-1, -1)
	var placed := false
	m.territory.bonus = 999.0
	m.territory._dirty = true
	for r in ["food", "wood", "stone", "gold"]:
		m.economy.resources.stock[r] = 9999.0
	var start_arr: Array = m.map_data.get("start_camera_tile", [24, 40])
	var keep_at := Vector2i(int(start_arr[0]) - 1, int(start_arr[1]) - 1)
	check(m.economy.try_place(m.catalog.get_type("keep"), keep_at) == "", "the Keep is placed at the start")
	for e in ts.torches:
		var tile: Vector2i = e.tile
		if m.economy.try_place(m.catalog.get_type("road"), tile) == "":
			target = tile
			placed = true
			break
	check(placed and target.x >= 0, "a Road was placed over a torch at %s" % str(target))
	ts.tick(0.0)
	await frames(1)
	var active_tiles: Array = ts.active.map(func(e): return e.tile)
	check(not active_tiles.has(target), "the torch under the Road is gone")
	check(ts.torches.map(func(e): return e.tile).has(target), "it is derived (still in the seed's list, hidden by the building)")
	var st: Dictionary = m.collect_state()
	check(not st.has("torches") and not st.has("torch"), "no torch key in the save")
	check(not JSON.stringify(st).contains("torch"), "no torch data in the saved state")
	check(SaveGame.check_state(st) == "", "the state still passes check_state")
	var path := ProjectSettings.globalize_path(SAVE_FILE)
	check(SaveGame.write(path, st, 1.0) == "", "saved")
	var read: Dictionary = SaveGame.read(path)
	m.free()
	var m2: Node = await new_main()
	quiet(m2)
	m2.apply_save(read.state)
	await frames(2)
	check(m2.torches != null, "load: torches are back")
	if m2.torches != null:
		m2.torches.tick(0.0)
		var at2: Array = m2.torches.active.map(func(e): return e.tile)
		check(not at2.has(target), "load: the torch under the Road stays removed")
		check(m2.model.building_at(target) != GridModel.NO_BUILDING, "load: the Road is there")
		check(at2.size() > 4, "load: the other torches are back (%d)" % at2.size())
	m2.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE))


# --- The light: torch sources through B-lights, the caps hold ----------------------

func _test_lights() -> void:
	print("torches as light sources and the caps")
	DayNightScript.forced = 1
	Look.reset()
	Look.touch_override = 0
	var m: Node = await fresh("meadow", SEED_A)
	quiet(m)
	var dn = m.day_night
	dn.set_process(false)
	var ts = m.torches
	ts.set_process(false)
	ts.tick(0.0)
	var gl = dn.glows
	var nl = dn.night_lights
	var whole := Rect2(0, 0, 48 * 16, 64 * 16)
	# Full at night: torches are sources in the glow list.
	Look.lights_level = "full"
	Look.lights_now = "full"
	Look.revision += 1
	dn.time = 480.0
	dn._update_look()
	await frames(2)
	var srcs: Array = gl.collect(whole)
	var active_fires := 0
	var fire_col: Color = gl.light_colors.get("fire", Color.WHITE)
	for e in ts.active:
		active_fires += 1
	var matched := 0
	for e in ts.active:
		var want := (e.pos as Vector2).round()
		var found := false
		for s in srcs:
			if (s.pos as Vector2).distance_to(want) <= 1.5 or (s.pos as Vector2).distance_to(want + Vector2(0, 4)) <= 1.5:
				if bool(s.get("fire", false)) and bool(s.get("real_ok", false)) and str(s.get("kind", "")) == "fire" and s.get("light_color") == fire_col:
					found = true
					break
		if found:
			matched += 1
	check(srcs.size() > 0, "glows.collect lists the sources")
	check(matched >= active_fires, "every active torch and brazier is a fire light source (%d of %d)" % [matched, active_fires])
	# Caps hold with every source on screen at once.
	var lp: Dictionary = dn.cfg.get("lights_pass", {})
	var centre := Vector2(24 * 16, 32 * 16)
	var full: Array = LightsScript.choose_real(srcs, centre, LightsScript.real_cap("full", lp), LightsScript.shadow_cap("full", lp))
	var simple: Array = LightsScript.choose_real(srcs, centre, LightsScript.real_cap("simple", lp), LightsScript.shadow_cap("simple", lp))
	var off: Array = LightsScript.choose_real(srcs, centre, LightsScript.real_cap("off", lp), LightsScript.shadow_cap("off", lp))
	check(full.size() <= 16 and full.size() == 16, "Full: at most 16 real lights with every source on screen (%d)" % full.size())
	check(simple.size() == 6, "Simple: at most 6 real lights (%d)" % simple.size())
	check(off.is_empty(), "Off: no real light (%d)" % off.size())
	var sh := 0
	for p in full:
		if bool(p.shadow):
			sh += 1
	check(sh == 4, "Full: at most 4 shadow casters (%d)" % sh)
	check(nl != null and nl.shown_real <= 16 and nl.shown_shadows <= 4, "the real town: %d lights, %d shadows" % [nl.shown_real if nl != null else -1, nl.shown_shadows if nl != null else -1])
	Look.lights_level = "simple"
	Look.lights_now = "simple"
	Look.revision += 1
	dn._update_look()
	check(nl.shown_real <= 6 and nl.shown_shadows == 0, "Simple: <= 6 lights, no shadows (%d / %d)" % [nl.shown_real, nl.shown_shadows])
	# Off: flames still there, no real light at all.
	Look.lights_level = "off"
	Look.lights_now = "off"
	Look.revision += 1
	dn._update_look()
	check(nl.shown_real == 0 and nl.shown_shadows == 0, "Lights Off: no Light2D")
	check(ts.layer.visible and ts.flames_in_view(whole) > 0, "Lights Off: the flames still show (%d)" % ts.flames_in_view(whole))
	# By day the flame shows and the light is off.
	Look.reset()
	Look.touch_override = 0
	dn.time = 180.0
	dn._update_look()
	await frames(2)
	check(nl.shown_real == 0, "by day: no real light (%d)" % nl.shown_real)
	check(not gl.visible, "by day: no glow")
	check(ts.flames_in_view(whole) > 0, "by day: the flames show (%d)" % ts.flames_in_view(whole))
	# The flame frames: 6-8 code-drawn frames, palette cycled through the ember ramp.
	var d = JSON.parse_string(FileAccess.get_file_as_string(TORCH_DATA))
	var pal := _palette()
	var ramp := {}
	for n in d.get("ember_ramp", []):
		ramp[pal.get(str(n), Color.BLACK)] = true
	check(ramp.size() == 5, "the ember ramp has 5 palette colours")
	check(ts.frames >= 6 and ts.frames <= 8, "%d flame frames (6-8)" % ts.frames)
	var cols: Array = ts.flame_colours()
	var all_ramp := true
	for c in cols:
		if not ramp.has(c):
			all_ramp = false
	check(cols.size() >= 4 and all_ramp, "every flame colour is an ember ramp colour (%d colours)" % cols.size())
	m.free()
	DayNightScript.forced = -1
	Look.reset()


# --- Reduce motion, the switches ----------------------------------------------------

func _test_switch_and_motion() -> void:
	print("Reduce motion and the switches")
	DayNightScript.forced = 1
	Look.reset()
	var m: Node = await fresh("meadow", SEED_A)
	quiet(m)
	var ts = m.torches
	ts.set_process(false)
	ts.tick(0.0)
	var dn = m.day_night
	dn.set_process(false)
	Look.reduce_motion = false
	var seen := {}
	for k in 12:
		seen[ts.frame_at(0, float(k) * 0.17)] = true
	check(seen.size() > 1, "the flame frames change over time (%d frames)" % seen.size())
	var whole := Rect2(0, 0, 48 * 16, 64 * 16)
	ts.tick(0.0)
	var em0: Array = ts.embers_now(whole, 1.0)
	check(em0.size() > 0, "embers rise from the torches (%d)" % em0.size())
	check(em0.size() <= int(ts.cfg.get("ember_cap", 64)), "embers are capped (%d)" % em0.size())
	Look.reduce_motion = true
	Look.revision += 1
	var still := {}
	for k in 12:
		still[ts.frame_at(0, float(k) * 0.17)] = true
	check(still.size() == 1, "Reduce motion: the flame holds one frame (%s)" % str(still.keys()))
	check(ts.embers_now(whole, 1.0).is_empty(), "Reduce motion: no embers")
	Look.reduce_motion = false
	Look.reset()
	m.free()
	DayNightScript.forced = -1


# --- The crackle sound: night only, near the camera ----------------------------------

func _test_crackle() -> void:
	print("the crackle sound")
	DayNightScript.forced = 1
	Look.reset()
	Look.touch_override = 0
	var m: Node = await fresh("meadow", SEED_A)
	quiet(m)
	var ts = m.torches
	ts.set_process(false)
	ts.tick(0.0)
	var dn = m.day_night
	dn.set_process(false)
	check(m.sfx.streams.get("crackle") != null, "Sfx has crackle loaded")
	# Day: no crackle.
	dn.time = 180.0
	dn._update_look()
	m.sfx.clear_log()
	ts._crackle_t = 0.0
	ts.tick(0.05)
	check(m.sfx.count("crackle") == 0, "day: no crackle (%d)" % m.sfx.count("crackle"))
	# Night with a torch near the camera: crackle.
	var near_tile: Vector2i = ts.torches[0].tile
	m.camera.set_cam(Vector2i(near_tile) * 16 - Vector2i(112, 88))
	await frames(2)
	dn.time = 480.0
	dn._update_look()
	m.sfx.clear_log()
	ts._crackle_t = 0.0
	ts.tick(0.05)
	check(m.sfx.count("crackle") >= 1, "night, a torch in view: crackle (%d)" % m.sfx.count("crackle"))
	# Night with no torch near the camera: no crackle (the build band has none).
	m.camera.set_cam(Vector2i(24, 50) * 16)
	await frames(2)
	m.sfx.clear_log()
	ts._crackle_t = 0.0
	ts.tick(0.05)
	check(m.sfx.count("crackle") == 0, "night, no torch near the camera: no crackle (%d)" % m.sfx.count("crackle"))
	# Night with Look.lights off (the whole light look off): no fake requests from far.
	m.free()
	DayNightScript.forced = -1
	Look.reset()
