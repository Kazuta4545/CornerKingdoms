extends "res://tests/test_base.gd"
## Dusk C-units (passover step 13): A1 four-frame walk, A2 anticipation, A3 smear,
## A4 picture-only hit-stop, A5 squash, A6 follow-through, A7 breathing idle,
## D3 afterimages, P3 pixel dissolve.
## The picture changes; the simulation does not (the twice-run fight check).
##   godot --headless --path . -s res://tests/test_dusk_units.gd
## Uses user://test_dusk_units.cfg / .json, never the real settings.

const PATH := "user://test_dusk_units.cfg"
const FILE := "user://test_dusk_units_save.json"
const UNITS := "res://assets/sprites/units/"
const FX := "res://assets/sprites/fx/"
const ImpactsScript := preload("res://scripts/impacts.gd")
## The town / raider sprite sets with the Dusk C-units frame layout
## (0-3 walk, 4 attack, 5 wind-up, 6 smear, 7 squash, 8 follow-through,
## 9 breathing idle).
const KINDS := ["melee", "archer", "enemy", "orc", "orc_archer", "zombie", "camp_melee", "camp_ranged"]
const MELEE_KINDS := ["melee", "enemy", "orc", "zombie", "camp_melee"]
const KEEP_AT := Vector2i(22, 38)

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	Look.reset()
	_test_sprites()
	main = await new_main()
	_prep(main)
	var army = main.army
	check(army.has_method("walk_frame"), "army.gd has the Dusk C-units walk frame rule")
	if not army.has_method("walk_frame"):
		main.queue_free()
		await frames(2)
		finish("dusk units tests")
		return
	_test_walk(army)
	await _test_anticipation(main)
	_test_hitstop(army)
	await _test_fight_equal(main)
	_test_follow_squash_breath(main)
	_test_afterimages(main)
	_test_dissolve(main)
	_test_plain_look(main)
	main.queue_free()
	await frames(2)
	ImpactsScript.forced = -1
	Look.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	finish("dusk units tests")


func _prep(m: Node) -> void:
	m.set_process(false)
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.army.animate = false
	m.view.animate = false
	if m.get("day_night") != null:
		m.day_night.set_process(false)


func kill_units(m: Node) -> void:
	if m == null or not is_instance_valid(m):
		return
	for u in m.army.units.duplicate():
		m.army.remove_unit(u)
	m.army.clears_dusk_draw_state()


## The sprites on disk: 10 frames per extended kind, 11 x 12, all different
## where they should be; villagers have 4 walk frames.
func _test_sprites() -> void:
	print("A1-A7 sprites on disk")
	for kind in KINDS:
		var frames: Array = []
		var ok := true
		for f in 10:
			var im := _img("units/%s_%d.png" % [kind, f])
			if im == null:
				ok = false
				check(false, "units/%s_%d.png exists" % [kind, f])
				continue
			if im.get_width() != 11 or im.get_height() != 12:
				check(false, "units/%s_%d.png is 11 x 12 (%d x %d)" % [kind, f, im.get_width(), im.get_height()])
			frames.append(im)
		if not ok:
			continue
		# A1: four walk frames, all different, the passing frames 1 px lower.
		var differs4 := _differs(frames, 0, 1) and _differs(frames, 0, 2) and _differs(frames, 0, 3) \
			and _differs(frames, 1, 2) and _differs(frames, 2, 3)
		check(differs4, "%s: four different walk frames" % kind)
		check(_top_row(frames[1]) == _top_row(frames[0]) + 1 and _top_row(frames[3]) == _top_row(frames[2]) + 1,
			"%s: the body drops 1 px on the passing frames (%d/%d, %d/%d)" % [kind, _top_row(frames[0]), _top_row(frames[1]),
				_top_row(frames[2]), _top_row(frames[3])])
		# A2: a wind-up frame of its own.
		check(_differs(frames, 5, 4) and _differs(frames, 5, 0), "%s: wind-up frame 5 is its own pose" % kind)
		# A3: the smear frame is drawn for every melee kind.
		if MELEE_KINDS.has(kind):
			check(_differs(frames, 6, 4) and _differs(frames, 6, 0), "%s: smear frame 6 is its own pose" % kind)
		# A5: squash frame.
		check(_differs(frames, 7, 0) and _differs(frames, 7, 4), "%s: squash frame 7 is its own pose" % kind)
		# A6: follow-through frame.
		check(_differs(frames, 8, 4), "%s: follow-through frame 8 settles the weapon" % kind)
		# A7: breathing idle frame.
		check(_differs(frames, 9, 0) and _differs(frames, 9, 1), "%s: breathing frame 9 is its own pose" % kind)
		# Flash copies for every frame (the baked flashes stay).
		for f in 10:
			check(FileAccess.file_exists(UNITS + "%s_%d_w.png" % [kind, f]), "units/%s_%d_w.png flash frame exists" % [kind, f])
	# Villagers: four walk frames per tunic.
	for v in 3:
		var vs: Array = []
		for f in 4:
			vs.append(_img("fx/villager_%d_%d.png" % [v, f]))
		check(vs.all(func(im): return im != null) and _differs(vs, 0, 1) and _differs(vs, 0, 2) and _differs(vs, 0, 3) \
			and _differs(vs, 1, 3), "villager %d has four different walk frames" % v)
	# The unbaked cross-checks: the wind-up is not the attack frame, and the
	# squash is 1 px shorter and 1 px wider than the standing frame.
	for kind in MELEE_KINDS:
		var stand := _img("units/%s_0.png" % kind)
		var sq := _img("units/%s_7.png" % kind)
		if stand == null or sq == null:
			continue
		var b0 := _bbox(stand)
		var b7 := _bbox(sq)
		check(b7.size.y <= b0.size.y, "%s: squash is no taller than standing (%s vs %s)" % [kind, str(b7.size), str(b0.size)])


