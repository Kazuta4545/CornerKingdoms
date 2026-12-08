extends Node
## The cave dungeons: entering, leaving, runs and switching the view between
## the town and a dungeon. One dungeon world (dungeon.gd) per cave in
## data/dungeons.json, made the first time soldiers go down.
##
## Entering: right click / long press a CLEARED cave with soldiers selected: only the
##   selected soldiers walk to the cave mouth and go down one by one. The
##   first to arrive switches the view to the dungeon (unless a building tool
##   is in hand). Nothing selected: "Select soldiers first" (or, if that
##   dungeon already has soldiers inside, the click shows it). Uncleared caves
##   ignore this: a right click there is a normal move order. A left click on
##   a cave is a plain ground click.
## Leaving: a soldier standing still on the stair leaves, and so do soldiers
##   given the Leave order (L / Leave button). They come out next to the cave.
## View: T or the HUD button switches Town <-> the last dungeon viewed. The
##   camera limits, minimap, clicks, touch and toolbar follow the viewed map;
##   every world keeps running.

const DEFAULT_PATH := "res://data/dungeons.json"
const DungeonScript := preload("res://scripts/dungeon.gd")
const FlagsViewScript := preload("res://scripts/flags_view.gd")
const TILE := 16
const ENTER_RANGE := 3        ## tiles from the cave block a soldier must reach

var main: Node                ## main.gd (screen: HUD, toolbar, camera, messages)
## The city these dungeons belong to (town.gd; main itself if unset). Game
## state goes through it.
var town
var data: Dictionary = {}
var worlds: Dictionary = {}   ## cave id -> dungeon.gd
var viewing := ""             ## "" = town, else the cave id of the dungeon on screen
var last_viewed := ""
var entering: Dictionary = {} ## uid -> {"cave", "goal"}: town soldiers walking in
var _follow := ""             ## cave whose first arrival switches the view
var _town_cam := Vector2i.ZERO
var _cams: Dictionary = {}    ## cave id -> camera position in that dungeon


func setup(p_main: Node, path := DEFAULT_PATH) -> void:
	main = p_main
	name = "Dungeons"
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary:
		data = d
		print("dungeons: loaded %d dungeons from %s: %s" % [data.get("dungeons", []).size(), path,
			", ".join(data.get("dungeons", []).map(func(x): return str(x.get("name", "?"))))])
	else:
		push_error("dungeons: could not read %s" % path)
	if town == null:
		town = main
	if main.hud.view_button == null:
		main.hud.add_view_button(main.toggle_dungeon_view)
		town.view.ui_blockers.append(main.hud.view_button)
	town.view.cave_handler = on_cave_click
	town.view.cave_query = func(cell: Vector2i) -> bool: return not cleared_cave_at(cell).is_empty()


## True when this city is the one on screen.
func _on_screen() -> bool:
	return town == main or town.viewed


## Status-line news, with the city's name when it is off screen.
func _say(text: String, seconds: float) -> void:
	if town == main:
		main.show_message(text, seconds)
	else:
		town.notify(text, seconds)


## Dungeon layout under cave `cave_id`: the cave's "dungeon" key on its map
## names a layout ("cave" in dungeons.json); a cave name override goes along.
func def_for(cave_id: String) -> Dictionary:
	var cave: Dictionary = town.caves.get_cave(cave_id) if town and town.caves else {}
	var key := str(cave.get("dungeon", cave_id))
	for d in data.get("dungeons", []):
		if str(d.get("cave", "")) == key:
			if str(cave.get("dungeon_name", "")) != "":
				var out: Dictionary = d.duplicate()
				out.name = cave.dungeon_name
				return out
			return d
	return {}


## Enemy multiplier of the land cave `cave_id` lies in (map growth: 1.2 ...
## 2.0 for the newer land; 1.0 for the map's own caves).
func cave_mult(cave_id: String) -> float:
	var cave: Dictionary = town.caves.get_cave(cave_id) if town and town.caves else {}
	return float(cave.get("mult", 1.0))


