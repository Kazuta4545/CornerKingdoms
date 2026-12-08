extends "res://tests/test_base.gd"
## Two military buildings (TWO_BARRACKS_BRIEF): the Barracks trains Shieldmen
## and the Archery Range trains Archers; the building a flag is pulled from
## decides the army's kind; a roof flag shows while that kind has free soldiers
## and a pull with none says why; the shop unlocks both at the same moment;
## the panel says how many free soldiers a flag could take; and an old save
## (no Archery Range) loads with its Archer queue in the Barracks finishing.
##   godot --headless --path . -s res://tests/test_two_barracks.gd

const PATH := "user://test_two_barracks.cfg"
const Village := preload("res://scripts/village.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const IPHONE_13 := [Vector2i(1170, 1992), 3.0]

var main: Node
var blocked: Array = []     ## every action_blocked text seen (grid_view)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.toolbar.deselect()
	main.territory.bonus = 99.0    # freely place; the shop goals are what this tests
	main.view.action_blocked.connect(func(why): blocked.append(why))
	await _test_definitions()
	await _test_shop()
	await _test_kinds_and_flags()
	await _test_panel()
	await _test_touch_train()
	await _test_old_save()
	main.queue_free()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("two barracks tests")


func drag(from: Vector2, to: Vector2) -> void:
	motion(from)
	button(MOUSE_BUTTON_LEFT, from, true)
	motion(from + (to - from) * 0.5)
	motion(to)
	button(MOUSE_BUTTON_LEFT, to, false)


## A clear block of `size` tiles near the middle of the view.
func find_spot(size: Vector2i) -> Vector2i:
	var b: Rect2i = main.model.bounds
	var mid := Vector2i(main.camera.cam / 16.0)
	for y in range(maxi(b.position.y + 1, mid.y - 8), mini(b.end.y - 6, mid.y + 12)):
		for x in range(maxi(b.position.x + 1, mid.x - 8), mini(b.end.x - 6, mid.x + 12)):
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


## The first spot the economy will take `type` at (nearest the top-left).
func build_type(type: String) -> String:
	var bt: Dictionary = main.catalog.get_type(type)
	var seen := ""
	for y in main.model.height:
		for x in main.model.width:
			var o := Vector2i(x, y)
			var why: String = main.economy.check_place(bt, o)
			if why == "":
				return main.economy.try_place(bt, o)
			if seen == "":
				seen = why
	return "no spot"


func kind_count(kind: String) -> int:
	return main.army.soldiers().filter(func(u): return str(u.kind) == kind).size()


func training_ids(building: int) -> Array:
	return main.barracks.trainable(building).map(func(p): return str(p.id))


# --- 1. The two buildings are the data we asked for ----------------------------

func _test_definitions() -> void:
	var cat = main.catalog
	var bar: Dictionary = cat.get_type("barracks")
	var arc: Dictionary = cat.get_type("archery_range")
	check(not arc.is_empty(), "there is an archery_range building type")
	if arc.is_empty():
		return
	check(str(arc.name) == "Archery Range", "its name is Archery Range (%s)" % arc.name)
	check(arc.size == bar.size and arc.cost == bar.cost and int(arc.hp) == int(bar.hp)
		and float(arc.impress) == float(bar.impress),
		"same size, cost, HP and impress as the Barracks (%s vs %s)" % [arc.size, bar.size])
	check(Array(bar.trains) == ["melee"] and Array(arc.trains) == ["ranged"],
		"the Barracks trains Shieldmen only, the Archery Range Archers only (%s / %s)" % [bar.trains, arc.trains])
	check(cat.sprite_of("barracks") != cat.sprite_of("archery_range"),
		"the two have different sprites (%s / %s)" % [cat.sprite_of("barracks"), cat.sprite_of("archery_range")])
	for art in ["res://assets/sprites/buildings/archery_range.png", "res://assets/sprites/icons/archery_range.png"]:
		check(ResourceLoader.exists(art), "art exists: " + art)


# --- 2. The shop unlocks both at the same moment ------------------------------

func _test_shop() -> void:
	var tb = main.toolbar
	check(tb.type_ids().has("archery_range"), "the build toolbar has an Archery Range button")
	var i_bar: int = tb.type_ids().find("barracks")
	var i_arc: int = tb.type_ids().find("archery_range")
	check(tb.is_locked(i_bar) and tb.is_locked(i_arc), "both start locked")
	check(str(main.village.shop.rule_for("archery_range").get("text", "")) == str(main.village.shop.rule_for("barracks").get("text", "")),
		"the Archery Range has the Barracks' unlock goal (%s)"
		% main.village.shop.rule_for("archery_range").get("text", ""))
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 5000.0
	check(main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18)) == "", "the Keep stands")
	var h1 := build_type("house")
	var h2 := h1 + "/" + build_type("house")
	check(h2 == "/", "two Houses built (%s)" % h2)
	await frames(2)
	check(not tb.is_locked(i_bar) and not tb.is_locked(i_arc), "2 Houses unlock the Barracks AND the Archery Range together")


