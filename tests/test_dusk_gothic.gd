extends "res://tests/test_base.gd"
## Dusk C-gothic: the gothic dark details.
##  - a fallen enemy leaves a dark stain (and its body for a moment) that
##    fades within 3 s; Reduce motion drops the fade animation; never on the
##    player's own soldiers; off with Effects off and with the stain switch off
##  - the camp hall and the cave sprites keep their canvas sizes
##  - the ground and stone tiles carry grit (dither / cracks), not flat fills
##  - buildings and units carry a dark underside (heavy silhouettes)
##  - the UI frames keep the exact sizes B-uiclear shipped
## Run: godot --headless --path . -s res://tests/test_dusk_gothic.gd

const ImpactsScript := preload("res://scripts/impacts.gd")
const Tex := preload("res://scripts/tex_cache.gd")
const FX_DIR := "res://assets/sprites/fx/"
const SPR_DIR := "res://assets/sprites/"
## Dusk palette colours the gothic checks look for (assets/palette/corner_kingdoms.gpl).
const C_OUTLINE := Color("1a1420")
const C_GREY1 := Color("4b4e54")
const C_ASH1 := Color("736a5e")
const C_COLD1 := Color("283a49")


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	_test_gothic_places()
	_test_grit()
	_test_heavy()
	_test_ui_frames()
	var main := await new_main()
	await _test_stain(main)
	main.queue_free()
	await frames(2)
	ImpactsScript.forced = -1
	Look.reset()
	finish("dusk gothic tests")


func _img(rel: String) -> Image:
	var path := ProjectSettings.globalize_path(SPR_DIR + rel)
	if not FileAccess.file_exists(path):
		return null
	return Image.load_from_file(path)


func _is_iron(c: Color) -> bool:
	# blackened iron / gothic stone tones: the grey, cold and ash ramps
	var h := c.to_html(false)
	var pal := {"23262c": 1, "4b4e54": 1, "67696d": 1, "959596": 1, "c0c0bb": 1,
		"15232f": 1, "283a49": 1, "405664": 1, "607580": 1,
		"4e463d": 1, "736a5e": 1, "9d9484": 1, "c9c0ab": 1}
	return pal.has(h)


## Rule 2: gothic shapes for the enemy places (camp hall, cave mouths).
func _test_gothic_places() -> void:
	print("gothic shapes for enemy places")
	var camp := _img("buildings/camp_hall_camp.png")
	check(camp != null and camp.get_width() == 32 and camp.get_height() == 32,
		"camp_hall_camp.png is still 32 x 32 (2 x 2 tiles)")
	if camp != null:
		var iron := 0
		var ash := 0
		for y in camp.get_height():
			for x in camp.get_width():
				var c := camp.get_pixel(x, y)
				if c.a < 0.5:
					continue
				if _is_iron(c):
					iron += 1
				if c.to_html(false) == C_ASH1.to_html(false) or c.to_html(false) == "9d9484":
					ash += 1
		check(iron >= 24, "the enemy camp hall has iron fence / ironwork pixels (%d)" % iron)
		check(ash >= 20, "the enemy camp hall has gothic stone (ash) pixels (%d)" % ash)
		check(camp.get_pixel(15, 9).a > 0.5 or camp.get_pixel(16, 9).a > 0.5,
			"the enemy camp hall keeps its banner pole over the hall")
	var cave := _img("buildings/cave.png")
	check(cave != null and cave.get_width() == 32 and cave.get_height() == 32,
		"cave.png is still 32 x 32 (2 x 2 tiles)")
	for rel in ["buildings/cave.png", "buildings/cave_cleared.png"]:
		var im := _img(rel)
		if im == null:
			check(false, "%s exists" % rel)
			continue
		check(im.get_width() == 32 and im.get_height() == 32, "%s is 32 x 32" % rel)
		# Mouth interior = dark pixels (outline or shadow) in the middle band.
		var widths: Array[int] = []
		var mouth := 0
		for y in range(14, 31):
			var run := 0
			for x in range(8, 24):
				var c := im.get_pixel(x, y)
				if c.to_html(false) == C_OUTLINE.to_html(false) or c.to_html(false) == "1d1e25":
					run += 1
				mouth += 1 if _is_iron(c) else 0
			widths.append(run)
		var top := -1
		for i in widths.size():
			if widths[i] > 0:
				top = i
				break
		check(top >= 0 and widths[top] <= 3,
			"%s: the mouth starts as a narrow point (%s)" % [rel, str(widths.slice(maxi(top, 0), maxi(top, 0) + 4))])
		var widen := top >= 0 and widths[mini(top + 3, widths.size() - 1)] > widths[top]
		check(widen, "%s: the mouth widens under the point (pointed arch)" % rel)
		if rel == "buildings/cave.png":
			check(mouth >= 12, "the open cave's mouth carries iron gate bars (%d iron pixels)" % mouth)
	# Gameplay footprints unchanged.
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/buildings.json"))
	var size_ok := false
	for b in data.get("camps", []):
		if str(b.get("id", "")) == "camp_hall":
			var sz: Array = b.get("size", [])
			size_ok = sz.size() == 2 and int(sz[0]) == 2 and int(sz[1]) == 2
	check(size_ok, "camp_hall is still size [2, 2] in data/buildings.json")


