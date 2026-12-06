extends "res://tests/test_base.gd"
## An archer standing on the wall HOLDS the wall: it shoots what is in range and
## never steps off on its own to chase, auto-defend, or follow a target out of
## range. The player can still order it down (a move order, or an attack order
## on something out of range). Melee units and archers on the ground are
## unchanged. (Jamie, 2026-12-06: "archers leave the wall to attack enemies, I
## want them to sit there and attack and not jump down and die.")
##   godot --headless --path . -s res://tests/test_wall_hold.gd

const PATH := "user://test_wall_hold.cfg"
const LEN := 6

var main: Node


func new_main() -> Node:
	var m: Node = await super()
	m.army.animate = false
	m.caves.set_process(false)
	m.raids.set_process(false)
	return m


func find_line(margin := 2) -> Vector2i:
	for y in range(6, main.model.height - 8):
		for x in range(8, main.model.width - 12):
			var s := Vector2i(x, y)
			var ok := true
			for dx in range(-2, LEN + 2):
				for dy in range(-margin, margin + 1):
					var c := s + Vector2i(dx, dy)
					if not main.territory.cells().has(c) or not main.model.is_free(c) or not main.army.walkable(c):
						ok = false
						break
				if not ok:
					break
			if ok:
				return s
	return Vector2i(-1, -1)


func walk(army, seconds: float) -> void:
	for _i in int(seconds * 20):
		army.step(0.05)


## Steps `seconds` of game time, watching every frame: true as soon as `u` is
## off its starting wall section (a different tile, or down on the ground).
func leaves_section(army, u: Dictionary, from: Vector2i, seconds: float) -> bool:
	for _i in int(seconds * 20):
		army.step(0.05)
		if army.tile_of(u) != from or not u.elevated:
			return true
	return false


func state(army, u: Dictionary) -> String:
	if u.is_empty():
		return "-"
	var c: Vector2i = army.tile_of(u)
	return "tile=%s wall=%s elevated=%s order=%s target=%d auto=%s hp=%d/%d" % [
		c, army.wall_at(c), u.elevated, u.order, u.target, u.auto, u.hp, u.max_hp]


## A raider marching on the Keep (like raids.gd sends them), so auto-defend sees it.
func raider(army, at: Vector2i) -> Dictionary:
	return army.spawn("burrowling", at, {"raid": main.territory.keep_id(), "raid_home": at,
		"raid_cave": "north_burrow", "raid_state": "march", "raid_stuck": 0.0, "order": "raid"})


## Kills `u` if it is still alive (a raider may have died or left).
func destroy(army, u: Dictionary) -> void:
	if u.is_empty():
		return
	var live: Dictionary = army.get_unit(u.uid)
	if not live.is_empty():
		army.kill(live)


## Puts an archer up on wall section `s + Vector2i(1, 0)` and returns it.
func archer_on_wall(army, s: Vector2i) -> Dictionary:
	var a: Dictionary = army.spawn("ranged", s + Vector2i(1, 1))
	army._order_wall_move([a], s + Vector2i(1, 0))
	walk(army, 5.0)
	return a


