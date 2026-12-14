extends RefCounted
## Small, fast animations that answer the player's clicks (the polish pass's D3):
##   press / release   a 2 px press-down on a UI button, back up on the release
##   open_panel        a panel fades in (and slides 4 px) over OPEN_SECONDS
##   fade_in           a tooltip fades in over TIP_SECONDS
##   pop               a stock number scales 1.2 -> 1 and flashes green / red
##   step              advances whatever is running on that control
##   move_to           where the control rests (the slide's end, one place)
## Every one of them does NOTHING but set the final state when Look.motion() is
## false (Settings > Graphics > Reduce motion): the UI then appears and moves
## exactly as it did before this pass. A colour flash is not motion, so pop()
## still tints a number under Reduce motion.
##
## Everything is driven by an explicit step(c, dt) (the same way economy.gd and
## carriers.gd are ticked), so a suite can advance an animation exactly instead
## of waiting for frames. The scripts that own a control call step() from their
## _process with GameSpeed.real_delta(delta): a fade keeps real seconds at any
## game speed. State lives in the control's metadata, so no dictionary has to be
## kept alive per panel:
##   ui_press   true while the button is held down
##   ui_rest    Vector2: where the control rests (the slide goes here)
##   ui_fade    {t, dur}: alpha 0 -> 1
##   ui_slide   {t, dur}: rest.y + SLIDE_PX -> rest.y
##   ui_pop     {t, dur, base, flash}: scale 1.2 -> 1 and a colour flash
##   ui_wired   true: press/release are already connected
##   const UiAnim := preload("res://scripts/ui_anim.gd")

const PRESS_PX := 2        ## how far a button dips while it is held
const OPEN_SECONDS := 0.12 ## a panel's fade / slide
const SLIDE_PX := 4.0      ## a panel slides this far in (on x: a panel that
                           ## fits the window top to bottom has no room below)
const POP_SECONDS := 0.3   ## a number's scale and flash
const POP_SCALE := 1.2
const TIP_SECONDS := 0.1   ## a tooltip's fade
const COLOR_UP := Color("b0c85a")    ## palette green5: a gain
const COLOR_DOWN := Color("d9714a")  ## palette red3: a loss
## The numbers are scaled, not the frame: a glyph is already drawn at a scale.
## A control whose scale is already its own (a pop) is never offset by hand.


## Press bounce: connect button_down / button_up once. Safe to call twice.
static func wire(b: Control) -> void:
	if b == null or b.has_meta("ui_wired"):
		return
	b.set_meta("ui_wired", true)
	if b.has_signal("button_down"):
		b.connect("button_down", press.bind(b))
	if b.has_signal("button_up"):
		b.connect("button_up", release.bind(b))


## The button went down: dip it PRESS_PX (whole pixels, position only, so a
## container that lays it out again does not leave it half way).
static func press(b: Control) -> void:
	if b == null or b.has_meta("ui_press") or not Look.motion():
		return
	b.set_meta("ui_press", true)
	b.position.y += PRESS_PX


## The button came up: put it back (relative, so a re-laid-out button is still
## exactly PRESS_PX up from where it is now).
static func release(b: Control) -> void:
	if b == null or not b.has_meta("ui_press"):
		return
	b.remove_meta("ui_press")
	b.position.y -= PRESS_PX


## How far the button is dipped right now (0 or PRESS_PX): suites read this.
static func offset(b: Control) -> float:
	if b == null or not b.has_meta("ui_press"):
		return 0.0
	return float(PRESS_PX)


## Where the control rests (the slide's end). `place()` calls this instead of
## setting position, so a canvas change during a fade cannot tear the slide.
static func move_to(c: Control, pos: Vector2) -> void:
	c.set_meta("ui_rest", pos)
	if not c.has_meta("ui_slide"):
		c.position = pos


