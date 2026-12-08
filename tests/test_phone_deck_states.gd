extends "res://tests/test_base.gd"
## Portrait phone layout, build-plan step 5: the deck's other states (scripts/phone_deck.gd).
##   Barracks picked    the grid shows the train buttons (Melee, Ranged) and the queue
##   Dungeon view       the grid shows "Town" and "Leave" (T and L on a keyboard)
##   Tutorial hint      no banner floating over the map: the deck's info lines say it
##   Hover info         the toolbar's info box is replaced by the deck's info lines
##   HUD                the army and People buttons under the minimap are hidden (the
##                      action row has them)
## Desktop / landscape: all of it as before.
##   godot --headless --path . -s res://tests/test_phone_deck_states.gd

const PhoneLayout := preload("res://scripts/phone_layout.gd")
const Village := preload("res://scripts/village.gd")
const PhoneDeck := preload("res://scripts/phone_deck.gd")

const IPHONE_13 := [Vector2i(1170, 1992), 3.0]
const SE := [Vector2i(750, 1100), 2.0]
const PIXEL_7 := [Vector2i(1081, 2205), 2.625]

var main: Node
var deck: Control


func _initialize() -> void:
	SettingsStore.default_path = "user://test_phone_states.cfg"
	Village.forced = 1
	await test_starts_in_portrait()
	main = await new_main()
	deck = main.phone_deck
	await test_hud_buttons()
	await test_deck_flags()
	await test_hint_in_the_deck()
	await test_barracks_state()
	await test_barracks_other_phones()
	await test_dungeon_state()
	await test_back_to_desktop()
	Village.forced = -1
	finish("phone deck states tests")


func plan_of(phone: Array) -> Dictionary:
	return PhoneLayout.plan(phone[0], phone[1], true)


## What phone_canvas.gd does on a page change.
func set_canvas(p: Dictionary) -> void:
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)


func click_btn(b: Button) -> void:
	click(MOUSE_BUTTON_LEFT, b.get_global_rect().get_center())


func give_stock() -> void:
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 5000.0


func building_buttons_shown() -> int:
	var n := 0
	for t in main.catalog.types:
		if deck.building_button(str(t.id)).is_visible_in_tree():
			n += 1
	return n


func words(s: String) -> String:
	return s.replace("\n", " | ")


# --- A phone that starts upright (the plan arrives before the HUD exists) ----------------

func test_starts_in_portrait() -> void:
	var p := plan_of(IPHONE_13)
	var m: Node = load("res://scenes/main.tscn").instantiate()
	m.phone_plan = p                    # what phone_canvas.gd does in main._ready, before the deck and the HUD
	m.phone_view = Vector2i(256, p.height)
	m.map_margin = p.deck
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	root.add_child(m)
	await frames(3)
	var d: Control = m.phone_deck
	check(d.active and d.is_visible_in_tree(), "a phone that starts upright: the deck is up")
	check(not m.hud.flag_row.is_visible_in_tree(),
		"a phone that starts upright: the HUD's corner flags are hidden from the start")
	check(m.hud.people_button != null and not m.hud.people_button.is_visible_in_tree(), "a phone that starts upright: the People button is hidden from the start")
	check(m.hud.minimap.is_visible_in_tree(), "a phone that starts upright: the minimap shows")
	check(d.action_button("people").is_visible_in_tree() and not d.action_button("flag0").is_visible_in_tree(),
		"the deck's action row is there, with no flag button until an army exists")
	m.queue_free()
	await frames(2)
	root.size = Vector2i(256, 256)
	root.content_scale_size = Vector2i(256, 256)


# --- HUD ----------------------------------------------------------------------------------

