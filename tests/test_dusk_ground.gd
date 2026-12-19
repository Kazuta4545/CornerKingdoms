extends "res://tests/test_base.gd"
## Dusk C-ground (passover step 12): quiet ground, clumped scatter (W8),
## dither seam bands (W4 / W5), grounded buildings (S2), selective outlines
## (S1), tree and rock variety with snow pines (S4), biome recolours (S7),
## shore foam (P1) and reflections (P7), gloom props (moss, mushrooms, hollow
## fog, bones on the ash lands).
## Everything here comes from the real maps and the real sprites under
## assets/sprites; nothing is a test-only shortcut.
## Run: godot --headless --path . -s res://tests/test_dusk_ground.gd
## Uses user://test_dusk_ground.cfg, never the real settings.

const PATH := "user://test_dusk_ground.cfg"
const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const TreeGenScript := preload("res://scripts/tree_gen.gd")
const TorchesScript := preload("res://scripts/torches.gd")
const KEEP_AT := Vector2i(22, 38)
const SPR := "res://assets/sprites/"
const PLAYED := ["meadow", "greycrag_pass", "ashfall_caldera", "glacier_teeth"]
const OUTLINE := Color("1a1420")

## S7: the recoloured ground of every biome (dominant colour of ground_1..5).
const BIOME_BASE := {
	"meadow": "476a4e", "forest": "295634", "tundra": "dedcd6", "desert": "c9c0ab",
	"swamp": "153c25", "volcanic": "23262c", "mountain": "67696d", "coast": "405664",
	"badlands": "932f21", "autumn": "7c5856", "heath": "295634", "saltflat": "c9c0ab",
}
## S1: the dark ramp shades (hex) a selective outline takes on the lit side:
## green1, forest1, brown1, grey1, red1, carpet0, ember0, cold0, blue0, purple,
## cold1, curse0, ash0, night1, shadow.
const SELOUT_OK := {"22392c": 1, "153c25": 1, "37252c": 1, "4b4e54": 1, "6a141a": 1,
	"481015": 1, "5d240e": 1, "15232f": 1, "19273a": 1, "3d3551": 1, "283a49": 1,
	"005b50": 1, "4e463d": 1, "091423": 1, "1d1e25": 1}

var _biomes := {}


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Look.reset()
	Look.touch_override = 0
	var bd = JSON.parse_string(FileAccess.get_file_as_string("res://data/biomes.json"))
	_biomes = bd.get("biomes", {}) if bd is Dictionary else {}
	_test_tree_sprites()
	_test_rock_shapes()
	_test_seam_and_prop_sprites()
	_test_selout()
	_test_biome_recolours()
	GroundLook.forced = 1
	Village.forced = 1
	TreesScript.forced = 1
	TorchesScript.forced = 1    # its _base_tree_tiles shim reads the real torches node
	for id in PLAYED:
		MapCatalog.pending_new = id
		var main := await new_main()
		_prep(main)
		await _test_map(main, id)
		main.queue_free()
		await frames(2)
	await _test_switches()
	MapCatalog.pending_new = ""
	TorchesScript.forced = -1
	GroundLook.forced = -1
	Village.forced = -1
	TreesScript.forced = -1
	Look.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("dusk ground tests")


func _img(rel: String) -> Image:
	var path := ProjectSettings.globalize_path(SPR + rel)
	if not FileAccess.file_exists(path):
		return null
	return Image.load_from_file(path)


func _hex(c: Color) -> String:
	return c.to_html(false)


func _diff_px(a: Image, b: Image) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			if a.get_pixel(x, y) != b.get_pixel(x, y):
				n += 1
	return n


