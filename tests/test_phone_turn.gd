extends "res://tests/test_base.gd"
## Portrait phone layout, build-plan step 6: turning the phone and the browser's
## bars hiding / showing. The layout is re-made live and nothing is lost: the
## picked building tool, the open People panel, the open military building (its
## roof flag armed, no train row), the deck's shop page (iPhone SE), and the
## camera stays clamped to the map.
##   godot --headless --path . -s res://tests/test_phone_turn.gd
## Upright = the iPhone 13 page (256 x 497 canvas); sideways = today's 256 x 256;
## "bars" = the same upright page 60 css px shorter (the browser's bars taking room).

const Layout := preload("res://scripts/phone_layout.gd")
const PhoneDeck := preload("res://scripts/phone_deck.gd")
const Village := preload("res://scripts/village.gd")
const GridModel := preload("res://scripts/grid_model.gd")

const IPHONE_13 := [Vector2i(1170, 1992), 3.0]
const SE := [Vector2i(750, 1100), 2.0]
const SIDEWAYS := [Vector2i(2532, 1020), 3.0]   # 844 x 340 css

var main: Node
var deck: Control


func _initialize() -> void:
	SettingsStore.default_path = "user://test_phone_turn.cfg"
	Village.forced = 1
	main = await new_main()
	deck = main.phone_deck
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	give_stock()
	main.toolbar.set_locked({})
	# The Keep first: until it stands, the shop is only the Keep
	check(main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18)) == "",
		"the Keep is down")
	await frames(2)
	await test_tool_and_people()
	await test_barracks()
	await test_se_shop_page()
	Village.forced = -1
	finish("phone turn tests")


func plan_of(phone: Array) -> Dictionary:
	return Layout.plan(phone[0], phone[1], true)


## What phone_canvas.gd does on a page change.
func set_canvas(p: Dictionary) -> void:
	root.size = Vector2i(256, maxi(p.height, 256))
	root.content_scale_size = Vector2i(256, maxi(p.height, 256))
	main.apply_phone_layout(p)


func give_stock() -> void:
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 5000.0


func type_index(id: String) -> int:
	for i in main.catalog.types.size():
		if main.catalog.types[i].id == id:
			return i
	return -1


func click_btn(b: Button) -> void:
	click(MOUSE_BUTTON_LEFT, b.get_global_rect().get_center())


func building_buttons_shown() -> int:
	var n := 0
	for t in main.catalog.types:
		if deck.building_button(str(t.id)).is_visible_in_tree():
			n += 1
	return n


## The deck really is laid out for `p`: its size, the camera's margin, every shown
## grid button inside the deck at the plan's button size, and the map click box
## ending where the map ends.
func laid_out_for(p: Dictionary, tag: String) -> void:
	check(deck.visible and deck.size == Vector2(256, p.deck),
		tag + ": the deck is 256 x %d (%s)" % [p.deck, deck.size])
	check(main.camera.view_size == Vector2i(256, p.height) and main.camera.bottom_margin == int(p.deck),
		tag + ": the camera follows (view %s, margin %d)" % [main.camera.view_size, main.camera.bottom_margin])
	check(main.map_bottom() == 256, tag + ": the map ends at 256 (%d)" % main.map_bottom())
	var L: Dictionary = PhoneDeck.compute(p, 1 + main.toolbar.shown_indices().size())
	var outside := 0
	var wrong_size := 0
	var shown := 0
	for t in main.catalog.types:
		var b: Button = deck.building_button(str(t.id))
		if not b.is_visible_in_tree():
			continue
		shown += 1
		var r := b.get_global_rect()
		if r.position.y < 256.0 or r.end.y > 256.0 + p.deck or r.position.x < 0.0 or r.end.x > 256.0:
			outside += 1
		if r.size != Vector2(p.button, p.button):
			wrong_size += 1
	check(shown > 0 and outside == 0, "%s: every shown building button is inside the deck (%d shown, %d outside)" % [tag, shown, outside])
	check(wrong_size == 0, tag + ": every button is %d px (%d wrong)" % [p.button, wrong_size])
	# the grid uses what the plan says fits: as many rows as the buildings need, capped by the plan
	var slots: int = 1 + main.toolbar.shown_indices().size()
	var want_rows := mini(maxi(1, ceili(float(slots) / maxi(1, int(p.columns)))), maxi(1, int(p.grid_rows)))
	check(L.rows == want_rows, tag + ": the grid uses %d rows (want %d, plan allows %d)" % [L.rows, want_rows, p.grid_rows])