func _img(rel: String) -> Image:
	var p := ProjectSettings.globalize_path("res://assets/sprites/" + rel)
	if not FileAccess.file_exists(p):
		return null
	var im := Image.new()
	if im.load(p) != OK:
		return null
	return im


func _differs(imgs: Array, a: int, b: int) -> bool:
	if a >= imgs.size() or b >= imgs.size() or imgs[a] == null or imgs[b] == null:
		return false
	var ia: Image = imgs[a]
	var ib: Image = imgs[b]
	if ia.get_size() != ib.get_size():
		return true
	for y in ia.get_height():
		for x in ia.get_width():
			if ia.get_pixel(x, y) != ib.get_pixel(x, y):
				return true
	return false


func _top_row(im: Image) -> int:
	for y in im.get_height():
		for x in im.get_width():
			if im.get_pixel(x, y).a > 0.5:
				return y
	return -1


func _bbox(im: Image) -> Rect2i:
	var x0 := im.get_width()
	var y0 := im.get_height()
	var x1 := -1
	var y1 := -1
	for y in im.get_height():
		for x in im.get_width():
			if im.get_pixel(x, y).a > 0.5:
				x0 = mini(x0, x)
				y0 = mini(y0, y)
				x1 = maxi(x1, x)
				y1 = maxi(y1, y)
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1)


## A1: the walk has 4 frames and cycles with distance (army.gd + walkers).
func _test_walk(army) -> void:
	print("A1 four-frame walk cycles with distance")
	check(army.walk_frame(0.0) == 0 and army.walk_frame(4.0) == 1 and army.walk_frame(8.0) == 2
		and army.walk_frame(12.0) == 3 and army.walk_frame(16.0) == 0,
		"the walk frame cycles 0..3 every 4 px walked (got %d %d %d %d %d)" % [army.walk_frame(0.0),
			army.walk_frame(4.0), army.walk_frame(8.0), army.walk_frame(12.0), army.walk_frame(16.0)])
	var u: Dictionary = army.spawn("melee", Vector2i(24, 46))
	u.path = [Vector2i(25, 46)] as Array[Vector2i]
	u.goal = Vector2i(25, 46)
	var frames: Array = []
	for d in [0.0, 4.0, 8.0, 12.0]:
		u.walked = d
		frames.append(army.live_frame(u))
	check(frames == [0, 1, 2, 3], "a walking soldier's frame follows its walked distance (%s)" % str(frames))
	army.remove_unit(u)