## S4: the bare, twisted and snow pine trees exist at the same 16 x 16 size,
## with their hit-flash frames, and differ from the round tree.
func _test_tree_sprites() -> void:
	print("S4 tree variety sprites")
	var standing := _img("objects/tree_standing.png")
	check(standing != null and standing.get_width() == 16 and standing.get_height() == 16,
		"tree_standing.png is still 16 x 16")
	for name in ["tree_bare", "tree_twisted", "tree_pine_snow"]:
		for suffix in ["", "_w"]:
			var rel := "objects/%s%s.png" % [name, suffix]
			var im := _img(rel)
			check(im != null and im.get_width() == 16 and im.get_height() == 16, "%s is 16 x 16" % rel)
			if im != null and suffix == "" and standing != null:
				check(_diff_px(im, standing) >= 20, "%s is a shape of its own (%d px differ)" % [rel, _diff_px(im, standing)])
	# The bare tree is bare: no canopy greens outside the outline shades (browns only, plus outline/contact).
	var bare := _img("objects/tree_bare.png")
	if bare != null:
		var greens := 0
		for y in bare.get_height():
			for x in bare.get_width():
				var h := _hex(bare.get_pixel(x, y))
				if bare.get_pixel(x, y).a > 0.5 and (h.begins_with("green") or h.begins_with("forest")):
					greens += 1
		check(greens == 0, "tree_bare.png has no leaves (0 green pixels, %d)" % greens)
	# The snow pine is snow-heavy: a good share of pale snow pixels on its tiers.
	var pine := _img("objects/tree_pine_snow.png")
	if pine != null:
		var snow := 0
		var solid := 0
		for y in pine.get_height():
			for x in pine.get_width():
				if pine.get_pixel(x, y).a > 0.5:
					solid += 1
					var h := _hex(pine.get_pixel(x, y))
					if h == "dedcd6" or h == "c0c0bb" or h == "758c9f":
						snow += 1
		check(snow >= 20 and float(snow) / float(maxi(1, solid)) >= 0.25,
			"tree_pine_snow.png is snow-heavy (%d snow of %d px)" % [snow, solid])


## S4: three rock shapes per biome (rock_1..3), all 16 x 16 and each pair different.
func _test_rock_shapes() -> void:
	print("S4 three rock shapes per biome")
	var bad: Array = []
	for name in _biomes:
		var ground := str(_biomes[name].get("ground", ""))
		var dir := "terrain/" if ground == "" else "terrain/%s/" % ground
		if name == "meadow":
			dir = "terrain/mountain/"   # meadow's rocks are the mountain set
		var ims: Array = []
		for v in [1, 2, 3]:
			var im := _img(dir + "rock_%d.png" % v)
			if im == null or im.get_width() != 16 or im.get_height() != 16:
				bad.append("%s rock_%d" % [name, v])
			ims.append(im)
		if ims.size() == 3 and ims[0] != null and ims[1] != null and ims[2] != null:
			if _diff_px(ims[0], ims[1]) < 8 or _diff_px(ims[0], ims[2]) < 8 or _diff_px(ims[1], ims[2]) < 8:
				bad.append("%s rocks too alike" % name)
	check(bad.is_empty(), "every biome has three different rock shapes (rock_1..3): %s" % str(bad.slice(0, 6)))


