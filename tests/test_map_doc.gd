extends "res://tests/test_base.gd"
## Map editor stage 1: the document model only (load / edit / undo / validate /
## save) with no window. Run:
##   godot --headless --path . -s res://tests/test_map_doc.gd

const TMP := "user://test_map_editor/"
const SHIPPED := ["meadow", "glacier_teeth", "ashfall_caldera"]


func _initialize() -> void:
	_clean()
	print("--- the three shipped maps round-trip ---")
	for id in SHIPPED:
		test_shipped(str(id))
	print("--- the New game list ---")
	test_new_game_list()
	print("--- a new map ---")
	test_blank()
	print("--- painting water and rock ---")
	test_paint()
	print("--- paint_terrain: one kind clears the other ---")
	test_paint_terrain()
	print("--- erase_rect: water, rock, caves and objects in one step ---")
	test_erase_rect()
	print("--- each problem's tile and field ---")
	test_problem_list()
	print("--- caves ---")
	test_caves()
	print("--- objects ---")
	test_objects()
	print("--- the start tile ---")
	test_start()
	print("--- undo and redo ---")
	test_undo()
	print("--- saving ---")
	test_save()
	print("--- what the editor refuses ---")
	test_refusals()
	print("--- files the game must not load ---")
	test_bad_files()
	print("--- a cave's dungeon name follows its dungeon ---")
	test_dungeon_name_follows()
	print("--- the history: %d steps, the next edit drops the oldest ---" % MapDoc.HISTORY)
	test_history_depth()
	finish("map doc tests")


func test_shipped(id: String) -> void:
	var doc := MapDoc.open(id)
	check(doc != null, "%s opens" % id)
	if doc == null:
		return
	check(not doc.dirty, "%s: opening is not an edit" % id)
	check(doc.data.keys() == ["id", "name", "biome", "info", "start_camera_tile",
		"water", "obstacles", "caves", "objects"], "%s: the file's key order is kept" % id)
	var disk := _parsed("res://data/maps/%s.json" % id)
	var out := _parse(doc.to_json())
	check(out == disk, "%s: every value survives the round trip" % id)
	check(doc.to_json() == doc.to_json(), "%s: writing twice is the same text" % id)
	var p := doc.problems()
	check(p.is_empty(), "%s: no problems (%s)" % [id, str(p)])
	var err := doc.save(TMP)
	check(err == "", "%s: saves into the editor folder (%s)" % [id, err])
	var again := MapDoc.open(id, TMP)
	check(again != null and again.to_json() == doc.to_json(), "%s: reads back byte for byte" % id)


## The New game list (data/maps/maps.json): read it, write it back unchanged
## byte for byte, add one id to a user:// copy, refuse what cannot be added.
## data/maps/ is only ever read (the md5 checks in the UI suite prove it).
func test_new_game_list() -> void:
	var shipped := "res://data/maps/maps.json"
	var real := FileAccess.get_file_as_string(shipped)
	var ids := MapDoc.list_ids(shipped)
	check(ids == SHIPPED, "the shipped New game list is meadow, glacier_teeth, ashfall_caldera (%s)" % str(ids))
	check(MapDoc.list_ids(TMP + "no_list.json").is_empty(), "a list that is not there lists nothing")
	# A user:// copy of the shipped list, with real map files beside it (the three
	# shipped maps were just saved into TMP by test_shipped; islet is a real map).
	_write(TMP + "maps.json", real)
	_write(TMP + "islet.json", FileAccess.get_file_as_string("res://data/maps/greycrag_pass.json"))
	var copy := TMP + "maps.json"
	check(MapDoc.list_ids(copy) == SHIPPED, "the user:// copy lists the same three")
	# Written back unchanged: the shipped file's bytes, indent, key order and
	# final newline (the same writer add_to_list uses).
	check(MapDoc._write_list(MapDoc._list_info(copy), MapDoc.list_ids(copy), TMP + "maps_rt.json"),
		"the list writer takes the list")
	check(FileAccess.get_file_as_string(TMP + "maps_rt.json") == real,
		"an unchanged list is written back byte for byte")
	# Add: the id goes at the end, the rest of the file is exactly as it was.
	check(MapDoc.add_to_list("islet", copy), "a map file in that folder is added")
	check(MapDoc.list_ids(copy) == SHIPPED + ["islet"], "the new id is last (%s)" % str(MapDoc.list_ids(copy)))
	var want := real.replace('"ashfall_caldera"\n', '"ashfall_caldera",\n    "islet"\n')
	check(FileAccess.get_file_as_string(copy) == want, "only the list's last line changed (byte for byte)")
	check(MapDoc._list_info(copy) == MapDoc._list_info(shipped), "the info line is kept")
	# What cannot be added: already listed, no map file, an empty id. Each false,
	# the file's bytes untouched.
	var before := FileAccess.get_md5(copy)
	check(not MapDoc.add_to_list("meadow", copy), "an id already on the list is refused")
	check(not MapDoc.add_to_list("nowhere", copy), "an id with no map file in the folder is refused")
	check(not MapDoc.add_to_list("", copy), "an empty id is refused")
	check(not MapDoc.add_to_list("   ", copy), "an id of spaces is refused")
	check(FileAccess.get_md5(copy) == before, "the refused adds left the file's bytes alone")
	check(FileAccess.get_file_as_string(shipped) == real, "the shipped maps.json was never written")