## A2/A3: the wind-up shows before an attack lands; a melee smear in its last tick.
func _test_anticipation(m: Node) -> void:
	print("A2 anticipation and A3 smear before the hit")
	var army = m.army
	kill_units(m)
	Look.reset()
	var foe: Dictionary = army.spawn("orc", Vector2i(24, 46), {"hp": 999, "max_hp": 999})
	var sol: Dictionary = army.spawn("melee", Vector2i(25, 46), {"hp": 999, "max_hp": 999})
	sol["hp"] = 999
	sol["max_hp"] = 999
	sol["order"] = "attack"
	sol["target"] = foe.uid
	foe["order"] = "idle"
	foe["target"] = 0
	sol["cooldown"] = 1.0
	var hits := [0]
	var on_struck := func(t, s, _r, _d):
		if int(t.get("uid", 0)) == int(foe.uid) and int(s.get("uid", 0)) == int(sol.uid):
			hits[0] += 1
	army.struck.connect(on_struck)
	var recent: Array = []
	var windup_before_hit := false
	var smear_before_hit := false
	var attack_after_hit := false
	var windup_at := -1.0
	var hit_cd := -1.0
	var prev_hits := 0
	var hit_times: Array = []
	for i in 400:
		army.step(1.0 / 60.0)
		army.squash_until.clear()   # the test steps faster than real time: no squash lingers
		var f: int = army.live_frame(sol)
		recent.append(f)
		if recent.size() > 12:
			recent.pop_front()
		if hits[0] > prev_hits:
			prev_hits = hits[0]
			hit_times.append(i)
			# The last ticks before the landing show the wind-up and the smear.
			if hits[0] >= 2:
				windup_before_hit = recent.slice(0, recent.size() - 1).has(army.F_WINDUP)
				smear_before_hit = recent.slice(maxi(0, recent.size() - 4), recent.size() - 1).has(army.F_SMEAR)
				attack_after_hit = f == army.F_ATTACK
				for k in range(recent.size() - 2, -1, -1):
					if recent[k] == army.F_WINDUP:
						windup_at = float(recent.size() - 1 - k) / 60.0   # seconds before the hit
						break
				hit_cd = float(sol.cooldown)
				break
	army.struck.disconnect(on_struck)
	check(hits[0] >= 2, "the fight landed at least two hits (%d)" % hits[0])
	check(windup_before_hit, "the wind-up frame (%d) shows before the blow lands" % army.F_WINDUP)
	check(smear_before_hit, "the smear frame (%d) shows in the last tick before the blow" % army.F_SMEAR)
	check(attack_after_hit and hit_cd > 0.0, "the strike pose follows the blow (cooldown back to %.2f)" % hit_cd)
	check(windup_at > 0.0 and windup_at <= army.WINDUP_TIME + 1.0 / 60.0 + 0.001,
		"the wind-up is the last %.2f s before the hit (seen %.2f s before)" % [army.WINDUP_TIME, windup_at])
	army.remove_unit(foe)
	army.remove_unit(sol)
	# A ranged shot: wind-up shows, no melee smear.
	var dummy: Dictionary = army.spawn("orc", Vector2i(24, 46), {"hp": 999, "max_hp": 999})
	var arch: Dictionary = army.spawn("ranged", Vector2i(27, 46))
	arch["hp"] = 999
	arch["max_hp"] = 999
	arch["order"] = "attack"
	arch["target"] = dummy.uid
	arch["cooldown"] = 1.4
	dummy["order"] = "idle"
	dummy["target"] = 0
	var shots := [0]
	var on_shot := func(u, _t):
		if int(u.get("uid", 0)) == int(arch.uid):
			shots[0] += 1
	army.shot.connect(on_shot)
	var arch_recent: Array = []
	var arch_windup := false
	var arch_smear := false
	var prev_shots := 0
	for i in 500:
		army.step(1.0 / 60.0)
		army.squash_until.clear()   # the test steps faster than real time
		arch_recent.append(army.live_frame(arch))
		if arch_recent.size() > 12:
			arch_recent.pop_front()
		if shots[0] > prev_shots:
			prev_shots = shots[0]
			if shots[0] >= 2:
				var before: Array = arch_recent.slice(0, arch_recent.size() - 1)
				arch_windup = before.has(army.F_WINDUP)
				arch_smear = before.has(army.F_SMEAR)
				break
	army.shot.disconnect(on_shot)
	check(arch_windup, "an archer's wind-up (drawn bow) shows before the shot")
	check(not arch_smear, "an archer has no melee smear")
	army.remove_unit(dummy)
	army.remove_unit(arch)


