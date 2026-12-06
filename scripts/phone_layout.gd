extends RefCounted
## The portrait phone layout rule (build plan step 2), pure: no scene, no window.
## Page size in device px + device pixel ratio + touch -> is the portrait layout
## on, and how big is everything. tests/test_phone_layout.gd covers it.
##
## Rule (docs/portrait_proposal.md section 5): touch screen, page at least 1.3 x
## taller than wide, at most 600 css px wide, and a deck of at least MIN_DECK
## game px at the chosen whole-number scale. Anything else is today's 256 x 256.
##
## Canvas height = (page_px - 1) / scale, not page_px / scale: a canvas that
## fills the page exactly made Godot's integer scaling drop a step (step 1
## spike, measured), so one device px is left spare (at most one game px).

const BASE := 256
const MIN_DECK := 160           ## smallest deck, game px
const MAX_CSS_WIDTH := 600.0    ## wider pages (tablets) keep today's layout
const TALL_NUM := 13            ## page height >= 1.3 x width, as 13 / 10 (exact integers)
const TALL_DEN := 10
const MIN_BUTTON_CSS := 48.0    ## every deck button at least this many css px
const MIN_BUTTON := 30          ## and never under this many game px
const MARGIN := 6               ## deck side margin, game px
const GAP := 3                  ## gap between deck buttons and rows, game px
const STATUS_H := 24            ## status line, 2 lines (mockup A)
const INFO_H := 22              ## info lines (mockup A)


## `win_px` = the page in device px, `dpr` = device px per css px.
## Returns {on, scale (device px per game px), height (canvas, game px),
## deck (canvas height - 256), button (game px, square), columns (buttons per
## row), grid_rows (building-grid rows that fit between the status line and the
## info lines, above the action row)}. Off: 256 x 256, scale 1, the rest 0.
static func plan(win_px: Vector2i, dpr: float, touch: bool) -> Dictionary:
	var off := {"on": false, "scale": 1, "height": BASE, "deck": 0,
		"button": 0, "columns": 0, "grid_rows": 0}
	if not touch or dpr <= 0.0 or win_px.x <= 0 or win_px.y <= 0:
		return off
	if win_px.x > MAX_CSS_WIDTH * dpr or win_px.y * TALL_DEN < win_px.x * TALL_NUM:
		return off
	# Largest whole scale with the width fitting and the deck (after the spare
	# device px) at least MIN_DECK: (page_px - 1) / scale >= BASE + MIN_DECK.
	var s := mini(win_px.x / BASE, (win_px.y - 1) / (BASE + MIN_DECK))
	if s < 1:
		return off
	var height := (win_px.y - 1) / s
	var deck := height - BASE
	var css_per_gp := s / dpr
	var button := maxi(MIN_BUTTON, ceili(MIN_BUTTON_CSS / css_per_gp - 0.0001))
	var columns := (BASE - 2 * MARGIN + GAP) / (button + GAP)
	# deck = status + gap + grid + gap + info + gap + action row (one button row)
	var free := deck - STATUS_H - INFO_H - button - 3 * GAP
	var grid_rows := maxi(0, (free + GAP) / (button + GAP))
	return {"on": true, "scale": s, "height": height, "deck": deck,
		"button": button, "columns": columns, "grid_rows": grid_rows}