func test_blank() -> void:
	var b := MapDoc.blank("test_map", "Test Map")
	check(b.id() == "test_map" and b.name() == "Test Map", "blank keeps the id and name")
	check(b.biome() == "meadow", "blank starts on the meadow biome")
	check(b.start_tile() == Vector2i(24, 32), "blank starts in the middle (%s)" % str(b.start_tile()))
	check(b.data["water"].is_empty() and b.data["obstacles"].is_empty(), "blank has no water or rock")
	check(b.caves().is_empty() and b.objects().is_empty(), "blank has no caves or objects")
	check(not b.dirty, "a blank map is not dirty")
	check(b.problems() == ["the map needs at least one cave (clearing them grows the land)"],
		"a blank map has exactly one problem (%s)" % str(b.problems()))


func test_paint() -> void:
	var b := MapDoc.blank("water_map", "Water Map")
	check(b.paint_rect("water", Rect2i(10, 10, 3, 2)), "paint a lake")
	check(b.is_water(Vector2i(10, 10)) and b.is_water(Vector2i(12, 11)), "every painted tile is water")
	check(not b.is_water(Vector2i(13, 10)) and not b.is_water(Vector2i(10, 12)), "the tiles just outside are land")
	check(b.dirty, "painting marks the document dirty")
	check(b.paint_rect("obstacles", Rect2i(20, 25, 5, 1)), "paint a rock wall")
	check(b.is_obstacle(Vector2i(24, 25)) and not b.is_obstacle(Vector2i(20, 26)), "one row of rock")
	check(not b.paint_rect("grass", Rect2i(0, 0, 2, 2)), "only water and obstacles are painted")
	check(not b.paint_rect("water", Rect2i(100, 100, 5, 5)), "a rect off the map paints nothing")
	check(b.paint_rect("water", Rect2i(44, 0, 10, 2)), "a rect hanging off the edge is clipped")
	var last: Array = b.data["water"][b.data["water"].size() - 1]
	check(last == [44, 0, 4, 2], "clipped to %s" % str(last))
	check(b.paint_rect("water", Rect2i(11, 10, 1, 1), false), "erase one tile out of the lake")
	check(not b.is_water(Vector2i(11, 10)), "the erased tile is land")
	check(b.is_water(Vector2i(10, 10)) and b.is_water(Vector2i(12, 10)) and b.is_water(Vector2i(11, 11)),
		"the lake around the hole is still water")
	b.add_cave(Vector2i(5, 5))
	check(b.problems().is_empty(), "a map with one cave and these lakes is fine (%s)" % str(b.problems()))


