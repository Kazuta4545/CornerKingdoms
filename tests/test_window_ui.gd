extends "res://tests/test_base.gd"
## Full screen stage 2 (docs/FULLSCREEN_PLAN.md): every bar, panel, popup and
## overlay of the game sits inside the canvas and in its place at any canvas
## main.apply_canvas() sets - 256 x 256 (today's game), 480 x 270, 640 x 360,
## 683 x 384, 960 x 540 - and moves when the canvas changes while the game runs.
## Corner mode is today's game, number for number: every rect a fresh boot puts
## on screen at 256 x 256 is captured first and checked again at the end.
## Nothing a player can reach calls apply_canvas yet (stage 4 adds the switch).
##   godot --headless --path . -s res://tests/test_window_ui.gd

const STRIP := 48
const Village := preload("res://scripts/village.gd")
const Achievement := preload("res://scripts/achievements.gd")
const DayNight := preload("res://scripts/day_night.gd")
const CANVASES := [Vector2i(256, 256), Vector2i(480, 270), Vector2i(640, 360), Vector2i(683, 384), Vector2i(960, 540)]

## A stand-in for the wolf (test_wolf_unit covers the real one): the Den panel's
## placement is what this suite measures, and the panel closes itself when its
## wolf is missing or the Den is gone.
class StubWolf:
	extends RefCounted
	var form := "grey"
	var job := "free"
	var spirit := 0.0
	var cfg := {"spirit": {"max": 100.0, "night_at": -60.0, "frost_at": 60.0, "night_leave": -40.0, "frost_leave": 40.0}}
	func den_id() -> int: return 7
	func form_name() -> String: return "Grey Elder"
	func lean_text() -> String: return "even"
	func status_text() -> String: return "Resting at the Den"

var main: Node
var keep := 0
var boot := {}                    ## piece -> Rect2, captured at 256 x 256 before any canvas change
var boot_canvas := Vector2i.ZERO


func _initialize() -> void:
	SettingsStore.default_path = "user://test_window_ui.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Achievement.file_path()))
	Village.forced = 1                # quests, hints, achievements, the People panel, the banner
	DayNight.forced = 1               # the look's layer: the overlay must cover the whole canvas
	main = await new_main()
	main.army.animate = false
	main.caves.set_process(false)
	main.dungeons.set_process(false)
	main.raids.set_process(false)
	await _settle()
	await _make_start_screen()
	await _capture_boot()
	for c in CANVASES:
		await _check_canvas(c)
	await _check_running()
	await _check_back_to_boot()
	main.free()
	Village.forced = -1
	DayNight.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Achievement.file_path()))
	finish("window ui tests")


## A Keep (the desire banner, the shop row and the achievement toast need one).
func _settle() -> void:
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 900.0
	main.territory.bonus = 99.0       # the land bonus lets the Keep stand on the test ground
	main.territory._dirty = true
	var t: Dictionary = main.catalog.get_type("keep")
	for x in range(0, main.model.width):
		if main.economy.try_place(t, Vector2i(x, 40)) == "":
			keep = main.model.building_at(Vector2i(x, 40))
			break
	await frames(3)
	main.town.banner.refresh()
	check(keep != 0, "a Keep stands on row 40 (the banner, the shop row and a toast need it)")
	check(main.town.banner != null and main.town.banner.visible, "the desire banner shows beside the Keep (%s)" % main.town.banner.cell)


## The start screen (created once: show_start_screen adds a layer each call).
func _make_start_screen() -> void:
	main.show_start_screen()
	await frames(2)
	check(main.start_screen != null and main.start_screen.is_open(), "the start screen opened")
	main.start_screen.visible = false
	paused = false        # the suite IS the SceneTree; open() paused it