func test_hud_buttons() -> void:
	var hud: Node = main.hud
	check(hud.flag_row.is_visible_in_tree() == false and hud.people_button != null and hud.people_button.is_visible_in_tree(),
		"256 x 256: no army, so no corner flag row; the People button shows")
	set_canvas(plan_of(IPHONE_13))
	await frames(3)
	check(not hud.flag_row.is_visible_in_tree(), "portrait: the corner flags are hidden (the deck shows them)")
	check(not hud.people_button.is_visible_in_tree(), "portrait: the People button is hidden")
	check(hud.minimap.is_visible_in_tree(), "portrait: the minimap stays")
	check(hud.get_global_rect().end.y < 120.0, "portrait: the HUD column ends higher now (%s)" % hud.get_global_rect())
	check(hud.get_global_rect().end.x == 256.0, "portrait: the HUD is still flush with the right edge (%s)" % hud.get_global_rect())
	check(deck.action_button("people").is_visible_in_tree() and deck.action_button("menu").is_visible_in_tree(), "portrait: the deck's action row has them")
	set_canvas(PhoneLayout.plan(Vector2i(2532, 1020), 3.0, true))   # sideways
	await frames(3)
	check(hud.people_button.is_visible_in_tree(), "sideways: the People button is back")
	check(hud.get_global_rect().end.x == 256.0, "sideways: the HUD is flush with the right edge again")
	set_canvas(plan_of(IPHONE_13))
	await frames(3)
	check(not hud.people_button.is_visible_in_tree(), "upright again: hidden again")


## A flag in the town shows as a deck button (count + colour), and its tap selects.
func test_deck_flags() -> void:
	check(not deck.action_button("flag0").is_visible_in_tree(), "no flag yet: no flag button")
	var u: Dictionary = main.army.spawn("melee", Vector2i(6, 6))
	var f: Dictionary = main.armies.create("melee", Vector2i(8, 6), 1)
	main.armies.clear_selection()
	await frames(3)
	check(deck.action_button("flag0").is_visible_in_tree(), "a flag shows in the action row")
	check(deck.action_button("flag0").get_node("Text").text == "1", "with its living count (%s)" % deck.action_button("flag0").get_node("Text").text)
	check(deck.action_button("flag0").get_node("Icon").modulate == Color(str(f.colour)), "in the army's colour")
	check(deck.action_button("flag0").get_global_rect().position.y == deck.action_button("people").get_global_rect().position.y,
		"flags and the fixed actions share the one row")
	click_btn(deck.action_button("flag0"))
	await frames(3)
	check(main.armies.selected_id == int(f.id) and u.selected, "tapping the flag selects the army")
	main.armies.disband(int(f.id))
	main.army.kill(u)
	await frames(3)
	check(not deck.action_button("flag0").is_visible_in_tree(), "disbanded: the button goes")


# --- The tutorial hint --------------------------------------------------------------------