## Position of cave `cave_id` on the map: dungeon unit ids start at
## 1,000,000 x (this + 1), so two caves never share ids (Meadow: the same
## numbers as when they followed the layout order).
func cave_index(cave_id: String) -> int:
	for i in town.caves.caves.size():
		if town.caves.caves[i].id == cave_id:
			return i
	return 0


## The dungeon world under cave `cave_id` (made on first use).
func world(cave_id: String) -> Node2D:
	if worlds.has(cave_id):
		return worlds[cave_id]
	var d := def_for(cave_id)
	if d.is_empty():
		return null
	var w: Node2D = DungeonScript.new()
	w.setup(data, d, cave_index(cave_id), main.catalog, town.economy, main.sfx, cave_id)
	w.army.enemy_scale = town.army.enemy_scale * cave_mult(cave_id)   # difficulty (x the land's step), before any enemy spawns
	w.army.range_bonus = town.army.range_bonus.duplicate()   # Longbows tech
	w.army.set_soldier_bonuses(town.army.hp_bonus, town.army.soldier_regen_mult)   # Veterans, Field Medics
	if main.research:
		w.reward_mult = float(main.research.dungeon_reward_mult())   # Delving
	w.visible = false
	w.impacts.camera = main.camera
	w.impacts.settings = main.settings
	w.impacts.muted = true
	w.view.ui_blockers.assign(town.view.ui_blockers)
	w.view.map_bottom = town.view.map_bottom
	var holder: Node = town.army.get_parent()
	holder.add_child(w)
	holder.move_child(w, town.army.get_index() + 1)   # under the town's UI layers
	# The view's _unhandled_input must stay off until this world is on screen:
	# a script's input methods are switched back on when its node enters the
	# tree, so dungeon_view.setup()'s earlier set_active(false) does not stick.
	# A world made here but never shown (a raid needs its raider defs) would
	# otherwise swallow every mouse press meant for the town.
	w.view.set_active(false)
	# The town's flags hold these soldiers too: their deaths drop a flag and the
	# corner / world flags show them while this dungeon is on screen.
	w.armies = town.armies
	town.armies.watch(w.army)
	var fv: Node2D = FlagsViewScript.new()
	# Above the overlay, which draws the HP bars and their text: under it the
	# flag disappeared behind the soldiers' "12/12" labels (see screenshots/
	# flags_dungeon.png) and could not be seen or clicked.
	w.add_child(fv)
	fv.source = w.army
	fv.setup(town.armies, w.army)
	w.flags = fv
	worlds[cave_id] = w
	w.soldier_left.connect(_on_soldier_left)
	w.run_cleared.connect(_on_run_cleared)
	w.run_ended.connect(_on_run_ended)
	w.door_broken.connect(func(_w): main.hud.minimap.mark_dirty())
	w.army.soldiers_changed.connect(func(_n): main._on_soldiers_changed(0, -1 if town == main else town.index))
	w.army.selection_changed.connect(func(): if _on_screen(): main._show_selection_status())
	w.army.rank_up.connect(func(text): main.show_message(text, main.MESSAGE_SECONDS))
	return w


func all_soldiers() -> Array:
	var out := []
	for w in worlds.values():
		out += w.army.soldiers()
	return out


func soldiers_inside() -> int:
	return all_soldiers().size()


## The army whose map is on screen.
func active_army() -> Node2D:
	return town.army if viewing == "" else worlds[viewing].army


func viewed_world() -> Node2D:
	return null if viewing == "" else worlds[viewing]


## Cleared cave covering town tile `cell`, else {}.
func cleared_cave_at(cell: Vector2i) -> Dictionary:
	for c in town.caves.caves:
		if c.cleared and Rect2i(c.tile, Vector2i(2, 2)).has_point(cell) and not def_for(c.id).is_empty():
			return c
	return {}