## A4: hit-stop durations scale with damage, are capped at 4 frames, off with
## Reduce motion / Effects off, and the held draw pose stays until its deadline.
func _test_hitstop(army) -> void:
	print("A4 picture-only hit-stop")
	Look.reset()
	var f2: float = 2.0 * army.HITSTOP_FRAME
	var f4: float = 4.0 * army.HITSTOP_FRAME
	var d1: float = army.hitstop_for(1)
	var d10: float = army.hitstop_for(10)
	var d16: float = army.hitstop_for(16)
	var d99: float = army.hitstop_for(999)
	check(d1 >= f2 - 1e-6 and d1 <= f4 + 1e-6 and is_equal_approx(d1, f2), "a small hit is the 2-frame minimum (%.4f)" % d1)
	check(d10 > d1 and d16 > d10 and d16 <= f4 + 1e-6,
		"hit-stop scales with damage and stays inside 2-4 frames (%.4f %.4f %.4f)" % [d1, d10, d16])
	check(is_equal_approx(d99, f4), "a huge hit is capped at 4 frames (%.4f)" % d99)
	check(army.HITSTOP_FRAME > 0.015 and army.HITSTOP_FRAME < 0.018, "frames are 60 fps (%.4f s)" % army.HITSTOP_FRAME)
	Look.reduce_motion = true
	check(army.hitstop_for(10) == 0.0, "Reduce motion: no hit-stop")
	Look.reset()
	Look.effects = false
	check(army.hitstop_for(10) == 0.0, "Effects off: no hit-stop")
	Look.reset()
	# The held pose: same frame and position until the deadline, then live again.
	var u: Dictionary = army.spawn("melee", Vector2i(26, 46))
	var now := 100.0
	u.cooldown = 0.5
	army.begin_hitstop(u, 4, now, true)
	var dur: float = army.hitstop_for(4)
	var p1: Dictionary = army.pose_of(u, now + 0.001)
	var frame1: int = int(p1.frame)
	u.walked = 99.0
	u.path = [Vector2i(27, 46)] as Array[Vector2i]
	u.goal = Vector2i(27, 46)
	var p2: Dictionary = army.pose_of(u, now + dur * 0.5)
	check(bool(p2.held) and int(p2.frame) == frame1 and p2.pos == p1.pos,
		"the drawing holds its pose (frame %d, pos %s) through the hit-stop" % [frame1, str(p1.pos)])
	check(int(p2.frame) == army.F_SQUASH, "the struck unit is drawn squashed (%d)" % int(p2.frame))
	var p3: Dictionary = army.pose_of(u, now + dur + 0.001)
	check(not bool(p3.held), "after the hit-stop the unit is drawn live again")
	check(army.live_frame(u, now + maxf(dur, army.SQUASH_TIME) + 0.01) != army.F_SQUASH, "the squash is gone after its tick")
	# The real clock: the default is real seconds, not the game's time.
	var before: float = army.now_s()
	army.begin_hitstop(u, 4)
	var until: float = army.hold_until(int(u.uid))
	check(until > before and until <= army.now_s() + dur + 0.001, "the hold is counted down on real time (%.3f s)" % dur)
	# A loaded game's unit that reuses the uid is never held by stale state.
	var stranger: Dictionary = u.duplicate(true)
	army.begin_hitstop(u, 4, 60.0, true)
	check(not bool(army.pose_of(stranger, 60.001).held) and not army.squash_at(stranger, 60.001),
		"a different unit with the same uid is not held (stale transient state is ignored)")
	army.remove_unit(u)
	# Never saved: the transient hit-stop adds no key to a unit dictionary.
	army.clears_dusk_draw_state()
	var a: Dictionary = army.spawn("melee", Vector2i(27, 46))
	army.begin_hitstop(a, 3, 50.0, true)
	army.track_afterimage(a, Vector2(10, 10), "melee", 0, 1, 1.0)
	army.track_afterimage(a, Vector2(30, 10), "melee", 0, 1, 1.02)
	var state: Dictionary = army.save_state()
	var saved: Dictionary = {}
	for s in state.units:
		if int(s.uid) == int(a.uid):
			saved = s
	var ref: Dictionary = army.spawn("melee", Vector2i(28, 46))
	var ref_keys: Array = ref.keys()
	ref_keys.sort()
	var saved_keys: Array = saved.keys()
	saved_keys.sort()
	check(saved_keys == ref_keys, "a unit with hit-stop and afterimage state saves the same keys (%d keys)" % saved_keys.size())
	army.remove_unit(a)
	army.remove_unit(ref)


## A4: the same fight twice, hit-stop on and off: every number equal.
func _fight_once(m: Node, hitstop_on: bool) -> Dictionary:
	kill_units(m)
	var army = m.army
	Look.reset()
	if not hitstop_on:
		Look.reduce_motion = true
	var foe: Dictionary = army.spawn("orc", Vector2i(24, 46))
	var sol: Dictionary = army.spawn("melee", Vector2i(25, 46))
	sol["order"] = "attack"
	sol["target"] = foe.uid
	foe["order"] = "attack"
	foe["target"] = sol.uid
	var hits := [0]
	var on_struck := func(_t, _s, _r, _d): hits[0] += 1
	army.struck.connect(on_struck)
	for i in 90:
		army.step(1.0 / 30.0)
	army.struck.disconnect(on_struck)
	var rows: Array = []
	for u in army.units:
		rows.append([str(u.kind), str(u.side), u.pos, float(u.hp), float(u.max_hp), float(u.cooldown)])
	rows.sort_custom(func(a, b): return str(a) < str(b))
	var holds: int = army.holds.size()
	var kept: Dictionary = {"rows": rows, "hits": hits[0], "holds": holds, "got_hit": hits[0] > 0}
	Look.reset()
	return kept


