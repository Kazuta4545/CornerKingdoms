extends "res://tests/test_base.gd"
## The wolf, first playable (ALIVE stage 7; WOLF_CREATURE_PLAN.md).
##  - A Wolf Den (2x2, one per town) calls one great wolf: it runs in from the
##    nearest map edge to the Den and howls. It is a player-side unit of the
##    town army, but never a soldier: no click, box, kind or flag selects it,
##    it is not counted, and it earns no XP.
##  - Its own will, in order: fight a raider near it or near the Den (bite;
##    a sweep, the Grave Warden's cleave, on a cooldown with 2+ foes in front;
##    a stomp that stuns, on a cooldown with 2+ foes around, with a howl);
##    else haul 12 Wood or Stone (whichever the stock holds less of) from a
##    tree or a rock near the Den to the nearest store (a tree fells in one go,
##    carrying the Woodcutters' full tree; a rock is never broken); else roam the town's land and up to 10 tiles past its
##    influence ring (Jamie, 2026-12-14; before: within 5 tiles of the Den).
##  - It never harms the player's units or buildings.
##  - Killed, it comes back after 90 s; with its Den gone it leaves the map.
##  - Saved: the wolf with its HP and place, and the time until it returns.
## Real data: Glacier Teeth (data/maps), data/units.json, data/buildings.json,
## data/wolf.json.
##   godot --headless --path . -s res://tests/test_wolf_unit.gd