# --- 3. The building decides the kind; roof flags ----------------------------

func _test_kinds_and_flags() -> void:
	var size: Vector2i = main.catalog.get_type("barracks").size
	var spot_b := find_spot(size)
	main.model.place("barracks", spot_b, size)
	var bid: int = main.model.building_at(spot_b)
	var spot_a := find_spot(size)
	check(spot_a != Vector2i(-1, -1), "a second clear block for the Archery Range")
	main.model.place("archery_range", spot_a, size)
	var aid: int = main.model.building_at(spot_a)
	check(bid != 0 and aid != 0 and aid != bid, "both stand (%d / %d)" % [bid, aid])
	check(main.barracks.is_barracks(aid), "the Archery Range is a training building too")

	# One kind each, through the queue's own check as well as the panel.
	check(main.barracks.can_train(bid, "ranged") == "Barracks trains Shieldmen only",
		"the Barracks refuses Archers (%s)" % main.barracks.can_train(bid, "ranged"))
	check(main.barracks.can_train(aid, "melee") == "Archery Range trains Archers only",
		"the Archery Range refuses Shieldmen (%s)" % main.barracks.can_train(aid, "melee"))
	check(main.barracks.can_train(bid, "melee") == "" and main.barracks.can_train(aid, "ranged") == "",
		"each takes its own kind")
	check(training_ids(bid) == ["melee"] and training_ids(aid) == ["ranged"],
		"the panel entries are one kind each (%s / %s)" % [training_ids(bid), training_ids(aid)])

	# 2 free Shieldmen, no Archers: a roof flag no longer depends on the free pool
	# (a pull queues new men).
	var b: Rect2i = main.model.bounds
	var tiles: Array = main.army.free_tiles_near(Vector2i(main.camera.cam / 16.0), 8, [], null, 900, true)
	for i in 2:
		main.army.spawn("melee", tiles[i])
	check(main.armies.free_count("melee") == 2 and main.armies.free_count("ranged") == 0,
		"2 free Shieldmen, no Archers (%d / %d)" % [main.armies.free_count("melee"), main.armies.free_count("ranged")])
	check(main.view.roof_flag_kind(bid) == "melee", "the Barracks shows its Shieldman roof flag")
	check(main.view.roof_flag_kind(aid) == "ranged", "the Archery Range shows its roof flag with no free Archers")
	var keep_b: Dictionary = main.model.get_all_buildings().values().filter(
		func(x): return str(x.type) == "keep")[0]
	check(main.view.roof_flag_kind(main.model.building_at(keep_b.origin)) == "",
		"a building that trains nobody shows no roof flag")

	var bar_px: Vector2 = (Vector2(spot_b) + Vector2(size) / 2.0) * 16.0
	var arc_px: Vector2 = (Vector2(spot_a) + Vector2(size) / 2.0) * 16.0
	var drop: Vector2i = main.army.free_tiles_near(spot_b + size, 5, [], null, 60, true)[0]
	# The Archery Range pulls Archers even with none waiting: they are ordered.
	blocked.clear()
	click(MOUSE_BUTTON_LEFT, scr(arc_px))
	check(main.view.armed_building == aid, "the first click arms the Archery Range")
	drag(scr(arc_px), tile(drop.x, drop.y))
	check(main.armies.flags.size() == 1, "dragging off the Archery Range made a flag")
	var fa: Dictionary = main.armies.flags[0] if not main.armies.flags.is_empty() else {}
	check(str(fa.get("kind", "")) == "ranged", "an Archery Range flag is Archers (%s)" % fa.get("kind", ""))
	check(main.armies.count_of(int(fa.get("id", 0))) == 0 and main.armies.pending_of(int(fa.get("id", 0))) >= 1,
		"it starts empty with Archers on order (%d up, %d pending)"
		% [main.armies.count_of(int(fa.get("id", 0))), main.armies.pending_of(int(fa.get("id", 0)))])
	check(main.barracks.queue_of(aid).size() == main.armies.pending_of(int(fa.get("id", 0))),
		"the Archery Range queued them (%d)" % main.barracks.queue_of(aid).size())
	check(main.armies.free_count("ranged") == 0, "and the pull drafted nobody")

	# The Barracks gives a Shieldman army.
	var drop2: Vector2i = main.army.free_tiles_near(spot_a + size, 5, [], null, 60, true)[0]
	click(MOUSE_BUTTON_LEFT, scr(bar_px))
	check(main.view.armed_building == bid, "the first click arms the Barracks")
	drag(scr(bar_px), tile(drop2.x, drop2.y))
	check(main.armies.flags.size() == 2, "dragging off the Barracks made a second flag (%d)" % main.armies.flags.size())
	var kinds: Array = main.armies.flags.map(func(x): return str(x.kind))
	check(kinds.has("melee") and kinds.has("ranged"), "one of each kind (%s)" % [kinds])
	check(main.armies.free_count("melee") == 2, "the 2 free Shieldmen are still free: a pull drafts nobody")
	check(main.view.roof_flag_kind(bid) == "melee" and main.view.roof_flag_kind(aid) == "ranged",
		"both roof flags stay up while the buildings have orders room")