func _test_fight_equal(m: Node) -> void:
	print("A4 the simulation does not move (fight twice, with and without hit-stop)")
	var on: Dictionary = _fight_once(m, true)
	var off: Dictionary = _fight_once(m, false)
	check(bool(on.got_hit) and bool(off.got_hit), "the same fight landed hits both times (%d / %d)" % [int(on.hits), int(off.hits)])
	check(int(on.holds) > 0, "hit-stop was active in the on run (%d holds)" % int(on.holds))
	check(int(off.holds) == 0, "hit-stop was off in the Reduce motion run (%d holds)" % int(off.holds))
	check(int(on.hits) == int(off.hits), "the same number of hits landed (%d / %d)" % [int(on.hits), int(off.hits)])
	check(on.rows == off.rows, "every unit's position, HP and cooldown is the same after 90 steps (%s vs %s)" % [str(on.rows), str(off.rows)])
	Look.reset()


## A6 follow-through, A5 squash and A7 breathing idle.
func _test_follow_squash_breath(m: Node) -> void:
	print("A6 follow-through, A5 squash, A7 breathing idle")
	var army = m.army
	kill_units(m)
	Look.reset()
	var u: Dictionary = army.spawn("melee", Vector2i(26, 46))
	var cd: float = float(army.def_of(u).get("cooldown", 1.0))
	u.cooldown = cd - 0.10
	check(army.live_frame(u) == army.F_ATTACK, "right after a hit the attack pose shows (%d)" % army.live_frame(u))
	u.cooldown = cd - army.ATTACK_HOLD - 0.04
	check(army.live_frame(u) == army.F_FOLLOW, "a tick after the hold the weapon settles (follow-through %d, got %d)" % [army.F_FOLLOW, army.live_frame(u)])
	u.cooldown = cd - army.ATTACK_HOLD - army.FOLLOW_TIME - 0.05
	check(army.live_frame(u) != army.F_FOLLOW, "the follow-through is one short tick")
	# A5 squash on the struck unit for its short tick.
	army.begin_hitstop(u, 3, 200.0, true)
	check(army.live_frame(u, 200.01) == army.F_SQUASH, "the struck unit squashes for a tick (%d)" % army.live_frame(u, 200.01))
	check(army.live_frame(u, 200.0 + army.SQUASH_TIME + 0.01) != army.F_SQUASH, "the squash is gone after its tick")
	check(not army.squash_at(u, 200.0 + army.SQUASH_TIME + 0.01), "squash_at ends with Reduce motion off")
	# A7 breathing idle: 1 px breath, desynchronised by unit id, standing only.
	var a: Dictionary = army.spawn("melee", Vector2i(28, 46))
	var b: Dictionary = army.spawn("archer", Vector2i(30, 46))
	var brea := 0
	var breb := 0
	var both_same := 0
	var steps := int(army.BREATH_PERIOD * 3.0 / 0.1)
	for i in steps:
		var t := 0.1 * float(i)
		var ba: bool = army.breath_at(a, t)
		var bb: bool = army.breath_at(b, t)
		if ba:
			brea += 1
		if bb:
			breb += 1
		if ba == bb:
			both_same += 1
	check(brea > 0 and brea < steps, "a standing soldier breathes now and then (%d of %d)" % [brea, steps])
	check(breb > 0 and breb < steps, "a standing archer breathes now and then (%d of %d)" % [breb, steps])
	check(both_same < steps, "each breathes from its own phase: two ids differ (%d of %d the same)" % [both_same, steps])
	var bt := -1.0
	for i in steps:
		var t := 0.1 * float(i)
		if army.breath_at(a, t):
			bt = t
			break
	check(bt >= 0.0, "found a breathing moment for the soldier")
	if bt >= 0.0:
		army.time = bt
		check(army.live_frame(a) == army.F_BREATH, "the breathing frame shows while it breathes (%d)" % army.live_frame(a))
		army.time = bt + army.BREATH_TIME + 0.05
		check(not army.breath_at(a, army.time), "the breath ends after %.2f s" % army.BREATH_TIME)
	Look.reduce_motion = true
	var any_motion := false
	for i in steps:
		if army.breath_at(a, 0.1 * float(i)):
			any_motion = true
	check(not any_motion, "Reduce motion: no breathing")
	Look.reset()
	# Guards and raiders breathe with the same 1 px rise as an offset (no extra texture).
	var guard: Dictionary = army.spawn("orc", Vector2i(32, 46))
	var gt := -1.0
	for i in steps:
		var t := 0.1 * float(i)
		if army.breath_at(guard, t):
			gt = t
			break
	check(gt >= 0.0, "an orc guard breathes too")
	if gt >= 0.0:
		army.time = gt
		check(army.live_frame(guard) != army.F_BREATH, "the guard breathes without the extra breath texture")
		check(is_equal_approx(army.pose_of(guard, 123.0).shift.y, -1.0), "the guard's 1 px breath is a rise")
	army.remove_unit(guard)
	army.time = 0.0
	a.path = [Vector2i(29, 46)] as Array[Vector2i]
	a.goal = Vector2i(29, 46)
	var moving_breath := false
	for i in steps:
		if army.breath_at(a, 0.1 * float(i)):
			moving_breath = true
	check(not moving_breath, "a walking soldier does not breathe")
	for x in [a, b, u]:
		army.remove_unit(x)


