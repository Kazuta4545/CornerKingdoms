extends "res://tests/test_base.gd"
## Desire banner (village mode): the flag next to the Keep that shows the
## town's top unmet wants.
##   godot --headless --path . -s res://tests/test_desire_banner.gd
## Ranking (weight x people, empty groups ignored), the content icon, at most
## 3 icons, the banner tile (outside the Keep, free, walkable, never a
## building), click / Esc / outside click on the panel and its texts, the hover
## line, hidden in the dungeon view and without a Keep, one banner per city,
## the sway frames and the art files.

const PATH := "user://test_desire_banner.cfg"
const Village := preload("res://scripts/village.gd")
const BannerScript := preload("res://scripts/desire_banner.gd")

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	test_rank()
	await _test_off()
	Village.forced = 1
	main = await new_main()
	main.caves.set_process(false)
	main.raids.set_process(false)
	await _test_no_keep()
	await _test_spot()
	await _test_live_ranking()
	await _test_sway_and_art()
	await _test_click_panel()
	await _test_panel_everywhere()
	await _test_hover()
	await _test_dungeon_view()
	await _test_keep_gone()
	await _test_one_per_city()
	main.free()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("desire banner tests")


func place(type: String, at: Vector2i) -> int:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	if why != "":
		print("  place %s at %s: %s" % [type, at, why])
	return main.model.building_at(at)


## A Desires with the given wants unmet (everything else met and active).
func desires_with(unmet_ids: Array) -> Desires:
	var ds := Desires.new(["farmer", "woodcutter", "miner", "trader", "idle"])
	for d in ds.defs:
		var id := str(d.id)
		ds.active[id] = true
		ds.met[id] = not unmet_ids.has(id)
	return ds


func ids_of(rows: Array) -> Array:
	return rows.map(func(r): return r.id)


# --- Ranking (no scene) --------------------------------------------------------