# --- 4. The panel says how many orders a pull can queue now ------------------

func _test_panel() -> void:
	# The panel now only arms the roof flag; start from an empty queue with House
	# room so the line it shows really is the pull's maximum.
	main.barracks.queues.clear()
	main.economy.reserved = 0
	var size: Vector2i = main.catalog.get_type("archery_range").size
	var spot := find_spot(size)
	main.model.place("archery_range", spot, size)
	var aid: int = main.model.building_at(spot)
	main.open_barracks_row(aid)
	var entries: Array = main.toolbar.train_entries()
	check(entries.size() == 1 and str(entries[0].label) == "Ranged", "the Archery Range panel has one entry, Ranged")
	var lines := " | ".join(entries[0].lines) if not entries.is_empty() else ""
	check(lines.contains("Archer: tap here, then drag its roof flag"),
		"it offers one Archer, trained by dragging the roof flag (%s)" % lines)
	var cap_a: int = main.barracks.accept_cap(aid, "ranged")
	check(cap_a > 0 and lines.contains("Drag up to %d now" % cap_a),
		"it says how many orders a pull can queue now (%s)" % lines)
	check(main.barracks.status_text(aid).begins_with("Archery Range:"),
		"the status line names the Archery Range (%s)" % main.barracks.status_text(aid))
	var bid: int = main.model.building_at(main.model.get_all_buildings().values().filter(
		func(x): return x.type == "barracks")[0].origin)
	main.open_barracks_row(bid)
	var lines_b := " | ".join(main.toolbar.train_entries()[0].lines)
	var cap_b: int = main.barracks.accept_cap(bid, "melee")
	check(lines_b.contains("Shieldman: tap here, then drag its roof flag")
		and cap_b > 0 and lines_b.contains("Drag up to %d now" % cap_b),
		"the Barracks panel offers a Shieldman and says what a pull can queue (%s)" % lines_b)
	check(main.barracks.status_text(bid).begins_with("Barracks:") and main.barracks.status_text(bid).contains("train"),
		"its status line reports the Barracks' training (%s)" % main.barracks.status_text(bid))
	main.barracks.queues.clear()
	main.economy.reserved = 0
	var made: int = main.barracks.enqueue_pull(bid, "melee", 1, 0)
	main.open_barracks_row(bid)
	check(made == 1 and main.barracks.status_text(bid).contains("Shieldman"),
		"with a pull queued its status line reports the Shieldman (%s)" % main.barracks.status_text(bid))
	main.close_barracks()
	main.barracks.queues.clear()
	main.economy.reserved = 0


