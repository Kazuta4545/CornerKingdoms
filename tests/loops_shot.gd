extends "res://tests/test_base.gd"
## Shots of the building loops (ALIVE stage 5): a small village on meadow, every
## building type in two views, frames 0.1 s apart (the picture frozen, the loop
## clock set by hand) to be put together as an animation. Not a suite.
## Needs a window (not --headless):
##   xvfb-run -s "-screen 0 1024x1024x24" godot --path . -s res://tests/loops_shot.gd -- --out=/abs/dir [--frames=30]
## Writes <out>/alive_s5_<view>_<nn>.png, 256 x 256 each.

const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const AmbienceScript := preload("res://scripts/ambience.gd")
const STEP := 0.1
const VIEWS := {
	"town": [Vector2i(22, 40), ["keep", "monument", "manor", "research", "barracks", "archery_range",
		"house", "house", "watchtower", "house"]],
	"work": [Vector2i(22, 52), ["storehouse", "farm", "woodcutter", "quarry", "market", "house"]],
}

var m: Node


func _initialize() -> void:
	var out := "res://screenshots"
	var n := 30
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--frames="):
			n = int(a.substr(9))
	SettingsStore.default_path = "user://loops_shot.cfg"
	Village.forced = 1
	TreesScript.forced = 1
	AmbienceScript.forced = 1
	MapCatalog.pending_new = "meadow"
	m = await new_main()
	_prep()
	for view in VIEWS:
		var from: Vector2i = VIEWS[view][0]
		for type_id in VIEWS[view][1]:
			_place(type_id, from)
	_lines(Vector2i(22, 52))
	var wc := _first("woodcutter")
	if wc != GridModel.NO_BUILDING:
		var o: Vector2i = m.model.get_building(wc).origin
		for c in [o + Vector2i(1, 0), o + Vector2i(-1, 0), o + Vector2i(0, 1), o + Vector2i(0, -1)]:
			if m.model.can_place(c, Vector2i.ONE) and m.town.trees.add_tree(c):
				break
	m.economy.jobs.pool = 40
	m.economy.jobs.fill_all()
	m.show_message("", 0.0)
	motion(Vector2(250, 250))
	await frames(240)   # the "+Imp" texts rise and fade first
	for view in VIEWS:
		var from: Vector2i = VIEWS[view][0]
		m.camera.jump_to(Vector2(from * 16) + Vector2(8, 8))
		await frames(4)
		m.view.animate = false
		for i in n:
			m.view.anim_time = 100.0 + float(i) * STEP
			m.view.queue_redraw()
			await frames(2)
			root.get_texture().get_image().save_png("%s/alive_s5_%s_%02d.png" % [out, view, i])
		print("SHOT %s x%d, %d loops drawn" % [view, n, m.view.drawn_loops.size()])
		m.view.animate = true
	m.free()
	MapCatalog.pending_new = ""
	Village.forced = -1
	TreesScript.forced = -1
	AmbienceScript.forced = -1
	finish("loop shots")


func _prep() -> void:
	m.set_process(false)
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.research.set_process(false)
	m.dungeons.set_process(false)
	m.territory.bonus = 60.0
	m.economy.base_storage = -1.0
	for r in m.economy.resources.ids:
		m.economy.resources.caps.erase(r)
		m.economy.resources.stock[r] = 5000.0
	m.economy.base_population = 200
	m.economy.impress_lock = Callable()
	for id in ["stone_walls", "watchtowers"]:
		_learn(id)


func _learn(id: String) -> void:
	for n in m.research.tech(id).get("needs", []):
		_learn(str(n))
	m.research.complete(id)


func _first(type_id: String) -> int:
	for id in m.model.buildings_view():
		if str(m.model.buildings_view()[id].type) == type_id:
			return id
	return GridModel.NO_BUILDING


func _place(type_id: String, from: Vector2i) -> int:
	var t: Dictionary = m.catalog.get_type(type_id)
	for ring in 12:
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var at := from + Vector2i(dx, dy)
				if m.model.can_place(at, t.size) and m.economy.try_place(t, at) == "":
					return m.model.building_at(at)
	print("could not place %s near %s" % [type_id, from])
	return GridModel.NO_BUILDING


## A road, a pond and a wall line with a gate below the work view.
func _lines(from: Vector2i) -> void:
	var y := from.y + 4
	for x in range(from.x - 7, from.x + 8):
		var at := Vector2i(x, y)
		if m.model.can_place(at, Vector2i.ONE):
			m.economy.try_place(m.catalog.get_type("road"), at)
	for x in range(from.x - 7, from.x + 8):
		var at := Vector2i(x, y + 2)
		var type := "gate" if x == from.x else "wall"
		if m.model.can_place(at, Vector2i.ONE):
			m.economy.try_place(m.catalog.get_type(type), at)
	for x in range(from.x - 7, from.x - 3):
		for yy in [y - 2, y - 1]:
			var at := Vector2i(x, yy)
			if m.model.can_place(at, Vector2i.ONE):
				m.economy.try_place(m.catalog.get_type("pond"), at)
