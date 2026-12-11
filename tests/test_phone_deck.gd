extends "res://tests/test_base.gd"
## Portrait phone layout, build-plan step 4: the deck of mockup A (scripts/phone_deck.gd).
## Under the 256 x 256 map: status line (2 lines), the building grid (Demolish + every
## building), info lines, and the action row (Melee, Ranged, People, Quests, Cancel,
## Menu). It drives the toolbar's own functions; the toolbar is hidden in portrait.
## Desktop and landscape must not change.
##   godot --headless --path . -s res://tests/test_phone_deck.gd

const PhoneLayout := preload("res://scripts/phone_layout.gd")
const PhoneDeck := preload("res://scripts/phone_deck.gd")
const Village := preload("res://scripts/village.gd")

## Section 5 of docs/portrait_proposal.md: page size in device px, device px per css px.
const PHONES := {
	"iPhone 13": [Vector2i(1170, 1992), 3.0],
	"Pro Max": [Vector2i(1290, 2220), 3.0],
	"iPhone SE": [Vector2i(750, 1100), 2.0],
	"Pixel 7": [Vector2i(1081, 2205), 2.625],
}

var main: Node
var deck: Control


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	Village.forced = 1
	main = await new_main()
	deck = main.phone_deck
	await test_desktop_unchanged()
	await test_rule_of_the_grid()
	await test_portrait_iphone13()
	await test_keep_first()
	await test_every_building()
	await test_locked_say_why()
	await test_demolish_and_cancel()
	await test_actions()
	await test_status_two_lines()
	await test_tab_and_save()
	await test_desire_panel_stays_on_map()
	await test_table_phones()
	await test_back_to_desktop()
	await test_menu_button()
	Village.forced = -1
	finish("phone deck tests")


## What phone_canvas.gd does on a page change.
func set_canvas(p: Dictionary) -> void:
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)


func plan_of(name: String) -> Dictionary:
	return PhoneLayout.plan(PHONES[name][0], PHONES[name][1], true)


func give_stock() -> void:
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 5000.0


func buttons_of(c: Node, out: Array[Button] = []) -> Array[Button]:
	for k in c.get_children():
		if k is Button and k.is_visible_in_tree():
			out.append(k)
		buttons_of(k, out)
	return out


func controls_under(c: Node, out: Array[Control] = []) -> Array[Control]:
	for k in c.get_children():
		if k is Control:
			out.append(k)
		controls_under(k, out)
	return out


# --- Desktop ---------------------------------------------------------------------

func test_desktop_unchanged() -> void:
	check(deck != null, "main has a phone deck")
	check(not deck.visible and not deck.is_visible_in_tree(), "256 x 256: the deck is not shown")
	check(main.toolbar.visible and main.toolbar.is_visible_in_tree(), "256 x 256: the toolbar is shown")
	check(main.toolbar.status_width_override == 0.0, "256 x 256: the status line measures itself")
	# Tab still hides and shows the toolbar, and the save follows it, as before.
	key(KEY_TAB)
	check(not main.toolbar.visible and main.collect_state().toolbar_visible == false, "Tab hides the toolbar (and the save says so)")
	key(KEY_TAB)
	check(main.toolbar.visible and main.collect_state().toolbar_visible == true, "Tab shows it again")


# --- The grid rule (static, no scene) ------------------------------------------------

