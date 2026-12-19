extends "res://tests/test_base.gd"
## Action effects (polish D2, scripts/vfx.gd): one pooled particle layer for the
## world. Run:
##   godot --headless --path . -s res://tests/test_vfx.gd
## Covers: the layer is one Node2D over a fixed pool; every event (melee hit,
## arrow hit, death, rank-up, a producer's harvest, a destroyed building, a
## cleared cave, a raid party arriving, a flying arrow) makes its particles;
## they fade and go back to the pool; the cap holds after 500 emits and the
## oldest slot is the one reused; the camera rect culls what is not on screen;
## Look.effects = false makes no particle at all (and no trail, no flash);
## screen shake follows settings.screen_shake AND Look.reduce_motion; and a
## save is not touched.

const VfxScript := preload("res://scripts/vfx.gd")

const KEEP_AT := Vector2i(22, 38)   ## the lower band: > 17 tiles from every cave

var main: Node


func new_main() -> Node:
	var m: Node = await super()
	m.army.animate = false          # tests drive army.step() / caves.tick()
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.vfx.set_process(false)        # the suite steps the effects itself
	return m


## A Keep to build around, money to burn, room for everyone; the clock is moved
## by hand.
func _prep(m: Node) -> void:
	m.set_process(false)
	m.territory.bonus = 60.0
	m.territory._dirty = true
	for r in m.economy.resources.ids:
		m.economy.resources.stock[r] = 5000.0
	m.economy.base_population = 200
	var why: String = m.economy.try_place(m.catalog.get_type("keep"), KEEP_AT)
	if why != "":
		print("  keep at %s: %s" % [KEEP_AT, why])


## A free spot of `size` near `near` (no building, no terrain, inside the land).
func spot(size: Vector2i, near := KEEP_AT + Vector2i(2, 3)) -> Vector2i:
	for ring in 24:
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				var at := near + Vector2i(dx, dy)
				if main.model.can_place(at, size) and inside_land(at, size):
					return at
	return Vector2i(-1, -1)


## Every tile of a `size` footprint at `at` is inside the player's land.
func inside_land(at: Vector2i, size: Vector2i) -> bool:
	for dy in size.y:
		for dx in size.x:
			if not main.territory.is_inside(at + Vector2i(dx, dy)):
				return false
	return true


## Place `type_id` on a free spot of its own size; returns its building id.
func place_free(type_id: String) -> int:
	var t: Dictionary = main.catalog.get_type(type_id)
	var sz = t.get("size", Vector2i(1, 1))
	var v: Vector2i = sz if sz is Vector2i else Vector2i(int(sz[0]), int(sz[1]))
	return place(type_id, spot(v))


## Place `type_id` on `at`; returns its building id (-1 on failure).
func place(type_id: String, at: Vector2i) -> int:
	var why: String = main.economy.try_place(main.catalog.get_type(type_id), at)
	if why != "":
		print("  place %s at %s: %s" % [type_id, at, why])
		return -1
	return main.model.building_at(at)


## A live particle of colour `col` (or of any colour when `col` is null).
func has_part(col) -> bool:
	return main.vfx.parts.any(func(p): return float(p.life) > 0.0 and (col == null or p.col == col))


func count_parts(col) -> int:
	return main.vfx.parts.filter(func(p): return float(p.life) > 0.0 and (col == null or p.col == col)).size()


func _initialize() -> void:
	SettingsStore.default_path = "user://test_vfx.cfg"
	main = await new_main()
	_prep(main)
	_test_pool(main)
	_test_cap(main)
	_test_cull(main)
	_test_arrow(main)
	_test_hit(main)
	_test_death(main)
	_test_debris(main)
	_test_harvest(main)
	_test_level(main)
	_test_raid_flash(main)
	_test_cave(main)
	_test_off(main)
	_test_shake(main)
	_test_save(main)
	main.queue_free()
	await frames(2)
	Look.reset()
	finish("vfx tests")


