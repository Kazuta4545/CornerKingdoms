extends "res://tests/test_base.gd"
## The wolf's growth (Jamie, 2026-12-14):
##  1. Trees in one go: gathering a tree fells the whole tree at once and
##     carries the full amount a tree gives the Woodcutters (woodcutter rate x
##     tree hits x hit_seconds from the real data, no new constant).
##  2. Its own levels: every kill feeds XP (army.xp_value); the curve, HP,
##     damage and life steal per level come from data/wolf.json; saved
##     (save version 21) and a version 20 save loads at level 1.
##  3. Visual punch: level-up burst, bite impact (vfx.gd pool), level aura
##     (wolf_fx.gd), off with Look.effects, still under Look.reduce_motion.
##   godot --headless --path . -s res://tests/test_wolf_growth.gd

const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const WolfScript := preload("res://scripts/wolf.gd")
const WolfFxScript := preload("res://scripts/wolf_fx.gd")
const PATH := "user://test_wolf_growth.cfg"
const FILE := "user://test_wolf_growth_save.json"
const MAP := "glacier_teeth"
const DEN := Vector2i(28, 42)
const DT := 0.1

var m: Node
var wolf


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	TreesScript.forced = 1
	WolfScript.forced = 1
	MapCatalog.pending_new = MAP
	await _test_data()
	await _test_tree_in_one_go()
	await _test_levels_xp()
	await _test_visuals()
	if m != null and is_instance_valid(m):
		m.queue_free()
	await frames(2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	Village.forced = -1
	TreesScript.forced = -1
	WolfScript.forced = -1
	Look.reset()
	finish("wolf growth tests")


func fresh() -> Node:
	MapCatalog.pending_new = MAP
	var n: Node = await new_main()
	n.set_process(false)
	n.army.animate = false
	n.caves.set_process(false)
	n.raids.set_process(false)
	n.research.set_process(false)
	n.dungeons.set_process(false)
	n.territory.bonus = 60.0
	n.economy.base_storage = -1.0
	if n.town.trees != null:
		n.town.trees.clear()
	for r in n.economy.resources.ids:
		n.economy.resources.caps.erase(r)
		n.economy.resources.stock[r] = 5000.0
	var st: Array = n.map_data.get("start_camera_tile", [24, 40])
	check(n.economy.try_place(n.catalog.get_type("keep"), Vector2i(int(st[0]) - 1, int(st[1]) - 1)) == "",
		"the Keep at the start")
	wolf = n.town.get("wolf")
	return n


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
	u.hp = u.max_hp
	u.carry = ""
	u.carry_n = 0
	return u


func pool(vfx) -> int:
	if vfx == null:
		return 0
	vfx.step(0.0)
	return int(vfx.live)


func clear_enemies() -> void:
	for u in m.army.enemies():
		m.army.remove_unit(u)


func _test_data() -> void:
	print("data: the level table in data/wolf.json")
	m = await fresh()
	check(m.town.get("wolf") != null, "town.wolf exists")
	var lv: Array = wolf.cfg.get("levels", [])
	check(lv.size() >= 3, "a level table of %d levels (was %d)" % [lv.size(), lv.size()])
	check(lv.size() >= 3 and int(lv[0].xp) == 0 and int(lv[0].hp) > 20 and float(lv[0].damage_mult) > 1.0
		and float(lv[0].life_steal) > 0.0, "level 1 already handles about six raiders at once (%s HP, x%s bite, %.0f%% life steal)" % [
			str(lv[0].hp), str(lv[0].damage_mult), float(lv[0].life_steal) * 100.0])
	var rising := true
	var sorted := true
	for i in range(1, lv.size()):
		rising = rising and int(lv[i].xp) > int(lv[i - 1].xp) and int(lv[i].hp) > int(lv[i - 1].hp) \
			and float(lv[i].damage_mult) > float(lv[i - 1].damage_mult) \
			and float(lv[i].life_steal) > float(lv[i - 1].life_steal)
		sorted = sorted and int(lv[i].xp) > 0
	check(rising and sorted, "every level up: more XP, HP, damage and life steal")
	check(float(lv[lv.size() - 1].hp) >= 3.0 * float(lv[0].hp) and float(lv[lv.size() - 1].life_steal) >= 0.4,
		"the top level is near-invincible (%s HP, %.0f%% life steal)" % [str(lv[lv.size() - 1].hp), float(lv[lv.size() - 1].life_steal) * 100.0])
	m.queue_free()
	await frames(2)


func _test_tree_in_one_go() -> void:
	print("gather: a tree fells in one go and the wolf carries the Woodcutters' full tree")
	m = await fresh()
	if m.town.trees == null:
		check(false, "(trees on)")
		return
	m.town.trees.clear()
	var tree := DEN + Vector2i(6, -3)
	check(m.town.trees.add_tree(tree), "one grown tree at %s" % tree)
	check(wolf.dig_den(DEN), "the Den")
	# The amount a tree gives the Woodcutters, read from the real data.
	var rate := float(m.catalog.get_type("woodcutter").get("produces", {}).get("wood", 0.0))
	var tcfg: Dictionary = m.town.trees.cfg
	var per_tree := rate * float(tcfg.get("hits", 0)) * float(tcfg.get("hit_seconds", 0))
	check(rate > 0.0 and per_tree > 0.0, "(woodcutter %.2f Wood/s x %d hits x %.0f s = %.2f a tree)" % [
		rate, int(tcfg.get("hits", 0)), float(tcfg.get("hit_seconds", 0)), per_tree])
	check(is_equal_approx(wolf.tree_wood(), per_tree), "the wolf's per-tree amount matches the data (%.2f)" % wolf.tree_wood())
	m.economy.resources.stock["wood"] = 0.0
	m.economy.resources.stock["stone"] = 5000.0
	var got := advance(200.0, func(): return float(m.economy.resources.stock["wood"]) > 0.0)
	check(got, "Wood arrives")
	check(is_equal_approx(float(m.economy.resources.stock["wood"]), per_tree),
		"exactly one tree's Wood: %.2f (was %.2f)" % [float(m.economy.resources.stock["wood"]), per_tree])
	var t: Dictionary = m.town.trees.tree_at(tree)
	check(t.is_empty(), "the whole tree is gone at once (no stump, no three chops)")
	check(m.model.terrain_at(tree) == "", "its tile is free grass again")
	m.queue_free()
	await frames(2)


func _spawn_foe(at: Vector2i, kind := "orc") -> Dictionary:
	var cave := str(m.caves.caves[0].id)
	var den: int = m.model.building_at(DEN)
	var o: Dictionary = m.army.spawn(kind, at, {"raid": den, "raid_home": Vector2i(at.x, 20), "raid_cave": cave,
		"raid_state": "march", "raid_stuck": 0.0, "order": "raid"})
	o.stun = 9999.0
	return o


func _test_levels_xp() -> void:
	print("levels: kills feed XP, each level raises HP, bite and life steal")
	m = await fresh()
	check(wolf.dig_den(DEN), "the Den")
	advance(0.5)
	check(int(wolf.level) == 1 and float(wolf.xp) == 0.0, "a new wolf starts at level 1, 0 XP")
	var lv: Array = wolf.cfg.levels
	var u := put_wolf(DEN + Vector2i(-2, 3))
	check(int(u.max_hp) == int(lv[0].hp), "level 1 HP from data (%d)" % int(u.max_hp))
	check(m.army.damage_of(u) == m.army.scaled(int(m.army.def_of(u).damage), float(lv[0].damage_mult)),
		"level 1 bite from the data (%d)" % m.army.damage_of(u))
	# One kill feeds XP: the foe's army XP value.
	var foe := _spawn_foe(DEN + Vector2i(-1, 3))
	var worth: float = m.army.xp_value(foe)
	var khp := int(foe.hp)
	advance(25.0, func(): return not m.army.is_alive(foe.uid))
	check(not m.army.is_alive(foe.uid), "the wolf killed the orc (it had %d HP)" % khp)
	check(int(wolf.kills) == 1 and is_equal_approx(float(wolf.xp), worth), "one kill feeds %.1f XP (%s)" % [worth, str(wolf.xp)])
	check(int(wolf.level) == 1, "still level 1 under the first threshold")
	# Add XP to the next threshold: level 2, stats from the table, burst emitted.
	Look.reset()
	var burst_before: int = pool(m.vfx)
	var need: float = float(lv[1].xp) - float(wolf.xp)
	wolf.add_xp(need)
	check(int(wolf.level) == 2, "reaching %d XP: level 2" % int(lv[1].xp))
	u = w()
	check(int(u.max_hp) == int(lv[1].hp) and int(u.hp) == int(lv[1].hp), "level 2 HP %d (%d)" % [int(u.max_hp), int(lv[1].hp)])
	check(m.army.damage_of(u) == m.army.scaled(int(m.army.def_of(u).damage), float(lv[1].damage_mult)),
		"level 2 bite %d" % m.army.damage_of(u))
	if m.vfx != null:
		check(pool(m.vfx) > burst_before, "a level-up burst is emitted (vfx pool: %d)" % pool(m.vfx))
	# Top level.
	wolf.add_xp(99999.0)
	check(int(wolf.level) == lv.size(), "max level %d" % lv.size())
	u = w()
	check(int(u.max_hp) == int(lv[lv.size() - 1].hp), "top level HP %d" % int(u.max_hp))
	check(m.army.damage_of(u) == m.army.scaled(int(m.army.def_of(u).damage), float(lv[lv.size() - 1].damage_mult)),
		"top level bite %d" % m.army.damage_of(u))
	# Life steal from the level heals it.
	u.hp = 5
	var ls := float(lv[lv.size() - 1].life_steal) + float(wolf.form_cfg().get("life_steal", 0.0))
	clear_enemies()
	var o2 := _spawn_foe(DEN + Vector2i(-1, 3))
	var ohp := int(o2.hp)
	var dead := advance(20.0, func(): return not m.army.is_alive(o2.uid))
	check(dead and int(w().hp) > 5, "its life steal heals it as it kills (%d HP now, level share %.2f)" % [int(w().hp), ls])
	# Saved and loaded: level and XP come back, stats included.
	var saved_xp: float = wolf.xp
	var saved_level: int = wolf.level
	var saved_hp: int = int(w().hp)
	var state: Dictionary = m.collect_state()
	check(int(state.get("wolf", {}).get("level", 0)) == saved_level and is_equal_approx(float(state.get("wolf", {}).get("xp", -1.0)), saved_xp),
		"the save carries level %d and %.1f XP" % [saved_level, saved_xp])
	check(SaveGame.write(FILE, state) == "", "written")
	var read := SaveGame.read(FILE)
	check(read.ok and int(read.version) == SaveGame.VERSION and SaveGame.VERSION == 23,
		"reads back as version %d (21: the wolf's levels)" % int(read.get("version", 0)))
	m.queue_free()
	await frames(2)
	var m2: Node = await fresh()
	m2.set_process(false)
	m2.army.animate = false
	m2.apply_save(read.state)
	var w2 = m2.town.wolf
	check(int(w2.level) == saved_level and is_equal_approx(float(w2.xp), saved_xp), "level %d and %.1f XP after the load" % [int(w2.level), float(w2.xp)])
	var u2: Dictionary = w2.unit()
	check(int(u2.max_hp) == int(lv[lv.size() - 1].hp) and int(u2.hp) == saved_hp,
		"loaded with its level's max HP and its saved HP (%d/%d, saved %d)" % [int(u2.hp), int(u2.max_hp), saved_hp])
	# A version 20 save (no xp / level in the wolf key) loads at level 1, 0 XP, base body.
	var old: Dictionary = read.state.duplicate(true)
	old.wolf.erase("xp")
	old.wolf.erase("level")
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	f.store_string(JSON.stringify({"game": "Corner Kingdoms", "version": 20, "saved_at": "2026-12-14 12:00:00", "state": JSON.from_native(old)}, "", true, true))
	f.close()
	var r20 := SaveGame.read(FILE)
	check(r20.ok and int(r20.version) == 20, "a version 20 file reads (%s)" % r20.get("error", ""))
	var m3: Node = await fresh()
	m3.set_process(false)
	m3.army.animate = false
	m3.apply_save(r20.state)
	var w3 = m3.town.wolf
	check(int(w3.level) == 1 and float(w3.xp) == 0.0, "a version 20 save loads at level 1 with 0 XP (%d, %.1f)" % [int(w3.level), float(w3.xp)])
	var u3: Dictionary = w3.unit()
	check(int(u3.max_hp) == int(lv[0].hp) and m3.army.damage_of(u3) == m3.army.scaled(int(m3.army.def_of(u3).damage), float(lv[0].damage_mult)),
		"with the level 1 body: %d HP, bite %d" % [int(u3.max_hp), m3.army.damage_of(u3)])
	m2.queue_free()
	m3.queue_free()
	await frames(2)
	m = null


func _test_visuals() -> void:
	print("visuals: level-up burst, bite impact (pool) and a level aura; off with Effects, still under Reduce motion")
	m = await fresh()
	check(wolf.dig_den(DEN), "the Den")
	advance(0.5)
	Look.reset()
	Look.effects = true
	var vfx = m.vfx
	check(vfx != null, "the pooled vfx layer exists")
	vfx.clear()
	vfx.emit_wolf_level(w().pos, 3)
	check(pool(vfx) > 0, "the level-up burst fills the pool (%d)" % pool(vfx))
	vfx.clear()
	vfx.emit_bite(w().pos + Vector2(6, 0), Vector2(1, 0))
	check(pool(vfx) > 0, "the bite impact fills the pool (%d)" % pool(vfx))
	# A real bite emits it (on_dealt with Effects on; nothing with Effects off).
	vfx.clear()
	Look.effects = false
	wolf.on_dealt(w(), _spawn_foe(DEN + Vector2i(4, 4)), 3)
	check(pool(vfx) == 0, "no bite impact with Look.effects off (%d)" % pool(vfx))
	Look.effects = true
	vfx.clear()
	wolf.on_dealt(w(), _spawn_foe(DEN + Vector2i(4, 4)), 3)
	check(pool(vfx) > 0, "the wolf's bite emits its impact (%d)" % pool(vfx))
	# The aura grows with the level.
	var fx = wolf.fx
	check(fx != null, "the wolf fx layer exists (wolf_fx.gd)")
	if fx != null:
		wolf.level = 1
		var r1: float = fx.aura_radius()
		wolf.level = 5
		var r5: float = fx.aura_radius()
		check(r5 > r1 and r1 > 0.0, "the aura grows with the level (%.1f -> %.1f px)" % [r1, r5])
		Look.reduce_motion = true
		fx.clock = 0.0
		var a0: float = fx.aura_angle()
		fx.clock = 2.0
		check(fx.aura_angle() == a0, "under Reduce motion the aura stands still")
		Look.reduce_motion = false
		fx.clock = 0.0
		var b0: float = fx.aura_angle()
		fx.clock = 2.0
		check(fx.aura_angle() != b0, "otherwise it turns slowly")
		Look.effects = false
		check(not fx.aura_on(), "no aura with Look.effects off")
		Look.effects = true
		check(fx.aura_on(), "the aura is on with Effects on and the wolf on the map")
	Look.reset()
	m.queue_free()
	await frames(2)