## Rule 3: grit. The ground and stone tiles carry fine dither and cracks
## instead of a flat base fill: measured on the real sprites, the most common
## colour covers at most 72% of a ground tile (68% of a dungeon floor slab)
## and there are at least 4 colours in it.
func _test_grit() -> void:
	print("grit on the ground and stone")
	var biome_dirs := ["autumn", "badlands", "coast", "desert", "forest", "heath", "mountain",
		"saltflat", "swamp", "tundra", "volcanic"]
	var tiles: Array[String] = []
	for i in range(1, 6):
		tiles.append("terrain/grass_%d.png" % i)
	for b in biome_dirs:
		for i in range(1, 6):
			tiles.append("terrain/%s/ground_%d.png" % [b, i])
	var flat: Array = []
	var few: Array = []
	for rel in tiles:
		var im := _img(rel)
		if im == null:
			check(false, "%s exists" % rel)
			continue
		var counts := {}
		for y in im.get_height():
			for x in im.get_width():
				var c := im.get_pixel(x, y)
				if c.a < 0.5:
					continue
				var h := c.to_html(false)
				counts[h] = int(counts.get(h, 0)) + 1
		var total := 0
		for h in counts:
			total += int(counts[h])
		var dom := 0.0
		for h in counts:
			dom = maxf(dom, float(counts[h]) / maxf(1.0, float(total)))
		if dom > 0.72:
			flat.append("%s %.2f" % [rel.get_file(), dom])
		if counts.size() < 4:
			few.append("%s %d" % [rel.get_file(), counts.size()])
	check(flat.is_empty(), "no ground tile is a flat fill (dom <= 0.72): %s" % str(flat.slice(0, 4)))
	check(few.is_empty(), "every ground tile mixes 4+ colours: %s" % str(few.slice(0, 4)))
	for v in 4:
		var im := _img("dungeon/floor_%d.png" % v)
		if im == null:
			check(false, "dungeon/floor_%d.png exists" % v)
			continue
		var counts := {}
		for y in im.get_height():
			for x in im.get_width():
				var c := im.get_pixel(x, y)
				if c.a < 0.5:
					continue
				var h := c.to_html(false)
				counts[h] = int(counts.get(h, 0)) + 1
		var total := 0
		for h in counts:
			total += int(counts[h])
		var dom := 0.0
		for h in counts:
			dom = maxf(dom, float(counts[h]) / maxf(1.0, float(total)))
		check(dom <= 0.68, "dungeon floor_%d is dithered stone, not a flat slab (%.2f)" % [v, dom])