func test_hint_in_the_deck() -> void:
	var tut: Node = main.village.tutorial
	main.settings.hints_done.clear()
	tut.reset()
	main.toolbar.deselect()
	main.show_message("", 0.0)
	await frames(3)
	check(tut.text() == "Place your Keep on open grass", "the first hint is up (%s)" % tut.text())
	check(not tut.banner.visible, "portrait: the hint banner does not float over the map")
	check(deck.info_label.text == tut.text(), "portrait: the info lines say the hint (%s)" % words(deck.info_label.text))
	check(deck.info_label.get_theme_color("font_color").is_equal_approx(Color("f6e49a")), "the hint has the banner's colour")
	# 2 px inside the side margin (step 7): the hint's last word never touches the deck's edge
	check(deck.info_label.get_global_rect().size == Vector2(240, 24), "the hint sits in the 240 x 24 info box (244 less 2 px a side)")
	# a picked building's details take the place of the hint, and give it back
	main.toolbar.select_id("keep")
	await frames(3)
	check(deck.info_label.text.contains("Keep") and deck.info_label.text != tut.text(), "a picked building: its details, not the hint (%s)" % words(deck.info_label.text))
	check(not deck.info_label.get_theme_color("font_color").is_equal_approx(Color("f6e49a")), "the details are plain text again")
	main.toolbar.deselect()
	await frames(3)
	check(deck.info_label.text == tut.text(), "nothing picked: the hint is back")
	# every hint fits two lines in the box
	tut.set_process(false)
	var longest := 0
	for h in tut.hints:
		tut.current = h
		tut._show()
		await frames(2)
		check(not tut.banner.visible, "hint '%s': no banner in portrait" % h.id)
		check(deck.info_label.text == tut.hint_text(h, true), "hint '%s': the deck says it, in the phone's words (%s)" % [h.id, deck.info_label.text])
		var lines: int = deck.info_label.get_line_count()
		longest = maxi(longest, lines)
		check(lines <= 2 and deck.info_label.get_visible_line_count() == lines, "hint '%s': %d line(s), none cut" % [h.id, lines])
		var wide: float = deck.info_label.get_theme_font("font").get_string_size(str(h.text), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		check(wide <= deck.info_label.size.x or lines == 2, "hint '%s': %d px wide in a %d px box, so it wraps to a second line" % [h.id, wide, deck.info_label.size.x])
	check(longest >= 1, "walked %d hints" % tut.hints.size())
	# today's hints are all under 190 px; a wordier one (10 words) wraps onto the second line
	tut.current = {"id": "long", "text": "Build a Farm beside the Storehouse so villagers carry food home"}
	tut._show()
	await frames(2)
	check(deck.info_label.get_line_count() == 2 and deck.info_label.get_visible_line_count() == 2, "a long hint wraps to 2 lines, both drawn (%d / %d)" % [deck.info_label.get_line_count(), deck.info_label.get_visible_line_count()])
	# the Keep goes down; the hints carry on
	give_stock()
	var why: String = main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18))
	check(why == "", "Keep placed (%s)" % why)
	main.toolbar.deselect()
	await frames(3)
	tut.check()
	await frames(2)
	check(tut.text() != "" and deck.info_label.text == tut.text(), "after the Keep: the next hint is in the deck (%s)" % tut.text())
	# the shop is always open on a phone: the 'press B' hint does not apply
	main.toolbar.close_shop()
	check(main.toolbar.shop_mode and not main.toolbar.shop_open, "(the toolbar's shop is shut)")
	main.settings.hints_done.clear()
	tut.check()
	check(tut.text() != "Press B to open the shop", "portrait: no 'Press B to open the shop' hint (no shop to open) (%s)" % tut.text())
	main.toolbar.open_shop()
	main.settings.hints_done.clear()
	tut.check()
	# 256 x 256: the banner floats as before and the deck says nothing
	set_canvas(PhoneLayout.plan(Vector2i(2532, 1020), 3.0, true))
	await frames(3)
	tut.check()
	check(tut.banner.visible and tut.banner.get_global_rect().end.y <= main.map_bottom() and main.map_bottom() == 208,
		"sideways: the hint banner floats over the map again, above y 208 (%s)" % tut.banner.get_global_rect())
	set_canvas(plan_of(IPHONE_13))
	await frames(3)
	tut.check()
	await frames(2)
	check(not tut.banner.visible and deck.info_label.text == tut.text(), "upright again: banner gone, deck says it")


# --- Barracks -------------------------------------------------------------------------------

func place_town() -> void:
	give_stock()
	main.toolbar.set_locked({})
	for step in [["house", Vector2i(19, 17)], ["house", Vector2i(19, 21)], ["barracks", Vector2i(26, 18)]]:
		var why: String = main.economy.try_place(main.catalog.get_type(step[0]), step[1])
		if why != "":
			print("place %s: %s" % [step[0], why])
	main.settings.hints_done.clear()


func barracks_id() -> int:
	return main.model.building_at(Vector2i(26, 18))