func test_rank() -> void:
	var counts := {"farmer": 1, "woodcutter": 0, "miner": 5, "trader": 0, "idle": 0}
	var ds := desires_with(["shelter", "food"])
	var rows: Array = BannerScript.rank(ds, counts, 3)
	check(ids_of(rows) == ["food", "shelter"], "food (40 x 6 people) ranks above a home (30 x 6): %s" % [ids_of(rows)])
	check(is_equal_approx(float(rows[0].score), 240.0), "food score = 40 x (1 farmer + 5 miners) = 240, got %s" % rows[0].score)
	check(is_equal_approx(float(rows[1].score), 180.0), "home score = 30 x 6 = 180, got %s" % rows[1].score)
	check(rows[0].groups == ["farmer", "miner"], "food is wanted by the groups that have people: %s" % [rows[0].groups])

	# Empty groups do not count: with nobody in any group nothing is wanted.
	ds = desires_with(["market", "food"])
	var nobody := {"farmer": 0, "woodcutter": 0, "miner": 0, "trader": 0, "idle": 0}
	check(BannerScript.rank(ds, nobody, 3).is_empty(), "no people anywhere: nothing is ranked")
	var only_idle := {"farmer": 0, "woodcutter": 0, "miner": 0, "trader": 0, "idle": 2}
	var oi: Array = BannerScript.rank(ds, only_idle, 3)
	check(oi.size() == 2 and oi[0].groups == ["idle"] and oi[1].groups == ["idle"], "only idle villagers: only they want things: %s" % [oi])
	ds = desires_with(["market"])
	var r0: Array = BannerScript.rank(ds, counts, 3)
	check(r0[0].groups == ["farmer", "miner"], "no traders: the Market is wanted by the groups that have people: %s" % [r0[0].groups])
	counts.trader = 1
	rows = BannerScript.rank(ds, counts, 3)
	check(ids_of(rows) == ["market"] and rows[0].groups.has("trader"), "one trader makes the Market count")
	check(is_equal_approx(float(rows[0].score), 10.0 * 2.0 * 1.0 + 10.0 * 1.0 * 1.0 + 10.0 * 5.0), "Market score = sum of weight x people over the groups, got %s" % rows[0].score)

	# Weight x people decides, not the desire's base weight: 5 miners x safety 20 x 1.5 beat 1 farmer x food 40.
	counts = {"farmer": 1, "woodcutter": 0, "miner": 5, "trader": 0, "idle": 0}
	ds = desires_with(["food", "safety"])
	rows = BannerScript.rank(ds, counts, 3)
	check(ids_of(rows) == ["safety", "food"] or ids_of(rows) == ["food", "safety"], "both listed")
	var safety_score := 20.0 * 1.0 * 1.0 + 20.0 * 1.5 * 5.0
	check(is_equal_approx(float(rows[0 if rows[0].id == "safety" else 1].score), safety_score), "safety = 20 x 1 + 20 x 1.5 x 5 = %s" % safety_score)
	counts = {"farmer": 9, "woodcutter": 0, "miner": 0, "trader": 0, "idle": 0}
	rows = BannerScript.rank(ds, counts, 3)
	check(ids_of(rows) == ["food", "safety"], "9 farmers: food (360) above safety (180): %s" % [ids_of(rows)])

	# A group with weight 0 for a desire does not want it (woodcutters and firewood).
	counts = {"farmer": 0, "woodcutter": 4, "miner": 0, "trader": 0, "idle": 1}
	ds = desires_with(["wood"])
	rows = BannerScript.rank(ds, counts, 3)
	check(rows.size() == 1 and rows[0].groups == ["idle"], "woodcutters do not want firewood: %s" % [rows[0].groups if rows.size() else "none"])
	check(is_equal_approx(float(rows[0].score), 10.0), "wood score = 10 x 1 idle = 10")

	# Not active = not wanted, even when 'met' says false.
	ds = desires_with(["food"])
	ds.active["food"] = false
	check(BannerScript.rank(ds, counts, 3).is_empty(), "an inactive want is not ranked")

	# At most max_icons; nothing unmet = empty.
	counts = {"farmer": 1, "woodcutter": 1, "miner": 1, "trader": 1, "idle": 1}
	ds = desires_with(["shelter", "food", "wood", "safety", "market", "rest"])
	check(BannerScript.rank(ds, counts, 3).size() == 3, "six unmet wants: 3 rows")
	check(BannerScript.rank(ds, counts, 2).size() == 2, "max 2: 2 rows")
	check(BannerScript.rank(desires_with([]), counts, 3).is_empty(), "nothing unmet: no rows")
	# Equal scores keep the order of data/desires.json.
	var tie := desires_with(["wood", "rest"])
	var counts1 := {"farmer": 0, "woodcutter": 0, "miner": 0, "trader": 0, "idle": 2}
	check(ids_of(BannerScript.rank(tie, counts1, 3)) == ["wood", "rest"], "equal scores: desires.json order")


# --- Scene ---------------------------------------------------------------------

func _test_off() -> void:
	Village.forced = 0
	var m: Node = await new_main()
	check(m.town.banner == null, "village mode off: no banner")
	m.free()
	Village.forced = -1


func _test_no_keep() -> void:
	var b: Node2D = main.town.banner
	check(b != null and b.get_parent() == main.town.view, "village mode: the city has a banner under its map view")
	await frames(2)
	check(not b.visible, "no Keep yet: the banner is hidden")
	check(not b.is_open(), "no Keep: no panel")