## Right click / long press on town tile `cell` with no tool in hand
## (grid_view.gd asks before it turns the click into a move order).
## True = handled.
func on_cave_click(cell: Vector2i) -> bool:
	var c := cleared_cave_at(cell)
	if c.is_empty():
		return false
	var sel: Array = town.army.selected_units()
	if sel.is_empty():
		if worlds.has(c.id) and worlds[c.id].soldier_count() > 0:
			show_view(c.id)
		else:
			main.show_message("Select soldiers first")
		return true
	send(sel, c)
	return true


func mouth_of(cave: Dictionary) -> Vector2i:
	return cave.tile + Vector2i(1, 2)


## Selected town soldiers `list` walk to `cave` and go down when they get there.
func send(list: Array, cave: Dictionary) -> void:
	world(cave.id)
	town.army.order_move(list, mouth_of(cave))
	for u in list:
		entering[u.uid] = {"cave": cave.id, "goal": u.goal}
	_follow = cave.id
	main.show_message("%d soldiers heading into %s" % [list.size(), def_for(cave.id).get("name", cave.name)])


func _near_cave(t: Vector2i, cave: Dictionary) -> bool:
	var r := Rect2i(cave.tile - Vector2i(ENTER_RANGE, ENTER_RANGE), Vector2i(2, 2) + Vector2i(ENTER_RANGE, ENTER_RANGE) * 2)
	return r.has_point(t)


func _process(_delta: float) -> void:
	tick()


## Soldiers arriving at caves go down; HUD/toolbar text follow (tests call it).
func tick() -> void:
	for uid in entering.keys():
		var u: Dictionary = town.army.get_unit(uid)
		var rec: Dictionary = entering[uid]
		if u.is_empty():
			entering.erase(uid)
			continue
		if u.goal != rec.goal or u.order not in ["move", "idle"]:
			entering.erase(uid)          # given another order on the way
			continue
		if u.order == "idle":
			entering.erase(uid)
			var cave: Dictionary = town.caves.get_cave(rec.cave)
			if _near_cave(town.army.tile_of(u), cave):
				_go_down(u, cave)
	if not _on_screen():
		return
	var shown := viewing != "" or soldiers_inside() > 0
	main.hud.set_view_button(shown, "Town" if viewing != "" else "Dungeon")
	if viewing != "":
		main._show_selection_status()   # foe count changes as the fight goes on


func _go_down(u: Dictionary, cave: Dictionary) -> void:
	var w := world(cave.id)
	var was_inside: int = w.soldier_count()
	town.army.remove_unit(u)
	w.enter(u)
	if was_inside == 0 and viewing == "" and _follow == cave.id and _on_screen() and not town.view.has_tool():
		_follow = ""
		show_view(cave.id)
		main.show_message("Entered %s (level %d). %s" % [w.title, w.level, "Tap Town to see the town" if main.touch_ui() else "T: town view"], main.NEWS_SECONDS)
	elif was_inside == 0:
		_say("Soldiers entered %s. T: view it" % w.title, main.NEWS_SECONDS)


func _on_soldier_left(w: Node2D, u: Dictionary) -> void:
	var cave: Dictionary = town.caves.get_cave(w.cave_id)
	var tiles: Array[Vector2i] = town.army.free_tiles_near(mouth_of(cave), 1, [], null, 600, true)
	u.selected = false
	town.army.adopt(u, tiles[0] if not tiles.is_empty() else mouth_of(cave))
	if town.armies.selected_id != 0:
		town.armies.refresh_selection()   # the flag's marks follow it back to the town
	if w.soldier_count() == 0 and viewing == w.cave_id:
		show_view("")
		main.camera.jump_to(Vector2(cave.tile * TILE) + Vector2(TILE, TILE))


