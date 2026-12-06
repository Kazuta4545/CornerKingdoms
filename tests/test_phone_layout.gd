extends "res://tests/test_base.gd"
## PhoneLayout.plan(): the pure rule for the portrait phone layout. Page size
## in device px + device pixel ratio + touch -> on/off, scale, canvas height,
## deck height, button size, columns, grid rows. No scene, no window.
##
## Heights follow the step 1 spike: the canvas is (page_px - 1) / scale game px
## tall (497 on an iPhone 13, not 498), so Godot keeps the whole-pixel scale.

const Layout := preload("res://scripts/phone_layout.gd")
const SLOTS := 17   ## Demolish + every building (proposal section 3)


## The page of a phone, from css size and pixel ratio.
func _plan_css(css_w: float, css_h: float, dpr: float, touch := true, enabled := true) -> Dictionary:
	return Layout.plan(Vector2i(roundi(css_w * dpr), roundi(css_h * dpr)), dpr, touch, enabled)


func _expect_off(p: Dictionary, label: String) -> void:
	check(p.on == false, label + ": off")
	check(p.scale == 1 and p.height == 256, label + ": 256 x 256, scale 1")
	check(p.deck == 0 and p.button == 0 and p.columns == 0 and p.grid_rows == 0,
		label + ": no deck numbers")


func _phone(label: String, css_w: float, css_h: float, dpr: float, want: Dictionary) -> void:
	var p := _plan_css(css_w, css_h, dpr)
	check(p.on == true, label + ": on")
	for k in want:
		check(p[k] == want[k], "%s: %s = %s (want %s)" % [label, k, p[k], want[k]])
	check(p.height == p.deck + 256, label + ": height = 256 + deck")
	var page_px: int = roundi(css_h * dpr)
	check(p.height * p.scale <= page_px - 1, label + ": one device px spare")
	check(page_px - 1 - p.height * p.scale < p.scale, label + ": at most one game px unused")
	# every button is at least 48 css px and at least 30 game px
	var css_per_gp: float = p.scale / dpr
	check(p.button >= 30, label + ": button >= 30 game px")
	check(p.button * css_per_gp >= 48.0 - 0.001, label + ": button >= 48 css px")
	check(p.columns * p.button + (p.columns - 1) * 3 <= 256 - 2 * 6, label + ": columns fit the width")