## The camera was pushed to the bottom-right corner and is still inside the land.
## `margin` = the rows under the map (48 on the desktop, the deck in portrait).
func camera_clamped(tag: String, margin: int) -> void:
	main.camera.set_cam(Vector2i(9999, 9999))
	var m: Vector2i = main.camera.max_cam()
	var view: Vector2i = main.camera.view_size
	var want: Vector2i = main.camera.map_origin + Vector2i(maxi(48 * 16 - view.x, 0),
		maxi(40 * 16 - (view.y - margin), 0))
	check(main.camera.cam == m and m == want,
		tag + ": the camera stops at the land's edge (%s, want %s)" % [main.camera.cam, want])


# --- A tool in hand and the People panel, through a turn -------------------------------

func test_tool_and_people() -> void:
	print("upright -> sideways -> upright -> bars hiding: the tool and the People panel")
	var p := plan_of(IPHONE_13)
	set_canvas(p)
	await frames(3)
	check(deck.visible, "upright start: the deck is on")
	var house := type_index("house")
	main.pick_building(house)
	main.village.toggle_people()
	await frames(2)
	check(main.toolbar.selected_index() == house and not main.view.selected_type.is_empty()
		and main.view.selected_type.id == "house", "the House tool is in hand")
	check(main.village.people_panel.is_open(), "the People panel is open")
	camera_clamped("portrait", int(p.deck))
	laid_out_for(p, "portrait")
	# --- sideways
	set_canvas(plan_of(SIDEWAYS))
	await frames(3)
	check(not deck.visible and main.toolbar.visible, "sideways: the deck is gone, the toolbar is back")
	check(main.camera.view_size == Vector2i(256, 256) and main.map_bottom() == 208,
		"sideways: today's 256 x 256 map, strip 48 (view %s, bottom %d)" % [main.camera.view_size, main.map_bottom()])
	check(main.toolbar.selected_index() == house, "sideways: the House tool is still in hand")
	check(main.village.people_panel.is_open(), "sideways: the People panel is still open")
	camera_clamped("sideways", 48)
	# --- upright again
	set_canvas(p)
	await frames(3)
	check(deck.visible and deck.selected_building() == "house",
		"upright again: the deck is back with the House picked (%s)" % deck.selected_building())
	check(main.toolbar.selected_index() == house, "upright again: the toolbar agrees")
	check(main.village.people_panel.is_open(), "upright again: the People panel is still open")
	camera_clamped("upright again", int(p.deck))
	laid_out_for(p, "upright again")
	# --- the browser's bars hide: 60 css px less page height
	var bars := Layout.plan(Vector2i(1170, 1812), 3.0, true)   # 390 x 604 css
	check(bars.on and bars.deck == 196, "60 css px shorter page: still on, deck 196 (%s)" % [bars])
	set_canvas(bars)
	await frames(3)
	laid_out_for(bars, "bars hidden")
	check(main.toolbar.selected_index() == house and deck.selected_building() == "house",
		"bars hidden: the House tool is still in hand")
	check(main.village.people_panel.is_open(), "bars hidden: the People panel is still open")
	var pr: Rect2 = main.village.people_panel.get_global_rect()
	check(pr.position.x >= 0.0 and pr.end.x <= 256.0, "bars hidden: the People panel still fits the 256 px width (%s)" % pr)
	camera_clamped("bars hidden", int(bars.deck))
	main.village.people_panel.close()   # it covers the map: shut it before tapping the Barracks
	await frames(1)


# --- The Barracks train row, through a turn --------------------------------------------

func place_barracks() -> int:
	var why: String = main.economy.try_place(main.catalog.get_type("house"), Vector2i(19, 17))
	why += main.economy.try_place(main.catalog.get_type("barracks"), Vector2i(26, 18))
	if why != "":
		print("place: ", why)
	return main.model.building_at(Vector2i(26, 18))