func _on_run_cleared(w: Node2D, paid: Dictionary, reward: Dictionary) -> void:
	var all_paid := true
	for r in reward:
		if int(paid.get(r, 0)) < int(reward[r]):
			all_paid = false
	var got := 0
	for r in paid:
		got += int(paid[r])
	if _on_screen():
		main.sfx.play("cave_cleared")
		if got > 0:
			main.sfx.play("coins")
	_say("%s cleared! +%s%s Lv%d next" % [w.title, main.economy.amounts_text(paid),
		"" if all_paid else " (store full)", w.level], main.NEWS_SECONDS)


func _on_run_ended(w: Node2D, wiped: bool, was_cleared: bool) -> void:
	if wiped and not was_cleared:
		_say("Party lost! %s resets (no reward)" % w.title, main.NEWS_SECONDS)
	elif wiped:
		_say("Party lost in %s" % w.title, main.NEWS_SECONDS)
	elif not was_cleared:
		_say("Left %s: it resets" % w.title, main.NEWS_SECONDS)
	if not was_cleared and town.get("raids"):
		town.raids.on_run_failed(w)   # revenge raid (raids.gd)
	if viewing == w.cave_id:
		var cave: Dictionary = town.caves.get_cave(w.cave_id)
		show_view("")
		main.camera.jump_to(Vector2(cave.tile * TILE) + Vector2(TILE, TILE))


# --- Save games ---------------------------------------------------------------------

## Town camera position (the one in use, or the one remembered while a
## dungeon is on screen).
func town_cam() -> Vector2i:
	return main.camera.cam if viewing == "" else _town_cam


## Every dungeon made so far (level, run, units), soldiers walking in, view.
func save_state() -> Dictionary:
	var ws := {}
	for id in worlds:
		ws[id] = worlds[id].save_state()
	var cams := _cams.duplicate()
	if viewing != "":
		cams[viewing] = main.camera.cam
	return {"worlds": ws, "entering": entering.duplicate(true), "viewing": viewing,
		"last_viewed": last_viewed, "follow": _follow, "cams": cams}


## Rebuild the dungeons from `s`. The town camera must already be in place;
## this switches to the saved view last.
func load_state(s: Dictionary) -> void:
	var ws: Dictionary = s.get("worlds", {})
	for id in ws:
		var w := world(str(id))
		if w:
			w.load_state(ws[id])
	entering = Dictionary(s.get("entering", {})).duplicate(true)
	last_viewed = str(s.get("last_viewed", ""))
	_follow = str(s.get("follow", ""))
	_cams = Dictionary(s.get("cams", {})).duplicate()
	var v := str(s.get("viewing", ""))
	if v != "" and worlds.has(v):
		show_view(v)
	town.armies.sync()   # now the dungeon soldiers are back, a flag with none left goes
	tick()


# --- View switching ---------------------------------------------------------------

## T / HUD button: Town <-> the last viewed dungeon that has soldiers.
func toggle_view() -> void:
	if viewing != "":
		show_view("")
		return
	var pick := ""
	if worlds.has(last_viewed) and worlds[last_viewed].soldier_count() > 0:
		pick = last_viewed
	else:
		for id in worlds:
			if worlds[id].soldier_count() > 0:
				pick = id
				break
	if pick == "":
		main.show_message("No soldiers in a dungeon: select some, " + ("tap a cleared cave" if main.touch_ui() else "right click a cleared cave"))
		return
	show_view(pick)