func _test_spot() -> void:
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 5000.0
	var keep := place("keep", Vector2i(22, 38))
	await frames(3)
	var b: Node2D = main.town.banner
	b.refresh()
	check(b.visible and b.is_visible_in_tree(), "Keep placed: the banner shows")
	var info: Dictionary = main.model.get_building(keep)
	var foot: Rect2i = Rect2i(info.origin, info.size)
	var cell: Vector2i = b.cell
	check(not foot.has_point(cell), "banner tile %s is outside the Keep %s" % [cell, foot])
	check(foot.grow(1).has_point(cell), "banner tile is just outside the Keep (1 tile ring)")
	check(main.model.building_at(cell) == GridModel.NO_BUILDING, "banner tile is not a building tile")
	check(main.model.is_free(cell), "banner tile is free ground (no terrain feature)")
	check(main.town.view.walkers.is_walkable(cell), "banner tile is walkable (not solid)")
	# It is decoration: building on its tile is allowed and the banner steps aside.
	var before := cell
	var h := place("house", cell)
	check(h != GridModel.NO_BUILDING, "a house can be built on the banner tile")
	b.refresh()
	check(b.cell != before and b.cell != GridModel.NO_TILE, "the banner moved to another tile: %s" % b.cell)
	check(main.model.is_free(b.cell) and not foot.has_point(b.cell), "new tile free and outside the Keep")
	# the terrain was not changed by the banner
	check(main.model.terrain_at(b.cell) == "", "no terrain marked under the banner")


func _test_live_ranking() -> void:
	var b: Node2D = main.town.banner
	var ds: Desires = main.town.desires
	# Quiet the real game clock: this test sets active / met (and the people) by hand.
	main.set_process(false)
	for d in ds.defs:
		ds.active[str(d.id)] = true
		ds.met[str(d.id)] = true
	b.refresh()
	check(b.is_content() and b.shown == ["content"], "nothing unmet: a single content icon (%s)" % [b.shown])
	ds.met["food"] = false
	b.refresh()
	check(b.shown == ["food"] and not b.is_content(), "food unmet: just the food icon (%s)" % [b.shown])
	var changes: int = b.changes
	b.refresh()
	b.refresh()
	check(b.changes == changes, "same ranking: the icons are not touched")
	ds.met["shelter"] = false
	ds.met["wood"] = false
	b.refresh()
	check(b.shown.size() == 3 and b.shown[0] == "food", "three unmet: three icons, food first (%s)" % [b.shown])
	check(b.changes == changes + 1, "ranking changed: icons changed once")
	for id in ["rest", "market", "safety"]:
		ds.met[id] = false
	b.refresh()
	check(b.shown.size() == 3, "six unmet: still 3 icons (%s)" % [b.shown])
	for d in ds.defs:
		ds.met[str(d.id)] = true
	b.refresh()
	check(b.is_content(), "everything met again: content")


func _test_sway_and_art() -> void:
	var b: Node2D = main.town.banner
	var seq: Array = b.cfg.sway.sequence
	var fps := float(b.cfg.sway.fps)
	check(b.cfg.sway.frames.size() >= 2 and b.cfg.sway.frames.size() <= 3, "2-3 sway frames")
	check(fps <= 2.0, "slow sway (%s fps)" % fps)
	var seen := {}
	for i in seq.size():
		main.town.view.anim_time = (float(i) + 0.5) / fps
		seen[b.frame_index()] = true
	check(seen.size() == b.cfg.sway.frames.size(), "the sequence plays every frame: %s" % [seen.keys()])
	main.town.view.anim_time = 0.0
	check(b.frame_index() == int(seq[0]), "frame 0 at time 0")
	var files := ["banner_pole.png"]
	for f in b.cfg.sway.frames.size():
		files.append("banner_cloth_%d.png" % f)
		files.append("banner_cloth_ok_%d.png" % f)
	for id in ["home", "food", "wood", "safety", "market", "rest", "content"]:
		files.append("banner_icon_%s.png" % id)
	for f in files:
		check(ResourceLoader.exists("res://assets/sprites/fx/" + f), "art exists: " + f)
	for d in main.town.desires.defs:
		var icon: String = str(b.cfg.icons.get(str(d.id), ""))
		check(icon != "" and ResourceLoader.exists("res://assets/sprites/fx/banner_icon_%s.png" % icon), "desire %s has a banner icon (%s)" % [d.id, icon])
	var cloth: Texture2D = load("res://assets/sprites/fx/banner_cloth_0.png")
	check(cloth.get_width() == int(b.cfg.box[0]) and cloth.get_height() == int(b.cfg.box[1]), "cloth sprite %dx%d is the box" % [cloth.get_width(), cloth.get_height()])
	check(b.cfg.box[0] <= 24 and b.cfg.box[1] <= 40, "banner box fits the 256 px view")