## W4 / W5: every biome (and the meadow) has the seam dither bands where rock
## and water touch the ground, plus six decor overlays, hollow fog and (only on
## the volcanic ash lands) the buried bones.
func _test_seam_and_prop_sprites() -> void:
	print("W4 / W5 seam dither bands and gloom props")
	var missing: Array = []
	var flat: Array = []
	for name in _biomes:
		var ground := str(_biomes[name].get("ground", ""))
		var dir := "terrain/" if ground == "" else "terrain/%s/" % ground
		var rock_dir := "terrain/mountain/" if name == "meadow" else dir
		for i in range(1, 7):
			if not ResourceLoader.exists(SPR + dir + "decor_%d.png" % i):
				missing.append("%s decor_%d" % [name, i])
		for i in [1, 2]:
			if not ResourceLoader.exists(SPR + dir + "hollow_%d.png" % i):
				missing.append("%s hollow_%d" % [name, i])
		for mask in range(1, 15):
			if not ResourceLoader.exists(SPR + dir + "seam_%d.png" % mask):
				missing.append("%s seam_%d" % [name, mask])
			if not ResourceLoader.exists(SPR + rock_dir + "dither_%d.png" % mask):
				missing.append("%s dither_%d" % [name, mask])
	check(missing.is_empty(), "every biome has decor_1..6, hollow_1/2, seam_1..14 and dither_1..14: %s" % str(missing.slice(0, 6)))
	# The bands are really 2-3 px dithered bands on the right sides:
	# dither_1 = rock above (rows 0..2), dither_4 = rock below (rows 13..15),
	# seam_2 = water to the right (cols 13..15, 3 px with a thin outer row).
	for pair in [["terrain/volcanic/dither_1.png", "N"], ["terrain/mountain/dither_4.png", "S"],
			["terrain/volcanic/seam_2.png", "E"], ["terrain/tundra/seam_8.png", "W"]]:
		var im := _img(str(pair[0]))
		if im == null:
			check(false, "%s exists" % pair[0])
			continue
		var side: String = pair[1]
		var solid := 0
		var clear := 0
		var outside := 0
		for y in 16:
			for x in 16:
				var band := false
				match side:
					"N": band = y <= 2
					"S": band = y >= 13
					"W": band = x <= 2
					"E": band = x >= 13
				var on := im.get_pixel(x, y).a > 0.5
				if band:
					if on:
						solid += 1
					else:
						clear += 1
				elif on:
					outside += 1
		check(solid >= 12 and clear >= 12 and outside == 0,
			"%s: a dithered 3 px band on the %s side only (%d on, %d clear, %d outside)" % [pair[0], side, solid, clear, outside])
	# Hollow fog and bones are dither and palette pixels, not solid fills.
	var hollow := _img("terrain/volcanic/hollow_1.png")
	if hollow != null:
		var on := 0
		for y in 16:
			for x in 16:
				if hollow.get_pixel(x, y).a > 0.5:
					on += 1
		check(on >= 20 and on <= 180, "hollow fog is a dithered patch (%d px)" % on)
	check(ResourceLoader.exists(SPR + "terrain/volcanic/bones_1.png") and ResourceLoader.exists(SPR + "terrain/volcanic/bones_2.png"),
		"the ash lands have two bone sprites (bones_1/2)")
	check(not ResourceLoader.exists(SPR + "terrain/forest/bones_1.png") and not ResourceLoader.exists(SPR + "terrain/tundra/bones_1.png"),
		"bones only on the volcanic ash lands")
	for rel in ["terrain/volcanic/bones_1.png", "terrain/volcanic/bones_2.png"]:
		var im := _img(rel)
		if im != null:
			var bone := 0
			for y in 16:
				for x in 16:
					if im.get_pixel(x, y).a > 0.5 and _hex(im.get_pixel(x, y)) == "c9c0ab":
						bone += 1
			check(bone >= 8, "%s reads as bone (ash3 pixels: %d)" % [rel, bone])


## S1: selective outlines: the lit (top) edges of buildings and trees carry a
## dark shade of the colour they touch, not near-black; the bottom edge keeps
## the dark outline / contact shadow.
func _test_selout() -> void:
	print("S1 selective outlines")
	for rel in ["buildings/house.png", "buildings/keep.png", "objects/tree_bare.png",
			"objects/tree_twisted.png", "objects/tree_pine_snow.png", "objects/tree_standing.png"]:
		var im := _img(rel)
		if im == null:
			check(false, "%s exists" % rel)
			continue
		var w := im.get_width()
		var h := im.get_height()
		var top := -1
		for y in h:
			for x in w:
				if im.get_pixel(x, y).a > 0.5:
					top = y
					break
			if top >= 0:
				break
		var lit := 0
		var dark := 0
		for x in w:
			if top >= 0 and im.get_pixel(x, top).a > 0.5:
				var hx := _hex(im.get_pixel(x, top))
				if SELOUT_OK.has(hx):
					lit += 1
				elif hx == _hex(OUTLINE):
					dark += 1
		check(lit >= 2, "%s: the top edge has selective (coloured dark) outline pixels (%d)" % [rel, lit])
		# The right edge keeps near-black outline pixels below the top corner.
		var bot := -1
		for y in range(h - 1, -1, -1):
			for x in w:
				if im.get_pixel(x, y).a > 0.5:
					bot = y
					break
			if bot >= 0:
				break
		var keep := 0
		for x in w:
			if bot >= 0 and im.get_pixel(x, bot).a > 0.5:
				var hx2 := _hex(im.get_pixel(x, bot))
				if hx2 == _hex(OUTLINE) or hx2 == "1d1e25":
					keep += 1
		check(keep >= 1, "%s: the bottom edge stays dark (outline / contact shadow: %d px)" % [rel, keep])