func test_rule_of_the_grid() -> void:
	var n: int = 1 + main.catalog.types.size()
	for name in PHONES:
		var p := plan_of(name)
		var L: Dictionary = PhoneDeck.compute(p, n)
		check(p.on, "%s: portrait is on" % name)
		check(L.cols == p.columns and L.cols >= 1, "%s: %d columns (plan %d)" % [name, L.cols, p.columns])
		check(L.rows >= 1 and L.rows * L.cols >= (n if not L.paged else L.per_page + 2), "%s: the rows hold the slots" % name)
		check(L.pages * L.per_page >= n, "%s: %d pages x %d per page >= %d slots" % [name, L.pages, L.per_page, n])
		var last_bottom := 0
		for r in L.action_rects:
			last_bottom = maxi(last_bottom, r.end.y)
		check(last_bottom <= p.height, "%s: the action row ends inside the canvas (%d <= %d)" % [name, last_bottom, p.height])
		check(L.info.position.y >= L.grid_y + L.rows * (p.button + 3) - 3, "%s: info lines sit under the grid" % name)
		check(L.info.end.y <= L.action_rects[0].position.y, "%s: info lines end above the action row" % name)
	check(PhoneDeck.compute(plan_of("iPhone SE"), n).paged, "iPhone SE: the grid pages")
	check(PhoneDeck.compute(plan_of("iPhone 13"), n).paged, "iPhone 13: 18 buttons page now (the Archery Range made it one too many)")
	check(PhoneDeck.compute(plan_of("iPhone 13"), n).rows == 3, "iPhone 13: 3 rows")
	# step 5: the rows come from plan.grid_rows (one rule, in phone_layout.gd), not a second sum
	check(PhoneDeck.STATUS_H == PhoneLayout.STATUS_H and PhoneDeck.INFO_H == PhoneLayout.INFO_H, "the deck uses the layout's status 25 / info 24")
	for name in PHONES:
		var p2 := plan_of(name)
		var L2: Dictionary = PhoneDeck.compute(p2, n)
		check(L2.rows == mini(p2.grid_rows, ceili(float(n) / p2.columns)), "%s: %d grid rows = plan.grid_rows %d (or fewer slots)" % [name, L2.rows, p2.grid_rows])
		var fewer := p2.duplicate()
		fewer.grid_rows = 1
		var L3: Dictionary = PhoneDeck.compute(fewer, n)
		check(L3.paged and L3.rows == 1, "%s: a plan with 1 grid row pages the grid at 1 row" % name)
		var more := p2.duplicate()
		more.grid_rows = 9
		check(PhoneDeck.compute(more, n).rows == ceili(float(n) / p2.columns) and not PhoneDeck.compute(more, n).paged, "%s: a plan with 9 grid rows never pages" % name)


# --- iPhone 13: the picture of mockup A -------------------------------------------------

func test_portrait_iphone13() -> void:
	var p := plan_of("iPhone 13")
	check(p.on and p.height == 497 and p.button == 36, "the plan under test (%s)" % [p])
	set_canvas(p)
	await frames(3)
	check(deck.visible and deck.is_visible_in_tree(), "portrait: the deck is shown")
	check(deck.get_global_rect() == Rect2(0, 256, 256, 241), "portrait: the deck is canvas rows 256..497 (%s)" % deck.get_global_rect())
	check(not main.toolbar.visible, "portrait: the toolbar is hidden (the deck replaces it)")
	check(main.toolbar_shown, "portrait: the player's 'toolbar shown' wish is kept")
	check(main.toolbar.status_width_override > 200.0, "portrait: the status line measures the deck's width (%s)" % main.toolbar.status_width_override)
	check(deck.action_button("people") != null and deck.action_button("menu") != null, "the action row exists")
	var row_y: int = deck.action_button("people").get_global_rect().position.y
	for k in ["people", "quests", "cancel", "menu"]:
		var b: Button = deck.action_button(k)
		check(b != null and b.is_visible_in_tree(), "action button %s is shown" % k)
		check(int(b.get_global_rect().position.y) == row_y, "action button %s is in the one row" % k)
		check(b.get_global_rect().size == Vector2(36, 36), "action button %s is 36 x 36 (%s)" % [k, b.get_global_rect().size])
	check(not deck.action_button("flag0").is_visible_in_tree(), "no army: no flag button")


