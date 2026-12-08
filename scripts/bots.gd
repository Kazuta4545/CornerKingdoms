class_name Bots
extends RefCounted
## The enemy bot's skill level (Jamie, 2026-12-07). Picked on the start screen,
## kept in SettingsStore so a scene reload or a restart remembers it.
##
##   none          no clan at all: nothing ever raids, peaceful building
##   beginner      a gentle clan: it defends its burrow and sends small raids,
##                 but late and rarely (Jamie, 2026-12-07: every level above
##                 No bot attacks, so the levels are a ladder of aggression)
##   intermediate  exactly today's numbers (data/hostile_settlements.json)
##   expert        much bolder: first raid sooner, bigger parties, more often
##
## The numbers live in data/bots.json (a level only lists what it overrides);
## this script merges them over the hostile settlement's own values, so
## "intermediate" and a missing file both behave like the game does today.

const PATH := "res://data/bots.json"
const DEFAULT_BUILD_EVERY := 150.0   ## s between a settlement's builds (Intermediate)
const DEFAULT_MAX_BUILDINGS := 12    ## how many a settlement may put up (Intermediate)

## The level in force. Set from SettingsStore at boot and by the start screen.
static var level := "intermediate"
static var _data := {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {}
	return _data


## Level ids in start-screen order (none, beginner, intermediate, expert).
static func ids() -> Array:
	var out: Array = []
	for l in data().get("levels", []):
		if l is Dictionary and l.has("id"):
			out.append(str(l.id))
	if out.is_empty():
		out = ["intermediate"]
	return out


static func get_level(id: String) -> Dictionary:
	for l in data().get("levels", []):
		if l is Dictionary and str(l.get("id", "")) == id:
			return l
	return {}


static func exists(id: String) -> bool:
	return not get_level(id).is_empty()


## "Intermediate", for a button or a status line. Unknown ids read as the
## intermediate level's name, which is what the game would play.
static func name_of(id: String) -> String:
	var l := get_level(id)
	if l.is_empty():
		l = get_level("intermediate")
	return str(l.get("name", "Intermediate"))


## Set the level; junk (a typo, a level removed from the data) keeps today's.
static func set_level(id: String) -> void:
	level = id if exists(id) else "intermediate"


static func current() -> String:
	return level if exists(level) else "intermediate"


## Does this level send raids at all? Only "none" says no.
static func has_raids(id := "") -> bool:
	var l := get_level(id if id != "" else current())
	return bool(l.get("raids", true))


## Is there a clan on the map at all? Only "none" says no.
static func has_clan(id := "") -> bool:
	var l := get_level(id if id != "" else current())
	return bool(l.get("clan", true))


## Seconds between a settlement's builds (data/bots.json `build_every`): the
## ladder is how fast a settlement grows its base, 150 s = today's pace.
static func build_every(id := "") -> float:
	var l := get_level(id if id != "" else current())
	return float(l.get("build_every", DEFAULT_BUILD_EVERY))


## How many buildings a settlement may put up on its own land.
static func max_buildings(id := "") -> int:
	var l := get_level(id if id != "" else current())
	return int(l.get("max_buildings", DEFAULT_MAX_BUILDINGS))


## The hostile settlement's numbers with this level's overrides applied.
## Keys a level does not name are left exactly as the settlement has them.
static func tune(hostile: Dictionary, id := "") -> Dictionary:
	var out := hostile.duplicate(true)
	var l := get_level(id if id != "" else current())
	for key in l:
		if key == "id" or key == "name" or key == "raids" or key == "clan":
			continue
		out[key] = l[key]
	return out