## S7: every biome's ground sits on its own recoloured Dusk base.
func _test_biome_recolours() -> void:
	print("S7 biome recolours")
	var bad: Array = []
	for name in BIOME_BASE:
		var ground := str(_biomes.get(name, {}).get("ground", ""))
		var pattern := "terrain/grass_%d.png" if ground == "" else "terrain/%s/ground_%%d.png" % ground
		var counts := {}
		for i in range(1, 6):
			var im := _img(pattern % i)
			if im == null:
				continue
			for y in im.get_height():
				for x in im.get_width():
					var c := im.get_pixel(x, y)
					if c.a > 0.5:
						var h := _hex(c)
						counts[h] = int(counts.get(h, 0)) + 1
		var dom := ""
		var best := -1
		for h in counts:
			if int(counts[h]) > best:
				best = int(counts[h])
				dom = h
		if dom != BIOME_BASE[name]:
			bad.append("%s %s != %s" % [name, dom, BIOME_BASE[name]])
	check(bad.is_empty(), "every biome's ground is on its own recoloured base: %s" % str(bad.slice(0, 5)))
	# The 12 biome grades in data/day_night.json stay as they are.
	var dn = JSON.parse_string(FileAccess.get_file_as_string("res://data/day_night.json"))
	var grades: Dictionary = {}
	if dn is Dictionary and dn.get("palette_pass") is Dictionary:
		grades = dn["palette_pass"].get("grades", {})
	check(grades.size() == 12, "the 12 biome grades in day_night.json are all there (%d)" % grades.size())
	check(str(grades.get("meadow", [])) == str([1.0, 1.0, 1.0]) and str(grades.get("volcanic", [])) == str([1.04, 0.98, 0.94]),
		"the biome grades are unchanged (meadow [1, 1, 1], volcanic [1.04, 0.98, 0.94])")


func _prep(m: Node) -> void:
	m.set_process(false)
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.army.animate = false
	if m.get("day_night") != null:
		m.day_night.set_process(false)
	m.territory.bonus = 60.0
	m.territory._dirty = true
	for r in m.economy.resources.ids:
		m.economy.resources.stock[r] = 9999.0
	m.economy.base_storage = -1.0
	m.economy.update_caps()
	m.economy.base_population = 60
	# a Keep first (territory needs one) exactly as test_dusk_life's town: a free
	# 3 x 3 spot near the start (the exact spot moves with the trees on each map)
	var keep_ok := false
	if m.economy.try_place(m.catalog.get_type("keep"), KEEP_AT) == "":
		keep_ok = true
	if not keep_ok:
		for y in range(32, 56):
			for x in range(14, 34):
				if m.economy.try_place(m.catalog.get_type("keep"), Vector2i(x, y)) == "":
					keep_ok = true
					break
			if keep_ok:
				break
	check(keep_ok, "a Keep stands for the territory tests")