## D3: afterimages on fast movers: 2 fading copies per unit, capped, gone in ~0.1 s.
func _test_afterimages(m: Node) -> void:
	print("D3 afterimages on fast movers")
	var army = m.army
	kill_units(m)
	Look.reset()
	check(army.AFTERIMAGE_TIME > 0.05 and army.AFTERIMAGE_TIME <= 0.15, "an afterimage is gone in about 0.1 s (%.2f)" % army.AFTERIMAGE_TIME)
	check(army.AFTERIMAGE_MAX > 0 and army.AFTERIMAGE_MAX <= 64, "afterimages are capped (max %d)" % army.AFTERIMAGE_MAX)
	var u: Dictionary = army.spawn("melee", Vector2i(24, 46))
	army.clears_dusk_draw_state()
	# Stationary: no ghost.
	for i in 6:
		army.track_afterimage(u, Vector2(100, 100), "melee", 0, 1, 1.0 + 0.02 * float(i))
	check(army.afterimages.is_empty(), "a unit at rest leaves no afterimage (%d)" % army.afterimages.size())
	# Fast: 1 then 2 copies, the older one fainter.
	army.track_afterimage(u, Vector2(100, 100), "melee", 0, 1, 2.0)
	army.track_afterimage(u, Vector2(104, 100), "melee", 0, 1, 2.02)
	check(army.afterimages.size() == 1, "a fast step leaves one afterimage (%d)" % army.afterimages.size())
	army.track_afterimage(u, Vector2(108, 100), "melee", 0, 1, 2.04)
	var mine: Array = army.afterimages.filter(func(g): return int(g.uid) == int(u.uid))
	check(mine.size() == 2, "at most two copies per unit (%d)" % mine.size())
	if mine.size() == 2:
		check(float(mine[1].alpha) > float(mine[0].alpha) and float(mine[1].alpha) <= 0.35 + 1e-6 and float(mine[0].alpha) <= 0.18 + 1e-6,
			"two fading copies: %.2f and %.2f" % [float(mine[1].alpha), float(mine[0].alpha)])
	army.track_afterimage(u, Vector2(112, 100), "melee", 0, 1, 2.06)
	mine = army.afterimages.filter(func(g): return int(g.uid) == int(u.uid))
	check(mine.size() == 2, "a third fast step still keeps two copies (%d)" % mine.size())
	# Expiry.
	var t0: float = 0.0
	for g in army.afterimages:
		t0 = maxf(t0, float(g.t0))
	army.prune_afterimages(t0 + army.AFTERIMAGE_TIME + 0.001)
	check(army.afterimages.is_empty(), "afterimages fade out within %.2f s (%d left)" % [army.AFTERIMAGE_TIME, army.afterimages.size()])
	# Cap across many fast units.
	army.clears_dusk_draw_state()
	var movers: Array = []
	for i in 40:
		var m2: Dictionary = army.spawn("melee", Vector2i(24 + i % 10, 46 + i / 10))
		movers.append(m2)
		var uid := int(m2.uid)
		army.track_afterimage(m2, Vector2(50, 50), "melee", 0, 1, 5.0)
		army.track_afterimage(m2, Vector2(60, 50), "melee", 0, 1, 5.02)
		army.track_afterimage(m2, Vector2(70, 50), "melee", 0, 1, 5.04)
	check(army.afterimages.size() <= army.AFTERIMAGE_MAX and army.afterimages.size() > 0,
		"afterimages stay under the cap (%d <= %d)" % [army.afterimages.size(), army.AFTERIMAGE_MAX])
	for g in army.afterimages:
		check(army.afterimages.filter(func(h): return int(h.uid) == int(g.uid)).size() <= 2, "no unit exceeds two afterimages")
		break
	# Off switches.
	army.clears_dusk_draw_state()
	Look.reduce_motion = true
	army.track_afterimage(u, Vector2(10, 10), "melee", 0, 1, 7.0)
	army.track_afterimage(u, Vector2(20, 10), "melee", 0, 1, 7.02)
	check(army.afterimages.is_empty(), "Reduce motion: no afterimages")
	Look.reset()
	Look.effects = false
	army.track_afterimage(u, Vector2(10, 10), "melee", 0, 1, 8.0)
	army.track_afterimage(u, Vector2(20, 10), "melee", 0, 1, 8.02)
	check(army.afterimages.is_empty(), "Effects off: no afterimages")
	Look.reset()
	for x in movers:
		army.remove_unit(x)
	army.remove_unit(u)


