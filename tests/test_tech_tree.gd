extends "res://tests/test_base.gd"
## Part 2, the tech tree: 13 techs in 3 tiers (a tier 2 or 3 tech needs two
## earlier ones), building unlocks (Stone Wall, Gate; the Watchtower is open
## from the start), the new
## effects (Veterans, Field Medics, Granary, Bulk Orders, Wide Banners,
## Delving), gates that only the player walks through, raiders that break a
## wall they are sealed in by, the Watchtower, and the tabbed tech panel.
## Uses its own settings file (never Jamie's).
##   godot --headless --path . -s res://tests/test_tech_tree.gd

const PATH := "user://test_tech_tree.cfg"
const Village := preload("res://scripts/village.gd")

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	await fresh()
	_test_data()
	await _test_unlocks()
	await _test_watchtower_free()
	await _test_shop_locks()
	_test_soldier_techs()
	await _test_economy_techs()
	await _test_dungeon_and_cities()
	await _test_gates_and_breaches()
	await _test_tower()
	await _test_panel()
	await _test_save()
	main.queue_free()
	await frames(2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("tech tree tests")


func fresh() -> void:
	if main:
		main.queue_free()
		await frames(2)
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.research.set_process(false)
	main.dungeons.set_process(false)
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.add(r, 5000)
	main.economy.base_population = 200


func place(type: String, at: Vector2i) -> int:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	if why != "":
		print("  place %s at %s: %s" % [type, at, why])
	return main.model.building_at(at)


## Finish techs (and the ones they need) without waiting.
func learn(ids: Array) -> void:
	for id in ids:
		for n in main.research.tech(str(id)).get("needs", []):
			learn([n])
		main.research.complete(str(id))


func run(seconds: float) -> void:
	for i in int(seconds * 10.0):
		main.army.step(0.1)


# --- data ----------------------------------------------------------------------

func _test_data() -> void:
	print("data: 13 techs, 3 tiers, every higher tech needs two earlier ones")
	var r = main.research
	var per := {1: 0, 2: 0, 3: 0}
	var good := true
	var cells := {}
	for t in r.techs:
		per[int(t.tier)] += 1
		cells[str(t.pos)] = true
		var needs: Array = t.needs
		if int(t.tier) == 1:
			good = good and needs.size() <= 1
		else:
			good = good and needs.size() == 2
		for n in needs:
			var d: Dictionary = r.tech(str(n))
			# tier 1 chains (Repair Crews <- Masonry) stay inside the tier
			good = good and not d.is_empty() and (int(d.tier) < int(t.tier) or (int(t.tier) == 1 and int(d.tier) == 1))
		good = good and ResourceLoader.exists("res://assets/sprites/icons/%s.png" % t.icon) \
			and not t.cost.is_empty() and int(t.seconds) > 0 and str(t.info) != ""
	check(r.techs.size() == 13 and per == {1: 6, 2: 4, 3: 3}, "6 + 4 + 3 techs: %s" % str(per))
	check(good, "tier 1: at most one need (inside the tier); tier 2 and 3: exactly two, all from lower tiers; icons, costs, texts present")
	check(cells.size() == 13, "every tech has its own [column, row] spot in the tree")
	var links_ok := true
	for type in main.catalog.types:
		var need := str(type.get("needs_tech", ""))
		if need != "":
			links_ok = links_ok and not r.tech(need).is_empty() and r.tech(need).effect.unlock.has(type.id)
	for t in r.techs:
		for b in t.effect.get("unlock", []):
			links_ok = links_ok and main.catalog.get_type(str(b)).get("needs_tech", "") == t.id
	check(links_ok, "every needs_tech building is unlocked by exactly that tech and the other way round")
	check(main.catalog.get_type("wall").get("needs_tech", "") == "" and main.catalog.get_type("wall").cost == {"wood": 5},
		"the wood Wall stays free and unlocked")
	check(main.economy.cost_mult == 1.0 and main.economy.storage_mult == 1.0 and main.territory.radius_bonus == 0.0
		and main.army.hp_bonus.is_empty() and main.army.soldier_regen_mult == 1.0,
		"nothing researched: every new multiplier is exactly the old number")


# --- unlocks -------------------------------------------------------------------

func _test_unlocks() -> void:
	print("unlocks: Stone Wall + Gate need Stone Walls; the Watchtower needs no tech")
	main.territory.bonus = 60.0
	place("keep", Vector2i(22, 38))
	await frames(2)
	var eco = main.economy
	var sw: Dictionary = main.catalog.get_type("stone_wall")
	check(eco.check_place(sw, Vector2i(10, 10)) == "Research Stone Walls", "Stone Wall locked: '%s'" % eco.check_place(sw, Vector2i(10, 10)))
	check(eco.check_place(main.catalog.get_type("gate"), Vector2i(11, 10)) == "Research Stone Walls", "Gate locked")
	check(eco.check_place(main.catalog.get_type("watchtower"), Vector2i(12, 10)) == "", "Watchtower locked -> open from the start")
	check(eco.check_place(main.catalog.get_type("wall"), Vector2i(13, 10)) == "", "the wood Wall is open from the start")
	place("research", Vector2i(26, 38))
	var r = main.research
	check(r.can_start("stone_walls") == "Needs Masonry", "Stone Walls first needs Masonry: '%s'" % r.can_start("stone_walls"))
	r.complete("masonry")
	check(r.can_start("stone_walls") == "Needs Repair Crews", "then Repair Crews: '%s'" % r.can_start("stone_walls"))
	r.complete("repair_crews")
	check(r.can_start("stone_walls") == "", "both done: Stone Walls can start")
	check(r.start("stone_walls") == "" and r.current == "stone_walls", "Start Stone Walls")
	r.tick(59.0)
	check(not r.is_done("stone_walls") and eco.check_place(sw, Vector2i(10, 10)) != "", "still locked while it is being studied")
	r.tick(2.0)
	check(r.is_done("stone_walls"), "Stone Walls done")
	check(eco.check_place(sw, Vector2i(10, 10)) == "" and eco.check_place(main.catalog.get_type("gate"), Vector2i(11, 10)) == "",
		"Stone Wall and Gate can be built now")
	check(eco.check_place(main.catalog.get_type("watchtower"), Vector2i(12, 10)) == "", "the Watchtower is still open after Stone Walls")


## Jamie, 2026-12-14: the Watchtower needs no research. A New game can place
## one straight away with nothing studied.
func _test_watchtower_free() -> void:
	await fresh()
	main.territory.bonus = 60.0
	place("keep", Vector2i(22, 38))
	await frames(2)
	var wt: Dictionary = main.catalog.get_type("watchtower")
	check(str(wt.get("needs_tech", "")) == "", "the Watchtower carries no needs_tech")
	check(main.research.done.is_empty(), "(nothing researched)")
	check(main.economy.check_place(wt, Vector2i(12, 10)) == "",
		"a New game can place a Watchtower with no research: '%s'" % main.economy.check_place(wt, Vector2i(12, 10)))
	var tower := place("watchtower", Vector2i(12, 10))
	check(tower != 0 and main.army.tower_cd.has(tower), "Watchtower placed and registered with no research")
	check(main.economy.check_place(wt, Vector2i(14, 10)) != "Research", "no research lock on the Watchtower")


## The real game (village mode): the shop / toolbar grey the locked buildings.
func _test_shop_locks() -> void:
	print("shop: locked buildings are greyed with the reason, and open up when the tech is done")
	Village.forced = 1
	await fresh()
	var shop = main.village.shop
	var gi: int = main.catalog.types.find(main.catalog.get_type("gate"))
	var ti: int = main.catalog.types.find(main.catalog.get_type("watchtower"))
	var locks: Dictionary = shop.locked_ids(main.town)
	check(locks.get("gate", "") == "Research Stone Walls" and locks.get("stone_wall", "") == "Research Stone Walls"
		and not locks.has("watchtower") and not locks.has("wall"),
		"the shop lists the locked buildings and why: %s" % str(locks.get("gate", "")))
	check(main.toolbar.is_locked(gi) and not main.toolbar.is_locked(ti), "the toolbar greys the Gate out, not the Watchtower")
	check(main.toolbar.lock_reason("gate") == "Research Stone Walls", "hovering the Gate says why: '%s'" % main.toolbar.lock_reason("gate"))
	learn(["stone_walls"])
	check(not shop.locked_ids(main.town).has("gate") and not shop.locked_ids(main.town).has("watchtower"),
		"Stone Walls unlocks the Gate; the Watchtower was never locked")
	check(not main.toolbar.is_locked(gi) and not main.toolbar.is_locked(ti), "the toolbar follows at once")
	learn(["bulk_orders", "wide_banners", "delving"])
	check(not shop.locked_ids(main.town).has("watchtower"), "the Watchtower needs no tech")
	var quest_locks := 0
	for r in shop.rules:
		if not shop.is_unlocked(main.town, str(r.id)):
			quest_locks += 1
	check(shop.all_unlocked(main.town) == (quest_locks == 0), "the Shopkeeper achievement only counts quest unlocks, never techs")
	Village.forced = -1
	await fresh()


# --- Veterans + Field Medics ---------------------------------------------------

func _test_soldier_techs() -> void:
	print("Veterans: soldiers +2 max HP; Field Medics: soldiers heal twice as fast")
	var a = main.army
	var s: Dictionary = a.spawn("melee", Vector2i(20, 46))
	var bow: Dictionary = a.spawn("ranged", Vector2i(21, 46))
	var foe: Dictionary = a.spawn("burrowling", Vector2i(5, 56))
	s.hp = 5
	check(s.max_hp == 12 and bow.max_hp == 8, "before: Shieldman 12, Archer 8")
	learn(["veterans"])
	check(s.max_hp == 14 and s.hp == 7 and bow.max_hp == 10 and bow.hp == 10,
		"Veterans: +2 max HP for every living soldier, and +2 HP of the new room (%d/%d)" % [s.hp, s.max_hp])
	check(foe.max_hp == a.scaled(10, a.enemy_scale), "enemies are not touched")
	var late: Dictionary = a.spawn("melee", Vector2i(22, 46))
	check(late.max_hp == 14 and late.hp == 14, "a soldier trained later starts with 14")
	main.research.apply_effects()
	main.research.apply_effects()
	check(s.max_hp == 14 and s.hp == 7, "applying the techs again does not stack the bonus")
	var st: Dictionary = a.save_state()
	a.load_state(JSON.to_native(JSON.from_native(st)))
	main.research.apply_effects()
	s = a.get_unit(s.uid)
	check(s.max_hp == 14 and s.hp == 7, "save + load: still 14, not 16")
	# Field Medics
	s.hp = 1
	s.last_combat = -999.0
	s.regen_t = 0.0
	var before: int = s.hp
	for i in 12:
		a.step(0.25)
	var plain: int = s.hp - before   # 3 s at the plain 2 s per HP would be 1
	check(plain == 1, "without Field Medics: 3 s heals 1 HP (got %d)" % plain)
	learn(["field_medics"])
	check(a.soldier_regen_mult == 2.0, "Field Medics sets the regen speed x2")
	s.hp = 1
	s.regen_t = 0.0
	before = s.hp
	for i in 12:
		a.step(0.25)
	check(s.hp - before == 3, "with Field Medics: 3 s heals 3 HP (got %d)" % (s.hp - before))
	a.remove_unit(foe)
	a.remove_unit(a.get_unit(late.uid))


# --- Granary, Bulk Orders, Wide Banners ----------------------------------------

func _test_economy_techs() -> void:
	print("Granary +50% storage, Bulk Orders -15% cost, Wide Banners +1 influence")
	main.territory.bonus = 60.0
	place("keep", Vector2i(22, 38))
	var eco = main.economy
	var base_cap: float = eco.storage_capacity()
	var store := place("storehouse", Vector2i(30, 44))
	check(store != 0 and is_equal_approx(eco.storage_capacity(), base_cap + 50.0), "a Storehouse adds 50 storage")
	learn(["granary"])
	check(is_equal_approx(eco.storage_capacity(), base_cap + 75.0) and eco.storage_mult == 1.5,
		"Granary: it adds 75 now (cap %s)" % str(eco.storage_capacity()))
	check(is_equal_approx(eco.resources.caps["wood"], eco.storage_capacity()), "and the stock caps follow at once")
	# Bulk Orders
	var house: Dictionary = main.catalog.get_type("house")
	check(eco.cost_of(house) == {"wood": 15}, "full price before Bulk Orders")
	learn(["bulk_orders"])
	check(eco.cost_of(house) == {"wood": 13}, "Bulk Orders: House 15W -> 13W (rounded up): %s" % str(eco.cost_of(house)))
	check(eco.cost_of(main.catalog.get_type("road")) == {"wood": 1}, "a cost never drops below 1")
	check(eco.cost_of(main.catalog.get_type("gate")) == {"stone": 4, "wood": 2}, "Gate 4S 2W stays 4S 2W (3.4 and 1.7 round up)")
	var wood: float = eco.resources.stock.wood
	var hid := place("house", Vector2i(30, 48))
	check(hid != 0 and is_equal_approx(wood - eco.resources.stock.wood, 13.0), "placing it really costs 13W")
	check(eco.type_summary(house).contains("13W") and "\n".join(eco.type_details(house)).contains("13W"),
		"the toolbar texts show the discounted cost")
	eco.resources.stock.wood = 100.0   # below the (Granary) cap, so the refund can land
	wood = eco.resources.stock.wood
	check(eco.try_remove(Vector2i(30, 48)) == "" and is_equal_approx(eco.resources.stock.wood - wood, float(floori(13.0 * eco.refund_fraction))),
		"demolish refunds half of what it costs now")
	# Wide Banners: a tile 9 tiles from the Keep centre is outside radius 8, inside 9.
	main.territory.bonus = 0.0
	var edge := Vector2i(32, 39)
	check(not main.territory.is_inside(edge), "before Wide Banners the tile 9 tiles east of the Keep is outside")
	var n0: int = main.territory.cells().size()
	learn(["wide_banners"])
	check(main.territory.radius_bonus == 1.0 and main.territory.is_inside(edge) and main.territory.cells().size() > n0,
		"Wide Banners: influence +1 tile, the area grew (%d -> %d)" % [n0, main.territory.cells().size()])
	main.territory.bonus = 60.0


# --- Delving, and a new city ---------------------------------------------------

func _test_dungeon_and_cities() -> void:
	print("Delving: dungeon rewards +25% (existing and new dungeons); techs reach new cities")
	var ids: Array = main.caves.caves.map(func(c): return c.id)
	var w0: Node2D = main.dungeons.world(ids[0])
	var raw: Dictionary = w0.def.reward
	var plain: Dictionary = w0.reward_for()
	var same := true
	for k in raw:
		same = same and plain[k] == int(raw[k])
	check(same, "before Delving the reward is the plain one %s" % str(plain))
	learn(["delving"])
	var up: Dictionary = w0.reward_for()
	var ok := true
	for k in raw:
		ok = ok and up[k] == roundi(float(raw[k]) * 1.25)
	check(ok, "after Delving: x1.25 in a dungeon that already exists %s -> %s" % [str(plain), str(up)])
	if ids.size() > 1:
		var w1: Node2D = main.dungeons.world(ids[1])
		var ok2 := true
		for k in w1.def.reward:
			ok2 = ok2 and w1.reward_for()[k] == roundi(float(w1.def.reward[k]) * 1.25)
		check(ok2, "and in a dungeon made after the tech")
	check(w0.army.hp_bonus == main.army.hp_bonus and w0.army.soldier_regen_mult == 2.0,
		"dungeon soldiers share Veterans and Field Medics")


# --- gates and breaches ----------------------------------------------------------

func ring(x0: int, y0: int, x1: int, y1: int, gate := Vector2i(-1, -1)) -> Array:
	var ids: Array = []
	for x in range(x0, x1 + 1):
		for y in range(y0, y1 + 1):
			if x != x0 and x != x1 and y != y0 and y != y1:
				continue
			var type := "gate" if Vector2i(x, y) == gate else "stone_wall"
			var id := place(type, Vector2i(x, y))
			check(id != 0, "ring piece %s at (%d,%d)" % [type, x, y])
			ids.append(id)
	return ids


func raider(at: Vector2i, target: int) -> Dictionary:
	return main.army.spawn("burrowling", at, {"raid": target, "raid_home": at, "raid_cave": "north_burrow",
		"raid_state": "march", "raid_stuck": 0.0, "order": "raid"})


func _test_gates_and_breaches() -> void:
	print("gates: the player walks through, raiders do not; a sealed raider breaks a wall")
	await fresh()
	main.territory.bonus = 60.0
	place("keep", Vector2i(22, 38))
	learn(["stone_walls"])
	var a = main.army
	var sealed := ring(6, 26, 12, 32)
	var house := place("house", Vector2i(8, 28))
	check(house != 0, "House inside the stone ring")
	check(a.astar.is_point_solid(Vector2i(6, 28)) and a.foe_astar.is_point_solid(Vector2i(6, 28)), "a Stone Wall is solid for everyone")
	var s: Dictionary = a.spawn("melee", Vector2i(9, 35))
	var inside := Vector2i(10, 30)
	var p: Array[Vector2i] = a.path_for(s, inside)
	check(p.is_empty() or p[-1] != inside, "no ground path into the sealed ring")
	# Same ring with a Gate: tear down one wall piece and put a Gate in its place.
	var gate_at := Vector2i(9, 32)
	check(main.economy.try_remove(gate_at) == "", "(remove one wall piece)")
	check(place("gate", gate_at) != 0, "Gate placed in the ring")
	check(a.gate_at(gate_at) and a.walkable(gate_at), "the Gate is walkable ground")
	check(not a.astar.is_point_solid(gate_at) and a.foe_astar.is_point_solid(gate_at), "open on the player's grid, solid on the raiders' grid")
	p = a.path_for(s, inside)
	check(not p.is_empty() and p[-1] == inside and p.has(gate_at), "a soldier's ground path goes through the Gate")
	a.remove_unit(s)   # (a soldier next to it would start a fight instead)
	var r := raider(Vector2i(9, 35), house)
	check(a._sealed_off(r, Vector2i(10, 30)), "for a raider the ring is still sealed")
	# Raiders never get through the Gate; they break something.
	var crossed := false
	var breached := false
	var wall_hp_hit := false
	for i in 1500:
		a.step(0.1)
		if not a.is_alive(r.uid):
			break
		var tile: Vector2i = a.tile_of(r)
		var perimeter_whole := true
		for id in sealed:
			if id != main.model.building_at(gate_at) and main.model.get_building(id).is_empty():
				perimeter_whole = false
		if tile.x > 6 and tile.x < 12 and tile.y > 26 and tile.y < 32 and perimeter_whole and not main.model.get_building(main.model.building_at(gate_at)).is_empty():
			crossed = true
		if r.has("raid_main"):
			breached = true
			if main.building_hp.state.has(int(r.raid)) and main.building_hp.state[int(r.raid)].hp < main.building_hp.state[int(r.raid)].max:
				wall_hp_hit = true
		if breached and int(r.raid) == house:
			break
		if main.building_hp.state.has(house) and main.building_hp.state[house].hp < main.building_hp.state[house].max:
			break
	check(not crossed, "the raider never stood inside the ring while the ring was whole")
	check(breached, "walled in, the raider picked a wall or gate to break (raid_main set)")
	check(wall_hp_hit or not breached, "and it hit that wall or gate")
	var hurt: bool = main.building_hp.state.has(house) and main.building_hp.state[house].hp < main.building_hp.state[house].max
	if not hurt:
		for i in 1500:
			a.step(0.1)
			if not a.is_alive(r.uid):
				break
			if main.building_hp.state.has(house) and main.building_hp.state[house].hp < main.building_hp.state[house].max:
				hurt = true
				break
	check(hurt, "after the breach it carried on to its real target and hit the House")


# --- Watchtower ------------------------------------------------------------------

func _test_tower() -> void:
	print("Watchtower: shoots raiders in range 5, nothing else")
	await fresh()
	main.territory.bonus = 60.0
	place("keep", Vector2i(22, 38))
	check(main.economy.check_place(main.catalog.get_type("watchtower"), Vector2i(30, 50)) == "", "open with no research")
	var tower := place("watchtower", Vector2i(30, 50))
	check(tower != 0 and main.army.tower_cd.has(tower), "Watchtower built and registered")
	check(int(main.building_hp.max_of(tower)) == int(60 * main.building_hp.hp_mult), "it has 60 HP")
	var a = main.army
	var near := raider(Vector2i(30, 55), main.territory.keep_id())    # 5 tiles south
	var far := raider(Vector2i(30, 59), main.territory.keep_id())     # 9 tiles
	var wild: Dictionary = a.spawn("burrowling", Vector2i(26, 50))     # no raid field: a cave monster
	var cap := int(near.max_hp)
	run(2.5)
	check(not a.is_alive(near.uid) or near.hp < cap, "the raider in range was shot (%s)" % (str(near.hp) if a.is_alive(near.uid) else "dead"))
	check(far.hp == far.max_hp or a.tile_of(far).distance_to(Vector2(30, 50)) <= 5.5, "the raider 9 tiles away was not")
	check(wild.hp == wild.max_hp, "a non-raider enemy near the tower is left alone")
	check(a.projectiles.any(func(p): return p.from == 0) or near.hp < cap or not a.is_alive(near.uid), "arrows come from the tower (from = 0)")
	main.economy.try_remove(Vector2i(30, 50))
	check(not a.tower_cd.has(tower), "a demolished tower stops (no entry left)")


# --- the tabbed panel --------------------------------------------------------------

func _test_panel() -> void:
	print("panel: tabs for tier 1 / 2 / 3, locked rows say what they need, still fits 190 px")
	await fresh()
	main.territory.bonus = 60.0
	place("keep", Vector2i(22, 38))
	place("research", Vector2i(26, 38))
	await frames(2)
	var panel = main.research_panel
	panel.open()
	await frames(3)
	var win := Rect2(Vector2.ZERO, Vector2(256, 256))
	var tb = main.toolbar
	check(panel.tab_buttons.size() == 3, "three tier tabs")
	var visible_per := {}
	for tier in [1, 2, 3]:
		click_control(panel.tab_buttons[tier])
		await frames(3)
		var n := 0
		for id in panel.rows:
			if panel.rows[id].row.visible:
				n += 1
				check(panel.rows[id].tier == tier, "only tier %d rows show on tab %d" % [tier, tier])
		visible_per[tier] = n
		var pr: Rect2 = panel.get_global_rect()
		check(win.encloses(pr) and pr.end.y <= tb.get_global_rect().position.y and pr.size.y <= 190.5,
			"tab %d fits above the toolbar %s" % [tier, str(pr)])
	check(visible_per == {1: 6, 2: 4, 3: 3}, "rows per tab: %s" % str(visible_per))
	# Dusk B-uiclear: a locked row is one line (name + cost) and says what it
	# needs on the hover line (tab 3 is showing now: bulk_orders).
	motion(panel.rows["bulk_orders"].row.get_global_rect().get_center())
	await frames(3)
	check(panel.rows["bulk_orders"].state.text == "Locked" and not panel.rows["bulk_orders"].start.visible, "locked tech: 'Locked', no Start")
	check(panel.rows["bulk_orders"].cost.text == "60W 40S 40G  90s", "a locked row still shows its cost + time: '%s'" % panel.rows["bulk_orders"].cost.text)
	check(panel.info.text.begins_with("Needs Granary + Veterans"), "Bulk Orders says what it needs on its hover line: '%s'" % panel.info.text)
	click_control(panel.tab_buttons[2])
	await frames(3)
	motion(panel.rows["stone_walls"].row.get_global_rect().get_center())
	await frames(3)
	check(panel.info.text.begins_with("Needs Masonry + Repair Crews"), "Stone Walls says what it needs on its hover line: '%s'" % panel.info.text)
	check(panel.tab_buttons[1].text == "1: 0/6" and panel.tab_buttons[3].text == "3: 0/3", "tabs count finished techs: %s" % panel.tab_buttons[1].text)
	# Finishing the needs turns the row into a Start button with its cost.
	main.research.complete("masonry")
	main.research.complete("repair_crews")
	click_control(panel.tab_buttons[2])
	await frames(3)
	var row: Dictionary = panel.rows["stone_walls"]
	check(row.start.visible and not row.start.disabled and row.cost.text == "30W 50S  60s", "Stone Walls ready: Start + '%s'" % row.cost.text)
	check(panel.tab_buttons[1].text == "1: 2/6", "tab 1 now says %s" % panel.tab_buttons[1].text)
	# Start by really clicking it.
	var c: Vector2 = row.start.get_global_rect().get_center()
	motion(c)
	button(MOUSE_BUTTON_LEFT, c, true)
	await frames(1)
	button(MOUSE_BUTTON_LEFT, c, false)
	await frames(2)
	check(main.research.current == "stone_walls" and panel.status.text.begins_with("Studying Stone Walls"), "clicking Start studies Stone Walls")
	panel.close()
	panel.open()
	check(panel.tab == 2, "reopening shows the tier of the tech being studied")


# --- save + load ----------------------------------------------------------------

func _test_save() -> void:
	print("save: finished tier-2/3 techs and their effects survive a save")
	await fresh()
	main.territory.bonus = 60.0
	learn(["bulk_orders", "veterans", "granary"])
	var s: Dictionary = JSON.to_native(JSON.from_native(main.research.save_state()))
	await fresh()
	main.research.load_state(s)
	check(main.research.is_done("bulk_orders") and main.research.is_done("veterans") and main.research.is_done("granary"),
		"done list restored")
	check(main.economy.cost_mult == 0.85 and main.economy.storage_mult == 1.5 and main.army.hp_bonus.get("melee", 0) == 2,
		"effects re-applied after load")
	check(main.catalog.get_type("watchtower").get("needs_tech", "") == ""
		and main.research.building_lock(main.catalog.get_type("watchtower")) == "", "the Watchtower still needs no tech after load")