## A window point over bare map: not on any UI, the open panel or the banner.
func free_point(avoid: Vector2) -> Vector2:
	var b: Node2D = main.town.banner
	for y in range(30, 200, 10):
		for x in range(10, 250, 10):
			var q := Vector2(x, y)
			if main.view.over_ui(q) or q.distance_to(avoid) < 24.0:
				continue
			if b.panel.visible and b.panel.get_global_rect().grow(4).has_point(q):
				continue
			return q
	return Vector2(-1, -1)


## Window position of the banner centre after centring the camera on it.
func show_banner() -> Vector2:
	var b: Node2D = main.town.banner
	b.refresh()
	main.camera.jump_to(b.hit_rect().get_center())
	await frames(2)
	return scr(b.hit_rect().get_center())


func _test_click_panel() -> void:
	var b: Node2D = main.town.banner
	var ds: Desires = main.town.desires
	# People: farmers and miners with nobody idle, so the group texts are exact.
	place("farm", Vector2i(26, 34))
	place("quarry", Vector2i(18, 42))
	for at in [Vector2i(19, 37), Vector2i(19, 35), Vector2i(21, 35)]:
		place("house", at)
	await frames(2)
	var j: Jobs = main.economy.jobs
	var guard := 0
	while j.idle() > 0 and guard < 12:
		var kind := "farmer" if guard % 2 == 0 else "miner"
		if j.can_add(kind) != "":
			kind = "miner" if kind == "farmer" else "farmer"
		if j.can_add(kind) != "":
			break
		j.add(kind)
		guard += 1
	print("  people: farmers %d miners %d idle %d" % [j.count("farmer"), j.count("miner"), j.idle()])
	for d in ds.defs:
		ds.active[str(d.id)] = true
		ds.met[str(d.id)] = true
	ds.met["wood"] = false
	ds.met["food"] = false
	var p: Vector2 = await show_banner()
	check(b.shown == ["food", "wood"], "banner shows food then firewood: %s" % [b.shown])
	check(not b.is_open(), "panel closed at first")
	var hr: Rect2 = b.hit_rect()
	check(hr.size.x >= 16.0 and hr.size.y >= 16.0, "hit area at least 16x16 game px: %s" % hr.size)
	check(Rect2(0, 0, 256, 256).has_point(p), "banner is on screen at %s" % p)
	click(MOUSE_BUTTON_LEFT, p)
	await frames(2)
	check(b.is_open(), "click on the banner opens the panel")
	check(b.panel.visible and b.panel.is_visible_in_tree(), "panel is visible")
	var rows: Array = b.panel_rows()
	check(rows.size() == 2, "one row per shown want: %d" % rows.size())
	check(rows[0].text == ds.want_text("food"), "row 1 text '%s'" % rows[0].text)
	check(rows[1].text == ds.want_text("wood"), "row 2 text '%s'" % rows[1].text)
	var names: Array = []
	for g in ["farmer", "miner", "idle"]:
		if j.group_count(g) > 0:
			names.append(b.cfg.group_names[g])
	check(rows[0].groups == ", ".join(names), "food wanted by '%s' (expected '%s')" % [rows[0].groups, ", ".join(names)])
	check(rows[0].icon != null and rows[1].icon != null, "every row has an icon")
	var win := Rect2(Vector2.ZERO, Vector2(256, 256))
	var pr: Rect2 = b.panel.get_global_rect()
	check(win.encloses(pr), "panel inside the 256 window: %s" % pr)
	check(pr.end.y <= main.toolbar.get_global_rect().position.y, "panel ends above the toolbar")
	check(not pr.has_point(p), "panel does not cover the banner's middle (so clicking it again works)")
	var banner_screen := Rect2(p - hr.size / 2.0, hr.size)
	var cover := pr.intersection(banner_screen)
	check(cover.size.x * cover.size.y <= banner_screen.size.x * banner_screen.size.y * 0.4, "panel covers at most 40%% of the banner (%s)" % [cover.size])
	check(b.panel in main.town.view.ui_blockers, "the map ignores clicks on the panel")
	# click again closes
	click(MOUSE_BUTTON_LEFT, p)
	await frames(2)
	check(not b.is_open(), "clicking the banner again closes the panel")
	# Esc closes it, the pause menu does not open
	click(MOUSE_BUTTON_LEFT, p)
	await frames(2)
	check(b.is_open(), "reopened")
	key(KEY_ESCAPE)
	await frames(2)
	check(not b.is_open(), "Esc closes the panel")
	check(not main.menu.is_open(), "Esc closed only the panel, the pause menu stays shut")
	# a second Esc with nothing open goes on to the menu as before
	# tap outside closes
	click(MOUSE_BUTTON_LEFT, p)
	await frames(2)
	var far := free_point(p)
	check(far.x >= 0.0, "found a free map point to tap: %s" % far)
	click(MOUSE_BUTTON_LEFT, far)
	await frames(2)
	check(not b.is_open(), "a tap outside closes the panel")
	# a demolish tool in hand: the click goes to the tool, not the banner
	main.view.set_demolish(true)
	click(MOUSE_BUTTON_LEFT, p)
	await frames(2)
	check(not b.is_open(), "with a tool in hand the banner does not open")
	main.view.set_demolish(false)
	# changing wants while open: the rows follow
	click(MOUSE_BUTTON_LEFT, p)
	await frames(2)
	ds.met["shelter"] = false
	b.refresh()
	check(b.panel_rows().size() == b.shown.size() and b.shown.size() == 3, "panel rows follow the ranking (%d)" % b.panel_rows().size())
	for d in ds.defs:
		ds.met[str(d.id)] = true
	b.refresh()
	await frames(2)
	var rc: Array = b.panel_rows()
	check(rc.size() == 1 and rc[0].text != "" and rc[0].groups == "", "content: one row, no group line (%s)" % [rc])
	check(b.panel.get_global_rect().size.y > 0, "content panel has a size")
	b.close()
	await frames(1)