func test_paint_terrain() -> void:
	var b := MapDoc.blank("terrain_map", "Terrain Map")
	check(b.paint_rect("obstacles", Rect2i(20, 30, 6, 2)), "a rock band goes in (paint_rect)")
	check(b.is_obstacle(Vector2i(25, 31)), "the band reaches x 25")
	var rocky := b.to_json()
	# A lake over the band's left half: the band is cut, what is left stays.
	check(b.paint_terrain("water", Rect2i(20, 30, 3, 2)), "paint_terrain takes a lake")
	check(b.is_water(Vector2i(20, 30)) and b.is_water(Vector2i(22, 31)),
		"every tile of the rect is water")
	check(not b.is_obstacle(Vector2i(20, 30)) and not b.is_obstacle(Vector2i(22, 31)),
		"the rock under the new lake is gone (one kind per tile)")
	check(b.data["obstacles"] == [[23, 30, 3, 2]],
		"the rock band is cut to the rest (%s)" % str(b.data["obstacles"]))
	check(b.is_obstacle(Vector2i(25, 31)), "the rest of the band is still rock")
	check(b.can_undo() and b.undo() and b.to_json() == rocky,
		"one undo puts the whole band back, exactly")
	check(b.redo() and not b.is_obstacle(Vector2i(20, 30)) and b.is_water(Vector2i(20, 30)),
		"and one redo paints the lake again")
	# Rock over the lake: the water goes there, the far side of the lake stays.
	check(b.paint_terrain("obstacles", Rect2i(21, 30, 1, 1)), "rock can be painted over water")
	check(b.is_obstacle(Vector2i(21, 30)) and not b.is_water(Vector2i(21, 30)),
		"that tile is rock, not water")
	check(b.is_water(Vector2i(20, 30)) and b.is_water(Vector2i(22, 30)), "the lake around it is water")
	# Clipped to the map, like paint_rect.
	check(b.paint_terrain("water", Rect2i(44, 60, 10, 10)), "a lake hanging off the corner is clipped")
	var last: Array = b.data["water"][b.data["water"].size() - 1]
	check(last == [44, 60, 4, 4], "clipped to %s" % str(last))
	# Refusals open no undo step.
	var c := MapDoc.blank("refuse_terrain", "Refuse Terrain")
	var text := c.to_json()
	check(not c.can_undo(), "a blank map has no history")
	check(not c.paint_terrain("grass", Rect2i(0, 0, 2, 2)), "only water and obstacles are painted")
	check(not c.paint_terrain("water", Rect2i(100, 100, 5, 5)), "a lake off the map paints nothing")
	check(not c.can_undo(), "the refused paints opened no undo step")
	check(c.to_json() == text, "and changed nothing")


func test_erase_rect() -> void:
	var b := MapDoc.blank("erase_map", "Erase Map")
	b.paint_terrain("water", Rect2i(10, 10, 4, 3))       # a lake
	b.paint_terrain("obstacles", Rect2i(20, 10, 6, 2))   # a rock line
	b.add_cave(Vector2i(12, 20))                         # a cave in the rect
	b.add_cave(Vector2i(5, 5))                           # a cave outside it
	b.add_object("barrel", Vector2i(30, 10))             # an object in the rect
	b.add_object("door", Vector2i(34, 10))               # an object outside it
	var before := b.to_json()
	var r := Rect2i(10, 10, 22, 12)                      # x 10..31, y 10..21
	check(b.erase_rect(r), "erase_rect takes water, rock, a cave and an object")
	check(not b.is_water(Vector2i(10, 10)) and not b.is_water(Vector2i(13, 12)), "the lake is gone")
	check(not b.is_obstacle(Vector2i(20, 10)) and not b.is_obstacle(Vector2i(25, 11)),
		"the rock line is gone")
	check(b.cave_at(Vector2i(12, 20)) == -1, "the cave in the rect is gone")
	check(b.object_at(Vector2i(30, 10)) == -1, "the object in the rect is gone")
	check(b.cave_at(Vector2i(5, 5)) >= 0, "the cave outside the rect stays")
	check(b.object_at(Vector2i(34, 10)) >= 0, "the object outside the rect stays")
	check(b.can_undo() and b.undo() and b.to_json() == before,
		"one undo puts water, rock, cave and object back, exactly")
	# A rect that holds none of the four: false, and no undo step.
	var c := MapDoc.blank("empty_erase", "Empty Erase")
	var text := c.to_json()
	check(not c.can_undo(), "a blank map has no history")
	check(not c.erase_rect(Rect2i(4, 4, 3, 3)), "erasing empty land returns false")
	check(not c.erase_rect(Rect2i(100, 100, 4, 4)), "a rect off the map erases nothing")
	check(not c.can_undo(), "neither opened an undo step")
	check(c.to_json() == text, "and nothing changed")
	# A rect over part of a lake takes that part only.
	c.paint_rect("water", Rect2i(10, 10, 4, 4))
	var lake := c.to_json()
	check(c.erase_rect(Rect2i(11, 11, 2, 2)), "erase two of the lake's rows and columns")
	check(c.is_water(Vector2i(10, 10)) and c.is_water(Vector2i(13, 13)),
		"the lake's corners stay water")
	check(not c.is_water(Vector2i(11, 11)), "the middle is land")
	check(c.undo() and c.to_json() == lake, "one undo restores the whole lake, exactly")


