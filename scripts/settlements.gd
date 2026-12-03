extends Node
## Settlements: a chain of extra cities, one per map after the home map.
##
## Unlock: when every cave of the NEWEST city is cleared, the next map in
##   data/maps/maps.json opens up ("All caves cleared! Settle <map>: press C").
##   A game started on the last map never gets one.
## Found: C (or the HUD city button) moves to the next city; on a Settlement
##   that isn't founded yet the first press asks, a second press within
##   `confirm_seconds` founds it (main.found_settlement). There you place a
##   free Outpost (2x2, buildings.json "outposts") instead of the Keep.
## Every city keeps running; the stockpile is shared (one storage cap for the
##   realm: base + every city's storage); enemies in Settlement N are x(1 +
##   enemy_step x N) on top of the difficulty slider.
## Numbers in data/settlements.json.

const DEFAULT_PATH := "res://data/settlements.json"
const BLINK := 0.5              ## seconds per blink of the city button alert

var main: Node                  ## main.gd
var step := 0.2
var outpost_id := "outpost"
var confirm_seconds := 4.0
var unlocked := 0               ## highest Settlement number that may be founded
var _confirm_left := 0.0
var _blink := 0.0


func setup(p_main: Node, path := DEFAULT_PATH) -> void:
	main = p_main
	name = "Settlements"
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary:
		step = float(d.get("enemy_step", step))
		outpost_id = str(d.get("outpost", outpost_id))
		confirm_seconds = float(d.get("confirm_seconds", confirm_seconds))
	else:
		push_error("settlements: could not read %s" % path)
	main.hud.add_city_button(cycle)
	main.towns[0].view.ui_blockers.append(main.hud.city_button)
	refresh_button()


## Position of the home map in the map list.
func home_index() -> int:
	return maxi(MapCatalog.ids().find(main.towns[0].map_id), 0)


## Map of Settlement `n` (1 = the map after home), "" past the last map.
func map_for(n: int) -> String:
	var ids: Array = MapCatalog.ids()
	var i := home_index() + n
	return str(ids[i]) if n > 0 and i < ids.size() else ""


func map_name(n: int) -> String:
	var id := map_for(n)
	return str(MapCatalog.load_map(id).get("name", id)) if id != "" else ""


## Enemy HP/damage multiplier of city `n` (home 1.0).
func enemy_mult(n: int) -> float:
	return 1.0 + step * n


## Cities founded so far, home included.
func city_count() -> int:
	return main.towns.size()


## True when an unlocked Settlement is waiting to be founded.
func can_found() -> bool:
	return unlocked >= city_count() and map_for(city_count()) != ""


## A cave of city `t` was cleared: if it was the last one of the newest city,
## the next Settlement unlocks. Returns true when that just happened.
func check_unlock(t) -> bool:
	if t.index != city_count() - 1 or not t.all_caves_cleared():
		return false
	var n: int = t.index + 1
	if n <= unlocked or map_for(n) == "":
		return false
	unlocked = n
	refresh_button()
	return true


func unlock_text() -> String:
	return "All caves cleared! Settle %s: press C" % map_name(unlocked)


## C key / city button: the next city (wrapping). An unfounded Settlement
## asks first; the second press founds it.
func cycle() -> void:
	var count := city_count()
	var total := count + (1 if can_found() else 0)
	if total <= 1:
		var last = main.towns[count - 1]
		if map_for(count) == "":
			main.show_message("No more maps to settle")
		else:
			main.show_message("No settlement yet: clear every cave (%d/%d)" % [last.caves.cleared_count(),
				last.caves.caves.size()])
		return
	var next: int = (main.town.index + 1) % total
	if next >= count:
		if _confirm_left > 0.0:
			_confirm_left = 0.0
			main.found_settlement()
			return
		_confirm_left = confirm_seconds
		main.show_message("Found a settlement on %s? Press C again" % map_name(next), confirm_seconds)
		refresh_button()
		return
	_confirm_left = 0.0
	main.show_town(next)
	main.show_message(city_text(main.town), main.NEWS_SECONDS)


## "Green Meadow (home)" / "Whispering Woods: Settlement 1, enemies x1.2".
func city_text(t) -> String:
	var nm := str(t.map_data.get("name", t.map_id))
	return "%s (home)" % nm if t.index == 0 else "%s: Settlement %d, enemies x%s" % [nm, t.index,
		String.num(enemy_mult(t.index), 1)]


## Realm storage cap: base_storage once + every city's own storage.
func total_storage() -> float:
	var e0: Economy = main.towns[0].economy
	if e0.base_storage < 0.0:
		return INF
	var cap := e0.base_storage
	for t in main.towns:
		cap += t.economy.storage_capacity() - t.economy.base_storage
	return cap


## Storage buildings in the whole realm (Granary's bonus counts each one).
func total_storehouses() -> int:
	var n := 0
	for t in main.towns:
		n += t.economy.storage_buildings()
	return n


## True when a city off screen is being raided (raiders out, a raid counting
## down, or a building hit in the last few seconds).
func alert() -> bool:
	for t in main.towns:
		if t == main.town or t.raids == null:
			continue
		if not t.raids.pending.is_empty() or not t.raids.raiders().is_empty():
			return true
	return false


func refresh_button() -> void:
	if main.hud == null or main.town == null:
		return
	var count := city_count()
	var shown := count > 1 or can_found()
	var text := "Settle?" if _confirm_left > 0.0 else "%d/%d%s" % [main.town.index + 1, count,
		"+" if can_found() else ""]
	main.hud.set_city_button(shown, text)


func _process(delta: float) -> void:
	if _confirm_left > 0.0:
		_confirm_left -= delta
		if _confirm_left <= 0.0:
			refresh_button()
	var b: Button = main.hud.city_button if main.hud else null
	if b == null or not b.is_visible_in_tree():
		return
	if alert():
		_blink += delta
		b.modulate = Color("f6e49a") if int(_blink / BLINK) % 2 == 0 else Color("d9714a")
	elif b.modulate != Color.WHITE:
		_blink = 0.0
		b.modulate = Color.WHITE


# --- Save games (version 3) ----------------------------------------------------------

func save_state() -> Dictionary:
	var list := []
	for i in range(1, main.towns.size()):
		list.append(main.towns[i].save_state())
	return {"settlements": list, "view_town": main.town.index, "unlocked": unlocked}


## Rebuild the saved Settlements off screen (main.apply_save, home already in).
func load_state(s: Dictionary) -> void:
	unlocked = int(s.get("unlocked", 0))
	for st in s.get("settlements", []):
		var t = main.found_settlement(false)
		if t == null:
			break
		t.load_state(st)
		main._on_soldiers_changed(0, t.index)
	refresh_button()


## After a load: the saved city goes back on screen (with its dungeon view),
## and an older save whose caves are all cleared unlocks the next Settlement.
func after_load(s: Dictionary) -> void:
	check_unlock(main.towns[main.towns.size() - 1])
	var v := int(s.get("view_town", 0))
	if v > 0 and v < main.towns.size():
		main.show_town(v)
		var saved: Array = s.get("settlements", [])
		var dv := str(Dictionary(saved[v - 1].get("dungeons", {})).get("viewing", "")) if v - 1 < saved.size() else ""
		if dv != "" and main.town.dungeons.worlds.has(dv):
			main.town.dungeons.show_view(dv)
	refresh_button()