## Before any apply_canvas: 256 x 256, today's game. Every piece is measured
## where it sits now; the end of the suite checks the same numbers again.
func _capture_boot() -> void:
	boot_canvas = main.canvas_size()
	check(boot_canvas == Vector2i(256, 256), "before any canvas: canvas_size() is 256 x 256 (%s)" % boot_canvas)
	check(root.get_visible_rect().size == Vector2(256, 256), "before any canvas: the viewport is 256 x 256 (%s)" % root.get_visible_rect().size)
	boot = await _rects()
	check(boot.stock == Rect2(0, 0, 256, boot.stock.size.y), "boot: the stock bar spans the 256 px canvas (%s)" % boot.stock)
	check(boot.hud.end.x == 256.0, "boot: the HUD is flush with the 256 px right edge (%s)" % boot.hud)
	check(boot.toolbar.position.y == 208.0 and boot.toolbar.size.x == 256.0 and boot.toolbar.end.y == 256.0,
		"boot: the toolbar is the bottom 48 px strip (%s)" % boot.toolbar)
	check(boot.research.position.x == 10.0, "boot: Research sits at x 10 (centred on 256 px, 236 wide) (%s)" % boot.research)
	check(boot.people.position.x == 22.0, "boot: People sits at x 22 (centred on 256 px, 212 wide) (%s)" % boot.people)
	check(boot.den.position.x == 24.0, "boot: the Den panel sits at x 24 (centred on 256 px, 208 wide) (%s)" % boot.den)


# --- Every rect, with each piece open in turn ---------------------------------------

## Every piece's global rect, each one opened for the measurement and closed
## again. The same function measures the boot and the end of the suite, so the
## two sets are compared exactly.
func _rects() -> Dictionary:
	var d := {}
	main.show_message("Window UI: checking the canvas", 60.0)
	await frames(2)
	d.stock = main.stock_label.get_global_rect()
	d.hud = main.hud.get_global_rect()
	d.minimap = main.hud.minimap.get_global_rect()
	d.toolbar = main.toolbar.get_global_rect()
	d.status = main.toolbar._status.get_global_rect()
	main.village.quest_panel.visible = true
	await frames(1)
	d.quest = main.village.quest_panel.get_global_rect()
	main.research_panel.open()
	await frames(2)
	d.research = main.research_panel.get_global_rect()
	main.research_panel.close()
	main.village.people_panel.open()
	await frames(2)
	d.people = main.village.people_panel.get_global_rect()
	main.village.people_panel.close()
	main.den_panel.open(StubWolf.new(), 7)
	await frames(2)
	d.den = main.den_panel.get_global_rect()
	main.den_panel.close()
	main.research_panel.close()
	main.village.tutorial.check()
	main.village.tutorial.refresh_banner()
	await frames(2)
	if main.village.tutorial.banner.visible:
		d.hint = main.village.tutorial.banner.get_global_rect()
	main.village.achievements._show_toast({"id": "window_ui", "name": "Placement"})
	await frames(1)
	if main.village.achievements.toast.visible:
		d.toast = main.village.achievements.toast.get_global_rect()
	main.menu.open()
	await frames(2)
	d.pause = main.menu.panel.get_global_rect()
	main.menu.show_settings()
	await frames(1)
	d.pause_settings = main.menu.panel.get_global_rect()
	main.menu.show_new_game()
	await frames(1)
	d.pause_new = main.menu.panel.get_global_rect()
	main.menu._show_extra(main.village.achievements.page, Callable())
	await frames(1)
	d.pause_achv = main.menu.panel.get_global_rect()
	main.menu.close()
	await frames(1)
	if main.start_screen != null:
		main.start_screen.visible = true
		await frames(1)
		d.start = main.start_screen.panel.get_global_rect()
		main.start_screen.visible = false
	main.town.banner.open()
	await frames(1)
	d.desire = main.town.banner.panel.get_global_rect()
	main.town.banner.close()
	# the info box of the rightmost building button on show
	main.toolbar.open_shop()
	await frames(1)
	var idx := -1
	for i in main.toolbar._buttons.size():
		if main.toolbar._buttons[i].is_visible_in_tree():
			idx = i
	if idx >= 0:
		main.toolbar._on_hover(idx)
		await frames(2)
		d.info = main.toolbar._info.get_global_rect()
		d.info_button = main.toolbar._buttons[idx].get_global_rect()
	main.toolbar.hide_info()
	main.show_message("", 0.0)
	await frames(1)
	return d


func _inside(r: Rect2, c: Vector2i) -> bool:
	return r.position.x >= -0.5 and r.position.y >= -0.5 and r.end.x <= c.x + 0.5 and r.end.y <= c.y + 0.5


func _centred(r: Rect2, c: Vector2i) -> bool:
	return absf(r.get_center().x - c.x / 2.0) <= 1.0


func _set_canvas(c: Vector2i) -> void:
	main.apply_canvas(c)
	await frames(3)


# --- The bars and panels on one canvas ----------------------------------------------