## Show the dungeon of cave `cave_id` ("" = the town).
func show_view(cave_id: String) -> void:
	if cave_id == viewing:
		return
	var cam: Camera2D = main.camera
	# Leave the current map.
	if viewing == "":
		_town_cam = cam.cam
		main.toolbar.deselect()
		main.close_barracks()
		town.view.cancel_drag()
		town.view.set_process_input(false)
		town.view.set_process_unhandled_input(false)
	else:
		_cams[viewing] = cam.cam
		var old: Node2D = worlds[viewing]
		old.view.set_active(false)
		old.visible = false
		old.viewed = false
		old.impacts.muted = true
	viewing = cave_id
	var town := cave_id == ""
	self.town.view.visible = town
	self.town.army.visible = town
	self.town.impacts.visible = town
	self.town.impacts.muted = not town
	cam.offset = Vector2.ZERO
	if town:
		self.town.view.set_process_input(true)
		self.town.view.set_process_unhandled_input(true)
		cam.setup(Vector2i(self.town.model.width, self.town.model.height) * TILE, cam.view_size, main.map_margin,
			self.town.model.origin * TILE)   # a grown map starts left of / above (0, 0)
		cam.set_cam(_town_cam)
		main.hud.minimap.set_world(self.town.model, self.town.army, 1, Callable())
		main.hud.set_flag_source(null)
		main.touch.view = self.town.view
		main.toolbar.hide_train()
		self.town.armies.refresh_selection()
	else:
		var w: Node2D = worlds[cave_id]
		last_viewed = cave_id
		w.visible = true
		w.viewed = true
		w.impacts.muted = false
		w.view.set_active(true)
		cam.setup(w.map_size_px(), cam.view_size, main.map_margin)
		if _cams.has(cave_id):
			cam.set_cam(_cams[cave_id])
		else:
			cam.jump_to(Vector2(w.stair * TILE) + Vector2(TILE / 2.0, TILE / 2.0))
		main.hud.minimap.set_world(w.model, w.army, 2, w.minimap_color)
		main.hud.set_flag_source(w.army)
		main.touch.view = w.view
		main.toolbar.show_train(_dungeon_buttons())
		main.toolbar.set_queue_text(queue_hint())
		self.town.armies.refresh_selection()
	main.hud.set_view_button(not town or soldiers_inside() > 0, "Town" if not town else "Dungeon")
	main._on_soldiers_changed(0)
	main._show_selection_status()


func _dungeon_buttons() -> Array:
	var icon := func(f: String) -> Texture2D:
		var p := "res://assets/sprites/icons/" + f
		return load(p) if ResourceLoader.exists(p) else null
	return [
		{"icon": icon.call("town_view.png"), "lines": PackedStringArray(["[T] Town view",
			"Look at the town. Fights", "down here keep going."]), "on_press": func(): show_view(""), "label": "Town"},
		{"icon": icon.call("leave.png"), "lines": PackedStringArray(["[L] Leave",
			"Selected soldiers walk to", "the stair and go up."]), "on_press": leave_selected, "label": "Leave"},
	]


## L / Leave button: the selected soldiers in the viewed dungeon head out.
func leave_selected() -> void:
	var w := viewed_world()
	if w == null:
		return
	var sel: Array = w.army.selected_units()
	if sel.is_empty():
		main.show_message("Select soldiers first")
		return
	w.order_leave(sel)
	main.show_message("%d soldiers heading for the stair" % sel.size())


## The words under the dungeon's two buttons: key letters on a desktop, the
## deck's own buttons on a phone.
func queue_hint() -> String:
	return "Tap Town or Leave" if main.touch_ui() else "T: town  L: leave"


func status_text() -> String:
	var w := viewed_world()
	if w == null:
		return ""
	var sel: Array = w.army.selected_units()
	if sel.is_empty():
		return w.status_text()
	var line := "%d selected: %s" % [sel.size(),
		"hold to move/attack" if main.touch_ui() else "right click moves/attacks"]
	# One soldier: its rank and XP to the next rank (same as the town line).
	if sel.size() == 1 and str(sel[0].get("side", "")) == "player":
		line = "%s  %s" % [line, w.army.rank_line(sel[0])]
	return line


## Hover text for a cleared cave under the mouse in the town ("" = none).
func hover_hint(cell: Vector2i) -> String:
	var c := cleared_cave_at(cell)
	if c.is_empty():
		return ""
	var w: Node2D = worlds.get(c.id)
	var lvl: int = w.level if w else 1
	return "%s Lv%d: %s to send selected" % [def_for(c.id).get("name", c.name), lvl,
		"hold" if main.touch_ui() else "right click"]