func test_problem_list() -> void:
	# The one list, on every shipped map file ...
	for id in SHIPPED + ["greycrag_pass"]:
		var d := MapDoc.open(str(id))
		check(d != null, "%s opens for its problem list" % id)
		if d != null:
			_checks_problem_list(d, str(id))
	# ... and on the broken fixtures test_bad_files builds (below).
	# A Keep with one water tile inside its 3 x 3: the first bad cell.
	var keep := MapDoc.blank("keep_wet", "Keep Wet")
	keep.add_cave(Vector2i(5, 5))
	keep.paint_terrain("water", Rect2i(23, 31, 1, 1))
	var kp: Array = keep.problem_list()
	check(kp.size() == 1, "a wet Keep is one problem (%s)" % str(_texts(kp)))
	if kp.size() == 1:
		check(str(kp[0].get("text", "")).contains("Keep needs 3 x 3 clear tiles"),
			"it is the Keep problem (%s)" % str(kp[0].get("text", "")))
		check(kp[0].get("tile", Vector2i.ZERO) == Vector2i(23, 31),
			"the Keep problem points at the first bad cell (%s)" % str(kp[0].get("tile")))
		check(str(kp[0].get("field", "x")) == "", "and names no field (%s)" % str(kp[0].get("field")))
	# A cave with rock under it: the cave's tile.
	var cr := MapDoc.blank("cave_rock", "Cave Rock")
	cr.add_cave(Vector2i(10, 20))
	cr.paint_terrain("obstacles", Rect2i(10, 20, 1, 1))
	var cp: Array = cr.problem_list()
	check(cp.size() == 1, "a cave on rock is one problem (%s)" % str(_texts(cp)))
	if cp.size() == 1:
		check(str(cp[0].get("text", "")).contains("stands on rock"),
			"it is the cave problem (%s)" % str(cp[0].get("text", "")))
		check(cp[0].get("tile", Vector2i.ZERO) == Vector2i(10, 20),
			"the cave problem points at the cave (%s)" % str(cp[0].get("tile")))
		check(str(cp[0].get("field", "x")) == "", "and names no field")
	# An object with water under it: the object's tile.
	var ow := MapDoc.blank("object_wet", "Object Wet")
	ow.add_cave(Vector2i(5, 5))
	ow.add_object("crate", Vector2i(30, 30))
	ow.paint_terrain("water", Rect2i(30, 30, 1, 1))
	var op: Array = ow.problem_list()
	check(op.size() == 1, "an object on water is one problem (%s)" % str(_texts(op)))
	if op.size() == 1:
		check(str(op[0].get("text", "")).contains("stands on something else"),
			"it is the object problem (%s)" % str(op[0].get("text", "")))
		check(op[0].get("tile", Vector2i.ZERO) == Vector2i(30, 30),
			"the object problem points at the object (%s)" % str(op[0].get("tile")))
	# A rect whose corner is off the map: that corner, clipped into the map.
	_write(TMP + "faraway.json", '{"id":"faraway","name":"Faraway","biome":"meadow",'
		+ '"start_camera_tile":[10,40],"water":[[50,70,4,4]],"obstacles":[],'
		+ '"caves":[{"id":"one","name":"One","tile":[10,50],"waves":[3],"spawn_radius":3,'
		+ '"leash_radius":7,"reward":{"gold":10},"dungeon":"hollow"}],"objects":[]}')
	var fa := MapDoc.open("faraway", TMP)
	check(fa != null, "the faraway fixture opens")
	if fa != null:
		var fp: Array = fa.problem_list()
		check(fp.size() == 1, "a rect off the map is one problem (%s)" % str(_texts(fp)))
		if fp.size() == 1:
			check(str(fp[0].get("text", "")).contains("outside the 48 x 64 map"),
				"it is the rect problem (%s)" % str(fp[0].get("text", "")))
			check(fp[0].get("tile", Vector2i.ZERO) == Vector2i(47, 63),
				"its tile is the corner, clipped into the map (%s)" % str(fp[0].get("tile")))
	# An empty name and an empty (slugged-away) id name their field.
	var nm := MapDoc.blank("named", "Named")
	nm.add_cave(Vector2i(5, 5))
	check(nm.set_field("name", ""), "the name goes empty")
	var np: Array = nm.problem_list()
	check(np.size() == 1, "an empty name is one problem (%s)" % str(_texts(np)))
	if np.size() == 1:
		check(str(np[0].get("field", "")) == "name", "the name problem names the name field (%s)" % str(np[0].get("field")))
		check(np[0].get("tile", Vector2i.ZERO) == Vector2i(-1, -1), "and has no tile")
	_write(TMP + "noid.json", '{"id":"!!!","name":"No Id","biome":"lava_sea",'
		+ '"start_camera_tile":[10,40],"water":[],"obstacles":[],"caves":[],"objects":[]}')
	var ni := MapDoc.open("noid", TMP)
	check(ni != null, "the no-id fixture opens")
	if ni != null:
		var il: Array = ni.problem_list()
		var fields := {}
		var none := 0
		for p in il:
			fields[str(p.get("field", ""))] = true
			if p.get("tile", Vector2i.ZERO) == Vector2i(-1, -1) and str(p.get("field", "")) == "":
				none += 1
		check(fields.has("id"), "the empty id names the id field (%s)" % str(_texts(il)))
		check(fields.has("biome"), "and the unknown biome names the biome field (%s)" % str(_texts(il)))
		check(none == 1, "the missing cave has neither tile nor field (%d)" % none)
		# Every entry is exactly text / tile / field.
		var shape := 0
		for p in il:
			if not (p is Dictionary and p.size() == 3 and p.has("text") and p.has("tile") and p.has("field")):
				shape += 1
		check(shape == 0, "every problem is {text, tile, field} (%d are not)" % shape)