func test_barracks() -> void:
	print("upright -> sideways -> upright with a Barracks open (roof flag armed, no train row)")
	var bid := place_barracks()
	check(bid != GridModel.NO_BUILDING, "a Barracks stands")
	var p := plan_of(IPHONE_13)
	set_canvas(p)
	await frames(3)
	main.camera.jump_to(Vector2(24 * 16, 20 * 16))
	main.toolbar.deselect()
	await frames(2)
	click(MOUSE_BUTTON_LEFT, tile(27, 19))    # a tap on the Barracks opens it and arms its roof flag
	await frames(3)
	check(not main.toolbar.train_open() and main.open_barracks == bid, "a tap on the Barracks opens it, with no train row")
	check(not deck.train_mode and deck.train_buttons().is_empty(), "the deck stays on the grid, with no train button")
	check(int(main.view.get("armed_building")) == bid, "the roof flag is armed (%s)" % str(main.view.get("armed_building")))
	check(deck.status_label.text.contains("drag its roof flag"), "the status line names the roof flag (%s)" % deck.status_label.text)
	# --- sideways: the toolbar's train row does not exist any more
	set_canvas(plan_of(SIDEWAYS))
	await frames(3)
	check(not deck.visible and main.toolbar.visible and not main.toolbar.train_open(),
		"sideways: the toolbar is back, with no train row")
	check(main.open_barracks == bid and main.toolbar.train_buttons().is_empty(),
		"sideways: the same Barracks, still no train button")
	# --- upright again: the deck enters the same state again on its own
	set_canvas(p)
	await frames(3)
	check(not deck.train_mode and deck.train_buttons().is_empty() and building_buttons_shown() >= 10,
		"upright again: the deck is on the building grid (%d buttons)" % building_buttons_shown())
	check(main.open_barracks == bid, "upright again: still the same Barracks")
	check(int(main.view.get("armed_building")) == bid, "upright again: the roof flag is still armed")
	# and recruiting still works after the turn: the pull is the one way to order soldiers.
	var before: int = main.barracks.queue_of(bid).size()
	check(main.barracks.can_train(bid, "melee") == "", "upright again: the Barracks can still train")
	var made: int = main.barracks.enqueue_pull(bid, "melee", 1, 0)
	check(made == 1 and main.barracks.queue_of(bid).size() == before + 1,
		"upright again: pulling the roof flag queues one (%d made, %d queued)" % [made, main.barracks.queue_of(bid).size()])
	main.barracks.queues.clear()
	main.economy.reserved = 0
	main.close_barracks()
	main.toolbar.deselect()
	await frames(2)


# --- The iPhone SE's second shop page, through a turn ----------------------------------

func test_se_shop_page() -> void:
	print("iPhone SE: the shop page survives a turn, with and without a tool in hand")
	var p := plan_of(SE)
	set_canvas(p)
	await frames(3)
	check(deck.visible and deck.size == Vector2(256, p.deck), "SE upright: the deck is 256 x %d (%s)" % [p.deck, deck.size])
	var shown: Array[int] = main.toolbar.shown_indices()
	var L: Dictionary = PhoneDeck.compute(p, 1 + shown.size())
	check(L.paged and int(L.pages) >= 2 and int(L.per_page) == 6,
		"SE: the grid pages (%d pages of %d)" % [int(L.pages), int(L.per_page)])
	# --- no tool in hand: the page number itself is remembered
	main.toolbar.deselect()
	await frames(2)
	deck.page = 0
	click_btn(deck.next_button)
	await frames(2)
	check(deck.page == 1 and deck.prev_button.is_visible_in_tree() and not deck.next_button.disabled,
		"SE: page 2 of the shop (%d)" % (deck.page + 1))
	var second_page_id: String = str(main.catalog.types[shown[5]].id)   # slot 6 = the first of page 2
	check(deck.building_button(second_page_id).is_visible_in_tree(), "SE: %s shows on page 2" % second_page_id)
	set_canvas(plan_of(SIDEWAYS))
	await frames(3)
	check(not deck.visible, "SE sideways: the deck is gone")
	set_canvas(p)
	await frames(3)
	check(deck.page == 1, "SE upright again: still page 2 (%d)" % (deck.page + 1))
	check(deck.building_button(second_page_id).is_visible_in_tree(), "SE upright again: %s still shows" % second_page_id)
	# --- a tool picked from page 2: the deck follows the pick back to its page
	click_btn(deck.building_button(second_page_id))
	await frames(2)
	var picked: int = main.toolbar.selected_index()
	check(picked >= 0 and str(main.catalog.types[picked].id) == second_page_id,
		"SE: %s picked from page 2" % second_page_id)
	set_canvas(plan_of(SIDEWAYS))
	await frames(3)
	check(main.toolbar.selected_index() == picked, "SE sideways: the tool is still in hand")
	set_canvas(p)
	await frames(3)
	check(main.toolbar.selected_index() == picked and deck.page == 1,
		"SE upright again: the tool is in hand and the deck is on page 2 (%d)" % (deck.page + 1))
	check(deck.selected_building() == second_page_id,
		"SE upright again: the deck shows %s picked (%s)" % [second_page_id, deck.selected_building()])
	laid_out_for(p, "SE upright again")
	main.toolbar.deselect()
	await frames(2)