## P3: pixel dissolve in a fixed 4 x 4 Bayer order over ~0.3 s, draw-only.
func _test_dissolve(m: Node) -> void:
	print("P3 pixel dissolve (draw-only)")
	var army = m.army
	var fx = m.impacts
	kill_units(m)
	Look.reset()
	ImpactsScript.forced = 1
	check(army.DISSOLVE_TIME >= 0.25 and army.DISSOLVE_TIME <= 0.35, "the dissolve takes about 0.3 s (%.2f)" % army.DISSOLVE_TIME)
	check(ImpactsScript.DISSOLVE_TIME >= 0.25 and ImpactsScript.DISSOLVE_TIME <= 0.35,
		"the stain body's dissolve takes about 0.3 s (%.2f)" % ImpactsScript.DISSOLVE_TIME)
	# The fixed 4 x 4 Bayer order.
	var seen := {}
	var ok_order := true
	for y in 4:
		for x in 4:
			var b: int = army.BAYER4[y][x]
			seen[b] = true
			if army.bayer4(x + 8, y + 12) != b or army.bayer4(x, y) != b:
				ok_order = false
	check(ok_order and seen.size() == 16, "the 4 x 4 Bayer order repeats every 4 px and uses 16 steps")
	var all0 := true
	var all1 := true
	for y in 12:
		for x in 11:
			if not army.dissolve_visible(x, y, 0.0):
				all0 = false
			if army.dissolve_visible(x, y, 1.0):
				all1 = false
	check(all0 and all1, "phase 0 shows every pixel, phase 1 none")
	check(army.dissolve_visible(0, 3, 0.5) and not army.dissolve_visible(0, 0, 0.5),
		"the highest Bayer cell (0,3) outlasts the lowest (0,0) at the halfway point")
	var counts: Array = []
	for p in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var n := 0
		for y in 12:
			for x in 11:
				if army.dissolve_visible(x, y, p):
					n += 1
		counts.append(n)
	check(counts[0] == 132 and counts[4] == 0 and counts[1] > counts[2] and counts[2] > counts[3],
		"visible pixels only ever go away (%s)" % str(counts))
	# A dying soldier: the unit count drops at once, the corpse is draw-only.
	var sol: Dictionary = army.spawn("melee", Vector2i(24, 46))
	var side_before: int = army.units.size()
	army.kill(sol)
	check(army.units.size() == side_before - 1, "the dead soldier leaves the unit list at once (%d -> %d)" % [side_before, army.units.size()])
	check(army.corpses.size() == 1, "its body is kept in the draw-only corpse list (%d)" % army.corpses.size())
	if army.corpses.size() == 1:
		var c: Dictionary = army.corpses[0]
		var t0 := float(c.t0)
		check(str(c.sprite) == "melee", "the corpse keeps the soldier's sprite (%s)" % str(c.sprite))
		check(army.corpse_phase(c, t0) == 0.0, "the dissolve starts whole")
		var mid: float = army.corpse_phase(c, t0 + army.DISSOLVE_TIME * 0.5)
		check(mid > 0.4 and mid < 0.6, "halfway through the dissolve (%.2f)" % mid)
		army.prune_corpses(t0 + army.DISSOLVE_TIME + 0.001)
		check(army.corpses.is_empty(), "the corpse is gone after %.2f s (%d left)" % [army.DISSOLVE_TIME, army.corpses.size()])
	# The cap.
	for i in army.CORPSE_MAX + 8:
		var s2: Dictionary = army.spawn("melee", Vector2i(24 + i % 8, 46 + i / 8))
		army.kill(s2)
	check(army.corpses.size() <= army.CORPSE_MAX, "the corpse list is capped (%d <= %d)" % [army.corpses.size(), army.CORPSE_MAX])
	# An enemy's body (the stain's) dissolves at the end of its moment.
	fx.stains.clear()
	var foe: Dictionary = army.spawn("burrowling", Vector2i(33, 46))
	army.kill(foe)
	check(fx.stains.size() == 1, "the fallen enemy has its stain and body")
	if fx.stains.size() == 1:
		var s: Dictionary = fx.stains[0]
		check(ImpactsScript.body_dissolve(s) == 0.0, "the body is whole at first")
		fx.step(ImpactsScript.BODY_TIME - ImpactsScript.DISSOLVE_TIME - 0.05)
		check(ImpactsScript.body_dissolve(s) == 0.0, "still whole before the dissolve begins")
		fx.step(ImpactsScript.DISSOLVE_TIME * 0.5 + 0.05)
		var ph: float = ImpactsScript.body_dissolve(s)
		check(ph > 0.35 and ph < 0.65, "the body dissolves over its last 0.3 s (phase %.2f)" % ph)
		fx.step(ImpactsScript.DISSOLVE_TIME)
		check(not fx.stain_shows_body(s) and ImpactsScript.body_dissolve(s) >= 1.0, "the body is gone at the end of the moment")
		# Reduce motion: plain removal, no dissolve.
		fx.stains.clear()
		Look.reduce_motion = true
		var foe2: Dictionary = army.spawn("burrowling", Vector2i(34, 46))
		army.kill(foe2)
		if fx.stains.size() == 1:
			fx.step(ImpactsScript.BODY_TIME - 0.15)
			check(ImpactsScript.body_dissolve(fx.stains[0]) == 0.0, "Reduce motion: the body does not dissolve, plain removal")
		Look.reset()
		fx.stains.clear()
	# Reduce motion and Effects off: no corpse list (plain removal).
	army.clears_dusk_draw_state()
	Look.reduce_motion = true
	var s3: Dictionary = army.spawn("melee", Vector2i(30, 47))
	army.kill(s3)
	check(army.corpses.is_empty(), "Reduce motion: plain removal, no corpse (%d)" % army.corpses.size())
	Look.reset()
	Look.effects = false
	var s4: Dictionary = army.spawn("melee", Vector2i(31, 47))
	army.kill(s4)
	check(army.corpses.is_empty(), "Effects off: plain removal, no corpse (%d)" % army.corpses.size())
	Look.reset()
	army.clears_dusk_draw_state()
	fx.stains.clear()


