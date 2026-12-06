extends "res://tests/test_base.gd"
## Build-plan step 7, part 1 of the follow-up: the deck's console dump is for a
## phone run only (tests/phone_portrait.js opens the page with ?phone_debug=1 or
## passes --phone-debug). A player must get no DebugDump node, no tree walk and
## no "phone_deck:" line.
##   godot --headless --path . -s res://tests/test_phone_debug.gd

const PhoneLayout := preload("res://scripts/phone_layout.gd")
const PhoneDeck := preload("res://scripts/phone_deck.gd")
const Village := preload("res://scripts/village.gd")

var main: Node
var deck: Control


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	Village.forced = 1
	# --- the rule (pure) -------------------------------------------------------
	check(not PhoneDeck.wants_debug("", PackedStringArray()), "no page flag, no command line: off")
	check(not PhoneDeck.wants_debug("?x=1", PackedStringArray()), "another query string: off")
	check(not PhoneDeck.wants_debug("?phone_debug=0", PackedStringArray()), "phone_debug=0: off")
	check(PhoneDeck.wants_debug("?phone_debug=1", PackedStringArray()), "?phone_debug=1: on")
	check(PhoneDeck.wants_debug("?a=b&phone_debug=1&c=d", PackedStringArray()), "in the middle of the query string: on")
	check(PhoneDeck.wants_debug("", PackedStringArray(["--phone-debug"])), "--phone-debug on the command line: on")
	check(not PhoneDeck.wants_debug("", PackedStringArray(["--other"])), "another command-line argument: off")
	# --- off by default --------------------------------------------------------
	PhoneDeck.forced = 0
	main = await new_main()
	deck = main.phone_deck
	check(not deck.debug, "a player's deck does not debug")
	check(deck.get_node_or_null("DebugDump") == null, "no DebugDump node is made")
	check(deck.walking_ui() == false, "the deck does not walk the tree for buttons")
	var p := PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)
	await frames(5)
	check(deck.active, "the phone layout is on all the same")
	var before: int = deck.debug_lines
	deck._dbg("a line nobody should see")
	check(deck.debug_lines == before, "not one console line is written (%d -> %d)" % [before, deck.debug_lines])
	check(not deck._dbg_ui(), "_dbg_ui() does nothing at all")
	main.free()
	await frames(2)
	# --- forced on -------------------------------------------------------------
	PhoneDeck.forced = 1
	main = await new_main()
	deck = main.phone_deck
	check(deck.debug, "forced on: the deck debugs")
	check(deck.get_node_or_null("DebugDump") != null, "forced on: the DebugDump node exists")
	check(deck.get_node("DebugDump").process_mode == Node.PROCESS_MODE_ALWAYS, "the dump keeps going while the game is paused")
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)
	await frames(4)
	await frames(10)                                   # (the dump runs every 0.4 s of game time)
	var lines0: int = deck.debug_lines
	deck._dbg("a line the phone run listens for")
	check(deck.debug_lines == lines0 + 1, "forced on: the line is written (%d -> %d)" % [lines0, deck.debug_lines])
	check(deck.walking_ui(), "forced on: the deck walks the tree for buttons")
	main.free()
	PhoneDeck.forced = -1
	Village.forced = -1
	finish("phone debug tests")