# --- The layer itself -------------------------------------------------------------

func _test_pool(m: Node) -> void:
	check(m.vfx != null and m.vfx is Node2D, "the world has one vfx layer (a Node2D)")
	check(m.vfx.parts.size() == VfxScript.MAX_PARTS, "the pool is the fixed %d slots" % VfxScript.MAX_PARTS)
	check(m.vfx.parts.size() <= 120, "the pool is at most 120 particles")
	check(m.vfx.live == 0, "a fresh layer holds no particle")
	check(m.vfx.drawn == 0 and m.vfx.visible_count() == 0, "a fresh layer draws nothing")
	check(m.vfx.get_parent() == m, "it lives in the world itself, not under a unit")
	# Four particles straight into the pool: counted, fading, then freed.
	m.vfx.clear()
	for i in 4:
		m.vfx._spawn(Vector2(300 + i, 400), Vector2(8, -4), 20.0, Vector2(2, 2), Color.WHITE, 0.3)
	m.vfx.step(0.0)
	check(m.vfx.live == 4, "4 particles in the pool are 4 live (got %d)" % m.vfx.live)
	var first: Dictionary = m.vfx.parts.filter(func(p): return float(p.life) > 0.0)[0]
	var a0: float = m.vfx.fade_of(first)
	m.vfx.step(0.1)
	var a1: float = m.vfx.fade_of(first)
	check(a1 < a0, "a particle fades as it ages (%.2f -> %.2f)" % [a0, a1])
	m.vfx.step(1.0)
	check(m.vfx.live == 0, "after its life it is freed back to the pool (live %d)" % m.vfx.live)
	check(m.vfx.parts.all(func(p): return float(p.life) <= 0.0), "and its slot is free again")


## 500 emits keep the pool at its cap, and the oldest particle is the one reused.
func _test_cap(m: Node) -> void:
	m.vfx.clear()
	for i in 500:
		m.vfx._spawn(Vector2(40 + i, 400), Vector2.ZERO, 0.0, Vector2(2, 2), Color.WHITE, 0.4)
	m.vfx.step(0.0)
	check(m.vfx.live == VfxScript.MAX_PARTS,
		"500 emits keep the pool at its cap (%d live, cap %d)" % [m.vfx.live, VfxScript.MAX_PARTS])
	var oldest_kept := true
	for p in m.vfx.parts:
		if float(p.life) > 0.0 and Vector2(p.pos).x < 40.0 + 500.0 - VfxScript.MAX_PARTS:
			oldest_kept = false
	check(oldest_kept, "the slots hold the newest particles (the oldest were reused)")
	m.vfx.clear()


## A particle off screen is aged but never drawn: the layer culls to the camera.
func _test_cull(m: Node) -> void:
	m.vfx.clear()
	var far: Vector2 = m.vfx.camera_rect().end + Vector2(600, 600)
	m.vfx._spawn(far, Vector2.ZERO, 0.0, Vector2(2, 2), Color.WHITE, 0.4)
	m.vfx.step(0.0)
	check(m.vfx.live == 1, "an off-screen particle is still live")
	check(m.vfx.visible_count() == 0, "an off-screen particle is not drawn (culled)")
	m.vfx.clear()
	m.vfx._spawn(m.vfx.camera_rect().get_center(), Vector2.ZERO, 0.0, Vector2(2, 2), Color.WHITE, 0.4)
	m.vfx.step(0.0)
	check(m.vfx.visible_count() == 1, "an on-screen particle is drawn")
	m.vfx.clear()


# --- The events -------------------------------------------------------------------