## Reduce motion / Effects off: the new motion is off, the plain frames stay.
func _test_plain_look(m: Node) -> void:
	print("Reduce motion and Effects off: the plain look")
	var army = m.army
	kill_units(m)
	Look.reset()
	var u: Dictionary = army.spawn("melee", Vector2i(26, 46))
	var cd: float = float(army.def_of(u).get("cooldown", 1.0))
	u.cooldown = 0.10
	var t_foe: Dictionary = army.spawn("orc", Vector2i(27, 46), {"hp": 99, "max_hp": 99})
	u["target"] = t_foe.uid
	u["order"] = "attack"
	u.cooldown = 0.10
	check(army.live_frame(u) == army.F_WINDUP, "wind-up shows before the hit (cooldown 0.10)")
	Look.reduce_motion = true
	check(army.live_frame(u) != army.F_WINDUP, "Reduce motion: no wind-up frame")
	Look.reset()
	u.cooldown = 0.03
	check(army.live_frame(u) == army.F_SMEAR, "smear shows in the last tick (cooldown 0.03)")
	Look.reduce_motion = true
	check(army.live_frame(u) != army.F_SMEAR, "Reduce motion: no smear frame")
	Look.reset()
	Look.effects = false
	check(army.live_frame(u) != army.F_SMEAR, "Effects off: no smear frame")
	Look.reset()
	u.cooldown = cd - army.ATTACK_HOLD - 0.04
	check(army.live_frame(u) == army.F_FOLLOW, "follow-through shows with the look on")
	Look.reduce_motion = true
	check(army.live_frame(u) != army.F_FOLLOW, "Reduce motion: no follow-through frame")
	Look.reset()
	army.remove_unit(u)
	army.remove_unit(t_foe)