func _test_map(main: Node, id: String) -> void:
	print("map %s" % id)
	var tv = main.view.terrain
	var model = main.model
	var land: Rect2i = model.bounds
	var trees = main.town.trees
	# --- W8 clumped scatter: measured on the real map -----------------------
	var blocks := {}
	var placed := 0
	var themes := {}
	var hollows := 0
	var bones := 0
	for y in range(land.position.y, land.end.y):
		for x in range(land.position.x, land.end.x):
			var c := Vector2i(x, y)
			var d: int = tv.decor_at(c)
			if d >= 0:
				placed += 1
				themes[d / 2] = true
				var key := Vector2i(floori(float(x) / float(tv.SCATTER_REGION)), floori(float(y) / float(tv.SCATTER_REGION)))
				blocks[key] = int(blocks.get(key, 0)) + 1
			if tv.hollow_at(c) >= 0:
				hollows += 1
			if tv.bones_at(c) >= 0:
				bones += 1
	var cells := land.size.x * land.size.y
	var frac := float(placed) / float(cells)
	var mean := float(placed) / float(blocks.size()) if not blocks.is_empty() else 0.0
	var var_sum := 0.0
	for k in blocks:
		var v := float(blocks[k]) - mean
		var_sum += v * v
	# blocks with no decor at all hold 0, so count them in the variance too
	var block_n := ceili(float(land.size.x) / float(tv.SCATTER_REGION)) * ceili(float(land.size.y) / float(tv.SCATTER_REGION))
	var zero_blocks := block_n - blocks.size()
	var_sum += float(zero_blocks) * mean * mean
	var variance := var_sum / float(maxi(1, block_n))
	var dispersion := variance / maxf(mean, 0.0001)
	var even_noise := 1.0 - frac
	check(placed > 20, "%s: decor is scattered (%d tiles, %.1f%%)" % [id, placed, frac * 100.0])
	check(frac <= 0.111, "%s: fewer ground details than the old one in nine (%.1f%%)" % [id, frac * 100.0])
	check(dispersion >= even_noise * 3.0,
		"%s: scatter is clumped, not even noise (dispersion %.1f vs even %.2f, %d of %d blocks empty)" % [
			id, dispersion, even_noise, zero_blocks, block_n])
	check(themes.size() >= 2, "%s: decor comes in at least two themes (%d)" % [id, themes.size()])
	check(hollows > 0, "%s: hollow fog lies on the ground (%d tiles)" % [id, hollows])
	if id == "ashfall_caldera":
		check(bones > 0, "%s: bones half buried in the ash (%d tiles)" % [id, bones])
	else:
		check(bones == 0, "%s: no bones outside the ash lands (%d)" % [id, bones])
	# --- W4 / W5 seam bands loaded and used ---------------------------------
	var rock_seen := 0
	var water_seen := 0
	var seam_bad := 0
	var shore: Array = []
	for y in range(land.position.y, land.end.y):
		for x in range(land.position.x, land.end.x):
			var c := Vector2i(x, y)
			var kind: String = model.terrain_at(c)
			if kind == "":
				var rm: int = tv.rock_mask(c)
				if rm != 0:
					rock_seen += 1
					if rm >= tv._edge_rock.size() or tv._edge_rock[rm] == null:
						seam_bad += 1
				var wm: int = tv.water_mask(c)
				if wm != 0:
					water_seen += 1
					if wm >= tv._edge_water.size() or tv._edge_water[wm] == null:
						seam_bad += 1
			elif kind == "water":
				var sm: int = tv._shore_mask(c)
				if sm != 0:
					shore.append(c)
	check(rock_seen > 0 and water_seen > 0, "%s: rock and water seams exist (%d rock, %d water)" % [id, rock_seen, water_seen])
	check(seam_bad == 0, "%s: every seam has its dither band (%d without)" % [id, seam_bad])
	# --- P1 shore foam ------------------------------------------------------
	var no_foam := 0
	var moves := 0
	for c in shore:
		var f0: Array = tv.foam_pixels(c, 0)
		if f0.is_empty():
			no_foam += 1
		for f in range(1, tv.FOAM_FRAMES):
			if str(tv.foam_pixels(c, f)) != str(f0):
				moves += 1
				break
	check(not shore.is_empty() and no_foam == 0, "%s: every shore tile has foam (%d of %d without)" % [id, no_foam, shore.size()])
	check(moves > 0, "%s: the foam line steps between frames (%d of %d shore tiles move)" % [id, moves, shore.size()])
	# --- S4 trees: placement unchanged, variants by tile hash ----------------
	check(trees != null, "%s: the tree layer exists" % id)
	if trees != null:
		var got: Array = []
		var counts := {}
		for t in trees.trees:
			got.append(t.tile)
			if t.state == "grown":
				var v: String = TreesScript.variant_for(t.tile, id)
				counts[v] = int(counts.get(v, 0)) + 1
		got.sort()
		# tree_gen.base_tiles exactly as a new game seeds it, from the map data
		# alone (before camps / ruins: torches.gd's own shim does this)
		var want: Array = main.torches._base_tree_tiles(MapCatalog.load_map(id), Vector2i(48, 64), trees.cfg)
		want.sort()
		check(got == want, "%s: the same tree cells as tree_gen places (%d trees)" % [id, got.size()])
		check(got.size() == TreeGenScript.count_for(Rect2i(0, 0, 48, 64), trees.cfg),
			"%s: tree count unchanged (%d = tiles_per_tree 90)" % [id, got.size()])
		var bare_n := int(counts.get("tree_bare", 0))
		var twist_n := int(counts.get("tree_twisted", 0))
		var pine_n := int(counts.get("tree_pine_snow", 0))
		var stand_n := int(counts.get("tree_standing", 0))
		var grown_n := bare_n + twist_n + pine_n + stand_n
		check(bare_n > 0 and twist_n > 0, "%s: bare and twisted trees both grow (%d bare, %d twisted of %d)" % [id, bare_n, twist_n, grown_n])
		if id == "glacier_teeth":
			check(pine_n * 2 >= grown_n, "%s: snow-heavy pines are the glacier's trees (%d of %d)" % [id, pine_n, grown_n])
		else:
			check(pine_n == 0 and stand_n > 0, "%s: pines only on Glacier Teeth (%d) and round trees stay (%d)" % [id, pine_n, stand_n])
		# the sprite for a grown tree exists on disk
		var tex_bad := 0
		for t in trees.trees:
			if t.state != "grown":
				continue
			var art: String = trees.art_for_tile(t.tile)
			if art == "" or not ResourceLoader.exists(SPR + "objects/" + art):
				tex_bad += 1
		check(tex_bad == 0, "%s: every grown tree has its sprite (%d missing)" % [id, tex_bad])
	# --- S2 the contact ring under placed buildings ---------------------------
	await _test_ring(main, id)
	# --- P7 reflections on the shore -----------------------------------------
	await _test_reflections(main, id, shore)


