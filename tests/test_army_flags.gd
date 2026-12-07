extends "res://tests/test_base.gd"
## The world flag, driven by real mouse events (HERMES_BRIEF step 4): dragging a
## flag out of a Barracks makes an army, dragging its ring sizes it (the number
## follows the pointer), clicking it selects it, right click orders the whole
## army - and no click or drag anywhere selects a single soldier.
##   godot --headless --path . -s res://tests/test_army_flags.gd

const PATH := "user://test_army_flags.cfg"
const Village := preload("res://scripts/village.gd")

var main: Node
var a: Armies


func _initialize() -> void:
	SettingsStore.default_path = PATH
	Village.forced = 0
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	a = main.armies
	main.toolbar.deselect()   # no building tool in hand: a press is the flag's
	await _tests()
	main.queue_free()
	finish("army flag tests")


func drag(from: Vector2, to: Vector2) -> void:
	motion(from)
	button(MOUSE_BUTTON_LEFT, from, true)
	motion(from + (to - from) * 0.5)
	motion(to)
	button(MOUSE_BUTTON_LEFT, to, false)


## A clear block of `size` tiles for the Barracks, near the middle of the view
## (so every click below is at a position on the 256 x 256 window).
func find_spot(size: Vector2i) -> Vector2i:
	var b: Rect2i = main.model.bounds
	var mid := Vector2i(main.camera.cam / 16.0)
	for y in range(maxi(b.position.y + 1, mid.y - 6), mini(b.end.y - 6, mid.y + 12)):
		for x in range(maxi(b.position.x + 1, mid.x - 6), mini(b.end.x - 6, mid.x + 12)):
			var ok := true
			for dy in size.y:
				for dx in size.x:
					var c := Vector2i(x + dx, y + dy)
					if not main.model.is_free(c) or not main.army.walkable(c):
						ok = false
						break
				if not ok:
					break
			if ok:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _tests() -> void:
	# Somewhere to stand: 6 Shieldmen and 4 Archers, free.
	var b: Rect2i = main.model.bounds
	var mid := Vector2i(main.camera.cam / 16.0)
	var tiles: Array = main.army.free_tiles_near(mid + Vector2i(-6, 4), 10, [], null, 900, true)
	var melee: Array = []
	var ranged: Array = []
	for i in tiles.size():
		if i < 6:
			melee.append(main.army.spawn("melee", tiles[i]))
		else:
			ranged.append(main.army.spawn("ranged", tiles[i]))
	check(a.free_count("melee") == 6 and a.free_count("ranged") == 4, "10 free soldiers ready (%d / %d)" % [a.free_count("melee"), a.free_count("ranged")])

	# A Barracks to pull a flag from.
	var size: Vector2i = main.catalog.get_type("barracks").size
	var spot := find_spot(size)
	check(spot != Vector2i(-1, -1), "a clear block for the Barracks")
	main.model.place("barracks", spot, size)
	var bar_px: Vector2 = (Vector2(spot) + Vector2(size) / 2.0) * 16.0
	check(main.catalog.get_type("barracks").has("trains"), "the Barracks is the building that makes armies")

	# 1. Drag a flag out of it and drop it on open ground.
	var drop := spot + Vector2i(size.x + 2, 0)
	drag(scr(bar_px), tile(drop.x, drop.y))
	check(a.flags.size() == 1, "dragging off the Barracks made a flag (%d)" % a.flags.size())
	if a.flags.is_empty():
		return
	var f: Dictionary = a.flags[0]
	check(str(f.kind) == "melee", "a plain drag pulls Shieldmen (%s)" % f.kind)
	check(a.count_of(int(f.id)) == 1, "it starts with 1 soldier (%d)" % a.count_of(int(f.id)))
	check(a.selected_id == int(f.id), "the new flag is selected")
	check(main.army.selected_units().size() == 1, "so its soldier is the selection")

	# 2. Dragging its ring out sizes it.
	var centre: Vector2 = a.center_of(f.tile)
	var out: Vector2 = centre + Vector2(a.ring_radius(4) + 2, 0)
	drag(scr(centre), scr(out))
	check(a.count_of(int(f.id)) == a.size_for_distance(a.ring_radius(4) + 2), "the ring drag set the size (%d for a %d px ring)" % [a.count_of(int(f.id)), int(a.ring_radius(4) + 2)])
	check(a.count_of(int(f.id)) >= 3, "dragging out took more soldiers (%d)" % a.count_of(int(f.id)))
	# Dragging it back in to nothing disbands.
	drag(scr(centre), scr(centre + Vector2(4, 0)))
	check(a.flags.is_empty(), "dragging to the flag itself (size 0) disbands it (%d flags)" % a.flags.size())

	# 3. A tap on the Barracks still opens it (no flag made by a click).
	var flags_before: int = a.flags.size()
	click(MOUSE_BUTTON_LEFT, scr(bar_px))
	check(a.flags.size() == flags_before, "a click on the Barracks makes no flag")
	check(main.open_barracks != GridModel.NO_BUILDING, "a click on the Barracks opens its panel")
	main.close_barracks()

	# 4. Make one with the drag again, then select it by clicking the flag.
	drag(scr(bar_px), tile(drop.x, drop.y))
	var f2: Dictionary = a.flags[0]
	a.clear_selection()
	check(a.selected_id == 0 and main.army.selected_units().is_empty(), "nothing selected")
	click(MOUSE_BUTTON_LEFT, scr(a.center_of(f2.tile)))
	check(a.selected_id == int(f2.id), "a click on the world flag selects the army")
	check(main.army.selected_units().size() == 1, "its 1 soldier is selected")

	# 5. Clicking a soldier does nothing special; nor does dragging a box.
	var soldier: Dictionary = main.army.soldiers().filter(func(u): return int(u.get("army", 0)) == 0)[0]
	click(MOUSE_BUTTON_LEFT, scr(soldier.pos))
	check(main.army.selected_units().is_empty(), "clicking a free soldier selects nothing (%d selected)" % main.army.selected_units().size())
	check(a.selected_id == 0, "and no army is selected")
	var p1: Vector2 = main.army.soldiers()[0].pos
	drag(scr(p1 - Vector2(20, 20)), scr(p1 + Vector2(40, 40)))
	check(main.army.selected_units().is_empty(), "dragging a box over soldiers selects nothing (%d)" % main.army.selected_units().size())

	# 6. Orders go to the whole army, not to one soldier.
	a.select(int(f2.id))
	var target := spot + Vector2i(size.x + 6, 4)
	var before_orders: int = main.army.soldiers().filter(func(u): return u.order == "move").size()
	click(MOUSE_BUTTON_RIGHT, tile(target.x, target.y))
	var moving: int = a.soldiers_of(int(f2.id)).filter(func(u): return not u.path.is_empty() or u.order == "move").size()
	check(moving == a.count_of(int(f2.id)), "every soldier of the army took the move order (%d of %d)" % [moving, a.count_of(int(f2.id))])
	check(main.army.soldiers().filter(func(u): return u.order == "move").size() == before_orders + a.count_of(int(f2.id)), "no free soldier was ordered")

	# 7. Q / E cycle the armies of a kind.
	drag(scr(bar_px), tile(drop.x, drop.y + 2))
	check(a.flags.size() == 2, "a second army exists (%d)" % a.flags.size())
	var first: int = a.cycle("melee")
	var second: int = a.cycle("melee")
	check(first != 0 and second != 0 and first != second, "Q/E step through Shieldman armies (%d then %d)" % [first, second])
	check(a.cycle("ranged") == 0, "with no Archer army, E selects none")

	# 8. Its flag and corner icon work in the dungeon view too (step 5).
	var id: int = a.cycle("melee")
	a.resize(id, 2)
	var w: Node2D = main.dungeons.world("hollow")
	for u in a.units_in(main.army, id):
		main.army.remove_unit(u)
		w.enter(u)
	main.dungeons.show_view("hollow")
	await frames(1)
	var shown2: Array = main.hud.flag_buttons.filter(func(e): return e.button.visible)
	check(shown2.size() == 1 and shown2[0].button.text == "2",
		"the dungeon's corner shows its flag with its count (%d buttons, %s)" % [shown2.size(), shown2[0].button.text if shown2.size() > 0 else "-"])
	check(w.flags != null and w.flags.source == w.army, "the dungeon draws its own world flag")
	a.clear_selection()
	click(MOUSE_BUTTON_LEFT, shown2[0].button.get_global_rect().get_center())
	check(a.selected_id == id and w.army.selected_units().size() == 2,
		"the corner flag selects the army down in the dungeon")
	a.clear_selection()
	var mine: Array = a.units_in(w.army, id)
	click(MOUSE_BUTTON_LEFT, scr(mine[0].pos + Vector2(0, 60)))
	check(w.army.selected_units().is_empty(), "clicking the dungeon floor (not the flag) selects nothing")
	w.army.clear_selection()
	main.dungeons.show_view("")