## `problems()` must be exactly the texts of `problem_list()`, in order.
func _checks_problem_list(d: MapDoc, label: String) -> void:
	var pl: Array = d.problem_list()
	check(_texts(pl) == d.problems(), "%s: problems() is the problem_list() texts (%s vs %s)" %
		[label, str(d.problems()), str(_texts(pl))])
	var bad := 0
	for p in pl:
		if not (p is Dictionary and p.size() == 3 and p.has("text") and p.has("tile") and p.has("field")):
			bad += 1
	check(bad == 0, "%s: every problem is {text, tile, field} (%d are not)" % [label, bad])


func _texts(list: Array) -> Array:
	var out: Array = []
	for p in list:
		out.append(str(p.get("text", "")))
	return out


func test_caves() -> void:
	var b := MapDoc.blank("cave_map", "Cave Map")
	var i := b.add_cave(Vector2i(5, 5))
	check(i == 0, "add a cave (%d)" % i)
	check(b.cave_at(Vector2i(5, 5)) == 0, "the cave is on its tile")
	check(b.caves()[0]["id"] == "cave1", "it gets a free id (%s)" % str(b.caves()[0]["id"]))
	check(b.caves()[0]["dungeon"] == "hollow" and str(b.caves()[0]["dungeon_name"]) == "Hollow Crypt",
		"it points at a real dungeon (%s)" % str(b.caves()[0]))
	check(b.add_cave(Vector2i(5, 5)) == -1, "two caves cannot share a tile")
	check(b.add_cave(Vector2i(-1, 5)) == -1, "no cave outside the map")
	b.paint_rect("water", Rect2i(9, 9, 2, 2))
	check(b.add_cave(Vector2i(9, 9)) == -1, "no cave in the water")
	check(b.add_cave(Vector2i(8, 8), "cave1") == -1, "an id already in use is refused")
	var j := b.add_cave(Vector2i(20, 8), "den_mouth")
	check(j == 1 and b.caves()[1]["id"] == "den_mouth", "a named cave goes in second")
	check(b.set_cave(1, "waves", [4, 5, 6]) and b.caves()[1]["waves"] == [4, 5, 6], "waves can be set")
	check(b.set_cave(1, "reward", {"gold": 50, "wood": 10}), "a reward of real resources is taken")
	check(not b.set_cave(1, "reward", {"gold": 10, "xp": 5}), "an unknown reward is refused")
	check(b.set_cave(1, "tile", Vector2i(24, 8)) and b.cave_at(Vector2i(24, 8)) == 1, "a cave can be moved")
	check(not b.set_cave(1, "tile", Vector2i(5, 5)), "moved onto another cave: refused")
	check(b.caves()[1]["tile"] == [24, 8], "the refused move changed nothing")
	check(b.remove_cave(1), "remove the second cave")
	check(b.caves().size() == 1 and b.cave_at(Vector2i(24, 8)) == -1, "it is gone")
	check(not b.remove_cave(9), "removing a cave that is not there does nothing")