## Rule 4: heavy silhouettes. A dark contact shadow under buildings and units
## (the lowest opaque row is the contact shadow where the sprite still has a
## free row under its base), and a dark underside on the units: in its lowest
## 3 opaque rows every pixel is outline, one of the sprite's three main colours
## (kept for the readability check) or a dark ramp-floor tone.
func _test_heavy() -> void:
	print("heavy silhouettes")
	var shadow := Color("1d1e25")
	var outline := C_OUTLINE
	for rel in ["buildings/house.png", "buildings/storehouse.png", "buildings/keep.png"]:
		var im := _img(rel)
		if im == null:
			check(false, "%s exists" % rel)
			continue
		var row := _last_opaque_row(im)
		var n := 0
		for x in im.get_width():
			var c := im.get_pixel(x, row)
			if c.a > 0.5 and c.is_equal_approx(shadow):
				n += 1
		check(row >= im.get_height() - 3,
			"%s: the contact shadow is right under the base (row %d)" % [rel, row])
		check(n >= 6, "%s has a contact shadow along its lowest row (%d px)" % [rel, n])
	var enemy := _img("units/enemy_0.png")
	if enemy != null:
		var row := _last_opaque_row(enemy)
		var n := 0
		for x in enemy.get_width():
			var c := enemy.get_pixel(x, row)
			if c.a > 0.5 and c.is_equal_approx(outline):
				n += 1
		check(n >= 3, "enemy_0.png has a contact shadow under its feet (%d px)" % n)
	else:
		check(false, "units/enemy_0.png exists")
	var floor_dark := ["1a1420", "1d1e25", "23262c", "291f25", "410916", "5e4100", "19273a",
		"5d240e", "072618", "030711", "005b50", "4e463d", "481015"]
	var units := ["melee_0", "archer_0", "orc_0", "enemy_0", "skeleton_0", "skelmage_0",
		"zombie_0", "wolf_0", "wolf_frost_0", "wolf_night_0", "boss_0", "orc_archer_0",
		"camp_melee_0", "camp_ranged_0"]
	var heavy_bad: Array = []
	for u in units:
		var im := _img("units/%s.png" % u)
		if im == null:
			check(false, "units/%s.png exists" % u)
			continue
		var counts := {}
		var order := {}
		var idx := 0
		for y in im.get_height():
			for x in im.get_width():
				var c := im.get_pixel(x, y)
				if c.a < 0.5 or c.is_equal_approx(outline):
					continue
				var h := c.to_html(false)
				if not counts.has(h):
					counts[h] = 0
					order[h] = idx
				counts[h] = int(counts[h]) + 1
				idx += 1
		var keys: Array = counts.keys()
		keys.sort_custom(func(a, b):
			if int(counts[a]) != int(counts[b]):
				return int(counts[a]) > int(counts[b])
			return int(order[a]) < int(order[b]))
		var main := {}
		for k in keys.slice(0, 3):
			main[k] = true
		var ymax := _last_opaque_row(im)
		var bad := 0
		for y in range(maxi(0, ymax - 2), ymax + 1):
			for x in im.get_width():
				var c := im.get_pixel(x, y)
				if c.a < 0.5:
					continue
				var h := c.to_html(false)
				if h == "1a1420" or main.has(h) or floor_dark.has(h):
					continue
				bad += 1
		if bad > 0:
			heavy_bad.append("%s %d" % [u, bad])
	check(heavy_bad.is_empty(), "every unit has a dark underside (no light detail tones in its lowest rows): %s" % str(heavy_bad))


func _last_opaque_row(im: Image) -> int:
	for y in range(im.get_height() - 1, -1, -1):
		for x in im.get_width():
			if im.get_pixel(x, y).a > 0.5:
				return y
	return -1