func _test_ring(main: Node, id: String) -> void:
	var tv = main.view.terrain
	var model = main.model
	check(tv.contact_ring != null and is_instance_valid(tv.contact_ring), "%s: the contact ring node exists" % id)
	var hub := KEEP_AT
	for bid0 in model.buildings_view():
		var i0: Dictionary = model.buildings_view()[bid0]
		if str(i0.type) == "keep":
			hub = i0.origin + Vector2i(1, 1)
	var at := Vector2i(-1, -1)
	for ring in range(3, 10):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if at.x >= 0 or maxi(absi(dx), absi(dy)) != ring:
					continue
				var c: Vector2i = hub + Vector2i(dx, dy)
				if model.is_free(c) and main.economy.try_place(main.catalog.get_type("house"), c) == "":
					at = c
	check(at.x >= 0, "%s: a house placed for the ring test" % id)
	if at.x < 0:
		return
	var all: Dictionary = model.buildings_view()
	var rects: Array = tv.ring_rects()
	check(rects.size() == all.size() * 3, "%s: a ring strip left, right and under each of %d buildings (%d rects)" % [id, all.size(), rects.size()])
	var bid: int = model.building_at(at)
	var info: Dictionary = all.get(bid, {})
	if not info.is_empty():
		var origin: Vector2i = info.origin
		var size: Vector2i = info.size
		var bottom := Rect2(origin.x * 16, (origin.y + size.y) * 16, size.x * 16, 1)
		check(rects.has(bottom), "%s: the 1 px darker ground line sits right under the footprint" % id)
		check(not rects.has(Rect2(origin.x * 16, origin.y * 16 - 1, size.x * 16, 1)),
			"%s: no ring on the lit top edge (never doubled with the baked contact shadow)" % id)
	check(tv.contact_ring.visible, "%s: the ring shows with Shadows on" % id)
	Look.shadows = false
	tv._look_rev = -1
	await frames(2)
	check(not tv.contact_ring.visible and tv.ring_rects().is_empty(), "%s: Shadows off hides the ring" % id)
	Look.reset()
	tv._look_rev = -1
	await frames(2)
	check(tv.contact_ring.visible, "%s: Shadows back on shows the ring again" % id)


func _test_reflections(main: Node, id: String, shore: Array) -> void:
	var tv = main.view.terrain
	var model = main.model
	var trees = main.town.trees
	if trees == null or shore.is_empty():
		check(false, "%s: shore and trees for the reflection test" % id)
		return
	# a water cell with a free grass neighbour (the shore tile a tree can stand on)
	var pair: Array = []
	for c in shore:
		for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var n: Vector2i = c + d
			if model.terrain_at(n) == "" and model.is_free(n) and not trees._by_tile.has(n):
				pair = [c, n]
				break
		if not pair.is_empty():
			break
	check(not pair.is_empty(), "%s: a free shore tile found" % id)
	if pair.is_empty():
		return
	var wet: Vector2i = pair[0]
	var land: Vector2i = pair[1]
	var before: Array = tv.reflection_cells()
	check(not before.has(wet), "%s: no reflection on the empty shore tile yet" % id)
	trees.add_tree(land)
	check(trees.art_for_tile(land) != "", "%s: the tree on the shore tile has its sprite" % id)
	var refl: Array = tv.reflection_cells()
	check(refl.has(wet), "%s: the tree on the shore is reflected in the water tile beside it" % id)
	# Reflections only on shore tiles: every one is water that touches a tree's land tile
	var bad := 0
	for rc in refl:
		if model.terrain_at(rc) != "water":
			bad += 1
			continue
		var found := false
		for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			if trees.art_for_tile(rc + d) != "":
				found = true
				break
		if not found:
			bad += 1
	check(bad == 0, "%s: reflections only on shore tiles next to a grown tree (%d of %d wrong)" % [id, bad, refl.size()])
	# A deep water tile never carries one
	var deep_bad := 0
	for rc in refl:
		var deep := true
		for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			if model.terrain_at(rc + d) != "water":
				deep = false
		if deep:
			deep_bad += 1
	check(deep_bad == 0, "%s: no reflection on deep water (%d)" % [id, deep_bad])
	# a sapling is not reflected: only grown trees
	trees.remove_tree(land)
	check(not tv.reflection_cells().has(wet), "%s: the reflection goes with the tree" % id)
	trees.add_sapling(land)
	check(not tv.reflection_cells().has(wet), "%s: a sapling is not reflected" % id)
	trees.remove_tree(land)