func _initialize() -> void:
	# --- the section 5 table (device px = css x ratio) ---
	# Deck = height - 256. The proposal's 242 / 188 / 294 assume the page is
	# filled exactly; the spare device px (finding 2) takes up to one game px.
	_phone("iPhone 13 (390x664, x3)", 390, 664, 3.0,
		{"scale": 4, "height": 497, "deck": 241, "button": 36, "columns": 6, "grid_rows": 3})
	_phone("iPhone Pro Max (430x740, x3)", 430, 740, 3.0,
		{"scale": 5, "height": 443, "deck": 187, "button": 30, "columns": 7, "grid_rows": 3})
	_phone("iPhone SE (375x550, x2)", 375, 550, 2.0,
		{"scale": 2, "height": 549, "deck": 293, "button": 48, "columns": 4, "grid_rows": 2})
	_phone("Pixel 7 (412x840, x2.625)", 412, 840, 2.625,
		{"scale": 4, "height": 551, "deck": 295, "button": 32, "columns": 7, "grid_rows": 5})

	# the whole grid fits without paging on every phone but the SE
	check(_plan_css(390, 664, 3.0).columns * _plan_css(390, 664, 3.0).grid_rows >= SLOTS, "iPhone 13: no paging")
	check(_plan_css(430, 740, 3.0).columns * _plan_css(430, 740, 3.0).grid_rows >= SLOTS, "Pro Max: no paging")
	check(_plan_css(412, 840, 2.625).columns * _plan_css(412, 840, 2.625).grid_rows >= SLOTS, "Pixel 7: no paging")
	check(_plan_css(375, 550, 2.0).columns * _plan_css(375, 550, 2.0).grid_rows < SLOTS, "iPhone SE: pages")

	# --- the budget is the deck's real one (step 5): the font is 12 px tall, so two lines
	# need 24 px; the status box has a 1 px frame above it (25), the info box 24 ---
	check(Layout.STATUS_H == 25 and Layout.INFO_H == 24, "status line 25 px, info lines 24 px")
	# grid_rows = the rows that fit between the status line and the info lines, above the
	# action rows (6 buttons: one row when the columns are 6+, else as many as needed),
	# with 1 px of frame under the last row; one more row would not fit.
	for ph in [[390, 664, 3.0], [430, 740, 3.0], [375, 550, 2.0], [412, 840, 2.625], [320, 568, 1.0], [360, 780, 2.0]]:
		var q := _plan_css(ph[0], ph[1], ph[2])
		var act_rows := ceili(6.0 / q.columns)
		var act_h: int = act_rows * q.button + (act_rows - 1) * 3
		var fixed: int = Layout.STATUS_H + Layout.INFO_H + act_h + 3 * 3 + 1
		var tag := "%dx%d x%s" % [ph[0], ph[1], ph[2]]
		check(q.grid_rows * q.button + (q.grid_rows - 1) * 3 + fixed <= q.deck, tag + ": grid_rows fit the deck (%d rows, deck %d)" % [q.grid_rows, q.deck])
		check((q.grid_rows + 1) * q.button + q.grid_rows * 3 + fixed > q.deck, tag + ": one more row would not fit")

	# the 1 px of frame under the action row decides a row at the boundary (scale 1, ratio 1:
	# button 48, 4 columns, 2 action rows of 99 px; page 513 -> deck 256, 514 -> deck 257)
	check(Layout.plan(Vector2i(256, 513), 1.0, true).grid_rows == 1, "deck 256: 1 grid row (the frame pixel takes the second)")
	check(Layout.plan(Vector2i(256, 514), 1.0, true).grid_rows == 2, "deck 257: 2 grid rows")

	# --- off: sideways phone, tablet, no touch ---
	_expect_off(_plan_css(844, 340, 3.0), "iPhone 13 sideways")
	_expect_off(_plan_css(820, 1100, 2.0), "iPad upright (820 css wide)")
	_expect_off(_plan_css(390, 664, 3.0, false), "iPhone 13 page, no touch screen")

	# --- the off switch (Settings > Phone layout: Auto / Off): Off beats the rule ---
	# The 4th input, `enabled`: false = the player chose Off, so every phone that
	# would otherwise be on is today's 256 x 256 (auto = the default, checked above).
	for ph in [[390, 664, 3.0], [430, 740, 3.0], [375, 550, 2.0], [412, 840, 2.625]]:
		var tag := "%dx%d x%s" % [ph[0], ph[1], ph[2]]
		_expect_off(_plan_css(ph[0], ph[1], ph[2], true, false), tag + " with the switch Off")
	# and Auto is unchanged: the same page is on with the switch left out
	var dflt := Layout.plan(Vector2i(1170, 1992), 3.0, true)
	var auto := Layout.plan(Vector2i(1170, 1992), 3.0, true, true)
	check(dflt.on == auto.on and dflt.height == auto.height and dflt.button == auto.button,
		"the 4th input left out means Auto")
	# Off is a no-op where the layout was already off (desktop, sideways)
	_expect_off(Layout.plan(Vector2i(512, 512), 1.0, false, false), "desktop square with the switch Off")

	# --- exactly 1.3 tall (integer device px, so no rounding doubt) ---
	var at13 := Layout.plan(Vector2i(1000, 1300), 2.0, true)      # 500 x 650 css
	check(at13.on == true and at13.scale == 3, "exactly 1.3 tall: on, scale 3")
	_expect_off(Layout.plan(Vector2i(1000, 1299), 2.0, true), "just under 1.3 tall")
	check(Layout.plan(Vector2i(1000, 1301), 2.0, true).on == true, "just over 1.3 tall: on")

	# --- 600 / 601 css px wide (tall enough, big enough to have a deck) ---
	check(Layout.plan(Vector2i(1200, 2000), 2.0, true).on == true, "600 css wide: on")
	_expect_off(Layout.plan(Vector2i(1202, 2000), 2.0, true), "601 css wide")

	# --- a deck of 159 / 160 game px (scale 1, ratio 1: 1 device px = 1 game px) ---
	# height = page - 1, so a 417 px page gives a 416 px canvas and a 160 px deck.
	var d160 := Layout.plan(Vector2i(256, 417), 1.0, true)
	check(d160.on == true and d160.deck == 160 and d160.height == 416, "deck of 160: on")
	_expect_off(Layout.plan(Vector2i(256, 416), 1.0, true), "deck of 159 (page 416 px)")
	# same edge at scale 2: 2 x 416 + 1 = 833 px is the smallest page
	check(Layout.plan(Vector2i(512, 833), 1.0, true).scale == 2, "scale 2 needs page >= 833 px")
	var s1 := Layout.plan(Vector2i(512, 832), 1.0, true)
	check(s1.on == true and s1.scale == 1, "page 832 px at width 512: falls back to scale 1, not off")

	# --- desktop windows 256..1024 square: always off, touch or not, any ratio ---
	for side in [256, 300, 384, 512, 640, 768, 1024]:
		for touch in [true, false]:
			for dpr in [1.0, 1.5, 2.0]:
				var p := Layout.plan(Vector2i(side, side), dpr, touch)
				check(p.on == false and p.height == 256, "square %d touch=%s x%s: off" % [side, touch, dpr])

	# --- bad input never turns it on ---
	_expect_off(Layout.plan(Vector2i(0, 0), 3.0, true), "zero page")
	_expect_off(Layout.plan(Vector2i(1170, 1992), 0.0, true), "ratio 0")
	_expect_off(Layout.plan(Vector2i(1170, 1992), -1.0, true), "negative ratio")
	_expect_off(Layout.plan(Vector2i(100, 400), 1.0, true), "narrower than 256 px")

	finish("phone layout tests")