func test_objects() -> void:
	var b := MapDoc.blank("object_map", "Object Map")
	var i := b.add_object("barrel", Vector2i(7, 7))
	check(i == 0 and b.object_at(Vector2i(7, 7)) == 0, "place a barrel")
	check(b.is_solid(Vector2i(7, 7)), "an object tile is solid")
	check(b.add_object("crate", Vector2i(7, 7)) == -1, "one object per tile")
	check(b.add_object("tree", Vector2i(8, 8)) == -1, "an object the game does not know is refused")
	b.paint_rect("water", Rect2i(10, 10, 1, 1))
	check(b.add_object("rock", Vector2i(10, 10)) == -1, "no object in the water")
	check(b.add_object("door", Vector2i(12, 7)) == 1, "a door goes in")
	check(b.remove_object_at(Vector2i(7, 7)), "remove the barrel")
	check(b.object_at(Vector2i(7, 7)) == -1 and b.objects().size() == 1, "one object left")
	check(not b.remove_object_at(Vector2i(7, 7)), "removing nothing does nothing")


func test_start() -> void:
	var b := MapDoc.blank("start_map", "Start Map")
	check(b.set_start(Vector2i(30, 12)), "move the start")
	check(b.start_tile() == Vector2i(30, 12), "the start moved")
	check(not b.set_start(Vector2i(-1, 5)), "a start outside the map is refused")
	b.paint_rect("water", Rect2i(30, 12, 1, 1))
	check(not b.set_start(Vector2i(30, 12)), "a start in the water is refused")
	check(b.start_tile() == Vector2i(30, 12), "the refused start changed nothing")
	b.paint_rect("water", Rect2i(30, 12, 1, 1), false)
	b.add_cave(Vector2i(30, 12))
	check(not b.set_start(Vector2i(30, 12)), "a start on a cave is refused")
	check(b.set_start(Vector2i(20, 20)), "a clear start is taken")
	check(b.is_valid(), "and the map is fine (%s)" % str(b.problems()))


func test_undo() -> void:
	var b := MapDoc.blank("undo_map", "Undo Map")
	check(not b.can_undo() and not b.can_redo(), "a new map has no history")
	var before := b.to_json()
	check(b.paint_rect("water", Rect2i(0, 0, 2, 2)), "paint lake")
	check(b.can_undo() and b.to_json() != before, "that is one undo step")
	check(b.undo() and b.to_json() == before, "undo restores the exact file")
	check(b.can_redo(), "and it can be redone")
	check(b.redo() and b.is_water(Vector2i(0, 0)), "redo paints it again")
	b.add_cave(Vector2i(6, 6))
	b.undo()
	b.undo()
	check(not b.can_undo(), "undo stops at the start of the document")
	check(b.caves().is_empty() and not b.is_water(Vector2i(0, 0)), "both edits are gone")
	check(b.redo() and b.redo() and b.caves().size() == 1 and b.is_water(Vector2i(0, 0)),
		"both come back")
	check(not b.redo(), "redo stops at the end")


func test_save() -> void:
	var b := MapDoc.blank("editor_test", "Editor Test")
	b.add_cave(Vector2i(6, 6))
	check(b.dirty, "an edit marks the document dirty")
	var err := b.save(TMP)
	check(err == "", "save writes it (%s)" % err)
	check(not b.dirty, "saving clears the dirty flag")
	check(FileAccess.file_exists(TMP + "editor_test.json"), "the file is there")
	check(b.path() == TMP + "editor_test.json", "the document knows its path (%s)" % b.path())
	var back := MapDoc.open("editor_test", TMP)
	check(back != null, "the saved file opens")
	if back != null:
		check(back.is_valid(), "the saved map is valid (%s)" % str(back.problems()))
		check(back.caves().size() == 1 and back.cave_at(Vector2i(6, 6)) == 0, "with its cave")
		check(back.to_json() == b.to_json(), "and it reads back byte for byte")
	check(b.save_as("editor_test_two") == "", "save as writes the second name")
	check(b.id() == "editor_test_two" and FileAccess.file_exists(TMP + "editor_test_two.json"),
		"under the new id")
	check(b.save_as("") != "", "saving as an empty id is refused")