## A panel opening: visible at once (so a click during the fade still lands),
## alpha 0 -> 1 and SLIDE_PX in from the right (horizontal, so it cannot push a
## panel that already uses the whole height past the toolbar; no slide: `slide`
## false, for a menu anchored to the whole window). Instant under Reduce motion.
static func open_panel(c: Control, slide := true) -> void:
	c.visible = true
	var rest: Vector2 = c.get_meta("ui_rest", c.position)
	if not Look.motion():
		c.modulate.a = 1.0
		c.remove_meta("ui_fade")
		c.remove_meta("ui_slide")
		c.position = rest
		return
	c.modulate.a = 0.0
	c.set_meta("ui_fade", {"t": 0.0, "dur": OPEN_SECONDS})
	if not slide:
		c.remove_meta("ui_slide")
		return
	c.set_meta("ui_slide", {"t": 0.0, "dur": OPEN_SECONDS})
	c.position = rest + Vector2(SLIDE_PX, 0)


## A tooltip (the toolbar's info box, the People panel's line) fading in.
static func fade_in(c: Control) -> void:
	if c == null:
		return
	if not Look.motion():
		c.modulate.a = 1.0
		c.remove_meta("ui_fade")
		return
	c.modulate.a = 0.0
	c.set_meta("ui_fade", {"t": 0.0, "dur": TIP_SECONDS})


## A number that jumped: scale POP_SCALE -> 1 and flash up (green) or down (red).
static func pop(c: Control, up: bool) -> void:
	if c == null:
		return
	var base: Color = c.get_theme_color("font_color")
	var flash: Color = COLOR_UP if up else COLOR_DOWN
	c.add_theme_color_override("font_color", flash)
	if not Look.motion():
		c.scale = Vector2.ONE
		return
	c.pivot_offset = c.size / 2.0
	c.scale = Vector2(POP_SCALE, POP_SCALE)
	c.set_meta("ui_pop", {"t": 0.0, "dur": POP_SECONDS, "base": base, "flash": flash})


## Advance every animation running on `c` by `dt` real seconds.
static func step(c: Control, dt: float) -> void:
	if c == null or dt <= 0.0:
		return
	if c.has_meta("ui_fade"):
		var f: Dictionary = c.get_meta("ui_fade")
		f.t = minf(float(f.t) + dt, float(f.dur))
		c.modulate.a = clampf(float(f.t) / float(f.dur), 0.0, 1.0)
		if float(f.t) >= float(f.dur):
			c.modulate.a = 1.0
			c.remove_meta("ui_fade")
		else:
			c.set_meta("ui_fade", f)
	if c.has_meta("ui_slide"):
		var s: Dictionary = c.get_meta("ui_slide")
		s.t = minf(float(s.t) + dt, float(s.dur))
		var rest: Vector2 = c.get_meta("ui_rest", c.position)
		var off := roundf(SLIDE_PX * (1.0 - float(s.t) / float(s.dur)))
		c.position = Vector2(rest.x + off, rest.y)
		if float(s.t) >= float(s.dur):
			c.position = rest
			c.remove_meta("ui_slide")
		else:
			c.set_meta("ui_slide", s)
	if c.has_meta("ui_pop"):
		var p: Dictionary = c.get_meta("ui_pop")
		p.t = minf(float(p.t) + dt, float(p.dur))
		var k := float(p.t) / float(p.dur)
		c.scale = Vector2.ONE * (1.0 + (POP_SCALE - 1.0) * (1.0 - k))
		c.add_theme_color_override("font_color", p.flash)
		if float(p.t) >= float(p.dur):
			c.scale = Vector2.ONE
			# Only undo the flash if nothing else (a refresh) has changed the
			# colour under it since: the label keeps the newest base colour.
			if c.get_theme_color("font_color") == p.flash:
				c.add_theme_color_override("font_color", p.base)
			c.remove_meta("ui_pop")
		else:
			c.set_meta("ui_pop", p)


## True while `c` still has something to animate (suites and _process use it).
static func animating(c: Control) -> bool:
	if c == null:
		return false
	return c.has_meta("ui_fade") or c.has_meta("ui_slide") or c.has_meta("ui_pop")