func test_keep_first() -> void:
	# Before the Keep only the Keep (and Demolish) show, as on the toolbar.
	var shown := buttons_of(deck)
	var type_buttons := 0
	for t in main.catalog.types:
		var b: Button = deck.building_button(str(t.id))
		if b.is_visible_in_tree():
			type_buttons += 1
			check(str(t.id) == "keep", "before the Keep only the Keep button shows (%s)" % t.id)
	check(type_buttons == 1, "one building button before the Keep (%d)" % type_buttons)
	check(deck.demolish_button.is_visible_in_tree(), "Demolish shows")
	check(deck.building_button("keep").is_visible_in_tree() and deck.selected_building() == "keep", "the Keep tool is in hand and its button looks pressed")
	give_stock()
	var why: String = main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 38))
	check(why == "", "Keep placed (%s)" % why)
	await frames(3)
	check(not deck.building_button("keep").is_visible_in_tree(), "after the Keep its button is gone")
	for t in main.catalog.types:
		if not t.get("keep", false):
			check(deck.building_button(str(t.id)).is_visible_in_tree(), "after the Keep %s shows" % t.id)


func click_btn(b: Button) -> void:
	click(MOUSE_BUTTON_LEFT, b.get_global_rect().get_center())


func test_every_building() -> void:
	give_stock()
	main.toolbar.set_locked({})
	main.toolbar.deselect()
	await frames(2)
	var n := 0
	for t in main.catalog.types:
		if t.get("keep", false):
			continue
		var id := str(t.id)
		var b: Button = deck.building_button(id)
		check(b.is_visible_in_tree(), "%s button is shown" % id)
		click_btn(b)
		await frames(2)
		check(not main.view.selected_type.is_empty() and main.view.selected_type.id == id,
			"a tap on the %s button puts the %s tool in hand" % [id, id])
		check(deck.selected_building() == id and main.toolbar.selected_index() == main.toolbar.type_ids().find(id),
			"%s: the button looks pressed and the toolbar agrees (deck %s, toolbar %d vs %d)" % [id, deck.selected_building(), main.toolbar.selected_index(), main.toolbar.type_ids().find(id)])
		check(deck.info_label.text.contains(str(t.name)), "%s: the info lines name it (%s)" % [id, deck.info_label.text.replace("\n", " | ")])
		check(deck.status_label.text.begins_with(str(t.name)), "%s: the status line names it (%s)" % [id, deck.status_label.text])
		var font: Font = deck.info_label.get_theme_font("font")
		var widest := 0.0
		for line in deck.info_label.text.split("\n"):
			widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x)
		check(widest <= deck.info_label.size.x, "%s: each info line fits the 244 px box (%d px)" % [id, widest])
		check(deck.info_label.get_visible_line_count() == 2, "%s: both info lines are drawn (%d)" % [id, deck.info_label.get_visible_line_count()])
		click_btn(b)
		await frames(2)
		check(main.view.selected_type.is_empty(), "a second tap on %s drops the tool" % id)
		n += 1
	check(n >= 12, "walked %d buildings" % n)
	# a tap in the deck never builds anything on the map under it
	var before: int = main.model.get_all_buildings().size()
	click_btn(deck.building_button("house"))
	click(MOUSE_BUTTON_LEFT, Vector2(128, 262))
	await frames(2)
	check(main.model.get_all_buildings().size() == before, "a tap on the deck's gap places nothing")
	main.toolbar.deselect()


func test_locked_say_why() -> void:
	main.toolbar.set_locked({"market": "Build 2 Farms here", "barracks": "Reach a bigger town"})
	await frames(2)
	var b: Button = deck.building_button("market")
	check(b.modulate != Color.WHITE, "a locked button is greyed (%s)" % b.modulate)
	check(b.get_node_or_null("Lock") != null and b.get_node("Lock").visible, "a locked button shows the lock")
	var open_lock: Node = deck.building_button("house").get_node_or_null("Lock")
	check(deck.building_button("house").modulate == Color.WHITE and (open_lock == null or not open_lock.visible), "an open button is plain")
	click_btn(b)
	await frames(2)
	check(main.view.selected_type.is_empty(), "a locked button does not pick the tool")
	check(deck.status_label.text.contains("Locked: Build 2 Farms here"), "the status line says why (%s)" % deck.status_label.text)
	check(deck.info_label.text.contains("Build 2 Farms here") and deck.info_label.text.contains("Market"),
		"the info lines say what it is and why it is locked (%s)" % deck.info_label.text.replace("\n", " | "))
	click_btn(deck.building_button("barracks"))
	await frames(2)
	check(deck.info_label.text.contains("Reach a bigger town"), "another locked button: its own reason (%s)" % deck.info_label.text.replace("\n", " | "))
	main.toolbar.set_locked({})
	await frames(2)
	check(deck.building_button("market").modulate == Color.WHITE, "unlocked again: plain")
	check(not deck.info_label.text.contains("Reach a bigger town"), "unlocked again: the reason is gone")