func _test_arrow(m: Node) -> void:
	var at: Vector2 = m.vfx.camera_rect().get_center()
	m.army.projectiles.append({"pos": at, "start": at, "target": 0, "aim": at,
		"dmg": 1, "speed": 110, "from": 0, "dir": Vector2.RIGHT, "sprite": "arrow"})
	check(m.vfx.trail_count() == 1, "a flying arrow gets 1 trail (got %d)" % m.vfx.trail_count())
	m.army.projectiles[-1].pos = m.vfx.camera_rect().end + Vector2(600, 600)
	check(m.vfx.trail_count() == 0, "an off-screen arrow's trail is culled")
	Look.effects = false
	m.army.projectiles[-1].pos = at
	check(m.vfx.trail_count() == 0, "Effects off: no arrow trail")
	Look.reset()
	m.army.projectiles.clear()


func _test_hit(m: Node) -> void:
	var a: Dictionary = m.army.spawn("melee", spot(Vector2i.ONE))
	var b: Dictionary = m.army.spawn("orc", spot(Vector2i.ONE, Vector2i(20, 46)))
	check(not a.is_empty() and not b.is_empty(), "a soldier and a raider stand")
	m.vfx.clear()
	# Through the army's own signal: vfx.gd listens to it (nothing else emits).
	# Dusk C-life D1: layered stack: 4 sparks at 0 s, 3 dust at 0.05 s (flat
	# ring), 3 falling debris at 0.1 s; only the 4 sparks show on frame 0.
	m.army.struck.emit(b, a, false, Vector2.RIGHT)
	m.vfx.step(0.0)
	check(m.vfx.live == 10, "an army melee hit layers 4 sparks + 3 dust + 3 debris (got %d)" % m.vfx.live)
	var sparks := 0
	var dust := 0
	var debris := 0
	for p in m.vfx.parts:
		if float(p.life) <= 0.0:
			continue
		if float(p.delay) <= 0.0:
			sparks += 1
		elif float(p.delay) < 0.08:
			dust += 1
		else:
			debris += 1
	check(sparks == 4 and dust == 3 and debris == 3,
		"the stack is layered: %d sparks, %d dust (0.05 s), %d debris (0.1 s)" % [sparks, dust, debris])
	check(m.vfx.visible_count() == 4, "frame 0 draws only the 4 sparks (%d)" % m.vfx.visible_count())
	var fast: Array = m.vfx.parts.filter(func(p): return float(p.life) > 0.0 and m.vfx.has_tail(p))
	check(fast.size() > 0, "speed-stretched sparks get a bold 1 px tail (%d)" % fast.size())
	m.vfx.step(0.06)
	check(m.vfx.visible_count() == 7, "0.06 s later the dust joins the stack (%d)" % m.vfx.visible_count())
	m.vfx.step(0.06)
	check(m.vfx.visible_count() == 10, "0.12 s later the falling debris joins (%d)" % m.vfx.visible_count())
	m.vfx.clear()
	m.army.struck.emit(b, a, true, Vector2.RIGHT)
	m.vfx.step(0.0)
	check(m.vfx.live == 2, "an arrow hit keeps its 2 dust pixels (got %d)" % m.vfx.live)
	m.vfx.clear()
	Look.effects = false
	m.vfx.emit_hit(m.vfx.camera_rect().get_center(), Vector2.RIGHT)
	m.vfx.step(0.0)
	check(m.vfx.live == 0, "Effects off: a hit makes no spark")
	Look.reset()
	m.army.kill(a)
	m.vfx.clear()
	m.army.kill(b)
	m.vfx.clear()


func _test_death(m: Node) -> void:
	var a: Dictionary = m.army.spawn("melee", spot(Vector2i.ONE))
	var b: Dictionary = m.army.spawn("orc", spot(Vector2i.ONE, Vector2i(20, 46)))
	m.vfx.clear()
	m.army.kill(a)
	m.vfx.step(0.0)
	check(m.vfx.live == 6, "a soldier's death makes 6 dust pixels (got %d)" % m.vfx.live)
	check(has_part(VfxScript.C_DUST), "a soldier's death puffs dust")
	m.vfx.clear()
	m.army.kill(b)
	m.vfx.step(0.0)
	check(count_parts(VfxScript.C_BLOOD) == 6, "an enemy's death puffs 6 dark-red pixels (got %d)" % count_parts(VfxScript.C_BLOOD))
	m.vfx.clear()