func test_refusals() -> void:
	var b := MapDoc.blank("refuse_map", "Refuse Map")
	check(not b.set_field("biome", "lava_sea"), "an unknown biome is refused")
	check(b.set_field("biome", "tundra") and b.biome() == "tundra", "a real biome is taken")
	check(MapDoc.slug("Glacier Teeth 2") == "glacier_teeth_2", "a name becomes an id")
	check(MapDoc.slug("!!!") == "", "nothing usable is an empty id")
	check(b.set_field("id", "My Map!") and b.id() == "my_map", "the id is slugged (%s)" % b.id())
	check(not b.set_field("speed", 3), "an unknown map key is refused")
	b.add_cave(Vector2i(6, 6))
	check(b.is_valid(), "one cave on land and it is fine")
	check(not b.set_cave(0, "dungeon", "crypt"), "an unknown dungeon is refused")
	check(b.set_cave(0, "dungeon", "pit") and b.caves()[0]["dungeon"] == "pit", "a real dungeon is taken")
	check(not b.set_cave(0, "waves", []), "a cave with no waves is refused")
	check(b.set_cave(0, "waves", [0]) and b.caves()[0]["waves"] == [1], "a wave of 0 becomes 1 (%s)" % str(b.caves()[0]["waves"]))
	check(not b.set_cave(5, "name", "Nope"), "a cave that is not there does nothing")


func test_bad_files() -> void:
	_write(TMP + "broken.json", '{"id":"broken","name":"Broken","biome":"meadow",'
		+ '"start_camera_tile":[1,1],"water":[[46,38,10,10]],"obstacles":[],'
		+ '"caves":[],"objects":[{"type":"tree","tile":[5,5]}]}')
	var br := MapDoc.open("broken", TMP)
	check(br != null, "a broken map still opens")
	if br == null:
		return
	var p := br.problems()
	check(_has(p, "outside the 48 x 64 map"), "the rect off the map is reported (%s)" % str(p))
	check(_has(p, "at least one cave"), "and the missing cave")
	check(_has(p, "is a 'tree'"), "and the object the game does not know")
	check(not br.is_valid(), "so it is not valid")
	_checks_problem_list(br, "broken")
	_write(TMP + "kept.json", '{"id":"kept","name":"Kept","biome":"tundra",'
		+ '"start_camera_tile":[2,2],"water":[[1,1,3,3]],"obstacles":[],'
		+ '"caves":[{"id":"one","name":"One","tile":[5,5],"waves":[3],"spawn_radius":3,'
		+ '"leash_radius":7,"reward":{"gold":10},"dungeon":"hollow"}],"objects":[]}')
	var k := MapDoc.open("kept", TMP)
	check(k != null and _has(k.problems(), "Keep needs 3 x 3 clear tiles"),
		"a Keep standing in water is reported (%s)" % str([] if k == null else k.problems()))
	if k != null:
		_checks_problem_list(k, "kept")
	check(MapDoc.biome_ids().size() == 12, "the 12 biomes are offered (%d)" % MapDoc.biome_ids().size())
	check(MapDoc.dungeon_ids() == ["hollow", "den", "pit"], "the 3 dungeon layouts (%s)" % str(MapDoc.dungeon_ids()))
	check(MapDoc.object_ids().size() == 4, "the 4 map objects (%d)" % MapDoc.object_ids().size())


# --- a cave's dungeon name follows its dungeon -------------------------------