const Village := preload("res://scripts/village.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const TreesScript := preload("res://scripts/trees.gd")
const WolfScript := preload("res://scripts/wolf.gd")
const ConstructionScript := preload("res://scripts/construction.gd")
const WolfFxScript := preload("res://scripts/wolf_fx.gd")
const PATH := "user://test_wolf_unit.cfg"
const FILE := "user://test_wolf_unit_save.json"
const MAP := "glacier_teeth"
const DEN := Vector2i(28, 42)
const DT := 0.1
const DIG := 180.0                 ## data/wolf.json dig_after_seconds (checked in _test_data)
const KEEP_AT := Vector2i(23, 39)  ## fresh(): the Keep at the start tile less (1, 1)

var m: Node
var wolf                          ## town.wolf (wolf.gd)
var windups: Array = []           ## units that started a windup (army.windup_started)
var swings: Array = []            ## [unit, hits] (army.cleaved)
var deaths: Array = []            ## units that died (army.unit_died)
var wolf_struck := 0              ## building hits whose source was the wolf (army.building_struck)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	MapCatalog.pending_new = MAP
	m = await fresh()
	if m.town.get("wolf") == null:
		check(false, "town.wolf exists (scripts/wolf.gd)")
		_end()
		return
	_test_data()
	m.queue_free()
	await frames(2)
	await _test_dig()
	m = await fresh()
	_test_den_and_arrival()
	await _test_den_panel()
	_test_not_a_soldier()
	_test_fight()
	_test_sweep()
	_test_stomp()
	_test_harmless()
	_test_haul_stone()
	_test_roam()
	_test_death_and_return()
	await _test_save()
	_test_den_lost()
	_test_job_gather()
	_test_job_fallback()
	_test_job_hunt()
	_test_spirit_and_forms()
	_test_perks_and_powers()
	await _test_save_v19()
	m.queue_free()
	await frames(2)
	await _test_job_build()
	await _test_haul_wood()
	await _test_base_mode()
	_end()


func _end() -> void:
	MapCatalog.pending_new = ""
	Village.forced = -1
	TreesScript.forced = -1
	WolfScript.forced = -1
	ConstructionScript.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	finish("wolf unit tests")


## A village game on Glacier Teeth, stepped by hand: plenty of everything, no
## caps, the Keep at the start, caves / raids / research quiet.
## A Main on Glacier Teeth: MapCatalog.take_pending() uses the pending map up,
## so every Main of this suite (the fixtures and the save reloads) asks again.
func glacier_main() -> Node:
	MapCatalog.pending_new = MAP
	return await new_main()


func fresh() -> Node:
	var n: Node = await glacier_main()
	n.set_process(false)
	n.army.animate = false
	n.caves.set_process(false)
	n.raids.set_process(false)
	n.research.set_process(false)
	n.dungeons.set_process(false)
	n.territory.bonus = 60.0
	n.economy.base_storage = -1.0
	if n.town.trees != null:
		n.town.trees.clear()   # no random trees on the fixtures (the wood test adds one)
	for r in n.economy.resources.ids:
		n.economy.resources.caps.erase(r)
		n.economy.resources.stock[r] = 5000.0
	var st: Array = n.map_data.get("start_camera_tile", [24, 40])
	check(n.economy.try_place(n.catalog.get_type("keep"), Vector2i(int(st[0]) - 1, int(st[1]) - 1)) == "", "the Keep at the start")
	wolf = n.town.get("wolf")
	# the legacy sections assume its old level 1 body; the levels are tested in
	# tests/test_wolf_growth.gd (Jamie, 2026-12-14)
	if wolf != null:
		wolf.xp = 0.0
		wolf.level = 1
	windups.clear()
	swings.clear()
	deaths.clear()
	n.army.windup_started.connect(func(u): windups.append([u, str(u.get("swing", {}).get("kind", ""))]))
	n.army.cleaved.connect(func(u, hits): swings.append([u, hits.duplicate(), str(u.get("last_swing", ""))]))
	n.army.unit_died.connect(func(u): deaths.append(u))
	wolf_struck = 0
	n.army.building_struck.connect(func(_id, src): if src.has("wolf"): wolf_struck += 1)
	return n


## Seconds of game time, the way main._process runs it (town, then army).
func advance(secs: float, stop: Callable = Callable()) -> bool:
	var n := roundi(secs / DT)
	for _i in n:
		m.town.tick(DT)
		m.army.step(DT)
		if stop.is_valid() and stop.call():
			return true
	return false


func w() -> Dictionary:
	return wolf.unit()


## Put the wolf on `tile`, standing, with nothing to do for a while.
func put_wolf(tile: Vector2i) -> Dictionary:
	var u := w()
	u.pos = m.army.center_of(tile)
	u.goal = tile
	u.guard = tile
	u.path.clear()
	u.path_modes.clear()
	u.order = "idle"
	u.target = 0
	u.wtask = "sit"
	u.wt = 999.0
	# each section starts from a level 1 wolf (the levels are tested in test_wolf_growth)
	wolf.xp = 0.0
	wolf.level = 1
	wolf.steal = 0.0
	wolf._apply_level_stats(u, false)
	u.hp = u.max_hp   # each section starts from a healthy wolf with empty jaws
	u.carry = ""
	u.carry_n = 0
	return u


func den_center() -> Vector2:
	return Vector2(DEN) + Vector2.ONE


func den_gap(t: Vector2i) -> int:
	## Chebyshev gap from tile t to the Den's 2x2 footprint (0 = on it).
	var dx := maxi(0, maxi(DEN.x - t.x, t.x - (DEN.x + 1)))
	var dy := maxi(0, maxi(DEN.y - t.y, t.y - (DEN.y + 1)))
	return maxi(dx, dy)


func raider(at: Vector2i, kind := "orc") -> Dictionary:
	var cave := str(m.caves.caves[0].id)
	var den: int = m.model.building_at(DEN)
	return m.army.spawn(kind, at, {"raid": den, "raid_home": Vector2i(at.x, 20), "raid_cave": cave,
		"raid_state": "march", "raid_stuck": 0.0, "order": "raid"})


func clear_enemies() -> void:
	for u in m.army.enemies():
		m.army.remove_unit(u)


func swing_kinds(kind: String) -> int:
	return windups.filter(func(e): return e[0].has("wolf") and e[1] == kind).size()


# --- 1. data ------------------------------------------------------------------------

func _test_data() -> void:
	print("data: the wolf unit, the Wolf Den, data/wolf.json")
	var den: Dictionary = m.catalog.get_type("wolf_den")
	check(not den.is_empty() and den.size == Vector2i(2, 2) and bool(den.get("unique", false)), "Wolf Den: 2x2, one per town")
	# No build button (the iPhone 13 build bar is full: test_phone_deck): the wolf digs its own Den.
	check(not m.catalog.types.any(func(t): return str(t.id) == "wolf_den") and not m.toolbar.type_ids().has("wolf_den"),
		"no build button: the wolf digs its Den itself")
	check(den.get("cost", {}).is_empty(), "so it costs nothing (%s)" % den.get("cost"))
	var d: Dictionary = m.army.defs.get("wolf", {})
	var melee: Dictionary = m.army.defs.get("melee", {})
	check(str(d.get("side", "")) == "player", "the wolf is on the player's side")
	# HP stays in the town's whole-number range (test_army: 6-20); the hide is what makes it tough.
	check(int(d.get("hp", 0)) > int(melee.get("hp", 0)) and int(d.get("hp", 0)) <= 20,
		"more HP than a Shieldman, within the town's 6-20 (%s vs %s)" % [d.get("hp"), melee.get("hp")])
	check(float(d.get("hide", 1.0)) > 0.0 and float(d.get("hide", 1.0)) <= 0.5, "a thick hide: at least half of every hit is turned (%s)" % d.get("hide"))
	# Jamie's pick (2026-12-13): hide 0.4, a wolf a big party can bring down (0.25 never died in wolf_sim).
	check(is_equal_approx(float(d.get("hide", 1.0)), 0.4), "Jamie's hide: 0.4 of every hit (%s)" % d.get("hide"))
	check(float(d.get("speed", 0)) > float(melee.get("speed", 0)), "and faster")
	check(int(d.get("bar_w", 0)) > 12, "its own, wider HP bar (%s px)" % d.get("bar_w"))
	var tex: Texture2D = load("res://assets/sprites/units/wolf_0.png")
	var sol: Texture2D = load("res://assets/sprites/units/melee_0.png")
	check(tex != null and sol != null and tex.get_width() > sol.get_width() and tex.get_height() > sol.get_height(),
		"its sprite is bigger than a soldier's (%s vs %s)" % [tex.get_size() if tex else "none", sol.get_size() if sol else "none"])
	for f in 4:
		check(ResourceLoader.exists("res://assets/sprites/units/wolf_%d.png" % f), "wolf frame %d" % f)
	check(ResourceLoader.exists("res://assets/sprites/buildings/wolf_den.png"), "the Den's sprite")
	check(ResourceLoader.exists("res://assets/sfx/howl.wav"), "the howl")
	for k in ["dig_after_seconds", "respawn_seconds", "aggro", "guard_radius", "leash", "home_radius", "haul", "sweep", "stomp"]:
		check(wolf.cfg.has(k), "wolf.json has %s" % k)
	check(float(wolf.cfg.get("dig_after_seconds", 0.0)) == DIG, "the dig comes %s s after the Keep (the suite's DIG)" % wolf.cfg.get("dig_after_seconds"))
	check(int(wolf.cfg.haul.get("load", 0)) > 6, "a trip carries more than a villager's 6 (%s)" % wolf.cfg.haul.get("load"))


# --- 1b. the dig: no button, the wolf comes by itself ---------------------------------

func _test_dig() -> void:
	print("the dig: %d s after the Keep the wolf digs a Den near the town; a lost Den is dug again" % int(DIG))
	m = await fresh()
	# Off in scripts unless asked for (wolf.gd forced, like the trees): old suites keep their towns.
	WolfScript.forced = -1
	advance(DIG + 5.0)
	check(wolf.den_id() == 0, "a script that asks for nothing: no dig")
	m.queue_free()
	await frames(2)
	WolfScript.forced = 1
	m = await fresh()
	check(wolf.den_id() == 0 and wolf.unit().is_empty(), "a new town: no Den, no wolf")
	advance(DIG - 5.0)
	check(wolf.den_id() == 0, "no Den %d s after the Keep" % int(DIG - 5.0))
	var dug := advance(10.0, func(): return wolf.den_id() != 0)
	check(dug, "a Den by %d s" % int(DIG + 5.0))
	if not dug:
		return
	var den: Dictionary = m.model.get_building(wolf.den_id())
	var keep_c := Vector2(KEEP_AT) + Vector2(1.5, 1.5)
	var den_c := Vector2(den.origin) + Vector2(1.0, 1.0)
	check(keep_c.distance_to(den_c) <= 12.0, "near the Keep (%.1f tiles, at %s)" % [keep_c.distance_to(den_c), den.origin])
	check(den.origin.y >= KEEP_AT.y, "on the town's side away from the caves (y %d)" % den.origin.y)
	check(m.territory.check(m.catalog.get_type("wolf_den"), den.origin) == "", "inside the town's land")
	advance(DT)
	check(not wolf.unit().is_empty() and str(wolf.unit().wtask) == "arrive", "and the wolf comes")
	check(m.toolbar._status.text.to_lower().contains("den"), "the status line tells: '%s'" % m.toolbar._status.text)
	# The Den lost: the wolf leaves, and a new Den is dug DIG s later.
	check(m.economy.try_remove(den.origin) == "", "the Den demolished")
	advance(DIG - 5.0)
	check(wolf.den_id() == 0, "no new Den %d s later" % int(DIG - 5.0))
	# A save keeps the time to the next dig.
	var left := float(wolf.dig_left)
	check(SaveGame.write(FILE, m.collect_state()) == "", "saved %.1f s before the dig" % left)
	var back: Node = await glacier_main()
	back.set_process(false)
	back.army.animate = false
	back.apply_save(SaveGame.read(FILE).state)
	check(absf(float(back.town.wolf.dig_left) - left) < 0.2, "and loads with it (%.1f)" % float(back.town.wolf.dig_left))
	back.queue_free()
	await frames(2)
	check(advance(10.0, func(): return wolf.den_id() != 0), "a new one by %d s" % int(DIG + 5.0))
	m.queue_free()
	await frames(2)
	# No Keep, no town: no Den.
	var bare: Node = await glacier_main()
	bare.set_process(false)
	bare.army.animate = false
	bare.caves.set_process(false)
	bare.raids.set_process(false)
	for _i in roundi((DIG + 5.0) / DT):
		bare.town.tick(DT)
		bare.army.step(DT)
	check(bare.town.wolf.den_id() == 0 and bare.town.wolf.unit().is_empty(), "no Keep: no Den, no wolf")
	bare.queue_free()
	await frames(2)
	WolfScript.forced = -1   # the sections below dig their Den by hand (dig_den)


# --- 2. the Den and the arrival ---------------------------------------------------

func _test_den_and_arrival() -> void:
	print("the Den calls one wolf: it runs in from the map edge and howls")
	check(wolf.unit().is_empty(), "no Den, no wolf")
	advance(5.0)
	check(wolf.unit().is_empty(), "still none 5 s later")
	check(wolf.dig_den(DEN), "a Wolf Den dug at %s" % DEN)
	check(not wolf.dig_den(DEN + Vector2i(5, 3)), "a second Den is refused")
	m.sfx.clear_log()
	advance(DT)
	var u := w()
	check(not u.is_empty(), "a wolf comes")
	check(m.army.units.filter(func(x): return x.has("wolf")).size() == 1, "exactly one")
	if u.is_empty():
		return
	var t: Vector2i = m.army.tile_of(u)
	var b: Rect2i = m.model.bounds
	var on_edge := t.x == b.position.x or t.y == b.position.y or t.x == b.end.x - 1 or t.y == b.end.y - 1
	check(on_edge, "it starts on the map edge (%s)" % t)
	check(str(u.wtask) == "arrive" and int(u.hp) == int(u.max_hp), "running in at full HP (%s, %d/%d)" % [u.wtask, u.hp, u.max_hp])
	var arrived := advance(60.0, func(): return str(w().get("wtask", "")) != "arrive")
	check(arrived, "it reaches the Den within a minute")
	check(den_gap(m.army.tile_of(w())) <= 2, "and stands by it (gap %d)" % den_gap(m.army.tile_of(w())))
	check(m.sfx.count("howl") >= 1, "and howls")
	check(m.toolbar._status.text.to_lower().contains("wolf"), "the status line tells: '%s'" % m.toolbar._status.text)
	advance(20.0)
	check(m.army.units.filter(func(x): return x.has("wolf")).size() == 1, "still one wolf 20 s later")


# --- 2b. the Den panel: four jobs, the chosen one marked, the form and its lean --------

func _test_den_panel() -> void:
	print("the Den panel: tap the Den (desktop and iPhone 13 portrait): four jobs, the chosen one marked, the form")
	var p = m.get("den_panel")
	check(p != null, "main has a Den panel (scripts/den_panel.gd)")
	if p == null:
		return
	check(not p.is_open(), "closed at first")
	cam.set_cam(Vector2i(DEN.x * 16 - 120, DEN.y * 16 - 150))   # the Den and the Keep below the panel
	await frames(1)
	var at := scr(den_center() * 16.0)
	click(MOUSE_BUTTON_LEFT, at)
	await frames(2)
	check(p.is_open(), "tapping the Den opens it (screen %s)" % at)
	var map_rect := Rect2(0, 0, 256, m.map_bottom())
	check(map_rect.encloses(p.get_global_rect()), "it fits on the map, above the toolbar (%s in %s)" % [p.get_global_rect(), map_rect])
	var names := []
	for j in ["free", "gather", "build", "hunt"]:
		var b: Button = p.job_button(j)
		check(b != null and b.is_visible_in_tree(), "a %s button" % j)
		if b != null:
			names.append(b.text)
	check(names == ["Free", "Gather", "Build", "Hunt"], "four jobs: %s" % str(names))
	check(str(wolf.job) == "free", "the job is Free at first (%s)" % wolf.job)
	check(p.job_button("free") != null and p.job_button("free").button_pressed and not p.job_button("gather").button_pressed,
		"Free is marked, Gather is not")
	check(p.form_text() == "Grey Elder", "the form: %s" % p.form_text())
	check(p.lean_text() == wolf.lean_text() and p.lean_text() != "", "which way it leans: '%s'" % p.lean_text())
	click_control(p.job_button("gather"))
	await frames(1)
	check(str(wolf.job) == "gather", "a tap on Gather sets the job (%s)" % wolf.job)
	check(p.job_button("gather").button_pressed and not p.job_button("free").button_pressed, "and marks it (only it)")
	click_control(p.job_button("gather"))
	await frames(1)
	check(str(wolf.job) == "gather" and p.job_button("gather").button_pressed, "a second tap keeps it chosen")
	click(MOUSE_BUTTON_LEFT, at)
	await frames(1)
	check(not p.is_open(), "a second tap on the Den closes it")
	click(MOUSE_BUTTON_LEFT, at)
	await frames(1)
	key(KEY_ESCAPE)
	await frames(1)
	check(not p.is_open() and not m.menu.is_open(), "Esc closes it (not the menu)")
	click(MOUSE_BUTTON_LEFT, at)
	await frames(1)
	click_control(p.close_button)
	await frames(1)
	check(not p.is_open(), "its x closes it")
	click(MOUSE_BUTTON_LEFT, at)
	await frames(1)
	click(MOUSE_BUTTON_LEFT, tile(KEEP_AT.x + 1, KEEP_AT.y + 1))
	await frames(1)
	check(not p.is_open(), "a tap on another building (the Keep) closes it")
	# The phone: iPhone 13 portrait (test_phone_deck's plan), the panel on the map, never over the deck.
	var plan := PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	_set_canvas(plan)
	await frames(3)
	check(m.phone_deck.visible, "(iPhone 13 portrait: the deck is shown)")
	var shown_before := _deck_buttons()
	cam.set_cam(Vector2i(DEN.x * 16 - 120, DEN.y * 16 - 150))
	await frames(1)
	at = scr(den_center() * 16.0)
	click(MOUSE_BUTTON_LEFT, at)
	await frames(2)
	check(p.is_open(), "iPhone 13: tapping the Den opens it")
	var pr: Rect2 = p.get_global_rect()
	check(Rect2(0, 0, 256, 256).encloses(pr), "iPhone 13: it fits on the map rows 0..256 (%s)" % pr)
	check(not pr.intersects(m.phone_deck.get_global_rect()), "iPhone 13: never over the deck (%s)" % m.phone_deck.get_global_rect())
	for j in ["free", "gather", "build", "hunt"]:
		var b: Button = p.job_button(j)
		check(b != null and b.get_global_rect().size.y >= 14.0 and b.get_global_rect().size.x >= 40.0,
			"iPhone 13: %s is a finger-size button (%s)" % [j, b.get_global_rect().size if b else "none"])
	click_control(p.job_button("hunt"))
	await frames(1)
	check(str(wolf.job) == "hunt" and p.job_button("hunt").button_pressed, "iPhone 13: a tap on Hunt sets and marks it")
	check(_deck_buttons() == shown_before, "the phone deck has no new button: still %d buttons in the build grid page" % shown_before)
	check(m.phone_deck.building_button("wolf_den") == null, "and no Den button")
	key(KEY_ESCAPE)
	await frames(1)
	_set_canvas(PhoneLayout.plan(Vector2i(2532, 1020), 3.0, true))   # sideways: back to the desktop layout
	await frames(3)
	check(m.map_bottom() == 208, "(back to the desktop layout)")
	# The job survives a save.
	check(SaveGame.write(FILE, m.collect_state()) == "", "saved with the job Hunt")
	var m2: Node = await glacier_main()
	m2.set_process(false)
	m2.army.animate = false
	m2.apply_save(SaveGame.read(FILE).state)
	check(str(m2.town.wolf.job) == "hunt", "and loads with it (%s)" % m2.town.wolf.job)
	m2.queue_free()
	await frames(2)
	cam = m.camera
	wolf.set_job("free")


func _set_canvas(plan: Dictionary) -> void:
	root.size = Vector2i(256, plan.height)
	root.content_scale_size = Vector2i(256, plan.height)
	m.apply_phone_layout(plan)


## Building buttons shown in the phone deck's grid (its first page).
func _deck_buttons() -> int:
	var n := 0
	for t in m.catalog.types:
		var b = m.phone_deck.building_button(str(t.id))
		if b != null and b.visible:
			n += 1
	return n


# --- 3. never a soldier ------------------------------------------------------------

func _test_not_a_soldier() -> void:
	print("the wolf is never selected or counted as a soldier")
	var u := w()
	check(not m.army.soldiers().has(u) and m.army.soldier_count() == 0, "not in soldiers() (%d)" % m.army.soldier_count())
	check(not m.army.click_select(u.pos) and m.army.selected_units().is_empty(), "a click on it selects nothing")
	m.army.box_select(Rect2(u.pos - Vector2(40, 40), Vector2(80, 80)))
	check(m.army.selected_units().is_empty(), "a box round it selects nothing")
	check(m.army.select_kind("wolf") == 0, "select_kind('wolf') selects nothing")
	var s: Dictionary = m.army.spawn("melee", DEN + Vector2i(-3, 4))
	m.army.box_select(Rect2(m.army.center_of(DEN + Vector2i(-6, -6)), Vector2(16 * 12, 16 * 14)))
	check(m.army.selected_units().size() == 1 and m.army.selected_units()[0] == s, "a box over both picks the soldier only")
	m.army.clear_selection()
	m.army.remove_unit(s)


# --- 4. fighting -------------------------------------------------------------------

func _test_fight() -> void:
	print("fight: a raider near the Den is hunted and bitten to death; a far one is left alone")
	var u := put_wolf(DEN + Vector2i(-1, 2))
	# The hide: an orc's hit (4) takes round(4 x hide) off the wolf, at least 1; a 12-point blow 3.
	var hide := float(m.army.defs.wolf.get("hide", 1.0))
	var biter: Dictionary = m.army.spawn("orc", DEN + Vector2i(-6, 8))
	var hp0 := int(u.hp)
	var bite: int = m.army.damage_of(biter)
	m.army.damage(u, bite, biter)
	var took := hp0 - int(u.hp)
	check(bite == 4 and took == maxi(1, roundi(bite * hide)) and took < bite, "an orc's hit of %d takes %d off the wolf" % [bite, took])
	m.army.damage(u, 1, biter)
	check(hp0 - int(u.hp) == took + 1, "a 1-point hit still takes 1")
	u.hp = u.max_hp
	m.army.damage(u, 12, biter)
	check(int(u.max_hp) - int(u.hp) == maxi(1, roundi(12 * hide)), "a 12-point blow takes %d" % (int(u.max_hp) - int(u.hp)))
	m.army.remove_unit(biter)
	u.hp = u.max_hp
	u.order = "idle"
	u.target = 0
	var far: Dictionary = m.army.spawn("orc", Vector2i(24, 16))   # well beyond 7 of the wolf and 12 of the Den
	var r := raider(DEN + Vector2i(-6, 6))
	var max_r := int(r.hp)
	var done := advance(30.0, func(): return not m.army.is_alive(r.uid))
	check(done, "the raider dies within 30 s")
	check(m.army.is_alive(u.uid), "the wolf lives")
	check(deaths.any(func(x): return x.uid == r.uid and int(x.get("last_hit_uid", 0)) == u.uid), "the wolf landed the last bite")
	check(wolf.kills >= 1, "kills counted (%d)" % wolf.kills)
	check(m.army.is_alive(far.uid) and int(far.hp) == int(far.max_hp), "the far one is untouched")
	check(str(w().wtask) != "fight", "back from the fight (%s)" % w().wtask)
	check(int(w().get("rank", 0)) == 0 and float(w().get("xp", 0.0)) == 0.0, "no XP or rank for the wolf")
	check(max_r > 0, "(raider had %d HP)" % max_r)
	clear_enemies()


func _test_sweep() -> void:
	print("sweep: the cleave, on its cooldown, only with 2+ foes in front")
	var at := DEN + Vector2i(-4, 3)
	# One foe: bites only.
	var u := put_wolf(at)
	u.sweep_cd = 0.0
	u.stomp_cd = 0.0
	windups.clear()
	var one := raider(at + Vector2i(1, 0))
	var hp0 := int(one.hp)
	advance(2.0)
	check(swing_kinds("sweep") == 0 and swing_kinds("stomp") == 0, "one foe: no sweep, no stomp")
	check(not m.army.is_alive(one.uid) or int(one.hp) < hp0, "it bites the one foe")
	clear_enemies()
	# Three in front.
	u = put_wolf(at)
	u.face = 1
	u.sweep_cd = 0.0
	u.stomp_cd = 999.0
	windups.clear()
	swings.clear()
	m.sfx.clear_log()
	var foes := [raider(at + Vector2i(1, 0)), raider(at + Vector2i(1, 1)), raider(at + Vector2i(1, -1))]
	var hp := foes.map(func(f): return int(f.hp))
	advance(1.0, func(): return swings.any(func(s): return s[0].has("wolf")))
	check(swing_kinds("sweep") == 1, "one sweep wind-up (signal windup_started) (%d)" % swing_kinds("sweep"))
	var mine := swings.filter(func(s): return s[0].has("wolf"))
	check(mine.size() == 1 and mine[0][1].size() >= 2 and mine[0][2] == "sweep", "the sweep lands on 2+ foes (signal cleaved)")
	var sweep_dmg := int(wolf.cfg.sweep.damage)
	var hit_ok := true
	for i in foes.size():
		var f: Dictionary = foes[i]
		if mine.size() == 1 and mine[0][1].has(f):
			hit_ok = hit_ok and (not m.army.is_alive(f.uid) or int(hp[i]) - int(f.hp) >= sweep_dmg)
	check(hit_ok, "each foe hit loses at least the sweep's %d" % sweep_dmg)
	check(m.sfx.count("cleave_windup") >= 1 and m.sfx.count("cleave") >= 1, "with the cleave sounds")
	check(float(u.sweep_cd) > float(wolf.cfg.sweep.cooldown) - 1.5, "then the sweep waits its cooldown (%.1f s)" % u.sweep_cd)
	var before := swing_kinds("sweep")
	advance(3.0)
	check(swing_kinds("sweep") == before, "no second sweep inside the cooldown")
	clear_enemies()


func _test_stomp() -> void:
	print("stomp: area damage and a short stun, on its cooldown, with a howl")
	var at := DEN + Vector2i(-4, 4)
	var u := put_wolf(at)
	u.sweep_cd = 999.0
	u.stomp_cd = 0.0
	windups.clear()
	swings.clear()
	m.sfx.clear_log()
	var foes := [raider(at + Vector2i(-1, 0)), raider(at + Vector2i(1, 1)), raider(at + Vector2i(0, 2))]
	var hp := foes.map(func(f): return int(f.hp))
	var landed := advance(1.5, func(): return swings.any(func(s): return s[0].has("wolf") and s[2] == "stomp"))
	check(landed and swing_kinds("stomp") == 1, "one stomp")
	var stomp: Dictionary = wolf.cfg.stomp
	var all_hit := true
	var all_stunned := true
	for i in foes.size():
		var f: Dictionary = foes[i]
		if m.army.is_alive(f.uid):
			all_hit = all_hit and int(hp[i]) - int(f.hp) >= int(stomp.damage)
			all_stunned = all_stunned and float(f.get("stun", 0.0)) > float(stomp.stun) - 0.3
	check(all_hit, "every foe within %s tiles loses %s" % [stomp.reach, stomp.damage])
	check(all_stunned, "and is stunned (~%s s)" % stomp.stun)
	check(m.sfx.count("howl") >= 1, "the stomp howls")
	# Stunned foes do nothing: no step, no hit on the wolf.
	var pos := foes.map(func(f): return f.pos)
	var whp := int(u.hp)
	m.army.step(DT)
	m.army.step(DT)
	var still := true
	for i in foes.size():
		if m.army.is_alive(foes[i].uid):
			still = still and foes[i].pos == pos[i]
	check(still, "stunned foes stand still")
	check(int(u.hp) >= whp, "and land no blow (its life steal may heal it, never the foes: %d -> %d)" % [whp, int(u.hp)])
	check(float(u.stomp_cd) > float(stomp.cooldown) - 1.0, "then the stomp waits its cooldown (%.1f s)" % u.stomp_cd)
	clear_enemies()


func _test_harmless() -> void:
	print("the wolf never harms the player's side")
	var at := DEN + Vector2i(-4, 4)
	var u := put_wolf(at)
	u.sweep_cd = 0.0
	u.stomp_cd = 0.0
	var s1: Dictionary = m.army.spawn("melee", at + Vector2i(1, 0))
	var s2: Dictionary = m.army.spawn("ranged", at + Vector2i(-1, 1))
	var foes := [raider(at + Vector2i(1, 1)), raider(at + Vector2i(0, -1)), raider(at + Vector2i(-1, -1))]
	windups.clear()
	advance(8.0, func(): return foes.all(func(f): return not m.army.is_alive(f.uid)))
	check(swing_kinds("sweep") + swing_kinds("stomp") >= 1, "it swung among its own soldiers (%d)" % (swing_kinds("sweep") + swing_kinds("stomp")))
	var hit_own := swings.any(func(s): return s[0].has("wolf") and s[1].any(func(o): return o.side == "player"))
	check(not hit_own, "no swing touched a soldier")
	check(not s1.has("last_hit_uid") or int(s1.last_hit_uid) != u.uid, "the Shieldman was never hit by it")
	check(not s2.has("last_hit_uid") or int(s2.last_hit_uid) != u.uid, "nor the Archer")
	check(float(s1.get("stun", 0.0)) == 0.0 and float(s2.get("stun", 0.0)) == 0.0, "nor stunned")
	check(wolf_struck == 0, "no building was struck by it (%d)" % wolf_struck)
	m.army.remove_unit(s1)
	m.army.remove_unit(s2)
	clear_enemies()


# --- 5. hauling and roaming ----------------------------------------------------------

func _test_haul_stone() -> void:
	print("haul: a load of Stone from a rock to the store, the rock untouched")
	var rocks := _rock_count()
	var before := int(wolf.delivered.get("stone", 0))   # the town is shared with the sections above
	m.economy.resources.stock["stone"] = 0.0
	m.economy.resources.stock["wood"] = 5000.0
	var u := put_wolf(DEN + Vector2i(-1, 2))
	u.wt = 0.0
	u.wtask = "idle"
	var seen := {}
	var got := advance(150.0, func():
		seen[str(w().get("wtask", ""))] = true
		return float(m.economy.resources.stock["stone"]) > 0.0)
	check(got, "Stone arrives within 150 s")
	var load := int(wolf.cfg.haul.load)
	check(int(m.economy.resources.stock["stone"]) == load, "exactly one load: %d (%d)" % [load, int(m.economy.resources.stock["stone"])])
	check(int(wolf.delivered.get("stone", 0)) == before + load, "counted as delivered (%d before, %s)" % [before, str(wolf.delivered)])
	check(seen.has("fetch") and seen.has("gather") and seen.has("carry"), "fetch, gather, carry (%s)" % str(seen.keys()))
	check(_rock_count() == rocks, "no rock tile broken (%d)" % rocks)
	check(int(m.economy.resources.stock["wood"]) == 5000, "it took the scarcer one: no Wood moved")
	# A full stock: nothing to haul.
	m.economy.resources.caps["stone"] = 100.0
	m.economy.resources.caps["wood"] = 100.0
	m.economy.resources.stock["stone"] = 100.0
	m.economy.resources.stock["wood"] = 100.0
	advance(30.0)
	check(int(m.economy.resources.stock["stone"]) == 100 and int(m.economy.resources.stock["wood"]) == 100, "with both full the stock stays as it was")


func _rock_count() -> int:
	var n := 0
	for y in m.model.height:
		for x in m.model.width:
			if m.model.terrain_at(Vector2i(x, y)) == "rock":
				n += 1
	return n


func _test_roam() -> void:
	# Jamie (2026-12-14): no longer 5 tiles round the Den, but the town's land and up to
	# `roam_beyond_land` (10) tiles past its influence ring (test_wolf_orders has the area).
	print("roam: with nothing to fight or haul it wanders the town's land and up to 10 tiles past its ring")
	m.territory.bonus = 0.0   # the real ring (the fixture's 60 covers the map)
	var u := put_wolf(DEN + Vector2i(-1, 2))
	u.wt = 0.0
	u.wtask = "idle"
	var tiles := {}
	var out := []
	advance(90.0, func():
		var t: Vector2i = m.army.tile_of(w())
		tiles[t] = true
		if not wolf.in_roam_area(t):
			out.append(t)
		return false)
	check(out.is_empty(), "never out of the area (%s)" % str(out.slice(0, 3)))
	check(tiles.size() >= 4, "and it moves about (%d tiles)" % tiles.size())
	# Away (after an order or a far delivery) with nothing to haul: it walks back, then roams.
	var away := Vector2i(-1, -1)
	for y in range(16, 32):
		for x in [2, 3, 45, 44]:
			var t := Vector2i(x, y)
			if away.x < 0 and m.army.walkable(t) and not wolf.in_roam_area(t):
				away = t
	check(away.x >= 0, "(a tile out of the area: %s)" % away)
	u = put_wolf(away)
	u.wt = 0.0
	u.wtask = "idle"
	var back := advance(60.0, func(): return wolf.in_roam_area(m.army.tile_of(w())))
	check(back, "from %s it walks back into the area within 60 s (%s)" % [away, m.army.tile_of(w())])
	m.territory.bonus = 60.0
	tiles.clear()
	advance(40.0, func():
		tiles[m.army.tile_of(w())] = true
		return false)
	check(tiles.size() >= 3, "and roams there (%d tiles)" % tiles.size())
	m.economy.resources.caps.erase("stone")
	m.economy.resources.caps.erase("wood")
	m.economy.resources.stock["stone"] = 5000.0
	m.economy.resources.stock["wood"] = 5000.0


# --- 6. death, return and leaving -------------------------------------------------------

func _test_death_and_return() -> void:
	print("death: back after 90 s, at full HP")
	var u := w()
	var uid := int(u.uid)
	m.army.damage(u, 9999)
	check(not m.army.is_alive(uid) and wolf.unit().is_empty(), "the wolf is dead")
	var wait := float(wolf.cfg.respawn_seconds)
	check(absf(float(wolf.respawn_left) - wait) < 0.2, "it will return in %s s (%.1f)" % [wait, wolf.respawn_left])
	advance(wait - 1.0)
	check(wolf.unit().is_empty(), "not back after %.0f s" % (wait - 1.0))
	advance(2.0)
	var n := w()
	check(not n.is_empty() and str(n.wtask) == "arrive" and int(n.hp) == int(n.max_hp), "back after %.0f s, running in at full HP" % wait)
	advance(60.0, func(): return str(w().get("wtask", "")) != "arrive")


func _test_den_lost() -> void:
	print("the Den gone: the wolf leaves the map; a new Den calls it back")
	check(not w().is_empty(), "(a wolf at home)")
	var uid := int(w().uid)
	deaths.clear()
	check(m.economy.try_remove(DEN) == "", "the Den removed")
	advance(DT)
	check(str(w().get("wtask", "")) == "leave", "the wolf sets off (%s)" % w().get("wtask", ""))
	var gone := advance(120.0, func(): return wolf.unit().is_empty())
	check(gone, "and leaves the map")
	check(not deaths.any(func(x): return int(x.uid) == uid), "without dying")
	advance(100.0)
	check(wolf.unit().is_empty(), "no Den: it does not come back")
	check(wolf.dig_den(DEN), "a new Den")
	advance(DT)
	check(not w().is_empty() and str(w().wtask) == "arrive", "calls it back at once")


# --- 6b. jobs: Gather, Hunt, Help build, and the fall back to free will --------------

func _home() -> Dictionary:
	advance(60.0, func(): return str(w().get("wtask", "")) != "arrive")
	clear_enemies()
	var u := put_wolf(DEN + Vector2i(-1, 2))
	u.wtask = "idle"
	u.wt = 0.0
	return u


## Tasks the wolf goes through in `secs` (a set), stopping early when `stop` says so.
func tasks_for(secs: float, stop: Callable = Callable()) -> Dictionary:
	var seen := {}
	advance(secs, func():
		seen[str(w().get("wtask", ""))] = true
		return stop.is_valid() and stop.call())
	return seen


func _test_job_gather() -> void:
	print("Gather: it hauls only; a foe that bites it is bitten back; on Free the same foe is hunted down")
	var u := _home()
	m.economy.resources.stock["stone"] = 0.0
	m.economy.resources.stock["wood"] = 5000.0
	check(wolf.set_job("gather") and str(wolf.job) == "gather", "the job: Gather")
	check(not wolf.set_job("dance") and str(wolf.job) == "gather", "an unknown job is refused")
	# An orc standing still 7 tiles from the Den (stunned: it does nothing), well inside the
	# Den's guard radius: free will would fight it.
	var orc: Dictionary = m.army.spawn("orc", DEN + Vector2i(-7, 2))
	orc.stun = 9999.0
	var seen := tasks_for(40.0)
	check(int(orc.hp) == int(orc.max_hp) and int(orc.get("last_hit_uid", 0)) != int(u.uid), "Gather: it leaves the orc alone (%d/%d HP)" % [orc.hp, orc.max_hp])
	check(not seen.has("fight"), "and never fights (%s)" % str(seen.keys()))
	check(seen.has("fetch") or seen.has("gather") or seen.has("carry"), "it hauls (%s)" % str(seen.keys()))
	# Self-defence: the orc steps up and bites it, it bites back.
	var reach := float(wolf.cfg.defend_reach)
	orc.pos = m.army.center_of(m.army.tile_of(w()) + Vector2i(1, 0))
	m.army.damage(w(), 4, orc)
	var engaged := advance(3.0, func(): return str(w().get("wtask", "")) == "fight")
	check(engaged, "bitten, it turns on the orc")
	# The orc backs off past the wolf's reach: the wolf lets it go and goes back to work
	# (it does not chase: the garrison's job, and a raid it chased would make it a killer).
	orc.pos = m.army.center_of(m.army.tile_of(w()) + Vector2i(ceili(reach) + 4, 0))
	var let_go := advance(3.0, func(): return str(w().get("wtask", "")) != "fight")
	check(let_go and m.army.is_alive(orc.uid), "a biter that backs off past %.0f tiles is let go (task %s)" % [reach, str(w().get("wtask", ""))])
	var back_to_work := advance(15.0, func(): return ["fetch", "gather", "carry", "drop"].has(str(w().get("wtask", ""))))
	check(back_to_work, "and it goes back to hauling (%s)" % str(w().get("wtask", "")))
	orc.pos = m.army.center_of(m.army.tile_of(w()) + Vector2i(1, 0))
	m.army.damage(w(), 4, orc)
	var fought := advance(20.0, func(): return not m.army.is_alive(orc.uid))
	check(fought, "bitten, it fights back and kills the orc")
	check(str(wolf.job) == "gather", "and keeps its job")
	# Free: the same orc is hunted down.
	var orc2: Dictionary = m.army.spawn("orc", DEN + Vector2i(-7, 2))
	orc2.stun = 9999.0
	check(wolf.set_job("free"), "the job: Free")
	var hunted := advance(30.0, func(): return not m.army.is_alive(orc2.uid))
	check(hunted, "on Free (today's will) the wolf goes for it")
	clear_enemies()


func _test_job_fallback() -> void:
	print("fallback: a job with nothing to do turns to free will, and back to the job when work appears")
	var u := _home()
	# Gather with a full store: nothing to haul.
	for r in ["stone", "wood"]:
		m.economy.resources.caps[r] = 100.0
		m.economy.resources.stock[r] = 100.0
	wolf.set_job("gather")
	var seen := tasks_for(12.0)
	check(wolf.active_job() == "free" and bool(wolf.falling_back), "Gather, store full: free will (%s)" % wolf.active_job())
	check(str(wolf.job) == "gather", "the chosen job stays Gather")
	check(wolf.status_text().to_lower().contains("free will"), "the panel says so: '%s'" % wolf.status_text())
	check(not seen.has("fetch") and (seen.has("roam") or seen.has("sit") or seen.has("rest")), "it roams (%s)" % str(seen.keys()))
	m.economy.resources.stock["stone"] = 0.0
	var back := advance(20.0, func(): return ["fetch", "gather"].has(str(w().get("wtask", ""))))
	check(back and wolf.active_job() == "gather", "room in the store: back to Gather within 20 s (%s)" % wolf.active_job())
	for r in ["stone", "wood"]:
		m.economy.resources.caps.erase(r)
		m.economy.resources.stock[r] = 5000.0
	# Hunt with no unwon camp (the fixture marks the camp won, then not).
	u = _home()
	var c: Dictionary = m.town.camps.camps[0]
	c.won = true
	wolf.set_job("hunt")
	advance(8.0)
	check(wolf.active_job() == "free" and str(wolf.hunt_camp) == "", "Hunt with no camp left: free will (%s)" % wolf.active_job())
	c.won = false
	var hunting := advance(20.0, func(): return wolf.active_job() == "hunt" and str(wolf.hunt_camp) == str(c.id))
	check(hunting, "a camp to hunt again: back to Hunt within 20 s")
	wolf.set_job("free")
	_home()
	check(advance(20.0, func(): return not c.hostile), "(the camp calms down)")


func _test_job_hunt() -> void:
	print("Hunt: the nearest unwon camp turns hostile, its guards are fought, its buildings wrecked; nothing of the player's is touched")
	var camps = m.town.camps
	var c: Dictionary = camps.camps[0]
	for _i in 7:
		camps._build_next(c)   # the camp's base: walls, then a farm (settlements stage 2, at once here)
	var built := {}
	for p in c.get("built", []):
		var id: int = m.model.building_at(Vector2i(p.cell))
		if id != GridModel.NO_BUILDING:
			built[id] = true
	check(built.size() >= 6, "the camp has its base: %d buildings" % built.size())
	var own_struck := [0]
	var camp_struck := [0]
	m.army.building_struck.connect(func(id, src):
		if src.has("wolf"):
			if built.has(id):
				camp_struck[0] += 1
			else:
				own_struck[0] += 1)
	var u := _home()
	var s: Dictionary = m.army.spawn("melee", DEN + Vector2i(-3, 3))   # a Shieldman of the town
	s.stun = 9999.0   # standing still (a fixture: it must not walk into the camp itself)
	var guard: Dictionary = camps.guards(c)[0]
	check(not c.hostile, "the camp is calm at first")
	check(wolf.may_hit(raider(DEN + Vector2i(30, 0))), "may_hit: a raider, always")
	clear_enemies()
	check(not wolf.may_hit(s), "may_hit: never a player unit")
	check(not wolf.may_hit(guard), "may_hit: never a camp guard while the job is Free")
	wolf.set_job("hunt")
	advance(DT)
	check(str(wolf.hunt_camp) == str(c.id), "Hunt picks the camp (%s, the nearest unwon one)" % wolf.hunt_camp)
	check(wolf.may_hit(guard), "may_hit: the hunted camp's guards, on Hunt")
	check(advance(60.0, func(): return bool(c.hostile)), "it walks onto the camp's land and the camp turns hostile")
	var uid := int(u.uid)
	var bit := advance(40.0, func(): return camps.guards(c).any(func(g): return int(g.get("last_hit_uid", 0)) == uid) \
		or deaths.any(func(d): return d.has("camp") and int(d.get("last_hit_uid", 0)) == uid))
	check(bit, "it fights the guards")
	# Retreat: hurt below 35% it goes home to heal, then comes back.
	if wolf.unit().is_empty():
		advance(float(wolf.cfg.respawn_seconds) + 60.0, func(): return not w().is_empty() and str(w().wtask) != "arrive")
	u = w()
	u.hp = 5
	advance(1.0)
	check(str(w().get("wtask", "")) == "retreat", "at 5/%d HP it retreats (%s)" % [int(u.max_hp), w().get("wtask", "")])
	var home := advance(60.0, func(): return den_gap(m.army.tile_of(w())) <= 2)
	check(home, "to the Den")
	var again := advance(90.0, func(): return int(w().hp) >= int(0.9 * float(w().max_hp)) \
		and ["hunt_go", "wreck", "fight"].has(str(w().get("wtask", ""))))
	check(again, "healed, it goes back to the hunt (%d HP, %s)" % [int(w().get("hp", 0)), w().get("wtask", "")])
	# Wrecking: one guard left, stunned in the camp (a fixture): the wolf brings the base down.
	var gs: Array = camps.guards(c)
	for i in range(1, gs.size()):
		m.army.remove_unit(gs[i])
	var last: Dictionary = gs[0] if not gs.is_empty() else {}
	if not last.is_empty():
		last.stun = 9999.0
	var wu := w()   # (and the wolf's fight with it, if any, is over: it starts afresh)
	wu.order = "idle"
	wu.target = 0
	wu.wtask = "idle"
	wu.wt = 0.0
	var wrecked := advance(150.0, func():
		w().hp = w().max_hp   # (kept whole: this part checks the wrecking, not the retreat)
		return int(wolf.wrecked) >= 2)
	check(wrecked and camp_struck[0] > 0, "it wrecks the camp's buildings (%d down, %d bites)" % [int(wolf.wrecked), camp_struck[0]])
	if not last.is_empty():
		last.stun = 0.0
	var won := advance(200.0, func():
		w().hp = w().max_hp
		return bool(c.won))
	check(won, "the last guard falls to it: the camp is won (today's rule for a player-side kill)")
	check(own_struck[0] == 0, "no building of the player's was struck by it (%d)" % own_struck[0])
	check(int(s.get("last_hit_uid", 0)) != uid, "the Shieldman was never hit by it")
	check(not swings.any(func(e): return e[0].has("wolf") and e[1].any(func(o): return o.side == "player")), "no swing of it touched a player unit")
	check(not wolf.may_hit(guard), "a won camp is never hunted again")
	check(float(wolf.pushed.get("wreck_per_hp", 0.0)) < 0.0 and float(wolf.pushed.get("kill", 0.0)) < 0.0 and float(wolf.spirit) < 0.0,
		"the hunt pushed its spirit dark (%+.1f: wrecking %+.1f, kills %+.1f)" % [wolf.spirit, float(wolf.pushed.get("wreck_per_hp", 0.0)), float(wolf.pushed.get("kill", 0.0))])
	advance(10.0)
	check(wolf.active_job() == "free" and str(wolf.hunt_camp) == "", "no camp left: free will (%s)" % wolf.active_job())
	m.army.remove_unit(s)
	# No camp left, a raider on the town's land: the hunter goes for it, beyond free will's
	# reach (more than `aggro` tiles from the wolf and `guard_radius` from the Den); with
	# the raider down and no camp left it is free will again.
	var hc: Dictionary = wolf.cfg.hunt
	var gr := float(wolf.cfg.guard_radius)
	var off := ceili(gr) + 3
	check(off <= float(hc.raid_radius), "(the raider stands inside hunt.raid_radius: %d <= %.0f tiles)" % [off, float(hc.raid_radius)])
	wolf.set_job("free")
	_home()
	var raider: Dictionary = m.army.spawn("orc", DEN + Vector2i(-off, 0))
	raider.stun = 9999.0
	check(raider.pos.distance_to(wolf._den_center(wolf.den_id())) > gr * 16.0 and raider.pos.distance_to(w().pos) > float(wolf.cfg.aggro) * 16.0,
		"(the raider is beyond free will's reach)")
	advance(10.0)
	check(int(raider.hp) == int(raider.max_hp), "on Free it is left alone (%d/%d HP)" % [raider.hp, raider.max_hp])
	wolf.set_job("hunt")
	var hunted := advance(60.0, func(): return not m.army.is_alive(raider.uid))
	check(hunted, "on Hunt with no camp left it hunts the raider %d tiles off" % off)
	check(str(wolf.job) == "hunt", "its job stays Hunt")
	advance(6.0)
	check(wolf.active_job() == "free", "no camp and no raider: free will (%s)" % wolf.active_job())
	wolf.set_job("free")


func _test_job_build() -> void:
	print("Help build: it carries the materials from the store to the site and builds there")
	ConstructionScript.forced = 1
	m = await fresh()
	var con = m.town.construction
	check(con != null, "(construction on)")
	if con == null:
		ConstructionScript.forced = -1
		return
	con.set_wanted(0)   # no villager builder: the wolf alone
	check(wolf.dig_den(DEN), "the Den")
	advance(60.0, func(): return str(w().get("wtask", "")) != "arrive")
	wolf.set_job("build")
	advance(8.0)
	check(wolf.active_job() == "free", "no site: free will (%s)" % wolf.active_job())
	var res: ResourceManager = m.economy.resources
	var before := {"wood": res.get_amount("wood"), "stone": res.get_amount("stone"), "food": res.get_amount("food")}
	var at := DEN + Vector2i(-6, 3)
	check(m.economy.try_place(m.catalog.get_type("house"), at) == "", "a House placed: a site")
	var site: int = m.model.building_at(at)
	check(con.is_site(site), "(it is a building site)")
	var cost: Dictionary = con.cost_of_site(site)
	var seen := tasks_for(240.0, func(): return not con.is_site(site))
	check(not con.is_site(site) and str(m.model.get_building(m.model.building_at(at)).get("type", "")) == "house", "the wolf built it (%s)" % str(seen.keys()))
	check(seen.has("load_up") and seen.has("to_site") and seen.has("build"), "store, site, build (%s)" % str(seen.keys()))
	var paid := true
	for r in cost:
		if absf(float(before[r]) - res.get_amount(r) - float(cost[r])) > 0.01:
			paid = false
	check(paid, "the stock paid exactly the cost %s" % str(cost))
	var units := 0
	for r in cost:
		units += int(cost[r])
	var light := float(wolf.cfg.spirit.push.site_per_unit) * units
	check(float(wolf.pushed.get("site_per_unit", 0.0)) >= light - 0.01 and float(wolf.pushed.get("build_per_second", 0.0)) > 0.0 and float(wolf.spirit) > 0.0,
		"carrying and building pushed it light (%+.1f: loads %+.1f, work %+.1f)" % [wolf.spirit, float(wolf.pushed.get("site_per_unit", 0.0)), float(wolf.pushed.get("build_per_second", 0.0))])
	# With a villager builder as well: nothing fetched twice.
	con.set_wanted(1)
	before = {"wood": res.get_amount("wood"), "stone": res.get_amount("stone"), "food": res.get_amount("food")}
	var at2 := DEN + Vector2i(-6, 7)
	check(m.economy.try_place(m.catalog.get_type("house"), at2) == "", "a second House, the crew too")
	var site2: int = m.model.building_at(at2)
	var cost2: Dictionary = con.cost_of_site(site2)
	var helped := [false]
	var done := advance(240.0, func():
		if str(w().get("wtask", "")) == "build" and int(w().get("site", 0)) == site2:
			helped[0] = true
		return not con.is_site(site2))
	check(done and helped[0], "built by the crew and the wolf together")
	paid = true
	for r in cost2:
		if absf(float(before[r]) - res.get_amount(r) - float(cost2[r])) > 0.01:
			paid = false
	check(paid, "and the stock paid exactly the cost once %s" % str(cost2))
	advance(10.0)
	check(wolf.active_job() == "free", "no site left: free will again")
	# The Frost Warden: a bigger load, faster work, and Raise: a site finished in one go.
	print("Raise: the Frost Warden finishes a site in one go (the stock pays what is missing), then waits its cooldown")
	con.set_wanted(0)
	var frost: Dictionary = wolf.cfg.forms.frost
	wolf.set_spirit(float(wolf.cfg.spirit.frost_at) + 20.0)
	check(str(wolf.form) == "frost", "(a Frost Warden)")
	before = {"wood": res.get_amount("wood"), "stone": res.get_amount("stone"), "food": res.get_amount("food")}
	var at3 := DEN + Vector2i(-6, 11)
	check(m.economy.try_place(m.catalog.get_type("house"), at3) == "", "a third House")
	var site3: int = m.model.building_at(at3)
	var cost3: Dictionary = con.cost_of_site(site3)
	var loads := [0]
	var work_from := [-1.0]
	var done3 := advance(120.0, func():
		loads[0] = maxi(loads[0], int(w().get("carry_n", 0)))
		if work_from[0] < 0.0 and str(w().get("wtask", "")) == "build" and int(w().get("site", 0)) == site3:
			work_from[0] = float(m.army.time)
		return not con.is_site(site3))
	check(done3 and int(wolf.raises) == 1, "Raise: the House stands (%d raised)" % int(wolf.raises))
	check(work_from[0] >= 0.0 and float(m.army.time) - work_from[0] <= 0.5, "in one go: %.1f s after it got to work (the build time is %.1f s)" % [float(m.army.time) - work_from[0], con.seconds_for(m.catalog.get_type("house"))])
	check(loads[0] == roundi(float(wolf.cfg.build.load) * float(frost.load_mult)), "it carried %d at a time (Frost Warden)" % loads[0])
	paid = true
	for r in cost3:
		if absf(float(before[r]) - res.get_amount(r) - float(cost3[r])) > 0.01:
			paid = false
	check(paid, "the stock paid exactly the cost %s" % str(cost3))
	check(absf(float(wolf.raise_cd) - float(frost.raise.cooldown)) < 2.0, "then a %.0f s cooldown (%.1f)" % [float(frost.raise.cooldown), float(wolf.raise_cd)])
	check(float(wolf.pushed.get("raise", 0.0)) > 0.0, "Raise counts light")
	before = {"wood": res.get_amount("wood"), "stone": res.get_amount("stone"), "food": res.get_amount("food")}
	var at4 := DEN + Vector2i(-10, 3)
	check(m.economy.try_place(m.catalog.get_type("house"), at4) == "", "a fourth House, on the cooldown")
	var site4: int = m.model.building_at(at4)
	var cost4: Dictionary = con.cost_of_site(site4)
	var rate := [0.0]
	var done4 := advance(240.0, func():
		rate[0] = maxf(rate[0], con.helper_at(site4))
		return not con.is_site(site4))
	check(done4 and int(wolf.raises) == 1, "built the usual way (no second Raise)")
	check(is_equal_approx(rate[0], float(wolf.cfg.build.rate) * float(frost.build_speed)), "at the Frost Warden's pace (%.2f)" % rate[0])
	paid = true
	for r in cost4:
		if absf(float(before[r]) - res.get_amount(r) - float(cost4[r])) > 0.01:
			paid = false
	check(paid, "and paid once %s" % str(cost4))
	wolf.set_spirit(0.0)
	wolf.set_job("free")
	# Saved with a load for a site in its jaws: the stock paid it, and sites get new ids
	# on a load, so the load goes back to the stock (neither lost nor doubled).
	var at5 := DEN + Vector2i(-10, 7)
	check(m.economy.try_place(m.catalog.get_type("house"), at5) == "", "a fifth House")
	var site5: int = m.model.building_at(at5)
	var wu := put_wolf(DEN + Vector2i(-6, 0))
	wu.site = site5
	wu.carry = "wood"
	wu.carry_n = 7
	wu.wtask = "to_site"
	res.stock["wood"] = 20.0   # (under the loaded town's storage cap)
	var wood: float = res.get_amount("wood")
	SaveGame.write(FILE, m.collect_state())
	var rd := SaveGame.read(FILE)
	var mb: Node = await glacier_main()
	mb.set_process(false)
	mb.army.animate = false
	mb.apply_save(rd.state)
	var wb: Dictionary = mb.town.wolf.unit()
	check(absf(mb.economy.resources.get_amount("wood") - (wood + 7.0)) < 0.01 and int(wb.get("carry_n", 0)) == 0 and int(wb.get("site", 0)) == 0,
		"saved carrying 7 Wood to a site: loaded, the 7 are back in the stock (%.0f -> %.0f)" % [wood, mb.economy.resources.get_amount("wood")])
	mb.queue_free()
	await frames(2)
	m.queue_free()
	await frames(2)
	ConstructionScript.forced = -1


# --- 6c. the spirit and the forms ------------------------------------------------------

func _test_spirit_and_forms() -> void:
	print("spirit: hauling pushes it light, killing dark; forms past +/-60 leave at +/-35; a howl and a puff at the change")
	var sp: Dictionary = wolf.cfg.get("spirit", {})
	var forms: Dictionary = wolf.cfg.get("forms", {})
	check(not sp.is_empty() and forms.has("grey") and forms.has("frost") and forms.has("night"), "the spirit and the three forms are in data/wolf.json")
	var push: Dictionary = sp.get("push", {})
	var u := _home()
	wolf.set_job("gather")
	wolf.set_spirit(0.0)
	check(str(wolf.form) == "grey" and is_equal_approx(float(wolf.spirit), 0.0), "it starts a balanced Grey Elder")
	# Hauling: light, by the units delivered.
	m.economy.resources.stock["stone"] = 0.0
	m.economy.resources.stock["wood"] = 5000.0
	var d0 := int(wolf.delivered.get("stone", 0))
	advance(90.0, func(): return int(wolf.delivered.get("stone", 0)) > d0)
	var got := int(wolf.delivered.get("stone", 0)) - d0
	var want := float(push.get("haul_per_unit", 0.0)) * got
	check(got > 0 and float(wolf.spirit) > 0.0 and absf(float(wolf.spirit) - want) <= 1.6,
		"a load of %d Stone: spirit %+.2f (%.2f a unit, drift aside: %+.2f)" % [got, wolf.spirit, float(push.get("haul_per_unit", 0.0)), want])
	check(float(wolf.pushed.get("haul_per_unit", 0.0)) > 0.0, "tallied as hauling")
	# Killing: dark, by the HP it took and the kill.
	wolf.set_job("free")
	clear_enemies()
	u = put_wolf(DEN + Vector2i(-1, 2))
	u.wtask = "idle"
	wolf.set_spirit(0.0)
	var orc: Dictionary = m.army.spawn("orc", DEN + Vector2i(-4, 2))
	orc.stun = 9999.0
	var ohp := int(orc.max_hp)
	var dead := advance(30.0, func(): return not m.army.is_alive(orc.uid))
	want = float(push.get("damage_per_hp", 0.0)) * ohp + float(push.get("kill", 0.0))
	check(dead and float(wolf.spirit) < 0.0 and absf(float(wolf.spirit) - want) <= 0.6,
		"an orc of %d HP bitten to death: spirit %+.2f (want %+.2f)" % [ohp, wolf.spirit, want])
	check(float(wolf.pushed.get("kill", 0.0)) < 0.0 and float(wolf.pushed.get("damage_per_hp", 0.0)) < 0.0, "tallied as damage and a kill")
	# The forms and the hysteresis.
	for r in ["stone", "wood"]:
		m.economy.resources.caps[r] = 100.0
		m.economy.resources.stock[r] = 100.0   # a full store: nothing to haul in the checks below
	u = _home()
	var fa := float(sp.get("frost_at", 60.0))
	var fl := float(sp.get("frost_leave", 35.0))
	var na := float(sp.get("night_at", -60.0))
	var nl := float(sp.get("night_leave", -35.0))
	var changes: Array = []
	wolf.form_changed.connect(func(a, b): changes.append([a, b]))
	m.sfx.clear_log()
	var puffs0 := _puffs()
	wolf.set_spirit(fa - 0.1)
	check(str(wolf.form) == "grey" and wolf.lean_text() == "leans light", "%.1f: still the Grey Elder, leaning light" % (fa - 0.1))
	w().flash = 0   # (a hit's flash from an earlier section: the suite does not run _process)
	wolf.set_spirit(fa)
	check(str(wolf.form) == "frost" and str(w().get("look", "")) == str(forms.frost.sprite), "%.0f: the Frost Warden (%s)" % [fa, w().get("look", "")])
	check(changes.size() == 1 and changes[0] == ["grey", "frost"], "form_changed once (%s)" % str(changes))
	check(m.sfx.count("howl") == 1 and _puffs() == puffs0 + 1, "with a howl and a dust puff (%d, %d)" % [m.sfx.count("howl"), _puffs() - puffs0])
	check(m.toolbar._status.text.contains("Frost Warden"), "and the news: '%s'" % m.toolbar._status.text)
	check(int(w().get("flash", 0)) == 0 and float(w().get("rank_flash", 0.0)) == 0.0, "nothing flashes (flash %s, rank_flash %s)" % [w().get("flash", 0), w().get("rank_flash", 0.0)])
	for f in 4:
		for tail in ["", "_w"]:
			var path := "res://assets/sprites/units/%s_%d%s.png" % [str(forms.frost.sprite), f, tail]
			check(ResourceLoader.exists(path), "the Frost Warden frame %s" % path.get_file())
			path = "res://assets/sprites/units/%s_%d%s.png" % [str(forms.night.sprite), f, tail]
			check(ResourceLoader.exists(path), "the Night Pelt frame %s" % path.get_file())
	check(m.army.sprite_of(w()) == str(forms.frost.sprite), "the army draws it with its form's sprite (%s)" % m.army.sprite_of(w()))
	m.den_panel.open(wolf, m.model.building_at(DEN))
	m.den_panel.refresh()
	check(m.den_panel.form_text() == "Frost Warden" and m.den_panel.lean_text() == "light", "the Den's panel: Frost Warden, light (%s, %s)" % [m.den_panel.form_text(), m.den_panel.lean_text()])
	wolf.set_spirit(fl + 5.0)
	check(str(wolf.form) == "frost" and wolf.lean_text() == "fading to grey", "%.0f: still the Frost Warden, fading to grey" % (fl + 5.0))
	wolf.set_spirit(fl + 0.1)
	check(str(wolf.form) == "frost", "%.1f: still the Frost Warden" % (fl + 0.1))
	wolf.set_spirit(fl)
	check(str(wolf.form) == "grey" and not w().has("look") and m.army.sprite_of(w()) == "wolf", "%.0f: back to the Grey Elder (its own sprite)" % fl)
	check(m.sfx.count("howl") == 2 and changes.size() == 2, "with a howl again")
	wolf.set_spirit(na + 0.1)
	check(str(wolf.form) == "grey" and wolf.lean_text() == "leans dark", "%.1f: the Grey Elder, leaning dark" % (na + 0.1))
	wolf.set_spirit(na)
	check(str(wolf.form) == "night" and str(w().get("look", "")) == str(forms.night.sprite), "%.0f: the Night Pelt (%s)" % [na, w().get("look", "")])
	m.den_panel.refresh()
	check(m.den_panel.form_text() == "Night Pelt" and m.den_panel.lean_text() == "dark", "the panel: Night Pelt, dark")
	wolf.set_spirit(nl - 0.1)
	check(str(wolf.form) == "night", "%.1f: still the Night Pelt" % (nl - 0.1))
	wolf.set_spirit(nl)
	check(str(wolf.form) == "grey", "%.0f: back to grey" % nl)
	wolf.set_spirit(fa + 10.0)
	wolf.set_spirit(na - 10.0)
	check(str(wolf.form) == "night" and changes.back() == ["grey", "night"], "from light straight to dark: by way of grey (%s)" % str(changes.slice(-2)))
	wolf.set_spirit(1000.0)
	check(is_equal_approx(float(wolf.spirit), float(sp.get("max", 100.0))) and str(wolf.form) == "frost", "the spirit stops at +%.0f" % float(sp.get("max", 100.0)))
	m.den_panel.close()
	# Drift: toward 0 while the wolf is about, never past it.
	u = _home()
	for start in [20.0, -20.0, 0.5]:
		wolf.set_spirit(start)
		advance(60.0)
		var to := signf(start) * maxf(0.0, absf(start) - float(sp.get("drift_per_minute", 1.0)))
		check(absf(float(wolf.spirit) - to) < 0.05, "a minute of nothing: %+.1f -> %+.2f (want %+.2f)" % [start, wolf.spirit, to])
	# The form outlives a death.
	wolf.set_spirit(fa + 5.0)
	m.army.damage(w(), 9999)
	wolf.respawn_left = 0.1
	advance(1.0)
	check(not w().is_empty() and str(w().get("look", "")) == str(forms.frost.sprite), "killed as a Frost Warden, it comes back as one")
	advance(60.0, func(): return str(w().get("wtask", "")) != "arrive")
	wolf.set_spirit(0.0)
	for r in ["stone", "wood"]:
		m.economy.resources.caps.erase(r)
		m.economy.resources.stock[r] = 5000.0


## Food a second Farm `id` makes now (its buffer filled for 1 s from empty).
func _farm_rate(id: int) -> float:
	m.economy.buffers[id] = 0.0
	m.economy._fill_buffers(1.0)
	return m.economy.buffer_of(id)


func _puffs() -> int:
	return m.town.impacts.effects.filter(func(e): return str(e.get("name", "")) == "puff").size()


# --- 6d. the perks and the powers -------------------------------------------------------

func _test_perks_and_powers() -> void:
	print("perks and powers: Frost carries more, works faster, waters a Farm; Night bites harder, steals life, Dread hurts only foes")
	var forms: Dictionary = wolf.cfg.forms
	var frost: Dictionary = forms.frost
	var night: Dictionary = forms.night
	var sp: Dictionary = wolf.cfg.spirit
	var res: ResourceManager = m.economy.resources
	var u := _home()
	# Grey: no perk.
	wolf.set_spirit(0.0)
	check(wolf.haul_load() == int(wolf.cfg.haul.load) and is_equal_approx(wolf.work_seconds(), float(wolf.cfg.haul.work_seconds)), "Grey Elder: load %d, %.1f s at a rock" % [wolf.haul_load(), wolf.work_seconds()])
	# Frost: 25% more a trip, 25% faster at the rock.
	wolf.set_spirit(float(sp.frost_at))
	check(wolf.haul_load() == roundi(float(wolf.cfg.haul.load) * float(frost.load_mult)), "Frost Warden: a haul load of %d" % wolf.haul_load())
	check(is_equal_approx(wolf.work_seconds(), float(wolf.cfg.haul.work_seconds) / float(frost.work_speed)), "and %.1f s at a rock" % wolf.work_seconds())
	res.stock["stone"] = 0.0
	res.stock["wood"] = 5000.0
	wolf.set_job("gather")
	var d0 := int(wolf.delivered.get("stone", 0))
	var work := [0.0]
	advance(120.0, func():
		if str(w().get("wtask", "")) == "gather":
			work[0] = maxf(work[0], float(w().wt))
		return int(wolf.delivered.get("stone", 0)) > d0)
	check(int(wolf.delivered.get("stone", 0)) - d0 == wolf.haul_load(), "it brings %d Stone in one trip" % (int(wolf.delivered.get("stone", 0)) - d0))
	check(absf(work[0] - wolf.work_seconds()) < 0.15, "after %.1f s at the rock" % work[0])
	# Watering: a dry Farm near the Den gets a visit after a delivery, and makes 25% more.
	var farm_at := DEN + Vector2i(-6, 4)
	check(m.economy.try_place(m.catalog.get_type("farm"), farm_at) == "", "a Farm %d tiles from the Den" % 6)
	var farm: int = m.model.building_at(farm_at)
	m.economy.jobs.pool = 30
	m.economy.jobs.fill_all()
	m.economy.buffers[farm] = 0.0
	m.economy._fill_buffers(1.0)
	var dry: float = m.economy.buffer_of(farm)
	check(dry > 0.0, "(the Farm works: %.3f Food a second)" % dry)
	res.stock["stone"] = 0.0
	var seen := tasks_for(150.0, func(): return wolf.watered.has(farm))
	check(seen.has("water") and wolf.watered.has(farm), "after a delivery it goes and waters the Farm (%s)" % str(seen.keys()))
	check(absf(float(wolf.watered.get(farm, 0.0)) - float(frost.water.seconds)) < 0.5, "for %.0f s" % float(frost.water.seconds))
	check(float(wolf.pushed.get("water", 0.0)) > 0.0, "watering counts light")
	check(wolf.get("fx") != null and wolf.fx.busy(), "drops on the Farm while it lasts (wolf_fx.gd)")
	var wet := _farm_rate(farm)
	var keep: float = m.economy.boost.get(farm, 1.0)
	m.economy.boost.erase(farm)   # (the same Farm unwatered, this very moment: its workers and mood move with time)
	dry = _farm_rate(farm)
	m.economy.boost[farm] = keep
	check(dry > 0.0 and absf(wet - dry * (1.0 + float(frost.water.boost))) < 0.0001, "the watered Farm makes %.0f%% more Food (%.3f -> %.3f a second)" % [float(frost.water.boost) * 100.0, dry, wet])
	var waters := [0]
	var last := [""]
	advance(60.0, func():
		var t := str(w().get("wtask", ""))
		if t == "water" and last[0] != "water":
			waters[0] += 1
		last[0] = t
		return false)
	check(waters[0] == 0, "a wet Farm is not watered again (%d visits)" % waters[0])
	wolf.set_job("free")
	wolf.set_spirit(0.0)
	advance(float(frost.water.seconds))
	check(not wolf.watered.has(farm) and not m.economy.boost.has(farm), "%.0f s later it is dry again" % float(frost.water.seconds))
	check(m.economy.try_remove(farm_at) == "", "(the Farm removed)")
	res.stock["stone"] = 5000.0
	# Night: harder bites, life steal.
	clear_enemies()
	u = _home()
	wolf.set_spirit(float(sp.night_at))
	var bite := int(m.army.def_of(u).damage)
	var lvb := float(wolf.level_cfg().get("damage_mult", 1.0))
	var lvs := float(wolf.level_cfg().get("life_steal", 0.0))
	check(m.army.damage_of(w()) == roundi(bite * float(night.damage_mult) * lvb), "Night Pelt bites for %d (Grey %d)" % [m.army.damage_of(w()), roundi(bite * lvb)])
	u.hp = 10
	var orc: Dictionary = m.army.spawn("orc", DEN + Vector2i(-2, 2))
	orc.stun = 9999.0
	var ohp := int(orc.hp)
	var dead := advance(20.0, func(): return not m.army.is_alive(orc.uid))
	var stolen := floori(float(ohp) * (float(night.life_steal) + lvs) + 0.0001)
	check(dead and int(w().hp) == 10 + stolen, "an orc of %d HP bitten to death heals it %d (%d -> %d)" % [ohp, stolen, 10, int(w().hp)])
	# Dread: two foes close by, a Shieldman too; the wolf stunned so only Dread hurts.
	clear_enemies()
	u = _home()
	u.stun = 9999.0
	u.hp = 10
	var z1: Dictionary = m.army.spawn("zombie", DEN + Vector2i(-2, 2))
	var z2: Dictionary = m.army.spawn("zombie", DEN + Vector2i(-1, 3))
	var man: Dictionary = m.army.spawn("melee", DEN + Vector2i(0, 3))
	for o in [z1, z2, man]:
		o.stun = 9999.0
	var dr: Dictionary = night.dread
	var started := advance(2.0, func(): return float(wolf.dread_left) > 0.0)
	check(started, "two foes within %.1f tiles: Dread" % float(dr.reach))
	var fx = wolf.get("fx")
	check(fx != null and fx.get_parent() == m.army and fx.show_behind_parent, "its motes are drawn under the units (wolf_fx.gd)")
	if fx != null:
		check(not WolfFxScript.on() and not fx.is_processing(), "and are off in -s scripts")
		check(fx.busy(), "busy while Dread lasts")
		var c0: float = fx.clock
		fx._process(0.5)
		check(is_equal_approx(fx.clock, c0), "frozen while army.animate is false")
	var t0 := float(m.army.time)
	advance(float(dr.seconds) + 0.5, func():
		w().last_combat = m.army.time   # (no rest healing: this part counts the life steal)
		return false)
	var each := int(dr.damage) * roundi(float(dr.seconds) / float(dr.every))
	check(int(z1.max_hp) - int(z1.hp) == each and int(z2.max_hp) - int(z2.hp) == each, "each foe took %d in %.0f s (%d, %d)" % [each, float(dr.seconds), int(z1.max_hp) - int(z1.hp), int(z2.max_hp) - int(z2.hp)])
	check(int(man.hp) == int(man.max_hp), "the Shieldman beside it: untouched")
	check(int(w().hp) == 10 + floori(2.0 * each * (float(night.life_steal) + lvs) + 0.0001), "life steal works on Dread too (%d HP)" % int(w().hp))
	check(float(wolf.dread_left) <= 0.0 and absf(float(wolf.dread_cd) - (float(dr.cooldown) - (float(m.army.time) - t0))) < 0.6, "then a %.0f s cooldown (%.1f left)" % [float(dr.cooldown), float(wolf.dread_cd)])
	var hp1 := int(z1.hp)
	advance(10.0)
	check(int(z1.hp) == hp1, "no second Dread on the cooldown")
	# Grey again: no perk, no power.
	wolf.set_spirit(0.0)
	check(m.army.damage_of(w()) == roundi(bite * lvb) and wolf.haul_load() == int(wolf.cfg.haul.load), "Grey again: bite %d, load %d" % [m.army.damage_of(w()), wolf.haul_load()])
	advance(float(dr.cooldown))
	check(int(z1.hp) == hp1 and float(wolf.dread_left) <= 0.0, "and no Dread")
	u.stun = 0.0
	m.army.remove_unit(man)
	clear_enemies()
	_home()
	wolf.set_job("free")


# --- 7. saving -----------------------------------------------------------------------

func _test_save() -> void:
	print("save: the wolf, its HP and place; a dead wolf's wait")
	var u := put_wolf(DEN + Vector2i(-2, 3))
	u.hp = 50
	var tile: Vector2i = m.army.tile_of(u)
	var state: Dictionary = m.collect_state()
	check(SaveGame.write(FILE, state) == "", "written")
	var read := SaveGame.read(FILE)
	check(read.ok and int(read.version) == SaveGame.VERSION and SaveGame.VERSION >= 18, "reads back as version %d (18: the wolf, 19: its job and form)" % int(read.get("version", 0)))
	var m2: Node = await glacier_main()
	m2.set_process(false)
	m2.army.animate = false
	m2.apply_save(read.state)
	var w2: Dictionary = m2.town.wolf.unit()
	check(not w2.is_empty() and m2.army.units.filter(func(x): return x.has("wolf")).size() == 1, "one wolf after the load")
	if not w2.is_empty():
		check(int(w2.hp) == 50 and m2.army.tile_of(w2) == tile, "with 50 HP on %s (%d on %s)" % [tile, int(w2.hp), m2.army.tile_of(w2)])
	check(m2.army.soldier_count() == 0, "and no soldier")
	m2.town.tick(DT)
	m2.army.step(DT)
	check(m2.army.units.filter(func(x): return x.has("wolf")).size() == 1, "the loaded Den calls no second wolf")
	m2.queue_free()
	await frames(2)
	# Saved while dead, 40 s before its return.
	m.army.damage(w(), 9999)
	advance(float(wolf.cfg.respawn_seconds) - 40.0)
	state = m.collect_state()
	SaveGame.write(FILE, state)
	read = SaveGame.read(FILE)
	m2 = await glacier_main()
	m2.set_process(false)
	m2.army.animate = false
	m2.apply_save(read.state)
	check(m2.town.wolf.unit().is_empty() and absf(float(m2.town.wolf.respawn_left) - 40.0) < 0.2,
		"saved dead: loads with 40 s to wait (%.1f)" % float(m2.town.wolf.respawn_left))
	m2.queue_free()
	await frames(2)
	# A save without the "wolf" block (the version 17 layout), into a town of its own.
	var old: Dictionary = read.state.duplicate(true)
	old.erase("wolf")
	var m3: Node = await glacier_main()
	m3.set_process(false)
	m3.army.animate = false
	m3.apply_save(old)
	check(m3.town.wolf.unit().is_empty() and float(m3.town.wolf.respawn_left) == 0.0, "a save without the key loads (no wolf, no wait)")
	m3.town.tick(DT)
	check(not m3.town.wolf.unit().is_empty() and str(m3.town.wolf.unit().get("wtask", "")) == "arrive", "and its Den calls the wolf")
	m3.queue_free()
	await frames(2)
	advance(41.0)
	advance(60.0, func(): return str(w().get("wtask", "")) != "arrive")


# --- 7b. save version 19: the job, the spirit, the form and the powers -------------------

func _test_save_v19() -> void:
	print("save version 19: job, spirit, form, power timers and watered Farms; a version 18 save loads as a Grey Elder on Free")
	check(SaveGame.VERSION == 23, "save version is 23 (19: the wolf's job, spirit, form and powers; 20 its orders; 21 its levels; 22 the weather's game_time, 23 the ruins)")
	var u := _home()
	var farm_at := DEN + Vector2i(-6, 4)
	check(m.economy.try_place(m.catalog.get_type("farm"), farm_at) == "", "(a Farm)")
	var farm: int = m.model.building_at(farm_at)
	wolf.set_job("hunt")
	wolf.water(farm)
	wolf.watered[farm] = 30.0
	wolf.set_spirit(-72.5)   # (after the watering, which pushes it light)
	wolf.raise_cd = 40.0
	wolf.dread_cd = 12.5
	wolf.dread_left = 3.0
	wolf.dread_tick = 0.4
	wolf.dread_n = 3
	wolf.steal = 0.75
	wolf.wrecked = 4
	wolf.raises = 2
	wolf.dreads = 5
	wolf.pushed = {"kill": -6.0, "haul_per_unit": 3.5}
	var form_at: float = wolf.form_at
	var state: Dictionary = m.collect_state()
	check(SaveGame.write(FILE, state) == "", "written")
	var read := SaveGame.read(FILE)
	check(read.ok and int(read.version) == 23, "reads back as version 23 (%d)" % int(read.get("version", 0)))
	var m2: Node = await glacier_main()
	m2.set_process(false)
	m2.army.animate = false
	m2.apply_save(read.state)
	var w2 = m2.town.wolf
	var u2: Dictionary = w2.unit()
	check(str(w2.job) == "hunt", "the job: Hunt (%s)" % w2.job)
	check(is_equal_approx(float(w2.spirit), -72.5) and str(w2.form) == "night", "the spirit %.1f and the form: Night Pelt (%s)" % [float(w2.spirit), w2.form])
	check(not u2.is_empty() and str(u2.get("look", "")) == "wolf_night" \
		and is_equal_approx(float(u2.get("dmg_mult", 1.0)), float(wolf.cfg.forms.night.damage_mult) * float(w2.level_cfg().get("damage_mult", 1.0))), "drawn and biting as one")
	check(is_equal_approx(float(w2.raise_cd), 40.0) and is_equal_approx(float(w2.dread_cd), 12.5), "the cooldowns: Raise %.1f s, Dread %.1f s" % [float(w2.raise_cd), float(w2.dread_cd)])
	check(is_equal_approx(float(w2.dread_left), 3.0) and is_equal_approx(float(w2.dread_tick), 0.4) and int(w2.dread_n) == 3, "the Dread in progress: %.1f s, %d pulses" % [float(w2.dread_left), int(w2.dread_n)])
	check(is_equal_approx(float(w2.steal), 0.75), "life steal's part of an HP")
	check(w2.watered.has(farm) and is_equal_approx(float(w2.watered[farm]), 30.0), "the watered Farm, 30 s to go (%s)" % str(w2.watered))
	check(is_equal_approx(float(m2.economy.boost.get(farm, 1.0)), 1.0 + float(wolf.cfg.forms.frost.water.boost)), "and its boost in the economy")
	check(int(w2.wrecked) == 4 and int(w2.raises) == 2 and int(w2.dreads) == 5 and is_equal_approx(float(w2.pushed.get("kill", 0.0)), -6.0), "the tallies")
	check(is_equal_approx(float(w2.form_at), form_at), "when it took its form")
	# A version 18 save: none of it; the wolf loads a Grey Elder, spirit 0, on Free.
	var old: Dictionary = read.state.duplicate(true)
	for k in old.wolf.keys():
		if not ["respawn", "dig", "kills", "deaths", "delivered"].has(k):
			old.wolf.erase(k)
	for x in old.army.units:
		if x.has("wolf"):
			x.erase("look")
			x.erase("dmg_mult")
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	f.store_string(JSON.stringify({"game": "Corner Kingdoms", "version": 18, "saved_at": "2026-12-13 12:00:00", "state": JSON.from_native(old)}, "", true, true))
	f.close()
	var r18 := SaveGame.read(FILE)
	check(r18.ok and int(r18.version) == 18, "a version 18 file reads (%s)" % r18.get("error", ""))
	var m3: Node = await glacier_main()
	m3.set_process(false)
	m3.army.animate = false
	m3.apply_save(r18.state)
	var w3 = m3.town.wolf
	check(str(w3.form) == "grey" and is_equal_approx(float(w3.spirit), 0.0) and str(w3.job) == "free", "it loads a Grey Elder, spirit 0, job Free (%s, %.1f, %s)" % [w3.form, float(w3.spirit), w3.job])
	check(not w3.unit().is_empty() and not w3.unit().has("look") and m3.army.sprite_of(w3.unit()) == "wolf", "with the Grey Elder's sprite")
	check(float(w3.raise_cd) == 0.0 and float(w3.dread_cd) == 0.0 and float(w3.dread_left) == 0.0 and w3.watered.is_empty() and m3.economy.boost.is_empty(), "no power timers, nothing watered")
	m2.queue_free()
	m3.queue_free()
	await frames(2)
	wolf.set_job("free")
	wolf.set_spirit(0.0)
	wolf.raise_cd = 0.0
	wolf.dread_cd = 0.0
	wolf.dread_left = 0.0
	wolf.dread_n = 0
	check(m.economy.try_remove(farm_at) == "", "(the Farm removed)")


# --- 8. wood, with trees on ------------------------------------------------------------

func _test_haul_wood() -> void:
	print("haul: a tree fells in one go and its full Wood comes in (Jamie, 2026-12-14)")
	TreesScript.forced = 1
	m = await fresh()
	check(m.town.trees != null, "(trees on)")
	if m.town.trees == null:
		return
	m.town.trees.clear()
	var tree := DEN + Vector2i(6, -3)
	check(m.town.trees.add_tree(tree), "one grown tree at %s" % tree)
	check(wolf.dig_den(DEN), "the Den")
	m.economy.resources.stock["wood"] = 0.0
	m.economy.resources.stock["stone"] = 5000.0
	var got := advance(200.0, func(): return float(m.economy.resources.stock["wood"]) > 0.0)
	var per_tree: float = wolf.tree_wood()
	check(got and is_equal_approx(float(m.economy.resources.stock["wood"]), per_tree),
		"a whole tree's Wood arrives (%.2f = the Woodcutters' %.2f)" % [float(m.economy.resources.stock["wood"]), per_tree])
	var t: Dictionary = m.town.trees.tree_at(tree)
	check(t.is_empty(), "the whole tree is gone at once (no three chops)")
	m.queue_free()
	await frames(2)
	TreesScript.forced = -1


# --- 9. the plain game -------------------------------------------------------------------

func _test_base_mode() -> void:
	print("the plain game (no village): the Den calls the wolf too")
	Village.forced = 0
	m = await fresh()
	check(wolf.dig_den(DEN), "the Den")
	advance(DT)
	check(not w().is_empty(), "a wolf comes")
	m.queue_free()
	await frames(2)
	Village.forced = 1