func test_barracks_state() -> void:
	place_town()
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.camera.jump_to(Vector2(24 * 16, 20 * 16))
	main.toolbar.deselect()
	await frames(3)
	var bid := barracks_id()
	check(bid != GridModel.NO_BUILDING, "a Barracks stands")
	var p := plan_of(IPHONE_13)
	check(not deck.train_mode and building_buttons_shown() >= 10 and deck.train_buttons().is_empty(), "before: the grid shows the buildings")
	check(not deck.queue_label.is_visible_in_tree(), "before: no queue box")
	# tap the Barracks on the map
	click(MOUSE_BUTTON_LEFT, tile(27, 19))
	await frames(3)
	check(main.toolbar.train_open() and main.open_barracks == bid, "a tap on the Barracks opens its train row")
	check(deck.train_mode, "the deck is in the Barracks state")
	check(building_buttons_shown() == 0 and not deck.demolish_button.is_visible_in_tree(), "the building grid is gone (%d building buttons)" % building_buttons_shown())
	check(not deck.prev_button.is_visible_in_tree() and not deck.next_button.is_visible_in_tree(), "no paging arrows")
	var tb: Array[Button] = deck.train_buttons()
	check(tb.size() == 1, "one train button: Shieldman (%d)" % tb.size())
	check(tb.size() == main.toolbar.train_buttons().size(), "as many as the toolbar's own")
	var L: Dictionary = PhoneDeck.compute(p, 1 + main.toolbar.shown_indices().size())
	var deck_rect := deck.get_global_rect()
	for i in tb.size():
		var r := tb[i].get_global_rect()
		check(r == Rect2(L.grid_x + i * (p.button + 3), L.grid_y, p.button, p.button), "train button %d sits in the grid's first row (%s)" % [i, r])
		check(r.size.x * (p.scale / 3.0) >= 47.99, "train button %d is at least 48 css px" % i)
		check(tb[i].get_node_or_null("Text") != null and tb[i].get_node("Text").text == ["Melee"][i], "train button %d says %s" % [i, ["Melee"][i]])
		check(tb[i].get_node("Text").get_theme_font("font").get_string_size(tb[i].get_node("Text").text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x <= p.button, "train button %d: its word fits the button" % i)
		check(tb[i].get_node("Icon").texture != null, "train button %d has its sprite" % i)
	var q: Label = deck.queue_label
	check(q.is_visible_in_tree(), "the queue box shows")
	var qr := q.get_global_rect()
	check(qr.position.x == L.grid_x + 1 * (p.button + 3) and qr.position.y == L.grid_y and qr.size.y == p.button, "the queue box is the rest of the row (%s)" % qr)
	check(qr.end.x <= L.grid_x + 6 * p.button + 5 * 3, "the queue box ends at the grid's right edge")
	check(q.text == "Queue empty", "an empty queue says so (%s)" % q.text)
	check(not qr.intersects(tb[0].get_global_rect()) and deck_rect.encloses(qr), "the queue box is clear of the buttons, inside the deck")
	for a in PhoneDeckActions():
		check(not qr.intersects(deck.action_button(a).get_global_rect()), "the queue box is clear of the %s button" % a)
	check(main.toolbar.info_box() == null, "the toolbar's own info box stays shut")
	check(deck.info_label.text.contains("Shieldman") and deck.info_label.text.contains("Cost"), "the info lines open on the first button (%s)" % words(deck.info_label.text))
	check(deck.status_label.text == main.toolbar.status_text() and deck.status_label.text.contains("Barracks"), "the status line is the Barracks line (%s)" % deck.status_label.text)
	# a tap arms the roof flag; the pull is the one way to queue soldiers
	var before: Dictionary = main.economy.resources.snapshot()
	var pop: int = main.economy.pop_used()
	click_btn(tb[0])
	await frames(3)
	check(int(main.view.get("armed_building")) == bid,
		"tapping Melee arms the roof flag (%s)" % str(main.view.get("armed_building")))
	check(main.barracks.queue_of(bid).is_empty(), "a tap queues nothing: the flag pull is the one way to recruit")
	check(deck.status_label.text.contains("drag the flag"),
		"the status line says what to do next (%s)" % deck.status_label.text)
	var part: Dictionary = main.army.party_def("melee")
	var made: int = main.barracks.enqueue_pull(bid, "melee", 1, 0)
	await frames(3)
	check(made == 1 and main.barracks.queue_of(bid).size() == 1 and str(main.barracks.queue_of(bid)[0].party) == "melee",
		"the pull queues one Shieldman (%d made)" % made)
	check(tb.size() == 1, "the panel offers Shieldmen only, no Archer button (%d)" % tb.size())
	# (the town runs while we look: food and wood move a little on their own, so a margin)
	var paid_food: float = before.food - main.economy.resources.get_amount("food")
	var paid_wood: float = before.wood - main.economy.resources.get_amount("wood")
	check(absf(paid_food - part.cost.food) < 2.0 and absf(paid_wood - part.cost.wood) < 2.0,
		"its cost is paid (food %.1f of %s, wood %.1f of %s)" % [paid_food, part.cost.food, paid_wood, part.cost.wood])
	check(main.economy.pop_used() == pop + 1, "one population held")
	check(q.text == main._queue_text(bid) and q.text.contains("1 soldiers queued"), "the queue box shows the queue (%s)" % q.text)
	main.show_message(main.barracks.status_text(bid), 4.0)   # refresh the status line
	await frames(3)
	check(deck.status_label.text == main.barracks.status_text(bid), "the status line says what was queued (%s)" % deck.status_label.text)
	var font: Font = deck.info_label.get_theme_font("font")
	for line in deck.info_label.text.split("\n"):
		check(font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x <= deck.info_label.size.x, "info line fits 244 px (%s)" % line)
	check(deck.info_label.get_visible_line_count() == deck.info_label.get_line_count() and deck.info_label.get_line_count() <= 2, "the Archer info lines are drawn whole (%d)" % deck.info_label.get_line_count())
	# the queue runs down while the deck shows it
	main.barracks.tick(2.0)
	await frames(3)
	check(q.text == main._queue_text(bid), "the queue box follows the queue (%s)" % q.text)
	for i in 8:
		main.barracks.tick(5.0)   # (one order finishes per tick)
	await frames(3)
	check(main.army.soldier_count() == 1 and q.text == "Queue empty", "trained: queue empty again (%s, %d soldiers)" % [q.text, main.army.soldier_count()])
	check(main.armies.free_count("melee") == 1 and main.armies.free_count("ranged") == 0 and not deck.action_button("flag0").is_visible_in_tree(),
		"the trained Shieldman is free: no flag button until one takes him (%d / %d)"
		% [main.armies.free_count("melee"), main.armies.free_count("ranged")])
	# refusals say why, on the status line, and queue nothing
	for r in ["food", "wood"]:
		main.economy.resources.stock[r] = 0.0
	click_btn(tb[0])
	await frames(3)
	check(main.barracks.queue_of(bid).is_empty(), "no stock: nothing queued")
	check(deck.status_label.text.begins_with("Need"), "no stock: the status line says why (%s)" % deck.status_label.text)
	give_stock()
	var qmax: int = main.army.queue_max
	for i in qmax + 1:
		main.barracks.enqueue_pull(bid, "melee", 1, 0)
	check(main.barracks.queue_of(bid).size() == qmax, "the queue stops at %d" % qmax)
	click_btn(tb[0])
	await frames(3)
	check(deck.status_label.text.begins_with("Queue full"), "a full queue: the status line says so (%s)" % deck.status_label.text)
	# Cancel closes the row, never the menu
	click_btn(deck.action_button("cancel"))
	await frames(3)
	check(not main.toolbar.train_open() and main.open_barracks == GridModel.NO_BUILDING, "Cancel closes the Barracks row")
	check(not deck.train_mode and building_buttons_shown() >= 10 and deck.train_buttons().is_empty(), "the grid shows the buildings again")
	check(not deck.queue_label.is_visible_in_tree(), "the queue box is gone")
	check(not main.menu.is_open(), "Cancel did not open the menu")
	main.barracks.queues.clear()
	main.economy.reserved = 0
	# a tap on the map ground closes it too
	click(MOUSE_BUTTON_LEFT, tile(27, 19))
	await frames(3)
	check(deck.train_mode, "open again")
	click(MOUSE_BUTTON_LEFT, tile(30, 12))
	await frames(3)
	check(not main.toolbar.train_open() and not deck.train_mode and building_buttons_shown() >= 10, "a tap on the ground closes the row, the grid is back")
	# picking a building (key 1) from the Barracks state
	click(MOUSE_BUTTON_LEFT, tile(27, 19))
	await frames(3)
	check(deck.train_mode, "open once more")
	main.pick_building(main.toolbar.shown_indices()[0])
	await frames(3)
	check(not deck.train_mode and main.toolbar.has_selection() and deck.selected_building() != "", "a number key picks a building and the grid is back (%s)" % deck.selected_building())
	main.toolbar.deselect()
	# demolishing the Barracks with its row open
	click(MOUSE_BUTTON_LEFT, tile(27, 19))
	await frames(3)
	check(deck.train_mode, "open for the last time")
	main.model.remove_at(Vector2i(26, 18))
	await frames(3)
	check(not deck.train_mode and not main.toolbar.train_open(), "the Barracks is gone: the row closes, the grid is back")
	main.economy.try_place(main.catalog.get_type("barracks"), Vector2i(26, 18))
	await frames(2)


func PhoneDeckActions() -> Array:
	return ["people", "quests", "cancel", "menu"]


func test_barracks_other_phones() -> void:
	# the train state on the other table phones: every button big enough, nothing overlaps
	for phone in [["Pro Max", [Vector2i(1290, 2220), 3.0]], ["iPhone SE", SE], ["Pixel 7", PIXEL_7]]:
		var p := plan_of(phone[1])
		set_canvas(p)
		await frames(3)
		main.toolbar.deselect()
		main.army.clear_selection()
		click(MOUSE_BUTTON_LEFT, tile(27, 19))
		await frames(3)
		var tag := "%s (button %d)" % [phone[0], p.button]
		check(deck.train_mode and deck.train_buttons().size() == 1, "%s: the Barracks state (one button)" % tag)
		var rects: Array[Rect2] = []
		for b in deck.train_buttons():
			rects.append(b.get_global_rect())
			check(b.get_global_rect().size == Vector2(p.button, p.button), "%s: train button %d x %d" % [tag, p.button, p.button])
			check(b.get_node("Text").get_theme_font("font").get_string_size(b.get_node("Text").text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x <= p.button, "%s: %s fits" % [tag, b.get_node("Text").text])
			var icon: TextureRect = b.get_node("Icon")
			var ir := Rect2(icon.global_position, icon.size)
			var tr: Rect2 = Rect2(b.get_node("Text").global_position, b.get_node("Text").size)
			check(b.get_global_rect().encloses(ir) and b.get_global_rect().encloses(tr) and not ir.intersects(tr), "%s: sprite and word sit inside the button without overlap" % tag)
		rects.append(deck.queue_label.get_global_rect())
		for a in PhoneDeckActions():
			rects.append(deck.action_button(a).get_global_rect())
		rects.append(deck.info_label.get_global_rect())
		rects.append(deck.status_label.get_global_rect())
		var overlap := 0
		for i in rects.size():
			check(deck.get_global_rect().encloses(rects[i]), "%s: item %d is inside the deck" % [tag, i])
			for j in range(i + 1, rects.size()):
				if rects[i].intersects(rects[j]):
					overlap += 1
					print("  overlap %s with %s" % [rects[i], rects[j]])
		check(overlap == 0, "%s: nothing overlaps in the Barracks state" % tag)
		check(deck.queue_label.get_global_rect().size.x >= p.button, "%s: the queue box is at least one button wide (%s)" % [tag, deck.queue_label.get_global_rect()])
		var qfont: Font = deck.queue_label.get_theme_font("font")
		check(deck.queue_label.get_line_count() == 1 or deck.queue_label.get_visible_line_count() == deck.queue_label.get_line_count(), "%s: the queue text is drawn whole" % tag)
		check(qfont != null, "(font)")
		check(Rect2(0, 0, 256, 256 + p.deck).encloses(deck.queue_label.get_global_rect()), "%s: the queue box is on screen" % tag)
		click_btn(deck.action_button("cancel"))
		await frames(2)
		check(not deck.train_mode, "%s: Cancel closes it" % tag)
	main.barracks.queues.clear()
	set_canvas(plan_of(IPHONE_13))
	await frames(3)


# --- Dungeon view -------------------------------------------------------------------------

func test_dungeon_state() -> void:
	main.dungeons.set_process(false)
	main.toolbar.deselect()
	var w: Node2D = main.dungeons.world("hollow")
	check(w != null, "a dungeon world exists")
	var s1: Dictionary = w.army.spawn("melee", w.stair + Vector2i(1, 1))
	var s2: Dictionary = w.army.spawn("ranged", w.stair + Vector2i(1, 2))
	w.army.animate = false
	await frames(2)
	main.hud.set_view_button(true, "Dungeon")
	main.dungeons.show_view("hollow")
	await frames(3)
	check(main.dungeons.viewing == "hollow", "viewing the dungeon")
	check(deck.train_mode, "the deck is in the dungeon state")
	check(building_buttons_shown() == 0 and not deck.demolish_button.is_visible_in_tree(), "no building buttons down here")
	var tb: Array[Button] = deck.train_buttons()
	check(tb.size() == 2, "two buttons: Town and Leave (%d)" % tb.size())
	check(tb[0].get_node("Text").text == "Town" and tb[1].get_node("Text").text == "Leave", "they say Town and Leave (%s / %s)" % [tb[0].get_node("Text").text, tb[1].get_node("Text").text])
	check(not deck.queue_label.is_visible_in_tree(), "no queue box in a dungeon")
	check(tb[0].get_node("Icon").texture != null and tb[1].get_node("Icon").texture != null, "both have a sprite")
	check(deck.info_label.text.begins_with("Town view") and not deck.info_label.text.contains("[T]"), "the info lines open on Town view, no key letter (%s)" % words(deck.info_label.text))
	var p := plan_of(IPHONE_13)
	for b in tb:
		check(b.get_global_rect().size == Vector2(p.button, p.button), "dungeon button is %d square" % p.button)
	check(deck.status_label.text == main.dungeons.status_text() or deck.status_label.text == main.toolbar.status_text(), "the status line is the dungeon's (%s)" % deck.status_label.text)
	check(main.toolbar.info_box() == null, "no toolbar info box")
	check(deck.action_button("people").is_visible_in_tree() and not deck.action_button("flag0").is_visible_in_tree(),
		"the action row is there (flags only when an army has soldiers down here)")
	check(deck.info_label.get_visible_line_count() == deck.info_label.get_line_count() and deck.info_label.get_line_count() <= 2, "the dungeon info is drawn whole (%d lines)" % deck.info_label.get_line_count())
	# the hint never shows down here
	main.village.tutorial.check()
	await frames(2)
	check(main.village.tutorial.text() == "" and not main.village.tutorial.banner.visible and deck.info_label.text.begins_with("Town view"), "no tutorial hint in a dungeon")
	# Leave with nobody selected
	w.army.clear_selection()
	click_btn(tb[1])
	await frames(3)
	check(deck.status_label.text == "Select soldiers first", "Leave with nobody selected: say so (%s)" % deck.status_label.text)
	check(s1.order != "leave" and s2.order != "leave", "nobody was sent")
	# the info lines follow the last tap
	check(deck.info_label.text.begins_with("Leave"), "the info lines say Leave after the tap (%s)" % words(deck.info_label.text))
	# soldiers picked (no flag down here in this test), then Leave
	w.army._select([s1], false)
	await frames(3)
	check(s1.selected and not s2.selected, "the Shieldman is selected down here")
	click_btn(tb[1])
	await frames(3)
	check(deck.status_label.text.contains("heading for the stair"), "Leave sends the selected soldier (%s)" % deck.status_label.text)
	# Cancel drops the soldier selection, and does not open the menu
	w.army._select([s2], false)
	await frames(2)
	click_btn(deck.action_button("cancel"))
	await frames(3)
	check(not s2.selected and not main.menu.is_open() and main.dungeons.viewing == "hollow", "Cancel drops the selection, stays in the dungeon, no menu")
	# a building key says why
	main.pick_building(0)
	await frames(2)
	check(deck.status_label.text.contains("town"), "a building pick says it is in the town (%s)" % deck.status_label.text)
	check(deck.train_mode, "...and the deck stays in the dungeon state")
	# Town view
	click_btn(tb[0])
	await frames(3)
	check(main.dungeons.viewing == "", "Town view goes back to the town")
	check(not deck.train_mode and building_buttons_shown() >= 10, "the building grid is back")
	check(not main.toolbar.train_open(), "the toolbar's train row is closed")
	# and the HUD's own Dungeon button still works on the map
	check(main.hud.view_button.is_visible_in_tree(), "the HUD's Dungeon button is still on the map (not an army button)")
	main.hud.view_button.pressed.emit()
	await frames(3)
	check(main.dungeons.viewing == "hollow" and deck.train_mode, "...and takes the deck back down")
	# the other phones show the state too
	for phone in [SE, PIXEL_7]:
		set_canvas(plan_of(phone))
		await frames(3)
		check(deck.train_mode and deck.train_buttons().size() == 2 and deck.train_buttons()[0].is_visible_in_tree(), "%s: the dungeon state shows" % [plan_of(phone).button])
	main.dungeons.show_view("")
	await frames(2)
	w.army.kill(s1)
	w.army.kill(s2)
	set_canvas(plan_of(IPHONE_13))
	await frames(3)


# --- Back to the desktop ------------------------------------------------------------------

func test_back_to_desktop() -> void:
	set_canvas(PhoneLayout.plan(Vector2i(2532, 1020), 3.0, true))
	await frames(3)
	check(not deck.is_visible_in_tree() and main.toolbar.is_visible_in_tree(), "sideways: the toolbar is back, the deck is gone")
	click(MOUSE_BUTTON_LEFT, tile(27, 19))
	await frames(3)
	check(main.toolbar.train_open() and not deck.train_mode, "sideways: the Barracks row is the toolbar's")
	check(main.toolbar.train_buttons().size() == 1 and main.toolbar.train_buttons()[0].is_visible_in_tree(), "sideways: the toolbar's train button shows")
	main.close_barracks()
	# a Barracks left open while the phone turns upright shows in the deck at once
	click(MOUSE_BUTTON_LEFT, tile(27, 19))
	await frames(3)
	set_canvas(plan_of(IPHONE_13))
	await frames(3)
	check(deck.train_mode and deck.train_buttons().size() == 1 and deck.train_buttons()[0].is_visible_in_tree(), "turned upright with the row open: the deck has the train button")
	click_btn(deck.train_buttons()[0])
	await frames(3)
	check(int(main.view.get("armed_building")) == barracks_id(), "...and the roof flag is armed to drag")
	check(main.barracks.queue_of(barracks_id()).is_empty(), "...a tap trains nothing (the pull is the one way)")
	main.barracks.queues.clear()
	main.economy.reserved = 0
	main.close_barracks()
	await frames(2)
	check(not deck.train_mode, "closed")