## Changing a cave's dungeon sets its dungeon_name to the new dungeon's default
## name when the old name was empty or the old dungeon's own default; a name the
## player typed is kept. One undo step either way.
func test_dungeon_name_follows() -> void:
	var hollow: String = MapDoc.dungeon_name("hollow")
	var den: String = MapDoc.dungeon_name("den")
	var pit: String = MapDoc.dungeon_name("pit")
	check(hollow != den and den != pit and hollow != pit,
		"the three dungeons have three different names (%s / %s / %s)" % [hollow, den, pit])
	var b := MapDoc.blank("names_map", "Names Map")
	var i := b.add_cave(Vector2i(8, 20))
	check(b.caves()[i]["dungeon"] == "hollow" and str(b.caves()[i]["dungeon_name"]) == hollow,
		"a new cave starts as hollow with its default name (%s)" % str(b.caves()[i]))
	# The old name is the old dungeon's default: it follows.
	var before := b.to_json()
	check(b.set_cave(i, "dungeon", "den"), "the dungeon changes")
	check(b.caves()[i]["dungeon"] == "den" and str(b.caves()[i]["dungeon_name"]) == den,
		"the default name follows the dungeon (%s -> %s)" % [hollow, str(b.caves()[i]["dungeon_name"])])
	check(b.can_undo() and b.undo() and b.to_json() == before,
		"one undo puts the dungeon and its name back, exactly")
	check(b.redo() and str(b.caves()[i]["dungeon_name"]) == den, "one redo sets both again")
	# A typed name is the player's: it stays.
	check(b.set_cave(i, "dungeon_name", "My Vault"), "a name is typed")
	before = b.to_json()
	check(b.set_cave(i, "dungeon", "pit"), "the dungeon changes again")
	check(str(b.caves()[i]["dungeon_name"]) == "My Vault",
		"the typed name is kept (%s)" % str(b.caves()[i]["dungeon_name"]))
	check(b.can_undo() and b.undo() and b.to_json() == before,
		"that is one undo step too, the name included")
	# The name as it was when the dungeon was last defaulted: an empty name follows.
	check(b.set_cave(i, "dungeon_name", ""), "the name goes empty")
	check(b.set_cave(i, "dungeon", "hollow"), "the dungeon changes once more")
	check(str(b.caves()[i]["dungeon_name"]) == hollow,
		"an empty name follows the dungeon (%s)" % str(b.caves()[i]["dungeon_name"]))
	# A refused dungeon changes neither the dungeon nor its name.
	before = b.to_json()
	check(not b.set_cave(i, "dungeon", "crypt"), "an unknown dungeon is refused")
	check(b.to_json() == before, "and changed nothing, the name included")
	var steps := 0
	while b.undo():
		steps += 1
	check(steps == 5, "the refused one opened no undo step (%d steps)" % steps)


# --- the history depth -------------------------------------------------------

## HISTORY edits can all be undone, in order, back to the exact text the map
## opened with; the next edit after that drops the oldest step.
func test_history_depth() -> void:
	check(MapDoc.HISTORY == 60, "the history holds 60 steps (%d)" % MapDoc.HISTORY)
	var b := MapDoc.blank("history_map", "History Map")
	var opening := b.to_json()
	for n in MapDoc.HISTORY:
		check(b.set_field("name", "Step %d" % (n + 1)), "edit %d is taken" % (n + 1))
	var undone := 0
	while b.undo():
		undone += 1
	check(undone == MapDoc.HISTORY, "all %d edits undo (%d)" % [MapDoc.HISTORY, undone])
	check(b.to_json() == opening, "and the document is the text it opened with, exactly")
	check(not b.can_undo(), "there is nothing older to take back")
	# One edit too many: the oldest step falls off the front.
	var c := MapDoc.blank("history_map", "History Map")
	c.set_field("name", "Step 1")
	var after_first := c.to_json()
	for n in range(1, MapDoc.HISTORY + 1):
		c.set_field("name", "Step %d" % (n + 1))
	undone = 0
	while c.undo():
		undone += 1
	check(undone == MapDoc.HISTORY, "the %dth edit leaves %d steps" % [MapDoc.HISTORY + 1, MapDoc.HISTORY])
	check(not c.undo(), "the %dth undo returns false (the oldest step is gone)" % (MapDoc.HISTORY + 1))
	check(c.to_json() != opening and c.name() == "Step 1",
		"it stops at the second state, not the opening one (%s)" % c.name())
	check(c.to_json() == after_first, "which is exactly the text after the first edit")


# --- helpers ----------------------------------------------------------------

func _parsed(path: String) -> Dictionary:
	return _parse(FileAccess.get_file_as_string(path))


func _parse(text: String) -> Dictionary:
	var d = JSON.parse_string(text)
	return d if d is Dictionary else {}


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


func _has(list: Array, text: String) -> bool:
	for x in list:
		if str(x).contains(text):
			return true
	return false


func _clean() -> void:
	DirAccess.make_dir_recursive_absolute(TMP)
	for f in DirAccess.get_files_at(TMP):
		DirAccess.remove_absolute(TMP + f)