# --- 5. Touch: the portrait deck's train row is one button per building ------

func _test_touch_train() -> void:
	var plan: Dictionary = PhoneLayout.plan(IPHONE_13[0], IPHONE_13[1], true)
	root.size = Vector2i(256, plan.height)
	root.content_scale_size = Vector2i(256, plan.height)
	main.apply_phone_layout(plan)
	await frames(3)
	var deck = main.phone_deck
	var spot := find_spot(main.catalog.get_type("archery_range").size)
	main.model.place("archery_range", spot, main.catalog.get_type("archery_range").size)
	var aid: int = main.model.building_at(spot)
	var h := build_type("house")
	check(h == "", "a House gives the tap a free place (%s)" % h)
	main.open_barracks_row(aid)
	await frames(3)
	var tb: Array = deck.train_buttons()
	check(deck.train_mode and tb.size() == 1, "touching an Archery Range shows one train button (%d)" % tb.size())
	check(deck.status_label.text.begins_with("Archery Range:"), "the deck's status line names it (%s)" % deck.status_label.text)
	if tb.is_empty():
		return
	click(MOUSE_BUTTON_LEFT, tb[0].get_global_rect().get_center())
	await frames(3)
	check(int(main.view.get("armed_building")) == aid, "a tap arms the Archery Range's roof flag")
	check(main.barracks.queue_of(aid).is_empty(), "a tap queues nothing (the pull is the one way)")
	check(deck.status_label.text.to_lower().contains("drag the flag"),
		"the status line says to drag the roof flag (%s)" % deck.status_label.text)
	main.close_barracks()
	main.barracks.queues.clear()
	main.economy.reserved = 0


# --- 6. An old save: Archer queued in a Barracks, no Archery Range -----------

func _test_old_save() -> void:
	var bar: Dictionary = main.model.get_all_buildings().values().filter(
		func(x): return x.type == "barracks")[0]
	var bid: int = int(main.model.building_at(bar.origin))
	var state: Dictionary = main.collect_state()
	# As if saved before the Archery Range existed, with an Archer in the queue.
	state.buildings = state.buildings.filter(func(x): return str(x.type) != "archery_range")
	state.queues = {str(bid): [{"party": "ranged", "left": 0.3, "count": 1, "cost": {"food": 7, "wood": 9}}]}
	state.reserved = int(state.reserved) + 1
	var m2: Node = await new_main()
	m2.set_process(false)
	m2.army.animate = false
	m2.apply_save(state)
	await frames(2)
	check(m2.model.count_by_type("archery_range") == 0, "the old save gets no Archery Range added")
	check(m2.barracks.is_barracks(bid), "its Barracks is still a training building")
	check(training_ids_on(m2, bid) == ["melee"], "and it trains Shieldmen only now (%s)" % training_ids_on(m2, bid))
	var q: Array = m2.barracks.queue_of(bid)
	check(q.size() == 1 and str(q[0].party) == "ranged", "the Archer order survives the load (%s)" % str(q))
	var before: int = m2.army.soldiers().filter(func(u): return str(u.kind) == "ranged").size()
	m2.barracks.tick(2.0)
	await frames(2)
	var after: int = m2.army.soldiers().filter(func(u): return str(u.kind) == "ranged").size()
	check(after == before + 1, "and still finishes: one more Archer (%d -> %d)" % [before, after])
	check(q.is_empty() or m2.barracks.queue_of(bid).is_empty(), "the queue is done")
	m2.queue_free()
	await frames(2)


func training_ids_on(m: Node, building: int) -> Array:
	return m.barracks.trainable(building).map(func(p): return str(p.id))