## The panel stays in the window, above the toolbar and off the banner's middle wherever the camera puts the banner.
func _test_panel_everywhere() -> void:
	var b: Node2D = main.town.banner
	var ds: Desires = main.town.desires
	for d in ds.defs:
		ds.active[str(d.id)] = true
		ds.met[str(d.id)] = false   # all six unmet: the tallest panel
	b.refresh()
	check(b.shown.size() == 3, "tallest case: 3 wants")
	var bad := 0
	var tried := 0
	for off in [Vector2(0, 0), Vector2(0, 40), Vector2(0, -40), Vector2(0, 70), Vector2(0, -70), Vector2(-90, 0), Vector2(90, 0), Vector2(100, 60), Vector2(-100, -50)]:
		main.camera.jump_to(b.hit_rect().get_center() + off)
		await frames(2)
		b.open()
		await frames(2)
		var pr: Rect2 = b.panel.get_global_rect()
		var c := scr(b.hit_rect().get_center())
		var ok: bool = Rect2(0, 0, 256, 256).encloses(pr) and pr.end.y <= main.toolbar.get_global_rect().position.y + 0.5
		# (banner centred on screen +- off: only judge the middle when it is on screen)
		if Rect2(0, 0, 256, 256).has_point(c):
			ok = ok and not pr.has_point(c)
		tried += 1
		if not ok:
			bad += 1
			print("  panel %s banner centre %s (camera offset %s)" % [pr, c, off])
		b.close()
	check(bad == 0, "panel placement fine at %d camera positions (%d bad)" % [tried, bad])
	check(b.panel.get_global_rect().size.y <= 100.0, "tallest panel is %s px high" % b.panel.get_global_rect().size.y)
	for d in ds.defs:
		ds.met[str(d.id)] = true
	b.refresh()


