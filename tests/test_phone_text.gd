extends "res://tests/test_base.gd"
## Build-plan step 7, part B: the words on a phone. The status line and the
## tutorial hints talk about keys on a desktop ("1-9 build  X demolish",
## "Press B", "Q selects soldiers"). In the portrait layout they must say what a
## finger can do instead ("Tap a building, then the map"), and every desktop
## string must stay exactly as it was.
##   godot --headless --path . -s res://tests/test_phone_text.gd

const PhoneLayout := preload("res://scripts/phone_layout.gd")
const Tutorial := preload("res://scripts/tutorial.gd")
const Village := preload("res://scripts/village.gd")

## Words that only make sense with a keyboard or a mouse.
const KEY_WORDS := [
	"Press ", "press ", "Click ", "click ", "right click", "Right click",
	"Esc", "1-9", "WASD", "Arrow", "arrow", "Shift", "Tab",
	"[B]", "[T]", "[L]", "[V]", "[G]", "[Q]", "[X]", "[M]", "[J]",
]
## A lone capital letter is a key ("T for town view").
const LONE_KEY := "\\b[A-Z]\\b"

## data/hints.json as it stands (desktop words, unchanged).
const DESKTOP_HINTS := {
	"keep": "Place your Keep on open grass",
	"shop": "Press B to open the shop",
	"house": "Build a House to grow",
	"ring": "Every building grows your ring of land",
	"farm": "Farms make food: build one",
	"people": "Press V: send idle villagers to work",
	"wood": "Woodcutters chop trees, then plant new ones",
	"locked": "Grey buildings unlock when you meet their goal",
	"barracks": "Build a Barracks, then an Archery Range",
	"train": "Click a Barracks or Archery Range to train",
	"attack": "Q picks an army; right click enemies to attack",
	"caves": "Clear every cave to grow the land",
	"edge": "New caves wait at the edge",
	"camp": "Beat a camp's six guards to win it",
	"villagers": "Houses bring new villagers",
}
## The desktop status lines this walk reaches (the old code's words).
const DESKTOP_STATUS := {
	"no_keep": "Place your Keep (free). Arrows/WASD scroll.",
	"idle": "1-9 build  X demolish  Q/E army  M map",
	"demolish": "Demolish: click buildings (half refund)",
}
## ... and what a phone says instead.
const TOUCH_STATUS := {
	"no_keep": "Place your Keep (free). 2 fingers scroll.",
	"idle": "Tap a building, then the map",
	"demolish": "Demolish: tap buildings (half refund)",
}

var main: Node
var deck: Control


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	Village.forced = 1
	main = await new_main()
	deck = main.phone_deck
	await test_hints()
	await test_desktop_no_keep()
	await test_portrait()
	await test_portrait_train_rows()
	Village.forced = -1
	finish("phone touch wording tests")


## Key names in `text` ([] = none).
func keys_in(text: String) -> Array:
	var found := []
	for w in KEY_WORDS:
		if text.contains(w):
			found.append(w)
	var re := RegEx.create_from_string(LONE_KEY)
	for m in re.search_all(text):
		if m.get_string() not in ["A", "I"]:   # the words, not keys
			found.append(m.get_string())
	return found


func shown_texts() -> Array:
	var out := []
	out.append(["status", main.toolbar.status_text()])
	if deck != null and deck.active:
		out.append(["deck info", deck.info_label.text])
		if deck.queue_label.is_visible_in_tree():
			out.append(["deck queue", deck.queue_label.text])
		var shown: Array = deck.flags_shown()
		if not shown.is_empty():
			out.append(["deck flag", deck.action_button("flag0").get_node("Text").text])
	out.append(["hint", main.village.tutorial.text()])
	return out


func check_clean(what: String) -> void:
	for pair in shown_texts():
		var bad: Array = keys_in(str(pair[1]))
		check(bad.is_empty(), "%s: the %s says no keys (%s, found %s)" % [what, pair[0], str(pair[1]).replace("\n", " | "), str(bad)])


func portrait_on() -> void:
	var p := PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)
	await frames(3)


func desktop_on() -> void:
	var p := PhoneLayout.plan(Vector2i(256, 256), 1.0, false)
	root.size = Vector2i(256, 256)
	root.content_scale_size = Vector2i(256, 256)
	main.apply_phone_layout(p)
	await frames(3)


func give_stock() -> void:
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 5000.0


# --- The hint data ---------------------------------------------------------------

func test_hints() -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(Tutorial.DEFAULT_PATH))
	check(d is Dictionary and d.get("hints") is Array and d.hints.size() >= 12, "data/hints.json reads (%d hints)" % [d.hints.size() if d is Dictionary and d.get("hints") is Array else -1])
	for h in d.hints:
		var id := str(h.id)
		check(DESKTOP_HINTS.has(id), "a pinned desktop text for hint %s" % id)
		check(str(h.text) == str(DESKTOP_HINTS.get(id, "")), "desktop hint %s is unchanged (%s)" % [id, str(h.text)])
		check(keys_in(str(h.text)).is_empty() or str(h.get("touch", "")) != "",
			"desktop hint %s has a key, so it has phone words too (%s)" % [id, str(h.get("touch", ""))])
		var t: String = Tutorial.hint_text(h, true)
		var bad: Array = keys_in(t)
		check(bad.is_empty(), "phone hint %s has no key names (%s, found %s)" % [id, t, str(bad)])
		check(Tutorial.word_count(t) <= Tutorial.MAX_WORDS, "phone hint %s is %d words, at most %d (%s)" % [id, Tutorial.word_count(t), Tutorial.MAX_WORDS, t])
	check(Tutorial.hint_text({"text": "Board says hi"}, true) == "Board says hi", "a hint with no phone words keeps its desktop text")
	# every hint the walk can show on a phone is clean as a whole sentence too
	check(not main.village.tutorial.hints.is_empty() and Tutorial.hint_text(main.village.tutorial.hints[0], true) != "", "the tutorial reads the hints")