## Rule 6: UI as carved stone and dark iron, but slim. The panel frames keep
## the exact sizes B-uiclear shipped (style, not size), and the frames read as
## worn stone / blackened iron with tiny rivets instead of wood and gold.
func _test_ui_frames() -> void:
	print("UI frames: carved stone and dark iron, same sizes")
	var sizes := {
		"ui/frame.png": Vector2i(16, 16), "ui/shop_frame.png": Vector2i(16, 16),
		"ui/bar.png": Vector2i(6, 6), "ui/minimap_frame.png": Vector2i(6, 6),
		"ui/button.png": Vector2i(8, 8), "ui/button_hover.png": Vector2i(8, 8),
		"ui/button_pressed.png": Vector2i(8, 8), "ui/knob.png": Vector2i(5, 9),
		"ui/knob_hover.png": Vector2i(5, 9), "ui/slider_track.png": Vector2i(4, 4),
		"ui/slider_fill.png": Vector2i(4, 4),
	}
	for rel in sizes:
		var im := _img(rel)
		if im == null:
			check(false, "%s exists" % rel)
			continue
		check(im.get_width() == sizes[rel].x and im.get_height() == sizes[rel].y,
			"%s stays %d x %d (%d x %d)" % [rel, sizes[rel].x, sizes[rel].y, im.get_width(), im.get_height()])
	var frame := _img("ui/frame.png")
	if frame != null:
		iron_count(frame, "ui/frame.png")
		var gold2 := Color("cca82b")
		var gold := 0
		for y in frame.get_height():
			for x in frame.get_width():
				var c := frame.get_pixel(x, y)
				if c.a > 0.5 and c.is_equal_approx(gold2):
					gold += 1
		check(gold == 0, "frame.png has no gold rivets any more (%d)" % gold)
		# 9-slice geometry unchanged: outline border, 4 px frame, dark fill
		check(frame.get_pixel(0, 0).to_html(false) == "1a1420" and frame.get_pixel(15, 15).to_html(false) == "1a1420",
			"frame.png keeps its 1 px outline border")
		check(frame.get_pixel(6, 6).to_html(false) == "1d1e25", "frame.png keeps its dark inner fill")
	var shop := _img("ui/shop_frame.png")
	if shop != null:
		var gold2 := Color("cca82b")
		var n := 0
		for y in shop.get_height():
			for x in shop.get_width():
				var c := shop.get_pixel(x, y)
				if c.a > 0.5 and c.is_equal_approx(gold2):
					n += 1
		check(n >= 8, "shop_frame.png stays gold for the open shop (%d gold px)" % n)
	var b := _img("ui/bar.png")
	if b != null:
		iron_count(b, "ui/bar.png")


## True when the sprite carries worn stone / dark iron tones (grey, cold, ash).
func iron_count(im: Image, rel: String) -> void:
	var n := 0
	for y in im.get_height():
		for x in im.get_width():
			var c := im.get_pixel(x, y)
			if c.a > 0.5 and _is_iron(c):
				n += 1
	check(n >= 6, "%s reads as worn stone / dark iron (%d iron px)" % [rel, n])