func _test_hover() -> void:
	var b: Node2D = main.town.banner
	var ds: Desires = main.town.desires
	for d in ds.defs:
		ds.active[str(d.id)] = true
		ds.met[str(d.id)] = true
	ds.met["market"] = false
	var p: Vector2 = await show_banner()
	var away := free_point(p)
	motion(away)
	await frames(2)
	main.show_message("", 0.0)
	motion(p)
	await frames(2)
	var line: String = main.toolbar._status.text
	check(line.contains("Market"), "hovering the banner shows the top want on the status line: '%s'" % line)
	motion(away)
	await frames(1)
	for d in ds.defs:
		ds.met[str(d.id)] = true
	b.refresh()
	main.show_message("", 0.0)
	motion(p)
	await frames(2)
	check(main.toolbar._status.text.to_lower().contains("content"), "content banner hover: '%s'" % main.toolbar._status.text)
	motion(away)
	await frames(1)


func _test_dungeon_view() -> void:
	var b: Node2D = main.town.banner
	var ds: Desires = main.town.desires
	ds.met["food"] = false
	var p: Vector2 = await show_banner()
	click(MOUSE_BUTTON_LEFT, p)
	await frames(2)
	check(b.is_open(), "panel open before the dungeon")
	var w: Node2D = main.dungeons.world("hollow")
	w.start_run()
	main.dungeons.show_view("hollow")
	await frames(3)
	check(not b.is_visible_in_tree(), "dungeon view: the banner is hidden")
	check(not b.is_open(), "dungeon view: the panel closes")
	click(MOUSE_BUTTON_LEFT, Vector2(128, 100))
	await frames(2)
	check(not b.is_open(), "dungeon view: clicks do not open it")
	main.dungeons.show_view("")
	await frames(3)
	check(b.is_visible_in_tree(), "back in the town: the banner shows again")
	ds.met["food"] = true


func _test_keep_gone() -> void:
	var b: Node2D = main.town.banner
	var keep: int = main.territory.keep_id()
	var origin: Vector2i = main.model.get_building(keep).origin
	var p: Vector2 = await show_banner()
	click(MOUSE_BUTTON_LEFT, p)
	await frames(2)
	check(b.is_open(), "panel open")
	main.model.remove_at(origin)
	await frames(2)
	b.refresh()
	check(not main.territory.has_keep(), "the Keep is gone")
	check(not b.visible, "Keep destroyed: the banner is hidden")
	check(not b.is_open(), "Keep destroyed: the panel closes")
	click(MOUSE_BUTTON_LEFT, p)
	await frames(2)
	check(not b.is_open(), "no banner without a Keep: a click does nothing")
	check(main.model.building_at(b.cell) == GridModel.NO_BUILDING if b.cell != GridModel.NO_TILE else true, "still never on a building")


func _test_one_per_city() -> void:
	var seen := 0
	var banners: Array = []
	for t in main.towns:
		check(t.banner != null, "city %d has a banner" % t.index)
		if t.banner:
			check(t.banner.town == t, "banner %d reads its own city" % t.index)
			check(t.banner.get_parent() == t.view, "banner %d lives under its own map" % t.index)
			check(not banners.has(t.banner), "banner %d is its own node" % t.index)
			banners.append(t.banner)
	var stack: Array = [main]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.get_script() == BannerScript:
			seen += 1
		stack.append_array(n.get_children())
	check(seen == main.towns.size(), "%d banner node(s) for %d city(ies)" % [seen, main.towns.size()])