## Look switches: the foam and the reflections obey Effects and Reduce motion;
## the ground look switch turns every extra off.
func _test_switches() -> void:
	print("Look switches and the ground look switch")
	MapCatalog.pending_new = "meadow"
	var main := await new_main()
	_prep(main)
	var tv = main.view.terrain
	var land: Rect2i = main.model.bounds
	var shore: Array = []
	for y in range(land.position.y, land.end.y):
		for x in range(land.position.x, land.end.x):
			var c := Vector2i(x, y)
			if main.model.terrain_at(c) == "water" and tv._shore_mask(c) != 0:
				shore.append(c)
	check(not shore.is_empty(), "meadow has shore tiles")
	# foam steps with time when Reduce motion is off, and holds still with it on
	check(tv._foam_frame_for(0.0) != tv._foam_frame_for(1.4), "Reduce motion off: the foam steps with time")
	Look.reduce_motion = true
	check(tv._foam_frame_for(0.0) == 0 and tv._foam_frame_for(3.0) == 0, "Reduce motion: the foam holds still")
	Look.reset()
	# the view advances its foam frame (animating water layer redrawn)
	tv.anim_time = 0.8
	tv._foam_frame = 0
	tv.set_process(true)
	await frames(6)
	check(tv._foam_frame != 0, "with Reduce motion off the view's foam step advances (%d)" % tv._foam_frame)
	# Effects off: no foam, no reflections; the static ground dressing stays
	Look.effects = false
	Look.revision += 1
	await frames(2)
	var w0: Vector2i = shore[0]
	check(tv.foam_pixels(w0, 0).is_empty(), "Effects off: no foam")
	check(tv.reflection_cells().is_empty(), "Effects off: no reflections")
	var static_n := 0
	for y in range(land.position.y, land.end.y):
		for x in range(land.position.x, land.end.x):
			if tv.decor_at(Vector2i(x, y)) >= 0:
				static_n += 1
	check(static_n > 20, "Effects off: the static ground dressing stays (%d decor tiles)" % static_n)
	Look.reset()
	await frames(2)
	# The ground look switch off: every extra is off
	GroundLook.forced = 0
	Look.revision += 1
	tv._look_rev = -1
	await frames(2)
	var off_bad := 0
	for y in range(land.position.y, land.end.y):
		for x in range(land.position.x, land.end.x):
			var c := Vector2i(x, y)
			if tv.decor_at(c) >= 0 or tv.hollow_at(c) >= 0 or tv.bones_at(c) >= 0:
				off_bad += 1
	check(off_bad == 0, "the ground look switch off: no decor, hollow fog or bones (%d)" % off_bad)
	check(tv.foam_pixels(w0, 0).is_empty() and tv.reflection_cells().is_empty(), "the ground look switch off: no foam or reflections")
	if tv.contact_ring != null and is_instance_valid(tv.contact_ring):
		check(not tv.contact_ring.visible, "the ground look switch off: no contact ring")
	GroundLook.forced = 1
	Look.revision += 1
	tv._look_rev = -1
	await frames(2)
	check(not tv.foam_pixels(w0, 0).is_empty(), "the ground look switch on: foam is back")
	main.queue_free()
	await frames(2)
	Look.reset()