# --- Desktop: exactly the old words ----------------------------------------------

func test_desktop_no_keep() -> void:
	await desktop_on()
	check(main.toolbar.status_text() == DESKTOP_STATUS.no_keep,
		"desktop, no Keep: the old words (%s)" % main.toolbar.status_text())
	check(main.toolbar.shop_button.text == "Shop [B]", "desktop: the shop button still says [B] (%s)" % main.toolbar.shop_button.text)
	check(main.town_view_hint() == "T for town view", "desktop: the town hint still says T (%s)" % main.town_view_hint())
	check(main.dungeons.queue_hint() == "T: town  L: leave", "desktop: the dungeon queue words are unchanged (%s)" % main.dungeons.queue_hint())


# --- What a phone shows instead ---------------------------------------------------

func test_portrait() -> void:
	await portrait_on()
	check(main.toolbar.status_text() == TOUCH_STATUS.no_keep,
		"portrait, no Keep: tap words (%s)" % main.toolbar.status_text())
	check(not deck.info_label.text.is_empty(), "portrait: the info lines show the hint while nothing is picked (%s)" % deck.info_label.text.replace("\n", " | "))
	check_clean("portrait, no Keep")
	# place the Keep (the tool is in hand), then look at the idle line
	var why: String = main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 38))
	check(why == "", "portrait: the Keep is placed (%s)" % why)
	await frames(3)
	main._message_left = 0.0
	main._show_selection_status()
	await frames(2)
	check(main.toolbar.status_text() == TOUCH_STATUS.idle,
		"portrait, nothing picked: tap words (%s)" % main.toolbar.status_text())
	check_clean("portrait, nothing picked")
	# a building in hand
	main.pick_building(main.toolbar.type_ids().find("farm"))
	await frames(2)
	check(main.toolbar.status_text().begins_with("Farm"), "portrait: the Farm's summary (%s)" % main.toolbar.status_text())
	check_clean("portrait, Farm in hand")
	main.pick_building(main.toolbar.type_ids().find("farm"))
	await frames(2)
	# Demolish
	main.pick_demolish()
	await frames(2)
	check(main.toolbar.status_text() == TOUCH_STATUS.demolish,
		"portrait, Demolish: tap words (%s)" % main.toolbar.status_text())
	check(deck.info_label.text.begins_with("Demolish"), "portrait: the Demolish info lines (%s)" % deck.info_label.text.replace("\n", " | "))
	check_clean("portrait, Demolish")
	main.pick_demolish()
	await frames(2)
	# the town / dungeon hints
	check(main.town_view_hint() == "tap Town", "portrait: the town hint says tap Town (%s)" % main.town_view_hint())
	check(main.dungeons.queue_hint() == "Tap Town or Leave", "portrait: the dungeon queue words are for a finger (%s)" % main.dungeons.queue_hint())
	# back to the desktop: the very same state says the old words again
	await desktop_on()
	main._message_left = 0.0
	main._show_selection_status()
	await frames(2)
	check(main.toolbar.status_text() == DESKTOP_STATUS.idle,
		"desktop again, nothing picked: the old words (%s)" % main.toolbar.status_text())
	main.pick_demolish()
	await frames(2)
	check(main.toolbar.status_text() == DESKTOP_STATUS.demolish,
		"desktop again, Demolish: the old words (%s)" % main.toolbar.status_text())
	check(main.town_view_hint() == "T for town view", "desktop again: the town hint says T (%s)" % main.town_view_hint())
	main.pick_demolish()
	await frames(2)
	await portrait_on()


func test_portrait_train_rows() -> void:
	# A Barracks, opened by a tap: its train buttons, the queue and the info lines.
	give_stock()
	main.toolbar.set_locked({})
	main.camera.jump_to(Vector2(24 * 16, 40 * 16))
	for step in [["house", Vector2i(19, 37)], ["house", Vector2i(19, 41)], ["barracks", Vector2i(26, 38)]]:
		main.economy.try_place(main.catalog.get_type(step[0]), step[1])
	main.toolbar.deselect()
	await frames(3)
	var bid: int = main.model.building_at(Vector2i(26, 38))
	check(bid != GridModel.NO_BUILDING, "a Barracks stands")
	click(MOUSE_BUTTON_LEFT, tile(27, 39))
	await frames(3)
	check(main.open_barracks == bid and not main.toolbar.train_open() and not deck.train_mode,
		"portrait: the Barracks opens with no train row (the flag is the one way)")
	check_clean("portrait, Barracks open")
	# the dungeon's own two buttons ([T] Town view, [L] Leave) lose their key letters
	main.toolbar.show_train(main.dungeons._dungeon_buttons())
	await frames(3)
	check(deck.train_mode and deck.train_buttons().size() == 2, "portrait: the dungeon row has Town and Leave")
	check(not deck.info_label.text.contains("[T]") and not deck.info_label.text.contains("[L]"),
		"portrait: the dungeon info lines drop the key letters (%s)" % deck.info_label.text.replace("\n", " | "))
	check_clean("portrait, dungeon row")
	main.toolbar.set_queue_text(main.dungeons.queue_hint())
	await frames(2)
	check_clean("portrait, dungeon queue")
	main.close_barracks()
	await frames(2)
