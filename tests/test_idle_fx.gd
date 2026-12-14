extends "res://tests/test_base.gd"
## Idle looks (polish D1, scripts/idle_fx.gd + the idle poses in walkers.gd,
## army.gd and flags_view.gd): the town moves a little while nothing happens.
## Looks only: no rule, timer or saved number reads any of it.
##  - Houses and the Manor smoke from their chimneys: 2-4 grey puffs per
##    chimney, rising ~8 px and fading. Never on a site, never off screen, at
##    most `cap` puffs at once.
##  - A small pennant waves on the Keep's roof flag and on the Barracks' ridge.
##  - A few light pixels blink on water tiles on screen (at most `cap`).
##  - Villagers standing at their door look about and now and then sit;
##    soldiers shift their weight; the wolf breathes, flicks its tail and casts
##    the same contact shadow as every other unit (which follows Look.shadows).
## Every one of them stops dead with Settings > Graphics > Reduce motion, and
## the world then looks exactly as on polish.
##   godot --headless --path . -s res://tests/test_idle_fx.gd
## Uses user://test_idle_fx*.cfg / .json, never the real user:// files.

const Village := preload("res://scripts/village.gd")
const ConstructionScript := preload("res://scripts/construction.gd")
const DataPath := "res://data/idle_fx.json"
const ScriptPath := "res://scripts/idle_fx.gd"
const PATH := "user://test_idle_fx.cfg"
const FILE := "user://test_idle_fx_save.json"
const KEEP_AT := Vector2i(22, 38)
const CHIMNEY := {"house": Vector2i(20, 0), "manor": Vector2i(24, 1)}

var main: Node
var Idle = null
var house_at := Vector2i(26, 46)
var _origin := Vector2i(24, 44)   ## the tile at the camera's top-left (set in _prep)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	var data = JSON.parse_string(FileAccess.get_file_as_string(DataPath))
	check(data is Dictionary, "data/idle_fx.json reads")
	Idle = load(ScriptPath) if ResourceLoader.exists(ScriptPath) else null
	check(Idle != null, "scripts/idle_fx.gd exists")
	if not (data is Dictionary) or Idle == null:
		finish("idle fx tests")
		return
	_test_data(data)

	# --- off unless the game asks for it (a -s script) -------------------
	Village.forced = 1
	main = await new_main()
	check(main.get("idle_fx") != null, "main has an idle_fx node")
	if main.get("idle_fx") == null:
		main.queue_free()
		finish("idle fx tests")
		return
	check(not main.idle_fx.enabled, "a -s script: off, nothing is added")
	main.queue_free()
	await frames(2)

	Idle.forced = 1
	main = await new_main()
	_prep()
	check(main.idle_fx.enabled, "forced on: the idle looks run")
	_test_motion_and_off()
	_test_smoke(data)
	_test_glints(data)
	_test_wolf()
	_test_soldiers()
	_test_walkers()
	_test_flags()
	_test_save()
	main.queue_free()
	await frames(2)

	# --- a House site (construction forced on): no smoke until it stands ----
	ConstructionScript.forced = 1
	main = await new_main()
	_prep()
	_test_site()
	main.queue_free()
	await frames(2)
	ConstructionScript.forced = -1

	MapCatalog.pending_new = ""
	Idle.forced = -1
	Village.forced = -1
	Look.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	finish("idle fx tests")


## A quiet town with money, room and this suite's own clock: the Keep stands in
## the lower band, the camera sits on it, and every other clock is moved by hand.
func _prep() -> void:
	main.set_process(false)
	main.army.animate = false
	main.view.animate = false        # freezes the idle clock too (ambience's rule)
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.research.set_process(false)
	main.dungeons.set_process(false)
	main.territory.bonus = 60.0
	main.economy.base_storage = -1.0
	for r in main.economy.resources.ids:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 5000.0
	main.economy.base_population = 200
	if main.town.trees != null:
		main.town.trees.clear()
	main.camera.set_cam(Vector2i(24, 44) * 16)
	check(main.economy.try_place(main.catalog.get_type("keep"), KEEP_AT) == "", "(set-up) the Keep")
	# What the camera shows, in tiles: the fixtures sit inside it (the Probe's
	# zoom is not this suite's business).
	var v: Rect2 = main.idle_fx.view_rect()
	_origin = Vector2i(floori(v.position.x / 16.0), floori(v.position.y / 16.0))
	house_at = _origin + Vector2i(2, 2)