## The stock bar, the HUD, the toolbar, the map area and every panel and popup
## (centre within 1 px, edges exact, the whole rect inside the canvas).
func _core(c: Vector2i) -> void:
	var tag := "%s:" % c
	check(root.get_visible_rect().size == Vector2(c) and main.canvas_size() == c,
		tag + " the canvas and main.canvas_size() follow it (%s)" % [root.get_visible_rect().size])
	var d: Dictionary = await _rects()
	var stock: Rect2 = d.stock
	check(stock.position.x == 0.0 and stock.position.y == 0.0 and absf(stock.size.x - c.x) <= 0.5,
		tag + " the stock bar spans the width at the top (%s)" % stock)
	var hud: Rect2 = d.hud
	check(absf(hud.end.x - c.x) <= 0.5 and absf(hud.position.y - stock.size.y) <= 0.5,
		tag + " the HUD's right edge is the canvas's right edge, under the stock bar (hud %s, bar %s)" % [hud, stock])
	var tb: Rect2 = d.toolbar
	check(tb.position.x == 0.0 and absf(tb.size.x - c.x) <= 0.5 and absf(tb.position.y - (c.y - STRIP)) <= 0.5 and absf(tb.end.y - c.y) <= 0.5,
		tag + " the toolbar spans the width at the bottom, its top canvas.y - 48 (%s)" % tb)
	check(main.map_bottom() == c.y - STRIP, tag + " the map area ends at the toolbar (%d)" % main.map_bottom())
	var top := stock.size.y
	check(_inside(d.research, c) and _centred(d.research, c) and absf(d.research.position.y - (top + 2)) <= 0.5,
		tag + " the Research panel is centred under the stock bar (%s)" % d.research)
	check(_inside(d.people, c) and _centred(d.people, c) and absf(d.people.position.y - (top + 2)) <= 0.5,
		tag + " the People panel is centred under the stock bar (%s)" % d.people)
	check(_inside(d.den, c) and _centred(d.den, c) and absf(d.den.position.y - (top + 2)) <= 0.5,
		tag + " the Den panel is centred under the stock bar (%s)" % d.den)
	check(_inside(d.pause, c) and _centred(d.pause, c), tag + " the pause menu is centred and inside (%s)" % d.pause)
	for k in ["pause_settings", "pause_new", "pause_achv"]:
		check(_inside(d[k], c) and _centred(d[k], c), tag + " the pause menu's %s page is centred and inside (%s)" % [k, d[k]])
	check(_inside(d.start, c) and _centred(d.start, c), tag + " the start screen is centred and inside (%s)" % d.start)
	check(d.quest.position.x == 1.0 and absf(d.quest.position.y - (top + 1)) <= 0.5 and _inside(d.quest, c),
		tag + " the quest panel is in the top-left corner under the stock bar (%s)" % d.quest)
	check(_inside(d.hint, c) and _centred(d.hint, c) and absf(d.hint.end.y - (main.map_bottom() - 1)) <= 0.5,
		tag + " the tutorial hint is centred just above the toolbar (%s)" % d.hint)
	check(_inside(d.toast, c) and _centred(d.toast, c) and d.toast.end.y <= main.map_bottom() + 0.5,
		tag + " the achievement toast is centred above the toolbar (%s)" % d.toast)
	check(_inside(d.desire, c) and d.desire.size.x > 0 and d.desire.size.y > 0,
		tag + " the desire banner's panel is open and inside the canvas (%s)" % d.desire)
	check(_inside(d.status, c) and tb.encloses(d.status),
		tag + " show_message's toast (the toolbar's status line) stays inside the toolbar (%s / %s)" % [d.status, tb])
	var info: Rect2 = d.info
	var btn: Rect2 = d.info_button
	var clamped: bool = info.position.x <= 0.5 or info.end.x >= c.x - 0.5
	check(_inside(info, c) and info.end.y <= c.y - STRIP + 0.5 and (clamped or absf(info.get_center().x - btn.get_center().x) <= 1.0),
		tag + " the toolbar's info box is on screen, above the toolbar, on its button (%s, button %s)" % [info, btn])