## Rule 1: death leaves a mark.
func _test_stain(main: Node) -> void:
	print("death leaves a mark")
	var army = main.army
	var fx = main.impacts
	army.animate = false
	main.view.animate = false
	ImpactsScript.forced = 1
	Look.reset()
	for f in ImpactsScript.STAIN_FRAMES:
		var tex: Texture2D = Tex.tex(FX_DIR + "stain_%d.png" % f)
		check(tex != null, "fx/stain_%d.png is a sprite" % f)
	check(ImpactsScript.STAIN_TIME <= 3.0, "a stain fades within 3 s (%.1f s)" % ImpactsScript.STAIN_TIME)
	check(ImpactsScript.BODY_TIME > 0.0 and ImpactsScript.BODY_TIME < ImpactsScript.STAIN_TIME,
		"the body shows for a moment, then only the stain is left (%.1f s)" % ImpactsScript.BODY_TIME)
	fx.stains.clear()
	var foe: Dictionary = army.spawn("burrowling", Vector2i(30, 45))
	army.kill(foe)
	check(fx.stains.size() == 1, "a fallen enemy leaves a stain (%d)" % fx.stains.size())
	if fx.stains.size() == 1:
		var s: Dictionary = fx.stains[0]
		check(s.at == Vector2i((foe.pos + Vector2(0, 4)).round()),
			"the stain lies at the fallen unit's feet (%s vs %s)" % [str(s.at), str(foe.pos)])
		check(str(s.body) == "res://assets/sprites/units/%s_0.png" % army.sprite_of(foe) and Tex.tex(str(s.body)) != null,
			"the body keeps the fallen enemy's own sprite for a moment (%s)" % str(s.body))
		check(fx.effects.back().name == "puff", "the existing death puff still starts with it")
		check(fx.stain_frame(s) == 0, "the stain starts on its strongest frame")
		fx.step(ImpactsScript.BODY_TIME + 0.05)
		check(fx.stains.size() == 1 and fx.stain_frame(s) == 0, "early: the stain is still frame 0")
		fx.step(0.5)
		var mid: int = fx.stain_frame(s)
		check(mid == 1, "the stain fades to its middle frame (%d)" % mid)
		check(fx.stain_shows_body(s) == false, "the body is gone once the moment has passed")
		fx.step(0.8)
		check(fx.stains.size() == 1 and fx.stain_frame(s) == 2, "the fade reaches its last frame (%d)" % fx.stain_frame(s))
		fx.step(0.7)
		check(fx.stains.is_empty(), "the stain is gone before 3 s (%d left at %.2f s)" % [fx.stains.size(), ImpactsScript.STAIN_TIME])
	# Gone by 3 s (a fresh one, stepped a full 3 s in one go).
	fx.stains.clear()
	var foe2: Dictionary = army.spawn("burrowling", Vector2i(31, 45))
	army.kill(foe2)
	check(fx.stains.size() == 1, "second enemy: one stain")
	fx.step(3.0)
	check(fx.stains.is_empty(), "the stain is gone within 3 s (%d left)" % fx.stains.size())

	# Never on the player's own soldiers.
	fx.stains.clear()
	var mate: Dictionary = army.spawn("melee", Vector2i(29, 45))
	army.kill(mate)
	check(fx.stains.is_empty(), "own soldiers in the town leave no stain (%d)" % fx.stains.size())

	# Reduce motion: the stain appears and goes without the fade animation.
	Look.reduce_motion = true
	fx.stains.clear()
	var foe3: Dictionary = army.spawn("burrowling", Vector2i(32, 45))
	army.kill(foe3)
	check(fx.stains.size() == 1, "Reduce motion: the stain still appears")
	if fx.stains.size() == 1:
		var s3: Dictionary = fx.stains[0]
		fx.step(ImpactsScript.STAIN_TIME * 0.45)
		check(fx.stain_frame(s3) == 0, "Reduce motion: no fade animation (frame 0 early)")
		fx.step(ImpactsScript.STAIN_TIME * 0.5)
		check(fx.stains.size() == 1 and fx.stain_frame(s3) == 0, "Reduce motion: still frame 0 late")
		fx.step(ImpactsScript.STAIN_TIME * 0.2)
		check(fx.stains.is_empty(), "Reduce motion: the stain goes within 3 s (%d left)" % fx.stains.size())
	Look.reset()

	# Switch off: Effects off, and the stain's own switch.
	fx.stains.clear()
	Look.effects = false
	var foe4: Dictionary = army.spawn("burrowling", Vector2i(33, 45))
	army.kill(foe4)
	check(fx.stains.is_empty(), "Effects off: no stain (%d)" % fx.stains.size())
	Look.reset()
	ImpactsScript.forced = 0
	var foe5: Dictionary = army.spawn("burrowling", Vector2i(34, 45))
	army.kill(foe5)
	check(fx.stains.is_empty(), "the stain switch off: no stain (%d)" % fx.stains.size())
	ImpactsScript.forced = 1
	fx.stains.clear()