## `off` tiles from the camera's top-left corner.
func _at(off: Vector2i) -> Vector2i:
	return _origin + off


## Far enough from the camera's corner to be off this screen, and still on a
## spot the camera can reach (the corner it clamps at).
func _far() -> Vector2i:
	var b: Rect2i = main.model.bounds
	return Vector2i(b.end.x - 4, b.end.y - 4)


# --- the numbers --------------------------------------------------------------

func _test_data(d: Dictionary) -> void:
	print("the numbers (data/idle_fx.json)")
	var s: Dictionary = d.get("smoke", {})
	var at: Dictionary = s.get("at", {})
	check(at.has("house") and at.has("manor"), "smoke: a chimney per House and per Manor")
	var puffs := int(s.get("puffs", 0))
	check(puffs >= 2 and puffs <= 4, "2-4 puffs a chimney (%d)" % puffs)
	var rise := float(s.get("rise_px", 0))
	check(rise >= 6.0 and rise <= 10.0, "they rise about 8 px (%.0f)" % rise)
	check(int(s.get("cap", 999)) <= 40, "at most 40 puffs (%d)" % int(s.get("cap", 999)))
	var g: Dictionary = d.get("glints", {})
	check(int(g.get("cap", 999)) <= 20, "at most 20 water glints (%d)" % int(g.get("cap", 999)))
	var p: Dictionary = d.get("pennants", {})
	var pat: Dictionary = p.get("at", {})
	check(pat.has("keep") and pat.has("barracks"), "pennants: the Keep and the Barracks")
	for k in at:
		check((at[k] as Array).size() >= 1, "%s: its chimney offsets" % k)


# --- running, frozen, off -----------------------------------------------------

func _test_motion_and_off() -> void:
	print("it moves with motion on, stands still with Reduce motion, and is off at 0")
	var fx = main.idle_fx
	var army = main.army
	var house := _place("house", house_at)
	check(house != GridModel.NO_BUILDING, "(set-up) a House on screen")
	fx.set_time(0.0)
	var a: Array = fx.smoke_now()
	fx.set_time(0.7)
	var b: Array = fx.smoke_now()
	check(a.size() > 0 and b.size() > 0, "smoke is drawn (%d / %d puffs)" % [a.size(), b.size()])
	check(_differs(a, b), "the puffs moved between 0.0 s and 0.7 s")
	check(_distinct_pennants(fx) >= 2, "the pennant's cloth waves (%d frames)" % _distinct_pennants(fx))
	var s := _make_soldier(Vector2i(24, 46))
	check(_sways(army, s), "a standing soldier shifts over time")

	# Reduce motion: every idle drawing returns nothing, exactly as on polish.
	Look.reduce_motion = true
	check(fx.smoke_now().is_empty(), "Reduce motion: no smoke")
	check(fx.glints_now().is_empty(), "Reduce motion: no water glint")
	check(fx.pennants_now().is_empty(), "Reduce motion: no pennant")
	check(fx.pennant_wave(0.6) == 0 and fx.pennant_wave(1.2) == 0, "Reduce motion: the pennant stands")
	check(army.idle_shift_at(s, 1.0) == Vector2.ZERO, "Reduce motion: a soldier stands")
	check(main.town.flags_view.cloth_wave(0.31) == 0, "Reduce motion: the flag cloth stands")
	Look.reset()

	# A still thing (a map object) never moves.
	var still: Dictionary = army.spawn("melee", Vector2i(26, 46), {"static": true})
	check(army.idle_shift_at(still, 1.0) == Vector2.ZERO, "a still thing (a map object) never sways")
	army.kill(still)