## Every visible Control of the ui and menu layers, the minimap, and the
## day/night overlay on one canvas.
func _check_canvas(c: Vector2i) -> void:
	await _set_canvas(c)
	var tag := "%s:" % c
	var list: Array = []
	_collect(main.ui_layer, list)
	_collect(main.menu.get_parent(), list)
	var bad: Array = []
	for ctl in list:
		var r: Rect2 = ctl.get_global_rect()
		if r.position.x < -0.5 or r.position.y < -0.5 or r.end.x > c.x + 0.5 or r.end.y > c.y + 0.5:
			bad.append("%s %s" % [ctl.get_path(), r])
	check(bad.is_empty(), tag + " every visible Control under the ui and menu layers is inside the canvas%s" % ["" if bad.is_empty() else " :: " + ", ".join(bad)])
	await _core(c)
	# nothing covers the minimap with the panels closed (the pause menu's dim may)
	var mini: Rect2 = main.hud.minimap.get_global_rect()
	var covers: Array = []
	var watch: Array = [["quest", main.village.quest_panel], ["hint", main.village.tutorial.banner],
		["toast", main.village.achievements.toast], ["desire", main.town.banner.panel],
		["info", main.toolbar._info], ["status", main.toolbar._status]]
	if c.x > 256:
		# the centre panels are wider than the gap beside the minimap only on the
		# 256 px corner canvas (today's game, unchanged); on a wide canvas they
		# are centred, far from the top-right corner, and must not cover it.
		watch.append(["research", main.research_panel])
		watch.append(["people", main.village.people_panel])
		watch.append(["den", main.den_panel])
	for pair in watch:
		var ctl: Control = pair[1]
		if ctl.is_visible_in_tree() and ctl.get_global_rect().intersects(mini):
			covers.append(str(pair[0]))
	check(covers.is_empty(), tag + " nothing covers the HUD's minimap (%s; minimap %s)" % [covers, mini])
	# the day/night overlay covers the whole canvas
	main.day_night.set_enabled(true)
	await frames(2)
	var dn: Rect2 = main.day_night.rect.get_global_rect()
	check(dn.position == Vector2.ZERO and absf(dn.size.x - c.x) <= 0.5 and absf(dn.size.y - c.y) <= 0.5,
		tag + " the day/night overlay covers the whole canvas (%s)" % dn)
	main.day_night.set_enabled(false)


## Every visible Control under `node` (a hidden branch has no visible Control).
func _collect(node: Node, out: Array) -> void:
	for child in node.get_children():
		if child is CanvasItem and not child.visible:
			continue
		if child is Control and child.is_visible_in_tree() and child.size != Vector2.ZERO:
			out.append(child)
		_collect(child, out)


# --- The canvas changing while the game runs ----------------------------------------

## 640 x 360 -> 256 x 256 -> 960 x 540 with no re-boot: the bars and panels move
## with the canvas, and back at 256 the numbers are the boot's again.
func _check_running() -> void:
	await _set_canvas(Vector2i(640, 360))
	await _core(Vector2i(640, 360))
	await _set_canvas(Vector2i(256, 256))
	await _core(Vector2i(256, 256))
	var d: Dictionary = await _rects()
	check(d.research == boot.research and d.hud == boot.hud and d.toolbar == boot.toolbar and d.info == boot.info,
		"640 -> 256 while running: the panels, the HUD and the toolbar are back at their 256 x 256 places (%s / %s)" % [d.research, d.hud])
	await _set_canvas(Vector2i(960, 540))
	await _core(Vector2i(960, 540))


## The last word on corner mode: at 256 x 256 every rect is the fresh boot's.
func _check_back_to_boot() -> void:
	await _set_canvas(Vector2i(256, 256))
	check(main.canvas_size() == boot_canvas, "back at 256 x 256: canvas_size() is the boot's (%s)" % main.canvas_size())
	var d: Dictionary = await _rects()
	var bad: Array = []
	for k in boot:
		if k == "hint" or k == "desire":
			continue   # their size and place follow the words / the Keep's wants (checked by rule in _core)
		if not d.has(k):
			bad.append("%s missing" % k)
		elif d[k] != boot[k]:
			bad.append("%s %s (boot %s)" % [k, d[k], boot[k]])
	check(bad.is_empty(), "back at 256 x 256 every piece is exactly where a fresh boot puts it%s" % ["" if bad.is_empty() else " :: " + ", ".join(bad)])
	check(d.hint.size.y == boot.hint.size.y and _centred(d.hint, Vector2i(256, 256)) and absf(d.hint.end.y - (main.map_bottom() - 1)) <= 0.5,
		"back at 256 x 256 the hint banner is centred just above the toolbar, as at boot (%s)" % d.hint)
	check(_inside(d.desire, Vector2i(256, 256)) and d.desire.position.x == boot.desire.position.x,
		"back at 256 x 256 the desire banner's panel is inside, at boot's x (%s)" % d.desire)