func _initialize() -> void:
	SettingsStore.default_path = PATH
	main = await new_main()
	var economy: Economy = main.economy
	var army = main.army
	economy.resources.stock["wood"] = 500.0
	economy.resources.stock["stone"] = 500.0
	check(economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18)) == "", "place Keep")
	var s := find_line()
	check(s != Vector2i(-1, -1), "found open ground for a wall line")
	if s == Vector2i(-1, -1):
		finish("wall hold tests")
		return
	var wall: Dictionary = main.catalog.get_type("wall")
	for dx in LEN:
		check(economy.try_place(wall, s + Vector2i(dx, 0)) == "", "wall %d" % dx)

	# --- A: an enemy in range: shoot it from the wall, do not step down ----
	print("--- A: enemy in range of the archer on the wall")
	var a: Dictionary = archer_on_wall(army, s)
	check(a.elevated and army.tile_of(a) == s + Vector2i(1, 0), "A archer is up (%s)" % state(army, a))
	var from: Vector2i = army.tile_of(a)
	var e: Dictionary = raider(army, from + Vector2i(4, -2))
	var rng: float = army.attack_range(a, e)
	var dist: float = army.elevated_pos(a).distance_to(army.elevated_pos(e))
	print("   reach=%.1f px, enemy at %.1f px" % [rng, dist])
	check(dist <= rng, "A the enemy starts inside the archer's range (%.1f <= %.1f)" % [dist, rng])
	var left := leaves_section(army, a, from, 6.0)
	e = army.get_unit(e.uid)
	print("   after 6 s: ", state(army, a), " enemy ", state(army, e))
	check(e.is_empty() or e.hp < e.max_hp, "A the archer shoots the enemy in range")
	check(not left, "A the archer never leaves the wall (%s)" % state(army, a))
	destroy(army, e)
	destroy(army, a)

	# --- B: a raider just out of range hits a building nearby: HOLD --------
	# The old code sends the archer down to defend; the new rule keeps it up.
	print("--- B: raid on a building within defend_radius, raider out of range")
	a = archer_on_wall(army, s)
	from = army.tile_of(a)
	var r: Dictionary = raider(army, from + Vector2i(7, 2))   # farthest checked tile: out of reach
	var d0: float = army.elevated_pos(a).distance_to(army.elevated_pos(r))
	var reach0: float = army.attack_range(a, r)
	var post_d0: float = army.center_of(from).distance_to(r.pos)
	print("   reach=%.1f px, raider %.1f px away, %.1f px from the post (defend_radius %.0f tiles)" % [
		reach0, d0, post_d0, army.defend_radius])
	check(d0 > reach0, "B the raider starts outside the archer's range (%.1f > %.1f)" % [d0, reach0])
	check(post_d0 <= army.defend_radius * 16.0, "B the raider is inside defend_radius of the post")
	var b_left := leaves_section(army, a, from, 6.0)
	print("   after 6 s: ", state(army, a), " raider ", state(army, army.get_unit(r.uid)))
	check(not b_left, "B the archer holds the wall (%s)" % state(army, a))
	destroy(army, r)

	# --- C: the player orders it down: it goes ----------------------------
	print("--- C: player move order off the wall")
	var down: Vector2i = from + Vector2i(1, 2)
	army.order_move([a], down)
	walk(army, 12.0)
	print("   after 12 s: ", state(army, a), " wanted ", down)
	check(not a.elevated and a.pos.distance_to(army.center_of(down)) < 24.0,
		"C the archer goes where the player said (%s)" % state(army, a))

	# --- D: the player orders an attack on something out of range: it goes -
	print("--- D: player attack order on an enemy out of range")
	army._order_wall_move([a], from)
	walk(army, 8.0)
	check(a.elevated and army.tile_of(a) == from, "D the archer is back on the wall (%s)" % state(army, a))
	var far: Dictionary = raider(army, from + Vector2i(7, 2))
	var far_hp: int = far.hp
	army.order_attack([a], far)
	walk(army, 6.0)
	print("   after 6 s: ", state(army, a), " enemy ", state(army, army.get_unit(far.uid)))
	check(army.tile_of(a) != from, "D a player attack order takes it off its section (%s)" % state(army, a))
	check(far.is_empty() or far.hp < far_hp, "D and it does attack the target")
	destroy(army, far)
	destroy(army, a)

	# --- E: a melee unit on the wall still engages (unchanged) -------------
	print("--- E: melee on the wall still goes for an enemy in reach")
	var m: Dictionary = army.spawn("melee", s + Vector2i(4, 1))
	army._order_wall_move([m], s + Vector2i(4, 0))
	walk(army, 5.0)
	var m_from: Vector2i = army.tile_of(m)
	check(m.elevated and m_from == s + Vector2i(4, 0), "E shieldman is up (%s)" % state(army, m))
	var me: Dictionary = raider(army, m_from + Vector2i(7, 2))
	var m_left := leaves_section(army, m, m_from, 5.0)
	print("   after 5 s: ", state(army, m), " left its section=", m_left)
	check(m_left, "E the shieldman still leaves the wall to fight (%s)" % state(army, m))
	destroy(army, me)
	destroy(army, m)

	# --- F: an archer on the ground still chases (unchanged) --------------
	print("--- F: an archer on the ground still walks to a target out of range")
	var g: Dictionary = army.spawn("ranged", from + Vector2i(0, 2))
	var g_pos: Vector2 = g.pos
	var gr: Dictionary = raider(army, from + Vector2i(7, 2))
	print("   raider starts %.1f px away, aggro %.1f px, range %.1f px" % [
		g.pos.distance_to(gr.pos), float(army.def_of(g).aggro) * 16.0, army.attack_range(g, gr)])
	walk(army, 6.0)
	print("   after 6 s: ", state(army, g), " moved %.1f px" % g.pos.distance_to(g_pos))
	check(g.pos.distance_to(g_pos) > 16.0, "F the archer on the ground still walks to it (%.1f px)" % g.pos.distance_to(g_pos))
	destroy(army, gr)
	destroy(army, g)

	main.free()
	finish("wall hold tests")