func test_demolish_and_cancel() -> void:
	click_btn(deck.demolish_button)
	await frames(2)
	check(main.toolbar.is_demolish() and main.view.demolish, "Demolish: the tool is on")
	check(deck.demolish_selected(), "Demolish: the button looks pressed")
	click_btn(deck.demolish_button)
	await frames(2)
	check(not main.toolbar.is_demolish() and not main.view.demolish, "Demolish: a second tap turns it off")
	# Cancel drops the tool and never opens the menu.
	click_btn(deck.building_button("house"))
	await frames(2)
	check(main.toolbar.has_selection(), "a House tool is in hand")
	click_btn(deck.action_button("cancel"))
	await frames(2)
	check(not main.toolbar.has_selection() and main.view.selected_type.is_empty(), "Cancel drops the tool")
	check(not main.menu.is_open(), "Cancel does not open the menu")
	click_btn(deck.demolish_button)
	click_btn(deck.action_button("cancel"))
	await frames(2)
	check(not main.view.demolish, "Cancel drops Demolish")
	var u: Dictionary = main.army.spawn("melee", Vector2i(2, 23))
	main.army.clear_selection()
	var f: Dictionary = main.armies.create("melee", Vector2i(4, 23), 1)
	await frames(2)
	check(deck.action_button("flag0").is_visible_in_tree(), "an army shows as a flag button")
	click_btn(deck.action_button("flag0"))
	await frames(2)
	check(u.selected, "the flag selects its soldier")
	click_btn(deck.action_button("cancel"))
	await frames(2)
	check(not u.selected, "Cancel drops the army selection")
	check(not main.menu.is_open(), "Cancel with nothing to drop still does not open the menu")
	click_btn(deck.action_button("cancel"))
	await frames(2)
	check(not main.menu.is_open(), "Cancel on an empty hand: no menu")
	main.armies.disband(int(f.id))
	main.army.kill(u)


func test_actions() -> void:
	var u: Dictionary = main.army.spawn("ranged", Vector2i(3, 23))
	main.army.clear_selection()
	var f: Dictionary = main.armies.create("ranged", Vector2i(5, 23), 1)
	await frames(2)
	check(deck.action_button("flag0").get_node("Text").text == "1", "the flag button counts its soldiers (%s)"
		% deck.action_button("flag0").get_node("Text").text)
	click_btn(deck.action_button("flag0"))
	await frames(2)
	check(u.selected, "the flag selects the archer")
	main.army.clear_selection()
	main.army.kill(u)   # the last soldier dies: the flag goes with him
	await frames(2)
	check(not deck.action_button("flag0").is_visible_in_tree(), "no soldiers left: the flag button is gone")
	# People and Quests
	check(not main.village.people_panel.is_open(), "the People panel starts shut")
	click_btn(deck.action_button("people"))
	await frames(2)
	check(main.village.people_panel.is_open(), "People opens the People panel")
	click_btn(deck.action_button("people"))
	await frames(2)
	check(not main.village.people_panel.is_open(), "People again closes it")
	var collapsed: bool = main.village.quest_panel.collapsed
	click_btn(deck.action_button("quests"))
	await frames(2)
	check(main.village.quest_panel.collapsed != collapsed, "Quests toggles the quest box")
	click_btn(deck.action_button("quests"))
	await frames(2)
	check(main.village.quest_panel.collapsed == collapsed, "Quests again puts it back")
	check(deck.action_button("quests").get_node("Text").text.contains("/"), "the Quests button shows the progress (%s)" % deck.action_button("quests").get_node("Text").text)
	# People button text follows the HUD's
	await frames(2)
	var hud_text: String = main.hud.people_button.text.trim_prefix("! ")
	check(deck.action_button("people").get_node("Text").text == hud_text, "the People button says what the HUD's says (%s / %s)" % [deck.action_button("people").get_node("Text").text, hud_text])