func _distinct_pennants(fx) -> int:
	var seen := {}
	for i in 40:
		seen[fx.pennant_wave(0.05 * float(i))] = true
	return seen.size()


func _sways(army, u: Dictionary) -> bool:
	var seen := {}
	for i in 60:
		seen[army.idle_shift_at(u, 0.1 * float(i))] = true
	return seen.size() >= 2


func _differs(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return true
	for i in a.size():
		if a[i].at != b[i].at:
			return true
	return false


# --- smoke --------------------------------------------------------------------

## `type` at `at`, at once; NO_BUILDING (and no failure) where it does not fit.
func _place(type_id: String, at: Vector2i) -> int:
	if main.economy.try_place(main.catalog.get_type(type_id), at) != "":
		return GridModel.NO_BUILDING
	return main.model.building_at(at)


func _test_smoke(d: Dictionary) -> void:
	print("smoke: Houses and the Manor, finished and on screen, capped")
	var fx = main.idle_fx
	var s: Dictionary = d.smoke
	var puffs := int(s.puffs)
	var rise := float(s.rise_px)
	fx.set_time(0.3)
	var now: Array = fx.smoke_now()
	check(now.size() == puffs, "one House: %d puffs (%d)" % [puffs, now.size()])
	var chimney: Vector2 = Vector2(house_at * 16) + Vector2(CHIMNEY.house)
	var bad := []
	for p in now:
		if p.at.y > chimney.y + 2 or p.at.y < chimney.y - rise or absf(p.at.x - chimney.x) > 4:
			bad.append(p.at)
	check(bad.is_empty(), "every puff is at the chimney and no higher than %d px %s" % [int(rise), str(bad)])
	var greys := {}
	for p in now:
		greys[p.col] = true
	check(greys.size() >= 2, "and they fade as they rise (%d greys)" % greys.size())

	# The Manor smokes too; a Farm does not.
	var manor := _place("manor", _at(Vector2i(6, 2)))
	var farm := _place("farm", _at(Vector2i(10, 2)))
	check(manor != GridModel.NO_BUILDING and farm != GridModel.NO_BUILDING, "(set-up) Manor and Farm")
	fx.set_time(0.3)
	var n2: int = fx.smoke_now().size()
	check(n2 == puffs * 2, "House + Manor: %d puffs (%d)" % [puffs * 2, n2])
	var farm_rect := Rect2(Vector2(_at(Vector2i(10, 2))) * 16, Vector2(32, 32))
	var in_farm := 0
	for p in fx.smoke_now():
		if farm_rect.has_point(p.at):
			in_farm += 1
	check(in_farm == 0, "a Farm smokes not at all (%d)" % in_farm)

	# ALIVE stage 5's ambience loop already smokes a House: one plume a chimney.
	var amb = main.ambience
	var was_on: bool = amb.enabled
	amb.enabled = true
	check(fx.loop_smokes("house"), "the ambience's House loop draws smoke (data/ambience.json)")
	check(not fx.loop_smokes("manor"), "the Manor's loop is a pennant, not smoke")
	fx.set_time(0.3)
	check(fx.smoke_now().size() == puffs, "no second smoke on a House while the loop smokes it (%d)" % fx.smoke_now().size())
	amb.enabled = was_on

	# Off screen: a House out of the camera's view adds nothing, on it smokes.
	main.camera.set_cam(Vector2i(24, 44) * 16)
	var far_at := _far()
	var far := _place("house", far_at)
	check(far != GridModel.NO_BUILDING, "(set-up) a House far from the camera at %s" % str(far_at))
	fx.set_time(0.3)
	check(fx.smoke_now().size() == n2, "a House off screen adds no puff (%d)" % fx.smoke_now().size())
	main.camera.set_cam(far_at * 16)
	var seen_far := 0
	var far_air := Rect2(Vector2(far_at * 16) + Vector2(10, -12), Vector2(36, 30))
	for p in fx.smoke_now():
		if far_air.has_point(p.at):
			seen_far += 1
	check(seen_far == puffs, "the same House smokes once the camera shows it (%d of %d puffs at it)" % [seen_far, puffs])
	main.camera.set_cam(Vector2i(24, 44) * 16)
	main.economy.try_remove(far_at)

	# The cap holds with many Houses on screen.
	var placed := 0
	for i in 18:
		var at := _at(Vector2i(2 + (i % 6) * 2, 6 + (i / 6) * 2))
		if _place("house", at) != GridModel.NO_BUILDING:
			placed += 1
	fx.set_time(0.3)
	var capped: int = fx.smoke_now().size()
	check(placed >= 10, "(set-up) %d more Houses stand" % placed)
	check(capped <= int(s.cap), "the puff cap holds: %d puffs (cap %d)" % [capped, int(s.cap)])
	check(capped == int(s.cap), "many Houses reach the cap exactly (%d)" % capped)


# --- a site --------------------------------------------------------------------

func _test_site() -> void:
	print("a House site smokes not at all until it stands")
	var fx = main.idle_fx
	var at := _at(Vector2i(4, 4))
	var why: String = main.economy.try_place(main.catalog.get_type("house"), at)
	var id: int = main.model.building_at(at)
	check(why == "" and id != GridModel.NO_BUILDING and str(main.model.get_building(id).type) == "site",
		"(set-up) a House site at %s (%s)" % [str(at), why])
	fx.set_time(0.3)
	check(fx.smoke_now().is_empty(), "a site smokes not at all (%d)" % fx.smoke_now().size())
	# The same tile, the House finished at once (construction off): it smokes.
	main.economy.try_remove(at)
	ConstructionScript.forced = 0
	var id2 := _place("house", at)
	check(id2 != GridModel.NO_BUILDING, "(set-up) the finished House on the same tiles")
	fx.set_time(0.3)
	check(fx.smoke_now().size() == int(main.idle_fx.cfg.smoke.puffs),
		"the finished House on the same tiles smokes (%d)" % fx.smoke_now().size())


# --- water glints -------------------------------------------------------------
func _test_glints(d: Dictionary) -> void:
	print("water glints: light pixels on water tiles on screen, capped")
	var fx = main.idle_fx
	var g: Dictionary = d.glints
	# Meadow's water: [12,17,4,5] and the patches beside it (data/maps/meadow.json).
	main.camera.set_cam(Vector2i(14, 20) * 16)
	var found := {}
	var shown := 0
	var bad := []
	var most := 0
	for i in 60:
		fx.set_time(0.05 * float(i) + 0.1)
		var now: Array = fx.glints_now()
		most = maxi(most, now.size())
		shown += now.size()
		for p in now:
			found[p.tile] = true
			if main.model.terrain_at(p.tile) != "water":
				bad.append(p.tile)
	check(shown > 0, "glints show on the water (%d over 3 s)" % shown)
	check(bad.is_empty(), "never a glint on dry land %s" % str(bad))
	check(found.size() >= 2, "more than one water tile glints over time (%d)" % found.size())
	check(most <= int(g.cap), "at most %d at once (%d)" % [int(g.cap), most])
	# Off the water: the camera over the grass band shows none.
	main.camera.set_cam(Vector2i(24, 52) * 16)
	var land := 0
	for i in 20:
		fx.set_time(0.11 * float(i))
		for p in fx.glints_now():
			if main.model.terrain_at(p.tile) != "water":
				land += 1
	check(land == 0, "no glint off the water (%d)" % land)


# --- the wolf -----------------------------------------------------------------

func _make_soldier(at: Vector2i) -> Dictionary:
	var u: Dictionary = main.army.spawn("melee", at)
	u.guard = at
	u.goal = at
	u.path.clear()
	u.order = "idle"
	return u


func _wolf() -> Dictionary:
	for u in main.army.units:
		if u.has("wolf"):
			return u
	var u: Dictionary = main.army.spawn("wolf", Vector2i(24, 45),
		{"wolf": true, "look": "wolf", "wtask": "sit", "wt": 999.0})
	u.guard = Vector2i(24, 45)
	u.goal = Vector2i(24, 45)
	u.path.clear()
	u.order = "idle"
	return u


func _test_wolf() -> void:
	print("the wolf: it breathes, flicks its tail, and its shadow follows Look.shadows")
	var w := _wolf()
	var army = main.army
	check(not w.is_empty() and w.has("wolf"), "(set-up) a wolf unit stands still")
	check(not army.is_moving(w), "(set-up) and it is not walking")
	var up := 0
	for i in 30:
		if army.idle_shift_at(w, 0.05 * float(i)).y < 0:
			up += 1
	check(up > 0 and up < 30, "it breathes: one pixel up now and then (%d of 30 moments)" % up)
	check(army.idle_shift_at(w, 0.0).x == 0.0, "and it stays in one column")
	var flicks := 0
	for i in 40:
		if army.wolf_flick_at(w, 0.1 * float(i)):
			flicks += 1
	check(flicks > 0 and flicks < 40, "its tail flicks now and then (%d of 40 moments)" % flicks)
	# The contact shadow: the pill every other unit has, and the switch.
	Look.reset()
	var sh: Array = army.unit_shadow(w)
	check(sh.size() == 2, "a contact shadow under the wolf's feet (%d rows)" % sh.size())
	if sh.size() == 2:
		var foot: float = army.elevated_pos(w).round().y + 4
		check(sh[0].position.y >= foot - 1 and sh[0].position.y <= foot + 1,
			"right at its feet (row %.0f, feet %.0f)" % [sh[0].position.y, foot])
	Look.shadows = false
	check(army.unit_shadow(w).is_empty(), "Look.shadows off: no shadow under the wolf")
	check(army.unit_shadow(_make_soldier(Vector2i(23, 46))).is_empty(), "Look.shadows off: none under a soldier")
	Look.reset()
	check(not army.unit_shadow(_make_soldier(Vector2i(25, 46))).is_empty(), "Look.shadows on: the soldier's shadow is back")
	# Reduce motion stops the breathing and the flick, not the shadow's switch.
	Look.reduce_motion = true
	check(army.idle_shift_at(w, 0.4) == Vector2.ZERO, "Reduce motion: the wolf stands still")
	check(not army.wolf_flick_at(w, 0.4), "Reduce motion: no tail flick")
	Look.reset()


# --- soldiers -----------------------------------------------------------------

func _test_soldiers() -> void:
	print("soldiers shift their weight while standing")
	var army = main.army
	var a := _make_soldier(Vector2i(21, 45))
	var b := _make_soldier(Vector2i(25, 45))
	var moved := 0
	var both_same := 0
	for i in 40:
		var t := 0.1 * float(i)
		var pa: Vector2 = army.idle_shift_at(a, t)
		var pb: Vector2 = army.idle_shift_at(b, t)
		if pa != Vector2.ZERO:
			moved += 1
		if pa == pb:
			both_same += 1
	check(moved > 0 and moved < 40, "a standing soldier sways now and then (%d of 40)" % moved)
	check(both_same < 40, "each from its own phase: two soldiers differ (%d of 40 the same)" % both_same)
	var sideways := 0
	for i in 80:
		if army.idle_shift_at(a, 0.1 * float(i)).x != 0.0:
			sideways += 1
	check(sideways > 0, "the sway is sideways (%d of 80 moments)" % sideways)
	check(army.idle_shift_at(a, 0.3).y == 0.0, "one pixel, never off its feet")
	# Walking: no sway (the walk frames are the motion).
	a.goal = Vector2i(30, 45)
	a.path = [Vector2i(21, 45), Vector2i(30, 45)] as Array[Vector2i]
	check(army.idle_shift_at(a, 0.3) == Vector2.ZERO, "a walking soldier does not sway")
	a.path.clear()
	a.goal = a.guard


# --- villagers ----------------------------------------------------------------

func _test_walkers() -> void:
	print("villagers standing at their door fidget, each on its own phase")
	var walkers = main.town.view.walkers
	check(walkers != null, "(set-up) the town has walkers")
	if walkers == null:
		return
	var w := {"home": 3, "work": 7, "variant": 1, "path": [Vector2i(5, 40)], "back": false,
		"idx": 0, "pos": Vector2(5 * 16 + 8, 40 * 16 + 13), "wait": 2.0, "walked": 0.0}
	var w2 := {"home": 9, "work": 7, "variant": 2, "path": [Vector2i(5, 40)], "back": false,
		"idx": 0, "pos": Vector2(6 * 16 + 8, 40 * 16 + 13), "wait": 2.0, "walked": 0.0}
	check(not walkers.is_outside(w), "(set-up) a villager waiting at its door is inside")
	var poses := {}
	for i in 140:
		poses[walkers.idle_pose(w, 0, 0.1 * float(i))] = true
	check(poses.size() >= 3, "it looks about and sits: %d poses over 14 s" % poses.size())
	var sits := 0
	var whole := true
	for o in poses:
		if o.y > 0.0:
			sits += 1
		if o.x != roundf(o.x) or o.y != roundf(o.y) or o.x < -1.0 or o.x > 1.0 or o.y < 0.0 or o.y > 1.0:
			whole = false
	check(sits > 0, "and one of them is a sit (1 px lower)")
	check(whole, "whole pixels only, at most 1 px each way")
	var same := 0
	for i in 140:
		if walkers.idle_pose(w, 0, 0.1 * float(i)) == walkers.idle_pose(w2, 0, 0.1 * float(i)):
			same += 1
	check(same < 140, "two villagers do not move in step (%d of 140 the same)" % same)
	Look.reduce_motion = true
	check(walkers.idle_pose(w, 0, 1.0) == Vector2.ZERO, "Reduce motion: the villager stands still")
	Look.reset()


# --- flags --------------------------------------------------------------------

func _test_flags() -> void:
	print("the army flags' cloth waves")
	var fv = main.town.flags_view
	var seen := {}
	var changes := 0
	var prev := 999
	for i in 30:
		var v: int = fv.cloth_wave(0.05 * float(i))
		check(v >= -1 and v <= 1, "the cloth's last column moves at most 1 px (%d)" % v)
		if v != prev:
			changes += 1
		prev = v
		seen[v] = true
	check(seen.size() >= 2, "it waves: %d cloth frames over 1.5 s" % seen.size())
	check(changes >= 2, "and the wave changes over time (%d changes)" % changes)


# --- save ---------------------------------------------------------------------

func _test_save() -> void:
	print("nothing in a save changes")
	Look.reset()
	var a := JSON.stringify(main.collect_state())
	Look.reduce_motion = true
	var b := JSON.stringify(main.collect_state())
	Look.reset()
	check(a == b, "Reduce motion changes no saved number")
	var st: Dictionary = main.collect_state()
	check(not st.has("idle_fx") and not st.has("idle"), "the state carries no idle field")
	check(SaveGame.write(FILE, st) == "", "saved")
	var back: Dictionary = SaveGame.read(FILE)
	var ok: bool = bool(back.get("ok", false))
	check(ok and SaveGame.check_state(back.get("state", {})) == "", "the file reads and checks (%s)" % str(back.get("error", "")))
	check(ok and _same(back.get("state", {}), st), "and reads back the same state")


## Deep compare of two states (a JSON round trip turns whole numbers into
## floats: compare numbers as numbers).
func _same(a, b) -> bool:
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for k in a:
			if not b.has(k) or not _same(a[k], b[k]):
				return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i], b[i]):
				return false
		return true
	if (a is int or a is float) and (b is int or b is float):
		return absf(float(a) - float(b)) < 0.0001
	return a == b