func _test_debris(m: Node) -> void:
	var at := spot(Vector2i.ONE)
	var id := place("house", at)
	check(id >= 0, "a house stands")
	check(m.building_hp.has_hp(id), "the house has HP")
	m.vfx.clear()
	check(m.building_hp.damage(id, 999), "the house is destroyed")
	m.vfx.step(0.0)
	check(m.vfx.live == 17, "a destroyed building makes 8 chunks + 8 dust + 1 wide ring (got %d)" % m.vfx.live)
	var chunks: Array = m.vfx.parts.filter(func(p): return float(p.life) > 0.0 and bool(p.chunk))
	check(chunks.size() == 8, "and 8 of them are debris chunks (got %d)" % chunks.size())
	check(chunks.all(func(p): return Vector2(p.box).y <= 4.0 and Vector2(p.box).y >= 2.0),
		"the chunks are 2-4 px, not a full tile")
	check(has_part(VfxScript.C_DUST), "a dust cloud rises from the footprint")
	var rings: Array = m.vfx.parts.filter(func(p): return float(p.life) > 0.0 and bool(p.get("ring", false)))
	check(rings.size() == 1, "a falling building adds a wide dust ring (%d)" % rings.size())
	m.vfx.clear()
	# Reduce motion: no dust ring and no falling debris layer.
	Look.reduce_motion = true
	m.vfx.emit_debris(Rect2(200, 400, 32, 32), "house")
	var reduced_rings: Array = m.vfx.parts.filter(func(p): return float(p.life) > 0.0 and bool(p.get("ring", false)))
	check(reduced_rings.is_empty(), "Reduce motion: no falling-building ring")
	m.vfx.emit_hit(Vector2(200, 400), Vector2.RIGHT)
	var reduced_debris: Array = m.vfx.parts.filter(func(p): return float(p.life) > 0.0 and float(p.get("delay", 0.0)) >= 0.1)
	check(reduced_debris.is_empty(), "Reduce motion: no debris layer on a hit")
	m.vfx.clear()
	Look.reset()
	Look.effects = false
	m.vfx.emit_debris(Rect2(200, 400, 32, 32), "house")
	check(m.vfx.live == 0, "Effects off: a falling building makes no debris")
	Look.reset()


func _test_harvest(m: Node) -> void:
	var at := spot(Vector2i.ONE)
	var id := place("farm", at)
	check(id >= 0, "a farm stands")
	check(m.economy.is_working(id), "the farm is working")
	m.vfx.clear()
	var made: int = m.vfx.harvest(VfxScript.HARVEST_EVERY)
	check(made == 2, "a working producer makes 2 grain chips (got %d)" % made)
	m.vfx.step(0.0)
	check(m.vfx.live == 2, "the chips are in the pool")
	check(has_part(VfxScript.C_FOOD), "a farm's chips are grain coloured")
	# The clock: nothing more before HARVEST_EVERY has passed again.
	m.vfx.clear()
	check(m.vfx.harvest(VfxScript.HARVEST_EVERY * 0.5) == 0, "the harvest clock waits its turn")
	# A quarry chips stone, a woodcutter chips wood.
	check(place_free("quarry") >= 0, "a quarry stands")
	m.vfx.clear()
	m.vfx.harvest(VfxScript.HARVEST_EVERY)
	m.vfx.step(0.0)
	check(has_part(VfxScript.C_STONE), "a quarry chips stone")
	var s_at := spot(Vector2i.ONE)
	while s_at != Vector2i(-1, -1) and place("storehouse", s_at) < 0:
		s_at = spot(Vector2i.ONE, s_at + Vector2i(1, 1))
	check(s_at != Vector2i(-1, -1), "a storehouse stands")
	var w_at := Vector2i(-1, -1)
	for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		if main.model.can_place(s_at + d, Vector2i.ONE) and inside_land(s_at + d, Vector2i.ONE):
			w_at = s_at + d
			break
	check(w_at != Vector2i(-1, -1) and place("woodcutter", w_at) >= 0, "a woodcutter touches the storehouse")
	m.vfx.clear()
	m.vfx.harvest(VfxScript.HARVEST_EVERY)
	m.vfx.step(0.0)
	check(has_part(VfxScript.C_WOOD), "a woodcutter chips wood")
	check(has_part(VfxScript.C_STONE) and has_part(VfxScript.C_FOOD),
		"every working producer puffs in the same pass")
	m.vfx.clear()
	Look.effects = false
	check(m.vfx.emit_harvest(at, "wood") == 0, "Effects off: no chips")
	check(m.vfx.harvest(VfxScript.HARVEST_EVERY) == 0, "Effects off: no harvest pass")
	Look.reset()
	check(m.economy.try_remove(at) == "", "the farm comes down")