func test_status_two_lines() -> void:
	# A stand-in long enough for two lines but not three. It was one phrase longer
	# with the old 8 px font; Pixelify Sans 10 is about a quarter wider.
	var hint := "Tap build  Hold order  2-finger hold queues  2-finger drag pans. Tap build  Hold order"
	main.show_message(hint, 5.0)
	await frames(3)
	var st: Label = deck.status_label
	check(st.text == hint, "the status line shows the hint")
	check(st.get_line_count() == 2 and st.get_visible_line_count() == 2, "the touch hint takes 2 lines, none cut (%d lines, %d shown)" % [st.get_line_count(), st.get_visible_line_count()])
	var r := st.get_global_rect()
	check(Rect2(0, 256, 256, 25).encloses(r), "the status line stays in its 256 x 25 box (%s)" % r)
	check(main.toolbar.status_fits(hint), "fit_status counts two lines in portrait")
	check(not main.toolbar.status_fits(hint + hint + hint), "a three-line text does not fit")
	main.show_message("", 0.0)


func test_tab_and_save() -> void:
	key(KEY_TAB)
	await frames(2)
	check(not main.toolbar.visible and not main.toolbar_shown, "Tab in portrait flips the wish, the toolbar stays hidden")
	check(main.collect_state().toolbar_visible == false, "the save keeps the wish (false)")
	key(KEY_TAB)
	await frames(2)
	check(main.toolbar_shown and main.collect_state().toolbar_visible == true, "Tab again: wish is true")
	check(not main.toolbar.visible, "a save made in portrait says toolbar_visible = true, so the PC shows its toolbar")
	check(deck.visible and deck.is_visible_in_tree(), "the deck never hides with Tab")


func test_desire_panel_stays_on_map() -> void:
	var b: Node2D = main.town.banner
	check(b != null and b.visible, "the desire banner is up (village mode, Keep placed)")
	main.set_process(false)
	var ds: Desires = main.town.desires
	for d in ds.defs:
		ds.active[str(d.id)] = true
		ds.met[str(d.id)] = false
	b.refresh()
	var bad := 0
	var tried := 0
	for off in [Vector2(0, 0), Vector2(0, 40), Vector2(0, -40), Vector2(0, 70), Vector2(0, -70), Vector2(-90, 0), Vector2(90, 0), Vector2(100, 60), Vector2(-100, -50), Vector2(0, 110)]:
		main.camera.jump_to(b.hit_rect().get_center() + off)
		await frames(2)
		b.open()
		await frames(2)
		var pr: Rect2 = b.panel.get_global_rect()
		var ok: bool = Rect2(0, 0, 256, main.map_bottom()).encloses(pr)
		var c := scr(b.hit_rect().get_center())
		if Rect2(0, 0, 256, 256).has_point(c):
			ok = ok and not pr.has_point(c)
		tried += 1
		if not ok:
			bad += 1
			print("  panel %s banner centre %s (camera offset %s)" % [pr, c, off])
		b.close()
	check(bad == 0, "portrait: the desire panel stays inside the 256 x 256 map at %d camera positions (%d bad)" % [tried, bad])
	for d in ds.defs:
		ds.met[str(d.id)] = true
	b.refresh()
	main.set_process(true)


# --- Every table phone -------------------------------------------------------------

func test_table_phones() -> void:
	for name in PHONES:
		var p := plan_of(name)
		set_canvas(p)
		await frames(3)
		await check_one_phone(name, p)


func overlaps(a: Rect2, b: Rect2) -> bool:
	return a.intersects(b)