func _test_level(m: Node) -> void:
	var tile := spot(Vector2i.ONE)
	check(tile != Vector2i(-1, -1), "a free tile for the soldier")
	var u: Dictionary = m.army.spawn("melee", tile)
	m.vfx.clear()
	m.army.add_xp(u, 25.0)           # Recruit -> Soldier (data/levels.json: 20)
	check(int(u.rank) >= 1, "the soldier ranked up")
	m.vfx.step(0.0)
	check(m.vfx.live == 10, "a rank-up makes a ring of 10 light pixels (got %d)" % m.vfx.live)
	m.vfx.clear()
	Look.effects = false
	var v: Dictionary = m.army.spawn("melee", tile)
	m.army.add_xp(v, 25.0)
	check(int(v.rank) >= 1 and m.vfx.live == 0, "Effects off: a rank-up makes no glow")
	Look.reset()
	m.army.kill(u)
	m.army.kill(v)
	m.vfx.clear()


func _test_raid_flash(m: Node) -> void:
	var mm: Control = m.hud.minimap
	mm.raid_flash = 0.0
	# Through raids.gd's own signal; the raiders carry the side they came from.
	m.raids.raid_started.emit({}, [{"raid_side": 0}, {"raid_side": 2}])
	check(mm.raid_flash > 0.0, "a raid party arriving flashes the minimap edge")
	check(mm.raid_sides == [0, 2], "the flash is on the sides the party came from (got %s)" % str(mm.raid_sides))
	check(mm.raid_flash <= mm.RAID_FLASH, "the flash is brief (%.2f s)" % mm.RAID_FLASH)
	mm.raid_sides = []
	for i in 4:
		mm._process(0.5)
	check(mm.raid_flash == 0.0, "the flash runs out on its own")
	Look.effects = false
	mm.flash_raid([1])
	check(mm.raid_flash == 0.0, "Effects off: no minimap raid flash")
	Look.reset()


func _test_cave(m: Node) -> void:
	var cave: Dictionary = m.caves.caves[0]
	m.vfx.clear()
	clear_cave(m, str(cave.id))
	m.vfx.step(0.0)
	check(bool(cave.cleared), "the cave is cleared")
	var gold: Array = m.vfx.parts.filter(func(p): return float(p.life) > 0.0 and (p.col == VfxScript.C_GOLD or p.col == VfxScript.C_SPARK))
	check(gold.size() == 16, "a cleared cave bursts 16 gold sparks (got %d)" % gold.size())
	var c: Vector2 = Vector2(cave.center) * 16.0
	check(gold.all(func(p): return Vector2(p.pos).distance_to(c + Vector2(0, -6)) < 4.0),
		"the burst starts at the cave")
	m.vfx.clear()
	Look.effects = false
	m.vfx.emit_cave_burst(m.vfx.camera_rect().get_center())
	check(m.vfx.live == 0, "Effects off: no cave burst")
	Look.reset()


# --- The switch, all at once --------------------------------------------------------

func _test_off(m: Node) -> void:
	Look.effects = false
	m.vfx.clear()
	var at: Vector2 = m.vfx.camera_rect().get_center()
	m.vfx.emit_hit(at, Vector2.RIGHT)
	m.vfx.emit_death(at, "enemy")
	m.vfx.emit_debris(Rect2(at.x, at.y, 32, 32), "house")
	m.vfx.emit_cave_burst(at)
	check(m.vfx.emit_harvest(at, "wood") == 0, "Effects off: no chips at all")
	check(m.vfx.harvest(VfxScript.HARVEST_EVERY) == 0, "Effects off: no harvest pass")
	m.vfx.step(0.0)
	check(m.vfx.live == 0, "Effects off: no particle is made at all")
	check(m.vfx.visible_count() == 0, "Effects off: nothing is drawn")
	m.army.projectiles.append({"pos": at, "dir": Vector2.RIGHT, "sprite": "arrow"})
	check(m.vfx.trail_count() == 0, "Effects off: no arrow trail")
	m.army.projectiles.clear()
	m.hud.minimap.raid_flash = 0.0
	m.hud.minimap.flash_raid([1])
	check(m.hud.minimap.raid_flash == 0.0, "Effects off: no minimap raid flash")
	check(m.impacts != null, "the sounds layer (impacts.gd) stays")
	Look.reset()


# --- Screen shake -------------------------------------------------------------------

func _test_shake(m: Node) -> void:
	m.army.animate = true           # impacts only shakes while the world animates
	m.settings.screen_shake = true
	m.camera.offset = Vector2.ZERO
	m.impacts.shake(0.2)
	check(m.camera.offset != Vector2.ZERO, "a shake moves the camera 1 px")
	m.impacts.step(1.0)
	m.camera.offset = Vector2.ZERO
	# Dusk C-life D2: the trauma decay (t^2 * 3 px, drains steadily).
	m.impacts.add_trauma(0.25)
	check(m.camera.offset != Vector2.ZERO and absf(m.camera.offset.x) <= 1.0 and absf(m.camera.offset.y) <= 1.0,
		"a small hit is a single 1 px nudge (%s)" % str(m.camera.offset))
	m.impacts.step(0.6)
	check(m.camera.offset == Vector2.ZERO, "its trauma drains out cleanly")
	m.impacts.add_trauma(1.0)
	check(maxf(absf(m.camera.offset.x), absf(m.camera.offset.y)) <= 3.0,
		"full trauma stays within 3 px (%s)" % str(m.camera.offset))
	m.impacts.step(1.0)
	Look.reduce_motion = true
	m.impacts.add_trauma(1.0)
	check(m.camera.offset == Vector2.ZERO, "Reduce motion: no trauma shake")
	Look.reduce_motion = false
	m.settings.screen_shake = false
	m.impacts.shake(0.2)
	check(m.camera.offset == Vector2.ZERO, "Screen shake off: no screen shake")
	m.settings.screen_shake = true
	m.camera.offset = Vector2.ZERO
	m.army.animate = false
	Look.reset()


# --- The save -----------------------------------------------------------------------

func _test_save(m: Node) -> void:
	var before := JSON.stringify(m.collect_state())
	var at: Vector2 = m.vfx.camera_rect().get_center()
	for i in 20:
		m.vfx.emit_hit(at, Vector2.RIGHT)
		m.vfx.emit_death(at, "enemy")
	m.vfx.step(0.05)
	var after := JSON.stringify(m.collect_state())
	check(before == after, "effects change nothing in the save")
	var st: Dictionary = m.collect_state()
	check(not st.has("vfx") and not st.has("effects") and not st.has("particles"),
		"the save has no effects key")
	m.vfx.clear()