func check_one_phone(name: String, p: Dictionary) -> void:
	var dpr: float = PHONES[name][1]
	var css := float(p.scale) / dpr
	var tag := "%s (canvas %d, button %d)" % [name, p.height, p.button]
	check(deck.visible and deck.get_global_rect() == Rect2(0, 256, 256, p.deck), "%s: the deck fills canvas rows 256..%d" % [tag, p.height])
	var deck_rect := deck.get_global_rect()
	# the nodes sit where the rule says
	var L: Dictionary = PhoneDeck.compute(p, 1 + main.toolbar.shown_indices().size(), deck.flags_shown().size() + PhoneDeck.ACTIONS.size())
	var where_ok: bool = deck.demolish_button.get_global_rect() == Rect2(L.grid_x, L.grid_y, p.button, p.button)
	var acts: Array = []
	for i in deck.flags_shown().size():
		acts.append("flag%d" % i)
	acts += PhoneDeck.ACTIONS
	where_ok = where_ok and acts.size() == L.action_rects.size()
	for i in acts.size():
		where_ok = where_ok and deck.action_button(acts[i]).get_global_rect() == Rect2(L.action_rects[i])
	where_ok = where_ok and deck.info_label.get_global_rect() == Rect2(L.info) and deck.status_label.get_global_rect() == Rect2(L.status)
	check(where_ok, "%s: demolish, the action row, the status and info boxes sit where compute() says" % tag)
	# every shown button: big enough, whole pixels, inside the deck
	var shown := buttons_of(deck)
	var rects: Array[Rect2] = []
	var ok_size := true
	var ok_inside := true
	var ok_whole := true
	for b in shown:
		var r := b.get_global_rect()
		rects.append(r)
		if r.size.x < p.button or r.size.y < p.button or r.size.x * css < 47.99 or r.size.y * css < 47.99:
			ok_size = false
			print("  small button %s %s (css %.1f)" % [b.name, r.size, r.size.x * css])
		if not deck_rect.encloses(r):
			ok_inside = false
			print("  button %s %s outside the deck %s" % [b.name, r, deck_rect])
		if r.position != r.position.round() or r.size != r.size.round():
			ok_whole = false
			print("  button %s %s not on whole pixels" % [b.name, r])
	check(shown.size() >= 8, "%s: %d buttons shown" % [tag, shown.size()])
	check(ok_size, "%s: every button is at least %d game px and 48 css px (%.2f css per game px)" % [tag, p.button, css])
	check(ok_inside, "%s: every button is inside the deck" % tag)
	check(ok_whole, "%s: every button sits on whole pixels" % tag)
	var overlap := 0
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			if overlaps(rects[i], rects[j]):
				overlap += 1
				print("  overlap %s %s with %s %s" % [shown[i].name, rects[i], shown[j].name, rects[j]])
	check(overlap == 0, "%s: no two buttons overlap" % tag)
	# labels do not overlap buttons, each other, or leave the deck
	var lab_ok := true
	for l in [deck.status_label, deck.info_label]:
		var lr: Rect2 = l.get_global_rect()
		if not deck_rect.encloses(lr):
			lab_ok = false
			print("  label %s %s outside the deck" % [l.name, lr])
		for r in rects:
			if lr.intersects(r):
				lab_ok = false
				print("  label %s %s overlaps a button %s" % [l.name, lr, r])
	check(not deck.status_label.get_global_rect().intersects(deck.info_label.get_global_rect()), "%s: status and info do not overlap" % tag)
	check(lab_ok, "%s: the status and info lines are clear of the buttons and inside the deck" % tag)
	# crisp: every control under the deck on whole pixels, no scaling
	var crisp := true
	for c in controls_under(deck):
		var gr := c.get_global_rect()
		if c.scale != Vector2.ONE or gr.position != gr.position.round() or gr.size != gr.size.round():
			crisp = false
			print("  not crisp: %s %s" % [c.name, gr])
	check(crisp, "%s: every deck control is whole pixels at scale 1" % tag)
	# the table: columns per row
	var cols := {}
	for t in main.catalog.types:
		var b: Button = deck.building_button(str(t.id))
		if b.is_visible_in_tree():
			cols[int(b.get_global_rect().position.x)] = true
	check(cols.size() <= p.columns, "%s: at most %d columns in the grid (%d)" % [tag, p.columns, cols.size()])
	# the action row's words fit their buttons
	var font: Font = deck.status_label.get_theme_font("font")
	var words_ok := true
	for w in [["flag", "99"], ["people", "99 idle"], ["people", "People"], ["quests", "13/13"], ["cancel", "Cancel"], ["menu", "Menu"]]:
		var wpx := font.get_string_size(w[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		if wpx > p.button:
			words_ok = false
			print("  '%s' is %d px, the button is %d" % [w[1], wpx, p.button])
	check(words_ok, "%s: the action words fit the buttons" % tag)
	# every building and every action reaches its action
	main.toolbar.set_locked({})
	main.toolbar.deselect()
	give_stock()
	await frames(2)
	var reached := 0
	for t in main.catalog.types:
		if t.get("keep", false):
			continue
		var id := str(t.id)
		var guard := 0
		while not deck.building_button(id).is_visible_in_tree() and guard < 6:
			click_btn(deck.next_button)
			await frames(2)
			guard += 1
		var b: Button = deck.building_button(id)
		if not b.is_visible_in_tree():
			check(false, "%s: can reach %s" % [tag, id])
			continue
		click_btn(b)
		await frames(2)
		if not main.view.selected_type.is_empty() and main.view.selected_type.id == id:
			reached += 1
		else:
			check(false, "%s: tapping %s picks it" % [tag, id])
		main.toolbar.deselect()
		await frames(1)
	check(reached == main.catalog.types.size() - 1, "%s: all %d buildings reachable by taps (%d)" % [tag, main.catalog.types.size() - 1, reached])
	# paging: back to the first page for the next phone
	var guard2 := 0
	while deck.prev_button.is_visible_in_tree() and not deck.prev_button.disabled and guard2 < 6:
		click_btn(deck.prev_button)
		await frames(1)
		guard2 += 1
	check(deck.demolish_button.is_visible_in_tree(), "%s: back on the first page, Demolish shows" % tag)
	if p.columns >= 6:
		check(not deck.next_button.is_visible_in_tree(), "%s: no paging arrows (everything fits)" % tag)
	else:
		check(deck.next_button.is_visible_in_tree() and deck.prev_button.is_visible_in_tree(), "%s: paging arrows show" % tag)
		check(deck.prev_button.disabled and not deck.next_button.disabled, "%s: first page: Prev off, Next on" % tag)


func test_back_to_desktop() -> void:
	set_canvas(PhoneLayout.plan(Vector2i(2532, 1020), 3.0, true))   # turned sideways: off
	await frames(3)
	check(not deck.visible and not deck.is_visible_in_tree(), "sideways: the deck is gone")
	check(main.toolbar.visible and main.toolbar.is_visible_in_tree(), "sideways: the toolbar is back")
	check(main.toolbar.status_width_override == 0.0, "sideways: the status line measures itself again")
	check(main.map_bottom() == 208, "sideways: the map ends at 208 again")
	# the toolbar takes a click in its strip, as before
	main.toolbar.type_selected.emit(main.catalog.get_type("house"))
	var before: int = main.model.get_all_buildings().size()
	click(MOUSE_BUTTON_LEFT, Vector2(128, 250))
	check(main.model.get_all_buildings().size() == before, "sideways: the toolbar strip still takes the click")
	main.toolbar.deselect()
	# and back upright once more: nothing is lost
	set_canvas(plan_of("iPhone 13"))
	await frames(3)
	check(deck.visible and not main.toolbar.visible and main.toolbar_shown, "upright again: deck on, toolbar off, wish kept")


func test_menu_button() -> void:
	click_btn(deck.action_button("menu"))
	await frames(2)
	check(main.menu.is_open(), "Menu opens the pause menu")
